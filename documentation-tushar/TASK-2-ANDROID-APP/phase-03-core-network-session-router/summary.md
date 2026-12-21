# Phase 03 — Summary & Progress Tracker (`summary.md`)

**Workstream:** Task 2 — Android Application (Flutter)  
**Phase:** 03 — Core Infrastructure: Network, Session & Router ([`PHASE_03_CORE_NETWORK_SESSION_ROUTER.MD`](../PHASE_03_CORE_NETWORK_SESSION_ROUTER.MD))  
**Status:** **COMPLETED & Verified** (all Tasks 3.1–3.5 and Post-Task 3.5 Cleanup verified on `2026-12-18`; `flutter analyze` zero issues; `88/88` Phase 03 suite tests passing).

---

## 1. Phase 03 Progress Tracker

| Item | Description | Status | Key Deliverables |
|---|---|---|---|
| **Task 3.1** | `ApiError` (`AppError`) + `ApiResult` + `ApiErrorMapper` (`mapDioException`, `MAINTENANCE_MODE`, RFC 9110 `Retry-After`) | **COMPLETED** | `lib/core/network/{api_error.dart, api_error_mapper.dart, api_result.dart}`, `test/core/network/api_error_mapper_test.dart`, `test/core/api_error_mapper_test.dart` (`28/28` passing) |
| **Task 3.2** | `Dio` client (`dioProvider`) + `AuthInterceptor` + `Idempotency-Key` | **COMPLETED** | `lib/core/network/{api_client.dart, dio_provider.dart, auth_interceptor.dart}`, `test/core/network/auth_interceptor_test.dart` (`11/11` passing) |
| **Task 3.3** | Role-isolated secure `SessionManager` + `sessionChangesProvider` | **COMPLETED** | `lib/core/session/{session_model.dart, session.dart, session_scope.dart, secure_session_storage.dart, session_events.dart, session_manager.dart, session_providers.dart}`, `test/core/session/session_manager_test.dart`, `test/core/session_storage_test.dart` (`11/11` passing) |
| **Task 3.4** | `GoRouter` with strict role guards + Parent & Student `ShellRoute`s | **COMPLETED** | `lib/router/{routes.dart, app_router.dart}`, `test/router/app_router_test.dart`, `test/core/route_test.dart` (`33/33` passing) |
| **Task 3.5** | `app.dart`, `main.dart`, `AppLogger`, and startup wiring | **COMPLETED** | `lib/{app.dart, main.dart}`, `lib/core/logging/app_logger.dart`, `test/app_test.dart` (`5/5` passing) |
| **Cleanup** | Post-Task 3.5 issues (`GlassDialog` overflow, `GlassProgress` animation timeouts, `429` `Retry-After`, `app_flow_test.dart` lint) | **COMPLETED** | `glass_dialog.dart`, `api_error.dart`, `api_error_mapper.dart`, `integration_test/app_flow_test.dart`, feature tests (`0` analyzer issues) |

---

## 2. Task-by-Task Implementation Details

### Task 3.1 — `ApiError + ApiResult`
- `Android_App/lib/core/network/api_error.dart`: Implements `ApiError` (`AppError` typedef; `code`, `message`, `httpStatus`, `statusCode`, `retryAfterSeconds`, `retryAfter`, `requestId`, `type`, `details`, `isMaintenanceMode`, `isRateLimited`) and `ApiErrorType` (including `maintenanceMode`).
- `Android_App/lib/core/network/api_error_mapper.dart`: Implements `mapDioException` / `ApiErrorMapper.fromDioException()` and `fromResponse()` supporting all 3 backend envelopes (`{"error": {...}}`, `{"success": false, "error": {...}}`, FastAPI `{"detail": ...}`), preferring backend `error.code` / `error.message` / `error.request_id`, mapping `MAINTENANCE_MODE` (`403`/`503`) to `ApiErrorType.maintenanceMode`, and parsing RFC 9110 `Retry-After` delays (integer delta-seconds + IMF-fixdate/RFC 850/asctime HTTP-dates) on HTTP `429`/`503`.
- `Android_App/lib/core/network/api_result.dart`: Sealed `ApiResult<T>` (`ApiSuccess<T>` / `ApiFailure<T>`, `.when(...)`, `.map(...)`).

### Task 3.2 — `Dio` Client + Auth Interceptor
- `Android_App/lib/core/network/api_client.dart` (re-exported by `dio_provider.dart`): Configures `dioProvider` and `refreshDioProvider` with `AppConfig.baseUrl`, `connectTimeout: 30s`, `receiveTimeout: 60s`, `sendTimeout: 30s`, `'Accept': 'application/json'`, debug-only sanitized HTTP logging, and `ApiClient.idempotentOptions(key)`.
- `Android_App/lib/core/network/auth_interceptor.dart`: Copies `extra['idempotencyKey']` into `Idempotency-Key`, injects active-role Bearer tokens on non-public endpoints, coordinates single-flight `401` refresh + retry-once, and clears session + emits `SessionExpired(role)` on refresh failure.

### Task 3.3 — Session Manager
- `Android_App/lib/core/session/`: Role-isolated credentials persisted under `parent_session.*` / `child_session.*` in `FlutterSecureStorage` with `active_role` in `SharedPreferences`; `session_model.dart` exports `Session` (`role`, `parentId`, `childId`, `email`, `name`, `expiresAt`) and `Role` (`parent`, `child` / `Role.student`); `clearAll()`, single-flight `refreshToken()`, `sessionChangesProvider`, and fail-closed `SecureStorageFailure` → `clearAll()` + `SessionStorageError`.

