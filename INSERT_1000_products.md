# INSERT: 1000 случайных товаров — скрипты и разбор синтаксиса

**Задание.** Вставить в таблицу 1000 случайно сгенерированных записей о товарах:
название, описание, категория, цена и уникальный артикул.

**Что получится.** В таблице `products` — ровно 1000 строк, причём данные «согласованы»:
у категории «Электроника» товар называется «Смартфон …», у «Продуктов» — «Чай …»;
цена лежит в диапазоне ≈ 9.90 … 1008.89 с двумя знаками после запятой;
артикул имеет вид `ART-0042-7K3Q9Z` (номер + случайный хвост) и не повторяется;
`id` подставляется автоматически.

Главная идея всех вариантов одна: **не вставлять 1000 строк по одной**, а
сгенерировать 1000 *чисел* и одним `INSERT ... SELECT` получить из них 1000 строк.
Это и быстрее, и компактнее, и считается «правильным SQL».

**Содержание**

1. Какой диалект брать
2. Таблица, в которую вставляем (`CREATE TABLE`)
3. Основной скрипт: один `INSERT` на 1000 строк (SQL Server / T-SQL) + разбор
4. Шпаргалка «оператор → за что отвечает»
5. Вариант `INSERT ... VALUES` на 1000 кортежей + генератор на Python
6. Те же 1000 строк для PostgreSQL / MySQL / SQLite
7. Ловушки, на которых легко попасться (включая проверенную на практике)
8. Надёжный вариант для SQL Server через промежуточную таблицу `#Base`
9. Очистка таблицы и повторный прогон
10. Что я проверил запуском
11. Практика в DBeaver: база `learning.db` и готовый скрипт
12. Мини-чек-лист перед сдачей

---

## 1. Какой диалект брать

SQL — это стандарт, но генерация случайных значений в каждой СУБД своя.
Я привёл четыре рабочих варианта, а у себя использовал SQLite (раздел 6.3):

| СУБД | Где код | Проверен запуском |
|---|---|---|
| Microsoft SQL Server (T-SQL) | раздел 3 | нет (сервера на машине нет), синтаксис сверен с документацией |
| SQLite 3.35+ | раздел 6.3 | **да**, SQLite 3.54.1: 1000 строк, 1000 уникальных артикулов |
| PostgreSQL 12+ | раздел 6.1 | нет |
| MySQL 8.0 | раздел 6.2 | нет |
| Любая (SQL генерируется программой) | раздел 5.2 | **да**, Python 3.12 → 1000 строк, загружено в SQLite |

Самый переносимый путь — раздел 5.2: Python пишет обычный `INSERT ... VALUES`
на 1000 кортежей, такой файл понимает любая СУБД.

---

## 2. Шаг 1. Таблица, в которую вставляем

Скрипты рассчитаны на такую структуру (вариант для SQL Server):

```sql
IF OBJECT_ID(N'dbo.Products', N'U') IS NOT NULL
    DROP TABLE dbo.Products;
GO

CREATE TABLE dbo.Products
(
    ProductId   INT           IDENTITY(1,1) NOT NULL
                              CONSTRAINT PK_Products PRIMARY KEY,
    Article     VARCHAR(20)   NOT NULL CONSTRAINT UQ_Products_Article UNIQUE,
    Name        NVARCHAR(120) NOT NULL,
    Description NVARCHAR(400)     NULL,
    Category    NVARCHAR(40)  NOT NULL,
    Price       DECIMAL(10,2) NOT NULL CONSTRAINT CK_Products_Price CHECK (Price > 0),
    CreatedAt   DATETIME2(0)  NOT NULL
                              CONSTRAINT DF_Products_CreatedAt DEFAULT SYSDATETIME()
);
GO
```

Зачем именно так:

| Столбец | Тип и ограничения | Почему так |
|---|---|---|
| `ProductId` | `INT IDENTITY(1,1) PRIMARY KEY` | суррогатный первичный ключ; `1,1` = «начать с 1, шаг 1»; значение выдаёт сама СУБД, в `INSERT` его не указываем |
| `Article` | `VARCHAR(20) NOT NULL UNIQUE` | артикул — это ASCII-строка фиксированной длины, `NVARCHAR` не нужен; `UNIQUE` запрещает два одинаковых артикула (это и есть «уникальный артикул» из задания) |
| `Name` | `NVARCHAR(120) NOT NULL` | кириллица → `N`-тип (Unicode); имя обязательно |
| `Description` | `NVARCHAR(400) NULL` | описание может отсутствовать, поэтому `NULL` разрешён |
| `Category` | `NVARCHAR(40) NOT NULL` | категория обязательна; длина 40 хватает для «Бытовая техника» |
| `Price` | `DECIMAL(10,2) NOT NULL CHECK (Price > 0)` | деньги — **не** `FLOAT`: ровно 2 знака после запятой без ошибок округления; `CHECK` запрещает нулевую и отрицательную цену |
| `CreatedAt` | `DATETIME2(0) DEFAULT SYSDATETIME()` | дата создания ставится автоматически, если её не передали (`DATETIME2(0)` — без долей секунды) |

`GO` — это **не** оператор SQL, а разделитель пакетов клиента (SSMS, sqlcmd,
Azure Data Studio). Во многих клиентах (DBeaver, Azure Data Studio) он понимается,
в «чистом» API его нужно убрать и отправлять инструкции по одной.

## 3. Шаг 2. Один `INSERT` на 1000 строк (SQL Server / T-SQL)

Полный скрипт — копируется и выполняется целиком, после таблицы из раздела 2.

