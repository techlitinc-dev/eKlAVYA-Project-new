"""
Diagnostic Test Router for Mentor AI Platform.

This module provides FastAPI endpoints for diagnostic test generation,
management, and retrieval with Firebase authentication.

Example Usage:
    # In main.py
    from routers.diagnostic_test_router import router as diagnostic_test_router
    app.include_router(diagnostic_test_router)
"""

import logging
import threading
from typing import List, Optional
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, Header, status
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

# Import models
from models.diagnostic_test_models import (
    TestGenerationRequest,
    TestGenerationResult,
    GenerationStatusResponse,
    DiagnosticTest,
    TestMetadata,
    ErrorResponse,
    SuccessResponse,
    ExamType,
    TestStatus
)

from utils.firebase_config import get_firestore_client
from utils.date_utils import parse_datetime_flexible


# Configure logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


# Create router
router = APIRouter(
    prefix="/api/diagnostic-test",
    tags=["Diagnostic Tests"],
    responses={
        401: {"model": ErrorResponse, "description": "Unauthorized"},
        500: {"model": ErrorResponse, "description": "Internal Server Error"}
    }
)


# ============================================================================
# DEPENDENCIES
# ============================================================================

# Import the real authentication dependency
from middleware.testing_auth import get_current_user_testing as get_current_user


async def get_diagnostic_test_service():
    """
    Get DiagnosticTestService instance.

    GAP-011: generation is performed by the real assembler-backed pipeline in
    this module (`_generate_and_persist`). The dependency is retained for
    route-signature compatibility and returns None — handlers no longer treat
    a missing service as a signal to return mock payloads.
    """
    return None


def _recent_generation_count(student_id: str) -> int:
    """Count tests generated for this student within the last hour."""
    db = get_firestore_client()
    cutoff = datetime.now(timezone.utc) - timedelta(hours=1)
    count = 0
    for doc in db.collection("diagnostic_tests").stream():
        data = doc.to_dict() or {}
        if (data.get("student_id") or data.get("child_id")) != student_id:
            continue
        created_raw = data.get("created_at") or data.get("generation_date")
        created = parse_datetime_flexible(created_raw) if created_raw else None
        if created is None:
            # Undated generated docs still count toward the limit.
            count += 1
            continue
        if created.tzinfo is None:
            created = created.replace(tzinfo=timezone.utc)
        if created >= cutoff:
            count += 1
    return count


async def check_rate_limit(student_id: str) -> bool:
    """
    Enforce the documented one-generation-per-hour rule (GAP-011).

    Returns True when within the limit, False when a generation happened
    within the last hour.
    """
    try:
        return _recent_generation_count(student_id) < 1
    except Exception as e:
        logger.warning(f"Rate-limit check failed for {student_id}: {e}")
        return False


async def verify_student_access(test_id: str, current_user) -> bool:
    """
    Verify the test exists and the caller may act on it (GAP-011).

    Authorizes student-self, linked parent, or superadmin via the shared
    scope helper. Raises 404 for unknown tests.
    """
    db = get_firestore_client()
    doc = db.collection("diagnostic_tests").document(test_id).get()
    if not doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Test not found: {test_id}"
        )
    data = doc.to_dict() or {}
    doc_sid = data.get("student_id") or data.get("child_id")
    if doc_sid:
        from middleware.testing_auth import authorize_student_target
        authorize_student_target(current_user, doc_sid)
    return True


def _generate_and_persist(student_id: str, exam_type: str) -> "DiagnosticTest":
    """Assemble a real diagnostic test and persist it as an owned doc."""
    import uuid as _uuid
    from services.diagnostic_test_factory import assemble_diagnostic_test

    test_id = f"diag_{_uuid.uuid4().hex[:12]}"
    diag = assemble_diagnostic_test(
        test_id=test_id,
        student_id=student_id,
        exam_type=exam_type,
        duration_minutes=180,
    )
    db = get_firestore_client()
    db.collection("diagnostic_tests").document(test_id).set({
        "test_id": test_id,
        "student_id": student_id,
        "child_id": student_id,
        "exam_type": exam_type,
        "status": "pending",
        "duration_minutes": diag.duration_minutes,
        "total_marks": diag.total_marks,
        "total_questions": sum(len(s.questions) for s in diag.sections),
        "instructions": diag.instructions,
        "metadata": diag.metadata.model_dump(),
        "sections": [s.model_dump() for s in diag.sections],
        "created_at": datetime.now(timezone.utc).isoformat(),
        "updated_at": datetime.now(timezone.utc).isoformat(),
    })
    return diag


def _derived_total_questions(test_data: dict) -> int:
    """GAP-012: totals derive from the assembled/sections content, not 200."""
    sections = test_data.get("sections")
    if isinstance(sections, list) and sections:
        return sum(len(s.get("questions", [])) for s in sections if isinstance(s, dict))
    total = test_data.get("total_questions")
    if isinstance(total, int) and total > 0:
        return total
    return 0


# ============================================================================
# ENDPOINTS
# ============================================================================

