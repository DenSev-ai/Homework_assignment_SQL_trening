# -*- coding: utf-8 -*-
"""injection_demo.py — моё мини-демо SQL-инъекции и защиты параметризацией.

Одну и ту же логику «найти товар по артикулу» я написал дважды:
  1) ОПАСНО — SQL склеивается строкой через f-string;
  2) БЕЗОПАСНО — параметризованный запрос с placeholder `?` (sqlite3).

Я запускаю так:
    python code/injection_demo.py
    python code/injection_demo.py "ART-0001"          # мой «ввод пользователя»
"""
from __future__ import annotations

import sqlite3
import sys
from pathlib import Path

DB_PATH = Path(__file__).resolve().parent.parent / "learning.db"
MALICIOUS = "' OR '1'='1"     # классическая инъекция: делает условие всегда истинным


def unsafe_lookup(con: sqlite3.Connection, user_input: str) -> tuple[str, int]:
    """❌ Так я не делаю: значение подставляется прямо в текст запроса."""
    sql = f"SELECT COUNT(*) FROM products WHERE sku = '{user_input}'"
    return sql, con.execute(sql).fetchone()[0]


def safe_lookup(con: sqlite3.Connection, user_input: str) -> tuple[str, int]:
    """✅ Так я и делаю: SQL и значение передаются раздельно — базе нечего «склеивать»."""
    sql = "SELECT COUNT(*) FROM products WHERE sku = ?"
    return sql, con.execute(sql, (user_input,)).fetchone()[0]


def main() -> int:
    user_input = sys.argv[1] if len(sys.argv) > 1 else MALICIOUS
    con = sqlite3.connect(DB_PATH)
    total = con.execute("SELECT COUNT(*) FROM products").fetchone()[0]
    sample = con.execute("SELECT sku FROM products ORDER BY id LIMIT 1").fetchone()

    print(f"База: {DB_PATH}")
    print(f"Всего товаров в таблице: {total}")
    print(f"Ввод «пользователя»: {user_input!r}\n")

    if sample:
        legit = sample[0]
        print("=" * 72)
        print(f"1) НОРМАЛЬНЫЙ ввод: {legit!r} (артикул, который реально есть в базе)")
        sql, cnt = unsafe_lookup(con, legit)
        print("   ❌ небезопасно:", sql)
        print(f"      найдено строк: {cnt}")
        sql, cnt = safe_lookup(con, legit)
        print("   ✅ безопасно:  ", sql)
        print(f"      найдено строк: {cnt}")

    print("=" * 72)
    print("2) АТАКА: подставляем инъекцию вместо артикула")
    sql, cnt = unsafe_lookup(con, user_input)
    print("   ❌ небезопасно:", sql)
    print(f"      найдено строк: {cnt}   <-- видно, что вернулась {'вся таблица' if cnt == total else 'чужая выборка'}")
    sql, cnt = safe_lookup(con, user_input)
    print("   ✅ безопасно:  ", sql, "  (значение передаётся параметром)")
    print(f"      найдено строк: {cnt}   <-- инъекция не сработала")
    print("=" * 72)
    print("Мой вывод: конкатенация SQL-строки = дыра, параметризация (?) её закрывает.")

    con.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
