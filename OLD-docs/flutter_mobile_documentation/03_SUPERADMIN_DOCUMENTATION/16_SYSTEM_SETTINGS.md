# ADM-16 — System Settings

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-16` |
| **Module Name** | System Settings (Runtime Governance Parameters, Maintenance Mode, Rate Limiting, Environment Validation & System Info) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P0/P1** (**Unsafe config defaults when `ENVIRONMENT` is unset — neither `Dockerfile` nor `start-prod.sh` sets it** `ADM16-GAP-01`; **`maintenance_mode` & `rate_limit_per_minute` have no effect; rate limiter is per-worker, trusts spoofable `X-User-ID`, keys unauth traffic by proxy IP & bypasses CORS on `429`** `ADM16-GAP-02`; **false "Demo Data Environment" banner hardcoded on every admin page** `ADM16-GAP-03`; **`PUT /system-config` lost-update race & false `200` on Firestore failure** `ADM16-GAP-04`) |
| **Dependencies** | `ADM-00`, `ADM-01` (`ADM01-GAP-02` fail-open `ENVIRONMENT`), `ADM-06`, `ADM-13` (`13_AI_CONFIGURATION_AND_MONITORING.md` — AI chat/mastery knobs `ADM13-GAP-01`), `ADM-14` (`ADM14-GAP-03` `/public-stats` caching vs `no-store`), `ADM-15` (`16_SYSTEM_SETTINGS` maintenance notices), `ADM-17`, `PAR-19` (`PAR19-GAP-01` shared backend train) |
| **Current implementation status** | **Backend:** `GET`/`PUT /api/superadmin/system-config` (`superadmin_router.py:1791-1836`) persists `system_config/global` (5 of 8 keys editable), and `core/config.py:116-241` validates staging/prod env vars — **but defaults to `development` + `TESTING_MODE=True` + `memory` + `MOCK_PROVIDERS=True` when `ENVIRONMENT` is unset, `maintenance_mode`/`rate_limit_per_minute` are never enforced, `RateLimitMiddleware` sits outside CORS and trusts `X-User-ID`, and `PUT` races/lies on FS failure** (`ADM16-GAP-01`/`02`/`04`) · **Web:** `SuperAdminAiSettings.tsx` hosts the settings form (no confirm on maintenance, mismatched bounds — `ADM13-GAP-01`), `SuperadminSecurityNotice.tsx` **always claims "Demo Data Environment"**, and `BlockingNotice.tsx` is dead code (`ADM16-GAP-03`/`06`) · **Flutter:** **Not implemented** (`ADM16-GAP-07`) |
| **Source files analysed** | `Backend/core/config.py` (`:100-261`), `Backend/main.py` (`:170-213`, `:266-345`), `Backend/middleware/rate_limiter.py` (`:36-90`, `:225-412`), `Backend/routers/superadmin_router.py` (`:97-145`, `:333-339`, `:1791-1836`), `Backend/Dockerfile` (`:1-30`), `Backend/start-prod.sh`, `Frontend_Website/src/superadmin/components/{BlockingNotice,SuperadminSecurityNotice}.tsx`, `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx` |

---

## B. Module Purpose

System Settings governs **platform-wide runtime behavior and operational safety** (complementing the AI-specific parameters in `ADM-13`):

1. **Safe environment configuration:** Guarantee that any staging/production boot **fails closed** unless `ENVIRONMENT`, strong secrets, Firestore, non-mock providers, and explicit CORS origins are configured.
2. **Effective runtime controls:** Make `maintenance_mode` and `rate_limit_per_minute` actually enforced consistently across all Uvicorn workers, with accurate per-user/IP identity and CORS-safe `429` responses.
3. **Concurrency-safe settings updates:** Prevent two admins from overwriting each other's changes (optimistic versioning) and never report `200 OK` when Firestore persistence fails.
4. **Truthful environment & system info:** Show operators the real environment (`production` / `staging` / `development`), release version, storage backend, mock flags, and worker count — never a hardcoded "Demo Data Environment" warning.
5. **Healthy probes & cache policy:** Keep `/ready` exempt from rate limits, fail readiness on ephemeral in-memory storage outside local dev, and allow caching of public aggregate endpoints where safe.

**Expected outcome:** A misconfigured deploy refuses to serve traffic instead of silently running with header auth and in-memory data; maintenance mode and rate limits work across all workers; concurrent admin edits don't clobber each other; and the admin UI truthfully reflects the real environment on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 Environment Defaults & Validation (`core/config.py:116-241`, `Dockerfile`, `start-prod.sh`) — `ADM16-GAP-01`

- **`load_settings()` defaults (`core/config.py:131-156`):**
  - `environment = _get_str("ENVIRONMENT", "development")` (`:132`).
  - `testing_mode = _get_bool("TESTING_MODE", True)` (`:134`) — **header auth (`X-User-Id`/`X-User-Role`) enabled by default**.
  - `repository_backend = _get_str("REPOSITORY_BACKEND", "memory")` (`:135`) — **in-memory v1 repository by default**.
  - `mock_providers = _get_bool("MOCK_PROVIDERS", True)` (`:138`), `seed_on_startup = True` (`:142`), `demo_seeding = True` (`:143`).
- **Validation gate (`validate_environment_settings`, `:169-241`):**
  - Returns immediately unless `env in ("staging", "production")` (`:172-173`).
  - When `staging`/`production`: enforces `TESTING_MODE=false`, strong `JWT_SECRET` (≥32 chars), non-default `SUPERADMIN_PASSWORD_HASH`, `DEMO_SEEDING=false`; and in `production` also `REPOSITORY_BACKEND=firestore`, `SEED_ON_STARTUP=false`, `MOCK_PROVIDERS=false`, Firebase credentials file, explicit `https://` CORS origins, `GOOGLE_API_KEY`/`GEMINI_MODEL`, and `rzp_live_*` keys.
