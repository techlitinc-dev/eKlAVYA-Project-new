# Student Module — Authentication & Session Lifecycle

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Authentication, JWT Refresh & Session Isolation |
| **Persona** | Student (`role: "student"`, `is_student: true`) |
| **Module ID** | `STU-01` |
| **Priority** | **P0** |
| **Dependencies** | `STU-00` (`00_STUDENT_OVERVIEW.md`); Master `AUTHENTICATION_AND_AUTHORIZATION.md`; Shared `AUTHENTICATION.md` & `API_CLIENT_AND_INTERCEPTORS.md` (Phase 5) |
| **Current implementation status** | **Web:** Fully implemented · **Backend:** Fully implemented · **Flutter:** **Partially implemented** (login, single-flight refresh, role-isolated storage & logout work; **username regex mismatch** blocks `+`/`-` credentials accepted by backend; no student self-service password reset by design) |
| **Source files analysed** | `Backend/routers/login_router.py`, `Backend/models/login_models.py`, `Backend/services/{login_service,token_service}.py`, `Backend/middleware/{auth_middleware,testing_auth}.py`, `Frontend_Website/src/pages/LandingAndAuth.tsx`, `Android_App/lib/features/auth/presentation/pages/child_login_page.dart`, `Android_App/lib/features/auth/presentation/controllers/child_login_controller.dart`, `Android_App/lib/features/auth/data/datasources/auth_remote_data_source.dart`, `Android_App/lib/features/auth/data/repositories/session_repository_impl.dart`, `Android_App/lib/features/auth/data/dto/auth_dtos.dart`, `Android_App/lib/core/session/{session,session_manager,secure_session_storage,session_scope,session_events}.dart`, `Android_App/lib/core/network/auth_interceptor.dart`, `Android_App/lib/router/app_router.dart` |

---

## B. Module Purpose

- **Why it exists:** Authenticates a student using credentials provisioned by their parent, establishes an isolated 24-hour access / 30-day refresh JWT session in encrypted device storage, silently rotates expired tokens, and revokes sessions on logout without disturbing a parent's session on the same device.
- **Problem it solves:** Prevents credential leakage, infinite refresh loops, cross-role session overwriting, and account enumeration on failed logins.
- **Who uses it:** Students signing in on Android/iOS (and shared family devices where a parent may also be signed in).
- **Expected outcome:** Valid student credentials land on `/child/dashboard`; expired access tokens refresh transparently once; invalid/revoked sessions return cleanly to `/auth/login-child`.

---

## C. Existing Application Analysis

### C.1 Account Provisioning (Prerequisite)
Students **cannot self-register**. An authenticated parent creates the student account via:
- `POST /api/parent/children/create` (`StudentAccountCreateRequest`: `name`, `username`, `password`, `email?`, `age`, `grade`, `current_level`), or
- `POST /api/onboarding/child` (`ChildProfileRequest`).
Backend creates a Firebase Auth user (auto-generating `*@mentor-ai.local` when username-only), stores the bcrypt password hash in `children/{child_id}`, and appends `child_id` to `parents/{parent_id}.children`.

### C.2 React Web Reference
- `Frontend_Website/src/pages/LandingAndAuth.tsx` (`mode === 'student_login'`):
  - Optional Student Name + Student Email + Password; calls `POST /api/auth/login/child`.
  - Explains that duplicate display names are allowed because email/username uniquely identifies the account.

### C.3 Existing Flutter Implementation
- **Screen:** `ChildLoginPage` (`Android_App/lib/features/auth/presentation/pages/child_login_page.dart`), route `/auth/login-child` (`AppRoutes.childLogin`).
  - Fields: Student Name (optional), Student Email or Username, Password (obscured toggle).
  - Listens to `childLoginControllerProvider`: on `isSuccess && isStudent` → `context.go(AppRoutes.childDashboard)`.
  - Back actions → `context.go(AppRoutes.parentWelcome)`.
