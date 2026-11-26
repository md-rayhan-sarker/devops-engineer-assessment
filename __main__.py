"""Entrypoint: `python -m app`.

uvicorn installs SIGTERM/SIGINT handlers: it stops accepting connections, waits up to
`timeout_graceful_shutdown` seconds for in-flight requests, then runs the lifespan shutdown.
Because the Docker ENTRYPOINT is in exec form this process is PID 1 and receives SIGTERM directly.
"""

import uvicorn

from app.main import app, configure_logging, settings

if __name__ == "__main__":
    configure_logging(settings.log_level)
    config = uvicorn.Config(
        app,
        host="0.0.0.0",  # noqa: S104 - container listens on all interfaces by design
        port=settings.port,
        log_config=None,  # keep our JSON logging
        access_log=False,  # we emit our own structured request log
        timeout_graceful_shutdown=10,
    )
    uvicorn.Server(config).run()
