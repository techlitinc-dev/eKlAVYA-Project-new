# Parent Module — Study Progress (Syllabus Mastery, Topic Drill-Down & Plan Execution)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Study Progress (Syllabus Micro-Topic Mastery, Concept Walls, Chapter/Subject Rollups & Study-Plan Execution) |
| **Persona** | Parent (read-only view of linked child's syllabus mastery & study-plan progress); Student (drives progress via Hermes quizzes, schedule check-ins & tests) |
| **Module ID** | `PAR-10` |
| **Priority** | **P1** (**Three conflicting "progress" metrics — Web/Flutter `0.0%` schedule progress masks real syllabus mastery** `PAR10-GAP-01`; **syllabus mastery only advances via Hermes quizzes — tests & schedule check-ins never update `micro_states`** `PAR10-GAP-02`; **no Parent topic/chapter drill-down & shared Flutter `MentorRemoteDataSource` omits `child_id` (multi-child mis-scope)** `PAR10-GAP-03`; **Dashboard `upcoming_tasks` slices `days[:5]` before filtering past days → empty after day 5** `PAR10-GAP-05`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md`), `PAR-05` (`05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` — exam scope & weightages, `PAR05-GAP-08` missing unified Academic Overview), `PAR-08` (`PAR08-GAP-01`), `PAR-09` (`PAR09-GAP-07` `\|\| 126` & broken Web `subject_breakdown`), `PAR-12` (`12_PARENT_STUDY_SCHEDULE.md` — schedule generation & day detail), `PAR-06` (`06_PARENT_PERFORMANCE_ANALYTICS.md` — test accuracy), `STU-15` (schedule engine & `DayStatus.IN_PROGRESS` `500`), `STU-16` (`16_STUDENT_HERMES_AI.md` — `STU16-GAP-01` no quiz retake, `STU16-GAP-03` SHA1 quiz sampling mismatch, `STU16-GAP-08` N+1 reads) |
| **Current implementation status** | **Backend:** `MicroTopicService` maintains per-child `micro_states` (`UNTOUCHED → LEARNING → MASTERED`, Concept Wall after 3 consecutive fails) and exposes `GET /api/hermes/topics` & `GET /api/hermes/progress` to **linked Parents** (`resolve_child_access`), but **mastery only updates on Hermes quiz attempts** (`PAR10-GAP-02`), **`weightage` is dropped from responses**, **locked topics are returned as names only**, **N+1 Firestore reads per call** (`PAR10-GAP-07`), and **no chapter/subject mastery rollup exists**. `ParentDashboardService` mixes schedule `completion_percentage` with `days[:5]` upcoming-task slicing & broken drift formula (`PAR10-GAP-05`) · **Web:** `ParentPortal.tsx` shows `childDashboard?.overall_progress ?? parentOverview?.completion_pct` (**`0.0` schedule masks mastery**, `PAR10-GAP-01`), `counts.MASTERED || 126` Nodes, Concept Wall banner (links to wrong page), and broken `subject_breakdown` card; **never calls `/api/hermes/topics` or `/api/hermes/progress`** · **Flutter:** Dashboard shows `state.overallProgress` labeled "Progress" (**schedule % only**), `lockedTopics.first` text in read-only `_AttentionFlagCard`, and **no topic/chapter mastery screen**; shared `MentorRemoteDataSource.getTopics/getProgress` **omits `child_id`** (`PAR10-GAP-03`) |
| **Source files analysed** | `Backend/routers/{hermes_router,parent_dashboard_router,schedule_router}.py`, `Backend/services/{micro_topic_service,hermes_insights_service,parent_dashboard_service,progress_tracker,hermes_summary_service}.py`, `Backend/models/{hermes_models,parent_models,schedule_models}.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/pages/student/StudentMentor.tsx`, `Android_App/lib/features/parent/{data/datasources/parent_monitoring_remote_data_source.dart,presentation/controllers/parent_dashboard_controller.dart,presentation/pages/{parent_dashboard_page,weekly_report_page}.dart}`, `Android_App/lib/features/mentor/data/{datasources/mentor_remote_data_source.dart,dtos/mentor_dtos.dart}`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Help parents understand **what their child has actually learned** — not just how many hours they sat at a desk:
  1. **Syllabus coverage & mastery:** How many micro-topics are `MASTERED`, `LEARNING`, or `UNTOUCHED` within the child's target exam scope (JEE Main / JEE Advanced / NEET / MHT-CET), broken down by **subject → chapter → topic**.
  2. **Learning blockers (Concept Walls):** Which specific foundational topics are blocking progress, why they are locked, and what revision is needed.
  3. **Plan execution vs. mastery:** Whether completed study-plan hours are translating into genuine topic mastery and diagnostic improvement — with each metric **clearly labeled** rather than conflated into one ambiguous "Progress %".
- **Who uses it:** Authenticated parents with linked children (read-only; Free and Premium — viewing syllabus/topic progress is **not** Premium-gated).
- **Expected outcome:**
  - Parents see three clearly separated, accurate indicators: **Syllabus Mastery %**, **Study Plan Completion %**, and **Latest Test Score %**.
  - Parents can drill down into any subject/chapter/topic to see its state, exam weightage, consecutive quiz passes, and Concept Wall status.
  - Multi-child parents always see the **selected child's** progress (never the first linked child's data by accident).

---

## C. Existing Application Analysis

### C.1 Three Different "Progress" Numbers (`PAR10-GAP-01`)

| Metric | Source field | How it is computed | What it actually measures | Where shown today |
|---|---|---|---|---|
| **Syllabus Mastery %** | `HermesProgress.completion_pct` / `ParentOverview.completion_pct` (`micro_topic_service.py:254`) | `round(MASTERED_count / total_in_scope * 100, 2)` | % of in-scope syllabus micro-topics marked `MASTERED` via Hermes quizzes | Web Overview (`parentOverview?.completion_pct`, **only if `overall_progress` is null** — which it never is!), Web AI Weekly (`:1746`) |
| **Study Plan Completion %** | `ChildDashboard.overall_progress` (`parent_dashboard_service.py:121`) = `schedules/{id}.completion_percentage` | `ProgressTracker.calculate_completion_percentage` (`progress_tracker.py:673-745`): hour-weighted `sum(min(actual_time_on_topic_name, est_hours)) / total_est_hours * 100` | % of estimated study-plan hours logged as spent | Web Overview "Overall Progress" (`:1373`), Flutter Dashboard "Progress" (`parent_dashboard_page.dart:276-279`) |
| **Diagnostic / Test Score %** | `AnalyticsReport.overview.percentage` / `ChildDashboard.recent_test_score` | Graded test score / max marks × 100 | Assessment performance on a specific attempt | Web Recent Test Score, `ParentResultsPage` (`PAR-06`) |

- **Confirmed masking bug (`PAR10-GAP-01`):**
  - Web `ParentPortal.tsx:1373` renders `{Number(childDashboard?.overall_progress ?? parentOverview?.completion_pct ?? 0).toFixed(1)}%`.
  - `ChildDashboard.overall_progress` defaults to **`0.0`** when no active schedule exists (`parent_dashboard_service.py:118`), which is **non-null**, so `?? parentOverview?.completion_pct` **never executes**. A child with **42% syllabus mastery** and no schedule sees **"Overall Progress: 0.0%"** on Web and **"Progress: 0.0%"** on Flutter.

### C.2 Syllabus Mastery State Machine (`micro_topic_service.py`)

- **Scope resolution (`:182-200`):**
  - `get_exam_scope(child_id)` reads `exam_selections/{child_id}.exam_types` or `.exam_type` (defaults to `["JEE_MAIN"]` if absent).
  - `get_in_scope_topics(child_id)` queries `micro_topics.where("exam_codes", "array_contains", exam)` for up to 10 exams.
  - `micro_topics` are seeded from `Backend/data/syllabus/*.json` via `POST /api/hermes/admin/seed-topics`; each doc has `micro_topic_id` (`"mt_" + sha1(subject|name)[:12]`), `name`, `subject`, `chapter`, `topic`, `exam_codes[]`, and **`weightage`** (`:130-139`).
- **State transitions (`compute_transition`, `:64-103`):**
  - Pass = `score_pct >= MASTERY_THRESHOLD` (env `HERMES_MASTERY_THRESHOLD`, default **`70`**).
  - Pass → `consecutive_passes += 1`, `consecutive_failures = 0`; **`2` consecutive passes** → `MASTERED` (1 pass → `LEARNING`).
  - Fail → `consecutive_failures += 1`, `consecutive_passes = 0`, state becomes `LEARNING` (**unless already `MASTERED`**); **`3` consecutive failures** → `wall_locked = True` (`concept_wall_locked`).
  - While any topic is `wall_locked`, `record_quiz_attempt` (`:288-308`) rejects attempts on other topics with **`409 Conflict`** until the locked topic is passed in `revision_mode`.
- **Confirmed defects:**
  1. **Only Hermes quizzes advance mastery (`PAR10-GAP-02` — P1):** `record_quiz_attempt` is the **only** writer to `micro_states/{child_id}/topics/{id}`. Completing study-schedule days, taking diagnostic/CBT tests, or solving PYQs **never updates `micro_states`**. Worse, `STU16-GAP-03` (SHA1 `mt_*` IDs never match question metadata → random global quiz questions) and `STU16-GAP-01` (no retake button after grading) undermine even the quiz path.
  2. **`MASTERED` + `wall_locked` contradiction (`PAR10-GAP-04` — P2):** On a failed quiz for an already-`MASTERED` topic, `compute_transition` (`:97-101`) keeps `new_state = "MASTERED"` (does not demote) **but still sets `wall_locked = True`** after 3 fails. The topic is then counted in `counts.MASTERED` **and** listed in `locked_topics` simultaneously.
  3. **`weightage` dropped & rules invisible (`PAR10-GAP-04`):** `MicroTopicItem` (`:224-233`) omits `weightage`, `consecutive_passes`, `consecutive_failures`, and `updated_at`, even though `micro_states` stores them (`:334-340`). Neither Web nor Flutter explains the "2 consecutive ≥70% passes" or "3 fails = Concept Wall" rules to parents.
  4. **Locked topics lack IDs (`PAR10-GAP-03`):** `get_progress` (`:245-246`) appends `t.get("name")` (display string) to `locked_topics`, so a parent client cannot navigate to the locked topic's ID or revision plan.

### C.3 Missing Parent Topic/Chapter Drill-Down & Multi-Child Scoping Hazard (`PAR10-GAP-03`)

- **Backend already permits Parents:**
  - `GET /api/hermes/topics?child_id=` (`hermes_router.py:301-312`) → `List[MicroTopicItem]`
  - `GET /api/hermes/progress?child_id=` (`hermes_router.py:315-326`) → `HermesProgress`
  - Both use `resolve_child_access(current_user, child_id)` with **no** `_require_student_role`, so linked Parents get `200`.
- **Neither Parent UI uses them:**
  - Web `ParentPortal.tsx` never calls `/api/hermes/topics` or `/api/hermes/progress`.
  - Flutter `features/parent/` never calls them; the only existing client is `features/mentor/data/datasources/mentor_remote_data_source.dart:46-72`:
    ```dart
    Future<List<MentorTopicDto>> getTopics({String? exam}) // sends ?exam= (ignored by backend!)
    Future<MentorProgressDto> getProgress()               // sends NO child_id!
    ```
  - **Multi-child hazard:** If a Parent reuses `MentorRemoteDataSource` without adding `child_id`, `resolve_child_access(parent, None)` calls `default_student_scope`, which returns **`sorted(linked_child_ids)[0]`** (`testing_auth.py:162-171`) — silently showing **Child #1's progress while Parent is viewing Child #2**!
- **No subject/chapter rollup:** `HermesProgress` returns only global `counts` (`UNTOUCHED`, `LEARNING`, `MASTERED`). Web's "Weekly Subject-Wise Mastery Breakdown" (`ParentPortal.tsx:1513-1535`) reads `parentWeekly.subject_breakdown`, which is broken (`PAR09-GAP-07`) and sourced from dead `progress` (`PAR08-GAP-01`), **not** from `micro_states`.

### C.4 Study-Plan Execution Defects (`PAR10-GAP-05`, `PAR10-GAP-06`)

1. **`upcoming_tasks` always empty after schedule day 5 (`PAR10-GAP-05` — P1):**
   - `ParentDashboardService.get_child_dashboard` (`parent_dashboard_service.py:147-160`):
     ```python
     for day in schedule_data["days"][:5]:  # slices FIRST 5 days of schedule!
         day_date = day.get("schedule_date") ...
         if day_date >= today:
             ...
     ```
   - Once a schedule is more than 5 days old, `days[:5]` are all in the past → **`upcoming_tasks` is always `[]`**, and Web shows *"No upcoming tasks scheduled for today. Child study plan updates at midnight IST."* (`ParentPortal.tsx:1445`) even when days 6–90 have tasks. It must filter `day_date >= today` **before** taking the first 5 upcoming days.
2. **Broken schedule drift (`schedule_status`) & past-exam crash (`PAR10-GAP-05`):**
   - `expected_progress = (1 - (days_until_exam / schedule_data.get("total_days", 1))) * 100` (`:128`):
     - If `days_until_exam > total_days` (e.g. exam in 200 days, 30-day schedule), `expected_progress` is **negative** → `overall_progress (0) > expected_progress + 10` → status is **`"ahead"`** with 0% done!
     - If exam date has passed (`days_until_exam < 0`), `ChildDashboard.days_until_exam` (`Field(..., ge=0)`, `parent_models.py:26`) raises a **Pydantic `ValidationError` → `500`**.
3. **`calculate_completion_percentage` name collisions & zero-hour completions (`PAR10-GAP-06` — P2):**
   - `ProgressTracker.calculate_completion_percentage` (`progress_tracker.py:701-733`) keys `completed_topics_map` **by `topic_name` string alone**. If "Kinematics" appears on Day 2 (2h) and Day 12 (2h revision), logging 2h on Day 2 adds `min(2, 2) = 2` to **both** Day 2 and Day 12 → double-counts completion!
   - If a student marks a topic complete with `time_spent: 0` (`completion_percentage: 100`), `min(0, est_hours) = 0` → **0% plan progress** despite 100% day completion.

### C.5 N+1 Firestore Read Amplification (`PAR10-GAP-07`)

- `MicroTopicService.get_progress` (`:237-256`) and `list_topics` (`:219-235`) call `get_student_state` (**1 Firestore `get()` per micro-topic**, `:202-217`) sequentially for every in-scope topic (~126+ docs).
- Web `loadParentData` (`ParentPortal.tsx:335-350`) fires in parallel:
  - `/api/hermes/parent/overview` → `get_progress` (**N+1 reads**)
  - `/api/hermes/parent/weekly` → `get_progress` (**N+1 reads**, if Premium)
  - `/api/hermes/summary/{child_id}` → `generate` → `get_progress` (**N+1 reads**, if not yet cached)
  - `/api/parent/dashboard/{child_id}`
- **Impact:** ~**380+ sequential Firestore document reads** per Web Reports/Dashboard load, causing slow mobile loads and unnecessary Firestore billing (cross-ref `STU16-GAP-08`). A single `micro_states/{child_id}/topics` collection `.stream()` + in-memory join would reduce this to **2 queries**.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Syllabus Mastery Summary | `MASTERED` / `LEARNING` / `UNTOUCHED` counts & mastery % for target exam | View Study Progress / Dashboard | Accurate mastery %, clearly labeled separately from schedule % and test scores | **Broken display & updates (P1)** | `GET /api/hermes/progress?child_id=`, `/api/hermes/parent/overview` | Student self / linked Parent (Free) | `0.0%` schedule masks mastery (`PAR10-GAP-01`); only Hermes quizzes update mastery (`PAR10-GAP-02`) |
| Subject & Chapter Mastery Breakdown | Per-subject and per-chapter mastered/learning/untouched counts & progress bars | Tap a subject → expand chapters | Real rollups from `micro_topics` + `micro_states` weighted by exam scope | **Not implemented (P1)** | Client rollup of `GET /api/hermes/topics?child_id=` (or proposed `/progress/by-chapter`) | Student self / linked Parent | Neither Web nor Flutter Parent calls `/topics`; Web card reads broken `subject_breakdown` (`PAR10-GAP-03`, `PAR09-GAP-07`) |
| Micro-Topic Detail & Drill-Down | Inspect a topic's state, weightage, consecutive passes/fails & Concept Wall status | Tap topic row | Topic detail with real `micro_topic_id`, `weightage`, quiz history & revision guidance | **Not implemented for Parent (P1)** | `GET /api/hermes/topics?child_id=` (needs `weightage`, `consecutive_passes`, `consecutive_failures`, `updated_at`) | Student self / linked Parent | Fields dropped by DTO; shared Flutter `MentorRemoteDataSource` omits `child_id` (`PAR10-GAP-03/04`) |
| Concept Wall Visibility & Navigation | Show locked foundational topics & why they block other quizzes | View Concept Wall card/banner → tap topic | Shows all locked topics with IDs and deep-links to revision guidance | **Partially implemented (P1)** | `GET /api/hermes/progress`, `GET /api/hermes/topics` | Student self / linked Parent | `locked_topics` returns names only; Web CTA routes to `/parent/results`; Flutter shows only `lockedTopics.first` with no tap (`PAR10-GAP-03`, `PAR09-GAP-04`) |
| Study Plan Completion & Upcoming Tasks | Plan hour-weighted completion %, on-track status & next 5 tasks | View Dashboard / Study Schedule | Correct upcoming tasks (days ≥ today), honest ahead/behind status | **Broken (P1)** | `GET /api/parent/dashboard/{child_id}`, `/api/schedule/student/{id}` | Student self / linked Parent | `days[:5]` slices past days (`PAR10-GAP-05`); negative/huge drift (`PAR10-GAP-05`); topic-name double count (`PAR10-GAP-06`); partial check-in `500` (`STU15`) |
| Mastery Rules Explanation | Explain how topics become mastered & walls cleared | Tap info icon on Mastery card | Clear plain-language explanation (2 consecutive ≥70% passes; 3 fails → wall) | **Not implemented (P3)** | None (static UI copy aligned with `MicroTopicService`) | All | Parents cannot interpret `LEARNING` vs `MASTERED` (`PAR10-GAP-04`) |

---

## E. Screen-by-Screen Documentation

### E.1 Proposed `ChildStudyProgressPage` (`/parent/progress?child_id={childId}`)
*(Not implemented as a dedicated screen today — specified as the Flutter target for `PAR10-GAP-01`–`04`. Entry points: Parent Dashboard `Progress` / `Syllabus Mastered` tile, Academic Overview → `View Syllabus Progress`.)*

1. **Screen name & purpose:** Read-only syllabus mastery and study-plan execution dashboard for one linked child.
2. **Entry point:** Dashboard `Progress` tile, Dashboard `Syllabus Mastered` tile, Concept Wall banner CTA, Academic Overview (`PAR-05`).
3. **Navigation destinations:**
   - Tap chapter → expand chapter accordion (same screen) → tap micro-topic → `TopicProgressDetailSheet`.
   - Concept Wall CTA → locked topic's `TopicProgressDetailSheet` (with "View in Study Schedule" / "Open AI Briefing").
   - `View Study Schedule` → `/parent/schedule/{childId}` (`PAR-12`).
   - Back → `/parent/dashboard`.
4. **UI layout (Light Lavender Luxury):**
   - **App bar:** `Study Progress` + child name/switcher + refresh action.
   - **Top 3 clearly separated `GlassCard` indicators:**
     1. **`Syllabus Mastery`**: `{completion_pct}%` radial/linear bar + `{MASTERED} of {total_in_scope} micro-topics mastered` + exam scope pill (`JEE_MAIN`).
     2. **`Study Plan Completion`**: `{schedulePct}%` bar + `{hoursLogged} / {plannedHours} hrs` + `On track` / `Behind` / `Ahead` pill (or *"No active study plan"* + `Generate Plan` CTA → `PAR-12`).
     3. **`Latest Diagnostic Score`**: `{recent_test_score}%` + `View Test Analytics` link (`PAR-06`).
   - **Mastery legend & info button:** Explains `UNTOUCHED` (not started), `LEARNING` (attempted, needs 2 consecutive ≥70% passes), `MASTERED` (2 consecutive ≥70% passes), `Concept Wall` (3 consecutive fails — blocks other topic quizzes until cleared) (`PAR10-GAP-04`).
   - **Concept Wall alert card (if `locked_topics` non-empty):** Lists **all** locked topics (not just `.first`), with `Review Topic` button opening `TopicProgressDetailSheet`.
   - **Subject Accordion List:**
     - Subject header: subject name, `{mastered}/{total}` nodes, linear progress bar (`#A78BFA` → `#6D45C6`), high-weightage weak count.
     - Expanded chapters: chapter name + `{mastered}/{total}` pill + mini progress bar.
     - Micro-topic rows: topic name, exam `weightage` badge (`High` / `Medium` / `Low` once backend exposes `weightage`), state `StatusPill` (`Mastered` green / `Learning` amber / `Untouched` neutral / `Wall Locked` rose), chevron.
   - Filter chips: `All`, `Mastered`, `Learning`, `Untouched`, `Concept Walls`, `High Weightage`.
5. **Buttons & actions:** Child switcher, refresh, filter chips, subject/chapter accordions, topic row tap, `View Study Schedule`, `View Test Analytics`.
6. **Forms & validation rules:** Read-only; search/filter text optional (client-side filter on topic/chapter name).
7. **Loading / empty / error / success states:**
   - Initial: skeleton for 3 summary cards + 4 accordion rows (never flash `0 / 126`).
   - Empty syllabus (`total_in_scope == 0`): *"No syllabus topics found for {examScope}. Ask your child to select a target exam."* + `Edit Exam Selection` (`PAR-05`) — **never fall back to `126`**.
   - No study plan: `Study Plan Completion` card shows honest empty state instead of `0.0%` masking mastery.
   - Error (`403`/network): `ErrorState` + Retry; never show another child's cached topics.
   - Success: real counts sum to `total_in_scope`; every row reflects the selected `childId`.
8. **Responsive & accessibility:**
   - Phone: single-column summary cards + accordions; filter chips horizontally scrollable.
   - Tablet (`≥900 dp`): summary cards in 3-column row; two-pane subject list + topic detail on the right.
   - Progress bars expose `Semantics(label: '{subject}: {mastered} of {total} topics mastered, {pct} percent')`; state pills include text labels (not color alone); ≥48 dp row heights.
9. **API calls triggered:**
   - `GET /api/hermes/progress?child_id={childId}` (summary + `exam_scope` + `total_in_scope`).
   - `GET /api/hermes/topics?child_id={childId}` (**must pass `child_id` explicitly** — fix `PAR10-GAP-03`).
   - `GET /api/parent/dashboard/{childId}` (schedule completion, upcoming tasks, latest test score — once `PAR10-GAP-05` is fixed).
10. **Permissions:** Linked Parent JWT (or Student self); backend enforces `resolve_child_access`. Parents **cannot** submit quizzes or mutate `micro_states` (enforce Student-only on quiz mutations, `STU16-GAP-07`).

### E.2 `TopicProgressDetailSheet` (Micro-Topic Drill-Down)
1. **Purpose:** Show one micro-topic's learning state and next steps to the parent.
2. **Entry point:** Tap micro-topic row in `ChildStudyProgressPage` or locked-topic card.
3. **UI layout:**
   - Header: topic name + `subject · chapter` + state pill.
   - Metadata rows: `Exam Weightage` (once exposed), `Consecutive Passes` (`X / 2`), `Consecutive Failures` (`Y / 3`), `Last Updated`.
   - If `concept_wall_locked`: amber/rose callout *"Concept Wall active — {child} must revise this foundational topic with Hermes and pass a follow-up quiz before practicing other topics."*
   - Related actions: `View Related Test Questions` (`PAR-06`), `View Study Schedule` (`PAR-12`).
4. **States & accessibility:** Skeleton while loading topic detail; error with Retry; semantic header; scrollable sheet (`isScrollControlled: true`).

### E.3 Existing Dashboard Progress Tiles — Required Corrections
- **Web (`ParentPortal.tsx:1363-1375`):**
  - Replace `{Number(childDashboard?.overall_progress ?? parentOverview?.completion_pct ?? 0).toFixed(1)}%` with **two explicitly labeled values**: `Syllabus Mastery: {parentOverview?.completion_pct ?? 0}%` and `Plan Completion: {childDashboard?.overall_progress ?? '—'}%` (`PAR10-GAP-01`).
  - Remove `|| 126` fallback (`PAR09-GAP-07`).
- **Flutter (`parent_dashboard_page.dart:273-282`):**
  - Rename ambiguous `Progress` tile to **`Syllabus Mastery`** fed by `MentorProgressDto.completionPct` (scoped with `childId`), and add a separate `Plan` tile or subtitle for `overallProgress`.
  - Make the tile tappable → `context.push('/parent/progress?child_id=${state.childId}')`.

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. All parent reads are strictly scoped to linked children.

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/progress` | Student self / linked Parent / SuperAdmin (`resolve_child_access`) | Query: `child_id?` (**required for multi-child Parent** — omitting resolves first linked child!) | — | `200` → `HermesProgress` | `401`, `403`, `404`, `500` | Study Progress summary, Concept Walls | `ErrorState` + Retry |
| `GET` | `/api/hermes/topics` | Student self / linked Parent / SuperAdmin (`resolve_child_access`) | Query: `child_id?` (**must pass for Parent**; **`exam` query param is NOT supported** — scope comes from `exam_selections`) | — | `200` → `List[MicroTopicItem]` (**currently omits `weightage`, `consecutive_passes`, `consecutive_failures`, `updated_at` — `PAR10-GAP-04`**) | `401`, `403`, `500` | Subject/Chapter rollup & topic list | `ErrorState` + Retry; N+1 backend latency (`PAR10-GAP-07`) |
| `GET` | `/api/hermes/parent/overview` | **Parent role only** + linked child | Query: `child_id?` | — | `200` → `ParentOverview` (`completion_pct`, `counts`, `locked_topics` as **names only**) | `401`, `403`, `500` | Dashboard mastery counts & flags | Non-fatal card error |
| `GET` | `/api/parent/dashboard/{child_id}` | Student self / linked Parent | Path: `child_id*` | — | `200` → `ChildDashboard` (`overall_progress` = schedule %, `upcoming_tasks` **empty after day 5** `PAR10-GAP-05`) | `401`, `403`, `404`, `500` (past exam `ge=0`) | Dashboard plan %, upcoming tasks | Error state + Retry |
| `GET` | `/api/schedule/student/{student_id}` | Student self / linked Parent | Path: `student_id*` | — | `200` → active `Schedule` summary / detail (`PAR-12`) | `401`, `403`, `404` | Study Plan drill-down | See `PAR-12` |
| `POST` | `/api/hermes/quiz/issue` & `/api/hermes/quiz/submit` | Shared in router (**mutates `micro_states`** — should be Student-only, `STU16-GAP-07`) | Body `micro_topic_id`, `attempt_id`, `answers` | — | `200` → quiz result & state transition | `400`, `401`, `403`, `404`, `409` (Concept Wall) | **Student only — Parent UI never calls** | `STU16-GAP-01/03/04` apply |

### Actual JSON Schemas

**`GET /api/hermes/progress?child_id=child_abc123` → `200` (`HermesProgress`, `hermes_models.py:144-150`):**
```json
{
  "child_id": "child_abc123",
  "exam_scope": ["JEE_MAIN"],
  "total_in_scope": 126,
  "counts": {
    "UNTOUCHED": 96,
    "LEARNING": 15,
    "MASTERED": 15
  },
  "completion_pct": 11.9,
  "locked_topics": ["Rotational Motion"]
}
```
*(`locked_topics` contains display names, not `micro_topic_id`s — `PAR10-GAP-03`. A topic in `locked_topics` may simultaneously be counted under `MASTERED` — `PAR10-GAP-04`.)*

**`GET /api/hermes/topics?child_id=child_abc123` → `200` (`MicroTopicItem`, `hermes_models.py:133-141`):**
```json
[
  {
    "micro_topic_id": "mt_4f8c2a91e0b3",
    "name": "Moment of Inertia of Rigid Bodies",
    "subject": "Physics",
    "chapter": "Rotational Motion",
    "topic": "Moment of Inertia",
    "exam_codes": ["JEE_MAIN", "JEE_ADVANCED", "NEET"],
    "state": "LEARNING",
    "concept_wall_locked": false
  }
]
```
*(`weightage` exists in Firestore `micro_topics` (`micro_topic_service.py:138`) and `consecutive_passes` / `consecutive_failures` / `updated_at` exist in `micro_states` (`:334-340`), but the API response model drops all four.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client access; FastAPI Admin SDK performs all reads/writes.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `micro_topics` | `mt_{sha1(subject\|name)[:12]}` | `micro_topic_id`, `name`, `subject`, `chapter`, `topic`, `exam_codes[]`, `weightage` (num) | Seeded from `Backend/data/syllabus/*.json` (`POST /api/hermes/admin/seed-topics`); queried `.where("exam_codes", "array_contains", exam)` | Shared catalog across all students; **`weightage` dropped from `MicroTopicItem` (`PAR10-GAP-04`)** |
| `micro_states/{child_id}/topics` | `{micro_topic_id}` | `state` (`UNTOUCHED\|LEARNING\|MASTERED`), `consecutive_passes` (int), `consecutive_failures` (int), `wall_locked` (bool), `updated_at` (ISO str) | **Written ONLY by `MicroTopicService.record_quiz_attempt`** (`:334-340`); read via per-doc `.get()` in `get_progress` / `list_topics` | **N+1 reads (`PAR10-GAP-07`)**; tests/schedule check-ins never write here (`PAR10-GAP-02`); `MASTERED` + `wall_locked` possible (`PAR10-GAP-04`); no `mastered_at` timestamp for weekly rollups (`PAR08-GAP-01`) |
| `exam_selections` | `{child_id}` | `exam_type` (str) or `exam_types` (list), `subject_preferences`, `exam_date` | Read by `get_exam_scope` | Missing doc silently defaults scope to `["JEE_MAIN"]` — NEET/MHT-CET students without `exam_selections` see wrong syllabus! |
| `hermes_meta` | `micro_topics_seed` | `count` (int), `exams[]`, `seeded_at` | Read/written by `seed_micro_topics` | If never seeded in an environment, `total_in_scope = 0` |
| `schedules` | `{schedule_id}` | `student_id`, `status`, `total_days`, `exam_date`, `completion_percentage` (float), `days[]{schedule_date, status, completed, completion_percentage, topics[]{topic, subject, estimated_hours, time_spent}}` | Read by `ParentDashboardService`; updated by `ProgressTracker` | `upcoming_tasks` slices `days[:5]` before date filter (`PAR10-GAP-05`); `completion_percentage` double-counts repeated topic names (`PAR10-GAP-06`) |
| `schedules/{schedule_id}/progress` | `{day_number}` | `topics_completed[{topic, time_spent, completion_percentage, notes}]`, `total_time_spent`, `update_date` | Written by `POST /api/schedule/progress/update` | Partial updates `500` on `DayStatus.IN_PROGRESS` (`STU15`); joined to schedule topics by name only (`PAR10-GAP-06`) |

- **Local device state (Flutter):** `MentorProgressDto` / `MentorTopicDto` providers in `features/mentor/presentation/providers/mentor_providers.dart` are not parameterized by `childId`; Parent feature currently holds no topic/mastery state.

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR10-GAP-01`–`07`):**
  1. **Separate progress metrics in API (`PAR10-GAP-01`):** Make `ChildDashboard.overall_progress` `Optional[float] = None` when no active schedule exists, and add explicit `syllabus_mastery_pct` (or have clients fetch `/api/hermes/progress`) so schedule completion and syllabus mastery are never conflated.
  2. **Connect real learning to mastery (`PAR10-GAP-02`, coordinated with `STU-15` / `STU-16`):**
     - Fix `STU16-GAP-03` (topic-aware quiz sampling) and `STU16-GAP-01` (quiz retake) so Hermes mastery quizzes actually test the selected micro-topic.
     - Define explicit, documented rules for how diagnostic/CBT topic accuracy and schedule topic completion feed `micro_states` (e.g., diagnostic topic accuracy ≥80% counts as one pass toward mastery, or record `evidence_sources` on `micro_states` rather than silently inflating `MASTERED`). **Do not** auto-mark topics `MASTERED` merely because a schedule day was checked off.
  3. **Fix state-machine & DTO gaps (`PAR10-GAP-03`, `PAR10-GAP-04`):**
     - In `compute_transition`, prevent a `MASTERED` topic from becoming `wall_locked` (or demote `MASTERED → LEARNING` on failure — pick one consistent rule and document it).
     - Add `weightage`, `consecutive_passes`, `consecutive_failures`, `updated_at` to `MicroTopicItem`.
     - Return structured `locked_topic_details: [{ micro_topic_id, name, subject, chapter }]` alongside (or instead of) name-only `locked_topics`.
     - Add optional server-side rollup `GET /api/hermes/progress?child_id=&group_by=subject,chapter` (or compute client-side from `/topics` once N+1 is fixed).
  4. **Fix Dashboard tasks & schedule math (`PAR10-GAP-05`, `PAR10-GAP-06`):**
     - In `ParentDashboardService.get_child_dashboard`, filter `schedule_data["days"]` by `day_date >= today` **before** slicing `[:5]`.
     - Compute `expected_progress` from **elapsed schedule days / total_days** (not `1 - days_until_exam / total_days`), clamp to `0..100`, and allow `days_until_exam` to be `0` (or nullable) instead of crashing on past exam dates.
     - Key `calculate_completion_percentage` by `(day_number, topic_index)` instead of `topic_name`, and count explicitly completed topics (`completion_percentage >= 100`) even when `time_spent == 0`.
  5. **Eliminate N+1 reads (`PAR10-GAP-07`, fixes `STU16-GAP-08`):** In `MicroTopicService`, fetch `micro_states/{child_id}/topics` once via `.stream()` into a dict keyed by doc ID, then join in memory with `get_in_scope_topics(child_id)`. This reduces ~127 reads to 2 queries per call.
- **Flutter DTOs, data sources & state (`PAR10-GAP-03`, `PAR10-GAP-04`):**
  - Add `childId` parameter to `MentorRemoteDataSource.getTopics({String? childId})` and `getProgress({String? childId})` (and remove or stop sending unsupported `?exam=`), **or** add `getTopics(childId)` / `getProgress(childId)` to `ParentMonitoringRemoteDataSource` so Parent feature never depends on student-scoped defaults.
  - Extend `MentorTopicDto` / `MentorProgressDto` with `weightage`, `consecutivePasses`, `consecutiveFailures`, `updatedAt`, and structured `lockedTopicDetails`.
  - Create `studyProgressControllerProvider = StateNotifierProvider.autoDispose.family(..., String childId)` holding `{ progress, topics, scheduleSummary, selectedSubject, stateFilter }`; group topics into `Subject → Chapter → List<MicroTopicItem>` in a pure selector for easy unit testing.
- **Flutter UI & routing (`PAR10-GAP-01`–`05`):**
  - Build `ChildStudyProgressPage` (`/parent/progress?child_id={childId}`) and `TopicProgressDetailSheet` per §E.1–E.2; register route in `routes.dart` / `app_router.dart`.
  - Update Dashboard `Progress` tile to show `Syllabus Mastery` + `Plan Completion` distinctly and navigate to `/parent/progress`.
  - Ensure switching children invalidates the `childId` family provider so Child A's topics never render for Child B.
- **Web parity (`PAR10-GAP-01`–`05`):** Update `ParentPortal.tsx` Overview to show separately labeled `Syllabus Mastery` and `Plan Completion`, replace the broken `subject_breakdown` card with real `/api/hermes/topics` subject/chapter rollups, and link Concept Wall banners to the study-progress drill-down.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend read performance (P1):** Batch-fetch `micro_states/{child_id}/topics` in `get_progress` & `list_topics` instead of per-topic `.get()` (`PAR10-GAP-07`, `STU16-GAP-08`) | 2 Firestore queries instead of ~127 per call; faster Web & Flutter loads | `STU-16` |
| 2 | **Backend mastery correctness (P1/P2):** Fix `MASTERED` + `wall_locked` contradiction (`PAR10-GAP-04`); expose `weightage`, pass/fail counts & structured locked-topic IDs; coordinate diagnostic/schedule evidence rules (`PAR10-GAP-02`, `STU16-GAP-01/03`) | Consistent topic states and actionable locked-topic payloads | Step 1, `STU-16` |
| 3 | **Backend schedule & dashboard math (P1/P2):** Filter upcoming days before `[:5]`; fix `expected_progress` & past-exam `500`; key completion by `(day, topic)` (`PAR10-GAP-01`, `PAR10-GAP-05`, `PAR10-GAP-06`); add `DayStatus.IN_PROGRESS` (`STU15`) | Real upcoming tasks after day 5, honest on-track status, accurate plan % | Step 1, `STU-15` |
| 4 | **Flutter DTOs & data layer:** Add `childId` to topic/progress calls (or Parent data source); extend DTOs; add `StudyProgressController` with subject/chapter grouping selector (`PAR10-GAP-03/04`) | Multi-child-safe, typed progress state | Steps 1–2 |
| 5 | **Flutter Study Progress UI:** Build `ChildStudyProgressPage` + `TopicProgressDetailSheet` with 3 distinct summary cards, Concept Wall card, subject/chapter accordions & filters; wire `/parent/progress` route (`PAR10-GAP-01`–`04`) | Full parent syllabus & plan drill-down on Android/iOS | Step 4 |
| 6 | **Flutter Dashboard integration:** Replace ambiguous `Progress` tile with `Syllabus Mastery` + `Plan` indicators linking to `/parent/progress`; deep-link Concept Wall banner to locked topic (`PAR10-GAP-01`, `PAR09-GAP-04`) | Consistent Dashboard → drill-down navigation | Step 5 |
| 7 | **Web parity & theme:** Separate Syllabus Mastery vs Plan Completion; remove `\|\| 126`; render real subject/chapter rollups from `/api/hermes/topics`; fix Concept Wall CTA; apply Light Lavender theme (`PAR10-GAP-01`–`05`) | Web & Flutter show identical, honest study progress | Steps 1–3, Phase 5 theme |
| 8 | **Execute full test matrix (§J)** on isolated multi-child parent accounts + separate test Firestore project | All §J criteria pass | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Child has 15/126 `MASTERED` micro-topics (`completion_pct = 11.9%`) and **no active study schedule** | **Metric separation (P1)** | Web & Flutter show **`Syllabus Mastery: 11.9%`** and **`Study Plan: No active plan`** — never `Overall Progress: 0.0%` (`PAR10-GAP-01`) |
| Child completes a 3-hour diagnostic test & checks off schedule topics, with 0 Hermes quizzes | **Mastery integrity (P1)** | Topics are **not** falsely marked `MASTERED` just from schedule check-off; diagnostic topic evidence is reflected per the documented rule (`PAR10-GAP-02`) |
| Parent with **two linked children** (Child A 10% mastery, Child B 60% mastery) opens Study Progress for Child B | **Multi-child scoping (P1)** | Request includes `child_id={Child_B}`; UI shows **60%** and Child B's topics only — never Child A's (`PAR10-GAP-03`) |
| Child fails an already-`MASTERED` topic quiz 3 times | **State machine consistency (P2)** | Topic is either demoted to `LEARNING` + locked, or remains `MASTERED` without locking — **never counted as `MASTERED` while simultaneously in `locked_topics`** (`PAR10-GAP-04`) |
| Active schedule created 10 days ago (days 1–5 past, days 6–14 future) | **Upcoming tasks (P1)** | Dashboard returns the **next 5 future tasks** (days ≥ today) — not `[]` (`PAR10-GAP-05`) |
| Schedule has 30 `total_days` but exam is 200 days away; 0% completed | **Schedule drift (P1)** | Status is `on_track` or `behind` (never `"ahead"` from negative `expected_progress`); past exam date does not cause `500` (`PAR10-GAP-05`) |
| Same topic name scheduled on Day 1 and Day 8; student logs 2h on Day 1 only | **Plan completion math (P2)** | Completion counts Day 1's topic only — no double-counting from Day 8 (`PAR10-GAP-06`); marking a topic 100% complete with `0h` counts as completed |
| Load `/api/hermes/progress` and `/api/hermes/topics` for 126-topic syllabus | **N+1 regression (P1)** | Firestore performs O(1) collection queries (not 127 sequential `.get()` calls); Web Reports load no longer multiplies reads 3× (`PAR10-GAP-07`) |
| Child has 0 in-scope topics (unseeded syllabus / missing exam selection) | **Empty state** | Shows honest *"No syllabus topics found for {examScope}"* + `Edit Exam Selection` — never `0 / 126 Nodes` |
| Parent A requests `/api/hermes/topics?child_id={Child_B}` or `/api/hermes/progress?child_id={Child_B}` | **BOLA / RBAC** | `403 Forbidden`; no topic states returned |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | Accordions & filter chips ≥48 dp; progress bars have semantic % labels; state pills use text + color; no dark `slate-900` cards on Web |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR10-GAP-01 (P1 — Three conflicting "progress" metrics; `0.0%` schedule masks real syllabus mastery):**
   - **Evidence:** `ChildDashboard.overall_progress` is schedule hour-completion (`parent_dashboard_service.py:118, 121`), defaulting to `0.0` (non-null). Web `ParentPortal.tsx:1373` renders `childDashboard?.overall_progress ?? parentOverview?.completion_pct ?? 0` labeled "Overall Progress", and Flutter `parent_dashboard_page.dart:276-279` renders `state.overallProgress` labeled "Progress". Meanwhile `ParentOverview.completion_pct` (`micro_topic_service.py:254`) measures `MASTERED / total_in_scope` micro-topics, and test analytics measure score %.
   - **Impact:** Parents see `0.0%` progress even when their child has mastered dozens of topics, and cannot distinguish plan execution from actual learning.
2. **PAR10-GAP-02 (P1 — Syllabus mastery only advances via Hermes quizzes):**
   - **Evidence:** `micro_states/{child_id}/topics/{id}` is written exclusively in `MicroTopicService.record_quiz_attempt` (`micro_topic_service.py:334-340`). Diagnostic tests (`PAR-07`), CBT, PYQ practice, and schedule day completions (`ProgressTracker`) never update `micro_states`. The quiz path itself is compromised by `STU16-GAP-03` (SHA1 `mt_*` never matches question metadata → random global questions) and `STU16-GAP-01` (no retake button).
   - **Impact:** Real exam preparation outside Hermes quizzes is invisible in "Syllabus Mastery", and quiz-based mastery itself is unreliable until `STU-16` is fixed.
3. **PAR10-GAP-03 (P1 — No Parent topic/chapter drill-down; locked topics lack IDs; Flutter shared data source omits `child_id`):**
   - **Evidence:** `GET /api/hermes/topics` and `/api/hermes/progress` allow linked Parents (`hermes_router.py:306-326`), but neither Web `ParentPortal.tsx` nor Flutter `features/parent/` calls them. Flutter `MentorRemoteDataSource.getTopics({String? exam})` / `getProgress()` (`mentor_remote_data_source.dart:46-72`) sends **no `child_id`**, so Parent reuse silently resolves to `sorted(linked_child_ids)[0]` (`testing_auth.py:162-171`). `get_progress` returns `locked_topics` as display **names** only (`micro_topic_service.py:246`), preventing deep links. No subject/chapter mastery rollup exists.
   - **Impact:** Parents cannot see which chapters/topics are mastered or weak, and multi-child parents risk seeing the wrong child's syllabus.
4. **PAR10-GAP-04 (P2 — `MASTERED` + `wall_locked` contradiction, dropped `weightage`/pass counts & invisible rules):**
   - **Evidence:** `compute_transition` (`micro_topic_service.py:94-101`) keeps `new_state = "MASTERED"` on failure while still setting `wall_locked = True` at 3 consecutive failures. `MicroTopicItem` (`:224-233`) drops `weightage` (stored in `micro_topics`, `:138`) and `consecutive_passes` / `consecutive_failures` / `updated_at` (stored in `micro_states`, `:334-340`). Neither client explains the 2×≥70% mastery or 3-fail Concept Wall rules.
   - **Impact:** Contradictory topic badges, inability to prioritize high-weightage gaps, and confusing parent UX.
5. **PAR10-GAP-05 (P1 — Dashboard `upcoming_tasks` slices `days[:5]` before filtering past days; broken drift formula & past-exam `500`):**
   - **Evidence:** `ParentDashboardService.get_child_dashboard` (`parent_dashboard_service.py:147-160`) loops `schedule_data["days"][:5]` and then checks `if day_date >= today`, so after day 5 of any schedule `upcoming_tasks` is always empty. `expected_progress = (1 - (days_until_exam / total_days)) * 100` (`:128`) goes negative when `days_until_exam > total_days` (false `"ahead"` at 0%). Past `exam_date` yields negative `days_until_exam`, violating `Field(..., ge=0)` (`parent_models.py:26`) → `500`.
   - **Impact:** Misleading empty task lists, false "ahead" status, and dashboard crashes near/after exam day.
6. **PAR10-GAP-06 (P2 — `calculate_completion_percentage` double-counts repeated topic names & ignores zero-hour completions):**
   - **Evidence:** `ProgressTracker.calculate_completion_percentage` (`progress_tracker.py:701-733`) aggregates `completed_topics_map` by `topic_name` alone and adds `min(total_time_for_name, topic.estimated_hours)` for **every** matching topic across all days. If `time_spent == 0` with `completion_percentage == 100`, `min(0, est) = 0` yields 0% credit.
   - **Impact:** Inflated plan completion when topics repeat, or 0% completion when hours aren't entered.
7. **PAR10-GAP-07 (P1 — N+1 Firestore reads multiplied across Parent pages):**
   - **Evidence:** `MicroTopicService.get_progress` (`:241-242`) and `list_topics` (`:222-223`) perform one sequential `get()` per in-scope micro-topic (~126+ reads). Web `loadParentData` (`ParentPortal.tsx:335-348`) triggers `get_progress` up to **3 times** per load (`/parent/overview`, `/parent/weekly`, `/summary/{id}`).
   - **Impact:** ~380+ sequential Firestore reads per page view, slow mobile rendering, and unnecessary read costs (cross-ref `STU16-GAP-08`).
8. **PAR10-GAP-08 (P3 — Hardcoded `126` fallback, default-exam silent fallback, dark Web styling & missing tests):**
   - **Evidence:** `ParentPortal.tsx:1369` falls back to `|| 126` Nodes (`PAR09-GAP-07`); `get_exam_scope` (`micro_topic_service.py:182-190`) silently defaults to `["JEE_MAIN"]` when `exam_selections` is missing (wrong syllabus for NEET/MHT-CET students); Web progress cards use dark `bg-slate-900` styling; no tests cover parent topic rollups, multi-child `child_id` scoping, or `upcoming_tasks` beyond day 5.

### Recommendations (Not Confirmed Bugs)
- **Spaced-repetition / decay indicator:** `MASTERED` currently never decays over time. Consider surfacing "Last practiced X days ago" (once `updated_at` is exposed) so parents know when mastered topics need revision, without silently demoting states.
- **Weightage-adjusted mastery:** Alongside raw node counts (`15 / 126`), consider a weightage-weighted mastery % using `micro_topics.weightage` so mastering high-yield JEE topics is visually distinguished from low-weightage ones.
- **Evidence badges on topics:** When diagnostic/CBT integration (`PAR10-GAP-02`) is implemented, show *how* a topic progressed (e.g., `Mastered via Hermes Quiz` vs `Strong in Diagnostic #2`) to keep the state machine transparent and trustworthy.
