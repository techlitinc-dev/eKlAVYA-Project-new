"""
JWT issuance/verification tests for token_service.

Guards the UTC fix: token iat/exp must be true timezone-aware UTC epochs
(independent of the server timezone) with the intended lifetimes, and
verification must accept valid tokens while rejecting expired, malformed
and wrongly-signed ones.
"""

import os
import sys
from datetime import datetime, timedelta, timezone

import jwt as pyjwt
import pytest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from services import token_service  # noqa: E402


def _true_utc_epoch() -> int:
    return int(datetime.now(timezone.utc).timestamp())


class TestTokenIssuanceUTC:
    def test_student_token_lifetime_and_iat_are_true_utc(self):
        tok = token_service.generate_student_access_token(child_id="child_tz", username="tz_user")
        claims = pyjwt.decode(tok, options={"verify_signature": False})
        now = _true_utc_epoch()
        # iat must be "now" in UTC — the naive-utcnow bug placed it ~5.5h in
        # the past on IST servers.
        assert abs(claims["iat"] - now) < 120
        assert claims["exp"] - claims["iat"] == token_service.ACCESS_TOKEN_EXPIRY
        assert claims["child_id"] == "child_tz"
        assert claims["is_student"] is True

    def test_parent_token_lifetime_is_true_utc(self):
        tok = token_service.generate_access_token(parent_id="parent_tz")
        claims = pyjwt.decode(tok, options={"verify_signature": False})
        now = _true_utc_epoch()
        assert abs(claims["iat"] - now) < 120
        assert claims["exp"] - claims["iat"] == token_service.ACCESS_TOKEN_EXPIRY

    def test_superadmin_token_lifetime_is_true_utc(self):
        tok = token_service.generate_superadmin_access_token(
            admin_id="admin_tz", email="admin_tz@eklavya.ai"
        )
        claims = pyjwt.decode(tok, options={"verify_signature": False})
        now = _true_utc_epoch()
        assert abs(claims["iat"] - now) < 120
        assert claims["exp"] - claims["iat"] == token_service.ACCESS_TOKEN_EXPIRY

    def test_refresh_token_lifetime_is_true_utc(self):
        tok = token_service.generate_refresh_token(parent_id="parent_tz")
        claims = pyjwt.decode(tok, options={"verify_signature": False})
        now = _true_utc_epoch()
        assert abs(claims["iat"] - now) < 120
        assert claims["exp"] - claims["iat"] == token_service.REFRESH_TOKEN_EXPIRY


class TestTokenVerification:
    def test_valid_tokens_verify(self):
        student = token_service.generate_student_access_token(child_id="child_v", username="v")
        parent = token_service.generate_access_token(parent_id="parent_v")
        admin = token_service.generate_superadmin_access_token(admin_id="admin_v", email="a@v.ai")
        assert token_service.verify_token(student)["child_id"] == "child_v"
        assert token_service.verify_token(parent)["parent_id"] == "parent_v"
        assert token_service.verify_token(admin)["role"] == "superadmin"

    def test_expired_token_rejected(self):
        now = datetime.now(timezone.utc)
        payload = {
            "child_id": "child_exp",
            "student_id": "child_exp",
            "username": "exp",
            "is_student": True,
            "iat": int((now - timedelta(hours=2)).timestamp()),
            "exp": int((now - timedelta(hours=1)).timestamp()),
            "type": "access",
        }
        tok = pyjwt.encode(payload, token_service._get_jwt_secret(), algorithm="HS256")
        with pytest.raises(Exception):
            token_service.verify_token(tok)

    def test_malformed_tokens_rejected(self):
        for bad in ("not-a-jwt", "abc.def.ghi", "", "x" * 30):
            with pytest.raises(Exception):
                token_service.verify_token(bad)

    def test_wrongly_signed_token_rejected(self):
        now = datetime.now(timezone.utc)
        payload = {
            "child_id": "child_forged",
            "student_id": "child_forged",
            "username": "forged",
            "is_student": True,
            "iat": int(now.timestamp()),
            "exp": int((now + timedelta(hours=1)).timestamp()),
            "type": "access",
        }
        tok = pyjwt.encode(payload, "wrong-secret-wrong-secret-wrong!", algorithm="HS256")
        with pytest.raises(Exception):
            token_service.verify_token(tok)

    def test_expiry_is_timezone_independent(self, monkeypatch):
        # Reissue under a different process timezone: epochs must not shift.
        import time

        if not hasattr(time, "tzset"):
            pytest.skip("tzset unavailable on this platform")
        tok_ist = token_service.generate_student_access_token(child_id="child_tz2", username="tz2")
        claims_ist = pyjwt.decode(tok_ist, options={"verify_signature": False})
        monkeypatch.setenv("TZ", "America/New_York")
        time.tzset()
        try:
            tok_ny = token_service.generate_student_access_token(child_id="child_tz2", username="tz2")
        finally:
            monkeypatch.delenv("TZ", raising=False)
            time.tzset()
        claims_ny = pyjwt.decode(tok_ny, options={"verify_signature": False})
        assert claims_ist["exp"] - claims_ist["iat"] == claims_ny["exp"] - claims_ny["iat"]
        # iat must track true UTC now in both timezones (±2 min)
        assert abs(claims_ny["iat"] - _true_utc_epoch()) < 120
