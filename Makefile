.PHONY: up build down ps logs clean checks first second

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