- **Deployment gap:** Neither `Backend/Dockerfile` (`:1-30`) nor `Backend/start-prod.sh` (`:1-3`) sets `ENVIRONMENT=production`. Any container/VM started without an explicit `ENVIRONMENT` env var silently skips **all** of those checks (`ADM01-GAP-02`).
- **Readiness probe (`main.py:279-345`):**
  - `_probe_dependencies` (`:294-300`) sets `checks["storage"]["ok"] = True` whenever `get_firestore_client()` returns a client — **even when `backend == "memory_fallback"`** (in-memory fallback client does not raise).
  - `/ready` (`:341-343`) requires only `config.ok` and `storage.ok` unless `environment == "production"` — so a misconfigured deploy reports **`200 ready`** on volatile memory (`ADM16-GAP-01`).

### C.2 Runtime Parameters: Maintenance Mode & Rate Limiting (`ADM16-GAP-02` — P1)

- **`maintenance_mode`:** Stored in `system_config/global` (`superadmin_router.py:106, 1829`), **never read by any middleware or router** (grep `maintenance` in `main.py` = 0 matches). Toggling it in `SuperAdminAiSettings.tsx:250-263` changes nothing.
- **`rate_limit_per_minute`:** Stored in config (`:105`), **never read by `RateLimitMiddleware`**.
- **`RateLimitMiddleware` (`middleware/rate_limiter.py:332-406`, registered `main.py:197`):**
  1. **Per-worker in-memory state:** `user_requests` / `global_requests` deques live in process memory (`:253-270`), so `WEB_WORKERS=2` (Docker) or `4` (`start-prod.sh`) multiplies effective limits by worker count and resets on restart. Firestore `rate_limits` (`:69, 288`) is written **only on violations**, not for shared counting.
  2. **Spoofable `X-User-ID` (`:402-404`):** `_get_user_id` trusts the client-supplied `X-User-ID` header **without checking `TESTING_MODE`** — any caller can rotate `X-User-ID` to bypass per-user limits; Bearer tokens are keyed by MD5 of the raw token (`:399`), resetting on every refresh.
  3. **Proxy/NAT collapse for unauthenticated traffic (`:351`):** Unauthenticated requests use `request.client.host` — all users behind a shared NAT or ingress IP share one `default: 60`/min bucket (login/OTP self-DoS).
  4. **CORS bypass on `429` (`main.py:180-197` + `rate_limiter.py:361-378`):** Starlette runs middleware in reverse `add_middleware` order. Because `RateLimitMiddleware` is added **after** `CORSMiddleware`, its early `return JSONResponse(429)` never passes through `CORSMiddleware` → **browsers block the `429` response as a CORS error**.
  5. **Non-standard error envelope (`:365-370`):** Returns `{"error": "RATE_LIMIT_EXCEEDED", "message": ...}` with **no `detail` key** (inconsistent with FastAPI `HTTPException` and v1 error handlers; `toPanelError` reads `data.error.message`, which is `undefined` when `error` is a string).
  6. **Skip list (`:343`):** Skips `/health`, `/`, `/api/docs`, `/api/redoc`, `/api/openapi.json` — **omits `/ready`** (Docker `HEALTHCHECK` hits `/ready` every 30s, `Dockerfile:25-26`) and `/metrics`.
  7. **Blanket `no-store` (`main.py:203-208`):** `no_store_api_responses` sets `Cache-Control: no-store` on all `/api/*` responses, preventing browser/CDN caching of `/api/superadmin/public-stats` (`ADM14-GAP-03`).

### C.3 Settings Persistence & Concurrency (`PUT /system-config`, `superadmin_router.py:1804-1836`) — `ADM16-GAP-04`

- `updates = {k: v for k, v in request.model_dump().items() if v is not None}` (`:1810`) → `cfg.update(updates)` → `db.collection("system_config").document("global").set({"config": cfg, "updated_at": ...})` (`:1826-1831`).
- **Lost-update race:** Reads/writes the worker-local `cfg` dict with **no Firestore transaction or version check** — two admins saving different fields concurrently overwrite each other with their worker's stale snapshot.
- **False success on persistence failure:** Firestore exceptions are caught and logged (`:1832-1833`), and the endpoint **still returns `200 OK "System configuration updated"`** even though nothing was persisted (same defect class as `ADM10-GAP-03`).
- **Partial key coverage:** `SystemConfigUpdateRequest` (`:333-339`) accepts only 5 of 8 keys (`ADM13-GAP-01`).

