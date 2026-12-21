"""
Phase 07 — SuperAdmin Assessments & Live Monitoring Feeds test suite.

Run Task 7.1 slice:
    cd Backend && ./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py -k no_seed_on_read
"""

from __future__ import annotations

from typing import Any, Dict, List, Tuple

import pytest
from fastapi.testclient import TestClient

from main import app
from services import token_service
from services.superadmin_monitoring_service import MONITORING_DATA_SOURCE_CONTRACT
from utils.firebase_config import InMemoryFirestoreClient


def _admin_headers() -> Dict[str, str]:
    token = token_service.generate_superadmin_access_token(
        admin_id="admin_mon_01",
        email="admin_monitoring@eklavya.ai",
        name="Monitoring Admin",
    )
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


def _install_write_spy_db(monkeypatch) -> Tuple[InMemoryFirestoreClient, List[Tuple[str, str, str]]]:
    """Mount an empty in-memory Firestore client and record every write operation."""
    import routers.superadmin_router as sar

    db = InMemoryFirestoreClient(snapshot=None)
    writes: List[Tuple[str, str, str]] = []

    orig_set = db._set_doc
    orig_update = db._update_doc
    orig_delete = db._delete_doc

    def spy_set(path: str, doc_id: str, data: Dict[str, Any], merge: bool = False) -> None:
        writes.append(("set", path, doc_id))
        orig_set(path, doc_id, data, merge=merge)

    def spy_update(path: str, doc_id: str, data: Dict[str, Any]) -> None:
        writes.append(("update", path, doc_id))
        orig_update(path, doc_id, data)

    def spy_delete(path: str, doc_id: str) -> None:
        writes.append(("delete", path, doc_id))
        orig_delete(path, doc_id)

    monkeypatch.setattr(db, "_set_doc", spy_set)
    monkeypatch.setattr(db, "_update_doc", spy_update)
    monkeypatch.setattr(db, "_delete_doc", spy_delete)
    monkeypatch.setattr(sar, "get_firestore_client", lambda: db)
    return db, writes


