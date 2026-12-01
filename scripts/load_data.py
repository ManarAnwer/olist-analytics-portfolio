"""Load every CSV in data/raw into data/olist.duckdb (one table per file).

Run once, from the project root:
    python scripts/load_data.py            # refuses if the database already exists
    python scripts/load_data.py --rebuild  # drop and rebuild the database

The CSVs in data/raw are only ever READ. Nothing in this script writes to,
renames or deletes them.

Table names
-----------
Known Kaggle file names map to short names (see TABLE_NAMES). Any other CSV
gets a name derived from its file name (lowercase, 'olist_' / '_dataset'
stripped) and a warning, so nothing in data/raw is silently skipped.

Column names
------------
Normalised to snake_case (lowercase, non-alphanumerics -> '_'). The Olist
files are already snake_case, so they are unchanged, typos included
(product_name_lenght). marketing_AB.csv becomes user_id, test_group,
converted, total_ads, most_ads_day, most_ads_hour; its unnamed leading
pandas index column is dropped. Zip-code prefixes are
loaded as VARCHAR so leading zeros survive.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent

# Kaggle file stem (lowercase) -> table name
TABLE_NAMES = {
    # olistbr/brazilian-ecommerce
    "olist_orders_dataset": "orders",
    "olist_customers_dataset": "customers",
    "olist_order_items_dataset": "order_items",
    "olist_order_payments_dataset": "order_payments",
    "olist_order_reviews_dataset": "order_reviews",
    "olist_products_dataset": "products",
    "olist_sellers_dataset": "sellers",
    "olist_geolocation_dataset": "geolocation",
    "product_category_name_translation": "category_translation",
    # olistbr/marketing-funnel-olist
    "olist_marketing_qualified_leads_dataset": "mql",
    "olist_closed_deals_dataset": "closed_deals",
    # faviovaz/marketing-ab-testing
    "marketing_ab": "ab_test",
}


def snake(name: str) -> str:
    s = re.sub(r"[^0-9a-zA-Z]+", "_", name.strip()).strip("_").lower()
    return s or "unnamed"


def table_name_for(path: Path) -> tuple[str, bool]:
    stem = path.stem.lower()
    if stem in TABLE_NAMES:
        return TABLE_NAMES[stem], True
    guess = snake(re.sub(r"^olist_|_dataset$", "", stem))
    return guess, False


def qident(name: str) -> str:
    return '"' + name.replace('"', '""') + '"'


def load_csv(con: duckdb.DuckDBPyConnection, path: Path, table: str) -> None:
    src = str(path).replace("'", "''")
    # sample_size=-1: scan the whole file for type detection (avoids late
    # type errors, e.g. a zip prefix that looks numeric for 20k rows).
    reader = f"read_csv('{src}', header=true, sample_size=-1)"
    cols = [r[0] for r in con.execute(f"DESCRIBE SELECT * FROM {reader}").fetchall()]
    # Zip prefixes are codes, not numbers: keep leading zeros ('01001').
    zips = [c for c in cols if "zip_code_prefix" in c.lower()]
    if zips:
        types = ", ".join(f"'{c}': 'VARCHAR'" for c in zips)
        reader = f"read_csv('{src}', header=true, sample_size=-1, types={{{types}}})"

    select, seen = [], set()
    for i, col in enumerate(cols):
        # pandas index written to CSV: empty header -> DuckDB names it column0
        if i == 0 and re.fullmatch(r"column0+|unnamed_?0|", col.lower()):
            continue
        new = snake(col)
        while new in seen:
            new += "_"
        seen.add(new)
        select.append(f"{qident(col)} AS {qident(new)}")

    con.execute(f"CREATE TABLE {qident(table)} AS SELECT {', '.join(select)} FROM {reader}")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--raw", type=Path, default=ROOT / "data" / "raw")
    ap.add_argument("--db", type=Path, default=ROOT / "data" / "olist.duckdb")
    ap.add_argument("--rebuild", action="store_true", help="delete and rebuild an existing database")
    args = ap.parse_args()

    csvs = sorted(p for p in args.raw.glob("*") if p.is_file() and p.suffix.lower() == ".csv")
    if not csvs:
        print(f"No CSV files found in {args.raw}.\n"
              "Download and unzip the Kaggle datasets there, then re-run:\n"
              "  olistbr/brazilian-ecommerce, olistbr/marketing-funnel-olist, "
              "faviovaz/marketing-ab-testing", file=sys.stderr)
        return 1

    if args.db.exists():
        if not args.rebuild:
            print(f"{args.db} already exists. The database is read-only for analysis; "
                  "pass --rebuild to recreate it from data/raw.", file=sys.stderr)
            return 1
        args.db.unlink()
        Path(str(args.db) + ".wal").unlink(missing_ok=True)

    # Build into a temp file and move into place only on success,
    # so a failed load never leaves a half-built database behind.
    tmp = args.db.with_suffix(".duckdb.tmp")
    tmp.unlink(missing_ok=True)
    args.db.parent.mkdir(parents=True, exist_ok=True)

    plan, used = [], {}
    for p in csvs:
        table, known = table_name_for(p)
        if table in used:
            print(f"ERROR: {p.name} and {used[table]} both map to table '{table}'", file=sys.stderr)
            return 1
        used[table] = p.name
        if not known:
            print(f"WARNING: {p.name} is not a known Olist file; loading as '{table}'", file=sys.stderr)
        plan.append((p, table))

    con = duckdb.connect(str(tmp))
    try:
        for p, table in plan:
            print(f"Loading {p.name:<50} -> {table}")
            load_csv(con, p, table)
        con.execute("CHECKPOINT")

        print("\n=== Tables in", args.db.name, "===")
        for _, table in sorted(plan, key=lambda x: x[1]):
            n = con.execute(f"SELECT COUNT(*) FROM {qident(table)}").fetchone()[0]
            cols = con.execute(f"DESCRIBE {qident(table)}").fetchall()
            print(f"\n{table}: {n:,} rows, {len(cols)} columns")
            for c in cols:
                print(f"  - {c[0]} ({c[1]})")

        missing = sorted(set(TABLE_NAMES.values()) - set(used))
        if missing:
            print(f"\nNote: expected tables not loaded (CSV not in {args.raw}): {', '.join(missing)}")
    except Exception:
        con.close()
        tmp.unlink(missing_ok=True)
        raise
    con.close()
    tmp.replace(args.db)
    print(f"\nDone: {args.db}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
