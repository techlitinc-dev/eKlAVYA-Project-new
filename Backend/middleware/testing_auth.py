"""
Testing Authentication Middleware

This module provides a testing authentication bypass for development
and testing purposes. It should only be used in development environments.

Author: Mentor AI Team
Version: 1.0.0
"""

import logging
from typing import Optional

from fastapi import Header, HTTPException, status

# Configure logging
logger = logging.getLogger(__name__)


class MockUserDict(str):
    """String subclass that also allows dict-style access for both string and dict callers."""
    def __new__(cls, uid: str = "test_parent_123"):
        s = super().__new__(cls, str(uid))
        s._dict = {
            "user_id": str(uid),
            "parent_id": str(uid),
            "student_id": str(uid),
        }
        return s

    def __getitem__(self, key):
        return self._dict.get(key)

    def __setitem__(self, key, value):
        self._dict[key] = value

    def get(self, key, default=None):
        return self._dict.get(key, default)


async def get_current_user_testing(
    authorization: Optional[str] = Header(None)
) -> MockUserDict:
    """
    Authentication dependency: extracts and VERIFIES the bearer token.

    Despite the historical name, this no longer bypasses authentication:
    - Missing Authorization header -> 401
    - Invalid/expired/forged token -> 401 (no unverified-claims fallback)
    """
    if not authorization or "Bearer " not in authorization:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please login.",
        )
    try:
        from services.token_service import verify_token
        token = authorization.split("Bearer ")[1].strip()
        payload = verify_token(token)
    except Exception as e:
        logger.warning(f"Token verification failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token. Please login again.",
        )

    p_id = payload.get("parent_id")
    s_id = payload.get("student_id") or payload.get("child_id")
    uid = s_id or p_id
    if not uid:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token does not identify a user. Please login again.",
        )
    d = MockUserDict(uid)
    if p_id:
        d["parent_id"] = p_id
    if s_id:
        d["student_id"] = s_id
        d["is_student"] = True
        d["is_parent"] = False
    else:
        d["student_id"] = None
        d["is_student"] = False
        d["is_parent"] = True
    return d


async def get_current_student_testing(
    authorization: Optional[str] = Header(None)
) -> MockUserDict:
    """
    Student authentication dependency: requires a valid student token.
    """
    if not authorization or "Bearer " not in authorization:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please login.",
        )
    try:
        from services.token_service import verify_token
        token = authorization.split("Bearer ")[1].strip()
        payload = verify_token(token)
    except Exception as e:
        logger.warning(f"Student token verification failed: {e}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token. Please login again.",
        )
    s_id = payload.get("student_id") or payload.get("child_id")
    if not s_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This endpoint requires a student account.",
        )
    d = MockUserDict(s_id)
    p_id = payload.get("parent_id")
    d["student_id"] = s_id
    if p_id:
        d["parent_id"] = p_id
    return d


# Aliases for consistent dependency injection across modules
get_current_user = get_current_user_testing
get_current_student = get_current_student_testing
