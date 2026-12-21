# Phase 08 — Summary & Progress Tracker (`summary.md`)

**Workstream:** Task 2 — Android Application (Flutter)  
**Phase:** 08 — Schedule Module ([`PHASE_08_SCHEDULE_MODULE.MD`](../PHASE_08_SCHEDULE_MODULE.MD))  
**Status:** **COMPLETED & Verified** (Tasks 8.1–8.5 audited and verified on `2026-12-18`; `flutter analyze` zero issues; Phase 08 targeted suite `+108` all passed; full `flutter test` suite `+638` all passed; `flutter build apk --debug` built `build/app/outputs/flutter-apk/app-debug.apk` with exit code `0`).

---

## 1. Phase 08 Progress Tracker

| Item | Description | Status | Key Deliverables |
|---|---|---|---|
| **Task 8.1** | Web-to-app 1:1 contracts & shared-route role guard (`/schedule/day/:dayNumber` / `/schedule/day/:scheduleId/:dayNumber`, `GAP-033`) | **COMPLETED** | [`parity-matrix.md`](../analysis/parity-matrix.md) §8 (`6` rows marked `Implemented`), `lib/router/app_router.dart` (`resolveDayDetailIsParent`), `test/router/app_router_test.dart` |
| **Task 8.2** | `features/schedule` data + domain (`StudySchedule`, `DayPlan`, `ScheduleTask`, `StudyMaterial`, `TopicMaterialBundle`, `DueRevisionItem`, study-materials & revision endpoints, section isolation & optimistic progress rollback) | **COMPLETED** | `lib/features/schedule/domain/models/schedule_models.dart`, `lib/features/schedule/data/{dto/schedule_dtos.dart,datasources/schedule_remote_data_source.dart,repositories/schedule_repository_impl.dart}`, `lib/features/schedule/presentation/{controllers/child_schedule_controller.dart,providers/schedule_providers.dart}`, `test/features/schedule/schedule_domain_and_controller_test.dart` |
| **Task 8.3** | Child schedule page + day detail & `StudyMaterialsPanel` (7-day week strip filtering, animated lavender bar, `"Due revision"` tab with mark-complete, subject-tinted task sheet, 4 material kinds, `resume_material_id`, per-section `GAP-043` isolation) | **COMPLETED** | `lib/features/schedule/presentation/{pages/{child_schedule_page,day_detail_page}.dart,widgets/{schedule_progress_header,week_strip_view,study_materials_panel}.dart}`, `test/features/schedule/schedule_task83_widget_test.dart` |
| **Task 8.4** | Parent schedule generation + viewer + history (child context card, backoff status polling + live step labels, honest `503` AI unavailable state, adherence minutes, `RegenerateDialog` `MISSED_SESSION`/`PRACTICE_TEST` reasons, `gemini`/`fallback` & `Current` history badges, `ParentChildSwitcher`) | **COMPLETED** | `lib/features/schedule/presentation/{controllers/schedule_generate_controller.dart,pages/{schedule_generate_page,parent_schedule_viewer_page,schedule_history_page}.dart,widgets/{parent_child_switcher,regenerate_dialog}.dart}`, `test/features/schedule/schedule_task84_parent_test.dart` |
| **Task 8.5** | Parent schedule-test & scheduled tests tracker (exam selection, target date, 100% subject weights, status pills, `'View results'` → Parent Results Viewer, multi-child switcher) | **COMPLETED** | `lib/features/parent/presentation/{pages/{schedule_test_page,scheduled_tests_tracker_page}.dart,widgets/test_status_detail_sheet.dart}`, `test/features/parent/{schedule_test_page_test,scheduled_tests_tracker_page_test,scheduling_flow_test}.dart` |

---

## 2. Task-by-Task Implementation & Verification Details

### Task 8.1 — Phase 08 Contract & Shared-Route Guard (`GAP-033`)
- Updated [`parity-matrix.md`](../analysis/parity-matrix.md) §8 with all 6 Phase 08 parity rows aligned to web pages (`ChildSchedulePage.tsx`, `DayDetailPage.tsx`, `ScheduleGeneratePage.tsx`, `ParentScheduleViewerPage.tsx`, `ScheduleHistoryPage.tsx`, `ParentPortal.tsx`) and backend routers (`schedule_router.py`, `study_materials_router.py`, `diagnostic_test_router.py`).
- Added `resolveDayDetailIsParent(...)` in `lib/router/app_router.dart` so deep links to `/schedule/day/:dayNumber` and `/schedule/day/:scheduleId/:dayNumber` without navigation `extra` automatically resolve read-only viewer mode (`isParent == true`) for parent sessions and child completion mode (`isParent == false`) for student sessions.
- Added explicit shared-route redirect and live `appRouterProvider` navigation tests in `test/router/app_router_test.dart`.

