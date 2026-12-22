BEGIN;
DO $$
DECLARE
    d check_data%ROWTYPE;
    extra_item bigint;
    sale bigint;
    phase text;
    old_price numeric;
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    SELECT price INTO STRICT old_price FROM menu WHERE id = d.item FOR UPDATE;
    SELECT id INTO STRICT extra_item FROM menu WHERE id <> d.item ORDER BY id LIMIT 1;
    BEGIN
        INSERT INTO orders(store_id, status) VALUES (d.shop, 'completed');
        RAISE EXCEPTION 'База разрешила создать заказ сразу в статусе completed.';
    EXCEPTION WHEN SQLSTATE 'CF015' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя создать заказ сразу в статусе completed.';
    END;
    INSERT INTO orders(store_id, status) VALUES (d.shop, 'draft') RETURNING id INTO sale;
    BEGIN
        UPDATE orders SET status = 'completed', ordered_at = now() WHERE id = sale;
        RAISE EXCEPTION 'База разрешила оформить пустой заказ.';
    EXCEPTION WHEN SQLSTATE 'CF015' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя оформить заказ без позиций.';
    END;
    INSERT INTO order_items(order_id, menu_item_id, quantity, unit_price) VALUES (sale, d.item, 1, old_price);
    UPDATE orders SET status = 'completed', ordered_at = now() WHERE id = sale;
    UPDATE menu SET price = old_price - 0.01 WHERE id = d.item;

    FOREACH phase IN ARRAY ARRAY['completed', 'cancelled'] LOOP
        IF phase = 'cancelled' THEN PERFORM cancel_order(sale); END IF;
        IF (SELECT status FROM orders WHERE id = sale) IS DISTINCT FROM phase THEN
            RAISE EXCEPTION 'Ожидался статус заказа %.', phase;
        END IF;
        BEGIN
            INSERT INTO order_items(order_id, menu_item_id, quantity, unit_price) VALUES (sale, extra_item, 1, old_price);
            RAISE EXCEPTION 'База разрешила INSERT для заказа в статусе %.', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            UPDATE order_items SET unit_price = 1, quantity = 2 WHERE order_id = sale;
            RAISE EXCEPTION 'База разрешила UPDATE для заказа в статусе %.', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            DELETE FROM order_items WHERE order_id = sale;
            RAISE EXCEPTION 'База разрешила DELETE для заказа в статусе %.', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            UPDATE orders SET status = 'draft' WHERE id = sale;
            RAISE EXCEPTION 'База разрешила вернуть заказ из % в черновик.', phase;
        EXCEPTION WHEN SQLSTATE 'CF016' THEN NULL;
        END;
        IF (SELECT count(*) FROM order_items WHERE order_id = sale) <> 1
            OR NOT EXISTS (SELECT FROM order_items WHERE order_id = sale AND unit_price = old_price AND quantity = 1)
        THEN RAISE EXCEPTION 'Изменилась цена или состав оформленного заказа.'; END IF;
        RAISE NOTICE 'Ожидаемая ошибка — нельзя менять позиции и цены % заказа или возвращать его в черновик.',
            CASE phase WHEN 'completed' THEN 'оформленного' ELSE 'отменённого' END;
    END LOOP;

    IF NOT EXISTS (SELECT FROM audit_log WHERE entity_name = 'menu' AND entity_id = d.item AND operation = 'UPDATE'
        AND (old_data->>'price')::numeric = old_price AND (new_data->>'price')::numeric = old_price - 0.01
        AND changed_at = now() AND database_user = session_user)
        OR NOT EXISTS (SELECT FROM audit_log WHERE entity_name = 'orders' AND entity_id = sale AND operation = 'UPDATE'
        AND old_data->>'status' = 'completed' AND new_data->>'status' = 'cancelled' AND database_user = session_user)
    THEN RAISE EXCEPTION 'Не найдены корректные записи об изменении цены или отмене заказа в аудите.'; END IF;
END $$;
ROLLBACK;
