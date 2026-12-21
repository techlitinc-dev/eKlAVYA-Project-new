# ADM-13 — AI Configuration & Monitoring

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-13` |
| **Module Name** | AI Configuration & Monitoring (Gemini/Hermes Governance Parameters, SOUL Prompt, AI Usage & Error Telemetry, Mock-Mode Visibility) |
| **Persona** | SuperAdmin (`role: "superadmin"`) governing AI behavior, quotas, and operational health |
| **Priority** | **P0/P1** (**AI/System config knobs are dead & per-worker stale, expose only 5 of 8 keys, and save destructive toggles without confirmation** `ADM13-GAP-01`; **zero AI operational monitoring** — Gemini errors, latency, token/call usage & `HERMES_MOCK` mock-mode status invisible; health says `"configured"` on env presence alone `ADM13-GAP-02`) · **P2** (**Gemini model default drift across services** `ADM13-GAP-03`; **unversioned SOUL prompt & embedded 100-row audit table** `ADM13-GAP-04`; **AI Results feed inherits analytics schema/pagination bugs** `ADM13-GAP-05`) |
| **Dependencies** | `ADM-00` (`ADM00-GAP-02` dead config), `ADM-01`, `ADM-02` (`02_SUPERADMIN_DASHBOARD.md` — health probes), `ADM-06`, `ADM-12`, `ADM-16` (`16_SYSTEM_SETTINGS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `STU-12`, `STU-13`, `STU-15`, `STU-16` (`STU16-GAP-02` hardcoded cap 50, `STU16-GAP-10` dropped `mock`), `PAR-08` (`PAR08-GAP-02` briefings) |
| **Current implementation status** | **Backend:** `GET`/`PUT /api/superadmin/system-config` (`superadmin_router.py:1791-1836`) returns 8 config keys, `SOUL_PROMPT`, and durable `audit_events`; `/analytics` (`:1886-1904`) lists test analytics — **but config is never read by AI services, only 5 keys are updatable, model defaults drift across services, and no AI usage/error/mock telemetry endpoint exists** (`ADM13-GAP-01`–`04`) · **Web:** `SuperAdminAiSettings.tsx` edits 5 parameters, shows 3 read-only constants, SOUL prompt + Copy, and 100 audit rows — **with no confirmation on maintenance mode, mismatched client bounds, and dark amber/slate styling**; `AiResultsMonitoring.tsx` monitors test reports, not AI health (`ADM13-GAP-01`/`04`/`05`/`06`) · **Flutter:** **Not implemented** (`ADM13-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:97-145`, `:204-231`, `:333-339`, `:1791-1836`, `:1886-1904`), `Backend/services/ai_contract.py` (`:28-136`), `Backend/services/hermes_agent_service.py` (`:52`, `:63+`, `:223-230`), `Backend/services/ai_hub_admissions_service.py` (`:41`, `:252`), `Backend/services/gemini_analytics_service.py` (`:169`), `Backend/services/gemini_scheduler_service.py` (`:164`, `:527`), `Backend/utils/gemini_client.py` (`:61`), `Backend/core/config.py` (`:230`), `Frontend_Website/src/superadmin/pages/{SuperAdminAiSettings,monitoring/AiResultsMonitoring,monitoring/spec}.tsx/ts`, `Backend/tests/{test_phase4_superadmin,test_phase5_ai_governance}.py` |

---

## B. Module Purpose

AI Configuration & Monitoring gives SuperAdmins **truthful control and observability** over eKLAVYA's Gemini-powered features (Hermes Mentor, Mastery Quizzes, Daily/Weekly Briefings, Snap & Solve, Similar Questions, Rank Prediction, Diagnostic Analytics, and Study Schedules):

1. **Effective AI governance:** Configure chat caps, mastery thresholds, rate limits, maintenance mode, and model selection — **with guaranteed effect** on the enforcing services across all workers.
2. **Operational AI telemetry:** See real call volume, token consumption, error rates (`503` provider outages, `429` quota/cap rejections), and latency per AI feature, plus estimated cost.
3. **Mock-mode & model transparency:** Prominently display the **actual** model invoked per subsystem and warn immediately if `HERMES_MOCK=true` (canned responses) in a deployed environment.
4. **Prompt governance:** Inspect the active Hermes SOUL prompt with a version hash so AI sessions and summaries can be traced to the exact prompt version.
5. **AI output quality monitoring:** Inspect generated diagnostic/AI results (using correct `overview.*` fields) to spot malformed or low-quality outputs.

**Expected outcome:** Saving an AI setting changes real runtime behavior; operators can see Gemini usage, failures, and mock mode at a glance; displayed model names match actual invocations; and all screens follow the Light Lavender design system on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 AI Configuration Surface (`GET`/`PUT /system-config`, `SuperAdminAiSettings.tsx`)

