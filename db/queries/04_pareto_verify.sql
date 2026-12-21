WITH actual AS (
    SELECT * FROM report_pareto('2000-01-01', '2100-01-01', 1)
),
empty_period AS (
    SELECT COUNT(*) AS cnt FROM report_pareto('2100-01-01', '2101-01-01', 1)
),
threshold_test AS (
    WITH items(menu_item_id, menu_item_name, total_revenue) AS (
        VALUES
            (1, 'A', 70.00),
            (2, 'B', 15.00),
            (3, 'C', 15.00)
    ),
    calc AS (
        SELECT
            menu_item_id,
            menu_item_name,
            total_revenue,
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
        FROM items
    )
    SELECT COUNT(*) AS cnt
    FROM calc
    WHERE prev_cumulative_share < 0.80
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM actual) = 2
         AND (SELECT COUNT(*) FROM actual WHERE menu_item_name = 'Капучино' AND total_revenue = 2000.00) = 1
         AND (SELECT COUNT(*) FROM actual WHERE menu_item_name = 'Круассан' AND total_revenue = 360.00) = 1
         AND (SELECT cumulative_percent FROM actual WHERE menu_item_name = 'Круассан') = 87.08
        THEN 'OK store/period/rows'
        ELSE 'FAIL store/period/rows'
    END AS check_1,
    CASE
        WHEN (SELECT cnt FROM threshold_test) = 2
        THEN 'OK threshold 70/15/15'
        ELSE 'FAIL threshold 70/15/15'
    END AS check_2,
    CASE
        WHEN (SELECT cnt FROM empty_period) = 0
        THEN 'OK empty period'
        ELSE 'FAIL empty period'
    END AS check_3;
