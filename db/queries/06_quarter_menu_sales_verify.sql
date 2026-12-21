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
),
ranked AS (
    SELECT
        menu_item_name,
        units_sold,
        revenue,
        ROW_NUMBER() OVER (ORDER BY revenue DESC, menu_item_id) AS revenue_rank,
        ROW_NUMBER() OVER (ORDER BY units_sold DESC, menu_item_id) AS units_rank
    FROM quarter_sales
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM ranked) = 4
         AND (SELECT COUNT(DISTINCT revenue_rank) FROM ranked) = 4
         AND (SELECT COUNT(DISTINCT units_rank) FROM ranked) = 4
         AND (SELECT units_sold FROM ranked WHERE menu_item_name = 'Капучино') = 14
         AND (SELECT revenue FROM ranked WHERE menu_item_name = 'Капучино') = 3500.00
         AND (SELECT revenue_rank FROM ranked WHERE menu_item_name = 'Капучино') = 1
         AND (SELECT units_sold FROM ranked WHERE menu_item_name = 'Раф лавандовый') = 9
         AND (SELECT revenue FROM ranked WHERE menu_item_name = 'Раф лавандовый') = 3130.00
         AND (SELECT revenue_rank FROM ranked WHERE menu_item_name = 'Раф лавандовый') = 2
         AND (SELECT units_sold FROM ranked WHERE menu_item_name = 'Круассан') = 6
         AND (SELECT revenue FROM ranked WHERE menu_item_name = 'Круассан') = 1080.00
         AND (SELECT revenue_rank FROM ranked WHERE menu_item_name = 'Круассан') = 3
         AND (SELECT units_sold FROM ranked WHERE menu_item_name = 'Матча') = 1
         AND (SELECT revenue FROM ranked WHERE menu_item_name = 'Матча') = 210.00
         AND (SELECT revenue_rank FROM ranked WHERE menu_item_name = 'Матча') = 4
        THEN 'OK quarter menu sales'
        ELSE 'FAIL quarter menu sales'
    END AS check_quarter;