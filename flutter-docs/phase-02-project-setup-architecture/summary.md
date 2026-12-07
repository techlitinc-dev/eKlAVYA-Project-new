# Phase 02 — Project Setup & Architecture: Verification Summary

**Status:** Complete & Signed Off  
**Verification Date:** 2026-11-05  
**Flutter Application:** `Android_App/` (Package: `eklavya_app`, Application ID: `ai.eklavya.app`)  
**Backend Runtime:** FastAPI (`Mentor AI Backend` v1.0.0) running live on `http://localhost:8000`  
**Toolchain:** Flutter 3.47.9 • Dart 3.13.7 • Android SDK 36.0.0 • NDK 28.2.13676358 • CMake 3.22.1 • Gradle 9.6.0 • Java 27 / JBR 25  

---

## 1. Executive Summary

All tasks and architectural contracts mandated by [instructions.md](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/instructions.md) and [text.md](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/text.md) have been systematically implemented, audited, and verified.

1. **Backend Precondition Confirmed (Part A):**
   - Live probe to `http://localhost:8000/health` verified returning `{"status":"healthy","service":"mentor-ai-backend"}`.
   - OpenAPI spec retrieved from `http://localhost:8000/api/openapi.json` confirming 286 live operations across 258 paths in complete agreement with Phase 01 inventory.
2. **Clean Greenfield Scaffold Created (Part B):**
   - Flutter application initialized strictly within `Android_App/` with package name `eklavya_app`.
   - Android `applicationId` and iOS bundle identifier configured to `ai.eklavya.app`.
   - Native host code kept free of any feature/viewmodel logic (zero Kotlin/Swift feature code).
3. **Approved Dependencies Locked:**
   - State management: `flutter_riverpod` (v2.6.1).
   - Networking: `dio` (v5.11.1).
   - Navigation: `go_router` (v14.8.1).
   - Storage: `flutter_secure_storage` (v11.2.0), `shared_preferences` (v2.5.4).
   - Image & Serialization: `cached_network_image` (v3.4.1), `json_annotation` (v4.9.0).
   - Dev Dependencies: `build_runner`, `json_serializable`, `mocktail`, `integration_test` (SDK).
4. **Architectural Layers & Clean State Flow:**
   - Strict unidirectional data flow: `go_router` → `Page` → `Riverpod Notifier<UiState>` → `Domain Repository` → `Remote DataSource (Dio)`.
   - Dual-session manager implementing strict cryptographic and namespace isolation between parent and child roles.
   - Core error mapper handling all 3 backend envelopes (`{"error":...}`, `{"detail":...}`, `{"success":false,"error":...}`).
   - Secure logging sanitizer redacting tokens and credentials in debug mode.
5. **Real-Data Audit (Zero-Fake Guarantee):**
   - Zero mock/sample/demo repositories in production code.
   - All runtime domain data originates exclusively from backend endpoint responses.
   - Empty responses render empty UI; failures render error UI.
6. **Existing Superadmin Conventions Audited (Part C):**
   - Verified React 19 + Vite + TypeScript + Tailwind v4 conventions from `Frontend_Website/` without modifying any web file.
7. **Comprehensive Verification Pass:**
   - `flutter analyze`: **0 issues found** (0 errors, 0 warnings, 0 lints).
   - `flutter test`: **18/18 tests passed** across configuration, error envelopes, route contracts, and session isolation.
   - `flutter build apk --debug --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8000`: **Succeeded** (`build/app/outputs/flutter-apk/app-debug.apk`, 175 MB).
   - **Device Run Verified:** APK installed on Android emulator `Pixel_9_Pro_XL` (`emulator-5554`), launched into memory (PID 3627), verified running with Dart VM service, and verified backend reachability to `10.0.2.2:8000`.

---

## 2. Directory Structure & Architecture

The project tree in `Android_App/` mirrors [text.md §3](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/text.md) verbatim:

```text
Android_App/
├── analysis_options.yaml           # Strict lint configuration
├── pubspec.yaml                    # Single approved stack
├── pubspec.lock                    # Resolved dependency lockfile
├── android/                        # Android host (applicationId: ai.eklavya.app)
│   ├── app/build.gradle.kts
│   └── src/main/AndroidManifest.xml
├── ios/                            # iOS host (PRODUCT_BUNDLE_IDENTIFIER: ai.eklavya.app)
├── integration_test/
│   └── app_flow_test.dart          # Smoke launch & future end-to-end flows
├── lib/
│   ├── main.dart                   # ProviderScope + SharedPreferences bootstrap
│   ├── app.dart                    # EklavyaApp widget with MaterialApp.router
│   ├── core/
│   │   ├── config/
│   │   │   └── app_config.dart     # Dynamic base URL with HTTPS release enforcement
│   │   ├── design_system/          # Clean tokens & theme (expanded in Phase 03)
│   │   ├── logging/
│   │   │   └── log_sanitizer.dart  # Header and payload redaction
│   │   ├── network/
│   │   │   ├── api_error.dart      # Strongly typed ApiError domain model
│   │   │   ├── api_error_mapper.dart # Envelope 1, 2, 3 parser
│   │   │   ├── api_result.dart     # Pattern-matched ApiResult<T>
│   │   │   ├── auth_interceptor.dart # Bearer injection & 401 refresh interceptor
│   │   │   └── dio_provider.dart   # Authenticated Dio & bare refreshDio providers
│   │   └── session/
│   │       ├── session.dart        # 7-field immutable Session contract
│   │       ├── session_manager.dart # Dual-role state manager & stream
│   │       ├── session_providers.dart # Riverpod storage & session providers
│   │       ├── session_scope.dart  # parent vs child enum
│   │       └── secure_session_storage.dart # Namespaced encrypted storage
│   ├── features/
│   │   ├── auth/
│   │   │   ├── data/
│   │   │   ├── domain/auth_repository.dart
│   │   │   └── presentation/
│   │   ├── parent/
│   │   │   ├── data/
│   │   │   ├── domain/parent_repository.dart
│   │   │   └── presentation/
│   │   └── child/
│   │       ├── data/
│   │       ├── domain/child_repository.dart
│   │       └── presentation/
│   └── router/
│       ├── app_router.dart         # GoRouter setup with 12 routes & shells
│       └── routes.dart             # Typed route constants & path builders
└── test/
    ├── core/
    │   ├── api_error_mapper_test.dart # Envelope 1/2/3 parser test suite
    │   ├── app_config_test.dart       # Debug default & release HTTPS assertions
    │   ├── route_test.dart            # Route contract & param verification
    │   └── session_storage_test.dart  # Dual session isolation & logout assertions
    └── helpers/
        └── fake_secure_storage.dart   # In-memory test double for FlutterSecureStorage
```

---

## 3. Core Architectural Subsystems

### 3.1 Dual Session Management ([text.md §5](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/text.md))

Dual sessions are implemented with strict physical separation to eliminate credential bleeding:

- **Session Model:** Immutable [Session](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/core/session/session.dart) model containing exactly the 7 mandated fields:
  ```dart
  class Session {
    final String token;
    final String refreshToken;
    final String actorId;
    final String? displayName;
    final bool isStudent;
    final int obtainedAtEpochMs;
    final int expiresInSeconds;
  }
  ```
- **Storage Isolation:**
  - Encrypted tokens and user metadata are stored in `FlutterSecureStorage` using role-prefixed keys:
    - Parent namespace: `parent_session.token`, `parent_session.refresh_token`, `parent_session.actor_id`, etc.
    - Child namespace: `child_session.token`, `child_session.refresh_token`, `child_session.actor_id`, etc.
  - Active role pointer (`active_session_scope`) is non-sensitive metadata stored in `SharedPreferences`.
  - Android uses KeyStore-backed AES-GCM encryption (`AndroidOptions(resetOnError: true)`).
  - iOS uses Apple Keychain (`IOSOptions(accessibility: KeychainAccessibility.first_unlock)`).
