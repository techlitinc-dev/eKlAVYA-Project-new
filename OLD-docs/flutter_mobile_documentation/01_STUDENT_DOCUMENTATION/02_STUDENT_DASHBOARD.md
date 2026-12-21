# Student Module — Dashboard (Home Hub)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Dashboard / Home Hub (`Diagnostic Tests` summary, Daily Dose, Consistency Heatmap, League, Study Plan) |
| **Persona** | Student |
| **Module ID** | `STU-02` |
| **Priority** | **P0** |
| **Dependencies** | `STU-00` (`00_STUDENT_OVERVIEW.md`), `STU-01` (`01_STUDENT_AUTHENTICATION.md`); downstream links to `STU-09` (Diagnostic Tests), `STU-11` (Results), `STU-15` (Study Plan), `STU-16` (Hermes), `STU-18` (Subscription) |
| **Current implementation status** | **Web:** Fully implemented · **Backend:** Fully implemented · **Flutter:** **Partially implemented** (all 7 slices wired & isolated; **null exam-date countdown bug**, **hardcoded Daily Dose `timeTaken = 45`**, missing stat tiles & Predicted Score card, dark theme) |
| **Source files analysed** | `Frontend_Website/src/pages/student/StudentDashboard.tsx`, `Backend/routers/{hermes,marks,diagnostic_test,analytics,schedule}_router.py`, `Backend/models/hermes_models.py`, `Backend/services/{hermes_insights_service,rfc_notebook_assignment_service}.py`, `Android_App/lib/features/child/presentation/pages/child_dashboard_page.dart`, `Android_App/lib/features/child/presentation/controllers/child_dashboard_controller.dart`, `Android_App/lib/features/child/presentation/widgets/dashboard_habit_widgets.dart`, `Android_App/lib/features/child/data/datasources/child_home_remote_data_source.dart`, `Android_App/lib/features/child/data/repositories/child_home_repository_impl.dart`, `Android_App/lib/features/child/data/dto/{child_home_dtos,dashboard_habit_dtos}.dart` |

---

## B. Module Purpose

- **Why it exists:** Gives the student a single, honest home screen answering four questions: *What is my exam countdown? What must I do today (Daily Dose + targets)? How consistent am I (streak, heatmap, league)? What tests and study plan are active?*
- **Problem it solves:** Eliminates fragmented navigation and ensures partial backend failures (e.g., leaderboard down) never block test-taking or Daily Dose.
- **Who uses it:** Authenticated students.
- **Expected outcome:** Every card renders real FastAPI data (or an honest empty/error state), Daily Dose submits real per-question timing, and missing exam dates never trigger false "Exam Tomorrow!" alarms.

---

## C. Existing Application Analysis

### C.1 React Web Reference (`Frontend_Website/src/pages/student/StudentDashboard.tsx`)
- Hero card (`Welcome back, {name}`) with `Hermes Adaptive Study Engine` badge, Refresh button, greeting, exam countdown chip, and 4 stat tiles: **Active Streak**, **Total XP**, **Topics Mastered**, **Predicted Score** (Premium lock when `!entitlements.hermes_score_prediction`).
- Right column: **Daily Dose Sprint** card (`+{doseXpReward} XP`, progress bar, `Start 5-Question Sprint Now`, `Hermes AI Tutor`, `Solve PYQs`).
- **Subscription & Plans** banner (`glass-panel` + `Soft3DIcon` Crown → `/student/subscription`).
- **Quick Practice & Tools — Previous Year Questions** (JEE Main / JEE Advanced / NEET / MHT-CET shortcuts → `/student/pyq`).
- **Diagnostic Tests** + `My Test Results & Analytics` links.

