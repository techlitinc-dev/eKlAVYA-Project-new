# Parent Module — Authentication (Registration, Login, OTP Verification, Token Lifecycle & Password Reset)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Authentication & Session Management |
| **Persona** | Parent (`role: "parent"`, JWT `parent_id`); distinct from Student (`/api/auth/login/child`) |
| **Module ID** | `PAR-01` |
| **Priority** | **P0** (password reset locks out real-Firebase accounts `PAR01-GAP-01`; `/verify/` Bearer stripping breaks email/phone verification `PAR01-GAP-03`; brute-force/enumeration gaps `PAR01-GAP-04`; Flutter Forgot Password falsely claims backend unsupported `PAR01-GAP-02`) |
| **Dependencies** | `PAR-00` (`00_PARENT_OVERVIEW.md`); downstream `PAR-03` (preferences), `PAR-04` (child linking), `PAR-14` (billing); Phase 5 `AUTHENTICATION.md`, `API_CLIENT_AND_INTERCEPTORS.md` |
| **Current implementation status** | **Backend:** Email/password, phone, Google login, 4 registration endpoints, SHA-256-hashed 10-min OTPs with resend supersession, rotating refresh tokens, Firestore session revocation, and enumeration-safe email OTP/password-reset codes implemented — but **password reset updates only Firestore `password_hash` (locks out accounts when `FIREBASE_API_KEY` is active)** (`PAR01-GAP-01`), **no OTP/login attempt caps & `404`/`401` enumeration** (`PAR01-GAP-04`), and **refresh expiry/logout edge cases** (`PAR01-GAP-06`) · **Web:** `LandingAndAuth.tsx` + `AuthProvider.tsx` (`per-tab-auth-v4` session-bound credentials) · **Flutter:** Email login, simple register → auto-login, token refresh interceptor & secure role-scoped storage wired, but **`AuthInterceptor` strips Bearer on `/verify/*` (`401`)** (`PAR01-GAP-03`), **registration skips verification or lands on broken verify screen** (`PAR01-GAP-03`), **Forgot Password is a static "unsupported" screen** (`PAR01-GAP-02`), and **phone/Google login & onboarding-resume check are not wired in UI** (`PAR01-GAP-05`) |
| **Source files analysed** | `Backend/routers/{auth_router,simple_register_router,login_router,verification_router}.py`, `Backend/services/{login_service,auth_service,simple_register_service,verification_service,delivery_service,token_service}.py`, `Backend/models/{auth_models,login_models}.py`, `Backend/middleware/{auth_middleware,testing_auth}.py`, `Backend/utils/password_utils.py`, `Frontend_Website/src/pages/LandingAndAuth.tsx`, `Frontend_Website/src/context/AuthProvider.tsx`, `Android_App/lib/features/auth/{data/datasources/auth_remote_data_source.dart,data/dto/auth_dtos.dart,data/repositories/session_repository_impl.dart,domain/repositories/session_repository.dart}`, `Android_App/lib/features/parent/{data/datasources/parent_remote_data_source.dart,presentation/pages/{welcome_page,parent_register_page,parent_login_page,parent_forgot_password_page,verify_email_page,verify_phone_page}.dart}`, `Android_App/lib/core/network/auth_interceptor.dart`, `Android_App/lib/core/session/{session_manager,secure_session_storage,session_scope}.dart`, `Android_App/lib/router/app_router.dart` |

---

## B. Module Purpose

- **Why it exists:** Authenticates parents/guardians into their own isolated portal session so they can onboard, link children, monitor academic progress, and manage family subscriptions — without ever exposing another parent's or student's credentials.
- **Supported authentication methods (backend):**
  1. **Email + Password** (`/register/simple` or `/register/parent/email` → `/login/email`).
  2. **Phone + 6-digit OTP** (`/register/parent/phone` → `/verify/phone/send` + `/verify/phone/confirm` → `/login/phone`).
  3. **Google OAuth ID token** (`/register/parent/google` or `/login/google` — backend verifies Google ID token).
  4. **Password recovery** via emailed 6-character reset code (`/password/forgot` → `/password/reset`).
- **Session security model:**
  - Custom **HS256 JWT** access token (24 h, `expires_in: 86400`) + rotating refresh token (30 d).
  - Firestore `sessions` stores **SHA-256 token hashes** (`token_hash`, `refresh_token_hash`), expiry timestamps, and `revoked` flag; `assert_token_not_revoked` rejects revoked sessions (`401`).
  - Mobile stores tokens **only** in encrypted `FlutterSecureStorage` under role prefixes (`parent.*` vs `child.*`); web uses per-tab session-bound credentials (`per-tab-auth-v4`).
- **Expected outcome:** Parents can register, verify ownership, log in, recover a forgotten password, stay signed in via silent single-flight refresh, and log out cleanly — with brute-force protection and zero account enumeration.

---

## C. Existing Application Analysis

### C.1 Router Mounting & Endpoint Map (`Backend/main.py:369-395`)
| Router | Router prefix | Mounted at (`main.py`) | Effective paths |
|---|---|---|---|
| `auth_router.py` | `""` | `"/api/auth"` | `/api/auth/register/parent/{email,phone,google}` |
| `simple_register_router.py` | `""` | `"/api/auth"` | `/api/auth/register/simple` |
| `login_router.py` | `""` | `"/api/auth"` | `/api/auth/login/{email,phone,google,child}`, `/api/auth/token/refresh[/child]`, `/api/auth/logout[/child]`, `/api/auth/me[/child]`, **`/api/auth/password/{forgot,reset}`** |
| `verification_router.py` | `""` | **`""` AND `"/api"`** (`include_in_schema=False` on `/api`) | **`/verify/email/{send,confirm}`**, **`/verify/phone/{send,confirm}`** (also `/api/verify/...`) |

### C.2 Registration & Verification (`auth_router.py`, `simple_register_router.py`, `verification_service.py`)
- **`POST /api/auth/register/simple`** (`simple_register_router.py:23-133`, `simple_register_service.py:18-127`):
  - Fields: `name` (`2..100`), `email_address` (`EmailStr`, lowercased), `password` (`min_length=8`), `repeat_password` (`min_length=8`), `mobile_number` (normalized to **`+91[6-9]\d{9}`**; accepts 10 digits, `91…`, or `+91…`).
  - Duplicate phone check against `parents.mobile_number` (both `+91…` and 10-digit forms) + Firebase `create_user` (`EmailAlreadyExistsError` / `PhoneNumberAlreadyExistsError` → `400`).
  - Creates Firebase Auth user (`email_verified=False`) and `parents/{uid}` doc (`email_address`, `mobile_number`, `language: "en"`, `role: "parent"`, `email_verified: False`, `password_hash` = bcrypt via `utils/password_utils.hash_password`).
  - Returns `201 AuthResponse { parent_id, email, phone, verification_required: false, message: "Registration successful" }` — **no access/refresh tokens**.
