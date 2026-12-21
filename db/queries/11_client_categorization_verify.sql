WITH params(scenario, as_of_date, lost_days, vip_min_spent, vip_min_orders) AS (
    VALUES
        ('dec', '2026-12-15'::date, 90, 2000.00, 5),
        ('oct', '2026-10-01'::date, 90, 2000.00, 5)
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
    GROUP BY o.id, o.loyalty_card_id, o.ordered_at
),
card_stats AS (
    SELECT
        p.scenario,
        lc.id AS card_id,
        lc.card_number,
        COUNT(DISTINCT ot.order_id) AS orders_count,
        COALESCE(SUM(ot.subtotal - ot.discount), 0) AS total_spent,
        MAX(ot.ordered_at) AS last_order_at
    FROM params p
    CROSS JOIN loyalty_cards lc
    LEFT JOIN order_totals ot
        ON ot.loyalty_card_id = lc.id
       AND (ot.ordered_at AT TIME ZONE 'Europe/Moscow')::date <= p.as_of_date
    GROUP BY p.scenario, lc.id, lc.card_number
),
classified AS (
    SELECT
        cs.scenario,
        cs.card_number,
        cs.orders_count,
        cs.total_spent,
        cs.last_order_at,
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
    JOIN params p ON p.scenario = cs.scenario
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM classified WHERE scenario = 'dec') = 5
         AND (SELECT COUNT(*) FROM classified WHERE scenario = 'oct') = 5

         -- dec: карта 1 — VIP, 6 заказов, 3280 (3300 - 20)
         AND (SELECT category FROM classified WHERE scenario = 'dec' AND card_number = '1111-2222') = 'VIP'
         AND (SELECT orders_count FROM classified WHERE scenario = 'dec' AND card_number = '1111-2222') = 6
         AND (SELECT total_spent FROM classified WHERE scenario = 'dec' AND card_number = '1111-2222') = 3280.00

         -- dec: карта 2 — regular, 3 заказа, 1460
         AND (SELECT category FROM classified WHERE scenario = 'dec' AND card_number = '3333-4444') = 'regular'
         AND (SELECT orders_count FROM classified WHERE scenario = 'dec' AND card_number = '3333-4444') = 3
         AND (SELECT total_spent FROM classified WHERE scenario = 'dec' AND card_number = '3333-4444') = 1460.00

         -- dec: карта 3 — lost, карта 4 — regular, карта 5 — lost
         AND (SELECT category FROM classified WHERE scenario = 'dec' AND card_number = '5555-6666') = 'lost'
         AND (SELECT category FROM classified WHERE scenario = 'dec' AND card_number = '7777-8888') = 'regular'
         AND (SELECT category FROM classified WHERE scenario = 'dec' AND card_number = '9999-0000') = 'lost'

         -- oct: карта 1 больше не VIP, будущие заказы отсечены
         AND (SELECT category FROM classified WHERE scenario = 'oct' AND card_number = '1111-2222') = 'regular'
         AND (SELECT orders_count FROM classified WHERE scenario = 'oct' AND card_number = '1111-2222') = 3
         AND (SELECT total_spent FROM classified WHERE scenario = 'oct' AND card_number = '1111-2222') = 1140.00

         -- oct: карта 4 остаётся regular
         AND (SELECT category FROM classified WHERE scenario = 'oct' AND card_number = '7777-8888') = 'regular'
         AND (SELECT orders_count FROM classified WHERE scenario = 'oct' AND card_number = '7777-8888') = 2

         -- oct: карта 2 — regular, 2 заказа, 860.00
         AND (SELECT category FROM classified WHERE scenario = 'oct' AND card_number = '3333-4444') = 'regular'
         AND (SELECT orders_count FROM classified WHERE scenario = 'oct' AND card_number = '3333-4444') = 2
         AND (SELECT total_spent FROM classified WHERE scenario = 'oct' AND card_number = '3333-4444') = 860.00

         -- oct: карта 3 — lost, 1 заказ, 250.00
         AND (SELECT category FROM classified WHERE scenario = 'oct' AND card_number = '5555-6666') = 'lost'
         AND (SELECT orders_count FROM classified WHERE scenario = 'oct' AND card_number = '5555-6666') = 1
         AND (SELECT total_spent FROM classified WHERE scenario = 'oct' AND card_number = '5555-6666') = 250.00

         -- oct: карта 5 — lost, 1 заказ, 350.00
         AND (SELECT category FROM classified WHERE scenario = 'oct' AND card_number = '9999-0000') = 'lost'
         AND (SELECT orders_count FROM classified WHERE scenario = 'oct' AND card_number = '9999-0000') = 1
         AND (SELECT total_spent FROM classified WHERE scenario = 'oct' AND card_number = '9999-0000') = 350.00

        THEN 'OK client categorization'
        ELSE 'FAIL client categorization'
    END AS check_clients;