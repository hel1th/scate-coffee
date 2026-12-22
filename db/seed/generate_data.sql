\if :{?orders_count}
\else
\set orders_count 500
\endif

BEGIN;

TRUNCATE TABLE audit_log, bonus_movements, order_items, orders, loyalty_cards, menu, shifts, stores, employees, positions RESTART IDENTITY CASCADE;

INSERT INTO positions (name, current_rate) VALUES
('Бариста', 350.00),
('Старший бариста', 450.00),
('Управляющий', 700.00);

INSERT INTO stores (address, start_time, end_time, supervisor_id) VALUES
('ул. Тестовая 1', '00:00+03', '23:59+03', NULL),
('ул. Тестовая 2', '00:00+03', '23:59+03', NULL);

INSERT INTO menu (name, description, nutrition_facts, price, is_available) VALUES
('Капучино', 'Классический', '120 ккал', 250.00, TRUE),
('Раф', 'Сливочный', '150 ккал', 350.00, TRUE),
('Круассан', 'Свежий', '350 ккал', 180.00, TRUE),
('Матча', 'Зеленый чай', '100 ккал', 210.00, TRUE);

INSERT INTO employees (full_name, position_id, hiring_day, dismissal_date)
SELECT
    'Сотрудник ' || i,
    (i % 3) + 1,
    CURRENT_DATE - INTERVAL '2 years' + (i % 365) * INTERVAL '1 day',
    CASE WHEN i % 5 = 0 THEN CURRENT_DATE - INTERVAL '1 year' + (i % 365) * INTERVAL '1 day' ELSE NULL END
FROM generate_series(1, GREATEST(50, :orders_count / 100)) AS i;

INSERT INTO shifts (store_id, employee_id, start_time, end_time)
SELECT
    (e.id % 2) + 1,
    e.id,
    (d::date + TIME '09:00') AT TIME ZONE 'Europe/Moscow',
    (d::date + TIME '17:00') AT TIME ZONE 'Europe/Moscow'
FROM employees e
CROSS JOIN LATERAL generate_series(
    e.hiring_day::timestamp,
    LEAST(CURRENT_DATE - 1, COALESCE(e.dismissal_date, CURRENT_DATE - 1))::timestamp,
    INTERVAL '7 days'
) AS d
WHERE e.id <= LEAST(200, GREATEST(50, :orders_count / 100));

INSERT INTO loyalty_cards (card_number, holder_name, birth_date)
SELECT
    'CARD-' || i,
    'Клиент ' || i,
    DATE '1990-01-01' + (i % 10000)
FROM generate_series(1, GREATEST(10, :orders_count / 50)) AS i;

INSERT INTO orders (store_id, loyalty_card_id, status)
SELECT
    (i % 2) + 1,
    CASE WHEN i % 3 = 0 THEN (i % GREATEST(10, :orders_count / 50)) + 1 ELSE NULL END,
    'draft'
FROM generate_series(1, :orders_count) AS i;

INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price)
SELECT
    o.id,
    ((o.id + s) % 4) + 1,
    1,
    m.price
FROM orders o
CROSS JOIN generate_series(1, 2) AS s
, menu m
WHERE m.id = ((o.id + s) % 4) + 1
  AND o.id <= :orders_count;

UPDATE orders
SET status = 'completed',
    ordered_at = (CURRENT_DATE - INTERVAL '1 year' + (id % 365) * INTERVAL '1 day')::timestamptz
WHERE id <= :orders_count;

-- Последовательно обрабатываем бонусы по заказам каждой карты.
-- Сначала списываем доступные баллы, затем начисляем 5% от суммы после скидки.
-- Каждый десятый заказ отменяем сразу после его бонусных операций.

DO $$
DECLARE
    v_order RECORD;
    v_subtotal NUMERIC;
    v_available BIGINT;
    v_spend INTEGER;
    v_earn INTEGER;
    v_cancelled_at TIMESTAMPTZ;
