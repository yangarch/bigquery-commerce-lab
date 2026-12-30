# BigQuery Commerce DW Lab

가상의 주문·상품·배송 API에서 받은 데이터를 통합해 일별 결제 주문 수·결제금액·배송 완료 상품 행과 카테고리별 마트를 조회하는 실습입니다. 중복 입력, 지연 도착, 가격 정정, 취소, 과거 버전 재입력, 같은 버전의 다른 값이 들어올 때 집계의 일관성을 확인합니다.

## 데이터 흐름

`가상 HTTP API (Python, 2행 페이지)` → `raw_orders / raw_products / raw_shipments` → `current_orders / current_products / current_shipments` → `daily_sales / daily_category_sales`

- 주문 행의 키는 `(order_id, line_id)`, 상품은 `product_id`, 배송은 `order_id`입니다. 주문일은 변경이 불가능한 파티션 키로 정의했습니다. 한 주문에 상품 행이 여러 개 있어도 주문 수는 `COUNT(DISTINCT order_id)`로 집계합니다.
- 입력의 `batch_id`는 수집 순서, `version`은 원천 변경 순서입니다. 전체 이력을 보존한 뒤 중복을 제거하고 가장 높은 버전을 선택합니다. 동일 키·버전 안에서 값이 달라지면 집계를 갱신하기 전에 실패시킵니다.
- `current_orders`는 DATE 파티셔닝과 상품·주문 ID 클러스터링을 사용합니다. 주문 시점의 날짜로 지표를 귀속하고 취소된 주문 행은 금액에서 제외합니다. 배송은 주문별 한 상태를 가정하며 배송 완료 지표는 결제된 상품 행 수입니다. 상품 카테고리는 최신 상품 분류를 과거 주문에도 적용하는 Type 1 모델입니다. 카테고리별 주문 수는 여러 카테고리를 구매한 경우 중복 합산될 수 있습니다.
- 가격은 정수 센트로 저장합니다. 세금, 할인, 환불, 분할 배송 등 정책은 별도 모델링 대상입니다.

## 결과 (2026-12-30)

실제 Google BigQuery Sandbox(US)에 별도 데이터셋을 생성해 3개 원천 테이블 총 21행, 최신 주문 행 5개, 일별·카테고리별 마트 뷰를 구성했습니다. 아래는 로컬 사전 기대값과 BigQuery의 후속 배치 결과를 대조한 것입니다.

| 배치 | 12/1 결제 주문 | 12/1 결제 센트 | 12/2 결제 센트 | 12/1 배송 완료 결제 상품 행 |
|---|---:|---:|---:|---:|
| 초기 | 1 | 3500 | 1000 | 0 |
| 중복 | 1 | 3500 | 1000 | 0 |
| 지연 주문 | 2 | 5000 | 1000 | 0 |
| 정정·취소 | 2 | 5200 | 0 | 2 |
| 과거 버전 재입력 | 2 | 5200 | 0 | 2 |
| 동버전 충돌 | 이전 상태 유지 | 5200 | 0 | 2 |

- BigQuery에서 후속 4개 배치의 일별 8행·40개 지표/날짜 값을 기대값과 대조했습니다. 동버전 오류는 ASSERT에서 실패했으며 후속 5,200센트 보존 ASSERT도 성공했습니다.
- 30일 × 1,000행의 별도 합성 테이블에서 동일한 집계 컬럼의 전체 날짜 조회는 `4.18MB`, 특정 일자 조회는 `142.58KB` 처리로 표시됐습니다. 처리 바이트 약 30배 차이(약 96.7% 감소)입니다. 계산 비용이나 실행 시간 개선율은 측정하지 않았습니다.
- 코드 작성과 통합 검증에는 Codex를 활용했습니다. 직접 조회 결과 `current_orders` 및 `daily_sales` 두 SELECT 실행이 성공했습니다. 최종 2행은 12/1 결제 주문 2건·결제 상품 3행·5,200센트·배송 완료 결제 상품 2행, 12/2 지표 0입니다.
- Python HTTP 수집과 SQLite 대조 및 증분 UPSERT 검증도 완료했습니다. [로컬 결과](results/local.json) · [BigQuery 실행 기록](results/bigquery_20261230.json)

## 재현