class TestNoSeedOnRead:
    def test_no_seed_on_read_empty_monitoring_feeds(self, client: TestClient, monkeypatch) -> None:
        """With empty stores, every monitoring GET returns 200 + empty items + 0 writes."""
        db, writes = _install_write_spy_db(monkeypatch)
        headers = _admin_headers()

        # Ensure volatile demo defaults are populated in ecosystem state;
        # monitoring feeds must ignore volatile _seed_defaults() fixtures (as_demo_6x9a21).
        from routers.marks_router import get_ecosystem_service

        get_ecosystem_service()._seed_defaults()

        feed_expectations = [
            ("/api/superadmin/tests", "tests"),
            ("/api/superadmin/submissions", "submissions"),
            ("/api/superadmin/analytics", "reports"),
            ("/api/superadmin/schedules", "schedules"),
        ]
        for path, legacy_key in feed_expectations:
            resp = client.get(path, headers=headers)
            assert resp.status_code == 200, f"GET {path} failed: {resp.text}"
            body = resp.json()
            assert body["status"] is True
            assert body["items"] == []
            assert body[legacy_key] == []
            assert body["total"] == 0

        wf = client.get("/api/superadmin/workflow-stats", headers=headers)
        assert wf.status_code == 200, wf.text
        assert wf.json()["tests_by_status"] == {}
        assert wf.json()["submissions_24h"] == 0
        assert wf.json()["pipeline_lag_seconds"] is None

        asg = client.get("/api/superadmin/assessments", headers=headers)
        assert asg.status_code == 200, asg.text
        asg_body = asg.json()
        assert asg_body["custom_tests"]["items"] == []
        assert asg_body["custom_tests"]["total"] == 0
        assert asg_body["assignments"]["items"] == []
        assert asg_body["assignments"]["total"] == 0

        assert writes == [], f"Monitoring GETs performed unexpected writes: {writes}"
        assert db._data == {}, f"Expected empty store after GETs, found collections: {list(db._data)}"

    def test_no_seed_on_read_contract_and_pii_minimization(
        self, client: TestClient, monkeypatch
    ) -> None:
        """All 5 monitoring stores are enumerated and PII contact/credential fields are stripped."""
        expected_stores = {
            "custom_tests_and_attempts",
            "homework_assignments",
            "diagnostic_tests_and_submissions",
            "ai_analytics_reports",
            "schedules",
        }
        assert set(MONITORING_DATA_SOURCE_CONTRACT.keys()) == expected_stores
        for spec in MONITORING_DATA_SOURCE_CONTRACT.values():
            assert spec["source_module"]
            assert spec["collections"]
            assert spec["reader_function"]
            assert spec["durability_class"]
            assert spec["safe_admin_fields"]

        db, writes = _install_write_spy_db(monkeypatch)
        headers = _admin_headers()

        # Populate isolated test store before enabling write assertions.
        db.collection("diagnostic_tests").document("diag_pii_1").set(
            {
                "test_id": "diag_pii_1",
                "student_id": "stu_01",
                "student_name": "Aarav Sharma",
                "exam_type": "JEE_MAIN",
                "status": "completed",
                "total_questions": 30,
                "email": "secret_student@example.com",
                "phone_number": "+919999999999",
                "submitted_answers": {"1": "A"},
            }
        )
        db.collection("test_submissions").document("sub_pii_1").set(
            {
                "submission_id": "sub_pii_1",
                "test_id": "diag_pii_1",
                "student_id": "stu_01",
                "student_name": "Aarav Sharma",
                "exam_type": "JEE_MAIN",
                "score": 96,
                "percentage": 80.0,
                "parent_email": "parent@example.com",
                "mobile": "9876543210",
                "answers": {"1": "A"},
            }
        )
        db.collection("analytics_reports").document("rep_pii_1").set(
            {
                "analytics_id": "rep_pii_1",
                "test_id": "diag_pii_1",
                "student_id": "stu_01",
                "student_name": "Aarav Sharma",
                "exam_type": "JEE_MAIN",
                "percentage": 80.0,
                "overview": {
                    "student_id": "stu_01",
                    "student_name": "Aarav Sharma",
                    "email": "nested_leak@example.com",
                },
            }
        )
        db.collection("schedules").document("sched_pii_1").set(
            {
                "schedule_id": "sched_pii_1",
                "student_id": "stu_01",
                "student_name": "Aarav Sharma",
                "exam_type": "JEE_MAIN",
                "status": "active",
                "password_hash": "$2b$12$leak",
                "phone": "9112233445",
            }
        )
        db.collection("assignments").document("asg_pii_1").set(
            {
                "assignmentId": "asg_pii_1",
                "creatorId": "parent_01",
                "creatorName": "Meera Sharma",
                "title": "Rotational Mechanics Set",
                "subjectId": "physics",
                "email": "meera@example.com",
                "submissions": [
                    {
                        "submissionId": "asub_1",
                        "studentId": "stu_01",
                        "studentName": "Aarav Sharma",
                        "score": 16,
                        "totalMarks": 20,
                        "phone": "9988776655",
                        "perQuestionCorrect": {"q1": True},
                    }
                ],
            }
        )
        writes.clear()

        for path in (
            "/api/superadmin/tests",
            "/api/superadmin/submissions",
            "/api/superadmin/analytics",
            "/api/superadmin/schedules",
            "/api/superadmin/assessments",
        ):
            r = client.get(path, headers=headers)
            assert r.status_code == 200, r.text
            text = r.text
            for forbidden in (
                "secret_student@example.com",
                "parent@example.com",
                "nested_leak@example.com",
                "meera@example.com",
                "+919999999999",
                "9876543210",
                "9112233445",
                "9988776655",
                "$2b$12$leak",
                "submitted_answers",
                "perQuestionCorrect",
            ):
                assert forbidden not in text, f"PII/secret '{forbidden}' leaked by {path}"

        # Names remain permitted (PII minimization: names yes, contact info no).
        tests_item = client.get("/api/superadmin/tests", headers=headers).json()["items"][0]
        assert tests_item["student_name"] == "Aarav Sharma"

        asg_item = client.get("/api/superadmin/assessments", headers=headers).json()["assignments"]["items"][0]
        assert asg_item["creator_name"] == "Meera Sharma"

        assert writes == [], f"Monitoring GETs mutated store: {writes}"


