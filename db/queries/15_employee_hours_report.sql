SELECT
    employee_id,
    full_name,
    store_id,
    COUNT(DISTINCT work_date) AS days_worked,
    ROUND(SUM(hours), 2) AS hours_worked
FROM v_employee_hours_daily
WHERE work_date >= DATE '2026-01-01'
  AND work_date <  DATE '2027-01-01'
GROUP BY employee_id, full_name, store_id
HAVING SUM(hours) >= 160
ORDER BY hours_worked DESC, employee_id, store_id;