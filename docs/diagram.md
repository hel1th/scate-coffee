# ER-диаграмма сети кофеен

```mermaid
erDiagram
    stores {
        bigint id PK
        text address
        text start_time "начало работы точки"
        text end_time "окончание работы точки"
        bigint supervisor_id FK
    }

    employees {
        bigint id PK
        text full_name
        bigint position_id FK
        date hiring_day
        date dismissal_date "может быть NULL"
    }

    positions {
        bigint id PK
        text name UK
        numeric current_rate "текущая ставка"
    }

    shifts {
        bigint id PK
        bigint store_id FK
        bigint employee_id FK
        timestamptz start_time
        timestamptz end_time
    }

    menu {
        bigint id PK
        text name
        text description
        text nutrition_facts
        numeric price "текущая цена"
        boolean is_available
    }

    orders {
        bigint id PK
        bigint store_id FK
        bigint loyalty_card_id FK "NULL для заказа без карты"
        text status "draft, completed, cancelled"
        timestamptz ordered_at "заполняется при оформлении"
    }

    order_items {
        bigint id PK
        bigint order_id FK
        bigint menu_item_id FK
        integer quantity
        numeric unit_price "цена единицы при продаже"
    }

    loyalty_cards {
        bigint id PK
        text card_number UK
        text holder_name
        date birth_date "может быть NULL"
    }

    bonus_movements {
        bigint id PK
        bigint order_id FK
        text kind "earn, spend, reversal"
        integer points_delta "изменение баланса со знаком"
        timestamptz created_at
        timestamptz available_at
        bigint reverses_movement_id FK, UK "заполняется для сторно"
    }

    audit_log {
        bigint id PK
        text entity_name "orders или menu"
        bigint entity_id
        text operation "INSERT, UPDATE, DELETE"
        timestamptz changed_at
        text database_user
        jsonb old_data
        jsonb new_data
    }

    positions ||..o{ employees : "назначена сотруднику"
    employees ||..o{ stores : "руководит"
    employees ||..o{ shifts : "отрабатывает"
    stores ||..o{ shifts : "принимает смены"
    stores ||..o{ orders : "принимает заказы"
    loyalty_cards |o..o{ orders : "применяется к заказу"
    orders ||..o{ order_items : "содержит"
    menu ||..o{ order_items : "входит в заказ"
    orders ||..o{ bonus_movements : "порождает операции"
    bonus_movements |o..o| bonus_movements : "сторнируется"
```
