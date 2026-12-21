# ARC-03 — Flutter State Management (Riverpod 3)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-03` |
| **Module Name** | Canonical Riverpod 3 State Management: Bootstrap Hydration, `AsyncValue`/`ApiError` Preservation, Controller Lifecycle & Mutation Serialization |
| **Persona** | **Architecture (Shared)** — Student, Parent, and SuperAdmin modules in `Android_App/` |
| **Priority** | **P1** (**cold-start session hydration & router `refreshListenable` gap** `ARC03-GAP-02`; **`FutureProvider`s throw `Exception(err.message)` losing `ApiError` status/type/requestId** `ARC03-GAP-01`; **37 legacy `flutter_riverpod/legacy.dart` files & side effects in provider `build()`** `ARC03-GAP-03`; **unsafe repository downcasts** `ARC03-GAP-04`) |
| **Dependencies** | `ARC-01` (`FLUTTER_PROJECT_STRUCTURE.md`), `ARC-02` (`ARCHITECTURE_PATTERN.md`), `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`), `SHR-05` (`NOTIFICATION_SYSTEM.md` — toggle race); pairs with `ARC-04` (`ROUTING_AND_NAVIGATION.md`) |
| **Current implementation status** | **Partially implemented / Broken–inconsistent at boundaries.** `flutter_riverpod: ^3.4.3` provides DI (`Provider`), server reads (`FutureProvider.autoDispose.family`), and controllers — **but 37 files import `flutter_riverpod/legacy.dart` (`StateNotifier`/`StateProvider`)** while only `SessionExpirationController` uses modern `NotifierProvider.family`. `FutureProvider`s convert `ApiFailure` to generic `Exception(err.message)`, dropping error categories. `GoRouter` reads `sessionManager.currentSession` synchronously without awaiting secure-storage hydration or listening to session changes |
| **Source files analysed** | `Android_App/lib/core/session/{session_providers,session_manager,session_events}.dart`, `Android_App/lib/router/app_router.dart:102-166`, `Android_App/lib/features/auth/presentation/controllers/session_expiration_controller.dart`, `Android_App/lib/features/schedule/presentation/providers/schedule_providers.dart`, `Android_App/lib/features/analytics/presentation/providers/analytics_providers.dart`, `Android_App/lib/features/parent/presentation/providers/{parent_providers,exam_providers}.dart`, `Android_App/lib/features/payment/presentation/providers/payment_providers.dart`, `Android_App/lib/features/onboarding/presentation/providers/onboarding_providers.dart`, `Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart:225-280`, `Android_App/lib/main.dart` |

---

## B. Module Purpose & State Classification

- **Library:** `flutter_riverpod: ^3.4.3` (already in `pubspec.yaml:37`) — **no additional state-management package** (no Bloc/GetX/Provider/GetIt).
- **Why this spec exists:** To prevent four recurring failure classes:
  1. Cold-start deep links bouncing to login before `FlutterSecureStorage` finishes reading (`ARC03-GAP-02`).
  2. `AsyncValue.error` holding a useless `"Exception: ..."` string so UI cannot tell a Premium `403` from an offline timeout (`ARC03-GAP-01`).
  3. Rapid mutations (toggles, quiz submits, plan upgrades) racing and reverting to stale snapshots (`SHR05-GAP-02`).
  4. Timers, SSE streams, and polling continuing after a screen is closed.