- **Controller & validation:** `ChildLoginController` + `ChildLoginValidators` (`child_login_controller.dart`):
  - `validateUsername`: required, 3–100 chars, regex `^[a-zA-Z0-9_@.]+$`.
  - `validatePassword`: required, 8–50 chars, ≥ 1 letter + ≥ 1 digit.
  - `submit()`: calls `_repository.loginChild(username.trim(), password, name: ...)`, then **wipes `password: ''` from state** on success.
  - Maps `401` → generic `"Invalid username or password"`; `0` → network message; `500` → server error message.
- **Repository:** `SessionRepositoryImpl.loginChild` (`session_repository_impl.dart:183-214`):
  - Splits input by `'@'`: sends `email` if it contains `@`, otherwise `username`.
  - `_validateAndCreateSession` requires non-empty `token`, `refresh_token`, `child_id` (or `student_id`), and `is_student == true`.
  - Persists via `_manager.saveChildSession(session)`.
- **Session storage (`core/session/`):**
  - `SessionManagerImpl` caches `_cachedParent` and `_cachedChild` separately; persists `active_role` (`PARENT`/`CHILD`) in `SharedPreferences`.
  - `SecureSessionStorage` stores `token`, `refresh_token`, `actor_id`, `display_name`, `is_student`, `obtained_at`, `expires_in` in `FlutterSecureStorage` under `${role.storagePrefix}.*`.
  - Corrupt/missing numeric fields → clears only that role's keys and returns `null`.
  - `clear(Role.child)` removes child keys; if child was active and a parent session exists, switches active scope to `Role.parent`.
- **Token refresh (`core/network/auth_interceptor.dart`):**
  - Uses bare `refreshDioProvider` → `POST /api/auth/token/refresh/child` with `{ "refresh_token": ... }`.
  - `_inFlightRefreshes[Role.child]` deduplicates concurrent `401`s (single-flight).
  - Persists rotated pair via `sessionManager.updateTokens(...)` before retrying once (`extra['is_auth_retry'] = true`).
  - On refresh failure: `_manager.clear(Role.child)` + `SessionEventBus.emit(SessionExpired(Role.child))`.
- **Logout (`SessionRepositoryImpl.logout(Role.child)`):**
  - Calls `POST /api/auth/logout/child` (best-effort), then in `finally` always calls `_manager.clear(Role.child)` and emits `LoggedOut(Role.child)`.

### C.4 Backend Business Logic
- `login_router.py` (`/login/child`, `/token/refresh/child`, `/logout/child`, `/me/child`) → `login_service.py` + `token_service.py`.
- Access token claims: `child_id`, `student_id`, `username`, `is_student: true`, `name?`, `jti`, `iat`, `exp` (86400s), `type: "access"` (HS256).
- Refresh token claims: `child_id`, `student_id`, `username`, `is_student: true`, `iat`, `exp` (2592000s), `type: "refresh"`.
- Session stored in `sessions/{sha256(access_token)[:32]}` with `revoked: false`; `assert_token_not_revoked` fails closed on store errors and rejects missing session records in production.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Student login (username or email) | Authenticate with parent-set credentials | Enter username/email + password → Sign In | `200` → save child session → `/child/dashboard` | Fully implemented | `POST /api/auth/login/child` | Public endpoint; active child profile | Flutter regex rejects `+`/`-` allowed by backend (STU01-GAP-01) |
| Optional display name | Personalize greeting | Enter Student Name (optional) | Sent as `name`; duplicate names allowed | Fully implemented | `ChildLoginRequest.name` | Public | — |
| Show/hide password | Toggle password visibility | Tap eye icon | Obscures/unobscures text | Fully implemented | None | Local UI | — |
| Client validation | Catch invalid input before network | Type / submit | Inline errors; no API call when invalid | **Broken / inconsistent** | Mirrors `ChildLoginRequest` | Local UI | Regex missing `+` and `-`; max 100 chars client-only |
| Session persistence | Survive app restart | Relaunch app | Reads encrypted child session; validates expiry | Fully implemented | `GET /api/auth/me/child` | Student JWT | — |
| Silent token refresh | Rotate expired 24h access token | Any API call after 24h | Single-flight refresh + retry once | Fully implemented | `POST /api/auth/token/refresh/child` | Refresh JWT (30d) | No proactive pre-expiry refresh yet |
| Logout (role-isolated) | End student session | Tap Sign Out → confirm | Revokes server session; clears child keys only | Fully implemented | `POST /api/auth/logout/child` | Student JWT | — |
| Student self-service password reset | Reset forgotten student password | Tap "Forgot password?" | **Not available for students** — parent resets via child profile update | Not implemented (by design) | `PUT /api/onboarding/child/{child_id}` (parent JWT) | Parent only | Must show "Ask your parent to reset your password" guidance |

