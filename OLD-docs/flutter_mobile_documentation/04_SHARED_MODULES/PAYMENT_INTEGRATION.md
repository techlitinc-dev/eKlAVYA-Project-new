# SHR-07 — Shared Razorpay Payment Integration & Ledger Integrity

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-07` |
| **Module Name** | Shared Razorpay Order Creation, Checkout, Server Verification, Webhook Processing, Reconciliation & Transaction Ledger |
| **Persona** | **Shared** — Student (self-payer), Parent (self-payer covering linked children), SuperAdmin (read-only reports & plan overrides — blocked from payer routes) |
| **Priority** | **P0** (**Docker/Python ≤3.13 startup crash** `PAR15-GAP-01`; **invalid-signature attempt marks another user's order `failed` before ownership check** `STU18-GAP-05`; **live plan-price check strands in-flight orders after admin price edit** `ADM07-GAP-01`; **non-atomic webhook dedupe & `order.paid` `awaiting_payment_captured` dedupe trap** `SHR07-GAP-01`; **no `payment.failed`/refund webhooks** `STU18-GAP-07` / `ADM09-GAP-01`) |
| **Dependencies** | `SHR-06` (`SUBSCRIPTION_AND_ENTITLEMENTS.md` — plans, entitlements & activation), `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-02` (`FIREBASE_INTEGRATION.md` — transactions); persona views in `STU-18`, `PAR-14`, `PAR-15`, `ADM-09` |
| **Current implementation status** | **Backend: Partially implemented / Broken–inconsistent.** `payment_router.py` uses `Any`/`Optional` without importing them (`:20, 82` → crashes FastAPI on Python ≤3.13). Signature + captured-amount + ownership verification exists (`payment_service.py:310-407`), plus HMAC webhook receiver (`payment_router.py:792-918`) and `/reconcile/{order_id}` (`:921-981`), **but** failure mutation precedes ownership check, live plan price is re-checked at verify time, webhook dedupe is non-atomic, `payment.failed`/refunds are ignored, and ledger writes are non-transactional. **Web:** `loadRazorpayCheckout()` + `SubscriptionPlansPanel` checkout & verify. **Flutter:** `razorpay_flutter` gateway with 5-min timeout & listener cleanup, **but drops `key_id`, lacks history/reconcile/cancel calls, and shows demo-mode copy on real failures** |
| **Source files analysed** | `Backend/routers/payment_router.py` (full 981 lines), `Backend/services/{payment_service,razorpay_client,subscription_service}.py`, `Backend/models/payment_models.py`, `Frontend_Website/src/lib/razorpay.ts`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx:91-160`, `Android_App/lib/features/payment/data/{datasources/razorpay_gateway,datasources/payment_remote_data_source,repositories/payment_repository_impl}.dart`, `Android_App/lib/features/payment/presentation/controllers/payment_controller.dart`, `Android_App/android/app/src/main/AndroidManifest.xml` |

---

## B. Module Purpose

- **Why this module exists:** To specify the **complete, tamper-proof payment lifecycle** so that:
  1. Premium is **never** activated from a frontend success callback alone — only after server-side Razorpay signature + provider capture + amount/currency + ownership verification (or a valid HMAC-signed webhook / authenticated reconcile).
  2. Interrupted payments (app killed, browser closed, network drop after UPI/card debit) are recoverable via `/reconcile/{order_id}` without double-charging.
  3. Failed, pending, cancelled, duplicate, and refunded payments are recorded accurately in `transactions` and `subscriptions/{uid}/history`.
- **Who uses it:** Student & Parent Subscription screens, SuperAdmin Payments report (`ADM-09`), backend payment maintainers, and QA running Razorpay **test-mode** verification.
- **Expected outcome:** Every rupee captured in Razorpay maps to exactly one idempotent activation and an auditable ledger row; no user can activate another account's order, corrupt another user's order status, or lose paid access due to a subsequent plan edit.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Payment Pipeline (`payment_router.py`, `payment_service.py`, `razorpay_client.py`)

