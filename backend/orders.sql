ALTER TABLE products
    ADD COLUMN IF NOT EXISTS published BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS available_for_sale BOOLEAN NOT NULL DEFAULT TRUE,
    ADD COLUMN IF NOT EXISTS deleted_at DATETIME NULL;

CREATE TABLE IF NOT EXISTS orders (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    customer_id INT UNSIGNED NOT NULL,
    request_key CHAR(36) CHARACTER SET ascii NOT NULL,
    request_hash BINARY(32) NOT NULL,
    delivery_name VARCHAR(150) NOT NULL,
    delivery_phone VARCHAR(40) NOT NULL,
    delivery_address VARCHAR(1000) NOT NULL,
    total_minor BIGINT UNSIGNED NOT NULL,
    payment_status ENUM('unpaid','simulated_paid') NOT NULL DEFAULT 'unpaid',
    payment_method ENUM('visa_demo') NULL,
    status ENUM('new','preparing','shipped','delivered','cancelled') NOT NULL DEFAULT 'new',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (customer_id, request_key),
    FOREIGN KEY (customer_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS order_items (
    order_id INT UNSIGNED NOT NULL,
    product_id INT UNSIGNED NOT NULL,
    quantity INT UNSIGNED NOT NULL,
    price_minor INT UNSIGNED NOT NULL,
    name_ar VARCHAR(255) CHARACTER SET utf8mb4 NULL,
    name_en VARCHAR(255) CHARACTER SET utf8mb4 NULL,
    PRIMARY KEY (order_id, product_id),
    FOREIGN KEY (order_id) REFERENCES orders(id),
    FOREIGN KEY (product_id) REFERENCES products(id)
) ENGINE=InnoDB;

ALTER TABLE orders
    MODIFY COLUMN payment_status ENUM('unpaid','simulated_paid') NOT NULL DEFAULT 'unpaid',
    ADD COLUMN IF NOT EXISTS payment_method ENUM('visa_demo') NULL,
    ADD COLUMN IF NOT EXISTS status ENUM('new','preparing','shipped','delivered','cancelled') NOT NULL DEFAULT 'new';

ALTER TABLE order_items
    ADD COLUMN IF NOT EXISTS name_ar VARCHAR(255) CHARACTER SET utf8mb4 NULL,
    ADD COLUMN IF NOT EXISTS name_en VARCHAR(255) CHARACTER SET utf8mb4 NULL;
