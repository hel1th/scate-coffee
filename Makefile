.PHONY: up build down ps logs clean seed seed-big views checks first second 

up:
	docker compose up -d --wait
	
build:
	docker compose up -d --wait --build

down:
	docker compose down

clean:
	docker compose down -v

ps:
	docker compose ps

logs:
	docker compose logs -f postgres

DB = docker compose exec -T postgres psql -Xq -v ON_ERROR_STOP=1
ORDERS ?= 100000
EMPTY_DB = SELECT NOT EXISTS (SELECT FROM stores UNION ALL SELECT FROM menu \
           UNION ALL SELECT FROM positions UNION ALL SELECT FROM loyalty_cards UNION ALL SELECT FROM audit_log)

# Контрольные данные для отчётов. Загружаем один раз на пустой базе.
seed: db/seed/reports_data.sql db/seed/16_analytics_data.sql
	@test "$$($(DB) -Atc "$(EMPTY_DB)")" = t || { echo "Для контрольных данных нужна пустая база."; exit 1; }
	@$(MAKE) --no-print-directory views
	@$(DB) < db/seed/reports_data.sql
	@$(DB) < db/seed/16_analytics_data.sql
	@$(DB) < db/queries/01_refresh_mv.sql

# Генератор очищает таблицы, включая журнал аудита.
seed-big: db/seed/generate_data.sql
	@$(MAKE) --no-print-directory views
	@$(DB) -v orders_count="$(ORDERS)" < db/seed/generate_data.sql
	@$(DB) < db/queries/01_refresh_mv.sql

# Для первого представления нужна миграция 00012.
views: db/queries/01_refresh_mv.sql db/queries/13_v_employee_hours_yearly.sql db/queries/05_v_menu_sales_daily.sql db/queries/12_v_order_totals.sql
	@$(DB) < db/queries/13_v_employee_hours_yearly.sql
	@$(DB) < db/queries/05_v_menu_sales_daily.sql
	@$(DB) < db/queries/12_v_order_totals.sql

PSQL = docker compose --progress quiet run --rm --no-deps -T \
       -v "$$PWD/db/checks:/checks:ro" -w /checks api-login psql -Xqw -v ON_ERROR_STOP=1
OWNER = $(PSQL) -f 01_data.sql
API = $(PSQL) -v api=1 -f 01_data.sql

checks:
	@echo "Карта и заказы"
	@$(API) -f 02_card.sql
	@echo "Смены"
	@$(OWNER) -f 03_shifts.sql
	@echo "Права API и откат заказа"
	@$(API) -f 04_api.sql
	@echo "Одновременное списание баллов"
	@$(MAKE) --no-print-directory -j2 first second
	@echo "Ограничения и аудит"
	@$(OWNER) -f 06_guards.sql
	@echo "Все проверки БД пройдены."

# Два подключения проверяют одновременное списание с одной карты.
first:
	@$(API) -f 05_first.sql

second:
	@$(API) -f 05_second.sql
