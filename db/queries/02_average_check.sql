WITH params AS (
    SELECT 
        NOW() - INTERVAL '7 days' AS start_date,
        NOW() AS end_date
),
store_metrics AS (
    SELECT 
        s.id AS store_id,
        s.address AS store_name,
        SUM(oi.quantity * oi.unit_price) AS total_revenue,
        COUNT(DISTINCT o.id) AS orders_count,
        -- средний чек
        ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.id), 2) AS avg_check
    FROM orders o
    JOIN stores s ON o.store_id = s.id
    JOIN order_items oi ON o.id = oi.order_id
    CROSS JOIN params p
    WHERE o.status = 'completed'
      AND o.ordered_at BETWEEN p.start_date AND p.end_date
    GROUP BY s.id, s.address
)
-- сравнение с другими точками
SELECT 
    store_name,
    total_revenue,
    orders_count,
    avg_check,
    -- процент от общей выручки приносит точка
    ROUND((total_revenue / SUM(total_revenue) OVER ()) * 100, 2) AS revenue_share_percent
FROM store_metrics
ORDER BY total_revenue DESC;