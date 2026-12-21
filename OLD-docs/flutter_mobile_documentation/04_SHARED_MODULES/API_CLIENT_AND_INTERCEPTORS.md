# SHR-03 — Shared API Client, Middleware & Interceptors

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-03` |
| **Module Name** | Shared FastAPI Middleware Stack, Error Envelopes, Rate Limiting, Web Axios/Fetch & Flutter Dio/SSE Clients |
| **Persona** | **Shared** — Student, Parent, and SuperAdmin networking across React Web and Flutter |
| **Priority** | **P0** (**live error envelopes differ from FastAPI defaults** `SHR03-GAP-01`; **CORS innermost → `429` lacks CORS headers** `ADM16-GAP-02`; **spoofable `X-User-ID` & per-worker rate limiting** `SHR03-GAP-02`; **Flutter `/verify/` Bearer strip & logout-on-timeout** `PAR01-GAP-03` / `SHR03-GAP-04`; **Web Axios has no timeout** `SHR03-GAP-05`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`), `SHR-02` (`FIREBASE_INTEGRATION.md`); consumed by `SHR-04` (`ERROR_HANDLING.md`), `SHR-09` (`AI_INTEGRATION.md`), and every persona repository |
| **Current implementation status** | **Backend:** Partially implemented / Broken–inconsistent — `RequestIDMiddleware` → `ObservabilityMiddleware` → `no_store_api_responses` → `RateLimitMiddleware` → `CORSMiddleware` (innermost); `install_exception_handlers` globally overrides `HTTPException` & `422` to `{"error": {...}}`. **Web:** Two parallel clients (`api` Axios with **no timeout** + `apiFetch` 30s wrapper) sharing single-flight refresh; `lib/sse.ts` manual stream reader. **Flutter:** Configured `dioProvider` + bare `refreshDioProvider` (30s timeouts), sanitizing debug logger, `ApiErrorMapper`/`ApiResult<T>`, `SseClient`; public-route substring bug and offline-logout bug present |
| **Source files analysed** | `Backend/main.py:175-260`, `Backend/core/errors.py` (full 199 lines), `Backend/core/observability.py:225-265`, `Backend/dependencies.py:51-65`, `Backend/middleware/rate_limiter.py` (full 412 lines), `Frontend_Website/src/lib/{api.ts,sse.ts}`, `Frontend_Website/src/superadmin/api.ts:26-90`, `Frontend_Website/src/pages/LandingAndAuth.tsx:435-520`, `Android_App/lib/core/config/app_config.dart`, `Android_App/lib/core/network/{dio_provider,auth_interceptor,api_error_mapper,api_error,api_result,sse_client}.dart` |

---

## B. Module Purpose

- **Why this module exists:** Every feature repository (Student, Parent, SuperAdmin) depends on a single, predictable transport contract: base URL resolution, Bearer attachment, request IDs, timeouts, rate-limit handling, error-envelope normalization, token refresh, and SSE streaming.
- **Who uses it:** All Flutter data sources (`*_remote_data_source.dart`), Web `services/*.ts` / `superadmin/api.ts`, and QA engineers writing contract tests.
- **Expected outcome:** Developers reuse `dioProvider` (Flutter) and `api` / `apiFetch` (Web) rather than creating raw `Dio()`/`axios.create()` instances per screen; every failure is surfaced as a typed, actionable error with `X-Request-Id` for support correlation — never a raw stack trace, silent hang, or unexpected logout.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 FastAPI Middleware Execution Order (`Backend/main.py:180-213`)

Starlette's `app.add_middleware(...)` **prepends** to the middleware stack (last added = outermost). Combined with `@app.middleware("http")`, the actual request flow is:

```text
RequestIDMiddleware            (dependencies.py:51 — outermost: reads/generates X-Request-Id)
  └─ ObservabilityMiddleware   (core/observability.py — structured access log + latency + metrics)
       └─ no_store_api_responses (main.py:203 — sets Cache-Control: no-store on ALL /api* paths)
            └─ RateLimitMiddleware (rate_limiter.py:332 — sliding window; short-circuits 429)
                 └─ CORSMiddleware (main.py:180 — INNERMOST middleware!)
                      └─ Exception handlers (core/errors.py) → FastAPI Router → Service
```

