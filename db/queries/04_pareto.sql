WITH params AS (
    SELECT
        1::bigint AS store_id,
        '2000-01-01 00:00:00+03'::timestamptz AS start_date,
        '2100-01-01 00:00:00+03'::timestamptz AS end_date
),
order_totals AS (
    SELECT
        o.id AS order_id,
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
    CROSS JOIN params p
    WHERE o.status = 'completed'
      AND o.store_id = p.store_id
      AND o.ordered_at >= p.start_date
      AND o.ordered_at < p.end_date
    GROUP BY o.id
),
item_revenue AS (
    SELECT
        m.id AS menu_item_id,
        m.name AS menu_item_name,
        SUM(
            oi.quantity * oi.unit_price
            * COALESCE((ot.subtotal - ot.discount) / NULLIF(ot.subtotal, 0), 1)
        ) AS total_revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.id
    JOIN menu m ON m.id = oi.menu_item_id
    JOIN order_totals ot ON ot.order_id = o.id
    GROUP BY m.id, m.name
),
valid_items AS (
    SELECT *
    FROM item_revenue
    WHERE total_revenue > 0
),
calc AS (
    SELECT
        menu_item_id,
        menu_item_name,
        total_revenue,
        total_revenue / NULLIF(SUM(total_revenue) OVER (), 0) AS share,
        SUM(total_revenue) OVER (
            ORDER BY total_revenue DESC, menu_item_id ASC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) / NULLIF(SUM(total_revenue) OVER (), 0) AS cumulative_share,
        COALESCE(
            SUM(total_revenue) OVER (
                ORDER BY total_revenue DESC, menu_item_id ASC
                ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
            ) / NULLIF(SUM(total_revenue) OVER (), 0),
            0
        ) AS prev_cumulative_share
    FROM valid_items
)
SELECT
    menu_item_name,
    total_revenue,
    ROUND(share * 100, 2) AS share_percent,
    ROUND(cumulative_share * 100, 2) AS cumulative_percent
FROM calc
WHERE prev_cumulative_share < 0.80
ORDER BY total_revenue DESC, menu_item_id;