"""Container HEALTHCHECK helper (no curl in the image). Exit 0 if /health returns 200."""

import os
import sys
import urllib.request

try:
    url = f"http://127.0.0.1:{os.environ.get('PORT', '8080')}/health"
    with urllib.request.urlopen(url, timeout=2) as resp:  # noqa: S310 - fixed loopback URL
        sys.exit(0 if resp.status == 200 else 1)
except Exception:
    sys.exit(1)