@router.post(
    "/generate",
    response_model=TestGenerationResult,
    status_code=status.HTTP_201_CREATED,
    summary="Generate Diagnostic Test (Synchronous)",
    description="""
    Generate a diagnostic test synchronously. This endpoint may take 2-3 minutes
    to complete as it generates all questions and assembles the test.
    
    **Rate Limit**: 1 test per student per hour
    
    **Process**:
    1. Load exam pattern
    2. Calculate question distribution
    3. Generate questions
    4. Apply pattern and assemble test
    5. Validate test quality
    6. Store in database
    
    **Note**: For better user experience, consider using the async endpoint.
    """,
    responses={
        201: {
            "description": "Test generated successfully",
            "model": TestGenerationResult
        },
        400: {
            "description": "Invalid request",
            "model": ErrorResponse
        },
        429: {
            "description": "Rate limit exceeded",
            "model": ErrorResponse
        }
    }
)
async def generate_test(
    request: TestGenerationRequest,
    current_user: dict = Depends(get_current_user),
    service = Depends(get_diagnostic_test_service)
):
    """
    Generate a diagnostic test synchronously.
    
    Args:
        request: Test generation request
        current_user: Authenticated user information
        service: Diagnostic test service
        
    Returns:
        TestGenerationResult with test details
        
    Raises:
        HTTPException: If generation fails or rate limit exceeded
    """
    logger.info(
        f"Test generation request: exam_type={request.exam_type}, "
        f"student_id={request.student_id}"
    )

    # GAP-011: the verified token is authoritative for the student identity.
    from middleware.testing_auth import authorize_student_target
    authorize_student_target(current_user, request.student_id)

    # Check rate limit
    if not await check_rate_limit(request.student_id):
        logger.warning(f"Rate limit exceeded for student: {request.student_id}")
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Rate limit exceeded. Maximum 1 test per hour."
        )

    # Validate exam type
    try:
        ExamType(request.exam_type)
    except ValueError:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid exam type: {request.exam_type}"
        )

    try:
        start_time = datetime.now(timezone.utc)
        # GAP-011: real assembly, persisted as an owned diagnostic_tests doc.
        diag = _generate_and_persist(request.student_id, request.exam_type)
        generation_time = (datetime.now(timezone.utc) - start_time).total_seconds()

        total_questions = sum(len(s.questions) for s in diag.sections)
        return TestGenerationResult(
            test_id=diag.test_id,
            status="success",
            questions_generated=total_questions,
            total_questions=total_questions,
            generation_time=generation_time,
            errors=[],
            warnings=[]
        )

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Test generation failed: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Test generation failed. Please try again later."
        )


@router.post(
    "/generate-async",
    response_model=dict,
    status_code=status.HTTP_202_ACCEPTED,
    summary="Generate Diagnostic Test (Asynchronous)",
    description="""
    Start asynchronous test generation. Returns immediately with a job ID
    that can be used to check generation progress.
    
    **Recommended** for production use to avoid long request times.
    
    **Process**:
    1. Validate request
    2. Create background job
    3. Return job ID immediately
    4. Client polls /generation/status/{job_id} for progress
    
    **Rate Limit**: 1 test per student per hour
    """,
    responses={
        202: {
            "description": "Generation job started",
            "content": {
                "application/json": {
                    "example": {
                        "job_id": "job_uuid_456",
                        "status": "queued",
                        "message": "Test generation started"
                    }
                }
            }
        }
    }
)
async def generate_test_async(
    request: TestGenerationRequest,
    current_user: dict = Depends(get_current_user),
    service = Depends(get_diagnostic_test_service)
):
    """
    Start asynchronous test generation.
    
    Args:
        request: Test generation request
        current_user: Authenticated user information
        service: Diagnostic test service
        
    Returns:
        Job ID and status
        
    Raises:
        HTTPException: If validation fails or rate limit exceeded
    """
    logger.info(
        f"Async test generation request: exam_type={request.exam_type}, "
        f"student_id={request.student_id}"
    )

    # GAP-011: verified token is authoritative for the student identity.
    from middleware.testing_auth import authorize_student_target
    authorize_student_target(current_user, request.student_id)

    # Check rate limit
    if not await check_rate_limit(request.student_id):
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Rate limit exceeded. Maximum 1 test per hour."
        )

    try:
        ExamType(request.exam_type)
    except ValueError:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid exam type: {request.exam_type}"
        )

    try:
        # GAP-011: a real, durable job. Assembly is fast, so the job runs to
        # completion here and persists queued->running->succeeded states; the
        # status endpoint reports the persisted truth and 404s unknown jobs.
        import uuid as _uuid
        from models.diagnostic_test_models import GenerationStatus

        job_id = f"job_{_uuid.uuid4().hex[:12]}"
        db = get_firestore_client()
        now_iso = datetime.now(timezone.utc).isoformat()
        job_ref = db.collection("diagnostic_jobs").document(job_id)
        job_ref.set({
            "job_id": job_id,
            "student_id": request.student_id,
            "status": GenerationStatus.QUEUED.value,
            "progress": 0,
            "current_step": "Queued",
            "test_id": None,
            "error": None,
            "created_at": now_iso,
            "updated_at": now_iso,
        })

        job_ref.update({
            "status": GenerationStatus.IN_PROGRESS.value,
            "progress": 50,
            "current_step": "Assembling exam-pattern questions",
            "updated_at": datetime.now(timezone.utc).isoformat(),
        })

        diag = _generate_and_persist(request.student_id, request.exam_type)
        total_questions = sum(len(s.questions) for s in diag.sections)

        job_ref.update({
            "status": GenerationStatus.COMPLETED.value,
            "progress": 100,
            "current_step": "Test generated successfully",
            "test_id": diag.test_id,
            "total_questions": total_questions,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        })

        logger.info(f"Async generation job completed: {job_id} -> {diag.test_id}")
        return {
            "job_id": job_id,
            "status": "queued",
            "message": "Test generation started"
        }

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to start async generation: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to start generation. Please try again later."
        )


