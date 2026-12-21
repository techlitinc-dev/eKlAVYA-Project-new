# Phase 06 — Summary & Progress Tracker (`summary.md`)

**Workstream:** Task 2 — Android Application (Flutter)  
**Phase:** 06 — Child Dashboard & Diagnostic CBT Runner ([`PHASE_06_CHILD_DASHBOARD_AND_DIAGNOSTIC_CBT.MD`](../PHASE_06_CHILD_DASHBOARD_AND_DIAGNOSTIC_CBT.MD))  
**Status:** **COMPLETED & Verified** (Tasks 6.1–6.6 implemented and verified on `2026-12-18`; `flutter analyze` zero issues; full `flutter test` suite `+601` all passed; `flutter build apk --debug` built `build/app/outputs/flutter-apk/app-debug.apk` with exit code `0`).

---

## 1. Phase 06 Progress Tracker

| Item | Description | Status | Key Deliverables |
|---|---|---|---|
| **Task 6.1** | Web-to-app 1:1 contracts (`StudentDashboard`, `StudentTestsAndCbt`, 5-state NTA palette, `GAP-009` & `GAP-043`) | **COMPLETED** | [`parity-matrix.md`](../analysis/parity-matrix.md) §6 (`4` rows marked `Implemented`) |
| **Task 6.2** | `features/dashboard` (parallel student home habit loop & per-section error isolation) | **COMPLETED** | `lib/features/dashboard/{data/datasources/child_dashboard_remote_data_source.dart,data/repositories/child_dashboard_repository_impl.dart,domain/models/heatmap_grid.dart,domain/repositories/child_dashboard_repository.dart,presentation/controllers/child_dashboard_controller.dart,presentation/providers/dashboard_providers.dart,presentation/widgets/dashboard_sections.dart,presentation/pages/child_dashboard_page.dart}`, `lib/router/app_router.dart`, `test/features/dashboard/{heatmap_grid_test,child_dashboard_controller_test,child_dashboard_page_test}.dart` |
| **Task 6.3** | Offline-safe shared CBT engine (`features/test_engine` reusable in Phase 11) | **COMPLETED** | `lib/features/test_engine/{data/models/cbt_models.dart,data/datasources/cbt_local_store.dart,domain/cbt_submission_gateway.dart,presentation/controllers/test_session_controller.dart,presentation/providers/test_engine_providers.dart}`, `test/features/test_engine/{cbt_local_store_test,test_session_controller_test}.dart` |
| **Task 6.4** | Test instructions page (metadata, syllabus topics chips, web rules copy, start/resume/restart) | **COMPLETED** | `lib/features/child/presentation/pages/child_test_instructions_page.dart`, `lib/features/child/presentation/controllers/test_session_controller.dart`, `test/features/child/pages/child_test_instructions_page_test.dart` |
| **Task 6.5** | Fullscreen CBT runner (`immersiveSticky`, 5-state palette, NAT keypad, back-guard) | **COMPLETED** | `lib/features/child/presentation/pages/child_test_runner_page.dart`, `lib/features/test_engine/presentation/widgets/{cbt_palette_grid.dart,cbt_nat_keypad.dart}`, `lib/features/test_engine/presentation/providers/test_engine_providers.dart`, `test/features/child/pages/child_test_runner_page_test.dart` |
| **Task 6.6** | Submission status page (queued-offline, submitted + auto-advance notice, 409 idempotent, error retry) | **COMPLETED** | `lib/features/child/presentation/pages/child_submission_status_page.dart`, `test/features/child/pages/child_submission_status_page_test.dart`, `test/features/child/{test_taking_pages_test,test_taking_flow_test}.dart` |

---

## 2. Task-by-Task Implementation Details

### Task 6.1 — Phase 06 Contract
- Added §6 (`Phase 06 Feature Contracts`) to [`parity-matrix.md`](../analysis/parity-matrix.md), aligning Flutter routes (`/child/dashboard`, `/child/tests/:testId/instructions`, `/child/tests/:testId/runner`, `/child/tests/:testId/submission`) with the backend endpoints (`/api/hermes/today`, `/api/diagnostic-test/*`, `/api/targets/*`, `/api/leaderboard/achievements`) and web equivalents (`StudentDashboard.tsx`, `StudentTestsAndCbt.tsx`).
- Defined the 5-state NTA palette color contract (`notVisited`, `notAnswered`, `answered`, `markedForReview`, `answeredAndMarked`) and `GAP-009` / `GAP-029` / `GAP-043` invariants.

### Task 6.2 — `features/dashboard` (Student Home)
- `ChildDashboardRemoteDataSource` + `ChildDashboardRepositoryImpl` load Hermes daily summary, assigned diagnostic tests, Daily Dose, 3-month activity heatmap grid, and weekly league leaderboard in parallel via `Future.wait`.
- `ChildDashboardController` maintains independent `SectionLoadState` flags (`loading`, `data`, `error`) per section (`GAP-043`), so a failing endpoint shows an inline retry control without blanking other sections.
- `HeatmapGrid` maps date keys to column/row coordinates across a 3-month GitHub-style emerald intensity scale with month navigation in `child_dashboard_page.dart`.

