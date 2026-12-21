# Phase 11 — Summary & Progress Tracker (`summary.md`)

**Workstream:** Task 2 — Android Application (Flutter)  
**Phase:** 11 — Custom Test Generator & NTA CBT ([`PHASE_11_CUSTOM_TEST_CBT.MD`](../PHASE_11_CUSTOM_TEST_CBT.MD))  
**Status:** **COMPLETED & Verified** (Tasks 11.1–11.4 implemented and verified on `2026-12-21`; `flutter analyze` zero issues across `Android_App`; `flutter test test/features/test_engine/ test/features/custom_test/` `+28` all passed).

---

## 1. Phase 11 Progress Tracker

| Item | Description | Status | Key Deliverables |
|---|---|---|---|
| **Task 11.1** | Web-to-app 1:1 parity contract for Custom Test Generator & NTA CBT (`/child/tests/custom/step1`, `/child/tests/custom/step2`, `/child/tests/custom/:testId/runner`, `/child/homework/join`, `/child/tests/custom/report`, Phase-06 engine reuse, `GAP-009`, `GAP-015`) | **COMPLETED** | [`parity-matrix.md`](../analysis/parity-matrix.md) §11 (`STU-TEST-CTG`, `STU-TEST-CUSTOM-CBT`, `STU-TEST-HW`, `PAR-ASSIGN-CREATE` marked `Implemented`) |
| **Task 11.2** | CTG wizard (`ctg_step1_page.dart`, `ctg_step2_page.dart`, `ctg_controller.dart` stepper clamping, custom duration `30–180`, summary strip, validation, pre-timer payload persist per `GAP-009`) | **COMPLETED** | `lib/features/custom_test/data/{dtos/ctg_dtos.dart,datasources/custom_test_remote_data_source.dart,datasources/cbt_local_store.dart,repositories/custom_test_repository_impl.dart}`, `lib/features/custom_test/presentation/{pages/ctg_step1_page.dart,pages/ctg_step2_page.dart,controllers/ctg_controller.dart}`, `test/features/custom_test/custom_test_test.dart` |
| **Task 11.3** | Custom CBT runner & analysis (`CustomTestRunnerPage` reusing Phase-06 `TestSessionController` + `CustomCbtSubmissionGateway`, section palette tabs in `CbtPaletteGrid`, exam-derived marking scheme banner, custom analysis hand-off to `ChildResultsPage`) | **COMPLETED** | `lib/features/custom_test/data/repositories/custom_cbt_submission_gateway.dart`, `lib/features/custom_test/presentation/{providers/custom_test_providers.dart,pages/custom_test_runner_page.dart}`, `lib/features/test_engine/presentation/widgets/cbt_palette_grid.dart`, `test/features/custom_test/custom_test_test.dart` |
| **Task 11.4** | Homework join & assignments (`HomeworkJoinPage` 6-char code lookup, assignment summary card, `"Start Assignment"` timed runner with answered/not-answered states, submit score + rank card, `GAP-015` `HomeworkBuilderPage` restricted-creation notice) | **COMPLETED** | `lib/features/custom_test/presentation/pages/homework_join_page.dart`, `lib/features/parent/presentation/pages/homework_builder_page.dart`, `test/features/custom_test/custom_test_test.dart` (`+15` passed) |

---

## 2. Task-by-Task Implementation & Verification Details

### Task 11.1 — Phase 11 Feature Contracts
- Added §11 in [`parity-matrix.md`](../analysis/parity-matrix.md) mapping all 5 Phase 11 surfaces against [`StudentTestsAndCbt.tsx`](../../../Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx), [`marks_router.py`](../../../Backend/routers/marks_router.py), and [`routes.dart`](../../../Android_App/lib/router/routes.dart), including `GAP-009` pre-timer persistence and `GAP-015` SuperAdmin-only assignment creation.

### Task 11.2 — CTG Wizard
- Restored `ctg_dtos.dart`, `custom_test_remote_data_source.dart`, `cbt_local_store.dart`, and `custom_test_repository_impl.dart`.
- Upgraded `CtgStep1Page` and `CtgStep2Page` to Light Lavender Luxury tokens (`EklavyaColors`, `EklavyaTypography`, `EklavyaSpacing`) with multi-select subject `GlassCard`s showing `availableQuestions` counts, per-chapter allocation steppers clamped at `0..chapter.totalQuestions`, suggested duration chips (`30/45/60/90/180`) + custom minutes input (`30–180`), and a summary strip (`totalAllocated` questions, `durationMinutes` min).
- Added `validateWizard()` and clamped `setAllocation(...)` in `CtgController` so invalid states (`totalAllocated < 1`, duration outside `30–180`, allocation > available) block `POST /api/custom-test/generate`.

### Task 11.3 — Custom CBT Runner (Engine Reuse)
- Added `CustomCbtSubmissionGateway` (`POST /api/custom-test/submit`), `customTestToCbtPayload` (exam-derived marking: `+4 / -1` default, `+1 / 0` for MHT-CET), and `customAnalysisToReportPayload` (`type: 'custom'`, omitting percentile when absent).
- Wired `customCbtSessionControllerProvider` (`TestSessionController` + `cbtLocalStoreProvider`) in `custom_test_providers.dart`.
- Added optional `visibleIndices` filtering to `CbtPaletteGrid` and rewrote `CustomTestRunnerPage` to drive `customCbtSessionControllerProvider` with immersive sticky mode, marking scheme banner, multi-subject section tabs filtering the palette, `CbtNatKeypad`, `LatexRenderer`, submit summary dialog, and owner-scoped `GET /api/custom-test/analysis/{test_id}` hand-off to `ChildResultsPage`.

### Task 11.4 — Homework Join + Assignments
- Upgraded `HomeworkJoinPage` so 6-character join-code lookup displays an assignment summary card (`title`, `subject`, `totalQuestions`, `timeLimitMinutes`, `dueDate`, `"Start Assignment"`) before launching the timed assignment runner (live countdown timer + answered/not-answered counts without palette marking) → `"Submit Assignment"` → score & class rank card.
- Verified `HomeworkBuilderPage` surfaces the `GAP-015` restricted-creation notice for parent accounts.

---

## 3. Definition of Done Audit (`PHASE_11_CUSTOM_TEST_CBT.MD`)

- [x] **Custom runner reuses the shared engine (no forked palette/timer logic)** — verified via `customCbtSessionControllerProvider` (`TestSessionController`), `CbtPaletteGrid`, and `CbtNatKeypad`.
- [x] **Offline/restore/idempotency guarantees identical to diagnostic (engine-level)** — verified across `test/features/test_engine/` (`+13`) and `test/features/custom_test/` (`+15`).
- [x] **Analysis view renders custom payload with owner-scoped fetch** — verified via `customAnalysisToReportPayload` → `ChildResultsPage`.
- [x] **Parity rows implemented** — all 5 §11 rows marked `Implemented` in [`parity-matrix.md`](../analysis/parity-matrix.md).

---

## 4. Verification Results (`2026-12-21`)

| Check (from `Android_App/`) | Command | Outcome |
|---|---|---|
| Full static analysis | `flutter analyze` | **No issues found!** (`ran in 2.0s`) |
| Shared engine + Phase 11 tests | `flutter test test/features/test_engine/ test/features/custom_test/` | **`00:04 +28: All tests passed!`** (`+13` `test_engine` + `+15` `custom_test`) |
