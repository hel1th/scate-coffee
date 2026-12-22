-- +goose Up
-- +goose StatementBegin
ALTER TABLE shifts ADD CONSTRAINT chk_shift_24h CHECK (end_time - start_time <= interval '24 hours');

-- Кадровые даты считаем по Москве. День увольнения включён.
CREATE FUNCTION check_shift_employment() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    hired date;
    dismissed date;
BEGIN
    SELECT hiring_day, dismissal_date INTO hired, dismissed FROM employees WHERE id = NEW.employee_id FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'CF013', MESSAGE = 'Employee not found';
    END IF;
    IF NEW.start_time < (hired::timestamp AT TIME ZONE 'Europe/Moscow')
       OR NEW.end_time > ((dismissed + 1)::timestamp AT TIME ZONE 'Europe/Moscow') THEN
        RAISE EXCEPTION USING ERRCODE = 'CF017', MESSAGE = 'Shift outside employment period';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_shift_employment BEFORE INSERT OR UPDATE OF employee_id, start_time, end_time ON shifts
FOR EACH ROW EXECUTE FUNCTION check_shift_employment();
-- +goose StatementEnd

-- +goose Down
DROP TRIGGER trg_shift_employment ON shifts;
DROP FUNCTION check_shift_employment();
ALTER TABLE shifts DROP CONSTRAINT chk_shift_24h;
