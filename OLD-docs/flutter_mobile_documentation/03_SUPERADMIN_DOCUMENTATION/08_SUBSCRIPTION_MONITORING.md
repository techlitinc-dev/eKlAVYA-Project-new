# ADM-08 — Subscription Monitoring

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-08` |
| **Module Name** | Subscription Monitoring (Active, Pending, Cancelled, Expired & Free Subscription Oversight) |
| **Persona** | SuperAdmin (`role: "superadmin"`) monitoring Parent & Student subscriptions |
| **Priority** | **P1** (**`Pending` and `Cancelled` subscription tabs/filters are dead categories that always return `0`** — no writer produces either effective status `ADM08-GAP-01`; **full-collection scans, missing `plan_id`/`role`/`search`/`expiring_soon` filters & unvalidated `status` param** `ADM08-GAP-02`; **no drill-down, hidden billing fields & one-click unconfirmed Revoke/Grant** `ADM08-GAP-03`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-03` (`03_USER_MANAGEMENT.md` — `grant_premium`/`revoke_premium` `ADM03-GAP-03`), `ADM-05` (`05_PARENT_MANAGEMENT.md` — status drift `ADM05-GAP-02`, unconfirmed actions `ADM05-GAP-03`), `ADM-07` (`07_SUBSCRIPTION_PLAN_MANAGEMENT.md`), `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `PAR-14`, `PAR-15` (`PAR15-GAP-03` stuck pending orders), `STU-18` (`STU18-GAP-04` cancel leaves `status="active"`) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/subscriptions` (`superadmin_router.py:1101-1163`) lists all parents & children with effective status, counts, and pagination — **but `Pending` and `Cancelled` can never be produced by `_effective_sub_status`**, streams all 3 collections with only an unvalidated `status` filter, leaves expired docs `"active"` in Firestore, and leaves `svc = SubscriptionService()` unused** (`ADM08-GAP-01`/`02`/`04`) · **Web:** `SuperAdminSubscriptions.tsx` renders status tabs, 4 KPI cards, and a 6-column table with Grant/Revoke — **but hardcodes `limit=200` without pager/search, lacks drill-down and amount/payment/family columns, fires one-click unconfirmed actions, and uses dark `slate-900` styling** (`ADM08-GAP-03`/`05`) · **Flutter:** **Not implemented** (`ADM08-GAP-05`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:966-1017`, `:1084-1163`), `Backend/models/payment_models.py` (`:31-37`, `:532-548`), `Backend/services/{subscription_service,payment_service}.py` (`:228-235`, `:510-561`), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx` (`:5`, `:24-55`, `:126-152`, `:222-305`), `Frontend_Website/test/subscriptions.test.mjs` (`:38-51`), `Backend/tests/test_subscriptions_all_roles.py` |

---

## B. Module Purpose

Subscription Monitoring gives SuperAdmins an accurate, actionable view of **who has access to Premium, who is about to lose it, who abandoned checkout, and whose renewal was cancelled**:

1. **True lifecycle visibility:** Accurately distinguish `active`, `expiring_soon` (≤7 days), `cancel_at_period_end` (cancelled renewal, still active), `pending_payment` (created Razorpay order, not yet captured), `expired`, and `free`.
2. **Targeted filtering & search:** Filter by status, plan, payer role (Parent vs Student), and search by name/email/UID — with server-side pagination across **all** accounts.
3. **Drill-down & safe intervention:** Open a subscriber's family/billing detail (`ADM-05`), inspect their latest transaction (`ADM-09`), and perform confirmed, audited grant/revoke actions.

**Expected outcome:** Every status tab and count on Web and Flutter reflects real backend state (never permanently `0`), matches `/users` and `/payments/report`, and lets operators act safely on expiring, pending, or cancelled subscriptions.

---

## C. Existing Application Analysis

### C.1 Why `Pending` and `Cancelled` Always Return `0` (`ADM08-GAP-01` — P1)

`_effective_sub_status(sub)` (`superadmin_router.py:1084-1098`) and the writers that feed it:

```python
def _effective_sub_status(sub):
    if not sub or sub.get("plan_id") in (None, "free"):
        return "free"
    status_val = str(sub.get("status") or "active").lower()
    if status_val == "active" and end_raw and end_dt < now:
        return "expired"
    return status_val
```

| Lifecycle Event | What Backend Actually Writes | Effective Status Returned | Tab It Appears Under |
|---|---|---|---|
| User taps `Upgrade` → Razorpay order created | `transactions/{txn}` with `status: "pending"` (`payment_service.py:228-235`); **no `subscriptions` doc written** | `"free"` (no sub doc) | **`Free`** — **`Pending` stays `0`** (`SubscriptionStatus.PENDING` at `payment_models.py:36` is never written to `subscriptions`) |
| Payment verified / webhook / reconcile | `subscriptions/{uid}` `status: "active"`, `plan_id: "premium_*"` (`subscription_service.py:279-300`) | `"active"` | `Active` |
| User cancels renewal (`POST /api/payment/cancel/{uid}`) | `auto_renew: false`, `cancel_at_period_end: true`; **`status` stays `"active"`** (`subscription_service.py:544-553`, `STU18-GAP-04`) | `"active"` until `end_date`, then `"expired"` | **`Active`** (pill shows `"active · no renew"` on Web `:275`) — **`Cancelled` stays `0`** |
| Admin revokes Premium (`revoke_premium`) | `status: "cancelled"`, **`plan_id: "free"`** (`superadmin_router.py:1004-1006`) | **`"free"`** (the `plan_id == "free"` guard at `:1085` runs first!) | **`Free`** — **`Cancelled` stays `0`** |
| Time passes `end_date` | **Firestore doc still says `status: "active"`** (no sweeper job; `SubscriptionDetails.is_active()` computes `start <= now <= end` on the fly, `payment_models.py:532-539`) | `"expired"` (computed on read only) | `Expired` (but `/users` still shows `"active"` — `ADM05-GAP-02`) |

**Conclusion:** Both `Pending` and `Cancelled` status tabs and KPI counters (`SuperAdminSubscriptions.tsx:139-143, 229-239`) are **structurally unreachable** in the current backend.

### C.2 Backend Query, Sort & Filter Analysis (`GET /api/superadmin/subscriptions`, `:1101-1163`)

- **Full-collection scans (`ADM08-GAP-02`):** Instantiates `svc = SubscriptionService()` (`:1111` — **unused dead variable**) and streams **all** `parents`, `children`, and `subscriptions` into dicts (`:1112-1114`) on every request.
- **Row shape:** Iterates every parent (`account_role: "parent"`, `:1117-1134`) and every child (`account_role: "student"`, `parent_id`, `:1135-1153`), emitting `account_id`, `name`, `email`, `plan_id`, `plan_name`, `status`, `stored_status`, `start_date`, `end_date`, `auto_renew`, `cancel_at_period_end`, `amount_paid`, `payment_id`.
- **Counts (`:1155-1157`):** Tallies `active`, `expired`, `pending`, `cancelled`, `free` across **all** accounts before filtering (correct for tab badges, but `pending`/`cancelled` always `0`).
- **Filtering (`:1158-1159`):** `if status: rows = [r for r in rows if r["status"] == status.lower()]` — **unvalidated `str`** (`?status=bogus` returns `200 { items: [], total: 0 }` instead of `422`). No `plan_id`, `account_role`, `search`, or `expiring_within_days` filter.
- **Sorting (`:1160-1161`):** `rows.sort(key=lambda r: (rank.get(r["status"], 5), str(r.get("end_date") or "")), reverse=False)` with `rank = {"active": 0, "pending": 1, "cancelled": 2, "expired": 3, "free": 4}`.
  - Within `active`, sorts `end_date` ascending (**soonest-expiring first** — useful), but `str(end_date)` mixes ISO strings and native Timestamps if legacy docs exist (`PAR15-GAP-04`), and `free` rows all share `""` (arbitrary order).
- **Pagination:** `_page(rows, limit, offset)` (`:1162`) with `total = len(filtered_rows)`, plus `total_accounts = len(parents) + len(children)`.

### C.3 Web Monitoring UI (`SuperAdminSubscriptions.tsx`)

- **Status tabs (`:5`, `:228-240`):** `all`, `active`, `pending`, `cancelled`, `expired`, `free` — `Pending (0)` and `Cancelled (0)` permanently.
- **KPI cards (`:126-152`):** `Collected Revenue` (+ Pending ₹), `Active Subscriptions` (of `total_accounts`), `Pending / Expired / Cancelled` (+ Free count), `Payments (Done / Pend / Fail)` (+ total transactions). Coupled in one `Promise.all` (`:28-32`) — if `/plans/manage` fails, subscription monitoring also fails (`PAR15-GAP-05` pattern).
- **Subscriptions table (`:242-305`):**
  - Columns: `Account` (plain text `name` + `email || account_id`), `Role`, `Plan` (`plan_name`), `Status` (`"active · no renew"` when `cancel_at_period_end && active`), `Expiry` (`fmtDate(end_date)`), `Actions` (`Grant Premium`, `Revoke` if `status !== 'free'`).
  - **No drill-down:** Account name is not clickable — cannot open Parent 360° (`ADM-05`), Student 360° (`ADM-04`), or the subscriber's transactions (`ADM-09`).
  - **Hidden fields:** `amount_paid`, `payment_id`, `start_date`, `auto_renew`, and student `parent_id` are returned by the API but never displayed.
  - **One-click unconfirmed `Grant Premium` / `Revoke`** (`:280-295` → `runAction:81-98`) — `ADM05-GAP-03`.
  - **200-row hard cap & no search:** `:29` passes `limit=200` with no `offset`/pager and no search box (`ADM05-GAP-04`).
  - **Dark `min-w-[760px]` table & cards** (`:128-150`, `:223-308`).

### C.4 Flutter Subscription Monitoring

**Not implemented** (`ADM08-GAP-05`). No admin subscription screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Lifecycle Status Tabs & Counts | View counts & lists for Active, Expiring Soon, Cancel-at-Period-End, Pending Payment, Expired, Free | Tap status tab | Every tab reflects real backend state with accurate counts | Web: **Broken for Pending & Cancelled (P1)** · Flutter: Not implemented | `GET /api/superadmin/subscriptions` (+ `transactions` for pending orders) | SuperAdmin JWT | `Pending` & `Cancelled` always `0` (`ADM08-GAP-01`); status drift with `/users` (`ADM05-GAP-02`) |
| Search & Multi-Filter | Filter by plan, role, status, expiring-soon & search text | Type query / select filters | Server-side filtered, paginated results | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /subscriptions?status=&plan_id=&account_role=&search=&expiring_days=` (params missing) | SuperAdmin JWT | Only unvalidated `status` filter (`ADM08-GAP-02`); no search/plan/role filter or pager beyond 200 (`ADM08-GAP-05`) |
| Subscriber Detail Drill-Down | Open subscriber's family profile, entitlement source & payment history | Click account name / row | Navigates to Parent 360° (`ADM-05`) or Student 360° (`ADM-04`) | **Not implemented** (P1) | Existing admin endpoints (once SuperAdmin read bypass added `ADM05-GAP-01`) | SuperAdmin JWT | Plain-text cells (`ADM08-GAP-03`) |
| Renewal & Expiry Risk Monitoring | Identify subscriptions expiring ≤7 days or cancelled at period end | Filter `Expiring Soon` / `Cancelling` | Sorted soonest-expiring first; optional reminder trigger | **Not implemented** (P2) | `end_date` range query + scheduled sweeper | SuperAdmin JWT | No sweeper persists `expired` (`ADM08-GAP-04`); no expiring-soon filter |
| Manual Grant / Revoke from Monitor | Support intervention on a subscription row | Click `Grant` / `Revoke` → confirm | Validated target, plan choice on grant, typed-ID confirm on revoke, audit + history | Web: **Unsafe one-click (P1)** · Flutter: Not implemented | `POST /api/superadmin/users/action` | SuperAdmin JWT | No confirmation (`ADM05-GAP-03`); hardcoded ₹7,999/`auto_renew:true` grant (`ADM03-GAP-03`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminSubscriptionMonitoringPage` (Web `/superadmin/subscriptions` monitoring section · Flutter `/superadmin/subscriptions`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminSubscriptionMonitoringPage` (section of Web `SuperAdminSubscriptions.tsx`; new Flutter `features/superadmin/presentation/pages/admin_subscription_monitoring_page.dart`) |
| **2. Screen purpose** | Monitor subscription lifecycle states accurately, find subscribers, and act safely on renewals, pending payments, and revocations |
| **3. Entry point** | SuperAdmin shell → `Subscriptions & Plans` → `Registered Accounts & Subscriptions`; deep link `/superadmin/subscriptions?status=active&plan_id=premium_yearly` |
| **4. Navigation destination** | Account tap → `AdminParentDetailPage` (`/superadmin/parents/:id`, `ADM-05`) or `AdminStudentDetailPage` (`/superadmin/students/:id`, `ADM-04`); `Payment` chip → filtered transaction (`ADM-09`); `Plans` tab → `AdminSubscriptionPlansPage` (`ADM-07`) |
| **5. UI layout** | Light Lavender `GlassBackground`. KPI strip (4 `GlassCard`s: `Collected Revenue`, `Active Premium`, `Expiring ≤7d / Cancelling`, `Pending Payments` — sourced from reconciled subscriptions + transactions). Filter bar: status tabs with live counts (`All`, `Active`, `Expiring ≤7d`, `Cancelling`, `Pending Payment`, `Expired`, `Free`), `Plan` dropdown, `Role` dropdown (`All`/`Parent`/`Student`), debounced search, `Refresh`. Paginated table (`≥768dp`) / cards (`<768dp`) |
| **6. Header and app bar** | Title `Subscription Monitoring`, subtitle *"Track active, expiring, pending, and cancelled subscriptions across parents and students"* |
| **7. Buttons and actions** | Status tabs; `Refresh`; row `View` → detail; `Grant Premium` → plan/reason dialog; `Revoke` → typed-ID `ConfirmDialog`; (optional, if approved) `Send Renewal Reminder` on expiring rows |
| **8. Forms and input fields** | Search (`name`, `email`, `account_id`, `payment_id`), `plan_id` select, `account_role` select, status tabs, page-size selector (25/50/100) |
| **9. Validation rules** | Status/plan/role params validated server-side (`422` on invalid enum); `Revoke` disabled on `free` rows; `Revoke` requires typed `account_id`; `Pending Payment` rows show `order_id` and link to `Reconcile` status (`PAR-15`) rather than `Revoke` |
| **10. Loading state** | Skeleton KPI cards + table rows on first load; keep rows visible with linear progress on filter/page change |
| **11. Empty state** | *"No {status} subscriptions match these filters"* + `Clear filters`; genuine `Pending Payment = 0` only when no pending Razorpay orders exist |
| **12. Error state** | Independent section errors: if `/payments/report` fails, subscription table still renders (`ADM08-GAP-03`); `401` → `/superadmin/login`; `403` → permission denied |
| **13. Success state** | Real counts; confirmed action → `SnackBar` + refreshed row & tab counts |
| **14. Responsive behaviour** | Phone: horizontal scrollable status chips, filter bottom sheet, stacked subscription cards (`name`, plan pill, status pill, expiry, actions); Tablet/Desktop: full table |
| **15. Accessibility requirements** | Status tabs use `role="tablist"` / `aria-selected`; status pills include text; dialogs focus-trapped with Escape |
| **16. API calls triggered** | `GET /api/superadmin/subscriptions?status=&plan_id=&account_role=&search=&limit=&offset=`; `GET /api/superadmin/payments/report?limit=1` (KPIs); `POST /api/superadmin/users/action` |
| **17. Data displayed** | `account_id`, `account_role`, `name`, `email`, `parent_id` (student), `plan_id`, `plan_name`, `status`, `stored_status`, `start_date`, `end_date`, `days_remaining`, `auto_renew`, `cancel_at_period_end`, `amount_paid` (paise), `payment_id`, `pending_order_id?` (for pending checkout) |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`) |

### E.2 Target Subscription Lifecycle State Resolution

```mermaid
flowchart TD
    Start[Account row: parent or child + optional subscription doc + latest pending transaction] --> HasPending{Pending Razorpay transaction<br/>created in last 24h & no active sub?}
    HasPending -- Yes --> Pend[status = pending_payment<br/>show order_id + Check/Reconcile link]
    HasPending -- No --> HasSub{subscriptions doc exists<br/>and plan_id != free?}
    HasSub -- No --> Free[status = free]
    HasSub -- Yes --> EndCheck{end_date valid & >= now?}
    EndCheck -- No / past --> Exp[status = expired<br/>sweeper also persists status=expired]
    EndCheck -- Yes --> CancelCheck{cancel_at_period_end == true<br/>or stored status == cancelled?}
    CancelCheck -- Yes --> Canc[status = cancelling<br/>Active until end_date, renewal off]
    CancelCheck -- No --> Soon{end_date <= now + 7 days?}
    Soon -- Yes --> ExpSoon[status = active + expiring_soon=true]
    Soon -- No --> Act[status = active]
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/subscriptions` | **SuperAdmin JWT** | `status?` (unvalidated `str` today: `active\|expired\|pending\|cancelled\|free`), `limit?` (1–200, def 50), `offset?` (≥0). *(Needs `plan_id?`, `account_role?`, `search?`, `expiring_days?`, validated `Literal` status)* | `200` → `{ status: true, status_counts: {active, expired, pending, cancelled, free}, total_accounts, items: [...], total, limit, offset }` | `401`, `403`, `500`; **currently `200 []` on invalid `status`** | `AdminSubscriptionMonitoringPage` | Show error + Retry; decouple from `/plans/manage` & `/payments/report` |
| `GET` | `/api/superadmin/payments/report` | **SuperAdmin JWT** | `limit?` (1–100, def 20), `offset?` (+ proposed `account_id?`) | `200` → `{ status, total_transactions, status_counts: {completed, pending, failed, refunded}, total_collected_inr, total_pending_inr, recent_transactions[], limit, offset }` | `401`, `403` | KPI cards & pending-payment reconciliation (`ADM-09`) | Section-level error + Retry |
| `POST` | `/api/superadmin/users/action` | **SuperAdmin JWT** | `{ action: "grant_premium"\|"revoke_premium", target_id, value? }` | `200` → `{ status: true, message }` | `400`, `401`, `403`, `404` (after fix) | Confirmed row actions | Keep dialog open on error |
| *(Proposed)* | `POST /api/superadmin/subscriptions/sweep-expired` (or scheduled Cloud Run/cron job) | SuperAdmin / scheduler | — | Marks `status="active"` docs past `end_date` as `"expired"` | `401`, `403` | Lifecycle hygiene (`ADM08-GAP-04`) | Requires owner approval |

### Actual JSON Schemas

**`GET /api/superadmin/subscriptions?status=active&limit=2` → `200 OK` (real shape from `superadmin_router.py:1155-1163`):**
```json
{
  "status": true,
  "status_counts": {
    "active": 9,
    "expired": 3,
    "pending": 0,
    "cancelled": 0,
    "free": 87
  },
  "total_accounts": 99,
  "items": [
    {
      "account_id": "parent_abc123",
      "account_role": "parent",
      "name": "Rajesh Sharma",
      "email": "rajesh@example.com",
      "plan_id": "premium_monthly",
      "plan_name": "Premium Monthly",
      "status": "active",
      "stored_status": "active",
      "start_date": "2026-12-10T10:00:00+00:00",
      "end_date": "2027-01-09T10:00:00+00:00",
      "auto_renew": false,
      "cancel_at_period_end": true,
      "amount_paid": 99900,
      "payment_id": "pay_MNxkZ1aB2cD3eF"
    },
    {
      "account_id": "child_xyz789",
      "account_role": "student",
      "name": "Aarav Sharma",
      "email": "aarav@example.com",
      "parent_id": "parent_abc123",
      "plan_id": "premium_yearly",
      "plan_name": "Premium Yearly (Admin Granted)",
      "status": "active",
      "stored_status": "active",
      "start_date": "2026-12-01T10:00:00+00:00",
      "end_date": "2027-12-01T10:00:00+00:00",
      "auto_renew": true,
      "cancel_at_period_end": false,
      "amount_paid": 799900,
      "payment_id": null
    }
  ],
  "total": 9,
  "limit": 2,
  "offset": 0
}
```
*(Notice: `cancel_at_period_end: true` still counts under `active`, **not** `cancelled`; admin-granted student sub shows `amount_paid: 799900`, `auto_renew: true`, `payment_id: null` — `ADM03-GAP-03`; `pending` and `cancelled` counts are always `0` — `ADM08-GAP-01`.)*

---

## G. Database Documentation

| Collection | Fields Read / Written | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `parents` | `parent_id`, `name`, `email` | Full `.stream()` (`:1112`) | Query-level pagination + search; avoid streaming all docs for counts |
| `children` | `child_id`, `parent_id`, `name`, `username`, `email` | Full `.stream()` (`:1113`) | Query-level pagination; index on `parent_id` |
| `subscriptions` | `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `auto_renew`, `cancel_at_period_end`, `amount_paid`, `payment_id`, `payer_role` | Full `.stream()` (`:1114`); written by activation, cancel, admin grant/revoke | **Persist `expired` via scheduled sweeper** (`ADM08-GAP-04`); distinguish `cancelling` (`cancel_at_period_end=true`) from `cancelled` (revoked); composite indexes `(status ASC, end_date ASC)`, `(plan_id ASC, end_date ASC)`; stop writing `amount_paid: 799900`/`auto_renew: true` on grants (`ADM03-GAP-03`) |
| `transactions` | `parent_id`, `order_id`, `plan_id`, `status` (`pending`/`completed`/`failed`/`refunded`), `created_at` | **Not joined** by `/subscriptions` today | Join latest `pending` transaction (created ≤24h ago) to populate true **`pending_payment`** rows (`ADM08-GAP-01`); index `(parent_id ASC, status ASC, created_at DESC)` |
| `plan_overrides` | `is_active`, `price`, `discount_percentage` | Read by `/plans/manage` | Decouple `/subscriptions` load from `/plans/manage` on Web (`ADM08-GAP-03`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_subscription_dtos.dart`):**
   - `SubscriptionStatusFilter` enum: `all`, `active`, `expiringSoon`, `cancelling`, `pendingPayment`, `expired`, `free`.
   - `AdminSubscriptionRowDto` (`accountId`, `accountRole`, `name`, `email`, `parentId`, `planId`, `planName`, `status`, `storedStatus`, `startDate`, `endDate`, `daysRemaining`, `autoRenew`, `cancelAtPeriodEnd`, `amountPaidPaise`, `paymentId`, `pendingOrderId`).
   - `AdminSubscriptionsPageDto` (`statusCounts`, `totalAccounts`, `items`, `total`, `limit`, `offset`).
