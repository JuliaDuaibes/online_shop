const { z } = require("zod");
const { ProductOptions } = require("../product_options");

// Define a schema for the Name field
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
const ProductInput = z.strictObject({
    ar: Name,
    en: Name,

    description: z.string().max(16000).default(""),

    description_ar: z.string().max(16000).nullable().default(null),

    description_en: z.string().max(16000).nullable().default(null),

    price_minor: z.number().int().min(1).max(100_000_000),

    stock: z.number().int().min(0).max(999_999_999),

    expected_stock: z.number().int().min(0).max(999_999_999).nullable().default(null),

    published: z.boolean().default(true),

    available_for_sale: z.boolean().default(true),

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

module.exports = { CategoryInput, Category, ProductInput, Product, ProductAvailability };

