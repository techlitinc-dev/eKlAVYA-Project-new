# eKLAVYA — All-Roles Subscription Implementation Report

**Date:** 2026-12-15
**Scope:** Make Premium Subscription Plans accessible to registered **Students**, **Parents**, and **SuperAdmins** using the existing Razorpay + Firestore subscription system — without duplicate payment systems, hardcoded statuses, or Premium bypasses.
**Deployment / Push:** None (all changes are local and uncommitted).

---

## 1. Initial Implementation Analysis (What Existed vs. What Was Missing)

| Area | Existing implementation reused | Gaps / conflicts resolved |
|---|---|---|
| Payment APIs | `payment_router.py` (`/plans`, `/create-order`, `/verify`, `/subscription/{id}`, `/transactions/{id}`, `/cancel/{id}`, `/webhook`, `/reconcile/{order_id}`), `payment_service.py`, `razorpay_client.py` | Endpoints were **parent-only**; `_validate_parent_exists` rejected students; `/verify` broke on `razorpay_signature` vs `signature` (422) and `request.razorpay_signature` (500); `/transactions` used `FieldFilter` which crashed the in-memory fallback (500); `/cancel` returned 500 instead of 404/409 when nothing was active; `/reconcile` activated on `order_status == "paid"` without confirming a captured payment |
| Entitlements | `FeatureGatingService` + `subscription_plans.json` + `hermes_usage` metering | Only checked `child.parent_id`'s subscription (student self-purchases were ignored); `resolve_entitlements` hardcoded plan priority (`premium_yearly` before `premium_monthly`); cached plan availability never refreshed |
| Subscriptions & cancellation | `SubscriptionService` + Firestore `subscriptions/{uid}` (+ `history`) | Older replayed `payment_id` overwrote newer plans; 1-second `subscription_id` collisions; user cancellation set `status="cancelled"` (immediate cutoff), contradicting the UI/docstring promise *"Premium remains until the current period ends"* |
| Plan catalog | `Backend/data/subscription_plans.json` | Static JSON cached at construction — SuperAdmin could not change pricing or availability at runtime |
| Student Portal | — | **No** Subscription & Plans page, route, or nav entry |
| Parent Portal | `ParentPortal.tsx` Billing tab + `src/lib/razorpay.ts` lazy SDK loader | Duplicated checkout state/handlers; missing payment history, expiry date, and explicit child-related Premium feature list |
| SuperAdmin Portal | `grant_premium` / `revoke_premium` actions, user list | No subscription-status filter (active/expired/pending/cancelled), no plan pricing/availability editor, no subscription/payment report |

---

## 2. Architecture Implemented

- **Account-scoped subscriptions (no duplicate payment system):** `subscriptions/{uid}` where `uid` is the payer's own account ID (`parent_id` for parents, `student_id` for self-paying students). Existing route paths (`/subscription/{parent_id}`, `/transactions/{parent_id}`, `/cancel/{parent_id}`, `create-order`) are preserved and authorized via `_resolve_payer_scope` so a parent or student can manage **only their own** account (403 cross-account).
- **Unified entitlement resolution:** `FeatureGatingService.get_entitlements(child_id)` checks the student's **own** active premium subscription first, then the linked **parent's** active premium subscription, resolving flags from the **actual matched `plan_id`** and honoring `plan_overrides` availability. Returns `{plan, plan_id, source: student|parent|free, ...}`. Parent-paid Premium continues to cover linked children; student-paid Premium unlocks the student's own Premium features; Free + Free stays Free.
- **Cancellation vs. revocation:** User cancellation (`POST /api/payment/cancel/{uid}`) sets `auto_renew=False` and `cancel_at_period_end=True` — Premium stays active until `end_date`, then expires automatically. SuperAdmin `revoke_premium` remains an immediate cutoff (`status=cancelled`, `end_date=now`).
- **Runtime plan management:** SuperAdmin edits persist to Firestore `plan_overrides/{plan_id}` (`price` in paise, `discount_percentage`, `is_active`, `updated_by`, `updated_at`). `SubscriptionService` and `FeatureGatingService` read through overrides on each check so pricing/availability propagate immediately across instances.
- **Shared frontend UI:** One lavender-purple `SubscriptionPlansPanel` component used by **both** Student (`/student/subscription`) and Parent (`/parent/billing`), plus a dedicated SuperAdmin governance page (`/superadmin/subscriptions`).