2. **Repository & Controller:**
   - `SuperAdminRepository.getSubscriptions({status, planId, accountRole, search, expiringDays, limit, offset})`, `getPaymentsReport({limit: 1})`, `executeUserAction(...)`.
   - `AdminSubscriptionMonitoringController` (autoDispose): holds filters, `offset`, `limit`, page data, and **independent** KPI error state so a payments-report failure never blanks the table.
   - Action methods require explicit confirmation tokens (`confirmRevoke(accountId, typedText)`; `confirmGrant(accountId, planId, reason)`).
3. **UI (`admin_subscription_monitoring_page.dart`):**
   - Responsive Light Lavender layout: 4 KPI `GlassCard`s, scrollable status `ChoiceChip`s with real counts, filter bar/sheet, paginated table (`≥768dp`) / cards (`<768dp`).
   - Tapping a row navigates to `/superadmin/parents/{id}` or `/superadmin/students/{id}`.
   - `Pending Payment` rows show `order_id` and a `Check Status` action (`POST /api/payment/reconcile/{order_id}` — **note:** `/reconcile` currently allows only the payer self (`_resolve_payer_scope`, `payment_router.py:932`), so admin reconciliation requires a separate SuperAdmin endpoint or viewing status read-only — do not call payer `/reconcile` with an admin token!).
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Make `Pending` and `Cancelled`/`Cancelling` real (`ADM08-GAP-01`): derive `pending_payment` from recent `transactions.status=="pending"`, treat `cancel_at_period_end==true` as `cancelling`, and ensure `revoke_premium` writes a distinguishable revoked state (or include revoked history in `Cancelled`).
   - Validate `status` with `Literal`/`Enum` (`422` on invalid); add `plan_id`, `account_role`, `search`, `expiring_days` filters + Firestore indexes; remove unused `svc` (`ADM08-GAP-02`).
   - Add a scheduled expiry sweeper (or persist `expired` on read/write) so Firestore `status` stays consistent with `/users` (`ADM08-GAP-04`).
   - Fix grant/revoke accounting & confirmation (`ADM03-GAP-03`, `ADM05-GAP-03`).
