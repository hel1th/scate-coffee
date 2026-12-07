package httpapi

import (
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"mime"
	"net/http"
	"strconv"

	"github.com/hel1th/scate-coffee/internal/postgres"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

type createOrderRequest struct {
	StoreID       int64                   `json:"store_id"`
	LoyaltyCardID *int64                  `json:"loyalty_card_id"`
	PointsToSpend int32                   `json:"points_to_spend"`
	Items         []postgres.NewOrderItem `json:"items"`
}

func (request createOrderRequest) validationError() string {
	if request.StoreID < 1 || len(request.Items) == 0 {
		return "Укажите положительный store_id и хотя бы одну позицию заказа."
	}
	if request.LoyaltyCardID != nil && *request.LoyaltyCardID < 1 {
		return "loyalty_card_id должен быть положительным целым числом."
	}
	if request.PointsToSpend < 0 {
		return "points_to_spend должен быть неотрицательным целым числом."
	}
	seen := make(map[int64]bool, len(request.Items))
	for _, item := range request.Items {
		if item.MenuItemID < 1 || item.Quantity < 1 {
			return "menu_item_id и quantity должны быть положительными целыми числами."
		}
		if seen[item.MenuItemID] {
			return "Укажите каждую позицию меню один раз, с нужным количеством."
		}
		seen[item.MenuItemID] = true
	}
	return ""
}

func (a *api) createOrder(w http.ResponseWriter, r *http.Request) {
	contentType, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if contentType != "application/json" {
		writeError(w, http.StatusUnsupportedMediaType, "unsupported_media_type", "Отправьте запрос в формате application/json.")
		return
	}
	var request createOrderRequest
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<20))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(&request); err != nil || decoder.Decode(new(json.RawMessage)) != io.EOF {
		badRequest(w, "Тело запроса должно содержать один JSON-объект по схеме заказа.")
		return
	}
	if message := request.validationError(); message != "" {
		badRequest(w, message)
		return
	}
	if request.PointsToSpend > 0 {
		if request.LoyaltyCardID == nil {
			writeError(w, http.StatusUnprocessableEntity, "loyalty_card_required", "Для списания баллов укажите карту.")
			return
		}
		writeError(w, http.StatusNotImplemented, "points_spending_unavailable", "Списание баллов пока недоступно.")
		return
	}
	order, err := a.store.CreateOrder(r.Context(), request.StoreID, request.Items, request.LoyaltyCardID)
	if err != nil {
		writeOrderError(w, r, err)
		return
	}
	w.Header().Set("Location", fmt.Sprintf("/orders/%d", order.ID))
	writeJSON(w, http.StatusCreated, order)
}

func (a *api) order(w http.ResponseWriter, r *http.Request) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil || id < 1 {
		badRequest(w, "id заказа должен быть положительным целым числом.")
		return
	}
	order, err := a.store.Order(r.Context(), id)
	if errors.Is(err, pgx.ErrNoRows) {
		writeError(w, http.StatusNotFound, "order_not_found", "Заказ не найден.")
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, order)
}

func writeOrderError(w http.ResponseWriter, r *http.Request, err error) {
	var pgErr *pgconn.PgError
	if !errors.As(err, &pgErr) {
		internalError(w, r, err)
		return
	}
	switch pgErr.Code {
	case "CF001":
		writeError(w, http.StatusUnprocessableEntity, "store_not_found", "Точка не найдена.")
	case "CF002":
		writeError(w, http.StatusConflict, "store_closed", "Точка закрыта.")
	case "CF003":
		writeError(w, http.StatusUnprocessableEntity, "menu_item_not_found", "Позиция меню не найдена.")
	case "CF004":
		writeError(w, http.StatusConflict, "menu_item_unavailable", "Одна из позиций снята с продажи.")
	case "CF005":
		writeError(w, http.StatusUnprocessableEntity, "loyalty_card_not_found", "Карта лояльности не найдена.")
	case "22023":
		badRequest(w, "Некорректный состав заказа.")
	case "22003":
		badRequest(w, "Сумма заказа или баллы превышают допустимый предел.")
	default:
		internalError(w, r, err)
	}
}
