"""
SuperAdmin Security Remediation — Comprehensive Test Suite

Verifies:
1. Missing Authorization header -> 401 Unauthorized
2. Invalid JWT (bad signature) -> 401 Unauthorized
3. Expired JWT -> 401 Unauthorized
4. Malformed token format -> 401 Unauthorized
5. Parent token accessing SuperAdmin endpoint -> 403 Forbidden
6. Student token accessing SuperAdmin endpoint -> 403 Forbidden
7. Valid SuperAdmin token accessing SuperAdmin endpoint -> 200 Authorized
8. Invalid SuperAdmin password -> 401 Unauthorized
9. Valid SuperAdmin credentials -> 200 OK + valid JWT token issued
10. All protected administrative endpoints enforce SuperAdmin authentication
11. Error responses are clean and do not leak stack traces or internal secrets
"""

from datetime import datetime, timedelta
import jwt
import pytest
from fastapi.testclient import TestClient

from services import token_service
from services.token_service import _get_jwt_secret, JWT_ALGORITHM


def extract_error_message(response) -> str:
    """Helper to extract error message from standard eKlAVYA envelope or default FastAPI detail."""
    try:
        data = response.json()
        if isinstance(data, dict):
            if "error" in data and isinstance(data["error"], dict):
                return str(data["error"].get("message", ""))
            if "detail" in data:
                return str(data["detail"])
    except Exception:
        pass
    return response.text


@pytest.fixture
def superadmin_token():
    return token_service.generate_superadmin_access_token(
        admin_id="test_admin_sec",
        email="admin@eklavya.ai",
        name="Test SuperAdmin",
    )


@pytest.fixture
def parent_token():
    return token_service.generate_access_token(
        parent_id="test_parent_sec",
        email="parent_sec@example.com",
    )


@pytest.fixture
def student_token():
    return token_service.generate_student_access_token(
        child_id="test_child_sec",
        username="student_sec",
        name="Sec Student",
    )


@pytest.fixture
def expired_superadmin_token():
    secret = _get_jwt_secret()
    past = datetime.utcnow() - timedelta(hours=2)
    payload = {
        "admin_id": "test_admin_sec",
        "email": "admin@eklavya.ai",
        "role": "superadmin",
        "iat": int((past - timedelta(hours=1)).timestamp()),
        "exp": int(past.timestamp()),
        "type": "access",
    }
    return jwt.encode(payload, secret, algorithm=JWT_ALGORITHM)


@pytest.fixture
def invalid_signature_token():
    payload = {
        "admin_id": "test_admin_sec",
        "email": "admin@eklavya.ai",
        "role": "superadmin",
        "iat": int(datetime.utcnow().timestamp()),
        "exp": int((datetime.utcnow() + timedelta(hours=1)).timestamp()),
        "type": "access",
    }
    return jwt.encode(payload, "completely_wrong_secret_key_12345", algorithm=JWT_ALGORITHM)


# ─── Condition 1: Missing Authorization Header ──────────────────────────────

def test_missing_authorization_header(client: TestClient):
    response = client.get("/api/superadmin/overview")
    assert response.status_code == 401
    err_msg = extract_error_message(response)
    assert "Authorization header required" in err_msg


# ─── Condition 2: Invalid JWT Signature ─────────────────────────────────────

def test_invalid_jwt_signature(client: TestClient, invalid_signature_token):
    headers = {"Authorization": f"Bearer {invalid_signature_token}"}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 401
    err_msg = extract_error_message(response)
    assert "Invalid token" in err_msg or "Authentication failed" in err_msg


# ─── Condition 3: Expired JWT ───────────────────────────────────────────────

def test_expired_jwt(client: TestClient, expired_superadmin_token):
    headers = {"Authorization": f"Bearer {expired_superadmin_token}"}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 401
    err_msg = extract_error_message(response)
    assert "expired" in err_msg.lower()


# ─── Condition 4: Malformed Token ───────────────────────────────────────────

