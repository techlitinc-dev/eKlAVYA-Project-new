# SHR-04 — Shared Error Handling, Loading, Empty & Recovery States

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-04` |
| **Module Name** | Shared Error Taxonomy, Exception Propagation, Async/SSE Failure Handling & UI Recovery States |
| **Persona** | **Shared** — Student, Parent, and SuperAdmin across FastAPI, React Web, and Flutter |
| **Priority** | **P1** (**Flutter drops SSE `stage:"error"` frames → blank AI answers on Gemini failure** `SHR04-GAP-03`; **zero React ErrorBoundary + `streamDoubtSolver` swallows errors as `onDone()`** `SHR04-GAP-01`; **`/generate-async` runs synchronously, returns `"queued"` after completion & leaves jobs stuck `in_progress` on failure** `SHR04-GAP-02`; **offline refresh wipes session** `SHR03-GAP-04`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`); paired with `SHR-10` (`THEME_AND_DESIGN_SYSTEM.md`) and `SHR-11` (`COMMON_WIDGETS.md`) |
| **Current implementation status** | **Backend:** Partially implemented — global `core/errors.py` handlers + safe `500` handler exist, but routers frequently convert exceptions to generic `400`/`500` `HTTPException`s and async/SSE failure persistence is inconsistent. **Web:** Partially implemented — `ErrorState`, `EmptyState`, `PermissionDeniedState`, `SkeletonLoader`, `ConfirmDialog` exist in `components/glass/` (imported by only **9** files), **no React ErrorBoundary anywhere**, two divergent SSE helpers. **Flutter:** Partially implemented — shared `ErrorState`/`EmptyState`/`SkeletonLoader` used across **38** feature files and role-scoped `SessionExpirationController` exists, but `SseClient` drops error frames and refresh failures clear sessions on transient network errors |
| **Source files analysed** | `Backend/core/errors.py`, `Backend/main.py:203-262`, `Backend/routers/diagnostic_test_router.py:280-500`, `Backend/routers/sathee_ai_router.py:105-136`, `Backend/services/ai_hub_admissions_service.py:408-502`, `Frontend_Website/src/components/glass/{ErrorState,EmptyState,PermissionDeniedState,SkeletonLoader,ConfirmDialog}.tsx`, `Frontend_Website/src/lib/{api.ts,sse.ts}`, `Android_App/lib/core/design_system/components/{error_state,empty_state,skeleton_loader}.dart`, `Android_App/lib/core/network/{sse_client,auth_interceptor,api_error}.dart`, `Android_App/lib/features/auth/presentation/controllers/session_expiration_controller.dart` |

---

## B. Module Purpose

- **Why this module exists:** To define **one deterministic recovery contract** so that no eKLAVYA screen:
  - Renders a blank AI answer when Gemini fails mid-stream (`SHR04-GAP-03`).
  - Shows `0` KPIs or fake fallback data when Firestore is down (`ADM02-GAP-02`).
  - Logs a user out because their Wi-Fi dropped during token refresh (`SHR03-GAP-04`).
  - Polls a diagnostic job forever because the backend left it `in_progress` after crashing (`SHR04-GAP-02`).
  - White-screens on an uncaught React render error (`SHR04-GAP-01`).
  - Dumps raw `e.toString()` / `HTTP 500: ...` JSON at a student or parent.
- **Who uses it:** Every screen, controller/notifier, repository, and QA test author.
- **Expected outcome:** Every asynchronous operation has explicit **loading, empty, error (retryable vs. terminal), offline, permission/upgrade, and partial-failure** states with preserved user input and a correlation `request_id`.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Exception & Failure Propagation

