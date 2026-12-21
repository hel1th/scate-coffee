BEGIN;

CREATE TEMP TABLE menu_stage (
    name text,
    description text,
    nutrition_facts text,
    price numeric(10,2),
    is_available boolean
) ON COMMIT DROP;

\copy menu_stage(name, description, nutrition_facts, price, is_available) FROM '/tmp/menu_bad.csv' WITH (FORMAT csv, HEADER true);

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM menu_stage WHERE price IS NULL OR price < 0) THEN
        RAISE EXCEPTION 'Invalid price in menu_stage';
    END IF;
END $$;

INSERT INTO menu (name, description, nutrition_facts, price, is_available)
SELECT name, description, nutrition_facts, price, is_available
FROM menu_stage
ON CONFLICT (name) DO UPDATE SET
    description = EXCLUDED.description,
    nutrition_facts = EXCLUDED.nutrition_facts,
    price = EXCLUDED.price,
    is_available = EXCLUDED.is_available;

COMMIT;