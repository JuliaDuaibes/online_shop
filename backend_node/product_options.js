const { z } = require("zod");
const { IMAGE_CHUNK_BYTES } = require("./database");

// Define product options limits
const MAX_PHOTOS = 8;
const MAX_COLORS = 12;
const MAX_SIZES = 24;
const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
const MAX_PRODUCT_IMAGE_BYTES = 20 * 1024 * 1024;

// Validate color and size names
const OptionName = z.string().trim().min(1).max(64);

// Define the product photo schema
const ProductPhoto = z.strictObject({
    image_name: z.string().trim().min(1).max(255),

    image: z.string()
        .min(4)
        .max(4 * Math.ceil(MAX_IMAGE_BYTES / 3))
        .refine((value) => {
            const decoded = Buffer.from(value, "base64");

            return decoded.length > 0 &&
                   decoded.length <= MAX_IMAGE_BYTES &&
                   decoded.toString("base64") === value;
        }, {
            message: "Invalid Base64 or photo exceeds 5 MB"
        })
});

// Define the product color schema
const ProductColor = z.strictObject({
    name: OptionName,
    ar: OptionName.nullable().default(null),
    en: OptionName.nullable().default(null),
    photo: ProductPhoto
});

// Define the product options schema
const ProductOptions = z.strictObject({
    gallery: z.array(ProductPhoto).max(MAX_PHOTOS).default([]),
    colors: z.array(ProductColor).max(MAX_COLORS).default([]),
    sizes: z.array(OptionName).max(MAX_SIZES).default([])
}).refine((options) => {

    const sizes = options.sizes
        .map(size => size.toLowerCase());

    const colors = options.colors
        .map(color => color.name.toLowerCase());

    const colorsAr = options.colors
        .filter(color => color.ar !== null)
        .map(color => color.ar.toLowerCase());

    const colorsEn = options.colors
        .filter(color => color.en !== null)
        .map(color => color.en.toLowerCase());

    return new Set(sizes).size === sizes.length &&
           new Set(colors).size === colors.length &&
           new Set(colorsAr).size === colorsAr.length &&
           new Set(colorsEn).size === colorsEn.length;

}, {
    message: "Color and size names must be unique"
}).refine((options) => {

    const photos = [
        ...options.gallery,
        ...options.colors.map(color => color.photo)
    ];

    const totalBytes = photos.reduce((sum, photo) => {
        return sum + Buffer.from(photo.image, "base64").length;
    }, 0);

    return totalBytes <= MAX_PRODUCT_IMAGE_BYTES;

}, {
    message: "The product photos must total at most 20 MB"
});

// Read product options metadata from the database
async function readOptionMetadata(connection, productId) {
    const rows = await connection.query(
        "SELECT metadata FROM product_options WHERE product_id = ?",
        [productId]
    );
    if (rows.length === 0) {
        return{
            gallery: [],
            colors: [],
            sizes: []

        };
    }
   const metadata = rows[0].metadata;

    return typeof metadata === "string"
        ? JSON.parse(metadata)
        : metadata;
}

// Extract photo entries from product options metadata
function photoEntries(metadata) {
    return[
        ...metadata.gallery,
        ...metadata.colors.map(color => color.photo)
    ];
}

// Read product options from the database, including photos
async function readOptions(connection, productId) {

    const metadata = await readOptionMetadata(connection, productId);

    const photos = photoEntries(metadata);

    if(photos.length == 0) {
        return metadata;
    }

// Read photo chunks from the database
    const rows = await connection.query(
    `SELECT slot, data
     FROM product_option_image_chunks
     WHERE product_id = ?
     ORDER BY slot, chunk_index`,
    [productId]
    );
// Group the photo chunks by slot and reconstruct the photos
    const chunks = new Map();

    for (const row of rows) {
        if (!chunks.has(row.slot)) {
            chunks.set(row.slot, []);
        }
        chunks.get(row.slot).push(row.data);
    }
// Reconstruct the photos from the chunks and encode them in Base64
    for(const photo of photos) {
        const imageChunks = chunks.get(photo.slot) || [];

        photo.image = Buffer.concat(imageChunks).toString("base64");

        delete photo.slot;
    }
    return metadata;
}

// Write product options to the database, including photos
async function writeOptions(connection, productId, options) {
    const metadata = structuredClone(options);

    const images = [];

    const photos = photoEntries(metadata);

    for (const [slot, photo] of photos.entries()) {
        images.push(Buffer.from(photo.image, "base64"));
        delete photo.image;
        photo.slot = slot;
    }

    await connection.query(
        "DELETE FROM product_options WHERE product_id = ?",
        [productId]
    );

    if (images.length === 0 && options.sizes.length === 0) {
        return;
    }

    await connection.query(
        "INSERT INTO product_options (product_id, metadata) VALUES (?, ?)",
        [productId, JSON.stringify(metadata)]
    );

    for (const [slot, image] of images.entries()) {
        let index = 0;

        for (let offset = 0; offset < image.length;
             offset += IMAGE_CHUNK_BYTES) {

            const chunk = image.subarray(
                offset,
                offset + IMAGE_CHUNK_BYTES
            );

            await connection.query(
                `INSERT INTO product_option_image_chunks
                (product_id, slot, chunk_index, data)
                VALUES (?, ?, ?, ?)`,
                [productId, slot, index, chunk]
            );

            index++;
        }
    }
}
// Export the schemas
module.exports = {
    ProductPhoto,
    ProductColor,
    ProductOptions,
    readOptionMetadata,
    readOptions,
    writeOptions
};