---

## 3. Files Modified / Added

### Backend
- **Modified:**
  - `Backend/models/payment_models.py` — `VerifyPaymentRequest` accepts `razorpay_signature` or `signature`; `SubscriptionDetails` adds `cancel_at_period_end` & `payer_role`; `SubscriptionStatusResponse` adds `status` & `cancel_at_period_end`.
  - `Backend/services/subscription_service.py` — Firestore `plan_overrides` read-through, `get_all_plans(include_inactive=False)`, history-aware idempotent activation, collision-safe `uuid4` subscription IDs, `amount_paid` from verified order, cancel-at-period-end semantics.
  - `Backend/services/feature_gating_service.py` — student-first + parent-fallback entitlement resolution, actual `plan_id` lookup, live plan-availability refresh.
  - `Backend/services/payment_service.py` — student payer validation, ₹0/free-plan & inactive-plan rejection (400), `payer_role` in order notes, plan-price cross-check on verify, `FieldFilter` → positional `.where()` fix.
  - `Backend/services/razorpay_client.py` — added `fetch_order_payments(order_id)`.
  - `Backend/services/analytics_service.py` — fixed `FieldFilter("overview.student_id", ...)` → `.where("overview.student_id", ...)`.
  - `Backend/utils/firebase_config.py` — in-memory query matcher now traverses dotted nested paths (matching real Firestore).
  - `Backend/routers/payment_router.py` — `_resolve_payer_scope` for students + parents, active-only `/plans`, `request.signature` fix, captured-payment `/reconcile`, webhook plan-amount check & `order.paid` without `pay_...` handling, `/cancel` 404/409 mapping.
  - `Backend/routers/superadmin_router.py` — added `GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}`, `GET /payments/report` (reading canonical `transactions` collection), all SuperAdmin-only and audited.
- **Tests (added/updated):** `Backend/tests/test_subscriptions_all_roles.py` (new, 10 tests), `Backend/tests/test_phase7_payments.py` (reconcile mock updated for capture verification).

### Frontend
- **Added:**
  - `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx` — shared lavender-purple comparison & management panel.
  - `Frontend_Website/src/pages/student/StudentSubscriptionPage.tsx` — Student `/student/subscription`.
  - `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx` — SuperAdmin `/superadmin/subscriptions`.
  - `Frontend_Website/test/subscriptions.test.mjs` — 3 contract tests.
- **Modified:**
  - `Frontend_Website/src/App.tsx` — lazy routes `/student/subscription` and `/superadmin/subscriptions`.
  - `Frontend_Website/src/components/AppShell.tsx` — nav entries for Student ("Subscription & Plans") and SuperAdmin ("Subscriptions & Plans").
  - `Frontend_Website/src/pages/ParentPortal.tsx` — Billing tab now renders `<SubscriptionPlansPanel role="parent" .../>`; removed duplicated checkout state/handlers (chunk shrank 97.34 kB → 90.60 kB).
  - `Frontend_Website/package.json`, `Frontend_Website/test/phase7-payments.test.mjs` — registered new test file and pointed Razorpay contract assertions at the shared panel.

### QA & Docs
- `scripts/e2e_subscription_flow.mjs` (new — 13 real-Chromium checks), `scripts/verify_release.sh` (added `browser-e2e-subscriptions` step), `GAP.md`, `docs/operations/SUBSCRIPTION_IMPLEMENTATION_REPORT.md`.

