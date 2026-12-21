"""
Phase 7 — Subscription and Payments regression suite.

Covers GAP-052 (signed webhook, replay ledger, idempotent activation,
reconciliation), GAP-040 (central entitlement matrix across free, premium,
expired, revoked, and admin-granted states), and GAP-039 (env-only keys).

Run: venv_linux/bin/python3 -m pytest tests/test_phase7_payments.py -q
"""

import hashlib
import hmac
import json
from datetime import datetime, timedelta, timezone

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


def _setup_family(child_id: str, parent_id: str) -> None:
    from utils.firebase_config import get_firestore_client

    db = get_firestore_client()
    db.collection("children").document(child_id).set(
        {"child_id": child_id, "name": child_id, "parent_id": parent_id}
    )
    db.collection("parents").document(parent_id).set(
        {"parent_id": parent_id, "email": f"{parent_id}@example.com"}
    )


def _set_subscription(
    parent_id: str,
    *,
    status: str = "active",
    plan_id: str = "premium_yearly",
    days_left: int = 30,
    payment_id: str = "pay_seed_1",
) -> None:
    from utils.firebase_config import get_firestore_client

    now = datetime.now(timezone.utc)
    get_firestore_client().collection("subscriptions").document(parent_id).set({
        "subscription_id": f"sub_{parent_id}",
        "parent_id": parent_id,
        "plan_id": plan_id,
        "plan_name": plan_id.replace("_", " ").title(),
        "status": status,
        "start_date": now.isoformat(),
        "end_date": (now + timedelta(days=days_left)).isoformat(),
        "payment_id": payment_id,
        "currency": "INR",
        "amount_paid": 999900,
    })


# ─── 1. GAP-040: central entitlement matrix ───────────────────────────────

class TestEntitlementMatrix:
    @pytest.mark.parametrize(
        "label,status,days_left,plan_id,expected_ok",
        [
            ("active premium", "active", 30, "premium_yearly", True),
            ("admin-granted", "active", 10, "premium_yearly", True),
            ("expired", "active", -1, "premium_yearly", False),
            ("revoked/cancelled", "cancelled", 30, "premium_yearly", False),
        ],
    )
    def test_premium_feature_matrix(
        self, client: TestClient, monkeypatch, label, status, days_left, plan_id, expected_ok
    ):
        import services.ai_hub_admissions_service as svc

        cid = f"child_p7_{label.replace(' ', '_').replace('/', '_')}"
        pid = f"parent_{cid}"
        _setup_family(cid, pid)
        _set_subscription(pid, status=status, days_left=days_left, plan_id=plan_id)
        class _FakeClient:
            def generate_content(self, prompt):
                return json.dumps([{
                    "questionText": "What is the unit of torque?",
                    "options": [{"key": "A", "text": "N·m"}, {"key": "B", "text": "J/s"}],
                    "correctOption": "A",
                    "explanation": "Torque is force times perpendicular distance.",
                }])

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.setenv("GOOGLE_API_KEY", "test-key-present")
        monkeypatch.setattr("utils.gemini_client.get_gemini_client", lambda: _FakeClient())

        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            headers=sauth(cid),
            json={"questionText": "What is torque?", "count": 1},
        )
        if expected_ok:
            assert r.status_code == 200, f"{label}: {r.text}"
            assert r.json()["mock"] is False
            # Usage was metered in the durable ledger.
            today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
            from utils.firebase_config import get_firestore_client

            usage = get_firestore_client().collection("hermes_usage").document(f"{cid}_{today}").get()
            assert usage.exists and usage.to_dict()["features"]["ai_similar_questions"]["calls"] >= 1
        else:
            assert r.status_code == 403, f"{label} must not unlock premium AI: {r.status_code}"
            assert "Premium" in r.text

    def test_free_plan_gated(self, client: TestClient, monkeypatch):
        import services.ai_hub_admissions_service as svc

        cid, pid = "child_p7_free", "parent_p7_free"
        _setup_family(cid, pid)
        monkeypatch.setattr(svc, "AI_HUB_MOCK", True)
        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            headers=sauth(cid),
            json={"questionText": "q", "count": 1},
        )
        assert r.status_code == 403

    def test_env_only_payment_keys(self, monkeypatch):
        from services.razorpay_client import RazorpayConfigurationError
        from services.payment_service import PaymentService

        monkeypatch.delenv("RAZORPAY_KEY_ID", raising=False)
        monkeypatch.delenv("RAZORPAY_KEY_SECRET", raising=False)
        with pytest.raises(RazorpayConfigurationError):
            PaymentService()