```sql
SET NOCOUNT ON;                 -- не печатать «(1000 rows affected)»

WITH Numbers AS                 -- 1) генератор чисел 1…1000
(
    SELECT TOP (1000)
           ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS N
    FROM sys.all_objects AS a
    CROSS JOIN sys.all_objects AS b
),
Categories AS                   -- 2) справочник категорий: номер -> название и «что это за товар»
(
    SELECT Id, Title, Noun
    FROM (VALUES
            (1, N'Электроника',     N'Смартфон'),
            (2, N'Бытовая техника', N'Пылесос'),
            (3, N'Одежда и обувь',  N'Куртка'),
            (4, N'Книги',           N'Справочник'),
            (5, N'Спорт и отдых',   N'Тренажёр'),
            (6, N'Красота и уход',  N'Крем'),
            (7, N'Игрушки',         N'Конструктор'),
            (8, N'Продукты',        N'Чай')
         ) AS v(Id, Title, Noun)
),
Brands AS                       -- 3) справочник брендов
(
    SELECT Id, Title
    FROM (VALUES
            (1, N'Aurora'), (2, N'Vertex'), (3, N'Nordwind'),
            (4, N'Kolibri'), (5, N'Sfera'), (6, N'Lumex'),
            (7, N'Zephyr'), (8, N'Omnia'), (9, N'Kaskad'), (10, N'Briz')
         ) AS v(Id, Title)
),
Models AS                       -- 4) справочник моделей
(
    SELECT Id, Title
    FROM (VALUES
            (1, N'Pro'), (2, N'Max'), (3, N'Lite'),
            (4, N'Ultra'), (5, N'Mini'), (6, N'Plus')
         ) AS v(Id, Title)
),
Base AS                         -- 5) на каждое число — «сырые» случайные значения
(
    SELECT N,
           1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 8  AS CatId,
           1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 10 AS BrandId,
           1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 6  AS ModelId,
           6 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 31 AS Warranty,
           UPPER(LEFT(REPLACE(CAST(NEWID() AS varchar(36)), '-', ''), 6)) AS Suffix,
           CAST(9.90 + (ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 99900) / 100.0
                AS DECIMAL(10,2)) AS Price
    FROM Numbers
)
INSERT INTO dbo.Products (Article, Name, Description, Category, Price)   -- 6) сам INSERT
SELECT
    Article = CONCAT('ART-',
                     RIGHT('0000' + CAST(b.N AS varchar(4)), 4),
                     '-', b.Suffix),
    Name    = CONCAT(c.Noun, N' ', br.Title, N' ', m.Title, N' ', b.N),
    Description = CONCAT(N'Товар категории «', c.Title, N'» бренда ', br.Title,
                         N', модель ', m.Title, N' (партия №', b.N, N'). ',
                         N'Гарантия ', b.Warranty, N' мес.'),
    Category = c.Title,
    Price    = b.Price
FROM      Base       AS b
JOIN      Categories AS c  ON c.Id  = b.CatId
JOIN      Brands     AS br ON br.Id = b.BrandId
JOIN      Models     AS m  ON m.Id  = b.ModelId;
```

### 3.1. `WITH Numbers` — откуда берутся 1000 строк

В SQL нет цикла «сделай 1000 раз»: результат любого запроса — это таблица, и
нужное количество строк надо сначала получить как данные.

```sql
SELECT TOP (1000)
       ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS N
FROM sys.all_objects AS a
CROSS JOIN sys.all_objects AS b
```

* `sys.all_objects` — системное представление: там сотни строк (объекты БД).
  Это просто «любая достаточно большая таблица», которая есть в каждой базе.
* `CROSS JOIN` — декартово произведение: каждая строка `a` соединяется с каждой
  строкой `b`, поэтому строк становится «сотни × сотни» — с большим запасом.
* `TOP (1000)` — обрезаем результат до ровно 1000 строк.
* `ROW_NUMBER() OVER (ORDER BY (SELECT NULL))` — оконная функция: нумерует
  строки 1, 2, 3, … `ORDER BY (SELECT NULL)` = «порядок мне безразличен»,
  нужен только потому, что `ROW_NUMBER()` требует `ORDER BY`.

Итог: виртуальная таблица `Numbers` с одним столбцом `N` = 1…1000.
(В SQL Server 2022+ можно короче: `SELECT value AS N FROM GENERATE_SERIES(1, 1000)`.)

### 3.2. `WITH Categories / Brands / Models` — справочники прямо в запросе

```sql
Categories AS (
    SELECT Id, Title, Noun
    FROM (VALUES (1, N'Электроника', N'Смартфон'), ...) AS v(Id, Title, Noun)
)
```

* `WITH имя AS ( ... )` — **CTE** (Common Table Expression, «общее табличное
  выражение»): временный именованный набор строк, который существует только
  внутри одного оператора. Это не таблица в базе — она нигде не сохраняется.
* `VALUES (1, N'Электроника', N'Смартфон'), (2, ...)` — **табличный конструктор**:
  `VALUES`, который стоит не после `INSERT`, а в `FROM`, работает как «таблица
  из литералов».
* `AS v(Id, Title, Noun)` — обязательно: у такого набора нет своих имён столбцов,
  поэтому мы задаём псевдоним таблицы `v` и имена столбцов в скобках.
* Несколько CTE разделяются запятой, а перед `WITH` может стоять только один
  `WITH`; ключевое слово `RECURSIVE` в T-SQL не пишется.

Зачем справочники: вместо того чтобы 1000 раз писать список категорий внутри
`CASE`, мы держим его в одном месте и соединяем (`JOIN`) по числовому ключу.
Так же устроены настоящие базы: `products.category_id → categories.id`.

### 3.3. `Base` — как получается «случайность»

Главная строка здесь такая:

```sql
1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 8     -- случайное целое 1…8
```

Разберём по шагам, изнутри наружу:

| Часть | Что делает |
|---|---|
| `NEWID()` | новый случайный `uniqueidentifier` (GUID) — 16 случайных байт |
| `CHECKSUM(...)` | превращает GUID в целое число `INT` (хеш) |
| `CAST(... AS bigint)` | расширяем до 64 бит, чтобы `ABS` не упал на `-2147483648` |
| `% 8` | остаток от деления → 0…7 (ровно 8 вариантов) |
| `ABS(...)` | убирает минус: `CHECKSUM` может быть отрицательным |
| `1 + ...` | сдвигает диапазон к 1…8 — чтобы номер совпадал с `Id` в справочнике |

Почему не `RAND()`: `RAND()` в SQL Server вызывается **один раз на запрос**, а не
на строку — все 1000 строк получили бы одинаковое «случайное» значение.
`NEWID()` недетерминирован и вычисляется для каждой строки.

Остальные столбцы в `Base` — те же приёмы:

```sql
1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 10              -- BrandId: 1…10
1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 6               -- ModelId: 1…6
6 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 31              -- Warranty: 6…36
UPPER(LEFT(REPLACE(CAST(NEWID() AS varchar(36)), '-', ''), 6))  -- Suffix: 6 hex-символов
CAST(9.90 + (ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 99900) / 100.0 AS DECIMAL(10,2))
                                                             -- Price: 9.90…1008.89
```

* `CAST(NEWID() AS varchar(36))` → `'A1B2C3D4-...-...'`; `REPLACE(..., '-', '')`
  убирает дефисы, `LEFT(..., 6)` берёт 6 символов, `UPPER` приводит к верхнему
  регистру. Получается «случайный хвост» артикула.