- **Backend config state (`superadmin_router.py:97-145`, `:1791-1836`):**
  - `_SUPERADMIN_STATE["config"]` holds 8 keys (`free_daily_chat_cap: 5`, `premium_daily_chat_cap: 50`, `mastery_threshold_pct: 70.0`, `passes_for_mastery: 2`, `failures_for_concept_wall: 3`, `rate_limit_per_minute: 200`, `maintenance_mode: false`, `gemini_model`).
  - `PUT /system-config` validates bounds (`:1812-1825`), updates the in-process dict, persists `system_config/global`, and audits `UPDATE_SYSTEM_CONFIG`.
  - **`SystemConfigUpdateRequest` (`:333-339`) exposes only 5 keys** — `passes_for_mastery`, `failures_for_concept_wall`, and `gemini_model` are **not accepted** (`ADM13-GAP-01`).
  - **Dead & per-worker stale (`ADM00-GAP-02`):** Grep across `Backend/` confirms no AI/gating/rate-limit service reads `_SUPERADMIN_STATE` or `system_config`. With `--workers 4`, edits apply only to one worker's memory.
- **Web form (`SuperAdminAiSettings.tsx:29-305`):**
  - Edits the 5 PUT-eligible keys (`:30-36`, `:167-265`) and labels the other 3 **"Fixed Architectural Constants (Read-Only)"** (`:267-292`).
  - **No confirmation** before enabling `Maintenance Mode` or changing global caps/rate limits (`:65-82` submits immediately).
  - **Client/server bound mismatch:** Web inputs allow `min="0"` for chat caps (`:175, 194`) and `min="1"` for rate limit (`:234`), while backend requires `1..100`, `1..500`, and `10..10000` (`superadmin_router.py:1813-1818`) → avoidable `422`s.
  - Duplicate `logLocalAudit` (`:72, 78`).
- **SOUL Prompt (`superadmin_router.py:1798`, `SuperAdminAiSettings.tsx:307-336`):**
  - Returns `SOUL_PROMPT` imported from `hermes_agent_service.py:63` (read-only Python constant) in a scrollable `<pre>` with `Copy Prompt`.
  - No prompt version/hash stored on `hermes_sessions` or `daily_summaries` for auditability (`ADM13-GAP-04`).
- **Embedded Audit Table (`SuperAdminAiSettings.tsx:117`, `:338-379`):**
  - Slices `audit_logs` to 100 (`:117`), renders `key={idx}` (`:364`) with no filter/pagination, and forces `GET /system-config` to run `_load_audit_events()` (full `audit_events` stream + Python sort, `:185-201`) on every load/save (`ADM13-GAP-04`).

### C.2 Missing AI Operational Monitoring (`ADM13-GAP-02` — P1)

1. **What exists today:**
   - `meter_usage(student_id, feature, tokens_used)` (`ai_contract.py:93-117`) writes `hermes_usage/{student_id}_{utc_date}.features.{feature} = { calls, tokens }` — called by `/api/ai-hub/rank/predict` and `/qa/generate-similar-questions` (`sathee_ai_router.py:160-161, 178-179`). Hermes chat meters `chat_turns` separately (`hermes_agent_service.py:394-398`).
   - `AIProviderUnavailableError` (`→ 503`) and `AIQuotaExceededError` (`→ 429`) (`ai_contract.py:28-33`) provide honest error semantics to callers.
   - `AiResultsMonitoring.tsx` (`:20-36`) calls `GET /api/superadmin/analytics` — which lists **student diagnostic `analytics_reports`**, not AI operational metrics.
2. **What is completely missing for SuperAdmin:**
   - **No aggregation of `hermes_usage.features`** (calls & tokens per feature, per day, per plan, estimated Gemini cost).
   - **No error/outage telemetry:** `503` provider failures and `429` quota rejections are never counted or stored in an admin-queryable collection.
   - **No latency metrics:** Gemini call duration / time-to-first-token (SSE) is uninstrumented (`pipeline_lag_seconds: None` in `/workflow-stats`, `:1969`).
   - **No `HERMES_MOCK` / `AI_HUB_MOCK` indicator:** `HERMES_MOCK` (`hermes_agent_service.py:52`) and `AI_HUB_MOCK` (`ai_hub_admissions_service.py:41`) switch users to canned responses, yet `/overview` and `/system-config` never surface mock mode. `_probe_system_health` (`superadmin_router.py:228-230`) reports `gemini_ai_engine: "configured"` whenever `GOOGLE_API_KEY` is non-empty — **even when `HERMES_MOCK=true` or the key is invalid** (`ADM13-GAP-02`).
   - **No coverage of OCR / briefings / schedules in metering:** `POST /api/ai-hub/vision/ocr`, `/chat/stream`, diagnostic generation, and schedule generation do not all call `meter_usage`.

### C.3 Gemini Model Default Drift (`ADM13-GAP-03` — P2)

| File & Line | Default Model When `GEMINI_MODEL` Unset |
|---|---|
| `superadmin_router.py:107` (`_SUPERADMIN_STATE["config"]["gemini_model"]`) & `SuperAdminAiSettings.tsx:276` fallback | `gemini-2.5-flash-lite` |
| `utils/gemini_client.py:61` & `ai_hub_admissions_service.py:252` | `gemini-2.5-flash-lite` |
| `gemini_analytics_service.py:169` | **`gemini-3.5-flash-lite`** |
| `gemini_scheduler_service.py:164, 527` & `core/config.py:230` & `test_phase10_release_readiness.py:42` | **`gemini-3.5-flash-lite`** |

