import json
import logging

import pytest
from fastapi.testclient import TestClient

from app.main import JsonFormatter, Settings, app


@pytest.fixture(scope="module")
def client() -> TestClient:
    async def boom() -> None:
        raise RuntimeError("boom")

    app.add_api_route("/_boom", boom)
    return TestClient(app, raise_server_exceptions=False)


def test_root_returns_expected_payload(client):
    r = client.get("/")
    assert r.status_code == 200
    body = r.json()
    assert body["message"] == "Hello from DevOps Task!"
    assert body["status"] == "running"
    assert "version" in body


def test_health_ok(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_metrics_expose_required_series(client):
    client.get("/")
    r = client.get("/metrics")
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("text/plain")
    text = r.text
    assert "# TYPE http_requests_total counter" in text
    assert "# TYPE http_request_errors_total counter" in text
    assert "http_request_duration_seconds_bucket" in text
    assert 'http_requests_total{method="GET",path="/",status="200"}' in text


def test_unknown_paths_use_bounded_label(client):
    r = client.get("/some/random/scanner/path-12345")
    assert r.status_code == 404
    text = client.get("/metrics").text
    assert 'path="unmatched"' in text
    assert "path-12345" not in text


def test_server_errors_are_counted(client):
    r = client.get("/_boom")
    assert r.status_code == 500
    text = client.get("/metrics").text
    assert 'http_request_errors_total{method="GET",path="/_boom"} 1.0' in text
    assert 'http_requests_total{method="GET",path="/_boom",status="500"} 1.0' in text


def test_settings_defaults_and_overrides():
    d = Settings.from_env({})
    assert (d.port, d.log_level, d.environment, d.version) == (8080, "INFO", "local", "dev")
    o = Settings.from_env(
        {"PORT": "9000", "LOG_LEVEL": "debug", "ENVIRONMENT": "prod", "APP_VERSION": "1.2.3"}
    )
    assert (o.port, o.log_level, o.environment, o.version) == (9000, "DEBUG", "prod", "1.2.3")


def test_json_formatter_emits_parseable_structured_line():
    record = logging.LogRecord("app", logging.INFO, __file__, 1, "request", None, None)
    record.fields = {"path": "/", "status": 200}
    data = json.loads(JsonFormatter().format(record))
    assert data["level"] == "info"
    assert data["message"] == "request"
    assert data["path"] == "/"
    assert data["status"] == 200
    assert "time" in data
