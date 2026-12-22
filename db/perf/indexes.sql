-- Средний чек: завершённые заказы за период.
CREATE INDEX IF NOT EXISTS idx_perf_completed_orders_date
    ON orders (ordered_at)
    INCLUDE (id, store_id)
    WHERE status = 'completed';

-- Список заказов: фильтрация и сортировка.
CREATE INDEX IF NOT EXISTS idx_perf_orders_store_status_ordered_at
    ON orders (store_id, status, ordered_at DESC, id DESC);

-- Средний чек и список заказов: бонусные скидки.
CREATE INDEX IF NOT EXISTS idx_perf_bonus_spend
    ON bonus_movements (order_id)
    INCLUDE (points_delta)
    WHERE kind = 'spend';

-- История карты: покрывающий индекс.
CREATE INDEX IF NOT EXISTS idx_perf_orders_card
    ON orders (loyalty_card_id)
    INCLUDE (id)
    WHERE loyalty_card_id IS NOT NULL;