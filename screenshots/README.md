# Скриншоты для сдачи (делает автор работы)

Требование задания: **3–5 скриншотов из DBeaver** — структура таблиц, результат JOIN,
агрегаты, пример LIKE. Ниже — что именно снять и что должно быть видно.

Перед съёмкой откройте в DBeaver файл `learning.db` и `sql/queries.sql`
(так на скриншоте видно и запрос, и результат).

| № | Что снять | Как получить | Что должно быть видно |
|---|---|---|---|
| 1 | **Структура таблиц** | В Database Navigator раскрыть `learning.db` → `Tables` → двойной клик по `products`, затем по `orders` | Столбцы и типы: `products(id, name, description, category, price, sku)`, `orders(id, product_id, quantity, order_date)` |
| 2 | **INSERT / UPDATE** | Выполнить блок 2.1 (`SELECT` до, `UPDATE`, `SELECT` после) | Строка «было/стало»: у «Электроники» `avg_price` уменьшился на 10% |
| 3 | **DELETE** | Выполнить блок 3 | `before_delete = 1003`, `after_delete = 1000`, `test_rows_left = 0` |
| 4 | **JOIN** | Выполнить блоки 7.1 и 7.2 | Таблица заказов с `product_name`, `sku`, `line_total` + сводка `orders_cnt / items_total / revenue` по категориям |
| 5 | **Агрегаты и LIKE** | Выполнить блок 5, затем блок 6.1 | `GROUP BY category HAVING COUNT(*) > 5` с `avg_price`; список артикулов `ART-0001…ART-0009` |
| 6 (бонус) | **SQL-инъекция** | В терминале: `python code/injection_demo.py` | Небезопасный вариант — «найдено строк: 1000», параметризованный — «0» |

## Важно про повторный прогон

`queries.sql` изменяет данные (INSERT/UPDATE/DELETE). Если нужно заново отснять блоки 1–3:

1. выполнить `sql/schema.sql` (таблицы пересоздаются пустыми);
2. выполнить `sql/queries.sql`;
3. снимать скриншоты по блокам.

Если база уже заполнена и пересоздавать её не хочется — снимайте блоки 4–7 (они только читают данные).

## Куда складывать

Готовые скриншоты (сняты в DBeaver на этой базе):

| Файл | Что на нём |
|---|---|
| `01_schema.png` | ER-диаграмма: `products` и `orders` со всеми столбцами и связью `orders.product_id → products.id` |
| `02_join_orders.png` | Блок 7.1: `JOIN` заказов с товарами (`order_id, product_name, sku, category, …`) |
| `03_join_revenue.png` | Блок 7.2: агрегаты по `JOIN` — заказы, единицы товара и выручка по категориям |
| `04_aggregates.png` | Блок 5: `GROUP BY category HAVING COUNT(*) > 5` с `AVG/MIN/MAX/SUM` |
| `05_like.png` | Блок 6.1: `UPPER(sku) LIKE UPPER('art-000%')` → артикулы `ART-0001…` |
| `06_update_delete_where.png` | Доказательство «DML только с `WHERE`»: `UPDATE … WHERE category = 'Книги'` и `DELETE … WHERE sku LIKE 'TEST-%'` в транзакции с `ROLLBACK`; результат — `total_rows 1000`, `test_rows_left 0`, `books_cnt 101` |

Если нужно переснять вручную — те же блоки открываются в `sql/queries.sql`, курсор в запрос и **Ctrl+Enter**.

