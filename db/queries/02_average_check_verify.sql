WITH order_totals AS (
    SELECT
        o.id AS order_id,
        o.store_id,
        o.ordered_at,
        SUM(oi.quantity * oi.unit_price) AS subtotal,
        COALESCE((
            SELECT SUM(
                CASE
                    WHEN bm.kind = 'spend' THEN -bm.points_delta
                    WHEN bm.kind = 'reversal'
                         AND EXISTS (
                             SELECT 1 FROM bonus_movements orig
                             WHERE orig.id = bm.reverses_movement_id
                               AND orig.kind = 'spend'
                         )
                        THEN -bm.points_delta
                    ELSE 0
                END
            )
            FROM bonus_movements bm
            WHERE bm.order_id = o.id
        ), 0) AS discount
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.id
    WHERE o.status = 'completed'
    GROUP BY o.id, o.store_id, o.ordered_at
),
wide_metrics AS (
    SELECT
        store_id,
        SUM(subtotal - discount) AS total_revenue,
        COUNT(*) AS orders_count,
        ROUND(SUM(subtotal - discount) / COUNT(*), 2) AS avg_check
    FROM order_totals
    WHERE ordered_at >= '2000-01-01 00:00:00+03'::timestamptz
      AND ordered_at <  '2100-01-01 00:00:00+03'::timestamptz
    GROUP BY store_id
),
week_metrics AS (
    SELECT
        store_id,
        SUM(subtotal - discount) AS total_revenue,
        COUNT(*) AS orders_count,
        ROUND(SUM(subtotal - discount) / COUNT(*), 2) AS avg_check
    FROM order_totals
    WHERE ordered_at >= '2026-12-07 00:00:00+03'::timestamptz
      AND ordered_at <  '2026-12-14 00:00:00+03'::timestamptz
    GROUP BY store_id
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM wide_metrics) = 3
         AND (SELECT total_revenue FROM wide_metrics WHERE store_id = 1) = 2710.00
         AND (SELECT orders_count  FROM wide_metrics WHERE store_id = 1) = 5
         AND (SELECT avg_check     FROM wide_metrics WHERE store_id = 1) = 542.00
         AND (SELECT total_revenue FROM wide_metrics WHERE store_id = 2) = 2010.00
         AND (SELECT orders_count  FROM wide_metrics WHERE store_id = 2) = 3
         AND (SELECT avg_check     FROM wide_metrics WHERE store_id = 2) = 670.00
         AND (SELECT total_revenue FROM wide_metrics WHERE store_id = 3) = 5980.00
         AND (SELECT orders_count  FROM wide_metrics WHERE store_id = 3) = 13
         AND (SELECT avg_check     FROM wide_metrics WHERE store_id = 3) = 460.00
        THEN 'OK wide period'
        ELSE 'FAIL wide period'
    END AS check_1,
    CASE
        WHEN (SELECT COUNT(*) FROM week_metrics) = 3
         AND (SELECT total_revenue FROM week_metrics WHERE store_id = 1) = 1780.00
         AND (SELECT orders_count  FROM week_metrics WHERE store_id = 1) = 3
         AND (SELECT avg_check     FROM week_metrics WHERE store_id = 1) = 593.33
         AND (SELECT total_revenue FROM week_metrics WHERE store_id = 2) = 710.00
         AND (SELECT orders_count  FROM week_metrics WHERE store_id = 2) = 1
         AND (SELECT avg_check     FROM week_metrics WHERE store_id = 2) = 710.00
         AND (SELECT total_revenue FROM week_metrics WHERE store_id = 3) = 850.00
         AND (SELECT orders_count  FROM week_metrics WHERE store_id = 3) = 1
         AND (SELECT avg_check     FROM week_metrics WHERE store_id = 3) = 850.00
        THEN 'OK current week period'
        ELSE 'FAIL current week period'
    END AS check_2;