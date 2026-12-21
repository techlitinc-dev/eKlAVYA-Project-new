"""
Comprehensive Unit & Integration Tests for MARKS & SATHEE Backend Features

Tests all newly added domains from Ref_Docs:
1. Chapter-wise PYQ Bank (CPYQB) & Single-Question Practice Mode (MCQ + NAT)
2. Multi-Step Custom Test Generator (CTG: Step 1, Step 2, Generate, Submit, Analysis)
3. Revision Flash Cards (RFC) & Formula Cards Deck
4. Smart Notebooks, Bookmarking & Automated Error Notebook
5. Teacher / Parent Homework Assignments (Join Code, Student Submit, Classroom Analytics)
6. Daily Goals, Monthly Activity Heatmap, Daily Dose 5-Q Sprint & Weekly Leagues
7. Medical / NEET NCERT Line-by-Line Modules & Revision Zones
8. SATHEE AI Hub: Vision OCR, SSE Streaming Doubt Solver, Similar Question Generator,
   AI Rank & Percentile Predictor, College Cutoffs Explorer

Run from Backend/:
    venv/bin/python -m pytest tests/test_marks_and_sathee_endpoints.py -v
"""

import json
import os
import sys

# Ensure deterministic offline execution during tests
os.environ["HERMES_MOCK"] = "true"

import pytest
from fastapi.testclient import TestClient

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from main import app  # noqa: E402
from models.marks_sathee_models import RankPredictRequest  # noqa: E402
from services.ai_hub_admissions_service import (  # noqa: E402
    AIHubAdmissionsService,
    compute_rank_prediction,
    detect_subject_from_text,
)
from services.cpyqb_ctg_service import evaluate_question_attempt  # noqa: E402
from services.rfc_notebook_assignment_service import (  # noqa: E402
    determine_league,
    load_all_flashcards,
)


# ─── Test authentication helpers (real JWTs via token_service) ───────────
from services import token_service  # noqa: E402


def sauth(uid: str) -> dict:
    """Bearer headers for a student principal."""
    return {"Authorization": "Bearer " + token_service.generate_student_access_token(child_id=uid, username=uid)}


def pauth(pid: str) -> dict:
    """Bearer headers for a parent principal."""
    return {"Authorization": "Bearer " + token_service.generate_access_token(parent_id=pid)}


def adminauth() -> dict:
    """Bearer headers for a superadmin principal."""
    return {"Authorization": "Bearer " + token_service.generate_superadmin_access_token(admin_id="admin_test_01", email="admin_test@eklavya.ai")}



def grant_premium_for_child(child_id: str) -> None:
    """Seed an active Premium subscription for the child's owning parent."""
    from utils.firebase_config import get_firestore_client
    from datetime import datetime, timedelta, timezone

    db = get_firestore_client()
    parent_id = f"parent_premium_for_{child_id}"
    db.collection("children").document(child_id).set(
        {"child_id": child_id, "name": child_id, "parent_id": parent_id}, merge=True
    )
    db.collection("subscriptions").document(parent_id).set({
        "subscription_id": f"sub_{parent_id}",
        "parent_id": parent_id,
        "plan_id": "premium_yearly",
        "plan_name": "Premium Yearly",
        "status": "active",
        "start_date": datetime.now(timezone.utc).isoformat(),
        "end_date": (datetime.now(timezone.utc) + timedelta(days=365)).isoformat(),
        "payment_id": f"pay_seed_{child_id}",
        "currency": "INR",
        "amount_paid": 999900,
    })


@pytest.fixture(scope="module")
def client() -> TestClient:
    return TestClient(app)


# ─── 1. Pure Unit Logic Tests ────────────────────────────────────────────

class TestPureGradingAndModels:
    def test_mcq_grading_correct_and_incorrect(self):
        q = {"type": "MCQ", "correctOption": "B", "correctMarks": 4, "negativeMarks": -1}
        assert evaluate_question_attempt(q, "B", None) == (True, 4)
        assert evaluate_question_attempt(q, "a", None) == (False, -1)
        assert evaluate_question_attempt(q, None, None) == (False, 0)

    def test_nat_grading_with_tolerance(self):
        q = {
            "type": "NAT",
            "numericalAnswer": 36.0,
            "numericalTolerance": 0.1,
            "correctMarks": 4,
            "negativeMarks": 0,
        }
        assert evaluate_question_attempt(q, None, 36.05) == (True, 4)
        assert evaluate_question_attempt(q, None, 35.5) == (False, 0)

    def test_league_tiers(self):
        assert determine_league(120) == ("Bronze", 200)
        assert determine_league(340) == ("Silver", 500)
        assert determine_league(650) == ("Gold", 900)
        assert determine_league(1100) == ("Diamond", 1500)
        assert determine_league(1800) == ("Master", None)

    def test_subject_detection(self):
        assert detect_subject_from_text("Mitochondria and ribosome in eukaryotic cell") == "Biology"
        assert detect_subject_from_text("Calculate molarity and enthalpy of reaction") == "Chemistry"
        assert detect_subject_from_text("Evaluate the definite integral of sin(x)") == "Mathematics"
        assert detect_subject_from_text("Centripetal force on a particle of mass m") == "Physics"

    def test_rank_prediction_calibration(self):
        res = compute_rank_prediction(
            RankPredictRequest(
                exam="jee_main",
                rawMarks=215,
                maxMarks=300,
                category="OBC-NCL",
                shiftDifficulty="moderate",
            )
        )
        assert 90.0 <= res.predictedPercentile <= 99.99
        assert res.predictedAIR >= 1
        assert res.categoryRank < res.predictedAIR
        assert res.airRange["min"] <= res.predictedAIR <= res.airRange["max"]
        # GAP-049: no fabricated year-by-year trend; confidence is a measured
        # value derived from the predicted range width.
        assert res.historicalTrend == []
        spread = res.airRange["max"] - res.airRange["min"]
        half_spread = spread / 2
        expected_confidence = round(max(0.3, min(0.9, 1.0 - 3.0 * (half_spread / res.predictedAIR))), 2)
        assert res.confidenceScore == expected_confidence
        assert res.confidenceScore < 0.94  # never the old fixed claim
        assert "statistical estimate" in (res.disclaimer or "").lower()

    def test_flashcards_seeded_from_syllabus(self):
        cards = load_all_flashcards()
        assert len(cards) >= 10
        card_ids = {c["cardId"] for c in cards}
        assert "gauss_law" in card_ids
        assert "rolling_incline" in card_ids


# ─── 2. Domain 2: Chapter-wise PYQ Bank & Practice Mode ──────────────────

