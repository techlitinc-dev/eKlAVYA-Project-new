"""
All-roles Subscription & Payment suite.

Covers Student self-service plans, Parent plans, unified student/parent
entitlements, Razorpay server-side verification (tampered/underpaid/uncaptured/
duplicate/renewal), cancel-at-period-end vs admin revocation, expiry,
SuperAdmin plan management & subscription/payment reports.
"""

import importlib
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service
from utils.firebase_config import get_firestore_client


def sauth(uid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_student_access_token(child_id=uid, username=uid)}


def pauth(pid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_access_token(pid, f"{pid}@example.com")}


def aauth() -> dict:
    return {"Authorization": "Bearer " + token_service.generate_superadmin_access_token("admin_sub", "admin@example.com")}


def _family(sid: str, pid: str):
    db = get_firestore_client()
    db.collection("parents").document(pid).set({"parent_id": pid, "email": f"{pid}@example.com"})
    db.collection("children").document(sid).set({
        "child_id": sid, "student_id": sid, "parent_id": pid, "name": sid, "email": f"{sid}@example.com",
    })


class _FakeRazorpay:
    def __init__(self):
        self.key_id = "rzp_test_synthetic"
        self.orders = {}
        self.payments = {}
        self.valid_sigs = set()
        self.seq = 0

    def generate_receipt_id(self):
        self.seq += 1
        return f"rcpt_{self.seq}"

    def create_order(self, amount, currency="INR", receipt=None, notes=None):
        oid = f"order_sub_{len(self.orders) + 1}"
        self.orders[oid] = {"id": oid, "amount": amount, "currency": currency, "receipt": receipt, "notes": notes or {}, "status": "created", "created_at": 1797200000}
        return self.orders[oid]

    def fetch_order(self, order_id):
        return self.orders[order_id]

    def fetch_order_payments(self, order_id):
        return [p for p in self.payments.values() if p["order_id"] == order_id]

    def fetch_payment(self, payment_id):
        return self.payments[payment_id]

    def verify_payment_signature(self, order_id, payment_id, signature):
        return (order_id, payment_id, signature) in self.valid_sigs

    def pay(self, order_id, amount=None, captured=True, valid_sig=True):
        pid = f"pay_{order_id}"
        order = self.orders[order_id]
        self.payments[pid] = {
            "id": pid, "order_id": order_id, "amount": order["amount"] if amount is None else amount,
            "currency": order["currency"], "status": "captured" if captured else "authorized", "captured": captured,
        }
        if valid_sig:
            self.valid_sigs.add((order_id, pid, "sig_ok"))
        return pid, "sig_ok"


@pytest.fixture(autouse=True)
def _clean_global_firestore():
    db = get_firestore_client()
    for col in ("plan_overrides", "subscriptions", "transactions", "webhook_events"):
        if hasattr(db, "_data"):
            for key in [k for k in db._data if k == col or k.startswith(f"{col}/")]:
                db._data.pop(key, None)
    yield


@pytest.fixture
def client(monkeypatch) -> TestClient:
    pr = importlib.import_module("routers.payment_router")
    ps = pr.get_payment_service()
    fake = _FakeRazorpay()
    monkeypatch.setattr(ps.razorpay_client, "create_order", fake.create_order)
    monkeypatch.setattr(ps.razorpay_client, "fetch_order", fake.fetch_order)
    monkeypatch.setattr(ps.razorpay_client, "fetch_order_payments", fake.fetch_order_payments)
    monkeypatch.setattr(ps.razorpay_client, "fetch_payment", fake.fetch_payment)
    monkeypatch.setattr(ps.razorpay_client, "verify_payment_signature", fake.verify_payment_signature)
    monkeypatch.setattr(ps.razorpay_client, "generate_receipt_id", fake.generate_receipt_id)
    with TestClient(app) as c:
        c.fake_rzp = fake
        yield c


def _buy(client: TestClient, headers: dict, account_id: str, plan_id: str = "premium_monthly"):
    r = client.post("/api/payment/create-order", headers=headers, json={"parent_id": account_id, "plan_id": plan_id})
    assert r.status_code == 201, r.text
    oid = r.json()["order_id"]
    pid, sig = client.fake_rzp.pay(oid)
    v = client.post("/api/payment/verify", headers=headers, json={"order_id": oid, "payment_id": pid, "razorpay_signature": sig})
    return oid, pid, v


