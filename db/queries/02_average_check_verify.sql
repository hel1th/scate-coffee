WITH wide_metrics AS (
    SELECT
        s.id AS store_id,
        SUM(oi.quantity * oi.unit_price) AS total_revenue,
        COUNT(DISTINCT o.id) AS orders_count,
        ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.id), 2) AS avg_check
    FROM orders o
    JOIN stores s ON o.store_id = s.id
    JOIN order_items oi ON o.id = oi.order_id
    WHERE o.status = 'completed' 
      AND s.id IN (1, 2)
      AND o.ordered_at >= '2000-01-01 00:00:00+03'::timestamptz
      AND o.ordered_at <  '2100-01-01 00:00:00+03'::timestamptz
    GROUP BY s.id
),
week_metrics AS (
    SELECT
        s.id AS store_id,
        SUM(oi.quantity * oi.unit_price) AS total_revenue,
        COUNT(DISTINCT o.id) AS orders_count,
        ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.id), 2) AS avg_check
    FROM orders o
    JOIN stores s ON o.store_id = s.id
    JOIN order_items oi ON o.id = oi.order_id
    WHERE o.status = 'completed'
      AND s.id IN (1, 2)
      AND o.ordered_at >= '2026-12-07 00:00:00+03'::timestamptz
      AND o.ordered_at <  '2026-12-14 00:00:00+03'::timestamptz
    GROUP BY s.id
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM wide_metrics) = 2
         AND (SELECT total_revenue FROM wide_metrics WHERE store_id = 1) = 2710.00
         AND (SELECT orders_count  FROM wide_metrics WHERE store_id = 1) = 5
         AND (SELECT avg_check     FROM wide_metrics WHERE store_id = 1) = 542.00
         AND (SELECT total_revenue FROM wide_metrics WHERE store_id = 2) = 2010.00
         AND (SELECT orders_count  FROM wide_metrics WHERE store_id = 2) = 3
         AND (SELECT avg_check     FROM wide_metrics WHERE store_id = 2) = 670.00
        THEN 'OK wide period'
        ELSE 'FAIL wide period'
    END AS check_1,
    CASE
        WHEN (SELECT COUNT(*) FROM week_metrics) = 2
         AND (SELECT total_revenue FROM week_metrics WHERE store_id = 1) = 1780.00
         AND (SELECT avg_check     FROM week_metrics WHERE store_id = 1) = 593.33
         AND (SELECT total_revenue FROM week_metrics WHERE store_id = 2) = 710.00
         AND (SELECT avg_check     FROM week_metrics WHERE store_id = 2) = 710.00
        THEN 'OK current week period'
        ELSE 'FAIL current week period'
    END AS check_2;