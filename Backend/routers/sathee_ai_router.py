"""
SATHEE / Mentor AI Hub & Admissions Router

Exposes cognitive AI and admissions microservices inspired by
Ref_Docs/endpoints.md:
- POST /api/ai-hub/vision/ocr (Handwritten & Equation LaTeX OCR)
- POST /api/ai-hub/chat/stream (Server-Sent Events Streaming Socratic Doubt Solver)
- POST /api/ai-hub/qa/generate-similar-questions (Isomorphic Question Synthesizer)
- POST /api/ai-hub/rank/predict (Multi-Year Normalization Rank & Percentile Predictor)
- GET  /api/ai-hub/colleges/cutoffs (IIT/NIT/AIIMS Cutoff Explorer & Eligibility Check)

Author: Mentor AI Team
Version: 1.0.0
"""

import json
import logging
from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends, File, Form, Header, HTTPException, Query, UploadFile, status
from fastapi.responses import StreamingResponse
from starlette.concurrency import run_in_threadpool

from models.marks_sathee_models import (
    GenerateSimilarQuestionsRequest,
    GenerateSimilarQuestionsResponse,
    OCRResponse,
    RankPredictRequest,
    RankPredictResponse,
    StreamingDoubtRequest,
)
from routers.marks_router import _principal_from_authorization
from middleware.testing_auth import get_verified_principal
from services.ai_hub_admissions_service import AIHubAdmissionsService, AI_HUB_MOCK
from services.ai_contract import AIProviderUnavailableError

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/ai-hub", tags=["SATHEE AI Hub & Admissions"])

_ai_hub_service: Optional[AIHubAdmissionsService] = None


def get_ai_hub_service() -> AIHubAdmissionsService:
    global _ai_hub_service
    if _ai_hub_service is None:
        _ai_hub_service = AIHubAdmissionsService()
    return _ai_hub_service


def _gate_ai_feature(principal: Any, feature: str) -> Optional[str]:
    """GAP-040: central entitlement check before running a premium AI feature.

    Students act on themselves; parents act on their linked child; superadmin
    passes through without usage metering. Returns the metered student id.
    """
    from services.feature_gating_service import FeatureGatingService
    from middleware.testing_auth import default_student_scope

    role = principal.get("role")
    if role == "superadmin":
        return None
    student_id = principal.get("student_id") if role == "student" else default_student_scope(principal)
    FeatureGatingService().require(student_id, feature)
    return student_id

@router.post(
    "/vision/ocr",
    response_model=OCRResponse,
    summary="Handwritten & Equation LaTeX OCR",
    description="Extracts mathematical formulas, LaTeX markup, and printed question text from an image.",
)
async def vision_ocr(
    image: Optional[UploadFile] = File(default=None),
    detectMath: bool = Form(default=True),
    language: str = Form(default="en"),
    textHint: Optional[str] = Form(default=None),
    authorization: Optional[str] = Header(default=None),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> OCRResponse:
    _principal_from_authorization(authorization)
    img_bytes = await image.read() if image is not None else None
    fname = image.filename if image is not None and image.filename else "upload.png"
    if not img_bytes:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="No image received. Upload a photo in the multipart 'image' field — a text hint alone cannot be OCR'd.",
        )
    try:
        return await run_in_threadpool(
            service.extract_ocr,
            image_bytes=img_bytes,
            filename=fname,
            detect_math=detectMath,
            language=language,
            text_hint=textHint,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail=str(exc),
        )


