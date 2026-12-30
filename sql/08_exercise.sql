-- Latest date-partitioned order lines: see corrected price and cancelled status.
SELECT order_date, order_id, line_id, version, product_id, qty, unit_price_cents, status
FROM `commerce_dw_lab.current_orders`
ORDER BY order_date, order_id, line_id;

-- Current mart: paid cents = 5200, cancelled date = 0.
SELECT * FROM `commerce_dw_lab.daily_sales` ORDER BY order_date;
