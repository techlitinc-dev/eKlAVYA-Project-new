# ADM-04 — Student Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-04` |
| **Module Name** | Student Management (Student Academic Oversight, Diagnostic Tests, Submissions, Analytics & Schedule Monitoring) |
| **Persona** | SuperAdmin (`role: "superadmin"`) managing Student (`children/{child_id}`) academic records |
| **Priority** | **P1** (**Submissions monitoring reads a dead collection** — `test_submissions` has **no production writer** `ADM04-GAP-01`; **list feeds return full raw documents including answer keys & 365-day schedules** `ADM04-GAP-02`; **monitoring columns/filters mismatch real Firestore schema** `ADM04-GAP-03`; **no student filter, unsorted streams & hard 50-row cap with no pager** `ADM04-GAP-04`; **no Student 360° drill-down and SuperAdmin blocked from Hermes student routes** `ADM04-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-03` (`03_USER_MANAGEMENT.md` — student rows & actions), `ADM-12` (`12_TEST_AND_QUESTION_MANAGEMENT.md`), `ADM-13` (`13_AI_CONFIGURATION_AND_MONITORING.md`), `ADM-14` (`14_SYSTEM_ANALYTICS.md`), `STU-04`, `STU-09`–`STU-16` (student tests, analytics, schedules, Hermes), `PAR-06`–`PAR-12` (`PAR06-GAP-01` `overview.*` nesting, `PAR08-GAP-01` dead `test_submissions`/`progress` reads) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/tests`, `/submissions`, `/analytics`, `/schedules`, `/workflow-stats` (`superadmin_router.py:1841-1970`) are SuperAdmin-guarded and side-effect-free, **but `/submissions` & `/workflow-stats.submissions_24h` read `test_submissions` which production never writes**, list endpoints return full raw docs (answer keys in `sections`, full `days[]`), stream unsorted without `student_id` filters, and swallow aggregation errors** (`ADM04-GAP-01`/`02`/`04`) · **Web:** `TestsMonitoring.tsx`, `SubmissionsMonitoring.tsx`, `AiResultsMonitoring.tsx`, `SchedulesMonitoring.tsx` share `MonitoringShell` + `useMonitoringFeed`, **but columns/filters mismatch real schema, pagination stops at 50 with no Next/Previous, rows have no drill-down, "LIVE MONITORING ACTIVE" is manual-refresh only, and styling is dark `slate-900`** (`ADM04-GAP-03`/`06`/`07`) · **Flutter:** **Not implemented** (`ADM04-GAP-07`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:1841-1970`), `Backend/routers/diagnostic_test_router.py` (`:132-171`, `:1372-1522`), `Backend/routers/hermes_router.py` (`:115-145`, `:408-413`, `:480-518`), `Backend/routers/schedule_router.py` (`:141-178`), `Backend/routers/analytics_router.py` (`:110-130`), `Backend/middleware/testing_auth.py` (`:62-119`, `:145-183`), `Backend/services/parent_dashboard_service.py` (`:245-270`), `Frontend_Website/src/superadmin/pages/monitoring/{TestsMonitoring,SubmissionsMonitoring,AiResultsMonitoring,SchedulesMonitoring,MonitoringShell,useMonitoringFeed,spec}.tsx/ts`, `Backend/tests/test_phase4_superadmin.py` (`:34-69`) |

---

## B. Module Purpose

Student Management gives SuperAdmins **read-first academic oversight** of every student on the platform, distinct from general account administration (`ADM-03`):

1. **Student 360° profile:** Inspect a specific student's academic scope, diagnostic test history, submissions, AI analytics, study schedules, and Hermes Concept Walls.
2. **Assessment pipeline monitoring:** Track tests across `pending` / `scheduled` / `in_progress` / `completed` / `abandoned` states, inspect real submissions and scores, and identify stuck or failed AI analyses.
3. **Targeted intervention:** Jump from a stuck test, failed analytics job, or Concept Wall directly to the relevant student or remediation action (cancel stuck test, regenerate analytics, unlock wall — via `ADM-03` actions).

**Expected outcome:** An operator can select any student (or filter by `student_id`), see their real tests/submissions/analytics/schedules newest-first with working pagination, open a sanitized detail view, and trigger an audited remediation — without leaking answer keys in list payloads or reading empty collections.

---

## C. Existing Application Analysis

### C.1 Confirmed Backend Pipeline Defects

1. **`test_submissions` is a dead collection in production (`ADM04-GAP-01` — P1):**
   - `GET /api/superadmin/submissions` (`superadmin_router.py:1866-1883`), `GET /workflow-stats` (`:1948`), and `ParentDashboardService.get_weekly_report` (`parent_dashboard_service.py:245-270`) all read `db.collection("test_submissions")`.
   - **Grep across `Backend/` confirms zero production writers** to `test_submissions`.
   - The real submit handler `POST /api/diagnostic-test/{test_id}/submit` (`diagnostic_test_router.py:1474-1495`) writes `results_data` (`total_score`, `total_marks`, `percentage`, `correct_count`, `incorrect_count`, `unattempted_count`, `section_scores`, `time_taken`, `submission_time`, `status: "completed"`) **nested under `results`** on `diagnostic_tests/{test_id}`, alongside `submitted_answers` — and spawns a daemon thread to write `analytics_id` (`:1501-1520`).
   - Result: In real usage, `/api/superadmin/submissions` and `submissions_24h` are **always empty**, while `test_phase4_superadmin.py:39-53` only checks that GETs don't mutate whatever collection exists (masking the missing writer).
