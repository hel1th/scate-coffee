-- +goose Up
-- +goose StatementBegin

-- Как и в 00008, день увольнения целиком входит в период трудоустройства.
-- Без даты увольнения проверяем только начало смены.
CREATE FUNCTION shift_outside_employment(p_employee_id bigint, hired date, dismissed date)
RETURNS bigint LANGUAGE sql AS $$
    SELECT id FROM shifts
    WHERE employee_id = p_employee_id
      AND (start_time < (hired::timestamp AT TIME ZONE 'Europe/Moscow')
           OR end_time > ((dismissed + 1)::timestamp AT TIME ZONE 'Europe/Moscow'))
    LIMIT 1;
$$;

CREATE FUNCTION check_employee_shifts() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    bad_shift bigint;
BEGIN
    bad_shift := shift_outside_employment(NEW.id, NEW.hiring_day, NEW.dismissal_date);
    IF bad_shift IS NOT NULL THEN
        RAISE EXCEPTION 'Shift % outside employment period', bad_shift USING ERRCODE = 'CF017';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_employee_shifts BEFORE UPDATE OF hiring_day, dismissal_date ON employees
FOR EACH ROW EXECUTE FUNCTION check_employee_shifts();

-- Старые смены не меняем. При ошибке показываем идентификатор для проверки.
DO $$
DECLARE
    bad_shift bigint;
BEGIN
    SELECT bad_id INTO bad_shift
    FROM (SELECT shift_outside_employment(id, hiring_day, dismissal_date) AS bad_id FROM employees) AS checked
    WHERE bad_id IS NOT NULL LIMIT 1;
    IF FOUND THEN
        RAISE EXCEPTION 'Shift % outside employment period', bad_shift USING ERRCODE = 'CF017';
    END IF;
END;
$$;

-- +goose StatementEnd

-- +goose Down
DROP TRIGGER trg_employee_shifts ON employees;
DROP FUNCTION check_employee_shifts();
DROP FUNCTION shift_outside_employment(bigint, date, date);