When `GEMINI_MODEL` is unset, the admin UI labels `gemini-2.5-flash-lite` as **"Active Gemini Model"** while Diagnostic Analytics and Study Schedule generation invoke **`gemini-3.5-flash-lite`**.

### C.4 AI Results Monitoring Defects (`AiResultsMonitoring.tsx`, `spec.ts:91-112`)

Inherits `ADM-04` monitoring defects:
- `ANALYTICS_COLUMNS` reads top-level `student_id`, `exam_type`, `percentage`, `priority_topics_count` instead of **`overview.*`** (`PAR06-GAP-01`).
- `/analytics` (`superadmin_router.py:1897-1902`) returns full raw `analytics_reports` documents (heavy blobs), unsorted, with no `student_id` filter, 50-row cap without pager, no `MHT_CET` filter, and misleading `LIVE MONITORING ACTIVE` badge (`ADM04-GAP-02`/`03`/`04`/`06`).

### C.5 Flutter AI Configuration & Monitoring

**Not implemented** (`ADM13-GAP-06`). No admin AI screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| AI Governance Parameters | Edit chat caps, mastery threshold, rate limit & maintenance mode with real effect | Edit → review diff → confirm → Save | Enforcing services read durable config across all workers; confirm before maintenance mode | Web: **Dead config (P0/P1)** · Flutter: Not implemented | `GET`/`PUT /api/superadmin/system-config` | SuperAdmin JWT | No service reads config (`ADM13-GAP-01`); 3 keys uneditable; no confirm; bound mismatch (`ADM13-GAP-01`) |
| Active Model & Mock-Mode Banner | See actual Gemini model per subsystem + live/mock indicator | View AI Settings header | Shows real `GEMINI_MODEL` per service + prominent amber/red banner when `HERMES_MOCK=true` | **Not implemented (P1)** | Extend `/system-config` or `GET /api/superadmin/ai/health` | SuperAdmin JWT | Model drift (`ADM13-GAP-03`); mock mode invisible; env-only health check (`ADM13-GAP-02`) |
| AI Usage, Cost & Error Telemetry | Calls, tokens, estimated cost, `503`/`429` counts & latency per feature/day | Open AI Monitoring → select range/feature | Aggregated from durable `hermes_usage` + `ai_error_events` | **Not implemented (P1)** | `GET /api/superadmin/ai/usage?from=&to=&feature=` (proposed) | SuperAdmin JWT | Usage written (`ai_contract.py:93`) but never aggregated; errors/latency uninstrumented (`ADM13-GAP-02`) |
| SOUL Prompt Inspection & Versioning | View active Socratic prompt + version hash | View / Copy prompt | Read-only prompt + SHA-256 version recorded on AI sessions/summaries | Web: Read-only copy (P2) · Flutter: Not implemented | `GET /system-config` (`soul_prompt`) | SuperAdmin JWT | No version hash or draft/publish (`ADM13-GAP-04`) |
| AI Results Quality Feed | Inspect generated diagnostic AI reports (`overview.*`) | Filter exam/student → open report | Sanitized, newest-first, paginated reports with `overview.*` fields | Web: Partially implemented (P2) · Flutter: Not implemented | `GET /api/superadmin/analytics` | SuperAdmin JWT | Top-level key mismatch, full blobs, 50-cap, no `MHT_CET` (`ADM13-GAP-05`) |
| Dedicated Audit Log View | Filter/paginate admin audit trail | Link `View Full Audit Log` | Routed to `ADM-17` with action/actor/date filters | Embedded 100-row slice (P2) | `GET /system-config` (`audit_logs`) | SuperAdmin JWT | Embedded slice blocks `/system-config` on full collection scan (`ADM13-GAP-04`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminAiConfigurationPage` & `AdminAiMonitoringPage` (Web `/superadmin/ai-settings` + `/superadmin/ai-monitoring` · Flutter same)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminAiConfigurationPage` (Web `SuperAdminAiSettings.tsx` refactored) and `AdminAiMonitoringPage` (new Web & Flutter operational AI dashboard) |
| **2. Screen purpose** | Safely govern AI behavior/models and monitor real Gemini usage, errors, latency, and mock-mode status |
| **3. Entry point** | SuperAdmin shell → `AI Configuration` (`/superadmin/ai-settings`) and `AI Monitoring` (`/superadmin/ai-monitoring`); amber banner on any admin page when `mock_mode == true` |
| **4. Navigation destination** | Feature error spike → filtered error log / affected student (`ADM-04`); `View Full Audit Trail` → `ADM-17`; `AI Results Quality` → report viewer (`ADM-04`) |
| **5. UI layout** | **AI Configuration:** (1) Prominent status banner (`LIVE GEMINI` green vs `MOCK MODE ACTIVE — HERMES_MOCK=true` amber/red, `ADM13-GAP-02`); (2) `Runtime Governance Parameters` `GlassCard` with all editable knobs, exact bounds, dirty-state diff & confirmation dialog on maintenance/cap changes; (3) `Subsystem Model Map` table showing actual model per service (Chat, Summary, Analytics, Scheduler, Vision); (4) `Hermes SOUL Prompt` read-only card with version hash + Copy; (5) link to `ADM-17` instead of embedded audit table. **AI Monitoring:** Date-range selector + KPI cards (`Total AI Calls`, `Tokens Used`, `Est. Cost`, `503 Provider Errors`, `429 Quota Rejections`, `Avg Latency`), calls/tokens trend chart, per-feature breakdown table (`chat`, `daily_summary`, `weekly_report`, `similar_questions`, `rank_prediction`, `vision_ocr`, `schedule`, `diagnostic`), and paginated `AI Results Quality` feed (`overview.*`) |
| **6. Header and app bar** | `AI Configuration` (*"Govern Hermes quotas, mastery rules, and Gemini models"*) / `AI Monitoring` (*"Live usage, token consumption, errors, and output quality"*) |
| **7. Buttons and actions** | `Refresh`; `Save Changes` (opens diff/confirm dialog when maintenance mode or caps change); `Copy Prompt`; `Copy Error ID`; filter chips |
| **8. Forms and input fields** | Numeric inputs with exact backend bounds (`free_daily_chat_cap` 1–100, `premium_daily_chat_cap` 1–500, `mastery_threshold_pct` 0–100, `rate_limit_per_minute` 10–10000; if approved: `passes_for_mastery` 1–10, `failures_for_concept_wall` 1–10, `gemini_model` allowlisted select); reason field on config change |
| **9. Validation rules** | Client bounds match backend exactly (`ADM13-GAP-01`); confirm dialog required for `maintenance_mode=true` or cap reductions; never display env-only `"configured"` as `"healthy"` when `HERMES_MOCK=true` or probe failing |
| **10. Loading state** | Skeleton cards/charts/table on initial load; retain prior data with progress bar on range change |
| **11. Empty state** | *"No AI usage recorded in this period"* + explanation of metered features; *"No AI errors recorded"* (positive empty state) |
| **12. Error state** | Section-level errors with Retry; `401` → `/superadmin/login`; `403` → permission denied |
| **13. Success state** | Config saved → `SnackBar` *"Configuration published (version N) — active across all workers"*; usage charts populated from real aggregates |
| **14. Responsive behaviour** | Phone: stacked cards, horizontally scrollable feature table/charts; Tablet/Desktop: multi-column grids & full tables |
| **15. Accessibility requirements** | Mock-mode banner uses `role="alert"`; switches labeled with state text; chart has tabular fallback; focus-trapped confirm dialog |
| **16. API calls triggered** | `GET`/`PUT /api/superadmin/system-config`; `GET /api/superadmin/ai/health` & `/ai/usage` (proposed); `GET /api/superadmin/analytics` (sanitized/paginated) |
| **17. Data displayed** | Effective config + version, `mock_mode`, per-service model names, `soul_prompt` + `soul_prompt_version`, usage/cost/error aggregates, sanitized AI report summaries |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); never expose `GOOGLE_API_KEY` or raw student prompts in aggregate views |

