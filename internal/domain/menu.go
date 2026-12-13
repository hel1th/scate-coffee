package domain

import "errors"

var (
	ErrMenuItemNotFound = errors.New("menu item not found")
	ErrMenuNameTaken    = errors.New("menu name already taken")
	ErrMenuItemInUse    = errors.New("menu item is referenced by an order")
	ErrInvalidText      = errors.New("invalid menu text")
)

type MenuItem struct {
	ID             int64   `json:"id"`
	Name           string  `json:"name"`
	Description    *string `json:"description,omitempty"`
	NutritionFacts *string `json:"nutrition_facts,omitempty"`
	PriceKopecks   int64   `json:"price_kopecks"`
	IsAvailable    bool    `json:"is_available"`
}

type MenuFilter struct {
	Available  *bool
	Sort       string
	Descending bool
	Limit      int
	Offset     int64
}