@pytest.mark.parametrize("bad_auth_header", [
    "NotBearer token123",
    "Bearer",
    "Bearer    ",
    "Bearer not.a.valid.jwt.structure",
    "Token xyz123",
])
def test_malformed_token(client: TestClient, bad_auth_header):
    headers = {"Authorization": bad_auth_header}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 401
    err_msg = extract_error_message(response)
    assert len(err_msg) > 0


# ─── Condition 5: Parent Token Rejected on SuperAdmin Endpoints ─────────────

def test_parent_token_forbidden(client: TestClient, parent_token):
    headers = {"Authorization": f"Bearer {parent_token}"}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 403
    err_msg = extract_error_message(response)
    assert "SuperAdmin privileges required" in err_msg


# ─── Condition 6: Student Token Rejected on SuperAdmin Endpoints ────────────

def test_student_token_forbidden(client: TestClient, student_token):
    headers = {"Authorization": f"Bearer {student_token}"}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 403
    err_msg = extract_error_message(response)
    assert "SuperAdmin privileges required" in err_msg


# ─── Condition 7: Valid SuperAdmin Token Authorized ─────────────────────────

def test_valid_superadmin_token_authorized(client: TestClient, superadmin_token):
    headers = {"Authorization": f"Bearer {superadmin_token}"}
    response = client.get("/api/superadmin/overview", headers=headers)
    assert response.status_code == 200
    data = response.json()
    assert data["status"] is True
    assert "kpis" in data


# ─── Condition 8: Invalid SuperAdmin Password Rejected ──────────────────────

@pytest.mark.parametrize("email,password", [
    ("admin@eklavya.ai", "WrongPassword!"),
    ("admin@eklavya.ai", ""),
    ("admin@eklavya.ai", "123456"),
    ("notadmin@eklavya.ai", "SuperAdmin123!"),
    ("attacker_admin@domain.com", "SuperAdmin123!"),
])
def test_superadmin_login_invalid_credentials(client: TestClient, email, password):
    response = client.post("/api/superadmin/login", json={"email": email, "password": password})
    assert response.status_code == 401
    err_msg = extract_error_message(response)
    assert "Invalid SuperAdmin credentials" in err_msg
    assert "token" not in response.json()


# ─── Condition 9: Valid SuperAdmin Credentials Succeeded ────────────────────

def test_superadmin_login_success(client: TestClient):
    response = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["status"] is True
    assert "token" in data
    assert data["role"] == "superadmin"
    assert data["email"] == "admin@eklavya.ai"

    # Verify the issued token works on protected endpoints
    issued_token = data["token"]
    headers = {"Authorization": f"Bearer {issued_token}"}
    verify_res = client.get("/api/superadmin/overview", headers=headers)
    assert verify_res.status_code == 200


# ─── Condition 10: All Protected SuperAdmin Endpoints Checked ───────────────

PROTECTED_ENDPOINTS = [
    ("GET", "/api/superadmin/overview", None),
    ("GET", "/api/superadmin/users", None),
    ("POST", "/api/superadmin/users/action", {"action": "award_xp", "target_id": "child_test"}),
    ("GET", "/api/superadmin/questions", None),
    ("POST", "/api/superadmin/questions", {
        "statementHtml": "<p>Test</p>", "solutionHtml": "<p>Sol</p>"
    }),
    ("PUT", "/api/superadmin/questions/q_test", {
        "statementHtml": "<p>Updated</p>", "solutionHtml": "<p>Sol</p>"
    }),
    ("DELETE", "/api/superadmin/questions/q_test", None),
    ("GET", "/api/superadmin/flashcards", None),
    ("POST", "/api/superadmin/flashcards", {
        "title": "Test Card", "frontText": "Q", "backFormulaHtml": "A"
    }),
    ("DELETE", "/api/superadmin/flashcards/card_test", None),
    ("GET", "/api/superadmin/colleges", None),
    ("PUT", "/api/superadmin/colleges/col_test", {
        "branchCode": "CSE", "cutoffs": {"GEN": 100}
    }),
    ("GET", "/api/superadmin/assessments", None),
    ("GET", "/api/superadmin/system-config", None),
    ("PUT", "/api/superadmin/system-config", {"free_daily_chat_cap": 10}),
    ("GET", "/api/superadmin/tests", None),
    ("GET", "/api/superadmin/submissions", None),
    ("GET", "/api/superadmin/analytics", None),
    ("GET", "/api/superadmin/schedules", None),
    ("GET", "/api/superadmin/workflow-stats", None),
]


