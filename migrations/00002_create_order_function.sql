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
    p_store_id BIGINT,
    p_items order_item_input[],
    p_loyalty_card_id BIGINT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id BIGINT;
    v_ordered_at TIMESTAMPTZ := now();
    v_store_start TIMETZ;
    v_store_end TIMETZ;
    v_item order_item_input;
    v_price NUMERIC(10, 2);
    v_available BOOLEAN;
    v_total NUMERIC := 0;
    v_points INTEGER;
BEGIN
    IF coalesce(cardinality(p_items), 0) = 0 THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Order must contain at least one item';
    END IF;

    -- Проверка режима работы точки
    SELECT start_time, end_time INTO v_store_start, v_store_end
    FROM stores WHERE id = p_store_id FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF001', MESSAGE = 'Store not found';
    END IF;
    IF NOT (v_ordered_at::timetz BETWEEN v_store_start AND v_store_end) THEN
        RAISE EXCEPTION USING ERRCODE = 'CF002', MESSAGE = 'Store is closed';
    END IF;

    IF p_loyalty_card_id IS NOT NULL THEN
        PERFORM 1 FROM loyalty_cards WHERE id = p_loyalty_card_id FOR KEY SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION USING ERRCODE = 'CF005', MESSAGE = 'Loyalty card not found';
        END IF;
    END IF;

    -- Создание заказа
    INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at)
    VALUES (p_store_id, p_loyalty_card_id, 'completed', v_ordered_at)
    RETURNING id INTO v_order_id;

    -- Добавление позиций и расчёт суммы
    FOREACH v_item IN ARRAY p_items LOOP
        IF v_item.menu_item_id IS NULL OR v_item.menu_item_id <= 0
            OR v_item.quantity IS NULL OR v_item.quantity <= 0 THEN
            RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid order item';
        END IF;
        -- Фиксируем цену на время расчёта
        SELECT price, is_available INTO v_price, v_available
        FROM menu WHERE id = v_item.menu_item_id FOR SHARE;
        IF NOT FOUND THEN
            RAISE EXCEPTION USING ERRCODE = 'CF003', MESSAGE = 'Menu item not found';
        END IF;
        IF NOT v_available THEN
            RAISE EXCEPTION USING ERRCODE = 'CF004', MESSAGE = 'Menu item is unavailable';
        END IF;

        INSERT INTO order_items (order_id, menu_item_id, quantity, unit_price)
        VALUES (v_order_id, v_item.menu_item_id, v_item.quantity, v_price);
        v_total := v_total + v_price * v_item.quantity;
    END LOOP;

    IF v_total * 100 > 9223372036854775807 THEN
        RAISE EXCEPTION USING ERRCODE = '22003', MESSAGE = 'Order total is out of range';
    END IF;

    -- Отложенное начисление бонусов
    IF p_loyalty_card_id IS NOT NULL THEN
        v_points := floor(v_total * 0.05)::INTEGER;
        IF v_points > 0 THEN
            INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at)
            VALUES (v_order_id, 'earn', v_points, v_ordered_at, v_ordered_at + INTERVAL '1 hour');
        END IF;
    END IF;

    RETURN v_order_id;
END;
$$;

COMMENT ON FUNCTION place_order(BIGINT, order_item_input[], BIGINT)
    IS 'Атомарное оформление заказа. Бонусы доступны через час.';

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP FUNCTION IF EXISTS place_order(BIGINT, order_item_input[], BIGINT);
DROP TYPE IF EXISTS order_item_input;

-- +goose StatementEnd
