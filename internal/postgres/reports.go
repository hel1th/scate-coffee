package postgres

import (
	"context"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/jackc/pgx/v5"
)

func (s *Store) AverageCheck(ctx context.Context, f domain.ReportFilter) ([]domain.AverageCheck, error) {
	const query = `
        SELECT store_id, store_name, (total_revenue * 100)::bigint, orders_count,
               (avg_check * 100)::bigint, revenue_share_percent
        FROM report_average_check($1, $2)
        ORDER BY total_revenue DESC, store_id
        LIMIT $3 OFFSET $4`
	rows, err := s.pool.Query(ctx, query, f.From, f.To, f.Limit, f.Offset)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[domain.AverageCheck])
}

func (s *Store) WeeklyDynamics(ctx context.Context, f domain.ReportFilter) ([]domain.WeeklyDynamics, error) {
	const query = `
        SELECT to_char(week_start, 'YYYY-MM-DD'), store_id, store_name,
               (weekly_revenue * 100)::bigint, (prev_week_revenue * 100)::bigint,
               (revenue_diff * 100)::bigint, store_rank
        FROM report_weekly_dynamics($1, $2)
        ORDER BY week_start DESC, store_rank, store_id
        LIMIT $3 OFFSET $4`
	rows, err := s.pool.Query(ctx, query, f.From, f.To, f.Limit, f.Offset)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[domain.WeeklyDynamics])
}

func (s *Store) Pareto(ctx context.Context, f domain.ReportFilter, storeID int64) ([]domain.ParetoItem, error) {
	const query = `
        SELECT menu_item_id, menu_item_name, (total_revenue * 100)::bigint,
               share_percent, cumulative_percent
        FROM report_pareto($1, $2, $3)
        ORDER BY total_revenue DESC, menu_item_id
        LIMIT $4 OFFSET $5`
	rows, err := s.pool.Query(ctx, query, f.From, f.To, storeID, f.Limit, f.Offset)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, pgx.RowToStructByPos[domain.ParetoItem])
}
