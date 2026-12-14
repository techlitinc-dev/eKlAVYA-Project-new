"""
Phase 10.5 Verification Suite: AI Analytics End-to-End & Backend Gap Fixes

This test suite comprehensively tests:
1. Robust question extraction (direct 'questions', section-nested 'sections[...].questions', fallback assembly).
2. Answer key type matching (int keys, str keys, question_id keys).
3. Analytics generation pipeline execution (HTTP 202 with analytics_id).
4. Report retrieval (HTTP 200 with overview, subject_analysis, topic_analysis, priority_topics).
5. Analytics insights and high-priority weak topics extraction.
6. Rigorous authentication and security authorization (401 unauthenticated, 403 cross-student,
   403 student test-wide, 403 unlinked parent, 200 linked parent).
"""

import pytest
from datetime import datetime, timezone
from fastapi.testclient import TestClient

from models.diagnostic_test_models import Question, QuestionType, Difficulty
from models.analytics_models import AnalyticsRequest
from services.analytics_service import AnalyticsService
from services.score_calculator import ScoreCalculator
from services.token_service import generate_student_access_token, generate_access_token
from utils.firebase_config import get_firestore_client


@pytest.fixture(autouse=True)
def _isolate_live_gemini(monkeypatch):
    """Keep this suite deterministic and offline: stub Gemini at the boundary."""
    from services.gemini_analytics_service import GeminiAnalyticsService
    from utils.gemini_client import GeminiClient

    def _stub_analytics(self, *args, **kwargs):
        return {
            "strengths": ["Consistent attempt rate in mock analytics"],
            "weaknesses": ["Kinematics numerical accuracy"],
            "learning_patterns": [],
            "overall_assessment": "Deterministic unit-test insights",
            "study_strategy": "Review weak topics and retry missed questions",
        }

    def _no_live_gemini(self, *args, **kwargs):
        raise RuntimeError("Live Gemini calls are disabled in the unit test suite")

    monkeypatch.setattr(GeminiAnalyticsService, "generate_analytics", _stub_analytics)
    monkeypatch.setattr(GeminiClient, "generate_content", _no_live_gemini)
    monkeypatch.setattr(GeminiClient, "generate_content_stream", _no_live_gemini)


@pytest.fixture
def auth_tokens():
    student_a = generate_student_access_token("child_demo_aarav", "aarav")
    student_b = generate_student_access_token("child_c65f2bd08f93", "priya.sharma")
    parent_linked = generate_access_token("parent_demo_eklavya", "rajesh.sharma@eklavya.ai")
    parent_unlinked = generate_access_token("parent_unlinked_999", "unlinked@example.com")
    return {
        "student_a": student_a,
        "student_b": student_b,
        "parent_linked": parent_linked,
        "parent_unlinked": parent_unlinked,
    }


# ─── 1. Question Extraction Tests ──────────────────────────────────────────

def test_question_extraction_direct_questions():
    """Verify extracting questions from test_data['questions']."""
    service = AnalyticsService(enable_cache=False)
    db = get_firestore_client()
    test_id = "test_fixture_direct_questions"
    
    q_data = {
        "question_id": f"{test_id}_q001",
        "question_number": 1,
        "question_text": "Sample question text for direct testing verification.",
        "options": {"A": "Opt A", "B": "Opt B", "C": "Opt C", "D": "Opt D"},
        "correct_answer": "A",
        "question_type": QuestionType.SINGLE_CORRECT,
        "marks": 4,
        "negative_marks": -1,
        "difficulty": Difficulty.MEDIUM,
        "topic": "Kinematics",
        "subject": "Physics"
    }
    
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "exam_type": "JEE_MAIN",
        "questions": [q_data]
    })
    
    data, questions = service._retrieve_test_questions(test_id)
    assert len(questions) == 1
    assert questions[0].question_id == f"{test_id}_q001"
    assert questions[0].subject == "Physics"


