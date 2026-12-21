"""
Mentor AI Backend - Main Application Entry Point

This module serves as the entry point for the Mentor AI EdTech Platform backend API.
It configures FastAPI, CORS, exception handling, and routes for the application.

Features:
- FastAPI application with comprehensive CORS configuration
- Global exception handling with detailed error logging
- Health check endpoint for monitoring
- Authentication router integration
- Startup event logging

Author: Mentor AI Team
Version: 1.0.0
"""

import asyncio
import hmac
import logging
import time
import traceback
from contextlib import asynccontextmanager
from typing import Dict, Any

from fastapi import FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, PlainTextResponse

# Router imports
from routers.auth_router import router as auth_router  # Parent registration endpoints (Day 1)
from routers.verification_router import router as verification_router  # Email and phone verification endpoints (Day 2)
from routers.login_router import router as login_router  # Login and session management endpoints (Day 2)
from routers.simple_register_router import router as simple_register_router  # Simple registration endpoint
from routers.study_materials_router import router as study_materials_router
from routers.preferences_router import router as preferences_router  # Parent preferences (Day 3)
from routers.child_router import router as child_router  # Child profile management (Day 3)
from routers.exam_router import router as exam_router  # Exam selection and onboarding status (Day 3)
from routers.embedding_router import router as embedding_router  # Vector search - Embedding generation
from routers.vector_search_router import router as vector_search_router  # Vector search - Semantic search
from routers.rag_router import router as rag_router  # RAG - Question generation using retrieval-augmented generation (Day 5)
from routers.diagnostic_test_router import router as diagnostic_test_router  # Diagnostic test generation and management
# GAP-013 (Phase 1): legacy test_management_router is deprecated and no longer
# registered — it shadowed the canonical diagnostic router with duplicate paths.
from routers.schedule_router import router as schedule_router  # Schedule generation and progress tracking
from routers.payment_router import router as payment_router  # Payment and subscription management
from routers.study_center_router import router as study_center_router  # Study Center Learning Journey

# New feature routers (commented out until model files are fixed)
from routers.parent_dashboard_router import router as parent_dashboard_router  # Parent dashboard and reporting
from routers.student_dashboard_router import router as student_dashboard_router  # Student dashboard and learning features
from routers.gamification_router import router as gamification_router  # Gamification features
from routers.ai_features_router import router as ai_features_router  # AI-powered features
from routers.analytics_router import router as analytics_router  # Analytics and performance insights
from routers.syllabus_coverage_router import router as syllabus_coverage_router  # Syllabus coverage tracking
from routers.analytics_router import router as analytics_router  # Analytics and performance insights
from routers.syllabus_coverage_router import router as syllabus_coverage_router  # Syllabus coverage tracking
from routers.hermes_router import router as hermes_router  # Hermes 1-to-1 AI mentor (SOUL prompt agent, micro-topic state machine, daily summaries)
from routers.marks_router import router as marks_router  # MARKS ecosystem (CPYQB, Custom Test Generator, RFC, Smart/Error Notebooks, Assignments, Heatmaps & Leagues, NEET NCERT)
from routers.sathee_ai_router import router as sathee_ai_router  # SATHEE AI Hub & Admissions (Vision OCR, SSE Socratic Stream, Similar Questions, Rank Predictor, College Cutoffs)
from routers.superadmin_router import router as superadmin_router  # SuperAdmin Governance, Live PYQ CMS, User & Subscription Admin

# Vertex AI is no longer needed - using Gemini API directly

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(name)s - %(levelname)s - %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S"
)
logger = logging.getLogger(__name__)

# eKlAVYA core (syllabus-bound study planner backend)
from core.config import get_settings, validate_environment_settings
from core.errors import install_exception_handlers
from core.observability import (
    ObservabilityMiddleware,
    configure_logging,
    metrics,
)
from dependencies import RequestIDMiddleware
from routers.eklavya_registry import get_eklavya_routers
from seed import bootstrap_development_data

_boot_settings = get_settings()
configure_logging(_boot_settings.environment, _boot_settings.log_format, _boot_settings.release_version)
_PROCESS_STARTED_AT = time.monotonic()

