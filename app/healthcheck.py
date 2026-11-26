import sys
from urllib.request import urlopen

if __name__ == "__main__":
    try:
        with urlopen("http://127.0.0.1:8080/health", timeout=2) as response:
            sys.exit(0 if response.status == 200 else 1)
    except Exception:
        sys.exit(1)
