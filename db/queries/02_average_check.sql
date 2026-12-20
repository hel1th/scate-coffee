WITH params AS (
    SELECT
        '2026-12-07 00:00:00+03'::timestamptz AS start_date,
        '2026-12-14 00:00:00+03'::timestamptz AS end_date
),
order_totals AS (
    SELECT
        o.id AS order_id,
        o.store_id,
        SUM(oi.quantity * oi.unit_price) AS subtotal,
        COALESCE((
            SELECT SUM(
                CASE
                    WHEN bm.kind = 'spend' THEN -bm.points_delta
                    WHEN bm.kind = 'reversal'
                         AND EXISTS (
                             SELECT 1
                             FROM bonus_movements orig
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
    JOIN order_items oi ON o.id = oi.order_id
    CROSS JOIN params p
    WHERE o.status = 'completed'
      AND o.ordered_at >= p.start_date
      AND o.ordered_at < p.end_date
    GROUP BY o.id, o.store_id
),
store_metrics AS (
    SELECT
        s.id AS store_id,
        s.address AS store_name,
        SUM(ot.subtotal - ot.discount) AS total_revenue,
        COUNT(DISTINCT ot.order_id) AS orders_count,
        ROUND(SUM(ot.subtotal - ot.discount) / COUNT(DISTINCT ot.order_id), 2) AS avg_check
    FROM order_totals ot
    JOIN stores s ON ot.store_id = s.id
    GROUP BY s.id, s.address
)
SELECT
    store_name,
    total_revenue,
    orders_count,
    avg_check,
    ROUND((total_revenue / NULLIF(SUM(total_revenue) OVER (), 0)) * 100, 2) AS revenue_share_percent
FROM store_metrics
ORDER BY total_revenue DESC, store_id;