### C.4 Web System Notices & Dead Code (`ADM16-GAP-03`, `ADM16-GAP-06`)

- **False "Demo Data Environment" banner (`SuperadminSecurityNotice.tsx:29-36`):**
  - Rendered unconditionally on **every** SuperAdmin page (`SuperadminPanel.tsx:48`) and on `SuperAdminLogin.tsx:83`.
  - Hardcodes: *"Restricted Governance Surface — Demo Data Environment … The panel currently operates on seeded demo data — treat changes as non-production."* — **false and dangerous** in a real production deployment where changes affect real users and payments.
- **Dead `BlockingNotice.tsx` (`:13-94`):** Component is never rendered anywhere (only its `ProposedEndpoint` interface is imported by `monitoring/spec.ts:3`) — leftover from before GAP-025 wired live monitoring.
- **Dark theme:** `SuperadminSecurityNotice.tsx:21-39` (`bg-amber-950/30`), `BlockingNotice.tsx:35-88` (`bg-amber-950/20`, `bg-slate-900/80`), and `SuperAdminAiSettings.tsx` (`bg-slate-900/60`, `text-white`).

### C.5 Flutter System Settings

**Not implemented** (`ADM16-GAP-07`). No admin settings or system-info screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Fail-Closed Environment Validation | Enforce secure env, secrets, Firestore, CORS & live providers in staging/prod | Boot backend | Refuses startup (and `/ready` `503`) if `ENVIRONMENT` missing/unsafe outside explicit local dev; Dockerfile/start-prod set `ENVIRONMENT=production` | **Unsafe default (P0/P1)** | `core/config.py:116-241`, `main.py:279-345` | Deployment operator | Dev defaults when `ENVIRONMENT` unset (`ADM16-GAP-01`); `/ready` passes on `memory_fallback` (`ADM16-GAP-01`) |
| Maintenance Mode | Temporarily block non-admin writes/AI calls with honest notice | Toggle Maintenance → confirm → Save | Global middleware returns `503` + `Retry-After` for non-admin traffic across all workers; admin bypass | **Dead setting (P1)** | `system_config/global` + middleware (missing) | SuperAdmin JWT | Never enforced (`ADM16-GAP-02`); no Web confirm (`ADM13-GAP-01`) |
| Global & Per-User Rate Limiting | Enforce `rate_limit_per_minute` across all workers safely | Set req/min → Save → traffic spike | Shared/consistent limiting keyed by verified `sub`/`uid` (or trusted proxy IP), CORS headers on `429`, standard `detail` envelope | **Broken / partial (P1)** | `RateLimitMiddleware` (`rate_limiter.py:332-406`) | SuperAdmin JWT (config) | Per-worker memory; `X-User-ID` spoof; proxy-IP collapse; CORS bypass on `429`; `/ready` not skipped (`ADM16-GAP-02`) |
| Concurrency-Safe Config Update | Save system parameters without lost updates or false success | Edit → confirm → Save | Firestore transaction + `version` check (`409` on concurrent edit); `503` on persistence failure | **Racy / false `200` (P1)** | `PUT /api/superadmin/system-config` | SuperAdmin JWT | Lost-update race; `200` on FS error (`ADM16-GAP-04`); 5 of 8 keys (`ADM13-GAP-01`) |
| Truthful Environment Banner & System Info | Display real environment, version, storage & mock status | View admin shell / System Info card | Shows `Production` / `Staging` / `Development` from `/health` + `/system-config/info`; warns only when actually in demo/mock mode | **False hardcoded banner (P1)** | `GET /health` (`main.py:266-276`) + proposed `/system-config/info` | SuperAdmin JWT | Hardcoded "Demo Data Environment" (`ADM16-GAP-03`); no system-info endpoint |
| Public Endpoint Cache Policy | Allow safe caching of public content counters | Request `/api/superadmin/public-stats` | Explicit `Cache-Control: public, max-age=60` on public stats while keeping `no-store` on private APIs | **Blocked by blanket `no-store` (P2)** | `main.py:203-208` | Public | Blanket `no-store` (`ADM16-GAP-05`, `ADM14-GAP-03`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminSystemSettingsPage` (Web `/superadmin/system-settings` or refactored `/superadmin/ai-settings` system card · Flutter `/superadmin/settings`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminSystemSettingsPage` (new Flutter `features/superadmin/presentation/pages/admin_system_settings_page.dart`; Web system-settings section separate from AI prompt/telemetry) |
| **2. Screen purpose** | Safely manage platform-wide maintenance mode, rate limits, and view truthful environment/build info |
| **3. Entry point** | SuperAdmin shell → System group → `System Settings` (`/superadmin/settings`); environment badge in shell header (`Production` / `Staging` / `Demo`) |
| **4. Navigation destination** | `AI Parameters` → `ADM-13`; `View Audit Trail` → `ADM-17`; `Readiness Details` → `/ready` diagnostic summary |
| **5. UI layout** | Light Lavender `GlassBackground`. (1) **Environment & Build `GlassCard`:** Real environment badge, `release_version` (`GIT_SHA`), storage backend (`cloud_firestore` vs `memory_fallback`), mock flags (`HERMES_MOCK`, `MOCK_PROVIDERS`, `DEMO_SEEDING`), worker count; amber warning **only** when non-production or mocks/demo seeding active (`ADM16-GAP-03`). (2) **Traffic & Availability `GlassCard`:** `Maintenance Mode` switch (with typed confirmation), `Rate Limit (req/min)` input (`10..10000`), `Quiet Hours` (read-only/env or editable if approved). (3) **Concurrency & Save bar:** Sticky footer showing `Version {n}` + `updated_by`/`updated_at`, `Discard` & `Save Changes` (opens diff/confirm dialog) |
| **6. Header and app bar** | Title `System Settings`, subtitle *"Platform availability, traffic throttling, and environment information"* |
| **7. Buttons and actions** | `Refresh`; `Save Changes` → diff/confirm dialog; `Discard`; `Copy Diagnostic Summary` (non-sensitive) |
| **8. Forms and input fields** | `maintenance_mode` (switch, default `false`), `rate_limit_per_minute` (int `10..10000`), `maintenance_message?` (optional operator notice, ≤200 chars), `reason` (`3..200 chars`) |
| **9. Validation rules** | Client bounds match backend (`10..10000`); enabling maintenance requires typing `MAINTAIN`; `409` version conflict → prompt admin to reload latest config before re-applying; **never** show success if backend returns `503` (`ADM16-GAP-04`) |
| **10. Loading state** | Skeleton cards on load; spinner on save; disable form while saving |
| **11. Empty state** | N/A (singleton config; missing doc initializes from safe defaults and displays `Not yet customized`) |
| **12. Error state** | `409` concurrent modification → *"Another admin updated settings. Reload to review their changes."*; `503` persistence failure → *"Settings were not saved — please retry"*; `401` → `/superadmin/login` |
| **13. Success state** | Updated version number, `updated_by`/`updated_at`, and confirmation that settings propagate to all workers within TTL |
| **14. Responsive behaviour** | Phone: stacked cards + sticky bottom save bar; Tablet/Desktop: 2-column layout (Environment left, Controls right) |
| **15. Accessibility requirements** | Environment/mock warnings use `role="alert"` only when active; switch has text state; confirm dialog focus-trapped |
| **16. API calls triggered** | `GET /api/superadmin/system-config` (+ proposed `/system-config/info`), `GET /health`, `PUT /api/superadmin/system-config` (with `expected_version`) |
| **17. Data displayed** | `environment`, `release_version`, `storage_backend`, mock flags, `config` (`maintenance_mode`, `rate_limit_per_minute`), `version`, `updated_by`, `updated_at` |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); never expose secret values (`JWT_SECRET`, API keys, password hashes) |

