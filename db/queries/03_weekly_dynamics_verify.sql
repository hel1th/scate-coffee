WITH weekly_data AS (
    SELECT
        store_id,
        store_name,
        DATE_TRUNC('week', order_date)::date AS week_start,
        SUM(daily_revenue) AS weekly_revenue
    FROM mv_daily_revenue
    GROUP BY store_id, store_name, DATE_TRUNC('week', order_date)
),
dynamics AS (
    SELECT
        store_name,
        week_start,
        weekly_revenue,
        LAG(weekly_revenue) OVER (PARTITION BY store_id ORDER BY week_start) AS prev_week_revenue,
        weekly_revenue - LAG(weekly_revenue) OVER (PARTITION BY store_id ORDER BY week_start) AS revenue_diff
    FROM weekly_data
),
ranked AS (
    SELECT
        week_start,
        store_name,
        weekly_revenue,
        prev_week_revenue,
        revenue_diff,
        RANK() OVER (PARTITION BY week_start ORDER BY weekly_revenue DESC) AS store_rank
    FROM dynamics
),
synthetic AS (
    WITH stores_s(id, name) AS (
        VALUES (1, 'A')
    ),
    weeks(week_start) AS (
        VALUES
            ('2026-11-16'::date),
            ('2026-11-23'::date),
            ('2026-11-30'::date)
    ),
    sales(week_start, revenue) AS (
        VALUES
            ('2026-11-16'::date, 50.00),
            ('2026-11-30'::date, 100.00)
    ),
    weekly AS (
        SELECT
            s.id AS store_id,
            s.name AS store_name,
            w.week_start,
            COALESCE(sa.revenue, 0) AS weekly_revenue
        FROM stores_s s
        CROSS JOIN weeks w
        LEFT JOIN sales sa ON sa.week_start = w.week_start
    ),
    dynamics AS (
        SELECT
            store_name,
            week_start,
            weekly_revenue,
            LAG(weekly_revenue) OVER (
                PARTITION BY store_id ORDER BY week_start
            ) AS prev_week_revenue
        FROM weekly
    )
    SELECT
        week_start,
        weekly_revenue,
        prev_week_revenue,
        weekly_revenue - prev_week_revenue AS revenue_diff
    FROM dynamics
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM ranked) = 6
         AND (SELECT weekly_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1780.00
         AND (SELECT prev_week_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 500.00
         AND (SELECT revenue_diff FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1280.00
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Саратовская д. 64') = 2
         AND (SELECT revenue_diff FROM ranked WHERE week_start = '2026-11-30' AND store_name = 'ул. Саратовская д. 64') = -100.00
        THEN 'OK weekly dynamics'
        ELSE 'FAIL weekly dynamics'
    END AS check_weekly,
    CASE
        WHEN (SELECT weekly_revenue FROM synthetic WHERE week_start = '2026-11-30') = 100.00
         AND (SELECT prev_week_revenue FROM synthetic WHERE week_start = '2026-11-30') = 0.00
         AND (SELECT revenue_diff FROM synthetic WHERE week_start = '2026-11-30') = 100.00
        THEN 'OK missed week'
        ELSE 'FAIL missed week'
    END AS check_missed_week;