"""SuperAdmin billing, subscription directory & payments report service (Phase 04 Task 4.3)."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from fastapi import HTTPException, status

from services.payment_service import (
    TRANSACTIONS_COLLECTION,
    PaymentService,
    RazorpayConfigurationError,
)
from services.subscription_service import PLAN_OVERRIDES_COLLECTION, SubscriptionService
from services.superadmin_user_service import _canonical_hash

ALLOWED_SUBSCRIPTION_FILTERS = frozenset(
    {"all", "active", "expired", "pending", "cancelled", "canceled", "free"}
)
_CANCELLED_STATES = frozenset({"canceled", "cancelled"})
_STATUS_SORT_RANK = {
    "active": 0,
    "pending": 1,
    "cancelled": 2,
    "canceled": 2,
    "expired": 3,
    "free": 4,
}


def _parse_iso_dt(raw: Any) -> Optional[datetime]:
    """Parse an ISO timestamp string or datetime into UTC-aware datetime."""
    if raw is None:
        return None
    if isinstance(raw, datetime):
        return raw if raw.tzinfo is not None else raw.replace(tzinfo=timezone.utc)
    text = str(raw).strip()
    if not text:
        return None
    try:
        parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    except ValueError:
        return None
    return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=timezone.utc)


def _infer_subscription_source(sub: Dict[str, Any]) -> Optional[str]:
    """Infer whether a subscription came from Razorpay checkout or manual admin grant."""
    if not sub:
        return None
    explicit = str(sub.get("source") or "").strip().lower()
    if explicit in ("razorpay", "manual_grant"):
        return explicit
    if (
        sub.get("granted_by")
        or sub.get("revoked_by")
        or str(sub.get("subscription_id") or "").endswith(("_admin", "_revoked"))
    ):
        return "manual_grant"
    plan_id = sub.get("plan_id") or sub.get("plan")
    if sub.get("payment_id") or sub.get("order_id") or plan_id not in (None, "", "free"):
        return "razorpay"
    return None


def effective_subscription_status(sub: Dict[str, Any]) -> str:
    """Compute effective subscription status accounting for cancellation and expiry."""
    if not sub:
        return "free"
    raw_status = str(sub.get("status") or "").strip().lower()
    if raw_status in _CANCELLED_STATES:
        return raw_status
    plan_id = sub.get("plan_id") or sub.get("plan")
    if plan_id in (None, "", "free") and raw_status in ("", "free"):
        return "free"
    status_val = raw_status or "active"
    end_dt = _parse_iso_dt(
        sub.get("end_date") or sub.get("renews_at") or sub.get("expires_at")
    )
    if status_val == "active" and end_dt is not None and end_dt < datetime.now(timezone.utc):
        return "expired"
    return status_val


def _fallback_sub_from_parent(parent_id: str, pdata: Dict[str, Any]) -> Dict[str, Any]:
    """Build a synthetic read-only view only when a parent has active status without a subscription doc."""
    parent_status = str(pdata.get("subscription_status") or "").strip().lower()
    if parent_status not in ("active", "premium", "expired", "canceled", "cancelled"):
        return {}
    plan_id = pdata.get("plan_id") or (
        "premium_monthly" if parent_status in ("active", "premium") else "free"
    )
    return {
        "parent_id": parent_id,
        "plan_id": plan_id,
        "plan_name": "Premium Monthly" if plan_id != "free" else "Free Plan",
        "status": "active" if parent_status == "premium" else parent_status,
        "start_date": pdata.get("updated_at") or pdata.get("created_at"),
        "end_date": pdata.get("premium_until"),
        "source": "manual_grant" if pdata.get("premium_until") else "razorpay",
    }


def _build_subscription_row(
    account_id: str,
    account_role: str,
    *,
    name: str,
    email: str,
    parent_id: str,
    parent_name: str,
    sub: Dict[str, Any],
) -> Dict[str, Any]:
    """Format one account/subscription row satisfying both C-08 and Task 4.3 schemas."""
    eff_status = effective_subscription_status(sub)
    plan_id = str(sub.get("plan_id") or sub.get("plan") or "free")
    started_at = sub.get("start_date") or sub.get("started_at")
    end_date = sub.get("end_date") or sub.get("renews_at")
    renews_at = end_date if eff_status in ("active", "pending") else None
    canceled_at = sub.get("canceled_at") or sub.get("cancelled_at")
    if canceled_at is None and eff_status in _CANCELLED_STATES:
        canceled_at = sub.get("updated_at") or end_date

    row: Dict[str, Any] = {
        "account_id": account_id,
        "account_role": account_role,
        "parent_id": parent_id,
        "name": name,
        "parent_name": parent_name,
        "email": email,
        "plan_id": plan_id,
        "plan": plan_id,
        "plan_name": sub.get("plan_name", "Free Plan"),
        "status": eff_status,
        "stored_status": sub.get("status", "free"),
        "start_date": started_at,
        "started_at": started_at,
        "end_date": end_date,
        "renews_at": renews_at,
        "canceled_at": canceled_at,
        "auto_renew": bool(sub.get("auto_renew", False)),
        "cancel_at_period_end": bool(sub.get("cancel_at_period_end", False)),
        "amount_paid": sub.get("amount_paid"),
        "payment_id": sub.get("payment_id"),
        "source": _infer_subscription_source(sub),
    }
    if account_role == "student":
        row["parent_id"] = parent_id
    return row


def list_subscriptions(
    db: Any,
    *,
    status_filter: Optional[str] = None,
    limit: int = 50,
    offset: int = 0,
) -> Dict[str, Any]:
    """List parent, student, and standalone subscriptions with status filtering and pagination."""
    norm_filter: Optional[str] = None
    if status_filter is not None and status_filter.strip():
        norm_filter = status_filter.strip().lower()
        if norm_filter not in ALLOWED_SUBSCRIPTION_FILTERS:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail=(
                    f"Unsupported status filter '{status_filter}'. "
                    f"Allowed: {sorted(ALLOWED_SUBSCRIPTION_FILTERS)}"
                ),
            )

    parents = {d.id: (d.to_dict() or {}) for d in db.collection("parents").stream()}
    children = {d.id: (d.to_dict() or {}) for d in db.collection("children").stream()}
    subs = {d.id: (d.to_dict() or {}) for d in db.collection("subscriptions").stream()}

    rows: List[Dict[str, Any]] = []
    seen_ids = set()

    for aid, pdata in parents.items():
        seen_ids.add(aid)
        sub = subs.get(aid) or _fallback_sub_from_parent(aid, pdata)
        display_name = str(pdata.get("name") or pdata.get("email") or aid)
        rows.append(
            _build_subscription_row(
                aid,
                "parent",
                name=display_name,
                email=str(pdata.get("email") or ""),
                parent_id=aid,
                parent_name=display_name,
                sub=sub,
            )
        )

    for aid, cdata in children.items():
        seen_ids.add(aid)
        sub = subs.get(aid, {})
        pid = str(cdata.get("parent_id") or "")
        parent_doc = parents.get(pid, {})
        child_name = str(cdata.get("name") or cdata.get("username") or aid)
        parent_name = str(
            parent_doc.get("name") or parent_doc.get("email") or child_name
        )
        rows.append(
            _build_subscription_row(
                aid,
                "student",
                name=child_name,
                email=str(cdata.get("email") or ""),
                parent_id=pid,
                parent_name=parent_name,
                sub=sub,
            )
        )

    for sid, sub in subs.items():
        if sid in seen_ids:
            continue
        pid = str(sub.get("parent_id") or sid)
        parent_doc = parents.get(pid, {})
        parent_name = str(
            parent_doc.get("name") or sub.get("parent_name") or parent_doc.get("email") or pid
        )
        rows.append(
            _build_subscription_row(
                sid,
                str(sub.get("account_role") or "parent"),
                name=parent_name,
                email=str(parent_doc.get("email") or ""),
                parent_id=pid,
                parent_name=parent_name,
                sub=sub,
            )
        )

    counts: Dict[str, int] = {
        "active": 0,
        "expired": 0,
        "pending": 0,
        "cancelled": 0,
        "free": 0,
    }
    for row in rows:
        bucket = "cancelled" if row["status"] in _CANCELLED_STATES else row["status"]
        counts[bucket] = counts.get(bucket, 0) + 1

    if norm_filter and norm_filter != "all":
        if norm_filter in _CANCELLED_STATES:
            rows = [r for r in rows if r["status"] in _CANCELLED_STATES]
        else:
            rows = [r for r in rows if r["status"] == norm_filter]

    rows.sort(
        key=lambda r: (_STATUS_SORT_RANK.get(r["status"], 5), str(r.get("end_date") or ""))
    )

    total = len(rows)
    return {
        "status": True,
        "status_counts": counts,
        "total_accounts": len(parents) + len(children),
        "items": rows[offset : offset + limit],
        "total": total,
        "limit": limit,
        "offset": offset,
    }


def _list_stored_transactions(db: Any) -> List[Dict[str, Any]]:
    """Read all stored transaction documents ordered by created_at descending."""
    rows: List[Dict[str, Any]] = []
    for doc in db.collection(TRANSACTIONS_COLLECTION).stream():
        data = dict(doc.to_dict() or {})
        data.setdefault("transaction_id", doc.id)
        rows.append(data)
    rows.sort(key=lambda t: str(t.get("created_at") or ""), reverse=True)
    return rows


def get_payments_report(
    db: Any,
    *,
    limit: int = 20,
    offset: int = 0,
    payment_service: Optional[PaymentService] = None,
) -> Dict[str, Any]:
    """Aggregate payment totals in INR and recent transactions via PaymentService readers."""
    svc = payment_service
    if svc is None:
        try:
            svc = PaymentService()
        except RazorpayConfigurationError:
            # The report only reads stored transactions and never calls the
            # Razorpay gateway, so unconfigured gateway credentials must not
            # break the read-only report.
            svc = None
    txns = svc.list_all_transactions(db=db) if svc is not None else _list_stored_transactions(db)

    counts: Dict[str, int] = {
        "completed": 0,
        "pending": 0,
        "failed": 0,
        "refunded": 0,
    }
    collected_paise = 0
    pending_paise = 0
    failed_paise = 0
    refunded_paise = 0

    formatted: List[Dict[str, Any]] = []
    for t in txns:
        st = str(t.get("status") or "pending").strip().lower()
        counts[st] = counts.get(st, 0) + 1
        amt_paise = int(round(float(t.get("amount") or 0)))
        if st == "completed":
            collected_paise += amt_paise
        elif st == "pending":
            pending_paise += amt_paise
        elif st == "failed":
            failed_paise += amt_paise
        elif st == "refunded":
            refunded_paise += amt_paise

        completed_raw = t.get("completed_at")
        formatted.append(
            {
                "transaction_id": t.get("transaction_id"),
                "account_id": t.get("parent_id"),
                "parent_id": t.get("parent_id"),
                "order_id": t.get("order_id"),
                "payment_id": t.get("payment_id"),
                "plan_id": t.get("plan_id"),
                "amount_inr": round(amt_paise / 100.0, 2),
                "currency": "INR",
                "status": t.get("status"),
                "created_at": str(t.get("created_at") or ""),
                "completed_at": str(completed_raw) if completed_raw else None,
            }
        )

    collected_inr = round(collected_paise / 100.0, 2)
    pending_inr = round(pending_paise / 100.0, 2)
    failed_inr = round(failed_paise / 100.0, 2)
    refunded_inr = round(refunded_paise / 100.0, 2)

    return {
        "status": True,
        "currency": "INR",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "totals": {
            "collected_inr": collected_inr,
            "pending_inr": pending_inr,
            "failed_inr": failed_inr,
            "refunded_inr": refunded_inr,
        },
        "counts": {
            "total": len(txns),
            "by_status": counts,
        },
        "total_transactions": len(txns),
        "status_counts": counts,
        "total_collected_inr": collected_inr,
        "total_pending_inr": pending_inr,
        "recent_transactions": formatted[offset : offset + limit],
        "limit": limit,
        "offset": offset,
    }


def get_plan_catalog_admin(db: Any) -> Dict[str, Any]:
    """Return every catalog plan (including inactive) with subscriber and MRR counters."""
    svc = SubscriptionService()
    svc.reload_plans()
    overrides = {
        d.id: (d.to_dict() or {})
        for d in db.collection(PLAN_OVERRIDES_COLLECTION).stream()
    }
    plans = svc.get_all_plans(include_inactive=True)
    plan_lookup = {p.plan_id: p for p in plans}

    counters: Dict[str, Dict[str, Any]] = {
        p.plan_id: {"active_subscribers": 0, "mrr_paise": 0.0} for p in plans
    }

    for doc in db.collection("subscriptions").stream():
        sub = doc.to_dict() or {}
        if effective_subscription_status(sub) != "active":
            continue
        pid = str(sub.get("plan_id") or sub.get("plan") or "free")
        bucket = counters.setdefault(pid, {"active_subscribers": 0, "mrr_paise": 0.0})
        bucket["active_subscribers"] += 1

        if _infer_subscription_source(sub) == "manual_grant" or sub.get("amount_paid") == 0:
            paid_paise = 0
        else:
            plan_obj = plan_lookup.get(pid)
            default_paise = (
                plan_obj.get_discounted_price() if plan_obj is not None else 0
            )
            raw_paid = sub.get("amount_paid")
            paid_paise = int(round(float(raw_paid if raw_paid is not None else default_paise)))

        duration_days = plan_lookup[pid].duration_days if pid in plan_lookup else 30
        months = max(round(duration_days / 30), 1)
        bucket["mrr_paise"] += paid_paise / months

    plan_dicts: List[Dict[str, Any]] = []
    public_counters: Dict[str, Dict[str, Any]] = {}
    for plan in plans:
        c = counters[plan.plan_id]
        mrr_inr = round(c["mrr_paise"] / 100.0, 2)
        item = plan.model_dump(mode="json")
        item["active_subscribers"] = c["active_subscribers"]
        item["mrr_contribution_inr"] = mrr_inr
        plan_dicts.append(item)
        public_counters[plan.plan_id] = {
            "active_subscribers": c["active_subscribers"],
            "mrr_contribution_inr": mrr_inr,
            "has_override": plan.plan_id in overrides,
        }

    return {
        "status": True,
        "plans": plan_dicts,
        "overrides": overrides,
        "counters": public_counters,
    }


def update_plan_catalog_admin(
    db: Any,
    plan_id: str,
    *,
    price_inr: Optional[float] = None,
    discount_percentage: Optional[int] = None,
    discount_pct: Optional[int] = None,
    is_active: Optional[bool] = None,
    active: Optional[bool] = None,
    badge: Optional[str] = None,
    update_badge: bool = False,
    actor: str = "superadmin",
    request_id: Optional[str] = None,
    audit_writer: Any = None,
) -> Dict[str, Any]:
    """Validate, atomically persist to JSON, hot-reload caches, and audit a plan edit."""
    if (
        discount_percentage is not None
        and discount_pct is not None
        and discount_percentage != discount_pct
    ):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Conflicting values for discount_percentage and discount_pct",
        )
    if is_active is not None and active is not None and is_active != active:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Conflicting values for is_active and active",
        )

    eff_discount = (
        discount_pct if discount_pct is not None else discount_percentage
    )
    eff_active = active if active is not None else is_active

    svc = SubscriptionService()
    if plan_id not in svc.plans:
        raise HTTPException(status_code=404, detail=f"Unknown plan: {plan_id}")
    if plan_id == "free":
        if eff_active is False:
            raise HTTPException(
                status_code=422, detail="The Free plan cannot be deactivated"
            )
        if price_inr is not None and price_inr > 0:
            raise HTTPException(
                status_code=422, detail="The Free plan must remain free (₹0)"
            )
    if (
        price_inr is None
        and eff_discount is None
        and eff_active is None
        and not update_badge
    ):
        raise HTTPException(
            status_code=422, detail="Provide at least one field to update"
        )

    before_plan = svc.get_plan_by_id(plan_id)
    before_state = before_plan.model_dump(mode="json")

    price_paise = int(round(price_inr * 100)) if price_inr is not None else None
    SubscriptionService.update_plan_catalog(
        plan_id,
        price=price_paise,
        discount_percentage=eff_discount,
        is_active=eff_active,
        badge=badge,
        update_badge=update_badge,
    )

    override_update: Dict[str, Any] = {
        "updated_at": datetime.now(timezone.utc).isoformat(),
        "updated_by": actor,
    }
    if price_paise is not None:
        override_update["price"] = price_paise
    if eff_discount is not None:
        override_update["discount_percentage"] = eff_discount
    if eff_active is not None:
        override_update["is_active"] = eff_active
    if update_badge:
        cleaned = badge.strip() if isinstance(badge, str) else None
        override_update["badge"] = cleaned or None

    db.collection(PLAN_OVERRIDES_COLLECTION).document(plan_id).set(
        override_update, merge=True
    )

    svc.reload_plans()
    after_state = svc.get_plan_by_id(plan_id).model_dump(mode="json")
    b_hash = _canonical_hash(before_state)
    a_hash = _canonical_hash(after_state)

    if audit_writer is not None:
        audit_writer(
            "UPDATE_PLAN",
            f"Updated plan {plan_id}: {override_update}",
            actor=actor,
            target=plan_id,
            before_hash=b_hash,
            after_hash=a_hash,
            request_id=request_id,
        )

    return {
        "status": True,
        "plan": after_state,
        "before_hash": b_hash,
        "after_hash": a_hash,
    }