| State Category | Examples | Canonical Owner | Lifetime |
|---|---|---|---|
| **1. Session / Identity State** | Active role, `Session`, expiry, `SessionExpired` events | `SessionManager` + `sessionManagerProvider` + `activeSessionProvider` (`SHR-01`) | App lifetime (persisted in secure storage); purged per role on logout |
| **2. Server-Cache / Query State** | Plans, entitlements, schedule, test results, briefings, admin lists | `FutureProvider.autoDispose.family` (simple reads) or `AsyncNotifierProvider.autoDispose.family` (reads + mutations) | Auto-disposed when last listener leaves; invalidated on mutation/login/role switch |
| **3. Feature / Workflow State** | Test runner palette, CTG wizard, checkout pipeline, toggle queue, admin confirmation dialogs | `NotifierProvider.autoDispose.family` (`Notifier<State>`) | Tied to screen/flow; persisted drafts go through `LocalDataSource` (`ARC-02` §G) |
| **4. Ephemeral Widget State** | TextEditingController, FocusNode, animation controller, hover/press | `StatefulWidget` / `ConsumerStatefulWidget` `State` | Widget lifecycle only; disposed in `dispose()` |

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Current DI & Provider Graph

```text
main.dart
  └─ ProviderScope(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)])
       ├─ dioProvider ── AuthInterceptor(sessionManager, refreshDio)
       ├─ sessionManagerProvider ── SessionManagerImpl(SecureSessionStorage)
       │    └─ activeSessionStreamProvider (StreamProvider<Session?>)
       ├─ <feature>RemoteDataSourceProvider / <feature>LocalDataSourceProvider
       ├─ <feature>RepositoryProvider (Provider<RepositoryInterface>)
       ├─ <feature>ControllerProvider (StateNotifierProvider.autoDispose[.family] — 37 legacy files)
       └─ <query>Provider (FutureProvider.autoDispose.family — schedule, analytics, etc.)
```

- **Good patterns to keep:**
  - Constructor injection everywhere (`PaymentController(repository, razorpay, sessionManager)`).
  - `autoDispose` on screen-scoped controllers and `FutureProvider.family` queries (`schedule_providers.dart:47-93`).
  - `SessionEventBus` + `SessionExpirationController` (`NotifierProvider.family`, `session_expiration_controller.dart:20-52`) with `ref.onDispose(_subscription.cancel)` — the model modern pattern.

### C.2 Confirmed State-Management Defects

1. **`ARC03-GAP-01` (P1 — `ApiError` metadata discarded in `FutureProvider`s):**
   - `schedule_providers.dart:54, 66, 78` and `analytics_providers.dart:72, 83, 94, 105` handle `ApiFailure(:final err)` with **`throw Exception(err.message)`**.
   - **Impact:** `AsyncValue.error` becomes a plain `Exception` — `httpStatus`, `ApiErrorType` (`network`, `authorization`, `notFound`), `requestId`, and `retryAfter` are lost. Consequently, schedule `404` ("not generated yet") can be misreported as "BACKEND UNAVAILABLE" (`PAR12-GAP-03`), and Premium `403` cannot render an Upgrade card (`SHR-04`).
2. **`ARC03-GAP-02` (P1 — Cold-start hydration & router reactivity gap):**
   - `SessionManagerImpl` constructor (`session_manager.dart:55-57`) reads `_cachedScope` synchronously, leaving `_cachedParent`/`_cachedChild` `null` until `getSession()` is awaited.
   - `appRouterProvider` (`app_router.dart:114-166`) builds `GoRouter(initialLocation: '/welcome')` with a **synchronous** `redirect` reading `sessionManager.currentSession` (`:120`), **without** `ref.watch(activeSessionStreamProvider)` or a `refreshListenable`.
   - **Impact:** (a) Cold-opening `/parent/dashboard` or `/child/dashboard` redirects to login before secure storage loads; (b) login/logout/role-switch does not automatically re-run `GoRouter.redirect`.
3. **`ARC03-GAP-03` (P1 — Legacy Riverpod, side effects in `build()`, & un-serialized mutations):**
   - **37 files** import `package:flutter_riverpod/legacy.dart` (`StateNotifierProvider`, `StateProvider`).
   - `aiProcessingControllerProvider` (`analytics_providers.dart:53-62`) calls `controller.startProcessing(...)` **inside the provider body** — side effects in provider construction can fire twice on rebuild unless guarded.
   - `ParentSettingsController.toggleSetting` (`parent_settings_page.dart:225-280`) and `ParentPortal` toggles fire un-serialized full-snapshot mutations and revert to stale snapshots on failure (`SHR05-GAP-02`).