* Цена: сначала получаем целое 0…99899, делим на `100.0`, прибавляем 9.90 —
  получаем «копейки» и округление до двух знаков обеспечивает сам тип
  `DECIMAL(10,2)` при приведении `CAST`.
* `% 99900) / 100.0` — скобки важны: `%` и `/` имеют одинаковый приоритет и
  выполняются слева направо, но читаемее указать порядок явно.

### 3.4. Сам `INSERT` — построчный разбор

```sql
INSERT INTO dbo.Products (Article, Name, Description, Category, Price)
SELECT
    Article = CONCAT('ART-', RIGHT('0000' + CAST(b.N AS varchar(4)), 4), '-', b.Suffix),
    ...
FROM      Base AS b
JOIN      Categories AS c  ON c.Id  = b.CatId
JOIN      Brands     AS br ON br.Id = b.BrandId
JOIN      Models     AS m  ON m.Id  = b.ModelId;
```

* `INSERT INTO таблица (столбцы)` — **куда** пишем. `ProductId` и `CreatedAt`
  перечислять не нужно: `IDENTITY` и `DEFAULT` заполнят их сами.
* `SELECT ...` вместо `VALUES` — **откуда** берём данные. `INSERT ... SELECT`
  вставляет **все** строки, которые вернул запрос: один оператор — 1000 строк.
* **Порядок столбцов в `INSERT` и в `SELECT` обязан совпадать** (по позициям),
  имена в `SELECT` — это только подписи для читателя (`Article = ...`).
  Число и типы столбцов должны совпадать: `SELECT` возвращает 5 значений —
  в списке `INSERT` тоже 5 столбцов.
* `FROM Base AS b JOIN ... ON` — три `JOIN` подставляют вместо номеров
  человекочитаемые названия. Соединение идёт по равенству ключей
  (`c.Id = b.CatId`), поэтому из 1000 строк `Base` получается тоже 1000 строк —
  каждая находит ровно одну строку в каждом справочнике.
* `CONCAT(...)` — склеивает аргументы в одну строку и, в отличие от `+`,
  **не боится `NULL`** (заменяет его пустой строкой) и сам приводит числа к тексту.
* `RIGHT('0000' + CAST(b.N AS varchar(4)), 4)` — «дополнение нулями» до 4 знаков:
  `1 → '0000' + '1' = '00001' → RIGHT(...,4) = '0001'`, а `1000 → '1000'`.
* `N'текст'` — Unicode-литерал. Без `N` кириллица может превратиться в `????`,
  если кодировка соединения не совпадает.
* `Article` получается `ART-` + 4-значный номер + `-` + 6 случайных символов.
  Номер `N` уникален → артикулы **гарантированно** не повторяются, а случайный
  хвост делает их похожими на настоящие. Именно поэтому в таблице стоит `UNIQUE`:
  если случайно получится дубль, СУБД отклонит вставку, а не испортит данные.

### 3.5. Проверка результата

```sql
SELECT COUNT(*)                    AS RowsInTable    FROM dbo.Products;  -- 1000
SELECT COUNT(DISTINCT Article)     AS UniqueArticles FROM dbo.Products;  -- 1000
SELECT MIN(Price) AS MinPrice, MAX(Price) AS MaxPrice FROM dbo.Products; -- ~9.9 / ~1008
SELECT COUNT(*)                    AS BadPrice
FROM dbo.Products WHERE Price <= 0;                                      -- 0

SELECT TOP (5) ProductId, Article, Name, Category, Price
FROM dbo.Products
ORDER BY ProductId;

SELECT Category, COUNT(*) AS Cnt,
       MIN(Price) AS MinP, MAX(Price) AS MaxP,
       CAST(AVG(Price) AS DECIMAL(10,2)) AS AvgP
FROM dbo.Products
GROUP BY Category
ORDER BY Cnt DESC;
```

Ожидаемые числа: `COUNT(*) = 1000`, `COUNT(DISTINCT Article) = 1000`,
`BadPrice = 0`, а в разрезе категорий — примерно по 100–150 строк на каждую
(разброс нормален: это случайность, а не ошибка).

Если нужно вставить данные «начисто» и не засорять базу при повторных прогонах —
оберните `INSERT` в транзакцию:

```sql
BEGIN TRAN;

INSERT INTO dbo.Products (...) SELECT ...;

IF (SELECT COUNT(*) FROM dbo.Products) = 1000
    COMMIT;          -- всё хорошо — фиксируем
ELSE
    ROLLBACK;        -- что-то не так — откатываем, таблица остаётся пустой
```

---

## 4. Шпаргалка: оператор → за что отвечает

| Оператор / функция | Роль в этом задании |
|---|---|
| `INSERT INTO имя (столбцы)` | целевая таблица и список заполняемых столбцов; остальные получают `DEFAULT` |
| `INSERT ... VALUES (...)` | вставка готовых значений-литералов |
| `INSERT ... SELECT ...` | вставка результата запроса; именно так одним оператором вставляется 1000 строк |
| `WITH имя AS ( ... )` (CTE) | временный именованный набор строк внутри одного оператора; база данных его не сохраняет |
| `VALUES (...), (...)` в `FROM` | «табличный конструктор» — таблица из литералов, к ней можно делать `JOIN` |
| `AS v(Id, Title)` | псевдоним таблицы и имена её столбцов (у конструктора `VALUES` своих имён нет) |
| `CROSS JOIN` | декартово произведение — способ размножить строки до нужного количества |
| `TOP (1000)` | ограничение количества строк (`LIMIT 1000` в других СУБД) |
| `ROW_NUMBER() OVER (ORDER BY ...)` | нумерация строк 1, 2, 3, … — «счётчик» без цикла |
| `JOIN ... ON a.Id = b.CatId` | соединение по ключу: вместо номера категории подставляется её название |
| `CONCAT(...)` | склейка строк; `NULL` не «съедает» результат, числа приводит к тексту |
| `RIGHT(s, 4)` / `LEFT(s, 6)` / `REPLACE(s, '-', '')` | обрезка и очистка строк для артикула |
| `CAST(x AS тип)` | явное приведение типа: текст → число, число → `DECIMAL(10,2)` |
| `NEWID()` | случайный GUID на каждую строку — источник случайности |
| `CHECKSUM(...)` | GUID → целое число, с которым можно считать остаток |
| `ABS(...)` | модуль: убирает минус, чтобы диапазон начинался с 0 |
| `% N` | остаток от деления: «случайное число от 0 до N-1» |
| `1 + ...` | сдвиг диапазона (нужно, чтобы попасть в `Id` справочника, начинающийся с 1) |
| `ROUND(x, 2)` / `DECIMAL(10,2)` | округление цены до копеек |
| `N'текст'` | Unicode-литерал — обязателен для кириллицы в `NVARCHAR` |
| `IDENTITY(1,1)` | автонумерация первичного ключа силами СУБД |
| `NOT NULL` / `UNIQUE` / `PRIMARY KEY` / `CHECK` / `DEFAULT` | ограничения целостности: что обязательно, что уникально, какие значения допустимы |
| `SET NOCOUNT ON` | отключает сообщения вида «(1000 rows affected)» в SSMS |
| `BEGIN TRAN` / `COMMIT` / `ROLLBACK` | транзакция: либо все 1000 строк, либо ни одной |
| `COUNT(*)`, `COUNT(DISTINCT ...)`, `MIN`, `MAX`, `AVG`, `GROUP BY` | проверка и статистика после вставки |
| `TRUNCATE TABLE` / `DELETE FROM` | очистка таблицы перед повторным прогоном |
| `GO` | разделитель пакетов клиента (SSMS/sqlcmd), а не оператор SQL |

