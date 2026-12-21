"""SuperAdmin User Directory & Account Governance Service.

Phase 04 Task 4.1:
- Unified paginated directory across `parents` and `children` (`GET /api/superadmin/users`).
- Search (`q` across name/email/username), `role` (`parent|student|all`), `plan` (`free|premium|all`),
  sorted `created_at desc`, bounded by `limit` (default 50, max 200) and `offset`.
- Strict output allow-list so password hashes, OTP fields, and session tokens never leave the API.
- Uses Firestore `.order_by().offset().limit()` directly on single-role unfiltered queries and
  mirrors the same contract on the in-memory Firestore fallback.
"""

import hashlib
import json
from datetime import datetime, timedelta, timezone
from typing import Any, Callable, Dict, List, Optional, Tuple

from fastapi import HTTPException


def _iso_str(value: Any) -> str:
    """Normalize datetime / sentinel / string timestamps to ISO-8601 string."""
    if value is None:
        return ""
    if hasattr(value, "isoformat"):
        try:
            return value.isoformat()
        except Exception:
            return str(value)
    return str(value)


def _extract_exam(cdata: Dict[str, Any], selection: Optional[Dict[str, Any]]) -> str:
    """Resolve primary exam label from exam_selections or child profile."""
    if selection:
        if selection.get("exam_type"):
            return str(selection["exam_type"])
        exam_types = selection.get("exam_types")
        if isinstance(exam_types, list) and exam_types:
            return str(exam_types[0])
    for key in ("exam", "target_exam", "exam_type"):
        if cdata.get(key):
            return str(cdata[key])
    exam_types = cdata.get("exam_types")
    if isinstance(exam_types, list) and exam_types:
        return str(exam_types[0])
    return "JEE_MAIN"


def _resolve_plan_and_status(
    parent_data: Dict[str, Any],
    sub_data: Dict[str, Any],
) -> Tuple[str, str, str, str]:
    """Return `(normalized_plan, subscription_status, plan_id, plan_name)`.

    Normalized `plan` is strictly `'free'` or `'premium'`.
    """
    sub_status = str(sub_data.get("status") or "").strip().lower()
    sub_plan_id = str(sub_data.get("plan_id") or "").strip().lower()
    parent_sub_status = str(parent_data.get("subscription_status") or "").strip().lower()
    parent_plan = str(parent_data.get("plan") or "").strip().lower()

    if sub_data:
        if sub_status == "active" and sub_plan_id not in ("", "free"):
            return (
                "premium",
                sub_status,
                sub_data.get("plan_id", "premium"),
                sub_data.get("plan_name", "Premium Plan"),
            )
        if sub_status in ("cancelled", "canceled", "expired"):
            return (
                "free",
                sub_status,
                "free",
                sub_data.get("plan_name", "Free Plan"),
            )

    if parent_sub_status in ("active", "premium") or parent_plan == "premium":
        return (
            "premium",
            parent_sub_status or "active",
            sub_data.get("plan_id") or parent_data.get("plan_id") or "premium",
            sub_data.get("plan_name") or "Premium Plan",
        )

    effective_status = sub_status or parent_sub_status or "free"
    return ("free", effective_status, "free", sub_data.get("plan_name") or "Free Plan")


def _matches_search(item: Dict[str, Any], needle: str) -> bool:
    """Substring match strictly over `name`, `email`, and `username` (case-insensitive)."""
    for field in ("name", "email", "username"):
        val = item.get(field)
        if isinstance(val, str) and needle in val.lower():
            return True
    return False


def _collection_count(col_ref: Any) -> int:
    """Count documents in a collection, using Firestore `.count()` if available."""
    try:
        agg_query = col_ref.count()
        agg_result = agg_query.get()
        if agg_result and hasattr(agg_result[0][0], "value"):
            return int(agg_result[0][0].value)
    except Exception:
        pass
    return sum(1 for _ in col_ref.stream())


def _safe_ordered_stream(col_ref: Any, offset: Optional[int] = None, limit: Optional[int] = None):
    """Stream collection ordered by `created_at desc`, using `.offset()`/`.limit()` when given."""
    query = col_ref.order_by("created_at", direction="DESCENDING")
    if offset is not None and offset > 0:
        query = query.offset(offset)
    if limit is not None:
        query = query.limit(limit)
    return list(query.stream())


