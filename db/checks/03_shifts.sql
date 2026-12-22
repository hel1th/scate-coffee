BEGIN;
DO $$
DECLARE
    d check_data%ROWTYPE;
    other_shop bigint;
    worker bigint;
    t timestamptz := '2020-01-03 00:00+03';
    failed_constraint text;
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    SELECT id INTO STRICT other_shop FROM stores WHERE id <> d.shop ORDER BY id LIMIT 1;
    -- Для граничных дат нужен сотрудник без чужих смен. Запись откатится вместе со сменами.
    INSERT INTO employees(full_name, position_id, hiring_day, dismissal_date)
    SELECT 'Проверка смен', id, '2020-01-03', '2020-01-31' FROM positions ORDER BY id LIMIT 1
    RETURNING id INTO STRICT worker;

    PERFORM register_shift(d.shop, worker, t, t + interval '24 hours');
    PERFORM register_shift(other_shop, worker, t + interval '24 hours', t + interval '25 hours');
    BEGIN
        PERFORM register_shift(other_shop, worker, t, t + interval '1 hour');
        RAISE EXCEPTION 'База разрешила пересечение смен.';
    EXCEPTION WHEN SQLSTATE 'CF012' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя назначить две смены на одно время, даже в разных точках.';
    END;
    BEGIN
        PERFORM register_shift(d.shop, worker, t + interval '48 hours', t + interval '72 hours 1 second');
        RAISE EXCEPTION 'База разрешила смену длиннее 24 часов.';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS failed_constraint = CONSTRAINT_NAME;
        IF failed_constraint IS DISTINCT FROM 'chk_shift_24h' THEN RAISE; END IF;
        RAISE NOTICE 'Ожидаемая ошибка — нельзя назначить смену дольше 24 часов.';
    END;
    BEGIN
        PERFORM register_shift(d.shop, worker, t - interval '1 hour', t);
        RAISE EXCEPTION 'База разрешила смену до приёма на работу.';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя назначить смену до приёма на работу.';
    END;
    BEGIN
        PERFORM register_shift(d.shop, worker, '2020-01-31 23:00+03', '2020-02-01 00:01+03');
        RAISE EXCEPTION 'База разрешила продолжить смену после увольнения.';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя продолжать смену после дня увольнения.';
    END;
    BEGIN
        PERFORM register_shift(d.shop, (SELECT max(id) + 1 FROM employees), t, t + interval '8 hours');
        RAISE EXCEPTION 'Смена создана для несуществующего сотрудника.';
    EXCEPTION WHEN SQLSTATE 'CF013' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя создать смену для несуществующего сотрудника.';
    END;
    BEGIN
        UPDATE employees SET hiring_day = '2020-01-04' WHERE id = worker;
        RAISE EXCEPTION 'База разрешила приём на работу после первой смены.';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя указать дату приёма позже первой смены.';
    END;
    BEGIN
        UPDATE employees SET dismissal_date = '2020-01-03' WHERE id = worker;
        RAISE EXCEPTION 'База разрешила увольнение до последней смены.';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя указать дату увольнения раньше последней смены.';
    END;
    -- Последняя смена приходится на день увольнения, это допустимо.
    UPDATE employees SET dismissal_date = '2020-01-04' WHERE id = worker;
END $$;
ROLLBACK;