class TestCPYQBAndPracticeEndpoints:
    def test_hierarchical_pyq_listing(self, client: TestClient):
        r = client.get(
            "/api/cpyqb/exam/jee_main/subject/physics/chapter/rotational_motion/topic/moment_of_inertia/questions",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
        )
        assert r.status_code == 200
        body = r.json()
        assert body["status"] is True
        assert body["totalCount"] >= 2
        q_ids = [q["id"] for q in body["questions"]]
        assert "q_jee_2024_ph_01" in q_ids

    def test_filter_pyq_by_nat_and_revision_zone(self, client: TestClient):
        r = client.get(
            "/api/cpyqb/questions",
            params={
                "examId": "jee_main",
                "qType": "NAT",
                "revisionZone": "trap_zone",
            },
            headers=sauth("stu_pyq_01"),
        )
        assert r.status_code == 200
        qs = r.json()["questions"]
        # Bank contains exactly these three jee_main NAT trap_zone questions
        # (all memory_based from the original dataset; verified 2025-12-04).
        assert {q["id"] for q in qs} == {
            "q_jee_2024_ph_02",
            "q_jee_2023_ch_03",
            "q_jm_2016_ch_ato_02",
        }
        assert all(q["type"] == "NAT" for q in qs)

    def test_practice_mode_correct_mcq_and_nat(self, client: TestClient):
        # Correct MCQ
        r1 = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={
                "questionId": "q_jee_2024_ph_01",
                "selectedOption": "A",
                "timeSpentSeconds": 65,
            },
        )
        assert r1.status_code == 200
        d1 = r1.json()
        assert d1["isCorrect"] is True
        assert d1["marksAwarded"] == 4
        assert d1["userPointsEarned"] == 5
        assert d1["loggedToErrorNotebook"] is False

        # Correct NAT
        r2 = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={
                "questionId": "q_jee_2024_ph_02",
                "numericalAnswer": 36.0,
                "timeSpentSeconds": 90,
            },
        )
        assert r2.status_code == 200
        assert r2.json()["isCorrect"] is True
        assert r2.json()["marksAwarded"] == 4

    def test_practice_attempt_rejected_for_unpublished_question(self, client: TestClient):
        # ja_2025_p1_physics_q14 is an official MATCHING question held unpublished
        # (pendingEngineSupport); students must not be able to attempt it directly.
        r = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={"questionId": "ja_2025_p1_physics_q14", "selectedOption": "C"},
        )
        assert r.status_code == 404

    def test_practice_mode_nat_official_range_key(self, client: TestClient):
        # ja_2025_p2_mathematics_q9 official key: "[0.7 to 0.8]" — values inside the
        # official range are correct, outside are not (JEE Advanced range marking).
        inside = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={"questionId": "ja_2025_p2_mathematics_q9", "numericalAnswer": 0.75},
        )
        assert inside.status_code == 200
        assert inside.json()["isCorrect"] is True
        assert inside.json()["marksAwarded"] == 4

        boundary = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={"questionId": "ja_2025_p2_mathematics_q9", "numericalAnswer": 0.8},
        )
        assert boundary.json()["isCorrect"] is True

        outside = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={"questionId": "ja_2025_p2_mathematics_q9", "numericalAnswer": 0.9},
        )
        assert outside.json()["isCorrect"] is False
        assert outside.json()["marksAwarded"] == 0

    def test_practice_mode_nat_discrete_or_key(self, client: TestClient):
        # ja_2025_p1_physics_q11 official key: "0.5 OR 0.75" — either exact value
        # is correct; anything else is not.
        for good in (0.5, 0.75):
            r = client.post(
                "/api/solving-modes/practice/start",
                params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
                json={"questionId": "ja_2025_p1_physics_q11", "numericalAnswer": good},
            )
            assert r.status_code == 200
            assert r.json()["isCorrect"] is True, good
            assert r.json()["marksAwarded"] == 4
        bad = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={"questionId": "ja_2025_p1_physics_q11", "numericalAnswer": 0.6},
        )
        assert bad.json()["isCorrect"] is False
        assert bad.json()["marksAwarded"] == 0


class TestUnpublishedQuestionSecurity:
    """Students must not retrieve, attempt, or grade unpublished questions
    through ANY endpoint — listings, direct IDs, daily dose, notebooks,
    assignments, or generated tests. (Post-import audit hardening.)"""

    UNPUBLISHED = [
        "ja_2025_p1_physics_q14",      # MATCHING (held)
        "ja_2025_p2_mathematics_q5",   # MCQ_MULTIPLE (held)
        "ja_2025_p2_physics_q4",       # official bonus, no key (held)
    ]
    PUBLISHED_MCQ = "ja_2025_p1_mathematics_q1"  # official key C

    def test_bookmark_unpublished_rejected(self, client: TestClient):
        for qid in self.UNPUBLISHED:
            r = client.post(
                "/api/notebook/question",
                params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
                json={"questionId": qid, "notebookIds": ["nb_sec_test"]},
            )
            assert r.status_code == 404, qid

    def test_report_unpublished_rejected(self, client: TestClient):
        for qid in self.UNPUBLISHED:
            r = client.post(
                f"/api/cpyqb/questions/{qid}/report",
                params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
                json={"reason": "wrong_answer"},
            )
            assert r.status_code == 404, qid

    def test_assignment_create_rejects_unpublished_ids(self, client: TestClient):
        r = client.post(
            "/api/assignment/teacher/create",
            headers=adminauth(),
            json={"title": "Sec test", "questionIds": list(self.UNPUBLISHED)},
        )
        assert r.status_code == 400

    def test_assignment_serves_only_published_content(self, client: TestClient):
        r = client.post(
            "/api/assignment/teacher/create",
            headers=adminauth(),
            json={"title": "Sec mixed", "questionIds": [self.PUBLISHED_MCQ, *self.UNPUBLISHED]},
        )
        assert r.status_code == 201
        body = r.json()
        assert body["questionCount"] == 1
        got = client.get(f"/api/assignment/student/id/{body['joinCode']}", headers=sauth('stu_sec_01'))
        assert got.status_code == 200
        served = got.json()["data"]["questions"]
        assert [q["id"] for q in served] == [self.PUBLISHED_MCQ]

    def test_daily_dose_excludes_unpublished(self, client: TestClient):
        r = client.get("/api/targets/daily-dose", params={"examId": "jee_advanced"}, headers=sauth("stu_sec_01"))
        assert r.status_code == 200
        served_ids = {q["id"] for q in r.json()["data"]["questions"]}
        assert served_ids.isdisjoint(self.UNPUBLISHED)

    def test_daily_dose_submit_does_not_grade_unpublished(self, client: TestClient):
        # Correct answer to a held question must earn nothing.
        r = client.post(
            "/api/targets/daily-dose/submit",
            params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
            json={"responses": [{"questionId": "ja_2025_p1_physics_q14", "selectedOption": "C"}]},
        )
        assert r.status_code == 200
        data = r.json().get("data", r.json())
        assert data.get("correct", data.get("correctCount", 0)) == 0

    def test_ctg_generated_test_excludes_unpublished(self, client: TestClient):
        r = client.post(
            "/api/custom-test/generate",
            params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
            json={
                "examId": "jee_advanced",
                "subjectIds": ["physics", "chemistry", "mathematics"],
                "durationMinutes": 60,
                "title": "Sec CTG sweep",
            },
        )
        assert r.status_code in (200, 201)
        served_ids = {q["id"] for q in r.json()["questions"]}
        assert served_ids, "expected a non-empty generated test"
        assert served_ids.isdisjoint(self.UNPUBLISHED)

    def test_published_question_flows_unaffected(self, client: TestClient):
        # listing, practice attempt and bookmark all work for published content
        lst = client.get("/api/cpyqb/questions", params={"examId": "jee_advanced", "years": "2025", "limit": 100}, headers=sauth("stu_sec_01"))
        assert self.PUBLISHED_MCQ in {q["id"] for q in lst.json()["questions"]}
        att = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
            json={"questionId": self.PUBLISHED_MCQ, "selectedOption": "C"},
        )
        assert att.status_code == 200
        assert att.json()["isCorrect"] is True
        bm = client.post(
            "/api/notebook/question",
            params={"student_id": "stu_sec_01"}, headers=sauth("stu_sec_01"),
            json={"questionId": self.PUBLISHED_MCQ, "notebookIds": ["nb_sec_test"]},
        )
        assert bm.status_code == 200

    def test_practice_mode_incorrect_logs_to_error_notebook(self, client: TestClient):
        r = client.post(
            "/api/solving-modes/practice/start",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
            json={
                "questionId": "q_jee_2023_ph_03",
                "selectedOption": "D",  # wrong (correct is B)
                "timeSpentSeconds": 40,
            },
        )
        assert r.status_code == 200
        body = r.json()
        assert body["isCorrect"] is False
        assert body["marksAwarded"] == -1
        assert body["loggedToErrorNotebook"] is True
        assert body["errorId"] is not None

        # Verify pyqFilter=incorrect returns this question
        r_filt = client.get(
            "/api/cpyqb/questions",
            params={"pyqFilter": "incorrect"}, headers=sauth("stu_pyq_01"),
        )
        assert r_filt.status_code == 200
        inc_ids = [q["id"] for q in r_filt.json()["questions"]]
        assert "q_jee_2023_ph_03" in inc_ids