| Path | Verified Implementation | Failure Risk |
|---|---|---|
| **Global handlers** | `core/errors.py:150-199` (`AppError`, `RequestValidationError`, `StarletteHTTPException`) + `main.py:221-262` (`Exception` → safe `500 INTERNAL_ERROR` with `request_id`, full traceback logged server-side only) | `http_error_handler` mislabels non-404 `HTTPException`s as `VALIDATION_ERROR` and drops `exc.headers` (`SHR03-GAP-01`) |
| **Router `try/except` blocks** | Common pattern: `except HTTPException: raise` → `except ValueError as e: raise HTTPException(400, str(e))` → `except Exception: logger.error(..., exc_info=True); raise HTTPException(500, "<generic>")` (e.g., `login_router.py:175-200`, `diagnostic_test_router.py:412-419`) | Internal `ValueError`s (programming/data bugs) leak raw messages as `400` validation errors; real status semantics (`403` vs `500`, `503` vs `200`) vary by router (`ADM20-GAP-02`) |
| **Async diagnostic jobs** (`diagnostic_test_router.py:363-419`) | Writes `diagnostic_jobs/{job_id}` `queued` → `in_progress` → runs `_generate_and_persist` **synchronously inline** (`:393`) → `completed`, then returns `{"job_id", "status": "queued"}` (`:408`). `GET /generation/status/{job_id}` (`:449-493`) checks `authorize_student_target` and returns persisted status | **1)** POST returns `"queued"` even though job already finished. **2)** If `_generate_and_persist` throws (`:414`), the job doc is **never** updated to `failed` — it stays `in_progress` with `error: None` forever (`SHR04-GAP-02`) |
| **SSE preflight & stream errors** (`sathee_ai_router.py:115-136`, `ai_hub_admissions_service.py:408-502`) | Unconfigured provider raises `503` **before** headers commit (`:121-127`). Inside the stream, empty query, missing config, or Gemini exception yields `data: {"id", "stage": "error", "error": "<safe message>"}\n\n` followed by `data: [DONE]\n\n` (`:421, 436, 501-502`) — never substitutes an unrelated canned answer | Backend contract is honest, **but Flutter ignores the `error` field** (`SHR04-GAP-03`) |
| **Audit on failure** | `ADM17-GAP-01`/`02`: privileged mutations often skip `outcome="failure"` or log `success` before commit | Covered in `ADM-21` Wave 0 Step 0.11 |

### C.2 Web Error UI & Boundaries (`Frontend_Website/src/`)

- **Shared components available (`components/glass/`):**
  - `ErrorState.tsx` (`role="alert"`, `aria-live="assertive"`, `title`, `message`, `onRetry`, `retryLabel`).
  - `EmptyState.tsx` (`role="status"`, `title`, `message`, `icon`, `actionLabel`, `onAction`).
  - `PermissionDeniedState.tsx` (`ShieldAlert`, `title`, `message`, `onBack`).
  - `SkeletonLoader.tsx`, `ConfirmDialog.tsx` (type-to-confirm + checkbox + `preventScrimClose`), `GlassDialog.tsx`.
- **Confirmed adoption & boundary gaps (`SHR04-GAP-01`):**
  - **Zero React `ErrorBoundary`** (`componentDidCatch` / `getDerivedStateFromError` grep returns **0 matches**) — a render exception in any widget unmounts the entire React root (as seen in the earlier concurrent-rendering/hooks crash).
  - Only **9 files** import `glass/ErrorState|EmptyState|SkeletonLoader` (mostly SuperAdmin + 2 Student pages). `ParentPortal.tsx`, `StudentPyqAndNcert.tsx`, `StudentRevisionAndTools.tsx`, and others use ad-hoc strings (`String(err)`, `e.toString()`, raw `HTTP <status>` prefixes from `extractErrorMessage`).
  - **Two divergent SSE functions in `lib/sse.ts`:**
    - `streamDoubtSolution` (`:43-109`) **correctly** checks `parsed?.stage === 'error'`, cancels the reader, and calls `onError(parsed.error)` (`:93-96`).
    - `streamDoubtSolver` (`:111-170`) has **no `onError` callback** and ends with `catch { callbacks.onDone(); }` (`:167-169`) — **network/HTTP failures are reported to the UI as a successful completion**.

### C.3 Flutter Error UI & Session Events (`Android_App/lib/`)

- **Shared widgets (`core/design_system/components/`):** `ErrorState` (`Semantics(liveRegion: true)`), `EmptyState`, `SkeletonLoader`, `GlassDialog`, `StatusPill` — used **136 times across 38 feature files**, giving Flutter broad baseline coverage.
- **Session expiry (`session_expiration_controller.dart`):** Subscribes to `SessionEventBus.eventsForRole(targetRole)` for `SessionExpired` / `LoggedOut` and exposes `SessionExpirationState{isExpired, expiredRole}` with `acknowledge()`.
- **Confirmed defects:**
  - **`SseClient` drops error frames (`SHR04-GAP-03`, P1):** `sse_client.dart:50-54` maps only `stage` and `delta` (`decoded['delta'] ?? ''`). Backend error frames carry `{"stage": "error", "error": "..."}` with **no `delta`**, so Flutter yields `SseEvent(stage: 'error', delta: '')` and renders an empty bubble instead of the failure message.
  - **Refresh wipes session on network errors (`SHR03-GAP-04`):** `auth_interceptor.dart:154-166` treats timeouts/`503` as fatal session expiry.
  - **Unclosed streams on navigation:** `SseClient.streamEvents` accepts no `CancelToken`, so leaving an AI screen does not cancel the HTTP stream.

