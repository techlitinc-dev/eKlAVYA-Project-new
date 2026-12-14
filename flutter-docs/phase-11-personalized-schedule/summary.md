# Phase 11 — Personalized Study Schedule Summary

> **HISTORICAL SNAPSHOT (2026-11-17):** Phase-scoped verification at that date; not current cross-portal release verification. Current baseline: [`GAP.md`](../../GAP.md).

**Status (2026-11-17 snapshot):** Completed & Verified for that phase  
**Date:** 2026-11-17  
**Branch:** main  
**Flutter SDK:** Flutter 3.x (Dart 3.x)  
**Verification:** `flutter analyze` (0 issues), `flutter test` (336 passing tests, 100% pass rate)

---

## 1. Executive Summary

Phase 11 delivers the complete end-to-end Personalized Study Schedule generation, multi-role viewers, day progress tracking, and adaptive regeneration for both Parent (`Role.parent`) and Child (`Role.child`) roles in the Eklavya Flutter client. Following `instructions.md`, `text.md`, and `expected-output.md`, the client consumes the 9 verified real schedule endpoints under `/api/schedule`:

1. `POST /api/schedule/generate` — Synchronous AI schedule generation from diagnostic assessment ID, target exam date, and daily study hours (2.0–8.0 h), using parent token.
2. `GET /api/schedule/{schedule_id}` — Active or specific schedule retrieval by ID.
3. `GET /api/schedule/student/{student_id}?status_filter=active` — Active schedule for student; returns nullable `Schedule`.
4. `GET /api/schedule/student/{student_id}/history?limit=10` — Past and active schedules history list.
5. `POST /api/schedule/{schedule_id}/regenerate` — Adaptive schedule regeneration (`{"current_day": N}`) from current progress, using parent token.
6. `PUT /api/schedule/{schedule_id}` — Documented schedule updates (`status: active|completed|abandoned`, `daily_study_hours`), using parent token.
7. `POST /api/schedule/progress/update` — Child day progress completion (`ProgressUpdate` body), using child token (`Role.child`).
8. `GET /api/schedule/progress/{schedule_id}` — Overall schedule progress summary (completed days, total days, percentage).
9. `GET /api/schedule/progress/today?schedule_id=` — Enriched daily view (non-blocking; 500 error handled gracefully without crashing or fabricating fake tasks).

Strict adherence to the **real-data rule** is enforced throughout:
- No synthetic or mock schedules, fake topics, or artificial progress numbers are ever generated locally.
- If backend returns 404 (gap #6 collection mismatch) or 500, a clear backend-unavailable state is rendered without falling back to a fabricated local plan.
- Role boundaries are strictly respected: Parents generate, configure, and regenerate schedules; Children track topics and submit day completion progress.
- Single in-flight request guard prevents duplicate concurrent submissions during long AI generation cycles (up to 60 s).

---

## 2. Implemented Architecture & Key Components

### 2.1 Data Transfer Objects (DTOs)
Located in [`schedule_dtos.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/data/dto/schedule_dtos.dart) (code-generated via `build_runner` into `schedule_dtos.g.dart`):
- `ScheduleRequest`: Payload containing `student_id`, `analytics_id`, `exam_type` (`JEE_MAIN|JEE_ADVANCED|NEET`), `exam_date` (`YYYY-MM-DD`), and `daily_study_hours` (2.0–8.0).
- `TopicPriority`: Normalized priority container supporting both string and numeric priority fields (`critical`, `high`, `medium`, `low`).
- `DailyTopic`: Granular topic item with `topic_id`, `name`, `subject`, `duration_minutes`, `priority`, `subtopics`, `resources` list, and `completed` status flag.
- `ScheduleDay`: Day structure with `day_number`, `date`, `day_type` (`learning|revision|practice|buffer|assessment`), `focus_area`, `topics` list, `total_study_minutes`, `status` (`pending|completed|skipped`), `goals`, and `milestones`.
- `Schedule`: Complete plan structure containing `schedule_id`, `student_id`, `analytics_id`, `exam_type`, `exam_date`, `daily_study_hours`, `total_days`, `status` (`active|completed|abandoned`), `days` list, `overall_progress`, `created_at`, and `updated_at`.
- `ProgressUpdate`: Child mutation payload containing `schedule_id`, `day_number`, `status` (`completed|in_progress|skipped`), `topic_time_spent` map, and `notes`.
- `ProgressSummary`: Schedule progress metrics containing `schedule_id`, `completed_days`, `total_days`, `completion_percentage`, and `current_streak`.
- `RegenerateRequest`: Adaptive regeneration request containing `current_day`.
- `UpdateScheduleRequest`: Schedule configuration update containing optional `status` and `daily_study_hours`.
- `TodayTopicItem`: Topic structure for optional enriched today response.

### 2.2 Remote & Local Data Sources
- **Remote Data Source** ([`schedule_remote_data_source.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/data/datasources/schedule_remote_data_source.dart)):
  Performs real Dio calls across all 9 endpoints. Configured with a dedicated 60 s timeout (`receiveTimeout: Duration(seconds: 60)`, `sendTimeout: Duration(seconds: 60)`) to accommodate Gemini backend processing time. Features custom `_buildOptions` supporting role-scoped tokens (`Role.parent` vs `Role.child`).
