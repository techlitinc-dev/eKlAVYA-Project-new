"""
Feature Gating Service

Plan-aware feature access for the Hermes feature family, layered on top
of the existing SubscriptionService (payment_router / Razorpay flows
unchanged — this only reads entitlement state).

Rules:
- Entitlements live in data/subscription_plans.json under each plan's
  "entitlements" block; unknown/expired subscriptions fall back to "free".
- require() raises 403 with an upgrade message (matches the existing
  subscription_middleware convention).
- Chat is free for everyone but capped per plan (5 free / 50 premium).

Author: Mentor AI Team
Version: 1.0.0
"""

import json
import logging
import os
from datetime import datetime, timezone
from typing import Dict, Optional

from fastapi import HTTPException, status

from services.subscription_service import SubscriptionService
from utils.firebase_config import get_firestore_client

logger = logging.getLogger(__name__)

PLANS_PATH = os.getenv(
    "SUBSCRIPTION_PLANS_PATH",
    os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "subscription_plans.json"),
)

# Central feature-to-plan matrix (GAP-040). Free accounts keep core learning
# and PYQ access; premium AI generation/prediction features require an active
# paid plan (including admin-granted premium; expired/revoked -> free).
DEFAULT_FREE_ENTITLEMENTS = {
    "hermes_chat_daily_cap": 5,
    "hermes_daily_summary": False,
    "hermes_score_prediction": False,
    "hermes_weekly_report": False,
    "hermes_monthly_report": False,
    "ai_similar_questions": False,
    "ai_rank_prediction": False,
}

# Human-readable upgrade hints per feature (surfaced to students/parents)
FEATURE_LABELS = {
    "hermes_daily_summary": "Daily parent summaries in your language",
    "hermes_score_prediction": "JEE score prediction",
    "hermes_weekly_report": "Weekly parent reports",
    "hermes_monthly_report": "Monthly progress reports",
    "ai_similar_questions": "AI similar-question generation",
    "ai_rank_prediction": "AI rank prediction",
}

FREE_PLAN_ID = "free"


def load_entitlements(plans_path: str = PLANS_PATH) -> Dict[str, dict]:
    """plan_id -> entitlements dict, honoring SuperAdmin plan availability."""
    try:
        with open(plans_path, "r", encoding="utf-8") as f:
            plans = json.load(f)
    except (OSError, json.JSONDecodeError) as e:
        logger.warning(f"Could not load plans from {plans_path}: {e}")
        return {FREE_PLAN_ID: dict(DEFAULT_FREE_ENTITLEMENTS)}
    overrides: Dict[str, dict] = {}
    try:
        db = get_firestore_client()
        overrides = {d.id: (d.to_dict() or {}) for d in db.collection("plan_overrides").stream()}
    except Exception as e:
        logger.warning(f"Plan overrides unavailable for entitlements: {e}")
    result: Dict[str, dict] = {}
    for p in plans:
        pid = p["plan_id"]
        active = p.get("is_active", True)
        ov = overrides.get(pid)
        if ov and isinstance(ov.get("is_active"), bool):
            active = ov["is_active"]
        if active:
            result[pid] = dict(p.get("entitlements", {}))
    if FREE_PLAN_ID not in result:
        result[FREE_PLAN_ID] = dict(DEFAULT_FREE_ENTITLEMENTS)
    return result


def resolve_entitlements(
    is_premium: bool,
    entitlements_map: Dict[str, dict],
    plan_id: Optional[str] = None,
) -> dict:
    """Pick the entitlement set matching the account's actual active plan."""
    if is_premium:
        if plan_id and plan_id in entitlements_map and plan_id != FREE_PLAN_ID:
            return dict(entitlements_map[plan_id])
        for fallback in ("premium_yearly", "premium_monthly"):
            if fallback in entitlements_map:
                return dict(entitlements_map[fallback])
    return dict(entitlements_map.get(FREE_PLAN_ID, DEFAULT_FREE_ENTITLEMENTS))


