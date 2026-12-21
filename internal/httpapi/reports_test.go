package httpapi

import (
	"encoding/json"
	"fmt"
	"testing"

	"github.com/hel1th/scate-coffee/internal/domain"
	"github.com/hel1th/scate-coffee/internal/postgres"
)

func TestReportParameters(t *testing.T) {
	handler := New(nil, nil, nil, nil, nil)
	for _, q := range []string{
		"", "from=2026-01-01", "to=2026-01-02", "from=2026-02-29&to=2026-03-01",
		"from=2026-01-01&to=2026-01-01", "from=2026-01-02&to=2026-01-01",
		"from=2026-01-01&to=2026-01-02&limit=101", "from=2026-01-01&to=2026-01-02&offset=-1",
	} {
		apiRequest(t, handler, "GET", "/reports/average-check?"+q, "", 400, "invalid_request")
	}
	for _, q := range []string{"", "&store_id=-1", "&store_id=abc"} {
		apiRequest(t, handler, "GET", "/reports/pareto?from=2026-01-01&to=2026-01-02"+q, "", 400, "invalid_request")
	}
}

func TestSalesReports(t *testing.T) {
	ctx := t.Context()
	tx, err := testPool(t).Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback(ctx)

	// Keep both the fixtures and the materialized view refresh inside this transaction.
	_, err = tx.Exec(ctx, `
        DO $$
        DECLARE
            shop bigint;
            card bigint;
            coffee bigint;
            cake bigint;
            tea bigint;
            sale bigint;
        BEGIN
            INSERT INTO stores(address,start_time,end_time)
                VALUES ('Reports test','00:00+00','24:00+00') RETURNING id INTO shop;
            INSERT INTO loyalty_cards(card_number,holder_name)
                VALUES ('test-' || txid_current(),'Test') RETURNING id INTO card;
            INSERT INTO menu(name,price) VALUES ('Coffee ' || shop,800.05) RETURNING id INTO coffee;
            INSERT INTO menu(name,price) VALUES ('Cake ' || shop,150) RETURNING id INTO cake;
            INSERT INTO menu(name,price) VALUES ('Tea ' || shop,50) RETURNING id INTO tea;

            sale := place_order(shop,ARRAY[ROW(tea,40)::order_item_input],card,0);
            UPDATE orders SET ordered_at='2001-01-25 00:00+03' WHERE id=sale;
            UPDATE bonus_movements SET available_at=now() WHERE order_id=sale;
            sale := place_order(shop,ARRAY[ROW(coffee,1),ROW(cake,1),ROW(tea,1)]::order_item_input[],card,50);
            UPDATE orders SET ordered_at='2001-01-31 21:00+00' WHERE id=sale;
            sale := place_order(shop,ARRAY[ROW(tea,1)::order_item_input]);
            UPDATE orders SET ordered_at='2001-02-01 20:59+00' WHERE id=sale;
            sale := place_order(shop,ARRAY[ROW(coffee,2)::order_item_input]);
            UPDATE orders SET ordered_at='2001-02-01 21:00+00' WHERE id=sale;
            sale := place_order(shop,ARRAY[ROW(cake,10)::order_item_input]);
            UPDATE orders SET ordered_at='2001-02-01 12:00+03' WHERE id=sale;
            PERFORM cancel_order(sale);
        END $$;
        REFRESH MATERIALIZED VIEW mv_daily_revenue;
        SET LOCAL ROLE coffee_api;`)
	if err != nil {
		t.Fatal(err)
	}
	handler := New(nil, nil, nil, postgres.New(tx), nil)
	const period = "?from=2001-02-01&to=2001-02-02"
	get := func(path string) []byte {
		t.Helper()
		return apiRequest(t, handler, "GET", "/reports/"+path, "", 200, "").Body.Bytes()
	}
	var avg []domain.AverageCheck
	if err := json.Unmarshal(get("average-check"+period), &avg); err != nil || len(avg) != 1 ||
		avg[0].StoreName != "Reports test" || avg[0].OrdersCount != 2 ||
		avg[0].TotalRevenueKopecks != 100005 || avg[0].AvgCheckKopecks != 50003 || avg[0].RevenueSharePercent != 100 {
		t.Fatalf("average check: %+v, %v", avg, err)
	}
	var weeks []domain.WeeklyDynamics
	if err := json.Unmarshal(get("weekly-dynamics?from=2001-01-25&to=2001-02-02&limit=1"), &weeks); err != nil || len(weeks) != 1 ||
		weeks[0].WeekStart != "2001-02-01" || weeks[0].StoreID != avg[0].StoreID || weeks[0].StoreRank != 1 ||
		weeks[0].WeeklyRevenueKopecks != 100005 || weeks[0].PrevWeekRevenueKopecks == nil || *weeks[0].PrevWeekRevenueKopecks != 200000 ||
		weeks[0].RevenueDiffKopecks == nil || *weeks[0].RevenueDiffKopecks != -99995 {
		t.Fatalf("weekly dynamics: %+v, %v", weeks, err)
	}
	var items []domain.ParetoItem
	path := fmt.Sprintf("pareto%s&store_id=%d", period, avg[0].StoreID)
	if err := json.Unmarshal(get(path), &items); err != nil || len(items) != 2 ||
		items[0].TotalRevenueKopecks != 80005 || items[0].SharePercent != 76.19 ||
		items[1].TotalRevenueKopecks != 15000 || items[1].CumulativePercent != 90.48 {
		t.Fatalf("pareto: %+v, %v", items, err)
	}
	if got := string(get(path + "&offset=2")); got != "[]\n" {
		t.Fatalf("expected empty page, got %s", got)
	}
}
