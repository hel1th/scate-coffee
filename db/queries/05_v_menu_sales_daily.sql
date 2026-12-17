CREATE OR REPLACE VIEW v_menu_sales_daily AS
SELECT
    (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date AS order_date,
    o.store_id,
    m.id AS menu_item_id,
    m.name AS menu_item_name,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.unit_price) AS revenue
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
JOIN menu m ON m.id = oi.menu_item_id
WHERE o.status = 'completed'
GROUP BY
    (o.ordered_at AT TIME ZONE 'Europe/Moscow')::date,
    o.store_id,
    m.id,
    m.name;