### E.2 Target Fail-Closed Boot, Config Transaction & CORS-Safe `429` Flow

```mermaid
sequenceDiagram
    autonumber
    participant Ops as Deployment (Docker / start-prod)
    participant App as FastAPI Boot & Middleware
    participant FS as Firestore (system_config/global)
    participant A as SuperAdmin

    Ops->>App: Start container (ENVIRONMENT=production set in Dockerfile/entrypoint)
    App->>App: load_settings() → ENVIRONMENT required (no silent dev in deployed images)
    alt Unsafe config (memory repo / TESTING_MODE=true / default hash)
        App->>App: Raise RuntimeError at boot; /ready → 503 (memory_fallback not OK) [FIX ADM16-GAP-01]
    else Valid
        App->>FS: Load system_config/global (version N)
    end

    A->>App: PUT /system-config { rate_limit_per_minute: 300, expected_version: N }
    App->>FS: Transaction: verify version == N → write version N+1
    alt Version mismatch / FS error
        App-->>A: 409 Conflict (or 503 on FS failure) — NEVER false 200 [FIX ADM16-GAP-04]
    else Committed
        App-->>A: 200 { version: N+1 } → all workers pick up within TTL [FIX ADM16-GAP-02]

    Note over App: Request flow: CORSMiddleware (outermost) → RateLimitMiddleware → MaintenanceMiddleware → Router
    App->>App: Key limit by verified JWT sub/uid (ignore X-User-ID unless TESTING_MODE)<br/>or trusted X-Forwarded-For IP; /ready & /health exempt
    alt Rate exceeded OR maintenance_mode == true (non-admin)
        App-->>Ops: 429 { detail: "..." } / 503 maintenance — WITH CORS headers [FIX ADM16-GAP-02]
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/system-config` | **SuperAdmin JWT** | — | `200` → `{ status: true, config: {...8 keys}, soul_prompt, audit_logs: [...] }` (+ proposed `version`, `updated_by`, `updated_at`, `environment_info`) | `401`, `403`, `500` | `AdminSystemSettingsPage`, `SuperAdminAiSettings` | Error banner + Retry; split `audit_logs` to `ADM-17` (`ADM13-GAP-04`) |
| `PUT` | `/api/superadmin/system-config` | **SuperAdmin JWT** | `SystemConfigUpdateRequest` (5 keys today: `free_daily_chat_cap` 1–100, `premium_daily_chat_cap` 1–500, `mastery_threshold_pct` 0–100, `rate_limit_per_minute` 10–10000, `maintenance_mode` bool) (+ proposed `expected_version`, `reason`, `maintenance_message`) | `200` → `{ status: true, message, config, version }` | `401`, `403`, `422` bounds/empty; *(target `409` version conflict, `503` FS failure)* | Settings form | **Currently `200` on FS failure & racy (`ADM16-GAP-04`)** — must fail honestly |
| `GET` | `/health` | **Public** (process liveness) | — | `200` → `{ status: "healthy", service: "mentor-ai-backend", version, environment, uptime_seconds }` (`main.py:266-276`) | — | Environment badge (non-sensitive fields only) | Never include secrets |
| `GET` | `/ready` | **Public** (dependency readiness) | — | `200` / `503` → `{ status, checks: { config, storage, ai_provider, payment_provider }, ... }` (`main.py:324-345`) | `503` on critical failure (in `production` includes AI & Razorpay) | Ops / load balancer | **Exempt from rate limit (`ADM16-GAP-02`)**; fail on `memory_fallback` outside dev (`ADM16-GAP-01`) |
| `GET` | `/api/superadmin/public-stats` | **Public** | — | `200` → `{ status: true, timestamp, kpis }` (+ proposed `Cache-Control: public, max-age=60`) | Currently `200 status:false` on error | Landing page (`ADM-14`) | Exempt from blanket `no-store` (`ADM16-GAP-05`) |

