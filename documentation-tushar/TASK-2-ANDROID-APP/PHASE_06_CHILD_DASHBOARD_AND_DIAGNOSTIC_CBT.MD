# PHASE 06 — Child Dashboard & Diagnostic CBT Runner

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The student home and the exam hall: dashboard habit loop (countdown, Concept Wall, Daily Dose, heatmap, leagues, assigned tests) plus the fullscreen offline-safe diagnostic CBT with the NTA question palette.
**Prerequisites:** Phases 03–05 (student session).
**Estimated effort:** 4–5 days.

---

## Task 6.1 — Contract

**Subtasks**

| App page | Route | API | Web equivalent |
|---|---|---|---|
| Child dashboard | `/child/dashboard` | `GET /api/hermes/today`, `GET /api/testing/diagnostic/list`, `GET /api/targets/heatmap`, `GET /api/targets/league` (see endpoints.md §10–11, §14–15) | `StudentDashboard.tsx` |
| Test instructions | `/child/tests/:testId/instructions` | `GET /api/testing/diagnostic/{test_id}` | instructions modal |
| CBT runner | `/child/tests/:testId/runner` | `POST /api/testing/diagnostic/start`, `POST /api/testing/diagnostic/submit` | web CBT |
| Submission status | `/child/tests/:testId/submission` | submission status polling | status page |

Palette states (parity with web NTA CBT): `notVisited` (glass), `notAnswered` (rose outline), `answered` (emerald fill), `markedForReview` (violet fill), `answeredAndMarked` (violet fill + emerald dot).

---

## Task 6.2 — `features/dashboard` (student home)

**Subtasks**

1. Data layer: `child_dashboard_remote_data_source.dart` — parallel `Future.wait` of: today's summary (Hermes), assigned diagnostic list, heatmap month, league. `ChildDashboardRepository` aggregates into `ChildDashboardState`.
2. `child_dashboard_controller.dart` — `StateNotifier<ChildDashboardState>` with `copyWith` state: loading flags per section, errors per section (a failing section must not blank the page — mirrors GAP-043 fix pattern).
3. `child_dashboard_page.dart` sections (order matches web):
   - **Header** — greeting + exam countdown card (days remaining from `/api/hermes/today`, big number, lavender ring).
   - **Concept Wall banner** — if a locked topic exists: amber glass banner "Concept Wall: <topic>" + CTA to mentor (Phase 09).
   - **Assigned tests** — list with status pills (`Scheduled`/`In Progress`/`Submitted`), tap → instructions page.
   - **Daily Dose** — 5-question sprint card with today's progress (web parity: start → answer → submit → refresh).
   - **Heatmap** — last 3 months grid (GitHub-style, 5 levels from emerald scale; web heatmap tokens), month pager.
   - **League card** — current league, rank, weekly points, top-3 podium row.
   - **Quick links** — PYQ practice, custom test, revision, tools (routes to Phases 10–12).
4. Every section: `SkeletonLoader` while loading, `EmptyState` when legitimately empty, inline retry on error.

**Test:** controller test (mocked repo — one section failing → others still render); widget test of each section with fixture states; heatmap cell math (date → column/row).
**Expected output:** Green.

---

## Task 6.3 — Offline-safe CBT engine (`features/test_engine`)

Build this as a **shared engine** reused by diagnostic (this phase) and custom tests (Phase 11).

**Subtasks**

1. `data/models/cbt_models.dart` — `CbtTestPayload {testId, title, durationSeconds, serverDeadlineIso?, questions: [CbtQuestion {id, type (mcq|nat), statementHtml, options?, correctKey? (nullable — not stored for graded security, present only for practice), marksCorrect, marksNegative}]}`, `PaletteEntry {status, selectedOption?, numericAnswer?, timeSpentSeconds}`.
2. `data/datasources/cbt_local_store.dart` — `shared_preferences` JSON, **owner-scoped + versioned keys**: `eklavya.cbt.v1.<studentId>.<testId>.{payload,palette,index,secondsLeft,deadline}`. API: `save*`, `load*`, `clear(testId)`, `clearAllFor(studentId)`. Absolute deadline from server when available else local start + duration.
3. `presentation/controllers/test_session_controller.dart` — `StateNotifier<TestSessionState>`:
   - `start(payload)` — persist full payload **before** the timer starts; seed palette `notVisited`; restore-or-start logic.
   - Actions: `saveAndNext(option|numeric)`, `markForReview`, `clearResponse`, `jumpTo(index)` — each updates in-memory state synchronously (<5 ms) and debounces (50 ms) a local persist.
   - `tick()` every 1 s against the **absolute deadline** (device-clock-change safe); auto-submit at 0.
   - `submit()` — builds the submit request; on `network` error enqueues `pending_submission_<testId>` and registers a connectivity retry exactly once (idempotency key = `<studentId>:<testId>`).
   - `restore()` — on page reload/process death, reloads payload + palette + index + remaining seconds; validates owner == current student, else clears and restarts (GAP-009 pattern).