### E.2 Target AI Config Publication & Telemetry Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AI Configuration / Monitoring
    participant API as FastAPI /api/superadmin
    participant SVC as AI Services (Hermes, Gating, Limiter)
    participant FS as Firestore

    A->>UI: Open AI Configuration
    UI->>API: GET /system-config (+ /ai/health)
    Note over API,FS: [FIX ADM13-GAP-02] Return mock_mode=HERMES_MOCK, real per-service models,<br/>soul_prompt_version — NOT env-only "configured"
    API-->>UI: 200 { config, config_version, mock_mode: true, soul_prompt, ... }
    UI->>A: Prominent banner: "MOCK MODE ACTIVE (HERMES_MOCK=true)" [FIX ADM13-GAP-02]

    A->>UI: Set free_daily_chat_cap 5 → 8 → Save
    UI->>A: Confirm diff dialog (no silent save) [FIX ADM13-GAP-01]
    A->>UI: Confirm
    UI->>API: PUT /system-config { free_daily_chat_cap: 8, reason: "..." }
    API->>FS: Transactional config write (version N+1) + audit_events
    Note over SVC,FS: [FIX ADM13-GAP-01] FeatureGatingService.chat_cap reads Firestore config<br/>(short TTL cache + version check) across ALL workers
    API-->>UI: 200 { config, config_version: N+1 }

    Note over SVC,FS: On every AI call: meter_usage writes calls/tokens;<br/>on 503/429/timeout write ai_error_events { feature, code, latency_ms } [FIX ADM13-GAP-02]
    A->>UI: Open AI Monitoring → last 7 days
    UI->>API: GET /ai/usage?from=...&to=...
    API-->>UI: 200 { totals, per_feature, daily_series, error_counts }
    UI->>A: Real usage, cost estimate & error-rate charts
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/system-config` | **SuperAdmin JWT** | — | `200` → `{ status: true, config: {...8 keys}, soul_prompt, audit_logs: [...] }` (+ proposed `config_version`, `mock_mode`, `service_models`, `soul_prompt_version`) | `401`, `403`, `500` | `AdminAiConfigurationPage` | Error banner + Retry; **split `audit_logs` out to `ADM-17` so config loads fast (`ADM13-GAP-04`)** |
| `PUT` | `/api/superadmin/system-config` | **SuperAdmin JWT** | `SystemConfigUpdateRequest` (5 keys today; bounds `1..100`, `1..500`, `0..100`, `10..10000`, `bool`) (+ proposed `reason?` & remaining keys) | `200` → `{ status: true, message, config }` | `401`, `403`, `422` out-of-bounds / empty update | `Runtime Governance Parameters` | Keep form values; show `detail`; **must take effect in all workers (`ADM13-GAP-01`)** |
| `GET` | `/api/superadmin/analytics` | **SuperAdmin JWT** | `exam_type?`, `limit?` (1–200, def 50), `offset?` (+ proposed `student_id?`) | `200` → `{ status: true, total, limit, offset, reports: [...] }` (currently full raw docs) | `401`, `403`, `500` | `AiResultsMonitoringPage` | Map `overview.*`, sanitize & paginate (`ADM13-GAP-05`) |
| `GET` | `/api/superadmin/ai/health` *(proposed)* | **SuperAdmin JWT** | — | `{ status: true, mock_mode: bool, provider_configured: bool, service_models: {...}, cached_probe: { status, latency_ms, checked_at }, soul_prompt_version }` | `401`, `403` | Status banner & model map | **NOT IMPLEMENTED** (`ADM13-GAP-02`/`03`) |
| `GET` | `/api/superadmin/ai/usage` *(proposed)* | **SuperAdmin JWT** | `from?`, `to?`, `feature?` | `{ status: true, totals: { calls, tokens, est_cost_usd, errors_503, errors_429, avg_latency_ms }, per_feature: [...], daily: [...] }` | `401`, `403`, `422` | AI Monitoring dashboard | **NOT IMPLEMENTED** (`ADM13-GAP-02`) |

### Actual JSON Schemas

**Current `GET /api/superadmin/system-config` → `200 OK` (`superadmin_router.py:1795-1801`):**
```json
{
  "status": true,
  "config": {
    "free_daily_chat_cap": 5,
    "premium_daily_chat_cap": 50,
    "mastery_threshold_pct": 70.0,
    "passes_for_mastery": 2,
    "failures_for_concept_wall": 3,
    "rate_limit_per_minute": 200,
    "maintenance_mode": false,
    "gemini_model": "gemini-2.5-flash-lite"
  },
  "soul_prompt": "You are Hermes, a friendly one-on-one AI mentor for a student preparing for competitive exams in India (JEE Main, JEE Advanced, NEET, CBSE boards).\n…",
  "audit_logs": [
    {
      "event_id": "…",
      "id": "aud_1a2b3c4d",
      "timestamp": "2026-12-16T09:15:00+00:00",
      "actor": "admin@eklavya.ai",
      "action": "UPDATE_SYSTEM_CONFIG",
      "detail": "Updated system parameters: {'free_daily_chat_cap': 10}",
      "outcome": "success"
    }
  ]
}
```

**`PUT /api/superadmin/system-config` — Request & `200 OK` (`:1805-1836`):**
```json
{
  "free_daily_chat_cap": 8,
  "premium_daily_chat_cap": 60,
  "mastery_threshold_pct": 75.0,
  "rate_limit_per_minute": 200,
  "maintenance_mode": false
}
```
```json
{
  "status": true,
  "message": "System configuration updated",
  "config": { "free_daily_chat_cap": 8, "premium_daily_chat_cap": 60, "mastery_threshold_pct": 75.0, "passes_for_mastery": 2, "failures_for_concept_wall": 3, "rate_limit_per_minute": 200, "maintenance_mode": false, "gemini_model": "gemini-2.5-flash-lite" }
}
```
*(Currently returns `200` even though **no AI service applies these values** — `ADM13-GAP-01`; `passes_for_mastery`, `failures_for_concept_wall`, `gemini_model` cannot be changed via `PUT` — `:333-339`.)*

**Target `GET /api/superadmin/ai/health` (proposed — NOT IMPLEMENTED):**
```json
{
  "status": true,
  "mock_mode": true,
  "provider_configured": true,
  "service_models": {
    "hermes_chat": "gemini-2.5-flash-lite",
    "daily_summary": "gemini-2.5-flash-lite",
    "diagnostic_analytics": "gemini-3.5-flash-lite",
    "study_scheduler": "gemini-3.5-flash-lite",
    "vision_ocr": "gemini-2.5-flash-lite"
  },
  "soul_prompt_version": "sha256:9f2c1ab84d0e",
  "config_version": 4,
  "cached_probe": { "status": "skipped_mock_mode", "checked_at": "2026-12-16T09:30:00+00:00" }
}
```

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `system_config/global` | `config: { 8 keys }`, `updated_at` | Written on `PUT /system-config` (`:1829`); read once per worker at import (`:144`) | Add `version` (monotonic int) & `updated_by`; read via short-TTL cache (e.g. 10–30s) or version check in enforcing services (`ADM13-GAP-01`) |
| `_SUPERADMIN_STATE["config"]` (**worker memory**) | Same 8 keys | Per-process cache (`:98-145`, `:1797`, `:1809`) | Eliminate as source of truth; treat Firestore as authoritative across workers |
| `hermes_usage` | `{student_id}_{utc_date}` → `chat_turns`, `quiz_attempts`, `features: { feature: { calls, tokens } }`, `updated_at` | Written by `meter_usage` (`ai_contract.py:93-117`) & Hermes; **never aggregated for admin** | Aggregate `features` per day/feature for `/ai/usage`; extend metering to OCR, SSE doubt solver, briefings, diagnostic & schedule generation; use consistent date bucket (`PAR08-GAP-07`) |
| `ai_error_events` *(proposed)* | `event_id`, `timestamp`, `feature`, `student_id` (hashed/internal), `error_code` (`provider_unavailable`/`quota_exceeded`/`timeout`/`invalid_json`), `http_status` (`503`/`429`), `latency_ms`, `model` | Does not exist — `AIProviderUnavailableError`/`AIQuotaExceededError` (`ai_contract.py:28-33`) only returned to caller | Write lightweight error events on AI failures; index `(timestamp DESC)`, `(feature ASC, timestamp DESC)` with TTL retention (e.g. 30–90 days) (`ADM13-GAP-02`) |
| `hermes_sessions` / `daily_summaries` | `soul_prompt_version?`, `model?`, `mock?` | `mock` written on summaries (`hermes_summary_service.py:120`), not versioned prompt | Record `soul_prompt_version` & `model` on AI outputs for auditability (`ADM13-GAP-04`) |
| `analytics_reports` | `overview.*`, `ai_insights`, `generated_at` | Full `.stream()` in `/analytics` (`superadmin_router.py:1897`) | Project `overview.*` summaries + paginate (`ADM13-GAP-05`) |
| `audit_events` | `UPDATE_SYSTEM_CONFIG`, actor, diff | Full `.stream()` on every `GET /system-config` (`:1800`) | Move to dedicated paginated `GET /api/superadmin/audit-events` (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_ai_dtos.dart`):**
   - `SystemConfigDto` (all 8 keys + `configVersion`), `SystemConfigUpdateDto` (dirty-only fields + `reason`), `AiHealthDto` (`mockMode`, `providerConfigured`, `serviceModels`, `soulPromptVersion`, `cachedProbe`), `AiUsageReportDto` (`totals`, `perFeature`, `daily`).