| Stage | Implementation | Confirmed Defect |
|---|---|---|
| **Startup import** | `payment_router.py:20` imports `from typing import List` only; `_resolve_payer_scope(current_user: Any, requested_id: Optional[str] = None)` (`:82`) evaluates annotations at import time | **`PAR15-GAP-01` (P0):** `NameError: name 'Any' is not defined` on Python ≤3.13 / `Backend/Dockerfile` (`python:3.12-slim`). Hidden on Python 3.14 (PEP 649 lazy annotations) |
| **Payer scope** | `_resolve_payer_scope` (`:82-101`) allows `parent` → `parent_id` or `student` → `child_id` self only; rejects SuperAdmin (`403`) | Solid BOLA guard on `/create-order`, `/verify`, `/subscription/{id}`, `/transactions/{id}`, `/cancel/{id}`, `/reconcile/{id}` |
| **Order creation** (`payment_service.py:152-270`) | Validates account exists (student → `children/{id}`, parent → `parents/{id}` **except hardcoded `parent_demo_eklavya`, `parent_demo_rajesh`, `test_parent_123` always `True`** `:634`), checks `plan.is_active` & `amount > 0`, calls `razorpay_client.create_order(notes={parent_id, account_id, payer_role, plan_id, plan_name})`, writes `transactions` row `status="pending"` (`:228-235`), returns `OrderResponse(key_id=...)` | Non-atomic: if Razorpay order succeeds but Firestore `record_transaction` fails (`:507-511`), an orphan Razorpay order exists with no local ledger row. Does **not** persist `plan_snapshot` (`ADM07-GAP-01`). Duplicate taps create multiple pending orders |
| **Signature verify & capture check** (`payment_service.py:310-407`) | 1) `utility.verify_payment_signature`. 2) `fetch_order(order_id)`. 3) Read `notes.parent_id`/`plan_id`. 4) Check `expected_parent_id == notes.parent_id`. 5) `fetch_payment` → require `status=="captured"`, `captured is True`, matching `order_id`, `amount`, `currency`. 6) Re-check `order.amount == live plan price`. 7) `activate_subscription` + `_update_transaction_status(completed)` | **1)** Invalid signature calls `handle_payment_failure(order_id)` (`:327`) **before** ownership check (`:352`) — anyone can mark a victim's order `failed` (`STU18-GAP-05`). **2)** Ownership mismatch & live-price mismatch raise `PaymentServiceError` → router returns **`500`** instead of `403`/`400` (`:450-456`). **3)** Live plan-price check (`:371-374`) breaks after admin price/discount edit (`ADM07-GAP-01`) |
| **Webhook receiver** (`payment_router.py:792-918`) | Requires `RAZORPAY_WEBHOOK_SECRET` (`503` if unset); verifies `HMAC-SHA256(raw_body)` against `X-Razorpay-Signature` via `hmac.compare_digest`; dedupes via `webhook_events/{event_id}`; handles `payment.captured` & `order.paid`; re-fetches order from Razorpay and checks amount/currency/live plan price | **1)** `ledger.get()` (`:835`) + `ledger.set()` (`:911`) are **non-atomic** (`SHR07-GAP-01`). **2)** `order.paid` without embedded payment writes `processed: False, outcome: "awaiting_payment_captured"` (`:886-892`) — a later retry with the **same `event_id`** is discarded as `duplicate: True`. **3)** Ignores `payment.failed` & `refund.*` (`:908-909` `STU18-GAP-07`, `ADM09-GAP-01`). **4)** Live plan-price check (`:873-877`) (`ADM07-GAP-01`) |
| **Reconcile** (`payment_router.py:921-981`) | Checks ownership from provider `order.notes.parent_id` (`:945`), fetches `order.payments`, activates if a `captured` payment exists | If no captured payment (`:964-966`), returns `reconciled: False` **without** marking locally `failed` attempts as `failed` (`PAR15-GAP-03`); live plan-price check (`:951-954`) (`ADM07-GAP-01`) |
| **Ledger writes** (`payment_service.py:425-511, 652-709`) | `transactions/{txn_uuid}` created `pending`; `_update_transaction_status` queries `.where("order_id","==",order_id).limit(1)` and updates `status`, `payment_id`, `error_message`, `completed_at`, `updated_at` | `_update_transaction_status` **swallows all exceptions** (`:707-709`) — subscription can activate while transaction stays `pending`. `get_transaction_history` (`:541-547`) streams all user rows and string-sorts `str(created_at)` in Python (`SHR02-GAP-05`, `ADM09-GAP-03`). `TransactionRecord` has no `updated_at` field in model (`PAR15-GAP-04`) |

### C.2 Web Checkout (`Frontend_Website/src/lib/razorpay.ts`, `SubscriptionPlansPanel.tsx`)