### C.2 Existing Flutter Implementation
- **Page:** `ChildDashboardPage` (`Android_App/lib/features/child/presentation/pages/child_dashboard_page.dart`, `/child/dashboard`).
  - `AppBar`: `Student Dashboard`, Refresh (`child_dashboard_refresh_button`), Sign Out (`child_dashboard_logout_button` → `controller.logout()` → `/welcome`).
  - `GlassBackground` + `SafeArea` + `RefreshIndicator` + `SingleChildScrollView`.
  - Render order:
    1. Greeting `GlassCard` (`Hello, {state.greetingName}!`).
    2. `ExamCountdownCard` (if `state.today != null`).
    3. `ConceptWallBanner` (if `state.conceptWallActive` → `context.push(AppRoutes.childMentor)`).
    4. `DailyDoseCard` → `showDailyDoseSprintSheet(context)` (`_DailyDoseSprintSheet`, 180s countdown timer).
    5. `ActivityHeatmap` (`state.heatmap`).
    6. `WeeklyLeagueCard` (`state.league`).
    7. `Diagnostic Analysis Ready` card (if `state.hasPendingAnalysis && state.latestTestIdWithResults != null` → `view_results_card_button` → `AppRoutes.childResultsPath(testId)`).
    8. `My Diagnostic Tests` (`upcomingTests` → instructions; `completedTests` → `childResultsPath(testId)`; `_TestCard` with `StatusPill`).
    9. `My Study Schedule` (`Open Study Plan` → `/child/schedule`; empty card if `schedule == null`).
- **Controller (`child_dashboard_controller.dart`):**
  - `ChildDashboardController` loads 7 slices concurrently in `loadDashboard()` via `Future.wait([...])`.
  - Resolves `studentId` from `sessionManager.getSession(Role.child)?.actorId` (falls back to active student session); if absent, sets `testsError = 'No active student session found. Please sign in.'`.
  - `submitDoseSprint()` maps `state.doseAnswers` into `DailyDoseResponseItem`s, posts via `ChildHomeRepository.submitDailyDose`, and on success refreshes `_loadHeatmap`, `_loadToday`, `_loadLeague`.
- **Data source (`child_home_remote_data_source.dart`):** `ChildHomeRemoteDataSourceImpl` makes the 7 GETs + 1 POST via Dio.