- **`POST /api/auth/register/parent/email`** (`auth_router.py:41-130`, `models/auth_models.py:23`):
  - Fields: `email`, `password` (≥8 chars with letters & numbers), `language` (`en|hi|mr`).
  - Returns `201 AuthResponse { parent_id, email, phone: null, verification_required: true, message: "Registration successful. Please verify your email to continue." }` — **no tokens**.
  - Also `/register/parent/phone` (`phone`, `language`) and `/register/parent/google` (`id_token`, `language`).
- **OTP / Verification (`verification_service.py`):**
  - Email codes: 6 uppercase alphanumeric chars (`A–Z0–9`); Phone OTPs: 6 digits; Password-reset codes: 6 alphanumeric chars.
  - **Storage:** Only **SHA-256 hash** of normalized code stored in `verification_codes` (`code_hash`, `type: "email"|"phone"|"password_reset"`, `created_at`, `expires_at` = +10 min, `used: false`, `delivery_status`).
  - **Resend:** `_invalidate_previous_codes` marks prior unused codes `used: true, superseded: true` (`lines 98-109`).
  - **Delivery:** Uses `delivery_service.build_email_provider()` (SMTP) / `build_sms_provider()`. In **production** (`ENVIRONMENT=production`), missing/failing provider invalidates the code and raises an error — never leaves an undelivered usable code. In **non-production**, plaintext `code`/`otp` is echoed in the response (`_is_dev_environment()`, lines 57-59, 262-264, 451-452, 574-576).
  - **Enumeration safety:** `send_email_verification` (`lines 199-209`) and `send_password_reset_code` (`lines 402-416`) return identical success messages for unknown/non-parent addresses. **`send_phone_otp` does NOT check account existence** (`PAR01-GAP-04`).
  - **Auth requirement mismatch (`PAR01-GAP-03`):** `POST /verify/email/send` requires `Depends(get_current_user)` (`verification_router.py:70`), while `/verify/email/confirm` and `/verify/phone/*` do not.
  - **Confirmation:** Updates Firebase Auth `email_verified=True` + `parents/{uid}.email_verified=True` (or `phone_verified=True` via Firebase phone lookup or `parents.mobile_number`/`phone` fallback) and marks code `used: true`.
  - **Confirmed P1 (`PAR01-GAP-04`):** No failed-attempt counter or lockout on `confirm_email_verification`, `confirm_phone_otp`, or `reset_password_with_code`.

### C.3 Login, Refresh & Logout (`login_service.py`, `middleware/auth_middleware.py`)
- **`login_with_email` (`lines 177-326`):**
  1. Looks up Firebase Auth user by email (`UserNotFoundError` → `"Invalid email or password"`). On Firebase Admin exception, falls back to `parents.where("email", "==", email)` — **note field mismatch:** simple registration stores **`email_address`**, not `email` (`simple_register_service.py:94`) (`PAR01-GAP-03`).
  2. Verifies Firestore `parents/{uid}.password_hash` (or legacy `password`) via `_verify_parent_password` (bcrypt, fails closed on missing hash).
  3. **If `FIREBASE_API_KEY` env var is set** (and not a placeholder), POSTs to `identitytoolkit.googleapis.com/v1/accounts:signInWithPassword` and raises `401` if non-200 (`lines 256-270`).
  4. Generates access + refresh JWTs, calls `create_session(user_uid, access_token, refresh_token)` (stores SHA-256 hashes in `sessions`), updates `last_login`.
  5. **Enumeration leak (`PAR01-GAP-04`):** `"Parent profile not found. Please register first."` (`line 294`) contains `"not found"`, which `login_router.py:181-185` maps to **`404`** (vs **`401`** for bad password) — revealing registered emails.
- **`login_with_phone` / `login_with_google` (`login_router.py:203-408`):** Verify phone OTP or Google `id_token`, issue the same `LoginResponse` (`token`, `refresh_token`, `parent_id`, `email`, `phone`, `name`, `expires_in`).
- **`refresh_access_token` (`lines 575-698`):**
  - Verifies JWT signature/`exp`, requires `parent_id` claim, looks up `sessions.where("refresh_token_hash", "==", sha256(refresh_token))`, checks `revoked`, rotates **both** access and refresh tokens, and updates the session doc atomically.
  - **Edge case (`PAR01-GAP-06`):** `refresh_expires_at` check only runs `if hasattr(refresh_expires_at, 'timestamp')` (skipped for ISO strings) and compares naive local `datetime.fromtimestamp(...)` to `datetime.utcnow()` (`lines 642-643`).
- **`logout` (`lines 700-777`):** Verifies access token (allowing expired tokens), looks up `sessions` by `token_hash`, sets `revoked: true, revoked_at`. **Edge case:** after a refresh rotates `token_hash`, logging out with the pre-refresh access token returns `401 "Session not found"` (`PAR01-GAP-06`).
- **Revocation enforcement (`auth_middleware.py:113-139`):** `assert_token_not_revoked` checks session state on protected requests; in `ENVIRONMENT=production`, a missing session record (`state is None`) fails closed with `401`.

### C.4 Password Reset (`login_router.py:1151-1201`, `verification_service.py:390-508`)
- **`POST /api/auth/password/forgot`** `{email}` → generates 6-char `password_reset` code (10-min TTL, single-use, resend supersedes), sends via SMTP, enumeration-safe.
- **`POST /api/auth/password/reset`** `{email, code (4..10), new_password (8..100)}` → validates code hash, `used`, expiry, then updates `parents/{uid}.password_hash` and marks code used.
- **Confirmed P0/P1 (`PAR01-GAP-01`):**
  - `reset_password_with_code` **never calls `auth_client.update_user(uid, password=new_password)`** — Firebase Auth still holds the **old** password.
  - Because `login_with_email` checks **both** Firestore `password_hash` **and** Firebase `signInWithPassword` (when `FIREBASE_API_KEY` is set), **neither the new password (fails Firebase) nor the old password (fails Firestore) can log in** after a reset.
  - It also **does not revoke existing sessions/refresh tokens** in `sessions`, so a stolen refresh token remains valid for 30 days after password reset.

