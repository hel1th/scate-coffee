package httpapi

import (
	"crypto/rand"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/postgres"
	"github.com/hel1th/scate-coffee/internal/usecase"
	"github.com/jackc/pgx/v5/pgxpool"
)

func apiRequest(t *testing.T, handler http.Handler, method, path, body string, status int, code string) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(method, path, strings.NewReader(body))
	if body != "" {
		req.Header.Set("Content-Type", "application/json; charset=utf-8")
	}
	response := httptest.NewRecorder()
	handler.ServeHTTP(response, req)
	if response.Code != status {
		t.Fatalf("%s %s: got %d, want %d: %s", method, path, response.Code, status, response.Body)
	}
	if code != "" {
		var got apiError
		if err := json.Unmarshal(response.Body.Bytes(), &got); err != nil || got.Code != code {
			t.Fatalf("%s %s: expected error %s, got %s", method, path, code, response.Body)
		}
	}
	return response
}

func TestMenuInvalidRequests(t *testing.T) {
	handler := New(usecase.NewMenu(nil), nil, nil, nil, nil)
	for _, query := range []string{"sort=", "sort=unknown", "limit=0", "limit=101", "offset=-1"} {
		apiRequest(t, handler, "GET", "/menu?"+query, "", 400, "invalid_request")
	}
	for _, path := range []string{"/menu/0", "/menu/-1", "/menu/abc", "/menu/9223372036854775808"} {
		for _, method := range []string{"GET", "PUT", "DELETE"} {
			apiRequest(t, handler, method, path, "", 400, "invalid_request")
		}
	}
	apiRequest(t, handler, "POST", "/menu", "", 415, "unsupported_media_type")
	tooLong := strings.Repeat("я", 101)
	for _, body := range []string{
		`{"name":" ","price_kopecks":0,"is_available":false}`,
		`{"name":"Tea","is_available":false}`,
		`{"name":"Tea","price_kopecks":0}`,
		`{"name":"Tea","price_kopecks":-1,"is_available":true}`,
		`{"name":"Tea","price_kopecks":10000000000,"is_available":true}`,
		`{"name":"Tea","price_kopecks":1,"is_available":true,"description":null}`,
		`{"name":"Tea","price_kopecks":1,"is_available":true,"id":2}`,
		`{"name":"Tea","price_kopecks":1,"is_available":true} {}`,
		`{"name":"` + tooLong + `","price_kopecks":1,"is_available":true}`,
		`{"name":"Tea","nutrition_facts":"` + tooLong + `","price_kopecks":1,"is_available":true}`,
	} {
		apiRequest(t, handler, "POST", "/menu", body, 400, "invalid_request")
		apiRequest(t, handler, "PUT", "/menu/1", body, 400, "invalid_request")
	}
}

func testPool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	url := os.Getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("set TEST_DATABASE_URL to a migrated PostgreSQL test database")
	}
	pool, err := pgxpool.New(t.Context(), url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}

func testHandler(pool *pgxpool.Pool) http.Handler {
	store := postgres.New(pool)
	return New(usecase.NewMenu(store), usecase.NewOrders(store), usecase.NewCards(store), store, pool.Ping)
}

