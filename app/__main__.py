"""Run the application with `python -m app`."""

import uvicorn

from app.main import app, configure_logging, settings

if __name__ == "__main__":
    configure_logging(settings.log_level)
    uvicorn.Server(
        uvicorn.Config(
            app,
            host="0.0.0.0",
            port=settings.port,
            log_config=None,
            access_log=False,
            timeout_graceful_shutdown=10,
        )
    ).run()