_DEV_CORS_ORIGINS = [
    "http://localhost:3000",
    "http://127.0.0.1:3000",
    "http://localhost:3001",
    "http://127.0.0.1:3001",
    "http://localhost:5173",
    "http://127.0.0.1:5173",
]
_DEV_CORS_REGEX = r"https?://(localhost|127\.0\.0\.1|192\.168\.\d+\.\d+|10\.\d+\.\d+\.\d+|172\.(1[6-9]|2\d|3[01])\.\d+\.\d+)(:\d+)?"


@asynccontextmanager
async def lifespan(app: FastAPI):
    """
    Application lifespan manager for startup and shutdown events.
    
    Args:
        app: FastAPI application instance
    """
    # Startup
    logger.info("=" * 80)
    logger.info("Mentor AI Backend started successfully")
    logger.info("=" * 80)
    logger.info("Using Gemini API for all AI features (vector search and RAG)")
    logger.info("No Vertex AI initialization required")

    # eKlAVYA: create the shared repository and load deterministic
    # development seed data when configured. The repository is created only
    # if tests have not already installed one on app.state.
    settings = get_settings()
    settings.ensure_local_dirs()
    if getattr(app.state, "repository", None) is None:
        from repositories import create_repository

        repository = create_repository(settings)
        # Deterministic development seed data is only for the in-memory
        # backend; never seed the cloud database with development fixtures.
        if (
            settings.seed_on_startup
            and settings.environment != "production"
            and settings.repository_backend == "memory"
        ):
            bootstrap_development_data(repository)
        app.state.repository = repository
    try:
        from routers.superadmin_router import ensure_demo_accounts_seeded

        ensure_demo_accounts_seeded()
    except Exception as e:
        logger.warning(f"Demo account seeding skipped: {e}")
    from utils.firebase_config import is_using_real_firestore

    logger.info(
        "eKlAVYA repository ready (backend=%s, testing_mode=%s) | storage=%s",
        settings.repository_backend,
        settings.testing_mode,
        "cloud-firestore" if is_using_real_firestore() else "in-memory-fallback",
    )

    logger.info("Available routes:")
    for route in app.routes:
        if hasattr(route, "methods") and hasattr(route, "path"):
            methods = ", ".join(route.methods)
            logger.info(f"  [{methods}] {route.path}")
    logger.info("=" * 80)
    
    yield
    
    # Shutdown
    logger.info("Mentor AI Backend shutting down...")
    logger.info("Cleaning up resources...")
    # Note: Vertex AI client cleanup is handled automatically
    logger.info("Shutdown complete")


# Create FastAPI application instance
app = FastAPI(
    title="Mentor AI Backend",
    version="1.0.0",
    description="Backend API for Mentor AI EdTech Platform - JEE/NEET Exam Preparation System",
    lifespan=lifespan,
    docs_url="/api/docs",
    redoc_url="/api/redoc",
    openapi_url="/api/openapi.json"
)


# Configure CORS middleware: explicit origins in staging/production; localhost
# conveniences are never enabled in production.
_cors_settings = get_settings()
_is_prod = _cors_settings.environment == "production"
app.add_middleware(
    CORSMiddleware,
    allow_origins=list(_cors_settings.cors_allowed_origins) or ([] if _is_prod else _DEV_CORS_ORIGINS),
    allow_origin_regex=None if _is_prod else _DEV_CORS_REGEX,
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=[
        "Authorization", "Content-Type", "X-Request-Id", "Idempotency-Key",
        "X-Filename", "X-Exam-Id", "X-Year", "X-Source-Ref",
        "X-User-Id", "X-User-Role", "X-User-Name",
    ],
    expose_headers=["X-Request-Id"],
    max_age=3600,
)

# Add rate limiter middleware
from middleware.rate_limiter import RateLimitMiddleware
app.add_middleware(RateLimitMiddleware)

# Add maintenance mode enforcement middleware (Phase 08 — Task 8.1)
from middleware.maintenance_middleware import MaintenanceModeMiddleware
app.add_middleware(MaintenanceModeMiddleware)


