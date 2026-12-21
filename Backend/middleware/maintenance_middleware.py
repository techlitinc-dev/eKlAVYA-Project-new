"""Maintenance Mode Middleware (Phase 08 — Task 8.1 & 8.4).

When runtime `maintenance_mode` is enabled via `/api/superadmin/system-config`:
- Every non-SuperAdmin `/api/*` request receives HTTP `503` with header
  `Retry-After: 120` and documented error envelope:
  `{"error": {"code": "MAINTENANCE_MODE", "message", "details": {"retry_after_seconds": 120}, "request_id"}}`
- SuperAdmin routes (`/api/superadmin/*`) plus `/health` and `/ready` remain reachable.
"""

from __future__ import annotations

import uuid

from fastapi import Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from services.system_config_service import is_maintenance_mode

MAINTENANCE_RETRY_AFTER_SECONDS = 120


def _is_exempt_path(path: str) -> bool:
    if path in ("/health", "/ready", "/", "/api/docs", "/api/redoc", "/api/openapi.json"):
        return True
    if path == "/api/superadmin" or path.startswith("/api/superadmin/"):
        return True
    if path == "/api/v1/superadmin" or path.startswith("/api/v1/superadmin/"):
        return True
    return not path.startswith("/api/")


class MaintenanceModeMiddleware(BaseHTTPMiddleware):
    """Fail-closed maintenance gate backed by SystemConfigAuthority."""

    async def dispatch(self, request: Request, call_next):
        path = request.url.path
        if _is_exempt_path(path):
            return await call_next(request)

        if is_maintenance_mode(max_age_seconds=1.0):
            request_id = getattr(request.state, "request_id", None) or request.headers.get("X-Request-ID") or f"req_{uuid.uuid4().hex[:12]}"
            return JSONResponse(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                content={
                    "error": {
                        "code": "MAINTENANCE_MODE",
                        "message": "The platform is currently undergoing scheduled maintenance. Please try again shortly.",
                        "details": {"retry_after_seconds": MAINTENANCE_RETRY_AFTER_SECONDS},
                        "request_id": request_id,
                    }
                },
                headers={
                    "Retry-After": str(MAINTENANCE_RETRY_AFTER_SECONDS),
                    "X-Request-ID": str(request_id),
                },
            )

        return await call_next(request)
