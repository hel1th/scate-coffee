-- Оплаченный средний чек, как в API.
SELECT * FROM report_average_check('2026-12-07', '2026-12-14');

-- Для сравнения — стоимость позиций до списания бонусов.
WITH params AS (
    SELECT 
        '2026-12-07 00:00:00+03'::timestamptz AS start_date,
        '2026-12-14 00:00:00+03'::timestamptz AS end_date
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
      AND o.ordered_at >= p.start_date
      AND o.ordered_at < p.end_date
    GROUP BY s.id, s.address
)
-- сравнение с другими точками
SELECT 
    store_name,
    total_revenue,
    orders_count,
    avg_check,
    -- процент от общей выручки приносит точка
    ROUND((total_revenue / NULLIF(SUM(total_revenue) OVER (), 0)) * 100, 2) AS revenue_share_percent
FROM store_metrics
ORDER BY total_revenue DESC;
