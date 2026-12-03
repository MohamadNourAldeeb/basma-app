from tests.conftest import auth

API = "/api/v1"
ADMIN_ONLY = [("get", "/persons"), ("post", "/persons"), ("get", "/users"), ("post", "/users"), ("get", "/audit"),
              ("get", "/stats/dashboard"), ("put", "/settings"), ("post", "/groups")]


def test_searcher_blocked_from_admin_routes(client, searcher):
    for method, path in ADMIN_ONLY:
        r = getattr(client, method)(f"{API}{path}", headers=auth(searcher["token"]), json={} if method != "get" else None) \
            if method != "get" else client.get(f"{API}{path}", headers=auth(searcher["token"]))
        assert r.status_code == 403, (method, path, r.status_code)
        assert r.json()["error"]["code"] == "FORBIDDEN"


def test_searcher_can_read_settings_and_groups(client, searcher):
    assert client.get(f"{API}/settings", headers=auth(searcher["token"])).status_code == 200
    assert client.get(f"{API}/groups", headers=auth(searcher["token"])).status_code == 200


def test_settings_validation(client, admin_token):
    body = {"visible_fields": {"name_group": True, "code_birth": True, "phone": False, "notes": False},
            "threshold": 60, "strong_threshold": 50}
    assert client.put(f"{API}/settings", headers=auth(admin_token), json=body).status_code == 422
    body["strong_threshold"] = 85
    r = client.put(f"{API}/settings", headers=auth(admin_token), json=body)
    assert r.status_code == 200 and r.json()["threshold"] == 60
    body.update(threshold=55, strong_threshold=80)
    body["visible_fields"]["phone"] = True
    client.put(f"{API}/settings", headers=auth(admin_token), json=body)


def test_audit_is_append_only_in_db(client, admin_token):
    import os

    import psycopg
    import pytest

    url = os.environ["DATABASE_URL"].replace("postgresql+asyncpg://", "postgresql://")
    with psycopg.connect(url) as conn:
        for sql in ("UPDATE audit_log SET summary = 'x'", "DELETE FROM audit_log", "TRUNCATE audit_log"):
            with pytest.raises(psycopg.errors.RaiseException):
                conn.execute(sql)
            conn.rollback()


def test_person_crud_and_validation(client, admin_token):
    h = auth(admin_token)
    g = client.post(f"{API}/groups", headers=h, json={"name": "المستودع"}).json()
    r = client.post(f"{API}/persons", headers=h, json={"full_name": "نور الدين فارس", "code": "004-1533",
                                                         "group_id": g["id"], "phone": "0900 000 118"})
    assert r.status_code == 201, r.text
    pid = r.json()["id"]
    assert r.json()["group"]["name"] == "المستودع"
    dup = client.post(f"{API}/persons", headers=h, json={"full_name": "آخر", "code": "004-1533"})
    assert dup.status_code == 409 and dup.json()["error"]["code"] == "CODE_EXISTS"
    bad = client.post(f"{API}/persons", headers=h, json={"full_name": "x", "code": "1", "phone": "<script>"})
    assert bad.status_code == 422
    r = client.patch(f"{API}/persons/{pid}", headers=h, json={"notes": "وردية مسائية"})
    assert r.status_code == 200 and r.json()["notes"] == "وردية مسائية"
    lst = client.get(f"{API}/persons", headers=h, params={"q": "نور", "page_size": 500})
    assert lst.status_code == 422  # page_size capped at 100
    lst = client.get(f"{API}/persons", headers=h, params={"q": "نور"})
    assert lst.json()["total"] >= 1
    like = client.get(f"{API}/persons", headers=h, params={"q": "%"})
    assert like.json()["total"] == 0  # LIKE wildcards are escaped
    assert client.delete(f"{API}/persons/{pid}", headers=h).status_code == 204
    assert client.get(f"{API}/persons/{pid}", headers=h).status_code == 404


def test_bad_uuid_and_unknown_route(client, admin_token):
    assert client.get(f"{API}/persons/not-a-uuid", headers=auth(admin_token)).status_code == 422
    r = client.get(f"{API}/nope", headers=auth(admin_token))
    assert r.status_code == 404 and r.json()["error"]["code"] == "NOT_FOUND"