| Middleware | Verified Behavior | Confirmed Defect / Consequence |
|---|---|---|
| `RequestIDMiddleware` (`dependencies.py:51-65`) | Accepts incoming `X-Request-Id` or generates one; sets `request.state.request_id`, `request_id_var`, and echoes `X-Request-Id` response header | Works; `429` short-circuit still passes through it (outermost), so `429` **does** carry `X-Request-Id` |
| `ObservabilityMiddleware` (`core/observability.py:225-262`) | Emits redacted structured JSON access logs with `request_id`, method, path, status, latency | Working as documented in `Dockerfile:28-30` |
| `no_store_api_responses` (`main.py:203-208`) | Sets `Cache-Control: no-store` on **every** path starting with `/api` | Blocks browser/CDN caching even for public `/api/superadmin/public-stats` (`ADM16-GAP-05`) |
| `RateLimitMiddleware` (`rate_limiter.py:332-406`) | Sliding-window limit per `user_id + endpoint` + global 200 req/min; returns `429` JSON with `Retry-After` & `X-RateLimit-*` headers | **1)** Runs **before** `CORSMiddleware`, so `429` responses lack `Access-Control-Allow-Origin` — browsers surface a CORS failure instead of `429` (`ADM16-GAP-02`). **2)** Counters live in per-worker `deque`s (`:94-97`); Firestore `rate_limits` is **write-only** on violations (`:288`), never shared across workers. **3)** `_get_user_id` (`:402-404`) trusts spoofable `X-User-ID` header. **4)** Bearer key uses `md5(token)[:16]` (`:399`). **5)** Exempts `/health`, `/`, docs — **not `/ready`** (`:343`), so Docker's 30s healthcheck consumes container-IP quota |
| `CORSMiddleware` (`main.py:180-193`) | Explicit origins in prod (`cors_allowed_origins` or `[]`), dev regex outside prod; `allow_credentials=True`; allows `Authorization`, `Content-Type`, `X-Request-Id`, `Idempotency-Key`, `X-Filename`, `X-Exam-Id`, `X-Year`, `X-Source-Ref`, `X-User-Id`, `X-User-Role`, `X-User-Name`; exposes only `X-Request-Id` | Must be registered **last** (outermost) so `429`/`503` maintenance responses include CORS headers; `X-RateLimit-*` / `Retry-After` should be exposed if Web reads them |

### C.2 Live Error Envelopes — Global Override (`SHR03-GAP-01`)

**Critical correction for implementers:** Route docstrings and older tests often show FastAPI's default `{"detail": ...}` shape, **but `main.py:211` calls `install_exception_handlers(app)` (`core/errors.py:195-199`), which overrides `StarletteHTTPException` and `RequestValidationError` for the entire application (both `/api/*` and `/api/v1/*`).** Clients must parse **all four** runtime shapes:

| # | Trigger | HTTP | Actual Runtime JSON Body | Headers |
|---|---|---|---|---|
| 1 | `raise HTTPException(status_code, detail="...")` in any router (`core/errors.py:180-192`) | `400`, `401`, `403`, `404`, `409`, `500`, `503` | `{"error": {"code": "NOT_FOUND" (if 404) else "VALIDATION_ERROR", "message": "<exc.detail>", "details": {}, "request_id": "<id>"}}` — **note:** `401`/`403`/`409` are mislabeled `code: "VALIDATION_ERROR"`, and there is **no `detail` key** | `X-Request-Id`, `WWW-Authenticate: Bearer` (if set by raiser — **dropped** by `http_error_handler:192`!) |
| 2 | Pydantic / FastAPI request validation (`core/errors.py:157-177`) | `422` | `{"error": {"code": "VALIDATION_ERROR", "message": "The request failed validation.", "details": {"errors": [{"type", "loc", "msg", "input", "ctx"}]}, "request_id": "<id>"}}` — **no top-level `detail` array** | `X-Request-Id` |
| 3 | `RateLimitMiddleware` (`rate_limiter.py:363-378`) | `429` | `{"error": "RATE_LIMIT_EXCEEDED", "message": "Too many requests. Please try again later.", "limit": 60, "retry_after": 42, "reset": 1730000000}` — **`error` is a string** | `Retry-After`, `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`, `X-Request-Id`; **no CORS header** (`ADM16-GAP-02`) |
| 4 | `AppError` subclasses (`core/errors.py:139-155`) & unhandled `Exception` (`main.py:253-262`) | `401`–`503` / `500` | `{"error": {"code": "<STABLE_CODE>", "message": "<safe message>", "details": {...}, "request_id": "<id>"}}` (unhandled `Exception` → `INTERNAL_ERROR`) | `X-Request-Id` |