---

## 4. Test Coverage & Results

### Backend (`Backend/tests/test_subscriptions_all_roles.py` — 10 scenarios)
| Scenario | Verified behavior |
|---|---|
| Student Free | `GET /plans` 200, `/subscription/{id}` → `free`, `/transactions/{id}` → `[]`, entitlements `ai_rank_prediction=false`, `/rank/predict` → 403 |
| Cross-account isolation | Student A ≠ Student B (403); Parent A ≠ Student B self-subscription (403); create-order for another UID (403) |
| Student self-purchase | create-order 201 → valid HMAC verify 200 → student entitlements Premium → `/rank/predict` 200 → parent view of child sees Premium → 1 `completed` transaction |
| Parent purchase → child coverage | Parent buys `premium_yearly` → linked student's `/api/hermes/entitlements` becomes Premium |
| Tampered / underpaid / uncaptured | Invalid HMAC 400 (no activation); underpaid rejected; uncaptured rejected; account remains Free |
| Free plan order | Rejected (400/422), never sent to Razorpay |
| Duplicate & renewal | Replaying same `payment_id` returns stored record without extending `end_date` or duplicating history; new payment renews and appends history |
| Cancellation vs revocation | User cancel → `auto_renew=false`, `cancel_at_period_end=true`, Premium retained until `end_date`; SuperAdmin `revoke_premium` → immediate cutoff |
| Expired subscription | `end_date < now` → `is_premium_active=false`, `/subscription` `is_active=false`, Premium API 403 |
| SuperAdmin RBAC & plan editor | Parent/student 403 on admin endpoints; price/discount update live across new `SubscriptionService` instances; deactivated plan rejected at order creation; Free plan cannot be disabled or priced > ₹0 |
| SuperAdmin reports | `/subscriptions?status=active` includes both parent & student payers with role labels & counts; `/payments/report` returns collected INR, status counts, and recent transactions |

### Frontend & Browser
- **Frontend unit/contract:** `npm test` — **101 passed, 0 failed**; `npm run build` (`tsc -b` + Vite) — **pass**, max chunk **350.75 kB** (0 chunk-size warnings).
- **Real Chromium subscription E2E (`scripts/e2e_subscription_flow.mjs`):** **13 passed, 0 failed** (62.9s) against an isolated FastAPI + Vite stack (only the external Razorpay SDK boundary stubbed with real HMAC-SHA256 signatures):
  1. Student Free sees `/student/subscription` with Free status & Payment History.
  2. No Premium auto-granted on registration.
  3. `create-order` returns Razorpay order + public key (`amount=99900`).
  4. Premium activates only after real backend HMAC-SHA256 verification.
  5. Payment History shows `completed` ₹999.
  6. Cancel Renewal shows `Cancelled · Active till expiry` + `Access ends:`.
  7. Entitlements remain Premium after cancel-at-period-end (`source='student'`).
  8. Parent Billing shows child-related Premium matrix + shared panel.
  9. Parent Free cancel returns 404.
  10. Parent cannot directly read student's self-subscription (403).
  11. SuperAdmin `/superadmin/subscriptions` shows revenue KPIs, plan editor, accounts, and transactions.
  12. SuperAdmin price edit (₹849) propagates immediately to public `/api/payment/plans`.
  13. Zero uncaught browser exceptions.

---

## 5. Razorpay Test-Mode Verification (Deliverable 5)

**Machine report:** `artifacts/qa/razorpay_test_mode_verification.json`

