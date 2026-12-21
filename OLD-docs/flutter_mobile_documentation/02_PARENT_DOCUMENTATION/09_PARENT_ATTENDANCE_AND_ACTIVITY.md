# Parent Module — Attendance & Activity Monitoring

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Attendance & Activity (Last Active, Study Streak, Study Hours, Daily Schedule Progress, Attention Flags & Missed-Day Alerts) |
| **Persona** | Parent (read-only monitoring of linked children's learning activity & consistency); Student (generates activity via logins, schedule progress, tests & Hermes) |
| **Module ID** | `PAR-09` |
| **Priority** | **P1** (**Fabricated `last_active = datetime.utcnow()` & wrong `progress` collection → every child looks active today with 0 hrs / 0-day streak** `PAR09-GAP-01`; **dead `0` streak masks real Hermes streak** `PAR09-GAP-02`; **stored Hermes streak never decays on read** `PAR09-GAP-03`; **attention flags mislabel Daily Dose, ignore tests/study & have no-op/wrong actions** `PAR09-GAP-04`; **`missed_days_alert` toggle is never read by any job** `PAR09-GAP-05`; **partial schedule progress `500` & no unified activity timeline** `PAR09-GAP-06`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md` — `PAR02-GAP-02` dead `progress` reads), `PAR-04` (child linking), `PAR-08` (`08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md` — `PAR08-GAP-01` weekly attendance zeros), `PAR-12` (`12_PARENT_STUDY_SCHEDULE.md`), `PAR-13` (`13_PARENT_NOTIFICATIONS.md` — `missed_days_alert`), `STU-09` / `STU-10` (test activity), `STU-15` (`STU15` `DayStatus.IN_PROGRESS` `500`), `STU-16` (Hermes usage & gamification) |
| **Current implementation status** | **Backend:** **No dedicated attendance register, heartbeat, or unified activity-timeline API exists.** Activity signals are fragmented across `children.last_login`, `schedules/{id}/progress/{day}` (`ProgressTracker`), `diagnostic_tests`, `hermes_usage`, and `hermes_gamification`. `GET /api/parent/dashboard/{child_id}` reads the **unwritten top-level `progress` collection**, **fabricates `last_active = utcnow()`**, and returns `0` streak/hours; `GET /api/hermes/parent/overview` computes `inactive_48h` / `streak_at_risk` **only from Hermes chat/quiz** and returns a **non-decaying stored streak**; `missed_days_alert` is stored but **never consumed** · **Web:** Overview cards render streak, hours, `Last Active` (fallback `'Today'`), attention-flag banners (with broken/no-op `window.location.href` actions), a hardcoded `|| 126` syllabus total, and a broken array `.map` over `subject_breakdown` dict · **Flutter:** Dashboard renders streak/hour tiles and read-only `_AttentionFlagCard`s (no action buttons); `WeeklyReportPage` shows `attendance_rate` (always `0%` due to `PAR08-GAP-01`); `lastActive` is parsed into state but never displayed; no activity timeline exists |
| **Source files analysed** | `Backend/routers/{parent_dashboard_router,hermes_router,schedule_router}.py`, `Backend/services/{parent_dashboard_service,hermes_insights_service,hermes_gamification_service,progress_tracker,login_service,micro_topic_service,hermes_agent_service}.py`, `Backend/models/{parent_models,schedule_models,hermes_models}.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Android_App/lib/features/parent/{data/dto/parent_dtos.dart,data/datasources/parent_monitoring_remote_data_source.dart,presentation/controllers/parent_dashboard_controller.dart,presentation/pages/{parent_dashboard_page,weekly_report_page}.dart}`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Helps parents answer three everyday questions about their child:
  1. **"Is my child showing up consistently?"** — last active time, active days this week, study streak, missed-day alerts.
  2. **"How much and what did they study?"** — daily/weekly study hours, schedule tasks completed vs. planned, tests taken, and mentor practice.
  3. **"Do they need my intervention?"** — accurate attention flags (inactivity, streak at risk, Concept Wall, falling behind schedule) with **working actions** (view schedule, send reminder, review weak topic).
- **Who uses it:** Authenticated parents with linked children (Free and Premium — basic activity visibility should not be paywalled; Premium adds AI briefings and 7-day Hermes insights per `PAR-08`).
- **Expected outcome:**
  - Activity indicators reflect **all real learning signals** (logins, schedule day check-ins, diagnostic/CBT attempts, study sessions, and Hermes chat/quiz/mastery) — never fabricated "active today" timestamps or dead-collection zeros.
  - Streaks have **one clear definition**, expire honestly when days are missed, and are never masked by a `0` from a secondary source.
  - Parents can open a **day-by-day activity timeline** and act on attention flags through working navigation or real reminder delivery.

---

## C. Existing Application Analysis

### C.1 What "Attendance" Actually Exists Today

**There is no standalone attendance module, classroom check-in, or online-presence heartbeat in eKLAVYA.**
- Repository-wide search for `attendance` in `Backend/` matches only `parent_models.py` (`WeeklyReport.attendance_rate`), `parent_dashboard_service.py` (computed as `days_with_progress_entries / 7 * 100`), and static docs/OpenAPI.
- Search for `heartbeat`, `last_seen`, `presence`, or activity-log endpoints in `Backend/routers/` returns **no matches**.
- What exists instead are **five fragmented activity signals**:

| Signal | Canonical store & writer | What it proves | Currently consumed by Parent? |
|---|---|---|---|
| **Last login** | `children/{child_id}.last_login` (`SERVER_TIMESTAMP`), written on child login (`login_service.py:864-866`) | Student authenticated at that time | **No** — `ParentDashboardService` never reads it |
| **Schedule day progress** | `schedules/{schedule_id}/progress/{day_number}` (`ProgressTracker.update_daily_progress`, `progress_tracker.py:86, 271-370`) + `schedules/{id}.days[].status / time_spent` | Planned study tasks completed, `total_time_spent` (hours), `update_date` | **No** — Parent reads **top-level** `progress` (`student_id == child_id`), which nothing writes (`PAR09-GAP-01`) |
| **Diagnostic tests** | `diagnostic_tests/{test_id}` (`start_date`, `submission_time`, `status`, `results`), written by `/start` & `/submit` (`PAR-07`) | Real timed assessment activity | Only via analytics backfill; ignored by dashboard hours/streak/attendance |
| **Hermes daily usage** | `hermes_usage/{child_id}_{YYYY-MM-DD}` (`chat_turns`, `quiz_attempts`), written by Hermes chat & mastery quiz | Mentor chat & quiz practice | Yes — drives `parent_overview`, `parent_weekly`, daily briefing, and attention flags (exclusively) |
| **Hermes gamification** | `hermes_gamification/{child_id}` (`xp`, `streak_days`, `last_active_date`, `counters`, `badges`), written by `award_activity` on chat/quiz/mastery/wall-clear | Hermes-only XP & stored streak | Partially — `parent_overview.streak_days` fetched, but **masked by `0` on Web & ignored on Flutter** (`PAR09-GAP-02`) |

### C.2 Confirmed Backend Defects in Activity Computation

1. **Fabricated `last_active` (`PAR09-GAP-01` — P1):**
   - `ParentDashboardService.get_child_dashboard` (`parent_dashboard_service.py:100-108`) queries top-level `progress.where("student_id", "==", child_id)`.
   - Lines `167-172`:
     ```python
     last_active = datetime.utcnow()
     if progress_entries:
         last_active = progress_entries[0].get("timestamp", datetime.utcnow())
     ```
   - Because `progress_entries` is always empty, **`last_active` is always the current server time**! `ChildDashboard.last_active` (`parent_models.py:30`) is a required `datetime` (not `Optional`), so the model forces a fabricated "active right now" value instead of `null` for never-active students.
   - Meanwhile `hours_studied_today` and `hours_studied_week` (`:361-384`) read `hours_studied` from the same empty collection → always `0.0`.
2. **Two competing streaks, and `0` masks the real one (`PAR09-GAP-02` — P1):**
   - `_calculate_streak` (`:333-359`) counts consecutive days ending **today** (`expected_date = date.today()`) from `progress_entries` → always `0`.
   - `HermesGamificationService.award_activity` (`hermes_gamification_service.py:128-173`) increments `streak_days` on `chat_turn` (+2 XP), `quiz_attempt` (+5), `quiz_pass` (+10), `topic_mastered` (+25), `wall_cleared` (+15) — **diagnostic tests and study-schedule completions never call `award_activity`**.
   - Web `ParentPortal.tsx:1356` renders `{childDashboard?.current_streak ?? parentOverview?.streak_days ?? 0} Days Active`. Because `childDashboard.current_streak` is **`0` (not `null`)**, nullish coalescing **never** falls back to `parentOverview.streak_days`! Flutter `parent_dashboard_page.dart:288` likewise renders `state.currentStreak` (`0`).
3. **Stored Hermes streak never decays on read (`PAR09-GAP-03` — P1):**
   - `HermesGamificationService.get_state` (`:118-126`) returns the stored `streak_days` verbatim without comparing `last_active_date` to today.
   - The gap-reset logic (`next_streak`, `:61-80`) only runs inside `award_activity`. A student with a 7-day streak who disappears for a month still shows **`streak_days: 7`** in `/api/hermes/parent/overview` and `/api/hermes/parent/weekly` until their next Hermes activity resets it to `1`.
   - Also uses server-local `datetime.now()` (`:137, 172`), not IST.
4. **Partial schedule progress crashes (`PAR09-GAP-06` — P1, cross-ref `STU-15`):**
   - `ProgressTracker.update_daily_progress` (`progress_tracker.py:333-335`) assigns `DayStatus.IN_PROGRESS` when `0 < completion_percentage < 100`, which raises `AttributeError` → **`500`** (`STU15` confirmed gap), preventing partial-day study logging.
5. **Dead `missed_days_alert` preference (`PAR09-GAP-05` — P1):**
   - `NotificationSettings.missed_days_alert` (`parent_models.py:154`, default `True`) is persisted in `notification_settings/{parent_id}` and toggled in Web settings (`ParentPortal.tsx:2174`), but **no backend service, cron, or notification dispatcher ever reads it**.

### C.3 Attention Flags (`hermes_insights_service.py:78-94, 231-253`)

- **Backend rule:**
  ```python
  inactive_today = usage_today.chat_turns == 0 and usage_today.quiz_attempts == 0
  inactive_yesterday = usage_yesterday.chat_turns == 0 and usage_yesterday.quiz_attempts == 0
  if inactive_today and inactive_yesterday: flags.append("inactive_48h")
  if streak_days >= 3 and inactive_today:   flags.append("streak_at_risk")
  if locked_topics:                         flags.append("concept_wall_active")
  ```
- **Confirmed gaps (`PAR09-GAP-04`):**
  - **Blind to real study:** A student who completes a 3-hour diagnostic and logs 4 hours of schedule study today still gets `inactive_48h` if they didn't use Hermes chat/quiz.
  - **Misleading UI copy:** Both Web (`ParentPortal.tsx:62`) and Flutter (`parent_dashboard_page.dart:1425`) tell parents *"Your child has not completed the Daily Dose sprint yet today"* — the backend **never checks Daily Dose / CTG or schedule completion**.
  - **Broken/no-op Web actions (`ParentPortal.tsx:49-88, 1500-1506`):**
    - `streak_at_risk` → `Send Reminder` → `window.location.href = '/parent/dashboard'` (**sends nothing**, just reloads the page).
    - `inactive_48h` → `Review Schedule` → `/parent/schedule-test` (opens **diagnostic test scheduling**, not the study schedule).
    - `concept_wall_active` → `View Mentor Progress` → `/parent/results` (opens **test results**, not Hermes micro-topic progress).
    - Uses `window.location.href` (full page reload) instead of React Router `navigate`.
  - **Flutter has no actions:** `_AttentionFlagCard` (`parent_dashboard_page.dart:1407-1484`) renders only icon + title + message — no button or tap handler.

### C.4 Web Overview Rendering Bugs (`PAR09-GAP-07`)

- **Hardcoded syllabus denominator (`ParentPortal.tsx:1368-1370`):**
  `{parentOverview?.counts?.MASTERED ?? 0} / {Object.values(parentOverview?.counts || {}).reduce(...) || 126} Nodes`
  — when `parentOverview` is loading or counts sum to `0`, the UI displays a **hardcoded `126` Nodes** as if it were the child's real syllabus size.
- **Broken `subject_breakdown` rendering (`ParentPortal.tsx:1513-1535`):**
  - Backend `WeeklyReport.subject_breakdown` is a **JSON object/map** `{ "Physics": {"hours": 2.0, "score": 65.0} }` (`parent_models.py:70-73`).
  - Web treats it as an **array**: `(parentWeekly?.subject_breakdown || []).length > 0` and `.map((s) => ... s.subject ...)`.
  - On a plain object, `.length` is `undefined` (falsy), so the card **always renders the empty state** even if data were present (and `PAR08-GAP-01` keeps it empty anyway). Flutter (`weekly_report_page.dart:280`) correctly uses `.entries.map`.

### C.5 Existing Flutter Activity Surfaces

- **Dashboard metric tiles (`parent_dashboard_page.dart:284-319`):** `Streak` (`state.currentStreak`), `Studied Today` (`state.hoursToday`), `This Week` (`state.hoursWeek`) — all fed by `ChildDashboard` (`0` / `0.0` due to `PAR09-GAP-01/02`).
- **`lastActive` dead state (`parent_dashboard_controller.dart:29, 57, 235`):** Parsed from `ChildDashboard.lastActive` into `ParentDashboardUiState.lastActive`, but **never rendered** anywhere in `parent_dashboard_page.dart`.
- **`WeeklyReportPage`:** Shows `Attendance: X%` as a subtitle under Average Score (`weekly_report_page.dart:249-251`); always `0%` (`PAR08-GAP-01`).
- **No Activity Timeline screen or provider** exists in Flutter.

### C.6 Target Activity Aggregation Flow

```mermaid
flowchart LR
    subgraph Sources["Real Student Activity Sources (existing)"]
        L["children/{id}.last_login<br/>(login_service.py)"]
        S["schedules/{sid}/progress/{day}<br/>(ProgressTracker: total_time_spent, status)"]
        T["diagnostic_tests/{tid}<br/>(start_date, submission_time, results)"]
        H["hermes_usage/{id}_{date}<br/>(chat_turns, quiz_attempts)"]
        M["micro_states<br/>(topic mastery / Concept Walls)"]
    end

    subgraph Backend["FastAPI Activity Aggregation [FIX PAR09-GAP-01..06]"]
        A["ActivityService.get_daily_activity(childId, date)"]
        ST["Unified Streak Calculator<br/>(active day = any real study signal;<br/>decays on read in Asia/Kolkata)"]
        F["Honest Attention Flags<br/>(checks ALL activity sources +<br/>schedule due tasks + Concept Walls)"]
        N["Missed-Day Alert Dispatcher<br/>(consumes missed_days_alert via cron)"]
    end

    subgraph Clients["Parent Clients"]
        D["Dashboard Cards<br/>(real Last Active, Streak, Hours)"]
        TL["Activity Timeline Screen<br/>(/parent/activity?child_id=)"]
        AC["Actionable Attention Cards<br/>(Study Schedule / Hermes / Send Reminder)"]
    end

    L & S & T & H & M --> A
    A --> ST & F
    F --> N
    ST --> D
    A --> TL
    F --> AC
```

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Last Active Indicator | Show when the child last studied or logged in | View Parent Dashboard | Real latest timestamp across logins, study logs, tests & Hermes; "Never active" if none | **Broken — fabricates `now` (P1)** | `GET /api/parent/dashboard/{child_id}` (should use shared activity aggregator) | Student self / linked Parent | Defaults to `datetime.utcnow()`; Web falls back to `'Today'`; Flutter never renders `lastActive` (`PAR09-GAP-01`) |
| Consistency Streak | Consecutive active study days | View Dashboard streak card | One unified streak across study logs, tests & Hermes; expires after a missed day | **Broken (P1)** | `ChildDashboard.current_streak` / `hermes_gamification.streak_days` | Linked Parent | Dead `0` masks Hermes streak (`PAR09-GAP-02`); Hermes streak never decays on read (`PAR09-GAP-03`) |
| Study Hours (Today / Week) | Actual time spent studying | View Dashboard & Weekly Report | Sum of real `schedules/{id}/progress.total_time_spent` + timed sessions | **Broken (P1)** | `GET /api/parent/dashboard/{child_id}`, `/reports/weekly/{child_id}` | Linked Parent | Reads unwritten top-level `progress` → `0.0h` (`PAR09-GAP-01`, `PAR08-GAP-01`); partial progress `500` (`PAR09-GAP-06`) |
| Daily Activity Timeline | Day-by-day feed of logins, tasks, tests & mentor practice | Open `Activity` tab / screen | Chronological per-day summary & event list with empty/rest states | **Not implemented (P2)** | **PROPOSED** `GET /api/parent/activity/{child_id}?start=&end=` (not in backend today) | Linked Parent | No backend endpoint or UI on Web/Flutter (`PAR09-GAP-06`) |
| Weekly Attendance / Active Days | Active study days out of 7 | View Weekly Report & AI Weekly | Real active-day ratio (not raw `progress` count) | **Broken on basic report (P1)** | `GET /api/parent/reports/weekly/{child_id}`, `GET /api/hermes/parent/weekly` | Free basic / Premium Hermes | Basic report always `0%` (`PAR08-GAP-01`); Hermes counts only chat/quiz (`PAR09-GAP-04`) |
| Attention Flags | Alerts for inactivity, streak risk & Concept Walls | View Dashboard attention banners | Accurate flags across all activity; working CTA to the relevant screen/action | **Broken / misleading (P1)** | `GET /api/hermes/parent/overview` | Parent role + linked child | Ignores non-Hermes study; false "Daily Dose" copy; Web no-op/wrong links; Flutter no buttons (`PAR09-GAP-04`) |
| Send Reminder to Child | Nudge child to complete today's study | Tap `Send Reminder` on streak-at-risk card | Delivers in-app/email reminder & records timestamp | **UI-only no-op (P1)** | **Not implemented** (no reminder endpoint exists) | Parent (linked child) | Web button just reloads `/parent/dashboard` (`PAR09-GAP-04`) |
| Missed Days Alert | Notify parent when child misses study days | Toggle `Missed Days Alert` in Settings | Scheduled job checks `missed_days_alert` and notifies parent | **Backend not implemented (P1)** | `notification_settings/{parent_id}.missed_days_alert` (stored only) | Parent self | Preference saved but never read by any job/service (`PAR09-GAP-05`) |
| Syllabus Nodes & Subject Breakdown | Mastered nodes count & weekly subject hours/scores | View Web Overview | Real total nodes from `counts`; subject rows from `subject_breakdown` map | **Broken on Web (P2)** | `/api/hermes/parent/overview`, `/api/parent/reports/weekly/{id}` | Linked Parent | Hardcoded `\|\| 126` fallback; `.map` over dict (`PAR09-GAP-07`) |

---

## E. Screen-by-Screen Documentation

### E.1 Parent Dashboard — Activity & Consistency Section (`/parent/dashboard`)
*(Existing: Web `ParentPortal.tsx` `overview` tab `:1340-1511`; Flutter `parent_dashboard_page.dart:136-146, 284-319, 1407-1484`.)*

1. **Screen name & purpose:** Show honest at-a-glance activity status for the selected child and surface actionable attention flags.
2. **Entry point:** Parent login → Dashboard; child switcher updates all activity cards atomically.
3. **Navigation destinations:**
   - Tap `Consistency Streak` / `Activity` → `/parent/activity?child_id={childId}` (proposed timeline, §E.2).
   - `streak_at_risk` / `inactive_48h` → **`View Study Schedule`** → `/parent/schedule/{childId}` (`PAR-12`), plus **`Send Reminder`** (once backend endpoint exists).
   - `concept_wall_active` → **`View Mentor Progress`** → `/parent/children/{childId}/academics` or Hermes topic detail (`PAR-05` / `PAR-11`).
4. **UI layout (Light Lavender Luxury):**
   - **Activity summary strip (4 glass tiles):**
     - `Last Active`: relative + absolute time (`Today, 4:35 PM` / `Yesterday` / `3 days ago` / **`Not active yet`** when `null` — never default to `now`).
     - `Consistency Streak`: `{unifiedStreak} Days` with flame icon + tooltip defining an active day (*"Any day with completed study tasks, a test attempt, or mentor practice"*).
     - `Studied Today`: `{hoursToday.toStringAsFixed(1)} hrs` + tasks completed (`2/4 tasks`).
     - `This Week`: `{hoursWeek} hrs` · `{activeDays}/7 active days`.
   - **Syllabus Mastered tile:** `{counts.MASTERED} / {sum(counts)} Nodes` — show skeleton while loading; **remove `|| 126`** (`PAR09-GAP-07`).
   - **Attention flags list:** Cards with icon, honest title/message, and working primary/secondary actions (`Navigate` via router, never `window.location.href` reload).
5. **Buttons & actions:** Refresh, child switcher, card tap → timeline, `View Study Schedule`, `View Mentor Progress`, `Send Reminder` (disabled with *"Coming soon"* or hidden until backend exists — never a fake reload).
6. **Forms & validation rules:** None (read-only monitoring).
7. **Loading / empty / error / success states:**
   - Loading: 4-tile skeleton + flag skeleton (do not flash `0 Days` / `0 / 126 Nodes` before data arrives).
   - Empty (newly linked child, no activity): `Last Active: Not active yet`, `Streak: 0 Days`, `Hours: 0.0 hrs`, friendly *"Activity will appear once {name} completes their first study task or test."*
   - Error: inline retry banner; keep last-known data only with an honest *"Couldn't refresh"* timestamp.
   - Success: real timestamps, unified streak, and accurate flags.
8. **Responsive & accessibility:**
   - Phone: 2×2 metric grid; attention cards stack vertically with full-width ≥48 dp action buttons.
   - Tablet (`≥900 dp`): 4-column metric row.
   - `Semantics(liveRegion: true)` on attention-flag count; relative timestamps include full date/time in semantic label.
9. **API calls triggered:**
   - `GET /api/parent/dashboard/{childId}` (once backend fixes `last_active`, hours & streak — `PAR09-GAP-01/02`).
   - `GET /api/hermes/parent/overview?child_id={childId}` (after backend fixes streak decay & all-source flags — `PAR09-GAP-03/04`).
   - Proposed consolidation: `GET /api/parent/activity/{childId}/summary` returning `{ last_active, current_streak, hours_today, hours_week, active_days_week, attention_flags }` so Dashboard doesn't merge two inconsistent payloads client-side.
10. **Permissions:** Linked Parent JWT.

### E.2 Proposed `ChildActivityTimelinePage` (`/parent/activity?child_id={childId}`)
*(Not implemented today — specified here as the Flutter target for `PAR09-GAP-06`; requires a new read-only backend aggregation endpoint, **no duplicate writes**.)*

1. **Screen name & purpose:** Day-by-day attendance/activity register and chronological event feed for one linked child.
2. **Entry point:** Dashboard `Last Active` / `Streak` tile tap; `Weekly Report` → `View Daily Activity`.
3. **Navigation destinations:** Tap a test event → `/parent/results/detail/{analyticsId}` (`PAR-07`); tap a schedule day → `/schedule/day/{scheduleId}/{dayNumber}` (`PAR-12`); Back → Dashboard.
4. **UI layout:**
   - Header: child name + date-range selector (`This Week`, `Last 7 Days`, `Last 30 Days`, custom range).
   - **Attendance calendar strip / month grid:** Color-coded days — `Active (study + test)`, `Partial`, `Rest / No activity`, `Future` (never mark future days as missed).
   - **Day summary cards (newest first):**
     - Date header + `Active` / `No activity` pill + total study hours.
     - Event rows with icons:
       - `Schedule check-in`: `{completedTopics}/{totalTopics} tasks · {total_time_spent}h` (`completed` / `partial` / `skipped`).
       - `Diagnostic / CBT test`: `{examType} · {percentage}% · {duration}`.
       - `Hermes practice`: `{chat_turns} mentor turns · {quiz_attempts} quizzes · +{xp} XP`.
       - `Mastery`: `{topic} mastered` / `Concept Wall cleared`.
       - `Login` (secondary/subtle): `Signed in at {time}` (login alone does **not** count as study attendance).
   - `Load More` / pagination for older days.
5. **Buttons & actions:** Range chips, refresh, `Load More`, event navigation, `Send Reminder` (only on missed scheduled days once backend supports it).
6. **Forms & validation rules:** Custom range `start_date <= end_date`, max span 90 days per query.
7. **Loading / empty / error / success states:**
   - Skeleton day cards; empty state *"No activity recorded in this period."*; error state with Retry.
8. **Responsive & accessibility:**
   - Phone: vertical timeline; calendar grid horizontally scrollable or 7-column compact strip.
   - Tablet: two-pane (mini calendar + day stats left, event feed right).
   - Calendar cells expose `Semantics(label: '15 December 2026: Active, 2.5 hours studied, 1 test completed')`.
9. **API calls triggered:** **PROPOSED — NOT IMPLEMENTED:** `GET /api/parent/activity/{childId}?start_date=YYYY-MM-DD&end_date=YYYY-MM-DD&limit=30&offset=0` (aggregates existing `schedules/{id}/progress`, `diagnostic_tests`, `hermes_usage`, `hermes_gamification` read-only; **do not create a duplicate activity-write pipeline**).
10. **Permissions:** Linked Parent JWT (or Student self for own timeline).

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. No direct client Firestore access is permitted (`firestore.rules:11-17`).

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/parent/dashboard/{child_id}` | Student self / linked Parent | Path: `child_id*` | — | `200` → `ChildDashboard` (**currently `last_active = utcnow()`, `current_streak = 0`, hours `0.0` — `PAR09-GAP-01/02`**) | `401`, `403`, `404`, `500` | Dashboard activity tiles | `ErrorState` + Retry; never substitute `now` client-side |
| `GET` | `/api/hermes/parent/overview` | **Parent role only** + linked child | Query: `child_id?` | — | `200` → `ParentOverview` (`streak_days` **stale if inactive** `PAR09-GAP-03`; `attention_flags` **Hermes-only** `PAR09-GAP-04`) | `401`, `403`, `500` | Attention flags & streak fallback | Non-fatal banner; do not show false flags as fact until fixed |
| `GET` | `/api/hermes/gamification` | **Student role only** + self | Query: `child_id?` | — | `200` → `GamificationState { xp, streak_days, last_active_date, counters, badges }` | `401`, `403` (Parent `403`) | Student home; source for parent overview | Parent cannot call directly (`_require_student_role`, `hermes_router.py:455`) |
| `POST` | `/api/schedule/progress/update` | Student self / linked Parent (`verify_schedule_access`) | Body `ProgressUpdate` | `{ schedule_id*, day_number* (>0), update_date, status, topics_completed[{topic, time_spent, completion_percentage, notes}], total_time_spent, completion_percentage, next_day_adjustments[] }` | `200` → `ProgressUpdate` (**partial `0<pct<100` currently `500` — `PAR09-GAP-06` / `STU15`**) | `400`, `401`, `403`, `404`, `500` | Student schedule day check-in | Parent UI is read-only; surface honest error |
| `GET` | `/api/parent/notifications/settings` | Parent self | Query: `parent_id?` | — | `200` → `NotificationSettings` (incl. `missed_days_alert`, **never consumed by backend** `PAR09-GAP-05`) | `401`, `403` | Settings (`PAR-13`) | See `PAR-13` |
| `PUT` | `/api/parent/notifications/settings` | Parent self | Body `NotificationSettings` | `{ parent_id*, missed_days_alert: bool, ... }` | `200` → saved `NotificationSettings` (**stored only; no alert job**) | `401`, `403`, `422` | Settings (`PAR-13`) | Label honestly until dispatcher exists |
| `POST` | `/api/parent/children/{child_id}/remind` | — | — | — | **NOT IMPLEMENTED** (Web `Send Reminder` button just reloads `/parent/dashboard`) | — | Attention flag CTA | Hide/disable button until real endpoint + delivery exist |
| `GET` | `/api/parent/activity/{child_id}` | — | — | — | **PROPOSED — NOT IMPLEMENTED** (unified read-only timeline) | — | `ChildActivityTimelinePage` | Do not invent client-side fake events |

### Actual JSON Schemas

**`GET /api/parent/dashboard/{child_id}` → `200` (`ChildDashboard`, `parent_models.py:16-55`):**
```json
{
  "child_id": "child_abc123",
  "child_name": "Aarav Sharma",
  "overall_progress": 0.0,
  "current_streak": 0,
  "hours_studied_today": 0.0,
  "hours_studied_week": 0.0,
  "schedule_status": "on_track",
  "days_until_exam": 45,
  "weak_areas": [],
  "upcoming_tasks": [],
  "recent_test_score": null,
  "last_active": "2026-12-15T14:22:10.123456"
}
```
*(**Confirmed bug `PAR09-GAP-01`:** `last_active` equals the moment of the HTTP request even if the student has never logged in; `current_streak` and hours are always `0` because top-level `progress` is empty.)*

**`GET /api/hermes/parent/overview` → `200` (`ParentOverview`, `hermes_models.py:238-251`):**
```json
{
  "child_id": "child_abc123",
  "window_days": 7,
  "active_days": 1,
  "chat_turns": 3,
  "quiz_attempts": 1,
  "completion_pct": 42.0,
  "counts": {"UNTOUCHED": 30, "LEARNING": 20, "MASTERED": 15},
  "locked_topics": ["Rotational Motion"],
  "streak_days": 7,
  "xp": 240,
  "badges": ["first_steps", "streak_7"],
  "attention_flags": ["inactive_48h", "streak_at_risk", "concept_wall_active"],
  "plan": "premium"
}
```
*(**Confirmed bug `PAR09-GAP-03`:** `streak_days: 7` persists indefinitely during inactivity until the next `award_activity` call.)*

**`schedules/{schedule_id}/progress/{day_number}` (`ProgressUpdate`, `schedule_models.py:590+`):**
```json
{
  "schedule_id": "sched_123",
  "day_number": 4,
  "update_date": "2026-12-15",
  "status": "completed",
  "topics_completed": [
    {"topic": "Rotational Motion", "time_spent": 1.5, "completion_percentage": 100.0, "notes": "Solved 10 PYQs"}
  ],
  "total_time_spent": 2.5,
  "completion_percentage": 100.0,
  "next_day_adjustments": []
}
```
*(This is the real study-hours source that `ParentDashboardService` should read instead of top-level `progress`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client reads/writes. All aggregation must run in FastAPI with `authorize_student_target` / `_enforce_child_ownership`.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `children` | `{child_id}` | `child_id`, `parent_id`, `name`, `last_login` (Firestore timestamp, set on child login `login_service.py:864-866`), `created_at` | Written on child login; read by `ParentDashboardService` (but **`last_login` ignored!**) | Login ≠ study activity; use only as a fallback "last seen" signal, never as study hours |
| `schedules` | `{schedule_id}` | `student_id`, `status` (`active\|paused\|completed\|abandoned`), `days[]` (`schedule_date`, `status`, `completed`, `completion_percentage`, `topics[]{topic, subject, estimated_hours, time_spent, completion_notes}`), `completion_percentage` | Written by schedule generator & `ProgressTracker.update_daily_progress` | `DayStatus.IN_PROGRESS` missing → partial updates `500` (`PAR09-GAP-06`) |
| `schedules/{schedule_id}/progress` | `{day_number}` | `schedule_id`, `day_number`, `update_date`, `status`, `topics_completed[]`, `total_time_spent` (hours), `completion_percentage`, `next_day_adjustments[]` | Written by `save_progress_to_firestore` (`progress_tracker.py:86, 353`); **never read by ParentDashboardService** | **Canonical study-hours & daily check-in store** (`PAR09-GAP-01`) |
| `progress` (top-level) | auto / legacy | `student_id`, `date`, `timestamp`, `hours_studied`, `topics_completed[]` | Read by `ParentDashboardService` (`:101, 222`); **no production writer** | Dead collection causing zero hours/streak/attendance & fabricated `last_active` |
| `hermes_usage` | `{child_id}_{YYYY-MM-DD}` | `chat_turns` (int), `quiz_attempts` (int), token/cost counters | Written on Hermes chat & mastery quiz; read by insights & summaries | Only Hermes activity; server-local date keys |
| `hermes_gamification` | `{child_id}` | `xp` (int), `streak_days` (int), `last_active_date` (`YYYY-MM-DD`), `counters{chat_turns, quiz_attempts, quiz_passes, masteries, walls_cleared}`, `badges[]`, `updated_at` | Written by `award_activity`; read verbatim by `get_state` | **Streak never decays on read (`PAR09-GAP-03`)**; diagnostic/schedule activity doesn't award XP |
| `diagnostic_tests` | `{test_id}` | `student_id`, `start_date`, `submission_time`, `status`, `results` | Written by `/start` & `/submit` (`PAR-07`) | Real assessment activity; ignored by attendance/streak |
| `notification_settings` | `{parent_id}` | `missed_days_alert` (bool), `daily_summary`, `weekly_report`, `email_notifications`, etc. | Written/read by settings endpoints; **never read by any alert job** | Dead `missed_days_alert` toggle (`PAR09-GAP-05`) |
| `progress` / attendance register / reminders | — | — | **Do not exist** as dedicated attendance or reminder collections | **PROPOSED ONLY** if reminder/audit persistence is approved later |

- **Local device state (Flutter):** `ParentDashboardUiState` caches `currentStreak`, `hoursToday`, `hoursWeek`, `lastActive` (unused), `attentionFlags`, and `lockedTopics` in memory. No offline timeline cache exists.

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR09-GAP-01`–`06`):**
  1. **Create a single read-only `ActivityAggregationService` (`PAR09-GAP-01`):**
     - Gather activity for a child across `schedules` (+ `schedules/{id}/progress`), `diagnostic_tests`, `hermes_usage`, `hermes_gamification`, and `children.last_login`.
     - Compute `last_study_active_at` (latest real study/test/Hermes event; `None` if never active) and `last_login_at` separately.
     - Change `ChildDashboard.last_active` (`parent_models.py:30`) to `Optional[datetime] = None` and populate from `ActivityAggregationService` — **remove `datetime.utcnow()` fallback**.
     - Compute `hours_studied_today` and `hours_studied_week` from `schedules/{id}/progress.total_time_spent` (keyed by `update_date` in `Asia/Kolkata`) plus any verified timed-session source.
  2. **Unify & decay streaks (`PAR09-GAP-02`, `PAR09-GAP-03`):**
     - Define one server-side rule: an **active study day** = any day with a schedule progress log (`total_time_spent > 0` or `completion_percentage > 0`), a started/submitted test, or Hermes chat/quiz/mastery.
     - Compute `current_streak` dynamically on read by walking back from today (or yesterday if today has no activity yet, per product decision) — never return a stale stored streak without checking `last_active_date`.
     - Make Web & Flutter read the single `current_streak` field (eliminating the `0 ?? streak_days` trap).
  3. **Fix attention flags & partial progress (`PAR09-GAP-04`, `PAR09-GAP-06`):**
     - Base `inactive_48h` and `streak_at_risk` on **all** study signals, and only emit `streak_at_risk` when the child actually has an active streak (`>= 2` or `>= 3`) and pending study tasks today.
     - Add the missing `DayStatus.IN_PROGRESS` enum value (coordinated with `STU-15`) so partial schedule check-ins stop returning `500`.
     - Expose structured flag metadata `{ code, topic?, scheduled_day? }` or keep codes stable and map them to correct routes client-side.
  4. **Wire or honestly label `missed_days_alert` (`PAR09-GAP-05`):** Add a scheduled job (alongside `generate_hermes_summaries.py`, `PAR08-GAP-08`) that checks `notification_settings` where `missed_days_alert == true` and sends email/in-app alerts after 2 missed active-study days; until deployed, label the toggle accurately in Settings (`PAR-13`).
  5. **Add read-only timeline endpoint (only if approved, `PAR09-GAP-06`):** `GET /api/parent/activity/{child_id}?start_date=&end_date=&limit=&offset=` backed by `ActivityAggregationService` (no new write pipeline). If a real `Send Reminder` feature is approved, add `POST /api/parent/children/{child_id}/remind` with rate limiting and notification dispatch.
- **Flutter DTOs, state & UI (`PAR09-GAP-01`–`07`):**
  - Make `ChildDashboard.lastActive` nullable (already `String?`) and render it on Dashboard (`Last Active: Not active yet` when `null`).
  - Remove `?? parentOverview?.streak_days` workarounds once backend returns unified `current_streak`; until then, prefer `max(currentStreak, overviewStreak)` only as a temporary display guard — **never ship that instead of fixing the backend**.
  - Update `_AttentionFlagCard` copy (remove false "Daily Dose" claim unless Daily Dose completion is actually checked) and add working action buttons using `context.push`:
    - `streak_at_risk` / `inactive_48h` → `AppRoutes.parentSchedulePath(childId)` (`PAR-12`).
    - `concept_wall_active` → Academic Overview / Hermes progress (`PAR-05` / `PAR-11`).
  - Build `ChildActivityTimelinePage` (`/parent/activity?child_id=`) once the backend timeline endpoint exists; register route in `routes.dart` / `app_router.dart` with linked-parent guard.
- **Web parity fixes (`PAR09-GAP-01`–`07`):**
  - `ParentPortal.tsx:1356`: remove dead `current_streak` masking; `:1369`: remove `|| 126`; `:1468`: render `Not active yet` when `last_active` is null; `:1502`: replace `window.location.href` with `navigate()` and point to study schedule / Hermes progress; hide `Send Reminder` until implemented.
  - `ParentPortal.tsx:1515`: convert `Object.entries(parentWeekly.subject_breakdown)` into rows (`{subject, hours, score}`) instead of `.map` over a dict.
  - Re-theme overview activity cards and attention banners to Light Lavender glass (`PAR09-GAP-08`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend activity aggregator (P1):** Implement `ActivityAggregationService` reading `schedules/{id}/progress`, `diagnostic_tests`, `hermes_usage`, `hermes_gamification`, `children.last_login`; make `ChildDashboard.last_active` nullable and remove `utcnow()` fallback (`PAR09-GAP-01`) | Honest `last_active` (`null` if never active), real today/week study hours | `PAR-02`, `PAR-07`, `STU-15`, `STU-16` |
| 2 | **Backend streak & partial-progress fixes (P1):** Compute unified streak on read in `Asia/Kolkata` with proper decay (`PAR09-GAP-02/03`); add `DayStatus.IN_PROGRESS` so partial check-ins succeed (`PAR09-GAP-06`, `STU15`) | Consistent, expiring streak across Web & Flutter; partial study days log without `500` | Step 1, `STU-15` |
| 3 | **Backend attention flags & missed-day job (P1):** Base flags on all activity sources (`PAR09-GAP-04`); consume `missed_days_alert` in a scheduled dispatcher or mark the setting honestly (`PAR09-GAP-05`) | Accurate flags; missed-day alerts actually fire when enabled | Steps 1–2, `PAR08-GAP-08` |
| 4 | **Backend timeline endpoint (P2, if approved):** Add `GET /api/parent/activity/{child_id}` with date-range validation & pagination; optionally `POST .../remind` with rate limit | Real day-by-day activity feed & working reminder action | Steps 1–3 |
| 5 | **Flutter Dashboard fixes:** Render `lastActive` (`Not active yet` on null), unified `currentStreak`, real hours; fix `_AttentionFlagCard` copy & add `context.push` actions to Study Schedule / Academic Overview (`PAR09-GAP-01`–`04`) | Honest, actionable Flutter Dashboard activity section | Steps 1–3 |
| 6 | **Flutter Activity Timeline screen:** Add DTOs, data source, repository, Riverpod controller, `/parent/activity` route & `ChildActivityTimelinePage` (calendar strip + event feed + pagination) (`PAR09-GAP-06`) | Parents can inspect day-by-day attendance & activity on mobile | Step 4 |
| 7 | **Web parity & theme:** Fix `0 ??` streak, remove `\|\| 126`, fix `last_active` fallback, convert `subject_breakdown` dict via `Object.entries`, use `navigate()` with correct routes, re-theme to Light Lavender (`PAR09-GAP-01`–`08`) | Web & Flutter show identical, honest activity data | Steps 1–4, Phase 5 theme |
| 8 | **Execute full test matrix (§J)** on isolated active/inactive/never-logged-in students + separate test Firestore project | All §J criteria pass | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Newly linked child who has **never logged in or studied** | **No fabricated activity (P1)** | `GET /api/parent/dashboard/{id}` returns `last_active: null`, `current_streak: 0`, `hours: 0.0`; Web & Flutter display *"Not active yet"* — never today's date (`PAR09-GAP-01`) |
| Child logged in yesterday (`children.last_login`) but did no study; takes a 40-min diagnostic today | **Real last-active source** | `last_active` reflects today's test submission (not login-only, not `utcnow()` on dashboard refresh) (`PAR09-GAP-01`) |
| Child has `hermes_gamification.streak_days = 5` and logs 2h via `POST /api/schedule/progress/update` today | **Streak unmasking (P1)** | Dashboard `current_streak >= 5` (not masked to `0`); `hours_studied_today = 2.0` (`PAR09-GAP-01/02`) |
| Child had a 5-day Hermes streak ending 4 days ago and has done nothing since | **Streak decay on read (P1)** | Both `/api/hermes/parent/overview` and `/api/parent/dashboard/{id}` report `current_streak: 0` (or `streak_at_risk` only if yesterday was still within window) — never stale `5` (`PAR09-GAP-03`) |
| Child completes 4h of schedule study + 1 diagnostic today, 0 Hermes chat/quiz; same yesterday | **All-source activity flags (P1)** | `inactive_48h` is **not** raised; UI never claims "Daily Dose not completed" unless Daily Dose was actually checked (`PAR09-GAP-04`) |
| Tap `streak_at_risk` / `inactive_48h` action on Web & Flutter | **Working navigation (P1)** | Navigates via router to `/parent/schedule/{childId}` (no full-page reload, no `/parent/schedule-test` misroute); Flutter card has a working ≥48 dp action button (`PAR09-GAP-04`) |
| Tap `concept_wall_active` action | **Correct deep link** | Opens Hermes / Academic Overview with the locked topic visible (not generic `/parent/results`) |
| Submit `POST /api/schedule/progress/update` with `completion_percentage: 50` | **Partial progress regression (P1)** | Returns `200` with `DayStatus.IN_PROGRESS` persisted — not `500` (`PAR09-GAP-06`, `STU15`) |
| Enable `missed_days_alert`; child misses 2 scheduled study days | **Missed-day dispatcher (P1)** | Scheduled job reads `notification_settings`, sends one alert per missed-day episode, and respects opt-out (`missed_days_alert: false` sends nothing) (`PAR09-GAP-05`) |
| Web Overview with `parentOverview.counts = {MASTERED: 15, LEARNING: 20, UNTOUCHED: 30}` and `subject_breakdown = {"Physics": {"hours": 2.0, "score": 65.0}}` | **Web rendering (P2)** | Shows `15 / 65 Nodes` (never `126` when loading/empty); Subject Breakdown renders `Physics · 2.0 hrs · Score: 65%` (`PAR09-GAP-07`) |
| Open `ChildActivityTimelinePage` for 14-day range with mixed active/rest days | **Timeline (P2)** | Calendar marks active/rest/partial days accurately; future days never marked "missed"; events deep-link to test report & schedule day |
| Parent A requests Dashboard / Overview / Timeline for Child B | **BOLA / RBAC** | `403 Forbidden`; no activity timestamps or flags leaked |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | 2×2 metric grid without overflow; calendar cells announce date + activity summary; no dark `slate-900` cards on Web (`PAR09-GAP-08`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR09-GAP-01 (P1 — Fabricated `last_active = datetime.utcnow()` & wrong `progress` collection):**
   - **Evidence:** `ParentDashboardService.get_child_dashboard` (`parent_dashboard_service.py:100-108, 167-172`) reads top-level `progress` (no production writer) and defaults `last_active` to `datetime.utcnow()`; `ChildDashboard.last_active` (`parent_models.py:30`) is a required `datetime`. Web `ParentPortal.tsx:1468` also falls back to `'Today'`. Real study hours live in `schedules/{schedule_id}/progress/{day}` (`progress_tracker.py:86, 353`), and `children/{child_id}.last_login` (`login_service.py:864-866`) is ignored. Flutter parses `lastActive` into state (`parent_dashboard_controller.dart:235`) but never renders it.
   - **Impact:** Every child appears active "today" with `0.0h` studied; parents cannot tell whether their child is actually studying.
2. **PAR09-GAP-02 (P1 — Dead `0` streak masks real Hermes streak & fragmented streak rules):**
   - **Evidence:** `ParentPortal.tsx:1356` uses `childDashboard?.current_streak ?? parentOverview?.streak_days ?? 0`; `current_streak` is `0` (non-null) from `_calculate_streak` over empty `progress` (`:333-359`), so `??` never falls back. Flutter renders `state.currentStreak` directly (`parent_dashboard_page.dart:288`). `HermesGamificationService.award_activity` is only called from Hermes chat and mastery quizzes (`hermes_agent_service.py:405`, `micro_topic_service.py:364-370`), never from diagnostic tests or schedule check-ins.
   - **Impact:** Real consistency streaks are hidden as `0 Days Active`, and non-Hermes study never builds a streak.
3. **PAR09-GAP-03 (P1 — Stored Hermes streak never decays on read):**
   - **Evidence:** `HermesGamificationService.get_state` (`hermes_gamification_service.py:118-126`) returns stored `streak_days` verbatim; `next_streak` (`:61-80`) only runs inside `award_activity` (`:139`). Dates use server-local `datetime.now()` (`:137`).
   - **Impact:** Inactive students retain stale streaks indefinitely in `/api/hermes/parent/overview` and `/api/hermes/parent/weekly`.
4. **PAR09-GAP-04 (P1 — Attention flags blind to non-Hermes study, false "Daily Dose" copy & broken/no-op actions):**
   - **Evidence:** `build_attention_flags` (`hermes_insights_service.py:78-94`) checks only `hermes_usage` chat/quiz turns. Web (`ParentPortal.tsx:60-67`) and Flutter (`parent_dashboard_page.dart:1422-1426`) claim `streak_at_risk` means "Daily Dose sprint not completed". Web actions (`ParentPortal.tsx:49-88, 1502`) use `window.location.href`: `Send Reminder` → `/parent/dashboard` (no reminder sent), `Review Schedule` → `/parent/schedule-test` (wrong feature), `View Mentor Progress` → `/parent/results` (wrong feature). Flutter `_AttentionFlagCard` (`:1407-1484`) has no action button.
   - **Impact:** False inactivity alarms for active students and dead-end alerts that parents cannot act on.
5. **PAR09-GAP-05 (P1 — `missed_days_alert` notification preference is dead):**
   - **Evidence:** `NotificationSettings.missed_days_alert` (`parent_models.py:154`) is persisted via `PUT /api/parent/notifications/settings` (`parent_dashboard_service.py:404-422`) and toggled in `ParentPortal.tsx:2174`, but no backend code ever reads `missed_days_alert` or dispatches missed-day notifications.
   - **Impact:** Parents who enable missed-day alerts receive nothing.
6. **PAR09-GAP-06 (P2 — Partial schedule progress `500` & no unified activity timeline):**
   - **Evidence:** `ProgressTracker.update_daily_progress` (`progress_tracker.py:333-335`) references missing `DayStatus.IN_PROGRESS` (`STU15` confirmed gap), so partial-day check-ins fail with `500`. Neither backend, Web, nor Flutter provides a unified day-by-day activity/attendance timeline; no attendance register or heartbeat exists.
   - **Impact:** Partial study sessions aren't recorded, and parents cannot inspect daily activity history.
7. **PAR09-GAP-07 (P2 — Web hardcoded `126` syllabus nodes & broken `subject_breakdown` map rendering):**
   - **Evidence:** `ParentPortal.tsx:1369` uses `...reduce(...) || 126`; `:1515-1531` checks `(parentWeekly?.subject_breakdown || []).length` and calls `.map((s) => s.subject)` on a `Dict[str, Dict[str, float]]` (`parent_models.py:70-73`), where `.length` is `undefined`.
   - **Impact:** Fabricated syllabus size while loading/empty, and a permanently empty "Weekly Subject-Wise Mastery Breakdown" card on Web.
8. **PAR09-GAP-08 (P3 — Dark web activity styling & missing activity tests):**
   - **Evidence:** Web overview cards/attention banners use `bg-slate-900`, `bg-slate-950`, `text-white` (`ParentPortal.tsx:1340-1535`). No backend or Flutter tests cover `last_active` honesty, streak decay, all-source flags, `missed_days_alert` dispatch, or `subject_breakdown` map rendering.

### Recommendations (Not Confirmed Bugs)
- **Distinguish "Signed in" from "Studied":** Keep `last_login_at` as a secondary security/engagement detail and make `last_study_active_at` the primary parent-facing "Last Active" metric so opening the app without studying doesn't look like completed attendance.
- **Avoid a heavy event-sourcing rewrite:** Build the timeline as a **read-time projection** over existing `schedules/{id}/progress`, `diagnostic_tests`, and `hermes_usage` documents first; only introduce a dedicated `activity_events` collection if query volume/latency proves the need.
- **Grace period for streaks:** Product should decide whether streaks break at midnight IST or allow a 1-day "grace/rest token" — document the chosen rule in `STU-16` and keep Web/Flutter copy identical.
- **Rate-limit parent reminders:** If `Send Reminder` is implemented, cap at e.g. 1 reminder per child per 4 hours and log delivery status honestly (email vs. in-app) per `GAP-051`.
