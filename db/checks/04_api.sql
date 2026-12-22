BEGIN;
DO $$
DECLARE
    d check_data%ROWTYPE;
    missing bigint;
    sale bigint;
    before_rows bigint[];
    after_rows bigint[];
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    IF current_user <> 'coffee_api' THEN
        RAISE EXCEPTION 'Проверку прав нужно запускать от coffee_api.';
    END IF;
    -- Проверяем права без попытки очистить общий журнал.
    IF has_table_privilege('bonus_movements', 'INSERT,UPDATE,DELETE,TRUNCATE')
       OR has_any_column_privilege('bonus_movements', 'INSERT,UPDATE') THEN
        RAISE EXCEPTION 'У coffee_api есть права на прямую запись в журнал бонусов.';
    END IF;
    RAISE NOTICE 'Через coffee_api нельзя напрямую изменять или очищать журнал бонусов.';

    SELECT max(id) + 1 INTO missing FROM menu;
    SELECT ARRAY[(SELECT count(*) FROM orders), (SELECT count(*) FROM order_items),
                 (SELECT count(*) FROM bonus_movements)] INTO before_rows;
    BEGIN
        PERFORM place_order(d.shop, ARRAY[ROW(d.item,1),ROW(missing,1)]::order_item_input[], d.card, 0);
        RAISE EXCEPTION 'Оформлен заказ с отсутствующей позицией.';
    EXCEPTION WHEN SQLSTATE 'CF003' THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя оформить заказ с позицией, которой нет в меню.';
    END;
    SELECT ARRAY[(SELECT count(*) FROM orders), (SELECT count(*) FROM order_items),
                 (SELECT count(*) FROM bonus_movements)] INTO after_rows;
    IF after_rows IS DISTINCT FROM before_rows THEN
        RAISE EXCEPTION 'После ошибки в базе осталась часть заказа.';
    END IF;

    sale := place_order(d.shop, ARRAY[ROW(d.item,d.qty)::order_item_input], d.card, d.points);
    IF loyalty_available_balance(d.card) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'Списание не соответствует доступному балансу.';
    END IF;
    PERFORM cancel_order(sale);
    IF loyalty_available_balance(d.card) IS DISTINCT FROM d.points OR NOT EXISTS
        (SELECT FROM orders WHERE id = sale AND status = 'cancelled') THEN
        RAISE EXCEPTION 'Отмена заказа не восстановила баланс или статус.';
    END IF;
    UPDATE menu SET price = price WHERE id = d.item;
END $$;
ROLLBACK;
