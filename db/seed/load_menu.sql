BEGIN;
TRUNCATE TABLE menu CASCADE;
\copy menu(name, description, nutrition_facts, price, is_available) FROM '/tmp/menu.csv' WITH (FORMAT csv, HEADER true);
COMMIT;