### C.3 Backend Services & Business Logic
- `GET /api/hermes/today` (`hermes_router.py` → `hermes_insights_service.py`): resolves child access, reads `exam_selections`, `micro_states`, `hermes_gamification`, `hermes_usage`, and `FeatureGatingService` to return `TodayResponse` (`days_until_exam: Optional[int]`, `chat_turns_today`, `chat_daily_cap`, `plan`, `targets`, `locked_topics`, `completion_pct`, `streak_days`, `xp`, `badges`, `summary_available`, `score_prediction_available`).
- `GET /api/targets/daily-dose` & `POST /api/targets/daily-dose/submit` (`marks_router.py` → `rfc_notebook_assignment_service.py`): returns 5 high-yield questions nested under `data` (no answer keys), grades server-side, awards XP/streak bonus, updates `daily_activity` and `hermes_gamification`.
- `GET /api/targets/heatmap?month=YYYY-MM`: returns `dailyTargetQuestions`, per-day `solvedCount` / `targetMet`, `longestStreak`, `currentStreak`.
- `GET /api/leaderboard/achievements`: returns weekly league (`Bronze`…), `userRank`, `totalCompetitors`, `weeklyPoints`, `nextLeagueThreshold`, `topRankers`.
- `GET /api/diagnostic-test/student/{student_id}`, `/api/analytics/student/{student_id}`, `/api/schedule/student/{student_id}?status_filter=active`: ownership-checked via `authorize_student_target`.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission / Premium | Known gaps |
|---|---|---|---|---|---|---|---|
| Greeting & Refresh | Personalized header + manual refresh | Pull-to-refresh or tap Refresh | Reloads all 7 slices concurrently | Fully implemented | All 7 GETs | Student JWT | — |
| Exam Countdown | Days until target exam + Hermes turns left | View card | Shows real days left; urgent styling ≤ 7 days | **Broken / inconsistent** | `GET /api/hermes/today` (`days_until_exam: Optional[int]`) | Student JWT | Null coerced to `0` → renders `"Exam Tomorrow!"` (STU02-GAP-01) |
| Concept Wall Alert | Foundational gap remediation banner | Tap `Resolve with Hermes Mentor` | Opens Hermes for locked topic | Fully implemented | `TodayResponse.locked_topics` | Student JWT | — |
| Daily Dose Sprint | 5-question MCQ/NAT daily sprint | Start → answer → submit | Server grades, awards XP, refreshes streak/heatmap/league | **Partially implemented** | `GET/POST /api/targets/daily-dose*` | Student JWT | Hardcoded `timeTaken: 45` per question (STU02-GAP-02) |
| Stat Tiles (Streak, XP, Mastered, Predicted Score) | 4 KPI tiles | View / tap Predicted Score | Shows live stats; locks Predicted Score on Free | **Partially implemented (Flutter missing)** | `/api/hermes/today`, `/progress`, `/score-prediction`, `/entitlements` | Score Prediction = **Premium** | Flutter lacks the 4-tile row & Premium lock card (web parity) |
| Consistency Heatmap | Monthly question-solved grid | View month grid | Intensity 0–4 from solved count vs daily target | Fully implemented | `GET /api/targets/heatmap` | Student JWT | — |
| Weekly League | League tier, rank, XP to next tier | View card | Shows live league standing | Fully implemented | `GET /api/leaderboard/achievements` | Student JWT | — |
| Latest Analysis CTA | Shortcut to latest evaluated test | Tap `View Test Results` | Navigates to submission/results for latest test | Fully implemented (misleading field name) | `GET /api/analytics/student/{id}` | Student JWT | `hasPendingAnalysis` actually means "has any analytics report" |
| Diagnostic Tests Summary (`Diagnostic Tests`) | Upcoming & completed test cards | Tap upcoming → instructions; completed → results | Status pill + navigation | Fully implemented | `GET /api/diagnostic-test/student/{id}` | Student self | Section title is `My Diagnostic Tests` (preserve `Diagnostic Tests` naming) |
| Study Plan Summary | Active schedule card | Tap `Open Study Plan` | Opens `/child/schedule`; honest empty state if none | Fully implemented | `GET /api/schedule/student/{id}` | Student self | Schedule errors silently render as empty state (see §K) |
| Quick Practice Shortcuts | Exam-wise PYQ shortcuts | Tap exam chip | Opens PYQ bank filtered by exam | **UI-only on web / Missing in Flutter** | `/api/cpyqb/questions` | Student JWT | Not present in Flutter dashboard |
| Subscription & Plans Banner | Plan status + upgrade/manage CTA | Tap `View Plans & Upgrade` | Opens Student Subscription | **Missing in Flutter** | `/api/hermes/entitlements`, `/api/payment/*` | Free + Premium | Blocked on `STU-18` (GAP-03) |

---

## E. Screen-by-Screen Documentation

### E.1 `ChildDashboardPage` (`/child/dashboard`)
1. **Screen name & purpose:** `ChildDashboardPage` — Student Home Hub aggregating 7 backend slices.
2. **Entry point:** Default tab of `ChildShellPage` after login or app restore.
3. **Navigation destinations:**
   - Refresh → reloads in place.
   - Sign Out → logout → `/welcome`.
   - Concept Wall → `/child/mentor`.
   - Daily Dose → modal bottom sheet (`showDailyDoseSprintSheet`).
   - View Test Results → `/child/results/{testId}` (`ChildSubmissionStatusPage`).
   - Upcoming test → `/child/tests/{testId}/instructions`.
   - Completed test → `/child/results/{testId}`.
   - Open Study Plan → `/child/schedule`.
   - *(Proposed)* Stat tiles / Quick Practice → `/child/tools`, `/child/pyq`, `/child/subscription`.
