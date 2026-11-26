# syntax=docker/dockerfile:1.7
# Both stages share one pinned base so wheels built/installed in `builder` match the runtime.
ARG PYTHON_IMAGE=python:3.12.8-alpine3.21

# ---- builder: install dependencies into an isolated prefix ----
FROM ${PYTHON_IMAGE} AS builder
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- runtime: dependencies + app code only ----
FROM ${PYTHON_IMAGE}

ARG VERSION=dev
ARG GIT_SHA=unknown
ARG BUILD_DATE=unknown

LABEL org.opencontainers.image.title="devops-task" \
      org.opencontainers.image.description="Hello service with Prometheus metrics and JSON logs" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.revision="${GIT_SHA}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.source="https://github.com/md-rayhan-sarker/devops-engineer-assessment" \
      org.opencontainers.image.licenses="MIT"

# Fixed numeric UID/GID so Kubernetes runAsNonRoot can verify it without name lookup.
RUN addgroup -S -g 10001 app && adduser -S -u 10001 -G app -H -s /sbin/nologin app

COPY --from=builder /install /usr/local
WORKDIR /app
COPY app ./app

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=8080 \
    LOG_LEVEL=INFO \
    ENVIRONMENT=production \
    APP_VERSION=${VERSION}

USER 10001:10001
EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD ["python", "-m", "app.healthcheck"]

# Exec form: the Python process is PID 1 and receives SIGTERM directly.
ENTRYPOINT ["python", "-m", "app"]
