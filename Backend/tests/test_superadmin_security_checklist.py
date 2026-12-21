"""
Task 10.5 — SuperAdmin Security Checklist Verification Suite.

Verifies security controls mapped to Phase 10 Table 10.5:
  - Check #2:  Bcrypt cost >= 12; zero plaintext admin password in runtime code/env samples.
  - Check #3:  Login rate limit enforced (429 + Retry-After header).
  - Check #4:  Token revocation fail-closed (storage error -> 401).
  - Check #10: SOUL prompt full-text reveal emits durable audit entry.
  - Check #13: Cache-Control: no-store enforced on API responses.
  - Check #14: Production boot requires explicit non-default SUPERADMIN_PASSWORD_HASH.
  - Check #15: GAP-041 error envelope hides internal tracebacks/secrets.
"""

from __future__ import annotations

from pathlib import Path
import re
import bcrypt
from fastapi.testclient import TestClient
import pytest

from core.config import Settings, validate_environment_settings
from routers.superadmin_router import DEV_DEFAULT_SUPERADMIN_HASH
from services import token_service
from utils.password_utils import hash_password


def _bcrypt_cost(bcrypt_hash: str) -> int:
    match = re.match(r"^\$2[aby]\$(\d{2})\$", bcrypt_hash.strip())
    assert match, f"Invalid bcrypt prefix: {bcrypt_hash[:12]}"
    return int(match.group(1))


def test_check_02_bcrypt_cost_ge_12_and_no_plaintext_admin_password():
    """Check #2: Bcrypt cost >= 12 and no plaintext SuperAdmin password in runtime source or env samples."""
    assert _bcrypt_cost(DEV_DEFAULT_SUPERADMIN_HASH) >= 12
    generated_hash = hash_password("ChecklistStrongPass!2026")
    assert _bcrypt_cost(generated_hash) >= 12

    repo_root = Path(__file__).resolve().parents[2]
    runtime_dirs = [
        repo_root / "Backend" / "core",
        repo_root / "Backend" / "middleware",
        repo_root / "Backend" / "models",
        repo_root / "Backend" / "routers",
        repo_root / "Backend" / "services",
        repo_root / "Backend" / "utils",
        repo_root / "Frontend_Website" / "src",
    ]
    sample_files = [
        repo_root / "Backend" / ".env.example",
        repo_root / "Frontend_Website" / ".env.example",
    ]
    offenders: list[str] = []
    for base in runtime_dirs:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix not in {".py", ".ts", ".tsx", ".js", ".mjs"}:
                continue
            for lineno, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), start=1):
                stripped = line.strip()
                # Ignore docstring explanatory notes (not executable assignments/literals)
                if stripped.startswith(("*", "#", "//")):
                    continue
                if "SuperAdmin123!" in line:
                    offenders.append(f"{path.relative_to(repo_root)}:{lineno}")
    for sample in sample_files:
        if sample.exists() and "SuperAdmin123!" in sample.read_text(encoding="utf-8", errors="ignore"):
            offenders.append(str(sample.relative_to(repo_root)))

    assert offenders == [], f"Plaintext SuperAdmin password found in runtime/sample files: {offenders}"


def test_check_03_superadmin_login_rate_limit_429_and_retry_after(client: TestClient, monkeypatch):
    """Check #3: Brute-forcing /api/superadmin/login triggers HTTP 429 + Retry-After header."""
    from middleware import rate_limiter

    # conftest.py clears RATE_LIMITS globally for test throughput; restore the
    # production login brute-force cap to verify real middleware enforcement.
    assert rate_limiter.SUPERADMIN_LOGIN_RATE_LIMIT <= 15
    monkeypatch.setitem(
        rate_limiter.RATE_LIMITS,
        "/api/superadmin/login",
        rate_limiter.SUPERADMIN_LOGIN_RATE_LIMIT,
    )

    statuses: list[int] = []
    hit_429_response = None
    for idx in range(rate_limiter.SUPERADMIN_LOGIN_RATE_LIMIT + 5):
        resp = client.post(
            "/api/superadmin/login",
            json={"email": "admin@eklavya.ai", "password": f"wrong-attempt-{idx}"},
        )
        statuses.append(resp.status_code)
        if resp.status_code == 429:
            hit_429_response = resp
            break

    assert hit_429_response is not None, f"Expected HTTP 429 rate limit, observed statuses: {statuses}"
    retry_after = hit_429_response.headers.get("Retry-After")
    assert retry_after is not None and int(retry_after) >= 1
    assert hit_429_response.headers.get("Cache-Control") == "no-store"


def test_check_04_revocation_store_outage_fails_closed_401(client: TestClient, monkeypatch):
    """Check #4: Storage outage during revocation check fails closed with HTTP 401."""
    tok = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email="admin@eklavya.ai",
        name="SuperAdmin Checklist",
    )
    headers = {"Authorization": f"Bearer {tok}"}

    # Baseline valid request passes before outage
    ok_resp = client.get("/api/superadmin/ping", headers=headers)
    assert ok_resp.status_code == 200

    # Simulate Firestore / revocation store outage
    import middleware.auth_middleware as auth_mw

    def _boom():
        raise RuntimeError("Simulated revocation storage failure")

    monkeypatch.setattr(auth_mw, "get_firestore_client", _boom)

    fail_resp = client.get("/api/superadmin/ping", headers=headers)
    assert fail_resp.status_code == 401


