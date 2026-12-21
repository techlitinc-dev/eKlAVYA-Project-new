"""SuperAdmin User Directory & Account Governance Tests (Phase 04).

Task 4.1 (`TestDirectory`):
- Bounded pagination across 120 seeded users (`total=120`, page 1 = 50, page 3 = 20).
- `created_at desc` sort ordering across parents + students.
- Search `q` matches name/email/username substrings only (case-insensitive) and
  never matches `user_id`, `phone`, `exam`, or hidden/sensitive fields.
- Composable `role` (`parent|student|all`) and `plan` (`free|premium|all`) filters.
- Strict exclusion of password hashes, OTP fields, and session tokens.
- Firestore `.order_by().offset().limit()` pushdown and InMemoryQuery parity.
"""

from datetime import datetime, timedelta, timezone
from typing import Any, Dict, Iterable

import pytest
from fastapi.testclient import TestClient

from services import token_service
from utils.firebase_config import get_firestore_client

SENSITIVE_KEYS = {
    "password",
    "password_hash",
    "otp",
    "otp_hash",
    "dev_code",
    "token",
    "refresh_token",
    "session_token",
    "firebase_uid",
    "secret",
}


def _admin_headers() -> Dict[str, str]:
    tok = token_service.generate_superadmin_access_token(
        admin_id="sa_users_test",
        email="admin@eklavya.ai",
        name="Users Test Admin",
    )
    return {"Authorization": f"Bearer {tok}"}


def _collect_keys(obj: Any) -> Iterable[str]:
    if isinstance(obj, dict):
        for k, v in obj.items():
            yield str(k)
            yield from _collect_keys(v)
    elif isinstance(obj, list):
        for item in obj:
            yield from _collect_keys(item)


@pytest.fixture()
def isolated_user_collections():
    """Clear user-directory collections for deterministic tests and restore afterwards."""
    db = get_firestore_client()
    cols = (
        "parents",
        "children",
        "subscriptions",
        "exam_selections",
        "hermes_gamification",
    )
    backup = {c: dict(db._data.get(c, {})) for c in cols}
    for c in cols:
        db._data[c] = {}
    try:
        yield db
    finally:
        for c, data in backup.items():
            db._data[c] = data


