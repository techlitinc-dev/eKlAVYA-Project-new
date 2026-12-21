# ARC-06 — Flutter Repository Layer Specification

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-06` |
| **Module Name** | Canonical Repository Layer: Remote + Local Orchestration, Token Ownership, Offline Cache Fallback, Error Isolation & Complete Repository Inventory |
| **Persona** | **Architecture (Shared)** — Student, Parent, and SuperAdmin repositories in `Android_App/` |
| **Priority** | **P1** (**manual token plumbing & hardcoded `Role.parent` in `getStudentHistory`** `ARC06-GAP-01`; **local cache-write exceptions misreported as server `500`/decode failures** `ARC06-GAP-03`; **offline cache fallback unmarked & unused in `ScheduleRepositoryImpl`** `ARC06-GAP-04`; **15-line try/catch duplication leaking `e.toString()`** `ARC06-GAP-02`; **missing payment-history, reminder & admin repositories** `ARC06-GAP-05`) |
| **Dependencies** | `ARC-02` (`ARCHITECTURE_PATTERN.md`), `ARC-05` (`DATA_MODELS.md`), `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`), `SHR-06`/`07` (subscription/payment); detailed companion `ARC-07` (`SERVICE_LAYER.md`) |
| **Current implementation status** | **Partially implemented.** 13 `*RepositoryImpl` classes coordinate `*RemoteDataSource` (+ optional `*LocalDataSource`) and return `ApiResult<T>`. **However:** `ScheduleRepositoryImpl` manually fetches tokens via `SessionManager.requireToken` (hardcoding `Role.parent` in `getStudentHistory:234`), cache writes sit inside the network `try/catch` (disk errors become `FETCH_FAILED`/`GENERATE_FAILED` `500`s), only `AnalyticsRepositoryImpl.getReport` falls back to cache on network error (without marking data as cached), and every method duplicates a 15-line `try/catch` block |
| **Source files analysed** | `Android_App/lib/features/schedule/data/repositories/schedule_repository_impl.dart` (full 309 lines), `Android_App/lib/features/auth/data/repositories/session_repository_impl.dart` (full file), `Android_App/lib/features/analytics/data/repositories/analytics_repository_impl.dart` (full file), `Android_App/lib/features/parent/data/repositories/parent_repository_impl.dart` (425 lines), `Android_App/lib/features/payment/data/repositories/payment_repository_impl.dart`, `Android_App/lib/features/{ai_hub,child,custom_test,mentor,onboarding,pyq,revision,tools}/data/repositories/*.dart` |

---

## B. Module Purpose & Design Rules

- **Role of a Repository:** A repository is the **single data-access facade for one domain aggregate** (e.g., `Schedule`, `Subscription`, `Entitlements`, `AdminUsers`). It coordinates remote API calls (`*RemoteDataSource`) and local persistence (`*LocalDataSource`), maps wire DTOs to domain models (`ARC-05`), and returns typed `ApiResult<T>` (`SHR-03`).
- **Five non-negotiable rules:**
  1. **No UI or navigation logic:** Repositories never touch `BuildContext`, show `SnackBar`s, or navigate.
  2. **One token owner:** `AuthInterceptor` (`SHR-03`) attaches the active role's Bearer token and refreshes on `401`. Repositories do **not** manually read/pass tokens for ordinary active-role calls (`ARC06-GAP-01`).
  3. **Isolate cache writes from network truth:** A successful server response stays `ApiSuccess` even if writing to local cache fails (`ARC06-GAP-03`).
  4. **Label cached data explicitly:** Offline fallback returns `CachedResult<T>` (`isFromCache: true`, `cachedAt`) — never silently masquerade stale disk data as a live `200` (`ARC06-GAP-04`).
  5. **Zero raw exception strings:** All failures map through `guardApiCall` → `ApiErrorMapper` (never `message: e.toString()` to UI, `ARC06-GAP-02`).

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Comparison of Existing Repository Implementations

| Repository | Dependencies Injected | Token Handling | Local Cache Strategy | Confirmed Defects |
|---|---|---|---|---|
| `PaymentRepositoryImpl` (`payment_repository_impl.dart`) | `PaymentRemoteDataSource` | Relies on `AuthInterceptor` | None | Raw `e.toString()` on non-Dio errors (`:21`); only 3 methods (`GAP-04`) |
| `ParentRepositoryImpl` (`parent_repository_impl.dart`, 425 lines) | `ParentRemoteDataSource` | Relies on `AuthInterceptor` | None | Same 15-line `try/catch` repeated ~20 times; returns wire DTOs directly |
| `SessionRepositoryImpl` (`session_repository_impl.dart`) | `AuthRemoteDataSource`, `SessionManager` | Owns saving/clearing sessions | `SecureSessionStorage` via `SessionManager` | Coherence validation (`:25-96`) is good, **but** requires non-empty `refreshToken` (`:29` → blocks SuperAdmin); manual `refresh` duplicates `AuthInterceptor` |
| `ScheduleRepositoryImpl` (`schedule_repository_impl.dart`, 309 lines) | `ScheduleRemoteDataSource`, `ScheduleLocalDataSource`, `SessionManager` | **Manually** calls `requireToken(Role.parent/child)` and passes `authToken:` (`:28-49`) | Saves `last_schedule_{studentId}` on generate/update/getActive; **never reads cache on failure** (`:202-226`) | **1)** `getStudentHistory` hardcodes `Role.parent` (`:234`) → fails for logged-in Students. **2)** `_getTokenForActiveOrRole` swallows `NoSessionException` → `null` (`:38-39`). **3)** Cache write inside network `try` (`:211`) turns disk error into `FETCH_FAILED` `500` |
| `AnalyticsRepositoryImpl` (`analytics_repository_impl.dart`) | `AnalyticsRemoteDataSource`, `AnalyticsLocalDataSource` | Relies on `AuthInterceptor` | Caches report on `getReport`; **falls back to cache on `ApiErrorType.network`** (`:66-71`) | Cached fallback returned as plain `ApiSuccess(cached)` with **no staleness indicator**; `catch` sets `httpStatus: 200` with raw `$e` (`:78`); unscoped local keys (`ARC02-GAP-03`) |

### C.2 Confirmed Repository Defects

1. **`ARC06-GAP-01` (P1 — Manual token plumbing & wrong-role token demand):**
   - `schedule_repository_impl.dart:234`: `getStudentHistory(studentId)` calls `_getTokenForActiveOrRole(Role.parent)`, so a **Student** viewing their own schedule history gets `ApiFailure(code: 'UNAUTHORIZED', httpStatus: 401)` despite holding a valid Student session.
   - Mixed conventions: some repositories require `SessionManager` + `authToken`, others rely on `AuthInterceptor` — doubling refresh/race surface (`SHR-03`).
2. **`ARC06-GAP-02` (P1/P2 — Copy-pasted `try/catch` blocks & raw `e.toString()` in `ApiError.message`):**
   - `parent_repository_impl.dart:23-31, 42-50, 61-69, …` repeats identical blocks mapping non-Dio exceptions to `INTERNAL_ERROR` with `message: e.toString()` — leaking raw Dart type errors to UI text (`SHR-04` forbids raw exception strings).
3. **`ARC06-GAP-03` (P1 — Local cache-write failures misreported as server/network failures):**
   - `schedule_repository_impl.dart:50, 85, 123, 211` and `analytics_repository_impl.dart:40, 61` `await _local.save...` **inside** the remote `try` block. A `SharedPreferences` disk failure converts a valid server `200` into `GENERATE_FAILED` / `FETCH_FAILED` (`500`) or `DECODE_ERROR`.
4. **`ARC06-GAP-04` (P1 — Offline fallback either missing or unmarked):**
   - `ScheduleRepositoryImpl.getActiveSchedule` (`:202-226`) writes `last_schedule_{studentId}` on success but returns `ApiFailure` on network error instead of reading it (`getCachedSchedule` exists at `:296` unused by the read path).
   - `AnalyticsRepositoryImpl.getReport` (`:66-71`) returns cached data as `ApiSuccess(cached)` with no `isFromCache` / `cachedAt` metadata — UI cannot show "Offline — showing last saved report" (`SHR-04` §H.5).
5. **`ARC06-GAP-05` (P1 — Missing repositories for planned modules):**
   - No `SuperAdminRepository` (`GAP-02`), no `ReminderRepository` (`SHR-05`), no `HelpRepository` (`PAR-16`), and `PaymentRepository` lacks status/history/reconcile/cancel (`SHR-07`).

---

## D. Canonical Repository Specification

### D.1 Standard Read Algorithm (Network-First with Offline Fallback)

For every read method `getX(...)`:

1. **Wrap remote call in `guardApiCall`:**
   - Call `remoteDataSource` via `dioProvider` (let `AuthInterceptor` attach the active role's token).
   - Parse DTO → domain model (`ARC-05` strict required fields).
2. **On success:**
   - Write to `localDataSource` inside a **separate non-fatal `guardCacheWrite`** (`try/catch` logging a sanitized warning — **never** changing the `ApiSuccess` result).
   - Return `ApiSuccess(CachedResult(data: model, isFromCache: false, fetchedAt: now))` (or plain `T` for non-cacheable endpoints).
3. **On failure (`ApiFailure`):**
   - **Do not** fall back to cache for `401`, `403` (permission/premium revoked), or `422` — those must reach the UI immediately.
   - **Only** on `ApiErrorType.network`, `429`, or `5xx` (`500`/`502`/`503`/`504`): read `localDataSource` for the **same `studentId` + params key**.
   - If a non-expired cache entry exists → return `ApiSuccess(CachedResult(data: cached, isFromCache: true, fetchedAt: entry.savedAt))`.
   - Otherwise → return the original `ApiFailure(error)`.

### D.2 Standard Mutation Algorithm (Create / Update / Delete / Submit)

1. **Validate inputs** via domain validators before network I/O where possible.
2. **Attach `Idempotency-Key`** header (UUID v4) for payment orders, test submissions, admin grants, and assignment creation where supported by the backend (`SHR-07`, `ADM-21`).
3. **Execute remote mutation** via `guardApiCall`; parse typed response.
4. **Update/invalidate local cache outside the failure path:**
   - If local write succeeds → keep cache consistent.
   - If local write fails → log warning; still return `ApiSuccess(remoteResult)` (server is authoritative).
5. **Return `ApiResult<DomainModel>`** — controllers invalidate dependent Riverpod query providers (`ARC-03` §F).

### D.3 Token & Role Rules (`ARC06-GAP-01`)

| Scenario | Rule |
|---|---|
| Active-role screen (Dashboard, Mentor, PYQ, Results, Admin lists) | **No token parameter** on repository/DS methods — `AuthInterceptor` attaches the active role's token |
| Explicit cross-role check (e.g., checking if a Parent session *also* exists before showing "Switch to Parent") | Pass `AppRole` explicitly to `SessionManager.getSession(role)`; never hardcode `Role.parent` in a shared Student/Parent method (`schedule_repository_impl.dart:234`) |
| Pre-auth calls (login, register, forgot/reset password, confirm OTP) | Use `refreshDioProvider` (bare Dio) or public-route allowlist (`SHR-03`) |
| Refresh after `401` | Owned **exclusively** by `AuthInterceptor` — repositories never loop on `401` |

### D.4 Pagination, Cancellation & Single-Flight Reads

- **Pagination:** Accept `{limit = 20, offset = 0}` or `cursor`; return `PagedResult<T>{items, total, limit, offset, nextCursor}` (`ARC-05` §E.2). Never fetch all pages in a loop inside a repository.
- **Cancellation:** Accept optional `CancelToken? cancelToken` and forward it to Dio so disposed screens cancel in-flight reads/SSE (`SHR-03` Step 6).
- **Single-flight deduplication:** For hot endpoints (`/api/hermes/entitlements`, `/api/payment/subscription/{uid}`), deduplicate concurrent identical in-flight GETs per key so 4 cards mounting together trigger **1** HTTP request.

---

## E. Repository Workflows

### E.1 Read with Isolated Cache Write & Marked Offline Fallback

```mermaid
sequenceDiagram
    autonumber
    participant C as Controller / FutureProvider
    participant R as RepositoryImpl
    participant G as guardApiCall / guardCacheWrite
    participant DS as RemoteDataSource (Dio)
    participant LS as LocalDataSource
    participant BE as FastAPI

    C->>R: getActiveSchedule(studentId)
    R->>G: guardApiCall(() => remote.getActiveSchedule(studentId))
    G->>DS: GET /api/schedule/student/{id} (AuthInterceptor adds Bearer)
    alt Server 200 OK
        DS-->>G: ScheduleDto → Schedule
        G-->>R: ApiSuccess(schedule)
        R->>G: guardCacheWrite(() => local.save(studentId, schedule))
        Note over G,LS: Failure here logs warning ONLY —<br/>never converts 200 into 500 (ARC06-GAP-03)
        R-->>C: ApiSuccess(CachedResult(data, isFromCache: false))
    else Network / 5xx failure
        DS-->>G: DioException → ApiError(network / server)
        G-->>R: ApiFailure(error)
        alt Error is network / 5xx (NOT 401/403/422)
            R->>LS: read(studentId)
            alt Valid unexpired cache exists
                LS-->>R: CachedEntry(schedule, savedAt)
                R-->>C: ApiSuccess(CachedResult(data, isFromCache: true, cachedAt))<br/>UI shows "Offline — last updated HH:mm"
            else No cache
                R-->>C: ApiFailure(error) → ErrorState + Retry
            end
        else 401 / 403 / 422
            R-->>C: ApiFailure(error) (never serve stale cache on auth/premium denial)
        end
    end
```

---

## F. Complete Repository Inventory & Ownership

### F.1 Shared & Authentication Repositories

| Repository | Remote / Local DS | Endpoints (`/api/...`) | Cache Policy |
|---|---|---|---|
| `SessionRepository` | `AuthRemoteDataSource` + `SessionManager` (`SecureSessionStorage`) | `/auth/login/*`, `/auth/token/refresh[/child]`, `/auth/logout[/child]`, `/auth/me[/child]`, `/superadmin/login`, `/superadmin/logout`, `/auth/password/*` | Secure session per role; hydrate on bootstrap (`ARC-03`) |
| `VerificationRepository` (split from `ParentRepository`) | `AuthRemoteDataSource` | `/verify/email/send` (Bearer), `/verify/email/confirm`, `/verify/phone/send` (Bearer), `/verify/phone/confirm` | NetworkOnly; never cache OTPs |
| `OnboardingRepository` (single merged owner — `ARC01-GAP-01`) | `OnboardingWizardRemoteDataSource` | `/onboarding/preferences`, `/onboarding/status`, `/exam/*` | NetworkOnly + invalidate on completion |

### F.2 Student & Shared Learning Repositories

| Repository | Endpoints (`/api/...`) | Local Cache / Offline Policy |
|---|---|---|
| `StudentHomeRepository` | `/student/dashboard/*`, `/hermes/today`, `/hermes/gamification`, `/targets/daily-dose*` | Section-level NetworkOnly + pull-to-refresh |
| `StudentProfileRepository` / `ChildManagementRepository` | `/onboarding/child*`, `/parent/children*` | NetworkOnly; explicit `child_id` |
| `DiagnosticTestRepository` | `/diagnostic-test/*` (list, metadata, start, submit, generation status) | **Drafts:** `TestLocalDataSource` namespaced by `studentId` (`ARC-02` §G); strip answer keys (`ARC-05`) |
| `CustomTestRepository` | `/cpyqb/*` (CTG generate, questions, submit, report) | `CbtLocalStore` (`ownerId` required); persist pending submission for retry |
| `AnalyticsRepository` | `/analytics/*` (generate, report, history, insights, weak topics) | **NetworkFirstWithOfflineFallback** on `getReport` returning `CachedResult` (`ARC06-GAP-04` fix) |
| `MentorRepository` | `/hermes/chat`, `/hermes/sessions*`, `/hermes/quiz/issue`, `/hermes/quiz/submit`, `/hermes/topics`, `/hermes/progress` | NetworkOnly; check `chat_turns` cap from server (`SHR-09`) |
| `AiHubRepository` | `/ai-hub/vision/ocr`, `/ai-hub/chat/stream` (SSE) | Ephemeral; `CancelToken` on stream (`SHR-04`/`08`) |
| `ScheduleRepository` | `/schedule/*` (generate, regenerate, active, history, day, progress, enrichment) | **NetworkFirstWithOfflineFallback** on `getActiveSchedule` + `getSchedule` using `ScheduleLocalDataSource` (`ARC06-GAP-04` fix) |
| `PyqRepository` | `/cpyqb/questions*`, `/cpyqb/filter-metadata`, `/cpyqb/notes*`, `/cpyqb/questions/{id}/report` | Optional chapter-page cache (NetworkOnly MVP) |
| `RevisionRepository` | `/notebook*`, `/rfc/*` (flashcards, error notebook, mastery) | NetworkOnly; invalidate on note save |
| `HomeworkRepository` | `/assignment/student/id/{id}[/analysis|/submit]` | Draft answers namespaced by `studentId` |
| `ToolsRepository` | `/ai-hub/rank/predict`, `/ai-hub/colleges/cutoffs` (`/omr/evaluate` hidden until implemented — `SHR08-GAP-01`) | NetworkOnly; Premium-gated via `EntitlementRepository` |

### F.3 Parent-Specific Repositories

| Repository | Endpoints (`/api/...`) | Local Cache / Offline Policy |
|---|---|---|
| `ParentDashboardRepository` (split from `ParentRepository`) | `/parent/dashboard/{cid}`, `/parent/children`, `/hermes/parent/overview` | NetworkOnly; section-isolated providers |
| `ParentReportsRepository` | `/parent/reports/weekly/{cid}`, `/hermes/summary/*`, `/hermes/parent/weekly` | NetworkFirstWithOfflineFallback for last generated briefing |
| `ParentMonitoringRepository` | `/parent/goals*`, `/diagnostic-test/*` (schedule/status), `/analytics/student/{cid}` | NetworkOnly; explicit `child_id` |

### F.4 Billing, Notifications, Help & SuperAdmin Repositories

| Repository | Endpoints (`/api/...`) | Local Cache / Offline Policy |
|---|---|---|
| `SubscriptionRepository` (`PaymentRepository` expanded — `SHR-06`/`07`) | `/payment/plans`, `/payment/subscription/{uid}`, `/payment/create-order`, `/payment/verify`, `/payment/transactions/{uid}`, `/payment/cancel/{uid}`, `/payment/reconcile/{orderId}` | Persist pending `order_id` per UID for interrupted-payment recovery (`SHR-07` §H.3) |
| `EntitlementRepository` | `/hermes/entitlements?child_id=` | Single-flight GET + invalidate on verify/reconcile/resume (`SHR-06`) |
| `ReminderRepository` *(new — `SHR-05`)* | Derived from schedule/today/tests/subscription + `/parent/notifications/settings` | Serialized/patched toggle queue (`SHR05-GAP-02`) |
| `HelpRepository` *(new — `PAR-16`)* | Bundled FAQs + `/health` / `/ready` diagnostics | Local bundled content; PII-free diagnostics (`SHR-04` §F.1) |
| **`SuperAdminRepository`** *(new — `ADM-20`)* | All **36** `/api/superadmin/*` routes (split into `AdminUserRepository`, `AdminBillingRepository`, `AdminContentRepository`, `AdminSystemRepository` if file >500 lines) | NetworkOnly; server-driven pagination/sorting; never cache cross-admin sensitive PII lists to disk |

---

## G. Error Mapping, Staleness & Concurrency Rules

1. **Canonical `ApiError` passthrough:** Repository methods never invent new `code` strings like `'FETCH_FAILED'` or `'GENERATE_FAILED'` with raw `$e` (`schedule_repository_impl.dart:191, 219`) — preserve the `ApiError` from `ApiErrorMapper` (`SHR-03` §E.2) and let the UI choose context-specific copy from `error.type`.
2. **`CachedResult<T>` contract:**

| Field | Type | Meaning |
|---|---|---|
| `data` | `T` | Domain payload |
| `isFromCache` | `bool` | `true` when served from local fallback after network/5xx failure |
| `fetchedAt` | `DateTime?` | When the data was originally fetched from the server (UTC) |

3. **Staleness policy:** Cache fallback is allowed for read-only dashboards/schedules/reports up to **24h** old (test drafts follow test expiry; entitlements/subscription status are **never** served from offline cache to unlock Premium features).
4. **Cache-write isolation:** `guardCacheWrite` catches all storage exceptions, emits a sanitized debug warning (`[Cache] write failed for schedule`), and returns `void` — never throwing into the network path (`ARC06-GAP-03`).
5. **Logout cleanup:** Repositories never hold user data in static fields; all local keys include `studentId` and are cleared by `LocalUserDataPurger` (`ARC-02` Step 1).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Add shared `guardApiCall` & `guardCacheWrite` in `core/network/` (`ARC06-GAP-02`/`03`):**
   - `guardApiCall<T>` maps `DioException` → `ApiErrorMapper.fromDioException` and `FormatException`/`TypeError` → `ApiErrorType.decode` with a safe user message (raw detail only in debug logs).
   - `guardCacheWrite` wraps local reads/writes non-fatally.
   - Replace all copy-pasted `try/catch` blocks in the 13 `*RepositoryImpl` classes with these helpers.
2. **Remove manual token plumbing from `ScheduleRepositoryImpl` (`ARC06-GAP-01`):**
   - Delete `_getTokenForActiveOrRole` and `authToken` parameters from `ScheduleRemoteDataSource` methods; let `AuthInterceptor` attach the active role's token.
   - Fix `getStudentHistory` (`:234`) to work for **both** linked Parent and Student self (backend authorizes via `authorize_student_target`).
3. **Isolate cache writes & implement `CachedResult<T>` (`ARC06-GAP-03`/`04`):**
   - Move `_local.saveLastSchedule` / `_local.cacheReport` out of the remote `try` block into `guardCacheWrite`.
   - Update `getActiveSchedule`, `getSchedule`, and `AnalyticsRepositoryImpl.getReport` to return `CachedResult<T>` on network/5xx fallback (never on `401`/`403`).
4. **Split god-repositories & complete missing methods (`ARC06-GAP-05`):**
   - Split `ParentRepository` (425-line impl + auth/onboarding/monitoring mixed) into `VerificationRepository`, `ParentDashboardRepository`, `ParentReportsRepository`, and `ParentMonitoringRepository` per §F (`ARC-01` Step 4).
   - Expand `PaymentRepository` → `SubscriptionRepository` (`SHR-06`/`07`) and `SessionRepository` (`SHR-01` SuperAdmin + typed profiles `ARC-02`).
5. **Build `SuperAdminRepository` (+ sub-repositories) on §D patterns:**
   - Implement all 36 `/api/superadmin/*` endpoints from `ADM-20` using typed DTOs (`ARC-05`), `guardApiCall`, server-driven pagination, and `CancelToken`; **no disk caching** of admin user/payment/audit lists.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Add `guardApiCall` + `guardCacheWrite` helpers (`ARC06-GAP-02`/`03`):** Implement in `core/network/` with decode-error mapping and sanitized logging | One tested error boundary for all repositories | `ARC-05` Step 1 |
| 2 | **Fix token ownership & `Role.parent` hardcode (`ARC06-GAP-01`):** Remove manual `authToken` plumbing from `ScheduleRepositoryImpl`/`ScheduleRemoteDataSource`; verify Student & Parent `getStudentHistory` both succeed | Active-role requests rely on `AuthInterceptor`; Students can read own history | `SHR-03` Step 4 |
| 3 | **Isolate cache writes & add `CachedResult<T>` (`ARC06-GAP-03`/`04`):** Move local writes out of network `try`; implement offline fallback in schedule & analytics reads with `isFromCache`/`cachedAt`; wire `OfflineBanner` (`SHR-11`) | Disk-full never turns `200` into `500`; offline screens show honest "last updated" label | Step 1; `SHR-04` |
| 4 | **Split `ParentRepository` & type all domain returns (`ARC-02` §D.2):** Extract verification/monitoring/reports repositories; replace DTO/`Map` returns with domain models | Each repository <300 lines with one aggregate responsibility | `ARC-01` Step 4; `ARC-05` Step 5 |
| 5 | **Complete `SubscriptionRepository` & `SessionRepository` (`SHR-06`/`07`):** Add plans/status/history/verify/reconcile/cancel + pending-order persistence; add SuperAdmin login/logout & typed profiles | Full billing & 3-role session support | `SHR-06` Step 5, `SHR-07` Step 5 |
| 6 | **Implement `SuperAdminRepository`, `ReminderRepository`, `HelpRepository` & repository test suite (§J):** Mock remote/local DS with `mocktail`; test success, offline fallback, `403` no-cache, cache-write failure, cancellation | Complete data layer for all 3 personas with high unit coverage | Steps 1–5; `ADM-21` Wave 1 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC06-T01` | Student & Parent `getStudentHistory` (`ARC06-GAP-01`) | Unit test (`mocktail`) | Both roles succeed without demanding `Role.parent` token; no manual `authToken` passed |
| `ARC06-T02` | Cache-write failure on successful `200` (`ARC06-GAP-03`) | Unit test | `local.save` throws → repository still returns `ApiSuccess` with server data |
| `ARC06-T03` | Offline fallback marks cached data (`ARC06-GAP-04`) | Unit + widget test | Network error + valid cache → `CachedResult(isFromCache: true, cachedAt)` → UI shows offline banner; no cache → `ApiFailure` |
| `ARC06-T04` | No stale cache on `401` / `403` / `422` | Unit test | Even when cache exists, `403` (revoked/Premium) and `401` return `ApiFailure` — never serve cached protected data |
| `ARC06-T05` | `24h` cache TTL | Unit test | Cache older than 24h ignored on network failure |
| `ARC06-T06` | Decode failure vs. server `500` (`ARC06-GAP-02`) | Unit test | Malformed JSON → `ApiErrorType.decode` with safe message (no raw `TypeError: ...` text); `500` → `ApiErrorType.server` with `requestId` |
| `ARC06-T07` | Single-flight entitlement/subscription GET | Unit test | 4 concurrent `getEntitlements(childId)` calls issue **1** HTTP request |
| `ARC06-T08` | `CancelToken` propagation | Unit test | Cancelling token cancels underlying Dio request and emits `REQUEST_CANCELLED` without error UI |
| `ARC06-T09` | Pagination contract | Unit test (`test/fixtures/`) | `limit`/`offset`/`cursor` forwarded; `totalCount`/`total` normalized to `PagedResult.total` |
| `ARC06-T10` | Cross-user cache isolation (`ARC02-GAP-03`) | Unit test | Cached schedule/report for Student A never returned for Student B |
| `ARC06-T11` | SuperAdmin repository RBAC error passthrough | Unit test | `403` on non-admin token surfaces `ApiErrorType.authorization`; zero admin PII written to `SharedPreferences` |
| `ARC06-T12` | Zero raw `e.toString()` in repository error messages | Grep / lint | No `message: e.toString()` or `'Failed to ...: $e'` in `lib/features/*/data/repositories/` |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC06-GAP-01` (P1 — Manual token plumbing & `Role.parent` hardcoded in `ScheduleRepositoryImpl.getStudentHistory`):**
   - **Evidence:** `schedule_repository_impl.dart:28-49, 78, 116, 153, 234` (`_getTokenForActiveOrRole(Role.parent)` at `:234`); swallows `NoSessionException` → `null` at `:38-39`.
   - **Required fix:** Step 2.

