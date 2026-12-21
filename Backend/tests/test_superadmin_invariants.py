"""
Phase 01 (Task 1.4) — SuperAdmin Portal Security & Hardening Invariants (H-1…H-8).

Each invariant is encoded as a strict xfail test (`xfail(strict=True)`) until its
owning phase lands and flips it to passing:
  - H-1..H-4 -> Phase 02 (auth dependency on all routes, bcrypt cost>=12,
               single active session family, durable audit with before/after hash + request_id)
  - H-5      -> Phase 03 (no fabricated fallback telemetry on error; real HTTP 502 envelope)
  - H-7      -> Phase 04 (all list endpoints bounded with limit/offset, default 50, max 200)
  - H-6      -> Phase 07 (side-effect-free reads via superadmin_monitoring_service)
  - H-8      -> Phase 08 (/system-config drives Hermes caps, rate limiter & maintenance mode)
"""

from __future__ import annotations

import bcrypt
import pytest
from fastapi.routing import APIRoute
from fastapi.testclient import TestClient

from services import token_service


def _superadmin_headers(email: str = "admin_invariant@eklavya.ai") -> dict[str, str]:
    token = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email=email,
        name="Invariant Check Admin",
    )
    return {"Authorization": f"Bearer {token}"}


def _discover_protected_superadmin_routes(app) -> list[tuple[str, str]]:
    """Return (METHOD, path) for every /api/superadmin/* route except public exceptions."""
    public_paths = {"/api/superadmin/login", "/api/superadmin/public-stats"}
    discovered: list[tuple[str, str]] = []
    for route in app.routes:
        if not isinstance(route, APIRoute):
            continue
        if not route.path.startswith("/api/superadmin"):
            continue
        if route.path in public_paths:
            continue
        for method in sorted(route.methods or ()):
            if method in {"HEAD", "OPTIONS"}:
                continue
            discovered.append((method, route.path))
    return discovered


def _concrete_path(path: str) -> str:
    return (
        path.replace("{plan_id}", "premium_yearly")
        .replace("{question_id}", "q_invariant_probe")
        .replace("{report_id}", "rep_invariant_probe")
        .replace("{card_id}", "card_invariant_probe")
        .replace("{college_id}", "iit_bombay")
    )


def _check_h1(client: TestClient, app, _monkeypatch) -> None:
    """H-1: Every /api/superadmin/* route except /login and /public-stats returns 401 unauthenticated."""
    routes = _discover_protected_superadmin_routes(app)
    assert len(routes) >= 34
    failures: list[str] = []
    for method, path in routes:
        target = _concrete_path(path)
        kwargs = {}
        if method in {"POST", "PUT", "PATCH"} and "upload" not in path:
            kwargs["json"] = {}
        resp = client.request(method, target, **kwargs)
        if resp.status_code != 401:
            failures.append(f"{method} {path} -> {resp.status_code} (expected 401)")
    assert not failures, f"Unauthenticated routes without 401: {failures}"


def _check_h2(_client: TestClient, _app, monkeypatch) -> None:
    """H-2: Production requires SUPERADMIN_PASSWORD_HASH with bcrypt cost >= 12."""
    from core.config import load_settings, reset_settings_cache

    weak_hash = bcrypt.hashpw(b"StrongEnoughPass1!", bcrypt.gensalt(rounds=4)).decode("utf-8")
    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("TESTING_MODE", "false")
    monkeypatch.setenv("DEMO_SEEDING", "false")
    monkeypatch.setenv("REPOSITORY_BACKEND", "firestore")
    monkeypatch.setenv("SEED_ON_STARTUP", "false")
    monkeypatch.setenv("MOCK_PROVIDERS", "false")
    monkeypatch.setenv("JWT_SECRET", "a" * 40)
    monkeypatch.setenv("SUPERADMIN_PASSWORD_HASH", weak_hash)
    reset_settings_cache()
    try:
        with pytest.raises(RuntimeError, match="cost|bcrypt|12|SUPERADMIN_PASSWORD_HASH"):
            load_settings()
    finally:
        reset_settings_cache()


def _check_h3(client: TestClient, _app, _monkeypatch) -> None:
    """H-3: Single active session family — new superadmin login revokes prior superadmin token."""
    creds = {"email": "admin@eklavya.ai", "password": "SuperAdmin123!"}
    login_1 = client.post("/api/superadmin/login", json=creds)
    assert login_1.status_code == 200, login_1.text
    token_1 = login_1.json()["token"]

    login_2 = client.post("/api/superadmin/login", json=creds)
    assert login_2.status_code == 200, login_2.text
    token_2 = login_2.json()["token"]
    assert token_2 != token_1

    # Newer session stays valid; older session from prior login must be rejected.
    r2 = client.get("/api/superadmin/overview", headers={"Authorization": f"Bearer {token_2}"})
    assert r2.status_code == 200
    r1 = client.get("/api/superadmin/overview", headers={"Authorization": f"Bearer {token_1}"})
    assert r1.status_code == 401, "Prior superadmin session must be revoked on new login"


