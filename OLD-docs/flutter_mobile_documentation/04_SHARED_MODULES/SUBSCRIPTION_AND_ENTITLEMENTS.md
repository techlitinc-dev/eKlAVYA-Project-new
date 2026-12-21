# SHR-06 — Shared Subscription Plans & Feature Entitlements

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-06` |
| **Module Name** | Shared Subscription Plans, Entitlement Resolution, Parent→Student Inheritance, Status & Premium Gating |
| **Persona** | **Shared** — Student (own payer + inherited parent plan), Parent (own payer covering all linked children), SuperAdmin (plan overrides & manual grant/revoke — `ADM-07`/`ADM-08`) |
| **Priority** | **P1** (**plan deactivation strips/downgrades existing subscribers' entitlements** `ADM07-GAP-02`; **Flutter `PaymentOrderDto` drops `key_id` & lacks status/history/cancel/reconcile calls** `STU18-GAP-02` / `GAP-04`; **Web/Flutter own-plan vs. student-inherited Premium drift** `PAR14-GAP-04`; **advertised Free count limits unenforced** `GAP-08`; **per-request JSON + Firestore override scans** `SHR06-GAP-01`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`), `SHR-02` (`FIREBASE_INTEGRATION.md`); payment capture/webhook/reconcile mechanics are owned by `SHR-07` (`PAYMENT_INTEGRATION.md`); persona screens in `STU-18`, `PAR-14`, `ADM-07`, `ADM-08` |
| **Current implementation status** | **Backend: Partially implemented.** Base catalog `Backend/data/subscription_plans.json` (Free, Premium Monthly ₹999/30d, Premium Yearly ₹9,999/365d) + Firestore `plan_overrides` + `subscriptions/{uid}` (+ `history` subcollection). Two resolution paths coexist: `SubscriptionService.is_premium_active(uid)` (own account only) and `FeatureGatingService.get_entitlements(child_id)` (student's own plan → else parent's plan → `source: student\|parent\|free`). **Web:** `SubscriptionPlansPanel.tsx` (Student & Parent) + ad-hoc `entitlements` checks. **Flutter:** `PaymentController` + `SubscriptionPage` load plans & checkout, **but drop `key_id`, lack status/history/cancel/reconcile APIs, and show misleading demo-mode copy on failure** |
| **Source files analysed** | `Backend/data/subscription_plans.json`, `Backend/services/{subscription_service,feature_gating_service}.py` (full files), `Backend/middleware/subscription_middleware.py`, `Backend/routers/payment_router.py:55-190, 468-790`, `Backend/routers/sathee_ai_router.py:51-65`, `Backend/routers/hermes_router.py:416-429`, `Backend/models/payment_models.py:56-460`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, `Android_App/lib/features/payment/data/{dtos/payment_dtos,datasources/payment_remote_data_source,datasources/razorpay_gateway}.dart`, `Android_App/lib/features/payment/presentation/{controllers/payment_controller,pages/subscription_page}.dart` |

---

## B. Module Purpose

- **Why this module exists:** To define **one authoritative contract** for:
  1. What plans exist, their exact paise pricing, duration, and feature/entitlement keys.
  2. How an account's effective subscription is resolved — including **student-owned Premium**, **parent-owned Premium inherited by all linked children**, **manual SuperAdmin grants**, **cancellation at period end**, and **expiry**.
  3. How backend routes enforce Premium access (`403`) and how Web/Flutter proactively hide or gate Premium actions **before** making blind calls.
- **Scope boundary:** This document owns **plans, entitlements, inheritance, status, and cancellation**. Razorpay order creation, signature/HMAC verification, webhooks, and interrupted-payment reconciliation are specified once in `SHR-07` (`PAYMENT_INTEGRATION.md`).
- **Expected outcome:** Free users keep every free feature and see honest Upgrade CTAs; paying Students and Parents (and their linked children) unlock Premium immediately after server verification; expired, deactivated-plan, or revoked accounts never retain or wrongly lose paid access.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Plan Catalog & Overrides (`subscription_plans.json`, `subscription_service.py:118-202`)

