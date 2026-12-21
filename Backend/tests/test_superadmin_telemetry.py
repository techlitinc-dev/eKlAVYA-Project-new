"""SuperAdmin Telemetry, Public Stats & Demo Session Tests (Phase 03 / Task 10.1)."""

from __future__ import annotations

from fastapi.testclient import TestClient

from services import token_service


def _superadmin_headers(email: str = "admin@eklavya.ai") -> dict[str, str]:
    token = token_service.generate_superadmin_access_token(
        admin_id="superadmin_test",
        email=email,
        name="SuperAdmin Test",
    )
    return {"Authorization": f"Bearer {token}"}


def _role_headers(user_id: str, role: str) -> dict[str, str]:
    if role == "parent":
        token = token_service.generate_access_token(
            parent_id=user_id, email=f"{user_id}@test.local"
        )
    else:
        token = token_service.generate_student_access_token(
            child_id=user_id,
            username=user_id,
            name="Test Student",
        )
    return {"Authorization": f"Bearer {token}"}


class TestOverview:
    def test_overview_requires_superadmin_role(self, client: TestClient) -> None:
        assert client.get("/api/superadmin/overview").status_code == 401
        assert (
            client.get(
                "/api/superadmin/overview",
                headers=_role_headers("parent_1", "parent"),
            ).status_code
            == 403
        )
        assert (
            client.get(
                "/api/superadmin/overview",
                headers=_role_headers("student_1", "student"),
            ).status_code
            == 403
        )

    def test_overview_returns_truthful_counts_and_health(self, client: TestClient) -> None:
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        expected_parents = len(list(db.collection("parents").stream()))
        expected_students = len(list(db.collection("children").stream()))

        resp = client.get("/api/superadmin/overview", headers=_superadmin_headers())
        assert resp.status_code == 200, resp.text
        body = resp.json()

        assert body["status"] is True
        assert body["kpis"]["total_parents"] == expected_parents
        assert body["kpis"]["total_students"] == expected_students
        assert isinstance(body["kpis"]["total_pyq_questions"], int)
        assert isinstance(body["distributions"]["pyq_by_subject"], dict)
        assert isinstance(body["distributions"]["pyq_by_exam"], dict)
        assert body["system_health"]["firestore_db"] in ("ok", "degraded")
        assert body["system_health"]["storage_backend"] in ("cloud_firestore", "memory_fallback")
        assert isinstance(body["recent_audit_logs"], list)

    def test_overview_storage_outage_never_fabricates_counts(
        self, client: TestClient, monkeypatch
    ) -> None:
        import routers.superadmin_router as sar

        monkeypatch.setattr(
            sar,
            "get_firestore_client",
            lambda: (_ for _ in ()).throw(RuntimeError("firestore down")),
        )
        resp = client.get("/api/superadmin/overview", headers=_superadmin_headers())
        body = resp.json()
        assert body["status"] is False or resp.status_code == 502
        if resp.status_code == 200:
            assert body["kpis"]["total_parents"] == 0
            assert body["kpis"]["total_students"] == 0


class TestPublicStats:
    def test_public_stats_unauthenticated_and_pii_free(self, client: TestClient) -> None:
        resp = client.get("/api/superadmin/public-stats")
        assert resp.status_code == 200, resp.text
        body = resp.json()
        assert body["status"] is True
        assert set(body["kpis"].keys()) == {
            "total_pyq_questions",
            "total_flashcards",
            "total_ncert_modules",
            "total_colleges_tracked",
            "syllabus_micro_topics",
        }
        serialized = str(body).lower()
        assert "email" not in serialized
        assert "phone" not in serialized
        assert "audit" not in serialized


class TestDemoSession:
    def test_demo_session_student_and_parent_succeed_and_superadmin_denied(
        self, client: TestClient, monkeypatch
    ) -> None:
        monkeypatch.setenv("ENVIRONMENT", "development")
        monkeypatch.setenv("DEMO_SEEDING", "true")

        for role in ("student", "parent"):
            res = client.post("/api/superadmin/demo-session", json={"role": role})
            assert res.status_code == 200, res.text
            payload = res.json()
            assert payload["status"] is True
            assert payload["role"] == role
            assert payload["active_session"]["token"]

        blocked_admin = client.post(
            "/api/superadmin/demo-session", json={"role": "superadmin"}
        )
        assert blocked_admin.status_code == 403

    def test_demo_session_blocked_in_production(
        self, client: TestClient, monkeypatch
    ) -> None:
        monkeypatch.setenv("ENVIRONMENT", "production")
        res = client.post("/api/superadmin/demo-session", json={"role": "student"})
        assert res.status_code == 403
