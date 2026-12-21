# Parent Module — Child Academic Overview (Exam Profile, Subject Focus, Syllabus Mastery & Goals)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Child Academic Overview (Exam Selection & Subject Weightages, Syllabus Mastery, Weak Areas & Parent Goals) |
| **Persona** | Parent (manages linked child's exam selection, subject focus & goals); Student (read-only exam/mastery context; currently able to mutate own goals — `PAR05-GAP-05`) |
| **Module ID** | `PAR-05` |
| **Priority** | **P0** (**BOLA/IDOR in `PUT /api/parent/goals/{child_id}/{goal_id}`** allows cross-family goal tampering `PAR05-GAP-01`; **goal `current_value` never updates from real activity** `PAR05-GAP-02`; **exam re-selection spawns duplicate diagnostic tests** `PAR05-GAP-06`; **Flutter deadline picker is dead code** `PAR05-GAP-07`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-04` (`04_PARENT_CHILD_LINKING_AND_MANAGEMENT.md` — child creation & `exam_preferences` mismatch `PAR04-GAP-03`), `PAR-06` (`06_PARENT_PERFORMANCE_ANALYTICS.md`), `PAR-10` (`10_PARENT_STUDY_PROGRESS.md`), `PAR-12` (study schedule uses subject weightages), `STU-05` (subjects & syllabus), `STU-16` (`MicroTopicService` mastery states) |
| **Current implementation status** | **Backend:** Exam catalog (`data/exam_dates.json` filtered to future dates), `POST/GET/PUT /api/onboarding/exam/*` (strict Parent-only + linked-child checks), `GET /api/hermes/progress`, `/api/syllabus/coverage/{id}*`, and CRUD Goals exist, but **`update_goal` omits `goal.child_id` ownership check (BOLA)** (`PAR05-GAP-01`), **`current_value` stays `0.0` forever** (`PAR05-GAP-02`), **`completed_at` never set & predictable `goal_id`** (`PAR05-GAP-03/04`), **Students can mutate own goals** (`PAR05-GAP-05`), and **every `select_exam` creates a new diagnostic test** (`PAR05-GAP-06`) · **Web:** `ParentPortal.tsx` `goals` tab + `child_profile` academic section · **Flutter:** `OnboardingExamSelectPage` + `GoalsPage` exist, but **no unified Academic Overview screen**, **deadline date-picker never wired (`IgnorePointer`)**, **fake offline-cache copy**, and **dark `Colors.white*` styling** (`PAR05-GAP-07`–`09`) |
| **Source files analysed** | `Backend/routers/{exam_router,parent_dashboard_router,hermes_router,syllabus_coverage_router}.py`, `Backend/services/{exam_service,parent_dashboard_service,micro_topic_service,syllabus_coverage_tracker}.py`, `Backend/models/{exam_models,parent_models,hermes_models}.py`, `Backend/middleware/testing_auth.py`, `Backend/data/exam_dates.json`, `Frontend_Website/src/pages/ParentPortal.tsx` (`goals` & `child_profile` tabs), `Android_App/lib/features/parent/{presentation/pages/{goals_page,onboarding_exam_select_page}.dart,presentation/providers/exam_providers.dart,data/datasources/{exam_remote_data_source,parent_remote_data_source}.dart,domain/{exam_validators,parent_repository}.dart,data/dto/{exam_dtos,parent_dtos}.dart}` |

---

## B. Module Purpose

- **Why it exists:** Gives parents a clear picture of **what their child is preparing for** (target exam, exam date, subject focus weightages), **how far they have progressed through the syllabus** (`UNTOUCHED` / `LEARNING` / `MASTERED` micro-topics, Concept Walls, weak areas, upcoming tasks), and lets parents **set and track measurable goals** (`target_score`, `daily_hours`, `topic_completion`, `test_count`).
- **Who uses it:** Authenticated parents (Free and Premium) for their linked children.
- **Expected outcome:** A single, secure Academic Overview screen per child where exam changes don't spawn duplicate tests, goals belong strictly to the owning family, goal progress reflects real student activity automatically, and deadlines/statuses behave predictably.

---

## C. Existing Application Analysis

### C.1 Exam Selection & Subject Preferences (`exam_router.py`, `exam_service.py`)
- **Endpoints (`/api/onboarding`):**
  - **`GET /exams/available`** (`exam_router.py:64`, `exam_service.py:54-157`): Public catalog of `JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET` with subjects and `available_dates` filtered from `Backend/data/exam_dates.json` where `date >= today` (`lines 104-105`). *(Verified: `exam_dates.json` includes 2027 dates — `2027-01-15`, `2027-04-15`, `2027-05-25`, `2027-05-05`, `2027-05-10`, `2027-05-15` — so future dates exist as of Dec 2026.)*
  - **`POST /exam/select?parent_id=&child_id=`** (`exam_router.py:153-287`, `exam_service.py:244-377`):
    - Auth: `get_current_parent_testing` (**strict `role == "parent"`**, `testing_auth.py:206-216`) + `_resolve_parent_scope` + `authorize_student_target(principal, child_id)` (linked child only).
    - Validates child ownership (`child_profile.parent_id == parent_id`), **`exam_date >= today + 30 days`** (`validate_exam_date(..., min_days=30)`, line 293), and `sum(subject_preferences.values()) == 100` (`lines 300-307`).
    - **Confirmed P1 (`PAR05-GAP-06`):** **Always calls `ExamService.create_diagnostic_test(...)`** (`lines 318-324`) and overwrites `exam_selections/{child_id}` (`lines 346-347`). Re-selecting or changing an exam **creates an additional diagnostic test** without cancelling/superseding any pending prior test.
    - Persists `exam_selections/{child_id}`: `{child_id, parent_id, exam_type, exam_date (ISO), subject_preferences, days_until_exam, diagnostic_test_id, created_at, updated_at}`.
  - **`GET /exam/preferences?child_id=`** (`exam_router.py:290-391`, `exam_service.py:380-463`):
    - Auth: `get_current_parent_testing` + `authorize_student_target` → **Parent-only**! A **Student** calling this endpoint for their own `child_id` gets **`403 "This endpoint requires a parent account."`** (`PAR05-GAP-08`).
    - Returns `404` if no `exam_selections/{child_id}` doc exists.
  - **`PUT /exam/preferences?child_id=&parent_id=`** (`exam_router.py:394-483`, `exam_service.py:466-580`):
    - Parent-only + linked child. Accepts raw `{Physics: 40, Chemistry: 30, Mathematics: 30}` or wrapped `{subject_preferences: {...}, exam_date?}` (`lines 453-458`).
    - Validates weightages sum to 100; updates `exam_selections/{child_id}` and best-effort updates the linked `diagnostic_tests/{linked_test_id}` (`line 566`).
- **Collection mismatch (`PAR04-GAP-03`):** `ChildService.create_student_account` writes `exam_preferences/{parent_id}_{child_id}` with a hardcoded `"2027-01-24"` date, whereas `ExamService` and `MicroTopicService` use **`exam_selections/{child_id}`**.

### C.2 Syllabus Mastery & Coverage (`hermes_router.py:301-327`, `micro_topic_service.py:219-256`, `syllabus_coverage_router.py`)
- **`GET /api/hermes/progress?child_id=`** → `HermesProgress { child_id, exam_scope, total_in_scope, counts: {UNTOUCHED, LEARNING, MASTERED}, completion_pct, locked_topics }` (shared: student self or linked parent; N+1 state reads, `STU16-GAP-08`).
- **`GET /api/hermes/topics?child_id=`** → flat list of in-scope `MicroTopicItem` with per-student `state` and `concept_wall_locked`.
- **`GET /api/syllabus/coverage/{student_id}`** (+ `/untested`, `/weak`, `/recommendations`, `/progress`, `/topic/{topic_id}`) → test-coverage-based syllabus analytics (`syllabus_coverage_tracker.py`).
- **Upcoming tasks & weak areas:** Exposed via `GET /api/parent/dashboard/{child_id}` — currently affected by `PAR02-GAP-01` (`500` on string `weak_topics`), `PAR02-GAP-02` (empty `progress`), and `PAR02-GAP-03` (`days[:5]` tasks).

### C.3 Parent Goals (`parent_dashboard_router.py:325-408`, `parent_dashboard_service.py:424-510`, `parent_models.py:182-265`)
- **Models:**
  - `Goal { goal_id, child_id, goal_type: target_score|daily_hours|topic_completion|test_count, target_value (>0), current_value (default 0.0), deadline?, status: active|completed|failed|cancelled, created_at, completed_at? }` with `get_progress_percentage() = min(100, current/target * 100)`.
  - `GoalRequest { child_id*, goal_type*, target_value* (>0), deadline? }` (no future-date validation on `deadline`).
  - `GoalUpdateRequest { target_value? (>0), deadline?, status? }` — **no `current_value` field**.
- **Confirmed issues:**
  1. **PAR05-GAP-01 (P1 — BOLA/IDOR on `PUT /goals/{child_id}/{goal_id}`):**
     - Router checks `_enforce_child_ownership(child_id, current_user)` on the **path `child_id`**, then calls `service.update_goal(goal_id, updates)`.
     - `update_goal` (`lines 487-506`) fetches `goals/{goal_id}` and updates it **without verifying `goal_data["child_id"] == child_id`**.
     - `goal_id` is predictable: **`goal_{child_id}_{int(utcnow().timestamp())}`** (`line 429`).
     - **Impact:** Any authenticated parent (or student) can pass their **own** `child_id` in the path and **another family's `goal_id`** to alter `target_value`, `deadline`, or `status` (e.g., cancel a victim's goal).
  2. **PAR05-GAP-02 (P1 — `current_value` never updated):** Set to `0.0` on create; no test-grading, Daily Dose, topic-mastery, or study-progress hook ever updates it, and clients can't update it either. Goals sit at `0%` forever unless manually marked `completed` — which still leaves `current_value = 0.0`.
  3. **PAR05-GAP-03 (P2 — Same-second ID collision):** Two goals created for the same child in the same second share `goal_id` and overwrite each other (`doc.set`).
  4. **PAR05-GAP-04 (P2 — `completed_at` never set & stale statuses):** `goal_data.update(update_dict)` (`line 497`) runs **before** `if updates.status == "completed" and goal_data.get("status") != "completed"` (`line 500`) — the condition is always `False`, so `completed_at` is never written. Expired `active` goals never auto-transition to `failed`.
  5. **PAR05-GAP-05 (P2 — Student can mutate parent goals):** `_enforce_child_ownership` allows `token_uid == child_id` (`parent_dashboard_router.py:78-79`), so a Student JWT can create goals or mark their own parent-goals `completed`/`cancelled` (unlike exam endpoints which use `get_current_parent_testing`).
  6. **`create_goal` passes `current_user` (`MockUserDict`) as `parent_id`** (`parent_dashboard_router.py:343`) — unused by the service, and `parent_id` is not stored on `goals` docs.

### C.4 Existing Flutter Implementation
- **`GoalsPage` (`/parent/goals?child_id=`, `goals_page.dart`):**
  - `goalsControllerProvider` (`StateNotifierProvider.family` keyed by `childId`, non-autoDispose) loads `GET /api/parent/goals/{childId}` on init; supports create, edit target/deadline, and `Mark Completed` / `Cancel Goal` via `PopupMenuButton` (`lines 413-455`).
  - **Confirmed P2 (`PAR05-GAP-07`):** `_pickDeadline()` (`lines 594-608`) is **never called** — `_deadlineController` is wrapped in `IgnorePointer` (`line 655`) with no `onTap` handler on the surrounding `InkWell` (`line 652`), so **parents cannot set or edit a deadline in Flutter**.
  - **Offline copy mismatch:** `_OfflineBanner` (`line 346`) says *"Showing last cached goals"*, but there is no disk cache — only whatever is in memory.
  - **Dark styling (`PAR05-GAP-09`):** `Colors.white`, `Colors.white38/54/70`, `Colors.redAccent`, `Colors.amber` throughout (`lines 342-353, 404-489, 589, 621`).
- **Exam selection (`OnboardingExamSelectPage` + `ExamRemoteDataSource`):**
  - Calls `/exams/available`, `/exam/select`, `/exam/preferences` (GET/PUT), `/status`, and seeds topics (`/api/hermes/admin/seed-topics`).
- **Missing unified Academic Overview (`PAR05-GAP-08`):** No single Flutter screen combines exam target/date/subject weightages + syllabus mastery counts + weak areas + upcoming tasks + goals; these are split across Dashboard cards, Hermes drawer, and `GoalsPage`.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Browse Exam Catalog | View supported exams, subjects & official future dates | Open Exam Selection | Future dates per exam (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`) | Fully implemented | `GET /api/onboarding/exams/available` | Public | Dates require periodic config update in `exam_dates.json` |
| Select / Change Target Exam | Set exam, exam date (≥30d out) & subject weightages summing to 100 | Onboarding / Edit Exam Profile → Save | Persists `exam_selections/{child_id}`; creates initial diagnostic test once; re-select updates without duplicates | Partially implemented (P1) | `POST /api/onboarding/exam/select` | **Parent-only** + linked child | Every call spawns a new diagnostic test (`PAR05-GAP-06`); `min_days=30` blocks imminent exams |
| View & Edit Subject Focus | Adjust subject weightages (e.g., Physics 40 / Chem 30 / Math 30) | Edit Subject Preferences → Save | Validates sum=100; updates plan & linked diagnostic test | Fully implemented (Parent) | `GET/PUT /api/onboarding/exam/preferences` | **Parent-only** (Student `403` on GET!) | Student cannot read own exam selection via this endpoint (`PAR05-GAP-08`) |
| Syllabus Mastery Overview | View `UNTOUCHED` / `LEARNING` / `MASTERED` counts, % complete & Concept Walls | Open Academic Overview | Real counts from `micro_states` for child's exam scope | Backend ready; **Flutter unified UI missing** | `GET /api/hermes/progress`, `GET /api/hermes/topics` | Student self / linked Parent | N+1 backend reads (`STU16-GAP-08`); no dedicated Parent screen (`PAR05-GAP-08`) |
| Weak Areas & Untested Topics | Identify topics with <50–60% accuracy or never tested | View Academic Overview | Real weak topics & untested list | Partially implemented (P1) | `GET /api/parent/dashboard/{id}`, `/api/syllabus/coverage/{id}/weak`, `/untested` | Linked Parent | Dashboard `500` on string `weak_topics` (`PAR02-GAP-01`); coverage endpoints unwired in Flutter |
| Upcoming Academic Tasks | Next scheduled topics & durations | View Academic Overview | Next 5 days from today | Broken on dashboard (P1) | `GET /api/parent/dashboard/{id}` | Linked Parent | `days[:5]` slicing empties after day 5 (`PAR02-GAP-03`) |
| Create Goal | Set `target_score`, `daily_hours`, `topic_completion`, or `test_count` target + optional deadline | Tap `New Goal` → pick type, value, deadline → Save | Goal persisted with unique ID, future deadline & `active` status | Partially implemented (P1/P2) | `POST /api/parent/goals/{child_id}` | **Should be Parent-only** (currently Student allowed) | Students can create (`PAR05-GAP-05`); same-second ID overwrite (`PAR05-GAP-03`); past deadlines accepted; **Flutter deadline picker dead** (`PAR05-GAP-07`) |
| Track Goal Progress | Auto-update `current_value` from real scores/hours/topics/tests | View goal progress bar | Live server-computed progress; auto-complete at 100% | **Broken (P1)** | `GET /api/parent/goals/{child_id}` | Linked Parent / Student self | `current_value` stays `0.0` forever (`PAR05-GAP-02`) |
| Update / Complete / Cancel Goal | Edit target/deadline or change status | Goal `⋮` menu → `Edit Target` / `Mark Completed` / `Cancel Goal` | Only owning family can mutate; `completed_at` set on completion | **Broken security & timestamp (P1/P2)** | `PUT /api/parent/goals/{child_id}/{goal_id}` | **BOLA (`PAR05-GAP-01`)** + Student allowed (`PAR05-GAP-05`) | Cross-family tampering; `completed_at` never set (`PAR05-GAP-04`); manual complete at 0% |

---

## E. Screen-by-Screen Documentation

### E.1 Recommended `ChildAcademicOverviewPage` (`/parent/children/:childId/academics`)
1. **Screen name & purpose:** Unified parent view of a linked child's exam profile, subject focus, syllabus mastery, weak areas, upcoming tasks, and goals.
2. **Entry point:**
   - Parent Dashboard → tap child's academic summary card / `Academics` quick action.
   - `GoalsPage` app-bar `Academic Overview` icon; Child Profile → `Academic Overview`.
3. **Navigation destinations:**
   - `Edit Exam & Subject Focus` → `/parent/children/:childId/exam` (`OnboardingExamSelectPage` in edit mode).
   - `View All Goals` → `/parent/goals?child_id={childId}`.
   - `View Weak-Topic Analysis` → `/parent/results?child_id={childId}` (`PAR-06`/`PAR-07`).
   - `View Study Schedule` → `/parent/schedule/{childId}` (`PAR-12`).
4. **UI layout (Light Lavender Luxury):**
   - **Exam Profile card:** Exam badge (`JEE Main + Advanced` / `NEET-UG` / `MHT-CET`), exam date + `Days until exam` countdown, `diagnostic_test_id` status link, `Edit` button.
   - **Subject Focus card:** Horizontal stacked bar / chips showing weightages (e.g., `Physics 35% • Chemistry 35% • Biology 30%`) + `Adjust Focus` button.
   - **Syllabus Mastery card:** Segmented progress ring/bar (`MASTERED` green, `LEARNING` lavender, `UNTOUCHED` grey) + `X / Y nodes mastered (Z%)` + `Concept Wall` warning pill if `locked_topics` non-empty.
   - **Two-column section (tablet) / stacked (phone):**
     - `Weak Areas` (top 3–5 topics + accuracy pill → tap to view analysis).
     - `Upcoming Tasks` (next 5 days from today + duration).
   - **Goals preview card:** Top 3 active goals with live progress bars + `Manage Goals` button.
5. **Buttons & actions:** Edit exam, Adjust focus, Manage goals, Refresh (`RefreshIndicator`).
6. **Forms & validation:** None on overview (delegated to exam edit & goal sheets).
7. **Loading state:** Per-card skeletons; parallel fetch of exam selection, Hermes progress, dashboard slice & goals.
8. **Empty state:**
   - No exam selected (`404` on `/exam/preferences`): *"No target exam selected yet. Choose an exam to personalize your child's syllabus and schedule their first diagnostic test."* + `Select Exam` CTA.
   - Zero tests taken: weak areas show *"Take the first diagnostic test to identify weak areas."*
9. **Error state:** `403` → *"You don't have access to this student's academic profile."*; `500` → retryable `ErrorState` per card.
10. **Success state:** Countdown, subject focus, mastery %, weak areas, tasks & goals all reflect the selected `childId` and real Firestore state.
11. **Responsive & accessibility:** Phone single column; tablet 2-column grid; mastery segments labeled with text + counts (not color-only); ≥48 dp buttons.
12. **API calls triggered:**
    - `GET /api/onboarding/exam/preferences?child_id={childId}` (Parent JWT; allow Student self-read if exposed to students)
    - `GET /api/hermes/progress?child_id={childId}`
    - `GET /api/parent/dashboard/{childId}` (after `PAR02-GAP-01`–`03` fixes)
    - `GET /api/parent/goals/{childId}`
13. **Permissions:** Linked Parent JWT (backend `_enforce_child_ownership` / `authorize_student_target`).

### E.2 `GoalsPage` (`/parent/goals?child_id={childId}` — Fix Existing Screen)
1. **Screen name & purpose:** `GoalsPage` — list, create, edit, complete, and cancel academic goals for one child.
2. **Entry point:** Dashboard `Goals` CTA; Academic Overview `Manage Goals`.
3. **Navigation destinations:** Back → dashboard/overview; `New Goal` FAB → `_GoalFormSheet`.
4. **UI layout:**
   - Summary header: `Active Goals (N)` + `Completed (M)`.
   - `_GoalCard`: goal-type icon + label (`Target Score`, `Daily Hours`, `Topic Completion`, `Test Count`), status pill (`Active`/`Completed`/`Failed`/`Cancelled`), `GlassProgress` bar, `{current} / {target} {unit}`, `Due: YYYY-MM-DD` (or `Overdue` in rose if past deadline & still active), `⋮` menu (`Edit Target`, `Mark Completed` [disabled until progress ≥100% or with explicit manual-override note], `Cancel Goal`).
   - `_GoalFormSheet`: goal-type chips (create only), target value field (decimal keyboard, per-type bounds: `target_score` `1..100`%, `daily_hours` `0.5..16` hrs), **working deadline date picker** (`InkWell(onTap: _pickDeadline)` — remove `IgnorePointer` or wire `onTap` on suffix icon, fix `PAR05-GAP-07`), `Save Goal` / `Update Target` gradient button.
5. **Forms & validation:**
   - Target `> 0`; `target_score` capped at `100`; `daily_hours` reasonable cap.
   - Deadline must be today or a future date (`YYYY-MM-DD`).
6. **Loading / empty / error / success:**
   - Skeleton cards on initial load; `EmptyState('No goals set yet', actionLabel: 'Set First Goal')`.
   - Offline banner: honest copy *"You're offline — showing goals loaded in this session"* (unless disk cache added).
   - Save failure: inline sheet error (not just a transient snackbar) keeping entered values.
7. **API calls triggered:** `GET /api/parent/goals/{childId}`, `POST /api/parent/goals/{childId}`, `PUT /api/parent/goals/{childId}/{goalId}`.
8. **Permissions:** **Parent JWT only for mutations** (enforce `role == "parent"` on backend + hide FAB/menus for Student role, fix `PAR05-GAP-05`).

### E.3 Goals Security & Lifecycle Diagram

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter GoalsPage)
    participant R as parent_dashboard_router (/api/parent/goals)
    participant S as ParentDashboardService
    participant FS as Firestore (goals)

    P->>R: POST /api/parent/goals/{child_id} { goal_type, target_value, deadline }
    R->>R: Require role=="parent" [FIX PAR05-GAP-05] + _enforce_child_ownership(child_id)
    R->>S: create_goal(parent_id, request)
    Note over S: [FIX PAR05-GAP-03] Use uuid4 goal_id (not epoch second)
    S->>FS: goals/{goal_uuid}.set({ goal_id, parent_id, child_id, current_value: 0, status: "active" })
    Note over FS: Student activity hooks (test graded / daily progress / topic mastered)<br/>[FIX PAR05-GAP-02] Atomically update current_value & auto-complete at >=100%
    P->>R: PUT /api/parent/goals/{child_id}/{goal_id} { status: "completed" }
    R->>R: Require role=="parent" + _enforce_child_ownership(child_id)
    R->>S: update_goal(child_id, goal_id, updates)
    Note over S: [FIX PAR05-GAP-01] Verify doc.child_id == child_id (else 404/403)!<br/>[FIX PAR05-GAP-04] Check prior status BEFORE update -> set completed_at
    S->>FS: Update goal (scoped to owning child)
    S-->>P: 200 Goal
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/onboarding/exams/available` | **Public** | — | `200` → `AvailableExamsResponse { exams: [{ exam_type, exam_name, available_dates[], subjects[] }] }` | `500` (missing/invalid `exam_dates.json`) | Exam Selection | Retryable error |
| `POST` | `/api/onboarding/exam/select` | **Parent-only JWT** + linked child | Query: `parent_id`, `child_id*`; body `ExamSelectionRequest { exam_type*: JEE_MAIN\|JEE_ADVANCED\|NEET\|MHT_CET, exam_date* (≥today+30d), subject_preferences*: Map<subject,int> (sum=100), scheduled_date? }` | `201` → `ExamSelectionResponse { child_id, exam_type, exam_date, subject_preferences, days_until_exam, diagnostic_test_id, scheduled_date, created_at }` | `400` (date <30d / sum≠100), `401`, `403`, `404`, `422`, `500` | Exam Selection / Edit | Inline error; **currently spawns duplicate test on re-select (`PAR05-GAP-06`)** |
| `GET` | `/api/onboarding/exam/preferences` | **Parent-only JWT** + linked child (**Student gets `403`**) | Query: `child_id*` | `200` → `ExamSelectionResponse` | `401`, `403`, `404` (not selected) | Academic Overview / Exam Edit | `404` → empty state + `Select Exam` CTA |
| `PUT` | `/api/onboarding/exam/preferences` | **Parent-only JWT** + linked child | Query: `child_id*`, `parent_id?`; body `Map<subject,int>` or `{ subject_preferences: {...}, exam_date? }` (sum=100) | `200` → `ExamSelectionResponse` | `400` (sum≠100 / wrong subjects), `401`, `403`, `404`, `500` | Edit Subject Focus | Inline error; keep prior weights |
| `GET` | `/api/hermes/progress` | Student self / linked Parent | Query: `child_id?` | `200` → `HermesProgress { child_id, exam_scope, total_in_scope, counts, completion_pct, locked_topics }` | `401`, `403` | Syllabus Mastery card | Card-level Retry |
| `GET` | `/api/syllabus/coverage/{student_id}` (+ `/weak`, `/untested`, `/recommendations`, `/progress`, `/topic/{topic_id}`) | Student self / linked Parent | Path: `student_id` | `200` → coverage maps/lists | `401`, `403`, `500` | Weak & Untested Topics | Card-level Retry |
| `POST` | `/api/parent/goals/{child_id}` | JWT (`_enforce_child_ownership` — **Student allowed today; restrict to Parent**) | Body `GoalRequest { child_id*, goal_type*: target_score\|daily_hours\|topic_completion\|test_count, target_value* (>0), deadline? (YYYY-MM-DD) }` | `201` → `Goal` | `401`, `403`, `422` (`target_value <= 0` / invalid enum), `500` | `New Goal` sheet | Inline sheet error |
| `GET` | `/api/parent/goals/{child_id}` | JWT (Student self / linked Parent) | Path: `child_id` | `200` → `List[Goal]` (newest first) | `401`, `403`, `500` | `GoalsPage` | `ErrorState` + Retry |
| `PUT` | `/api/parent/goals/{child_id}/{goal_id}` | JWT (**BOLA: goal's `child_id` not checked! `PAR05-GAP-01`**) | Path: `child_id`, `goal_id`; body `GoalUpdateRequest { target_value? (>0), deadline?, status?: active\|completed\|failed\|cancelled }` | `200` → `Goal` (`completed_at` currently never set) | `401`, `403` (path child unlinked), `404` (goal_id missing), `422`, `500` | Edit Target / Status menu | **Must scope query to `(goal_id, child_id)` and require Parent role** |

### Actual JSON Examples

**`POST /api/onboarding/exam/select` → `201 Created` (`exam_service.py:356-365`):**
```json
{
  "child_id": "child_4f8a2c1d9e3b",
  "exam_type": "NEET",
  "exam_date": "2027-05-05T00:00:00+00:00",
  "subject_preferences": {"Physics": 30, "Chemistry": 30, "Biology": 40},
  "days_until_exam": 141,
  "diagnostic_test_id": "test_8f3a1c9d2e4b",
  "scheduled_date": "2026-12-15T12:45:00+00:00",
  "created_at": "2026-12-15T12:45:00.123456+00:00"
}
```

**`GET /api/parent/goals/{child_id}` → `200 OK` (`parent_models.py:182-221`):**
```json
[
  {
    "goal_id": "goal_child_4f8a2c1d9e3b_1797331500",
    "child_id": "child_4f8a2c1d9e3b",
    "goal_type": "target_score",
    "target_value": 85.0,
    "current_value": 0.0,
    "deadline": "2027-03-31",
    "status": "active",
    "created_at": "2026-12-15T12:45:00Z",
    "completed_at": null
  }
]
```
*(`current_value: 0.0` persists indefinitely today — `PAR05-GAP-02`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client access; all reads/writes go through FastAPI Admin SDK.
- **Collections:**

| Collection | Document ID | Fields | Ownership & consumers | Known issues |
|---|---|---|---|---|
| `exam_selections` | `{child_id}` | `child_id`, `parent_id`, `exam_type`, `exam_date` (ISO), `subject_preferences`, `days_until_exam`, `diagnostic_test_id`, `created_at`, `updated_at` | Written by `ExamService.select_exam` / `update_subject_preferences`; read by `MicroTopicService.get_exam_scope` & `HermesInsightsService._days_until_exam` | Re-select overwrites `diagnostic_test_id` leaving prior pending tests orphaned (`PAR05-GAP-06`); `GET /exam/preferences` blocks Student self-read (`PAR05-GAP-08`) |
| `exam_preferences` | `{parent_id}_{child_id}` | `parent_id`, `child_id`, `exam_type` (raw `"JEE"`/`"CET"`), `exam_date: "2027-01-24T00:00:00Z"` (**hardcoded**) | Written by `ChildService.create_student_account` | **Wrong collection + fake date** (`PAR04-GAP-03`); unread by ExamService/Hermes |
| `goals` | `goal_{child_id}_{epoch_sec}` (predictable!) | `goal_id`, `child_id`, `goal_type`, `target_value`, `current_value` (always `0.0`), `deadline` (`YYYY-MM-DD`), `status`, `created_at`, `completed_at` (never set) | Queried `.where("child_id", "==", child_id)` | **No `parent_id` field**; `update_goal` doesn't check `doc.child_id == path child_id` (`PAR05-GAP-01`); same-second overwrite (`PAR05-GAP-03`); `current_value` never updated (`PAR05-GAP-02`) |
| `diagnostic_tests` | `{test_id}` | `student_id`/`child_id`, `parent_id`, `exam_type`, `scheduled_date`, `subject_preferences`, `status` | Created on every `select_exam` | Duplicate pending tests on re-select (`PAR05-GAP-06`) |
| `micro_states/{child_id}/topics` & `micro_topics` | `{micro_topic_id}` | `state`, `consecutive_passes`, `consecutive_failures`, `wall_locked`, `weightage` | Read by `MicroTopicService.get_progress` / `list_topics` | N+1 `.get()` per topic (`STU16-GAP-08`) |
- **Indexes:** `goals.where("child_id", "==", uid)` is single-field; scoping updates by `(goal_id, child_id)` needs no composite index if fetching `goals/{goal_id}` and comparing `doc.child_id` in code (or `where("child_id", "==", child_id).where("goal_id", "==", goal_id)`).
- **Local device state (Flutter):** `GoalsController` holds goals in memory only (non-autoDispose `.family(childId)`); no offline disk cache despite banner copy (`PAR05-GAP-07`).

---

## H. Flutter Implementation Specification (No Code)

- **Backend security & logic fixes first (`PAR05-GAP-01`–`06`, `PAR05-GAP-08`):**
  1. **Fix goal BOLA:** In `PUT /goals/{child_id}/{goal_id}`, after `_enforce_child_ownership`, fetch the goal and verify `goal_data.get("child_id") == child_id` (return `404`/`403` on mismatch). Store `parent_id` on new goals.
  2. **Restrict goal mutations to parents:** Use `get_current_parent_testing` (or check `principal.get("role") == "parent"`) on `POST` and `PUT /api/parent/goals/*` so students can only read (if needed).
  3. **Unique goal IDs & `completed_at`:** Generate `goal_{uuid4().hex[:12]}`; capture `was_completed = goal_data.get("status") == "completed"` **before** applying `update_dict`, then set `completed_at = now` when transitioning to `completed` (and clear it if reopened to `active`).
  4. **Live goal progress:** Add a `GoalProgressService` (or hooks in test grading, schedule progress update, and topic mastery) that recomputes `current_value` for active goals of that `child_id`:
     - `target_score` → latest/best diagnostic test `percentage` (or `overview.percentage`).
     - `daily_hours` → hours studied on the current day (or rolling 7-day average — define unit clearly in UI).
     - `topic_completion` → count of `MASTERED` (or completed schedule) topics.
     - `test_count` → count of completed diagnostic/custom tests since `created_at`.
     - Auto-set `status = "completed"` + `completed_at` at `>= 100%`; mark `failed` when `deadline < today` and still `active`.
  5. **Idempotent exam selection:** In `ExamService.select_exam`, if an `exam_selections/{child_id}` doc already exists with a **pending/unstarted** `diagnostic_test_id`, update/reuse that test instead of creating a duplicate (or cancel the prior unstarted test). Revisit `min_days=30` so imminent official exam dates aren't rejected when `exam_dates.json` offers them.
  6. **Allow Student self-read of exam selection:** Replace `get_current_parent_testing` with `get_verified_principal` + `authorize_student_target` on `GET /exam/preferences` (keep `POST`/`PUT` Parent-only).
- **Flutter UI & state fixes (`PAR05-GAP-07`–`09`):**
  - **Wire the deadline picker:** Add `onTap: _pickDeadline` to the `InkWell` wrapping `_deadlineController` in `_GoalFormSheet` (`goals_page.dart:652-663`) and remove `IgnorePointer` (or move `onTap` onto the suffix calendar `IconButton`); validate future date.
  - Add `onExamSelected` / edit mode to `OnboardingExamSelectPage` so parents can review & update exam/subject focus after onboarding without creating duplicate tests.
  - Build `ChildAcademicOverviewPage` (`/parent/children/:childId/academics`) composing `exam/preferences`, `/api/hermes/progress`, dashboard weak/upcoming slices, and active goals preview.
  - Update `_OfflineBanner` copy to reflect in-memory state (or add real timestamped disk cache keyed by `childId`).
  - Replace all `Colors.white*` / `Colors.redAccent` / `Colors.amber` in `goals_page.dart` and `onboarding_exam_select_page.dart` with Light Lavender Luxury tokens (`#30204F` text, `#766A91` secondary, `#6D45C6` primary).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P0/P1):** Scope `update_goal` to `(goal_id, child_id)`; enforce Parent-only goal mutations; use UUID `goal_id`; fix `completed_at` transition check; validate future deadlines | Cross-family goal tampering & student self-completion closed (`PAR05-GAP-01/03/04/05`) | `PAR-01` |
| 2 | **Backend (P1):** Implement automatic `current_value` computation & auto-complete/expiry for all 4 goal types | Goals reflect real student performance (`PAR05-GAP-02`) | Step 1; `STU-11`, `STU-15`, `STU-16` |
| 3 | **Backend (P1/P2):** Make `select_exam` idempotent for pending diagnostic tests (reuse/supersede); allow Student self-read on `GET /exam/preferences`; align `create_student_account` to write `exam_selections` | No duplicate tests on exam edit; consistent exam scope (`PAR05-GAP-06/08`, `PAR04-GAP-03`) | Step 1 |
| 4 | **Flutter:** Wire `_pickDeadline` in `_GoalFormSheet` (`onTap` + remove `IgnorePointer`), add per-type target bounds, inline sheet errors & honest offline copy | Working goal deadlines & accurate UX (`PAR05-GAP-07`) | Step 1 |
| 5 | **Flutter:** Build `ChildAcademicOverviewPage` (`/parent/children/:childId/academics`) + edit mode for exam/subject focus | Unified academic overview for parents (`PAR05-GAP-08`) | Steps 2–4, `PAR-02` |
| 6 | **Theme & a11y:** Re-theme Goals & Exam Selection to Light Lavender Luxury; semantic progress bars & status pills | Zero dark `Colors.white*` leftovers (`PAR05-GAP-09`) | Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Parent A owns Child A; Parent B owns Child B. Parent A calls `PUT /api/parent/goals/{Child_A}/{goal_of_Child_B}` | **BOLA / IDOR (P0/P1)** | `403`/`404` rejected; Child B's goal is **unchanged** (`PAR05-GAP-01`) |
| Student JWT calls `POST /api/parent/goals/{self}` or `PUT .../{goal_id}` `{status: "completed"}` | **RBAC (P2)** | `403 "This endpoint requires a parent account."` (`PAR05-GAP-05`) |
| Parent creates goal → child scores 88% on diagnostic test (`target_score: 85`) | **Live progress (P1)** | `current_value` updates to `88.0`, `status` becomes `completed`, `completed_at` is set (`PAR05-GAP-02/04`) |
| Parent creates 2 goals for same child within 1 second | **Uniqueness (P2)** | Two distinct `goal_id`s; neither overwrites the other (`PAR05-GAP-03`) |
| Create/edit goal with past deadline; active goal passes deadline incomplete | **Deadline validation** | Past deadline rejected `422` on write; overdue active goal marked `failed` on read/job (`PAR05-GAP-04`) |
| Parent selects exam twice (or edits subject focus) for same child | **Idempotency (P1)** | Only **one** pending diagnostic test exists; `exam_selections` updated (`PAR05-GAP-06`) |
| Parent selects exam date 15 days away (`<30` days) | **Boundary policy** | Allowed when date is a valid future official/custom date (once `min_days` policy adjusted) or clear product-approved message |
| Student calls `GET /api/onboarding/exam/preferences?child_id={self}` vs. `PUT` | **Read vs. Write RBAC** | Student self `GET` returns `200`; `POST`/`PUT` return `403`; unlinked parent `GET` returns `403` (`PAR05-GAP-08`) |
| Tap `Deadline` field in Flutter New Goal sheet → pick date → Save | **UI regression (P2)** | Date picker opens (`_pickDeadline` wired); saved `deadline` displays on goal card (`PAR05-GAP-07`) |
| Open `ChildAcademicOverviewPage` for NEET child | **Unified overview** | Shows NEET badge, exam countdown, `Physics/Chemistry/Biology` weights summing to 100%, mastery counts, weak areas & active goals |
| Child has string `weak_topics` in latest analytics | **Crash regression** | Academic Overview & Dashboard return `200` (no `500`, `PAR02-GAP-01`) |
| Parent A requests `/api/onboarding/exam/preferences?child_id={Child_of_B}` or `/api/parent/goals/{Child_of_B}` | **BOLA** | `403 Forbidden` on all endpoints |
| Phone `360×800` & tablet `1024×768`; Light Lavender theme | **UI / A11y** | No `Colors.white*` leftovers; progress bars announced with % and counts; no overflow |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR05-GAP-01 (P0/P1 — BOLA/IDOR on `PUT /api/parent/goals/{child_id}/{goal_id}`):**
   - **Evidence:** `parent_dashboard_router.py:396-397` authorizes the path `child_id` then calls `service.update_goal(goal_id, updates)`; `parent_dashboard_service.py:487-506` updates `goals/{goal_id}` without checking `goal_data["child_id"] == child_id`. IDs follow predictable `goal_{child_id}_{epoch}` (`line 429`).
   - **Impact:** Any parent/student can modify, complete, or cancel another family's goal.
2. **PAR05-GAP-02 (P1 — Goal `current_value` never updates from real activity):**
   - **Evidence:** `create_goal` hardcodes `current_value = 0.0` (`line 436`); `GoalUpdateRequest` (`parent_models.py:247-255`) lacks `current_value`; no grading/progress/mastery hook updates `goals`.
   - **Impact:** Every goal stays at `0%` progress forever, even after the student achieves the target.
3. **PAR05-GAP-03 (P2 — Predictable, collision-prone `goal_id`):**
   - **Evidence:** `goal_id = f"goal_{request.child_id}_{int(datetime.utcnow().timestamp())}"` (`parent_dashboard_service.py:429`) with unconditional `.set()`.
   - **Impact:** Same-second creates overwrite each other; predictable IDs compound `PAR05-GAP-01`.
4. **PAR05-GAP-04 (P2 — `completed_at` never set & no deadline/expiry handling):**
   - **Evidence:** `goal_data.update(update_dict)` (`line 497`) precedes `if updates.status == "completed" and goal_data.get("status") != "completed"` (`line 500`), making the condition always `False`. `deadline` has no future-date validation and expired `active` goals never become `failed`.
   - **Impact:** Completion timestamps missing; stale goals stay `active` past deadline.
5. **PAR05-GAP-05 (P2 — Students can create & mutate their own parent-goals):**
   - **Evidence:** `_enforce_child_ownership` allows `token_uid == child_id` (`parent_dashboard_router.py:78-79`), and goal endpoints don't check `role == "parent"` (unlike `exam_router.py` which uses `get_current_parent_testing`).
   - **Impact:** Students can create or self-complete/cancel goals intended to be parent-set.
6. **PAR05-GAP-06 (P1 — Exam re-selection creates duplicate diagnostic tests & `min_days=30` restriction):**
   - **Evidence:** `ExamService.select_exam` (`exam_service.py:312-347`) always calls `create_diagnostic_test` and overwrites `exam_selections/{child_id}`; `validate_exam_date(..., min_days=30)` (`line 293`) rejects exams <30 days away.
   - **Impact:** Changing exam/date/focus spawns duplicate pending tests; imminent official exams can't be selected.
7. **PAR05-GAP-07 (P2 — Flutter Goals deadline picker is dead code & misleading offline copy):**
   - **Evidence:** `_pickDeadline` (`goals_page.dart:594-608`) has no caller; `_deadlineController` is wrapped in `IgnorePointer` (`line 655`) inside an `InkWell` with no `onTap` (`line 652`). `_OfflineBanner` (`line 346`) claims *"Showing last cached goals"* with no disk cache.
   - **Impact:** Deadlines cannot be set/edited in Flutter; misleading offline message.
8. **PAR05-GAP-08 (P2 — No unified Parent Academic Overview screen & Parent-only exam GET):**
   - **Evidence:** Flutter splits academic info across Dashboard cards, Hermes drawer & `GoalsPage`; `GET /api/onboarding/exam/preferences` uses `get_current_parent_testing` (`testing_auth.py:211`) which rejects Student self-reads; `create_student_account` writes `exam_preferences` instead of `exam_selections` (`PAR04-GAP-03`).
   - **Impact:** Fragmented academic picture and role asymmetry on read.
9. **PAR05-GAP-09 (P3 — Dark-theme styling in Goals & Exam screens):**
   - **Evidence:** `goals_page.dart:342-353, 404-489, 589, 621` uses `Colors.white`, `Colors.white38/54/70`, `Colors.redAccent`, `Colors.amber`.
   - **Impact:** Inconsistent with Light Lavender Luxury (`GAP-07`).

### Recommendations (Not Confirmed Bugs)
- Define each goal type's unit unambiguously in both UI and backend (e.g., `daily_hours` = *"hours studied today"* vs. *"daily average this week"*), and show a small *"How progress is calculated"* info tooltip on each goal card.
- Keep `POST /exam/select` for first-time selection and use `PUT /exam/preferences` (extended with optional `exam_type`) for subsequent edits so test scheduling remains intentional and idempotent.
- Surface Concept Wall alerts directly on the Academic Overview mastery card with a link to the locked micro-topic (`PAR-11`).