@pytest.mark.parametrize("method,path,payload", PROTECTED_ENDPOINTS)
def test_all_protected_endpoints_reject_unauthenticated(client: TestClient, method, path, payload):
    kwargs = {}
    if payload is not None:
        kwargs["json"] = payload

    # 1. Unauthenticated -> 401
    resp = client.request(method, path, **kwargs)
    assert resp.status_code == 401, f"{method} {path} did not return 401 unauthenticated (got {resp.status_code})"


@pytest.mark.parametrize("method,path,payload", PROTECTED_ENDPOINTS)
def test_all_protected_endpoints_reject_student_role(client: TestClient, student_token, method, path, payload):
    kwargs = {"headers": {"Authorization": f"Bearer {student_token}"}}
    if payload is not None:
        kwargs["json"] = payload

    # 2. Student token -> 403
    resp = client.request(method, path, **kwargs)
    assert resp.status_code == 403, f"{method} {path} did not return 403 for student token (got {resp.status_code})"


@pytest.mark.parametrize("method,path,payload", PROTECTED_ENDPOINTS)
def test_all_protected_endpoints_reject_parent_role(client: TestClient, parent_token, method, path, payload):
    kwargs = {"headers": {"Authorization": f"Bearer {parent_token}"}}
    if payload is not None:
        kwargs["json"] = payload

    # 3. Parent token -> 403
    resp = client.request(method, path, **kwargs)
    assert resp.status_code == 403, f"{method} {path} did not return 403 for parent token (got {resp.status_code})"


# ─── Condition 11: Error Responses Leak No Sensitive Details ────────────────

def test_no_sensitive_leakage_in_error_responses(client: TestClient):
    resp = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "' OR 1=1 --"},
    )
    assert resp.status_code == 401
    err_msg = extract_error_message(resp)
    assert len(err_msg) > 0

    # Verify no traceback keywords or internal module paths leaked
    raw_text = resp.text.lower()
    for sensitive in ["traceback", "password_hash", "$2b$", "secret_key", "environ", "exception:"]:
        assert sensitive not in raw_text, f"Potential sensitive leak found: {sensitive}"


# ─── Hardening Verifications ────────────────────────────────────────────────

def test_production_missing_superadmin_credentials(client: TestClient, monkeypatch):
    """Production fails securely if SUPERADMIN_PASSWORD_HASH is missing."""
    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.delenv("SUPERADMIN_PASSWORD_HASH", raising=False)
    monkeypatch.delenv("SUPERADMIN_PASSWORD", raising=False)

    resp = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert resp.status_code == 401
    err_msg = extract_error_message(resp)
    assert "Invalid SuperAdmin credentials" in err_msg
    assert "token" not in resp.json()


def test_production_default_password_unavailable(client: TestClient, monkeypatch):
    """In production, the default development password (SuperAdmin123!) cannot be used."""
    monkeypatch.setenv("ENVIRONMENT", "production")
    # Even if someone accidentally passed the dev hash
    monkeypatch.setenv(
        "SUPERADMIN_PASSWORD_HASH",
        "$2b$12$xaGSvIezWdLZjtmp5lXAGOrnr28mXIb00SkaA.4VFZe97VQ6URR26",
    )

    resp = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert resp.status_code == 401
    assert "token" not in resp.json()