---

## E. Screen-by-Screen Documentation

### E.1 `ChildLoginPage` (`/auth/login-child`)
1. **Screen name & purpose:** `ChildLoginPage` — authenticates a student and establishes a `Role.child` session.
2. **Entry point:** `/welcome` → "Student Login", or GoRouter redirect from any protected `/child/*` route when unauthenticated.
3. **Navigation destinations:**
   - Success → `/child/dashboard` (`context.go`).
   - Back arrow / "Back to Role Selection" → `/welcome`.
4. **UI layout:**
   - Transparent `AppBar` titled `Student Sign-In` with back button.
   - Centered school icon badge, `Welcome Back!` headline, subtitle explaining parent-provisioned credentials.
   - Optional `ErrorState` banner (`Sign-In Failed`).
   - `GlassCard` form with 3 `GlassTextField`s + helper caption about duplicate names.
   - Primary `GlassButton` (`Sign In as Student`, `isLoading: state.isSubmitting`).
   - `TextButton` back to role selection.
5. **Buttons & actions:** Show/hide password, Sign In, Back.
6. **Forms & validation rules:**
   | Field | Required | Rules (existing Flutter) | Rules (backend `ChildLoginRequest`) | Proposed fix |
   |---|---|---|---|---|
   | Student Name | No | Trimmed; `null` if empty | Optional string | Keep |
   | Username / Email | Yes | Trimmed; 3–100 chars; `^[a-zA-Z0-9_@.]+$` | ≥ 3 chars; `^[a-zA-Z0-9_@.+-]+$` (or valid email syntax if `email` field used) | **Align regex to `^[a-zA-Z0-9_@.+-]+$`** |
   | Password | Yes | 8–50 chars; ≥ 1 letter & ≥ 1 digit | Identical (`login_models.py:520-549`) | Keep |
7. **Loading state:** Submit button shows spinner and disables taps while `isSubmitting == true`; fields remain visible.
8. **Empty state:** Initial form with empty fields and disabled/validated submit.
9. **Error state:** Inline `usernameError`/`passwordError` for validation; banner for `401` (`Invalid username or password`), network (`Unable to connect...`), `500`, or `422` detail.
10. **Success state:** Password wiped from controller state; encrypted session saved; `ref.listen` navigates to `/child/dashboard`.
11. **Responsive & accessibility:**
    - Phone: single-column scrollable form (`SingleChildScrollView`) so keyboard never hides the submit button (`windowSoftInputMode="adjustResize"`).
    - Tablet (`≥840px`, proposed): centered card (`maxWidth: 480`) or split-screen showcase matching web `AuthSplitLayout`.
    - Semantics: labels bound to fields; eye toggle tooltip (`Show password` / `Hide password`); error banner `liveRegion`; ≥48dp targets.
12. **API calls triggered:** `POST /api/auth/login/child` (only when `validateAll()` passes).
13. **Permission requirements:** Public route; redirects to `/child/dashboard` if an unexpired student session already exists (`resolveChildRedirect`).

