"""
Phase 11 Verification Suite: Personalized AI Study Schedule
Tests all schedule endpoints, role permissions, route collision fixes,
data-model parsing fixes, collection mismatches, and validation rules.
"""

import pytest
from datetime import datetime, timezone, timedelta
from fastapi.testclient import TestClient

from main import app
from services.token_service import generate_student_access_token, generate_access_token
from utils.firebase_config import get_firestore_client
from services.progress_tracker import ProgressTracker
from utils.schedule_context_builder import format_topic_list
from services.schedule_service import (
    ScheduleService,
    fetch_analytics_from_firestore,
    fetch_student_profile_from_firestore,
)


@pytest.fixture
def client():
    return TestClient(app)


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


# ─── 1. Authentication and Authorization Tests ──────────────────────────────

def test_active_schedule_unauthenticated(client):
    """GET /api/schedule/student/{student_id} requires Authorization header."""
    res = client.get("/api/schedule/student/child_demo_aarav")
    assert res.status_code == 401, f"Expected 401, got {res.status_code}: {res.text}"


def test_active_schedule_forbidden_cross_student(client, auth_tokens):
    """Student cannot inspect another student's schedule."""
    headers = {"Authorization": f"Bearer {auth_tokens['student_b']}"}
    res = client.get("/api/schedule/student/child_demo_aarav", headers=headers)
    assert res.status_code == 403, f"Expected 403, got {res.status_code}: {res.text}"


def test_active_schedule_authorized_student(client, auth_tokens):
    """Student can inspect their own active schedule (returns 200 with null or schedule object)."""
    headers = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    res = client.get("/api/schedule/student/child_demo_aarav", headers=headers)
    assert res.status_code == 200, f"Expected 200, got {res.status_code}: {res.text}"


def test_active_schedule_authorized_parent(client, auth_tokens):
    """Linked parent can inspect child's active schedule."""
    headers = {"Authorization": f"Bearer {auth_tokens['parent_linked']}"}
    res = client.get("/api/schedule/student/child_demo_aarav", headers=headers)
    assert res.status_code == 200, f"Expected 200, got {res.status_code}: {res.text}"


def test_active_schedule_forbidden_unlinked_parent(client, auth_tokens):
    """Unlinked parent cannot access arbitrary student's schedule."""
    headers = {"Authorization": f"Bearer {auth_tokens['parent_unlinked']}"}
    res = client.get("/api/schedule/student/child_demo_aarav", headers=headers)
    assert res.status_code == 403, f"Expected 403, got {res.status_code}: {res.text}"


# ─── 2. Route Collision Fix Verification (/progress/today) ─────────────────

def test_progress_today_route_no_longer_shadowed(client, auth_tokens):
    """
    Verify /progress/today is handled by get_today_tasks, NOT get_schedule_progress
    with schedule_id="today".
    """
    headers = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    # Pass a nonexistent schedule_id query parameter
    res = client.get("/api/schedule/progress/today?schedule_id=sched_nonexistent_test", headers=headers)
    # get_today_tasks looks up sched_nonexistent_test and raises 404 "Schedule not found: sched_nonexistent_test"
    assert res.status_code == 404
    error_msg = res.text
    assert "sched_nonexistent_test" in error_msg
    assert "Schedule not found: today" not in error_msg


# ─── 3. Schedule Generation Validation Tests ──────────────────────────────

def test_schedule_generation_study_hours_validation(client, auth_tokens):
    """daily_study_hours must be between 2 and 8."""
    headers = {"Authorization": f"Bearer {auth_tokens['parent_linked']}"}
    future_date = (datetime.now(timezone.utc) + timedelta(days=60)).strftime("%Y-%m-%d")

    # Too low (< 2)
    res_low = client.post(
        "/api/schedule/generate",
        json={
            "student_id": "child_demo_aarav",
            "daily_study_hours": 1.0,
            "target_exam_date": future_date,
        },
        headers=headers,
    )
    assert res_low.status_code == 422, f"Expected 422 for study hours < 2, got {res_low.status_code}"

    # Too high (> 8)
    res_high = client.post(
        "/api/schedule/generate",
        json={
            "student_id": "child_demo_aarav",
            "daily_study_hours": 12.0,
            "target_exam_date": future_date,
        },
        headers=headers,
    )
    assert res_high.status_code == 422, f"Expected 422 for study hours > 8, got {res_high.status_code}"