4. **UI layout (proposed web-parity order):**
   - Welcome hero (`GlassCard` / soft-3D) with greeting, exam-scope chip, and Refresh.
   - Concept Wall alert (conditional).
   - 2-column row on tablet: left = 4 stat tiles (Streak, XP, Mastered, Predicted Score); right = Daily Dose Sprint card.
   - Exam Countdown card (only when `daysUntilExam != null`).
   - Subscription & Plans banner.
   - Diagnostic Analysis Ready CTA (when latest report exists).
   - `Diagnostic Tests` (Upcoming / Completed).
   - Personalized Study Schedule card.
   - Consistency Heatmap + Weekly League.
5. **Buttons & actions:** Refresh, Sign Out, Start Sprint, Submit Sprint, Retry slice, View Test Results, Open Study Plan, Resolve with Hermes, View Plans & Upgrade.
6. **Forms & validation (Daily Dose sheet):**
   - MCQ: select one option key (`A`/`B`/`C`/`D`).
   - NAT: numeric text input (`double.tryParse`); blank → `status: 'unattempted'`, `numericalValue: null`.
   - **Timing (proposed fix):** Record `DateTime.now()` when each question is shown and compute actual elapsed seconds (`timeTaken`), replacing the hardcoded `45`.
7. **Loading state:** Per-slice `CircularProgressIndicator` / `SkeletonLoader`; submit button disables while `isSubmittingDose`.
8. **Empty state:**
   - Tests empty → `EmptyState('No Tests Yet', 'Your parent has not scheduled any diagnostic tests yet…')`.
   - Schedule `null` → `No Active Study Plan Yet` card.
   - Heatmap all zeros → 0-intensity grid with `0` current streak (never fabricated activity).
9. **Error state:** Per-slice `ErrorState` + Retry (`testsError`, `todayError`, `doseError`, `heatmapError`, `leagueError`, `analyticsError`).
   - **Fix needed:** `scheduleError` is currently ignored in `build()` — a failed schedule request falls into the "No Active Study Plan Yet" branch. Render an error + retry when `state.scheduleError != null`.
10. **Success state:** Daily Dose result view shows `correct`, `incorrect`, `attempted`, `pointsEarned`, `weeklyPointsTotal`; heatmap/today/league refresh automatically.
11. **Responsive & accessibility:**
    - Phone (360–430dp): single column, 2×2 stat grid.
    - Tablet (`≥768dp`): 2-column hero + sprint, 4-across stat tiles.
    - Semantics: `_TestCard` already wraps `Semantics(button: isTappable, label: '{examType} test, status {label}')`; add `Semantics` labels to heatmap cells (`"{date}: {solvedCount} questions solved"`), icon-only buttons, and countdown.
12. **API calls triggered:** 7 GETs on init/refresh; 1 POST on sprint submit (see §F).
13. **Permission requirements:** Unexpired Student JWT; Predicted Score tile gated by `hermes_score_prediction`.

