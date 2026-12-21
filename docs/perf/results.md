# Замеры производительности

Набор данных: `orders_count=25000` (~105 000 строк: `orders=25000`, `order_items=50000`, `shifts=16588`, `bonus_movements=8333`).

- **Индексы до:** существующие из миграций.
- **Индексы после:** `db/perf/indexes.sql`.
- Замеры: `EXPLAIN (ANALYZE, BUFFERS)`, PostgreSQL 18, Docker.

| Запрос | До (ms) | После (ms) | Buffers до (top) | Buffers после (top) | Что изменилось в плане |
|---|---:|---:|---|---|---|
| Средний чек (`01_avg_check.sql`) | 194.206 | 61.873 | shared hit=14832, dirtied=1 | shared hit=14669, read=93 | `Bitmap Index Scan` по `idx_orders_ordered_at` + `Seq Scan` по `order_items` → `Index Only Scan` по `idx_perf_orders_store_status_ordered_at`; подзапрос по бонусам пошёл через `idx_perf_bonus_movements_order_available` |
| Список заказов (`02_orders_list.sql`) | 10.303 | 9.195 | shared hit=551 | shared hit=570 | Небольшое ускорение; запрос с `LIMIT 50`, существующие индексы уже близки к оптимальным; новый индекс читает чуть больше страниц, но сокращает время |
| История по карте (`03_card_history.sql`) | 0.810 | 0.437 | shared hit=72 | shared hit=70, read=2 | Селективный запрос по одной карте; индекс по `bonus_movements(order_id, available_at, id)` дал ускорение; `read=2` — новые страницы индекса читались с диска |

## Выводы

- **Средний чек** — основной выигрыш: ~3.1x. Индекс `(status, ordered_at, id)` и индекс по `bonus_movements(order_id, available_at, id)` убрали `Seq Scan` по `order_items` и ускорили подзапрос скидки.
- **Список заказов** — выигрыш небольшой (~1.12x), потому что запрос уже ограничен `LIMIT 50` и существующие индексы почти достаточны. Индекс `(store_id, status, ordered_at DESC, id DESC)` помогает, но не радикально.
- **История по карте** — абсолютное время мало (0.8 → 0.4 ms), но индекс сокращает время примерно вдвое. Для одной карты селективность высокая.
- Индексы ускоряют чтение, но добавляют overhead на `INSERT/UPDATE`; для демо/замеров это приемлемо. При необходимости часть индексов можно сделать partial или убрать после замеров.