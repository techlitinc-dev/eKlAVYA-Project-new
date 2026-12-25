"""SuperAdmin Read-Only Monitoring & Assessment Data-Source Delegator.

Phase 07 (Task 7.1):
- Formally enumerates the five underlying assessment & monitoring stores,
  their reader functions, durability classes, and PII-minimized display fields.
- Guarantees strictly read-only, side-effect-free access (GAP-054 / H-6):
  monitoring GET handlers NEVER trigger demo seeding or write documents when
  stores are empty (`empty -> {"items": [], "total": 0}`).
- Applies explicit field allow-lists plus recursive contact/secret scrubbing so
  display names are preserved while email addresses, phone numbers, credentials,
  and raw exam answer sheets are excluded from admin monitoring feeds.
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, Iterable, List, Optional, Tuple, TypedDict

from utils.date_utils import parse_datetime_flexible

logger = logging.getLogger(__name__)

# Contact details, credentials, and raw submission sheets excluded from admin monitoring output.
# Display names (`name`, `student_name`, `studentName`, `creatorName`, `parent_name`) remain allowed.
_PII_DENYLIST_KEYS = frozenset(
    {
        "email",
        "parent_email",
        "student_email",
        "user_email",
        "phone",
        "phone_number",
        "mobile",
        "mobile_number",
        "whatsapp",
        "parent_phone",
        "student_phone",
        "address",
        "street",
        "password",
        "password_hash",
        "pin",
        "pin_hash",
        "token",
        "token_hash",
        "access_token",
        "refresh_token",
        "secret",
        "api_key",
        "otp",
        "otp_code",
        "answers",
        "submitted_answers",
        "perQuestionCorrect",
    }
)


class StoreContractEntry(TypedDict):
    store_key: str
    source_module: str
    collections: Tuple[str, ...]
    reader_function: str
    durability_class: str
    safe_admin_fields: Tuple[str, ...]
    notes: str


SAFE_CUSTOM_TEST_FIELDS: Tuple[str, ...] = (
    "testId",
    "test_id",
    "studentId",
    "student_id",
    "studentName",
    "student_name",
    "title",
    "examId",
    "exam_id",
    "exam",
    "subjects",
    "subjectIds",
    "durationMinutes",
    "totalQuestions",
    "question_count",
    "totalMarks",
    "questionIds",
    "status",
    "score",
    "accuracy",
    "submittedAt",
    "submitted_at",
    "createdAt",
    "created_at",
)

SAFE_CUSTOM_ATTEMPT_FIELDS: Tuple[str, ...] = (
    "attemptId",
    "testId",
    "studentId",
    "studentName",
    "testTitle",
    "totalMarks",
    "score",
    "totalQuestions",
    "attempted",
    "correct",
    "incorrect",
    "unattempted",
    "accuracy",
    "percentile",
    "timeTakenSeconds",
    "subjectBreakdown",
    "weakTopics",
    "strongTopics",
    "createdAt",
)

SAFE_ASSIGNMENT_FIELDS: Tuple[str, ...] = (
    "assignmentId",
    "assignment_id",
    "creatorId",
    "creator_id",
    "creatorName",
    "creator_name",
    "creator",
    "creatorRole",
    "creator_role",
    "title",
    "subjectId",
    "subject_id",
    "subject",
    "questionIds",
    "question_count",
    "questionCount",
    "dueDate",
    "due_date",
    "timeLimitMinutes",
    "joinCode",
    "join_code",
    "shareUrl",
    "submissions",
    "submissions_count",
    "completed_count",
    "createdAt",
    "created_at",
)

SAFE_ASSIGNMENT_SUBMISSION_FIELDS: Tuple[str, ...] = (
    "submissionId",
    "studentId",
    "studentName",
    "score",
    "totalMarks",
    "correct",
    "incorrect",
    "timeTakenSeconds",
    "submittedAt",
)

SAFE_DIAGNOSTIC_TEST_FIELDS: Tuple[str, ...] = (
    "test_id",
    "student_id",
    "child_id",
    "student_name",
    "exam",
    "exam_type",
    "status",
    "scheduled_date",
    "duration_minutes",
    "total_questions",
    "total_marks",
    "student_count",
    "analytics_id",
    "created_at",
    "updated_at",
    "submission_time",
)

SAFE_TEST_SUBMISSION_FIELDS: Tuple[str, ...] = (
    "submission_id",
    "test_id",
    "student_id",
    "child_id",
    "student_name",
    "type",
    "exam_type",
    "score",
    "max_score",
    "total_marks",
    "percentage",
    "accuracy",
    "correct_count",
    "incorrect_count",
    "unattempted_count",
    "attempted_count",
    "time_taken",
    "submission_time",
    "submitted_at",
    "status",
)

SAFE_ANALYTICS_REPORT_FIELDS: Tuple[str, ...] = (
    "analytics_id",
    "report_id",
    "test_id",
    "student_id",
    "student_name",
    "exam_type",
    "percentage",
    "accuracy",
    "weak_topics",
    "weak_topics_count",
    "priority_topics_count",
    "summary_headline",
    "ai_provider_status",
    "provider_status",
    "overview",
    "generated_at",
    "created_at",
)

SAFE_SCHEDULE_FIELDS: Tuple[str, ...] = (
    "schedule_id",
    "student_id",
    "student_name",
    "exam",
    "exam_type",
    "status",
    "start_date",
    "end_date",
    "exam_date",
    "generated_date",
    "generated_at",
    "total_days",
    "days_count",
    "days_total",
    "days_completed",
    "daily_study_hours",
    "source",
)


MONITORING_DATA_SOURCE_CONTRACT: Dict[str, StoreContractEntry] = {
    "custom_tests_and_attempts": {
        "store_key": "custom_tests_and_attempts",
        "source_module": "services.cpyqb_ctg_service",
        "collections": ("custom_tests", "custom_attempts"),
        "reader_function": "read_custom_tests / read_custom_attempts",
        "durability_class": "firestore_write_through",
        "safe_admin_fields": SAFE_CUSTOM_TEST_FIELDS + SAFE_CUSTOM_ATTEMPT_FIELDS,
        "notes": (
            "Write-through Firestore mirror (`custom_tests`, `custom_attempts`). "
            "Process-global `_STATE` is volatile cache only and is never queried directly."
        ),
    },
    "homework_assignments": {
        "store_key": "homework_assignments",
        "source_module": "services.rfc_notebook_assignment_service",
        "collections": ("assignments",),
        "reader_function": "read_homework_assignments",
        "durability_class": "firestore_write_through",
        "safe_admin_fields": SAFE_ASSIGNMENT_FIELDS,
        "notes": (
            "Write-through Firestore collection `assignments`. Queries Firestore directly "
            "to avoid in-memory `_seed_defaults()` fixture (`as_demo_6x9a21`) pollution."
        ),
    },
    "diagnostic_tests_and_submissions": {
        "store_key": "diagnostic_tests_and_submissions",
        "source_module": "routers.diagnostic_test_router (diagnostic_test_factory / repositories)",
        "collections": ("diagnostic_tests", "test_submissions"),
        "reader_function": "read_diagnostic_tests / read_test_submissions",
        "durability_class": "firestore_durable",
        "safe_admin_fields": SAFE_DIAGNOSTIC_TEST_FIELDS + SAFE_TEST_SUBMISSION_FIELDS,
        "notes": (
            "Firestore collections `diagnostic_tests` and `test_submissions`; strips "
            "raw question payloads, answer sheets, and contact PII."
        ),
    },
    "ai_analytics_reports": {
        "store_key": "ai_analytics_reports",
        "source_module": "services.analytics_service / services.analytics_report_builder",
        "collections": ("analytics_reports",),
        "reader_function": "read_analytics_reports",
        "durability_class": "firestore_durable",
        "safe_admin_fields": SAFE_ANALYTICS_REPORT_FIELDS,
        "notes": "Persisted AI analytics reports in Firestore `analytics_reports`.",
    },
    "schedules": {
        "store_key": "schedules",
        "source_module": "services.schedule_service",
        "collections": ("schedules",),
        "reader_function": "read_schedules",
        "durability_class": "firestore_durable",
        "safe_admin_fields": SAFE_SCHEDULE_FIELDS,
        "notes": "Persisted study schedules in Firestore `schedules`.",
    },
}


def _strip_pii_recursive(value: Any) -> Any:
    """Recursively remove contact/credential/answer keys from nested structures."""
    if isinstance(value, dict):
        return {
            k: _strip_pii_recursive(v)
            for k, v in value.items()
            if k not in _PII_DENYLIST_KEYS
        }
    if isinstance(value, list):
        return [_strip_pii_recursive(item) for item in value]
    return value


def sanitize_admin_record(
    raw: Dict[str, Any],
    allowed_fields: Iterable[str],
) -> Dict[str, Any]:
    """Project `raw` onto `allowed_fields` and strip nested contact/secret keys."""
    allowed = set(allowed_fields)
    projected = {
        k: _strip_pii_recursive(v)
        for k, v in raw.items()
        if k in allowed and k not in _PII_DENYLIST_KEYS
    }
    return projected


def _utc_iso_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _resolve_store_durability(store_key: Optional[str] = None) -> str:
    """Report honest durability (`volatile` vs `durable`) for the backing store."""
    try:
        from utils.firebase_config import is_firebase_initialized, is_using_real_firestore

        if not is_using_real_firestore():
            return "volatile"
        if store_key in ("custom_tests_and_attempts", "homework_assignments") and not is_firebase_initialized():
            return "volatile"
        return "durable"
    except Exception:
        return "volatile"


def _paginate(
    items: List[Dict[str, Any]],
    limit: int,
    offset: int,
    *,
    durability: Optional[str] = None,
) -> Dict[str, Any]:
    out: Dict[str, Any] = {
        "items": items[offset : offset + limit],
        "total": len(items),
        "limit": limit,
        "offset": offset,
    }
    if durability is not None:
        out["durability"] = durability
    return out


def _doc_dict(doc: Any, id_field: str) -> Dict[str, Any]:
    data = dict(doc.to_dict() or {})
    data.setdefault(id_field, doc.id)
    return data


def read_custom_tests(db: Any) -> List[Dict[str, Any]]:
    """Read custom tests from Firestore `custom_tests` without writes."""
    rows: List[Dict[str, Any]] = []
    for doc in db.collection("custom_tests").stream():
        data = _doc_dict(doc, "testId")
        rows.append(sanitize_admin_record(data, SAFE_CUSTOM_TEST_FIELDS))
    return rows


def read_custom_attempts(db: Any) -> List[Dict[str, Any]]:
    """Read custom test attempts from Firestore `custom_attempts` without writes."""
    rows: List[Dict[str, Any]] = []
    for doc in db.collection("custom_attempts").stream():
        if str(doc.id).startswith("by_test_"):
            continue
        data = _doc_dict(doc, "attemptId")
        rows.append(sanitize_admin_record(data, SAFE_CUSTOM_ATTEMPT_FIELDS))
    return rows


def read_homework_assignments(db: Any) -> List[Dict[str, Any]]:
    """Read homework assignments from Firestore `assignments` without seeding."""
    rows: List[Dict[str, Any]] = []
    for doc in db.collection("assignments").stream():
        data = _doc_dict(doc, "assignmentId")
        clean = sanitize_admin_record(data, SAFE_ASSIGNMENT_FIELDS)
        raw_subs = clean.get("submissions")
        if isinstance(raw_subs, list):
            clean["submissions"] = [
                sanitize_admin_record(s, SAFE_ASSIGNMENT_SUBMISSION_FIELDS)
                for s in raw_subs
                if isinstance(s, dict)
            ]
        rows.append(clean)
    return rows


def read_assessments_snapshot(db: Any) -> Dict[str, Any]:
    """Read-only snapshot of custom tests, custom attempts, and homework assignments."""
    return {
        "custom_tests": read_custom_tests(db),
        "custom_attempts": read_custom_attempts(db),
        "assignments": read_homework_assignments(db),
    }


def _question_subject_map() -> Dict[str, str]:
    """Return read-only {question_id: subject} lookup from the PYQ dataset."""
    try:
        from services.cpyqb_ctg_service import load_pyq_dataset

        dataset = load_pyq_dataset()
        out: Dict[str, str] = {}
        for q in dataset.get("pyq_questions", []):
            qid = q.get("id")
            subj = q.get("subject") or q.get("subjectId")
            if qid and subj:
                out[str(qid)] = str(subj)
        return out
    except Exception:
        return {}


def _sort_timestamp_key(raw_ts: Any) -> Tuple[int, float, str]:
    """Sort key placing valid datetimes newest-first and empty strings last."""
    if not raw_ts:
        return (0, 0.0, "")
    try:
        dt = parse_datetime_flexible(raw_ts)
        if dt is not None:
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
            return (1, dt.timestamp(), str(raw_ts))
    except Exception:
        pass
    return (1, 0.0, str(raw_ts))


def _latest_attempts_by_test(attempts: List[Dict[str, Any]]) -> Dict[str, Dict[str, Any]]:
    by_test: Dict[str, Dict[str, Any]] = {}
    for att in attempts:
        tid = str(att.get("testId") or att.get("test_id") or "")
        if not tid:
            continue
        ts = att.get("submittedAt") or att.get("submitted_at") or att.get("createdAt") or att.get("created_at")
        prev = by_test.get(tid)
        if prev is None:
            by_test[tid] = att
            continue
        prev_ts = prev.get("submittedAt") or prev.get("submitted_at") or prev.get("createdAt") or prev.get("created_at")
        if _sort_timestamp_key(ts) > _sort_timestamp_key(prev_ts):
            by_test[tid] = att
    return by_test


def _extract_custom_test_subjects(
    raw: Dict[str, Any],
    attempt: Optional[Dict[str, Any]],
    question_subjects: Dict[str, str],
) -> List[str]:
    explicit = raw.get("subjects") or raw.get("subjectIds")
    if isinstance(explicit, list) and explicit:
        return [str(s) for s in explicit if s]
    if attempt:
        breakdown = attempt.get("subjectBreakdown")
        if isinstance(breakdown, dict) and breakdown:
            return [str(k) for k in breakdown.keys()]
        if isinstance(breakdown, list) and breakdown:
            found = [str(b.get("subject") or b.get("name")) for b in breakdown if isinstance(b, dict) and (b.get("subject") or b.get("name"))]
            if found:
                return found
    qids = raw.get("questionIds")
    if isinstance(qids, list) and qids:
        seen: List[str] = []
        for qid in qids:
            subj = question_subjects.get(str(qid))
            if subj and subj not in seen:
                seen.append(subj)
        if seen:
            return seen
    return []


def _format_custom_test_item(
    raw: Dict[str, Any],
    attempt: Optional[Dict[str, Any]],
    question_subjects: Dict[str, str],
) -> Dict[str, Any]:
    test_id = str(raw.get("test_id") or raw.get("testId") or "")
    student_id = str(raw.get("student_id") or raw.get("studentId") or "")
    exam = str(raw.get("exam") or raw.get("examId") or raw.get("exam_id") or "")
    qids = raw.get("questionIds") if isinstance(raw.get("questionIds"), list) else []
    question_count = int(
        raw.get("question_count")
        if raw.get("question_count") is not None
        else (raw.get("totalQuestions") if raw.get("totalQuestions") is not None else len(qids))
    )
    created_at = str(raw.get("created_at") or raw.get("createdAt") or "")
    submitted_at = (
        (attempt.get("submittedAt") or attempt.get("submitted_at") or attempt.get("createdAt") or attempt.get("created_at"))
        if attempt
        else (raw.get("submitted_at") or raw.get("submittedAt"))
    )
    status = "submitted" if attempt is not None else str(raw.get("status") or "generated")

    item: Dict[str, Any] = {
        "test_id": test_id,
        "student_id": student_id,
        "exam": exam,
        "subjects": _extract_custom_test_subjects(raw, attempt, question_subjects),
        "question_count": question_count,
        "status": status,
        "created_at": created_at,
    }
    student_name = raw.get("student_name") or raw.get("studentName") or (attempt or {}).get("studentName")
    if student_name:
        item["student_name"] = str(student_name)
    score = attempt.get("score") if attempt and attempt.get("score") is not None else raw.get("score")
    if score is not None:
        item["score"] = score
    accuracy = attempt.get("accuracy") if attempt and attempt.get("accuracy") is not None else raw.get("accuracy")
    if accuracy is not None:
        item["accuracy"] = accuracy
    if submitted_at:
        item["submitted_at"] = str(submitted_at)
    return _strip_pii_recursive(item)


def _infer_assignment_creator(raw: Dict[str, Any]) -> str:
    explicit = str(raw.get("creator") or raw.get("creatorRole") or raw.get("creator_role") or "").strip().lower()
    if explicit in {"parent", "teacher"}:
        return explicit
    creator_id = str(raw.get("creatorId") or raw.get("creator_id") or "").strip().lower()
    if creator_id.startswith(("parent", "par_")):
        return "parent"
    return "teacher"


def _format_assignment_item(raw: Dict[str, Any]) -> Dict[str, Any]:
    assignment_id = str(raw.get("assignment_id") or raw.get("assignmentId") or "")
    qids = raw.get("questionIds") if isinstance(raw.get("questionIds"), list) else []
    question_count = int(
        raw.get("question_count")
        if raw.get("question_count") is not None
        else (raw.get("questionCount") if raw.get("questionCount") is not None else len(qids))
    )
    subs = raw.get("submissions") if isinstance(raw.get("submissions"), list) else []
    submissions_count = (
        int(raw["submissions_count"])
        if raw.get("submissions_count") is not None
        else len(subs)
    )
    if raw.get("completed_count") is not None:
        completed_count = int(raw["completed_count"])
    else:
        completed_count = sum(
            1
            for s in subs
            if isinstance(s, dict)
            and (
                s.get("submittedAt")
                or s.get("submitted_at")
                or str(s.get("status") or "").lower() in {"completed", "submitted"}
                or s.get("score") is not None
            )
        )

    join_code = str(raw.get("joinCode") or raw.get("join_code") or "")
    item: Dict[str, Any] = {
        "assignment_id": assignment_id,
        "join_code": join_code,
        "joinCode": join_code,
        "title": str(raw.get("title") or ""),
        "creator": _infer_assignment_creator(raw),
        "subject": str(raw.get("subject") or raw.get("subjectId") or raw.get("subject_id") or ""),
        "question_count": question_count,
        "due_date": raw.get("due_date") or raw.get("dueDate"),
        "submissions_count": submissions_count,
        "completed_count": completed_count,
        "created_at": str(raw.get("created_at") or raw.get("createdAt") or ""),
    }
    creator_name = raw.get("creatorName") or raw.get("creator_name")
    if creator_name:
        item["creator_name"] = str(creator_name)
    return _strip_pii_recursive(item)


def read_assessments(
    db: Any,
    *,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Combined read-only paginated assessments view sorted `created_at desc`."""
    raw_tests = read_custom_tests(db)
    raw_attempts = read_custom_attempts(db)
    raw_assignments = read_homework_assignments(db)

    attempts_by_test = _latest_attempts_by_test(raw_attempts)
    question_subjects = _question_subject_map() if raw_tests else {}

    custom_items = [
        _format_custom_test_item(
            t,
            attempts_by_test.get(str(t.get("testId") or t.get("test_id") or "")),
            question_subjects,
        )
        for t in raw_tests
    ]
    custom_items.sort(key=lambda item: _sort_timestamp_key(item.get("created_at")), reverse=True)

    assignment_items = [_format_assignment_item(a) for a in raw_assignments]
    assignment_items.sort(key=lambda item: _sort_timestamp_key(item.get("created_at")), reverse=True)

    logger.info(
        "monitoring.read feed=assessments custom_tests=%d assignments=%d",
        len(custom_items),
        len(assignment_items),
    )
    custom_durability = _resolve_store_durability("custom_tests_and_attempts")
    assign_durability = _resolve_store_durability("homework_assignments")
    return {
        "status": True,
        "generated_at": _utc_iso_now(),
        "durability": "volatile" if "volatile" in (custom_durability, assign_durability) else "durable",
        "limit": limit,
        "offset": offset,
        "custom_tests": _paginate(custom_items, limit, offset, durability=custom_durability),
        "assignments": _paginate(assignment_items, limit, offset, durability=assign_durability),
    }