def _check_h4(client: TestClient, _app, _monkeypatch) -> None:
    """H-4: Mutating SuperAdmin calls write durable audit records with actor, action, target, before/after hash, UTC timestamp, request_id."""
    from utils.firebase_config import get_firestore_client

    resp = client.put(
        "/api/superadmin/system-config",
        headers=_superadmin_headers("audit_h4@eklavya.ai"),
        json={"free_daily_chat_cap": 6},
    )
    assert resp.status_code == 200, resp.text

    db = get_firestore_client()
    records = [
        (d.to_dict() or {})
        for d in db.collection("audit_events").stream()
        if (d.to_dict() or {}).get("actor") == "audit_h4@eklavya.ai"
    ]
    assert records, "Expected durable audit_events record"
    latest = sorted(records, key=lambda r: r.get("timestamp", ""))[-1]
    required_keys = {"actor", "action", "target", "before_hash", "after_hash", "timestamp", "request_id"}
    missing = required_keys - set(latest.keys())
    assert not missing, f"Audit record missing H-4 keys: {sorted(missing)}"


def _check_h5(client: TestClient, _app, monkeypatch) -> None:
    """H-5: No fabricated data paths — storage failure on /overview returns 502 with error envelope."""
    import routers.superadmin_router as sar

    monkeypatch.setattr(
        sar,
        "get_firestore_client",
        lambda: (_ for _ in ()).throw(RuntimeError("simulated firestore outage")),
    )
    resp = client.get("/api/superadmin/overview", headers=_superadmin_headers())
    assert resp.status_code == 502, f"Expected 502 error envelope on storage outage, got {resp.status_code}"
    body = resp.json()
    assert "error" in body and {"code", "message", "details", "request_id"} <= set(body["error"].keys())


def _check_h6(client: TestClient, _app, _monkeypatch) -> None:
    """H-6: Read endpoints are side-effect free and backed by the Phase 07 monitoring service."""
    import importlib
    from utils.firebase_config import get_firestore_client

    # Phase 07 introduces Backend/services/superadmin_monitoring_service.py as
    # the dedicated read-only delegator for all monitoring & assessment feeds.
    importlib.import_module("services.superadmin_monitoring_service")

    db = get_firestore_client()
    collections = ("diagnostic_tests", "test_submissions", "analytics_reports", "schedules", "parents", "children")
    before = {c: {d.id for d in db.collection(c).stream()} for c in collections}

    for path in (
        "/api/superadmin/overview",
        "/api/superadmin/public-stats",
        "/api/superadmin/assessments",
        "/api/superadmin/tests",
        "/api/superadmin/submissions",
        "/api/superadmin/analytics",
        "/api/superadmin/schedules",
    ):
        headers = {} if path.endswith("/public-stats") else _superadmin_headers()
        r = client.get(path, headers=headers)
        assert r.status_code == 200, f"GET {path} failed: {r.status_code}"

    after = {c: {d.id for d in db.collection(c).stream()} for c in collections}
    assert before == after, "Read endpoints created/modified Firestore documents"


def _check_h7(client: TestClient, _app, _monkeypatch) -> None:
    """H-7: All list endpoints enforce bounded pagination (default limit 50, max 200 -> 422 above 200)."""
    list_endpoints = (
        "/api/superadmin/users",
        "/api/superadmin/questions",
        "/api/superadmin/tests",
        "/api/superadmin/submissions",
        "/api/superadmin/analytics",
        "/api/superadmin/schedules",
        "/api/superadmin/assessments",
        "/api/superadmin/flashcards",
        "/api/superadmin/colleges",
    )
    headers = _superadmin_headers()
    for path in list_endpoints:
        ok = client.get(f"{path}?limit=50&offset=0", headers=headers)
        assert ok.status_code == 200, f"{path} failed with limit=50: {ok.status_code}"
        over = client.get(f"{path}?limit=201", headers=headers)
        assert over.status_code == 422, f"{path} accepted limit=201 (got {over.status_code}, expected 422)"


def _check_h8(client: TestClient, _app, _monkeypatch) -> None:
    """H-8: /system-config maintenance_mode=True enforces 503 at runtime on non-superadmin routes."""
    headers = _superadmin_headers()
    try:
        upd = client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={"maintenance_mode": True},
        )
        assert upd.status_code == 200, upd.text

        blocked = client.get("/api/onboarding/exams/available")
        assert blocked.status_code == 503, (
            f"Expected 503 under maintenance_mode=True, got {blocked.status_code}"
        )
    finally:
        client.put(
            "/api/superadmin/system-config",
            headers=headers,
            json={"maintenance_mode": False},
        )


INVARIANT_CHECKS = {
    "H-1": _check_h1,
    "H-2": _check_h2,
    "H-3": _check_h3,
    "H-4": _check_h4,
    "H-5": _check_h5,
    "H-6": _check_h6,
    "H-7": _check_h7,
    "H-8": _check_h8,
}


@pytest.mark.parametrize(
    "invariant_id",
    [
        pytest.param("H-1", marks=pytest.mark.xfail(strict=True, reason="Phase 02: demo-session lacks get_current_superadmin (D-01)")),
        pytest.param("H-2", marks=pytest.mark.xfail(strict=True, reason="Phase 02: bcrypt cost >= 12 not yet enforced on SUPERADMIN_PASSWORD_HASH")),
        pytest.param("H-3", marks=pytest.mark.xfail(strict=True, reason="Phase 02: single active superadmin session family not yet enforced")),
        "H-4",
        pytest.param("H-5", marks=pytest.mark.xfail(strict=True, reason="Phase 03: /overview returns 200 fallback instead of 502 error envelope")),
        "H-6",
        "H-7",
        "H-8",
    ],
)
def test_superadmin_invariant(invariant_id: str, client: TestClient, app, monkeypatch) -> None:
    """Verify SuperAdmin security & hardening invariants H-1…H-8."""
    INVARIANT_CHECKS[invariant_id](client, app, monkeypatch)