- **Local Data Source** ([`schedule_local_data_source.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/data/datasources/schedule_local_data_source.dart)):
  Caches the active schedule under `last_schedule_$studentId` and recent completion states for seamless offline resilience and re-entry.

### 2.3 Repository Layer & Access Separation
- **Interface Segregation** ([`schedule_repository.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/domain/repositories/schedule_repository.dart)):
  - `ParentScheduleRepository`: Exposes `generateSchedule`, `getActiveSchedule`, `getScheduleById`, `getScheduleHistory`, `regenerateSchedule`, and `updateSchedule`. Consumed exclusively by Parent flows.
  - `ChildScheduleRepository`: Exposes `getActiveSchedule`, `getScheduleById`, `updateProgress`, and `getProgressSummary`. Consumed exclusively by Child flows.
  - `ScheduleRepository`: Unified interface extending both parent and child contracts.
- **Implementation** ([`schedule_repository_impl.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/data/repositories/schedule_repository_impl.dart)):
  Enforces role-based session token retrieval (`sessionManager.requireToken(Role.parent)` vs `sessionManager.requireToken(Role.child)`). Automatically caches retrieved active plans and falls back gracefully when offline.

### 2.4 State Machine & Processing Controller
Located in [`schedule_generate_controller.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/controllers/schedule_generate_controller.dart) and [`schedule_providers.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/providers/schedule_providers.dart):
- **Generation Controller Lifecycle**:
  `FORM` $\rightarrow$ `CHECKING_EXISTING` $\rightarrow$ `CONFIRM_EXISTING` (dialog if active plan exists) / `GENERATING` $\rightarrow$ `ACTIVE` (201 response) / `UNAVAILABLE` (404 gap #6) / `FIELD_ERRORS` (422) / `RETRY` (500 or timeout).
- **Single In-Flight Guard**: Re-entry during active generation is rejected.
- **Exam Type Derivation**: Automatically maps `JEE_COMBO` diagnostic reports to `JEE_MAIN` and surfaces an informative derivation notice.
- **Study Hours Stepper**: Restricts daily study hours strictly between `2.0` and `8.0` with `0.5` h increments, defaulting to `4.0`.

### 2.5 Presentation Layer & Shared Widgets
- **`ScheduleProgressHeader`** ([`schedule_progress_header.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/widgets/schedule_progress_header.dart)):
  Displays completion percentage ring, completed days vs total days, current streak counter, and days remaining until target exam date.
- **`WeekStripView`** ([`week_strip_view.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/widgets/week_strip_view.dart)):
  Horizontal 7-day scrollable strip with active date selection, day type chips, and completion status dots.
- **`DayFilterBar`** ([`day_filter_bar.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/widgets/day_filter_bar.dart)):
  Interactive filter chips (`All`, `Revision`, `Practice`, `Buffer`) with dynamic day counts.
