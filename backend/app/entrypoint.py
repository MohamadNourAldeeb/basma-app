"""Container entrypoint: migrate -> ensure model -> bootstrap admin -> exec uvicorn (no shell script, no CRLF issues)."""
import os
import subprocess
import sys


def run(*cmd: str) -> None:
    r = subprocess.run(cmd)
    if r.returncode != 0:
        sys.exit(r.returncode)


def main() -> None:
    run("alembic", "upgrade", "head")
    run(sys.executable, "scripts/download_models.py", os.environ.get("MODEL_NAME", "buffalo_l"))
    run(sys.executable, "-m", "app.cli", "bootstrap")
    args = [
        "uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000",
        "--workers", os.environ.get("WEB_WORKERS", "1"),
        "--proxy-headers", "--forwarded-allow-ips", os.environ.get("FORWARDED_ALLOW_IPS", "127.0.0.1"),
        "--no-server-header", "--timeout-keep-alive", "5", "--limit-concurrency", "200",
    ]
    os.execvp(args[0], args)


if __name__ == "__main__":
    main()
