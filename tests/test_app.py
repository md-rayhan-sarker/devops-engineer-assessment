import json
import logging

from fastapi.testclient import TestClient

from app.main import JsonFormatter, Settings, app


async def boom() -> None:
    raise RuntimeError("boom")


app.add_api_route("/_boom", boom)
client = TestClient(app, raise_server_exceptions=False)


def test_root_returns_expected_payload():
    response = client.get("/")
    assert response.status_code == 200
    body = response.json()
    assert body == {
        "message": "Hello from DevOps Task!",
        "status": "running",
        "version": body["version"],
    }


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_metrics():
    client.get("/")
    response = client.get("/metrics")
    assert response.status_code == 200
    text = response.text
    assert "# TYPE http_requests_total counter" in text
    assert "# TYPE http_request_errors_total counter" in text
    assert "http_request_duration_seconds_bucket" in text


def test_unknown_path_is_bounded():
    client.get("/scanner/path-12345")
    text = client.get("/metrics").text
    assert 'path="unmatched"' in text
    assert "path-12345" not in text


def test_server_error_is_counted():
    response = client.get("/_boom")
    assert response.status_code == 500
    text = client.get("/metrics").text
    assert 'http_request_errors_total{method="GET",path="/_boom"} 1.0' in text


def test_settings():
    defaults = Settings.from_env({})
    assert (
        defaults.port,
        defaults.log_level,
        defaults.environment,
        defaults.version,
    ) == (8080, "INFO", "local", "dev")


def test_json_formatter():
    record = logging.LogRecord("app", logging.INFO, __file__, 1, "request", (), None)
    record.fields = {"path": "/", "status": 200}
    payload = json.loads(JsonFormatter().format(record))
    assert payload["level"] == "info"
    assert payload["path"] == "/"


def test_logging_configuration_and_lifespan():
    import asyncio

    from app.main import app, configure_logging

    configure_logging("WARNING")

    async def exercise_lifespan():
        async with app.router.lifespan_context(app):
            pass

    asyncio.run(exercise_lifespan())
