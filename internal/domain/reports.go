package domain

import "time"

type ReportFilter struct {
	From, To time.Time
	Limit    int
	Offset   int64
}

type AverageCheck struct {
	StoreID             int64   `json:"store_id"`
	StoreName           string  `json:"store_name"`
	TotalRevenueKopecks int64   `json:"total_revenue_kopecks"`
	OrdersCount         int64   `json:"orders_count"`
	AvgCheckKopecks     int64   `json:"avg_check_kopecks"`
	RevenueSharePercent float64 `json:"revenue_share_percent"`
}

type WeeklyDynamics struct {
	WeekStart              string `json:"week_start"`
	StoreID                int64  `json:"store_id"`
	StoreName              string `json:"store_name"`
	WeeklyRevenueKopecks   int64  `json:"weekly_revenue_kopecks"`
	PrevWeekRevenueKopecks *int64 `json:"prev_week_revenue_kopecks"`
	RevenueDiffKopecks     *int64 `json:"revenue_diff_kopecks"`
	StoreRank              int64  `json:"store_rank"`
}

type ParetoItem struct {
	MenuItemID          int64   `json:"menu_item_id"`
	MenuItemName        string  `json:"menu_item_name"`
	TotalRevenueKopecks int64   `json:"total_revenue_kopecks"`
	SharePercent        float64 `json:"share_percent"`
	CumulativePercent   float64 `json:"cumulative_percent"`
}