# ─── 3. Domain 3: Custom Test Generator (CTG) ────────────────────────────

class TestCustomTestGeneratorEndpoints:
    def test_full_ctg_lifecycle(self, client: TestClient):
        # Step 1: Exams & Subjects (Phase 0: requires verified auth)
        r1 = client.get("/api/custom-test/build/step1", headers=sauth("stu_ctg_01"))
        assert r1.status_code == 200
        exams = {e["id"]: e for e in r1.json()["exams"]}
        assert "jee_main" in exams
        assert "neet" in exams

        # Step 2: Chapters for selected subjects (Phase 0: requires verified auth)
        r2 = client.post(
            "/api/custom-test/build/step2",
            headers=sauth("stu_ctg_01"),
            json={"examId": "jee_main", "subjectIds": ["physics", "mathematics"]},
        )
        assert r2.status_code == 200
        step2 = r2.json()
        assert len(step2["chapters"]) >= 2
        assert 60 in step2["suggestedTimeDurations"]

        # Step 3: Synthesize Custom Test
        r3 = client.post(
            "/api/custom-test/generate",
            params={"student_id": "stu_ctg_01"}, headers=sauth("stu_ctg_01"),
            json={
                "examId": "jee_main",
                "title": "Physics & Maths Sprint CTG",
                "subjectIds": ["physics", "mathematics"],
                "chapterAllocations": [
                    {"chapterId": "rotational_motion", "questionCount": 2},
                    {"chapterId": "definite_integration", "questionCount": 1},
                ],
                "durationMinutes": 45,
            },
        )
        assert r3.status_code == 201
        gen = r3.json()
        test_id = gen["testId"]
        assert gen["totalQuestions"] == 3
        assert gen["totalMarks"] == 12

        # Step 4: Submit Custom Test Attempt
        r4 = client.post(
            "/api/custom-test/submit",
            params={"student_id": "stu_ctg_01"}, headers=sauth("stu_ctg_01"),
            json={
                "testId": test_id,
                "timeTakenSeconds": 240,
                "responses": [
                    {
                        "questionId": "q_jee_2024_ph_01",
                        "selectedOption": "A",  # Correct (+4)
                        "status": "answered",
                        "timeTaken": 70,
                    },
                    {
                        "questionId": "q_jee_2024_ph_02",
                        "numericalValue": 10.0,  # Wrong NAT (0)
                        "status": "answered",
                        "timeTaken": 90,
                    },
                    {
                        "questionId": "q_jee_2024_ma_01",
                        "selectedOption": "B",  # Correct (+4)
                        "status": "answered",
                        "timeTaken": 80,
                    },
                ],
            },
        )
        assert r4.status_code == 200
        sub = r4.json()
        assert sub["score"] == 8
        assert sub["correct"] == 2
        assert sub["incorrect"] == 1
        assert sub["attempted"] == 3
        assert "Physics" in sub["subjectBreakdown"]
        assert "Mathematics" in sub["subjectBreakdown"]

        # Step 5: Fetch Diagnostic Report Card Analysis (Phase 0: owner-scoped auth)
        r5 = client.get(f"/api/custom-test/analysis/{test_id}", headers=sauth("stu_ctg_01"))
        assert r5.status_code == 200
        analysis = r5.json()["data"]
        assert analysis["studentScore"] == 8
        assert analysis["topperScore"] >= analysis["studentScore"]
        assert "speedMetrics" in analysis


# ─── 4. Domain 4: Revision Flash Cards (RFC) & Formula Cards ─────────────

class TestRevisionFlashCardsEndpoints:
    def test_deck_single_card_and_mastery(self, client: TestClient):
        r1 = client.get(
            "/api/rfc/subject/physics/chapter/electrostatics/cards",
            params={"student_id": "stu_rfc_01"}, headers=sauth("stu_rfc_01"),
        )
        assert r1.status_code == 200
        deck = r1.json()
        assert deck["totalCards"] >= 1
        assert deck["masteredCount"] == 0

        r2 = client.get(
            "/api/rfc/subject/physics/chapter/electrostatics/card/gauss_law",
            params={"student_id": "stu_rfc_01"}, headers=sauth("stu_rfc_01"),
        )
        assert r2.status_code == 200
        assert "varepsilon_0" in r2.json()["data"]["backFormulaHtml"]

        r3 = client.post(
            "/api/rfc/mastery",
            params={"student_id": "stu_rfc_01"}, headers=sauth("stu_rfc_01"),
            json={"cardId": "gauss_law", "masteryLevel": "mastered"},
        )
        assert r3.status_code == 200
        assert r3.json()["data"]["userMasteryLevel"] == "mastered"

        r4 = client.get(
            "/api/rfc/subject/physics/chapter/electrostatics/cards",
            params={"student_id": "stu_rfc_01"}, headers=sauth("stu_rfc_01"),
        )
        assert r4.json()["masteredCount"] == 1


# ─── 5. Domain 5: Smart Notebooks, Bookmarking & Error Notebook ──────────

