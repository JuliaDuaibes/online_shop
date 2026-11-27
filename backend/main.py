import base64
import binascii
from typing import Annotated, Optional
from uuid import uuid4

from pymysql import IntegrityError

from fastapi import Depends, FastAPI, HTTPException, Request, Response
from fastapi.exception_handlers import request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator
from .auth import LOCAL_ORIGINS, require_admin, router
from .database import IMAGE_CHUNK_BYTES, database_cursor
from .orders import SALE_CONDITION, router as orders_router
from .product_options import ProductOptions, read_options, write_options

app = FastAPI(title="Online Shop")
app.include_router(router)
app.include_router(orders_router)


@app.middleware("http")
async def check_write_origin(request: Request, call_next):
    origin = request.headers.get("origin")
    if request.method in {"POST", "PUT", "PATCH", "DELETE"} and origin is not None:
        if origin not in LOCAL_ORIGINS:
            return JSONResponse({"detail": "Origin is not allowed"}, status_code=403)
    return await call_next(request)


@app.exception_handler(RequestValidationError)
async def validate_request(request: Request, exc: RequestValidationError):
    if request.url.path.startswith("/auth/"):
        return JSONResponse({"detail": "Invalid credentials input"}, status_code=422)
    for error in exc.errors():
        if error["loc"][-1] in {"image", "image_name"}:
            return JSONResponse(
                {"detail": "Choose a non-empty image with a filename up to 255 characters."},
                status_code=422,
            )
    return await request_validation_exception_handler(request, exc)


app.add_middleware(
    CORSMiddleware,
    allow_origins=LOCAL_ORIGINS,
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
    allow_headers=["Content-Type"],
)

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)]
PRODUCT_COLUMNS = (
    "ar, en, description, description_ar, description_en, price_minor, stock, published, available_for_sale, "
    "deleted_at IS NOT NULL AS deleted, category_id AS category, image_name, image"
)


class CategoryInput(BaseModel):
    ar: Name
    en: Name


class Category(CategoryInput):
    id: str


@app.get("/categories", response_model=list[Category])
def list_categories(response: Response):
    response.headers["Cache-Control"] = "no-store"
    with database_cursor() as cursor:
        cursor.execute("SELECT id, name_ar AS ar, name_en AS en FROM categories ORDER BY name_en, id")
        return cursor.fetchall()


@app.post("/categories", status_code=201, response_model=Category, dependencies=[Depends(require_admin)])
def create_category(category: CategoryInput):
    category_id = str(uuid4())
    with database_cursor() as cursor:
        try:
            cursor.execute(
                "INSERT INTO categories (id, name_ar, name_en) VALUES (%s, %s, %s)",
                (category_id, category.ar, category.en),
            )
        except IntegrityError as exc:
            if exc.args[0] == 1062:
                raise HTTPException(409, "A category already uses that Arabic or English name.") from exc
            raise
    return Category(id=category_id, **category.model_dump())


class ProductInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    ar: Name
    en: Name
    description: str = Field(default="", max_length=16000)
    description_ar: Optional[str] = Field(default=None, max_length=16000)
    description_en: Optional[str] = Field(default=None, max_length=16000)
    price_minor: int = Field(strict=True, ge=1, le=100_000_000)
    stock: int = Field(strict=True, ge=0, le=999_999_999)
    expected_stock: Optional[int] = Field(default=None, strict=True, ge=0, le=999_999_999, exclude=True)
    published: bool = True
    available_for_sale: bool = True
    category: str = Field(min_length=1, max_length=36, pattern=r"^[a-z0-9-]+$")
    image_name: Optional[str] = Field(default=None, max_length=255)
    image: Optional[str] = None
    options: Optional[ProductOptions] = None

    @field_validator("image")
    @classmethod
    def validate_image(cls, value: Optional[str]) -> Optional[str]:
        if value is None:
            return None
        try:
            image = base64.b64decode(value, validate=True)
        except (ValueError, binascii.Error) as exc:
            raise ValueError("Image must be base64 encoded") from exc
        if not image:
            raise ValueError("Image must not be empty")
        return value


class Product(ProductInput):
    id: int
    deleted: bool


class ProductAvailability(BaseModel):
    model_config = ConfigDict(extra="forbid")
    available_for_sale: bool = Field(strict=True)


def write_product(cursor, sql, values):
    try:
        cursor.execute(sql, values)
    except IntegrityError as exc:
        if exc.args[0] == 1452:
            raise HTTPException(422, "Choose an existing category.") from exc
        raise


