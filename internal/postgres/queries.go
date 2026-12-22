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
    $3,
    $4
)
`

const cancelOrder = `SELECT $1::bigint FROM cancel_order($1)`

const listOrders = `
SELECT o.id, o.store_id, o.status, o.ordered_at,
       (SELECT (SUM(quantity * unit_price) * 100)::bigint FROM order_items WHERE order_id = o.id)
       - (SELECT COALESCE(SUM(-points_delta::bigint), 0)::bigint * 100
          FROM bonus_movements WHERE order_id = o.id AND kind = 'spend') AS total_kopecks
FROM orders o
WHERE o.status IN ('completed', 'cancelled')
    AND o.ordered_at IS NOT NULL
    AND EXISTS (SELECT 1 FROM order_items WHERE order_id = o.id)
    AND ($1::bigint IS NULL OR o.store_id = $1)
    AND ($2::text IS NULL OR o.status = $2)
    AND ($3::timestamptz IS NULL OR o.ordered_at >= $3)
    AND ($4::timestamptz IS NULL OR o.ordered_at < $4)
ORDER BY o.ordered_at %[1]s, o.id %[1]s
LIMIT $5 OFFSET $6`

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

const cardColumns = `id, card_number, holder_name, to_char(birth_date, 'YYYY-MM-DD') AS birth_date`

const listCards = `
SELECT ` + cardColumns + `
FROM loyalty_cards
WHERE ($1::text IS NULL OR card_number = $1)
ORDER BY id %s
LIMIT $2 OFFSET $3`

const cardByID = `SELECT ` + cardColumns + ` FROM loyalty_cards WHERE id = $1`

const insertCard = `
INSERT INTO loyalty_cards (card_number, holder_name, birth_date)
VALUES ($1, $2, $3::text::date)
RETURNING ` + cardColumns

const updateCard = `
UPDATE loyalty_cards
SET card_number = $2, holder_name = $3, birth_date = $4::text::date
WHERE id = $1
RETURNING ` + cardColumns

const deleteCard = `DELETE FROM loyalty_cards WHERE id = $1`

const cardBalance = `SELECT id, loyalty_available_balance(id) FROM loyalty_cards WHERE id = $1`

const cardMovements = `
WITH history AS (
    SELECT bm.id, bm.order_id, bm.kind, bm.points_delta, bm.created_at, bm.available_at,
           bm.reverses_movement_id,
           SUM(bm.points_delta) OVER (
               ORDER BY bm.available_at RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS balance_after
    FROM bonus_movements bm
    JOIN orders o ON o.id = bm.order_id
    WHERE o.loyalty_card_id = $1
), page AS (
    SELECT * FROM history
    WHERE ($2::timestamptz IS NULL OR available_at >= $2)
      AND ($3::timestamptz IS NULL OR available_at < $3)
    ORDER BY available_at %[1]s, id %[1]s
    LIMIT $4 OFFSET $5
)
SELECT COALESCE(
    (SELECT jsonb_agg(page ORDER BY available_at %[1]s, id %[1]s) FROM page),
    '[]'::jsonb
)
FROM loyalty_cards WHERE id = $1`
