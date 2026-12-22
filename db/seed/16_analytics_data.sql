BEGIN;

-- Новая точка, чтобы не ломать проверки #11 по store 1 и 2
INSERT INTO stores (id, address, start_time, end_time, supervisor_id)
OVERRIDING SYSTEM VALUE VALUES
(3, 'ул. Отдыха д. 1', '00:00+03', '23:59+03', NULL);

INSERT INTO positions (id, name, current_rate)
OVERRIDING SYSTEM VALUE VALUES
(1, 'Бариста', 350.00),
(2, 'Старший бариста', 450.00),
(3, 'Управляющий', 700.00);

INSERT INTO employees (id, full_name, position_id, hiring_day, dismissal_date)
OVERRIDING SYSTEM VALUE VALUES
(1, 'Иванов Иван', 1, '2026-01-10', NULL),
(2, 'Шульц Ксения', 2, '2025-12-01', NULL),
(3, 'Сидоров Петр', 1, '2026-02-15', '2026-06-30'),
(4, 'Шнайдер Дарья', 3, '2025-11-01', '2026-08-31'),
(5, 'Шварц Евгений', 1, '2026-03-01', '2026-09-15'),
(6, 'Васильева Елена', 2, '2026-04-01', '2026-10-31'),
(7, 'Николай Лисицкий', 1, '2026-01-15', '2026-05-20'),
(8, 'Алексей Квашонкин', 1, '2026-01-01', NULL);

INSERT INTO shifts (store_id, employee_id, start_time, end_time)
SELECT
    CASE WHEN e.id IN (1,3,5) THEN 1 ELSE 2 END,
    e.id,
    (d::date + TIME '09:00') AT TIME ZONE 'Europe/Moscow',
    (d::date + TIME '17:00') AT TIME ZONE 'Europe/Moscow'
FROM employees e
CROSS JOIN LATERAL generate_series(
    e.hiring_day::timestamp,
    LEAST(COALESCE(e.dismissal_date, DATE '2026-12-15'), DATE '2026-12-15')::timestamp,
    INTERVAL '3 days'
) AS d
WHERE e.id <= 6;

INSERT INTO shifts (store_id, employee_id, start_time, end_time)
SELECT
    3,
    7,
    (d::date + TIME '09:00') AT TIME ZONE 'Europe/Moscow',
    (d::date + TIME '17:00') AT TIME ZONE 'Europe/Moscow'
FROM generate_series(
    '2026-01-15'::timestamp,
    '2026-05-20'::timestamp,
    INTERVAL '3 days'
) AS d;

INSERT INTO loyalty_cards (id, card_number, holder_name, birth_date)
OVERRIDING SYSTEM VALUE VALUES
(1, '1111-2222', 'Иванов Иван', '1967-01-01'),
(2, '3333-4444', 'Петрова Анна', '1999-05-05'),
(3, '5555-6666', 'Антыгин Владимир', '2006-03-17'),
(4, '7777-8888', 'Телепнева Арина', NULL),
(5, '9999-0000', 'Миронова Ольга', '2006-08-24');

INSERT INTO orders (id, store_id, loyalty_card_id, status)
OVERRIDING SYSTEM VALUE VALUES
(10, 3, 1, 'draft'),
(11, 3, 1, 'draft'),
(12, 3, 1, 'draft'),
(13, 3, 1, 'draft'),
(14, 3, 1, 'draft'),
(15, 3, 1, 'draft'),
(16, 3, 2, 'draft'),
(17, 3, 2, 'draft'),
(18, 3, 2, 'draft'),
(19, 3, 3, 'draft'),
(20, 3, 4, 'draft'),
(21, 3, 4, 'draft'),
(22, 3, 5, 'draft'),
(23, 3, 1, 'draft');

INSERT INTO order_items (id, order_id, menu_item_id, quantity, unit_price)
OVERRIDING SYSTEM VALUE VALUES
(14, 10, 1, 2, 250.00),
(15, 10, 2, 1, 350.00),
(16, 11, 1, 1, 250.00),
(17, 11, 3, 2, 180.00),
(18, 12, 2, 2, 350.00),
(19, 13, 1, 3, 250.00),
(20, 14, 4, 1, 210.00),
(21, 15, 3, 1, 180.00),
(22, 16, 1, 1, 250.00),
(23, 16, 2, 1, 350.00),
(24, 17, 3, 2, 180.00),
(25, 18, 1, 2, 250.00),
(26, 19, 1, 1, 250.00),
(27, 20, 1, 1, 250.00),
(28, 20, 4, 1, 210.00),
(29, 21, 3, 1, 180.00),
(30, 22, 2, 1, 350.00),
(31, 23, 2, 1, 350.00);

