-- +goose Up
-- +goose StatementBegin
CREATE OR REPLACE VIEW v_employee_hours_daily AS
SELECT
    e.id AS employee_id,
    e.full_name,
    e.position_id,
    p.name AS position_name,
    d.work_date,
    s.store_id,
    SUM(EXTRACT(EPOCH FROM (d.part_end - d.part_start)) / 3600.0) AS hours
FROM shifts s
JOIN employees e ON e.id = s.employee_id
JOIN positions p ON p.id = e.position_id
CROSS JOIN LATERAL (
    SELECT
        (day_start AT TIME ZONE 'Europe/Moscow')::date AS work_date,
        GREATEST(s.start_time, day_start) AS part_start,
        LEAST(s.end_time, day_start + INTERVAL '1 day') AS part_end
    FROM generate_series(
        date_trunc('day', s.start_time AT TIME ZONE 'Europe/Moscow') AT TIME ZONE 'Europe/Moscow',
        date_trunc('day', s.end_time AT TIME ZONE 'Europe/Moscow') AT TIME ZONE 'Europe/Moscow',
        INTERVAL '1 day'
    ) AS day_start
) d
WHERE d.part_end > d.part_start
GROUP BY
    e.id,
    e.full_name,
    e.position_id,
    p.name,
    d.work_date,
    s.store_id;
-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin
DROP VIEW IF EXISTS v_employee_hours_yearly;
DROP VIEW IF EXISTS v_employee_hours_daily;
-- +goose StatementEnd
