-- ============================================================
--  queries.sql — моё ДОМАШНЕЕ ЗАДАНИЕ к уроку VPc04 «Работа с SQL через AI»
--  База: learning.db (SQLite), работаю в DBeaver
--
--  В каком порядке я это запускаю:
--    1) сначала sql/schema.sql — он создаёт таблицы products и orders
--    2) потом этот файл целиком — блоки 1..7; в блоке 1.3 я создаю заказы,
--       без них мой JOIN из блока 7 вернёт 0 строк
--    3) затем code/injection_demo.py — моё мини-демо SQL-инъекции (пункт 8)
--
--  Под каждым блоком я подписал, зачем он нужен и что у меня должно получиться.
-- ============================================================


-- ============================================================
-- 1. INSERT: три ручных вставки + одна массовая
-- ============================================================

-- 1.1. Три ручных INSERT — по одной строке, значения-литералы.
--      Столбец id я не указываю: он AUTOINCREMENT и заполняется сам.
--      Эти же строки я удалю в блоке 3 через DELETE (тестовые записи).
INSERT INTO products (name, description, category, price, sku)
VALUES ('Тестовый товар A', 'Строка для проверки DELETE', 'Тест', 100.00, 'TEST-001');

INSERT INTO products (name, description, category, price, sku)
VALUES ('Тестовый товар B', 'Вторая тестовая строка', 'Тест', 250.50, 'TEST-002');

INSERT INTO products (name, description, category, price, sku)
VALUES ('Тестовый товар C', 'Третья тестовая строка', 'Тест', 999.99, 'TEST-003');

-- контроль: ровно 3 тестовые строки
SELECT COUNT(*) AS test_rows FROM products WHERE sku LIKE 'TEST-%';


