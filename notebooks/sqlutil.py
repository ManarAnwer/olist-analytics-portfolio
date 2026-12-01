"""Run the named queries saved in sql/*.sql.

Each query in a SQL file starts with a line `-- check: <id> <name>`. This helper splits the
file on those lines, so a notebook runs exactly the SQL that is saved in sql/ (no copies).
The database is always opened read-only.
"""
import re
from pathlib import Path
import duckdb

ROOT = Path(__file__).resolve().parents[1]

def connect():
    return duckdb.connect(str(ROOT / "data" / "olist.duckdb"), read_only=True)

def load_checks(sql_file):
    text = (ROOT / "sql" / sql_file).read_text()
    blocks = re.split(r"^-- check: ", text, flags=re.M)[1:]
    out = {}
    for b in blocks:
        header, body = b.split("\n", 1)
        name = header.split()[1]          # "2.1 customer_level" -> "customer_level"
        out[name] = body.strip().rstrip(";")
    return out

def run(con, sql_file, name):
    return con.sql(load_checks(sql_file)[name]).df()
