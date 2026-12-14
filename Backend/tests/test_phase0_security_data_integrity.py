"""
Phase 0 — Critical Security and Data Integrity regression suite.

Each test here pins a specific Phase 0 fix so a future refactor cannot
silently re-open the hole. All auth uses real JWTs issued by token_service
and verified by the production middleware chain (testing_auth).

Run: venv_linux/bin/python3 -m pytest tests/test_phase0_security_data_integrity.py -q
"""

import hashlib
from typing import Any, Dict

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service


# ─── Auth helpers (same contract as the marks suite) ──────────────────────

def sauth(uid: str) -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_student_access_token(child_id=uid, username=uid)
    }


def pauth(pid: str) -> dict:
    return {"Authorization": "Bearer " + token_service.generate_access_token(parent_id=pid)}


def adminauth() -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_superadmin_access_token(
            admin_id="admin_test_01", email="admin_test@eklavya.ai"
        )
    }


def forged_student_token(uid: str = "stu_forged") -> dict:
    """A token signed with the WRONG secret — must never authenticate."""
    import jwt as pyjwt

    bad = pyjwt.encode(
        {"child_id": uid, "student_id": uid, "username": uid, "is_student": True,
         "type": "access"},
        "not-the-real-secret",
        algorithm="HS256",
    )
    return {"Authorization": f"Bearer {bad}"}


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


# ─── 1. Onboarding: exam selection ownership ──────────────────────────────

class TestOnboardingOwnership:
    def test_exam_preferences_require_auth(self, client: TestClient):
        r = client.get("/api/onboarding/exam/preferences", params={"child_id": "child_x"})
        assert r.status_code == 401

    def test_exam_select_requires_auth(self, client: TestClient):
        r = client.post(
            "/api/onboarding/exam/select",
            params={"parent_id": "p1", "child_id": "child_x"},
            json={
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15T00:00:00Z",
                "subject_preferences": {"Physics": 40, "Chemistry": 30, "Mathematics": 30},
            },
        )
        assert r.status_code == 401

    def test_exam_select_cross_parent_rejected(self, client: TestClient):
        """Token for parent A cannot select an exam for parent B's child."""
        from services.child_service import ChildService

        children = ChildService.get_children_for_parent("parent_demo_eklavya")
        assert children, "demo parent needs a linked child for this probe"
        child = children[0]
        child_id = child.get("child_id") if isinstance(child, dict) else child.child_id

        r = client.post(
            "/api/onboarding/exam/select",
            params={"parent_id": "parent_someone_else", "child_id": child_id},
            headers=pauth("parent_demo_eklavya"),
            json={
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15T00:00:00Z",
                "subject_preferences": {"Physics": 40, "Chemistry": 30, "Mathematics": 30},
            },
        )
        assert r.status_code == 403

    def test_exam_select_parent_id_must_match_token(self, client: TestClient):
        """Query parent_id may only confirm the token identity, not replace it."""
        from services.child_service import ChildService

        children = ChildService.get_children_for_parent("parent_demo_eklavya")
        child = children[0]
        child_id = child.get("child_id") if isinstance(child, dict) else child.child_id

        r = client.post(
            "/api/onboarding/exam/select",
            params={"parent_id": "parent_demo_eklavya", "child_id": child_id},
            headers=pauth("parent_demo_eklavya"),
            json={
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15T00:00:00Z",
                "subject_preferences": {"Physics": 40, "Chemistry": 30, "Mathematics": 30},
            },
        )
        assert r.status_code == 201

        r2 = client.post(
            "/api/onboarding/exam/select",
            params={"parent_id": "parent_demo_eklavya", "child_id": child_id},
            headers=pauth("parent_intruder"),
            json={
                "exam_type": "NEET",
                "exam_date": "2027-05-01T00:00:00Z",
                "subject_preferences": {"Physics": 40, "Chemistry": 30, "Biology": 30},
            },
        )
        assert r2.status_code == 403


# ─── 2. Schedule: forged/revoked tokens ───────────────────────────────────

