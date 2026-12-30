CREATE SCHEMA IF NOT EXISTS `commerce_dw_lab` OPTIONS(location='US', default_table_expiration_days=7);

CREATE OR REPLACE TABLE `commerce_dw_lab.raw_products` AS
SELECT * FROM UNNEST([
  STRUCT(1 AS batch_id, 'P1' AS product_id, 1 AS version, 'T-shirt' AS name, 'apparel' AS category),
  STRUCT(1 AS batch_id, 'P2' AS product_id, 1 AS version, 'Cap' AS name, 'accessory' AS category),
  STRUCT(2 AS batch_id, 'P1' AS product_id, 1 AS version, 'T-shirt' AS name, 'apparel' AS category),
  STRUCT(4 AS batch_id, 'P2' AS product_id, 2 AS version, 'Cap' AS name, 'apparel' AS category),
  STRUCT(5 AS batch_id, 'P2' AS product_id, 1 AS version, 'Cap' AS name, 'accessory' AS category)
]);

CREATE OR REPLACE TABLE `commerce_dw_lab.raw_orders` AS
SELECT * FROM UNNEST([
  STRUCT(1 AS batch_id, 'O100' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-01' AS order_date, 'P1' AS product_id, 2 AS qty, 1000 AS unit_price_cents, 'PAID' AS status),
  STRUCT(1 AS batch_id, 'O100' AS order_id, '2' AS line_id, 1 AS version, DATE '2026-12-01' AS order_date, 'P2' AS product_id, 1 AS qty, 1500 AS unit_price_cents, 'PAID' AS status),
  STRUCT(1 AS batch_id, 'O101' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-02' AS order_date, 'P1' AS product_id, 1 AS qty, 1000 AS unit_price_cents, 'PAID' AS status),
  STRUCT(1 AS batch_id, 'O102' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-02' AS order_date, 'P2' AS product_id, 1 AS qty, 2000 AS unit_price_cents, 'CANCELLED' AS status),
  STRUCT(2 AS batch_id, 'O100' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-01' AS order_date, 'P1' AS product_id, 2 AS qty, 1000 AS unit_price_cents, 'PAID' AS status),
  STRUCT(2 AS batch_id, 'O100' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-01' AS order_date, 'P1' AS product_id, 2 AS qty, 1000 AS unit_price_cents, 'PAID' AS status),
  STRUCT(3 AS batch_id, 'O103' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-01' AS order_date, 'P2' AS product_id, 1 AS qty, 1500 AS unit_price_cents, 'PAID' AS status),
  STRUCT(4 AS batch_id, 'O100' AS order_id, '1' AS line_id, 2 AS version, DATE '2026-12-01' AS order_date, 'P1' AS product_id, 2 AS qty, 1100 AS unit_price_cents, 'PAID' AS status),
  STRUCT(4 AS batch_id, 'O101' AS order_id, '1' AS line_id, 2 AS version, DATE '2026-12-02' AS order_date, 'P1' AS product_id, 1 AS qty, 1000 AS unit_price_cents, 'CANCELLED' AS status),
  STRUCT(5 AS batch_id, 'O101' AS order_id, '1' AS line_id, 1 AS version, DATE '2026-12-02' AS order_date, 'P1' AS product_id, 1 AS qty, 1000 AS unit_price_cents, 'PAID' AS status),
  STRUCT(6 AS batch_id, 'O100' AS order_id, '1' AS line_id, 2 AS version, DATE '2026-12-01' AS order_date, 'P1' AS product_id, 2 AS qty, 9999 AS unit_price_cents, 'PAID' AS status)
]);

CREATE OR REPLACE TABLE `commerce_dw_lab.raw_shipments` AS
SELECT * FROM UNNEST([
  STRUCT(1 AS batch_id, 'O100' AS order_id, 1 AS version, 'SHIPPED' AS shipping_status),
  STRUCT(1 AS batch_id, 'O101' AS order_id, 1 AS version, 'PENDING' AS shipping_status),
  STRUCT(3 AS batch_id, 'O103' AS order_id, 1 AS version, 'PENDING' AS shipping_status),
  STRUCT(4 AS batch_id, 'O100' AS order_id, 2 AS version, 'DELIVERED' AS shipping_status),
  STRUCT(5 AS batch_id, 'O100' AS order_id, 1 AS version, 'SHIPPED' AS shipping_status)
]);
