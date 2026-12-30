"""Compare observed BigQuery rows with the independent fixture expectations."""
import json
from pathlib import Path
from fixtures import EXPECTED

root = Path(__file__).resolve().parent
cloud = json.loads((root / 'results/bigquery_20261230.json').read_text())
local = json.loads((root / 'results/local.json').read_text())
expected = [[batch, *row] for batch in (2, 3, 4, 5) for row in EXPECTED[batch]]
assert cloud['subsequent']['rows'] == expected
assert cloud['initial']['observed_first_row'] == list(EXPECTED[1][0])
assert cloud['user_direct']['daily_sales_rows'] == [list(row) for row in EXPECTED[5]]
assert cloud['conflict']['prior_mart_sum_5200_assert_afterwards'] == 'SUCCESS'
assert local['input'] == 'paginated local HTTP API'
assert local['rows_by_source'] == cloud['setup']['rows_by_source']
assert local['incremental_upsert'][-1]['prior_mart_preserved']
print('BigQuery 8 rows / user final 2 rows match the local expectations; conflict and replay evidence verified.')
