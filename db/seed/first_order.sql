BEGIN;

INSERT INTO stores (address, start_time, end_time, supervisor_id) 
VALUES ('ул. Ленина, д. 1', '08:00:00+03', '22:00:00+03', NULL);

INSERT INTO menu (name, description, nutrition_facts, price, is_available) VALUES 
('Раф классический', 'Классический', '120 ккал', 395.00, TRUE),
('Раф солёная карамель', 'Классический раф с добавлением сиропа солёная карамель', '150 ккал', 410.00, TRUE),
('Матча латте', 'Латте с добавлением порошка матча', '180 ккал', 430.00, FALSE),
('Круассан', 'Свежая выпечка', '350 ккал', 200.00, FALSE);

-- Заказ создаётся черновиком, позиции добавляются к нему,
-- и только потом он переводится в completed с указанием ordered_at
INSERT INTO orders (store_id, loyalty_card_id, status) 
VALUES (1, NULL, 'draft');

INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES 
(1, 1, 1, 395.00),
(1, 2, 1, 410.00);

UPDATE orders
SET status = 'completed', ordered_at = NOW()
WHERE id = 1;

COMMIT;

-- Пример заказа с подсчитанной суммой (805.00)
SELECT 
    o.id AS order_id,
    o.status,
    o.ordered_at,
    SUM(oi.quantity * oi.unit_price) AS total_sum
FROM orders o
JOIN order_items oi ON o.id = oi.order_id
WHERE o.id = 1
GROUP BY o.id, o.status, o.ordered_at;