# ARC-02 — Flutter Architecture Pattern (Feature-First Clean Architecture + Repository)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-02` |
| **Module Name** | Canonical Flutter Architecture Pattern: Presentation → Domain ← Data, Repository Contracts, DTO Mapping & Local Persistence |
| **Persona** | **Architecture (Shared)** — Student, Parent, and SuperAdmin modules in `Android_App/` |
| **Priority** | **P1** (**data DTOs and `dynamic` leak into domain contracts** `ARC02-GAP-01`; **unscoped & colliding `SharedPreferences` keys across test/analytics stores + no logout cache purge** `ARC02-GAP-03`; **dead `AuthRepository` contract** `ARC02-GAP-02`; **`ApiResult<Map<String, dynamic>>` & mixed error handling** `ARC02-GAP-04`) |
| **Dependencies** | `ARC-01` (`FLUTTER_PROJECT_STRUCTURE.md`), `SHR-01` (`AUTHENTICATION.md`), `SHR-02` (`FIREBASE_INTEGRATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`); detailed companion specs in `ARC-03` (`STATE_MANAGEMENT.md`), `ARC-05` (`DATA_MODELS.md`), `ARC-06` (`REPOSITORY_LAYER.md`), `ARC-07` (`SERVICE_LAYER.md`) |
| **Current implementation status** | **Partially implemented (solid foundation with boundary leaks).** Existing modules already use `abstract interface class` repository contracts, `_guard` → `ApiResult<T>` wrappers, `json_serializable` DTOs, pure domain validators (`ChildProfileValidators`), and `SharedPreferences` local data sources (`ScheduleLocalDataSource`, `TestLocalDataSource`, `CbtLocalStore`). **However:** `PaymentRepository` imports `data/dtos/` directly, `SessionRepository.restoreProfile` returns `ApiResult<dynamic>`, `AuthRepository` is dead code, and test/analytics local keys collide on `submitted_answers_$testId` without student scoping |
| **Source files analysed** | `Android_App/lib/features/payment/{domain/repositories/payment_repository,data/repositories/payment_repository_impl}.dart`, `Android_App/lib/features/auth/{domain/auth_repository,domain/repositories/session_repository,data/repositories/session_repository_impl}.dart`, `Android_App/lib/features/schedule/data/datasources/schedule_local_data_source.dart`, `Android_App/lib/features/child/{domain/child_profile_validators,data/datasources/test_local_data_source}.dart`, `Android_App/lib/features/analytics/data/datasources/analytics_local_data_source.dart`, `Android_App/lib/features/custom_test/data/datasources/cbt_local_store.dart`, `Android_App/lib/core/network/{api_result,api_error_mapper}.dart` |

---

## B. Module Purpose

- **Pattern:** **Feature-first Clean Architecture (lightweight, pragmatic)** — `Presentation → Domain ← Data`, orchestrated by **Riverpod** dependency injection (`ARC-03`) and unified by **`ApiResult<T>`** (`SHR-03`).
- **Why this pattern fits eKLAVYA:**
  1. **Backend-mediated:** All business rules, RBAC, Premium entitlements, Razorpay verification, and Gemini calls live in FastAPI (`SHR-02`). Flutter's "domain" is therefore **client-side orchestration, validation, draft persistence, and state** — not duplicated server business logic.
  2. **Testable without a device:** Controllers depend on repository interfaces, so unit/widget tests inject fakes (`test/helpers/`) without HTTP or platform channels.
  3. **Zero boilerplate bloat:** No mandatory one-line `UseCase` classes or `GetIt` service locator — Riverpod providers wire repositories directly to controllers unless a use case genuinely coordinates multiple repositories.
- **Expected outcome:** Any developer can add a new screen or SuperAdmin module knowing exactly where validation, DTO parsing, caching, error mapping, and state belong.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 What Already Works Well (Preserve)