def _normalize_test_status(raw: Dict[str, Any]) -> str:
    raw_st = str(raw.get("status") or "").strip().lower()
    if raw_st == "analyzed" or (raw.get("analytics_id") and raw_st in ("completed", "submitted", "analyzed")):
        return "analyzed"
    if raw_st in ("submitted", "completed"):
        return "submitted"
    if raw_st in ("started", "in_progress"):
        return "started"
    if raw_st in ("generated", "pending", "scheduled", ""):
        return "generated"
    return raw_st


def _format_diagnostic_test_item(raw: Dict[str, Any]) -> Dict[str, Any]:
    raw_st = str(raw.get("status") or "").strip().lower()
    norm_st = _normalize_test_status(raw)
    # Keep legacy explicit statuses ("completed", "scheduled", "abandoned") intact
    # for backward-compatibility with Phase 4/Frontend filters while normalizing
    # pending -> generated and in_progress -> started.
    if raw_st in ("completed", "scheduled", "abandoned", "generated", "started", "submitted", "analyzed"):
        display_status = raw_st
    else:
        display_status = norm_st

    exam = str(raw.get("exam") or raw.get("exam_type") or "")
    sections = raw.get("sections") if isinstance(raw.get("sections"), list) else []
    computed_q = sum(len(s.get("questions", [])) for s in sections if isinstance(s, dict))
    total_questions = int(
        raw.get("total_questions") if raw.get("total_questions") is not None else computed_q
    )
    item: Dict[str, Any] = {
        "test_id": str(raw.get("test_id") or ""),
        "exam": exam,
        "exam_type": exam,
        "total_questions": total_questions,
        "duration_minutes": int(raw.get("duration_minutes") or 0),
        "status": display_status,
        "created_at": str(raw.get("created_at") or raw.get("generation_date") or ""),
    }
    student_id = raw.get("student_id") or raw.get("child_id")
    if student_id:
        item["student_id"] = str(student_id)
        item["child_id"] = str(raw.get("child_id") or student_id)
    if raw.get("student_count") is not None:
        item["student_count"] = int(raw["student_count"])
    elif student_id:
        item["student_count"] = 1
    for optional_key in ("student_name", "scheduled_date", "analytics_id", "submission_time"):
        if raw.get(optional_key) is not None:
            item[optional_key] = raw[optional_key]
    return sanitize_admin_record(item, SAFE_DIAGNOSTIC_TEST_FIELDS)