-- 1.2. ОДНА массовая вставка: 1000 товаров одним INSERT ... SELECT.
--      Моя идея: не 1000 отдельных INSERT, а 1000 чисел -> 1000 строк.
--        numbers    — генератор чисел 1..1000 (рекурсивный CTE);
--        categories/brands/models — справочники прямо в запросе (VALUES в FROM);
--        base       — по одному случайному значению на число (MATERIALIZED, чтобы
--                     RANDOM() не пересчитывался при JOIN — см. раздел 7.1 разбора);
--        JOIN       — вместо номера категории подставляется её название.
WITH RECURSIVE
numbers(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM numbers WHERE n < 1000
),
categories(id, title, noun) AS (
    VALUES (1, 'Электроника',     'Смартфон'),
           (2, 'Бытовая техника', 'Пылесос'),
           (3, 'Одежда и обувь',  'Куртка'),
           (4, 'Книги',           'Справочник'),
           (5, 'Спорт и отдых',   'Тренажёр'),
           (6, 'Красота и уход',  'Крем'),
           (7, 'Игрушки',         'Конструктор'),
           (8, 'Продукты',        'Чай')
),
brands(id, title) AS (
    VALUES (1,'Aurora'), (2,'Vertex'), (3,'Nordwind'), (4,'Kolibri'), (5,'Sfera'),
           (6,'Lumex'),  (7,'Zephyr'), (8,'Omnia'),    (9,'Kaskad'),  (10,'Briz')
),
models(id, title) AS (
    VALUES (1,'Pro'), (2,'Max'), (3,'Lite'), (4,'Ultra'), (5,'Mini'), (6,'Plus')
),
base AS MATERIALIZED (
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

-- контроль: 1000 сгенерированных + 3 тестовые = 1003
SELECT COUNT(*) AS total_products FROM products;

-- 1.3. Заказы для JOIN: одна вставка ~300 заказов на основе уже существующих товаров.
--      product_id я беру из products (внешний ключ), quantity — 1..5,
--      order_date — случайная дата за последние 90 дней.
--      Запускаю один раз: повторный запуск добавит ещё пачку заказов.
INSERT INTO orders (product_id, quantity, order_date)
SELECT p.id,
       1 + ABS(RANDOM() % 5)                              AS quantity,
       date('now', '-' || ABS(RANDOM() % 90) || ' days')   AS order_date
FROM products AS p
WHERE ABS(RANDOM() % 100) < 30        -- «заказали» примерно 30% товаров
  AND p.sku NOT LIKE 'TEST-%';        -- тестовые строки исключаем: их удалит блок 3,
                                      -- а внешний ключ не даст удалить товар с заказом

SELECT COUNT(*) AS orders_cnt FROM orders;


-- ============================================================
-- 2. UPDATE: три осмысленных изменения, каждое строго с WHERE
--    (UPDATE без WHERE меняет всю таблицу, так я не делаю)
-- ============================================================

-- 2.1. Скидка 10% на всю категорию «Электроника».
--      Показываю «было / стало», чтобы на скриншоте был виден эффект.
SELECT category, COUNT(*) AS cnt, ROUND(AVG(price), 2) AS avg_price
FROM products WHERE category = 'Электроника' GROUP BY category;

UPDATE products
SET price = ROUND(price * 0.90, 2)
WHERE category = 'Электроника';

SELECT category, COUNT(*) AS cnt, ROUND(AVG(price), 2) AS avg_price
FROM products WHERE category = 'Электроника' GROUP BY category;

-- 2.2. Правка цены конкретного товара по артикулу (sku уникален, поэтому WHERE точный).
SELECT id, name, sku, price FROM products WHERE sku LIKE 'ART-0010-%';

UPDATE products
SET price = 1234.56
WHERE sku LIKE 'ART-0010-%';

SELECT id, name, sku, price FROM products WHERE sku LIKE 'ART-0010-%';

-- 2.3. Массовое обновление по условию: всё дешевле 100 уходит в «Распродажу».
SELECT COUNT(*) AS cheap_before
FROM products WHERE price < 100 AND category <> 'Распродажа';

UPDATE products
SET category = 'Распродажа'
WHERE price < 100 AND category <> 'Распродажа';

SELECT COUNT(*) AS cheap_after
FROM products WHERE price < 100 AND category <> 'Распродажа';   -- 0: всё перенесено


-- ============================================================
-- 3. DELETE: удаляем только тестовые записи (безопасный WHERE)
-- ============================================================
SELECT COUNT(*) AS before_delete FROM products;

-- Для меня важен порядок: сначала я удаляю зависимые строки из orders (внешний ключ),
-- иначе SQLite откажет с FOREIGN KEY constraint failed.
DELETE FROM orders
WHERE product_id IN (SELECT id FROM products WHERE sku LIKE 'TEST-%');

DELETE FROM products
WHERE sku LIKE 'TEST-%';        -- WHERE обязателен: иначе удалится вся таблица

SELECT COUNT(*) AS after_delete  FROM products;
SELECT COUNT(*) AS test_rows_left FROM products WHERE sku LIKE 'TEST-%';   -- 0


-- ============================================================
-- 4. SELECT: WHERE + ORDER BY + LIMIT — топ-10 самых дорогих товаров
-- ============================================================
SELECT id, name, category, price, sku
FROM products
WHERE price > 500
ORDER BY price DESC, id
LIMIT 10;

-- ============================================================
-- 5. АГРЕГАЦИЯ: GROUP BY + HAVING + AVG
--    HAVING фильтрует уже сгруппированные строки (WHERE — до группировки).
-- ============================================================
SELECT category,
       COUNT(*)             AS cnt,
       ROUND(AVG(price), 2) AS avg_price,
       MIN(price)           AS min_price,
       MAX(price)           AS max_price,
       ROUND(SUM(price), 2) AS total_price
FROM products
GROUP BY category
HAVING COUNT(*) > 5
ORDER BY cnt DESC;


-- ============================================================
-- 6. LIKE: поиск по шаблону, регистронезависимо через UPPER()
-- ============================================================

-- 6.1. Артикулы серии ART-0001..ART-0009.
--      UPPER() приводит и данные, и шаблон к одному регистру, поэтому
--      'art-000%' и 'ART-000%' дают одинаковый результат.
SELECT id, name, sku
FROM products
WHERE UPPER(sku) LIKE UPPER('art-000%')
ORDER BY sku
LIMIT 10;

-- 6.2. Товары бренда Aurora (латиница: LIKE в SQLite и так игнорирует регистр для ASCII).
SELECT COUNT(*) AS aurora_cnt
FROM products
WHERE UPPER(name) LIKE '%AURORA%';

-- 6.3. Оговорка, которую я выяснил про кириллицу:
--      в SQLite и LIKE, и UPPER() работают с регистром только для латиницы,
--      поэтому 'смартфон%' не найдёт «Смартфон ...» (0 строк).
--      Поэтому регистр кириллицы я нормализую в приложении, а не в SQL.
SELECT COUNT(*) AS cyrillic_lower_cnt FROM products WHERE name LIKE 'смартфон%';   -- 0
SELECT COUNT(*) AS cyrillic_upper_cnt FROM products WHERE UPPER(name) LIKE 'СМАРТФОН%'; -- 0


-- ============================================================
-- 7. JOIN: сводные выборки по двум таблицам
-- ============================================================

-- 7.1. Заказы с названием товара (INNER JOIN: только товары, у которых есть заказ).
SELECT o.id          AS order_id,
       p.name        AS product_name,
       p.sku,
       p.category,
       o.quantity,
       o.order_date,
       ROUND(o.quantity * p.price, 2) AS line_total
FROM orders AS o
JOIN products AS p ON p.id = o.product_id
ORDER BY o.id
LIMIT 20;

-- 7.2. Сводка по категориям: сколько заказов, сколько единиц товара, выручка.
SELECT p.category,
       COUNT(*)                            AS orders_cnt,
       SUM(o.quantity)                     AS items_total,
       ROUND(SUM(o.quantity * p.price), 2) AS revenue
FROM orders AS o
JOIN products AS p ON p.id = o.product_id
GROUP BY p.category
ORDER BY revenue DESC;

-- 7.3. Товары без заказов (LEFT JOIN + IS NULL) — обратная сторона JOIN.
SELECT COUNT(*) AS products_without_orders
FROM products AS p
LEFT JOIN orders AS o ON o.product_id = p.id
WHERE o.id IS NULL;


-- ============================================================
-- 8. БЕЗОПАСНОСТЬ: SQL-инъекция — как НЕ надо и как надо
-- ============================================================

-- ❌ Так я НЕ делаю: запрос склеивается из ввода пользователя строкой.
--    В моём коде это выглядело бы так:
--        sql = f"SELECT id, name, price FROM products WHERE sku = '{user_input}'"
--    Если пользователь введёт:   ' OR '1'='1
--    запрос превратится в тот, что ниже, и вернёт ВСЮ таблицу вместо одной строки:
SELECT COUNT(*) AS leaked_rows
FROM products
WHERE sku = '' OR '1'='1';          -- «инъекция»: условие всегда истинно

-- ✅ Так я и делаю: параметризованный запрос, значение передаётся отдельно от SQL.
--    В моём коде на Python (sqlite3) это выглядит так:
--        cur.execute("SELECT id, name, price FROM products WHERE sku = ?", (user_input,))
--    При том же вводе `' OR '1'='1` базе передаётся строка целиком как значение,
--    поэтому возвращается 0 строк — инъекция невозможна.

-- Оба варианта я показываю в code/injection_demo.py на этой же базе:
--    python code/injection_demo.py
SELECT COUNT(*) AS total_products FROM products;


