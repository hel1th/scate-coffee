-- Параметры отчёта:
-- store_id   — выбранная точка
-- start_date — начало периода включительно
-- end_date   — конец периода не включительно
WITH params AS (
    SELECT
        1::bigint AS store_id,
        '2000-01-01 00:00:00+03'::timestamptz AS start_date,
        '2100-01-01 00:00:00+03'::timestamptz AS end_date
),
valid_items AS (
    SELECT
        m.id AS menu_item_id,
        m.name AS menu_item_name,
        SUM(oi.quantity * oi.unit_price) AS total_revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.id
    JOIN menu m ON m.id = oi.menu_item_id
    CROSS JOIN params p
    WHERE o.status = 'completed'
      AND o.store_id = p.store_id
      AND o.ordered_at >= p.start_date
      AND o.ordered_at < p.end_date
    GROUP BY m.id, m.name
    HAVING SUM(oi.quantity * oi.unit_price) > 0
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