2. **Repository & Controllers:**
   - `SuperAdminRepository.getSystemConfig()`, `updateSystemConfig(...)`, `getAiHealth()`, `getAiUsage({from, to, feature})`, `getAnalyticsReports(...)`.
   - `AdminAiConfigController` (autoDispose): loads config + health in parallel; tracks dirty fields; validates exact backend bounds client-side; requires confirmation dialog before saving maintenance mode or cap reductions.
   - `AdminAiMonitoringController` (autoDispose): date-range & feature filters, fault-isolated section states.
   - Global `aiMockModeBannerProvider`: surfaces a non-dismissible amber/red banner across SuperAdmin screens whenever `mockMode == true` (`ADM13-GAP-02`).
3. **UI (`admin_ai_configuration_page.dart`, `admin_ai_monitoring_page.dart`):**
   - Light Lavender `GlassCard`s; `Maintenance Mode` switch with explicit warning dialog; subsystem model table; SOUL prompt viewer with version hash + copy; usage/cost/error KPI cards + zero-dependency `CustomPainter` trend chart + per-feature table; sanitized `overview.*` AI Results feed.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Wire `FeatureGatingService`, `MicroTopicService`/`MasteryQuizService`, rate limiter, maintenance middleware, and Gemini client to read `system_config/global` with version/TTL cache (`ADM13-GAP-01`).
   - Unify `GEMINI_MODEL` default across all services (`ADM13-GAP-03`); expose `/ai/health` (`mock_mode`, `service_models`, cached real probe) and `/ai/usage` (aggregating `hermes_usage.features` + `ai_error_events`) (`ADM13-GAP-02`).
   - Split `audit_logs` out of `GET /system-config` (`ADM-17`); sanitize/paginate `/analytics` (`ADM13-GAP-05`).