class FeatureGatingService:
    def __init__(self):
        self.db = get_firestore_client()
        self.subscriptions = SubscriptionService()
        self._entitlements_map = load_entitlements()

    def _parent_doc_has_active_premium(self, parent_id: str) -> bool:
        """Check `parents.subscription_status` + `premium_until` for admin grants."""
        if not parent_id:
            return False
        snap = self.db.collection("parents").document(parent_id).get()
        if not snap.exists:
            return False
        pdata = snap.to_dict() or {}
        sub_status = str(pdata.get("subscription_status") or "").strip().lower()
        if sub_status not in ("active", "premium"):
            return False
        premium_until = pdata.get("premium_until")
        if premium_until:
            try:
                end_dt = datetime.fromisoformat(str(premium_until).replace("Z", "+00:00"))
                if end_dt.tzinfo is None:
                    end_dt = end_dt.replace(tzinfo=timezone.utc)
                if end_dt < datetime.now(timezone.utc):
                    return False
            except ValueError:
                pass
        return True

    def get_parent_id(self, child_id: str) -> str:
        child = self.db.collection("children").document(child_id).get()
        if not child.exists:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Child not found")
        return (child.to_dict() or {}).get("parent_id", "")

    def get_entitlements(self, child_id: str) -> dict:
        """Resolve effective entitlements from a student's own plan or their parent's plan.

        Also supports checking a `parent_id` directly so parent-scoped entitlement
        probes (`check_feature_access(parent_id)`) reflect admin grants/revocations.
        """
        active_plan_id: Optional[str] = None
        source = "free"
        try:
            own_sub = self.subscriptions.get_subscription(child_id)
            if own_sub and own_sub.is_active() and own_sub.plan_id != FREE_PLAN_ID:
                active_plan_id = own_sub.plan_id
                source = "student"
            else:
                parent_snap = self.db.collection("parents").document(child_id).get()
                if parent_snap.exists:
                    if self._parent_doc_has_active_premium(child_id):
                        active_plan_id = (
                            (parent_snap.to_dict() or {}).get("plan_id")
                            or "premium_monthly"
                        )
                        if active_plan_id == FREE_PLAN_ID:
                            active_plan_id = "premium_monthly"
                        source = "parent"
                else:
                    parent_id = self.get_parent_id(child_id)
                    if parent_id:
                        parent_sub = self.subscriptions.get_subscription(parent_id)
                        if (
                            parent_sub
                            and parent_sub.is_active()
                            and parent_sub.plan_id != FREE_PLAN_ID
                        ):
                            active_plan_id = parent_sub.plan_id
                            source = "parent"
                        elif self._parent_doc_has_active_premium(parent_id):
                            active_plan_id = "premium_monthly"
                            source = "parent"
        except HTTPException:
            if active_plan_id is None:
                raise
        except Exception as e:
            logger.warning(f"Subscription lookup failed for {child_id}: {e} — treating as free")
            active_plan_id = None
            source = "free"

        premium = active_plan_id is not None
        self._entitlements_map = load_entitlements()
        entitlements = resolve_entitlements(premium, self._entitlements_map, plan_id=active_plan_id)
        try:
            from services.system_config_service import get_hermes_cap_for_plan

            entitlements["hermes_chat_daily_cap"] = get_hermes_cap_for_plan(premium)
        except Exception:
            pass
        entitlements["plan"] = "premium" if premium else FREE_PLAN_ID
        entitlements["plan_id"] = active_plan_id or FREE_PLAN_ID
        entitlements["source"] = source
        return entitlements

    def check_feature_access(self, account_id: str, feature: Optional[str] = None) -> dict:
        """Return effective entitlement map and boolean `allowed` / `is_premium` status."""
        entitlements = self.get_entitlements(account_id)
        is_premium = entitlements.get("plan") == "premium"
        allowed = bool(entitlements.get(feature, False)) if feature else is_premium
        return {
            **entitlements,
            "is_premium": is_premium,
            "allowed": allowed,
        }

    def require(self, child_id: str, feature: str) -> dict:
        """Raise 403 unless the child's plan entitles the feature."""
        entitlements = self.get_entitlements(child_id)
        if not entitlements.get(feature, False):
            label = FEATURE_LABELS.get(feature, feature)
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=(
                    f"'{label}' is a Premium feature. "
                    "Upgrade via /api/payment/plans to unlock it."
                ),
            )
        return entitlements

    def chat_cap(self, child_id: str) -> int:
        ent = self.get_entitlements(child_id)
        is_premium = ent.get("plan") == "premium"
        from services.system_config_service import get_hermes_cap_for_plan

        return get_hermes_cap_for_plan(is_premium)


def check_feature_access(account_id: str, feature: Optional[str] = None) -> dict:
    """Convenience helper checking effective entitlements for a parent or child ID."""
    return FeatureGatingService().check_feature_access(account_id, feature=feature)
