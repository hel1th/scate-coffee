package usecase

import (
	"context"
	"strings"
	"unicode/utf8"

	"github.com/hel1th/scate-coffee/internal/domain"
)

type MenuRepository interface {
	Menu(ctx context.Context, filter domain.MenuFilter) ([]domain.MenuItem, error)
	MenuItem(ctx context.Context, id int64) (domain.MenuItem, error)
	CreateMenuItem(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error)
	UpdateMenuItem(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error)
	DeleteMenuItem(ctx context.Context, id int64) error
}

type Menu struct {
	repo MenuRepository
}

func NewMenu(repo MenuRepository) *Menu {
	return &Menu{repo: repo}
}

const (
	ErrInvalidMenuID ValidationError = "id позиции меню должен быть положительным целым числом."
	ErrInvalidPrice  ValidationError = "Укажите цену в копейках от 0 до 9999999999."
	ErrInvalidLimit  ValidationError = "limit должен быть целым числом от 1 до 100."
	ErrInvalidOffset ValidationError = "offset должен быть неотрицательным целым числом."
)

func (m *Menu) List(ctx context.Context, filter domain.MenuFilter) ([]domain.MenuItem, error) {
	switch filter.Sort {
	case "id", "name", "price":
	default:
		return nil, ValidationError("sort должен быть id, name или price.")
	}
	if filter.Limit < 1 || filter.Limit > 100 {
		return nil, ErrInvalidLimit
	}
	if filter.Offset < 0 {
		return nil, ErrInvalidOffset
	}
	return m.repo.Menu(ctx, filter)
}

func (m *Menu) Get(ctx context.Context, id int64) (domain.MenuItem, error) {
	if id < 1 {
		return domain.MenuItem{}, ErrInvalidMenuID
	}
	return m.repo.MenuItem(ctx, id)
}

func (m *Menu) Create(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error) {
	if err := validateMenuItem(item); err != nil {
		return domain.MenuItem{}, err
	}
	return m.repo.CreateMenuItem(ctx, item)
}

func (m *Menu) Update(ctx context.Context, item domain.MenuItem) (domain.MenuItem, error) {
	if item.ID < 1 {
		return domain.MenuItem{}, ErrInvalidMenuID
	}
	if err := validateMenuItem(item); err != nil {
		return domain.MenuItem{}, err
	}
	return m.repo.UpdateMenuItem(ctx, item)
}

func (m *Menu) Delete(ctx context.Context, id int64) error {
	if id < 1 {
		return ErrInvalidMenuID
	}
	return m.repo.DeleteMenuItem(ctx, id)
}

func validateMenuItem(item domain.MenuItem) error {
	switch {
	case strings.TrimSpace(item.Name) == "" || utf8.RuneCountInString(item.Name) > 100:
		return ValidationError("Укажите непустое название длиной до 100 символов.")
	case item.NutritionFacts != nil && utf8.RuneCountInString(*item.NutritionFacts) > 100:
		return ValidationError("Пищевая ценность должна содержать не более 100 символов.")
	case item.PriceKopecks < 0 || item.PriceKopecks > 9_999_999_999:
		return ErrInvalidPrice
	}
	return nil
}