### Actual JSON Schemas

**Current `PUT /api/superadmin/system-config` — Request (`SystemConfigUpdateRequest`, `superadmin_router.py:333-339`):**
```json
{
  "free_daily_chat_cap": 5,
  "premium_daily_chat_cap": 50,
  "mastery_threshold_pct": 70.0,
  "rate_limit_per_minute": 300,
  "maintenance_mode": false
}
```
**`200 OK` (returned even if Firestore `.set()` failed — `:1827-1836`):**
```json
{
  "status": true,
  "message": "System configuration updated",
  "config": {
    "free_daily_chat_cap": 5,
    "premium_daily_chat_cap": 50,
    "mastery_threshold_pct": 70.0,
    "passes_for_mastery": 2,
    "failures_for_concept_wall": 3,
    "rate_limit_per_minute": 300,
    "maintenance_mode": false,
    "gemini_model": "gemini-2.5-flash-lite"
  }
}
```

**Current `RateLimitMiddleware` `429 Too Many Requests` (`rate_limiter.py:363-378` — non-standard, no CORS headers due to middleware order):**
```json
{
  "error": "RATE_LIMIT_EXCEEDED",
  "message": "Too many requests. Please try again later.",
  "limit": 60,
  "retry_after": 42,
  "reset": 1797400042
}
```
**Target `429` / `503` envelope (standard `detail` + CORS headers + `Retry-After`):**
```json
{ "detail": "Too many requests. Please retry after 42 seconds." }
```
```json
{ "detail": "eKLAVYA is undergoing scheduled maintenance. Please try again shortly." }
```

**`GET /health` → `200 OK` (`main.py:270-276`):**
```json
{
  "status": "healthy",
  "service": "mentor-ai-backend",
  "version": "1.0.0",
  "environment": "development",
  "uptime_seconds": 342.18
}
```

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `system_config/global` | `config: { free_daily_chat_cap, premium_daily_chat_cap, mastery_threshold_pct, passes_for_mastery, failures_for_concept_wall, rate_limit_per_minute, maintenance_mode, gemini_model }`, `updated_at` (+ proposed `version`, `updated_by`, `maintenance_message`) | Read once per worker at import (`superadmin_router.py:144`); overwritten without transaction/version on `PUT` (`:1829-1831`) | Add monotonic `version` + Firestore transaction (`409` on mismatch); propagate write errors as `503` (`ADM16-GAP-04`); short-TTL cross-worker cache for middleware/services (`ADM16-GAP-02`) |
| `rate_limits` | `user_id`, `endpoint`, `request_id`, `timestamp`, `type: "rate_limit_exceeded"` | Written **only on violations** (`rate_limiter.py:288`); counting uses per-worker memory deques | Either use Firestore/Redis atomic sliding-window counters (or explicit documented per-worker limits with trusted proxy IP + verified `sub` keys); add TTL cleanup on `rate_limits.timestamp` (`ADM16-GAP-02`) |
| `_SUPERADMIN_STATE["config"]` (**worker memory**) | Same config map | Read by `GET`/`PUT /system-config` only | Replace with Firestore-backed versioned settings provider shared by middleware & services |
| Environment variables (`Settings`) | `ENVIRONMENT`, `TESTING_MODE`, `REPOSITORY_BACKEND`, `MOCK_PROVIDERS`, `DEMO_SEEDING`, `SEED_ON_STARTUP`, `CORS_ALLOWED_ORIGINS`, `JWT_SECRET`, `SUPERADMIN_PASSWORD_HASH`, `RELEASE_VERSION`, `METRICS_BEARER_TOKEN`, `QUIET_HOURS_*`, `MAX_UPLOAD_MB` | Read at boot (`core/config.py:131-156`) | Set `ENVIRONMENT=production` in `Dockerfile`/`start-prod.sh` (overridable for local dev); fail boot if unset in deployed images (`ADM16-GAP-01`); never expose raw env values via API |
| `audit_events` | `UPDATE_SYSTEM_CONFIG`, `actor`, `detail`, `outcome` | Written after `PUT` (`:1835`) even if config write failed! | Write audit **only after** successful transactional commit; record `version` & structured diff (`ADM16-GAP-04`, `ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/system_settings_dtos.dart`):**
   - `SystemSettingsDto` (`config`, `version`, `updatedBy`, `updatedAt`, `environmentInfo`), `EnvironmentInfoDto` (`environment`, `releaseVersion`, `storageBackend`, `mockProviders`, `demoSeeding`, `hermesMock`, `isProductionSafe`), `UpdateSystemSettingsRequestDto` (`expectedVersion`, changed fields, `reason`, `maintenanceMessage`).
