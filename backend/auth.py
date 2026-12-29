import base64
import binascii
import hashlib
import hmac
import os
import re
import secrets
from datetime import datetime, timedelta, timezone
from typing import Literal, Optional

from pymysql import IntegrityError
from fastapi import APIRouter, Depends, HTTPException, Request, Response
from pydantic import BaseModel, ConfigDict, Field, field_validator

from .database import IMAGE_CHUNK_BYTES, database_cursor

router = APIRouter(prefix="/auth")
SESSION_COOKIE = "online_shop_session"
SESSION_DURATION = timedelta(days=7)
MIN_PASSWORD_LENGTH = 12
MAX_PROFILE_IMAGE_BYTES = 2 * 1024 * 1024
LOCAL_ORIGINS = ["http://localhost:8081", "http://127.0.0.1:8081"]


class Credentials(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(max_length=254)
    password: str = Field(min_length=1, max_length=256, repr=False)

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: str) -> str:
        email = value.strip().lower()
        if not re.fullmatch(r"[a-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64}@[a-z0-9-]+(?:\.[a-z0-9-]+)+", email):
            raise ValueError("Enter a valid email address")
        return email


class Registration(Credentials):
    full_name: str = Field(min_length=1, max_length=150)
    phone: str = Field(min_length=1, max_length=40)
    password: str = Field(min_length=MIN_PASSWORD_LENGTH, max_length=256, repr=False)
    confirm_password: str = Field(max_length=256, repr=False)

    @field_validator("full_name", "phone", mode="before")
    @classmethod
    def trim_contact(cls, value):
        return value.strip() if isinstance(value, str) else value


class User(BaseModel):
    id: int
    email: str
    role: Literal["customer", "admin"]


class AccountSession(User):
    photo: Optional[str] = None


