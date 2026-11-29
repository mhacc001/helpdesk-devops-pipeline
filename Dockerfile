# ---- build stage: install dependencies into a virtualenv ----
FROM python:3.13-slim AS build
WORKDIR /build
RUN python -m venv /venv
ENV PATH="/venv/bin:$PATH"
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && pip install --no-cache-dir -r requirements.txt \
    && pip uninstall -y pip   # the running app never needs pip

# ---- runtime stage: small image, no build tools, non-root user ----
FROM python:3.13-slim
ARG APP_VERSION=dev
ENV PATH="/venv/bin:$PATH" \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION}
# Patch OS packages at build time (Trivy flagged a fixable HIGH CVE in libzstd1).
# Remove pip (and ensurepip's bundled pip wheel) from the runtime image: pip vendors old
# setuptools/urllib3/msgpack with HIGH CVEs, and an installer has no business in a production container.
RUN apt-get update && apt-get upgrade -y --no-install-recommends && rm -rf /var/lib/apt/lists/* \
    && python -m pip uninstall -y pip && rm -rf /usr/local/lib/python3.13/ensurepip \
    && useradd --create-home --uid 10001 appuser
WORKDIR /srv
COPY --from=build /venv /venv
COPY app ./app
USER appuser
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health').status==200 else 1)"
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app.wsgi:app"]