def list_directory(
    db: Any,
    *,
    q: Optional[str] = None,
    role: str = "all",
    plan: str = "all",
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """Query parents and/or students with search, role/plan filters, and bounded pagination."""
    search_needle = (q or "").strip().lower()
    role_filter = (role or "all").strip().lower()
    plan_filter = (plan or "all").strip().lower()

    subs_by_parent: Dict[str, Dict[str, Any]] = {
        doc.id: (doc.to_dict() or {}) for doc in db.collection("subscriptions").stream()
    }
    selections_by_child: Dict[str, Dict[str, Any]] = {
        doc.id: (doc.to_dict() or {}) for doc in db.collection("exam_selections").stream()
    }

    parents_col = db.collection("parents")
    children_col = db.collection("children")

    # Fast single-role Firestore pushdown path when no search or derived plan filter is needed.
    direct_single_role = (
        role_filter in ("parent", "student")
        and not search_needle
        and plan_filter == "all"
    )

    if direct_single_role and role_filter == "parent":
        total = _collection_count(parents_col)
        parent_docs = _safe_ordered_stream(parents_col, offset=offset, limit=limit)
        parent_ids = {
            (d.to_dict() or {}).get("parent_id", d.id) for d in parent_docs
        }
        all_child_docs = _safe_ordered_stream(children_col)
    elif direct_single_role and role_filter == "student":
        total = _collection_count(children_col)
        child_docs = _safe_ordered_stream(children_col, offset=offset, limit=limit)
        all_parent_docs = _safe_ordered_stream(parents_col)
        parent_docs = all_parent_docs
    else:
        parent_docs = _safe_ordered_stream(parents_col)
        all_child_docs = _safe_ordered_stream(children_col)

    parents_raw_by_id: Dict[str, Dict[str, Any]] = {}
    children_by_parent: Dict[str, List[Dict[str, str]]] = {}

    if not (direct_single_role and role_filter == "student"):
        for cdoc in all_child_docs:
            cdata = cdoc.to_dict() or {}
            cid = str(cdata.get("child_id") or cdoc.id)
            pid = str(cdata.get("parent_id") or "")
            if direct_single_role and role_filter == "parent" and pid not in parent_ids:
                continue
            children_by_parent.setdefault(pid, []).append(
                {
                    "child_id": cid,
                    "name": str(cdata.get("name") or "Student"),
                    "exam": _extract_exam(cdata, selections_by_child.get(cid)),
                }
            )
        child_docs = all_child_docs
    else:
        for pdoc in parent_docs:
            pdata = pdoc.to_dict() or {}
            pid = str(pdata.get("parent_id") or pdoc.id)
            parents_raw_by_id[pid] = pdata

    parent_items: List[Dict[str, Any]] = []
    legacy_parents: List[Dict[str, Any]] = []
    if role_filter in ("parent", "all"):
        for pdoc in parent_docs:
            pdata = pdoc.to_dict() or {}
            pid = str(pdata.get("parent_id") or pdoc.id)
            parents_raw_by_id[pid] = pdata
            sub = subs_by_parent.get(pid, {})
            norm_plan, sub_status, plan_id, plan_name = _resolve_plan_and_status(pdata, sub)
            created_at = _iso_str(pdata.get("created_at"))
            last_active_at = _iso_str(
                pdata.get("last_active_at") or pdata.get("updated_at") or pdata.get("created_at")
            )
            item: Dict[str, Any] = {
                "user_id": pid,
                "role": "parent",
                "name": str(pdata.get("name") or "Parent"),
                "email": str(pdata.get("email") or ""),
                "plan": norm_plan,
                "subscription_status": sub_status,
                "children": children_by_parent.get(pid, []),
                "last_active_at": last_active_at,
                "created_at": created_at,
            }
            if pdata.get("username"):
                item["username"] = str(pdata["username"])

            if search_needle and not _matches_search(item, search_needle):
                continue
            if plan_filter != "all" and norm_plan != plan_filter:
                continue

            parent_items.append(item)
            legacy_parents.append(
                {
                    "parent_id": pid,
                    "name": item["name"],
                    "email": item["email"],
                    "phone": str(pdata.get("phone") or ""),
                    "language": str(pdata.get("language") or "en"),
                    "plan_id": plan_id,
                    "plan_name": plan_name,
                    "subscription_status": sub_status,
                    "created_at": created_at,
                }
            )
    else:
        for pdoc in parent_docs:
            pdata = pdoc.to_dict() or {}
            pid = str(pdata.get("parent_id") or pdoc.id)
            parents_raw_by_id[pid] = pdata

    student_items: List[Dict[str, Any]] = []
    legacy_students: List[Dict[str, Any]] = []
    if role_filter in ("student", "all"):
        gam_by_child: Dict[str, Dict[str, Any]] = {
            doc.id: (doc.to_dict() or {})
            for doc in db.collection("hermes_gamification").stream()
        }
        for cdoc in child_docs:
            cdata = cdoc.to_dict() or {}
            cid = str(cdata.get("child_id") or cdoc.id)
            pid = str(cdata.get("parent_id") or "")
            pdata = parents_raw_by_id.get(pid, {})
            sub = subs_by_parent.get(pid, {})
            norm_plan, sub_status, _, _ = _resolve_plan_and_status(pdata, sub)
            # Allow student-level override only if explicitly flagged and no parent mismatch
            if norm_plan == "free" and str(cdata.get("plan") or "").lower() == "premium":
                norm_plan = "premium"

            created_at = _iso_str(cdata.get("created_at"))
            last_active_at = _iso_str(
                cdata.get("last_active_at") or cdata.get("updated_at") or cdata.get("created_at")
            )
            item: Dict[str, Any] = {
                "user_id": cid,
                "role": "student",
                "name": str(cdata.get("name") or "Student"),
                "username": str(cdata.get("username") or ""),
                "plan": norm_plan,
                "subscription_status": sub_status,
                "last_active_at": last_active_at,
                "created_at": created_at,
            }
            if cdata.get("email"):
                item["email"] = str(cdata["email"])

            if search_needle and not _matches_search(item, search_needle):
                continue
            if plan_filter != "all" and norm_plan != plan_filter:
                continue

            sel = selections_by_child.get(cid, {})
            gam = gam_by_child.get(cid, {})
            exam_types = sel.get("exam_types") or (
                [sel["exam_type"]] if sel.get("exam_type") else [_extract_exam(cdata, sel)]
            )
            student_items.append(item)
            legacy_students.append(
                {
                    "child_id": cid,
                    "parent_id": pid,
                    "name": item["name"],
                    "username": item["username"],
                    "grade": cdata.get("grade", 12),
                    "age": cdata.get("age", 17),
                    "exam_scope": exam_types,
                    "completion_pct": gam.get("completion_pct", 0.0),
                    "counts": gam.get("counts", {"UNTOUCHED": 0, "LEARNING": 0, "MASTERED": 0}),
                    "locked_topics": gam.get("locked_topics", []),
                    "xp": gam.get("xp", 0),
                    "streak_days": gam.get("streak_days", 0),
                    "badges": gam.get("badges", []),
                    "weekly_league_points": gam.get("weekly_league_points", 0),
                }
            )

    if direct_single_role:
        items = parent_items if role_filter == "parent" else student_items
        # total already computed via collection count above
        total_parents = total if role_filter == "parent" else 0
        total_students = total if role_filter == "student" else 0
        parents_slice = legacy_parents if role_filter == "parent" else []
        students_slice = legacy_students if role_filter == "student" else []
    else:
        combined = parent_items + student_items
        combined.sort(
            key=lambda row: (row["created_at"] != "", row["created_at"]),
            reverse=True,
        )
        total = len(combined)
        items = combined[offset : offset + limit]
        total_parents = len(legacy_parents)
        total_students = len(legacy_students)
        parents_slice = legacy_parents[offset : offset + limit]
        students_slice = legacy_students[offset : offset + limit]

    return {
        "status": True,
        "items": items,
        "total": total,
        "limit": limit,
        "offset": offset,
        # Backward-compatible fields retained for existing callers/tests until Phase 09:
        "total_parents": total_parents,
        "total_students": total_students,
        "parents": parents_slice,
        "students": students_slice,
        "parents_page": {
            "items": parents_slice,
            "total": total_parents,
            "limit": limit,
            "offset": offset,
        },
        "students_page": {
            "items": students_slice,
            "total": total_students,
            "limit": limit,
            "offset": offset,
        },
    }


ACTION_ROLE_MAP: Dict[str, str] = {
    "grant_premium": "parent",
    "revoke_premium": "parent",
    "unlock_concept_wall": "student",
    "trigger_concept_wall": "student",
    "award_xp": "student",
    "reset_chat_cap": "student",
}

IDEMPOTENCY_COLLECTION = "superadmin_action_idempotency"


def _canonical_hash(payload: Any) -> str:
    """Deterministic SHA-256 hex digest of canonical JSON state for audit hashes."""
    encoded = json.dumps(payload, sort_keys=True, default=str, separators=(",", ":"))
    return hashlib.sha256(encoded.encode("utf-8")).hexdigest()


def _validate_target_and_role(
    db: Any,
    action: str,
    target_id: str,
    requested_role: Optional[str],
) -> Tuple[str, Dict[str, Any]]:
    """Validate action support, expected role match, and target document existence."""
    if action not in ACTION_ROLE_MAP:
        raise HTTPException(
            status_code=422,
            detail=f"Unsupported action: {action}",
        )

    expected_role = ACTION_ROLE_MAP[action]
    if requested_role is not None:
        norm_req = requested_role.strip().lower()
        if norm_req not in ("parent", "student"):
            raise HTTPException(
                status_code=422,
                detail=f"Unsupported target_role: {requested_role}",
            )
        if norm_req != expected_role:
            raise HTTPException(
                status_code=422,
                detail=f"Action '{action}' requires target_role='{expected_role}', got '{requested_role}'",
            )

    parent_snap = db.collection("parents").document(target_id).get()
    child_snap = db.collection("children").document(target_id).get()

    if expected_role == "parent":
        if parent_snap.exists:
            return "parent", dict(parent_snap.to_dict() or {})
        if child_snap.exists:
            raise HTTPException(
                status_code=422,
                detail=f"Target '{target_id}' is a student, but '{action}' requires a parent",
            )
        raise HTTPException(status_code=404, detail=f"Parent target not found: {target_id}")

    if child_snap.exists:
        return "student", dict(child_snap.to_dict() or {})
    if parent_snap.exists:
        raise HTTPException(
            status_code=422,
            detail=f"Target '{target_id}' is a parent, but '{action}' requires a student",
        )
    raise HTTPException(status_code=404, detail=f"Student target not found: {target_id}")


def execute_user_action(
    db: Any,
    *,
    action: str,
    target_id: str,
    target_role: Optional[str] = None,
    reason: Optional[str] = None,
    amount: Optional[int] = None,
    days: Optional[int] = None,
    topic_id: Optional[str] = None,
    value: Optional[Any] = None,
    idempotency_key: Optional[str] = None,
    actor: str = "superadmin",
    request_id: Optional[str] = None,
    audit_writer: Optional[Callable[..., None]] = None,
) -> Dict[str, Any]:
    """Execute an audited SuperAdmin action with strict role/target validation & idempotency."""
    act = (action or "").strip().lower()
    tid = (target_id or "").strip()
    if not tid:
        raise HTTPException(status_code=422, detail="target_id is required")

    effective_role, target_doc = _validate_target_and_role(db, act, tid, target_role)
    now_dt = datetime.now(timezone.utc)
    now_iso = now_dt.isoformat()

    # Check idempotency ledger BEFORE any write when Idempotency-Key header is provided
    idem_trimmed = (idempotency_key or "").strip()
    idem_doc_ref = None
    if idem_trimmed:
        idem_doc_id = hashlib.sha256(
            f"{act}:{tid}:{idem_trimmed}".encode("utf-8")
        ).hexdigest()
        idem_doc_ref = db.collection(IDEMPOTENCY_COLLECTION).document(idem_doc_id)
        existing_idem = idem_doc_ref.get()
        if existing_idem.exists:
            stored = existing_idem.to_dict() or {}
            payload = stored.get("response_payload")
            if isinstance(payload, dict):
                return dict(payload)

    def _emit_audit(
        detail: str,
        before_state: Any,
        after_state: Any,
    ) -> Tuple[str, str]:
        b_hash = _canonical_hash(before_state)
        a_hash = _canonical_hash(after_state)
        if audit_writer is not None:
            audit_writer(
                act.upper(),
                detail,
                actor=actor,
                target=tid,
                target_role=effective_role,
                reason=(reason or "").strip() or None,
                before_hash=b_hash,
                after_hash=a_hash,
                request_id=request_id,
            )
        return b_hash, a_hash

    response: Dict[str, Any]

    if act == "grant_premium":
        raw_days = days if days is not None else value
        if raw_days is None:
            grant_days = 30
        else:
            if isinstance(raw_days, bool) or not isinstance(raw_days, int):
                try:
                    grant_days = int(raw_days)
                except (TypeError, ValueError):
                    raise HTTPException(status_code=422, detail="days must be an integer >= 1")
            else:
                grant_days = raw_days
            if grant_days < 1 or grant_days > 3650:
                raise HTTPException(status_code=422, detail="days must be between 1 and 3650")

        sub_ref = db.collection("subscriptions").document(tid)
        sub_snap = sub_ref.get()
        before_state = {
            "parent": {
                "subscription_status": target_doc.get("subscription_status", "free"),
                "plan": target_doc.get("plan", "free"),
                "premium_until": target_doc.get("premium_until"),
            },
            "subscription": sub_snap.to_dict() if sub_snap.exists else None,
        }

        end_iso = (now_dt + timedelta(days=grant_days)).isoformat()
        plan_id = "premium_monthly" if grant_days <= 31 else "premium_yearly"
        plan_name = (
            "Premium Monthly (Admin Granted)"
            if plan_id == "premium_monthly"
            else "Premium Yearly (Admin Granted)"
        )
        parent_update = {
            "subscription_status": "active",
            "plan": "premium",
            "plan_id": plan_id,
            "premium_until": end_iso,
            "updated_at": now_iso,
        }
        sub_record = {
            "subscription_id": f"sub_{tid}_admin",
            "parent_id": tid,
            "plan_id": plan_id,
            "plan_name": plan_name,
            "status": "active",
            "start_date": now_iso,
            "end_date": end_iso,
            "auto_renew": False,
            "amount_paid": 0,
            "currency": "INR",
            "source": "manual_grant",
            "granted_by": actor,
            "reason": (reason or "").strip() or None,
            "updated_at": now_iso,
        }
        db.collection("parents").document(tid).set(parent_update, merge=True)
        sub_ref.set(sub_record)

        after_state = {
            "parent": {
                "subscription_status": "active",
                "plan": "premium",
                "premium_until": end_iso,
            },
            "subscription": sub_record,
        }
        b_hash, a_hash = _emit_audit(
            f"Granted Premium ({grant_days}d) to parent {tid}",
            before_state,
            after_state,
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "days": grant_days,
            "premium_until": end_iso,
            "plan": "premium",
            "subscription_status": "active",
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Premium granted for {grant_days} days to {tid}",
        }

    elif act == "revoke_premium":
        sub_ref = db.collection("subscriptions").document(tid)
        sub_snap = sub_ref.get()
        before_state = {
            "parent": {
                "subscription_status": target_doc.get("subscription_status", "free"),
                "plan": target_doc.get("plan", "free"),
                "premium_until": target_doc.get("premium_until"),
            },
            "subscription": sub_snap.to_dict() if sub_snap.exists else None,
        }

        parent_update = {
            "subscription_status": "free",
            "plan": "free",
            "plan_id": "free",
            "premium_until": None,
            "updated_at": now_iso,
        }
        sub_record = {
            "subscription_id": f"sub_{tid}_revoked",
            "parent_id": tid,
            "plan_id": "free",
            "plan_name": "Free Plan",
            "status": "cancelled",
            "start_date": now_iso,
            "end_date": now_iso,
            "auto_renew": False,
            "amount_paid": 0,
            "currency": "INR",
            "source": "manual_grant",
            "revoked_by": actor,
            "reason": (reason or "").strip() or None,
            "updated_at": now_iso,
        }
        db.collection("parents").document(tid).set(parent_update, merge=True)
        sub_ref.set(sub_record)

        after_state = {
            "parent": {
                "subscription_status": "free",
                "plan": "free",
                "premium_until": None,
            },
            "subscription": sub_record,
        }
        b_hash, a_hash = _emit_audit(
            f"Revoked Premium subscription for parent {tid}",
            before_state,
            after_state,
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "plan": "free",
            "subscription_status": "free",
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Subscription downgraded to Free for {tid}",
        }

    elif act == "unlock_concept_wall":
        if not (reason or "").strip():
            raise HTTPException(
                status_code=422,
                detail="reason is required for unlock_concept_wall",
            )
        from services.micro_topic_service import MicroTopicService

        topic_svc = MicroTopicService()
        states_ref = db.collection("micro_states").document(tid).collection("topics")
        before_locked = sorted(
            doc.id for doc in states_ref.where("wall_locked", "==", True).stream()
        )
        mt_override = topic_id or (str(value) if value is not None else None)
        cleared_ids = topic_svc.force_unlock_wall(tid, micro_topic_id=mt_override)
        after_locked = sorted(
            doc.id for doc in states_ref.where("wall_locked", "==", True).stream()
        )
        b_hash, a_hash = _emit_audit(
            f"Unlocked Concept Walls {cleared_ids} for student {tid}",
            {"locked_topics": before_locked},
            {"locked_topics": after_locked, "cleared_topics": cleared_ids},
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "cleared_topics": cleared_ids,
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Cleared {len(cleared_ids)} Concept Wall(s) for {tid}",
        }

    elif act == "trigger_concept_wall":
        if not (reason or "").strip():
            raise HTTPException(
                status_code=422,
                detail="reason is required for trigger_concept_wall",
            )
        from services.micro_topic_service import MicroTopicService

        topic_svc = MicroTopicService()
        states_ref = db.collection("micro_states").document(tid).collection("topics")
        before_locked = sorted(
            doc.id for doc in states_ref.where("wall_locked", "==", True).stream()
        )
        mt_override = topic_id or (str(value) if value is not None else None)
        locked_topic_id = topic_svc.force_lock_wall(tid, micro_topic_id=mt_override)
        after_locked = sorted(
            doc.id for doc in states_ref.where("wall_locked", "==", True).stream()
        )
        b_hash, a_hash = _emit_audit(
            f"Locked Concept Wall on {locked_topic_id} for student {tid}",
            {"locked_topics": before_locked},
            {"locked_topics": after_locked},
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "topic_id": locked_topic_id,
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Concept Wall locked on {locked_topic_id} for {tid}",
        }

    elif act == "award_xp":
        raw_amount = amount if amount is not None else value
        if raw_amount is None or isinstance(raw_amount, bool):
            raise HTTPException(
                status_code=422,
                detail="amount (integer 1..10000) is required for award_xp",
            )
        try:
            pts = int(raw_amount)
        except (TypeError, ValueError):
            raise HTTPException(
                status_code=422,
                detail="amount must be an integer between 1 and 10000",
            )
        if pts < 1 or pts > 10000:
            raise HTTPException(
                status_code=422,
                detail="amount must be between 1 and 10000",
            )

        from services.hermes_gamification_service import HermesGamificationService
        from services.rfc_notebook_assignment_service import _ECOSYSTEM_STATE

        gam_svc = HermesGamificationService()
        before_state = {"xp": int(gam_svc.get_state(tid).get("xp", 0))}
        result = gam_svc.award_admin_xp(tid, pts)
        _ECOSYSTEM_STATE["weekly_points"][tid] = (
            _ECOSYSTEM_STATE["weekly_points"].get(tid, 640) + pts
        )
        after_state = {"xp": int(result["xp_total"])}

        b_hash, a_hash = _emit_audit(
            f"Awarded +{pts} XP to student {tid}",
            before_state,
            after_state,
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "xp_awarded": pts,
            "xp_total": result["xp_total"],
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Awarded +{pts} XP to {tid}",
        }

    elif act == "reset_chat_cap":
        from services.hermes_agent_service import USAGE_COLLECTION

        utc_today = now_dt.strftime("%Y-%m-%d")
        local_today = datetime.now().strftime("%Y-%m-%d")
        day_keys = list(dict.fromkeys([utc_today, local_today]))

        before_docs: Dict[str, Any] = {}
        after_docs: Dict[str, Any] = {}
        for day_str in day_keys:
            doc_id = f"{tid}_{day_str}"
            ref = db.collection(USAGE_COLLECTION).document(doc_id)
            snap = ref.get()
            before_docs[doc_id] = snap.to_dict() if snap.exists else {"chat_turns": 0}
            reset_payload = {
                "child_id": tid,
                "student_id": tid,
                "date": day_str,
                "chat_turns": 0,
                "features": {},
                "updated_at": now_iso,
            }
            ref.set(reset_payload)
            after_docs[doc_id] = reset_payload

        b_hash, a_hash = _emit_audit(
            f"Reset daily Hermes chat turns for student {tid}",
            before_docs,
            after_docs,
        )
        response = {
            "status": True,
            "action": act,
            "target_role": effective_role,
            "target_id": tid,
            "chat_turns": 0,
            "before_hash": b_hash,
            "after_hash": a_hash,
            "message": f"Daily chat turns reset to 0 for {tid}",
        }

    else:
        raise HTTPException(status_code=422, detail=f"Unsupported action: {action}")

    if idem_doc_ref is not None:
        idem_doc_ref.set(
            {
                "action": act,
                "target_id": tid,
                "idempotency_key": idem_trimmed,
                "response_payload": response,
                "created_at": now_iso,
            }
        )

    return response