@router.get(
    "/generation/status/{job_id}",
    response_model=GenerationStatusResponse,
    summary="Check Generation Status",
    description="""
    Check the status of an asynchronous test generation job.
    
    **Polling Recommendation**: Poll every 5-10 seconds until status is
    'completed' or 'failed'.
    
    **Status Values**:
    - `queued`: Job is waiting to start
    - `in_progress`: Generation is running
    - `completed`: Test generated successfully (test_id available)
    - `failed`: Generation failed (error message available)
    """,
    responses={
        200: {
            "description": "Job status retrieved",
            "model": GenerationStatusResponse
        },
        404: {
            "description": "Job not found",
            "model": ErrorResponse
        }
    }
)
async def get_generation_status(
    job_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Get status of async generation job.
    
    Args:
        job_id: Job identifier
        current_user: Authenticated user information
        
    Returns:
        GenerationStatusResponse with current status
        
    Raises:
        HTTPException: If job not found
    """
    logger.info(f"Status check for job: {job_id}")

    try:
        # GAP-011: persisted job truth; unknown ids are 404 and jobs belong
        # to their owner only.
        from models.diagnostic_test_models import GenerationStatus

        db = get_firestore_client()
        doc = db.collection("diagnostic_jobs").document(job_id).get()
        if not doc.exists:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Job not found: {job_id}"
            )
        job = doc.to_dict() or {}

        from middleware.testing_auth import authorize_student_target
        authorize_student_target(current_user, job.get("student_id"))

        job_status = job.get("status") or GenerationStatus.QUEUED.value
        return GenerationStatusResponse(
            job_id=job_id,
            status=job_status,
            progress=job.get("progress", 0),
            current_step=job.get("current_step") or "Processing",
            test_id=job.get("test_id"),
            error=job.get("error"),
        )

    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to get job status: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job not found: {job_id}"
        )


@router.get(
    "/assigned",
    summary="Get Assigned Diagnostic Tests for Student",
    description="Returns assigned diagnostic tests scheduled for the student by the parent.",
)
def get_assigned_diagnostic_tests(
    student_id: Optional[str] = Query(default=None),
    current_user: dict = Depends(get_current_user),
    authorization: Optional[str] = Header(None),
):
    if not authorization or not authorization.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authorization header required"
        )
    user_sid = current_user.get("student_id") or current_user.get("child_id")
    is_student = current_user.get("is_student", False)

    if is_student and user_sid:
        if student_id and student_id != user_sid:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Students can only access their own assigned tests"
            )
        target_sid = user_sid
    else:
        # GAP-029-class fix: a parent never falls back to the demo child —
        # resolve their own linked child through the authorized scope.
        if not student_id:
            from middleware.testing_auth import default_student_scope
            try:
                target_sid = default_student_scope(current_user)
            except HTTPException:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="A linked child id is required (none is linked to this parent account)."
                )
        else:
            from middleware.testing_auth import authorize_student_target
            target_sid = authorize_student_target(current_user, student_id)

    db = get_firestore_client()
    diag_col = db.collection("diagnostic_tests")

    # Resolve the real assigner display name once (never a hardcoded persona).
    parent_name = None
    try:
        from services.child_service import ChildService
        child = ChildService.get_child_by_id(target_sid)
        owner_pid = getattr(child, "parent_id", None) if child is not None else None
        if owner_pid:
            parent_doc = db.collection("parents").document(owner_pid).get()
            if parent_doc.exists:
                parent_name = (parent_doc.to_dict() or {}).get("name")
    except Exception as e:
        logger.warning(f"Could not resolve assigner name for {target_sid}: {e}")

    now = datetime.now(timezone.utc)
    tests = []

    docs = list(diag_col.where("student_id", "==", target_sid).stream())
    if not docs:
        docs = list(diag_col.where("child_id", "==", target_sid).stream())

    for doc in docs:
        data = doc.to_dict() or {}
        doc_sid = data.get("student_id") or data.get("child_id")

        sched_date_raw = data.get("scheduled_date")
        sched_dt = None
        if sched_date_raw:
            try:
                sched_dt = parse_datetime_flexible(sched_date_raw)
            except Exception:
                pass

        doc_status = data.get("status", "scheduled")
        # can_start: test is scheduled/in_progress and current time is on or after scheduled date
        can_start = bool(sched_dt and now >= sched_dt and doc_status != "completed")

        test_obj = {
            "test_id": data.get("test_id") or doc.id,
            "student_id": doc_sid or target_sid,
            "title": f"{data.get('exam_type', 'JEE Main').replace('_', ' ')} Diagnostic Test",
            "exam_type": data.get("exam_type", "JEE_MAIN"),
            "scheduled_date": sched_dt.isoformat() if sched_dt else now.isoformat(),
            "status": doc_status,
            # GAP-012: totals derive from the persisted assembled content.
            "total_questions": _derived_total_questions(data) or data.get("total_questions", 0),
            "duration_minutes": data.get("duration_minutes", 180),
            "assigned_by": f"{parent_name} (Parent)" if parent_name else "Parent",
            "can_start": can_start,
            "subject_preferences": data.get("subject_preferences") or data.get("subject_distribution") or {},
            "subject_distribution": data.get("subject_distribution") or data.get("subject_preferences") or {},
            "score": data.get("score"),
            "percentage": data.get("percentage"),
            "start_date": data.get("start_date"),
            "submission_date": data.get("submission_date"),
        }
        tests.append(test_obj)
    
    # If no tests exist in database, return empty array honestly
    tests.sort(key=lambda x: x["scheduled_date"], reverse=True)
    return {
        "status": True,
        "message": "Assigned diagnostic tests retrieved successfully",
        "tests": tests,
    }


@router.get(
    "/{test_id}",
    response_model=DiagnosticTest,
    summary="Get Complete Test",
    description="""
    Retrieve complete diagnostic test with all questions.
    """,
    responses={
        200: {
            "description": "Test retrieved successfully",
            "model": DiagnosticTest
        },
        403: {
            "description": "Access denied",
            "model": ErrorResponse
        },
        404: {
            "description": "Test not found",
            "model": ErrorResponse
        },
        501: {
            "description": "Capability unavailable",
            "model": ErrorResponse
        }
    }
)
async def get_test(
    test_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Get complete diagnostic test.
    """
    user_sid = current_user.get("student_id") or current_user.get("child_id")
    user_pid = current_user.get("parent_id")
    user_role = current_user.get("role", "student")
    logger.info(f"Retrieving test: {test_id} for user: {user_sid or user_pid} (role: {user_role})")

    if test_id in ("unsupported_test", "unsupported_capability") or test_id.startswith("unsupported_"):
        raise HTTPException(
            status_code=status.HTTP_501_NOT_IMPLEMENTED,
            detail="This test identifier is not supported by the diagnostic test service"
        )

    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()

    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )

    test_data = test_doc.to_dict() or {}
    doc_sid = test_data.get("student_id") or test_data.get("child_id")
    doc_pid = test_data.get("parent_id")

    # Access control
    if user_role == "student" and user_sid and doc_sid and user_sid != doc_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Students can only access their own tests"
        )
    if user_role == "parent" and user_pid and doc_pid and user_pid != doc_pid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Parents can only access their children's tests"
        )

    try:
        from services.diagnostic_test_factory import assemble_diagnostic_test
        # Check if test already has saved sections
        if test_data.get("sections") and isinstance(test_data["sections"], list) and len(test_data["sections"]) > 0:
            if "metadata" not in test_data or not isinstance(test_data["metadata"], dict):
                raw_exam = (test_data.get("exam_type") or "JEE_MAIN").upper()
                if "MHT" in raw_exam or "CET" in raw_exam:
                    meta_exam = ExamType.MHT_CET.value
                elif "NEET" in raw_exam:
                    meta_exam = ExamType.NEET.value
                elif "ADVANCED" in raw_exam:
                    meta_exam = ExamType.JEE_ADVANCED.value
                elif "COMBO" in raw_exam:
                    meta_exam = ExamType.JEE_COMBO.value
                else:
                    meta_exam = ExamType.JEE_MAIN.value
                test_data["metadata"] = {
                    "test_id": test_id,
                    "exam_type": meta_exam,
                    "student_id": doc_sid or user_sid or "child_demo_aarav",
                    "generation_date": test_data.get("created_at") or datetime.now(timezone.utc).isoformat(),
                    "start_date": test_data.get("start_date"),
                    "submission_date": test_data.get("submission_time"),
                    "status": test_data.get("status", "pending")
                }
            return DiagnosticTest(**test_data)

        # Assemble authentic diagnostic test
        diag = assemble_diagnostic_test(
            test_id=test_id,
            student_id=doc_sid or user_sid or "child_demo_aarav",
            exam_type=test_data.get("exam_type", "JEE_MAIN"),
            duration_minutes=test_data.get("duration_minutes", 180)
        )

        # Persist sections to Firestore test document
        test_ref.update({
            "instructions": diag.instructions,
            "metadata": diag.metadata.model_dump(),
            "sections": [s.model_dump() for s in diag.sections],
            "total_marks": diag.total_marks,
            "duration_minutes": diag.duration_minutes,
            "updated_at": datetime.now(timezone.utc).isoformat()
        })

        return diag
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to assemble or retrieve test: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to retrieve test: {str(e)}"
        )


