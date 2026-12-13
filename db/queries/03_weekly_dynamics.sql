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
        -- разница (если прошлой недели не было, будет NULL)
        weekly_revenue - LAG(weekly_revenue) OVER (PARTITION BY store_id ORDER BY week_start) AS revenue_diff
    FROM weekly_data
)
SELECT 
    week_start,
    store_name,
    weekly_revenue,
    prev_week_revenue,
    revenue_diff,
    RANK() OVER (PARTITION BY week_start ORDER BY weekly_revenue DESC) AS store_rank
FROM dynamics
ORDER BY week_start DESC, store_rank ASC;