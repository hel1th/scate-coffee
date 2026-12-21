SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM v_employee_hours_yearly) = 10
         AND (SELECT COUNT(*) FROM v_employee_hours_yearly WHERE year = 2025) = 2
         AND (SELECT COUNT(*) FROM v_employee_hours_yearly WHERE year = 2026) = 8
         AND (SELECT total_hours FROM v_employee_hours_yearly WHERE year = 2026 AND employee_id = 2) = 928.00
         AND (SELECT total_hours FROM v_employee_hours_yearly WHERE year = 2026 AND employee_id = 1) = 912.00
         AND (SELECT total_hours FROM v_employee_hours_yearly WHERE year = 2026 AND employee_id = 8) = 0.00
         AND (SELECT total_hours FROM v_employee_hours_yearly WHERE year = 2025 AND employee_id = 2) = 88.00
         AND (SELECT total_hours FROM v_employee_hours_yearly WHERE year = 2025 AND employee_id = 4) = 168.00
        THEN 'OK employee hours yearly view'
        ELSE 'FAIL employee hours yearly view'
    END AS check_employee_hours_yearly;