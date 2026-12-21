CREATE INDEX IF NOT EXISTS idx_perf_orders_status_ordered_at
    ON orders (status, ordered_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_perf_orders_store_status_ordered_at
    ON orders (store_id, status, ordered_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_perf_bonus_movements_order_available
    ON bonus_movements (order_id, available_at, id);

CREATE INDEX IF NOT EXISTS idx_perf_orders_card_ordered_at
    ON orders (loyalty_card_id, ordered_at DESC)
    WHERE loyalty_card_id IS NOT NULL;