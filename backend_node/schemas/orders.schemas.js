const { z } = require("zod");

const OptionName = z.string().trim().min(1).max(64);

const OrderStatus = z.enum([
    "new",
    "preparing",
    "shipped",
    "delivered",
    "cancelled"
]);

// Validate each item in the order
const OrderItem = z.strictObject({

    product_id: z.number().int()
        .min(1).max(4_294_967_295),

    quantity: z.number().int()
        .min(1).max(999_999_999),

    price_minor: z.number().int()
        .min(1).max(100_000_000),

    color: OptionName.nullable().default(null),

    size: OptionName.nullable().default(null)
});

// Validate the order information
const OrderInput = z.strictObject({

    request_key: z.string().transform(value => {
        const hex = value.replace(/^urn:uuid:/i, "").replace(/^\{(.*)\}$/, "$1");
        return hex.replace(/^([a-f0-9]{8})([a-f0-9]{4})([a-f0-9]{4})([a-f0-9]{4})([a-f0-9]{12})$/i,
            "$1-$2-$3-$4-$5").toLowerCase();
    }).pipe(z.guid()),

    items: z.array(OrderItem).min(1).max(100),

    name: z.string().trim().min(1).max(150),

    phone: z.string().trim().min(1).max(40),

    address: z.string().trim().min(1).max(1000),

    payment_method: z.literal("visa_demo")
        .nullable().default(null)
});

// Validate order status changes
const OrderStatusInput = z.strictObject({

    status: OrderStatus
});

module.exports = {
    OrderItem,
    OrderInput,
    OrderStatus,
    OrderStatusInput
};