package postgres

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
)

type NewOrderItem struct {
	MenuItemID int64 `json:"menu_item_id"`
	Quantity   int32 `json:"quantity"`
}

type OrderItem struct {
	ID               int64 `json:"id"`
	MenuItemID       int64 `json:"menu_item_id"`
	Quantity         int32 `json:"quantity"`
	UnitPriceKopecks int64 `json:"unit_price_kopecks"`
}

type Order struct {
	ID                int64       `json:"id"`
	StoreID           int64       `json:"store_id"`
	LoyaltyCardID     *int64      `json:"loyalty_card_id,omitempty"`
	Status            string      `json:"status"`
	OrderedAt         time.Time   `json:"ordered_at"`
	SubtotalKopecks   int64       `json:"subtotal_kopecks"`
	DiscountKopecks   int64       `json:"discount_kopecks"`
	TotalKopecks      int64       `json:"total_kopecks"`
	PointsSpent       int32       `json:"points_spent"`
	PointsToEarn      int32       `json:"points_to_earn"`
	PointsAvailableAt *time.Time  `json:"points_available_at"`
	Items             []OrderItem `json:"items"`
}

const placeOrder = `
	SELECT place_order($1, ARRAY(
		SELECT ROW((value->>'menu_item_id')::bigint, (value->>'quantity')::integer)::order_item_input
		FROM jsonb_array_elements($2::jsonb) WITH ORDINALITY AS item(value, position)
		ORDER BY position
	), $3)`

func (s *Store) CreateOrder(ctx context.Context, storeID int64, items []NewOrderItem, cardID *int64) (Order, error) {
	input, err := json.Marshal(items)
	if err != nil {
		return Order{}, fmt.Errorf("encode order items: %w", err)
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return Order{}, fmt.Errorf("begin order: %w", err)
	}
	defer tx.Rollback(ctx)

	var id int64
	if err := tx.QueryRow(ctx, placeOrder, storeID, input, cardID).Scan(&id); err != nil {
		return Order{}, fmt.Errorf("place order: %w", err)
	}
	order, err := readOrder(tx.QueryRow(ctx, orderByID, id))
	if err != nil {
		return Order{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return Order{}, fmt.Errorf("commit order: %w", err)
	}
	return order, nil
}

const orderByID = `
	SELECT o.id, o.store_id, o.loyalty_card_id, o.status, o.ordered_at,
	       lines.subtotal, bonus.spent::bigint * 100 AS discount,
	       lines.subtotal - bonus.spent::bigint * 100 AS total,
	       bonus.spent, bonus.to_earn, bonus.available_at, lines.items
	FROM orders o
	CROSS JOIN LATERAL (
		SELECT (sum(quantity * unit_price) * 100)::bigint AS subtotal,
		       jsonb_agg(jsonb_build_object(
		           'id', id, 'menu_item_id', menu_item_id, 'quantity', quantity,
		           'unit_price_kopecks', (unit_price * 100)::bigint
		       ) ORDER BY id) AS items
		FROM order_items WHERE order_id = o.id
	) lines
	CROSS JOIN LATERAL (
		SELECT coalesce(sum(-points_delta::bigint) FILTER (WHERE kind = 'spend'), 0)::integer AS spent,
		       coalesce(sum(points_delta) FILTER (WHERE kind = 'earn'), 0)::integer AS to_earn,
		       min(available_at) FILTER (WHERE kind = 'earn') AS available_at
		FROM bonus_movements WHERE order_id = o.id
	) bonus
	WHERE o.id = $1 AND o.status IN ('completed', 'cancelled') AND lines.items IS NOT NULL`

func (s *Store) Order(ctx context.Context, id int64) (Order, error) {
	return readOrder(s.pool.QueryRow(ctx, orderByID, id))
}

func readOrder(row pgx.Row) (Order, error) {
	var order Order
	err := row.Scan(&order.ID, &order.StoreID, &order.LoyaltyCardID, &order.Status, &order.OrderedAt,
		&order.SubtotalKopecks, &order.DiscountKopecks, &order.TotalKopecks, &order.PointsSpent,
		&order.PointsToEarn, &order.PointsAvailableAt, &order.Items)
	if err != nil {
		return Order{}, fmt.Errorf("read order: %w", err)
	}
	return order, nil
}
