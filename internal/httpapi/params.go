package httpapi

import (
	"net/http"
	"net/url"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func pathID(w http.ResponseWriter, r *http.Request, invalid usecase.ValidationError) (int64, bool) {
	id, err := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	if err != nil || id < 1 {
		badRequest(w, invalid.Error())
		return 0, false
	}
	return id, true
}

func readPage(w http.ResponseWriter, query url.Values, defaultDescending bool) (domain.Page, bool) {
	page := domain.Page{Limit: 20, Descending: defaultDescending}
	if query.Has("order") {
		switch query.Get("order") {
		case "asc", "desc":
			page.Descending = query.Get("order") == "desc"
		default:
			badRequest(w, "order должен быть asc или desc.")
			return domain.Page{}, false
		}
	}
	if query.Has("limit") {
		limit, err := strconv.Atoi(query.Get("limit"))
		if err != nil {
			badRequest(w, usecase.ErrInvalidLimit.Error())
			return domain.Page{}, false
		}
		page.Limit = limit
	}
	if query.Has("offset") {
		offset, err := strconv.ParseInt(query.Get("offset"), 10, 64)
		if err != nil {
			badRequest(w, usecase.ErrInvalidOffset.Error())
			return domain.Page{}, false
		}
		page.Offset = offset
	}
	return page, true
}

func readPeriod(w http.ResponseWriter, query url.Values, from, to string) (domain.Period, bool) {
	var period domain.Period
	for _, key := range []string{from, to} {
		if !query.Has(key) {
			continue
		}
		value, err := time.Parse(time.RFC3339, query.Get(key))
		if err != nil {
			badRequest(w, key+" должен быть датой и временем в формате RFC 3339.")
			return domain.Period{}, false
		}
		if key == from {
			period.From = &value
		} else {
			period.To = &value
		}
	}
	return period, true
}
