# ADM-14 — System Analytics

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-14` |
| **Module Name** | System Analytics (Platform Telemetry, Workflow Funnel, Public Counters, Growth & Engagement Reporting) |
| **Persona** | SuperAdmin (`role: "superadmin"`); public landing counters (`/public-stats`) consumed by unauthenticated visitors |
| **Priority** | **P1** (**Public landing "Live Telemetry Bar" displays fabricated hardcoded counts** — `Active Students: 10` always, `17` colleges fallback `ADM14-GAP-01`; **`/workflow-stats` dead on Web & reads dead `test_submissions` collection** `ADM14-GAP-02`; **unbounded full-collection scans & unauthenticated `/public-stats` cost/DoS amplifier** `ADM14-GAP-03`) · **P2** (**no growth/DAU-WAU-MAU/retention/funnel/time-series analytics** `ADM14-GAP-04`; **cross-endpoint metric drift & no dedicated System Analytics view** `ADM14-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-02` (`02_SUPERADMIN_DASHBOARD.md` — `/overview`, health & N+1 `ADM02-GAP-01`–`04`), `ADM-04` (`ADM04-GAP-01` dead `test_submissions`), `ADM-08`, `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md` — revenue parity), `ADM-13`, `ADM-17`, `STU-09`–`STU-16`, `PAR-02`, `PAR-12` |
| **Current implementation status** | **Backend:** `GET /overview` (`superadmin_router.py:737-846`), `GET /public-stats` (`:849-881`), and `GET /workflow-stats` (`:1931-1970`) provide point-in-time counters — **but scan full collections (+ N+1 in `/overview`), `/public-stats` is unauthenticated & uncached, `/workflow-stats` reads dead `test_submissions` and swallows errors into `200` zeros, and no growth/retention/time-series endpoints exist** (`ADM14-GAP-02`–`04`) · **Web:** `SuperAdminDashboard.tsx` renders `/overview`; **landing `LandingAndAuth.tsx:142-162` shows hardcoded `Active Students: 10` & `17` fallback while labeling itself "Live Telemetry Bar"**; **`/workflow-stats` has zero Web callers** (`ADM14-GAP-01`/`02`/`05`/`06`) · **Flutter:** **Not implemented** (`ADM14-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:737-881`, `:1931-1970`), `Backend/routers/diagnostic_test_router.py` (`:1474-1520`), `Frontend_Website/src/pages/LandingAndAuth.tsx` (`:38-45`, `:142-174`), `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`, `Frontend_Website/src/superadmin/pages/monitoring/spec.ts` (`:114-130`), `Backend/tests/test_phase4_superadmin.py` (`:55-98`) |

---

## B. Module Purpose

System Analytics gives SuperAdmins (and the public landing page) **accurate, reconciled, and efficient** platform-level metrics:

1. **Truthful public counters:** Display only real, verified content/platform counts on the landing page — never hardcoded fallbacks presented as "Live Telemetry".
2. **Operational workflow funnel:** Track diagnostic tests by status, real submissions (24h / 7d / 30d), analytics completion, and schedule generation/adherence — with real lag instrumentation or honest `null`.
3. **Growth & engagement trends:** Daily/weekly signups (parents & students), active learners (DAU/WAU/MAU), test completion rate, diagnostic→study-plan conversion, and Concept Wall resolution rate.
4. **Cost-efficient aggregation:** Serve all counters via Firestore `count()`/filtered queries or pre-aggregated rollups — never full-collection streams or N+1 loops, and protect public endpoints with caching + rate limits.

**Expected outcome:** Every number on the landing page, SuperAdmin Dashboard, and System Analytics screen reconciles across endpoints, scales without scanning entire collections, and is explorable as trends on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 Endpoint-by-Endpoint Audit

| Endpoint | Auth | Actual Implementation (Verified) | Confirmed Defects |
|---|---|---|---|
| `GET /api/superadmin/overview` (`superadmin_router.py:737-846`) | SuperAdmin JWT | Streams all `parents`, `children`, `subscriptions`, 10,000 `micro_topics` + per-child `micro_states` & per-topic `get()` (`:750-780`); sums active-sub `amount_paid // 100` (`:819`); in-memory custom tests/assignments/audit logs (`:806, 834-835, 845`) | N+1 & full scans (`ADM02-GAP-01`, `ADM14-GAP-03`); `200 status:false` zeroed KPIs on outage (`ADM02-GAP-02`); revenue/active drift (`ADM02-GAP-03`, `ADM14-GAP-05`); per-worker audit logs (`ADM02-GAP-05`) |
| `GET /api/superadmin/public-stats` (`:849-881`) | **Public (no auth)** | Streams up to 10,000 `micro_topics` (`:863`) + in-memory content counts; returns 5 content KPIs; on error returns `200 { status: false, kpis: null }` | **No auth, no cache, no rate limit** — each unauthenticated hit can read 10,000 Firestore docs (`ADM14-GAP-03`); `micro_topics` error silently `0` (`:864-865`) |
| `GET /api/superadmin/workflow-stats` (`:1931-1970`) | SuperAdmin JWT | Streams all `diagnostic_tests` → `tests_by_status` (`:1939-1941`); streams all `test_submissions` → `submissions_24h` (`:1948-1959`); `pipeline_lag_seconds: None` (`:1969`) | **`test_submissions` has no production writer** (`ADM04-GAP-01`) → `submissions_24h` always `0`; **zero Web callers** (`ADM14-GAP-02`); errors swallowed into `200` zeros (`ADM02-GAP-02`); full scans (`ADM14-GAP-03`) |
| `GET /api/superadmin/payments/report` (`:1213-1260`) | SuperAdmin JWT | Sums `transactions` (`completed` / `pending`) | Disagrees with `/overview` revenue (`ADM09-GAP-01`) |