def read_diagnostic_tests(
    db: Any,
    *,
    status_filter: Optional[str] = None,
    exam_type: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Read-only paginated feed from Firestore `diagnostic_tests`."""
    tests: List[Dict[str, Any]] = []
    wanted_status = status_filter.strip().lower() if status_filter else None
    wanted_exam = exam_type.strip().lower() if exam_type else None

    try:
        _diag_docs = db.collection("diagnostic_tests").select([
            "test_id", "student_id", "child_id", "parent_id", "student_name",
            "exam_type", "status", "scheduled_date", "created_at", "updated_at",
            "submission_time", "analytics_id", "total_questions", "score",
            "max_score", "percentage", "results",
        ]).stream()
    except Exception:
        _diag_docs = db.collection("diagnostic_tests").stream()

    for doc in _diag_docs:
        data = _doc_dict(doc, "test_id")
        formatted = _format_diagnostic_test_item(data)
        norm_st = _normalize_test_status(data)
        if wanted_status and wanted_status != "all":
            if wanted_status == "completed":
                if str(formatted.get("status") or "").lower() != "completed":
                    continue
            elif str(formatted.get("status") or "").lower() != wanted_status and norm_st != wanted_status:
                continue
        if wanted_exam and wanted_exam != "all":
            item_exam = str(formatted.get("exam") or formatted.get("exam_type") or "").lower()
            if item_exam != wanted_exam:
                continue
        tests.append(formatted)

    tests.sort(key=lambda item: _sort_timestamp_key(item.get("created_at")), reverse=True)
    durability = _resolve_store_durability("diagnostic_tests_and_submissions")
    logger.info("monitoring.read feed=tests total=%d", len(tests))
    page = _paginate(tests, limit, offset, durability=durability)
    page["generated_at"] = _utc_iso_now()
    return page


def _format_diagnostic_submission_item(raw: Dict[str, Any]) -> Dict[str, Any]:
    sub_id = str(raw.get("submission_id") or raw.get("id") or "")
    test_id = str(raw.get("test_id") or "")
    student_id = str(raw.get("student_id") or raw.get("child_id") or "")
    score = raw.get("score") if raw.get("score") is not None else raw.get("total_score", 0)
    total_marks = (
        raw.get("total_marks")
        if raw.get("total_marks") is not None
        else raw.get("max_score", 0)
    )
    accuracy = raw.get("accuracy") if raw.get("accuracy") is not None else raw.get("percentage")
    if accuracy is None and isinstance(score, (int, float)) and isinstance(total_marks, (int, float)) and total_marks > 0:
        accuracy = round((max(0.0, float(score)) / float(total_marks)) * 100.0, 2)
    submitted_at = str(raw.get("submitted_at") or raw.get("submission_time") or raw.get("created_at") or "")
    item: Dict[str, Any] = {
        "submission_id": sub_id or test_id,
        "test_id": test_id,
        "student_id": student_id,
        "type": str(raw.get("type") or "diagnostic"),
        "score": score,
        "total_marks": total_marks,
        "accuracy": accuracy,
        "submitted_at": submitted_at,
    }
    for optional_key in ("student_name", "exam_type", "submission_time", "time_taken", "attempted_count", "percentage"):
        if raw.get(optional_key) is not None:
            item[optional_key] = raw[optional_key]
    if "submission_time" not in item and submitted_at:
        item["submission_time"] = submitted_at
    if "percentage" not in item and accuracy is not None:
        item["percentage"] = accuracy
    return sanitize_admin_record(item, SAFE_TEST_SUBMISSION_FIELDS)


def _format_custom_submission_item(
    raw: Dict[str, Any],
    test_exam_map: Dict[str, str],
) -> Dict[str, Any]:
    test_id = str(raw.get("testId") or raw.get("test_id") or "")
    sub_id = str(raw.get("attemptId") or raw.get("submission_id") or "")
    submitted_at = str(raw.get("submittedAt") or raw.get("submitted_at") or raw.get("createdAt") or "")
    score = raw.get("score", 0)
    total_marks = raw.get("totalMarks") if raw.get("totalMarks") is not None else raw.get("total_marks", 0)
    accuracy = raw.get("accuracy")
    exam_type = str(raw.get("examId") or raw.get("exam_type") or test_exam_map.get(test_id, ""))
    item: Dict[str, Any] = {
        "submission_id": sub_id,
        "test_id": test_id,
        "student_id": str(raw.get("studentId") or raw.get("student_id") or ""),
        "type": "custom",
        "score": score,
        "total_marks": total_marks,
        "accuracy": accuracy,
        "submitted_at": submitted_at,
        "submission_time": submitted_at,
        "percentage": accuracy,
    }
    if exam_type:
        item["exam_type"] = exam_type
    if raw.get("timeTakenSeconds") is not None:
        item["time_taken"] = raw["timeTakenSeconds"]
    if raw.get("attempted") is not None:
        item["attempted_count"] = raw["attempted"]
    student_name = raw.get("studentName") or raw.get("student_name")
    if student_name:
        item["student_name"] = student_name
    return sanitize_admin_record(item, SAFE_TEST_SUBMISSION_FIELDS)


def read_test_submissions(
    db: Any,
    *,
    test_id: Optional[str] = None,
    exam_type: Optional[str] = None,
    submission_type: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Read-only combined feed of diagnostic (`test_submissions`) + custom (`custom_attempts`) submissions."""
    submissions: List[Dict[str, Any]] = []
    wanted_exam = exam_type.strip().lower() if exam_type else None
    wanted_type = submission_type.strip().lower() if submission_type else None

    seen_diag_test_ids: set = set()
    for doc in db.collection("test_submissions").stream():
        data = _doc_dict(doc, "submission_id")
        if "test_id" not in data:
            data["test_id"] = doc.id
        formatted = _format_diagnostic_submission_item(data)
        if formatted.get("test_id"):
            seen_diag_test_ids.add(str(formatted["test_id"]))
        if test_id and formatted.get("test_id") != test_id:
            continue
        if wanted_type and wanted_type != "all" and formatted.get("type") != wanted_type:
            continue
        if wanted_exam and wanted_exam != "all":
            if str(formatted.get("exam_type") or "").lower() != wanted_exam:
                continue
        submissions.append(formatted)

    # Fallback: include completed `diagnostic_tests` that haven't been mirrored to `test_submissions`
    try:
        _sub_diag_docs = db.collection("diagnostic_tests").select([
            "test_id", "student_id", "child_id", "parent_id", "student_name",
            "exam_type", "status", "scheduled_date", "created_at", "updated_at",
            "submission_time", "analytics_id", "total_questions", "score",
            "max_score", "percentage", "results",
        ]).stream()
    except Exception:
        _sub_diag_docs = db.collection("diagnostic_tests").stream()
    for doc in _sub_diag_docs:
        dt = _doc_dict(doc, "test_id")
        tid = str(dt.get("test_id") or doc.id)
        if tid in seen_diag_test_ids:
            continue
        if str(dt.get("status") or "").lower() != "completed":
            continue
        res = dt.get("results") if isinstance(dt.get("results"), dict) else {}
        merged = {
            "submission_id": f"sub_{tid}",
            "test_id": tid,
            "student_id": dt.get("student_id") or dt.get("child_id") or "",
            "exam_type": dt.get("exam_type") or res.get("exam_type") or "",
            "total_score": res.get("total_score", 0),
            "total_marks": res.get("total_marks", 0),
            "percentage": res.get("percentage"),
            "accuracy": res.get("percentage"),
            "submitted_at": dt.get("submission_time") or res.get("submission_time") or dt.get("updated_at"),
            "submission_time": dt.get("submission_time") or res.get("submission_time") or dt.get("updated_at"),
            "time_taken": res.get("time_taken"),
        }
        formatted = _format_diagnostic_submission_item(merged)
        if test_id and formatted.get("test_id") != test_id:
            continue
        if wanted_type and wanted_type != "all" and formatted.get("type") != wanted_type:
            continue
        if wanted_exam and wanted_exam != "all":
            if str(formatted.get("exam_type") or "").lower() != wanted_exam:
                continue
        submissions.append(formatted)

    # Custom test attempts (`custom_attempts`) for unified submissions monitoring
    raw_custom_attempts = read_custom_attempts(db)
    if raw_custom_attempts:
        test_exam_map: Dict[str, str] = {}
        if wanted_exam and wanted_exam != "all":
            for ct in read_custom_tests(db):
                tid = str(ct.get("testId") or ct.get("test_id") or "")
                ex = str(ct.get("examId") or ct.get("exam") or "")
                if tid and ex:
                    test_exam_map[tid] = ex
        for att in raw_custom_attempts:
            formatted = _format_custom_submission_item(att, test_exam_map)
            if test_id and formatted.get("test_id") != test_id:
                continue
            if wanted_type and wanted_type != "all" and formatted.get("type") != wanted_type:
                continue
            if wanted_exam and wanted_exam != "all":
                if str(formatted.get("exam_type") or "").lower() != wanted_exam:
                    continue
            submissions.append(formatted)

    submissions.sort(key=lambda item: _sort_timestamp_key(item.get("submitted_at")), reverse=True)
    durability = _resolve_store_durability("diagnostic_tests_and_submissions")
    logger.info("monitoring.read feed=submissions total=%d", len(submissions))
    page = _paginate(submissions, limit, offset, durability=durability)
    page["generated_at"] = _utc_iso_now()
    return page


def _resolve_ai_provider_status(raw: Dict[str, Any]) -> str:
    explicit = str(
        raw.get("ai_provider_status")
        or raw.get("provider_status")
        or (raw.get("metadata") or {}).get("ai_provider_status")
        or (raw.get("metadata") or {}).get("provider_status")
        or ""
    ).strip().lower()
    if explicit in ("live", "mock", "fallback"):
        return explicit

    meta = raw.get("metadata") if isinstance(raw.get("metadata"), dict) else {}
    if raw.get("is_mock") is True or meta.get("mock") is True or meta.get("is_mock") is True:
        return "mock"
    if raw.get("used_fallback") is True or meta.get("used_fallback") is True or meta.get("fallback") is True:
        return "fallback"

    insights = raw.get("ai_insights") if isinstance(raw.get("ai_insights"), dict) else None
    if meta.get("has_ai_insights") is False:
        return "fallback"
    if insights and (insights.get("overall_assessment") or insights.get("strengths") or insights.get("weaknesses")):
        return "live"
    if meta.get("has_ai_insights") is True:
        return "live"
    return "fallback"


def _format_analytics_item(raw: Dict[str, Any]) -> Dict[str, Any]:
    overview = raw.get("overview") if isinstance(raw.get("overview"), dict) else {}
    insights = raw.get("ai_insights") if isinstance(raw.get("ai_insights"), dict) else {}
    report_id = str(raw.get("report_id") or raw.get("analytics_id") or "")
    student_id = str(raw.get("student_id") or overview.get("student_id") or "")
    test_id = str(raw.get("test_id") or overview.get("test_id") or "")
    exam_type = str(raw.get("exam_type") or overview.get("exam_type") or "")
    generated_at = str(
        raw.get("generated_at")
        or (raw.get("metadata") or {}).get("generated_at")
        or raw.get("created_at")
        or ""
    )
    summary_headline = str(
        raw.get("summary_headline")
        or insights.get("overall_assessment")
        or insights.get("study_strategy")
        or ""
    )
    if raw.get("weak_topics_count") is not None:
        weak_count = int(raw["weak_topics_count"])
    elif isinstance(raw.get("weak_topics"), list):
        weak_count = len(raw["weak_topics"])
    elif isinstance(raw.get("priority_topics"), list):
        weak_count = len(raw["priority_topics"])
    elif isinstance(insights.get("weaknesses"), list):
        weak_count = len(insights["weaknesses"])
    else:
        weak_count = 0

    priority_count = (
        int(raw["priority_topics_count"])
        if raw.get("priority_topics_count") is not None
        else (len(raw["priority_topics"]) if isinstance(raw.get("priority_topics"), list) else weak_count)
    )
    percentage = raw.get("percentage") if raw.get("percentage") is not None else overview.get("percentage")
    provider_status = _resolve_ai_provider_status(raw)

    item: Dict[str, Any] = {
        "report_id": report_id,
        "analytics_id": str(raw.get("analytics_id") or report_id),
        "student_id": student_id,
        "test_id": test_id,
        "generated_at": generated_at,
        "summary_headline": summary_headline,
        "weak_topics_count": weak_count,
        "priority_topics_count": priority_count,
        "ai_provider_status": provider_status,
    }
    if exam_type:
        item["exam_type"] = exam_type
    if percentage is not None:
        item["percentage"] = percentage
    if raw.get("student_name"):
        item["student_name"] = raw["student_name"]
    if isinstance(raw.get("weak_topics"), list):
        item["weak_topics"] = raw["weak_topics"]
    if overview:
        item["overview"] = _strip_pii_recursive(overview)
    return sanitize_admin_record(item, SAFE_ANALYTICS_REPORT_FIELDS)


def read_analytics_reports(
    db: Any,
    *,
    exam_type: Optional[str] = None,
    provider_status: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Read-only paginated feed from Firestore `analytics_reports`."""
    reports: List[Dict[str, Any]] = []
    wanted_exam = exam_type.strip().lower() if exam_type else None
    wanted_provider = provider_status.strip().lower() if provider_status else None

    for doc in db.collection("analytics_reports").stream():
        data = _doc_dict(doc, "analytics_id")
        formatted = _format_analytics_item(data)
        if wanted_exam and wanted_exam != "all":
            if str(formatted.get("exam_type") or "").lower() != wanted_exam:
                continue
        if wanted_provider and wanted_provider != "all":
            if str(formatted.get("ai_provider_status") or "").lower() != wanted_provider:
                continue
        reports.append(formatted)

    reports.sort(key=lambda item: _sort_timestamp_key(item.get("generated_at")), reverse=True)
    durability = _resolve_store_durability("ai_analytics_reports")
    logger.info("monitoring.read feed=analytics total=%d", len(reports))
    page = _paginate(reports, limit, offset, durability=durability)
    page["generated_at"] = _utc_iso_now()
    return page


def _resolve_schedule_source(raw: Dict[str, Any]) -> str:
    explicit = str(
        raw.get("source")
        or raw.get("generation_source")
        or (raw.get("metadata") or {}).get("source")
        or ""
    ).strip().lower()
    if explicit in ("gemini", "fallback"):
        return explicit
    if explicit in ("deterministic", "heuristic", "rule_based"):
        return "fallback"
    if raw.get("used_fallback") is True or (raw.get("metadata") or {}).get("used_fallback") is True:
        return "fallback"
    return "gemini"


def _format_schedule_item(raw: Dict[str, Any]) -> Dict[str, Any]:
    days = raw.get("days") if isinstance(raw.get("days"), list) else []
    days_total = int(
        raw.get("days_total")
        if raw.get("days_total") is not None
        else (raw.get("total_days") if raw.get("total_days") is not None else len(days))
    )
    if raw.get("days_completed") is not None:
        days_completed = int(raw["days_completed"])
    else:
        days_completed = sum(1 for d in days if isinstance(d, dict) and d.get("completed") is True)
    exam = str(raw.get("exam") or raw.get("exam_type") or "")
    generated_at = str(raw.get("generated_at") or raw.get("generated_date") or raw.get("created_at") or "")
    item: Dict[str, Any] = {
        "schedule_id": str(raw.get("schedule_id") or ""),
        "student_id": str(raw.get("student_id") or ""),
        "exam": exam,
        "exam_type": exam,
        "days_total": days_total,
        "days_completed": days_completed,
        "total_days": days_total,
        "days_count": int(raw.get("days_count") if raw.get("days_count") is not None else len(days)),
        "status": str(raw.get("status") or ""),
        "generated_at": generated_at,
        "source": _resolve_schedule_source(raw),
    }
    for optional_key in ("student_name", "start_date", "end_date", "exam_date", "generated_date", "daily_study_hours"):
        if raw.get(optional_key) is not None:
            item[optional_key] = raw[optional_key]
    return sanitize_admin_record(item, SAFE_SCHEDULE_FIELDS)


def read_schedules(
    db: Any,
    *,
    status_filter: Optional[str] = None,
    exam_type: Optional[str] = None,
    source_filter: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Read-only paginated feed from Firestore `schedules`."""
    schedules: List[Dict[str, Any]] = []
    wanted_status = status_filter.strip().lower() if status_filter else None
    wanted_exam = exam_type.strip().lower() if exam_type else None
    wanted_source = source_filter.strip().lower() if source_filter else None

    for doc in db.collection("schedules").stream():
        data = _doc_dict(doc, "schedule_id")
        formatted = _format_schedule_item(data)
        if wanted_status and wanted_status != "all":
            if str(formatted.get("status") or "").lower() != wanted_status:
                continue
        if wanted_exam and wanted_exam != "all":
            if str(formatted.get("exam") or formatted.get("exam_type") or "").lower() != wanted_exam:
                continue
        if wanted_source and wanted_source != "all":
            if str(formatted.get("source") or "").lower() != wanted_source:
                continue
        schedules.append(formatted)

    schedules.sort(key=lambda item: _sort_timestamp_key(item.get("generated_at")), reverse=True)
    durability = _resolve_store_durability("schedules")
    logger.info("monitoring.read feed=schedules total=%d", len(schedules))
    page = _paginate(schedules, limit, offset, durability=durability)
    page["generated_at"] = _utc_iso_now()
    return page


def _is_within_last_24h(raw_ts: Any, cutoff: datetime) -> bool:
    if not raw_ts:
        return False
    try:
        ts = parse_datetime_flexible(raw_ts)
    except Exception:
        return False
    if ts is None:
        return False
    if ts.tzinfo is None:
        ts = ts.replace(tzinfo=timezone.utc)
    return ts >= cutoff


def read_workflow_stats(db: Any) -> Dict[str, Any]:
    """Read-only pipeline counters computed directly from the 5 monitoring stores."""
    cutoff = datetime.now(timezone.utc) - timedelta(hours=24)
    tests_by_status: Dict[str, int] = {}
    submitted_keys: set[Tuple[str, str]] = set()
    analyzed_test_ids: set[str] = set()
    analyzed_pairs: set[Tuple[str, str]] = set()

    # 1. Analytics reports (for analyses_last_24h + analyzed index)
    analyses_last_24h = 0
    try:
        for doc in db.collection("analytics_reports").stream():
            data = doc.to_dict() or {}
            overview = data.get("overview") if isinstance(data.get("overview"), dict) else {}
            tid = str(data.get("test_id") or overview.get("test_id") or "")
            sid = str(data.get("student_id") or overview.get("student_id") or "")
            if tid:
                analyzed_test_ids.add(tid)
                analyzed_pairs.add((tid, sid))
            ts_raw = data.get("generated_at") or (data.get("metadata") or {}).get("generated_at") or data.get("created_at")
            if _is_within_last_24h(ts_raw, cutoff):
                analyses_last_24h += 1
    except Exception as exc:
        logger.warning("workflow-stats analytics aggregation failed: %s", exc)

    # 2. Diagnostic tests
    try:
        try:
            _wf_diag_docs = db.collection("diagnostic_tests").select([
                "test_id", "student_id", "child_id", "status", "analytics_id",
            ]).stream()
        except Exception:
            _wf_diag_docs = db.collection("diagnostic_tests").stream()
        for doc in _wf_diag_docs:
            data = doc.to_dict() or {}
            tid = str(data.get("test_id") or doc.id)
            sid = str(data.get("student_id") or data.get("child_id") or "")
            st = str(data.get("status") or "unknown")
            tests_by_status[st] = tests_by_status.get(st, 0) + 1
            if data.get("analytics_id") or st.lower() == "analyzed":
                analyzed_test_ids.add(tid)
                analyzed_pairs.add((tid, sid))
            elif st.lower() in ("submitted", "completed"):
                submitted_keys.add((tid, sid))
    except Exception as exc:
        logger.warning("workflow-stats tests aggregation failed: %s", exc)

    # 3. Diagnostic + custom submissions
    submissions_last_24h = 0
    try:
        for doc in db.collection("test_submissions").stream():
            data = doc.to_dict() or {}
            tid = str(data.get("test_id") or doc.id)
            sid = str(data.get("student_id") or data.get("child_id") or "")
            submitted_keys.add((tid, sid))
            ts_raw = data.get("submitted_at") or data.get("submission_time") or data.get("created_at")
            if _is_within_last_24h(ts_raw, cutoff):
                submissions_last_24h += 1
        for doc in db.collection("custom_attempts").stream():
            if str(doc.id).startswith("by_test_"):
                continue
            data = doc.to_dict() or {}
            ts_raw = data.get("submittedAt") or data.get("submitted_at") or data.get("createdAt")
            if _is_within_last_24h(ts_raw, cutoff):
                submissions_last_24h += 1
    except Exception as exc:
        logger.warning("workflow-stats submissions aggregation failed: %s", exc)

    pending_analysis = sum(
        1
        for tid, sid in submitted_keys
        if (tid, sid) not in analyzed_pairs and tid not in analyzed_test_ids
    )

    # 4. Schedules currently generating
    schedules_generating_now = 0
    try:
        for doc in db.collection("schedules").stream():
            st = str((doc.to_dict() or {}).get("status") or "").strip().lower()
            if st in ("generating", "in_progress", "pending"):
                schedules_generating_now += 1
    except Exception as exc:
        logger.warning("workflow-stats schedules aggregation failed: %s", exc)

    logger.info("monitoring.read feed=workflow-stats")
    return {
        "status": True,
        "generated_at": _utc_iso_now(),
        "durability": _resolve_store_durability("diagnostic_tests_and_submissions"),
        "pending_analysis": pending_analysis,
        "analyses_last_24h": analyses_last_24h,
        "submissions_last_24h": submissions_last_24h,
        "schedules_generating_now": schedules_generating_now,
        "tests_by_status": tests_by_status,
        "submissions_24h": submissions_last_24h,
        "pipeline_lag_seconds": None,
    }


def get_data_source_contract() -> Dict[str, StoreContractEntry]:
    """Return the documented 5-store data-source contract for admin monitoring."""
    return MONITORING_DATA_SOURCE_CONTRACT