4. **`ARC03-GAP-04` (P2 — Unsafe downcasts & mixed paradigms):**
   - `parentScheduleRepositoryProvider` / `childScheduleRepositoryProvider` (`schedule_providers.dart:37-44`) cast `ref.watch(scheduleRepositoryProvider) as ParentScheduleRepository` — a runtime `TypeError` risk instead of typed providers.
   - `parent_dashboard_page.dart` (1,570 lines) mixes 19 `setState`/local state calls with external controllers.

---

## D. Canonical Riverpod 3 Specification

### D.1 API Selection Rules (Modern Riverpod 3 Only)

| Use Case | Canonical API | Replaces (Legacy — Do Not Use in New Code) |
|---|---|---|
| Singleton dependency (Dio, storage, repository, gateway) | `Provider<T>((ref) => ...)` + `ref.onDispose` if closable | `Provider` from `legacy.dart` |
| Simple async server read (no local mutation) | `FutureProvider.autoDispose.family<T, Key>((ref, key) async => ...)` | `FutureProvider` throwing `Exception(msg)` |
| Stream of session / connectivity / SSE events | `StreamProvider.autoDispose<T>((ref) => stream)` | Manual `StreamSubscription` in `initState` without cancel |
| Feature controller with mutations & complex state | **`NotifierProvider.autoDispose[.family]<C, S, Arg>(C.new)`** where `C extends Notifier<S>` / `AutoDisposeFamilyNotifier<S, Arg>` | `StateNotifierProvider` + `StateNotifier<S>` (`legacy.dart`) |
| Server-backed entity with mutations (e.g., `EntitlementController`, `AdminUsersController`) | **`AsyncNotifierProvider.autoDispose[.family]<C, T, Arg>`** where `C extends AsyncNotifier<T>` | `StateNotifier<AsyncValue<T>>` |
| Simple UI filter/toggle owned by one widget | Local `State` in `ConsumerStatefulWidget` (lift to `Notifier` only if shared across widgets) | Global `StateProvider` (`legacy.dart`) |

### D.2 Preserving `ApiError` Across Async Boundaries (`ARC03-GAP-01`)

- **Rule:** Never `throw Exception(err.message)`. When a `FutureProvider`/`AsyncNotifier` receives `ApiFailure(:final error, :final stackTrace)`:
  - Throw the **`ApiError` object itself** (`Error.throwWithStackTrace(error, stackTrace)`), because `ApiError implements Exception` (`api_error.dart:16`).
  - Widgets then use a shared `AsyncValueX` helper (`SHR-04` §H.3) that checks `error is ApiError` to route `401` → re-login, `403` Premium → `UpgradePromptCard`, `404` → `EmptyState`, `429` → countdown, `network` → offline retry.
  - Alternatively, for non-blocking optional sections (e.g., `todayEnrichmentProvider`, `reportInsightsProvider`), return a typed `SectionResult<T>` or keep `ApiResult<T>` as the provider's data type when partial failure must not blank the parent screen (`PAR15-GAP-05`).
- **Preserve previous data on refresh:** Use `AsyncValue.copyWithPrevious` / `AsyncLoading<T>().copyWithPrevious(current)` so pull-to-refresh shows a subtle progress bar instead of flashing skeletons.

### D.3 Side-Effect-Free `build()` & Lifecycle Cleanup (`ARC03-GAP-03`)