---

## D. Error Taxonomy & UI Recovery Matrix

Every failure in eKLAVYA maps to exactly one category below. UI copy must be human-readable, preserve user input, and never expose stack traces, SQL/Firestore paths, tokens, or provider keys.

| Category | Backend Signal | User-Facing Title & Message (Example) | Primary Action | Secondary / Metadata | Auto-Retry? |
|---|---|---|---|---|---|
| **Field validation** | `422` (`error.details.errors[]` / `detail[]`) or `400` field error | Inline under field: e.g., "Password must be at least 8 characters" | Fix field & resubmit | Preserve all other inputs | No |
| **Invalid credentials / OTP** | `401` on login/confirm; `400` invalid/expired code | "Invalid email or password" / "Code expired — request a new one" | Edit & retry / Resend OTP | Uniform anti-enumeration message | No |
| **Session expired / revoked** | `401` on protected route + failed refresh; SuperAdmin `401` | "Your session has expired. Please sign in again." | Go to role login (`?redirect=`) | Preserve unsaved form draft locally (non-sensitive) | Single-flight refresh once (`SHR-03`) |
| **Wrong role / forbidden** | `403` (`PERMISSION_DENIED`) | "This account doesn't have access to this area." | Switch portal / Go back | Never swap tokens silently | No |
| **Premium required** | `403` with plan/entitlement detail | "This feature requires the Premium plan." | `View Plans` / `Upgrade` | Show current plan & expiry | No (`SHR-06`) |
| **Not found / empty resource** | `404` on optional resource (e.g., no schedule yet) vs. genuine `[]` | Empty state: "No study schedule yet — generate your first plan." | Contextual CTA (`Generate Schedule`) | Distinguish `404` "not generated yet" from server outage (`PAR12-GAP-03`) | No |
| **Conflict / concurrent edit** | `409` (`RESOURCE_CONFLICT`, version mismatch, already resolved) | "This item was updated by someone else. Reload to see the latest." | Reload latest / Review diff | Never silently overwrite (`ADM16-GAP-04`) | Reload only |
| **Rate limited** | `429` (`RATE_LIMIT_EXCEEDED` + `retry_after`) | "Too many attempts. Please wait 42 seconds and try again." | Disabled button with countdown | Honor `Retry-After` (`SHR-03`) | After countdown (user-initiated) |
| **Payload too large / bad type** | `413` / `415` | "Image must be under 10 MB (JPG/PNG/PDF)." | Choose another file | Show max size & formats (`SHR-08`) | No |
| **AI / external provider unavailable** | `503` (`PROVIDER_UNAVAILABLE`) or SSE `stage:"error"` | "Hermes is temporarily unavailable. Your progress is saved — please try again." | Retry (keep prompt/question) | `request_id` in diagnostics; label mock mode honestly | Manual or 1 bounded backoff |
| **Network offline / timeout** | Dio `connectionError`/timeout; Axios `ECONNABORTED` / `TypeError: Failed to fetch` | "You're offline. Check your connection and retry." | `Retry` | **Keep session & cached read-only data** with "Last updated" banner | Connectivity listener + manual retry |
| **Server / persistence failure** | `500` (`INTERNAL_ERROR`) or failed write `503` | "We couldn't save that right now. Nothing was changed — please try again." | `Retry` | `request_id`; never show success toast | Manual (idempotent only) |
| **Contract / decode drift** | DTO `TypeError` / `FormatException` | "We received an unexpected response. Please update the app or try again." | `Retry` / `Check for update` | Log endpoint + `request_id` in debug/crash report (no PII) | No |
| **Uncaught UI render error** | React render throw / Flutter framework exception | "Something went wrong on this screen." | `Reload screen` / `Go to Dashboard` | `request_id`/build version; keep other tabs usable | Error boundary reset |

---

## E. Recovery Workflows

### E.1 Error Classification & Recovery Decision Tree