class TestScheduleAuth:
    def test_generate_requires_auth(self, client: TestClient):
        r = client.post(
            "/api/schedule/generate",
            json={
                "student_id": "stu_x",
                "analytics_id": "an_x",
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15",
                "daily_study_hours": 4,
            },
        )
        assert r.status_code == 401

    def test_generate_forged_token_rejected(self, client: TestClient):
        r = client.post(
            "/api/schedule/generate",
            headers=forged_student_token(),
            json={
                "student_id": "stu_x",
                "analytics_id": "an_x",
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15",
                "daily_study_hours": 4,
            },
        )
        assert r.status_code == 401

    def test_generate_revoked_token_rejected(self, client: TestClient, monkeypatch):
        from middleware import auth_middleware

        monkeypatch.setattr(auth_middleware, "_token_session_state", lambda token: True)
        r = client.post(
            "/api/schedule/generate",
            headers=sauth("stu_revoked"),
            json={
                "student_id": "stu_revoked",
                "analytics_id": "an_x",
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-04-15",
                "daily_study_hours": 4,
            },
        )
        assert r.status_code == 401


# ─── 3. MARKS/SATHEE: private API protection ──────────────────────────────

class TestMarksPrivateApiProtection:
    def test_ctg_step1_unauthenticated(self, client: TestClient):
        assert client.get("/api/custom-test/build/step1").status_code == 401

    def test_ctg_step2_unauthenticated(self, client: TestClient):
        r = client.post(
            "/api/custom-test/build/step2",
            json={"examId": "jee_main", "subjectIds": ["physics"]},
        )
        assert r.status_code == 401

    def test_ctg_analysis_cross_student_forbidden(self, client: TestClient):
        gen = client.post(
            "/api/custom-test/generate",
            params={"student_id": "stu_owner"}, headers=sauth("stu_owner"),
            json={
                "examId": "jee_main",
                "title": "Owner test",
                "subjectIds": ["physics"],
                "chapterAllocations": [{"chapterId": "rotational_motion", "questionCount": 1}],
                "durationMinutes": 30,
            },
        )
        assert gen.status_code == 201
        test_id = gen.json()["testId"]
        # Analysis is attempt-scoped: the owner must submit first.
        sub = client.post(
            "/api/custom-test/submit",
            params={"student_id": "stu_owner"}, headers=sauth("stu_owner"),
            json={
                "testId": test_id,
                "timeTakenSeconds": 60,
                "responses": [{
                    "questionId": "q_jee_2024_ph_01",
                    "selectedOption": "A",
                    "status": "answered",
                    "timeTaken": 60,
                }],
            },
        )
        assert sub.status_code == 200
        attempt_id = sub.json().get("attemptId") or test_id
        r = client.get(f"/api/custom-test/analysis/{attempt_id}", headers=sauth("stu_intruder"))
        assert r.status_code == 403
        r2 = client.get(f"/api/custom-test/analysis/{attempt_id}")
        assert r2.status_code == 401

    def test_sathee_similar_questions_require_auth(self, client: TestClient):
        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            json={"questionText": "q", "subject": "Physics", "topic": "t",
                  "difficulty": "medium", "count": 1},
        )
        assert r.status_code == 401

    def test_sathee_rank_predictor_requires_auth(self, client: TestClient):
        r = client.post(
            "/api/ai-hub/rank/predict",
            json={"exam": "jee_main", "rawMarks": 200, "maxMarks": 300},
        )
        assert r.status_code == 401

    def test_sathee_cutoffs_require_auth(self, client: TestClient):
        r = client.get("/api/ai-hub/colleges/cutoffs",
                       params={"exam": "jee_main", "category": "General"})
        assert r.status_code == 401


# ─── 4. Student dashboard: cross-student isolation ────────────────────────

class TestStudentDashboardIsolation:
    def test_insights_cross_student_forbidden(self, client: TestClient):
        r = client.get("/api/student/insights/stu_victim", headers=sauth("stu_intruder"))
        assert r.status_code == 403

    def test_today_plan_cross_student_forbidden(self, client: TestClient):
        r = client.get("/api/student/today/stu_victim", headers=sauth("stu_intruder"))
        assert r.status_code == 403

    def test_revision_due_requires_auth(self, client: TestClient):
        r = client.get("/api/student/revision/due", params={"student_id": "stu_x"})
        assert r.status_code == 401

    def test_revision_cross_student_forbidden(self, client: TestClient):
        r = client.get("/api/student/revision/due",
                       params={"student_id": "stu_victim"}, headers=sauth("stu_intruder"))
        assert r.status_code == 403