UPDATE orders SET status = 'completed', ordered_at = '2026-12-10 12:00:00+03' WHERE id = 10;
UPDATE orders SET status = 'completed', ordered_at = '2026-11-20 12:00:00+03' WHERE id = 11;
UPDATE orders SET status = 'completed', ordered_at = '2026-10-15 12:00:00+03' WHERE id = 12;
UPDATE orders SET status = 'completed', ordered_at = '2026-09-10 12:00:00+03' WHERE id = 13;
UPDATE orders SET status = 'completed', ordered_at = '2026-08-05 12:00:00+03' WHERE id = 14;
UPDATE orders SET status = 'completed', ordered_at = '2026-07-01 12:00:00+03' WHERE id = 15;
UPDATE orders SET status = 'completed', ordered_at = '2026-11-15 12:00:00+03' WHERE id = 16;
UPDATE orders SET status = 'completed', ordered_at = '2026-09-20 12:00:00+03' WHERE id = 17;
UPDATE orders SET status = 'completed', ordered_at = '2026-06-10 12:00:00+03' WHERE id = 18;
UPDATE orders SET status = 'completed', ordered_at = '2026-02-01 12:00:00+03' WHERE id = 19;
UPDATE orders SET status = 'completed', ordered_at = '2026-10-01 12:00:00+03' WHERE id = 20;
UPDATE orders SET status = 'completed', ordered_at = '2026-08-01 12:00:00+03' WHERE id = 21;
UPDATE orders SET status = 'completed', ordered_at = '2026-03-01 12:00:00+03' WHERE id = 22;

-- Заказ 23 сначала completed, потом отменяется через cancel_order
UPDATE orders SET status = 'completed', ordered_at = '2025-05-01 12:00:00+03' WHERE id = 23;

-- Движения (order 12: spend -20, earn 34 = floor((700-20)*0.05))
INSERT INTO bonus_movements (id, order_id, kind, points_delta, created_at, available_at, reverses_movement_id)
OVERRIDING SYSTEM VALUE VALUES
(1, 10, 'earn', 42, '2026-12-10 12:00:00+03', '2026-12-10 13:00:00+03', NULL),
(2, 11, 'earn', 30, '2026-11-20 12:00:00+03', '2026-11-20 13:00:00+03', NULL),
(3, 12, 'spend', -20, '2026-10-15 12:00:00+03', '2026-10-15 12:00:00+03', NULL),
(4, 12, 'earn', 34, '2026-10-15 12:00:00+03', '2026-10-15 13:00:00+03', NULL),
(5, 13, 'earn', 37, '2026-09-10 12:00:00+03', '2026-09-10 13:00:00+03', NULL),
(7, 16, 'earn', 30, '2026-11-15 12:00:00+03', '2026-11-15 13:00:00+03', NULL),
(8, 17, 'earn', 18, '2026-09-20 12:00:00+03', '2026-09-20 13:00:00+03', NULL),
(9, 19, 'earn', 12, '2026-02-01 12:00:00+03', '2026-02-01 13:00:00+03', NULL),
(10, 23, 'earn', 17, '2025-05-01 12:00:00+03', '2025-05-01 13:00:00+03', NULL);

-- setval для bonus_movements до cancel_order: следующий nextval = 11
SELECT setval(pg_get_serial_sequence('bonus_movements', 'id'), (SELECT MAX(id) FROM bonus_movements));

-- Отмена заказа 23 через реальную функцию: создаёт reversal -17 и ставит status = cancelled
SELECT cancel_order(23);

-- Фиксируем дату отмены для воспроизводимости контрольных данных.
UPDATE bonus_movements r
SET
    created_at = '2026-12-11 12:00:00+03'::timestamptz,
    available_at = GREATEST(
        '2026-12-11 12:00:00+03'::timestamptz,
        orig.available_at
    )
FROM bonus_movements orig
WHERE r.order_id = 23
  AND r.kind = 'reversal'
  AND orig.id = r.reverses_movement_id;

-- Недостающие начисления за заказы с картами лояльности.
INSERT INTO bonus_movements (
    id,
    order_id,
    kind,
    points_delta,
    created_at,
    available_at,
    reverses_movement_id
)
OVERRIDING SYSTEM VALUE
SELECT
    b.id,
    o.id,
    'earn',
    b.points,
    o.ordered_at,
    o.ordered_at + INTERVAL '1 hour',
    NULL
FROM (
    VALUES
        (12, 14, 10),
        (13, 15, 9),
        (14, 18, 25),
        (15, 20, 23),
        (16, 21, 9),
        (17, 22, 17)
) AS b(id, order_id, points)
JOIN orders o ON o.id = b.order_id;

SELECT setval(pg_get_serial_sequence('stores', 'id'), (SELECT MAX(id) FROM stores));
SELECT setval(pg_get_serial_sequence('positions', 'id'), (SELECT MAX(id) FROM positions));
SELECT setval(pg_get_serial_sequence('employees', 'id'), (SELECT MAX(id) FROM employees));
SELECT setval(pg_get_serial_sequence('loyalty_cards', 'id'), (SELECT MAX(id) FROM loyalty_cards));
SELECT setval(pg_get_serial_sequence('orders', 'id'), (SELECT MAX(id) FROM orders));
SELECT setval(pg_get_serial_sequence('order_items', 'id'), (SELECT MAX(id) FROM order_items));
SELECT setval(pg_get_serial_sequence('bonus_movements', 'id'), (SELECT MAX(id) FROM bonus_movements));
SELECT setval(pg_get_serial_sequence('shifts', 'id'), (SELECT MAX(id) FROM shifts));

COMMIT;