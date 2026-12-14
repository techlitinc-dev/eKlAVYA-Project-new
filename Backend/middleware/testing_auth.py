"""
Verified legacy JWT authentication dependencies.

These dependencies support the main `/api` clients. They never trust caller
supplied user identifiers: the JWT signature, expiry, token type, role and
session revocation state are verified before any handler runs.
"""

import logging
from typing import Optional

from fastapi import Header, HTTPException, status

logger = logging.getLogger(__name__)


class MockUserDict(str):
    """String-compatible principal with dict-style access for legacy callers."""

    def __new__(cls, uid: str = "test_parent_123"):
        s = super().__new__(cls, str(uid))
        s._dict = {
            "uid": str(uid),
            "user_id": str(uid),
            "parent_id": None,
            "student_id": None,
            "child_id": None,
            "role": "parent",
            "is_student": False,
            "is_parent": True,
            "is_superadmin": False,
        }
        return s

    def __getitem__(self, key):
        return self._dict.get(key)

    def __setitem__(self, key, value):
        self._dict[key] = value

    def get(self, key, default=None):
        return self._dict.get(key, default)


def _extract_bearer_token(authorization: Optional[str]) -> str:
    if not authorization or not authorization.strip().lower().startswith("bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please login.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    token = authorization.split(" ", 1)[1].strip()
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required. Please login.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return token


def verified_principal_from_authorization(authorization: Optional[str]) -> MockUserDict:
    """Synchronous verified-principal helper for sync route dependencies."""
    token = _extract_bearer_token(authorization)

    try:
        from services import token_service
        payload = token_service.verify_token(token)
    except Exception as e:
        logger.warning(f"Token verification failed: {type(e).__name__}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token. Please login again.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    if payload.get("type") not in (None, "access"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="An access token is required for this request.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    from middleware.auth_middleware import assert_token_not_revoked
    assert_token_not_revoked(token)

    parent_id = payload.get("parent_id")
    student_id = payload.get("student_id") or payload.get("child_id")
    role = payload.get("role")
    if role == "superadmin":
        uid = payload.get("admin_id") or parent_id or payload.get("email")
    elif role == "student" or payload.get("is_student") or student_id:
        role = "student"
        uid = student_id
    else:
        role = "parent"
        uid = parent_id

    if not uid:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token does not identify a user. Please login again.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    principal = MockUserDict(str(uid))
    principal["user_id"] = str(uid)
    principal["role"] = role
    principal["parent_id"] = str(parent_id) if parent_id else None
    principal["student_id"] = str(student_id) if student_id else None
    principal["child_id"] = str(student_id) if student_id else None
    principal["is_student"] = role == "student"
    principal["is_parent"] = role == "parent"
    principal["is_superadmin"] = role == "superadmin"
    if payload.get("email"):
        principal["email"] = payload.get("email")
    if payload.get("admin_id"):
        principal["admin_id"] = payload.get("admin_id")
    return principal


async def get_verified_principal(authorization: Optional[str] = Header(None)) -> MockUserDict:
    """Verify a legacy access token and return its role-aware principal."""
    return verified_principal_from_authorization(authorization)


def _linked_child_ids(parent_id: str) -> set:
    try:
        from services.child_service import ChildService
        children = ChildService.get_children_for_parent(parent_id) or []
        out = set()
        for child in children:
            cid = child.get("child_id") if isinstance(child, dict) else getattr(child, "child_id", None)
            if cid:
                out.add(str(cid))
        return out
    except Exception as exc:
        logger.warning(f"Linked-child lookup failed for {parent_id}: {exc}")
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Unable to verify the parent-student relationship.",
        )


def authorize_student_target(principal: MockUserDict, target_student_id: str) -> str:
    """Authorize self, linked parent, or SuperAdmin access to a student record."""
    target = str(target_student_id)
    role = principal.get("role")
    if role == "student":
        if target != principal.get("student_id"):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Students may only access their own records.")
        return target
    if role == "parent":
        if target in _linked_child_ids(str(principal.get("parent_id"))):
            return target
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="You are not authorized to access this student's records.")
    if role == "superadmin":
        return target
    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="This role cannot access student records.")


def default_student_scope(principal: MockUserDict) -> str:
    """Resolve the student record a principal may act on when no explicit ID is supplied."""
    role = principal.get("role")
    if role == "student":
        return str(principal.get("student_id"))
    if role == "parent":
        children = sorted(_linked_child_ids(str(principal.get("parent_id"))))
        if children:
            return children[0]
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="No linked student is available for this parent account.")
    if role == "superadmin":
        return str(principal.get("user_id"))
    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="This role cannot access student records.")


async def resolve_student_scope(
    principal: MockUserDict,
    student_id: Optional[str] = None,
) -> str:
    if student_id:
        return authorize_student_target(principal, student_id)
    return default_student_scope(principal)


async def get_current_user_testing(
    authorization: Optional[str] = Header(None)
) -> MockUserDict:
    """General verified legacy authentication dependency."""
    return await get_verified_principal(authorization)


async def get_current_student_testing(
    authorization: Optional[str] = Header(None)
) -> MockUserDict:
    """Student-only verified legacy authentication dependency."""
    principal = await get_verified_principal(authorization)
    if principal.get("role") != "student":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This endpoint requires a student account.",
        )
    return principal


async def get_current_parent_testing(
    authorization: Optional[str] = Header(None)
) -> MockUserDict:
    """Parent-only verified legacy authentication dependency."""
    principal = await get_verified_principal(authorization)
    if principal.get("role") != "parent":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This endpoint requires a parent account.",
        )
    return principal


# Aliases for consistent dependency injection across modules
get_current_user = get_current_user_testing
get_current_student = get_current_student_testing
get_current_parent = get_current_parent_testing
