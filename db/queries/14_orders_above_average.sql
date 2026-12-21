SELECT p.id, s.address, p.ordered_at, p.paid
FROM v_paid_orders p
JOIN stores s ON s.id = p.store_id
WHERE p.paid > (
    SELECT AVG(v.paid)
    FROM v_paid_orders v
    WHERE v.store_id = p.store_id
)
ORDER BY p.paid DESC, p.id
LIMIT 20;