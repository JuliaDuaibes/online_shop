const { withTransaction, IMAGE_CHUNK_BYTES } = require("./database");
const express = require("express");
const { CategoryInput, Product, ProductInput, ProductAvailability } = require("./schemas/schemas");
const { randomUUID } = require("node:crypto");
const cookieParser = require("cookie-parser");
const {readOptions , writeOptions} = require("./product_options")
const{
  router: authRouter,
  currentUser,
  requireAdmin,
  LOCAL_ORIGINS
} = require("./auth");


const app = express();

app.use(express.json({limit:"3mb"}));
app.use(cookieParser());

app.use("/auth", authRouter);

const PRODUCT_COLUMNS = 
`ar ,
 en ,
description ,
description_ar ,
description_en ,
price_minor ,
stock ,
published, 
available_for_sale , 
deleted_at IS NOT NULL AS deleted ,
category_id AS category, 
image_name , 
image`; 

//get image
async function encodeProduct(connection , row){
  let image = row.image;

  if(image == null){
    const chunks = await connection.query(
      'SELECT data FROM product_image_chunks WHERE product_id = ? ORDER BY chunk_index',
      [row.id]
    );

    image = Buffer.concat( chunks.map(chunk => chunk.data));
  }
  return {
    ...row,
    id: Number(row.id),
    image: image && image.length > 0 ? image.toString("base64") : null,
    options: await readOptions(connection, row.id)
  };
}

async function readProducts(condition = " "){
  return await withTransaction(async (connection) => {
    const rows =await connection.query(
      `SELECT id, ${PRODUCT_COLUMNS}
      FROM products ${condition}
      ORDER BY id`
    );

    const products = [];
    for (const row of rows){
      const product = await encodeProduct( connection , row);
      products.push(product);
    }
    return products;
  });
}

// Execute a product query and handle invalid category errors.
async function writeProduct(connection, sql, params) {

    try {
        return await connection.query(sql, params);

    } catch (error) {

        if (error.errno === 1452) {
            const categoryError = new Error(
                "Choose a valid category"
            );

            categoryError.status = 422;

            throw categoryError;
        }

        throw error;
    }
}

// Create or update a product
async function saveProduct(product,productId = null,originalBody = product) {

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
            if (expected_stock !== null &&
                expected_stock !== undefined) {

                if (fields.stock === expected_stock) {

                    delete fields.stock;

                } else if (
                    Number(existing.stock) !== expected_stock
                ) {

                    const error = new Error(
                        "Stock has changed. Refresh and try again."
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
// Get all categories
app.get("/categories", async (req, res) => {
try{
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

    res.json(categories);
  }catch (error) {
    console.error(error);

    res.status(503).json({ 
      error: "Service Unavailable" 
    });
  }
});

// Create a new category
async function createCategory(req, res) {

  const result = CategoryInput.safeParse(req.body);

  if (!result.success) {
    return res.status(422).json({ 
      detail: "Invalid category input" 
    });
  }
  const category = result.data;
  const categoryId = randomUUID();

  try{
    await withTransaction(
      async (connection) => {
        await connection.query(
          `INSERT INTO categories (id, name_ar, name_en)
           VALUES (?, ?, ?)`,
          [categoryId, category.ar, category.en]
        );
      });
      return res.status(201).json({
         id: categoryId,
         ar: category.ar,
         en: category.en
      });
  }catch (error) {
   if(error.errno === 1062) {
      return res.status(409).json({
        detail: "Category already exists"
      });
   }
   console.error(error);
    return res.status(503).json({
      error: "Service Unavailable"
    });
  }
}
// Define the route for creating a new category
app.post("/categories", currentUser, requireAdmin, createCategory);


//Get products available for customers
app.get("/products",async (req ,res ,next) => {

  try {
    const products = await readProducts(
      `WHERE published = 1
      AND available_for_sale = 1
      AND deleted_at IS NULL`
    );
     res.set("Cache-Control", "no-store");

     return res.json(products);

  }catch (error){
    next(error);
  }
})
//Get all products for admain
app.get("/admin/products",currentUser,requireAdmin, async (req ,res , next) =>{
  try{
    const products = await readProducts();

    res.set("Cache-Control", "no-store");

    return res.json(products);
  }catch(error){
    next(error);
  }

})

// Error handling middleware
app.use((error, req, res, next) => {
    if (res.headersSent) {
        return next(error);
    }

    console.error(error);

    if ([401, 403, 413, 422].includes(error.status)) {
        return res.status(error.status).json({
            detail: error.message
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

app.listen(8000, "127.0.0.1", () => {
    console.log("Server running on http://127.0.0.1:8000");
});