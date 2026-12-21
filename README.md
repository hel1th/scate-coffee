# Coffee shop system

## Запуск

```bash
cp .env.example .env
make up
```

`make up` поднимает PostgreSQL, применяет миграции Goose и запускает API на
`http://127.0.0.1:8080`. Порт API меняется через `API_PORT` в `.env`.

```bash
curl http://127.0.0.1:8080/health
curl http://127.0.0.1:8080/ready
curl 'http://127.0.0.1:8080/menu?is_available=true'
```

## Пример заказа

На пустой базе после миграций можно один раз загрузить пример из
`db/seed/first_order.sql`. Он создаёт точку, меню и один заказ.

```bash
docker compose exec -T postgres psql -v ON_ERROR_STOP=1 < db/seed/first_order.sql
```

Для оформления нового заказа подставьте идентификаторы своей точки и доступной
позиции из меню. В примере оба идентификатора равны `1`. Демо-точка работает с
08:00 до 22:00 по Москве.

```bash
curl -i http://127.0.0.1:8080/orders \
  -H 'Content-Type: application/json' \
  -d '{"store_id":1,"items":[{"menu_item_id":1,"quantity":2}]}'
```

Адрес созданного заказа вернётся в заголовке `Location`. Для просмотра заказов
точки используйте `GET /orders?store_id=1`. Для отмены отправьте
`POST /orders/{id}/cancel`. При отмене списанные баллы возвращаются сразу,
а начисление сторнируется. Повторная отмена возвращает `409`.

## Карты и баллы

Создайте карту через `POST /loyalty-cards` с телом
`{"card_number":"000123","holder_name":"Ирина"}`. Полученный `id` передайте
в `loyalty_card_id` при оформлении заказа. Для списания добавьте
`points_to_spend` с целым числом баллов. Один балл даёт скидку в один рубль.
На карту начисляется 5% от суммы, оплаченной деньгами, с округлением вниз.

- `GET /loyalty-cards?card_number=000123` ищет карту по номеру.
- `GET /loyalty-cards/{id}/balance` показывает доступные баллы.
- `GET /loyalty-cards/{id}/movements` показывает историю и будущие начисления.
- `PUT /loyalty-cards/{id}` заменяет данные карты. Удалить через `DELETE` можно только карту без заказов.

Форматы запросов и фильтры описаны в [OpenAPI](api/openapi.yaml).

## Отчёты о продажах

Миграция `00011` создаёт функции отчётов и материализованное представление `mv_daily_revenue`. Миграция `00012` создаёт представление `v_employee_hours_daily`.

При обновлении старого стенда добавьте `API_DB_PASSWORD` из шаблона в свой `.env`, задайте пароль и пересоберите API командой `make build`.

### Подготовка контрольных данных

Для проверки аналитических запросов на контрольных данных выполните SQL-файлы строго в следующем порядке:

1. `reports_data.sql` — загружает контрольные данные для отчётов о продажах.
2. `16_analytics_data.sql` — добавляет данные для дополнительных аналитических запросов.
3. `01_refresh_mv.sql` — обновляет материализованное представление `mv_daily_revenue`.

```bash
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/seed/reports_data.sql
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/seed/16_analytics_data.sql
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/queries/01_refresh_mv.sql
```

Загрузку контрольных данных выполняйте один раз на подготовленной базе. SQL-файлы используют фиксированные идентификаторы записей, поэтому повторная загрузка без очистки данных может привести к конфликтам.

### Дополнительные представления

После применения миграций и загрузки необходимых данных создайте дополнительные представления:

```bash
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/queries/05_v_menu_sales_daily.sql
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/queries/12_v_order_totals.sql
docker compose exec -T postgres psql -X -v ON_ERROR_STOP=1 < db/queries/13_v_employee_hours_yearly.sql
```

Файлы создают следующие представления:

- `v_menu_sales_daily` — ежедневные продажи позиций меню.
- `v_order_totals` — итоговые суммы заказов с учётом списания бонусов.
- `v_employee_hours_yearly` — годовое количество отработанных часов сотрудников. Зависит от `v_employee_hours_daily`, создаваемого миграцией `00012`.

Для проверки отчётов используйте:

```bash
curl 'http://127.0.0.1:8080/reports/average-check?from=2026-12-07&to=2026-12-14'
curl 'http://127.0.0.1:8080/reports/weekly-dynamics?from=2026-11-23&to=2026-12-14'
curl 'http://127.0.0.1:8080/reports/pareto?store_id=1&from=2026-11-23&to=2026-12-14'
```

Для всех отчётов нужны даты `from` и `to` по Москве. Начало входит в период, конец исключён. Суммы в копейках. Учитываются только оформленные заказы со статусом `completed`. По умолчанию возвращается 20 строк, параметры `limit` (1–100) и `offset` применяются после расчёта показателей.

| Отчёт | Что показывает | Проверка на контрольных данных |
| --- | --- | --- |
| `average-check` | Выручка после списания баллов, число заказов, средний чек и доля точки | У точки 1 три заказа и средний чек 59 333 коп. |
| `weekly-dynamics` | Выручка, разница с прошлой неделей и место точки за каждые 7 дней от `from` | За неделю с 7 декабря точка 1 прибавила 128 000 коп. |
| `pareto` | Первые 80% продаж указанной точки по стоимости позиций до скидки | Капучино и круассан вместе дают 87,08% |