def test_question_extraction_sections_nested():
    """Verify extracting questions from sections with section-level subject fallback."""
    service = AnalyticsService(enable_cache=False)
    db = get_firestore_client()
    test_id = "test_fixture_sections_nested"
    
    sec_q = {
        "question_id": f"{test_id}_q001",
        "question_number": 1,
        "question_text": "Sample section question text for testing verification.",
        "options": {"A": "10 m/s", "B": "20 m/s", "C": "30 m/s", "D": "40 m/s"},
        "correct_answer": "B",
        "question_type": QuestionType.SINGLE_CORRECT,
        "marks": 4,
        "negative_marks": -1,
        "difficulty": Difficulty.MEDIUM,
        "topic": "Mechanics",
        # subject omitted to verify section subject inheritance
    }
    
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "exam_type": "JEE_MAIN",
        "sections": [
            {
                "section_name": "Section P - Physics",
                "subject": "Physics",
                "questions": [sec_q]
            }
        ]
    })
    
    data, questions = service._retrieve_test_questions(test_id)
    assert len(questions) == 1
    assert questions[0].question_id == f"{test_id}_q001"
    assert questions[0].subject == "Physics"


def test_question_extraction_multiple_sections():
    """Verify multiple sections across Physics, Chemistry, and Mathematics."""
    service = AnalyticsService(enable_cache=False)
    db = get_firestore_client()
    test_id = "test_fixture_multi_section"
    
    def make_q(num, subj, topic):
        return {
            "question_id": f"{test_id}_q{num:03d}",
            "question_number": num,
            "question_text": f"Question text for topic {topic} with minimum required length.",
            "options": {"A": "Ans A", "B": "Ans B", "C": "Ans C", "D": "Ans D"},
            "correct_answer": "A",
            "question_type": QuestionType.SINGLE_CORRECT,
            "marks": 4,
            "negative_marks": -1,
            "difficulty": Difficulty.MEDIUM,
            "topic": topic,
            "subject": subj
        }
    
    sections = [
        {"section_name": "Physics", "subject": "Physics", "questions": [make_q(1, "Physics", "Kinematics")]},
        {"section_name": "Chemistry", "subject": "Chemistry", "questions": [make_q(2, "Chemistry", "Equilibrium")]},
        {"section_name": "Mathematics", "subject": "Mathematics", "questions": [make_q(3, "Mathematics", "Calculus")]},
    ]
    
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "exam_type": "JEE_MAIN",
        "sections": sections
    })
    
    data, questions = service._retrieve_test_questions(test_id)
    assert len(questions) == 3
    subjects = [q.subject for q in questions]
    assert subjects == ["Physics", "Chemistry", "Mathematics"]


def test_question_extraction_fallback_assembly():
    """Verify fallback to assemble_diagnostic_test if doc has no questions or sections."""
    service = AnalyticsService(enable_cache=False)
    db = get_firestore_client()
    test_id = "test_fixture_scheduled_bare"
    
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "student_id": "child_demo_aarav",
        "exam_type": "JEE_MAIN",
        "scheduled_date": datetime.now(timezone.utc).isoformat(),
        "status": "scheduled"
    })
    
    data, questions = service._retrieve_test_questions(test_id)
    assert len(questions) == 15
    assert all(isinstance(q, Question) for q in questions)


# ─── 2. Answer Key Matching Tests ──────────────────────────────────────────

