BEGIN;
SET LOCAL statement_timeout = '10s';
DO $$
DECLARE
    d check_data%ROWTYPE;
    tag text := current_setting('checks.run');
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    PERFORM place_order(d.shop, ARRAY[ROW(d.item,d.qty)::order_item_input], d.card, d.points);
    IF loyalty_available_balance(d.card) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'Первое списание не обнулило доступный баланс.';
    END IF;
    PERFORM set_config('application_name', 'first-' || tag, true);
    LOOP
        PERFORM pg_stat_clear_snapshot();
        EXIT WHEN EXISTS (SELECT FROM pg_stat_activity WHERE datname = current_database() AND application_name = 'second-' || tag
            AND pg_backend_pid() = ANY(pg_blocking_pids(pid)));
        PERFORM pg_sleep(0.05);
    END LOOP;
    RAISE NOTICE 'Второе подключение ждёт освобождения карты. Первое списание откатывается.';
END $$;
ROLLBACK;
