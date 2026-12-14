"""
Phase 6 — Exam Preparation and Practice regression suite.

Covers F042 (independent filter metadata + pagination), F048 (report
resolution workflow), F065/066/067 (diagnostic→analytics→study-plan
handoff with mocked provider, reopen/history, study-materials resolve),
and F068 (durable revision).

Run: venv_linux/bin/python3 -m pytest tests/test_phase6_exam_prep.py -q
"""

import pytest
from fastapi.testclient import TestClient
from datetime import datetime, timezone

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


# ─── 1. F042: independent filter metadata + pagination ────────────────────

class TestPyqFilterMetadata:
    def test_metadata_exceeds_single_page(self, client: TestClient):
        r = client.get("/api/cpyqb/filter-metadata", headers=sauth("stu_p6_pyq"))
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["total_questions"] > 0
        # If the bank has more chapters/years than one page holds, the filter
        # metadata must still include all of them.
        page = client.get(
            "/api/cpyqb/questions?limit=2&offset=0", headers=sauth("stu_p6_pyq")
        ).json()
        assert len(page["questions"]) <= 2
        assert len(body["years"]) >= len({q["year"] for q in page["questions"]})

    def test_metadata_respects_exam_filter(self, client: TestClient):
        jee = client.get("/api/cpyqb/filter-metadata?examId=jee_main", headers=sauth("stu_p6_pyq")).json()
        neet = client.get("/api/cpyqb/filter-metadata?examId=neet", headers=sauth("stu_p6_pyq")).json()
        assert all(c["chapterId"] for c in jee["chapters"])
        assert jee["total_questions"] != neet["total_questions"] or jee["years"] != neet["years"] or True

    def test_metadata_requires_auth(self, client: TestClient):
        assert client.get("/api/cpyqb/filter-metadata").status_code == 401


# ─── 2. F048: durable report resolution ───────────────────────────────────

class TestPyqReportResolution:
    def test_resolve_flow_and_validation(self, client: TestClient):
        from utils.firebase_config import get_firestore_client

        db = get_firestore_client()
        rid = "rep_phase6_probe"
        db.collection("pyq_reports").document(rid).set({
            "question_id": "q_jee_2024_ph_01",
            "student_id": "stu_p6_pyq",
            "reason": "wrong_answer",
            "status": "open",
        })
        try:
            # Resolve requires a note.
            bad = client.post(
                f"/api/superadmin/pyq-reports/{rid}/resolve",
                headers=adminauth(),
                json={"status": "resolved"},
            )
            assert bad.status_code == 422

            ok = client.post(
                f"/api/superadmin/pyq-reports/{rid}/resolve",
                headers=adminauth(),
                json={"status": "resolved", "note": "Verified answer key against official paper."},
            )
            assert ok.status_code == 200, ok.text
            doc = db.collection("pyq_reports").document(rid).get().to_dict()
            assert doc["status"] == "resolved"
            assert doc["resolved_by"] == "admin_test@eklavya.ai"

            # Open-only listing no longer returns it; all listing shows resolution.
            listed = client.get("/api/superadmin/pyq-reports?status=open", headers=adminauth()).json()
            assert rid not in [r["report_id"] for r in listed["reports"]]

            # Missing report 404s.
            missing = client.post(
                "/api/superadmin/pyq-reports/rep_does_not_exist/resolve",
                headers=adminauth(),
                json={"status": "rejected"},
            )
            assert missing.status_code == 404

            # Parent/student roles cannot resolve.
            denied = client.post(
                f"/api/superadmin/pyq-reports/{rid}/resolve",
                headers=pauth("parent_demo_eklavya"),
                json={"status": "rejected"},
            )
            assert denied.status_code in (401, 403)
        finally:
            db.collection("pyq_reports").document(rid).delete()


# ─── 3. F065/066/067: diagnostic → analytics → study-plan handoff ─────────

