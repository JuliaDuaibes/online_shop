CREATE TABLE IF NOT EXISTS product_options (
    product_id INT UNSIGNED PRIMARY KEY,
    metadata JSON NOT NULL,
    FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS product_option_image_chunks (
    product_id INT UNSIGNED NOT NULL,
    slot SMALLINT UNSIGNED NOT NULL,
    chunk_index INT UNSIGNED NOT NULL,
    data MEDIUMBLOB NOT NULL,
    PRIMARY KEY (product_id, slot, chunk_index),
    FOREIGN KEY (product_id) REFERENCES product_options(product_id) ON DELETE CASCADE
) ENGINE=InnoDB;

ALTER TABLE order_items
    ADD COLUMN IF NOT EXISTS variant_key VARBINARY(32) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS color VARCHAR(64) CHARACTER SET utf8mb4 NULL,
    ADD COLUMN IF NOT EXISTS size VARCHAR(64) CHARACTER SET utf8mb4 NULL,
    DROP PRIMARY KEY,
    ADD PRIMARY KEY (order_id, product_id, variant_key);
