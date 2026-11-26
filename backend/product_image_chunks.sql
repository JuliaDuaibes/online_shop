CREATE TABLE IF NOT EXISTS product_image_chunks (
    product_id INT UNSIGNED NOT NULL,
    chunk_index INT UNSIGNED NOT NULL,
    data MEDIUMBLOB NOT NULL,
    PRIMARY KEY (product_id, chunk_index),
    CONSTRAINT product_image_chunks_product_fk
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
) ENGINE=InnoDB;