### Task 6.3 — Shared Offline-Safe CBT Engine (`features/test_engine`)
- `cbt_models.dart`: `CbtTestPayload` (`fromDiagnosticTest`, strips `correctKey` at rest for non-practice tests while preserving it when `isPractice == true`), `CbtQuestion`, `CbtOption`, `CbtQuestionType` (`mcq | nat`), `PaletteStatus`, `PaletteEntry` (tracking `timeSpentSeconds`), `CbtRestoredSession`, `CbtSubmissionPayload`, `PaletteSummaryCounts`, and `CbtSubmissionOutcome`.
- `cbt_local_store.dart`: `CbtLocalStoreImpl` persists session state to `SharedPreferences` under owner-scoped + versioned keys (`eklavya.cbt.v1.<studentId>.<testId>.{payload,palette,index,secondsLeft,deadline}` plus `eklavya.cbt.v1.pending_submission_<testId>_<studentId>`), enforces active-owner boundaries, and blocks/clears foreign-account restore attempts (`GAP-009`).
- `test_session_controller.dart`: `TestSessionController` persists payload before starting the 1s countdown, performs synchronous (`< 5 ms`, observed `saveAndNext=1543 us`, `markForReview=477 us`, `clearResponse=259 us`, `jumpTo=274 us`) palette mutations with `50 ms` debounced local persistence, clamps countdown against UTC server/local deadline and monotonic `Stopwatch` (preventing device clock manipulation), executes single-flight `submit()` with `<studentId>:<testId>` idempotency key, treats HTTP `409 Conflict` as `duplicateConflictSuccess`, and queues `queuedOffline` with single-shot reconnect retry.

### Task 6.4 — Test Instructions Page
- `ChildTestInstructionsPage` (`lib/features/child/presentation/pages/child_test_instructions_page.dart`) displays test metadata (`minutes`, `questions`, `totalMarks`, `Scheme: +4 / -1`), extracted `Syllabus Topics` chips, `General Instructions` rules copy, `Sections`, and 4 mandatory `Candidate Declarations` checkboxes.
- Detects saved sessions across both `CbtLocalStore` and legacy storage to show **`Resume Test`** (restores state -> `context.push('/child/tests/:testId/runner')`) and **`Restart`** (clears local state, calls `POST /api/diagnostic-test/{test_id}/start`, re-initializes session -> pushes runner).
- Updated `features/child/.../test_session_controller.dart` `startTest` to await `POST /api/diagnostic-test/{test_id}/start` and confirm payload before entering `inProgress`.

### Task 6.5 — Fullscreen CBT Runner Page
- `ChildTestRunnerPage` (`lib/features/child/presentation/pages/child_test_runner_page.dart`) enters `SystemUiMode.immersiveSticky` on mount and restores `SystemUiMode.edgeToEdge` on dispose.
- Renders a compact top bar with test title, countdown chip (turns rose below `300s`), portrait palette button, and `Submit` button; scrollable question body with question number, type chip (`MCQ` / `NAT`), subject chip, per-question elapsed `timeSpentSeconds` chip, `LatexRenderer`, emerald-tinted MCQ tiles, or `CbtNatKeypad` (`0–9`, `.`, `-`, `⌫`, `Clear`, `Apply Answer`).
- Renders action bar in web order (`Mark for Review & Next`, `Clear Response`, `Save & Next`), portrait `DraggableScrollableSheet` bottom-sheet palette vs. landscape right rail (`cbt_landscape_right_rail`), system back-guard (`PopScope`) opening `Submit Test?` `GlassDialog` with palette counts and remaining-time warning, and routes confirmed submissions to `/child/tests/:testId/submission`.

### Task 6.6 — Submission Status Page
- `ChildSubmissionStatusPage` (`lib/features/child/presentation/pages/child_submission_status_page.dart`) renders `submitting`, `queuedOffline` (offline icon + `"will submit when online"` notice + `Retry Now`, keeping local store intact), `submitted` (auto-advance notice + `ResultCard` + section breakdown), `duplicateConflictSuccess` (`409` idempotent confirmation), and `failed` (`Retry Submission` while preserving local store until confirmed server acceptance).
- Direct deep-link access probes `CbtLocalStore.loadPendingSubmission` and `GET /api/diagnostic-test/{test_id}/status` cleanly.

---

## 3. Verification Results (`2026-12-18`)

| Check (from `Android_App/`) | Command | Outcome |
|---|---|---|
| Full static analysis | `flutter analyze` | **No issues found!** (`ran in 2.0s`) |
| Dashboard suite (Task 6.2) | included in `flutter test` (`test/features/dashboard/` + `test/features/child/child_dashboard_page_test.dart`) | **Passed** |
| Shared CBT engine (Task 6.3 + 6.6 store guard) | `flutter test test/features/test_engine/` | **Passed** (palette mutations `< 5 ms`; offline queue; single-flight & `409`; `500` error preserves store until retry) |
| Phase 06 pages (Tasks 6.4–6.6 + E2E flow) | included in `flutter test` (`test/features/child/pages/` + `test_taking_pages_test.dart` + `test_taking_flow_test.dart`) | **Passed** |
| Full project test suite | `flutter test` | **`01:05 +601: All tests passed!`** |
| Debug APK build | `flutter build apk --debug` | **`✓ Built build/app/outputs/flutter-apk/app-debug.apk`** (exit code `0`) |
