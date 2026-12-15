package httpapi

import (
	"context"
	"encoding/json"
	"io"
	"io"
	"log/slog"
	"mime"
	"mime"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/hel1th/scate-coffee/internal/usecase"
	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

type api struct {
	menu   *usecase.Menu
	orders *usecase.Orders
	cards  *usecase.Cards
	ping   func(context.Context) error
	menu   *usecase.Menu
	orders *usecase.Orders
	cards  *usecase.Cards
	ping   func(context.Context) error
}

func New(menu *usecase.Menu, orders *usecase.Orders, cards *usecase.Cards, ping func(context.Context) error) http.Handler {
	a := &api{menu: menu, orders: orders, cards: cards, ping: ping}
	router := chi.NewRouter()
	router.Use(middleware.GetHead)

	router.Get("/healthz", a.health)
	router.Get("/ready", a.ready)

	router.Get("/menu", a.listMenu)
	router.Post("/menu", a.createMenuItem)
	router.Get("/menu/{id}", a.menuItem)
	router.Put("/menu/{id}", a.updateMenuItem)
	router.Delete("/menu/{id}", a.deleteMenuItem)

	router.Get("/orders", a.listOrders)
	router.Post("/orders", a.createOrder)
	router.Get("/orders/{id}", a.order)
	router.Post("/orders/{id}/cancel", a.cancelOrder)

	router.Get("/loyalty-cards", a.listCards)
	router.Post("/loyalty-cards", a.createCard)
	router.Get("/loyalty-cards/{id}", a.card)
	router.Put("/loyalty-cards/{id}", a.updateCard)
	router.Delete("/loyalty-cards/{id}", a.deleteCard)
	router.Get("/loyalty-cards/{id}/balance", a.cardBalance)
	router.Get("/loyalty-cards/{id}/movements", a.cardMovements)
	return router
}

func (a *api) health(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (a *api) ready(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if err := a.ping(ctx); err != nil {
	if err := a.ping(ctx); err != nil {
		writeError(w, http.StatusServiceUnavailable, "database_unavailable", "База данных недоступна.")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

type apiError struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

func readJSON(w http.ResponseWriter, r *http.Request, dst any, invalidMessage string) bool {
	contentType, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if contentType != "application/json" {
		writeError(w, http.StatusUnsupportedMediaType, "unsupported_media_type", "Отправьте запрос в формате application/json.")
		return false
	}
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<20))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(dst); err != nil || decoder.Decode(new(json.RawMessage)) != io.EOF {
		badRequest(w, invalidMessage)
		return false
	}
	return true
}

func readJSON(w http.ResponseWriter, r *http.Request, dst any, invalidMessage string) bool {
	contentType, _, _ := mime.ParseMediaType(r.Header.Get("Content-Type"))
	if contentType != "application/json" {
		writeError(w, http.StatusUnsupportedMediaType, "unsupported_media_type", "Отправьте запрос в формате application/json.")
		return false
	}
	decoder := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<20))
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(dst); err != nil || decoder.Decode(new(json.RawMessage)) != io.EOF {
		badRequest(w, invalidMessage)
		return false
	}
	return true
}

func writeJSON(w http.ResponseWriter, status int, value any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(value); err != nil {
		slog.Error("write HTTP response", "error", err)
	}
}

func writeError(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, apiError{Code: code, Message: message})
}

func badRequest(w http.ResponseWriter, message string) {
	writeError(w, http.StatusBadRequest, "invalid_request", message)
}

func internalError(w http.ResponseWriter, r *http.Request, err error) {
	slog.ErrorContext(r.Context(), "handle request", "method", r.Method, "path", r.URL.Path, "error", err)
	writeError(w, http.StatusInternalServerError, "internal_error", "Внутренняя ошибка сервера.")
}