> **Secondary defect:** `http_error_handler` (`core/errors.py:180-192`) constructs a fresh `JSONResponse` without forwarding `exc.headers`, stripping `WWW-Authenticate: Bearer` from `401`s raised by `testing_auth.py:50, 74`.

### C.3 Web HTTP Clients (`Frontend_Website/src/lib/`)

| Component | Implementation | Confirmed Gaps |
|---|---|---|
| `api` (Axios instance, `lib/api.ts:7-172`) | `baseURL = VITE_API_BASE_URL || ''` (same-origin proxy in dev); request interceptor attaches `getActiveToken()` unless `Authorization` already set; response interceptor single-flights `refreshAccessToken()` on `401` and retries once (`_retried`) | **No `timeout` configured** (`:7-12`) — stalled requests hang indefinitely unless caller passes a signal (`SHR03-GAP-05`). No `X-Request-Id` generator on requests. `401` on login endpoint triggers a pointless refresh attempt before rejecting |
| `apiFetch<T>` (`lib/api.ts:205-249`) | `fetch` wrapper with 30s `AbortController` timeout, caller-signal chaining, single-flight `401` refresh, `extractErrorMessage` | Duplicates Axios logic; `extractErrorMessage` (`:178-203`) drops `429` `retry_after` and `422` `details.errors` field mapping |
| `getActiveToken` / `refreshAccessToken` (`:47-146`) | Per-tab `sessionStorage.eklavya_tab_role` → `localStorage` role slot; module-level `refreshInFlight` promise shared across Axios, `apiFetch`, and SSE; 15s `AbortSignal.timeout` on refresh | Global `localStorage.eklavya_token` fallback (`SHR01-GAP-04`); on failed refresh, `api.ts` does **not** automatically clear the stale session or redirect — each caller handles `401` separately |
| `lib/sse.ts` (`streamDoubtSolution`) | `POST /api/ai-hub/chat/stream` with `Accept: text/event-stream`, one `401` refresh+retry, manual `ReadableStream` line buffer, `[DONE]` sentinel, parses `parsed?.error?.message || parsed?.detail` | No `AbortSignal`/timeout passed to `fetch` (`:25-29`) — closing a modal may not cancel the stream unless caller aborts externally |

### C.4 Flutter HTTP & SSE Layer (`Android_App/lib/core/`)

| Component | Implementation | Confirmed Gaps |
|---|---|---|
| `AppConfig` (`config/app_config.dart`) | `--dart-define=EKLAVYA_BASE_URL`; release enforces non-empty HTTPS URL + Razorpay key/environment match (`GAP-039`: staging/dev host ⇒ `rzp_test_`, prod host ⇒ `rzp_live_`); debug defaults `http://10.0.2.2:8000` (Android) / `http://localhost:8000` | **Requires `--dart-define=RAZORPAY_KEY_ID` even for non-payment builds** (`:52-57`), conflicting with backend-driven `key_id` (`STU18-GAP-02`) |
| `refreshDioProvider` & `dioProvider` (`network/dio_provider.dart`) | Separate bare Dio for refresh/unauthenticated calls; main Dio adds `AuthInterceptor` + debug-only `_createSanitizingLogInterceptor` (logs only method, path, status, elapsed ms — never headers/bodies); 30s connect/send/receive timeouts | No `X-Request-Id` generated per request; no retry/backoff policy for idempotent GETs |
| `AuthInterceptor` (`network/auth_interceptor.dart`) | Attaches active-role Bearer; per-role single-flight refresh via `_inFlightRefreshes`; skips duplicate refresh if `sentHeader != currentHeader`; retries once with `is_auth_retry=true` | **1)** `path.contains('/verify/')` strips Bearer on `/verify/*/send` (`PAR01-GAP-03`). **2)** `_executeSingleFlightRefresh` catches **all** errors (`:154-156`) → `_handleRefreshFailure` **clears the session even on timeout/offline/`503`** (`SHR03-GAP-04`). **3)** Substring matching could misclassify future paths |
| `ApiErrorMapper`, `ApiError`, `ApiResult<T>` (`network/api_error*.dart`, `api_result.dart`) | Sealed `ApiResult<T>` (`ApiSuccess`/`ApiFailure`); `ApiError{code, message, httpStatus, requestId, type, details}`; parses `error: Map`, `detail: String/List`, `message`, raw string; reads `x-request-id` header; maps timeouts/connection errors to `NETWORK_UNAVAILABLE` | **1)** On `429` (`error` is a string), falls through to `message` (`:148`) — drops `retry_after`/`reset`. **2)** On `422` envelope #2, `details` holds `{"errors": [...]}` but no field-name extraction (`loc` → field). **3)** `401`/`403` from envelope #1 carry backend `code="VALIDATION_ERROR"` (overrides fallback code) |
| `SseClient` (`network/sse_client.dart`) | `POST` with `ResponseType.stream`, UTF-8 carry-over line buffer, parses `data: {"stage", "delta"}`, stops on `[DONE]` | Silently drops malformed events (`:55-57`); no `CancelToken` parameter; no terminal `error` event surfaced when stream ends without `[DONE]` |