def test_check_10_soul_prompt_reveal_is_audited(client: TestClient):
    """Check #10: Requesting full SOUL prompt (?reveal=full) logs a soul_prompt.reveal audit entry."""
    tok = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email="admin@eklavya.ai",
        name="SuperAdmin Checklist",
    )
    headers = {"Authorization": f"Bearer {tok}"}

    resp = client.get("/api/superadmin/system-config?reveal=full", headers=headers)
    assert resp.status_code == 200
    body = resp.json()
    assert isinstance(body.get("soul_prompt", {}).get("text"), str)
    assert len(body["soul_prompt"]["text"]) > 50
    audit_actions = [item.get("action") for item in body.get("audit_logs", {}).get("items", [])]
    assert "soul_prompt.reveal" in audit_actions


def test_check_13_no_store_security_header_on_api_responses(client: TestClient):
    """Check #13: Cache-Control: no-store is present across 200, 401, and 403 API responses."""
    unauth = client.get("/api/superadmin/overview")
    assert unauth.status_code == 401
    assert unauth.headers.get("Cache-Control") == "no-store"

    student_tok = token_service.generate_student_access_token(
        child_id="checklist_student",
        username="checklist_student",
        name="Checklist Student",
    )
    forbidden = client.get(
        "/api/superadmin/overview",
        headers={"Authorization": f"Bearer {student_tok}"},
    )
    assert forbidden.status_code == 403
    assert forbidden.headers.get("Cache-Control") == "no-store"

    admin_tok = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email="admin@eklavya.ai",
        name="SuperAdmin Checklist",
    )
    ok_resp = client.get(
        "/api/superadmin/overview",
        headers={"Authorization": f"Bearer {admin_tok}"},
    )
    assert ok_resp.status_code == 200
    assert ok_resp.headers.get("Cache-Control") == "no-store"


def test_check_14_production_boot_requires_non_default_superadmin_hash(monkeypatch, tmp_path):
    """Check #14: Production boot refuses missing or default SUPERADMIN_PASSWORD_HASH."""
    sa_file = tmp_path / "firebase-sa.json"
    sa_file.write_text("{}", encoding="utf-8")

    monkeypatch.setenv("JWT_SECRET", "prod_super_secure_jwt_secret_key_over_32_chars_long")
    monkeypatch.setenv("GOOGLE_API_KEY", "AIzaSyChecklistRealKeyFormat123456")
    monkeypatch.setenv("GEMINI_MODEL", "gemini-2.5-flash-lite")
    monkeypatch.setenv("RAZORPAY_KEY_ID", "rzp_live_ChecklistKey123")
    monkeypatch.setenv("RAZORPAY_KEY_SECRET", "live_secret_value_checklist")
    monkeypatch.setenv("FIREBASE_CREDENTIALS_PATH", str(sa_file))

    prod_settings = Settings(
        environment="production",
        testing_mode=False,
        repository_backend="firestore",
        seed_on_startup=False,
        demo_seeding=False,
        mock_providers=False,
        cors_allowed_origins=("https://app.eklavya.ai",),
    )

    # Missing SUPERADMIN_PASSWORD_HASH -> must fail boot
    monkeypatch.delenv("SUPERADMIN_PASSWORD_HASH", raising=False)
    with pytest.raises(RuntimeError, match="SUPERADMIN_PASSWORD_HASH"):
        validate_environment_settings(prod_settings)

    # Default dev hash -> must fail boot
    monkeypatch.setenv("SUPERADMIN_PASSWORD_HASH", DEV_DEFAULT_SUPERADMIN_HASH)
    with pytest.raises(RuntimeError, match="SUPERADMIN_PASSWORD_HASH"):
        validate_environment_settings(prod_settings)

    # Dedicated production bcrypt hash (cost >= 12) -> boot passes
    custom_hash = bcrypt.hashpw(b"ProdChecklistAdmin!99", bcrypt.gensalt(rounds=12)).decode("utf-8")
    monkeypatch.setenv("SUPERADMIN_PASSWORD_HASH", custom_hash)
    validate_environment_settings(prod_settings)


def test_check_15_error_envelope_hides_internals(client: TestClient):
    """Check #15: GAP-041 error envelope hides stack traces, filesystem paths, and secrets."""
    bad_login = client.post(
        "/api/superadmin/login",
        json={"email": "admin@eklavya.ai", "password": "wrong-password"},
    )
    assert bad_login.status_code == 401
    payload = bad_login.json()
    assert "error" in payload
    assert payload["error"].get("code")
    assert payload["error"].get("request_id")

    admin_tok = token_service.generate_superadmin_access_token(
        admin_id="superadmin_root",
        email="admin@eklavya.ai",
        name="SuperAdmin Checklist",
    )
    validation_err = client.put(
        "/api/superadmin/system-config",
        headers={"Authorization": f"Bearer {admin_tok}"},
        json={"hermes_free_daily_turns": 0},
    )
    assert validation_err.status_code == 422
    text = validation_err.text + bad_login.text
    for forbidden in ("Traceback", "File \"/", "SUPERADMIN_PASSWORD", DEV_DEFAULT_SUPERADMIN_HASH):
        assert forbidden not in text
