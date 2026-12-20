DROP MATERIALIZED VIEW IF EXISTS mv_daily_revenue;

CREATE MATERIALIZED VIEW mv_daily_revenue AS
WITH order_revenue AS (
    SELECT
        o.id AS order_id,
        o.store_id,
        s.address AS store_name,
        (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS order_date,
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
    JOIN stores s ON o.store_id = s.id
    JOIN order_items oi ON o.id = oi.order_id
    WHERE o.status = 'completed'
    GROUP BY
        o.id,
        o.store_id,
        s.address,
        (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date
)
SELECT
    store_id,
    store_name,
    order_date,
    SUM(subtotal - discount) AS daily_revenue,
    COUNT(*) AS orders_count
FROM order_revenue
GROUP BY store_id, store_name, order_date;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_daily_revenue
    ON mv_daily_revenue (store_id, order_date);