```mermaid
flowchart TD
    A[Async operation fails] --> B{Transport or HTTP error?}
    B -->|Timeout / socket / DNS / TLS| C[NETWORK_UNAVAILABLE<br/>Keep session + cached data<br/>Show offline banner + Retry]
    B -->|HTTP 401| D{Refresh token available?}
    D -->|Yes| E[Single-flight refresh]
    E -->|Refresh 200| F[Retry original request once]
    E -->|Refresh 401/403| G[Clear ONLY this role<br/>SessionExpired -> role login]
    E -->|Refresh offline/5xx| C
    D -->|No / SuperAdmin| G
    B -->|HTTP 403| H{Premium gate?}
    H -->|Yes| I[Upgrade / View Plans CTA]
    H -->|No| J[PermissionDeniedState / role switch]
    B -->|HTTP 422 / 400| K[Bind fieldErrors inline<br/>Preserve form inputs]
    B -->|HTTP 404| L{Optional resource not yet created?}
    L -->|Yes| M[EmptyState + Create/Generate CTA]
    L -->|No| N[Not-found message + Back]
    B -->|HTTP 409| O[Conflict dialog -> reload latest]
    B -->|HTTP 429| P[Countdown from retry_after -> enable retry]
    B -->|HTTP 500 / 503| Q[Section-scoped ErrorState + Retry<br/>Keep other sections intact]
    B -->|SSE stage=error| R[Stop stream -> render error card<br/>Preserve prompt + partial text labeled incomplete]
    B -->|DTO decode failure| S[CONTRACT_DECODE_ERROR<br/>Report request_id + app version]
```

### E.2 Section-Level Fault Isolation & Async Job Failure

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant P as Dashboard / Detail Screen
    participant R as Feature Repository
    participant BE as FastAPI

    U->>P: Open Dashboard (3 independent sections)
    par Section A: Profile & Plan
        P->>R: fetchProfile()
        R->>BE: GET /api/...
        BE-->>P: 200 OK -> render Section A
    and Section B: Analytics / KPIs
        P->>R: fetchAnalytics()
        R->>BE: GET /api/...
        BE-->>P: 503 / status:false -> Section B ErrorState + Retry ONLY Section B (never 0 KPIs)
    and Section C: Recent Activity
        P->>R: fetchActivity()
        R->>BE: GET /api/...
        BE-->>P: 200 [] -> Section C EmptyState (not an error)
    end

    Note over U,BE: Background / Long-running Job (e.g., Diagnostic Generation)
    U->>P: Tap Generate Diagnostic Test
    P->>BE: POST /generate-async
    BE->>BE: Persist job (queued -> in_progress)
    alt Generation succeeds
        BE->>BE: Persist completed + test_id
        BE-->>P: 202/200 {job_id, status: "completed", test_id}
        P->>U: Navigate to Test Instructions
    else Generation fails
        BE->>BE: Persist status="failed", error="<safe msg>", updated_at
        BE-->>P: {job_id, status: "failed", error}
        P->>U: ErrorState ("Generation failed — nothing was charged") + Retry
    end
