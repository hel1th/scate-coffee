-- +goose Up
-- Сначала суммируем позиции и списания отдельно, чтобы скидка учитывалась один раз.
CREATE VIEW v_paid_orders AS
SELECT o.id, o.store_id, o.ordered_at,
       SUM(i.quantity * i.unit_price) + COALESCE(b.delta, 0) AS paid
FROM orders o
JOIN order_items i ON i.order_id = o.id
LEFT JOIN (
    SELECT order_id, SUM(points_delta) AS delta
    FROM bonus_movements WHERE kind = 'spend'
    GROUP BY order_id
) b ON b.order_id = o.id
WHERE o.status = 'completed'
GROUP BY o.id, b.delta;

-- В старых установках сводку могли создать вручную из db/queries.
DROP MATERIALIZED VIEW IF EXISTS mv_daily_revenue;
CREATE MATERIALIZED VIEW mv_daily_revenue AS
SELECT o.store_id, s.address AS store_name,
       (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS order_date,
       SUM(o.paid) AS daily_revenue, COUNT(*) AS orders_count
FROM v_paid_orders o
JOIN stores s ON s.id = o.store_id
GROUP BY o.store_id, s.address, (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date;

CREATE UNIQUE INDEX idx_mv_daily_revenue ON mv_daily_revenue (store_id, order_date);
GRANT SELECT ON v_paid_orders, mv_daily_revenue TO coffee_api;

-- +goose StatementBegin
CREATE FUNCTION report_average_check(p_from date, p_to date)
RETURNS TABLE (store_id bigint, store_name text, total_revenue numeric,
               orders_count bigint, avg_check numeric, revenue_share_percent numeric)
LANGUAGE sql STABLE AS $$
    WITH totals AS (
        SELECT o.store_id, SUM(o.paid) AS revenue, COUNT(*) AS n
        FROM v_paid_orders o
        WHERE o.ordered_at >= (p_from::timestamp AT TIME ZONE 'Europe/Moscow')
          AND o.ordered_at <  (p_to::timestamp AT TIME ZONE 'Europe/Moscow')
        GROUP BY o.store_id
    )
    SELECT t.store_id, s.address, t.revenue, t.n, ROUND(t.revenue / t.n, 2),
           COALESCE(ROUND(100 * t.revenue / NULLIF(SUM(t.revenue) OVER (), 0), 2), 0)
    FROM totals t
    JOIN stores s ON s.id = t.store_id
    ORDER BY t.revenue DESC, t.store_id;
$$;
-- +goose StatementEnd

-- +goose StatementBegin
CREATE FUNCTION report_weekly_dynamics(p_from date, p_to date)
RETURNS TABLE (week_start date, store_id bigint, store_name text, weekly_revenue numeric,
               prev_week_revenue numeric, revenue_diff numeric, store_rank bigint)
LANGUAGE sql STABLE AS $$
    WITH weeks AS (
        SELECT p_from + n AS start_day
        FROM generate_series(0, p_to - p_from - 1, 7) AS n
    ), weekly AS (
        SELECT w.start_day, s.id, s.address, COALESCE(SUM(m.daily_revenue), 0) AS revenue
        FROM weeks w CROSS JOIN stores s
        LEFT JOIN mv_daily_revenue m ON m.store_id = s.id
            AND m.order_date >= w.start_day AND m.order_date < LEAST(w.start_day + 7, p_to)
        GROUP BY w.start_day, s.id
    ), dynamics AS (
        SELECT *, LAG(revenue) OVER (PARTITION BY id ORDER BY start_day) AS prev
        FROM weekly
    )
    SELECT start_day, id, address, revenue, prev, revenue - prev,
           RANK() OVER (PARTITION BY start_day ORDER BY revenue DESC)
    FROM dynamics
    ORDER BY start_day DESC, revenue DESC, id;
$$;
-- +goose StatementEnd

-- +goose StatementBegin
CREATE FUNCTION report_pareto(p_from date, p_to date, p_store_id bigint)
RETURNS TABLE (menu_item_id bigint, menu_item_name text, total_revenue numeric,
               share_percent numeric, cumulative_percent numeric)
LANGUAGE sql STABLE AS $$
    WITH sales AS (
        SELECT i.menu_item_id, SUM(i.quantity * i.unit_price) AS revenue
        FROM orders o JOIN order_items i ON i.order_id = o.id
        WHERE o.status = 'completed' AND o.store_id = p_store_id
          AND o.ordered_at >= (p_from::timestamp AT TIME ZONE 'Europe/Moscow')
          AND o.ordered_at <  (p_to::timestamp AT TIME ZONE 'Europe/Moscow')
        GROUP BY i.menu_item_id
        HAVING SUM(i.quantity * i.unit_price) > 0
    ), shares AS (
        SELECT *, SUM(revenue) OVER () AS total,
               SUM(revenue) OVER (ORDER BY revenue DESC, menu_item_id) AS cumulative
        FROM sales
    )
    SELECT s.menu_item_id, m.name::text, s.revenue,
           ROUND(100 * s.revenue / s.total, 2), ROUND(100 * s.cumulative / s.total, 2)
    FROM shares s JOIN menu m ON m.id = s.menu_item_id
    -- Включаем позицию, на которой доля впервые достигла 80%.
    WHERE s.cumulative - s.revenue < 0.8 * s.total
    ORDER BY s.revenue DESC, s.menu_item_id;
$$;
-- +goose StatementEnd

REVOKE EXECUTE ON FUNCTION report_average_check(date,date), report_weekly_dynamics(date,date),
    report_pareto(date,date,bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION report_average_check(date,date), report_weekly_dynamics(date,date),
    report_pareto(date,date,bigint) TO coffee_api;

-- +goose Down
DROP FUNCTION report_pareto(date,date,bigint);
DROP FUNCTION report_weekly_dynamics(date,date);
DROP FUNCTION report_average_check(date,date);
DROP MATERIALIZED VIEW mv_daily_revenue;
DROP VIEW v_paid_orders;
