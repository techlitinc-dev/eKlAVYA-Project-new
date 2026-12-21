# PHASE 08 — Schedule Module

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** AI-generated study schedules end to end: child views schedule + day detail with study materials, parent generates/regenerates and browses history — parity with the website's schedule pages.
**Prerequisites:** Phase 07 (analytics feed schedules).
**Estimated effort:** 3 days.

---

## Task 8.1 — Contract

**Subtasks**

| App page | Route | API (see `endpoints.md` §15–16) | Web equivalent |
|---|---|---|---|
| Child schedule | `/child/schedule` | `GET /api/schedule/{schedule_id}`, day list | `ChildSchedulePage.tsx` |
| Day detail | `/schedule/day/:dayNumber` | day tasks + `GET /api/study-materials/resolve` | `DayDetailPage.tsx` |
| Generate (parent) | `/parent/schedule/generate/:childId` | `POST /api/schedule/generate`, status polling | `ScheduleGeneratePage.tsx` |
| Parent viewer | `/parent/schedule/:childId` | schedule read | `ParentScheduleViewerPage.tsx` |
| History | `/parent/schedule/history/:childId` | history/regenerate endpoints | `ScheduleHistoryPage.tsx` |

Shared-route guard note: `/schedule/day/:dayNumber` must resolve the active role (student session → child context; parent session → viewer context). This is exactly the route class that broke web/Flutter guards (GAP-033) — the Phase-03 strict guards already cover it; add an explicit test here.

---

## Task 8.2 — `features/schedule` data + domain

**Subtasks**

1. `data/datasources/schedule_remote_data_source.dart` — fetch schedule, day detail, generate (sync + async status), regenerate, progress update, study-materials resolve, history. DTOs per `endpoints.md` §15–16.
2. Domain models: `StudySchedule {scheduleId, studentId, exam, startDate, daysTotal, days[], generatedAt, source}`, `DayPlan {dayNumber, date, tasks: [ScheduleTask {taskId, title, subject, topic, durationMinutes, type (study|practice|test|revision), status}]}`, `StudyMaterial {materialId, kind (pdf|video|notes|practice), title, url?, resolvedContent?, resumeFrom?}`.
3. `schedule_repository_impl.dart` with `ApiResult` returns; controller states distinguish loading/content/error per page section.

**Test:** repository/controller unit tests with mocked datasource — fetch/generate/regenerate transitions; progress update optimistic rollback on failure.
**Expected output:** Green.

---

## Task 8.3 — Child schedule page + day detail

**Subtasks**

1. `child_schedule_page.dart` — week strip (7-day selector with completion dots), progress header (days completed/total, animated lavender progress bar), today's card highlighted, upcoming days list; pull-to-refresh; "Due revision" tab when the API reports due items (web parity) with mark-complete.
2. `day_detail_page.dart` — task list as glass cards: subject chip (Physics/Chemistry/Maths/Biology tinted), title, duration, status pill; tap → task sheet: description, study-materials panel (`StudyMaterialsPanel` widget: PDF viewer placeholder → in-app url_launcher or local viewer per kind, video player entry, notes viewer, practice runner launching Phase 10/11 flows, `resume_material_id` honored), mark-complete action writing progress to the API.
3. Empty/error states per section (GAP-043 pattern).

**Test:** widget tests — week strip selection updates day list; progress header math; due-revision mark-complete calls API; task sheet renders each material kind.
**Expected output:** Green.

---

## Task 8.4 — Parent generation + viewer + history

**Subtasks**

1. `schedule_generate_page.dart` — child context card; "Generate AI schedule" CTA → generation status polling (same backoff pattern as Phase 07); live step labels (analyzing diagnostics → planning days → finalizing); honest failure (GAP-038-era: generation 503 when AI unconfigured → show "AI planner unavailable, try later", never fake a schedule).
2. `parent_schedule_viewer_page.dart` — read-only child schedule with week strip + day cards; adherence summary (completed vs planned minutes); "Regenerate" entry (confirm dialog with reason options matching API: `MISSED_SESSION`/`PRACTICE_TEST`).
3. `schedule_history_page.dart` — past schedules list (date range, source badge gemini/fallback, status), view/read-only open, current badge.
4. Multi-child: all parent pages take `childId` param and show the child selector when >1 child.

**Test:** widget tests — generation polling states; regenerate reason dialog; history list; multi-child selector refetch.
**Expected output:** Green.

---

## Task 8.5 — Schedule-test & tracker (parent, web parity)

**Subtasks**

1. `schedule_test_page.dart` — parent schedules a diagnostic/practice test for the child (same fields as web: test type, date, subjects); creates via test-management endpoint used by the web.
2. `scheduled_tests_tracker_page.dart` — list of scheduled tests with status pills and result links → parent results viewer (Phase 07).

**Test:** widget tests — create flow fields; tracker list statuses.
**Expected output:** Green.

---

## Phase 08 test files

`test/features/schedule/**` (repository, controllers, all five pages), shared-route guard test for `/schedule/day/:dayNumber`.

## Expected Output of Phase 08

1. Complete schedule loop on both roles: generate → view → day tasks with materials → progress → regenerate/history.
2. Honest AI-unavailability and fallback-source labeling.

## Definition of Done

- [ ] Day-detail route works for both roles under the strict guards.
- [ ] Generation failure shows honest unavailable state; no fabricated schedule.
- [ ] Materials panel honors resume state and all four kinds.
- [ ] Parity rows implemented.