BEGIN
    FOR v_order IN
        SELECT
            o.id,
            o.loyalty_card_id,
            o.ordered_at,
            SUM(oi.quantity * oi.unit_price) AS subtotal
        FROM orders o
        JOIN order_items oi ON oi.order_id = o.id
        WHERE o.loyalty_card_id IS NOT NULL
          AND o.status = 'completed'
        GROUP BY o.id, o.loyalty_card_id, o.ordered_at
        ORDER BY o.loyalty_card_id, o.ordered_at, o.id
    LOOP
        v_subtotal := v_order.subtotal;

        -- Получаем фактически доступный баланс карты.
        v_available := GREATEST(
            0,
            loyalty_available_balance(
                v_order.loyalty_card_id,
                v_order.ordered_at
            )
        );

        -- Планируемое списание: до 10% суммы, максимум 50 баллов.
        -- Списание не может превышать доступный баланс.
        v_spend := LEAST(
            50,
            FLOOR(v_subtotal * 0.10)::INTEGER,
            FLOOR(v_subtotal)::INTEGER,
            v_available::INTEGER
        );

        IF v_spend > 0 THEN
            INSERT INTO bonus_movements (
                order_id,
                kind,
                points_delta,
                created_at,
                available_at
            )
            VALUES (
                v_order.id,
                'spend',
                -v_spend,
                v_order.ordered_at,
                v_order.ordered_at
            );
        END IF;

        -- Начисляем 5% от суммы, оставшейся после скидки.
        v_earn := FLOOR(
            (v_subtotal - v_spend) * 0.05
        )::INTEGER;

        IF v_earn > 0 THEN
            INSERT INTO bonus_movements (
                order_id,
                kind,
                points_delta,
                created_at,
                available_at
            )
            VALUES (
                v_order.id,
                'earn',
                v_earn,
                v_order.ordered_at,
                v_order.ordered_at + INTERVAL '1 hour'
            );
        END IF;

        -- Отменяем каждый десятый заказ сразу после его бонусных операций.
        -- Функция сама создаст необходимые reversal.
        IF v_order.id % 10 = 0 THEN
            PERFORM cancel_order(v_order.id);

            -- Моделируем отмену через 5 минут после покупки.
            v_cancelled_at := v_order.ordered_at
                            + INTERVAL '5 minutes';

            -- Переносим сторнирование на историческую дату отмены.
            UPDATE bonus_movements r
            SET
                created_at = v_cancelled_at,
                available_at = GREATEST(
                    v_cancelled_at,
                    orig.available_at
                )
            FROM bonus_movements orig
            WHERE r.order_id = v_order.id
            AND r.kind = 'reversal'
            AND orig.id = r.reverses_movement_id;
        END IF;
    END LOOP;

    -- Отменяем каждый десятый заказ без карты.
    UPDATE orders
    SET status = 'cancelled'
    WHERE id % 10 = 0
      AND loyalty_card_id IS NULL;
END;
$$;

SELECT setval(pg_get_serial_sequence('positions', 'id'), (SELECT MAX(id) FROM positions));
SELECT setval(pg_get_serial_sequence('stores', 'id'), (SELECT MAX(id) FROM stores));
SELECT setval(pg_get_serial_sequence('menu', 'id'), (SELECT MAX(id) FROM menu));
SELECT setval(pg_get_serial_sequence('employees', 'id'), (SELECT MAX(id) FROM employees));
SELECT setval(pg_get_serial_sequence('shifts', 'id'), (SELECT MAX(id) FROM shifts));
SELECT setval(pg_get_serial_sequence('loyalty_cards', 'id'), (SELECT MAX(id) FROM loyalty_cards));
SELECT setval(pg_get_serial_sequence('orders', 'id'), (SELECT MAX(id) FROM orders));
SELECT setval(pg_get_serial_sequence('order_items', 'id'), (SELECT MAX(id) FROM order_items));
SELECT setval(pg_get_serial_sequence('bonus_movements', 'id'), (SELECT MAX(id) FROM bonus_movements));

COMMIT;