class TestStudentAndParentPlans:
    def test_student_free_defaults_and_cross_user_denied(self, client: TestClient):
        _family("stu_s_free", "par_s_free")
        _family("stu_s_other", "par_s_other")
        sub = client.get("/api/payment/subscription/stu_s_free", headers=sauth("stu_s_free"))
        assert sub.status_code == 200
        assert sub.json()["plan_id"] == "free"
        assert client.get("/api/payment/transactions/stu_s_free", headers=sauth("stu_s_free")).json() == []
        assert client.get("/api/hermes/entitlements", headers=sauth("stu_s_free")).json()["ai_rank_prediction"] is False
        assert client.post("/api/ai-hub/rank/predict", headers=sauth("stu_s_free"), json={"exam": "jee_main", "rawMarks": 200, "maxMarks": 300}).status_code == 403

        assert client.get("/api/payment/subscription/stu_s_other", headers=sauth("stu_s_free")).status_code == 403
        assert client.get("/api/payment/subscription/stu_s_free", headers=pauth("par_s_other")).status_code == 403
        assert client.post("/api/payment/create-order", headers=sauth("stu_s_free"), json={"parent_id": "stu_s_other", "plan_id": "premium_monthly"}).status_code == 403

    def test_student_self_purchase_unlocks_student_and_shows_on_parent_view(self, client: TestClient):
        _family("stu_s_buy", "par_s_buy")
        oid, pid, v = _buy(client, sauth("stu_s_buy"), "stu_s_buy")
        assert v.status_code == 200, v.text
        assert v.json()["plan_id"] == "premium_monthly"

        ent = client.get("/api/hermes/entitlements", headers=sauth("stu_s_buy")).json()
        assert ent["plan"] == "premium" and ent["ai_rank_prediction"] is True
        pred = client.post("/api/ai-hub/rank/predict", headers=sauth("stu_s_buy"), json={"exam": "jee_main", "rawMarks": 240, "maxMarks": 300})
        assert pred.status_code == 200, pred.text

        parent_view = client.get("/api/hermes/entitlements?child_id=stu_s_buy", headers=pauth("par_s_buy")).json()
        assert parent_view["ai_rank_prediction"] is True
        txns = client.get("/api/payment/transactions/stu_s_buy", headers=sauth("stu_s_buy")).json()
        assert len(txns) == 1 and txns[0]["status"] == "completed"

    def test_parent_purchase_covers_linked_student(self, client: TestClient):
        _family("stu_p_buy", "par_p_buy")
        _, _, v = _buy(client, pauth("par_p_buy"), "par_p_buy", "premium_yearly")
        assert v.status_code == 200, v.text
        assert client.get("/api/hermes/entitlements", headers=sauth("stu_p_buy")).json()["hermes_daily_summary"] is True
        assert client.get("/api/hermes/entitlements?child_id=stu_p_buy", headers=pauth("par_p_buy")).json()["plan"] == "premium"


class TestPaymentIntegrity:
    def test_invalid_signature_underpayment_and_uncaptured_never_activate(self, client: TestClient):
        _family("stu_pay_bad", "par_pay_bad")
        h = sauth("stu_pay_bad")

        r = client.post("/api/payment/create-order", headers=h, json={"plan_id": "premium_monthly"})
        oid = r.json()["order_id"]
        bad = client.post("/api/payment/verify", headers=h, json={"order_id": oid, "payment_id": "pay_x", "razorpay_signature": "bad"})
        assert bad.status_code == 400

        oid2 = client.post("/api/payment/create-order", headers=h, json={"plan_id": "premium_monthly"}).json()["order_id"]
        pid2, sig2 = client.fake_rzp.pay(oid2, amount=100)
        under = client.post("/api/payment/verify", headers=h, json={"order_id": oid2, "payment_id": pid2, "razorpay_signature": sig2})
        assert under.status_code in (400, 500), under.text

        oid3 = client.post("/api/payment/create-order", headers=h, json={"plan_id": "premium_monthly"}).json()["order_id"]
        pid3, sig3 = client.fake_rzp.pay(oid3, captured=False)
        uncap = client.post("/api/payment/verify", headers=h, json={"order_id": oid3, "payment_id": pid3, "razorpay_signature": sig3})
        assert uncap.status_code in (400, 500), uncap.text

        assert client.get("/api/payment/subscription/stu_pay_bad", headers=h).json()["plan_id"] == "free"

    def test_free_plan_order_rejected(self, client: TestClient):
        _family("stu_free_ord", "par_free_ord")
        r = client.post("/api/payment/create-order", headers=sauth("stu_free_ord"), json={"plan_id": "free"})
        assert r.status_code in (400, 422)

    def test_duplicate_verify_idempotent_and_renewal_extends(self, client: TestClient):
        _family("stu_renew", "par_renew")
        h = pauth("par_renew")
        oid, pid, v1 = _buy(client, h, "par_renew")
        end1 = v1.json()["end_date"]
        v2 = client.post("/api/payment/verify", headers=h, json={"order_id": oid, "payment_id": pid, "razorpay_signature": "sig_ok"})
        assert v2.status_code == 200 and v2.json()["end_date"] == end1
        assert len(get_firestore_client().collection("subscriptions").document("par_renew").collection("history").get()) == 1

        _, _, v3 = _buy(client, h, "par_renew")
        assert v3.status_code == 200
        assert len(get_firestore_client().collection("subscriptions").document("par_renew").collection("history").get()) == 2

    def test_user_cancel_keeps_access_until_expiry_but_admin_revoke_is_immediate(self, client: TestClient):
        from services.subscription_service import SubscriptionService

        _family("stu_cancel", "par_cancel")
        h = pauth("par_cancel")
        _buy(client, h, "par_cancel")
        c = client.post("/api/payment/cancel/par_cancel", headers=h)
        assert c.status_code == 200, c.text
        body = c.json()
        assert body["auto_renew"] is False
        assert body.get("cancel_at_period_end") is True
        assert SubscriptionService().is_premium_active("par_cancel") is True
        assert client.get("/api/hermes/entitlements?child_id=stu_cancel", headers=h).json()["ai_rank_prediction"] is True

        rv = client.post("/api/superadmin/users/action", headers=aauth(), json={"action": "revoke_premium", "target_id": "par_cancel"})
        assert rv.status_code == 200
        assert SubscriptionService().is_premium_active("par_cancel") is False

    def test_expired_subscription_loses_access(self, client: TestClient):
        from services.subscription_service import SubscriptionService

        _family("stu_exp", "par_exp")
        _buy(client, pauth("par_exp"), "par_exp")
        past_start = (datetime.now(timezone.utc) - timedelta(days=40)).isoformat()
        past = (datetime.now(timezone.utc) - timedelta(days=10)).isoformat()
        get_firestore_client().collection("subscriptions").document("par_exp").update({"start_date": past_start, "end_date": past})
        assert SubscriptionService().is_premium_active("par_exp") is False
        assert client.get("/api/payment/subscription/par_exp", headers=pauth("par_exp")).json()["is_active"] is False
        assert client.post("/api/ai-hub/rank/predict", headers=sauth("stu_exp"), json={"exam": "jee_main", "rawMarks": 200, "maxMarks": 300}).status_code == 403


