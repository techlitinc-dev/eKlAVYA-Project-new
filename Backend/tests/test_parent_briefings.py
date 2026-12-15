"""
Parent Portal — Weekly Report & Daily Parent Briefings regression tests.

Pins Free vs Premium authorization (without weakening Premium gates), honest
503 on Gemini outage/invalid JSON with zero Firestore writes, and the
recommended_parent_action contract.
"""

from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service
from utils.firebase_config import get_firestore_client


def pauth(pid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_access_token(pid, f"{pid}@example.com")}


def _setup_family(child_id: str, premium: bool = True, expired: bool = False) -> str:
    db = get_firestore_client()
    pid = f"parent_{child_id}"
    db.collection("parents").document(pid).set({"parent_id": pid, "email": f"{pid}@example.com"})
    db.collection("children").document(child_id).set({
        "child_id": child_id,
        "name": "Briefing Student",
        "parent_id": pid,
        "email": f"{child_id}@example.com",
    })
    if premium:
        now = datetime.now(timezone.utc)
        db.collection("subscriptions").document(pid).set({
            "subscription_id": f"sub_{pid}",
            "parent_id": pid,
            "plan_id": "premium_monthly",
            "plan_name": "Premium Monthly",
            "status": "active",
            "start_date": (now - timedelta(days=40 if expired else 1)).isoformat(),
            "end_date": (now - timedelta(days=10) if expired else now + timedelta(days=29)).isoformat(),
            "payment_id": f"pay_{pid}",
            "currency": "INR",
            "amount_paid": 99900,
        })
    return pid


@pytest.fixture
def client() -> TestClient:
    with TestClient(app) as c:
        yield c


def _force_active_day(child_id: str):
    today = datetime.now().strftime("%Y-%m-%d")
    get_firestore_client().collection("hermes_usage").document(f"{child_id}_{today}").set({
        "child_id": child_id,
        "date": today,
        "chat_turns": 3,
        "quiz_attempts": 1,
    })


class TestBriefingEntitlements:
    def test_free_parent_locked_on_premium_endpoints_but_basic_weekly_allowed(self, client: TestClient):
        pid = _setup_family("stu_brief_free", premium=False)
        assert client.post("/api/hermes/summary/generate/stu_brief_free", headers=pauth(pid)).status_code == 403
        assert client.get("/api/hermes/summary/stu_brief_free?audience=parent", headers=pauth(pid)).status_code == 403
        assert client.get("/api/hermes/parent/weekly?child_id=stu_brief_free", headers=pauth(pid)).status_code == 403
        basic = client.get("/api/parent/reports/weekly/stu_brief_free", headers=pauth(pid))
        assert basic.status_code == 200

    def test_cross_parent_denied(self, client: TestClient):
        _setup_family("stu_brief_owner", premium=True)
        intruder = _setup_family("stu_brief_other", premium=True)
        assert client.post("/api/hermes/summary/generate/stu_brief_owner", headers=pauth(intruder)).status_code == 403
        assert client.get("/api/parent/reports/weekly/stu_brief_owner", headers=pauth(intruder)).status_code == 403

    def test_expired_subscription_denied(self, client: TestClient):
        pid = _setup_family("stu_brief_expired", premium=True, expired=True)
        assert client.post("/api/hermes/summary/generate/stu_brief_expired", headers=pauth(pid)).status_code == 403
        assert client.get("/api/hermes/parent/weekly?child_id=stu_brief_expired", headers=pauth(pid)).status_code == 403


class TestBriefingGenerationHonesty:
    def test_quiet_day_persists_template_with_parent_action(self, client: TestClient):
        pid = _setup_family("stu_brief_quiet", premium=True)
        r = client.post("/api/hermes/summary/generate/stu_brief_quiet", headers=pauth(pid))
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["quiet_day"] is True
        assert body["text"]
        assert body["recommended_parent_action"]
        stored = get_firestore_client().collection("daily_summaries").document(
            f"stu_brief_quiet_{body['date']}"
        ).get().to_dict()
        assert stored["recommended_parent_action"] == body["recommended_parent_action"]

    def test_gemini_outage_returns_503_and_persists_nothing(self, client: TestClient, monkeypatch):
        import services.hermes_summary_service as svc

        pid = _setup_family("stu_brief_outage", premium=True)
        _force_active_day("stu_brief_outage")
        monkeypatch.setattr(svc, "HERMES_MOCK", False)

        class _Down:
            async def generate_content_async(self, **kwargs):
                raise RuntimeError("simulated provider outage")

        monkeypatch.setattr(svc, "get_gemini_client", lambda: _Down())
        r = client.post("/api/hermes/summary/generate/stu_brief_outage", headers=pauth(pid))
        assert r.status_code == 503, r.text
        docs = list(get_firestore_client().collection("daily_summaries").where("child_id", "==", "stu_brief_outage").stream())
        assert docs == [], "provider failure must never persist a fabricated briefing"

    def test_invalid_model_json_returns_503_and_persists_nothing(self, client: TestClient, monkeypatch):
        import services.hermes_summary_service as svc

        pid = _setup_family("stu_brief_badjson", premium=True)
        _force_active_day("stu_brief_badjson")
        monkeypatch.setattr(svc, "HERMES_MOCK", False)

        class _BadJson:
            async def generate_content_async(self, **kwargs):
                return "not json at all"

        monkeypatch.setattr(svc, "get_gemini_client", lambda: _BadJson())
        r = client.post("/api/hermes/summary/generate/stu_brief_badjson", headers=pauth(pid))
        assert r.status_code == 503, r.text
        docs = list(get_firestore_client().collection("daily_summaries").where("child_id", "==", "stu_brief_badjson").stream())
        assert docs == []

    def test_valid_gemini_json_returns_and_persists_parent_action(self, client: TestClient, monkeypatch):
        import services.hermes_summary_service as svc

        pid = _setup_family("stu_brief_ok", premium=True)
        _force_active_day("stu_brief_ok")
        monkeypatch.setattr(svc, "HERMES_MOCK", False)

        class _Ok:
            async def generate_content_async(self, **kwargs):
                assert "recommended_parent_action" in kwargs["prompt"]
                return (
                    '{"student_version": "Keep going!", '
                    '"parent_version": "Your child completed 3 mentor turns and 1 quiz.", '
                    '"recommended_parent_action": "Review the missed quiz question together for 10 minutes."}'
                )

        monkeypatch.setattr(svc, "get_gemini_client", lambda: _Ok())
        r = client.post("/api/hermes/summary/generate/stu_brief_ok", headers=pauth(pid))
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["text"] == "Your child completed 3 mentor turns and 1 quiz."
        assert body["recommended_parent_action"] == "Review the missed quiz question together for 10 minutes."
        assert body["mock"] is False

    def test_get_summary_does_not_swallow_provider_outage(self, client: TestClient, monkeypatch):
        import services.hermes_summary_service as svc

        pid = _setup_family("stu_brief_get503", premium=True)
        _force_active_day("stu_brief_get503")
        monkeypatch.setattr(svc, "HERMES_MOCK", False)

        class _Down:
            async def generate_content_async(self, **kwargs):
                raise RuntimeError("simulated provider outage")

        monkeypatch.setattr(svc, "get_gemini_client", lambda: _Down())
        r = client.get("/api/hermes/summary/stu_brief_get503?audience=parent", headers=pauth(pid))
        assert r.status_code == 503, r.text