2. **Repository & Controller:**
   - `SuperAdminRepository.getSystemSettings()`, `updateSystemSettings(...)`, `getHealth()`.
   - `AdminSystemSettingsController` (autoDispose): tracks `expectedVersion`, dirty fields, exact bounds (`10..10000`), and confirmation dialogs (`MAINTAIN` typed confirm for maintenance mode).
   - Handles `409` by prompting reload-and-review; treats `503`/network errors as **not saved** (keeps form dirty).
   - Global `environmentBannerProvider`: shows a warning banner **only** when `environment != "production"` or mocks/demo seeding are active (`ADM16-GAP-03`) — never a hardcoded "Demo Data Environment" label in production.
3. **UI (`admin_system_settings_page.dart`):**
   - Light Lavender `GlassCard`s for Environment & Build info and Traffic & Availability controls, with sticky diff/save bar and link to `ADM-13` (AI knobs) and `ADM-17` (Audit).
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval — coordinated with `PAR19-GAP-01`):**
   - **Fail-closed env (`ADM16-GAP-01`):** Set `ENVIRONMENT=production` in `Backend/Dockerfile` & `start-prod.sh`; refuse boot when `ENVIRONMENT` is missing in deployed images unless `ALLOW_LOCAL_DEV_DEFAULTS=true`; make `/ready` fail (`503`) when `storage.backend == "memory_fallback"` outside explicit local dev.
   - **Effective maintenance & rate limiting (`ADM16-GAP-02`):** Add `MaintenanceMiddleware` (non-admin write/AI block with `503` + `Retry-After`, admin bypass); reorder `main.py` middleware so **`CORSMiddleware` is outermost** (added last); key rate limits by verified JWT `sub`/`uid` (ignore `X-User-ID` unless `TESTING_MODE=true`) and trusted proxy IP (`--proxy-headers` + `FORWARDED_ALLOW_IPS`); exempt `/ready`, `/health`, `/metrics`; return standard `{"detail": ...}` envelope; use shared counters or document/enforce per-worker budget.
   - **Transactional config (`ADM16-GAP-04`):** Firestore transaction on `system_config/global` with `expected_version`, `503` on persistence failure, audit only after commit.
   - **Cache exception (`ADM16-GAP-05`):** Allow `Cache-Control: public, max-age=60` on `/api/superadmin/public-stats` in `no_store_api_responses`.
5. **Web fixes (`SuperadminSecurityNotice.tsx`, `SuperAdminAiSettings.tsx`, `main.py` consumers):**
   - Replace hardcoded "Demo Data Environment" copy in `SuperadminSecurityNotice.tsx:29-36` with live environment/mock status from `/health` + `/system-config` (`ADM16-GAP-03`).
   - Add `expected_version` + `409`/`503` handling and maintenance confirmation to `SuperAdminAiSettings.tsx` (`ADM16-GAP-04`).
   - Remove dead `BlockingNotice.tsx` component (keeping the `ProposedEndpoint` type in `types.ts` if still referenced by `spec.ts`) after owner confirmation (`ADM16-GAP-06`); Light Lavender re-theme.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fail-closed environment & readiness (`ADM16-GAP-01`):** Set `ENVIRONMENT=production` in `Dockerfile` & `start-prod.sh`; require explicit `ENVIRONMENT` (or explicit local-dev opt-in); fail `/ready` on `memory_fallback` outside local dev; strip `X-User-*` from prod CORS `allow_headers` | Misconfigured deploys refuse to boot/serve instead of running header-auth + in-memory + mocks | Owner approval; coordinate with `PAR19-GAP-01` |
