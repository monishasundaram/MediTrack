from tests.helpers import register

NEW = "BrandNewPassw0rd"


def test_profile_update(client):
    me = register(client)
    r = client.patch("/api/users/me", headers=me,
                     json={"full_name": "  Asha   Devi ", "phone": "+91 98765 43211"})
    assert r.status_code == 200, r.text
    assert r.json()["full_name"] == "Asha Devi"
    assert r.json()["phone"] == "+919876543211"
    bad = client.patch("/api/users/me", headers=me, json={"full_name": "A", "phone": "1"})
    assert bad.status_code == 422


def test_wrong_current_password_keeps_the_session(client):
    me = register(client)
    r = client.post("/api/users/me/password", headers=me,
                    json={"current_password": "nope", "new_password": NEW})
    assert r.status_code == 400
    assert client.get("/api/users/me", headers=me).status_code == 200


def test_changing_the_password_revokes_old_tokens(client):
    old = register(client)
    r = client.post("/api/users/me/password", headers=old,
                    json={"current_password": "Str0ngPassw0rd", "new_password": NEW})
    assert r.status_code == 200, r.text
    fresh = {"Authorization": f"Bearer {r.json()['access_token']}"}
    assert client.get("/api/users/me", headers=old).status_code == 401
    assert client.get("/api/users/me", headers=fresh).status_code == 200
    login = client.post("/api/auth/login",
                        json={"email": "asha@example.com", "password": NEW})
    assert login.status_code == 200


def test_logout_all_revokes_the_token(client):
    me = register(client)
    assert client.post("/api/users/me/logout-all", headers=me).status_code == 204
    assert client.get("/api/users/me", headers=me).status_code == 401
