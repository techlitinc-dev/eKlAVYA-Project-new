"""
Password hashing helpers.

Uses the raw bcrypt package directly because passlib's bcrypt wrapper is
incompatible with bcrypt>=4.1 on this runtime. Hashing is fail-closed: a
provider failure never falls back to plaintext storage.
"""

import logging
from typing import Optional

logger = logging.getLogger(__name__)


class PasswordHashingError(RuntimeError):
    """Raised when a password cannot be hashed safely."""


def hash_password(plain_password: str) -> str:
    """Hash a password with bcrypt or fail closed."""
    try:
        import bcrypt
        return bcrypt.hashpw(plain_password.encode("utf-8")[:72], bcrypt.gensalt(rounds=12)).decode("utf-8")
    except Exception as e:
        logger.error(f"bcrypt hashing unavailable; refusing plaintext storage: {e}")
        raise PasswordHashingError("Password hashing is temporarily unavailable. Please try again.")


def verify_password(
    plain_password: str,
    stored: Optional[str],
) -> bool:
    """
    Verify only against bcrypt/approved hashes.

    Legacy plaintext documents are rejected deliberately. They require an
    approved password-rotation migration before those accounts can sign in;
    this avoids silently preserving plaintext credentials as an auth path.
    """
    if not stored:
        return False
    if stored == plain_password:
        logger.error("Rejected legacy plaintext password comparison; password rotation is required.")
        return False
    if stored.startswith("$2"):
        try:
            import bcrypt
            return bcrypt.checkpw(plain_password.encode("utf-8")[:72], stored.encode("utf-8"))
        except Exception as e:
            logger.warning(f"bcrypt verification failed: {e}")
            return False
    return False
