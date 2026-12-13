package postgres

const placeOrder = `
SELECT PLACE_ORDER(
    $1,
    ARRAY(
        SELECT ROW(
            (value ->> 'menu_item_id')::bigint,
            (value ->> 'quantity')::integer
        )::order_item_input
        FROM JSONB_ARRAY_ELEMENTS($2::jsonb) WITH ORDINALITY AS item(value, position)
        ORDER BY position
    ),
    $3
)
`

const orderByID = `
SELECT
    o.id,
    o.store_id,
    o.loyalty_card_id,
    o.status,
    o.ordered_at,
    lines.subtotal,
    bonus.spent::bigint * 100 AS discount,
    lines.subtotal - bonus.spent::bigint * 100 AS total,
    bonus.spent,
    bonus.to_earn,
    bonus.available_at,
    lines.items
FROM orders o
CROSS JOIN LATERAL (
    SELECT
        (SUM(quantity * unit_price) * 100)::bigint AS subtotal,
        JSONB_AGG(
            JSONB_BUILD_OBJECT(
                'id', id,
                'menu_item_id', menu_item_id,
                'quantity', quantity,
                'unit_price_kopecks', (unit_price * 100)::bigint
            )
            ORDER BY id
        ) AS items
    FROM order_items
    WHERE order_id = o.id
) lines
CROSS JOIN LATERAL (
    SELECT
        COALESCE(
            SUM(-points_delta::bigint) FILTER (WHERE kind = 'spend'),
            0
        )::integer AS spent,
        COALESCE(
            SUM(points_delta) FILTER (WHERE kind = 'earn'),
            0
        )::integer AS to_earn,
        MIN(available_at) FILTER (WHERE kind = 'earn') AS available_at
    FROM bonus_movements
    WHERE order_id = o.id
) bonus
WHERE o.id = $1
    AND o.status IN ('completed', 'cancelled')
    AND lines.items IS NOT NULL
`

const menuColumns = `
    id,
    name,
    description,
    nutrition_facts,
    (price * 100)::bigint AS price_kopecks,
    is_available`

const menuQuery = `
SELECT ` + menuColumns + `
FROM menu
WHERE ($1::boolean IS NULL OR is_available = $1)
ORDER BY %s
LIMIT $2
OFFSET $3
`

const menuItemByID = `SELECT ` + menuColumns + ` FROM menu WHERE id = $1`

const insertMenuItem = `
INSERT INTO menu (name, description, nutrition_facts, price, is_available)
VALUES ($1, $2, $3, $4::bigint / 100.0, $5)
RETURNING ` + menuColumns

const updateMenuItem = `
UPDATE menu
SET name = $1,
    description = $2,
    nutrition_facts = $3,
    price = $4::bigint / 100.0,
    is_available = $5
WHERE id = $6
RETURNING ` + menuColumns

const deleteMenuItem = `DELETE FROM menu WHERE id = $1`
