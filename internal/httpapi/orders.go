package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"strconv"

	"github.com/go-chi/chi/v5"
	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func (a *api) createOrder(w http.ResponseWriter, r *http.Request) {
	var request domain.NewOrder
	if !readJSON(w, r, &request, "Тело запроса должно содержать один JSON-объект по схеме заказа.") {
		return
	}
	order, err := a.orders.Create(r.Context(), request)
	if err != nil {
		writeOrderError(w, r, err)
		return
	}
	w.Header().Set("Location", fmt.Sprintf("/orders/%d", order.ID))
	writeJSON(w, http.StatusCreated, order)
}

func (a *api) order(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(chi.URLParam(r, "id"), 10, 64)
	if err != nil {
		badRequest(w, usecase.ErrInvalidOrderID.Error())
		return
	}
	order, err := a.orders.Get(r.Context(), id)
	if err != nil {
		writeOrderError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, order)
}

func writeOrderError(w http.ResponseWriter, r *http.Request, err error) {
	var invalid usecase.ValidationError
	switch {
	case errors.As(err, &invalid):
		badRequest(w, invalid.Error())
	case errors.Is(err, domain.ErrOrderNotFound):
		writeError(w, http.StatusNotFound, "order_not_found", "Заказ не найден.")
	case errors.Is(err, domain.ErrLoyaltyCardRequired):
		writeError(w, http.StatusUnprocessableEntity, "loyalty_card_required", "Для списания баллов укажите карту.")
	case errors.Is(err, domain.ErrPointsSpendingUnavailable):
		writeError(w, http.StatusNotImplemented, "points_spending_unavailable", "Списание баллов пока недоступно.")
	case errors.Is(err, domain.ErrStoreNotFound):
		writeError(w, http.StatusUnprocessableEntity, "store_not_found", "Точка не найдена.")
	case errors.Is(err, domain.ErrStoreClosed):
		writeError(w, http.StatusConflict, "store_closed", "Точка закрыта.")
	case errors.Is(err, domain.ErrMenuItemNotFound):
		writeError(w, http.StatusUnprocessableEntity, "menu_item_not_found", "Позиция меню не найдена.")
	case errors.Is(err, domain.ErrMenuItemUnavailable):
		writeError(w, http.StatusConflict, "menu_item_unavailable", "Одна из позиций снята с продажи.")
	case errors.Is(err, domain.ErrLoyaltyCardNotFound):
		writeError(w, http.StatusUnprocessableEntity, "loyalty_card_not_found", "Карта лояльности не найдена.")
	case errors.Is(err, domain.ErrInvalidOrder):
		badRequest(w, "Некорректный состав заказа.")
	case errors.Is(err, domain.ErrOrderOverflow):
		badRequest(w, "Сумма заказа или баллы превышают допустимый предел.")
	default:
		internalError(w, r, err)
	}
}