**После загрузки, оформления или отмены заказов** повторите команду `01_refresh_mv.sql` перед просмотром недельной динамики. Она обновляет сводку без блокировки чтения. Роль `coffee_api` может читать сводку. Обновляет её владелец базы. Два других отчёта сразу видят изменения.

## Ограничения

1. Начисленные баллы доступны через час. Если при отмене заказа баланс стал бы отрицательным, API возвращает `409`.

2. Смены сотрудника не пересекаются даже на разных точках. Интервал смены — `[начало, конец)`.

3. Цена и состав после оформления фиксируются.

## Три сценария для защиты

Выполняйте блоки по порядку в новой сессии PowerShell 7 из корня проекта.
Для демо используем отдельный проект Compose с настройками из `.env.example`.
Блоки создают круглосуточную точку, позицию меню и карту. Пример заказа выше
загружать не требуется.

```powershell
$env:POSTGRES_PORT = '25439'
$env:API_PORT = '28089'
$compose = 'compose', '-p', 'coffee-demo', '--env-file', '.env.example'
$ErrorActionPreference = 'Stop'
docker @compose up -d --wait --build
if ($LASTEXITCODE) { throw 'Не удалось запустить демостенд' }
$api = "http://127.0.0.1:$env:API_PORT"
$json = 'application/json; charset=utf-8'
$store = docker @compose exec -T postgres psql -qAt -v ON_ERROR_STOP=1 -c "INSERT INTO stores (address, start_time, end_time) VALUES ('Demo', '00:00+00', '24:00+00') RETURNING id"
$number = [guid]::NewGuid().ToString('N').Substring(0, 16)
$card = Invoke-RestMethod "$api/loyalty-cards" -Method Post -ContentType $json -Body (
    @{ card_number = $number; holder_name = 'Ирина' } | ConvertTo-Json)
$menu = @{ name = "Кофе $number"; price_kopecks = 200000; is_available = $true }
$item = Invoke-RestMethod "$api/menu" -Method Post -ContentType $json -Body ($menu | ConvertTo-Json)
```

### 1. Покупка с баллами

Первый заказ на 2 000 ₽ даёт 100 баллов. Чтобы пропустить час ожидания на
демонстрации, сдвинем время доступности только у этого начисления. Во втором
заказе спишем 80 баллов. Ожидаем `total_kopecks = 192000` и остаток 20 баллов.

```powershell
$buy = @{
    store_id = [long]$store
    loyalty_card_id = $card.id
    items = @(@{ menu_item_id = $item.id; quantity = 1 })
}
$first = Invoke-RestMethod "$api/orders" -Method Post -ContentType $json -Body ($buy | ConvertTo-Json -Depth 4)
docker @compose exec -T postgres psql -v ON_ERROR_STOP=1 -c "UPDATE bonus_movements SET available_at = now() WHERE order_id = $($first.id) AND kind = 'earn'"
$buy.points_to_spend = 80
$second = Invoke-RestMethod "$api/orders" -Method Post -ContentType $json -Body ($buy | ConvertTo-Json -Depth 4)
$second | Format-List id, points_spent, total_kopecks
Invoke-RestMethod "$api/loyalty-cards/$($card.id)/balance" | Format-List available_points
```

### 2. Отмена и возврат баллов

После отмены второго заказа его статус станет `cancelled`, доступный баланс вернётся к 100.

```powershell
Invoke-RestMethod "$api/orders/$($second.id)/cancel" -Method Post | Format-List id, status
Invoke-RestMethod "$api/loyalty-cards/$($card.id)/balance" | Format-List available_points
```

### 3. Изменение цены и история покупок

Новая цена в меню — 2 100 ₽. В первом заказе цена останется 2 000 ₽.

```powershell
$menu.price_kopecks = 210000
Invoke-RestMethod "$api/menu/$($item.id)" -Method Put -ContentType $json -Body ($menu | ConvertTo-Json) |
    Format-List id, price_kopecks
(Invoke-RestMethod "$api/orders/$($first.id)").items | Format-List menu_item_id, unit_price_kopecks
```

### Проверка и остановка стенда

Для интеграционных тестов задайте `TEST_DATABASE_URL` на тестовую БД с миграциями
от имени владельца. Тест отчётов создаёт данные и обновляет сводку в транзакции,
проверяет все три HTTP-обработчика под `coffee_api` и откатывает изменения.
Без этой переменной Go пропускает проверки с PostgreSQL.

```powershell
$db = Get-Content -Raw .env.example | ConvertFrom-StringData
$env:TEST_DATABASE_URL = "host=127.0.0.1 port=$env:POSTGRES_PORT user=$($db.POSTGRES_USER) password=$($db.POSTGRES_PASSWORD) dbname=$($db.POSTGRES_DB) sslmode=disable"
go test -count=1 -v ./...
docker @compose down
```
