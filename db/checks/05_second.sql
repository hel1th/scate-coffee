SET application_name = 'spend_second';
SET statement_timeout = '30s';
DO $$
BEGIN
    PERFORM place_order(1,ARRAY[ROW(1,1)::order_item_input],1,80);
    RAISE EXCEPTION 'Double spend succeeded';
EXCEPTION WHEN SQLSTATE 'CF006' THEN
    RAISE NOTICE 'Session 2 refused: CF006, insufficient points';
END $$;
DO $$
BEGIN
    IF loyalty_available_balance(1) <> 20 OR (SELECT count(*) FROM bonus_movements WHERE kind='spend') <> 1
        OR (SELECT count(*) FROM orders) <> 2 OR (SELECT count(*) FROM order_items) <> 2
        THEN RAISE EXCEPTION 'Unexpected final state'; END IF;
END $$;
SELECT loyalty_available_balance(1) AS final_balance;
