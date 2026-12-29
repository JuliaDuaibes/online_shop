const express = require("express");
const { createHash } = require("node:crypto");

const { parsePathId } = require("./schemas/schemas");
const { withTransaction } = require("./database");

const {
    currentUser,
    requireAdmin
} = require("./auth");

const {
    OrderInput,
    OrderStatusInput
} = require("./schemas/orders.schemas");

const {
    readOptionMetadata
} = require("./product_options");

const router = express.Router();


// ==================== Constants ====================

const SALE_CONDITION = `
    published = 1
    AND available_for_sale = 1
    AND deleted_at IS NULL
    AND stock > 0
`;

const NEXT_STATUS = {
    new: ["preparing", "cancelled"],
    preparing: ["shipped", "cancelled"],
    shipped: ["delivered"]
};


// ==================== Helper Functions ====================

// Create an HTTP error
function orderError(status, detail) {

    const error = new Error(
        typeof detail === "string"
            ? detail
            : detail.code
    );

    error.status = status;
    error.detail = detail;

    return error;
}


// Generate SHA256 hash
function sha256(value) {

    return createHash("sha256")
        .update(value, "utf8")
        .digest();
}


// Compare strings by Unicode code points
function compareText(a, b) {

    const left = Array.from(a);
    const right = Array.from(b);

    for (
        let i = 0;
        i < Math.min(left.length, right.length);
        i++
    ) {
        const difference =
            left[i].codePointAt(0) -
            right[i].codePointAt(0);

        if (difference !== 0) {
            return difference;
        }
    }

    return left.length - right.length;
}


// Sort order items
function sortItems(items) {

    return [...items].sort((a, b) => {

        return (
            a.product_id - b.product_id ||
            compareText(a.color ?? "", b.color ?? "") ||
            compareText(a.size ?? "", b.size ?? "")
        );
    });
}


// Generate a unique key for color and size
function variantKey(item) {

    if (item.color === null && item.size === null) {
        return Buffer.alloc(0);
    }

    const value =
        `[${JSON.stringify(item.color)}, ${JSON.stringify(item.size)}]`;

    return sha256(value);
}


// Generate request hash
function requestHash(order, items) {

    const data = {
        request_key: order.request_key,

        items: items.map(item => ({
            product_id: item.product_id,
            quantity: item.quantity,
            price_minor: item.price_minor,

            ...(item.color !== null
                ? { color: item.color }
                : {}),

            ...(item.size !== null
                ? { size: item.size }
                : {})
        })),

        name: order.name,
        phone: order.phone,
        address: order.address,

        ...(order.payment_method !== null
            ? { payment_method: order.payment_method }
            : {})
    };

    return sha256(JSON.stringify(data));
}


// Check customer permissions
function requireCustomer(req, res, next) {

    if (req.user.role !== "customer") {

        return res.status(403).json({
            detail: "Customer account required"
        });
    }

    next();
}


// ==================== Place Order ====================

function orderTotal(value) {
    const total = BigInt(value);
    // Preserve large totals as exact JSON integers.
    return total > BigInt(Number.MAX_SAFE_INTEGER)
        ? JSON.rawJSON(total.toString())
        : Number(total);
}

