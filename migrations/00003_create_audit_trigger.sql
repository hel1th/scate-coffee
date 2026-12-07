-- +goose Up
-- +goose StatementBegin

-- Универсальная функция для аудита
CREATE OR REPLACE FUNCTION audit_trigger_func()
RETURNS TRIGGER AS $$
DECLARE
    v_old_data JSONB;
    v_new_data JSONB;
BEGIN
    -- Формируем данные в зависимости от операции
    IF TG_OP = 'DELETE' THEN
        v_old_data := to_jsonb(OLD);
    ELSIF TG_OP = 'UPDATE' THEN
        v_old_data := to_jsonb(OLD);
        v_new_data := to_jsonb(NEW);
    ELSIF TG_OP = 'INSERT' THEN
        v_new_data := to_jsonb(NEW);
    END IF;

    -- Записываем в лог
    INSERT INTO audit_log (
        entity_name, 
        entity_id, 
        operation, 
        changed_at, 
        database_user, 
        old_data, 
        new_data
    )
    VALUES (
        TG_TABLE_NAME,
        COALESCE(NEW.id, OLD.id),
        TG_OP,
        NOW(),
        current_user,
        v_old_data,
        v_new_data
    );

    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

-- Вешаем триггер на таблицу orders
CREATE TRIGGER trg_orders_audit
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

-- Вешаем триггер на таблицу menu
CREATE TRIGGER trg_menu_audit
AFTER INSERT OR UPDATE OR DELETE ON menu
FOR EACH ROW EXECUTE FUNCTION audit_trigger_func();

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP TRIGGER IF EXISTS trg_orders_audit ON orders;
DROP TRIGGER IF EXISTS trg_menu_audit ON menu;
DROP FUNCTION IF EXISTS audit_trigger_func();

-- +goose StatementEnd