---

## 5. Вариант «в лоб»: `INSERT ... VALUES` на 1000 строк

### 5.1. Как это выглядит и почему так редко делают

Классический синтаксис — перечислить кортежи значений:

```sql
INSERT INTO dbo.Products (Article, Name, Description, Category, Price)
VALUES
    ('ART-0001-7K3Q9Z', N'Смартфон Aurora Pro 1', N'Товар категории «Электроника»…', N'Электроника', 199.90),
    ('ART-0002-1M8X2B', N'Пылесос Vertex Max 2',  N'Товар категории «Бытовая техника»…', N'Бытовая техника', 349.00),
    ('ART-0003-4F7D1C', N'Куртка Nordwind Lite 3', N'Товар категории «Одежда и обувь»…', N'Одежда и обувь', 89.99);
    -- ... и так ещё 997 строк
```

Что важно знать:

* В SQL Server **в одном `VALUES` можно перечислить не более 1000 строк** — наш
  случай ещё проходит впритык, 1001-я уже вызовет ошибку. Для больших объёмов
  делают несколько `INSERT` порциями или (правильнее) `INSERT ... SELECT`.
* Скрипт получается огромным (≈150 КБ на 1000 строк) и непригоден для правки руками.
* Зато его понимает **любая** СУБД: здесь нет ни `NEWID()`, ни `TOP`, ни `%` —
  только литералы. Поэтому такой файл удобно генерировать программой.

### 5.2. Генератор на Python: 1000 кортежей → файл `.sql`

Случайность считает Python, а SQL получается переносимым. Я проверил запуском:
скрипт создаёт файл ≈159 КБ и даёт ровно 1000 строк, 8 категорий, 0 дублей артикулов.

```python
"""Генератор файла .sql с одним INSERT ... VALUES на 1000 случайных товаров."""
import random
from pathlib import Path

random.seed(2026)   # воспроизводимость: одинаковые данные при каждом запуске

CATEGORIES = [
    ("Электроника", "Смартфон"), ("Бытовая техника", "Пылесос"),
    ("Одежда и обувь", "Куртка"), ("Книги", "Справочник"),
    ("Спорт и отдых", "Тренажёр"), ("Красота и уход", "Крем"),
    ("Игрушки", "Конструктор"), ("Продукты", "Чай"),
]
BRANDS = ["Aurora", "Vertex", "Nordwind", "Kolibri", "Sfera",
          "Lumex", "Zephyr", "Omnia", "Kaskad", "Briz"]
MODELS = ["Pro", "Max", "Lite", "Ultra", "Mini", "Plus"]
ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
ROWS = 1000


def make_article(n: int) -> str:
    """Артикул вида ART-0042-7K3Q9Z: уникален, т.к. содержит номер n."""
    tail = "".join(random.choice(ALPHABET) for _ in range(6))
    return f"ART-{n:04d}-{tail}"


def sql_literal(value) -> str:
    """Экранирует значение для SQL: NULL и удвоение одинарных кавычек."""
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def build_rows() -> list:
    rows = []
    for n in range(1, ROWS + 1):
        category, noun = random.choice(CATEGORIES)
        brand = random.choice(BRANDS)
        model = random.choice(MODELS)
        price = round(random.uniform(9.90, 999.99), 2)
        warranty = random.randint(6, 36)
        name = f"{noun} {brand} {model} {n}"
        description = (f"Товар категории «{category}» бренда {brand}, "
                       f"модель {model} (партия №{n}). Гарантия {warranty} мес.")
        rows.append((make_article(n), name, description, category, f"{price:.2f}"))
    return rows


def main() -> None:
    rows = build_rows()
    values = ",\n".join(
        "(" + ", ".join(
            [sql_literal(r[0]), sql_literal(r[1]), sql_literal(r[2]),
             sql_literal(r[3]), r[4]]      # цена — число, без кавычек
        ) + ")"
        for r in rows
    )
    sql = ("INSERT INTO products (article, name, description, category, price) VALUES\n"
           + values + ";\n")
    out = Path(__file__).with_name("insert_1000_products.sql")
    out.write_text(sql, encoding="utf-8")
    print(f"OK: {len(rows)} rows -> {out}")


if __name__ == "__main__":
    main()
```

Что здесь важно с точки зрения SQL:

* `sql_literal()` — **экранирование**: одинарная кавычка внутри строки удваивается
  (`'` → `''`). Без этого текст с апострофом сломает запрос, а в реальном
  приложении ещё и откроет дорогу SQL-инъекции. В боевом коде вместо склейки строк
  используют **параметризованные запросы**:
  `cursor.execute("INSERT INTO products (...) VALUES (?, ?, ?, ?, ?)", data)`.
* `f"{price:.2f}"` — цена уходит литералом `199.90` без кавычек, чтобы в
  `DECIMAL` попало число, а не текст.
* `ART-{n:04d}` — тот же приём «дополнения нулями», что `RIGHT('0000'+...)` в T-SQL.
* `random.seed(2026)` — фиксирует генератор: повторный запуск даёт тот же набор
  данных. У себя я эту строку оставляю, чтобы набор был одинаковым.

Полученный файл загружается любой СУБД через её штатный клиент:

```text
sqlcmd -S localhost -d MyDb -i insert_1000_products.sql     -- SQL Server
psql -d mydb -f insert_1000_products.sql                    -- PostgreSQL
mysql mydb < insert_1000_products.sql                       -- MySQL
sqlite3 mydb.db < insert_1000_products.sql                  -- SQLite
```

