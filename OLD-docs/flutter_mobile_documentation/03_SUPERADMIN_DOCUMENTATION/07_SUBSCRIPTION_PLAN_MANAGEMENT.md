# ADM-07 — Subscription Plan Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-07` |
| **Module Name** | Subscription Plan Management (Plan Catalog, Pricing & Discount Overrides, Availability Controls & Checkout Safety) |
| **Persona** | SuperAdmin (`role: "superadmin"`) managing plans consumed by Student & Parent portals |
| **Priority** | **P0/P1** (**Editing plan price/discount strands in-flight captured Razorpay payments** — verify, webhook & reconcile compare `order.amount` against the **current** plan price `ADM07-GAP-01`; **deactivating a plan strips entitlements from existing active subscribers** `ADM07-GAP-02`) · **P2** (**hardcoded price/savings copy in `subscription_plans.json` ignores overrides & misstates ₹2,889 savings** `ADM07-GAP-03`; **₹0 paid-plan checkout trap** `ADM07-GAP-04`; **no create/delete or feature/entitlement editing, no override diff/confirmation UI** `ADM07-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-05` (`05_PARENT_MANAGEMENT.md` — plan editor UI `ADM05-GAP-04`), `ADM-08` (`08_SUBSCRIPTION_MONITORING.md`), `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `PAR-14` (`14_PARENT_SUBSCRIPTION_AND_PAYMENTS.md` — `PAR14-GAP-02`/`03`), `PAR-15` (`PAR15-GAP-01`), `STU-18` (`STU18-GAP-04`/`06`/`09`) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/plans/manage` (`superadmin_router.py:1166-1174`) and `PUT /plans/{plan_id}` (`:1177-1210`) merge Firestore `plan_overrides` onto 3 JSON plans (`subscription_plans.json`), **but allow only `price`, `discount_percentage`, `is_active` on existing plan IDs — no create/delete or feature/entitlement/duration editing** (`ADM07-GAP-05`); **price/discount edits break verification/reconciliation of already-created orders** (`ADM07-GAP-01`); **`is_active=false` removes the plan from `load_entitlements()` and downgrades existing subscribers** (`ADM07-GAP-02`); **₹0 paid plans allowed** (`ADM07-GAP-04`) · **Web:** Embedded plan editor in `SuperAdminSubscriptions.tsx` (`:154-220`) — **ignores `overrides`/`updated_by` metadata, no confirmation on disable/price change, Free discount editable, hardcoded description copy unchanged, dark `slate-900/950` styling** (`ADM07-GAP-03`/`05`/`06`) · **Flutter:** **Not implemented** (`ADM07-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:1078-1081`, `:1166-1210`), `Backend/services/subscription_service.py` (`:65`, `:99-202`), `Backend/services/feature_gating_service.py` (`:60-109`), `Backend/services/payment_service.py` (`:187-202`, `:371-374`), `Backend/routers/payment_router.py` (`:107-160`, `:839-878`, `:944-955`), `Backend/models/payment_models.py` (`:160-225`), `Backend/data/subscription_plans.json` (full), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx` (`:24-79`, `:154-220`), `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx` (`:300-365`) |

---

## B. Module Purpose

Subscription Plan Management lets an authorized SuperAdmin control **what plans are offered and at what price**, without breaking payments or existing subscribers:

1. **View the effective catalog:** See base plans (`subscription_plans.json`), active Firestore overrides (`plan_overrides`), discounted prices, and availability.
2. **Adjust pricing & discounts safely:** Update `price_inr` and `discount_percentage` with exact paise math — **without invalidating Razorpay orders already created at the old price**.
3. **Control availability safely:** Enable/disable purchase of a plan for **new** orders while preserving entitlements for users who already subscribed to it.
4. **Audit every change:** Record who changed what, when, and why (`updated_by`, `updated_at`, `audit_events`).

**Expected outcome:** Operators can run pricing experiments, discounts, and plan availability toggles with **zero stranded payments**, **zero accidental loss of paid entitlements**, and transparent base-vs-override visibility on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 Catalog & Override Merge Pipeline (Verified in Source)

1. **Base catalog (`Backend/data/subscription_plans.json`):**
   - Loaded once per `SubscriptionService()` instance into `self.plans` (`subscription_service.py:118-150`).
   - Exactly **3 plan IDs**: `free` (₹0, `duration_days: 365`), `premium_monthly` (99,900 paise = ₹999, 30 days), `premium_yearly` (999,900 paise = ₹9,999, 365 days).
   - Each entry has `features[]`, `entitlements{}`, `currency`, `is_active`, and a **hardcoded `description` string** containing prices (`:61`, `:88`).
2. **Admin read (`GET /api/superadmin/plans/manage`, `superadmin_router.py:1166-1174`):**
   - Calls `svc.get_all_plans(include_inactive=True)` (`subscription_service.py:189-195`), which streams all `plan_overrides` docs (`:166-174`) and applies `_with_override` (`:176-187`: `price` int ≥0, `discount_percentage` int, `is_active` bool).
   - Returns `{ status: true, plans: [...], overrides: { plan_id: { price, discount_percentage, is_active, updated_at, updated_by } } }`.
3. **Admin update (`PUT /api/superadmin/plans/{plan_id}`, `superadmin_router.py:1177-1210`):**
   - `PlanUpdateRequest` (`:1078-1081`): `price_inr?: float (0..100000)`, `discount_percentage?: int (0..90)`, `is_active?: bool`.
   - Rejects `plan_id not in svc.plans` → `404` (`:1186`) — **only the 3 JSON plans can be edited**; **no create/delete endpoint exists**.
   - Guards `free`: cannot deactivate (`422`), cannot set `price_inr > 0` (`422`) (`:1188-1192`); requires at least one field (`422`) (`:1193`).
   - Converts `price_inr` via `int(round(request.price_inr * 100))` (`:1202` — safe rounding), writes `plan_overrides/{plan_id}` (`merge=True`) with `updated_at` & `updated_by`, logs `UPDATE_PLAN` audit, and returns the updated `SubscriptionPlan`.
   - **Does NOT allow editing:** `name`, `description`, `duration_days`, `features`, `entitlements`, or creating new plan IDs (`ADM07-GAP-05`). (Note: `CreateOrderRequest.plan_id` is a plain `str` — the 3-plan restriction comes from `subscription_plans.json` + `update_plan_admin:1186` + `feature_gating_service.py:99` fallback.)
4. **Public & checkout consumption:**
   - `GET /api/payment/plans` (`payment_router.py:131+`) → `get_all_plans(include_inactive=False)` — hides inactive plans.
   - `POST /api/payment/create-order` (`payment_service.py:188-201`) → rejects `free`, missing account, `not plan.is_active` (`400`), and `discounted_price <= 0` (`400`).
   - `FeatureGatingService` (`feature_gating_service.py:75-102`): `load_entitlements()` streams `plan_overrides` **only for `is_active`** (`:79-83`) and reads `entitlements` from the JSON file.

### C.2 Confirmed Critical Defects

1. **In-flight captured payments stranded by price/discount edits (`ADM07-GAP-01` — P0/P1):**
   - When an order is created, Razorpay locks `order.amount` (e.g. `99900`).
   - All three activation paths re-fetch the plan **at verification time** and require `order.amount == current_discounted_price`:
     - `verify_and_activate` (`payment_service.py:371-374`) → raises `PaymentServiceError` → **HTTP `500`**.
     - `/webhook` (`payment_router.py:873-877`) → **HTTP `400 "Order amount does not match plan price"`**.
     - `/reconcile/{order_id}` (`payment_router.py:951-954`) → **HTTP `400 "Order amount does not match plan price"`**.
   - **Scenario:** Parent opens checkout at ₹999 → SuperAdmin changes `premium_monthly` price to ₹1,099 or adds 10% discount → Parent completes payment at Razorpay → **money is captured, but verify, webhook, and reconcile ALL reject the order**. Premium never activates, and support cannot reconcile it without manually reverting the price!
2. **Deactivating a plan strips entitlements from existing paid subscribers (`ADM07-GAP-02` — P1):**
   - `load_entitlements()` (`feature_gating_service.py:79-84`) **excludes inactive plans** from `entitlements_map`.
   - `resolve_entitlements` (`:96-102`): when a subscriber's `subscriptions/{uid}.plan_id` is no longer in `entitlements_map`, it falls back to `("premium_yearly", "premium_monthly")` (`:99`) — granting the **wrong plan's entitlements** (e.g. deactivated Monthly falls back to Yearly, including `hermes_monthly_report: true`!) or **Free entitlements** if both paid plans are disabled — **even while `subscriptions/{uid}` is `active` and paid through `end_date`**!
3. **Hardcoded price/savings copy & unenforced marketing claims (`ADM07-GAP-03` — P2):**
   - `subscription_plans.json:61`: `"Complete access to all premium features - ₹999 per month"` — still displayed after admin changes price.
   - `subscription_plans.json:88`: `"Best value - ₹9,999 per year (Save ₹2,889 compared to monthly)"` — actual savings are `12 × 999 − 9,999 = ₹1,989` (`STU18-GAP-09`), and the string never updates with overrides.
   - `features[]` advertises `"1 diagnostic test"` (Free) / `"50 practice questions per month"` (Free) — unenforced (`PAR14-GAP-02`) — and `premium_yearly` sets `hermes_monthly_report: true` (`:82`), which has no backend report generator.
4. **₹0 paid-plan checkout trap (`ADM07-GAP-04` — P2):**
   - `PlanUpdateRequest.price_inr` allows `ge=0` (`:1079`); `update_plan_admin` blocks `price > 0` on `free` but **allows `price_inr = 0` on `premium_monthly`/`premium_yearly`**.
   - Result: Public `/plans` shows `Premium Monthly — ₹0` as active/purchasable, then `/create-order` fails with `400 "Plan premium_monthly is not purchasable online"` (`payment_service.py:200-201`).
5. **Missing override visibility & unsafe Web plan editor (`ADM07-GAP-05`, `SuperAdminSubscriptions.tsx:24-79`, `:154-220`):**
   - `load()` builds `drafts` from `plansRes.plans` and **discards `plansRes.overrides`** (`:34-44`) — operators cannot see whether a plan is using base or overridden pricing, who changed it, or when.
   - `savePlan` (`:57-79`) sends **all three fields** on every Save (even untouched ones), has **no confirmation** when disabling a live plan or changing prices, allows editing `discount_percentage` on `free` (`:186-194`), and converts paise via float `String((p.price ?? 0) / 100)` (`:39`).
   - Dark `bg-slate-900` / `bg-slate-950` / `text-white` styling (`:155-218`).

### C.3 Flutter Plan Management

**Not implemented** (`ADM07-GAP-06`). No admin plan screens or DTOs exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| View Effective Plan Catalog | Inspect base vs overridden price, discount, final paise, duration & availability | Open Plan Management | Shows base values, override badge, `updated_by`/`updated_at`, and exact discounted paise | Web: Partially implemented (P2) · Flutter: Not implemented | `GET /api/superadmin/plans/manage` | SuperAdmin JWT | `overrides` metadata ignored by Web (`ADM07-GAP-05`); hardcoded description copy (`ADM07-GAP-03`) |
| Edit Plan Price & Discount | Update INR price & discount % safely | Edit fields → review diff → confirm → Save | Exact integer paise; **grandfather in-flight orders** so verify/webhook/reconcile still succeed at order-time price | Web: **Breaks in-flight orders (P0/P1)** · Flutter: Not implemented | `PUT /api/superadmin/plans/{plan_id}` | SuperAdmin JWT | Strands pending captured payments (`ADM07-GAP-01`); ₹0 paid plan allowed (`ADM07-GAP-04`); no diff/confirm (`ADM07-GAP-05`) |
| Toggle Plan Availability | Enable/disable new purchases of a plan | Toggle `Available for purchase` → confirm | Blocks **new** orders only; **existing subscribers keep their plan's entitlements** until `end_date` | Web: **Breaks existing entitlements (P1)** · Flutter: Not implemented | `PUT /plans/{plan_id}` (`is_active`) | SuperAdmin JWT | Removes plan from `load_entitlements()` → downgrades paid users (`ADM07-GAP-02`) |
| Edit Plan Features, Entitlements & Duration | Manage marketing bullets, entitlement flags & validity days | Edit plan details | Persisted in Firestore and consumed by gating + portals | **Not implemented** (P2) | None (`PlanUpdateRequest` has only 3 fields; JSON-only features/entitlements) | SuperAdmin JWT | Requires code/JSON deploy to change features (`ADM07-GAP-05`) |
| Create / Retire Plan IDs | Add seasonal/new plans (e.g. `premium_quarterly`) | `New Plan` → configure → publish | Dynamic plan catalog | **Not implemented** (P2) | `update_plan_admin:1186` rejects unknown IDs (`404`) | SuperAdmin JWT | Only 3 hardcoded JSON IDs supported (`ADM07-GAP-05`) |
| Plan Change Audit | Track who changed pricing/availability & why | View plan history | Diff of old → new values + actor + timestamp + optional reason | Partially implemented (P2) | `audit_events` (`UPDATE_PLAN`), `plan_overrides.updated_by` | SuperAdmin JWT | Reason not captured; Web hides audit metadata (`ADM07-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminSubscriptionPlansPage` (Web `/superadmin/subscriptions` plan section · Flutter `/superadmin/plans`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminSubscriptionPlansPage` (Web plan editor in `SuperAdminSubscriptions.tsx`; new Flutter `features/superadmin/presentation/pages/admin_subscription_plans_page.dart`) |
| **2. Screen purpose** | Safely manage plan pricing, discounts, and new-purchase availability without breaking in-flight payments or active subscribers |
| **3. Entry point** | SuperAdmin shell → `Subscriptions & Plans` → `Plan Availability & Pricing` (or dedicated `Plans` tab) |
| **4. Navigation destination** | `View Active Subscribers` → `/superadmin/subscriptions?status=active&plan_id=` (`ADM-08`); `Preview Public Catalog` → opens `/api/payment/plans` / Student Subscription preview |
| **5. UI layout** | Light Lavender `GlassBackground`. Info banner: *"Price changes apply to new orders only. Existing subscribers and in-flight orders keep their original price and entitlements."* Responsive 3-card grid (stacked on phone): each plan `GlassCard` shows `name`, `plan_id`, **Effective Price** + **Base Price** (struck through if overridden), `Override` badge (`updated_by`, `updated_at`), `Discount %`, **Final Charge (`₹X.XX`)**, `Duration`, feature count, and `Available for new purchases` switch. `Edit` opens `PlanEditDialog` |
| **6. Header and app bar** | Title `Subscription Plans`, subtitle *"Manage pricing, discounts, and plan availability across Student & Parent portals"*, `Refresh` button |
| **7. Buttons and actions** | `Edit Pricing` / `Edit` per plan; `Save Changes` (disabled until dirty & valid) → opens **Change Review Dialog** listing exact old → new values and impact (*"3 pending orders exist at the old price — they will still be honored at ₹999.00"*); `Reset to Base` (deletes override doc — proposed); `Confirm & Publish` |
| **8. Forms and input fields** | `price_inr` (decimal ₹, `> 0` for paid plans, `0` fixed & disabled for Free); `discount_percentage` (int `0..90`, fixed `0` & disabled for Free); `is_active` switch (Free locked `true`); `reason` (optional/required on price or availability change, `3–200 chars`) |
| **9. Validation rules** | Paid plan `price_inr > 0` (block ₹0 trap `ADM07-GAP-04`); `discount_percentage` 0–90; warn if `final_price` drops >50% or plan is being disabled while active subscribers exist; **never** apply new price to existing `order_id`s (`ADM07-GAP-01`) |
| **10. Loading state** | 3 skeleton plan cards on load; per-card spinner during save; disable other plan edits while saving |
| **11. Empty state** | If catalog file fails to load → `ErrorState` (never fabricate plans) |
| **12. Error state** | `404` unknown plan, `422` out-of-bounds / Free modification, `401`/`403` auth errors → inline `role="alert"` with server `detail`; keep draft values on failure |
| **13. Success state** | `SnackBar` *"Plan {plan_id} updated — new orders use ₹{final}. Existing orders & subscribers unaffected."* + refreshed catalog with new `Override` badge |
| **14. Responsive behaviour** | Phone (`360×800`): single-column cards & full-screen bottom-sheet editor; Tablet/Desktop (`≥1024dp`): 3-column cards & centered review dialog |
| **15. Accessibility requirements** | Labeled number inputs with ₹ / % suffixes; switch exposes `aria-checked` & plan name; review dialog focus-trapped with Escape/Cancel |
| **16. API calls triggered** | `GET /api/superadmin/plans/manage`; `PUT /api/superadmin/plans/{plan_id}` (send **only changed fields** + `reason`); optional `DELETE /api/superadmin/plans/{plan_id}/override` (proposed); optional `GET /api/superadmin/plans/{plan_id}/impact` (pending-order/subscriber counts) |
| **17. Data displayed** | Base & effective `price` (paise → INR), `discount_percentage`, `get_discounted_price()`, `duration_days`, `is_active`, `features`, `entitlements`, `overrides[plan_id].updated_by` / `updated_at` |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); all mutations audited |