---

## D. Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter |
|---|---|---|---|---|
| Request ID correlation (`X-Request-Id`) | **Partially implemented** | `RequestIDMiddleware` echoes header & error `request_id` | Exposed in CORS, not sent/parsed by Web clients | Read from response header in `ApiErrorMapper`; not sent on request |
| Bearer token attachment & refresh | **Partially implemented** (`PAR01-GAP-03`, `SHR03-GAP-04`) | HS256 + revocation (`SHR-01`) | Shared single-flight across Axios/fetch/SSE | Per-role single-flight in `AuthInterceptor` |
| Error-envelope normalization | **Broken / inconsistent** (`SHR03-GAP-01`) | Global `{"error": {...}}` override + string-`error` `429` | Partial (`error.message` handled; `429`/`422` details dropped; no Axios timeout) | Good base (`ApiErrorMapper`); `429`/`422` field details dropped |
| Rate limiting & `429` signaling | **Partially implemented** (`ADM16-GAP-02`, `SHR03-GAP-02`) | In-memory per-worker + spoofable `X-User-ID` + CORS bypass on `429` | Cannot read `Retry-After` cross-origin on `429` | Parses message only; no `retryAfter` field |
| Timeouts & cancellation | **Partially implemented** (`SHR03-GAP-05`) | N/A (server) | `apiFetch` 30s; Axios & SSE none | Dio 30s; `SseClient` lacks `CancelToken` |
| Server-Sent Events (AI streaming) | **Partially implemented** | `/api/ai-hub/chat/stream` | `lib/sse.ts` | `SseClient` (`stage`, `delta`) |
| Log sanitization | **Fully implemented** (Flutter debug); **Partially implemented** (Web) | Redacted structured logs | Ad-hoc `console.error` | Debug-only method/path/status/ms logger; zero body/header logging |

---

## E. Transport Workflows

### E.1 Request Lifecycle & Error Normalization (Target Contract)

```mermaid
sequenceDiagram
    autonumber
    participant Repo as Feature Repository
    participant Client as Dio / Axios Client
    participant Corr as Request-ID Interceptor
    participant Auth as Auth Interceptor
    participant BE as FastAPI Middleware Stack
    participant Err as Error Mapper

    Repo->>Client: Request (path, body, cancelToken)
    Client->>Corr: Attach X-Request-Id (uuid) + Accept: application/json
    Corr->>Auth: Forward request
    alt Public route (exact allowlist)
        Auth->>BE: Send without Bearer
    else Protected route
        Auth->>BE: Send with Bearer <active-role token>
    end
    BE-->>Client: Response (2xx / 4xx / 5xx / 429 / network error)
    alt 2xx
        Client-->>Repo: ApiSuccess<T>(decoded DTO)
    else 401 on protected non-refresh call
        Client->>Auth: Single-flight refresh (if role supports refresh)
        alt Refresh OK
            Auth->>BE: Retry once with rotated Bearer
            BE-->>Repo: ApiSuccess<T> or terminal ApiFailure
        else Refresh 401/403
            Auth->>Auth: Clear ONLY this role + emit SessionExpired
            Auth-->>Repo: ApiFailure(AUTHENTICATION_REQUIRED)
        else Refresh offline / 5xx
            Auth-->>Repo: ApiFailure(NETWORK_UNAVAILABLE / PROVIDER_UNAVAILABLE)<br/>(session KEPT)
        end
    else 429 / 422 / 4xx / 5xx / timeout
        Client->>Err: Normalize all 4 envelopes + headers
        Err-->>Repo: ApiFailure(ApiError{code, message, httpStatus, requestId, retryAfter, fieldErrors})
    end
```

### E.2 Canonical Client Error Mapping Rules

