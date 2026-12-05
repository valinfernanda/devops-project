"""Unit tests: fast, no database, no network. They test one piece of logic in isolation."""

from fastapi.testclient import TestClient

from taskapi import main

client = TestClient(main.app)


def test_health_is_ok_without_database():
    # Liveness must NOT depend on the database: a DB outage should not restart the app.
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"


def test_ready_returns_503_when_database_is_down(monkeypatch):
    # "monkeypatch" replaces check_database with a fake that simulates a DB outage.
    monkeypatch.setattr(main, "check_database", lambda: False)
    response = client.get("/ready")
    assert response.status_code == 503
    assert response.json()["status"] == "not ready"


def test_ready_returns_200_when_database_is_up(monkeypatch):
    monkeypatch.setattr(main, "check_database", lambda: True)
    assert client.get("/ready").status_code == 200


def test_create_task_rejects_empty_title():
    # Validation happens in the schema, before any database code runs.
    response = client.post("/tasks", json={"title": ""})
    assert response.status_code == 422


def test_search_requires_a_query():
    assert client.get("/tasks/search").status_code == 422
    assert client.get("/tasks/search", params={"q": ""}).status_code == 422


def test_create_task_rejects_too_long_title():
    response = client.post("/tasks", json={"title": "x" * 201})
    assert response.status_code == 422


# ------------------------------------------------------------------ metrics (Phase 7)
def _count(method: str, route: str, status: str) -> float:
    """Current value of http_requests_total for one label combination (0 if never seen)."""
    from prometheus_client import REGISTRY

    labels = {"method": method, "route": route, "status": status}
    return REGISTRY.get_sample_value("http_requests_total", labels) or 0.0


def test_metrics_count_requests_by_route_template():
    before = _count("GET", "/tasks/search", "422")
    client.get("/tasks/search")  # 422: no database needed
    assert _count("GET", "/tasks/search", "422") == before + 1


def test_metrics_unknown_paths_share_one_label():
    # Two different unknown paths must NOT create two time series ("cardinality explosion").
    before = _count("GET", "unmatched", "404")
    client.get("/does-not-exist-1")
    client.get("/does-not-exist-2")
    assert _count("GET", "unmatched", "404") == before + 2


def test_metrics_exposition_has_build_info_and_histogram():
    from prometheus_client import generate_latest

    from taskapi.metrics import start_metrics_server

    start_metrics_server(0, "sha-test")  # port 0: only sets the version, no server
    client.get("/health")
    text = generate_latest().decode()
    assert 'taskapi_build_info{version="sha-test"} 1.0' in text
    assert 'http_request_duration_seconds_bucket{le="0.005",method="GET",route="/health"}' in text