- **`DayCompletionSheet`** ([`day_completion_sheet.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/widgets/day_completion_sheet.dart)):
  Child modal bottom sheet for marking a day complete: status chips (`completed`, `in_progress`, `skipped`), topic checklist with individual time sliders, notes input, and submission feedback. Wrapped in transparent Material to ensure accessible ListTile ink splashes.
- **`RegenerateDialog`** ([`regenerate_dialog.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/widgets/regenerate_dialog.dart)):
  Parent modal dialog collecting `current_day` (validated between 1 and `totalDays`) with clear explanations of adaptive recalculation consequences.

### 2.6 Pages & Routing
- **`ScheduleGeneratePage`** ([`schedule_generate_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/pages/schedule_generate_page.dart)):
  Parent generation page with baseline assessment picker (Phase 10 history), exam date selector, daily study hours stepper, indeterminate loading screen with live accessibility announcements, and gap #6 unavailable view.
- **`ChildSchedulePage`** ([`child_schedule_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/pages/child_schedule_page.dart)):
  Child main schedule view with progress summary header, week strip, day filter bar, scrollable day cards using Phase 03 `ScheduleCard`, and today highlight.
- **`ParentScheduleViewerPage`** ([`parent_schedule_viewer_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/pages/parent_schedule_viewer_page.dart)):
  Parent schedule viewer with active plan summary, week strip, day list, history navigation button, and overflow menu for adaptive regeneration and status toggling.
- **`DayDetailPage`** ([`day_detail_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/pages/day_detail_page.dart)):
  Detailed topic view with duration, priority pills (`critical`, `high`, `medium`, `low`), subtopics list, study resources list, goals, and milestones. Displays "Mark Day Complete" button for Child and a read-only information banner for Parent.
