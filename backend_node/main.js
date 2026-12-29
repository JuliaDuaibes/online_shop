const { withTransaction, IMAGE_CHUNK_BYTES } = require("./database");
const express = require("express");
const cors = require("cors");
const {
    parsePathId,
    CategoryInput,
    ProductInput,
    ProductAvailability
} = require("./schemas/schemas");

const { randomUUID } = require("node:crypto");
const cookieParser = require("cookie-parser");

const {
    readOptions,
    writeOptions
} = require("./product_options");

const {
    router: authRouter,
    currentUser,
    requireAdmin,
    LOCAL_ORIGINS
} = require("./auth");

const {
  router: ordersRouter,
  SALE_CONDITION
} = require("./orders");

const app = express();

function validationDetail(issues) {
    if (issues.some(issue => ["image", "image_name"].includes(issue.path.at(-1)))) {
        return "Choose a non-empty image with a filename up to 255 characters.";
    }
    return issues;
}

// Validate the origin of write requests
app.use((req, res, next) => {

    const writeMethods = [
        "POST",
        "PUT",
        "PATCH",
        "DELETE"
    ];

    const origin = req.headers.origin;

    if (
        writeMethods.includes(req.method) &&
        origin !== undefined &&
        !LOCAL_ORIGINS.includes(origin)
    ) {
        return res.status(403).json({
            detail: "Origin is not allowed"
        });
    }

    next();
});

// Configure CORS
app.use(cors({
    origin: LOCAL_ORIGINS,
    credentials: true,
    methods: [
        "GET",
        "POST",
        "PUT",
        "PATCH",
        "DELETE",
        "OPTIONS"
    ],
    allowedHeaders: ["Content-Type"]
}));

// Parse JSON requests
app.use(express.json({ limit: "40mb" }));

// Parse cookies
app.use(cookieParser());

// Authentication routes
app.use("/auth", authRouter);

//orders routes
app.use(ordersRouter);


// ==================== Constants ====================

const PRODUCT_COLUMNS = `
    ar,
    en,
    description,
    description_ar,
    description_en,
    price_minor,
    stock,
    published,
    available_for_sale,
    deleted_at IS NOT NULL AS deleted,
    category_id AS category,
    image_name,
    image
`;


// ==================== Product Functions ====================

// Prepare product data, images, and options
async function encodeProduct(connection, row) {

    let image = row.image;

    if (image == null) {

        const chunks = await connection.query(
            `SELECT data
             FROM product_image_chunks
             WHERE product_id = ?
             ORDER BY chunk_index`,
            [row.id]
        );

        image = Buffer.concat(
            chunks.map(chunk => chunk.data)
        );
    }

    return {
        ...row,

        id: Number(row.id),

        price_minor: Number(row.price_minor),

        stock: Number(row.stock),

        published: Boolean(row.published),

        available_for_sale: Boolean(row.available_for_sale),

        deleted: Boolean(row.deleted),

        image: image && image.length > 0
            ? image.toString("base64")
            : null,

        options: await readOptions(connection, row.id)
    };
}


// Read products from the database
async function readProducts(condition = "") {

    return await withTransaction(async (connection) => {

        const rows = await connection.query(
            `SELECT id, ${PRODUCT_COLUMNS}
             FROM products ${condition}
             ORDER BY id`
        );

        const products = [];

        for (const row of rows) {

            const product = await encodeProduct(
                connection,
                row
            );

            products.push(product);
        }

        return products;
    });
}


// Execute a product query and handle invalid category errors
async function writeProduct(connection, sql, params) {

    try {

        return await connection.query(sql, params);

    } catch (error) {

        if (error.errno === 1452) {

            const categoryError = new Error(
                "Choose an existing category."
            );

            categoryError.status = 422;

            throw categoryError;
        }

        throw error;
    }
}


