#!/usr/bin/env python3
"""Generate GoogleSQL and execute the same relational contracts in SQLite."""
import argparse
import json
import sqlite3
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from urllib.request import urlopen
from urllib.parse import parse_qs, urlparse

from fixtures import EXPECTED, SCENARIOS, SOURCES

ROOT = Path(__file__).resolve().parent
DATASET = "commerce_dw_lab"
INTEGER_COLUMNS = {"batch_id", "version", "qty", "unit_price_cents"}


class FixtureAPI(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        source = SOURCES.get(url.path.lstrip("/"))
        if source is None:
            self.send_error(404)
            return
        offset = int(parse_qs(url.query).get("offset", [0])[0])
        page = source.rows[offset:offset + 2]
        following = offset + len(page)
        payload = {"records": [dict(zip(source.columns, row)) for row in page],
                   "next_offset": following if following < len(source.rows) else None}
        body = json.dumps(payload).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def fetch_api():
    server = ThreadingHTTPServer(("127.0.0.1", 0), FixtureAPI)
    thread = Thread(target=server.serve_forever, daemon=True)
    thread.start()
    records = {}
    try:
        for name, source in SOURCES.items():
            rows = []
            offset = 0
            while offset is not None:
                with urlopen(f"http://127.0.0.1:{server.server_port}/{name}?offset={offset}", timeout=5) as response:
                    page = json.load(response)
                rows.extend(tuple(record[col] for col in source.columns) for record in page["records"])
                offset = page["next_offset"]
            assert tuple(rows) == source.rows, f"API pagination mismatch: {name}"
            records[name] = rows
    finally:
        server.shutdown()
        server.server_close()
        thread.join()
    return records


def table(name, cloud):
    return f"`{DATASET}.{name}`" if cloud else name


def distinct_versions(name, batch, cloud):
    columns = ", ".join(SOURCES[name].columns[1:])
    return f"SELECT DISTINCT {columns} FROM {table('raw_' + name, cloud)} WHERE batch_id <= {batch}"


def current_query(name, batch, cloud):
    source = SOURCES[name]
    columns = ", ".join(source.columns[1:])
    keys = ", ".join(source.key)
    return f"""WITH versions AS ({distinct_versions(name, batch, cloud)}), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY {keys} ORDER BY version DESC) AS rn
  FROM versions
)
SELECT {columns} FROM ranked WHERE rn = 1"""


def conflicts(batch, cloud):
    queries = []
    for name, source in SOURCES.items():
        keys = ", ".join((*source.key, "version"))
        queries.append(f"SELECT COUNT(*) FROM (SELECT {keys} FROM ({distinct_versions(name, batch, cloud)}) GROUP BY {keys} HAVING COUNT(*) > 1)")
    queries.append(f"SELECT COUNT(*) FROM (SELECT order_id, line_id FROM {table('raw_orders', cloud)} WHERE batch_id <= {batch} GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)")
    return "SELECT " + " + ".join(f"({query})" for query in queries) + " AS conflicts"


def quality_query(cloud):
    orders = table("current_orders", cloud)
    products = table("current_products", cloud)
    shipments = table("current_shipments", cloud)
    return f"""SELECT
  (SELECT COUNT(*) FROM {orders} o LEFT JOIN {products} p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM {shipments} s WHERE NOT EXISTS (SELECT 1 FROM {orders} o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM {orders} WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM {orders} GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations"""


def mart_query(cloud, products=False):
    date = "o.order_date, p.category" if products else "o.order_date"
    return f"""SELECT {date},
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM {table('current_orders', cloud)} o
JOIN {table('current_products', cloud)} p ON o.product_id = p.product_id
LEFT JOIN {table('current_shipments', cloud)} s ON o.order_id = s.order_id
GROUP BY {date} ORDER BY {date}"""


def sql_literal(value, column):
    if column in INTEGER_COLUMNS:
        return str(value)
    prefix = "DATE " if column == "order_date" else ""
    return prefix + "'" + str(value).replace("'", "''") + "'"


def setup_sql(records):
    statements = [f"CREATE SCHEMA IF NOT EXISTS `{DATASET}` OPTIONS(location='US', default_table_expiration_days=7);"]
    for name, source in SOURCES.items():
        structs = ["STRUCT(" + ", ".join(f"{sql_literal(value, column)} AS {column}" for column, value in zip(source.columns, row)) + ")" for row in records[name]]
        statements.append(f"CREATE OR REPLACE TABLE {table('raw_' + name, True)} AS\nSELECT * FROM UNNEST([\n  " + ",\n  ".join(structs) + "\n]);")
    return "\n\n".join(statements) + "\n"


def snapshot_sql(batch):
    parts = [f"ASSERT ({conflicts(batch, True)}) = 0 AS 'Conflicting source versions or date changes';"]
    for name in SOURCES:
        layout = " PARTITION BY order_date CLUSTER BY product_id, order_id" if name == "orders" else ""
        parts.append(f"CREATE OR REPLACE TABLE {table('current_' + name, True)}{layout} AS\n{current_query(name, batch, True)};")
    parts.append(f"ASSERT ({quality_query(True)}) = 0 AS 'Warehouse quality check failed';")
    parts.append(f"CREATE OR REPLACE VIEW {table('daily_sales', True)} AS\n{mart_query(True)};")
    parts.append(f"CREATE OR REPLACE VIEW {table('daily_category_sales', True)} AS\n{mart_query(True, True)};")
    parts.append(f"SELECT * FROM {table('daily_sales', True)} ORDER BY order_date;")
    return "\n\n".join(parts) + "\n"


def merge_sql(batch):
    parts = [f"ASSERT ({conflicts(batch, True)}) = 0 AS 'Conflicting source versions or date changes';", "BEGIN TRANSACTION;"]
    for name, source in SOURCES.items():
        columns = source.columns[1:]
        keys = " AND ".join(f"T.{key} = S.{key}" for key in source.key)
        if name == "orders":
            dates = sorted({row[source.columns.index('order_date')] for row in source.rows if row[0] == batch})
            if not dates:
                continue
            predicate = ", ".join(f"DATE '{value}'" for value in dates)
            keys += f" AND T.order_date IN ({predicate}) AND T.order_date = S.order_date"
        raw_batch = table("raw_" + name, True)
        ranked = current_query(name, batch, True)
        matching_batch = " AND ".join(f"R.{key} = S.{key}" for key in source.key)
        # Lookup affected keys in this batch, then use the highest version across the retained history.
        incoming = f"SELECT S.* FROM ({ranked}) S WHERE EXISTS (SELECT 1 FROM {raw_batch} R WHERE R.batch_id = {batch} AND {matching_batch})"
        updates = ", ".join(f"{column} = S.{column}" for column in columns if column not in source.key)
        parts.append(f"MERGE {table('current_' + name, True)} T USING ({incoming}) S ON {keys}\nWHEN MATCHED AND S.version > T.version THEN UPDATE SET {updates}\nWHEN NOT MATCHED THEN INSERT ({', '.join(columns)}) VALUES ({', '.join('S.' + col for col in columns)});")
    parts += [f"ASSERT ({quality_query(True)}) = 0 AS 'Warehouse quality check failed';", "COMMIT TRANSACTION;", f"SELECT * FROM {table('daily_sales', True)} ORDER BY order_date;"]
    return "\n\n".join(parts) + "\n"


def verify_local(records):
    connection = sqlite3.connect(":memory:")
    for name, source in SOURCES.items():
        definitions = ", ".join(f"{column} {'INTEGER' if column in INTEGER_COLUMNS else 'TEXT'} NOT NULL" for column in source.columns)
        connection.execute(f"CREATE TABLE raw_{name} ({definitions})")
        connection.executemany(f"INSERT INTO raw_{name} VALUES ({','.join('?' for _ in source.columns)})", records[name])
    report = []
    for batch, label in SCENARIOS.items():
        count = connection.execute(conflicts(batch, False)).fetchone()[0]
        if batch == 6:
            assert count == 1
            assert connection.execute(mart_query(False)).fetchall() == EXPECTED[5]
            report.append({"batch": label, "conflicts": count, "prior_mart_preserved": True})
            continue
        assert count == 0
        for name in SOURCES:
            connection.execute(f"DROP TABLE IF EXISTS current_{name}")
            connection.execute(f"CREATE TABLE current_{name} AS {current_query(name, batch, False)}")
        assert connection.execute(quality_query(False)).fetchone()[0] == 0
        actual = connection.execute(mart_query(False)).fetchall()
        assert actual == EXPECTED[batch], (label, actual)
        category = connection.execute(mart_query(False, True)).fetchall()
        report.append({"batch": label, "daily_sales": actual, "category_sales": category,
                       "order_lines": connection.execute("SELECT COUNT(*) FROM current_orders").fetchone()[0]})
    connection.close()
    return report


def verify_incremental(records):
    connection = sqlite3.connect(":memory:")
    for name, source in SOURCES.items():
        columns = source.columns[1:]
        connection.execute(f"CREATE TABLE raw_{name} ({', '.join(source.columns)})")
        connection.executemany(f"INSERT INTO raw_{name} VALUES ({','.join('?' for _ in source.columns)})", records[name])
        connection.execute(f"CREATE TABLE current_{name} ({', '.join(columns)}, PRIMARY KEY ({', '.join(source.key)}))")
    connection.commit()
    report = []
    for batch in (1, 2, 2, 3, 4, 5, 2, 6):
        conflicts_found = connection.execute(conflicts(batch, False)).fetchone()[0]
        if conflicts_found:
            assert batch == 6 and conflicts_found == 1
            assert connection.execute(mart_query(False)).fetchall() == EXPECTED[5]
            report.append({"batch": batch, "rejected": True, "prior_mart_preserved": True})
            continue
        with connection:
            for name, source in SOURCES.items():
                columns = source.columns[1:]
                matching = " AND ".join(f"R.{key} = S.{key}" for key in source.key)
                incoming = f"SELECT S.* FROM ({current_query(name, batch, False)}) S WHERE EXISTS (SELECT 1 FROM raw_{name} R WHERE R.batch_id = {batch} AND {matching})"
                updates = ", ".join(f"{column}=excluded.{column}" for column in columns if column not in source.key)
                connection.execute(f"INSERT INTO current_{name} ({', '.join(columns)}) {incoming} ON CONFLICT ({', '.join(source.key)}) DO UPDATE SET {updates} WHERE excluded.version > current_{name}.version")
            assert connection.execute(quality_query(False)).fetchone()[0] == 0
        expected_batch = max(batch, report[-1]["effective_batch"]) if report else batch
        actual = connection.execute(mart_query(False)).fetchall()
        assert actual == EXPECTED[expected_batch], (batch, actual)
        report.append({"batch": batch, "effective_batch": expected_batch, "matches_expected": True, "daily_sales": actual})
    connection.close()
    return report


def cost_sql():
    return f"""ASSERT (SELECT SUM(paid_cents) FROM {table('daily_sales', True)}) = 5200 AS 'Previous successful mart must remain';
SELECT * FROM {table('daily_sales', True)} ORDER BY order_date;
CREATE OR REPLACE TABLE {table('cost_demo', True)} PARTITION BY order_date CLUSTER BY product_id AS
SELECT order_date, CONCAT('P', CAST(MOD(n,20) AS STRING)) AS product_id, n AS price_cents, REPEAT('x',128) AS payload
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-12-01', DATE '2026-12-30')) AS order_date
CROSS JOIN UNNEST(GENERATE_ARRAY(1,1000)) AS n;
SELECT order_date, SUM(price_cents) AS cents, SUM(LENGTH(payload)) AS payload_chars
FROM {table('cost_demo', True)} GROUP BY order_date ORDER BY order_date;
SELECT order_date, SUM(price_cents) AS cents, SUM(LENGTH(payload)) AS payload_chars
FROM {table('cost_demo', True)} WHERE order_date = DATE '2026-12-02' GROUP BY order_date ORDER BY order_date;
"""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--fixture-only", action="store_true", help="Use fixture rows directly if local sockets are unavailable")
    args = parser.parse_args()
    records = {name: list(source.rows) for name, source in SOURCES.items()} if args.fixture_only else fetch_api()
    sql_dir = ROOT / "sql"
    sql_dir.mkdir(exist_ok=True)
    (sql_dir / "00_setup.sql").write_text(setup_sql(records))
    for batch, label in SCENARIOS.items():
        (sql_dir / f"{batch:02d}_snapshot_{label}.sql").write_text(snapshot_sql(batch))
        if batch > 1:
            (sql_dir / f"{batch:02d}_merge_{label}.sql").write_text(merge_sql(batch))
    combined = [snapshot_sql(batch) + f"\nCREATE TEMP TABLE ev{batch} AS SELECT {batch} AS batch, * FROM {table('daily_sales', True)};" for batch in (2, 3, 4, 5)]
    combined.append("SELECT * FROM ev2 UNION ALL SELECT * FROM ev3 UNION ALL SELECT * FROM ev4 UNION ALL SELECT * FROM ev5 ORDER BY batch, order_date;")
    (sql_dir / "02_to_05_snapshots.sql").write_text("\n\n".join(combined) + "\n")
    (sql_dir / "07_cost_and_preservation.sql").write_text(cost_sql())
    report = {"input": "fixtures" if args.fixture_only else "paginated local HTTP API", "rows_by_source": {name: len(rows) for name, rows in records.items()}, "engine": "SQLite (shared SELECT contracts)", "scenarios": verify_local(records), "incremental_upsert": verify_incremental(records)}
    (ROOT / "results" / "local.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
