-- Запуск от владельца на тестовой БД после 00011. Начальные ID не важны.
-- В конце записи откатываются. Как обычно, значения последовательностей не откатываются.
\set ON_ERROR_STOP on
BEGIN;
DO $$
DECLARE
    tag text := 'test-' || txid_current();
    shop bigint;
    job bigint;
    worker bigint;
    item bigint;
    extra_item bigint;
    sale bigint;
    t timestamptz := '2020-01-03 09:00+03';
    phase text;
BEGIN
    INSERT INTO stores(address, start_time, end_time) VALUES (tag, '00:00+00', '24:00+00') RETURNING id INTO shop;
    INSERT INTO positions(name, current_rate) VALUES (tag, 350) RETURNING id INTO job;
    INSERT INTO employees(full_name, position_id, hiring_day) VALUES (tag, job, '2020-01-01') RETURNING id INTO worker;
    PERFORM register_shift(shop, worker, t, t + interval '8 hours');
    BEGIN
        PERFORM register_shift(shop, (SELECT max(id)+1 FROM employees), t, t + interval '1 hour');
        RAISE EXCEPTION 'Unknown employee accepted';
    EXCEPTION WHEN SQLSTATE 'CF013' THEN NULL;
    END;
    BEGIN
        UPDATE employees SET hiring_day = '2020-01-04' WHERE id = worker;
        RAISE EXCEPTION 'Existing shift before hiring accepted';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN NULL;
    END;
    BEGIN
        UPDATE employees SET dismissal_date = '2020-01-02' WHERE id = worker;
        RAISE EXCEPTION 'Existing shift after dismissal accepted';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN NULL;
    END;
    UPDATE employees SET dismissal_date = '2020-01-03' WHERE id = worker;
    RAISE NOTICE 'OK CF013, CF017, inclusive dismissal date';

    INSERT INTO menu(name, price) VALUES (tag, 250) RETURNING id INTO item;
    INSERT INTO menu(name, price) VALUES (tag || '-extra', 350) RETURNING id INTO extra_item;
    BEGIN
        INSERT INTO orders(store_id, status) VALUES (shop, 'completed');
        RAISE EXCEPTION 'Direct completed order accepted';
    EXCEPTION WHEN SQLSTATE 'CF015' THEN NULL;
    END;
    INSERT INTO orders(store_id, status) VALUES (shop, 'draft') RETURNING id INTO sale;
    BEGIN
        UPDATE orders SET status = 'completed', ordered_at = now() WHERE id = sale;
        RAISE EXCEPTION 'Empty order accepted';
    EXCEPTION WHEN SQLSTATE 'CF015' THEN NULL;
    END;
    INSERT INTO order_items(order_id, menu_item_id, quantity, unit_price) VALUES (sale, item, 1, 250);
    UPDATE orders SET status = 'completed', ordered_at = now() WHERE id = sale;
    UPDATE menu SET price = 300 WHERE id = item;

    FOREACH phase IN ARRAY ARRAY['completed', 'cancelled'] LOOP
        IF phase = 'cancelled' THEN PERFORM cancel_order(sale); END IF;
        IF (SELECT status FROM orders WHERE id = sale) IS DISTINCT FROM phase THEN
            RAISE EXCEPTION 'Missing status %', phase;
        END IF;
        BEGIN
            INSERT INTO order_items(order_id, menu_item_id, quantity, unit_price) VALUES (sale, extra_item, 1, 350);
            RAISE EXCEPTION 'INSERT accepted for %', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            UPDATE order_items SET unit_price = 1, quantity = 2 WHERE order_id = sale;
            RAISE EXCEPTION 'UPDATE accepted for %', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            DELETE FROM order_items WHERE order_id = sale;
            RAISE EXCEPTION 'DELETE accepted for %', phase;
        EXCEPTION WHEN SQLSTATE 'CF014' THEN NULL;
        END;
        BEGIN
            UPDATE orders SET status = 'draft' WHERE id = sale;
            RAISE EXCEPTION 'Return to draft accepted for %', phase;
        EXCEPTION WHEN SQLSTATE 'CF016' THEN NULL;
        END;
        IF (SELECT count(*) FROM order_items WHERE order_id = sale) <> 1
            OR NOT EXISTS (SELECT FROM order_items WHERE order_id = sale AND unit_price = 250 AND quantity = 1)
        THEN RAISE EXCEPTION 'Sale history changed'; END IF;
        RAISE NOTICE 'OK % — all item changes and return to draft rejected', phase;
    END LOOP;

    IF NOT EXISTS (SELECT FROM audit_log WHERE entity_name = 'menu' AND entity_id = item AND operation = 'UPDATE'
        AND (old_data->>'price')::numeric = 250 AND (new_data->>'price')::numeric = 300 AND database_user = session_user)
        OR NOT EXISTS (SELECT FROM audit_log WHERE entity_name = 'orders' AND entity_id = sale AND operation = 'UPDATE'
        AND old_data->>'status' = 'completed' AND new_data->>'status' = 'cancelled' AND database_user = session_user)
    THEN RAISE EXCEPTION 'Audit missing or incorrect'; END IF;
    RAISE NOTICE 'OK empty order rejected, price history preserved, audit for menu and orders';
END $$;
ROLLBACK;