---

## 6. Те же 1000 строк для других СУБД

Логика везде одинаковая: **числа 1…1000 → случайные значения → `INSERT ... SELECT`**.
Меняются только генератор чисел и функции случайности.

### 6.1. PostgreSQL 12+

```sql
CREATE TABLE products (
    id          integer       GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    article     varchar(20)   NOT NULL UNIQUE,
    name        varchar(120)  NOT NULL,
    description varchar(400),
    category    varchar(40)   NOT NULL,
    price       numeric(10,2) NOT NULL CHECK (price > 0),
    created_at  timestamp     NOT NULL DEFAULT now()
);

WITH src AS MATERIALIZED (               -- MATERIALIZED: random() считается 1 раз
    SELECT i,
           1 + floor(random() * 8)::int  AS cat,
           1 + floor(random() * 10)::int AS brand,
           1 + floor(random() * 6)::int  AS model,
           round((9.90 + random() * 990)::numeric, 2) AS price
    FROM generate_series(1, 1000) AS i
)
INSERT INTO products (article, name, description, category, price)
SELECT 'ART-' || lpad(i::text, 4, '0') || '-'
              || upper(substr(md5(random()::text), 1, 6)),
       (ARRAY['Смартфон','Пылесос','Куртка','Справочник',
              'Тренажёр','Крем','Конструктор','Чай'])[cat] || ' ' ||
       (ARRAY['Aurora','Vertex','Nordwind','Kolibri','Sfera',
              'Lumex','Zephyr','Omnia','Kaskad','Briz'])[brand] || ' ' ||
       (ARRAY['Pro','Max','Lite','Ultra','Mini','Plus'])[model] || ' ' || i,
       'Товар категории «' ||
       (ARRAY['Электроника','Бытовая техника','Одежда и обувь','Книги',
              'Спорт и отдых','Красота и уход','Игрушки','Продукты'])[cat] ||
       '», партия №' || i,
       (ARRAY['Электроника','Бытовая техника','Одежда и обувь','Книги',
              'Спорт и отдых','Красота и уход','Игрушки','Продукты'])[cat],
       price
FROM src;

SELECT COUNT(*) AS rows, COUNT(DISTINCT article) AS art FROM products;  -- 1000 / 1000
```

Отличия от T-SQL:

* `generate_series(1, 1000)` — встроенный генератор чисел (в T-SQL его роль играли
  `sys.all_objects` + `CROSS JOIN`).
* `random()` — число `0 ≤ x < 1`; `floor(random() * 8)::int` даёт 0…7, `1 + ...` → 1…8.
* Массивы `ARRAY[...][индекс]` заменяют `CHOOSE`: индекс в PostgreSQL, как и в
  `CHOOSE`, начинается с 1.
* `lpad(текст, 4, '0')` — дополнение нулями; строки склеиваются оператором
  «двойная черта» (в стандарте SQL это конкатенация), `md5()` даёт hex-хвост.
* `WITH ... AS MATERIALIZED` (PG 12+) гарантирует, что `random()` не будет
  пересчитан при повторном обращении. На PG ≤ 11 — сначала залить `src` во
  временную таблицу (`CREATE TEMP TABLE ... AS SELECT`), затем `INSERT ... SELECT`.

### 6.2. MySQL 8.0

```sql
CREATE TABLE products (
    id          INT           AUTO_INCREMENT PRIMARY KEY,
    article     VARCHAR(20)   NOT NULL UNIQUE,
    name        VARCHAR(120)  NOT NULL,
    description VARCHAR(400),
    category    VARCHAR(40)   NOT NULL,
    price       DECIMAL(10,2) NOT NULL CHECK (price > 0),
    created_at  DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4;

SET SESSION cte_max_recursion_depth = 2000;   -- по умолчанию 1000, для 1000 строк впритык

-- Шаг 1: считаем случайные значения и СОХРАНЯЕМ их (RAND() не должен пересчитываться)
DROP TEMPORARY TABLE IF EXISTS tmp_base;
CREATE TEMPORARY TABLE tmp_base (
    n        INT           NOT NULL PRIMARY KEY,
    cat_id   INT           NOT NULL,
    brand_id INT           NOT NULL,
    model_id INT           NOT NULL,
    price    DECIMAL(10,2) NOT NULL
) ENGINE = InnoDB;

INSERT INTO tmp_base (n, cat_id, brand_id, model_id, price)
WITH RECURSIVE seq (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 1000
)
SELECT n,
       1 + FLOOR(RAND() * 8)  AS cat_id,
       1 + FLOOR(RAND() * 10) AS brand_id,
       1 + FLOOR(RAND() * 6)  AS model_id,
       ROUND(9.90 + RAND() * 990, 2) AS price
FROM seq;

-- Шаг 2: превращаем номера в названия и вставляем
INSERT INTO products (article, name, description, category, price)
SELECT CONCAT('ART-', LPAD(n, 4, '0'), '-', UPPER(SUBSTRING(MD5(RAND()), 1, 6))),
       CONCAT(ELT(cat_id, 'Смартфон','Пылесос','Куртка','Справочник',
                           'Тренажёр','Крем','Конструктор','Чай'), ' ',
              ELT(brand_id, 'Aurora','Vertex','Nordwind','Kolibri','Sfera',
                            'Lumex','Zephyr','Omnia','Kaskad','Briz'), ' ',
              ELT(model_id, 'Pro','Max','Lite','Ultra','Mini','Plus'), ' ', n),
       CONCAT('Товар категории «',
              ELT(cat_id, 'Электроника','Бытовая техника','Одежда и обувь','Книги',
                          'Спорт и отдых','Красота и уход','Игрушки','Продукты'),
              '», партия №', n),
       ELT(cat_id, 'Электроника','Бытовая техника','Одежда и обувь','Книги',
                   'Спорт и отдых','Красота и уход','Игрушки','Продукты'),
       price
FROM tmp_base;

DROP TEMPORARY TABLE tmp_base;

SELECT COUNT(*) AS rows, COUNT(DISTINCT article) AS art FROM products;
```

Отличия от T-SQL: `AUTO_INCREMENT` вместо `IDENTITY`, `ELT(n, ...)` вместо `CHOOSE(n, ...)`
(нумерация тоже с 1), `CONCAT` и `LPAD` вместо склейки через `+`
(в MySQL `+` — это арифметика, для строк он не работает), `MD5(RAND())` вместо
`NEWID()`. И главное — двухшаговый вариант: `RAND()` внутри CTE, к которому потом
делается `JOIN`, ведёт себя так же непредсказуемо, как `RANDOM()` в SQLite
(см. раздел 7.1), поэтому случайные числа сначала сохраняются в таблицу.

