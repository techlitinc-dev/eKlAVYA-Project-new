"""
SuperAdmin Router (`Backend/routers/superadmin_router.py`)

Provides complete platform governance, live dataset CRUD, user/subscription management,
Concept Wall administration, assessment telemetry, and 1-click demo session seeding
backed by real Firestore collections and `Backend/data/pyq_and_colleges.json`.

Author: Mentor AI Team
Version: 1.0.0
"""

import bcrypt
import hashlib
import json
import logging
import os
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Literal, Optional

from fastapi import APIRouter, Body, Depends, File, Form, Header, HTTPException, Query, Request, Response, UploadFile, status
from pydantic import BaseModel, Field, EmailStr, ValidationError, model_validator

from middleware.auth_middleware import get_current_superadmin
from models.marks_sathee_models import CollegeCutoffUpsertRequest, FlashCardCreateCMS
from models.question_models import (
    CMSQuestionCreate,
    CMSQuestionUpdate,
    normalize_cms_exam,
    normalize_cms_subject,
    sanitize_cms_html,
    validate_and_sanitize_solution_html,
    validate_and_sanitize_statement_html,
    validate_nat_numeric,
)
from routers.marks_router import get_cpyqb_service, get_ecosystem_service
from routers.sathee_ai_router import get_ai_hub_service
from services import token_service
from services.cpyqb_ctg_service import _STATE as _CPYQB_STATE
from services.hermes_agent_service import SOUL_PROMPT
from services.micro_topic_service import MicroTopicService
from services import superadmin_monitoring_service as monitoring_service
from services import system_config_service
from services.rfc_notebook_assignment_service import _ECOSYSTEM_STATE
from services.superadmin_user_service import _canonical_hash
from utils.firebase_config import get_firestore_client

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/superadmin", tags=["SuperAdmin Portal"])

SUPERADMIN_EMAIL = os.getenv("SUPERADMIN_EMAIL", "admin@eklavya.ai").strip().lower()
DEV_DEFAULT_SUPERADMIN_HASH = "$2b$12$xaGSvIezWdLZjtmp5lXAGOrnr28mXIb00SkaA.4VFZe97VQ6URR26"


def verify_superadmin_credentials(email: str, password: str) -> bool:
    """
    Safely verify SuperAdmin email and password using bcrypt.
    Never logs plaintext passwords or password hashes.
    Never performs loose substring matching.

    Security rules:
    - In production (ENVIRONMENT=production):
        * SUPERADMIN_PASSWORD_HASH must be explicitly configured in the environment.
        * If missing, login fails securely.
        * The default dev fallback password (SuperAdmin123!) is strictly disabled.
        * Plaintext SUPERADMIN_PASSWORD fallback is strictly forbidden in production.
    - In non-production (development/testing):
        * Configured SUPERADMIN_PASSWORD_HASH takes precedence.
        * If unconfigured, the dev fallback hash is permitted for local developer convenience.
    """
    if not email or not password:
        return False
    allowed_emails = {os.getenv("SUPERADMIN_EMAIL", "admin@eklavya.ai").strip().lower()}
    extra_emails = os.getenv("SUPERADMIN_ALLOWED_EMAILS")
    if extra_emails:
        allowed_emails.update(e.strip().lower() for e in extra_emails.split(",") if e.strip())
    
    clean_email = email.strip().lower()
    if clean_email not in allowed_emails:
        return False

    is_production = os.getenv("ENVIRONMENT", "development").strip().lower() == "production"

    if is_production:
        stored_hash = os.getenv("SUPERADMIN_PASSWORD_HASH")
        if not stored_hash:
            logger.error("SECURITY ALERT: SUPERADMIN_PASSWORD_HASH is not set in production. SuperAdmin login rejected.")
            return False
        if stored_hash.strip() == DEV_DEFAULT_SUPERADMIN_HASH:
            logger.error("SECURITY ALERT: Default development password hash cannot be used in production. SuperAdmin login rejected.")
            return False
        try:
            return bcrypt.checkpw(password.encode("utf-8"), stored_hash.strip().encode("utf-8"))
        except Exception as e:
            logger.error(f"Error during SuperAdmin production credential verification: {e}")
            return False

    # Development / Testing environment
    try:
        plain_env = os.getenv("SUPERADMIN_PASSWORD")
        if plain_env and password == plain_env:
            return True
        stored_hash = os.getenv("SUPERADMIN_PASSWORD_HASH", DEV_DEFAULT_SUPERADMIN_HASH)
        return bcrypt.checkpw(password.encode("utf-8"), stored_hash.strip().encode("utf-8"))
    except Exception as e:
        logger.error(f"Error during SuperAdmin credential verification: {e}")
        return False

# VOLATILE: Process-global runtime state (GAP-026, GAP-053 / SA-TEL-03).
# `config` hydrates from Firestore `system_config/global` once at boot; `audit_logs` is a
# capped (100-item) process-local ring pre-seeded with `aud_01`. Overview/audit readers MUST
# read durable Firestore `audit_events` via `_load_audit_events()` rather than this slice.
_SUPERADMIN_STATE: Dict[str, Any] = {
    "config": {},
    "audit_logs": [
        {
            "id": "aud_01",
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "actor": "admin@eklavya.ai",
            "action": "SYSTEM_STARTUP",
            "detail": "SuperAdmin governance router initialized with real PYQ, NCERT & Syllabus datasets.",
        }
    ],
}


def _page(items: List[Dict[str, Any]], limit: int, offset: int) -> Dict[str, Any]:
    """GAP-042: bounded server pagination with stable totals."""
    return {
        "items": items[offset : offset + limit],
        "total": len(items),
        "limit": limit,
        "offset": offset,
    }


def _load_system_config() -> None:
    """GAP-026: hydrate the single runtime config authority from durable `system/config`."""
    try:
        db = get_firestore_client()
        _SUPERADMIN_STATE["config"] = system_config_service.hydrate_system_config(db=db)
        logger.info("System configuration loaded from durable storage.")
    except Exception as e:
        logger.warning(f"System config load skipped: {e}")


_load_system_config()


def _admin_actor(admin: Optional[Dict[str, Any]]) -> str:
    """Verified actor identity for audit records (never a placeholder)."""
    if not admin:
        return "system"
    return str(admin.get("email") or admin.get("admin_id") or "superadmin")


def _log_audit(
    action: str,
    detail: str,
    actor: Optional[str] = None,
    outcome: str = "success",
    *,
    target: Optional[str] = None,
    target_role: Optional[str] = None,
    reason: Optional[str] = None,
    before_hash: Optional[str] = None,
    after_hash: Optional[str] = None,
    request_id: Optional[str] = None,
) -> None:
    """Record an audit event (GAP-053 / H-4).

    Every event is written to the durable `audit_events` collection
    (best-effort — audit failure never blocks the mutation) and kept in a
    small in-memory cache for the recent-logs view. The actor must be the
    verified identity supplied by the caller; when omitted it is recorded as
    "system", never a default persona.
    """
    entry: Dict[str, Any] = {
        "id": f"aud_{uuid.uuid4().hex[:8]}",
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "actor": actor or "system",
        "action": action,
        "detail": detail,
        "outcome": outcome,
    }
    if target is not None:
        entry["target"] = target
    if target_role is not None:
        entry["target_role"] = target_role
    if reason is not None:
        entry["reason"] = reason
    if before_hash is not None:
        entry["before_hash"] = before_hash
    if after_hash is not None:
        entry["after_hash"] = after_hash
    if request_id is not None:
        entry["request_id"] = request_id

    _SUPERADMIN_STATE["audit_logs"].insert(0, entry)
    del _SUPERADMIN_STATE["audit_logs"][100:]
    try:
        db = get_firestore_client()
        db.collection("audit_events").add(dict(entry))
    except Exception as e:
        logger.warning(f"Audit persistence failed for {action}: {e}")