| `plan_id` | Name | Base Price (`price`, paise) | Duration | Key Entitlements (`entitlements` block) | Notes / Copy Defects |
|---|---|---|---|---|---|
| `free` | Free Plan | `0` (₹0) | `365` days (synthetic — never expires) | `hermes_chat_daily_cap: 5`, `hermes_daily_summary: false`, `hermes_score_prediction: false`, `hermes_weekly_report: false`, `hermes_monthly_report: false`, `ai_similar_questions: false`, `ai_rank_prediction: false` | Advertises `"1 diagnostic test"` & `"50 practice questions per month"` — **not enforced anywhere** (`GAP-08`). Lists `"(upgrade required)"` items inside Free `features` |
| `premium_monthly` | Premium Monthly | `99900` (₹999) | `30` days | `hermes_chat_daily_cap: 50`, `hermes_daily_summary: true`, `hermes_score_prediction: true`, `hermes_weekly_report: true`, `hermes_monthly_report: false`, `ai_similar_questions: true`, `ai_rank_prediction: true` | `apply_discount` defaults `False` in `CreateOrderRequest`; SuperAdmin `discount_percentage` override applies via `get_discounted_price()` |
| `premium_yearly` | Premium Yearly | `999900` (₹9,999) | `365` days | Same as Monthly **plus** `hermes_monthly_report: true` | Description hardcodes `"Save ₹2,889 compared to monthly"` (`:88`) — actual savings vs 12×₹999 (₹11,988) is **₹1,989** (`STU18-GAP-09`); SuperAdmin price overrides make hardcoded strings stale (`ADM07-GAP-03`) |

- **SuperAdmin overrides (`plan_overrides/{plan_id}`):** `_with_override` (`subscription_service.py:176-187`) merges `price` (int ≥ 0), `discount_percentage`, and `is_active` from Firestore over the JSON base catalog.
  - **Fail-open read (`:164-174`):** If Firestore throws while loading overrides, it logs a warning and silently uses base catalog prices — a checkout could charge the old price during a Firestore blip (`SHR06-GAP-02`).
  - **Deactivation strips paid access (`ADM07-GAP-02`):** `FeatureGatingService.load_entitlements` (`feature_gating_service.py:79-84`) **omits inactive plans** from `entitlements_map`. `resolve_entitlements` (`:96-102`) then falls back to `premium_yearly` → `premium_monthly` → `free`, so deactivating a plan **downgrades active paid subscribers** (e.g., Yearly loses `hermes_monthly_report`, or everyone drops to Free if both paid plans are deactivated).
  - **`₹0` paid plan trap (`ADM07-GAP-04`):** `price >= 0` override validation permits setting a paid plan to `0`, while `OrderResponse.amount` requires `gt=0` (`payment_models.py:291`) — breaking checkout.
  - **Plan ID validator hardcoded (`payment_models.py:234-245`):** `CreateOrderRequest` only accepts `premium_monthly`, `premium_yearly`, `basic_monthly`, `basic_yearly` — any future SuperAdmin-created plan ID would be rejected (`ADM07-GAP-05`).

### C.2 Two Backend Entitlement Resolution Paths (Must Not Be Confused)

| Path | Entry Point | Resolution Rule | Used By | Caveat |
|---|---|---|---|---|
| **Account-level own subscription** | `SubscriptionService.check_subscription_status(uid)` / `is_premium_active(uid)` (`:369-508`) | Reads **only** `subscriptions/{uid}`. Missing/malformed doc → synthetic Free (`is_active=True, status="free", days_remaining=365, expires_at=now+365d`). Expired active sub lazily updated to `"expired"` (`:417-420`) | `GET /api/payment/subscription/{uid}`, `subscription_middleware.require_premium_subscription` | A Free Parent whose child bought Premium sees `plan_id: "free"` here — Web/Flutter must also check child entitlements to show inherited/student-owned Premium (`PAR14-GAP-04`) |
| **Student-effective entitlements** | `FeatureGatingService.get_entitlements(child_id)` (`feature_gating_service.py:117-147`) | 1) Student's own active paid `subscriptions/{child_id}` → `source: "student"`. 2) Else `children/{child_id}.parent_id` → parent's active paid `subscriptions/{parent_id}` → `source: "parent"` (covers **all** linked children). 3) Else `source: "free"` | `GET /api/hermes/entitlements?child_id=...`, `sathee_ai_router._gate_ai_feature` (`:51-65`), Hermes chat/summary/weekly gates | Per-request `FeatureGatingService()` reloads JSON + streams entire `plan_overrides` collection + up to 3 Firestore doc reads (`SHR06-GAP-01`); lookup exception treats as Free (`:136-139`) |
| **Feature-level middleware** | `check_feature_access(feature_name)` (`subscription_middleware.py:137-200`) | Matches human-readable `feature_name in plan.features` (display strings!) | Legacy helper | Fragile string matching — new code must use `FeatureGatingService.require(child_id, feature_key)` |

