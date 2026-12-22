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
        bm.available_at
    FROM bonus_movements bm
    JOIN orders o ON o.id = bm.order_id
    CROSS JOIN params p
    WHERE o.loyalty_card_id = p.card_id
),
balance_points AS (
    SELECT
        id,
        available_at,
        SUM(points_delta) OVER (
            ORDER BY available_at, id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS balance_after_available
    FROM movements
)
SELECT
    m.id AS movement_id,
    m.order_id,
    m.kind,
    m.points_delta,
    m.created_at,
    m.available_at,
    COALESCE((
        SELECT b.balance_after_available
        FROM balance_points b
        WHERE (b.available_at, b.id) <= (m.created_at, m.id)
        ORDER BY b.available_at DESC, b.id DESC
        LIMIT 1
    ), 0) AS balance_after,
    b.balance_after_available
FROM movements m
JOIN balance_points b ON b.id = m.id
ORDER BY m.created_at, m.id;