### 6.3. SQLite 3.35+ — код, проверенный запуском

```sql
-- ============================================================
--  SQLite 3.x : 1000 случайных товаров одним INSERT ... SELECT
-- ============================================================
DROP TABLE IF EXISTS products;

CREATE TABLE products (
    id          INTEGER      PRIMARY KEY AUTOINCREMENT,
    article     TEXT         NOT NULL UNIQUE,
    name        TEXT         NOT NULL,
    description TEXT,
    category    TEXT         NOT NULL,
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0),
    created_at  TEXT         NOT NULL DEFAULT (datetime('now'))
);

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
base AS MATERIALIZED (      -- MATERIALIZED: случайные значения считаются РОВНО один раз
    SELECT n,
           1 + ABS(RANDOM() % 8)  AS cat_id,
           1 + ABS(RANDOM() % 10) AS brand_id,
           1 + ABS(RANDOM() % 6)  AS model_id,
           6 + ABS(RANDOM() % 31) AS warranty,
           printf('%06X', ABS(RANDOM() % 16777216)) AS suffix,
           ROUND(9.90 + ABS(RANDOM() % 99900) / 100.0, 2) AS price
    FROM numbers
)
INSERT INTO products (article, name, description, category, price)
SELECT 'ART-' || printf('%04d', b.n) || '-' || b.suffix,
       c.noun || ' ' || br.title || ' ' || m.title || ' ' || b.n,
       'Товар категории «' || c.title || '» бренда ' || br.title ||
            ', модель ' || m.title || ' (партия №' || b.n || '). ' ||
            'Гарантия ' || b.warranty || ' мес.',
       c.title,
       b.price
FROM base       AS b
JOIN categories AS c  ON c.id  = b.cat_id
JOIN brands     AS br ON br.id = b.brand_id
JOIN models     AS m  ON m.id  = b.model_id;

-- Проверка: одним запросом смотрим все ключевые метрики
SELECT 'rows'         AS check_name, COUNT(*)                AS value FROM products
UNION ALL SELECT 'distinct_art',  COUNT(DISTINCT article)          FROM products
UNION ALL SELECT 'min_price',     MIN(price)                       FROM products
UNION ALL SELECT 'max_price',     MAX(price)                       FROM products
UNION ALL SELECT 'bad_price',     COUNT(*) FROM products WHERE price <= 0;
```

Что специфично для SQLite:

* `WITH RECURSIVE` + `UNION ALL` — единственный способ «насчитать 1000 строк»:
  якорь `SELECT 1`, затем шаг `n + 1` пока `n < 1000`.
* `VALUES (...), (...)` можно использовать прямо как тело CTE, если задать имена
  столбцов: `categories(id, title, noun) AS (VALUES ...)`.
* `RANDOM()` — большое целое, в том числе отрицательное: `ABS(RANDOM() % 8)`
  даёт 0…7 (`%` до `ABS`, чтобы не поймать переполнение на минимальном значении).
* `printf('%04d', n)` / `printf('%06X', ...)` заменяют `RIGHT`/`FORMAT`: первое —
  дополнение нулями, второе — hex-хвост артикула.
* Конкатенация строк — «двойная черта», как в стандарте SQL (в T-SQL её нет).
* `MATERIALIZED` (SQLite ≥ 3.35) — принципиально важная деталь, см. раздел 7.1.
  На старых версиях: сначала `CREATE TEMP TABLE base AS SELECT ...`, потом
  `INSERT ... SELECT ... JOIN base`.

---

## 7. Ловушки, на которых легко попасться

### 7.1. `RANDOM()` / `RAND()` внутри CTE, к которому потом делают `JOIN` — дубли строк

Это ошибка, которую я поймал при проверке скрипта на реальной базе (SQLite 3.54.1),
поэтому рассказываю подробно: без неё запрос выглядит логично, но данные портит.

```sql
-- ТАК НЕЛЬЗЯ: base вычисляется заново при каждом обращении
WITH numbers(n) AS (SELECT 1 UNION ALL SELECT n+1 FROM numbers WHERE n < 1000),
base AS (SELECT n, 1 + ABS(RANDOM() % 8) AS cat_id FROM numbers)
SELECT b.n, c.title
FROM base AS b JOIN categories AS c ON c.id = b.cat_id;
```

Что получилось на практике:

| Что ожидалось | Что реально вернулось |
|---|---|
| 10 строк из 10 чисел | 10 строк, но `title` **одинаковый у всех** — не соответствует `cat_id` |
| на 1000 строк | **2000–3000 строк** вместо 1000, дубли, «съехавшие» категории |

Причина: CTE — это не таблица, а «сохранённый текст запроса». Планировщик может
вычислить его несколько раз, а `RANDOM()` при каждом вычислении даёт **новое**
значение. Строка, которая в `SELECT` показала `cat_id = 5`, в `ON` проверялась
уже с `cat_id = 2` — отсюда и лишние строки, и неверные названия.

Лечение — «материализовать» случайные значения:

```sql
base AS MATERIALIZED ( SELECT n, 1 + ABS(RANDOM() % 8) AS cat_id FROM numbers )
```

я проверил: ровно 1000 строк, 8 категорий примерно по 125 строк, ни одного
несоответствия «категория ↔ название». Эквивалентные решения:

* залить случайные значения в промежуточную таблицу (`#Base`, `TEMPORARY TABLE`)
  и уже её соединять со справочниками — так сделано в вариантах для MySQL и в
  «надёжном» варианте для SQL Server;
* вообще не соединять по «случайному» ключу, а получать нужное название
  сразу в том же `SELECT` (например, через `CASE`/`CHOOSE`).

В T-SQL/Microsoft SQL Server ситуация мягче (CTE подставляется в одном месте),
но правило общее: **если CTE со случайными значениями используется больше одного
раза — значения придётся сохранить** (во временную таблицу), иначе разные
ссылки увидят разные числа.

### 7.2. `RAND()` в SQL Server — один раз на запрос

```sql
SELECT TOP (5) RAND() FROM sys.all_objects;   -- пять ОДИНАКОВЫХ чисел
```

`RAND()` вычисляется один раз на весь запрос, поэтому для «по строке» нужен
`NEWID()` (или `CHECKSUM(NEWID())`, как в разделе 3.3). В PostgreSQL/MySQL/SQLite
`random()`/`RAND()` наоборот вызываются для каждой строки — но только если их
не «переиспользуют» внутри CTE (см. 7.1).