- **AI feature gate (`sathee_ai_router.py:51-65`):** SuperAdmin bypasses metering; Student acts on self; Parent resolves via `default_student_scope(principal)` (**first linked child** if `child_id` omitted — multi-child hazard `PAR18-GAP-05`).
- **Manual grants & revocation:** SuperAdmin `grant_premium` writes `subscriptions/{uid}` (`status="active"`), and `revoke_premium` immediately flips status so `is_active()` is false (`test_subscriptions_all_roles.py:196-212`); user `cancel_subscription` sets `cancel_at_period_end=True` and preserves access until `end_date` (`subscription_service.py:540-559`).

### C.3 Web Client (`SubscriptionPlansPanel.tsx`)

- Shared by Student & Parent (`role`, `accountId`, `childName`, `onPlanChange`).
- Loads `/api/payment/plans`, `/api/payment/subscription/{accountId}`, `/api/payment/transactions/{accountId}` in a **coupled `Promise.all`** (`:67-79`) — one failed request (e.g., transactions `500`) blanks the entire plans page (`PAR15-GAP-05`).
- Uses `order.key_id` from `/create-order` (`:105`) before opening Razorpay Checkout; verifies via `/api/payment/verify` sending `razorpay_signature` (`:127-134`).
- Displays hardcoded feature bullets (`STUDENT_PREMIUM_FEATURES`, `PARENT_PREMIUM_FEATURES`, `:24-38`) rather than deriving them from the selected child's live `/api/hermes/entitlements`.

### C.4 Flutter Client (`features/payment/`)

- **`PaymentRemoteDataSource` (`payment_remote_data_source.dart:5-73`):** Implements **only 3** endpoints (`getPlans`, `createOrder`, `verifyPayment`). Missing: `getSubscription`, `getTransactions`, `cancelSubscription`, `reconcileOrder`, `getEntitlements` (`GAP-04`, `PAR15-GAP-02`).
- **`PaymentOrderDto` (`payment_dtos.dart:59-81`):** Parses `order_id`, `amount`, `currency`, `receipt`, `status` — **drops `key_id`** even though `OrderResponse.key_id` exists (`payment_models.py:289`). `RazorpayGatewayImpl` (`razorpay_gateway.dart:65`) accepts `keyId` but `PaymentController.upgrade` (`:111-117`) never passes it, falling back to `--dart-define=RAZORPAY_KEY_ID` (`STU18-GAP-02`).
- **Signature field compatibility (verified non-bug):** Flutter sends `signature` (`payment_remote_data_source.dart:68`) while Web sends `razorpay_signature`; `VerifyPaymentRequest.accept_razorpay_signature_alias` (`payment_models.py:384-389`) accepts **both**. Do not break this alias.
- **Payer scope:** `PaymentController.upgrade` passes `currentSession.actorId` as `parent_id` (`:98`) — for a Student session this is `child_id`, which `_resolve_payer_scope` (`payment_router.py:82-101`) accepts as a self-purchase (`role == "student"`). SuperAdmin gets `403`.
- **Misleading failure copy (`PAR14-GAP-01`):** `payment_controller.dart:148` appends *"In local demo mode the Razorpay checkout cannot complete — the demo account already carries Premium."* to **every** checkout failure, including real users.
- **No entitlement refresh on app resume:** `PaymentState.isPremiumUnlocked` is local controller state only; other features must read `/api/hermes/entitlements`.

---