| Pattern | Verified Example | Why It Works |
|---|---|---|
| **Interface-based repository contracts** | `abstract interface class PaymentRepository` (`payment_repository.dart:5`), `SessionRepository` (`session_repository.dart:8`), `ScheduleLocalDataSource` (`schedule_local_data_source.dart:7`), `TestLocalDataSource` (`test_local_data_source.dart:56`) | Controllers depend on abstractions; tests mock interfaces with `mocktail` |
| **Centralized exception → `ApiResult` guard** | `PaymentRepositoryImpl._guard<T>` (`payment_repository_impl.dart:15-23`): catches `DioException` → `ApiErrorMapper.fromDioException`, other errors → `ApiFailure` | UI never crashes on raw HTTP exceptions; every repository call returns `ApiSuccess` or `ApiFailure` |
| **Pure domain validators** | `ChildProfileValidators` (`child_profile_validators.dart:2-71`): static methods returning `String?` error (`null` = valid) for name (2–100), age (14–19), grade (9–12), level, username, password (8–50 letter+digit) | Zero Flutter/Dio dependencies; unit-tested in `child_profile_validators_test.dart` |
| **Owner-scoped draft store with debounce** | `CbtLocalStore({ownerId})` (`cbt_local_store.dart:15-32, 71`): namespaces keys `'$prefix${ownerId}_$testId'` and debounces palette state writes | Survives app kill mid-CBT without cross-user collision when `ownerId` is supplied |
| **Corrupt-cache tolerance** | `ScheduleLocalDataSourceImpl.getLastSchedule` (`:34-49`) & `TestLocalDataSourceImpl.getInProgress` (`:86-95`): `try/catch` returns `null` on malformed JSON | Corrupt local cache never crashes app startup |

### C.2 Confirmed Architectural Violations

1. **`ARC02-GAP-01` (P1 — Data DTOs & `dynamic` leak into the Domain layer):**
   - `payment/domain/repositories/payment_repository.dart:2, 6-15` imports `../../data/dtos/payment_dtos.dart` and exposes `PaymentPlanDto`, `PaymentOrderDto`, and **`ApiResult<Map<String, dynamic>> verifyPayment`** in its public domain signature.
   - `auth/domain/repositories/session_repository.dart:4, 22, 25, 28` imports `../../data/dto/auth_dtos.dart`, returns wire DTOs `ApiResult<TokenResponse>` and `ApiResult<LogoutResponse>`, and declares **`Future<ApiResult<dynamic>> restoreProfile(Role role)`** (`:25`) — forcing presentation controllers to type-check `dynamic` maps.
2. **`ARC02-GAP-02` (P2 — Dead `AuthRepository` contract):**
   - `auth/domain/auth_repository.dart:5-10` declares `AuthRepository` (`loginParent`, `loginChild`, `registerParent`, `logout`). Grep across all of `Android_App/` finds **0 implementations and 0 references** — real auth flows use `SessionRepository` / `SessionManager`.
3. **`ARC02-GAP-03` (P1 — Unscoped & colliding `SharedPreferences` keys + missing logout purge):**
   - `TestLocalDataSourceImpl` (`test_local_data_source.dart:75-77`) keys drafts/submissions by `'test_in_progress_$testId'`, `'submitted_$testId'`, and `'submitted_answers_$testId'` — **no `studentId`**.
   - `AnalyticsLocalDataSourceImpl` (`analytics_local_data_source.dart:26-28`) uses **the exact same key `'submitted_answers_$testId'`** plus `'last_analytics_$testId'` — two separate data sources read/write the same unscoped key.
   - On a shared family device, logging out Student A and logging in Student B does **not** purge `test_in_progress_*`, `submitted_*`, `last_analytics_*`, or `last_schedule_*` (Web clears `last_schedule_*` on logout at `AuthProvider.tsx:191-193`; Flutter `SessionManagerImpl.clear` only clears secure tokens).
4. **`ARC02-GAP-04` (P2 — Inconsistent typing & error boundaries):**
   - `verifyPayment` returns an untyped `Map<String, dynamic>` instead of `SubscriptionDetails` (`SHR-07`).
   - `ChildProfileValidators.validateAge(dynamic)` / `validateGrade(dynamic)` (`child_profile_validators.dart:18, 28`) accept `dynamic` instead of `String?`.
   - Refresh logic is split between `AuthInterceptor` (automatic) and `SessionRepository.refresh` (manual) without a single documented owner (`SHR-03`).

---

## D. Canonical Architecture Pattern Specification

### D.1 Layer Responsibilities & Allowed Types