### Task 8.2 — `features/schedule` Data + Domain
- Added `schedule_models.dart` (`StudySchedule`, `DayPlan`, `ScheduleTask` with `study`/`practice`/`test`/`revision` types and `pending`/`inProgress`/`completed` statuses, `StudyMaterial` with `pdf`/`video`/`notes`/`practice` kinds, `TopicMaterialBundle`, `DueRevisionItem`, `ScheduleGenerationStatus`) plus optional `source` on `Schedule` and `reason` on `RegenerateRequest`.
- Extended `ScheduleRemoteDataSourceImpl` and `ScheduleRepositoryImpl` with `getGenerationStatus`, `resolveStudyMaterials` (`GET /api/study-materials/resolve`), `trackStudyMaterialProgress` (`POST /api/study-materials/progress`), `submitStudyMaterialPractice` (`POST /api/study-materials/practice/{set_id}/submit`), `getDueRevisions` (`GET /api/student/revision/due`), `markRevisionComplete` (`POST /api/student/revision/mark-complete/{topic_id}`), and `reason` forwarding on `regenerateSchedule`, all returning `ApiResult` with strict `Role.parent` / `Role.child` token scoping.
- Added `ChildScheduleController` (`child_schedule_controller.dart`) with independent per-section `ScheduleSectionState` (`loading`/`content`/`error`) and optimistic `updateDayProgressOptimistic` & `markDueRevisionCompleteOptimistic` with automatic pre-mutation rollback on failure.

### Task 8.3 — Child Schedule Page + Day Detail & `StudyMaterialsPanel`
- Updated `ScheduleProgressHeader` (`schedule_progress_header.dart`) to fall back cleanly to local day math when `ProgressSummary.totalDays == 0`, display an animated lavender `LinearProgressIndicator` (`Key('schedule_progress_lavender_bar')`), and prevent horizontal overflow on narrow mobile widths.
- Updated `ChildSchedulePage` (`child_schedule_page.dart`) so tapping days on `WeekStripView` updates the visible day list, pull-to-refresh invalidates all sections independently (`GAP-043`), and a conditional `"Due revision (n)"` tab appears with mark-complete when due items exist.
- Upgraded `DayDetailPage` (`day_detail_page.dart`) with subject-tinted task cards (`Physics`, `Chemistry`, `Maths`, `Biology`), duration pills, tap-to-open task sheets embedding `StudyMaterialsPanel` (`study_materials_panel.dart`), handling `pdf`, `video`, `notes` (`LatexRenderer`), and `practice` (linking to PYQ / Custom Test flows) while honoring `resume_material_id`.

### Task 8.4 — Parent Generation + Viewer + History
- Added `ParentChildSwitcher` (`parent_child_switcher.dart`) powered by `parentLinkedChildrenProvider` across parent schedule screens whenever more than one child is linked, refetching active data on selection.
- Upgraded `ScheduleGenerateController` and `ScheduleGeneratePage` with a child context card, exponential backoff polling (`2s -> 4s -> 8s -> 16s -> 30s` cap), live step labels (`Analyzing diagnostics` → `Planning days` → `Finalizing schedule`), and honest HTTP `503` handling (`"AI planner unavailable, try later"`, never fabricating a schedule per `GAP-038`).
- Upgraded `ParentScheduleViewerPage` with adherence minutes (`completed / planned min completed`), inline `"Regenerate"` button, `isParent: true` day drill-down, and `RegenerateDialog` reason selection (`MISSED_SESSION`, `PRACTICE_TEST`).
- Upgraded `ScheduleHistoryPage` with date ranges, `Gemini AI` / `Fallback` source badges, status pills, `Current` badge on active plans, and read-only plan inspection.

### Task 8.5 — Parent Schedule-Test & Scheduled Tests Tracker
- Integrated `ParentChildSwitcher` into `ScheduleTestPage` and `ScheduledTestsTrackerPage` for multi-child management.
- Verified end-to-end exam scheduling fields (exam selector, target date, 100% subject weightages) and tracker status pills (`Pending`, `Scheduled`, `In Progress`, `Completed`, `Expired`) with `TestStatusDetailSheet` linking completed tests to `/parent/results?analyticsId=...`.

---

## 3. Definition of Done Audit (`PHASE_08_SCHEDULE_MODULE.MD`)

- [x] **Day-detail route works for both roles under the strict guards** — verified in `app_router.dart` (`resolveAppRedirect`, `resolveDayDetailIsParent`) and `test/router/app_router_test.dart`.
- [x] **Generation failure shows honest unavailable state; no fabricated schedule** — verified in `schedule_generate_controller.dart`, `schedule_generate_page.dart`, `schedule_controllers_test.dart`, and `schedule_task84_parent_test.dart`.
- [x] **Materials panel honors resume state and all four kinds** — verified in `schedule_models.dart`, `study_materials_panel.dart`, and `schedule_task83_widget_test.dart`.
- [x] **Parity rows implemented** — all 6 §8 rows marked `Implemented` in [`parity-matrix.md`](../analysis/parity-matrix.md).

---

## 4. Verification Results (`2026-12-18`)

| Check (from `Android_App/`) | Command | Outcome |
|---|---|---|
| Static analysis | `flutter analyze` | **No issues found!** (`ran in 2.5s` targeted / `5.7s` full) |
| Targeted Phase 08 suite | `flutter test test/features/schedule/ test/router/app_router_test.dart test/features/parent/scheduled_tests_tracker_page_test.dart test/features/parent/schedule_test_page_test.dart test/features/parent/scheduling_flow_test.dart` | **`00:44 +108: All tests passed!`** |
| Full project test suite | `flutter test` | **`01:17 +638: All tests passed!`** |
| Debug APK build | `flutter build apk --debug` | **`✓ Built build/app/outputs/flutter-apk/app-debug.apk`** (Gradle `assembleDebug` `59.8s`, exit code `0`) |
