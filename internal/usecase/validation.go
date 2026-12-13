package usecase

import "github.com/hel1th/scate-coffee/internal/domain"

type ValidationError string

func (e ValidationError) Error() string {
	return string(e)
}

const (
	ErrInvalidLimit  ValidationError = "limit должен быть целым числом от 1 до 100."
	ErrInvalidOffset ValidationError = "offset должен быть неотрицательным целым числом."
)

func validatePage(page domain.Page) error {
	if page.Limit < 1 || page.Limit > 100 {
		return ErrInvalidLimit
	}
	if page.Offset < 0 {
		return ErrInvalidOffset
	}
	return nil
}

func validatePeriod(period domain.Period) error {
	if period.From != nil && period.To != nil && !period.To.After(*period.From) {
		return ValidationError("Конец периода должен быть позже начала.")
	}
	return nil
}