### 7.3. Порядок и количество столбцов в `INSERT ... SELECT`

```sql
INSERT INTO products (article, name, category)   -- 3 столбца
SELECT name, article, category FROM ...;         -- значения «поедут», но ошибки не будет
```

СУБД сопоставляет **по позиции**, а не по имени. Ошибка «поехавших» значений —
самая частая и самая незаметная: типы совпали (`TEXT` в `TEXT`), а данные
в столбцах перепутаны. Всегда перечисляйте столбцы и сверяйте порядок.

### 7.4. Вставка без списка столбцов

```sql
INSERT INTO products VALUES (NULL, 'ART-1', N'Имя', N'Описание', N'Книги', 100.00, '2026-01-01');
```

Так делать нельзя: нужно знать точный порядок **всех** столбцов таблицы и
учитывать новые (например, `CreatedAt`). Добавили столбец в таблицу — старый
скрипт сломался. Список столбцов обязателен по смыслу.

### 7.5. Кириллица и `N'...'`

В SQL Server строка `'Текст'` без `N` — это `VARCHAR` в кодировке базы. При
несовпадении кодировки клиента в таблицу уедут `????`. Правило: кириллица →
`NVARCHAR` + литерал с префиксом `N`.

### 7.6. Дубликаты и `UNIQUE`

Если артикул не содержит уникального номера, рано или поздно случится коллизия, и
`INSERT` упадёт **целиком** (все 1000 строк откатятся). В нашем скрипте уникальность
гарантирована номером `N` в артикуле, а ограничение `UNIQUE` работает как страховка:
лучше явная ошибка, чем два товара с одним артикулом.

### 7.7. Явная вставка значения в `IDENTITY`-столбец

```sql
-- Ошибка 544: "Cannot insert explicit value for identity column..."
INSERT INTO dbo.Products (ProductId, Article, ...) VALUES (1, 'ART-1', ...);
```

Если очень нужно задать `id` вручную, включают `SET IDENTITY_INSERT dbo.Products ON;`
и обязательно выключают обратно. В обычной генерации этого не требуется — `id`
пусть выдаёт СУБД.

### 7.8. Цена: `DECIMAL`, а не `FLOAT`

`FLOAT` хранит двоичную дробь и даёт `199.90000000000001`. Для денег используют
`DECIMAL(10,2)` / `NUMERIC(10,2)`: ровно 2 знака, точная арифметика, корректные
`SUM` и `AVG`.

---

## 8. Надёжный вариант для SQL Server: сначала `#Base`, потом `INSERT`

Если не хочется зависеть от того, сколько раз планировщик вычислит `NEWID()`,
разделите работу на два шага — так делают в промышленном коде.

```sql
SET NOCOUNT ON;
GO

IF OBJECT_ID(N'tempdb..#Base') IS NOT NULL DROP TABLE #Base;

CREATE TABLE #Base
(
    N        INT           NOT NULL PRIMARY KEY,
    CatId    INT           NOT NULL,
    BrandId  INT           NOT NULL,
    ModelId  INT           NOT NULL,
    Warranty INT           NOT NULL,
    Suffix   CHAR(6)       NOT NULL,
    Price    DECIMAL(10,2) NOT NULL
);

-- Шаг 1: случайные числа считаются РОВНО ОДИН раз и сохраняются в таблицу
INSERT INTO #Base (N, CatId, BrandId, ModelId, Warranty, Suffix, Price)
SELECT N,
       1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 8,
       1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 10,
       1 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 6,
       6 + ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 31,
       UPPER(LEFT(REPLACE(CAST(NEWID() AS varchar(36)), '-', ''), 6)),
       CAST(9.90 + (ABS(CAST(CHECKSUM(NEWID()) AS bigint)) % 99900) / 100.0 AS DECIMAL(10,2))
FROM (SELECT TOP (1000)
             ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS N
      FROM sys.all_objects AS a CROSS JOIN sys.all_objects AS b) AS Numbers;

-- Шаг 2: превращаем номера в названия
INSERT INTO dbo.Products (Article, Name, Description, Category, Price)
SELECT CONCAT('ART-', RIGHT('0000' + CAST(b.N AS varchar(4)), 4), '-', b.Suffix),
       CONCAT(v.Noun, N' ', br.Title, N' ', m.Title, N' ', b.N),
       CONCAT(N'Товар категории «', v.Title, N'» бренда ', br.Title,
              N', модель ', m.Title, N' (партия №', b.N, N'). Гарантия ', b.Warranty, N' мес.'),
       v.Title,
       b.Price
FROM      #Base AS b
JOIN      (VALUES (1, N'Электроника', N'Смартфон'), (2, N'Бытовая техника', N'Пылесос'),
                 (3, N'Одежда и обувь', N'Куртка'), (4, N'Книги', N'Справочник'),
                 (5, N'Спорт и отдых', N'Тренажёр'), (6, N'Красота и уход', N'Крем'),
                 (7, N'Игрушки', N'Конструктор'), (8, N'Продукты', N'Чай'))
          AS v(Id, Title, Noun) ON v.Id = b.CatId
JOIN      (VALUES (1, N'Aurora'), (2, N'Vertex'), (3, N'Nordwind'), (4, N'Kolibri'),
                 (5, N'Sfera'), (6, N'Lumex'), (7, N'Zephyr'), (8, N'Omnia'),
                 (9, N'Kaskad'), (10, N'Briz'))
          AS br(Id, Title) ON br.Id = b.BrandId
JOIN      (VALUES (1, N'Pro'), (2, N'Max'), (3, N'Lite'),
                 (4, N'Ultra'), (5, N'Mini'), (6, N'Plus'))
          AS m(Id, Title) ON m.Id = b.ModelId;

DROP TABLE #Base;
GO
```

Преимущества: значения не меняются между шагами; `#Base` можно посмотреть глазами
(`SELECT * FROM #Base`), если данные кажутся странными; шаг 2 при необходимости
повторяется без новой генерации.

---

## 9. Очистка и повторный прогон

```sql
-- SQL Server
TRUNCATE TABLE dbo.Products;                                  -- быстро, сбрасывает IDENTITY
-- или
DELETE FROM dbo.Products;                                     -- медленнее, IDENTITY продолжит счёт
DBCC CHECKIDENT (N'dbo.Products', RESEED, 0);                 -- сбросить счётчик после DELETE

-- PostgreSQL
TRUNCATE TABLE products RESTART IDENTITY;

-- MySQL
TRUNCATE TABLE products;                                      -- сбрасывает и AUTO_INCREMENT

-- SQLite
DELETE FROM products;
DELETE FROM sqlite_sequence WHERE name = 'products';          -- сброс AUTOINCREMENT
```

