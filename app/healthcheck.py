import os
import sys
from urllib.request import urlopen

if __name__ == "__main__":
    port = os.environ.get("PORT", "8080")
    try:
        with urlopen(f"http://127.0.0.1:{port}/health", timeout=2) as response:
            sys.exit(0 if response.status == 200 else 1)
    except Exception:
        sys.exit(1)
