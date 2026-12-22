-- Владелец проверяет наличие миграций и данных Арины.
SET statement_timeout = '20s';
DO $$
BEGIN
    IF to_regclass('public.v_paid_orders') IS NULL THEN
        RAISE EXCEPTION 'Сначала примените миграции по 00011 включительно.';
    END IF;
    IF (SELECT count(*) FROM stores) < 2 OR NOT EXISTS (SELECT FROM positions)
       OR (SELECT count(*) FROM menu) < 2 OR NOT EXISTS (SELECT FROM bonus_movements) THEN
        RAISE EXCEPTION 'Недостаточно данных.';
    END IF;
END $$;

-- Для проверок API подключаемся с паролем из compose.
\if :{?api}
    \getenv api_password API_DB_PASSWORD
    \setenv PGPASSWORD :api_password
    \connect - coffee_api
\endif

SET statement_timeout = '20s';
SET lock_timeout = '3s';
SET TIME ZONE 'Europe/Moscow';
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM stores WHERE current_time BETWEEN start_time AND end_time) THEN
        SET TIME ZONE 'UTC';
    END IF;
END $$;

-- Каждый сеанс выбирает первую открытую точку, позицию и карту с баллами.
CREATE TEMP TABLE check_data AS
WITH shop AS (
    SELECT id FROM stores
    WHERE clock_timestamp()::timetz BETWEEN start_time AND end_time
    ORDER BY id LIMIT 1
), item AS (
    SELECT id, price FROM menu WHERE is_available AND price >= 1
    ORDER BY id LIMIT 1
), card AS (
    SELECT c.id, loyalty_available_balance(c.id) AS points
    FROM loyalty_cards c
    WHERE loyalty_available_balance(c.id) BETWEEN 1 AND 2147483647
      AND NOT EXISTS (
          SELECT FROM orders o JOIN bonus_movements b ON b.order_id = o.id
          WHERE o.loyalty_card_id = c.id AND b.available_at > now()
            AND b.available_at <= now() + interval '1 minute'
      )
    ORDER BY c.id LIMIT 1
)
SELECT shop.id AS shop, item.id AS item, card.id AS card, card.points::int AS points,
       ceil(card.points / item.price)::int AS qty
FROM shop CROSS JOIN item CROSS JOIN card;

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM check_data) THEN
        RAISE EXCEPTION 'Нужны открытая точка, доступная позиция меню и карта с доступными баллами.';
    END IF;
END $$;
