package httpapi

import (
	"net/http"
	"strconv"

	"github.com/hel1th/scate-coffee/internal/postgres"
)

func (a *api) menu(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	filter := postgres.MenuFilter{Limit: 20}
	if query.Has("is_available") {
		switch query.Get("is_available") {
		case "true", "false":
			available := query.Get("is_available") == "true"
			filter.Available = &available
		default:
			badRequest(w, "is_available должен быть true или false.")
			return
		}
	}
	if query.Has("sort") {
		filter.Sort = query.Get("sort")
		switch filter.Sort {
		case "id", "name", "price":
		default:
			badRequest(w, "sort должен быть id, name или price.")
			return
		}
	}
	if query.Has("order") {
		switch query.Get("order") {
		case "asc":
		case "desc":
			filter.Descending = true
		default:
			badRequest(w, "order должен быть asc или desc.")
			return
		}
	}
	if query.Has("limit") {
		limit, err := strconv.Atoi(query.Get("limit"))
		if err != nil || limit < 1 || limit > 100 {
			badRequest(w, "limit должен быть целым числом от 1 до 100.")
			return
		}
		filter.Limit = limit
	}
	if query.Has("offset") {
		offset, err := strconv.ParseInt(query.Get("offset"), 10, 64)
		if err != nil || offset < 0 {
			badRequest(w, "offset должен быть неотрицательным целым числом.")
			return
		}
		filter.Offset = offset
	}
	items, err := a.store.Menu(r.Context(), filter)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, items)
}
