"""SuperAdmin Bulk CSV Import, Coverage, Issue Reports & Source Documents Service (Phase 05 Tasks 5.3 & 5.4)."""

from __future__ import annotations

from collections import Counter, defaultdict
import copy
import csv
import hashlib
import io
import os
import re
import tempfile
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Literal, Optional, Tuple

from fastapi import HTTPException, UploadFile, status
from pydantic import ValidationError

from models.question_models import (
    ALLOWED_CMS_DIFFICULTIES,
    CMSQuestionCreate,
    CMSQuestionRecord,
    CMSQuestionUpdate,
    cms_record_to_storage,
    normalize_cms_exam,
    normalize_cms_subject,
    slugify_cms_segment,
    storage_to_cms_dict,
)
from services.cpyqb_ctg_service import CPYQBAndCTGService, _DATASET_LOCK, _STATE as _CPYQB_STATE
from services.superadmin_user_service import _canonical_hash

CSV_MAX_BYTES = 1 * 1024 * 1024  # 1 MB
CSV_MAX_ROWS = 2000
PYQ_PDF_MAX_BYTES = 25 * 1024 * 1024  # 25 MB
PYQ_PDF_CHUNK_BYTES = 64 * 1024
PYQ_DOCUMENTS_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "local_data",
    "uploads",
    "pyq_documents",
)

CANONICAL_CSV_HEADERS: Tuple[str, ...] = (
    "exam",
    "year",
    "shift",
    "subject",
    "chapter",
    "topic",
    "type",
    "statement_html",
    "option_a",
    "option_b",
    "option_c",
    "option_d",
    "correct_option",
    "correct_numeric",
    "solution_html",
    "difficulty",
)


def _statement_sha1(statement_html: str) -> str:
    return hashlib.sha1(statement_html.encode("utf-8")).hexdigest()


def _upsert_key(exam: str, year: int, shift: str, statement_html: str) -> Tuple[str, int, str, str]:
    canon_exam, _ = normalize_cms_exam(exam)
    return (
        canon_exam,
        int(year),
        str(shift or "").strip(),
        _statement_sha1(str(statement_html or "").strip()),
    )


def _existing_upsert_key(raw: Dict[str, Any]) -> Optional[Tuple[str, int, str, str]]:
    try:
        cms = storage_to_cms_dict(raw)
        return _upsert_key(
            cms["exam"],
            int(cms["year"]),
            cms["shift"],
            cms["statement_html"],
        )
    except Exception:
        return None


def _pick(row: Dict[str, Any], *keys: str) -> str:
    for key in keys:
        val = row.get(key)
        if val is not None and str(val).strip() != "":
            return str(val).strip()
    return ""


