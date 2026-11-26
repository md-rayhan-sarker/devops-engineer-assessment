"""Small web service used for the DevOps assessment.

Endpoints: GET / , GET /health , GET /metrics.
All configuration comes from environment variables; logs are JSON on stdout.
"""

from __future__ import annotations

import json
import logging
import os
import sys
import time
from collections.abc import AsyncIterator, Mapping
from contextlib import asynccontextmanager
from dataclasses import dataclass
from datetime import UTC, datetime

from fastapi import FastAPI, Request, Response
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

logger = logging.getLogger("app")

# --------------------------------------------------------------------------- config


@dataclass(frozen=True)
class Settings:
    port: int
    log_level: str
    environment: str
    version: str

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> Settings:
        env = os.environ if env is None else env
        return cls(
            port=int(env.get("PORT", "8080")),
            log_level=env.get("LOG_LEVEL", "INFO").upper(),
            environment=env.get("ENVIRONMENT", "local"),
            version=env.get("APP_VERSION", "dev"),
        )


settings = Settings.from_env()

# --------------------------------------------------------------------------- logging


class JsonFormatter(logging.Formatter):
    """One JSON object per line. Extra structured data goes in record.fields."""

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, object] = {
            "time": datetime.fromtimestamp(record.created, tz=UTC).isoformat(
                timespec="milliseconds"
            ),
            "level": record.levelname.lower(),
            "logger": record.name,
            "message": record.getMessage(),
        }
        fields = getattr(record, "fields", None)
        if fields:
            payload.update(fields)
        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)
        return json.dumps(payload, default=str)


def configure_logging(level: str) -> None:
    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(JsonFormatter())
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(level)
    # Route uvicorn's own logs through our handler instead of its default formatter.
    for name in ("uvicorn", "uvicorn.error"):
        lg = logging.getLogger(name)
        lg.handlers[:] = []
        lg.propagate = True


# --------------------------------------------------------------------------- metrics

REQUESTS = Counter("http_requests_total", "Total HTTP requests", ["method", "path", "status"])
ERRORS = Counter(
    "http_request_errors_total", "Total HTTP requests that ended in a 5xx", ["method", "path"]
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "path"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)

QUIET_PATHS = {"/health", "/metrics"}  # probes/scrapes are logged at DEBUG only

# --------------------------------------------------------------------------- app


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    logger.info(
        "startup",
        extra={"fields": {"environment": settings.environment, "version": settings.version}},
    )
    yield
    # Reached after uvicorn received SIGTERM and drained in-flight requests.
    logger.info("shutdown complete")


# Interactive docs are disabled: smaller attack surface, no unused routes.
app = FastAPI(
    title="devops-task",
    lifespan=lifespan,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)


@app.middleware("http")
async def observe(request: Request, call_next):  # type: ignore[no-untyped-def]
    start = time.perf_counter()
    status = 500  # stays 500 if the handler raises
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        elapsed = time.perf_counter() - start
        route = request.scope.get("route")
        # Use the route template, never the raw URL: bounded label cardinality.
        path = getattr(route, "path", "unmatched")
        if path != "/metrics":
            REQUESTS.labels(request.method, path, str(status)).inc()
            LATENCY.labels(request.method, path).observe(elapsed)
            if status >= 500:
                ERRORS.labels(request.method, path).inc()
        logger.log(
            logging.DEBUG if path in QUIET_PATHS else logging.INFO,
            "request",
            extra={
                "fields": {
                    "method": request.method,
                    "path": path,
                    "status": status,
                    "duration_ms": round(elapsed * 1000, 2),
                }
            },
        )


@app.get("/")
async def root() -> dict[str, str]:
    return {"message": "Hello from DevOps Task!", "status": "running", "version": settings.version}


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/metrics", include_in_schema=False)
async def metrics() -> Response:
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
