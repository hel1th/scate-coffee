BEGIN;
DO $$
DECLARE
    oid_created bigint;
    stmt text;
BEGIN
    IF current_user <> 'coffee_api' THEN RAISE EXCEPTION 'Wrong role'; END IF;
    FOREACH stmt IN ARRAY ARRAY[
        'INSERT INTO bonus_movements(order_id,kind,points_delta,available_at) VALUES (1,''earn'',1,now())',
        'UPDATE bonus_movements SET points_delta=200 WHERE order_id=1',
        'DELETE FROM bonus_movements WHERE order_id=1',
        'TRUNCATE bonus_movements'
    ] LOOP
        BEGIN
            EXECUTE stmt;
            RAISE EXCEPTION 'Allowed: %', stmt;
        EXCEPTION WHEN insufficient_privilege THEN NULL;
        END;
    END LOOP;
    BEGIN
        -- Первая позиция уже добавлена, вторая отсутствует в меню.
        PERFORM place_order(1, ARRAY[ROW(1,1),ROW(999,1)]::order_item_input[],1,0);
        RAISE EXCEPTION 'Invalid order accepted';
    EXCEPTION WHEN SQLSTATE 'CF003' THEN NULL;
    END;
    IF (SELECT count(*) FROM orders) <> 1 OR (SELECT count(*) FROM order_items) <> 1
        OR (SELECT count(*) FROM bonus_movements) <> 1 THEN RAISE EXCEPTION 'Partial order'; END IF;
    RAISE NOTICE 'Rollback OK: 0 new orders, 0 new items, 0 new movements';
    oid_created := place_order(1,ARRAY[ROW(1,1)::order_item_input],1,80);
    IF loyalty_available_balance(1) <> 20 THEN RAISE EXCEPTION 'Spend failed'; END IF;
    PERFORM cancel_order(oid_created);
    IF loyalty_available_balance(1) <> 100 OR NOT EXISTS (SELECT FROM orders WHERE id=oid_created AND status='cancelled')
        THEN RAISE EXCEPTION 'Cancellation failed'; END IF;
    UPDATE menu SET price=80 WHERE id=1;
    RAISE NOTICE 'coffee_api OK: journal protected, order cancelled, 100 points restored';
END $$;
ROLLBACK;