### E.2 Safe Plan Update & Grandfathered Verification Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminSubscriptionPlansPage
    participant API as FastAPI /api/superadmin
    participant FS as Firestore
    participant U as Parent (mid-checkout)

    Note over U,FS: Earlier: Parent created order_123 at ₹999.00<br/>transactions/{txn} stores plan_id + amount=99900 (pending)
    A->>UI: Edit premium_monthly price ₹999 → ₹1,099 → Save
    UI->>A: Review diff + pending-order impact → Confirm
    UI->>API: PUT /plans/premium_monthly { price_inr: 1099, reason: "..." }
    API->>FS: plan_overrides/premium_monthly { price: 109900, updated_by, updated_at }
    API->>FS: audit_events: UPDATE_PLAN { old: 99900, new: 109900 }
    API-->>UI: 200 { plan } → public /plans now shows ₹1,099 for NEW orders

    U->>API: POST /payment/verify (order_123, captured at ₹999.00)
    Note over API,FS: [FIX ADM07-GAP-01] Validate order.amount against the<br/>IMMUTABLE order-time amount stored in transactions/{txn}.amount<br/>(and order.notes.plan_id), NOT the live catalog price!
    API->>FS: Read transactions.where(order_id == order_123) → amount=99900, status=pending
    API->>API: Verify captured payment amount == 99900 == order.amount
    API->>FS: Activate Premium Monthly + mark transaction completed + history
    API-->>U: 200 Premium activated — zero stranded payment
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request Body / Query | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/plans/manage` | **SuperAdmin JWT** | — | `200` → `{ status: true, plans: SubscriptionPlan[] (incl. inactive), overrides: Record<plan_id, { price?, discount_percentage?, is_active?, updated_at, updated_by }> }` | `401`, `403`, `500` | `AdminSubscriptionPlansPage` | Show `ErrorState` + Retry; never fabricate plans |
| `PUT` | `/api/superadmin/plans/{plan_id}` | **SuperAdmin JWT** | Path `plan_id` (`free`\|`premium_monthly`\|`premium_yearly` today). Body: `{ price_inr?: float (0..100000), discount_percentage?: int (0..90), is_active?: bool }` (+ proposed `reason?: str`) | `200` → `{ status: true, plan: SubscriptionPlan }` | `401`, `403`, `404` unknown plan, `422` empty body / Free deactivated / Free `price_inr > 0` / out-of-bounds | `PlanEditDialog` | Keep dialog open; show `detail`; block ₹0 paid plans (`ADM07-GAP-04`) |
| `GET` | `/api/payment/plans` | **Public** | — | `200` → raw list of **active** `SubscriptionPlan` | `500` | Student/Parent Subscription pages | Hidden inactive plans; hardcoded description strings (`ADM07-GAP-03`) |
| `POST` | `/api/payment/create-order` | Payer self | `{ parent_id?, plan_id }` | `201` → `OrderResponse { order_id, key_id, amount, currency, receipt, status }` | `400` Free plan / inactive plan / `amount <= 0`, `403`, `422` | Checkout | Rejected if plan disabled (`payment_service.py:195-196`) |
| `POST` | `/api/payment/verify` · `/webhook` · `/reconcile/{order_id}` | Payer / HMAC / Payer | Order + payment proof | Activates subscription | **Currently `500` / `400` if admin changed plan price since order creation (`ADM07-GAP-01`)** | Checkout recovery | **Must validate against stored `transactions.amount` at order time** |
| *(Proposed)* | `POST /api/superadmin/plans` · `DELETE /api/superadmin/plans/{plan_id}/override` · `PATCH` features/entitlements | **SuperAdmin JWT** | Plan definition / reset | Dynamic catalog management | `409` duplicate ID, `422` validation | Advanced plan CMS | **NOT IMPLEMENTED** — requires owner approval |

### Actual JSON Schemas

**`GET /api/superadmin/plans/manage` → `200 OK` (real shape from `superadmin_router.py:1174` + `subscription_service.py:176-187`):**
```json
{
  "status": true,
  "plans": [
    {
      "plan_id": "premium_monthly",
      "name": "Premium Monthly",
      "price": 99900,
      "duration_days": 30,
      "features": ["Unlimited diagnostic tests", "Advanced AI analytics", "…"],
      "entitlements": {
        "hermes_chat_daily_cap": 50,
        "hermes_daily_summary": true,
        "hermes_score_prediction": true,
        "hermes_weekly_report": true,
        "hermes_monthly_report": false,
        "ai_similar_questions": true,
        "ai_rank_prediction": true
      },
      "currency": "INR",
      "is_active": true,
      "description": "Complete access to all premium features - ₹999 per month",
      "discount_percentage": 0
    }
  ],
  "overrides": {
    "premium_monthly": {
      "price": 99900,
      "discount_percentage": 10,
      "is_active": true,
      "updated_at": "2026-12-16T08:00:00+00:00",
      "updated_by": "admin@eklavya.ai"
    }
  }
}
```
*(Note: `SubscriptionPlan` also exposes `get_discounted_price()` as a method — check `payment_models.py:160-170` for whether it is serialized as a field or computed client-side; Web computes `price - Math.round(price * discount / 100)` at `SubscriptionPlansPanel.tsx:311` — `PAR14-GAP-03`.)*

**`PUT /api/superadmin/plans/premium_monthly` — Request & `200 OK`:**
```json
{ "price_inr": 1099, "discount_percentage": 10, "is_active": true }
```
```json
{
  "status": true,
  "plan": {
    "plan_id": "premium_monthly",
    "name": "Premium Monthly",
    "price": 109900,
    "discount_percentage": 10,
    "duration_days": 30,
    "is_active": true,
    "description": "Complete access to all premium features - ₹999 per month",
    "entitlements": { "hermes_chat_daily_cap": 50, "hermes_daily_summary": true, "…": "…" }
  }
}
```
*(Notice `description` still says **"₹999 per month"** while `price` is now ₹1,099 — `ADM07-GAP-03`.)*

**Error `422` (Free plan deactivation / negative price):**
```json
{ "detail": "The Free plan cannot be deactivated" }
```

---

## G. Database Documentation

| Collection / File | Fields | Read / Write Pattern | Confirmed Issues & Required Changes |
|---|---|---|---|
| `Backend/data/subscription_plans.json` (**local file**) | `plan_id`, `name`, `price`, `duration_days`, `features[]`, `entitlements{}`, `currency`, `is_active`, `description` | Loaded into `SubscriptionService.plans` on init (`:118-150`); read by `FeatureGatingService.load_entitlements()` | **Not editable at runtime** (`ADM07-GAP-05`); hardcoded prices & wrong `"Save ₹2,889"` in `description` (`ADM07-GAP-03`); Free advertises unenforced limits (`PAR14-GAP-02`) |
| `plan_overrides` | `{plan_id}` → `price` (int paise), `discount_percentage` (int), `is_active` (bool), `updated_at` (ISO), `updated_by` (str) | Streamed on every `get_all_plans` / `get_plan_by_id` / `load_entitlements` (`:166-174`); `set(merge=True)` on `PUT` (`:1207`) | Streamed repeatedly (no TTL cache); `is_active=false` strips existing subscribers' entitlements (`ADM07-GAP-02`); no `reason` field |
| `transactions` | `order_id`, `plan_id`, `amount` (paise at order creation), `status`, `parent_id` | Written `pending` on create-order; **ignored during amount validation** in verify/webhook/reconcile | **Must be the immutable source of truth for order-time expected amount** (`ADM07-GAP-01`) — store `expected_amount` & `plan_snapshot` on the order/transaction |
| `subscriptions` | `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `amount_paid` | Read by `FeatureGatingService.get_entitlements` | Existing subs snapshot `plan_name`/`amount_paid`, but entitlements resolve from live catalog (`ADM07-GAP-02`) |
| `audit_events` | `action: "UPDATE_PLAN"`, `detail`, `actor`, `timestamp` | Written on `PUT /plans/{id}` (`:1208`) | `detail` embeds Python dict string (`f"Updated plan {plan_id}: {update}"`) — store structured `old_value`/`new_value`/`reason` (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_plan_dtos.dart`):**
   - `AdminPlanDto` (`planId`, `name`, `basePricePaise`/`pricePaise`, `durationDays`, `features`, `entitlements: Map<String, dynamic>`, `currency`, `isActive`, `description`, `discountPercentage`, `overrideMeta: PlanOverrideMeta?`).
   - `PlanOverrideMeta` (`pricePaise`, `discountPercentage`, `isActive`, `updatedAt`, `updatedBy`, `isOverridden => pricePaise != null || discountPercentage != null || isActive != null`).
   - `PlanUpdateRequestDto` with `toJson()` emitting **only non-null changed fields** (`price_inr` as decimal or paise once backend accepts `price_paise`).
2. **Repository & Controller:**
   - `SuperAdminRepository.getPlansAdmin()` → parses both `plans` and `overrides`, joining `updated_by`/`updated_at` onto each plan.
   - `updatePlan(planId, {priceInr, discountPercentage, isActive, reason})`.
   - `AdminPlansController` (autoDispose): tracks per-plan drafts, dirty state, validation (`paid plan price > 0`, `0..90` discount), and a `confirmAndSave()` flow showing a diff dialog before calling `PUT`.
3. **UI (`admin_subscription_plans_page.dart`):**
   - Responsive `GlassCard` grid (`NavigationRail`/tablet 3-col, phone 1-col) showing effective vs base price, override badge, final discounted charge computed with **exact backend integer math** `pricePaise - ((pricePaise * discountPct) ~/ 100)` (`PAR14-GAP-03`), and availability switch.
   - `PlanEditSheet` + `PlanChangeReviewDialog` (old → new diff, Free plan fields locked).
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval — required before enabling edits in production):**
   - **Grandfather in-flight orders (`ADM07-GAP-01`):** In `verify_and_activate`, `/webhook`, and `/reconcile`, validate `order.amount` against the **stored `transactions.amount`** (and `order.notes.plan_id`) rather than the live `plan.get_discounted_price()`. Store `expected_amount` and `plan_snapshot` on the transaction at creation.
   - **Preserve existing subscribers on deactivation (`ADM07-GAP-02`):** `load_entitlements()` must include **all known plans** for resolving existing subscriptions' entitlements, using `is_active` **only** to gate `create-order` / public `/plans` listing.
   - **Block ₹0 paid plans (`ADM07-GAP-04`):** In `update_plan_admin`, if `plan_id != "free"` and effective `price <= 0` (or discounted price `<= 0`), raise `422` unless `is_active == false`.
   - **Dynamic copy (`ADM07-GAP-03`):** Remove hardcoded `₹999` / `₹9,999` / `Save ₹2,889` from `subscription_plans.json` descriptions (compute savings dynamically on clients).
5. **Web fixes (`SuperAdminSubscriptions.tsx`):**
   - Read `plansRes.overrides` to show `Overridden by {updated_by} at {updated_at}` & base-price comparison (`ADM07-GAP-05`).
   - Send only dirty fields; add review/confirmation dialog on price/discount/availability changes; lock Free discount at `0`; block ₹0 paid plans; use exact integer discount math; Light Lavender re-theme.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Grandfather in-flight orders (`ADM07-GAP-01` — P0/P1):** Store immutable `expected_amount` + `plan_id` on `transactions` at create-order; update `verify_and_activate`, `/webhook`, and `/reconcile` to verify `captured_payment.amount == order.amount == transaction.amount` (with fallback for legacy pending rows) instead of live catalog price | Changing plan prices never strands a captured payment | `PAR-19` Wave 0 Step 0.7 coordination; owner approval |
| **2** | **Decouple availability from existing entitlements (`ADM07-GAP-02`):** Include inactive plans in `load_entitlements()` for existing-sub resolution; enforce `is_active` only in public `/plans` & `create-order`; remove `("premium_yearly","premium_monthly")` silent fallback for unknown plan IDs (log + explicit admin alert) | Disabling a plan stops new sales without downgrading active subscribers | Step 1; `feature_gating_service.py` |
| **3** | **Harden plan validation & copy (`ADM07-GAP-03`, `ADM07-GAP-04`):** Reject `price <= 0` (or discounted `<= 0`) on active paid plans (`422`); remove hardcoded prices/savings from JSON descriptions; fix `"Save ₹2,889"` → dynamic/₹1,989 | No ₹0 checkout traps or stale price strings | Steps 1–2 |
| **4** | **Upgrade Web plan editor (`ADM07-GAP-05`, `ADM05-GAP-04`):** Display base vs override + actor/time, dirty-only updates, review/confirm dialog, Free discount lock, exact paise math, Light Lavender theme | Safe, transparent Web plan management | Steps 1–3 |
| **5** | **Build Flutter Plan Management (and optional dynamic-plan CMS if approved, `ADM07-GAP-05`):** DTOs, repository, responsive plan cards, edit sheet + diff confirmation dialog, tests | Full Plan Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| In-flight order survives price change | Backend integration + Razorpay test | Create order at ₹999 → admin sets `price_inr = 1099` (or `discount = 20`) → complete capture at ₹999 → call `/verify`, `/webhook`, and `/reconcile` | **All three** validate against order-time `99900`, activate Premium, and mark transaction `completed` — zero `400`/`500` price-mismatch rejections (`ADM07-GAP-01`) |
| Deactivate plan preserves active subscribers | Backend integration | Activate `premium_monthly` for Parent P1 → admin sets `is_active=false` → check `/api/payment/plans`, `/create-order`, and `/api/hermes/entitlements?child_id=S1` | Hidden from public `/plans`; new `/create-order` → `400`; **S1 keeps `premium_monthly` entitlements** (`source: "parent"`) until `end_date` (`ADM07-GAP-02`) |
| No silent cross-plan fallback | Backend unit | Deactivate `premium_monthly` while `premium_yearly` active; subscriber on `premium_monthly` checks entitlements | Receives `premium_monthly` entitlements (e.g. `hermes_monthly_report: false`), **not** `premium_yearly`'s (`ADM07-GAP-02`) |
| ₹0 paid-plan guard | Backend API + Web/Flutter widget | `PUT /plans/premium_monthly { price_inr: 0 }` (active) or 100% effective zero price | `422 Unprocessable Entity` (`ADM07-GAP-04`) |
| Override metadata & dirty-only save | Web DOM + Flutter widget | Override `premium_yearly` discount to 15% → reopen Plan Management → edit only `is_active` | UI shows `Overridden by admin@…` & base ₹9,999; `PUT` body contains **only** `is_active`; Free discount disabled (`ADM07-GAP-05`) |
| Dynamic copy accuracy | Widget test | Override monthly price to ₹1,499 & yearly to ₹12,999 | Cards show computed final prices & dynamic savings (`12 × 1499 − 12999 = ₹4,989`), never `"Save ₹2,889"` (`ADM07-GAP-03`) |
| Exact discount parity | Unit test (paise edge cases) | `price=99904`, `discount=15%` | Web, Flutter, and backend all compute **`84,919` paise** (`PAR14-GAP-03`) |
| RBAC & Light Lavender | Backend security + golden | Parent/Student calls `/plans/manage` or `PUT /plans/{id}`; render at `360×800` & `1440×900` | `403` for non-admins; responsive Light Lavender cards (`ADM07-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM07-GAP-01` (P0/P1 — Editing plan price or discount strands in-flight captured Razorpay payments):**
   - **Evidence:** `verify_and_activate` (`payment_service.py:371-374`), `/webhook` (`payment_router.py:873-877`), and `/reconcile/{order_id}` (`payment_router.py:951-954`) all fetch `get_plan_by_id(plan_id)` and reject `order.amount != current_discounted_price`. Changing `price` or `discount_percentage` via `PUT /plans/{id}` (`superadmin_router.py:1201-1204`) while an order is pending causes verification (`500`), webhook (`400`), and reconcile (`400`) to fail after money is captured.
   - **Affected files:** `Backend/services/payment_service.py`, `Backend/routers/{payment_router,superadmin_router}.py`.
   - **Required fix:** Validate captured payments against the immutable order-time `transactions.amount` / `expected_amount` and `order.notes.plan_id`, never the live catalog price.

2. **`ADM07-GAP-02` (P1 — Deactivating a plan strips entitlements from existing active subscribers & falls back to the wrong plan):**
   - **Evidence:** `load_entitlements()` (`feature_gating_service.py:79-84`) omits plans with `is_active == false` from `entitlements_map`. `resolve_entitlements` (`:96-102`) then misses the subscriber's `plan_id` and falls back to `("premium_yearly", "premium_monthly")` or Free — changing or removing paid entitlements before `end_date`.
   - **Affected files:** `Backend/services/feature_gating_service.py`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Keep all catalog plans in the entitlement resolver; apply `is_active` only to new purchases (`/plans` & `create-order`).

3. **`ADM07-GAP-03` (P2 — Hardcoded price/savings strings in `subscription_plans.json` contradict live overrides & misstate savings):**
   - **Evidence:** `subscription_plans.json:61` hardcodes `"₹999 per month"` and `:88` hardcodes `"₹9,999 per year (Save ₹2,889 compared to monthly)"` (actual `₹1,989`, `STU18-GAP-09`). `PUT /plans/{id}` updates only numeric fields (`superadmin_router.py:1201-1206`), leaving stale price copy in `GET /api/payment/plans` and both portals (`PAR14-GAP-02`/`03`).
   - **Affected files:** `Backend/data/subscription_plans.json`, `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx`, Flutter `SubscriptionPage`.
   - **Required fix:** Use neutral descriptions and compute price/savings dynamically from integer paise.

4. **`ADM07-GAP-04` (P2 — ₹0 paid plans allowed, creating a broken checkout trap):**
   - **Evidence:** `PlanUpdateRequest.price_inr` allows `ge=0` (`superadmin_router.py:1079`), and `update_plan_admin` (`:1188-1192`) validates only the `free` plan. Setting a paid plan to ₹0 leaves it visible on `/plans` with an Upgrade button, then `create_payment_order` rejects it with `400 "Plan ... is not purchasable online"` (`payment_service.py:200-201`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Enforce `price > 0` (and discounted price `> 0`) for active paid plans (`422`).

5. **`ADM07-GAP-05` (P2 — No plan creation/deletion or feature/entitlement/duration editing; Web ignores override metadata & lacks change confirmation):**
   - **Evidence:** `update_plan_admin` (`superadmin_router.py:1186`) rejects any `plan_id not in svc.plans` (`404`); `PlanUpdateRequest` (`:1078-1081`) exposes only `price_inr`, `discount_percentage`, `is_active`; `FeatureGatingService` reads `entitlements` only from JSON (`feature_gating_service.py:84`). Web `SuperAdminSubscriptions.tsx:34-44` discards `plansRes.overrides`, sends all fields on every Save (`:64-71`), has no confirmation on disable/price change, and leaves Free `discount_percentage` editable (`:186-194`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/subscription_service.py`, `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`.
   - **Required fix:** Surface base-vs-override metadata + review dialog + dirty-only updates now; add dynamic plan CRUD / feature editing only if approved.

6. **`ADM07-GAP-06` (P1 — Flutter Plan Management missing, dark Web plan editor & missing payment-impact tests):**
   - **Evidence:** No Flutter admin plan UI (`ADM00-GAP-01`). `SuperAdminSubscriptions.tsx:155-218` uses `bg-slate-900`, `bg-slate-950`, `text-white`. Existing tests (`test_phase4_superadmin.py:118-173`, `test_subscriptions_all_roles.py`) verify persistence/bounds/RBAC but never test in-flight order price changes or deactivation with active subscribers (`ADM00-GAP-08`).
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/SuperAdminSubscriptions.tsx`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Scheduled price changes:** Support `effective_from` timestamps on `plan_overrides` so price changes go live at a known time with advance notice, rather than instant in-place mutation.
- **Coupon / promo codes vs catalog discounts:** Keep `discount_percentage` for catalog-wide sales; if per-user coupons are needed later, model them separately rather than mutating plan prices.
- **Plan versioning:** Store immutable `plan_versions/{plan_id}_{version}` snapshots so historical subscriptions and invoices always render the exact features/price purchased.

---

## Unresolved Questions for Owner

1. **Dynamic plans:** Do you need SuperAdmin to **create new plan IDs** (e.g. quarterly plans) and edit **features/entitlements/duration** from the UI, or is editing price/discount/availability of the 3 built-in plans sufficient for v1?
2. **Deactivation semantics:** Confirm that disabling a plan should stop **new purchases only** while existing subscribers retain full entitlements until expiry (recommended).
3. **Override reset:** Add a `Reset to Base` action (`DELETE /plans/{plan_id}/override`) so operators can revert all overrides on a plan in one step?