def encode_product(cursor, row):
    image = row["image"]
    if image is None:
        cursor.execute(
            "SELECT data FROM product_image_chunks WHERE product_id=%s ORDER BY chunk_index",
            (row["id"],),
        )
        image = b"".join(chunk["data"] for chunk in cursor.fetchall()) or None
    if image is not None:
        row["image"] = base64.b64encode(image).decode("ascii")
    row["options"] = read_options(cursor, row["id"])
    return row


@app.get("/products", response_model=list[Product])
def list_products(response: Response):
    return read_products(response, f"WHERE {SALE_CONDITION}")


@app.get("/admin/products", response_model=list[Product], dependencies=[Depends(require_admin)])
def list_admin_products(response: Response):
    return read_products(response)


def read_products(response: Response, condition: str = ""):
    response.headers["Cache-Control"] = "no-store"
    with database_cursor() as cursor:
        cursor.execute(f"SELECT id, {PRODUCT_COLUMNS} FROM products {condition} ORDER BY id")
        products = cursor.fetchall()
        return [encode_product(cursor, product) for product in products]


@app.post("/products", status_code=201, response_model=Product, dependencies=[Depends(require_admin)])
def create_product(product: ProductInput):
    return save_product(product)


@app.put("/products/{product_id}", response_model=Product, dependencies=[Depends(require_admin)])
def update_product(product_id: int, product: ProductInput):
    return save_product(product, product_id)


@app.patch("/products/{product_id}/availability", status_code=204, dependencies=[Depends(require_admin)])
def update_product_availability(product_id: int, change: ProductAvailability):
    with database_cursor() as cursor:
        cursor.execute(
            "UPDATE products SET available_for_sale=%s WHERE id=%s AND deleted_at IS NULL AND published=1",
            (change.available_for_sale, product_id),
        )
        if cursor.rowcount == 0:
            raise HTTPException(404, "Published product not found")
    return Response(status_code=204)


@app.delete("/products/{product_id}", status_code=204, dependencies=[Depends(require_admin)])
def delete_product(product_id: int):
    with database_cursor() as cursor:
        cursor.execute(
            "UPDATE products SET deleted_at=COALESCE(deleted_at, CURRENT_TIMESTAMP) WHERE id=%s",
            (product_id,),
        )
        if cursor.rowcount == 0:
            raise HTTPException(404, "Product not found")
    return Response(status_code=204)


def save_product(product: ProductInput, product_id: Optional[int] = None):
    fields = product.model_dump(exclude={"image", "image_name", "options"})
    fields["category_id"] = fields.pop("category")
    if product.image is not None:
        fields["image_name"] = product.image_name
        fields["image"] = None
    columns = ", ".join(fields)
    values = tuple(fields.values())
    with database_cursor() as cursor:
        if product_id is None:
            placeholders = ", ".join(["%s"] * len(fields))
            sql = f"INSERT INTO products ({columns}) VALUES ({placeholders})"
        else:
            cursor.execute(
                "SELECT stock FROM products WHERE id=%s AND deleted_at IS NULL FOR UPDATE",
                (product_id,),
            )
            existing = cursor.fetchone()
            if existing is None:
                raise HTTPException(404, "Product not found")
            if product.expected_stock is not None:
                if product.stock == product.expected_stock:
                    fields.pop("stock")
                elif existing["stock"] != product.expected_stock:
                    raise HTTPException(409, "Stock changed. Reopen the product before editing stock.")
            for field in ("published", "available_for_sale", "description_ar", "description_en"):
                if field not in product.model_fields_set:
                    fields.pop(field)
            assignments = ", ".join(f"{field}=%s" for field in fields)
            sql = f"UPDATE products SET {assignments} WHERE id=%s"
            values = (*fields.values(), product_id)
        write_product(cursor, sql, values)
        if cursor.rowcount == 0:
            raise HTTPException(404, "Product not found")
        if product_id is None:
            product_id = cursor.lastrowid
        if product.image is not None:
            image = base64.b64decode(product.image)
            cursor.execute("DELETE FROM product_image_chunks WHERE product_id=%s", (product_id,))
            for index, offset in enumerate(range(0, len(image), IMAGE_CHUNK_BYTES)):
                cursor.execute(
                    "INSERT INTO product_image_chunks (product_id, chunk_index, data) VALUES (%s, %s, %s)",
                    (product_id, index, image[offset:offset + IMAGE_CHUNK_BYTES]),
                )
        if product.options is not None:
            write_options(cursor, product_id, product.options)
        cursor.execute(f"SELECT id, {PRODUCT_COLUMNS} FROM products WHERE id=%s", (product_id,))
        return encode_product(cursor, cursor.fetchone())
