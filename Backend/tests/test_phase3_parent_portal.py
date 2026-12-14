"""
Phase 3 — Parent Portal Completion regression suite.

Covers GAP-015 (creator policy), GAP-032 (teacher role scope), GAP-051
(honest notification delivery), and the unlink/link ownership matrix.
Frontend contract checks live in phase3-parent-portal.test.mjs.

Run: venv_linux/bin/python3 -m pytest tests/test_phase3_parent_portal.py -q
"""

import pathlib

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


def adminauth() -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_superadmin_access_token(
            admin_id="admin_test_01", email="admin_test@eklavya.ai"
        )
    }


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


# ─── 1. GAP-015: creator policy is explicit and enforced ──────────────────

class TestAssignmentCreatorPolicy:
    def test_openapi_documents_superadmin_only_policy(self):
        spec = app.openapi()
        op = spec["paths"]["/api/assignment/teacher/create"]["post"]
        assert "GAP-015" in op["summary"]

    def test_parent_and_teacher_create_denied(self, client: TestClient):
        # The detailed 403 matrix already lives in the marks suite; here we
        # pin the policy outcome end-to-end for a parent principal.
        r = client.post(
            "/api/assignment/teacher/create",
            headers=pauth("parent_demo_eklavya"),
            json={"title": "x", "questionIds": ["ja_2025_p1_mathematics_q1"]},
        )
        assert r.status_code == 403

    def test_creator_journey_superadmin_create_student_join(self, client: TestClient):
        created = client.post(
            "/api/assignment/teacher/create",
            headers=adminauth(),
            json={"title": "Phase 3 drill", "questionIds": ["ja_2025_p1_mathematics_q1"]},
        )
        assert created.status_code == 201
        code = created.json()["joinCode"]
        sub = client.post(
            f"/api/assignment/student/id/{code}/submit",
            headers=sauth("stu_p3_creator"),
            json={
                "timeTakenSeconds": 40,
                "responses": [{"questionId": "ja_2025_p1_mathematics_q1", "selectedOption": "C"}],
            },
        )
        assert sub.status_code == 200
        analysis = client.get(
            f"/api/assignment/student/id/{code}/analysis", headers=adminauth()
        )
        assert analysis.status_code == 200


# ─── 2. GAP-032: teacher scope is internal and unbranded ──────────────────

class TestTeacherRoleScope:
    def test_teacher_router_marked_internal(self):
        src = (
            pathlib.Path(__file__).parent.parent / "routers" / "teacher_router.py"
        ).read_text()
        assert "OUT OF SCOPE for the supported client portals" in src

    def test_login_never_issues_teacher_role(self, client: TestClient):
        # Only parent/student/superadmin tokens exist in the legacy JWT space.
        tok = token_service.generate_access_token(parent_id="parent_x")
        assert "teacher" not in tok
        # The /api/v1 teacher boundary requires a teacher-or-admin principal;
        # without one the request is rejected (no silent public access).
        r = client.get("/api/v1/teacher/classes/cls_1/progress")
        assert r.status_code in (401, 403, 404)


# ─── 3. Link / unlink ownership matrix ────────────────────────────────────

class TestChildLinkUnlink:
    def _make_child(self, client: TestClient, parent_token: str, parent_id: str, username: str):
        r = client.post(
            "/api/parent/children/create",
            headers={"Authorization": f"Bearer {parent_token}"},
            json={
                "name": "Link Probe",
                "email": f"{username}@example.com",
                "age": 15,
                "grade": 10,
                "current_level": "beginner",
                "username": username,
                "password": "LinkProbe123!",
            },
        )
        assert r.status_code in (200, 201), r.text
        return r.json()["child_id"]

    def test_unlink_only_by_owning_parent(self, client: TestClient):
        reg1 = client.post(
            "/api/auth/register/parent/email",
            json={"email": "p3.unlink.a@example.com", "password": "UnlinkPass123!", "language": "en"},
        )
        pid1 = reg1.json()["parent_id"]
        tok1 = client.post(
            "/api/auth/login/email",
            json={"email": "p3.unlink.a@example.com", "password": "UnlinkPass123!"},
        ).json()["token"]
        reg2 = client.post(
            "/api/auth/register/parent/email",
            json={"email": "p3.unlink.b@example.com", "password": "UnlinkPass123!", "language": "en"},
        )
        pid2 = reg2.json()["parent_id"]
        tok2 = client.post(
            "/api/auth/login/email",
            json={"email": "p3.unlink.b@example.com", "password": "UnlinkPass123!"},
        ).json()["token"]

        child_id = self._make_child(client, tok1, pid1, "p3_child_unlink")

        # A different parent cannot unlink.
        r = client.post(
            f"/api/parent/children/{child_id}/unlink?parent_id={pid2}",
            headers={"Authorization": f"Bearer {tok2}"},
        )
        assert r.status_code == 403

        # The owning parent unlinks; child login still works afterwards.
        ok = client.post(
            f"/api/parent/children/{child_id}/unlink?parent_id={pid1}",
            headers={"Authorization": f"Bearer {tok1}"},
        )
        assert ok.status_code == 200, ok.text
        login = client.post(
            "/api/auth/login/child",
            json={"username": "p3_child_unlink", "password": "LinkProbe123!"},
        )
        assert login.status_code == 200, "student account must survive unlink"


