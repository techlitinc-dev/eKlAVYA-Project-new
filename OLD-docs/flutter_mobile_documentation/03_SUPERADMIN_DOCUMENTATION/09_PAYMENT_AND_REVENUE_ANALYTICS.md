# ADM-09 — Payment & Revenue Analytics

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-09` |
| **Module Name** | Payment & Revenue Analytics (Collected/Refunded/Net Revenue, Transaction Ledger, Filters & Time-Series Reporting) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P1** (**Misleading "Pending Revenue" & overstated "Collected Revenue"** — abandoned orders inflate `total_pending_inr`, refunds are never written or netted, and `/overview` uses a different formula `ADM09-GAP-01`; **no filters, date ranges, per-parent lookup, or pagination beyond 20 in UI** `ADM09-GAP-02`; **full-collection in-memory stream & sort on every request** `ADM09-GAP-03`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-02` (`02_SUPERADMIN_DASHBOARD.md` — revenue parity `ADM02-GAP-03`), `ADM-05` (`05_PARENT_MANAGEMENT.md` — per-parent payments `ADM05-GAP-04`), `ADM-07` (`ADM07-GAP-01` in-flight price changes), `ADM-08` (`08_SUBSCRIPTION_MONITORING.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `PAR-14`, `PAR-15` (`PAR15-GAP-01` startup crash, `PAR15-GAP-03` stuck pending, `PAR15-GAP-04` timestamps), `STU-18` (`STU18-GAP-04`–`07`) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/payments/report` (`superadmin_router.py:1213-1260`) computes status counts, `total_collected_inr` (sum of `completed`), `total_pending_inr` (sum of **all** `pending`), and a paginated `recent_transactions` list — **but streams & sorts the entire `transactions` collection in memory, sums abandoned orders into "Pending", has no refund netting, omits `error_message`, and supports no filters or time-series** (`ADM09-GAP-01`–`04`) · **Web:** Embedded KPI cards & 6-column `Recent Payment Transactions` table in `SuperAdminSubscriptions.tsx` (`:126-152`, `:307-343`) — **hardcoded `limit=20` without pager, truncated non-clickable account IDs, raw `plan_id`, missing failure reasons/`payment_id`, amber `refunded` pill, coupled `Promise.all`, and dark `slate-900` styling** (`ADM09-GAP-02`/`05`/`06`) · **Flutter:** **Not implemented** (`ADM09-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:753`, `:819`, `:1213-1260`), `Backend/routers/payment_router.py` (`:567-670`, `:839-918`, `:921-981`), `Backend/services/payment_service.py` (`:425-571`, `:652-709`), `Backend/models/payment_models.py` (`:39-51`, `:573-691`), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx` (`:24-55`, `:126-152`, `:307-343`), `Backend/tests/test_subscriptions_all_roles.py` (`:257-274`) |

---

## B. Module Purpose

Payment & Revenue Analytics gives SuperAdmins a **financially accurate, auditable** view of subscription money flow:

1. **Accurate financial KPIs:** Distinguish **Gross Collected**, **Refunded**, **Net Revenue**, **Recent Pending Checkouts** (actionable, ≤24h), and **Failed Payments** — in exact paise, reconciled with the Dashboard (`ADM-02`).
2. **Searchable, filterable ledger:** Filter transactions by date range, status, plan, and payer (`account_id`), with working pagination across **all** historical records.
3. **Trend & conversion insight:** View revenue over time (daily/weekly/monthly), per-plan revenue split, average order value (AOV), and checkout success rate.
4. **Operational drill-down:** Copy full `order_id` / `payment_id` / `account_id`, inspect `error_message` on failed payments, and jump to the payer's Parent/Student 360° profile.

**Expected outcome:** Every rupee shown on the Dashboard, Payments Report, and Parent 360° matches the same `transactions` source of truth; abandoned orders never masquerade as pending revenue; refunds are tracked; and operators can filter, paginate, and export records on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 Backend Report Aggregation (`GET /api/superadmin/payments/report`, `superadmin_router.py:1213-1260`)

- **Query params:** `limit` (default `20`, `ge=1, le=100`), `offset` (default `0`, `ge=0`). **No `account_id`, `status`, `plan_id`, `from`, or `to` parameters.**
- **In-memory full scan (`ADM09-GAP-03` — P1):**
  - `txns = [(d.id, d.to_dict() or {}) for d in db.collection(TRANSACTIONS_COLLECTION).stream()]` (`:1222`) loads **every transaction ever created** into memory.
  - Sorts in Python: `txns.sort(key=lambda pair: str(pair[1].get("created_at") or ""), reverse=True)` (`:1234`) — subject to mixed ISO-string vs native-Timestamp misordering (`PAR15-GAP-04`).
- **Aggregation rules (`:1223-1233`):**
  - `counts` initialized to `{"completed": 0, "pending": 0, "failed": 0, "refunded": 0}` (unexpected statuses added dynamically).
  - `collected_paise += amt` when `st == "completed"` (`:1230-1231`).
  - `pending_paise += amt` when `st == "pending"` (`:1232-1233`).
- **Row projection (`:1235-1249`):** `transaction_id`, `account_id` (from `t.parent_id`), `order_id`, `payment_id`, `plan_id`, `amount_inr` (`round(amount / 100.0, 2)` float), `currency`, `status`, `created_at` (`str(...)`), `completed_at` (`str(...)` or `None`).
  - **`error_message` is omitted** (`ADM09-GAP-05`).
  - `amount` is returned as a **float rupee** (`amount_inr`) rather than integer paise, losing precision safety (`PAR14-GAP-03` class).
- **Response (`:1251-1260`):** `{ status: true, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions: page["items"], limit, offset }` (note: **no `total` key** on the page object — clients must use `total_transactions`).

### C.2 Financial Accuracy Defects (`ADM09-GAP-01` — P1)

1. **Abandoned checkouts inflate "Pending Revenue":**
   - Every `POST /api/payment/create-order` writes a new `transactions` doc with `status: "pending"` (`payment_service.py:228-235`), even if the user taps Upgrade 5 times and never opens checkout.
   - `payment.failed` webhooks are ignored (`STU18-GAP-07`), and `/reconcile` doesn't mark failed orders `failed` (`PAR15-GAP-03`), so abandoned orders stay `pending` forever.
   - `/payments/report` sums **all** of them into `total_pending_inr`, rendered as **`Pending: ₹…`** on the Web KPI card (`SuperAdminSubscriptions.tsx:131`) — an ever-growing, fictitious liability/pipeline number.
2. **Refunds are never recorded or netted:**
   - Grep across `Backend/routers/` for `refund` finds **only** `counts["refunded"] = 0` (`superadmin_router.py:1223`) and a docstring (`payment_router.py:594`).
   - `/webhook` handles only `payment.captured` / `order.paid` (`payment_router.py:839`); `refund.processed` / `payment.refunded` fall into `ignored:{event_type}` (`:909`).
   - Refunds issued in the Razorpay dashboard leave the transaction `"completed"` → `total_collected_inr` **overstates net revenue**. Conversely, if a row were manually set to `"refunded"`, it would vanish from `collected_paise` with no separate `total_refunded_inr` / `net_revenue_inr`.
3. **Dashboard ↔ Payments Report disagreement (`ADM02-GAP-03`):**
   - `/overview` computes `total_revenue_inr` from `subscriptions` where `status=="active"` (`:753, 819`), while `/payments/report` sums `transactions` where `status=="completed"` (`:1230-1231`). Admin grants (`amount_paid: 799900` on `subscriptions`, `0` transactions — `ADM03-GAP-03`) inflate `/overview` but not `/payments/report`.

### C.3 Missing Analytics Dimensions (`ADM09-GAP-04` — P2)

- No **time-series** buckets (`daily` / `weekly` / `monthly` gross, refunded, net, count).
- No **per-plan** breakdown (`premium_monthly` vs `premium_yearly` revenue & count).
- No **checkout conversion / success rate** (`completed / (completed + failed)`), **average order value (AOV)**, or **unique paying accounts** count.

### C.4 Web UI Defects (`SuperAdminSubscriptions.tsx`)

- **20-row hard cap, no pager or filters (`ADM09-GAP-02`):** `load()` (`:31`) hardcodes `/api/superadmin/payments/report?limit=20`; no `offset` state, no `Previous`/`Next` buttons, no status/date/plan/account filters.
- **Coupled loader (`ADM09-GAP-05`):** `:28-32` awaits `/subscriptions`, `/plans/manage`, and `/payments/report` in one `Promise.all` — a plan-catalog error blanks the financial report too.
- **Transaction table (`:307-343`):**
  - `Account` (`:326`): `String(t.account_id || '').slice(0, 14)…` — **truncated, non-copyable, non-clickable** (can't open Parent/Student 360°).
  - `Order` (`:327`): shows `order_id` only; **`payment_id` not shown**; no copy buttons.
  - `Plan` (`:328`): raw `plan_id` (`premium_monthly`).
  - `Amount` (`:329`): `₹{(t.amount_inr ?? 0).toLocaleString('en-IN')}` — drops trailing zero paise (`999.5` instead of `₹999.50`).
  - `Status` (`:331-333`): `completed` → emerald, `failed` → rose, **everything else (`pending`, `refunded`) → amber**.
  - **No failure reason (`error_message`)** displayed or expandable.
- **KPI cards (`:126-152`):** `Payments (Done / Pend / Fail)` omits `refunded` count; `Pending: ₹…` shows unfiltered abandoned-order sum.
- **Dark styling:** `bg-slate-900`, `from-purple-900/40`, `text-white` (`:128-150`, `:308-343`).

### C.5 Flutter Payment & Revenue Analytics

**Not implemented** (`ADM09-GAP-06`). No admin payment screens or DTOs exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Financial KPI Summary | Gross collected, refunded, net revenue, recent pending (≤24h), failed count & success rate | Open Payments view / change date range | Exact integer paise; consistent with `/overview` & Parent 360° | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/payments/report` (+ `from`/`to`) | SuperAdmin JWT | Abandoned orders inflate pending; refunds ignored; disagrees with `/overview` (`ADM09-GAP-01`) |
| Transaction Ledger & Filters | Browse & filter all Razorpay transactions | Filter status/plan/account/date → paginate | Query-level filtered, newest-first, paginated across all history | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /payments/report?status=&plan_id=&account_id=&from=&to=&limit=&offset=` (params missing) | SuperAdmin JWT | Only `limit`/`offset` (`ADM09-GAP-02`); UI capped at 20 without pager (`ADM09-GAP-02`) |
| Transaction Detail & Receipt Copy | Inspect full IDs, timestamps, amount & failure reason | Tap transaction row → detail sheet | Shows `transaction_id`, `order_id`, `payment_id`, `account_id` (copyable + profile link), paise amount, `error_message`, status timeline | **Not implemented** (P2) | Include `error_message`, `amount` (paise), `updated_at` in API | SuperAdmin JWT | `error_message` & `payment_id` hidden; truncated account ID (`ADM09-GAP-05`) |
| Revenue Time-Series & Plan Breakdown | Daily/weekly/monthly net revenue chart & per-plan split | Select range (`7d`/`30d`/`90d`/`12m`) & granularity | Aggregated buckets for charts + per-plan totals | **Not implemented** (P2) | `GET /api/superadmin/payments/timeseries?granularity=&from=&to=` (proposed) | SuperAdmin JWT | No time-series or plan breakdown endpoint (`ADM09-GAP-04`) |
| CSV Export (Audited) | Download filtered transaction ledger for accounting | Click `Export CSV` → confirm | Streams filtered CSV (no secrets); writes `EXPORT_PAYMENTS` audit event | **Not implemented** (P3) | `GET /api/superadmin/payments/export.csv` (proposed) | SuperAdmin JWT | Not implemented (`ADM09-GAP-04`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminPaymentsAndRevenuePage` (Web `/superadmin/subscriptions` payments section or `/superadmin/payments` · Flutter `/superadmin/payments`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminPaymentsAndRevenuePage` (new dedicated page or tab in Web `SuperAdminSubscriptions`; new Flutter `features/superadmin/presentation/pages/admin_payments_revenue_page.dart`) |
| **2. Screen purpose** | Provide reconciled revenue KPIs, trend charts, and a filterable, paginated Razorpay transaction ledger with drill-down |
| **3. Entry point** | SuperAdmin shell → `Payments & Revenue` (or `Subscriptions & Plans` → `Payments` tab); deep link `/superadmin/payments?account_id={uid}` from Parent/Student 360° (`ADM-05`) |
| **4. Navigation destination** | Account link → `AdminParentDetailPage` / `AdminStudentDetailPage`; `Pending Payment` row → subscriber detail / order status (`ADM-08`); plan filter → `AdminSubscriptionPlansPage` (`ADM-07`) |
| **5. UI layout** | Light Lavender `GlassBackground`. Top bar: date-range selector (`Today`, `7d`, `30d`, `90d`, `All time`, custom `from`/`to`) + `Export CSV` (if approved) + `Refresh`. Row 1: 5 KPI `GlassCard`s (**Net Revenue**, **Gross Collected**, **Refunded**, **Pending Checkouts (24h)**, **Success Rate**). Row 2: Revenue trend chart (`GlassCard`, fl_chart on Flutter / SVG chart on Web) + Plan Breakdown bars. Row 3: Filterable `Transaction Ledger` (`Status` chips, `Plan` dropdown, `Account ID` search) with pagination (`Previous`/`Next`, page size 20/50/100) |
| **6. Header and app bar** | Title `Payments & Revenue`, subtitle *"Reconciled Razorpay transactions, refunds, and subscription revenue"*, last-refreshed timestamp |
| **7. Buttons and actions** | Date-range chips; status/plan filters; `Refresh`; row tap → `TransactionDetailSheet`; copy buttons on IDs; `Previous`/`Next` pager |
| **8. Forms and input fields** | `account_id` / `order_id` / `payment_id` search; date pickers (`from <= to`); status multi-select (`completed`, `pending`, `failed`, `refunded`); plan select |
| **9. Validation rules** | Validate date range (`from <= to`, max span e.g. 366 days for time-series); integer paise formatting everywhere (`₹{rupees}.{paise:02d}`); **never** display abandoned >24h orders as "Pending Revenue" (`ADM09-GAP-01`) |
| **10. Loading state** | Skeleton KPIs + chart shimmer + table skeleton rows on initial load; retain previous data with progress bar during filter/page changes |
| **11. Empty state** | *"No transactions match these filters"* + `Clear filters`; genuine zero-revenue state shows `₹0.00` with *"Completed Razorpay payments will appear here"* |
| **12. Error state** | Independent section errors (KPIs/chart vs ledger); `role="alert"` + `Retry`; `401` → `/superadmin/login`; `403` → permission denied |
| **13. Success state** | Reconciled totals matching `/overview`; copied-ID `SnackBar`; export-started confirmation |
| **14. Responsive behaviour** | Phone: 2-column KPI cards, horizontally scrollable chart, stacked transaction cards (`plan + status`, `₹amount + date`, truncated mono order + copy); Tablet/Desktop: 5-column KPIs, 2-column charts, full ledger table |
| **15. Accessibility requirements** | Chart has text summary/table alternative; status conveyed by icon + text; 48dp copy/pager targets; `aria-live` on filter result count |
| **16. API calls triggered** | `GET /api/superadmin/payments/report?from=&to=&status=&plan_id=&account_id=&limit=&offset=`; `GET /api/superadmin/payments/timeseries?granularity=&from=&to=` (once added); `GET /api/superadmin/payments/export.csv` (once added) |
| **17. Data displayed** | KPIs (`gross_collected_paise`, `refunded_paise`, `net_revenue_paise`, `recent_pending_paise_24h`, `status_counts`, `success_rate_pct`, `unique_payers`, `aov_paise`), time-series buckets, plan breakdown, and transaction rows (`transaction_id`, `account_id`, `order_id`, `payment_id`, `plan_id`, `amount` paise, `currency`, `status`, `error_message`, `created_at`, `completed_at`) |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); exports audited |

### E.2 Target Reconciled Payment Aggregation & Drill-Down Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminPaymentsAndRevenuePage
    participant API as FastAPI /api/superadmin/payments
    participant FS as Firestore (transactions)

    A->>UI: Open Payments & Revenue (range=30d)
    par Independent section loads
        UI->>API: GET /payments/report?from=...&to=...&limit=20&offset=0
        UI->>API: GET /payments/timeseries?granularity=day&from=...&to=...
    end

    Note over API,FS: [FIX ADM09-GAP-03] Server-side where(status/plan/parent_id/created_at)<br/>+ order_by(created_at DESC) + cursor/offset + composite indexes
    API->>FS: Filtered transactions query
    Note over API,FS: [FIX ADM09-GAP-01] gross = Σ completed; refunded = Σ refunded;<br/>net = gross − refunded; pending_24h = Σ pending created_at ≥ now−24h
    API-->>UI: 200 { gross, refunded, net, pending_24h, status_counts, total, items[] }
    UI->>UI: Render exact ₹X.XX KPIs, trend chart & paginated ledger [FIX ADM09-GAP-02/04]

    A->>UI: Filter status=failed → tap failed row
    UI->>UI: Open TransactionDetailSheet: full copyable IDs, ₹ amount,<br/>error_message ("Invalid payment signature"), IST timestamps [FIX ADM09-GAP-05]
    A->>UI: Tap account_id → navigate to Parent/Student 360°
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/payments/report` | **SuperAdmin JWT** | **Today:** `limit?` (1–100, def 20), `offset?` (≥0). **Required:** `from?`, `to?` (ISO date), `status?` (`completed\|pending\|failed\|refunded`), `plan_id?`, `account_id?` | **Today:** `{ status: true, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions[], limit, offset }` (**no `total` key**) | `401`, `403`, `500`; *(target `422` on invalid status/date range)* | `AdminPaymentsAndRevenuePage`, `/overview` cross-check | Section error + Retry; never substitute zeros silently |
| `GET` | `/api/superadmin/payments/timeseries` *(proposed)* | **SuperAdmin JWT** | `granularity=day\|week\|month`, `from?`, `to?` | `{ status: true, buckets: [{ period, gross_paise, refunded_paise, net_paise, completed_count }], by_plan: [...] }` | `401`, `403`, `422` | Trend chart & plan split | **NOT IMPLEMENTED** (`ADM09-GAP-04`) |
| `GET` | `/api/superadmin/payments/export.csv` *(proposed)* | **SuperAdmin JWT** | Same filters as `/report` (bounded, e.g. ≤10,000 rows) | `text/csv` stream + `EXPORT_PAYMENTS` audit | `401`, `403`, `422` | Accounting export | **NOT IMPLEMENTED** |
| `POST` | `/api/payment/webhook` | Razorpay HMAC | Raw event (`payment.captured`, `order.paid`, **`refund.processed`** / **`payment.failed`** after fix) | `{ status: true, duplicate, outcome }` | `400` bad signature/amount, `503` unconfigured | Server-to-server refund/failure updates (`STU18-GAP-07`) | Currently ignores refunds & `payment.failed` (`:909`) |

### Actual JSON Schemas

**Current `GET /api/superadmin/payments/report?limit=2` → `200 OK` (`superadmin_router.py:1251-1260`):**
```json
{
  "status": true,
  "total_transactions": 14,
  "status_counts": {
    "completed": 8,
    "pending": 5,
    "failed": 1,
    "refunded": 0
  },
  "total_collected_inr": 6993.0,
  "total_pending_inr": 4995.0,
  "recent_transactions": [
    {
      "transaction_id": "txn_9f2c1ab84d0e4b6a",
      "account_id": "parent_abc123",
      "order_id": "order_MNxkZ1aB2cD3eF",
      "payment_id": "pay_MNxkZ1aB2cD3eF",
      "plan_id": "premium_monthly",
      "amount_inr": 999.0,
      "currency": "INR",
      "status": "completed",
      "created_at": "2026-12-15T10:30:00+00:00",
      "completed_at": "2026-12-15 10:31:00+00:00"
    },
    {
      "transaction_id": "txn_77aa10bc56d24e90",
      "account_id": "parent_def456",
      "order_id": "order_ZXcvB3nM1qW2eR",
      "payment_id": null,
      "plan_id": "premium_yearly",
      "amount_inr": 9999.0,
      "currency": "INR",
      "status": "failed",
      "created_at": "2026-12-14T18:05:00+00:00",
      "completed_at": "2026-12-14 18:06:00+00:00"
    }
  ],
  "limit": 2,
  "offset": 0
}
```
*(Notice: `total_pending_inr: 4995.0` includes 5 unpaid/abandoned orders; `refunded: 0` always; failed row omits `error_message`; `amount_inr` is float; `completed_at` lacks `T` separator because of naive `datetime.utcnow()` serialization — `PAR15-GAP-04`.)*

**Target `GET /api/superadmin/payments/report` response (additive/backward-compatible upgrade):**
```json
{
  "status": true,
  "range": { "from": "2026-11-16T00:00:00+00:00", "to": "2026-12-16T23:59:59+00:00" },
  "total_transactions": 14,
  "total": 14,
  "status_counts": { "completed": 8, "pending": 5, "failed": 1, "refunded": 1 },
  "gross_collected_paise": 699300,
  "refunded_paise": 99900,
  "net_revenue_paise": 599400,
  "recent_pending_paise_24h": 99900,
  "success_rate_pct": 88.89,
  "total_collected_inr": 6993.0,
  "total_refunded_inr": 999.0,
  "net_revenue_inr": 5994.0,
  "total_pending_inr": 4995.0,
  "recent_transactions": [
    {
      "transaction_id": "txn_77aa10bc56d24e90",
      "account_id": "parent_def456",
      "account_role": "parent",
      "order_id": "order_ZXcvB3nM1qW2eR",
      "payment_id": null,
      "plan_id": "premium_yearly",
      "amount": 999900,
      "amount_inr": 9999.0,
      "currency": "INR",
      "status": "failed",
      "error_message": "Invalid payment signature",
      "created_at": "2026-12-14T18:05:00+00:00",
      "completed_at": "2026-12-14T18:06:00+00:00"
    }
  ],
  "limit": 20,
  "offset": 0
}
```

---

## G. Database Documentation

| Collection | Fields Read / Written | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `transactions` | `parent_id`, `order_id`, `payment_id`, `plan_id`, `amount` (paise), `currency`, `status`, `error_message`, `created_at`, `completed_at`, `updated_at` | **Full `.stream()` + Python `str(created_at)` sort** (`superadmin_router.py:1222, 1234`) on every request | Query-level filters (`status`, `plan_id`, `parent_id`, `created_at` range) + `order_by("created_at", DESC)` + cursor/offset; composite indexes `(created_at DESC)`, `(status ASC, created_at DESC)`, `(plan_id ASC, created_at DESC)`, `(parent_id ASC, created_at DESC)` (`ADM09-GAP-02/03`) |
| `transactions` (refund & pending fields) | `refunded_amount` (paise), `refunded_at`, `failure_code` | **Never written** — webhook ignores `refund.processed` & `payment.failed` (`payment_router.py:909`, `STU18-GAP-07`) | Handle refund/failure webhooks (`ADM09-GAP-01`); store partial/full `refunded_amount` so `net = gross − refunded` is exact |
| `transactions` (order-time snapshot) | `expected_amount`, `plan_snapshot` | Not stored (`ADM07-GAP-01`) | Store immutable order-time price/plan snapshot so historical reports remain accurate after plan edits |
| `platform_metrics` *(proposed rollup)* | `daily_{yyyy_mm_dd}` → `{ gross_paise, refunded_paise, completed_count, by_plan }` | Does not exist | Optional daily rollup for O(1) time-series charts at scale (`ADM09-GAP-04`) |
| `audit_events` | `action: "EXPORT_PAYMENTS"`, `actor`, `filters`, `row_count`, `timestamp` | Not written today | Audit CSV exports if export endpoint is approved (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_payment_dtos.dart`):**
   - `AdminPaymentReportDto` (`totalTransactions`, `total`, `statusCounts`, `grossCollectedPaise`, `refundedPaise`, `netRevenuePaise`, `recentPendingPaise24h`, `totalCollectedInr`, `totalRefundedInr`, `netRevenueInr`, `totalPendingInr`, `transactions`, `limit`, `offset`) — parse **both** current keys (`total_collected_inr`, `recent_transactions`) and upgraded keys (`*_paise`, `total`) for backward compatibility during rollout.
   - `AdminTransactionDto` (`transactionId`, `accountId`, `orderId`, `paymentId`, `planId`, `amountPaise`, `amountInr`, `currency`, `status`, `errorMessage`, `createdAt`, `completedAt`) — format currency from integer paise (`(amountPaise / 100).toStringAsFixed(2)` with `en_IN` grouping).
   - `PaymentTimeSeriesDto` / `RevenueBucketDto` (once endpoint approved).
2. **Repository & Controllers:**
   - `SuperAdminRepository.getPaymentsReport({from, to, status, planId, accountId, limit, offset})`, `getPaymentTimeSeries(...)`.
   - `AdminPaymentsController` (autoDispose): manages date range (`7d`/`30d`/`90d`/`all`), filters, `offset`, `limit`, and **independent** `kpiError` vs `ledgerError` states.
   - `AdminTransactionDetailController` / sheet state for copyable IDs & status timeline.
3. **UI (`admin_payments_revenue_page.dart` + widgets):**
   - KPI `GlassCard`s (`Net Revenue`, `Gross Collected`, `Refunded`, `Pending (24h)`, `Success Rate`).
   - Lightweight chart using an approved charting approach (check `Android_App/pubspec.yaml` — **no chart library is currently installed**; either draw a lightweight custom `CustomPainter` bar/line chart with zero new dependencies or request approval for `fl_chart`).
   - Filter bar + paginated transaction table (`≥768dp`) / cards (`<768dp`) + `TransactionDetailSheet` with `Clipboard.setData` copy buttons and account deep links.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Handle `refund.processed`/`payment.refunded` and `payment.failed` webhooks; add `refunded_paise`, `net_revenue_paise`, `recent_pending_paise_24h`, and `error_message` to `/payments/report`; unify `/overview` revenue with the same source (`ADM09-GAP-01`, `ADM02-GAP-03`).
   - Add `from`/`to`/`status`/`plan_id`/`account_id` filters + `total` key + query-level pagination & indexes (`ADM09-GAP-02`/`03`).
   - Add `/payments/timeseries` (and optional audited `/payments/export.csv`) if approved (`ADM09-GAP-04`).
5. **Web fixes (`SuperAdminSubscriptions.tsx` or new `SuperAdminPayments.tsx`):**
   - Decouple `/payments/report` from `/plans/manage` (`:28-32`); add date-range/status/plan/account filters + `Previous`/`Next` pager (`ADM09-GAP-02`).
   - Show full/copyable `account_id` (linked to 360°), `order_id`, `payment_id`, `error_message` (expandable row or detail sheet), human plan names, exact 2-decimal INR, distinct `refunded` pill + refunded KPI (`ADM09-GAP-05`).
   - Light Lavender re-theme (`ADM09-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Reconcile financial accounting (`ADM09-GAP-01`, `STU18-GAP-07`):** Handle `payment.failed` & refund webhooks (`refunded_amount`, `refunded_at`); return `gross_collected_paise`, `refunded_paise`, `net_revenue_paise`, `recent_pending_paise_24h`, and `error_message`; point `/overview` revenue to the same completed-transactions source | Dashboard, Payments Report & Parent 360° show identical, refund-aware revenue; abandoned orders don't inflate 24h pending | `PAR-19` Wave 0 Step 0.7 coordination |
| **2** | **Add filters & query-level pagination (`ADM09-GAP-02`, `ADM09-GAP-03`):** Add `from`/`to`/`status`/`plan_id`/`account_id` + `total` key + composite indexes in `firestore.indexes.json`; replace full `.stream()` + Python sort with filtered `order_by("created_at", DESC)` queries | Fast, bounded queries and complete historical ledger access | Step 1; test index deployment |
| **3** | **Add time-series & plan breakdown (`ADM09-GAP-04`, optional CSV):** Implement `GET /api/superadmin/payments/timeseries` (and audited CSV export if approved) | Real trend chart & per-plan revenue data | Step 2; owner approval for new endpoints |
| **4** | **Upgrade Web Payments UI (`ADM09-GAP-02`/`05`/`06`):** Decouple loader, add filters & pager, full/copyable IDs + profile links + failure reasons + refunded pill/KPI, exact paise formatting, Light Lavender theme | Complete, accurate Web Payment & Revenue Analytics | Steps 1–3 |
| **5** | **Build Flutter Payment & Revenue Analytics:** DTOs, repository, fault-isolated controller, KPI cards, zero-dependency `CustomPainter` chart (or approved chart lib), filterable ledger + detail sheet, tests | Full Payment & Revenue Analytics on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Gross, refunded & net accuracy | Backend integration | Seed: 2 `completed` (₹999.00, ₹9,999.00), 1 `refunded` (₹999.00, `refunded_amount=99900`), 1 `failed` (₹999.00) | `gross = ₹10,998.00`, `refunded = ₹999.00`, `net = ₹9,999.00`; matches `/overview` revenue (`ADM09-GAP-01`, `ADM02-GAP-03`) |
| Refund webhook updates ledger | Backend API (signed webhook) | Send valid `refund.processed` for a completed `payment_id` | Transaction `status="refunded"` (or `refunded_amount` set), `net_revenue` decreases, duplicate webhook idempotent (`STU18-GAP-07`, `ADM09-GAP-01`) |
| Abandoned orders excluded from 24h pending | Backend integration | Seed 3 `pending` orders: 1 created 1h ago, 2 created 3 days ago | `recent_pending_paise_24h` includes only the 1h-old order; all-time `total_pending_inr` still reported separately (`ADM09-GAP-01`) |
| Filters & pagination >20 | Backend + Web DOM + Flutter widget | Seed 45 transactions across 3 accounts/plans/statuses → filter `account_id=P1&status=completed` → page 2 | `total` reflects filtered count; page 2 loads remaining rows; only P1's completed rows returned; invalid `status`/`from>to` → `422` (`ADM09-GAP-02`) |
| Query bound (no full collection stream) | Backend integration (read counter) | Seed 500 transactions → request `limit=20&offset=40` | Reads bounded to O(limit) + count aggregation, **not** 500 full docs sorted in Python (`ADM09-GAP-03`) |
| Failure reason & ID copy in UI | Web DOM + Flutter widget | Tap failed transaction row → copy `order_id`, `payment_id`, `account_id` | `error_message` visible; clipboard contains full untruncated IDs; tapping account navigates to correct 360° view (`ADM09-GAP-05`) |
| Time-series parity | Backend + chart widget | Seed payments across 7 days & 2 plans → `GET /payments/timeseries?granularity=day` | Sum of daily `net_paise` buckets equals report `net_revenue_paise`; per-plan totals match (`ADM09-GAP-04`) |
| RBAC & Light Lavender | Backend security + golden | Parent/Student calls `/payments/report`; render at `360×800` & `1440×900` | Non-admin → `403`; exact `₹999.00`/`₹849.19` formatting; responsive Light Lavender UI (`ADM09-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM09-GAP-01` (P1 — Misleading "Pending Revenue", unrecorded refunds, and Dashboard ↔ Report revenue mismatch):**
   - **Evidence:** `superadmin_router.py:1230-1233` sums **all** `pending` transactions (including abandoned/repeated checkouts — `PAR15-GAP-03`) into `total_pending_inr`, displayed as `Pending: ₹…` (`SuperAdminSubscriptions.tsx:131`). Grep across `Backend/routers/` confirms **nothing** ever writes `status="refunded"` (`/webhook` ignores refunds at `payment_router.py:909`, `STU18-GAP-07`), and no `refunded`/`net` totals exist. `/overview` (`:753, 819`) computes revenue from active `subscriptions` instead of `transactions` (`ADM02-GAP-03`).
   - **Affected files:** `Backend/routers/{superadmin_router,payment_router}.py`, `Backend/services/payment_service.py`, `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Handle refund/failure webhooks, expose gross/refunded/net + 24h pending in integer paise, and unify `/overview` with `transactions`.

2. **`ADM09-GAP-02` (P1 — No filters, date ranges, per-parent lookup, or pagination beyond 20 in Web UI):**
   - **Evidence:** `/payments/report` (`superadmin_router.py:1214-1217`) accepts only `limit`/`offset` and omits a `total` page key (`:1251-1260`). `SuperAdminSubscriptions.tsx:31` hardcodes `limit=20` with no `offset` state, pager, or filters — transactions older than the latest 20 are unreachable.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Add server-side filters + `total` and wire filter controls + pagination in Web & Flutter.

3. **`ADM09-GAP-03` (P1 — Full-collection in-memory stream and string sort on every request):**
   - **Evidence:** `superadmin_router.py:1222` streams the entire `transactions` collection and `:1234` sorts by `str(created_at)` in Python on every call (also vulnerable to mixed ISO/Timestamp ordering, `PAR15-GAP-04`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `firestore.indexes.json`.
   - **Required fix:** Push filters/sort/pagination into Firestore queries with composite indexes and `count()` aggregation.

4. **`ADM09-GAP-04` (P2 — No revenue time-series, per-plan breakdown, AOV, conversion rate, or CSV export):**
   - **Evidence:** `superadmin_router.py:1251-1260` returns only 4 status counts, 2 totals, and a page of rows — no trend buckets, plan split, paying-account count, or export endpoint exists for charts/accounting.
   - **Affected files:** `Backend/routers/superadmin_router.py`, Web & Flutter payments UI.
   - **Required fix:** Add `/payments/timeseries` (and optional audited CSV export) per Step 3.

5. **`ADM09-GAP-05` (P2 — Ledger omits failure reasons & `payment_id`, truncates account IDs, mislabels `refunded`, and couples page loads):**
   - **Evidence:** `superadmin_router.py:1235-1247` omits `error_message` and returns float `amount_inr`. `SuperAdminSubscriptions.tsx:28-32` couples the report in a 3-way `Promise.all`; `:326` renders `account_id.slice(0, 14)…` (not copyable/clickable); `:327` hides `payment_id`; `:328` shows raw `plan_id`; `:329` drops trailing paise zeros; `:146-150, 331-333` omits refunded KPI and colors `refunded` amber.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Include `error_message` + integer paise, decouple loader, and add detail sheet with copyable IDs, failure reason, and status pills.

6. **`ADM09-GAP-06` (P1 — Flutter Payment & Revenue Analytics missing, dark Web styling & shallow happy-path tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`), and `Android_App/pubspec.yaml` has no chart package (use `CustomPainter` or request approval). `SuperAdminSubscriptions.tsx:128-150, 308-343` uses dark `bg-slate-900` / `from-purple-900/40` / `text-white`. `test_subscriptions_all_roles.py:269-274` asserts only `>=` totals on completed purchases — no refund, pending-age, filter, or pagination tests.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Dedicated `/superadmin/payments` route:** Separate Payments & Revenue from Plan Management so each page has focused filters, deep links, and independent loading (`ADM-19`).
- **GST / invoice reporting:** If eKLAVYA issues tax invoices, add invoice number & GST fields to completed transactions before building accountant exports.
- **Partial refunds:** Model `refunded_amount` (paise) rather than only a boolean `refunded` status so Razorpay partial refunds are netted accurately.

---

## Unresolved Questions for Owner

1. **Refund handling:** Will refunds be issued manually in the Razorpay Dashboard (requiring `refund.processed` webhook handling, recommended) or do you also need an in-app **Issue Refund** admin action (calls Razorpay Refund API)?
2. **Time-series & CSV export:** Approve adding `GET /api/superadmin/payments/timeseries` and an audited `GET /api/superadmin/payments/export.csv`?
3. **Pending definition:** Show `Pending Checkouts (last 24h)` as the primary pending KPI and move older unpaid orders to `Abandoned` (recommended)?
