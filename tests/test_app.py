import pytest

from app.main import create_app


@pytest.fixture()
def client(tmp_path):
    app = create_app(f"sqlite:///{tmp_path}/test.db")
    return app.test_client()


def test_health_ok(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json["database"] == "ok"


def test_create_and_list_ticket(client):
    r = client.post("/tickets", json={"title": "VPN drops every hour", "requester": "j.doe", "priority": "high"})
    assert r.status_code == 201
    assert r.json["status"] == "open"
    listed = client.get("/tickets").json
    assert len(listed) == 1 and listed[0]["title"] == "VPN drops every hour"


def test_rejects_missing_fields(client):
    assert client.post("/tickets", json={"title": ""}).status_code == 400


def test_rejects_bad_priority(client):
    r = client.post("/tickets", json={"title": "x", "requester": "y", "priority": "urgent!!"})
    assert r.status_code == 400


def test_status_update_and_filter(client):
    tid = client.post("/tickets", json={"title": "Reset MFA", "requester": "a.b"}).json["id"]
    client.post("/tickets", json={"title": "New laptop", "requester": "c.d"})
    assert client.patch(f"/tickets/{tid}", json={"status": "resolved"}).json["status"] == "resolved"
    assert len(client.get("/tickets?status=resolved").json) == 1
    assert len(client.get("/tickets?status=open").json) == 1


def test_update_unknown_ticket(client):
    assert client.patch("/tickets/999", json={"status": "closed"}).status_code == 404


def test_metrics(client):
    client.post("/tickets", json={"title": "Printer offline", "requester": "e.f"})
    body = client.get("/metrics").get_data(as_text=True)
    assert 'helpdesk_tickets{status="open"} 1' in body
