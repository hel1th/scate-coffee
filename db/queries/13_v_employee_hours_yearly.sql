CREATE OR REPLACE VIEW v_employee_hours_yearly AS
WITH years AS (
    SELECT
        e.id AS employee_id,
        e.full_name,
        pos.name AS position_name,
        generate_series(
            EXTRACT(YEAR FROM e.hiring_day)::int,
            EXTRACT(YEAR FROM COALESCE(e.dismissal_date, CURRENT_DATE))::int,
            1
        ) AS year
    FROM employees e
    JOIN positions pos ON pos.id = e.position_id
),
hours AS (
    SELECT
        employee_id,
        EXTRACT(YEAR FROM work_date)::int AS year,
        SUM(hours) AS total_hours
    FROM v_employee_hours_daily
    GROUP BY employee_id, EXTRACT(YEAR FROM work_date)
)
SELECT
    y.employee_id,
    y.full_name,
    y.position_name,
    y.year,
    ROUND(COALESCE(h.total_hours, 0), 2) AS total_hours
FROM years y
LEFT JOIN hours h
    ON h.employee_id = y.employee_id
   AND h.year = y.year;