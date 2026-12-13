TRUNCATE TABLE audit_log, bonus_movements, order_items, orders, loyalty_cards, menu, shifts, stores, employees, positions RESTART IDENTITY CASCADE;

INSERT INTO stores (address, start_time, end_time, supervisor_id) VALUES 
('ул. Ленина д. 42', '08:00+03', '22:00+03', NULL),
('ул. Саратовская д. 64', '10:00+03', '22:00+03', NULL);

INSERT INTO menu (name, description, nutrition_facts, price, is_available) VALUES 
('Капучино', 'Классический', '120 ккал', 250.00, TRUE),
('Раф лавандовый', 'С добавлением лавандового сиропа', '150 ккал', 350.00, TRUE),
('Круассан', 'Слоеный', '350 ккал', 180.00, TRUE),
('Матча', 'Миллениальская', '100 ккал', 210.00, TRUE); -- без продаж

INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at) VALUES 
(1, NULL, 'completed', NOW() - INTERVAL '14 days'),
(2, NULL, 'completed', NOW() - INTERVAL '15 days');

-- Позиции (Точка 1: 1 Капучино + 1 Круассан = 430; Точка 2: 2 Рафа = 700)
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES 
(1, 1, 1, 250.00), (1, 3, 1, 180.00),
(2, 2, 2, 350.00);

INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at) VALUES 
(1, NULL, 'completed', NOW() - INTERVAL '8 days'),
(2, NULL, 'completed', NOW() - INTERVAL '7 days');

-- Позиции (Точка 1: 2 Капучино = 500; Точка 2: 1 Раф + 1 Капучино = 600)
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES 
(3, 1, 2, 250.00),
(4, 1, 1, 250.00), (4, 2, 1, 350.00);

INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at) VALUES 
(1, NULL, 'completed', NOW() - INTERVAL '2 days'),
(1, NULL, 'completed', NOW() - INTERVAL '1 day'),
(1, NULL, 'completed', NOW()),
(1, NULL, 'cancelled', NOW()),
(2, NULL, 'completed', NOW());

INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES 
-- Заказ 5 (Точка 1): 2 Капучино + 1 Круассан = 680
(5, 1, 2, 250.00), (5, 3, 1, 180.00),
-- Заказ 6 (Точка 1): 1 Раф = 350
(6, 2, 1, 350.00),
-- Заказ 7 (Точка 1): 3 Капучино = 750
(7, 1, 3, 250.00),
-- Заказ 8 (Отмененный): 1 Раф = 350
(8, 2, 1, 350.00),
-- Заказ 9 (Точка 2): 1 Раф + 2 Круассана = 710
(9, 2, 1, 350.00), (9, 3, 2, 180.00);