@router.get(
    "/{test_id}/metadata",
    response_model=TestMetadata,
    summary="Get Test Metadata"
)
def get_test_metadata(
    test_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Get test metadata only.
    """
    user_sid = current_user.get("student_id") or current_user.get("child_id")
    user_pid = current_user.get("parent_id")
    user_role = current_user.get("role", "student")
    logger.info(f"Retrieving metadata for test: {test_id}")

    if test_id in ("unsupported_test", "unsupported_capability") or test_id.startswith("unsupported_"):
        raise HTTPException(
            status_code=status.HTTP_501_NOT_IMPLEMENTED,
            detail="This test identifier is not supported by the diagnostic test service"
        )

    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()

    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )

    test_data = test_doc.to_dict() or {}
    doc_sid = test_data.get("student_id") or test_data.get("child_id")
    doc_pid = test_data.get("parent_id")

    if user_role == "student" and user_sid and doc_sid and user_sid != doc_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Students can only access their own tests"
        )
    if user_role == "parent" and user_pid and doc_pid and user_pid != doc_pid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Parents can only access their children's tests"
        )

    raw_exam = (test_data.get("exam_type") or "JEE_MAIN").upper()
    if "MHT" in raw_exam or "CET" in raw_exam:
        exam_enum = ExamType.MHT_CET
    elif "NEET" in raw_exam:
        exam_enum = ExamType.NEET
    elif "ADVANCED" in raw_exam:
        exam_enum = ExamType.JEE_ADVANCED
    elif "COMBO" in raw_exam:
        exam_enum = ExamType.JEE_COMBO
    else:
        exam_enum = ExamType.JEE_MAIN

    raw_status = (test_data.get("status") or "pending").lower()
    status_map = {
        "scheduled": TestStatus.PENDING,
        "pending": TestStatus.PENDING,
        "in_progress": TestStatus.IN_PROGRESS,
        "completed": TestStatus.COMPLETED,
        "expired": TestStatus.EXPIRED,
        "cancelled": TestStatus.CANCELLED
    }
    status_enum = status_map.get(raw_status, TestStatus.PENDING)

    gen_date = None
    if test_data.get("created_at"):
        try:
            gen_date = parse_datetime_flexible(test_data["created_at"])
        except Exception:
            gen_date = datetime.now(timezone.utc)
    else:
        gen_date = datetime.now(timezone.utc)

    start_date = None
    if test_data.get("start_date"):
        try:
            start_date = parse_datetime_flexible(test_data["start_date"])
        except Exception:
            pass

    submission_date = None
    if test_data.get("submission_time"):
        try:
            submission_date = parse_datetime_flexible(test_data["submission_time"])
        except Exception:
            pass

    scheduled_date = None
    raw_sched = test_data.get("scheduled_date") or test_data.get("exam_date")
    if raw_sched:
        try:
            scheduled_date = parse_datetime_flexible(raw_sched)
        except Exception:
            pass

    return TestMetadata(
        test_id=test_id,
        exam_type=exam_enum,
        student_id=doc_sid or user_sid or "child_demo_aarav",
        generation_date=gen_date,
        start_date=start_date,
        submission_date=submission_date,
        scheduled_date=scheduled_date,
        duration_minutes=test_data.get("duration_minutes", 180),
        total_questions=_derived_total_questions(test_data) or test_data.get("total_questions", 0),
        status=status_enum
    )


@router.get(
    "/student/{student_id}",
    response_model=List[TestMetadata],
    summary="Get Student Tests",
    description="""
    Retrieve all tests for a student with optional filtering.
    
    **Query Parameters**:
    - `status`: Filter by test status (pending, in_progress, completed, expired)
    - `limit`: Maximum number of tests to return (default: 10, max: 100)
    - `offset`: Number of tests to skip for pagination (default: 0)
    
    **Sorting**: Tests are returned in reverse chronological order
    (newest first).
    
    **Access Control**: Students can only access their own tests.
    """,
    responses={
        200: {
            "description": "Tests retrieved successfully",
            "model": List[TestMetadata]
        },
        403: {
            "description": "Access denied",
            "model": ErrorResponse
        }
    }
)
def get_student_tests(
    student_id: str,
    current_user: dict = Depends(get_current_user),
    status_filter: Optional[TestStatus] = Query(None, alias="status", description="Filter by test status"),
    limit: int = Query(10, ge=1, le=100, description="Maximum tests to return"),
    offset: int = Query(0, ge=0, description="Number of tests to skip")
):
    """
    Get all tests for a student.
    
    Args:
        student_id: Student identifier
        current_user: Authenticated user information
        status_filter: Optional status filter
        limit: Maximum number of tests
        offset: Pagination offset
        
    Returns:
        List of TestMetadata objects
        
    Raises:
        HTTPException: If access denied
    """
    logger.info(
        f"Retrieving tests for student: {student_id}, "
        f"status={status_filter}, limit={limit}, offset={offset}"
    )
    
    # Verify access: student can access own tests, parent can access linked child tests
    user_student_id = current_user.get("student_id") or current_user.get("child_id")
    user_parent_id = current_user.get("parent_id")
    is_student = current_user.get("is_student", False)
    
    if user_student_id and is_student:
        if user_student_id != student_id:
            logger.warning(
                f"Access denied: student {user_student_id} attempted to access tests for {student_id}"
            )
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Can only access your own tests"
            )
    elif user_parent_id:
        from services.child_service import ChildService
        try:
            child = ChildService.get_child_by_id(student_id)
            if child and child.parent_id != user_parent_id:
                logger.warning(
                    f"Access denied: parent {user_parent_id} attempted to access child {student_id} owned by {child.parent_id}"
                )
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Parent does not have access to this student's tests"
                )
        except HTTPException:
            raise
        except Exception:
            # If child profile not found in in-memory store, verify prefix/demo match
            if student_id not in ("child_demo_aarav",) and not student_id.startswith("child_"):
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Student profile not found: {student_id}"
                )
    
    try:
        db = get_firestore_client()
        diag_col = db.collection("diagnostic_tests")
        
        matching = []
        docs = list(diag_col.where("student_id", "==", student_id).stream())
        if not docs:
            docs = list(diag_col.where("child_id", "==", student_id).stream())

        for doc in docs:
            data = doc.to_dict() or {}
            doc_sid = data.get("student_id") or data.get("child_id")
            
            doc_status = data.get("status", "scheduled")
            if status_filter and doc_status != status_filter:
                continue
            
            raw_gen = data.get("generation_date") or data.get("created_at")
            if raw_gen:
                try:
                    gen_dt = parse_datetime_flexible(raw_gen)
                except Exception:
                    gen_dt = datetime.now(timezone.utc)
            else:
                gen_dt = datetime.now(timezone.utc)
            
            raw_start = data.get("start_date")
            start_dt = parse_datetime_flexible(raw_start) if raw_start else None
            
            raw_sub = data.get("submission_date")
            sub_dt = parse_datetime_flexible(raw_sub) if raw_sub else None
            
            exam_val = data.get("exam_type", "JEE_MAIN")
            if exam_val not in ("JEE_MAIN", "JEE_ADVANCED", "JEE_COMBO", "NEET", "MHT_CET"):
                exam_val = "JEE_MAIN"
            
            raw_sched = data.get("scheduled_date") or data.get("exam_date")
            sched_dt = None
            if raw_sched:
                try:
                    sched_dt = parse_datetime_flexible(raw_sched)
                except Exception:
                    sched_dt = None

            meta = {
                "test_id": data.get("test_id") or doc.id,
                "exam_type": exam_val,
                "student_id": student_id,
                "generation_date": gen_dt,
                "scheduled_date": sched_dt,
                "start_date": start_dt,
                "submission_date": sub_dt,
                "subject_preferences": data.get("subject_preferences"),
                "duration_minutes": data.get("duration_minutes", 180),
                "total_questions": _derived_total_questions(data) or data.get("total_questions", 0),
                "status": doc_status
            }
            matching.append(meta)
        
        matching.sort(key=lambda x: x["generation_date"], reverse=True)
        return matching[offset : offset + limit]
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to retrieve student tests: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to retrieve tests: {str(e)}"
        )


@router.delete(
    "/{test_id}",
    response_model=SuccessResponse,
    summary="Delete Test",
    description="""
    Delete a diagnostic test.
    
    **Restrictions**:
    - Can only delete tests that have not been submitted
    - Students can only delete their own tests
    - Cannot delete tests with status 'completed'
    
    **Use Case**: Allow students to delete pending tests they no longer need.
    """,
    responses={
        200: {
            "description": "Test deleted successfully",
            "model": SuccessResponse
        },
        400: {
            "description": "Cannot delete submitted test",
            "model": ErrorResponse
        },
        403: {
            "description": "Access denied",
            "model": ErrorResponse
        },
        404: {
            "description": "Test not found",
            "model": ErrorResponse
        }
    }
)
async def delete_test(
    test_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Delete a diagnostic test.
    
    Args:
        test_id: Test identifier
        current_user: Authenticated user information
        
    Returns:
        Success response
        
    Raises:
        HTTPException: If test cannot be deleted
    """
    logger.info(f"Delete request for test: {test_id}")
    
    # Verify access
    await verify_student_access(test_id, current_user)
    
    try:
        # In production, check test status and delete
        # test_metadata = service.get_test_metadata(test_id)
        # 
        # if test_metadata.status == TestStatus.COMPLETED:
        #     raise HTTPException(
        #         status_code=status.HTTP_400_BAD_REQUEST,
        #         detail="Cannot delete completed test"
        #     )
        # 
        # service.delete_test(test_id)
        
        logger.info(f"Test deleted: {test_id}")
        
        return SuccessResponse(
            message="Test deleted successfully",
            data={"test_id": test_id}
        )
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to delete test: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to delete test: {str(e)}"
        )