| Runtime input | Normalized `code` | UI category | Required metadata preserved |
|---|---|---|---|
| Envelope #1 (`HTTPException`) with HTTP `401` | `AUTHENTICATION_REQUIRED` (**override** misleading backend `VALIDATION_ERROR` using HTTP status) | Session expired / re-login | `request_id` |
| Envelope #1 with HTTP `403` | `PERMISSION_DENIED` / `PREMIUM_REQUIRED` (if detail indicates plan gate) | Upgrade CTA or role denial | `request_id` |
| Envelope #2 (`422` `error.details.errors[]`) | `VALIDATION_ERROR` | Inline form field errors | Map each `loc.last` → `msg` into `fieldErrors` |
| Envelope #3 (`429` string `error`) | `RATE_LIMITED` | Countdown + disabled retry | `retryAfter` (body `retry_after` or `Retry-After` header), `reset` |
| Envelope #4 (`AppError` / `500`) | `error.code` (`PROVIDER_UNAVAILABLE`, `INTERNAL_ERROR`, etc.) | Retryable server/AI outage card | `request_id` (show in "Copy Diagnostics") |
| Dio timeout / socket / DNS / TLS | `NETWORK_UNAVAILABLE` | Offline banner + Retry (**never** clear session) | `httpStatus: 0` |
| JSON decode / `TypeError` in DTO | `CONTRACT_DECODE_ERROR` | Honest "Unexpected server response" + log in debug | `requestId`, endpoint path (debug only) |

---

## F. API Surface & Endpoint Groups Used by the Shared Client

The shared client does not own business endpoints; it transports all groups documented in `../01_STUDENT_DOCUMENTATION/22_STUDENT_API_MAPPING.md`, `../02_PARENT_DOCUMENTATION/18_PARENT_API_MAPPING.md`, and `../03_SUPERADMIN_DOCUMENTATION/20_SUPERADMIN_API_MAPPING.md`:

| Group | Prefix | Auth | Rate Limit (`rate_limiter.py:37-63`) | Special Transport Handling |
|---|---|---|---|---|
| Health & readiness | `/health`, `/ready` | None | `/health` exempt; **`/ready` currently counted** (`:343`) | Short timeouts (5s) for status pills; exempt from auth refresh |
| Authentication & verification | `/api/auth/*`, `/verify/*` (or canonical `/api/verify/*`) | Public except `/verify/*/send`, `/me*` | Default 60/min per IP/token | Public-route **exact** allowlist; refresh uses bare client |
| SuperAdmin | `/api/superadmin/*` | SuperAdmin JWT | Default 60/min (tightened per `ADM-21`) | No refresh token → `401` goes straight to admin login |
| AI chat streaming | `/api/ai-hub/chat/stream` | Student/Parent JWT | Default 60/min | `Accept: text/event-stream`, `ResponseType.stream`, `[DONE]` sentinel, `CancelToken` |
| AI / diagnostic / schedule generation | `/api/diagnostic-test/generate`, `/api/schedule/generate`, `/api/rag/*`, `/api/vector-search/*` | Role-scoped JWT | **5–30/min** (endpoint-specific) | Longer receive timeout (60–120s) for synchronous generation; honor `429` `retry_after` |
| File uploads | `/api/ai-hub/snap-solve`, `/api/superadmin/pyq-documents/upload`, notebook image routes | Role-scoped JWT | Default 60/min | `multipart/form-data` — **do not** manually set `Content-Type` boundary (let Dio/browser set it); `413`/`415` handling (`SHR-08`) |
| Payments & webhooks | `/api/payment/*` (user), `/api/payment/webhook` (Razorpay server-to-server) | User JWT / HMAC signature | Default 60/min (webhook exempted per `ADM-21`) | Never auto-retry non-idempotent `create-order` without idempotency key |
| v1 modules (out of MVP scope) | `/api/v1/*` | Firebase ID token (`GAP-01`) | Default 60/min | Deferred until dual-auth unified (`REC-02`) |

---

## G. Rate-Limit & Client State Storage

### G.1 Server Rate-Limit State (`middleware/rate_limiter.py`)

| Store | Key / Collection | Contents | Durability / Sharing |
|---|---|---|---|
| In-memory (`RateLimiter.user_requests`) | `user_id` (`md5(token)[:16]`, `X-User-ID`, or IP) → `endpoint` → `deque[float]` | Sliding-window request timestamps (60s) | **Per worker only** — lost on restart; inconsistent across `WEB_WORKERS=2` (`SHR03-GAP-02`) |
| In-memory (`RateLimiter.global_requests`) | Global `deque[float]` | All requests in 60s (limit 200) | Per worker only |
| Firestore `rate_limits` | Auto-ID | `{user_id, endpoint, request_id, timestamp: SERVER_TIMESTAMP, type: "rate_limit_exceeded"}` | **Write-only audit of violations** (`:280-290`) — never read to enforce limits |

