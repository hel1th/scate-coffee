INSERT INTO positions(name,current_rate) VALUES ('Barista',300);
INSERT INTO employees(full_name,position_id,hiring_day,dismissal_date) VALUES ('Demo',1,'2020-01-01','2020-01-31');
DO $$
DECLARE
    t timestamptz := '2020-01-01 00:00+03';
    failed_constraint text;
BEGIN
    PERFORM register_shift(1,1,t,t+interval '24 hours');
    PERFORM register_shift(2,1,t+interval '24 hours',t+interval '25 hours');
    BEGIN
        PERFORM register_shift(2,1,t,t+interval '1 hour');
        RAISE EXCEPTION 'Overlap accepted';
    EXCEPTION WHEN SQLSTATE 'CF012' THEN NULL;
    END;
    BEGIN
        PERFORM register_shift(1,1,t+interval '48 hours',t+interval '72 hours 1 second');
        RAISE EXCEPTION 'Long shift accepted';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS failed_constraint = CONSTRAINT_NAME;
        IF failed_constraint <> 'chk_shift_24h' THEN RAISE; END IF;
    END;
    BEGIN
        PERFORM register_shift(1,1,t-interval '1 hour',t);
        RAISE EXCEPTION 'Before hiring accepted';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN NULL;
    END;
    BEGIN
        PERFORM register_shift(1,1,'2020-01-31 23:00+03','2020-02-01 00:01+03');
        RAISE EXCEPTION 'After dismissal accepted';
    EXCEPTION WHEN SQLSTATE 'CF017' THEN NULL;
    END;
    RAISE NOTICE 'Shifts OK: 24h, adjacent, overlap, duration and employment';
END $$;
