package domain

import (
	"errors"
	"time"
)

var (
	ErrOrderNotFound                     = errors.New("order not found")
	ErrStoreNotFound                     = errors.New("store not found")
	ErrStoreClosed                       = errors.New("store closed")
	ErrMenuItemUnavailable               = errors.New("menu item unavailable")
	ErrLoyaltyCardRequired               = errors.New("loyalty card required")
	ErrInsufficientPoints                = errors.New("insufficient points")
	ErrDiscountExceedsSubtotal           = errors.New("discount exceeds subtotal")
	ErrOrderAlreadyCancelled             = errors.New("order already cancelled")
	ErrInsufficientPointsForCancellation = errors.New("insufficient points for cancellation")
	ErrInvalidOrder                      = errors.New("invalid order items")
	ErrOrderOverflow                     = errors.New("order amount or points overflow")
)

type NewOrder struct {
	StoreID       int64          `json:"store_id"`
	LoyaltyCardID *int64         `json:"loyalty_card_id"`
	PointsToSpend int32          `json:"points_to_spend"`
	Items         []NewOrderItem `json:"items"`
}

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

type OrderFilter struct {
	Page
	Period
	StoreID *int64
	Status  *string
}

type OrderSummary struct {
	ID           int64     `json:"id"`
	StoreID      int64     `json:"store_id"`
	Status       string    `json:"status"`
	OrderedAt    time.Time `json:"ordered_at"`
	TotalKopecks int64     `json:"total_kopecks"`
}