### C.2 Public Landing "Live Telemetry Bar" Fabrication (`ADM14-GAP-01` — P1)

`Frontend_Website/src/pages/LandingAndAuth.tsx:38-45, 142-162`:
- Fetches `/api/superadmin/public-stats` on mount with `.catch(() => {})` (silent failure).
- Labels the strip **`Live Telemetry Bar from Backend`** (`:142`) and renders 6 tiles:
  1. `Syllabus Micro-Topics` → `kpis?.syllabus_micro_topics ?? '—'`
  2. `Curated LaTeX PYQs` → `kpis?.total_pyq_questions ?? '—'`
  3. `Formula Flashcards` → `kpis?.total_flashcards ?? '—'`
  4. `NCERT Line Modules` → `kpis?.total_ncert_modules ?? '—'`
  5. `IIT/NIT/AIIMS Cutoffs` → **`kpis?.total_colleges_tracked ?? 17`** (`:149`) — hardcoded `17` fallback on error/loading!
  6. `Active Students` → **`kpis?.total_students ?? 10`** (`:150`) — **`/public-stats` never returns `total_students`** (deliberately excluded for privacy, `superadmin_router.py:854-856`), so this tile **always renders `10`** regardless of real student count!
- Also `:171-174` retains dark `text-white` / `text-slate-300` styling (`ADM14-GAP-06`).

### C.3 Dead Workflow Stats & Spec Drift (`ADM14-GAP-02`, `ADM14-GAP-05`)

- `superadmin/api.ts` has **no wrapper** for `/workflow-stats` (or `/public-stats`), and grep across `Frontend_Website/src` finds **no component** fetching `/workflow-stats` — only `monitoring/spec.ts:123-129` lists it in `PROPOSED_SCHEDULES_ENDPOINTS`.
- `spec.ts:128` documents `pipeline_lag_seconds: {...}` (an object), whereas backend returns **`null`** (`superadmin_router.py:1969`).
- `tests_by_status` keys come from raw `diagnostic_tests.status` (`pending`, `completed`, etc.) with no funnel ordering or conversion percentages.

### C.4 Absent Growth, Engagement & Funnel Analytics (`ADM14-GAP-04` — P2)

- Grep across `Backend/routers/` for `dau`, `wau`, `mau`, `retention`, `cohort`, `growth`, `timeseries` returns **0 matches**.
- All system endpoints return **point-in-time totals** — there is no way to answer:
  - How many parents/students signed up per day/week/month? (`parents.created_at`, `children.created_at` exist but are never aggregated.)
  - How many students were active (solved questions, chatted with Hermes, or took a test) today / this week / this month?
  - What % of started diagnostic tests are completed vs abandoned? (`diagnostic_tests.status`)
  - What % of completed diagnostics lead to a generated study schedule, and what % of scheduled days are completed? (`schedules` + `schedule_progress`)
  - How many Concept Walls were triggered vs resolved? (`micro_states` / `audit_events`)

