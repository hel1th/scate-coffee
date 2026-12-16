CREATE OR REPLACE VIEW v_employee_hours_daily AS
SELECT
    e.id AS employee_id,
    e.full_name,
    e.position_id,
    p.name AS position_name,
    (s.start_time AT TIME ZONE 'Europe/Moscow')::date AS work_date,
    s.store_id,
    SUM(EXTRACT(EPOCH FROM (s.end_time - s.start_time)) / 3600.0) AS hours
FROM shifts s
JOIN employees e ON e.id = s.employee_id
JOIN positions p ON p.id = e.position_id
GROUP BY
    e.id,
    e.full_name,
    e.position_id,
    p.name,
    (s.start_time AT TIME ZONE 'Europe/Moscow')::date,
    s.store_id;