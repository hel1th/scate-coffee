package postgres

import (
	"context"
	"errors"
	"fmt"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

func (s *Store) Cards(ctx context.Context, filter domain.CardFilter) ([]domain.LoyaltyCard, error) {
	query := fmt.Sprintf(listCards, sortDirection(filter.Descending))
	rows, err := s.pool.Query(ctx, query, filter.CardNumber, filter.Limit, filter.Offset)
	if err != nil {
		return nil, cardError(err)
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[domain.LoyaltyCard])
}

func (s *Store) Card(ctx context.Context, id int64) (domain.LoyaltyCard, error) {
	return readCard(s.pool.QueryRow(ctx, cardByID, id))
}

func (s *Store) CreateCard(ctx context.Context, input domain.CardDetails) (domain.LoyaltyCard, error) {
	return readCard(s.pool.QueryRow(ctx, insertCard, input.CardNumber, input.HolderName, input.BirthDate))
}

func (s *Store) UpdateCard(ctx context.Context, id int64, input domain.CardDetails) (domain.LoyaltyCard, error) {
	return readCard(s.pool.QueryRow(ctx, updateCard, id, input.CardNumber, input.HolderName, input.BirthDate))
}

func readCard(row pgx.Row) (domain.LoyaltyCard, error) {
	var card domain.LoyaltyCard
	if err := row.Scan(&card.ID, &card.CardNumber, &card.HolderName, &card.BirthDate); err != nil {
		return domain.LoyaltyCard{}, cardError(err)
	}
	return card, nil
}

func (s *Store) DeleteCard(ctx context.Context, id int64) error {
	result, err := s.pool.Exec(ctx, deleteCard, id)
	if err != nil {
		return cardError(err)
	}
	if result.RowsAffected() == 0 {
		return domain.ErrLoyaltyCardNotFound
	}
	return nil
}

func (s *Store) CardBalance(ctx context.Context, id int64) (domain.CardBalance, error) {
	var balance domain.CardBalance
	err := s.pool.QueryRow(ctx, cardBalance, id).Scan(&balance.LoyaltyCardID, &balance.AvailablePoints)
	if err != nil {
		return domain.CardBalance{}, cardError(err)
	}
	return balance, nil
}

func (s *Store) CardMovements(ctx context.Context, id int64, filter domain.MovementFilter) ([]domain.BonusMovement, error) {
	query := fmt.Sprintf(cardMovements, sortDirection(filter.Descending))
	var movements []domain.BonusMovement
	err := s.pool.QueryRow(ctx, query, id, filter.From, filter.To, filter.Limit, filter.Offset).Scan(&movements)
	if err != nil {
		return nil, cardError(err)
	}
	return movements, nil
}

func cardError(err error) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return domain.ErrLoyaltyCardNotFound
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		switch {
		case pgErr.Code == "23505" && pgErr.ConstraintName == "loyalty_cards_card_number_key":
			return domain.ErrCardNumberTaken
		case (pgErr.Code == "23001" || pgErr.Code == "23503") && pgErr.ConstraintName == "orders_loyalty_card_id_fkey":
			return domain.ErrCardInUse
		case pgErr.Code == "22021":
			return domain.ErrInvalidText
		}
	}
	return fmt.Errorf("loyalty card: %w", err)
}
