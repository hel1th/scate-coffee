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
        ) AS balance_after_available
    FROM movements
),
history AS (
    SELECT
        m.id,
        m.kind,
        m.points_delta,
        m.created_at,
        m.available_at,
        a.balance_after_available,
        COALESCE((
            SELECT a2.balance_after_available
            FROM availability a2
            WHERE (a2.available_at, a2.id) <= (m.created_at, m.id)
            ORDER BY a2.available_at DESC, a2.id DESC
            LIMIT 1
        ), 0) AS balance_after
    FROM movements m
    JOIN availability a ON a.id = m.id
)
SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM history) = 9

         AND NOT EXISTS (
             SELECT 1
             FROM (
                 VALUES
                     (10,   0,  17),
                     (13,  17,  26),
                     (12,  26,  36),
                     (5,   36,  73),
                     (3,   53,  53),
                     (4,   53,  87),
                     (2,   87, 117),
                     (1,  117, 159),
                     (11, 142, 142)
             ) AS expected(
                 id,
                 balance_after,
                 balance_after_available
             )
             LEFT JOIN history h ON h.id = expected.id
             WHERE h.id IS NULL
                OR h.balance_after
                   IS DISTINCT FROM expected.balance_after
                OR h.balance_after_available
                   IS DISTINCT FROM expected.balance_after_available
         )

         AND (SELECT MIN(balance_after) FROM history) >= 0
         AND (SELECT MIN(balance_after_available) FROM history) >= 0

        THEN 'OK card bonus history'
        ELSE 'FAIL card bonus history'
    END AS check_card_history;