### C.5 Existing Flutter Implementation (`Android_App/lib/`)
- **Data sources:**
  - `AuthRemoteDataSourceImpl` (`auth_remote_data_source.dart`): all 10 `/api/auth/*` endpoints (parent + child login/refresh/logout/me). Uses separate `refreshDio` for refresh calls. **Missing:** `/password/forgot` and `/password/reset`.
  - `ParentRemoteDataSourceImpl` (`parent_remote_data_source.dart:46-118`): `registerSimple`, `registerWithEmail/Phone/Google`, `sendEmailCode`, `confirmEmailCode`, `sendPhoneOtp`, `confirmPhoneOtp`.
- **Session repository (`session_repository_impl.dart:40-180`):**
  - `_validateAndCreateSession` enforces `parent_id` present and `is_student != true` for `Role.parent` (and `child_id` + `is_student == true` for `Role.child`), then calls `SessionManager.saveParentSession(session)`.
  - Implements `loginWithEmail`, `loginWithPhone`, `loginWithGoogle`, `loginChild`.
- **Secure storage (`secure_session_storage.dart:25-49`):** `FlutterSecureStorage` keys `${role.storagePrefix}.{token,refresh_token,actor_id,display_name,is_student,obtained_at,expires_in}` — role-isolated per-tab/session scope.
- **Auth interceptor (`auth_interceptor.dart`):**
  - Attaches `Bearer <token>` from `sessionManager.currentSession` on non-public routes.
  - **Confirmed P1 (`PAR01-GAP-03`):** `isPublicRoute` includes **`path.contains('/verify/')`** (`line 34`), so `/verify/email/send` and `/verify/phone/send` are sent **without** the required Bearer token → **`401`**.
  - **Single-flight refresh (`lines 51-166`):** On `401` (non-refresh, not yet retried), coalesces concurrent refreshes per `Role`, rotates tokens atomically via `sessionManager.updateTokens`, retries once via `refreshDio.fetch`, and on failure clears that role's session and emits `SessionExpired(role)`.
  - **Edge cases (`PAR01-GAP-06`):** Triggers refresh on **any** `401` (even public confirm endpoints or login attempts while a session exists); `onRequest` uses `currentSession` rather than matching request scope.
- **Screens & navigation:**
  - `WelcomePage` (`/welcome`) → `ParentLoginPage` (`/parent/login`) / `ParentRegisterPage` (`/parent/register`).
  - **`ParentRegisterPage` (`parent_register_page.dart:260-321`):**
    - Calls `registerSimple` → on `201`, **immediately calls `loginWithEmail(email, password)`**:
      - Success → `context.go('/parent/onboarding/preferences')` — **skips email verification** (`email_verified` stays `false`).
      - Failure → `context.go('/parent/verify-email?email=...')` — **no session token**, so `VerifyEmailController` (`verify_email_page.dart:75-76, 95`) calls `sendEmailCode` on entry and gets `401` (compounded by the interceptor stripping `/verify/`).
  - **`ParentLoginPage` (`parent_login_page.dart:92-253`):**
    - Wires **only** `_sessionRepository.loginWithEmail` (no Phone-OTP or Google buttons despite repository support — `PAR01-GAP-05`).
    - On success → `context.go('/parent/dashboard')` (**never checks `GET /api/onboarding/status`** — parents who abandoned onboarding land on an empty dashboard instead of resuming the wizard).
    - `Forgot password?` → `/parent/forgot-password`.
  - **`ParentForgotPasswordPage` (`parent_forgot_password_page.dart:10-87`):**
    - **Confirmed P1 (`PAR01-GAP-02`):** Static screen displaying `Feature Unavailable` / *"Self-service password reset is not supported by the backend service."* — **factually false** now that `/api/auth/password/forgot` and `/password/reset` exist on the backend.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Simple Registration | Register parent with name, email, +91 mobile, password | Fill form → `Sign Up` | Account created; verification required before full access (or clearly verified flow) | Partially implemented | `POST /api/auth/register/simple` (201, no tokens) | Public | Returns no tokens; auto-login skips email verification (`PAR01-GAP-03`); `email_address` vs `email` field mismatch (`PAR01-GAP-03`) |
| Email / Phone / Google Registration | Method-specific registration with language (`en\|hi\|mr`) | Choose method → submit | `verification_required: true`; verification code sent | Backend ready; **Flutter UI missing** | `/register/parent/{email,phone,google}` | Public | Only `registerSimple` wired in Flutter (`PAR01-GAP-05`) |
| Email Verification | Send 6-char code → confirm → mark `email_verified` | Enter 6-char code / Resend (60s cooldown) | Bearer-authed send; confirm marks Firebase Auth + Firestore verified | **Broken in Flutter (P1)** | `POST /verify/email/send` (auth), `/verify/email/confirm` | Send: any valid JWT; Confirm: public + code | Interceptor strips Bearer on `/verify/` → `401`; register handoff has no token (`PAR01-GAP-03`) |
| Phone OTP Verification | Send 6-digit SMS OTP → confirm → mark `phone_verified` | Enter 6-digit OTP / Resend | Same hash/TTL/supersession guarantees as email | Backend ready; **Flutter broken/unused** | `POST /verify/phone/send` (auth), `/verify/phone/confirm` | Send: JWT; Confirm: public + OTP | Same `/verify/` Bearer strip; no SMS provider in prod unless configured; no account-existence check (`PAR01-GAP-04`) |
| Email & Password Login | Authenticate parent → store role-scoped session | Enter email + password → `Log In` | `200` → tokens saved in `FlutterSecureStorage` → onboarding check → dashboard | Partially implemented | `POST /api/auth/login/email` | Public | `404` vs `401` enumeration & no login throttle (`PAR01-GAP-04`); skips onboarding-status check (`PAR01-GAP-05`) |
| Phone OTP & Google Login | Alternate parent sign-in | Phone OTP or Google button | Same session creation as email login | Backend & Repository ready; **UI missing** | `/login/phone`, `/login/google` | Public | Not exposed on `ParentLoginPage` (`PAR01-GAP-05`); requires Google Sign-In plugin check |
| Forgot & Reset Password | Email 6-char code → set new password (≥8 chars) → revoke sessions | `Forgot password?` → enter code + new password | Firebase Auth + Firestore updated atomically; existing sessions revoked | **Broken (P0/P1)** | `POST /api/auth/password/forgot`, `/password/reset` | Public (enumeration-safe) | Reset doesn't update Firebase Auth or revoke sessions → lockout (`PAR01-GAP-01`); Flutter screen falsely says unsupported (`PAR01-GAP-02`) |
| Silent Token Refresh | Rotate access + refresh tokens on `401` | Automatic on expiry | Single-flight per role; atomic persistence; retry once | Mostly implemented | `POST /api/auth/token/refresh` | Valid refresh token | Refresh on any `401`; ISO `refresh_expires_at` check skipped (`PAR01-GAP-06`) |
| Logout & Revocation | Revoke server session + clear local role session | Tap `Log Out` in Settings | Server `revoked=true`; local `parent.*` keys deleted | Partially implemented | `POST /api/auth/logout` | Parent JWT | Pre-refresh access token gets `401 "Session not found"` on logout (`PAR01-GAP-06`) |
| Get Current Parent Profile | Fetch authenticated parent's profile | Session restore / Settings | `200` profile from `parents/{uid}` | Wired | `GET /api/auth/me` | Parent JWT | Works |

