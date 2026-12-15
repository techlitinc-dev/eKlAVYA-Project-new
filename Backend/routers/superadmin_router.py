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
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from pydantic import BaseModel, Field, EmailStr

from middleware.auth_middleware import get_current_superadmin
from routers.marks_router import get_cpyqb_service, get_ecosystem_service
from routers.sathee_ai_router import get_ai_hub_service
from services import token_service
from services.cpyqb_ctg_service import DATA_FILE, _STATE as _CPYQB_STATE, load_pyq_dataset
from services.hermes_agent_service import SOUL_PROMPT
from services.micro_topic_service import MicroTopicService
from services.rfc_notebook_assignment_service import CURATED_FLASHCARDS, _ECOSYSTEM_STATE
from utils.firebase_config import get_firestore_client
from utils.date_utils import parse_datetime_flexible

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

# In-memory audit log & runtime system config
_SUPERADMIN_STATE: Dict[str, Any] = {
    "config": {
        "free_daily_chat_cap": 5,
        "premium_daily_chat_cap": 50,
        "mastery_threshold_pct": 70.0,
        "passes_for_mastery": 2,
        "failures_for_concept_wall": 3,
        "rate_limit_per_minute": 200,
        "maintenance_mode": False,
        "gemini_model": os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite"),
    },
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
    """GAP-026: hydrate the runtime config cache from the durable record."""
    try:
        db = get_firestore_client()
        doc = db.collection("system_config").document("global").get()
        if doc.exists:
            stored = (doc.to_dict() or {}).get("config") or {}
            _SUPERADMIN_STATE["config"].update(stored)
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
) -> None:
    """Record an audit event (GAP-053).

    Every event is written to the durable `audit_events` collection
    (best-effort — audit failure never blocks the mutation) and kept in a
    small in-memory cache for the recent-logs view. The actor must be the
    verified identity supplied by the caller; when omitted it is recorded as
    "system", never a default persona.
    """
    entry = {
        "id": f"aud_{uuid.uuid4().hex[:8]}",
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "actor": actor or "system",
        "action": action,
        "detail": detail,
        "outcome": outcome,
    }
    _SUPERADMIN_STATE["audit_logs"].insert(0, entry)
    del _SUPERADMIN_STATE["audit_logs"][100:]
    try:
        db = get_firestore_client()
        db.collection("audit_events").add(dict(entry))
    except Exception as e:
        logger.warning(f"Audit persistence failed for {action}: {e}")


def _load_audit_events(limit: int = 200) -> List[Dict[str, Any]]:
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
        return [dict(e, storage="memory_fallback") for e in _SUPERADMIN_STATE["audit_logs"][:limit]]
    events.sort(key=lambda e: e.get("timestamp", ""), reverse=True)
    return events[:limit]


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


