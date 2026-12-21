"""Authoritative Runtime System Configuration Service.

Phase 08 (Task 8.1 — GAP-026):
- Holds the single runtime governance config object in process memory,
  hydrated from durable Firestore document `system/config` at boot (with
  fallback hydration from legacy `system_config/global` if present).
- Write order invariant: `PUT` writes durable Firestore FIRST (`system/config`,
  plus legacy mirror `system_config/global`) and updates the in-memory mirror
  ONLY after persistence succeeds (never the reverse).
- Consumers (`hermes_agent_service`, `feature_gating_service`,
  `middleware/rate_limiter.py`, `micro_topic_service`, `MaintenanceModeMiddleware`)
  query getters with bounded refresh (`<= 1s`) and ALWAYS fail closed to the
  last known good config on read failure — never to "unlimited".
"""

from __future__ import annotations

import hashlib
import logging
import os
import threading
import time
from datetime import datetime, timezone
from typing import Any, Dict, Optional, Tuple

from core.errors import AppError, ValidationFailed

logger = logging.getLogger(__name__)


class ConfigModifiedError(AppError):
    status_code = 409
    code = "CONFIG_MODIFIED"
    message = "System configuration was modified by another request. Reload and retry."


SYSTEM_CONFIG_BOUNDS: Dict[str, Tuple[float, float]] = {
    "hermes_free_daily_turns": (1, 500),
    "hermes_premium_daily_turns": (1, 5000),
    "mastery_threshold_pct": (50.0, 100.0),
    "rate_limit_per_minute": (30, 5000),
    "concept_wall_max_locked": (0, 20),
    "passes_for_mastery": (1, 10),
}

SYSTEM_COLLECTION = "system"
SYSTEM_CONFIG_DOC = "config"
LEGACY_CONFIG_COLLECTION = "system_config"
LEGACY_CONFIG_DOC = "global"

_REFRESH_LOCK = threading.RLock()
_DEFAULT_REFRESH_SECONDS = 1.0


def _utc_iso_now() -> str:
    return datetime.now(timezone.utc).isoformat()


def _default_config_dict() -> Dict[str, Any]:
    now_iso = _utc_iso_now()
    return {
        "hermes_free_daily_turns": 5,
        "hermes_premium_daily_turns": 50,
        "mastery_threshold_pct": 80.0,
        "rate_limit_per_minute": 200,
        "maintenance_mode": False,
        "concept_wall_max_locked": 3,
        "passes_for_mastery": 2,
        "gemini_model": os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite"),
        "updated_at": now_iso,
        "updated_by": "system",
    }


def _normalize_incoming(raw: Dict[str, Any]) -> Dict[str, Any]:
    """Accept canonical Task 8.1 keys plus legacy Phase 4 aliases cleanly."""
    normalized: Dict[str, Any] = {}
    if raw.get("hermes_free_daily_turns") is not None:
        normalized["hermes_free_daily_turns"] = int(raw["hermes_free_daily_turns"])
    elif raw.get("free_daily_chat_cap") is not None:
        normalized["hermes_free_daily_turns"] = int(raw["free_daily_chat_cap"])

    if raw.get("hermes_premium_daily_turns") is not None:
        normalized["hermes_premium_daily_turns"] = int(raw["hermes_premium_daily_turns"])
    elif raw.get("premium_daily_chat_cap") is not None:
        normalized["hermes_premium_daily_turns"] = int(raw["premium_daily_chat_cap"])

    if raw.get("mastery_threshold_pct") is not None:
        normalized["mastery_threshold_pct"] = float(raw["mastery_threshold_pct"])

    if raw.get("rate_limit_per_minute") is not None:
        normalized["rate_limit_per_minute"] = int(raw["rate_limit_per_minute"])

    if raw.get("maintenance_mode") is not None:
        normalized["maintenance_mode"] = bool(raw["maintenance_mode"])

    if raw.get("concept_wall_max_locked") is not None:
        normalized["concept_wall_max_locked"] = int(raw["concept_wall_max_locked"])
    elif raw.get("failures_for_concept_wall") is not None:
        normalized["concept_wall_max_locked"] = int(raw["failures_for_concept_wall"])

    if raw.get("passes_for_mastery") is not None:
        normalized["passes_for_mastery"] = int(raw["passes_for_mastery"])

    if raw.get("gemini_model") is not None:
        normalized["gemini_model"] = str(raw["gemini_model"])

    if raw.get("updated_at") is not None:
        normalized["updated_at"] = str(raw["updated_at"])
    if raw.get("updated_by") is not None:
        normalized["updated_by"] = str(raw["updated_by"])

    return normalized