---

## E. Screen-by-Screen Documentation

### E.1 `WelcomePage` (`/welcome`)
1. **Screen name & purpose:** Entry landing screen offering Parent Login, Parent Sign Up, and Student Login (`/auth/login-child`).
2. **Entry point:** App `initialLocation` (`app_router.dart:118`); authenticated parent visiting `/welcome` is redirected to `/parent/dashboard` (`lines 138-140`).
3. **Navigation destinations:** `Parent Login` → `/parent/login`; `Create Account` → `/parent/register`; `Student Login` → `/auth/login-child`.
4. **UI layout (Light Lavender Luxury):** Split hero (illustration + eKLAVYA value proposition on tablet/desktop) + frosted white glass action card with role-clear buttons.
5. **Buttons & actions:** Three role-explicit CTAs (≥48 dp); no auto-redirect loops.
6. **Loading / empty / error / success:** Static shell; waits for `SessionManager` restoration before rendering CTAs to avoid flashing login at signed-in users.
7. **Responsive & accessibility:** Centered max-width 480 dp card on phone; split layout ≥900 dp; semantic headings and button labels.
8. **API calls & permissions:** None (public).

### E.2 `ParentRegisterPage` (`/parent/register`)
1. **Screen name & purpose:** Create a new parent account (email + mobile + password).
2. **Entry point:** `/parent/register` or `/auth/register-parent` alias.
3. **Navigation destinations:**
   - Success → `/parent/verify-email?email=<email>` (after obtaining a session via login or dedicated verification token — fix `PAR01-GAP-03`) → `/parent/onboarding/preferences`.
   - `Log In` → `/parent/login`.
4. **UI layout:** Frosted glass card with `Full Name`, `Email Address`, `Mobile Number (+91)`, `Password` (obscured + visibility toggle), `Confirm Password`, primary gradient `Create Account` button, and `Already have an account? Log In`.
5. **Buttons & actions:** `Create Account` (disabled while `isSubmitting` or form invalid); password visibility toggle; `Log In` link.
6. **Forms & validation rules:**
   - `name`: trimmed, `2..100` chars.
   - `email_address`: valid email, lowercased before submit.
   - `mobile_number`: `^[6-9]\d{9}$` (10 digits) or `+91[6-9]\d{9}$` (matches `SimpleRegisterRequest` validator).
   - `password`: `8..100` chars, must contain letters and numbers (align with `ParentEmailRegisterRequest`).
   - `repeat_password`: must equal `password` (inline mismatch error).
7. **Loading state:** Button spinner `Creating account…`; fields disabled during submission.
8. **Empty state:** N/A (form).
9. **Error state:**
   - `400` duplicate email/phone → inline field error (*"An account with this email/phone already exists. Log in instead."*) with `Log In` shortcut.
   - `422` → map Pydantic `detail` array to field errors.
   - Network failure → banner preserving all fields (except optionally password) for retry.
10. **Success state:** Account created → **explicit verification step** (send code with authenticated session, show 60s resend cooldown) → on confirm → `/parent/onboarding/preferences`.
11. **Responsive & accessibility:** Max-width 440 dp centered card; keyboard `next`/`done` actions; semantic error announcements.
12. **API calls triggered:** `POST /api/auth/register/simple` (or `/register/parent/email`), `POST /api/auth/login/email` (to establish session), `POST /verify/email/send` (**with Bearer header**), `POST /verify/email/confirm`.
13. **Permissions:** Public (unauthenticated).

### E.3 `VerifyEmailPage` (`/parent/verify-email?email=...`) & `VerifyPhonePage` (`/parent/verify-phone?phone=...`)
1. **Screen name & purpose:** Verify ownership of the parent's email/phone via 6-character code / 6-digit OTP.
2. **Entry point:** Post-registration handoff; Settings → verify contact.
3. **Navigation destinations:** On verified → `/parent/onboarding/preferences` (if onboarding incomplete) or `/parent/dashboard`.
4. **UI layout:**
   - Masked destination (`p***t@example.com` / `+91 ••••••3210`) + `Change` link back.
   - 6-box OTP input (auto-advance, paste support, numeric keyboard for phone / uppercase alphanumeric for email).
   - `Verify` primary button + `Resend code in 60s` countdown timer.
   - In non-production builds only: optional debug banner if `code`/`otp` is echoed (`devCode` in `VerifyEmailState`).
5. **Buttons & actions:** `Verify` (disabled until 6 chars), `Resend` (disabled during 60s cooldown or while sending), `Change email/phone`.
6. **Forms & validation:** Exactly 6 chars (`A–Z0–9` for email/reset, `0–9` for phone OTP); auto-submit optional on 6th digit.
7. **Loading state:** `Sending code…` on entry/resend; `Verifying…` on confirm.
8. **Empty state:** Prompt to enter the 6-character code sent to the parent's email.
9. **Error state:**
   - `401` on send → session expired/missing → route to `/parent/login` (fix `PAR01-GAP-03`).
   - `400` invalid / expired / superseded / already-used code → inline error with `Resend` enabled.
   - `500` provider not configured → *"Verification is temporarily unavailable. Please try again later."*
10. **Success state:** Green check + *"Email verified successfully"* → navigate to onboarding/dashboard.
11. **Responsive & accessibility:** OTP boxes have semantic labels (`"Digit 1 of 6"`); live-region announces verification result and resend cooldown completion.
12. **API calls triggered:** `POST /verify/email/send` (JWT required), `POST /verify/email/confirm`; `POST /verify/phone/send` (JWT required), `POST /verify/phone/confirm`.
13. **Permissions:** Authenticated Parent JWT for `send`; code possession for `confirm`.