### G.2 Client-Side Network State (No Sensitive Persistence)

- **In-memory only:** `refreshInFlight` (Web), `_inFlightRefreshes` (Flutter), `_retried` / `is_auth_retry` flags, SSE carry-over buffers, `X-Request-Id` per call.
- **Persisted:** Only tokens/session metadata in role-scoped stores (`SHR-01` §G). **Never** persist `429` violation payloads, request/response bodies containing PII, or Authorization headers to disk/logs.

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Dio instances (`core/network/dio_provider.dart`):**
   - Keep two providers: `refreshDioProvider` (bare, 15s timeout) and `dioProvider` (authenticated, 30s default connect/send/receive; allow per-request `Options(receiveTimeout: Duration(seconds: 120))` for diagnostic/schedule generation).
   - Add a lightweight `RequestIdInterceptor` (before `AuthInterceptor`) generating a UUID v4 `X-Request-Id` per request and a `CorrelationId` on `RequestOptions.extra` so repositories can log/report failures without PII.
   - Keep `_createSanitizingLogInterceptor` strictly `kDebugMode`-gated; add a debug-only `LogInterceptor` ban on headers/bodies (preserve existing sanitizer).
2. **Public-route allowlist & session preservation (`core/network/auth_interceptor.dart`):**
   - Replace `path.contains(...)` checks with exact normalized path matching against `Uri.parse(options.path).path` (handles query strings safely).
   - Include `/api/verify/email/confirm` & `/api/verify/phone/confirm` as public; **remove** blanket `/verify/` so `/verify/email/send` & `/verify/phone/send` carry Bearer (`PAR01-GAP-03`).
   - In `_executeSingleFlightRefresh`, inspect the failure before calling `_handleRefreshFailure`:
     - If `DioException.response?.statusCode` is `401` or `403` → clear role + emit `SessionExpired(role)`.
     - If timeout, connection error, `429`, or `5xx` → **keep session**, complete refresher with `false`, emit a transient connectivity event, and let UI show Retry.