- `loadRazorpayCheckout()` (`razorpay.ts:5-28`): singleton `<script src="https://checkout.razorpay.com/v1/checkout.js">` loader with reset-on-error. Browser console logs Razorpay's own benign warning `Unrecognized feature: 'web-share'` (originating inside Razorpay's iframe/checkout script, not eKLAVYA code).
- `SubscriptionPlansPanel.handleCheckout` (`:91-160`): creates order → reads `order.key_id` → opens `new window.Razorpay({key, order_id, amount, currency, name, description, prefill, handler})` → POSTs `/api/payment/verify` with `razorpay_signature` → refreshes plans/subscription/transactions.
- Pending order recovery: stores `pendingOrderId` in component state (`:61, 108, 138`) — **lost on page refresh** unless recovered from `/transactions` (`PAR15-GAP-03`).

### C.3 Flutter Checkout (`razorpay_gateway.dart`, `payment_controller.dart`)

- `RazorpayGatewayImpl.checkout` (`razorpay_gateway.dart:55-115`):
  - Resolves `keyId ?? String.fromEnvironment('RAZORPAY_KEY_ID')`; rejects empty/`rzp_test_demo`.
  - Subscribes to `EVENT_PAYMENT_SUCCESS` / `EVENT_PAYMENT_ERROR`, opens `_razorpay.open({...})`, enforces a **5-minute timeout** ("Checkout timed out or was closed. Reconcile the order before paying again."), and always calls `_razorpay.clear()` in `finally`.
  - **Gaps:** `PaymentController` never passes `keyId` (`STU18-GAP-02`); prefill `contact`/`email` are empty strings (`:94`); `EVENT_PAYMENT_ERROR` from user dismissing the sheet may surface as "Checkout failed: ... demo account already carries Premium" (`payment_controller.dart:144-149`).
- **AndroidManifest (`AndroidManifest.xml`):** Declares `INTERNET` and `CAMERA` only. **No `<queries>` for `upi://pay` / Razorpay intent visibility** (`SHR07-GAP-04`), which Android 11+ package-visibility rules require for reliable UPI app discovery.
- **No pending-order persistence:** `PaymentController` holds no persisted `pendingOrderId` and has no `reconcileOrder` / `getTransactions` method (`GAP-04`, `PAR15-GAP-02`).

---

## D. Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter |
|---|---|---|---|---|
| Create Razorpay order (Student & Parent self) | **Partially implemented** (`PAR15-GAP-01`, `ADM07-GAP-01`) | `POST /api/payment/create-order` (`201`) | Working | Missing `key_id` in DTO |
| Native / Web Razorpay Checkout | **Partially implemented** | `key_id` in `OrderResponse` | `checkout.js` + `key_id` | `razorpay_flutter` (needs `key_id` + UPI queries) |
| Server signature + capture verification | **Partially implemented** (`STU18-GAP-05`, `ADM07-GAP-01`) | HMAC signature + fetch payment/order | Calls `/verify` | Calls `/verify` (`signature` alias supported) |
| Webhook activation (`payment.captured`, `order.paid`) | **Partially implemented** (`SHR07-GAP-01`, `ADM07-GAP-01`) | HMAC + `webhook_events` ledger | N/A (server-to-server) | N/A |
| Failed & refunded payment tracking | **Not implemented / Partially implemented** (`STU18-GAP-07`, `ADM09-GAP-01`, `PAR15-GAP-03`) | Only invalid-signature marks `failed`; `payment.failed`/`refund.*` ignored | Displays `status` pill only | Not implemented |
| Interrupted-payment reconcile | **Partially implemented** (`PAR15-GAP-03`) | `POST /api/payment/reconcile/{order_id}` | Button on pending state (lost on refresh) | **Not implemented** |
| Transaction history ledger | **Partially implemented** (`PAR15-GAP-02`/`04`) | `GET /api/payment/transactions/{uid}` | In `SubscriptionPlansPanel` | **Not implemented** |
| Renewal, cancel at period end & admin revoke | **Partially implemented** (`STU18-GAP-04`/`06`) | `cancel` keeps access; `revoke` immediate | Cancel button | **Not implemented** |
| Refund initiation | **Not implemented** (Dashboard-only today) | No refund endpoint (`ADM-21` §K.1) | None | None |

---

## E. Payment Lifecycle Diagrams & State Machines

### E.1 End-to-End Checkout, Verification, Webhook & Recovery

