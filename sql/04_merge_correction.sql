ASSERT (SELECT (SELECT COUNT(*) FROM (SELECT product_id, version FROM (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 4) GROUP BY product_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id, version FROM (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4) GROUP BY order_id, line_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, version FROM (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 4) GROUP BY order_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4 GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)) AS conflicts) = 0 AS 'Conflicting source versions or date changes';

BEGIN TRANSACTION;

MERGE `commerce_dw_lab.current_products` T USING (SELECT S.* FROM (WITH versions AS (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT product_id, version, name, category FROM ranked WHERE rn = 1) S WHERE EXISTS (SELECT 1 FROM `commerce_dw_lab.raw_products` R WHERE R.batch_id = 4 AND R.product_id = S.product_id)) S ON T.product_id = S.product_id
WHEN MATCHED AND S.version > T.version THEN UPDATE SET version = S.version, name = S.name, category = S.category
WHEN NOT MATCHED THEN INSERT (product_id, version, name, category) VALUES (S.product_id, S.version, S.name, S.category);

MERGE `commerce_dw_lab.current_orders` T USING (SELECT S.* FROM (WITH versions AS (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id, line_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM ranked WHERE rn = 1) S WHERE EXISTS (SELECT 1 FROM `commerce_dw_lab.raw_orders` R WHERE R.batch_id = 4 AND R.order_id = S.order_id AND R.line_id = S.line_id)) S ON T.order_id = S.order_id AND T.line_id = S.line_id AND T.order_date IN (DATE '2026-12-01', DATE '2026-12-02') AND T.order_date = S.order_date
WHEN MATCHED AND S.version > T.version THEN UPDATE SET version = S.version, order_date = S.order_date, product_id = S.product_id, qty = S.qty, unit_price_cents = S.unit_price_cents, status = S.status
WHEN NOT MATCHED THEN INSERT (order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status) VALUES (S.order_id, S.line_id, S.version, S.order_date, S.product_id, S.qty, S.unit_price_cents, S.status);

MERGE `commerce_dw_lab.current_shipments` T USING (SELECT S.* FROM (WITH versions AS (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, version, shipping_status FROM ranked WHERE rn = 1) S WHERE EXISTS (SELECT 1 FROM `commerce_dw_lab.raw_shipments` R WHERE R.batch_id = 4 AND R.order_id = S.order_id)) S ON T.order_id = S.order_id
WHEN MATCHED AND S.version > T.version THEN UPDATE SET version = S.version, shipping_status = S.shipping_status
WHEN NOT MATCHED THEN INSERT (order_id, version, shipping_status) VALUES (S.order_id, S.version, S.shipping_status);

ASSERT (SELECT
  (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` o LEFT JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_shipments` s WHERE NOT EXISTS (SELECT 1 FROM `commerce_dw_lab.current_orders` o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.current_orders` GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations) = 0 AS 'Warehouse quality check failed';

COMMIT TRANSACTION;

SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;