### C.5 Flutter System Analytics

**Not implemented** (`ADM14-GAP-06`). No admin analytics screens or charts exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Public Content Counters | Show real PYQ, flashcard, NCERT, college & syllabus counts on landing page | Visit `/` (unauthenticated) | Real counts from cached `count()` aggregates; honest `—` on error (never hardcoded `10`/`17`) | Web: **Shows fake `10`/`17` (P1)** · Flutter: N/A (public web) | `GET /api/superadmin/public-stats` | Public (cached + rate-limited) | Fake `Active Students: 10` & `17` fallback (`ADM14-GAP-01`); 10k-doc scan per hit (`ADM14-GAP-03`) |
| Platform KPI & Distribution Overview | Accounts, active Premium, reconciled revenue, content pool, PYQ subject/exam split | Open Dashboard / System Analytics | Reconciled counts via `count()` + `collectionGroup` | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/overview` | SuperAdmin JWT | N+1 & full scans (`ADM02-GAP-01`, `ADM14-GAP-03`); revenue/status drift (`ADM02-GAP-03`) |
| Assessment & Schedule Workflow Funnel | Tests by status, real 24h/7d/30d submissions, completion %, diagnostic→schedule conversion | Open System Analytics → Workflow tab | Real funnel from `diagnostic_tests` + `schedules`; errors surfaced honestly | **Backend-only & broken (P1)** · Flutter: Not implemented | `GET /api/superadmin/workflow-stats` (fix source & aggregation) | SuperAdmin JWT | Dead on Web; `submissions_24h` always `0` (`ADM04-GAP-01`); errors → `200` zeros (`ADM02-GAP-02`) |
| Growth & Active-Learner Trends | Daily/weekly signups, DAU/WAU/MAU, active days & retention | Select range (`7d`/`30d`/`90d`) | Time-bucketed charts from real activity timestamps | **Not implemented (P2)** | `GET /api/superadmin/analytics/timeseries` (proposed) | SuperAdmin JWT | Zero growth/DAU/retention endpoints (`ADM14-GAP-04`) |
| Dependency Health Summary | Firestore, storage, Gemini (real probe + mock flag), SSE, CBT status | View health chips | Accurate green/amber/gray states with `last_checked_at` | Web: Partially implemented (P2) · Flutter: Not implemented | `_probe_system_health` + `/ai/health` (`ADM-13`) | SuperAdmin JWT | Pill mismatch (`ADM02-GAP-04`); mock mode invisible (`ADM13-GAP-02`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminSystemAnalyticsPage` (Proposed Web `/superadmin/analytics` · Flutter `/superadmin/analytics`) & Public Telemetry Bar

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminSystemAnalyticsPage` (new Web & Flutter) + fixed `LandingTelemetryBar` (`LandingAndAuth.tsx:142-162`) |
| **2. Screen purpose** | Explore platform growth, engagement, assessment funnel, content coverage, and dependency health as reconciled KPIs and trends |
| **3. Entry point** | SuperAdmin shell → Analytics group → `System Analytics` (`/superadmin/analytics`); "View full analytics" link from `SuperAdminDashboard` (`ADM-02`) |
| **4. Navigation destination** | Funnel stage (`abandoned` tests) → filtered `Tests Monitoring` (`ADM-04`); `0-PYQ chapters` → `Subject & Syllabus` (`ADM-11`); `Revenue` card → `Payments & Revenue` (`ADM-09`) |
| **5. UI layout** | Light Lavender `GlassBackground`. Top bar: date-range selector (`7d`, `30d`, `90d`, `All time`) + granularity (`Daily`/`Weekly`) + `Refresh` + `Export Summary` (optional). Tab 1 **Overview & Growth**: KPI cards (`New Parents`, `New Students`, `Active Learners (WAU)`, `Premium Conversion %`, `Net Revenue`) + signups & active-learners trend chart. Tab 2 **Assessment & Schedule Funnel**: funnel bars (`Generated → Started → Submitted → Analyzed → Schedule Created → Days Completed`), `tests_by_status` breakdown, 24h/7d submissions, honest `pipeline_lag_seconds: null` ("Not instrumented"). Tab 3 **Content & Syllabus Coverage**: PYQ subject/exam distributions + zero-PYQ chapter count. Tab 4 **System Health**: dependency status chips with probe timestamps |
| **6. Header and app bar** | Title `System Analytics`, subtitle *"Growth, engagement, assessment funnel, and platform health"* |
| **7. Buttons and actions** | Range/granularity chips; `Refresh`; funnel-stage click → drill-down; `Retry` per section |
| **8. Forms and input fields** | Date-range & granularity controls only (read-only analytics) |
| **9. Validation rules** | **Never render fabricated fallbacks** (`10`, `17`) as live stats on landing or admin (`ADM14-GAP-01`); reconcile revenue & active Premium with `ADM-08`/`ADM-09`; distinguish `0` (real zero) from `null` (unavailable/uninstrumented) |
| **10. Loading state** | Skeleton KPIs + chart shimmer; landing tiles show skeleton/`—` until fetch resolves |
| **11. Empty state** | *"No signups in this period"* / *"No tests generated yet"* with zero-state funnel (not blank boxes) |
| **12. Error state** | Landing: show `—` and hide "Live" claim on fetch failure (never `10`/`17`); Admin: section-level `role="alert"` + `Retry` on `503`/network failure (`ADM02-GAP-02`) |
| **13. Success state** | Reconciled KPIs & trend charts; funnel percentages computed from real counts |
| **14. Responsive behaviour** | Phone: 2-column KPI cards, horizontally scrollable charts, stacked funnel bars; Tablet/Desktop: 5-column KPIs, 2-column charts & funnel |
| **15. Accessibility requirements** | Charts include text/table summaries; funnel stages announced as *"Submitted: 42 of 60 started (70%)"*; health uses icon + text |
| **16. API calls triggered** | `GET /api/superadmin/overview`; `GET /api/superadmin/workflow-stats`; `GET /api/superadmin/payments/report?limit=1`; `GET /api/superadmin/analytics/timeseries?from=&to=&granularity=` (once added); public `GET /api/superadmin/public-stats` |
| **17. Data displayed** | Reconciled KPIs, `tests_by_status`, `submissions_24h`, funnel conversion %, daily signup/active series, content distributions, `system_health` |
| **18. Permission requirements** | SuperAdmin JWT for all `/api/superadmin/*` analytics except `/public-stats` (public, non-sensitive content counts only) |

### E.2 Target Privacy-Safe Public Stats & Admin Funnel Flow

```mermaid
flowchart LR
    subgraph Public["Public Landing (Unauthenticated)"]
        L[LandingAndAuth] -->|GET /public-stats| Cache[(60s CDN/Server Cache<br/>+ IP rate limit)]
        Cache --> C1[Firestore count: micro_topics]
        Cache --> C2[In-memory/rollup content counts]
        C1 --> PubRes[200 kpis: pyqs, flashcards,<br/>ncert, colleges, micro_topics]
        C2 --> PubRes
        PubRes --> LRender[Render real counts<br/>or '—' on error — NEVER 10 / 17]
    end

    subgraph Admin["SuperAdmin System Analytics (JWT)"]
        UI[System Analytics] -->|GET /overview| Agg1[count + collectionGroup]
        UI -->|GET /workflow-stats| Agg2[diagnostic_tests where status==completed<br/>created/submission_time >= now-24h]
        UI -->|GET /analytics/timeseries| Agg3[daily rollups: signups, DAU, funnel]
        Agg1 --> Dash[Reconciled KPIs & Distributions]
        Agg2 --> Funnel[Real Assessment Funnel<br/>lag: null until instrumented]
        Agg3 --> Trends[Growth & DAU/WAU Charts]
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/public-stats` | **Public** | — (add `Cache-Control: public, max-age=60` + rate limit) | `200` → `{ status: true, timestamp, kpis: { total_pyq_questions, total_flashcards, total_ncert_modules, total_colleges_tracked, syllabus_micro_topics } }` | Currently `200 { status: false, kpis: null }` on error (`:881`); *(target `503` or cached last-good + `stale: true`)* | `LandingAndAuth.tsx:42` | Show `—` on failure — never hardcoded `10`/`17` (`ADM14-GAP-01`) |
| `GET` | `/api/superadmin/overview` | **SuperAdmin JWT** | — | `{ status, timestamp, kpis, distributions, active_concept_walls, system_health, recent_audit_logs }` | `200 status:false` zeroed KPIs on Firestore error (`ADM02-GAP-02`); `401`, `403` | Dashboard & Analytics Overview tab | Show degraded/error state, never zeros as real |
| `GET` | `/api/superadmin/workflow-stats` | **SuperAdmin JWT** | — (+ proposed `from?`, `to?`) | `200` → `{ status: true, tests_by_status: Record<string,int>, submissions_24h: int, pipeline_lag_seconds: null }` | **Currently swallows errors → `200` zeros** (`:1942-1961`); `submissions_24h` always `0` (`ADM04-GAP-01`) | **None on Web today** (`ADM14-GAP-02`) | Propagate errors; read completed `diagnostic_tests` (`ADM14-GAP-02`) |
| `GET` | `/api/superadmin/analytics/timeseries` *(proposed)* | **SuperAdmin JWT** | `from?`, `to?`, `granularity=day\|week` | `{ status: true, signups: [{ period, parents, students }], active_learners: [{ period, dau, wau }], funnel: { generated, started, submitted, analyzed, schedule_created, days_completed }, concept_walls: { triggered, resolved } }` | `401`, `403`, `422` | Growth & Funnel charts | **NOT IMPLEMENTED** (`ADM14-GAP-04`) |

### Actual JSON Schemas

**`GET /api/superadmin/public-stats` → `200 OK` (`superadmin_router.py:868-878`):**
```json
{
  "status": true,
  "timestamp": "2026-12-16T09:30:00+00:00",
  "kpis": {
    "total_pyq_questions": 1840,
    "total_flashcards": 240,
    "total_ncert_modules": 96,
    "total_colleges_tracked": 38,
    "syllabus_micro_topics": 126
  }
}
```
*(No `total_students` field exists — `LandingAndAuth.tsx:150` therefore always falls back to **`10`** — `ADM14-GAP-01`.)*

**`GET /api/superadmin/workflow-stats` → `200 OK` (`superadmin_router.py:1963-1970`):**
```json
{
  "status": true,
  "tests_by_status": {
    "pending": 12,
    "in_progress": 3,
    "completed": 45
  },
  "submissions_24h": 0,
  "pipeline_lag_seconds": null
}
```
*(`submissions_24h` reads `test_submissions` which production never writes — `ADM04-GAP-01`; errors also return `200 status: true` with empty/zero values — `ADM02-GAP-02`.)*

**Target `GET /api/superadmin/workflow-stats` (reconciled — reading `diagnostic_tests` & `analytics_reports` & `schedules`):**
```json
{
  "status": true,
  "window_hours": 24,
  "tests_by_status": { "pending": 12, "in_progress": 3, "completed": 45, "abandoned": 5 },
  "submissions_24h": 8,
  "analytics_generated_24h": 7,
  "funnel": {
    "generated": 65,
    "started": 52,
    "submitted": 45,
    "analyzed": 43,
    "schedule_created": 31
  },
  "completion_rate_pct": 86.54,
  "pipeline_lag_seconds": null
}
```

---

## G. Database Documentation

| Collection / Store | Fields Used for System Analytics | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `parents` | `created_at` (+ count) | Full `.stream()` in `/overview` (`:750`) | `count()` aggregation; index on `created_at DESC` for signup time-series |
| `children` | `created_at`, `parent_id`, `exam_type` (+ count) | Full `.stream()` in `/overview` (`:751`) | `count()` + `created_at` time-bucketing |
| `micro_topics` | Count (+ `exam_codes`, `chapter` for coverage) | `.limit(10000).stream()` in `/overview` & **public `/public-stats`** (`:755, 863`) | Replace with `count()` aggregation + **60s cache** on `/public-stats` (`ADM14-GAP-03`) |
| `diagnostic_tests` | `status`, `student_id`, `created_at`, `submission_time`, `results.percentage`, `analytics_id` | Full `.stream()` in `/workflow-stats` (`:1939`) | Query `where("status","==","completed").where("submission_time",">=",cutoff)` for 24h submissions (`ADM04-GAP-01`); indexes `(status ASC, created_at DESC)`, `(status ASC, submission_time DESC)` |
| `test_submissions` | (dead collection) | Streamed by `/workflow-stats` (`:1948`) | Stop relying on unwritten collection (`ADM04-GAP-01`) |
| `analytics_reports` | `generated_at`, `overview.student_id` | Not joined in `/workflow-stats` | Count reports generated per period for funnel `analyzed` stage |
| `schedules` & `schedule_progress` | `student_id`, `status`, `generated_date`, `days[].status` | Not joined in `/workflow-stats` | Compute `schedule_created` & `days_completed` funnel stages |
| `daily_activity` / `hermes_usage` / `hermes_sessions` | `student_id`, `date`, `chat_turns`, `quiz_attempts` | Not aggregated for DAU/WAU/MAU | Define canonical "active learner" event and maintain `platform_metrics/daily_{yyyy_mm_dd}` rollup (`ADM14-GAP-04`) |
| `platform_metrics` *(proposed)* | `{ date, new_parents, new_students, active_students, tests_generated, tests_completed, schedules_created, concept_walls_triggered, concept_walls_resolved }` | Does not exist | Daily rollup doc (1 read per day instead of scanning collections) (`ADM14-GAP-04`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/system_analytics_dtos.dart`):**
   - `WorkflowStatsDto` (`testsByStatus`, `submissions24h`, `analyticsGenerated24h`, `funnel`, `completionRatePct`, `pipelineLagSeconds` — nullable `double?`).
   - `SystemTimeseriesDto` (`signups`, `activeLearners`, `funnel`, `conceptWalls`).
   - Reuse `SuperAdminOverviewDto` & `SystemHealthDto` (`ADM-02`) and `PaymentsReportSummaryDto` (`ADM-09`) so revenue/active counts always reconcile.
2. **Repository & Controller:**
   - `SuperAdminRepository.getWorkflowStats()`, `getSystemTimeseries({from, to, granularity})`, `getOverview()`, `getPaymentsReport({limit: 1})`.
   - `AdminSystemAnalyticsController` (autoDispose): holds `range`, `granularity`, `activeTab`, and **independent** per-section loading/error states; never converts `null` lag or failed queries into `0` (`ADM02-GAP-02`).
3. **UI (`admin_system_analytics_page.dart`):**
   - Light Lavender `GlassCard`s with range/granularity chips, KPI strip, zero-dependency `CustomPainter` line/bar charts (with text/table summaries), funnel visualization (`Generated → Started → Submitted → Analyzed → Schedule Created`), and tappable drill-downs to `ADM-04` / `ADM-11`.
   - Reconciled revenue & active-Premium cards shared with `SuperAdminDashboardPage` (`ADM-02`).
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Fix `/public-stats` (`count()` + 60s cache + rate limit; `503`/stale flag on error) (`ADM14-GAP-03`); fix landing `LandingAndAuth.tsx:149-150` to remove `?? 17` and `?? 10` (and remove or relabel `Active Students` unless a privacy-safe public count is explicitly approved) (`ADM14-GAP-01`).
   - Fix `/workflow-stats` to read `diagnostic_tests` (`status=="completed"`, `submission_time >= cutoff`) + `analytics_reports` + `schedules`, propagate errors, and add Web wrapper + UI (`ADM14-GAP-02`).
   - Add daily `platform_metrics` rollup + `GET /api/superadmin/analytics/timeseries` (`ADM14-GAP-04`).
5. **Web fixes (`LandingAndAuth.tsx`, `superadmin/api.ts`, new `SuperAdminSystemAnalytics.tsx`):**
   - Remove `?? 17` / `?? 10` hardcoded fallbacks; surface fetch failure honestly (`—`, no "Live" claim) (`ADM14-GAP-01`).
   - Add `getWorkflowStats` / `getSystemTimeseries` wrappers and the `/superadmin/analytics` route/tab (`ADM14-GAP-02`/`05`).
   - Light Lavender cleanup on landing telemetry bar & monitoring cards (`ADM14-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Stop public landing stat fabrication (`ADM14-GAP-01`):** Remove `?? 10` (`total_students`) and `?? 17` (`total_colleges_tracked`) fallbacks in `LandingAndAuth.tsx:149-150`; show `—` + non-live error note on failure (or add privacy-approved rounded public learner count) | Landing page never displays fabricated "Live Telemetry" | None — frontend-only quick fix |
| **2** | **Optimize & protect public/overview queries (`ADM14-GAP-03`, `ADM02-GAP-01`):** Replace `micro_topics` 10k stream with `count()`; add 60s cache + IP rate limit on `/public-stats`; use `count()` + `collectionGroup` in `/overview` and query-level filters in `/workflow-stats` | O(1)/bounded reads on public & admin analytics endpoints | `ADM-02` Step 1 coordination |
| **3** | **Fix workflow funnel & surface it in UI (`ADM14-GAP-02`, `ADM02-GAP-02`):** Source `submissions_24h` from completed `diagnostic_tests`; join `analytics_reports` & `schedules` for full funnel; propagate Firestore errors; add `getWorkflowStats` + Workflow Funnel UI | Real, visible assessment & schedule funnel on Web & Flutter | Step 2; `ADM04-GAP-01` |
| **4** | **Add growth & engagement time-series (`ADM14-GAP-04`):** Define active-learner event; maintain `platform_metrics/daily_{date}` rollup; implement `GET /api/superadmin/analytics/timeseries` | Real signup, DAU/WAU/MAU & conversion trend charts | Step 3; owner approval for new endpoint |
| **5** | **Build Web & Flutter System Analytics screens (`ADM14-GAP-05`/`06`):** Add `/superadmin/analytics` route/tab, reconciled KPI cards, charts + tabular summaries, drill-downs, Light Lavender theme, tests | Complete System Analytics on Web, Android & iOS | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Landing stats never fabricated | Web DOM test + E2E | (a) Mock `/public-stats` success without `total_students`; (b) mock `500` / network failure | (a) No `Active Students: 10` tile; colleges shows real `38` (not `17`); (b) tiles show `—` / error note — never `10` or `17` (`ADM14-GAP-01`) |
| Public stats read bound & cache | Backend integration | Call `/public-stats` twice unauthenticated with 5,000 `micro_topics` docs | Uses `count()` (O(1) read) and second call within 60s served from cache; rate limit returns `429` when exceeded (`ADM14-GAP-03`) |
| Real 24h submissions in workflow stats | Backend integration | Student submits diagnostic via `/api/diagnostic-test/{id}/submit` → `GET /workflow-stats` | `submissions_24h` increments by 1 (reads `diagnostic_tests`, not dead `test_submissions`) (`ADM14-GAP-02`, `ADM04-GAP-01`) |
| Workflow error honesty | Backend + Web/Flutter widget | Force Firestore error on `diagnostic_tests` stream/query | Returns `503` (or explicit error) — never `200 { status: true, submissions_24h: 0 }`; UI shows error + Retry (`ADM02-GAP-02`) |
| Revenue & active-Premium parity | Backend integration | Compare `/overview`, `/subscriptions?status=active`, and `/payments/report` | `active_premium_subscriptions` and `total_revenue` match across all three (`ADM02-GAP-03`, `ADM09-GAP-01`) |
| Growth & DAU accuracy | Backend integration + chart widget | Seed signups & learning events across 10 days → `GET /analytics/timeseries?granularity=day` | Daily signup counts and active-learner counts match seeded events; chart sums match KPI totals (`ADM14-GAP-04`) |
| RBAC, privacy & Light Lavender | Backend security + golden | Unauthenticated calls `/overview`/`/workflow-stats`/`/analytics/timeseries`; inspect `/public-stats` payload; `360×800` & `1440×900` | `401` on admin routes; `/public-stats` contains **zero** user/revenue/PII fields; responsive Light Lavender charts (`ADM14-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM14-GAP-01` (P1 — Public landing "Live Telemetry Bar" displays fabricated hardcoded counts):**
   - **Evidence:** `LandingAndAuth.tsx:150` reads `kpis?.total_students ?? 10`, but `/public-stats` (`superadmin_router.py:871-877`) never returns `total_students` — so the tile **always shows `10`**. `:149` uses `?? 17` for colleges on error/loading, `:44` silently swallows errors, and `:142` labels the strip *"Live Telemetry Bar from Backend"*.
   - **Affected files:** `Frontend_Website/src/pages/LandingAndAuth.tsx`.
   - **Required fix:** Remove hardcoded fallbacks, render `—`/skeleton on error, and only display fields `/public-stats` actually returns (unless a public learner count is explicitly approved).

2. **`ADM14-GAP-02` (P1 — `/workflow-stats` is dead on Web and computes `submissions_24h` from dead `test_submissions`):**
   - **Evidence:** `superadmin_router.py:1932-1970` streams `test_submissions` (`:1948`), which has no production writer (`ADM04-GAP-01`); `pipeline_lag_seconds` is `None` (`:1969`, while `spec.ts:128` documents an object); errors are swallowed into `200` zeros (`:1942-1961`). Grep across `Frontend_Website/src` confirms **no component or `api.ts` wrapper calls `/workflow-stats`** (only `spec.ts:125`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/{api.ts,pages/monitoring/spec.ts}`.
   - **Required fix:** Aggregate completed `diagnostic_tests` + `analytics_reports` + `schedules`, propagate errors, and wire the endpoint into the UI.

3. **`ADM14-GAP-03` (P1 — Unbounded full-collection scans & unauthenticated `/public-stats` cost/DoS amplifier):**
   - **Evidence:** `/public-stats` (`superadmin_router.py:849-881`) has no auth, cache, or rate limit and streams up to 10,000 `micro_topics` docs (`:863`) per request; `/overview` (`:750-780`) and `/workflow-stats` (`:1939, 1948`) stream entire collections (+ per-child N+1 in `/overview`).
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Use `count()` aggregations, `collectionGroup` queries, and a 60s server/CDN cache + IP rate limit on `/public-stats`.

4. **`ADM14-GAP-04` (P2 — No growth, DAU/WAU/MAU, retention, or funnel time-series analytics):**
   - **Evidence:** Grep across `Backend/routers/` for `dau|wau|mau|retention|cohort|growth|timeseries` = 0 matches; `/overview`, `/public-stats`, and `/workflow-stats` return point-in-time totals only — `parents.created_at`, `children.created_at`, `daily_activity`, and `schedules` are never aggregated over time.
   - **Affected files:** `Backend/routers/superadmin_router.py` (or new analytics service), Web & Flutter analytics UI.
   - **Required fix:** Add `platform_metrics/daily_{date}` rollups and `GET /api/superadmin/analytics/timeseries` (Step 4).

5. **`ADM14-GAP-05` (P2 — Cross-endpoint metric drift & no dedicated System Analytics view):**
   - **Evidence:** `/overview` revenue/active Premium (`:753, 819, 827-828`) disagrees with `/subscriptions` and `/payments/report` (`ADM02-GAP-03`, `ADM09-GAP-01`); Web health pills never match `"ok"` (`ADM02-GAP-04`); no `/superadmin/analytics` system-analytics page exists (`SuperadminPanel.tsx:35-40` only has per-entity monitoring feeds).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/{App.tsx,superadmin/}`.
   - **Required fix:** Share one reconciliation source and add `/superadmin/analytics` (Web & Flutter).

6. **`ADM14-GAP-06` (P1 — Flutter System Analytics missing, dark Web styling & shallow analytics tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `LandingAndAuth.tsx:144-174` and `MonitoringShell.tsx:47-71` retain dark `text-white` / `text-slate-400` / `bg-slate-900` classes. `test_phase4_superadmin.py:67-87` asserts only `200`/`status: true` on `/workflow-stats` & `/public-stats` — never checking `submissions_24h` after a real submit, landing stat honesty, or scan bounds.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/pages/LandingAndAuth.tsx`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Privacy-safe public social proof:** If marketing wants a public "Students Mentored" counter, expose a **rounded, cached** count (e.g. `total_learners_bucket: "100+"`) explicitly approved by the owner rather than an exact user count or a fake `10`.
- **Scheduled rollup job:** Compute `platform_metrics/daily_{yyyy_mm_dd}` via a nightly Cloud Run/scheduler job (with idempotent recompute for the current day) so time-series charts cost O(days) reads.
- **Funnel drop-off alerts:** Notify SuperAdmin when diagnostic `abandoned / started` exceeds a threshold (e.g. >50% over 24h), signaling CBT runner or availability issues (`PAR-07`).

---

## Unresolved Questions for Owner

1. **Public learner counter:** Remove the `Active Students` tile from the public landing page (recommended, since `/public-stats` intentionally omits user counts), or expose an owner-approved rounded count?
2. **Active learner definition:** For DAU/WAU/MAU, count a student as active on days with ≥1 learning event (question attempt, Hermes turn, or test submission) — excluding mere login (recommended)?
3. **Time-series endpoint:** Approve `GET /api/superadmin/analytics/timeseries` backed by a daily `platform_metrics` rollup?