class TestSmartAndErrorNotebooks:
    def test_smart_notebook_crud_and_bookmarking(self, client: TestClient):
        student = "stu_nb_01"
        r_create = client.post(
            "/api/notebook",
            params={"student_id": student}, headers=sauth(student),
            json={
                "title": "Rotational Motion Traps",
                "colorHex": "#FF5722",
                "subjectId": "physics",
            },
        )
        assert r_create.status_code == 201
        nb_id = r_create.json()["notebookId"]

        # Pin notebook
        r_pin = client.patch(
            f"/api/notebook/{nb_id}",
            params={"student_id": student}, headers=sauth(student),
            json={"isPinned": True},
        )
        assert r_pin.status_code == 200
        assert r_pin.json()["isPinned"] is True

        # Bookmark question with note
        r_bm = client.post(
            "/api/notebook/question",
            params={"student_id": student}, headers=sauth(student),
            json={
                "questionId": "q_jee_2024_ph_01",
                "notebookIds": [nb_id],
                "studentNote": "Use parallel axis theorem carefully!",
            },
        )
        assert r_bm.status_code == 200

        # List questions in notebook
        r_qs = client.get(
            f"/api/notebook/{nb_id}/questions",
            params={"student_id": student}, headers=sauth(student),
        )
        assert r_qs.status_code == 200
        assert r_qs.json()["totalQuestions"] == 1
        assert (
            r_qs.json()["questions"][0]["studentNote"]
            == "Use parallel axis theorem carefully!"
        )

        # Verify question is also starred in CPYQB filter
        r_star = client.get(
            "/api/cpyqb/questions",
            params={"pyqFilter": "starred"}, headers=sauth(student),
        )
        assert r_star.status_code == 200
        assert r_star.json()["totalCount"] == 1

    def test_create_notebook_jwt_only_survives_memory_reset(self, client: TestClient, monkeypatch):
        from services import rfc_notebook_assignment_service as svc

        student = "stu_nb_jwt_only"
        r_create = client.post(
            "/api/notebook",
            headers=sauth(student),
            json={"title": "JWT Only Notebook", "colorHex": "#6366F1", "subjectId": "physics"},
        )
        assert r_create.status_code == 201
        nb_id = r_create.json()["notebookId"]

        # Simulate a backend restart: in-memory cache is empty, Firestore keeps the doc.
        monkeypatch.setitem(svc._ECOSYSTEM_STATE["notebooks"], student, {})
        svc._ECOSYSTEM_STATE["notebook_questions"].pop(nb_id, None)

        r_list = client.get("/api/notebook", headers=sauth(student))
        assert r_list.status_code == 200
        ids = [n["notebookId"] for n in r_list.json()["notebooks"]]
        assert nb_id in ids

    def test_create_notebook_cloud_write_failure_returns_503_and_rolls_back(
        self, client: TestClient, monkeypatch
    ):
        from services import rfc_notebook_assignment_service as svc
        from middleware import auth_middleware
        from utils import firebase_config

        student = "stu_nb_503"
        fake_db = svc._notebook_firestore_db()
        assert fake_db is not None

        # The outage simulation below patches the global Firestore client, which the
        # session-revocation check also uses. Keep auth functional (not revoked) so the
        # request reaches the notebook service and observes the simulated write failure.
        monkeypatch.setattr(auth_middleware, "_token_session_state", lambda token: False)

        class FailingDoc:
            def set(self, doc):
                raise RuntimeError("simulated firestore outage")

        class FailingCollection:
            def document(self, doc_id):
                return FailingDoc()

        monkeypatch.setattr(fake_db, "collection", lambda name: FailingCollection())
        monkeypatch.setattr(firebase_config, "is_using_real_firestore", lambda: True)

        r = client.post(
            "/api/notebook",
            headers=sauth(student),
            json={"title": "Must Not Persist", "colorHex": "#6366F1", "subjectId": "physics"},
        )
        assert r.status_code == 503
        assert svc._ECOSYSTEM_STATE["notebooks"].get(student, {}) == {}

        monkeypatch.undo()
        r_list = client.get("/api/notebook", headers=sauth(student))
        assert r_list.status_code == 200
        assert "Must Not Persist" not in [n["title"] for n in r_list.json()["notebooks"]]

    def test_bookmark_after_memory_reset_preserves_stored_notebook(self, client: TestClient, monkeypatch):
        from services import rfc_notebook_assignment_service as svc

        student = "stu_nb_rehydrate"
        r_create = client.post(
            "/api/notebook",
            headers=sauth(student),
            json={"title": "My Custom Formulas", "colorHex": "#10B981", "subjectId": "chemistry"},
        )
        assert r_create.status_code == 201
        nb_id = r_create.json()["notebookId"]

        monkeypatch.setitem(svc._ECOSYSTEM_STATE["notebooks"], student, {})
        svc._ECOSYSTEM_STATE["notebook_questions"].pop(nb_id, None)

        r_bm = client.post(
            "/api/notebook/question",
            headers=sauth(student),
            json={"questionId": "q_jee_2024_ph_01", "notebookIds": [nb_id], "studentNote": "Remember sign"},
        )
        assert r_bm.status_code == 200

        r_list = client.get("/api/notebook", headers=sauth(student))
        match = next(n for n in r_list.json()["notebooks"] if n["notebookId"] == nb_id)
        assert match["title"] == "My Custom Formulas"
        assert match["questionCount"] == 1

    def test_error_notebook_listing_and_resolution(self, client: TestClient):
        # stu_pyq_01 logged an error earlier in TestCPYQBAndPracticeEndpoints
        r_err = client.get(
            "/api/notebook/errors",
            params={"status": "unresolved"}, headers=sauth("stu_pyq_01"),
        )
        assert r_err.status_code == 200
        body = r_err.json()
        assert body["totalCount"] >= 1
        error_id = body["items"][0]["errorId"]

        # Resolve error
        r_res = client.post(
            f"/api/notebook/errors/{error_id}/resolve",
            params={"student_id": "stu_pyq_01"}, headers=sauth("stu_pyq_01"),
        )
        assert r_res.status_code == 200
        assert r_res.json()["data"]["isMastered"] is True

        # Verify it now appears under status=mastered
        r_mast = client.get(
            "/api/notebook/errors",
            params={"status": "mastered"}, headers=sauth("stu_pyq_01"),
        )
        assert r_mast.status_code == 200
        assert r_mast.json()["totalCount"] >= 1


# ─── 6. Domain 8: Teacher / Parent Homework Assignments ──────────────────

class TestHomeworkAssignmentsFlow:
    def test_teacher_create_student_join_and_analytics(self, client: TestClient):
        r_create = client.post(
            "/api/assignment/teacher/create",
            headers=adminauth(),
            json={
                "title": "Weekly Electrostatics & Rotation Drill",
                "subjectId": "physics",
                "questionIds": ["q_jee_2024_ph_01", "q_jee_2023_ph_03"],
                "dueDate": "2026-10-30T23:59:59Z",
                "timeLimitMinutes": 30,
            },
        )
        assert r_create.status_code == 201
        created = r_create.json()
        join_code = created["joinCode"]
        assert len(join_code) == 6
        assert join_code in created["shareUrl"]

        # Student fetches assignment via 6-char joinCode
        r_fetch = client.get(f"/api/assignment/student/id/{join_code}", headers=sauth("stu_hw_01"))
        assert r_fetch.status_code == 200
        assert r_fetch.json()["data"]["totalQuestions"] == 2

        # Student 1 gets both right (+8)
        r_sub1 = client.post(
            f"/api/assignment/student/id/{join_code}/submit",
            params={"student_id": "stu_hw_01"}, headers=sauth("stu_hw_01"),
            json={
                "timeTakenSeconds": 110,
                "responses": [
                    {"questionId": "q_jee_2024_ph_01", "selectedOption": "A"},
                    {"questionId": "q_jee_2023_ph_03", "selectedOption": "B"},
                ],
            },
        )
        assert r_sub1.status_code == 200
        assert r_sub1.json()["data"]["score"] == 8
        assert r_sub1.json()["data"]["rank"] == 1

        # Student 2 gets 1 right, 1 wrong (+3)
        r_sub2 = client.post(
            f"/api/assignment/student/id/{join_code}/submit",
            params={"student_id": "stu_hw_02"}, headers=sauth("stu_hw_02"),
            json={
                "timeTakenSeconds": 150,
                "responses": [
                    {"questionId": "q_jee_2024_ph_01", "selectedOption": "A"},
                    {"questionId": "q_jee_2023_ph_03", "selectedOption": "C"},
                ],
            },
        )
        assert r_sub2.status_code == 200
        assert r_sub2.json()["data"]["score"] == 3
        assert r_sub2.json()["data"]["rank"] == 2

        # Teacher views classroom analytics
        r_an = client.get(f"/api/assignment/student/id/{join_code}/analysis", headers=adminauth())
        assert r_an.status_code == 200
        an = r_an.json()
        assert an["totalSubmissions"] == 2
        assert an["highestScore"] == 8
        assert an["averageScore"] == 5.5
        assert an["questionErrorRates"][0]["questionId"] == "q_jee_2023_ph_03"
        assert an["questionErrorRates"][0]["errorRatePercentage"] == 50.0