- **`ScheduleHistoryPage`** ([`schedule_history_page.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/schedule/presentation/pages/schedule_history_page.dart)):
  Parent view of historical study plans with exam type, status pill, progress metrics, and tap-to-inspect navigation.
- **Handoff from Phase 10**:
  [`ParentResultsPage`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/parent/presentation/pages/parent_results_page.dart) features a "Generate Personalized Study Plan" button that routes directly to `ScheduleGeneratePage` with preselected analytics.
- **Routes** ([`routes.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/routes.dart) & [`app_router.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/app_router.dart)):
  - `parentScheduleGenerate` (`/parent/schedule/generate/:childId`)
  - `parentScheduleViewer` (`/parent/schedule/:childId`)
  - `parentScheduleHistory` (`/parent/schedule/:childId/history`)
  - `childSchedule` (`/child/schedule`)
  - `scheduleDayDetail` (`/schedule/day/:scheduleId/:dayNumber`)

---

## 3. Backend Gaps & Nuance Handling

| Gap / Backend Nuance | Implementation Strategy & Resolution |
|---|---|
| **Gap #5-adjacent: `/progress/today` 500 error** | The backend endpoint `GET /api/schedule/progress/today?schedule_id=` encounters an unhandled `AttributeError` when topics exist. Handled non-blockingly via `todayProgressProvider`: errors are caught silently, leaving the main schedule intact with zero synthetic tasks or crashed views. |
| **Gap #5-adjacent: Invalid `paused` status** | The router docstring mentions `paused`, but the backend implementation throws an unhandled error on `paused`. The client restricts status updates strictly to valid enum values: `active`, `completed`, and `abandoned`. |
| **Gap #6: Collection mismatch on generation** | `POST /api/schedule/generate` returns 404 if required backend collections are missing. The client displays `Schedule unavailable — backend change pending` with a Retry button, strictly refusing to fabricate a local plan. |
| **Gap #7: Role token ownership** | All parent schedule calls transmit `sessionManager.requireToken(Role.parent)`. Child progress updates transmit `sessionManager.requireToken(Role.child)`. Prevents 401/403 cross-role authentication rejections. |
| **Exam type mapping** | Backend generation accepts `JEE_MAIN`, `JEE_ADVANCED`, and `NEET`. Phase 08 diagnostic tests allow `JEE_COMBO`. The client automatically maps `JEE_COMBO` to `JEE_MAIN` and displays a prominent derivation note to the parent. |
| **60 s Generation Timeout** | Schedule generation involves heavy AI reasoning pipelines. Dio timeout was explicitly elevated to 60 s for generation and regeneration calls, with indeterminate loading indicators and accessible screen-reader updates. |

---

## 4. Verification & Automated Test Suite

A comprehensive test suite of 48 new tests across 8 test files was authored and executed. All 336 tests in the full application test suite pass with zero errors.

### 4.1 Test Suites Summary
- [`schedule_dtos_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_dtos_test.dart):
  Tests serialization, deserialization, enum mapping, num conversion, defensive null safety, and default fallbacks for all schedule DTOs (7 tests).
- [`schedule_remote_data_source_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_remote_data_source_test.dart):
  Tests all 9 remote HTTP endpoints, query parameter encoding, Bearer token injection, role scoping, and 60 s timeout configuration (9 tests).
- [`schedule_local_data_source_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_local_data_source_test.dart):
  Tests active schedule caching, retrieval, clearing, and day progress tracking in SharedPreferences (4 tests).
- [`schedule_repository_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_repository_test.dart):
  Tests parent repository methods, child repository methods, role scoping assertion, offline fallback, and non-blocking today enrichment handling (8 tests).
- [`schedule_controllers_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_controllers_test.dart):
  Tests `ScheduleGenerateController` state machine, baseline assessment prefetching, `JEE_COMBO` derivation, study hours stepper bounds (2.0–8.0), form validation, duplicate pre-check, gap #6 404 handling, 422 validation, and single in-flight lock (8 tests).
- [`schedule_pages_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_pages_test.dart):
  Tests `ScheduleProgressHeader`, `WeekStripView`, `DayFilterBar`, `ChildSchedulePage`, `ParentScheduleViewerPage`, `DayDetailPage` (both child action & parent read-only banner), `DayCompletionSheet`, `ScheduleHistoryPage`, and `RegenerateDialog` (10 tests).
- [`schedule_flow_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/test/features/schedule/schedule_flow_test.dart):
  Full end-to-end multi-role flow test: Parent generates schedule $\rightarrow$ Child views schedule $\rightarrow$ Child navigates to day detail & marks day complete $\rightarrow$ Parent views history & performs adaptive regeneration (1 comprehensive flow test).
- [`integration_test/schedule_flow_test.dart`](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/integration_test/schedule_flow_test.dart):
  Device-level integration test validating the end-to-end schedule lifecycle with configured backend base URL.

### 4.2 Test Execution Results
```bash
$ flutter analyze
Analyzing Android_App...
No issues found! (ran in 4.4s)

$ flutter test
00:23 +336: All tests passed!
```

---

## 5. Real-Data Audit & Compliance Sign-Off

- [x] **No hardcoded analysis options**: Assessment picker loads exclusively from `analyticsRepository.getStudentHistory(childId)`.
- [x] **No fake schedules or topics**: All schedule days, topics, subtopics, resources, goals, and milestones are derived strictly from backend responses.
- [x] **No fake progress percentages**: All progress values come directly from `ProgressSummary` or `Schedule.overallProgress`.
- [x] **No local schedule generation algorithm**: On 404/500 backend failure, the UI renders `isBackendUnavailable` or error state without local synthetic plans.
- [x] **Strict role separation**: Parent Bearer token is required for generation, status updates, history, and regeneration. Child Bearer token is required for day progress completion.
- [x] **Non-blocking failure isolation**: The `/progress/today` 500 issue is caught and isolated without degrading the primary study schedule.
- [x] **Accessibility compliance**: Screen-reader live regions announce long generation delays; interactive elements feature distinct semantic labels.

All deliverables of Phase 11 are completed, integrated, and verified.