# ─── 4. GAP-051: honest notification delivery ─────────────────────────────

class TestNotificationHonesty:
    def _parent_with_child(self, client: TestClient):
        TestNotificationHonesty._seq = getattr(TestNotificationHonesty, "_seq", 0) + 1
        seq = TestNotificationHonesty._seq
        email = f"p3.notify.{seq}@example.com"
        client.post(
            "/api/auth/register/parent/email",
            json={"email": email, "password": "NotifyPass123!", "language": "en"},
        )
        tok = client.post(
            "/api/auth/login/email",
            json={"email": email, "password": "NotifyPass123!"},
        ).json()["token"]
        child = client.post(
            "/api/parent/children/create",
            headers={"Authorization": f"Bearer {tok}"},
            json={
                "name": "Notify Child",
                "email": f"p3.notify.child.{seq}@example.com",
                "age": 16,
                "grade": 11,
                "current_level": "beginner",
                "username": f"p3_notify_child_{seq}",
                "password": "NotifyChild123!",
            },
        ).json()["child_id"]
        pid = client.post(
            "/api/auth/login/email",
            json={"email": email, "password": "NotifyPass123!"},
        ).json()["parent_id"]
        return tok, pid, child

    def test_email_schedule_reports_configuration_state(self, client: TestClient):
        tok, pid, child = self._parent_with_child(client)
        r = client.post(
            "/api/parent/reports/email-schedule",
            headers={"Authorization": f"Bearer {tok}"},
            json={
                "parent_id": pid,
                "child_id": child,
                "email": "p3.notify@example.com",
                "frequency": "weekly",
                "day_of_week": 6,
            },
        )
        assert r.status_code == 201, r.text
        body = r.json()
        # SMTP is not configured in this environment — the endpoint must say
        # so instead of claiming success.
        assert body["delivery_status"] == "configuration_required"
        assert body["delivery_enabled"] is False

        # The schedule is persisted exactly once per parent+child+frequency.
        from utils.firebase_config import get_firestore_client

        docs = [
            d.to_dict()
            for d in get_firestore_client()
            .collection("report_schedules")
            .where("parent_id", "==", pid)
            .where("child_id", "==", child)
            .stream()
        ]
        active = [d for d in docs if not d.get("superseded")]
        assert len(active) == 1
        assert active[0]["quiet_hours_start"] == 21

        # Re-scheduling supersedes rather than duplicating.
        r2 = client.post(
            "/api/parent/reports/email-schedule",
            headers={"Authorization": f"Bearer {tok}"},
            json={
                "parent_id": pid,
                "child_id": child,
                "email": "p3.notify@example.com",
                "frequency": "weekly",
            },
        )
        assert r2.status_code == 201
        docs2 = [
            d.to_dict()
            for d in get_firestore_client()
            .collection("report_schedules")
            .where("parent_id", "==", pid)
            .stream()
        ]
        assert len([d for d in docs2 if not d.get("superseded")]) == 1

        # A delivery-log entry exists for observability.
        logs = list(get_firestore_client().collection("delivery_logs").stream())
        assert any(
            (l.to_dict() or {}).get("schedule_id") == body["schedule_id"] for l in logs
        )

    def test_schedule_rejects_unlinked_child(self, client: TestClient):
        tok, pid, _child = self._parent_with_child(client)
        r = client.post(
            "/api/parent/reports/email-schedule",
            headers={"Authorization": f"Bearer {tok}"},
            json={
                "parent_id": pid,
                "child_id": "child_not_linked_to_this_parent",
                "email": "p3.notify@example.com",
                "frequency": "daily",
            },
        )
        assert r.status_code in (403, 404), r.text

    def test_push_enablement_rejected_honestly(self, client: TestClient):
        tok, pid, _child = self._parent_with_child(client)
        base = {
            "parent_id": pid,
            "missed_days_alert": True,
            "daily_summary": False,
            "test_completion": True,
            "schedule_milestones": True,
            "weekly_report": True,
            "low_performance_alert": True,
            "achievement_notifications": True,
            "email_notifications": True,
            "push_notifications": True,
        }
        r = client.put(
            "/api/parent/notifications/settings",
            headers={"Authorization": f"Bearer {tok}"},
            json=base,
        )
        assert r.status_code == 422
        assert "not supported" in r.text