2. **Full raw documents returned in list feeds (`ADM04-GAP-02` — P1):**
   - `/tests` (`:1853-1860`), `/submissions` (`:1876-1881`), `/analytics` (`:1897-1902`), `/schedules` (`:1919-1926`) append `doc.to_dict()` verbatim and slice in Python.
   - `diagnostic_tests` docs embed `sections[].questions[]` (including **`correct_answer` / `solutionHtml`**, `diagnostic_test_router.py:156`) and after submission `submitted_answers` (`:1493`). `/schedules` docs embed full `days[]` arrays (up to 365 days). Returning 50 full documents per page wastes bandwidth, slows the UI, and exposes answer keys in admin list payloads/logs unnecessarily.
3. **Unsorted streams & missing student filters (`ADM04-GAP-04` — P1):**
   - None of the four monitoring endpoints apply `.order_by(...)` — order is Firestore document-ID order (random UUIDs → effectively arbitrary, **not newest first**).
   - `/tests` filters only `status` and `exam_type`; `/submissions` filters only `exam_type` (no `status`, `student_id`, `test_id`, or date range).
   - `_page()` (`:121-128`) slices `items[offset:offset+limit]` after loading everything into memory.
4. **SuperAdmin blocked from Hermes student inspection (`ADM04-GAP-05` — P1):**
   - `authorize_student_target` (`testing_auth.py:157-158`), `verify_user_access_to_student` (`analytics_router.py:112-113`), and `verify_schedule_access` (`schedule_router.py:144-145`) all allow `role == "superadmin"`.
   - **However**, `hermes_router.resolve_child_access` (`hermes_router.py:123-129`) checks `children/{user_id}` then `parents/{user_id}` and raises **`401 "Unknown user"`** when called with a SuperAdmin token (`admin_id = "superadmin_root"`). Even if that passed, `_require_student_role` / `_require_parent_role` (`:408-413`, `:480-485`) reject non-student/non-parent roles. So an admin **cannot** call `/api/hermes/progress?child_id=...`, `/api/hermes/topics?child_id=...`, or `/api/hermes/entitlements?child_id=...` to inspect a student's AI learning state.

### C.2 Web Monitoring UI Defects (`superadmin/pages/monitoring/`)

| Defect | Evidence (`spec.ts`, `useMonitoringFeed.ts`, `MonitoringShell.tsx`) | Impact |
|---|---|---|
| **Column ↔ schema mismatches (`ADM04-GAP-03`)** | `TESTS_COLUMNS` (`spec.ts:16, 18`) renders `child_id` (populated by `_generate_and_persist:148`, but other writers may set only `student_id`) and **`scheduled_date`** (never written by `_generate_and_persist:145-159` — only `created_at` is); `TESTS_FILTERS` (`:28-34`) omits **`pending`** (`:150`) and includes `scheduled`/`in_progress`/`abandoned` | `Scheduled Date` column is blank for generated tests; `pending` tests hidden when filtering |
| **Submissions columns mismatch** | `SUBMISSIONS_COLUMNS` (`spec.ts:64`) expects **`attempted_count`**; actual `results_data` (`diagnostic_test_router.py:1480-1482`) has `correct_count`, `incorrect_count`, `unattempted_count` | Even if `test_submissions` were populated from `results_data`, Attempted column renders blank |
| **Analytics columns mismatch (`PAR06-GAP-01`)** | `ANALYTICS_COLUMNS` (`spec.ts:93-97`) reads top-level `student_id`, `exam_type`, `percentage`, `priority_topics_count`; real `analytics_reports` nests `student_id`/`exam_type`/`percentage` under **`overview.*`** | AI Results table renders blank Student/Exam/Accuracy cells |
| **Schedules column mismatch** | `SCHEDULES_COLUMNS` (`spec.ts:141`) expects **`days_count`**; real `schedules` stores `days: [...]` (`total_days` target vs built days) | `Days Built` column blank |
| **Missing exam option** | All 4 `*_FILTERS` (`spec.ts:40-46, 70-78, 102-110, 158-164`) list only JEE Main, JEE Advanced, NEET | Cannot filter `MHT_CET` tests/schedules |
| **Hard 50-row cap, no pager (`ADM04-GAP-04`)** | `useMonitoringFeed.ts:34` hardcodes `{ limit: '50' }` (offset always `0`); `MonitoringShell.tsx:57` prints *"showing {rows.length} of {total} records"* with **no Next/Previous buttons**; `DataTable` `sortable: true` sorts only those 50 rows client-side | Records beyond #50 are unreachable; "newest" cannot be trusted |
| **No drill-down (`ADM04-GAP-05`)** | All ID columns in `spec.ts` are plain `{ key, header, sortable: true }` strings | Operator sees a stuck `test_id` or `student_id` but cannot click through to the student, test, or report |
| **Misleading "LIVE" badge (`ADM04-GAP-06`)** | `MonitoringShell.tsx:52-54` renders `LIVE MONITORING ACTIVE`; `useMonitoringFeed.ts:52-54` fetches only on mount/filter/manual `Refresh` | Implies real-time streaming when it is manual refresh |
| **Dark theme (`ADM04-GAP-07`)** | `MonitoringShell.tsx:47-71` uses `bg-slate-900/50`, `text-white`, `bg-slate-800` | Inconsistent with Light Lavender Luxury (`GAP-07`) |

