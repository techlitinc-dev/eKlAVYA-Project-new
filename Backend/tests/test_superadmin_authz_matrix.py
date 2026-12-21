"""
Task 10.2 — Parametrized SuperAdmin Authorization & Negative-Path Matrix.

Dynamically discovers every operation in the ``SuperAdmin Portal`` OpenAPI tag
from the FastAPI application at collection/test time so newly added routes are
automatically covered across all 7 authorization scenarios:

  1. no_token            -> 401 Unauthorized
  2. parent_token        -> 403 Forbidden
  3. student_token       -> 403 Forbidden
  4. tampered_signature  -> 401 Unauthorized
  5. expired_token       -> 401 Unauthorized
  6. revoked_token       -> 401 Unauthorized (after /api/superadmin/logout)
  7. valid_superadmin    -> Authorized (never 401/403/5xx; matches contract)
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
import os
import re
from typing import Any
from unittest.mock import patch

import jwt
import pytest
from fastapi.routing import APIRoute
from fastapi.testclient import TestClient

from main import app
from services import token_service
from services.token_service import JWT_ALGORITHM, _get_jwt_secret

SUPERADMIN_TAG = "SuperAdmin Portal"
HTTP_METHODS = {"GET", "POST", "PUT", "DELETE", "PATCH"}

# Routes intentionally outside SuperAdmin bearer-token enforcement:
# - login & public-stats are unauthenticated by design (Phase 01/02/03).
# - demo-session is the dev-only non-superadmin role switcher (D-01 / H-1).
PUBLIC_OR_DEMO_EXEMPTIONS: set[tuple[str, str]] = {
    ("POST", "/api/superadmin/login"),
    ("GET", "/api/superadmin/public-stats"),
    ("POST", "/api/superadmin/demo-session"),
}

_PATH_PARAM_VALUES: dict[str, str] = {
    "college_id": "nit_trichy",
    "card_id": "matrix_nonexistent_card",
    "plan_id": "matrix_nonexistent_plan",
    "report_id": "matrix_nonexistent_report",
    "question_id": "matrix_nonexistent_q",
}

_PDF_BYTES = b"%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF"

ROUTE_REQUEST_BODIES: dict[tuple[str, str], dict[str, Any]] = {
    ("PUT", "/api/superadmin/colleges/{college_id}"): {
        "json": {
            "branch": "CSE",
            "category": "OPEN",
            "quota": "AI",
            "closing_rank": 1500,
            "year": 2024,
        }
    },
    ("POST", "/api/superadmin/flashcards"): {
        "json": {
            "subject": "Physics",
            "chapter": "Mechanics",
            "topic_name": "Newton Laws",
            "front_text": "State Newton's Second Law.",
            "back_formula_html": "<p>F = ma</p>",
        }
    },
    ("DELETE", "/api/superadmin/flashcards/{card_id}"): {},
    ("POST", "/api/superadmin/logout"): {},
    ("PUT", "/api/superadmin/plans/{plan_id}"): {
        "json": {"price_inr": 499, "is_active": True}
    },
    ("POST", "/api/superadmin/pyq-documents"): {
        "data": {"exam": "JEE_MAIN", "year": "2024", "sourceRef": "matrix-test"},
        "files": {"file": ("matrix_pyq.pdf", _PDF_BYTES, "application/pdf")},
    },
    ("POST", "/api/superadmin/pyq-documents/upload"): {
        "data": {"exam": "JEE_MAIN", "year": "2024", "sourceRef": "matrix-test"},
        "files": {"file": ("matrix_pyq_upload.pdf", _PDF_BYTES, "application/pdf")},
    },
    ("POST", "/api/superadmin/pyq-reports/{report_id}/resolve"): {
        "json": {"status": "resolved", "note": "Matrix verification"}
    },
    ("POST", "/api/superadmin/questions"): {
        "json": {
            "exam": "JEE_MAIN",
            "subject": "Physics",
            "chapter": "Kinematics",
            "topic": "Motion in 1D",
            "statementHtml": "<p>Matrix authz verification question.</p>",
            "type": "MCQ",
            "options": [{"id": "A", "text": "Opt A"}, {"id": "B", "text": "Opt B"}],
            "correctOption": "A",
        }
    },
    ("POST", "/api/superadmin/questions/import-csv"): {
        "json": {
            "csv_text": (
                "exam,subject,chapter,topic,statementHtml\n"
                "JEE_MAIN,Physics,Kinematics,Motion,<p>Matrix CSV test</p>\n"
            ),
            "dry_run": True,
        }
    },
    ("PUT", "/api/superadmin/questions/{question_id}"): {
        "json": {"statement_html": "<p>Updated matrix question</p>"}
    },
    ("POST", "/api/superadmin/questions/{question_id}/publish"): {
        "json": {"published": True}
    },
    ("PUT", "/api/superadmin/system-config"): {
        "json": {"maintenance_mode": False}
    },
    ("POST", "/api/superadmin/users/action"): {
        "json": {
            "action": "grant_premium",
            "target_id": "matrix_nonexistent_user",
            "target_role": "parent",
            "reason": "matrix_authz_check",
            "days": 7,
        }
    },
}

# Tight contract status expectations for valid_superadmin calls.
ROUTE_EXPECTED_STATUS: dict[tuple[str, str], set[int]] = {
    ("GET", "/api/superadmin/questions/{question_id}"): {200, 404},
    ("DELETE", "/api/superadmin/questions/{question_id}"): {200, 404},
    ("PUT", "/api/superadmin/questions/{question_id}"): {200, 404},
    ("POST", "/api/superadmin/questions/{question_id}/publish"): {200, 404},
    ("DELETE", "/api/superadmin/flashcards/{card_id}"): {200, 404},
    ("PUT", "/api/superadmin/plans/{plan_id}"): {200, 404},
    ("PUT", "/api/superadmin/colleges/{college_id}"): {200, 404},
    ("POST", "/api/superadmin/pyq-reports/{report_id}/resolve"): {200, 404},
    ("POST", "/api/superadmin/users/action"): {200, 400, 404},
    ("POST", "/api/superadmin/questions"): {200, 201},
    ("POST", "/api/superadmin/questions/import-csv"): {200, 201},
    ("POST", "/api/superadmin/flashcards"): {200, 201},
    ("POST", "/api/superadmin/pyq-documents"): {200, 201},
    ("POST", "/api/superadmin/pyq-documents/upload"): {200, 201},
}

AUTH_CASES: list[tuple[str, int | None]] = [
    ("no_token", 401),
    ("parent_token", 403),
    ("student_token", 403),
    ("tampered_signature", 401),
    ("expired_token", 401),
    ("revoked_token", 401),
    ("valid_superadmin", None),
]


def discover_superadmin_routes_from_app(target_app=app) -> list[tuple[str, str]]:
    """Discover all (METHOD, path) operations in ``SuperAdmin Portal`` from ``app.routes``."""
    discovered: set[tuple[str, str]] = set()
    for route in target_app.routes:
        if isinstance(route, APIRoute):
            if SUPERADMIN_TAG in (route.tags or ()):
                for method in route.methods or ():
                    if method in HTTP_METHODS:
                        discovered.add((method, route.path))
        elif hasattr(route, "effective_route_contexts"):
            # FastAPI >= 0.13x wraps included routers in _IncludedRouter entries.
            for ctx in route.effective_route_contexts():
                if (
                    SUPERADMIN_TAG in (getattr(ctx, "tags", ()) or ())
                    and getattr(ctx, "include_in_schema", True)
                ):
                    for method in getattr(ctx, "methods", ()) or ():
                        if method in HTTP_METHODS:
                            discovered.add((method, ctx.path))
    return sorted(discovered, key=lambda item: (item[1], item[0]))


def discover_superadmin_routes_from_openapi(target_app=app) -> list[tuple[str, str]]:
    """Discover all (METHOD, path) operations in ``SuperAdmin Portal`` from OpenAPI schema."""
    schema = target_app.openapi()
    discovered: set[tuple[str, str]] = set()
    for path, methods in schema.get("paths", {}).items():
        for method_name, spec in methods.items():
            method_upper = method_name.upper()
            if method_upper in HTTP_METHODS and SUPERADMIN_TAG in (spec.get("tags") or []):
                discovered.add((method_upper, path))
    return sorted(discovered, key=lambda item: (item[1], item[0]))


DISCOVERED_SUPERADMIN_ROUTES = discover_superadmin_routes_from_app(app)
PROTECTED_SUPERADMIN_ROUTES = [
    op for op in DISCOVERED_SUPERADMIN_ROUTES if op not in PUBLIC_OR_DEMO_EXEMPTIONS
]


def _resolve_path_and_kwargs(method: str, path_template: str) -> tuple[str, dict[str, Any]]:
    def _sub(match: re.Match[str]) -> str:
        name = match.group(1)
        return _PATH_PARAM_VALUES.get(name, f"matrix_nonexistent_{name}")

    resolved_path = re.sub(r"\{([^}]+)\}", _sub, path_template)
    spec = ROUTE_REQUEST_BODIES.get((method, path_template))
    if spec is not None:
        return resolved_path, dict(spec)
    if method in {"POST", "PUT", "PATCH"}:
        return resolved_path, {"json": {}}
    return resolved_path, {}


def _mint_expired_superadmin_token() -> str:
    now = datetime.now(timezone.utc)
    past = now - timedelta(hours=2)
    payload = {
        "admin_id": "superadmin_matrix",
        "email": "admin@eklavya.ai",
        "name": "Matrix SuperAdmin",
        "role": "superadmin",
        "iat": int((past - timedelta(hours=1)).timestamp()),
        "exp": int(past.timestamp()),
        "type": "access",
    }
    return jwt.encode(payload, _get_jwt_secret(), algorithm=JWT_ALGORITHM)


def _mint_tampered_superadmin_token() -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "admin_id": "superadmin_matrix",
        "email": "admin@eklavya.ai",
        "name": "Matrix SuperAdmin",
        "role": "superadmin",
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(hours=1)).timestamp()),
        "type": "access",
    }
    return jwt.encode(payload, "matrix_wrong_jwt_secret_key_99999", algorithm=JWT_ALGORITHM)


def _auth_headers_for_case(client: TestClient, case: str) -> dict[str, str]:
    if case == "no_token":
        return {}
    if case == "parent_token":
        tok = token_service.generate_access_token(
            parent_id="parent_matrix",
            email="parent_matrix@example.com",
        )
        return {"Authorization": f"Bearer {tok}"}
    if case == "student_token":
        tok = token_service.generate_student_access_token(
            child_id="student_matrix",
            username="student_matrix",
            name="Matrix Student",
        )
        return {"Authorization": f"Bearer {tok}"}
    if case == "tampered_signature":
        return {"Authorization": f"Bearer {_mint_tampered_superadmin_token()}"}
    if case == "expired_token":
        return {"Authorization": f"Bearer {_mint_expired_superadmin_token()}"}
    if case in {"revoked_token", "valid_superadmin"}:
        tok = token_service.generate_superadmin_access_token(
            admin_id="superadmin_matrix",
            email="admin@eklavya.ai",
            name="Matrix SuperAdmin",
        )
        headers = {"Authorization": f"Bearer {tok}"}
        if case == "revoked_token":
            logout_resp = client.post("/api/superadmin/logout", headers=headers)
            assert logout_resp.status_code == 200, (
                f"Expected /api/superadmin/logout to succeed before revocation check, "
                f"got {logout_resp.status_code}: {logout_resp.text}"
            )
        return headers
    raise ValueError(f"Unknown auth matrix case: {case}")


def test_discovered_superadmin_routes_inventory():
    """Verify dynamic app.routes discovery matches OpenAPI and covers all 35+ protected routes."""
    via_routes = discover_superadmin_routes_from_app(app)
    via_openapi = discover_superadmin_routes_from_openapi(app)
    assert via_routes == via_openapi
    assert len(PROTECTED_SUPERADMIN_ROUTES) >= 35
    for exempt in PUBLIC_OR_DEMO_EXEMPTIONS:
        assert exempt in via_routes


def test_public_and_demo_routes_guardrails(client: TestClient):
    """Ensure intentionally exempt routes enforce their own security guardrails."""
    # Public counters accessible without auth
    pub_resp = client.get("/api/superadmin/public-stats")
    assert pub_resp.status_code == 200

    # Login rejects bad credentials with 401
    bad_login = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "wrong-matrix-password"},
    )
    assert bad_login.status_code == 401

    # Demo session must never elevate to superadmin and must lock down in production
    elevate_resp = client.post("/api/superadmin/demo-session", json={"role": "superadmin"})
    assert elevate_resp.status_code == 403

    with patch.dict(os.environ, {"ENVIRONMENT": "production"}):
        prod_resp = client.post("/api/superadmin/demo-session", json={"role": "student"})
        assert prod_resp.status_code == 403


@pytest.mark.parametrize("method,path_template", PROTECTED_SUPERADMIN_ROUTES)
@pytest.mark.parametrize("auth_case,expected_status", AUTH_CASES)
def test_superadmin_authorization_matrix(
    client: TestClient,
    method: str,
    path_template: str,
    auth_case: str,
    expected_status: int | None,
):
    """Assert all 7 authorization scenarios across every discovered protected SuperAdmin route."""
    resolved_path, req_kwargs = _resolve_path_and_kwargs(method, path_template)
    headers = _auth_headers_for_case(client, auth_case)

    response = client.request(method, resolved_path, headers=headers, **req_kwargs)

    if expected_status is not None:
        assert response.status_code == expected_status, (
            f"[{auth_case}] {method} {resolved_path} expected {expected_status}, "
            f"got {response.status_code}: {response.text[:300]}"
        )
    else:
        assert response.status_code not in (401, 403), (
            f"[valid_superadmin] {method} {resolved_path} was rejected with auth error "
            f"{response.status_code}: {response.text[:300]}"
        )
        assert response.status_code < 500, (
            f"[valid_superadmin] {method} {resolved_path} raised server error "
            f"{response.status_code}: {response.text[:300]}"
        )
        allowed_statuses = ROUTE_EXPECTED_STATUS.get((method, path_template), {200})
        assert response.status_code in allowed_statuses, (
            f"[valid_superadmin] {method} {resolved_path} expected one of "
            f"{sorted(allowed_statuses)}, got {response.status_code}: {response.text[:300]}"
        )
