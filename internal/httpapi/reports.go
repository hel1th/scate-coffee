package httpapi

import (
	"net/http"
	"strconv"
	"time"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func readReportFilter(w http.ResponseWriter, r *http.Request) (domain.ReportFilter, bool) {
	q := r.URL.Query()
	var f domain.ReportFilter
	if q.Has("order") || q.Has("sort") {
		badRequest(w, "Порядок строк задан отчётом.")
		return f, false
	}
	page, ok := readPage(w, q, false)
	if !ok {
		return f, false
	}
	f.Limit, f.Offset = page.Limit, page.Offset
	for _, key := range []string{"from", "to"} {
		d, err := time.Parse(time.DateOnly, q.Get(key))
		if err != nil || d.Year() < 1 {
			badRequest(w, key+" должен быть датой в формате ГГГГ-ММ-ДД.")
			return f, false
		}
		if key == "from" {
			f.From = d
		} else {
			f.To = d
		}
	}
	if err := usecase.ValidateReportFilter(f); err != nil {
		badRequest(w, err.Error())
		return f, false
	}
	return f, true
}

func (a *api) averageCheck(w http.ResponseWriter, r *http.Request) {
	f, ok := readReportFilter(w, r)
	if !ok {
		return
	}
	rows, err := a.reports.AverageCheck(r.Context(), f)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, rows)
}

func (a *api) weeklyDynamics(w http.ResponseWriter, r *http.Request) {
	f, ok := readReportFilter(w, r)
	if !ok {
		return
	}
	rows, err := a.reports.WeeklyDynamics(r.Context(), f)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, rows)
}

func (a *api) pareto(w http.ResponseWriter, r *http.Request) {
	f, ok := readReportFilter(w, r)
	if !ok {
		return
	}
	id, err := strconv.ParseInt(r.URL.Query().Get("store_id"), 10, 64)
	if err != nil || id < 1 {
		badRequest(w, "store_id должен быть положительным целым числом.")
		return
	}
	rows, err := a.reports.Pareto(r.Context(), f, id)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, rows)
}