# ─── 7. Domain 9 & 10: Daily Goals, Heatmap, Daily Dose, Leagues & NEET ──

class TestGoalsHeatmapLeaguesAndNeet:
    def test_daily_goal_daily_dose_heatmap_and_leagues(self, client: TestClient):
        student = "stu_goal_01"
        r_goal = client.post(
            "/api/targets/update",
            params={"student_id": student}, headers=sauth(student),
            json={"dailyTargetQuestions": 5},
        )
        assert r_goal.status_code == 200

        r_dose = client.get(
            "/api/targets/daily-dose",
            params={"examId": "jee_main"}, headers=sauth(student),
        )
        assert r_dose.status_code == 200
        qs = r_dose.json()["data"]["questions"]
        assert len(qs) >= 3

        r_sub = client.post(
            "/api/targets/daily-dose/submit",
            params={"student_id": student}, headers=sauth(student),
            json={
                "date": "2026-10-22",
                "responses": [
                    {"questionId": "q_jee_2024_ph_01", "selectedOption": "A"},
                    {"questionId": "q_jee_2023_ph_03", "selectedOption": "B"},
                    {"questionId": "q_jee_2024_ch_01", "selectedOption": "C"},
                    {"questionId": "q_jee_2024_ma_01", "selectedOption": "B"},
                    {"questionId": "q_jee_2024_ph_02", "numericalValue": 36.0},
                ],
            },
        )
        assert r_sub.status_code == 200
        assert r_sub.json()["data"]["correct"] == 5
        assert r_sub.json()["data"]["pointsEarned"] == 100

        r_hm = client.get(
            "/api/targets/heatmap",
            params={"month": "2026-10"}, headers=sauth(student),
        )
        assert r_hm.status_code == 200
        hm = r_hm.json()
        assert hm["totalSolvedInMonth"] == 5
        assert hm["longestStreak"] >= 1
        oct_22 = next(d for d in hm["days"] if d["date"] == "2026-10-22")
        assert oct_22["solvedCount"] == 5
        assert oct_22["targetMet"] is True

        r_lb = client.get(
            "/api/leaderboard/achievements",
            params={"student_id": student}, headers=sauth(student),
        )
        assert r_lb.status_code == 200
        assert r_lb.json()["weeklyPoints"] >= 100
        assert len(r_lb.json()["topRankers"]) == 5

    def test_neet_ncert_modules(self, client: TestClient):
        r = client.get(
            "/api/neet/ncert/subject/biology/modules",
            params={"student_id": "stu_neet_01"}, headers=sauth("stu_neet_01"),
        )
        assert r.status_code == 200
        mods = r.json()["modules"]
        assert len(mods) >= 2
        assert mods[0]["book"] == "Class 11 Biology"
        assert "125-144" in mods[0]["ncertPages"]


# ─── 8. SATHEE AI Hub & Admissions Microservices ─────────────────────────

def _make_test_png(width: int = 64, height: int = 64) -> bytes:
    import struct
    import zlib

    def _chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    raw = b"".join(b"\x00" + b"\xff\xff\xff" * width for _ in range(height))
    return (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", ihdr)
        + _chunk(b"IDAT", zlib.compress(raw))
        + _chunk(b"IEND", b"")
    )