def _load_audit_events(limit: Optional[int] = 200, offset: int = 0) -> List[Dict[str, Any]]:
    """Authoritative audit view: durable server events, newest first."""
    events: List[Dict[str, Any]] = []
    try:
        db = get_firestore_client()
        for doc in db.collection("audit_events").stream():
            data = doc.to_dict() or {}
            data.setdefault("event_id", doc.id)
            events.append(data)
    except Exception as e:
        logger.warning(f"Audit load failed: {e}")
    if not events:
        # Storage unavailable — the in-memory cache is a fallback, labeled as
        # such so it is never mistaken for the durable record.
        fallback = [dict(e, storage="memory_fallback") for e in _SUPERADMIN_STATE["audit_logs"]]
        return fallback[offset : offset + limit] if limit is not None else fallback[offset:]
    events.sort(key=lambda e: e.get("timestamp", ""), reverse=True)
    return events[offset : offset + limit] if limit is not None else events[offset:]


def _load_paginated_audit_logs(*, limit: int = 100, offset: int = 0) -> Dict[str, Any]:
    all_events = _load_audit_events(limit=None, offset=0)
    return {
        "items": all_events[offset : offset + limit],
        "total": len(all_events),
        "limit": limit,
        "offset": offset,
    }


def _probe_system_health() -> Dict[str, Any]:
    """GAP-028: measure real dependency states — no hardcoded health claims.

    Values are `ok` / `degraded` / `unknown` / `not_configured`; components
    without a probe report `unknown` rather than "operational".
    """
    from utils.firebase_config import is_using_real_firestore

    health: Dict[str, Any] = {
        "fastapi_backend": "ok",
        "storage_backend": "unknown",
        "firestore_db": "unknown",
        "gemini_ai_engine": "unknown",
        "sse_streaming_hub": "unknown",
        "nta_cbt_engine": "unknown",
    }
    try:
        db = get_firestore_client()
        db.collection("parents").document("__health_probe__").get()
        health["firestore_db"] = "ok"
    except Exception as e:
        logger.warning(f"Firestore health probe failed: {e}")
        health["firestore_db"] = "degraded"
    health["storage_backend"] = "cloud_firestore" if is_using_real_firestore() else "memory_fallback"
    health["gemini_ai_engine"] = (
        "configured" if os.getenv("GOOGLE_API_KEY") else "not_configured"
    )
    return health


def _sync_secondary_dataset_caches(cpyqb: Any = None) -> None:
    svc = cpyqb or get_cpyqb_service()
    get_ecosystem_service().reload_dataset()
    ai_svc = get_ai_hub_service()
    ai_svc.dataset = svc.get_dataset()
    ai_svc.colleges = ai_svc.dataset.get("colleges", [])


def _save_pyq_dataset(dataset: Dict[str, Any]) -> None:
    """Persist dataset exclusively through CPYQBAndCTGService and refresh dependent caches."""
    cpyqb = get_cpyqb_service()
    cpyqb.save_dataset(dataset)
    _sync_secondary_dataset_caches(cpyqb)


def _register_active_session_token(db, token: str, user_id: str, role: str) -> None:
    """Persist token hash in Firestore `sessions` collection so `is_token_revoked` returns False."""
    token_hash = hashlib.sha256(token.encode()).hexdigest()
    now_iso = datetime.now(timezone.utc).isoformat()
    db.collection("sessions").document(token_hash[:32]).set(
        {
            "session_id": token_hash[:32],
            "user_id": user_id,
            "parent_id": user_id if role != "student" else None,
            "student_id": user_id if role == "student" else None,
            "role": role,
            "token_hash": token_hash,
            "revoked": False,
            "created_at": now_iso,
            "expires_at": (datetime.now(timezone.utc) + timedelta(days=7)).isoformat(),
        }
    )


# ─── Request Models ──────────────────────────────────────────────────────────

class SuperAdminLoginRequest(BaseModel):
    email: EmailStr = Field(..., description="SuperAdmin email address")
    password: str = Field(..., description="SuperAdmin password")


class DemoSessionRequest(BaseModel):
    role: str = Field(default="student", description="student | parent | superadmin")


class UserAdminActionRequest(BaseModel):
    action: str = Field(
        ...,
        description="grant_premium | revoke_premium | unlock_concept_wall | trigger_concept_wall | award_xp | reset_chat_cap",
    )
    target_id: str = Field(..., description="parent_id or child_id")
    target_role: Optional[str] = Field(
        default=None,
        description="parent | student (strictly verified against action and target record)",
    )
    reason: Optional[str] = Field(default=None, max_length=500)
    amount: Optional[int] = Field(default=None)
    days: Optional[int] = Field(default=None)
    topic_id: Optional[str] = Field(default=None)
    value: Optional[Any] = None