- **`build()` must be synchronous or a pure `Future`/`Stream`:** Never start timers, polling, or navigation inside a provider body (`analytics_providers.dart:58-60`). Trigger flows from the page's `initState` (`ref.read(controllerProvider.notifier).start(...)`) or a `ref.listen` in the page.
- **Always register cleanup in `build()`:**
  - `ref.onDispose(() { _timer?.cancel(); _pollSub?.cancel(); _sseCancelToken?.cancel(); })`.
  - Guard async completions with `if (!ref.mounted) return;` before setting `state` after an `await`.
- **Debounce/cancel superseded queries:** When a filter/search changes rapidly (`ADM12-GAP-03`), cancel the prior `CancelToken` via `ref.onDispose` on the family instance.

### D.4 Family Keys & Role Isolation

- **Key every user-scoped provider by explicit identity:** Use `(role, childId)` or `(role, childId, resourceId)` records as family arguments (e.g., `entitlementProvider((role: role, childId: childId))`, `briefingProvider((childId: childId, date: date))`).
- **Never read `sessionManager.currentSession?.actorId` silently inside a family provider** (`analytics_providers.dart:51`) without keying on it — a role/account switch on the same `testId` would otherwise reuse the previous user's cached provider.
- **Invalidate on auth change:** When `activeSessionProvider` changes UID/role, `ref.invalidate` user-scoped caches (or scope the `ProviderScope` / shell subtree by `session.actorId` key) so zero cross-account state survives (`SHR-01` Step 7).

### D.5 Mutation Serialization & Optimistic Updates (`SHR05-GAP-02`)

- **Read-modify-write mutations (settings toggles, plan edits, cart-like builders):**
  1. Maintain a monotonically increasing `_revision` in the controller and a `Future` chain (`_queue = _queue.then((_) => _flush())`).
  2. Apply optimistic state immediately and enqueue the **latest full desired snapshot** (or `PATCH` changed fields once backend supports it).
  3. When a request fails, roll back **only if `_revision == capturedRevision`**; otherwise let the queued newer snapshot run.
- **Idempotent create/pay/submit actions:** Disable the triggering button (`isLoading`) **and** carry an idempotency key where supported (`SHR-07`).

---

## E. Bootstrap & Router-Reactivity Workflow (`ARC03-GAP-02`)

```mermaid
sequenceDiagram
    autonumber
    participant Main as main.dart / ProviderScope
    participant Boot as sessionBootstrapProvider (FutureProvider)
    participant SM as SessionManager
    participant SS as FlutterSecureStorage
    participant Router as GoRouter (refreshListenable / ref.watch)
    participant UI as Splash → Role Shell / Login

    Main->>Boot: App cold start
    Boot->>SM: hydrate() (read active_role + await getSession(activeRole))
    SM->>SS: Read encrypted session for active role
    alt Valid & coherent session found
        SS-->>SM: Session(role, actorId, token, refreshToken)
        SM->>SM: Populate _cachedSession + emit activeSession
        Boot-->>Router: Ready (authenticated, role=R)
        Router->>UI: Deep link /role/home (or requested ?redirect=)
    else No session / corrupt / expired
        SS-->>SM: null (corrupt role slot purged)
        Boot-->>Router: Ready (unauthenticated)
        Router->>UI: Role-choice / role login (?redirect=<original>)
    end
    Note over Router,SM: Router listens to session changes (refreshListenable / ref.watch)<br/>so login, logout & SessionExpired re-evaluate redirect immediately
```

---

## F. Provider Lifetime & Invalidation Matrix