## D. Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter |
|---|---|---|---|---|
| Plan catalog (Free, Monthly, Yearly) | **Partially implemented** (hardcoded savings/limits `STU18-GAP-09`/`GAP-08`) | `GET /api/payment/plans` (public) | `SubscriptionPlansPanel` | `PaymentController.loadPlans` |
| SuperAdmin price/discount/active overrides | **Partially implemented** (`ADM07-GAP-01`–`04`) | `plan_overrides` merge | Plan editor | Read-only catalog |
| Student self-purchase | **Partially implemented** (`STU18-GAP-02`) | `_resolve_payer_scope` allows student | `/student/subscription` | Route/DTO gaps (`GAP-03`, `STU18-GAP-02`) |
| Parent purchase covering all linked children | **Partially implemented** (`PAR14-GAP-04`/`05`) | `source: "parent"` inheritance | `SubscriptionPlansPanel` | `SubscriptionPage` |
| Effective entitlement query (`/api/hermes/entitlements`) | **Partially implemented** (`SHR06-GAP-01`) | `FeatureGatingService` | Used in Hermes/Parent gates | **Not wired** into payment/feature providers |
| Server-side Premium enforcement (`403`) | **Partially implemented** (multi-child default-child hazard) | `FeatureGatingService.require`, `require_premium_subscription` | Upgrade CTAs | Upgrade cards on `403` |
| Cancel at period end vs. immediate admin revoke | **Partially implemented** (`STU18-GAP-04`) | `POST /cancel/{uid}` & admin `revoke_premium` | Cancel button | **Not implemented** in Flutter DS |
| Expiry & renewal stacking | **Partially implemented** (`STU18-GAP-06`, `ADM08-GAP-04`) | Lazy expiry on read; renewal resets `start_date=now` | Status display | Not implemented |
| Free-tier count limits (1 diagnostic, 50 practice/mo) | **Not implemented** (`GAP-08`) | None | Advertised in plan copy | Advertised in plan copy |

---

## E. Entitlement Resolution Workflows

### E.1 Effective Entitlement Resolution for a Student (Target Contract Preserving Existing Rules)

```mermaid
flowchart TD
    A[Request for child_id<br/>from Student self, linked Parent, or SuperAdmin] --> B[Authorize principal → child_id<br/>SHR-01 authorize_student_target]
    B --> C{subscriptions/child_id<br/>active paid & end_date > now?}
    C -->|Yes| D[source = 'student'<br/>plan_id = student plan]
    C -->|No| E[Read children/child_id.parent_id]
    E --> F{subscriptions/parent_id<br/>active paid & end_date > now?}
    F -->|Yes| G[source = 'parent'<br/>plan_id = parent plan<br/>covers ALL linked children]
    F -->|No / missing / expired / revoked| H[source = 'free'<br/>plan_id = 'free']
    D & G & H --> I[Load entitlements for plan_id<br/>RETAIN entitlements of grandfathered plans<br/>even if is_active=false for new sales ADM07-GAP-02]
    I --> J[Return flags + hermes_chat_daily_cap<br/>+ plan + plan_id + source]
    J --> K{Feature flag enabled?}
    K -->|Yes| L[Execute feature & meter usage]
    K -->|No| M[403 Premium upgrade message<br/>UI shows View Plans CTA]
```

### E.2 Subscription Lifecycle States

| State | Stored `status` | `cancel_at_period_end` | `is_active()` / `is_premium_active` | Effective Access |
|---|---|---|---|---|
| No document / Free | *(none)* or `"free"` | `false` | Free active; Premium `false` | Free entitlements (5 Hermes turns/day) |
| Newly verified / granted | `"active"` | `false` | `true` (until `end_date`) | Full plan entitlements (`source: student` or `parent`) |
| User cancelled renewal | `"active"` | `true` | `true` until `end_date`, then `false` | Full Premium until `end_date`; UI shows "Cancels on `<date>`" |
| Expired (lazy sweep on read) | `"expired"` | any | `false` | Free entitlements |
| Admin revoked | `"cancelled"` / `"revoked"` | `false` | `false` immediately | Free entitlements immediately |
| Plan deactivated by admin (target fix `ADM07-GAP-02`) | `"active"` | any | `true` until `end_date` | **Grandfathered plan entitlements** until `end_date`; hidden from new purchases |

---

## F. Subscription & Entitlement API Contract

