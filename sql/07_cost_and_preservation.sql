ASSERT (SELECT SUM(paid_cents) FROM `commerce_dw_lab.daily_sales`) = 5200 AS 'Previous successful mart must remain';
SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;
CREATE OR REPLACE TABLE `commerce_dw_lab.cost_demo` PARTITION BY order_date CLUSTER BY product_id AS
SELECT order_date, CONCAT('P', CAST(MOD(n,20) AS STRING)) AS product_id, n AS price_cents, REPEAT('x',128) AS payload
FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2026-12-01', DATE '2026-12-30')) AS order_date
CROSS JOIN UNNEST(GENERATE_ARRAY(1,1000)) AS n;
SELECT order_date, SUM(price_cents) AS cents, SUM(LENGTH(payload)) AS payload_chars
FROM `commerce_dw_lab.cost_demo` GROUP BY order_date ORDER BY order_date;
SELECT order_date, SUM(price_cents) AS cents, SUM(LENGTH(payload)) AS payload_chars
FROM `commerce_dw_lab.cost_demo` WHERE order_date = DATE '2026-12-02' GROUP BY order_date ORDER BY order_date;