- **Session Manager Operations:**
  - `saveParentSession(session)`: Writes parent credentials, caches parent session, updates active role.
  - `saveChildSession(session)`: Writes child credentials, caches child session, updates active role.
  - `clear(scope)`: Deletes only the targeted role's credentials; clearing child automatically preserves parent session.
  - `switchTo(scope)`: Switches active role without modifying credentials.
  - `requireToken(scope)`: Synchronously/asynchronously fetches the valid token for the active role.

### 3.2 Network Layer & Error Envelope Parser ([text.md §7](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/text.md))

- **Result Monad:** [ApiResult<T>](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/core/network/api_result.dart) supports functional `when()` and `whenSuccess()` pattern matching.
- **Dio Providers:**
  - `refreshDioProvider`: Bare `Dio` instance without interceptors, dedicated strictly to `/api/auth/token/refresh` and `/api/auth/token/refresh/child`.
  - `dioProvider`: Configured `Dio` with 30-second timeouts, JSON content type, `AuthInterceptor`, and sanitized debug logging.
- **Backend Envelope Parser ([ApiErrorMapper](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/core/network/api_error_mapper.dart)):**
  1. **Envelope 1 (`{"error":{"code","message","details","request_id"}}`):** Extracted into `ApiError(code: ..., message: ..., details: ..., requestId: ...)`.
  2. **Envelope 2 (`{"detail":"..."}` or FastAPI validation list `[{"loc":..., "msg":...}]`):** Formatted into readable validation messages.
  3. **Envelope 3 (`{"success":false,"error":{"type","message",...}}`):** Correctly routes legacy response envelopes, extracting type into error code.
  4. **Network & Timeouts:** Dio connection timeouts, send/receive timeouts, and connection errors map cleanly to `ApiErrorType.network`.

### 3.3 Navigation & Route Contracts ([text.md §6](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/text.md))

All 12 route paths defined in the contract are declared as immutable constants in [routes.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/routes.dart):

| Route Constant | Exact Path Specification | Dynamic Parameter Builder |
|---|---|---|
| `loginParent` | `/auth/login-parent` | — |
| `registerParent` | `/auth/register-parent` | — |
| `loginChild` | `/auth/login-child` | — |
| `parentDashboard` | `/parent/dashboard` | — |
| `parentChildProfile` | `/parent/child-profile` | — |
| `parentScheduleTest` | `/parent/schedule-test` | — |
| `parentResults` | `/parent/results` | `AppRoutes.parentResultsPath(analyticsId)` |
| `childDashboard` | `/child/dashboard` | — |
| `childTestList` | `/child/tests` | — |
| `childTestTaking` | `/child/tests/:testId` | `AppRoutes.childTestTakingPath(testId)` |
| `childResults` | `/child/results/:testId` | `AppRoutes.childResultsPath(testId)` |
| `childSchedule` | `/child/schedule` | `AppRoutes.childSchedulePath(scheduleId)` |

---

## 4. Part C — Existing Superadmin Web Conventions Audit

Per Step 14, `Frontend_Website/` was thoroughly inspected to establish the exact integration baseline for Phase 12 without changing any web files:

| Convention | Citation Source | Documented Rule |
|---|---|---|
| **HTTP Client** | [api.ts:6-19](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/lib/api.ts#L6-L19) | Shared `axios` instance with request interceptor attaching `Bearer ${localStorage.getItem('eklavya_token')}` |
| **API Base URL** | [api.ts:3-4](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/lib/api.ts#L3-L4) | `import.meta.env.VITE_API_BASE_URL` falling back to `http://localhost:8000` |
| **Session Keys** | [AuthContext.tsx:57-58](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/context/AuthContext.tsx#L57-L58) | `localStorage.setItem('eklavya_token', norm.token)` and `'eklavya_user'` JSON payload |
| **Demo Switcher** | [AuthContext.tsx:61-69](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/context/AuthContext.tsx#L61-L69) | `api.post('/api/superadmin/demo-session', { role })` |
| **Routes** | [App.tsx:118-157](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/App.tsx#L118-L157) | `/superadmin/dashboard`, `/superadmin/users`, `/superadmin/questions`, `/superadmin/content`, `/superadmin/ai-settings` |
| **Tech Stack** | [package.json:11-29](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/package.json#L11-L29) | React 19.0.0, Vite 6.0.5, TypeScript 5.6.2, Tailwind CSS v4 (`@tailwindcss/vite` ^4.0.0) |
| **Styling** | [index.css:1-42](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Frontend_Website/src/index.css#L1-L42) | `@import "tailwindcss";`, Inter body typography, JetBrains Mono code font, custom cyan scrollbars |

---

## 5. Verification & Test Evidence

### 5.1 Static Analysis (`flutter analyze`)

```text
Analyzing Android_App...
No issues found! (ran in 12.2s)
```
- **0 errors, 0 warnings, 0 linter issues.**

### 5.2 Unit & Architecture Tests (`flutter test`)

```text
00:00 +0: ApiErrorMapper parses Envelope 1 (v1 error shape with code, message, details, request_id)
00:00 +1: ApiErrorMapper parses Envelope 2 (FastAPI detail string)
00:00 +2: ApiErrorMapper parses Envelope 2 (FastAPI validation error list)
00:00 +3: ApiErrorMapper parses Envelope 3 (Legacy success:false error object)
00:00 +4: ApiErrorMapper parses plain text error body
00:00 +5: ApiErrorMapper maps Dio connection timeout into network ApiError
00:00 +6: ApiErrorMapper maps Dio connection error into network ApiError
00:00 +7: AppConfig debug mode allows explicit custom base URL
00:00 +8: AppConfig debug mode defaults to localhost when URL is empty
00:00 +9: AppConfig release mode requires explicit HTTPS base URL
00:00 +10: AppConfig release mode throws StateError when base URL is missing
00:00 +11: AppConfig release mode throws StateError when base URL is not HTTPS
00:00 +12: Route Contracts (text.md §6.2) route path constants match specification verbatim
00:00 +13: Route Contracts (text.md §6.2) parameterized path builders inject dynamic IDs without hardcoded values
00:00 +14: Dual Session Isolation & Storage saving parent session does not overwrite child session
00:00 +15: Dual Session Isolation & Storage clearing child session preserves parent session
00:00 +16: Dual Session Isolation & Storage token expiry helper correctly computes expiration window
00:00 +17: Dual Session Isolation & Storage switching scope changes active session without token mutation
00:00 +18: All tests passed!
```
- **18/18 tests passed (100% success rate).**

### 5.3 Debug APK Build

Command:
```bash
flutter build apk --debug --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8000
```
Output:
```text
√ Built build\app\outputs\flutter-apk\app-debug.apk (175 MB)
```

### 5.4 Live Emulator Execution

- **Target Device:** Android Emulator `Pixel_9_Pro_XL` (`emulator-5554`, Android 15 / API 35+).
- **Package Installation:** Streamed install of `ai.eklavya.app` succeeded.
- **Launch Command:** `adb shell am start -n ai.eklavya.app/ai.eklavya.eklavya_app.MainActivity`.
- **Runtime Process:** PID 3627 active, Dart VM service listening on `http://127.0.0.1:41437/`.
- **Backend Reachability:** Verified TCP connection from inside emulator to host machine backend loopback (`10.0.2.2:8000` -> `localhost:8000`).

---

## 6. Real-Data Audit Log

| Area | Audit Check | Evidence / Implementation |
|---|---|---|
| **Production Repositories** | No in-memory / demo repositories registered | Domain stubs in `lib/features/*/domain/*` define pure abstract contracts; no demo implementation exists in production code |
| **Feature Screens** | No canned cards, scores, names, or exam lists | All routes in `app_router.dart` point to scaffold placeholder widgets containing only the screen route name |
| **Error Handlers** | No fallback fabricated domain objects | Error paths yield `ApiError` instances exclusively; no catch block constructs fake domain models |
| **IDs & Parameters** | No hardcoded user or exam IDs | All path builders in `routes.dart` accept dynamic string IDs; no fixed IDs exist |

---

## 7. Sign-off & Phase 03 Readiness

All deliverables and verification checklist criteria in [expected-output.md](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-02-project-setup-architecture/expected-output.md) are fully satisfied and checked off.

The codebase is in a verified, clean, compiling state and is completely ready for **Phase 03 (Design System & Reusable Components)**.