```mermaid
sequenceDiagram
    autonumber
    actor U as Student / Parent
    participant App as Web / Flutter Client
    participant BE as FastAPI (/api/payment)
    participant FS as Firestore
    participant RZ as Razorpay API / Checkout

    U->>App: Tap Upgrade (Premium Monthly / Yearly)
    App->>BE: POST /create-order {plan_id, parent_id?} (Bearer self)
    BE->>BE: Verify self-scope + active plan + amount > 0
    BE->>RZ: POST /v1/orders (amount paise, notes={parent_id, plan_id, payer_role})
    RZ-->>BE: order_id, amount, status=created
    BE->>FS: transactions/{txn_id} (status=pending, plan_snapshot, amount)
    BE-->>App: 201 {order_id, key_id, amount, currency, receipt}
    App->>RZ: Open Checkout (key=key_id, order_id, amount)
    alt User completes payment
        RZ-->>App: onSuccess {razorpay_payment_id, razorpay_order_id, razorpay_signature}
        App->>BE: POST /verify {order_id, payment_id, signature} (Bearer self)
        BE->>BE: 1) Verify HMAC signature BEFORE any write<br/>2) Fetch order → verify notes.parent_id == caller<br/>3) Fetch payment → captured, order/amount/currency match<br/>4) Match order-time plan_snapshot (NOT live edited price)
        BE->>FS: Transaction: activate subscription + history + mark txn completed (atomic)
        BE-->>App: 200 SubscriptionDetails → invalidate entitlements → Premium unlocked
        RZ--)BE: Webhook payment.captured (X-Razorpay-Signature)
        BE->>FS: Atomic claim webhook_events/{event_id} → idempotent no-op (already active)
    else App killed / browser closed / timeout after debit
        Note over App,BE: Webhook payment.captured activates in background;<br/>OR user taps "Check Status" on pending row
        App->>BE: POST /reconcile/{order_id} (Bearer self)
        BE->>RZ: Fetch order + order.payments (verify notes.parent_id == caller)
        alt Captured payment found
            BE->>FS: Idempotent activate + mark txn completed
            BE-->>App: {reconciled: true, subscription_id} → Premium unlocked
        else Failed attempt only
            BE->>FS: Mark txn failed + error_message
            BE-->>App: {reconciled: false, order_status, failed: true}
        else Still created / authorized
            BE-->>App: {reconciled: false, order_status: "created"} → keep polling / retry checkout
        end
    else User cancels sheet / payment fails
        RZ-->>App: onError / dismiss → honest cancelled/failed message (NO demo copy)
        RZ--)BE: Webhook payment.failed → mark txn failed + reason
    end
```

### E.2 Transaction & Subscription State Transitions

| Event | `transactions.status` | `subscriptions/{uid}.status` | Premium Access | Notes |
|---|---|---|---|---|
| Order created | `pending` | unchanged | unchanged | Multiple `pending` orders may exist; each has unique `order_id` |
| Valid `/verify`, `payment.captured` webhook, or `/reconcile` with capture | `completed` | `active` (new `end_date`) | **Granted/extended** | Idempotent by `payment_id` & `order_id` (`subscription_service.py:256-273`) |
| Invalid signature submitted by **owner** | `failed` (`error_message="Invalid payment signature"`) | unchanged | unchanged | Must only run **after** confirming order belongs to caller (`STU18-GAP-05`) |
| `payment.failed` webhook / reconcile finds only failed attempts (target) | `failed` (provider reason) | unchanged | unchanged | Currently ignored (`STU18-GAP-07`) |
| User cancels renewal | unchanged (`completed`) | `active` + `cancel_at_period_end=true` | Until `end_date` | No refund; no auto-renew |
| Subscription reaches `end_date` | unchanged | `expired` | Revoked → Free | Lazy on read + scheduled sweeper (`ADM08-GAP-04`) |
| Admin `revoke_premium` | unchanged | `cancelled` / `revoked` | **Immediate** Free | Distinct from user cancel (`test_subscriptions_all_roles.py:196-212`) |
| `refund.processed` webhook (target) | `refunded` | `revoked` / `cancelled` per policy | Revoked per policy | Currently `ignored:refund.processed` (`ADM09-GAP-01`) |

---

## F. Payment API & Webhook Contract

All user endpoints are under `/api/payment` and require `Authorization: Bearer <parent_or_student_JWT>`. SuperAdmin JWTs receive `403 "Only student or parent accounts can manage subscriptions"`.

### F.1 `POST /api/payment/create-order` (`201`)

- **Request (`CreateOrderRequest`):**

```json
{
  "parent_id": "optional_own_uid",
  "plan_id": "premium_monthly",
  "apply_discount": false
}
```

- **Success (`201`, `OrderResponse`):**