# Prevent browsers from heuristically caching API responses. Without
# Cache-Control headers, browsers may replay stale GET responses (including
# old 401/403s) from disk cache without ever reaching the server.
@app.middleware("http")
async def no_store_api_responses(request, call_next):
    response = await call_next(request)
    if request.url.path.startswith("/api"):
        response.headers["Cache-Control"] = "no-store"
    return response

# eKlAVYA: documented error envelope handlers and request-id stamping
install_exception_handlers(app)
app.add_middleware(ObservabilityMiddleware)
app.add_middleware(RequestIDMiddleware)

# eKlAVYA API routers (all under /api/v1)
_settings = get_settings()
for _eklavya_router in get_eklavya_routers():
    app.include_router(_eklavya_router, prefix=_settings.api_v1_prefix)


@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception) -> JSONResponse:
    """
    Global exception handler to catch all unhandled exceptions.
    
    This handler ensures that any unexpected errors are properly logged
    and returned to the client in a consistent JSON format.
    
    Args:
        request: The incoming HTTP request
        exc: The exception that was raised
    
    Returns:
        JSONResponse with error details and 500 status code
    """
    # Get the full traceback as a string
    error_traceback = "".join(traceback.format_exception(type(exc), exc, exc.__traceback__))
    
    # Log the error with full traceback
    logger.error("=" * 80)
    logger.error("Unhandled Exception Occurred")
    logger.error(f"Request URL: {request.url}")
    logger.error(f"Request Method: {request.method}")
    logger.error(f"Exception Type: {type(exc).__name__}")
    logger.error(f"Exception Message: {str(exc)}")
    logger.error("Traceback:")
    logger.error(error_traceback)
    logger.error("=" * 80)
    
    # Return only the documented safe public error envelope. Exception type,
    # message, traceback and provider internals remain in protected logs.
    request_id = getattr(request.state, "request_id", "unknown")
    return JSONResponse(
        status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
        content={
            "error": {
                "code": "INTERNAL_ERROR",
                "message": "An internal server error occurred. Please try again later.",
                "details": {},
                "request_id": request_id,
            }
        }
    )


@app.get("/health", tags=["Health Check"])
async def health_check() -> Dict[str, Any]:
    """Lightweight process liveness probe (no external I/O)."""
    settings = get_settings()
    return {
        "status": "healthy",
        "service": "mentor-ai-backend",
        "version": settings.release_version,
        "environment": settings.environment,
        "uptime_seconds": round(time.monotonic() - _PROCESS_STARTED_AT, 3),
    }


def _probe_dependencies() -> Dict[str, Dict[str, Any]]:
    """Synchronous dependency probes executed off the event loop."""
    from utils.firebase_config import get_firestore_client, is_using_real_firestore

    settings = get_settings()
    checks: Dict[str, Dict[str, Any]] = {}

    try:
        validate_environment_settings(settings)
        checks["config"] = {"ok": True}
    except Exception as exc:
        checks["config"] = {"ok": False, "error": type(exc).__name__}

    started = time.perf_counter()
    try:
        db = get_firestore_client()
        list(db.collection("parents").limit(1).stream())
        storage = "cloud_firestore" if is_using_real_firestore() else "memory_fallback"
        checks["storage"] = {
            "ok": True,
            "backend": storage,
            "latency_ms": round((time.perf_counter() - started) * 1000, 2),
        }
    except Exception as exc:
        checks["storage"] = {
            "ok": False,
            "error": type(exc).__name__,
            "latency_ms": round((time.perf_counter() - started) * 1000, 2),
        }

    import os
    ai_configured = bool(os.getenv("GOOGLE_API_KEY")) and not settings.mock_providers
    checks["ai_provider"] = {
        "ok": True if settings.environment != "production" else ai_configured,
        "mode": "live" if ai_configured else "mock_or_unconfigured",
    }

    from services.razorpay_client import is_placeholder_razorpay_credential

    rzp_key = os.getenv("RAZORPAY_KEY_ID") or ""
    rzp_secret = os.getenv("RAZORPAY_KEY_SECRET") or ""
    rzp_ok = not is_placeholder_razorpay_credential(rzp_key) and not is_placeholder_razorpay_credential(rzp_secret)
    if settings.environment == "production":
        rzp_ok = rzp_ok and rzp_key.startswith("rzp_live_")
    checks["payment_provider"] = {"ok": rzp_ok, "configured": rzp_ok}
    return checks


