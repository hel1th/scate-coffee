package httpapi

import (
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"
	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func (a *api) listMenu(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	filter := domain.MenuFilter{Sort: "id", Limit: 20}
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
		if err != nil {
			badRequest(w, usecase.ErrInvalidLimit.Error())
			return
		}
		filter.Limit = limit
	}
	if query.Has("offset") {
		offset, err := strconv.ParseInt(query.Get("offset"), 10, 64)
		if err != nil {
			badRequest(w, usecase.ErrInvalidOffset.Error())
			return
		}
		filter.Offset = offset
	}
	items, err := a.menu.List(r.Context(), filter)
	if err != nil {
		writeMenuError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, items)
}

type optionalText struct {
	value *string
}

func (text *optionalText) UnmarshalJSON(data []byte) error {
	if err := json.Unmarshal(data, &text.value); err != nil {
		return err
	}
	if text.value == nil {
		return errors.New("expected a string")
	}
	return nil
}

type menuItemRequest struct {
	Name           string       `json:"name"`
	Description    optionalText `json:"description"`
	NutritionFacts optionalText `json:"nutrition_facts"`
	PriceKopecks   *int64       `json:"price_kopecks"`
	IsAvailable    *bool        `json:"is_available"`
}

func readMenuItem(w http.ResponseWriter, r *http.Request) (domain.MenuItem, bool) {
	var request menuItemRequest
	if !readJSON(w, r, &request, "Тело запроса должно содержать один JSON-объект по схеме позиции меню.") {
		return domain.MenuItem{}, false
	}
	if request.PriceKopecks == nil {
		badRequest(w, usecase.ErrInvalidPrice.Error())
		return domain.MenuItem{}, false
	}
	if request.IsAvailable == nil {
		badRequest(w, "Укажите is_available со значением true или false.")
		return domain.MenuItem{}, false
	}
	return domain.MenuItem{
		Name:           request.Name,
		Description:    request.Description.value,
		NutritionFacts: request.NutritionFacts.value,
		PriceKopecks:   *request.PriceKopecks,
		IsAvailable:    *request.IsAvailable,
	}, true
}

func menuItemID(w http.ResponseWriter, r *http.Request) (int64, bool) {
	id, err := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	if err != nil || id < 1 {
		badRequest(w, usecase.ErrInvalidMenuID.Error())
		return 0, false
	}
	return id, true
}

func (a *api) createMenuItem(w http.ResponseWriter, r *http.Request) {
	input, ok := readMenuItem(w, r)
	if !ok {
		return
	}
	item, err := a.menu.Create(r.Context(), input)
	if err != nil {
		writeMenuError(w, r, err)
		return
	}
	w.Header().Set("Location", fmt.Sprintf("/menu/%d", item.ID))
	writeJSON(w, http.StatusCreated, item)
}

func (a *api) menuItem(w http.ResponseWriter, r *http.Request) {
	id, ok := menuItemID(w, r)
	if !ok {
		return
	}
	item, err := a.menu.Get(r.Context(), id)
	if err != nil {
		writeMenuError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, item)
}

func (a *api) updateMenuItem(w http.ResponseWriter, r *http.Request) {
	id, ok := menuItemID(w, r)
	if !ok {
		return
	}
	input, ok := readMenuItem(w, r)
	if !ok {
		return
	}
	input.ID = id
	item, err := a.menu.Update(r.Context(), input)
	if err != nil {
		writeMenuError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, item)
}

func (a *api) deleteMenuItem(w http.ResponseWriter, r *http.Request) {
	id, ok := menuItemID(w, r)
	if !ok {
		return
	}
	if err := a.menu.Delete(r.Context(), id); err != nil {
		writeMenuError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func writeMenuError(w http.ResponseWriter, r *http.Request, err error) {
	var invalid usecase.ValidationError
	switch {
	case errors.As(err, &invalid):
		badRequest(w, invalid.Error())
	case errors.Is(err, domain.ErrMenuItemNotFound):
		writeError(w, http.StatusNotFound, "menu_item_not_found", "Позиция меню не найдена.")
	case errors.Is(err, domain.ErrMenuNameTaken):
		writeError(w, http.StatusConflict, "menu_name_taken", "Позиция с таким названием уже существует.")
	case errors.Is(err, domain.ErrMenuItemInUse):
		writeError(w, http.StatusConflict, "menu_item_in_use", "Позиция входит в заказ. Её можно снять с продажи.")
	case errors.Is(err, domain.ErrInvalidText):
		badRequest(w, "Текст содержит недопустимые символы.")
	default:
		internalError(w, r, err)
	}
}