4. Timer expiry and manual submit both route through the same single-flight submit path.

**Files:** `lib/features/test_engine/**`.

**Test:** `test/features/test_engine/cbt_local_store_test.dart` + `test_session_controller_test.dart`:
- persist/restore round-trip preserves every field;
- Account A cannot restore Account B's test (owner check);
- deadline math: timer cannot exceed stored deadline; device clock jumps don't extend time;
- offline submit enqueues exactly one pending record; retry on reconnect submits once (double-submit impossible);
- palette mutations update state <5 ms (measured in debugPrint test).
**Expected output:** Green.

---

## Task 6.4 — Test instructions page

**Subtasks**

1. `child_test_instructions_page.dart` — glass card: test meta (questions count, duration, marking scheme +4/−1 or exam-appropriate), syllabus topics chips, rules list (same copy as web), "Start Test" CTA → `POST /api/testing/diagnostic/start` → fetch/confirm payload → `context.push('/child/tests/:testId/runner')`.
2. If a stored in-progress session exists for this test: "Resume Test" primary + "Restart" secondary (restart clears local state and re-starts).

**Test:** widget tests — start/resume/restart paths.
**Expected output:** Green.

---

## Task 6.5 — CBT runner page (fullscreen)

**Subtasks**

1. `child_test_runner_page.dart` — immersive fullscreen (hide system UI via `SystemChrome.setEnabledSystemUIMode(immersiveSticky)`, restore on exit):
   - **Top bar** — test title, countdown chip (turns rose under 5 min), "Submit" button.
   - **Question area** — scrollable: question number + type chip, `LatexRenderer` statement, MCQ option list (letter tile + LaTeX content, selected = emerald tint) or NAT numeric keypad (0–9, ., −, clear, submit) with input field.
   - **Action row** — `Mark for Review & Next`, `Clear Response`, `Save & Next` (web order/labels).
   - **Bottom sheet palette** — draggable NTA grid: numbered squares colored by palette state, legend row, counts summary (Answered X, Not Answered Y, Marked Z, Not Visited W).
   - Landscape support: palette becomes a right rail.
2. Question timer per question accumulates `timeSpentSeconds` (measured, never constant — GAP-009).
3. Submit flow — summary `GlassDialog` (counts + "time left" warning) → confirm → `controller.submit()` → `/child/tests/:testId/submission`.
4. Back-guard: system back opens the summary dialog instead of exiting (prevent accidental quit).

**Test:** widget tests — all palette state colors; save/mark/clear flows; submit dialog math; back-guard; landscape layout smoke.
**Expected output:** Green.

---

## Task 6.6 — Submission status page

**Subtasks**

1. `child_submission_status_page.dart` — states from the submission/status endpoint: queued-offline (honest "will submit when online" with connectivity icon), submitted (auto-advance notice → results, Phase 07), duplicate-submit 409 (treat as success — idempotency), error with retry.
2. Clear the local CBT store only after confirmed server acceptance.

**Test:** widget tests per state; controller test asserts local store cleared only on confirmed submit.
**Expected output:** Green.

---

## Phase 06 test files

`test/features/dashboard/**`, `test/features/test_engine/**`, `test/features/child/pages/{child_test_instructions_page,child_test_runner_page,child_submission_status_page}_test.dart`.

## Expected Output of Phase 06

1. Student dashboard with every web section and honest per-section error handling.
2. A shared, offline-safe, owner-scoped CBT engine powering the diagnostic runner — the same engine Phase 11 reuses.

## Definition of Done

- [ ] Refresh/process-death restore preserves palette, index, per-question time, and remaining time.
- [ ] Cross-account restore blocked; offline submit queues exactly once.
- [ ] Palette matches NTA five-state contract.
- [ ] Parity rows implemented.
