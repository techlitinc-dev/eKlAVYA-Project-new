# Phase 08 — Test Scheduling: Summary Report

## 1. Executive Summary

Phase 08 delivers the complete diagnostic test scheduling and tracking experience for parents within the eKlavya Flutter mobile application. The implementation strictly adheres to the architectural contracts defined in `flutter-docs/phase-08-test-scheduling/instructions.md` and `text.md`, consuming real backend endpoints S1–S6 without hardcoding catalog constants, fallback exams, canned diagnostic tests, or fabricated responses.

Key achievements in this phase:
- **Dynamic Catalog Consumption (S1):** Entrance exams (`JEE_MAIN`, `JEE_ADVANCED`, `JEE_COMBO`, `NEET`), names, official dates, and subjects are fetched live from `GET /api/onboarding/exams/available`. Zero catalog constants exist in the feature layer.
- **Contract-Compliant Client Validation:** Fully mirrors model and service constraints:
  - Exact subject sets for JEE (`Physics`, `Chemistry`, `Mathematics`) and NEET (`Physics`, `Chemistry`, `Biology`).
  - Integer weightages ≥ 0 summing to exactly 100 with live remaining calculations.
  - Future date requirement and service-layer ≥ 30-day requirement (day granularity).
  - Validation enforced on both POST (S2) and PUT (S4). Incompatible subject inputs reset when changing exam types (Physics/Chemistry preserved, Mathematics ↔ Biology resets to 0).