class ProfileFields(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    full_name: str = Field(max_length=150)
    phone: str = Field(max_length=40)


class ProfileEdit(ProfileFields):
    photo: Optional[str] = Field(default=None, max_length=4 * ((MAX_PROFILE_IMAGE_BYTES + 2) // 3))


class Profile(ProfileFields):
    email: str
    photo: Optional[str] = None


class PasswordChange(BaseModel):
    model_config = ConfigDict(extra="forbid")

    current_password: str = Field(min_length=1, max_length=256, repr=False)
    new_password: str = Field(min_length=MIN_PASSWORD_LENGTH, max_length=256, repr=False)


def derive_key(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(
        password.encode("utf-8"), salt=salt, n=2**15, r=8, p=3, maxmem=64 * 1024**2,
    )


def token_digest(token: str) -> bytes:
    return hashlib.sha256(token.encode("utf-8")).digest()


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    return f"scrypt-v1${salt.hex()}${derive_key(password, salt).hex()}"


def current_user(request: Request) -> User:
    token = request.cookies.get(SESSION_COOKIE)
    if token:
        with database_cursor() as cursor:
            cursor.execute(
                """SELECT users.id, users.email, users.role
                   FROM auth_sessions JOIN users ON users.id = auth_sessions.user_id
                   WHERE token_hash = %s AND expires_at > UTC_TIMESTAMP()""",
                (token_digest(token),),
            )
            user = cursor.fetchone()
        if user:
            return User(**user)
    raise HTTPException(401, "Sign in required")


def require_admin(user: User = Depends(current_user)) -> User:
    if user.role != "admin":
        raise HTTPException(403, "Administrator access required")
    return user


def create_session(cursor, user_id: int, request: Request) -> str:
    token = secrets.token_urlsafe(32)
    old_token = request.cookies.get(SESSION_COOKIE)
    expires = datetime.now(timezone.utc).replace(tzinfo=None) + SESSION_DURATION
    if old_token:
        cursor.execute("DELETE FROM auth_sessions WHERE token_hash = %s", (token_digest(old_token),))
    cursor.execute(
        "INSERT INTO auth_sessions (token_hash, user_id, expires_at) VALUES (%s, %s, %s)",
        (token_digest(token), user_id, expires),
    )
    return token


def set_session_cookie(response: Response, token: str):
    response.set_cookie(
        SESSION_COOKIE, token, max_age=int(SESSION_DURATION.total_seconds()),
        httponly=True, samesite="strict", secure=os.environ.get("SESSION_COOKIE_SECURE") == "1",
    )
    response.headers["Cache-Control"] = "no-store"


@router.post("/register", status_code=201, response_model=AccountSession)
def register(data: Registration, request: Request, response: Response):
    if data.password != data.confirm_password:
        raise HTTPException(422, "Passwords do not match")
    password_hash = hash_password(data.password)
    with database_cursor() as cursor:
        try:
            cursor.execute(
                "INSERT INTO users (email, password_hash, role, full_name, phone) "
                "VALUES (%s, %s, 'customer', %s, %s)",
                (data.email, password_hash, data.full_name, data.phone),
            )
        except IntegrityError as exc:
            if exc.args[0] == 1062:
                raise HTTPException(409, "Email is already in use") from exc
            raise
        user_id = cursor.lastrowid
        token = create_session(cursor, user_id, request)
    set_session_cookie(response, token)
    return AccountSession(id=user_id, email=data.email, role="customer")


@router.post("/login", status_code=204)
def login(credentials: Credentials, request: Request, response: Response):
    with database_cursor() as cursor:
        cursor.execute(
            "SELECT id, password_hash FROM users WHERE email = %s", (credentials.email,),
        )
        account = cursor.fetchone()

    salt, expected = bytes(16), bytes(64)
    if account:
        _, salt_hex, digest_hex = account["password_hash"].split("$")
        salt, expected = bytes.fromhex(salt_hex), bytes.fromhex(digest_hex)
    if not hmac.compare_digest(derive_key(credentials.password, salt), expected) or not account:
        raise HTTPException(401, "Invalid email or password")

    with database_cursor() as cursor:
        cursor.execute("DELETE FROM auth_sessions WHERE expires_at <= UTC_TIMESTAMP()")
    with database_cursor() as cursor:
        cursor.execute("SELECT password_hash FROM users WHERE id = %s FOR UPDATE", (account["id"],))
        locked = cursor.fetchone()
        if not locked or locked["password_hash"] != account["password_hash"]:
            raise HTTPException(401, "Invalid email or password")
        token = create_session(cursor, account["id"], request)
    set_session_cookie(response, token)


def read_photo(cursor, user_id: int) -> Optional[str]:
    cursor.execute(
        "SELECT data FROM profile_image_chunks WHERE user_id = %s ORDER BY chunk_index",
        (user_id,),
    )
    photo = b"".join(row["data"] for row in cursor.fetchall())
    return base64.b64encode(photo).decode("ascii") if photo else None


def decode_photo(value: str) -> bytes:
    try:
        photo = base64.b64decode(value, validate=True)
    except (ValueError, binascii.Error) as exc:
        raise HTTPException(422, "Choose a valid profile photo") from exc
    supported_format = (
        photo.startswith((b"\xff\xd8\xff", b"\x89PNG\r\n\x1a\n"))
        or (photo.startswith(b"RIFF") and photo[8:12] == b"WEBP")
    )
    if not supported_format or len(photo) > MAX_PROFILE_IMAGE_BYTES:
        raise HTTPException(422, "Choose a JPEG, PNG or WebP photo up to 2 MB")
    return photo


@router.get("/me", response_model=AccountSession)
def me(response: Response, user: User = Depends(current_user)):
    with database_cursor() as cursor:
        photo = read_photo(cursor, user.id)
    response.headers["Cache-Control"] = "no-store"
    return AccountSession(**user.model_dump(), photo=photo)


@router.get("/profile", response_model=Profile)
def get_profile(response: Response, user: User = Depends(current_user)):
    with database_cursor() as cursor:
        cursor.execute("SELECT email, full_name, phone FROM users WHERE id = %s", (user.id,))
        profile = cursor.fetchone()
        if not profile:
            raise HTTPException(401, "Sign in required")
        profile["photo"] = read_photo(cursor, user.id)
    response.headers["Cache-Control"] = "no-store"
    return profile


@router.put("/profile", response_model=Profile)
def update_profile(profile: ProfileEdit, response: Response, user: User = Depends(current_user)):
    photo = decode_photo(profile.photo) if profile.photo is not None else None
    with database_cursor() as cursor:
        cursor.execute(
            "UPDATE users SET full_name = %s, phone = %s WHERE id = %s",
            (profile.full_name, profile.phone, user.id),
        )
        if not cursor.rowcount:
            raise HTTPException(401, "Sign in required")
        if photo is not None:
            cursor.execute("DELETE FROM profile_image_chunks WHERE user_id = %s", (user.id,))
            for index, offset in enumerate(range(0, len(photo), IMAGE_CHUNK_BYTES)):
                cursor.execute(
                    "INSERT INTO profile_image_chunks (user_id, chunk_index, data) VALUES (%s, %s, %s)",
                    (user.id, index, photo[offset:offset + IMAGE_CHUNK_BYTES]),
                )
        saved_photo = read_photo(cursor, user.id)
    response.headers["Cache-Control"] = "no-store"
    return Profile(email=user.email, full_name=profile.full_name, phone=profile.phone, photo=saved_photo)


@router.post("/password", status_code=204)
def change_password(
    change: PasswordChange, request: Request, response: Response,
    user: User = Depends(current_user),
):
    with database_cursor() as cursor:
        cursor.execute("SELECT password_hash FROM users WHERE id = %s FOR UPDATE", (user.id,))
        account = cursor.fetchone()
        cursor.execute(
            """SELECT user_id FROM auth_sessions WHERE token_hash = %s
               AND user_id = %s AND expires_at > UTC_TIMESTAMP() FOR UPDATE""",
            (token_digest(request.cookies[SESSION_COOKIE]), user.id),
        )
        if not account or not cursor.fetchone():
            raise HTTPException(401, "Sign in required")
        _, salt, expected = account["password_hash"].split("$")
        if not hmac.compare_digest(derive_key(change.current_password, bytes.fromhex(salt)), bytes.fromhex(expected)):
            raise HTTPException(403, "Incorrect current password")
        cursor.execute(
            "UPDATE users SET password_hash = %s WHERE id = %s",
            (hash_password(change.new_password), user.id),
        )
        cursor.execute("DELETE FROM auth_sessions WHERE user_id = %s", (user.id,))
    clear_session_cookie(response)


@router.post("/logout", status_code=204)
def logout(request: Request, response: Response):
    token = request.cookies.get(SESSION_COOKIE)
    if token:
        with database_cursor() as cursor:
            cursor.execute("DELETE FROM auth_sessions WHERE token_hash = %s", (token_digest(token),))
    clear_session_cookie(response)


def clear_session_cookie(response: Response):
    response.delete_cookie(
        SESSION_COOKIE, httponly=True, samesite="strict",
        secure=os.environ.get("SESSION_COOKIE_SECURE") == "1",
    )
    response.headers["Cache-Control"] = "no-store"
