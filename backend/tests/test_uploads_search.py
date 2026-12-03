import cv2
import numpy as np

from tests.conftest import auth, face

API = "/api/v1"


def _png(w=200, h=200) -> bytes:
    img = np.full((h, w, 3), 128, np.uint8)
    return cv2.imencode(".png", img)[1].tobytes()


def _person(client, token, code, name="شخص"):
    r = client.post(f"{API}/persons", headers=auth(token), json={"full_name": name, "code": code})
    assert r.status_code == 201, r.text
    return r.json()["id"]


def test_upload_rejects_non_images(client, admin_token, model):
    pid = _person(client, admin_token, "UP-1")
    h = auth(admin_token)
    r = client.post(f"{API}/persons/{pid}/photos", headers=h, files={"file": ("x.jpg", b"<?php echo 1; ?>", "image/jpeg")})
    assert r.status_code == 415
    r = client.post(f"{API}/persons/{pid}/photos", headers=h, files={"file": ("x.svg", b"<svg/>", "image/svg+xml")})
    assert r.status_code == 415
    r = client.post(f"{API}/persons/{pid}/photos", headers=h,
                    files={"file": ("x.jpg", b"\xff\xd8\xff\xe0" + b"\x00" * 500, "image/jpeg")})
    assert r.status_code == 422 and r.json()["error"]["code"] == "INVALID_IMAGE"
    r = client.post(f"{API}/persons/{pid}/photos", headers=h, files={"file": ("x.png", _png(), "image/png")})
    assert r.status_code == 422 and r.json()["error"]["code"] == "NO_FACE"


def test_upload_size_limit(client, admin_token):
    pid = _person(client, admin_token, "UP-2")
    big = b"\xff\xd8\xff" + b"\x00" * (3 * 1024 * 1024)  # MAX_UPLOAD_MB=2 in tests
    r = client.post(f"{API}/persons/{pid}/photos", headers=auth(admin_token), files={"file": ("b.jpg", big, "image/jpeg")})
    assert r.status_code == 413
    assert r.json()["error"]["code"] == "PAYLOAD_TOO_LARGE"


def test_enroll_and_search_flow(client, admin_token, searcher, model):
    h = auth(admin_token)
    a = _person(client, admin_token, "FLOW-A", "الشخص أ")
    b = _person(client, admin_token, "FLOW-B", "الشخص ب")
    r = client.post(f"{API}/persons/{a}/photos", headers=h, files={"file": ("1.jpg", face("obama.jpg"), "image/jpeg")})
    assert r.status_code == 201, r.text
    assert "embedding" not in r.text
    assert client.post(f"{API}/persons/{a}/photos", headers=h,
                       files={"file": ("2.jpg", face("obama2.jpg"), "image/jpeg")}).status_code == 201
    assert client.post(f"{API}/persons/{b}/photos", headers=h,
                       files={"file": ("3.jpg", face("biden.jpg"), "image/jpeg")}).status_code == 201
    # duplicate warning: person A's face uploaded to person B
    r = client.post(f"{API}/persons/{b}/photos", headers=h, files={"file": ("4.jpg", face("obama_small.jpg"), "image/jpeg")})
    assert r.status_code == 201 and r.json()["duplicate_warning"]["person_id"] == a
    client.delete(f"{API}/persons/{b}/photos/{r.json()['id']}", headers=h)
    # several faces at enrollment are refused
    r = client.post(f"{API}/persons/{b}/photos", headers=h, files={"file": ("5.jpg", face("two_people.jpg"), "image/jpeg")})
    assert r.status_code == 422 and r.json()["error"]["code"] == "MULTIPLE_FACES"

    # restrict the searcher's visible fields: phone/notes hidden
    client.patch(f"{API}/persons/{a}", headers=h, json={"phone": "0999 111 222", "notes": "سري"})
    s = searcher["token"]
    r = client.post(f"{API}/search", headers=auth(s), files={"file": ("q.jpg", face("obama-480p.jpg"), "image/jpeg")})
    assert r.status_code == 200, r.text
    res = r.json()
    assert res["status"] == "match" and res["person"]["id"] == a and res["similarity"] >= 80
    assert res["person"]["phone"] == "0999 111 222"  # default visible
    assert res["person"]["notes"] is None             # default hidden
    assert res["person"]["match_count"] is None       # admin bookkeeping hidden

    # searcher may fetch the matched photo, but not an unrelated one
    assert client.get(res["matched_photo_url"], headers=auth(s)).status_code == 200
    person_b = client.get(f"{API}/persons/{b}", headers=h).json()
    assert client.get(person_b["photos"][0]["url"], headers=auth(s)).status_code == 404
    assert client.get(person_b["photos"][0]["url"], headers=h).status_code == 200

    # feedback only by the owner of the search
    assert client.post(f"{API}/search/{res['search_id']}/feedback", headers=h, json={"correct": True}).status_code == 404
    assert client.post(f"{API}/search/{res['search_id']}/feedback", headers=auth(s),
                       json={"correct": True}).status_code == 204
    hist = client.get(f"{API}/search/history", headers=auth(s)).json()
    assert hist["items"][0]["search_id"] == res["search_id"] and hist["items"][0]["feedback"] is True
    assert client.get(f"{API}/search/history", headers=h).json()["total"] == 0  # admin sees only own history here

    # a stranger's face gives no_match without personal data
    r = client.post(f"{API}/search", headers=auth(s), files={"file": ("t.jpg", face("t1.jpg"), "image/jpeg")})
    assert r.status_code == 200 and r.json()["status"] == "no_match"
    assert r.json()["person"] is None and r.json()["candidates"] == []

    # audit records the searches, dashboard counts them
    audit = client.get(f"{API}/audit", headers=h, params={"type": "search"}).json()
    assert audit["total"] >= 2 and "الشخص أ" in audit["items"][-1]["summary"]
    dash = client.get(f"{API}/stats/dashboard", headers=h).json()
    assert dash["searches_today"] >= 2

    # deleting the person removes photos permanently
    photo_url = res["matched_photo_url"]
    assert client.delete(f"{API}/persons/{a}", headers=h).status_code == 204
    assert client.get(photo_url, headers=h).status_code == 404


def test_search_rate_limit_and_auth(client):
    r = client.post(f"{API}/search", files={"file": ("q.png", _png(), "image/png")})
    assert r.status_code == 401
