# Phase 09 — Test Taking & Submission Summary

> **HISTORICAL SNAPSHOT (2026-11-17):** Phase-scoped verification at that date; not current cross-portal release verification. Current baseline: [`GAP.md`](../../GAP.md).

**Status (2026-11-17 snapshot):** Completed & Verified for that phase  
**Date:** 2026-11-17  
**Branch:** main  
**Flutter SDK:** Flutter 3.x (Dart 3.x)  
**Verification:** `flutter analyze` (0 issues), `flutter test` (254 passing tests, 100% pass rate)

---

## 1. Executive Summary

Phase 09 establishes the complete student test taking and submission system for the Eklavya Flutter client (`Role.child` session). In accordance with `instructions.md`, `text.md`, and `expected-output.md`, the client communicates exclusively with the documented diagnostic test endpoints under `/api/diagnostic-test`:

- `GET /api/diagnostic-test/{test_id}` — Full test questions and sections.
- `GET /api/diagnostic-test/{test_id}/metadata` — Test metadata for eligibility checking.
- `GET /api/diagnostic-test/{test_id}/status` — Status dict supplement.
- `POST /api/diagnostic-test/{test_id}/start` — Attempt initiation with `{"student_id": "<child_id>"}`.
- `POST /api/diagnostic-test/{test_id}/submit` — Duplicate-safe submission with integer question keys as strings (`"1"`, `"2"`), measured seconds, and ISO-8601 timestamp.
- `GET /api/diagnostic-test/{test_id}/results` — Persisted test results.

Crucially, **no mock questions, canned attempts, or replacement scores** are injected. When interacting with the stock backend where test endpoints throw the verified 500 TypeError (`"string indices must be integers"` due to testing auth string bypass, Gap #4 / Gap #7), the client capability gate gracefully intercepts the response and presents an honest, non-crashing empty state: `"Test unavailable — backend change pending"`.

---

## 2. Implemented Architecture & Key Components

### 2.1 Data Transfer Objects (DTOs)
Located in [`diagnostic_test_dtos.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/dto/diagnostic_test_dtos.dart) (code-generated via `build_runner` into `diagnostic_test_dtos.g.dart`):
- `Question`: Question details, question number, question text, options A–D map, marks, negative marks, difficulty, topic, subject. Does not transmit or display `correct_answer`.
- `TestSection`: Section name, subject, total marks, duration minutes, instructions, and list of questions.
- `DiagnosticTest`: Top-level test container holding sections, total marks, duration minutes, instructions.
- `TestStartRequest` & `TestStartResponse`: Attempt initiation contract with student ID, test ID, start timestamp, duration minutes, and total question count.
- `TestSubmissionRequest`: Duplicate-safe submission payload mapping integer question keys as strings (`"1": "B"`, `"2": ""`, `"3": "42.5"`), integer `time_taken` in seconds, and `submission_time`.
- `SectionScore`: Section-wise score breakdown with `section_name`, `score`, `total_marks`, `correct`, `incorrect`, and `unattempted`.
- `TestResults`: Persisted outcome model containing `test_id`, `student_id`, `total_score`, `total_marks`, `percentage` (1 decimal), `correct_count`, `incorrect_count`, `unattempted_count`, and `section_scores`.

### 2.2 Remote & Local Data Sources
- **Remote Data Source** ([`diagnostic_test_remote_data_source.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/datasources/diagnostic_test_remote_data_source.dart)):
  Executes all 6 diagnostic test HTTP operations using Dio configured with the child session Bearer token and base URL from `--dart-define=EKLAVYA_BASE_URL`.