class PYQQuestionUpsertRequest(BaseModel):
    id: Optional[str] = None
    examId: str = "jee_main"
    exam: str = "JEE Main"
    subjectId: str = "physics"
    subject: str = "Physics"
    chapterId: str = "rotational_motion"
    chapter: str = "Rotational Motion"
    topicId: str = "moment_of_inertia"
    topic: str = "Moment of Inertia & Rolling Motion"
    year: int = Field(default=2025, ge=1970, le=2100)
    shift: str = "24 Jan Shift 1"
    type: str = "MCQ"
    difficulty: Literal["easy", "medium", "hard"] = "medium"
    revisionZone: str = "high_yield"
    ncertPages: str = "Class 11, pp. 164-170"
    statementHtml: str
    options: List[Dict[str, str]] = Field(default_factory=list)
    correctOption: Optional[str] = "A"
    numericalAnswer: Optional[float] = None
    numericalTolerance: float = 0.1
    contentType: str = Field(default="practice", description="official | memory_based | practice")
    sourceRef: Optional[str] = None
    published: bool = True
    correctMarks: int = 4
    negativeMarks: int = -1
    solutionHtml: str = ""
    commonMistakeType: str = "conceptual"

    @model_validator(mode="before")
    @classmethod
    def _normalize_aliases(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        d = dict(data)
        alias_map = (
            ("statement_html", "statementHtml"),
            ("solution_html", "solutionHtml"),
            ("correct_option", "correctOption"),
            ("correct_numeric", "numericalAnswer"),
            ("source_ref", "sourceRef"),
        )
        for src_k, dst_k in alias_map:
            if dst_k not in d and src_k in d:
                d[dst_k] = d[src_k]
        if isinstance(d.get("type"), str):
            d["type"] = d["type"].strip().upper()
        if isinstance(d.get("difficulty"), str):
            d["difficulty"] = d["difficulty"].strip().lower()
        return d

    @model_validator(mode="after")
    def _enforce_storage_contract(self) -> "PYQQuestionUpsertRequest":
        # Validate canonical exam and subject enums
        has_exam_explicit = "exam" in self.model_fields_set and bool(str(self.exam or "").strip())
        canon_exam, exam_id = normalize_cms_exam(
            exam=self.exam if has_exam_explicit else None,
            exam_id=self.examId,
        )
        self.exam = canon_exam
        self.examId = exam_id

        has_subj_explicit = "subject" in self.model_fields_set and bool(str(self.subject or "").strip())
        canon_subj, subj_id = normalize_cms_subject(
            subject=self.subject if has_subj_explicit else None,
            subject_id=self.subjectId,
        )
        self.subject = canon_subj
        self.subjectId = subj_id

        if self.type not in ("MCQ", "NAT"):
            raise ValueError("type must be MCQ or NAT")

        self.statementHtml = validate_and_sanitize_statement_html(self.statementHtml)
        self.solutionHtml = validate_and_sanitize_solution_html(self.solutionHtml)
        sanitized_opts: List[Dict[str, str]] = []
        for idx, opt in enumerate(self.options or []):
            key = str(opt.get("key") or opt.get("id") or chr(ord("A") + idx)).strip().upper()
            raw_html = opt.get("html") or opt.get("textHtml") or opt.get("text") or ""
            sanitized_opts.append({"key": key, "html": sanitize_cms_html(str(raw_html))})
        self.options = sanitized_opts

        if self.type == "NAT" or self.numericalAnswer is not None:
            if self.type == "NAT":
                self.numericalAnswer = validate_nat_numeric(self.numericalAnswer)
                self.correctOption = None
            elif self.numericalAnswer is not None:
                self.numericalAnswer = validate_nat_numeric(self.numericalAnswer)
        return self


class FlashCardCreateRequest(BaseModel):
    cardId: Optional[str] = None
    subjectId: str = "physics"
    chapterId: str = "electrostatics"
    chapterName: str = "Electrostatics"
    topicName: str = "Gauss's Law"
    title: str
    frontText: str
    backFormulaHtml: str
    keyTakeaways: List[str] = Field(default_factory=list)


class CollegeCutoffUpdateRequest(BaseModel):
    branchCode: str
    year: str = "2025"
    cutoffs: Dict[str, int]
    seats: Optional[int] = None


class SystemConfigUpdateRequest(BaseModel):
    hermes_free_daily_turns: Optional[int] = None
    hermes_premium_daily_turns: Optional[int] = None
    free_daily_chat_cap: Optional[int] = None
    premium_daily_chat_cap: Optional[int] = None
    mastery_threshold_pct: Optional[float] = None
    passes_for_mastery: Optional[int] = None
    concept_wall_max_locked: Optional[int] = None
    failures_for_concept_wall: Optional[int] = None
    rate_limit_per_minute: Optional[int] = None
    maintenance_mode: Optional[bool] = None
    expected_updated_at: Optional[str] = None


# ─── Demo Account Seeder & Instant Role Switcher ────────────────────────────

def demo_seeding_enabled() -> bool:
    """Demo seeding is allowed only outside production and only when
    DEMO_SEEDING is not explicitly disabled."""
    from core.config import get_settings

    settings = get_settings()
    return settings.environment != "production" and settings.demo_seeding


def ensure_demo_accounts_seeded() -> Dict[str, Any]:
    """
    Idempotently creates & hydrates a real Parent + Student pair in Firestore
    with active Premium subscription, seeded syllabus micro-topics, sample
    mastery states, and JWT session tokens so Student, Parent, and SuperAdmin
    portals all display rich real data out of the box.

    Security: this function writes demo credentials and mints JWT tokens, so
    it refuses to run in production (ENVIRONMENT=production) or when
    DEMO_SEEDING=false. Demo passwords are stored as bcrypt hashes, never
    plaintext.
    """
    if not demo_seeding_enabled():
        raise RuntimeError(
            "Demo account seeding is disabled "
            "(production environment or DEMO_SEEDING=false)."
        )

    from utils.password_utils import hash_password

    db = get_firestore_client()
    now_iso = datetime.now(timezone.utc).isoformat()
    today_str = datetime.now().strftime("%Y-%m-%d")

    parent_id = "parent_demo_eklavya"
    child_id = "child_demo_aarav"
    parent_email = "rajesh.sharma@eklavya.ai"
    student_username = "aarav_jee2026"

    # 1. Ensure Parent exists in Firestore
    parent_ref = db.collection("parents").document(parent_id)
    parent_ref.set(
        {
            "parent_id": parent_id,
            "name": "Dr. Rajesh Sharma",
            "email": parent_email,
            "phone": "+919876543210",
            "password_hash": hash_password("ParentPass123!"),
            "language": "en",
            "role": "parent",
            "email_verified": True,
            "phone_verified": True,
            "created_at": now_iso,
            "last_login": now_iso,
        },
        merge=True,
    )
    parent_ref.collection("preferences").document("settings").set(
        {
            "language": "en",
            "email_notifications": True,
            "sms_notifications": True,
            "push_notifications": True,
            "teaching_involvement": "high",
            "updated_at": now_iso,
        },
        merge=True,
    )

    # 2. Ensure Child exists in Firestore
    child_ref = db.collection("children").document(child_id)
    child_ref.set(
        {
            "child_id": child_id,
            "parent_id": parent_id,
            "name": "Aarav Sharma",
            "age": 17,
            "grade": 12,
            "current_level": "intermediate",
            "username": student_username,
            # Migration: the demo child originally had no email (username-only
            # login). Email is now the login identifier, so the seed heals the
            # record with the address matching its auth account.
            "email": "aarav@eklavya.ai",
            "password_hash": hash_password("StudentPass123!"),
            "target_exam": "JEE_MAIN",
            "created_at": now_iso,
            "updated_at": now_iso,
        },
        merge=True,
    )

    # 3. Ensure Exam Selection exists
    exam_ref = db.collection("exam_selections").document(child_id)
    if not exam_ref.get().exists:
        exam_ref.set(
            {
                "child_id": child_id,
                "parent_id": parent_id,
                "exam_type": "JEE_MAIN",
                "exam_types": ["JEE_MAIN", "JEE_ADVANCED"],
                "exam_date": "2027-01-24",
                "subject_preferences": {"Physics": 35, "Chemistry": 30, "Mathematics": 35},
                "created_at": now_iso,
            }
        )

    # 4. Ensure Active Premium Subscription for Parent so all Premium Insights work
    sub_ref = db.collection("subscriptions").document(parent_id)
    sub_doc = sub_ref.get()
    if not sub_doc.exists or (sub_doc.to_dict() or {}).get("status") != "active":
        end_dt = (datetime.now(timezone.utc) + timedelta(days=365)).isoformat()
        sub_ref.set(
            {
                "subscription_id": f"sub_{parent_id}_yearly",
                "parent_id": parent_id,
                "plan_id": "premium_yearly",
                "plan_name": "Premium Yearly",
                "status": "active",
                "start_date": now_iso,
                "end_date": end_dt,
                "auto_renew": True,
                "amount_paid": 799900,
                "currency": "INR",
                "payment_id": "pay_demo_verified",
                "order_id": "order_demo_verified",
                "updated_at": now_iso,
            }
        )

    # 5. Seed syllabus micro-topics if not already seeded
    seed_count = 1450
    try:
        topic_svc = MicroTopicService()
        seed_res = topic_svc.seed_micro_topics(force=False)
        seed_count = seed_res.micro_topics_count
    except Exception as e:
        logger.warning(f"Could not seed micro topics: {e}")

    # 6. Seed sample Micro-Topic states & 7-day usage for child_demo_aarav if untouched
    states_col = db.collection("micro_states").document(child_id).collection("topics")
    existing_states = list(states_col.limit(1).stream())
    if not existing_states:
        in_scope = topic_svc.get_in_scope_topics(child_id)
        batch = db.batch()
        for idx, t in enumerate(in_scope[:15]):
            mt_id = t["micro_topic_id"]
            ref = states_col.document(mt_id)
            if idx < 6:
                batch.set(
                    ref,
                    {
                        "state": "MASTERED",
                        "consecutive_passes": 2,
                        "consecutive_failures": 0,
                        "wall_locked": False,
                        "updated_at": now_iso,
                    },
                )
            elif idx < 11:
                batch.set(
                    ref,
                    {
                        "state": "LEARNING",
                        "consecutive_passes": 1,
                        "consecutive_failures": 0,
                        "wall_locked": False,
                        "updated_at": now_iso,
                    },
                )
            elif idx == 11:
                batch.set(
                    ref,
                    {
                        "state": "LEARNING",
                        "consecutive_passes": 0,
                        "consecutive_failures": 3,
                        "wall_locked": True,
                        "updated_at": now_iso,
                    },
                )
        # Seed 7 days of hermes_usage
        for d_offset in range(7):
            d_str = (datetime.now().date() - timedelta(days=d_offset)).strftime("%Y-%m-%d")
            u_ref = db.collection("hermes_usage").document(f"{child_id}_{d_str}")
            batch.set(
                u_ref,
                {
                    "child_id": child_id,
                    "date": d_str,
                    "chat_turns": 3 + (d_offset % 4),
                    "quiz_attempts": 2 + (d_offset % 2),
                },
                merge=True,
            )
        # Seed gamification doc
        gam_ref = db.collection("hermes_gamification").document(child_id)
        batch.set(
            gam_ref,
            {
                "child_id": child_id,
                "xp": 740,
                "streak_days": 7,
                "last_active_date": today_str,
                "badges": ["first_steps", "first_mastered", "quiz_10_passed", "streak_7"],
                "counters": {
                    "chat_turn": 28,
                    "quiz_attempt": 14,
                    "quiz_pass": 11,
                    "topic_mastered": 6,
                    "wall_cleared": 1,
                },
            },
            merge=True,
        )
        batch.commit()

    # Ensure Marks ecosystem defaults for this student
    get_ecosystem_service()._ensure_student_seeded(child_id)

    # 7. Mint valid JWT tokens and active session records in Firestore
    parent_token = token_service.generate_access_token(
        parent_id=parent_id, email=parent_email, phone="+919876543210"
    )
    student_token = token_service.generate_student_access_token(
        child_id=child_id, username=student_username, name="Aarav Sharma"
    )
    superadmin_token = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root", email="admin@eklavya.ai"
    )

    _register_active_session_token(db, parent_token, parent_id, "parent")
    _register_active_session_token(db, student_token, child_id, "student")
    _register_active_session_token(db, superadmin_token, "superadmin_root", "superadmin")

    return {
        "parent": {
            "token": parent_token,
            "parent_id": parent_id,
            "name": "Dr. Rajesh Sharma",
            "email": parent_email,
            "phone": "+919876543210",
            "child_id": child_id,
            "role": "parent",
        },
        "student": {
            "token": student_token,
            "student_id": child_id,
            "child_id": child_id,
            "parent_id": parent_id,
            "name": "Aarav Sharma",
            "username": student_username,
            "target_exam": "JEE_MAIN",
            "role": "student",
        },
        "superadmin": {
            "token": superadmin_token,
            "admin_id": "superadmin_root",
            "name": "eKlAVYA SuperAdmin",
            "email": "admin@eklavya.ai",
            "role": "superadmin",
        },
        "micro_topics_seeded": seed_count,
    }