def test_score_calculation_answer_key_types():
    """Verify grading with integer keys, string keys, and question_id keys."""
    calc = ScoreCalculator()
    q = Question(
        question_id="q_calc_001",
        question_number=1,
        question_text="A particle moves along a straight line with uniform acceleration.",
        options={"A": "v = u + at", "B": "v = u - at", "C": "v = at", "D": "v = u"},
        correct_answer="A",
        question_type=QuestionType.SINGLE_CORRECT,
        marks=4,
        negative_marks=-1,
        difficulty=Difficulty.MEDIUM,
        topic="Kinematics",
        subject="Physics"
    )
    
    # 1. Integer key
    res_int = calc.calculate_test_score("t_calc", "s_calc", "JEE_MAIN", [q], {1: "A"})
    assert res_int.correct == 1
    assert res_int.total_marks_obtained == 4
    
    # 2. String key
    res_str = calc.calculate_test_score("t_calc", "s_calc", "JEE_MAIN", [q], {"1": "A"})
    assert res_str.correct == 1
    assert res_str.total_marks_obtained == 4
    
    # 3. Question ID key
    res_qid = calc.calculate_test_score("t_calc", "s_calc", "JEE_MAIN", [q], {"q_calc_001": "A"})
    assert res_qid.correct == 1
    assert res_qid.total_marks_obtained == 4


# ─── 3. Full Analytics Pipeline & Endpoints ─────────────────────────────────

def test_analytics_full_pipeline_and_endpoints(client, auth_tokens):
    """Test POST /generate -> GET /{id} -> GET /insights -> GET /weak-topics -> GET /student/{id}."""
    db = get_firestore_client()
    test_id = "test_verification_e2e"
    
    # Seed test document
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "student_id": "child_demo_aarav",
        "exam_type": "JEE_MAIN",
        "status": "completed",
        "scheduled_date": datetime.now(timezone.utc).isoformat()
    })
    
    headers_a = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    
    # 1. POST /api/analytics/generate
    gen_resp = client.post(
        "/api/analytics/generate",
        json={
            "test_id": test_id,
            "student_id": "child_demo_aarav",
            "answers": {"1": "A", "2": "B", "6": "A", "11": "D"},
            "include_ai_insights": True,
            "use_cache": False
        },
        headers=headers_a
    )
    assert gen_resp.status_code == 202
    gen_data = gen_resp.json()
    assert "analytics_id" in gen_data
    assert gen_data["status"] == "pending"
    analytics_id = gen_data["analytics_id"]
    
    # 2. GET /api/analytics/{analytics_id}
    rep_resp = client.get(f"/api/analytics/{analytics_id}", headers=headers_a)
    assert rep_resp.status_code == 200
    report = rep_resp.json()
    assert report["overview"]["test_id"] == test_id
    assert report["overview"]["student_id"] == "child_demo_aarav"
    assert len(report["subject_analysis"]) == 3
    assert len(report["topic_analysis"]) == 15
    assert len(report["priority_topics"]) <= 10
    assert report["overview"]["total_score"] >= 0
    assert report["overview"]["max_score"] > 0
    
    # 3. GET /api/analytics/{analytics_id}/weak-topics
    wt_resp = client.get(f"/api/analytics/{analytics_id}/weak-topics", headers=headers_a)
    assert wt_resp.status_code == 200
    weak_topics = wt_resp.json()
    assert isinstance(weak_topics, list)
    for topic in weak_topics:
        assert topic["priority"].upper() == "HIGH"
    
    # 4. GET /api/analytics/{analytics_id}/insights
    in_resp = client.get(f"/api/analytics/{analytics_id}/insights", headers=headers_a)
    assert in_resp.status_code == 200
    insights = in_resp.json()
    assert "strengths" in insights
    assert "weaknesses" in insights
    
    # 5. GET /api/analytics/student/{student_id}
    hist_resp = client.get("/api/analytics/student/child_demo_aarav", headers=headers_a)
    assert hist_resp.status_code == 200
    history = hist_resp.json()
    assert len(history) >= 1
    assert history[0]["overview"]["student_id"] == "child_demo_aarav"


def get_error_msg(resp):
    data = resp.json()
    if isinstance(data, dict):
        return data.get("detail") or data.get("error", {}).get("message") or str(data)
    return str(data)