class TestSatheeAIHubAndAdmissions:
    def test_vision_ocr(self, client: TestClient):
        import hashlib
        from unittest.mock import patch

        png = _make_test_png(120, 60)
        extracted = "Evaluate $\\int_0^{\\pi/2} \\sin(x) dx = 1$."
        with (
            patch("services.ai_hub_admissions_service.AI_HUB_MOCK", False),
            patch.object(
                AIHubAdmissionsService,
                "_call_gemini_vision",
                return_value={"readable": True, "confidence": 0.96, "text": extracted},
            ),
        ):
            r = client.post(
                "/api/ai-hub/vision/ocr",
                files={"image": ("question.png", png, "image/png")},
                data={"detectMath": "true", "language": "en"},
                headers=sauth("child_ocr_1"),
            )
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body["hasEquations"] is True
        assert body["detectedSubject"] == "Mathematics"
        assert body["ocrText"] == extracted
        assert body["confidence"] == 0.96
        assert body["boundingBoxes"] == []
        assert body["requestId"].startswith("ocr_")
        assert body["imageSha256"] == hashlib.sha256(png).hexdigest()

    def test_vision_ocr_never_uses_stale_text_hint(self, client: TestClient):
        from unittest.mock import patch

        png = _make_test_png(120, 60)
        chemistry_q = "When propene (CH3-CH=CH2) reacts with HBr in the absence of peroxide, what is the major product?"
        with (
            patch("services.ai_hub_admissions_service.AI_HUB_MOCK", False),
            patch.object(
                AIHubAdmissionsService,
                "_call_gemini_vision",
                return_value={"readable": True, "confidence": 0.98, "text": chemistry_q},
            ) as vision_mock,
        ):
            r = client.post(
                "/api/ai-hub/vision/ocr",
                files={"image": ("chem.png", png, "image/png")},
                data={
                    "detectMath": "true",
                    "language": "en",
                    "textHint": "A uniform rod of mass M and length L is hinged at one end.",
                },
                headers=sauth("child_ocr_2"),
            )
        assert r.status_code == 200
        body = r.json()
        assert body["ocrText"] == chemistry_q
        assert "uniform rod" not in body["ocrText"]
        assert body["detectedSubject"] == "Chemistry"
        assert vision_mock.call_count == 1

    def test_vision_ocr_rejects_unreadable_or_low_confidence(self, client: TestClient):
        from unittest.mock import patch

        png = _make_test_png(120, 60)
        for vision_result in (
            {"readable": False, "confidence": 0.1, "text": ""},
            {"readable": True, "confidence": 0.2, "text": "blurry guess"},
            {"readable": True, "confidence": 0.95, "text": ""},
        ):
            with (
                patch("services.ai_hub_admissions_service.AI_HUB_MOCK", False),
                patch.object(AIHubAdmissionsService, "_call_gemini_vision", return_value=vision_result),
            ):
                r = client.post(
                    "/api/ai-hub/vision/ocr",
                    files={"image": ("blurry.png", png, "image/png")},
                    data={"textHint": "A uniform rod of mass M and length L"},
                    headers=sauth("child_ocr_3"),
                )
            assert r.status_code == 422
            assert "uniform rod" not in r.text
            assert "clear" in r.json()["error"]["message"].lower() or "clear" in str(r.json()).lower()

    def test_vision_ocr_rejects_non_image_and_tiny_image(self, client: TestClient):
        r_text = client.post(
            "/api/ai-hub/vision/ocr",
            files={"image": ("fake.png", b"not an image at all, just plain text bytes", "image/png")},
            headers=sauth("child_ocr_4"),
        )
        assert r_text.status_code == 422

        r_tiny = client.post(
            "/api/ai-hub/vision/ocr",
            files={"image": ("tiny.png", _make_test_png(1, 1), "image/png")},
            headers=sauth("child_ocr_4"),
        )
        assert r_tiny.status_code == 422

    def test_vision_ocr_requires_auth(self, client: TestClient):
        r = client.post(
            "/api/ai-hub/vision/ocr",
            files={"image": ("question.png", _make_test_png(), "image/png")},
        )
        assert r.status_code == 401

    def test_vision_ocr_requires_an_image(self, client: TestClient):
        r = client.post(
            "/api/ai-hub/vision/ocr",
            data={"detectMath": "true", "language": "en"},
            headers=sauth("child_ocr_5"),
        )
        assert r.status_code == 422
        assert "No image received" in str(r.json())

    def test_streaming_socratic_doubt_sse(self, client: TestClient):
        import asyncio
        from unittest.mock import patch

        answer = (
            "### Concept Analysis\nA central inverse-square force is conservative.\n\n"
            "### Step-by-Step Reasoning\nFor a circular orbit, $F = mv^2/r$ gives $K = k/(2r)$.\n\n"
            "### Solution\n$$E = K + U = -\\frac{k}{2r}$$"
        )
        with (
            patch("services.ai_hub_admissions_service.AI_HUB_MOCK", False),
            patch(
                "utils.gemini_client.GeminiClient.generate_content_async",
                new=lambda self, **kwargs: asyncio.sleep(0, result=answer),
            ),
        ):
            with client.stream(
                "POST",
                "/api/ai-hub/chat/stream",
                json={
                    "query": "A particle moves in a circle under F = -k/r^2. Find total mechanical energy.",
                    "subject": "Physics",
                    "exam": "jee",
                    "mode": "step_by_step",
                },
                headers=sauth("child_stream_1"),
            ) as response:
                assert response.status_code == 200
                assert "text/event-stream" in response.headers.get("content-type", "")
                lines = [line for line in response.iter_lines() if line]
                assert any("analyzing" in ln for ln in lines)
                assert any("reasoning" in ln for ln in lines)
                assert any("solution" in ln for ln in lines)
                assert lines[-1] == "data: [DONE]"

    def test_streaming_socratic_doubt_requires_auth(self, client: TestClient):
        r = client.post(
            "/api/ai-hub/chat/stream",
            json={"query": "What is 2+2?", "subject": "Mathematics"},
        )
        assert r.status_code == 401

    def test_streaming_socratic_doubt_never_fabricates_fallback(self, client: TestClient, monkeypatch):
        import asyncio
        from unittest.mock import patch

        import services.ai_hub_admissions_service as svc

        # The suite pins HERMES_MOCK=true for deterministic offline runs; this
        # test exercises the live-provider failure path explicitly.
        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.setenv("GOOGLE_API_KEY", "test-key-present")

        def _boom(self, prompt):
            raise RuntimeError("simulated Gemini outage")
            yield  # pragma: no cover - generator semantics

        with patch("utils.gemini_client.GeminiClient.generate_content_stream", new=_boom):
            with client.stream(
                "POST",
                "/api/ai-hub/chat/stream",
                json={
                    "query": "Which organelle is the powerhouse of the cell?",
                    "subject": "Biology",
                    "exam": "neet",
                    "mode": "step_by_step",
                },
                headers=sauth("child_stream_2"),
            ) as response:
                assert response.status_code == 200
                lines = [line for line in response.iter_lines() if line]
                assert any('"stage": "error"' in ln for ln in lines)
                assert not any("k}{2r}" in ln or "circular orbit" in ln for ln in lines)
                assert lines[-1] == "data: [DONE]"

    def test_generate_similar_questions(self, client: TestClient, monkeypatch):
        grant_premium_for_child("child_stream_2")
        # GAP-019: live path returns validated provider items; failures 503
        # (never unrelated templates). Mock the provider to a valid payload.
        import services.ai_hub_admissions_service as svc

        class _FakeClient:
            def generate_content(self, prompt):
                assert "infinite ladder" in prompt
                return json.dumps([
                    {
                        "questionText": "Variant: infinite ladder with R = 4 ohm series, 8 ohm shunt.",
                        "options": [
                            {"key": "A", "text": "4 ohm"},
                            {"key": "B", "text": "8 ohm"},
                            {"key": "C", "text": "6 ohm"},
                            {"key": "D", "text": "2 ohm"},
                        ],
                        "correctOption": "A",
                        "explanation": "Self-similarity gives a quadratic; the positive root is 4 ohm.",
                    },
                    {
                        "questionText": "Variant: two ladders cascaded, each cell 1 ohm / 2 ohm.",
                        "options": [
                            {"key": "A", "text": "1 ohm"},
                            {"key": "B", "text": "2 ohm"},
                        ],
                        "correctOption": "B",
                        "explanation": "Each ladder resolves to 2 ohm; cascading preserves the value.",
                    },
                    {
                        "questionText": "Variant: ladder terminated by a 3 ohm load.",
                        "options": [
                            {"key": "A", "text": "3 ohm"},
                            {"key": "B", "text": "5 ohm"},
                        ],
                        "correctOption": "A",
                        "explanation": "The termination matches the characteristic impedance.",
                    },
                ])

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.setenv("GOOGLE_API_KEY", "test-key-present")
        monkeypatch.setattr(
            "utils.gemini_client.get_gemini_client", lambda: _FakeClient()
        )
        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            headers=sauth("child_stream_2"),
            json={
                "questionText": "Find the equivalent resistance of an infinite ladder network.",
                "subject": "Physics",
                "topic": "Current Electricity",
                "difficulty": "medium",
                "count": 3,
            },
        )
        assert r.status_code == 200
        body = r.json()
        assert body["success"] is True
        assert body.get("mock") is False
        assert len(body["questions"]) == 3
        assert len(body["questions"][0]["options"]) == 4

    def test_generate_similar_questions_provider_failure_is_503(
        self, client: TestClient, monkeypatch
    ):
        grant_premium_for_child("child_stream_2")
        # GAP-019: no unrelated template content when the provider fails.
        import services.ai_hub_admissions_service as svc

        class _FailingClient:
            def generate_content(self, prompt):
                raise RuntimeError("provider down")

        monkeypatch.setattr(svc, "AI_HUB_MOCK", False)
        monkeypatch.setenv("GOOGLE_API_KEY", "test-key-present")
        monkeypatch.setattr(
            "utils.gemini_client.get_gemini_client", lambda: _FailingClient()
        )
        r = client.post(
            "/api/ai-hub/qa/generate-similar-questions",
            headers=sauth("child_stream_2"),
            json={"questionText": "Find the equivalent resistance.", "count": 3},
        )
        assert r.status_code == 503
        assert "capacitor" not in r.text.lower()

    def test_rank_predictor_and_college_cutoffs(self, client: TestClient):
        grant_premium_for_child("child_stream_2")
        r_pred = client.post(
            "/api/ai-hub/rank/predict",
            headers=sauth("child_stream_2"),
            json={
                "exam": "jee_main",
                "rawMarks": 230,
                "maxMarks": 300,
                "category": "OBC-NCL",
                "shiftDifficulty": "moderate",
            },
        )
        assert r_pred.status_code == 200
        pred = r_pred.json()
        assert pred["predictedPercentile"] > 95.0
        assert pred["categoryRank"] < pred["predictedAIR"]

        r_col = client.get(
            "/api/ai-hub/colleges/cutoffs",
            params={
                "collegeId": "iit_bombay",
                "category": "General",
                "studentAir": 120,
            },
            headers=sauth("child_stream_2"),
        )
        assert r_col.status_code == 200
        col = r_col.json()["data"]
        assert col["id"] == "iit_bombay"
        branches = {b["branchCode"]: b for b in col["branches"]}
        # AIR 120 is > 68 (CSE cutoff) so CSE is False, but <= 480 (EE cutoff) so EE is True
        assert branches["CSE"]["isEligible"] is False
        assert branches["EE"]["isEligible"] is True

    def test_mht_cet_coep_cutoffs_and_percentile_eligibility(self, client: TestClient):
        # MHT-CET colleges are percentile-based (never mixed with JEE rank logic)
        r = client.get(
            "/api/ai-hub/colleges/cutoffs",
            params={"exam": "mht_cet", "category": "OPEN", "studentPercentile": 99.5},
            headers=sauth("child_stream_2"),
        )
        assert r.status_code == 200
        colleges = r.json()["colleges"]
        coep = next(c for c in colleges if c["id"] == "coep_pune")
        assert coep["name"] == "COEP Technological University, Pune"
        assert coep["city"] == "Pune" and coep["state"] == "Maharashtra"
        branches = {b["branchCode"]: b for b in coep["branches"]}
        # 99.5 >= Mechanical 2024 CAP R1 OPEN 99.23 -> eligible; E&TC 99.73 -> not
        assert branches["ME"]["isEligible"] is True
        assert branches["ETC"]["isEligible"] is False
        # Verified record preserves year, round, quota, category and source
        rec = branches["ME"]["cutoffRecord"]
        assert rec["year"] == 2024
        assert rec["round"] == "CAP Round I"
        assert rec["quota"] == "MH_STATE"
        assert rec["category"] == "OPEN"
        assert rec["source"].startswith("http")
        assert rec["closingPercentile"] == 99.23
        # Categories without verified records (e.g. SC) -> Data unavailable,
        # eligibility stays unknown (None), never guessed
        r2 = client.get(
            "/api/ai-hub/colleges/cutoffs",
            params={"exam": "mht_cet", "category": "SC", "studentPercentile": 99.9},
            headers=sauth("child_stream_2"),
        )
        assert r2.status_code == 200
        sc_branch = r2.json()["colleges"][0]["branches"][0]
        assert sc_branch["dataAvailable"] is False
        assert sc_branch["isEligible"] is None
        # JEE rank-based flow is untouched by the percentile path
        r3 = client.get(
            "/api/ai-hub/colleges/cutoffs",
            params={"exam": "jee_main", "category": "General"},
            headers=sauth("child_stream_2"),
        )
        assert r3.status_code == 200
        assert all(c["exam"] == "jee_main" for c in r3.json()["colleges"])