| Layer | Responsibility | Allowed Imports | Forbidden |
|---|---|---|---|
| **Presentation** (`pages/`, `widgets/`, `controllers/`, `providers/`) | Render Light Lavender UI (`SHR-10`/`11`); hold ephemeral UI state (selected tab, form controllers, timer ticks); call repository/providers; map `ApiResult`/`AsyncValue` to loading/empty/error/data (`SHR-04`) | Flutter, Riverpod, `go_router`, own `domain/`, `core/design_system`, `core/widgets`, `core/session`, `core/network` (`ApiResult`/`ApiError`) | Direct `Dio` calls, Firestore SDK, parsing raw JSON, importing another feature's `data/` or `presentation/` |
| **Domain** (`repositories/`, `models/`, `validators/`) | Repository interfaces returning **domain models** (or documented immutable DTO-as-model, §D.2); pure validators; client-side business rules (timer math, progress normalization) | Pure Dart, `core/network/api_result.dart`, `core/network/api_error.dart`, `core/session/` types | Flutter widgets, `BuildContext`, Dio, `data/` imports, platform channels |
| **Data** (`datasources/`, `dtos/`, `repositories/`) | Execute HTTP via injected `Dio`; parse JSON into DTOs (`json_serializable`); map DTO ↔ domain model; read/write `SharedPreferences` / `FlutterSecureStorage`; catch `DioException` → `ApiErrorMapper` | `domain/`, `core/network/`, `core/config/`, `shared_preferences`, `flutter_secure_storage`, `dio` | Holding UI state, showing `SnackBar`/dialogs, importing `presentation/` |

### D.2 DTO vs. Domain Model Decision Rule (`ARC02-GAP-01`)

To avoid both anemic over-engineering and leaky boundaries, apply this deterministic rule:

| Case | Rule | Example |
|---|---|---|
| **Simple read-only catalog/reference DTO** whose JSON keys are already clean snake_case mapped by `json_serializable` and which has no wire-only artifacts | **May be used as the domain model** (move/keep in `data/dtos/` and export via a `domain/models/` typedef or rename to `domain/models/` so `domain/` never imports `data/`) | `SubscriptionPlan`, `CollegeCutoff`, `MicroTopic` |
| **Wire DTO with transport-only fields, aliased keys, nested envelopes, or mutation responses** (`OrderResponse`, `TokenResponse`, `LogoutResponse`, `SubscriptionDetails`, `OcrResultDto`) | **Map to a clean domain model inside `data/repositories/`** (`Dto.toDomain()`); repository interface returns only the domain type | `PaymentOrder` (`orderId`, `amountPaise`, `currency`, `publicKeyId`), `AuthTokens`, `Subscription` |
| **Complex/nullable or `dynamic` responses** (`restoreProfile: ApiResult<dynamic>`) | **Forbidden.** Return a sealed/typed result (`ParentProfile`, `ChildProfile`) or split into `restoreParentProfile()` / `restoreChildProfile()` | `SessionRepository.restoreProfile` → typed profile |
| **Raw `Map<String, dynamic>` returns** (`verifyPayment: ApiResult<Map<String, dynamic>>`) | **Forbidden in domain interfaces.** Always parse into a typed model | `verifyPayment` → `ApiResult<Subscription>` |

### D.3 Error & Result Contract

- **Repositories never throw for expected failures:** Network, HTTP `4xx`/`5xx`, timeout, and JSON decode failures return `ApiFailure<T>(ApiError)` (`SHR-03`). Programming errors (`ArgumentError` from programmer bugs) may throw in debug.
- **Use the shared `_guard` pattern everywhere:** Wrap every data-source call in a repository-level `_guard` that maps `DioException` via `ApiErrorMapper.fromDioException` and `FormatException`/`TypeError` to `ApiErrorType.decode` (currently `_guard` maps non-Dio errors to `INTERNAL_ERROR` with raw `e.toString()` — `payment_repository_impl.dart:21` — losing decode categorization).
- **Controllers translate `ApiError` → UI state** per `SHR-04` §D (inline field errors, Upgrade card on Premium `403`, offline banner keeping session, `SessionExpired` on `401`).

### D.4 Use Cases (Interactores) — When to Add One

- **Default:** Controller → Repository directly (no `GetPlansUseCase` boilerplate).
- **Add a `domain/usecases/<name>_use_case.dart` only when** an operation coordinates **≥2 repositories or a non-trivial transaction-like client workflow**, e.g.:
  - `RestorePendingPaymentUseCase` (reads local pending order → calls `/reconcile` → refreshes subscription + entitlements → clears local pending key).
  - `SubmitTestAttemptUseCase` (flushes local draft → submits answers idempotently → clears draft → triggers analytics generation status polling).

---