```

---

## F. Diagnostics & Error Reporting Contract

### F.1 Correlation & Safe Diagnostics Payload

Every error card's optional **"Copy Diagnostics"** / support action (used in Help & Support, SuperAdmin, and AI failures) copies **only** non-sensitive metadata:

| Field | Source | Allowed? |
|---|---|---|
| `request_id` | `X-Request-Id` response header or `error.request_id` | Yes |
| `timestamp` | Client UTC ISO-8601 time of failure | Yes |
| `app_version` / `build` | `package_info_plus` (if approved) or build constant; Web bundle tag (`per-tab-auth-v4`) | Yes |
| `role` | `student` / `parent` / `superadmin` | Yes |
| `endpoint_template` | Route pattern (e.g., `/api/diagnostic-test/{id}/submit`) — **strip UIDs/query params** | Yes |
| `http_status` & `error_code` | `503`, `PROVIDER_UNAVAILABLE`, `NETWORK_UNAVAILABLE` | Yes |
| `account_uid`, email, phone, child name | PII | **No** (unless user explicitly includes account email in a support form) |
| `Authorization` / `refresh_token` / `id_token` / OTP / password | Credentials | **Never** |
| Request/response bodies (answers, chat text, images, payment signatures) | Private academic/payment data | **Never** |

### F.2 Async Job & SSE Error Contracts

| Channel | Error Shape | Client Handling |
|---|---|---|
| **Async job (`diagnostic_jobs/{job_id}`)** | `{job_id, status: "queued"\|"in_progress"\|"completed"\|"failed", progress, current_step, test_id?, error?, updated_at}` | Poll every 3–5s (max ~3 min with backoff); stop on `completed` (navigate to `test_id`) or `failed` (render `error` + Retry); stop polling on screen dispose |
| **SSE stream (`POST /api/ai-hub/chat/stream`)** | Pre-header failure: HTTP `503` JSON envelope. Mid-stream failure: `data: {"id", "stage": "error", "error": "<message>"}\n\n` then `data: [DONE]\n\n` | On `stage == "error"`, surface `error` immediately, mark any partial text as incomplete, cancel subscription; if stream closes without `[DONE]` and without `error`, emit `STREAM_INTERRUPTED` |

---

## G. Data Integrity on Failure

1. **No fabricated fallbacks:** Repositories and UI must never substitute demo students, `0` KPIs, `78.5%` peer scores, `|| 126` counts, or canned AI answers when a call fails (`ADM02-GAP-02`, `PAR18-GAP-03`, `ADM14-GAP-01`).
2. **No partial success toasts:** Show "Saved" **only** after the backend confirms persistence (`200`/`201`). Backend writes that fail must return `503`/`500` and roll back (or never commit) the Firestore mutation (`ADM10-GAP-03`, `ADM16-GAP-04`).
3. **Persist async job failure:** Any worker/inline job that writes `in_progress` must write a terminal `failed` status + safe `error` + `updated_at` in a `finally`/exception path (`SHR04-GAP-02`).
4. **Preserve user input on failure:** Failed form submissions, OTP entries, notebook edits, and AI prompts keep their local state so retrying never forces re-typing.
5. **Audit failures honestly:** Privileged admin mutations that fail write `audit_events` with `outcome="failure"` (or no success record) — never `success` (`ADM17-GAP-02`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Typed SSE events (`core/network/sse_client.dart`):**
   - Replace the 2-field `SseEvent{stage, delta}` with a sealed event hierarchy: `SseDelta(stage, delta, id)`, `SseStreamError(message, id)`, and `SseDone()`.
   - Parse `decoded['stage'] == 'error'` → emit `SseStreamError(decoded['error'] ?? fallback)` and close; emit `SseStreamError('Connection interrupted')` if the stream ends without `[DONE]` or `SseStreamError`.
   - Accept `CancelToken? cancelToken` and cancel the underlying Dio request when the consuming Riverpod provider/screen disposes.
2. **Global & route-level error boundaries:**
   - Install `FlutterError.onError` and `PlatformDispatcher.instance.onError` in `main.dart` (debug: `debugPrint` sanitized summary; release: structured logger/crash reporter only if approved — never log tokens/PII).
   - Wrap each `StatefulShellRoute` branch body in a reusable `ScreenErrorBoundary` widget so a build/layout exception in one tab shows `ErrorState` with "Reload" / "Go to Dashboard" instead of a grey/red-screen crash.
3. **Riverpod state mapping:**
   - Use `AsyncValue<T>` (or `ApiResult<T>` inside `AsyncNotifier`) per **section**, not one monolithic `Future.wait`/`Promise.all` for a whole dashboard.
   - Provide a shared `AsyncValueWidget<T>` / extension mapping:
     - `AsyncLoading` (no previous data) → `SkeletonLoader` matching card/table shape.
     - `AsyncLoading` (with previous data) → keep content + subtle top progress bar.
     - `AsyncData([])` / `null` optional resource → `EmptyState` with contextual CTA.
     - `AsyncError` → map `ApiError` via §D matrix to `ErrorState` (with `onRetry: () => ref.invalidate(provider)`), `PermissionDeniedState`, or `UpgradePromptCard` (`SHR-06`).
4. **Form & dialog error handling:**
   - Bind `ApiError.fieldErrors` to `GlassTextField.errorText` by matching `loc.last`.
   - Show transient success/info via `SnackBar` (or `GlassToast`), **never** use `SnackBar` for blocking errors that require retry — use inline `ErrorState` or `GlassDialog`.
   - Destructive actions use `ConfirmDialog` / `GlassDialog` with `isLoading` and inline failure text on `409`/`503` without dismissing the dialog.
5. **Connectivity & session preservation:**
   - Coordinate with `SHR-03` Step 4 so `NETWORK_UNAVAILABLE` never triggers `SessionManager.clear`.
   - Display a non-blocking `OfflineBanner` when connectivity is lost, retaining read-only cached data with a "Last updated HH:mm" label.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix SSE error propagation on Flutter & Web (`SHR04-GAP-03`, `SHR04-GAP-01`):** Add `SseStreamError`/`SseDone` handling + `CancelToken` to Flutter `SseClient`; deprecate or fix Web `streamDoubtSolver` (`lib/sse.ts:111-170`) so errors invoke `onError` instead of `onDone()`; unify both Web SSE callers onto one implementation | Gemini failure shows a real error card on Web & Flutter — never a blank answer | `SHR-03` Step 6 |
| 2 | **Fix `/generate-async` job lifecycle (`SHR04-GAP-02`):** In `diagnostic_test_router.py:363-419`, run generation in a real `BackgroundTasks`/worker (or return `200` with actual `completed` status synchronously); on exception, update `diagnostic_jobs/{job_id}` to `status="failed"`, `error=<safe msg>`, `updated_at` before raising; return the true current status in POST | Zero permanently stuck `in_progress` jobs; POST response matches persisted status | `STU-23` / `PAR-19` Wave 0 |
| 3 | **Add Web `AppErrorBoundary` & standardize state components (`SHR04-GAP-01`):** Add a class `ErrorBoundary` around routes and heavy widgets (charts, KaTeX, markdown) with reset-on-route-change; replace ad-hoc `String(err)`/`e.toString()` in `ParentPortal.tsx`, Student pages, and SuperAdmin pages with `ErrorState`/`EmptyState`/`PermissionDeniedState` | Render errors never white-screen the app; consistent Light Lavender error UI | `SHR-10` tokens |
| 4 | **Preserve sessions on offline refresh (`SHR03-GAP-04`) & unify error mapping (`SHR03-GAP-01`):** Apply `SHR-03` Steps 2, 4 & 5 so `ApiError` carries `retryAfter`, `fieldErrors`, and correct auth codes | Consistent recovery across all repositories | `SHR-03` |
| 5 | **Fix coupled loaders & partial failures (`PAR15-GAP-05`, `ADM08-GAP-03`, `ADM09-GAP-05`):** Split multi-section pages into independent section providers/queries with per-section retry; replace silent `catch { return 0 }` with explicit error state | One failed card never blanks an entire dashboard or masquerades as `0` | Step 3 |
| 6 | **Add Flutter `ScreenErrorBoundary`, `AsyncValueWidget` & safe diagnostics:** Wire global error hooks, per-branch boundaries, shared state mapper, and PII-free "Copy Diagnostics" | Uniform loading/empty/error/offline handling across Student, Parent & SuperAdmin | Steps 1–5 |
| 7 | **Execute error-injection QA matrix (§J):** Run fault-injection tests (offline, `500`, `503`, `429`, `409`, mid-stream SSE drop, render throw) on Web & Flutter | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR04-T01` | SSE `stage:"error"` frame (empty query & Gemini failure) | Flutter unit/widget + Web test | Both platforms render the backend `error` message with Retry; **zero** empty answer bubbles (`SHR04-GAP-03`) |
| `SHR04-T02` | SSE connection drop before `[DONE]` | Flutter unit + Web test | Emits `STREAM_INTERRUPTED` / `onError` (never `onDone` success `SHR04-GAP-01`); partial text labeled incomplete |
| `SHR04-T03` | Leaving AI screen mid-stream | Flutter widget | `CancelToken` cancels HTTP request; no setState-after-dispose or background billing |
| `SHR04-T04` | Diagnostic generation failure | Backend + widget | `diagnostic_jobs/{id}` transitions to `failed` with safe `error` (never stuck `in_progress`); POST returns truthful status; polling stops (`SHR04-GAP-02`) |
| `SHR04-T05` | Uncaught React render error / Flutter widget error | Web DOM + Flutter widget | Error boundary catches it, shows recovery card, keeps navigation shell alive, and resets on route change (`SHR04-GAP-01`) |
| `SHR04-T06` | Dashboard partial outage (1 of 3 sections `503`) | Web DOM + Flutter widget | Healthy sections render real data; failed section shows `ErrorState` + section-only Retry; zero `0` KPIs substituted |
| `SHR04-T07` | Genuine empty list vs. server failure | Widget tests | `200 []` renders `EmptyState` with CTA; `500` renders `ErrorState` — never confused |
| `SHR04-T08` | Offline during form submit & token refresh | Flutter widget + Web test | Form inputs preserved; session **not** cleared; offline banner + Retry succeeds when back online |
| `SHR04-T09` | `422` field errors & `429` countdown | Flutter widget + Web DOM | Exact field errors appear inline; `429` disables submit for `retry_after` seconds |
| `SHR04-T10` | `409` concurrent edit / already-resolved report | Web + Flutter widget | Dialog stays open with "Reload latest" action; user input not silently discarded |
| `SHR04-T11` | Copy Diagnostics privacy audit | Unit test | Clipboard text contains `request_id`, status, app version, route template — **no** tokens, OTPs, UIDs, or request bodies |
| `SHR04-T12` | Failed admin mutation audit | Backend test | Forced Firestore failure returns `503`, writes no success audit, and surfaces error state in admin UI |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR04-GAP-01` (P1 — Web has zero React ErrorBoundaries, low shared-state adoption, and `streamDoubtSolver` swallows errors as success):**
   - **Evidence:** Grep for `ErrorBoundary|componentDidCatch|getDerivedStateFromError` across `Frontend_Website/src` returns **0 matches**. Only 9 files import `glass/ErrorState|EmptyState|SkeletonLoader`. `Frontend_Website/src/lib/sse.ts:167-169` (`streamDoubtSolver`) catches all errors and calls `callbacks.onDone()` with no error callback.
   - **Impact:** A single widget render exception unmounts the whole app; SSE failures look like empty successful answers.
   - **Required fix:** Steps 1 & 3.

2. **`SHR04-GAP-02` (P1 — `/generate-async` executes synchronously, returns `"queued"` after completion, and strands failed jobs in `in_progress`):**
   - **Evidence:** `Backend/routers/diagnostic_test_router.py:386-410` runs `_generate_and_persist` inline, marks the job `completed`, then returns `{"status": "queued"}` (`:408`). On exception (`:414-419`), no `failed` update is written to `diagnostic_jobs/{job_id}`.
   - **Required fix:** Step 2.

3. **`SHR04-GAP-03` (P1 — Flutter `SseClient` ignores `stage:"error"` frames, rendering blank AI answers on failure):**
   - **Evidence:** Backend emits `{"id", "stage": "error", "error": "<msg>"}` without `delta` (`ai_hub_admissions_service.py:421, 436, 501`); `Android_App/lib/core/network/sse_client.dart:50-54` extracts only `stage` and `delta ?? ''`.
   - **Required fix:** Step 1.

4. **`SHR04-GAP-04` (P2 — Ad-hoc error strings, raw `HTTP <status>` prefixes & coupled page loaders across portals):**
   - **Evidence:** `extractErrorMessage` prefixes messages with `HTTP <status>` (`lib/api.ts:179`); `ParentPortal.tsx`, `StudentPyqAndNcert.tsx`, `StudentRevisionAndTools.tsx` render `String(err)`/`e.toString()`; coupled `Promise.all` blanking is tracked in `PAR15-GAP-05`, `ADM08-GAP-03`, `ADM09-GAP-05`.
   - **Required fix:** Steps 3 & 5.

5. **Cross-referenced transport & integrity gaps:** `SHR03-GAP-01` (mislabeled `VALIDATION_ERROR` codes & dropped `WWW-Authenticate`), `SHR03-GAP-04` (offline refresh wipes session), `ADM02-GAP-02` (`200` zeroed KPIs on outage), `ADM17-GAP-02` (false-success audits).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Standardize user-facing copy in a single `ErrorMessages` catalog (English/Hindi/Marathi ready) so raw `HTTP 500` strings never reach UI text; show technical detail only inside expandable/copyable diagnostics with `request_id`.
- **Recommendation:** Move long-running AI/diagnostic generation to FastAPI `BackgroundTasks` or a durable queue with persisted `diagnostic_jobs` heartbeats (`updated_at` staleness check → auto-mark `failed` after N minutes without progress).
- **Assumption:** Crash reporting (e.g., Crashlytics/Sentry) is **not** currently approved; global error hooks must use sanitized local logging until a provider is approved.
- **Recommendation:** Reuse the existing `components/glass/` and `core/design_system/components/` state widgets rather than introducing a new UI kit (`SHR-11`).
