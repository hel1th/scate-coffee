package httpapi

import (
	"crypto/rand"
	"encoding/json"
	"fmt"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/usecase"
)

func decodeResponse[T any](t *testing.T, response *httptest.ResponseRecorder) T {
	t.Helper()
	var result T
	if err := json.Unmarshal(response.Body.Bytes(), &result); err != nil {
		t.Fatalf("decode %s: %v", response.Body, err)
	}
	return result
}

func TestInvalidCardAndOrderRequests(t *testing.T) {
	handler := New(nil, usecase.NewOrders(nil), usecase.NewCards(nil), nil, nil)
	for _, path := range []string{
		"/loyalty-cards/0", "/loyalty-cards?card_number=", "/loyalty-cards/1/movements?limit=0",
		"/orders?status=draft", "/orders?store_id=0", "/orders?ordered_from=invalid",
		"/orders?ordered_from=2026-03-01T00:00:00Z&ordered_to=2026-02-01T00:00:00Z",
	} {
		apiRequest(t, handler, "GET", path, "", 400, "invalid_request")
	}
	for _, body := range []string{
		`{"card_number":"1","holder_name":" "}`,
		`{"card_number":"123456789012345678901","holder_name":"Ира"}`,
		`{"card_number":"1","holder_name":"Ира","birth_date":"2021-02-29"}`,
	} {
		apiRequest(t, handler, "POST", "/loyalty-cards", body, 400, "invalid_request")
	}
	apiRequest(t, handler, "POST", "/orders",
		`{"store_id":1,"points_to_spend":1,"items":[{"menu_item_id":1,"quantity":1}]}`, 422, "loyalty_card_required")
}

func TestCardCRUD(t *testing.T) {
	pool := testPool(t)
	handler := testHandler(pool)
	number := rand.Text()[:20]
	input := fmt.Sprintf(`{"card_number":%q,"holder_name":"Ира","birth_date":"2000-02-29"}`, number)
	response := apiRequest(t, handler, "POST", "/loyalty-cards", input, 201, "")
	card := decodeResponse[domain.LoyaltyCard](t, response)
	defer pool.Exec(t.Context(), "DELETE FROM loyalty_cards WHERE id = $1", card.ID)
	path := response.Header().Get("Location")
	if card.ID < 1 || path != fmt.Sprintf("/loyalty-cards/%d", card.ID) || card.BirthDate == nil || *card.BirthDate != "2000-02-29" {
		t.Fatalf("unexpected card: %s", response.Body)
	}
	apiRequest(t, handler, "POST", "/loyalty-cards", input, 409, "card_number_taken")
	list := apiRequest(t, handler, "GET", "/loyalty-cards?card_number="+number, "", 200, "")
	cards := decodeResponse[[]domain.LoyaltyCard](t, list)
	if len(cards) != 1 || cards[0].ID != card.ID || cards[0].CardNumber != number {
		t.Fatalf("unexpected card list: %s", list.Body)
	}
	updated := fmt.Sprintf(`{"card_number":%q,"holder_name":"Ирина"}`, number)
	apiRequest(t, handler, "PUT", path, updated, 200, "")
	got := decodeResponse[domain.LoyaltyCard](t, apiRequest(t, handler, "GET", path, "", 200, ""))
	if got.HolderName != "Ирина" || got.BirthDate != nil {
		t.Fatalf("unexpected updated card: %+v", got)
	}
	history := apiRequest(t, handler, "GET", path+"/movements", "", 200, "")
	if strings.TrimSpace(history.Body.String()) != "[]" {
		t.Fatalf("expected empty history: %s", history.Body)
	}
	apiRequest(t, handler, "DELETE", path, "", 204, "")
	for _, suffix := range []string{"", "/balance", "/movements"} {
		apiRequest(t, handler, "GET", path+suffix, "", 404, "loyalty_card_not_found")
	}
}