| Provider Kind | `autoDispose`? | Survives Tab Switch? | Invalidated When |
|---|---|---|---|
| `dioProvider`, `sessionManagerProvider`, `*RepositoryProvider` | **No** (singletons) | Yes | Never during app run (unless `AppConfig` changes) |
| `sessionBootstrapProvider` / `activeSessionProvider` | **No** (app-root) | Yes | Logout, login, token refresh, `SessionExpired` |
| `entitlementProvider(childId)`, `subscriptionProvider(uid)` | **Yes** (or `keepAlive` with explicit invalidation) | While shell alive | After `/verify` or `/reconcile` success, admin revoke `403`, app resume |
| Feature list/detail queries (`schedule`, `results`, `pyq`, `adminUsers`) | **Yes** | Briefly (until branch unmounts) | Pull-to-refresh (`ref.invalidate`), filter/page change, mutation success |
| Screen workflow controllers (`testRunner`, `ctgBuilder`, `checkout`, `settings`) | **Yes** | No (state reset on fresh entry unless restored from `LocalDataSource`) | Screen pop/dispose; explicit reset |
| Timers / polling (`AiProcessingController`, test countdown) | **Yes** + `ref.onDispose` cancel | Paused/resumed explicitly by lifecycle | Test submit, screen dispose, app backgrounded (test timer uses wall-clock deadline) |

---

## G. Session & Cross-Feature State Contract

1. **Single session source of truth:** Widgets read `ref.watch(activeSessionProvider)` (backed by `SessionManager`), never a separate `isLoggedIn` boolean in a feature controller (`SHR-01`).
2. **Role-scoped invalidation:** On `SessionManager.switchTo(role)` or logout:
   - Cancel active SSE/polling controllers for the outgoing scope.
   - Purge local user caches (`ARC-02` Step 1).
   - Invalidate feature providers so the incoming role never sees the outgoing role's data.
3. **Cross-feature reads:** Read only public providers (e.g., `entitlementProvider`, `activeSessionProvider`, `selectedChildProvider`) — never reach into another feature's private controller state (`ARC-01` §E).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Add a bootstrap gate before `runApp`/router (`ARC03-GAP-02`):**
   - Add `sessionBootstrapProvider = FutureProvider<Session?>((ref) => ref.watch(sessionManagerProvider).hydrate())` that awaits reading the persisted active role's session into memory.
   - Gate `EklavyaApp`'s router creation on bootstrap completion (show branded `GlassBackground` + `SkeletonLoader`/splash while `AsyncLoading`), or pass a `refreshListenable` (`ValueNotifier`) updated by `ref.listen(activeSessionProvider)` and defer initial redirect until `bootstrap` finishes.
   - Make `appRouterProvider` `ref.watch(activeSessionProvider)` (or bridge to `GoRouter.refresh`) so login/logout/expiry re-run `redirect` automatically (`ARC-04`).
2. **Preserve `ApiError` in all async providers (`ARC03-GAP-01`):**
   - Replace every `throw Exception(err.message)` in `schedule_providers.dart`, `analytics_providers.dart`, and other `FutureProvider`s with `Error.throwWithStackTrace(err, stackTrace)` (or return typed `ApiResult` for optional sections).
   - Add `AsyncValueX<T>.toErrorState({required VoidCallback onRetry, VoidCallback? onUpgrade})` in `core/widgets/` mapping `ApiError` per `SHR-04` §D.
3. **Migrate off `flutter_riverpod/legacy.dart` incrementally (`ARC03-GAP-03`):**
   - **Do not do a risky big-bang rewrite.** Convert controllers to `Notifier` / `AsyncNotifier` **one feature at a time** as they are touched for Waves 0–5 (`PAR-19`, `ADM-21`, `STU-23`), starting with `PaymentController` (`SHR-07`), `ParentSettingsController` (`SHR-05`), and `ParentDashboardController`.
   - Remove `legacy.dart` imports file-by-file until grep returns 0 matches.
4. **Remove side effects from provider bodies & unsafe casts (`ARC03-GAP-03`/`04`):**
   - Move `controller.startProcessing(...)` (`analytics_providers.dart:58-60`) into `AiProcessingStatusPage.initState` (or a guarded `ref.listen`); cancel polling in `ref.onDispose`.
   - Replace `as ParentScheduleRepository` / `as ChildScheduleRepository` (`schedule_providers.dart:38, 43`) with providers that construct `ScheduleRepositoryImpl` typed directly as the requested interface.
