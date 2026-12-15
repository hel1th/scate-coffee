BEGIN;

INSERT INTO stores (address, start_time, end_time, supervisor_id) VALUES
('ул. Ленина д. 42', '08:00+03', '22:00+03', NULL),
('ул. Саратовская д. 64', '10:00+03', '22:00+03', NULL);

INSERT INTO menu (name, description, nutrition_facts, price, is_available) VALUES
('Капучино', 'Классический', '150 ккал', 250.00, TRUE),
('Раф лавандовый', 'С добавлением лавандового сиропа', '350 ккал', 350.00, TRUE),
('Круассан', 'Слоеный', '350 ккал', 180.00, TRUE),
('Матча', 'Миллениальская', '100 ккал', 210.00, TRUE);

-- Заказ 1: Точка 1, 2026-11-25, 1 Капучино + 1 Круассан = 430
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(1, 1, 1, 250.00), (1, 3, 1, 180.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-11-25 12:00:00+03' WHERE id = 1;

-- Заказ 2: Точка 2, 2026-11-24, 2 Рафа = 700
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (2, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(2, 2, 2, 350.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-11-24 12:00:00+03' WHERE id = 2;

-- Заказ 3: Точка 1, 2026-12-02, 2 Капучино = 500
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(3, 1, 2, 250.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-02 12:00:00+03' WHERE id = 3;

-- Заказ 4: Точка 2, 2026-12-03, 1 Капучино + 1 Раф = 600
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (2, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(4, 1, 1, 250.00), (4, 2, 1, 350.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-03 12:00:00+03' WHERE id = 4;

-- Заказ 5: Точка 1, 2026-12-08, 2 Капучино + 1 Круассан = 680
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(5, 1, 2, 250.00), (5, 3, 1, 180.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-08 12:00:00+03' WHERE id = 5;

-- Заказ 6: Точка 1, 2026-12-09, 1 Раф = 350
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(6, 2, 1, 350.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-09 12:00:00+03' WHERE id = 6;

-- Заказ 7: Точка 1, 2026-12-10, 3 Капучино = 750
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(7, 1, 3, 250.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-10 12:00:00+03' WHERE id = 7;

-- Заказ 8: Точка 1, 2026-12-10, 1 Раф = 350, затем отмена через cancel_order
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (1, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(8, 2, 1, 350.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-10 13:00:00+03' WHERE id = 8;
SELECT cancel_order(8);

-- Заказ 9: Точка 2, 2026-12-10, 1 Раф + 2 Круассана = 710
INSERT INTO orders (store_id, loyalty_card_id, status) VALUES (2, NULL, 'draft');
INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price) VALUES
(9, 2, 1, 350.00), (9, 3, 2, 180.00);
UPDATE orders SET status = 'completed', ordered_at = '2026-12-10 14:00:00+03' WHERE id = 9;

COMMIT;