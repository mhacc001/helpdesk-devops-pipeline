.PHONY: test lint up down logs demo

test:            ## run unit tests
	pytest -v
lint:            ## lint with ruff
	ruff check .
up:              ## build and start the full stack
	docker compose up -d --build --wait
down:            ## stop and remove everything, including the database volume
	docker compose down -v
logs:
	docker compose logs -f
demo:            ## create a few tickets through the proxy
	curl -s -X POST localhost:8080/tickets -H 'Content-Type: application/json' -d '{"title":"VPN drops every hour","requester":"j.doe","priority":"high"}'; echo
	curl -s -X POST localhost:8080/tickets -H 'Content-Type: application/json' -d '{"title":"Reset MFA after phone change","requester":"a.martin","priority":"medium"}'; echo
	curl -s -X PATCH localhost:8080/tickets/2 -H 'Content-Type: application/json' -d '{"status":"resolved"}'; echo
	curl -s localhost:8080/metrics
