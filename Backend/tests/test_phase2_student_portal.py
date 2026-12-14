"""
Phase 2 — Student Portal Completion regression suite.

Pins the Phase 2 fixes (GAP-011/012/014/031) and the diagnostic-content
honesty changes. Frontend contract tests live in
Frontend_Website/test/phase2-student-portal.test.mjs.

Run: venv_linux/bin/python3 -m pytest tests/test_phase2_student_portal.py -q
"""

import re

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


# ─── 1. GAP-012: assembly quality ─────────────────────────────────────────

class TestDiagnosticAssembly:
    def test_keys_are_distributed_not_uniform(self):
        from services.diagnostic_test_factory import assemble_diagnostic_test

        diag = assemble_diagnostic_test("tq1", "stu_q1", "JEE_MAIN")
        keys = [q.correct_answer for s in diag.sections for q in s.questions]
        assert len(keys) >= 10, "assembly must produce a real multi-question test"
        distinct = set(keys)
        assert len(distinct) >= 3, f"correct keys must vary across options, got {keys}"
        assert not all(k == "A" for k in keys), "uniform-key defect regressed"

    def test_assembly_is_deterministic(self):
        from services.diagnostic_test_factory import assemble_diagnostic_test

        a = assemble_diagnostic_test("ta", "s", "JEE_MAIN")
        b = assemble_diagnostic_test("tb", "s", "JEE_MAIN")
        ka = [(q.question_text, q.correct_answer) for s in a.sections for q in s.questions]
        kb = [(q.question_text, q.correct_answer) for s in b.sections for q in s.questions]
        assert ka == kb, "re-assembly (grading fallback) must match the persisted layout"

    def test_exam_patterns(self):
        from services.diagnostic_test_factory import assemble_diagnostic_test

        neet = assemble_diagnostic_test("tn", "s", "NEET")
        assert [s.subject for s in neet.sections] == ["Physics", "Chemistry", "Biology"]
        mht = assemble_diagnostic_test("tm", "s", "MHT_CET")
        q = mht.sections[0].questions[0]
        assert q.marks == 2 and q.negative_marks == 0, "MHT-CET marking pattern"

    def test_totals_derive_from_sections(self):
        from services.diagnostic_test_factory import assemble_diagnostic_test

        diag = assemble_diagnostic_test("tt", "s", "JEE_MAIN")
        assert diag.total_marks == sum(s.total_marks for s in diag.sections)
        total_q = sum(len(s.questions) for s in diag.sections)
        assert total_q == 15  # curated bank size; content expansion is a separate track


# ─── 2. GAP-011: real generation lifecycle ────────────────────────────────