5. **Web fixes (`SuperAdminSubscriptions.tsx`):**
   - Split the monitoring table into its own component with search, plan/role filters, and `Previous`/`Next` pagination (`ADM08-GAP-05`).
   - Link account names to Parent/Student 360°; display `amount_paid` (₹), `payment_id`, and family link; separate `Pending Payment` and `Cancelling` tabs once backend supports them (`ADM08-GAP-01`/`03`).
   - Decouple `Promise.all` (`:28-32`) into independent loaders; add typed-ID Revoke & Grant confirmation dialogs (`ADM05-GAP-03`); Light Lavender re-theme.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Make lifecycle statuses truthful (`ADM08-GAP-01`, `ADM03-GAP-03`):** Populate `pending_payment` from recent `transactions(status=pending)`; classify `cancel_at_period_end=true` as `cancelling`; record admin revocations distinctly from `free` defaults; fix `grant_premium` (`amount_paid: 0`, `auto_renew: false`, history) | `Pending` and `Cancelling`/`Cancelled` tabs & counts reflect real users | `PAR-19` Wave 0 Step 0.7 coordination |
| **2** | **Add validated filters, search & expiry sweeper (`ADM08-GAP-02`, `ADM08-GAP-04`):** Validate `status` enum (`422`); add `plan_id`, `account_role`, `search`, `expiring_days` + indexes; remove unused `svc`; add scheduled sweeper persisting `status="expired"` past `end_date` | Fast, query-level filtering & consistent stored status across `/users` and `/subscriptions` | Step 1; test index deployment |
| **3** | **Fix Web monitoring table (`ADM08-GAP-03`–`05`):** Independent section loaders, search + filters + pager, clickable account links to Parent/Student 360°, amount/payment columns, typed-ID Revoke & Grant dialogs, Light Lavender theme | Safe, navigable, accurate Web Subscription Monitoring | Steps 1–2 |
| **4** | **Build Flutter Subscription Monitoring:** DTOs, repository, fault-isolated controller, responsive monitoring UI, safe action dialogs, and RBAC/widget tests | Full Subscription Monitoring on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–3 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Pending payment visibility | Backend integration + UI widget | Parent creates Razorpay order (no capture) → admin opens `Pending Payment` tab | Row appears with `status="pending_payment"`, `order_id`, plan & amount; `pending` count == 1 (not `0`/`Free`) (`ADM08-GAP-01`) |
| Cancelling vs revoked vs free | Backend integration | (a) User cancels renewal (`cancel_at_period_end=true`); (b) Admin revokes another sub; (c) Free user | (a) Appears under `Cancelling` with access until `end_date`; (b) Appears under `Cancelled`/`Revoked` (not silently lost in `Free`); (c) `Free` (`ADM08-GAP-01`) |
| Filter & search validation | Backend API | `GET /subscriptions?status=bogus`; `?plan_id=premium_yearly&account_role=parent&search=rajesh&expiring_days=7` | `status=bogus` → `422`; combined filters return only matching parents on `premium_yearly` expiring ≤7d (`ADM08-GAP-02`) |
| Expiry sweeper & `/users` parity | Backend integration | Seed sub with `end_date = yesterday`, `status="active"` → run sweeper → read `/subscriptions` & `/users` | Firestore doc updated to `"expired"`; both endpoints report `"expired"` (`ADM08-GAP-04`, `ADM05-GAP-02`) |
| Safe actions from monitor | Web DOM + Flutter widget | Click `Revoke` → cancel / wrong ID / exact ID; simulate `/payments/report` `500` | Zero mutation until exact typed confirm; table still loads when payments KPI fails (`ADM08-GAP-03`/`05`) |
| Drill-down navigation | Web + Flutter widget | Tap student row (`parent_id=P1`) → Student 360° → tap `parent_id` | Navigates to correct student then parent; back restores tab/filter/page (`ADM08-GAP-03`) |
| Scale, RBAC & Light Lavender | Backend + golden | Seed 250 accounts → page 3; Parent JWT calls `/subscriptions`; `360×800` & `1440×900` | All 250 reachable via pager (no 200 cap); Parent → `403`; responsive Light Lavender UI (`ADM08-GAP-05`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM08-GAP-01` (P1 — `Pending` and `Cancelled` subscription tabs/filters are dead categories that always return `0`):**
   - **Evidence:** `SubscriptionStatus.PENDING` (`payment_models.py:36`) is never written to `subscriptions` — order creation writes only `transactions.status="pending"` (`payment_service.py:228-235`), so `_effective_sub_status({})` returns `"free"` (`superadmin_router.py:1085`). `cancel_subscription` (`subscription_service.py:544-553`) leaves `status="active"` (`STU18-GAP-04`). `revoke_premium` (`superadmin_router.py:1004-1006`) writes `status="cancelled"` with `plan_id="free"`, which `_effective_sub_status` maps to `"free"` first (`:1085`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{payment_service,subscription_service}.py`.
   - **Required fix:** Join recent pending `transactions` for `pending_payment`, classify `cancel_at_period_end` as `cancelling`, and record revocations distinctly.

2. **`ADM08-GAP-02` (P1 — Full-collection scans, missing filters, unvalidated `status` param & dead service variable):**
   - **Evidence:** `superadmin_router.py:1111-1114` instantiates unused `svc = SubscriptionService()` and streams all `parents`, `children`, `subscriptions`. `:1158-1159` accepts any `status` string (`?status=bogus` → `200 []`), with no `plan_id`, `account_role`, `search`, or `expiring_days` filters. Sort (`:1160-1161`) uses `str(end_date or "")`, which misorders mixed Timestamp/ISO legacy values.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `firestore.indexes.json`.
   - **Required fix:** Validate `status` with `Literal`/`Enum`, add plan/role/search/expiry filters + indexes, query at the DB level, and remove dead `svc`.

3. **`ADM08-GAP-03` (P1 — Monitoring table lacks drill-down & billing visibility, couples loaders, and fires one-click unconfirmed actions):**
   - **Evidence:** `SuperAdminSubscriptions.tsx:28-32` couples `/subscriptions`, `/plans/manage`, and `/payments/report` in one `Promise.all`; `:255-297` renders plain-text account cells (no Parent/Student 360° link), omits `amount_paid`, `payment_id`, and `parent_id`, and invokes `runAction` (`:81-98`) directly on click without confirmation (`ADM05-GAP-03`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Decouple loaders, link accounts to detail views, surface amount/payment/family fields, and require typed-ID Revoke / confirmed Grant dialogs.

4. **`ADM08-GAP-04` (P2 — No scheduled expiry sweeper & no expiring-soon renewal visibility):**
   - **Evidence:** `SubscriptionDetails.is_active()` (`payment_models.py:532-539`) computes expiry on the fly, so Firestore `subscriptions` docs remain `status="active"` indefinitely after `end_date`, causing `/users` (`superadmin_router.py:911`) to report `"active"` while `/subscriptions` reports `"expired"` (`ADM05-GAP-02`). No `expiring_in_days` filter or renewal-risk view exists.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/subscription_service.py` (or scheduled job).
   - **Required fix:** Add a scheduled expiry sweeper (or write-through expiry) and an `expiring_days` filter.

5. **`ADM08-GAP-05` (P1 — Flutter Subscription Monitoring missing, 200-row cap without pager/search, dark Web styling & source-only tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `SuperAdminSubscriptions.tsx:29` hardcodes `limit=200` with no `offset`/pager or search input, and uses `bg-slate-900`, `bg-slate-950`, `from-purple-900/40`, `text-white`, `min-w-[760px]` (`:128-308`). `Frontend_Website/test/subscriptions.test.mjs:38-51` only asserts `readFileSync` strings for routes/nav/endpoints — zero runtime tests for status counts or filters.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`, `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 4 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Renewal reminder action:** Add an audited `Send Renewal Reminder` admin action for `expiring_soon` / `cancelling` subscriptions once the notification/email dispatcher (`PAR-13`) is live.
- **Distinguish `cancelled_renewal` vs `revoked`:** In APIs and UI, label user-initiated renewal cancellation as **"Cancelling (active till expiry)"** and admin revocation as **"Revoked"**, keeping "Cancelled" unambiguous.
- **Orphaned transaction cleanup:** Auto-flag `pending` transactions older than 24h as `abandoned` in monitoring (after `PAR15-GAP-03` reconciliation) so `Pending Payment` reflects actionable recent checkouts.

---

## Unresolved Questions for Owner

1. **Pending tab definition:** Should `Pending Payment` show Razorpay orders created in the last 24 hours (recommended), or all-time unreconciled `pending` transactions?
2. **Terminology:** Use `Cancelling (active till expiry)` for `cancel_at_period_end=true` and `Revoked` for admin revocations (recommended), or group both under `Cancelled`?
3. **Expiry sweeper:** Approve a scheduled job (e.g. hourly Cloud Run / cron hitting an admin/scheduler endpoint) to persist `status="expired"` on past-due subscriptions?
