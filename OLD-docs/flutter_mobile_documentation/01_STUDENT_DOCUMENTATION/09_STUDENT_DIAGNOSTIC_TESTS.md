# Student Module — Diagnostic Tests (`Diagnostic Tests`)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Diagnostic Tests (Assigned Tests Hub, Scheduling, Eligibility, Instructions & Declarations, Submission Receipt) |
| **Persona** | Student |
| **Module ID** | `STU-09` |
| **Priority** | **P0** |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-04` (`04_STUDENT_ACADEMIC_PROFILE.md`); hands off to `STU-10` (Test Taking runner) and `STU-11` (`My Test Results & Analytics`) |
| **Current implementation status** | **Backend:** Fully implemented (canonical `diagnostic_test_router.py` — 14 routes; legacy `test_management_router.py` unmounted) · **Web:** Fully implemented (`StudentTestsAndCbt.tsx`, `ParentPortal.tsx` Diagnostic Tests tab) · **Flutter:** **Partially implemented** (`ChildTestsHubPage`, `ChildTestInstructionsPage` with 4 declarations & eligibility states, `TestSessionController` with 409-safe submit; **blocks new tests for 24h via `generationDate + 1d` ignoring `scheduledDate`**, **countdown pauses on app close**, **fire-and-forget `/start`**, **no pagination beyond 10 tests**) |
| **Source files analysed** | `Backend/routers/diagnostic_test_router.py`, `Backend/models/diagnostic_test_models.py`, `Backend/services/{exam_service,diagnostic_test_factory,test_validator}.py`, `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx`, `Android_App/lib/features/child/presentation/pages/{child_tests_hub_page,child_test_instructions_page,child_submission_status_page}.dart`, `Android_App/lib/features/child/presentation/controllers/test_session_controller.dart`, `Android_App/lib/features/child/data/datasources/{diagnostic_test_remote_data_source,test_local_data_source}.dart`, `Android_App/lib/features/child/data/repositories/diagnostic_test_repository_impl.dart`, `Android_App/lib/features/child/data/dto/diagnostic_test_dtos.dart`, `Android_App/lib/features/child/presentation/providers/diagnostic_test_providers.dart` |

---

## B. Module Purpose

- **Why it exists:** Manages the complete lifecycle of syllabus-diagnostic assessments assigned to a student — from parent scheduling/generation, through the student's `Diagnostic Tests` hub, eligibility checks, instructions & integrity declarations, to starting/resuming the attempt and reaching the submission receipt.
- **Problem it solves:** Ensures students only start eligible tests at the right time, understand the marking scheme and rules before the timer starts, never submit twice, and can hand off cleanly to AI analytics.
- **Who uses it:** Authenticated students (parents schedule and track tests; students take them).
- **Expected outcome:** Assigned tests open exactly when scheduled, completed tests route to results, in-progress tests resume without pausing the exam clock, and submissions are duplicate-safe.

---

## C. Existing Application Analysis

### C.1 Canonical Backend (`Backend/routers/diagnostic_test_router.py`)
- **Generation:**
  - `POST /api/diagnostic-test/generate` (`201`, synchronous — may take 2–3 min; rate limit **1 test per student per hour**).
  - `POST /api/diagnostic-test/generate-async` (`202` → `job_id`) + `GET /generation/status/{job_id}` (poll every 5–10s until `completed` or `failed`).
- **Discovery:**
  - `GET /api/diagnostic-test/assigned?student_id=` (`lines 510-611`): returns tests scheduled by parent for the student (forces `student_id` from token for students).
  - `GET /api/diagnostic-test/student/{student_id}?status=&limit=10&offset=0` (`lines 844-999`): reverse-chronological list (`List[TestMetadata]`).
- **Details & eligibility:**
  - `GET /{test_id}` → `DiagnosticTest` (`metadata`, `instructions`, `sections[]`, `total_marks`, `duration_minutes`).
  - `GET /{test_id}/metadata` → `TestMetadata` (`test_id`, `exam_type`, `student_id`, `generation_date`, `start_date`, `submission_date`, `scheduled_date`, `subject_preferences`, `duration_minutes`, `total_questions`, `status`).
  - `GET /{test_id}/status` → status dictionary from `diagnostic_tests/{test_id}`.
- **Lifecycle:**
  - `POST /{test_id}/start` (body `{"student_id": ...}`) → records `start_date` / `in_progress`.
  - `POST /{test_id}/submit` → grades & stores `test_submissions`; **duplicate submissions return `409 Conflict`**.
  - `GET /{test_id}/results` → persisted results only.
- **Scheduling & deletion:**
  - `POST /api/diagnostic-test/schedule` (`201`, parent schedules date/time → `scheduled_tests` + `diagnostic_tests`).
  - `DELETE /{test_id}` — only unsubmitted tests (`completed` cannot be deleted).
  - `GET /api/diagnostic-test/health` (OPEN).

### C.2 Existing Flutter Screens & State Machine
- **`ChildTestsHubPage`** (`/child/tests`, `child_tests_hub_page.dart`):
  - Quick actions: `Build Custom Test` → `/child/tests/custom/step1`; `Join Homework` → `/child/homework/join`.
  - `Assigned Diagnostic Tests` list via `childHomeRepositoryProvider.getStudentTests(studentId)` (default `limit = 10`, `offset = 0`; **no load-more**).
  - Completed → insights icon → `childResultsPath(testId)`; Upcoming (`pending | scheduled | in_progress`) → play icon → `childTestInstructionsPath(testId)`.
- **`TestSessionController`** (`test_session_controller.dart`, family provider keyed by `testId`):
  - `init(testId)` (`lines 184-302`):
    1. Checks `_localDataSource.isSubmitted(testId)` → `submitted` (fetches results).
    2. Fetches `/metadata`; maps `TEST_UNAVAILABLE_BACKEND_PENDING` → `unavailableBackendPending`.
    3. If `submissionDate != null` or `status == 'completed'` → `ineligibleCompleted`.
    4. If `cancelled`/`expired` → `ineligibleGeneric`.
    5. **Scheduling gate (bug):** Computes `opensAt = generationDate + 1 day` (`lines 252-266`) — ignores `metadata.scheduledDate`.
    6. Fetches full `/api/diagnostic-test/{id}`; checks local in-progress blob → `instructions` (`hasSavedProgress`).
  - **4 mandatory declarations:** `declarationNonCheating`, `declarationDevice`, `declarationTiming`, `declarationGuardian` (`allDeclarationsChecked` must be true before Start).
  - `startTest(resume:)` (`lines 322-357`): restores `savedBlob.remainingSeconds` on resume; on fresh start clears local blob and fires `unawaited(_repository.startTest(...))`.
  - **Countdown:** Saves `remainingSeconds` every 30s and on answer select — **does not persist an absolute `deadlineAt`**, so closing the app pauses the timer.
  - `submitTest()` (`lines 428-487`): maps answers to `Map<String, String>` keyed by `questionNumber`, sends `timeTaken`; on **`409` / `ALREADY_SUBMITTED`** marks submitted locally, fetches `/results`, and transitions to `submitted`; on other errors → `submissionFailed` (answers preserved locally).
- **`ChildTestInstructionsPage`** (`/child/tests/:testId/instructions`):
  - Renders distinct states for `loading` (skeletons), `unavailableBackendPending`, `ineligibleCompleted`, `ineligibleNotYetAvailable`, `ineligibleGeneric`, and `instructions` (key facts: minutes, questions, total marks, marking scheme, 4 declaration checkboxes, `Start Test?` confirmation dialog).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Assigned Diagnostic Tests Hub | List assigned tests + CTG/Homework shortcuts | Open Tests tab / pull-to-refresh | Upcoming & completed tests with status pills | Partially implemented | `GET /api/diagnostic-test/assigned`, `/student/{id}` | Student self | Only first 10 tests loaded (`limit = 10`, no pagination) |
| Parent Test Scheduling | Schedule diagnostic for date/time | Parent sets schedule | Appears in student's hub; locked until `scheduled_date` | Backend & Web complete | `POST /api/diagnostic-test/schedule` | Parent JWT | Student client ignores `scheduled_date` (STU09-GAP-01) |
| Async Test Generation | Generate full diagnostic in background | Parent triggers generate-async | Poll job status until `completed` | Backend & Web complete | `/generate-async`, `/generation/status/{job_id}` | Parent JWT | 1 test/student/hour rate limit |
| Eligibility Gate | Block completed, cancelled, expired, or future tests | Open test instructions | Shows exact reason + `opensAt` when scheduled in future | **Broken / inconsistent** | `GET /{test_id}/metadata` (`scheduled_date`) | Assigned student | Uses `generationDate + 1d` instead of `scheduledDate` → 24h false lock (STU09-GAP-01) |
| Instructions & Marking Scheme | Show duration, count, marks, `+4/-1` scheme | Read before starting | Accurate facts from `DiagnosticTest` | Fully implemented | `GET /{test_id}` | Assigned student | — |
| 4 Integrity Declarations | Non-cheating, device, timing, guardian checkboxes | Check all 4 boxes | Start button enabled only when all 4 checked | Fully implemented | Client gate + `/start` | Student | — |
| Start / Resume Attempt | Begin timer or restore saved answers | Confirm `Start Test?` / Resume | Calls `/start`; restores draft without pausing clock | **Partially implemented** | `POST /{test_id}/start` | Student self | `/start` fire-and-forget; clock pauses when app closed (STU09-GAP-02, 03) |
| Duplicate-Safe Submission | Submit once; reconcile `409` | Submit / auto-submit at 0 | `200` or `409` → fetch persisted results → receipt | Fully implemented | `POST /{test_id}/submit`, `GET /results` | Student self | — |
| Delete Unsubmitted Test | Remove unwanted pending test | Swipe/tap Delete | Deletes only non-completed tests | Backend ready; Flutter missing | `DELETE /{test_id}` | Student self | Not exposed in Flutter hub |

---

## E. Screen-by-Screen Documentation

### E.1 `ChildTestsHubPage` (`/child/tests`) — `Diagnostic Tests`
1. **Screen name & purpose:** `ChildTestsHubPage` — entry point for `Diagnostic Tests`, Custom Test Generator, and Homework Join.
2. **Entry point:** `ChildShellPage` tab 3 (`Tests`).
3. **Navigation destinations:**
   - `Build Custom Test` → `/child/tests/custom/step1` (`STU-08`).
   - `Join Homework` → `/child/homework/join` (`STU-08`).
   - Upcoming test → `/child/tests/{testId}/instructions`.
   - Completed test → `/child/results/{testId}` (`ChildSubmissionStatusPage` → analytics).
4. **UI layout:**
   - `AppBar`: `Diagnostic Tests` (preserve approved name; currently `My Tests` in Flutter).
   - Quick-action row (2 buttons).
   - Filter chips: `All`, `Upcoming`, `Completed` (proposed).
   - Test cards: exam name, scheduled date/time, duration, question count, `StatusPill` (`Scheduled`, `In Progress`, `Completed`, `Expired`, `Cancelled`), trailing action icon.
   - `Load More` when `tests.length < totalCount`.
5. **Buttons & actions:** Refresh, Open Instructions, View Results, Load More.
6. **Loading state:** `SkeletonLoader` cards.
7. **Empty state:** `EmptyState('No Tests Assigned', 'Your parent has not scheduled any diagnostic tests yet.')` + `Build Custom Test` CTA.
8. **Error state:** `ErrorState('Unable to Load Tests', message, onRetry: _load)`.
9. **Responsive & accessibility:** 1-column phone / 2-column tablet cards; `Semantics(button: true, label: "{exam} diagnostic test, {status}, scheduled {date}")`; icon buttons have tooltips + ≥48dp targets.
10. **API calls:** `GET /api/diagnostic-test/assigned?student_id={id}` (or `/student/{id}?limit=20&offset=0`).
11. **Permissions:** Student JWT (self only).

### E.2 `ChildTestInstructionsPage` (`/child/tests/:testId/instructions`)
1. **Purpose:** Verify eligibility, present test facts, collect 4 integrity declarations, and start/resume.
2. **Entry point:** Hub play button, Dashboard test card, or deep link.
3. **Navigation destinations:** Start/Resume → `/child/tests/{testId}/runner` (`STU-10`); Back → `/child/tests` (currently hardcoded to `/child/dashboard` at line 90 — improve to `context.pop()` fallback).
4. **UI layout (active `instructions` state):**
   - Header card: exam type, `ID: {testId}`, `Diagnostic Assessment`, fact chips (`{duration} Minutes`, `{count} Questions`, `{totalMarks} Total Marks`, `Scheme: +4 / -1`).
   - `Incomplete Attempt Detected` resume card (if `hasSavedProgress`) with `Resume Test` & `Start Fresh` (with discard confirmation).
   - `DiagnosticTest.instructions` rich text + marking scheme.
   - 4 declaration checkboxes (non-cheating, stable device/power, uninterrupted timing/auto-submit consent, guardian awareness).
   - Primary `Start Test` button (enabled only when `allDeclarationsChecked`).
5. **Eligibility gate states:**
   - `ineligibleNotYetAvailable`: shows `opensAt` in local timezone — **must use `metadata.scheduledDate`** when present (fallback to `generationDate` only if backend has no schedule).
   - `ineligibleCompleted`: "Already completed" → View Results CTA.
   - `ineligibleGeneric` (cancelled/expired): reason + Back.
   - `unavailableBackendPending`: honest service-unavailable message + Retry.
6. **Validation:** `allDeclarationsChecked == true` required before opening `Start Test?` dialog.
7. **Start flow:** `GlassDialog` (`Start Test?` — timer starts immediately) → `await controller.startTest(resume: false)` (**await `/start` success** or handle offline explicitly) → `context.go(runnerPath)`.
8. **Responsive & accessibility:** Checkbox tiles ≥48dp with semantic labels; error/empty states announced via `liveRegion`.

### E.3 `ChildSubmissionStatusPage` (`/child/tests/:testId/submission` & `/child/results/:testId`)
1. **Purpose:** Confirm receipt of a submitted diagnostic test and hand off to AI analysis.
2. **Layout:** Success icon + `Test Submitted Successfully`, submission timestamp, attempted/unattempted summary (from `TestResults`), `View My Test Results & Analytics` button.
3. **Navigation:** Triggers/polls `POST /api/analytics/generate` → `/child/analytics/processing/{testId}` (`STU-11`).
4. **States:** Already-submitted receipt on re-entry (`init` step 1); `ErrorState` if results fetch fails after `409` reconciliation.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/diagnostic-test/assigned` | Student JWT (forced self) / Parent (linked) | `student_id?` | `200` assigned test list | `401`, `403` | `ChildTestsHubPage` | `ErrorState` + retry |
| `GET` | `/api/diagnostic-test/student/{student_id}` | Student self / linked parent | `status?`, `limit` (1–100), `offset` | `200 List<TestMetadata>` | `401`, `403`, `422` | `ChildTestsHubPage` | Keep cached list + retry |
| `GET` | `/api/diagnostic-test/{test_id}/metadata` | Assigned student / linked parent | Path `test_id` | `200 TestMetadata` (`scheduled_date`, `generation_date`, `status`, `submission_date`, …) | `401`, `403`, `404`, `422` (`unsupported_*`) | `ChildTestInstructionsPage` | Map eligibility state; never start ineligible test |
| `GET` | `/api/diagnostic-test/{test_id}` | Assigned student / linked parent | Path `test_id` | `200 DiagnosticTest` (`sections[]`, `instructions`, `duration_minutes`, `total_marks`) | `401`, `403`, `404` | `ChildTestInstructionsPage` | `ErrorState` + retry |
| `POST` | `/api/diagnostic-test/{test_id}/start` | Student JWT (self) | `{ "student_id": "<own_id>" }` | `200 { status, start_time / start_date, ... }` | `400`, `401`, `403`, `404`, `409` | `ChildTestInstructionsPage` | **Await response** before entering runner (or explicit offline mode); on `409` refresh metadata |
| `POST` | `/api/diagnostic-test/{test_id}/submit` | Student JWT (self) | `{ test_id, student_id, answers: Map<String,String>, time_taken, submission_time }` | `200 TestResults` | **`409` duplicate**, `400`, `401`, `403`, `422` | `ChildTestRunnerPage` → `ChildSubmissionStatusPage` | On `409` → fetch `/results`; other errors → `submissionFailed` + local retry |
| `GET` | `/api/diagnostic-test/{test_id}/results` | Assigned student / linked parent | Path `test_id` | `200 TestResults` | `401`, `403`, `404` | `ChildSubmissionStatusPage` | Retry fetch |
| `GET` | `/api/diagnostic-test/{test_id}/status` | Assigned student / linked parent | Path `test_id` | `200` status map | `401`, `403`, `404` | Pre-submit check / resume | Refresh eligibility |
| `POST` | `/api/diagnostic-test/schedule` | **Parent JWT** | Schedule payload (`student_id`, `scheduled_date`, `exam_type`, …) | `201` scheduled test | `401`, `403`, `422`, `429` (1/hr) | Parent `ScheduleTestPage` | Never called by Student UI |

