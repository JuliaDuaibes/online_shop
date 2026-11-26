import argparse
import getpass
import warnings
from typing import Literal

import pymysql
from fastapi import HTTPException
from pydantic import ValidationError

from .auth import Credentials, MIN_PASSWORD_LENGTH, User, hash_password
from .database import database_cursor


def _create_user(credentials: Credentials, role: Literal["admin", "customer"]) -> User:
    if len(credentials.password) < MIN_PASSWORD_LENGTH:
        raise HTTPException(422, f"Use at least {MIN_PASSWORD_LENGTH} characters for the password")
    password_hash = hash_password(credentials.password)
    with database_cursor() as cursor:
        try:
            cursor.execute(
                "INSERT INTO users (email, password_hash, role) VALUES (%s, %s, %s)",
                (credentials.email, password_hash, role),
            )
        except pymysql.IntegrityError as exc:
            if exc.args[0] == 1062:
                raise HTTPException(409, "Email is already in use") from exc
            raise
        return User(id=cursor.lastrowid, email=credentials.email, role=role)


def create_account(role: Literal["admin", "customer"]) -> User:
    parser = argparse.ArgumentParser(description=f"Create a local shop {role}")
    parser.add_argument("email")
    args = parser.parse_args()

    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", getpass.GetPassWarning)
            password = getpass.getpass(f"{role.capitalize()} password: ")
            confirmation = getpass.getpass("Confirm password: ")
        if password != confirmation:
            parser.exit(1, "Passwords do not match.\n")
        return _create_user(Credentials(email=args.email, password=password), role)
    except (getpass.GetPassWarning, EOFError):
        parser.exit(1, "Run this command in a terminal with hidden password input.\n")
    except ValidationError:
        parser.exit(1, "Enter a valid email and a password of 12–256 characters.\n")
    except HTTPException as exc:
        parser.exit(1, f"{exc.detail}\n")