5. **Web fixes (`SuperAdminAiSettings.tsx`, `AiResultsMonitoring.tsx`, `spec.ts`):**
   - Add mock-mode banner, diff/confirm dialog, exact bounds (`1..100`, `1..500`, `10..10000`), all approved config keys, model map; remove embedded 100-row audit table in favor of `ADM-17` link (`ADM13-GAP-01`/`04`).
   - Fix `ANALYTICS_COLUMNS` to `overview.*`, add pager/`MHT_CET`/student filter & honest refresh label (`ADM13-GAP-05`).
   - Remove duplicate `logLocalAudit`; Light Lavender re-theme (`ADM13-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Make AI governance config live & versioned (`ADM13-GAP-01`, `ADM00-GAP-02`):** Add `version`/`updated_by`/`reason` to `system_config/global`; update `FeatureGatingService.chat_cap`, mastery quiz threshold/passes/wall failures, rate limiter, and maintenance middleware to read it (short-TTL cache + version check); expand `SystemConfigUpdateRequest` for approved keys | Saving AI settings changes real behavior across all workers within TTL | `PAR-19` Wave 0 coordination; owner sign-off |
| **2** | **Unify model config & expose AI health + mock banner (`ADM13-GAP-02`, `ADM13-GAP-03`):** Use one `GEMINI_MODEL` default (or explicit per-service envs) everywhere; add `GET /ai/health` returning `mock_mode`, `service_models`, `soul_prompt_version`, and cached real probe (or `skipped_mock_mode`); show global SuperAdmin mock banner | No model drift; mock mode impossible to miss; health reflects real state | Step 1 |
| **3** | **Add AI usage & error telemetry (`ADM13-GAP-02`):** Meter all AI features consistently; record `ai_error_events` on `503`/`429`/timeout/parse failure; implement `GET /ai/usage` aggregating calls, tokens, est. cost, errors & latency | Operators see real Gemini consumption and failure rates | Step 2 |
| **4** | **Decouple audit logs & sanitize AI Results feed (`ADM13-GAP-04`, `ADM13-GAP-05`):** Remove `audit_logs` from `/system-config` (use `ADM-17` endpoint); project `overview.*` + paginate/filter `/analytics` | Fast config loads and accurate AI output-quality feed | `ADM-17` endpoint; `ADM04-GAP-02` |
| **5** | **Upgrade Web AI Settings & Monitoring UI (`ADM13-GAP-01`–`06`):** Confirm dialogs, exact bounds, mock banner, model map, versioned prompt, link to Audit Logs, fixed AI Results columns/pager, Light Lavender theme | Truthful, safe Web AI Configuration & Monitoring | Steps 1–4 |
| **6** | **Build Flutter AI Configuration & Monitoring:** DTOs, repository, controllers, global mock banner, config & monitoring screens, tests | Full AI governance & observability on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Chat cap config takes effect | Backend integration | Set `free_daily_chat_cap = 3` via `PUT /system-config` → student sends 4 Hermes messages (hitting any worker) | 3 succeed; 4th returns `429` with cap `3` (`ADM13-GAP-01`) |
| Mastery threshold & wall config take effect | Backend integration | Set `mastery_threshold_pct = 80`, `passes_for_mastery = 3`, `failures_for_concept_wall = 2` → submit quizzes at 75% and 85% | 75% does not pass; 85% passes; 3 passes required for `MASTERED`; 2 fails lock wall (`ADM13-GAP-01`) |
| Maintenance mode enforcement | Backend integration + UI widget | Enable `maintenance_mode = true` (with confirm) → student/parent write request vs admin request | Non-admin write blocked with honest `503`/maintenance message; admin routes still work; Web/Flutter require confirmation before enabling (`ADM13-GAP-01`) |
| Client/server bound parity | Web DOM + Flutter widget | Enter `0` chat cap or `5` req/min → submit | Blocked inline before API call (matches backend `1..100` / `10..10000`) (`ADM13-GAP-01`) |
| Mock-mode visibility | Backend + Web DOM + Flutter widget | Start with `HERMES_MOCK=true` and dummy `GOOGLE_API_KEY` → open any admin screen | Global banner shows **MOCK MODE ACTIVE**; health never claims live Gemini `healthy` (`ADM13-GAP-02`) |
| Model drift eliminated | Backend unit + UI widget | Unset `GEMINI_MODEL` → read `/ai/health` and invoke analytics/scheduler | All subsystems report and invoke the **same** configured model (`ADM13-GAP-03`) |
| Usage & error aggregation | Backend integration + chart widget | Generate chat + similar questions + forced `503` outage → `GET /ai/usage?from=today` | Calls, tokens, and `errors_503` match actual invocations; chart sums equal totals (`ADM13-GAP-02`) |
| Fast config load & AI Results parity | Backend + Web/Flutter widget | Seed 500 `audit_events` + reports with `overview.percentage` → open AI Settings & AI Results | `/system-config` does not stream `audit_events`; AI Results shows real `overview.*` values with working pager (`ADM13-GAP-04`/`05`) |
| RBAC & Light Lavender | Backend security + golden | Parent/Student calls `/system-config` or `/ai/usage`; render at `360×800` & `1440×900` | `403` for non-admins; no secrets in payloads; responsive Light Lavender UI (`ADM13-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM13-GAP-01` (P0/P1 — AI governance config is dead & per-worker stale, exposes only 5 of 8 keys, and saves destructive toggles without confirmation):**
   - **Evidence:** `_SUPERADMIN_STATE["config"]` (`superadmin_router.py:97-145`, `:1791-1836`) has zero consumers in `FeatureGatingService`, mastery quizzes, rate limiter, or maintenance handling (`ADM00-GAP-02`), and is cached per worker. `SystemConfigUpdateRequest` (`:333-339`) omits `passes_for_mastery`, `failures_for_concept_wall`, `gemini_model`. `SuperAdminAiSettings.tsx:65-82` saves immediately with no confirmation on `maintenance_mode` (`:250-263`), labels the 3 omitted keys "Fixed Architectural Constants" (`:267-292`), and uses `min="0"`/`min="1"` (`:175, 194, 234`) that contradict backend `422` bounds (`:1813-1818`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{feature_gating_service,mastery_quiz_service,micro_topic_service}.py`, `Backend/middleware/rate_limiter.py`, `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx`.
   - **Required fix:** Wire enforcing services to versioned Firestore config, expand editable keys as approved, add confirmation dialogs, and align client bounds.

2. **`ADM13-GAP-02` (P1 — Zero AI operational monitoring: usage, errors, latency & mock-mode status invisible; env-only health probe):**
   - **Evidence:** `meter_usage` writes `hermes_usage.features.{calls, tokens}` (`ai_contract.py:93-117`), but no admin endpoint aggregates it; `AIProviderUnavailableError`/`AIQuotaExceededError` (`:28-33`) are never recorded for admin analysis; latency is uninstrumented; OCR/SSE/briefings/schedules are not consistently metered. `_probe_system_health` (`superadmin_router.py:228-230`) reports `"configured"` on `GOOGLE_API_KEY` presence alone, ignoring `HERMES_MOCK`/`AI_HUB_MOCK` (`hermes_agent_service.py:52`, `ai_hub_admissions_service.py:41`). `AiResultsMonitoring.tsx` monitors test reports, not AI operations.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/ai_contract.py`, `Backend/services/ai_hub_admissions_service.py`, Web & Flutter AI monitoring UI.
   - **Required fix:** Add `/ai/health` (with `mock_mode` banner), `ai_error_events`, full feature metering, and `/ai/usage` aggregation.

3. **`ADM13-GAP-03` (P2 — Gemini model default drift across services & misleading "Active Gemini Model" label):**
   - **Evidence:** `superadmin_router.py:107`, `utils/gemini_client.py:61`, `ai_hub_admissions_service.py:252`, and `SuperAdminAiSettings.tsx:276` default to `gemini-2.5-flash-lite`, while `gemini_analytics_service.py:169`, `gemini_scheduler_service.py:164, 527`, and `core/config.py:230` default to `gemini-3.5-flash-lite`. The UI displays the config value as "Active Gemini Model" (`:274-277`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{gemini_analytics_service,gemini_scheduler_service}.py`, `Backend/core/config.py`, `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx`.
   - **Required fix:** Centralize model configuration and display actual per-service models.

4. **`ADM13-GAP-04` (P2 — Unversioned read-only SOUL prompt & embedded 100-row audit table blocking `/system-config`):**
   - **Evidence:** `GET /system-config` returns code constant `SOUL_PROMPT` (`:1798`, `hermes_agent_service.py:63`) with no version hash stored on AI sessions/summaries, and runs `_load_audit_events()` (full `audit_events` stream + Python sort, `:185-201`) on every config read. `SuperAdminAiSettings.tsx:117, 338-379` slices to 100 rows with `key={idx}` and no filter/pagination.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/hermes_agent_service.py`, `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx`.
   - **Required fix:** Record `soul_prompt_version` on AI outputs, split audit logs into `ADM-17`'s paginated endpoint, and link to it from AI Settings.

5. **`ADM13-GAP-05` (P2 — AI Results Monitoring inherits analytics-feed schema, payload & pagination defects):**
   - **Evidence:** `AiResultsMonitoring.tsx` uses `ANALYTICS_COLUMNS` (`spec.ts:91-98`) reading top-level `student_id`/`exam_type`/`percentage`/`priority_topics_count` instead of `overview.*` (`PAR06-GAP-01`); `/analytics` (`superadmin_router.py:1897-1902`) returns full raw report docs, unsorted, without `student_id` filter, `MHT_CET` option, or pager beyond 50 (`ADM04-GAP-02`/`03`/`04`/`06`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/monitoring/{AiResultsMonitoring,spec,useMonitoringFeed,MonitoringShell}.tsx/ts`.
   - **Required fix:** Project `overview.*` summaries, add `student_id`/`MHT_CET`/pagination, and use honest refresh labeling.

6. **`ADM13-GAP-06` (P1 — Flutter AI Configuration & Monitoring missing, dark amber/slate Web styling & missing effectiveness/telemetry tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `SuperAdminAiSettings.tsx:144-379` uses dark `bg-slate-900/60`, `bg-slate-950`, `text-white`, amber buttons (`ADM00-GAP-07`). `test_phase4_superadmin.py:151-173` tests config bounds/persistence and `test_phase5_ai_governance.py` tests mock honesty, but no test verifies config effectiveness, mock-mode admin visibility, or usage aggregation.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/SuperAdminAiSettings.tsx`, `Backend/tests/`.
   - **Required fix:** Implement Step 6 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Prompt versioning & safe rollout:** If SOUL prompt editing is desired later, store versioned prompts (`prompt_versions/{version}`) with draft → staging canary → publish → one-click rollback, never direct in-place edits.
- **Budget alerts:** Add a monthly Gemini token/cost budget threshold in AI Monitoring that triggers an admin notification (`PAR-13`/`ADM-15`) at 80% and 100% spend.
- **Per-feature kill switches:** Once config is live (`ADM13-GAP-01`), allow disabling expensive features independently (e.g. `vision_ocr_enabled`, `similar_questions_enabled`) during provider incidents.

---

## Unresolved Questions for Owner

1. **Editable AI parameters:** Should `passes_for_mastery`, `failures_for_concept_wall`, and `gemini_model` (from an allowlist) become editable in SuperAdmin, or remain deployment-controlled while chat caps/mastery %/rate limit/maintenance become live?
2. **Default Gemini model:** Which single default should all services standardize on when `GEMINI_MODEL` is unset — `gemini-2.5-flash-lite` or `gemini-3.5-flash-lite`?
3. **New AI endpoints:** Approve adding `GET /api/superadmin/ai/health` and `GET /api/superadmin/ai/usage` (plus `ai_error_events` collection with 30–90 day TTL)?
