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

func (s *Store) CreateOrder(ctx context.Context, input domain.NewOrder) (domain.Order, error) {
	items, err := json.Marshal(input.Items)
	if err != nil {
		return domain.Order{}, fmt.Errorf("encode order items: %w", err)
	}
	return s.changeOrder(ctx, placeOrder, input.StoreID, items, input.LoyaltyCardID, input.PointsToSpend)
}

func (s *Store) CancelOrder(ctx context.Context, id int64) (domain.Order, error) {
	return s.changeOrder(ctx, cancelOrder, id)
}

// Read the result before committing so it reflects this operation, even under concurrent writes.
func (s *Store) changeOrder(ctx context.Context, query string, args ...any) (domain.Order, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return domain.Order{}, fmt.Errorf("begin order: %w", err)
	}
	defer tx.Rollback(ctx)

	var id int64
	if err := tx.QueryRow(ctx, query, args...).Scan(&id); err != nil {
		return domain.Order{}, orderError(err)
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
	return readOrder(s.pool.QueryRow(ctx, orderByID, id))
}

func readOrder(row pgx.Row) (domain.Order, error) {
	var order domain.Order
	err := row.Scan(&order.ID, &order.StoreID, &order.LoyaltyCardID, &order.Status, &order.OrderedAt,
		&order.SubtotalKopecks, &order.DiscountKopecks, &order.TotalKopecks, &order.PointsSpent,
		&order.PointsToEarn, &order.PointsAvailableAt, &order.Items)
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.Order{}, domain.ErrOrderNotFound
	}
	if err != nil {
		return domain.Order{}, fmt.Errorf("read order: %w", err)
	}
	return order, nil
}

func (s *Store) Orders(ctx context.Context, filter domain.OrderFilter) ([]domain.OrderSummary, error) {
	query := fmt.Sprintf(listOrders, sortDirection(filter.Descending))
	rows, err := s.pool.Query(ctx, query, filter.StoreID, filter.Status, filter.From, filter.To, filter.Limit, filter.Offset)
	if err != nil {
		return nil, fmt.Errorf("list orders: %w", err)
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[domain.OrderSummary])
}

func orderError(err error) error {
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
		case "CF006":
			return domain.ErrInsufficientPoints
		case "CF007":
			return domain.ErrOrderNotFound
		case "CF008":
			return domain.ErrOrderAlreadyCancelled
		case "CF009":
			return domain.ErrInsufficientPointsForCancellation
		case "CF011":
			return domain.ErrDiscountExceedsSubtotal
		case "22023":
			return domain.ErrInvalidOrder
		case "22003":
			return domain.ErrOrderOverflow
		}
	}
	return fmt.Errorf("change order: %w", err)
}
