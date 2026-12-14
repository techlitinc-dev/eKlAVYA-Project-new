"""
Study Materials Router

Endpoints that power the Recommended Resources section of the Student Study
Schedule page: dynamic topic-based material resolution, material content,
practice grading and completion tracking.

All endpoints require a verified Bearer JWT (same policy as the MARKS
ecosystem router). Students may only read/write their own progress; parents
get read-only access for their linked children.

Endpoints:
- GET  /api/study-materials/resolve               — materials for a scheduled topic
- GET  /api/study-materials/material/{id}         — full material content
- GET  /api/study-materials/progress              — student's completion map
- POST /api/study-materials/progress              — view/complete/uncomplete a material
- POST /api/study-materials/practice/{set}/submit — grade a practice attempt

Author: eKlAVYA Backend
Version: 1.0.0
"""

import logging
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from pydantic import BaseModel, Field

from services.study_materials_service import get_study_materials_service

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/study-materials", tags=["Study Materials"])


# ─── Auth (identical policy to routers/marks_router.py) ─────────────────────

def _principal_from_authorization(authorization: Optional[str]) -> Dict[str, Any]:
    """
    Verify the Bearer token and return the authenticated principal.

    Identity comes ONLY from the verified JWT. Missing, malformed, expired or
    otherwise invalid tokens are rejected with 401 — a token string is never
    treated as a raw user ID, and there is no unauthenticated fallback.
    """
    from services import token_service

    if not authorization or not authorization.strip().lower().startswith("bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please log in.",
        )
    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please log in.",
        )
    try:
        payload = token_service.verify_token(token)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token. Please log in again.",
        )

    role = payload.get("role") or ("student" if payload.get("is_student") else "parent")
    if role == "student":
        uid = payload.get("child_id") or payload.get("student_id")
    elif role == "superadmin":
        uid = payload.get("admin_id") or payload.get("email") or payload.get("parent_id")
    else:
        uid = payload.get("parent_id")
    if not uid:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid token: missing identity claim.",
        )
    return {"uid": str(uid), "role": role, "payload": payload}


def _linked_child_ids(parent_id: str) -> set:
    """Child IDs linked to a parent. Fails closed on any lookup error."""
    try:
        from services.child_service import ChildService

        children = ChildService.get_children_for_parent(parent_id) or []
        ids = set()
        for c in children:
            cid = c.get("child_id") if isinstance(c, dict) else getattr(c, "child_id", None)
            if cid:
                ids.add(str(cid))
        return ids
    except Exception as exc:
        logger.warning(f"Linked-children lookup failed for {parent_id}: {exc}")
        return set()


def _authorize_student_target(principal: Dict[str, Any], target_id: str) -> str:
    """Resolve and authorise the target student id for the principal."""
    target = str(target_id or "").strip()
    if not target:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="student_id is required.",
        )
    role = principal.get("role")
    uid = principal.get("uid")
    if role == "student":
        if target != uid:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Students can only access their own study materials.",
            )
    elif role == "parent":
        if target not in _linked_child_ids(uid):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Child is not linked to this parent account.",
            )
    return target


def get_principal(authorization: Optional[str] = Header(None)) -> Dict[str, Any]:
    return _principal_from_authorization(authorization)


# ─── Request models ──────────────────────────────────────────────────────────

class ProgressIn(BaseModel):
    student_id: str = Field(..., description="Student whose progress is updated")
    material_id: str = Field(..., description="Material opened/completed")
    action: str = Field(default="view", pattern="^(view|complete|uncomplete)$")
    time_spent_min: int = Field(default=0, ge=0, le=1440)


class PracticeSubmitIn(BaseModel):
    answers: Dict[str, Any] = Field(
        default_factory=dict,
        description="Map of question_id -> chosen option key or numerical value",
    )


# ─── Endpoints ───────────────────────────────────────────────────────────────

@router.get(
    "/resolve",
    summary="Resolve study materials for a scheduled topic",
    description="""
    Returns the curated material collection for one scheduled topic:
    study notes, video lectures, NCERT textbook/exemplar links, practice
    question sets and revision materials matched dynamically by exam,
    subject and topic/micro-topics. Materials whose source URLs cannot be
    opened are flagged `available: false`.
    """,
)
async def resolve_materials(
    exam_type: str = Query(..., description="JEE_MAIN | JEE_ADVANCED | NEET | MHT_CET"),
    subject: str = Query(..., description="Scheduled topic subject"),
    topic: str = Query(..., description="Scheduled topic name"),
    subtopics: Optional[List[str]] = Query(default=None),
    student_id: Optional[str] = Query(default=None),
    principal: Dict[str, Any] = Depends(get_principal),
) -> Dict[str, Any]:
    target = _authorize_student_target(principal, student_id) if student_id else None
    service = get_study_materials_service()
    result = service.resolve_topic_materials(
        exam_type=exam_type, subject=subject, topic=topic,
        subtopics=subtopics or [], student_id=target,
    )
    return {"success": True, "data": result}


@router.get(
    "/material/{material_id}",
    summary="Get a single material with full content",
)
async def get_material(
    material_id: str,
    principal: Dict[str, Any] = Depends(get_principal),
) -> Dict[str, Any]:
    service = get_study_materials_service()
    material = service._by_id.get(material_id)
    if not material:
        raise HTTPException(status_code=404, detail="Material not found.")
    available = None
    if material.source_url:
        available = service._check_url(material.source_url)
    return {
        "success": True,
        "data": material.public_dict(include_answers=False, available=available),
    }


@router.get(
    "/progress",
    summary="Get completion map for a student",
)
async def get_progress(
    student_id: str = Query(...),
    principal: Dict[str, Any] = Depends(get_principal),
) -> Dict[str, Any]:
    target = _authorize_student_target(principal, student_id)
    service = get_study_materials_service()
    return {"success": True, "data": {"progress": service.get_progress(target)}}


@router.post(
    "/progress",
    summary="Track material view / completion",
)
async def update_progress(
    payload: ProgressIn,
    principal: Dict[str, Any] = Depends(get_principal),
) -> Dict[str, Any]:
    if principal.get("role") != "student":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the student account can update completion status.",
        )
    target = _authorize_student_target(principal, payload.student_id)
    service = get_study_materials_service()
    try:
        entry = service.update_progress(
            target, payload.material_id, action=payload.action,
            time_spent_min=payload.time_spent_min,
        )
    except KeyError as exc:
        raise HTTPException(status_code=404, detail=str(exc))
    return {"success": True, "data": entry}


@router.post(
    "/practice/{set_id}/submit",
    summary="Submit practice answers and receive graded solutions",
)
async def submit_practice(
    set_id: str,
    payload: PracticeSubmitIn,
    principal: Dict[str, Any] = Depends(get_principal),
) -> Dict[str, Any]:
    if principal.get("role") != "student":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the student account can submit practice answers.",
        )
    service = get_study_materials_service()
    try:
        result = service.grade_practice_set(set_id, payload.answers)
    except KeyError as exc:
        raise HTTPException(status_code=404, detail=str(exc))
    return {"success": True, "data": result}