@app.get("/ready", tags=["Health Check"])
async def readiness_check() -> JSONResponse:
    """Dependency readiness probe; returns 503 within 2s if a critical check fails."""
    try:
        checks = await asyncio.wait_for(
            asyncio.to_thread(_probe_dependencies),
            timeout=2.0,
        )
    except asyncio.TimeoutError:
        checks = {"storage": {"ok": False, "error": "ReadinessProbeTimeout"}}
    except Exception as exc:
        checks = {"storage": {"ok": False, "error": type(exc).__name__}}

    for name in ("storage", "ai_provider", "payment_provider"):
        if name in checks:
            metrics.set_dependency(name, bool(checks[name].get("ok")))

    critical_ok = checks.get("config", {}).get("ok", False) and checks.get("storage", {}).get("ok", False)
    if get_settings().environment == "production":
        critical_ok = critical_ok and checks.get("ai_provider", {}).get("ok", False) and checks.get("payment_provider", {}).get("ok", False)

    alerts = metrics.evaluate_alerts(readiness_ok=critical_ok)
    return JSONResponse(
        status_code=status.HTTP_200_OK if critical_ok else status.HTTP_503_SERVICE_UNAVAILABLE,
        content={
            "status": "ready" if critical_ok else "not_ready",
            "checks": checks,
            "alerts": alerts,
        },
    )


@app.get("/metrics", tags=["Health Check"])
async def prometheus_metrics(request: Request):
    """Prometheus text metrics; protected by METRICS_BEARER_TOKEN when configured."""
    expected = get_settings().metrics_bearer_token
    if expected:
        supplied = request.headers.get("Authorization", "")
        if not hmac.compare_digest(supplied, f"Bearer {expected}"):
            return JSONResponse(status_code=status.HTTP_401_UNAUTHORIZED, content={"detail": "Unauthorized"})
    return PlainTextResponse(metrics.render_prometheus(), media_type="text/plain; version=0.0.4; charset=utf-8")


# Include routers
# Registration router - Parent registration with email, phone, and Google OAuth
app.include_router(
    auth_router,
    prefix="/api/auth",
    tags=["Authentication"]
)

# Verification router - Email and phone verification endpoints
# Mounted twice: legacy unprefixed paths (used by the Flutter app) and the
# canonical /api-prefixed paths (used by the web app through the dev proxy).
app.include_router(
    verification_router,
    prefix="",
    tags=["Verification"]
)
app.include_router(
    verification_router,
    prefix="/api",
    tags=["Verification"],
    include_in_schema=False,
)

# Login router - Login, token refresh, logout, and protected endpoints
app.include_router(
    login_router,
    prefix="/api/auth",
    tags=["Login"]
)

# Preferences router - Parent preferences management (Day 3)
app.include_router(
    preferences_router,
    # Prefix and tags are already defined in the router
)

# Child profile router - Child profile management with one-child restriction (Day 3)
app.include_router(
    child_router,
    # Prefix and tags are already defined in the router
)

# Exam selection router - Exam selection and onboarding status (Day 3)
app.include_router(
    exam_router,
    # Prefix and tags are already defined in the router
)

# Embedding router - Text embedding generation using Vertex AI
app.include_router(
    embedding_router,
    # Prefix and tags are already defined in the router
)

# Vector search router - Semantic search for syllabus topics
app.include_router(
    vector_search_router,
    # Prefix and tags are already defined in the router
)

# RAG router - Question generation using retrieval-augmented generation
app.include_router(
    rag_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/rag/generate-questions, /api/rag/generate-batch, etc.
)