def _with_legacy_aliases(cfg: Dict[str, Any]) -> Dict[str, Any]:
    """Attach legacy field aliases so Phase 4 clients/tests continue working."""
    out = dict(cfg)
    out["free_daily_chat_cap"] = int(cfg["hermes_free_daily_turns"])
    out["premium_daily_chat_cap"] = int(cfg["hermes_premium_daily_turns"])
    out["failures_for_concept_wall"] = int(cfg["concept_wall_max_locked"])
    return out


class SystemConfigAuthority:
    """Thread-safe single runtime authority for platform configuration."""

    def __init__(self) -> None:
        self._lock = threading.RLock()
        self._config: Dict[str, Any] = _default_config_dict()
        self._last_refresh_monotonic: float = 0.0

    def _get_db(self, db: Any = None) -> Any:
        if db is not None:
            return db
        from utils.firebase_config import get_firestore_client

        return get_firestore_client()

    def hydrate(self, db: Any = None) -> Dict[str, Any]:
        """Load config from Firestore `system/config` (or legacy `system_config/global`).

        Fails closed to the last known good in-memory mirror if Firestore fails.
        """
        with self._lock:
            try:
                client = self._get_db(db)
                snap = client.collection(SYSTEM_COLLECTION).document(SYSTEM_CONFIG_DOC).get()
                stored: Optional[Dict[str, Any]] = None
                if snap.exists:
                    stored = snap.to_dict() or {}
                else:
                    legacy = client.collection(LEGACY_CONFIG_COLLECTION).document(LEGACY_CONFIG_DOC).get()
                    if legacy.exists:
                        legacy_doc = legacy.to_dict() or {}
                        stored = dict(legacy_doc.get("config") or {})
                        if "updated_at" in legacy_doc and "updated_at" not in stored:
                            stored["updated_at"] = legacy_doc["updated_at"]
                if stored:
                    self._config.update(_normalize_incoming(stored))
                self._last_refresh_monotonic = time.monotonic()
            except Exception as exc:
                logger.warning("System config hydrate failed (failing closed to last known good): %s", exc)
            return _with_legacy_aliases(self._config)

    def refresh_if_stale(self, max_age_seconds: float = _DEFAULT_REFRESH_SECONDS, db: Any = None) -> Dict[str, Any]:
        """Bounded refresh (`<= max_age_seconds`), failing closed to last known good."""
        with self._lock:
            now_mono = time.monotonic()
            if max_age_seconds > 0 and (now_mono - self._last_refresh_monotonic) < max_age_seconds:
                return _with_legacy_aliases(self._config)
            return self.hydrate(db=db)

    def reset_for_restart_simulation(self, db: Any = None) -> Dict[str, Any]:
        """Simulate process restart: clear in-memory mirror back to defaults, then re-hydrate from Firestore."""
        with self._lock:
            self._config = _default_config_dict()
            self._last_refresh_monotonic = 0.0
            return self.hydrate(db=db)

    def get_config(self, *, max_age_seconds: float = _DEFAULT_REFRESH_SECONDS, db: Any = None) -> Dict[str, Any]:
        return self.refresh_if_stale(max_age_seconds=max_age_seconds, db=db)

    def update_config(
        self,
        updates: Dict[str, Any],
        *,
        updated_by: str,
        expected_updated_at: Optional[str] = None,
        validate_bounds: bool = True,
        db: Any = None,
    ) -> Dict[str, Any]:
        """Validate bounds + concurrency, persist to Firestore FIRST, then update in-memory mirror."""
        normalized = _normalize_incoming(updates)
        with self._lock:
            client = self._get_db(db)
            # Refresh current durable timestamp when concurrency check is active
            if expected_updated_at is not None:
                self.hydrate(db=client)
                current_updated_at = str(self._config.get("updated_at") or "")
                if expected_updated_at != current_updated_at:
                    raise ConfigModifiedError(
                        details={
                            "expected_updated_at": expected_updated_at,
                            "current_updated_at": current_updated_at,
                        }
                    )

            candidate = dict(self._config)
            candidate.update(normalized)

            if validate_bounds:
                field_errors = []
                for key, (lo, hi) in SYSTEM_CONFIG_BOUNDS.items():
                    if key in normalized:
                        val = candidate[key]
                        if not (lo <= val <= hi):
                            field_errors.append(
                                {
                                    "field": key,
                                    "message": f"{key} must be between {lo} and {hi}",
                                    "value": val,
                                    "min": lo,
                                    "max": hi,
                                }
                            )
                if candidate["hermes_free_daily_turns"] > candidate["hermes_premium_daily_turns"]:
                    field_errors.append(
                        {
                            "field": "hermes_free_daily_turns",
                            "message": "hermes_free_daily_turns must be <= hermes_premium_daily_turns",
                            "value": candidate["hermes_free_daily_turns"],
                            "premium_value": candidate["hermes_premium_daily_turns"],
                        }
                    )
                if field_errors:
                    raise ValidationFailed(
                        message=field_errors[0]["message"],
                        details={"errors": field_errors},
                    )

            candidate["updated_at"] = _utc_iso_now()
            candidate["updated_by"] = updated_by or "superadmin"

            canonical_payload = {
                k: v
                for k, v in candidate.items()
                if k not in ("free_daily_chat_cap", "premium_daily_chat_cap", "failures_for_concept_wall")
            }
            legacy_payload = _with_legacy_aliases(canonical_payload)

            # Write primary durable store FIRST; only mutate in-memory mirror on success.
            client.collection(SYSTEM_COLLECTION).document(SYSTEM_CONFIG_DOC).set(canonical_payload)
            try:
                client.collection(LEGACY_CONFIG_COLLECTION).document(LEGACY_CONFIG_DOC).set(
                    {
                        "config": legacy_payload,
                        "updated_at": canonical_payload["updated_at"],
                        "updated_by": canonical_payload["updated_by"],
                    }
                )
            except Exception as exc:
                logger.warning("Legacy system_config/global mirror write failed: %s", exc)

            self._config = canonical_payload
            self._last_refresh_monotonic = time.monotonic()
            return _with_legacy_aliases(self._config)


