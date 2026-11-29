# Help Desk DevOps Pipeline

A small IT help desk ticket API, packaged with **Docker** and shipped through a **GitHub Actions CI/CD pipeline**: lint, unit tests, image build, vulnerability scan, full-stack smoke test, and publish to GitHub Container Registry.

I built it to practice the DevOps side of IT operations: containerizing a service, running a multi-container stack, and making every change go through automated checks before it ships.

![3 containers healthy](screenshots/01-compose-stack-healthy.png)

## What's in it

| Piece | What it does |
|---|---|
| `app/` | Flask API for help desk tickets (create, list, filter, update status) plus `/health` and Prometheus-style `/metrics` |
| `Dockerfile` | 3-stage build (deps → hardened runtime → flattened single layer), OS packages patched, pip removed, runs as a **non-root** user, built-in `HEALTHCHECK` |
| `docker-compose.yml` | 3 containers: **nginx** reverse proxy → **gunicorn/Flask** API → **PostgreSQL**. Database sits on an internal-only network, API container is read-only, startup waits on health checks |
| `nginx/nginx.conf` | Reverse proxy with security headers, hidden server version, request size limit |
| `.github/workflows/ci.yml` | 3-stage pipeline (below) |
| `tests/` | 7 pytest unit tests |
| `scripts/scan.sh` | Runs the same Trivy gate locally; `WHERE=1` prints the file path of each finding |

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

## What the vulnerability scan caught (and how I fixed it)

The first Trivy scan of the image **failed the gate** with fixable HIGH CVEs:

![Trivy blocks the first build](screenshots/03-trivy-blocks-2-high-cves.png)

| Finding | Root cause | Fix |
|---|---|---|
| `libzstd1` CVE-2026-124851 (HIGH) | Debian package in the base image was behind | `apt-get upgrade` in the image build |
| `setuptools` CVE-2025-47273 (HIGH), then `urllib3` and `msgpack` HIGHs | Not app dependencies: they are **vendored inside pip** (and inside ensurepip's bundled pip wheel) | The running app never installs anything, so pip and ensurepip are removed from the runtime image |
| Same findings still reported after deleting the files | Deleting a file in a later Docker layer does not remove it from the base image's lower layers, which still ship | Final stage copies the hardened filesystem onto `scratch`, so the image is **one flattened layer** |

Result: **0 HIGH / 0 CRITICAL**, stack still healthy:

![Trivy clean after fixes](screenshots/04-trivy-clean-after-fixes.png)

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

Runs below were done in Google Cloud Shell (Docker 29.9, Compose v5) with the same commands the pipeline uses.

**API through the nginx proxy:** health check, two tickets created, one resolved, metrics updated, security headers present

![API demo](screenshots/02-api-through-nginx.png)

**Lint and unit tests:** 7 of 7 passing

![Unit tests](screenshots/05-unit-tests-pass.png)

## Skills shown

Docker (multi-stage builds, image flattening, non-root containers, health checks), vulnerability remediation, Docker Compose (multi-service stack, internal networks, dependency ordering), CI/CD with GitHub Actions, container image scanning (Trivy), container registry (GHCR), nginx reverse proxy, PostgreSQL, Python/Flask, pytest, Linux.
