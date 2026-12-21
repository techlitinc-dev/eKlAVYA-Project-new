# ADM-02 — SuperAdmin Dashboard

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-02` |
| **Module Name** | SuperAdmin Dashboard (Platform KPIs, Content Distributions, Active Concept Walls, System Health & Recent Audit Trail) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P1** (**N+1 Firestore fan-out & full-collection scans block the event loop** — `/overview` queries `micro_states/{cid}/topics` per child + `micro_topics/{id}.get()` per locked topic `ADM02-GAP-01`; **Firestore outage renders as real `0` KPIs** — backend returns HTTP `200 status:false` and Web ignores `status === false` `ADM02-GAP-02`; **"Total Revenue" & "Active Premium" disagree with `/payments/report` and ignore `end_date`** `ADM02-GAP-03`) |
| **Dependencies** | `ADM-00` (`00_SUPERADMIN_OVERVIEW.md`), `ADM-01` (`01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md`), `ADM-03` (`03_USER_MANAGEMENT.md` — Concept Wall unlock action), `ADM-08` (`08_SUBSCRIPTION_MONITORING.md`), `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md` — revenue source of truth), `ADM-12` (`12_TEST_AND_QUESTION_MANAGEMENT.md`), `ADM-14` (`14_SYSTEM_ANALYTICS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `STU-14`, `STU-16`, `STU-18` |
| **Current implementation status** | **Backend:** `GET /api/superadmin/overview` (`superadmin_router.py:737-846`), `GET /public-stats` (`:849-881`, public), and `GET /workflow-stats` (`:1931-1970`) aggregate real sources **but** perform full-collection streams + per-child/per-topic N+1 queries (`ADM02-GAP-01`), swallow errors into HTTP `200` zeroed payloads (`ADM02-GAP-02`), compute revenue from active subs only with `// 100` flooring (`ADM02-GAP-03`), probe Gemini via env-var presence only (`ADM02-GAP-04`), and read per-worker in-memory audit logs (`ADM02-GAP-05`) · **Web:** `SuperAdminDashboard.tsx` renders 4 headline + 8 secondary KPI cards, subject/exam bars, Concept Walls, System Health, and Audit Trail — **but treats `status:false` zeroed payloads as real data, never colors `"ok"`/`"configured"` health as healthy, leaves distributions blank when empty, lacks Concept Wall drill-down, always shows `1-Click Demo Seed`, and uses dark `slate-900/950` styling** (`ADM02-GAP-02`/`04`/`06`/`07`) · **Flutter:** **Not implemented** |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:204-243`, `:737-881`, `:1931-1970`), `Backend/services/{cpyqb_ctg_service,rfc_notebook_assignment_service,micro_topic_service}.py`, `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx` (full, 417 lines), `Frontend_Website/src/superadmin/{api.ts,types.ts}` (`:6-57`), `Frontend_Website/src/components/glass/StatusPill.tsx`, `Backend/tests/{test_phase4_superadmin,test_superadmin_security}.py` |

---

## B. Module Purpose

The SuperAdmin Dashboard is the operator's landing control panel after login. It must answer, accurately and quickly:

1. **Growth & monetization:** How many parents and students exist, how many subscriptions are genuinely active right now, and how much revenue has actually been collected?
2. **Content coverage:** How many PYQs, flashcards, NCERT modules, college cutoffs, and syllabus micro-topics are available, and how are PYQs distributed across subjects and exams?
3. **Learning interventions:** Which students currently have active Concept Walls (`wall_locked == true`) that may need review or unlocking?
4. **Operational health:** Are Firestore, Gemini, SSE streaming, and the CBT engine reachable and configured?
5. **Accountability:** What administrative actions most recently occurred across the platform?

**Expected outcome:** An operator opening `/superadmin/dashboard` (Web or Flutter) sees **real, reconciled metrics** matching `/api/superadmin/payments/report` and Firestore, honest error states when a dependency is down (never fake zeros), color-accurate health indicators, and actionable Concept Wall entries — without blocking the FastAPI event loop.

---

## C. Existing Application Analysis

### C.1 Backend Aggregation Logic (`superadmin_router.py:737-881`, `:1931-1970`)

**`GET /api/superadmin/overview` (`get_superadmin_overview`, `:738-846`):**
1. Streams **all** `parents`, `children`, and `subscriptions` docs into Python lists (`:750-752`).
2. Filters `active_subs = [s for s in subs_list if s.get("status") == "active" and s.get("plan_id") != "free"]` (`:753`) — **does not check `end_date > now`**.
3. Streams up to **10,000** `micro_topics` docs to count them (`:755`); on exception silently sets `micro_topics_count = 0` (`:756-757`).
4. **N+1 Concept Wall scan (`:759-780`):** For **each** child, queries `micro_states/{cid}/topics.where("wall_locked", "==", True)`; for **each** locked topic, performs `micro_topics/{ld.id}.get()`. All sequential inside `async def` (blocking the event loop).
5. Computes `total_revenue_inr = sum(int(s.get("amount_paid", 0)) // 100 for s in active_subs)` (`:819`).
6. Counts `custom_tests_generated` from in-memory `_CPYQB_STATE["custom_tests"]` and `homework_assignments` from in-memory `_ECOSYSTEM_STATE["assignments"]` (`:834-835`) — **both reset to `0` on backend restart** and diverge across workers.
7. Counts PYQs/flashcards/NCERT/colleges from in-memory services (`cpyqb.questions`, `eco.cards`, `cpyqb.ncert_modules`, `cpyqb.dataset["colleges"]`, `:829-832`).
8. **Failure path (`:781-807`):** Catches any outer exception, logs a warning, and returns **HTTP `200 OK`** with `"status": false, "error": "telemetry_unavailable"`, **all Firestore KPIs zeroed**, and `_SUPERADMIN_STATE["audit_logs"][:10]`.
9. **Recent audit logs (`:806`, `:845`):** Reads `_SUPERADMIN_STATE["audit_logs"][:10]` (per-worker memory) instead of durable `audit_events` (`ADM00-GAP-03`).

**`_probe_system_health()` (`:204-231`):**
- `fastapi_backend`: hardcoded `"ok"`.
- `firestore_db`: reads `parents/__health_probe__.get()` → `"ok"` or `"degraded"`.
- `storage_backend`: `"cloud_firestore"` if `is_using_real_firestore()` else `"memory_fallback"`.
- `gemini_ai_engine`: `"configured"` if `os.getenv("GOOGLE_API_KEY")` is non-empty else `"not_configured"` — **never calls Gemini** (an invalid/revoked/over-quota key still reports `"configured"`).
- `sse_streaming_hub`, `nta_cbt_engine`: hardcoded `"unknown"`.

**`GET /api/superadmin/public-stats` (`:850-881`, unauthenticated):**
- Streams up to 10,000 `micro_topics` docs + reads in-memory content counts; returns `{ status: true, timestamp, kpis: { total_pyq_questions, total_flashcards, total_ncert_modules, total_colleges_tracked, syllabus_micro_topics } }`.
- **Risk (`ADM02-GAP-01`):** Unauthenticated endpoint performing a 10,000-doc Firestore stream per request → cost/DoS amplifier; on failure returns `200 { status: false, kpis: null }`.

**`GET /api/superadmin/workflow-stats` (`:1932-1970`):**
- Streams all `diagnostic_tests` to count by `status` (`:1939-1941`) and all `test_submissions` to count `submission_time >= now - 24h` (`:1948-1959`).
- Swallows query exceptions (`:1942-1943`, `:1960-1961`) and still returns **`200 { status: true, tests_by_status: {}, submissions_24h: 0, pipeline_lag_seconds: null }`** (`pipeline_lag_seconds` is honestly `null` because latency is not instrumented).
- **Unused by Web:** No caller in `superadmin/api.ts` or any page (`ADM00-GAP-05`).

### C.2 Web Dashboard (`SuperAdminDashboard.tsx`)

- **Fetch (`:33-49`):** Calls `getOverview()` (`api.ts:64-67`), which returns `res.data` without checking `res.data.status`. On HTTP error, shows `ErrorState` with Retry.
  - **Confirmed bug (`ADM02-GAP-02`):** When the backend returns `200 { status: false, error: "telemetry_unavailable", kpis: { total_parents: 0, ... } }`, the Web UI **renders `0` accounts, `0` premium, `₹0` revenue** as if the database were empty.
- **Header actions (`:102-136`):** **"1-Click Demo Seed"** (`POST /api/superadmin/demo-session`, always visible — `ADM00-GAP-06`/`ADM01-GAP-06`) and **Refresh** (`fetchOverview`).
- **Headline KPIs (`:145-202`):**
  - `Total Accounts` = `(total_parents ?? 0) + (total_students ?? 0)` (subtitle `{parents} parents • {students} students`).
  - `Active Premium` = `active_premium_subscriptions`.
  - `Total Revenue` = `₹{(total_revenue_inr ?? 0).toLocaleString('en-IN')}`.
  - `Content Pool` = `total_pyq_questions + total_flashcards` (subtitle `{pyqs} PYQs • {Cards} Cards`).
- **Secondary Telemetry (`:204-274`):** 8 cards — NCERT Modules, Colleges Tracked, Syllabus Topics, Concept Walls, Custom Tests, Assignments, Total Parents (duplicate of headline subtitle), Total Students (duplicate).
- **Distribution Bars (`:276-323`):**
  - Width normalized to **max** bucket (`Math.round((count / maxSubjectCount) * 100)`), label shows raw `{count} Qs`.
  - **No empty state:** If `pyq_by_subject` / `pyq_by_exam` is `{}`, the card renders an empty box under its heading.
- **Active Concept Walls (`:325-350`):** Grid of cards (`student_name`, `LOCKED` pill, `topic_name`, `ID: {child_id}`), `key={idx}`; empty text *"No active Concept Walls"*. **No click handler / link** to `ADM-03` user detail or `unlock_concept_wall`.
- **System Health (`:352-373`):**
  - **Confirmed bug (`ADM02-GAP-04`):** Pill status checks `status.includes('healthy') || status.includes('connected') || status.includes('operational') ? 'COMPLETED' : 'INFO'` (`:367`). Backend emits `"ok"`, `"configured"`, `"cloud_firestore"` — **none match**, so healthy subsystems always render neutral `INFO`.
  - `types.ts:33-39` `SystemHealth` omits `storage_backend`; `OverviewResponse` omits `error?: string`; `AuditLogEntry` omits `outcome?: string`.
- **Recent Server Audit Trail (`:375-412`):** 4-column table (`Timestamp` via `toLocaleString()`, `Actor`, `Action`, `Detail`), `key={idx}`, empty text *"No recent audit entries"*. Shows only current-worker memory entries (`ADM02-GAP-05`).
- **Styling:** Dark `bg-slate-900/60`, `bg-slate-900/40`, `bg-slate-950/60`, `text-white`, `border-slate-800` throughout (`ADM00-GAP-07`).

### C.3 Flutter Dashboard

**Not implemented.** No `features/superadmin/`, no admin session role (`ADM00-GAP-01`, `ADM01-GAP-04`), and no dashboard route exists in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Headline KPIs | Total accounts (parents + students), active Premium count, collected revenue, content pool | Open Dashboard / Refresh | Real Firestore counts; revenue equals completed payments (`ADM-09`); active Premium checks `end_date > now` | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/overview` (+ `/payments/report` for revenue parity) | SuperAdmin JWT | Revenue excludes expired/historical & floors paise; active ignores `end_date` (`ADM02-GAP-03`); outage renders zeros (`ADM02-GAP-02`) |
| Secondary Domain Telemetry | NCERT, colleges, micro-topics, Concept Walls, custom tests, assignments, parents, students | View grid | Real durable counts; error indicator if a source fails | Web: Partially implemented (P1) · Flutter: Not implemented | Same + durable custom-test/assignment store | SuperAdmin JWT | Custom tests & assignments read worker memory (reset on restart `ADM00-GAP-03`); `micro_topics` error silently `0` (`ADM02-GAP-02`); full scans (`ADM02-GAP-01`) |
| PYQ Distributions | Subject & exam breakdown of PYQ bank | View bars | Count + % of total, empty state when 0 questions | Web: Partially implemented (P2) · Flutter: Not implemented | In-memory `cpyqb.questions` | SuperAdmin JWT | Normalized to max not total; no empty state (`ADM02-GAP-06`) |
| Active Concept Walls | Students with `wall_locked == true` micro-topics | Review wall → open student / unlock | Paginated/aggregated query; tap card → `ADM-03` student detail / `unlock_concept_wall` | Web: Partially implemented (P1) · Flutter: Not implemented | `micro_states` collection-group query + `micro_topics` batch get | SuperAdmin JWT | N+1 queries per child & topic (`ADM02-GAP-01`); unbounded list; no drill-down (`ADM02-GAP-06`) |
| System Health | FastAPI, Firestore, storage, Gemini, SSE, CBT status | View pills / Refresh | Accurate green/amber/gray pills matching real probe states | Web: Partially implemented (P2) · Flutter: Not implemented | `_probe_system_health` | SuperAdmin JWT | Pill matcher never matches `"ok"` (`ADM02-GAP-04`); Gemini checks env only; SSE/CBT hardcoded `"unknown"` |
| Recent Audit Trail | Last 10 admin actions across all workers | View table → open full audit (`ADM-17`) | Durable newest-first `audit_events` with actor, action, outcome, detail | Web: Partially implemented (P2) · Flutter: Not implemented | `audit_events` ordered query | SuperAdmin JWT | Reads per-worker memory (`ADM02-GAP-05`); `outcome` not typed/displayed |
| Pipeline Workflow Stats | Tests by status & submissions in last 24h | (Proposed Dashboard widget) | Real counts or explicit error; `pipeline_lag_seconds: null` until instrumented | **Backend-only** (unused by Web) · Flutter: Not implemented | `GET /api/superadmin/workflow-stats` | SuperAdmin JWT | Full-collection scans; swallows errors into `200 status:true` zeros (`ADM02-GAP-01/02`) |

---

## E. Screen-by-Screen Documentation

### E.1 `SuperAdminDashboardPage` (Web `/superadmin/dashboard` · Flutter `/superadmin/dashboard`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `SuperAdminDashboardPage` (Web `SuperAdminDashboard.tsx`; new Flutter `features/superadmin/presentation/pages/super_admin_dashboard_page.dart`) |
| **2. Screen purpose** | Provide a truthful, fast operational snapshot of users, revenue, content, learning interventions, subsystem health, and admin audit activity |
| **3. Entry point** | Post-login default (`/superadmin` index redirects to `/superadmin/dashboard`, `App.tsx:355`); sidebar/tab `Dashboard` |
| **4. Navigation destination** | `Total Accounts` / Concept Wall card → `/superadmin/users` (`?child_id=` / `?wall_locked=true`); `Active Premium` / `Total Revenue` → `/superadmin/subscriptions`; `Content Pool` / distribution bars → `/superadmin/questions`; `Recent Audit Trail` → Audit Log view (`ADM-17`); health degraded → `ADM-13`/`ADM-16` |
| **5. UI layout** | Light Lavender `GlassBackground`. Header row (`System Governance Overview` + env badge + `Refresh`; **no** Demo Seed outside explicit dev flag). Row 1: 4 KPI `GlassCard`s (`Total Accounts`, `Active Premium`, `Total Revenue`, `Content Pool`). Row 2: 6 distinct secondary tiles (remove duplicate Parents/Students tiles or replace with `Tests (24h)` & `Submissions (24h)` from `/workflow-stats`). Row 3: 2 distribution cards (Subject, Exam) with % of total + empty states. Row 4: `Active Concept Walls` (paginated top 6 + `View all`). Row 5: `System Health` status chips. Row 6: `Recent Server Audit Trail` table/cards |
| **6. Header and app bar** | Title `System Governance Overview`, subtitle *"Real-time platform metrics, telemetry health, and audit trail"*, last-updated timestamp (`timestamp` from response, IST), `Refresh` icon button |
| **7. Buttons and actions** | `Refresh` (spinner while fetching; pull-to-refresh on Flutter); KPI card tap → deep link; Concept Wall card tap → student detail / `Unlock Concept Wall` confirm dialog (`POST /api/superadmin/users/action` `{ action: "unlock_concept_wall", target_id }`, `ADM-03`); `Retry` on error |
| **8. Forms and input fields** | None on initial view (read-only telemetry); optional date-range selector for revenue (today / 7d / 30d / all-time) once backend supports it |
| **9. Validation rules** | **Critical:** If `response.status == false` or `response.error != null`, **do not render zeroed KPIs as real** — render a degraded/error banner with `telemetry_unavailable` and Retry (`ADM02-GAP-02`). Format INR from exact paise (`ADM-09`), not floored active-sub sums |
| **10. Loading state** | Initial load: skeleton grid (4 headline + 8 secondary + chart + table placeholders — already present on Web `:51-67`; replicate in Flutter with `SkeletonLoader`). Refresh: keep existing data visible with linear progress indicator |
| **11. Empty state** | Genuine zero counts (new platform) show `0` with neutral subtitle; empty distributions show *"No PYQ questions in the bank yet"* + `Add Question` CTA; empty walls show *"No active Concept Walls"*; empty audit shows *"No admin actions recorded yet"* |
| **12. Error state** | Full-page `ErrorState` on network/401/403/500; **partial/degraded banner** when `status == false` (`"Telemetry unavailable — Firestore could not be reached. Counts below may be incomplete."`) so zeros are never mistaken for real data (`ADM02-GAP-02`); `401` → clear admin session → `/superadmin/login` |
| **13. Success state** | All cards populated from real response; health pills colored `success` for `ok`/`configured`/`cloud_firestore`, `warning` for `degraded`/`memory_fallback`/`not_configured`, `neutral` for `unknown` (`ADM02-GAP-04`) |
| **14. Responsive behaviour** | `360×800` phone: 2-column compact KPI grid (or 1-column list), stacked distribution/health/audit cards, audit table → stacked tiles; `≥1024dp` tablet/desktop: 4-column KPI row, 2-column charts, full table |
| **15. Accessibility requirements** | KPI values announced with labels (*"Total revenue, ₹12,490"*); progress bars expose `Semantics(value: ..., label: ...)`; health not conveyed by color alone (icon + text); `Refresh` has tooltip |
| **16. API calls triggered** | `GET /api/superadmin/overview` (primary); optionally `GET /api/superadmin/payments/report?limit=1` (reconciled all-time revenue until `/overview` is fixed) and `GET /api/superadmin/workflow-stats` (pipeline card); `POST /api/superadmin/users/action` (`unlock_concept_wall`) |
| **17. Data displayed** | `kpis` (12 fields), `distributions.pyq_by_subject` / `pyq_by_exam`, `active_concept_walls[]` (`child_id`, `student_name`, `micro_topic_id`, `topic_name`), `system_health` (6 keys), `recent_audit_logs[]` (`timestamp`, `actor`, `action`, `detail`, `outcome`) |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); `/public-stats` is public but must not be used as a substitute for admin KPIs |

### E.2 Target Dashboard Aggregation & Rendering Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as SuperAdminDashboardPage
    participant API as FastAPI /api/superadmin
    participant FS as Firestore (aggregate / collectionGroup)
    participant SVC as Content & Health Probes

    A->>UI: Open /superadmin/dashboard (or pull-to-refresh)
    UI->>UI: Show skeletons (initial) or keep stale data + progress bar (refresh)
    par Parallel requests
        UI->>API: GET /overview (SuperAdmin JWT)
        UI->>API: GET /payments/report?limit=1 (reconciled revenue until fixed)
        UI->>API: GET /workflow-stats
    end

    API->>FS: count() aggregation: parents, children, active subs (end_date > now)
    Note over API,FS: [FIX ADM02-GAP-01] Use Firestore count()/collectionGroup<br/>instead of streaming all docs + per-child N+1
    API->>FS: collectionGroup("topics").where("wall_locked","==",true).limit(20)<br/>+ batched micro_topics reads
    API->>SVC: Batched content counts + real/cached health probes
    API->>FS: audit_events.order_by("timestamp", DESC).limit(10)
    Note over API,FS: [FIX ADM02-GAP-05] Durable audit events, not worker memory
    API-->>UI: 200 { status: true, kpis, distributions, ... }

    alt status == false or HTTP error
        UI->>UI: Show degraded/error banner + Retry — NEVER render zeros as real [FIX ADM02-GAP-02]
    else Healthy payload
        UI->>UI: Render KPIs (reconciled ₹ revenue), % distributions, Concept Walls (tap → unlock),<br/>mapped health pills (ok → green), durable audit rows [FIX ADM02-GAP-03/04/06]
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error / Degraded Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/overview` | **SuperAdmin JWT** | — | `200` → `{ status: true, timestamp, kpis, distributions, active_concept_walls, system_health, recent_audit_logs }` | **Currently `200` with `status: false, error: "telemetry_unavailable"` + zeroed KPIs on Firestore error** (`:785-807`); `401`, `403` | `SuperAdminDashboardPage` | **Must check `status`/`error`** — show degraded banner + Retry, never display zeros as real (`ADM02-GAP-02`) |
| `GET` | `/api/superadmin/payments/report` | **SuperAdmin JWT** | `?limit=1&offset=0` (1–100) | `200` → `{ status: true, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions, limit, offset }` | `401`, `403`, `500` | Reconciled revenue cross-check (`ADM-09`) | Show revenue error independently if unavailable |
| `GET` | `/api/superadmin/workflow-stats` | **SuperAdmin JWT** | — | `200` → `{ status: true, tests_by_status: Record<string,int>, submissions_24h: int, pipeline_lag_seconds: null }` | Currently swallows Firestore errors → `200 { status: true, tests_by_status: {}, submissions_24h: 0 }` (`:1942-1961`); `401`, `403` | Pipeline telemetry card (proposed on Dashboard) | Treat empty-with-error cautiously until backend propagates failure (`ADM02-GAP-02`) |
| `GET` | `/api/superadmin/public-stats` | **Public** | — | `200` → `{ status: true, timestamp, kpis: { total_pyq_questions, total_flashcards, total_ncert_modules, total_colleges_tracked, syllabus_micro_topics } }` | `200 { status: false, kpis: null }` on error | Landing page (not admin shell) | Never use for admin revenue/user counts |
| `POST` | `/api/superadmin/users/action` | **SuperAdmin JWT** | `{ action: "unlock_concept_wall", target_id: "<child_id>", value?: "<micro_topic_id>" }` (exact `value` contract in `ADM-03`) | `200` → action result + `_log_audit` | `400` unsupported action, `401`, `403`, `404` | Concept Wall card quick action | Confirm dialog; refresh overview on success |

### Actual JSON Schemas (Verified from `superadmin_router.py:821-846` & `types.ts`)

**`GET /api/superadmin/overview` → `200 OK` (healthy shape):**
```json
{
  "status": true,
  "timestamp": "2026-12-16T09:30:00+00:00",
  "kpis": {
    "total_parents": 42,
    "total_students": 57,
    "active_premium_subscriptions": 11,
    "total_revenue_inr": 8991,
    "total_pyq_questions": 1840,
    "total_flashcards": 240,
    "total_ncert_modules": 96,
    "total_colleges_tracked": 38,
    "syllabus_micro_topics": 612,
    "custom_tests_generated": 14,
    "homework_assignments": 3,
    "active_concept_walls": 2
  },
  "distributions": {
    "pyq_by_subject": { "Physics": 640, "Chemistry": 580, "Mathematics": 620 },
    "pyq_by_exam": { "JEE Main": 1100, "JEE Advanced": 440, "NEET-UG": 300 }
  },
  "active_concept_walls": [
    {
      "child_id": "child_abc123",
      "student_name": "Aarav Sharma",
      "micro_topic_id": "mt_9f2c1ab8",
      "topic_name": "Rotational Dynamics"
    }
  ],
  "system_health": {
    "fastapi_backend": "ok",
    "storage_backend": "cloud_firestore",
    "firestore_db": "ok",
    "gemini_ai_engine": "configured",
    "sse_streaming_hub": "unknown",
    "nta_cbt_engine": "unknown"
  },
  "recent_audit_logs": [
    {
      "id": "aud_1a2b3c4d",
      "timestamp": "2026-12-16T09:15:00+00:00",
      "actor": "admin@eklavya.ai",
      "action": "UPDATE_PLAN",
      "detail": "Updated plan premium_monthly: {'price': 99900}",
      "outcome": "success"
    }
  ]
}
```

**Degraded shape — currently returned as HTTP `200 OK` (`superadmin_router.py:785-807`):**
```json
{
  "status": false,
  "error": "telemetry_unavailable",
  "timestamp": "2026-12-16T09:30:00+00:00",
  "kpis": {
    "total_parents": 0,
    "total_students": 0,
    "active_premium_subscriptions": 0,
    "total_revenue_inr": 0,
    "total_pyq_questions": 1840,
    "total_flashcards": 240,
    "total_ncert_modules": 96,
    "total_colleges_tracked": 38,
    "syllabus_micro_topics": 0,
    "custom_tests_generated": 0,
    "homework_assignments": 0,
    "active_concept_walls": 0
  },
  "distributions": { "pyq_by_subject": {}, "pyq_by_exam": {} },
  "active_concept_walls": [],
  "system_health": { "fastapi_backend": "ok", "storage_backend": "memory_fallback", "firestore_db": "degraded", "gemini_ai_engine": "configured", "sse_streaming_hub": "unknown", "nta_cbt_engine": "unknown" },
  "recent_audit_logs": []
}
```
*(Target fix: return HTTP `503` for total telemetry loss, or keep `200` with explicit per-section `errors: { "firestore": "unavailable" }` and `kpis: null` for unavailable fields so clients never confuse failure with `0`.)*

---

## G. Database Documentation

| Collection / Store | Fields Read by Dashboard | Current Access Pattern | Target / Required Indexes & Cost Controls |
|---|---|---|---|
| `parents` | All fields (only count needed) | `.stream()` full collection (`:750`) | Use Firestore `count()` aggregation query (`db.collection("parents").count()`) — O(1) read billing & memory |
| `children` | `child_id`, `name` (for walls) + count | `.stream()` full collection (`:751`) | `count()` for KPI; fetch child names only for returned wall entries (batch `get_all`) |
| `subscriptions` | `status`, `plan_id`, `amount_paid` (+ **`end_date`** for true active check) | `.stream()` full collection (`:752`) | Query `where("status","==","active").where("end_date",">",now)` with composite index `(status ASC, end_date ASC)`; compute all-time revenue from `transactions.where("status","==","completed")` (or maintained rollup doc) (`ADM02-GAP-03`) |
| `micro_topics` | `name` (for wall labels) + count | `.limit(10000).stream()` for count (`:755`); `.document(id).get()` per locked topic (`:771`) | `count()` aggregation; batch `db.get_all(refs)` for wall topic names |
| `micro_states/{cid}/topics` | `wall_locked` | Subcollection query **per child** (`:763-769`) | Use **collection-group query** `db.collection_group("topics").where("wall_locked","==",True).limit(20)` with single-field collection-group index on `wall_locked` (`ADM02-GAP-01`) |
| `transactions` | `status`, `amount` (source of truth for revenue in `/payments/report`) | Full stream in `/payments/report` (`:1222`) | Maintain `platform_metrics/revenue` rollup updated transactionally on verify/webhook, or paginated `status + created_at` index |
| `audit_events` | `timestamp`, `actor`, `action`, `detail`, `outcome` | **Ignored by `/overview`** (reads worker memory `:806, :845`); full stream in `/system-config` | Query `order_by("timestamp", DESCENDING).limit(10)` + single-field descending index on `timestamp` (`ADM02-GAP-05`, `ADM-17`) |
| `_CPYQB_STATE`, `_ECOSYSTEM_STATE` (memory) | `custom_tests`, `assignments` counts | In-process dicts (`:834-835`) | Persist custom tests & assignments to Firestore (`ADM00-GAP-03`, `ADM-12`) |
| Local JSON `pyq_and_colleges.json` | PYQ subject/exam counts, flashcard/NCERT/college counts | In-memory dataset singletons (`:815-832`) | Move CMS source of truth to Firestore (`ADM00-GAP-03`, `ADM-12`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/overview_dtos.dart`):**
   - `SuperAdminOverviewDto` (`status`, `timestamp`, `error`, `kpis`, `distributions`, `activeConceptWalls`, `systemHealth`, `recentAuditLogs`).
   - `SystemHealthDto` with all **6** keys (`fastapiBackend`, `storageBackend`, `firestoreDb`, `geminiAiEngine`, `sseStreamingHub`, `ntaCbtEngine`) — do not copy the incomplete Web `SystemHealth` interface (`types.ts:33-39`).
   - `AuditLogEntryDto` including `id` and `outcome`.
   - `PaymentsReportSummaryDto` (`totalCollectedInr`, `totalPendingInr`, `statusCounts`) if used for reconciled revenue until backend `/overview` revenue is fixed.
2. **Repository & Controllers:**
   - `SuperAdminRepository.getOverview()`, `getWorkflowStats()`, `getPaymentsReport({limit: 1})`, `executeUserAction(...)`.
   - `SuperAdminDashboardController` (`StateNotifier` / `AsyncNotifier`, autoDispose):
     - Fires `/overview`, `/payments/report?limit=1`, and `/workflow-stats` concurrently with **independent** error capture so a workflow-stats failure doesn't blank KPIs.
     - **Explicitly checks `overview.status == false || overview.error != null`** and sets `isTelemetryDegraded = true` instead of exposing zeroed KPIs as valid (`ADM02-GAP-02`).
     - Maps health strings (`ok`, `configured`, `cloud_firestore` → `healthy`; `degraded`, `memory_fallback`, `not_configured` → `warning`; `unknown` → `neutral`) (`ADM02-GAP-04`).
     - `unlockConceptWall(childId, microTopicId)` with confirm dialog → calls `/users/action` → refreshes overview.
3. **UI (`super_admin_dashboard_page.dart` + widgets):**
   - `GlassCard` KPI tiles, `LinearProgressIndicator` distribution bars (showing `% of total` + raw count, with empty state), `ConceptWallCard` (tap → student detail / unlock), `HealthStatusChip` (icon + label), responsive audit table (`≥768dp`) / card list (`<768dp`).
   - **No Demo Seed button** in Flutter release builds (`ADM00-GAP-06`).
4. **Backend coordination (Wave 0 / `ADM-21`, requires owner approval):**
   - Replace full streams + per-child N+1 in `/overview` with `count()` aggregations, a `collection_group("topics")` `wall_locked` query, and `get_all` topic name batching (`ADM02-GAP-01`).
   - Fix revenue & active-Premium queries (`end_date > now`, exact paise / reconciled `transactions`) (`ADM02-GAP-03`).
   - Return `503` or explicit per-section `errors` on Firestore failure (`ADM02-GAP-02`); read `audit_events` newest-first (`ADM02-GAP-05`); align health strings (`"healthy"`/`"degraded"`/`"not_configured"`/`"unknown"`) and add real Gemini/SSE probes (`ADM02-GAP-04`).
5. **Web fixes (`SuperAdminDashboard.tsx`, `types.ts`, `api.ts`):**
   - Check `res.status === false` and render `ErrorState`/degraded banner (`ADM02-GAP-02`).
   - Fix health pill mapping (`ok`/`configured`/`cloud_firestore` → `COMPLETED`/success, `degraded`/`not_configured`/`memory_fallback` → warning) (`ADM02-GAP-04`).
   - Update `types.ts` (`storage_backend`, `error?`, `outcome?`), add distribution empty states, link Concept Wall cards to `/superadmin/users?child_id=...`, replace `key={idx}` with stable IDs, gate Demo Seed, and apply Light Lavender tokens (`ADM02-GAP-06/07`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Optimize `/overview` & `/workflow-stats` queries (`ADM02-GAP-01`):** Use Firestore `count()` aggregations for parents/children/micro_topics/subs, `collection_group("topics").where("wall_locked","==",true).limit(20)` + `get_all` for topic names, and `where("submission_time",">=",cutoff)` for 24h submissions; add required indexes to `firestore.indexes.json` | O(1) count reads instead of full-collection + N+1 streams; non-blocking event loop | `ADM-00` approved; test Firestore index deployment |
| **2** | **Fix revenue & active-Premium accuracy (`ADM02-GAP-03`):** Filter active subs by `status=="active"` AND `end_date > now`; compute `total_revenue_inr` from completed `transactions` (or reconciled rollup) in exact paise so Dashboard matches `/payments/report` | Dashboard revenue & active count match `ADM-08`/`ADM-09` | Step 1; `ADM-09` contract |
| **3** | **Fix outage honesty & audit source (`ADM02-GAP-02`, `ADM02-GAP-05`):** Return `503` (or explicit `errors` + `null` KPIs) on Firestore failure; stop swallowing `micro_topics`/`workflow-stats` errors into `200 status:true`; read `recent_audit_logs` from `audit_events.order_by("timestamp", DESC).limit(10)` | Outages never masquerade as `0` accounts/₹0 revenue; audit trail survives restarts & spans workers | Step 1 |
| **4** | **Fix Web Dashboard (`ADM02-GAP-02`/`04`/`06`/`07`):** Handle `status:false`, fix health pill mapping & `types.ts`, add distribution empty states & % labels, link Concept Walls to user detail/unlock, stable keys, gate Demo Seed, Light Lavender re-theme | Web Dashboard is truthful, actionable, and Light Lavender | Steps 1–3 |
| **5** | **Build Flutter `SuperAdminDashboardPage`:** Add DTOs, repository methods, fault-isolated controller, responsive Light Lavender UI, Concept Wall unlock dialog, and unit/widget tests | Full SuperAdmin Dashboard on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Query count / N+1 regression | Backend integration + fake Firestore call counter | Seed 50 children with 0–3 locked topics each → `GET /api/superadmin/overview` | **Zero** per-child `micro_states` queries and zero per-topic `get()` calls; uses `count()` + `collection_group` + batch get (`ADM02-GAP-01`) |
| 24h submissions filter | Backend integration | Seed 100 old `test_submissions` + 3 within 24h → `GET /workflow-stats` | Query filters server-side; `submissions_24h == 3` without streaming old docs (`ADM02-GAP-01`) |
| Firestore outage honesty | Backend + Web DOM + Flutter widget | Force Firestore `.get()`/`.stream()` to raise → load Dashboard | Backend returns `503` (or explicit error + `null` KPIs); Web & Flutter show **error/degraded state**, never `0 Accounts / ₹0 Revenue` (`ADM02-GAP-02`) |
| Revenue parity & paise precision | Backend integration | Seed: 1 active sub (₹999.00), 1 expired sub (paid ₹999.00), 1 completed `transaction` with `amount=84919` paise | `total_revenue_inr` matches `/payments/report.total_collected_inr` (₹2,847.19 / `284719` paise); expired sub not counted in `active_premium_subscriptions` (`ADM02-GAP-03`) |
| Health pill mapping | Web DOM + Flutter widget | Feed `system_health` with `"ok"`, `"configured"`, `"cloud_firestore"`, `"degraded"`, `"not_configured"`, `"unknown"` | `"ok"`/`"configured"`/`"cloud_firestore"` render green/success; `"degraded"`/`"not_configured"` amber; `"unknown"` neutral; `storage_backend` displayed (`ADM02-GAP-04`) |
| Durable cross-worker audit trail | Backend integration | Write 3 `audit_events` docs directly (simulating another worker) → `GET /overview` | `recent_audit_logs` returns all 3 newest-first (not just current worker's startup entry) (`ADM02-GAP-05`) |
| Concept Wall drill-down & unlock | Flutter + Web widget | Tap Concept Wall card → confirm `Unlock` | Navigates to correct `child_id`; `POST /users/action` called with admin JWT; wall disappears after refresh (`ADM02-GAP-06`) |
| Empty distributions & RBAC | Widget + backend RBAC | Empty PYQ dataset; Parent/Student JWT calls `/overview` & `/workflow-stats` | Empty-state copy + CTA shown (no blank card); Parent/Student → `403` |
| Responsive & Light Lavender | Golden + device check | `360×800`, `1024×768`, `1440×900` | No overflow; frosted white cards on `#F8F5FF`; zero `bg-slate-900` cards (`ADM02-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM02-GAP-01` (P1 — N+1 Firestore fan-out and full-collection scans block the event loop and inflate read costs):**
   - **Evidence:** `superadmin_router.py:750-780` streams all `parents`, `children`, `subscriptions`, and up to 10,000 `micro_topics`, then runs `micro_states/{cid}/topics.where("wall_locked","==",True)` **per child** and `micro_topics/{id}.get()` **per locked topic** sequentially inside `async def`. `/public-stats` (`:863`, unauthenticated) also streams 10,000 `micro_topics`; `/workflow-stats` (`:1939, 1948`) streams all `diagnostic_tests` and all `test_submissions` with no date filter in the query.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `firestore.indexes.json`.
   - **Required fix:** Use `count()` aggregations, a `collection_group("topics")` `wall_locked` query with `limit`, batched `get_all`, and query-level timestamp filters.

2. **`ADM02-GAP-02` (P1 — Firestore outages are returned as HTTP `200` zeroed KPIs and rendered by Web as real zeros):**
   - **Evidence:** `superadmin_router.py:781-807` catches outer exceptions and returns `200 { status: false, error: "telemetry_unavailable", kpis: { total_parents: 0, ... } }`; `micro_topics` errors silently become `0` (`:756-757`, `:862-865`); `/workflow-stats` swallows errors and still returns `200 { status: true, tests_by_status: {}, submissions_24h: 0 }` (`:1942-1961`). Web `getOverview()` (`api.ts:64-67`) and `SuperAdminDashboard.tsx:37-38, 151-179` never inspect `status`, displaying `0` accounts and `₹0` revenue during an outage.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/{api.ts,types.ts,pages/SuperAdminDashboard.tsx}`, Flutter dashboard controller.
   - **Required fix:** Propagate `503` or explicit per-section errors + `null` KPIs, and check `status === false` on every client.

3. **`ADM02-GAP-03` (P1 — "Total Revenue" and "Active Premium" KPIs are inaccurate and disagree with Payments Report):**
   - **Evidence:** `superadmin_router.py:753, 819` counts `active_subs` by `status == "active" and plan_id != "free"` **without checking `end_date > now`**, and computes `total_revenue_inr = sum(int(s.get("amount_paid", 0)) // 100 for s in active_subs)` — excluding expired/cancelled/replaced subscriptions' historical payments (unlike `/payments/report`, which sums `transactions` with `status == "completed"` at `:1230-1232`) and flooring paise.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`.
   - **Required fix:** Enforce `end_date > now` for active counts and source all-time revenue from completed `transactions` (or a transactional rollup) with exact paise precision.

4. **`ADM02-GAP-04` (P2 — System Health pills never show healthy, Gemini probe checks env only, and TS types omit fields):**
   - **Evidence:** `SuperAdminDashboard.tsx:367` checks `status.includes('healthy' | 'connected' | 'operational')`, but `_probe_system_health` (`superadmin_router.py:204-231`) returns `"ok"`, `"configured"`, `"cloud_firestore"`, `"degraded"`, `"not_configured"`, `"unknown"` — so healthy services always render `INFO`. `gemini_ai_engine` only checks `bool(GOOGLE_API_KEY)`; `sse_streaming_hub` and `nta_cbt_engine` are hardcoded `"unknown"`. `types.ts:33-39` omits `storage_backend`; `OverviewResponse` omits `error`; `AuditLogEntry` omits `outcome`.
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`, `Frontend_Website/src/superadmin/types.ts`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Map actual backend status strings to pill variants, complete TS/Dart models, and add cached real probes (or label `"configured (unverified)"` honestly).

5. **`ADM02-GAP-05` (P2 — Dashboard Recent Server Audit Trail reads per-worker in-memory logs instead of durable `audit_events`):**
   - **Evidence:** `superadmin_router.py:806, 845` returns `_SUPERADMIN_STATE["audit_logs"][:10]` (initialized with a single `SYSTEM_STARTUP` entry at `:109-117` on each worker boot), ignoring the durable `_load_audit_events()` (`:185-201`) used by `/system-config`.
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Query `audit_events.order_by("timestamp", DESCENDING).limit(10)` with an index.

6. **`ADM02-GAP-06` (P2 — Concept Walls lack drill-down & pagination; distribution bars lack empty states; Demo Seed always visible):**
   - **Evidence:** `superadmin_router.py:759-780, 842` returns an unbounded wall list; `SuperAdminDashboard.tsx:331-349` renders non-clickable cards with `key={idx}` and no link to `/superadmin/users` or `unlock_concept_wall`. Distribution cards (`:280-322`) render blank boxes when counts are empty and normalize to max without showing % of total. `1-Click Demo Seed` (`:103-127`) is always rendered (`ADM00-GAP-06`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Add drill-down/unlock actions, bounded wall results, empty states, stable keys, and dev-only Demo Seed gating.

7. **`ADM02-GAP-07` (P1 — Flutter SuperAdmin Dashboard missing; dark Web styling & missing accuracy/outage tests):**
   - **Evidence:** No Flutter admin module exists (`ADM00-GAP-01`). Web Dashboard uses `bg-slate-900/60`, `bg-slate-900/40`, `bg-slate-950/60`, `text-white` (`SuperAdminDashboard.tsx:97-412`). Existing backend/Web tests do not assert revenue parity with `/payments/report`, outage non-zero honesty, health pill mapping, or N+1 query bounds (`ADM00-GAP-08`).
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`, `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Cross-Module Dependencies (Tracked Elsewhere)

- `ADM00-GAP-01` / `ADM01-GAP-04`: Flutter admin session role & router guard required before building the Flutter Dashboard.
- `ADM00-GAP-03`: In-memory `_CPYQB_STATE`/`_ECOSYSTEM_STATE` custom-test & assignment counts reset on restart.
- `STU18-GAP-04`: Cancelled subscriptions keep `status="active"` with `cancel_at_period_end=true` — active-count query must account for `end_date` and `cancel_at_period_end`.
- `ADM-09`: `/payments/report` is the financial source of truth until `/overview` revenue is reconciled.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Pre-aggregated metrics rollup:** For large deployments, maintain `platform_metrics/daily_{yyyy_mm_dd}` (counters for signups, submissions, revenue, active subs) via Firestore triggers/scheduled jobs so the Dashboard reads 1–7 small docs instead of scanning collections.
- **Remove duplicate secondary tiles:** Replace the redundant `Total Parents` and `Total Students` secondary cards (`SuperAdminDashboard.tsx:258-272`) with `Tests by Status` and `Submissions (24h)` from `/workflow-stats`.
- **Cached Gemini health probe:** Run a lightweight Gemini probe at most once every 5 minutes (background task) and display `healthy` / `degraded (quota/auth)` / `not_configured` with `last_checked_at`, rather than probing on every Dashboard load or trusting env presence.

---

## Unresolved Questions for Owner

1. **Revenue definition on Dashboard:** Should `Total Revenue` show **all-time gross completed payments**, **net of refunds**, or **last 30 days** (with a range selector)?
2. **Telemetry failure contract:** Do you prefer `/overview` to return **HTTP `503`** on Firestore failure, or **HTTP `200` with `errors` + `null` KPIs** for partial degradation?
3. **Gemini health check:** Approve a cached (e.g. 5-minute) lightweight Gemini API probe so System Health reflects real API reachability instead of env-var presence?
