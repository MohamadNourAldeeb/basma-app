from tests.conftest import ADMIN_PW, auth, login

API = "/api/v1"


def test_health(client):
    r = client.get(f"{API}/health")
    assert r.status_code == 200
    assert r.json()["name"] == "Basma API"
    assert r.headers["x-content-type-options"] == "nosniff"
    assert "server" not in r.headers


def test_login_wrong_password(client):
    r = login(client, "admin", "wrong-password-123")
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "INVALID_CREDENTIALS"


def test_unknown_user_same_error(client):
    r = login(client, "nobody", "whatever-123456")
    assert r.status_code == 401
    assert r.json()["error"]["code"] == "INVALID_CREDENTIALS"


def test_lockout_after_failures(client, admin_token):
    client.post(f"{API}/users", headers=auth(admin_token), json={
        "username": "locky", "full_name": "x", "role": "searcher", "password": "Locky-Pass-123"})
    for _ in range(5):
        assert login(client, "locky", "bad-password-1").status_code == 401
    r = login(client, "locky", "Locky-Pass-123")  # even the right password is refused while locked
    assert r.status_code == 429
    assert r.json()["error"]["code"] == "TOO_MANY_ATTEMPTS"
    assert "retry-after" in r.headers


def test_me_requires_token(client, admin_token):
    assert client.get(f"{API}/auth/me").status_code == 401
    assert client.get(f"{API}/auth/me", headers=auth("garbage")).status_code == 401
    r = client.get(f"{API}/auth/me", headers=auth(admin_token))
    assert r.status_code == 200 and r.json()["role"] == "admin"


def test_forged_token_rejected(client):
    import jwt
    forged = jwt.encode({"sub": "00000000-0000-0000-0000-000000000000", "iss": "basma", "typ": "access",
                         "iat": 1, "exp": 9999999999, "ver": 0}, "not-the-secret-key-xxxxxxxxxxxxxxxxx",
                        algorithm="HS256")
    assert client.get(f"{API}/auth/me", headers=auth(forged)).status_code == 401
    none_alg = jwt.encode({"sub": "x", "iss": "basma"}, None, algorithm="none")
    assert client.get(f"{API}/auth/me", headers=auth(none_alg)).status_code == 401


def test_refresh_rotation_and_reuse_detection(client):
    t = login(client, "admin", ADMIN_PW).json()
    r1 = client.post(f"{API}/auth/refresh", json={"refresh_token": t["refresh_token"]})
    assert r1.status_code == 200
    new_refresh = r1.json()["refresh_token"]
    assert new_refresh != t["refresh_token"]
    # reuse of the old one is detected and kills the whole family, including the new token
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": t["refresh_token"]}).status_code == 401
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": new_refresh}).status_code == 401


def test_logout_revokes_refresh(client):
    t = login(client, "admin", ADMIN_PW).json()
    r = client.post(f"{API}/auth/logout", headers=auth(t["access_token"]), json={"refresh_token": t["refresh_token"]})
    assert r.status_code == 204
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": t["refresh_token"]}).status_code == 401


def test_disable_user_revokes_access(client, admin_token):
    r = client.post(f"{API}/users", headers=auth(admin_token), json={
        "username": "temp.user", "full_name": "مؤقت", "role": "searcher", "password": "Temp-User-Pass-1"})
    uid = r.json()["id"]
    t = login(client, "temp.user", "Temp-User-Pass-1").json()
    assert client.get(f"{API}/auth/me", headers=auth(t["access_token"])).status_code == 200
    assert client.patch(f"{API}/users/{uid}", headers=auth(admin_token), json={"is_active": False}).status_code == 200
    assert client.get(f"{API}/auth/me", headers=auth(t["access_token"])).status_code == 401
    assert client.post(f"{API}/auth/refresh", json={"refresh_token": t["refresh_token"]}).status_code == 401
    r = login(client, "temp.user", "Temp-User-Pass-1")
    assert r.status_code == 403 and r.json()["error"]["code"] == "ACCOUNT_DISABLED"


def test_admin_cannot_disable_or_demote_self(client, admin_token):
    me = client.get(f"{API}/auth/me", headers=auth(admin_token)).json()
    for body in ({"is_active": False}, {"role": "searcher"}):
        r = client.patch(f"{API}/users/{me['id']}", headers=auth(admin_token), json=body)
        assert r.status_code == 400 and r.json()["error"]["code"] == "CANNOT_CHANGE_SELF"


def test_weak_password_rejected(client, admin_token):
    for pw in ("short", "weakuser.x-1234567", "aaaaaaaaaaaa"):
        r = client.post(f"{API}/users", headers=auth(admin_token), json={
            "username": "weakuser.x", "full_name": "x", "role": "searcher", "password": pw})
        assert r.status_code == 422, pw


def test_change_password_revokes_sessions(client, admin_token):
    client.post(f"{API}/users", headers=auth(admin_token), json={
        "username": "chpw", "full_name": "x", "role": "searcher", "password": "Old-Password-11"})
    t = login(client, "chpw", "Old-Password-11").json()
    r = client.post(f"{API}/auth/change-password", headers=auth(t["access_token"]),
                    json={"current_password": "Old-Password-11", "new_password": "New-Password-22"})
    assert r.status_code == 204
    assert client.get(f"{API}/auth/me", headers=auth(t["access_token"])).status_code == 401
    assert login(client, "chpw", "New-Password-22").status_code == 200


def test_mass_assignment_rejected(client, admin_token):
    r = client.post(f"{API}/users", headers=auth(admin_token), json={
        "username": "massy", "full_name": "x", "role": "searcher", "password": "Massy-Pass-123", "is_active": False,
        "token_version": 99})
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "VALIDATION_ERROR"
    assert "Massy-Pass" not in r.text  # never echo submitted values