class TestDirectory:
    def test_directory_pagination_120_users_and_sort_order(
        self, client: TestClient, isolated_user_collections
    ):
        db = isolated_user_collections
        base_dt = datetime(2026, 1, 1, 0, 0, 0, tzinfo=timezone.utc)

        # Seed 70 parents + 50 students = 120 users with monotonic created_at
        for idx in range(70):
            pid = f"p_dir_{idx:03d}"
            ts = (base_dt + timedelta(minutes=idx)).isoformat()
            db.collection("parents").document(pid).set(
                {
                    "parent_id": pid,
                    "name": f"Parent User {idx:03d}",
                    "email": f"parent{idx:03d}@example.com",
                    "phone": f"+9198000{idx:05d}",
                    "created_at": ts,
                    "last_active_at": ts,
                    "password_hash": f"$2b$12$secret_hash_{idx}",
                    "otp_hash": f"otp_secret_{idx}",
                }
            )
            if idx % 3 == 0:
                db.collection("subscriptions").document(pid).set(
                    {
                        "subscription_id": f"sub_{pid}",
                        "parent_id": pid,
                        "plan_id": "premium_monthly",
                        "plan_name": "Premium Monthly",
                        "status": "active",
                    }
                )

        for idx in range(50):
            cid = f"c_dir_{idx:03d}"
            pid = f"p_dir_{idx:03d}"
            ts = (base_dt + timedelta(minutes=70 + idx)).isoformat()
            db.collection("children").document(cid).set(
                {
                    "child_id": cid,
                    "parent_id": pid,
                    "name": f"Student User {idx:03d}",
                    "username": f"student_{idx:03d}",
                    "created_at": ts,
                    "last_active_at": ts,
                    "password_hash": f"$2b$12$child_secret_{idx}",
                    "session_token": f"tok_{idx}",
                }
            )
            db.collection("exam_selections").document(cid).set(
                {
                    "child_id": cid,
                    "parent_id": pid,
                    "exam_type": "NEET" if idx % 2 == 0 else "JEE_MAIN",
                }
            )

        headers = _admin_headers()

        # Page 1: default limit 50 -> 50 items, total 120
        r1 = client.get("/api/superadmin/users", headers=headers)
        assert r1.status_code == 200
        b1 = r1.json()
        assert b1["total"] == 120
        assert b1["limit"] == 50
        assert b1["offset"] == 0
        assert len(b1["items"]) == 50

        # Sorted created_at desc across page 1
        timestamps_p1 = [item["created_at"] for item in b1["items"]]
        assert timestamps_p1 == sorted(timestamps_p1, reverse=True)
        assert b1["items"][0]["user_id"] == "c_dir_049"

        # Page 3 (offset=100, limit=50): 20 remaining items, total still 120
        r3 = client.get("/api/superadmin/users?limit=50&offset=100", headers=headers)
        assert r3.status_code == 200
        b3 = r3.json()
        assert b3["total"] == 120
        assert b3["limit"] == 50
        assert b3["offset"] == 100
        assert len(b3["items"]) == 20
        assert b3["items"][-1]["user_id"] == "p_dir_000"

        # Limit above 200 rejected (H-7)
        over = client.get("/api/superadmin/users?limit=201", headers=headers)
        assert over.status_code == 422

        # No sensitive fields anywhere in response
        for payload in (b1, b3):
            leaked = SENSITIVE_KEYS.intersection(set(_collect_keys(payload)))
            assert not leaked, f"Sensitive keys leaked: {leaked}"

    def test_directory_search_and_composed_role_plan_filters(
        self, client: TestClient, isolated_user_collections
    ):
        db = isolated_user_collections

        # Seed targeted records to verify q matches ONLY name/email/username
        db.collection("parents").document("p_rohan_name").set(
            {
                "parent_id": "p_rohan_name",
                "name": "Rohan Verma",
                "email": "verma@example.com",
                "subscription_status": "active",
                "created_at": "2026-06-05T10:00:00+00:00",
                "password_hash": "hash1",
                "dev_code": "123456",
            }
        )
        db.collection("parents").document("p_rohan_email").set(
            {
                "parent_id": "p_rohan_email",
                "name": "Ananya Iyer",
                "email": "rohan.iyer@example.com",
                "created_at": "2026-06-04T10:00:00+00:00",
            }
        )
        # Should NOT match q=rohan (appears only in user_id and hidden field)
        db.collection("parents").document("p_rohan_id_only").set(
            {
                "parent_id": "p_rohan_id_only",
                "name": "Vikram Seth",
                "email": "vikram@example.com",
                "phone": "rohan-phone",
                "notes": "rohan internal note",
                "created_at": "2026-06-03T10:00:00+00:00",
            }
        )
        db.collection("children").document("c_rohan_student").set(
            {
                "child_id": "c_rohan_student",
                "parent_id": "p_rohan_name",
                "name": "Rohan Jr",
                "username": "rohan_jr",
                "created_at": "2026-06-06T10:00:00+00:00",
                "otp": "999999",
            }
        )
        db.collection("exam_selections").document("c_rohan_student").set(
            {"child_id": "c_rohan_student", "exam_type": "JEE_ADVANCED"}
        )
        # Child with "rohan" only in child_id/exam must NOT match q=rohan
        db.collection("children").document("c_rohan_exam_only").set(
            {
                "child_id": "c_rohan_exam_only",
                "parent_id": "p_rohan_email",
                "name": "Diya Nair",
                "username": "diya_nair",
                "target_exam": "rohan_mock_exam",
                "created_at": "2026-06-02T10:00:00+00:00",
            }
        )

        headers = _admin_headers()

        # 1. q=rohan matches name/email/username substrings only
        res_q = client.get("/api/superadmin/users?q=rohan", headers=headers)
        assert res_q.status_code == 200
        body_q = res_q.json()
        matched_ids = [item["user_id"] for item in body_q["items"]]
        assert matched_ids == ["c_rohan_student", "p_rohan_name", "p_rohan_email"]
        assert body_q["total"] == 3

        # 2. Parent children attachment + schema check
        parent_row = next(
            row for row in body_q["items"] if row["user_id"] == "p_rohan_name"
        )
        assert parent_row["plan"] == "premium"
        assert parent_row["children"] == [
            {
                "child_id": "c_rohan_student",
                "name": "Rohan Jr",
                "exam": "JEE_ADVANCED",
            }
        ]
        assert "last_active_at" in parent_row
        assert "created_at" in parent_row

        # 3. Compose q + role=parent + plan=premium
        res_pr = client.get(
            "/api/superadmin/users?q=rohan&role=parent&plan=premium",
            headers=headers,
        )
        assert res_pr.status_code == 200
        body_pr = res_pr.json()
        assert body_pr["total"] == 1
        assert [row["user_id"] for row in body_pr["items"]] == ["p_rohan_name"]

        # 4. Compose q + role=parent + plan=free
        res_fr = client.get(
            "/api/superadmin/users?q=rohan&role=parent&plan=free",
            headers=headers,
        )
        assert res_fr.status_code == 200
        body_fr = res_fr.json()
        assert body_fr["total"] == 1
        assert [row["user_id"] for row in body_fr["items"]] == ["p_rohan_email"]

        # 5. Student filter inherits parent's premium plan
        res_st = client.get(
            "/api/superadmin/users?role=student&plan=premium",
            headers=headers,
        )
        assert res_st.status_code == 200
        body_st = res_st.json()
        assert [row["user_id"] for row in body_st["items"]] == ["c_rohan_student"]
        assert body_st["items"][0]["username"] == "rohan_jr"

        # 6. Sensitive fields absent
        for payload in (body_q, body_pr, body_fr, body_st):
            leaked = SENSITIVE_KEYS.intersection(set(_collect_keys(payload)))
            assert not leaked, f"Sensitive keys leaked: {leaked}"

    def test_directory_single_role_firestore_limit_offset_and_auth(
        self, client: TestClient, isolated_user_collections
    ):
        db = isolated_user_collections
        for idx in range(5):
            pid = f"p_off_{idx}"
            db.collection("parents").document(pid).set(
                {
                    "parent_id": pid,
                    "name": f"Order Parent {idx}",
                    "email": f"ord{idx}@example.com",
                    "created_at": f"2026-07-0{idx + 1}T00:00:00+00:00",
                }
            )

        # Direct InMemoryQuery .order_by().offset().limit() parity check
        docs = list(
            db.collection("parents")
            .order_by("created_at", direction="DESCENDING")
            .offset(1)
            .limit(2)
            .stream()
        )
        assert [d.id for d in docs] == ["p_off_3", "p_off_2"]

        # Endpoint role=parent with offset & limit mirrors the same order & window
        res = client.get(
            "/api/superadmin/users?role=parent&limit=2&offset=1",
            headers=_admin_headers(),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["total"] == 5
        assert [row["user_id"] for row in body["items"]] == ["p_off_3", "p_off_2"]

        # Auth guard check
        unauth = client.get("/api/superadmin/users")
        assert unauth.status_code == 401
        student_tok = token_service.generate_student_access_token(
            child_id="c1", username="kid1"
        )
        forbid = client.get(
            "/api/superadmin/users",
            headers={"Authorization": f"Bearer {student_tok}"},
        )
        assert forbid.status_code == 403


@pytest.fixture()
def isolated_action_collections():
    """Clear action/gating/audit/usage collections and restore afterwards."""
    db = get_firestore_client()
    cols = (
        "parents",
        "children",
        "subscriptions",
        "transactions",
        "exam_selections",
        "hermes_gamification",
        "hermes_usage",
        "micro_states",
        "micro_topics",
        "audit_events",
        "superadmin_action_idempotency",
    )
    backup = {c: dict(db._data.get(c, {})) for c in cols}
    for c in cols:
        db._data[c] = {}
    try:
        yield db
    finally:
        for c, data in backup.items():
            db._data[c] = data


class TestActions:
    def test_actions_grant_and_revoke_premium_propagate_to_gating(
        self, client: TestClient, isolated_action_collections
    ):
        from services.feature_gating_service import check_feature_access

        db = isolated_action_collections
        db.collection("parents").document("p_act_1").set(
            {
                "parent_id": "p_act_1",
                "name": "Asha Kapoor",
                "email": "asha@example.com",
                "subscription_status": "free",
            }
        )
        db.collection("children").document("c_act_1").set(
            {
                "child_id": "c_act_1",
                "parent_id": "p_act_1",
                "name": "Kabir Kapoor",
                "username": "kabir_k",
            }
        )

        # Free before grant -> premium-only endpoint returns 403
        stu_tok = token_service.generate_student_access_token(
            child_id="c_act_1", username="kabir_k"
        )
        stu_headers = {"Authorization": f"Bearer {stu_tok}"}
        assert check_feature_access("p_act_1")["is_premium"] is False
        assert (
            client.get("/api/hermes/score-prediction", headers=stu_headers).status_code
            == 403
        )

        # 1. grant_premium (default +30 days, and verify custom days override too)
        grant = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "grant_premium",
                "target_role": "parent",
                "target_id": "p_act_1",
                "days": 45,
                "reason": "Scholarship grant",
            },
        )
        assert grant.status_code == 200, grant.text
        g_body = grant.json()
        assert g_body["status"] is True
        assert g_body["days"] == 45
        assert g_body["before_hash"] != g_body["after_hash"]

        p_doc = db.collection("parents").document("p_act_1").get().to_dict()
        assert p_doc["subscription_status"] == "active"
        assert p_doc.get("premium_until")

        # Next request sees premium immediately for both parent and linked child
        assert check_feature_access("p_act_1")["is_premium"] is True
        assert check_feature_access("c_act_1")["is_premium"] is True
        assert (
            client.get("/api/hermes/score-prediction", headers=stu_headers).status_code
            == 200
        )

        # 2. revoke_premium reverts gating back to free (403 on premium endpoint)
        revoke = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "revoke_premium",
                "target_role": "parent",
                "target_id": "p_act_1",
                "reason": "Grant ended",
            },
        )
        assert revoke.status_code == 200, revoke.text
        r_body = revoke.json()
        assert r_body["before_hash"] != r_body["after_hash"]

        p_after = db.collection("parents").document("p_act_1").get().to_dict()
        assert p_after["subscription_status"] == "free"
        assert check_feature_access("p_act_1")["is_premium"] is False
        assert (
            client.get("/api/hermes/score-prediction", headers=stu_headers).status_code
            == 403
        )

        # Audit rows recorded with before/after hashes
        audit_rows = [
            d.to_dict() for d in db.collection("audit_events").stream()
        ]
        actions_seen = {a.get("action"): a for a in audit_rows}
        assert "GRANT_PREMIUM" in actions_seen
        assert "REVOKE_PREMIUM" in actions_seen
        assert actions_seen["GRANT_PREMIUM"]["before_hash"] == g_body["before_hash"]
        assert actions_seen["GRANT_PREMIUM"]["after_hash"] == g_body["after_hash"]

    def test_actions_xp_idempotency_chat_cap_concept_wall_and_errors(
        self, client: TestClient, isolated_action_collections
    ):
        from services.hermes_gamification_service import HermesGamificationService

        db = isolated_action_collections
        db.collection("parents").document("p_err").set(
            {"parent_id": "p_err", "name": "Parent Only", "email": "po@example.com"}
        )
        db.collection("children").document("c_act_2").set(
            {"child_id": "c_act_2", "parent_id": "p_err", "name": "Stu Two", "username": "stutwo"}
        )
        db.collection("micro_topics").document("mt_rot").set(
            {
                "micro_topic_id": "mt_rot",
                "name": "Moment of Inertia",
                "subject": "Physics",
                "chapter": "Rotation",
                "topic": "MI",
                "exam_codes": ["JEE_MAIN"],
            }
        )

        # 1. award_xp twice with same Idempotency-Key -> XP increased ONCE
        headers = {**_admin_headers(), "Idempotency-Key": "xp-idem-key-001"}
        ax1 = client.post(
            "/api/superadmin/users/action",
            headers=headers,
            json={
                "action": "award_xp",
                "target_role": "student",
                "target_id": "c_act_2",
                "amount": 250,
                "reason": "Quiz contest winner",
            },
        )
        assert ax1.status_code == 200, ax1.text
        assert ax1.json()["xp_awarded"] == 250
        assert ax1.json()["xp_total"] == 250

        ax2 = client.post(
            "/api/superadmin/users/action",
            headers=headers,
            json={
                "action": "award_xp",
                "target_role": "student",
                "target_id": "c_act_2",
                "amount": 250,
                "reason": "Quiz contest winner",
            },
        )
        assert ax2.status_code == 200
        assert ax2.json()["xp_total"] == 250
        assert HermesGamificationService().get_state("c_act_2")["xp"] == 250

        # Out-of-range XP amount -> 422
        bad_xp = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "award_xp",
                "target_role": "student",
                "target_id": "c_act_2",
                "amount": 10001,
            },
        )
        assert bad_xp.status_code == 422

        # 2. reset_chat_cap zeroes today's usage immediately + writes audit with before/after hashes
        utc_day = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        db.collection("hermes_usage").document(f"c_act_2_{utc_day}").set(
            {"child_id": "c_act_2", "date": utc_day, "chat_turns": 5}
        )
        rst = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "reset_chat_cap",
                "target_role": "student",
                "target_id": "c_act_2",
            },
        )
        assert rst.status_code == 200, rst.text
        assert rst.json()["chat_turns"] == 0
        assert rst.json()["before_hash"] != rst.json()["after_hash"]
        usage_doc = db.collection("hermes_usage").document(f"c_act_2_{utc_day}").get().to_dict()
        assert usage_doc["chat_turns"] == 0

        # 3. trigger_concept_wall & unlock_concept_wall require reason
        no_reason = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "trigger_concept_wall",
                "target_role": "student",
                "target_id": "c_act_2",
            },
        )
        assert no_reason.status_code == 422

        lock_res = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "trigger_concept_wall",
                "target_role": "student",
                "target_id": "c_act_2",
                "reason": "Student requested focused revision",
            },
        )
        assert lock_res.status_code == 200, lock_res.text

        unlock_res = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "unlock_concept_wall",
                "target_role": "student",
                "target_id": "c_act_2",
                "reason": "Mentor cleared blockade",
            },
        )
        assert unlock_res.status_code == 200, unlock_res.text
        assert "mt_rot" in unlock_res.json()["cleared_topics"]

        # 4. Error matrix: unknown action -> 422, wrong-role target -> 422, missing -> 404
        unknown = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={"action": "delete_universe", "target_role": "parent", "target_id": "p_err"},
        )
        assert unknown.status_code == 422

        wrong_role_param = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={"action": "grant_premium", "target_role": "student", "target_id": "c_act_2"},
        )
        assert wrong_role_param.status_code == 422

        wrong_role_doc = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={"action": "grant_premium", "target_role": "parent", "target_id": "c_act_2"},
        )
        assert wrong_role_doc.status_code == 422

        missing_target = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={"action": "grant_premium", "target_role": "parent", "target_id": "no_such_parent"},
        )
        assert missing_target.status_code == 404

        # Verify audit rows recorded for RESET_CHAT_CAP, AWARD_XP, LOCK/UNLOCK with hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        reset_audits = [a for a in audits if a.get("action") == "RESET_CHAT_CAP"]
        assert len(reset_audits) == 1
        assert reset_audits[0]["before_hash"] == rst.json()["before_hash"]
        assert reset_audits[0]["after_hash"] == rst.json()["after_hash"]


