"""
Phase 9 — Performance, pagination, and OpenAPI release-gate tests.

Measures real request latencies against bounded large datasets in the
isolated in-memory store, pins bounded pagination, and enforces OpenAPI
operation uniqueness and SSE preflight timing.

Run: venv_linux/bin/python3 -m pytest tests/test_phase9_performance.py -q
"""

import time

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service


def sauth(uid: str) -> dict:
    return {
        "Authorization": "Bearer "
        + token_service.generate_student_access_token(child_id=uid, username=uid)
    }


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


class TestPerformanceAndReleaseGates:
    def test_openapi_has_unique_operation_ids_and_paths(self):
        spec = app.openapi()
        op_ids = []
        for path, ops in spec["paths"].items():
            for method, op in ops.items():
                if "operationId" in op:
                    op_ids.append(op["operationId"])
        dupes = {x for x in op_ids if op_ids.count(x) > 1}
        assert not dupes, f"duplicate OpenAPI operationIds: {dupes}"

    def test_large_user_collection_paginates_within_budget(self, client: TestClient):
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        for i in range(500):
            db.collection("parents").document(f"perf_parent_{i:04d}").set(
                {"parent_id": f"perf_parent_{i:04d}", "email": f"perf{i}@example.com"}
            )
            db.collection("children").document(f"perf_child_{i:04d}").set(
                {"child_id": f"perf_child_{i:04d}", "parent_id": f"perf_parent_{i:04d}"}
            )
        t0 = time.perf_counter()
        r = client.get("/api/superadmin/users?limit=50&offset=450", headers=adminauth())
        elapsed = time.perf_counter() - t0
        assert r.status_code == 200, r.text
        body = r.json()
        assert len(body["parents"]) == 50
        assert len(body["students"]) == 50
        assert body["total_parents"] >= 500 and body["total_students"] >= 500
        assert elapsed < 5.0, f"500+500-doc paginated read took {elapsed:.3f}s"

    def test_custom_cbt_write_and_grade_latency(self, client: TestClient):
        sid = "stu_p9_perf"
        h = sauth(sid)
        t0 = time.perf_counter()
        gen = client.post(
            "/api/custom-test/generate",
            params={"student_id": sid}, headers=h,
            json={
                "examId": "jee_main",
                "title": "Perf Sprint",
                "subjectIds": ["physics"],
                "chapterAllocations": [{"chapterId": "rotational_motion", "questionCount": 3}],
                "durationMinutes": 30,
            },
        )
        assert gen.status_code == 201
        test_id = gen.json()["testId"]
        sub = client.post(
            "/api/custom-test/submit",
            params={"student_id": sid}, headers=h,
            json={
                "testId": test_id,
                "timeTakenSeconds": 90,
                "responses": [
                    {"questionId": "q_jee_2024_ph_01", "selectedOption": "A", "status": "answered", "timeTaken": 30},
                    {"questionId": "q_jee_2024_ph_02", "numericalValue": 36.0, "status": "answered", "timeTaken": 30},
                ],
            },
        )
        assert sub.status_code == 200
        rep = client.get(f"/api/custom-test/analysis/{test_id}", headers=h)
        assert rep.status_code == 200
        elapsed = time.perf_counter() - t0
        assert elapsed < 2.5, f"generate+submit+analysis took {elapsed:.3f}s"

    def test_sse_unconfigured_preflight_is_fast_503(self, client: TestClient, monkeypatch):
        import services.ai_hub_admissions_service as svc

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.delenv("GOOGLE_API_KEY", raising=False)
        t0 = time.perf_counter()
        r = client.post(
            "/api/ai-hub/chat/stream",
            headers=sauth("stu_p9_sse"),
            json={"query": "timeout probe", "subject": "Physics"},
        )
        elapsed = time.perf_counter() - t0
        assert r.status_code == 503
        assert elapsed < 1.0, f"preflight 503 took {elapsed:.3f}s"