# ─── 12. Authentication & Authorization Security (impersonation fix) ─────

import jwt as pyjwt  # noqa: E402
from datetime import datetime, timedelta  # noqa: E402


def _craft_token(claims: dict, expired: bool = False) -> str:
    # Mirror token_service's naive-utcnow epoch convention; +/-24h keeps the
    # valid case safely in the future and the expired case safely in the past.
    now = datetime.utcnow()
    delta = timedelta(hours=-24) if expired else timedelta(hours=24)
    payload = dict(claims)
    payload.setdefault("iat", int(now.timestamp()))
    payload["exp"] = int((now + delta).timestamp())
    payload.setdefault("type", "access")
    return pyjwt.encode(payload, token_service._get_jwt_secret(), algorithm="HS256")


def tauth(tid: str) -> dict:
    """Bearer headers for a teacher-role principal (crafted; no teacher issuer exists)."""
    return {"Authorization": "Bearer " + _craft_token({"parent_id": tid, "role": "teacher"})}


class TestAuthenticationAndAuthorization:
    """TASK: resolve_acting_user impersonation fix — identity must come only
    from a verified JWT; cross-student access only via authorized roles."""

    PUBLISHED_MCQ = "ja_2025_p1_mathematics_q1"

    # 1. Unauthenticated request with student_id param -> 401
    def test_unauthenticated_student_id_param_rejected(self, client: TestClient):
        r = client.get("/api/cpyqb/stats", params={"student_id": "stu_victim"})
        assert r.status_code == 401

    # 2. Invalid Bearer token -> 401 (and never treated as a raw user ID)
    def test_invalid_bearer_token_rejected(self, client: TestClient):
        for bad in ("not-a-token", "abc123", "x" * 20):
            r = client.get("/api/cpyqb/stats", headers={"Authorization": f"Bearer {bad}"})
            assert r.status_code == 401, bad

    # 3. Expired token -> 401
    def test_expired_token_rejected(self, client: TestClient):
        tok = _craft_token({"child_id": "stu_exp", "student_id": "stu_exp",
                            "username": "stu_exp", "is_student": True}, expired=True)
        r = client.get("/api/cpyqb/stats", headers={"Authorization": f"Bearer {tok}"})
        assert r.status_code == 401

    # 4. Student A attempting to access Student B's marks -> 403
    def test_student_cannot_read_other_students_marks(self, client: TestClient):
        r = client.get("/api/cpyqb/stats",
                       params={"student_id": "stu_b"}, headers=sauth("stu_a"))
        assert r.status_code == 403

    # 5. Student A attempting to access Student B's notebook -> 403
    def test_student_cannot_read_other_students_notebook(self, client: TestClient):
        r = client.get("/api/notebook", params={"studentId": "stu_b"}, headers=sauth("stu_a"))
        assert r.status_code == 403
        r2 = client.get("/api/notebook/smart", params={"studentId": "stu_b"}, headers=sauth("stu_a"))
        assert r2.status_code == 403

    # 6. Student A attempting to act as Student B on assignments -> 403
    def test_student_cannot_submit_assignment_as_other(self, client: TestClient):
        r = client.post("/api/assignment/student/id/XXXXXX/submit",
                        params={"student_id": "stu_b"}, headers=sauth("stu_a"),
                        json={"responses": []})
        assert r.status_code == 403

    # 7. Parent accessing an unlinked child -> 403
    def test_parent_cannot_access_unlinked_child(self, client: TestClient):
        r = client.get("/api/cpyqb/stats",
                       params={"student_id": "child_not_linked_to_this_parent"},
                       headers=pauth("parent_demo_eklavya"))
        assert r.status_code == 403

    # 8. Parent accessing a linked child -> 200
    def test_parent_can_access_linked_child(self, client: TestClient):
        from services.child_service import ChildService
        children = ChildService.get_children_for_parent("parent_demo_eklavya")
        assert children, "demo parent should have a seeded linked child"
        child_id = children[0].child_id if hasattr(children[0], "child_id") else children[0]["child_id"]
        r = client.get("/api/cpyqb/stats",
                       params={"student_id": child_id}, headers=pauth("parent_demo_eklavya"))
        assert r.status_code == 200

    # 9/10. Teacher role: no roster registry exists -> deny by default (documented)
    def test_teacher_access_denied_without_roster(self, client: TestClient):
        r = client.get("/api/cpyqb/stats",
                       params={"student_id": "stu_any"}, headers=tauth("teacher_01"))
        assert r.status_code == 403

    # 11. Student attempting assignment creation -> 403
    def test_student_cannot_create_assignment(self, client: TestClient):
        r = client.post("/api/assignment/teacher/create", headers=sauth("stu_a"),
                        json={"title": "nope", "questionIds": [self.PUBLISHED_MCQ]})
        assert r.status_code == 403

    # 12. Parent attempting assignment creation -> 403
    def test_parent_cannot_create_assignment(self, client: TestClient):
        r = client.post("/api/assignment/teacher/create", headers=pauth("parent_demo_eklavya"),
                        json={"title": "nope", "questionIds": [self.PUBLISHED_MCQ]})
        assert r.status_code == 403

    # 12b. Teacher attempting assignment creation -> 403 (creation is SuperAdmin-only)
    def test_teacher_cannot_create_assignment(self, client: TestClient):
        r = client.post("/api/assignment/teacher/create", headers=tauth("teacher_01"),
                        json={"title": "nope", "questionIds": [self.PUBLISHED_MCQ]})
        assert r.status_code == 403

    # 13. Authorised creation (superadmin — the only assignment creator role) -> 201
    def test_superadmin_can_create_assignment(self, client: TestClient):
        r = client.post("/api/assignment/teacher/create", headers=adminauth(),
                        json={"title": "Admin drill", "questionIds": [self.PUBLISHED_MCQ]})
        assert r.status_code == 201

    def test_superadmin_can_create_assignment_with_autopicked_questions(self, client: TestClient):
        r = client.post(
            "/api/assignment/teacher/create",
            headers=adminauth(),
            json={"title": "Biology Auto Drill", "subjectId": "biology", "questionCount": 3},
        )
        assert r.status_code == 201, r.text
        body = r.json()
        assert len(body["joinCode"]) == 6
        assert body["questionCount"] >= 1
        fetched = client.get(f"/api/assignment/student/id/{body['joinCode']}", headers=adminauth())
        assert fetched.status_code == 200
        assert fetched.json()["data"]["joinCode"] == body["joinCode"]

    # 14. SuperAdmin cross-student access -> allowed
    def test_superadmin_can_access_any_student(self, client: TestClient):
        r = client.get("/api/cpyqb/stats",
                       params={"student_id": "stu_any"}, headers=adminauth())
        assert r.status_code == 200

    # 14b. Classroom analytics restricted to creator / superadmin
    def test_assignment_analytics_creator_only(self, client: TestClient):
        created = client.post("/api/assignment/teacher/create", headers=adminauth(),
                              json={"title": "Analytics drill", "questionIds": [self.PUBLISHED_MCQ]})
        code = created.json()["joinCode"]
        assert client.get(f"/api/assignment/student/id/{code}/analysis").status_code == 401
        assert client.get(f"/api/assignment/student/id/{code}/analysis",
                          headers=sauth("stu_a")).status_code == 403
        assert client.get(f"/api/assignment/student/id/{code}/analysis",
                          headers=adminauth()).status_code == 200


