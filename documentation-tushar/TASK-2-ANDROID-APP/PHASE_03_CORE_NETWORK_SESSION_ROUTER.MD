# PHASE 03 — Core Infrastructure: Network, Session & Router

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The app-wide spine: Dio client with Bearer injection + 401 refresh, typed error model, role-isolated secure sessions, and GoRouter with strict role guards (fixes the guard defects called out in `ANALYSIS.MD` §5.1 / GAP-033).
**Prerequisites:** Phases 01–02.
**Estimated effort:** 2 days.

---

## Task 3.1 — ApiError + ApiResult

**Subtasks**

1. `lib/core/network/api_error.dart` — `AppError {code, message, details, requestId, statusCode}` with known codes: `network`, `unauthenticated`, `forbidden`, `not_found`, `validation`, `rate_limited`, `server`, `unknown`, `maintenance_mode`.
2. `api_error_mapper.dart` — `mapDioException(DioException)`:
   - `connectionError/connectionTimeout` → `network`
   - 401 → `unauthenticated`; 403 → `forbidden` (parse backend `error.code` — e.g. `MAINTENANCE_MODE` per Phase 08 of Task-1); 404 → `not_found`; 409 → conflict (use `error.code`); 422 → `validation` (carry field errors); 429 → `rate_limited` (read `Retry-After` header); 5xx → `server`.
   - Always prefer the backend envelope `{"error": {code, message, details, request_id}}` over generic text.
3. `api_result.dart` — sealed `ApiResult<T>` with `ApiSuccess(data)` / `ApiError(error)`; extension `.when(...)`.

**Files:** `lib/core/network/{api_error.dart, api_error_mapper.dart, api_result.dart}`.

**Test:** `test/core/network/api_error_mapper_test.dart` — table-driven: every DioException type + every backend envelope code maps correctly.
**Expected output:** Green.

---

## Task 3.2 — Dio client + auth interceptor

**Subtasks**

1. `lib/core/network/api_client.dart`:
   - `dioProvider` — `BaseOptions(baseUrl: AppConfig.baseUrl, connectTimeout: 30 s, receiveTimeout: 60 s, headers: {Accept: application/json})`.
   - `authInterceptor` — onRequest: read current role's access token from `SessionManager` (Task 3.3) and set `Authorization: Bearer ...`; onError 401: single-flight refresh via `SessionManager.refreshToken()`, then retry original request once with the new token; if refresh fails → clear session, emit a `sessionExpired` event through a `StreamController` the router listens to.
   - Log interceptor in debug only (request line + status; never bodies with tokens).
2. Handle `Idempotency-Key` header support: expose `extra: {'idempotencyKey': ...}` copied into headers by the interceptor.

**Files:** `lib/core/network/api_client.dart`, `lib/core/network/auth_interceptor.dart`.

**Test:** `test/core/network/auth_interceptor_test.dart` with mocked Dio + SessionManager:
- request carries token; 401 triggers exactly one refresh then retries once (single-flight: two concurrent 401s → one refresh call);
- refresh failure → session cleared + `sessionExpired` emitted, original request not resolved;
- idempotency key lands in headers.
**Expected output:** Green.

---

## Task 3.3 — Session manager (role-isolated, secure)

**Subtasks**