def test_schedule_generation_past_exam_date_validation(client, auth_tokens):
    """target_exam_date must be in the future."""
    headers = {"Authorization": f"Bearer {auth_tokens['parent_linked']}"}
    past_date = (datetime.now(timezone.utc) - timedelta(days=10)).strftime("%Y-%m-%d")

    res = client.post(
        "/api/schedule/generate",
        json={
            "student_id": "child_demo_aarav",
            "daily_study_hours": 4.0,
            "target_exam_date": past_date,
        },
        headers=headers,
    )
    assert res.status_code == 422, f"Expected 422 for past exam date, got {res.status_code}"


# ─── 4. Progress Tracker Data-Model Robustness Tests ───────────────────────

def test_progress_tracker_topic_sorting_and_parsing():
    """
    Test ProgressTracker get_incomplete_topics handles topic dicts with string
    priorities without unary minus TypeError.
    """
    db = get_firestore_client()
    tracker = ProgressTracker()

    future_1 = (datetime.now(timezone.utc) + timedelta(days=1)).strftime("%Y-%m-%d")
    future_2 = (datetime.now(timezone.utc) + timedelta(days=2)).strftime("%Y-%m-%d")

    schedule_data = {
        "schedule_id": "sched_unit_test_001",
        "student_id": "child_demo_aarav",
        "analytics_id": "rep_test_phase11",
        "exam_type": "JEE_MAIN",
        "status": "active",
        "start_date": future_1,
        "exam_date": (datetime.now(timezone.utc) + timedelta(days=60)).strftime("%Y-%m-%d"),
        "daily_study_hours": 4.0,
        "completion_percentage": 0.0,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "total_days": 2,
        "days": [
            {
                "day_number": 1,
                "schedule_date": future_1,
                "day_type": "revision",
                "completed": False,
                "total_hours": 4.0,
                "completion_percentage": 0.0,
                "topics": [
                    {
                        "topic": "Rotational Motion",
                        "subject": "Physics",
                        "priority": "critical",
                        "difficulty": "hard",
                        "estimated_hours": 2.5,
                        "subtopics": ["Moment of Inertia"],
                    },
                    {
                        "topic": "Thermodynamics",
                        "subject": "Physics",
                        "priority": "low",
                        "difficulty": "easy",
                        "estimated_hours": 1.5,
                        "subtopics": ["First Law"],
                    },
                ],
            },
            {
                "day_number": 2,
                "schedule_date": future_2,
                "day_type": "practice",
                "completed": False,
                "total_hours": 2.0,
                "completion_percentage": 0.0,
                "topics": [
                    {
                        "topic": "Chemical Bonding",
                        "subject": "Chemistry",
                        "priority": "high",
                        "difficulty": "medium",
                        "estimated_hours": 2.0,
                        "subtopics": ["Hybridization"],
                    }
                ],
            },
        ],
    }

    db.collection("schedules").document("sched_unit_test_001").set(schedule_data)

    incomplete = tracker.get_incomplete_topics("sched_unit_test_001")
    assert len(incomplete) == 3
    # Check that sorting placed 'critical' first, then 'high', then 'low'
    assert incomplete[0]["topic"] == "Rotational Motion"
    assert incomplete[0]["priority"] == "critical"
    assert incomplete[1]["topic"] == "Chemical Bonding"
    assert incomplete[1]["priority"] == "high"
    assert incomplete[2]["topic"] == "Thermodynamics"
    assert incomplete[2]["priority"] == "low"


