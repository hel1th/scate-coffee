SELECT
    o.id,
    o.store_id,
    o.status,
    o.ordered_at,
    (
        SELECT (SUM(quantity * unit_price) * 100)::bigint
        FROM order_items
        WHERE order_id = o.id
    ) - (
        SELECT COALESCE(SUM(-points_delta::bigint), 0)::bigint * 100
        FROM bonus_movements
        WHERE order_id = o.id
          AND kind = 'spend'
    ) AS total_kopecks
FROM orders o
WHERE o.status IN ('completed', 'cancelled')
  AND o.ordered_at IS NOT NULL
  AND EXISTS (
      SELECT 1
      FROM order_items
      WHERE order_id = o.id
  )
  AND o.store_id = 1
  AND o.status = 'completed'
  AND o.ordered_at >= '2026-09-22 00:00:00+03'::timestamptz
  AND o.ordered_at <  '2026-12-21 00:00:00+03'::timestamptz
ORDER BY o.ordered_at DESC, o.id DESC
LIMIT 50 OFFSET 0;