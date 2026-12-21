"""
Phase 1 — Core Platform Stability regression suite.

Pins the Phase 1 fixes (GAP-013/023/038) so future refactors cannot silently
re-open them. Frontend-side Phase 1 checks (GAP-022/029/033) live in
Frontend_Website/test/phase1-core-stability.test.mjs and the browser probes.

Run: venv_linux/bin/python3 -m pytest tests/test_phase1_core_stability.py -q
"""

import os
from typing import Any, Dict

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service


def sauth(uid: str) -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_student_access_token(child_id=uid, username=uid)
    }


def pauth(pid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_access_token(parent_id=pid)}


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


# ─── 1. GAP-013: legacy test-management router is gone ────────────────────

class TestDiagnosticRouterUniqueness:
    def test_no_duplicate_diagnostic_paths_in_openapi(self):
        spec = app.openapi()
        diag = [p for p in spec["paths"] if p.startswith("/api/diagnostic-test")]
        assert len(diag) == len(set(diag)), f"duplicate paths: {diag}"
        for required in (
            "/api/diagnostic-test/{test_id}/start",
            "/api/diagnostic-test/{test_id}/submit",
            "/api/diagnostic-test/{test_id}/results",
            "/api/diagnostic-test/{test_id}/status",
        ):
            assert required in spec["paths"], f"missing canonical route {required}"

    def test_legacy_management_health_not_registered(self, client: TestClient):
        assert client.get("/api/diagnostic-test/management/health").status_code == 404

    def test_legacy_router_module_marked_deprecated(self):
        import pathlib

        src = pathlib.Path(__file__).parent.parent / "routers" / "test_management_router.py"
        assert "DEPRECATED" in src.read_text()


# ─── 2. GAP-038: generation requires a configured AI provider ─────────────

class TestScheduleGenerationProviderGate:
    def test_generate_returns_503_without_api_key(self, client: TestClient, monkeypatch):
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        r = client.post(
            "/api/schedule/generate",
            headers=sauth("stu_sched_gate"),
            json={
                "student_id": "stu_sched_gate",
                "analytics_id": "an_gate",
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15",
                "daily_study_hours": 4,
            },
        )
        assert r.status_code == 503, r.text
        assert "AI provider" in r.text or "GOOGLE_API_KEY" in r.text

    def test_generate_preflight_raises_without_key(self, monkeypatch):
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        from services.schedule_service import (
            ScheduleService,
            SchedulerAIUnavailableError,
        )

        with pytest.raises(SchedulerAIUnavailableError):
            ScheduleService()._require_ai_configuration()

    def test_regenerate_preflight_raises_without_key(self, monkeypatch):
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        from services.adaptive_scheduler import AdaptiveScheduler
        from services.schedule_service import SchedulerAIUnavailableError

        with pytest.raises(SchedulerAIUnavailableError):
            AdaptiveScheduler().regenerate_remaining_schedule("sched_x", 2)

    def test_schedule_reads_do_not_need_provider(self, client: TestClient, monkeypatch):
        # Read routes construct the service lazily — no key required.
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        r = client.get(
            "/api/schedule/student/stu_sched_gate",
            headers=sauth("stu_sched_gate"),
        )
        assert r.status_code in (200, 404)


# ─── 3. GAP-023: hashed codes + enumeration-safe sends ────────────────────

class TestVerificationSecurity:
    _email_seq = 0

    def _fresh_email(self) -> str:
        TestVerificationSecurity._email_seq += 1
        return f"phase1.verify.{TestVerificationSecurity._email_seq}@example.com"

    def _register_parent(self, client: TestClient, email: str) -> str:
        r = client.post(
            "/api/auth/register/parent/email",
            json={"email": email, "password": "VerifyPass123!", "language": "en"},
        )
        assert r.status_code == 201, r.text
        return r.json()["parent_id"]

    def test_unknown_email_gets_identical_response_and_no_code(self, client: TestClient):
        import services.verification_service as vs

        r = vs.send_email_verification("nobody-here-12345@example.com")
        assert r["message"] == "Verification email sent"
        assert "code" not in r
        from utils.firebase_config import get_firestore_client

        docs = list(
            get_firestore_client()
            .collection("verification_codes")
            .where("email", "==", "nobody-here-12345@example.com")
            .stream()
        )
        assert docs == [], "no code doc may exist for an unregistered email"

    def test_code_stored_hashed_and_roundtrips(self, client: TestClient):
        import services.verification_service as vs

        email = self._fresh_email()
        self._register_parent(client, email)
        r = vs.send_email_verification(email)
        assert r["message"] == "Verification email sent"
        code = r.get("code")
        assert code, "dev environment returns the code for the no-provider flow"

        from utils.firebase_config import get_firestore_client

        docs = list(
            get_firestore_client()
            .collection("verification_codes")
            .where("email", "==", email)
            .where("type", "==", "email")
            .stream()
        )
        assert len(docs) == 1
        data = docs[0].to_dict()
        assert "code" not in data, "plaintext code must never be stored"
        assert data.get("code_hash")
        assert data["code_hash"] != code

        # The plaintext code must confirm successfully (hash path).
        confirm = vs.confirm_email_verification(email, code)
        assert confirm["verified"] is True

    def test_password_reset_unknown_email_is_enumeration_safe(self, client: TestClient):
        import services.verification_service as vs

        r = vs.send_password_reset_code("definitely-not-registered-xyz@example.com")
        assert r["message"] == "Password reset code sent to your email"
        assert "code" not in r

    def test_production_without_provider_creates_no_usable_code(
        self, client: TestClient, monkeypatch
    ):
        import services.verification_service as vs

        email = self._fresh_email()
        self._register_parent(client, email)
        monkeypatch.setenv("ENVIRONMENT", "production")
        with pytest.raises(Exception):
            vs.send_email_verification(email)

        from utils.firebase_config import get_firestore_client

        docs = list(
            get_firestore_client()
            .collection("verification_codes")
            .where("email", "==", email)
            .where("type", "==", "email")
            .stream()
        )
        assert docs and all(d.to_dict().get("used") for d in docs), (
            "undeliverable production codes must be invalidated"
        )

    def test_phone_otp_hashed_roundtrip(self, client: TestClient):
        import services.verification_service as vs

        phone = "+919999000123"
        r = vs.send_phone_otp(phone)
        otp = r.get("otp")
        assert otp

        from utils.firebase_config import get_firestore_client

        docs = list(
            get_firestore_client()
            .collection("verification_codes")
            .where("phone", "==", phone)
            .where("type", "==", "phone")
            .stream()
        )
        data = docs[-1].to_dict()
        assert "otp" not in data
        assert data.get("code_hash")


def test_child_profile_request_accepts_valid_long_email_and_rejects_bad_email():
    from pydantic import ValidationError
    from models.child_models import ChildProfileRequest

    req = ChildProfileRequest(
        name="Aarav Sharma",
        age=17,
        grade=12,
        current_level="intermediate",
        username="Aarav.Sharma+jee2026@school-portal.edu.in",
        password="StrongPassword1!",
    )
    assert req.username == "aarav.sharma+jee2026@school-portal.edu.in"

    with pytest.raises(ValidationError):
        ChildProfileRequest(
            name="Aarav Sharma",
            age=17,
            grade=12,
            current_level="intermediate",
            username="bad@email",
            password="StrongPassword1!",
        )
