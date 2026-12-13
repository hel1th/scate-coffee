package usecase

import (
	"errors"
	"testing"

	"github.com/hel1th/scate-coffee/internal/domain"
)

func TestCreateOrderRejectsInvalidItems(t *testing.T) {
	orders := NewOrders(nil)
	for _, items := range [][]domain.NewOrderItem{
		{},
		{{MenuItemID: 1, Quantity: 0}},
		{{MenuItemID: 0, Quantity: 1}},
		{{MenuItemID: 1, Quantity: 1}, {MenuItemID: 1, Quantity: 2}},
	} {
		_, err := orders.Create(t.Context(), domain.NewOrder{StoreID: 1, Items: items})
		var invalid ValidationError
		if !errors.As(err, &invalid) {
			t.Errorf("items %v: expected validation error, got %v", items, err)
		}
	}
}

func TestCreateOrderChecksPointsBeforeSaving(t *testing.T) {
	orders := NewOrders(nil)
	input := domain.NewOrder{
		StoreID:       1,
		Items:         []domain.NewOrderItem{{MenuItemID: 1, Quantity: 1}},
		PointsToSpend: 10,
	}
	if _, err := orders.Create(t.Context(), input); !errors.Is(err, domain.ErrLoyaltyCardRequired) {
		t.Fatalf("without card: got %v", err)
	}
	cardID := int64(7)
	input.LoyaltyCardID = &cardID
	if _, err := orders.Create(t.Context(), input); !errors.Is(err, domain.ErrPointsSpendingUnavailable) {
		t.Fatalf("with card: got %v", err)
	}
}