### E.2 Session Expiration & Logout Confirmation (Cross-Screen Behavior)
- **Session expired:** `SessionExpirationController` listens to `SessionEventBus`; on `SessionExpired(Role.child)` shows a non-blocking message ("Session expired. Please sign in again.") and routes to `/auth/login-child`.
- **Logout:** Triggered from `ChildDashboardPage` app-bar Sign Out (and proposed Student Settings in `STU-03`). Must call `SessionRepository.logout(Role.child)` and navigate to `/welcome` (or `/auth/login-child`).

---

## F. API Documentation

### F.1 `POST /api/auth/login/child`
- **Auth / role:** OPEN (no Bearer token).
- **Headers:** `Content-Type: application/json`
- **Request body (`ChildLoginRequest`):**
  ```json
  {
    "username": "rahul123",
    "email": null,
    "name": "Rahul Sharma",
    "password": "SecurePass123"
  }
  ```
  *(Flutter sends `email` instead of `username` when the identifier contains `@`.)*
- **Success `200` (`LoginResponse`):**
  ```json
  {
    "token": "<hs256_access_jwt>",
    "refresh_token": "<hs256_refresh_jwt>",
    "parent_id": null,
    "email": "rahul@example.com",
    "phone": null,
    "name": "Rahul Sharma",
    "expires_in": 86400,
    "student_id": "child_abc123",
    "child_id": "child_abc123",
    "username": "rahul123",
    "is_student": true,
    "message": null
  }
  ```
- **Errors:** `401` invalid credentials; `404` child profile not found; `422` validation error (`detail` list); `500` safe internal error.

### F.2 `POST /api/auth/token/refresh/child`
- **Auth:** OPEN (uses bare `refreshDioProvider`).
- **Request body (`TokenRefreshRequest`):** `{ "refresh_token": "<student_refresh_jwt>" }`
- **Success `200` (`TokenResponse`):** `{ "token": "<new_access_jwt>", "refresh_token": "<new_refresh_jwt>", "expires_in": 86400 }`
- **Errors:** `401` expired/invalid/revoked/non-student refresh token; `422` empty token.

### F.3 `POST /api/auth/logout/child`
- **Auth:** Student Bearer JWT (`Authorization: Bearer <token>`).
- **Request body:** None.
- **Success `200` (`LogoutResponse`):** `{ "message": "Logged out successfully" }`
- **Errors:** `401` missing/invalid token (client still clears local session in `finally`).

### F.4 `GET /api/auth/me/child`
- **Auth:** Student Bearer JWT.
- **Success `200`:** Child profile dictionary from `children/{child_id}` (excludes `password_hash`).
- **Errors:** `401` invalid/expired/revoked token; `404` profile not found.

### F.5 Token Refresh & Revocation Sequence

```mermaid
sequenceDiagram
    autonumber
    participant UI as ChildLoginPage / Dashboard
    participant Ctrl as ChildLoginController / AuthInterceptor
    participant Repo as SessionRepositoryImpl
    participant Store as SecureSessionStorage
    participant API as FastAPI /api/auth/*
    participant FS as Firestore (children, sessions)

    UI->>Ctrl: submit(username, password)
    Ctrl->>Ctrl: validateAll()
    Ctrl->>Repo: loginChild(...)
    Repo->>API: POST /api/auth/login/child
    API->>FS: Verify bcrypt hash in children/{id}
    API->>API: Sign HS256 access (24h) + refresh (30d)
    API->>FS: Write sessions/{sha256(access)[:32]} revoked=false
    API-->>Repo: 200 LoginResponse
    Repo->>Repo: Validate child_id & is_student == true
    Repo->>Store: writeSession(Role.child, session)
    Repo-->>UI: ApiSuccess(Session) -> /child/dashboard

    Note over UI,API: Access token expires after 24h
    UI->>API: GET /api/hermes/today (expired JWT)
    API-->>UI: 401
    UI->>Ctrl: AuthInterceptor.onError(401)
    Ctrl->>API: POST /api/auth/token/refresh/child (bare Dio)
    API->>FS: Verify refresh JWT + session not revoked; rotate hashes
    API-->>Ctrl: 200 { token, refresh_token, expires_in }
    Ctrl->>Store: updateTokens(Role.child, ...)
    Ctrl->>API: Retry original GET with new Bearer token
    API-->>UI: 200 OK
```