def test_production_custom_hash_authentication(client: TestClient, monkeypatch):
    """In production, custom bcrypt hash works, while default password fails."""
    import bcrypt

    custom_pass = "CustomProdPassword#2026!"
    custom_hash = bcrypt.hashpw(custom_pass.encode("utf-8"), bcrypt.gensalt()).decode()

    monkeypatch.setenv("ENVIRONMENT", "production")
    monkeypatch.setenv("JWT_SECRET", "super_secure_production_secret_key_at_least_32_chars_123456789")
    monkeypatch.setenv("SUPERADMIN_PASSWORD_HASH", custom_hash)

    # 1. Default password rejected
    resp_def = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert resp_def.status_code == 401

    # 2. Custom strong password accepted
    resp_ok = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": custom_pass},
    )
    assert resp_ok.status_code == 200
    assert "token" in resp_ok.json()


def test_production_jwt_secret_validation(monkeypatch):
    """Production fails securely if JWT secret is missing, short, or placeholder."""
    from services.token_service import _get_jwt_secret
    from core.config import load_settings

    monkeypatch.setenv("ENVIRONMENT", "production")

    # 1. Missing secret
    monkeypatch.delenv("JWT_SECRET", raising=False)
    monkeypatch.delenv("JWT_SECRET_KEY", raising=False)
    with pytest.raises(ValueError) as exc:
        _get_jwt_secret()
    assert "JWT_SECRET environment variable is not set" in str(exc.value)

    # 2. Known placeholder secret
    monkeypatch.setenv("JWT_SECRET", "your_secret_key_here_generate_with_openssl_rand_hex_32")
    with pytest.raises(ValueError) as exc2:
        _get_jwt_secret()
    assert "Insecure or default JWT_SECRET detected in production" in str(exc2.value)

    # 3. Startup validation in load_settings() fails for production with default credentials
    with pytest.raises(RuntimeError):
        load_settings()


def test_demo_endpoint_disabled_in_production(client: TestClient, monkeypatch):
    """POST /api/superadmin/demo-session is strictly disabled in production."""
    monkeypatch.setenv("ENVIRONMENT", "production")
    resp = client.post("/api/superadmin/demo-session", json={"role": "student"})
    assert resp.status_code == 403
    err_msg = extract_error_message(resp)
    assert "disabled in production" in err_msg.lower()


def test_demo_endpoint_cannot_create_superadmin_in_development(client: TestClient, monkeypatch):
    """POST /api/superadmin/demo-session refuses to create SuperAdmin sessions."""
    # Pin demo seeding on: a DEMO_SEEDING=false .env hits the earlier
    # config-disabled branch, never reaching the SuperAdmin prohibition.
    from core.config import reset_settings_cache
    monkeypatch.setenv("DEMO_SEEDING", "true")
    reset_settings_cache()
    try:
        resp = client.post("/api/superadmin/demo-session", json={"role": "superadmin"})
        assert resp.status_code == 403
        err_msg = extract_error_message(resp)
        assert "SuperAdmin demo sessions are prohibited" in err_msg

        # Student demo request returns student and parent, but never superadmin
        resp_stud = client.post("/api/superadmin/demo-session", json={"role": "student"})
        assert resp_stud.status_code == 200
        data = resp_stud.json()
        assert "all_sessions" in data
        assert "superadmin" not in data["all_sessions"]
    finally:
        reset_settings_cache()


