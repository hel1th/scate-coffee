package httpapi

import (
	"errors"
	"fmt"
	"net/http"
	"strconv"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func (a *api) listOrders(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	page, ok := readPage(w, query, true)
	if !ok {
		return
	}
	period, ok := readPeriod(w, query, "ordered_from", "ordered_to")
	if !ok {
		return
	}
	filter := domain.OrderFilter{Page: page, Period: period}
	if query.Has("store_id") {
		id, err := strconv.ParseInt(query.Get("store_id"), 10, 64)
		if err != nil {
			badRequest(w, "store_id должен быть положительным целым числом.")
			return
		}
		filter.StoreID = &id
	}
	if query.Has("status") {
		status := query.Get("status")
		filter.Status = &status
	}
	orders, err := a.orders.List(r.Context(), filter)
	if err != nil {
		writeOrderError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, orders)
}

func (a *api) cancelOrder(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidOrderID)
	if !ok {
		return
	}
	order, err := a.orders.Cancel(r.Context(), id)
	if err != nil {
		writeOrderError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, order)
}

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
	id, ok := pathID(w, r, usecase.ErrInvalidOrderID)
	if !ok {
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
	case errors.Is(err, domain.ErrInsufficientPoints):
		writeError(w, http.StatusConflict, "insufficient_points", "На карте недостаточно баллов для списания.")
	case errors.Is(err, domain.ErrDiscountExceedsSubtotal):
		writeError(w, http.StatusUnprocessableEntity, "discount_exceeds_subtotal", "Скидка превышает сумму заказа.")
	case errors.Is(err, domain.ErrOrderAlreadyCancelled):
		writeError(w, http.StatusConflict, "order_already_cancelled", "Заказ уже отменён.")
	case errors.Is(err, domain.ErrInsufficientPointsForCancellation):
		writeError(w, http.StatusConflict, "insufficient_points_for_cancellation", "Для отмены заказа на карте недостаточно баллов.")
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
