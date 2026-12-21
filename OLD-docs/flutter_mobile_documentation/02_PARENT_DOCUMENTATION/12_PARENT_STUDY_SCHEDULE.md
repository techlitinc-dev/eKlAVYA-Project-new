# Parent Module — Study Schedule (AI Plan Generation, Viewer, Regeneration & History)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Study Schedule (Generate Personalized Study Plan, Active Plan Viewer, Day Detail, Regenerate, Pause/Abandon & Schedule History) |
| **Persona** | Parent (generates, regenerates & monitors linked child's plan; read-only on daily progress check-ins); Student (executes plan & logs progress via `STU-15`) |
| **Module ID** | `PAR-12` |
| **Priority** | **P1** (**Web `?analyticsId=` pre-selection leaves `examType = JEE_MAIN` with no exam selector** `PAR12-GAP-02`; **Flutter ignores `initialAnalyticsId` & silently maps `MHT_CET → JEE_MAIN`** `PAR12-GAP-01`; **Web passes `0–100` into `0–1` `GlassProgress` → any day ≥1% shows 100%** `PAR12-GAP-05`; **`403` swallowed as "No Active Schedule" / `404` shown as "BACKEND UNAVAILABLE"** `PAR12-GAP-03`; **no Pause/Abandon UI** `PAR12-GAP-07`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-05` (target exam & subject weightages), `PAR-06` (`PAR06-GAP-04` unsorted/pre-limited analytics history), `PAR-07` (diagnostic completion → `analytics_id`), `PAR-10` (`PAR10-GAP-05` Dashboard upcoming tasks), `PAR-11` (report `Generate Personalized Study Plan` CTA), `STU-15` (`15_STUDENT_PERSONALIZED_STUDY_PLAN.md` — **shared backend schedule engine & `STU15-GAP-01..11`**, which block this module end-to-end) |
| **Current implementation status** | **Backend:** Full `/api/schedule*` surface exists with `verify_schedule_access` (Student self / linked Parent / SuperAdmin), **but is blocked by shared engine defects `STU15-GAP-01..08`** (partial-progress `500`, unchecked `analytics_id` owner, `PUT` mass assignment & missing `paused`, past-exam `500`/dropped history, silent deterministic fallback, dead adaptive triggers, event-loop blocking, progress-math/streak bugs) · **Web:** `ScheduleGeneratePage.tsx`, `ParentScheduleViewerPage.tsx`, `ScheduleHistoryPage.tsx`, `DayDetailPage.tsx` exist, but **`?analyticsId=` skips exam-type derivation (defaulting to `JEE_MAIN`)** (`PAR12-GAP-02`), **`GlassProgress` receives `0–100` instead of `0–1`** (`PAR12-GAP-05`), **day status is derived from day type**, **`getActiveSchedule` swallows `403` as `null`**, **UTC/local "today" mismatch**, and **no Pause/Abandon UI** (`PAR12-GAP-03/06/07`) · **Flutter:** `ScheduleGeneratePage`, `ParentScheduleViewerPage`, `ScheduleHistoryPage`, `RegenerateDialog` exist, but **`initialAnalyticsId` is ignored**, **`MHT_CET` silently maps to `JEE_MAIN`**, **`404` renders "BACKEND UNAVAILABLE — backend change pending"**, **`_overriddenSchedule` shadows refreshes**, **history ring uses day-count % vs. hour-weighted header %**, **no `DELETE` binding or Pause/Abandon UI**, and **`422` list details can crash `Map<String, String>.from`** (`PAR12-GAP-01/03/04/07/08`) |
| **Source files analysed** | `Backend/routers/schedule_router.py`, `Backend/services/{schedule_service,adaptive_scheduler,progress_tracker}.py`, `Backend/models/schedule_models.py`, `Frontend_Website/src/services/scheduleApi.ts`, `Frontend_Website/src/pages/parent/{ScheduleGeneratePage,ParentScheduleViewerPage,ScheduleHistoryPage}.tsx`, `Frontend_Website/src/pages/schedule/DayDetailPage.tsx`, `Frontend_Website/src/components/glass/{ScheduleCard,GlassProgress}.tsx`, `Frontend_Website/src/App.tsx`, `Android_App/lib/features/schedule/{data/datasources/{schedule_remote_data_source,schedule_local_data_source}.dart,data/repositories/schedule_repository_impl.dart,data/dto/schedule_dtos.dart,presentation/providers/schedule_providers.dart,presentation/controllers/schedule_generate_controller.dart,presentation/pages/{schedule_generate_page,parent_schedule_viewer_page,schedule_history_page,child_schedule_page}.dart,presentation/widgets/{regenerate_dialog,schedule_progress_header,week_strip_view,day_filter_bar}.dart}`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Convert a child's diagnostic evaluation (`PAR-06` / `PAR-11`) into a **time-bound, day-by-day Personalized Study Plan** that fits the family's target exam date and daily study capacity (2–8 hrs/day), and let parents monitor execution and re-plan when the child falls behind.
- **Who uses it:**
  - **Parent:** Selects baseline assessment → sets target exam date & daily hours → generates plan → views progress, regenerates remaining days, pauses/abandons outdated plans, and browses history.
  - **Student:** Views today's tasks and marks days/topics complete (`STU-15`).
- **Expected outcome:**
  - Generating from a report pre-selects **that exact report and its exam track** (NEET → NEET, JEE Advanced → JEE Advanced, MHT-CET → MHT-CET or an explicit warning).
  - Parents see accurate progress bars, real upcoming tasks, and honest AI/fallback status.
  - Regenerating, pausing, and abandoning plans work reliably without losing history or showing stale local state.

---

## C. Existing Application Analysis

### C.1 Generation Entry Points & Baseline Pre-Selection (`PAR12-GAP-01`, `PAR12-GAP-02`)

- **Routes:**
  - Web: `/parent/schedule/generate/:childId?` (`App.tsx:317` → `ScheduleGeneratePage.tsx`); accepts `?analyticsId=`.
  - Flutter: `/parent/schedule/generate/:childId` (`AppRoutes.scheduleGenerate`, `app_router.dart` passes `initialAnalyticsId` from `?analyticsId=`).
- **Flutter defect (`PAR12-GAP-01`):**
  - `ScheduleGeneratePage` stores `initialAnalyticsId` (`schedule_generate_page.dart:24, 28`) but **never passes it to `ScheduleGenerateController`**.
  - `scheduleGenerateControllerProvider` (`schedule_generate_controller.dart:272-283`) is `.family(..., String childId)`; `loadPrefetchData()` (`:104-123`) fetches `getStudentHistory(childId, limit: 10)` and **always selects `list.first`** (`:114`) — ignoring the report the parent came from. Because backend history is unsorted and pre-limited (`PAR06-GAP-04`), `list.first` may be an old report!
- **Web defect (`PAR12-GAP-02`):**
  - `ScheduleGeneratePage.tsx:32` initializes `selectedAnalyticsId = initialAnalyticsId`, and `:33` initializes `examType = 'JEE_MAIN'`.
  - In `loadData()` (`:75-86`), exam-type derivation is wrapped in **`if (data.length > 0 && !selectedAnalyticsId)`** — so when `?analyticsId=` is present, **`examType` is never updated** from the pre-selected report!
  - The Web form (`:281-423`) has **no exam-type selector** — the parent cannot correct it without manually re-clicking the report card.
- **Exam-type mapping (`PAR12-GAP-01`):**
  - Flutter `submitForm` (`schedule_generate_controller.dart:222-227`) maps `JEE_ADVANCED → JEE_ADVANCED`, `NEET → NEET`, and **`_ → JEE_MAIN`** (silently mapping `MHT_CET` and any unknown value to `JEE_MAIN`). `isDerivationNoted` only checks `JEE_COMBO` (`:116, 133`), so **`MHT_CET` silently generates a JEE Main PCM plan with no warning**.
  - Backend `ScheduleRequest` accepts `exam_type` independently of `analytics_report.overview.exam_type` — no server-side consistency check.

### C.2 Error Misclassification (`PAR12-GAP-03`)

- **Flutter `404` → "BACKEND UNAVAILABLE":**
  - `schedule_generate_controller.dart:246-252` treats **any `404`** from `POST /api/schedule/generate` (`AnalyticsNotFoundError`, `StudentNotFoundError`) as `isBackendUnavailable = true`.
  - `schedule_generate_page.dart:102-115` renders developer-facing copy: **`BACKEND UNAVAILABLE` · `Schedule unavailable — backend change pending` · `The study schedule could not be created because required collections are not yet available on the backend.`** — misleading to parents (and compounded if `PAR07-GAP-01` passed a `testId` where an `analyticsId` was expected).
- **Web `403` → "No Active Schedule":**
  - `scheduleApi.ts:128-138` catches **`403` as well as `404`** in `getActiveSchedule`, deletes the cached schedule, and returns `null`.
  - `ParentScheduleViewerPage.tsx:111-133` then renders *"No Active Schedule Found — Generate Study Plan Now"* on a permission error, and `ScheduleGeneratePage.tsx:91` treats `403` as "no existing plan".

### C.3 Active Plan Viewer Defects (`PAR12-GAP-04`, `PAR12-GAP-05`)

1. **Web `GlassProgress` scale mismatch (`PAR12-GAP-05` — P1):**
   - `GlassProgress.tsx:4, 15` expects **`value` in `0.0..1.0`** (`clamped = Math.min(100, Math.max(0, value * 100))`).
   - Web `ParentScheduleViewerPage.tsx:271` passes **`progress={day.completion_percentage}`** (`0..100`) → **any day with ≥1% completion renders a 100% full bar and "100%" label**.
   - Same file:
     - `:269` sets `completedHours={day.completed ? day.total_hours : 0}` — partial days always show `0.0 hrs` completed.
     - `:249-252` sets card `status` from **day type** (`isRev → 'in_progress'`, `isPrac → 'pending'`, `isBuf → 'completed'`) — an untouched future buffer day displays as **COMPLETED**!
2. **Flutter viewer state & dead enrichment (`PAR12-GAP-04` — P2):**
   - `parent_schedule_viewer_page.dart:39, 69-73, 113` stores regenerated output in `_overriddenSchedule`, which **shadows `activeScheduleProvider`** until the user manually pulls to refresh (`:148-150`).
   - `:142-155` invalidates `todayEnrichmentProvider(schedule.scheduleId)` on refresh, but `_buildContent` **never watches it** — today's enrichment is never rendered.
   - `WeekStripView.onDaySelected` (`:195-199`) only updates `_selectedDayNumber` — it neither scrolls to nor highlights the corresponding day card (`STU15-GAP-11`).
   - `ScheduleHistoryPage` (`schedule_history_page.dart:98-102`) computes its mini-ring % from **`completedDays / totalDays`**, while the detail sheet's `ScheduleProgressHeader` (`:218`) shows **hour-weighted `completion_percentage`** — two different percentages for the same plan. `_mapStatus` (`:27`) also maps `active` → `EklavyaStatus.completed`.

### C.4 Date Handling, Missing Lifecycle Controls & Form Crashes (`PAR12-GAP-06`–`08`)

- **Three different "today" clocks (`PAR12-GAP-06`):**
  - Web `ScheduleGeneratePage.tsx:140-141, 374` validates with `new Date().toISOString().split('T')[0]` (**UTC date**), while the countdown (`:383`) uses **local midnight**, and `min` allows today's date even though `handleTriggerGenerate` rejects `<= today`.
  - Flutter (`schedule_generate_controller.dart:179-184`) uses **device-local** `DateTime.now()`.
  - Backend `Schedule.exam_date` validator (`schedule_models.py:551-559`) uses **server-local** `date.today()` (and rejects past dates on read — `STU15-GAP-04`).
- **No Pause / Resume / Abandon UI (`PAR12-GAP-07`):**
  - Backend exposes `PUT /api/schedule/{id}` and `DELETE /api/schedule/{id}` (soft-delete → `abandoned`).
  - Flutter `ScheduleRepositoryImpl.updateSchedule` exists (`:111`), but **`ScheduleRemoteDataSource` has no `DELETE` method**, Web `scheduleApi.ts` has **no `deleteSchedule`**, and neither Parent UI renders Pause / Resume / Abandon buttons. (`PUT {"status": "paused"}` also `500`s until `STU15-GAP-03` adds `ScheduleStatus.PAUSED`.)
- **Flutter `422` crash & non-modal dialog (`PAR12-GAP-08`):**
  - `schedule_generate_controller.dart:253-259` calls `Map<String, String>.from(err.details!)` — throws a `TypeError` if `err.details` is FastAPI's default `422` **list** (`[{loc, msg, type}]`) or contains nested non-String values; the `'general'` error key it writes is never rendered by `ScheduleGeneratePage`.
  - `_buildExistingScheduleDialog` (`schedule_generate_page.dart:60-61, 457-507`) is a raw `Stack` overlay with `Colors.black54`, not a `showDialog` modal (Android Back button does not dismiss it; no focus trap).
- **Shared backend blockers (cross-reference `STU-15`, not re-defined here):**
  - `STU15-GAP-01`: partial progress `500` (`DayStatus.IN_PROGRESS`).
  - `STU15-GAP-02`: `analytics_id` ownership unchecked in `generate_schedule`.
  - `STU15-GAP-03`: `PUT` mass assignment + missing `paused`.
  - `STU15-GAP-04`: past-exam `Schedule` read `500` & silently dropped history.
  - `STU15-GAP-05`: silent `_build_deterministic_schedule` fallback on Gemini errors (no `generation_source` flag).
  - `STU15-GAP-06` / `07` / `08`: dead reschedule triggers, event-loop blocking, progress/streak/client-`update_date` bugs.
  - `STU15-GAP-09` / `10` / `11`: Flutter status/slider desync, lost `isParent` on Day Detail refresh (Web `DayDetailPage.tsx:34` reads global `localStorage['eklavya_role']`), Parent-only history token (`schedule_repository_impl.dart:234`), `?scheduleId=` ignored & dropped topic fields.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Generate Plan from Report | Pre-select baseline report & exam track → pick exam date & daily hours (2–8h) → generate | Report CTA / `New Plan` → `Generate Study Plan` | Uses the exact report & exam track clicked; persists 14-day AI plan; navigates to viewer | **Broken pre-selection (P1)** | `POST /api/schedule/generate` | Parent JWT + linked child (Student self also allowed on backend) | Flutter ignores `initialAnalyticsId` (`PAR12-GAP-01`); Web skips exam derivation when `?analyticsId=` set (`PAR12-GAP-02`); `MHT_CET → JEE_MAIN` silent (`PAR12-GAP-01`); shared `STU15-GAP-02/05/07` |
| Duplicate-Plan Guard | Warn before replacing an existing active plan | Tap `Generate Study Plan` when active plan exists | Modal offers `View Existing` or `Generate Anyway` | Partially implemented (P2) | `GET /api/schedule/student/{id}?status_filter=active` | Parent JWT | Web `403` treated as "no active plan" (`PAR12-GAP-03`); Flutter custom `Stack` overlay not Back-dismissable (`PAR12-GAP-08`); old plan not auto-archived unless backend handles it |
| Active Plan Viewer | Progress header, week strip, day-type filters & day cards | Open `Study Schedule` (`/parent/schedule/:childId`) | Accurate % bars, hours, status & working day navigation | **Broken on Web / stale on Flutter (P1)** | `GET /api/schedule/student/{id}`, `GET /api/schedule/progress/{schedule_id}` | Student self / linked Parent | Web `0–100` into `0–1` `GlassProgress` (`PAR12-GAP-05`); Web status from day type (`PAR12-GAP-05`); Flutter `_overriddenSchedule` & dead week-strip/enrichment (`PAR12-GAP-04`) |
| Day Detail (Read-Only for Parent) | Inspect topics, subtopics, resources & goals for a day | Tap day card or week-strip day | Loads day from backend on refresh; Parent sees read-only view (no Mark Complete) | Partially implemented (P1) | `GET /api/schedule/{schedule_id}` | Student self / linked Parent | Flutter loses `isParent` on refresh (`STU15-GAP-10`); Web reads global `localStorage['eklavya_role']`; past-exam `500` (`STU15-GAP-04`) |
| Regenerate Remaining Plan | Re-plan from `current_day` onward while preserving completed days | `⋮` / `Regenerate` → pick day → confirm | Preserves prior days; updates active plan & refreshes viewer | Partially implemented (P1) | `POST /api/schedule/{id}/regenerate` | Parent (Flutter/Web UI); backend also allows Student | Flutter `_overriddenSchedule` staleness (`PAR12-GAP-04`); no upper-bound day validation (`PAR12-GAP-06`); uncapped window & silent fallback (`STU15-GAP-05/07`) |
| Pause / Resume / Abandon Plan | Pause during school exams or abandon outdated plan | Schedule `⋮` menu → `Pause` / `Resume` / `Abandon` | `status` updated (`paused`/`active`/`abandoned`) with confirmation | **UI & binding missing / backend `500` (P2)** | `PUT /api/schedule/{id}`, `DELETE /api/schedule/{id}` | Parent JWT (restrict Student mutations if intended) | No UI buttons; no `DELETE` binding on Web/Flutter; `paused` → `500`; mass assignment (`PAR12-GAP-07`, `STU15-GAP-03`) |
| Schedule History | Browse past/active/abandoned plans with consistent completion stats | `History` → tap plan card | Newest-first list including past-exam plans; ring % matches detail % | Partially implemented (P1) | `GET /api/schedule/student/{id}/history?limit=` | Student self / linked Parent | Past-exam plans dropped (`STU15-GAP-04`); Flutter day-count vs hour-weighted % mismatch (`PAR12-GAP-04`); Student history broken by hardcoded `Role.parent` token (`STU15-GAP-10`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ScheduleGeneratePage` (`/parent/schedule/generate/:childId?analyticsId=`)
1. **Screen name & purpose:** Configure baseline assessment, target exam date, and daily study hours to generate a Personalized Study Plan.
2. **Entry point:**
   - Report detail → `Generate Personalized Study Plan` (`?analyticsId={id}`).
   - `ParentScheduleViewerPage` empty state / `New Plan`; `ScheduleHistoryPage` → `Generate New Plan`; `ChildStudyProgressPage` → `Generate Plan` (`PAR-10`).
3. **Navigation destinations:**
   - Success → `pushReplacement('/parent/schedule/{childId}')` (Flutter) / `navigate('/parent/schedule/{childId}', { replace: true })` (Web).
   - Existing-plan dialog → `View Existing` → `/parent/schedule/{childId}`; `Generate Anyway` → submit with `bypassExistingCheck: true`.
   - Empty assessments → `Schedule Diagnostic Test` (`/parent/schedule-test?child_id=`).
4. **UI layout (Light Lavender Luxury):**
   - Header: `Generate Personalized Study Plan` + child name pill + `AI Planner` badge.
   - **Card 1 — Baseline Assessment:**
     - Radio cards showing exam track, `{score}%`, `{totalScore}/{maxScore}`, and **formatted generation date** (Flutter currently omits score/date on picker cards — `schedule_generate_page.dart:261-272`; Web truncates raw `analytics_id` — show date + score instead of raw ID).
     - Auto-derive `examType` from the selected report (fix `PAR12-GAP-01/02`); display a read-only **Target Exam Track** chip with explicit derivation notice for `JEE_COMBO → JEE_MAIN` and **`MHT_CET`** (never silently map MHT-CET to JEE Main).
   - **Card 2 — Target Exam Date:** Date picker (`firstDate = tomorrow` in IST, `lastDate = +3 years`), pre-filled from `exam_selections.exam_date` if available; days-to-target countdown using the same IST date basis.
   - **Card 3 — Daily Study Hours:** `−` / `+` 0.5h stepper (`2.0..8.0` hrs, 48dp targets) + `≈ X hrs/week`.
   - **Existing-plan warning banner/dialog:** Real `showDialog` / accessible `role="dialog" aria-modal="true"` (fix `PAR12-GAP-08`).
   - Generating overlay: indeterminate `GlassProgress` + *"Building {child}'s study plan — usually under a minute"* (disable form & Back-duplicate-submit while in flight).
5. **Forms & validation rules:**
   - `analytics_id`: required, must belong to `childId` (backend `STU15-GAP-02`).
   - `exam_date`: required, `> today` in `Asia/Kolkata` on **both** client and server (`PAR12-GAP-06`).
   - `daily_study_hours`: `2.0..8.0` in `0.5` steps.
   - Single in-flight guard (`isGenerating || isCheckingExisting`).
6. **Loading / empty / error / success states:**
   - Prefetch: skeleton/spinner; error → `ErrorState` + Retry.
   - Empty history: *"No completed diagnostic reports yet"* + `Schedule Diagnostic Test`.
   - `404` on generate → *"The selected assessment report could not be found. Please pick another report."* (**remove "BACKEND UNAVAILABLE — backend change pending"**, `PAR12-GAP-03`).
   - `503` (AI provider unavailable) → honest retry message (once `STU15-GAP-05` stops silent fallback).
   - `422` → safely parse both list and map error shapes into inline field/general errors (`PAR12-GAP-08`).
7. **Responsive & accessibility:**
   - Phone: single-column cards, sticky bottom `Generate Study Plan` CTA.
   - Tablet (`≥900 dp`): assessment list left, date/hours/review right (max-width `900 dp`).
   - Semantic live region during generation; radio cards expose `Semantics(selected:)`; modal traps focus and dismisses on Back/Escape.
8. **API calls triggered:**
   - `GET /api/analytics/student/{childId}?limit=10` (after `PAR06-GAP-04` sort fix).
   - `GET /api/schedule/student/{childId}?status_filter=active`.
   - `POST /api/schedule/generate` (`60s+` receive timeout until backend is async).
9. **Permissions:** Parent JWT (`Role.parent` on Flutter repository; Web `getActiveToken()` — verify active role is `parent` before calling).

### E.2 `ParentScheduleViewerPage` (`/parent/schedule/:childId?scheduleId=`)
1. **Screen name & purpose:** Monitor the active study plan's progress, browse days by type, open day details, regenerate, pause/resume/abandon, or open history.
2. **Entry point:** Dashboard `Study Schedule`; post-generation redirect; Academic Overview / Study Progress CTAs.
3. **Navigation destinations:**
   - Day card / week-strip day → `/schedule/day/{scheduleId}/{dayNumber}` (read-only for Parent — persist `isParent` via session role, not transient `extra`).
   - `History` → `/parent/schedule/history/{childId}`.
   - `Regenerate` → `RegenerateDialog`; `New Plan` → `/parent/schedule/generate/{childId}`.
4. **UI layout:**
   - App bar: `Study Plan` + status pill (`Active` / `Paused`) + actions (`History`, `Regenerate`, `⋮` → `Pause` / `Resume`, `Abandon Plan`, `New Plan`).
   - `ScheduleProgressHeader`: hour-weighted `completion_percentage`, `{completedDays}/{totalDays} days`, `hours studied / planned`, `days_until_exam`, drift status.
   - `WeekStripView`: horizontally scrollable; tapping a day **scrolls to & highlights** that day card (or opens Day Detail consistently with Web) (`PAR12-GAP-04`).
   - `DayFilterBar`: `All`, `Revision`, `Practice`, `Buffer` with real counts.
   - Day cards: **`progress = completionPercentage / 100.0`** on **both** platforms (`PAR12-GAP-05`), `completedHours = totalHours * completionPercentage / 100`, `status` derived from **`day.completed` / `day.status` / `completionPercentage`** (never from Revision/Practice/Buffer tag!).
   - `todayEnrichmentProvider` (once wired): today's focus topics banner.
5. **Buttons & actions:** Refresh, History, Regenerate, Pause/Resume, Abandon (with destructive confirmation dialog), New Plan, day card tap.
6. **Loading / empty / error / success states:**
   - Loading: header + card skeletons.
   - `403`: **Access denied** error state (never "No Active Schedule", `PAR12-GAP-03`).
   - Empty (`200 null`): `EmptyState('No Active Plan')` + `Generate Study Plan` + link to History if past plans exist.
   - Past-exam plan: archived/read-only banner instead of `500` (`STU15-GAP-04`).
   - Regeneration: remove local `_overriddenSchedule`; invalidate `activeScheduleProvider` & `progressSummaryProvider` and await fresh data (`PAR12-GAP-04`).
7. **Responsive & accessibility:**
   - Phone: single-column day cards; horizontally scrollable week strip & filter chips.
   - Tablet (`≥900 dp`): 2-column day-card grid; progress header KPIs in a row.
   - `Semantics` on progress bars (`value: '$pct%'`), ≥48 dp menu/button targets.
8. **API calls triggered:**
   - `GET /api/schedule/student/{childId}?status_filter=active` (or `GET /api/schedule/{scheduleId}` when `?scheduleId=` is present).
   - `GET /api/schedule/progress/{scheduleId}`.
   - `POST /api/schedule/{scheduleId}/regenerate`, `PUT /api/schedule/{scheduleId}`, `DELETE /api/schedule/{scheduleId}`.
9. **Permissions:** Linked Parent JWT (read + lifecycle management); daily progress logging stays Student-only in UI.

### E.3 `RegenerateDialog` & `ScheduleHistoryPage`
- **`RegenerateDialog` (`regenerate_dialog.dart`):**
  - Default `current_day` = first incomplete day (`:37-45`).
  - Validate `1 <= current_day <= schedule.totalDays` (`PAR12-GAP-06`); if `current_day == 1` and completed days exist, show explicit warning that re-planning from Day 1 replaces the whole plan.
  - Show inline `503` / timeout errors without closing the dialog; on success, close, invalidate providers, and show a SnackBar.
- **`ScheduleHistoryPage` (`schedule_history_page.dart`, Web `ScheduleHistoryPage.tsx`):**
  - Use **one** completion metric everywhere: display hour-weighted `schedule.completionPercentage` on the card ring **and** in the detail header (`PAR12-GAP-04`), with `completedDays/totalDays` as a secondary text label.
  - Map `active` → info/primary pill (not `completed`), `paused` → warning pill, `completed` → success pill, `abandoned` → neutral/rose pill.
  - Include past-exam schedules once `STU15-GAP-04` is fixed; allow `Load More` (`limit`/`offset` or cursor).

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. Backend `verify_schedule_access` (`schedule_router.py:141-178`) allows Student self, linked Parent, or SuperAdmin.

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `POST` | `/api/schedule/generate` | Student self / linked Parent / SuperAdmin | Body `ScheduleRequest` | `{ student_id*, analytics_id*, exam_type* (JEE_MAIN\|JEE_ADVANCED\|NEET\|MHT_CET), exam_date* (YYYY-MM-DD, >today), daily_study_hours* (2..8), preferences? }` | `201` → `Schedule` (**synchronous; silent deterministic fallback on Gemini error `STU15-GAP-05`; unchecked `analytics_id` owner `STU15-GAP-02`; blocks event loop `STU15-GAP-07`**) | `400`, `401`, `403`, `404` (analytics/student), `422`, `500`, `503` (`SchedulerAIUnavailableError`) | `ScheduleGeneratePage` | `404` → report missing (not "backend change pending"); `503` → retry |
| `GET` | `/api/schedule/student/{student_id}` | Student self / linked Parent / SuperAdmin | Path: `student_id*`; Query: `status_filter` (default `active`) | — | `200` → `Schedule` or `null` | `401`, `403`, `500` | Viewer, duplicate-plan pre-check | **`403` must surface access error, not `null` (`PAR12-GAP-03`)** |
| `GET` | `/api/schedule/{schedule_id}` | Student self / linked Parent / SuperAdmin | Path: `schedule_id*` | — | `200` → `Schedule` (**past-exam `500` `STU15-GAP-04`**) | `401`, `403`, `404`, `500` | Viewer (`?scheduleId=`), Day Detail | `ErrorState` + Retry |
| `GET` | `/api/schedule/student/{student_id}/history` | Student self / linked Parent / SuperAdmin | Path: `student_id*`; Query: `limit` (default 10) | — | `200` → `List[Schedule]` (**past-exam silently dropped `STU15-GAP-04`**) | `401`, `403`, `500` | `ScheduleHistoryPage` | `ErrorState` + Retry; Flutter repo currently forces `Role.parent` (`STU15-GAP-10`) |
| `GET` | `/api/schedule/progress/{schedule_id}` | Student self / linked Parent / SuperAdmin | Path: `schedule_id*` | — | `200` → `ProgressSummary { total_days, days_completed, days_remaining, total_topics, topics_completed, topics_remaining, total_hours_studied, completion_percentage, days_behind, avg_daily_time, study_streak, ... }` | `401`, `403`, `404`, `500` | `ScheduleProgressHeader` | Fall back to schedule-derived header with non-blocking notice |
| `GET` | `/api/schedule/progress/today` | Student self / linked Parent / SuperAdmin | Query: `schedule_id*` (or student scope) | — | `200` → `List[TodayTopicItem]` | `400`, `401`, `403`, `404`, `500` | Today's focus banner (unwired on Parent viewer) | Non-blocking empty list (`todayEnrichmentProvider`) |
| `POST` | `/api/schedule/{schedule_id}/regenerate` | Student self / linked Parent / SuperAdmin (UI: Parent) | Path: `schedule_id*` | `{ current_day*: int (>0) }` | `200` → `Schedule` (re-plans from `current_day`, keeps prior days) | `400`, `401`, `403`, `404`, `422`, `503`, `500` | `RegenerateDialog` | Keep dialog open with error; uncapped days & silent fallback `STU15-GAP-05/07` |
| `PUT` | `/api/schedule/{schedule_id}` | Student self / linked Parent / SuperAdmin (UI: Parent) | Path: `schedule_id*` | `{ updates: { status?, notes?, daily_study_hours? } }` (**currently un-allowlisted mass assignment `STU15-GAP-03`**) | `200` → `Schedule` | `400`, `401`, `403`, `404`, `422`, `500` (`paused` currently `500`!) | Pause / Resume / Edit hours | Blocked until `STU15-GAP-03` allowlist + `PAUSED` added |
| `DELETE` | `/api/schedule/{schedule_id}` | Student self / linked Parent / SuperAdmin (UI: Parent) | Path: `schedule_id*` | — | `200` → `SuccessResponse { success, message }` (soft-delete → `abandoned`) | `401`, `403`, `404`, `500` | Abandon Plan (**no Web/Flutter binding yet**) | Add binding + destructive confirmation (`PAR12-GAP-07`) |
| `POST` | `/api/schedule/progress/update` | Student self / linked Parent / SuperAdmin (UI: **Student only**) | Body `ProgressUpdate` | `{ schedule_id*, day_number*, update_date, status, topics_completed[], total_time_spent, completion_percentage, next_day_adjustments[] }` | `200` → `ProgressUpdate` (**1–99% crashes `500` `STU15-GAP-01`**) | `400`, `401`, `403`, `404`, `500` | Student Day Detail only | Parent viewer is read-only |

### Actual JSON Schemas

**`POST /api/schedule/generate` request (`ScheduleRequest`):**
```json
{
  "student_id": "child_abc123",
  "analytics_id": "analytics_test_9f2c_child_abc123_1797331500",
  "exam_type": "NEET",
  "exam_date": "2027-05-05",
  "daily_study_hours": 4.5,
  "preferences": null
}
```

**`POST /api/schedule/generate` → `201` (`Schedule`, abbreviated):**
```json
{
  "schedule_id": "schedule_child_abc123_analytics_test_9f2c_1797331600",
  "student_id": "child_abc123",
  "analytics_id": "analytics_test_9f2c_child_abc123_1797331500",
  "exam_type": "NEET",
  "exam_date": "2027-05-05",
  "generated_date": "2026-12-15T10:00:00Z",
  "total_days": 14,
  "daily_study_hours": 4.5,
  "status": "active",
  "completion_percentage": 0.0,
  "days": [
    {
      "day_number": 1,
      "schedule_date": "2026-12-16",
      "subjects": ["Physics"],
      "topics": [
        {"topic": "Rotational Motion", "subject": "Physics", "estimated_hours": 2.5, "priority": "high", "subtopics": [], "resources": [], "goals": []}
      ],
      "total_hours": 4.5,
      "completed": false,
      "status": "pending",
      "completion_percentage": 0.0
    }
  ],
  "revision_days": [7, 14],
  "practice_test_days": [6, 13],
  "buffer_days": [],
  "priority_topics": []
}
```
*(Note: `STU15-GAP-05` documents that `revision_days`, `practice_test_days`, `buffer_days`, `start_date`, and `priority_topics` are often empty/unpopulated by the generator — verify after `STU-15` fixes.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client reads/writes; FastAPI Admin SDK enforces `verify_schedule_access`.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `schedules` | `schedule_{student_id}_{analytics_id}_{epoch}` (Gemini) / `schedule_{student_id}_{epoch}` (fallback) | `schedule_id`, `student_id`, `analytics_id`, `exam_type`, `exam_date` (`YYYY-MM-DD`), `start_date?`, `generated_date`, `total_days`, `daily_study_hours`, `status` (`active\|completed\|abandoned`, `paused` missing `STU15-GAP-03`), `completion_percentage`, `days[]` (embedded: `day_number`, `schedule_date`, `subjects[]`, `topics[]`, `total_hours`, `completed`, `status`, `completion_percentage`), `revision_days[]`, `practice_test_days[]`, `buffer_days[]`, `priority_topics[]`, `notes?` | Created by `ScheduleService.generate_schedule` / `AdaptiveScheduler.regenerate_remaining_schedule`; updated by `ProgressTracker`, `update_schedule`, `delete_schedule` | `analytics_id` owner unchecked (`STU15-GAP-02`); `PUT` mass assignment (`STU15-GAP-03`); `exam_date <= today` breaks reads (`STU15-GAP-04`); no `generation_source` flag on fallback (`STU15-GAP-05`) |
| `schedules/{schedule_id}/progress` | `{day_number}` | `schedule_id`, `day_number`, `update_date` (client-supplied `STU15-GAP-08`), `status`, `topics_completed[]`, `total_time_spent`, `completion_percentage`, `next_day_adjustments[]` | Written by `ProgressTracker.update_daily_progress`; read by `calculate_completion_percentage` & `get_progress_summary` | Partial writes `500` (`STU15-GAP-01`); topic-name double count (`PAR10-GAP-06` / `STU15-GAP-08`) |
| `analytics_reports` (fallback `analytics`) | `{analytics_id}` | `overview.student_id`, `topic_analysis[]`, `priority_topics[]` | Read by `fetch_analytics_from_firestore` during generation | Owner not verified against `student_id` (`STU15-GAP-02`) |
| `exam_selections` | `{child_id}` | `exam_type`, `exam_date`, `subject_preferences` | Should pre-fill target exam/date in generator | Currently not read by `ScheduleGeneratePage` on either client |

- **Local caches:**
  - **Web (`scheduleApi.ts:101-148`):** `localStorage['last_schedule_{studentId}']` — used as fallback **only** on network failure; **wiped on `403` or `404`** (`PAR12-GAP-03`). Note: not namespaced by `parent_id` (stale data risk if user IDs were ever reused, though child IDs are unique).
  - **Flutter (`ScheduleLocalDataSource`):** `SharedPreferences` last-schedule cache (`saveLastSchedule` on generate/regenerate/update/fetch). Cross-ref `STU15-GAP-10` (offline cache read/write gaps).

---

## H. Flutter Implementation Specification (No Code)

- **Backend dependencies (`STU15-GAP-01..08` must land first or alongside):**
  1. Replace `DayStatus.IN_PROGRESS` → `DayStatus.PARTIAL`; verify `analytics.student_id == request.student_id`; allowlist `PUT` fields + add `ScheduleStatus.PAUSED`; move `exam_date > today` validation off the read model; remove silent deterministic fallback (or add explicit `generation_source` + warning); run Gemini calls in `run_in_threadpool`; fix progress math/streak/triggers.
  2. Validate `exam_type` consistency with `analytics_report.overview.exam_type` (or explicitly return the mapped track + `derivation_notice` in the response) (`PAR12-GAP-01`).
  3. Accept `start_date` / use `Asia/Kolkata` consistently for `exam_date` validation (`PAR12-GAP-06`).
- **Flutter generation fixes (`PAR12-GAP-01`, `PAR12-GAP-02`, `PAR12-GAP-03`, `PAR12-GAP-08`):**
  - Pass `initialAnalyticsId` into `scheduleGenerateControllerProvider` (use a record family key `({String childId, String? initialAnalyticsId})` or `NotifierProvider.family` with args) and select `list.firstWhere((r) => r.analyticsId == initialAnalyticsId, orElse: () => list.first)` once history is sorted newest-first (`PAR06-GAP-04`).
  - Support `MHT_CET` explicitly (verify backend `ScheduleRequest` supports `MHT_CET` and the syllabus/generator handle it; until then, show an **explicit blocking notice** rather than silently mapping to `JEE_MAIN`).
  - Map `404` → *"Assessment report not found"* (`isBackendUnavailable` only for actual network/5xx outages, never developer copy); map `503` → *"AI planner temporarily unavailable"*.
  - Parse `422` errors defensively: handle `List` (`[{loc, msg}]`), `Map`, and `String` shapes without `Map<String, String>.from` crashes; render `fieldErrors['general']` in the UI.
  - Replace the `Stack` + `Colors.black54` existing-plan overlay with `showDialog` (`barrierDismissible: false`, Back/Escape safe).
- **Flutter viewer, regeneration & lifecycle fixes (`PAR12-GAP-04`, `PAR12-GAP-06`, `PAR12-GAP-07`):**
  - Remove `_overriddenSchedule` from `ParentScheduleViewerPage`; on regeneration success, `ref.invalidate(activeScheduleProvider(childId))` and `ref.invalidate(progressSummaryProvider(scheduleId))`.
  - Watch `todayEnrichmentProvider(schedule.scheduleId)` to render a "Today's Focus" card; make `WeekStripView` scroll to/highlight the tapped day card (`Scrollable.ensureVisible` via item keys).
  - Use `schedule.completionPercentage` for the history mini-ring (matching `ScheduleProgressHeader`).
  - Add `deleteSchedule(String scheduleId)` to `ScheduleRemoteDataSource` & `ParentScheduleRepository` (`DELETE /api/schedule/{id}`), and add `Pause` / `Resume` / `Abandon Plan` actions in the viewer `PopupMenuButton` with confirmation dialogs (enabled once `STU15-GAP-03` lands).
  - Fix `getStudentHistory` token resolution (`schedule_repository_impl.dart:234`) to use active role instead of hardcoded `Role.parent` (`STU15-GAP-10`).
  - Pass `isParent` into Day Detail from `sessionManager.currentScope == Role.parent` rather than transient navigation `extra` (`STU15-GAP-10`).
- **Web parity fixes (`PAR12-GAP-02`, `PAR12-GAP-03`, `PAR12-GAP-05`, `PAR12-GAP-06`, `PAR12-GAP-07`):**
  - `ScheduleGeneratePage.tsx`: always derive `examType` from the selected report (including the `?analyticsId=` pre-selected one), pre-fill `examDate` from `exam_selections`, use local IST date strings (`en-CA` / manual formatting, not `toISOString()`), and show an explicit MHT-CET notice.
  - `scheduleApi.ts`: stop returning `null` on `403` in `getActiveSchedule` — only `404` means "no schedule"; surface `403` to `ParentScheduleViewerPage` as an error; add `deleteSchedule`.
  - `ParentScheduleViewerPage.tsx`: pass `progress={day.completion_percentage / 100}`, `completedHours={day.total_hours * day.completion_percentage / 100}`, and derive `status` from actual completion (`day.completed ? 'completed' : day.completion_percentage > 0 ? 'active' : 'pending'`); add Pause/Resume/Abandon buttons.
  - `DayDetailPage.tsx`: derive `isParent` from `useAuth().session?.role` rather than global `localStorage['eklavya_role']`.
  - Re-theme all schedule pages/modals from dark `slate-900`/`slate-950` to Light Lavender glass tokens.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend schedule-engine blockers (`STU15-GAP-01..08`):** Fix partial `500`, `analytics_id` owner check, `PUT` allowlist + `PAUSED`, past-exam read `500`, silent fallback, event-loop blocking, progress math & triggers | Secure, honest, non-crashing `/api/schedule*` foundation | `STU-15`, `PAR-01` |
| 2 | **Backend exam-track & timezone alignment:** Validate `exam_type` against analytics report (or return explicit derivation notice incl. `MHT_CET`); standardize `Asia/Kolkata` "today" (`PAR12-GAP-01/06`) | NEET/Advanced/MHT-CET plans never silently become JEE Main | Step 1, `PAR-05` |
| 3 | **Flutter generator fixes:** Honor `initialAnalyticsId`, fix `MHT_CET` handling, replace `404` "BACKEND UNAVAILABLE" copy, safe `422` parser + general error banner, accessible `showDialog` (`PAR12-GAP-01/03/08`) | Report CTA opens generator with correct report & exam pre-selected; honest errors | Step 1, `PAR06-GAP-04` |
| 4 | **Flutter viewer, history & lifecycle:** Remove `_overriddenSchedule`; wire `todayEnrichmentProvider`; scrollable/linked week strip; unify history %; add `deleteSchedule` + Pause/Resume/Abandon menu; role-based `isParent` (`PAR12-GAP-04/07`, `STU15-GAP-10/11`) | Live, consistent parent schedule viewer & working lifecycle controls | Steps 1–3 |
| 5 | **Web generator & API fixes:** Derive `examType` on `?analyticsId=` pre-select; stop swallowing `403` in `getActiveSchedule`; IST date handling; add `deleteSchedule` (`PAR12-GAP-02/03/06/07`) | Web generator & API layer match Flutter | Steps 1–2 |
| 6 | **Web viewer fixes & theme:** Fix `GlassProgress` scale (`/100`), partial hours & day status; role-based `DayDetailPage` `isParent`; Pause/Resume/Abandon buttons; Light Lavender re-theme (`PAR12-GAP-05/07/08`) | Accurate Web progress bars, read-only day view & consistent theme | Step 5, Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated Parent + Student test accounts (JEE, NEET, MHT-CET, multi-child) + separate test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Tap `Generate Personalized Study Plan` from a **NEET** report (Web & Flutter) | **Pre-selection & exam track (P1)** | Generator opens with **that NEET report selected** and **`exam_type: "NEET"`** in the `POST /generate` payload (`PAR12-GAP-01/02`) |
| Open `/parent/schedule/generate/{childId}` directly (no `analyticsId`) | **Default selection** | Selects the **newest** report (after `PAR06-GAP-04` sort fix) and derives its exam track |
| Generate for an `MHT_CET` student | **Exam mapping (P1)** | Either generates an `MHT_CET` plan or shows an explicit, non-silent derivation notice — never silently submits `JEE_MAIN` (`PAR12-GAP-01`) |
| Generate with an unknown/stale `analytics_id` (`404`) | **Error copy (P1)** | Shows *"Assessment report not found"* — **never** *"BACKEND UNAVAILABLE — backend change pending"* (`PAR12-GAP-03`) |
| Parent A opens `/parent/schedule/{Child_B}` (`403`) on Web & Flutter | **RBAC / BOLA (P1)** | Shows **Access Denied** — never *"No Active Schedule Found"*; no cached plan from another family is shown (`PAR12-GAP-03`) |
| View a day at `completion_percentage: 1`, `50`, `100` on Web | **Progress bar scale (P1)** | Bars render **1%**, **50%**, **100%** (not 100% for all ≥1%); `completedHours` shows proportional hours; a future Buffer day shows `pending`, not `completed` (`PAR12-GAP-05`) |
| Regenerate from Day 5 on Flutter, then pull-to-refresh and open History | **Viewer freshness & % consistency (P2)** | Viewer reflects server state without stale `_overriddenSchedule`; History card ring % equals detail header % (`PAR12-GAP-04`) |
| Submit `422` with FastAPI list `detail: [{loc: ['body','exam_date'], msg: '...'}]` | **Form crash regression (P3)** | No `TypeError`; inline/general validation message renders (`PAR12-GAP-08`) |
| Tap Android Back while "Active Study Plan Exists" dialog is open | **Modal behavior (P3)** | Dialog dismisses (or stays per explicit modal policy) without navigating away unexpectedly (`PAR12-GAP-08`) |
| Pause plan → Resume → Abandon plan (with confirmation) | **Lifecycle (P2)** | `PUT status: "paused"` returns `200` (not `500`); Resume restores `active`; Abandon soft-deletes and moves plan to History (`PAR12-GAP-07`, `STU15-GAP-03`) |
| Generate/submit at `2026-12-16 00:30 IST` (`2026-12-15 19:00 UTC`) with `exam_date = 2026-12-16` | **Timezone boundary (P2)** | Client and backend agree `2026-12-16` is today (rejected); `2026-12-17` is accepted on both (`PAR12-GAP-06`) |
| Open Day Detail as Parent, refresh browser / cold-open deep link | **Read-only role persistence** | Parent never sees `Mark Day Complete`; Student sees check-in controls (`STU15-GAP-10`) |
| Partial check-in (`50%`) by Student → Parent views plan | **Shared engine regression (`STU15-GAP-01`)** | `POST /progress/update` returns `200`; Parent sees `50%` on that day |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | Stepper & menu targets ≥48 dp; progress bars announce real %; no dark `slate-900` panels on Web |

---

## K. Gaps and Recommendations

### Confirmed Issues (Parent-Specific)

1. **PAR12-GAP-01 (P1 — Flutter ignores `initialAnalyticsId` & silently maps `MHT_CET → JEE_MAIN`):**
   - **Evidence:** `ScheduleGeneratePage` accepts `initialAnalyticsId` (`schedule_generate_page.dart:24, 28`), but `scheduleGenerateControllerProvider` (`schedule_generate_controller.dart:272-283`) never receives it; `loadPrefetchData` always selects `list.first` (`:113-116`). `submitForm` maps `JEE_ADVANCED`, `NEET`, and **`_ → JEE_MAIN`** (`:222-227`), while `isDerivationNoted` only checks `JEE_COMBO` (`:116, 133`).
   - **Impact:** The report → study-plan deep link opens the wrong baseline report, and MHT-CET students silently get JEE Main plans.
2. **PAR12-GAP-02 (P1 — Web `?analyticsId=` pre-selection leaves `examType = 'JEE_MAIN'` with no way to change it):**
   - **Evidence:** `ScheduleGeneratePage.tsx:32-33, 75-86` skips exam derivation when `selectedAnalyticsId` is pre-populated from `?analyticsId=`; the form (`:281-423`) has no exam-type selector.
   - **Impact:** Generating from a NEET or JEE Advanced report on Web submits `exam_type: "JEE_MAIN"` unless the parent manually re-taps the report card.
3. **PAR12-GAP-03 (P1 — `404` mislabeled as backend outage on Flutter; `403` swallowed as empty plan on Web):**
   - **Evidence:** `schedule_generate_controller.dart:246-252` + `schedule_generate_page.dart:102-115` render *"BACKEND UNAVAILABLE — Schedule unavailable — backend change pending"* on any `404`. `scheduleApi.ts:128-138` returns `null` (and wipes cache) on **`403`**, causing `ParentScheduleViewerPage.tsx:111-133` to show *"No Active Schedule Found"* and `ScheduleGeneratePage.tsx:91` to skip the duplicate-plan check.
   - **Impact:** Parents see developer-facing outage messages for missing reports and empty states for permission failures.
4. **PAR12-GAP-04 (P2 — Flutter `_overriddenSchedule` staleness, dead `todayEnrichmentProvider`, week-strip no-op & history % mismatch):**
   - **Evidence:** `parent_schedule_viewer_page.dart:39, 69-73, 113` shadows provider data with `_overriddenSchedule`; `:142-155` invalidates `todayEnrichmentProvider` without ever watching it; `WeekStripView.onDaySelected` (`:195-199`) doesn't scroll to or filter days. `schedule_history_page.dart:98-102` computes ring % from `completedDays/totalDays` while `ScheduleProgressHeader` shows hour-weighted %; `_mapStatus` (`:27`) maps `active` → `completed`.
   - **Impact:** Stale plan data after regeneration, dead week-strip interaction, and conflicting completion percentages.
5. **PAR12-GAP-05 (P1 — Web `ScheduleCard` progress scale & status bugs):**
   - **Evidence:** `ParentScheduleViewerPage.tsx:271` passes `progress={day.completion_percentage}` (`0–100`) to `GlassProgress`, which expects `0–1` (`GlassProgress.tsx:4, 15`). `:269` zeroes `completedHours` on partial days; `:249-252` derives `status` from day type (`buffer → 'completed'`, `revision → 'in_progress'`).
   - **Impact:** Any day ≥1% complete displays as 100% full, partial hours show 0, and untouched buffer days look completed.
6. **PAR12-GAP-06 (P2 — UTC vs. local vs. server "today" mismatches & missing regenerate bounds):**
   - **Evidence:** Web validates with UTC `toISOString().split('T')[0]` (`ScheduleGeneratePage.tsx:140-141, 374`) but counts down with local midnight (`:383`); Flutter uses device-local `DateTime.now()` (`schedule_generate_controller.dart:179-184`); backend uses server-local `date.today()` (`schedule_models.py:551-559`). `RegenerateDialog` (`regenerate_dialog.dart:54-61`) checks only `dayNum > 0` (no `<= totalDays` bound or Day-1 wipe warning).
   - **Impact:** Off-by-one-day rejections around midnight IST and invalid regeneration inputs.
7. **PAR12-GAP-07 (P2 — No Pause / Resume / Abandon UI or `DELETE` binding):**
   - **Evidence:** Neither Web `scheduleApi.ts` nor Flutter `ScheduleRemoteDataSource` binds `DELETE /api/schedule/{id}`; neither Parent viewer exposes Pause / Resume / Abandon actions (`PUT status: "paused"` also `500`s until `STU15-GAP-03`).
   - **Impact:** Parents cannot pause plans during school exams or retire outdated plans without generating a replacement.
8. **PAR12-GAP-08 (P3 — Flutter `422` crash, unrendered `general` error, non-modal `Stack` dialog & dark Web styling):**
   - **Evidence:** `schedule_generate_controller.dart:253-259` calls `Map<String, String>.from(err.details!)` (throws on FastAPI list-shaped `422` details or nested values) and writes `'general'` errors that `ScheduleGeneratePage` never renders. `_buildExistingScheduleDialog` (`schedule_generate_page.dart:457-507`) is a raw `Stack` + `Colors.black54` overlay. Web schedule pages use `bg-slate-900` / `bg-slate-950` panels.

### Shared Backend Dependencies (Tracked in `STU-15`)
- `STU15-GAP-01` (partial progress `500`), `STU15-GAP-02` (cross-student `analytics_id`), `STU15-GAP-03` (`PUT` mass assignment / `paused`), `STU15-GAP-04` (past-exam `500` / dropped history), `STU15-GAP-05` (silent deterministic fallback), `STU15-GAP-06` (dead reschedule triggers), `STU15-GAP-07` (event-loop blocking), `STU15-GAP-08` (progress/streak/client `update_date`), `STU15-GAP-09`–`11` (Flutter slider desync, lost `isParent`, Parent-only history token, ignored `?scheduleId=` & dropped DTO fields). **Parent schedule E2E cannot pass until these are resolved.**

### Recommendations (Not Confirmed Bugs)
- **Auto-archive replaced plans:** When a parent clicks `Generate Anyway` with an active plan, have the backend atomically mark the previous active plan `abandoned` (with `replaced_by_schedule_id`) in the same transaction so two active plans never coexist.
- **Pre-fill from `exam_selections`:** Default `examType` and `examDate` from the child's saved exam profile (`PAR-05`), allowing the parent to override the date per plan.
- **14-day rolling window clarity:** Label the generated plan explicitly as a *"14-Day Rolling Sprint"* (matching `PLAN_WINDOW_DAYS`) and offer a one-tap "Plan Next 14 Days" CTA when Day 14 completes, rather than implying a single 14-day plan covers the entire run-up to JEE/NEET.
