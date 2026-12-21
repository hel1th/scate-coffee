INSERT INTO stores(address,start_time,end_time) VALUES ('A','00:00+00','24:00+00'),('B','00:00+00','24:00+00');
INSERT INTO menu(name,price) VALUES ('Coffee',80);
INSERT INTO loyalty_cards(card_number,holder_name) VALUES ('100','Demo');
-- На версии 4 создаём заказ на 2000 и делаем его 100 баллов доступными сразу.
SELECT place_order(1, ARRAY[ROW(1,25)::order_item_input], 1, 0);
UPDATE bonus_movements SET available_at = now() WHERE kind = 'earn';
DO $$
BEGIN
    IF loyalty_available_balance(1) <> 100 OR NOT EXISTS
        (SELECT FROM pg_constraint WHERE conrelid='orders'::regclass AND conname='orders_loyalty_card_id_fkey' AND confdeltype='n')
    THEN RAISE EXCEPTION 'Expected v4 and 100 points'; END IF;
END $$;
