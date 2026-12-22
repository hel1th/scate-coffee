package domain

import (
	"errors"
	"time"
)

var (
	ErrLoyaltyCardNotFound = errors.New("loyalty card not found")
	ErrCardNumberTaken     = errors.New("card number already taken")
	ErrCardInUse           = errors.New("loyalty card is referenced by an order")
)

type CardDetails struct {
	CardNumber string  `json:"card_number"`
	HolderName string  `json:"holder_name"`
	BirthDate  *string `json:"birth_date,omitempty"`
}

type LoyaltyCard struct {
	ID int64 `json:"id"`
	CardDetails
}

type CardFilter struct {
	Page
	CardNumber *string
}

type MovementFilter struct {
	Page
	Period
}

type CardBalance struct {
	LoyaltyCardID   int64 `json:"loyalty_card_id"`
	AvailablePoints int64 `json:"available_points"`
}

type BonusMovement struct {
	ID                 int64     `json:"id"`
	OrderID            int64     `json:"order_id"`
	Kind               string    `json:"kind"`
	PointsDelta        int32     `json:"points_delta"`
	CreatedAt          time.Time `json:"created_at"`
	AvailableAt        time.Time `json:"available_at"`
	ReversesMovementID *int64    `json:"reverses_movement_id,omitempty"`
	BalanceAfter       int64     `json:"balance_after"`
}