### C.3 Flutter Student Management

**Not implemented** (`ADM04-GAP-07`). No admin student directory, monitoring feeds, or student detail screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Student Directory (Academic View) | Browse students with exam scope, grade, completion, Concept Walls | Open Students tab in User Management | Paginated, searchable, real progress without N+1² | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/users?role=students` | SuperAdmin JWT | N+1² (`ADM03-GAP-01`); 50-row cap (`ADM03-GAP-02`); fake defaults (`ADM03-GAP-06`) |
| Student 360° Detail | Single view of a student's profile, tests, submissions, analytics, schedules & Hermes walls | Click student row / Concept Wall card | Aggregated student detail with deep links to each artifact | **Not implemented** (P1) | Needs `GET /api/superadmin/students/{child_id}` (or client fan-out after Hermes admin fix) | SuperAdmin JWT | No endpoint or screen; Hermes `resolve_child_access` rejects admin (`ADM04-GAP-05`) |
| Diagnostic Tests Monitoring | Filter & page all diagnostic tests newest-first | Filter status/exam/student → open test | Sanitized summaries (`test_id`, `student_id`, `exam_type`, `status`, `total_questions`, `created_at`, `scheduled_date`, `analytics_id`), newest-first, paginated | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/tests` | SuperAdmin JWT | Full `sections` + answer keys in payload (`ADM04-GAP-02`); missing `pending` filter & `created_at` col (`ADM04-GAP-03`); unsorted, 50-cap (`ADM04-GAP-04`) |
| Test Submissions Monitoring | Inspect real student submissions & scores | Filter exam/student → open submission | Reads real submission records written by `/submit` | Web: **Broken — empty collection (P1)** · Flutter: Not implemented | `GET /api/superadmin/submissions` ← `test_submissions` | SuperAdmin JWT | **No production writer to `test_submissions`** (`ADM04-GAP-01`); `attempted_count` mismatch (`ADM04-GAP-03`) |
| AI Analytics Monitoring | Inspect generated AI diagnostic reports | Filter exam/student → open report | Reads `overview.*` summary fields; link to report viewer | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/analytics` + `GET /api/analytics/{id}` | SuperAdmin JWT | Top-level vs `overview.*` mismatch (`ADM04-GAP-03`); full report blobs in list (`ADM04-GAP-02`) |
| Study Schedules Monitoring | Inspect active/completed/abandoned study plans | Filter status/exam/student → open schedule | Summary + `len(days)` + progress %; link to schedule viewer | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/schedules` + `GET /api/schedule/{id}` | SuperAdmin JWT | `days_count` mismatch; full `days[]` in list (`ADM04-GAP-02`/`03`) |
| Remediation Actions | Cancel stuck test, retry failed analytics, unlock Concept Wall | Action menu on test/student → confirm | Audited remediation via existing or new admin endpoints | Partially implemented (P2) | `POST /users/action` (wall/XP/cap); `DELETE /diagnostic-test/{id}` (stub `PAR07-GAP-06`); no retry-analytics endpoint | SuperAdmin JWT | No UI links; delete/analytics stubs (`ADM04-GAP-06`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminStudentDetailPage` (Proposed `/superadmin/students/:childId`) & Monitoring Feeds

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminStudentDetailPage` (new on Web & Flutter) + existing `TestsMonitoringPage`, `SubmissionsMonitoringPage`, `AiResultsMonitoringPage`, `SchedulesMonitoringPage` |
| **2. Screen purpose** | Provide a single Student 360° academic view and accurate, paginated pipeline monitoring tables |
| **3. Entry point** | `AdminUserDirectoryPage` student row (`ADM-03`); Dashboard Concept Wall card (`ADM-02`); any `student_id` / `test_id` / `analytics_id` cell in Monitoring tables |
| **4. Navigation destination** | Test row → `AdminTestDetailSheet` (metadata + status + `analytics_id` link, **no** answer key dump unless explicitly requested); Analytics row → read-only `AnalyticsReportViewer`; Schedule row → read-only schedule viewer; Concept Wall → `Unlock Wall` confirm (`ADM-03`) |
| **5. UI layout** | **Student 360°:** Header card (`name`, `@username`, `child_id`, linked parent chip → `ADM-05`, grade, exam scope chips, joined date) + KPI strip (`completion_pct`, `tests_completed`, `avg_score`, `active_schedule_status`, `xp`, `streak_days`) + tabbed sections (`Tests`, `Submissions & Reports`, `Study Schedules`, `Concept Walls & Hermes`). **Monitoring feeds:** Filter bar (Status incl. `pending`, Exam incl. `MHT_CET`, Student ID search, date range) + paginated table with clickable ID links |
| **6. Header and app bar** | `Student Management` / `Student: {name}` with back button to directory; `Refresh` button labeled honestly (*"Refresh"*, not "Live" unless polling is added) |
| **7. Buttons and actions** | `Refresh`; row click → detail; `Unlock Concept Wall` (when locked); `Reset Chat Cap` (`ADM-03`); `Retry Analytics` (once backend endpoint approved); `Cancel Test` (once `DELETE` stub fixed) |
| **8. Forms and input fields** | Filter inputs: status select, exam select (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`), `student_id` text search (exact/prefix), date-from/date-to |
| **9. Validation rules** | Never render `sections[].questions[].correct_answer` in monitoring lists; validate `student_id` exists before showing 360° (`404` if unknown); preserve filter state in URL query params (`?status=&exam_type=&student_id=&offset=`) |
| **10. Loading state** | Skeleton table rows / student header skeleton; keep prior rows visible during filter/refresh with progress bar |
| **11. Empty state** | *"No diagnostic tests match these filters"* + `Reset filters`; on Student 360°: *"No tests taken yet"*, *"No active study schedule"* per tab |
| **12. Error state** | Inline `role="alert"` banner + `Retry` on feed failure; `404` student → *"Student not found"* + back to directory; `401` → `/superadmin/login` |
| **13. Success state** | Real counts matching `total`; remediation success `SnackBar` + refreshed student/test state |
| **14. Responsive behaviour** | Phone: stacked student cards & horizontally scrollable tables (or card rows) with bottom-sheet filters; Tablet/Desktop: full 7–9 column tables & 2-column Student 360° layout |
| **15. Accessibility requirements** | Clickable IDs are real links/buttons with accessible names (*"Open test diag_123"*); `aria-sort` on sortable headers; status pills include text |
| **16. API calls triggered** | `GET /api/superadmin/users?role=students`, `/tests`, `/submissions`, `/analytics`, `/schedules` (with `student_id`, `limit`, `offset`, `sort=-created_at` once fixed); `GET /api/analytics/{analytics_id}`; `GET /api/schedule/{schedule_id}`; `GET /api/hermes/progress?child_id=` (after admin support added); `POST /api/superadmin/users/action` |
| **17. Data displayed** | Sanitized test/submission/report/schedule summaries; nested `overview.student_id`, `overview.exam_type`, `overview.percentage`; `results.percentage`, `correct_count + incorrect_count` attempted; `days.length` for schedules |
| **18. Permission requirements** | SuperAdmin JWT (`get_current_superadmin`); shared read endpoints must explicitly authorize `role == "superadmin"` without weakening Student/Parent isolation |

### E.2 Target Student Oversight & Remediation Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as Student Management UI
    participant API as FastAPI
    participant FS as Firestore

    A->>UI: Open Monitoring → Tests (or Student 360° for child_123)
    UI->>API: GET /api/superadmin/tests?student_id=child_123&limit=25&offset=0&sort=-created_at
    Note over API,FS: [FIX ADM04-GAP-02] Project summary fields only —<br/>exclude sections[].questions, submitted_answers, days[]
    Note over API,FS: [FIX ADM04-GAP-04] order_by created_at DESC + student_id filter + cursor/offset
    API-->>UI: 200 { total, tests: [sanitized summaries] }
    UI->>UI: Render real created_at, status (incl. pending), working pager [FIX ADM04-GAP-03/04]

    A->>UI: Open completed test diag_123
    UI->>API: GET /api/analytics/{analytics_id} (SuperAdmin allowed via verify_user_access_to_student)
    API-->>UI: 200 AnalyticsReport (overview.*)
    UI->>UI: Render read-only report

    opt Stuck / failed AI analytics
        A->>UI: Tap "Retry Analytics" → Confirm
        UI->>API: POST /api/superadmin/tests/{test_id}/retry-analytics (proposed)
        API->>FS: Regenerate analytics_reports + link diagnostic_tests.analytics_id + audit_events
        API-->>UI: 200 { analytics_id }
    end

    Note over API,FS: [FIX ADM04-GAP-01] /submit writes test_submissions (or monitoring reads diagnostic_tests.results)<br/>[FIX ADM04-GAP-05] resolve_child_access supports SuperAdmin for read-only Hermes inspection
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/tests` | **SuperAdmin JWT** | `status?`, `exam_type?`, `limit?` (1–200, def 50), `offset?`. *(Needs `student_id?`, `sort?`)* | `200` → `{ status: true, total, limit, offset, tests: [...] }` (**currently full raw docs**) | `401`, `403`, `500` | `TestsMonitoringPage` | Show error banner + Retry |
| `GET` | `/api/superadmin/submissions` | **SuperAdmin JWT** | `exam_type?`, `limit?`, `offset?` | `200` → `{ status: true, total, limit, offset, submissions: [...] }` (**empty in prod — no writer**) | `401`, `403`, `500` | `SubmissionsMonitoringPage` | Empty state today; fix writer first (`ADM04-GAP-01`) |
| `GET` | `/api/superadmin/analytics` | **SuperAdmin JWT** | `exam_type?`, `limit?`, `offset?` | `200` → `{ status: true, total, limit, offset, reports: [...] }` (**full raw reports**) | `401`, `403`, `500` | `AiResultsMonitoringPage` | Map `overview.*` (`ADM04-GAP-03`) |
| `GET` | `/api/superadmin/schedules` | **SuperAdmin JWT** | `status?`, `exam_type?`, `limit?`, `offset?` | `200` → `{ status: true, total, limit, offset, schedules: [...] }` (**full `days[]`**) | `401`, `403`, `500` | `SchedulesMonitoringPage` | Derive `days_built = len(days)` (`ADM04-GAP-03`) |
| `GET` | `/api/superadmin/workflow-stats` | **SuperAdmin JWT** | — | `200` → `{ status: true, tests_by_status, submissions_24h, pipeline_lag_seconds: null }` | Swallows errors → `200` zeros (`ADM02-GAP-02`); `submissions_24h` always `0` (`ADM04-GAP-01`) | Pipeline summary cards | Surface errors honestly |
| `GET` | `/api/analytics/{analytics_id}` | SuperAdmin / linked Parent / Student self | Path `analytics_id` | `200` → `AnalyticsReport` | `401`, `403`, `404` | Report drill-down | Works for SuperAdmin (`analytics_router.py:112`) |
| `GET` | `/api/schedule/{schedule_id}` | SuperAdmin / linked Parent / Student self | Path `schedule_id` | `200` → `Schedule` | `401`, `403`, `404` | Schedule drill-down | Works for SuperAdmin (`schedule_router.py:144`) |
| `GET` | `/api/hermes/progress?child_id=` · `/topics` · `/entitlements` | Student / linked Parent (**SuperAdmin currently `401`!**) | `child_id` | `200` → progress / topics / entitlements | **`401 "Unknown user"` for SuperAdmin** (`hermes_router.py:127-129`) | Student 360° Hermes tab | **Blocked** until `resolve_child_access` supports admin read (`ADM04-GAP-05`) |
| *(Missing)* | `GET /api/superadmin/students/{child_id}` · `POST /api/superadmin/tests/{test_id}/retry-analytics` | Proposed | — | — | — | Student 360° & remediation | Requires owner approval |

### Actual JSON Schemas

**Real persisted `diagnostic_tests/{test_id}` shape (written by `diagnostic_test_router.py:145-159` & `:1489-1514`):**
```json
{
  "test_id": "diag_9f2c1ab84d0e",
  "student_id": "child_abc123",
  "child_id": "child_abc123",
  "exam_type": "JEE_MAIN",
  "status": "completed",
  "duration_minutes": 180,
  "total_marks": 300,
  "total_questions": 75,
  "created_at": "2026-12-15T10:00:00+00:00",
  "updated_at": "2026-12-15T12:05:00+00:00",
  "submission_time": "2026-12-15T12:04:00+00:00",
  "analytics_id": "rep_51ab2c3d",
  "results": {
    "test_id": "diag_9f2c1ab84d0e",
    "student_id": "child_abc123",
    "total_score": 186,
    "total_marks": 300,
    "percentage": 62.0,
    "correct_count": 52,
    "incorrect_count": 18,
    "unattempted_count": 5,
    "time_taken": 7380,
    "submission_time": "2026-12-15T12:04:00+00:00",
    "status": "completed"
  },
  "sections": [ "…FULL questions incl. correct_answer / solutionHtml — MUST be stripped from list feeds…" ],
  "submitted_answers": { "…student answers…" }
}
```
*(Notice: **no `scheduled_date`** on generated tests; **`status` starts as `"pending"`**; score fields live under **`results.*`**; **`attempted_count` does not exist**.)*

**Target sanitized `GET /api/superadmin/tests` item (after `ADM04-GAP-02` fix):**
```json
{
  "test_id": "diag_9f2c1ab84d0e",
  "student_id": "child_abc123",
  "exam_type": "JEE_MAIN",
  "status": "completed",
  "duration_minutes": 180,
  "total_questions": 75,
  "created_at": "2026-12-15T10:00:00+00:00",
  "scheduled_date": null,
  "submission_time": "2026-12-15T12:04:00+00:00",
  "percentage": 62.0,
  "analytics_id": "rep_51ab2c3d"
}
```

---

## G. Database Documentation

| Collection | Fields Needed for Student Management | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `children` | `child_id`, `parent_id`, `name`, `username`, `grade`, `age`, `created_at` | Streamed in `/users` (`ADM-03`) | Query-level pagination + `get(child_id)` for 360° |
| `diagnostic_tests` | `student_id`, `exam_type`, `status`, `duration_minutes`, `total_questions`, `created_at`, `scheduled_date?`, `submission_time?`, `results.percentage`, `analytics_id?` | Full `.stream()` + Python filter/sort (`superadmin_router.py:1853-1861`); written by `/generate`, `/submit` | **Project summary fields only**; composite indexes `(student_id ASC, created_at DESC)`, `(status ASC, created_at DESC)`, `(exam_type ASC, created_at DESC)` |
| `test_submissions` | `test_id`, `student_id`, `exam_type`, `submission_time`, `time_taken`, `percentage`, `correct_count`, `incorrect_count` | **Read by `/submissions` & `/workflow-stats`, NEVER written in prod** (`ADM04-GAP-01`) | Either write `test_submissions/{test_id}` inside `/submit` (batch with `diagnostic_tests` update) **or** point `/submissions` & `/workflow-stats` at `diagnostic_tests.where("status","==","completed")` — choose one canonical store (recommend reading `diagnostic_tests` or dual-writing transactionally) |
| `analytics_reports` | `analytics_id`, `overview.student_id`, `overview.test_id`, `overview.exam_type`, `overview.percentage`, `generated_at`, `ai_insights.priority_topics` | Full `.stream()` (`:1897-1902`) | Project `overview.*` summary fields; index `(overview.student_id ASC, generated_at DESC)` (or top-level mirrored `student_id`/`generated_at` for simpler indexing) |
| `schedules` | `schedule_id`, `student_id`, `exam_type`, `exam_date`, `generated_date`, `total_days`, `daily_study_hours`, `status`, `days` | Full `.stream()` incl. `days[]` (`:1919-1926`) | Project summary + `days_built = len(days)`; index `(student_id ASC, generated_date DESC)`, `(status ASC, generated_date DESC)` |
| `micro_states/{cid}/topics` | `state`, `wall_locked`, `consecutive_failures` | Read via `get_progress` (N+1) or `collection_group` | Batch read per student; allow SuperAdmin read in Hermes (`ADM04-GAP-05`) |
| `hermes_usage` / `hermes_gamification` | `chat_turns`, `quiz_attempts`, `xp`, `streak_days`, `badges` | Read per student | Include in Student 360° header after admin access fix |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/student_management_dtos.dart`):**
   - `AdminTestSummaryDto` (`testId`, `studentId`, `examType`, `status`, `durationMinutes`, `totalQuestions`, `createdAt`, `scheduledDate`, `submissionTime`, `percentage`, `analyticsId`) — **never** model or parse `sections[].questions` in list views.
   - `AdminSubmissionDto` (`testId`, `studentId`, `examType`, `submissionTime`, `timeTaken`, `percentage`, `correctCount`, `incorrectCount`, `unattemptedCount`, `attemptedCount => correctCount + incorrectCount`).
   - `AdminAnalyticsSummaryDto` (`analyticsId`, `studentId`, `testId`, `examType`, `percentage`, `generatedAt`, `priorityTopicsCount`) mapping **`overview.*`** with top-level fallback for legacy rows (`PAR06-GAP-01`).
   - `AdminScheduleSummaryDto` (`scheduleId`, `studentId`, `examType`, `examDate`, `generatedDate`, `totalDays`, `daysBuilt`, `dailyStudyHours`, `status`, `completionPct`).
   - `AdminStudent360Dto` aggregating profile + counts + recent items.
2. **Repository & Monitoring Controller:**
   - `SuperAdminRepository.getTests({status, examType, studentId, limit, offset})`, `getSubmissions(...)`, `getAnalytics(...)`, `getSchedules(...)`, `getStudent360(childId)`.
   - Generic `AdminMonitoringController<T>` (Riverpod autoDispose family keyed by feed type + filters): manages `filters` (including `MHT_CET` and `pending`), `offset`, `limit` (25/50), `total`, `isLoading`, `isRefreshing`, `error`, stale-response sequence guard (like `useMonitoringFeed.ts:27-39`).
3. **UI Screens:**
   - `AdminStudentDetailPage` (`/superadmin/students/:childId`) with header, KPIs, and tabs (`Tests`, `Reports`, `Schedules`, `Concept Walls`).
   - Shared `AdminMonitoringFeedPage` with filter bar, paginated table (≥768dp) / cards (<768dp), working `Previous`/`Next` pager bound to `total`, and clickable `student_id` / `test_id` / `analytics_id` links.
   - Honest header: *"Operational Monitoring"* + manual `Refresh` (or add 15s polling with a visible pause toggle if "Live" is desired — `ADM04-GAP-06`).
   - Read-only `AnalyticsReportViewer` reuse from `features/analytics/` for SuperAdmin report drill-down.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Fix `test_submissions` writer or read `diagnostic_tests.results` (`ADM04-GAP-01`).
   - Project summary fields only in all 4 monitoring endpoints (`ADM04-GAP-02`).
   - Add `student_id` filter, `order_by created_at DESC`, and propagate errors (`ADM04-GAP-04`).
   - Allow `role == "superadmin"` read-only in `hermes_router.resolve_child_access` (bypassing `_require_student_role`/`_require_parent_role` only for read-only progress/topics/entitlements) (`ADM04-GAP-05`).
   - (Optional) Add `GET /api/superadmin/students/{child_id}` and `POST /api/superadmin/tests/{test_id}/retry-analytics`.
5. **Web fixes (`spec.ts`, `useMonitoringFeed.ts`, `MonitoringShell.tsx`):**
   - Align columns with real fields (`overview.*`, `results.*`, `created_at`, `days.length`), add `pending` & `MHT_CET` filters (`ADM04-GAP-03`).
   - Add `offset` state + `Previous`/`Next` controls + `student_id` filter (`ADM04-GAP-04`).
   - Make ID columns clickable links to student/test/report (`ADM04-GAP-05`); rename badge to *"Manual Refresh"* or add polling (`ADM04-GAP-06`); Light Lavender re-theme (`ADM04-GAP-07`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fix submissions data source (`ADM04-GAP-01`):** Choose canonical store — write `test_submissions/{test_id}` transactionally in `/submit` **or** query `diagnostic_tests.where("status","==","completed")` in `/submissions` & `/workflow-stats`; update Parent weekly `tests_taken` consistently (`PAR08-GAP-01`) | Real submissions appear in SuperAdmin monitoring & 24h stats | `PAR-19` Wave 0 coordination (`PAR19-GAP-01`) |
| **2** | **Sanitize & paginate monitoring endpoints (`ADM04-GAP-02`, `ADM04-GAP-04`):** Project summary fields only (strip `sections`, `submitted_answers`, `days`, heavy `visualization_data`); add `student_id` filter, `order_by created_at DESC`, and composite indexes in `firestore.indexes.json` | Small, newest-first, student-filterable pages with zero answer-key leakage | Step 1; index deployment on test project |
| **3** | **Enable SuperAdmin read on Hermes & optional Student 360° (`ADM04-GAP-05`):** Update `resolve_child_access` to return `(child_id, "superadmin")` after validating `children/{child_id}` exists; permit read-only progress/topics/entitlements for admin; (optional) add `GET /api/superadmin/students/{child_id}` & `retry-analytics` | Admin can inspect any student's full learning state read-only | Owner approval for new endpoints |
| **4** | **Fix Web Monitoring UI (`ADM04-GAP-03`–`07`):** Align `spec.ts` columns & filters, add pager + `student_id` search, clickable ID links, honest refresh/polling label, Light Lavender tokens | Accurate, navigable Web monitoring feeds | Steps 1–3 |
| **5** | **Build Flutter Student Management & Monitoring:** DTOs, `AdminMonitoringController`, `AdminStudentDetailPage`, `AdminMonitoringFeedPage`, tests | Complete Student Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Real submission appears after `/submit` | Backend + Web/Flutter integration | Student submits diagnostic via `POST /api/diagnostic-test/{id}/submit` → admin opens Submissions & `/workflow-stats` | Submission appears with real `percentage`, `time_taken`, `submitted_at`; `submissions_24h` increments by 1 (`ADM04-GAP-01`) |
| No answer keys in monitoring lists | Backend contract + security | Seed test with `sections[].questions[].correct_answer` → `GET /api/superadmin/tests` | Response JSON contains **no** `sections`, `correct_answer`, `solutionHtml`, or `submitted_answers` (`ADM04-GAP-02`) |
| Column rendering parity | Web DOM + Flutter widget | Feed real `diagnostic_tests`, `analytics_reports` (`overview.*`), and `schedules` (`days: [..7]`) docs | Student ID, `created_at`, `overview.percentage`, `correct+incorrect` attempted, and `Days Built = 7` render non-blank; `pending` & `MHT_CET` filters work (`ADM04-GAP-03`) |
| Pagination & newest-first beyond 50 | Backend + UI widget | Seed 75 tests across 3 students → filter `student_id = S2` (30 tests) → open page 2 | Newest-first order; 25 rows page 1, 5 rows page 2; `total == 30`; only S2's tests shown (`ADM04-GAP-04`) |
| SuperAdmin Hermes read vs write boundary | Backend RBAC | Admin calls `GET /api/hermes/progress?child_id=S1` and `POST /api/hermes/chat` | Read returns `200` for S1; chat/mutations still return `403` (`ADM04-GAP-05`) |
| Drill-down navigation | Web + Flutter widget | Tap `student_id` in Tests feed → Student 360° → tap `analytics_id` | Opens correct student and real read-only report; back returns to preserved filter/page (`ADM04-GAP-05`) |
| RBAC & outage honesty | Backend security | Parent/Student JWT calls all 4 monitoring feeds; Firestore error on `/workflow-stats` | Non-admin → `403`; Firestore failure surfaces error state, not fake `0` (`ADM02-GAP-02`) |
| Light Lavender & responsive | Golden + device | `360×800`, `1024×768` | No overflow; frosted white cards; zero dark `slate-900` panels (`ADM04-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM04-GAP-01` (P1 — Submissions monitoring & 24h workflow stats read `test_submissions`, which has no production writer):**
   - **Evidence:** `superadmin_router.py:1873, 1948` and `parent_dashboard_service.py:245` read `test_submissions`, but grep across `Backend/` shows **zero production writes**. `POST /api/diagnostic-test/{id}/submit` (`diagnostic_test_router.py:1489-1495`) updates only `diagnostic_tests/{test_id}` (`results`, `submitted_answers`, `status`). `test_phase4_superadmin.py:39-53` only asserts GETs create nothing, masking the missing writer.
   - **Affected files:** `Backend/routers/{diagnostic_test_router,superadmin_router}.py`, `Backend/services/parent_dashboard_service.py`.
   - **Required fix:** Write `test_submissions` transactionally on submit or read completed `diagnostic_tests` consistently across SuperAdmin and Parent reports.

2. **`ADM04-GAP-02` (P1 — Monitoring list endpoints return full raw documents including answer keys and full schedules):**
   - **Evidence:** `superadmin_router.py:1853-1860, 1876-1881, 1897-1902, 1919-1926` appends `doc.to_dict()` verbatim. `diagnostic_tests` embeds `sections` (`diagnostic_test_router.py:156` — full questions with `correct_answer`/`solutionHtml`) and `submitted_answers` (`:1493`); `schedules` embeds full `days[]`.
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Project explicit summary dictionaries per feed; never serialize question answers or full day arrays in list endpoints.

3. **`ADM04-GAP-03` (P1 — Monitoring table columns & filter options mismatch real persisted schema):**
   - **Evidence:** `spec.ts:14-167` expects `scheduled_date` (absent on generated tests `diagnostic_test_router.py:145-159`; `created_at` not displayed), omits `pending` status (`:150`), expects `attempted_count` (actual `correct_count`/`incorrect_count`), reads top-level `student_id`/`exam_type`/`percentage`/`priority_topics_count` on analytics instead of `overview.*` (`PAR06-GAP-01`), expects `days_count` on schedules (actual `days[]`), and omits `MHT_CET` from all exam filters.
   - **Affected files:** `Frontend_Website/src/superadmin/pages/monitoring/spec.ts`, Flutter monitoring DTOs.
   - **Required fix:** Align columns/filters with the verified schema (or sanitized DTOs from Step 2).

4. **`ADM04-GAP-04` (P1 — Unsorted streams, no `student_id` filter, and hard 50-row cap with no pagination controls):**
   - **Evidence:** `superadmin_router.py:1853-1927` streams without `order_by` or `student_id` filter; `useMonitoringFeed.ts:34` hardcodes `{ limit: '50' }` with `offset=0`; `MonitoringShell.tsx:57` displays *"showing {rows.length} of {total}"* with no Next/Previous buttons; `DataTable` sorts only loaded rows.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/monitoring/{useMonitoringFeed,MonitoringShell}.tsx/ts`.
   - **Required fix:** Add `student_id` filter + `order_by created_at DESC` + working offset/cursor pagination controls.

5. **`ADM04-GAP-05` (P1 — No Student 360° drill-down and SuperAdmin blocked from Hermes student reads):**
   - **Evidence:** All monitoring ID columns (`spec.ts`) are plain text with no links. While `authorize_student_target` (`testing_auth.py:157`), `verify_user_access_to_student` (`analytics_router.py:112`), and `verify_schedule_access` (`schedule_router.py:144`) allow SuperAdmin, `hermes_router.resolve_child_access` (`hermes_router.py:123-129`) raises `401 "Unknown user"` for admin tokens, and `_require_student_role`/`_require_parent_role` block admin inspection.
   - **Affected files:** `Backend/routers/hermes_router.py`, `Frontend_Website/src/superadmin/pages/monitoring/spec.ts`, `Frontend_Website/src/superadmin/pages/SuperAdminUsers.tsx`, Flutter admin module.
   - **Required fix:** Support read-only SuperAdmin in `resolve_child_access` and link all IDs to a Student 360° detail view.

6. **`ADM04-GAP-06` (P2 — Misleading "LIVE MONITORING ACTIVE" badge & missing pipeline remediation actions):**
   - **Evidence:** `MonitoringShell.tsx:52-54` renders `LIVE MONITORING ACTIVE`, but `useMonitoringFeed.ts:52-54` only fetches on mount/filter/manual Refresh. No row actions exist to retry failed AI analytics or cancel stuck tests (`DELETE /diagnostic-test/{id}` is a stub — `PAR07-GAP-06`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/monitoring/{MonitoringShell,useMonitoringFeed}.tsx/ts`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Label honestly as manual refresh (or implement opt-in polling) and add audited remediation actions once backend endpoints exist.

7. **`ADM04-GAP-07` (P1 — Flutter Student Management missing, dark Web monitoring styling & shallow tests):**
   - **Evidence:** Zero Flutter admin screens (`ADM00-GAP-01`). `MonitoringShell.tsx:47-71` uses `bg-slate-900/50`, `text-white`, `bg-slate-800`. `test_phase4_superadmin.py:34-69` checks side-effect-free GETs and empty fixtures, not schema rendering, real submissions, sanitization, or pagination >50.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/pages/monitoring/MonitoringShell.tsx`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Canonical submission store:** Prefer reading completed `diagnostic_tests` (which already stores `results` and `submission_time`) for SuperAdmin monitoring to avoid dual-write drift, and update `ParentDashboardService` (`PAR08-GAP-01`) to the same source.
- **Background analytics job queue:** Replace the daemon `threading.Thread` in `/submit` (`diagnostic_test_router.py:1520`) with a durable job collection (`analytics_jobs`) so SuperAdmin can see `queued`/`failed`/`completed` states and retry reliably across restarts.
- **Read-only impersonation:** If deeper debugging is needed, add a time-boxed, audited read-only student-view token rather than sharing student passwords.

---

## Unresolved Questions for Owner

1. **Submissions store:** Should we fix monitoring by reading `diagnostic_tests.results` directly (single source of truth, recommended) or dual-write `test_submissions` on every submit?
2. **Student 360° endpoint:** Approve adding `GET /api/superadmin/students/{child_id}` (aggregated read-only student profile) and `POST /api/superadmin/tests/{test_id}/retry-analytics`?
3. **Live monitoring:** Is manual Refresh + 15s opt-in polling sufficient for the monitoring tabs, or is SSE streaming required?
