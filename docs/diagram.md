# ER-диаграмма сети кофеен

```mermaid
erDiagram
    positions {
        bigint id PK
        varchar(100) name UK
        numeric current_rate
    }

    employees {
        bigint id PK
        varchar(150) full_name
        bigint position_id FK
        date hiring_day
        date dismissal_date "NULL"
    }

    stores {
        bigint id PK
        varchar(255) address
        timetz start_time
        timetz end_time
        bigint supervisor_id FK "NULL"
    }

    shifts {
        bigint id PK
        bigint store_id FK
        bigint employee_id FK
        timestamptz start_time
        timestamptz end_time
    }

    loyalty_cards {
        bigint id PK
        varchar(20) card_number UK
        varchar(150) holder_name
        date birth_date "NULL"
    }

    orders {
        bigint id PK
        bigint store_id FK
        bigint loyalty_card_id FK "NULL"
        varchar(20) status "draft, completed, cancelled"
        timestamptz ordered_at "NULL"
    }

    menu {
        bigint id PK
        varchar(100) name UK
        text description "NULL"
        varchar(100) nutrition_facts "NULL"
        numeric price
        boolean is_available
    }

    order_items {
        bigint id PK
        bigint order_id FK "часть пары U1"
        bigint menu_item_id FK "часть пары U1"
        integer quantity
        numeric unit_price "цена при продаже"
    }

    bonus_movements {
        bigint id PK
        bigint order_id FK
        varchar(20) kind "earn, spend, reversal"
        integer points_delta
        timestamptz created_at
        timestamptz available_at
        bigint reverses_movement_id FK, UK "NULL"
    }

    audit_log {
        bigint id PK
        varchar(50) entity_name "orders или menu"
        bigint entity_id
        varchar(10) operation
        timestamptz changed_at
        varchar(63) database_user
        jsonb old_data "NULL"
        jsonb new_data "NULL"
    }

    positions ||..o{ employees : "назначена сотруднику"
    employees ||..o{ stores : "руководит"
    employees ||..o{ shifts : "отрабатывает"
    stores ||..o{ shifts : "место смены"
    stores ||..o{ orders : "принимает"
    loyalty_cards |o..o{ orders : "применяется"
    orders ||..o{ order_items : "содержит"
    menu ||..o{ order_items : "входит в заказ"
    orders ||..o{ bonus_movements : "порождает операции"
    bonus_movements |o..o| bonus_movements : "сторнируется"
```
