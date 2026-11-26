.PHONY: install lint test run up monitoring down health
install:
	python -m venv .venv && . .venv/bin/activate && pip install -r requirements-dev.txt
lint:
	ruff check .
test:
	pytest
run:
	python -m app
up:
	docker compose up --build -d
monitoring:
	docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up --build -d
down:
	docker compose -f docker-compose.yml -f docker-compose.monitoring.yml down
health:
	./scripts/system_health.sh --help
