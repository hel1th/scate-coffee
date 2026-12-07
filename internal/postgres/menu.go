package postgres

import (
	"context"
	"fmt"

	"github.com/jackc/pgx/v5"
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

func (s *Store) Menu(ctx context.Context, filter MenuFilter) ([]MenuItem, error) {
	column := "id"
	switch filter.Sort {
	case "name":
		column = "name"
	case "price":
		column = "price"
	}
	direction := "ASC"
	if filter.Descending {
		direction = "DESC"
	}
	orderBy := column + " " + direction
	if column != "id" {
		orderBy += ", id ASC"
	}
	query := `
		SELECT id, name, description, nutrition_facts,
		       (price * 100)::bigint AS price_kopecks, is_available
		FROM menu
		WHERE ($1::boolean IS NULL OR is_available = $1)
		ORDER BY ` + orderBy + `
		LIMIT $2 OFFSET $3`
	rows, err := s.pool.Query(ctx, query, filter.Available, filter.Limit, filter.Offset)
	if err != nil {
		return nil, fmt.Errorf("query menu: %w", err)
	}
	items, err := pgx.CollectRows(rows, pgx.RowToStructByPos[MenuItem])
	if err != nil {
		return nil, fmt.Errorf("read menu: %w", err)
	}
	return items, nil
}
