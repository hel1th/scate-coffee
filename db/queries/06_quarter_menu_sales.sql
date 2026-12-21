WITH params AS (
    SELECT
        '2026-10-01'::date AS start_date,
        '2027-01-01'::date AS end_date
),
quarter_sales AS (
    SELECT
        menu_item_id,
        menu_item_name,
        SUM(units_sold) AS units_sold,
        ROUND(SUM(revenue), 2) AS revenue
    FROM v_menu_sales_daily
    CROSS JOIN params p
    WHERE order_date >= p.start_date
      AND order_date <  p.end_date
    GROUP BY menu_item_id, menu_item_name
)
SELECT
    menu_item_name,
    units_sold,
    revenue,
    ROW_NUMBER() OVER (ORDER BY revenue DESC, menu_item_id) AS revenue_rank,
    ROW_NUMBER() OVER (ORDER BY units_sold DESC, menu_item_id) AS units_rank
FROM quarter_sales
ORDER BY revenue DESC, menu_item_id;