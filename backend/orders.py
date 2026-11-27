import json
from collections import Counter
from hashlib import sha256
from typing import Annotated, Literal, Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

from .auth import User, current_user, require_admin
from .database import database_cursor
from .product_options import OptionName, read_option_metadata

router = APIRouter()
SALE_CONDITION = "published = 1 AND available_for_sale = 1 AND deleted_at IS NULL AND stock > 0"
OrderStatus = Literal["new", "preparing", "shipped", "delivered", "cancelled"]
NEXT_STATUS = {"new": {"preparing", "cancelled"}, "preparing": {"shipped", "cancelled"}, "shipped": {"delivered"}}


class OrderItem(BaseModel):
    model_config = ConfigDict(extra="forbid")
    product_id: int = Field(strict=True, ge=1, le=4_294_967_295)
    quantity: int = Field(strict=True, ge=1, le=999_999_999)
    price_minor: int = Field(strict=True, ge=1, le=100_000_000)
    color: Optional[OptionName] = None
    size: Optional[OptionName] = None

    @property
    def variant_key(self):
        if self.color is None and self.size is None:
            return b""
        return sha256(json.dumps([self.color, self.size], ensure_ascii=False).encode()).digest()


class OrderInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    request_key: UUID
    items: list[OrderItem] = Field(min_length=1, max_length=100)
    name: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]
    phone: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=40)]
    address: Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=1000)]
    payment_method: Optional[Literal["visa_demo"]] = None


class OrderStatusInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    status: OrderStatus


@router.post("/orders")
def place_order(order: OrderInput, user: User = Depends(current_user)):
    items = sorted(order.items, key=lambda item: (item.product_id, item.color or "", item.size or ""))
    if len({(item.product_id, item.color, item.size) for item in items}) != len(items):
        raise HTTPException(422, "Duplicate products")
    request_hash = sha256(order.model_copy(update={"items": items}).model_dump_json(exclude_none=True).encode()).digest()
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

        quantities = Counter()
        for item in items:
            quantities[item.product_id] += item.quantity
        products = {}
        for product_id, quantity in quantities.items():
            cursor.execute(
                f"SELECT ar, en, stock, price_minor, ({SALE_CONDITION}) AS purchasable "
                "FROM products WHERE id=%s FOR UPDATE",
                (product_id,),
            )
            product = cursor.fetchone()
            error = {"product_id": product_id}
            if not product or not product["purchasable"]:
                raise HTTPException(409, {**error, "code": "unavailable"})
            if quantity > product["stock"]:
                raise HTTPException(409, {**error, "code": "stock_changed", "stock": product["stock"]})
            options = read_option_metadata(cursor, product_id)
            products[product_id] = (product, {color["name"]: color for color in options["colors"]}, set(options["sizes"]))
        total = 0
        for item in items:
            product, colors, sizes = products[item.product_id]
            error = {"product_id": item.product_id}
            if item.color not in (colors or {None}) or item.size not in (sizes or {None}):
                raise HTTPException(409, {**error, "code": "option_changed"})
            if item.price_minor != product["price_minor"]:
                raise HTTPException(409, {**error, "code": "price_changed"})
            total += product["price_minor"] * item.quantity

        payment_status = "simulated_paid" if order.payment_method == "visa_demo" else "unpaid"
        cursor.execute(
            "INSERT INTO orders (customer_id, request_key, request_hash, delivery_name, "
            "delivery_phone, delivery_address, total_minor, payment_method, payment_status) "
            "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",
            (user.id, request_key, request_hash, order.name, order.phone, order.address,
             total, order.payment_method, payment_status),
        )
        order_id = cursor.lastrowid
        for item in items:
            product, colors, _ = products[item.product_id]
            color = colors.get(item.color, {})
            cursor.execute(
                "INSERT INTO order_items (order_id, product_id, variant_key, color, color_ar, color_en, size, quantity, price_minor, name_ar, name_en) "
                "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)",
                (order_id, item.product_id, item.variant_key, item.color, color.get("ar"), color.get("en"),
                 item.size, item.quantity, item.price_minor, product["ar"], product["en"]),
            )
        for product_id, quantity in quantities.items():
            cursor.execute(
                "UPDATE products SET stock=stock-%s WHERE id=%s",
                (quantity, product_id),
            )
        return {"id": order_id, "total_minor": total, "payment_status": payment_status}