3. **Typed error model (`core/network/api_error.dart`, `api_error_mapper.dart`):**
   - Extend `ApiError` with `Duration? retryAfter` and `Map<String, String> fieldErrors`.
   - Update `ApiErrorMapper.fromResponse` to:
     - Derive `code` from **HTTP status first** for `401`/`403`/`404`/`409`/`429` (so backend's mislabeled `VALIDATION_ERROR` on `401`/`403` never misroutes UI logic), while preserving backend `error.code` for `AppError` codes like `PROVIDER_UNAVAILABLE`.
     - Extract `fieldErrors` from both `detail: List` (default FastAPI) and `error.details.errors: List` (live `core/errors.py:173`).
     - Extract `retryAfter` from `error == "RATE_LIMIT_EXCEEDED"` body `retry_after`, `Retry-After` header, or `429` default backoff.
     - Capture `requestId` from `x-request-id` header or `error.request_id`.
4. **Repository convention (`ApiResult<T>`):**
   - Every remote data source wraps calls in `try/catch`, converting `DioException` via `ApiErrorMapper.fromDioException` and DTO `TypeError`/`FormatException` into `ApiErrorType.decode` (`CONTRACT_DECODE_ERROR`) — never returning hardcoded demo objects on failure.
5. **SSE streaming (`core/network/sse_client.dart`):**
   - Accept `CancelToken? cancelToken` and optional `onRequestId` callback.
   - Check HTTP status before streaming (Dio throws on non-2xx by default; map error body via `ApiErrorMapper`).
   - Emit a terminal `SseError` event if the connection drops before `[DONE]` and no error was received, instead of silently hanging or swallowing malformed chunks (`:55-57`).
6. **Web parity (`Frontend_Website/src/lib/api.ts`, `superadmin/api.ts`):**
   - Set `timeout: 30000` on the Axios instance (`:7`), forward `exc.headers` in backend `http_error_handler`, unify `extractErrorMessage`/`toPanelError` into one shared normalizer preserving `retryAfter` and `fieldErrors`, and pass `AbortSignal` into `lib/sse.ts`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix backend middleware order & `429` CORS (`ADM16-GAP-02`):** Register `CORSMiddleware` **after** `RateLimitMiddleware` (outermost); exempt `/ready` from rate limiting; expose `Retry-After` & `X-RateLimit-*` in CORS `expose_headers` | Browser `fetch`/XHR receives real `429` status + `Retry-After` instead of opaque CORS error | `ADM-21` Wave 0 Step 0.9 |
| 2 | **Unify backend error envelope & headers (`SHR03-GAP-01`):** Map `http_error_handler` codes by status (`401→AUTHENTICATION_REQUIRED`, `403→PERMISSION_DENIED`, `409→RESOURCE_CONFLICT`, `422→VALIDATION_ERROR`, `429→RATE_LIMITED`) and forward `exc.headers` (`WWW-Authenticate`); make `RateLimitMiddleware` emit `{"error": {"code": "RATE_LIMITED", "message", "details": {"retry_after", "limit", "reset"}, "request_id"}}` (keeping top-level `retry_after` during transition) | One documented error envelope; `WWW-Authenticate` preserved on `401` | Step 1 |
| 3 | **Fix rate-limiter identity & sharing (`SHR03-GAP-02`):** Remove trust in client `X-User-ID` outside `TESTING_MODE`; verify JWT (or hash token with SHA-256) for identity; use trusted proxy IP for anonymous callers; move counters to shared Firestore/Redis (or enforce single-worker limit + document) | Spoofed `X-User-ID` cannot bypass limits; consistent limits across 2 workers | Step 1; owner decision on Redis vs Firestore |
| 4 | **Fix Flutter interceptor allowlist & offline logout (`PAR01-GAP-03`, `SHR03-GAP-04`):** Exact-match public routes (attach Bearer on `/verify/*/send`); clear session only on refresh `401`/`403`, never on timeout/`5xx` | OTP send returns `200`; airplane-mode blip preserves session | `SHR-01` Step 4 |
| 5 | **Upgrade `ApiError` / `ApiErrorMapper` & Web normalizer (`SHR03-GAP-01`/`05`):** Add `retryAfter` + `fieldErrors`; prioritize HTTP status for auth codes; add Axios `timeout: 30000`; add `X-Request-Id` request header on both platforms | Inline field errors, `429` countdowns, and support-correlatable diagnostics work on Web & Flutter | Step 2 |
| 6 | **Harden SSE on Web & Flutter:** Add `CancelToken` / `AbortSignal`, pre-stream status checks, and premature-close error events to `SseClient` and `lib/sse.ts` | Navigating away cancels AI streams; mid-stream drops surface a retryable error | Step 5; `SHR-09` |
| 7 | **Run transport contract tests (§J):** Verify all 4 error envelopes, `429` CORS in Chrome, single-flight refresh under concurrency/offline, and sanitizing logs | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR03-T01` | `429` in real Chrome browser | Web E2E + backend staging | Exceed endpoint limit → browser receives HTTP `429` (not a CORS network error), `Retry-After` readable, UI shows countdown and disables resend |
| `SHR03-T02` | All 4 error envelopes normalized | Flutter unit + Web unit | `HTTPException` (`401`/`403`/`404`), `422` (`error.details.errors` & legacy `detail: []`), `429` (`RATE_LIMIT_EXCEEDED`), and `500` (`INTERNAL_ERROR`) map to correct `ApiErrorType`, `code`, `message`, `requestId` |
| `SHR03-T03` | `WWW-Authenticate` preserved on `401` | Backend API test | `GET /api/superadmin/overview` without header → `401` with `WWW-Authenticate: Bearer` header intact (`SHR03-GAP-01`) |
| `SHR03-T04` | Spoofed `X-User-ID` & `/ready` exemption | Backend staging | Sending rotating `X-User-ID` headers without auth does not reset IP rate limit (`SHR03-GAP-02`); 100 calls to `/ready` never return `429` |
| `SHR03-T05` | Multi-worker rate-limit consistency | 2-worker staging | 60 requests split across `:8000` and `:8001` enforce the same per-user limit as 60 requests to one worker |
| `SHR03-T06` | `/verify/email/send` carries Bearer | Flutter unit + staging | Authenticated request includes `Authorization`; returns `200` (not `401` `PAR01-GAP-03`); `/verify/email/confirm` works without Bearer |
| `SHR03-T07` | Offline / `503` during token refresh | Flutter unit | Simulate `connectionTimeout` and `503` on `/token/refresh` → `SessionManager` still holds session; `401` on refresh → session cleared & `SessionExpired` emitted (`SHR03-GAP-04`) |
| `SHR03-T08` | Concurrent `401`s & retry-once | Flutter unit + Web test | 5 parallel `401`s → 1 refresh → 5 retries; if retry also returns `401`, no infinite loop |
| `SHR03-T09` | Timeouts & cancellation | Flutter + Web test | Stalled server aborts at configured timeout (`30s` default, `15s` refresh) on **both** Axios and Dio; cancelling SSE stops network stream |
| `SHR03-T10` | `422` field-error rendering | Flutter widget + Web DOM | Invalid registration payload highlights exact fields (`email`, `password`) from `loc` without showing raw JSON |
| `SHR03-T11` | Log sanitization | Flutter debug test | Debug console output contains method/path/status/ms only — zero Bearer tokens, passwords, OTPs, or request bodies |
| `SHR03-T12` | Release `AppConfig` validation | Flutter unit | Release build rejects missing/non-HTTPS `EKLAVYA_BASE_URL` and mismatched Razorpay key; payment key comes from backend `key_id` (`STU18-GAP-02`) |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR03-GAP-01` (P1 — Live error envelopes overridden globally; misleading codes, dropped headers & `429` shape mismatch):**
   - **Evidence:** `Backend/main.py:211` + `Backend/core/errors.py:180-199` override `StarletteHTTPException` and `RequestValidationError` for **all** routes: `HTTPException` returns `{"error": {"code": "VALIDATION_ERROR" (even for 401/403!), "message", "details": {}, "request_id"}}` and drops `exc.headers` (`:192`); `422` returns `error.details.errors` instead of `detail: [...]`; `RateLimitMiddleware` (`rate_limiter.py:365-371`) returns `"error": "RATE_LIMIT_EXCEEDED"` as a **string**. Web `extractErrorMessage`/`toPanelError` and Flutter `ApiErrorMapper` drop `retry_after` and `fieldErrors`.
   - **Required fix:** Steps 2 & 5; update API mapping docs (`STU-22`, `PAR-18`, `ADM-20`) to note the live `core/errors.py` override.

2. **`SHR03-GAP-02` (P1 — Spoofable `X-User-ID`, per-worker in-memory counters, and `/ready` counted against rate limit):**
   - **Evidence:** `rate_limiter.py:402-404` trusts `X-User-ID`; `:94-97` stores counters in worker-local `deque`s while Firestore `rate_limits` is write-only (`:288`); `:343` omits `/ready` from exemptions; `:399` uses MD5 token prefixes.
   - **Required fix:** Step 3.

3. **`ADM16-GAP-02` (P1 — `CORSMiddleware` is innermost, stripping CORS headers from `429` responses):**
   - **Evidence:** `Backend/main.py:180-197` registers `CORSMiddleware` **before** `RateLimitMiddleware` (making CORS innermost); `429` short-circuits at `rate_limiter.py:363`.
   - **Required fix:** Step 1.

4. **`SHR03-GAP-04` (P1 — Flutter clears stored session on any refresh exception, including offline/timeout/`503`; `/verify/` strips Bearer):**
   - **Evidence:** `Android_App/lib/core/network/auth_interceptor.dart:154-156` catches all errors → `_handleRefreshFailure` (`:163-166`) → `sessionManager.clear(role)`; `:34` skips Bearer on `/verify/*` (`PAR01-GAP-03`).
   - **Required fix:** Step 4.

5. **`SHR03-GAP-05` (P2 — Web Axios client & SSE have no timeout/abort; release Flutter config requires Razorpay dart-define even for non-payment builds):**
   - **Evidence:** `Frontend_Website/src/lib/api.ts:7-12` sets no `timeout`; `lib/sse.ts:25-29` passes no `signal`; `Android_App/lib/core/config/app_config.dart:52-57` throws in release if `RAZORPAY_KEY_ID` is unset despite backend supplying `key_id` (`STU18-GAP-02`).
   - **Required fix:** Steps 5–6 and `SHR-07`.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Standardize on **one** Web HTTP helper (`api` Axios or `apiFetch`) rather than maintaining two refresh/retry implementations, and expose a single `normalizeApiError(err)` used by every portal.
- **Recommendation:** Use Redis (or Firestore with transactional sliding-window buckets) for multi-worker rate limiting in production; if Redis is not approved, run API behind a single-worker or sticky-gateway limit and document the constraint.
- **Recommendation:** Add bounded exponential backoff with jitter **only** for idempotent `GET /health`, `/ready`, and `429` retries — never blind-retry `POST` payment, test-submit, or AI-generation calls without idempotency keys.
- **Assumption:** `/api/v1/*` transport (`GAP-01`) stays out of Flutter MVP; `ApiErrorMapper` retains v1 envelope support so future migration is non-breaking.