// Create or update a product
async function saveProduct(
    product,
    productId = null,
    originalBody = product
) {

    const {
        image,
        image_name,
        options,
        expected_stock,
        category,
        ...fields
    } = product;

    fields.category_id = category;

    if (image !== null && image !== undefined) {

        fields.image_name = image_name;
        fields.image = null;
    }

    return await withTransaction(async (connection) => {

        // 1. Add a new product
        if (productId === null) {

            const columns = Object.keys(fields);
            const values = Object.values(fields);

            const placeholders = columns
                .map(() => "?")
                .join(", ");

            const result = await writeProduct(
                connection,
                `INSERT INTO products (${columns.join(", ")})
                 VALUES (${placeholders})`,
                values
            );

            productId = Number(result.insertId);

        } else {

            // 2. Check if the product exists
            const rows = await connection.query(
                `SELECT stock
                 FROM products
                 WHERE id = ?
                 AND deleted_at IS NULL
                 FOR UPDATE`,
                [productId]
            );

            const existing = rows[0];

            if (!existing) {

                const error = new Error("Product not found");

                error.status = 404;

                throw error;
            }

            // 3. Protect stock from concurrent changes
            if (
                expected_stock !== null &&
                expected_stock !== undefined
            ) {

                if (fields.stock === expected_stock) {

                    delete fields.stock;

                } else if (
                    Number(existing.stock) !== expected_stock
                ) {

                    const error = new Error(
                        "Stock changed. Reopen the product before editing stock."
                    );

                    error.status = 409;

                    throw error;
                }
            }

            // 4. Preserve omitted optional fields
            const optionalFields = [
                "published",
                "available_for_sale",
                "description_ar",
                "description_en"
            ];

            for (const field of optionalFields) {

                if (!Object.hasOwn(originalBody, field)) {

                    delete fields[field];
                }
            }

            // 5. Update the existing product
            const columns = Object.keys(fields);

            const assignments = columns
                .map(column => `${column} = ?`)
                .join(", ");

            const values = Object.values(fields);

            await writeProduct(
                connection,
                `UPDATE products
                 SET ${assignments}
                 WHERE id = ?
                 AND deleted_at IS NULL`,
                [...values, productId]
            );
        }

        // 6. Save the main product image
        if (image !== null && image !== undefined) {

            const imageBuffer = Buffer.from(image, "base64");

            await connection.query(
                `DELETE FROM product_image_chunks
                 WHERE product_id = ?`,
                [productId]
            );

            let index = 0;

            for (
                let offset = 0;
                offset < imageBuffer.length;
                offset += IMAGE_CHUNK_BYTES
            ) {

                const chunk = imageBuffer.subarray(
                    offset,
                    offset + IMAGE_CHUNK_BYTES
                );

                await connection.query(
                    `INSERT INTO product_image_chunks
                     (product_id, chunk_index, data)
                     VALUES (?, ?, ?)`,
                    [productId, index, chunk]
                );

                index++;
            }
        }

        // 7. Save product options
        if (options !== null && options !== undefined) {

            await writeOptions(
                connection,
                productId,
                options
            );
        }

        // 8. Return the saved product
        const rows = await connection.query(
            `SELECT id, ${PRODUCT_COLUMNS}
             FROM products
             WHERE id = ?`,
            [productId]
        );

        return await encodeProduct(connection, rows[0]);
    });
}


// ==================== Categories ====================

// Get all categories
app.get("/categories", async (req, res, next) => {

    try {

        const categories = await withTransaction(
            async (connection) => {

                return await connection.query(
                    `SELECT id, name_ar AS ar, name_en AS en
                     FROM categories
                     ORDER BY name_en, id`
                );
            }
        );

        res.set("Cache-Control", "no-store");

        return res.json(categories);

    } catch (error) {

        next(error);
    }
});


// Create a new category
async function createCategory(req, res, next) {

    const result = CategoryInput.safeParse(req.body);

    if (!result.success) {

        return res.status(422).json({
            detail: "Invalid category input"
        });
    }

    const category = result.data;
    const categoryId = randomUUID();

    try {

        await withTransaction(async (connection) => {

            await connection.query(
                `INSERT INTO categories
                 (id, name_ar, name_en)
                 VALUES (?, ?, ?)`,
                [categoryId, category.ar, category.en]
            );
        });

        return res.status(201).json({
            id: categoryId,
            ar: category.ar,
            en: category.en
        });

    } catch (error) {

        if (error.errno === 1062) {

            return res.status(409).json({
                detail: "A category already uses that Arabic or English name."
            });
        }

        next(error);
    }
}


// Define the route for creating a new category
app.post(
    "/categories",
    currentUser,
    requireAdmin,
    createCategory
);


// ==================== Products ====================

// Get products available for customers
app.get("/products", async (req, res, next) => {

    try {

        const products = await readProducts(
            `WHERE ${SALE_CONDITION}`
        );

        res.set("Cache-Control", "no-store");

        return res.json(products);

    } catch (error) {

        next(error);
    }
});


