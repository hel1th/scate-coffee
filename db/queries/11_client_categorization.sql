WITH params AS (
    SELECT
        '2026-12-15'::date AS as_of_date,
        90 AS lost_days,
        2000.00 AS vip_min_spent,
        5 AS vip_min_orders
),
card_stats AS (
    SELECT
        lc.id AS card_id,
        lc.card_number,
        lc.holder_name,
        COUNT(DISTINCT o.id) AS orders_count,
        COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS total_spent,
        MAX(o.ordered_at) AS last_order_at
    FROM loyalty_cards lc
    CROSS JOIN params p
    LEFT JOIN orders o
        ON o.loyalty_card_id = lc.id
       AND o.status = 'completed'
       AND (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date <= p.as_of_date
    LEFT JOIN order_items oi ON oi.order_id = o.id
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