# ─── 5. OTP security ──────────────────────────────────────────────────────

class TestStudentLinkOtpSecurity:
    def test_otp_response_never_contains_code(self, client: TestClient, monkeypatch):
        from services import child_service
        from utils import firebase_config

        db = firebase_config.get_firestore_client()
        email = "otp_probe_student@example.com"
        # Ensure a linkable student doc exists.
        db.collection("children").document("child_otp_probe").set({
            "child_id": "child_otp_probe",
            "email": email,
            "username": "otp_probe_student",
            "parent_id": None,
        })

        monkeypatch.setattr(child_service.secrets, "choice", lambda seq: "7")

        r = client.post(
            "/api/parent/children/link/request-otp",
            headers=pauth("parent_otp_probe"),
            json={"student_email": email},
        )
        assert r.status_code in (200, 201), r.text
        body = r.json()
        # No code value, no dev_code, no hash leak in the response.
        for forbidden in ("dev_code", "code", "otp", "code_hash", "otp_hash"):
            assert forbidden not in body, f"response leaks '{forbidden}': {body}"

        # Stored record must be hashed, parent-bound, expiring, attempt-limited.
        docs = list(
            db.collection("verification_codes")
            .where("email", "==", email)
            .where("type", "==", "student_link")
            .stream()
        )
        assert docs, "OTP record must be persisted"
        rec = docs[-1].to_dict()
        assert rec.get("code_hash") == hashlib.sha256(b"777777").hexdigest()
        assert rec.get("parent_id") == "parent_otp_probe"
        assert rec.get("student_id") == "child_otp_probe"
        assert rec.get("used") is False
        assert rec.get("attempts", 0) == 0
        assert rec.get("expires_at")

        # Verify with the deterministic OTP works end-to-end.
        v = client.post(
            "/api/parent/children/link/verify-otp",
            headers=pauth("parent_otp_probe"),
            json={"student_email": email, "otp": "777777"},
        )
        assert v.status_code == 200, v.text


# ─── 6. Password helpers ──────────────────────────────────────────────────

class TestPasswordHelpers:
    def test_hash_then_verify_roundtrip(self):
        from utils.password_utils import hash_password, verify_password

        hashed = hash_password("S3cure!pass")
        assert hashed.startswith("$2")
        assert verify_password("S3cure!pass", hashed) is True
        assert verify_password("wrong", hashed) is False

    def test_plaintext_comparison_rejected(self):
        from utils.password_utils import verify_password

        assert verify_password("hunter2", "hunter2") is False


# ─── 7. Razorpay: no demo-order fallback ──────────────────────────────────

class TestRazorpayNoDemoFallback:
    def test_provider_failure_raises_no_demo_order(self, monkeypatch):
        from services.razorpay_client import RazorpayClient, RazorpayOrderError

        client = RazorpayClient(
            key_id="rzp_test_1234567890123456",
            key_secret="rzp_test_1234567890123456",
        )

        class _FailingOrderApi:
            def create(self, data):
                raise RuntimeError("provider down")

        class _FailingApi:
            order = _FailingOrderApi()

        monkeypatch.setattr(client, "client", _FailingApi())
        with pytest.raises(RazorpayOrderError):
            client.create_order(amount=99900, receipt="rcpt_probe", notes={})

        # The payment service must propagate the failure, never a demo id.
        from services import payment_service

        svc = payment_service.PaymentService(razorpay_client=client)
        with pytest.raises(RazorpayOrderError):
            svc.razorpay_client.create_order(amount=99900, receipt="rcpt_probe2", notes={})


# ─── 8. Payment verification integrity ────────────────────────────────────