| **2** | **Fix middleware order, rate limiter & maintenance mode (`ADM16-GAP-02`):** Make `CORSMiddleware` outermost; key rate limits by verified `sub`/`uid` (no `X-User-ID` spoof) + trusted proxy IP; exempt `/ready`/`/health`/`/metrics`; standard `detail` error body; enforce `maintenance_mode` & `rate_limit_per_minute` from versioned Firestore config across workers | CORS-safe `429`s, unspoofable limits, working maintenance mode | Step 1; load-balancer forwarded-IP config |
| **3** | **Transactional, honest config updates (`ADM16-GAP-04`):** Add `version`, `updated_by`, `reason` & Firestore transaction to `PUT /system-config`; return `409` on conflict and `503` on persistence failure; audit only after commit | Zero lost updates or false `200` saves | Step 1 |
| **4** | **Truthful Web environment banner, cache exception & dead-code cleanup (`ADM16-GAP-03`/`05`/`06`):** Bind `SuperadminSecurityNotice` to real env/mock state; exempt `/public-stats` from `no-store`; add `409`/`503` UI handling & maintenance confirm; remove dead `BlockingNotice` component; Light Lavender theme | Accurate production UI and cacheable public stats | Steps 2–3 |
| **5** | **Build Flutter System Settings:** DTOs, repository, version-aware controller, environment banner, settings UI, and middleware/concurrency regression tests | Complete System Settings on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Unset `ENVIRONMENT` fails closed | Container / boot test | Run production image without `ENVIRONMENT` (or with `TESTING_MODE=true` / memory repo) | Boot fails fast (or `/ready` returns `503`) — never serves header-auth + in-memory traffic (`ADM16-GAP-01`) |
| Readiness on in-memory fallback | Backend integration | Start with nonexistent Firebase credentials outside explicit local-dev mode → `GET /ready` | Returns `503` with `storage.ok == false` (`ADM16-GAP-01`) |
| `429` includes CORS headers | Backend integration (`TestClient` with `Origin: https://app.eklavya.ai`) | Exceed rate limit with `Origin` header | `429` response includes `access-control-allow-origin` and standard `{"detail": ...}` body (`ADM16-GAP-02`) |
| `X-User-ID` spoofing & `/ready` exemption | Backend security | Send 100 requests with rotating `X-User-ID` headers (non-testing mode); hit `/ready` 100 times | Rotating `X-User-ID` does **not** bypass limit; `/ready` always `200`/`503` from real probe, never `429` (`ADM16-GAP-02`) |
| Maintenance mode enforcement | Backend integration + UI widget | SuperAdmin enables `maintenance_mode=true` (typed confirm) → Parent/Student write & admin read | Non-admin requests get `503` + `Retry-After` + CORS headers across all workers; SuperAdmin bypasses; UI required confirmation (`ADM16-GAP-02`) |
| Concurrent config edits | Backend concurrency test | Admin A & B read `version=3`; A saves `rate_limit=300`; B saves `maintenance_mode=true` with `expected_version=3` | A → `200 version=4`; B → **`409 Conflict`** (no lost update); reload shows A's value (`ADM16-GAP-04`) |
| Firestore write failure honesty | Backend + UI widget | Force `system_config/global` transaction to fail | `503` returned; **no** `UPDATE_SYSTEM_CONFIG` success audit written; UI keeps form dirty with error (`ADM16-GAP-04`) |
| Truthful environment banner | Web DOM + Flutter widget | Render admin shell with `environment="production"`, `demoSeeding=false`, `hermesMock=false` vs `staging` + mock | Production shows **no** "Demo Data Environment" warning; staging/mock shows accurate amber warning (`ADM16-GAP-03`) |
| Public-stats cache & RBAC | Backend + golden | `GET /api/superadmin/public-stats`; `PUT /system-config` as Parent; render at `360×800` & `1440×900` | Public stats has `Cache-Control: public, max-age=60`; private `/api/*` stays `no-store`; Parent → `403`; Light Lavender UI (`ADM16-GAP-05`/`07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM16-GAP-01` (P0/P1 — Unsafe configuration defaults when `ENVIRONMENT` is unset; neither `Dockerfile` nor `start-prod.sh` sets it):**
   - **Evidence:** `core/config.py:132-156` defaults `ENVIRONMENT="development"`, `TESTING_MODE=True`, `REPOSITORY_BACKEND="memory"`, `MOCK_PROVIDERS=True`, `SEED_ON_STARTUP=True`, `DEMO_SEEDING=True`; `validate_environment_settings` (`:172-173`) returns early unless `staging`/`production`. `Backend/Dockerfile` and `Backend/start-prod.sh` do not set `ENVIRONMENT`. `/ready` (`main.py:294-300, 341-343`) marks `storage.ok=True` on `memory_fallback` and checks AI/Razorpay only in `production`.
   - **Affected files:** `Backend/core/config.py`, `Backend/main.py`, `Backend/Dockerfile`, `Backend/start-prod.sh`.
   - **Required fix:** Set `ENVIRONMENT=production` in deployment entrypoints, require explicit opt-in for local dev defaults, and fail readiness on `memory_fallback` outside local dev.

2. **`ADM16-GAP-02` (P1 — `maintenance_mode` & `rate_limit_per_minute` unenforced; rate limiter per-worker, spoofable via `X-User-ID`, proxy-IP collapsed & CORS-bypassed on `429`):**
   - **Evidence:** No middleware reads `maintenance_mode` or `rate_limit_per_minute` (`superadmin_router.py:105-106`). `RateLimitMiddleware` (`rate_limiter.py:332-406`) uses hardcoded `RATE_LIMITS`/`GLOBAL_RATE_LIMIT=200` (`:37-63`) in per-worker memory, trusts `X-User-ID` unconditionally (`:402-404`), keys unauthenticated traffic by `request.client.host` (`:351`), returns non-standard `{"error": ...}` without `detail` (`:365-370`), omits `/ready` from its skip list (`:343`), and — because it is added after `CORSMiddleware` (`main.py:180-197`) — short-circuits `429` responses without CORS headers.
   - **Affected files:** `Backend/main.py`, `Backend/middleware/rate_limiter.py`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Reorder CORS outermost, derive identity from verified JWT `sub`/`uid` + trusted proxy IP, exempt probes, standardize `detail` errors, use shared/per-worker-safe budgets, and enforce maintenance mode.

3. **`ADM16-GAP-03` (P1 — `SuperadminSecurityNotice` hardcodes a false "Demo Data Environment" warning on every admin page, including production):**
   - **Evidence:** `SuperadminSecurityNotice.tsx:29-36` unconditionally renders *"Restricted Governance Surface — Demo Data Environment … The panel currently operates on seeded demo data — treat changes as non-production"* on every SuperAdmin screen (`SuperadminPanel.tsx:48`, `SuperAdminLogin.tsx:83`), with no environment detection.
   - **Affected files:** `Frontend_Website/src/superadmin/components/SuperadminSecurityNotice.tsx`, `SuperadminPanel.tsx`, `SuperAdminLogin.tsx`.
   - **Required fix:** Drive the banner from `/health` + `/system-config` environment/mock flags; show no demo warning in verified production.

4. **`ADM16-GAP-04` (P1 — `PUT /system-config` has a lost-update race and returns `200 OK` even when Firestore persistence fails):**
   - **Evidence:** `update_system_config` (`superadmin_router.py:1809-1835`) mutates worker-local `cfg` and writes `set({"config": cfg, ...})` without a transaction or version check; catches Firestore exceptions with `logger.error` (`:1832-1833`) and still returns `200` and logs a success audit event.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx`.
   - **Required fix:** Use a Firestore transaction with `expected_version` (`409` on conflict), propagate persistence failures as `503`, and audit only after commit.

5. **`ADM16-GAP-05` (P2 — Blanket `Cache-Control: no-store` on `/api/*` blocks public-stats caching; no admin system-info summary endpoint):**
   - **Evidence:** `no_store_api_responses` (`main.py:203-208`) sets `no-store` on every `/api/*` path, including public `/api/superadmin/public-stats` (`ADM14-GAP-03`). `/health` (`:266-276`) exposes version/environment publicly, but no SuperAdmin system-info endpoint summarizes storage backend, mock flags, and config version for the admin UI.
   - **Affected files:** `Backend/main.py`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Exempt `/api/superadmin/public-stats` with `public, max-age=60`; add non-sensitive `environment_info` to `/system-config` (or `/system-config/info`).

6. **`ADM16-GAP-06` (P3 — Dead `BlockingNotice.tsx` component & dark amber/slate System Settings UI):**
   - **Evidence:** `BlockingNotice.tsx:25-94` is never rendered (only `ProposedEndpoint` is imported as a type in `monitoring/spec.ts:3`). `SuperadminSecurityNotice.tsx:21-39` and `SuperAdminAiSettings.tsx:144-379` use dark `bg-amber-950/30`, `bg-slate-900/60`, `bg-slate-950`, `text-white`.
   - **Affected files:** `Frontend_Website/src/superadmin/components/BlockingNotice.tsx`, `SuperadminSecurityNotice.tsx`, `SuperAdminAiSettings.tsx`.
   - **Required fix:** Remove dead component after owner confirmation (move `ProposedEndpoint` type) and apply Light Lavender tokens.

7. **`ADM16-GAP-07` (P1 — Flutter System Settings missing & missing middleware-order, fail-closed env & concurrency tests):**
   - **Evidence:** No Flutter admin settings screen (`ADM00-GAP-01`). Existing tests (`test_superadmin_security.py:296-380`, `test_phase10_release_readiness.py`) cover selected prod checks, but not unset-`ENVIRONMENT` refusal, CORS on `429`, `X-User-ID` spoofing, `/ready` rate-limit exemption, or concurrent config updates.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Separate System Settings from AI Settings on Web:** Currently both live inside `SuperAdminAiSettings.tsx` (`/superadmin/ai-settings`). Splitting `/superadmin/settings` (environment, maintenance, rate limits) from `/superadmin/ai-settings` (Hermes/Gemini knobs, SOUL prompt) matches the module boundaries (`ADM-13` vs `ADM-16`).
- **Distributed rate limiting:** For multi-instance Cloud Run / multi-worker deployments, back rate limiting with Redis (or Firestore atomic counters on hot buckets with sharding) if strict global per-user limits are required.
- **Scheduled maintenance windows:** Allow scheduling `maintenance_mode` start/end with an automatic in-app banner (`ADM-15`) instead of manual toggling.

---

## Unresolved Questions for Owner

1. **Deployed environment guard:** Approve setting `ENVIRONMENT=production` in `Dockerfile`/`start-prod.sh` and requiring an explicit `ALLOW_LOCAL_DEV_DEFAULTS=true` flag for local development defaults?
2. **Rate-limit backend:** Is per-worker in-memory limiting (with corrected identity, CORS & documented worker multiplier) acceptable for v1, or do you want Redis/shared Firestore counters?
3. **Web navigation split:** Split `/superadmin/settings` (System Settings) from `/superadmin/ai-settings` (AI Configuration), and approve removing dead `BlockingNotice.tsx`?