def test_progress_tracker_today_tasks_robustness():
    """
    Test ProgressTracker get_today_tasks resolves topics with plain strings or enums cleanly.
    """
    db = get_firestore_client()
    tracker = ProgressTracker()
    today_str = datetime.now(timezone.utc).strftime("%Y-%m-%d")

    schedule_data = {
        "schedule_id": "sched_unit_test_today",
        "student_id": "child_demo_aarav",
        "analytics_id": "rep_test_phase11",
        "exam_type": "JEE_MAIN",
        "status": "active",
        "start_date": today_str,
        "exam_date": (datetime.now(timezone.utc) + timedelta(days=60)).strftime("%Y-%m-%d"),
        "daily_study_hours": 2.0,
        "completion_percentage": 0.0,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "total_days": 1,
        "days": [
            {
                "day_number": 1,
                "schedule_date": today_str,
                "day_type": "revision",
                "completed": False,
                "total_hours": 2.0,
                "completion_percentage": 0.0,
                "topics": [
                    {
                        "topic": "Matrices & Determinants",
                        "subject": "Mathematics",
                        "priority": "high",
                        "difficulty": "medium",
                        "estimated_hours": 2.0,
                        "subtopics": ["Cramer's Rule"],
                        "resources": ["NCERT Chapter 4"],
                    }
                ],
                "daily_goal": "Master determinants and inverses",
                "milestone": "Solve 15 JEE Main PYQs",
            }
        ],
    }

    db.collection("schedules").document("sched_unit_test_today").set(schedule_data)

    tasks = tracker.get_today_tasks("sched_unit_test_today")
    assert len(tasks) == 1
    task = tasks[0]
    assert task["topic"] == "Matrices & Determinants"
    assert task["subject"] == "Mathematics"
    assert task["priority"] == "high"
    assert task["difficulty"] == "medium"
    assert task["estimated_hours"] == 2.0


# ─── 5. Schedule Context Builder String Topic Robustness ───────────────────

def test_schedule_context_builder_string_topics():
    """
    format_topic_list should safely format weak_topics whether elements are dicts
    or plain strings without AttributeError: 'str' object has no attribute 'get'.
    """
    mixed_topics = [
        "Thermodynamics",
        {"topic": "Optics", "subject": "Physics", "priority": "high"},
        {"name": "Equilibrium", "subject": "Chemistry"},
    ]
    formatted = format_topic_list(mixed_topics)
    assert "Thermodynamics" in formatted
    assert "Optics" in formatted
    assert "Equilibrium" in formatted


# ─── 6. Backend Collection Fallback Checks ─────────────────────────────────

def test_schedule_service_collection_fallbacks():
    """
    Verify ScheduleService queries analytics_reports and children collections properly.
    """
    db = get_firestore_client()

    # Seed test student in 'children' collection
    db.collection("children").document("child_test_phase11").set({
        "child_id": "child_test_phase11",
        "name": "Test Child Phase 11",
        "grade": "12",
        "target_exam": "JEE Main",
    })

    # Seed test analytics in 'analytics_reports' collection
    db.collection("analytics_reports").document("rep_test_phase11").set({
        "analytics_id": "rep_test_phase11",
        "student_id": "child_test_phase11",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "overview": {
            "overall_score": 78,
            "overall_accuracy": 72.5,
        },
        "weak_topics": [
            {"topic": "Calculus", "subject": "Mathematics", "accuracy": 35.0}
        ],
    })

    profile = fetch_student_profile_from_firestore("child_test_phase11")
    assert profile is not None
    assert profile["name"] == "Test Child Phase 11"

    analytics = fetch_analytics_from_firestore("rep_test_phase11")
    assert analytics is not None
    assert analytics["overview"]["overall_score"] == 78
    assert len(analytics["weak_topics"]) == 1


# ─── 7. History and Null-State Integrity ───────────────────────────────────

def test_schedule_history_empty_state(client, auth_tokens):
    """
    GET /api/schedule/student/{student_id}/history returns a list for a student
    without schedules, without fabricating fake entries.
    """
    headers = {"Authorization": f"Bearer {auth_tokens['student_a']}"}
    res = client.get("/api/schedule/student/child_demo_aarav/history", headers=headers)
    assert res.status_code == 200
    body = res.json()
    assert isinstance(body, list)