1. `lib/core/session/session_model.dart` — `Session {token, refreshToken, role (parent|student), parentId?, childId?, email?, name?, expiresAt}` with JSON (de)serialization.
2. `lib/core/session/session_manager.dart` — `flutter_secure_storage` keys namespaced per role: `eklavya.session.parent`, `eklavya.session.student`; `shared_preferences` for non-secret UI prefs. API: `saveSession`, `getSession(role)`, `activeRole`, `setActiveRole`, `clear(role)`, `clearAll`, `refreshToken()` (calls `POST /api/auth/token/refresh` with the role's refresh token; on success updates stored token; rotation → replace both tokens).
3. `session_providers.dart` — `sessionManagerProvider`, `sessionChangesProvider` (StreamProvider) so the router and UI react to login/logout/expiry.
4. Role isolation invariant: a student session never satisfies a parent route and vice versa (tested).

**Files:** `lib/core/session/{session_model.dart, session_manager.dart, session_providers.dart}`.

**Test:** `test/core/session/session_manager_test.dart`:
- save/get/clear round-trip per role; both roles coexist isolated;
- refresh success replaces tokens (and old refresh token is gone);
- secure-storage failure (mocked throw) → `clearAll` + error event, never a silent null session.
**Expected output:** Green.

---

## Task 3.4 — GoRouter with strict role guards

**Subtasks**

1. `lib/router/routes.dart` — all path/name constants (extend as phases land):
   ```
   /welcome, /parent/register, /parent/login, /parent/forgot-password,
   /parent/verify-email, /parent/verify-phone, /parent/dashboard,
   /parent/reports, /parent/goals, /parent/schedule-test, /parent/scheduled-tracker,
   /parent/assignments, /parent/billing, /parent/settings, /parent/children/...,
   /auth/login-child, /child/dashboard, /child/tests/:testId/instructions,
   /child/tests/:testId/runner, /child/tests/:testId/submission,
   /child/analytics/processing/:testId, /child/results/detail/:analyticsId,
   /child/schedule, /schedule/day/:dayNumber, /child/mentor, /child/pyq,
   /child/tests/custom/step1|step2, /child/tests/custom/:testId/runner,
   /child/revision, /child/tools, /child/ai-hub, /parent/subscription,
   /dev/design-system
   ```
2. `lib/router/app_router.dart` — `appRouterProvider` with `redirect`:
   - Parse target + required role from route metadata (`RouteRole.public|parent|student`).
   - No session for a protected route → that role's login page (deep-link preserved in `from` query).
   - **Role check is strict** (fixes GAP-033/F012): parent routes require `activeRole == parent` **and** a valid parent session; student routes likewise. A student session hitting `/parent/*` → `/auth/login-child`'s counterpart redirect (send to parent login with notice) and vice versa.
   - Public routes (`/welcome`, logins): if that role already authenticated → its dashboard.
   - Listen to `sessionChangesProvider`: on logout/expiry → `context.go` role login.
3. Shell routes: `ShellRoute` for student bottom-nav shell and parent bottom-nav shell (built in Phase 02 `app_shell.dart`).

**Files:** `lib/router/{routes.dart, app_router.dart}`.

**Test:** `test/router/app_router_test.dart` — matrix over (target route × stored session):
- unauthenticated + `/parent/dashboard` → `/parent/login?from=...`
- student session + `/parent/dashboard` → `/parent/login` (strict — the old bug)
- parent session + `/child/dashboard` → `/auth/login-child`
- authenticated + its login page → its dashboard
- public `/welcome` passes
- session-expired event redirects to login
**Expected output:** All 20+ matrix cases green.

---

## Task 3.5 — app.dart + main.dart wiring

**Subtasks**

1. `app.dart` — `ConsumerWidget` building `MaterialApp.router` with `eklavyaTheme`, router from `appRouterProvider`, `useInheritedMediaQuery` off, builder wrapping every page in `GlassPageBackground` via `AppShell` default.
2. `main.dart` — `WidgetsFlutterBinding.ensureInitialized()`, load `SharedPreferences`, `AppConfig.fromEnvironment()`, `runApp(ProviderScope(child: EklavyaApp()))`; global `FlutterError.onError` logging via `core/logging`.
3. `core/logging/app_logger.dart` — thin wrapper (debug prints tagged `eklavya/`, release = no-op).

**Files:** `lib/main.dart`, `lib/app.dart`, `lib/core/logging/app_logger.dart`.

**Test:** widget test — app boots to `/welcome` with no session; theme primary color == `#8B5CF6`.
**Expected output:** Green.

---

## Phase 03 test files

`test/core/network/*_test.dart`, `test/core/session/*_test.dart`, `test/router/app_router_test.dart`, `test/app_test.dart`.

## Expected Output of Phase 03

1. Fully wired network/session/router spine with strict role isolation.
2. Single-flight refresh + honest error mapping + session-expiry navigation.

## Definition of Done

- [ ] 401 → exactly one refresh + one retry; failure logs out.
- [ ] Parent/student route cross-access blocked both directions.
- [ ] Backend error envelope codes surface intact to the UI layer.
- [ ] `flutter analyze` baseline not exceeded.
