-- только для демо-базы
TRUNCATE TABLE
    audit_log,
    bonus_movements,
    order_items,
    orders,
    loyalty_cards,
    menu,
    shifts,
    stores,
    employees,
    positions
RESTART IDENTITY CASCADE;