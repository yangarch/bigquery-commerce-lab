"""Manual lab DAG for an Airflow 3 environment with BigQuery ADC configured."""
from pathlib import Path
import sys
from datetime import datetime, timezone

from airflow.sdk import Param, dag, get_current_context, task

sys.path.insert(0, str(Path(__file__).resolve().parent))


@dag(
    dag_id="bigquery_commerce_lab",
    start_date=datetime(2026, 12, 30, tzinfo=timezone.utc),
    schedule=None,
    catchup=False,
    max_active_runs=1,
    default_args={"retries": 1},
    params={"batch": Param(1, type="integer", minimum=1, maximum=6),
            "expected_batch": Param(None, type=["null", "integer"], minimum=1, maximum=5),
            "mode": Param("snapshot", enum=["snapshot", "merge"], type="string")},
)
def commerce_pipeline():
    @task
    def extract():
        from lab import fetch_api
        return fetch_api()

    @task
    def load_raw(records):
        from lab import setup_sql
        from cloud_run import run_statement
        return run_statement(setup_sql(records))["job_id"]

    @task
    def update_current(_load_job):
        from cloud_run import apply_batch
        params = get_current_context()["params"]
        return apply_batch(params["batch"], params["mode"])["job_id"]

    @task
    def check_mart(_apply_job):
        from cloud_run import verify_daily
        params = get_current_context()["params"]
        return verify_daily(params["expected_batch"] or params["batch"])["job_id"]

    check_mart(update_current(load_raw(extract())))


commerce_pipeline()