class TestAssessments:
    def test_assessments_combined_view_fields_sorting_and_pagination(
        self, client: TestClient, monkeypatch
    ) -> None:
        """GET /assessments returns paginated `{custom_tests, assignments}` sorted created_at desc."""
        db, writes = _install_write_spy_db(monkeypatch)
        headers = _admin_headers()

        # Seed 3 custom tests across timestamps + 2 matching attempts
        custom_fixtures = [
            {
                "testId": "ct_oldest",
                "studentId": "stu_01",
                "studentName": "Aarav Sharma",
                "examId": "jee_main",
                "subjects": ["Physics"],
                "totalQuestions": 15,
                "createdAt": "2026-12-10T08:00:00+00:00",
            },
            {
                "testId": "ct_middle",
                "studentId": "stu_02",
                "studentName": "Priya Nair",
                "examId": "neet",
                "subjects": ["Biology", "Chemistry"],
                "totalQuestions": 30,
                "createdAt": "2026-12-12T10:00:00+00:00",
            },
            {
                "testId": "ct_newest",
                "studentId": "stu_03",
                "studentName": "Kabir Verma",
                "examId": "jee_advanced",
                "subjects": ["Mathematics"],
                "totalQuestions": 20,
                "createdAt": "2026-12-15T12:00:00+00:00",
            },
        ]
        for ct in custom_fixtures:
            db.collection("custom_tests").document(ct["testId"]).set(ct)

        db.collection("custom_attempts").document("att_middle").set(
            {
                "attemptId": "att_middle",
                "testId": "ct_middle",
                "studentId": "stu_02",
                "score": 96,
                "accuracy": 80.0,
                "createdAt": "2026-12-12T10:45:00+00:00",
            }
        )
        db.collection("custom_attempts").document("att_newest").set(
            {
                "attemptId": "att_newest",
                "testId": "ct_newest",
                "studentId": "stu_03",
                "score": 72,
                "accuracy": 90.0,
                "createdAt": "2026-12-15T12:40:00+00:00",
            }
        )

        # Seed 3 assignments across timestamps (mix of parent & teacher creators)
        assignment_fixtures = [
            {
                "assignmentId": "asg_1",
                "creatorId": "parent_01",
                "title": "Early Kinematics Sheet",
                "subjectId": "physics",
                "questionIds": ["q1", "q2"],
                "dueDate": "2026-12-20T18:00:00+00:00",
                "submissions": [],
                "createdAt": "2026-12-11T09:00:00+00:00",
            },
            {
                "assignmentId": "asg_2",
                "creatorId": "teacher_07",
                "title": "Organic Mechanisms Drill",
                "subjectId": "chemistry",
                "questionIds": ["q3", "q4", "q5"],
                "dueDate": "2026-12-22T18:00:00+00:00",
                "submissions": [
                    {
                        "submissionId": "s1",
                        "studentId": "stu_01",
                        "score": 12,
                        "submittedAt": "2026-12-13T11:00:00+00:00",
                    },
                    {
                        "submissionId": "s2",
                        "studentId": "stu_02",
                        "status": "in_progress",
                    },
                ],
                "createdAt": "2026-12-13T09:00:00+00:00",
            },
            {
                "assignmentId": "asg_3",
                "creatorId": "admin_super",
                "creatorRole": "teacher",
                "title": "Calculus Sprint",
                "subjectId": "mathematics",
                "questionIds": ["q6"],
                "dueDate": "2026-12-25T18:00:00+00:00",
                "submissions": [
                    {
                        "submissionId": "s3",
                        "studentId": "stu_03",
                        "score": 4,
                        "submittedAt": "2026-12-16T08:00:00+00:00",
                    }
                ],
                "createdAt": "2026-12-16T07:00:00+00:00",
            },
        ]
        for asg in assignment_fixtures:
            db.collection("assignments").document(asg["assignmentId"]).set(asg)

        writes.clear()

        # Page 1: limit=2, offset=0 -> newest 2 items in each bucket, total=3
        page1 = client.get("/api/superadmin/assessments?limit=2&offset=0", headers=headers)
        assert page1.status_code == 200, page1.text
        b1 = page1.json()
        assert b1["custom_tests"]["total"] == 3
        assert b1["assignments"]["total"] == 3
        assert [x["test_id"] for x in b1["custom_tests"]["items"]] == ["ct_newest", "ct_middle"]
        assert [x["assignment_id"] for x in b1["assignments"]["items"]] == ["asg_3", "asg_2"]

        newest_ct = b1["custom_tests"]["items"][0]
        assert {
            "test_id",
            "student_id",
            "exam",
            "subjects",
            "question_count",
            "status",
            "score",
            "accuracy",
            "created_at",
            "submitted_at",
        } <= set(newest_ct.keys())
        assert newest_ct["exam"] == "jee_advanced"
        assert newest_ct["subjects"] == ["Mathematics"]
        assert newest_ct["question_count"] == 20
        assert newest_ct["status"] == "submitted"
        assert newest_ct["score"] == 72
        assert newest_ct["accuracy"] == 90.0
        assert newest_ct["submitted_at"] == "2026-12-15T12:40:00+00:00"

        asg2 = b1["assignments"]["items"][1]
        assert {
            "assignment_id",
            "title",
            "creator",
            "subject",
            "question_count",
            "due_date",
            "submissions_count",
            "completed_count",
        } <= set(asg2.keys())
        assert asg2["creator"] == "teacher"
        assert asg2["subject"] == "chemistry"
        assert asg2["question_count"] == 3
        assert asg2["submissions_count"] == 2
        assert asg2["completed_count"] == 1

        # Page 2: limit=2, offset=2 -> oldest 1 item in each bucket, total remains 3
        page2 = client.get("/api/superadmin/assessments?limit=2&offset=2", headers=headers)
        assert page2.status_code == 200, page2.text
        b2 = page2.json()
        assert b2["custom_tests"]["total"] == 3
        assert b2["assignments"]["total"] == 3
        assert [x["test_id"] for x in b2["custom_tests"]["items"]] == ["ct_oldest"]
        assert b2["custom_tests"]["items"][0]["status"] == "generated"
        assert "score" not in b2["custom_tests"]["items"][0]
        assert [x["assignment_id"] for x in b2["assignments"]["items"]] == ["asg_1"]
        assert b2["assignments"]["items"][0]["creator"] == "parent"

        # H-7 bound enforcement
        over = client.get("/api/superadmin/assessments?limit=201", headers=headers)
        assert over.status_code == 422

        assert writes == [], f"GET /assessments must never mutate store: {writes}"


