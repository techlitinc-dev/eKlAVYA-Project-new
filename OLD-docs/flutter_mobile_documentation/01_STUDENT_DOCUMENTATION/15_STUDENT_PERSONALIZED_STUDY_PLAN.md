# Student Module — Personalized Study Plan (AI Study Schedule & Progress Tracking)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Personalized Study Plan (Rolling 14-Day Gemini Study Schedule, Day Detail & Progress Tracking) |
| **Persona** | Student (views schedule & logs daily progress); Parent (generates, regenerates, updates & views linked child's schedule); SuperAdmin (full read/write) |
| **Module ID** | `STU-15` |
| **Priority** | **P0** (partial-progress `500` crash `STU15-GAP-01`, cross-student `analytics_id` reference `STU15-GAP-02`, unrestricted `PUT` mass assignment `STU15-GAP-03`, past-exam read failure `STU15-GAP-04`, silent non-AI fallback `STU15-GAP-05`, dead adaptive triggers `STU15-GAP-06`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-04` (exam type & target exam date), `STU-11` (`11_STUDENT_TEST_RESULTS_AND_ANALYTICS.md` — requires a completed diagnostic test's `analytics_id`), `STU-08` (Custom Tests / PYQ drills linked from days), Parent Schedule Generation (`PAR-12`), Phase 5 Shared Modules (`AI_INTEGRATION.md`, `ERROR_HANDLING.md`) |
| **Current implementation status** | **Backend:** Endpoints exist (`/api/schedule*`), but **partial progress crashes (`DayStatus.IN_PROGRESS` missing)** (`STU15-GAP-01`), **`analytics_id` ownership is unchecked** (`STU15-GAP-02`), **`PUT` overwrites arbitrary fields & `paused` is missing** (`STU15-GAP-03`), **past-exam schedules fail serialization** (`STU15-GAP-04`), **Gemini failures silently fall back to deterministic plans** (`STU15-GAP-05`), **adaptive triggers never fire** (`STU15-GAP-06`), and **blocking retries run on the event loop** (`STU15-GAP-07`) · **Web:** `ChildSchedulePage.tsx` + `DayDetailPage.tsx` + Parent `ScheduleGeneratePage.tsx` · **Flutter:** **Partially implemented** (view, day detail with refresh fallback, progress sheet & parent generator exist, but **status/slider desync triggers the backend partial-progress crash** (`STU15-GAP-09`), **parent refresh loses `isParent`**, **offline cache is write-only**, **stale summary on pop**, and **DTOs drop topic time/notes**) |
| **Source files analysed** | `Backend/routers/schedule_router.py`, `Backend/models/schedule_models.py`, `Backend/services/{schedule_service,gemini_scheduler_service,adaptive_scheduler,progress_tracker}.py`, `Backend/tests/test_schedule_verification.py`, `Frontend_Website/src/services/scheduleApi.ts`, `Frontend_Website/src/pages/student/ChildSchedulePage.tsx`, `Frontend_Website/src/pages/schedule/DayDetailPage.tsx`, `Android_App/lib/features/schedule/{data/datasources/{schedule_remote_data_source,schedule_local_data_source}.dart,data/dto/schedule_dtos.dart,data/repositories/schedule_repository_impl.dart,presentation/providers/schedule_providers.dart,presentation/controllers/schedule_generate_controller.dart,presentation/pages/{child_schedule_page,day_detail_page,schedule_history_page}.dart,presentation/widgets/{day_completion_sheet,schedule_progress_header}.dart}`, `Android_App/lib/router/app_router.dart` |

---

## B. Module Purpose

- **Why it exists:** Converts a student's diagnostic test analytics (`topic_analysis`, weak/strong topics, accuracy) plus exam syllabus weightages and available daily study hours (2–8 h) into a prioritized, day-by-day study plan with subtopics, resources, learning goals, and milestones.
- **Problem it solves:** Removes guesswork about *what to study today* and tracks daily completion so students and parents can see drift, streaks, and exam readiness.
- **Rolling-window design:** Both Gemini and fallback generation produce **at most `PLAN_WINDOW_DAYS = 14` days** per request (`schedule_service.py:81, 600`) — **not** the entire horizon until exam day. UI must describe this honestly as a *"14-day rolling plan"* (next window generated via regenerate/new plan).
- **Who uses it:**
  - **Student:** Views active schedule (`/child/schedule`), opens a day (`/schedule/:scheduleId/day/:dayNumber`), and submits daily progress (`Completed` / `Partial` / `Skipped`).
  - **Parent:** Generates a plan from one of the child's completed test analytics (`/parent/schedule/generate/:childId`), views progress (`/parent/schedule/:childId`), regenerates from a current day, and browses history (`/parent/schedule/:childId/history`).
  - **SuperAdmin:** Full read/write via `verify_schedule_access`.
- **Expected outcome:** Plans are grounded in the student's **own** analytics, generation never blocks the server event loop or silently substitutes non-AI output, partial/full/skipped days persist reliably, and progress metrics remain accurate after refresh and re-login.

---

## C. Existing Application Analysis

### C.1 Backend Router & RBAC (`Backend/routers/schedule_router.py`)
- **Prefix:** `/api/schedule`. Auth: `get_current_user_testing` (verified JWT principal from `middleware.testing_auth`).
- **`verify_schedule_access(current_user, target_student_id)` (`lines 141-178`):**
  - `superadmin` → allowed.
  - `student` → `caller_sid == target_student_id` else `403 "Access denied: Students can only access their own schedules"`.
  - `parent` → `ChildService.get_child_by_id(target_student_id).parent_id == caller_pid` else `403 "Access denied: Parent is not linked to this student"` (fails closed on lookup errors).
  - Any other role → `403`.
- **Important role asymmetry:**
  - **All endpoints** (including `POST /generate`, `PUT /{id}`, `DELETE /{id}`, `POST /{id}/regenerate`, `POST /progress/update`) call `verify_schedule_access`, which permits **both the student and the linked parent** (and SuperAdmin).
  - However, **Flutter `ScheduleRepositoryImpl` restricts generation/regeneration/update to `Role.parent`** (`schedule_repository_impl.dart:48, 78, 116`) and progress updates to `Role.child` (`line 153`). The Student empty state explicitly says *"your parent can generate one from your latest analysis"* (`child_schedule_page.dart:78`).

### C.2 Generation Pipeline (`schedule_service.py:468-850`, `gemini_scheduler_service.py`)
1. **AI preflight (GAP-038):** `_require_ai_configuration()` (`lines 395-406`) checks `GOOGLE_API_KEY` is non-empty; missing key → `SchedulerAIUnavailableError` → **`503`**.
2. **Validation:** `exam_date > date.today()` (else `400`), `2.0 <= daily_study_hours <= 8.0`, `analytics_id` must exist in `analytics_reports` or `analytics` (else `404`), `student_id` must exist in `children` or `students` (else `404`).
   - **Confirmed P1 (`STU15-GAP-02`):** `fetch_analytics_from_firestore(analytics_id)` (`lines 127-176`) **never checks that the analytics document's `student_id` matches `request.student_id`** — any valid `analytics_id` can be referenced.
3. **Priority calculation:** `PriorityCalculator(exam_type)` scores each `topic_analysis` entry; sorted descending by `priority_score`.
4. **Time constraints:** `available_days` until exam; capped to `plan_window_days = min(available_days, 14)`; revision/practice/buffer days computed for the 14-day window.
5. **Gemini call (`gemini_scheduler_service.py`):**
   - Model: `GEMINI_MODEL` env or default `"gemini-3.5-flash-lite"` (`line 164`); `temperature=0.7`, `max_output_tokens=16384`, `timeout=60s`.
   - Up to `1 + 3` attempts with exponential backoff (`2s → 4s → 8s`), plus up to 2 refinement rounds on `SchedulerValidationError` (`lines 851-876`).
   - **Confirmed P1 (`STU15-GAP-07`):** `generate_schedule` is an `async def` FastAPI handler calling this **synchronous blocking function (with `time.sleep`) directly on the event loop** (`schedule_router.py:267`), not `run_in_threadpool`.
   - **Confirmed P1 (`STU15-GAP-05`):** On `SchedulerParsingError`, `"api key"`, `"400"`, `"quota"`, `"404"`, `"deprecated"`, etc., `ScheduleService.generate_schedule` (`lines 668-694`) **silently synthesizes `_build_deterministic_schedule`** and saves it as `active` with no `isFallback`/`source` field — contradicting the GAP-038 *"never a silent synthesized schedule"* policy. Additionally `_build_deterministic_schedule` passes nonexistent fields (`DailyTopic.difficulty`, `ScheduleDay.day_type/daily_goal/milestone`, `Schedule.created_at/updated_at`) which Pydantic silently drops.
   - Gemini path (`gemini_scheduler_service.py:456-471`) leaves `start_date=None`, `priority_topics=[]`, `buffer_days=[]`.

### C.3 Progress & Adaptive Rescheduling (`progress_tracker.py`, `adaptive_scheduler.py`)
- **Storage:** Progress saved to subcollection `schedules/{schedule_id}/progress/{day_number}` (`save_progress_to_firestore`, lines 107-150); parent `schedules/{schedule_id}` updated with per-day `status`, `completed`, `completion_percentage`, and overall `completion_percentage`.
- **Confirmed P1 crash (`STU15-GAP-01`):** `DayStatus` enum (`schedule_models.py:58-62`) defines only `COMPLETED`, `PARTIAL`, `SKIPPED`, but `update_daily_progress` (`progress_tracker.py:334`) and `mark_topic_complete` (`line 469`) assign **`DayStatus.IN_PROGRESS`** → `AttributeError` → **`500`** whenever `0 < completion_percentage < 100`. Client-supplied `progress_data.status` (`"partial"`) is ignored in favor of percentage thresholds.
- **Confirmed P1 (`STU15-GAP-03`):** `update_schedule` (`schedule_service.py:1051-1078`) runs `schedule_data.update(updates)` with **no allowlist** — clients can overwrite `student_id`, `days` (erasing progress), `exam_date`, `exam_type`, or `schedule_id`, despite the router docstring claiming these are restricted. `ScheduleStatus` also lacks `paused` (`schedule_models.py:51-55`), so `{"status": "paused"}` raises `ValidationError` → wrapped as `ScheduleServiceError` → **`500`**.
- **Confirmed P1 (`STU15-GAP-04`):** `Schedule` has `@field_validator('exam_date')` requiring `v > date.today()` (`schedule_models.py:551-559`). Once exam day arrives, `get_schedule` returns **`500`**, `get_student_schedules` **silently drops** the schedule from history (`lines 965-981`), and all `ProgressTracker` methods fail.
- **Confirmed P1 (`STU15-GAP-06`):** `_check_reschedule_trigger` (`progress_tracker.py:1054-1080`) passes only `days_completed` and `time_spent` into `detect_reschedule_triggers`, leaving `missed_days=[]`, `current_day=1`, `topic_overruns=[]`, `practice_test_scores={}` — so missed-day, overrun, and low-score triggers never fire, drift is always negative, and any trigger is only written to logs (never returned to the client).
- **Regeneration (`adaptive_scheduler.py:340-522`):** Keeps days `< current_day_number`, asks Gemini for `total_days = available_days` (**uncapped**, unlike the 14-day initial cap — risks `MAX_TOKENS` truncation for exams >14 days away), renumbers new days from `current_day_number` starting at `date.today()`, and saves.
- **Confirmed P2 metric bugs (`STU15-GAP-08`):**
  - `calculate_completion_percentage` (`progress_tracker.py:700-729`) aggregates `time_spent` by `topic` **name only** (ignoring `day_number` and topic `completion_percentage`), then counts `min(total_time_for_name, topic.estimated_hours)` for **every occurrence** of that name across days — double-counting recurring topics and counting unchecked topics.
  - `calculate_study_streak` (`lines 940-949`) starts at `expected_date = date.today()` and breaks when the latest entry is yesterday → streak drops to **0** every morning until today's progress is logged.
  - `update_date` is client-supplied (`schedule_models.py:633`) — streaks can be backdated.
  - `get_today_tasks` (`lines 628-636`) returns `[]` when today is outside the 14-day window, and `difficulty` is always `"medium"` (`line 648`).

### C.4 Existing Flutter Implementation (`Android_App/lib/features/schedule/`)
- **Routes (`app_router.dart:432-437, 526-571`):**
  - `/child/schedule?scheduleId=` → `ChildSchedulePage` (student shell).
  - `/schedule/:scheduleId/day/:dayNumber` → `DayDetailPage` (shared guard `loc.startsWith('/schedule/')`; `day`/`schedule`/`isParent` passed via `extra`, with GAP-033 backend fetch fallback when `extra == null`).
  - `/parent/schedule/generate/:childId?analyticsId=` → `ScheduleGeneratePage`.
  - `/parent/schedule/:childId` → `ParentScheduleViewerPage`.
  - `/parent/schedule/:childId/history` → `ScheduleHistoryPage`.
- **Data layer:**
  - `ScheduleRemoteDataSourceImpl` calls all 9 endpoints; sets **60s** `sendTimeout`/`receiveTimeout` on `generate` and `regenerate` (`schedule_remote_data_source.dart:76, 153`).
  - `ScheduleRepositoryImpl` requires `Role.parent` for generate/regenerate/update/history (`lines 48, 78, 116, 234`) and `Role.child` for `updateProgress` (`line 153`).
  - **Offline cache (`schedule_local_data_source.dart`):** Saves `last_schedule_{studentId}` in `SharedPreferences` on generate/regenerate/update/fetch, **but `getActiveSchedule` never reads it on network error** (`schedule_repository_impl.dart:214-216`) and **never clears it when the server returns `null`** (unlike web `scheduleApi.ts:129-137`).
- **UI defects confirmed:**
  - **`DayCompletionSheet` (`day_completion_sheet.dart`):**
    - `initState` sets `_completionPercentage = 100.0` for fresh days (`lines 44-46`). Tapping `Partial` leaves `_completionPercentage = 100.0` (unless slider moved) → backend marks the day `completed`.
    - Moving the slider to `1..99%` leaves `_status = 'completed'` → sends contradictory payload and triggers the backend `DayStatus.IN_PROGRESS` **`500`** (`STU15-GAP-01`).
    - All topic checkboxes start `true` (`line 49`); unchecked topics are still sent in `topicsCompleted` with `time_spent` (`lines 92-97`), which the backend counts toward completion.
    - Selected status chip uses `Colors.black` text (`line 305`) — dark-theme leftover.
  - **Stale state after save (`day_detail_page.dart:114-127`):** `_openCompletionSheet` updates only local `_day` via `copyWith`; it does **not** invalidate `activeScheduleProvider` or `progressSummaryProvider`, so returning to `ChildSchedulePage` shows stale progress until manual pull-to-refresh.
  - **Parent refresh role loss (`app_router.dart:560`, `day_detail_page.dart:300-320`):** `isParent` comes only from `extra` (`?? false`). On web refresh/deep link, a parent sees the `Mark Day Complete` button, which then fails `requireToken(Role.child)`.
  - **Misleading `404` handling (`schedule_generate_controller.dart:247-252`):** Missing analytics/student (`404`) sets `isBackendUnavailable = true` instead of *"Complete a diagnostic test first"*.
  - **DTO drops (`schedule_dtos.dart`):** `Schedule` drops `start_date` and `completion_percentage`; `ScheduleDay` drops `status`; `DailyTopic` drops `time_spent` and `completion_notes`.
  - **Dead parameter & week strip:** `ChildSchedulePage` ignores `widget.scheduleId` (`child_schedule_page.dart:44`); `WeekStripView.onDaySelected` only sets `_selectedDayNumber` without scrolling/filtering the day list (`lines 197-201`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Generate AI Schedule | Build 14-day rolling plan from test analytics, exam date & daily hours (2–8h) | Parent: `Generate Schedule` → pick analytics, exam date, hours → submit | `201 Schedule` persisted to Firestore; previous plan handling prompted | Partially implemented | `POST /api/schedule/generate` | Student self, linked Parent, SuperAdmin (Flutter: Parent only) | Blocking event loop (`STU15-GAP-07`); unchecked `analytics_id` owner (`STU15-GAP-02`); silent deterministic fallback (`STU15-GAP-05`); `404` mislabeled backend down (`STU15-GAP-10`) |
| Existing Active Plan Guard | Warn before overwriting/replacing an active plan | Submit generate when active plan exists | Dialog offers View Existing / Regenerate / Create New | Fully implemented (Flutter Parent) | `GET /api/schedule/student/{id}?status_filter=active` | Self / linked Parent / SuperAdmin | Creating new plan does not auto-abandon old active plan (multiple `active` docs; `[0]` returned) |
| View Active Schedule | Progress header, today banner, week strip, day-type filters, day cards | Student: open `My Study Schedule` | Shows real active plan or honest empty state; pull-to-refresh | Partially implemented | `GET /api/schedule/student/{id}`, `GET /progress/{id}`, `GET /progress/today` | Self / linked Parent / SuperAdmin | Past-exam plan 500s (`STU15-GAP-04`); write-only offline cache (`STU15-GAP-10`); `?scheduleId=` ignored & week strip doesn't scroll (`STU15-GAP-11`) |
| Day Detail & Resources | View topics, subtopics, resources, goals, milestones for a day | Tap a day card | Loads from memory or backend on refresh/deep link; parent sees read-only notice | Partially implemented | `GET /api/schedule/{schedule_id}` | Self / linked Parent / SuperAdmin | `isParent` lost on refresh → parent sees `Mark Day Complete` (`STU15-GAP-10`); saved time/notes dropped from DTO (`STU15-GAP-11`) |
| Log Daily Progress | Mark day `completed` / `partial` / `skipped` with per-topic hours & notes | Student: `Mark Day Complete` → check topics, enter hours/notes, save | Saves subcollection doc + updates day & overall %; list updates immediately | **Broken for Partial (P1)** | `POST /api/schedule/progress/update` | Self / linked Parent / SuperAdmin (Flutter: Child only) | `DayStatus.IN_PROGRESS` `500` on 1–99% (`STU15-GAP-01`); Flutter status/slider desync & stale summary on pop (`STU15-GAP-09`) |
| Progress Summary & Streak | Completion %, days/topics completed, hours studied, drift, streak, exam countdown | View header on schedule screen | Accurate hours-weighted %, live streak (yesterday counts until today ends) | Partially implemented | `GET /api/schedule/progress/{schedule_id}` | Self / linked Parent / SuperAdmin | Recurring topic double-count; morning streak = 0; client-supplied `update_date` (`STU15-GAP-08`) |
| Adaptive Reschedule Triggers | Detect missed days, overruns, >3 days behind, or <50% test accuracy | Automatic on progress update | Surface "Reschedule recommended" banner with reason & severity | **Broken (P1)** | `_check_reschedule_trigger` → `AdaptiveScheduler.detect_reschedule_triggers` | Server-side | Missing trigger inputs → never fires; only logs (`STU15-GAP-06`) |
| Regenerate Remaining Plan | Re-plan from `current_day` onward while preserving earlier days | Parent: `Regenerate` → pick current day → confirm | Preserves prior days; generates feasible remaining window | Partially implemented | `POST /api/schedule/{id}/regenerate` | Self / linked Parent / SuperAdmin (Flutter: Parent only) | Uncapped `available_days` risks token truncation; blocks event loop; silent fallback (`STU15-GAP-05/07`) |
| Update / Pause / Delete Schedule | Pause, update daily hours, or soft-delete (`abandoned`) | Parent: schedule settings | Allowlisted fields only; `paused` supported; history preserved | **Partially implemented (P1)** | `PUT /api/schedule/{id}`, `DELETE /api/schedule/{id}` | Self / linked Parent / SuperAdmin | Mass assignment of `student_id`/`days`; `paused` → `500` (`STU15-GAP-03`); no Flutter pause/delete UI |
| Schedule History | Browse past/completed/abandoned schedules newest-first | Parent: `Schedule History` → tap card | Lists all schedules (including past-exam ones) with completion stats | Partially implemented | `GET /api/schedule/student/{id}/history?limit=` | Self / linked Parent / SuperAdmin | Past-exam schedules silently dropped (`STU15-GAP-04`); Flutter repository requires Parent token (`STU15-GAP-10`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ChildSchedulePage` (`/child/schedule`)
1. **Screen name & purpose:** `ChildSchedulePage` — student's active 14-day rolling study plan with progress ring, streak, exam countdown, week strip, and filterable day cards.
2. **Entry point:** Student Dashboard (`Home Hub` → Today's Study Plan card, `STU-02`) or `More` → `Personalized Study Schedule`.
3. **Navigation destinations:**
   - Tap day card → `/schedule/{scheduleId}/day/{dayNumber}` (`DayDetailPage`).
   - No active schedule → `Browse PYQ Bank` / `Take Diagnostic Test` (`STU-09`) CTA; informational note *"Ask your parent to generate your plan from your latest test analysis."*
4. **UI layout (Light Lavender Luxury):**
   - `ScheduleProgressHeader`: circular completion ring, `X / 14 Days` (label **"14-day rolling window"**, not total days to exam), `Target Exam`, `Study Streak`, `Exam In N Days`, `Daily Target`.
   - `Today Priority Focus` banner (when `GET /progress/today` returns items).
   - **Reschedule recommendation banner** (proposed, once `STU15-GAP-06` is fixed): *"You're 3 days behind — tap to ask your parent to re-plan."*
   - `WeekStripView`: 7-day horizontal strip (tap scrolls to & highlights the day in the list — fix dead `_selectedDayNumber`).
   - `DayFilterBar`: `All` | `Revision` | `Practice` | `Buffer`.
   - Day cards (`ScheduleCard`): `Day N`, date, `TODAY` / `UP NEXT` / `REVISION` / `PRACTICE` / `BUFFER` pills, topics with allocated hours, progress bar.
5. **Header & app bar:** Transparent `AppBar` titled `My Study Schedule`; optional history icon (once `getStudentHistory` allows Student role).
6. **Buttons & actions:** Pull-to-refresh (invalidates active schedule, summary, today enrichment); filter chips; week-strip day tap (scrolls list via `ScrollController`); day card tap.
7. **Forms & validation:** None on this screen (read + navigate).
8. **Loading state:** Centered `CircularProgressIndicator` with `Semantics(label: 'Loading study plan')` on first load; summary failure degrades gracefully to locally derived day counts.
9. **Empty state:**
   - No active schedule (`200 null`): *"No Active Schedule — your parent can generate one from your latest analysis."* (Never fall back to a stale cached schedule when server returns `null` — clear cache instead.)
   - Offline with cached copy: show cached schedule with an explicit **"Offline — last synced {time}"** banner (currently missing because cache is never read).
10. **Error state:**
    - Network/server error without cache → `ErrorState(message, onRetry)`.
    - Past-exam schedule (`STU15-GAP-04` fixed) → show completed/archived plan with `Exam completed` banner instead of `500`.
11. **Success state:** Live progress ring and day statuses matching Firestore; updates immediately when returning from `DayDetailPage` (invalidate providers on pop).
12. **Responsive behaviour:** Phone: single-column cards; Tablet (≥900 dp): two-pane (week strip + day list on left, selected day summary on right).
13. **Accessibility requirements:** Progress ring exposes `Semantics(label: 'Study progress X percent, Y of 14 days completed')`; priority/status never conveyed by color alone.
14. **API calls triggered:** `GET /api/schedule/student/{student_id}?status_filter=active`; `GET /api/schedule/progress/{schedule_id}`; `GET /api/schedule/progress/today?schedule_id=...` (non-blocking).
15. **Data displayed:** `Schedule` (`scheduleId`, `examType`, `examDate`, `startDate`, `totalDays`, `dailyStudyHours`, `status`, `completionPercentage`, `days[]`, `revisionDays`, `practiceTestDays`, `bufferDays`), `ProgressSummary`, `TodayTopicItem[]`.
16. **Permission requirements:** Authenticated Student JWT (`student_id` must equal JWT `student_id`).

### E.2 `DayDetailPage` (`/schedule/:scheduleId/day/:dayNumber`)
1. **Screen name & purpose:** `DayDetailPage` — full topic breakdown (subtopics, resources, goals), milestones, and daily completion logging.
2. **Entry point:** Day card tap (passes `extra`); deep link / web refresh (fetches via `GET /api/schedule/{scheduleId}`, GAP-033).
3. **Navigation destinations:** Back → `/child/schedule` (or `/parent/schedule/:childId`); `Mark Day Complete` → `DayCompletionSheet` modal.
4. **UI layout:**
   - Header card: day-type pill (`Study Day` / `Revision Day` / `Practice Test` / `Buffer Day`), `COMPLETED` or `N% DONE` pill, `Day N • YYYY-MM-DD`, planned hours & topic count.
   - Topic cards: title, priority pill (`critical`/`high`/`medium`/`low`), subject & estimated hours, bullet subtopics, recommended resources, learning goals, and **saved actual hours + completion notes** (add `timeSpent`/`completionNotes` to `DailyTopic` DTO).
   - `Daily Milestones` card.
   - Bottom action: Student → gradient `Mark Day Complete` / `Update Day Progress`; Parent → read-only notice (derived from **active session role**, not just `extra`).
5. **Header & app bar:** `AppBar(title: Text('Day $dayNumber'))`.
6. **Buttons & actions:** `Retry` on load error; `Mark Day Complete` / `Update Day Progress` (Student only).
7. **Forms & validation:** Hosted in `DayCompletionSheet` (see E.3).
8. **Loading state:** Full-screen spinner while `_loadFromBackend()` runs when `extra == null`.
9. **Empty state:** Buffer/rest day with no topics → *"No specific topics planned for this buffer or rest day."*
10. **Error state:** Missing day → *"Day N was not found in this schedule."* + Retry; `403` → *"You don't have access to this schedule."*
11. **Success state:** Saving progress updates the header pill, topic notes/hours, and invalidates `activeScheduleProvider(studentId)` + `progressSummaryProvider(scheduleId)` before popping back.
12. **Responsive behaviour:** Phone: single scroll; Tablet: topics in 2-column grid with sticky bottom action bar.
13. **Accessibility requirements:** Topic cards use semantic headings; status pills have text labels; ≥48 dp bottom CTA.
14. **API calls triggered:** `GET /api/schedule/{scheduleId}` (when `extra == null` or on refresh); `POST /api/schedule/progress/update` (via sheet).
15. **Data displayed:** `ScheduleDay` (`dayNumber`, `scheduleDate`, `status`, `subjects`, `topics[]` incl. `timeSpent`/`completionNotes`, `totalHours`, `milestones`, `completed`, `completionPercentage`).
16. **Permission requirements:** Authenticated Student, linked Parent, or SuperAdmin JWT. **`isParent` must be resolved from `sessionManager.currentSession.role` (or route prefix), never solely from `extra`.**

### E.3 `DayCompletionSheet` (Modal Bottom Sheet)
1. **Screen name & purpose:** `DayCompletionSheet` — records daily status, per-topic completion, actual hours spent, notes, and overall completion %.
2. **Entry point:** `Mark Day Complete` / `Update Day Progress` in `DayDetailPage`.
3. **Navigation destination:** Pop on success (callback refreshes parent providers); close icon dismisses without saving.
4. **UI layout:** Frosted top-rounded sheet (`borderRadius: 24`), drag handle, status chips (`Completed` | `Partial` | `Skipped`), topic checklist cards (checkbox + `Hours Spent` + `Notes`), overall completion slider, inline error text, `Save Progress` gradient button.
5. **Header & actions:** Title `Mark Day N Complete` (or `Update Day N Progress`); close `IconButton`.
6. **Forms & validation rules:**
   - **Single source of truth for status:** derive `_status` from `_completionPercentage` (`100 → completed`, `1..99 → partial`, `0 → skipped`) **or** update `_completionPercentage` when a status chip is tapped (`Completed → 100`, `Skipped → 0`, `Partial → clamp(current, 1, 99)` — never leave at `100`). Eliminates the contradictory `{status: 'completed', completionPercentage: 50}` payload.
   - Unchecked topics: either omit from `topicsCompleted` or send `time_spent: 0` (once backend respects topic `completion_percentage`).
   - `Hours Spent`: `>= 0.0`, decimal keyboard; invalid text shows inline field error (currently silently falls back to `estimatedHours`).
   - Pre-populate existing `timeSpent`/`completionNotes` when updating a partially completed day.
7. **Loading state:** `Save Progress` replaced by spinner (`_isSubmitting`); inputs disabled during submit.
8. **Empty state:** Days with 0 topics show overall % slider + notes only.
9. **Error state:** Inline `_errorMessage` banner (`500` partial-progress fix required on backend; network error preserves entered values for retry).
10. **Success state:** Snackbar *"Study progress recorded successfully!"*; sheet pops; `DayDetailPage` and `ChildSchedulePage` reflect new progress immediately.
11. **Responsive & accessibility:** Scrolls above keyboard (`viewInsets.bottom`); slider has semantic value label; selected chip uses high-contrast Light Lavender tokens (remove `Colors.black` text).
12. **API calls triggered:** `POST /api/schedule/progress/update`.
13. **Permissions:** Student JWT (`Role.child`).

### E.4 End-to-End Workflow Diagram

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/schedule/generate/:childId)
    participant S as Student (Flutter /child/schedule)
    participant API as FastAPI /api/schedule
    participant SVC as ScheduleService / ProgressTracker
    participant G as Gemini (gemini-3.5-flash-lite)
    participant FS as Firestore

    P->>API: GET /api/schedule/student/{childId}?status_filter=active
    API-->>P: Existing active schedule (if any) -> confirm replace
    P->>API: POST /api/schedule/generate { student_id, analytics_id, exam_type, exam_date, daily_study_hours }
    API->>API: verify_schedule_access(parent, childId)
    Note over SVC: [FIX STU15-GAP-02] Verify analytics.student_id == student_id
    SVC->>FS: Read analytics_reports/{analytics_id} + children/{student_id}
    SVC->>SVC: PriorityCalculator + syllabus weightages + 14-day window
    Note over API,G: [FIX STU15-GAP-07] run_in_threadpool / background job (no event-loop block)
    alt No GOOGLE_API_KEY
        API-->>P: 503 SchedulerAIUnavailableError
    else Live Gemini call (no silent deterministic fallback [FIX STU15-GAP-05])
        SVC->>G: Context JSON prompt (timeout 60s, bounded retries)
        G-->>SVC: daily_schedule JSON (<=14 days)
        SVC->>FS: Save schedules/{schedule_id} (status=active, start_date=today)
        API-->>P: 201 Schedule
    end
    S->>API: GET /api/schedule/student/{student_id}?status_filter=active
    API-->>S: Active Schedule + GET /progress/{schedule_id}
    S->>API: GET /api/schedule/{schedule_id} (DayDetailPage refresh/deep link)
    S->>API: POST /api/schedule/progress/update { day_number, status, topics_completed, total_time_spent, completion_percentage }
    Note over SVC: [FIX STU15-GAP-01] Map 1..99% -> DayStatus.PARTIAL (not IN_PROGRESS)
    SVC->>FS: Set schedules/{id}/progress/{day} + update schedules/{id}
    Note over SVC: [FIX STU15-GAP-06] Evaluate real missed_days / drift / overruns -> return rescheduleSuggestion
    API-->>S: 200 ProgressUpdate (+ rescheduleSuggested flag)
    S->>S: Invalidate activeScheduleProvider & progressSummaryProvider
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/schedule/generate` | JWT (Student self, linked Parent, SuperAdmin); Flutter: **Parent only** | `ScheduleRequest { student_id*, analytics_id*, exam_type*: JEE_MAIN\|JEE_ADVANCED\|NEET\|MHT_CET, exam_date* (>today), daily_study_hours (2.0..8.0, default 4.0), preferences? }` | `201` → `Schedule` (≤14 days) | `400` (validation), `401`, `403`, `404` (analytics/student not found), `422` (Pydantic), `503` (no `GOOGLE_API_KEY`), `500` | `ScheduleGeneratePage` | Keep form values; show inline/banner error; `404` → prompt to complete a diagnostic test |
| `GET` | `/api/schedule/student/{student_id}` | JWT (self, linked Parent, SuperAdmin) | Query: `status_filter=active` (default) | `200` → `Schedule` or `null` | `401`, `403`, `500` | `ChildSchedulePage`, `ParentScheduleViewerPage` | `null` → empty state + clear stale cache; network error → optional cached copy with Offline banner |
| `GET` | `/api/schedule/student/{student_id}/history` | JWT (self, linked Parent, SuperAdmin); Flutter repo currently **Parent-only** | Query: `limit` (1..100, default 10) | `200` → `List[Schedule]` (newest first) | `401`, `403`, `500` | `ScheduleHistoryPage` | `ErrorState` + Retry |
| `GET` | `/api/schedule/{schedule_id}` | JWT (self, linked Parent, SuperAdmin) | Path: `schedule_id` | `200` → `Schedule` | `401`, `403`, `404`, `500` (currently on past exam_date) | `DayDetailPage` (refresh/deep link) | Loading → error + Retry |
| `POST` | `/api/schedule/{schedule_id}/regenerate` | JWT (self, linked Parent, SuperAdmin); Flutter: **Parent only** | `{ current_day: int (>0) }` | `200` → `Schedule` (prior days preserved, renumbered from `current_day`) | `400`, `401`, `403`, `404`, `503`, `500` | `RegenerateModal` / Parent viewer | Show error; keep existing schedule intact |
| `PUT` | `/api/schedule/{schedule_id}` | JWT (self, linked Parent, SuperAdmin); Flutter: **Parent only** | `{ updates: { status?, notes?, daily_study_hours? } }` (must be allowlisted — `STU15-GAP-03`) | `200` → `Schedule` | `400`, `401`, `403`, `404`, `422`, `500` | Parent schedule settings | Show error; do not send `days`/`student_id`/`exam_date` |
| `DELETE` | `/api/schedule/{schedule_id}` | JWT (self, linked Parent, SuperAdmin) | Path: `schedule_id` | `200` → `{ success: true, message: "Schedule {id} deleted successfully" }` (soft-delete → `abandoned`) | `401`, `403`, `404`, `500` | Parent schedule settings | Confirm dialog; refresh active schedule |
| `POST` | `/api/schedule/progress/update` | JWT (self, linked Parent, SuperAdmin); Flutter: **Child only** | `ProgressUpdate { schedule_id*, day_number*>0, update_date*, status*: completed\|partial\|skipped, topics_completed: [{topic, time_spent, completion_percentage, notes?}], total_time_spent>=0, completion_percentage: 0..100, next_day_adjustments: [] }` | `200` → `ProgressUpdate` | `400`, `401`, `403`, `404` (schedule/day), `422`, `500` (currently on 1–99%!) | `DayCompletionSheet` | Keep sheet open with error; never lose entered hours/notes |
| `GET` | `/api/schedule/progress/{schedule_id}` | JWT (self, linked Parent, SuperAdmin) | Path: `schedule_id` | `200` → `ProgressSummary` map | `401`, `403`, `404`, `500` | `ScheduleProgressHeader` | Degrade to locally computed day counts |
| `GET` | `/api/schedule/progress/today` | JWT (self, linked Parent, SuperAdmin) | Query: `schedule_id*` | `200` → `List<TodayTopicItem>` (`[]` if none today) | `401`, `403`, `404`, `500` | `ChildSchedulePage` banner | Non-blocking: hide banner on error |

### Actual Response Examples

**`ProgressSummary` (`progress_tracker.py:560-577`):**
```json
{
  "schedule_id": "schedule_child_123_1734000000",
  "total_days": 14,
  "days_completed": 3,
  "days_remaining": 11,
  "total_topics": 22,
  "topics_completed": 6,
  "topics_remaining": 16,
  "total_hours_studied": 11.5,
  "completion_percentage": 27.38,
  "days_behind": 1,
  "days_ahead": 0,
  "average_daily_study_time": 3.83,
  "current_study_streak": 3,
  "status": "active",
  "exam_date": "2027-04-01",
  "days_until_exam": 107
}
```

**`TodayTopicItem` (`progress_tracker.py:651-660`):**
```json
[
  {
    "topic": "Thermodynamics",
    "subject": "Physics",
    "estimated_hours": 2.5,
    "subtopics": ["First Law", "Second Law", "Entropy"],
    "resources": ["NCERT Physics Chapter 12", "PYQ 2020-2024"],
    "goals": ["Solve 20 numerical problems on heat engines"],
    "priority": "critical",
    "difficulty": "medium"
  }
]
```

**Error envelope:** FastAPI `{"detail": "<message>"}` (and `{"detail": [{"loc": [...], "msg": "...", "type": "..."}]}` for `422`).

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK access (`allow read, write: if false;`). All reads/writes go through FastAPI Admin SDK.
- **Collections:**

| Collection / path | Document ID | Key fields | Ownership & relationships | Known issues |
|---|---|---|---|---|
| `schedules` | `schedule_{student_id}_{analytics_id}_{epoch}` (Gemini) or `schedule_{student_id}_{epoch}` (fallback) | `schedule_id`, `student_id`, `analytics_id`, `exam_type`, `exam_date` (`YYYY-MM-DD`), `start_date?`, `generated_date` (ISO), `total_days`, `daily_study_hours`, `status` (`active`\|`completed`\|`abandoned`), `completion_percentage`, `days[]` (`day_number`, `schedule_date`, `subjects[]`, `topics[]`, `total_hours`, `milestones[]`, `completed`, `status?`, `completion_percentage`), `revision_days[]`, `practice_test_days[]`, `buffer_days[]`, `priority_topics[]` | `student_id` → `children/{student_id}`; `analytics_id` → `analytics_reports/{analytics_id}` | **P1:** `analytics_id` owner unchecked (`STU15-GAP-02`); `PUT` can overwrite `student_id`/`days` (`STU15-GAP-03`); `exam_date <= today` breaks reads (`STU15-GAP-04`); embedded `days[]` (≤14 days) fits well under 1 MiB; no `updated_at` |
| `schedules/{schedule_id}/progress` | `{day_number}` | `schedule_id`, `day_number`, `update_date` (`YYYY-MM-DD`, **client-supplied**), `status`, `topics_completed[]`, `total_time_spent`, `completion_percentage`, `next_day_adjustments[]` | Subcollection of `schedules/{schedule_id}` | Partial writes blocked by `DayStatus.IN_PROGRESS` bug (`STU15-GAP-01`); client-controlled `update_date` (`STU15-GAP-08`) |
| `analytics_reports` (fallback `analytics`) | `{analytics_id}` | `student_id`, `topic_analysis[]`, `weak_topics[]`, `strong_topics[]`, `overview{}` | Source of topic priorities | Read without owner check (`STU15-GAP-02`) |
| `children` (fallback `students`) | `{student_id}` | Student profile / exam info | Verified via `verify_schedule_access` | — |

- **Indexes:** `schedules` queries use only `.where("student_id", "==", student_id)` (single-field index; status filter & newest-first sort done in Python, `schedule_service.py:929-986`). `progress` subcollection uses `.order_by("update_date", DESCENDING)` (single-field index — **no composite index needed**; note `firestore.indexes.json` has no schedule entries).
- **Local persistence (Flutter):** `SharedPreferences` key `last_schedule_{studentId}` stores the full schedule JSON (`schedule_local_data_source.dart`). Currently **write-only** (never read on failure, never cleared on `null`). No progress updates are queued offline — submitting progress offline fails and requires manual retry.

---

## H. Flutter Implementation Specification (No Code)

- **Backend prerequisites (P0/P1 — coordinate before Flutter E2E sign-off):**
  1. **Fix partial progress (`STU15-GAP-01`):** Replace `DayStatus.IN_PROGRESS` with `DayStatus.PARTIAL` in `progress_tracker.py:334, 469` (or respect `progress_data.status` directly while keeping `completed`/`completion_percentage` consistent).
  2. **Enforce analytics ownership (`STU15-GAP-02`):** In `generate_schedule`, verify `analytics_data.get("student_id") == request.student_id` (return `403` or `404` on mismatch so cross-student IDs aren't enumerable).
  3. **Allowlist `PUT` updates & add `paused` (`STU15-GAP-03`):** Permit only `status` (`active|paused|completed|abandoned`), `notes`, and `daily_study_hours` (`2..8`); add `PAUSED = "paused"` to `ScheduleStatus`; reject attempts to mutate `student_id`, `days`, `exam_date`, `exam_type`, `schedule_id` with `400`.
  4. **Allow historical `exam_date` on reads (`STU15-GAP-04`):** Move the `exam_date > today` check off the `Schedule` model (keep it only on `ScheduleRequest`), so past schedules serialize in `get_schedule`, history, and progress endpoints.
  5. **Remove silent deterministic fallback & unblock event loop (`STU15-GAP-05/07`):** Return `503` (or `502`) on Gemini auth/quota/parse failures instead of silently saving a deterministic plan (or add an explicit `generation_source: "gemini" | "deterministic_fallback"` field + `warning` if product explicitly approves fallback). Wrap blocking generation/regeneration in `run_in_threadpool` (or a background job) and cap regeneration to `PLAN_WINDOW_DAYS`.
  6. **Fix progress math, streak & triggers (`STU15-GAP-06/08`):** Key completion by `(day_number, topic_index/topic)` and honor topic `completion_percentage`; count yesterday as an active streak until today ends; set `update_date = date.today()` server-side; pass real `missed_days`, `current_day`, `topic_overruns` into `detect_reschedule_triggers` and return a `reschedule_suggestion` in the progress response.
- **Flutter data & repository fixes:**
  - Extend DTOs (`schedule_dtos.dart` + regenerate `.g.dart`): add `startDate` & `completionPercentage` to `Schedule`, `status` to `ScheduleDay`, and `timeSpent` & `completionNotes` to `DailyTopic`.
  - **Role-aware `DayDetailPage`:** derive read-only mode from `sessionManager.currentSession.role == Role.parent` (or route location), not just `extra['isParent']`.
  - **Offline cache honesty:** in `ScheduleRepositoryImpl.getActiveSchedule`, clear `last_schedule_$studentId` when server returns `null` or `403`/`404`; on network failure, return cached schedule wrapped with an `isOfflineCache` indicator so UI can show a *"Last synced"* banner.
  - **Allow Student history:** change `getStudentHistory` to use `_getTokenForActiveOrRole()` instead of forcing `Role.parent`.
  - **Fix `404` mapping in `ScheduleGenerateController`:** show *"No test analytics found for this student — schedule a diagnostic test first"* with a CTA, not `isBackendUnavailable`.
  - **Increase / align generation timeout:** match backend threadpool execution time (e.g., 90–120s) with clear staged progress copy (*"Analyzing weak topics…"*, *"Building your 14-day plan…"*).
- **Flutter UI fixes:**
  - **`DayCompletionSheet`:** unify status & slider (tapping `Partial` sets slider to `50%` if currently `0` or `100`; moving slider updates `_status` automatically); start unchecked topics out of `topicsCompleted` (or `time_spent: 0`); validate numeric hours inline; replace `Colors.black` selected-chip text with theme tokens.
  - **Invalidate providers on save:** in `DayDetailPage._openCompletionSheet`, call `ref.invalidate(activeScheduleProvider(schedule.studentId))` and `ref.invalidate(progressSummaryProvider(schedule.scheduleId))` on success.
  - **`ChildSchedulePage`:** honor `widget.scheduleId` when provided (load via `getSchedule(scheduleId)` in read-only/historical mode); wire `WeekStripView.onDaySelected` to scroll the day list (`Scrollable.ensureVisible` / `ScrollController`); label window as `14-day rolling plan`; surface `reschedule_suggestion` banner.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P1):** Replace `DayStatus.IN_PROGRESS` with `DayStatus.PARTIAL`; honor topic completion flags; set `update_date` server-side | Partial & topic-level progress saves return `200` (`STU15-GAP-01/08`) | `STU-01` |
| 2 | **Backend (P1):** Verify `analytics_data["student_id"] == request.student_id`; allowlist `PUT` fields; add `PAUSED` to `ScheduleStatus`; move `exam_date > today` validation to `ScheduleRequest` only | Cross-student analytics blocked; no mass assignment; `paused` works; past schedules readable (`STU15-GAP-02/03/04`) | Step 1 |
| 3 | **Backend (P1):** Remove silent deterministic fallback (or add explicit opt-in + `generation_source`), run blocking Gemini calls via `run_in_threadpool`, cap regeneration at 14 days, populate `start_date`/`priority_topics`/`buffer_days` | No silent fake AI plans; event loop stays responsive; regeneration won't truncate (`STU15-GAP-05/07/11`) | Step 2 |
| 4 | **Backend (P1/P2):** Key completion by `(day, topic)`, fix morning streak (yesterday counts), pass full trigger inputs and return `reschedule_suggestion` | Accurate % & streaks; adaptive triggers actually fire (`STU15-GAP-06/08`) | Step 1 |
| 5 | **Flutter:** Update `schedule_dtos.dart` (`startDate`, `completionPercentage`, `status`, `timeSpent`, `completionNotes`), regenerate `schedule_dtos.g.dart`, and update `ScheduleRepositoryImpl` (offline cache read/clear, Student history token) | Complete DTO parity; honest offline cache; student history supported (`STU15-GAP-10/11`) | Steps 1–4 |
| 6 | **Flutter:** Fix `DayCompletionSheet` status/slider synchronization, topic checklist filtering, numeric validation, pre-fill on update, and Light Lavender chip contrast | Consistent payloads; no accidental 100% Partial or slider-triggered 500 (`STU15-GAP-09`) | Step 1 |
| 7 | **Flutter:** Derive `isParent` on `DayDetailPage` from active session role; invalidate `activeScheduleProvider` & `progressSummaryProvider` after progress save | Parent refresh stays read-only; schedule list updates immediately on pop (`STU15-GAP-09/10`) | Step 5 |
| 8 | **Flutter:** Honor `?scheduleId=` on `ChildSchedulePage`, wire `WeekStripView` scroll-to-day, label 14-day rolling window, and add reschedule-suggestion banner | Deep links work; week strip scrolls; rolling window & drift communicated clearly | Steps 4–5 |
| 9 | **Flutter (Parent):** Fix `404` analytics copy + diagnostic CTA in `ScheduleGenerateController`; add Pause / Resume / Abandon actions using `PUT`/`DELETE` | Accurate empty-analytics guidance; full plan lifecycle controls | Steps 2, 5 |
| 10 | **Theme & a11y:** Apply Light Lavender Luxury glass cards, staged generation loader, tablet two-pane layout, and semantic labels | Consistent premium UI across Student & Parent | Phase 5 theme |
| 11 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project (including past exam date, partial progress, cross-student analytics, refresh & restart) | All §J criteria pass | Steps 1–10 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student marks day `Partial` with slider at 50% | **Positive (P1 regression)** | `POST /progress/update` returns `200`; `day.status == "partial"`, `completed == false`, `completion_percentage == 50.0` — **no `500`** (`STU15-GAP-01`) |
| Tap `Partial` chip without touching slider on a fresh day | **UI regression** | Slider moves to `<100` (e.g. 50%); payload never sends `{status: 'partial', completionPercentage: 100}` (`STU15-GAP-09`) |
| Uncheck Topic B, enter 1.5h on Topic A, save | **Calculation** | Only Topic A's time counts toward completion %; Topic B contributes 0 (`STU15-GAP-08`) |
| Save progress → immediately press Back to `ChildSchedulePage` | **State refresh** | Day card and `ScheduleProgressHeader` show updated % **without** manual pull-to-refresh (`STU15-GAP-09`) |
| Student A generates schedule using Student B's `analytics_id` | **Security (P1)** | `403`/`404` rejected; no schedule created from another student's analytics (`STU15-GAP-02`) |
| Unlinked Parent / other Student reads or mutates schedule | **RBAC** | `403` on `GET`, `PUT`, `DELETE`, `regenerate`, `progress/update`; linked Parent & SuperAdmin succeed |
| `PUT /api/schedule/{id}` with `{"updates": {"student_id": "victim", "days": []}}` | **Security (P1)** | `400` rejected; `student_id` and `days` unchanged (`STU15-GAP-03`) |
| `PUT` with `{"updates": {"status": "paused"}}` → `GET ?status_filter=paused` | **Positive** | `200` with `status == "paused"`; returned by `status_filter=paused` (`STU15-GAP-03`) |
| Open schedule on/after `exam_date` (seed exam_date = today/yesterday) | **Boundary (P1)** | `GET /{id}`, `/history`, and `/progress/{id}` return `200` with `days_until_exam <= 0` — never `500` or silently dropped (`STU15-GAP-04`) |
| Backend has no `GOOGLE_API_KEY` | **Config failure** | `503` with clear message; read-only schedule endpoints still work |
| Gemini returns `400` invalid key / `429` quota / malformed JSON | **AI failure (P1)** | Honest `503`/`502` error surfaced (or explicit `generation_source` warning if fallback approved) — never an unlabeled deterministic plan (`STU15-GAP-05`) |
| Regenerate plan when exam is 60 days away | **AI / Scale** | Gemini asked for ≤14 days; completes without `MAX_TOKENS` truncation; prior days preserved (`STU15-GAP-07`) |
| Concurrent schedule generation while calling `GET /api/health` | **Performance** | Health/other requests respond promptly (event loop not blocked by `time.sleep`/Gemini) (`STU15-GAP-07`) |
| Study 3 consecutive days through yesterday; open app today before logging | **Streak logic** | `current_study_streak == 3` (not `0`); backdated `update_date` from client is ignored (`STU15-GAP-08`) |
| Miss 3 days / fall 3 days behind | **Adaptive trigger** | Progress response includes `reschedule_suggestion` and UI shows banner (`STU15-GAP-06`) |
| Parent opens `/schedule/{id}/day/1` and refreshes browser | **Role persistence** | Still sees read-only notice, **no** `Mark Day Complete` button (`STU15-GAP-10`) |
| Generate for child with zero analytics (`404`) | **Negative UX** | Shows *"Complete a diagnostic test first"* + CTA, not "Backend unavailable" (`STU15-GAP-10`) |
| Airplane mode after viewing schedule online | **Offline** | Shows cached schedule with *"Offline — last synced…"* banner; if plan was deleted (`null`), stale cache is cleared (`STU15-GAP-10`) |
| Backend restart after progress save | **Persistence** | Day status, topic hours, notes, completion %, and streak reload identically from Firestore |
| Phone 360×800 & tablet 1024×768 | **Responsive / a11y** | No overflow; week strip tap scrolls to day; progress ring & chips announced correctly |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU15-GAP-01 (P1 — Partial progress crashes with `500`):**
   - **Evidence:** `DayStatus` (`schedule_models.py:58-62`) defines `COMPLETED`, `PARTIAL`, `SKIPPED` only, but `progress_tracker.py:334` and `469` assign `DayStatus.IN_PROGRESS`. Any `0 < completion_percentage < 100` raises `AttributeError` → `ProgressTrackerError` → `500`.
   - **Impact:** Students cannot save partial study days (a core workflow), and Flutter's slider makes this easy to hit.
2. **STU15-GAP-02 (P1 — Cross-student `analytics_id` not ownership-checked):**
   - **Evidence:** `schedule_service.py:521` calls `fetch_analytics_from_firestore(request.analytics_id)` (`lines 127-176`), which fetches by document ID from `analytics_reports` / `analytics` without comparing `analytics_data["student_id"]` to `request.student_id`.
   - **Impact:** A caller who knows another student's `analytics_id` (predictable format `analytics_{testId}_{studentId}_{epoch}`) can generate a plan exposing that student's topic scores/weaknesses.
3. **STU15-GAP-03 (P1 — Unrestricted `PUT` mass assignment & missing `paused` status):**
   - **Evidence:** `schedule_service.py:1054` applies `schedule_data.update(updates)` with no allowlist, despite `schedule_router.py:612-615` documenting restrictions on `exam_date`, `exam_type`, and completed days. `ScheduleStatus` (`schedule_models.py:51-55`) omits `paused`, causing `ValidationError` → wrapped `ScheduleServiceError` → `500`.
   - **Impact:** Clients can reassign schedule ownership (`student_id`), wipe `days` progress, or corrupt `schedule_id`; pausing a plan always fails.
4. **STU15-GAP-04 (P1 — Future-only `exam_date` validator on `Schedule` breaks past plans):**
   - **Evidence:** `schedule_models.py:551-559` rejects `exam_date <= date.today()` on the `Schedule` model itself. `get_schedule` (`schedule_service.py:895`) turns this into `500`; `get_student_schedules` (`lines 965-981`) catches and silently drops expired plans from history.
   - **Impact:** On exam day and afterward, students/parents lose access to the plan and its progress history.
5. **STU15-GAP-05 (P1 — Silent deterministic fallback contradicts GAP-038 policy):**
   - **Evidence:** `schedule_service.py:668-694` and `adaptive_scheduler.py:486-506` catch invalid API key, `400`, `quota`, and parsing errors and silently call `_build_deterministic_schedule`, returning `201`/`200` with no fallback indicator — directly contradicting the GAP-038 comment (`lines 395-406`, *"never a silent synthesized schedule"*). `_build_deterministic_schedule` also passes nonexistent fields (`DailyTopic.difficulty`, `ScheduleDay.day_type/daily_goal/milestone`, `Schedule.created_at/updated_at`) which Pydantic silently discards.
   - **Impact:** Users receive template plans believing Gemini generated them; fallback days lose `day_type`/`daily_goal`/`subjects`.
6. **STU15-GAP-06 (P1 — Adaptive reschedule triggers are dead code):**
   - **Evidence:** `_check_reschedule_trigger` (`progress_tracker.py:1054-1080`) passes only `days_completed` and `time_spent` to `detect_reschedule_triggers`, leaving `missed_days=[]`, `current_day=1`, `topic_overruns=[]`, `practice_test_scores={}`, and only logs any result.
   - **Impact:** None of the four documented triggers (missed 2+ days, >50% overrun, ≥3 days behind, <50% test accuracy) ever reach the user.
7. **STU15-GAP-07 (P1 — Blocking event-loop retries & uncapped regeneration window):**
   - **Evidence:** `schedule_router.py:267, 560` are `async def` handlers calling synchronous Gemini + `time.sleep` retry loops directly on the event loop; Flutter times out at 60s (`schedule_remote_data_source.dart:76, 153`). `adaptive_scheduler.py:456` sets `total_days = available_days` without the 14-day cap.
   - **Impact:** A slow Gemini request stalls all concurrent API traffic; regenerating >14 days before an exam risks output-token truncation and `500`.
8. **STU15-GAP-08 (P2 — Progress %, streak & today's-tasks calculation defects):**
   - **Evidence:** `calculate_completion_percentage` (`progress_tracker.py:700-729`) aggregates by topic name only and counts unchecked topics' `time_spent`; `calculate_study_streak` (`lines 940-949`) resets to `0` if today has no entry yet; `update_date` is client-controlled (`schedule_models.py:633`); `get_today_tasks` returns `[]` outside the 14-day window and hardcodes `difficulty="medium"` (`line 648`).
   - **Impact:** Inflated completion % on recurring topics, disappearing morning streaks, spoofable streak dates, and empty today banner after day 14.
9. **STU15-GAP-09 (P2 — Flutter `DayCompletionSheet` desync & stale schedule on pop):**
   - **Evidence:** `day_completion_sheet.dart:44-49` initializes `_completionPercentage = 100.0` and all topics checked; status chips (`lines 312-320`) and slider (`lines 263-267`) don't sync `_status`; unchecked topics still send `time_spent` (`lines 92-97`). `day_detail_page.dart:114-127` updates only local `_day` without invalidating `activeScheduleProvider` / `progressSummaryProvider`.
   - **Impact:** Contradictory progress payloads, accidental `500`s, and stale progress bars after saving.
10. **STU15-GAP-10 (P2 — Flutter role loss on refresh, write-only cache, Parent-only history & misleading `404`):**
    - **Evidence:** `app_router.dart:560` defaults `isParent` to `false` when `extra` is absent; `schedule_repository_impl.dart:202-226` writes `last_schedule_$studentId` but never reads it on error or clears it on `null`; `getStudentHistory` forces `Role.parent` (`line 234`); `schedule_generate_controller.dart:247-252` maps `404` to `isBackendUnavailable = true`.
    - **Impact:** Parents see a broken `Mark Day Complete` button after refresh; offline cache never helps; missing analytics looks like a server outage.
11. **STU15-GAP-11 (P3 — DTO drops, ignored `?scheduleId=`, dead week-strip selection & missing Gemini metadata):**
    - **Evidence:** `schedule_dtos.dart` omits `start_date`, `completion_percentage`, `ScheduleDay.status`, `DailyTopic.time_spent`/`completion_notes`; `child_schedule_page.dart:44, 197-201` ignores `widget.scheduleId` and doesn't scroll on week-strip tap; `gemini_scheduler_service.py:456-471` leaves `start_date=None`, `priority_topics=[]`, `buffer_days=[]`; `schedule_router.py:887-890, 957-960` runs tracker work before `verify_schedule_access`.
    - **Impact:** Saved topic hours/notes invisible in UI; deep links to historical schedules show the active plan instead; minor wasted work on unauthorized calls.

### Recommendations (Not Confirmed Bugs)
- Clearly brand the plan as a **"14-Day Rolling Study Plan"** in both portals and offer a one-tap *"Plan Next 14 Days"* action when day 14 completes, rather than implying the initial response covers the entire exam horizon.
- For production scale, move schedule generation to an asynchronous job (`202 Accepted` + polling/FCM notification) once plans exceed a few seconds, keeping the current synchronous contract only with `run_in_threadpool` and tight retry budgets.
- Enforce Premium/free plan policy for schedule generation explicitly on the backend if monetization requires it — currently `/api/schedule/generate` has no entitlement check for either role.
