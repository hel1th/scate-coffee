BEGIN;
SET LOCAL statement_timeout = '12s';
DO $$
DECLARE
    d check_data%ROWTYPE;
    tag text := current_setting('checks.run');
    items order_item_input[];
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    items := ARRAY[ROW(d.item,d.qty)::order_item_input];
    PERFORM set_config('application_name', 'second-' || tag, true);
    LOOP
        PERFORM pg_stat_clear_snapshot();
        EXIT WHEN EXISTS (SELECT FROM pg_stat_activity WHERE datname = current_database() AND application_name = 'first-' || tag);
        PERFORM pg_sleep(0.05);
    END LOOP;

    -- После ROLLBACK первого подключения исходные баллы снова доступны.
    PERFORM place_order(d.shop, items, d.card, d.points);
    IF loyalty_available_balance(d.card) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'После освобождения карты списание прошло некорректно.';
    END IF;
    BEGIN
        PERFORM place_order(d.shop, items, d.card, d.points);
        RAISE EXCEPTION 'База разрешила повторно списать те же баллы.';
    EXCEPTION WHEN SQLSTATE 'CF006' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя повторно списать уже потраченные баллы.';
    END;
END $$;
ROLLBACK;

DO $$
DECLARE
    d check_data%ROWTYPE;
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    IF loyalty_available_balance(d.card) IS DISTINCT FROM d.points THEN
        RAISE EXCEPTION 'Баланс после проверки отличается от исходного.';
    END IF;
END $$;