class TestBilling:
    def test_billing_empty_store_returns_zeros_not_sample_data(
        self, client: TestClient, isolated_action_collections
    ):
        report_res = client.get("/api/superadmin/payments/report", headers=_admin_headers())
        assert report_res.status_code == 200, report_res.text
        report = report_res.json()
        assert report["currency"] == "INR"
        assert report["generated_at"]
        assert report["totals"] == {
            "collected_inr": 0.0,
            "pending_inr": 0.0,
            "failed_inr": 0.0,
            "refunded_inr": 0.0,
        }
        assert report["counts"] == {
            "total": 0,
            "by_status": {"completed": 0, "pending": 0, "failed": 0, "refunded": 0},
        }
        assert report["total_transactions"] == 0
        assert report["total_collected_inr"] == 0.0
        assert report["total_pending_inr"] == 0.0
        assert report["recent_transactions"] == []

        subs_res = client.get("/api/superadmin/subscriptions", headers=_admin_headers())
        assert subs_res.status_code == 200, subs_res.text
        assert subs_res.json()["items"] == []
        assert subs_res.json()["total"] == 0

    def test_billing_subscriptions_sources_filters_and_pagination(
        self, client: TestClient, isolated_action_collections
    ):
        db = isolated_action_collections
        now = datetime.now(timezone.utc)

        for pid, name in (
            ("p_bill_grant", "Grant Parent"),
            ("p_bill_rzp", "Razorpay Parent"),
            ("p_bill_exp", "Expired Parent"),
            ("p_bill_can", "Canceled Parent"),
            ("p_bill_free", "Free Parent"),
        ):
            db.collection("parents").document(pid).set(
                {"parent_id": pid, "name": name, "email": f"{pid}@example.com"}
            )

        # Grant premium via Task 4.2 action -> source="manual_grant"
        grant = client.post(
            "/api/superadmin/users/action",
            headers=_admin_headers(),
            json={
                "action": "grant_premium",
                "target_role": "parent",
                "target_id": "p_bill_grant",
                "days": 45,
                "reason": "Scholarship cohort",
            },
        )
        assert grant.status_code == 200, grant.text

        # Razorpay active subscription
        db.collection("subscriptions").document("p_bill_rzp").set(
            {
                "subscription_id": "sub_rzp_1",
                "parent_id": "p_bill_rzp",
                "plan_id": "premium_monthly",
                "plan_name": "Premium Monthly",
                "status": "active",
                "start_date": now.isoformat(),
                "end_date": (now + timedelta(days=30)).isoformat(),
                "payment_id": "pay_live_001",
                "order_id": "order_live_001",
                "amount_paid": 99900,
            }
        )
        # Expired subscription
        db.collection("subscriptions").document("p_bill_exp").set(
            {
                "subscription_id": "sub_exp_1",
                "parent_id": "p_bill_exp",
                "plan_id": "premium_monthly",
                "plan_name": "Premium Monthly",
                "status": "active",
                "start_date": (now - timedelta(days=40)).isoformat(),
                "end_date": (now - timedelta(days=10)).isoformat(),
                "payment_id": "pay_exp_001",
            }
        )
        # Canceled subscription
        db.collection("subscriptions").document("p_bill_can").set(
            {
                "subscription_id": "sub_can_1",
                "parent_id": "p_bill_can",
                "plan_id": "premium_monthly",
                "plan_name": "Premium Monthly",
                "status": "canceled",
                "start_date": (now - timedelta(days=15)).isoformat(),
                "end_date": (now + timedelta(days=15)).isoformat(),
                "canceled_at": (now - timedelta(days=2)).isoformat(),
                "source": "razorpay",
            }
        )

        # ?status=active shows both manual_grant and razorpay
        active_res = client.get(
            "/api/superadmin/subscriptions?status=active",
            headers=_admin_headers(),
        )
        assert active_res.status_code == 200, active_res.text
        active_by_id = {row["parent_id"]: row for row in active_res.json()["items"]}
        assert set(active_by_id.keys()) == {"p_bill_grant", "p_bill_rzp"}
        assert active_by_id["p_bill_grant"]["source"] == "manual_grant"
        assert active_by_id["p_bill_grant"]["parent_name"] == "Grant Parent"
        assert active_by_id["p_bill_grant"]["plan"] == "premium_yearly"
        assert active_by_id["p_bill_grant"]["started_at"]
        assert active_by_id["p_bill_grant"]["renews_at"]
        assert active_by_id["p_bill_rzp"]["source"] == "razorpay"

        # ?status=expired
        exp_res = client.get("/api/superadmin/subscriptions?status=expired", headers=_admin_headers())
        assert exp_res.status_code == 200
        assert [r["parent_id"] for r in exp_res.json()["items"]] == ["p_bill_exp"]

        # ?status=canceled
        can_res = client.get("/api/superadmin/subscriptions?status=canceled", headers=_admin_headers())
        assert can_res.status_code == 200
        assert len(can_res.json()["items"]) == 1
        assert can_res.json()["items"][0]["parent_id"] == "p_bill_can"
        assert can_res.json()["items"][0]["canceled_at"]

        # ?status=all with pagination
        page1 = client.get(
            "/api/superadmin/subscriptions?status=all&limit=2&offset=0",
            headers=_admin_headers(),
        )
        page2 = client.get(
            "/api/superadmin/subscriptions?status=all&limit=2&offset=2",
            headers=_admin_headers(),
        )
        assert page1.status_code == 200 and page2.status_code == 200
        assert page1.json()["total"] == 5
        assert len(page1.json()["items"]) == 2
        assert len(page2.json()["items"]) == 2
        assert {r["parent_id"] for r in page1.json()["items"]}.isdisjoint(
            {r["parent_id"] for r in page2.json()["items"]}
        )

        # Invalid status filter -> 422
        bad = client.get("/api/superadmin/subscriptions?status=bogus", headers=_admin_headers())
        assert bad.status_code == 422

    def test_billing_payments_report_hand_computed_totals_and_recent_limit_20(
        self, client: TestClient, isolated_action_collections
    ):
        db = isolated_action_collections
        base = datetime(2026, 12, 1, 10, 0, tzinfo=timezone.utc)

        # Seed 24 transactions across all 4 statuses with non-round paise amounts
        # 18 completed: 17 * 99900 + 12345 = 1710645 paise = 17106.45 INR
        # 2 pending:    49950 + 10025     =  59975 paise =   599.75 INR
        # 2 failed:     99900 + 25010     = 124910 paise =  1249.10 INR
        # 2 refunded:   79900 + 15005     =  94905 paise =   949.05 INR
        records = []
        for i in range(17):
            records.append(("completed", 99900, base + timedelta(minutes=i)))
        records.append(("completed", 12345, base + timedelta(minutes=17)))
        records.append(("pending", 49950, base + timedelta(minutes=18)))
        records.append(("pending", 10025, base + timedelta(minutes=19)))
        records.append(("failed", 99900, base + timedelta(minutes=20)))
        records.append(("failed", 25010, base + timedelta(minutes=21)))
        records.append(("refunded", 79900, base + timedelta(minutes=22)))
        records.append(("refunded", 15005, base + timedelta(minutes=23)))

        for idx, (st, amt_paise, ts) in enumerate(records):
            tid = f"txn_bill_{idx:02d}"
            db.collection("transactions").document(tid).set(
                {
                    "transaction_id": tid,
                    "parent_id": f"p_{idx % 4}",
                    "order_id": f"order_{idx:02d}",
                    "payment_id": f"pay_{idx:02d}" if st in ("completed", "refunded") else None,
                    "plan_id": "premium_monthly",
                    "amount": amt_paise,
                    "currency": "INR",
                    "status": st,
                    "created_at": ts.isoformat(),
                    "completed_at": ts.isoformat() if st != "pending" else None,
                }
            )

        res = client.get("/api/superadmin/payments/report", headers=_admin_headers())
        assert res.status_code == 200, res.text
        body = res.json()

        assert body["currency"] == "INR"
        assert body["generated_at"]
        assert body["totals"] == {
            "collected_inr": 17106.45,
            "pending_inr": 599.75,
            "failed_inr": 1249.10,
            "refunded_inr": 949.05,
        }
        assert body["counts"] == {
            "total": 24,
            "by_status": {
                "completed": 18,
                "pending": 2,
                "failed": 2,
                "refunded": 2,
            },
        }
        assert body["total_collected_inr"] == 17106.45
        assert body["total_pending_inr"] == 599.75

        recent = body["recent_transactions"]
        assert len(recent) == 20
        assert recent[0]["transaction_id"] == "txn_bill_23"
        assert recent[-1]["transaction_id"] == "txn_bill_04"
        assert recent[0]["amount_inr"] == 150.05
        assert recent[0]["currency"] == "INR"