### E.4 `ParentLoginPage` (`/parent/login`)
1. **Screen name & purpose:** Authenticate an existing parent via email/password (plus phone OTP / Google once wired).
2. **Entry point:** `/parent/login`, `/auth/login-parent`, guard redirects from `/parent/*`.
3. **Navigation destinations:**
   - Success → **`GET /api/onboarding/status`**: incomplete → `/parent/onboarding/preferences` (or first incomplete step); complete → `/parent/dashboard` (fix `PAR01-GAP-05`).
   - `Forgot password?` → `/parent/forgot-password`; `Sign Up` → `/parent/register`.
4. **UI layout:** Email field, password field (visibility toggle), `Forgot password?` right-aligned link, gradient `Log In` button, optional divider + `Continue with Google` / `Log in with Phone OTP` tabs (when enabled), `Sign Up` footer.
5. **Buttons & actions:** `Log In` (Enter/`onSubmitted` supported), `Forgot password?`, `Sign Up`.
6. **Forms & validation:** Valid email format; non-empty password (never log or echo password).
7. **Loading state:** `Logging in…` spinner; prevent double-submit.
8. **Error state:** Generic *"Invalid email or password"* for both unknown email and wrong password (backend `401` normalization — `PAR01-GAP-04`); network error banner with retry.
9. **Success state:** Session persisted → route by onboarding status.
10. **Responsive & accessibility:** Autofill hints (`AutofillHints.username`, `AutofillHints.password`); password manager support; ≥48 dp targets.
11. **API calls triggered:** `POST /api/auth/login/email` (+ `/login/phone`, `/login/google` when wired); `GET /api/onboarding/status`.
12. **Permissions:** Public.

### E.5 `ParentForgotPasswordPage` (`/parent/forgot-password`) — Replace Static Stub
1. **Screen name & purpose:** Self-service parent password recovery using the **existing** backend reset endpoints (fix `PAR01-GAP-01` & `PAR01-GAP-02`).
2. **Entry point:** `Forgot password?` on `ParentLoginPage`.
3. **Navigation destinations:** On reset success → `/parent/login` (with *"Password updated — please log in"* message).
4. **UI layout (2-step stepper):**
   - **Step 1 (Request code):** `Email Address` field + `Send Reset Code` button + neutral copy *"If an account exists for this email, a 6-character reset code has been sent."*
   - **Step 2 (Reset password):** `6-character Code` field, `New Password` (≥8 chars, letters + numbers), `Confirm New Password`, `Reset Password` button, `Resend code` (60s cooldown), `Back to Login`.
5. **Buttons & actions:** `Send Reset Code`, `Reset Password`, `Resend`, `Back to Login`.
6. **Forms & validation:** `EmailStr`; code `4..10` chars (UI expects 6); new password `8..100` chars; confirmation match.
7. **Loading state:** Spinner on send/reset; disable inputs in flight.
8. **Error state:** `400` invalid/expired/superseded code → inline code error + `Resend`; `500` SMTP unconfigured → honest *"Password reset is temporarily unavailable"* (never claim the feature doesn't exist).
9. **Success state:** *"Password updated successfully. Please log in with your new password."* → `/parent/login`.
10. **Responsive & accessibility:** Max-width 440 dp glass card; live-region status updates.
11. **API calls triggered:** `POST /api/auth/password/forgot`, `POST /api/auth/password/reset` (both public; must be excluded from Bearer attachment/refresh loops in `AuthInterceptor`).
12. **Permissions:** Public (unauthenticated by design).

### E.6 Authentication Sequence Diagrams

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/register)
    participant API as FastAPI /api/auth & /verify
    participant FA as Firebase Auth
    participant FS as Firestore

    P->>API: POST /api/auth/register/simple { name, email_address, password, repeat_password, mobile_number }
    API->>FS: Check duplicate mobile_number
    API->>FA: create_user(email, password, phone_number, email_verified=false)
    API->>FS: parents/{uid}.set({ email_address, mobile_number, password_hash (bcrypt), email_verified: false })
    API-->>P: 201 AuthResponse (NO tokens)
    Note over P,API: [FIX PAR01-GAP-03] Establish session (or return verification token)
    P->>API: POST /api/auth/login/email { email, password }
    API-->>P: 200 { token, refresh_token, parent_id, expires_in: 86400 }
    P->>API: POST /verify/email/send (Authorization: Bearer <token> [FIX AuthInterceptor])
    API->>FS: Supersede old codes; add verification_codes { code_hash: SHA256(code), type: "email", expires_at: +10m }
    alt SMTP configured
        API->>P: Email with 6-char code (response has NO code in production)
    else Non-production without SMTP
        API-->>P: 200 { message, code: "A3B7C9" } (dev echo only)
    end
    P->>API: POST /verify/email/confirm { email, code }
    API->>API: Verify hash, used=false, not expired
    API->>FA: update_user(uid, email_verified=true)
    API->>FS: parents/{uid}.email_verified=true; code.used=true
    API-->>P: 200 { verified: true } -> /parent/onboarding/preferences