---

## G. Database Documentation

| Collection | Document / fields | Operation | Ownership & security |
|---|---|---|---|
| `children` | `{child_id}`, `username`, `email`, `password_hash` (bcrypt), `name`, `parent_id`, `grade`, `target_exam` | Read on `/login/child` & `/me/child`; password hash updated by parent | Student reads own profile only; never exposed to client |
| `sessions` | `{sha256(token)[:32]}`: `parent_id` (uid), `token_hash`, `refresh_token_hash`, `revoked`, `created_at`, `access_expires_at`, `refresh_expires_at`, `last_activity` | Insert on login; update on refresh/logout; read on every protected request | Server-only; revocation check fails closed |
| `parents` | `{parent_id}.children[]` | Read to resolve linked children for parent scope | Never modified by student login |

*Direct client Firestore access is denied by `firestore.rules`.*

---

## H. Flutter Implementation Specification (No Code)

- **Screen:** Keep `ChildLoginPage`; add a helper caption under the form: *"Forgot your password? Ask your parent to reset it from the Parent Portal."*
- **Validators:** Update `ChildLoginValidators._usernameRegex` from `^[a-zA-Z0-9_@.]+$` to `^[a-zA-Z0-9_@.+-]+$` to match `Backend/models/login_models.py:516`. Keep 8–50 char password rule.
- **DTOs (`auth_dtos.dart`):** Reuse `ChildLoginRequest`, `LoginResponse`, `TokenRefreshRequest`, `TokenResponse`, `LogoutResponse`.
- **Repository:** Reuse `SessionRepositoryImpl.loginChild`, `refresh(Role.child)`, `restoreProfile(Role.child)`, `logout(Role.child)`.
- **Session & RBAC:** Keep `SessionManagerImpl` + `SecureSessionStorage` role prefixes; when adding SuperAdmin in Phase 4, extend `Role` without changing `Role.child` storage keys.
- **Proactive refresh (recommended):** Before attaching a token in `AuthInterceptor.onRequest`, if `session.isExpired()` or expires within 5 minutes, run the same single-flight refresh so the user rarely sees a `401` round-trip.
- **Error handling:** Map `401` → generic invalid-credentials message; `422` → surface first field error; `0`/timeout → retryable network banner; never log passwords or tokens.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Align `ChildLoginValidators._usernameRegex` with backend (`+` and `-` allowed) | Usernames like `rahul-123` or `parent+child@mail.com` pass client validation | None |
| 2 | Add unit tests for `ChildLoginValidators` (boundary lengths 3/100, 8/50, letter+digit, symbols) | All valid/invalid cases pass | Step 1 |
| 3 | Verify `SessionRepositoryImpl.loginChild` splits email vs username and validates `is_student == true` | Parent-shaped or missing-token responses rejected as decode failure | Step 1 |
| 4 | Verify encrypted storage round-trip & corrupt-data recovery (`SecureSessionStorage.readSession`) | Corrupt `expires_in` clears only `Role.child`, leaves `Role.parent` intact | Step 3 |
| 5 | Add proactive refresh (< 5 min to expiry) inside existing single-flight guard | No burst of `401`s after 24h | Step 3 |
| 6 | Add "Forgot password? Ask your parent" helper text on `ChildLoginPage` | Clear recovery guidance without calling parent-only reset API | Step 1 |
| 7 | Add logout confirmation dialog on Student Dashboard / Settings | Confirm → revokes session → clears child keys → `/welcome` | Step 3 |
| 8 | Wire `SessionEventBus` listener to show "Session expired" snackbar on forced logout | Revoked refresh redirects cleanly to `/auth/login-child` | Step 5 |
| 9 | Port Light Lavender Luxury styling to `ChildLoginPage` (and tablet split-screen) | Visual parity with web `AuthSplitLayout`; AA contrast | Phase 5 theme |
| 10 | Run unit, widget & E2E auth tests on emulator + physical device | All §J criteria pass; zero tokens in `adb logcat` | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Login with valid username + password | Positive | `200`; session saved under child keys; navigates to `/child/dashboard` |
| Login with valid email + password | Positive | `email` sent in request body (`username: null`); succeeds |
| Username containing `-` or `+` (e.g. `rahul-123`, `a+b@mail.com`) | Positive (regression) | Passes Flutter validation and authenticates successfully |
| Duplicate student display names | Positive | Login succeeds because identity is username/email |
| Empty username / 2-char username | Negative | Inline error; **zero** network requests fired |
| Password < 8 chars, > 50 chars, or letters-only | Negative | Inline error; zero network requests fired |
| Wrong password / unknown username | Negative | Generic `Invalid username or password` banner; no session written |
| Expired access token + valid refresh token | Refresh | One `/token/refresh/child` call even with 5 concurrent `401`s; original request retried once |
| Expired/revoked refresh token | Auth failure | Child session cleared; `SessionExpired(Role.child)` emitted; redirected to login |
| Student login response missing `is_student: true` | Malformed response | Rejected as decode failure; no session persisted |
| Logout while parent session also exists on device | Role isolation | Child keys deleted; parent keys untouched; student token rejected (`401`) on subsequent API call |
| Backend offline during logout | Network failure | Local child session still cleared in `finally`; user returned to login |
| Corrupt `expires_in` in secure storage | Persistence recovery | Only child session cleared; app routes to login without crash |
| Logcat inspection during login/refresh/logout | Security | No password, access token, refresh token, or Authorization header printed |
| Phone 360×800 with keyboard open; tablet 768×1024 | Responsive / a11y | Submit button reachable without overflow; semantics & ≥48dp targets verified |
| E2E: Parent creates child → Student login → Dashboard → 24h refresh → Logout → re-login | E2E | Complete lifecycle passes against isolated FastAPI |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU01-GAP-01 (P2 — UI/backend validation mismatch):**
   - **Evidence:** `Android_App/lib/features/auth/presentation/controllers/child_login_controller.dart:11` uses `RegExp(r'^[a-zA-Z0-9_@.]+$')`, whereas `Backend/models/login_models.py:516` uses `r'^[a-zA-Z0-9_@.+-]+$'`. Flutter also enforces a 100-char max that the backend does not.
   - **Impact:** Valid student usernames/emails containing `+` or `-` are blocked on the Flutter login form before reaching the backend.
   - **Fix:** Update the Flutter regex (Step 1).
2. **STU01-GAP-02 (P2 — architecture):** Custom student JWT cannot call `/api/v1/*` when `TESTING_MODE=false` (`GAP-01`). Keep Student auth on canonical `/api/*` endpoints.
3. **STU01-GAP-03 (P3 — UX gap by design):** No student self-service password-reset endpoint exists; only parents can update child credentials. UI must state this explicitly rather than linking to the parent email-reset flow.

### Recommendations (Not Confirmed Bugs)
- Add proactive token refresh (< 5 minutes before expiry) inside the existing single-flight guard.
- On shared devices, after student logout, offer a one-tap "Switch to Parent" button when `SessionManager.getSession(Role.parent)` is non-null (parent must still re-enter credentials if their session expired).
- Never enable auto-login from a `devCode` or demo student shortcut in release builds.