def _save_pyq_dataset(dataset: Dict[str, Any]) -> None:
    with open(DATA_FILE, "w", encoding="utf-8") as f:
        json.dump(dataset, f, indent=2, ensure_ascii=False)
    # Hot-reload singleton services
    get_cpyqb_service().reload_dataset()
    get_ecosystem_service().reload_dataset()
    ai_svc = get_ai_hub_service()
    ai_svc.dataset = load_pyq_dataset()
    ai_svc.colleges = ai_svc.dataset.get("colleges", [])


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
    year: int = 2025
    shift: str = "24 Jan Shift 1"
    type: str = "MCQ"
    difficulty: str = "medium"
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
    solutionHtml: str
    commonMistakeType: str = "conceptual"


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
    free_daily_chat_cap: Optional[int] = None
    premium_daily_chat_cap: Optional[int] = None
    mastery_threshold_pct: Optional[float] = None
    rate_limit_per_minute: Optional[int] = None
    maintenance_mode: Optional[bool] = None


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
        cpyqb = get_cpyqb_service()
        eco = get_ecosystem_service()
        return {
            "status": True,
            "timestamp": datetime.now(timezone.utc).isoformat(),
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
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    # GAP-054: reads never seed demo data.
    db = get_firestore_client()
    topic_svc = MicroTopicService()

    parents = []
    subs_by_parent = {
        doc.id: (doc.to_dict() or {}) for doc in db.collection("subscriptions").stream()
    }
    for doc in db.collection("parents").stream():
        pdata = doc.to_dict() or {}
        pid = pdata.get("parent_id", doc.id)
        sub = subs_by_parent.get(pid, {})
        parents.append(
            {
                "parent_id": pid,
                "name": pdata.get("name", "Parent"),
                "email": pdata.get("email", ""),
                "phone": pdata.get("phone", ""),
                "language": pdata.get("language", "en"),
                "plan_id": sub.get("plan_id", "free"),
                "plan_name": sub.get("plan_name", "Free Plan"),
                "subscription_status": sub.get("status", "free"),
                "created_at": str(pdata.get("created_at", "")),
            }
        )

    students = []
    for doc in db.collection("children").stream():
        cdata = doc.to_dict() or {}
        cid = cdata.get("child_id", doc.id)
        gam_doc = db.collection("hermes_gamification").document(cid).get()
        gam = (gam_doc.to_dict() or {}) if gam_doc.exists else {}
        try:
            prog = topic_svc.get_progress(cid)
            completion_pct = prog.completion_pct
            locked_topics = prog.locked_topics
            counts = prog.counts
            exam_scope = prog.exam_scope
        except Exception:
            completion_pct = 0.0
            locked_topics = []
            counts = {"UNTOUCHED": 0, "LEARNING": 0, "MASTERED": 0}
            exam_scope = ["JEE_MAIN"]

        students.append(
            {
                "child_id": cid,
                "parent_id": cdata.get("parent_id", ""),
                "name": cdata.get("name", "Student"),
                "username": cdata.get("username", ""),
                "grade": cdata.get("grade", 12),
                "age": cdata.get("age", 17),
                "exam_scope": exam_scope,
                "completion_pct": completion_pct,
                "counts": counts,
                "locked_topics": locked_topics,
                "xp": gam.get("xp", 0),
                "streak_days": gam.get("streak_days", 0),
                "badges": gam.get("badges", []),
                "weekly_league_points": _ECOSYSTEM_STATE["weekly_points"].get(cid, 640),
            }
        )

    return {
        "status": True,
        "total_parents": len(parents),
        "total_students": len(students),
        # GAP-042: bounded pages; totals always reflect the full result set.
        "parents": _page(parents, limit, offset)["items"],
        "students": _page(students, limit, offset)["items"],
        "parents_page": _page(parents, limit, offset),
        "students_page": _page(students, limit, offset),
    }


@router.post("/users/action", summary="Execute Administrative Action on Parent or Student")
async def execute_user_admin_action(
    request: UserAdminActionRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    now_iso = datetime.now(timezone.utc).isoformat()
    act = request.action.lower()
    tid = request.target_id

    if act == "grant_premium":
        end_dt = (datetime.now(timezone.utc) + timedelta(days=365)).isoformat()
        db.collection("subscriptions").document(tid).set(
            {
                "subscription_id": f"sub_{tid}_admin",
                "parent_id": tid,
                "plan_id": "premium_yearly",
                "plan_name": "Premium Yearly (Admin Granted)",
                "status": "active",
                "start_date": now_iso,
                "end_date": end_dt,
                "auto_renew": True,
                "amount_paid": 799900,
                "currency": "INR",
                "updated_at": now_iso,
            },
            merge=True,
        )
        _log_audit("GRANT_PREMIUM", f"Granted Premium Yearly subscription to parent {tid}", actor=_admin_actor(current_admin))
        return {"status": True, "message": f"Premium Yearly activated for {tid}"}

    if act == "revoke_premium":
        # Write a COMPLETE SubscriptionDetails-shaped doc — a partial doc
        # (missing subscription_id/start_date/end_date) makes every later
        # subscription read fail validation with a 500.
        db.collection("subscriptions").document(tid).set(
            {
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
                "updated_at": now_iso,
            },
            merge=True,
        )
        _log_audit("REVOKE_PREMIUM", f"Revoked Premium subscription for parent {tid}", actor=_admin_actor(current_admin))
        return {"status": True, "message": f"Subscription downgraded to Free for {tid}"}

    if act == "unlock_concept_wall":
        states_ref = db.collection("micro_states").document(tid).collection("topics")
        locked = list(states_ref.where("wall_locked", "==", True).stream())
        cleared_ids = []
        for doc in locked:
            states_ref.document(doc.id).update(
                {"wall_locked": False, "consecutive_failures": 0, "updated_at": now_iso}
            )
            cleared_ids.append(doc.id)
        _log_audit("UNLOCK_CONCEPT_WALL", f"Unlocked Concept Walls {cleared_ids} for student {tid}", actor=_admin_actor(current_admin))
        return {
            "status": True,
            "message": f"Cleared {len(cleared_ids)} Concept Wall(s) for {tid}",
            "cleared_topics": cleared_ids,
        }

    if act == "trigger_concept_wall":
        topic_svc = MicroTopicService()
        in_scope = topic_svc.get_in_scope_topics(tid)
        if not in_scope:
            raise HTTPException(status_code=404, detail="No in-scope topics found for student")
        target_topic = in_scope[0]
        mt_id = str(request.value or target_topic["micro_topic_id"])
        db.collection("micro_states").document(tid).collection("topics").document(mt_id).set(
            {
                "state": "LEARNING",
                "consecutive_passes": 0,
                "consecutive_failures": 3,
                "wall_locked": True,
                "updated_at": now_iso,
            },
            merge=True,
        )
        _log_audit("TRIGGER_CONCEPT_WALL", f"Locked Concept Wall on {mt_id} for student {tid}", actor=_admin_actor(current_admin))
        return {"status": True, "message": f"Concept Wall locked on {mt_id} for {tid}"}

    if act == "award_xp":
        pts = int(request.value or 100)
        gam_ref = db.collection("hermes_gamification").document(tid)
        gam_doc = gam_ref.get()
        cur_xp = (gam_doc.to_dict() or {}).get("xp", 0) if gam_doc.exists else 0
        gam_ref.set({"child_id": tid, "xp": cur_xp + pts}, merge=True)
        _ECOSYSTEM_STATE["weekly_points"][tid] = _ECOSYSTEM_STATE["weekly_points"].get(tid, 640) + pts
        _log_audit("AWARD_XP", f"Awarded +{pts} XP & League Points to student {tid}", actor=_admin_actor(current_admin))
        return {"status": True, "message": f"Awarded +{pts} XP to {tid}"}

    if act == "reset_chat_cap":
        today_str = datetime.now().strftime("%Y-%m-%d")
        db.collection("hermes_usage").document(f"{tid}_{today_str}").set(
            {"child_id": tid, "date": today_str, "chat_turns": 0}, merge=True
        )
        _log_audit("RESET_CHAT_CAP", f"Reset daily Hermes chat turns for student {tid}", actor=_admin_actor(current_admin))
        return {"status": True, "message": f"Daily chat turns reset to 0 for {tid}"}

    raise HTTPException(status_code=400, detail=f"Unsupported action: {request.action}")


# ─── Subscription, Plan & Payment Governance ─────────────────────────────────

class PlanUpdateRequest(BaseModel):
    price_inr: Optional[float] = Field(default=None, ge=0, le=100000)
    discount_percentage: Optional[int] = Field(default=None, ge=0, le=90)
    is_active: Optional[bool] = None


def _effective_sub_status(sub: Dict[str, Any]) -> str:
    if not sub or sub.get("plan_id") in (None, "free"):
        return "free"
    status_val = str(sub.get("status") or "active").lower()
    end_raw = sub.get("end_date")
    if status_val == "active" and end_raw:
        try:
            end_dt = datetime.fromisoformat(str(end_raw).replace("Z", "+00:00"))
            if end_dt.tzinfo is None:
                end_dt = end_dt.replace(tzinfo=timezone.utc)
            if end_dt < datetime.now(timezone.utc):
                return "expired"
        except ValueError:
            pass
    return status_val


@router.get("/subscriptions", summary="List all parent & student subscriptions with status filter")
async def list_subscriptions_admin(
    status: Optional[str] = Query(default=None, description="active | expired | pending | cancelled | free"),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.subscription_service import SubscriptionService

    db = get_firestore_client()
    svc = SubscriptionService()
    parents = {d.id: (d.to_dict() or {}) for d in db.collection("parents").stream()}
    children = {d.id: (d.to_dict() or {}) for d in db.collection("children").stream()}
    subs = {d.id: (d.to_dict() or {}) for d in db.collection("subscriptions").stream()}

    rows = []
    for aid, pdata in parents.items():
        sub = subs.get(aid, {})
        rows.append({
            "account_id": aid,
            "account_role": "parent",
            "name": pdata.get("name") or pdata.get("email") or aid,
            "email": pdata.get("email", ""),
            "plan_id": sub.get("plan_id", "free"),
            "plan_name": sub.get("plan_name", "Free Plan"),
            "status": _effective_sub_status(sub),
            "stored_status": sub.get("status", "free"),
            "start_date": sub.get("start_date"),
            "end_date": sub.get("end_date"),
            "auto_renew": bool(sub.get("auto_renew", False)),
            "cancel_at_period_end": bool(sub.get("cancel_at_period_end", False)),
            "amount_paid": sub.get("amount_paid"),
            "payment_id": sub.get("payment_id"),
        })
    for aid, cdata in children.items():
        sub = subs.get(aid, {})
        rows.append({
            "account_id": aid,
            "account_role": "student",
            "name": cdata.get("name") or cdata.get("username") or aid,
            "email": cdata.get("email", ""),
            "parent_id": cdata.get("parent_id", ""),
            "plan_id": sub.get("plan_id", "free"),
            "plan_name": sub.get("plan_name", "Free Plan"),
            "status": _effective_sub_status(sub),
            "stored_status": sub.get("status", "free"),
            "start_date": sub.get("start_date"),
            "end_date": sub.get("end_date"),
            "auto_renew": bool(sub.get("auto_renew", False)),
            "cancel_at_period_end": bool(sub.get("cancel_at_period_end", False)),
            "amount_paid": sub.get("amount_paid"),
            "payment_id": sub.get("payment_id"),
        })

    counts: Dict[str, int] = {"active": 0, "expired": 0, "pending": 0, "cancelled": 0, "free": 0}
    for r in rows:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    if status:
        rows = [r for r in rows if r["status"] == status.lower()]
    rank = {"active": 0, "pending": 1, "cancelled": 2, "expired": 3, "free": 4}
    rows.sort(key=lambda r: (rank.get(r["status"], 5), str(r.get("end_date") or "")), reverse=False)
    page = _page(rows, limit, offset)
    return {"status": True, "status_counts": counts, "total_accounts": len(parents) + len(children), **page}


@router.get("/plans/manage", summary="Get full plan catalog including inactive plans and overrides")
async def get_plans_admin(current_admin: Dict[str, Any] = Depends(get_current_superadmin)) -> Dict[str, Any]:
    from services.subscription_service import PLAN_OVERRIDES_COLLECTION, SubscriptionService

    db = get_firestore_client()
    svc = SubscriptionService()
    overrides = {d.id: (d.to_dict() or {}) for d in db.collection(PLAN_OVERRIDES_COLLECTION).stream()}
    plans = [p.model_dump(mode="json") for p in svc.get_all_plans(include_inactive=True)]
    return {"status": True, "plans": plans, "overrides": overrides}


@router.put("/plans/{plan_id}", summary="Update plan pricing, discount, or availability")
async def update_plan_admin(
    plan_id: str,
    request: PlanUpdateRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.subscription_service import PLAN_OVERRIDES_COLLECTION, SubscriptionService

    svc = SubscriptionService()
    if plan_id not in svc.plans:
        raise HTTPException(status_code=404, detail=f"Unknown plan: {plan_id}")
    if plan_id == "free":
        if request.is_active is False:
            raise HTTPException(status_code=422, detail="The Free plan cannot be deactivated")
        if request.price_inr is not None and request.price_inr > 0:
            raise HTTPException(status_code=422, detail="The Free plan must remain free (₹0)")
    if request.price_inr is None and request.discount_percentage is None and request.is_active is None:
        raise HTTPException(status_code=422, detail="Provide at least one field to update")

    db = get_firestore_client()
    update: Dict[str, Any] = {
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "updated_by": _admin_actor(current_admin),
    }
    if request.price_inr is not None:
        update["price"] = int(round(request.price_inr * 100))
    if request.discount_percentage is not None:
        update["discount_percentage"] = request.discount_percentage
    if request.is_active is not None:
        update["is_active"] = request.is_active
    db.collection(PLAN_OVERRIDES_COLLECTION).document(plan_id).set(update, merge=True)
    _log_audit("UPDATE_PLAN", f"Updated plan {plan_id}: {update}", actor=_admin_actor(current_admin))
    updated = svc.get_plan_by_id(plan_id)
    return {"status": True, "plan": updated.model_dump(mode="json")}


@router.get("/payments/report", summary="Subscription payment totals, status counts & recent transactions")
async def get_payments_report_admin(
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    from services.payment_service import TRANSACTIONS_COLLECTION

    db = get_firestore_client()
    txns = [(d.id, d.to_dict() or {}) for d in db.collection(TRANSACTIONS_COLLECTION).stream()]
    counts: Dict[str, int] = {"completed": 0, "pending": 0, "failed": 0, "refunded": 0}
    collected_paise = 0
    pending_paise = 0
    for _, t in txns:
        st = str(t.get("status") or "pending").lower()
        counts[st] = counts.get(st, 0) + 1
        amt = int(t.get("amount") or 0)
        if st == "completed":
            collected_paise += amt
        elif st == "pending":
            pending_paise += amt
    txns.sort(key=lambda pair: str(pair[1].get("created_at") or ""), reverse=True)
    recent = [
        {
            "transaction_id": tid,
            "account_id": t.get("parent_id"),
            "order_id": t.get("order_id"),
            "payment_id": t.get("payment_id"),
            "plan_id": t.get("plan_id"),
            "amount_inr": round(int(t.get("amount") or 0) / 100.0, 2),
            "currency": t.get("currency", "INR"),
            "status": t.get("status"),
            "created_at": str(t.get("created_at") or ""),
            "completed_at": str(t.get("completed_at") or "") if t.get("completed_at") else None,
        }
        for tid, t in txns
    ]
    page = _page(recent, limit, offset)
    return {
        "status": True,
        "total_transactions": len(txns),
        "status_counts": counts,
        "total_collected_inr": round(collected_paise / 100.0, 2),
        "total_pending_inr": round(pending_paise / 100.0, 2),
        "recent_transactions": page["items"],
        "limit": page["limit"],
        "offset": page["offset"],
    }


# ─── Live PYQ Question Bank CRUD ─────────────────────────────────────────────

@router.get("/questions", summary="List All PYQ Questions with Full Solutions & Metadata")
async def list_all_pyq_questions(
    examId: Optional[str] = Query(default=None),
    subjectId: Optional[str] = Query(default=None),
    search: Optional[str] = Query(default=None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    questions = dataset.get("pyq_questions", [])
    out = []
    for q in questions:
        if examId and examId != "all" and q["examId"].lower() != examId.lower():
            continue
        if subjectId and subjectId != "all" and q["subjectId"].lower() != subjectId.lower():
            continue
        if search:
            sl = search.lower()
            if (
                sl not in q.get("statementHtml", "").lower()
                and sl not in q.get("chapter", "").lower()
                and sl not in q.get("topic", "").lower()
                and sl not in q.get("id", "").lower()
            ):
                continue
        out.append(q)
    page = _page(out, limit, offset)
    return {"status": True, "totalCount": page["total"], "limit": limit, "offset": offset, "questions": page["items"]}


def _normalize_pyq_options(options: List[Dict[str, str]]) -> List[Dict[str, str]]:
    """
    Canonical PYQ option shape is {key, html} (PYQOption model). The admin CMS
    sends {id, text} — storing that verbatim makes every student-side listing
    fail validation (500) until the record is removed.
    """
    normalized = []
    for idx, opt in enumerate(options or []):
        key = opt.get("key") or opt.get("id") or chr(ord("A") + idx)
        html = opt.get("html") or opt.get("textHtml") or opt.get("text") or ""
        normalized.append({"key": str(key), "html": str(html)})
    return normalized


@router.post("/questions", status_code=status.HTTP_201_CREATED, summary="Create New PYQ Question")
async def create_pyq_question(
    request: PYQQuestionUpsertRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    questions = dataset.setdefault("pyq_questions", [])

    q_id = request.id or f"q_{request.examId}_{request.year}_{request.subjectId[:2]}_{uuid.uuid4().hex[:4]}"
    new_q = request.model_dump()
    new_q["id"] = q_id
    new_q["options"] = _normalize_pyq_options(new_q.get("options", []))
    if new_q.get("contentType") not in ("official", "memory_based", "practice"):
        new_q["contentType"] = "practice"
    if not new_q.get("sourceRef"):
        new_q["sourceRef"] = "Manually added via SuperAdmin CMS"
    new_q["hasVideoSolution"] = True
    new_q["videoContentId"] = f"vdo_{q_id}"

    # Replace if ID exists, else prepend
    questions = [q for q in questions if q["id"] != q_id]
    questions.insert(0, new_q)
    dataset["pyq_questions"] = questions
    _save_pyq_dataset(dataset)

    _log_audit("CREATE_PYQ", f"Created PYQ question {q_id} ({request.subject} - {request.chapter})", actor=_admin_actor(current_admin))
    return {"status": True, "message": "PYQ Question saved and hot-reloaded", "question": new_q}


@router.put("/questions/{question_id}", summary="Update Existing PYQ Question")
async def update_pyq_question(
    question_id: str,
    request: PYQQuestionUpsertRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    questions = dataset.get("pyq_questions", [])
    updated = None
    for idx, q in enumerate(questions):
        if q["id"] == question_id:
            patch = request.model_dump()
            patch["options"] = _normalize_pyq_options(patch.get("options", []))
            updated = {**q, **patch, "id": question_id}
            questions[idx] = updated
            break
    if not updated:
        raise HTTPException(status_code=404, detail=f"Question not found: {question_id}")

    dataset["pyq_questions"] = questions
    _save_pyq_dataset(dataset)
    _log_audit("UPDATE_PYQ", f"Updated PYQ question {question_id}", actor=_admin_actor(current_admin))
    return {"status": True, "message": "PYQ Question updated", "question": updated}


@router.delete("/questions/{question_id}", summary="Delete PYQ Question")
async def delete_pyq_question(
    question_id: str,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    questions = dataset.get("pyq_questions", [])
    before = len(questions)
    questions = [q for q in questions if q["id"] != question_id]
    if len(questions) == before:
        raise HTTPException(status_code=404, detail=f"Question not found: {question_id}")

    dataset["pyq_questions"] = questions
    _save_pyq_dataset(dataset)
    _log_audit("DELETE_PYQ", f"Deleted PYQ question {question_id}", actor=_admin_actor(current_admin))
    return {"status": True, "message": f"Deleted {question_id}"}


@router.post("/questions/{question_id}/publish", summary="Publish or unpublish a PYQ")
async def publish_pyq_question(
    question_id: str,
    request: Dict[str, Any],
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    published = bool(request.get("published", True))
    dataset = load_pyq_dataset()
    for q in dataset.get("pyq_questions", []):
        if q["id"] == question_id:
            q["published"] = published
            _save_pyq_dataset(dataset)
            _log_audit("PUBLISH_PYQ" if published else "UNPUBLISH_PYQ", f"{question_id} published={published}", actor=_admin_actor(current_admin))
            return {"status": True, "message": f"Question {'published' if published else 'unpublished'}", "published": published}
    raise HTTPException(status_code=404, detail=f"Question not found: {question_id}")


@router.post("/questions/import-csv", summary="Bulk import PYQs from CSV text")
async def import_pyq_csv(
    request: Dict[str, Any],
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """
    Accepts CSV text with header row. Required columns:
    examId,subjectId,chapterId,topicId,year,statementHtml,correctOption
    Optional: exam,subject,chapter,topic,shift,type,difficulty,optionA..optionD,
    solutionHtml,contentType,sourceRef
    """
    import csv
    import io

    csv_text = request.get("csv") or ""
    if not csv_text.strip():
        raise HTTPException(status_code=400, detail="No CSV content provided.")

    dataset = load_pyq_dataset()
    questions = dataset.setdefault("pyq_questions", [])
    existing_ids = {q["id"] for q in questions}
    imported, skipped, errors = 0, 0, []

    reader = csv.DictReader(io.StringIO(csv_text))
    for i, row in enumerate(reader, start=2):  # header is row 1
        try:
            if not (row.get("statementHtml") or "").strip():
                skipped += 1
                continue
            q_id = (row.get("id") or "").strip() or f"q_{(row.get('examId') or 'jee_main').strip()}_{(row.get('year') or '2024').strip()}_{(row.get('subjectId') or 'gen').strip()[:2]}_{uuid.uuid4().hex[:4]}"
            if q_id in existing_ids:
                skipped += 1
                continue
            options = []
            for key in ("A", "B", "C", "D"):
                text = (row.get(f"option{key}") or "").strip()
                if text:
                    options.append({"key": key, "html": text})
            record = {
                "id": q_id,
                "examId": (row.get("examId") or "jee_main").strip(),
                "exam": (row.get("exam") or "JEE Main").strip(),
                "subjectId": (row.get("subjectId") or "physics").strip(),
                "subject": (row.get("subject") or (row.get("subjectId") or "Physics").title()).strip(),
                "chapterId": (row.get("chapterId") or "general").strip(),
                "chapter": (row.get("chapter") or row.get("chapterId") or "General").strip(),
                "topicId": (row.get("topicId") or "general").strip(),
                "topic": (row.get("topic") or row.get("topicId") or "General").strip(),
                "year": int(row.get("year") or 2024),
                "shift": (row.get("shift") or "").strip(),
                "type": (row.get("type") or "MCQ").strip(),
                "difficulty": (row.get("difficulty") or "medium").strip(),
                "revisionZone": (row.get("revisionZone") or "medium_yield").strip(),
                "statementHtml": row["statementHtml"].strip(),
                "options": options,
                "correctOption": (row.get("correctOption") or "A").strip(),
                "solutionHtml": (row.get("solutionHtml") or "").strip(),
                "contentType": (row.get("contentType") or "practice").strip(),
                "sourceRef": (row.get("sourceRef") or "CSV import via SuperAdmin CMS").strip(),
                "correctMarks": int(row.get("correctMarks") or 4),
                "negativeMarks": int(row.get("negativeMarks") or 1),
                "published": True,
            }
            questions.insert(0, record)
            existing_ids.add(q_id)
            imported += 1
        except Exception as row_err:
            errors.append(f"row {i}: {row_err}")

    if imported:
        _save_pyq_dataset(dataset)
    _log_audit("IMPORT_PYQ_CSV", f"Imported {imported} PYQs ({skipped} skipped, {len(errors)} errors)", actor=_admin_actor(current_admin))
    return {"status": True, "imported": imported, "skipped": skipped, "errors": errors[:10]}


@router.get("/pyq-coverage", summary="PYQ bank coverage & data-quality report")
async def get_pyq_coverage(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Live coverage audit of the PYQ bank: per-exam/year/subject/chapter
    counts, authenticity split, and data-quality gaps. Computed from the
    dataset on every call — never cached or hardcoded."""
    from collections import Counter, defaultdict

    dataset = load_pyq_dataset()
    questions = dataset.get("pyq_questions", [])

    by_exam = Counter(q.get("examId", "unknown") for q in questions)
    exam_year: Dict[str, Counter] = defaultdict(Counter)
    exam_subject: Dict[str, Counter] = defaultdict(Counter)
    exam_chapters: Dict[str, Counter] = defaultdict(Counter)
    content_types = Counter(q.get("contentType", "practice") for q in questions)

    missing_explanation, missing_key, missing_source, unpublished = [], [], [], []
    for q in questions:
        e = q.get("examId", "unknown")
        exam_year[e][str(q.get("year", "?"))] += 1
        exam_subject[e][q.get("subject", "?")] += 1
        exam_chapters[e][q.get("chapter", "?")] += 1
        if not (q.get("solutionHtml") or "").strip():
            missing_explanation.append(q["id"])
        if q.get("type", "MCQ") == "MCQ" and not q.get("correctOption"):
            missing_key.append(q["id"])
        if not (q.get("sourceRef") or "").strip():
            missing_source.append(q["id"])
        if q.get("published") is False:
            unpublished.append(q["id"])

    exams = []
    for e in sorted(by_exam):
        exams.append({
            "examId": e,
            "total": by_exam[e],
            "byYear": dict(sorted(exam_year[e].items())),
            "bySubject": dict(exam_subject[e]),
            "chapterCount": len(exam_chapters[e]),
            "chapters": dict(exam_chapters[e].most_common()),
        })

    return {
        "status": True,
        "totalQuestions": len(questions),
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


@router.get("/pyq-reports", summary="List student PYQ reports")
async def list_pyq_reports(
    status_filter: Optional[str] = Query(default=None, alias="status"),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """Deduplicated report list with resolution status (F048)."""
    db = get_firestore_client()
    by_id: Dict[str, Dict[str, Any]] = {}
    for doc in db.collection("pyq_reports").limit(200).stream():
        by_id[doc.id] = dict(doc.to_dict() or {}, report_id=doc.id)
    from services.cpyqb_ctg_service import _STATE as _CPYQB_STATE2
    for rep in _CPYQB_STATE2.get("pyq_reports", []):
        rid = str(rep.get("report_id") or rep.get("id") or "")
        if rid and rid not in by_id:
            by_id[rid] = dict(rep, report_id=rid)
    reports = list(by_id.values())
    if status_filter and status_filter != "all":
        reports = [r for r in reports if (r.get("status") or "open") == status_filter]
    return {"status": True, "totalCount": len(reports), "reports": reports}


@router.post("/pyq-reports/{report_id}/resolve", summary="Resolve or reject a student PYQ issue report")
async def resolve_pyq_report(
    report_id: str,
    request: dict,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """F048: durable review/resolution workflow for student issue reports."""
    new_status = str(request.get("status") or "").lower()
    if new_status not in ("resolved", "rejected"):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="status must be 'resolved' or 'rejected'",
        )
    admin_note = str(request.get("note") or "").strip()
    if new_status == "resolved" and not admin_note:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="A resolution note is required when marking a report resolved.",
        )
    db = get_firestore_client()
    now_iso = datetime.now(timezone.utc).isoformat()
    actor = _admin_actor(current_admin)
    resolution = {
        "status": new_status,
        "resolution_note": admin_note,
        "resolved_by": actor,
        "resolved_at": now_iso,
        "updated_at": now_iso,
    }

    doc_ref = db.collection("pyq_reports").document(report_id)
    if doc_ref.get().exists:
        doc_ref.update(resolution)
    else:
        # Check the legacy in-memory store before creating a standalone
        # resolution record.
        from services.cpyqb_ctg_service import _STATE as _CPYQB_STATE2
        mem = _CPYQB_STATE2.get("pyq_reports", [])
        found = False
        for rep in mem:
            rid = str(rep.get("report_id") or rep.get("id") or "")
            if rid == report_id:
                rep.update(resolution)
                found = True
                break
        if not found:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Report not found: {report_id}")
        doc_ref.set({"report_id": report_id, **resolution})

    _log_audit(
        "RESOLVE_PYQ_REPORT",
        f"Report {report_id} -> {new_status}",
        actor=actor,
    )
    return {"status": True, "message": f"Report {new_status}", "report_id": report_id, **resolution}


@router.post("/pyq-documents", summary="Upload an official PYQ paper PDF (stored as source reference)")
async def upload_pyq_document(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    """
    Multipart upload is handled manually to keep dependencies minimal:
    send the PDF as the raw request body with X-Filename / X-Exam-Id /
    X-Year / X-Source-Ref headers.
    """
    raise HTTPException(status_code=400, detail="Use POST /api/superadmin/pyq-documents/upload with multipart form data.")


from fastapi import UploadFile, File, Form


@router.post("/pyq-documents/upload", summary="Upload official PYQ paper PDF")
async def upload_pyq_document_multipart(
    file: UploadFile = File(...),
    examId: str = Form(default="jee_main"),
    year: int = Form(default=2024),
    sourceRef: str = Form(default=""),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    if not (file.filename or "").lower().endswith(".pdf"):
        raise HTTPException(status_code=400, detail="Only PDF files are accepted.")
    upload_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "local_data", "uploads", "pyq")
    os.makedirs(upload_dir, exist_ok=True)
    doc_id = f"pyqdoc_{uuid.uuid4().hex[:8]}"
    safe_name = os.path.basename(file.filename or "paper.pdf")
    path = os.path.join(upload_dir, f"{doc_id}_{safe_name}")
    content = await file.read()
    if len(content) > 25 * 1024 * 1024:
        raise HTTPException(status_code=400, detail="PDF too large (max 25 MB).")
    with open(path, "wb") as f:
        f.write(content)
    meta = {
        "document_id": doc_id,
        "filename": safe_name,
        "examId": examId,
        "year": year,
        "sourceRef": sourceRef or f"Uploaded by SuperAdmin ({safe_name})",
        "size_bytes": len(content),
        "uploaded_at": datetime.now(timezone.utc).isoformat(),
        "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official.",
    }
    db = get_firestore_client()
    db.collection("pyq_documents").document(doc_id).set(meta)
    _log_audit("UPLOAD_PYQ_DOC", f"Uploaded {safe_name} ({examId} {year})", actor=_admin_actor(current_admin))
    return {"status": True, "message": "PYQ paper stored as source reference", "document": meta}


@router.get("/pyq-documents", summary="List uploaded PYQ source papers")
async def list_pyq_documents(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    docs = [d.to_dict() for d in db.collection("pyq_documents").limit(200).stream()]
    return {"status": True, "totalCount": len(docs), "documents": docs}


# ─── Flashcards & Colleges Management ────────────────────────────────────────

@router.get("/flashcards", summary="List All Curated & Syllabus Revision Flashcards")
async def list_all_flashcards(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    eco = get_ecosystem_service()
    return {"status": True, "totalCount": len(eco.cards), "cards": eco.cards}


@router.post("/flashcards", status_code=status.HTTP_201_CREATED, summary="Create New Revision Flashcard")
async def create_flashcard(
    request: FlashCardCreateRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    cid = request.cardId or f"rfc_custom_{uuid.uuid4().hex[:6]}"
    card = {
        "cardId": cid,
        "subjectId": request.subjectId.lower(),
        "chapterId": request.chapterId.lower().replace(" ", "_"),
        "chapterName": request.chapterName,
        "topicName": request.topicName,
        "title": request.title,
        "frontText": request.frontText,
        "backFormulaHtml": request.backFormulaHtml,
        "keyTakeaways": request.keyTakeaways,
    }
    CURATED_FLASHCARDS.insert(0, card)
    # GAP-027: durable CMS — the card survives restarts and reaches students.
    try:
        db = get_firestore_client()
        db.collection("curated_flashcards").document(cid).set({**card, "deleted": False})
    except Exception as e:
        logger.error(f"Flashcard persistence failed for {cid}: {e}")
    get_ecosystem_service().reload_dataset()
    _log_audit("CREATE_FLASHCARD", f"Created flashcard {cid}: {request.title}", actor=_admin_actor(current_admin))
    return {"status": True, "message": "Flashcard added to RFC deck", "card": card}


@router.delete("/flashcards/{card_id}", summary="Delete Revision Flashcard")
async def delete_flashcard(
    card_id: str,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    global CURATED_FLASHCARDS
    CURATED_FLASHCARDS[:] = [c for c in CURATED_FLASHCARDS if c["cardId"] != card_id]
    eco = get_ecosystem_service()
    eco.cards = [c for c in eco.cards if c["cardId"] != card_id]
    eco.cards_by_id.pop(card_id, None)
    # GAP-027: tombstone the durable record so the delete survives restarts.
    try:
        db = get_firestore_client()
        db.collection("curated_flashcards").document(card_id).set(
            {"cardId": card_id, "deleted": True, "updated_at": datetime.now(timezone.utc).isoformat()}
        )
    except Exception as e:
        logger.error(f"Flashcard delete persistence failed for {card_id}: {e}")
    _log_audit("DELETE_FLASHCARD", f"Deleted flashcard {card_id}", actor=_admin_actor(current_admin))
    return {"status": True, "message": f"Deleted flashcard {card_id}"}


@router.get("/colleges", summary="List All Colleges & Branch Cutoffs")
async def list_all_colleges(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    colleges = dataset.get("colleges", [])
    return {"status": True, "totalCount": len(colleges), "colleges": colleges}


@router.put("/colleges/{college_id}", summary="Update College Branch Cutoff Ranks")
async def update_college_cutoffs(
    college_id: str,
    request: CollegeCutoffUpdateRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    dataset = load_pyq_dataset()
    colleges = dataset.get("colleges", [])
    target_college = None
    for col in colleges:
        if col["id"] == college_id:
            target_college = col
            for br in col.get("branches", []):
                if br["branchCode"].upper() == request.branchCode.upper():
                    br.setdefault("cutoffs", {})[request.year] = request.cutoffs
                    if request.seats is not None:
                        br["seats"] = request.seats
            break
    if not target_college:
        raise HTTPException(status_code=404, detail=f"College not found: {college_id}")

    _save_pyq_dataset(dataset)
    _log_audit(
        "UPDATE_CUTOFFS",
        f"Updated {request.year} cutoffs for {college_id} ({request.branchCode})",
        actor=_admin_actor(current_admin),
    )
    return {"status": True, "message": "College cutoffs updated", "college": target_college}


# ─── Assessments, Syllabus & System Config ───────────────────────────────────

@router.get("/assessments", summary="List All Custom Tests & Homework Assignments")
async def list_platform_assessments(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    custom_tests = list(_CPYQB_STATE.get("custom_tests", {}).values())
    custom_attempts = [
        v for k, v in _CPYQB_STATE.get("custom_attempts", {}).items() if not k.startswith("by_test_")
    ]
    assignments = list(_ECOSYSTEM_STATE.get("assignments", {}).values())
    return {
        "status": True,
        "custom_tests": custom_tests,
        "custom_attempts": custom_attempts,
        "assignments": assignments,
    }


@router.get("/system-config", summary="Get System Governance Config, SOUL Prompt & Audit Logs")
async def get_system_config(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    return {
        "status": True,
        "config": _SUPERADMIN_STATE["config"],
        "soul_prompt": SOUL_PROMPT,
        # GAP-053: the authoritative view is the durable server event log.
        "audit_logs": _load_audit_events(),
    }


@router.put("/system-config", summary="Update System Governance Config")
async def update_system_config(
    request: SystemConfigUpdateRequest,
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    cfg = _SUPERADMIN_STATE["config"]
    updates = {k: v for k, v in request.model_dump().items() if v is not None}
    # GAP-026: validate and persist durably; the in-memory value is a cache.
    bounds = {
        "free_daily_chat_cap": (1, 100),
        "premium_daily_chat_cap": (1, 500),
        "mastery_threshold_pct": (0.0, 100.0),
        "passes_for_mastery": (1, 10),
        "failures_for_concept_wall": (1, 10),
        "rate_limit_per_minute": (10, 10000),
    }
    for key, (lo, hi) in bounds.items():
        if key in updates and not (lo <= updates[key] <= hi):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=f"{key} must be between {lo} and {hi}",
            )
    cfg.update(updates)
    try:
        db = get_firestore_client()
        db.collection("system_config").document("global").set(
            {"config": cfg, "updated_at": datetime.now(timezone.utc).isoformat()}
        )
    except Exception as e:
        logger.error(f"System config persistence failed: {e}")
    actor = _admin_actor(current_admin)
    _log_audit("UPDATE_SYSTEM_CONFIG", f"Updated system parameters: {updates}", actor=actor)
    return {"status": True, "message": "System configuration updated", "config": cfg}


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
    diag_col = db.collection("diagnostic_tests")
    # GAP-054: honest empty state — GET handlers never create documents.
    tests = []
    for doc in diag_col.stream():
        data = doc.to_dict() or {}
        data.setdefault("test_id", doc.id)
        if status and status != "all" and data.get("status") != status:
            continue
        if exam_type and exam_type != "all" and data.get("exam_type") != exam_type:
            continue
        tests.append(data)
    page = _page(tests, limit, offset)
    return {"status": True, "total": page["total"], "limit": limit, "offset": offset, "tests": page["items"]}


@router.get("/submissions", summary="List All Diagnostic Test Submissions")
async def list_test_submissions(
    exam_type: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    subs_col = db.collection("test_submissions")
    # GAP-054: honest empty state — GET handlers never create documents.
    submissions = []
    for doc in subs_col.stream():
        data = doc.to_dict() or {}
        data.setdefault("test_id", doc.id)
        if exam_type and exam_type != "all" and data.get("exam_type") != exam_type:
            continue
        submissions.append(data)
    page = _page(submissions, limit, offset)
    return {"status": True, "total": page["total"], "limit": limit, "offset": offset, "submissions": page["items"]}


@router.get("/analytics", summary="List AI Diagnostic Analysis Reports")
async def list_ai_analytics_reports(
    exam_type: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    rep_col = db.collection("analytics_reports")
    # GAP-054: honest empty state — GET handlers never create documents.
    reports = []
    for doc in rep_col.stream():
        data = doc.to_dict() or {}
        data.setdefault("analytics_id", doc.id)
        if exam_type and exam_type != "all" and data.get("exam_type") != exam_type:
            continue
        reports.append(data)
    page = _page(reports, limit, offset)
    return {"status": True, "total": page["total"], "limit": limit, "offset": offset, "reports": page["items"]}


@router.get("/schedules", summary="List Personalized Study Schedules")
async def list_personalized_schedules(
    status: Optional[str] = Query(None),
    exam_type: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    db = get_firestore_client()
    sched_col = db.collection("schedules")
    # GAP-054: honest empty state — GET handlers never create documents.
    schedules = []
    for doc in sched_col.stream():
        data = doc.to_dict() or {}
        data.setdefault("schedule_id", doc.id)
        if status and status != "all" and data.get("status") != status:
            continue
        if exam_type and exam_type != "all" and data.get("exam_type") != exam_type:
            continue
        schedules.append(data)
    page = _page(schedules, limit, offset)
    return {"status": True, "total": page["total"], "limit": limit, "offset": offset, "schedules": page["items"]}


@router.get("/workflow-stats", summary="Get Pipeline Workflow Stats")
async def get_workflow_stats(
    current_admin: Dict[str, Any] = Depends(get_current_superadmin),
) -> Dict[str, Any]:
    # GAP-054: aggregate the real collections — no fabricated counters.
    db = get_firestore_client()
    tests_by_status: Dict[str, int] = {}
    try:
        for doc in db.collection("diagnostic_tests").stream():
            st = (doc.to_dict() or {}).get("status") or "unknown"
            tests_by_status[st] = tests_by_status.get(st, 0) + 1
    except Exception as e:
        logger.warning(f"workflow-stats tests aggregation failed: {e}")

    submissions_24h = 0
    try:
        cutoff = datetime.now(timezone.utc) - timedelta(hours=24)
        for doc in db.collection("test_submissions").stream():
            raw = (doc.to_dict() or {}).get("submission_time")
            try:
                ts = parse_datetime_flexible(raw) if raw else None
            except Exception:
                ts = None
            if ts is None:
                continue
            if ts.tzinfo is None:
                ts = ts.replace(tzinfo=timezone.utc)
            if ts >= cutoff:
                submissions_24h += 1
    except Exception as e:
        logger.warning(f"workflow-stats submissions aggregation failed: {e}")

    return {
        "status": True,
        "tests_by_status": tests_by_status,
        "submissions_24h": submissions_24h,
        # Pipeline stage latency is not instrumented yet — reported as null
        # rather than fabricated.
        "pipeline_lag_seconds": None,
    }
