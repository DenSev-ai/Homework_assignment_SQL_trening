# -*- coding: utf-8 -*-
"""seed.py — мой генератор тестовых данных для learning.db (SQLite).

Что он у меня делает:
  * создаёт таблицы products и orders, если их ещё нет (как в sql/schema.sql);
  * заполняет products (по умолчанию 1000 строк) — все вставки у меня ПАРАМЕТРИЗОВАННЫЕ
    (placeholders ?), без склейки SQL-строк: так данные нельзя «подменить» инъекцией;
  * заполняет orders (по умолчанию 300 заказов), ссылаясь на реальные id товаров.

Как я его запускаю:
    python code/seed.py                     # 1000 товаров + 300 заказов
    python code/seed.py --products 200 --orders 50
    python code/seed.py --force             # дозаполнить, даже если данные уже есть
    python code/seed.py --reset             # пересоздать таблицы с нуля

Я сделал этот файл как альтернативу SQL-скриптам (sql/insert_products.sql и блок 1.2
в sql/queries.sql): результат тот же, но данные генерирует Python.
ВАЖНО: поверх базы, которую я уже заполнил через queries.sql, этот скрипт не запускаю —
иначе товаров станет больше (артикулы уникальны, дубли не возникнут, но объём данных
удвоится).
"""
from __future__ import annotations

import argparse
import random
import sqlite3
from pathlib import Path

DB_PATH = Path(__file__).resolve().parent.parent / "learning.db"

CATEGORIES = [
    ("Электроника", "Смартфон"),
    ("Бытовая техника", "Пылесос"),
    ("Одежда и обувь", "Куртка"),
    ("Книги", "Справочник"),
    ("Спорт и отдых", "Тренажёр"),
    ("Красота и уход", "Крем"),
    ("Игрушки", "Конструктор"),
    ("Продукты", "Чай"),
]
BRANDS = ["Aurora", "Vertex", "Nordwind", "Kolibri", "Sfera",
          "Lumex", "Zephyr", "Omnia", "Kaskad", "Briz"]
MODELS = ["Pro", "Max", "Lite", "Ultra", "Mini", "Plus"]
ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

SCHEMA = """
CREATE TABLE IF NOT EXISTS products (
    id          INTEGER       PRIMARY KEY AUTOINCREMENT,
    name        TEXT          NOT NULL,
    description TEXT,
    category    TEXT          NOT NULL,
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0),
    sku         TEXT          NOT NULL UNIQUE
);
CREATE TABLE IF NOT EXISTS orders (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id INTEGER NOT NULL,
    quantity   INTEGER NOT NULL CHECK (quantity > 0),
    order_date DATE    NOT NULL DEFAULT (date('now')),
    FOREIGN KEY (product_id) REFERENCES products (id)
);
CREATE INDEX IF NOT EXISTS idx_products_category ON products (category);
CREATE INDEX IF NOT EXISTS idx_orders_product_id ON orders (product_id);
"""


def make_article(n: int) -> str:
    """Артикул вида ART-0042-7K3Q9Z: уникален, т.к. содержит номер партии n."""
    tail = "".join(random.choice(ALPHABET) for _ in range(6))
    return f"ART-{n:04d}-{tail}"


def make_products(count: int) -> list[tuple[str, str, str, float, str]]:
    rows = []
    for n in range(1, count + 1):
        category, noun = random.choice(CATEGORIES)
        brand = random.choice(BRANDS)
        model = random.choice(MODELS)
        warranty = random.randint(6, 36)
        name = f"{noun} {brand} {model} {n}"
        description = (f"Товар категории «{category}» бренда {brand}, "
                       f"модель {model} (партия №{n}). Гарантия {warranty} мес.")
        price = round(random.uniform(9.90, 999.99), 2)
        rows.append((name, description, category, price, make_article(n)))
    return rows


def prepare(con: sqlite3.Connection, reset: bool) -> None:
    con.executescript("PRAGMA foreign_keys = ON;")
    if reset:
        con.executescript("DROP TABLE IF EXISTS orders; DROP TABLE IF EXISTS products;")
    con.executescript(SCHEMA)
    con.commit()


def main() -> int:
    parser = argparse.ArgumentParser(description="Моё заполнение learning.db тестовыми данными")
    parser.add_argument("--products", type=int, default=1000, help="сколько товаров создать")
    parser.add_argument("--orders", type=int, default=300, help="сколько заказов создать")
    parser.add_argument("--reset", action="store_true", help="пересоздать таблицы")
    parser.add_argument("--force", action="store_true", help="не проверять, что база пустая")
    parser.add_argument("--seed", type=int, default=2026, help="фиксировать генератор случайных чисел")
    args = parser.parse_args()

    random.seed(args.seed)
    con = sqlite3.connect(DB_PATH)
    prepare(con, args.reset)

    products_cnt = con.execute("SELECT COUNT(*) FROM products").fetchone()[0]
    if products_cnt and not (args.force or args.reset):
        print(f"У меня в products уже {products_cnt} строк, поэтому ничего не меняю "
              f"(для дозаполнения есть --force, для пересоздания --reset).")
        con.close()
        return 0

    # Параметризованная вставка: значения передаются отдельно от текста запроса.
    con.executemany(
        "INSERT INTO products (name, description, category, price, sku) VALUES (?, ?, ?, ?, ?)",
        make_products(args.products),
    )
    con.commit()

    ids = [row[0] for row in con.execute("SELECT id FROM products")]
    orders = [
        (
            random.choice(ids),
            random.randint(1, 5),
            con.execute("SELECT date('now', ?)", (f"-{random.randint(0, 90)} days",)).fetchone()[0],
        )
        for _ in range(args.orders)
    ] if ids else []
    con.executemany(
        "INSERT INTO orders (product_id, quantity, order_date) VALUES (?, ?, ?)",
        orders,
    )
    con.commit()

    prod = con.execute("SELECT COUNT(*) FROM products").fetchone()[0]
    ords = con.execute("SELECT COUNT(*) FROM orders").fetchone()[0]
    uniq = con.execute("SELECT COUNT(DISTINCT sku) FROM products").fetchone()[0]
    print(f"OK: products={prod} (уникальных sku={uniq}), orders={ords}, база: {DB_PATH}")
    con.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
