# Student Module — Test Taking (Fullscreen CBT Runner & Submission)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Test Taking (Fullscreen NTA CBT Runner, Local Drafts, Palette, Auto-Submit & Submission Status) |
| **Persona** | Student |
| **Module ID** | `STU-10` |
| **Priority** | **P0** |
| **Dependencies** | `STU-09` (`09_STUDENT_DIAGNOSTIC_TESTS.md` — eligibility & instructions); hands off to `STU-11` (`My Test Results & Analytics` via `AiProcessingStatusPage`); shares stateless CBT widgets with `STU-08` (CTG runner) |
| **Current implementation status** | **Backend:** **Broken / insecure** — `GET /api/diagnostic-test/{test_id}` **exposes `correct_answer` for every question** to students (`STU10-GAP-01`, **P0**); `/start`, `/submit` (409 on duplicate), `/results` work · **Web:** Fully implemented (`StudentTestsAndCbt.tsx`) · **Flutter:** **Partially implemented** (`ChildTestRunnerPage` + `TestSessionController` + `TestLocalDataSource` + `ChildSubmissionStatusPage` work, but **completed tests opened on a fresh device show "No submission in progress"** (`STU10-GAP-02`, P1), **clock pauses on app close** (`STU09-GAP-02`), **multi-correct unsupported** (Gap #4), **1s `liveRegion` timer spam** (`STU10-GAP-04`), **drafts in unencrypted `SharedPreferences`**) |
| **Source files analysed** | `Backend/routers/diagnostic_test_router.py`, `Backend/models/diagnostic_test_models.py`, `Backend/services/diagnostic_test_factory.py`, `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx`, `Frontend_Website/src/components/glass/TestQuestionCard.tsx`, `Android_App/lib/features/child/presentation/pages/{child_test_runner_page,child_submission_status_page}.dart`, `Android_App/lib/features/child/presentation/controllers/test_session_controller.dart`, `Android_App/lib/features/child/data/datasources/test_local_data_source.dart`, `Android_App/lib/features/child/data/dto/diagnostic_test_dtos.dart`, `Android_App/lib/core/design_system/components/{test_question_card,glass_bottom_sheet,glass_dialog}.dart`, `Android_App/lib/router/app_router.dart` |

---

## B. Module Purpose

- **Why it exists:** Provides a distraction-free, fullscreen Computer-Based Test (CBT) environment for diagnostic assessments — single-question `PageView`, live countdown, flag-for-review, question palette, MCQ & numerical inputs, auto-save, auto-submit at zero, and duplicate-safe submission reconciliation.
- **Problem it solves:** Simulates real JEE/NEET CBT conditions while protecting in-progress answers against accidental exits, process death, and network failures.
- **Who uses it:** Authenticated students taking assigned diagnostic tests (fullscreen route outside `ChildShellPage`).
- **Expected outcome:** Students complete timed tests with zero answer loss, honest eligibility/submission states on any device, and **zero exposure of answer keys** in client payloads.

---

## C. Existing Application Analysis

### C.1 Backend Test Delivery & Security (`diagnostic_test_router.py:638-735`)
- **Ownership check:** Verifies `student_id` matches `doc_sid` for students (`403 Access denied: Students can only access their own tests`) and `parent_id` matches `doc_pid` for parents (`403`).
- **Capability gate:** `test_id.startswith("unsupported_")` → `501`.
- **Sections:** Returns saved `sections` from `diagnostic_tests/{test_id}` or calls `assemble_diagnostic_test(...)` and persists sections.
- **P0 Security flaw (`STU10-GAP-01`):**
  - `Question.correct_answer` is a **required** field (`diagnostic_test_models.py:384`).
  - `get_test()` returns `DiagnosticTest(**test_data)` / `diag` **without stripping `correct_answer`** (and the decorator at line 612 declares no `response_model` exclusion).
  - Contrast with `/api/cpyqb/questions` (answer-free) and `/api/study-materials/material/{id}` (`include_answers=False`).
  - Flutter's `Question` DTO (`diagnostic_test_dtos.dart:75-77`) deserializes `correct_answer` with the comment *"client MUST NOT display or utilize"* — meaning live answer keys travel over the wire to the student's device.

### C.2 Existing Flutter Runner (`ChildTestRunnerPage`, `/child/tests/:testId/runner`)
- **Fullscreen shell:** Route is outside `ChildShellPage`; `PopScope(canPop: false)` intercepts back/close with `_showExitConfirmation` (`Submit & Exit` / `Continue Test`).
- **App bar:**
  - Countdown text (`HH:MM:SS` or `MM:SS`, tabular figures, turns rose `< 300s`), wrapped in `Semantics(liveRegion: true, ...)` — **announces every second** to screen readers (`STU10-GAP-04`).
  - `LinearProgressIndicator` (`remainingSeconds / totalDurationSeconds`).
  - Flag toggle (`flag` / `flag_outlined`) + Question Palette button.
- **Question area:**
  - `PageView.builder` across `state.allQuestions`; `SingleChildScrollView` per question.
  - `single_correct` → `TestQuestionCard` (options `A–D` mapped to `selectedOptionIndex`).
  - `numerical` / `integer` → `_NumericalQuestionCard` (`TextInputType.numberWithOptions(decimal: true, signed: true)`).
  - `multiple_correct` (or unknown) → honest warning card: *"Multiple-answer questions are not supported by the current submission format (Gap #4)."*
- **Question Palette bottom sheet:** 5-column grid with Answered / Flagged / Unanswered legend; tapping a number pops the sheet and animates `PageController` to that page.
- **Footer:** `Previous` (disabled on Q1), `Next` (pages 1..N-1), `Submit Test` (last page) → `_showSubmitConfirmation` summary dialog (Answered / Unanswered / Flagged / Time taken).
- **Auto-navigation:** When `status` becomes `submitting`, `submitted`, or `submissionFailed`, navigates to `/child/tests/:testId/submission`.

### C.3 Local Draft Storage (`test_local_data_source.dart`)
- Uses `SharedPreferences` keys: `test_in_progress_{testId}` (`TestProgressBlob`: `answers`, `flagged`, `remaining_seconds`, `updated_at`), `submitted_{testId}`, `submitted_answers_{testId}`.
- **Not owner-scoped** by `student_id` (unlike `CbtLocalStore`) and **not encrypted**.
- Saves every 30s and on each answer/flag change; **pauses when app is closed** (`STU09-GAP-02`).

### C.4 Submission Status (`ChildSubmissionStatusPage`, `/child/tests/:testId/submission` and `/child/results/:testId`)
- **Confirmed P1 bug (`STU10-GAP-02`):**
  - `ChildTestsHubPage` routes completed tests to `/child/results/:testId` → `ChildSubmissionStatusPage`.
  - On a fresh device/reinstall, `submitted_{testId}` is absent locally, so `TestSessionController.init()` fetches metadata, sees `status == 'completed'`, and sets `status = ineligibleCompleted` (`test_session_controller.dart:236-239`).
  - `ChildSubmissionStatusPage`'s `switch` has **no `ineligibleCompleted` branch** → falls into `_` (`lines 63-84`) and displays **"No submission in progress."** instead of fetching `/results`!
- **Working states:**
  - `submitting` → `_SubmissionInProgressView`.
  - `submissionFailed` → `_SubmissionFailedView` (`Retry Submission`, `Exit to Dashboard`).
  - `submitted` → `_SubmissionResultView` (`ResultCard` with percentage ring, Correct/Incorrect/Unattempted summary boxes, per-section breakdown, `Continue to Analytics` → `/child/analytics/processing/{testId}`, `Back to Dashboard`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Secure Question Delivery | Fetch test sections without answer keys | Open runner | Questions + options + marks only; **no `correct_answer`** | **Broken / insecure (P0)** | `GET /api/diagnostic-test/{test_id}` | Assigned student | `correct_answer` exposed in payload (STU10-GAP-01) |
| Single-Correct MCQ | A–D option selection | Tap option | Saves key (`"A"`..`"D"`) immediately to local draft | Fully implemented | `TestQuestionCard` | Student self | Plain `Text` stem in `TestQuestionCard` (verify LaTeX rendering) |
| Numerical / Integer Input | Signed decimal numeric entry | Type number | Saves trimmed string (`"42"`, `"-3.14"`) | Fully implemented | `_NumericalQuestionCard` | Student self | Uses OS keyboard, not custom NTA keypad (acceptable) |
| Multiple-Correct Questions | Multi-select MCQ | Tap options | Currently shows unsupported notice | **Not implemented (Gap #4)** | `Map<String, String>` submit format | Student self | Backend `QuestionType.MULTIPLE_CORRECT` exists; submit contract is single string |
| Countdown & Auto-Submit | Wall-clock exam timer | Monitor timer | Auto-submits at 0; never pauses on app close | **Partially implemented** | `/submit` on timer = 0 | Student self | Pauses on app close; 1s screen-reader spam |
| Flag for Review | Mark/unmark question | Tap flag icon | Persists flagged set; shown in palette | Fully implemented | Local draft → submitted as answered | Student self | Flag state not sent separately in `TestSubmissionRequest` (only answers) |
| Question Palette | Jump to any question + summary counts | Open palette → tap number | 5-col grid with Answered/Flagged/Unanswered legend | Fully implemented | Local state | Student self | Color-only legend dots (add icon/text labels — already has text labels) |
| Exit Protection | Prevent accidental exit | Back / Close | Dialog: Submit & Exit or Continue Test | Fully implemented | Local draft | Student self | — |
| Duplicate-Safe Submit | Manual or auto submit | Confirm & Submit | `200` or `409` → persisted results → receipt | Fully implemented | `POST /{test_id}/submit` (409), `GET /results` | Student self | — |
| View Completed Test Results (Cross-Device) | Open completed test from hub on new device | Tap completed test | Loads `/results` and renders `ResultCard` | **Broken (P1)** | `GET /{test_id}/results` | Assigned student / linked parent | Fresh device hits `ineligibleCompleted` → "No submission in progress" (STU10-GAP-02) |

---

## E. Screen-by-Screen Documentation

### E.1 `ChildTestRunnerPage` (`/child/tests/:testId/runner`)
1. **Screen name & purpose:** `ChildTestRunnerPage` — fullscreen timed CBT runner for one diagnostic `testId`.
2. **Entry point:** `ChildTestInstructionsPage` after `startTest()` succeeds; deep link `/child/tests/:testId/runner` (restores active local draft or redirects to instructions if none).
3. **Navigation destinations:**
   - Submit / timer = 0 / Submit & Exit → `/child/tests/:testId/submission`.
   - Continue Test → dismiss dialog, stay in runner.
   - (Proposed guard) If no active in-progress session and metadata is `completed` → redirect to `/child/results/:testId`.
4. **UI layout:**
   - Transparent `AppBar`: Close button, tabular countdown + progress bar, Flag toggle, Palette grid button.
   - Sub-header: `Question X of N` + subject chip.
   - Center: `PageView` of scrollable question cards (MCQ or Numerical).
   - Bottom bar: `Previous` | `Next` / `Submit Test`.
   - Modals: `Question Palette` bottom sheet, `Submit Test?` summary dialog, `Exit Test?` dialog.
5. **Buttons & actions:** Close, Flag/Unflag, Palette, Option select, Numeric input, Previous, Next, Submit Test, Confirm & Submit, Review Answers, Submit & Exit, Continue Test.
6. **Forms & validation:**
   - MCQ: single selection per question; re-tapping another option replaces selection.
   - Numerical: signed decimal keyboard; trims whitespace; stores raw string so server parses numeric value.
7. **Loading state:** Initializes from `testSessionControllerProvider(testId)`; if `questions.isEmpty`, shows honest `"No questions available in this test."` (never fabricates questions).
8. **Empty state:** Empty sections → warning + Exit to Instructions.
9. **Error state:** Submission errors surface on `ChildSubmissionStatusPage` (`submissionFailed`) with local draft intact.
10. **Success state:** Transitions to `submitting` → `submitted` receipt with `ResultCard` & section scores.
11. **Responsive & accessibility:**
    - Phone: full-width `PageView`, 5-column palette sheet (max 70% height).
    - Tablet (`≥900dp`, proposed): persistent right-hand question palette rail (no bottom sheet needed) + centered question card (`maxWidth: 840`).
    - **Accessibility fix:** Remove per-second `liveRegion` on the timer; announce only at 30m, 5m, and 1m remaining. Keep `FontFeature.tabularFigures()` to prevent layout jitter. Palette cells expose `Question N, answered / flagged / current` (already present).
12. **API calls triggered:** `POST /{test_id}/start` (awaited on entry), `POST /{test_id}/submit`, `GET /{test_id}/results` (on 409/re-entry).
13. **Permission requirements:** Unexpired Student JWT for the assigned `student_id`.

### E.2 `ChildSubmissionStatusPage` (`/child/tests/:testId/submission`, `/child/results/:testId`)
1. **Purpose:** Render submission progress, failure recovery, or final scorecard.
2. **Required state fix:** Handle `ineligibleCompleted` (and cold-open on `/child/results/:testId`) by calling `GET /{test_id}/results` and rendering `_SubmissionResultView` — never `"No submission in progress."` for a completed test.
3. **Layout (`submitted`):** `ResultCard` (percentage ring, `score / totalMarks`, exam type), 3 summary boxes (Correct / Incorrect / Unattempted), `Section Breakdown` cards, `Continue to Analytics` + `Back to Dashboard`.
4. **Layout (`submissionFailed`):** Cloud-off icon, preserved-answers reassurance, error detail, `Retry Submission`, `Exit to Dashboard`.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/diagnostic-test/{test_id}` | Assigned student / linked parent | Path `test_id` | `200 DiagnosticTest` — **currently includes `correct_answer` (P0)** | `401`, `403`, `404`, `501` (`unsupported_*`), `500` | `ChildTestInstructionsPage`, `ChildTestRunnerPage` | **Backend must strip `correct_answer` for students**; client must ignore/remove field |
| `POST` | `/api/diagnostic-test/{test_id}/start` | Student JWT (self) | `{ "student_id": "<own_id>" }` | `200 TestStartResponse` (`test_id`, `start_time`, `status`, `duration_minutes`) | `400`, `401`, `403`, `404`, `409` | `ChildTestInstructionsPage` → Runner | Await before entering runner |
| `POST` | `/api/diagnostic-test/{test_id}/submit` | Student JWT (self) | `TestSubmissionRequest { test_id, student_id, answers: {"1": "A", "2": "42.5", ...}, time_taken, submission_time }` | `200 TestResults` (`total_score`, `total_marks`, `percentage`, `section_scores`, `correct_count`, `incorrect_count`, `unattempted_count`) | **`409` duplicate**, `400`, `401`, `403`, `422` | `ChildTestRunnerPage` → `ChildSubmissionStatusPage` | `409` → fetch `/results`; network/500 → `submissionFailed` + retry |
| `GET` | `/api/diagnostic-test/{test_id}/results` | Assigned student / linked parent | Path `test_id` | `200 TestResults` | `401`, `403`, `404` | `ChildSubmissionStatusPage` (incl. cross-device completed view) | Retry fetch |

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant R as ChildTestRunnerPage
    participant C as TestSessionController
    participant L as TestLocalDataSource
    participant API as FastAPI /api/diagnostic-test/*
    S->>C: Confirm Start (after 4 declarations)
    C->>API: POST /{test_id}/start (awaited)
    API-->>C: 200 start_time / in_progress
    C->>C: Set absolute deadlineAt = now + duration
    loop Every answer / flag / navigation
        S->>R: Select MCQ / enter number / swipe PageView
        R->>C: selectAnswer / toggleFlag / goToQuestion
        C->>L: Persist draft (answers, flags, deadlineAt)
    end
    alt Timer reaches 0 or Submit & Exit / Confirm & Submit
        C->>API: POST /{test_id}/submit { answers, time_taken }
        alt 200 OK
            API-->>C: TestResults
            C->>L: markSubmitted + clearInProgress
        else 409 Conflict (already submitted)
            C->>API: GET /{test_id}/results
            API-->>C: TestResults
        else Network / 500
            C->>C: submissionFailed (draft retained)
            S->>C: Retry Submission
        end
    end
    C-->>R: Navigate to /child/tests/{testId}/submission
    S->>R: Tap "Continue to Analytics"
    R->>R: /child/analytics/processing/{testId} (STU-11)
```

---

## G. Database Documentation

| Store / collection | Verified fields | Operation | Ownership & security |
|---|---|---|---|
| `diagnostic_tests/{test_id}` | `sections[]` → `questions[]` (`question_id`, `question_number`, `question_text`, `options`, **`correct_answer`**, `question_type`, `marks`, `negative_marks`, `difficulty`, `topic`, `subject`), `start_date`, `status` | Read on `GET /{test_id}`; `start_date` set on `/start`; `status = completed` on `/submit` | **Server must strip `correct_answer` before returning to students/parents during active tests** |
| `test_submissions` | `test_id`, `student_id`, `answers`, `time_taken`, `submission_time`, `total_score`, `section_scores` | Written once on `/submit` (`409` on duplicate); read on `/results` | Student self & linked parent read |
| Local `SharedPreferences` (`TestLocalDataSourceImpl`) | `test_in_progress_{testId}` (`answers`, `flagged`, `remaining_seconds` → proposed `deadline_at` + `owner_id`), `submitted_{testId}`, `submitted_answers_{testId}` | Read/written on device | **Contains exam answers — scope by `owner_id` and clear on submit/logout; never store `correct_answer` locally** |

---

## H. Flutter Implementation Specification (No Code)

- **P0 backend dependency (report, do not modify backend in this doc phase):** `GET /api/diagnostic-test/{test_id}` must serialize a student-safe `QuestionPublic` model omitting `correct_answer` (grading uses the stored Firestore copy). In Flutter, mark `Question.correctAnswer` as deprecated/ignored and add a debug assertion/test that answer keys are never rendered or persisted.
- **Fix cross-device completed results (`STU10-GAP-02`):**
  - In `TestSessionController.init()`, when `metadata.status == 'completed'` or `submissionDate != null`, **fetch `GET /{test_id}/results`** and set `status = TestSessionStatus.submitted` with `results` populated (instead of `ineligibleCompleted` when the caller is viewing results).
  - Add an explicit `ineligibleCompleted` branch in `ChildSubmissionStatusPage` that loads results rather than falling through to `"No submission in progress."`.
- **Fix clock integrity (`STU09-GAP-02`):** Persist `deadlineAt` (UTC) + `ownerId` in `TestProgressBlob`; compute `remainingSeconds` from `deadlineAt - now` on every tick/resume; auto-submit if expired on restore.
- **Fix screen-reader timer spam (`STU10-GAP-04`):** Remove `liveRegion: true` from the per-second timer `Semantics`; use a one-shot `SemanticsService.announce` at 30m, 5m, and 1m thresholds.
- **Multiple-correct (`Gap #4`):** Keep the honest unsupported notice unless backend `TestSubmissionRequest` supports `List<String>` answers; do not silently submit a single letter for multi-correct items.
- **Shared CBT widgets:** Reuse `TestQuestionCard`, `NatKeypad` (shared with CTG if desired), and palette legend with `STU-08` while keeping `TestSessionController` separate from `CtgController`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend P0 fix (owner):** Strip `correct_answer` from `GET /api/diagnostic-test/{test_id}` for student/parent callers | Network payload contains zero answer keys during live tests | Backend owner approval |
| 2 | Remove/ignore `correctAnswer` in Flutter `Question` DTO usage; add widget/network test asserting no answer key rendered or cached | Client never uses or stores answer keys | Step 1 |
| 3 | Fix `init()` + `ChildSubmissionStatusPage` so completed tests on fresh devices fetch `/results` and render `_SubmissionResultView` | Completed tests open their scorecard on any device | `STU-09` |
| 4 | Persist absolute `deadlineAt` + `ownerId` in `TestProgressBlob`; compute remaining time from wall clock | App close/kill never pauses the exam clock; cross-user drafts blocked | `STU-09` |
| 5 | Replace per-second `liveRegion` timer with threshold announcements (30m, 5m, 1m) | Screen reader announces time warnings without 1s spam | Step 1 |
| 6 | Add tablet persistent palette rail + centered question card (`≥900dp`) | No bottom-sheet round-trip on tablets | Step 1 |
| 7 | Extract shared `McqOptionTile` / `CbtPaletteGrid` with `STU-08` CTG runner | Consistent NTA visuals & semantics across both runners | Step 6 |
| 8 | Verify `submissionFailed` retry & `409` reconciliation preserve answers until confirmed | Zero lost submissions on flaky networks | Step 3 |
| 9 | Apply Light Lavender Luxury theme & reduced-motion support | AA contrast; `PageView` respects reduced motion | Phase 5 theme |
| 10 | Execute security, cross-device, clock-integrity, 409 & E2E runner tests (§J) | All §J criteria pass on emulator + physical device | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Intercept `GET /api/diagnostic-test/{test_id}` response as a student | **Security (P0)** | JSON contains **no** `correct_answer` field on any question |
| Student B requests Student A's `test_id` | RBAC | Backend returns `403`; runner never opens |
| Fresh login on new device → tap Completed test in hub | Regression (P1) | Loads `GET /results` and displays `ResultCard` + section breakdown (never "No submission in progress") |
| Answer Q1–Q5, swipe with `PageView`, flag Q3, open palette → jump to Q8 | Positive | Answers & flags persist; palette counts update (`Answered 5, Flagged 1`); current page border shown |
| Enter negative/decimal NAT (`-12.5`, `3.14`) | Input validation | Accepted and submitted accurately as string |
| Kill app 10 minutes into a 180-minute test; reopen 15 minutes later | Clock integrity | Countdown shows ~175 minutes elapsed (not 10 minutes); draft answers intact |
| Let timer reach `00:00` | Auto-submit | Automatically calls `/submit` once and navigates to receipt |
| Tap Back / Close mid-test → Continue Test | Exit protection | Dialog dismissed; timer keeps running; no navigation away |
| Tap Back / Close → Submit & Exit | Exit protection | Submits and navigates to Submission Status |
| Submit while server already recorded submission (`409`) | Idempotency | Fetches `/results` and shows scorecard without error |
| Submit offline → Retry Submission after reconnect | Network failure | Answers preserved; retry succeeds; local draft cleared only after confirmation |
| Screen reader (TalkBack) during test | Accessibility | Timer does not announce every second; announces 5m & 1m warnings; palette cells read state |
| Encounter `multiple_correct` item | Unsupported type | Shows honest unsupported notice (does not silently drop or mis-submit) |
| Phone 360×800 & tablet 1024×768 | Responsive | Palette bottom sheet on phone; persistent rail on tablet; zero overflow |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU10-GAP-01 (P0 — live answer keys exposed to students):**
   - **Evidence:** `Backend/routers/diagnostic_test_router.py:638-727` (`get_test`) returns `DiagnosticTest` including required `Question.correct_answer` (`Backend/models/diagnostic_test_models.py:384`) with no stripping. `Android_App/lib/features/child/data/dto/diagnostic_test_dtos.dart:75-77` deserializes `correct_answer`.
   - **Impact:** Any student can read all correct answers for an active diagnostic test from the API response before submitting.
   - **Required resolution:** Backend must omit `correct_answer` from student/parent test-delivery responses (grading already happens server-side from stored Firestore sections). Flagged for backend owner — no backend change made in this documentation task.
2. **STU10-GAP-02 (P1 — completed tests broken on fresh devices):**
   - **Evidence:** `ChildTestsHubPage` (`child_tests_hub_page.dart:178-180`) routes completed tests to `/child/results/:testId` → `ChildSubmissionStatusPage`. Without local `submitted_{testId}`, `TestSessionController.init()` sets `ineligibleCompleted` (`test_session_controller.dart:236-239`), which `ChildSubmissionStatusPage` (`lines 46-84`) does not handle → shows `"No submission in progress."`.
3. **STU10-GAP-03 (P1/P2 — timer pauses & unscoped local drafts):**
   - `test_session_controller.dart:332` restores relative `remainingSeconds` (clock pauses while app closed), and `test_local_data_source.dart:75-77` keys drafts only by `testId` without `ownerId` or encryption (carried over from `STU09-GAP-02`).
4. **STU10-GAP-04 (P2 — screen-reader timer spam):** `child_test_runner_page.dart:293-295` sets `liveRegion: true` on a label updated every second.
5. **STU10-GAP-05 (P2 — multiple-correct unsupported):** Backend `QuestionType.MULTIPLE_CORRECT` exists, but `TestSubmissionRequest.answers` is `Map<String, String>`; Flutter shows an unsupported notice (`child_test_runner_page.dart:588-591`).

### Recommendations (Not Confirmed Bugs)
- Strip `correct_answer` from local draft/submitted-answer caches as well as network DTOs so answer keys never touch disk.
- Unify clock/draft persistence between `TestSessionController` and `CtgController` around a single owner-scoped, `deadlineAt`-based local store.