5. **Add mutation queue + revision guard:** Apply §D.5 to `ParentSettingsController` (`parent_settings_page.dart:225-280`) and Web-equivalent logic (`SHR-05` Step 3).
6. **Standardize test harness:** Provide `ProviderContainer` / `pumpWithRoleRouter` helpers in `test/helpers/` overriding `sharedPreferencesProvider`, `secureStorageProvider` (`FakeSecureStorage`), and repository providers — never hitting real HTTP in unit/widget tests.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix cold-start hydration & router reactivity (`ARC03-GAP-02`):** Add `SessionManager.hydrate()` + `sessionBootstrapProvider`; gate initial route resolution and bridge session changes to `GoRouter` refresh | Cold-opening `/parent/dashboard` or `/child/dashboard` restores session without bouncing to login; logout redirects immediately | `SHR-01` Step 4; `ARC-04` |
| 2 | **Preserve `ApiError` in `AsyncValue` (`ARC03-GAP-01`):** Replace `throw Exception(err.message)` across providers; add `AsyncValueX` error mapper (`SHR-04`) | UI distinguishes `403` Premium, `404` empty schedule, `429` cap, and offline retry | `SHR-04` Step 4 |
| 3 | **Fix side effects in provider `build()` & unsafe downcasts (`ARC03-GAP-03`/`04`):** Move `startProcessing` out of `analytics_providers.dart`; type schedule repository providers directly; add `ref.onDispose` cancellation to all timers/streams | Zero duplicate polling on rebuild; zero `TypeError` downcasts | Step 2 |
| 4 | **Serialize optimistic mutations (`SHR05-GAP-02`):** Implement `_revision` + queued flush in `ParentSettingsController` and other read-modify-write controllers | Rapid multi-toggle flips persist exact final state | `SHR-05` Step 1 |
| 5 | **Scope family providers by `(role, childId)` & invalidate on auth change:** Update entitlement, analytics, schedule, briefing, and admin providers | Zero cross-role/cross-child cached data leaks | Step 1; `ARC-02` Step 1 |
| 6 | **Migrate legacy `StateNotifier`/`StateProvider` to `Notifier`/`AsyncNotifier` per feature slice:** Convert controllers as each module is completed; remove `legacy.dart` imports | 0 imports of `flutter_riverpod/legacy.dart` (`ARC03-GAP-03`) | Steps 1–5; `PAR-19` / `ADM-21` waves |
| 7 | **Build shared Riverpod test harness & run §J suite:** Add `ProviderContainer` overrides + `pumpWithRoleRouter`; run cold-start, race, disposal, and role-switch tests | Deterministic, fast state tests on CI | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC03-T01` | Cold-start deep link with saved session (`ARC03-GAP-02`) | Widget/router test | Stored Parent/Student/Admin session hydrates before first redirect; `/parent/dashboard`, `/child/dashboard`, `/superadmin` open directly without flashing login |
| `ARC03-T02` | Router reacts to login, logout & `SessionExpired` | Widget/router test | Login redirects to role home; logout/`SessionExpired` immediately redirects to role login and blocks Back into protected routes |
| `ARC03-T03` | `ApiError` preserved through `AsyncValue` (`ARC03-GAP-01`) | Unit + widget test | `403` Premium renders `UpgradePromptCard`; `404` schedule renders "Generate Schedule" `EmptyState`; `503`/offline renders `ErrorState` with `requestId` (`PAR12-GAP-03`) |
| `ARC03-T04` | Refresh keeps previous data | Widget test | Pull-to-refresh on Dashboard/Schedule keeps existing cards visible with progress indicator instead of blank skeleton |
| `ARC03-T05` | No side effects on provider rebuild (`ARC03-GAP-03`) | Unit test | Rebuilding `aiProcessingControllerProvider` / watching a controller twice starts **exactly one** polling loop |
| `ARC03-T06` | Disposal cancels timers, polling & SSE | Widget test | Popping test runner / AI stream / tracker cancels `Timer`, `StreamSubscription`, and `CancelToken`; zero "setState after dispose" errors |
| `ARC03-T07` | Rapid optimistic toggle queue (`SHR05-GAP-02`) | Unit + widget test | 5 toggles in <1s with out-of-order/failed responses persist exact final state after refresh |
| `ARC03-T08` | Family key isolation across children & roles | Unit test | `childId=S3a` vs `S3b` and Parent vs Student hold independent provider states; switching invalidates stale cache |
| `ARC03-T09` | Async completion after dispose (`ref.mounted`) | Unit test | Slow repository response completing after screen pop does not throw or mutate disposed state |
| `ARC03-T10` | Zero legacy Riverpod imports | Grep / CI lint | `grep -r "flutter_riverpod/legacy.dart" lib/` returns **0** files once migration completes (`ARC03-GAP-03`) |
| `ARC03-T11` | No unsafe repository downcasts (`ARC03-GAP-04`) | `flutter analyze` + grep | 0 `as ParentScheduleRepository` / `as ChildScheduleRepository` runtime casts |
| `ARC03-T12` | No real HTTP in unit/widget state tests | CI test audit | All state tests run offline via overridden repository/Dio fakes |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC03-GAP-01` (P1 — `FutureProvider`s discard `ApiError` type/status/requestId via `throw Exception(err.message)`):**
   - **Evidence:** `schedule_providers.dart:54, 66, 78`; `analytics_providers.dart:72, 83, 94, 105`.
   - **Impact:** UI cannot distinguish `403` Premium, `404` not-yet-generated schedule, `429` cap, or network outage (`PAR12-GAP-03`, `SHR-04`).
   - **Required fix:** Step 2.

