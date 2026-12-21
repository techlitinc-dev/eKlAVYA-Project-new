# Parent Module — Test Results, Diagnostic Scheduling & Scheduled Tests Tracker

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Test Results & Assessment Scheduling (`ScheduleTestPage`, `ScheduleSuccessPage`, `ScheduledTestsTrackerPage`, `TestStatusDetailSheet`, Result Handoff) |
| **Persona** | Parent (schedules assessments & monitors lifecycle for linked children; read-only on answers/results); Student (takes the scheduled test via `STU-09` / `STU-10`) |
| **Module ID** | `PAR-07` |
| **Priority** | **P0** (**BOLA on diagnostic test read/start/submit** allows cross-family test reads, forced starts & arbitrary answer submissions `PAR07-GAP-02`; **Completed-test "View results" misroutes `testId` as `analyticsId` → `404`** `PAR07-GAP-01`; **Web Edit Preferences locks test until target exam day** `PAR07-GAP-03`; **Availability date & 200-question claims contradict actual 15-question immediate test** `PAR07-GAP-04`; **`/schedule` & `DELETE` are non-persisting stubs** `PAR07-GAP-05`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md` — `Schedule Test` / `View Results` CTAs), `PAR-04` (`04_PARENT_CHILD_LINKING_AND_MANAGEMENT.md`), `PAR-05` (`05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` — `PAR05-GAP-06` duplicate tests on exam re-select), `PAR-06` (`06_PARENT_PERFORMANCE_ANALYTICS.md` — report viewer & `PAR06-GAP-*`), `PAR-12` (study plan generation from report), `STU-09` / `STU-10` (`STU09-GAP-01` false 24h lock, `STU09-GAP-03` fire-and-forget start), `STU-11` (analytics generation) |
| **Current implementation status** | **Backend:** `POST/GET/PUT /api/onboarding/exam/*` enforce Parent JWT + linked-child ownership, and `POST /{id}/submit` grades real answers & auto-triggers analytics in a background thread; however **`/{id}`, `/{id}/metadata`, `/{id}/status`, `/{id}/results`, `/{id}/start`, `/{id}/submit` have broken parent/role ownership checks (BOLA)** (`PAR07-GAP-02`), **`PUT /exam/preferences` pushes `scheduled_date` to target exam day** (`PAR07-GAP-03`), **`ExamSelectionResponse.scheduled_date` returns target `exam_date` instead of actual `scheduled_date`** (`PAR07-GAP-04`), **`POST /schedule` & `DELETE /{id}` are commented-out stubs**, and **`/health` is shadowed by `/{test_id}`** (`PAR07-GAP-05`) · **Web:** `ParentPortal.tsx` `diagnostic_tests` tab + schedule/edit/detail modals exist, but **Edit Preferences locks the test until exam day** (`PAR07-GAP-03`), **confirmation & detail modals hardcode "180 minutes · 200 questions"** (`PAR07-GAP-04`), **completed CTA opens generic history rather than that test's report**, and **dark `slate-900` styling remains** (`PAR07-GAP-08`) · **Flutter:** `ScheduleTestPage`, `ScheduleSuccessPage`, `ScheduledTestsTrackerPage`, and `TestStatusDetailSheet` exist, but **completed-test "View results" 404s** (`PAR07-GAP-01`), **success screen shows wrong availability date & hardcoded 200 questions** (`PAR07-GAP-04`), **tracker drops `scheduled_date`/scores, mislabels `generationDate` as "Scheduled", lacks filters/pagination, and uses `context.go`** (`PAR07-GAP-06`) |
| **Source files analysed** | `Backend/routers/{diagnostic_test_router,exam_router}.py`, `Backend/services/{exam_service,diagnostic_test_factory,analytics_service}.py`, `Backend/models/{diagnostic_test_models,exam_models}.py`, `Backend/middleware/testing_auth.py`, `Backend/tests/{test_phase0_security_data_integrity,test_phase3_parent_portal}.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/pages/parent/ParentResultsViewerPage.tsx`, `Android_App/lib/features/parent/{data/datasources/exam_remote_data_source.dart,data/repositories/exam_repository_impl.dart,data/dto/exam_dtos.dart,domain/exam_validators.dart,presentation/controllers/{schedule_test_controller,scheduled_tests_tracker_controller}.dart,presentation/pages/{schedule_test_page,schedule_success_page,scheduled_tests_tracker_page,parent_dashboard_page}.dart,presentation/widgets/test_status_detail_sheet.dart}`, `Android_App/lib/features/child/data/dto/child_home_dtos.dart`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/test/features/parent/{scheduled_tests_tracker_page_test,scheduling_flow_test,schedule_test_page_test,exam_repository_test}.dart`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Lets a parent **schedule a baseline diagnostic test** for a linked child (choosing target exam, target exam date, and subject weightages), **track the test lifecycle** (`scheduled` → `in_progress` → `completed`), and **open the resulting AI analytics report** once the child submits.
- **Who uses it:** Authenticated parents with at least one linked child (Free and Premium — scheduling and viewing diagnostic results are **not** Premium-gated). The **Student** (not the parent) takes the test in the Student Portal.
- **Expected outcome:**
  1. Parents schedule a diagnostic without accidentally creating duplicate pending tests or locking it until exam day.
  2. Parents see the **true availability date** (immediate by default, or an explicit future schedule) and **true duration/question count**.
  3. Parents track all tests for the selected child with status filters and pagination.
  4. Tapping **View results** on a completed test opens **that exact test's analytics report** (never a `404`).
  5. No parent can read, start, or submit another family's test.

---

## C. Existing Application Analysis

### C.1 Complete Test Lifecycle & Two Distinct Scheduling Surfaces

The codebase has **two different ways** diagnostic tests enter `diagnostic_tests`:

1. **Parent exam-selection scheduling (used by both Web & Flutter UI):**
   - UI calls `POST /api/onboarding/exam/select?parent_id={pid}&child_id={cid}` with `{ exam_type, exam_date, subject_preferences }`.
   - `exam_router.py:205-274` verifies `get_current_parent_testing`, `_resolve_parent_scope(parent_id, principal)` (token wins over query param), and `authorize_student_target(principal, child_id)`.
   - `ExamService.select_exam` (`exam_service.py:278-377`) validates `exam_date >= now + 30 days` and `sum(subject_preferences) == 100`, then calls `ExamService.create_diagnostic_test(...)`.
   - `create_diagnostic_test` (`exam_service.py:187-220`) writes `diagnostic_tests/test_{12hex}` with `parent_id`, `student_id`/`child_id`, `status: "scheduled"`, `duration_minutes: 180`, `total_questions: 200`, and `scheduled_date = selection.scheduled_date ?? now` (`exam_service.py:312-315`). **Questions are not assembled yet** (`sections` absent until first `GET /{test_id}`).
   - `select_exam` upserts `exam_selections/{child_id}` (`:346-347`) pointing `diagnostic_test_id` to the newest test. **Every call creates another test without superseding prior pending ones (`PAR05-GAP-06`).**

2. **Direct diagnostic-test endpoints (`diagnostic_test_router.py`):**
   - `POST /generate` (`:178`) & `POST /generate-async` (`:286`): assemble immediately via `_generate_and_persist` (`:132-160`) into `diagnostic_tests/diag_{12hex}` with `status: "pending"` — **note: `_generate_and_persist` does NOT write `parent_id` or `scheduled_date`** (root cause of the `doc_pid == None` BOLA in `PAR07-GAP-02`). Rate limit: 1 test/student/hour (`:74-107`). Async jobs persist to `diagnostic_jobs/{job_id}` and enforce `authorize_student_target` on status polling (`:482-483`).
   - `POST /schedule` (`:1107-1212`): **stub — see `PAR07-GAP-05`.** Not called by Web or Flutter UI.

### C.2 Test Taking, Grading & Analytics Trigger (`diagnostic_test_router.py`)

- **Availability & start (`POST /{test_id}/start`, `:1268-1360`):**
  - Rejects early starts if `now < scheduled_date` (`400`) and rejects `status == "completed"` (`400`).
  - Sets `status: "in_progress"`, `start_date: now`.
  - **Confirmed P0 (`PAR07-GAP-02`):** Never calls `authorize_student_target`. For a Parent JWT, `caller_sid` falls back to `request.get("student_id")` (`:1295-1296`); if omitted (or matching the victim's ID), the check `if caller_sid and test_sid and caller_sid != test_sid` (`:1315`) passes — **any parent can force-start any child's test**.
- **Fetch questions (`GET /{test_id}`, `:612-735`):**
  - Lazily calls `assemble_diagnostic_test` (`diagnostic_test_factory.py:198-296`), which builds **5 questions per subject × 3 subjects = 15 questions** (60 marks for JEE/NEET at +4/−1; 30 marks for MHT-CET at +2/0) from `SAMPLE_DIAGNOSTIC_BANK`.
  - Persists `sections`, `metadata`, `total_marks`, `duration_minutes`, but **does not update top-level `total_questions`** (`:718-725`), so list metadata flips from `200` (stored) to `15` (derived from `sections`) after first open.
  - **P0 answer-key exposure:** Returns `Question.correct_answer` (`diagnostic_test_models.py:384`) to clients (tracked in `STU-10`/security audit).
- **Submit & grade (`POST /{test_id}/submit`, `:1363-1522`):**
  - Rejects duplicate submissions with `409 Conflict` if `status == "completed"` (`:1405-1410`).
  - Grades against `sections[].questions[].correct_answer` (+marks / negative_marks), writes `status: "completed"`, `submission_time`, `results{ test_id, student_id, total_score, total_marks, percentage, correct_count, incorrect_count, unattempted_count, section_scores, time_taken, submission_time, status }`, and `submitted_answers` (`:1474-1495`).
  - Spawns a daemon thread calling `AnalyticsService.generate_analytics(...)` (`:1501-1520`) and writes **`analytics_id`** back onto `diagnostic_tests/{test_id}` (`:1511-1514`). Failure in analytics does not fail submission.
  - **Confirmed P0 (`PAR07-GAP-02`):** Access check (`:1397-1402`) only blocks mismatched **students** — **parents can submit answers to any test**.
- **Read status & raw results (`GET /{test_id}/status`, `:1215-1265`; `GET /{test_id}/results`, `:1525-1588`):**
  - `/status` returns `{ test_id, status, created_at, student_id, exam_type, analytics_id, score }` (where `score = results.percentage`).
  - `/results` returns `test_data["results"]` if present; if `status == "completed"` without `results`, returns **hardcoded fallback numbers** (`total_score: 65, total_marks: 90, percentage: 72.2, correct_count: 18...`, `:1570-1583`); otherwise `400`.
  - **Confirmed P0 (`PAR07-GAP-02`):** Both only reject when `user_role == "parent" and user_pid and doc_pid and user_pid != doc_pid`. When `doc_pid` is `None` (all `diag_*` tests, or legacy docs), **any parent can read any child's status and results**. `/results` also exposes raw scores without requiring an analytics report.

### C.3 Existing Web Portal (`ParentPortal.tsx` `diagnostic_tests` tab)

- **List & stats (`:2218-2467`):** Loads `GET /api/diagnostic-test/student/{activeChildId}` (`:642-661`, default `limit=10`), shows 4 stat cards (Total / Scheduled / In Progress / Completed — note `pending` tests are counted in Total but not in Scheduled), status filter (`all`, `scheduled`, `in_progress`, `completed` — omits `pending`, `expired`, `cancelled`), exam filter, refresh, date (`scheduled_date || generation_date`), duration/questions, subject-weight chips, and completed score badge (`test.score` / `test.percentage` — **not returned by `TestMetadata`**, so this badge never renders).
- **Schedule modal (`:2470-2615`):** Calls `POST /api/onboarding/exam/select`; confirmation hardcodes `180 minutes · 200 questions` (`:2527`) and states *"Your child can take this test from {exam_date}"* (`:2573-2584`), contradicting immediate backend availability (`PAR07-GAP-04`).
- **Edit Preferences modal (`:753-807`):** Sends `{ ...weights, exam_date: editPrefsDate + 'T09:00:00Z' }` via `PUT /api/onboarding/exam/preferences`. Because `update_subject_preferences` copies `exam_date` into `diagnostic_tests.scheduled_date` (`exam_service.py:564-565`), **saving preferences locks the child out until the target exam date** (`PAR07-GAP-03`).
- **Completed CTA (`:2434-2442`):** Navigates to `/parent/results?childId={activeChildId}` — opens the child's **general results history**, not the specific test's report. (`ParentResultsViewerPage.tsx:33` reads `childId`, whereas Flutter `app_router.dart:246` reads `child_id`.)
- **Detail modal (`:2974-3040`):** Hardcodes `180 Minutes · 200 Questions` (`:3015`) and falls back to `'Aarav Sharma'` in card/confirmation text when child name is missing (`:2388, 2495`).

### C.4 Existing Flutter Implementation

- **`ScheduleTestPage` (`/parent/schedule-test?child_id=`, `schedule_test_page.dart`, `schedule_test_controller.dart`):**
  - Resolves `effectiveChildId = widget.childId ?? parentDashboardControllerProvider.childId` (`:45-47`).
  - Fetches `getAvailableExams()` (S1) and `getExamPreferences(childId)` (S3; `404 → null`).
  - If a selection exists, enters **`isEditMode`**, locking `examType` and `selectedDate` (`schedule_test_controller.dart:170, 194`) and submitting only `Map<subject, int>` weights via `PUT /exam/preferences` (`exam_remote_data_source.dart:96-110` — **Flutter does not send `exam_date`**, so it does not trigger `PAR07-GAP-03`).
  - In create mode, defaults weights to `0` for each subject, enforces `ExamValidators.validateExamDate` (`>= today + 30 days`, max `+3 years` in picker) and exact `100%` sum.
  - On success: refreshes `parentDashboardControllerProvider`, then `context.go(AppRoutes.parentScheduleSuccess, extra: response)` (`:558-566`).
- **`ScheduleSuccessPage` (`/parent/schedule-success`, `schedule_success_page.dart`):**
  - Reads `state.extra as ExamSelectionResponse?`; on web refresh/cold open (`extra == null`), `app_router.dart:334-338` silently renders a blank `ScheduleTestPage()`.
  - Displays `"Your child can take this test from ${response.examDate}"` (`:39, 78-89`) and hardcoded `'180 minutes · 200 questions'` (`:95`) — **wrong on both counts (`PAR07-GAP-04`)**.
  - `ExamSelectionResponse` Dart DTO omits `scheduled_date` (`exam_dtos.dart:88-124`).
  - Buttons: `View tests` → `context.go(parentScheduledTrackerPath(response.childId))`; `Done` → `context.go(parentDashboard)`.
- **`ScheduledTestsTrackerPage` (`/parent/scheduled-tracker?child_id=`, `scheduled_tests_tracker_page.dart`, `scheduled_tests_tracker_controller.dart`):**
  - Calls `ExamRepository.getStudentDiagnosticTests(studentId, limit: 10, offset: 0)` → `GET /api/diagnostic-test/student/{studentId}` (`exam_remote_data_source.dart:124-149`).
  - Parses into `child_home_dtos.dart` `TestMetadata`, which **only maps `test_id`, `exam_type`, `student_id`, `generation_date`, `start_date`, `submission_date`, `status`** — dropping `scheduled_date`, `subject_preferences`, `duration_minutes`, `total_questions`, and `analytics_id`.
  - Shows raw ISO `generationDate` labeled `'Scheduled: ...'` (`:185-192`); no filter chips, no `Load More`, no score display; empty state CTA uses `context.go(parentScheduleTestPath(effectiveChildId))` (`:113`).
- **`TestStatusDetailSheet` (`test_status_detail_sheet.dart`):**
  - Shows Test ID (copyable), Exam Track, `Scheduled: generationDate` (`:113-119`), Started/Submitted timestamps, and a "How the child starts this test" explainer for upcoming tests.
  - **Confirmed P1 (`PAR07-GAP-01`):** For completed tests, `View results` (`:177-187`) calls `context.go(AppRoutes.parentResultsPath(test.testId))` → `/parent/results?analyticsId={testId}` → `_ParentReportDetailView` calls `GET /api/analytics/{testId}` → **`404 Analysis not found`**.
  - No Cancel / Reschedule action for upcoming tests.
- **Dashboard entry points (`parent_dashboard_page.dart:515-537`):**
  - `Schedule Test` → `AppRoutes.parentScheduleTestPath(state.childId)` (correct).
  - `View Results` → `AppRoutes.parentResultsPath(state.childId)` — **same `PAR02-GAP-04` bug** (passes `childId` as `analyticsId`); must use `AppRoutes.parentResultsChildPath(state.childId)`.

### C.5 End-to-End Workflow (Existing vs. Required)

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/schedule-test)
    participant API as FastAPI (/api/onboarding & /api/diagnostic-test)
    participant FS as Firestore
    participant S as Student (Child Portal)
    participant R as Parent Results (/parent/results)

    P->>API: POST /api/onboarding/exam/select?parent_id=&child_id= {exam_type, exam_date, subject_preferences}
    API->>API: get_current_parent_testing + _resolve_parent_scope + authorize_student_target
    API->>FS: set exam_selections/{childId} + create diagnostic_tests/{testId} (status=scheduled, scheduled_date=now [PAR07-GAP-04: response returns exam_date!])
    Note over API,FS: [FIX PAR05-GAP-06] Reuse/supersede existing unsubmitted test instead of spawning duplicates
    API-->>P: 201 ExamSelectionResponse
    Note over P: [FIX PAR07-GAP-04] Show real scheduled_date ("Available now") & real question/duration metadata
    S->>API: GET /api/diagnostic-test/assigned?student_id={childId}
    Note over S: [FIX STU09-GAP-01] Honor metadata.scheduledDate (not generationDate + 1d)
    S->>API: POST /api/diagnostic-test/{testId}/start (Student JWT ONLY [FIX PAR07-GAP-02])
    API->>FS: update status=in_progress, start_date=now
    S->>API: POST /api/diagnostic-test/{testId}/submit {answers, time_taken} (Student JWT ONLY [FIX PAR07-GAP-02])
    API->>FS: grade -> status=completed, results; thread -> analytics_reports + diagnostic_tests.analytics_id
    P->>API: GET /api/diagnostic-test/student/{childId}?status=&limit=&offset=
    Note over API: [FIX PAR07-GAP-02] Strict authorize_student_target (no child_* fallback)<br/>[FIX PAR07-GAP-04] Return scheduled_date, score, percentage, analytics_id
    API-->>P: 200 List<TestMetadata> (newest first)
    P->>R: Tap completed test -> View results
    Note over P,R: [FIX PAR07-GAP-01] Navigate to parentResultsDetailPath(analyticsId)<br/>(or poll /{testId}/status until analytics_id ready), NEVER pass testId as analyticsId
    R->>API: GET /api/analytics/{analyticsId} (linked Parent JWT)
    API-->>R: 200 AnalyticsReport (PAR-06)
```

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Schedule Diagnostic Test | Pick target exam, exam date (≥30d) & subject weights summing to 100% | Dashboard `Schedule Test` → `Confirm & Schedule Test` | Creates/reuses one scheduled diagnostic available immediately (or chosen date); persists `exam_selections` | Partially implemented | `POST /api/onboarding/exam/select` | Parent JWT + linked child | Duplicate tests on re-select (`PAR05-GAP-06`); wrong availability & 200-Q claims (`PAR07-GAP-04`) |
| Edit Subject Preferences | Update subject weightages after scheduling | `Subject Preferences` → adjust sliders → `Update Preferences` | Updates weights without changing diagnostic availability date | Broken on Web (P1) / Partial on Flutter | `GET/PUT /api/onboarding/exam/preferences` | Parent JWT + linked child | Web sends `exam_date` → locks test until exam day (`PAR07-GAP-03`); Student `GET` blocked (`PAR05-GAP-08`) |
| Scheduling Confirmation | Confirm test ID, exam track, availability & next steps | View `ScheduleSuccessPage` | Shows true `scheduled_date` (e.g. "Available now") and actual test specs; survives refresh | Broken contract (P1) | `ExamSelectionResponse` | Parent | Uses `examDate` as availability & hardcodes `180 min · 200 Qs` (`PAR07-GAP-04`); lost on refresh (`PAR07-GAP-06`) |
| Scheduled Tests Tracker | Monitor all child tests by status, date & score | Open tracker / `View tests` | Filterable, paginated list showing `scheduled_date`, real counts & completed score | Partially implemented (P2) | `GET /api/diagnostic-test/student/{id}` | Student self / linked Parent (fail-open `child_*` fallback `PAR07-GAP-02`) | Labels `generationDate` as Scheduled; drops `scheduled_date`/scores; no filters or Load More (`PAR07-GAP-06`) |
| Test Status Detail | Inspect a test's timestamps & instructions | Tap test card | Accurate dates, status, and contextual actions (View results / Cancel / Reschedule) | Partially implemented | `GET /api/diagnostic-test/student/{id}`, `/{id}/status` | Linked Parent | Mislabels `generationDate`; no cancel/reschedule (`PAR07-GAP-05/06`) |
| View Completed Test Result | Jump from completed test to its AI analytics report | Tap `View results` on completed test | Opens `/parent/results/detail/{analyticsId}` for that test | **Broken (P1)** | `diagnostic_tests.analytics_id` → `GET /api/analytics/{id}` | Linked Parent | Passes `testId` as `analyticsId` → `404` (`PAR07-GAP-01`); `PAR02-GAP-04` on dashboard CTA |
| Cancel / Reschedule / Delete Pending Test | Remove or move an unsubmitted scheduled test | Tap `Cancel` / `Reschedule` in detail sheet | Non-submitted test updated/cancelled in Firestore; completed tests immutable | **Backend stub / UI missing (P1)** | `DELETE /api/diagnostic-test/{id}`, `POST /schedule` | Parent (linked) / Student self | `DELETE` & `/schedule` never write to Firestore (`PAR07-GAP-05`); no Flutter buttons (`PAR07-GAP-06`) |
| Raw Test Status & Results | Poll status/`analytics_id` and fetch score summary | Background poll / deep link | Only owner student or linked parent can read | **BOLA (P0)** | `GET /{id}/status`, `GET /{id}/results` | Broken ownership check | Any parent can read when `parent_id` absent (`PAR07-GAP-02`); hardcoded `72.2%` fallback (`:1570-1583`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ScheduleTestPage` (`/parent/schedule-test?child_id={childId}`)
1. **Screen name & purpose:** Create a new diagnostic assessment for a linked child, or edit subject weightages when an exam selection already exists.
2. **Entry point:** Parent Dashboard → `Schedule Test`; `ScheduledTestsTrackerPage` empty-state CTA; Academic Overview → `Edit Exam Focus`.
3. **Navigation destinations:**
   - Submit success → `/parent/schedule-success` (**use `context.push` or `pushReplacement`**, not `context.go`, so Back works predictably).
   - Back → previous screen (Dashboard or Tracker).
4. **UI layout (Light Lavender Luxury):**
   - App bar: `Schedule Diagnostic Test` (create) / `Subject Preferences` (edit) + child name subtitle.
   - Edit-mode info banner (when `isEditMode`): explains exam track & date are locked; offer a separate `Schedule Another Test` / `Reschedule` action (once `PAR05-GAP-06` & `PAR07-GAP-05` are fixed) instead of silently blocking all new scheduling.
   - Section 1 — **Target Entrance Exam:** selectable `GlassCard` radio rows from `AvailableExam` (`examName`, subjects).
   - Section 2 — **Target Exam Date:** date display + `Pick Date` (`firstDate = today + 30d`, `lastDate = today + 3y`) + official `availableDates` chips (disabled with strikethrough if `<30d`). Optional separate **Diagnostic Availability** control (default: *"Available immediately"*).
   - Section 3 — **Subject Weightages:** slider (`0..100`, step 5) + `−5%` / `+5%` buttons per subject + live `Total: 100%` / `X% left` / `Over by X%` `StatusPill`.
   - Section 4 — **Review & Confirmation:** exam name, target exam date & countdown, **diagnostic availability**, and weight summary.
5. **Forms & validation rules:**
   - `exam_type` ∈ `{JEE_MAIN, JEE_ADVANCED, NEET, MHT_CET}`.
   - `exam_date` ≥ `today + 30 days` (existing `ExamValidators.validateExamDate`; note product limitation `PAR05-GAP-06` for students <30 days from exam).
   - `subject_preferences`: exact subject set for exam (`MHT_CET` allows PCM or PCB per `exam_models.py:162-173`), each `0..100`, sum `== 100`.
   - Submit disabled while `isLoading || isSubmitting` or invalid.
6. **Loading / empty / error / success states:**
   - Initial: full-screen `CircularProgressIndicator` (replace with form skeleton).
   - Catalog error: `ErrorState` + `Retry`.
   - Empty catalog: `EmptyState('No Exams Available')`.
   - Submit error (`400`/`403`/`500`/network): inline error banner above sticky CTA; preserve entered weights/date.
   - Success: navigate to `ScheduleSuccessPage` with response.
7. **Responsive & accessibility:**
   - Phone: single column, sticky bottom CTA above safe-area inset; ≥48 dp stepper targets.
   - Tablet (`≥900 dp`): two-column layout (exam/date left, weights/review right).
   - Sliders expose `Semantics(label: '{subject} weightage', value: '$weight percent')`; selected exam card uses `Semantics(selected: true)` (already present).
8. **API calls triggered:**
   - `GET /api/onboarding/exams/available`
   - `GET /api/onboarding/exam/preferences?child_id={childId}` (`404` → create mode; `403`/network → surface error rather than silently entering create mode, which currently risks spawning a duplicate test on transient `403`/`500`!)
   - `POST /api/onboarding/exam/select?parent_id={pid}&child_id={cid}` (create) or `PUT /api/onboarding/exam/preferences?child_id={cid}&parent_id={pid}` (edit — **weights only; never send `exam_date` here**, `PAR07-GAP-03`).
9. **Permissions:** Parent JWT only (`get_current_parent_testing` + `authorize_student_target`). Students receive `403`.

### E.2 `ScheduleSuccessPage` (`/parent/schedule-success`)
1. **Screen name & purpose:** Confirmation of scheduled diagnostic test with copyable Test ID and next-step CTAs.
2. **Entry point:** Successful submit on `ScheduleTestPage`.
3. **Navigation destinations:** `View tests` → `/parent/scheduled-tracker?child_id={childId}`; `Done` → `/parent/dashboard`.
4. **UI layout:**
   - Success icon + headline: **"Your child can take this test from {real scheduled_date}"** — when `scheduled_date <= now`, display **"Your child can take this test now"** (fix `PAR07-GAP-04`).
   - Details `GlassCard`: `Diagnostic Test ID` (monospace + copy button), `Status` pill (`Scheduled` / `Available now`), `Exam Track`, `Target Exam Date` + countdown (clearly distinguished from diagnostic availability), **actual duration & question count from backend** (never hardcoded `200`).
   - Subject weightage chips.
   - Primary `View tests` + secondary `Done` buttons.
5. **Refresh / deep-link resilience (`PAR07-GAP-06`):**
   - Pass `childId` (and optionally `testId`) in query params (`/parent/schedule-success?child_id=&test_id=`).
   - When `state.extra == null`, fetch `GET /api/diagnostic-test/{test_id}/metadata` (after `PAR07-GAP-02/04` fixes) instead of silently rendering a blank `ScheduleTestPage`.
6. **Loading / empty / error / success states:** Loading skeleton while re-fetching on cold open; error state with `Back to Dashboard` if test lookup fails.
7. **Responsive & accessibility:** Centered max-width `560 dp` card on tablet/desktop; semantic header announcement for availability message.
8. **API calls triggered:** `POST /api/onboarding/exam/select` (prior screen); on cold open, `GET /api/diagnostic-test/{test_id}/metadata`.
9. **Permissions:** Linked Parent JWT.

### E.3 `ScheduledTestsTrackerPage` (`/parent/scheduled-tracker?child_id={childId}`)
1. **Screen name & purpose:** Chronological, filterable tracker of all diagnostic tests for the selected child.
2. **Entry point:** `ScheduleSuccessPage` → `View tests`; Parent Dashboard → `Scheduled Tests`; deep link with `child_id`.
3. **Navigation destinations:**
   - Tap card → `TestStatusDetailSheet` modal.
   - Empty state / FAB `Schedule Test` → `context.push(AppRoutes.parentScheduleTestPath(effectiveChildId))` (fix `context.go`, `PAR07-GAP-06`).
4. **UI layout:**
   - App bar: `Scheduled Tests` + child switcher/name + refresh action + `Schedule` `+` action.
   - Summary strip: counts for `Upcoming (scheduled + pending)`, `In Progress`, `Completed`.
   - Filter chips: `All`, `Upcoming`, `In Progress`, `Completed`, `Expired / Cancelled` (maps to backend `status` query param) + exam filter dropdown.
   - Test cards: `{examType} Diagnostic Test`, formatted **Scheduled / Available date** (`scheduledDate ?? generationDate`, `PAR07-GAP-06`), `{durationMinutes} min · {totalQuestions} Qs`, subject-weight chips, completed **score / %** (`score` from `/{id}/status` or extended `TestMetadata`), `StatusPill`.
5. **Buttons & actions:** Refresh, filter chips, exam dropdown, card tap, `Load More` / infinite scroll (`limit=20`, `offset += 20` until page `< limit`), `Schedule Test`.
6. **Loading / empty / error / success states:**
   - Initial: 3-card skeleton.
   - Empty (no tests at all): `EmptyState('No Diagnostic Tests Yet')` + `Schedule Diagnostic Test`.
   - Empty (filter match = 0): *"No {filter} tests for this child."* + `Clear Filters`.
   - Error (initial): `ErrorState` + `Retry`; refresh error with items: non-blocking SnackBar/banner.
   - Success: newest-first cards with real dates & counts.
7. **Responsive & accessibility:**
   - Phone: single-column list; horizontally scrollable filter chips.
   - Tablet: 2-column card grid.
   - Semantic card labels include exam, status, scheduled date, and score if completed (extends existing `Semantics` at `:133-136`).
8. **API calls triggered:** `GET /api/diagnostic-test/student/{childId}?status={status}&limit=20&offset={offset}` (plus `GET /{test_id}/status` for completed rows missing `analytics_id`/score until `TestMetadata` includes them).
9. **Permissions:** Linked Parent JWT (backend must close `child_*` fail-open fallback, `PAR07-GAP-02`).

### E.4 `TestStatusDetailSheet` & Result Handoff
1. **Screen name & purpose:** Modal bottom sheet showing full test metadata and status-appropriate actions.
2. **Entry point:** Tap card on `ScheduledTestsTrackerPage`.
3. **Navigation destinations:**
   - Completed → `context.push(AppRoutes.parentResultsDetailPath(analyticsId))` (**fix `PAR07-GAP-01`**).
   - If `analytics_id` is still `null` right after submission (background thread pending, `diagnostic_test_router.py:1501-1520`): show *"Preparing AI report…"* and poll `GET /api/diagnostic-test/{testId}/status` every 3s (max ~30s); if still absent, offer `View Raw Score Summary` (from `/{testId}/results`) or open `/parent/results?child_id={childId}` — **never pass `testId` as `analyticsId`**.
   - Upcoming → `Reschedule` / `Cancel Test` (only after `PAR07-GAP-05` backend persistence is implemented; confirmation dialog required).
4. **UI layout:**
   - Grab handle + title + `StatusPill`.
   - Metadata card: copyable `Test ID`, `Exam Track`, **`Available From` (`scheduledDate`)**, **`Created` (`generationDate`)**, `Started At`, `Submitted At`, `Duration & Questions`, `Subject Focus` chips.
   - Upcoming explainer card: how the child starts the test (fix `STU09-GAP-01` so instructions match real eligibility).
   - Action buttons by status.
5. **Loading / error / success states:** Inline polling indicator while resolving `analytics_id`; error message + `Retry` if status poll fails.
6. **Responsive & accessibility:** `isScrollControlled: true` with `SafeArea` and max-height `85%` on landscape/phone; focus trap within modal; ≥48 dp buttons.
7. **API calls triggered:** `GET /api/diagnostic-test/{testId}/status`; `GET /api/diagnostic-test/{testId}/results` (optional raw summary); `DELETE /api/diagnostic-test/{testId}` (once fixed).
8. **Permissions:** Linked Parent JWT (backend BOLA fix `PAR07-GAP-02` mandatory before relying on `/{id}/status` or `/results`).

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>` unless noted. Clients never access Firestore directly (`firestore.rules:11-17` denies all client reads/writes).

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/onboarding/exams/available` | Public (no auth required, `exam_router.py:64+`) | None | — | `200` → `AvailableExamsResponse { exams: [{ exam_type, exam_name, available_dates[], subjects[] }] }` | `500` | `ScheduleTestPage` | `ErrorState` + Retry |
| `POST` | `/api/onboarding/exam/select` | **Parent only** + linked child (`_resolve_parent_scope` + `authorize_student_target`) | Query: `parent_id*` (must match token), `child_id*` | `ExamSelectionRequest { exam_type*, exam_date* (≥now+30d), subject_preferences* (sum=100), scheduled_date? }` | `201` → `ExamSelectionResponse` (**currently `scheduled_date` echoes `exam_date` — `PAR07-GAP-04`**) | `400`, `401`, `403`, `404`, `422`, `500` | `ScheduleTestPage` | Inline error; keep form state; **spawns duplicate test (`PAR05-GAP-06`)** |
| `GET` | `/api/onboarding/exam/preferences` | **Parent only** + linked child (Student `403`, `PAR05-GAP-08`) | Query: `child_id*` | — | `200` → `ExamSelectionResponse` | `401`, `403`, `404` (no selection → create mode), `500` | `ScheduleTestPage` (edit-mode detection) | Distinguish `404` (create) from `403`/network (block submit) |
| `PUT` | `/api/onboarding/exam/preferences` | **Parent only** + linked child | Query: `child_id*`, `parent_id?`; body: flat `{Subject: int}` or `{subject_preferences: {...}, exam_date?}` | Weights summing to 100; optional `exam_date` | `200` → `ExamSelectionResponse` | `400`, `401`, `403`, `404`, `422`, `500` | `ScheduleTestPage` (edit mode) | **Web sends `exam_date` → locks test until exam day (`PAR07-GAP-03`)** |
| `GET` | `/api/diagnostic-test/student/{student_id}` | Student self / linked Parent / SuperAdmin (**fail-open on `child_*` lookup error — `PAR07-GAP-02`**) | Path: `student_id*`; Query: `status?` (`pending\|scheduled\|in_progress\|completed\|expired\|cancelled`), `limit` (1..100, default 10), `offset` (≥0, default 0) | — | `200` → `List[TestMetadata]` sorted `generation_date` desc | `401`, `403`, `404`, `422`, `500` | `ScheduledTestsTrackerPage` | `ErrorState` + Retry; paginate |
| `GET` | `/api/diagnostic-test/{test_id}/metadata` | **BOLA (`PAR07-GAP-02`)** — skips parent check if `doc_pid` is null | Path: `test_id*` | — | `200` → `TestMetadata` (**maps `scheduled` → `pending`, omits `scheduled_date`**) | `401`, `403`, `404`, `501` (`unsupported_*`) | `ScheduleSuccessPage` cold open / Student gate | Error state + Retry |
| `GET` | `/api/diagnostic-test/{test_id}/status` | **BOLA (`PAR07-GAP-02`)** | Path: `test_id*` | — | `200` → `{ test_id, status, created_at, student_id, exam_type, analytics_id, score }` | `401`, `403`, `404` | `TestStatusDetailSheet` (resolve `analytics_id` & score) | Poll with backoff; show raw score fallback |
| `GET` | `/api/diagnostic-test/{test_id}/results` | **BOLA (`PAR07-GAP-02`)** | Path: `test_id*` | — | `200` → `results` map (**hardcoded `65/90 = 72.2%` fallback if completed without `results`!**) | `400` (not completed), `401`, `403`, `404` | Raw score fallback only | Never fabricate scores (`PAR07-GAP-02`) |
| `GET` | `/api/diagnostic-test/{test_id}` | **BOLA (`PAR07-GAP-02`)** + **exposes `correct_answer` (P0)** | Path: `test_id*` | — | `200` → `DiagnosticTest` (lazily assembles 15 questions) | `401`, `403`, `404`, `501`, `500` | Student runner (`STU-10`); not needed by Parent UI | Parent UI must not fetch full question paper |
| `POST` | `/api/diagnostic-test/{test_id}/start` | **BOLA (`PAR07-GAP-02`)** — Parent can force-start any test | Path: `test_id*`; optional body `{ student_id? }` (must not be trusted) | — | `200` → `{ status: true, test_id, student_id, start_time, test_status: "in_progress", duration_minutes, total_questions, message }` | `400` (early/completed), `401`, `403`, `404` | Student only | Parent UI never calls |
| `POST` | `/api/diagnostic-test/{test_id}/submit` | **BOLA (`PAR07-GAP-02`)** — Parent can submit any test | Path: `test_id*` | `{ answers: {qNum: "A".."D"}, time_taken, submission_time?, student_id? }` | `200` → `results` map; spawns background analytics | `400`, `401`, `403`, `404`, `409` (duplicate) | Student only | Parent UI never calls |
| `POST` | `/api/diagnostic-test/schedule` | **Stub + broken role handling (`PAR07-GAP-05`)** | Body dict | `{ child_id*, exam_type*, scheduled_date*, test_id* }` | `201` → `{ test_id, scheduled_date, status: "scheduled", message }` (**nothing persisted!**) | `400`, `401`, `500` (`KeyError` for student) | Unused by UI | Do not use until implemented |
| `DELETE` | `/api/diagnostic-test/{test_id}` | `verify_student_access` (correct scope check!) — **but deletion commented out (`PAR07-GAP-05`)** | Path: `test_id*` | — | `200` → `SuccessResponse { message: "Test deleted successfully", data: { test_id } }` (**document NOT deleted!**) | `401`, `403`, `404`, `500` | Cancel action (hidden until fixed) | Do not show success until Firestore delete/cancel commits |
| `GET` | `/api/diagnostic-test/health` | **Shadowed by `GET /{test_id}` (`PAR07-GAP-05`)** | — | — | **Returns `404` (`test_id="health"` not found)** | `401`, `404` | Monitoring only | Move route above `/{test_id}` |
| `GET` | `/api/analytics/{analytics_id}` | Student self / linked Parent (`verify_user_access_to_student`) | Path: `analytics_id*` | — | `200` → `AnalyticsReport` (see `PAR-06`) | `401`, `403`, `404`, `500` | Result handoff (`PAR-06`) | `404` today when `testId` passed (`PAR07-GAP-01`) |

### Actual JSON Schemas

**`GET /api/diagnostic-test/student/{student_id}` → `200` (`TestMetadata`, `diagnostic_test_models.py:300-349`):**
```json
[
  {
    "test_id": "test_9f2c81a4b3d2",
    "exam_type": "JEE_MAIN",
    "student_id": "child_abc123",
    "generation_date": "2026-12-15T09:30:00Z",
    "scheduled_date": "2026-12-15T09:30:00Z",
    "start_date": null,
    "submission_date": null,
    "subject_preferences": {"Physics": 35, "Chemistry": 30, "Mathematics": 35},
    "duration_minutes": 180,
    "total_questions": 200,
    "status": "scheduled"
  }
]
```
*(`total_questions` is stored as `200` at scheduling, then derived as `15` once `sections` exist — `PAR07-GAP-04`. Flutter `TestMetadata` currently drops `scheduled_date`, `subject_preferences`, `duration_minutes`, and `total_questions`.)*

**`POST /api/onboarding/exam/select` → `201` (`ExamSelectionResponse`, `exam_models.py:203-287`):**
```json
{
  "child_id": "child_abc123",
  "exam_type": "JEE_MAIN",
  "exam_date": "2027-01-15T09:00:00Z",
  "subject_preferences": {"Physics": 35, "Chemistry": 30, "Mathematics": 35},
  "days_until_exam": 31,
  "diagnostic_test_id": "test_9f2c81a4b3d2",
  "scheduled_date": "2027-01-15T09:00:00Z",
  "created_at": "2026-12-15T09:30:00Z"
}
```
*(**Confirmed bug `PAR07-GAP-04`:** `scheduled_date` echoes `exam_date` because `exam_selections` never stores the diagnostic's actual `scheduled_date` (`now`).)*

**`GET /api/diagnostic-test/{test_id}/status` → `200` (`diagnostic_test_router.py:1257-1265`):**
```json
{
  "test_id": "test_9f2c81a4b3d2",
  "status": "completed",
  "created_at": "2026-12-15T09:30:00Z",
  "student_id": "child_abc123",
  "exam_type": "JEE_MAIN",
  "analytics_id": "analytics_test_9f2c81a4b3d2_child_abc123_1797331500",
  "score": 62.0
}
```

**`GET /api/diagnostic-test/{test_id}/results` → `200` (real graded shape, `diagnostic_test_router.py:1474-1487`):**
```json
{
  "test_id": "test_9f2c81a4b3d2",
  "student_id": "child_abc123",
  "total_score": 37,
  "total_marks": 60,
  "percentage": 61.67,
  "correct_count": 10,
  "incorrect_count": 3,
  "unattempted_count": 2,
  "section_scores": {
    "Section P - Physics": {"section_name": "Section P - Physics", "score": 11, "total_marks": 20, "correct": 3, "incorrect": 1, "unattempted": 1}
  },
  "time_taken": 5400,
  "submission_time": "2026-12-15T12:30:00Z",
  "status": "completed"
}
```
*(If `status == "completed"` but `results` is missing, the backend currently returns hardcoded `65/90 = 72.2%` — `diagnostic_test_router.py:1570-1583`. Must be replaced with recomputation or `404/409`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` sets `allow read, write: if false` for all documents. All access goes through FastAPI Admin SDK; authorization must be enforced in router/service code (currently broken on several diagnostic routes — `PAR07-GAP-02`).

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `diagnostic_tests` | `test_{12hex}` (onboarding) / `diag_{12hex}` (generate) | `test_id` (str), `student_id` & `child_id` (str), `parent_id` (str?, **missing on `diag_*` `_generate_and_persist`!**), `exam_type` (str), `scheduled_date` (ISO str?), `created_at` / `updated_at` (ISO str), `start_date` (ISO str?), `submission_time` (ISO str?), `status` (`scheduled\|pending\|in_progress\|completed\|expired\|cancelled`), `subject_preferences` & `subject_distribution` (map<str,int>), `duration_minutes` (int, default 180), `total_questions` (int, stored 200, not updated after assembly), `total_marks` (int), `instructions` (str), `metadata` (map), `sections[]` (lazy-assembled; **contains `correct_answer`**), `results` (map), `submitted_answers` (map<str,str>), `analytics_id` (str?, set by background thread) | Created by `ExamService.create_diagnostic_test` / `_generate_and_persist`; read/scanned by `/student/{id}`, `/assigned`, `/status`, `/results`; updated by `/start`, `/submit`, `PUT /exam/preferences`, `get_test` | **BOLA when `parent_id` absent (`PAR07-GAP-02`)**; Web Edit Preferences overwrites `scheduled_date` (`PAR07-GAP-03`); `DELETE` never deletes (`PAR07-GAP-05`); question-count drift `200 → 15` (`PAR07-GAP-04`) |
| `exam_selections` | `{child_id}` | `child_id`, `parent_id`, `exam_type`, `exam_date` (ISO str), `subject_preferences` (map<str,int>), `days_until_exam` (int), `diagnostic_test_id` (str), `created_at`, `updated_at` — **no `scheduled_date` field stored** | Upserted on `POST /exam/select`; updated on `PUT /exam/preferences`; read on `GET /exam/preferences` | Missing `scheduled_date` causes response to echo `exam_date` (`PAR07-GAP-04`); re-select overwrites `diagnostic_test_id`, orphaning prior pending tests (`PAR05-GAP-06`) |
| `analytics_reports` | `analytics_{test_id}_{student_id}_{epoch}` | `overview`, `subject_analysis`, `topic_analysis`, `ai_insights`, `priority_topics`, `generated_at` | Created by background thread after `/submit` or legacy backfill; read by `/api/analytics/{id}` | ID is **not** `test_id` — passing `test_id` to `/api/analytics/{id}` causes `404` (`PAR07-GAP-01`); unsorted history (`PAR06-GAP-04`) |
| `diagnostic_jobs` | `job_{12hex}` | `job_id`, `student_id`, `status`, `progress`, `current_step`, `test_id`, `error`, `created_at`, `updated_at`, `total_questions` | Written by `/generate-async`; read by `/generation/status/{job_id}` (enforces `authorize_student_target`) | Execution is synchronous inside the request despite returning `"queued"` (`diagnostic_test_router.py:364-410`) |
| `scheduled_tests` | — | — | **None** — only mentioned in commented-out code in `/schedule` (`diagnostic_test_router.py:1194-1195`) | **Do not use**; canonical store is `diagnostic_tests` |

- **Local device state (Flutter):** `ScheduleTestController` and `ScheduledTestsTrackerController` are `autoDispose` Riverpod `StateNotifier`s holding state in memory only. `ScheduleSuccessPage` relies on GoRouter `state.extra` (lost on web refresh). No offline disk cache exists for test lists.

---

## H. Flutter Implementation Specification (No Code)

- **Backend security & contract fixes first (`PAR07-GAP-01`–`05`):**
  1. **Unify authorization (`PAR07-GAP-02`):** In `diagnostic_test_router.py`, replace every ad-hoc `user_role == "parent" and ... doc_pid` check on `GET /{test_id}`, `/{test_id}/metadata`, `/{test_id}/status`, `/{test_id}/results` with `await verify_student_access(test_id, current_user)` (which resolves `doc_sid` and calls `authorize_student_target`). Restrict `POST /{test_id}/start` and `/{test_id}/submit` to the **owning Student** (`get_current_student_testing` + `doc_sid == principal.student_id`), never falling back to `request["student_id"]`. In `GET /student/{student_id}`, replace the `except Exception` `child_*` prefix fallback with `authorize_student_target(current_user, student_id)`. Remove the hardcoded `65/90 = 72.2%` fallback in `/results` (recompute from stored `submitted_answers` + `sections`, or return `404`/`409`). Strip `correct_answer` from student/parent question payloads before submission (`STU-10`).
  2. **Fix preference update side effect (`PAR07-GAP-03`):** In `ExamService.update_subject_preferences` (`exam_service.py:564-565`), **delete** the `diag_update["scheduled_date"] = ...` assignment. Target `exam_date` must never alter `diagnostic_tests.scheduled_date`.
  3. **Fix availability & question-count contract (`PAR07-GAP-04`):**
     - Persist `scheduled_date` (the diagnostic's actual availability) in `exam_selections` on create, and return `diagnostic_tests.scheduled_date` (not `exam_date`) in `ExamSelectionResponse`.
     - Stop hardcoding `total_questions: 200` on `diagnostic_tests`; either assemble sections at scheduling time so real counts are known, or leave `total_questions` null until assembled and always update it in `get_test` (`:718-725`).
     - Extend `TestMetadata` (`GET /student/{id}`) to include `analytics_id`, `score`/`percentage` (from `results.percentage`), and consistent `scheduled_date`.
  4. **Implement or retire stubs (`PAR07-GAP-05`):**
     - Implement `DELETE /{test_id}` to reject `completed`/`in_progress` (`400`) and actually delete or mark `cancelled` unsubmitted tests; implement `POST /schedule` with `get_current_parent_testing` + `authorize_student_target` or deprecate it in favor of `/exam/select`.
     - Move `GET /health` above `GET /{test_id}`.
  5. **Make `select_exam` idempotent (`PAR05-GAP-06`):** If an unsubmitted diagnostic already exists for the child, update its preferences/date (or cancel/supersede it) instead of silently stacking pending tests.
- **Flutter DTOs & data layer (`PAR07-GAP-01`, `PAR07-GAP-04`, `PAR07-GAP-06`):**
  - Extend `TestMetadata` (`child_home_dtos.dart`) with `scheduledDate`, `subjectPreferences`, `durationMinutes`, `totalQuestions`, `analyticsId`, `score`/`percentage` (run `build_runner` for `.g.dart` at implementation time).
  - Extend `ExamSelectionResponse` (`exam_dtos.dart`) with `scheduledDate`.
  - Extend `ExamRemoteDataSource` / `ExamRepository` with `getTestStatus(testId)` and (once backend is real) `cancelTest(testId)`.
- **Routing & navigation (`PAR07-GAP-01`, `PAR02-GAP-04`, `PAR07-GAP-06`):**
  - In `TestStatusDetailSheet`: resolve `analyticsId` (from `test.analyticsId` or `getTestStatus(testId)` polling) and call `context.push(AppRoutes.parentResultsDetailPath(analyticsId))`. Never call `parentResultsPath(test.testId)`.
  - In `parent_dashboard_page.dart:534`: change `AppRoutes.parentResultsPath(state.childId)` → `AppRoutes.parentResultsChildPath(state.childId)`.
  - Accept both `child_id` and `childId` in `app_router.dart:246` (and on web `ParentResultsViewerPage.tsx:33`) so cross-client links never lose child scope.
  - Replace `context.go` with `context.push` for tracker → schedule / detail → results so Android Back and browser history work naturally.
  - Make `/parent/schedule-success` carry `?child_id=&test_id=` and reload metadata on cold open instead of silently rendering `ScheduleTestPage`.
- **UI fixes (`PAR07-GAP-04`, `PAR07-GAP-06`):**
  - `ScheduleSuccessPage`: display real availability (`Available now` when `scheduledDate <= now`) and real `durationMinutes`/`totalQuestions` (or *"Question count finalized when test opens"* until backend provides it).
  - `ScheduledTestsTrackerPage` + `TestStatusDetailSheet`: display `scheduledDate` (not `generationDate`) as the availability date; format dates (`dd MMM yyyy, HH:mm`); add status/exam filters, `Load More` pagination, and completed score/% badges.
- **Student-side coordination (`STU09-GAP-01`, `STU09-GAP-03`):** Fix `TestSessionController` to use `metadata.scheduledDate` and `await` `/start` before entering the runner so server rejections (e.g., early start) are surfaced instead of ignored.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend security (P0):** Enforce `verify_student_access` / `authorize_student_target` on all `diagnostic_test_router.py` read routes; restrict `/start` & `/submit` to owning Student JWT; remove `child_*` fail-open and hardcoded `72.2%` result fallback (`PAR07-GAP-02`) | Cross-family read/start/submit attempts return `403`; missing `results` never fabricates scores | `PAR-01` |
| 2 | **Backend contract (P1):** Stop `PUT /exam/preferences` from overwriting `diagnostic_tests.scheduled_date` (`PAR07-GAP-03`); persist & return true `scheduled_date`; align `total_questions` with assembled sections; expose `analytics_id` & `score` in `TestMetadata` (`PAR07-GAP-04`, `PAR07-GAP-01`) | Editing weights never locks test; confirmation & list return real availability, counts, and `analytics_id` | Step 1 |
| 3 | **Backend lifecycle (P1):** Implement real cancel/delete for unsubmitted tests and real `POST /schedule` (or deprecate); move `/health` above `/{test_id}`; make `select_exam` idempotent for pending tests (`PAR07-GAP-05`, `PAR05-GAP-06`) | Cancel/delete persists; `/health` returns `200`; re-select doesn't stack duplicate tests | Step 1 |
| 4 | **Flutter DTOs & repository:** Extend `TestMetadata` & `ExamSelectionResponse`; regenerate JSON serializers; add `getTestStatus` & `cancelTest` to `ExamRemoteDataSource`/`ExamRepository` | Typed access to `scheduledDate`, `analyticsId`, `score`, counts | Steps 2–3 |
| 5 | **Flutter navigation & result handoff:** Fix `TestStatusDetailSheet` (`parentResultsDetailPath(analyticsId)` + pending-analytics polling) and Dashboard `View Results` (`parentResultsChildPath`); support `child_id` & `childId`; replace `context.go` with `push`; make `ScheduleSuccessPage` refresh-safe (`PAR07-GAP-01`, `PAR02-GAP-04`, `PAR07-GAP-06`) | Completed test opens its exact report (no `404`); Back/refresh work | Step 4, `PAR-06` |
| 6 | **Flutter tracker & confirmation UI:** Show real availability & question counts on `ScheduleSuccessPage`; use `scheduledDate` on tracker/sheet; add filter chips, `Load More`, score badges, and Cancel/Reschedule (with confirm dialog) (`PAR07-GAP-04`, `PAR07-GAP-06`) | Accurate, paginated, filterable parent tracker | Steps 3–5 |
| 7 | **Student eligibility coordination:** Fix `TestSessionController` `opensAt` to use `metadata.scheduledDate` and `await /start` (`STU09-GAP-01`, `STU09-GAP-03`) | Scheduled tests start only when backend allows; early-start `400` shown to student | Step 2, `STU-09` |
| 8 | **Web parity & theme:** Fix `ParentPortal.tsx` Edit Preferences payload & confirmation copy; replace `'Aarav Sharma'` fallback & hardcoded `200 Qs`; re-theme `diagnostic_tests` tab/modals to Light Lavender (`PAR07-GAP-03/04/08`) | Web & Flutter behavior match; no dark slate panels remain | Steps 2–3, Phase 5 theme |
| 9 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–8 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Parent A calls `GET /api/diagnostic-test/{testId_of_B}`, `/metadata`, `/status`, `/results` on both `test_*` and `diag_*` docs | **BOLA read (P0)** | `403 Forbidden` in all cases — even when `parent_id` is absent on the test doc (`PAR07-GAP-02`) |
| Parent A calls `POST /{testId_of_B}/start` (with and without `student_id` in body) and `POST /{testId_of_B}/submit` | **BOLA write (P0)** | `403 Forbidden`; Child B's test status, answers, and results remain **unchanged** (`PAR07-GAP-02`) |
| Unlinked Parent A calls `GET /api/diagnostic-test/student/child_{B}` while `ChildService` raises a generic exception | **Fail-open regression (P0)** | `403`/`404` — never returns Child B's tests (`PAR07-GAP-02`) |
| Completed test without `results` map is requested via `GET /{id}/results` | **No fabricated scores** | Recomputed from stored answers/sections or explicit `404`/`409` — never `65/90 = 72.2%` |
| Parent schedules diagnostic with target exam date 60 days out | **Availability contract (P1)** | `diagnostic_tests.scheduled_date <= now`; success screen says *"Your child can take this test now"* (not the exam date) (`PAR07-GAP-04`) |
| Student starts & submits scheduled test → Parent taps `View results` in `TestStatusDetailSheet` | **Result handoff (P1)** | Navigates to `/parent/results/detail/{analyticsId}` and renders that test's report — **zero `404`s** (`PAR07-GAP-01`) |
| Parent taps `View results` immediately after submit while analytics thread is still running | **Async analytics polling** | Shows *"Preparing AI report…"*, polls `/status`, then opens report once `analytics_id` appears; never routes `testId` as `analyticsId` |
| Web parent opens `Adjust Focus Preferences`, changes weights, saves | **Web lockout regression (P1)** | `diagnostic_tests.scheduled_date` is **unchanged**; student can still start immediately (`PAR07-GAP-03`) |
| Schedule & open a diagnostic test; compare confirmation, tracker before open, and tracker after open | **Question count consistency (P1)** | Identical real question count everywhere; no hardcoded `200 Questions` text when assembled test has 15 (`PAR07-GAP-04`) |
| Parent re-selects exam / schedules twice for same child | **Idempotency (P1)** | No orphaned duplicate pending tests (`PAR05-GAP-06`) |
| Parent cancels an unsubmitted test; attempts to cancel a completed test | **Lifecycle persistence (P1)** | Unsubmitted test marked `cancelled`/deleted in Firestore after confirmation; completed test rejected `400` (`PAR07-GAP-05`) |
| `GET /api/diagnostic-test/health` with valid token | **Route ordering** | `200 { status: "healthy", service: "diagnostic-test", ... }` — not `404` (`PAR07-GAP-05`) |
| Child has 25 tests; open tracker, filter `Completed`, scroll to `Load More`, tap card, press Back | **Pagination & navigation (P2)** | Filter applies server-side; page 2 loads remaining tests without duplicates; Back returns to tracker with filters intact (`PAR07-GAP-06`) |
| Cold-open `/parent/schedule-success?child_id=&test_id=` in browser & refresh | **Refresh resilience (P2)** | Reloads real test metadata; does not silently drop to blank `ScheduleTestPage` (`PAR07-GAP-06`) |
| Expired JWT / Student JWT calling `POST /api/onboarding/exam/select` or `PUT /exam/preferences` | **Auth & RBAC** | `401` (missing/expired) / `403` (student role); no test created |
| Network timeout on `getExamPreferences` during `ScheduleTestPage.init` | **Failure safety** | Error shown with Retry; does **not** silently enter create mode and spawn a duplicate test |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Web Light Lavender theme | **Responsive & A11y** | No overflow; sliders/chips ≥48 dp with semantic labels; no dark `slate-900` panels on web (`PAR07-GAP-08`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR07-GAP-01 (P1 — Completed test "View results" misroutes `testId` as `analyticsId` → `404 Analysis not found`):**
   - **Evidence:** `test_status_detail_sheet.dart:185` calls `AppRoutes.parentResultsPath(test.testId)` → `/parent/results?analyticsId={testId}` (`routes.dart:143-144`), which `app_router.dart:243-252` renders as `_ParentReportDetailView` → `GET /api/analytics/{testId}` (`404`). `TestMetadata` omits `analytics_id` even though `/submit` writes it (`diagnostic_test_router.py:1511-1514`) and `/{test_id}/status` returns it (`:1263`). Same class of bug as `PAR02-GAP-04` (`parent_dashboard_page.dart:534`) and `STU21-GAP-02`.
   - **Impact:** The primary parent journey — *schedule test → child completes → parent views results* — breaks at the final tap. Existing widget test (`scheduled_tests_tracker_page_test.dart:135-141`) only checks that the button text exists, never taps it.
2. **PAR07-GAP-02 (P0 — BOLA / broken role checks on diagnostic test read, start & submit):**
   - **Evidence:**
     - `GET /{test_id}` (`:676`), `/{test_id}/metadata` (`:780`), `/{test_id}/status` (`:1251`), `/{test_id}/results` (`:1561`) only reject when `user_pid and doc_pid and user_pid != doc_pid`. `_generate_and_persist` (`:145-159`) never writes `parent_id`, so `doc_pid` is `None` on all `diag_*` tests → any parent can read any child's metadata, status, results, and full question paper.
     - `POST /{test_id}/start` (`:1295-1319`) never checks parent ownership and falls back to `request.get("student_id")` → any parent can force-start another child's test.
     - `POST /{test_id}/submit` (`:1380, 1397-1402`) only checks `user_role == "student"` → any parent can submit arbitrary answers for any child.
     - `GET /student/{student_id}` (`:913-933`) allows any `child_*` ID when `ChildService.get_child_by_id` returns `None` or raises a non-HTTP exception.
     - `GET /{test_id}/results` (`:1570-1583`) returns hardcoded `65/90 = 72.2%` when `results` is missing on a completed test.
   - **Impact:** Cross-family privacy breach, exam sabotage (premature start / fabricated submission), and fabricated scores.
3. **PAR07-GAP-03 (P1 — Web Edit Preferences pushes diagnostic availability to target exam day):**
   - **Evidence:** `ParentPortal.tsx:788-791` always includes `exam_date` in `PUT /api/onboarding/exam/preferences`; `ExamService.update_subject_preferences` (`exam_service.py:564-565`) writes `diag_update["scheduled_date"] = parse_datetime_flexible(new_exam_date).isoformat()`; `/start` (`diagnostic_test_router.py:1327-1332`) rejects starts before `scheduled_date`.
   - **Impact:** Editing subject weights on web locks the child out of the diagnostic until the actual JEE/NEET exam day. (Flutter's `PUT` sends weights only, so it avoids this specific trigger, but remains vulnerable to legacy docs already modified on web.)
4. **PAR07-GAP-04 (P1 — Availability date & duration/question-count contract mismatches):**
   - **Evidence:**
     - `select_exam` schedules diagnostic for `now` (`exam_service.py:312-315`) but never stores `scheduled_date` in `exam_selections` (`:333-343`); `ExamSelectionResponse.scheduled_date` therefore echoes `exam_date` (`:363, 449, 593`).
     - `ScheduleSuccessPage` (`schedule_success_page.dart:39, 78-89`) and web confirmation (`ParentPortal.tsx:2573-2584`) tell parents *"Your child can take this test from {exam_date}"* (30+ days late).
     - `create_diagnostic_test` stores `total_questions: 200` (`exam_service.py:209`); Flutter (`schedule_success_page.dart:95`) and web (`ParentPortal.tsx:2527, 3015`) hardcode `180 minutes · 200 questions`; `assemble_diagnostic_test` builds **15 questions** (`diagnostic_test_factory.py:238-275`), and `get_test` (`diagnostic_test_router.py:718-725`) doesn't update `total_questions`, so tracker counts flip `200 → 15` after first open.
     - Flutter `ExamSelectionResponse` DTO omits `scheduled_date` (`exam_dtos.dart:88-124`).
   - **Impact:** Parents give children wrong instructions and wrong test expectations.
5. **PAR07-GAP-05 (P1 — `POST /schedule` & `DELETE /{test_id}` are non-persisting stubs; `/health` shadowed):**
   - **Evidence:** `POST /schedule` (`diagnostic_test_router.py:1181-1205`) has Firestore writes commented out, lacks role/ownership checks (`current_user['parent_id']` raises `KeyError` for students), and returns `201` anyway. `DELETE /{test_id}` (`:1055-1072`) has status checks and deletion commented out, returning `200 "Test deleted successfully"` without deleting anything. `GET /health` (`:1088`) is declared after `GET /{test_id}` (`:612`), so it matches `test_id="health"` and returns `404`.
   - **Impact:** Cancel/reschedule cannot work; monitoring health check is broken. *(Note: `09_STUDENT_DIAGNOSTIC_TESTS.md:75` lists `/schedule` as "Backend & Web complete" — that entry should be corrected to **stub** when `STU-09` is next revised.)*
6. **PAR07-GAP-06 (P2 — Tracker UX gaps: wrong date label, dropped DTO fields, no filters/pagination/scores, `context.go` resets, refresh fallback):**
   - **Evidence:**
     - `scheduled_tests_tracker_page.dart:185-192` & `test_status_detail_sheet.dart:113-119` label `generationDate` as `Scheduled`.
     - `TestMetadata` (`child_home_dtos.dart:29-77`) drops `scheduled_date`, `subject_preferences`, `duration_minutes`, `total_questions`, `analytics_id`; backend `TestMetadata` also omits `score`/`percentage` (web's score badge at `ParentPortal.tsx:2423-2429` therefore never renders).
     - `ScheduledTestsTrackerController` hardcodes `limit=10, offset=0` with no status filter or `Load More` UI.
     - `context.go` used for schedule/tracker/results navigation (`scheduled_tests_tracker_page.dart:113`, `schedule_test_page.dart:563`, `test_status_detail_sheet.dart:185`), resetting navigation stack.
     - `app_router.dart:334-338` renders `ScheduleTestPage` when `state.extra == null` on refresh; Flutter reads `child_id` while web uses `childId` (`app_router.dart:246` vs `ParentResultsViewerPage.tsx:33`).
   - **Impact:** Incomplete tracking for >10 tests, confusing dates, broken Back/refresh UX, and cross-client deep-link mismatch.
7. **PAR07-GAP-07 (P2 — Student eligibility & start-integrity dependencies):**
   - **Evidence:** Cross-reference `STU09-GAP-01` (`test_session_controller.dart:252-266` computes `opensAt = generationDate + 1d` instead of `metadata.scheduledDate`, falsely locking immediate tests for 24h) and `STU09-GAP-03` (`:339-344` calls `unawaited(_repository.startTest(...))`, ignoring backend `400` rejections).
   - **Impact:** Parent-scheduled tests appear locked for 24h on Flutter, or open locally even when the backend rejects the start.
8. **PAR07-GAP-08 (P3 — Dark web styling, hardcoded child-name fallback & missing RBAC/handoff tests):**
   - **Evidence:** Web `ParentPortal.tsx` diagnostic tab & modals use `bg-slate-900`, `bg-slate-950`, `text-white` (`:2221-2466, 2471-3040`); hardcoded `'Aarav Sharma'` fallback (`:2388, 2495`); `POST /generate-async` runs synchronously while returning `"queued"` (`diagnostic_test_router.py:364-410`). Neither `test_phase0_security_data_integrity.py` nor `test_phase3_parent_portal.py` tests `/api/diagnostic-test/*` cross-parent RBAC; Flutter tracker test never taps `View results`.
   - **Impact:** Inconsistent Light Lavender theme on web and undetected P0/P1 regressions.

### Recommendations (Not Confirmed Bugs)
- **Separate "Target Exam Profile" from "Diagnostic Assessment":** Long-term, decouple `exam_selections` (target exam/date/weights) from individual `diagnostic_tests` so parents can schedule multiple diagnostic checkpoints (e.g., Baseline → Mid-prep → Final) without overwriting exam profile state.
- **Return a lightweight `TestSummary` projection:** Include `analytics_id`, `score`, `percentage`, `scheduled_date`, `duration_minutes`, and `total_questions` directly in `GET /student/{id}` so the tracker never needs N+1 `/status` calls.
- **Use a transactional status state machine:** Enforce `scheduled/pending → in_progress → completed` (plus `cancelled`/`expired`) server-side with Firestore transactions on `/start` and `/submit` so concurrent requests cannot double-start or race the background analytics trigger.
