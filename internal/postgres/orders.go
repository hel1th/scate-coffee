package postgres

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

func (s *Store) CreateOrder(ctx context.Context, storeID int64, items []domain.NewOrderItem, cardID *int64) (domain.Order, error) {
	input, err := json.Marshal(items)
	if err != nil {
		return domain.Order{}, fmt.Errorf("encode order items: %w", err)
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Order{}, fmt.Errorf("begin order: %w", err)
	}
	defer tx.Rollback(ctx)

	var id int64
	if err := tx.QueryRow(ctx, placeOrder, storeID, input, cardID).Scan(&id); err != nil {
		return domain.Order{}, placeOrderError(err)
	}
	order, err := readOrder(tx.QueryRow(ctx, orderByID, id))
	if err != nil {
		return domain.Order{}, err
	}
	if err := tx.Commit(ctx); err != nil {
		return domain.Order{}, fmt.Errorf("commit order: %w", err)
	}
	return order, nil
}

func (s *Store) Order(ctx context.Context, id int64) (domain.Order, error) {
	order, err := readOrder(s.pool.QueryRow(ctx, orderByID, id))
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Order{}, domain.ErrOrderNotFound
	}
	return order, err
}

func readOrder(row pgx.Row) (domain.Order, error) {
	var order domain.Order
	err := row.Scan(&order.ID, &order.StoreID, &order.LoyaltyCardID, &order.Status, &order.OrderedAt,
		&order.SubtotalKopecks, &order.DiscountKopecks, &order.TotalKopecks, &order.PointsSpent,
		&order.PointsToEarn, &order.PointsAvailableAt, &order.Items)
	if err != nil {
		return domain.Order{}, fmt.Errorf("read order: %w", err)
	}
	return order, nil
}

func placeOrderError(err error) error {
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		switch pgErr.Code {
		case "CF001":
			return domain.ErrStoreNotFound
		case "CF002":
			return domain.ErrStoreClosed
		case "CF003":
			return domain.ErrMenuItemNotFound
		case "CF004":
			return domain.ErrMenuItemUnavailable
		case "CF005":
			return domain.ErrLoyaltyCardNotFound
		case "22023":
			return domain.ErrInvalidOrder
		case "22003":
			return domain.ErrOrderOverflow
		}
	}
	return fmt.Errorf("place order: %w", err)
}