> Exact `TestSubmissionRequest` / `TestStartResponse` / `TestResults` Dart fields: `Android_App/lib/features/child/data/dto/diagnostic_test_dtos.dart`; backend Pydantic models: `Backend/models/diagnostic_test_models.py`.

```mermaid
flowchart TD
    A["Open Diagnostic Tests Hub"] --> B["GET /assigned (or /student/{id})"]
    B --> C["Tap Upcoming / Scheduled Test"]
    C --> D["init(testId): check local submitted → GET /metadata"]
    D --> E{Eligibility}
    E -- "Completed / submission_date set" --> F["Already Completed → View Results"]
    E -- "Cancelled / Expired" --> G["Ineligible Error"]
    E -- "scheduled_date in future" --> H["Not Yet Available (shows scheduled_date)"]
    E -- "Eligible" --> I["GET /{test_id} → Instructions + 4 Declarations"]
    I --> J{"All 4 declarations checked?"}
    J -- No --> I
    J -- Yes --> K["Confirm Start Test? → await POST /{test_id}/start"]
    K --> L["Fullscreen CBT Runner (STU-10) with absolute deadlineAt"]
    L --> M["Submit (manual or timer = 0)"]
    M --> N{Submit response}
    N -- "200" --> O["Mark submitted locally → Submission Receipt"]
    N -- "409 Conflict" --> P["Fetch GET /results → Submission Receipt"]
    N -- "Network / 500" --> Q["submissionFailed → keep local draft → Retry"]
```