```

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter)
    participant INT as AuthInterceptor (Dio)
    participant API as FastAPI /api/auth
    participant FS as Firestore (sessions)

    P->>API: POST /api/auth/login/email { email, password }
    API->>API: [FIX PAR01-GAP-01/04] Uniform 401 on bad credentials + attempt throttling
    API->>FS: Verify bcrypt password_hash (+ Firebase signInWithPassword if configured)
    API->>FS: sessions.add({ token_hash, refresh_token_hash, revoked: false, refresh_expires_at })
    API-->>P: 200 { token, refresh_token, expires_in }
    P->>P: SecureSessionStorage.write("parent.token", "parent.refresh_token", ...)
    P->>API: GET /api/onboarding/status -> route wizard or /parent/dashboard
    Note over P,API: Later: access token expires (401)
    INT->>API: POST /api/auth/token/refresh { refresh_token } (single-flight per Role)
    API->>FS: Lookup refresh_token_hash, check revoked & [FIX timezone-aware] expiry
    API->>FS: Rotate token_hash & refresh_token_hash
    API-->>INT: 200 { token, refresh_token, expires_in }
    INT->>P: Persist rotated tokens atomically -> retry original request once
    Note over P,API: Logout -> POST /api/auth/logout (revoke by session/user, not stale token_hash [FIX PAR01-GAP-06])
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Request body / headers | Success response | Error responses | Flutter screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/auth/register/simple` | Public | `{ name* (2..100), email_address* (EmailStr), password* (≥8), repeat_password* (≥8), mobile_number* (+91[6-9]\d{9}) }` | `201` → `AuthResponse { parent_id, email, phone, verification_required: false, message }` (no tokens) | `400` (duplicate email/phone, mismatch, weak password), `422`, `500` | `ParentRegisterPage` | Inline field error; keep form values |
| `POST` | `/api/auth/register/parent/email` | Public | `{ email*, password* (≥8, letters+numbers), language*: en\|hi\|mr }` | `201` → `AuthResponse { parent_id, email, phone: null, verification_required: true, message }` | `400`, `422`, `500` | Registration (to wire) | Inline error |
| `POST` | `/api/auth/register/parent/phone` | Public | `{ phone* (+91…), language*: en\|hi\|mr }` | `201` → `AuthResponse` (`verification_required: true`) | `400`, `422`, `500` | Registration (to wire) | Inline error |
| `POST` | `/api/auth/register/parent/google` | Public | `{ id_token*, language*: en\|hi\|mr }` | `201` → `AuthResponse` | `400`, `401` (bad Google token), `422` | Google Sign-Up (to wire) | Fallback to email register |
| `POST` | `/verify/email/send` (also `/api/verify/email/send`) | **JWT required** (`get_current_user`) | `{ email* }` + `Authorization: Bearer <token>` | `200` → `{ message: "Verification email sent" }` (+ `code` **only when `ENVIRONMENT != production`**) | `400`, **`401` (missing Bearer)**, `500` (SMTP unconfigured/failed) | `VerifyEmailPage` | Fix interceptor stripping (`PAR01-GAP-03`); show resend on failure |
| `POST` | `/verify/email/confirm` | Public (code proof) | `{ email*, code* (6 chars) }` | `200` → `{ verified: true, message: "Email verified successfully" }` | `400` (invalid/used/expired/superseded), `404`, `422`, `500` | `VerifyEmailPage` | Inline code error; enable Resend |
| `POST` | `/verify/phone/send` (also `/api/verify/phone/send`) | **JWT required** | `{ phone* }` + Bearer | `200` → `{ message: "OTP sent" }` (+ `otp` in non-prod only) | `400`, `401`, `500` | `VerifyPhonePage` | Same as email send |
| `POST` | `/verify/phone/confirm` | Public (OTP proof) | `{ phone*, otp* (6 digits) }` | `200` → `{ verified: true, message: "Phone verified successfully" }` | `400`, `404`, `422` | `VerifyPhonePage` | Inline OTP error |
| `POST` | `/api/auth/login/email` | Public | `{ email*, password* }` | `200` → `LoginResponse { token, refresh_token, parent_id, email, phone, name, expires_in: 86400 }` | **`401` (invalid credentials), `404` ("not found" — enumeration `PAR01-GAP-04`)**, `422`, `500` | `ParentLoginPage` | Generic error; then `GET /api/onboarding/status` |
| `POST` | `/api/auth/login/phone` | Public | `{ phone*, otp* }` | `200` → `LoginResponse` | `401`, `404`, `422` | Phone Login (to wire) | Generic error |
| `POST` | `/api/auth/login/google` | Public | `{ id_token* }` | `200` → `LoginResponse` | `401`, `404` (not registered), `422` | Google Login (to wire) | Offer registration if unregistered |
| `POST` | `/api/auth/password/forgot` | **Public** (by design) | `{ email* }` | `200` → `{ message: "Password reset code sent to your email" }` (+ `code` in non-prod only) | `400`, `422`, `500` (SMTP unconfigured) | `ParentForgotPasswordPage` Step 1 | Neutral enumeration-safe message; honest `500` |
| `POST` | `/api/auth/password/reset` | **Public** (code proof) | `{ email*, code* (4..10), new_password* (8..100) }` | `200` → `{ message: "Password updated successfully. Please log in with your new password." }` | `400` (invalid/used/expired code, weak password), `422`, `500` | `ParentForgotPasswordPage` Step 2 | Inline error; **backend must update Firebase Auth + revoke sessions (`PAR01-GAP-01`)** |
| `POST` | `/api/auth/token/refresh` | Public (refresh token proof) | `{ refresh_token* }` | `200` → `TokenResponse { token, refresh_token, expires_in: 86400 }` | `401` (expired/revoked/unknown session), `422`, `500` | `AuthInterceptor` | Clear `Role.parent` session → `/parent/login` |
| `POST` | `/api/auth/logout` | **Parent JWT** (`Authorization: Bearer <access>`) | Empty body | `200` → `{ message: "Logout successful" }` | `401` (invalid token / session not found after rotation `PAR01-GAP-06`), `500` | `ParentSettingsPage` | Clear local session even if server returns `401` |
| `GET` | `/api/auth/me` | **Parent JWT** | Bearer header | `200` → parent profile map | `401`, `404`, `500` | Session restore / `ParentSettingsPage` | Trigger refresh on `401` |

### Actual JSON Examples

**`POST /api/auth/login/email` → `200 OK` (`login_service.py:318-326`):**
```json
{
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.<redacted>",
  "refresh_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.<redacted>",
  "parent_id": "parent_9f8e7d6c5b4a",
  "email": "parent@example.com",
  "phone": "+919876543210",
  "name": "Rajesh Sharma",
  "expires_in": 86400
}
```

