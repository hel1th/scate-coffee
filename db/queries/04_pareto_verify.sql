DO $$
BEGIN
    IF NOT COALESCE((
        WITH r AS (
            SELECT *
            FROM report_pareto('2000-01-01', '2100-01-01', 1)
        )
        SELECT
            (SELECT COUNT(*) FROM r) = 2
            AND (SELECT total_revenue FROM r WHERE menu_item_id = 1) = 2000.00
            AND (SELECT share_percent FROM r WHERE menu_item_id = 1) = 73.80
            AND (SELECT cumulative_percent FROM r WHERE menu_item_id = 1) = 73.80
            AND (SELECT total_revenue FROM r WHERE menu_item_id = 3) = 360.00
            AND (SELECT share_percent FROM r WHERE menu_item_id = 3) = 13.28
            AND (SELECT cumulative_percent FROM r WHERE menu_item_id = 3) = 87.08
    ), false) THEN
        RAISE EXCEPTION 'FAIL pareto';
    END IF;
END $$;

SELECT 'OK pareto' AS check_pareto;