### E.2 `_DailyDoseSprintSheet` (Modal Bottom Sheet)
- **Purpose:** Timed 5-question sprint (`_sprintSeconds = 180`).
- **Layout:** Progress indicator (`Question X of 5`), `LatexRenderer` for `statementHtml` & option `html`, MCQ option tiles / NAT input, Previous/Next, Submit.
- **States:** Answering → Submitting (`isSubmittingDose`) → Result (`DailyDoseResultDto`) or Submit Error (`doseSubmitError`, answers preserved).
- **Accessibility:** Announces timer expiry politely; locks options after submit.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Failure behavior |
|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/today` | Student JWT | `child_id?` | `200 TodayResponse` (`days_until_exam: int?`, `chat_turns_today`, `chat_daily_cap`, `plan`, `targets[]`, `locked_topics[]`, `completion_pct`, `streak_days`, `xp`, `badges[]`, `score_prediction_available`) | `401`, `403`, `500` | Today/Countdown card shows retry; other slices unaffected |
| `GET` | `/api/hermes/progress` | Student JWT | `child_id?` | `200 HermesProgress` (`total_in_scope`, `counts`, `completion_pct`, `locked_topics`) | `401`, `403` | Mastered tile shows `—` + retry |
| `GET` | `/api/hermes/score-prediction` | Student JWT (**Premium**) | `child_id?` | `200 ScorePrediction` (`predicted_total`, `total_low`, `total_high`, `max_marks`, `subjects`) | `401`, `403` (Free), `503` | **Do not call when Free**; show Premium lock |
| `GET` | `/api/hermes/entitlements` | Student JWT | `child_id?` | `200` (`plan`, `plan_id`, `source`, `hermes_score_prediction`, …) | `401`, `403` | Fail closed to Free |
| `GET` | `/api/targets/daily-dose` | Student JWT | `examId` (`jee_main`) | `200 { data: { doseId, date, examId, totalQuestions, streakBonusPoints, questions[] } }` | `401`, `403`, `500` | Sprint card shows retry |
| `POST` | `/api/targets/daily-dose/submit` | Student JWT | `{ "responses": [ { "questionId", "selectedOption"?, "numericalValue"?, "status", "timeTaken" } ] }` | `200 { data: { date, attempted, correct, incorrect, pointsEarned, weeklyPointsTotal } }` | `400`, `401`, `403`, `422` | Preserve answers; show `doseSubmitError` |
| `GET` | `/api/targets/heatmap` | Student JWT | `month=YYYY-MM` | `200 { month, dailyTargetQuestions, days[], longestStreak, currentStreak }` | `401`, `403`, `422` | Retry slice |
| `GET` | `/api/leaderboard/achievements` | Student JWT | — | `200 { currentLeague, userRank, totalCompetitors, weeklyPoints, nextLeagueThreshold, topRankers[] }` | `401`, `403` | Retry slice |
| `GET` | `/api/diagnostic-test/student/{student_id}` | Student self / linked parent | `status?`, `limit=10`, `offset=0` | `200 List<TestMetadata>` | `401`, `403`, `422` | `ErrorState` + retry |
| `GET` | `/api/analytics/student/{student_id}` | Student self / linked parent | `limit=10`, `offset=0` | `200 List<AnalyticsReport>` | `401`, `403` | Hide CTA + retry |
| `GET` | `/api/schedule/student/{student_id}` | Student self / linked parent | `status_filter=active` | `200 Schedule` or `null` | `401`, `403` | Show error + retry when non-2xx; empty card only on `null` |

```mermaid
flowchart TD
    A["ChildDashboardPage.init / Refresh"] --> B["Resolve studentId from SessionManager(Role.child)"]
    B --> C["Future.wait: 7 parallel repository calls"]
    C --> D1["Today + Entitlements + Progress"]
    C --> D2["Daily Dose + Heatmap + League"]
    C --> D3["Tests + Analytics + Active Schedule"]
    D1 & D2 & D3 --> E["Update each slice independently (AsyncValue / isLoadingX + XError)"]
    E --> F["Render honest loading / empty / error / data per card"]
    F --> G["Submit Daily Dose with REAL per-question timeTaken"]
    G --> H["Refresh Today + Heatmap + League"]
