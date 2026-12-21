# Parent Module — Subscription & Payments (Plans, Razorpay Checkout, Family Entitlements & Renewal)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Subscription & Payments (Plan Comparison, Razorpay Order → Checkout → Server Verify, Family Entitlements, Cancel/Reconcile & Payment History) |
| **Persona** | Parent (purchases/manages own subscription which unlocks Premium features for all linked children); Student (own plan or inherits parent's plan); SuperAdmin (manages plan availability/pricing via `plan_overrides` — `PAR-4` Admin docs) |
| **Module ID** | `PAR-14` |
| **Priority** | **P1** (**Flutter checkout drops `key_id` → fails in default builds & shows misleading "demo account already carries Premium" copy** `PAR14-GAP-01`; **advertised plan limits/features contradict backend enforcement** — "1 diagnostic test" Free limit unenforced, "Priority Concept Wall alerts" Free/undelivered, "Child's Score Prediction" `403` for Parents, "unlimited Hermes turns" actually 50/day `PAR14-GAP-02`; **student-owned Premium invisible on Web Parent Portal** `PAR14-GAP-04`; **shared `STU18-GAP-04..07` cancel/renewal/webhook defects**) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-04` (child linking — `children/{child_id}.parent_id` drives inheritance), `PAR-08` (`PAR08-GAP-04` Web checks parent plan only), `PAR-11` (AI insight entitlement matrix), `PAR-13` (`PAR13-GAP-06` `daily_summary` toggle), `PAR-15` (`15_PARENT_PAYMENT_HISTORY.md`), `STU-18` (`18_STUDENT_SUBSCRIPTION_AND_PAYMENTS.md` — **shared payment backend & Flutter gateway `STU18-GAP-01..09`**) |
| **Current implementation status** | **Backend:** Complete 8-endpoint payment surface (`/plans`, `/create-order`, `/verify`, `/subscription/{uid}`, `/transactions/{uid}`, `/cancel/{uid}`, `/webhook`, `/reconcile/{order_id}`) with HMAC signature + provider capture/amount checks and `plan_overrides` applied consistently to both catalog and order pricing (`SubscriptionService.get_plan_by_id`); `FeatureGatingService` resolves **student's own plan → parent's plan**. Shared defects remain (`STU18-GAP-04` cancel leaves `status="active"` & skips history, `STU18-GAP-05` marks others' orders `failed` before ownership check, `STU18-GAP-06` renewal discards remaining days, `STU18-GAP-07` `payment.failed` webhooks ignored, `STU18-GAP-09` hardcoded plan IDs & wrong yearly savings text) · **Web:** `ParentPortal.tsx` Billing tab embeds `SubscriptionPlansPanel` (`onPlanChange={loadChildren}` refreshes parent plan after verify/reconcile), with accurate discounted display for standard prices, status card, history table & cancel button — but **"Billed every N days" is false (one-time Orders)** (`PAR14-GAP-03`), **`Math.round` can differ 1 paisa from backend `ceil`** (`PAR14-GAP-03`), **`plan_source` field doesn't exist** (`PAR14-GAP-04`), **single-child coverage copy** (`PAR14-GAP-05`), **student-owned Premium ignored** (`PAR14-GAP-04`), and dark `slate-900` history/feature boxes remain (`PAR14-GAP-06`) · **Flutter:** `/parent/subscription` (`SubscriptionPage`) reachable only via a Dashboard icon button (**missing from Settings → Quick Actions**), **drops `key_id` (`STU18-GAP-02`)**, **lacks status/expiry/Current Plan/Reconcile/Cancel/History (`STU18-GAP-03`)**, **ignores discounts & truncates features**, **claims "unlimited Hermes turns" & appends "demo account already carries Premium" on every checkout failure** (`PAR14-GAP-01/02`), and **does not refresh Parent Dashboard/entitlements after checkout** (`PAR14-GAP-05`) |
| **Source files analysed** | `Backend/routers/payment_router.py`, `Backend/services/{payment_service,subscription_service,feature_gating_service}.py`, `Backend/models/payment_models.py`, `Backend/data/subscription_plans.json`, `Backend/middleware/subscription_middleware.py`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Android_App/lib/features/payment/{data/dtos/payment_dtos.dart,data/datasources/{payment_remote_data_source,razorpay_gateway}.dart,presentation/controllers/payment_controller.dart,presentation/pages/subscription_page.dart}`, `Android_App/lib/features/parent/presentation/pages/{parent_dashboard_page,parent_settings_page}.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Allow parents to view transparent Free vs. Premium pricing, securely purchase or renew a subscription via Razorpay, and unlock Premium learning and reporting features for their linked children — with **Premium activated only after server-side payment verification**.
- **Who uses it:**
  - **Parent:** Purchases one family-level subscription (`subscriptions/{parent_id}`) that covers **all** linked children via `children/{child_id}.parent_id`.
  - **Student:** May alternatively hold their own subscription (`subscriptions/{child_id}`), which takes precedence for that student (`FeatureGatingService`).
  - **SuperAdmin:** Controls plan `price`, `discount_percentage`, and `is_active` via `plan_overrides` (honored by both catalog and order creation).
- **Expected outcome:**
  - Displayed price == charged price == verified amount (in paise, with identical discount rounding).
  - Checkout works out-of-the-box on Android (using backend-returned `key_id`) and Web.
  - Interrupted payments can be reconciled without double-paying; failed/cancelled/duplicate orders are handled idempotently.
  - Both Parent and Student portals immediately reflect effective entitlements (whether purchased by parent or student) across all linked children.

---

## C. Existing Application Analysis

### C.1 Plan Catalog & Effective Entitlements

**Catalog (`Backend/data/subscription_plans.json` + Firestore `plan_overrides`):**

| Plan | Base price | Duration | Chat cap | Daily summary | Weekly report | Score / Rank prediction | Similar questions | Monthly report |
|---|---|---|---|---|---|---|---|---|
| `free` | ₹0 (`0` paise) | 365d ("Forever" in UI) | 5/day | `false` | `false` | `false` | `false` | `false` |
| `premium_monthly` | ₹999 (`99,900` paise) | 30 days | 50/day | `true` | `true` | `true` | `true` | `false` |
| `premium_yearly` | ₹9,999 (`999,900` paise) | 365 days | 50/day | `true` | `true` | `true` | `true` | `true` |

- **Overrides (`subscription_service.py:164-202`):** `get_all_plans()` and `get_plan_by_id()` apply Firestore `plan_overrides/{plan_id}` (`price`, `discount_percentage`, `is_active`) — so `GET /plans` and `PaymentService.create_order` (`payment_service.py:193-201`) use the **same** price and discount.
- **Entitlement resolution (`feature_gating_service.py:117-147`):**
  1. Check `subscriptions/{child_id}` — if `status == ACTIVE` and `start_date <= now <= end_date` and `plan_id != "free"`, use it (`source: "student"`).
  2. Else read `children/{child_id}.parent_id` → check `subscriptions/{parent_id}` (`source: "parent"`).
  3. Else `free`.

### C.2 Secure Payment Pipeline (Shared with `STU-18`)

1. **Create order:** `POST /api/payment/create-order` (`payment_router.py:224+`, `_resolve_payer_scope` restricts to caller's own `uid`) → `PaymentService.create_order` validates account & active plan, computes `plan.get_discounted_price()`, calls Razorpay Orders API, and records a `pending` transaction.
2. **Checkout:**
   - **Web:** `SubscriptionPlansPanel.handleCheckout` (`:91-163`) loads Razorpay `checkout.js` via `loadRazorpayCheckout()`, passes `order.key_id`, handles `handler`, `ondismiss` (retains `pendingOrderId` + offers Reconcile), and calls `onPlanChange` (`loadChildren`) after verify/reconcile — **Web post-checkout parent-plan refresh works**.
   - **Flutter:** `PaymentController.upgrade` (`payment_controller.dart:86-157`) → `RazorpayGatewayImpl.checkout` (`razorpay_gateway.dart`) — **broken because `PaymentOrderDto` drops `key_id`** (`STU18-GAP-02`).
3. **Server verification (`payment_service.py:327-388`):** Verifies HMAC signature, fetches Razorpay payment & order, checks `captured` status, `order_id`, `amount`, `currency`, and expected plan price, then activates `subscriptions/{uid}` idempotently. Webhook (`POST /api/payment/webhook`, `:792+`) provides signed backup activation; `POST /reconcile/{order_id}` (`:921+`) recovers interrupted checkouts.

### C.3 Parent-Specific Defects (`PAR14-GAP-01`–`06`)

1. **Flutter checkout broken & misleading copy (`PAR14-GAP-01` — P1):**
   - `PaymentOrderDto` (`payment_dtos.dart:59-82`) omits `key_id` → checkout fails immediately without `--dart-define=RAZORPAY_KEY_ID` (`STU18-GAP-02`).
   - `payment_controller.dart:135` says *"Enjoy unlimited Hermes turns"* (actual cap is **50/day**); `:148` appends *"In local demo mode the Razorpay checkout cannot complete — the demo account already carries Premium."* to **every** Razorpay failure (invalid key, network drop, bank decline).
   - `upgrade()` (`:98`) uses `_sessionManager.currentSession?.actorId` without asserting `Role.parent` (wrong ID if child scope is active).
   - `SubscriptionPage` (`subscription_page.dart`) has **no** current-plan/expiry card, **always** shows enabled `Upgrade via Razorpay` on paid plans even for active Premium users, truncates features to `.take(6)` (`:175`), ignores `discountPercentage` (`:149`), and lacks Reconcile/Cancel/History.
   - Navigation: `/parent/subscription` is only linked from a small icon button on `parent_dashboard_page.dart:56`; **Settings → Quick Actions** (`parent_settings_page.dart:680-746`) has only *Weekly Progress Report* and *Switch to Child Mode* — **no Subscription entry**.
2. **Advertised features/limits contradict backend (`PAR14-GAP-02` — P1):**
   - **"1 diagnostic test" (Free) / "Unlimited diagnostic tests" (Premium):** `subscription_middleware.py:428` defines `require_unlimited_tests`, but **no router imports or uses it** (grep in `Backend/routers/` = 0 matches). Free accounts can generate unlimited diagnostic tests (only a 1/hour rate limit exists, `diagnostic_test_router.py:96-107`).
   - **"Priority Concept Wall & learning-gap alerts"** (`SubscriptionPlansPanel.tsx:37`): `concept_wall_active` flag on `/api/hermes/parent/overview` is **Free**, and learning-gap notifications are **never delivered** (`PAR13-GAP-01`).
   - **"Child's Score Prediction & Similar Question Practice"** (`:36`): `/api/hermes/score-prediction` enforces `_require_student_role` (`hermes_router.py:473` → **Parent `403`**), and no Parent screen exposes score prediction or similar-question generation.
   - **"Advanced Diagnostic Analytics & Study Schedules"** (`STUDENT_PREMIUM_FEATURES`, `:29`): both are currently **Free** (`STU11-GAP-05`, `PAR-12`).
   - **"unlimited Hermes turns"** (Flutter `:45`, `:135`): false (50/day).
3. **Misleading billing & rounding copy on Web (`PAR14-GAP-03` — P2/P3):**
   - `SubscriptionPlansPanel.tsx:348` says **`Billed every {p.duration_days} days`** — **false**: the backend uses **one-time Razorpay Orders** with `auto_renew=False` (`STU18-GAP-04`); nothing auto-bills.
   - `:311` computes `Math.round((p.price * (100 - p.discount_percentage)) / 100)`, while backend `get_discounted_price()` (`payment_models.py:166-167`) computes `price - (price * discount_percentage) // 100` (= **`ceil`** of exact price). For admin-set prices/discounts where the fractional paise is `< 0.5` (e.g. `99,904` paise at `15%` off → backend `84,919`, Web `84,918`), **displayed price differs by ₹0.01 from the Razorpay charge**.
   - `subscription_plans.json:88` claims *"Save ₹2,889"* vs. actual `12 × 999 − 9,999 = ₹1,989` (`STU18-GAP-09`).
4. **Student-owned Premium invisible on Web Parent Portal (`PAR14-GAP-04` — P1):**
   - Cross-ref `PAR08-GAP-04`: `ParentPortal.tsx:266` checks only `/api/payment/subscription/{parentId}`. If the student bought Premium, Web still shows *"your account is on the Free plan"* and locks briefings.
   - `SubscriptionPlansPanel.tsx:412` claims *"If your child purchases their own Premium plan, those entitlements apply to their account automatically"* — untrue for Web's UI gate.
   - `SubscriptionPlansPanel.tsx:261` checks `subscription?.plan_source === 'parent'`, but `SubscriptionStatusResponse` (`payment_models.py:725+`) has **no `plan_source` field** — dead conditional.
5. **Multi-child copy, missing `parent_id` fallback & stale Flutter state (`PAR14-GAP-05` — P2):**
   - Web `:267` says *"Applies to {activeChild}'s Premium learning features"* — actually applies to **all** linked children.
   - `FeatureGatingService.get_parent_id` (`:111-115, 127-132`) relies solely on `children/{child_id}.parent_id`; if that field is missing/blank on a linked child's doc, the parent's paid plan silently fails to propagate (`source: "free"`).
   - Flutter `PaymentController` updates only its own `isPremiumUnlocked` flag; `ParentDashboardController` and briefing/entitlement providers are **not invalidated**, so Premium features stay locked on return until manual refresh.
6. **Dark Web billing panels & missing Parent payment tests (`PAR14-GAP-06` — P3):**
   - `SubscriptionPlansPanel.tsx` status card, feature boxes (`:404`), and Payment History (`:418-467`) mix light lavender plan cards with dark `bg-slate-900`/`bg-slate-950`/`text-white` panels; `ParentPortal.tsx` Billing wrapper uses dark sub-nav styles.
   - No tests cover multi-child inheritance, missing `children.parent_id`, student-owned Premium on Web, discount-rounding parity, or Flutter `key_id` checkout.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission / Entitlement | Known gaps |
|---|---|---|---|---|---|---|---|
| View Plans & Pricing | Compare Free, Premium Monthly & Yearly (price, duration, discount, features) | Web: Billing tab · Flutter: Dashboard crown icon | Transparent INR pricing, exact discounted paise, full accurate feature list | Partially implemented (P1) | `GET /api/payment/plans` (public) | Public | Flutter truncates at 6 & ignores discount (`STU18-GAP-08`); false "unlimited Hermes turns" (`PAR14-GAP-02`); "1 diagnostic test" unenforced (`PAR14-GAP-02`); 1-paisa rounding & "Billed every N days" copy on Web (`PAR14-GAP-03`) |
| Current Subscription & Family Coverage | Show active plan, expiry, days left, covered children & inherited plans | View top status card | Reflect parent's own plan + per-child effective plan (`student` vs `parent` source) | Partially implemented (P1) | `GET /api/payment/subscription/{uid}`, `GET /api/hermes/entitlements?child_id=` | Own account only | Flutter has no status card (`STU18-GAP-03`); Web ignores student-owned plan & uses nonexistent `plan_source` (`PAR14-GAP-04`); single-child copy (`PAR14-GAP-05`) |
| Create Razorpay Order | Server-priced one-time order with payer notes | Tap `Upgrade` / `Renew / Switch Plan` | `201 OrderResponse { order_id, key_id, amount, currency, receipt, status }` | Backend ready; **Flutter drops `key_id` (P1)** | `POST /api/payment/create-order` | Own Parent/Student JWT | `STU18-GAP-02`; hardcoded plan IDs block new admin plans (`STU18-GAP-09`) |
| Native / Web Checkout | Complete UPI/card/netbanking in Razorpay sheet | Pay in Razorpay modal/sheet | Opens with backend `key_id`; dismiss/cancel/timeout handled honestly | **Broken in Flutter default builds (P1)** | `key_id` from `OrderResponse` | Public key only (secret stays on backend) | `STU18-GAP-02`; misleading "demo account already carries Premium" on every failure (`PAR14-GAP-01`) |
| Server-Side Verification | HMAC + provider capture + amount/currency check before activation | Automatic on checkout callback | Premium activated only after server verify; idempotent on duplicates | Backend mostly complete; Flutter basic call exists | `POST /api/payment/verify` | Order owner only | `STU18-GAP-05` (marks `failed` before ownership check); `STU18-GAP-06` (discards remaining days) |
| Webhook & Reconciliation | Recover captured payments when app/browser closes mid-checkout | Automatic webhook / tap `Reconcile pending payment` | Signed idempotent activation without re-paying | Web complete; **Flutter missing** | `POST /api/payment/webhook`, `POST /api/payment/reconcile/{order_id}` | Provider HMAC / order owner | Flutter discards `order_id` on failure & has no Reconcile (`STU18-GAP-03`); `payment.failed` ignored (`STU18-GAP-07`) |
| Manage / Cancel Renewal | Stop future renewals while keeping access until `end_date` | Tap `Manage Subscription · Cancel Renewal` | Sets `cancel_at_period_end=true`, `auto_renew=false`, records history; UI copy matches one-time Order model | **Backend state/history mismatch (P1)** | `POST /api/payment/cancel/{uid}` | Own account only | `STU18-GAP-04`; missing in Flutter; "Billed every N days" implies auto-debit (`PAR14-GAP-03`) |
| Family Entitlement Propagation | Apply parent plan to all linked children (or student's own plan first) | Automatic on `FeatureGatingService` check | All linked children unlock immediately on both Web & Flutter | Partially implemented (P1) | `children/{child_id}.parent_id`, `subscriptions/{uid}` | Linked family only | Student-owned plan ignored on Web (`PAR14-GAP-04`); missing `children.parent_id` → Free (`PAR14-GAP-05`); stale Flutter dashboard after checkout (`PAR14-GAP-05`) |
| Payment History | List past transactions with status, plan, amount & date | Scroll Billing tab (Web); missing on Flutter | Real `pending`/`completed`/`failed`/`refunded` records | Web complete; **Flutter missing** | `GET /api/payment/transactions/{uid}` | Own account only | Detailed in `PAR-15`; `payment.failed` stays `pending` (`STU18-GAP-07`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentSubscriptionPage` — Web Billing Tab & Unified Flutter Target (`/parent/subscription`)
*(Existing: Web `ParentPortal.tsx` `billing` tab `:2018-2025` → `SubscriptionPlansPanel.tsx`; Flutter `SubscriptionPage` `subscription_page.dart`.)*

1. **Screen name & purpose:** View current family subscription, compare plans, upgrade/renew via Razorpay, reconcile pending orders, cancel renewal, and review payment history.
2. **Entry point:**
   - Flutter: Parent Dashboard crown icon (`parent_dashboard_page.dart:56`) **+ add explicit `Subscription & Plans` tile in Settings → Quick Actions** (`PAR14-GAP-01`) + `View Plans` CTAs on locked Premium cards (`PAR-08`/`PAR-11`/`PAR-13`).
   - Web: Parent Portal sub-nav `Billing` (`ParentPortal.tsx:893`) + `View Plans →` on Reports Free banner (`:1564`).
3. **Navigation destinations:**
   - Back → `/parent/dashboard`.
   - `Payment History` → section on page (or `/parent/payments` in `PAR-15`).
4. **UI layout (Light Lavender Luxury):**
   - **Card 1 — Family Subscription Status:**
     - Parent's own plan name + status pill (`Active`, `Cancelled · Active till expiry`, `Expired`, `Free`).
     - `Expires: {DD MMM YYYY} ({days_remaining} days left)` or *"No expiry — Free plan"*.
     - **Per-child effective coverage list** (for each linked child: `{child.name}: Premium (Parent plan)` / `Premium (Student's own plan)` / `Free`) sourced from `GET /api/hermes/entitlements?child_id=` — fixes `PAR14-GAP-04/05`.
     - Actions: `Refresh`, `Reconcile pending payment` (when `pendingOrderId` exists), `Manage Subscription · Cancel Renewal` (when paid active & not already cancelled, with confirmation dialog explaining access continues until `expires_at` and **no automatic recurring debit exists**).
   - **Card 2 — Plan Comparison (3 responsive cards):**
     - Free (`₹0 · Forever`), Premium Monthly (`₹999 / 30 days`), Premium Yearly (`₹9,999 / 365 days` + `BEST VALUE` badge).
     - Show struck-through original price + `% OFF` when `discount_percentage > 0`, using **exact backend integer formula** `price - (price * discount) ~/ 100` (`PAR14-GAP-03`).
     - Honest billing line: **"One-time payment · valid for {duration_days} days · manual renewal"** (remove `"Billed every N days"`, `PAR14-GAP-03`).
     - Full feature list (no `.take(6)` truncation), accurate to backend enforcement (`PAR14-GAP-02`): 5 vs 50 Hermes turns/day, Daily Parent Briefings (`en`/`hi`/`mr`), Voice Readout, 7-day Activity & Mastery Insights, Score & Rank Prediction (Student portal), AI Similar Questions (Student portal).
     - Buttons: Free → disabled `Current Plan` / `Free Plan`; active paid plan → disabled `Current Plan`; other paid plan → `Upgrade to Premium` or `Renew / Switch Plan` (with notice that current backend resets `start_date = now` until `STU18-GAP-06` is fixed — fix stacking on backend).
   - **Card 3 — Child-Related Premium vs. Free Explanation:**
     - Two-column comparison: **Free** (child linking, basic weekly metrics, diagnostic scheduling & quantitative reports, 5 Hermes turns/day, Concept Wall visibility) vs. **Premium** (daily Gemini briefings, voice readout, 50 Hermes turns/day, 7-day Hermes insights, monthly report on Yearly, Student score/rank prediction & similar questions).
   - **Card 4 — Payment History:** Real transactions table/cards (`PAR-15`).
5. **Buttons & actions:** Refresh, Upgrade/Renew, Reconcile, Cancel Renewal (with confirm), Retry on load error.
6. **Forms & validation rules:** No manual amount input — `plan_id` only; server computes amount. Prevent double-submit while `checkoutBusy` / `checkoutPlanId != null`.
7. **Loading / empty / error / success states:**
   - Loading: skeleton status card + 3 plan skeletons.
   - Load error: `ErrorState` + Retry.
   - Checkout dismissed / verify timeout / network drop: **retain `order_id`** and show *"Checkout closed / verification pending for order {id}. If you paid, tap Reconcile — do not pay again."*
   - Checkout failure (Flutter): show real reason (`key_id` missing, network, bank decline) — **remove "demo account already carries Premium"** (`PAR14-GAP-01`).
   - Success: *"Payment verified and Premium activated until {end_date}!"* → refresh subscription, transactions, **and invalidate `parentDashboardControllerProvider` / `childEntitlementsProvider`** (`PAR14-GAP-05`).
8. **Responsive & accessibility:**
   - Phone: stacked plan cards; horizontal scroll or card list for payment history.
   - Tablet (`≥900 dp`): 3-column plan grid; side-by-side status & actions.
   - `aria-live="polite"` / `Semantics(liveRegion: true)` on payment status; `role="dialog"` on Razorpay/Cancel confirm; ≥48 dp buttons.
9. **API calls triggered:**
   - `GET /api/payment/plans`
   - `GET /api/payment/subscription/{parentId}`
   - `GET /api/payment/transactions/{parentId}`
   - `GET /api/hermes/entitlements?child_id={childId}` (per linked child)
   - `POST /api/payment/create-order` → Razorpay Checkout → `POST /api/payment/verify`
   - `POST /api/payment/reconcile/{order_id}`, `POST /api/payment/cancel/{parentId}`
10. **Permissions:** Authenticated Parent (own `parent_id` enforced by `_resolve_payer_scope`); SuperAdmin `403` on payer endpoints.

### E.2 Post-Purchase Entitlement Refresh Flow

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Web / Flutter)
    participant API as FastAPI /api/payment
    participant RZ as Razorpay
    participant FS as Firestore
    participant FG as FeatureGatingService
    participant C as Child / Parent Views

    P->>API: POST /create-order { parent_id, plan_id }
    API->>API: _resolve_payer_scope + get_plan_by_id (applies plan_overrides)
    API->>RZ: create_order(amount = price - (price*discount)//100)
    API->>FS: transactions/{id} (status=pending)
    API-->>P: 201 { order_id, key_id, amount, currency } [FIX PAR14-GAP-01: keep key_id in Flutter DTO]
    P->>RZ: Open Checkout(key=key_id, order_id, amount)
    alt Payment completed
        RZ-->>P: { razorpay_payment_id, razorpay_order_id, razorpay_signature }
        P->>API: POST /verify
        API->>RZ: Fetch payment & order -> verify HMAC + captured + amount
        Note over API: [FIX STU18-GAP-05] Check caller owns order BEFORE marking failed<br/>[FIX STU18-GAP-06] Stack remaining days on early renewal
        API->>FS: Activate subscriptions/{parentId} + history + tx completed
        API-->>P: 200 { plan_id, end_date, ... }
        Note over P: [FIX PAR14-GAP-05] Invalidate dashboard & entitlement providers (Flutter)<br/>[FIX PAR14-GAP-04] Re-read /api/hermes/entitlements per child (Web & Flutter)
        P->>FG: GET /api/hermes/entitlements?child_id={cid}
        FG->>FS: subscriptions/{cid} -> fallback subscriptions/{parentId}
        FG-->>C: hermes_daily_summary=true, hermes_weekly_report=true (source="parent")
    else Dismissed / app killed / verify timeout
        RZ-->>P: ondismiss / cancelled
        Note over P,FS: order_id retained; webhook may still activate [FIX STU18-GAP-07: handle payment.failed]
        P->>API: POST /reconcile/{order_id} (on user tap)
        API->>RZ: Fetch captured payments for order -> verify -> activate idempotently
        API-->>P: 200 { reconciled: true }
    end
```

---

## F. API Documentation

All payer endpoints require `Authorization: Bearer <access_jwt>` and enforce `_resolve_payer_scope(current_user, requested_id)` (`payment_router.py:82-101`) — callers can manage **only their own** subscription account.

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/payment/plans` | Public | None | — | `200` → `List[SubscriptionPlan]` (with `plan_overrides` applied) | `500` | Plan cards | `ErrorState` + Retry |
| `POST` | `/api/payment/create-order` | Parent / Student self | Body `CreateOrderRequest` | `{ parent_id* (own uid), plan_id* (hardcoded enum today — `STU18-GAP-09`) }` | `201` → `OrderResponse { order_id, key_id, amount, currency, receipt, status, created_at }` | `400`, `401`, `403`, `422`, `500`, `503` (Razorpay unconfigured) | Upgrade / Renew | Never open checkout without `key_id` |
| `POST` | `/api/payment/verify` | Order owner only | Body `VerifyPaymentRequest` | `{ order_id*, payment_id*, razorpay_signature* }` | `200` → `SubscriptionDetails` (**`status="active"`, `auto_renew=false`**) | `400` (bad sig/amount/not captured), `401`, `403`, `404`, `500` | Checkout `handler` | Retain `order_id` → offer Reconcile |
| `GET` | `/api/payment/subscription/{parent_id}` | Parent / Student self | Path: `parent_id*` (own uid) | — | `200` → `SubscriptionStatusResponse { is_active, plan_name, plan_id, days_remaining, expires_at, features[], auto_renew, status, cancel_at_period_end, amount_paid }` (**no `plan_source` field — `PAR14-GAP-04`**) | `401`, `403`, `500` | Status card & Web `planId` | Fail closed on error |
| `GET` | `/api/hermes/entitlements` | Student self / linked Parent / SuperAdmin | Query: `child_id?` | — | `200` → `{ plan, plan_id, source: "student"\|"parent"\|"free", hermes_daily_summary, hermes_weekly_report, hermes_chat_daily_cap, ... }` | `401`, `403`, `404` | Per-child effective coverage (**use for UI gates**, `PAR14-GAP-04`) | Fail closed + Retry |
| `POST` | `/api/payment/reconcile/{order_id}` | Order owner only | Path: `order_id*` | — | `200` → `{ reconciled: bool, message, ... }` | `400`, `401`, `403`, `404`, `500` | Reconcile button | Keep `pendingOrderId` if `reconciled == false` |
| `POST` | `/api/payment/cancel/{parent_id}` | Parent / Student self | Path: `parent_id*` | — | `200` → `SubscriptionStatusResponse` (**leaves `status="active"` & skips history `STU18-GAP-04`**) | `401`, `403`, `404` (no active sub), `500` | Cancel Renewal | Confirm dialog; show real `expires_at` |
| `GET` | `/api/payment/transactions/{parent_id}` | Parent / Student self | Path: `parent_id*` | — | `200` → `List[TransactionRecord]` | `401`, `403`, `500` | Payment History (`PAR-15`) | `PAR-15` |
| `POST` | `/api/payment/webhook` | Razorpay HMAC (`X-Razorpay-Signature`) | Raw body + signature header | Razorpay event JSON | `200` → `{ status: "processed"\|"ignored:..." }` | `400` (bad signature), `503` (webhook secret unset) | Server-to-server | `payment.failed` ignored (`STU18-GAP-07`) |

### Actual JSON Schemas

**`POST /api/payment/create-order` → `201` (`OrderResponse`):**
```json
{
  "order_id": "order_PQ8x2mN4vB1kLz",
  "key_id": "rzp_test_XXXXXXXXXXXX",
  "amount": 99900,
  "currency": "INR",
  "receipt": "rcpt_parent_abc_1797331600",
  "status": "created",
  "created_at": "2026-12-15T10:30:00Z"
}
```

**`GET /api/hermes/entitlements?child_id=child_abc123` → `200` (parent-funded Premium):**
```json
{
  "hermes_chat_daily_cap": 50,
  "hermes_daily_summary": true,
  "hermes_score_prediction": true,
  "hermes_weekly_report": true,
  "hermes_monthly_report": false,
  "ai_similar_questions": true,
  "ai_rank_prediction": true,
  "plan": "premium",
  "plan_id": "premium_monthly",
  "source": "parent"
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client reads/writes; all payment state changes occur in FastAPI after server-side verification.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `subscriptions` | `{parent_id}` or `{child_id}` | `subscription_id`, `parent_id` (payer uid field name reused for students), `plan_id`, `plan_name`, `status` (`active\|expired\|cancelled\|pending`), `start_date`, `end_date`, `auto_renew` (always `false`), `cancel_at_period_end`, `payer_role`, `amount_paid` (paise), `currency`, `payment_id`, `created_at`, `updated_at` | Read by `SubscriptionService`, `FeatureGatingService`; written on activation/cancel/expiry | **Cancel leaves `status="active"` & skips history (`STU18-GAP-04`)**; renewal overwrites `start_date=now` (`STU18-GAP-06`) |
| `subscriptions/{uid}/history` | `{subscription_id}` | Snapshot of `SubscriptionDetails` | Written on activation (**not on cancel** `STU18-GAP-04`) | Used for subscription audit trail |
| `transactions` | `txn_{order_id}` / auto-ID | `transaction_id`, `parent_id`, `order_id`, `payment_id`, `amount` (paise), `currency`, `status` (`pending\|completed\|failed\|refunded`), `plan_id`, `error_message`, `created_at`, `updated_at` | Created `pending` on order; updated on verify/webhook/reconcile | `STU18-GAP-05` (marked `failed` before ownership check); `STU18-GAP-07` (`payment.failed` stays `pending`) |
| `plan_overrides` | `{plan_id}` | `price` (int paise), `discount_percentage` (int), `is_active` (bool), `updated_at`, `updated_by` | Written by SuperAdmin; read by `SubscriptionService` & `FeatureGatingService` | Honored consistently in catalog & order creation; new plan IDs rejected by `CreateOrderRequest` (`STU18-GAP-09`) |
| `webhook_events` | `{event_id}` | `event_type`, `order_id`, `payment_id`, `processed_at` | Written by `/webhook` for dedupe | Check-then-set non-transactional (`STU18-GAP-07`) |
| `children` | `{child_id}` | `child_id`, `parent_id` (str), `name`, ... | Read by `FeatureGatingService.get_parent_id` | **Missing/blank `parent_id` breaks parent-plan inheritance (`PAR14-GAP-05`)** |

- **Local device state (Flutter):** `PaymentController` holds `plans`, `checkoutPlanId`, `checkoutMessage`, `isPremiumUnlocked` in memory only (`paymentControllerProvider`); **no persisted `pendingOrderId`**, so an app restart mid-verification loses the order handle (`STU18-GAP-03`).

---

## H. Flutter Implementation Specification (No Code)

- **Shared backend & gateway dependencies (`STU18-GAP-02..09`) — required for E2E:**
  1. Add `keyId` (`@JsonKey(name: 'key_id')`) to `PaymentOrderDto` and pass it to `RazorpayGateway.checkout` (`STU18-GAP-02`).
  2. Add status, transactions, reconcile, cancel & entitlements methods to `PaymentRemoteDataSource` / `PaymentRepository` (`STU18-GAP-03`); persist `pendingOrderId` locally (e.g. `SharedPreferences` per `parentId`) until verified/reconciled.
  3. Backend: fix cancel state/history (`STU18-GAP-04`), ownership-before-failure (`STU18-GAP-05`), renewal day stacking (`STU18-GAP-06`), `payment.failed` webhook handling + transactional dedupe (`STU18-GAP-07`), dynamic plan IDs (`STU18-GAP-09`), and yearly savings text (`₹1,989`).
- **Plan copy & pricing parity (`PAR14-GAP-02`, `PAR14-GAP-03`):**
  - Product decision required on diagnostic test limits: either enforce Free `1 diagnostic test` / Premium `unlimited` via `FeatureGatingService` (add `diagnostic_tests_limit` entitlement key), **or** update `subscription_plans.json` marketing copy to match actual policy. Never advertise unenforced limits.
  - Align `SubscriptionPlansPanel` `PARENT_PREMIUM_FEATURES` and Flutter copy with real backend gates (remove "unlimited Hermes turns", mark Score Prediction & Similar Questions as Student-portal features, remove Premium badge from free Concept Wall visibility & undelivered alerts).
  - Use integer paise math `pricePaise - ((pricePaise * discountPercentage) ~/ 100)` on both Web and Flutter (`PAR14-GAP-03`); replace "Billed every N days" with "One-time payment · valid for N days".
- **Family entitlements & state propagation (`PAR14-GAP-04`, `PAR14-GAP-05`):**
  - Use `GET /api/hermes/entitlements?child_id=` as the UI gate on **both** Web and Flutter so student-owned and parent-owned Premium unlock identically.
  - Add `plan_source` (or per-child entitlements map) if a single status payload is preferred; render per-child coverage in `ParentSubscriptionPage`.
  - Backfill/validate `children/{child_id}.parent_id` on link/create so parent plans always propagate (`PAR14-GAP-05`).
  - After successful verify/reconcile in Flutter, `ref.invalidate(parentDashboardControllerProvider)` and `ref.invalidate(childEntitlementsProvider)` so returning to Dashboard immediately unlocks Premium cards.
  - Assert `sessionManager.currentScope == Role.parent` in `PaymentController.upgrade()` and add a visible `Subscription & Plans` tile to `ParentSettingsPage` `_QuickActionsCard`.
  - Replace misleading Flutter demo-mode failure copy with the actual error message.
- **Theme:** Re-theme `SubscriptionPlansPanel` status/history/feature panels and Flutter `SubscriptionPage` to consistent Light Lavender glass tokens (`PAR14-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Shared payment backend fixes (`STU18-GAP-04..09`):** Cancel state + history, ownership-before-failure, renewal stacking, `payment.failed` webhook + atomic dedupe, dynamic plan IDs, accurate savings copy | Secure, idempotent order/verify/webhook/reconcile/cancel lifecycle | `PAR-01`, `STU-18` |
| 2 | **Plan truth & rounding parity:** Decide & enforce (or correct) diagnostic-test limits; align Premium feature lists with real role gates; unify integer discount formula; fix "Billed every N days" & "unlimited Hermes" copy (`PAR14-GAP-02/03`) | Advertised plans match backend behavior and exact Razorpay charge | Step 1, `PAR-11` |
| 3 | **Flutter payment data & controller:** Add `key_id` to `PaymentOrderDto`; implement status/entitlements/reconcile/cancel; persist `pendingOrderId`; assert `Role.parent`; remove demo-mode failure copy; invalidate dashboard/entitlements on success (`PAR14-GAP-01/05`, `STU18-GAP-02/03`) | Working Razorpay checkout on Android with honest states & immediate unlock | Steps 1–2 |
| 4 | **Flutter Subscription UI & navigation:** Rebuild `SubscriptionPage` with status card, per-child coverage, discounted 3-plan comparison, Reconcile/Cancel & Payment History (`PAR-15`); add Settings → Quick Actions entry (`PAR14-GAP-01/05`) | Full Parent subscription management on Android/iOS | Step 3 |
| 5 | **Web entitlement & copy fixes:** Gate on `/api/hermes/entitlements` per child (not parent-only `planId`); remove dead `plan_source` check; show all-children coverage; fix rounding formula & billing copy; Light Lavender re-theme (`PAR14-GAP-03`–`06`) | Web & Flutter reflect identical family entitlements & pricing | Steps 1–2, Phase 5 theme |
| 6 | **Execute full test matrix (§J)** in Razorpay **test mode** with isolated Parent/Student accounts + separate test Firestore project | All §J criteria pass | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Flutter release/profile build **without** `--dart-define=RAZORPAY_KEY_ID` → tap `Upgrade` | **Checkout key regression (P1)** | Checkout sheet opens using `OrderResponse.key_id` from backend — never fails with *"Razorpay public key is not configured"* (`PAR14-GAP-01`, `STU18-GAP-02`) |
| Complete Razorpay **test-mode** payment on Web & Flutter | **E2E activation (P1)** | Premium activates **only** after `/api/payment/verify` returns `200`; Dashboard, Briefings & Weekly Insights unlock immediately without app restart (`PAR14-GAP-05`) |
| Tamper with `razorpay_signature` or `amount` on `/verify` | **Payment integrity** | `400` rejected; `subscriptions/{uid}` **not** activated; another parent's order is **not** marked `failed` (`STU18-GAP-05`) |
| Dismiss checkout / kill app after paying, then tap `Reconcile` | **Recovery (P1)** | `pendingOrderId` survives; `/reconcile/{order_id}` activates Premium once (duplicate webhook/verify does not extend twice) |
| Razorpay checkout fails (network/decline) on Flutter | **Honest error copy (P1)** | Shows real failure reason — never *"the demo account already carries Premium"* (`PAR14-GAP-01`) |
| Set SuperAdmin `plan_overrides` price = `99904` paise, discount = `15%` | **Rounding parity (P2)** | Web, Flutter, backend `expected_amount`, and Razorpay order all equal **`84,919` paise** (`PAR14-GAP-03`) |
| Parent with **2 linked children** buys Premium Monthly | **Family propagation (P1)** | Both children get `hermes_daily_summary: true, source: "parent"` on Web & Flutter; status card lists both children (`PAR14-GAP-05`) |
| Parent is Free, **Student** buys Premium directly | **Student-owned plan on Web (P1)** | Student gets Premium; Web Parent Portal Reports tab also unlocks child briefings via `/api/hermes/entitlements` instead of saying "Free plan" (`PAR14-GAP-04`) |
| Child doc missing `parent_id` while linked in `children` query | **Data integrity (P2)** | Link/create backfills `parent_id`; entitlement lookup never silently drops a valid parent's plan (`PAR14-GAP-05`) |
| Active Premium parent renews 10 days before expiry | **Renewal stacking (P1)** | New `end_date` = old `end_date + 30 days` (or explicit disclosed behavior per product decision) (`STU18-GAP-06`) |
| Cancel renewal → check access & history; simulate `payment.failed` webhook | **Cancel & failure handling (P1)** | Access remains until `end_date`, `cancel_at_period_end: true`, history entry written (`STU18-GAP-04`); failed payment marks transaction `failed` (`STU18-GAP-07`) |
| Parent A calls `/api/payment/subscription/{Parent_B}` or `/cancel/{Parent_B}` | **RBAC / BOLA** | `403 Forbidden`; no data leaked or mutated |
| Verify Free vs. Premium plan feature list against actual API calls | **Marketing truth (P1)** | Every listed limit/feature matches backend enforcement (or is enforced after fix) (`PAR14-GAP-02`) |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | Plan cards stack without overflow; payment status announced via live region; no dark `slate-900` panels (`PAR14-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues (Parent-Specific)

1. **PAR14-GAP-01 (P1 — Flutter checkout drops `key_id`, shows misleading demo/unlimited copy & lacks status/lifecycle UI):**
   - **Evidence:** `PaymentOrderDto` (`payment_dtos.dart:59-82`) omits `key_id` (`STU18-GAP-02`); `payment_controller.dart:135` claims *"unlimited Hermes turns"* (actual 50/day) and `:148` appends *"In local demo mode the Razorpay checkout cannot complete — the demo account already carries Premium."* to **every** checkout failure; `:98` reads `currentSession?.actorId` without checking `Role.parent`. `SubscriptionPage` (`subscription_page.dart`) has no status/expiry/Current Plan/Reconcile/Cancel/History (`STU18-GAP-03/08`). `/parent/subscription` is missing from Settings → Quick Actions (`parent_settings_page.dart:680-746`).
   - **Impact:** Android checkout fails in standard builds, and parents receive false payment/plan messaging.
2. **PAR14-GAP-02 (P1 — Advertised plan limits & Premium features contradict backend enforcement):**
   - **Evidence:**
     - Free `"1 diagnostic test"` / Premium `"Unlimited diagnostic tests"` (`subscription_plans.json:8, 36`): `require_unlimited_tests` (`subscription_middleware.py:428`) is **never used in any router**.
     - `"Priority Concept Wall & learning-gap alerts"` (`SubscriptionPlansPanel.tsx:37`): Concept Wall flag is Free and alerts are never delivered (`PAR13-GAP-01`).
     - `"Child's Score Prediction & Similar Question Practice"` (`:36`): `/api/hermes/score-prediction` rejects Parent role with `403` (`hermes_router.py:473`).
     - `"Advanced Diagnostic Analytics & Study Schedules"` (`:29`): currently Free (`STU11-GAP-05`, `PAR-12`).
     - `"unlimited Hermes turns"` (Flutter `subscription_page.dart:45`, `payment_controller.dart:135`): capped at 50/day.
   - **Impact:** Parents pay for features that are either free, unavailable to their role, or misdescribed — and Free limits are unenforced.
3. **PAR14-GAP-03 (P2 — Misleading "Billed every N days" copy & 1-paisa discount rounding mismatch on Web):**
   - **Evidence:** `SubscriptionPlansPanel.tsx:348` says *"Billed every {duration_days} days"* although backend uses one-time Orders (`auto_renew=False`, `STU18-GAP-04`). `:311` uses `Math.round`, while backend `get_discounted_price()` (`payment_models.py:166-167`) uses `price - (price * discount) // 100` (`ceil`), causing a ₹0.01 display-vs-charge discrepancy for some admin-set prices/discounts. `subscription_plans.json:88` says *"Save ₹2,889"* vs. actual `₹1,989` (`STU18-GAP-09`).
   - **Impact:** Parents may expect automatic recurring billing that doesn't exist and see a 1-paisa mismatch on discounted checkouts.
4. **PAR14-GAP-04 (P1 — Student-owned Premium invisible on Web Parent Portal & dead `plan_source` check):**
   - **Evidence:** `ParentPortal.tsx:266` checks only `/api/payment/subscription/{parentId}` (`PAR08-GAP-04`); `SubscriptionPlansPanel.tsx:412` claims child-purchased Premium applies automatically, and `:261` checks `subscription?.plan_source === 'parent'`, which **does not exist** on `SubscriptionStatusResponse` (`payment_models.py:725+`).
   - **Impact:** Parents of Premium students see locked Premium UI on Web despite valid backend entitlements.
5. **PAR14-GAP-05 (P2 — Single-child coverage copy, fragile `children.parent_id` inheritance & stale Flutter state after checkout):**
   - **Evidence:** `SubscriptionPlansPanel.tsx:267` names only `childName` although parent plans cover **all** linked children. `FeatureGatingService.get_parent_id` (`feature_gating_service.py:111-115, 127-132`) silently falls back to Free if `children/{child_id}.parent_id` is blank/missing. Flutter `PaymentController` does not invalidate `ParentDashboardController` or entitlement providers after checkout.
   - **Impact:** Multi-child parents misunderstand coverage, malformed child docs lose Premium access, and Flutter Premium cards stay locked until manual refresh.
6. **PAR14-GAP-06 (P3 — Mixed dark/light Web billing panels & missing Parent payment tests):**
   - **Evidence:** `SubscriptionPlansPanel.tsx:228-303, 404, 418-467` and `ParentPortal.tsx` billing wrapper use dark `bg-slate-900` / `bg-slate-950` / `text-white` alongside light lavender cards. No tests cover multi-child inheritance, student-plan-on-Web, discount-rounding parity, or Flutter `key_id` checkout.

### Shared Backend Dependencies (Tracked in `STU-18`)
- `STU18-GAP-01` (no Student Flutter subscription route), `STU18-GAP-02` (Flutter `key_id`), `STU18-GAP-03` (Flutter missing status/history/reconcile/cancel), `STU18-GAP-04` (cancel leaves `status="active"` & skips history; no recurring subscriptions), `STU18-GAP-05` (invalid signature marks others' orders `failed` before ownership check), `STU18-GAP-06` (renewals discard remaining days; non-transactional activation), `STU18-GAP-07` (`payment.failed` webhooks ignored; non-atomic dedupe), `STU18-GAP-08` (Flutter discount/truncation/copy), `STU18-GAP-09` (hardcoded plan IDs block new SuperAdmin plans).

### Recommendations (Not Confirmed Bugs)
- **Clarify family vs. per-student pricing:** Explicitly state on the pricing card whether one Parent Premium subscription covers **all linked children** (current backend behavior) or per child — current backend covers all linked children at no extra charge.
- **Add a "Manage Family Access" view:** Show each linked child's entitlement source (`Parent plan` vs `Student's own plan`) and expiry so families understand which plan governs which child.
- **True recurring billing (optional future scope):** If automatic monthly renewal is desired, integrate Razorpay Subscriptions (with mandate/UPI Autopay) rather than implying recurrence on one-time Orders; until then, send a renewal reminder email 3 days before `end_date` (`PAR-13`).