# ─── 2. GAP-052: signed webhook + replay ledger + idempotency ─────────────

class TestWebhookAndReconciliation:
    def _payload(self, order_id: str, payment_id: str, amount: int) -> bytes:
        return json.dumps({
            "event": "payment.captured",
            "event_id": f"evt_{payment_id}",
            "payload": {
                "payment": {
                    "entity": {
                        "id": payment_id,
                        "order_id": order_id,
                        "status": "captured",
                        "amount": amount,
                        "currency": "INR",
                    }
                }
            },
        }).encode("utf-8")

    def test_webhook_valid_invalid_and_replay(self, client: TestClient, monkeypatch):
        import sys
        pr = sys.modules['routers.payment_router']
        from services.payment_service import PaymentService
        from services.razorpay_client import RazorpayClient

        pid, cid = "parent_p7_hook", "child_p7_hook"
        _setup_family(cid, pid)
        raw = self._payload("order_p7_1", "pay_p7_1", 999900)
        sig = hmac.new(b"whsec_test", raw, hashlib.sha256).hexdigest()

        monkeypatch.setenv("RAZORPAY_WEBHOOK_SECRET", "whsec_test")
        monkeypatch.setenv("RAZORPAY_KEY_ID", "rzp_test_abc")
        monkeypatch.setenv("RAZORPAY_KEY_SECRET", "secret_abc")
        pr._payment_service = None

        svc = PaymentService(
            razorpay_client=RazorpayClient(key_id="rzp_test_abc", key_secret="secret_abc")
        )
        monkeypatch.setattr(
            svc.razorpay_client,
            "fetch_order",
            lambda oid: {"id": oid, "amount": 999900, "currency": "INR",
                         "notes": {"parent_id": pid, "plan_id": "premium_yearly"}},
        )
        monkeypatch.setattr(
            svc.razorpay_client,
            "fetch_payment",
            lambda pid_: {"id": pid_, "order_id": "order_p7_1", "status": "captured",
                          "amount": 999900, "currency": "INR"},
        )
        monkeypatch.setattr(pr, "get_payment_service", lambda: svc)

        try:
            # Invalid signature -> 400, no activation.
            bad = client.post("/api/payment/webhook", content=raw,
                              headers={"X-Razorpay-Signature": "deadbeef"})
            assert bad.status_code == 400

            # Valid signature -> activates.
            ok = client.post("/api/payment/webhook", content=raw,
                             headers={"X-Razorpay-Signature": sig})
            assert ok.status_code == 200, ok.text
            body = ok.json()
            assert body["duplicate"] is False and body["outcome"].startswith("activated:")
            first_sub = client.get(f"/api/payment/subscription/{pid}", headers=pauth(pid)).json()
            assert first_sub["is_active"] is True and first_sub["plan_id"] == "premium_yearly"

            # Duplicate webhook -> 200 duplicate, subscription remains active.
            again = client.post("/api/payment/webhook", content=raw,
                                headers={"X-Razorpay-Signature": sig})
            assert again.status_code == 200 and again.json()["duplicate"] is True
            second_sub = client.get(f"/api/payment/subscription/{pid}", headers=pauth(pid)).json()
            assert second_sub["is_active"] is True

            # Underpaid webhook -> 400, no new activation.
            under_raw = self._payload("order_p7_1", "pay_p7_2", 100)
            under_sig = hmac.new(b"whsec_test", under_raw, hashlib.sha256).hexdigest()
            under = client.post("/api/payment/webhook", content=under_raw,
                                headers={"X-Razorpay-Signature": under_sig})
            assert under.status_code == 400
        finally:
            pr._payment_service = None

    def test_reconcile_ownership_and_pending(self, client: TestClient, monkeypatch):
        import sys
        pr = sys.modules['routers.payment_router']
        from services.payment_service import PaymentService
        from services.razorpay_client import RazorpayClient

        pid, cid = "parent_p7_rec", "child_p7_rec"
        _setup_family(cid, pid)
        svc = PaymentService(
            razorpay_client=RazorpayClient(key_id="rzp_test_abc", key_secret="secret_abc")
        )
        monkeypatch.setattr(
            svc.razorpay_client,
            "fetch_order",
            lambda oid: {"id": oid, "status": "created", "amount": 99900, "currency": "INR",
                         "notes": {"parent_id": pid, "plan_id": "premium_monthly"}},
        )
        monkeypatch.setattr(svc.razorpay_client, "fetch_order_payments", lambda oid: [])
        monkeypatch.setattr(pr, "get_payment_service", lambda: svc)

        # Wrong parent cannot reconcile.
        denied = client.post("/api/payment/reconcile/order_p7_1", headers=pauth("parent_other"))
        assert denied.status_code == 403

        # Unpaid order -> honest pending (not activated).
        pend = client.post("/api/payment/reconcile/order_p7_1", headers=pauth(pid))
        assert pend.status_code == 200
        assert pend.json()["reconciled"] is False
        assert pend.json()["order_status"] == "created"

        # Paid order with a captured payment -> reconciles and activates.
        monkeypatch.setattr(
            svc.razorpay_client,
            "fetch_order",
            lambda oid: {"id": oid, "status": "paid", "amount": 99900, "currency": "INR",
                         "notes": {"parent_id": pid, "plan_id": "premium_monthly"}},
        )
        monkeypatch.setattr(
            svc.razorpay_client,
            "fetch_order_payments",
            lambda oid: [{"id": "pay_p7_rec_1", "order_id": oid, "status": "captured", "captured": True,
                          "amount": 99900, "currency": "INR"}],
        )
        done = client.post("/api/payment/reconcile/order_p7_1", headers=pauth(pid))
        assert done.status_code == 200 and done.json()["reconciled"] is True

        # Second call is idempotent (same subscription_id).
        again = client.post("/api/payment/reconcile/order_p7_1", headers=pauth(pid))
        assert again.json()["subscription_id"] == done.json()["subscription_id"]

    def test_placeholder_payment_keys_return_503(self, client: TestClient):
        import sys
        pr = sys.modules["routers.payment_router"]
        from services.payment_service import PaymentService
        from services.razorpay_client import RazorpayClient

        pid, cid = "parent_p7_placeholder", "child_p7_placeholder"
        _setup_family(cid, pid)
        svc = PaymentService(
            razorpay_client=RazorpayClient(
                key_id="your_razorpay_key_id",
                key_secret="your_razorpay_key_secret",
            )
        )
        prev_override = client.app.dependency_overrides.get(pr.get_payment_service)
        client.app.dependency_overrides[pr.get_payment_service] = lambda: svc
        try:
            r = client.post(
                "/api/payment/create-order",
                headers=pauth(pid),
                json={"parent_id": pid, "plan_id": "premium_monthly"},
            )
            assert r.status_code == 503, r.text
            cfg = client.get("/api/payment/checkout-config")
            assert cfg.status_code == 200 and isinstance(cfg.json().get("checkout_enabled"), bool)
        finally:
            if prev_override is not None:
                client.app.dependency_overrides[pr.get_payment_service] = prev_override
            else:
                client.app.dependency_overrides.pop(pr.get_payment_service, None)
