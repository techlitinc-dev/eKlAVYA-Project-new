# Phase 04 — Summary (`summary.md`)

**Workstream:** Task 1 — Super Admin Portal  
**Phase:** 04 — Backend: User, Subscription & Billing Governance (`PHASE_04_USER_AND_SUBSCRIPTION_GOVERNANCE.MD`)  
**Status:** Tasks 4.1–4.4 Completed & Verified (all Phase 04 DoD gates passing on 2026-12-17; cross-phase invariant `H-7` stays `xfail` until Phases 06/07 paginate `/flashcards`, `/colleges`, and `/assessments`)

---

## 1. Deliverables Produced & Modified

| Component | Path | Purpose |
|---|---|---|
| User Directory & Action Governance Service | `Backend/services/superadmin_user_service.py` *(new)* | Implements `list_directory()` (`q`, `role`, `plan`, bounded `limit`/`offset`, strict output allow-list) and `execute_user_action()` (target/role validation, all 6 admin actions, `Idempotency-Key` replay ledger, SHA-256 `before_hash`/`after_hash` auditing) |
| Billing & Plan Catalog Governance Service | `Backend/services/superadmin_billing_service.py` *(new)* | Implements `list_subscriptions()`, `get_payments_report()`, `get_plan_catalog_admin()`, and `update_plan_catalog_admin()` |
| SuperAdmin Router Integration | `Backend/routers/superadmin_router.py` | Wires `/users`, `/users/action`, `/subscriptions`, `/payments/report`, `/plans/manage`, and `/plans/{plan_id}`, plus enhanced `_log_audit()` supporting `target`, `target_role`, `reason`, `before_hash`, `after_hash`, and `request_id` |
| Feature Gating Propagation (`GAP-040`) | `Backend/services/feature_gating_service.py` | Checks both `subscriptions` and `parents.subscription_status`/`premium_until` via `_parent_doc_has_active_premium()`, plus `FeatureGatingService.check_feature_access()` and module helper `check_feature_access()` |
| Gamification & Concept Wall Helpers | `Backend/services/hermes_gamification_service.py`, `Backend/services/micro_topic_service.py` | Adds `HermesGamificationService.award_admin_xp(child_id, amount)` (`1..10,000`) and `MicroTopicService.force_unlock_wall()` / `force_lock_wall()` |
| Payment Readers & Pending-Order Safety | `Backend/services/payment_service.py` | Adds `PaymentService.list_all_transactions()` reader and updates `verify_and_activate()` to validate against stored pending order amounts in `transactions` when available |
| Catalog Schema, Atomic Persist & Hot-Reload | `Backend/models/payment_models.py`, `Backend/services/subscription_service.py` | Adds optional `badge` field to `SubscriptionPlan`; adds `SubscriptionService.update_plan_catalog()` (`mkstemp` + `os.fsync` + `os.replace`) and `SubscriptionService.reload_catalog()` (`WeakSet` cache sync across live instances) |
| In-Memory Firestore Query Parity | `Backend/utils/firebase_config.py` | Adds `InMemoryQuery.offset()` mirroring Firestore `.order_by().offset().limit()` pushdown |
| Phase 04 Test Suite | `Backend/tests/test_superadmin_users.py` *(new)* | Adds `TestDirectory`, `TestActions`, `TestBilling`, and `TestPlans` (`10` tests covering Tasks 4.1–4.4) |

---

## 2. Task-by-Task Summary

### Task 4.1 — `GET /api/superadmin/users` (Directory)
- Implemented `list_directory()` in `Backend/services/superadmin_user_service.py` supporting `q` (case-insensitive substring match over `name`, `email`, and `username` only), `role` (`parent|student|all`), `plan` (`free|premium|all`), `limit` (default `50`, max `200`, `422` above `200`), and `offset` (`>= 0`).
- Sorted results by `created_at desc`, attached child summaries (`child_id`, `name`, `exam`) on parent records, and returned strict allow-listed fields excluding password hashes, OTP codes/hashes, and session tokens.
- Added Firestore `.order_by("created_at", direction="DESCENDING").offset().limit()` pushdown for single-role unfiltered queries and added `InMemoryQuery.offset()` in `Backend/utils/firebase_config.py` for fallback parity.

### Task 4.2 — `POST /api/superadmin/users/action`
- Implemented `execute_user_action()` with `ACTION_ROLE_MAP` pre-write validation (`422` for unknown action or role mismatch, `404` for missing target), preserving optional legacy request fields for existing callers.
- Supported all six administrative actions with canonical SHA-256 `before_hash` / `after_hash` entries in `audit_events`:
  - `grant_premium` / `revoke_premium`: updates both `parents` (`subscription_status`, `plan`, `premium_until` defaulting to `+30` days / `days` override) and `subscriptions` (`source="manual_grant"`), propagating immediately into `FeatureGatingService` (`GAP-040`).
  - `unlock_concept_wall` / `trigger_concept_wall`: calls `MicroTopicService.force_unlock_wall()` / `force_lock_wall()` with mandatory `reason` validation (`422` if omitted).
  - `award_xp`: credits `1..10,000` integer XP via `HermesGamificationService.award_admin_xp()` with `Idempotency-Key` deduplication in `superadmin_action_idempotency` so duplicate retries replay `200 OK` without double-crediting XP.
  - `reset_chat_cap`: resets daily counters in `hermes_usage` (handling both UTC and local date document keys), effective immediately.