@pytest.fixture()
def isolated_plans_store():
    """Snapshot and restore subscription_plans.json, overrides, subscriptions, txns, and audits."""
    from services.subscription_service import PLANS_FILE_PATH, SubscriptionService

    db = get_firestore_client()
    original_bytes = PLANS_FILE_PATH.read_bytes()
    cols = (
        "plan_overrides",
        "subscriptions",
        "transactions",
        "parents",
        "children",
        "audit_events",
    )
    backup = {c: dict(db._data.get(c, {})) for c in cols}
    for c in cols:
        db._data[c] = {}
    SubscriptionService.reload_catalog()
    try:
        yield db, PLANS_FILE_PATH
    finally:
        PLANS_FILE_PATH.write_bytes(original_bytes)
        for c, data in backup.items():
            db._data[c] = data
        SubscriptionService.reload_catalog()


class TestPlans:
    def test_plans_manage_counters_atomic_persist_hot_reload_and_validation(
        self, client: TestClient, isolated_plans_store
    ):
        import json
        from services.subscription_service import SubscriptionService

        db, plans_file = isolated_plans_store
        now = datetime.now(timezone.utc)

        # Seed active paid subscriptions (2 monthly @ 999 INR, 1 yearly @ 9999 INR) + 1 manual_grant (0 MRR)
        db.collection("subscriptions").document("p_m1").set(
            {
                "subscription_id": "sub_m1",
                "parent_id": "p_m1",
                "plan_id": "premium_monthly",
                "status": "active",
                "end_date": (now + timedelta(days=20)).isoformat(),
                "amount_paid": 99900,
                "source": "razorpay",
            }
        )
        db.collection("subscriptions").document("p_m2").set(
            {
                "subscription_id": "sub_m2",
                "parent_id": "p_m2",
                "plan_id": "premium_monthly",
                "status": "active",
                "end_date": (now + timedelta(days=10)).isoformat(),
                "amount_paid": 99900,
                "source": "razorpay",
            }
        )
        db.collection("subscriptions").document("p_m_grant").set(
            {
                "subscription_id": "sub_p_m_grant_admin",
                "parent_id": "p_m_grant",
                "plan_id": "premium_monthly",
                "status": "active",
                "end_date": (now + timedelta(days=30)).isoformat(),
                "amount_paid": 0,
                "source": "manual_grant",
            }
        )
        db.collection("subscriptions").document("p_y1").set(
            {
                "subscription_id": "sub_y1",
                "parent_id": "p_y1",
                "plan_id": "premium_yearly",
                "status": "active",
                "end_date": (now + timedelta(days=300)).isoformat(),
                "amount_paid": 999900,
                "source": "razorpay",
            }
        )

        # 1. Invalid discount_pct=95 -> 422
        bad_disc = client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=_admin_headers(),
            json={"discount_pct": 95},
        )
        assert bad_disc.status_code == 422

        # Deactivating free plan -> 422; unknown plan -> 404
        assert (
            client.put(
                "/api/superadmin/plans/free",
                headers=_admin_headers(),
                json={"active": False},
            ).status_code
            == 422
        )
        assert (
            client.put(
                "/api/superadmin/plans/no_such_plan",
                headers=_admin_headers(),
                json={"price_inr": 100},
            ).status_code
            == 404
        )

        # 2. Valid PUT updates price_inr, discount_pct, badge, active=false + persists atomically & audits hashes
        upd = client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=_admin_headers(),
            json={
                "price_inr": 849,
                "discount_pct": 15,
                "active": False,
                "badge": "Legacy Offer",
            },
        )
        assert upd.status_code == 200, upd.text
        upd_body = upd.json()
        assert upd_body["plan"]["price"] == 84900
        assert upd_body["plan"]["discount_percentage"] == 15
        assert upd_body["plan"]["is_active"] is False
        assert upd_body["plan"]["badge"] == "Legacy Offer"
        assert upd_body["before_hash"] != upd_body["after_hash"]

        # Verify UPDATE_PLAN audit row with hashes
        audits = [d.to_dict() for d in db.collection("audit_events").stream()]
        plan_audits = [a for a in audits if a.get("action") == "UPDATE_PLAN"]
        assert len(plan_audits) == 1
        assert plan_audits[0]["target"] == "premium_monthly"
        assert plan_audits[0]["before_hash"] == upd_body["before_hash"]
        assert plan_audits[0]["after_hash"] == upd_body["after_hash"]

        # 3. Verify persisted to subscription_plans.json and survives simulated restart (even without overrides)
        on_disk = {p["plan_id"]: p for p in json.loads(plans_file.read_text(encoding="utf-8"))}
        assert on_disk["premium_monthly"]["price"] == 84900
        assert on_disk["premium_monthly"]["discount_percentage"] == 15
        assert on_disk["premium_monthly"]["is_active"] is False
        assert on_disk["premium_monthly"]["badge"] == "Legacy Offer"
        assert "entitlements" in on_disk["premium_monthly"]

        db._data["plan_overrides"] = {}
        restarted_plan = SubscriptionService().get_plan_by_id("premium_monthly")
        assert restarted_plan.price == 84900
        assert restarted_plan.discount_percentage == 15
        assert restarted_plan.is_active is False
        assert restarted_plan.badge == "Legacy Offer"

        # 4. Hot-reload: GET /api/payment/plans immediately hides deactivated premium_monthly
        pub_hidden = client.get("/api/payment/plans")
        assert pub_hidden.status_code == 200
        assert "premium_monthly" not in [p["plan_id"] for p in pub_hidden.json()]

        # Re-activate with badge="Most Popular" -> GET /api/payment/plans reflects immediately without restart
        react = client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=_admin_headers(),
            json={"active": True, "badge": "Most Popular"},
        )
        assert react.status_code == 200
        pub_live = client.get("/api/payment/plans")
        assert pub_live.status_code == 200
        live_by_id = {p["plan_id"]: p for p in pub_live.json()}
        assert live_by_id["premium_monthly"]["price"] == 84900
        assert live_by_id["premium_monthly"]["discount_percentage"] == 15
        assert live_by_id["premium_monthly"]["badge"] == "Most Popular"

        # 5. GET /api/superadmin/plans/manage returns inactive plans + subscriber/MRR counters
        client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=_admin_headers(),
            json={"active": False},
        )
        manage_res = client.get("/api/superadmin/plans/manage", headers=_admin_headers())
        assert manage_res.status_code == 200, manage_res.text
        manage = manage_res.json()
        manage_by_id = {p["plan_id"]: p for p in manage["plans"]}
        assert "premium_monthly" in manage_by_id
        assert manage_by_id["premium_monthly"]["is_active"] is False
        # 2 paid monthly + 1 manual_grant monthly = 3 active subscribers; paid MRR = 999 + 999 = 1998.0
        assert manage_by_id["premium_monthly"]["active_subscribers"] == 3
        assert manage_by_id["premium_monthly"]["mrr_contribution_inr"] == 1998.0
        assert manage_by_id["premium_yearly"]["active_subscribers"] == 1
        assert manage_by_id["premium_yearly"]["mrr_contribution_inr"] == 833.25

    def test_plans_pending_order_verification_succeeds_after_plan_deactivation(
        self, client: TestClient, isolated_plans_store, monkeypatch
    ):
        import importlib
        pr = importlib.import_module("routers.payment_router")

        class _FakeRazorpay:
            key_id = "rzp_test_plans"

            def __init__(self):
                self.orders = {}
                self.payments = {}
                self._n = 0

            def generate_receipt_id(self) -> str:
                self._n += 1
                return f"rcpt_plan_{self._n}"

            def create_order(self, amount, currency="INR", receipt=None, notes=None):
                self._n += 1
                oid = f"order_plan_{self._n}"
                order = {
                    "id": oid,
                    "amount": amount,
                    "currency": currency,
                    "receipt": receipt or f"r_{self._n}",
                    "notes": notes or {},
                    "status": "created",
                    "created_at": int(datetime.now(timezone.utc).timestamp()),
                }
                self.orders[oid] = order
                return order

            def capture(self, order_id: str) -> str:
                self._n += 1
                pid = f"pay_plan_{self._n}"
                order = self.orders[order_id]
                self.payments[pid] = {
                    "id": pid,
                    "order_id": order_id,
                    "amount": order["amount"],
                    "currency": order["currency"],
                    "status": "captured",
                    "captured": True,
                }
                return pid

            def fetch_order(self, order_id: str):
                return self.orders[order_id]

            def fetch_payment(self, payment_id: str):
                return self.payments[payment_id]

            def verify_payment_signature(self, order_id, payment_id, signature):
                return signature == "sig_valid"

        db, _ = isolated_plans_store
        db.collection("parents").document("p_pending_ord").set(
            {"parent_id": "p_pending_ord", "name": "Pending Payer", "email": "pp@example.com"}
        )

        fake = _FakeRazorpay()
        ps = pr.get_payment_service()
        monkeypatch.setattr(ps.razorpay_client, "key_id", fake.key_id)
        monkeypatch.setattr(ps.razorpay_client, "create_order", fake.create_order)
        monkeypatch.setattr(ps.razorpay_client, "fetch_order", fake.fetch_order)
        monkeypatch.setattr(ps.razorpay_client, "fetch_payment", fake.fetch_payment)
        monkeypatch.setattr(ps.razorpay_client, "verify_payment_signature", fake.verify_payment_signature)
        monkeypatch.setattr(ps.razorpay_client, "generate_receipt_id", fake.generate_receipt_id)

        parent_headers = {
            "Authorization": f"Bearer {token_service.generate_access_token('p_pending_ord', 'pp@example.com')}"
        }

        # 1. Create pending Razorpay order while premium_monthly is active
        order_res = client.post(
            "/api/payment/create-order",
            headers=parent_headers,
            json={"parent_id": "p_pending_ord", "plan_id": "premium_monthly"},
        )
        assert order_res.status_code == 201, order_res.text
        order_id = order_res.json()["order_id"]

        # 2. Deactivate AND reprice premium_monthly via SuperAdmin PUT
        deact = client.put(
            "/api/superadmin/plans/premium_monthly",
            headers=_admin_headers(),
            json={"active": False, "price_inr": 1499},
        )
        assert deact.status_code == 200, deact.text

        # New checkout attempt for the deactivated plan is rejected
        blocked = client.post(
            "/api/payment/create-order",
            headers=parent_headers,
            json={"parent_id": "p_pending_ord", "plan_id": "premium_monthly"},
        )
        assert blocked.status_code in (400, 503)

        # 3. Completing verification on the pre-existing pending order still succeeds!
        pay_id = fake.capture(order_id)
        verify_res = client.post(
            "/api/payment/verify",
            headers=parent_headers,
            json={
                "order_id": order_id,
                "payment_id": pay_id,
                "razorpay_signature": "sig_valid",
            },
        )
        assert verify_res.status_code == 200, verify_res.text
        assert verify_res.json()["plan_id"] == "premium_monthly"
        assert verify_res.json()["status"] == "active"