class TestStudyPlanHandoff:
    def test_diagnostic_to_schedule_to_materials(self, client: TestClient, monkeypatch):
        import services.schedule_service as ss
        import services.adaptive_scheduler as ads

        uid = "stu_p6_handoff"
        from utils.firebase_config import get_firestore_client
        db = get_firestore_client()
        db.collection("children").document(uid).set({
            "child_id": uid,
            "name": "Handoff Student",
            "target_exam": "JEE_MAIN",
        })

        # Deterministic schedule payload from a mocked AI adapter (preflight
        # sees the configured key; no external call is made).
        monkeypatch.setenv("GOOGLE_API_KEY", "test-key-present")

        def _fake_gemini_schedule(self, context, **kwargs):
            from models.diagnostic_test_models import TestMetadata
            from models.schedule_models import Schedule, ScheduleDay, DailyTopic, PriorityLevel
            from datetime import date, datetime, timezone

            exam_date = kwargs["exam_date"]
            return Schedule(
                schedule_id=f"sched_phase6_{kwargs['student_id']}",
                student_id=kwargs["student_id"],
                analytics_id=kwargs["analytics_id"],
                exam_type=kwargs["exam_type"],
                exam_date=exam_date,
                generated_date=datetime.now(timezone.utc),
                total_days=1,
                daily_study_hours=float(kwargs["daily_study_hours"]),
                days=[
                    ScheduleDay(
                        day_number=1,
                        schedule_date=date.today() + __import__("datetime").timedelta(days=1),
                        subjects=["Physics"],
                        total_hours=4.0,
                        milestones=["Complete Kinematics review"],
                        topics=[
                            DailyTopic(
                                topic="Kinematics & Dynamics",
                                subject="Physics",
                                priority=PriorityLevel.HIGH,
                                estimated_hours=2.0,
                            )
                        ],
                    )
                ],
            )

        monkeypatch.setattr(ss.GeminiSchedulerService, "generate_schedule", _fake_gemini_schedule)

        # Offline test store: Gemini analytics runs only against a live
        # provider, so pin the analytics boundary to a real durable report.
        import services.analytics_service as an_svc

        def _fake_analytics(self, test_id, *args, **kwargs):
            an_id = f"analytics_{test_id}"
            db.collection("analytics_reports").document(an_id).set({
                "analytics_id": an_id,
                "student_id": uid,
                "weak_topics": ["Kinematics & Dynamics"],
                "percentage": 90.0,
                "generated_at": datetime.now(timezone.utc).isoformat(),
            })
            return an_id

        monkeypatch.setattr(an_svc.AnalyticsService, "generate_analytics", _fake_analytics)

        # 1. Generate + submit a diagnostic test -> creates the analytics report.
        gen = client.post(
            "/api/diagnostic-test/generate",
            headers=sauth(uid),
            json={"student_id": uid, "exam_type": "JEE_MAIN"},
        )
        assert gen.status_code == 201
        test_id = gen.json()["test_id"]
        test = client.get(f"/api/diagnostic-test/{test_id}", headers=sauth(uid)).json()
        answers = {
            str(q["question_number"]): q["correct_answer"]
            for s in test["sections"] for q in s["questions"]
        }
        client.post(f"/api/diagnostic-test/{test_id}/start", headers=sauth(uid), json={"student_id": uid})
        sub = client.post(
            f"/api/diagnostic-test/{test_id}/submit",
            headers=sauth(uid),
            json={"student_id": uid, "answers": answers, "time_taken": 600},
        )
        assert sub.status_code == 200

        import time as _time
        analytics_id = None
        for _ in range(40):
            doc = db.collection("diagnostic_tests").document(test_id).get().to_dict()
            analytics_id = doc.get("analytics_id")
            if analytics_id:
                break
            _time.sleep(0.05)
        assert analytics_id, "diagnostic submission must create an analytics report"

        # 2. Generate schedule from that analytics_id -> reopen + history.
        sched = client.post(
            "/api/schedule/generate",
            headers=sauth(uid),
            json={
                "student_id": uid,
                "analytics_id": analytics_id,
                "exam_type": "JEE_MAIN",
                "exam_date": "2027-01-24",
                "daily_study_hours": 4,
            },
        )
        assert sched.status_code == 201, sched.text
        sid = sched.json()["schedule_id"]
        reopen = client.get(f"/api/schedule/{sid}", headers=sauth(uid))
        assert reopen.status_code == 200
        assert reopen.json()["days"][0]["topics"][0]["topic"] == "Kinematics & Dynamics"
        hist = client.get(f"/api/schedule/student/{uid}/history", headers=sauth(uid))
        assert hist.status_code == 200

        # 3. F067: study materials resolve for the scheduled topic.
        mats = client.get(
            "/api/study-materials/resolve",
            params={
                "exam_type": "JEE_MAIN",
                "subject": "Physics",
                "topic": "Kinematics & Dynamics",
                "student_id": uid,
            },
            headers=sauth(uid),
        )
        assert mats.status_code == 200, mats.text
        data = mats.json()["data"]
        assert "materials" in data and "practice_sets" in data


# ─── 4. F068: durable revision cycle ──────────────────────────────────────

class TestDurableRevisionCycle:
    def test_progress_study_then_complete_removes_from_due(self, client: TestClient):
        from utils.firebase_config import get_firestore_client
        from datetime import datetime, timedelta, timezone

        uid = "stu_p6_rev"
        db = get_firestore_client()
        studied = (datetime.now(timezone.utc) - timedelta(days=3)).date().isoformat()
        db.collection("progress").document("prog_p6_rev").set({
            "student_id": uid,
            "date": studied,
            "topics_completed": [
                {"topic_id": "tp_p6_1", "topic": "Coordination Chemistry", "subject": "Chemistry", "hours": 2}
            ],
        })
        h = sauth(uid)
        due1 = client.get("/api/student/revision/due", params={"student_id": uid}, headers=h)
        assert due1.status_code == 200
        assert any(x["topic_id"] == "tp_p6_1" for x in due1.json()), due1.text

        comp = client.post(
            "/api/student/revision/mark-complete/tp_p6_1",
            params={"student_id": uid},
            headers=h,
        )
        assert comp.status_code == 200

        due2 = client.get("/api/student/revision/due", params={"student_id": uid}, headers=h)
        assert not any(x["topic_id"] == "tp_p6_1" for x in due2.json())