_AUTHORITY = SystemConfigAuthority()


def hydrate_system_config(db: Any = None) -> Dict[str, Any]:
    return _AUTHORITY.hydrate(db=db)


def reset_system_config_cache(db: Any = None) -> Dict[str, Any]:
    return _AUTHORITY.reset_for_restart_simulation(db=db)


def get_system_config(*, max_age_seconds: float = _DEFAULT_REFRESH_SECONDS, db: Any = None) -> Dict[str, Any]:
    return _AUTHORITY.get_config(max_age_seconds=max_age_seconds, db=db)


def update_system_config(
    updates: Dict[str, Any],
    *,
    updated_by: str = "superadmin",
    expected_updated_at: Optional[str] = None,
    validate_bounds: bool = True,
    db: Any = None,
) -> Dict[str, Any]:
    return _AUTHORITY.update_config(
        updates,
        updated_by=updated_by,
        expected_updated_at=expected_updated_at,
        validate_bounds=validate_bounds,
        db=db,
    )


def get_hermes_daily_caps(max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> Tuple[int, int]:
    """Return `(free_daily_turns, premium_daily_turns)` failing closed to last known good."""
    try:
        cfg = get_system_config(max_age_seconds=max_age_seconds)
        free_cap = max(1, int(cfg["hermes_free_daily_turns"]))
        prem_cap = max(1, int(cfg["hermes_premium_daily_turns"]))
        return free_cap, prem_cap
    except Exception:
        with _AUTHORITY._lock:
            return (
                max(1, int(_AUTHORITY._config["hermes_free_daily_turns"])),
                max(1, int(_AUTHORITY._config["hermes_premium_daily_turns"])),
            )


def get_hermes_cap_for_plan(is_premium: bool, max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> int:
    free_cap, prem_cap = get_hermes_daily_caps(max_age_seconds=max_age_seconds)
    return prem_cap if is_premium else free_cap


def get_rate_limit_per_minute(max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> int:
    """Return current global requests/min limit failing closed to last known good."""
    try:
        cfg = get_system_config(max_age_seconds=max_age_seconds)
        return max(1, int(cfg["rate_limit_per_minute"]))
    except Exception:
        with _AUTHORITY._lock:
            return max(1, int(_AUTHORITY._config["rate_limit_per_minute"]))


def is_maintenance_mode(max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> bool:
    """Return active maintenance_mode flag failing closed to last known good."""
    try:
        cfg = get_system_config(max_age_seconds=max_age_seconds)
        return bool(cfg["maintenance_mode"])
    except Exception:
        with _AUTHORITY._lock:
            return bool(_AUTHORITY._config["maintenance_mode"])


def get_mastery_threshold_pct(max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> float:
    """Return active mastery threshold percentage failing closed to last known good."""
    try:
        cfg = get_system_config(max_age_seconds=max_age_seconds)
        return float(cfg["mastery_threshold_pct"])
    except Exception:
        with _AUTHORITY._lock:
            return float(_AUTHORITY._config["mastery_threshold_pct"])


def get_concept_wall_max_locked(max_age_seconds: float = _DEFAULT_REFRESH_SECONDS) -> int:
    """Return max concurrent locked topics per student failing closed to last known good."""
    try:
        cfg = get_system_config(max_age_seconds=max_age_seconds)
        return max(0, int(cfg["concept_wall_max_locked"]))
    except Exception:
        with _AUTHORITY._lock:
            return max(0, int(_AUTHORITY._config["concept_wall_max_locked"]))


def get_soul_prompt_metadata(*, reveal_full: bool = False) -> Dict[str, Any]:
    """Return SHA-256 metadata for Hermes SOUL_PROMPT; include `text` only when explicitly revealed."""
    import services.hermes_agent_service as hermes_svc

    prompt_text = hermes_svc.SOUL_PROMPT
    hash_sha256 = hashlib.sha256(prompt_text.encode("utf-8")).hexdigest()
    try:
        mtime = os.stat(hermes_svc.__file__).st_mtime
        updated_at = datetime.fromtimestamp(mtime, tz=timezone.utc).isoformat()
    except Exception:
        updated_at = str(_AUTHORITY._config.get("updated_at") or _utc_iso_now())

    meta: Dict[str, Any] = {
        "length_chars": len(prompt_text),
        "hash_sha256": hash_sha256,
        "updated_at": updated_at,
    }
    if reveal_full:
        meta["text"] = prompt_text
    return meta


def get_runtime_enforcement_snapshot(db: Any = None) -> Dict[str, Any]:
    """Read live counters/limits directly from active enforcement objects & usage ledger."""
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    turns_today = 0
    try:
        client = _AUTHORITY._get_db(db)
        for doc in client.collection("hermes_usage").where("date", "==", today).stream():
            raw = (doc.to_dict() or {}).get("chat_turns", 0)
            if hasattr(raw, "value"):
                raw = raw.value
            try:
                turns_today += int(raw or 0)
            except Exception:
                pass
    except Exception as exc:
        logger.warning("Runtime usage sum failed: %s", exc)

    try:
        from middleware.rate_limiter import get_rate_limiter

        rate_limit_live = int(get_rate_limiter()._active_rate_limit_per_minute())
    except Exception:
        rate_limit_live = get_rate_limit_per_minute(max_age_seconds=0.0)

    return {
        "hermes_turns_consumed_today": turns_today,
        "rate_limiter_current_limit": rate_limit_live,
        "maintenance_mode": is_maintenance_mode(max_age_seconds=0.0),
    }