// Get all products for admin
app.get(
    "/admin/products",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        try {

            const products = await readProducts();

            res.set("Cache-Control", "no-store");

            return res.json(products);

        } catch (error) {

            next(error);
        }
    }
);


// Create a new product
app.post(
    "/products",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        const result = ProductInput.safeParse(req.body);

        if (!result.success) {

            return res.status(422).json({
                detail: validationDetail(result.error.issues)
            });
        }

        try {

            const product = await saveProduct(
                result.data,
                null,
                req.body
            );

            return res.status(201).json(product);

        } catch (error) {

            next(error);
        }
    }
);


// Update an existing product
app.put(
    "/products/:id",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        const productId = parsePathId(req.params.id);

        if (!Number.isSafeInteger(productId)) {

            return res.status(422).json({
                detail: "Invalid product ID"
            });
        }

        const result = ProductInput.safeParse(req.body);

        if (!result.success) {

            return res.status(422).json({
                detail: validationDetail(result.error.issues)
            });
        }

        try {

            const product = await saveProduct(
                result.data,
                productId,
                req.body
            );

            return res.json(product);

        } catch (error) {

            next(error);
        }
    }
);


// Update product availability
app.patch(
    "/products/:id/availability",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        const productId = parsePathId(req.params.id);

        if (!Number.isSafeInteger(productId)) {

            return res.status(422).json({
                detail: "Invalid product ID"
            });
        }

        const result = ProductAvailability.safeParse(req.body);

        if (!result.success) {

            return res.status(422).json({
                detail: validationDetail(result.error.issues)
            });
        }

        try {

            await withTransaction(async (connection) => {

                const rows = await connection.query(
                    `SELECT id
                     FROM products
                     WHERE id = ?
                     AND deleted_at IS NULL
                     AND published = 1
                     FOR UPDATE`,
                    [productId]
                );

                if (rows.length === 0) {

                    const error = new Error(
                        "Published product not found"
                    );

                    error.status = 404;

                    throw error;
                }

                await connection.query(
                    `UPDATE products
                     SET available_for_sale = ?
                     WHERE id = ?`,
                    [
                        result.data.available_for_sale,
                        productId
                    ]
                );
            });

            return res.status(204).end();

        } catch (error) {

            next(error);
        }
    }
);


// Soft delete a product
app.delete(
    "/products/:id",
    currentUser,
    requireAdmin,
    async (req, res, next) => {

        const productId = parsePathId(req.params.id);

        if (!Number.isSafeInteger(productId)) {

            return res.status(422).json({
                detail: "Invalid product ID"
            });
        }

        try {

            await withTransaction(async (connection) => {

                const rows = await connection.query(
                    `SELECT id
                     FROM products
                     WHERE id = ?
                     FOR UPDATE`,
                    [productId]
                );

                if (rows.length === 0) {

                    const error = new Error(
                        "Product not found"
                    );

                    error.status = 404;

                    throw error;
                }

                await connection.query(
                    `UPDATE products
                     SET deleted_at = COALESCE(
                         deleted_at,
                         CURRENT_TIMESTAMP
                     )
                     WHERE id = ?`,
                    [productId]
                );
            });

            return res.status(204).end();

        } catch (error) {

            next(error);
        }
    }
);


// ==================== Error Handling ====================

// Global error handling middleware
app.use((error, req, res, next) => {

    if (res.headersSent) {

        return next(error);
    }

    // Avoid logging sensitive request bodies
    console.error(error.name, error.code || error.status || "");

    if (error.type === "entity.parse.failed") {

        return res.status(400).json({
            detail: "Invalid JSON body"
        });
    }

    if (error.type === "entity.too.large") {

        return res.status(413).json({
            detail: "Request body is too large"
        });
    }

    if (
        [400, 401, 403, 404, 409, 413, 422, 503]
            .includes(error.status)
    ) {

        return res.status(error.status).json({
            detail: error.detail ?? error.message
        });
    }

    if (error.sqlState || error.name === "SqlError") {

        return res.status(503).json({
            detail: "Shop database is unavailable"
        });
    }

    return res.status(500).json({
        detail: "Internal server error"
    });
});


// ==================== Start Server ====================

app.listen(8000, "127.0.0.1", (error) => {
    if (error) {
        console.error(error.code === "EADDRINUSE"
            ? "Port 8000 is already in use. Stop the existing server before restarting."
            : `Server startup failed: ${error.message}`);
        process.exitCode = 1;
        return;
    }

    console.log(
        "Server running on http://127.0.0.1:8000"
    );
});