- **Scheduling Transaction & Confirmation (S2):** Submits real form inputs via `POST /api/onboarding/exam/select`, handling the 201 response. The response-driven confirmation page displays the actual `diagnostic_test_id`, formatted `scheduled_date`, the exact required prompt (*"Your child can take this test from <scheduled_date>"*), and test specifications (*"180 minutes · 200 questions"*).
- **Existing Selection & Preferences Editing (S3/S4):** Preflight check on entry queries `GET /api/onboarding/exam/preferences` (S3). If an active selection exists, the screen automatically opens in edit-mode, pre-fills current weights, and routes adjustments through `PUT /api/onboarding/exam/preferences` (S4). Client-side validation guarantees full subject matrix enforcement before PUT execution.
- **Scheduled-Tests Tracker & Status Detail (S6):** Loads `GET /api/diagnostic-test/student/{student_id}` (S6) with `TestMetadata` and `StatusPill` badges (tolerating the backend's real-world `"scheduled"` literal per Gap #4). Tapping an item opens `TestStatusDetailSheet` displaying dates, test ID with copy affordance, results links for completed tests, and student start instructions for scheduled tests.
- **Honest Error Handling:** Never crafts fake tests or fallback records. When S6 encounters backend 500 signatures or network errors, an honest `ErrorState` with retry is presented.
- **Reserved Endpoints Excluded:** No calls are made to reserved generation endpoints (`/api/diagnostic-test/generate`, `/api/diagnostic-test/generate-async`, `/api/diagnostic-test/generation/status/{job_id}`) or the unused mock `/api/diagnostic-test/schedule`.
- **Quality Assurance:** 100% static analysis pass (`flutter analyze` with 0 issues) and 100% test pass (**217 automated tests passing** across unit, widget, and integration suites).

---

## 2. Architecture & File Structure

```
Android_App/lib/
├── features/
│   └── parent/
│       ├── data/
│       │   ├── datasources/
│       │   │   ├── exam_remote_data_source.dart         # S1–S6 Dio calls
│       │   │   ├── onboarding_remote_data_source.dart   # Onboarding status & child profile
│       │   │   └── parent_remote_data_source.dart       # Dashboard & parent endpoints
│       │   ├── dto/
│       │   │   ├── exam_dtos.dart                       # AvailableExam, Selection, Preferences DTOs
│       │   │   ├── exam_dtos.g.dart                     # build_runner generated serializers
│       │   │   └── onboarding_dtos.dart                 # Onboarding flags
│       │   └── repositories/
│       │       └── exam_repository_impl.dart            # Validation enforcement & API mapping
│       ├── domain/
│       │   ├── exam_validators.dart                     # Contract validation rules (dates, weights, sets)
│       │   └── repositories/
│       │       └── exam_repository.dart                 # Domain interface returning ApiResult<T>
│       └── presentation/
│           ├── controllers/
│           │   ├── schedule_test_controller.dart        # Catalog load, S3 check, live validation, submit
│           │   └── scheduled_tests_tracker_controller.dart # S6 loading, empty, error, content states
│           ├── pages/
│           │   ├── schedule_test_page.dart              # Multi-section dynamic scheduling & editing form
│           │   ├── schedule_success_page.dart           # Response-only confirmation view
│           │   └── scheduled_tests_tracker_page.dart    # Real test tracker with StatusPill list
│           ├── providers/
│           │   └── exam_providers.dart                  # Riverpod DI providers
│           └── widgets/
│               └── test_status_detail_sheet.dart        # Test details bottom sheet & action links
└── router/
    ├── routes.dart                                      # Path constants and parameterized path helpers
    └── app_router.dart                                  # Parent branch route registration
```

---

## 3. Endpoint Inventory & Real Data Implementation

| Step | Endpoint | Method | Implementation | Status Handling |
|---|---|---|---|---|
| **S1** | `/api/onboarding/exams/available` | `GET` | `ExamRemoteDataSourceImpl.getAvailableExams()` | 200 `AvailableExamsResponse` decoded; empty/error yields no substitute fake exams. |
| **S2** | `/api/onboarding/exam/select?parent_id=&child_id=` | `POST` | `ExamRemoteDataSourceImpl.selectExam()` | 201 `ExamSelectionResponse`; double-submit guarded; creates diagnostic test. |
| **S3** | `/api/onboarding/exam/preferences?child_id=` | `GET` | `ExamRemoteDataSourceImpl.getExamPreferences()` | 200 `ExamSelectionResponse`; 404 cleanly mapped to `null` to distinguish unscheduled state. |
| **S4** | `/api/onboarding/exam/preferences?child_id=&parent_id=` | `PUT` | `ExamRemoteDataSourceImpl.updateExamPreferences()` | 200 `ExamSelectionResponse`; sends raw `Map<String, int>` weightages; enforces client validation. |
| **S5** | `/api/onboarding/status?parent_id=` | `GET` | `ExamRemoteDataSourceImpl.getOnboardingStatus()` | 200 `OnboardingStatusResponse`; refreshed after S2/S4. |
| **S6** | `/api/diagnostic-test/student/{student_id}` | `GET` | `ExamRemoteDataSourceImpl.getStudentDiagnosticTests()` | 200 `List<TestMetadata>`; accepts `scheduled` literal; 500 displays honest error with retry. |

---

## 4. Client Validation Matrix

`ExamValidators` (`lib/features/parent/domain/exam_validators.dart`) mirrors backend model and service logic:

1. **Exam Type Support:**
   - Supported literals: `JEE_MAIN`, `JEE_ADVANCED`, `JEE_COMBO`, `NEET`.
2. **Subject Set Matrix:**
   - `JEE_MAIN`: `['Physics', 'Chemistry', 'Mathematics']`
   - `JEE_ADVANCED`: `['Physics', 'Chemistry', 'Mathematics']`
   - `JEE_COMBO`: `['Physics', 'Chemistry', 'Mathematics']`
   - `NEET`: `['Physics', 'Chemistry', 'Biology']`
   - Missing or extraneous subjects return validation failure. Switching between JEE and NEET preserves common subjects (`Physics`, `Chemistry`) while resetting `Mathematics` ↔ `Biology` to 0.
3. **Weightage Mathematics:**
   - Integers ≥ 0 (negative values rejected).
   - Exact sum = 100. Live status indicator shows remaining percentage, "left" / "over", turning to success styling only when remaining equals 0.
4. **Target Date Contract:**
   - Date must be in the future.
   - Date must be at least 30 days ahead from today (day granularity).
   - If S1 contains official dates ≥ 30 days ahead, they are offered as quick chips alongside custom date selection.

---

## 5. UI & State Machine Workflows

1. **ScheduleTestPage:**
   - State machine: `Loading (S1 + S3) -> Idle (Create or Edit Mode) -> Submitting -> Scheduled / Updated | Validation Error | Api Error`.
   - On load, queries S1 and S3. If S3 returns an active selection, the form enters edit mode, disables exam type/date alteration, and enables weight adjustment for the active exam.
   - Live weightage controls with sliders and ±5% steppers.
   - Review card presents selected exam, formatted target date, calculated countdown, and weight summary.
2. **ScheduleSuccessPage:**
   - Renders confirmation data directly from the S2 201 response.
   - Test ID displayed with semantic label and one-tap copy button.
   - Prominently displays required prompt: *"Your child can take this test from <scheduled_date>"*.
   - Primary action routes to Scheduled Tests Tracker; secondary routes to Parent Dashboard.
3. **ScheduledTestsTrackerPage:**
   - Loads test records from S6 using the child ID.
   - Lists tests chronologically with `StatusPill` badges (`Scheduled`, `Pending`, `In Progress`, `Completed`, `Expired`, `Cancelled`).
   - Tapping an item opens `TestStatusDetailSheet` showing test parameters and contextual actions:
     - Upcoming tests show student start instructions (*"How the child starts this test"*).
     - Completed tests display a direct action link to *"View results"*.
   - Genuine empty state (*"No Tests Scheduled Yet"*) with CTA button to schedule.
   - Honest error handling on backend 500 without injecting mock rows.

---

## 6. Route Integration

Routes registered in `lib/router/routes.dart` and `lib/router/app_router.dart`:
- `AppRoutes.nameParentScheduleTest` / `AppRoutes.parentScheduleTest` (`/parent/schedule-test`) -> `ScheduleTestPage(childId: ...)`
- `AppRoutes.nameParentScheduleSuccess` / `AppRoutes.parentScheduleSuccess` (`/parent/schedule-success`) -> `ScheduleSuccessPage(response: ...)`
- `AppRoutes.nameParentScheduledTracker` / `AppRoutes.parentScheduledTracker` (`/parent/scheduled-tracker`) -> `ScheduledTestsTrackerPage(childId: ...)`
- Helper functions: `AppRoutes.parentScheduleTestPath([childId])`, `AppRoutes.parentScheduledTrackerPath([childId])`.

---

## 7. Verification & Automated Test Suite

| Test Suite | File | Tests | Coverage |
|---|---|---|---|
| **DTOs & Serialization** | `test/features/parent/exam_dtos_test.dart` | 5 | S1 AvailableExam/Response, S2 Request/Response, number/string coercion, null handling. |
| **Remote Data Source** | `test/features/parent/exam_remote_data_source_test.dart` | 7 | S1–S6 Dio calls, headers, query params, 201 status code, S3 404 null mapping. |
| **Repository & Validators** | `test/features/parent/exam_repository_test.dart` | 10 | Exam types, date ≥ 30 days boundaries, JEE/NEET matrices, 99/100/101 sums, negative weights, network prevention on validation error. |
| **Schedule Test & Success UI** | `test/features/parent/schedule_test_page_test.dart` | 6 | Dynamic S1 cards, S1 error without fake exams, subject switching, live remaining weight, S3 edit mode & PUT submission, S2 201 confirmation screen. |
| **Tracker & Detail Sheet** | `test/features/parent/scheduled_tests_tracker_page_test.dart` | 4 | Real S6 list with status pills (including `scheduled`), detail sheet actions, genuine empty state, honest 500 error state with retry. |
| **Full Scheduling Flow** | `test/features/parent/scheduling_flow_test.dart` | 1 | Complete user journey: S1 catalog -> date & weight selection -> 201 success -> S6 tracker. |
| **Device Integration Test** | `integration_test/scheduling_flow_test.dart` | 1 | Hardware/device end-to-end integration test runner. |

- **`flutter analyze`:** **0 issues found** (clean static analysis).
- **`flutter test`:** **217 automated tests passing** (100% pass rate).

---

## 8. Gap Handling Audit

- **Gap #4 (Mock Test Lifecycle / `scheduled` Status):**
  The client safely parses `"scheduled"` and maps it to `StatusPillType.info` without crashing or dropping records. When S6 returns the known Python TypeError 500 signature during auth bypass, the UI renders an honest `ErrorState` with retry and zero fabricated test cards.
- **Gap #7 (Auth & Session Derivation):**
  All requests derive credentials and IDs strictly from the active parent session (`sessionManager.currentSession.actorId`) and real child profile/test responses. No hardcoded parent or student IDs are used.
- **Zero Fabrication Audit:**
  No exam card, official date, default preference, diagnostic ID, scheduled row, or fallback tracker record is manufactured from static constants.