func TestMenuCRUD(t *testing.T) {
	ctx := t.Context()
	pool := testPool(t)
	handler := testHandler(pool)
	suffix := rand.Text()
	name := strings.Repeat("я", 100-len(suffix)) + suffix
	create := fmt.Sprintf(`{"name":%q,"description":"Чай","nutrition_facts":"5 ккал","price_kopecks":9999999999,"is_available":true}`, name)
	response := apiRequest(t, handler, "POST", "/menu", create, 201, "")
	var item domain.MenuItem
	if err := json.Unmarshal(response.Body.Bytes(), &item); err != nil || item.ID < 1 {
		t.Fatalf("invalid create response: %s", response.Body)
	}
	defer pool.Exec(ctx, "DELETE FROM menu WHERE id = $1", item.ID)
	path := fmt.Sprintf("/menu/%d", item.ID)
	if response.Header().Get("Location") != path || item.Name != name || item.PriceKopecks != 9_999_999_999 ||
		!item.IsAvailable || item.Description == nil || *item.Description != "Чай" ||
		item.NutritionFacts == nil || *item.NutritionFacts != "5 ккал" {
		t.Fatalf("unexpected create response: %v %s", response.Header(), response.Body)
	}
	apiRequest(t, handler, "POST", "/menu", create, 409, "menu_name_taken")
	updatedName := "Чай " + rand.Text()
	update := fmt.Sprintf(`{"name":%q,"price_kopecks":0,"is_available":false}`, updatedName)
	expected := domain.MenuItem{ID: item.ID, Name: updatedName}
	for _, response := range []*httptest.ResponseRecorder{
		apiRequest(t, handler, "PUT", path, update, 200, ""),
		apiRequest(t, handler, "GET", path, "", 200, ""),
	} {
		var got domain.MenuItem
		if err := json.Unmarshal(response.Body.Bytes(), &got); err != nil || got != expected {
			t.Fatalf("unexpected item after replacement: %s", response.Body)
		}
	}
	list := apiRequest(t, handler, "GET", "/menu?is_available=false&sort=id&order=desc&limit=1", "", 200, "")
	var items []domain.MenuItem
	if err := json.Unmarshal(list.Body.Bytes(), &items); err != nil || len(items) != 1 || items[0] != expected {
		t.Fatalf("unexpected filtered menu: %s", list.Body)
	}
	if response := apiRequest(t, handler, "DELETE", path, "", 204, ""); response.Body.Len() != 0 {
		t.Fatalf("unexpected delete response: %s", response.Body)
	}
	apiRequest(t, handler, "GET", path, "", 404, "menu_item_not_found")
	apiRequest(t, handler, "PUT", path, update, 404, "menu_item_not_found")
	apiRequest(t, handler, "DELETE", path, "", 404, "menu_item_not_found")
}

func TestMenuOrderHistory(t *testing.T) {
	ctx := t.Context()
	pool := testPool(t)
	handler := testHandler(pool)
	var storeID int64
	err := pool.QueryRow(ctx, `
		INSERT INTO stores (address, start_time, end_time)
		VALUES ('Test', '00:00+00', '24:00+00') RETURNING id`).Scan(&storeID)
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Exec(ctx, "DELETE FROM stores WHERE id = $1", storeID)

	name := "Кофе " + rand.Text()
	create := fmt.Sprintf(`{"name":%q,"price_kopecks":15005,"is_available":true}`, name)
	response := apiRequest(t, handler, "POST", "/menu", create, 201, "")
	var item domain.MenuItem
	if err := json.Unmarshal(response.Body.Bytes(), &item); err != nil {
		t.Fatal(err)
	}
	defer pool.Exec(ctx, "DELETE FROM menu WHERE id = $1", item.ID)
	path := response.Header().Get("Location")
	buy := fmt.Sprintf(`{"store_id":%d,"items":[{"menu_item_id":%d,"quantity":1}]}`, storeID, item.ID)
	sale := apiRequest(t, handler, "POST", "/orders", buy, 201, "")
	var order domain.Order
	if err := json.Unmarshal(sale.Body.Bytes(), &order); err != nil {
		t.Fatal(err)
	}
	defer pool.Exec(ctx, "DELETE FROM orders WHERE id = $1", order.ID)

	apiRequest(t, handler, "DELETE", path, "", 409, "menu_item_in_use")
	update := fmt.Sprintf(`{"name":%q,"price_kopecks":20000,"is_available":false}`, name)
	apiRequest(t, handler, "PUT", path, update, 200, "")
	apiRequest(t, handler, "POST", "/orders", buy, 409, "menu_item_unavailable")
	history := apiRequest(t, handler, "GET", sale.Header().Get("Location"), "", 200, "")
	var saved domain.Order
	if err := json.Unmarshal(history.Body.Bytes(), &saved); err != nil ||
		len(saved.Items) != 1 || saved.Items[0].UnitPriceKopecks != 15005 {
		t.Fatalf("unexpected order history: %s", history.Body)
	}
}