**`POST /api/auth/register/simple` → `201 Created` (`simple_register_service.py:108-114`):**
```json
{
  "parent_id": "parent_9f8e7d6c5b4a",
  "email": "parent@example.com",
  "phone": "+919876543210",
  "verification_required": false,
  "message": "Registration successful"
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK access; Flutter never stores tokens in Firestore directly.
- **Collections:**

| Collection | Document ID | Fields | Ownership & lifecycle | Known issues |
|---|---|---|---|---|
| `parents` | `{uid}` (Firebase Auth UID) | `parent_id`, `name`, `email_address` (simple) / `email` (other flows), `mobile_number` / `phone`, `language`, `role: "parent"`, `email_verified`, `phone_verified`, `password_hash` (bcrypt), `registration_method`, `created_at`, `last_login`, `verified_at` | One per parent; `uid` = JWT `parent_id` | **Field split `email_address` vs `email`** (`simple_register_service.py:94` vs `login_service.py:218, 660`) (`PAR01-GAP-03`); reset doesn't sync Firebase Auth password (`PAR01-GAP-01`) |
| `verification_codes` | Auto-ID | `email` or `phone`, `code_hash` (SHA-256), `type` (`email`\|`phone`\|`password_reset`), `created_at` (ISO), `expires_at` (ISO, +10m), `used`, `superseded?`, `used_at?`, `delivery_status`, `delivery_provider?` | Server-only; plaintext codes never persisted | No attempt counter (`PAR01-GAP-04`); compound `where(email, type, code_hash)` uses single-field indexes (small per-user sets) |
| `sessions` | `{session_id}` | `session_id`, `parent_id`/`user_id`, `token_hash` (SHA-256), `refresh_token_hash` (SHA-256), `access_expires_at`, `refresh_expires_at`, `revoked`, `revoked_at?`, `last_activity` | Created on login; rotated on refresh; revoked on logout | ISO vs Timestamp expiry check skipped for strings + naive local-time comparison (`login_service.py:641-645`); logout by `token_hash` fails after rotation (`PAR01-GAP-06`) |
- **Local device storage (Flutter):**
  - `FlutterSecureStorage` (`secure_session_storage.dart`): `parent.token`, `parent.refresh_token`, `parent.actor_id`, `parent.display_name`, `parent.is_student=false`, `parent.obtained_at`, `parent.expires_in` (distinct from `child.*`).
  - Never write tokens to `SharedPreferences`, logs, analytics, or crash reports.
  - Web uses per-tab session-bound credentials (`per-tab-auth-v4`) so multiple tabs/roles don't overwrite each other.

---

## H. Flutter Implementation Specification (No Code)

- **Fix `AuthInterceptor` route classification (`PAR01-GAP-03`, `PAR01-GAP-06`):**
  - **Remove `path.contains('/verify/')` from `isPublicRoute`.** Only `/verify/email/confirm` and `/verify/phone/confirm` are public; `/verify/email/send` and `/verify/phone/send` **must carry the Bearer token**.
  - Explicitly whitelist public auth paths: `/api/auth/login/*`, `/api/auth/register/*`, `/api/auth/token/refresh*`, `/api/auth/password/forgot`, `/api/auth/password/reset`, `/verify/*/confirm`, `/health`.
  - Only attempt silent refresh when the failed request **actually sent a Bearer token** (`sentHeader != null`) and is not a public auth endpoint.
- **Add password-reset methods (`PAR01-GAP-02`):**
  - Add `forgotPassword(String email)` → `POST /api/auth/password/forgot` and `resetPassword({email, code, newPassword})` → `POST /api/auth/password/reset` to `AuthRemoteDataSource` / `SessionRepository`.
  - Replace the static `ParentForgotPasswordPage` stub with the 2-step flow in §E.5.
- **Fix registration → verification handoff (`PAR01-GAP-03`):**
  - Choose one explicit contract with the backend:
    - **Option A (recommended):** Keep `/register/simple` returning `201` → immediately call `loginWithEmail` to obtain a session → **always** navigate to `/parent/verify-email?email=...` (do **not** skip to onboarding) → send & confirm email code → then `/parent/onboarding/preferences`.
    - **Option B:** Return short-lived `verification_required` session tokens from registration.
  - Align Firestore email field (`email_address` vs `email`) in backend registration/login/refresh so profile lookups and refreshed JWT email claims are consistent.
- **Wire Phone OTP & Google Sign-In (optional parity, `PAR01-GAP-05`):**
  - Add segmented `Email` | `Phone OTP` tabs on `ParentLoginPage` using existing `SessionRepository.loginWithPhone` + `/verify/phone/send` + `/verify/phone/confirm`.
  - Before adding `google_sign_in`, check `Android_App/pubspec.yaml` and Firebase Android/iOS OAuth client configuration (`google-services.json` / `GoogleService-Info.plist`).
- **Onboarding-aware post-login routing (`PAR01-GAP-05`):**
  - After `loginWithEmail`/`Phone`/`Google`, call `OnboardingRepository.getStatus()` (`GET /api/onboarding/status`) and route to the first incomplete wizard step or `/parent/dashboard`.
- **Harden backend auth (coordinate as P0/P1 prerequisites):**
  - In `reset_password_with_code` (`verification_service.py:489-501`): update Firebase Auth password (`auth_client.update_user(uid, password=new_password)`) when Firebase Auth is enabled **and** revoke all active `sessions` for `uid` (`revoked: true, revoked_reason: "password_reset"`).
  - Normalize `login_router.py` invalid-credential and missing-profile responses to a uniform **`401 "Invalid email or password"`** (`PAR01-GAP-04`).
  - Add per-code `attempts` counter (e.g., max 5 attempts → invalidate code) on `confirm_*` and `reset_password_with_code`, plus per-IP/email login throttling (`PAR01-GAP-04`).
  - Make `refresh_expires_at` parsing timezone-aware for both ISO strings and Timestamps, and revoke sessions by `session_id`/`parent_id` on logout rather than only the current `token_hash` (`PAR01-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P0/P1):** Update Firebase Auth password + revoke all parent sessions in `reset_password_with_code`; normalize login failures to uniform `401`; add OTP/reset attempt caps & login throttling; fix `email`/`email_address` consistency and timezone-aware refresh expiry & session-id logout | Secure, enumeration-safe auth with no post-reset lockout (`PAR01-GAP-01/03/04/06`) | `PAR-00` |
