"""
Subscription Management Service for Mentor AI Platform.

This module handles the complete subscription lifecycle including activation,
status checking, cancellation, and subscription history management.

Features:
- Load and cache subscription plans
- Activate new subscriptions
- Check subscription status
- Cancel subscriptions
- Subscription history management
- Firestore integration
- Comprehensive error handling

Author: Mentor AI Team
Version: 1.0.0

Example Usage:
    >>> from services.subscription_service import SubscriptionService
    >>> 
    >>> # Initialize service
    >>> service = SubscriptionService()
    >>> 
    >>> # Activate subscription
    >>> subscription = service.activate_subscription(
    ...     parent_id="parent_abc123",
    ...     plan_id="premium_monthly",
    ...     payment_id="pay_xyz789",
    ...     order_id="order_xyz789"
    ... )
    >>> 
    >>> # Check status
    >>> status = service.check_subscription_status("parent_abc123")
    >>> print(f"Active: {status.is_active}, Days: {status.days_remaining}")
    >>> 
    >>> # Check if premium
    >>> is_premium = service.is_premium_active("parent_abc123")
"""

import json
import logging
import os
import tempfile
import threading
import uuid
import weakref
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Dict, Any, List, Optional

from google.cloud import firestore

from models.payment_models import (
    SubscriptionPlan,
    SubscriptionDetails,
    SubscriptionStatusResponse,
    SubscriptionStatus,
    Currency
)
from utils.firebase_config import get_firestore_client

# Configure logging
logger = logging.getLogger(__name__)

# Firestore collection
SUBSCRIPTIONS_COLLECTION = "subscriptions"
SUBSCRIPTION_HISTORY_SUBCOLLECTION = "history"
PLAN_OVERRIDES_COLLECTION = "plan_overrides"

# Catalog file & hot-reload synchronization
PLANS_FILE_PATH = Path(__file__).parent.parent / "data" / "subscription_plans.json"
_CATALOG_LOCK = threading.RLock()
_LIVE_INSTANCES: "weakref.WeakSet[SubscriptionService]" = weakref.WeakSet()


class SubscriptionServiceError(Exception):
    """Base exception for subscription service errors."""
    pass


class PlanNotFoundError(SubscriptionServiceError):
    """Exception raised when subscription plan is not found."""
    pass


class SubscriptionNotFoundError(SubscriptionServiceError):
    """Exception raised when subscription is not found."""
    pass


