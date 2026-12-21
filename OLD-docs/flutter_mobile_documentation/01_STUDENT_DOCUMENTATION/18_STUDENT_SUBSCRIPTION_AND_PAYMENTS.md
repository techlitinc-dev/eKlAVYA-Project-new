# Student Module — Subscription & Payments (Plans, Razorpay Checkout, Entitlements & Billing History)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Subscription & Payments (Plan Comparison, Razorpay Order/Checkout/Verify, Entitlements, Reconciliation, History & Cancellation) |
| **Persona** | Student (manages own subscription in backend; **currently unreachable in Flutter UI**); Parent (manages own subscription, which also unlocks Premium for linked children); SuperAdmin (plan catalog & grant/revoke — covered in `ADM-07`/`ADM-08`) |
| **Module ID** | `STU-18` |
| **Priority** | **P0** (Student has **no route or navigation** to `SubscriptionPage` in Flutter `STU18-GAP-01`; Flutter **drops `key_id`** so Razorpay checkout fails without `--dart-define` `STU18-GAP-02`; **no reconcile/status/history/cancel** in Flutter `STU18-GAP-03`; backend **cancel semantics contradict docs** `STU18-GAP-04`; invalid signature marks others' orders `failed` before ownership check `STU18-GAP-05`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-16` / `STU-17` / `STU-12` / `STU-07` (Premium-gated features that link here on `403`), `PAR-14` / `PAR-15` (Parent billing & payment history), `ADM-07` / `ADM-08` (SuperAdmin plan management & grant/revoke), Phase 5 Shared Modules (`PAYMENT_INTEGRATION.md`, `SUBSCRIPTION_AND_ENTITLEMENTS.md`) |
| **Current implementation status** | **Backend:** Full order → signature verify → provider capture check → idempotent activation, signed webhook, reconcile, status, history & period-end cancel implemented, but **cancel leaves `status="active"` & skips history** (`STU18-GAP-04`), **invalid signature marks `failed` before ownership check** (`STU18-GAP-05`), **renewals discard remaining days** (`STU18-GAP-06`), **`payment.failed` webhooks ignored** (`STU18-GAP-07`), and **plan IDs hardcoded** (`STU18-GAP-09`) · **Web:** `SubscriptionPlansPanel.tsx` fully wired (plans + status + history + checkout with `key_id` + reconcile + cancel) · **Flutter:** **Broken / Partially implemented** (`SubscriptionPage` exists **only at `/parent/subscription`** — **no `/child/subscription` route or Student menu entry**; **`PaymentOrderDto` drops `key_id`**; **only 3 of 8 payment endpoints implemented**; **`order_id` lost on verify failure**; **always labels Free as Current Plan**; **ignores discounts**; **misleading demo/unlimited copy**) |
| **Source files analysed** | `Backend/routers/{payment_router,hermes_router}.py`, `Backend/models/payment_models.py`, `Backend/services/{payment_service,subscription_service,razorpay_client,feature_gating_service}.py`, `Backend/data/subscription_plans.json`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, `Android_App/lib/features/payment/{data/datasources/{payment_remote_data_source,razorpay_gateway}.dart,data/dtos/payment_dtos.dart,data/repositories/payment_repository_impl.dart,presentation/controllers/payment_controller.dart,presentation/pages/subscription_page.dart}`, `Android_App/lib/features/child/presentation/pages/child_shell_page.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Lets any registered Student or Parent view Free vs. Premium plans, purchase Premium securely via Razorpay, see current plan status and expiry, review payment transactions, recover interrupted payments, and cancel renewal.
- **How entitlements propagate (`feature_gating_service.py:117-147`):**
  - A student gets Premium if **either** their **own** `subscriptions/{student_id}` is active and non-Free (`source: "student"`), **or** their linked parent's `subscriptions/{parent_id}` is active and non-Free (`source: "parent"`).
  - Expired, cancelled-at-period-end-past-expiry, revoked, or unknown subscriptions fall back to **Free** (fails closed).
- **Plans (`Backend/data/subscription_plans.json`, prices in **paise**):**

| Plan ID | Price | Duration | Key entitlements |
|---|---|---|---|
| `free` | `0` (₹0) | `365` (rolling placeholder) | `hermes_chat_daily_cap: 5`; `hermes_daily_summary`, `hermes_score_prediction`, `hermes_weekly_report`, `hermes_monthly_report`, `ai_similar_questions`, `ai_rank_prediction` = **`false`** |
| `premium_monthly` | `99900` (₹999) | `30` days | `hermes_chat_daily_cap: 50`; daily summary, score prediction, weekly report, similar questions, rank prediction = **`true`**; `hermes_monthly_report: false` |
| `premium_yearly` | `999900` (₹9,999) | `365` days | All Monthly entitlements **`true`**, including `hermes_monthly_report: true` |

  *(Note: `subscription_plans.json:88` says "Save ₹2,889" — actual savings vs. 12 monthly payments is `12 × 999 − 9999 = ₹1,989`, `STU18-GAP-09`.)*
- **Expected outcome:** Every authenticated Student and Parent can open Subscription & Plans in Flutter, complete a real Razorpay checkout using the order's `key_id`, never lose track of a paid order (reconcile instead of double-paying), and see accurate plan/expiry/history state.

---

## C. Existing Application Analysis

### C.1 Backend Payment & Subscription Surface (`Backend/routers/payment_router.py`)
- **Payer scoping (`_resolve_payer_scope`, `lines 82-101`):**
  - `parent` → own `parent_id`; `student` → own `student_id`/`child_id`.
  - Any `requested_id` that differs from the caller's own UID → **`403 "You can only manage your own subscription"`**.
  - **SuperAdmin** (and any other role) → **`403 "Only student or parent accounts can manage subscriptions"`** on all `/api/payment/*` user endpoints (admin operations live under `/api/superadmin/*`).
- **Endpoints:**
  1. `GET /api/payment/plans` (**public**, no auth) → active plans from `subscription_plans.json` + Firestore `plan_overrides` (`price`, `discount_percentage`, `is_active`).
  2. `POST /api/payment/create-order` (`201`) → validates account exists (`parents` or `children`), plan exists & `is_active`, `price > 0`; creates Razorpay order with `notes = {parent_id, account_id, payer_role, plan_id, plan_name}`; records `transactions/{txn_<hex16>}` (`status: "pending"`); returns `OrderResponse` **including public `key_id`**.
  3. `POST /api/payment/verify` (`200`) → `payment_service.verify_and_activate`:
     - Verifies Razorpay signature (`order_id|payment_id` HMAC-SHA256 with `RAZORPAY_KEY_SECRET`).
     - **Confirmed P2 (`STU18-GAP-05`):** On invalid signature, calls `handle_payment_failure(order_id)` (`payment_service.py:327-330`) **before** verifying `expected_parent_id` (`lines 352-357`) — marking the order's transaction `failed` even if the caller doesn't own it.
     - Fetches order & payment from Razorpay; enforces `expected_parent_id == notes.parent_id`, `payment.status == "captured"`, `payment.captured == True`, `payment.order_id == order_id`, matching amount & currency, and `order.amount == plan.get_discounted_price()`.
     - Calls `activate_subscription` and marks transaction `completed`.
  4. `GET /api/payment/subscription/{parent_id}` → `SubscriptionStatusResponse` (`is_active`, `plan_id`, `plan_name`, `days_remaining`, `expires_at`, `features`, `status`, `cancel_at_period_end`, `amount_paid`). Auto-marks expired active docs as `expired`. No doc → `status: "free"`, `is_active: true`, `expires_at: now + 365d`.
  5. `GET /api/payment/transactions/{parent_id}` → `List[TransactionRecord]` (newest first).
  6. `POST /api/payment/cancel/{parent_id}` → `subscription_service.cancel_subscription`:
     - **Confirmed P1 (`STU18-GAP-04`):** Sets `auto_renew = False` and `cancel_at_period_end = True` **but leaves `status = "active"`** until `end_date` (access continues until period end), and **does not update `subscriptions/{uid}/history/{subscription_id}`**. Router docstring (`payment_router.py:680-699`) falsely claims `status` becomes `"cancelled"` immediately. Also `auto_renew` is always `False` on activation (`subscription_service.py:287`) — there is no recurring Razorpay Subscription, only one-time Orders.
  7. `POST /api/payment/webhook` (GAP-052) → HMAC-SHA256 `X-Razorpay-Signature` over raw body with `RAZORPAY_WEBHOOK_SECRET` (`503` if unset, `400` if invalid); dedupes via `webhook_events/{event_id}`; on `payment.captured` / `order.paid` verifies provider order/payment/amount/currency/plan price and activates idempotently.
     - **Confirmed P2 (`STU18-GAP-07`):** `payment.failed` and refund events fall into `ignored:{event_type}` (`line 909`), leaving failed orders `pending` forever; ledger check-then-set (`lines 835, 911`) is non-transactional.
  8. `POST /api/payment/reconcile/{order_id}` (GAP-052) → fetches provider order, checks `notes.parent_id == caller_uid`, checks amount, finds a `captured` payment in `fetch_order_payments`, and activates idempotently; returns `{reconciled: false}` if not yet captured.
- **Activation & renewal (`subscription_service.py:204-315`):**
  - Idempotency checks `payment_id` on current doc, same `order_id` (upgrades `order_` placeholder to `pay_`), and historical `payment_id` in `subscriptions/{uid}/history`.
  - **Confirmed P2 (`STU18-GAP-06`):** Always sets `start_date = now`, `end_date = now + duration_days` — **remaining days on an existing active plan are discarded** when upgrading or renewing early; read-then-set is not transactional.
- **Hardcoded plan IDs (`payment_models.py:229-245`):** `CreateOrderRequest` only accepts `premium_monthly`, `premium_yearly`, `basic_monthly`, `basic_yearly`. `basic_*` don't exist in `subscription_plans.json` (`PlanNotFoundError`), and any new SuperAdmin plan ID is rejected with `422` (`STU18-GAP-09`).

### C.2 Existing Flutter Implementation (`Android_App/lib/features/payment/`)
- **Routing & navigation (`STU18-GAP-01`):**
  - `SubscriptionPage` is registered **only** at `/parent/subscription` (`app_router.dart:304-308`, `routes.dart:110`).
  - **No `/child/subscription` route exists**, and `kChildMoreDestinations` (`child_shell_page.dart:19-25`) has **no Subscription entry** — students cannot reach the plans page at all.
- **Data source (`payment_remote_data_source.dart`):** Implements **only 3 of 8** endpoints: `getPlans`, `createOrder`, `verifyPayment`. Missing `getSubscriptionStatus`, `getTransactions`, `cancelSubscription`, `reconcileOrder`, and `getEntitlements` (`STU18-GAP-03`).
- **Checkout pipeline (`payment_controller.dart:86-157`, `razorpay_gateway.dart`):**
  - **Confirmed P1 (`STU18-GAP-02`):** `PaymentOrderDto` (`payment_dtos.dart:59-82`) **drops `key_id`** from `OrderResponse`. `upgrade()` calls `_razorpay.checkout(...)` without `keyId`, so `RazorpayGatewayImpl` (`razorpay_gateway.dart:65-70`) falls back to `String.fromEnvironment('RAZORPAY_KEY_ID')` — empty unless compiled with `--dart-define` → **checkout always fails immediately** with *"Razorpay public key is not configured for this build."*
  - **Confirmed P1 (`STU18-GAP-03`):** On verify failure or 5-minute checkout timeout, `order_id` is discarded from state and no `Reconcile` button is shown, despite the timeout message telling the user to reconcile.
  - **Confirmed P2 (`STU18-GAP-08`):**
    - Success copy says *"Enjoy unlimited Hermes turns"* — actual Premium cap is **50/day**.
    - Any `RazorpayFailure` appends *"In local demo mode the Razorpay checkout cannot complete — the demo account already carries Premium."* — misleading in production (e.g., real card declines).
    - No global in-flight guard (`checkoutPlanId != null` doesn't stop starting checkout on the other plan).
- **UI (`subscription_page.dart`):**
  - Always renders disabled `'Current Free Plan'` on the Free card and enabled `'Upgrade via Razorpay'` on paid cards — even for active Premium users (`STU18-GAP-03`).
  - Ignores `plan.discountPercentage` when displaying price (`plan.priceInr`, line 149) while backend charges discounted price (`STU18-GAP-08`).
  - Truncates `plan.features.take(6)` with no "Show all" (line 175).
  - No current-plan banner, expiry date, payment history, cancel button, or parent-plan inheritance notice.

### C.3 Web Reference (`SubscriptionPlansPanel.tsx`)
- Loads `/plans`, `/subscription/{accountId}`, and `/transactions/{accountId}` in parallel; opens Razorpay Checkout with `key: order.key_id`; verifies via `/verify` (`razorpay_signature` alias); stores `pendingOrderId` for `/reconcile/{orderId}`; supports `/cancel/{accountId}` and transaction history table. This is the parity target for Flutter.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| View Plans & Pricing | Public catalog of Free, Premium Monthly & Yearly with features & discounts | Open `Subscription & Plans` | Shows all active plans, discounted prices, full feature list | Backend & Web complete; **Student Flutter unreachable** | `GET /api/payment/plans` | Public | No `/child/subscription` route or Student menu entry (`STU18-GAP-01`); discount ignored in UI (`STU18-GAP-08`); features truncated at 6 (`STU18-GAP-08`) |
| Current Subscription Status | Show active plan, expiry date, days remaining, auto-renew/cancel state, inherited parent plan | View top status card on Plans page | Reflects real subscription or Free fallback; Premium users see "Current Plan" | Backend & Web complete; **Flutter missing** | `GET /api/payment/subscription/{uid}`, `GET /api/hermes/entitlements` | Own account only (Parent/Student); SuperAdmin `403` | Flutter never calls status/entitlements; Premium users still see Upgrade buttons & "Current Free Plan" (`STU18-GAP-03`) |
| Create Razorpay Order | Backend creates order with server-side price & payer notes | Tap `Upgrade` on Monthly/Yearly | `201 OrderResponse` with `order_id`, `amount`, `currency`, `key_id` | Backend ready; **Flutter drops `key_id`** | `POST /api/payment/create-order` | Own Student/Parent JWT | Flutter `PaymentOrderDto` omits `key_id` (`STU18-GAP-02`); hardcoded plan validator (`STU18-GAP-09`) |
| Native Razorpay Checkout | Open Razorpay sheet with order's public `key_id`, amount & order_id | Complete UPI/card/netbanking in sheet | Returns `payment_id`, `order_id`, `signature`; cancel/timeout handled | **Broken in default Flutter builds (P1)** | `razorpay_flutter` + `key_id` | Client public key only (never secret) | Fails immediately without `--dart-define=RAZORPAY_KEY_ID` (`STU18-GAP-02`); misleading demo-mode error copy (`STU18-GAP-08`) |
| Server-Side Payment Verification | Verify HMAC signature + provider capture + amount before activating Premium | Automatic after checkout success | Premium activated **only** after backend verification; tampered signatures rejected (`400`) | Backend complete; Flutter basic call works | `POST /api/payment/verify` | Own account only | Invalid signature marks tx `failed` before ownership check (`STU18-GAP-05`); Flutter loses `order_id` on failure (`STU18-GAP-03`) |
| Webhook Activation | Backup activation when app closes before callback | Razorpay → `POST /api/payment/webhook` | Signed, deduplicated, amount-verified activation | Mostly complete | `RAZORPAY_WEBHOOK_SECRET`, `webhook_events` | Provider HMAC | `payment.failed` ignored (`STU18-GAP-07`); non-atomic dedupe (`STU18-GAP-07`) |
| Payment Reconciliation | Recover captured payment when callback/verify was interrupted | Tap `Retry verification / Reconcile` on pending order | Fetches provider order payments & activates without re-paying | Backend & Web complete; **Flutter missing** | `POST /api/payment/reconcile/{order_id}` | Order owner only | Not implemented in Flutter; `order_id` discarded (`STU18-GAP-03`) |
| Transaction History | List past orders/payments with status, amount, date & plan | Scroll `Payment History` section | Shows `pending` / `completed` / `failed` / `refunded` records newest-first | Backend & Web complete; **Flutter missing** | `GET /api/payment/transactions/{uid}` | Own account only | Missing in Flutter (`STU18-GAP-03`); `payment.failed` stays `pending` (`STU18-GAP-07`) |
| Cancel Subscription | Stop renewal while keeping access until `end_date` | Tap `Cancel Subscription` → confirm | Sets `cancel_at_period_end=true`, `auto_renew=false`; access until expiry; history updated | **Backend doc/state mismatch (P1)** | `POST /api/payment/cancel/{uid}` | Own account only | Leaves `status="active"` & skips history subcollection (`STU18-GAP-04`); missing in Flutter (`STU18-GAP-03`) |
| Renewal / Upgrade Stacking | Extend expiry when renewing before current plan ends | Purchase while already Premium | Adds new duration on top of remaining time (or clearly discloses reset) | **Partially implemented (P2)** | `activate_subscription` | Own account | Remaining days overwritten (`start_date = now`) (`STU18-GAP-06`) |
| Entitlement Enforcement | Gate Premium APIs by resolved student/parent plan | Use Hermes, Similar Qs, Rank Predictor, Briefings | Free `403`; active Premium (own or parent's) `200` | Fully implemented (backend) | `FeatureGatingService` (`STU-16`, `STU-17`) | Server-side | Never grant Premium from frontend state alone |

---

## E. Screen-by-Screen Documentation

### E.1 `SubscriptionPage` (Register at `/child/subscription` AND `/parent/subscription`)
1. **Screen name & purpose:** `SubscriptionPage` — plan comparison, current subscription status, Razorpay checkout, payment history, and subscription management for the logged-in Student or Parent.
2. **Entry point:**
   - **Student:** `ChildShellPage` → `More` → **`Subscription & Plans`** (add to `kChildMoreDestinations`), Dashboard Premium card (`STU-02`), and every `403` Premium paywall (`STU-07`, `STU-12`, `STU-16`, `STU-17`).
   - **Parent:** Parent Dashboard → `Subscription & Plans` (`/parent/subscription`).
   - Deep link: `/child/subscription?highlight=premium_yearly` or `/parent/subscription`.
3. **Navigation destinations:**
   - Razorpay native sheet (modal overlay).
   - `Manage Child's Plan` (for parents) → child overview; back → dashboard.
4. **UI layout (Light Lavender Luxury):**
   - **Current Plan status card (frosted white glass with lavender gradient border):**
     - Plan name (`Free Plan` / `Premium Monthly` / `Premium Yearly`) + `Active` / `Expired` / `Cancel at period end` pill.
     - If inherited from parent (`entitlements.source == "parent"`): *"Premium unlocked via your parent's subscription (expires {date})."* — hide student's own Buy/Cancel buttons for the inherited plan, while still allowing the student to view plans.
     - `Days remaining: N` + `Expires on: DD MMM YYYY` (for Free: *"Free forever — no expiry"*, not a fake 365-day countdown).
     - Actions: `Manage Subscription` / `Cancel Renewal` (if active paid & `!cancel_at_period_end`), `Retry Pending Payment` (if a `pending` transaction exists).
   - **Billing cycle / comparison cards:**
     - `Free Plan` (₹0) — button: `Current Plan` (disabled if active) or `Downgrade` info (contact support / let expire).
     - `Premium Monthly` (₹999 / 30 days).
     - `Premium Yearly` (₹9,999 / 365 days, `BEST VALUE` glowing lavender pill, strike-through original price + discounted price when `discountPercentage > 0`).
     - Buttons: `Current Plan` (disabled, check icon) when this plan is active; `Renew / Extend` when active paid plan is near expiry; `Upgrade via Razorpay` otherwise.
   - **Feature comparison table** (Free vs. Premium): Diagnostic tests, Practice questions, Hermes turns/day (`5` vs `50`), Daily Parent Briefings, Weekly & Monthly Reports, AI Score Prediction, Similar Questions, Rank Predictor. Expandable full feature list per card (not truncated at 6).
   - **Payment History section** (collapsible / bottom sheet): list of `TransactionRecord` tiles (`plan_id`, `₹amount`, date, status pill `Completed`/`Pending`/`Failed`, `order_id` copyable for support, `Reconcile` button on `pending`).
5. **Header & app bar:** `AppBar(title: Text('Subscription & Plans'))`.
6. **Buttons & actions:**
   - `Upgrade via Razorpay`: disabled globally while `checkoutPlanId != null` (prevents concurrent checkouts on two plans).
   - `Reconcile`: calls `POST /api/payment/reconcile/{orderId}` for the stored/pending `order_id`.
   - `Cancel Renewal`: confirmation dialog (*"You'll keep Premium until {end_date}. No further charges apply."*) → `POST /api/payment/cancel/{uid}`.
7. **Forms & validation:** No manual amount input — amount always comes from backend `OrderResponse` (never trust client `amount_inr`).
8. **Loading state:** Skeleton cards for plans + status; per-card `Processing…` spinner during order creation / checkout / verification.
9. **Empty state:** Payment history empty → *"No payments yet. Your Free plan is active."*
10. **Error state:**
    - Plans load failure → `ErrorState('Could not load plans', onRetry)`.
    - Checkout failure → honest message from Razorpay (`Checkout failed: <reason>`) **without** the hardcoded "local demo mode" text; keep `order_id` and show `Retry Verification / Reconcile`.
    - Verify failure after payment → *"Payment received (order `{order_id}`). Tap Reconcile to activate your subscription — you will not be charged again."* + `Reconcile` button.
    - `503` (Razorpay not configured) → *"Payments are temporarily unavailable. Please try again later."*
11. **Success state:** After `/verify` (or `/reconcile`) returns `200`: invalidate `entitlementsProvider` + `subscriptionStatusProvider` + `transactionsProvider`; show *"Premium activated! Enjoy 50 Hermes turns/day, AI reports, and Rank Predictor."*
12. **Responsive behaviour:**
    - Phone: stacked status card → plan cards → feature comparison → payment history.
    - Tablet (≥900 dp): 3 plan cards side-by-side; two-column bottom section (feature matrix | payment history).
13. **Accessibility requirements:** Prices announced in rupees (`"999 rupees per 30 days"`); `BEST VALUE` not conveyed by color alone; ≥48 dp buttons; status changes announced via live region.
14. **API calls triggered:**
    - `GET /api/payment/plans` (public).
    - `GET /api/payment/subscription/{uid}` and `GET /api/payment/transactions/{uid}` (authenticated own UID).
    - `GET /api/hermes/entitlements` (effective student entitlement incl. parent source).
    - `POST /api/payment/create-order` → `razorpay_flutter.open` → `POST /api/payment/verify`.
    - `POST /api/payment/reconcile/{order_id}`; `POST /api/payment/cancel/{uid}`.
15. **Data displayed:** `PaymentPlanDto` (+`discountedPricePaise`), `SubscriptionStatusDto`, `EntitlementsDto` (`plan`, `plan_id`, `source`), `TransactionDto`, `PaymentOrderDto` (**including `keyId`**).
16. **Permission requirements:** Student or Parent JWT; users can only view/mutate their **own** subscription (`_resolve_payer_scope`); never expose `RAZORPAY_KEY_SECRET` in Flutter.

### E.2 Checkout & Recovery State Machine

```mermaid
stateDiagram-v2
    [*] --> LoadingPlans
    LoadingPlans --> PlansReady: GET /plans + /subscription/{uid} + /transactions/{uid}
    PlansReady --> CreatingOrder: Tap "Upgrade" (paid plan, no checkout in flight)
    CreatingOrder --> CheckoutOpen: 201 { order_id, amount, key_id } [FIX STU18-GAP-02]
    CreatingOrder --> PlansReady: 400 / 503 error banner
    CheckoutOpen --> Verifying: RazorpaySuccess(payment_id, order_id, signature)
    CheckoutOpen --> PendingRecovery: Dismissed / timeout / network drop (retain order_id!) [FIX STU18-GAP-03]
    CheckoutOpen --> PlansReady: User cancelled / card declined (honest error, NO "demo mode" text)
    Verifying --> PremiumActive: POST /verify 200 -> invalidate entitlements & status
    Verifying --> PendingRecovery: Verify network/5xx failure (retain order_id)
    PendingRecovery --> Reconciling: Tap "Retry Verification / Reconcile"
    Reconciling --> PremiumActive: POST /reconcile/{order_id} -> reconciled=true
    PendingRecovery --> PendingRecovery: reconciled=false ("Not captured yet — try again shortly")
    PremiumActive --> PlansReady: Cancel renewal -> cancel_at_period_end=true (access until end_date)
```

### E.3 End-to-End Payment Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant U as Student / Parent (Flutter)
    participant UI as SubscriptionPage
    participant API as FastAPI /api/payment
    participant RZ as Razorpay (Orders & Payments)
    participant FS as Firestore

    U->>UI: Open Subscription & Plans
    UI->>API: GET /plans (public) + GET /subscription/{uid} + GET /transactions/{uid}
    API->>FS: subscriptions/{uid} (+ plan_overrides)
    API-->>UI: Plans + current status (Free / Premium / cancel_at_period_end)
    U->>UI: Tap "Upgrade via Razorpay" on Premium Yearly
    UI->>API: POST /create-order { plan_id: "premium_yearly" } (JWT)
    API->>API: _resolve_payer_scope(jwt) == uid
    API->>RZ: order.create(amount=999900, currency="INR", notes={parent_id: uid, payer_role, plan_id})
    RZ-->>API: { id: "order_...", amount, key_id env }
    API->>FS: transactions/{txn_id} (status="pending")
    API-->>UI: 201 { order_id, amount, currency, receipt, key_id } [DTO must keep key_id!]
    UI->>RZ: Razorpay.open(key: order.key_id, order_id, amount) [FIX STU18-GAP-02]
    alt Payment success
        RZ-->>UI: { razorpay_payment_id, razorpay_order_id, razorpay_signature }
        UI->>API: POST /verify { order_id, payment_id, signature }
        API->>API: Verify HMAC signature [FIX STU18-GAP-05: check ownership BEFORE marking failed]
        API->>RZ: fetch_order + fetch_payment (must be captured, amount & order match)
        API->>FS: subscriptions/{uid} (idempotent) + history + tx=completed
        API-->>UI: 200 SubscriptionDetails -> invalidate entitlementsProvider
    else App killed / callback lost after capture
        Note over UI,API: Pending order retained in UI / local state [FIX STU18-GAP-03]
        U->>UI: Tap "Retry Verification / Reconcile"
        UI->>API: POST /reconcile/{order_id}
        API->>RZ: fetch_order (check notes.parent_id == uid) + order.payments
        RZ-->>API: Captured payment found
        API->>FS: activate_subscription (idempotent by payment_id)
        API-->>UI: 200 { reconciled: true } -> Premium active
    else Webhook (server-to-server backup)
        RZ->>API: POST /webhook (X-Razorpay-Signature)
        API->>API: HMAC verify + webhook_events dedupe + amount/plan check
        API->>FS: activate_subscription (idempotent)
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/payment/plans` | **Public** (no auth) | — | `200` → `List[SubscriptionPlan]` (active only; `price` in paise; `discount_percentage?`) | `500` | `SubscriptionPage` | Retryable `ErrorState` |
| `POST` | `/api/payment/create-order` | **Student or Parent JWT** (own account only; SuperAdmin `403`) | `{ plan_id*: "premium_monthly"\|"premium_yearly" (validator also lists nonexistent basic_*, rejects free), parent_id?, apply_discount=false, amount_inr? (ignored) }` | `201` → `OrderResponse { order_id, key_id, amount, currency, receipt, created_at, status }` | `401`, `403`, `400` (account/plan invalid or inactive), `422`, `500` (incl. Razorpay unconfigured) | `SubscriptionPage` | Show error; do not open checkout without `key_id` |
| `POST` | `/api/payment/verify` | **Student or Parent JWT** (order owner only) | `{ order_id*, payment_id*, signature* }` (alias `razorpay_signature` accepted) | `200` → `SubscriptionDetails` | `400` (bad signature / not captured / amount mismatch), `401`, `403`/`500` (wrong owner), `422`, `500` | `SubscriptionPage` | Retain `order_id`; offer Reconcile / support |
| `GET` | `/api/payment/subscription/{parent_id}` | **Student or Parent JWT** (`parent_id` path param must equal caller UID) | Path: `parent_id` (accepts student UID too) | `200` → `SubscriptionStatusResponse` | `401`, `403`, `500` | Status card | Fallback error banner; never assume Premium |
| `GET` | `/api/payment/transactions/{parent_id}` | **Student or Parent JWT** (own UID only) | Path: `parent_id` | `200` → `List[TransactionRecord]` (newest first) | `401`, `403`, `500` | Payment History | Retryable error |
| `POST` | `/api/payment/cancel/{parent_id}` | **Student or Parent JWT** (own UID only) | Path: `parent_id` | `200` → `SubscriptionDetails` (`cancel_at_period_end: true`, `auto_renew: false`, `status: "active"` until `end_date`) | `401`, `403`, `404` (no subscription), `409` (no active subscription), `500` | `Manage Subscription` | Show error; refresh status |
| `POST` | `/api/payment/reconcile/{order_id}` | **Student or Parent JWT** (order owner only) | Path: `order_id` | `200` → `{ status: true, reconciled: bool, order_status, subscription_id?, message? }` | `400` (amount mismatch), `401`, `403` (not owner), `422`, `502` (provider unreachable), `503` (unconfigured) | Pending payment banner | If `reconciled=false`, advise retry shortly |
| `POST` | `/api/payment/webhook` | **Razorpay HMAC** (`X-Razorpay-Signature`, no JWT) | Raw JSON body (`payment.captured`, `order.paid`, others ignored) | `200` → `{ status: true, duplicate: bool, event_id, outcome? }` | `400` (bad signature / amount / currency / malformed), `409` (not captured), `422` (missing metadata), `503` (webhook secret unset) | Server-to-server | Razorpay retries non-2xx |
| `GET` | `/api/hermes/entitlements` | Student self / owning Parent JWT | — | `200` → `{ hermes_chat_daily_cap, hermes_daily_summary, ..., plan, plan_id, source: "student"\|"parent"\|"free" }` | `401`, `403`, `404` | Status card & feature gates | Fail closed to Free in UI |

### Actual JSON Examples

**`POST /api/payment/create-order` → `201 Created` (`payment_models.py:257-311`):**
```json
{
  "order_id": "order_PQx7mN2vB8kL4p",
  "key_id": "rzp_test_1a2b3c4d5e6f",
  "amount": 999900,
  "currency": "INR",
  "receipt": "rcpt_20261215_114500_A7K9M",
  "created_at": "2026-12-15T11:45:00Z",
  "status": "created"
}
```

**`GET /api/payment/subscription/{uid}` → `200 OK` (`payment_models.py:696-769`):**
```json
{
  "is_active": true,
  "plan_name": "Premium Yearly",
  "plan_id": "premium_yearly",
  "days_remaining": 342,
  "expires_at": "2027-11-22T11:45:10Z",
  "features": ["All Premium Monthly features", "Priority support", "Early access to new features"],
  "auto_renew": false,
  "status": "active",
  "cancel_at_period_end": false,
  "amount_paid": 999900
}
```

**`GET /api/payment/transactions/{uid}` → `200 OK` (`payment_models.py:573-655`):**
```json
[
  {
    "transaction_id": "txn_9a8b7c6d5e4f3a2b",
    "parent_id": "child_123",
    "order_id": "order_PQx7mN2vB8kL4p",
    "payment_id": "pay_PQx7zY1wV6tR2s",
    "amount": 999900,
    "currency": "INR",
    "status": "completed",
    "plan_id": "premium_yearly",
    "error_message": null,
    "created_at": "2026-12-15T11:45:00Z",
    "completed_at": "2026-12-15T11:46:12Z"
  }
]
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK access; Flutter never reads `subscriptions` or `transactions` from Firestore directly.
- **Collections:**

| Collection | Document ID | Fields | Ownership & relationships | Known issues |
|---|---|---|---|---|
| `subscriptions` | `{account_id}` (`parent_id` or `student_id`) | `subscription_id`, `parent_id` (account UID), `plan_id`, `plan_name`, `status` (`active`\|`expired`\|`cancelled`\|`pending`), `start_date`, `end_date`, `auto_renew` (always `false`), `cancel_at_period_end`, `payer_role`, `amount_paid`, `currency`, `payment_id`, `order_id` (extra field in dict), `created_at`, `updated_at` | Keyed by account UID; student's Premium also checks `children/{student_id}.parent_id` → `subscriptions/{parent_id}` | Renewal overwrites `start_date = now` (no day stacking, `STU18-GAP-06`); cancel leaves `status="active"` (`STU18-GAP-04`); non-transactional read-then-set |
| `subscriptions/{account_id}/history` | `{subscription_id}` | Same `SubscriptionDetails` snapshot | Immutable audit log per activation | Cancel does not update history doc (`STU18-GAP-04`) |
| `transactions` | `txn_<hex16>` | `transaction_id`, `parent_id` (account UID), `order_id`, `payment_id?`, `amount`, `currency`, `status` (`pending`\|`completed`\|`failed`\|`refunded`), `plan_id`, `error_message?`, `created_at`, `completed_at?`, `updated_at?` | `parent_id` → account UID; `order_id` → Razorpay order | Invalid signature marks `failed` before ownership check (`STU18-GAP-05`); `payment.failed` webhook ignored (`STU18-GAP-07`); mixes ISO strings (`created_at`) with Firestore Timestamps (`completed_at`/`updated_at`) (`STU18-GAP-09`) |
| `webhook_events` | `{event_id}` | `event_id`, `event_type`, `processed`, `outcome`, `received_at` | Razorpay webhook idempotency ledger | Check-then-set race (`STU18-GAP-07`) |
| `plan_overrides` | `{plan_id}` | `price?` (int paise), `discount_percentage?`, `is_active?` | SuperAdmin overrides on `subscription_plans.json` | Read on every request (fail-open to base JSON on Firestore error) |
| `children` / `parents` | `{account_id}` | Account profile | Existence validated on `create-order` (`_validate_account_exists`) | `_validate_parent_exists` hardcodes 3 demo IDs as valid (`payment_service.py:634`) |

- **Indexes:** `transactions` queries `.where("parent_id", "==", uid)` (single-field index, sorted in memory); `subscriptions/{uid}/history` orders by `created_at` (single-field); `history.where("payment_id", "==", pid)` (single-field). **No composite indexes required.**
- **Local device state (Flutter):** Currently none for payments. When implementing reconciliation, persist only the **last pending `order_id` + `plan_id`** (non-sensitive) in `SharedPreferences` keyed by UID so an app restart after payment can still offer `Reconcile`. **Never** store `RAZORPAY_KEY_SECRET` or card details.

---

## H. Flutter Implementation Specification (No Code)

- **Routing & navigation (`STU18-GAP-01`):**
  - Add `static const String childSubscription = '/child/subscription';` and `nameChildSubscription` in `routes.dart`.
  - Register `GoRoute(path: AppRoutes.childSubscription, builder: (_, __) => const SubscriptionPage())` in `app_router.dart` (inside the authenticated Student guard).
  - Add `(path: AppRoutes.childSubscription, label: 'Subscription & Plans', icon: Icons.workspace_premium_rounded)` to `kChildMoreDestinations` in `child_shell_page.dart`.
  - Verify all `403` paywalls (`STU-07`, `STU-12`, `STU-16`, `STU-17`) navigate to `AppRoutes.childSubscription` for students and `AppRoutes.parentSubscription` for parents.
- **Fix Razorpay `key_id` (`STU18-GAP-02`):**
  - Add `final String? keyId;` (`@JsonKey(name: 'key_id')` or manual `json['key_id']?.toString()`) to `PaymentOrderDto`.
  - Pass `keyId: data.keyId` in `PaymentController.upgrade` → `_razorpay.checkout(...)`. Keep the explicit failure if both `keyId` and `--dart-define` are absent (never fall back to a demo key).
- **Complete `PaymentRemoteDataSource` & repository (`STU18-GAP-03`):**
  - Add `getSubscriptionStatus(String uid)` (`GET /api/payment/subscription/{uid}` → `SubscriptionStatusDto`), `getTransactions(String uid)` (`GET /api/payment/transactions/{uid}` → `List<TransactionDto>`), `cancelSubscription(String uid)` (`POST /api/payment/cancel/{uid}`), `reconcileOrder(String orderId)` (`POST /api/payment/reconcile/{orderId}` → `ReconcileResultDto`), and `getEntitlements()` (`GET /api/hermes/entitlements`).
  - Use typed `SubscriptionDetailsDto` instead of raw `Map<String, dynamic>` for `verifyPayment`.
- **Fix `PaymentController` state machine (`STU18-GAP-03`, `STU18-GAP-08`):**
  - Load plans, current status, entitlements, and transactions on init.
  - Add a global `isCheckingOut => checkoutPlanId != null` guard so tapping one plan blocks starting another simultaneously.
  - Store `pendingOrderId` (in state + `SharedPreferences` keyed by UID) as soon as `createOrder` succeeds; clear it only after `verify` or `reconcile` succeeds.
  - Add `reconcilePendingOrder()` calling `/reconcile/{orderId}`; show a persistent *"Payment pending verification"* banner with `Reconcile` until resolved.
  - Fix copy: *"Premium activated! Enjoy 50 Hermes turns/day, AI reports, and Rank Predictor."* Remove the hardcoded *"In local demo mode…"* suffix from `RazorpayFailure`; surface the actual Razorpay error message.
  - Invalidate `entitlementsProvider` on successful verification/reconciliation so Premium features unlock immediately without re-login.
- **Fix `SubscriptionPage` UI (`STU18-GAP-03`, `STU18-GAP-08`):**
  - Add `CurrentPlanCard` (plan name, status pill, days remaining, expiry date, `source == "parent"` inheritance note, `Cancel Renewal` with confirmation dialog).
  - Compute display price using `discountPercentage` (`finalPrice = pricePaise - (pricePaise * discountPercentage ~/ 100)`), showing original price struck through when discounted.
  - Show `Current Plan` on the user's actual active plan (not hardcoded on Free); show `Renew / Extend` on active paid plans (with disclosure if backend doesn't stack days — see `STU18-GAP-06`).
  - Add `PaymentHistorySection` listing transactions with status pills and per-pending-order `Reconcile`.
  - Replace `plan.features.take(6)` with full list or an accessible `Show all features` expansion.
- **Backend fixes to coordinate (P1/P2 — do not silently expand Flutter scope):**
  - **Cancel semantics (`STU18-GAP-04`):** Align router docstring & response with period-end cancellation (`status` stays `active` with `cancel_at_period_end: true` until `end_date`), and update the `history` subcollection doc too. If immediate user cancellation is desired, add an explicit separate action.
  - **Ownership before failure mutation (`STU18-GAP-05`):** In `verify_and_activate`, fetch the order and verify `expected_parent_id` **before** calling `handle_payment_failure` on signature mismatch.
  - **Renewal stacking (`STU18-GAP-06`):** If `existing.status == ACTIVE` and `existing.end_date > now` and same plan, extend `end_date = existing.end_date + duration_days` (or explicitly disclose reset-on-upgrade in UI); wrap activation in a Firestore transaction.
  - **Webhook & plan IDs (`STU18-GAP-07`, `STU18-GAP-09`):** Handle `payment.failed` (mark transaction `failed` with `error_code`/`description`) and `refund.processed`; claim `webhook_events/{event_id}` atomically (`create()`); replace hardcoded `valid_plans` in `CreateOrderRequest` with a lookup against the active plan catalog; fix `"Save ₹2,889"` → `"Save ₹1,989"` in `subscription_plans.json`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P1/P2):** Check order ownership before `handle_payment_failure` in `verify_and_activate`; align `cancel_subscription` docs & update history subcollection; handle `payment.failed` webhook; remove hardcoded plan-ID list; fix yearly savings copy | Secure failure handling, consistent cancel contract, accurate transaction statuses (`STU18-GAP-04/05/07/09`) | `STU-01` |
| 2 | **Backend (P2):** Make `activate_subscription` transactional and stack remaining days on same-plan renewal (or define explicit upgrade proration/reset policy with owner) | No lost paid days on renewal; no activation race (`STU18-GAP-06`) | Step 1; owner decision on upgrade policy |
| 3 | **Flutter:** Add `/child/subscription` route + `nameChildSubscription` + Student `More` → `Subscription & Plans` entry; point all student `403` paywalls to it | Students can open Subscription & Plans from nav and every paywall (`STU18-GAP-01`) | `STU-01` |
| 4 | **Flutter:** Add `keyId` to `PaymentOrderDto` and pass it to `RazorpayGateway.checkout`; extend DTOs (`SubscriptionStatusDto`, `EntitlementsDto`, `TransactionDto`, `ReconcileResultDto`, typed `SubscriptionDetailsDto`) | Checkout opens in standard builds without `--dart-define`; full typed contracts (`STU18-GAP-02`) | Step 3 |
| 5 | **Flutter:** Implement `getSubscriptionStatus`, `getTransactions`, `cancelSubscription`, `reconcileOrder`, and `getEntitlements` in data source & repository | All 8 payment/entitlement operations available (`STU18-GAP-03`) | Step 4 |
| 6 | **Flutter:** Update `PaymentController` — load status/entitlements/history, global in-flight guard, persist `pendingOrderId` per UID, add `reconcilePendingOrder()`, fix "50 turns/day" & remove "demo mode" error suffix, invalidate `entitlementsProvider` on success | Reliable checkout + recovery without double payment; immediate Premium unlock (`STU18-GAP-03/08`) | Step 5 |
| 7 | **Flutter:** Rebuild `SubscriptionPage` — `CurrentPlanCard` (expiry, days left, parent-inherited note, Cancel Renewal dialog), accurate `Current Plan` / `Renew` buttons, discounted pricing, full feature comparison, `PaymentHistorySection` with per-order Reconcile | Complete billing UI matching web parity in Light Lavender Luxury theme (`STU18-GAP-03/08`) | Step 6 |
| 8 | **Theme, responsive & a11y:** 3-column plan grid on tablet, stacked cards on phone, semantic price announcements, ≥48 dp targets, live-region payment status updates | Consistent, accessible billing experience | Phase 5 theme |
| 9 | **Execute full test matrix (§J)** using Razorpay **test mode** + isolated test accounts + separate test Firestore project (never live charges) | All §J criteria pass | Steps 1–8 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student opens `More` → `Subscription & Plans` and deep-links `/child/subscription` | **Navigation (P1)** | Route resolves to `SubscriptionPage` (no 404/error builder); plans load (`STU18-GAP-01`) |
| Free student hits `403` on Rank Predictor / Similar Questions / Hermes cap | **Cross-module paywall** | `Upgrade` navigates to `/child/subscription` |
| Standard Flutter build (no `--dart-define`) creates order & opens Razorpay | **Checkout (P1)** | `PaymentOrderDto.keyId` populated from backend; Razorpay sheet opens with matching `rzp_test_*` key (`STU18-GAP-02`) |
| Premium student opens `Subscription & Plans` | **Status UI** | Active plan card shows `Premium`, days remaining & expiry; active plan button says `Current Plan` (Free card does **not** say Current Plan) (`STU18-GAP-03`) |
| Student whose parent has active Premium opens Plans page | **Inherited entitlement** | Shows *"Premium unlocked via parent's subscription"*; Premium features work; cancel button for parent's plan hidden from student |
| Complete Razorpay **test-mode** payment (UPI/card success) | **Positive E2E** | `/verify` returns `200`; `subscriptions/{uid}` & `history` written; transaction `completed`; `entitlementsProvider` invalidated; Hermes cap becomes `50` immediately |
| Tamper `signature` in `/verify` | **Security** | `400`; Premium **not** activated; `SECURITY INCIDENT` logged |
| User B submits invalid signature for User A's `order_id` | **Security (P2)** | Rejected as not owned (`403`/`500`) **without** marking User A's transaction `failed` (`STU18-GAP-05`) |
| Pay successfully → kill app before `/verify` callback → reopen → tap `Reconcile` | **Recovery (P1)** | Pending `order_id` restored; `/reconcile/{order_id}` activates Premium idempotently — no second charge (`STU18-GAP-03`) |
| Reconcile an unpaid/cancelled order | **Negative** | Returns `{ reconciled: false }`; Premium remains locked; clear message shown |
| Replay `/verify` or webhook with same `payment_id` / `event_id` | **Idempotency** | Returns `200` without extending expiry twice or duplicating history (`activate_subscription` idempotency) |
| Send `payment.failed` webhook (valid HMAC) | **Webhook (P2)** | Transaction marked `failed` with reason (after backend fix `STU18-GAP-07`) |
| Student A queries `/subscription/{uidB}` or `/transactions/{uidB}` or `/cancel/{uidB}` | **RBAC** | `403 "You can only manage your own subscription"`; SuperAdmin gets `403` on user endpoints |
| Cancel active subscription → check status & history | **Cancellation (P1)** | `cancel_at_period_end=true`, `auto_renew=false`; Premium remains active until `end_date`; history reflects cancellation; router docs match actual behavior (`STU18-GAP-04`) |
| Renew same plan with 10 days remaining | **Renewal policy (P2)** | Expiry extended by full new duration on top of remaining 10 days (once `STU18-GAP-06` fixed) |
| SuperAdmin sets 10% discount in `plan_overrides` | **Pricing** | Card shows ₹899 (struck-through ₹999); Razorpay order amount is `89900` paise (`STU18-GAP-08`) |
| Rapidly tap Upgrade on Monthly then Yearly | **Concurrency** | Second tap blocked while `checkoutPlanId != null` (`STU18-GAP-08`) |
| Card declined in Razorpay test mode | **Failure UX** | Shows real decline reason; **no** "local demo mode / demo account carries Premium" text (`STU18-GAP-08`) |
| Backend restart after payment | **Persistence** | Plan status, expiry, entitlements, and transaction history reload identically from Firestore |
| Phone 360×800 & tablet 1024×768 | **Responsive / a11y** | No overflow; prices announced in ₹; buttons ≥48 dp |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU18-GAP-01 (P1 — Student Subscription page has no route or navigation entry in Flutter):**
   - **Evidence:** `SubscriptionPage` is only registered at `/parent/subscription` (`app_router.dart:304-308`, `routes.dart:110`). `routes.dart` has no `childSubscription`, and `kChildMoreDestinations` (`child_shell_page.dart:19-25`) omits Subscription.
   - **Impact:** Students cannot open Plans/Billing at all, and every student `403` Upgrade CTA has no valid destination route.
2. **STU18-GAP-02 (P1 — Flutter drops Razorpay `key_id`, breaking checkout in standard builds):**
   - **Evidence:** Backend returns `key_id` (`payment_models.py:289`, `payment_service.py:242`), but `PaymentOrderDto` (`payment_dtos.dart:59-82`) omits it and `PaymentController.upgrade` (`payment_controller.dart:111-117`) doesn't pass `keyId`. `RazorpayGatewayImpl` (`razorpay_gateway.dart:65-70`) then requires `--dart-define=RAZORPAY_KEY_ID`.
   - **Impact:** Without `--dart-define`, checkout always fails before opening with *"Razorpay public key is not configured for this build."*
3. **STU18-GAP-03 (P1 — Flutter missing status, entitlements, history, cancel & reconcile; loses `order_id` on failure):**
   - **Evidence:** `PaymentRemoteDataSource` implements only `/plans`, `/create-order`, `/verify` (`payment_remote_data_source.dart:5-73`). `PaymentController` discards `order_id` on verify failure/timeout (`lines 137-149`); `SubscriptionPage` hardcodes `'Current Free Plan'` (`subscription_page.dart:197`) and never queries status or history.
   - **Impact:** Paid users whose callback fails are told to reconcile but have no way to do so (risking double payment); Premium users see wrong plan state.
4. **STU18-GAP-04 (P1 — `cancel_subscription` leaves `status="active"` & skips history, contradicting router docs):**
   - **Evidence:** `subscription_service.py:540-561` sets `cancel_at_period_end=True` and `auto_renew=False` but never changes `status` and never updates `subscriptions/{uid}/history/{id}`. `payment_router.py:680-699` claims status becomes `"cancelled"` immediately and *"Cancellation is immediate and cannot be undone"*. Also `auto_renew` is hardcoded `False` (`subscription_service.py:287`) — no recurring billing exists.
   - **Impact:** API consumers relying on `status == "cancelled"` are misled; history subcollection is stale.
5. **STU18-GAP-05 (P2 — Invalid-signature verify marks transaction `FAILED` before ownership check):**
   - **Evidence:** `payment_service.py:312-332` calls `handle_payment_failure(order_id, ...)` on bad signature before `expected_parent_id` is checked at `lines 352-357`.
   - **Impact:** Any authenticated user with another user's `order_id` can flip their pending transaction to `failed`.
6. **STU18-GAP-06 (P2 — Renewal/upgrade discards remaining days & non-transactional activation):**
   - **Evidence:** `activate_subscription` (`subscription_service.py:275-300`) sets `start_date = now`, `end_date = now + duration_days` and performs non-transactional `get` → `set`.
   - **Impact:** Renewing or upgrading early forfeits unused days; concurrent activations can race.
7. **STU18-GAP-07 (P2 — `payment.failed` / refund webhooks ignored & non-atomic webhook dedupe):**
   - **Evidence:** `payment_router.py:908-909` maps all non-captured events to `ignored:{event_type}`; dedupe checks `ledger.get().exists` (`line 835`) and writes `ledger.set` after processing (`line 911`).
   - **Impact:** Failed payments stay `pending` in transaction history forever; concurrent webhook deliveries can double-process.
8. **STU18-GAP-08 (P2 — Flutter pricing & copy inaccuracies, truncated features & missing cross-plan lock):**
   - **Evidence:** `_PlanCard` ignores `discountPercentage` (`subscription_page.dart:149`); success copy claims *"unlimited Hermes turns"* (`payment_controller.dart:135`, actual cap 50); `RazorpayFailure` appends *"In local demo mode… demo account already carries Premium"* (`line 148`); `plan.features.take(6)` (`subscription_page.dart:175`); no global in-flight guard (`payment_controller.dart:92`).
   - **Impact:** Displayed price differs from charged price during discounts; misleading error/success copy; concurrent checkouts possible.
9. **STU18-GAP-09 (P3 — Hardcoded plan validator, yearly savings typo, Free 365-day expiry & mixed timestamp types):**
   - **Evidence:** `CreateOrderRequest.validate_plan_id` (`payment_models.py:234-245`) hardcodes 4 IDs including nonexistent `basic_*`; `subscription_plans.json:88` says `"Save ₹2,889"` (actual ₹1,989); `check_subscription_status` returns `expires_at = now + 365d` for Free (`subscription_service.py:405`); `record_transaction` writes ISO strings while `_update_transaction_status` writes naive `datetime.utcnow()` and swallows errors (`payment_service.py:690-709`).
   - **Impact:** New admin plans can't be purchased; minor copy/data-consistency issues.

### Recommendations (Not Confirmed Bugs)
- Keep Razorpay **one-time Orders** (no auto-debit) and label the user action accurately as **"Cancel Renewal / Turn off auto-renew"** (or simply let the plan expire, since `auto_renew` is already `false`).
- Decide explicitly on upgrade proration (e.g., Monthly → Yearly): either stack remaining days, credit unused value, or show a clear *"Starts immediately and replaces your current plan"* confirmation before checkout.
- Use Razorpay **test keys only** in staging/QA and verify `key_id` prefix (`rzp_test_` vs `rzp_live_`) matches the build environment before release.
