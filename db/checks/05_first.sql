BEGIN;
SELECT place_order(1,ARRAY[ROW(1,1)::order_item_input],1,80);
-- Держим транзакцию открытой, пока PostgreSQL не подтвердит ожидание второго запроса.
DO $$
DECLARE
    deadline timestamptz := clock_timestamp() + interval '2 minutes';
BEGIN
    LOOP
        PERFORM pg_stat_clear_snapshot();
        EXIT WHEN EXISTS (SELECT FROM pg_stat_activity WHERE application_name='spend_second'
            AND pg_backend_pid() = ANY(pg_blocking_pids(pid)));
        IF clock_timestamp() > deadline THEN RAISE EXCEPTION 'No blocked second session'; END IF;
        PERFORM pg_sleep(0.1);
    END LOOP;
    RAISE NOTICE 'Session 2 is blocked by session 1. Committing session 1';
END $$;
COMMIT;
