import httpx

from app.medicine_reference.providers import OpenFdaProvider, us_name
from tests.conftest import VALID


def test_openfda_query_has_no_literal_plus():
    import asyncio

    seen = []

    def handler(request):
        seen.append(str(request.url))
        return httpx.Response(200, json={"results": []})

    async def run():
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            await OpenFdaProvider(client=client).search("ibuprofen")

    asyncio.run(run())
    assert "%2BOR%2B" not in seen[0]


def test_us_names():
    assert us_name("  Paracetamol ") == "acetaminophen"
    assert us_name("amoxicillin   clavulanate") == "amoxicillin clavulanate"


def _register(client, email):
    r = client.post("/api/auth/register", json={**VALID, "email": email})
    return {"Authorization": "Bearer " + r.json()["access_token"]}


def test_viewer_cannot_be_given_manage(client):
    owner = _register(client, "owner@example.com")
    viewer = _register(client, "viewer@example.com")
    circle = client.post("/api/family/circles", json={"name": "Home"}, headers=owner).json()["id"]
    code = client.post(f"/api/family/circles/{circle}/invitations",
                       json={"email": "viewer@example.com"}, headers=owner).json()["token"]
    member = client.post("/api/family/invitations/accept",
                         json={"token": code}, headers=viewer).json()["id"]
    r = client.patch(f"/api/family/circles/{circle}/members/{member}",
                     json={"can_view_medications": True, "can_manage_medications": True},
                     headers=owner)
    assert r.status_code == 422