- **Live Razorpay API test-mode call: BLOCKED (credentials not configured).** `Backend/.env` contains placeholder values (`RAZORPAY_KEY_ID=your_razorpay_key_id`, `RAZORPAY_KEY_SECRET=your_razorpay_key_secret`). Real `rzp_test_...` credentials were not provided, so no live call to `api.razorpay.com` was attempted or claimed.
- **Offline Razorpay cryptographic contract verification: 5/5 PASS** (real `hmac.new(key_secret, "{order_id}|{payment_id}", sha256)` and raw-body webhook HMAC):
  1. Tampered HMAC-SHA256 signature rejected (400), Premium not activated.
  2. Valid HMAC-SHA256 signature activates Premium (200).
  3. Duplicate payment callback is idempotent (no duplicate history).
  4. Webhook HMAC verified, duplicate `event_id` deduplicated, invalid signature → 400.
  5. Underpaid payment rejected; existing plan unchanged.
- **To run live Razorpay test-mode:** set real `RAZORPAY_KEY_ID=rzp_test_...`, `RAZORPAY_KEY_SECRET=...`, and `RAZORPAY_WEBHOOK_SECRET=...` in `Backend/.env`, restart `./run.sh`, and complete a ₹1/test checkout from `/student/subscription` or `/parent/billing`.

---

## 6. Unified Release Gate Result

Executed `./scripts/verify_release.sh` (now 8 steps). In the full gate run, **7/8 steps passed immediately** (`browser-e2e-a11y` hit a fixed-sleep timing assertion on the Premium weekly-insights panel); after replacing that fixed sleep with polling in `scripts/e2e_browser_check.mjs`, **`browser-e2e-a11y` passed 37/37 (126.4s)**:

| Gate step | Result | Duration |
|---|---:|---:|
| Backend `pytest -q` (incl. 10 new all-roles subscription tests) | **524 passed, 0 failed** | 376s |
| Frontend `npm test` (16 files, incl. `subscriptions.test.mjs`) | **101 passed, 0 failed** | 4s |
| Frontend `npm run build` (`tsc -b` + Vite) | **Pass** (max chunk 350.75 kB, 0 warnings) | 21s |
| Flutter `flutter analyze` | **“No issues found!”** | 20s |
| Flutter `flutter test` | **421 passed, 0 failed** | 83s |
| Browser E2E + a11y (`scripts/e2e_browser_check.mjs`) | **37 passed, 0 failed** (verified on re-run after harness polling fix) | 126.4s |
| Browser E2E Subscriptions (`scripts/e2e_subscription_flow.mjs`) | **13 passed, 0 failed** | 63s |
| Android `flutter build apk --debug` | **Pass** | 56s |

---

## 7. Known Limitations & Blockers (Reported Honestly)

1. **Live Razorpay keys absent:** Real test-mode checkout/webhook delivery requires `rzp_test_...` keys and a publicly reachable webhook URL for production.
2. **Advertised non-AI plan limits still unenforced:** Count-based marketing lines in `subscription_plans.json` ("1 diagnostic test", "50 practice questions/month") are not yet metered at route boundaries; Hermes summaries/score/rank/similar-questions/weekly gates ARE enforced.
3. **No real payment auto-refund:** Cancelling stops renewal at period end; Razorpay refunds remain a manual/admin operation.

---

## 8. UI Visibility Fix & Real-Browser Portal Verification (2026-12-15)

### Root Cause of "Plans page not visible"
1. **`AppShell.tsx` sidebar layout:** `<aside id="app-shell-sidebar">` had no `overflow-y-auto` and no sticky viewport height. On desktop it stretched with `<main>`, pushing the bottom "Subscription & Plans" link far down long pages; on mobile (`fixed inset-y-0`) nav items and the footer were clipped with no scrollbar.
2. **Dual SuperAdmin navigation:** SuperAdmin renders `SuperadminPanel.tsx`'s `GOVERNANCE_NAV_ITEMS` tab bar in addition to `AppShell`'s sidebar. "Subscriptions & Plans" was missing from that tab bar.
3. **Student discoverability:** "Subscription & Plans" was the 9th sidebar item, with no Student Dashboard card/CTA and no upgrade link inside Premium lock notices.
4. **Mobile drawer contrast/overflow (found during screenshot audit):** `bg-slate-950/60` overrode the mobile drawer's solid background (dashboard text bled through nav labels), and the 3-role switcher overflowed the 375px top bar.