def _csv_row_to_model(row: Dict[str, Any]) -> Tuple[CMSQuestionCreate, Dict[str, Any]]:
    """Validate and convert one csv.DictReader row into `(CMSQuestionCreate, extra_fields)`."""
    raw_year = _pick(row, "year")
    if not raw_year:
        raise ValueError("Missing required 'year'")
    try:
        year = int(raw_year)
    except ValueError as exc:
        raise ValueError(f"Invalid integer year '{raw_year}'") from exc

    q_type = (_pick(row, "type") or "MCQ").upper()
    options: List[Dict[str, str]] = []
    for key in ("A", "B", "C", "D"):
        opt_val = _pick(row, f"option_{key.lower()}", f"option{key}")
        if opt_val:
            options.append({"key": key, "html": opt_val})

    raw_numeric = _pick(row, "correct_numeric", "numericalAnswer")
    correct_numeric: Optional[float] = None
    if raw_numeric != "":
        try:
            correct_numeric = float(raw_numeric)
        except ValueError as exc:
            raise ValueError(f"Invalid numeric answer '{raw_numeric}'") from exc

    correct_option = _pick(row, "correct_option", "correctOption") or None
    if q_type == "NAT":
        correct_option = None

    raw_id = _pick(row, "id") or None
    difficulty = (_pick(row, "difficulty") or "medium").lower()
    source_ref = _pick(row, "source_ref", "sourceRef") or "CSV import via SuperAdmin CMS"
    published_raw = _pick(row, "published")
    published = True if published_raw == "" else published_raw.lower() not in ("false", "0", "no")

    model = CMSQuestionCreate.model_validate(
        {
            "id": raw_id,
            "exam": _pick(row, "exam", "examId"),
            "year": year,
            "shift": _pick(row, "shift"),
            "subject": _pick(row, "subject", "subjectId"),
            "chapter": _pick(row, "chapter", "chapterId"),
            "topic": _pick(row, "topic", "topicId"),
            "type": q_type,
            "statement_html": _pick(row, "statement_html", "statementHtml"),
            "options": options,
            "correct_option": correct_option,
            "correct_numeric": correct_numeric,
            "solution_html": _pick(row, "solution_html", "solutionHtml"),
            "difficulty": difficulty,
            "source_ref": source_ref,
            "published": published,
        }
    )

    content_type = _pick(row, "contentType")
    if content_type not in ("official", "memory_based", "practice"):
        content_type = "practice"
    extras: Dict[str, Any] = {
        "contentType": content_type,
        "sourceRef": source_ref,
        "revisionZone": _pick(row, "revisionZone") or "medium_yield",
        "correctMarks": int(_pick(row, "correctMarks") or 4),
        "negativeMarks": int(_pick(row, "negativeMarks") or (-1 if model.type == "MCQ" else 0)),
    }
    if _pick(row, "chapterId"):
        extras["chapterId"] = _pick(row, "chapterId")
    if _pick(row, "topicId"):
        extras["topicId"] = _pick(row, "topicId")
    return model, extras


def _format_validation_error(exc: ValidationError) -> str:
    parts: List[str] = []
    for err in exc.errors():
        loc = ".".join(str(p) for p in err.get("loc", ()))
        msg = str(err.get("msg") or "invalid value")
        parts.append(f"{loc}: {msg}" if loc else msg)
    return "; ".join(parts)


