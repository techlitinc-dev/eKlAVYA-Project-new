# PHASE 04 — Backend: User, Subscription & Billing Governance

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Directory + administrative actions over parents/students, subscription management, plan catalog editing, and a payments report.
**Prerequisites:** Phases 02–03.
**Estimated effort:** 2 days.

---

## Task 4.1 — `GET /api/superadmin/users` (directory)

**Subtasks**

1. Query params: `q` (search across name/email/username), `role` (`parent|student|all`, default `all`), `plan` (`free|premium|all`), `limit` (default 50, max 200), `offset` (default 0) — invariant H-7.
2. Response: `{items: [{user_id, role, name, email?, username?, plan, subscription_status, children?: [{child_id, name, exam}], last_active_at, created_at}], total, limit, offset}`.
3. Sort: `created_at desc`. Never return password hashes, OTP fields, or session tokens (test asserts absence).
4. Backed by Firestore queries with `.limit()/.offset()`; the in-memory fallback mirrors the same contract.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/superadmin_user_service.py` (new).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_users.py -k directory
```
**Expected output:** All pass —
- seeded 120 users → page 1 returns 50, `total=120`, page 3 returns 20;
- search `q=rohan` matches name/email substrings only;
- role/plan filters compose with search;
- no sensitive fields in any item.

---

## Task 4.2 — `POST /api/superadmin/users/action`

**Subtasks**

1. Body `{action, target_role, target_id, reason?, amount?}`.
2. Actions (each validates target exists + role matches before any write; every action audited with before/after hashes):
   - `grant_premium` / `revoke_premium` — sets `parents.subscription_status` (and `premium_until` on grant, default +30 days, override via `days`) **and propagates the entitlement** so `feature_gating_service` sees it on the next request (fixes the enforcement half of GAP-040 for admin grants).
   - `unlock_concept_wall` / `trigger_concept_wall` — calls the Hermes micro-topic service to force-unlock/re-lock a student's Concept Wall topic (`reason` required).
   - `award_xp` — `amount` int 1–10,000, credited via `hermes_gamification_service` (idempotent via `idempotency_key` client header).
   - `reset_chat_cap` — clears the student's daily Hermes turn counter (Firestore `hermes_usage`), effective immediately.
3. Errors: unknown action → 422; missing target → 404; target role mismatch → 422; duplicate idempotent retry → 200 replay of the original result (no double XP).

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/superadmin_user_service.py`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_users.py -k actions
```
**Expected output:** All pass —
- grant_premium → parent doc updated; `check_feature_access` for that parent now returns premium;
- revoke_premium → gating reverts to free (403 on a premium-only probe endpoint);
- award_xp twice with same `Idempotency-Key` → XP increased once;
- reset_chat_cap → cap counter zeroed; audit rows exist with correct before/after hashes;
- unknown action → 422; wrong-role target → 422.

---

## Task 4.3 — `GET /api/superadmin/subscriptions` + `GET /api/superadmin/payments/report`

**Subtasks**

1. `/subscriptions` — query `status` (`active|expired|canceled|all`), paginated. Item: `{parent_id, parent_name, plan, status, started_at, renews_at?, canceled_at?, source}` where `source` ∈ (`razorpay`, `manual_grant`) — manual grants from Task 4.2 must be visible here.
2. `/payments/report` — aggregate over the transactions collection: `{totals: {collected_inr, pending_inr, failed_inr, refunded_inr}, counts: {by_status}, recent_transactions: [last 20], generated_at}`. Currency fixed INR; amounts in paise internally, rupees (2 dp) in the API.
3. Reuse `Backend/services/payment_service.py` readers where they exist; do not fabricate rows (H-5/H-6).

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/superadmin_billing_service.py` (new).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_users.py -k billing
```
**Expected output:** All pass — totals equal hand-computed sums over seeded transactions; `manual_grant` subscriptions appear after a `grant_premium` action; empty store → zeros, not sample data.

---

## Task 4.4 — Plan catalog: `GET /api/superadmin/plans/manage` + `PUT /api/superadmin/plans/{plan_id}`

**Subtasks**

1. `GET` returns every plan from `Backend/data/subscription_plans.json` **including inactive**, plus per-plan override counters (active subscribers, MRR contribution).
2. `PUT` body: `{price_inr?, discount_pct? (0–90), active?: bool, badge?}` — validate ranges, persist to the same JSON store **atomically** (write temp + `os.replace`), then hot-reload the in-memory plan cache used by `GET /api/payment/plans`. Audit with before/after hashes.
3. If the plan is referenced by a pending Razorpay order, `active:false` must not break verification — verify endpoint reads orders, not the catalog (add a regression test).

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/subscription_service.py` (hot-reload hook).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_users.py -k plans
```
**Expected output:** All pass — GET lists inactive plans; PUT persists across restart; `GET /api/payment/plans` reflects the change without backend restart; invalid `discount_pct=95` → 422; pending-order verification still succeeds after deactivation.

---

## Phase 04 test file to create

`Backend/tests/test_superadmin_users.py` — classes `TestDirectory`, `TestActions`, `TestBilling`, `TestPlans`.

Flip invariant **H-7** to passing (all list endpoints bounded).

## Expected Output of Phase 04

1. Directory + five administrative actions with idempotency, validation, and full audit.
2. Subscription/payment reporting with real aggregates.
3. Editable, hot-reloaded plan catalog.

## Definition of Done

- [ ] All directory queries paginated; no PII beyond the contract leaves the API.
- [ ] Every action validates target + role and is audited with before/after hashes.
- [ ] Entitlement changes take effect on the next gated request.
- [ ] Plan edits survive restart and propagate to the checkout surface.
