"""
AI Features Router

This module defines FastAPI endpoints for AI-powered features including
AI tutor chat, smart recommendations, exam readiness, and mistake analysis.

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
from typing import List

from fastapi import APIRouter, HTTPException, Depends, Query, status

from models.ai_models import (
    AITutorRequest,
    AITutorResponse,
    ChatHistory,
    TopicRecommendation,
    ResourceRecommendation,
    ExamReadiness,
    MistakeAnalysis
)
from middleware.testing_auth import (
    authorize_student_target,
    get_current_user_testing as get_current_user,
)

logger = logging.getLogger(__name__)


def _authorized_student_id(current_user, student_id: str) -> str:
    return authorize_student_target(current_user, student_id)


# ─── Real-data aggregation for recommendations/readiness/mistakes (GAP-021) ──

def _error_notebook(student_id: str) -> List[dict]:
    from services.rfc_notebook_assignment_service import _ECOSYSTEM_STATE

    bucket = _ECOSYSTEM_STATE.get("error_notebook", {}).get(student_id, {})
    return list(bucket.values()) if isinstance(bucket, dict) else []


def _custom_attempts(student_id: str) -> List[dict]:
    from services.cpyqb_ctg_service import _STATE

    out = []
    for key, att in (_STATE.get("custom_attempts") or {}).items():
        if str(key).startswith("by_test_"):
            continue
        if isinstance(att, dict) and att.get("studentId") == student_id:
            out.append(att)
    return out


def _weak_chapters(student_id: str) -> List[dict]:
    """Chapters ranked by observed errors, weakest first."""
    counts: dict = {}
    for err in _error_notebook(student_id):
        ch = err.get("chapter") or err.get("topic") or "General"
        subj = err.get("subject") or "General"
        key = (subj, ch)
        counts[key] = counts.get(key, 0) + 1
    ranked = sorted(counts.items(), key=lambda kv: -kv[1])
    return [
        {"subject": k[0], "chapter": k[1], "errors": v}
        for k, v in ranked
    ]


router = APIRouter(
    prefix="/api/ai",
    tags=["AI Features"]
)


@router.post(
    "/tutor/ask",
    response_model=AITutorResponse,
    deprecated=True,
    summary="Ask AI tutor (DEPRECATED — use Hermes /api/hermes/chat)",
    description="""
    **Deprecated (GAP-020).** This duplicate tutor surface returned fixed,
    hardcoded content and is superseded by the Hermes mentor
    (`POST /api/hermes/chat`), which provides real model responses, verified
    student context, and durable session history. The endpoint remains
    registered for compatibility and will be removed in a later release.
    """,
)
async def ask_ai_tutor(
    request: AITutorRequest,
    current_user: str = Depends(get_current_user)
):
    """Ask a question to the AI tutor."""
    if current_user.get("role") != "student":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only the student account can use the AI tutor.")
    request.student_id = _authorized_student_id(current_user, request.student_id)
    # This would use Gemini to generate response
    response = AITutorResponse(
        message_id=f"msg_{int(__import__('time').time())}",
        answer="The second law of thermodynamics states that the total entropy of an isolated system can never decrease over time. In simple terms, heat naturally flows from hot to cold, and processes tend to move towards disorder.",
        key_points=[
            "Entropy always increases in isolated systems",
            "Heat flows from hot to cold spontaneously",
            "Impossible to convert all heat to work (100% efficiency)"
        ],
        examples=[
            "Ice melting in warm water - heat flows from water to ice",
            "Gas expanding into vacuum - molecules spread out (increase disorder)",
            "Coffee cooling down - heat dissipates to surroundings"
        ],
        related_topics=["Entropy", "Heat Engines", "Carnot Cycle", "Reversible Processes"],
        practice_questions=[],
        resources=[
            {
                "title": "Thermodynamics Video Lecture",
                "url": "https://youtube.com/watch?v=example"
            }
        ]
    )
    return response


@router.get(
    "/tutor/history/{student_id}",
    response_model=ChatHistory,
    deprecated=True,
    summary="Get chat history (DEPRECATED — use /api/hermes sessions)",
    description="Deprecated (GAP-020): Hermes session history lives in /api/hermes/sessions and /api/hermes/sessions/{id}/messages.",
)
async def get_chat_history(
    student_id: str,
    limit: int = Query(50, ge=1, le=100, description="Maximum messages to return"),
    current_user: str = Depends(get_current_user)
):
    """Get chat history with AI tutor."""
    student_id = _authorized_student_id(current_user, student_id)
    history = ChatHistory(
        student_id=student_id,
        messages=[],
        total_messages=0
    )
    return history


@router.get(
    "/recommend/topics/{student_id}",
    response_model=List[TopicRecommendation],
    summary="Get topic recommendations",
    description="Get AI-recommended topics to study based on performance"
)
async def get_topic_recommendations(
    student_id: str,
    limit: int = Query(5, ge=1, le=20, description="Number of recommendations"),
    current_user: str = Depends(get_current_user)
) -> List[TopicRecommendation]:
    """Recommend topics from the student's own error notebook (GAP-021).

    Returns an empty list when there is not enough real activity — no
    fabricated thermodynamics fixtures.
    """
    student_id = _authorized_student_id(current_user, student_id)
    out = []
    for rank, weak in enumerate(_weak_chapters(student_id)[:limit]):
        out.append(
            TopicRecommendation(
                topic_id=f"weak_{weak['chapter'].lower().replace(' ', '_')}",
                topic_name=weak["chapter"],
                subject=weak["subject"],
                priority="high" if rank == 0 else "medium",
                reason=f"{weak['errors']} recorded mistake(s) in your Error Notebook",
                estimated_hours=float(2 * weak["errors"]),
                current_accuracy=None,
                target_accuracy=75.0,
                weightage=None,
            )
        )
    return out


@router.get(
    "/recommend/resources/{topic_id}",
    response_model=List[ResourceRecommendation],
    summary="Get resource recommendations",
    description="Get AI-recommended resources for a topic"
)
async def get_resource_recommendations(
    topic_id: str,
    limit: int = Query(5, ge=1, le=20, description="Number of recommendations"),
    current_user: str = Depends(get_current_user)
):
    """Get AI-recommended resources for a topic."""
    recommendations = [
        ResourceRecommendation(
            resource_id="res_123",
            title="Thermodynamics Explained",
            type="video",
            url="https://youtube.com/watch?v=example",
            description="Comprehensive explanation of thermodynamics laws",
            difficulty="intermediate",
            duration="25:30",
            rating=4.5,
            relevance_score=0.92
        ),
        ResourceRecommendation(
            resource_id="res_124",
            title="Thermodynamics Practice Problems",
            type="practice",
            url="https://example.com/practice",
            description="50 practice problems with solutions",
            difficulty="intermediate",
            duration="2 hours",
            rating=4.7,
            relevance_score=0.88
        )
    ]
    return recommendations[:limit]


@router.get(
    "/readiness/{student_id}",
    response_model=ExamReadiness,
    summary="Get exam readiness",
    description="Get comprehensive exam readiness assessment with predictions"
)
async def get_exam_readiness(
    student_id: str,
    current_user: str = Depends(get_current_user)
) -> ExamReadiness:
    """Exam readiness derived from real activity (GAP-021).

    Insufficient data produces an honest zeroed assessment (not_ready), never
    fabricated scores or rank ranges.
    """
    student_id = _authorized_student_id(current_user, student_id)
    attempts = _custom_attempts(student_id)
    errors = _error_notebook(student_id)
    total_answered = sum(int(a.get("attempted") or 0) for a in attempts)
    total_correct = sum(int(a.get("correct") or 0) for a in attempts)
    if not attempts and not errors:
        return ExamReadiness(
            student_id=student_id,
            overall_readiness=0.0,
            readiness_level="not_ready",
            subject_readiness={},
            topic_coverage=0.0,
            practice_score=0.0,
            consistency_score=0.0,
            predicted_rank_range="insufficient data",
            confidence=0.0,
            gaps=[],
            recommendations=[
                "Attempt a diagnostic or custom test to generate real readiness data."
            ],
            days_to_exam=0,
        )

    practice_score = round(100.0 * total_correct / max(1, total_answered), 1)
    subject_accuracy: dict = {}
    for att in attempts:
        breakdown = att.get("subjectBreakdown") or {}
        for subj, stats in breakdown.items():
            if isinstance(stats, dict):
                attempted = stats.get("attempted") or stats.get("correct") or 0
                correct = stats.get("correct") or 0
                if attempted:
                    subject_accuracy.setdefault(subj, []).append(100.0 * correct / attempted)

    weak = _weak_chapters(student_id)
    gaps = [
        {"subject": w["subject"], "topic": w["chapter"], "severity": "high" if i == 0 else "medium", "hours_needed": float(2 * w["errors"])}
        for i, w in enumerate(weak[:3])
    ]
    overall = round(0.6 * practice_score + 0.4 * max(0.0, 100.0 - 4.0 * sum(w["errors"] for w in weak)), 1)
    level = "excellent" if overall >= 85 else "good" if overall >= 70 else "needs_work" if overall >= 40 else "not_ready"
    return ExamReadiness(
        student_id=student_id,
        overall_readiness=min(100.0, overall),
        readiness_level=level,
        subject_readiness={k: round(sum(v) / len(v), 1) for k, v in subject_accuracy.items()},
        topic_coverage=0.0,
        practice_score=practice_score,
        consistency_score=0.0,
        predicted_rank_range="insufficient data",
        confidence=0.0,
        gaps=gaps,
        recommendations=[
            f"Revise {w['chapter']} ({w['subject']}) — {w['errors']} recorded mistake(s)."
            for w in weak[:3]
        ] or ["Keep practicing — no weak chapters recorded yet."],
        days_to_exam=0,
    )


@router.get(
    "/analysis/mistakes/{student_id}",
    response_model=MistakeAnalysis,
    summary="Get mistake analysis",
    description="Get AI-powered analysis of mistake patterns"
)
async def get_mistake_analysis(
    student_id: str,
    current_user: str = Depends(get_current_user)
) -> MistakeAnalysis:
    """Mistake patterns from the student's real Error Notebook (GAP-021)."""
    from models.ai_models import MistakePattern

    student_id = _authorized_student_id(current_user, student_id)
    errors = _error_notebook(student_id)
    by_type: dict = {}
    for err in errors:
        t = err.get("mistake_type") or "conceptual"
        by_type.setdefault(t, []).append(err)

    patterns = []
    for t, items in sorted(by_type.items(), key=lambda kv: -len(kv[1]))[:4]:
        subjects = sorted({(e.get("subject") or "General") for e in items})
        topics = sorted({(e.get("chapter") or e.get("topic") or "General") for e in items})[:4]
        patterns.append(
            MistakePattern(
                pattern_type=t,
                frequency=len(items),
                percentage=round(100.0 * len(items) / max(1, len(errors)), 1),
                subjects_affected=subjects,
                topics_affected=topics,
                examples=[
                    {"question": e.get("question_id") or e.get("errorId") or "q", "mistake": e.get("student_selected") or ""}
                    for e in items[:3]
                ],
                impact="high" if len(items) >= 3 else "medium",
                recommendation=f"Review the {t} errors listed in your Error Notebook.",
            )
        )

    most_common = max(by_type, key=lambda k: len(by_type[k])) if by_type else "none"
    subject_wise: dict = {}
    for err in errors:
        subject_wise[err.get("subject") or "General"] = subject_wise.get(err.get("subject") or "General", 0) + 1
    return MistakeAnalysis(
        student_id=student_id,
        total_mistakes=len(errors),
        analysis_period="All recorded activity",
        patterns=patterns,
        most_common_pattern=most_common,
        improvement_potential=min(100.0, 2.0 * len(errors)),
        priority_actions=[
            f"Target your '{t}' errors — {len(items)} recorded."
            for t, items in sorted(by_type.items(), key=lambda kv: -len(kv[1]))[:3]
        ] or ["Attempt practice questions to build a mistake history."],
        subject_wise_mistakes=subject_wise,
    )
