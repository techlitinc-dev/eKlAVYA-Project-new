# PHASE 13 — Payments & Subscription

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Parent-facing subscription management with real Razorpay checkout: plans, order creation, checkout, verification, status/history/cancel — parity with the website's billing surface (and fixing the web's known fake-checkout gap, GAP-024, by doing it properly on mobile).
**Prerequisites:** Phase 04 (parent session).
**Estimated effort:** 2–3 days.

---

## Task 13.1 — Contract

**Subtasks**

| App page | Route | API (see `endpoints.md` §18) | Web equivalent |
|---|---|---|---|
| Billing hub | `/parent/billing` | `GET /api/payment/plans`, `GET /api/payment/subscription/{parent_id}`, transaction history, cancel | billing section |
| Checkout | in-page sheet | `POST /api/payment/create-order`, `POST /api/payment/verify` | (web fakes this — app does it for real) |
| Entitlement state | app-wide | `feature_gating_service` behavior via API responses | premium badges |

Release-mode config: `RAZORPAY_KEY_ID` validated by `AppConfig` (Phase 01, GAP-039 pattern) — release builds refuse demo/mismatched keys.

---

## Task 13.2 — `features/payment` data + domain

**Subtasks**

1. `data/datasources/payment_remote_data_source.dart` — plans, create-order, verify, subscription status, history, cancel. DTOs per contract (`PaymentOrder {orderId, amountInr, currency, providerOrderId}`, `VerifyRequest {orderId, paymentId, signature}`, `SubscriptionStatus {plan, status, renewsAt?, premiumFeatures[]}`).
2. `payment_repository_impl.dart`; `payment_controller.dart` states: plans loading → order creating → checkout open → verifying → result (success/failure/pending).
3. Entitlement provider: after successful verify, refresh a `subscriptionProvider` that gates premium UI (mentor cap chip, score-prediction card) from the **server's** status (never client-assumed — GAP-040).

**Test:** controller tests — plan fetch; create-order → verify success flow with mocked gateway; verify failure → honest failure state (no entitlement granted); cancel flow.
**Expected output:** Green.

---

## Task 13.3 — Billing hub page

**Subtasks**

1. `parent_billing_page.dart` — current plan card (status pill, renews/cancels date, features list), plan comparison cards (free vs premium monthly vs yearly from `/plans`; price, discount badge from plan catalog, CTA), transaction history list (date, amount, status pill, invoice-ish id), "Cancel subscription" (confirm dialog → API → status refresh).
2. Premium CTAs route to checkout sheet; free-plan usage meters (e.g., "Hermes turns today: 3/5") pulled from server state.

**Test:** widget tests — plan cards render catalog data; cancel confirm flow; history rows.
**Expected output:** Green.

---

## Task 13.4 — Razorpay checkout

**Subtasks**

1. `razorpay_checkout_sheet.dart` — uses `razorpay_flutter`: on CTA → create-order → open Razorpay with `{key, order_id, amount, currency, prefill contact/email}`; handle `payment.success` → `POST /api/payment/verify` with signature → success state (confetti-free but polished success card) → entitlement refresh; `payment.error` → honest failure sheet (code + description + retry, support contact); external-wallet dismissal → back to hub without state corruption.
2. Poll subscription status once after verify (webhook-independent confirmation), with a "takes a few seconds" progress state.
3. Never fabricate success on provider failure (the exact GAP-010/024 defect — the app hard-requires server verification before showing success).

**Test:** widget tests with a fake Razorpay platform channel — success→verify→refresh chain; failure path shows no entitlement; dismiss handling.
**Expected output:** Green.

---

## Task 13.5 — Student-side premium surfaces

**Subtasks**

1. Where the web shows premium upsells (mentor cap chip, score prediction, advanced analytics), the student app renders: usage meter → "Ask parent to upgrade" info sheet (students never pay — parent-initiated, matching the platform model).
2. Sheet deep-links text the parent can act on (no direct payment from student session).

**Test:** widget tests — upsell sheet from cap exhaustion; no payment UI in student role.
**Expected output:** Green.

---

## Phase 13 test files

`test/features/payment/**` (controller, billing page, checkout sheet with fake channel).

## Expected Output of Phase 13

1. Real, server-verified Razorpay subscription flow on mobile.
2. Entitlement state driven by the server across both roles.

## Definition of Done

- [ ] No success state without server verification.
- [ ] Release build refuses missing/demo Razorpay keys.
- [ ] Cancel/history/status surfaces complete.
- [ ] Parity rows implemented.