## E. Canonical Data-Flow Diagram

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant P as Page / Widget
    participant C as Controller (Notifier)
    participant R as Domain Repository (interface)
    participant RI as RepositoryImpl (_guard)
    participant DS as RemoteDataSource (Dio)
    participant LS as LocalDataSource (Prefs)
    participant BE as FastAPI /api/*

    U->>P: Open screen / submit action
    P->>C: load() / submit(input)
    C->>C: Validate via domain validators (return fieldErrors if invalid)
    C->>R: repository.operation(params)
    R->>RI: Implementation call
    RI->>LS: Read cached/draft data (namespaced by studentId)
    RI->>DS: HTTP call via dioProvider (Bearer + X-Request-Id)
    DS->>BE: GET/POST /api/...
    alt Success (2xx)
        BE-->>DS: JSON payload
        DS-->>RI: DTO.fromJson(...)
        RI->>LS: Update cache/draft (if applicable)
        RI-->>C: ApiSuccess(domainModel)
        C-->>P: AsyncData / state updated → render GlassCards
    else Failure (4xx / 5xx / timeout / decode)
        BE-->>DS: Error envelope / network error
        DS-->>RI: DioException / FormatException
        RI-->>C: ApiFailure(ApiError{code, message, requestId, fieldErrors})
        C-->>P: AsyncError / inline error → ErrorState / field error (session kept on offline)
    end
```

---

## F. Backend & Cross-Cutting Boundary Rules

1. **FastAPI is the single source of truth:** Flutter never connects directly to Firestore (`firestore.rules` default-deny, `SHR-02`), never computes Premium entitlements locally (`SHR-06`), and never activates subscriptions without server verification (`SHR-07`).
2. **Explicit identity:** Controllers obtain the active UID from `SessionManager.currentSession` (`SHR-01`); multi-child Parent flows pass explicit `child_id` (`PAR18-GAP-05`).
3. **Single network owner:** All HTTP goes through `dioProvider` (`SHR-03`); token refresh is owned **exclusively** by `AuthInterceptor` (repositories do not manually retry `401`s).

---

## G. Local Persistence & Security Rules (`ARC02-GAP-03`)

### G.1 Storage Selection Matrix

| Data Type | Storage Mechanism | Namespace / Key Format | TTL / Cleanup |
|---|---|---|---|
| Access & refresh tokens, actor ID | `FlutterSecureStorage` (`SHR-01`) | `{role.storagePrefix}.{field}` | Cleared on logout / refresh `401`/`403` only |
| Active role pointer, non-sensitive flags | `SharedPreferences` | `active_role`, `eklavya_exam` | Updated on switch; cleared on full sign-out |
| Active schedule cache | `SharedPreferences` | `cache:{studentId}:schedule:active` (migrate from `last_schedule_{studentId}`) | Revalidated on open; **purged on logout** |
| In-progress test draft (answers, flags, remaining seconds) | `SharedPreferences` (or SQLite if >1 MB) | `draft:{studentId}:test:{testId}` | Cleared on successful submit or test expiry; **purged on logout** |
| Pending CBT/custom test & palette state | `SharedPreferences` (`CbtLocalStore`) | `cbt:{studentId}:active:{testId}`, `cbt:{studentId}:palette:{testId}`, `cbt:{studentId}:pending:{testId}` | Cleared on submit/reconcile; **purged on logout** |
| Submitted-answers receipt / last analytics ID | `SharedPreferences` | `receipt:{studentId}:test:{testId}`, `analytics:{studentId}:last:{testId}` — **single owner** (`TestLocalDataSource` or `AnalyticsLocalDataSource`, never both) | 7-day TTL; **purged on logout** |
| Unsaved form drafts (non-sensitive) | In-memory / `SharedPreferences` | `draft:{userId}:form:{formId}` | Never store passwords, OTPs, signatures, or answer keys |

### G.2 Mandatory Rules

1. **Every user-scoped key includes `studentId` / `userId`** — `CbtLocalStore`'s `ownerId == null` fallback (`cbt_local_store.dart:31`) must be removed or restricted to tests (`SHR02` / `SHR-01` session isolation).
2. **One writer per key:** `submitted_answers_$testId` is currently written/read by both `TestLocalDataSourceImpl:77` and `AnalyticsLocalDataSourceImpl:27` — assign a single owner and migrate old keys once.
3. **Logout & role-switch purge:** Implement a `LocalUserDataPurger` in `core/session/` invoked by `SessionManager.clear(role)` / logout that deletes all keys prefixed for that `userId` (`draft:`, `cache:`, `cbt:`, `receipt:`, `analytics:`, plus legacy `last_schedule_*`, `test_in_progress_*`, `submitted_*`, `last_analytics_*`) — without touching the other role's secure session.
4. **Never cache correct answers or explanation keys** for unsubmitted tests on disk (CBT/diagnostic integrity, `STU-09`/`STU-10`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Purge dead & untyped contracts (`ARC02-GAP-02`, `ARC02-GAP-04`):**
   - Remove unused `features/auth/domain/auth_repository.dart` (after owner dead-code approval) or fold any missing registration method into `SessionRepository`.
   - Replace `SessionRepository.restoreProfile(Role)` returning `ApiResult<dynamic>` (`session_repository.dart:25`) with typed `restoreParentProfile()` → `ParentProfile` and `restoreChildProfile()` → `ChildProfile`.
   - Replace `PaymentRepository.verifyPayment` `ApiResult<Map<String, dynamic>>` with `ApiResult<Subscription>` (`SHR-07` Step 5).
   - Tighten `ChildProfileValidators.validateAge(dynamic)` / `validateGrade(dynamic)` to `String?` (`child_profile_validators.dart:18, 28`).
2. **Enforce the §D.2 DTO/Domain boundary (`ARC02-GAP-01`):**
   - For wire DTOs (`PaymentOrderDto`, `TokenResponse`, `LogoutResponse`, `SubscriptionDetails`), add `toDomain()` mappers inside `data/` and return domain types from repository interfaces so `domain/` has **zero** `data/` imports.
   - For clean catalog models, relocate them to `domain/models/` (with JSON parsing kept in `data/dtos/` or via `json_serializable` on the domain model — pick one convention and apply uniformly).
3. **Standardize repository `_guard` (`ARC02-GAP-04`):**
   - Create a shared `guardApiCall<T>(Future<T> Function() call)` helper in `core/network/` that maps `DioException` → `ApiErrorMapper.fromDioException` and `FormatException`/`TypeError` → `ApiErrorType.decode`, used by every `*RepositoryImpl` instead of copy-pasted `_guard` methods that stringify raw exceptions.
4. **Namespace & purge local caches (`ARC02-GAP-03`):**
   - Update `TestLocalDataSource`, `AnalyticsLocalDataSource`, `ScheduleLocalDataSource`, and `CbtLocalStore` to require `studentId` and use §G.1 key formats.
   - Add `LocalUserDataPurger` called from logout/session-clear flows; write a one-time migration that deletes legacy unscoped keys on first launch after upgrade.
5. **Apply to all new modules:** Build `features/superadmin/`, `features/notifications/`, and `features/help/` directly on this pattern (typed domain models, `guardApiCall`, explicit `child_id`, no direct Dio in controllers).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix local key collision & add logout purge (`ARC02-GAP-03`):** Introduce `studentId`-scoped keys + single owner for submitted receipts; implement `LocalUserDataPurger` on logout/role switch + legacy-key cleanup migration | Student B never sees Student A's drafts, schedules, or submitted answers on a shared device | `SHR-01` Step 4 |
| 2 | **Eliminate `dynamic` & raw `Map` in domain contracts (`ARC02-GAP-01`/`04`):** Type `restoreProfile`, `verifyPayment`, and validator parameters; standardize `guardApiCall<T>` with decode-error mapping | `flutter analyze` clean with stronger typing; decode failures categorized accurately | Step 1 |
| 3 | **Remove dead `AuthRepository` & separate wire DTOs from domain models (`ARC02-GAP-01`/`02`):** Delete/consolidate `auth_repository.dart`; add `toDomain()` mappers so `domain/` imports zero `data/` files | Enforced `presentation → domain ← data` dependency rule (`ARC01-T04`) | Owner dead-code approval; `ARC-05` |
| 4 | **Add targeted use cases only where multi-repo orchestration exists:** Implement `RestorePendingPaymentUseCase` and `SubmitTestAttemptUseCase` per §D.4 | Payment recovery and test submission logic unit-testable without widgets | `SHR-07` Step 5 |
| 5 | **Migrate existing modules incrementally & scaffold new ones on the pattern:** Apply §H per feature slice (with tests green after each); build `superadmin/`, `notifications/`, `help/` on the final pattern | Uniform architecture across all personas | Steps 1–4 |
| 6 | **Add architecture guardrail tests (§J):** Import-boundary check, shared-device cache-isolation test, and repository contract tests | CI prevents regressions of layer boundaries | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC02-T01` | Layer import purity | Static import check | `lib/features/*/domain/` contains **0** imports of `data/`, `package:dio`, or `package:flutter/material.dart` (`ARC02-GAP-01`) |
| `ARC02-T02` | No `dynamic` / raw `Map` in repository interfaces | Grep / `flutter analyze` | 0 `ApiResult<dynamic>` or `ApiResult<Map<String, dynamic>>` in `domain/repositories/` (`ARC02-GAP-04`) |
| `ARC02-T03` | Dead contract removal | Grep | `AuthRepository` either has a real bound implementation or is removed (`ARC02-GAP-02`) |
| `ARC02-T04` | Shared-device cache isolation (`ARC02-GAP-03`) | Unit + integration test | Save draft/submitted receipt as Student A → logout A → login Student B → `getInProgress` / `getSubmittedAnswers` / `getLastSchedule` return `null` for B |
| `ARC02-T05` | Role-isolated logout purge | Unit test | Logging out Student purges Student's `draft:`/`cache:`/`last_schedule_*` keys while Parent's secure session and Parent caches remain intact |
| `ARC02-T06` | Legacy key migration | Unit test | Pre-upgrade `test_in_progress_*` / `submitted_answers_*` keys are cleared safely without crashing or misattributing to another student |
| `ARC02-T07` | Repository `_guard` mapping | Unit test (mock Dio adapter) | `DioException(401/403/429/503)` → typed `ApiError`; malformed JSON (`TypeError`) → `ApiErrorType.decode`; zero thrown exceptions escape repository |
| `ARC02-T08` | Validator purity & parity | Unit test | Validators run without Flutter binding and match backend Pydantic constraints (age 14–19, grade 9–12, password 8–50 letter+digit) |
| `ARC02-T09` | Offline draft recovery | Widget + integration test | Kill app mid-test → relaunch same student → answers/flags/remaining time restored from namespaced draft; submit clears draft |
| `ARC02-T10` | Controller testability | Unit test | Every controller can be instantiated with fake repositories (`test/helpers/`) and emits deterministic states without platform channels |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC02-GAP-01` (P1 — Data DTOs & wire types leak into domain contracts):**
   - **Evidence:** `payment/domain/repositories/payment_repository.dart:2, 6-15` imports `data/dtos/payment_dtos.dart` and returns DTOs + `ApiResult<Map<String, dynamic>>`; `auth/domain/repositories/session_repository.dart:4, 22, 25, 28` imports `data/dto/auth_dtos.dart`, returns `TokenResponse`/`LogoutResponse`, and declares `ApiResult<dynamic> restoreProfile`.
   - **Required fix:** Steps 2–3 (§D.2).

