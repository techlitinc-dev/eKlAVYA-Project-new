"""
Parent Dashboard Router

This module defines FastAPI endpoints for parent-facing features including
dashboards, reports, notifications, and goal tracking.

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
from typing import List, Dict, Any, Optional
from datetime import date, datetime, timezone

from fastapi import APIRouter, HTTPException, Depends, Query, status

from models.parent_models import (
    ChildDashboard,
    WeeklyReport,
    EmailScheduleRequest,
    NotificationSettings,
    Goal,
    GoalRequest,
    GoalUpdateRequest
)
from models.child_models import (
    ChildProfileResponse,
    StudentAccountCreateRequest,
    LinkStudentRequestOtp,
    LinkStudentVerifyOtp
)
from services.child_service import ChildService
from services.parent_dashboard_service import ParentDashboardService
from middleware.testing_auth import get_current_user_testing as get_current_user

logger = logging.getLogger(__name__)

router = APIRouter(
    prefix="/api/parent",
    tags=["Parent Dashboard"]
)


def get_parent_service():
    """Dependency to get parent dashboard service."""
    return ParentDashboardService()


def _token_uid(current_user: Any) -> str:
    """Verified identity from the token (MockUserDict is dict-like and str)."""
    if hasattr(current_user, "get"):
        uid = current_user.get("parent_id") or current_user.get("student_id")
        if uid:
            return str(uid)
    return str(current_user)


def _enforce_parent_ownership(parent_id: Optional[str], current_user: Any) -> str:
    """The token identity is authoritative; a query param may confirm but
    never override it (BOLA guard)."""
    token_uid = _token_uid(current_user)
    if parent_id and parent_id != "undefined" and parent_id != token_uid:
        logger.warning(
            f"Parent ownership mismatch: token identity '{token_uid}' "
            f"requested parent_id '{parent_id}' -> 403"
        )
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only access your own account's data.",
        )
    return token_uid


def _enforce_child_ownership(child_id: str, current_user: Any) -> None:
    """Ensure the requested child belongs to the authenticated parent (or IS
    the authenticated student)."""
    token_uid = _token_uid(current_user)
    if token_uid == child_id:
        return
    from utils.firebase_config import get_firestore_client
    doc = get_firestore_client().collection("children").document(child_id).get()
    if not doc.exists:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Child not found")
    if (doc.to_dict() or {}).get("parent_id") != token_uid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only access your own children's data.",
        )


@router.get(
    "/dashboard/{child_id}",
    response_model=ChildDashboard,
    summary="Get child dashboard",
    description="Get comprehensive dashboard overview for a child's progress"
)
async def get_child_dashboard(
    child_id: str,
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Get dashboard overview for a child."""
    try:
        _enforce_child_ownership(child_id, current_user)
        dashboard = service.get_child_dashboard(child_id)
        return dashboard
    except HTTPException:
        raise
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))
    except Exception as e:
        logger.error(f"Error getting dashboard: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to get dashboard"
        )


