const { z } = require("zod");
const { ProductOptions } = require("../product_options");

// Define a schema for the Name field
// Reject non-decimal forms such as "1e2" before selecting a row.
function parsePathId(value) {
    const decimal = value.trim();
    return /^[+-]?\d+(?:\.0+)?$/.test(decimal) ? Number(decimal) : NaN;
}

const Name = z.string().trim().min(1).max(255);

// Define the category input schema
const CategoryInput = z.object({
    ar: Name,
    en: Name
});

// Extend CategoryInput by adding an ID
const Category = CategoryInput.extend({
    id: z.string()
});

// Define the product input schema
// Product creation and editing allow Pydantic's boolean inputs.
const productFlag = z.preprocess(value => {
    if (value === 1 || (typeof value === "string" && /^(1|yes|true|on|y|t)$/i.test(value))) return true;
    if (value === 0 || (typeof value === "string" && /^(0|no|false|off|n|f)$/i.test(value))) return false;
    return value;
}, z.boolean());

const ProductInput = z.strictObject({
    ar: Name,
    en: Name,

    description: z.string().max(16000).default(""),

    description_ar: z.string().max(16000).nullable().default(null),

    description_en: z.string().max(16000).nullable().default(null),

    price_minor: z.number().int().min(1).max(100_000_000),

    stock: z.number().int().min(0).max(999_999_999),

    expected_stock: z.number().int().min(0).max(999_999_999).nullable().default(null),

    published: productFlag.default(true),

    available_for_sale: productFlag.default(true),

    category: z.string().min(1).max(36).regex(/^[a-z0-9-]+$/),

    image_name: z.string().max(255).nullable().default(null),

    image: z.string().nullable().default(null).refine((value) => {
        if (value === null) {
            return true;
        }

        const decoded = Buffer.from(value, "base64");

        return decoded.length > 0 &&
            decoded.toString("base64") === value;
    }, {
        message: "Image must be valid non-empty Base64"
    }),

    options: ProductOptions.nullable().default(null)
});

// Extend ProductInput by adding product ID and deletion status
const Product = ProductInput.extend({
    id: z.number().int(),
    deleted: z.boolean()
});

// Define the product availability schema
const ProductAvailability = z.strictObject({
    available_for_sale: z.boolean()
});

module.exports = { parsePathId, CategoryInput, Category, ProductInput, Product, ProductAvailability };

