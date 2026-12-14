"""
Shared AI execution contract (GAP-049).

Every AI surface (Hermes, doubt solver, similar questions, rank/cutoff
prediction, Snap & Solve) builds on this contract so identity/context,
failure semantics, mock labeling, usage metering, and estimate disclaimers
are uniform instead of per-endpoint ad hoc.

Core rules:
- Failures are typed and honest: AIProviderUnavailableError -> 503,
  AIQuotaExceededError -> 429. Handlers never synthesize content on failure.
- Mock/dev responses are labeled ``mock: true`` so no consumer can mistake
  deterministic output for a live model.
- Predictions are labeled ``estimate_kind: "statistical_estimate"`` with a
  measured-uncertainty disclaimer instead of fixed confidence claims.
- Usage is metered per student/day in the durable ``hermes_usage`` ledger.
"""

import logging
import os
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any, Dict, Optional

logger = logging.getLogger(__name__)


class AIProviderUnavailableError(RuntimeError):
    """The AI provider is unconfigured or unreachable -> HTTP 503."""


class AIQuotaExceededError(RuntimeError):
    """The caller exceeded a usage/quota policy -> HTTP 429."""


@dataclass
class AIExecutionContext:
    """Verified context every AI call must carry."""

    student_id: str
    exam_scope: str = "JEE_MAIN"
    language: str = "en"
    provider: str = "gemini"
    mock: bool = False
    entitlement: str = "free"
    metadata: Dict[str, Any] = field(default_factory=dict)

    def public_dict(self) -> Dict[str, Any]:
        return {
            "student_id": self.student_id,
            "exam_scope": self.exam_scope,
            "language": self.language,
            "provider": self.provider,
            "mock": self.mock,
            "entitlement": self.entitlement,
        }


def provider_configured() -> bool:
    """True when a live provider key is present (mock mode excluded)."""
    return bool(os.getenv("GOOGLE_API_KEY"))


def require_provider(mock: bool) -> None:
    """Preflight guard: fail fast (503) before any streaming/headers when the
    live provider is required but unconfigured."""
    if mock:
        return
    if not provider_configured():
        raise AIProviderUnavailableError(
            "The AI provider is not configured on this environment."
        )


ESTIMATE_DISCLAIMER = (
    "Statistical estimate derived from heuristic calibration, not an "
    "independently validated prediction. Actual rank/percentile depends on "
    "exam difficulty, cohort performance, and scoring normalization."
)


def estimate_payload(value: Any, basis: str, **extra: Any) -> Dict[str, Any]:
    """Standard labeling for heuristic predictions (rank/percentile/etc.)."""
    return {
        "value": value,
        "estimate_kind": "statistical_estimate",
        "basis": basis,
        "disclaimer": ESTIMATE_DISCLAIMER,
        **extra,
    }


def meter_usage(student_id: str, feature: str, tokens_used: int = 0) -> None:
    """Durable per-student/day usage ledger (hermes_usage)."""
    try:
        from utils.firebase_config import get_firestore_client

        today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        db = get_firestore_client()
        ref = db.collection("hermes_usage").document(f"{student_id}_{today}")
        doc = ref.get()
        data = doc.to_dict() if doc.exists else {}
        features = data.get("features") or {}
        entry = features.get(feature) or {"calls": 0, "tokens": 0}
        entry["calls"] = entry.get("calls", 0) + 1
        entry["tokens"] = entry.get("tokens", 0) + max(0, tokens_used)
        features[feature] = entry
        ref.set(
            {
                "student_id": student_id,
                "date": today,
                                "features": features,
                "updated_at": datetime.now(timezone.utc).isoformat(),
            }
        )
    except Exception as e:
        logger.warning(f"Usage metering failed for {student_id}/{feature}: {e}")


def daily_usage(student_id: str, feature: str) -> int:
    try:
        from utils.firebase_config import get_firestore_client

        today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
        doc = (
            get_firestore_client()
            .collection("hermes_usage")
            .document(f"{student_id}_{today}")
            .get()
        )
        if not doc.exists:
            return 0
        features = (doc.to_dict() or {}).get("features") or {}
        return int((features.get(feature) or {}).get("calls", 0))
    except Exception:
        return 0
