from hashlib import sha256
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from .auth import User, current_user
from .database import database_cursor

router = APIRouter()
SALE_CONDITION = "published = 1 AND available_for_sale = 1 AND deleted_at IS NULL AND stock > 0"


class OrderItem(BaseModel):
    model_config = ConfigDict(extra="forbid")
    product_id: int = Field(strict=True, ge=1, le=4_294_967_295)
    quantity: int = Field(strict=True, ge=1, le=999_999_999)
    price_minor: int = Field(strict=True, ge=1, le=100_000_000)


class OrderInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    request_key: UUID
    items: list[OrderItem] = Field(min_length=1, max_length=100)
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]
    phone: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
    address: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]


@router.post("/orders")
def place_order(order: OrderInput, user: User = Depends(current_user)):
    items = sorted(order.items, key=lambda item: item.product_id)
    if len({item.product_id for item in items}) != len(items):
        raise HTTPException(422, "Duplicate products")
    request_hash = sha256(order.model_copy(update={"items": items}).model_dump_json().encode()).digest()
    request_key = str(order.request_key)
    with database_cursor() as cursor:
        # Serialize retries for this customer before checking the request key.
        cursor.execute("SELECT role FROM users WHERE id=%s FOR UPDATE", (user.id,))
        customer = cursor.fetchone()
        if not customer or customer["role"] != "customer":
            raise HTTPException(403, "Customer account required")
        cursor.execute(
            "SELECT id, request_hash, total_minor, payment_status FROM orders "
            "WHERE customer_id=%s AND request_key=%s",
            (user.id, request_key),
        )
        saved = cursor.fetchone()
        if saved:
            if saved.pop("request_hash") != request_hash:
                raise HTTPException(409, {"code": "request_conflict"})
            return saved

        total = 0
        for item in items:
            cursor.execute(
                f"SELECT stock, price_minor, ({SALE_CONDITION}) AS purchasable "
                "FROM products WHERE id=%s FOR UPDATE",
                (item.product_id,),
            )
            product = cursor.fetchone()
            error = {"product_id": item.product_id}
            if not product or not product["purchasable"]:
                raise HTTPException(409, {**error, "code": "unavailable"})
            if item.quantity > product["stock"]:
                raise HTTPException(409, {**error, "code": "stock_changed", "stock": product["stock"]})
            if item.price_minor != product["price_minor"]:
                raise HTTPException(409, {**error, "code": "price_changed"})
            total += product["price_minor"] * item.quantity

        cursor.execute(
            "INSERT INTO orders (customer_id, request_key, request_hash, delivery_name, "
            "delivery_phone, delivery_address, total_minor) VALUES (%s,%s,%s,%s,%s,%s,%s)",
            (user.id, request_key, request_hash, order.name, order.phone, order.address, total),
        )
        order_id = cursor.lastrowid
        for item in items:
            cursor.execute(
                "INSERT INTO order_items (order_id, product_id, quantity, price_minor) VALUES (%s,%s,%s,%s)",
                (order_id, item.product_id, item.quantity, item.price_minor),
            )
            cursor.execute(
                "UPDATE products SET stock=stock-%s WHERE id=%s",
                (item.quantity, item.product_id),
            )
        return {"id": order_id, "total_minor": total, "payment_status": "unpaid"}