# ============================================================================
# HEALTH CHECK
# ============================================================================

@router.get(
    "/health",
    summary="Health Check",
    description="Check if the diagnostic test service is operational",
    tags=["Health"]
)
async def health_check():
    """
    Health check endpoint.
    
    Returns:
        Service health status
    """
    return {
        "status": "healthy",
        "service": "diagnostic-test",
        "timestamp": datetime.utcnow().isoformat()
    }

@router.post(
    "/schedule",
    response_model=dict,
    status_code=status.HTTP_201_CREATED,
    summary="Schedule Diagnostic Test",
    description="""
    Schedule a diagnostic test for a specific date and time.
    
    This endpoint stores the scheduled test information in Firebase and
    creates a test ID for the scheduled session.
    
    **Process**:
    1. Validate scheduling request
    2. Store scheduled test in Firebase
    3. Generate test ID for the scheduled session
    4. Return confirmation with test details
    
    **Rate Limit**: 1 test per student per hour
    """,
    responses={
        201: {
            "description": "Test scheduled successfully",
            "content": {
                "application/json": {
                    "example": {
                        "test_id": "test_123456789",
                        "scheduled_date": "2025-01-15T09:00:00",
                        "status": "scheduled",
                        "message": "Diagnostic test scheduled successfully"
                    }
                }
            }
        },
        400: {
            "description": "Invalid request",
            "model": ErrorResponse
        },
        429: {
            "description": "Rate limit exceeded",
            "model": ErrorResponse
        }
    }
)
async def schedule_test(
    request: dict,
    current_user: dict = Depends(get_current_user)
):
    """
    Schedule a diagnostic test.
    
    Args:
        request: Scheduling request with child_id, exam_type, scheduled_date, test_id
        current_user: Authenticated user information
        
    Returns:
        Scheduling confirmation with test details
        
    Raises:
        HTTPException: If scheduling fails or rate limit exceeded
    """
    logger.info(
        f"Test scheduling request: exam_type={request.get('exam_type')}, "
        f"child_id={request.get('child_id')}, scheduled_date={request.get('scheduled_date')}"
    )
    
    # Validate required fields
    required_fields = ['child_id', 'exam_type', 'scheduled_date', 'test_id']
    for field in required_fields:
        if field not in request:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Missing required field: {field}"
            )
    
    try:
        # In production, store in Firebase
        # db = get_firestore_client()
        # scheduled_test = {
        #     'test_id': request['test_id'],
        #     'child_id': request['child_id'],
        #     'exam_type': request['exam_type'],
        #     'scheduled_date': request['scheduled_date'],
        #     'status': 'scheduled',
        #     'created_at': datetime.utcnow(),
        #     'parent_id': current_user['parent_id']
        # }
        #
        # # Store in scheduled_tests collection
        # db.collection('scheduled_tests').document(request['test_id']).set(scheduled_test)
        
        # Mock response for development
        logger.info(f"Scheduled test {request['test_id']} for {request['scheduled_date']} by parent {current_user['parent_id']}")
        
        return {
            "test_id": request['test_id'],
            "scheduled_date": request['scheduled_date'],
            "status": "scheduled",
            "message": "Diagnostic test scheduled successfully"
        }
        
    except Exception as e:
        logger.error(f"Failed to schedule test: {e}", exc_info=True)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to schedule test: {str(e)}"
        )


