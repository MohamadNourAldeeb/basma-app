
# ---------- build stage: compile wheels (insightface needs a C compiler; the full image ships gcc) ----------
FROM python:3.11.11-bookworm AS build
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
WORKDIR /build
COPY requirements.txt requirements-dev.txt ./
RUN pip wheel --wheel-dir /wheels -r requirements-dev.txt

# ---------- runtime stage ----------
FROM python:3.11.11-slim-bookworm
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1 \
    HOME=/tmp MPLCONFIGDIR=/tmp/mpl NO_ALBUMENTATIONS_UPDATE=1 MODEL_ROOT=/models MEDIA_ROOT=/data/photos
RUN groupadd --system --gid 10001 basma \
    && useradd --system --uid 10001 --gid basma --no-create-home --shell /usr/sbin/nologin basma
ARG INSTALL_DEV=false
COPY requirements.txt requirements-dev.txt /tmp/req/
RUN --mount=type=bind,from=build,source=/wheels,target=/wheels \
    if [ "$INSTALL_DEV" = "true" ]; then REQ=/tmp/req/requirements-dev.txt; else REQ=/tmp/req/requirements.txt; fi \
    && pip install --no-index --find-links=/wheels -r "$REQ"
WORKDIR /app
COPY alembic.ini pytest.ini ./
COPY migrations ./migrations
COPY scripts ./scripts
COPY app ./app
COPY tests ./tests
# Writable data dirs owned by the app user; the code itself stays root-owned and read-only.
RUN mkdir -p /models /data/photos && chown -R basma:basma /models /data
USER basma
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=180s --retries=3 \
    CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=4).status == 200 else 1)"
ENTRYPOINT ["python", "-m", "app.entrypoint"]