def test_superadmin_logout_revokes_token_and_blocks_further_access(client: TestClient):
    """Logging out revokes the session in Firestore and blocks subsequent access."""
    # 1. Log in as SuperAdmin
    login_resp = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert login_resp.status_code == 200
    token = login_resp.json()["token"]
    headers = {"Authorization": f"Bearer {token}"}

    # 2. Access overview before logout -> 200 OK
    overview_resp = client.get("/api/superadmin/overview", headers=headers)
    assert overview_resp.status_code == 200

    # 3. Call SuperAdmin logout endpoint
    logout_resp = client.post("/api/superadmin/logout", headers=headers)
    assert logout_resp.status_code == 200
    assert "Session has been revoked" in logout_resp.json()["message"]

    # 4. Access overview after logout -> 401 Unauthorized (revoked)
    subsequent_resp = client.get("/api/superadmin/overview", headers=headers)
    assert subsequent_resp.status_code == 401
    err_msg = extract_error_message(subsequent_resp)
    assert "revoked" in err_msg.lower()

    # 5. Fresh login produces a new, working token
    fresh_login = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert fresh_login.status_code == 200
    new_token = fresh_login.json()["token"]
    assert new_token != token
    fresh_headers = {"Authorization": f"Bearer {new_token}"}
    fresh_overview = client.get("/api/superadmin/overview", headers=fresh_headers)
    assert fresh_overview.status_code == 200


def test_non_superadmin_and_disabled_accounts_rejected_at_superadmin_login(client: TestClient):
    """Registered parent/student/disabled accounts must fail SuperAdmin login cleanly (401)."""
    from utils.firebase_config import get_firestore_client
    from utils.password_utils import hash_password

    db = get_firestore_client()
    db.collection("parents").document("parent_disabled_test").set(
        {
            "parent_id": "parent_disabled_test",
            "email": "disabled.parent@example.com",
            "role": "parent",
            "disabled": True,
            "password_hash": hash_password("ParentPass123!"),
        }
    )
    db.collection("parents").document("parent_active_test").set(
        {
            "parent_id": "parent_active_test",
            "email": "active.parent@example.com",
            "role": "parent",
            "disabled": False,
            "password_hash": hash_password("ParentPass123!"),
        }
    )

    for email, pw in (
        ("disabled.parent@example.com", "ParentPass123!"),
        ("disabled.parent@example.com", "SuperAdmin123!"),
        ("active.parent@example.com", "ParentPass123!"),
        ("active.parent@example.com", "SuperAdmin123!"),
        ("unknown.user@example.com", "SuperAdmin123!"),
    ):
        resp = client.post("/api/superadmin/login", json={"email": email, "password": pw})
        assert resp.status_code == 401
        assert "token" not in resp.json()


def test_custom_superadmin_email_and_bcrypt_hash_authentication(client: TestClient, monkeypatch):
    """Custom SUPERADMIN_EMAIL + bcrypt SUPERADMIN_PASSWORD_HASH replaces default credentials cleanly."""
    import bcrypt

    custom_email = "custom.operator@eklavya.ai"
    custom_password = "OperatorStrongPassword!2026"
    custom_hash = bcrypt.hashpw(custom_password.encode("utf-8"), bcrypt.gensalt(rounds=12)).decode("utf-8")

    monkeypatch.setenv("ENVIRONMENT", "development")
    monkeypatch.setenv("SUPERADMIN_EMAIL", custom_email)
    monkeypatch.setenv("SUPERADMIN_ALLOWED_EMAILS", "")
    monkeypatch.delenv("SUPERADMIN_PASSWORD", raising=False)
    monkeypatch.setenv("SUPERADMIN_PASSWORD_HASH", custom_hash)

    # Old default account no longer works (no duplicate SuperAdmin identities)
    old_resp = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "SuperAdmin123!"},
    )
    assert old_resp.status_code == 401

    # Wrong password for new email rejected cleanly
    bad_resp = client.post(
        "/api/superadmin/login",
        json={"email": custom_email, "password": "WrongPassword999!"},
    )
    assert bad_resp.status_code == 401

    # Valid new credentials issue SuperAdmin JWT and grant /overview access
    ok_resp = client.post(
        "/api/superadmin/login",
        json={"email": custom_email, "password": custom_password},
    )
    assert ok_resp.status_code == 200
    data = ok_resp.json()
    assert data["role"] == "superadmin"
    assert data["email"] == custom_email
    assert "token" in data

    overview_resp = client.get(
        "/api/superadmin/overview",
        headers={"Authorization": f"Bearer {data['token']}"},
    )
    assert overview_resp.status_code == 200
