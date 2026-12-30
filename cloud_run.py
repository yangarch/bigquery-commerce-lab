"""Optional authenticated BigQuery execution. Requires Application Default Credentials."""
import argparse
import json
import os
from pathlib import Path

from fixtures import EXPECTED, SCENARIOS
from lab import DATASET, fetch_api, setup_sql, snapshot_sql, merge_sql, table

MAX_BYTES = 100 * 1024 * 1024


def run_statement(sql):
    from google.cloud import bigquery

    project = os.environ["GOOGLE_CLOUD_PROJECT"]
    client = bigquery.Client(project=project, location="US")
    config = bigquery.QueryJobConfig(maximum_bytes_billed=MAX_BYTES, use_query_cache=False)
    job = client.query(sql, job_config=config)
    rows = [dict(row.items()) for row in job.result()]
    return {"job_id": job.job_id, "bytes_processed": job.total_bytes_processed, "rows": rows}


def apply_batch(batch, mode):
    if mode == "merge" and batch > 1:
        return run_statement(merge_sql(batch))
    return run_statement(snapshot_sql(batch))


def verify_daily(batch):
    report = run_statement(f"SELECT * FROM {table('daily_sales', True)} ORDER BY order_date")
    rows = [(str(row["order_date"]), row["paid_orders"], row["paid_lines"], row["paid_cents"], row["delivered_paid_lines"]) for row in report["rows"]]
    assert rows == EXPECTED[batch], (rows, EXPECTED[batch])
    return report


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--batch", required=True, type=int, choices=SCENARIOS)
    parser.add_argument("--mode", choices=("snapshot", "merge"), default="snapshot")
    parser.add_argument("--expected-batch", type=int, choices=EXPECTED, help="Expected current state when replaying an older MERGE batch")
    parser.add_argument("--setup", action="store_true", help=f"Create/reload only the dedicated {DATASET} dataset")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    report = {}
    if args.setup:
        report["load"] = run_statement(setup_sql(fetch_api()))
    report["apply"] = apply_batch(args.batch, args.mode)
    report["verify"] = verify_daily(args.expected_batch or args.batch)
    result = json.dumps(report, default=str, indent=2)
    if args.output:
        args.output.write_text(result + "\n")
    print(result)


if __name__ == "__main__":
    main()