---

## G. Database Documentation

| Collection | Verified fields | Operation | Ownership |
|---|---|---|---|
| `diagnostic_tests/{test_id}` | `test_id`, `student_id`, `parent_id`, `exam_type`, `generation_date`, `scheduled_date`, `start_date`, `submission_date`, `status` (`pending\|scheduled\|in_progress\|completed\|expired\|cancelled`), `sections[]`, `duration_minutes`, `total_marks` | Read on hub/metadata/test; `start_date`/`status` updated on `/start`; `submission_date`/`completed` on `/submit` | Assigned student & linked parent read; server writes lifecycle |
| `scheduled_tests` | Scheduled slot metadata created by parent | Written by `POST /schedule`; read by `/assigned` | Parent creates; student reads own |
| `test_submissions` | `test_id`, `student_id`, `answers`, `time_taken`, `submission_time`, `score` | Written once on `/submit` (duplicates → `409`) | Student self; parent read-only |
| Local device (`TestLocalDataSource` via `SharedPreferences`) | `isSubmitted(testId)`, `saveSubmittedAnswers`, `TestProgressBlob(testId, answers, flagged, remainingSeconds / proposed deadlineAt)` | Draft recovery & duplicate-submit guard | Device-local per `testId` + student |

---

## H. Flutter Implementation Specification (No Code)