| Method & Path | Auth / Role | Request | Success Response | Errors |
|---|---|---|---|---|
| `GET /api/payment/plans` | **Public** (no auth) | — | `200`: `List[SubscriptionPlan]` (`plan_id`, `name`, `price` paise, `duration_days`, `features[]`, `currency`, `is_active`, `description`, `discount_percentage`) — **note:** `entitlements` is not in `SubscriptionPlan` response model | `500` |
| `GET /api/payment/subscription/{parent_id}` | Parent or Student **self only** (`_resolve_payer_scope`) | Path `parent_id` = own UID | `200`: `SubscriptionStatusResponse` (`is_active`, `plan_name`, `plan_id`, `days_remaining`, `expires_at`, `features[]`, `auto_renew`, `status`, `cancel_at_period_end`, `amount_paid`) | `401`, `403`, `500` |
| `GET /api/hermes/entitlements?child_id=...` | Student self, linked Parent, SuperAdmin | Optional `child_id` (defaults to self / first linked child) | `200`: `{hermes_chat_daily_cap: 5\|50, hermes_daily_summary, hermes_score_prediction, hermes_weekly_report, hermes_monthly_report, ai_similar_questions, ai_rank_prediction, plan: "free"\|"premium", plan_id, source: "free"\|"student"\|"parent"}` | `401`, `403`, `404` (unknown child), `500` |
| `POST /api/payment/cancel/{parent_id}` | Parent or Student **self only** | — | `200`: `SubscriptionDetails` (`cancel_at_period_end: true`, access until `end_date`) | `401`, `403`, `400`/`404` (no active sub), `500` |
| `POST /api/payment/create-order` | Parent or Student self | `{plan_id, parent_id?, apply_discount?: false}` | `201`: `OrderResponse` (`order_id`, `key_id`, `amount`, `currency`, `receipt`, `created_at`, `status`) — details in `SHR-07` | `400`/`422` (inactive/free/₹0 plan), `401`, `403`, `500`/`503` |
| `POST /api/payment/verify` | Order owner | `{order_id, payment_id, signature}` (or `razorpay_signature`) | `200`: `SubscriptionDetails` — details in `SHR-07` | `400`, `403`, `422`, `500` |
| `GET /api/payment/transactions/{parent_id}` | Parent or Student self | — | `200`: `List[TransactionRecord]` — details in `SHR-07` | `401`, `403`, `500` |
| `POST /api/payment/reconcile/{order_id}` | Order owner | — | `200`: reconciliation result — details in `SHR-07` | `401`, `403`, `404`, `500` |

### F.1 Example `GET /api/hermes/entitlements` Response (Student-Owned Premium)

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
  "source": "student"
}
```

### F.2 Premium `403` Error Shape

`FeatureGatingService.require` raises `HTTPException(403, detail="'<Feature Label>' is a Premium feature. Upgrade via /api/payment/plans to unlock it.")`, which `core/errors.py:180-192` serializes as:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "'AI rank prediction' is a Premium feature. Upgrade via /api/payment/plans to unlock it.",
    "details": {},
    "request_id": "req_..."
  }
}
```

> **Client rule (`SHR03-GAP-01`):** Because backend mislabels `403` `HTTPException`s as `code: "VALIDATION_ERROR"`, clients must detect Premium gates by **`httpStatus == 403` + message/detail match** (or the dedicated `require_premium_subscription` dict detail) — never by `code` alone.

---

## G. Database & Configuration Contract