### Task 4.3 — `GET /api/superadmin/subscriptions` & `GET /api/superadmin/payments/report`
- Added `PaymentService.list_all_transactions()` in `Backend/services/payment_service.py` and delegated both governance endpoints to `Backend/services/superadmin_billing_service.py`.
- `list_subscriptions()` computes effective statuses (`active`, `expired`, `pending`, `canceled`/`cancelled`, `free`), accepts `status` filter (`active|expired|pending|cancelled|canceled|free|all`, `422` on invalid values) with bounded pagination, infers `source` (`"razorpay"` vs `"manual_grant"`), and surfaces `manual_grant` rows created via Task 4.2.
- `get_payments_report()` aggregates `transactions` amounts in integer paise internally and formats INR totals rounded to 2 decimal places (`totals.collected_inr`, `totals.pending_inr`, `totals.failed_inr`, `totals.refunded_inr`), `counts.by_status`, `currency: "INR"`, `generated_at`, and bounded `recent_transactions` (default last `20`), returning zero-filled totals on an empty store without fabricated rows while maintaining existing C-11 keys.

### Task 4.4 — Plan Catalog (`GET /api/superadmin/plans/manage` & `PUT /api/superadmin/plans/{plan_id}`)
- `get_plan_catalog_admin()` returns every plan from `Backend/data/subscription_plans.json` including inactive plans (`include_inactive=True`), merged overrides, and per-plan `active_subscribers` and `mrr_contribution_inr` counters derived from active `subscriptions` rows (excluding `₹0` / `manual_grant` accounts from paid MRR).
- `update_plan_catalog_admin()` accepts `{price_inr?, discount_pct? | discount_percentage? (0–90), active? | is_active?, badge?}`, enforces `422` on invalid ranges (`discount_pct=95`) and `free` plan constraints, writes atomically to `Backend/data/subscription_plans.json` (`tempfile.mkstemp` + `os.fsync` + `os.replace`), syncs `plan_overrides`, invokes `SubscriptionService.reload_catalog()` so `GET /api/payment/plans` updates immediately without restart, and logs `UPDATE_PLAN` with `before_hash` / `after_hash`.
- Updated `PaymentService.verify_and_activate()` to verify `order["amount"]` against the stored pending `transactions` order record when available so deactivating or repricing a catalog plan mid-checkout does not break verification of in-flight Razorpay orders.

---

## 3. Verification Results

All checks ran after final code edits using `Backend/venv_linux/bin/python3 -m pytest`:

| Check | Command | Result |
|---|---|---|
| Task 4.1 unit/API slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py -k directory` | **`3 passed, 7 deselected`** (`2.84s`) |
| Task 4.2 unit/API slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py -k actions` | **`2 passed, 8 deselected`** (`2.36s`) |
| Task 4.3 unit/API slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py -k billing` | **`3 passed, 7 deselected`** (`2.88s`) |
| Task 4.4 unit/API slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py -k plans` | **`2 passed, 8 deselected`** (`2.43s`) |
| Combined SuperAdmin, billing, gating, invariants & Hermes suite | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py tests/test_phase4_superadmin.py tests/test_subscriptions_all_roles.py tests/test_superadmin_security.py tests/test_superadmin_invariants.py tests/test_hermes_features.py` | **`149 passed, 8 xfailed`** (`63.99s`) |
| Clean catalog post-checkout verification | `git checkout -- Backend/data/subscription_plans.json && cd Backend && ./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_users.py` | **`10 passed`** (`6.55s`) |

---

## 4. Definition of Done & Open Handoff Notes

- **Directory pagination & PII boundary:** Verified (`limit` capped at `200`, sensitive keys asserted absent across pages).
- **Action validation & hash audit:** Verified (`404`/`422` enforcement, idempotency replay, `before_hash`/`after_hash` persisted to `audit_events`).
- **Immediate entitlement propagation (`GAP-040`):** Verified (`grant_premium`/`revoke_premium` reflected on subsequent `check_feature_access` and gated endpoint calls).
- **Restart-persistent & hot-reloaded plan catalog:** Verified (atomic JSON write survives fresh `SubscriptionService()` instantiation; `GET /api/payment/plans` updates in-process; pending Razorpay order verifies after deactivation).
- **Remaining Cross-Phase Invariant (`H-7`):** All Phase 04 list endpoints (`/users`, `/subscriptions`, `/payments/report`) enforce bounded pagination (`limit`/`offset`). Global invariant `H-7` in `Backend/tests/test_superadmin_invariants.py` remains `xfail(strict=True)` only because `/api/superadmin/flashcards` and `/api/superadmin/colleges` (Phase 06, drift `D-06`) and `/api/superadmin/assessments` (Phase 07, drift `D-07`) still lack pagination.
- **Test Harness Note:** Legacy `Backend/tests/test_subscriptions_all_roles.py` updates `premium_monthly` via `PUT /api/superadmin/plans/premium_monthly` (`discount_percentage=0`) without restoring `Backend/data/subscription_plans.json` afterwards; `TestPlans` (`isolated_plans_store`) snapshots and restores exact original catalog bytes cleanly.