- **Fix eligibility scheduling gate (`TestSessionController.init`, lines 252–266):**
  - Parse `metadata.scheduledDate` first; only apply a time gate if `scheduledDate != null && nowUtc.isBefore(scheduledDate.toUtc())` → `ineligibleNotYetAvailable(opensAt: scheduledDate)`.
  - Do **not** add `+1 day` to `generationDate` (backend `ExamService.select_exam` schedules for immediate availability).
- **Fix countdown integrity (`STU09-GAP-02`):**
  - Add `deadlineAt` (UTC ISO string) to `TestProgressBlob` in `test_local_data_source.dart`.
  - On `startTest(resume: false)`, set `_deadlineAt = nowUtc.add(Duration(seconds: totalDurationSeconds))` and persist it.
  - On `startTest(resume: true)`, compute `remaining = _deadlineAt.difference(nowUtc).inSeconds`; if `<= 0`, immediately call `submitTest()` instead of restoring stale `remainingSeconds`.
- **Await `/start`:** In `startTest(resume: false)`, `await _repository.startTest(...)` before setting `status = inProgress` (show inline error on failure; if offline-start is desired, make it an explicit queued state rather than silent fire-and-forget).
- **Paginate `ChildTestsHubPage`:** Add `offset`/`limit = 20` + `Load More` using `DiagnosticTestRepository` (or extend `ChildHomeRemoteDataSource.getStudentTests`).
- **Align naming:** Set hub `AppBar` title to `Diagnostic Tests`; back button on instructions uses `context.pop()` with fallback to `/child/tests`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Replace `generationDate + 1 day` gate with `metadata.scheduledDate` check in `TestSessionController.init()` | Newly generated immediate tests open right away; future-scheduled tests lock until `scheduled_date` | `STU-01` |
| 2 | Add `deadlineAt` to `TestProgressBlob` & compute remaining seconds from wall clock on resume | Closing/reopening app never extends test time; expired draft auto-submits | Step 1 |
| 3 | Await `POST /{test_id}/start` before entering runner (handle `403`/`409`/network errors) | Runner never starts on an unauthorized/failed start | Step 1 |
| 4 | Add `limit=20` / `offset` pagination + Upcoming/Completed filter chips to `ChildTestsHubPage` | Students with >10 tests can browse full history | Step 1 |
| 5 | Update hub title to `Diagnostic Tests` & instructions back navigation to `pop()` | Approved display name preserved; natural back stack | Step 1 |
| 6 | Verify `ineligibleCompleted` & `submitted` states link directly to results | Completed tests never re-enter runner | Step 1 |
| 7 | Verify `submissionFailed` retry reuses preserved `answersPayload` | Retry after reconnect succeeds without data loss | Step 2 |
| 8 | Apply Light Lavender Luxury theme, tablet 2-column hub & semantics | Visual parity with web; AA contrast; ≥48dp targets | Phase 5 theme |
| 9 | Execute eligibility, clock-integrity, 409-idempotency & RBAC tests (§J) | All §J criteria pass | Steps 1–8 |
| 10 | Hand off verified runner behavior to `STU-10` & analytics handoff to `STU-11` | Consistent exam-to-results pipeline | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Parent completes onboarding (immediate diagnostic generated) → Student opens test | Regression (P1) | Test is **eligible immediately** — no 24h "Not yet available" lock |
| Parent schedules diagnostic for tomorrow | Scheduled gate | Instructions show "Not yet available" with tomorrow's local date/time; Start button hidden |
| Completed test tapped from hub | Negative / RBAC | Shows "Already completed" + View Results; never enters runner |
| Cancelled or expired test opened via deep link | Negative | Shows reason (`Test is cancelled/expired`); Start blocked |
| Student opens another student's `test_id` | RBAC | Backend returns `403`; UI shows permission error |
| Start without checking all 4 declarations | Validation | Start button disabled until all 4 boxes checked |
| Confirm Start → `/start` returns `403`/`500` | API failure | Runner does **not** start; error shown on instructions page |
| Start test → close app for 5 minutes → resume | Clock integrity | Countdown resumes with **5 minutes less** (absolute `deadlineAt`), not paused |
| Close app until after `deadlineAt` → reopen | Auto-submit | Submits automatically on restore using saved answers |
| Submit test twice (double-tap / retry after timeout) | Idempotency | Second call receives `409` → fetches `/results` → shows single Submission Receipt |
| Submit offline → tap Retry after reconnect | Network failure | `submissionFailed` preserves answers; retry submits successfully |
| Student has 25 diagnostic tests | Pagination | Hub loads 20 initially; Load More fetches remaining 5 |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | Declaration tiles & fact chips wrap cleanly; semantics announced |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU09-GAP-01 (P1 — false 24-hour eligibility lock):**
   - **Evidence:** `test_session_controller.dart:252-266` computes `opensAt = generationDate + 1 day` and ignores `metadata.scheduledDate`, while `ExamService.select_exam` (`exam_service.py:312-315`) schedules new diagnostic tests for **immediate availability (`now`)**.
   - **Impact:** Newly generated diagnostic tests are blocked in Flutter for 24 hours even though the backend allows starting them immediately; conversely, future `scheduled_date` values are ignored.
