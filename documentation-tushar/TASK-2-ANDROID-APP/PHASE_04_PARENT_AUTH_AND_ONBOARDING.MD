# PHASE 04 — Parent Authentication & Onboarding

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The complete parent front door, mirroring the website's `LandingAndAuth` + onboarding wizard: welcome, registration, email/phone verification, login, forgot password — with the same steps, fields, and validation as the web.
**Prerequisites:** Phase 03.
**Estimated effort:** 3 days.

---

## Task 4.1 — Feature contract (from web)

**Subtasks**

Map the web flow 1:1 (this is the parity source for the phase):

| App page | Route | API (from `endpoints.md`) | Web equivalent |
|---|---|---|---|
| Welcome | `/welcome` | — | landing CTA buttons |
| Parent register | `/parent/register` | `POST /api/auth/register/simple` | auth wizard step 1 |
| Verify email | `/parent/verify-email` | `POST /api/verify/email/send`, `POST /api/verify/email/confirm` | wizard step 2 |
| Verify phone | `/parent/verify-phone` | `POST /api/verify/phone/send`, `POST /api/verify/phone/confirm` | wizard step 3 |
| Parent login | `/parent/login` | `POST /api/auth/login/email` | login form |
| Forgot password | `/parent/forgot-password` | reset send + confirm endpoints | reset flow |

Validation parity with the web: email format + uniqueness error surfaced; password ≥ 8 chars with letter+number; mobile 10-digit Indian; OTP 6 digits with resend cooldown timer.

**Deliverable:** contracts appended to `analysis/parity-matrix.md` (status → implemented as each task lands).

---

## Task 4.2 — Feature scaffold: `features/auth` + `features/parent`

**Subtasks**

1. `features/auth/data/datasources/auth_remote_data_source.dart` — Dio calls for register, email/phone send+confirm, login, forgot/reset, token refresh (refresh already in core); typed DTOs in `data/dto/` with `json_serializable` (run `build_runner`).
2. `features/auth/data/repositories/auth_repository_impl.dart` + `domain/repositories/auth_repository.dart` — return `ApiResult<T>`; domain models in `domain/models/` (`AuthUser`, `VerificationResult`).
3. `features/auth/presentation/controllers/` — Riverpod `StateNotifier`s:
   - `RegisterController` (states: idle/loading/success(field errors)/failure)
   - `VerificationController` (send → cooldown countdown → confirm; exposes `resendInSeconds`)
   - `LoginController` (persists session via `SessionManager` on success)
   - `ForgotPasswordController` (request → confirm → done)
4. `features/parent/presentation/pages/` holds the page widgets (below).

**Files:** `lib/features/auth/**`, `lib/features/parent/presentation/pages/**`.

**Test:** controller unit tests with mocked repository — state transitions for success/validation/server errors; cooldown ticker decrements and stops at 0.
**Expected output:** Green.

---

## Task 4.3 — Welcome page

**Subtasks**

1. `welcome_page.dart` — branded hero: app logo mark in a soft-3d tile, "eKlAVYA" text-gradient title, tagline; glass feature cards row (parent / student entry); CTA gradient button "I'm a Parent" → `/parent/register`, secondary "I have an account" → `/parent/login`; subtle FloatingOrbs + page-enter animation (Phase 14 refines).
2. Language-neutral copy matching the website landing text tone.

**Test:** widget test — buttons navigate to the right routes (pump + tap with mocked router).
**Expected output:** Green.

---

## Task 4.4 — Registration page

**Subtasks**

1. `parent_register_page.dart` — glass card form: full name, email, mobile, password, confirm password; inline validation identical to web rules; server field-errors (422) mapped under fields.
2. Submit → `POST /api/auth/register/simple` → on success go to `/parent/verify-email?email=...`; show `dev_code` hint **only** in debug builds (production delivery pending per GAP-023 — mirror the web's honest treatment).
3. Loading state on CTA; network error → `ErrorState` inline banner with retry.

**Test:** widget + controller tests — validation messages; success navigation; 422 field errors render under the right fields.
**Expected output:** Green.

---

## Task 4.5 — Email & phone verification pages

**Subtasks**

1. `verify_email_page.dart` — 6-digit OTP input (single code field with per-digit boxes), auto-submit on 6th digit, resend with countdown, change-email link. APIs: send (on entry + resend), confirm.
2. `verify_phone_page.dart` — same pattern for phone OTP; on success → `/parent/login` with "Account verified — log in" snackbar (same as web flow order).
3. Both: honest error copy for wrong/expired codes; cooldown persisted across widget rebuilds via controller.

**Test:** widget tests — 6-digit auto-submit; resend disabled during cooldown; wrong code shows error; success navigates.
**Expected output:** Green.

---

## Task 4.6 — Login page

**Subtasks**

1. `parent_login_page.dart` — email + password (obscured, show/hide), "Forgot password?" link, "Create account" link; submit → login → save parent session (`SessionManager.saveSession(role: parent)`) → `context.go('/parent/dashboard')`.
2. 401 → generic "Invalid credentials" (never field-specific); 429 → cooldown message with seconds.
3. Maintenance mode: if error code == `MAINTENANCE_MODE` show a full-screen honest state (per Task-1 Phase-08 contract).

**Test:** widget/controller — success saves session + navigates; 401 shows generic error; session readable by `SessionManager` afterwards.
**Expected output:** Green.

---

## Task 4.7 — Forgot password page

**Subtasks**

1. `parent_forgot_password_page.dart` — step 1: email → send reset code; step 2: 6-digit code + new password + confirm → confirm endpoint → success state → `/parent/login`.
2. Same cooldown/resend and error patterns as verification.

**Test:** widget flow test — both steps, wrong code error, success navigation.
**Expected output:** Green.

---

## Task 4.8 — Dev QR/debug helper

**Subtasks**

1. Add a debug-only banner on auth pages (visible with `--dart-define=SHOW_DEV_BANNER=true`) showing base URL + build mode, to speed QA on device farms.

**Test:** widget test with flag on/off.
**Expected output:** Green.

---

## Phase 04 test files

`test/features/auth/**` (controllers + data source + repository), `test/features/parent/pages/*_test.dart` (one per page).

## Expected Output of Phase 04

1. Complete parent auth journey: welcome → register → verify email/phone → login → dashboard; forgot-password loop.
2. Full parity with the website's fields, validation, step order, and error honesty.

## Definition of Done

- [ ] Every parity-matrix row for this phase marked implemented with tests.
- [ ] Sessions persist across app restart (secure storage) and land on the dashboard.
- [ ] No fake success paths (GAP-022 pattern): failed steps cannot advance.
- [ ] `flutter build apk --debug` green.