class TestParentAssignmentViewing:
    """TASK: parents must not create assignments but can view assignment
    details and their linked children's submission status."""

    PUBLISHED_MCQ = "ja_2025_p1_mathematics_q1"

    def _create_and_submit(self, client: TestClient, student_id: str) -> str:
        created = client.post(
            "/api/assignment/teacher/create", headers=adminauth(),
            json={"title": "Parent-view drill", "questionIds": [self.PUBLISHED_MCQ]},
        )
        assert created.status_code == 201
        code = created.json()["joinCode"]
        sub = client.post(
            f"/api/assignment/student/id/{code}/submit", headers=sauth(student_id),
            json={"timeTakenSeconds": 60, "responses": [{"questionId": self.PUBLISHED_MCQ, "selectedOption": "C"}]},
        )
        assert sub.status_code == 200
        return code

    def test_assignment_fetch_requires_authentication(self, client: TestClient):
        code = self._create_and_submit(client, "stu_pv_auth")
        assert client.get(f"/api/assignment/student/id/{code}").status_code == 401

    def test_parent_sees_linked_child_submission(self, client: TestClient):
        from services.child_service import ChildService
        children = ChildService.get_children_for_parent("parent_demo_eklavya")
        assert children
        child_id = children[0].child_id if hasattr(children[0], "child_id") else children[0]["child_id"]
        code = self._create_and_submit(client, child_id)
        r = client.get(f"/api/assignment/student/id/{code}", headers=pauth("parent_demo_eklavya"))
        assert r.status_code == 200
        subs = r.json()["data"]["viewerSubmissions"]
        assert [s["studentId"] for s in subs] == [child_id]
        assert subs[0]["correct"] == 1

    def test_unrelated_parent_sees_no_submissions(self, client: TestClient):
        code = self._create_and_submit(client, "stu_pv_other")
        r = client.get(f"/api/assignment/student/id/{code}", headers=pauth("parent_unrelated_1"))
        assert r.status_code == 200
        assert r.json()["data"]["viewerSubmissions"] == []

    def test_student_sees_only_own_submission(self, client: TestClient):
        code = self._create_and_submit(client, "stu_pv_self")
        client.post(
            f"/api/assignment/student/id/{code}/submit", headers=sauth("stu_pv_bystander"),
            json={"timeTakenSeconds": 45, "responses": [{"questionId": self.PUBLISHED_MCQ, "selectedOption": "A"}]},
        )
        r = client.get(f"/api/assignment/student/id/{code}", headers=sauth("stu_pv_self"))
        subs = r.json()["data"]["viewerSubmissions"]
        assert [s["studentId"] for s in subs] == ["stu_pv_self"]

    def test_superadmin_sees_all_submissions(self, client: TestClient):
        code = self._create_and_submit(client, "stu_pv_a")
        client.post(
            f"/api/assignment/student/id/{code}/submit", headers=sauth("stu_pv_b"),
            json={"timeTakenSeconds": 50, "responses": [{"questionId": self.PUBLISHED_MCQ, "selectedOption": "C"}]},
        )
        r = client.get(f"/api/assignment/student/id/{code}", headers=adminauth())
        assert len(r.json()["data"]["viewerSubmissions"]) == 2