| Store | Path / Key | Fields | Ownership & Consistency Notes |
|---|---|---|---|
| Base catalog | `Backend/data/subscription_plans.json` (override path `SUBSCRIPTION_PLANS_PATH`, `feature_gating_service.py:31-34`) | `plan_id`, `name`, `price`, `duration_days`, `features[]`, `entitlements{}`, `currency`, `is_active`, `description`, `discount_percentage` | File-based; loaded from disk on every `SubscriptionService()` / `load_entitlements()` call |
| Admin overrides | `plan_overrides/{plan_id}` | `price`, `discount_percentage`, `is_active`, `updated_at`, `updated_by` | Full-collection `.stream()` on every read; fail-open to base on error (`SHR06-GAP-02`) |
| Current subscription | `subscriptions/{account_uid}` (`account_uid` = `parent_id` **or** `child_id`) | `subscription_id`, `parent_id` (= account UID even for students), `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `auto_renew`, `cancel_at_period_end`, `payer_role`, `amount_paid`, `currency`, `payment_id`, `order_id`, `created_at`, `updated_at` | Single active record per account; non-transactional writes (`SHR02-GAP-04`); renewal resets `start_date=now` instead of stacking (`STU18-GAP-06`) |
| Subscription history | `subscriptions/{account_uid}/history/{subscription_id}` | Snapshot of each activation (`SubscriptionDetails`) | Queried for payment-ID idempotency (`subscription_service.py:270-273`) |
| Family link | `children/{child_id}.parent_id` | `parent_id` | Required for Parent→Student inheritance (`feature_gating_service.py:111-115, 127`) |
| Usage metering | Hermes daily chat usage / AI usage docs (`ai_contract.meter_usage`) | Per-student daily counters | Chat cap resets on IST/UTC day boundary (`ADM03-GAP-05`) |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Complete `PaymentRemoteDataSource` & DTOs (`GAP-04`, `STU18-GAP-02`):**
   - Add `keyId` (`json['key_id']`) and `createdAt` to `PaymentOrderDto`, and pass `keyId: order.keyId` into `RazorpayGateway.checkout` (`razorpay_gateway.dart:38-45` already accepts it).
   - Add `SubscriptionStatusDto`, `SubscriptionDetailsDto`, `TransactionRecordDto`, and `EntitlementsDto` (with `source` enum `student | parent | free`).
   - Add data-source methods: `getSubscription(uid)`, `getTransactions(uid)`, `cancelSubscription(uid)`, `reconcileOrder(orderId)`, and `getEntitlements({childId})` → `GET /api/hermes/entitlements`.
2. **Role-aware `SubscriptionController` & `EntitlementProvider`:**
   - Replace local `isPremiumUnlocked` booleans with a server-backed `entitlementProvider(childId)` (Riverpod `FutureProvider.autoDispose.family`) invalidated after successful `/verify` or `/reconcile`, on login, and on app resume.
   - For **Student**: show own plan status (`/api/payment/subscription/{child_id}`) **and** effective entitlements (`source` tells the student "Included with your parent's Premium plan" when `source == 'parent'`, disabling self-purchase nags while inherited Premium is active).
   - For **Parent**: show own plan + payment history, and for each linked child show effective entitlement (`source: 'student'` → "Child has their own Premium plan", `source: 'parent'` → "Covered by your plan", `source: 'free'` → Upgrade CTA) (`PAR14-GAP-04`).
   - Keep plans, subscription, and transactions in **independent** async states so a failed `/transactions` call never hides the Upgrade buttons (`PAR15-GAP-05`).
3. **Premium feature gating in UI:**
   - Before calling gated endpoints (`/api/ai-hub/rank/predict`, `/qa/generate-similar-questions`, Hermes daily/weekly summaries), check `EntitlementsDto`; if `false`, render an `UpgradePromptCard` (Light Lavender, listing the exact locked benefit) instead of firing a request that returns `403`.
   - Always pass explicit `child_id` for multi-child Parents — never rely on `default_student_scope` (`PAR18-GAP-05`).
   - Handle `403` responses gracefully by invalidating `entitlementProvider` (in case an admin revoked access mid-session) and showing the Upgrade card.
4. **Cancellation, renewal & recovery UI:**
   - Add "Cancel Renewal" (with `ConfirmDialog` explaining access continues until `end_date`), "Renew / Extend Plan", and "Check Payment Status" (`/reconcile/{order_id}`) for interrupted orders (`SHR-07`).
   - Remove the hardcoded demo-mode failure suffix in `payment_controller.dart:148` (`PAR14-GAP-01`); surface real `ApiError.message` + `requestId`.
5. **Pricing & copy accuracy:**
   - Compute displayed yearly savings dynamically (`12 * monthly.price - yearly.price`, formatted in INR) rather than hardcoding `"₹2,889"` (`STU18-GAP-09`, `ADM07-GAP-03`).
   - Display prices from `GET /api/payment/plans` only; never hardcode `₹999`/`₹9,999` in widgets.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Grandfather plan entitlements & fail-closed overrides (`ADM07-GAP-02`, `SHR06-GAP-02`):** Keep entitlements resolvable for inactive plans when an existing `subscriptions/{uid}` references them (only filter `is_active` in `/plans` & `/create-order`); return `503` rather than silently charging stale base prices when `plan_overrides` read fails in production; reject `price <= 0` for paid plans | Deactivating a plan stops new sales without downgrading active subscribers | `ADM-21` Wave 0 Step 0.5 |
| 2 | **Fix renewal stacking, expiry sweeper & Free-tier policy (`STU18-GAP-06`, `GAP-08`, `ADM08-GAP-04`):** Stack remaining days on same-plan renewal inside a Firestore transaction; add scheduled expiry sweeper; either enforce Free diagnostic/practice counters or align `subscription_plans.json` marketing copy (`GAP-08` owner decision) | Renewals never lose paid days; `/users` & `/subscriptions` agree | `SHR-02` Step 4 (transactions) |
| 3 | **Add effective-family subscription summary & multi-child `child_id` (`PAR14-GAP-04`, `PAR18-GAP-05`):** Expose effective plan/source consistently to Parent views (or have clients query `/api/hermes/entitlements?child_id=` per child); require explicit `child_id` for multi-child AI gates | Zero status drift between `/users`, `/subscriptions`, and Parent Portal | Step 1 |
| 4 | **Cache catalog & overrides safely (`SHR06-GAP-01`):** Cache parsed JSON catalog at startup; cache `plan_overrides` with short TTL + invalidation on admin write (instead of full `.stream()` per AI call); reuse a single `SubscriptionService` instance | Bounded Firestore reads per gated request | Step 1 |
| 5 | **Complete Flutter payment/entitlement data & presentation layer:** Implement §H DTOs, data-source methods, `key_id` passthrough, role-aware Subscription & Plans screen, per-child entitlement providers, Upgrade cards, and remove demo failure copy | Free, Premium-own, and Premium-inherited states work on Android & iOS | Steps 1–3; `SHR-07` |
| 6 | **Decouple Web `SubscriptionPlansPanel` loaders & show inheritance (`PAR14-GAP-04`, `PAR15-GAP-05`):** Replace coupled `Promise.all` with independent section states; surface student-owned Premium on Parent view; compute savings dynamically | Web matches Flutter & backend entitlement truth | Step 3 |
| 7 | **Run subscription & entitlement test matrix (§J):** Cover Free, Student-paid, Parent-paid multi-child, expired, cancelling, deactivated-plan grandfathering, admin revoke, and `403` gating on Web & Android | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR06-T01` | Public plan catalog | Backend + Web/Flutter widget | `GET /api/payment/plans` returns active plans with integer paise; yearly savings computed dynamically (`₹1,989` at base prices) |
| `SHR06-T02` | Free account gating | Backend + Flutter widget | Free user gets `200` on core learning/PYQ, `hermes_chat_daily_cap: 5`, and `403` on rank/similar/daily/weekly; UI shows Upgrade card without blind `403` spam |
| `SHR06-T03` | Student self-purchase | Backend + Android staging (`rzp_test_*`) | Student buys Monthly → `source: "student"` → all Premium flags unlock on Student & linked Parent views |
| `SHR06-T04` | Parent purchase covers all linked children | Backend + Flutter widget | Parent `P3` buys Yearly → **both** `S3a` and `S3b` resolve `source: "parent"`, `hermes_monthly_report: true`; Parent cancellation keeps access until `end_date` |
| `SHR06-T05` | Student-owned Premium visible to Free Parent | Web DOM + Flutter widget | Free Parent `P3` viewing `S3b` sees "Child has Premium (student plan)" and unlocked briefings, not a false Free-only block (`PAR14-GAP-04`) |
| `SHR06-T06` | Plan deactivation grandfathering (`ADM07-GAP-02`) | Backend API | Deactivate `premium_yearly` → new orders `400`/`503`, but existing Yearly subscriber **retains** `hermes_monthly_report: true` until `end_date` |
| `SHR06-T07` | `₹0` paid plan & override outage (`ADM07-GAP-04`, `SHR06-GAP-02`) | Backend API | Setting paid plan price `0` → `422`; forced `plan_overrides` read failure in prod → `503` (never charges stale price) |
| `SHR06-T08` | Renewal stacking & idempotency (`STU18-GAP-06`) | Backend staging | Renewing 10 days before expiry extends `end_date` by full `duration_days` from prior `end_date`; duplicate `/verify` does not double-extend |
| `SHR06-T09` | Expiry & immediate admin revoke | Backend + Flutter widget | Past `end_date` → `status: "expired"`, Free entitlements; admin `revoke_premium` → immediate `403` on next gated call; UI invalidates cached entitlements |
| `SHR06-T10` | Multi-child explicit `child_id` | Backend API | Parent with 2 children passing `child_id=S3b` gates/meters `S3b` (never silently defaults to `S3a`) |
| `SHR06-T11` | Flutter `key_id` & interrupted recovery | Android unit + device | Release build without `--dart-define=RAZORPAY_KEY_ID` opens Razorpay using `OrderResponse.key_id`; interrupted order reconciles (`SHR-07`) |
| `SHR06-T12` | Bounded Firestore reads per gated call | Backend staging | Repeated `/api/hermes/entitlements` calls do not re-stream `plan_overrides` on every request (`SHR06-GAP-01`) |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ADM07-GAP-02` (P1 — Deactivating a plan strips/downgrades existing subscribers' entitlements):**
   - **Evidence:** `feature_gating_service.py:79-84` drops inactive plans from `entitlements_map`, and `resolve_entitlements` (`:96-102`) falls back to `premium_yearly` → `premium_monthly` → `free`.
   - **Required fix:** Step 1 (grandfather entitlements for existing subscribers until `end_date`).

2. **`STU18-GAP-02` / `GAP-04` (P1 — Flutter drops `key_id` and lacks subscription status, history, cancel & reconcile calls):**
   - **Evidence:** `payment_dtos.dart:59-81` omits `key_id`; `payment_controller.dart:111-117` never passes `keyId`; `payment_remote_data_source.dart:5-21` implements only 3 endpoints.
   - **Required fix:** Step 5.

3. **`PAR14-GAP-04` / `PAR18-GAP-05` (P1 — Own-account status vs. student-effective entitlements drift & first-child default):**
   - **Evidence:** `check_subscription_status` reads only `subscriptions/{uid}` (`subscription_service.py:393`), while `FeatureGatingService` inherits from the parent (`feature_gating_service.py:122-133`). `sathee_ai_router.py:63` uses `default_student_scope` (first linked child) when `child_id` is omitted.
   - **Required fix:** Steps 3, 5 & 6.

4. **`SHR06-GAP-01` (P2 — Per-request plan JSON reload & full `plan_overrides` collection scan):**
   - **Evidence:** `FeatureGatingService.get_entitlements` calls `load_entitlements()` (`:142`), which opens `subscription_plans.json` and streams all of `plan_overrides` (`:62-87`) on every gated request; `SubscriptionService._load_plan_overrides` (`:164-174`) does the same.
   - **Required fix:** Step 4.

5. **`SHR06-GAP-02` (P1 — Plan overrides fail open to base catalog prices; `₹0` paid plans & hardcoded plan-ID validator):**
   - **Evidence:** `subscription_service.py:172-174` swallows Firestore errors and returns `{}` (base prices); `_with_override` allows `price == 0` (`:181`) while `OrderResponse.amount` requires `> 0`; `CreateOrderRequest.validate_plan_id` (`payment_models.py:234-245`) hardcodes 4 plan IDs (`ADM07-GAP-04`/`05`).
   - **Required fix:** Step 1.

6. **Cross-referenced catalog & client gaps:** `GAP-08` (Free "1 diagnostic test" / "50 practice questions per month" unenforced), `STU18-GAP-06` (renewal resets `start_date=now`), `STU18-GAP-09` / `ADM07-GAP-03` (hardcoded `"Save ₹2,889"` and stale override strings), `PAR14-GAP-01` (`payment_controller.dart:148` demo-mode failure copy), `PAR15-GAP-05` (coupled `Promise.all` in `SubscriptionPlansPanel.tsx:67-71`).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Make `FeatureGatingService` the **single** backend entry point for feature checks (passing `child_id` explicitly), and add a lightweight `/api/payment/subscription-summary` (or extend `/api/hermes/entitlements`) so clients never guess which of the two resolution paths to call.
- **Recommendation:** Store `entitlements` snapshot on `subscriptions/{uid}` at activation time (alongside `plan_snapshot` for payments, `ADM-21` Step 0.5) so historical subscribers keep exactly what they paid for even if plan features change later.
- **Assumption:** One Parent Premium subscription covers **all** currently linked children (`PAR-19` §K.1); per-child pricing is **not** assumed.
- **Recommendation:** Never cache entitlement decisions on-device beyond the current session without server revalidation on high-cost AI endpoints — backend `FeatureGatingService.require` remains the sole authority.