class TestDiagnosticGenerationLifecycle:
    def test_sync_generate_creates_real_owned_test(self, client: TestClient):
        student = "stu_gen_01"
        r = client.post(
            "/api/diagnostic-test/generate",
            headers=sauth(student),
            json={"student_id": student, "exam_type": "JEE_MAIN"},
        )
        assert r.status_code == 201, r.text
        body = r.json()
        test_id = body["test_id"]
        assert test_id and test_id != "test_mock_123"

        got = client.get(f"/api/diagnostic-test/{test_id}", headers=sauth(student))
        assert got.status_code == 200, got.text
        payload = got.json()
        total_q = sum(len(s["questions"]) for s in payload["sections"])
        assert total_q == body["total_questions"]

        # Cross-student access is denied.
        other = client.get(f"/api/diagnostic-test/{test_id}", headers=sauth("stu_intruder"))
        assert other.status_code == 403

    def test_sync_generate_wrong_identity_forbidden(self, client: TestClient):
        r = client.post(
            "/api/diagnostic-test/generate",
            headers=sauth("stu_gen_02"),
            json={"student_id": "someone_else", "exam_type": "NEET"},
        )
        assert r.status_code == 403

    def test_rate_limit_one_per_hour(self, client: TestClient):
        student = "stu_gen_03"
        first = client.post(
            "/api/diagnostic-test/generate",
            headers=sauth(student),
            json={"student_id": student, "exam_type": "JEE_MAIN"},
        )
        assert first.status_code == 201
        second = client.post(
            "/api/diagnostic-test/generate",
            headers=sauth(student),
            json={"student_id": student, "exam_type": "JEE_MAIN"},
        )
        assert second.status_code == 429, "one generation per hour must be enforced"

    def test_async_job_lifecycle_and_unknown_404(self, client: TestClient):
        student = "stu_gen_04"
        r = client.post(
            "/api/diagnostic-test/generate-async",
            headers=sauth(student),
            json={"student_id": student, "exam_type": "NEET"},
        )
        assert r.status_code == 202, r.text
        job_id = r.json()["job_id"]

        st = client.get(f"/api/diagnostic-test/generation/status/{job_id}", headers=sauth(student))
        assert st.status_code == 200, st.text
        status_body = st.json()
        assert status_body["status"] == "completed"
        assert status_body["test_id"] and status_body["test_id"] != "test_mock_123"

        # The job resolves to a real, accessible test.
        got = client.get(f"/api/diagnostic-test/{status_body['test_id']}", headers=sauth(student))
        assert got.status_code == 200

        unknown = client.get(
            "/api/diagnostic-test/generation/status/job_does_not_exist",
            headers=sauth(student),
        )
        assert unknown.status_code == 404

        # Another student cannot read the job.
        cross = client.get(
            f"/api/diagnostic-test/generation/status/{job_id}", headers=sauth("stu_intruder")
        )
        assert cross.status_code == 403

    def test_job_state_is_durable(self, client: TestClient):
        student = "stu_gen_05"
        r = client.post(
            "/api/diagnostic-test/generate-async",
            headers=sauth(student),
            json={"student_id": student, "exam_type": "JEE_MAIN"},
        )
        job_id = r.json()["job_id"]
        from utils.firebase_config import get_firestore_client

        doc = get_firestore_client().collection("diagnostic_jobs").document(job_id).get()
        assert doc.exists, "job state must be persisted"
        data = doc.to_dict()
        assert data["status"] == "completed" and data["test_id"]


# ─── 3. Assigned-test honesty ─────────────────────────────────────────────

class TestAssignedTestsHonesty:
    def test_parent_without_child_gets_400_not_demo_child(self, client: TestClient):
        r = client.get("/api/diagnostic-test/assigned", headers=pauth("parent_no_children_1"))
        assert r.status_code in (400, 403), r.text
        for t in r.json().get("tests", []) if r.status_code == 200 else []:
            assert t["test_id"] != "child_demo_aarav"

    def test_assigned_derives_totals_and_real_assigner(self, client: TestClient):
        # The generated test from the lifecycle suite is owned by stu_gen_01
        # with no parents doc — assigned_by must fall back to "Parent", never
        # the hardcoded persona, and totals come from content.
        r = client.get(
            "/api/diagnostic-test/assigned?student_id=stu_gen_01", headers=sauth("stu_gen_01")
        )
        assert r.status_code == 200
        for t in r.json()["tests"]:
            assert t["assigned_by"] != "Dr. Rajesh Sharma (Parent)"
            if t["test_id"].startswith("diag_"):
                assert t["total_questions"] == 15, "totals must derive from assembled content"


# ─── 4. GAP-014: daily goal contract ──────────────────────────────────────

class TestDailyGoalContract:
    def test_bounds_enforced(self, client: TestClient):
        student = "stu_goal_bounds"
        for bad in (4, 201):
            r = client.post(
                "/api/targets/update",
                params={"student_id": student}, headers=sauth(student),
                json={"dailyTargetQuestions": bad},
            )
            assert r.status_code == 422, f"bound {bad} must be rejected"


# ─── 5. GAP-031: quick practice consolidated ──────────────────────────────

class TestQuickPracticeConsolidated:
    def test_endpoint_marked_deprecated(self):
        spec = app.openapi()
        op = spec["paths"]["/api/student/practice/quick"]["post"]
        assert op.get("deprecated") is True
        assert "DEPRECATED" in op["summary"]