def import_pyq_csv_bulk(
    cpyqb: CPYQBAndCTGService,
    *,
    csv_text: str,
    mode: Literal["insert", "upsert"] = "insert",
    dry_run: bool = False,
    actor: str = "superadmin",
    request_id: Optional[str] = None,
    audit_writer: Any = None,
) -> Dict[str, Any]:
    """Parse, validate, deduplicate/upsert, and atomically persist PYQs from CSV text."""
    if not isinstance(csv_text, str) or not csv_text.strip():
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="csv_text cannot be empty",
        )

    byte_size = len(csv_text.encode("utf-8"))
    if byte_size > CSV_MAX_BYTES:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"CSV payload exceeds 1 MB limit ({byte_size} bytes > {CSV_MAX_BYTES})",
        )

    reader = csv.DictReader(io.StringIO(csv_text))
    if not reader.fieldnames:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="CSV header row is missing",
        )

    rows = list(reader)
    if not rows:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="CSV contains no data rows",
        )
    if len(rows) > CSV_MAX_ROWS:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=f"CSV exceeds max {CSV_MAX_ROWS} rows per call (got {len(rows)})",
        )

    with _DATASET_LOCK:
        before_dataset = cpyqb.get_dataset()
        dataset = copy.deepcopy(before_dataset)
        questions: List[Dict[str, Any]] = dataset.setdefault("pyq_questions", [])
        before_count = len(questions)

        key_to_index: Dict[Tuple[str, int, str, str], int] = {}
        id_to_index: Dict[str, int] = {}
        for idx, existing in enumerate(questions):
            eid = existing.get("id")
            if eid:
                id_to_index[str(eid)] = idx
            k = _existing_upsert_key(existing)
            if k is not None and k not in key_to_index:
                key_to_index[k] = idx

        imported = 0
        updated = 0
        skipped = 0
        errors: List[Dict[str, Any]] = []
        new_storage_rows: List[Dict[str, Any]] = []
        now_iso = datetime.now(timezone.utc).isoformat()

        for row_num, raw_row in enumerate(rows, start=2):
            try:
                model, extras = _csv_row_to_model(raw_row)
            except ValidationError as exc:
                errors.append({"row": row_num, "message": _format_validation_error(exc)})
                continue
            except Exception as exc:
                errors.append({"row": row_num, "message": str(exc)})
                continue

            u_key = _upsert_key(model.exam, model.year, model.shift, model.statement_html)
            existing_idx: Optional[int] = key_to_index.get(u_key)
            if existing_idx is None and model.id and model.id in id_to_index:
                existing_idx = id_to_index[model.id]

            if existing_idx is not None:
                if mode == "insert":
                    skipped += 1
                    continue

                if existing_idx >= 0:
                    target_existing = questions[existing_idx]
                    target_id = str(target_existing.get("id") or model.id)
                    created_at = str(target_existing.get("created_at") or now_iso)
                    record = CMSQuestionRecord(
                        id=target_id,
                        exam=model.exam,
                        year=model.year,
                        shift=model.shift,
                        subject=model.subject,
                        chapter=model.chapter,
                        topic=model.topic,
                        type=model.type,
                        statement_html=model.statement_html,
                        options=model.options,
                        correct_option=model.correct_option,
                        correct_numeric=model.correct_numeric,
                        solution_html=model.solution_html,
                        difficulty=model.difficulty,
                        source_ref=model.source_ref,
                        published=model.published,
                        created_at=created_at,
                        updated_at=now_iso,
                    )
                    questions[existing_idx] = cms_record_to_storage(record, existing=target_existing)
                else:
                    # Duplicate later in the same CSV during upsert -> update buffered row in place
                    buf_pos = -existing_idx - 1
                    target_existing = new_storage_rows[buf_pos]
                    target_id = str(target_existing["id"])
                    created_at = str(target_existing.get("created_at") or now_iso)
                    record = CMSQuestionRecord(
                        id=target_id,
                        exam=model.exam,
                        year=model.year,
                        shift=model.shift,
                        subject=model.subject,
                        chapter=model.chapter,
                        topic=model.topic,
                        type=model.type,
                        statement_html=model.statement_html,
                        options=model.options,
                        correct_option=model.correct_option,
                        correct_numeric=model.correct_numeric,
                        solution_html=model.solution_html,
                        difficulty=model.difficulty,
                        source_ref=model.source_ref,
                        published=model.published,
                        created_at=created_at,
                        updated_at=now_iso,
                    )
                    new_storage_rows[buf_pos] = cms_record_to_storage(record, existing=target_existing)
                updated += 1
                continue

            _, exam_id = normalize_cms_exam(model.exam)
            slug = slugify_cms_segment(model.topic or model.chapter, default="q")[:16]
            q_id = model.id or f"q_{exam_id}_{model.year}_{slug}_{uuid.uuid4().hex[:8]}"
            while q_id in id_to_index:
                q_id = f"q_{exam_id}_{model.year}_{slug}_{uuid.uuid4().hex[:8]}"

            record = CMSQuestionRecord(
                id=q_id,
                exam=model.exam,
                year=model.year,
                shift=model.shift,
                subject=model.subject,
                chapter=model.chapter,
                topic=model.topic,
                type=model.type,
                statement_html=model.statement_html,
                options=model.options,
                correct_option=model.correct_option,
                correct_numeric=model.correct_numeric,
                solution_html=model.solution_html,
                difficulty=model.difficulty,
                source_ref=model.source_ref,
                published=model.published,
                created_at=now_iso,
                updated_at=now_iso,
            )
            storage_row = cms_record_to_storage(record, existing=extras)
            storage_row["id"] = q_id
            storage_row["hasVideoSolution"] = True
            storage_row["videoContentId"] = f"vdo_{q_id}"

            new_storage_rows.append(storage_row)
            buf_marker = -len(new_storage_rows)
            key_to_index[u_key] = buf_marker
            id_to_index[q_id] = buf_marker
            imported += 1

        if new_storage_rows:
            dataset["pyq_questions"] = list(reversed(new_storage_rows)) + questions

        did_mutate = (not dry_run) and (imported > 0 or updated > 0)
        if did_mutate:
            cpyqb.save_dataset(dataset)

        b_hash = _canonical_hash({"count": before_count, "mode": mode, "dry_run": dry_run})
        a_hash = _canonical_hash(
            {
                "count": len(dataset["pyq_questions"]) if not dry_run else before_count,
                "imported": imported,
                "updated": updated,
                "skipped": skipped,
                "error_count": len(errors),
                "dry_run": dry_run,
            }
        )

        if audit_writer is not None:
            audit_writer(
                "question.import_csv",
                (
                    f"CSV import ({mode}, dry_run={dry_run}): "
                    f"imported={imported}, updated={updated}, skipped={skipped}, errors={len(errors)}"
                ),
                actor=actor,
                target="pyq_questions",
                before_hash=b_hash,
                after_hash=a_hash,
                request_id=request_id,
            )

    return {
        "status": True,
        "mode": mode,
        "dry_run": dry_run,
        "imported": imported,
        "updated": updated,
        "skipped": skipped,
        "errors": errors,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


# ─── Task 5.4: Coverage Report ───────────────────────────────────────────────


def _raw_exam_pair(q: Dict[str, Any]) -> Tuple[str, str]:
    try:
        return normalize_cms_exam(q.get("exam"), q.get("examId"))
    except ValueError:
        raw_exam = str(q.get("exam") or q.get("examId") or "Unknown")
        raw_id = str(q.get("examId") or slugify_cms_segment(raw_exam, "unknown"))
        return raw_exam, raw_id


def _raw_subject_pair(q: Dict[str, Any]) -> Tuple[str, str]:
    try:
        return normalize_cms_subject(q.get("subject"), q.get("subjectId"))
    except ValueError:
        raw_subj = str(q.get("subject") or q.get("subjectId") or "Unknown")
        raw_id = str(q.get("subjectId") or slugify_cms_segment(raw_subj, "unknown"))
        return raw_subj, raw_id


def compute_pyq_coverage(cpyqb: CPYQBAndCTGService) -> Dict[str, Any]:
    """Compute live bank coverage per `(exam, subject)`, quality percentages & duplicate sha1s."""
    dataset = cpyqb.get_dataset()
    questions = dataset.get("pyq_questions", [])

    by_exam = Counter()
    exam_year: Dict[str, Counter] = defaultdict(Counter)
    exam_subject: Dict[str, Counter] = defaultdict(Counter)
    exam_chapters: Dict[str, Counter] = defaultdict(Counter)
    content_types = Counter(q.get("contentType", "practice") for q in questions)

    missing_explanation: List[str] = []
    missing_key: List[str] = []
    missing_source: List[str] = []
    unpublished: List[str] = []

    group_buckets: Dict[Tuple[str, str, str, str], Dict[str, Any]] = {}
    bank_sha1_groups: Dict[str, List[str]] = defaultdict(list)

    for q in questions:
        qid = str(q.get("id") or "")
        exam_label, exam_id = _raw_exam_pair(q)
        subj_label, subj_id = _raw_subject_pair(q)

        by_exam[exam_id] += 1
        exam_year[exam_id][str(q.get("year", "?"))] += 1
        exam_subject[exam_id][subj_label] += 1
        exam_chapters[exam_id][str(q.get("chapter") or "?")] += 1

        sol = str(q.get("solution_html") if q.get("solution_html") is not None else (q.get("solutionHtml") or "")).strip()
        has_solution = bool(sol)
        if not has_solution and qid:
            missing_explanation.append(qid)

        q_type = str(q.get("type") or "MCQ").upper()
        corr_opt = q.get("correct_option") if q.get("correct_option") is not None else q.get("correctOption")
        if q_type == "MCQ" and not corr_opt and qid:
            missing_key.append(qid)

        src = str(q.get("source_ref") if q.get("source_ref") is not None else (q.get("sourceRef") or "")).strip()
        if not src and qid:
            missing_source.append(qid)

        if q.get("published") is False and qid:
            unpublished.append(qid)

        diff = str(q.get("difficulty") or "").strip().lower()
        has_difficulty = diff in ALLOWED_CMS_DIFFICULTIES

        stmt = str(q.get("statement_html") if q.get("statement_html") is not None else (q.get("statementHtml") or "")).strip()
        stmt_sha1 = hashlib.sha1(stmt.encode("utf-8")).hexdigest() if stmt else None
        if stmt_sha1 and qid:
            bank_sha1_groups[stmt_sha1].append(qid)

        g_key = (exam_label, exam_id, subj_label, subj_id)
        bucket = group_buckets.get(g_key)
        if bucket is None:
            bucket = {
                "exam": exam_label,
                "examId": exam_id,
                "subject": subj_label,
                "subjectId": subj_id,
                "chapters": set(),
                "years": set(),
                "questions_count": 0,
                "with_solutions": 0,
                "with_difficulty": 0,
                "sha1_map": defaultdict(list),
            }
            group_buckets[g_key] = bucket

        bucket["questions_count"] += 1
        ch_name = str(q.get("chapter") or "").strip()
        if ch_name:
            bucket["chapters"].add(ch_name)
        yr_raw = q.get("year")
        if isinstance(yr_raw, int) and yr_raw > 0:
            bucket["years"].add(yr_raw)
        elif isinstance(yr_raw, str) and yr_raw.isdigit():
            bucket["years"].add(int(yr_raw))
        if has_solution:
            bucket["with_solutions"] += 1
        if has_difficulty:
            bucket["with_difficulty"] += 1
        if stmt_sha1 and qid:
            bucket["sha1_map"][stmt_sha1].append(qid)

    by_exam_subject: List[Dict[str, Any]] = []
    for g_key in sorted(group_buckets.keys(), key=lambda item: (item[0], item[2])):
        b = group_buckets[g_key]
        cnt = b["questions_count"]
        years_sorted = sorted(b["years"])
        year_min = years_sorted[0] if years_sorted else None
        year_max = years_sorted[-1] if years_sorted else None
        year_range = (
            str(year_min)
            if (year_min is not None and year_min == year_max)
            else (f"{year_min}-{year_max}" if year_min is not None else None)
        )
        dup_candidates = [
            {"sha1": sha, "count": len(qids), "question_ids": qids}
            for sha, qids in sorted(b["sha1_map"].items())
            if len(qids) > 1
        ]
        by_exam_subject.append(
            {
                "exam": b["exam"],
                "examId": b["examId"],
                "subject": b["subject"],
                "subjectId": b["subjectId"],
                "chapters_covered": len(b["chapters"]),
                "chapters": sorted(b["chapters"]),
                "questions_count": cnt,
                "year_min": year_min,
                "year_max": year_max,
                "year_range": year_range,
                "pct_with_solutions": round((b["with_solutions"] / cnt) * 100.0, 2) if cnt else 0.0,
                "pct_with_difficulty": round((b["with_difficulty"] / cnt) * 100.0, 2) if cnt else 0.0,
                "duplicate_candidates_count": len(dup_candidates),
                "duplicate_statement_candidates": dup_candidates,
            }
        )

    global_dups = [
        {"sha1": sha, "count": len(qids), "question_ids": qids}
        for sha, qids in sorted(bank_sha1_groups.items())
        if len(qids) > 1
    ]

    exams = []
    for e in sorted(by_exam):
        exams.append(
            {
                "examId": e,
                "total": by_exam[e],
                "byYear": dict(sorted(exam_year[e].items())),
                "bySubject": dict(exam_subject[e]),
                "chapterCount": len(exam_chapters[e]),
                "chapters": dict(exam_chapters[e].most_common()),
            }
        )

    return {
        "status": True,
        "totalQuestions": len(questions),
        "by_exam_subject": by_exam_subject,
        "duplicate_statement_candidates": global_dups,
        "exams": exams,
        "contentTypes": dict(content_types),
        "pendingVerification": content_types.get("memory_based", 0),
        "officialVerified": content_types.get("official", 0),
        "dataQuality": {
            "missingExplanation": missing_explanation,
            "missingAnswerKey": missing_key,
            "missingSourceRef": missing_source,
            "unpublished": unpublished,
        },
    }


# ─── Task 5.4: Deduplicated Student Issue Reports & Resolution ───────────────


def _collect_all_reports(db: Any) -> Dict[str, Dict[str, Any]]:
    by_id: Dict[str, Dict[str, Any]] = {}
    for doc in db.collection("pyq_reports").stream():
        data = dict(doc.to_dict() or {})
        rid = str(data.get("report_id") or doc.id)
        data["report_id"] = rid
        data["issue_type"] = str(data.get("issue_type") or data.get("reason") or "other")
        data["status"] = str(data.get("status") or "open").lower()
        data.setdefault("reason", data["issue_type"])
        data.setdefault("created_at", "")
        by_id[rid] = data
    for rep in _CPYQB_STATE.get("pyq_reports", []):
        rid = str(rep.get("report_id") or rep.get("id") or "")
        if rid and rid not in by_id:
            copied = dict(rep, report_id=rid)
            copied["issue_type"] = str(copied.get("issue_type") or copied.get("reason") or "other")
            copied["status"] = str(copied.get("status") or "open").lower()
            copied.setdefault("reason", copied["issue_type"])
            copied.setdefault("created_at", "")
            by_id[rid] = copied
    return by_id


def list_pyq_reports_dedup(
    db: Any,
    *,
    status_filter: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Return deduplicated `(question_id, issue_type)` issue reports sorted newest first and paginated."""
    norm_status: Optional[str] = None
    if status_filter is not None and status_filter.strip() and status_filter.strip().lower() != "all":
        norm_status = status_filter.strip().lower()

    all_reports = list(_collect_all_reports(db).values())
    if norm_status:
        all_reports = [r for r in all_reports if r["status"] == norm_status]

    # Sort newest first before grouping so representative is always latest occurrence
    all_reports.sort(key=lambda r: str(r.get("created_at") or ""), reverse=True)

    groups: Dict[Tuple[str, str, str], Dict[str, Any]] = {}
    for rep in all_reports:
        qid = str(rep.get("question_id") or "")
        itype = str(rep.get("issue_type") or rep.get("reason") or "other").lower()
        st = rep["status"]
        g_key = (qid, itype, st)
        existing = groups.get(g_key)
        if existing is None:
            entry = dict(rep)
            entry["report_ids"] = [rep["report_id"]]
            entry["occurrences"] = 1
            groups[g_key] = entry
        else:
            existing["report_ids"].append(rep["report_id"])
            existing["occurrences"] += 1

    deduped = sorted(
        groups.values(),
        key=lambda r: str(r.get("created_at") or ""),
        reverse=True,
    )
    total = len(deduped)
    page_items = deduped[offset : offset + limit]
    return {
        "status": True,
        "totalCount": total,
        "total": total,
        "limit": limit,
        "offset": offset,
        "items": page_items,
        "reports": page_items,
    }


def resolve_pyq_report_action(
    db: Any,
    cpyqb: CPYQBAndCTGService,
    report_id: str,
    *,
    resolution_input: str,
    note: str = "",
    corrected: Optional[CMSQuestionUpdate] = None,
    actor: str = "superadmin",
    request_id: Optional[str] = None,
    audit_writer: Any = None,
) -> Dict[str, Any]:
    """Durably resolve/reject a student PYQ report, optionally applying a question fix, and audit."""
    norm_in = resolution_input.strip().lower()
    if norm_in not in ("fixed", "resolved", "rejected"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="resolution/status must be 'fixed', 'resolved', or 'rejected'",
        )

    stored_status = "resolved" if norm_in in ("fixed", "resolved") else "rejected"
    canonical_resolution = "fixed" if stored_status == "resolved" else "rejected"
    admin_note = (note or "").strip()
    if stored_status == "resolved" and not admin_note:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="A resolution note is required when marking a report resolved/fixed.",
        )

    all_reports = _collect_all_reports(db)
    target = all_reports.get(report_id)
    if target is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Report not found: {report_id}",
        )

    before_state = dict(target)
    corrected_question: Optional[Dict[str, Any]] = None
    q_before_hash: Optional[str] = None
    q_after_hash: Optional[str] = None

    if stored_status == "resolved" and corrected is not None and corrected.model_fields_set:
        qid = str(target.get("question_id") or "")
        q_before, q_after = cpyqb.cms_update_question(qid, corrected)
        corrected_question = q_after
        q_before_hash = _canonical_hash(q_before)
        q_after_hash = _canonical_hash(q_after)
        if audit_writer is not None:
            audit_writer(
                "question.update",
                f"Corrected PYQ {qid} while resolving report {report_id}",
                actor=actor,
                target=qid,
                reason=admin_note,
                before_hash=q_before_hash,
                after_hash=q_after_hash,
                request_id=request_id,
            )

    now_iso = datetime.now(timezone.utc).isoformat()
    resolution_patch = {
        "status": stored_status,
        "resolution": canonical_resolution,
        "resolution_note": admin_note,
        "resolved_by": actor,
        "resolved_at": now_iso,
        "updated_at": now_iso,
    }
    if corrected_question is not None:
        resolution_patch["corrected_question_id"] = corrected_question["id"]

    # Update primary report and any duplicate open reports sharing (question_id, issue_type)
    target_qid = str(target.get("question_id") or "")
    target_itype = str(target.get("issue_type") or target.get("reason") or "other").lower()
    ids_to_update = {report_id}
    for rid, rep in all_reports.items():
        if (
            rep["status"] == "open"
            and str(rep.get("question_id") or "") == target_qid
            and str(rep.get("issue_type") or rep.get("reason") or "other").lower() == target_itype
        ):
            ids_to_update.add(rid)

    mem_reports = _CPYQB_STATE.get("pyq_reports", [])
    mem_by_id = {
        str(r.get("report_id") or r.get("id") or ""): r
        for r in mem_reports
        if (r.get("report_id") or r.get("id"))
    }
    for rid in ids_to_update:
        doc_ref = db.collection("pyq_reports").document(rid)
        if doc_ref.get().exists:
            doc_ref.update(resolution_patch)
        else:
            doc_ref.set({**all_reports[rid], **resolution_patch})
        if rid in mem_by_id:
            mem_by_id[rid].update(resolution_patch)

    after_state = {**before_state, **resolution_patch}
    b_hash = _canonical_hash(before_state)
    a_hash = _canonical_hash(after_state)
    if audit_writer is not None:
        audit_writer(
            "RESOLVE_PYQ_REPORT",
            f"Report {report_id} -> {canonical_resolution} (status={stored_status})",
            actor=actor,
            target=report_id,
            reason=admin_note or None,
            before_hash=b_hash,
            after_hash=a_hash,
            request_id=request_id,
        )

    result: Dict[str, Any] = {
        "status": stored_status,
        "message": f"Report {stored_status}",
        "report_id": report_id,
        "before_hash": b_hash,
        "after_hash": a_hash,
        **resolution_patch,
    }
    if corrected_question is not None:
        result["corrected_question"] = corrected_question
    return result


# ─── Task 5.4: Source-Paper PDF Documents ────────────────────────────────────


def _sanitize_pdf_filename(filename: Optional[str]) -> str:
    base = os.path.basename(str(filename or "paper.pdf")).strip()
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", base).strip("._")
    if not cleaned:
        return "paper.pdf"
    if not cleaned.lower().endswith(".pdf"):
        cleaned = f"{cleaned}.pdf"
    return cleaned


async def upload_pyq_pdf_document(
    db: Any,
    *,
    file: UploadFile,
    exam: str = "jee_main",
    year: int = 2024,
    shift: str = "",
    source_ref: str = "",
    actor: str = "superadmin",
    request_id: Optional[str] = None,
    audit_writer: Any = None,
) -> Dict[str, Any]:
    """Validate extension, %PDF magic bytes & 25 MB cap BEFORE writing any bytes to disk."""
    raw_name = (file.filename or "").strip()
    if not raw_name.lower().endswith(".pdf"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Only PDF files (.pdf extension) are accepted.",
        )

    try:
        canon_exam, exam_id = normalize_cms_exam(exam)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc
    if year < 1970 or year > 2100:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="year must be between 1970 and 2100",
        )

    # Read streamed chunks in memory; validate magic header on first chunk & size cap pre-write
    buf = bytearray()
    header_checked = False
    while True:
        chunk = await file.read(PYQ_PDF_CHUNK_BYTES)
        if not chunk:
            break
        if not header_checked:
            header_checked = True
            if not bytes(chunk[:4]).startswith(b"%PDF"):
                raise HTTPException(
                    status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                    detail="Invalid PDF file: missing %PDF magic bytes.",
                )
        buf.extend(chunk)
        if len(buf) > PYQ_PDF_MAX_BYTES:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail="PDF exceeds maximum size limit of 25 MB.",
            )

    if not header_checked or len(buf) < 4:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Uploaded PDF file is empty.",
        )

    content = bytes(buf)
    sha256_hex = hashlib.sha256(content).hexdigest()
    doc_id = f"pyqdoc_{uuid.uuid4().hex[:8]}"
    safe_name = _sanitize_pdf_filename(raw_name)
    stored_filename = f"{doc_id}_{safe_name}"

    os.makedirs(PYQ_DOCUMENTS_DIR, exist_ok=True)
    target_path = os.path.join(PYQ_DOCUMENTS_DIR, stored_filename)
    tmp_fd, tmp_path = tempfile.mkstemp(
        dir=PYQ_DOCUMENTS_DIR,
        prefix=".pyqdoc_",
        suffix=".tmp",
    )
    try:
        with os.fdopen(tmp_fd, "wb") as tmp_fp:
            tmp_fp.write(content)
            tmp_fp.flush()
            os.fsync(tmp_fp.fileno())
        os.replace(tmp_path, target_path)
    except Exception:
        if os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise

    now_iso = datetime.now(timezone.utc).isoformat()
    clean_shift = str(shift or "").strip()
    meta: Dict[str, Any] = {
        "document_id": doc_id,
        "exam": canon_exam,
        "examId": exam_id,
        "year": int(year),
        "shift": clean_shift or None,
        "original_name": safe_name,
        "filename": stored_filename,
        "size": len(content),
        "size_bytes": len(content),
        "sha256": sha256_hex,
        "sourceRef": (source_ref or "").strip() or f"Uploaded by SuperAdmin ({safe_name})",
        "uploaded_at": now_iso,
        "uploaded_by": actor,
        "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official.",
    }
    db.collection("pyq_documents").document(doc_id).set(meta)

    b_hash = _canonical_hash(None)
    a_hash = _canonical_hash(meta)
    if audit_writer is not None:
        audit_writer(
            "UPLOAD_PYQ_DOC",
            f"Uploaded {safe_name} ({exam_id} {year}, {len(content)} bytes, sha256={sha256_hex[:12]})",
            actor=actor,
            target=doc_id,
            before_hash=b_hash,
            after_hash=a_hash,
            request_id=request_id,
        )

    return {
        "status": True,
        "message": "PYQ paper stored as source reference",
        "document": meta,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


def list_pyq_documents_meta(
    db: Any,
    *,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """List uploaded PYQ source paper metadata sorted newest first without file streaming."""
    docs = [dict(d.to_dict() or {}) for d in db.collection("pyq_documents").stream()]
    docs.sort(key=lambda d: str(d.get("uploaded_at") or ""), reverse=True)
    total = len(docs)
    page_items = docs[offset : offset + limit]
    return {
        "status": True,
        "totalCount": total,
        "total": total,
        "limit": limit,
        "offset": offset,
        "items": page_items,
        "documents": page_items,
    }