def _assert_freshness_and_durability(body: Dict[str, Any]) -> None:
    """Task 7.4 assertion helper: UTC ISO-8601 `generated_at` + honest `durability` badge."""
    from datetime import datetime

    gen = body.get("generated_at")
    assert isinstance(gen, str) and gen, f"Missing generated_at in monitoring response: {body}"
    parsed = datetime.fromisoformat(gen)
    assert parsed.tzinfo is not None, f"generated_at must be timezone-aware UTC ISO-8601: {gen}"
    assert body.get("durability") == "volatile"


class TestFeeds:
    def test_feeds_endpoints_filters_pagination_workflow_stats_and_freshness(
        self, client: TestClient, monkeypatch
    ) -> None:
        """Task 7.3 & 7.4: all five monitoring feeds + freshness/durability + hand-counted workflow stats."""
        from datetime import datetime, timedelta, timezone

        db, writes = _install_write_spy_db(monkeypatch)
        headers = _admin_headers()

        now = datetime.now(timezone.utc)
        recent_iso = (now - timedelta(hours=2)).isoformat()
        recent_iso_2 = (now - timedelta(hours=1)).isoformat()
        old_iso = (now - timedelta(hours=72)).isoformat()

        # 1. Seed diagnostic tests across statuses
        db.collection("diagnostic_tests").document("diag_t1").set(
            {
                "test_id": "diag_t1",
                "student_id": "stu_a",
                "exam_type": "JEE_MAIN",
                "total_questions": 30,
                "duration_minutes": 180,
                "status": "generated",
                "created_at": old_iso,
            }
        )
        db.collection("diagnostic_tests").document("diag_t2").set(
            {
                "test_id": "diag_t2",
                "student_id": "stu_b",
                "exam_type": "NEET",
                "total_questions": 45,
                "duration_minutes": 180,
                "status": "submitted",
                "created_at": recent_iso,
            }
        )
        db.collection("diagnostic_tests").document("diag_t3").set(
            {
                "test_id": "diag_t3",
                "student_id": "stu_c",
                "exam_type": "JEE_ADVANCED",
                "total_questions": 54,
                "duration_minutes": 180,
                "status": "analyzed",
                "analytics_id": "rep_live_1",
                "created_at": recent_iso_2,
            }
        )

        # 2. Seed diagnostic + custom submissions (2 recent in last 24h, 1 older than 24h)
        db.collection("test_submissions").document("sub_diag_2").set(
            {
                "submission_id": "sub_diag_2",
                "test_id": "diag_t2",
                "student_id": "stu_b",
                "exam_type": "NEET",
                "score": 140,
                "max_score": 180,
                "accuracy": 77.78,
                "submission_time": recent_iso,
            }
        )
        db.collection("test_submissions").document("sub_diag_3").set(
            {
                "submission_id": "sub_diag_3",
                "test_id": "diag_t3",
                "student_id": "stu_c",
                "exam_type": "JEE_ADVANCED",
                "score": 100,
                "max_score": 160,
                "accuracy": 62.5,
                "submission_time": old_iso,
            }
        )
        db.collection("custom_attempts").document("att_custom_1").set(
            {
                "attemptId": "att_custom_1",
                "testId": "ct_feed_1",
                "studentId": "stu_a",
                "examId": "jee_main",
                "score": 48,
                "totalMarks": 60,
                "accuracy": 80.0,
                "createdAt": recent_iso_2,
            }
        )

        # 3. Seed analytics reports covering live, mock, and fallback generation (2 recent, 1 old)
        db.collection("analytics_reports").document("rep_live_1").set(
            {
                "analytics_id": "rep_live_1",
                "student_id": "stu_c",
                "test_id": "diag_t3",
                "exam_type": "JEE_ADVANCED",
                "generated_at": recent_iso_2,
                "ai_insights": {
                    "overall_assessment": "Strong Mechanics, weak Optics",
                    "strengths": ["Mechanics"],
                    "weaknesses": ["Ray Optics", "Electrostatics"],
                },
                "priority_topics": [{"topic": "Ray Optics"}, {"topic": "Electrostatics"}],
                "metadata": {"has_ai_insights": True},
            }
        )
        db.collection("analytics_reports").document("rep_mock_1").set(
            {
                "analytics_id": "rep_mock_1",
                "student_id": "stu_x",
                "test_id": "diag_t_mock",
                "exam_type": "JEE_MAIN",
                "generated_at": recent_iso,
                "summary_headline": "Mock generated summary",
                "weak_topics": ["Thermodynamics"],
                "metadata": {"mock": True},
            }
        )
        db.collection("analytics_reports").document("rep_fallback_1").set(
            {
                "analytics_id": "rep_fallback_1",
                "student_id": "stu_y",
                "test_id": "diag_t_fb",
                "exam_type": "NEET",
                "generated_at": old_iso,
                "summary_headline": "Rule-based fallback summary",
                "weak_topics": ["Genetics", "Ecology", "Biomolecules"],
                "metadata": {"has_ai_insights": False, "used_fallback": True},
            }
        )

        # 4. Seed schedules (1 active gemini, 1 generating fallback)
        db.collection("schedules").document("sched_live").set(
            {
                "schedule_id": "sched_live",
                "student_id": "stu_c",
                "exam_type": "JEE_ADVANCED",
                "days_total": 14,
                "days_completed": 5,
                "status": "active",
                "generated_at": recent_iso_2,
                "source": "gemini",
            }
        )
        db.collection("schedules").document("sched_gen").set(
            {
                "schedule_id": "sched_gen",
                "student_id": "stu_b",
                "exam_type": "NEET",
                "total_days": 14,
                "days": [{"day_number": 1, "completed": True}, {"day_number": 2, "completed": False}],
                "status": "generating",
                "generated_date": recent_iso,
                "used_fallback": True,
            }
        )

        writes.clear()

        # --- GET /tests ---
        tests_res = client.get("/api/superadmin/tests?status=analyzed", headers=headers)
        assert tests_res.status_code == 200, tests_res.text
        tb = tests_res.json()
        _assert_freshness_and_durability(tb)
        assert tb["total"] == 1
        assert tb["items"][0]["test_id"] == "diag_t3"
        assert {
            "test_id",
            "exam",
            "total_questions",
            "duration_minutes",
            "status",
            "student_count",
            "created_at",
        } <= set(tb["items"][0].keys())
        assert tb["items"][0]["status"] == "analyzed"

        # --- GET /submissions (diagnostic + custom, filter by test_id, paginated) ---
        subs_all = client.get("/api/superadmin/submissions?limit=2&offset=0", headers=headers)
        assert subs_all.status_code == 200, subs_all.text
        sb = subs_all.json()
        _assert_freshness_and_durability(sb)
        assert sb["total"] == 3
        assert len(sb["items"]) == 2
        assert sb["items"][0]["type"] == "custom"
        assert sb["items"][0]["submission_id"] == "att_custom_1"
        assert {
            "submission_id",
            "test_id",
            "student_id",
            "type",
            "score",
            "total_marks",
            "accuracy",
            "submitted_at",
        } <= set(sb["items"][0].keys())

        subs_filtered = client.get("/api/superadmin/submissions?test_id=diag_t2", headers=headers)
        assert subs_filtered.status_code == 200
        assert subs_filtered.json()["total"] == 1
        assert subs_filtered.json()["items"][0]["type"] == "diagnostic"
        assert subs_filtered.json()["items"][0]["submission_id"] == "sub_diag_2"

        # --- GET /analytics (provider_status live|mock|fallback) ---
        an_all = client.get("/api/superadmin/analytics", headers=headers)
        assert an_all.status_code == 200, an_all.text
        ab = an_all.json()
        _assert_freshness_and_durability(ab)
        assert ab["total"] == 3
        first_an = ab["items"][0]
        assert {
            "report_id",
            "student_id",
            "test_id",
            "generated_at",
            "summary_headline",
            "weak_topics_count",
            "ai_provider_status",
        } <= set(first_an.keys())
        assert first_an["ai_provider_status"] == "live"
        assert first_an["weak_topics_count"] == 2
        assert first_an["summary_headline"] == "Strong Mechanics, weak Optics"

        for expected_provider in ("live", "mock", "fallback"):
            flt = client.get(
                f"/api/superadmin/analytics?provider_status={expected_provider}",
                headers=headers,
            )
            assert flt.status_code == 200
            assert flt.json()["total"] == 1
            assert flt.json()["items"][0]["ai_provider_status"] == expected_provider

        # --- GET /schedules ---
        sch_res = client.get("/api/superadmin/schedules", headers=headers)
        assert sch_res.status_code == 200, sch_res.text
        schb = sch_res.json()
        _assert_freshness_and_durability(schb)
        assert schb["total"] == 2
        for item in schb["items"]:
            assert {
                "schedule_id",
                "student_id",
                "exam",
                "days_total",
                "days_completed",
                "status",
                "generated_at",
                "source",
            } <= set(item.keys())
        sources_by_id = {x["schedule_id"]: x["source"] for x in schb["items"]}
        assert sources_by_id == {"sched_live": "gemini", "sched_gen": "fallback"}
        gen_row = next(x for x in schb["items"] if x["schedule_id"] == "sched_gen")
        assert gen_row["days_completed"] == 1

        # --- GET /assessments freshness & per-group durability ---
        asg_res = client.get("/api/superadmin/assessments", headers=headers)
        assert asg_res.status_code == 200
        asgb = asg_res.json()
        _assert_freshness_and_durability(asgb)
        assert asgb["custom_tests"]["durability"] == "volatile"
        assert asgb["assignments"]["durability"] == "volatile"

        # --- GET /workflow-stats (hand-counted pipeline counters) ---
        wf_res = client.get("/api/superadmin/workflow-stats", headers=headers)
        assert wf_res.status_code == 200, wf_res.text
        wfb = wf_res.json()
        _assert_freshness_and_durability(wfb)
        # diag_t2 was submitted and has no analytics_reports match -> pending_analysis == 1
        assert wfb["pending_analysis"] == 1
        # rep_live_1 + rep_mock_1 within 24h -> analyses_last_24h == 2
        assert wfb["analyses_last_24h"] == 2
        # sub_diag_2 + att_custom_1 within 24h -> submissions_last_24h == 2
        assert wfb["submissions_last_24h"] == 2
        assert wfb["submissions_24h"] == 2
        # sched_gen has status == "generating" -> schedules_generating_now == 1
        assert wfb["schedules_generating_now"] == 1

        assert writes == [], f"Feeds GETs must remain read-only: {writes}"
