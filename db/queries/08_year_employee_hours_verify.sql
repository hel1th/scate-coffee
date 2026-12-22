WITH params AS (
    SELECT
        '2026-01-01'::date AS start_date,
        '2027-01-01'::date AS end_date
),
all_employees AS (
    SELECT
        e.id AS employee_id,
        e.full_name,
        pos.name AS position_name
    FROM employees e
    JOIN positions pos ON pos.id = e.position_id
    CROSS JOIN params p
    WHERE e.hiring_day < p.end_date
      AND (
          e.dismissal_date IS NULL
          OR e.dismissal_date >= p.start_date
      )
),
year_hours AS (
    SELECT
        employee_id,
        SUM(hours) AS total_hours
    FROM v_employee_hours_daily
    CROSS JOIN params p
    WHERE work_date >= p.start_date
      AND work_date < p.end_date
    GROUP BY employee_id
),
ranked AS (
    SELECT
        ae.employee_id,
        ae.full_name,
        ROUND(COALESCE(yh.total_hours, 0), 2) AS total_hours,
        ROW_NUMBER() OVER (
            ORDER BY COALESCE(yh.total_hours, 0) DESC,
                     ae.employee_id
        ) AS bonus_rank
    FROM all_employees ae
    LEFT JOIN year_hours yh
        ON yh.employee_id = ae.employee_id
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM ranked) = 8
         AND (SELECT COUNT(DISTINCT bonus_rank) FROM ranked) = 8
         AND (SELECT total_hours FROM ranked WHERE employee_id = 8) = 0.00
         AND (SELECT bonus_rank FROM ranked WHERE employee_id = 8) = 8
         AND (SELECT bonus_rank FROM ranked WHERE employee_id = 2) = 1
         AND (SELECT bonus_rank FROM ranked WHERE employee_id = 1) = 2
         AND (SELECT total_hours FROM ranked WHERE employee_id = 2) = 928.00
         AND (SELECT total_hours FROM ranked WHERE employee_id = 1) = 912.00
        THEN 'OK year employee hours'
        ELSE 'FAIL year employee hours'
    END AS check_year_hours;