class SubscriptionService:
    """
    Subscription management service for handling subscription lifecycle.
    
    This service manages all subscription operations including plan loading,
    subscription activation, status checking, and cancellation.
    
    Attributes:
        plans: Dictionary of cached subscription plans (plan_id -> SubscriptionPlan)
    
    Example:
        >>> service = SubscriptionService()
        >>> plans = service.get_all_plans()
        >>> print(f"Available plans: {len(plans)}")
    """
    
    def __init__(self):
        """
        Initialize subscription service and load plans from JSON.
        
        This constructor loads subscription plans from the configuration file
        and caches them in memory for fast access.
        
        Raises:
            FileNotFoundError: If subscription plans file is not found
            ValueError: If plans file is invalid
        """
        logger.info("Initializing SubscriptionService")
        
        # Load subscription plans
        self.plans: Dict[str, SubscriptionPlan] = {}
        self._load_plans()
        _LIVE_INSTANCES.add(self)
        
        logger.info(f"SubscriptionService initialized with {len(self.plans)} plans")
    
    def _load_plans(self) -> None:
        """
        Load subscription plans from JSON file.
        
        This method reads the subscription_plans.json file and caches the plans
        in memory as SubscriptionPlan objects.
        
        Raises:
            FileNotFoundError: If plans file is not found
            ValueError: If JSON is invalid
        """
        try:
            with _CATALOG_LOCK:
                plans_file = PLANS_FILE_PATH

                if not plans_file.exists():
                    error_msg = f"Subscription plans file not found: {plans_file}"
                    logger.error(error_msg)
                    raise FileNotFoundError(error_msg)

                logger.info(f"Loading subscription plans from: {plans_file}")

                with open(plans_file, 'r', encoding='utf-8') as f:
                    plans_data = json.load(f)

                fresh_plans: Dict[str, SubscriptionPlan] = {}
                for plan_data in plans_data:
                    plan = SubscriptionPlan(**plan_data)
                    fresh_plans[plan.plan_id] = plan
                    logger.debug(f"Loaded plan: {plan.plan_id} - {plan.name}")

                self.plans = fresh_plans

                logger.info(f"Successfully loaded {len(self.plans)} subscription plans")
            
        except FileNotFoundError:
            raise
        except json.JSONDecodeError as e:
            error_msg = f"Invalid JSON in subscription plans file: {e}"
            logger.error(error_msg)
            raise ValueError(error_msg)
        except Exception as e:
            error_msg = f"Error loading subscription plans: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)

    def reload_plans(self) -> Dict[str, SubscriptionPlan]:
        """Hot-reload this instance's in-memory plan catalog from disk."""
        self._load_plans()
        return self.plans

    @classmethod
    def reload_catalog(cls) -> Dict[str, SubscriptionPlan]:
        """Hot-reload all live SubscriptionService instances from subscription_plans.json."""
        with _CATALOG_LOCK:
            latest: Dict[str, SubscriptionPlan] = {}
            instances = list(_LIVE_INSTANCES)
            for inst in instances:
                inst._load_plans()
                latest = inst.plans
            if not instances:
                temp = cls()
                latest = temp.plans
            return latest

    @classmethod
    def update_plan_catalog(
        cls,
        plan_id: str,
        *,
        price: Optional[int] = None,
        discount_percentage: Optional[int] = None,
        is_active: Optional[bool] = None,
        badge: Optional[str] = None,
        update_badge: bool = False,
    ) -> SubscriptionPlan:
        """Atomically update a plan in subscription_plans.json and hot-reload all caches."""
        with _CATALOG_LOCK:
            plans_file = PLANS_FILE_PATH
            with open(plans_file, "r", encoding="utf-8") as f:
                plans_data: List[Dict[str, Any]] = json.load(f)

            target_idx: Optional[int] = None
            for idx, entry in enumerate(plans_data):
                if entry.get("plan_id") == plan_id:
                    target_idx = idx
                    break
            if target_idx is None:
                raise PlanNotFoundError(f"Plan not found: {plan_id}")

            updated_entry = dict(plans_data[target_idx])
            if price is not None:
                updated_entry["price"] = int(price)
            if discount_percentage is not None:
                updated_entry["discount_percentage"] = int(discount_percentage)
            if is_active is not None:
                updated_entry["is_active"] = bool(is_active)
            if update_badge:
                cleaned_badge = badge.strip() if isinstance(badge, str) else None
                if cleaned_badge:
                    updated_entry["badge"] = cleaned_badge
                else:
                    updated_entry.pop("badge", None)

            # Validate against SubscriptionPlan schema before persisting
            validated_plan = SubscriptionPlan(**updated_entry)
            plans_data[target_idx] = updated_entry

            tmp_fd, tmp_name = tempfile.mkstemp(
                dir=str(plans_file.parent),
                prefix=".subscription_plans_",
                suffix=".tmp",
            )
            try:
                with os.fdopen(tmp_fd, "w", encoding="utf-8") as tmp_fp:
                    json.dump(plans_data, tmp_fp, indent=2, ensure_ascii=True)
                    tmp_fp.write("\n")
                    tmp_fp.flush()
                    os.fsync(tmp_fp.fileno())
                os.replace(tmp_name, plans_file)
            except Exception:
                if os.path.exists(tmp_name):
                    try:
                        os.unlink(tmp_name)
                    except OSError:
                        pass
                raise

            cls.reload_catalog()
            return validated_plan
    
    def _load_plan_overrides(self) -> Dict[str, Dict[str, Any]]:
        """Read SuperAdmin plan overrides from Firestore (fail-open to base catalog)."""
        try:
            db = get_firestore_client()
            return {
                doc.id: (doc.to_dict() or {})
                for doc in db.collection(PLAN_OVERRIDES_COLLECTION).stream()
            }
        except Exception as e:
            logger.warning(f"Plan overrides unavailable; using base catalog: {e}")
            return {}

    def _with_override(self, plan: SubscriptionPlan, overrides: Dict[str, Dict[str, Any]]) -> SubscriptionPlan:
        ov = overrides.get(plan.plan_id)
        if not ov:
            return plan
        update: Dict[str, Any] = {}
        if isinstance(ov.get("price"), int) and ov["price"] >= 0:
            update["price"] = ov["price"]
        if ov.get("discount_percentage") is not None:
            update["discount_percentage"] = int(ov["discount_percentage"])
        if isinstance(ov.get("is_active"), bool):
            update["is_active"] = ov["is_active"]
        if "badge" in ov:
            update["badge"] = ov.get("badge")
        return plan.model_copy(update=update) if update else plan

    def get_all_plans(self, include_inactive: bool = False) -> List[SubscriptionPlan]:
        """Return catalog plans with SuperAdmin overrides applied."""
        overrides = self._load_plan_overrides()
        plans = [self._with_override(p, overrides) for p in self.plans.values()]
        if not include_inactive:
            plans = [p for p in plans if p.is_active]
        return plans

    def get_plan_by_id(self, plan_id: str) -> SubscriptionPlan:
        """Return a single plan with SuperAdmin overrides applied."""
        if plan_id not in self.plans:
            raise PlanNotFoundError(f"Plan not found: {plan_id}")
        overrides = self._load_plan_overrides()
        return self._with_override(self.plans[plan_id], overrides)
    
    def activate_subscription(
        self,
        parent_id: str,
        plan_id: str,
        payment_id: str,
        order_id: str,
        amount_paid: Optional[int] = None,
        payer_role: Optional[str] = None,
    ) -> SubscriptionDetails:
        """
        Activate a new subscription for a parent.
        
        This method creates a new active subscription with the specified plan,
        calculates start and end dates, and saves it to Firestore.
        
        Args:
            parent_id: Firebase user ID of the parent
            plan_id: Subscription plan identifier
            payment_id: Razorpay payment ID
            order_id: Razorpay order ID
        
        Returns:
            SubscriptionDetails object for the activated subscription
        
        Raises:
            PlanNotFoundError: If plan is not found
            SubscriptionServiceError: If activation fails
        
        Example:
            >>> subscription = service.activate_subscription(
            ...     parent_id="parent_abc123",
            ...     plan_id="premium_monthly",
            ...     payment_id="pay_xyz789",
            ...     order_id="order_xyz789"
            ... )
            >>> print(f"Activated: {subscription.plan_name}")
        """
        logger.info(
            f"Activating subscription: parent_id={parent_id}, plan_id={plan_id}"
        )
        
        try:
            # Get plan details
            plan = self.get_plan_by_id(plan_id)

            # Idempotent activation — check BOTH the current subscription and
            # its full history so an older replayed payment can never
            # overwrite a newer plan.
            db = get_firestore_client()
            doc_ref = db.collection(SUBSCRIPTIONS_COLLECTION).document(parent_id)
            history_ref = doc_ref.collection(SUBSCRIPTION_HISTORY_SUBCOLLECTION)
            existing_doc = doc_ref.get()
            if existing_doc.exists:
                existing_data = existing_doc.to_dict() or {}
                if existing_data.get("payment_id") == payment_id:
                    logger.info(f"Subscription already active for payment {payment_id} — idempotent return")
                    return SubscriptionDetails(**existing_data)
                if (
                    existing_data.get("order_id") == order_id
                    and existing_data.get("status") == SubscriptionStatus.ACTIVE.value
                ):
                    if str(existing_data.get("payment_id") or "").startswith("order_") and payment_id.startswith("pay_"):
                        doc_ref.update({"payment_id": payment_id, "updated_at": datetime.now(timezone.utc)})
                        history_ref.document(existing_data["subscription_id"]).update({"payment_id": payment_id})
                        existing_data["payment_id"] = payment_id
                    return SubscriptionDetails(**existing_data)
                prior = list(history_ref.where("payment_id", "==", payment_id).limit(1).stream())
                if prior:
                    logger.info(f"Historical payment {payment_id} replayed — returning stored record without mutating current plan")
                    return SubscriptionDetails(**(prior[0].to_dict() or {}))

            start_date = datetime.now(timezone.utc)
            end_date = start_date + timedelta(days=plan.duration_days)
            subscription_id = f"sub_{parent_id}_{uuid.uuid4().hex[:12]}"

            subscription = SubscriptionDetails(
                subscription_id=subscription_id,
                parent_id=parent_id,
                plan_id=plan.plan_id,
                plan_name=plan.name,
                status=SubscriptionStatus.ACTIVE,
                start_date=start_date,
                end_date=end_date,
                auto_renew=False,
                cancel_at_period_end=False,
                payer_role=payer_role,
                amount_paid=amount_paid if amount_paid and amount_paid > 0 else plan.get_discounted_price(),
                currency=plan.currency,
                payment_id=payment_id,
                created_at=start_date,
                updated_at=start_date
            )
            subscription_dict = subscription.model_dump(mode='json')
            subscription_dict["order_id"] = order_id
            
            doc_ref.set(subscription_dict)
            history_ref.document(subscription_id).set(subscription_dict)
            
            logger.info(
                f"Subscription activated successfully: {subscription_id}, "
                f"expires: {end_date.isoformat()}"
            )
            
            return subscription
            
        except PlanNotFoundError:
            raise
        except Exception as e:
            error_msg = f"Failed to activate subscription: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)
    
    def get_subscription(self, parent_id: str) -> Optional[SubscriptionDetails]:
        """
        Get current subscription for a parent.
        
        Args:
            parent_id: Firebase user ID of the parent
        
        Returns:
            SubscriptionDetails object or None if not found
        
        Example:
            >>> subscription = service.get_subscription("parent_abc123")
            >>> if subscription:
            ...     print(f"Plan: {subscription.plan_name}")
        """
        logger.debug(f"Getting subscription for parent: {parent_id}")
        
        try:
            db = get_firestore_client()
            doc_ref = db.collection(SUBSCRIPTIONS_COLLECTION).document(parent_id)
            doc = doc_ref.get()
            
            if not doc.exists:
                logger.debug(f"No subscription found for parent: {parent_id}")
                return None
            
            subscription_data = doc.to_dict()
            try:
                subscription = SubscriptionDetails(**subscription_data)
            except Exception as validation_err:
                # A malformed/partial stored doc (e.g. written by an older
                # admin action) must not 500 every subscription read — treat
                # it as "no subscription" so the account falls back to the
                # free plan and can be re-subscribed.
                logger.warning(
                    f"Ignoring malformed subscription doc for {parent_id}: {validation_err}"
                )
                return None
            
            logger.debug(
                f"Subscription found: {subscription.plan_id}, "
                f"status: {subscription.status.value}"
            )
            
            return subscription
            
        except Exception as e:
            error_msg = f"Error fetching subscription: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)
    
    def check_subscription_status(
        self,
        parent_id: str
    ) -> SubscriptionStatusResponse:
        """
        Check subscription status for a parent.
        
        This method retrieves the subscription and returns a user-friendly
        status response. If no subscription exists, returns free plan status.
        
        Args:
            parent_id: Firebase user ID of the parent
        
        Returns:
            SubscriptionStatusResponse with current status
        
        Example:
            >>> status = service.check_subscription_status("parent_abc123")
            >>> print(f"Active: {status.is_active}")
            >>> print(f"Days remaining: {status.days_remaining}")
        """
        logger.info(f"Checking subscription status for: {parent_id}")
        
        try:
            subscription = self.get_subscription(parent_id)
            
            # If no subscription, return free plan status
            if not subscription:
                logger.debug("No subscription found, returning free plan status")
                free_plan = self.get_plan_by_id("free")
                
                return SubscriptionStatusResponse(
                    is_active=True,  # Free plan is always active
                    plan_name=free_plan.name,
                    plan_id=free_plan.plan_id,
                    days_remaining=365,  # Free plan duration
                    expires_at=datetime.now(timezone.utc) + timedelta(days=365),
                    features=free_plan.features,
                    auto_renew=False,
                    status="free",
                    cancel_at_period_end=False,
                    amount_paid=None
                )
            
            # Check if subscription is expired
            is_expired = self._is_subscription_expired(subscription)
            
            # If expired, update status in Firestore
            if is_expired and subscription.status == SubscriptionStatus.ACTIVE:
                logger.info(f"Subscription expired, updating status: {subscription.subscription_id}")
                subscription.status = SubscriptionStatus.EXPIRED
                self._update_subscription_status(parent_id, SubscriptionStatus.EXPIRED)
            
            # Calculate if currently active
            is_active = (
                subscription.status == SubscriptionStatus.ACTIVE and
                not is_expired
            )
            
            # Calculate days remaining
            days_remaining = subscription.days_remaining() if is_active else 0
            
            # Get plan features
            try:
                plan = self.get_plan_by_id(subscription.plan_id)
                features = plan.features
            except PlanNotFoundError:
                logger.warning(f"Plan not found: {subscription.plan_id}, using empty features")
                features = []
            
            status_response = SubscriptionStatusResponse(
                is_active=is_active,
                plan_name=subscription.plan_name,
                plan_id=subscription.plan_id,
                days_remaining=days_remaining,
                expires_at=subscription.end_date,
                features=features,
                auto_renew=subscription.auto_renew,
                status=subscription.status.value,
                cancel_at_period_end=bool(subscription.cancel_at_period_end),
                amount_paid=subscription.amount_paid
            )
            
            logger.info(
                f"Subscription status: is_active={is_active}, "
                f"days_remaining={days_remaining}"
            )
            
            return status_response
            
        except Exception as e:
            error_msg = f"Error checking subscription status: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)
    
    def is_premium_active(self, parent_id: str) -> bool:
        """
        Quick check if parent has active premium subscription.
        
        This is a lightweight method used by middleware for access control.
        
        Args:
            parent_id: Firebase user ID of the parent
        
        Returns:
            True if premium subscription is active, False otherwise
        
        Example:
            >>> if service.is_premium_active("parent_abc123"):
            ...     print("Access granted to premium features")
        """
        logger.debug(f"Checking premium status for: {parent_id}")
        
        try:
            subscription = self.get_subscription(parent_id)
            
            if not subscription:
                logger.debug("No subscription found, premium not active")
                return False
            
            # Check if subscription is active and not expired
            is_active = subscription.is_active()
            
            # Check if it's a premium plan (not free)
            is_premium = subscription.plan_id != "free"
            
            result = is_active and is_premium
            
            logger.debug(
                f"Premium status: {result} (plan: {subscription.plan_id}, "
                f"status: {subscription.status.value})"
            )
            
            return result
            
        except Exception as e:
            logger.error(f"Error checking premium status: {e}")
            # Return False on error (safer to deny access)
            return False
    
    def cancel_subscription(self, parent_id: str) -> SubscriptionDetails:
        """
        Cancel a subscription.
        
        This method marks the subscription as cancelled but keeps the end_date
        unchanged, allowing access until the current period expires.
        
        Args:
            parent_id: Firebase user ID of the parent
        
        Returns:
            Updated SubscriptionDetails
        
        Raises:
            SubscriptionNotFoundError: If subscription not found
        
        Example:
            >>> subscription = service.cancel_subscription("parent_abc123")
            >>> print(f"Cancelled, access until: {subscription.end_date}")
        """
        logger.info(f"Cancelling subscription for: {parent_id}")
        
        try:
            subscription = self.get_subscription(parent_id)
            
            if not subscription:
                error_msg = f"No subscription found for parent: {parent_id}"
                logger.error(error_msg)
                raise SubscriptionNotFoundError(error_msg)
            
            # User cancellation stops renewal but preserves access until
            # end_date (admin revocation is separate and immediate).
            if subscription.status != SubscriptionStatus.ACTIVE or not subscription.is_active():
                raise SubscriptionServiceError("No active subscription to cancel")
            subscription.auto_renew = False
            subscription.cancel_at_period_end = True
            subscription.updated_at = datetime.now(timezone.utc)

            db = get_firestore_client()
            doc_ref = db.collection(SUBSCRIPTIONS_COLLECTION).document(parent_id)
            doc_ref.update({
                'auto_renew': False,
                'cancel_at_period_end': True,
                'updated_at': subscription.updated_at
            })
            
            logger.info(
                f"Subscription cancelled: {subscription.subscription_id}, "
                f"access until: {subscription.end_date.isoformat()}"
            )
            
            return subscription
            
        except SubscriptionNotFoundError:
            raise
        except Exception as e:
            error_msg = f"Failed to cancel subscription: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)
    
    def get_subscription_history(
        self,
        parent_id: str,
        limit: Optional[int] = None
    ) -> List[SubscriptionDetails]:
        """
        Get subscription history for a parent.
        
        Args:
            parent_id: Firebase user ID of the parent
            limit: Maximum number of records to return (None for all)
        
        Returns:
            List of SubscriptionDetails ordered by created_at descending
        
        Example:
            >>> history = service.get_subscription_history("parent_abc123", limit=5)
            >>> for sub in history:
            ...     print(f"{sub.plan_name}: {sub.status.value}")
        """
        logger.info(f"Getting subscription history for: {parent_id}, limit: {limit}")
        
        try:
            db = get_firestore_client()
            
            # Query history subcollection
            history_ref = (
                db.collection(SUBSCRIPTIONS_COLLECTION)
                .document(parent_id)
                .collection(SUBSCRIPTION_HISTORY_SUBCOLLECTION)
                .order_by('created_at', direction=firestore.Query.DESCENDING)
            )
            
            if limit:
                history_ref = history_ref.limit(limit)
            
            docs = history_ref.stream()
            
            # Convert to SubscriptionDetails objects
            subscriptions = []
            for doc in docs:
                try:
                    sub_data = doc.to_dict()
                    subscription = SubscriptionDetails(**sub_data)
                    subscriptions.append(subscription)
                except Exception as e:
                    logger.warning(
                        f"Skipping invalid subscription record: {doc.id}, error: {e}"
                    )
            
            logger.info(f"Found {len(subscriptions)} subscription records")
            
            return subscriptions
            
        except Exception as e:
            error_msg = f"Error fetching subscription history: {e}"
            logger.error(error_msg)
            logger.exception("Full traceback:")
            raise SubscriptionServiceError(error_msg)
    
    def _is_subscription_expired(self, subscription: SubscriptionDetails) -> bool:
        """
        Check if a subscription is expired.
        
        Args:
            subscription: SubscriptionDetails object
        
        Returns:
            True if expired, False otherwise
        """
        # Stored end_date may be timezone-aware (Firestore timestamps) or
        # naive (local writes) — normalize both sides to aware UTC before
        # comparing, matching SubscriptionDetails.is_active().
        end = subscription.end_date
        if end.tzinfo is None:
            end = end.replace(tzinfo=timezone.utc)
        now = datetime.now(timezone.utc)
        is_expired = end <= now
        
        logger.debug(
            f"Checking expiration: end_date={subscription.end_date.isoformat()}, "
            f"now={now.isoformat()}, expired={is_expired}"
        )
        
        return is_expired
    
    def _update_subscription_status(
        self,
        parent_id: str,
        status: SubscriptionStatus
    ) -> None:
        """
        Update subscription status in Firestore.
        
        Args:
            parent_id: Firebase user ID of the parent
            status: New subscription status
        """
        try:
            db = get_firestore_client()
            doc_ref = db.collection(SUBSCRIPTIONS_COLLECTION).document(parent_id)
            doc_ref.update({
                'status': status.value,
                'updated_at': datetime.utcnow()
            })
            
            logger.debug(f"Updated subscription status to: {status.value}")
            
        except Exception as e:
            logger.error(f"Failed to update subscription status: {e}")
            # Don't raise - this is a background update
