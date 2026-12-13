package httpapi

import (
	"errors"
	"fmt"
	"net/http"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func (a *api) listCards(w http.ResponseWriter, r *http.Request) {
	query := r.URL.Query()
	page, ok := readPage(w, query, false)
	if !ok {
		return
	}
	filter := domain.CardFilter{Page: page}
	if query.Has("card_number") {
		number := query.Get("card_number")
		filter.CardNumber = &number
	}
	cards, err := a.cards.List(r.Context(), filter)
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, cards)
}

func (a *api) card(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidCardID)
	if !ok {
		return
	}
	card, err := a.cards.Get(r.Context(), id)
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}

const invalidCardBody = "Тело запроса должно содержать один JSON-объект по схеме карты."

func (a *api) createCard(w http.ResponseWriter, r *http.Request) {
	var input domain.CardDetails
	if !readJSON(w, r, &input, invalidCardBody) {
		return
	}
	card, err := a.cards.Create(r.Context(), input)
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	w.Header().Set("Location", fmt.Sprintf("/loyalty-cards/%d", card.ID))
	writeJSON(w, http.StatusCreated, card)
}

func (a *api) updateCard(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidCardID)
	if !ok {
		return
	}
	var input domain.CardDetails
	if !readJSON(w, r, &input, invalidCardBody) {
		return
	}
	card, err := a.cards.Update(r.Context(), id, input)
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, card)
}

func (a *api) deleteCard(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidCardID)
	if !ok {
		return
	}
	if err := a.cards.Delete(r.Context(), id); err != nil {
		writeCardError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (a *api) cardBalance(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidCardID)
	if !ok {
		return
	}
	balance, err := a.cards.Balance(r.Context(), id)
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, balance)
}

func (a *api) cardMovements(w http.ResponseWriter, r *http.Request) {
	id, ok := pathID(w, r, usecase.ErrInvalidCardID)
	if !ok {
		return
	}
	query := r.URL.Query()
	page, ok := readPage(w, query, true)
	if !ok {
		return
	}
	period, ok := readPeriod(w, query, "available_from", "available_to")
	if !ok {
		return
	}
	movements, err := a.cards.Movements(r.Context(), id, domain.MovementFilter{Page: page, Period: period})
	if err != nil {
		writeCardError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, movements)
}

func writeCardError(w http.ResponseWriter, r *http.Request, err error) {
	var invalid usecase.ValidationError
	switch {
	case errors.As(err, &invalid):
		badRequest(w, invalid.Error())
	case errors.Is(err, domain.ErrLoyaltyCardNotFound):
		writeError(w, http.StatusNotFound, "loyalty_card_not_found", "Карта лояльности не найдена.")
	case errors.Is(err, domain.ErrCardNumberTaken):
		writeError(w, http.StatusConflict, "card_number_taken", "Карта с таким номером уже существует.")
	case errors.Is(err, domain.ErrCardInUse):
		writeError(w, http.StatusConflict, "loyalty_card_in_use", "Карта привязана к заказу.")
	case errors.Is(err, domain.ErrInvalidText):
		badRequest(w, "Текст содержит недопустимые символы.")
	default:
		internalError(w, r, err)
	}
}
