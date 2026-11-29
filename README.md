# Help Desk DevOps Pipeline

A small IT help desk ticket API, packaged with **Docker** and shipped through a **GitHub Actions CI/CD pipeline**: lint, unit tests, image build, vulnerability scan, full-stack smoke test, and publish to GitHub Container Registry.

I built it to practice the DevOps side of IT operations: containerizing a service, running a multi-container stack, and making every change go through automated checks before it ships.

![CI/CD pipeline run](screenshots/ci-pipeline.png)

## What's in it

| Piece | What it does |
|---|---|
| `app/` | Flask API for help desk tickets (create, list, filter, update status) plus `/health` and Prometheus-style `/metrics` |
| `Dockerfile` | Multi-stage build, slim Python base, runs as a **non-root** user, built-in `HEALTHCHECK` |
| `docker-compose.yml` | 3 containers: **nginx** reverse proxy → **gunicorn/Flask** API → **PostgreSQL**. Database sits on an internal-only network, API container is read-only, startup waits on health checks |
| `nginx/nginx.conf` | Reverse proxy with security headers, hidden server version, request size limit |
| `.github/workflows/ci.yml` | 3-stage pipeline (below) |
| `tests/` | 7 pytest unit tests |

## The pipeline

```
push / pull request
   │
   ├─ 1. lint-and-test     ruff lint + 7 pytest tests
   │
   ├─ 2. build-scan-smoke  docker build (with layer cache)
   │                       Trivy scan: fails on fixable HIGH/CRITICAL CVEs
   │                       docker compose up --wait, then curl /health, create a ticket, check /metrics
   │
   └─ 3. publish           main branch only: push image to ghcr.io tagged :latest and :<commit sha>
```

A failed test, a fixable high-severity CVE, or a stack that doesn't come up healthy stops the release.

## Run it locally

```bash
docker compose up -d --build --wait     # or: make up
make demo                               # creates 2 tickets, resolves one, prints metrics
curl localhost:8080/tickets
docker compose down -v                  # or: make down
```

Unit tests without Docker:

```bash
pip install -r requirements-dev.txt
pytest -v
```

## API

| Method | Path | Body |
|---|---|---|
| GET | `/health` | — |
| GET | `/tickets?status=open` | — |
| POST | `/tickets` | `{"title": "...", "requester": "...", "priority": "low\|medium\|high\|critical"}` |
| PATCH | `/tickets/<id>` | `{"status": "open\|in_progress\|resolved\|closed"}` |
| GET | `/metrics` | — |

## Screenshots

See [`screenshots/`](screenshots/).

## Skills shown

Docker (multi-stage builds, non-root containers, health checks), Docker Compose (multi-service stack, internal networks, dependency ordering), CI/CD with GitHub Actions, container image scanning (Trivy), container registry (GHCR), nginx reverse proxy, PostgreSQL, Python/Flask, pytest, Linux.
