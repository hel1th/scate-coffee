-- Сводка создаётся миграцией 00011. После изменения данных запустите 01_refresh_mv.sql.
SELECT * FROM mv_daily_revenue ORDER BY order_date, store_id;
