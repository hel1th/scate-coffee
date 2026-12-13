-- +goose Up
-- +goose StatementBegin

-- reversal может быть и отрицательным (сторно начисления), поэтому знак для него не ограничиваем
ALTER TABLE bonus_movements DROP CONSTRAINT IF EXISTS chk_points_sign;
ALTER TABLE bonus_movements ADD CONSTRAINT chk_points_sign CHECK (
    (kind = 'spend' AND points_delta < 0) OR
    (kind = 'earn' AND points_delta > 0) OR
    (kind = 'reversal' AND points_delta <> 0)
);

-- Баланс карты считается по заказам карты
CREATE INDEX IF NOT EXISTS idx_orders_loyalty_card ON orders (loyalty_card_id)
    WHERE loyalty_card_id IS NOT NULL;

-- Доступный баланс карты на момент p_at
CREATE OR REPLACE FUNCTION loyalty_available_balance(
    p_card_id BIGINT,
    p_at TIMESTAMPTZ DEFAULT clock_timestamp()
)
RETURNS BIGINT
LANGUAGE sql
STABLE
AS $$
    SELECT coalesce(sum(bm.points_delta), 0)::BIGINT
    FROM bonus_movements bm
    JOIN orders o ON o.id = bm.order_id
    WHERE o.loyalty_card_id = p_card_id
      AND bm.available_at <= p_at;
$$;

COMMENT ON FUNCTION loyalty_available_balance(BIGINT, TIMESTAMPTZ)
    IS 'Сумма движений бонусов карты, доступных на момент p_at';

-- Сохраняем прежнюю функцию для отката
ALTER FUNCTION place_order(BIGINT, order_item_input[], BIGINT) RENAME TO place_order_before_spending;

-- Оформление заказа со списанием бонусов (1 балл = 1 валютная единица)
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

    -- Проверка режима работы точки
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

    INSERT INTO orders (store_id, loyalty_card_id, status, ordered_at)
    VALUES (p_store_id, p_loyalty_card_id, 'completed', v_ordered_at)
    RETURNING id INTO v_order_id;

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

    -- Списание бонусов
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

    -- Отложенное начисление: 5% от суммы, оплаченной деньгами
    IF p_loyalty_card_id IS NOT NULL THEN
        v_points := floor((v_total - p_spend_points) * 0.05)::INTEGER;
        IF v_points > 0 THEN
            INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at)
            VALUES (v_order_id, 'earn', v_points, v_ordered_at, v_ordered_at + INTERVAL '1 hour');
        END IF;
    END IF;

    RETURN v_order_id;
END;
$$;

COMMENT ON FUNCTION place_order(BIGINT, order_item_input[], BIGINT, INTEGER)
    IS 'Атомарное оформление заказа со списанием бонусов. Начисление (5% от оплаченной деньгами суммы) доступно через час.';

-- Отмена заказа со сторнированием бонусов
CREATE OR REPLACE FUNCTION cancel_order(p_order_id BIGINT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_now TIMESTAMPTZ;
    v_status VARCHAR(20);
    v_card_id BIGINT;
    v_impact BIGINT;
BEGIN
    SELECT status, loyalty_card_id INTO v_status, v_card_id
    FROM orders WHERE id = p_order_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF007', MESSAGE = 'Order not found';
    END IF;
    IF v_status = 'cancelled' THEN
        RAISE EXCEPTION USING ERRCODE = 'CF008', MESSAGE = 'Order is already cancelled';
    END IF;

    IF v_card_id IS NOT NULL THEN
        -- Блокировка карты до проверки баланса
        PERFORM 1 FROM loyalty_cards WHERE id = v_card_id FOR NO KEY UPDATE;
        v_now := clock_timestamp();

        -- Как сторно изменит доступный баланс
        SELECT coalesce(sum(-bm.points_delta), 0) INTO v_impact
        FROM bonus_movements bm
        WHERE bm.order_id = p_order_id
          AND bm.kind IN ('earn', 'spend')
          AND bm.available_at <= v_now
          AND NOT EXISTS (SELECT 1 FROM bonus_movements r WHERE r.reverses_movement_id = bm.id);

        IF loyalty_available_balance(v_card_id, v_now) + v_impact < 0 THEN
            RAISE EXCEPTION USING ERRCODE = 'CF009',
                MESSAGE = 'Cannot cancel order: earned bonus points were already spent';
        END IF;

        INSERT INTO bonus_movements (order_id, kind, points_delta, created_at, available_at, reverses_movement_id)
        SELECT bm.order_id, 'reversal', -bm.points_delta, v_now, GREATEST(v_now, bm.available_at), bm.id
        FROM bonus_movements bm
        WHERE bm.order_id = p_order_id
          AND bm.kind IN ('earn', 'spend')
          AND NOT EXISTS (SELECT 1 FROM bonus_movements r WHERE r.reverses_movement_id = bm.id);
    END IF;

    UPDATE orders SET status = 'cancelled' WHERE id = p_order_id;
END;
$$;

COMMENT ON FUNCTION cancel_order(BIGINT)
    IS 'Отмена заказа: сторнирует начисленные и списанные бонусы, переводит заказ в cancelled.';

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP FUNCTION IF EXISTS cancel_order(BIGINT);
DROP FUNCTION IF EXISTS place_order(BIGINT, order_item_input[], BIGINT, INTEGER);
ALTER FUNCTION place_order_before_spending(BIGINT, order_item_input[], BIGINT) RENAME TO place_order;
DROP FUNCTION IF EXISTS loyalty_available_balance(BIGINT, TIMESTAMPTZ);
DROP INDEX IF EXISTS idx_orders_loyalty_card;

-- Сохраняем старые сторно, для новых записей действует прежняя проверка
ALTER TABLE bonus_movements DROP CONSTRAINT IF EXISTS chk_points_sign;
ALTER TABLE bonus_movements ADD CONSTRAINT chk_points_sign CHECK (
    (kind = 'spend' AND points_delta < 0) OR
    (kind IN ('earn', 'reversal') AND points_delta > 0)
) NOT VALID;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM bonus_movements WHERE kind = 'reversal' AND points_delta < 0) THEN
        ALTER TABLE bonus_movements VALIDATE CONSTRAINT chk_points_sign;
    END IF;
END $$;

-- +goose StatementEnd
