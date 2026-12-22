-- +goose Up
-- +goose StatementBegin
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'coffee_api') THEN
        CREATE ROLE coffee_api NOLOGIN;
    ELSIF EXISTS (SELECT FROM pg_roles WHERE rolname = 'coffee_api' AND
        (rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls)) THEN
        RAISE EXCEPTION 'coffee_api must be an unprivileged role';
    END IF;
END;
$$;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO coffee_api;
GRANT SELECT ON stores, menu, loyalty_cards, orders, order_items TO coffee_api;
GRANT INSERT, UPDATE, DELETE ON menu, loyalty_cards TO coffee_api;
REVOKE ALL ON bonus_movements FROM PUBLIC, coffee_api;
GRANT SELECT ON bonus_movements TO coffee_api;

ALTER FUNCTION place_order(bigint, order_item_input[], bigint, integer) SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION cancel_order(bigint) SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION register_shift(bigint, bigint, timestamptz, timestamptz) SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp;
REVOKE EXECUTE ON FUNCTION place_order(bigint, order_item_input[], bigint, integer), cancel_order(bigint),
    register_shift(bigint, bigint, timestamptz, timestamptz), audit_trigger_func() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION place_order(bigint, order_item_input[], bigint, integer), cancel_order(bigint),
    register_shift(bigint, bigint, timestamptz, timestamptz), loyalty_available_balance(bigint, timestamptz) TO coffee_api;

-- Триггер меню пишет в аудит без прямых прав API на audit_log.
CREATE OR REPLACE FUNCTION audit_trigger_func() RETURNS trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
BEGIN
    INSERT INTO audit_log(entity_name, entity_id, operation, changed_at, database_user, old_data, new_data)
    VALUES (TG_TABLE_NAME, coalesce(NEW.id, OLD.id), TG_OP, now(), session_user,
            CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
            CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END);
    RETURN coalesce(NEW, OLD);
END;
$$;
-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin
ALTER FUNCTION place_order(bigint, order_item_input[], bigint, integer) SECURITY INVOKER RESET search_path;
ALTER FUNCTION cancel_order(bigint) SECURITY INVOKER RESET search_path;
ALTER FUNCTION register_shift(bigint, bigint, timestamptz, timestamptz) SECURITY INVOKER RESET search_path;
ALTER FUNCTION audit_trigger_func() SECURITY INVOKER RESET search_path;
REVOKE SELECT ON stores, orders, order_items, bonus_movements FROM coffee_api;
REVOKE SELECT, INSERT, UPDATE, DELETE ON menu, loyalty_cards FROM coffee_api;
REVOKE EXECUTE ON FUNCTION place_order(bigint, order_item_input[], bigint, integer), cancel_order(bigint),
    register_shift(bigint, bigint, timestamptz, timestamptz), loyalty_available_balance(bigint, timestamptz) FROM coffee_api;
GRANT EXECUTE ON FUNCTION place_order(bigint, order_item_input[], bigint, integer), cancel_order(bigint),
    register_shift(bigint, bigint, timestamptz, timestamptz), audit_trigger_func() TO PUBLIC;
REVOKE USAGE ON SCHEMA public FROM coffee_api;
-- +goose StatementEnd
