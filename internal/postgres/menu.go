package postgres

import (
	"context"
	"errors"
	"fmt"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

func (s *Store) Menu(ctx context.Context, filter domain.MenuFilter) ([]domain.MenuItem, error) {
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
	query := fmt.Sprintf(menuQuery, orderBy)
	rows, err := s.pool.Query(ctx, query, filter.Available, filter.Limit, filter.Offset)
	if err != nil {
		return nil, fmt.Errorf("query menu: %w", err)
	}
	items, err := pgx.CollectRows(rows, pgx.RowToStructByPos[domain.MenuItem])
	if err != nil {
		return nil, fmt.Errorf("read menu: %w", err)
	}
	return items, nil
}

func (s *Store) MenuItem(ctx context.Context, id int64) (domain.MenuItem, error) {
	return readMenuItem(s.pool.QueryRow(ctx, menuItemByID, id))
}

func (s *Store) CreateMenuItem(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error) {
	return readMenuItem(s.pool.QueryRow(ctx, insertMenuItem,
		item.Name, item.Description, item.NutritionFacts, item.PriceKopecks, item.IsAvailable))
}

func (s *Store) UpdateMenuItem(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error) {
	return readMenuItem(s.pool.QueryRow(ctx, updateMenuItem,
		item.Name, item.Description, item.NutritionFacts, item.PriceKopecks, item.IsAvailable, item.ID))
}

func readMenuItem(row pgx.Row) (domain.MenuItem, error) {
	var item domain.MenuItem
	err := row.Scan(&item.ID, &item.Name, &item.Description, &item.NutritionFacts,
		&item.PriceKopecks, &item.IsAvailable)
	if err != nil {
		return domain.MenuItem{}, menuError(err)
	}
	return item, nil
}

func (s *Store) DeleteMenuItem(ctx context.Context, id int64) error {
	result, err := s.pool.Exec(ctx, deleteMenuItem, id)
	if err != nil {
		return menuError(err)
	}
	if result.RowsAffected() == 0 {
		return domain.ErrMenuItemNotFound
	}
	return nil
}

func menuError(err error) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ErrMenuItemNotFound
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		switch {
		case pgErr.Code == "23505" && pgErr.ConstraintName == "menu_name_key":
			return domain.ErrMenuNameTaken
		case (pgErr.Code == "23001" || pgErr.Code == "23503") && pgErr.ConstraintName == "order_items_menu_item_id_fkey":
			return domain.ErrMenuItemInUse
		case pgErr.Code == "22021":
			return domain.ErrInvalidText
		}
	}
	return fmt.Errorf("menu item: %w", err)
}
