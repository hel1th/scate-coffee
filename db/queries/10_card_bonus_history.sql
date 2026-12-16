WITH params AS (
    SELECT 1::bigint AS card_id
),
movements AS (
    SELECT
        bm.id,
        bm.order_id,
        bm.kind,
        bm.points_delta,
        bm.created_at,
        bm.available_at,
        bm.reverses_movement_id
    FROM bonus_movements bm
    JOIN orders o ON o.id = bm.order_id
    CROSS JOIN params p
    WHERE o.loyalty_card_id = p.card_id
)
SELECT
    id AS movement_id,
    order_id,
    kind,
    points_delta,
    created_at,
    SUM(points_delta) OVER (
        ORDER BY created_at, id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS balance_after
FROM movements
ORDER BY created_at, id;