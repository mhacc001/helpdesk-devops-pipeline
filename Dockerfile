# ---- build stage: install dependencies into a virtualenv ----
FROM python:3.13-slim AS build
WORKDIR /build
RUN python -m venv /venv
ENV PATH="/venv/bin:$PATH"
COPY requirements.txt .
RUN pip install --no-cache-dir --upgrade pip && pip install --no-cache-dir -r requirements.txt \
    && pip uninstall -y pip   # the running app never needs pip

# ---- harden stage: patch OS packages, strip the installer, add a non-root user ----
FROM python:3.13-slim AS harden
# Trivy findings fixed here:
#  - libzstd1 HIGH CVE: apt-get upgrade pulls the patched Debian package
#  - pip (and ensurepip's bundled pip wheel) vendor old setuptools/urllib3/msgpack with HIGH CVEs;
#    the app never installs anything at runtime, so the installer is removed entirely
RUN apt-get update && apt-get upgrade -y --no-install-recommends && rm -rf /var/lib/apt/lists/* \
    && python -m pip uninstall -y pip && rm -rf /usr/local/lib/python3.13/ensurepip \
    && useradd --create-home --uid 10001 appuser
COPY --from=build /venv /venv
COPY app /srv/app

# ---- final image: flattened to ONE layer ----
# Deleting files in a later layer still ships them in the base image's lower layers.
# Copying the hardened filesystem onto scratch means the removed packages are really gone.
FROM scratch
COPY --from=harden / /
ARG APP_VERSION=dev
ENV PATH="/venv/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    LANG=C.UTF-8 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION}
WORKDIR /srv
USER appuser
EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health').status==200 else 1)"
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--access-logfile", "-", "app.wsgi:app"]
