-- +goose Up

CREATE TABLE IF NOT EXISTS positions (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          VARCHAR(100)   NOT NULL UNIQUE,
    current_rate  NUMERIC(10, 2) NOT NULL CHECK (current_rate >= 0)
);

COMMENT ON TABLE positions IS 'Должности сотрудников';
COMMENT ON COLUMN positions.current_rate IS 'Текущая ставка';

CREATE TABLE IF NOT EXISTS employees (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name       VARCHAR(150)  NOT NULL,
    position_id     BIGINT        NOT NULL REFERENCES positions(id) ON DELETE RESTRICT,
    hiring_day      DATE          NOT NULL,
    dismissal_date  DATE,
    
    CONSTRAINT chk_hiring_not_future CHECK (hiring_day <= CURRENT_DATE),
    CONSTRAINT chk_dismissal_after_hiring CHECK (
        dismissal_date IS NULL OR dismissal_date >= hiring_day
    )
);

CREATE INDEX IF NOT EXISTS idx_employees_position ON employees (position_id);
CREATE INDEX IF NOT EXISTS idx_employees_hiring ON employees (hiring_day);

COMMENT ON TABLE employees IS 'Сотрудники сети';
COMMENT ON COLUMN employees.dismissal_date IS 'Дата увольнения (NULL если работает)';

CREATE TABLE IF NOT EXISTS stores (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    address         VARCHAR(255)  NOT NULL,
    start_time      TIMETZ        NOT NULL,
    end_time        TIMETZ        NOT NULL,
    supervisor_id   BIGINT        REFERENCES employees(id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS idx_stores_supervisor ON stores (supervisor_id);

COMMENT ON TABLE stores IS 'Точки сети кофеен';
COMMENT ON COLUMN stores.start_time IS 'Начало работы точки';
COMMENT ON COLUMN stores.end_time IS 'Окончание работы точки';

CREATE TABLE IF NOT EXISTS shifts (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    store_id        BIGINT         NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    employee_id     BIGINT         NOT NULL REFERENCES employees(id) ON DELETE CASCADE,
    start_time      TIMESTAMPTZ    NOT NULL,
    end_time        TIMESTAMPTZ    NOT NULL,
    
    CONSTRAINT chk_shift_order CHECK (end_time > start_time),
    CONSTRAINT chk_shift_not_future CHECK (start_time >= CURRENT_TIMESTAMP - INTERVAL '1 day')
);

CREATE INDEX IF NOT EXISTS idx_shifts_store ON shifts (store_id);
CREATE INDEX IF NOT EXISTS idx_shifts_employee ON shifts (employee_id);
CREATE INDEX IF NOT EXISTS idx_shifts_time ON shifts (start_time, end_time);

COMMENT ON TABLE shifts IS 'Рабочие смены сотрудников';

CREATE TABLE IF NOT EXISTS menu (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name            VARCHAR(100)     NOT NULL UNIQUE,
    description     TEXT,
    nutrition_facts VARCHAR(100),
    price           NUMERIC(10, 2)   NOT NULL CHECK (price >= 0),
    is_available    BOOLEAN          NOT NULL DEFAULT TRUE
);

CREATE INDEX IF NOT EXISTS idx_menu_available ON menu (is_available) WHERE is_available = TRUE;

COMMENT ON TABLE menu IS 'Меню кофейни';
COMMENT ON COLUMN menu.price IS 'Текущая цена позиции';

CREATE TABLE IF NOT EXISTS loyalty_cards (
    id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    card_number   VARCHAR(20)    NOT NULL UNIQUE,
    holder_name   VARCHAR(150)   NOT NULL,
    birth_date    DATE,
    
    CONSTRAINT chk_card_number_not_empty CHECK (card_number <> '')
);

COMMENT ON TABLE loyalty_cards IS 'Карты лояльности клиентов';

CREATE TABLE IF NOT EXISTS orders (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    store_id          BIGINT         NOT NULL REFERENCES stores(id) ON DELETE RESTRICT,
    loyalty_card_id   BIGINT         REFERENCES loyalty_cards(id) ON DELETE SET NULL,
    status            VARCHAR(20)    NOT NULL CHECK (status IN ('draft', 'completed', 'cancelled')),
    ordered_at        TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_orders_store ON orders (store_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders (status);
CREATE INDEX IF NOT EXISTS idx_orders_ordered_at ON orders (ordered_at DESC);

COMMENT ON TABLE orders IS 'Заказы клиентов';
COMMENT ON COLUMN orders.ordered_at IS 'Время оформления заказа';

CREATE TABLE IF NOT EXISTS order_items (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id        BIGINT           NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    menu_item_id    BIGINT           NOT NULL REFERENCES menu(id) ON DELETE RESTRICT,
    quantity        INTEGER          NOT NULL CHECK (quantity > 0),
    unit_price      NUMERIC(10, 2)   NOT NULL CHECK (unit_price >= 0),
    
    CONSTRAINT uq_order_menu UNIQUE (order_id, menu_item_id)
);

CREATE INDEX IF NOT EXISTS idx_order_items_order ON order_items (order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_menu ON order_items (menu_item_id);

COMMENT ON TABLE order_items IS 'Позиции в заказах';
COMMENT ON COLUMN order_items.unit_price IS 'Цена единицы на момент продажи';

CREATE TABLE IF NOT EXISTS bonus_movements (
    id                      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id                BIGINT         NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
    kind                    VARCHAR(20)    NOT NULL CHECK (kind IN ('earn', 'spend', 'reversal')),
    points_delta            INTEGER        NOT NULL,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT now(),
    available_at            TIMESTAMPTZ    NOT NULL,
    reverses_movement_id    BIGINT         UNIQUE REFERENCES bonus_movements(id) ON DELETE RESTRICT,
    
    CONSTRAINT chk_points_sign CHECK (
        (kind = 'spend' AND points_delta < 0) OR
        (kind IN ('earn', 'reversal') AND points_delta > 0)
    )
);

CREATE INDEX IF NOT EXISTS idx_bonus_movements_order ON bonus_movements (order_id);
CREATE INDEX IF NOT EXISTS idx_bonus_movements_created ON bonus_movements (created_at DESC);

COMMENT ON TABLE bonus_movements IS 'Операции с бонусными баллами';
COMMENT ON COLUMN bonus_movements.points_delta IS 'Изменение баланса (положительное или отрицательное)';
COMMENT ON COLUMN bonus_movements.reverses_movement_id IS 'ID движения, которое сторнируется (для reversal)';

-- Аудит-лог
CREATE TABLE IF NOT EXISTS audit_log (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entity_name     VARCHAR(50)    NOT NULL,
    entity_id       BIGINT         NOT NULL,
    operation       VARCHAR(10)    NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    changed_at      TIMESTAMPTZ    NOT NULL DEFAULT now(),
    database_user   VARCHAR(63)    NOT NULL DEFAULT current_user,
    old_data        JSONB,
    new_data        JSONB
);

CREATE INDEX IF NOT EXISTS idx_audit_entity ON audit_log (entity_name, entity_id, changed_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_changed_at ON audit_log (changed_at DESC);

COMMENT ON TABLE audit_log IS 'Журнал изменений критичных сущностей';
COMMENT ON COLUMN audit_log.entity_name IS 'Имя таблицы (orders или menu)';

-- +goose Down

DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS bonus_movements;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS loyalty_cards;
DROP TABLE IF EXISTS menu;
DROP TABLE IF EXISTS shifts;
DROP TABLE IF EXISTS stores;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS positions;
