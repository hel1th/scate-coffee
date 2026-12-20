WITH params AS (
    SELECT
        '2026-12-15'::date AS as_of_date,
        90 AS lost_days,
        2000.00 AS vip_min_spent,
        5 AS vip_min_orders
),
order_totals AS (
    SELECT
        o.id AS order_id,
        o.loyalty_card_id,
        o.ordered_at,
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
    JOIN order_items oi ON oi.order_id = o.id
    WHERE o.status = 'completed'
    GROUP BY o.id, o.loyalty_card_id, o.ordered_at
),
card_stats AS (
    SELECT
        lc.id AS card_id,
        lc.card_number,
        lc.holder_name,
        COUNT(DISTINCT ot.order_id) AS orders_count,
        COALESCE(SUM(ot.subtotal - ot.discount), 0) AS total_spent,
        MAX(ot.ordered_at) AS last_order_at
    FROM loyalty_cards lc
    CROSS JOIN params p
    LEFT JOIN order_totals ot
        ON ot.loyalty_card_id = lc.id
       AND (ot.ordered_at AT TIME ZONE 'Europe/Moscow')::date <= p.as_of_date
    GROUP BY lc.id, lc.card_number, lc.holder_name
),
classified AS (
    SELECT
        cs.*,
        CASE
            WHEN cs.orders_count >= p.vip_min_orders
             AND cs.total_spent >= p.vip_min_spent
                THEN 'VIP'
            WHEN cs.last_order_at IS NULL
              OR (cs.last_order_at AT TIME ZONE 'Europe/Moscow')::date
                 < p.as_of_date - p.lost_days
                THEN 'lost'
            ELSE 'regular'
        END AS category
    FROM card_stats cs
    CROSS JOIN params p
)
SELECT
    card_number,
    holder_name,
    orders_count,
    total_spent,
    last_order_at,
    category
FROM classified
ORDER BY
    CASE category
        WHEN 'VIP' THEN 1
        WHEN 'regular' THEN 2
        WHEN 'lost' THEN 3
    END,
    total_spent DESC,
    card_id;