| 2 | **Flutter:** Fix `AuthInterceptor` public-route list (remove blanket `/verify/` skip; exclude `/password/*` & `/verify/*/confirm`; refresh only when Bearer was sent) | `/verify/email/send` & `/verify/phone/send` carry Bearer; no refresh loops on public `401`s (`PAR01-GAP-03/06`) | `PAR-00` |
| 3 | **Flutter:** Add `forgotPassword`/`resetPassword` to `AuthRemoteDataSource` & `SessionRepository`; replace static `ParentForgotPasswordPage` with 2-step code + new-password flow | Working self-service password reset (`PAR01-GAP-02`) | Steps 1–2 |
| 4 | **Flutter:** Fix `ParentRegisterPage` → login → **mandatory** `VerifyEmailPage` → onboarding handoff; map duplicate email/phone `400`s to inline field errors | Verified parent emails before onboarding (`PAR01-GAP-03`) | Steps 1–2 |
| 5 | **Flutter:** Add onboarding-status check after login (resume incomplete wizard vs. dashboard); optionally add Phone-OTP & Google login tabs after checking `pubspec.yaml`/Firebase config | Returning & partially-onboarded parents land in the right place (`PAR01-GAP-05`) | Step 4 |
| 6 | **Theme & a11y:** Apply Light Lavender Luxury split-screen auth layout, password-manager autofill hints, 6-box OTP input, ≥48 dp targets & live-region errors | Consistent, accessible auth across phone & tablet | Phase 5 theme |
| 7 | **Execute full test matrix (§J)** against isolated Firebase Auth + test Firestore (`TESTING_MODE=false`) | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Register new parent (`register/simple`) → auto-login → verify email → onboarding | **Positive E2E** | `201` → `200` login → `/verify/email/send` returns `200` (Bearer attached) → confirm `200` → `parents/{uid}.email_verified == true` → wizard opens (`PAR01-GAP-03`) |
| Duplicate email or `+91` mobile registration | **Negative** | `400` with inline field error; no duplicate Firebase/Firestore user created |
| Invalid mobile (`12345`, `5123456789`, landline) | **Validation** | Client & server reject; must normalize to `+91[6-9]\d{9}` |
| Valid login → check `GET /api/onboarding/status` | **Routing** | Incomplete onboarding → wizard step; complete → `/parent/dashboard` (`PAR01-GAP-05`) |
| Wrong password for existing email vs. unknown email | **Enumeration (P1)** | **Identical `401 "Invalid email or password"`** for both (never `404`) (`PAR01-GAP-04`) |
| 6+ wrong OTP/reset-code guesses | **Brute force (P1)** | Code invalidated after max attempts (e.g., 5); even correct code requires resend (`PAR01-GAP-04`) |
| Forgot password → request code → reset password → log in with new password | **Reset E2E (P0/P1)** | Flutter calls real endpoints (no "unsupported" stub); **both** Firebase Auth and Firestore updated; new password logs in successfully; old password fails (`PAR01-GAP-01/02`) |
| Active session on Device A → password reset from Device B | **Session revocation** | Device A's access & refresh tokens return `401` on next call (`PAR01-GAP-01`) |
| Forgot password for unregistered email | **Enumeration safety** | Same `200` message as registered email; no code created |
| Access token expires → 5 concurrent API calls | **Single-flight refresh** | Exactly **one** `/api/auth/token/refresh` call; all 5 requests retried with rotated token and succeed |
| Refresh token revoked/expired | **Auth failure** | `parent.*` secure-storage keys cleared; `SessionExpired(Role.parent)` → `/parent/login`; `child.*` session untouched |
| Logout after a token refresh | **Revocation (P2)** | `200` logout; both old and current tokens rejected afterward (`PAR01-GAP-06`) |
| `ENVIRONMENT=production` without SMTP/SMS configured | **Provider failure** | `/verify/*/send` & `/password/forgot` return `500` and invalidate created code — never echo `code`/`otp` in response |
| Airplane mode during login / register / reset | **Network failure** | Honest network error; no partial session saved; form values preserved |
| Phone `360×800` & tablet `1024×768`; password manager & screen reader | **UI / A11y** | Autofill works; OTP boxes labelled; Light Lavender glass theme; no overflow |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR01-GAP-01 (P0/P1 — Password reset locks out real-Firebase accounts & leaves sessions active):**
   - **Evidence:** `reset_password_with_code` (`verification_service.py:496-500`) updates only `parents/{uid}.password_hash`. `login_with_email` (`login_service.py:242-270`) checks Firestore `password_hash` **and** Firebase `signInWithPassword` when `FIREBASE_API_KEY` is set. Neither Firebase Auth password update nor session revocation occurs on reset.
   - **Impact:** After reset with real Firebase Auth, both old and new passwords fail (`401`); stolen refresh tokens remain valid for 30 days.
2. **PAR01-GAP-02 (P1 — Flutter Forgot Password falsely claims backend lacks password reset):**
   - **Evidence:** `parent_forgot_password_page.dart:10-87` renders static `"Password Reset Not Available — Self-service password reset is not supported by the backend service"` with zero API calls, while `login_router.py:1164-1201` implements `/api/auth/password/forgot` and `/password/reset`.
   - **Impact:** Parents cannot recover their accounts in Flutter despite working backend endpoints.
3. **PAR01-GAP-03 (P1 — Email/phone verification broken by interceptor & registration handoff; email field mismatch):**
   - **Evidence:** `AuthInterceptor.onRequest` (`auth_interceptor.dart:31-35`) treats `/verify/` as public and omits Bearer, while `/verify/email/send` & `/verify/phone/send` require `get_current_user` (`verification_router.py:70`). `/register/simple` returns no tokens (`simple_register_service.py:108-114`); `ParentRegisterPage` (`parent_register_page.dart:311-320`) skips verification on login success or lands on `VerifyEmailPage` without a session (`verify_email_page.dart:75-76`). `register_user_simple` stores `email_address` (`line 94`) while `login_service.py:218, 660` queries/reads `email`.
   - **Impact:** Verification sends always fail `401`; parents skip verification or get stuck; fallback login lookup & refreshed JWT email claims miss simple-registered emails.
4. **PAR01-GAP-04 (P1 — Brute-force & account-enumeration exposure):**
   - **Evidence:** No attempt counter/lockout in `confirm_email_verification`, `confirm_phone_otp`, or `reset_password_with_code`; no login throttling in `login_service.py`; `login_router.py:181-185` maps `"not found"` (including `"Parent profile not found. Please register first."` at `login_service.py:294`) to `404` vs `401`; `send_phone_otp` (`verification_service.py:510-582`) lacks the account-existence check used for email.
   - **Impact:** 6-digit phone OTPs and passwords can be brute-forced; registered parent emails can be enumerated.
5. **PAR01-GAP-05 (P2 — Phone/Google login unwired in UI & post-login skips onboarding check):**
   - **Evidence:** `ParentLoginPage` (`parent_login_page.dart:95`) calls only `loginWithEmail` and routes straight to `/parent/dashboard` (`lines 205, 232`); `SessionRepository.loginWithPhone`/`loginWithGoogle` and `ParentRemoteDataSource.registerWithEmail/Phone/Google` have no UI callers.
   - **Impact:** Alternate sign-in methods are unreachable; parents who abandoned onboarding land on an empty dashboard.
6. **PAR01-GAP-06 (P2 — Refresh & logout session edge cases):**
   - **Evidence:** `refresh_access_token` (`login_service.py:641-645`) skips `refresh_expires_at` validation for ISO strings and compares naive local `datetime.fromtimestamp` to `utcnow()`; `logout` (`lines 744-750`) looks up by `token_hash`, failing (`401`) if called with a pre-refresh access token; `AuthInterceptor.onError` (`auth_interceptor.dart:58`) refreshes on any `401`.
   - **Impact:** Timezone-sensitive expiry checks, spurious refresh calls, and failed logout revocation after rotation.

### Recommendations (Not Confirmed Bugs)
- Prefer `/register/parent/email` (or make `/register/simple` require verification) as the single canonical registration path so `language`, `email_verified`, and field names (`email`, `mobile_number`) stay consistent.
- Never return plaintext `code`/`otp` outside explicitly non-production builds; add a CI assertion that `ENVIRONMENT=production` responses never contain `code` or `otp`.
- Keep parent and student sessions strictly isolated (`parent.*` vs `child.*` secure-storage keys and per-tab web credentials) so logging out of one role never terminates the other.
