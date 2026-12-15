.PHONY: up build down ps logs clean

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
