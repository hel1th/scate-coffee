package usecase

import (
	"context"

	"github.com/hel1th/scate-coffee/internal/domain"
)

type OrderRepository interface {
	CreateOrder(ctx context.Context, storeID int64, items []domain.NewOrderItem, cardID *int64) (domain.Order, error)
	Order(ctx context.Context, id int64) (domain.Order, error)
}

type Orders struct {
	repo OrderRepository
}

func NewOrders(repo OrderRepository) *Orders {
	return &Orders{repo: repo}
}

const ErrInvalidOrderID ValidationError = "id заказа должен быть положительным целым числом."

func (o *Orders) Get(ctx context.Context, id int64) (domain.Order, error) {
	if id < 1 {
		return domain.Order{}, ErrInvalidOrderID
	}
	return o.repo.Order(ctx, id)
}

func (o *Orders) Create(ctx context.Context, input domain.NewOrder) (domain.Order, error) {
	if err := validateOrder(input); err != nil {
		return domain.Order{}, err
	}
	if input.PointsToSpend > 0 {
		if input.LoyaltyCardID == nil {
			return domain.Order{}, domain.ErrLoyaltyCardRequired
		}
		return domain.Order{}, domain.ErrPointsSpendingUnavailable
	}
	return o.repo.CreateOrder(ctx, input.StoreID, input.Items, input.LoyaltyCardID)
}

func validateOrder(input domain.NewOrder) error {
	if input.StoreID < 1 || len(input.Items) == 0 {
		return ValidationError("Укажите положительный store_id и хотя бы одну позицию заказа.")
	}
	if input.LoyaltyCardID != nil && *input.LoyaltyCardID < 1 {
		return ValidationError("loyalty_card_id должен быть положительным целым числом.")
	}
	if input.PointsToSpend < 0 {
		return ValidationError("points_to_spend должен быть неотрицательным целым числом.")
	}
	seen := make(map[int64]bool, len(input.Items))
	for _, item := range input.Items {
		if item.MenuItemID < 1 || item.Quantity < 1 {
			return ValidationError("menu_item_id и quantity должны быть положительными целыми числами.")
		}
		if seen[item.MenuItemID] {
			return ValidationError("Укажите каждую позицию меню один раз, с нужным количеством.")
		}
		seen[item.MenuItemID] = true
	}
	return nil
}