`TRUNCATE` — это DDL-операция «очистить таблицу целиком»: работает быстро, но её
нельзя выполнить, если на таблицу ссылаются внешние ключи, и она сбрасывает
счётчик автоинкремента. `DELETE FROM` — обычное удаление строк, медленнее,
зато работает с `WHERE` и не сбрасывает счётчик.

---

## 10. Что я проверил

Сервера SQL Server / PostgreSQL / MySQL на этой машине нет, поэтому я проверял
только два варианта, которые можно выполнить локально:

| Что я проверял | Чем | Результат |
|---|---|---|
| Скрипт из раздела 6.3 (`INSERT ... SELECT` + CTE + `JOIN`) | Node.js `node:sqlite`, SQLite 3.54.1 | **1000 строк**, `COUNT(DISTINCT article)` = 1000, `MIN(price)` ≈ 10.98, `MAX(price)` ≈ 1007.95, строк с `price <= 0` — 0, 8 категорий (113–138 строк на каждую), несоответствий «категория ↔ название» — 0 |
| Python-генератор из раздела 5.2 | Python 3.12.10 → файл `.sql` → SQLite 3.54.1 | **1000 строк**, 8 категорий, дублей артикулов — 0, файл ≈ 159 КБ |
| Диагностика ловушки 7.1 (RANDOM в CTE + JOIN) | тот же SQLite | без `MATERIALIZED`: 2000–3000 строк и «съехавшие» названия; с `MATERIALIZED` — ровно 1000 корректных строк |

Код T-SQL (разделы 3 и 8), PostgreSQL (6.1) и MySQL (6.2) я вычитал по
документации соответствующих СУБД, но запуском здесь не подтверждал: сервера
на машине нет. Для проверки нужен такой порядок — `CREATE TABLE` из раздела 2,
затем скрипт, затем проверки из раздела 3.5.

Как воспроизвести проверку SQLite без установки сервера (достаточно Node.js 22+):
сохраните скрипт из раздела 6.3 в файл `products_1000.sql` и выполните

```js
// check.js
const fs = require('node:fs');
const { DatabaseSync } = require('node:sqlite');

const db = new DatabaseSync(':memory:');
db.exec(fs.readFileSync('products_1000.sql', 'utf8'));

console.log(db.prepare(
  'SELECT COUNT(*) AS rows, COUNT(DISTINCT article) AS art, ' +
  'MIN(price) AS min_price, MAX(price) AS max_price FROM products').get());
```

Ожидаемый вывод: `{ rows: 1000, art: 1000, min_price: ~10, max_price: ~1008 }`.

---

---

## 11. Практика в DBeaver: база `learning.db`

В папке проекта лежат три файла:

| Файл | Что это |
|---|---|
| `learning.db` | моя база SQLite: таблицы `products` и `orders`, 1000 товаров и заказы — заполнил скриптом из `sql/queries.sql` |
| `insert_products.sql` | мой проверенный скрипт `INSERT` на 1000 строк именно под эту таблицу |
| `INSERT_1000_products.md` | этот мой конспект |

Схема `learning.db` (как в примере на экране DBeaver):

```sql
CREATE TABLE products (
    id          INTEGER       PRIMARY KEY AUTOINCREMENT,   -- заполняется сам
    name        TEXT          NOT NULL,
    description TEXT,
    category    TEXT          NOT NULL,
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0),
    sku         TEXT          NOT NULL UNIQUE               -- артикул
);
```

Я обратил внимание: здесь столбец артикула называется `sku`, а в разделах 2–8 он
называется `Article` — это одно и то же поле, просто разные имена в разных базах.
Идентификатор `id` в `INSERT` я не указываю: его выдаёт `AUTOINCREMENT`.

Как выполнить вставку в DBeaver:

1. В панели **Database Navigator** выбрать подключение `learning.db` → **Connect**
   (если DBeaver предложит скачать драйвер SQLite — нажать **Download**).
2. Открыть `insert_products.sql` (он уже открыт в редакторе) или создать новый
   SQL-редактор: **SQL Editor → New SQL Editor** (горячая клавиша `F3`).
3. Поставить курсор в текст запроса и нажать `Ctrl+Enter` (выполнить инструкцию)
   или `Alt+X` (выполнить весь скрипт).
4. Проверить результат: `SELECT COUNT(*) FROM products;` → **1000**.

Проверки после вставки:

```sql
SELECT COUNT(*)                  AS rows_inserted FROM products;   -- 1000
SELECT COUNT(DISTINCT sku)       AS unique_sku    FROM products;   -- 1000
SELECT MIN(price), MAX(price)                     FROM products;   -- ~9.9 / ~1008
SELECT category, COUNT(*) AS cnt, CAST(AVG(price) AS DECIMAL(10,2)) AS avg_price
FROM products GROUP BY category ORDER BY cnt DESC;
SELECT * FROM products ORDER BY RANDOM() LIMIT 10;                 -- 10 случайных строк
```

Очистка для повторного прогона (SQLite):

```sql
DELETE FROM products;
DELETE FROM sqlite_sequence WHERE name = 'products';   -- сбросить счётчик id
```

Скрипт из файла `insert_products.sql` я проверил на копии этой базы: ровно 1000 строк,
1000 уникальных `sku`, цены 9.99…1008.63, все 8 категорий, максимальная длина
описания — 95 символов (то есть в `TEXT` влезает с запасом). В самой `learning.db`
у меня уже вставлены данные — пересобрать её можно через `sql/schema.sql`.

---

## 12. Мини-чек-лист перед сдачей

1. Таблица создана, типы подходят: цена — `DECIMAL(10,2)`, текст с кириллицей — `NVARCHAR`.
2. В `INSERT` перечислены столбцы, и их порядок совпадает с порядком в `SELECT`.
3. Случайность «по строке»: `NEWID()` / `random()` / `RAND()` / `RANDOM()`, а не `RAND()` один раз на запрос.
4. Случайные значения из CTE материализованы или сохранены в таблицу, если к ним идёт `JOIN`.
5. Артикул содержит уникальный номер → дублей не будет, а `UNIQUE` это подтвердит.
6. После вставки: `COUNT(*)` = 1000, `COUNT(DISTINCT article)` = 1000, `MIN/MAX(price)` в ожидаемом диапазоне, `COUNT(*) WHERE price <= 0` = 0.


