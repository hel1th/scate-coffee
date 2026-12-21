SELECT
    o.id,
    o.store_id,
    o.status,
    o.ordered_at,
    o.loyalty_card_id,
    SUM(oi.quantity * oi.unit_price) AS subtotal
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
WHERE o.status = 'completed'
  AND o.store_id = 1
  AND o.ordered_at >= '2026-09-22 00:00:00+03'::timestamptz
  AND o.ordered_at <  '2026-12-21 00:00:00+03'::timestamptz
GROUP BY o.id, o.store_id, o.status, o.ordered_at, o.loyalty_card_id
ORDER BY o.ordered_at DESC, o.id DESC
LIMIT 50 OFFSET 0;