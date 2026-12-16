WITH params AS (
    SELECT 1::bigint AS card_id
),
movements AS (
    SELECT
        bm.id,
        bm.order_id,
        bm.kind,
        bm.points_delta,
        bm.created_at
    FROM bonus_movements bm
    JOIN orders o ON o.id = bm.order_id
    CROSS JOIN params p
    WHERE o.loyalty_card_id = p.card_id
),
history AS (
    SELECT
        id,
        kind,
        points_delta,
        SUM(points_delta) OVER (
            ORDER BY created_at, id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS balance_after
    FROM movements
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM history) = 6
         AND (SELECT balance_after FROM history WHERE id = 5) = 37
         AND (SELECT balance_after FROM history WHERE id = 3) = 17
         AND (SELECT balance_after FROM history WHERE id = 4) = 52
         AND (SELECT balance_after FROM history WHERE id = 6) = 72
         AND (SELECT balance_after FROM history WHERE id = 2) = 102
         AND (SELECT balance_after FROM history WHERE id = 1) = 144
         AND (SELECT MIN(balance_after) FROM history) >= 0
        THEN 'OK card bonus history'
        ELSE 'FAIL card bonus history'
    END AS check_card_history;