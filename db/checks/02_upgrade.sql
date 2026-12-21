DO $$
BEGIN
    BEGIN
        DELETE FROM loyalty_cards WHERE id=1;
        RAISE EXCEPTION 'Card deletion succeeded';
    EXCEPTION WHEN restrict_violation OR foreign_key_violation THEN NULL;
    END;
    IF NOT EXISTS (SELECT FROM orders o JOIN order_items i ON i.order_id=o.id
                   WHERE o.id=1 AND loyalty_card_id=1 AND i.quantity=25 AND o.status='completed')
       OR loyalty_available_balance(1) <> 100 THEN RAISE EXCEPTION 'Lost data after 00005'; END IF;
    RAISE NOTICE '00005 OK: card deletion rejected, order, item and 100 points preserved';
END $$;
