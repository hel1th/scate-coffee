DO $$
BEGIN
    IF NOT COALESCE((
        WITH r AS (
            SELECT *
            FROM report_weekly_dynamics('2026-11-23', '2026-12-14')
        )
        SELECT
            (SELECT COUNT(*) FROM r) = 9
            AND (SELECT weekly_revenue FROM r WHERE week_start = '2026-12-07' AND store_id = 1) = 1780.00
            AND (SELECT prev_week_revenue FROM r WHERE week_start = '2026-12-07' AND store_id = 1) = 500.00
            AND (SELECT revenue_diff FROM r WHERE week_start = '2026-12-07' AND store_id = 1) = 1280.00
            AND (SELECT store_rank FROM r WHERE week_start = '2026-12-07' AND store_id = 1) = 1
            AND (SELECT store_rank FROM r WHERE week_start = '2026-12-07' AND store_id = 3) = 2
            AND (SELECT store_rank FROM r WHERE week_start = '2026-12-07' AND store_id = 2) = 3
            AND (SELECT weekly_revenue FROM r WHERE week_start = '2026-11-30' AND store_id = 2) = 600.00
            AND (SELECT revenue_diff FROM r WHERE week_start = '2026-11-30' AND store_id = 2) = -100.00
            AND (SELECT store_rank FROM r WHERE week_start = '2026-11-30' AND store_id = 2) = 1
            AND (SELECT store_rank FROM r WHERE week_start = '2026-11-30' AND store_id = 1) = 2
            AND (SELECT store_rank FROM r WHERE week_start = '2026-11-30' AND store_id = 3) = 3
            AND (SELECT prev_week_revenue FROM r WHERE week_start = '2026-11-23' AND store_id = 1) IS NULL
    ), false) THEN
        RAISE EXCEPTION 'FAIL weekly dynamics';
    END IF;
END $$;

SELECT 'OK weekly dynamics' AS check_weekly_dynamics;