```bash
git clone https://github.com/yangarch/bigquery-commerce-lab.git
cd bigquery-commerce-lab
python3 lab.py
```

표준 라이브러리만 사용합니다. 로컬 HTTP 포트 사용 불가 환경에서는 `python3 lab.py --fixture-only`로 SQL 생성과 SQLite 검증을 실행할 수 있습니다. 모든 생성 SQL은 `sql/`에 있습니다.

### BigQuery 콘솔 (Sandbox)

1. [BigQuery Studio](https://console.cloud.google.com/bigquery)에서 실습용 프로젝트를 선택합니다. `sql/00_setup.sql`을 실행해 `commerce_dw_lab` 데이터셋과 원천을 생성합니다. 데이터셋 기본 테이블 만료는 7일로 설정합니다.
2. `01_snapshot_initial.sql`을 실행합니다. 이후 `02_to_05_snapshots.sql`을 실행해 후속 배치 8행을 확인합니다. 개별 배치 SQL을 실행해도 됩니다.
3. `06_snapshot_conflict.sql`을 실행합니다. `Conflicting source versions or date changes` 오류가 기대 결과입니다.
4. `07_cost_and_preservation.sql`을 실행합니다. 앞선 상태 보존 확인과 3만 행의 파티션 스캔 비교입니다. 작업 정보에 표시된 처리 바이트를 비교하세요.
5. `08_exercise.sql`의 두 SELECT를 실행해 최신 주문 행과 결제 마트를 확인합니다. 앞의 단계를 완료한 데이터셋의 테이블을 조회합니다.

### 증분 적재와 Airflow

Sandbox에서는 DML(MERGE 등)이 제공되지 않아 실제 클라우드 실행은 전체 스냅샷 CTAS 방식으로 검증했습니다. `02_merge_*` ~ `06_merge_*`에는 결제 활성화된 프로젝트에서 사용할 증분 갱신 SQL을 준비했습니다. 초기 스냅샷을 만든 뒤 배치 순서대로 `MERGE`를 적용합니다. 대상 파티션 제한, 키별 최신 값, 버전 비교 조건, 트랜잭션 및 품질 검증을 포함합니다.

로컬에서는 SQLite `ON CONFLICT`의 버전 조건으로 1→2→2→3→4→5→2→6 순서 흐름을 직접 실행했습니다. 동일 배치 재실행과 오래된 배치 2의 재실행도 최신 집계를 유지했고 6은 거절됐습니다.

`cloud_run.py`는 Google SDK, ADC와 `GOOGLE_CLOUD_PROJECT`가 있는 환경에서 실행합니다. 쿼리당 최대 처리량 설정 100MiB를 사용합니다. `commerce_dag.py`는 Airflow 3에서 수동 실행할 추출→raw 적재→현재 테이블 갱신→마트 검증 DAG입니다. 인증 환경에서 폴더 전체를 DAG 경로에 배치하고 SDK를 설치한 뒤 `batch`, `mode`를 지정합니다. 과거 배치 2를 최신 5 상태에서 MERGE로 재실행할 때는 `expected_batch=5`를 설정합니다.

```bash
python3 -m pip install -r requirements-cloud.txt
# GOOGLE_CLOUD_PROJECT 및 ADC를 설정하고 나서 실행
python3 cloud_run.py --batch 1 --setup
python3 cloud_run.py --batch 2 --mode merge
```

BigQuery MERGE와 SDK/Airflow 실제 실행은 대기 중입니다. Sandbox DDL은 여러 테이블에 대한 단일 원자적 게시를 보장하지 않으므로 이 실습의 CTAS는 독립 실습 데이터셋에서만 사용합니다. 실제 운영 설계에서는 검증된 스테이징, 트랜잭션 또는 버전별 게시, 작업 원장, 동시 실행 제어와 재시도를 연결합니다.

[BigQuery Sandbox 제한](https://docs.cloud.google.com/bigquery/docs/sandbox) · [파티션 테이블 DML](https://docs.cloud.google.com/bigquery/docs/using-dml-with-partitioned-tables) · [처리량 및 비용 제어](https://docs.cloud.google.com/bigquery/docs/best-practices-costs)

공개본의 데이터셋 이름은 `commerce_dw_lab`입니다. 실행 기록에는 결과와 검증 범위를 담았습니다.