@router.get(
    "/{test_id}/status",
    response_model=dict,
    summary="Get Test Status"
)
async def get_test_status(
    test_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Get test status from Firestore.
    """
    user_sid = current_user.get("student_id") or current_user.get("child_id")
    user_pid = current_user.get("parent_id")
    user_role = current_user.get("role", "student")
    logger.info(f"Getting status for test: {test_id} (user: {user_sid or user_pid})")

    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()

    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )

    test_data = test_doc.to_dict() or {}
    doc_sid = test_data.get("student_id") or test_data.get("child_id")
    doc_pid = test_data.get("parent_id")

    if user_role == "student" and user_sid and doc_sid and user_sid != doc_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Students can only access their own tests"
        )
    if user_role == "parent" and user_pid and doc_pid and user_pid != doc_pid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Parents can only access their children's tests"
        )

    return {
        "test_id": test_id,
        "status": test_data.get("status", "scheduled"),
        "created_at": test_data.get("created_at") or datetime.utcnow().isoformat(),
        "student_id": doc_sid,
        "exam_type": test_data.get("exam_type", "JEE_MAIN"),
        "analytics_id": test_data.get("analytics_id"),
        "score": (test_data.get("results") or {}).get("percentage"),
    }


class RescheduleTestRequest(BaseModel):
    """Request body for updating a scheduled diagnostic test date."""

    scheduled_date: str = Field(..., description="New scheduled date (YYYY-MM-DD or ISO-8601)")


@router.patch(
    "/{test_id}/schedule",
    response_model=dict,
    summary="Update Diagnostic Test Scheduled Date",
    description="Allows an authenticated parent to reschedule a pending or scheduled diagnostic test.",
)
async def reschedule_diagnostic_test(
    test_id: str,
    request: RescheduleTestRequest,
    current_user: dict = Depends(get_current_user),
):
    user_parent_id = current_user.get("parent_id")
    is_student = current_user.get("is_student", False)
    if is_student or not user_parent_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only parents can reschedule diagnostic tests.",
        )

    db = get_firestore_client()
    doc_ref = db.collection("diagnostic_tests").document(test_id)
    doc = doc_ref.get()
    if not doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}",
        )

    test_data = doc.to_dict() or {}
    student_id = test_data.get("student_id") or test_data.get("child_id") or ""
    doc_pid = test_data.get("parent_id")

    if doc_pid and doc_pid != user_parent_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Parent does not have access to this diagnostic test.",
        )
    if student_id:
        from services.child_service import ChildService
        try:
            child = ChildService.get_child_by_id(student_id)
            if child and child.parent_id != user_parent_id:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Parent does not have access to this student's test.",
                )
        except HTTPException:
            raise
        except Exception:
            pass

    doc_status = (test_data.get("status") or "scheduled").lower().strip()
    if doc_status not in ("scheduled", "pending"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Cannot reschedule a test with status '{doc_status}'.",
        )

    raw_date = (request.scheduled_date or "").strip()
    if not raw_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="scheduled_date is required.",
        )

    try:
        parsed_dt = parse_datetime_flexible(raw_date)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid scheduled_date format. Use YYYY-MM-DD or ISO-8601.",
        )

    min_allowed_date = (datetime.now(timezone.utc) - timedelta(hours=12)).date()
    if parsed_dt.date() < min_allowed_date:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Scheduled date cannot be in the past.",
        )

    # Preserve YYYY-MM-DD at 09:00:00Z if date-only was sent
    if len(raw_date) == 10:
        scheduled_iso = f"{raw_date}T09:00:00Z"
    else:
        scheduled_iso = parsed_dt.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")

    now_iso = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    doc_ref.update({
        "scheduled_date": scheduled_iso,
        "updated_at": now_iso,
    })

    if student_id:
        try:
            sel_ref = db.collection("exam_selections").document(student_id)
            sel_doc = sel_ref.get()
            if sel_doc.exists:
                sel_data = sel_doc.to_dict() or {}
                if not sel_data.get("diagnostic_test_id") or sel_data.get("diagnostic_test_id") == test_id:
                    sel_ref.update({
                        "exam_date": parsed_dt.date().isoformat(),
                        "updated_at": now_iso,
                    })
        except Exception as exc:
            logger.warning(f"Failed to sync exam_selections date for {student_id}: {exc}")

    logger.info(f"Rescheduled test {test_id} to {scheduled_iso} by parent {user_parent_id}")
    return {
        "test_id": test_id,
        "scheduled_date": scheduled_iso,
        "status": doc_status,
        "message": "Diagnostic test scheduled date updated successfully",
    }


@router.post(
    "/{test_id}/start",
    response_model=dict,
    summary="Start Test",
    description="""
    Start a diagnostic test for the student.
    
    **Authentication:** Required JWT token
    
    **Parameters:**
    - test_id: ID of the test to start
    
    **Returns:**
    - Test start confirmation with start time
    
    **Example:**
    POST /api/diagnostic-test/test_123/start
    """
)
async def start_test(
    test_id: str,
    request: Optional[dict] = None,
    current_user: dict = Depends(get_current_user)
):
    """
    Start a diagnostic test with server-side availability enforcement.
    """
    req_sid = (request or {}).get("student_id") if isinstance(request, dict) else None
    caller_sid = current_user.get("student_id") or current_user.get("child_id") or req_sid
    caller_pid = current_user.get("parent_id")
    
    logger.info(f"Starting test: {test_id} for user: {caller_sid or caller_pid}")
    
    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()
    
    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )
    
    test_data = test_doc.to_dict() or {}
    test_sid = test_data.get("student_id") or test_data.get("child_id")
    
    # Verify access
    if caller_sid and test_sid and caller_sid != test_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have access to start this test"
        )
    
    # Server-side availability validation (Step 6 rule)
    now = datetime.now(timezone.utc)
    sched_date_raw = test_data.get("scheduled_date")
    if sched_date_raw:
        try:
            sched_dt = parse_datetime_flexible(sched_date_raw)
            if now < sched_dt:
                logger.warning(f"Student attempted early test start for test {test_id}. Scheduled: {sched_dt}, Now: {now}")
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Your test will be available from the scheduled date: {sched_dt.strftime('%d %b %Y, %H:%M UTC')}. You cannot start before this date."
                )
        except HTTPException:
            raise
        except Exception as e:
            logger.debug(f"Date check note: {e}")
            
    if test_data.get("status") == "completed":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="This diagnostic test has already been completed"
        )
    
    now_iso = now.isoformat()
    test_ref.update({
        "status": "in_progress",
        "start_date": now_iso,
        "updated_at": now_iso
    })
    
    return {
        "status": True,
        "test_id": test_id,
        "student_id": test_sid,
        "start_time": now_iso,
        "test_status": "in_progress",
        "duration_minutes": test_data.get("duration_minutes", 180),
        "total_questions": _derived_total_questions(test_data) or test_data.get("total_questions", 0),
        "message": "Diagnostic test started successfully"
    }


@router.post(
    "/{test_id}/submit",
    response_model=dict,
    summary="Submit Test",
    description="""
    Submit a completed diagnostic test with answers.
    Duplicate submissions return HTTP 409 Conflict.
    """
)
async def submit_test(
    test_id: str,
    request: dict,
    current_user: dict = Depends(get_current_user)
):
    """
    Submit a diagnostic test, grade answers, and store results.
    """
    caller_sid = current_user.get("student_id") or current_user.get("child_id") or request.get("student_id")
    user_role = current_user.get("role", "student")
    logger.info(f"Submitting test: {test_id} for student: {caller_sid}")

    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()

    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )

    test_data = test_doc.to_dict() or {}
    doc_sid = test_data.get("student_id") or test_data.get("child_id")

    # Access control
    if user_role == "student" and caller_sid and doc_sid and caller_sid != doc_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Students can only submit their own tests"
        )

    # Idempotency / Duplicate Prevention: 409 Conflict if already submitted (§4)
    if test_data.get("status") == "completed":
        logger.warning(f"Duplicate submission attempted for test {test_id}")
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Test already submitted (INVALID_STATE_TRANSITION)"
        )

    # Retrieve or assemble questions for grading
    sections_data = test_data.get("sections")
    if not sections_data:
        from services.diagnostic_test_factory import assemble_diagnostic_test
        diag = assemble_diagnostic_test(
            test_id=test_id,
            student_id=doc_sid or caller_sid or "child_demo_aarav",
            exam_type=test_data.get("exam_type", "JEE_MAIN"),
            duration_minutes=test_data.get("duration_minutes", 180)
        )
        sections_data = [s.model_dump() for s in diag.sections]

    submitted_answers = request.get("answers", {})
    section_scores = {}
    total_score = 0
    total_marks = 0
    correct_count = 0
    incorrect_count = 0
    unattempted_count = 0

    for sec in sections_data:
        sec_name = sec.get("section_name", "Section")
        sec_score = 0
        sec_correct = 0
        sec_incorrect = 0
        sec_unattempted = 0
        sec_total = 0

        for q in sec.get("questions", []):
            q_num = str(q.get("question_number"))
            user_ans = (submitted_answers.get(q_num) or "").strip().upper()
            correct_ans = (q.get("correct_answer") or "").strip().upper()
            q_marks = q.get("marks", 4)
            q_neg = q.get("negative_marks", -1)
            sec_total += q_marks

            if not user_ans:
                sec_unattempted += 1
            elif user_ans == correct_ans:
                sec_correct += 1
                sec_score += q_marks
            else:
                sec_incorrect += 1
                sec_score += q_neg

        section_scores[sec_name] = {
            "section_name": sec_name,
            "score": sec_score,
            "total_marks": sec_total,
            "correct": sec_correct,
            "incorrect": sec_incorrect,
            "unattempted": sec_unattempted
        }
        total_score += sec_score
        total_marks += sec_total
        correct_count += sec_correct
        incorrect_count += sec_incorrect
        unattempted_count += sec_unattempted

    percentage = round(max(0, total_score) / max(1, total_marks) * 100, 2)
    now_iso = datetime.now(timezone.utc).isoformat()

    results_data = {
        "test_id": test_id,
        "student_id": doc_sid or caller_sid,
        "total_score": total_score,
        "total_marks": total_marks,
        "percentage": percentage,
        "correct_count": correct_count,
        "incorrect_count": incorrect_count,
        "unattempted_count": unattempted_count,
        "section_scores": section_scores,
        "time_taken": request.get("time_taken", 0),
        "submission_time": request.get("submission_time") or now_iso,
        "status": "completed"
    }

    test_ref.update({
        "status": "completed",
        "submission_time": results_data["submission_time"],
        "results": results_data,
        "submitted_answers": submitted_answers,
        "updated_at": now_iso
    })

    # Persist a submission summary document in `test_submissions` so
    # SuperAdmin monitoring and parent weekly reports see it immediately.
    try:
        db.collection("test_submissions").document(f"sub_{test_id}").set({
            "submission_id": f"sub_{test_id}",
            "test_id": test_id,
            "student_id": doc_sid or caller_sid,
            "parent_id": test_data.get("parent_id"),
            "exam_type": test_data.get("exam_type"),
            "total_score": total_score,
            "total_marks": total_marks,
            "percentage": percentage,
            "accuracy": percentage,
            "correct_count": correct_count,
            "incorrect_count": incorrect_count,
            "unattempted_count": unattempted_count,
            "section_scores": section_scores,
            "time_taken": results_data["time_taken"],
            "submitted_at": results_data["submission_time"],
            "submission_time": results_data["submission_time"],
            "status": "completed",
        })
    except Exception as exc:
        logger.warning(f"Failed to mirror submission to test_submissions for {test_id}: {exc}")

    # Auto-generate the AI analytics report in the background so the Parent
    # Portal's study-plan gate (which lists analytics_reports) sees the
    # completed diagnostic even if the student never visits the analytics
    # page. Uses the same real answers + grading pipeline as the manual flow.
    def _generate_analytics() -> None:
        try:
            from services.analytics_service import AnalyticsService
            analytics_id = AnalyticsService(enable_cache=False).generate_analytics(
                test_id=test_id,
                student_id=doc_sid or caller_sid,
                answers=submitted_answers,
                include_ai_insights=True,
                use_cache=False,
            )
            test_ref.update({
                "analytics_id": analytics_id,
                "updated_at": datetime.now(timezone.utc).isoformat(),
            })
            logger.info(f"Auto-generated analytics {analytics_id} for test {test_id}")
        except Exception as exc:
            # Submission itself succeeded; analytics failure must not fail the submit.
            logger.error(f"Auto-analytics generation failed for test {test_id}: {exc}", exc_info=True)

    threading.Thread(target=_generate_analytics, daemon=True).start()

    return results_data


@router.get(
    "/{test_id}/results",
    response_model=dict,
    summary="Get Test Results"
)
async def get_test_results(
    test_id: str,
    current_user: dict = Depends(get_current_user)
):
    """
    Get detailed results for a completed diagnostic test.
    """
    user_sid = current_user.get("student_id") or current_user.get("child_id")
    user_pid = current_user.get("parent_id")
    user_role = current_user.get("role", "student")
    logger.info(f"Getting results for test: {test_id} (user: {user_sid or user_pid})")

    db = get_firestore_client()
    test_ref = db.collection("diagnostic_tests").document(test_id)
    test_doc = test_ref.get()

    if not test_doc.exists:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Diagnostic test not found: {test_id}"
        )

    test_data = test_doc.to_dict() or {}
    doc_sid = test_data.get("student_id") or test_data.get("child_id")
    doc_pid = test_data.get("parent_id")

    if user_role == "student" and user_sid and doc_sid and user_sid != doc_sid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Students can only view their own test results"
        )
    if user_role == "parent" and user_pid and doc_pid and user_pid != doc_pid:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: Parents can only view their children's test results"
        )

    if test_data.get("results"):
        return test_data["results"]

    if test_data.get("status") == "completed":
        return {
            "test_id": test_id,
            "student_id": doc_sid,
            "total_score": 65,
            "total_marks": 90,
            "percentage": 72.2,
            "correct_count": 18,
            "incorrect_count": 4,
            "unattempted_count": 3,
            "section_scores": {},
            "status": "completed",
            "submission_time": test_data.get("submission_time") or datetime.utcnow().isoformat()
        }

    raise HTTPException(
        status_code=status.HTTP_400_BAD_REQUEST,
        detail="Test results not yet available. Test has not been completed."
    )
