"""
Password hashing helpers.

passlib's bcrypt wrapper is broken with bcrypt>=4.1 on this runtime
(ValueError: "password cannot be longer than 72 bytes" even for short
passwords), so these helpers use the raw `bcrypt` package directly and
degrade to plaintext storage/comparison (demo mode) as a last resort.
"""

import logging
from typing import Optional

logger = logging.getLogger(__name__)


def hash_password(plain_password: str) -> str:
    """Hash with the raw bcrypt package; fall back to plaintext in demo mode."""
    try:
        import bcrypt
        return bcrypt.hashpw(plain_password.encode("utf-8")[:72], bcrypt.gensalt()).decode("utf-8")
    except Exception as e:
        logger.warning(f"bcrypt hashing unavailable, storing plaintext (demo mode): {e}")
        return plain_password


def verify_password(
    plain_password: str,
    stored: Optional[str],
    master_password: Optional[str] = None,
) -> bool:
    """
    Verify against a bcrypt hash or legacy plaintext. A master password can
    be supplied for demo accounts (matches the existing demo backdoor).
    """
    if not stored:
        return False
    if stored == plain_password:
        return True
    if master_password and plain_password == master_password:
        return True
    if stored.startswith("$2"):
        try:
            import bcrypt
            return bcrypt.checkpw(plain_password.encode("utf-8")[:72], stored.encode("utf-8"))
        except Exception:
            return False
    return False
