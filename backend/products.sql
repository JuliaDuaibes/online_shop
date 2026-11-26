SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS products (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    ar VARCHAR(255) NOT NULL,
    en VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    price_minor INT UNSIGNED NOT NULL CHECK (price_minor BETWEEN 1 AND 100000000),
    stock INT UNSIGNED NOT NULL CHECK (stock <= 999999999),
    category ENUM('clothing', 'shoes', 'accessories') NOT NULL,
    image_name VARCHAR(255) DEFAULT NULL,
    image MEDIUMBLOB DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

INSERT INTO products (id, ar, en, description, price_minor, stock, category)
VALUES
    (1, 'قميص قطني', 'Cotton shirt', '', 9500, 24, 'clothing'),
    (2, 'بنطال جينز', 'Jeans', '', 12000, 12, 'clothing'),
    (3, 'حذاء رياضي', 'Sneakers', '', 21000, 8, 'shoes'),
    (4, 'حقيبة ظهر', 'Backpack', '', 15000, 15, 'accessories')
ON DUPLICATE KEY UPDATE id = products.id;