# ─── 4. Security & Authorization Matrix ─────────────────────────────────────

def test_analytics_security_unauthenticated_401(client):
    """Requests without token must receive HTTP 401."""
    resp = client.get("/api/analytics/analytics_dummy_123")
    assert resp.status_code == 401
    assert "Authorization header required" in get_error_msg(resp)


def test_analytics_security_invalid_token_401(client):
    """Requests with malformed token must receive HTTP 401."""
    resp = client.get(
        "/api/analytics/analytics_dummy_123",
        headers={"Authorization": "Bearer not_a_valid_token"}
    )
    assert resp.status_code == 401


def test_analytics_security_cross_student_report_403(client, auth_tokens):
    """Student B cannot access Student A's report (HTTP 403)."""
    # First generate report for Student A
    headers_a = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    gen_resp = client.post(
        "/api/analytics/generate",
        json={
            "test_id": "test_b5da78359b71",
            "student_id": "child_demo_aarav",
            "answers": {"1": "A"},
            "include_ai_insights": False,
            "use_cache": False
        },
        headers=headers_a
    )
    assert gen_resp.status_code == 202
    analytics_id = gen_resp.json()["analytics_id"]
    
    # Student B attempts to read Student A's report
    headers_b = {"Authorization": f"Bearer {auth_tokens['student_b']}"}
    resp = client.get(f"/api/analytics/{analytics_id}", headers=headers_b)
    assert resp.status_code == 403
    assert "Students can only access their own reports" in get_error_msg(resp)


def test_analytics_security_cross_student_history_403(client, auth_tokens):
    """Student B cannot query Student A's analytics history (HTTP 403)."""
    headers_b = {"Authorization": f"Bearer {auth_tokens['student_b']}"}
    resp = client.get("/api/analytics/student/child_demo_aarav", headers=headers_b)
    assert resp.status_code == 403
    assert "Students can only access their own reports" in get_error_msg(resp)


def test_analytics_security_student_cannot_access_test_wide_403(client, auth_tokens):
    """Students are forbidden from test-wide reports (HTTP 403)."""
    headers_a = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    resp = client.get("/api/analytics/test/test_b5da78359b71", headers=headers_a)
    assert resp.status_code == 403
    assert "Students cannot access test-wide summary reports" in get_error_msg(resp)


def test_analytics_security_unlinked_parent_403(client, auth_tokens):
    """Parent not linked to the student cannot access report (HTTP 403)."""
    headers_a = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    gen_resp = client.post(
        "/api/analytics/generate",
        json={
            "test_id": "test_b5da78359b71",
            "student_id": "child_demo_aarav",
            "answers": {"1": "A"},
            "include_ai_insights": False,
            "use_cache": False
        },
        headers=headers_a
    )
    analytics_id = gen_resp.json()["analytics_id"]
    
    headers_unlinked = {"Authorization": f"Bearer {auth_tokens['parent_unlinked']}"}
    resp = client.get(f"/api/analytics/{analytics_id}", headers=headers_unlinked)
    assert resp.status_code == 403
    assert "Parents can only access reports for their own children" in get_error_msg(resp)


def test_analytics_security_linked_parent_200(client, auth_tokens):
    """Linked parent can access their child's report (HTTP 200)."""
    headers_a = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    gen_resp = client.post(
        "/api/analytics/generate",
        json={
            "test_id": "test_b5da78359b71",
            "student_id": "child_demo_aarav",
            "answers": {"1": "A"},
            "include_ai_insights": False,
            "use_cache": False
        },
        headers=headers_a
    )
    analytics_id = gen_resp.json()["analytics_id"]
    
    headers_linked = {"Authorization": f"Bearer {auth_tokens['parent_linked']}"}
    resp = client.get(f"/api/analytics/{analytics_id}", headers=headers_linked)
    assert resp.status_code == 200
    assert resp.json()["overview"]["student_id"] == "child_demo_aarav"
