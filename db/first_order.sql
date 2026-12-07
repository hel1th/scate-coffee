INSERT INTO stores (address, start_time, end_time, supervisor_id) 
VALUES ('ул. Ленина, д. 1', '08:00:00+03', '22:00:00+03', NULL);

INSERT INTO menu (name, description, nutrition_facts, price, is_available) VALUES 
('Раф классический', 'Классический', '120 ккал', 395.00, TRUE),
('Раф солёная карамель', 'Классический раф с добавлением сиропа солёная карамель', '150 ккал', 410.00, TRUE),
('Матча латте', 'Латте с добавлением порошка матча', '180 ккал', 430.00, FALSE),
('Круассан', 'Свежая выпечка', '350 ккал', 200.00, FALSE);

INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at) 
VALUES (1, NULL, 'completed', NOW());

INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES 
(1, 1, 1, 395.00),
(1, 2, 1, 410.00);

-- Пример заказа с подсчитанной суммой (805.00)
SELECT 
    o.id AS order_id,
    o.ordered_at,
    SUM(oi.quantity * oi.unit_price) AS total_sum
FROM orders o
JOIN order_items oi ON o.id = oi.order_id
WHERE o.id = 1
GROUP BY o.id, o.ordered_at;