- **Local Data Source** ([`test_local_data_source.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/datasources/test_local_data_source.dart)):
  Persists test answers, flagged questions, and remaining countdown seconds locally in SharedPreferences at key `test_in_progress_{test_id}`. On successful submission, sets the boolean flag `submitted_{test_id}=true` and deletes the in-progress blob. On network or server failure during submission, answers remain stored on-device for retry.

### 2.3 Repository & Capability Gate (§6)
- Interface: [`diagnostic_test_repository.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/domain/repositories/diagnostic_test_repository.dart)
- Implementation: [`diagnostic_test_repository_impl.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/repositories/diagnostic_test_repository_impl.dart)
- **Capability Gate:** Classifies HTTP 501, HTTP 404, or the stock backend's verified 500 TypeError signature (`"string indices must be integers"`) as `TEST_UNAVAILABLE_BACKEND_PENDING`. Other 500s or network failures retain standard server/network error classifications with retry.
- **Duplicate Prevention:** Classifies 409 or 4xx responses mentioning "invalid state transition" as `ALREADY_SUBMITTED`, preventing replay duplicate submissions and falling back to fetching persisted results.

### 2.4 State Management & Test Controller
Located in [`test_session_controller.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/controllers/test_session_controller.dart):
- Managed via Riverpod `StateNotifierProvider.autoDispose.family<TestSessionController, TestSessionState, String>`.
- **Eligibility Predicate (§5.2):** Validates that status is `pending` or `scheduled`, `start_date` and `submission_date` are both null, current UTC time is $\ge$ `generation_date + 1 day`, and full test fetch succeeded.
- **Candidate Declarations Checklist:** 4 mandatory boolean checkboxes (non-cheating, device readiness, timer understanding, and guardian consent) that must all be checked before the "Start Test" action activates.
- **Timer & Auto-Submit:** Ticker counts down from endpoint `duration_minutes * 60` (or resumes restored seconds). At 00:00, auto-submits through the exact same duplicate-safe path.
- **In-Flight Duplicate Gate:** Guarded by `isSubmitting` and `submitted_{test_id}`. Re-entrant submissions are dropped.

### 2.5 Presentation Layer & Phase 03 Glass Design System
- **`ChildTestInstructionsPage`** ([`child_test_instructions_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_test_instructions_page.dart)):
  Renders skeleton loader during loading, `TestUnavailableEmptyState` on capability block, `EmptyState` for already completed or not yet available tests, or full test facts (duration, questions, marks, dynamically derived marking scheme e.g. `+4 / -1`, section breakdown, and 4 candidate declaration checkboxes). Tapping "Start Test" displays `GlassDialog` confirmation.
- **`ChildTestRunnerPage`** ([`child_test_runner_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_test_runner_page.dart)):
  Single-question `PageView` using `TestQuestionCard`. Supports MCQ options (A–D), numerical/integer input fields (`_NumericalQuestionCard`), and multiple-correct question notice (Gap #4). Includes top countdown timer with `LinearProgressIndicator` (polite live region), question flag toggle, modal question palette bottom sheet (`GlassBottomSheet`), and back-button interception dialog.
- **`ChildSubmissionStatusPage`** ([`child_submission_status_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_submission_status_page.dart)):
  Handles all submission outcomes:
  - `submitting`: `_SubmissionInProgressView` with indeterminate indicator.
  - `submissionFailed`: `_SubmissionFailedView` guaranteeing answers remain saved on device, with "Retry Submission" and "Exit to Dashboard" actions.
  - `submitted`: `_SubmissionResultView` displaying headline `ResultCard`, score summary chips (correct, incorrect, unattempted), section-by-section breakdown cards, and navigation buttons ("Continue to Analytics" and "Back to Dashboard").

### 2.6 Routing & Navigation
Configured in [`app_router.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/app_router.dart) and [`routes.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/routes.dart):
- `/child/tests/:testId/instructions` (`AppRoutes.nameChildTestInstructions`)
- `/child/tests/:testId/runner` (`AppRoutes.nameChildTestRunner`)
- `/child/tests/:testId/submission` (`AppRoutes.nameChildSubmissionStatus`)
- `/child/results/:testId` (`AppRoutes.nameChildResults`)
- `/child/tests/:testId` (`AppRoutes.childTestTaking`)

---

## 3. Verification & Automated Test Results

### 3.1 Static Analysis
```bash
flutter analyze
```
**Result:** `No issues found! (ran in 4.1s)` — 0 warnings, 0 errors, 0 hints.

### 3.2 Unit, Widget & Flow Test Suite
```bash
flutter test test/
```
**Result:** `254 tests passed! (100% pass rate)`

Key test suites added for Phase 09:
1. [`diagnostic_test_dtos_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/diagnostic_test_dtos_test.dart) (4 tests):
   - Serialization/deserialization of Question, DiagnosticTest, TestSubmissionRequest (stringified integer answer keys), and TestResults.
2. [`diagnostic_test_remote_data_source_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/diagnostic_test_remote_data_source_test.dart) (5 tests):
   - Verifies exact endpoints (`GET /{test_id}`, `GET /{test_id}/metadata`, `POST /{test_id}/start`, `POST /{test_id}/submit`, `GET /{test_id}/results`) and request payloads.
3. [`diagnostic_test_repository_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/diagnostic_test_repository_test.dart) (7 tests):
   - Capability gate mapping for 500 TypeError, 501, 404 to `TEST_UNAVAILABLE_BACKEND_PENDING`.
   - Preservation of generic 500 server errors when not TypeError.
   - Decode error handling for malformed JSON.
   - 409 conflict mapping to `ALREADY_SUBMITTED`.
4. [`test_local_data_source_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/test_local_data_source_test.dart) (3 tests):
   - In-progress blob persistence and recovery.
   - Blob clearing upon completion.
   - Submitted flag persistence (`submitted_{test_id}`).
5. [`test_session_controller_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/test_session_controller_test.dart) (9 tests):
   - Capability gate transition to `unavailableBackendPending`.
   - Eligibility transitions for already completed and future tests.
   - Declaration toggle logic and start readiness.
   - Single-question answer mutation and local storage serialization.
   - Flag toggling.
   - Duplicate-safe submit and 409 conflict recovery.
   - Failure preservation of on-device answers.
6. [`test_taking_pages_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/test_taking_pages_test.dart) (8 tests):
   - Widget tests for Instructions, Runner, and Submission Status pages.
   - Verification of `TestUnavailableEmptyState`, declaration checkboxes, countdown timer, options selection, question palette sheet, and `ResultCard`.
7. [`test_taking_flow_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/child/test_taking_flow_test.dart) (1 test):
   - Complete end-to-end integration flow: Instructions $\rightarrow$ Start confirmation $\rightarrow$ Runner $\rightarrow$ Option selection $\rightarrow$ Numerical answer input $\rightarrow$ Palette review $\rightarrow$ Submit confirmation $\rightarrow$ Live results screen.
8. [`integration_test/test_taking_flow_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/integration_test/test_taking_flow_test.dart):
   - Both required demos implemented: Demo 1 (stock backend 500 TypeError honest unavailable state) and Demo 2 (backend-fixed real test flow).

---

## 4. Gap Log & Real Data Audit Sign-off

| Gap | Documented Reality | Client Phase 09 Handling |
|:---|:---|:---|
| **#4 (Mock Lifecycle, Status & Scoring)** | `/submit` handler takes free-form dict without Pydantic validation; mock responses do not conform to `TestResults`. `scheduled` status string is absent from backend enum. | Client accepts `scheduled` and `pending` identically. Parses responses strictly against `TestResults`. Duplicate submission guarded by client `isSubmitting` gate and `submitted_{test_id}` flag. Multiple-correct questions display unsupported note without crash. |
| **#7 (Testing Auth Bypass TypeError)** | `get_current_user_testing` returns `"test_parent_123"`. Diagnostic endpoints subscript `current_user["parent_id"]` or `["student_id"]`, throwing HTTP 500 `TypeError: string indices must be integers`. | Repository capability check (§6) intercepts this exact error signature, 501, and 404, cleanly rendering `TestUnavailableEmptyState` citing Gap #4. |
| **Real Data Audit** | Outlaws demo questions, fake scores, random attempts, or fabricated submission records. | **100% Compliant.** All questions, sections, options, duration, and results originate strictly from live endpoint payloads. Only user answers and countdown timing originate on the local device. |

---

## 5. Deliverables Checklist

- [x] Exact DTOs created for Question, Section, DiagnosticTest, StartRequest, StartResponse, SubmissionRequest, SectionScore, TestResults.
- [x] Real remote data source implemented for all 6 endpoints with no reserved routes called.
- [x] Repository and capability gate properly classify stock backend 500 TypeError / 501 / 404 as `TestUnavailableBackendPending`.
- [x] Local data source manages in-progress test blobs and duplicate submission flags in SharedPreferences.
- [x] Eligibility predicate correctly enforces `metadata.status`, null start/submission dates, generation date + 1 day, and parseable test data.
- [x] Test instructions screen renders dynamic marking scheme, durations, question count, and 4 required declaration checkboxes.
- [x] Test runner provides single-question PageView, option selection, numerical input, palette sheet, countdown timer, and duplicate-safe submit action.
- [x] Submission status handles in-progress, failure (retaining local answers for retry), and success (`ResultCard` with section breakdown).
- [x] Routes registered in `app_router.dart` and `routes.dart`.
- [x] Full test suite (254 tests) passes with 0 analyzer issues.
- [x] `expected-output.md` signed off with `[x]`.