@router.post(
    "/chat/stream",
    summary="Streaming Socratic AI Doubt Solver (SSE)",
    description="Streams deductive, step-by-step Socratic explanations using Server-Sent Events (text/event-stream).",
)
async def stream_socratic_doubt(
    request: StreamingDoubtRequest,
    authorization: Optional[str] = Header(default=None),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> StreamingResponse:
    _principal_from_authorization(authorization)
    # GAP-018 preflight: fail with 503 BEFORE headers are committed when the
    # live provider is required but unconfigured — the transport status must
    # never claim success ahead of provider execution.
    from services.ai_contract import require_provider
    from services.ai_hub_admissions_service import AI_HUB_MOCK
    try:
        require_provider(mock=AI_HUB_MOCK)
    except AIProviderUnavailableError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        )
    return StreamingResponse(
        service.stream_socratic_doubt(request),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


@router.post(
    "/qa/generate-similar-questions",
    response_model=GenerateSimilarQuestionsResponse,
    summary="Synthesize Isomorphic Practice Questions",
    description="Generates similar practice problems sharing identical concepts with altered numerical parameters.",
)
async def generate_similar_questions(
    request: GenerateSimilarQuestionsRequest,
    principal=Depends(get_verified_principal),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> GenerateSimilarQuestionsResponse:
    from services.ai_contract import meter_usage
    metered_sid = _gate_ai_feature(principal, "ai_similar_questions")
    try:
        result = service.generate_similar_questions(request)
    except AIProviderUnavailableError as exc:
        # GAP-019: no unrelated template content on failure — 503 honestly.
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        )
    if metered_sid and not result.mock:
        meter_usage(metered_sid, "ai_similar_questions", tokens_used=len(str(request.questionText)))
    return result


@router.post(
    "/rank/predict",
    response_model=RankPredictResponse,
    summary="AI All India Rank (AIR) & Category Percentile Predictor",
)
@router.post(
    "/rank-predictor",
    response_model=RankPredictResponse,
    include_in_schema=False,
)
async def predict_rank(
    request: RankPredictRequest,
    principal=Depends(get_verified_principal),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> RankPredictResponse:
    from services.ai_contract import meter_usage
    metered_sid = _gate_ai_feature(principal, "ai_rank_prediction")
    result = service.predict_rank(request)
    if metered_sid:
        meter_usage(metered_sid, "ai_rank_prediction")
    return result


@router.get(
    "/colleges/cutoffs",
    summary="Query IIT/NIT/AIIMS/MHT-CET College Cutoffs & Branch Eligibility",
)
async def get_college_cutoffs(
    collegeId: Optional[str] = Query(default=None, description="e.g. iit_bombay, nit_trichy, aiims_delhi, coep_pune"),
    exam: Optional[str] = Query(default=None, description="jee_advanced | jee_main | neet | mht_cet"),
    category: str = Query(default="General", description="General | OBC-NCL | SC | ST | EWS (JEE/NEET) or OPEN | OBC | SC | ST | EWS | VJ-DT | NT (MHT-CET)"),
    studentAir: Optional[int] = Query(default=None, ge=1, description="Optional predicted AIR to check branch eligibility (JEE/NEET)"),
    studentPercentile: Optional[float] = Query(default=None, ge=0, le=100, description="Optional MHT-CET percentile to check branch eligibility"),
    principal=Depends(get_verified_principal),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> Dict[str, Any]:
    return service.get_college_cutoffs(
        college_id=collegeId,
        exam=exam,
        category=category,
        student_air=studentAir,
        student_percentile=studentPercentile,
    )


@router.post(
    "/omr/evaluate",
    summary="Evaluate Physical OMR Sheet or Detected Bubble Answers",
)
async def evaluate_omr(
    omrImage: Optional[UploadFile] = File(default=None),
    templateId: str = Form(default="jee_main_paper1_2026"),
    scannedAnswersJson: Optional[str] = Form(default=None),
    principal=Depends(get_verified_principal),
    service: AIHubAdmissionsService = Depends(get_ai_hub_service),
) -> Dict[str, Any]:
    image_bytes = await omrImage.read() if omrImage is not None else None
    try:
        return await run_in_threadpool(
            service.evaluate_omr,
            template_id=templateId,
            image_bytes=image_bytes,
            scanned_answers_json=scannedAnswersJson,
        )
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc))
    except Exception as exc:
        logger.error(f"OMR evaluation failed: {exc}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="OMR evaluation failed. Please check the uploaded sheet and try again.",
        )