async function placeOrder(order, user) {

    const items = sortItems(order.items);

    const uniqueItems = new Set(
        items.map(item =>
            JSON.stringify([
                item.product_id,
                item.color,
                item.size
            ])
        )
    );

    if (uniqueItems.size !== items.length) {

        throw orderError(
            422,
            "Duplicate products"
        );
    }

    const requestHashValue = requestHash(order, items);
    const requestKey = order.request_key;

    return await withTransaction(async (connection) => {

        // 1. Lock customer account
        const customers = await connection.query(
            `SELECT role FROM users
             WHERE id = ?
             FOR UPDATE`,
            [user.id]
        );

        const customer = customers[0];

        if (!customer || customer.role !== "customer") {

            throw orderError(
                403,
                "Customer account required"
            );
        }


        // 2. Check for an existing request
        const savedOrders = await connection.query(
            `SELECT id, request_hash,
                    total_minor, payment_status
             FROM orders
             WHERE customer_id = ?
             AND request_key = ?`,
            [user.id, requestKey]
        );

        const saved = savedOrders[0];

        if (saved) {

            if (
                !Buffer.from(saved.request_hash)
                    .equals(requestHashValue)
            ) {

                throw orderError(409, {
                    code: "request_conflict"
                });
            }

            return {
                id: Number(saved.id),
                total_minor: orderTotal(saved.total_minor),
                payment_status: saved.payment_status
            };
        }


        // 3. Calculate total quantity per product
        const quantities = new Map();

        for (const item of items) {

            const quantity =
                quantities.get(item.product_id) || 0;

            quantities.set(
                item.product_id,
                quantity + item.quantity
            );
        }


        // 4. Validate products and stock
        const products = new Map();

        for (const [productId, quantity] of quantities) {

            const rows = await connection.query(
                `SELECT ar, en, stock, price_minor,
                        (${SALE_CONDITION}) AS purchasable
                 FROM products
                 WHERE id = ?
                 FOR UPDATE`,
                [productId]
            );

            const product = rows[0];

            if (!product || !Number(product.purchasable)) {

                throw orderError(409, {
                    product_id: productId,
                    code: "unavailable"
                });
            }

            if (quantity > Number(product.stock)) {

                throw orderError(409, {
                    product_id: productId,
                    code: "stock_changed",
                    stock: Number(product.stock)
                });
            }

            const options = await readOptionMetadata(
                connection,
                productId
            );

            const colors = new Map(
                options.colors.map(color => [
                    color.name,
                    color
                ])
            );

            const sizes = new Set(options.sizes);

            products.set(productId, {
                product,
                colors,
                sizes
            });
        }


        // 5. Validate selected options and prices
        let total = 0n;

        for (const item of items) {

            const {
                product,
                colors,
                sizes
            } = products.get(item.product_id);

            const validColor = colors.size === 0
                ? item.color === null
                : colors.has(item.color);

            const validSize = sizes.size === 0
                ? item.size === null
                : sizes.has(item.size);

            if (!validColor || !validSize) {

                throw orderError(409, {
                    product_id: item.product_id,
                    code: "option_changed"
                });
            }

            if (
                item.price_minor !==
                Number(product.price_minor)
            ) {

                throw orderError(409, {
                    product_id: item.product_id,
                    code: "price_changed"
                });
            }

            total +=
                BigInt(product.price_minor) *
                BigInt(item.quantity);
        }


        // 6. Determine payment status
        const paymentStatus =
            order.payment_method === "visa_demo"
                ? "simulated_paid"
                : "unpaid";


        // 7. Save the order
        const result = await connection.query(
            `INSERT INTO orders (
                customer_id,
                request_key,
                request_hash,
                delivery_name,
                delivery_phone,
                delivery_address,
                total_minor,
                payment_method,
                payment_status
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
            [
                user.id,
                requestKey,
                requestHashValue,
                order.name,
                order.phone,
                order.address,
                total,
                order.payment_method,
                paymentStatus
            ]
        );

        const orderId = result.insertId;


        // 8. Save order items
        for (const item of items) {

            const {
                product,
                colors
            } = products.get(item.product_id);

            const color = colors.get(item.color) || {};

            await connection.query(
                `INSERT INTO order_items (
                    order_id,
                    product_id,
                    variant_key,
                    color,
                    color_ar,
                    color_en,
                    size,
                    quantity,
                    price_minor,
                    name_ar,
                    name_en
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
                [
                    orderId,
                    item.product_id,
                    variantKey(item),
                    item.color,
                    color.ar ?? null,
                    color.en ?? null,
                    item.size,
                    item.quantity,
                    item.price_minor,
                    product.ar,
                    product.en
                ]
            );
        }


        // 9. Deduct purchased quantities
        for (const [productId, quantity] of quantities) {

            await connection.query(
                `UPDATE products
                 SET stock = stock - ?
                 WHERE id = ?`,
                [quantity, productId]
            );
        }


        // 10. Return order information
        return {
            id: Number(orderId),
            total_minor: orderTotal(total),
            payment_status: paymentStatus
        };
    });
}


// ==================== Read Orders ====================

async function readOrders(customerId = null) {

    return await withTransaction(async (connection) => {

        let query = `
            SELECT id,
                   delivery_name,
                   delivery_phone,
                   delivery_address,
                   total_minor,
                   payment_status,
                   status,
                   created_at
            FROM orders
        `;

        const params = [];

        if (customerId !== null) {

            query += " WHERE customer_id = ?";
            params.push(customerId);
        }

        query += " ORDER BY id DESC";

        const rows = await connection.query(
            query,
            params
        );

        if (rows.length === 0) {
            return [];
        }

        const orders = rows.map(order => ({
            ...order,
            created_at: order.created_at.replace(" ", "T"),
            id: Number(order.id),
            total_minor: orderTotal(order.total_minor),
            items: []
        }));

        let itemQuery = `
            SELECT
                i.order_id,
                COALESCE(i.name_ar, p.ar) AS ar,
                COALESCE(i.name_en, p.en) AS en,
                i.quantity,
                i.price_minor,
                i.color,
                i.color_ar,
                i.color_en,
                i.size
            FROM order_items i
            JOIN products p ON p.id = i.product_id
            JOIN orders o ON o.id = i.order_id
        `;

        const itemParams = [];

        if (customerId !== null) {

            itemQuery += " WHERE o.customer_id = ?";
            itemParams.push(customerId);
        }

        itemQuery += `
            ORDER BY i.product_id, i.color, i.size
        `;

        const items = await connection.query(
            itemQuery,
            itemParams
        );

        const byId = new Map(
            orders.map(order => [
                order.id,
                order
            ])
        );

        for (const item of items) {

            const {
                order_id,
                ...details
            } = item;

            const order = byId.get(Number(order_id));

            if (order) {

                order.items.push({
                    ...details,
                    quantity: Number(details.quantity),
                    price_minor: Number(details.price_minor)
                });
            }
        }

        return orders;
    });
}