```json
{
  "order_id": "order_MNxkZ1aB2cD3eF",
  "key_id": "rzp_test_xxxxxxxxxxxx",
  "amount": 99900,
  "currency": "INR",
  "receipt": "rcpt_20261216_103000_AB12",
  "created_at": "2026-12-16T10:30:00Z",
  "status": "created"
}
```

- **Errors:** `400`/`422` (`free` plan, inactive plan, `amount <= 0`, invalid `plan_id`), `401`, `403` (other user's `parent_id` or SuperAdmin), `500`/`503` (Razorpay unconfigured/unreachable).

### F.2 `POST /api/payment/verify` (`200`)

- **Request (`VerifyPaymentRequest`):** `{ "order_id": "order_...", "payment_id": "pay_...", "signature": "..." }` — `razorpay_signature` is accepted as an alias (`payment_models.py:384-389`).
- **Success (`200`):** `SubscriptionDetails` (`subscription_id`, `parent_id`, `plan_id`, `plan_name`, `status: "active"`, `start_date`, `end_date`, `auto_renew: false`, `cancel_at_period_end: false`, `payer_role`, `amount_paid`, `currency`, `payment_id`, `order_id`, `created_at`, `updated_at`).
- **Errors (current vs. required):**

| Condition | Current (`payment_router.py:438-465`) | Required (`ADM-21` / `PAR-19` Wave 0) |
|---|---|---|
| Bad signature (own order) | `400` — **but marks txn `failed` before ownership check** | Verify ownership first (`403` if not owner), then `400` + mark own txn `failed` |
| Order belongs to another user | `500` (`PaymentServiceError`) | `403` — **zero mutation** to victim's transaction |
| Payment not captured / amount or currency mismatch | `500` | `400`/`409` — no activation |
| Plan price edited after order creation | `500` (`Order amount does not match the plan price`) | Verify against **order-time snapshot** → `200` (`ADM07-GAP-01`) |

### F.3 `POST /api/payment/reconcile/{order_id}` (`200`)

- **Ownership:** Verified from Razorpay `order.notes.parent_id == caller` before mutation (`:944-947`); mismatch → `403`.
- **Captured found:**

```json
{ "status": true, "reconciled": true, "order_status": "paid", "subscription_id": "sub_..." }
```

- **No captured payment yet:**

```json
{ "status": true, "reconciled": false, "order_status": "created", "message": "No captured payment found yet for that order. Complete checkout or retry shortly." }
```

### F.4 `POST /api/payment/webhook` (Razorpay server-to-server, no JWT)

- **Headers:** `X-Razorpay-Signature: <hex HMAC-SHA256(raw_body, RAZORPAY_WEBHOOK_SECRET)>`; `Content-Type: application/json`.
- **Dedupe ledger:** `webhook_events/{event_id}` (`event_id = payload.event_id || payload.id || sha256(raw)`).
- **Responses:** `200 {status: true, duplicate: true|false, event_id, outcome?}`; `400` invalid signature / malformed JSON / amount-currency mismatch; `409` payment not yet captured; `422` missing IDs/notes; `503` webhook secret or provider unconfigured.

### F.5 `GET /api/payment/transactions/{parent_id}` (`200`)

Returns `List[TransactionRecord]` (`transaction_id`, `parent_id`, `order_id`, `payment_id?`, `amount` paise, `currency`, `status: "pending"|"completed"|"failed"|"refunded"`, `plan_id`, `error_message?`, `created_at`, `completed_at?`).

---

## G. Database & Security Contract

### G.1 Firestore Collections

| Collection | Doc ID | Fields | Integrity Requirements |
|---|---|---|---|
| `transactions` | `txn_{uuid16}` | `transaction_id`, `parent_id` (= account UID), `order_id`, `payment_id?`, `amount` (paise int), `currency`, `status`, `plan_id`, `error_message?`, `created_at`, `completed_at?`, `updated_at?` *(written by `_update_transaction_status:690` but missing from `TransactionRecord` model)* | Add `plan_snapshot` / `expected_amount` at creation (`ADM07-GAP-01`); add `updated_at` to model (`PAR15-GAP-04`); index `(parent_id, created_at DESC)` & `(order_id)`; never string-sort timestamps (`SHR02-GAP-05`) |
| `webhook_events` | `{event_id}` | `event_id`, `event_type`, `processed` (bool), `outcome`, `received_at` | **Atomic create-if-absent** inside Firestore transaction (`SHR07-GAP-01`); do not mark `processed: false` events as permanently deduped when payment attaches later |
| `subscriptions/{uid}` & `history/{sub_id}` | `{uid}` / `{sub_id}` | `SubscriptionDetails` + `order_id` | Activate + ledger update in one transaction (`SHR02-GAP-04`); idempotent on `payment_id` & `order_id` |
| `plan_overrides/{plan_id}` | `{plan_id}` | `price`, `discount_percentage`, `is_active` | Must not alter already-created orders (`ADM07-GAP-01`) |

### G.2 Security Rules (Non-Negotiable)

1. **Secrets server-only:** `RAZORPAY_KEY_SECRET` and `RAZORPAY_WEBHOOK_SECRET` live only in backend env. Flutter/Web receive only public `key_id` (`rzp_test_*` / `rzp_live_*`).
2. **Environment matching (`GAP-039`):** Staging/dev backends must use `rzp_test_*`; production backends must use `rzp_live_*`. Never accept `rzp_test_demo`.
3. **No client-trusted amounts:** Clients send only `plan_id`; the server computes paise from the catalog/override and stores it immutably on the order.
4. **Never activate on client callback alone:** Frontend `onSuccess` only triggers `/verify`; entitlement changes require valid HMAC signature + provider-confirmed `captured` payment matching order, amount, currency, and owner.
5. **Log hygiene:** Log `order_id`/`payment_id` and error codes, **never** full signatures, Key Secrets, webhook secrets, or card/UPI PII.

---

## H. Flutter & Android Implementation Specification (No Code at This Stage)

1. **Complete DTOs & data source (`payment_dtos.dart`, `payment_remote_data_source.dart`):**
   - Add `keyId` (`key_id`) and `createdAt` to `PaymentOrderDto`; add `TransactionRecordDto`, `SubscriptionDetailsDto`, `ReconcileResultDto`.
   - Add methods: `getTransactions(uid)`, `reconcileOrder(orderId)`, `cancelSubscription(uid)` (alongside `getSubscription` from `SHR-06`).
2. **Checkout controller hardening (`payment_controller.dart`, `razorpay_gateway.dart`):**
   - Pass `keyId: order.keyId` into `_razorpay.checkout(...)`; relax `AppConfig` release requirement for `--dart-define=RAZORPAY_KEY_ID` once `key_id` comes from the backend (`SHR03-GAP-05`).
   - Pass real user `email`/`contact` (from profile, never hardcoded) into Razorpay `prefill`.
   - Distinguish **user-cancelled** (`RazorpayCancelled` / modal dismiss) from **failed** (`RazorpayFailure`) from **timed-out/ambiguous** (5-min timer → offer "Check Payment Status" → `/reconcile/{order_id}`).
   - Delete the hardcoded demo-mode suffix (`payment_controller.dart:148`).
3. **Interrupted-payment recovery:**
   - Persist the latest unpaid `order_id` + `plan_id` + `created_at` per account in `SharedPreferences` (non-secret) or query `GET /api/payment/transactions/{uid}` for `status == "pending"` rows on entering `SubscriptionPage`.
   - Show a **"Complete / Check Status"** banner for pending orders (<24h old) with a `Check Status` button calling `/reconcile/{order_id}`; on `reconciled: true`, invalidate `entitlementProvider` and refresh history.
   - On app cold start after an interrupted payment, surface the pending banner automatically.
4. **Payment History & Subscription Management UI:**
   - Newest-first ledger list with status pills (`completed` green, `pending` amber, `failed` red, `refunded` purple), exact INR formatting (`amount / 100` with 2 decimals when non-zero paise), `error_message` for failures, copyable `order_id`/`payment_id`, and pull-to-refresh.
   - "Cancel Renewal" action with `ConfirmDialog` ("You keep Premium until `<end_date>`").
5. **Android platform configuration (`AndroidManifest.xml`):**
   - Add Android 11+ package-visibility `<queries>` for UPI (`<intent><action android:name="android.intent.action.VIEW"/><data android:scheme="upi"/></intent>`) so `razorpay_flutter` can discover installed UPI apps (`SHR07-GAP-04`).
   - Verify ProGuard/R8 keep rules for `razorpay_flutter` in release builds (`SHR-07` Step 6; `06_QA_AND_RELEASE/ANDROID_RELEASE.md`).
6. **Store compliance gate (`GAP-06`):**
   - Before public Google Play distribution, confirm with the owner whether digital subscriptions must use Google Play Billing instead of direct Razorpay checkout (`GAP-06`). Do not silently switch payment providers.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix P0 startup import (`PAR15-GAP-01`):** In `Backend/routers/payment_router.py:20`, change to `from typing import Any, List, Optional` and add `from __future__ import annotations`; add Docker `python:3.12-slim` `from main import app` smoke check | FastAPI boots on Python 3.12 & 3.14 | None — **first PR** |
| 2 | **Enforce ownership before failure mutation & correct status codes (`STU18-GAP-05`, `PAR15-GAP-05`):** In `verify_and_activate`, fetch order and verify `notes.parent_id == expected_parent_id` (`403`) **before** `handle_payment_failure`; map ownership → `403`, capture/amount mismatch → `400`/`409` | Cross-account bad signature leaves victim's order untouched | Step 1 |
| 3 | **Snapshot plan price at order creation (`ADM07-GAP-01`):** Store `expected_amount` / `plan_snapshot` on `transactions` (and Razorpay `notes`); verify/webhook/reconcile compare `order.amount` against the order-time snapshot, not live `plan_overrides` | Admin price edits never strand in-flight payments | Step 1; `SHR-06` Step 1 |
| 4 | **Make webhook & ledger writes atomic & complete (`SHR07-GAP-01`, `STU18-GAP-07`, `ADM09-GAP-01`, `SHR02-GAP-04`):** Claim `webhook_events/{event_id}` transactionally (treat `awaiting_payment_captured` as retryable for the same event); handle `payment.failed` and `refund.*`; update `/reconcile` to mark failed attempts `failed`; combine subscription activation + transaction completion in one Firestore transaction; remove hardcoded demo-ID bypass in `_validate_parent_exists:634` | Idempotent, race-free activation, failure & refund ledger | `SHR-02` Step 4 |
| 5 | **Complete Flutter checkout, reconcile, history & cancel:** Implement §H DTOs/methods, `key_id` passthrough, persisted pending-order recovery, Payment History UI, cancel renewal, and remove demo failure copy | End-to-end Flutter payment & recovery works on Android | Steps 1–4 |
| 6 | **Configure Android UPI queries & release hardening:** Add `upi` intent `<queries>` to `AndroidManifest.xml`; verify R8/ProGuard rules and release APK on a physical device with `rzp_test_*` | UPI apps launch reliably on Android 11–15 | Step 5 |
| 7 | **Run Razorpay test-mode E2E matrix (§J):** Test success, bad signature, cross-account attack, price-edit race, duplicate webhook, app-kill reconcile, failed payment, refund, renewal, and cancel on Web & Android | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria (Razorpay Test Mode)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR07-T01` | Docker Python 3.12 import smoke | Tier 0 CI | `python:3.12-slim` imports `main:app` with zero `NameError` (`PAR15-GAP-01`) |
| `SHR07-T02` | Happy-path Student & Parent checkout | Staging (`rzp_test_*`) + Android device | Order → Checkout → `/verify` → `transactions.status="completed"`, `subscriptions/{uid}` active, entitlements unlock immediately without app restart |
| `SHR07-T03` | Tampered signature / underpaid / uncaptured | Backend API | `400`/`409`; `subscriptions/{uid}` **never** activated; `transactions` not `completed` |
| `SHR07-T04` | Cross-account attack (`STU18-GAP-05`) | Backend API | User B submits garbage signature or valid payload for User A's `order_id` → `403`; User A's `pending` transaction **remains `pending`** (not `failed`) |
| `SHR07-T05` | Plan price edit mid-checkout (`ADM07-GAP-01`) | Backend staging | Create order at ₹999 → admin changes price to ₹1,299 → pay & verify original order → **succeeds** at ₹999 |
| `SHR07-T06` | Duplicate verify & concurrent webhook | Backend concurrency | 5 parallel `/verify` + 3 duplicate webhooks → exactly 1 subscription activation and 1 history entry for that `payment_id` |
| `SHR07-T07` | `order.paid` before `payment.captured` (`SHR07-GAP-01`) | Backend webhook test | `order.paid` without payment waits; subsequent `payment.captured` (or retried `order.paid`) activates exactly once |
| `SHR07-T08` | App swipe-kill / browser close after debit | Android device + Web Chrome | Webhook activates in background; if webhook delayed, reopening Subscription shows pending order → `Check Status` → `/reconcile` activates **without re-paying** |
| `SHR07-T09` | Failed payment & refund webhooks (`STU18-GAP-07`, `ADM09-GAP-01`) | Backend webhook test | `payment.failed` marks txn `failed` with reason; `refund.processed` marks txn `refunded` and revokes per policy |
| `SHR07-T10` | Renewal stacking & cancel at period end | Backend + Web/Flutter | Early renewal stacks days (`STU18-GAP-06`); `/cancel` sets `cancel_at_period_end=true` and retains Premium until `end_date`; admin revoke is immediate |
| `SHR07-T11` | Android 11+ UPI discovery & release R8 | Physical Android device | Release APK (signed, minified) discovers GPay/PhonePe/Paytm test UPI intent and completes test payment |
| `SHR07-T12` | Secret & log audit | Log/APK inspection | APK contains no `RAZORPAY_KEY_SECRET` or webhook secret; logs contain no full signatures or card/UPI PII |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`PAR15-GAP-01` (P0 — `payment_router.py` unimported `Any`/`Optional` crashes FastAPI on Python ≤3.13 / Docker):**
   - **Evidence:** `Backend/routers/payment_router.py:20` (`from typing import List` only) vs. `:82` (`current_user: Any, requested_id: Optional[str] = None`) with no `from __future__ import annotations`. Local Python 3.14 masks it via PEP 649; `python:3.12-slim` raises `NameError` at import.
   - **Required fix:** Step 1 (immediate).

2. **`STU18-GAP-05` / `PAR15-GAP-05` (P1 — Failure mutation before ownership check; cross-account verify returns `500`):**
   - **Evidence:** `payment_service.py:327-330` calls `handle_payment_failure(order_id)` before `expected_parent_id` is checked at `:352`; `payment_router.py:450-456` maps `PaymentServiceError` (including ownership mismatch) to `500`.
   - **Required fix:** Step 2.

3. **`ADM07-GAP-01` (P0/P1 — Live plan-price re-check strands in-flight captured payments after admin price edit):**
   - **Evidence:** `payment_service.py:371-374`, `payment_router.py:873-877` (webhook), and `:951-954` (reconcile) all compare `order.amount` against the **current** `plan.get_discounted_price()`.
   - **Required fix:** Step 3 (order-time snapshot).

4. **`SHR07-GAP-01` (P1 — Non-atomic webhook dedupe & `order.paid` `awaiting_payment_captured` dedupe trap):**
   - **Evidence:** `payment_router.py:835` checks `ledger.get().exists` outside a transaction; `:886-892` writes `webhook_events/{event_id}` with `processed: False` for `order.paid` lacking `pay_` ID, causing any same-`event_id` retry with payment attached to return `duplicate: True` at `:836` without activating.
   - **Required fix:** Step 4.

5. **`STU18-GAP-07` / `ADM09-GAP-01` / `PAR15-GAP-03` (P1 — `payment.failed` & refunds ignored; reconcile leaves failed orders `pending`; non-atomic ledger updates):**
   - **Evidence:** `payment_router.py:839, 908-909` handles only `payment.captured`/`order.paid`; `reconcile` (`:964-966`) returns `reconciled: False` without updating failed attempts; `_update_transaction_status` (`payment_service.py:707-709`) swallows errors; `_validate_parent_exists` (`:634`) hardcodes demo IDs.
   - **Required fix:** Step 4.

6. **`SHR07-GAP-04` (P2 — Flutter/Android checkout gaps: missing UPI `<queries>`, empty prefill, no pending-order recovery, misleading demo copy):**
   - **Evidence:** `AndroidManifest.xml` lacks `upi` `<queries>`; `razorpay_gateway.dart:94` sends empty prefill; `payment_controller.dart:148` appends demo-mode copy; `PaymentRemoteDataSource` lacks history/reconcile/cancel (`GAP-04`, `PAR15-GAP-02`).
   - **Required fix:** Steps 5–6.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Add an `Idempotency-Key` header (or reuse an open `pending` order for the same `(account_id, plan_id)` younger than 15 minutes) on `/create-order` to prevent double-tap duplicate orders.
- **Recommendation:** Surface `Pending Checkouts (24h)` (not "Pending Revenue") in SuperAdmin reports (`ADM09-GAP-01`) and keep revenue recognition strictly on `completed` captured transactions net of `refunded` per owner policy.
- **Assumption:** Automated in-app refunds are **not** required for MVP unless approved (`ADM-21` §K.1); refunds initiated in the Razorpay Dashboard must still be reconciled via `refund.*` webhooks.
- **Recommendation:** Configure Razorpay webhook retry alerts and a nightly reconciliation sweep for orders stuck `pending` >24h (`PAR15-GAP-03`).
