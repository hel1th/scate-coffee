package usecase

import (
	"context"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/hel1th/scate-coffee/internal/domain"
)

type CardRepository interface {
	Cards(ctx context.Context, filter domain.CardFilter) ([]domain.LoyaltyCard, error)
	Card(ctx context.Context, id int64) (domain.LoyaltyCard, error)
	CreateCard(ctx context.Context, input domain.CardDetails) (domain.LoyaltyCard, error)
	UpdateCard(ctx context.Context, id int64, input domain.CardDetails) (domain.LoyaltyCard, error)
	DeleteCard(ctx context.Context, id int64) error
	CardBalance(ctx context.Context, id int64) (domain.CardBalance, error)
	CardMovements(ctx context.Context, id int64, filter domain.MovementFilter) ([]domain.BonusMovement, error)
}

type Cards struct {
	repo CardRepository
}

func NewCards(repo CardRepository) *Cards {
	return &Cards{repo: repo}
}

const ErrInvalidCardID ValidationError = "id карты должен быть положительным целым числом."

func (c *Cards) List(ctx context.Context, filter domain.CardFilter) ([]domain.LoyaltyCard, error) {
	if err := validatePage(filter.Page); err != nil {
		return nil, err
	}
	if filter.CardNumber != nil {
		if err := validateCardNumber(*filter.CardNumber); err != nil {
			return nil, err
		}
	}
	return c.repo.Cards(ctx, filter)
}

func (c *Cards) Get(ctx context.Context, id int64) (domain.LoyaltyCard, error) {
	if id < 1 {
		return domain.LoyaltyCard{}, ErrInvalidCardID
	}
	return c.repo.Card(ctx, id)
}

func (c *Cards) Create(ctx context.Context, input domain.CardDetails) (domain.LoyaltyCard, error) {
	if err := validateCard(input); err != nil {
		return domain.LoyaltyCard{}, err
	}
	return c.repo.CreateCard(ctx, input)
}

func (c *Cards) Update(ctx context.Context, id int64, input domain.CardDetails) (domain.LoyaltyCard, error) {
	if id < 1 {
		return domain.LoyaltyCard{}, ErrInvalidCardID
	}
	if err := validateCard(input); err != nil {
		return domain.LoyaltyCard{}, err
	}
	return c.repo.UpdateCard(ctx, id, input)
}

func (c *Cards) Delete(ctx context.Context, id int64) error {
	if id < 1 {
		return ErrInvalidCardID
	}
	return c.repo.DeleteCard(ctx, id)
}

func (c *Cards) Balance(ctx context.Context, id int64) (domain.CardBalance, error) {
	if id < 1 {
		return domain.CardBalance{}, ErrInvalidCardID
	}
	return c.repo.CardBalance(ctx, id)
}

func (c *Cards) Movements(ctx context.Context, id int64, filter domain.MovementFilter) ([]domain.BonusMovement, error) {
	if id < 1 {
		return nil, ErrInvalidCardID
	}
	if err := validatePage(filter.Page); err != nil {
		return nil, err
	}
	if err := validatePeriod(filter.Period); err != nil {
		return nil, err
	}
	return c.repo.CardMovements(ctx, id, filter)
}

func validateCardNumber(number string) error {
	if strings.TrimSpace(number) == "" || utf8.RuneCountInString(number) > 20 {
		return ValidationError("Укажите непустой номер карты длиной до 20 символов.")
	}
	return nil
}

func validateCard(input domain.CardDetails) error {
	if err := validateCardNumber(input.CardNumber); err != nil {
		return err
	}
	if strings.TrimSpace(input.HolderName) == "" || utf8.RuneCountInString(input.HolderName) > 150 {
		return ValidationError("Укажите имя владельца длиной до 150 символов.")
	}
	if input.BirthDate != nil {
		date, err := time.Parse(time.DateOnly, *input.BirthDate)
		if err != nil || date.Year() < 1 {
			return ValidationError("Укажите дату рождения в формате ГГГГ-ММ-ДД.")
		}
	}
	return nil
}