// ==================== Update Order Status ====================

async function setOrderStatus(
    orderId,
    status,
    customerId = null
) {

    return await withTransaction(async (connection) => {

        let query = `
            SELECT status
            FROM orders
            WHERE id = ?
        `;

        const params = [orderId];

        if (customerId !== null) {

            query += " AND customer_id = ?";
            params.push(customerId);
        }

        query += " FOR UPDATE";

        const rows = await connection.query(
            query,
            params
        );

        const order = rows[0];

        if (!order) {

            throw orderError(
                404,
                "Order not found"
            );
        }


        // Ignore repeated status updates
        if (status === order.status) {
            return;
        }


        // Validate status transition
        const allowedStatuses =
            NEXT_STATUS[order.status] || [];

        if (!allowedStatuses.includes(status)) {

            throw orderError(409, {
                code: "invalid_order_status"
            });
        }


        // Restore stock when cancelling
        if (status === "cancelled") {

            const items = await connection.query(
                `SELECT product_id,
                        SUM(quantity) AS quantity
                 FROM order_items
                 WHERE order_id = ?
                 GROUP BY product_id
                 ORDER BY product_id`,
                [orderId]
            );

            for (const item of items) {

                const quantity = Number(item.quantity);

                const result = await connection.query(
                    `UPDATE products
                     SET stock = stock + ?
                     WHERE id = ?
                     AND stock <= ?`,
                    [
                        quantity,
                        item.product_id,
                        999_999_999 - quantity
                    ]
                );

                if (result.affectedRows === 0) {

                    throw orderError(409, {
                        code: "stock_limit"
                    });
                }
            }
        }


        // Save the new order status
        await connection.query(
            `UPDATE orders
             SET status = ?
             WHERE id = ?`,
            [status, orderId]
        );
    });
}


// ==================== Endpoints ====================

// Place a new order
router.post(
    "/orders",
    currentUser,
    async (req, res, next) => {

        const result = OrderInput.safeParse(req.body);

        if (!result.success) {

            return res.status(422).json({
                detail: result.error.issues
            });
        }

        try {

            const order = await placeOrder(
                result.data,
                req.user
            );

            return res.json(order);

        } catch (error) {

            next(error);
        }
    }
);


// Get customer orders
router.get(
    "/orders",
    currentUser,
    requireCustomer,
    async (req, res, next) => {

        try {

            const orders = await readOrders(req.user.id);

            return res.json(orders);

        } catch (error) {

            next(error);
        }
    }
);


// Get all orders for admin
router.get(
    "/admin/orders",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        try {

            const orders = await readOrders();

            return res.json(orders);

        } catch (error) {

            next(error);
        }
    }
);


// Update order status
router.patch(
    "/admin/orders/:orderId",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        const orderId = parsePathId(req.params.orderId);

        if (!Number.isSafeInteger(orderId)) {

            return res.status(422).json({
                detail: "Invalid order ID"
            });
        }

        const result = OrderStatusInput.safeParse(req.body);

        if (!result.success) {

            return res.status(422).json({
                detail: result.error.issues
            });
        }

        try {

            await setOrderStatus(
                orderId,
                result.data.status
            );

            return res.status(204).end();

        } catch (error) {

            next(error);
        }
    }
);


// Cancel customer order
router.patch(
    "/orders/:orderId/cancel",
    currentUser,
    requireCustomer,
    async (req, res, next) => {

        const orderId = parsePathId(req.params.orderId);

        if (!Number.isSafeInteger(orderId)) {

            return res.status(422).json({
                detail: "Invalid order ID"
            });
        }

        try {

            await setOrderStatus(
                orderId,
                "cancelled",
                req.user.id
            );

            return res.status(204).end();

        } catch (error) {

            next(error);
        }
    }
);


module.exports = {
    router,
    SALE_CONDITION
};