-- +goose Up
-- +goose StatementBegin

-- Состав и цены позиций можно менять только пока заказ в статусе draft
CREATE OR REPLACE FUNCTION order_items_guard()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id BIGINT;
    v_status   VARCHAR(20);
BEGIN
    FOR v_order_id IN
        SELECT DISTINCT x
        FROM unnest(ARRAY[
            CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN OLD.order_id END,
            CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN NEW.order_id END
        ]) AS x
        WHERE x IS NOT NULL
        ORDER BY x
    LOOP
        -- FOR SHARE: пока меняются позиции, статус заказа не может смениться параллельно
        SELECT status INTO v_status FROM orders WHERE id = v_order_id FOR SHARE;
        IF FOUND AND v_status IN ('completed', 'cancelled') THEN
            RAISE EXCEPTION USING ERRCODE = 'CF014',
                MESSAGE = format('Items of %s order %s cannot be modified', v_status, v_order_id);
        END IF;
    END LOOP;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_order_items_guard
BEFORE INSERT OR UPDATE OR DELETE ON order_items
FOR EACH ROW EXECUTE FUNCTION order_items_guard();

-- Допустимые переходы статусов и наличие позиций при оформлении
CREATE OR REPLACE FUNCTION orders_status_guard()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status = 'completed' THEN
            RAISE EXCEPTION USING ERRCODE = 'CF015',
                MESSAGE = 'Order must contain at least one item: create it as draft first';
        END IF;
        RETURN NEW;
    END IF;

    IF NEW.status IS DISTINCT FROM OLD.status THEN
        -- completed можно только отменить, из cancelled выхода нет
        IF OLD.status = 'cancelled' OR (OLD.status = 'completed' AND NEW.status <> 'cancelled') THEN
            RAISE EXCEPTION USING ERRCODE = 'CF016',
                MESSAGE = format('Invalid order status transition: %s -> %s', OLD.status, NEW.status);
        END IF;

        IF OLD.status = 'draft' AND NEW.status = 'completed' THEN
            -- Блокировка заказа: параллельное удаление последней позиции дождётся конца транзакции
            PERFORM 1 FROM orders WHERE id = OLD.id FOR UPDATE;
            IF NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = OLD.id) THEN
                RAISE EXCEPTION USING ERRCODE = 'CF015', MESSAGE = 'Order must contain at least one item';
            END IF;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_status_guard
BEFORE INSERT OR UPDATE ON orders
FOR EACH ROW EXECUTE FUNCTION orders_status_guard();

CREATE OR REPLACE FUNCTION place_order(
    p_store_id BIGINT,
    p_items order_item_input[],
    p_loyalty_card_id BIGINT DEFAULT NULL,
    p_spend_points INTEGER DEFAULT 0
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id BIGINT;
    v_ordered_at TIMESTAMPTZ;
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

    IF p_spend_points IS NULL OR p_spend_points < 0 THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid number of bonus points to spend';
    END IF;
    IF p_spend_points > 0 AND p_loyalty_card_id IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Bonus points can be spent only with a loyalty card';
    END IF;

    SELECT start_time, end_time INTO v_store_start, v_store_end
    FROM stores WHERE id = p_store_id FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF001', MESSAGE = 'Store not found';
    END IF;

    -- Блокировка карты до любых проверок баланса: параллельные операции по карте выстраиваются в очередь
    IF p_loyalty_card_id IS NOT NULL THEN
        PERFORM 1 FROM loyalty_cards WHERE id = p_loyalty_card_id FOR NO KEY UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION USING ERRCODE = 'CF005', MESSAGE = 'Loyalty card not found';
        END IF;
    END IF;

    -- Учитываем списания, завершившиеся за время ожидания блокировки
    v_ordered_at := clock_timestamp();
    IF NOT (v_ordered_at::timetz BETWEEN v_store_start AND v_store_end) THEN
        RAISE EXCEPTION USING ERRCODE = 'CF002', MESSAGE = 'Store is closed';
    END IF;

    -- 1. Заказ создаётся черновиком
    INSERT INTO orders (store_id, loyalty_card_id, status)
    VALUES (p_store_id, p_loyalty_card_id, 'draft')
    RETURNING id INTO v_order_id;

    -- 2. Позиции и сумма
    FOREACH v_item IN ARRAY p_items LOOP
        IF v_item.menu_item_id IS NULL OR v_item.menu_item_id <= 0
            OR v_item.quantity IS NULL OR v_item.quantity <= 0 THEN
            RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Invalid order item';
        END IF;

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

    -- 3. Списание бонусов
    IF p_spend_points > 0 THEN
        IF p_spend_points > floor(v_total) THEN
            RAISE EXCEPTION USING ERRCODE = 'CF011', MESSAGE = 'Bonus points exceed order total';
        END IF;
        IF loyalty_available_balance(p_loyalty_card_id, v_ordered_at) < p_spend_points THEN
            RAISE EXCEPTION USING ERRCODE = 'CF006', MESSAGE = 'Insufficient bonus points';
        END IF;

        INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at)
        VALUES (v_order_id, 'spend', -p_spend_points, v_ordered_at, v_ordered_at);
    END IF;

    -- 4. Отложенное начисление: 5% от суммы, оплаченной деньгами
    IF p_loyalty_card_id IS NOT NULL THEN
        v_points := floor((v_total - p_spend_points) * 0.05)::INTEGER;
        IF v_points > 0 THEN
            INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at)
            VALUES (v_order_id, 'earn', v_points, v_ordered_at, v_ordered_at + INTERVAL '1 hour');
        END IF;
    END IF;

    -- 5. Оформление заказа
    UPDATE orders
    SET status = 'completed', ordered_at = v_ordered_at
    WHERE id = v_order_id;

    RETURN v_order_id;
END;
$$;

COMMENT ON FUNCTION place_order(BIGINT, order_item_input[], BIGINT, INTEGER)
    IS 'Атомарное оформление заказа: draft, позиции, сумма и бонусы, затем completed. Начисление (5% от оплаченной деньгами суммы) доступно через час.';

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP TRIGGER IF EXISTS trg_orders_status_guard ON orders;
DROP TRIGGER IF EXISTS trg_order_items_guard ON order_items;
DROP FUNCTION IF EXISTS orders_status_guard();
DROP FUNCTION IF EXISTS order_items_guard();

-- place_order остаётся в версии с draft

-- +goose StatementEnd