@router.get(
    "/reports/weekly/{child_id}",
    response_model=WeeklyReport,
    summary="Get weekly progress report",
    description="Get detailed weekly progress report for a child"
)
async def get_weekly_report(
    child_id: str,
    week_start: date = Query(None, description="Week start date (defaults to current week)"),
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Get weekly progress report for a child."""
    try:
        _enforce_child_ownership(child_id, current_user)
        report = service.get_weekly_report(child_id, week_start)
        return report
    except HTTPException:
        raise
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))
    except Exception as e:
        logger.error(f"Error getting weekly report: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to get weekly report"
        )


@router.post(
    "/reports/email-schedule",
    status_code=status.HTTP_201_CREATED,
    summary="Schedule email reports (honest delivery status)",
    description="""
    Persist (idempotently) the parent's report schedule and report the real
    delivery state (GAP-051).

    - The schedule is stored per parent+child+frequency; re-scheduling
      supersedes the previous record (no duplicate jobs).
    - `delivery_status` is `scheduled` only when an email delivery channel
      (SMTP, see GAP-023) is configured; otherwise `configuration_required`
      — the endpoint never claims delivery that cannot happen.
    - Delivery attempts respect the stored quiet hours and write delivery
      log entries.
    """
)
async def schedule_email_reports(
    request: EmailScheduleRequest,
    current_user: str = Depends(get_current_user)
):
    """Schedule automated email reports with honest delivery semantics (GAP-051)."""
    try:
        parent_id = _enforce_parent_ownership(request.parent_id, current_user)
        _enforce_child_ownership(request.child_id, current_user)
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Ownership check failed for email schedule: {e}")
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only schedule reports for your own linked children.",
        )

    from services import delivery_service
    from utils.firebase_config import get_firestore_client

    db = get_firestore_client()
    now_iso = datetime.now(timezone.utc).isoformat()
    quiet_start = request.quiet_hours_start if request.quiet_hours_start is not None else 21
    quiet_end = request.quiet_hours_end if request.quiet_hours_end is not None else 8
    channel_ready = delivery_service.email_delivery_configured()
    delivery_status = "scheduled" if (channel_ready and request.enabled) else (
        "disabled" if not request.enabled else "configuration_required"
    )

    # Idempotency: one active schedule per parent+child+frequency.
    schedules_ref = db.collection("report_schedules")
    existing = list(
        schedules_ref
        .where("parent_id", "==", parent_id)
        .where("child_id", "==", request.child_id)
        .where("frequency", "==", request.frequency)
        .stream()
    )
    schedule_id = None
    for doc in existing:
        doc.reference.update({"superseded": True, "updated_at": now_iso})
        schedule_id = schedule_id or doc.id

    record = {
        "parent_id": parent_id,
        "child_id": request.child_id,
        "email": request.email,
        "frequency": request.frequency,
        "day_of_week": request.day_of_week,
        "enabled": request.enabled,
        "quiet_hours_start": quiet_start,
        "quiet_hours_end": quiet_end,
        "delivery_status": delivery_status,
        "channel": "email" if channel_ready else None,
        "superseded": False,
        "created_at": now_iso,
        "updated_at": now_iso,
    }
    if schedule_id:
        schedules_ref.document(schedule_id).set(record)
        schedule_id_out = schedule_id
    else:
        _, new_doc = schedules_ref.add(record)
        schedule_id_out = new_doc.id

    # Delivery log — every schedule decision is observable.
    db.collection("delivery_logs").add({
        "kind": "report_schedule",
        "schedule_id": schedule_id_out,
        "parent_id": parent_id,
        "child_id": request.child_id,
        "status": delivery_status,
        "detail": "smtp_configured" if channel_ready else "smtp_not_configured",
        "created_at": now_iso,
    })

    return {
        "success": True,
        "schedule_id": schedule_id_out,
        "message": (
            f"Email reports scheduled for {request.email}"
            if delivery_status == "scheduled"
            else (
                "Schedule saved. Email delivery is not configured on this "
                "environment — enable SMTP to activate deliveries."
                if delivery_status == "configuration_required"
                else "Email reports disabled."
            )
        ),
        "frequency": request.frequency,
        "delivery_status": delivery_status,
        "delivery_enabled": delivery_status == "scheduled",
        "quiet_hours": {"start": quiet_start, "end": quiet_end},
    }


@router.get(
    "/notifications/settings",
    response_model=NotificationSettings,
    summary="Get notification settings",
    description="Get notification preferences for parent"
)
async def get_notification_settings(
    parent_id: str = Query(..., description="Parent identifier"),
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Get notification settings for a parent."""
    try:
        parent_id = _enforce_parent_ownership(parent_id, current_user)
        settings = service.get_notification_settings(parent_id)
        return settings
    except Exception as e:
        logger.error(f"Error getting notification settings: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to get notification settings"
        )


@router.put(
    "/notifications/settings",
    response_model=NotificationSettings,
    summary="Update notification settings",
    description="Update notification preferences for parent"
)
async def update_notification_settings(
    settings: NotificationSettings,
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Update notification settings for a parent."""
    try:
        _enforce_parent_ownership(settings.parent_id, current_user)
        # GAP-051: push notifications are out of scope for the supported
        # product (requirements.md) — enabling them must fail honestly
        # instead of silently storing an unsupported preference.
        if settings.push_notifications:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=(
                    "Push notifications are not supported on this platform yet. "
                    "Use email notifications instead."
                ),
            )
        updated_settings = service.update_notification_settings(
            settings.parent_id,
            settings
        )
        return updated_settings
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error updating notification settings: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to update notification settings"
        )


@router.post(
    "/goals/{child_id}",
    response_model=Goal,
    status_code=status.HTTP_201_CREATED,
    summary="Create goal",
    description="Create a new goal for a child"
)
async def create_goal(
    child_id: str,
    request: GoalRequest,
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Create a new goal for a child."""
    try:
        _enforce_child_ownership(child_id, current_user)
        # Ensure child_id matches
        request.child_id = child_id
        goal = service.create_goal(current_user, request)
        return goal
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error creating goal: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to create goal"
        )


@router.get(
    "/goals/{child_id}",
    response_model=List[Goal],
    summary="Get goals",
    description="Get all goals for a child"
)
async def get_goals(
    child_id: str,
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Get all goals for a child."""
    try:
        _enforce_child_ownership(child_id, current_user)
        goals = service.get_goals(child_id)
        return goals
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Error getting goals: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to get goals"
        )


@router.put(
    "/goals/{child_id}/{goal_id}",
    response_model=Goal,
    summary="Update goal",
    description="Update an existing goal"
)
async def update_goal(
    child_id: str,
    goal_id: str,
    updates: GoalUpdateRequest,
    service: ParentDashboardService = Depends(get_parent_service),
    current_user: str = Depends(get_current_user)
):
    """Update an existing goal."""
    try:
        _enforce_child_ownership(child_id, current_user)
        goal = service.update_goal(goal_id, updates)
        return goal
    except HTTPException:
        raise
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(e))
    except Exception as e:
        logger.error(f"Error updating goal: {e}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to update goal"
        )


@router.get(
    "/of-child/{child_id}",
    summary="Get the parent linked to a child",
    description=(
        "Returns the verified parent's basic profile for a student. "
        "Accessible only to the student themself or the owning parent."
    ),
)
async def get_parent_of_child(
    child_id: str,
    current_user: Any = Depends(get_current_user),
) -> Dict[str, Any]:
    """Resolve the Parent UID -> profile side of the Parent-Student relationship."""
    _enforce_child_ownership(child_id, current_user)
    from utils.firebase_config import get_firestore_client
    db = get_firestore_client()
    child_doc = db.collection("children").document(child_id).get()
    parent_id = (child_doc.to_dict() or {}).get("parent_id") if child_doc.exists else None
    if not parent_id:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No parent is linked to this student account.",
        )
    parent_doc = db.collection("parents").document(parent_id).get()
    if not parent_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="The linked parent profile could not be found.",
        )
    pdata = parent_doc.to_dict() or {}
    return {
        "parent_id": parent_id,
        "name": pdata.get("name"),
        "email": pdata.get("email_address") or pdata.get("email"),
    }


@router.get(
    "/children",
    response_model=List[ChildProfileResponse],
    summary="List all linked children for parent",
    description="Retrieve all children profiles linked to the current parent account."
)
async def list_parent_children(
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user)
) -> List[ChildProfileResponse]:
    """Retrieve all linked children."""
    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    return ChildService.get_children_for_parent(effective_parent_id)


@router.post(
    "/children/create",
    response_model=ChildProfileResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create new student account under parent (Option A)",
    description="Register a new student account with hashed password and link to the parent."
)
async def create_student_account_endpoint(
    request: StudentAccountCreateRequest,
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user)
) -> ChildProfileResponse:
    """Create a new student account."""
    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    return ChildService.create_student_account(effective_parent_id, request)


@router.post(
    "/children/link/request-otp",
    summary="Request OTP to link existing student (Option B Step 1)",
    description="Checks student eligibility, checks no prior parent link, and sends 6-digit OTP."
)
async def request_student_link_otp_endpoint(
    payload: LinkStudentRequestOtp,
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user)
) -> Dict[str, Any]:
    """Request linking OTP."""
    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    return ChildService.request_student_link_otp(effective_parent_id, payload.student_email)


@router.post(
    "/children/link/verify-otp",
    summary="Verify OTP and link existing student (Option B Step 2)",
    description="Validates OTP and links existing student account to the parent."
)
async def verify_student_link_otp_endpoint(
    payload: LinkStudentVerifyOtp,
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user)
) -> Dict[str, Any]:
    """Verify linking OTP and link student."""
    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    return ChildService.verify_student_link_otp(
        effective_parent_id, payload.student_email, payload.otp
    )


@router.post(
    "/children/{child_id}/unlink",
    summary="Unlink student from parent account",
    description="Removes parent-child relationship while preserving student account, tests, and academic progress."
)
async def unlink_child_endpoint(
    child_id: str,
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user)
) -> Dict[str, Any]:
    """Unlink student from parent account."""
    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    return ChildService.unlink_child(effective_parent_id, child_id)


@router.post(
    "/children/{child_id}/reset-credentials",
    summary="Reset student password from parent account",
    description="Allows an authenticated owning parent to reset their child's login password.",
)
async def reset_child_credentials_endpoint(
    child_id: str,
    parent_id: Optional[str] = Query(None),
    current_user: Any = Depends(get_current_user),
) -> Dict[str, Any]:
    """Verify parent ownership, generate a new temporary student password, and update Firestore."""
    import secrets
    import string
    from utils.firebase_config import get_firestore_client
    from utils.password_utils import hash_password

    effective_parent_id = _enforce_parent_ownership(parent_id, current_user)
    db = get_firestore_client()
    child_ref = db.collection("children").document(child_id)
    child_doc = child_ref.get()
    if not child_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Child profile not found: {child_id}",
        )
    child_data = child_doc.to_dict() or {}
    if child_data.get("parent_id") != effective_parent_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to reset this student's credentials.",
        )

    alphabet = string.ascii_letters + string.digits
    temp_password = "".join(secrets.choice(alphabet) for _ in range(10))
    child_ref.update({"password_hash": hash_password(temp_password)})

    # Best-effort email notification to parent if configured
    try:
        parent_doc = db.collection("parents").document(effective_parent_id).get()
        parent_email = ((parent_doc.to_dict() or {}).get("email") or "").strip() if parent_doc.exists else ""
        if parent_email:
            from services import delivery_service
            provider = delivery_service.build_email_provider()
            if provider is not None:
                username = child_data.get("username") or child_id
                provider.send(
                    to=parent_email,
                    subject="eKlAVYA Student Credentials Reset",
                    body=(
                        f"Password reset for student '{username}'. "
                        f"New temporary password: {temp_password}"
                    ),
                )
    except Exception as exc:
        logger.warning(f"Optional credential reset email failed for {child_id}: {exc}")

    return {
        "status": True,
        "message": "Student credentials reset successfully.",
        "child_id": child_id,
        "username": child_data.get("username") or "",
        "temporary_password": temp_password,
    }
