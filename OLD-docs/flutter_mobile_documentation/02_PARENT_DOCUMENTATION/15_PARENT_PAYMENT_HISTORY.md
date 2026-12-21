# PAR-15 — Parent Payment History

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `PAR-15` |
| **Module Name** | Payment History (Parent Billing Ledger, Transaction Status & Order Reconciliation) |
| **Persona** | Parent (shares the same payer-scoped backend endpoint with Student; **excludes** SuperAdmin cross-account monitoring, which belongs to `SA-09`) |
| **Priority** | **P0** (**Docker / Python ≤3.13 startup crash** — `payment_router.py:82` uses unimported `Any` / `Optional` under `python:3.12-slim`, taking down the entire FastAPI app `PAR15-GAP-01`) · **P1** (**Flutter Payment History completely absent** — no DTO, data-source method, repository method, state, or UI `PAR15-GAP-02`; **stuck `pending` orders with no per-row Reconcile / status refresh** `PAR15-GAP-03`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-14` (`14_PARENT_SUBSCRIPTION_AND_PAYMENTS.md` — plan catalog, checkout, status card & entitlements), `STU-18` (`18_STUDENT_SUBSCRIPTION_AND_PAYMENTS.md` — shared Razorpay pipeline `STU18-GAP-01..09`), `PAR-17` (`17_PARENT_NAVIGATION_MAP.md`), `PAR-18` (`18_PARENT_API_MAPPING.md`), Phase 5 `04_SHARED_MODULES/PAYMENT_INTEGRATION.md` |
| **Current implementation status** | **Backend:** `GET /api/payment/transactions/{parent_id}` is implemented with self-only payer scoping (`_resolve_payer_scope`) and descending `created_at` sort, **but the router crashes app startup on Python ≤3.13 / Docker (`PAR15-GAP-01`)**; transaction lifecycle leaves failed/abandoned orders `pending` forever (`STU18-GAP-07`, `PAR15-GAP-03`), strips `updated_at` from API responses, mixes ISO-string vs naive-Timestamp fields, and silently drops invalid records (`PAR15-GAP-04`); `SubscriptionService.get_subscription_history` is dead code with no route (`PAR15-GAP-04`) · **Web:** Embedded `Payment History` table inside `SubscriptionPlansPanel.tsx` (`ParentPortal.tsx` → Billing tab) renders real records, **but flashes false empty state while loading, couples all three requests in one `Promise.all`, loses `pendingOrderId` on refresh, has no per-row Reconcile / error reason / receipt, mislabels `refunded` as amber, and uses dark `slate-900` styling** (`PAR15-GAP-05`) · **Flutter:** **Not implemented** — `SubscriptionPage` renders plan cards and an in-memory checkout banner only; `PaymentRemoteDataSource`, `PaymentRepository`, `PaymentState`, and `SubscriptionPage` contain **zero** payment-history code (`PAR15-GAP-02`) |
| **Source files analysed** | `Backend/routers/payment_router.py` (`:20`, `:46` in `main.py`, `:82-101`, `:323-466`, `:567-670`, `:790-981`), `Backend/services/payment_service.py` (`:200-270`, `:272-423`, `:425-571`, `:573-709`), `Backend/models/payment_models.py` (`:39-51`, `:573-691`), `Backend/services/subscription_service.py` (`:240-314`, `:510-629`), `Backend/routers/superadmin_router.py` (`:1213-1260`), `Backend/Dockerfile` (`:2`), `install.sh` (`:48-52`), `firestore.rules`, `firestore.indexes.json`, `Backend/tests/test_subscriptions_all_roles.py` (`:85-165`, `:268-274`), `Backend/tests/test_phase7_payments.py` (`:150-283`), `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx` (`:47-260`, `:417-472`), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx` (`:307-345`), `Android_App/lib/features/payment/data/datasources/payment_remote_data_source.dart`, `Android_App/lib/features/payment/data/repositories/payment_repository_impl.dart`, `Android_App/lib/features/payment/domain/repositories/payment_repository.dart`, `Android_App/lib/features/payment/data/dtos/payment_dtos.dart`, `Android_App/lib/features/payment/presentation/controllers/payment_controller.dart`, `Android_App/lib/features/payment/presentation/pages/subscription_page.dart`, `Android_App/lib/router/app_router.dart` (`:303-308`), `Android_App/test/features/payment/payment_test.dart` |

---

## B. Module Purpose

Payment History gives a logged-in **Parent** a trustworthy, server-verified ledger of every Razorpay order created under their account — including `pending`, `completed`, `failed`, and `refunded` attempts — so they can:

1. Confirm exactly how much was charged, for which plan, and when.
2. Distinguish a genuinely completed Premium purchase from an abandoned checkout or failed bank debit.
3. Recover a payment that succeeded at Razorpay but whose browser/app callback was interrupted (**Reconcile**), without paying twice.
4. Understand why a failed verification or declined payment did not unlock Premium.
5. Keep financial records auditable across page refreshes, re-logins, and app restarts.

**Target users:** Authenticated Parents (payer role `parent`). Students use the same self-scoped endpoint for their own purchases; SuperAdmins use `/api/superadmin/payments/report` for platform-wide reporting (`SA-09`).

**Expected outcome:** A Parent opening **Subscription & Plans → Payment History** on Web or Flutter always sees their real Firestore transaction records (never dummy data), with accurate status badges, human-readable failure reasons, timestamps in IST, and a working **Check / Reconcile Payment** action on `pending` rows.

---

## C. Existing Application Analysis

### C.1 Backend Transaction Pipeline

1. **Order creation → `pending` row:**
   - `POST /api/payment/create-order` (`payment_router.py:148-320`) validates the caller via `_resolve_payer_scope` (`:82-101`), verifies plan price server-side, creates a Razorpay Order, and calls `PaymentService.record_transaction(..., status=TransactionStatus.PENDING)` (`payment_service.py:228-235`).
   - `record_transaction` (`payment_service.py:425-511`) generates `transaction_id = f"txn_{uuid.uuid4().hex[:16]}"` (`:470`), sets `created_at = datetime.now(timezone.utc)`, leaves `completed_at = None` for `pending` (`:476-480`), and writes `transaction.model_dump(mode='json')` to `transactions/{transaction_id}` (`:499-501`).
2. **Verification / Webhook / Reconcile → `completed`:**
   - `POST /api/payment/verify` → `verify_and_activate` (`payment_service.py:272-423`) checks HMAC signature, fetches order/payment from Razorpay, enforces `captured == True`, matching `order_id`, `amount`, `currency`, and plan price, checks `expected_parent_id` (`:352-357`), activates `subscriptions/{uid}` (+ `subscriptions/{uid}/history/{subscription_id}`), and calls `_update_transaction_status(..., COMPLETED)` (`:396-400`).
   - `POST /api/payment/webhook` (`payment_router.py:792-918`) verifies `X-Razorpay-Signature` HMAC, dedupes via `webhook_events/{event_id}`, and on `payment.captured` / `order.paid` activates and marks the transaction `completed` (`:903-905`). **All other events** (`payment.failed`, `refund.processed`, etc.) hit `else: outcome = f"ignored:{event_type}"` (`:908-909`) — `STU18-GAP-07`.
   - `POST /api/payment/reconcile/{order_id}` (`payment_router.py:921-981`) fetches the Razorpay order, checks `notes.parent_id == caller uid` (`:944-947`), checks `fetch_order_payments` for a captured payment, and if found activates + marks `completed` (`:968-979`). If **no captured payment exists**, it returns `200 { reconciled: false, order_status, message }` (`:964-966`) **without updating the local transaction** — even if Razorpay reports `order_status == "failed"`.
3. **History read:**
   - `GET /api/payment/transactions/{parent_id}` (`payment_router.py:567-670`) calls `_resolve_payer_scope(current_user, parent_id)` (`:644`), then `PaymentService.get_transaction_history(parent_id)` (`:649`).
   - `get_transaction_history` (`payment_service.py:513-571`) runs a single-equality Firestore query `.where("parent_id", "==", parent_id).stream()` (no composite index needed), sorts in Python by `str(doc.get("created_at") or "")` descending (`:541-547`), optionally slices `docs[:limit]` (the router never passes `limit`), and parses each doc with `TransactionRecord(**txn_data)`. Any doc that fails validation is **silently skipped** with `logger.warning` (`:558-561`).
4. **Startup blocker (`PAR15-GAP-01`):**
   - `payment_router.py:20` imports only `from typing import List`, yet `:82` annotates `current_user: Any, requested_id: Optional[str] = None`.
   - `Backend/Dockerfile:2` uses `FROM python:3.12-slim` and `install.sh:52` allows Python `3.9+`. On Python ≤3.13, function annotations are evaluated eagerly at import time → `NameError: name 'Any' is not defined` at `main.py:46`, aborting the **entire API**.
   - Local `venv_linux/bin/python3` is **3.14.4** (PEP 649 lazy annotations), which is why local startup/tests do not crash. Confirmed by AST inspection: no `from __future__ import annotations` and no `Any`/`Optional` import.

### C.2 Web Implementation

- **Entry point:** Parent Portal → Billing / Subscription & Plans tab (`Frontend_Website/src/components/ParentPortal.tsx:2018-2025`) renders `<SubscriptionPlansPanel role="parent" accountId={parentId} ... />`.
- **Fetch (`SubscriptionPlansPanel.tsx:63-85`):** `refresh()` runs `Promise.all([GET /plans, GET /subscription/{uid}, GET /transactions/{uid}])`. Any rejection sets `loadError` for the whole panel and leaves `transactions` at its previous value.
- **Pending handle (`:61`, `:108`, `:142`, `:150`, `:165-183`):** `pendingOrderId` is plain `useState('')`. It is set when checkout fails to open, verification fails, or the Razorpay modal is dismissed — and is **wiped on page refresh / re-login**. A banner-level `"Reconcile pending payment"` button appears only while `pendingOrderId` is non-empty in memory.
- **History card (`:417-467`):**
  - Header: `Payment History` + `{transactions.length} transaction(s)`.
  - Empty state (`:425-428`): rendered whenever `transactions.length === 0` — **ignores `loading`**, so first-time visitors see *"No payments yet…"* during the initial network request.
  - Table (`:430-465`): `min-w-[560px]` inside `overflow-x-auto`; columns `Date` (`formatDate(created_at)` → `en-IN` date only, no time), `Plan` (`String(t.plan_id).replace(/_/g, ' ')` → lowercase `"premium monthly"`), `Order ID` (mono `10px`, no copy button), `Amount` (`₹{(t.amount/100).toLocaleString('en-IN')}`), `Status` (`completed` → emerald; `failed` → rose; **everything else including `refunded` → amber**).
  - Never renders `error_message`, `payment_id`, `transaction_id`, or `completed_at`.
  - Styled with dark `bg-slate-900`, `bg-slate-950`, `border-slate-800`, `text-white` (`PAR14-GAP-06`).

### C.3 Flutter Implementation

- `Android_App/lib/features/payment/` contains **no history implementation at all**:
  - `payment_remote_data_source.dart:5-21`: only `getPlans()`, `createOrder()`, `verifyPayment()`.
  - `payment_repository.dart:5-16` & `payment_repository_impl.dart:25-47`: only those same three methods.
  - `payment_dtos.dart`: only `PaymentPlanDto` and `PaymentOrderDto` (which itself drops `key_id` — `STU18-GAP-02`).
  - `payment_controller.dart:10-46`: `PaymentState` tracks `isLoadingPlans`, `plans`, `plansError`, `checkoutPlanId`, `checkoutMessage`, `isPremiumUnlocked` — no `transactions`, `isLoadingHistory`, `historyError`, `reconcilingOrderId`, or `pendingOrderId`.
  - `subscription_page.dart:17-105`: renders `Choose Your Plan` + `_PlanCard`s + dismissible `checkoutMessage` card. No history section, no refresh after checkout (`PAR14-GAP-05`), and no navigation to a Payment History screen.
- **Tests:** `Android_App/test/features/payment/payment_test.dart:19-87` `MockPaymentRepository` implements only the three existing methods; widget tests (`:198-238`) assert plan names/prices and the unlocked banner only.

### C.4 Distinction from SuperAdmin Transaction Monitoring

| Capability | Parent (`PAR-15`) | SuperAdmin (`SA-09`) |
|---|---|---|
| Endpoint | `GET /api/payment/transactions/{parent_id}` | `GET /api/superadmin/payments/report?limit=&offset=` |
| Scope | Caller's own `uid` only (`403` otherwise) | All users' transactions |
| Auth | Parent or Student JWT | SuperAdmin JWT (`get_current_superadmin`) |
| Pagination | None (full list, in-memory sort) | `limit` (1–100, default 20) & `offset` |
| Fields | `TransactionRecord` (`amount` in paise, `error_message`, `parent_id`) | Summary rows (`account_id`, `amount_inr` float, no `error_message`) |
| UI | `SubscriptionPlansPanel.tsx` table; Flutter missing | `SuperAdminSubscriptions.tsx:307-343` |

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| View Own Payment History | List all Razorpay transactions for the logged-in parent, newest first | Open Subscription & Plans → scroll to Payment History | `200` array of `TransactionRecord` sorted by `created_at` desc; `[]` for first-time users | Web: Partially implemented · Flutter: **Not implemented** (P1) | `GET /api/payment/transactions/{uid}` | Parent/Student self only | Docker/Python ≤3.13 import crash (`PAR15-GAP-01`); Flutter missing entirely (`PAR15-GAP-02`); Web `Promise.all` coupling (`PAR15-GAP-05`) |
| Loading, Empty & Error States | Honest skeleton/spinner, true empty copy, retryable error banner | Open or pull-to-refresh history | Skeleton while fetching; *"No payments yet"* only after successful empty `200`; inline error + Retry on failure without wiping plans | Web: Partially implemented · Flutter: Not implemented (P2) | Same | Self | Web flashes empty copy during load & blanks whole panel if `/plans` or `/subscription` fails (`PAR15-GAP-05`) |
| Status Badges & Failure Reason | Show `pending`, `completed`, `failed`, `refunded` accurately + `error_message` on failed rows | Inspect a row | Distinct colour + label per status; failed rows show human-readable reason; refunded shown as neutral/refunded | Web: Partially implemented · Flutter: Not implemented (P2) | `TransactionRecord.status`, `error_message` | Self | Web maps `refunded` to amber (`PAR15-GAP-05`); backend ignores `payment.failed` & refund webhooks (`STU18-GAP-07`); invalid docs silently dropped (`PAR15-GAP-04`) |
| Per-Row Reconcile / Refresh Pending | Recover captured payment for an unpaid/pending order without repaying | Tap `Check Status` / `Reconcile` on a `pending` row (or banner after dismiss) | Calls `POST /api/payment/reconcile/{order_id}`; if captured → activates Premium, refreshes status + history; if unpaid → updates row to `failed` when provider says failed, else keeps `pending` with timestamp | Web: Partially implemented · Flutter: Not implemented (P1) | `POST /api/payment/reconcile/{order_id}` + `GET /transactions/{uid}` | Order owner only | Web `pendingOrderId` lost on refresh; no per-row action (`PAR15-GAP-03`); backend never marks failed orders `failed` during reconcile (`PAR15-GAP-03`) |
| Transaction Detail / Receipt | View full `transaction_id`, `order_id`, `payment_id`, exact paise amount, created/completed timestamps | Tap a history row | Detail sheet with copyable IDs, IST date-time, plan name, amount (`₹X.XX`), status timeline | Web: Not implemented · Flutter: Not implemented (P3) | Existing `TransactionRecord` fields (optional: expose `updated_at`) | Self | Not present on either client (`PAR15-GAP-05`) |
| Subscription Lifecycle History | Audit past activations, renewals, cancellations & expirations | Open `Plan History` (proposed) | Returns `subscriptions/{uid}/history` snapshots including cancel events | **Backend-only (unreachable route)** (P2) | `SubscriptionService.get_subscription_history` exists but has **no router endpoint** | Self | No endpoint; `cancel_subscription` skips writing history (`STU18-GAP-04`, `PAR15-GAP-04`) |
| Pagination / Filtering | Page or filter large transaction lists | Scroll / filter by status | Server-side `limit` + cursor/`offset` & optional `status` filter | Not implemented (P3) | `GET /transactions/{uid}` accepts no query params; service supports `limit` only | Self | Unbounded in-memory stream & sort (`PAR15-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentPaymentHistorySection` (Embedded in `/parent/subscription`) & `PaymentTransactionDetailSheet`

| Attribute | Specification (Existing → Target Flutter) |
|---|---|
| **1. Screen name** | `PaymentHistorySection` (inside `SubscriptionPage` / `/parent/subscription`) + modal `PaymentTransactionDetailSheet` |
| **2. Screen purpose** | Display the parent's complete server-verified Razorpay ledger and let them reconcile `pending` orders or inspect receipts |
| **3. Entry point** | Scroll below Current Subscription & Plan cards on `/parent/subscription` (Web Billing tab / Flutter `SubscriptionPage`); optional deep link `/parent/subscription?section=history` |
| **4. Navigation destination** | Row tap → `PaymentTransactionDetailSheet` (modal bottom sheet); `Upgrade` CTA on empty state → scrolls to plan cards; `Reconcile` success → refreshes `CurrentSubscriptionCard` & invalidates dashboard/entitlement providers (`PAR14-GAP-05`) |
| **5. UI layout** | `GlassCard` titled **Payment History** with subtitle *"Server-verified Razorpay orders for your account"* and a refresh `IconButton`. Mobile (`<600dp`): vertical list of transaction tiles (no horizontal table). Tablet/Desktop (`≥600dp`): 5-column table (`Date`, `Plan`, `Order ID`, `Amount`, `Status` + trailing action). Failed/pending tiles show an inline subtitle with reason / age (`"Pending for 2h"`). |
| **6. Header and app bar** | Uses host `SubscriptionPage` app bar (`Subscription & Billing`); section header has `ReceiptLong` icon, transaction count chip (`"3 transactions"`), and `Tooltip("Refresh payment history")` |
| **7. Buttons and actions** | Pull-to-refresh (`RefreshIndicator`) / refresh icon → re-fetches history + subscription; `Check Status` (outlined pill, spinner while reconciling) on `pending` rows → `POST /api/payment/reconcile/{order_id}`; `Copy` icon on Order ID / Payment ID in detail sheet; `Try Again` on history error banner |
| **8. Forms and input fields** | None (read-only ledger). Optional filter chips (`All`, `Completed`, `Pending`, `Failed`, `Refunded`) filter client-side for small lists or via query param once backend pagination lands |
| **9. Validation rules** | Path `parent_id` must equal `session.actorId` for `Role.parent` (never trust a manually edited route/query ID); `order_id` passed to reconcile must come from the row (`order_...`), URL-encoded |
| **10. Loading state** | Initial load: 3 shimmer `SkeletonLoader` rows inside the history card — **never** show the empty state while `isLoadingHistory == true`. Pull-to-refresh: keep existing rows visible with a linear progress indicator. Reconcile: disable only that row's button with a `16dp` spinner |
| **11. Empty state** | Shown **only** after a successful `200 []`: `ReceiptLong` soft-3D icon, *"No payments yet"*, *"Completed, pending, and failed Razorpay orders for your account will appear here."*, and a secondary `View Plans` button scrolling to the pricing cards |
| **12. Error state** | Inline rose-tinted `GlassCard` inside the history section: *"Couldn't load payment history"* + sanitized message + `Retry` button. **Must not** block viewing plans or current subscription if `/transactions` alone fails (`PAR15-GAP-05`). `403` → *"You can only view your own payment history"* (should never occur for a valid session; force re-login if token role mismatch) |
| **13. Success state** | Reconcile `reconciled: true` → green `SnackBar` / live-region banner *"Payment verified — Premium active until {end_date}"*, row flips to `completed` with `payment_id`, subscription card & entitlements refresh. `reconciled: false` → neutral `SnackBar` with backend `message` and refreshed `order_status` |
| **14. Responsive behaviour** | `360×800` phone: stacked tiles (`Plan + StatusPill` row 1, `₹amount + IST date` row 2, truncated mono `order_…` + `Check Status` row 3). `1024×768` tablet / desktop: full table, no `560px` forced horizontal overflow |
| **15. Accessibility requirements** | Status conveyed by text + icon, not colour alone; `Semantics(liveRegion: true)` on reconcile outcome; min `48×48dp` touch targets; TalkBack label e.g. *"Premium Monthly, ₹999.00, Completed, 16 Dec 2026"*; copy buttons announce *"Order ID copied"* |
| **16. API calls triggered** | `GET /api/payment/transactions/{uid}` (on mount, pull-to-refresh, after verify/reconcile); `POST /api/payment/reconcile/{order_id}` (row action); `GET /api/payment/subscription/{uid}` + `GET /api/hermes/entitlements?child_id=` (after `reconciled: true`) |
| **17. Data displayed** | `created_at` (IST `dd MMM yyyy, hh:mm a`), resolved plan display name (`plans` lookup by `plan_id`, fallback humanized ID), `order_id`, `amount` formatted `₹{rupees}.{paise:02d}` when non-zero paise else `₹{rupees}`, `status`, `error_message` (failed), `completed_at` & `payment_id` (detail sheet) |
| **18. Permission requirements** | Authenticated `Role.parent` (or `Role.student` for own account); backend enforces self-only (`403` on mismatch; SuperAdmin `403`); Premium is **not** required to view Payment History (Free users see their past/failed orders) |

### E.2 Payment History & Reconciliation Sequence

```mermaid
sequenceDiagram
    autonumber
    actor P as Parent (Web / Flutter)
    participant UI as PaymentHistorySection
    participant API as FastAPI (/api/payment)
    participant PS as PaymentService
    participant FS as Firestore
    participant RZ as Razorpay API

    P->>UI: Open Subscription & Plans (or pull-to-refresh)
    UI->>UI: Render skeleton rows (NOT empty state)
    UI->>API: GET /transactions/{uid} (Bearer JWT)
    API->>API: _resolve_payer_scope(caller, uid) [403 if mismatch/admin]
    API->>PS: get_transaction_history(uid)
    PS->>FS: transactions.where("parent_id" == uid).stream()
    PS->>PS: Sort by created_at DESC; parse TransactionRecord
    PS-->>API: List[TransactionRecord] (200, may be [])
    API-->>UI: 200 [ {transaction_id, order_id, amount, status, ...} ]
    UI->>UI: Render rows (empty copy only if 200 [])

    opt Parent taps "Check Status" on a pending row
        UI->>API: POST /reconcile/{order_id}
        API->>RZ: fetch_order(order_id)
        API->>API: Verify order.notes.parent_id == caller uid [403 otherwise]
        API->>RZ: fetch_order_payments(order_id)
        alt Captured payment found
            API->>FS: activate subscriptions/{uid} + history
            API->>FS: transactions: status=completed, payment_id, completed_at
            API-->>UI: 200 { reconciled: true, subscription_id }
            UI->>API: Re-fetch /transactions/{uid}, /subscription/{uid}, /entitlements
            UI->>P: "Premium activated" + updated row & status card
        else No captured payment (order failed / still open)
            Note over API,FS: [FIX PAR15-GAP-03] If provider order_status == failed,<br/>mark local transaction failed + error_message
            API-->>UI: 200 { reconciled: false, order_status, message }
            UI->>P: Honest "No captured payment yet" / "Payment failed"
        end
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Path / Query | Request Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/payment/transactions/{parent_id}` | Bearer JWT · `parent` or `student` (**own uid only**; SuperAdmin `403`) | Path: `parent_id*` (own uid). **No query params** (`limit` exists on service only) | — | `200` → `List[TransactionRecord]` (desc `created_at`; `[]` if none) | `401` (missing/invalid token or empty uid), `403` (other uid or non-payer role), `500` (`"Unable to retrieve transaction history. Please try again later."`) | Web Billing tab; Flutter `PaymentHistorySection` | Show inline error + Retry; keep plans/subscription usable; never show empty copy on error |
| `POST` | `/api/payment/reconcile/{order_id}` | Bearer JWT · `parent` or `student` (order owner) | Path: `order_id*` | — | `200` → `{ status: true, reconciled: bool, order_status: string, message?: string, subscription_id?: string }` | `401`, `403` (not owner / non-payer), `400` (order amount ≠ current plan price), `502` (provider fetch failed), `503` (Razorpay unconfigured) | `pending` row `Check Status` / Web banner | Disable row spinner; show returned `message`; re-fetch list so external webhook changes appear |
| `POST` | `/api/payment/verify` | Bearer JWT · order owner | — | `{ order_id*, payment_id*, razorpay_signature* }` | `200` → `SubscriptionDetails` (also flips transaction → `completed`) | `400` (bad signature — **marks order `failed` before ownership check** `STU18-GAP-05`), `401`, `403` (post-activation mismatch guard), `500` (incl. ownership mismatch at `:352-357` `PAR15-GAP-05`) | Checkout handler | Keep order `pendingOrderId` persisted; offer Reconcile on network/500 |
| `GET` | `/api/superadmin/payments/report` | Bearer JWT · **SuperAdmin only** | Query: `limit?` (1–100, default 20), `offset?` (≥0) | — | `200` → `{ status, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions[], limit, offset }` | `401`, `403` | `SA-09` only — **do not** call from Parent app | Out of Parent scope (documented for separation) |
| *(Missing)* | `/api/payment/subscription-history/{parent_id}` | Proposed (not in backend) | — | — | Would expose `SubscriptionService.get_subscription_history` | — | Proposed `Plan History` tab | **Backend-only today** (`PAR15-GAP-04`) — requires explicit approval before adding |

### Actual JSON Schemas (From `Backend/models/payment_models.py:573-691`)

**`GET /api/payment/transactions/parent_abc123` → `200 OK` (real schema, populated per `TransactionRecord` + `record_transaction`):**

```json
[
  {
    "transaction_id": "txn_9f2c1ab84d0e4b6a",
    "parent_id": "parent_abc123",
    "order_id": "order_MNxkZ1aB2cD3eF",
    "payment_id": "pay_MNxkZ1aB2cD3eF",
    "amount": 99900,
    "currency": "INR",
    "status": "completed",
    "plan_id": "premium_monthly",
    "error_message": null,
    "created_at": "2026-12-15T10:30:00+00:00",
    "completed_at": "2026-12-15T10:31:00"
  },
  {
    "transaction_id": "txn_41bd7e02c9a34f18",
    "parent_id": "parent_abc123",
    "order_id": "order_QRstU2bC3dE4fG",
    "payment_id": null,
    "amount": 99900,
    "currency": "INR",
    "status": "pending",
    "plan_id": "premium_monthly",
    "error_message": null,
    "created_at": "2026-12-14T08:12:00+00:00",
    "completed_at": null
  },
  {
    "transaction_id": "txn_77aa10bc56d24e90",
    "parent_id": "parent_abc123",
    "order_id": "order_ZXcvB3nM1qW2eR",
    "payment_id": null,
    "amount": 999900,
    "currency": "INR",
    "status": "failed",
    "plan_id": "premium_yearly",
    "error_message": "Invalid payment signature",
    "created_at": "2026-12-10T18:05:00+00:00",
    "completed_at": "2026-12-10T18:06:00"
  }
]
```

**Field types & constraints (`TransactionRecord`):**

| Field | JSON Type | Constraints / Notes |
|---|---|---|
| `transaction_id` | `string` | `txn_{16 hex chars}`, min length 1; Firestore doc ID |
| `parent_id` | `string` | Payer UID (parent **or** student UID — field name is historical) |
| `order_id` | `string` | Razorpay `order_...` |
| `payment_id` | `string \| null` | `pay_...` once completed; `null` while pending or failed via signature check |
| `amount` | `integer` | Paise, `> 0` (e.g. `99900` = ₹999.00) |
| `currency` | `string` | Enum `Currency`: `"INR"` (default) or `"USD"` |
| `status` | `string` | Enum `TransactionStatus`: `"pending"`, `"completed"`, `"failed"`, `"refunded"` |
| `plan_id` | `string` | Plan identifier (e.g. `"premium_monthly"`, `"premium_yearly"`) |
| `error_message` | `string \| null` | Set by `_update_transaction_status` when failure reason supplied |
| `created_at` | `string` (ISO-8601) | Written as `model_dump(mode='json')` (timezone-aware UTC) |
| `completed_at` | `string \| null` | **Required non-null** when status is `completed`/`failed`/`refunded` (`validate_completed_at`); written by `_update_transaction_status` as naive UTC datetime (serialized with no `Z` offset) |
| `updated_at` | **Not returned** | Written to Firestore on update (`payment_service.py:690`) but **absent from `TransactionRecord`**, so Pydantic strips it from API responses |

**`POST /api/payment/reconcile/order_MNxkZ1aB2cD3eF` → `200 OK`:**
- Captured: `{ "status": true, "reconciled": true, "order_status": "paid", "subscription_id": "sub_parent_abc123_a1b2c3d4e5f6" }`
- Not captured: `{ "status": true, "reconciled": false, "order_status": "created", "message": "No captured payment found yet for that order. Complete checkout or retry shortly." }`

**Error envelope (FastAPI `HTTPException`):**
```json
{ "detail": "You can only manage your own subscription" }
```

---

## G. Database Documentation

All client access is via FastAPI (Firebase Admin SDK). Root `firestore.rules:11-16` denies **all** direct client reads/writes (`allow read, write: if false;`). `firestore.indexes.json` contains **no** entries for `transactions` or `subscriptions` — the history query intentionally uses single-field equality + Python-side sort to avoid composite indexes.

| Collection | Document ID | Fields (Verified in Source) | Types | Read / Write Operations | Data Ownership & Security |
|---|---|---|---|---|---|
| `transactions` | `txn_{uuid4().hex[:16]}` (`payment_service.py:470`) | `transaction_id` (str), `parent_id` (str), `order_id` (str), `payment_id` (str\|null), `amount` (int paise), `currency` (str), `status` (str: `pending\|completed\|failed\|refunded`), `plan_id` (str), `error_message` (str\|null), `created_at` (ISO str on create), `completed_at` (null on create → naive UTC Timestamp on update), `updated_at` (naive UTC Timestamp on update **only**; not on model) | Mixed (see notes) | **Write:** `record_transaction` (`set`, `:499-501`); `_update_transaction_status` (`where("order_id","==",oid).limit(1)` → `update`, `:674-703`). **Read:** `get_transaction_history` (`where("parent_id","==",uid)` + Python sort, `:541-561`) | Payer's own UID in `parent_id`. Router enforces self-only; direct SDK blocked |
| `subscriptions` | `{uid}` | `subscription_id`, `parent_id`, `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `auto_renew`, `cancel_at_period_end`, `payer_role`, `amount_paid`, `currency`, `payment_id`, `order_id`, `created_at`, `updated_at` | ISO strings (from `model_dump(mode='json')`) | Read by status card & `FeatureGatingService`; written on activate/cancel | Self-only via `/subscription/{uid}` |
| `subscriptions/{uid}/history` | `{subscription_id}` | Snapshot of `SubscriptionDetails` + `order_id` | ISO strings | Written on activation (`:300`) & `payment_id` backfill (`:267`); read by `get_subscription_history` (`:597-607`) — **no route**; **not written on cancel** (`STU18-GAP-04`) | Subcollection of payer's subscription doc |
| `webhook_events` | `{event_id}` | `event_id`, `event_type`, `processed` (bool), `outcome` (str), `received_at` (ISO str) | Mixed JSON | Written by `/webhook` (`payment_router.py:886-893`, `:911-917`) for replay dedupe | Server-only; check-then-set non-transactional (`STU18-GAP-07`) |

**Confirmed data-consistency observations:**
1. **Timestamp format drift (`PAR15-GAP-04`):** `record_transaction` serializes `created_at` via `model_dump(mode='json')` → ISO-8601 string (`"2026-12-15T10:30:00+00:00"`). `_update_transaction_status` writes naive `datetime.utcnow()` objects → Firestore `Timestamp`s for `completed_at` and `updated_at`. Thus a single document mixes string dates and native Timestamps, and updated timestamps lose timezone info. If legacy/seeded rows also have native `Timestamp` `created_at`, `str(created_at)` yields `"YYYY-MM-DD HH:MM:SS+00:00"` (space, ASCII `0x20`) which sorts **before** same-day ISO strings (`"YYYY-MM-DDTHH…"`, `T` = `0x54`) regardless of actual time.
2. **Silent record loss (`PAR15-GAP-04`):** `get_transaction_history` wraps `TransactionRecord(**txn_data)` in `try/except` and skips failures (`:558-561`). Any row with `status="completed"` but missing `completed_at`, missing `plan_id`, or `amount <= 0` vanishes from the UI with no client-visible warning.
3. **Missing `updated_at` on create & in API (`PAR15-GAP-04`):** `record_transaction` never sets `updated_at`; `_update_transaction_status` adds it to Firestore, but `TransactionRecord` has no `updated_at` field so it is dropped from `GET /transactions/{uid}`.
4. **Cancellation not audited (`STU18-GAP-04`):** `cancel_subscription` (`subscription_service.py:548-554`) updates only `subscriptions/{uid}`; `subscriptions/{uid}/history` keeps showing `status: "active"`, `cancel_at_period_end: false`.

---

## H. Flutter Implementation Specification (No Code)

1. **Shared prerequisite fixes (Backend — separate approval required before Flutter E2E):**
   - **Startup (`PAR15-GAP-01`):** Import `Any` and `Optional` in `Backend/routers/payment_router.py:20` (`from typing import Any, List, Optional`) and add `from __future__ import annotations` at line 1 so the module is safe across Python 3.9–3.14 and `Backend/Dockerfile` (`python:3.12-slim`).
   - **Reconcile terminal states (`PAR15-GAP-03`):** In `reconcile_payment_order`, when no captured payment is found and `order_status` from Razorpay is `"failed"` (or `"cancelled"` if applicable), call `_update_transaction_status(order_id, None, TransactionStatus.FAILED, error_message=...)`; keep `pending` only for `"created"`/`"attempted"`. Handle `payment.failed` and `refund.processed`/`payment.refunded` in `/webhook` (`STU18-GAP-07`).
   - **Schema normalization (`PAR15-GAP-04`):** Add `updated_at: Optional[datetime]` to `TransactionRecord`, write `created_at`/`updated_at`/`completed_at` consistently as timezone-aware UTC (or Firestore `SERVER_TIMESTAMP`), log + surface malformed rows in admin monitoring rather than silently dropping them, and make `/verify` return `403` (not `500`) on ownership mismatch.
2. **Dart Models (`features/payment/data/dtos/payment_dtos.dart` or `domain/entities/payment_transaction.dart`):**
   - `PaymentTransactionDto` matching `TransactionRecord` 1:1: `transactionId`, `parentId`, `orderId`, `paymentId` (`String?`), `amountPaise` (`int`), `currency`, `status` (`PaymentTransactionStatus` enum with `unknown` fallback for forward compatibility), `planId`, `errorMessage` (`String?`), `createdAt` (`DateTime`), `completedAt` (`DateTime?`), `updatedAt` (`DateTime?`).
   - Parse ISO strings **and** Firestore-style timestamp maps/strings defensively; format display amounts from integer paise (`₹{amount ~/ 100}` + `.${(amount % 100).toString().padLeft(2, '0')}` when `amount % 100 != 0`), converted to `Asia/Kolkata` for display.
   - `ReconcileOrderResultDto` (`status`, `reconciled`, `orderStatus`, `message`, `subscriptionId`).
3. **Data Source & Repository (`PAR15-GAP-02`, builds on `STU18-GAP-03`):**
   - `PaymentRemoteDataSource`: add `Future<List<PaymentTransactionDto>> getTransactions({required String accountId})` → `GET /api/payment/transactions/{accountId}`; `Future<ReconcileOrderResultDto> reconcileOrder({required String orderId})` → `POST /api/payment/reconcile/{orderId}`; `Future<SubscriptionStatusDto> getSubscription({required String accountId})`.
   - `PaymentRepository` / `PaymentRepositoryImpl`: expose the same methods wrapped in `_guard` → `ApiResult<T>`, preserving `401`/`403` vs network errors.
4. **State Management (`payment_controller.dart` or dedicated `paymentHistoryControllerProvider`):**
   - Prefer a **separate** `PaymentHistoryController` (`StateNotifier<PaymentHistoryState>`) so a history failure never wipes `plans` or `subscription` (`PAR15-GAP-05`).
   - `PaymentHistoryState`: `isInitialLoading`, `isRefreshing`, `transactions`, `historyError`, `reconcilingOrderId`, `actionMessage`.
   - Load on init using `session.actorId` **only** after asserting `session.role == Role.parent` (or `Role.student` on Student route); guard against stale responses when switching accounts.
   - Persist `pendingOrderId` per account (e.g. `SharedPreferences` key `pending_order_{uid}`) on checkout dismiss/verify failure; clear only on `completed` or confirmed `failed`. Surface a banner for that persisted order even after app restart.
   - `reconcile(orderId)`: set `reconcilingOrderId`, call repo, re-fetch transactions (+ subscription & `parentDashboardControllerProvider` / `childEntitlementsProvider` invalidation on `reconciled == true`), clear `reconcilingOrderId`.
5. **UI (`features/payment/presentation/widgets/payment_history_section.dart` + `payment_transaction_detail_sheet.dart`):**
   - Embed `PaymentHistorySection` below plan cards in `SubscriptionPage` (`subscription_page.dart`) and on the Web Billing tab equivalent.
   - Use Light Lavender glass tokens (`GlassCard`, `StatusPill` with `success` / `warning` / `danger` / `neutral` for refunded) — no `slate-900` surfaces.
   - Responsive: stacked cards `<600dp`, data table `≥600dp`; `RefreshIndicator`; `Semantics(liveRegion: true)` for reconcile results; `Copy` buttons for IDs.
6. **Routing:**
   - Reuse existing `/parent/subscription` (`app_router.dart:303-308`) with an optional `?section=history` scroll anchor; enforce role redirect so Students do not land on Parent routes and vice versa (`STU18-GAP-01`).

---

## I. Implementation Steps

| Step | Task | Expected Output | Dependencies |
|---|---|---|---|
| **1** | **Unblock startup (`PAR15-GAP-01`):** Add `Any`, `Optional` imports (+ `from __future__ import annotations`) in `Backend/routers/payment_router.py`; add a CI smoke test that imports `main:app` inside the `python:3.12-slim` Docker image | `python -c "from main import app"` succeeds on Python 3.12 and 3.14 | None — **do first (P0)** |
| **2** | **Fix ledger integrity (`PAR15-GAP-03`, `PAR15-GAP-04`, `STU18-GAP-05/07`):** Mark `failed` orders `failed` in reconcile & webhook; check order ownership before `handle_payment_failure`; return `403` on cross-account verify; add `updated_at` to `TransactionRecord`; unify UTC timestamps; audit cancel in `subscriptions/{uid}/history` | Terminal states never stuck in `pending`; no cross-account corruption; consistent timestamps | Step 1; owner approval for backend edits |
| **3** | **Decouple Web history fetch & add per-row Reconcile (`PAR15-GAP-03`, `PAR15-GAP-05`):** Split `SubscriptionPlansPanel.refresh()` into independent `loadPlans`, `loadSubscription`, `loadTransactions` calls; add `isLoadingTransactions`; persist `pendingOrderId` in `sessionStorage`/`localStorage` per uid; add per-row `Reconcile` button, `error_message`, `payment_id`, distinct `refunded` pill, paise-safe currency format, human plan names, and mobile stacked layout; re-theme to Light Lavender | Refreshing the browser preserves the Reconcile CTA; `/plans` failure no longer hides Payment History | Step 2 |
| **4** | **Create Flutter DTOs, data source & repository (`PAR15-GAP-02`):** Add `PaymentTransactionDto`, `ReconcileOrderResultDto`, `getTransactions`, `reconcileOrder`, `getSubscription` with `ApiResult` error mapping and unit tests using fake Dio adapter | Repository returns typed transactions & maps `403`/network errors without throwing | Step 1 |
| **5** | **Implement Flutter `PaymentHistoryController` & checkout persistence (`PAR15-GAP-02/03`):** Role-checked load, separate history error state, persisted `pendingOrderId`, per-row reconcile with provider invalidation on success | Controller unit tests pass for empty, multi-row, error, restart-recovery, and reconcile paths | Step 4 |
| **6** | **Build Flutter `PaymentHistorySection` & detail sheet (`PAR15-GAP-02`, `PAR15-GAP-05`):** Integrate into `SubscriptionPage`, add skeleton/empty/error states, responsive tiles/table, Light Lavender pills, copyable receipt sheet, and widget tests at `360×800` & `1024×768` | Parent can view & reconcile full history on Android/iOS with zero overflow | Steps 4–5, Phase 5 theme tokens |
| **7** | **(Optional, requires approval) Expose Subscription Lifecycle History (`PAR15-GAP-04`):** Add `GET /api/payment/subscription-history/{parent_id}` backed by existing `SubscriptionService.get_subscription_history` + record cancel events | Auditable activation/cancellation timeline on Web & Flutter | Step 2 + explicit owner approval (new endpoint) |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Docker / Python 3.12 cold start | Backend smoke / CI | Build `Backend/Dockerfile` (`python:3.12-slim`) and run `python -c "from main import app"` | Exit code `0`; no `NameError`; `/ready` healthy (`PAR15-GAP-01`) |
| Parent with no orders | Backend + Flutter widget | `GET /api/payment/transactions/{own_uid}` on fresh parent; open Flutter `SubscriptionPage` | API `200 []`; skeleton shows during fetch; *"No payments yet"* + `View Plans` appears **only after** `200 []` |
| Multi-status ordering & formatting | Backend + Flutter widget | Seed `pending` (older), `completed` (newest), `failed` with `error_message`, `refunded` for own uid | Newest first; `₹999.00` / `₹849.19` exact paise; IST timestamps; 4 distinct status labels/colours; failed reason visible |
| Cross-parent & wrong-role access | Backend API + security | Parent A requests `/transactions/{parentB}`; SuperAdmin JWT requests `/transactions/{parentA}`; no token | `403` for other parent & SuperAdmin; `401` without token; **zero** documents leaked |
| Browser refresh / app restart mid-checkout | Web E2E + Flutter integration | Create order → dismiss Razorpay sheet → refresh page / kill & relaunch app → open Payment History | `pending` row still shows `Check Status` / Reconcile CTA from persisted `pendingOrderId` (`PAR15-GAP-03`) |
| Captured-at-provider recovery | Backend + Flutter integration | Mock Razorpay `fetch_order_payments` returning a `captured` payment for a locally `pending` order → tap `Check Status` | `reconciled: true`; row becomes `completed` with `payment_id`; Premium unlocks immediately; dashboard entitlements refresh |
| Declined / failed at provider | Backend + Flutter integration | Mock Razorpay `order.status = "failed"`, no captured payments (and `payment.failed` webhook) | Local row transitions `pending → failed` with reason — never stays `pending` forever (`PAR15-GAP-03`, `STU18-GAP-07`) |
| Tampered signature on another parent's order | Backend security | Parent B submits `/verify` with Parent A's `order_id` and bad signature | `400` returned; Parent A's transaction remains `pending` (**not** `failed`); Parent A's history unchanged (`STU18-GAP-05`) |
| History endpoint `500` while plans `200` | Web + Flutter widget | Mock `/transactions` → `500`, `/plans` & `/subscription` → `200` | Plans & Current Subscription remain visible; history card shows inline error + `Retry`; tapping `Retry` recovers (`PAR15-GAP-05`) |
| Malformed legacy transaction row | Backend unit | Insert row with `status="completed"` and `completed_at=None` alongside valid rows | Valid rows still return; malformed row logged with `transaction_id` (and surfaced in admin diagnostics, not silently lost) (`PAR15-GAP-04`) |
| Responsive & accessibility | Flutter widget + manual a11y | `360×800`, `768×1024`, `1440×900`; TalkBack/VoiceOver; Light Lavender theme | No horizontal overflow on phone; status not colour-only; live-region announcement on reconcile; no dark `slate-900` cards |

---

## K. Gaps and Recommendations

### Confirmed Issues (Parent Payment History)

1. **`PAR15-GAP-01` (P0 — FastAPI fails to import on Python ≤3.13, including the project's `python:3.12-slim` Dockerfile):**
   - **Evidence:** `Backend/routers/payment_router.py:20` imports only `List` from `typing`, but `:82` annotates `current_user: Any, requested_id: Optional[str] = None`. `Any` and `Optional` are undefined in module scope, and there is no `from __future__ import annotations`. `Backend/main.py:46` imports `payment_router` unconditionally at startup. `Backend/Dockerfile:2` uses `FROM python:3.12-slim` and `install.sh:52` permits Python 3.9+, where eager annotation evaluation raises `NameError: name 'Any' is not defined` and kills the entire API process. Local runs survive only because `Backend/venv_linux/bin/python3` is Python `3.14.4` (PEP 649 lazy annotations), verified via AST inspection.
   - **Affected files:** `Backend/routers/payment_router.py`, `Backend/Dockerfile`, CI/startup smoke tests.
   - **Required fix:** Import `Any` and `Optional` (`from typing import Any, List, Optional`) and add `from __future__ import annotations` at the top of `payment_router.py`; run `import main` in CI on the exact Docker base image.

2. **`PAR15-GAP-02` (P1 — Flutter Payment History is completely missing across data, state, and UI layers):**
   - **Evidence:** `Android_App/lib/features/payment/data/datasources/payment_remote_data_source.dart:5-21`, `domain/repositories/payment_repository.dart:5-16`, `data/repositories/payment_repository_impl.dart:25-47`, and `data/dtos/payment_dtos.dart` implement only plans/create-order/verify (extends `STU18-GAP-03`). `PaymentState` (`payment_controller.dart:10-46`) has no transaction state, and `SubscriptionPage` (`subscription_page.dart:17-105`) renders no history section. `Android_App/test/features/payment/payment_test.dart` has no history tests.
   - **Affected files:** `Android_App/lib/features/payment/**`, `Android_App/lib/router/app_router.dart`, `Android_App/test/features/payment/payment_test.dart`.
   - **Required fix:** Implement Steps 4–6 (DTOs, `getTransactions`, `PaymentHistoryController`, responsive `PaymentHistorySection` + detail sheet).

3. **`PAR15-GAP-03` (P1 — Abandoned/failed orders stay `pending` forever and lose their Reconcile handle on refresh):**
   - **Evidence:** `/webhook` ignores `payment.failed` and refund events (`payment_router.py:908-909`, `STU18-GAP-07`). `/reconcile/{order_id}` returns `reconciled: false` without marking locally `pending` orders `failed` even when Razorpay `order.status` is `failed` (`payment_router.py:964-966`). `_update_transaction_status` silently swallows update failures (`payment_service.py:707-709`). On Web, `pendingOrderId` lives only in React `useState` (`SubscriptionPlansPanel.tsx:61`) and disappears on refresh/re-login; history rows with `status === 'pending'` render **no** Reconcile button (`:442-462`).
   - **Affected files:** `Backend/routers/payment_router.py`, `Backend/services/payment_service.py`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, Flutter `payment_controller.dart`.
   - **Required fix:** Reconcile/webhook terminal-state updates + per-account persisted `pendingOrderId` + per-row `Check Status` action.

4. **`PAR15-GAP-04` (P2 — Unreachable subscription history, timestamp drift, stripped `updated_at`, and silent row dropping):**
   - **Evidence:** `SubscriptionService.get_subscription_history` (`subscription_service.py:571-629`) has **zero** callers in `Backend/routers/`; `cancel_subscription` (`:548-554`) writes no history snapshot (`STU18-GAP-04`). `record_transaction` writes ISO-string `created_at` without `updated_at` (`payment_service.py:473-501`), while `_update_transaction_status` writes naive `datetime.utcnow()` Timestamps for `completed_at`/`updated_at` (`:690-701`); `TransactionRecord` (`payment_models.py:607-655`) omits `updated_at`, stripping it from API output. `get_transaction_history` silently skips any doc failing `TransactionRecord` validation (`payment_service.py:558-561`), and sorts via `str(created_at)` (`:545`), which misorders mixed native-Timestamp vs ISO-string legacy docs on the same day.
   - **Affected files:** `Backend/models/payment_models.py`, `Backend/services/payment_service.py`, `Backend/services/subscription_service.py`, `Backend/routers/payment_router.py`.
   - **Required fix:** Normalize UTC timestamps, expose `updated_at`, add observability for skipped records, record cancellations in history, and (with approval) expose `GET /api/payment/subscription-history/{parent_id}`.

5. **`PAR15-GAP-05` (P2 — Web history `Promise.all` coupling, false loading-empty flash, raw formatting, `500` on cross-account verify, and dark mobile-overflow table):**
   - **Evidence:**
     - `SubscriptionPlansPanel.tsx:67-79` couples `/plans`, `/subscription`, and `/transactions` in one `Promise.all` — any single failure hides the entire billing panel behind one error.
     - `:425` renders the empty state whenever `transactions.length === 0` without checking `loading`, flashing *"No payments yet"* on every cold load.
     - `:431` forces `min-w-[560px]` horizontal scroll on phones; `:445` prints lowercase raw `plan_id` (`"premium monthly"`); `:447` omits trailing zero paise (`99950` → `₹999.5`); `:450-456` colours `refunded` amber (same as `pending`); `error_message`, `payment_id`, and `completed_at` are never rendered.
     - Cross-account `/verify` raises `PaymentServiceError("Payment order does not belong to this parent")` (`payment_service.py:352-357`) which `payment_router.py:450-456` maps to **`500`** instead of `403`.
     - History card uses dark `bg-slate-900` / `bg-slate-950` / `text-white` (`:418-466`, tracked visually under `PAR14-GAP-06`).
   - **Affected files:** `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, `Backend/routers/payment_router.py`.
   - **Required fix:** Independent fetch states, loading skeleton, per-row actions, plan-name lookup, exact 2-decimal INR formatting, `refunded` pill, Light Lavender responsive cards/table, and `403` mapping for ownership mismatch.

6. **`PAR15-GAP-06` (P2 — Missing regression tests for Parent history, lifecycle statuses, and container startup):**
   - **Evidence:** `Backend/tests/test_subscriptions_all_roles.py:118-146` exercises `/transactions` only for **Student** empty (`[]`) and Student self-purchase (`completed`). No backend test covers Parent `/transactions`, cross-parent `403` on `/transactions`, descending multi-row ordering, `failed`/`refunded`/`error_message` payloads, reconcile marking failed orders, or Python 3.12 import. `Android_App/test/features/payment/payment_test.dart:19-238` mocks only plans/order/verify and asserts plan cards + unlocked banner.
   - **Affected files:** `Backend/tests/test_subscriptions_all_roles.py` (or new `test_payment_history.py`), `Android_App/test/features/payment/payment_test.dart`.
   - **Required fix:** Add the backend and Flutter test matrix in Section J.

### Shared Backend Dependencies (Tracked in `STU-18` — Do Not Duplicate)

- `STU18-GAP-02`: Flutter `PaymentOrderDto` drops `key_id` (checkout fails without `--dart-define`).
- `STU18-GAP-03`: Flutter missing subscription status / reconcile / cancel methods & persisted `pendingOrderId`.
- `STU18-GAP-04`: Cancel leaves `status="active"` and skips `subscriptions/{uid}/history`.
- `STU18-GAP-05`: Invalid signature marks the target order `failed` **before** checking order ownership (`payment_service.py:327-330` vs `:352-357`).
- `STU18-GAP-06`: Early renewal discards remaining days (`start_date = now`).
- `STU18-GAP-07`: `payment.failed` / refund webhooks ignored (`payment_router.py:909`); non-atomic webhook dedupe (`:835-836`).
- `STU18-GAP-09`: Hardcoded plan IDs (`CreateOrderRequest`) prevent purchasing new SuperAdmin-created plans (history lookup must therefore tolerate unknown `plan_id`s gracefully).

### Recommendations (Not Confirmed Bugs — Require Product / Owner Decision)

- **Receipt download / invoice PDF:** Razorpay Orders API does not automatically generate GST invoices; if eKLAVYA needs downloadable invoices for parents, define invoice numbering & tax fields as a separate feature.
- **Server-side pagination & status filter:** Only needed once parents accumulate dozens of orders; if added, create the composite Firestore index `(parent_id ASC, created_at DESC)` in `firestore.indexes.json` and add `limit`/`cursor`/`status` to `GET /transactions/{parent_id}`.
- **Auto-polling after checkout dismiss:** Optional short poll (e.g. 3 attempts at 5s intervals) after dismissing checkout before relying on manual Reconcile, to avoid extra load.
- **Unified `Plan History` timeline:** Combining `transactions` and `subscriptions/{uid}/history` into one timeline is a UX enhancement once Step 7's endpoint is approved.

---

## Unresolved Questions for Owner

1. **Docker / Python runtime:** Should we standardize production & CI on the `Backend/Dockerfile` `python:3.12-slim` image (fixing `PAR15-GAP-01` immediately) or upgrade the base image to Python 3.14 as well? (Either way, the missing `Any`/`Optional` imports must be fixed.)
2. **Cancelled / failed checkout rows:** Should failed or abandoned `pending` orders older than e.g. 24 hours be auto-marked `expired`/`failed` in history, or kept `pending` with a "Check Status" action until Razorpay reports a terminal state?
3. **Plan History endpoint:** Do you approve adding `GET /api/payment/subscription-history/{parent_id}` (wrapping the already-implemented `SubscriptionService.get_subscription_history`) so parents can see past renewals and cancellations alongside payment transactions?
