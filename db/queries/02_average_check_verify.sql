DO $$
BEGIN
    IF NOT COALESCE((
        WITH r AS (
            SELECT *
            FROM report_average_check('2026-12-07', '2026-12-14')
        )
        SELECT
            (SELECT COUNT(*) FROM r) = 3
            AND (SELECT total_revenue FROM r WHERE store_id = 1) = 1780.00
            AND (SELECT orders_count FROM r WHERE store_id = 1) = 3
            AND (SELECT avg_check FROM r WHERE store_id = 1) = 593.33
            AND (SELECT revenue_share_percent FROM r WHERE store_id = 1) = 53.29
            AND (SELECT total_revenue FROM r WHERE store_id = 3) = 850.00
            AND (SELECT orders_count FROM r WHERE store_id = 3) = 1
            AND (SELECT avg_check FROM r WHERE store_id = 3) = 850.00
            AND (SELECT revenue_share_percent FROM r WHERE store_id = 3) = 25.45
            AND (SELECT total_revenue FROM r WHERE store_id = 2) = 710.00
            AND (SELECT orders_count FROM r WHERE store_id = 2) = 1
            AND (SELECT avg_check FROM r WHERE store_id = 2) = 710.00
            AND (SELECT revenue_share_percent FROM r WHERE store_id = 2) = 21.26
    ), false) THEN
        RAISE EXCEPTION 'FAIL average check';
    END IF;
END $$;

SELECT 'OK average check' AS check_average_check;