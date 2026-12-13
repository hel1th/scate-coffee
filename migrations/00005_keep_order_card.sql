-- +goose Up
-- Принадлежность бонусных операций карте определяется через заказ.
ALTER TABLE orders
    DROP CONSTRAINT orders_loyalty_card_id_fkey,
    ADD CONSTRAINT orders_loyalty_card_id_fkey FOREIGN KEY (loyalty_card_id)
        REFERENCES loyalty_cards(id) ON DELETE RESTRICT;

-- +goose Down
ALTER TABLE orders
    DROP CONSTRAINT orders_loyalty_card_id_fkey,
    ADD CONSTRAINT orders_loyalty_card_id_fkey FOREIGN KEY (loyalty_card_id)
        REFERENCES loyalty_cards(id) ON DELETE SET NULL;
