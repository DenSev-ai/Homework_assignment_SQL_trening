-- ============================================================
--  learning.db (SQLite) — так я вставил 1000 случайных товаров
--  Таблица products: (id, name, description, category, price, sku)
--  id у меня заполняется автоматически (AUTOINCREMENT)
-- ============================================================

WITH RECURSIVE
numbers(n) AS (                      -- 1) генератор чисел 1…1000
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM numbers WHERE n < 1000
),
categories(id, title, noun) AS (     -- 2) справочник категорий
    VALUES (1, 'Электроника',     'Смартфон'),
           (2, 'Бытовая техника', 'Пылесос'),
           (3, 'Одежда и обувь',  'Куртка'),
           (4, 'Книги',           'Справочник'),
           (5, 'Спорт и отдых',   'Тренажёр'),
           (6, 'Красота и уход',  'Крем'),
           (7, 'Игрушки',         'Конструктор'),
           (8, 'Продукты',        'Чай')
),
brands(id, title) AS (               -- 3) справочник брендов
    VALUES (1,'Aurora'), (2,'Vertex'), (3,'Nordwind'), (4,'Kolibri'), (5,'Sfera'),
           (6,'Lumex'),  (7,'Zephyr'), (8,'Omnia'),    (9,'Kaskad'),  (10,'Briz')
),
models(id, title) AS (               -- 4) справочник моделей
    VALUES (1,'Pro'), (2,'Max'), (3,'Lite'), (4,'Ultra'), (5,'Mini'), (6,'Plus')
),
base AS MATERIALIZED (               -- 5) случайные значения — считаются РОВНО один раз
    SELECT n,
           1 + ABS(RANDOM() % 8)  AS cat_id,
           1 + ABS(RANDOM() % 10) AS brand_id,
           1 + ABS(RANDOM() % 6)  AS model_id,
           6 + ABS(RANDOM() % 31) AS warranty,
           printf('%06X', ABS(RANDOM() % 16777216)) AS tail,
           ROUND(9.90 + ABS(RANDOM() % 99900) / 100.0, 2) AS price
    FROM numbers
)
INSERT INTO products (name, description, category, price, sku)
SELECT c.noun || ' ' || br.title || ' ' || m.title || ' ' || b.n,
       'Товар категории «' || c.title || '» бренда ' || br.title ||
            ', модель ' || m.title || ' (партия №' || b.n || '). ' ||
            'Гарантия ' || b.warranty || ' мес.',
       c.title,
       b.price,
       'ART-' || printf('%04d', b.n) || '-' || b.tail
FROM base       AS b
JOIN categories AS c  ON c.id  = b.cat_id
JOIN brands     AS br ON br.id = b.brand_id
JOIN models     AS m  ON m.id  = b.model_id;

-- Проверка результата
SELECT COUNT(*)                    AS rows_inserted    FROM products;
SELECT COUNT(DISTINCT sku)         AS unique_sku       FROM products;
SELECT MIN(price) AS min_price, MAX(price) AS max_price FROM products;
SELECT * FROM products ORDER BY id LIMIT 5;
