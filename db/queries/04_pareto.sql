WITH item_revenue AS (
    SELECT 
        m.name AS menu_item_name,
        COALESCE(SUM(CASE WHEN o.status = 'completed' THEN oi.quantity * oi.unit_price ELSE 0 END), 0) AS total_revenue
    FROM menu m
    LEFT JOIN order_items oi ON m.id = oi.menu_item_id
    LEFT JOIN orders o ON oi.order_id = o.id
    GROUP BY m.id, m.name
),
revenue_with_share AS (
    SELECT 
        menu_item_name,
        total_revenue,
        total_revenue / NULLIF(SUM(total_revenue) OVER (), 0) AS share,
        SUM(total_revenue) OVER (ORDER BY total_revenue DESC) / NULLIF(SUM(total_revenue) OVER (), 0) AS cumulative_share
    FROM item_revenue
    WHERE total_revenue > 0 
)
SELECT 
    menu_item_name,
    total_revenue,
    ROUND(share * 100, 2) AS share_percent,
    ROUND(cumulative_share * 100, 2) AS cumulative_percent
FROM revenue_with_share
WHERE cumulative_share - share < 0.80 
ORDER BY total_revenue DESC;