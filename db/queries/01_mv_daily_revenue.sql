DROP MATERIALIZED VIEW IF EXISTS mv_daily_revenue;

CREATE MATERIALIZED VIEW IF NOT EXISTS mv_daily_revenue AS
SELECT 
    o.store_id,
    s.address AS store_name,
    (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS order_date,
    SUM(oi.quantity * oi.unit_price) AS daily_revenue,
    COUNT(DISTINCT o.id) AS orders_count
FROM orders o
JOIN stores s ON o.store_id = s.id
JOIN order_items oi ON o.id = oi.order_id
WHERE o.status = 'completed'
GROUP BY o.store_id, s.address, (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_daily_revenue ON mv_daily_revenue (store_id, order_date);