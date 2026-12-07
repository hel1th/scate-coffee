-- +goose Up
-- +goose StatementBegin

-- Создаем тип только если его еще нет
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'order_item_input') THEN
        CREATE TYPE order_item_input AS (
            menu_item_id BIGINT,
            quantity     INTEGER
        );
    END IF;
END $$;

-- Функция атомарного оформления заказа
CREATE OR REPLACE FUNCTION place_order(
    p_store_id        BIGINT,
    p_items           order_item_input[],
    p_loyalty_card_id BIGINT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id      BIGINT;
    v_total         NUMERIC(10, 2) := 0;
    v_bonus_earned  INTEGER;
    v_current_price NUMERIC(10, 2);
BEGIN
    -- 1. Проверка режима работы магазина
    -- В твоей схеме поля start_time и end_time имеют тип TIMETZ
    IF NOT EXISTS (
        SELECT 1 FROM stores 
        WHERE id = p_store_id 
        AND now()::timetz BETWEEN start_time AND end_time
    ) THEN
        RAISE EXCEPTION 'Store is closed or does not exist';
    END IF;

    -- 2. Создание заказа
    INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at)
    VALUES (p_store_id, p_loyalty_card_id, 'completed', now())
    RETURNING id INTO v_order_id;

    -- 3. Добавление позиций и расчет суммы
    FOR i IN 1..array_length(p_items, 1) LOOP
        -- Блокируем строку меню, чтобы цена не изменилась во время расчета
        SELECT price INTO v_current_price
        FROM menu
        WHERE id = p_items[i].menu_item_id AND is_available = TRUE
        FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Item % is unavailable or does not exist', p_items[i].menu_item_id;
        END IF;

        INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price)
        VALUES (v_order_id, p_items[i].menu_item_id, p_items[i].quantity, v_current_price);

        v_total := v_total + v_current_price * p_items[i].quantity;
    END LOOP;

    -- 4. Начисление бонусов с отложенной доступностью
    IF p_loyalty_card_id IS NOT NULL AND v_total > 0 THEN
        v_bonus_earned := floor(v_total * 0.05)::INTEGER;
        
        IF v_bonus_earned > 0 THEN
            INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at)
            VALUES (
                v_order_id, 
                'earn', 
                v_bonus_earned, 
                NOW(), 
                NOW() + INTERVAL '1 hour'
            );
        END IF;
    END IF;

    RETURN v_order_id;
END;
$$;

COMMENT ON FUNCTION place_order(BIGINT, order_item_input[], BIGINT)
    IS 'Атомарное оформление заказа: создает заказ, позиции, начисляет бонусы (доступны через 1 час). Откатывает все при ошибке.';

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP FUNCTION IF EXISTS place_order(BIGINT, order_item_input[], BIGINT);
DROP TYPE IF EXISTS order_item_input;

-- +goose StatementEnd