2. **`ARC03-GAP-02` (P1 — Cold-start session hydration & GoRouter refresh gap):**
   - **Evidence:** `SessionManagerImpl` constructor (`session_manager.dart:55-57`) only reads `_cachedScope` synchronously; `appRouterProvider` (`app_router.dart:114-166`) reads `sessionManager.currentSession` synchronously with `initialLocation: '/welcome'` and neither awaits hydration nor watches `activeSessionStreamProvider` / sets `refreshListenable`.
   - **Required fix:** Step 1.

3. **`ARC03-GAP-03` (P1 — 37 legacy `flutter_riverpod/legacy.dart` files, side effects in provider body & un-serialized optimistic mutations):**
   - **Evidence:** 37 files import `legacy.dart`; `analytics_providers.dart:58-60` calls `controller.startProcessing(...)` in the provider body; `parent_settings_page.dart:225-280` fires un-serialized full-snapshot updates with stale-snapshot rollback (`SHR05-GAP-02`).
   - **Required fix:** Steps 3, 4 & 6.

4. **`ARC03-GAP-04` (P2 — Unsafe repository downcasts & unkeyed session reads in families):**
   - **Evidence:** `schedule_providers.dart:38, 43` (`as ParentScheduleRepository` / `as ChildScheduleRepository`); `analytics_providers.dart:51` reads `session.currentSession?.actorId` inside a `testId`-only family key.
   - **Required fix:** Steps 3 & 5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Do **not** add `riverpod_generator` unless the owner approves another build-runner dependency; handwritten `NotifierProvider.autoDispose.family` is explicit and matches existing code.
- **Recommendation:** Keep `ProviderScope` at `main.dart` and use `ref.invalidate` / family keys rather than nested `ProviderScope`s except when scoping a multi-step wizard or test runner.
- **Recommendation:** Use wall-clock `endAt` timestamps (not decrementing counters alone) for test timers so backgrounding the app cannot freeze or extend CBT time (`STU-10`).
- **Assumption:** Server state is never mutated optimistically for payments, entitlements, or test scores — those update UI **only** after server confirmation (`SHR-06`/`07`).
