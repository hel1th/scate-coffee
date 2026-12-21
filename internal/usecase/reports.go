package usecase

import (
	"context"

	"github.com/hel1th/scate-coffee/internal/domain"
)

type Reports interface {
	AverageCheck(context.Context, domain.ReportFilter) ([]domain.AverageCheck, error)
	WeeklyDynamics(context.Context, domain.ReportFilter) ([]domain.WeeklyDynamics, error)
	Pareto(context.Context, domain.ReportFilter, int64) ([]domain.ParetoItem, error)
}

func ValidateReportFilter(f domain.ReportFilter) error {
	if err := validatePage(domain.Page{Limit: f.Limit, Offset: f.Offset}); err != nil {
		return err
	}
	return validatePeriod(domain.Period{From: &f.From, To: &f.To})
}
