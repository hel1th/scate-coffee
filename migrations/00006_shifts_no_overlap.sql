-- +goose Up
-- +goose StatementBegin

CREATE EXTENSION IF NOT EXISTS btree_gist;

-- Смена не может начинаться в будущем; прошлые периоды любой давности допустимы
ALTER TABLE shifts DROP CONSTRAINT IF EXISTS chk_shift_not_future;
ALTER TABLE shifts ADD CONSTRAINT chk_shift_not_future CHECK (start_time <= CURRENT_TIMESTAMP);

-- Смены одного сотрудника не пересекаются (в том числе на разных точках); полуинтервал [) допускает смежные
ALTER TABLE shifts ADD CONSTRAINT excl_shifts_employee_no_overlap
    EXCLUDE USING gist (
        employee_id WITH =,
        tstzrange(start_time, end_time, '[)') WITH &&
    );

CREATE OR REPLACE FUNCTION register_shift(
    p_store_id    BIGINT,
    p_employee_id BIGINT,
    p_start_time  TIMESTAMPTZ,
    p_end_time    TIMESTAMPTZ
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
    v_shift_id BIGINT;
BEGIN
    IF p_store_id IS NULL OR p_employee_id IS NULL OR p_start_time IS NULL OR p_end_time IS NULL THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'All shift parameters are required';
    END IF;
    IF p_end_time <= p_start_time THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Shift end must be after its start';
    END IF;
    IF p_start_time > now() THEN
        RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'Shift cannot start in the future';
    END IF;

    PERFORM 1 FROM stores WHERE id = p_store_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF001', MESSAGE = 'Store not found';
    END IF;

    PERFORM 1 FROM employees WHERE id = p_employee_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF013', MESSAGE = 'Employee not found';
    END IF;

    BEGIN
        INSERT INTO shifts (store_id, employee_id, start_time, end_time)
        VALUES (p_store_id, p_employee_id, p_start_time, p_end_time)
        RETURNING id INTO v_shift_id;
    EXCEPTION WHEN exclusion_violation THEN
        RAISE EXCEPTION USING ERRCODE = 'CF012', MESSAGE = 'Shift overlaps with another shift of the employee';
    END;

    RETURN v_shift_id;
END;
$$;

COMMENT ON FUNCTION register_shift(BIGINT, BIGINT, TIMESTAMPTZ, TIMESTAMPTZ)
    IS 'Регистрация смены сотрудника. Пересечение с другой сменой сотрудника отклоняется, смежные смены допустимы.';

-- +goose StatementEnd

-- +goose Down
-- +goose StatementBegin

DROP FUNCTION IF EXISTS register_shift(BIGINT, BIGINT, TIMESTAMPTZ, TIMESTAMPTZ);
ALTER TABLE shifts DROP CONSTRAINT IF EXISTS excl_shifts_employee_no_overlap;

-- Старое ограничение не проверяется для уже загруженных исторических смен
ALTER TABLE shifts DROP CONSTRAINT IF EXISTS chk_shift_not_future;
ALTER TABLE shifts ADD CONSTRAINT chk_shift_not_future CHECK (
    start_time >= CURRENT_TIMESTAMP - INTERVAL '1 day'
) NOT VALID;

-- Расширение btree_gist не удаляется

-- +goose StatementEnd