### Task 3.4 — GoRouter with Strict Role Guards
- `Android_App/lib/router/{routes.dart, app_router.dart}`: `RouteRole` metadata, `resolveAppRedirect()` blocking cross-role access both ways (`GAP-033`), rejecting external open redirects, and preserving validated `?from=` deep links, `_RouterSessionRefreshNotifier` (`SessionManager.activeSession` + `SessionEventBus.events`), and `ParentShellPage` (`EklavyaAppShell`) alongside `ChildShellPage` (`ShellRoute`).

### Task 3.5 — `app.dart + main.dart` Wiring
- `Android_App/lib/core/logging/app_logger.dart`: Centralized `AppLogger` (`debug`, `info`, `warning`, `error`, stack traces, `eklavya/<tag>` prefix in debug, release no-op, pattern redaction for passwords/tokens/JWTs/Razorpay keys/Google keys/emails).
- `Android_App/lib/app.dart`: Uses `EklavyaTheme.lightTheme` (`#8B5CF6`, `ThemeMode.light`) and wraps routes in `GlassPageBackground`.
- `Android_App/lib/main.dart`: Configures `FlutterError.onError` and `PlatformDispatcher.instance.onError` → `AppLogger.error`, initializes `AppConfig.fromEnvironment()` + `SharedPreferences` into `ProviderScope`, and renders `_BootstrapErrorApp` on fatal init failures without exposing secrets.

---

## 3. Post-Task 3.5 Cleanup Resolutions

| # | Issue | Root Cause | Resolution |
|---|---|---|---|
| 1 | `GlassDialog` overflow (`child_profile_pages_test.dart:350`) | `GlassDialog` placed a non-scrollable `Column(mainAxisSize: MainAxisSize.min)` inside fixed insets; under `800×600` (`504px` inner height), Phase 02 typography + `ChildProfileDeleteDialog` input overflowed vertically, clipping `Delete Profile`. | Bounded `GlassDialog` max height to screen height minus insets and wrapped the title/content/`child` `Column` in `Flexible(fit: FlexFit.loose, child: SingleChildScrollView(...))`, keeping action buttons anchored at the bottom (`lib/core/design_system/components/glass_dialog.dart`). |
| 2 | `GlassProgress` animation timeouts (`parent_pages_test.dart:422`, `schedule_flow_test.dart:265`, `schedule_pages_test.dart:322, 338`) | Determinate `GlassProgress` runs `_sheenController.repeat()` (`2.8 s` loop), causing `tester.pumpAndSettle()` in `GoalsPage` and `ScheduleCard` widget tests to time out indefinitely. | Preserved production sheen animations; updated affected widget tests to use controlled frame pumping (`await tester.pump(); await tester.pump(const Duration(milliseconds: 150));`) with all existing assertions intact. |
| 3 | Task 3.1 `429` `Retry-After` parsing (`api_error_mapper.dart`) | `ApiErrorMapper.fromDioException()` did not extract `retry-after` headers on `429`/`503` responses. | Added `retryAfterSeconds` / `retryAfter` on `ApiError`, RFC 9110 delta-seconds + HTTP-date parsing in `ApiErrorMapper.parseRetryAfterSeconds()`, and focused tests in `test/core/api_error_mapper_test.dart`. |
| 4 | Analyzer `info` (`integration_test/app_flow_test.dart:10`) | `main()` became `Future<void> main() async` in Task 3.5, causing `unawaited_futures` on `app.main();` plus `pumpAndSettle()` against background orbs. | Updated to `await app.main();` and bounded frame pumping (`await tester.pump(); await tester.pump(const Duration(milliseconds: 200));`). |

---

## 4. Verification Results (`2026-12-18`)

| Check (from `Android_App/`) | Command | Outcome |
|---|---|---|
| Full static analysis | `flutter analyze` | **No issues found!** (`ran in 3.9s`) |
| Task 3.1 mapper + legacy suites | `flutter test test/core/network/api_error_mapper_test.dart test/core/api_error_mapper_test.dart` | **`+28: All tests passed!`** |
| Task 3.2 `AuthInterceptor` + `dioProvider` | `flutter test test/core/network/auth_interceptor_test.dart` | **`+11: All tests passed!`** |
| Task 3.3 `SessionManager` + storage | `flutter test test/core/session/session_manager_test.dart test/core/session_storage_test.dart` | **`+11: All tests passed!`** |
| Task 3.4 `GoRouter` guards + contracts | `flutter test test/router/app_router_test.dart test/core/route_test.dart` | **`+33: All tests passed!`** |
| Task 3.5 `EklavyaApp` + `AppLogger` | `flutter test test/app_test.dart` | **`+5: All tests passed!`** |
| **Combined Phase 03 suite** | `flutter test test/core/network/ test/core/session/ test/router/ test/app_test.dart test/core/api_error_mapper_test.dart test/core/session_storage_test.dart test/core/route_test.dart` | **`+88: All tests passed!`** (`0` failed) |

---

## 5. Definition of Done Status

- [x] `401` → single-flight refresh + one retry; failure clears role session and emits `SessionExpired`.
- [x] Parent/student route cross-access blocked both directions (`GAP-033`).
- [x] Backend error envelope codes (`MAINTENANCE_MODE`, `error.code`, validation `details`, `Retry-After`) surface intact to the UI layer.
- [x] `flutter analyze` baseline not exceeded (`No issues found!`).
- [x] Combined Phase 03 test suite green (`88/88` passing).