2. **STU09-GAP-02 (P1/P2 — countdown pauses on app close):**
   - **Evidence:** `test_session_controller.dart:332,374-376` persists relative `remainingSeconds` every 30s instead of an absolute `deadlineAt` (unlike `CtgController`, which persists `deadlineAt`).
   - **Impact:** Closing the app pauses the diagnostic exam timer, compromising timed-test integrity.
3. **STU09-GAP-03 (P2 — fire-and-forget `/start`):** `test_session_controller.dart:339-344` calls `unawaited(_repository.startTest(...))`, so the runner starts even if the backend rejects the start.
4. **STU09-GAP-04 (P2 — hub pagination & naming):** `ChildTestsHubPage` loads only the first 10 tests (`limit = 10` default in `child_home_remote_data_source.dart:10`) with no Load More, and titles the screen `My Tests` instead of the approved `Diagnostic Tests`.
5. **STU09-GAP-05 (P3 — unmounted legacy router):** `test_management_router.py` duplicates `/start`, `/submit`, `/results`, `/status` and is intentionally unmounted in `main.py` (GAP-013). Mobile must use only `diagnostic_test_router.py`.

### Recommendations (Not Confirmed Bugs)
- Align `TestSessionController` draft storage with `CbtLocalStore`'s `deadlineAt` + `ownerId` pattern so both exam runners share identical clock-integrity and shared-device guarantees.
- Surface `DELETE /api/diagnostic-test/{test_id}` only on unsubmitted `pending` tests if product wants students to clear accidental duplicates.
