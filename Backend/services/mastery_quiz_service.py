"""
Server-graded mastery quiz contract (GAP-016).

Mastery state may only change through attempts whose answers are graded by
the server. Clients never submit a self-reported score:

1. ``issue_quiz`` samples published questions for the micro-topic, stores an
   attempt ledger (Firestore `mastery_quiz_attempts`) WITHOUT answers, and
   returns the questions to attempt.
2. ``submit_quiz`` grades the answers against the stored question set,
   derives ``score_pct`` server-side, applies the (idempotent) state
   transition, and persists the result.
"""

import logging
import random
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from fastapi import HTTPException, status

logger = logging.getLogger(__name__)

QUIZ_TTL_MINUTES = 30
DEFAULT_QUIZ_COUNT = 5
MAX_QUIZ_COUNT = 10


def _db():
    from utils.firebase_config import get_firestore_client

    return get_firestore_client()


def _published_questions() -> List[Dict[str, Any]]:
    from services.cpyqb_ctg_service import load_pyq_dataset

    data = load_pyq_dataset()
    return [q for q in data.get("pyq_questions", []) if q.get("published") is not False]


def _sample_questions(micro_topic_id: str, count: int) -> List[Dict[str, Any]]:
    pool = _published_questions()
    topic_key = (micro_topic_id or "").lower()

    def matches(q: Dict[str, Any]) -> bool:
        haystack = " ".join(
            str(q.get(k) or "") for k in ("topic", "chapter", "subject", "id")
        ).lower()
        return topic_key and topic_key in haystack

    selected = [q for q in pool if matches(q)]
    if len(selected) < count:
        # Fall back to the subject pool when the topic match is thin.
        subject_hint = (topic_key.split("_")[0] if topic_key else "")
        selected = [q for q in pool if subject_hint and subject_hint in str(q.get("subject", "")).lower()]
    if len(selected) < count:
        selected = pool
    rng = random.Random(f"{micro_topic_id}|{uuid.uuid4().hex[:8]}")
    rng.shuffle(selected)
    return selected[:count]


def _public_question(q: Dict[str, Any]) -> Dict[str, Any]:
    return {
        "questionId": q["id"],
        "statementHtml": q.get("statementHtml", ""),
        "subject": q.get("subject", ""),
        "chapter": q.get("chapter", ""),
        "topic": q.get("topic", ""),
        "type": q.get("type", "MCQ"),
        "options": q.get("options", []),
        "marks": q.get("correctMarks", 4),
    }


def issue_quiz(child_id: str, micro_topic_id: str, count: int = DEFAULT_QUIZ_COUNT) -> Dict[str, Any]:
    if not micro_topic_id:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="micro_topic_id is required.")
    count = max(3, min(MAX_QUIZ_COUNT, int(count or DEFAULT_QUIZ_COUNT)))
    questions = _sample_questions(micro_topic_id, count)
    if not questions:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="No published questions are available for this topic yet.",
        )
    attempt_id = f"mq_{uuid.uuid4().hex[:12]}"
    now = datetime.now(timezone.utc)
    _db().collection("mastery_quiz_attempts").document(attempt_id).set({
        "attempt_id": attempt_id,
        "child_id": child_id,
        "micro_topic_id": micro_topic_id,
        "question_ids": [q["id"] for q in questions],
        "total_questions": len(questions),
        "created_at": now.isoformat(),
        "expires_at": (now + timedelta(minutes=QUIZ_TTL_MINUTES)).isoformat(),
        "graded": False,
    })
    return {
        "attempt_id": attempt_id,
        "micro_topic_id": micro_topic_id,
        "expires_in_minutes": QUIZ_TTL_MINUTES,
        "questions": [_public_question(q) for q in questions],
    }


def submit_quiz(child_id: str, attempt_id: str, answers: List[Dict[str, Any]]) -> Dict[str, Any]:
    from services.cpyqb_ctg_service import load_pyq_dataset, evaluate_question_attempt

    doc = _db().collection("mastery_quiz_attempts").document(attempt_id).get()
    if not doc.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Quiz attempt not found.")
    attempt = doc.to_dict() or {}
    if attempt.get("child_id") != child_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="This attempt belongs to another student.")

    # Idempotency: a graded attempt returns its stored result.
    if attempt.get("graded") and attempt.get("result"):
        return attempt["result"]

    expires_raw = attempt.get("expires_at")
    try:
        expires = datetime.fromisoformat(str(expires_raw).replace("Z", "+00:00"))
    except Exception:
        expires = None
    if expires and datetime.now(timezone.utc) > expires:
        raise HTTPException(status_code=status.HTTP_410_GONE, detail="Quiz attempt expired. Issue a new one.")

    questions_by_id = {q["id"]: q for q in load_pyq_dataset().get("pyq_questions", [])}
    answers_by_qid = {a.get("questionId"): a for a in answers if isinstance(a, dict)}

    correct = 0
    graded_details = []
    for qid in attempt.get("question_ids", []):
        q = questions_by_id.get(qid)
        ans = answers_by_qid.get(qid) or {}
        if not q:
            graded_details.append({"questionId": qid, "isCorrect": False})
            continue
        is_correct, _ = evaluate_question_attempt(
            q,
            ans.get("selectedOption"),
            ans.get("numericalValue"),
        )
        if is_correct:
            correct += 1
        graded_details.append({"questionId": qid, "isCorrect": bool(is_correct)})

    total = max(1, int(attempt.get("total_questions") or 1))
    score_pct = round(100.0 * correct / total, 1)

    from services.micro_topic_service import MicroTopicService

    transition = MicroTopicService().record_quiz_attempt(
        child_id=child_id,
        micro_topic_id=attempt["micro_topic_id"],
        score_pct=score_pct,
        total_questions=total,
    )

    result = {
        "attempt_id": attempt_id,
        "micro_topic_id": attempt["micro_topic_id"],
        "score_pct": score_pct,
        "correct": correct,
        "total_questions": total,
        "details": graded_details,
        "passed": bool(getattr(transition, "passed", False)),
        "state": getattr(transition, "state", None),
        "graded_at": datetime.now(timezone.utc).isoformat(),
    }
    doc.reference.update({"graded": True, "result": result, "graded_at": result["graded_at"]})
    return result
