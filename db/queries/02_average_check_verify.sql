-- Проверка отчета №1
SELECT 
    store_name,
    total_revenue,
    avg_check,
    CASE 
        WHEN store_name = 'ул. Ленина д. 42' 
             AND total_revenue = 1780.00 AND avg_check = 593.33 THEN 'OK'
        WHEN store_name = 'ул. Саратовская д.64' 
             AND total_revenue = 710.00 AND avg_check = 710.00 THEN 'OK'
        ELSE 'FAIL'
    END AS check_status
FROM (
    SELECT 
        s.address AS store_name,
        SUM(oi.quantity * oi.unit_price) AS total_revenue,
        ROUND(SUM(oi.quantity * oi.unit_price) / COUNT(DISTINCT o.id), 2) AS avg_check
    FROM orders o
    JOIN stores s ON o.store_id = s.id
    JOIN order_items oi ON o.id = oi.order_id
    WHERE o.status = 'completed'
      AND o.ordered_at BETWEEN NOW() - INTERVAL '7 days' AND NOW()
    GROUP BY s.id, s.address
) AS report;