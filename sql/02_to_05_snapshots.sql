ASSERT (SELECT (SELECT COUNT(*) FROM (SELECT product_id, version FROM (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 2) GROUP BY product_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id, version FROM (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 2) GROUP BY order_id, line_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, version FROM (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 2) GROUP BY order_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 2 GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)) AS conflicts) = 0 AS 'Conflicting source versions or date changes';

CREATE OR REPLACE TABLE `commerce_dw_lab.current_products` AS
WITH versions AS (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 2), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT product_id, version, name, category FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_orders` PARTITION BY order_date CLUSTER BY product_id, order_id AS
WITH versions AS (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 2), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id, line_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_shipments` AS
WITH versions AS (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 2), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, version, shipping_status FROM ranked WHERE rn = 1;

ASSERT (SELECT
  (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` o LEFT JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_shipments` s WHERE NOT EXISTS (SELECT 1 FROM `commerce_dw_lab.current_orders` o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.current_orders` GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations) = 0 AS 'Warehouse quality check failed';

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_sales` AS
SELECT o.order_date,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date ORDER BY o.order_date;

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_category_sales` AS
SELECT o.order_date, p.category,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date, p.category ORDER BY o.order_date, p.category;

SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;

CREATE TEMP TABLE ev2 AS SELECT 2 AS batch, * FROM `commerce_dw_lab.daily_sales`;

ASSERT (SELECT (SELECT COUNT(*) FROM (SELECT product_id, version FROM (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 3) GROUP BY product_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id, version FROM (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 3) GROUP BY order_id, line_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, version FROM (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 3) GROUP BY order_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 3 GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)) AS conflicts) = 0 AS 'Conflicting source versions or date changes';

CREATE OR REPLACE TABLE `commerce_dw_lab.current_products` AS
WITH versions AS (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 3), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT product_id, version, name, category FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_orders` PARTITION BY order_date CLUSTER BY product_id, order_id AS
WITH versions AS (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 3), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id, line_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_shipments` AS
WITH versions AS (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 3), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, version, shipping_status FROM ranked WHERE rn = 1;

ASSERT (SELECT
  (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` o LEFT JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_shipments` s WHERE NOT EXISTS (SELECT 1 FROM `commerce_dw_lab.current_orders` o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.current_orders` GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations) = 0 AS 'Warehouse quality check failed';

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_sales` AS
SELECT o.order_date,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date ORDER BY o.order_date;

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_category_sales` AS
SELECT o.order_date, p.category,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date, p.category ORDER BY o.order_date, p.category;

SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;

CREATE TEMP TABLE ev3 AS SELECT 3 AS batch, * FROM `commerce_dw_lab.daily_sales`;

ASSERT (SELECT (SELECT COUNT(*) FROM (SELECT product_id, version FROM (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 4) GROUP BY product_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id, version FROM (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4) GROUP BY order_id, line_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, version FROM (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 4) GROUP BY order_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4 GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)) AS conflicts) = 0 AS 'Conflicting source versions or date changes';

CREATE OR REPLACE TABLE `commerce_dw_lab.current_products` AS
WITH versions AS (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT product_id, version, name, category FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_orders` PARTITION BY order_date CLUSTER BY product_id, order_id AS
WITH versions AS (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id, line_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_shipments` AS
WITH versions AS (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 4), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, version, shipping_status FROM ranked WHERE rn = 1;

ASSERT (SELECT
  (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` o LEFT JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_shipments` s WHERE NOT EXISTS (SELECT 1 FROM `commerce_dw_lab.current_orders` o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.current_orders` GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations) = 0 AS 'Warehouse quality check failed';

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_sales` AS
SELECT o.order_date,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date ORDER BY o.order_date;

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_category_sales` AS
SELECT o.order_date, p.category,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date, p.category ORDER BY o.order_date, p.category;

SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;

CREATE TEMP TABLE ev4 AS SELECT 4 AS batch, * FROM `commerce_dw_lab.daily_sales`;

ASSERT (SELECT (SELECT COUNT(*) FROM (SELECT product_id, version FROM (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 5) GROUP BY product_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id, version FROM (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 5) GROUP BY order_id, line_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, version FROM (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 5) GROUP BY order_id, version HAVING COUNT(*) > 1)) + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 5 GROUP BY order_id, line_id HAVING COUNT(DISTINCT order_date) > 1)) AS conflicts) = 0 AS 'Conflicting source versions or date changes';

CREATE OR REPLACE TABLE `commerce_dw_lab.current_products` AS
WITH versions AS (SELECT DISTINCT product_id, version, name, category FROM `commerce_dw_lab.raw_products` WHERE batch_id <= 5), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY product_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT product_id, version, name, category FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_orders` PARTITION BY order_date CLUSTER BY product_id, order_id AS
WITH versions AS (SELECT DISTINCT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM `commerce_dw_lab.raw_orders` WHERE batch_id <= 5), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id, line_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, line_id, version, order_date, product_id, qty, unit_price_cents, status FROM ranked WHERE rn = 1;

CREATE OR REPLACE TABLE `commerce_dw_lab.current_shipments` AS
WITH versions AS (SELECT DISTINCT order_id, version, shipping_status FROM `commerce_dw_lab.raw_shipments` WHERE batch_id <= 5), ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY version DESC) AS rn
  FROM versions
)
SELECT order_id, version, shipping_status FROM ranked WHERE rn = 1;

ASSERT (SELECT
  (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` o LEFT JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id WHERE p.product_id IS NULL)
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_shipments` s WHERE NOT EXISTS (SELECT 1 FROM `commerce_dw_lab.current_orders` o WHERE o.order_id = s.order_id))
  + (SELECT COUNT(*) FROM `commerce_dw_lab.current_orders` WHERE qty <= 0 OR unit_price_cents < 0 OR status NOT IN ('PAID', 'CANCELLED'))
  + (SELECT COUNT(*) FROM (SELECT order_id, line_id FROM `commerce_dw_lab.current_orders` GROUP BY order_id, line_id HAVING COUNT(*) > 1)) AS violations) = 0 AS 'Warehouse quality check failed';

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_sales` AS
SELECT o.order_date,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date ORDER BY o.order_date;

CREATE OR REPLACE VIEW `commerce_dw_lab.daily_category_sales` AS
SELECT o.order_date, p.category,
  COUNT(DISTINCT CASE WHEN o.status = 'PAID' THEN o.order_id END) AS paid_orders,
  SUM(CASE WHEN o.status = 'PAID' THEN 1 ELSE 0 END) AS paid_lines,
  SUM(CASE WHEN o.status = 'PAID' THEN o.qty * o.unit_price_cents ELSE 0 END) AS paid_cents,
  SUM(CASE WHEN o.status = 'PAID' AND s.shipping_status = 'DELIVERED' THEN 1 ELSE 0 END) AS delivered_paid_lines
FROM `commerce_dw_lab.current_orders` o
JOIN `commerce_dw_lab.current_products` p ON o.product_id = p.product_id
LEFT JOIN `commerce_dw_lab.current_shipments` s ON o.order_id = s.order_id
GROUP BY o.order_date, p.category ORDER BY o.order_date, p.category;

SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;

CREATE TEMP TABLE ev5 AS SELECT 5 AS batch, * FROM `commerce_dw_lab.daily_sales`;

SELECT * FROM ev2 UNION ALL SELECT * FROM ev3 UNION ALL SELECT * FROM ev4 UNION ALL SELECT * FROM ev5 ORDER BY batch, order_date;
