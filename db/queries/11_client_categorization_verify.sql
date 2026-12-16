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
        COUNT(DISTINCT o.id) AS orders_count,
        COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS total_spent,
        MAX(o.ordered_at) AS last_order_at
    FROM loyalty_cards lc
    LEFT JOIN orders o
        ON o.loyalty_card_id = lc.id
       AND o.status = 'completed'
    LEFT JOIN order_items oi ON oi.order_id = o.id
    GROUP BY lc.id, lc.card_number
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
    CASE
        WHEN (SELECT COUNT(*) FROM classified) = 5
         AND (SELECT category FROM classified WHERE card_number = '1111-2222') = 'VIP'
         AND (SELECT orders_count FROM classified WHERE card_number = '1111-2222') = 6
         AND (SELECT total_spent FROM classified WHERE card_number = '1111-2222') = 3300.00
         AND (SELECT category FROM classified WHERE card_number = '3333-4444') = 'regular'
         AND (SELECT orders_count FROM classified WHERE card_number = '3333-4444') = 3
         AND (SELECT total_spent FROM classified WHERE card_number = '3333-4444') = 1460.00
         AND (SELECT category FROM classified WHERE card_number = '5555-6666') = 'lost'
         AND (SELECT category FROM classified WHERE card_number = '7777-8888') = 'regular'
         AND (SELECT category FROM classified WHERE card_number = '9999-0000') = 'lost'
        THEN 'OK client categorization'
        ELSE 'FAIL client categorization'
    END AS check_clients;