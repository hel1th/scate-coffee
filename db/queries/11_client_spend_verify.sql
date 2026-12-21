WITH synthetic_movements(id, order_id, kind, points_delta, reverses_movement_id) AS (
    VALUES
        (1, 1, 'spend', -20, NULL::bigint),
        (2, 1, 'reversal', 20, 1::bigint)
),
calc AS (
    SELECT
        COALESCE(SUM(
            CASE
                WHEN bm.kind = 'spend' THEN -bm.points_delta
                WHEN bm.kind = 'reversal'
                     AND EXISTS (
                         SELECT 1
                         FROM synthetic_movements orig
                         WHERE orig.id = bm.reverses_movement_id
                           AND orig.kind = 'spend'
                     )
                    THEN -bm.points_delta
                ELSE 0
            END
        ), 0) AS discount
    FROM synthetic_movements bm
)
SELECT
    CASE
        WHEN (SELECT discount FROM calc) = 0.00
        THEN 'OK spend reversal discount'
        ELSE 'FAIL spend reversal discount'
    END AS check_spend_reversal;