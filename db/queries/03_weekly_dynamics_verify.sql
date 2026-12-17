WITH params AS (
    SELECT
        '2026-11-23'::date AS start_date,
        '2026-12-14'::date AS end_date
),
weeks AS (
    SELECT generate_series(
        p.start_date,
        p.end_date - 1,
        INTERVAL '7 days'
    )::date AS week_start
    FROM params p
),
store_weeks AS (
    SELECT
        s.id AS store_id,
        s.address AS store_name,
        w.week_start,
        LEAST(w.week_start + 7, p.end_date) AS week_end
    FROM stores s
    CROSS JOIN weeks w
    CROSS JOIN params p
),
weekly AS (
    SELECT
        sw.store_id,
        sw.store_name,
        sw.week_start,
        COALESCE(SUM(m.daily_revenue), 0) AS weekly_revenue
    FROM store_weeks sw
    LEFT JOIN mv_daily_revenue m
        ON m.store_id = sw.store_id
       AND m.order_date >= sw.week_start
       AND m.order_date <  sw.week_end
    GROUP BY sw.store_id, sw.store_name, sw.week_start
),
dynamics AS (
    SELECT
        store_id,
        store_name,
        week_start,
        weekly_revenue,
        LAG(weekly_revenue) OVER (
            PARTITION BY store_id
            ORDER BY week_start
        ) AS prev_week_revenue
    FROM weekly
),
ranked AS (
    SELECT
        week_start,
        store_name,
        weekly_revenue,
        prev_week_revenue,
        weekly_revenue - prev_week_revenue AS revenue_diff,
        RANK() OVER (
            PARTITION BY week_start
            ORDER BY weekly_revenue DESC
        ) AS store_rank
    FROM dynamics
),
tie_rows(week_start, store_id, store_name, weekly_revenue) AS (
    VALUES
        ('2026-01-01'::date, 1, 'A', 100.00),
        ('2026-01-01'::date, 2, 'B', 100.00),
        ('2026-01-01'::date, 3, 'C',  50.00)
),
tie_ranked AS (
    SELECT
        store_name,
        RANK() OVER (
            PARTITION BY week_start
            ORDER BY weekly_revenue DESC
        ) AS store_rank
    FROM tie_rows
),
missed_rows(week_start, weekly_revenue) AS (
    VALUES
        ('2026-01-01'::date,  50.00),
        ('2026-01-08'::date,   0.00),
        ('2026-01-15'::date, 100.00)
),
missed_dynamics AS (
    SELECT
        week_start,
        weekly_revenue,
        LAG(weekly_revenue) OVER (ORDER BY week_start) AS prev_week_revenue
    FROM missed_rows
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM ranked) = 9
         AND (SELECT weekly_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1780.00
         AND (SELECT prev_week_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 500.00
         AND (SELECT revenue_diff FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1280.00
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Ленина д. 42') = 1
         AND (SELECT weekly_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Отдыха д. 1') = 850.00
         AND (SELECT prev_week_revenue FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Отдыха д. 1') = 0.00
         AND (SELECT revenue_diff FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Отдыха д. 1') = 850.00
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Отдыха д. 1') = 2
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-12-07' AND store_name = 'ул. Саратовская д. 64') = 3
         AND (SELECT revenue_diff FROM ranked WHERE week_start = '2026-11-30' AND store_name = 'ул. Саратовская д. 64') = -100.00
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-11-30' AND store_name = 'ул. Саратовская д. 64') = 1
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-11-30' AND store_name = 'ул. Ленина д. 42') = 2
         AND (SELECT store_rank FROM ranked WHERE week_start = '2026-11-30' AND store_name = 'ул. Отдыха д. 1') = 3
         AND (SELECT prev_week_revenue FROM ranked WHERE week_start = '2026-11-23' AND store_name = 'ул. Ленина д. 42') IS NULL
        THEN 'OK weekly dynamics'
        ELSE 'FAIL weekly dynamics'
    END AS check_weekly,
    CASE
        WHEN (SELECT COUNT(*) FROM tie_ranked WHERE store_name IN ('A', 'B') AND store_rank = 1) = 2
         AND (SELECT store_rank FROM tie_ranked WHERE store_name = 'C') = 3
        THEN 'OK rank tie'
        ELSE 'FAIL rank tie'
    END AS check_rank_tie,
    CASE
        WHEN (SELECT prev_week_revenue FROM missed_dynamics WHERE week_start = '2026-01-15') = 0.00
         AND (SELECT weekly_revenue - prev_week_revenue FROM missed_dynamics WHERE week_start = '2026-01-15') = 100.00
        THEN 'OK missed week'
        ELSE 'FAIL missed week'
    END AS check_missed_week;