class TestSuperAdminSubscriptionManagement:
    def test_rbac_and_plan_pricing_availability(self, client: TestClient):
        from services.subscription_service import SubscriptionService

        _family("stu_adm", "par_adm")
        for url in ("/api/superadmin/subscriptions", "/api/superadmin/plans/manage", "/api/superadmin/payments/report"):
            assert client.get(url, headers=pauth("par_adm")).status_code == 403
        assert client.put("/api/superadmin/plans/premium_monthly", headers=pauth("par_adm"), json={"price_inr": 1}).status_code == 403

        upd = client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=aauth(),
            json={"price_inr": 799, "discount_percentage": 10, "is_active": True},
        )
        assert upd.status_code == 200, upd.text
        fresh_plan = SubscriptionService().get_plan_by_id("premium_monthly")
        assert fresh_plan.price == 79900
        assert fresh_plan.discount_percentage == 10

        deact = client.put("/api/superadmin/plans/premium_monthly", headers=aauth(), json={"is_active": False})
        assert deact.status_code == 200
        order = client.post("/api/payment/create-order", headers=pauth("par_adm"), json={"plan_id": "premium_monthly"})
        assert order.status_code in (400, 503)

        assert client.put("/api/superadmin/plans/free", headers=aauth(), json={"is_active": False}).status_code in (400, 422)
        assert client.put("/api/superadmin/plans/free", headers=aauth(), json={"price_inr": 100}).status_code in (400, 422)

        # Restore for other tests
        client.put("/api/superadmin/plans/premium_monthly", headers=aauth(), json={"price_inr": 999, "discount_percentage": 0, "is_active": True})

    def test_subscription_list_and_payment_report(self, client: TestClient):
        _family("stu_rep", "par_rep")
        _buy(client, pauth("par_rep"), "par_rep")
        _buy(client, sauth("stu_rep"), "stu_rep")

        subs = client.get("/api/superadmin/subscriptions?status=active&limit=200", headers=aauth())
        assert subs.status_code == 200, subs.text
        accounts = {row["account_id"]: row for row in subs.json()["items"]}
        assert accounts["par_rep"]["account_role"] == "parent"
        assert accounts["stu_rep"]["account_role"] == "student"
        assert subs.json()["status_counts"]["active"] >= 2

        report = client.get("/api/superadmin/payments/report", headers=aauth())
        assert report.status_code == 200, report.text
        body = report.json()
        assert body["total_collected_inr"] >= 1998
        assert body["status_counts"]["completed"] >= 2
        assert len(body["recent_transactions"]) >= 2