2. **`ARC02-GAP-02` (P2 — Dead `AuthRepository` interface):**
   - **Evidence:** `features/auth/domain/auth_repository.dart:5-10` has 0 implementations and 0 references across `Android_App/`.
   - **Required fix:** Step 3 (remove after approval or implement).

3. **`ARC02-GAP-03` (P1 — Unscoped & colliding `SharedPreferences` keys; no logout cache purge):**
   - **Evidence:** `test_local_data_source.dart:75-77` and `analytics_local_data_source.dart:26-28` both use `'submitted_answers_$testId'` without `studentId`; `SessionManagerImpl.clear` (`session_manager.dart:133-166`) clears only secure tokens; `CbtLocalStore` permits unscoped keys when `ownerId == null` (`cbt_local_store.dart:31`).
   - **Required fix:** Step 1 (§G).

4. **`ARC02-GAP-04` (P2 — Inconsistent error typing & `dynamic` validator parameters):**
   - **Evidence:** `payment_repository_impl.dart:21` maps non-Dio errors (including `TypeError` decode failures) to `INTERNAL_ERROR` with raw `e.toString()`; `child_profile_validators.dart:18, 28` accept `dynamic`.
   - **Required fix:** Step 2.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Keep the architecture **pragmatic** — do not add `GetIt`, `injectable`, or one-class-per-endpoint `UseCase` boilerplate. Riverpod providers (`ARC-03`) already provide compile-safe dependency injection.
- **Recommendation:** Introduce `freezed` only if the owner approves the dev dependency (`ADM21-GAP-03`); otherwise continue with handwritten immutable classes + `json_serializable` (`json_annotation` already in `pubspec.yaml`).
- **Recommendation:** Use SQLite/`drift` only if offline question banks or large test drafts exceed comfortable `SharedPreferences` JSON sizes (~1 MB); otherwise stay with namespaced `SharedPreferences` to avoid new dependencies.
- **Assumption:** Server remains authoritative for all academic scoring, entitlements, and AI generation — client-side domain logic never overrides backend results.
