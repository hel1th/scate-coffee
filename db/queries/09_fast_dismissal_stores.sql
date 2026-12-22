WITH dismissed AS (
    SELECT
        e.id AS employee_id,
        (e.dismissal_date - e.hiring_day) AS work_days
    FROM employees e
    WHERE e.dismissal_date IS NOT NULL
),
employee_hours AS (
    SELECT
        s.employee_id,
        s.store_id,
        SUM(EXTRACT(EPOCH FROM (s.end_time - s.start_time))) AS total_seconds
    FROM shifts s
    GROUP BY s.employee_id, s.store_id
),
dominant_store AS (
    SELECT
        employee_id,
        store_id,
        ROW_NUMBER() OVER (
            PARTITION BY employee_id
            ORDER BY total_seconds DESC, store_id
        ) AS rn
    FROM employee_hours
),
store_stats AS (
    SELECT
        st.id AS store_id,
        st.address AS store_name,
        COUNT(*) AS dismissed_count,
        ROUND(AVG(d.work_days), 2) AS avg_work_days
    FROM dismissed d
    JOIN dominant_store ds
        ON ds.employee_id = d.employee_id AND ds.rn = 1
    JOIN stores st ON st.id = ds.store_id
    GROUP BY st.id, st.address
)
SELECT
    store_name,
    dismissed_count,
    avg_work_days,
    ROW_NUMBER() OVER (ORDER BY avg_work_days ASC, store_id) AS fast_dismissal_rank
FROM store_stats
ORDER BY avg_work_days ASC, store_id;