2. **`ARC06-GAP-02` (P1/P2 — 15-line `try/catch` duplication & raw `e.toString()` leaked into `ApiError.message`):**
   - **Evidence:** `parent_repository_impl.dart:23-31` (repeated ~20×), `session_repository_impl.dart:114-122`, `payment_repository_impl.dart:20-22`, `schedule_repository_impl.dart:63-71` (`'Failed to generate schedule: $e'`).
   - **Required fix:** Step 1.

3. **`ARC06-GAP-03` (P1 — Local cache-write exceptions inside network `try` blocks misreported as server `500`/decode failures):**
   - **Evidence:** `schedule_repository_impl.dart:50, 85, 123, 211`; `analytics_repository_impl.dart:40, 61`.
   - **Required fix:** Steps 1 & 3.

4. **`ARC06-GAP-04` (P1 — Offline cache fallback unmarked in analytics & absent in schedule reads):**
   - **Evidence:** `analytics_repository_impl.dart:66-71` returns plain `ApiSuccess(cached)`; `schedule_repository_impl.dart:202-226` never reads `getCachedSchedule` (`:296`).
   - **Required fix:** Step 3.

5. **`ARC06-GAP-05` (P1 — Missing SuperAdmin, reminder & help repositories; incomplete payment repository):**
   - **Evidence:** `GAP-02`, `GAP-04`, `SHR-05`, `PAR-16`.
   - **Required fix:** Steps 4–6.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Keep repositories **stateless** (no in-memory user caches as mutable fields); use Riverpod providers (`ARC-03`) for in-memory state and `*LocalDataSource` for disk persistence.
- **Recommendation:** Do **not** add a generic `BaseRepository` inheritance hierarchy with complex template methods — small shared functions (`guardApiCall`, `guardCacheWrite`) are simpler and easier to test in Dart.
- **Assumption:** Offline mode is **read-only fallback + local test drafts**; mutations require connectivity and are never queued blindly for later replay except explicit, idempotent test-submission recovery (`ARC-02` §D.4).