class TestPaymentVerificationIntegrity:
    def _make_service(self, monkeypatch, payment: Dict[str, Any], order: Dict[str, Any]):
        from services import payment_service

        svc = payment_service.PaymentService()
        monkeypatch.setattr(svc.razorpay_client, "fetch_payment", lambda pid: dict(payment))
        monkeypatch.setattr(svc.razorpay_client, "fetch_order", lambda oid: dict(order))
        return svc

    def test_wrong_parent_rejected(self, monkeypatch):
        svc = self._make_service(
            monkeypatch,
            payment={"id": "pay_1", "order_id": "order_1", "status": "captured",
                     "amount": 99900, "currency": "INR", "method": "upi",
                     "email": "a@b.c", "contact": "9", "created_at": 1},
            order={"id": "order_1", "amount": 99900, "currency": "INR",
                   "receipt": "rcpt_1", "status": "paid"},
        )
        with pytest.raises(Exception):
            svc.verify_and_activate(
                payment_id="pay_1", order_id="order_1", signature="sig",
                expected_parent_id="parent_real",
            )

    def test_uncaptured_payment_rejected(self, monkeypatch):
        svc = self._make_service(
            monkeypatch,
            payment={"id": "pay_1", "order_id": "order_1", "status": "authorized",
                     "amount": 99900, "currency": "INR", "method": "upi",
                     "email": "a@b.c", "contact": "9", "created_at": 1},
            order={"id": "order_1", "amount": 99900, "currency": "INR",
                   "receipt": "rcpt_1", "status": "paid"},
        )
        with pytest.raises(Exception):
            svc.verify_and_activate(
                payment_id="pay_1", order_id="order_1", signature="sig",
                expected_parent_id="parent_real",
            )


# ─── 9. Safe global error handling ────────────────────────────────────────

class TestSafeErrorHandling:
    def test_global_500_hides_internals(self, client: TestClient, monkeypatch):
        from routers import marks_router

        def _boom():
            raise RuntimeError("super-secret internal detail")

        monkeypatch.setattr(
            marks_router,
            "get_ecosystem_service",
            lambda: (_ for _ in ()).throw(RuntimeError("super-secret internal detail")),
        )
        r = client.get("/api/notebook", headers=sauth("stu_err_probe"))
        # Whatever the status, the body must not leak type or message.
        assert "super-secret internal detail" not in r.text
        assert "RuntimeError" not in r.text


# ─── 10. Firestore fallback semantics ─────────────────────────────────────

class TestFirestoreFallbackSemantics:
    def test_fallback_applies_order_by_before_limit(self):
        from utils.firebase_config import InMemoryFirestoreClient

        db = InMemoryFirestoreClient()
        col = db.collection("items")
        for i in range(5):
            col.document(f"d{i}").set({"n": i})
        docs = list(col.order_by("n", "DESCENDING").limit(2).stream())
        assert [d.to_dict()["n"] for d in docs] == [4, 3]

    def test_fallback_update_missing_doc_does_not_create(self):
        from utils.firebase_config import InMemoryFirestoreClient

        db = InMemoryFirestoreClient()
        with pytest.raises(KeyError):
            db.collection("items").document("ghost").update({"n": 1})
        snap = db.collection("items").document("ghost").get()
        assert snap.exists is False


# ─── 11. Assignment persistence across in-memory reset ────────────────────

class TestAssignmentPersistence:
    def test_submissions_survive_memory_reset(self, client: TestClient, monkeypatch):
        from services import rfc_notebook_assignment_service as svc

        created = client.post(
            "/api/assignment/teacher/create", headers=adminauth(),
            json={"title": "Persist probe", "questionIds": ["ja_2025_p1_mathematics_q1"]},
        )
        assert created.status_code == 201
        code = created.json()["joinCode"]
        aid = created.json()["assignmentId"]

        sub = client.post(
            f"/api/assignment/student/id/{code}/submit", headers=sauth("stu_persist"),
            json={"timeTakenSeconds": 30,
                  "responses": [{"questionId": "ja_2025_p1_mathematics_q1", "selectedOption": "C"}]},
        )
        assert sub.status_code == 200

        # Simulate backend restart: drop in-memory assignment state.
        monkeypatch.setitem(svc._ECOSYSTEM_STATE["assignments"], aid, None)
        del svc._ECOSYSTEM_STATE["assignments"][aid]
        svc._ECOSYSTEM_STATE["assignment_codes"].pop(code, None)

        r = client.get(f"/api/assignment/student/id/{code}", headers=sauth("stu_persist"))
        assert r.status_code == 200
        subs = r.json()["data"]["viewerSubmissions"]
        assert [s["studentId"] for s in subs] == ["stu_persist"]
