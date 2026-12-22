WITH expected_years AS (
    SELECT
        e.id AS employee_id,
        y.year
    FROM employees e
    CROSS JOIN LATERAL generate_series(
        EXTRACT(YEAR FROM e.hiring_day)::int,
        EXTRACT(
            YEAR FROM COALESCE(e.dismissal_date, CURRENT_DATE)
        )::int,
        1
    ) AS y(year)
),
differences AS (
    (
        SELECT employee_id, year
        FROM expected_years

        EXCEPT ALL

        SELECT employee_id, year
        FROM v_employee_hours_yearly
    )
    UNION ALL
    (
        SELECT employee_id, year
        FROM v_employee_hours_yearly

        EXCEPT ALL

        SELECT employee_id, year
        FROM expected_years
    )
)
SELECT
    CASE
        WHEN NOT EXISTS (SELECT 1 FROM differences)

         AND (SELECT COUNT(*)
              FROM v_employee_hours_yearly
              WHERE year = 2025) = 2

         AND (SELECT COUNT(*)
              FROM v_employee_hours_yearly
              WHERE year = 2026) = 8

         AND (SELECT total_hours
              FROM v_employee_hours_yearly
              WHERE year = 2026 AND employee_id = 2) = 928.00

         AND (SELECT total_hours
              FROM v_employee_hours_yearly
              WHERE year = 2026 AND employee_id = 1) = 912.00

         AND (SELECT total_hours
              FROM v_employee_hours_yearly
              WHERE year = 2026 AND employee_id = 8) = 0.00

         AND (SELECT total_hours
              FROM v_employee_hours_yearly
              WHERE year = 2025 AND employee_id = 2) = 88.00

         AND (SELECT total_hours
              FROM v_employee_hours_yearly
              WHERE year = 2025 AND employee_id = 4) = 168.00

        THEN 'OK employee hours yearly view'
        ELSE 'FAIL employee hours yearly view'
    END AS check_employee_hours_yearly;