WITH synthetic AS (
    SELECT
        700.00::numeric AS subtotal,
        20.00::numeric AS discount,
        700.00::numeric AS item_subtotal
),
calc AS (
    SELECT
        item_subtotal * COALESCE((subtotal - discount) / NULLIF(subtotal, 0), 1) AS revenue
    FROM synthetic
)
SELECT
    CASE
        WHEN ROUND((SELECT revenue FROM calc), 2) = 680.00
        THEN 'OK pareto spend distribution'
        ELSE 'FAIL pareto spend distribution'
    END AS check_pareto_spend;