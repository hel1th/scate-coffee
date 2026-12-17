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
availability AS (
    SELECT
        id,
        available_at,
        SUM(points_delta) OVER (
            ORDER BY available_at, id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS balance_after_availability
    FROM movements
),
history AS (
    SELECT
        m.id,
        m.kind,
        m.points_delta,
        m.created_at,
        m.available_at,
        a.balance_after_availability,
        COALESCE((
            SELECT a2.balance_after_availability
            FROM availability a2
            WHERE a2.available_at <= m.created_at
            ORDER BY a2.available_at DESC, a2.id DESC
            LIMIT 1
        ), 0) AS balance_after
    FROM movements m
    JOIN availability a ON a.id = m.id
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM history) = 7
         AND (SELECT balance_after FROM history WHERE id = 10) = 0
         AND (SELECT balance_after_availability FROM history WHERE id = 10) = 17
         AND (SELECT balance_after FROM history WHERE id = 5) = 17
         AND (SELECT balance_after_availability FROM history WHERE id = 5) = 54
         AND (SELECT balance_after FROM history WHERE id = 3) = 34
         AND (SELECT balance_after_availability FROM history WHERE id = 3) = 34
         AND (SELECT balance_after FROM history WHERE id = 4) = 34
         AND (SELECT balance_after_availability FROM history WHERE id = 4) = 68
         AND (SELECT balance_after FROM history WHERE id = 2) = 68
         AND (SELECT balance_after_availability FROM history WHERE id = 2) = 98
         AND (SELECT balance_after FROM history WHERE id = 1) = 98
         AND (SELECT balance_after_availability FROM history WHERE id = 1) = 140
         AND (SELECT balance_after FROM history WHERE id = 11) = 123
         AND (SELECT balance_after_availability FROM history WHERE id = 11) = 123
         AND (SELECT MIN(balance_after) FROM history) >= 0
        THEN 'OK card bonus history'
        ELSE 'FAIL card bonus history'
    END AS check_card_history;