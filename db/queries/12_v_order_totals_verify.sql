SELECT
    CASE
        WHEN (SELECT COUNT(*) FROM v_order_totals) = 23
         AND (SELECT subtotal FROM v_order_totals WHERE order_id = 12) = 700.00
         AND (SELECT discount FROM v_order_totals WHERE order_id = 12) = 20
         AND (SELECT total FROM v_order_totals WHERE order_id = 12) = 680.00
         AND (SELECT subtotal FROM v_order_totals WHERE order_id = 23) = 350.00
         AND (SELECT discount FROM v_order_totals WHERE order_id = 23) = 0
         AND (SELECT total FROM v_order_totals WHERE order_id = 23) = 350.00
         AND (SELECT status FROM v_order_totals WHERE order_id = 23) = 'cancelled'
         AND (SELECT total FROM v_order_totals WHERE order_id = 10) = 850.00
        THEN 'OK order totals view'
        ELSE 'FAIL order totals view'
    END AS check_order_totals;