// Two concurrent purchases compete for 100 points. Only one may spend 80.
func TestSpendAndCancel(t *testing.T) {
	ctx := t.Context()
	pool := testPool(t)
	handler := testHandler(pool)
	var storeID, itemID int64
	if err := pool.QueryRow(ctx, `INSERT INTO stores (address, start_time, end_time)
		VALUES ('Test', '00:00+00', '24:00+00') RETURNING id`).Scan(&storeID); err != nil {
		t.Fatal(err)
	}
	defer pool.Exec(ctx, "DELETE FROM stores WHERE id = $1", storeID)
	if err := pool.QueryRow(ctx, "INSERT INTO menu (name, price) VALUES ($1, 2000) RETURNING id", rand.Text()).Scan(&itemID); err != nil {
		t.Fatal(err)
	}
	defer pool.Exec(ctx, "DELETE FROM menu WHERE id = $1", itemID)
	input := fmt.Sprintf(`{"card_number":%q,"holder_name":"Ира"}`, rand.Text()[:20])
	cardResponse := apiRequest(t, handler, "POST", "/loyalty-cards", input, 201, "")
	card := decodeResponse[domain.LoyaltyCard](t, cardResponse)
	cardPath := cardResponse.Header().Get("Location")
	defer pool.Exec(ctx, "DELETE FROM loyalty_cards WHERE id = $1", card.ID)
	defer pool.Exec(ctx, "DELETE FROM orders WHERE store_id = $1", storeID)
	defer pool.Exec(ctx, "DELETE FROM bonus_movements WHERE order_id IN (SELECT id FROM orders WHERE store_id = $1)", storeID)
	defer pool.Exec(ctx, "DELETE FROM bonus_movements WHERE kind = 'reversal' AND order_id IN (SELECT id FROM orders WHERE store_id = $1)", storeID)

	checkBalance := func(want int64) {
		t.Helper()
		response := apiRequest(t, handler, "GET", cardPath+"/balance", "", 200, "")
		balance := decodeResponse[domain.CardBalance](t, response)
		if balance.LoyaltyCardID != card.ID || balance.AvailablePoints != want {
			t.Fatalf("expected %d points, got %s", want, response.Body)
		}
	}
	buy := func(points int) string {
		return fmt.Sprintf(`{"store_id":%d,"loyalty_card_id":%d,"points_to_spend":%d,"items":[{"menu_item_id":%d,"quantity":1}]}`,
			storeID, card.ID, points, itemID)
	}
	first := apiRequest(t, handler, "POST", "/orders", buy(0), 201, "")
	earned := decodeResponse[domain.Order](t, first)
	if earned.PointsToEarn != 100 || earned.PointsAvailableAt == nil || earned.PointsAvailableAt.Sub(earned.OrderedAt) != time.Hour {
		t.Fatalf("unexpected accrual: %s", first.Body)
	}
	checkBalance(0)
	apiRequest(t, handler, "DELETE", cardPath, "", 409, "loyalty_card_in_use")
	apiRequest(t, handler, "POST", "/orders", buy(2001), 422, "discount_exceeds_subtotal")
	apiRequest(t, handler, "POST", "/orders", buy(80), 409, "insufficient_points")
	// Make only the test accrual available without waiting an hour.
	_, err := pool.Exec(ctx, "UPDATE bonus_movements SET available_at = now() WHERE order_id = $1", earned.ID)
	if err != nil {
		t.Fatal(err)
	}
	checkBalance(100)
	results := make(chan *httptest.ResponseRecorder, 2)
	for range 2 {
		go func() {
			req := httptest.NewRequest("POST", "/orders", strings.NewReader(buy(80)))
			req.Header.Set("Content-Type", "application/json")
			result := httptest.NewRecorder()
			handler.ServeHTTP(result, req)
			results <- result
		}()
	}
	success, conflict := <-results, <-results
	if success.Code != 201 {
		success, conflict = conflict, success
	}
	if success.Code != 201 || conflict.Code != 409 || decodeResponse[apiError](t, conflict).Code != "insufficient_points" {
		t.Fatalf("unexpected concurrent purchases: %s, %s", success.Body, conflict.Body)
	}
	spent := decodeResponse[domain.Order](t, success)
	if spent.TotalKopecks != 192000 || spent.PointsSpent != 80 || spent.PointsToEarn != 96 {
		t.Fatalf("unexpected discounted order: %s", success.Body)
	}
	checkBalance(20)
	apiRequest(t, handler, "POST", first.Header().Get("Location")+"/cancel", "", 409, "insufficient_points_for_cancellation")
	cancel := success.Header().Get("Location") + "/cancel"
	cancelled := decodeResponse[domain.Order](t, apiRequest(t, handler, "POST", cancel, "", 200, ""))
	if cancelled.Status != "cancelled" || cancelled.TotalKopecks != spent.TotalKopecks || cancelled.PointsSpent != 80 {
		t.Fatalf("cancellation changed original totals: %+v", cancelled)
	}
	apiRequest(t, handler, "POST", cancel, "", 409, "order_already_cancelled")
	checkBalance(100)

	path := fmt.Sprintf("/orders?store_id=%d&order=asc", storeID)
	list := decodeResponse[[]domain.OrderSummary](t, apiRequest(t, handler, "GET", path, "", 200, ""))
	if len(list) != 2 || list[0].ID != earned.ID || list[0].Status != "completed" || list[1].TotalKopecks != spent.TotalKopecks {
		t.Fatalf("unexpected orders after failed operations: %+v", list)
	}
	from := url.QueryEscape(spent.OrderedAt.Format(time.RFC3339Nano))
	page := apiRequest(t, handler, "GET", path+"&status=cancelled&limit=1&ordered_from="+from, "", 200, "")
	filtered := decodeResponse[[]domain.OrderSummary](t, page)
	if len(filtered) != 1 || filtered[0].ID != spent.ID {
		t.Fatalf("unexpected filtered orders: %s", page.Body)
	}
	history := apiRequest(t, handler, "GET", cardPath+"/movements?order=asc&available_from="+from, "", 200, "")
	moves := decodeResponse[[]domain.BonusMovement](t, history)
	if len(moves) != 4 || moves[0].BalanceAfter != 20 || moves[1].BalanceAfter != 100 ||
		moves[2].BalanceAfter != 100 || moves[3].BalanceAfter != 100 || moves[3].ReversesMovementID == nil {
		t.Fatalf("unexpected movement history: %s", history.Body)
	}
	apiRequest(t, handler, "POST", first.Header().Get("Location")+"/cancel", "", 200, "")
	checkBalance(0)
}
