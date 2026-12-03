"""Integration tests against a real PostgreSQL (pgvector) + Redis.
Env: TEST_DATABASE_URL, TEST_REDIS_URL, optional MODEL_ROOT with buffalo_l and TEST_FACES_DIR with sample photos.
Inside Docker:  docker compose run --rm api-test   (see README)."""
import os
import pathlib
import shutil
import tempfile

import pytest

os.environ["ENV"] = "test"
os.environ["DATABASE_URL"] = os.environ["TEST_DATABASE_URL"]
os.environ["REDIS_URL"] = os.environ["TEST_REDIS_URL"]
os.environ.setdefault("JWT_SECRET", "test-" + "Qm9vZ2xlLXRlc3Qtc2VjcmV0LWtleS0xMjM0NTY3ODk")
os.environ["MEDIA_ROOT"] = tempfile.mkdtemp(prefix="basma-media-")
os.environ["RL_LOGIN_IP"] = "1000"
os.environ["RL_GLOBAL_IP"] = "100000"
os.environ["RL_SEARCH_USER"] = "1000"
os.environ["MAX_UPLOAD_MB"] = "2"

ADMIN_PW = "Root-Test-Pass-91"
FACES = pathlib.Path(os.environ.get("TEST_FACES_DIR", pathlib.Path(__file__).parent / "faces"))


def _reset_db():
    # Safety: this drops the whole schema, so only ever run it against a *_test database.
    if not os.environ["DATABASE_URL"].split("?")[0].rstrip("/").endswith("_test"):
        raise RuntimeError("TEST_DATABASE_URL must point to a database whose name ends with _test")
    from alembic import command
    from alembic.config import Config
    from sqlalchemy import create_engine, text

    url = os.environ["DATABASE_URL"].replace("+asyncpg", "+psycopg")
    eng = create_engine(url)
    with eng.begin() as c:
        c.execute(text("DROP SCHEMA public CASCADE; CREATE SCHEMA public;"))
    eng.dispose()
    cfg = Config(str(pathlib.Path(__file__).parent.parent / "alembic.ini"))
    cfg.set_main_option("script_location", str(pathlib.Path(__file__).parent.parent / "migrations"))
    command.upgrade(cfg, "head")


@pytest.fixture(scope="session")
def app():
    _reset_db()
    import redis as sync_redis

    sync_redis.from_url(os.environ["REDIS_URL"]).flushdb()
    from app.face import engine
    from app.main import app as fastapi_app

    model_dir = pathlib.Path(os.environ.get("MODEL_ROOT", "/models")) / "models" / "buffalo_l"
    if (model_dir / "w600k_r50.onnx").exists():
        engine.load()
    yield fastapi_app
    shutil.rmtree(os.environ["MEDIA_ROOT"], ignore_errors=True)


@pytest.fixture(scope="session")
def client(app):
    from fastapi.testclient import TestClient

    from app.cli import create_admin

    with TestClient(app) as c:
        msg = c.portal.call(create_admin, "admin", "المشرف", ADMIN_PW)
        assert "created" in msg, msg
        yield c


def login(client, username, password):
    r = client.post("/api/v1/auth/login", json={"username": username, "password": password})
    return r


def auth(token):
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="session")
def admin_token(client):
    r = login(client, "admin", ADMIN_PW)
    assert r.status_code == 200, r.text
    return r.json()["access_token"]


@pytest.fixture(scope="session")
def searcher(client, admin_token):
    r = client.post("/api/v1/users", headers=auth(admin_token),
                    json={"username": "searcher1", "full_name": "باحث", "role": "searcher",
                          "password": "Searcher-Pass-77"})
    assert r.status_code == 201, r.text
    t = login(client, "searcher1", "Searcher-Pass-77").json()
    return {"id": r.json()["id"], "token": t["access_token"], "refresh": t["refresh_token"]}


def face(name: str) -> bytes:
    p = FACES / name
    if not p.exists():
        pytest.skip(f"sample face {name} not available")
    return p.read_bytes()


def model_ready() -> bool:
    from app.face import engine
    return engine.ready


@pytest.fixture
def model(app):
    from app.face import engine
    if not engine.ready:
        pytest.skip("face model not available")
    return engine