# ─── Endpoints ───────────────────────────────────────────────────────────────

@router.post("/login", summary="Authenticate SuperAdmin")
async def superadmin_login(request: SuperAdminLoginRequest) -> Dict[str, Any]:
    """Authenticate SuperAdmin with secure bcrypt verification and issue JWT session token."""
    if not verify_superadmin_credentials(request.email, request.password):
        _log_audit("SUPERADMIN_LOGIN_FAILED", f"Failed SuperAdmin login attempt for {request.email}", actor=request.email)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid SuperAdmin credentials",
        )
    
    is_production = os.getenv("ENVIRONMENT", "development").strip().lower() == "production"

    superadmin_token = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email=request.email.strip().lower(),
        name="eKlAVYA SuperAdmin",
    )
    db = get_firestore_client()
    _register_active_session_token(db, superadmin_token, "superadmin_root", "superadmin")
    _log_audit("SUPERADMIN_LOGIN", f"SuperAdmin logged in ({request.email})", actor=request.email)

    demo_accounts = None
    if not is_production and demo_seeding_enabled():
        seeded = ensure_demo_accounts_seeded()
        demo_accounts = {
            "parent_id": seeded["parent"]["parent_id"],
            "child_id": seeded["student"]["child_id"],
        }

    res: Dict[str, Any] = {
        "status": True,
        "message": "SuperAdmin login successful",
        "token": superadmin_token,
        "admin_id": "superadmin_root",
        "name": "eKlAVYA SuperAdmin",
        "email": request.email.strip().lower(),
        "role": "superadmin",
    }
    if demo_accounts:
        res["demo_accounts"] = demo_accounts
    return res


@router.post("/logout", summary="Logout SuperAdmin & Revoke Session")
async def superadmin_logout(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
    authorization: Optional[str] = Header(None),
) -> Dict[str, Any]:
    """
    Revoke current SuperAdmin JWT session in Firestore.
    Once revoked, the token cannot be used again to access protected endpoints.
    """
    from middleware.auth_middleware import extract_token

    token = extract_token(authorization)
    token_hash = hashlib.sha256(token.encode()).hexdigest()
    db = get_firestore_client()
    now_iso = datetime.now(timezone.utc).isoformat()

    db.collection("sessions").document(token_hash[:32]).set(
        {
            "session_id": token_hash[:32],
            "token_hash": token_hash,
            "revoked": True,
            "revoked_at": now_iso,
            "user_id": current_admin.get("admin_id", "superadmin_root"),
            "role": "superadmin",
        },
        merge=True,
    )
    _log_audit(
        "SUPERADMIN_LOGOUT",
        "SuperAdmin logged out and session was revoked",
        actor=current_admin.get("email", "admin@eklavya.ai"),
    )
    return {"status": True, "message": "SuperAdmin logout successful. Session has been revoked."}


@router.post("/demo-session", summary="1-Click Live Demo Session for Student or Parent")
async def create_demo_session(request: DemoSessionRequest) -> Dict[str, Any]:
    """
    Seeds real demo Parent, Student, Syllabus Micro-Topics, Subscriptions, and
    returns ready-to-use JWT tokens so users can test student/parent portals.

    Security rules:
    - Disabled completely in production.
    - SuperAdmin demo tokens are strictly prohibited (prevents auth bypass).
    """
    is_production = os.getenv("ENVIRONMENT", "development").strip().lower() == "production"
    if is_production:
        _log_audit("DEMO_SESSION_BLOCKED", "Demo session request blocked in production")
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Demo sessions are disabled in production environment",
        )
    if not demo_seeding_enabled():
        _log_audit("DEMO_SESSION_DISABLED", "Demo session request blocked: DEMO_SEEDING=false")
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Demo sessions are disabled by configuration (DEMO_SEEDING=false)",
        )

    role = request.role.lower()
    if role == "superadmin":
        _log_audit("DEMO_SESSION_SUPERADMIN_DENIED", "SuperAdmin demo session creation rejected; authentication required")
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="SuperAdmin demo sessions are prohibited. SuperAdmin requires explicit password authentication via /api/superadmin/login",
        )

    seeded = ensure_demo_accounts_seeded()
    if role not in ("student", "parent"):
        role = "student"
    _log_audit("DEMO_SESSION_SWITCH", f"Activated live demo session for role={role}")

    safe_sessions = {
        "parent": seeded["parent"],
        "student": seeded["student"],
    }
    return {
        "status": True,
        "role": role,
        "active_session": safe_sessions[role],
        "all_sessions": safe_sessions,
    }


