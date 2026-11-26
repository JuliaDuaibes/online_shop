SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS categories (
    id VARCHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    name_ar VARCHAR(255) NOT NULL UNIQUE,
    name_en VARCHAR(255) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- MariaDB 10.4 uses CHANGE COLUMN. Renaming preserves existing names and IDs.
ALTER TABLE categories
    CHANGE COLUMN IF EXISTS ar name_ar VARCHAR(255) NOT NULL,
    CHANGE COLUMN IF EXISTS en name_en VARCHAR(255) NOT NULL;

INSERT INTO categories (id, name_ar, name_en) VALUES
    ('clothing', 'ملابس', 'Clothing'),
    ('shoes', 'أحذية', 'Shoes'),
    ('accessories', 'إكسسوارات', 'Accessories')
ON DUPLICATE KEY UPDATE id = categories.id;

-- Existing ENUM values are copied as their string labels.
SET @category_migration = IF(
    EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'products'
          AND CONSTRAINT_NAME = 'products_category_fk'
    ),
    'SELECT 1',
    'ALTER TABLE products MODIFY category VARCHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
       ADD CONSTRAINT products_category_fk FOREIGN KEY (category) REFERENCES categories(id)'
);
PREPARE category_migration FROM @category_migration;
EXECUTE category_migration;
DEALLOCATE PREPARE category_migration;

-- Preserve the existing FK and its product-to-category links.
ALTER TABLE products
    CHANGE COLUMN IF EXISTS category category_id
        VARCHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL;
