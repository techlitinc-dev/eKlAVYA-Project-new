# ADM-05 — Parent Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-05` |
| **Module Name** | Parent Management (Parent Directory, Family Link Inspection, Subscription & Entitlement Oversight) |
| **Persona** | SuperAdmin (`role: "superadmin"`) managing Parent (`parents/{parent_id}`) accounts and their linked children |
| **Priority** | **P1** (**SuperAdmin is locked out of all `/api/parent/*` family reads** — `_enforce_parent_ownership` & `_enforce_child_ownership` have **no SuperAdmin bypass** `ADM05-GAP-01`; **subscription status drift between `/users` and `/subscriptions`** `ADM05-GAP-02`; **one-click unconfirmed `Revoke` / `Grant Premium` in `SuperAdminSubscriptions.tsx`** `ADM05-GAP-03`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-03` (`03_USER_MANAGEMENT.md` — `grant_premium`/`revoke_premium` `ADM03-GAP-03`), `ADM-04` (`04_STUDENT_MANAGEMENT.md` — Hermes admin `401` `ADM04-GAP-05`), `ADM-08` (`08_SUBSCRIPTION_MONITORING.md`), `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `PAR-04` (`PAR04-GAP-02` Option B OTP), `PAR-14` (`PAR14-GAP-04`/`05` inheritance & `children.parent_id`) |
| **Current implementation status** | **Backend:** Parents appear in `GET /api/superadmin/users` (`superadmin_router.py:898-914`) and `GET /subscriptions` (`:1101-1163`), and can be granted/revoked via `/users/action` — **but `/users` returns raw stored `status` while `/subscriptions` computes `_effective_sub_status`**, no Parent 360° family endpoint exists, and `_enforce_parent_ownership` / `_enforce_child_ownership` (`parent_dashboard_router.py:58-88`) return **`403`** to SuperAdmin on `/api/parent/children`, `/dashboard/{cid}`, `/reports/weekly/{cid}`, `/goals/{cid}`, and `/notifications/settings`** (`ADM05-GAP-01`/`02`/`05`) · **Web:** Parent table + flat detail drawer in `SuperAdminUsers.tsx` (`:530-580`) and combined Subscriptions table in `SuperAdminSubscriptions.tsx` — **but no linked-children view, one-click unconfirmed Revoke/Grant, 200-row cap without pager/search, no per-parent payment history, and dark `slate-900` styling** (`ADM05-GAP-02`/`03`/`04`/`06`) · **Flutter:** **Not implemented** (`ADM05-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:894-914`, `:966-1017`, `:1084-1210`), `Backend/routers/parent_dashboard_router.py` (`:49-88`, `:420-460`), `Backend/middleware/testing_auth.py` (`:145-159`), `Frontend_Website/src/superadmin/pages/{SuperAdminUsers,SuperAdminSubscriptions}.tsx`, `Frontend_Website/src/superadmin/{api.ts,types.ts}` (`:59-112`), `Backend/tests/test_phase4_superadmin.py` |

---

## B. Module Purpose

Parent Management lets a SuperAdmin support families end-to-end — not just edit a flat user row:

1. **Find any Parent account:** Search and paginate parents by name, email, phone, or UID, with an **accurate, consistent** subscription status everywhere.
2. **Inspect the family unit (Parent 360°):** See the parent's profile, **all linked children**, each child's effective plan (`student`-owned vs `parent`-inherited vs `free`), and recent family payments.
3. **Troubleshoot linking & entitlement issues:** Diagnose missing `children.parent_id` links (`PAR14-GAP-05`), failed Option B OTP linking (`PAR04-GAP-02`), and "my child still sees Free after I paid" tickets.
4. **Perform safe billing interventions:** Grant or revoke Premium with explicit confirmation, validated targets, honest `₹0` admin-grant accounting, and full audit attribution (`ADM-03`, `ADM-08`).

**Expected outcome:** An operator can open any Parent, see their real family and billing state consistent across all admin screens, and safely resolve linking or subscription issues from Web or Flutter.

---

## C. Existing Application Analysis

### C.1 Confirmed Backend Defects

1. **SuperAdmin is locked out of all `/api/parent/*` family endpoints (`ADM05-GAP-01` — P1):**
   - `_token_uid(current_user)` (`parent_dashboard_router.py:49-55`) extracts `parent_id` or `student_id` from the token (`"superadmin_root"` on current admin JWTs due to `ADM01-GAP-03`; absent once that claim is removed).
   - `_enforce_parent_ownership(parent_id, current_user)` (`:58-71`) raises **`403 "You can only access your own account's data."`** whenever `requested_parent_id != token_uid` — **no `role == "superadmin"` bypass**.
   - `_enforce_child_ownership(child_id, current_user)` (`:74-88`) raises **`403 "You can only access your own children's data."`** whenever `children/{cid}.parent_id != token_uid` — **no SuperAdmin bypass**.
   - **Consequence:** A SuperAdmin token receives `403` on:
     - `GET /api/parent/children?parent_id={pid}` (`:445+`) — cannot list a parent's linked children.
     - `GET /api/parent/dashboard/{child_id}` (`:104`), `GET /api/parent/reports/weekly/{child_id}` (`:133`), `POST/GET/PUT /api/parent/goals/{child_id}*` (`:340, 368, 396`) — cannot inspect family progress/goals.
     - `GET /api/parent/notifications/settings?parent_id={pid}` (`:285+`) — cannot debug missing parent alerts (`PAR-13`).
   - Combined with `hermes_router.resolve_child_access` returning `401` to SuperAdmin (`ADM04-GAP-05`), admins have **no API path** to verify a family's linked children or per-child inherited entitlements.
2. **Subscription status drift between `/users` and `/subscriptions` (`ADM05-GAP-02` — P1):**
   - `/users` (`superadmin_router.py:911`) sets `"subscription_status": sub.get("status", "free")` — **raw stored status**. An expired subscription whose doc still says `status: "active"` is displayed as **`active`** in `SuperAdminUsers.tsx` (`:181, 193`).
   - `/subscriptions` (`:1126, 1145`) uses `_effective_sub_status(sub)` (`:1084-1098`), which compares `end_date < now` → **`expired`**.
   - **Additional fragility:** `_effective_sub_status` (`:1091-1097`) catches `ValueError` on `datetime.fromisoformat(str(end_raw))` and silently leaves the status `"active"` — a corrupt or native-Timestamp `end_date` fails open to active rather than surfacing a data-integrity warning.
3. **No Parent 360° / family endpoint (`ADM05-GAP-02`):**
   - No `GET /api/superadmin/parents/{parent_id}` exists. Admins cannot see linked children, per-child effective plans, `end_date`, `cancel_at_period_end`, or the parent's transaction history in one place.
   - `/payments/report` (`:1214-1260`) supports only `limit`/`offset` — **no `account_id`/`parent_id` filter**, so an admin cannot retrieve a specific parent's payment history.
4. **Admin grant/revoke defects inherited from `ADM-03` (`ADM03-GAP-03`):**
   - `/users/action` `grant_premium`/`revoke_premium` (`:975-1017`) performs no `target_id` existence check, hardcodes `amount_paid: 799900` and `auto_renew: true` on grants, and skips `subscriptions/{uid}/history`.

### C.2 Web Parent Management Defects

- **Parent table & drawer (`SuperAdminUsers.tsx:154-253`, `:530-580`):**
  - Shows `name`, `email`, `phone`, `plan_name`, `subscription_status` (raw — drift above), `created_at` (`"Invalid Date"` if empty, `:206`).
  - Row actions: `Grant` and `Revoke` (Revoke uses typed-ID `ConfirmDialog` here, `:234-245`).
  - **Detail drawer** (`:530-580`) shows only `Email`, `Phone`, `Language`, `Subscription Plan`, `Status`, `Account Created` — **no linked children, no expiry date, no `cancel_at_period_end`, no payment history, no link to Subscriptions**, and no Escape/focus-trap/backdrop close (`ADM03-GAP-07`).
- **Subscriptions screen (`SuperAdminSubscriptions.tsx`):**
  - **One-click unconfirmed `Revoke` & `Grant Premium` (`ADM05-GAP-03` — P1):** `runAction` (`:81-98`) is invoked directly from row buttons (`:280-295`) with **no `ConfirmDialog` and no typed-ID check** — a single misclick immediately downgrades a paying family or grants Premium.
  - **No search & 200-row cap (`ADM05-GAP-04` — P2):** `load()` (`:29`) hardcodes `/api/superadmin/subscriptions?limit=200` with no `offset` state or pager; there is no search input to find a parent by name/email/ID; the `min-w-[760px]` table (`:243`) forces horizontal scroll on mobile.
  - **Plan editor (`:57-79`, `:154-220`):** Calls `PUT /api/superadmin/plans/{plan_id}` (`update_plan_admin` safely rounds `int(round(price_inr * 100))` at `:1202`), but provides **no confirmation** when disabling a live plan (`is_active: false`) or changing prices, allows editing `discount_percentage` on the Free plan (`:186-194`, only price & active are disabled at `:179, 201`), and uses float `String((p.price ?? 0) / 100)` (`:39`) for paise conversion.
  - **Styling:** Dark `bg-slate-900`, `bg-slate-950`, `from-purple-900/40`, `text-white` throughout (`:107-308`, `ADM00-GAP-07`).

### C.3 Flutter Parent Management

**Not implemented** (`ADM05-GAP-06`). No admin screens, DTOs, or repositories exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Parent Directory & Search | Browse/search all parents with consistent effective plan status | Open Parents tab / Subscriptions → search | Server-paginated, searchable; `status` identical in `/users` and `/subscriptions` | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/users`, `/subscriptions` | SuperAdmin JWT | Status drift (`ADM05-GAP-02`); no search & 200-cap in Subscriptions (`ADM05-GAP-04`); N+1² (`ADM03-GAP-01`) |
| Parent 360° Family View | Inspect parent profile + all linked children + per-child effective plan | Click parent row | Shows profile, expiry, `cancel_at_period_end`, linked children, each child's entitlement source (`parent`/`student`/`free`), recent payments | **Not implemented** (P1) | Needs `GET /api/superadmin/parents/{parent_id}` + SuperAdmin bypass in `_enforce_parent_ownership`/`_enforce_child_ownership` | SuperAdmin JWT | Admin gets `403` on `/api/parent/children` & `/dashboard/{cid}` (`ADM05-GAP-01`); flat drawer only (`ADM05-GAP-02`) |
| Grant / Revoke Family Premium | Support goodwill grant or revoke | Click `Grant` / `Revoke` → explicit confirm (type parent ID to revoke) | Validated target; `₹0` grant with chosen plan & history; confirmed destructive revoke | Web: **Unsafe on Subscriptions tab (P1)** · Flutter: Not implemented | `POST /users/action` | SuperAdmin JWT | One-click unconfirmed on `SuperAdminSubscriptions.tsx` (`ADM05-GAP-03`); fake `799900`/`auto_renew:true` (`ADM03-GAP-03`) |
| Family Payment History | View Razorpay orders/transactions for a specific parent | Parent 360° → `Payments` tab | Paginated transactions filtered by `parent_id` | **Not implemented** (P2) | `GET /api/superadmin/payments/report?account_id=` (missing filter) | SuperAdmin JWT | Only global top-20 shown (`ADM05-GAP-04`) |
| Link Troubleshooting & Repair | Diagnose broken `children.parent_id` or stuck OTP links | Parent 360° → `Family Links` → repair/relink | Audited relink/unlink with student consent verification; detect missing `parent_id` | **Not implemented** (P2) | None (requires new audited admin endpoint) | SuperAdmin JWT | Blocked by `PAR04-GAP-02`, `PAR14-GAP-05`; no admin repair path (`ADM05-GAP-05`) |
| Plan Pricing & Availability | Edit plan price, discount, active flag | Subscriptions → Plan editor → Save | Confirm before disabling live plan or changing price; Free discount locked at 0 | Web: Partially implemented (P2) · Flutter: Not implemented | `GET /plans/manage`, `PUT /plans/{plan_id}` | SuperAdmin JWT | No confirm on disable/price change; Free discount editable (`ADM05-GAP-04`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminParentDetailPage` (Proposed `/superadmin/parents/:parentId`) & Parent Directory

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminParentDetailPage` (new Web & Flutter) + enhanced `AdminUserDirectoryPage` (Parents segment) & `AdminSubscriptionsPage` |
| **2. Screen purpose** | Give operators a complete, accurate view of a parent account, their linked children, inherited entitlements, and family payments |
| **3. Entry point** | Parent row click in `SuperAdminUsers` / `SuperAdminSubscriptions`; deep link from a Student's `parent_id` (`ADM-04`); support ticket reference (`ADM-18`) |
| **4. Navigation destination** | Linked child card → `AdminStudentDetailPage` (`/superadmin/students/:childId`, `ADM-04`); `Manage Subscription` → `/superadmin/subscriptions?account_id=`; `View All Transactions` → filtered payments report (`ADM-09`); `Suspend` / `Revoke Sessions` → confirm dialog (`ADM-03`) |
| **5. UI layout** | **Header `GlassCard`:** Parent name, `parent_id` (copyable), email, phone, language, joined date, account status (`Active` / `Suspended`). **Subscription `GlassCard`:** Effective status pill (consistent `_effective_sub_status`), plan name, start/expiry dates, `cancel_at_period_end` badge, `Grant Premium` / `Revoke Premium` buttons (opening `ConfirmDialog`). **Linked Children section:** Card/table of children (`name`, `child_id`, exam, effective plan + source badge `Parent Plan` / `Student's Own Plan` / `Free`, warning icon if `parent_id` missing). **Recent Family Payments table:** Last 10 transactions (`date`, `plan`, `order_id`, `amount`, `status`) |
| **6. Header and app bar** | `Parent Management` / `Parent: {name}` with back navigation preserving directory filters |
| **7. Buttons and actions** | `Refresh`; `Copy ID`; `Grant Premium` (plan & reason dialog); `Revoke Premium` (destructive typed-ID confirm); `Unlock Child Wall` / `View Child` per linked child; `Relink / Repair` (only if approved & audited) |
| **8. Forms and input fields** | Directory search (name/email/phone/UID, debounced); `GrantPremiumDialog` (`plan_id` select, reason `3–200 chars`); `ConfirmDialog` (typed `parent_id` for revoke) |
| **9. Validation rules** | Revoke requires exact `parent_id` match; Grant requires existing parent + valid active paid plan; never display raw `active` when `end_date < now` (`ADM05-GAP-02`); never expose `password_hash` |
| **10. Loading state** | Header & section skeletons on initial load; per-section retry if payments fail while profile succeeds |
| **11. Empty state** | *"No children linked to this parent yet"* + explanation of Option A / Option B linking; *"No payment transactions recorded"* for Free parents |
| **12. Error state** | `404` → *"Parent not found"*; `403` → permission error (until backend SuperAdmin bypass lands); network/500 → inline section error + Retry |
| **13. Success state** | Updated subscription card + child entitlement badges immediately after grant/revoke; audit entry recorded with verified admin email |
| **14. Responsive behaviour** | Phone: stacked header, subscription, child cards, and transaction cards; Tablet/Desktop: 2-column top cards + full tables |
| **15. Accessibility requirements** | Focus-trapped dialogs & drawers with Escape/backdrop close; copy buttons announce confirmation; status not conveyed by color alone |
| **16. API calls triggered** | `GET /api/superadmin/parents/{parent_id}` (proposed) — or `GET /api/superadmin/users` + `GET /api/parent/children?parent_id=` + `GET /api/hermes/entitlements?child_id=` (after `ADM05-GAP-01` fix) + `GET /api/superadmin/payments/report?account_id=&limit=10`; `POST /api/superadmin/users/action` |
| **17. Data displayed** | Parent profile, effective subscription, linked children & per-child entitlement source, recent transactions |
| **18. Permission requirements** | SuperAdmin JWT only; Parent/Student JWTs receive `403` |

### E.2 Parent 360° & Safe Revoke Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as Parent Management UI
    participant API as FastAPI
    participant FS as Firestore

    A->>UI: Search parent "rajesh" → open Parent 360°
    UI->>API: GET /api/superadmin/parents/{parent_id}
    Note over API,FS: [FIX ADM05-GAP-01] Allow role == "superadmin" (read-only) in<br/>_enforce_parent_ownership / _enforce_child_ownership
    Note over API,FS: [FIX ADM05-GAP-02] Use _effective_sub_status everywhere<br/>(check end_date > now; flag unparseable dates)
    API->>FS: Read parents/{pid}, children.where(parent_id==pid), subscriptions, transactions
    API-->>UI: 200 { parent, effective_subscription, children: [{..., effective_plan, source}], recent_transactions }
    UI->>UI: Render linked children & per-child source (Parent Plan / Student Plan / Free)

    A->>UI: Click "Revoke Premium"
    UI->>A: ConfirmDialog — "Type {parent_id} to downgrade {name} to Free" [FIX ADM05-GAP-03]
    A->>UI: Types exact parent_id → Confirm
    UI->>API: POST /users/action { action: "revoke_premium", target_id: parent_id }
    API->>FS: Verify parent exists (404 if not) → write Free sub + history + audit_events [FIX ADM03-GAP-03]
    API-->>UI: 200 { status: true, message }
    UI->>UI: Refresh Parent 360° — all children revert to Free (unless student-owned plan)
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/users?limit=&offset=` | **SuperAdmin JWT** | `limit` (1–200), `offset` | `200` → `Parents` with `subscription_status` (**raw today — `ADM05-GAP-02`**) | `401`, `403`, `500`/timeout | Parent Directory | Error banner + Retry |
| `GET` | `/api/superadmin/subscriptions?status=&limit=&offset=` | **SuperAdmin JWT** | `status?` (`active\|expired\|pending\|cancelled\|free`), `limit` (1–200), `offset` | `200` → `{ status: true, status_counts, total_accounts, items: [...], total, limit, offset }` (effective status) | `401`, `403` | Subscriptions table | Show error + Retry |
| `GET` | `/api/superadmin/payments/report?limit=&offset=` | **SuperAdmin JWT** | `limit` (1–100, def 20), `offset`. *(Needs `account_id?` filter)* | `200` → `{ status, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions[], limit, offset }` | `401`, `403` | Family payments (blocked from per-parent filter today) | Section-level error + Retry |
| `POST` | `/api/superadmin/users/action` | **SuperAdmin JWT** | `{ action: "grant_premium"\|"revoke_premium", target_id, value? }` | `200` → `{ status: true, message }` | `400`, `401`, `403`, `404` (after target validation fix) | Grant / Revoke dialogs | Keep dialog open on error; never fire without confirm |
| `GET` | `/api/parent/children?parent_id={pid}` | Parent self (**SuperAdmin currently `403`!**) | `parent_id` | `200` → linked children list | **`403 "You can only access your own account's data."` for SuperAdmin** (`parent_dashboard_router.py:62-70`) | Parent 360° (blocked) | **Fix `ADM05-GAP-01`** |
| `GET` | `/api/hermes/entitlements?child_id={cid}` | Student / linked Parent (**SuperAdmin currently `401`!**) | `child_id` | `200` → effective entitlements | **`401 "Unknown user"` for SuperAdmin** (`hermes_router.py:127-129`) | Per-child effective plan badge | **Fix `ADM04-GAP-05` / `ADM05-GAP-01`** |
| *(Proposed)* | `GET /api/superadmin/parents/{parent_id}` · `POST /api/superadmin/parents/{parent_id}/children/{child_id}/relink` | **SuperAdmin JWT** | — | Aggregated Parent 360° / audited relink | `401`, `403`, `404` | Parent 360° | Requires owner approval |

### Actual JSON Schemas

**`GET /api/superadmin/subscriptions` item (verified `superadmin_router.py:1119-1134`):**
```json
{
  "account_id": "parent_abc123",
  "account_role": "parent",
  "name": "Rajesh Sharma",
  "email": "rajesh@example.com",
  "plan_id": "premium_monthly",
  "plan_name": "Premium Monthly",
  "status": "active",
  "stored_status": "active",
  "start_date": "2026-12-01T10:00:00+00:00",
  "end_date": "2026-12-31T10:00:00+00:00",
  "auto_renew": false,
  "cancel_at_period_end": false,
  "amount_paid": 99900,
  "payment_id": "pay_MNxkZ1aB2cD3eF"
}
```

**Proposed `GET /api/superadmin/parents/parent_abc123` (Parent 360° — NOT IMPLEMENTED yet):**
```json
{
  "status": true,
  "parent": {
    "parent_id": "parent_abc123",
    "name": "Rajesh Sharma",
    "email": "rajesh@example.com",
    "phone": "+919876543210",
    "language": "en",
    "created_at": "2026-11-02T08:15:00+00:00",
    "disabled": false
  },
  "subscription": {
    "plan_id": "premium_monthly",
    "plan_name": "Premium Monthly",
    "status": "active",
    "end_date": "2026-12-31T10:00:00+00:00",
    "cancel_at_period_end": false,
    "payer_role": "parent"
  },
  "children": [
    {
      "child_id": "child_abc123",
      "name": "Aarav Sharma",
      "exam_type": "JEE_MAIN",
      "parent_id": "parent_abc123",
      "effective_plan": "premium",
      "entitlement_source": "parent"
    }
  ],
  "recent_transactions": [
    {
      "transaction_id": "txn_9f2c1ab84d0e4b6a",
      "order_id": "order_MNxkZ1aB2cD3eF",
      "plan_id": "premium_monthly",
      "amount": 99900,
      "status": "completed",
      "created_at": "2026-12-01T09:59:00+00:00"
    }
  ]
}
```

---

## G. Database Documentation

| Collection | Fields Used for Parent Management | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `parents` | `parent_id`, `name`, `email`, `phone`, `language`, `created_at`, `disabled?` | Streamed in `/users` & `/subscriptions` (`:898, 1112`) | Query-level pagination + `get(parent_id)`; index on `created_at DESC` |
| `children` | `child_id`, `parent_id`, `name`, `username`, `exam_type` | Streamed in `/users` & `/subscriptions`; queried by `parent_id` in `ChildService` | Index on `parent_id`; flag docs with missing `parent_id` for repair (`PAR14-GAP-05`, `ADM05-GAP-05`) |
| `subscriptions` | `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `auto_renew`, `cancel_at_period_end`, `payer_role`, `amount_paid`, `payment_id` | Streamed in `/users`, `/subscriptions`, `/overview`; `set(merge=True)` on grant/revoke | Use `_effective_sub_status` everywhere; write `subscriptions/{uid}/history` on admin grant/revoke (`ADM03-GAP-03`); composite index `(status ASC, end_date ASC)` |
| `subscriptions/{uid}/history` | Activation/cancellation snapshots | Not written by admin grant/revoke today | Write audit snapshot on every admin grant/revoke (`STU18-GAP-04`) |
| `transactions` | `parent_id` (payer uid), `order_id`, `plan_id`, `amount`, `status`, `created_at` | Full `.stream()` + Python sort in `/payments/report` (`:1222`) | Add optional `where("parent_id","==",account_id)` + `order_by("created_at", DESC)` + composite index `(parent_id ASC, created_at DESC)` (`ADM05-GAP-04`) |
| `verification_codes` | `email`, `type` (`"parent_link"` / link OTP), `used`, `created_at` | Written by `/children/link/request-otp` (`PAR04-GAP-02`) | Read-only status in link troubleshooting (never expose OTP hash) |
| `audit_events` | `actor`, `action`, `detail`, `target_id`, `timestamp` | Written on grant/revoke/plan update | Structured `target_id` + reason for all family mutations (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/parent_management_dtos.dart`):**
   - `AdminParentDto` (`parentId`, `name`, `email`, `phone`, `language`, `createdAt`, `disabled`, `subscription`), `AdminSubscriptionDto` (`planId`, `planName`, `status`, `storedStatus`, `startDate`, `endDate`, `autoRenew`, `cancelAtPeriodEnd`, `amountPaidPaise`, `paymentId`), `AdminChildSummaryDto` (`childId`, `name`, `examType`, `parentId`, `effectivePlan`, `entitlementSource`), `AdminParent360Dto`.
2. **Repository & Controllers:**
   - `SuperAdminRepository.getParents({limit, offset, search})`, `getParent360(parentId)`, `getSubscriptions({status, limit, offset})`, `getPaymentsReport({accountId, limit, offset})`, `executeUserAction(...)`, `updatePlan(...)`.
   - `AdminParentDetailController` (autoDispose family by `parentId`): loads Parent 360°, handles `grantPremium(planId, reason)` and `revokePremium(confirmText)` with typed-ID validation (`confirmText == parentId`), refreshes on success.
3. **UI Screens:**
   - `AdminParentDetailPage` (`/superadmin/parents/:parentId`) with Profile card, Subscription card, Linked Children list (with `Parent Plan` / `Student Plan` / `Free` badges and missing-`parent_id` warning), and Recent Payments table/cards.
   - Reuse `ConfirmDialog` (typed ID) for **both** `SuperAdminUsers` and `AdminSubscriptionsPage` — **never** allow one-click revoke (`ADM05-GAP-03`).
   - Plan editor with dirty-state tracking, Free discount locked at `0`, and confirmation when disabling a plan or raising/lowering price.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Add `if current_user.get("role") == "superadmin": return` (read-only) in `_enforce_parent_ownership` & `_enforce_child_ownership` (and block admin from parent write mutations unless explicitly supported) (`ADM05-GAP-01`).
   - Use `_effective_sub_status` in `/users` (`ADM05-GAP-02`) and make unparseable `end_date` explicit (`"corrupt"` / warning flag rather than silent active).
   - Add `account_id` filter to `/payments/report` (`ADM05-GAP-04`); add `GET /api/superadmin/parents/{parent_id}` (`ADM05-GAP-02`).
   - Fix `grant_premium`/`revoke_premium` target validation, `₹0` grant accounting, and history writes (`ADM03-GAP-03`).
5. **Web fixes (`SuperAdminUsers.tsx`, `SuperAdminSubscriptions.tsx`, `api.ts`):**
   - Replace flat Parent drawer with full Parent 360° view (linked children, effective plans, expiry, recent payments) (`ADM05-GAP-02`).
   - Add `ConfirmDialog` (typed `parent_id` for Revoke, plan/reason for Grant) to `SuperAdminSubscriptions.tsx:280-295` (`ADM05-GAP-03`).
   - Add search + pagination controls to Subscriptions (`limit=200` → paged) (`ADM05-GAP-04`); lock Free discount at 0; add plan-disable confirmation; guard `created_at` formatting; Light Lavender re-theme (`ADM05-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Enable read-only SuperAdmin family access (`ADM05-GAP-01`, `ADM04-GAP-05`):** Add SuperAdmin read bypass to `_enforce_parent_ownership` & `_enforce_child_ownership` and `resolve_child_access` (keeping writes Parent-only); coordinate with `ADM01-GAP-03` removal of `parent_id` from admin JWTs | Admin can read `/api/parent/children?parent_id=` and per-child entitlements without `403`/`401` | `ADM-01` Step 2; owner approval |
| **2** | **Unify subscription status & add Parent 360° (`ADM05-GAP-02`):** Use `_effective_sub_status` in `/users` (flag invalid dates explicitly); implement `GET /api/superadmin/parents/{parent_id}` aggregating profile, effective sub, linked children + sources, and recent transactions | Consistent status across all screens & single family-inspection call | Step 1; `ADM-08`/`ADM-09` |
| **3** | **Add per-parent payment filter (`ADM05-GAP-04`):** Add `account_id` query param + composite index `(parent_id, created_at DESC)` to `/api/superadmin/payments/report` | Admins can view a specific parent's full payment history | `ADM-09` |
| **4** | **Fix Web Parent & Subscriptions UI (`ADM05-GAP-02`–`06`):** Build Parent 360° drawer/page; add typed-ID Revoke & Grant confirmation to `SuperAdminSubscriptions.tsx`; add search & pagination; lock Free discount; add plan-disable confirm; Light Lavender re-theme | Safe, consistent, navigable Web Parent Management | Steps 1–3 |
| **5** | **Build Flutter Parent Management:** DTOs, repository, Parent Directory & Parent 360° screens, safe action dialogs, and RBAC/widget tests | Complete Parent Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| SuperAdmin family read vs write boundary | Backend RBAC | Admin calls `GET /api/parent/children?parent_id=P1`, `GET /api/parent/dashboard/{S1}`, `GET /api/hermes/entitlements?child_id=S1`, and `PUT /api/parent/notifications/settings` | Reads return `200` for admin; parent-owned settings writes still return `403` (`ADM05-GAP-01`) |
| Status parity across endpoints | Backend integration + UI widget | Seed sub with `status="active"` and `end_date = yesterday` | Both `/users` and `/subscriptions` report `"expired"`; Parent table & Subscriptions table show identical pill (`ADM05-GAP-02`) |
| Corrupt `end_date` handling | Backend unit | Seed sub with `end_date: "not-a-date"` or Firestore Timestamp | Surfaced as data-quality warning (not silently treated as healthy active) (`ADM05-GAP-02`) |
| Parent 360° multi-child inheritance | Backend + Web/Flutter widget | Parent `P3` (Free) with `S3a` (Free) & `S3b` (student Premium); Parent `P2` (Premium) with `S2` | P3 shows `S3a: Free`, `S3b: Premium (Student's Own Plan)`; P2 shows `S2: Premium (Parent Plan)` (`PAR14-GAP-04`) |
| Revoke confirmation enforcement | Web DOM + Flutter widget | Click `Revoke` on Subscriptions tab → dismiss dialog / type wrong ID / type exact `parent_id` | **Zero** API calls on open/dismiss/mismatch; API called only on exact typed match (`ADM05-GAP-03`) |
| Per-parent payment history | Backend + UI widget | Seed 25 transactions across 3 parents → open Parent 360° payments | Returns only that parent's transactions, newest-first, with working pagination (`ADM05-GAP-04`) |
| Grant accounting | Backend integration | Grant Premium to parent → check `/payments/report` & `/overview` | `amount_paid == 0`, `auto_renew == false`, history entry written, collected revenue unchanged (`ADM03-GAP-03`) |
| RBAC, PII & Light Lavender | Backend security + golden | Parent/Student calls `/api/superadmin/parents/{pid}`; render screens at `360×800` & `1280×800` | Non-admin → `403`; no `password_hash` in responses; responsive Light Lavender UI with zero `slate-900` cards (`ADM05-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM05-GAP-01` (P1 — SuperAdmin is locked out of all `/api/parent/*` family reads):**
   - **Evidence:** `_token_uid` (`parent_dashboard_router.py:49-55`) and `_enforce_parent_ownership` (`:58-71`) compare `requested_parent_id` against the token's `parent_id` and raise `403 "You can only access your own account's data."` on mismatch — with no SuperAdmin bypass. `_enforce_child_ownership` (`:74-88`) likewise raises `403` when `children/{cid}.parent_id != token_uid`. Thus `GET /api/parent/children`, `/dashboard/{cid}`, `/reports/weekly/{cid}`, `/goals/{cid}`, and `/notifications/settings` all reject SuperAdmin; `hermes_router.resolve_child_access` also rejects admin (`ADM04-GAP-05`).
   - **Affected files:** `Backend/routers/parent_dashboard_router.py`, `Backend/routers/hermes_router.py`.
   - **Required fix:** Add an explicit read-only `role == "superadmin"` bypass (after token verification) to the ownership helpers, keeping Parent-only writes restricted.

2. **`ADM05-GAP-02` (P1 — Subscription status drift between `/users` and `/subscriptions` & missing Parent 360°):**
   - **Evidence:** `/users` (`superadmin_router.py:911`) returns raw `sub.get("status", "free")` while `/subscriptions` (`:1126, 1145`) computes `_effective_sub_status` (`:1084-1098`). `_effective_sub_status` also swallows `ValueError` on unparseable `end_date` (`:1096-1097`), failing open to `"active"`. No `GET /api/superadmin/parents/{parent_id}` exists, and `SuperAdminUsers.tsx:530-580` shows only 6 flat fields with no children, expiry, or payments.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminUsers.tsx`.
   - **Required fix:** Use `_effective_sub_status` everywhere, flag invalid dates explicitly, and implement Parent 360°.

3. **`ADM05-GAP-03` (P1 — One-click unconfirmed `Revoke` and `Grant Premium` on `SuperAdminSubscriptions.tsx`):**
   - **Evidence:** `SuperAdminSubscriptions.tsx:81-98, 280-295` calls `/api/superadmin/users/action` directly on button click — no `ConfirmDialog` or typed-ID confirmation (unlike `SuperAdminUsers.tsx:234-245`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Reuse the typed-ID `ConfirmDialog` for Revoke and a plan/reason confirmation dialog for Grant.

4. **`ADM05-GAP-04` (P2 — No search or pagination beyond 200 in Subscriptions; no per-parent payment filter; unconfirmed plan disable):**
   - **Evidence:** `SuperAdminSubscriptions.tsx:29-31` hardcodes `limit=200` for `/subscriptions` and `limit=20` for `/payments/report` with no `offset` state, pager, or search input. `/payments/report` (`superadmin_router.py:1214-1260`) has no `account_id` filter. `savePlan` (`:57-79`) applies price changes / `is_active: false` without confirmation and leaves Free `discount_percentage` editable (`:186-194`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Add search + pager controls, `account_id` filter on `/payments/report`, Free discount lock, and plan-change confirmation.

5. **`ADM05-GAP-05` (P2 — No admin remediation path for broken family links or orphaned subscriptions):**
   - **Evidence:** Broken `children.parent_id` (`PAR14-GAP-05`), undelivered Option B link OTPs (`PAR04-GAP-02`), and orphan `subscriptions/{typo}` docs from unvalidated grants (`ADM03-GAP-03`) cannot be inspected or repaired from any admin endpoint.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/child_service.py`.
   - **Required fix:** Surface link warnings in Parent 360° and (with owner approval) add audited relink/unlink repair actions.

6. **`ADM05-GAP-06` (P1 — Flutter Parent Management missing, dark Web styling & missing parity/confirmation tests):**
   - **Evidence:** No Flutter admin code (`ADM00-GAP-01`). `SuperAdminSubscriptions.tsx:107-308` and `SuperAdminUsers.tsx:530-580` use `bg-slate-900`, `bg-slate-950`, `from-purple-900/40`, `text-white`. `test_phase4_superadmin.py` has no tests for `/users` vs `/subscriptions` status parity, SuperAdmin family reads, revoke confirmation, or per-parent payment filtering.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test matrix.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **PII minimization in admin lists:** Mask phone numbers (`+91 ••••• ••210`) in directory tables by default, revealing full PII only in the audited Parent 360° detail view.
- **Read-only default for support role:** If multiple operators are introduced (`ADM01-GAP-02`), separate `support_admin` (read-only + unlock walls/reset caps) from `billing_admin` (grants/revokes/plans) and `root_superadmin`.

---

## Unresolved Questions for Owner

1. **Parent 360° endpoint:** Approve adding `GET /api/superadmin/parents/{parent_id}` and `account_id` filtering on `/api/superadmin/payments/report`?
2. **Admin link repair:** Should SuperAdmins be able to relink/unlink a child from a parent account (with mandatory reason + audit), or should linking always require the parent's/student's OTP?
3. **PII masking:** Mask phone/email in admin list views by default and reveal in detail view only?
