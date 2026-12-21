CREATE OR REPLACE VIEW v_menu_sales_daily AS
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
)
SELECT
    (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS order_date,
    o.store_id,
    m.id AS menu_item_id,
    m.name AS menu_item_name,
    SUM(oi.quantity) AS units_sold,
    SUM(
        oi.quantity * oi.unit_price
        * COALESCE((ot.subtotal - ot.discount) / NULLIF(ot.subtotal, 0), 1)
    ) AS revenue
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
JOIN menu m ON m.id = oi.menu_item_id
JOIN order_totals ot ON ot.order_id = o.id
WHERE o.status = 'completed'
GROUP BY
    (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date,
    o.store_id,
    m.id,
    m.name;