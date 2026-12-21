CREATE OR REPLACE VIEW v_order_totals AS
WITH order_items_sum AS (
    SELECT
        order_id,
        SUM(quantity * unit_price) AS subtotal
    FROM order_items
    GROUP BY order_id
),
order_discount AS (
    SELECT
        o.id AS order_id,
        COALESCE(SUM(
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
        ), 0) AS discount
    FROM orders o
    LEFT JOIN bonus_movements bm ON bm.order_id = o.id
    GROUP BY o.id
)
SELECT
    o.id AS order_id,
    o.store_id,
    o.loyalty_card_id,
    o.status,
    o.ordered_at,
    COALESCE(ois.subtotal, 0)::numeric(10,2) AS subtotal,
    COALESCE(od.discount, 0)::numeric(10,2) AS discount,
    (COALESCE(ois.subtotal, 0) - COALESCE(od.discount, 0))::numeric(10,2) AS total
FROM orders o
LEFT JOIN order_items_sum ois ON ois.order_id = o.id
LEFT JOIN order_discount od ON od.order_id = o.id;