@router.get("/orders")
def customer_orders(user: User = Depends(current_user)):
    if user.role != "customer":
        raise HTTPException(403, "Customer account required")
    return read_orders(user.id)


@router.get("/admin/orders", dependencies=[Depends(require_admin)])
def admin_orders():
    return read_orders()


def read_orders(customer_id: Optional[int] = None):
    with database_cursor() as cursor:
        query = (
            "SELECT id, delivery_name, delivery_phone, delivery_address, total_minor, "
            "payment_status, status, created_at FROM orders "
        )
        if customer_id is None:
            cursor.execute(query + "ORDER BY id DESC")
        else:
            cursor.execute(query + "WHERE customer_id=%s ORDER BY id DESC", (customer_id,))
        orders = cursor.fetchall()
        if not orders:
            return []
        item_query = (
            "SELECT i.order_id, COALESCE(i.name_ar,p.ar) AS ar, COALESCE(i.name_en,p.en) AS en, "
            "i.quantity, i.price_minor, i.color, i.color_ar, i.color_en, i.size "
            "FROM order_items i JOIN products p ON p.id=i.product_id "
            "JOIN orders o ON o.id=i.order_id "
        )
        if customer_id is None:
            cursor.execute(item_query + "ORDER BY i.product_id, i.color, i.size")
        else:
            cursor.execute(item_query + "WHERE o.customer_id=%s ORDER BY i.product_id, i.color, i.size", (customer_id,))
        by_id = {order["id"]: order for order in orders}
        for order in orders:
            order["items"] = []
        for item in cursor.fetchall():
            order = by_id.get(item.pop("order_id"))
            if order is not None:
                order["items"].append(item)
        return orders


@router.patch("/admin/orders/{order_id}", status_code=204, dependencies=[Depends(require_admin)])
def update_order_status(order_id: int, change: OrderStatusInput):
    set_order_status(order_id, change.status)


@router.patch("/orders/{order_id}/cancel", status_code=204)
def cancel_order(order_id: int, user: User = Depends(current_user)):
    if user.role != "customer":
        raise HTTPException(403, "Customer account required")
    set_order_status(order_id, "cancelled", customer_id=user.id)


def set_order_status(order_id: int, status: OrderStatus, customer_id: Optional[int] = None):
    with database_cursor() as cursor:
        if customer_id is None:
            cursor.execute("SELECT status FROM orders WHERE id=%s FOR UPDATE", (order_id,))
        else:
            cursor.execute(
                "SELECT status FROM orders WHERE id=%s AND customer_id=%s FOR UPDATE",
                (order_id, customer_id),
            )
        order = cursor.fetchone()
        if not order:
            raise HTTPException(404, "Order not found")
        if status == order["status"]:
            return
        if status not in NEXT_STATUS.get(order["status"], set()):
            raise HTTPException(409, {"code": "invalid_order_status"})
        if status == "cancelled":
            cursor.execute(
                "SELECT product_id, SUM(quantity) AS quantity FROM order_items WHERE order_id=%s "
                "GROUP BY product_id ORDER BY product_id",
                (order_id,),
            )
            for item in cursor.fetchall():
                quantity = item["quantity"]
                updated = cursor.execute(
                    "UPDATE products SET stock=stock+%s WHERE id=%s AND stock<=%s",
                    (quantity, item["product_id"], 999_999_999 - quantity),
                )
                if not updated:
                    raise HTTPException(409, {"code": "stock_limit"})
        cursor.execute("UPDATE orders SET status=%s WHERE id=%s", (status, order_id))
