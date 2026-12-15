WITH params AS (
    SELECT
        '2026-11-23'::date AS start_date,
        '2026-12-14'::date AS end_date
),
weeks AS (
    SELECT generate_series(
        date_trunc('week', p.start_date)::date,
        date_trunc('week', p.end_date - INTERVAL '1 day')::date,
        INTERVAL '7 days'
    )::date AS week_start
    FROM params p
),
store_weeks AS (
    SELECT
        s.id AS store_id,
        s.address AS store_name,
        w.week_start
    FROM stores s
    CROSS JOIN weeks w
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
       AND m.order_date <  sw.week_start + INTERVAL '7 days'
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
)
SELECT
    week_start,
    store_name,
    weekly_revenue,
    prev_week_revenue,
    weekly_revenue - prev_week_revenue AS revenue_diff,
    RANK() OVER (
        PARTITION BY week_start
        ORDER BY weekly_revenue DESC, store_id
    ) AS store_rank
FROM dynamics
ORDER BY week_start DESC, store_rank, store_id;