@router.get("/overview", summary="Get Real-Time Platform Telemetry & KPIs")
async def get_superadmin_overview(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Aggregates real-time metrics from Firestore, PYQ repository, RFC deck, and assessments."""
    parents_list = []
    children_list = []
    active_subs = []
    concept_walls_active = []
    micro_topics_count = 0

    try:
        db = get_firestore_client()
        parents_list = [doc.to_dict() or {"parent_id": doc.id} for doc in db.collection("parents").stream()]
        children_list = [doc.to_dict() or {"child_id": doc.id} for doc in db.collection("children").stream()]
        subs_list = [doc.to_dict() or {} for doc in db.collection("subscriptions").stream()]
        active_subs = [s for s in subs_list if s.get("status") == "active" and s.get("plan_id") != "free"]
        try:
            micro_topics_count = len(list(db.collection("micro_topics").limit(10000).stream()))
        except Exception:
            micro_topics_count = 0

        for ch in children_list:
            cid = ch.get("child_id") or ch.get("id")
            if not cid:
                continue
            locked_docs = (
                db.collection("micro_states")
                .document(cid)
                .collection("topics")
                .where("wall_locked", "==", True)
                .stream()
            )
            for ld in locked_docs:
                t_doc = db.collection("micro_topics").document(ld.id).get()
                t_name = (t_doc.to_dict() or {}).get("name", ld.id) if t_doc.exists else ld.id
                concept_walls_active.append(
                    {
                        "child_id": cid,
                        "student_name": ch.get("name", cid),
                        "micro_topic_id": ld.id,
                        "topic_name": t_name,
                    }
                )
    except Exception as e:
        # GAP-028: never substitute demo records on failure — report the
        # failure honestly with zeroed counts and degraded health.
        logger.warning(f"Error fetching overview telemetry: {e}")
        return {
            "status": False,
            "error": "telemetry_unavailable",
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "kpis": {
                "total_parents": 0,
                "total_students": 0,
                "active_premium_subscriptions": 0,
                "total_revenue_inr": 0,
                "total_pyq_questions": len(get_cpyqb_service().questions),
                "total_flashcards": len(get_ecosystem_service().cards),
                "total_ncert_modules": len(get_cpyqb_service().ncert_modules),
                "total_colleges_tracked": len(get_cpyqb_service().dataset.get("colleges", [])),
                "syllabus_micro_topics": 0,
                "custom_tests_generated": len(_CPYQB_STATE.get("custom_tests", {})),
                "homework_assignments": len(_ECOSYSTEM_STATE.get("assignments", {})),
                "active_concept_walls": 0,
            },
            "distributions": {"pyq_by_subject": {}, "pyq_by_exam": {}},
            "active_concept_walls": [],
            "system_health": _probe_system_health(),
            "recent_audit_logs": _SUPERADMIN_STATE["audit_logs"][:10],
        }

    cpyqb = get_cpyqb_service()
    eco = get_ecosystem_service()

    # Subject distribution of PYQs
    subject_counts: Dict[str, int] = {}
    exam_counts: Dict[str, int] = {}
    for q in cpyqb.questions:
        subject_counts[q["subject"]] = subject_counts.get(q["subject"], 0) + 1
        exam_counts[q["exam"]] = exam_counts.get(q["exam"], 0) + 1

    total_revenue_inr = sum(int(s.get("amount_paid", 0)) // 100 for s in active_subs)

    return {
        "status": True,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "kpis": {
            "total_parents": len(parents_list),
            "total_students": len(children_list),
            "active_premium_subscriptions": len(active_subs),
            "total_revenue_inr": total_revenue_inr,
            "total_pyq_questions": len(cpyqb.questions),
            "total_flashcards": len(eco.cards),
            "total_ncert_modules": len(cpyqb.ncert_modules),
            "total_colleges_tracked": len(cpyqb.dataset.get("colleges", [])),
            "syllabus_micro_topics": micro_topics_count,
            "custom_tests_generated": len(_CPYQB_STATE.get("custom_tests", {})),
            "homework_assignments": len(_ECOSYSTEM_STATE.get("assignments", {})),
            "active_concept_walls": len(concept_walls_active),
        },
        "distributions": {
            "pyq_by_subject": subject_counts,
            "pyq_by_exam": exam_counts,
        },
        "active_concept_walls": concept_walls_active,
        # GAP-028: health comes from real probes, never hardcoded claims.
        "system_health": _probe_system_health(),
        "recent_audit_logs": _SUPERADMIN_STATE["audit_logs"][:10],
    }


@router.get("/public-stats", summary="Public Platform Statistics (Landing Page)")
async def get_public_platform_stats() -> Dict[str, Any]:
    """
    Unauthenticated aggregate counters for the public landing page.

    Exposes only non-sensitive aggregate counts (content volumes, seeded
    micro-topic count). No user records, revenue, audit logs, or Concept Wall
    details are included.
    """
    try:
        # GAP-054: GET handlers are side-effect free — no demo seeding here.
        db = get_firestore_client()
        micro_topics_count = 0
        try:
            micro_topics_count = len(list(db.collection("micro_topics").limit(10000).stream()))
        except Exception:
            micro_topics_count = 0
        is_production = os.getenv("ENVIRONMENT", "development").strip().lower() == "production"
        cpyqb = get_cpyqb_service()
        eco = get_ecosystem_service()
        return {
            "status": True,
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "demo_enabled": (not is_production) and demo_seeding_enabled(),
            "kpis": {
                "total_pyq_questions": len(cpyqb.questions),
                "total_flashcards": len(eco.cards),
                "total_ncert_modules": len(cpyqb.ncert_modules),
                "total_colleges_tracked": len(cpyqb.dataset.get("colleges", [])),
                "syllabus_micro_topics": micro_topics_count,
            },
        }
    except Exception as e:
        logger.warning(f"Public stats endpoint unavailable: {e}")
        return {"status": False, "kpis": None}


@router.get("/users", summary="List All Parents & Students with Telemetry")
async def list_platform_users(
    q: Optional[str] = Query(None, max_length=200),
    role: Literal["parent", "student", "all"] = Query("all"),
    plan: Literal["free", "premium", "all"] = Query("all"),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    # GAP-042 / GAP-054: bounded queries backed by Firestore; reads never seed demo data.
    from services.superadmin_user_service import list_directory

    db = get_firestore_client()
    return list_directory(
        db,
        q=q,
        role=role,
        plan=plan,
        limit=limit,
        offset=offset,
    )


@router.post("/users/action", summary="Execute Administrative Action on Parent or Student")
async def execute_user_admin_action(
    request: UserAdminActionRequest,
    http_request: Request,
    idempotency_key: Optional[str] = Header(default=None, alias="Idempotency-Key"),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_user_service import execute_user_action

    db = get_firestore_client()
    request_id = getattr(http_request.state, "request_id", None)
    return execute_user_action(
        db,
        action=request.action,
        target_id=request.target_id,
        target_role=request.target_role,
        reason=request.reason,
        amount=request.amount,
        days=request.days,
        topic_id=request.topic_id,
        value=request.value,
        idempotency_key=idempotency_key,
        actor=_admin_actor(current_admin),
        request_id=request_id,
        audit_writer=_log_audit,
    )


# ─── Subscription, Plan & Payment Governance ─────────────────────────────────

class PlanUpdateRequest(BaseModel):
    price_inr: Optional[float] = Field(default=None, ge=0, le=100000)
    discount_percentage: Optional[int] = Field(default=None, ge=0, le=90)
    discount_pct: Optional[int] = Field(default=None, ge=0, le=90)
    is_active: Optional[bool] = None
    active: Optional[bool] = None
    badge: Optional[str] = Field(default=None, max_length=64)


@router.get("/subscriptions", summary="List all parent & student subscriptions with status filter")
async def list_subscriptions_admin(
    status: Optional[str] = Query(
        default=None,
        description="active | expired | pending | cancelled | canceled | free | all",
    ),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_billing_service import list_subscriptions

    db = get_firestore_client()
    return list_subscriptions(db, status_filter=status, limit=limit, offset=offset)


@router.get("/plans/manage", summary="Get full plan catalog including inactive plans and overrides")
async def get_plans_admin(current_admin: Dict[str, Any] = Depends(get_current_superadmin)) -> Dict[str, Any]:
    from services.superadmin_billing_service import get_plan_catalog_admin

    db = get_firestore_client()
    return get_plan_catalog_admin(db)


@router.put("/plans/{plan_id}", summary="Update plan pricing, discount, or availability")
async def update_plan_admin(
    plan_id: str,
    request: PlanUpdateRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_billing_service import update_plan_catalog_admin

    db = get_firestore_client()
    return update_plan_catalog_admin(
        db,
        plan_id,
        price_inr=request.price_inr,
        discount_percentage=request.discount_percentage,
        discount_pct=request.discount_pct,
        is_active=request.is_active,
        active=request.active,
        badge=request.badge,
        update_badge="badge" in request.model_fields_set,
        actor=_admin_actor(current_admin),
        request_id=getattr(http_request.state, "request_id", None),
        audit_writer=_log_audit,
    )


@router.get("/payments/report", summary="Subscription payment totals, status counts & recent transactions")
async def get_payments_report_admin(
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_billing_service import get_payments_report

    db = get_firestore_client()
    return get_payments_report(db, limit=limit, offset=offset)


# ─── Live PYQ Question Bank CRUD ─────────────────────────────────────────────

class PYQPublishRequest(BaseModel):
    published: bool = Field(..., description="Visibility in student CPYQB listings")


@router.get("/questions", summary="List All PYQ Questions with Full Solutions & Metadata")
async def list_all_pyq_questions(
    exam: Optional[str] = Query(default=None),
    examId: Optional[str] = Query(default=None),
    subject: Optional[str] = Query(default=None),
    subjectId: Optional[str] = Query(default=None),
    chapter: Optional[str] = Query(default=None),
    year: Optional[int] = Query(default=None),
    type: Optional[str] = Query(default=None),
    published: Optional[bool] = Query(default=None),
    q: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    page = get_cpyqb_service().cms_list_questions(
        exam=exam if exam is not None else examId,
        subject=subject if subject is not None else subjectId,
        chapter=chapter,
        year=year,
        q_type=type,
        published=published,
        search=q if q is not None else search,
        limit=limit,
        offset=offset,
    )
    return {
        "status": True,
        "totalCount": page["total"],
        "total": page["total"],
        "limit": limit,
        "offset": offset,
        "items": page["items"],
        "questions": page["items"],
    }


@router.get("/questions/{question_id}", summary="Get Single PYQ Question by ID (Admin Context)")
async def get_pyq_question_by_id(
    question_id: str,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    row = get_cpyqb_service().cms_get_question(question_id)
    return {"status": True, **row, "question": row}


@router.post("/questions", status_code=status.HTTP_201_CREATED, summary="Create New PYQ Question")
async def create_pyq_question(
    request: PYQQuestionUpsertRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    cpyqb = get_cpyqb_service()
    extra_fields = {
        "chapterId": request.chapterId,
        "topicId": request.topicId,
        "revisionZone": request.revisionZone,
        "ncertPages": request.ncertPages,
        "numericalTolerance": request.numericalTolerance,
        "contentType": (
            request.contentType
            if request.contentType in ("official", "memory_based", "practice")
            else "practice"
        ),
        "sourceRef": request.sourceRef or "Manually added via SuperAdmin CMS",
        "correctMarks": request.correctMarks,
        "negativeMarks": request.negativeMarks,
        "commonMistakeType": request.commonMistakeType,
    }
    try:
        create_model = CMSQuestionCreate.model_validate(
            {
                "id": request.id,
                "exam": request.exam,
                "year": request.year,
                "shift": request.shift,
                "subject": request.subject,
                "chapter": request.chapter,
                "topic": request.topic,
                "type": request.type,
                "statement_html": request.statementHtml,
                "options": request.options,
                "correct_option": request.correctOption,
                "correct_numeric": request.numericalAnswer,
                "solution_html": request.solutionHtml,
                "difficulty": request.difficulty,
                "source_ref": extra_fields["sourceRef"],
                "published": request.published,
            }
        )
        created = cpyqb.cms_create_question(create_model, extra_fields=extra_fields)
    except ValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=exc.errors(),
        ) from exc

    _sync_secondary_dataset_caches(cpyqb)
    b_hash = _canonical_hash(None)
    a_hash = _canonical_hash(created)
    _log_audit(
        "question.create",
        f"Created PYQ question {created['id']} ({created['subject']} - {created['chapter']})",
        actor=_admin_actor(current_admin),
        target=created["id"],
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return {
        "status": True,
        "message": "PYQ Question saved and hot-reloaded",
        "question": created,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


@router.put("/questions/{question_id}", summary="Update Existing PYQ Question (Partial Update)")
async def update_pyq_question(
    question_id: str,
    request: CMSQuestionUpdate,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    if not request.model_fields_set:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Provide at least one field to update",
        )
    cpyqb = get_cpyqb_service()
    try:
        before_q, after_q = cpyqb.cms_update_question(question_id, request)
    except ValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=exc.errors(),
        ) from exc

    _sync_secondary_dataset_caches(cpyqb)
    b_hash = _canonical_hash(before_q)
    a_hash = _canonical_hash(after_q)
    _log_audit(
        "question.update",
        f"Updated PYQ question {question_id}",
        actor=_admin_actor(current_admin),
        target=question_id,
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return {
        "status": True,
        "message": "PYQ Question updated",
        "question": after_q,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


@router.delete(
    "/questions/{question_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Hard Delete PYQ Question",
)
async def delete_pyq_question(
    question_id: str,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Response:
    cpyqb = get_cpyqb_service()
    deleted_q = cpyqb.cms_delete_question(question_id)
    _sync_secondary_dataset_caches(cpyqb)
    b_hash = _canonical_hash(deleted_q)
    a_hash = _canonical_hash(None)
    _log_audit(
        "question.delete",
        f"Deleted PYQ question {question_id}",
        actor=_admin_actor(current_admin),
        target=question_id,
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post("/questions/{question_id}/publish", summary="Publish or unpublish a PYQ")
async def publish_pyq_question(
    question_id: str,
    request: PYQPublishRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    cpyqb = get_cpyqb_service()
    before_q, after_q = cpyqb.cms_set_published(question_id, request.published)
    _sync_secondary_dataset_caches(cpyqb)
    b_hash = _canonical_hash(before_q)
    a_hash = _canonical_hash(after_q)
    _log_audit(
        "question.publish",
        f"{question_id} published={after_q['published']}",
        actor=_admin_actor(current_admin),
        target=question_id,
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return {
        "status": True,
        "message": f"Question {'published' if after_q['published'] else 'unpublished'}",
        "published": after_q["published"],
        "question": after_q,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


class PYQImportCsvRequest(BaseModel):
    csv_text: str = Field(..., min_length=1)
    mode: Literal["insert", "upsert"] = "insert"
    dry_run: bool = False

    @model_validator(mode="before")
    @classmethod
    def _accept_legacy_csv_alias(cls, data: Any) -> Any:
        if isinstance(data, dict) and "csv_text" not in data and "csv" in data:
            copied = dict(data)
            copied["csv_text"] = copied.get("csv")
            return copied
        return data


@router.post("/questions/import-csv", summary="Bulk import PYQs from CSV text")
async def import_pyq_csv(
    request: PYQImportCsvRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Bulk import PYQs from CSV with per-row validation, dry-run, and upsert support."""
    from services.superadmin_import_service import import_pyq_csv_bulk

    cpyqb = get_cpyqb_service()
    result = import_pyq_csv_bulk(
        cpyqb,
        csv_text=request.csv_text,
        mode=request.mode,
        dry_run=request.dry_run,
        actor=_admin_actor(current_admin),
        request_id=getattr(http_request.state, "request_id", None),
        audit_writer=_log_audit,
    )
    if not request.dry_run and (result["imported"] > 0 or result["updated"] > 0):
        _sync_secondary_dataset_caches(cpyqb)
    return result


class PyqReportResolveRequest(BaseModel):
    resolution: Optional[Literal["fixed", "resolved", "rejected"]] = None
    status: Optional[Literal["resolved", "rejected", "fixed"]] = None
    note: str = ""
    corrected: Optional[CMSQuestionUpdate] = None

    @model_validator(mode="before")
    @classmethod
    def _normalize_mode(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        copied = dict(data)
        for key in ("resolution", "status"):
            if isinstance(copied.get(key), str):
                copied[key] = copied[key].strip().lower()
        return copied

    @model_validator(mode="after")
    def _ensure_action_present(self) -> "PyqReportResolveRequest":
        chosen = self.resolution or self.status
        if not chosen:
            raise ValueError("Provide either 'resolution' ('fixed'|'rejected') or 'status'")
        if self.resolution and self.status:
            r_norm = "resolved" if self.resolution in ("fixed", "resolved") else "rejected"
            s_norm = "resolved" if self.status in ("fixed", "resolved") else "rejected"
            if r_norm != s_norm:
                raise ValueError("Conflicting values for 'resolution' and 'status'")
        return self


@router.get("/pyq-coverage", summary="PYQ bank coverage & data-quality report")
async def get_pyq_coverage(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Live coverage audit of the PYQ bank: per-(exam, subject) stats & quality metrics."""
    from services.superadmin_import_service import compute_pyq_coverage

    return compute_pyq_coverage(get_cpyqb_service())


@router.get("/pyq-reports", summary="List deduplicated student PYQ reports")
async def list_pyq_reports(
    status_filter: Optional[str] = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Deduplicated `(question_id, issue_type)` report list, newest first, paginated."""
    from services.superadmin_import_service import list_pyq_reports_dedup

    db = get_firestore_client()
    return list_pyq_reports_dedup(db, status_filter=status_filter, limit=limit, offset=offset)


@router.post("/pyq-reports/{report_id}/resolve", summary="Resolve or reject a student PYQ issue report")
async def resolve_pyq_report(
    report_id: str,
    request: PyqReportResolveRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Durable review/resolution workflow for student issue reports with optional question fix."""
    from services.superadmin_import_service import resolve_pyq_report_action

    db = get_firestore_client()
    cpyqb = get_cpyqb_service()
    res = resolve_pyq_report_action(
        db,
        cpyqb,
        report_id,
        resolution_input=request.resolution or request.status or "",
        note=request.note,
        corrected=request.corrected,
        actor=_admin_actor(current_admin),
        request_id=getattr(http_request.state, "request_id", None),
        audit_writer=_log_audit,
    )
    if "corrected_question" in res:
        _sync_secondary_dataset_caches(cpyqb)
    return res


@router.post("/pyq-documents", summary="Upload an official PYQ paper PDF (multipart source reference)")
@router.post("/pyq-documents/upload", summary="Upload official PYQ paper PDF")
async def upload_pyq_document_multipart(
    http_request: Request,
    file: UploadFile = File(...),
    exam: Optional[str] = Form(default=None),
    examId: str = Form(default="jee_main"),
    year: int = Form(default=2024),
    shift: str = Form(default=""),
    sourceRef: str = Form(default=""),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_import_service import upload_pyq_pdf_document

    db = get_firestore_client()
    chosen_exam = exam if (exam is not None and exam.strip()) else examId
    return await upload_pyq_pdf_document(
        db,
        file=file,
        exam=chosen_exam,
        year=year,
        shift=shift,
        source_ref=sourceRef,
        actor=_admin_actor(current_admin),
        request_id=getattr(http_request.state, "request_id", None),
        audit_writer=_log_audit,
    )


@router.get("/pyq-documents", summary="List uploaded PYQ source paper metadata")
async def list_pyq_documents(
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.superadmin_import_service import list_pyq_documents_meta

    db = get_firestore_client()
    return list_pyq_documents_meta(db, limit=limit, offset=offset)


# ─── Flashcards & Colleges Management ────────────────────────────────────────

class FlashCardDeleteOptions(BaseModel):
    force: Optional[bool] = None
    reason: Optional[str] = Field(default=None, max_length=500)


@router.get("/flashcards", summary="List All Curated & Syllabus Revision Flashcards")
async def list_all_flashcards(
    subject: Optional[str] = Query(default=None),
    chapter: Optional[str] = Query(default=None),
    deck: Optional[str] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    eco = get_ecosystem_service()
    return eco.cms_list_flashcards(
        subject=subject,
        chapter=chapter,
        deck=deck,
        limit=limit,
        offset=offset,
    )


@router.post("/flashcards", status_code=status.HTTP_201_CREATED, summary="Create New Revision Flashcard")
async def create_flashcard(
    request: FlashCardCreateCMS,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    actor = _admin_actor(current_admin)
    eco = get_ecosystem_service()
    created = eco.cms_create_flashcard(request, created_by=actor)
    b_hash = _canonical_hash(None)
    a_hash = _canonical_hash(created)
    _log_audit(
        "flashcard.create",
        f"Created flashcard {created['card_id']}: {created['title']}",
        actor=actor,
        target=created["card_id"],
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return {
        "status": True,
        "message": "Flashcard added to RFC deck",
        "card": created,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


@router.delete(
    "/flashcards/{card_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete Revision Flashcard",
)
async def delete_flashcard(
    card_id: str,
    http_request: Request,
    force: bool = Query(default=False),
    reason: Optional[str] = Query(default=None),
    body: Optional[FlashCardDeleteOptions] = Body(default=None),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Response:
    eff_force = bool(body.force) if (body is not None and body.force is not None) else force
    eff_reason = body.reason if (body is not None and body.reason is not None) else reason
    actor = _admin_actor(current_admin)
    eco = get_ecosystem_service()
    deleted_card = eco.cms_delete_flashcard(card_id, force=eff_force, reason=eff_reason)
    b_hash = _canonical_hash(deleted_card)
    a_hash = _canonical_hash(None)
    _log_audit(
        "flashcard.delete",
        f"Deleted flashcard {card_id} (force={eff_force})",
        actor=actor,
        target=card_id,
        reason=(eff_reason or "").strip() or None,
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/colleges", summary="List All Colleges & Branch Cutoffs")
async def list_all_colleges(
    type: Optional[str] = Query(default=None),
    q: Optional[str] = Query(default=None),
    branch: Optional[str] = Query(default=None),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    return get_cpyqb_service().cms_list_colleges(
        college_type=type,
        q=q,
        branch=branch,
        limit=limit,
        offset=offset,
    )


@router.put("/colleges/{college_id}", summary="Update College Branch Cutoff Ranks")
async def update_college_cutoffs(
    college_id: str,
    request: CollegeCutoffUpsertRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    cpyqb = get_cpyqb_service()
    before_col, after_col = cpyqb.cms_upsert_college_cutoff(college_id, request)
    _sync_secondary_dataset_caches(cpyqb)

    actor = _admin_actor(current_admin)
    b_hash = _canonical_hash(before_col)
    a_hash = _canonical_hash(after_col)
    branch_label = request.branch or request.branchCode or ""
    _log_audit(
        "college.cutoff.update",
        f"Updated {request.year} cutoffs for {college_id} ({branch_label})",
        actor=actor,
        target=college_id,
        before_hash=b_hash,
        after_hash=a_hash,
        request_id=getattr(http_request.state, "request_id", None),
    )
    return {
        "status": True,
        "message": "College cutoffs updated",
        "college": after_col,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }


# ─── Assessments, Syllabus & System Config ───────────────────────────────────

@router.get("/assessments", summary="List All Custom Tests & Homework Assignments")
async def list_platform_assessments(
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    return monitoring_service.read_assessments(db, limit=limit, offset=offset)


@router.get("/ping", summary="SuperAdmin Health Ping")
async def superadmin_ping(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    return {
        "status": True,
        "service": "superadmin",
        "maintenance_mode": system_config_service.is_maintenance_mode(max_age_seconds=1.0),
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


def _build_system_config_read_surface(
    *,
    db: Any,
    reveal_full: bool = False,
    audit_offset: int = 0,
    audit_limit: int = 100,
) -> Dict[str, Any]:
    cfg = system_config_service.get_system_config(max_age_seconds=0.0, db=db)
    _SUPERADMIN_STATE["config"] = cfg
    return {
        "status": True,
        "config": cfg,
        "soul_prompt": system_config_service.get_soul_prompt_metadata(reveal_full=reveal_full),
        "audit_logs": _load_paginated_audit_logs(limit=audit_limit, offset=audit_offset),
        "runtime": system_config_service.get_runtime_enforcement_snapshot(db=db),
    }


@router.get("/system-config", summary="Get System Governance Config, SOUL Prompt & Audit Logs")
async def get_system_config(
    http_request: Request,
    reveal: Optional[Literal["full"]] = Query(None),
    audit_offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    reveal_full = reveal == "full"
    if reveal_full:
        prompt_meta = system_config_service.get_soul_prompt_metadata(reveal_full=False)
        _log_audit(
            "soul_prompt.reveal",
            "SuperAdmin revealed full Hermes SOUL prompt text",
            actor=_admin_actor(current_admin),
            target="hermes/soul_prompt",
            before_hash=prompt_meta["hash_sha256"],
            after_hash=prompt_meta["hash_sha256"],
            request_id=getattr(http_request.state, "request_id", None),
        )
    return _build_system_config_read_surface(
        db=db,
        reveal_full=reveal_full,
        audit_offset=audit_offset,
    )


@router.put("/system-config", summary="Update System Governance Config")
async def update_system_config(
    request: SystemConfigUpdateRequest,
    http_request: Request,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    raw_dump = request.model_dump()
    expected_updated_at = raw_dump.pop("expected_updated_at", None)
    updates = {k: v for k, v in raw_dump.items() if v is not None}

    actor = _admin_actor(current_admin)
    db = get_firestore_client()
    before_cfg = system_config_service.get_system_config(max_age_seconds=0.0, db=db)
    cfg = system_config_service.update_system_config(
        updates,
        updated_by=actor,
        expected_updated_at=expected_updated_at,
        validate_bounds=True,
        db=db,
    )
    _SUPERADMIN_STATE["config"] = cfg
    _log_audit(
        "config.update",
        f"Updated system parameters: {sorted(updates.keys())}",
        actor=actor,
        target="system/config",
        before_hash=_canonical_hash(before_cfg),
        after_hash=_canonical_hash(cfg),
        request_id=getattr(http_request.state, "request_id", None),
    )
    surface = _build_system_config_read_surface(db=db, reveal_full=False, audit_offset=0)
    return {
        **surface,
        "message": "System configuration updated",
    }


# ─── Monitoring Pipeline Endpoints ──────────────────────────────────────────

@router.get("/tests", summary="List All Student Diagnostic Tests & Configurations")
async def list_diagnostic_tests(
    status: Optional[str] = Query(None),
    exam_type: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    page = monitoring_service.read_diagnostic_tests(
        db, status_filter=status, exam_type=exam_type, limit=limit, offset=offset
    )
    return {
        "status": True,
        "generated_at": page["generated_at"],
        "durability": page["durability"],
        "total": page["total"],
        "limit": limit,
        "offset": offset,
        "items": page["items"],
        "tests": page["items"],
    }


@router.get("/submissions", summary="List All Diagnostic Test Submissions")
async def list_test_submissions(
    test_id: Optional[str] = Query(None),
    exam_type: Optional[str] = Query(None),
    type: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    page = monitoring_service.read_test_submissions(
        db,
        test_id=test_id,
        exam_type=exam_type,
        submission_type=type,
        limit=limit,
        offset=offset,
    )
    return {
        "status": True,
        "generated_at": page["generated_at"],
        "durability": page["durability"],
        "total": page["total"],
        "limit": limit,
        "offset": offset,
        "items": page["items"],
        "submissions": page["items"],
    }


@router.get("/analytics", summary="List AI Diagnostic Analysis Reports")
async def list_ai_analytics_reports(
    exam_type: Optional[str] = Query(None),
    provider_status: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    page = monitoring_service.read_analytics_reports(
        db,
        exam_type=exam_type,
        provider_status=provider_status,
        limit=limit,
        offset=offset,
    )
    return {
        "status": True,
        "generated_at": page["generated_at"],
        "durability": page["durability"],
        "total": page["total"],
        "limit": limit,
        "offset": offset,
        "items": page["items"],
        "reports": page["items"],
    }


@router.get("/schedules", summary="List Personalized Study Schedules")
async def list_personalized_schedules(
    status: Optional[str] = Query(None),
    exam_type: Optional[str] = Query(None),
    source: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    page = monitoring_service.read_schedules(
        db,
        status_filter=status,
        exam_type=exam_type,
        source_filter=source,
        limit=limit,
        offset=offset,
    )
    return {
        "status": True,
        "generated_at": page["generated_at"],
        "durability": page["durability"],
        "total": page["total"],
        "limit": limit,
        "offset": offset,
        "items": page["items"],
        "schedules": page["items"],
    }


@router.get("/workflow-stats", summary="Get Pipeline Workflow Stats")
async def get_workflow_stats(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    return monitoring_service.read_workflow_stats(db)
