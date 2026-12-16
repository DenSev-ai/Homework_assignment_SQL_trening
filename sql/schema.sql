-- ============================================================
--  schema.sql — структура моей учебной базы learning.db (SQLite)
--  Модуль 4, урок VPc04. Работа с SQL через AI
--  Запускаю так: DBeaver -> открыть learning.db -> SQL Editor -> выполнить целиком
-- ============================================================

-- SQLite по умолчанию не проверяет внешние ключи; я включаю проверку на время сессии
PRAGMA foreign_keys = ON;

-- Пересоздаю таблицы с нуля (порядок важен: сначала child, потом parent)
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;

-- ------------------------------------------------------------
-- Товары
-- ------------------------------------------------------------
CREATE TABLE products (
    id          INTEGER       PRIMARY KEY AUTOINCREMENT,  -- автонумерация силами СУБД
    name        TEXT          NOT NULL,                   -- название товара
    description TEXT,                                     -- описание (может отсутствовать)
    category    TEXT          NOT NULL,                   -- категория
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0), -- деньги: 2 знака, только > 0
    sku         TEXT          NOT NULL UNIQUE             -- артикул, не повторяется
);

-- ------------------------------------------------------------
-- Заказы (JOIN-таблица из урока)
-- ------------------------------------------------------------
CREATE TABLE orders (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id INTEGER NOT NULL,
    quantity   INTEGER NOT NULL CHECK (quantity > 0),
    order_date DATE    NOT NULL DEFAULT (date('now')),
    FOREIGN KEY (product_id) REFERENCES products (id)
);

-- Индексы под будущие JOIN/поиски (не обязательны, но полезны)
CREATE INDEX idx_products_category ON products (category);
CREATE INDEX idx_orders_product_id ON orders (product_id);
