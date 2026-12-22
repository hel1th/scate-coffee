BEGIN;
DO $$
DECLARE
    d check_data%ROWTYPE;
    sale bigint;
BEGIN
    SELECT * INTO STRICT d FROM check_data;
    SELECT id INTO STRICT sale FROM orders WHERE loyalty_card_id = d.card ORDER BY id LIMIT 1;
    BEGIN
        DELETE FROM loyalty_cards WHERE id = d.card;
        RAISE EXCEPTION 'База разрешила удалить карту с заказом.';
    EXCEPTION WHEN restrict_violation OR foreign_key_violation THEN
        RAISE NOTICE 'Ожидаемая ошибка — нельзя удалить карту, по которой есть заказ.';
    END;

    IF NOT EXISTS (SELECT FROM orders WHERE id = sale AND loyalty_card_id = d.card)
       OR loyalty_available_balance(d.card) IS DISTINCT FROM d.points THEN
        RAISE EXCEPTION 'После попытки удаления изменились заказ или баланс карты.';
    END IF;
END $$;
ROLLBACK;