# Diagnostic test router - Test generation, retrieval, and management
# NOTE (GAP-013, Phase 1 2026-12-12): the legacy `test_management_router`
# registered the same /api/diagnostic-test/{test_id}/start|submit|results|status
# paths and was fully shadowed by this canonical router (duplicate OpenAPI
# operations, dead mock-auth/scoring code). It is no longer registered; the
# module is retained on disk, clearly deprecated, for reference only.
app.include_router(
    diagnostic_test_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/diagnostic-test/generate, /api/diagnostic-test/{test_id}, etc.
)

# Schedule router - AI-powered schedule generation and progress tracking
app.include_router(
    schedule_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/schedule/generate, /api/schedule/{schedule_id}, /api/schedule/progress/update, etc.
)

# Payment router - Payment processing and subscription management
app.include_router(
    payment_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/payment/plans, /api/payment/create-order, /api/payment/verify, etc.
)

# Study Center router - Learning Journey with AI-powered materials
app.include_router(
    study_center_router,
    # Prefix and tags are already defined in the router
)

# Simple Registration router - For testing without email verification
app.include_router(
    simple_register_router,
    prefix="/api/auth",
    tags=["Simple Registration"]
)

# New feature routers
# Parent dashboard router - Dashboard, reports, notifications, goals
app.include_router(
    parent_dashboard_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/parent/dashboard, /api/parent/reports/weekly, /api/parent/goals, etc.
)

# Student dashboard router - Daily plans, practice, doubts, bookmarks
app.include_router(
    student_dashboard_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/student/today, /api/student/practice/quick, /api/student/doubts, etc.
)

# Gamification router - Achievements, challenges, streaks, points
app.include_router(
    gamification_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/gamification/achievements, /api/gamification/challenge/daily, etc.
)

# Analytics router - Analytics and performance insights
app.include_router(
    analytics_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/analytics/generate, /api/analytics/student, etc.
)

# Syllabus coverage router - Syllabus coverage tracking
app.include_router(
    syllabus_coverage_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/syllabus/coverage, etc.
)

# AI features router - AI tutor, recommendations, readiness, mistake analysis
app.include_router(
    ai_features_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/ai/tutor/ask, /api/ai/recommend/topics, /api/ai/readiness, etc.
)

# Hermes router - 1-to-1 Socratic AI mentor (SOUL prompt, micro-topic state
# machine, Concept Wall, idempotent daily summaries in local language)
app.include_router(
    hermes_router,
    # Prefix and tags are already defined in the router
    # Endpoints: /api/hermes/chat, /api/hermes/quiz/attempt, /api/hermes/progress, etc.
)

# MARKS Competitive Ecosystem router
app.include_router(marks_router)

# SATHEE AI Hub & Admissions router
app.include_router(sathee_ai_router)

# SuperAdmin Governance & Live CMS router
app.include_router(superadmin_router)

# Study Materials router - curated resources on the Student Study Schedule page
app.include_router(study_materials_router)


# Root endpoint
@app.get("/", tags=["Root"])
async def root() -> Dict[str, Any]:
    """
    Root endpoint providing basic API information.
    
    Returns:
        Dict containing API information and available endpoints
    """
    return {
        "name": "Mentor AI Backend API",
        "version": "1.0.0",
        "description": "Backend API for Mentor AI EdTech Platform",
        "status": "running",
        "documentation": {
            "swagger": "/api/docs",
            "redoc": "/api/redoc"
        },
        "endpoints": {
            "health": "/health",
            "authentication": "/api/auth",
            "onboarding": "/api/onboarding",
            "vector_search": "/api/vector-search",
            "embeddings": "/api/vector-search/embeddings",
            "diagnostic_tests": "/api/diagnostic-test",
            "schedule": "/api/schedule",
            "progress_tracking": "/api/schedule/progress",
            "payment": "/api/payment",
            "subscriptions": "/api/payment/subscription",
            "study_center": "/api/study-center"
        }
    }


if __name__ == "__main__":
    import uvicorn
    
    # Run the application using uvicorn
    # Note: In production, use gunicorn with uvicorn workers
    uvicorn.run(
        "main:app",
        host="0.0.0.0",
        port=8000,
        reload=True,  # Enable auto-reload for development
        log_level="info"
    )