### Files Modified
- `Frontend_Website/src/components/AppShell.tsx` — moved Student "Subscription & Plans" to 2nd sidebar position; Crown icon + `Plans` badge on Student/Parent nav; header Plans button (`/student/subscription`, `/parent/billing`); sticky scrollable sidebar; opaque mobile drawer + dismissible backdrop; `<sm` portal switcher inside the drawer.
- `Frontend_Website/src/superadmin/components/SuperadminPanel.tsx` — added `Subscriptions & Plans` (`Crown`) to `GOVERNANCE_NAV_ITEMS`.
- `Frontend_Website/src/pages/student/StudentDashboard.tsx` — added lavender-purple Subscription & Plans card with live plan badge and `View Plans & Upgrade` / `Manage Subscription` link.
- `Frontend_Website/src/pages/student/StudentRevisionAndTools.tsx`, `Frontend_Website/src/pages/student/StudentPyqAndNcert.tsx` — added `View Subscription & Plans →` links inside Premium lock notices.
- `Frontend_Website/src/main.tsx` — bundle marker `per-tab-auth-v5 (all-roles subscriptions)`.
- `Frontend_Website/test/subscriptions.test.mjs` — contract assertions for sidebar scroll/sticky classes, SuperAdmin governance tab, and Student Dashboard link.
- `scripts/e2e_subscription_flow.mjs` — real link-click navigation checks + 7 PNG screenshots.

### Routes Verified (by clicking UI links in headless Chromium, not just URL loads)
| Portal | Route | Entry points clicked | Screenshot |
|---|---|---|---|
| Student (Free, desktop) | `/student/subscription` | Student Dashboard `View Plans & Upgrade` card button | `artifacts/qa/screenshots/01_student_dashboard_plans_card.png`, `02_student_subscription_free.png` |
| Student (mobile 375×812) | `/student/subscription` | Hamburger → drawer `Subscription & Plans` | `artifacts/qa/screenshots/03_mobile_student_drawer.png`, `04_mobile_student_subscription.png` |
| Student (Premium, desktop) | `/student/subscription` | Upgrade → Razorpay widget → server HMAC `/verify` | `artifacts/qa/screenshots/05_student_subscription_premium.png` |
| Parent (Free, desktop) | `/parent/billing` | Sidebar `Subscription & Plans` (also Parent Portal tab + header Plans) | `artifacts/qa/screenshots/06_parent_subscription.png` |
| SuperAdmin (desktop) | `/superadmin/subscriptions` | Core Governance `Subscriptions & Plans` tab (also left sidebar) | `artifacts/qa/screenshots/07_superadmin_subscriptions.png` |

### Verification Results (2026-12-15)
- **Frontend unit/contract:** `npm test` — **101 passed, 0 failed**.
- **Frontend build:** `npm run build` (`tsc -b && vite build`) — **pass** (max chunk 352.13 kB, 0 warnings).
- **Subscription E2E (isolated FastAPI + Vite + Chromium):** `node scripts/e2e_subscription_flow.mjs` — **19 passed, 0 failed** (79.2s), zero uncaught browser exceptions.
- **Full browser regression + a11y E2E:** `FRONTEND_PORT=3002 BACKEND_PORT=8016 node scripts/e2e_browser_check.mjs` — **37 passed, 0 failed** (126.6s).
- **Live local servers (`http://localhost:3000` + `:8000`):** bundle marker `per-tab-auth-v5` served; all three routes return HTTP 200; `/ready` 200; unauthenticated `/api/superadmin/subscriptions` → 401.
- **Payment integrity:** Premium still activates only after backend HMAC-SHA256 verification; live Razorpay checkout remains blocked on real `rzp_test_...` keys in `Backend/.env`. Changes are uncommitted and not pushed/deployed.