```

---

## G. Database Documentation

| Collection | Verified fields read/written | Operation | Ownership |
|---|---|---|---|
| `exam_selections` | `exam_type`, `exam_date`, `student_id` | Read by `/api/hermes/today` | Student self / linked parent |
| `hermes_gamification` | `xp`, `streak_days`, `badges`, `counters` | Read on Today/League; updated on Daily Dose submit | Student self |
| `hermes_usage` | Daily chat/feature counters | Read for `chat_turns_today` | Student self |
| `micro_states` & `micro_topics` | `state`, `concept_wall_locked`, `exam_codes` | Read for `targets`, `locked_topics`, mastery counts | Student self |
| `daily_activity` & `daily_goals` | `solvedCount`, `targetMet`, `pointsEarned`, `dailyTargetQuestions` | Read on heatmap; written on Daily Dose submit | Student self |
| `diagnostic_tests`, `test_submissions`, `analytics_reports`, `schedules` | Test status/dates, report summary, schedule summary | Read-only on dashboard | Student self; parent read-only |
| `subscriptions`, `plan_overrides` | `plan_id`, `status`, `end_date`, `entitlements` | Read by `FeatureGatingService` | Student self / parent payer |

*All access via FastAPI; direct client Firestore access denied (`firestore.rules`).*

---

## H. Flutter Implementation Specification (No Code)

- **Fix `HermesTodayDto.daysUntilExam`:** Change from non-nullable `int` to `int?` (`json['days_until_exam'] == null ? null : _toInt(...)`). Update `ExamCountdownCard` to accept `int? daysUntilExam` and render `"Set your exam date to see countdown"` (neutral styling) when `null`, `"Exam Tomorrow!"` only when `== 1`, and `"Exam in X days"` when `> 1`.
- **Fix `DailyDoseResponseItem.timeTaken`:** Remove the `= 45` default. Track `_questionShownAt` in `_DailyDoseSprintSheetState` (and per-question elapsed map in `ChildDashboardUiState`) so `submitDoseSprint()` sends real elapsed seconds (`≥ 0`), matching web Phase 8 timing rules.
- **Add stat tiles & entitlement gate:** Add a `StatTilesRow` widget fed by `TodayResponse`, `HermesProgress`, and a new `entitlementsProvider` (`GET /api/hermes/entitlements`). Fetch `/api/hermes/score-prediction` **only** when `hermesScorePrediction == true`; otherwise render a lock tile linking to `/child/subscription`.
- **Separate schedule error from empty:** In `ChildDashboardPage`, check `state.scheduleError != null` before `state.schedule == null` and render `ErrorState` + retry.
- **Rename misleading state field:** Rename `hasPendingAnalysis` → `hasLatestResults` (it drives the "Diagnostic Analysis Ready" card).
- **Reuse widgets:** `GlassCard`, `Soft3DIcon`, `StatusPill`, `EmptyState`, `ErrorState`, `LatexRenderer`, `ActivityHeatmap`, `WeeklyLeagueCard`, `DailyDoseCard`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Make `HermesTodayDto.daysUntilExam` nullable (`int?`) and regenerate/verify JSON decoding | `days_until_exam: null` stays `null` instead of `0` | `STU-01` |
| 2 | Update `ExamCountdownCard` for `null`, `0`, `1`, `>1` day states | No false "Exam Tomorrow!" when exam date unset | Step 1 |
| 3 | Remove `timeTaken = 45` default; record real per-question elapsed time in sprint sheet | Submitted payload contains measured seconds per question | Step 1 |
| 4 | Render `scheduleError` explicitly before the empty-schedule branch | Failed schedule fetch shows retry, not "No Active Study Plan Yet" | Step 1 |
| 5 | Add `entitlementsProvider` + 4 stat tiles (Streak, XP, Mastered, Predicted Score) | Live KPI row matches web dashboard; Free users see lock tile | `STU-01` |
| 6 | Gate `/api/hermes/score-prediction` behind `hermesScorePrediction` | Zero `/score-prediction` calls for Free students | Step 5 |
| 7 | Add Subscription & Plans banner + Quick Practice PYQ shortcuts | Cards navigate to `/child/subscription` and `/child/pyq` | `STU-18` route |
| 8 | Rename `hasPendingAnalysis` → `hasLatestResults` | Clear state semantics; existing CTA unchanged | Step 1 |
| 9 | Apply Light Lavender Luxury theme, soft-3D tiles, and tablet 2-column layout | Visual parity with `StudentDashboard.tsx`; zero overflow | Phase 5 theme |
| 10 | Execute widget + integration test suite (§J) | All dashboard slices, timing, RBAC & empty states verified | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student with `days_until_exam: null` | Empty / regression | Countdown shows neutral "Set exam date" prompt — **never** "Exam Tomorrow!" |
| Student with `days_until_exam: 1` vs `30` | Boundary | `1` → urgent "Exam Tomorrow!"; `30` → normal "Exam in 30 days" |
| Dashboard initial load | Positive | All 7 GETs fire concurrently; each card renders real API values |
| Answer 5 Daily Dose questions over varying durations | Timing / positive | Each `responses[i].timeTaken` reflects actual elapsed seconds (no `45` constant) |
| Leave NAT blank in Daily Dose | Partial input | Sends `status: "unattempted"`, `numericalValue: null`; server grades normally |
| Submit Daily Dose successfully | Positive | Result sheet shows server `pointsEarned`; Today, Heatmap & League refresh |
| Submit Daily Dose with HTTP 500 | API failure | `doseSubmitError` shown; answers remain; retry works |
| `/api/hermes/today` fails while other 6 succeed | Partial failure | Countdown/stat cards show error/retry; Tests, Schedule, Heatmap still usable |
| `/api/schedule/student/{id}` returns `500` | API failure | Schedule card shows error + retry (not the empty-plan message) |
| `/api/schedule/student/{id}` returns `null` | Empty data | Shows "No Active Study Plan Yet" with no error banner |
| New student with `[]` tests & `[]` analytics | Empty data | "No Tests Yet" empty state; no Diagnostic Analysis card |
| Free student on Dashboard | Premium gate | Predicted Score shows lock; **zero** `/api/hermes/score-prediction` calls |
| Premium student (own or parent plan) | Premium positive | Predicted Score fetches and displays `predicted_total / max_marks` |
| Parent token opens `/child/dashboard` | RBAC | Redirected to login; no student endpoints called with parent token |
| Pull-to-refresh & Refresh button | Interaction | Both trigger `loadDashboard()` and update all slices |
| Phone 360×800, tablet 768×1024 | Responsive / a11y | No horizontal overflow; heatmap cells & test cards have semantic labels |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU02-GAP-01 (P1 — false exam alarm):**
   - **Evidence:** `Backend/models/hermes_models.py` declares `TodayResponse.days_until_exam: Optional[int]`, but `Android_App/lib/features/child/data/dto/dashboard_habit_dtos.dart:41,54` coerces `null` → `0` (`_toInt`). `ExamCountdownCard` (`dashboard_habit_widgets.dart:33,67-69`) treats `0 <= 1` as urgent `"Exam Tomorrow!"`.
   - **Impact:** Every student without an exam date sees a false urgent exam-tomorrow warning.
2. **STU02-GAP-02 (P2 — fabricated timing):**
   - **Evidence:** `DailyDoseResponseItem.timeTaken = 45` (`dashboard_habit_dtos.dart:164`) is never overridden by `ChildDashboardController.submitDoseSprint()` (`child_dashboard_controller.dart:437-450`).
   - **Impact:** Every Daily Dose answer reports a fabricated 45 seconds, unlike web where per-question timing is measured.
3. **STU02-GAP-03 (P2 — error masked as empty):** `ChildDashboardPage` (`child_dashboard_page.dart:323-418`) never checks `state.scheduleError`; a failed schedule request renders `"No Active Study Plan Yet"`.
4. **STU02-GAP-04 (P2 — missing web-parity cards):** Flutter dashboard lacks the 4 stat tiles (including Premium-locked Predicted Score), the Subscription & Plans banner, and Quick Practice exam shortcuts present in `StudentDashboard.tsx`.
5. **GAP-03 / GAP-07 / GAP-08:** Missing Student subscription route, dark theme tokens, and unenforced Free-tier count copy.

### Recommendations (Not Confirmed Bugs)
- Cache dashboard slices in memory for the session so tab switches don't re-fetch all 7 endpoints unless stale (> 60s) or pull-to-refresh is used.
- Add a `semanticsLabel` summary to `ActivityHeatmap` (e.g., "12 active days this month, current streak 4 days") so screen-reader users get the insight without traversing 30 cells.
