# Student Module — Overview & Portal Shell

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Portal Overview, Navigation Shell & Home Hub Foundation |
| **Persona** | Student (`role: "student"`, JWT `is_student: true`, `child_id` / `student_id`) |
| **Module ID** | `STU-00` |
| **Priority** | **P0** (foundation for all Student modules `STU-01`…`STU-24`) |
| **Dependencies** | Phase 1 Master Docs (`PERSONA_OVERVIEW.md`, `AUTHENTICATION_AND_AUTHORIZATION.md`, `SYSTEM_ARCHITECTURE.md`, `GAP_ANALYSIS.md`); Shared Auth & API Client (documented in Phase 5; existing code in `Android_App/lib/core/`) |
| **Current implementation status** | **Web:** Fully implemented · **Backend:** Fully implemented (student self-subscription routes ready) · **Flutter:** **Partially implemented** (~90% — shell, dashboard, tests, PYQ, mentor, revision, schedule, tools exist; `/child/subscription` route missing; dark theme still in use) |
| **Source files analysed** | `Frontend_Website/src/App.tsx`, `Frontend_Website/src/components/AppShell.tsx`, `Frontend_Website/src/pages/student/StudentDashboard.tsx`, `Backend/routers/{hermes,student_dashboard,marks,diagnostic_test,analytics,schedule}_router.py`, `Backend/middleware/testing_auth.py`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/child/presentation/pages/{child_shell_page,child_dashboard_page}.dart`, `Android_App/lib/features/child/presentation/controllers/child_dashboard_controller.dart`, `Android_App/lib/features/child/data/datasources/child_home_remote_data_source.dart`, `Android_App/lib/features/child/data/dto/{child_home_dtos,dashboard_habit_dtos}.dart` |

---

## B. Module Purpose

- **Why it exists:** Defines the complete Student persona boundary, portal navigation shell, home-dashboard aggregation contract, and module map so every Student feature (`STU-01`…`STU-24`) plugs into one consistent, role-isolated mobile experience.
- **Problem it solves:** Prevents fragmented student navigation, cross-role session leakage (parent token entering student screens or vice versa), and dashboard-wide blank screens when a single backend slice fails.
- **Who uses it:** Authenticated students in Classes 9–12 preparing for JEE Main, JEE Advanced, NEET-UG, and MHT-CET.
- **Expected outcome:** A student logs in once, lands on a persistent 5-tab shell, sees real-time syllabus/exam/daily-habit data from FastAPI, and can reach every approved Student module without ever triggering another persona's endpoints.

---

## C. Existing Application Analysis

### C.1 React Web Implementation
- **Routes (`Frontend_Website/src/App.tsx:141-237`):**
  - `/student/dashboard` → `StudentDashboard`
  - `/student/mentor` → `StudentMentor`
  - `/student/pyq` → `StudentPyqAndNcert`
  - `/student/tests`, `/student/exam/:testId` → `StudentTestsAndCbt`
  - `/student/analytics/processing/:testId` → `AiProcessingStatusPage`
  - `/student/results`, `/student/results/:analyticsId` → `ChildResultsPage`
  - `/student/schedule` → `ChildSchedulePage`
  - `/student/revision`, `/student/tools` → `StudentRevisionAndTools`
  - `/student/subscription` → `StudentSubscriptionPage`
- **Shell (`Frontend_Website/src/components/AppShell.tsx`):**
  - Enforces route guard (`requiredRole === 'student'` → requires `childSession`, otherwise `<Navigate to="/login" replace />`).
  - Hides all navigation on `/student/exam/:testId` for distraction-free CBT.
  - Sidebar items: `Home Hub`, `Subscription & Plans`, `My Test Results & Analytics`, `Personalized Study Schedule`, `Hermes AI Mentor`, `PYQ & NCERT Bank`, `CBT Tests & Homework`, `Flashcards & Notebooks`, `Rank & Cutoffs`.

### C.2 Existing Flutter Implementation
- **Routes & guard (`Android_App/lib/router/routes.dart`, `app_router.dart`):**
  - `AppRoutes.childDashboard = '/child/dashboard'`, `childLogin = '/auth/login-child'`.
  - `resolveChildRedirect` (`app_router.dart:102-111`) redirects unauthenticated `/child/*` → `/auth/login-child`, and authenticated students away from login.
  - `ShellRoute` (`app_router.dart:352-507`) wraps Student tabs in `ChildShellPage`; fullscreen runners (`/child/tests/:testId/runner`, `/child/tests/custom/runner`) sit **outside** the shell.
- **Bottom navigation (`child_shell_page.dart`):**
  - `kChildTabs` (4 primary tabs + `More`): `Dashboard`, `Mentor`, `PYQ`, `Tests`, `More`.
  - `kChildMoreDestinations`: `Revision Hub`, `AI Hub`, `Exam Tools`, `Join Homework`, `Study Schedule` (**no `Subscription & Plans` yet**).
  - `resolveChildTabIndex(location)` maps `/child/tests*`, `/child/results*`, `/child/analytics*` → tab index `3` (Tests), otherwise `4` (More).
- **Dashboard aggregation (`child_dashboard_controller.dart`):**
  - `ChildDashboardController extends StateNotifier<ChildDashboardUiState>` (`childDashboardControllerProvider`, autoDispose).
  - `loadDashboard()` fires **7 requests concurrently** via `Future.wait` (NFR-7):
    1. `_loadTests` → `ChildHomeRepository.getStudentTests(studentId)`
    2. `_loadAnalytics` → `getStudentAnalytics(studentId)`
    3. `_loadSchedule` → `getActiveSchedule(studentId)`
    4. `_loadToday` → `getHermesToday()`
    5. `_loadDailyDose` → `getDailyDose(examId: 'jee_main')`
    6. `_loadHeatmap(month)` → `getHeatmap('YYYY-MM')`
    7. `_loadLeague` → `getLeagueStandings()`
  - Each slice holds its own `isLoadingX` + `XError` so one failed endpoint never erases the others.
  - `submitDoseSprint()` posts answers to `/api/targets/daily-dose/submit`, then refreshes heatmap, today, and league in parallel.
  - `logout()` calls `_sessionRepository.logout(Role.child)` (preserves parent session).

### C.3 Backend Services & Business Logic
- `Backend/routers/hermes_router.py` — `/today`, `/gamification`, `/entitlements`, `/progress`, `/topics`, `/chat`, `/quiz/*`, `/score-prediction` (all call `resolve_child_access(current_user, child_id)`).
- `Backend/routers/marks_router.py` — `/api/targets/daily-dose`, `/daily-dose/submit`, `/heatmap`, `/api/leaderboard/achievements` (via `_principal_from_authorization` + `_authorize_student_target`).
- `Backend/routers/diagnostic_test_router.py` — `/student/{student_id}`, `/assigned`, `/{test_id}/*`.
- `Backend/routers/analytics_router.py` — `/student/{student_id}`, `/test/{test_id}`, `/{analytics_id}`.
- `Backend/routers/schedule_router.py` — `/student/{student_id}` (`status_filter=active`).
- `Backend/middleware/testing_auth.py` — `authorize_student_target` restricts students to their own `student_id` (`403 Students may only access their own records.`).

### C.4 Firestore Collections Used by the Student Shell / Home
`children`, `sessions`, `exam_selections`, `micro_topics`, `micro_states`, `hermes_gamification`, `hermes_usage`, `daily_activity`, `daily_goals`, `diagnostic_tests`, `test_submissions`, `analytics_reports`, `schedules`, `subscriptions`, `plan_overrides`.

---

## D. Feature Inventory (Complete Student Portal Map)

| Module ID | Feature | User action | Expected behaviour | Existing status | Backend dependency | Permission / Premium | Known gaps |
|---|---|---|---|---|---|---|---|
| `STU-01` | Student Authentication | Login with username/email + password | Issues 24h JWT + 30d refresh; restores session on relaunch | Fully implemented | `POST /api/auth/login/child`, `/token/refresh/child`, `/logout/child` | Student account created by parent | None in login; `/api/v1` dual-auth mismatch (GAP-01) |
| `STU-02` | Home Hub / Dashboard | View greeting, countdown, targets, Daily Dose, tests, schedule, league | 7 parallel slices with per-card loading/error/retry | Fully implemented | `/api/hermes/today`, `/targets/*`, `/diagnostic-test/student/{id}`, `/analytics/student/{id}`, `/schedule/student/{id}`, `/leaderboard/achievements` | Student self | `hasPendingAnalysis` set to `data.isNotEmpty` (`child_dashboard_controller.dart:310`) — **Requires investigation** |
| `STU-03` | Profile & Settings | View/edit profile, language, logout | Persists profile updates; logs out student only | Partially implemented | `GET /api/auth/me/child`, `PUT /api/onboarding/child/{id}` | Student self | No unified Student Settings page |
| `STU-04` | Academic Profile | Set exam target, exam date, subject weights | Saves exam selection; scopes micro-topics | Fully implemented | `/api/onboarding/exam/*`, `/preferences` | Student / parent | — |
| `STU-05` | Subjects & Syllabus | Browse micro-topic mastery tree | Shows mastered/learning/locked states | Fully implemented (`/api/hermes/topics`); `/api/v1/syllabi` backend-only | `GET /api/hermes/topics`, `/progress` | Student self | `/api/v1/syllabi` needs Firebase ID token (GAP-01) |
| `STU-06` | Study Material | Read notes, watch videos, attempt practice sets | Tracks views/completion; grades practice | Fully implemented | `/api/study-materials/*`, `/api/study-center/*` | Student self | — |
| `STU-07` | PYQ & NCERT Bank | Filter & solve year/chapter/topic PYQs; report errors | Paginated LaTeX questions + server-graded attempts | Fully implemented | `/api/cpyqb/*`, `/api/neet/ncert/*` | Student self (50/mo advertised, unenforced — GAP-08) | Similar Questions button requires Premium |
| `STU-08` | Practice & Quizzes | Daily Dose, CTG, flashcards, mastery quizzes | Server-graded scores, XP & mastery updates | Fully implemented | `/api/targets/daily-dose*`, `/api/custom-test/*`, `/api/rfc/*`, `/api/hermes/quiz/*` | Student self | Never trust client-side score |
| `STU-09` | Diagnostic Tests (`Diagnostic Tests`) | Browse assigned/scheduled diagnostic tests | Lists upcoming & completed tests with metadata | Fully implemented | `/api/diagnostic-test/assigned`, `/student/{id}` | Student self (1 test advertised on Free, unenforced) | Legacy `test_management_router` unmounted |
| `STU-10` | Test Taking (CBT) | Start test, answer MCQ/NAT, submit | Fullscreen timed runner; draft survives process kill; idempotent submit | Fully implemented | `/api/diagnostic-test/{id}/start`, `/submit`, `/status` | Assigned student | — |
| `STU-11` | Test Results & Analytics (`My Test Results & Analytics`) | Poll AI analysis; view overview, subjects, weak topics | Polls while pending; renders `AnalyticsReport` | Fully implemented | `/api/analytics/generate`, `/test/{id}`, `/{analytics_id}` | Student self / linked parent read-only | — |
| `STU-12` | AI Hub | Streaming Socratic doubt solver + AI tools | SSE token stream with cancel; honest `503` on provider failure | Fully implemented | `POST /api/ai-hub/chat/stream` | Student JWT | Requires ≥60–90s read timeout |
| `STU-13` | Snap & Solve | Capture/pick question photo → OCR → edit → ask Hermes | Multipart OCR returns LaTeX text + confidence | Fully implemented on Android / **Broken on iOS** | `POST /api/ai-hub/vision/ocr` | Student JWT | iOS `Info.plist` missing camera/photo keys (GAP-05) |
| `STU-14` | Smart & Error Notebooks | Create notebooks, bookmark questions, resolve mistakes | Persists notebooks & auto-captured errors | Fully implemented | `/api/notebook*`, `/api/notebook/errors*` | Student self | — |
| `STU-15` | Personalized Study Plan | View schedule, day detail, mark progress | Week strip, day topics, materials, revision/buffer days | Fully implemented | `/api/schedule/*`, `/api/study-materials/*` | Student self / parent manages | — |
| `STU-16` | Hermes AI Mentor | Socratic chat in 11 languages + Concept Wall remediation | Context-aware chat; server-graded mastery quiz | Fully implemented | `/api/hermes/chat`, `/sessions*`, `/topics`, `/quiz/*` | Free: 5 turns/day · Premium: 50/day | — |
| `STU-17` | Rank & Cutoff Prediction | Predict AIR/percentile; check college cutoffs | Rank shows percentile, AIR range, eligible colleges | Fully implemented | `POST /api/ai-hub/rank/predict`, `GET /colleges/cutoffs` | Rank: **Premium** · Cutoffs: Free | No Student upgrade route yet (GAP-03) |
| `STU-18` | Subscription & Plans | Compare plans, pay via Razorpay, view expiry/history, cancel | Activates only after backend HMAC verify | **Backend & Web complete; Flutter UI missing** | `/api/payment/*`, `/api/hermes/entitlements` | Student own `child_id` payer | No `/child/subscription` route; data source missing status/history/cancel/reconcile (GAP-03, GAP-04) |
| `STU-19` | Notifications | View reminders for tests/revision | Honest local/in-app state | Partially implemented | `GET /api/schedule/progress/today`, `/assigned` | Student self | No FCM push backend (GAP-09) |
| `STU-20` | Help & Support | Report broken PYQ; password recovery guidance | PYQ report stored for admin review | Partially implemented | `POST /api/cpyqb/questions/{id}/report` | Student self | No general support-ticket API (GAP-18) |

---

## E. Screen-by-Screen Documentation (Portal Shell & Home Hub)

### E.1 `ChildShellPage` (Persistent Student Navigation Shell)
1. **Screen name & purpose:** `ChildShellPage` — hosts all primary Student tabs with a persistent bottom `NavigationBar`.
2. **Entry point & destinations:** Entered after successful Student login or session restore on any `/child/*` route (except fullscreen runners).
3. **UI layout:**
   - Body: active tab page (`child`).
   - Bottom bar: `NavigationBar` with 5 destinations (`Dashboard`, `Mentor`, `PYQ`, `Tests`, `More`).
   - `More` opens a modal `GlassCard` bottom sheet listing `kChildMoreDestinations` (**to add `Subscription & Plans`**).
4. **Buttons & actions:**
   - Tapping tabs 0–3 calls `context.go(kChildTabs[index].path)`.
   - Tapping `More` calls `_showMoreSheet(context)`; selecting an item pops the sheet first, then navigates in `addPostFrameCallback` (prevents pop/push race).
5. **Forms / validation:** None at shell level.
6. **Loading / Empty / Error / Success:** Delegated to child tab pages; shell itself renders only when `session.isStudent && !session.isExpired()`.
7. **Responsive & accessibility:**
   - Phone: bottom `NavigationBar` + modal bottom sheet.
   - Tablet (`≥768px`, proposed): navigation rail on the left with the same 5 destinations + Subscription & Plans.
   - Semantics: each destination exposes label + selected state; ≥48dp touch targets.
8. **API calls:** None directly (delegated to tab controllers).
9. **Permissions:** Student JWT required (`resolveChildRedirect`).

### E.2 `ChildDashboardPage` (Home Hub)
1. **Screen name & purpose:** `ChildDashboardPage` (`/child/dashboard`) — single-glance academic & habit overview.
2. **Entry point & destinations:**
   - Default tab after login.
   - App bar actions: Refresh (`key: child_dashboard_refresh_button`), Sign Out (`key: child_dashboard_logout_button` → `/welcome`).
   - Cards link to Tests, Results, Schedule, Mentor, PYQ, Tools, Subscription 🆕.
3. **UI layout (top → bottom):**
   - Greeting card (`Hello, {state.greetingName}!`).
   - `ExamCountdownCard` (from `state.today.daysUntilExam`).
   - Concept Wall warning banner when `state.conceptWallActive` → CTA to `/child/mentor`.
   - Daily Dose 5-Question Sprint card (MCQ + NAT inputs, question stepper, submit → XP result).
   - Stat tiles: Active Streak, Total XP, Topics Mastered, Predicted Score (locked on Free).
   - Upcoming / Completed Diagnostic Tests list.
   - Active Study Schedule summary card.
   - Monthly Heatmap + Weekly League standings.
4. **Buttons & actions:** Refresh, Start/Submit Sprint, Retry per failed slice, Sign Out.
5. **Forms & validation:** NAT answers parsed via `double.tryParse`; empty answers sent as `status: 'unattempted'`, `selectedOption: null` / `numericalValue: null`.
6. **States:**
   - **Loading:** Per-slice `CircularProgressIndicator` / skeletons (never block the whole page on one slice).
   - **Empty:** No tests assigned → empty card prompting parent to schedule; no active schedule → prompt to generate; 0 streak → `0 Days`.
   - **Error:** Inline error message + retry per slice (`todayError`, `doseError`, `testsError`, `analyticsError`, `scheduleError`, `heatmapError`, `leagueError`).
   - **Success:** `doseResult` displays server-awarded XP and updates streak/heatmap/league.
7. **Responsive & accessibility:** Single column on phones; 2-column stat grid; 2-pane hero + sprint on tablets (`≥1024px`, matching web). Refresh via `RefreshIndicator` + button; screen-reader labels on icon buttons.
8. **API calls triggered:** The 7 parallel GETs listed in §C.2 + `POST /api/targets/daily-dose/submit`.
9. **Permissions:** Student JWT; Predicted Score card checks `entitlements.hermes_score_prediction`.

---

## F. API Documentation (Student Overview / Shell)

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/today` | Student JWT | Query `child_id?` (defaults to self) | `200 TodayResponse` (`child_id`, `name`, `exam_scope`, `days_until_exam`, `chat_turns_today`, `chat_daily_cap`, `plan`, `targets[]`, `locked_topics[]`, `completion_pct`, `streak_days`, `xp`, `badges[]`, `summary_available`, `score_prediction_available`) | `401`, `403`, `500` | `ChildDashboardPage` | Keep other slices; show retry on Today card |
| `GET` | `/api/hermes/gamification` | Student JWT | Query `child_id?` | `200 GamificationState` (`xp`, `streak_days`, `last_active_date`, `counters`, `badges`) | `401`, `403` | `ChildDashboardPage` | Retry slice |
| `GET` | `/api/targets/daily-dose` | Student JWT | Query `examId` (e.g. `jee_main`) | `200 DailyDoseDto` (5 questions) | `401`, `403`, `500` | `ChildDashboardPage` | Hide sprint with retry |
| `POST` | `/api/targets/daily-dose/submit` | Student JWT | `{ "responses": [ { "questionId", "selectedOption"?, "numericalValue"?, "status" } ] }` | `200 DailyDoseResultDto` (server XP/score) | `400`, `401`, `403`, `422` | `ChildDashboardPage` | Keep answers; show submit error |
| `GET` | `/api/targets/heatmap` | Student JWT | Query `month=YYYY-MM` | `200 MonthlyHeatmapResponse` | `401`, `403`, `422` | `ChildDashboardPage` | Retry slice |
| `GET` | `/api/leaderboard/achievements` | Student JWT | — | `200 LeaderboardLeaguesResponse` | `401`, `403` | `ChildDashboardPage` | Retry slice |
| `GET` | `/api/diagnostic-test/student/{student_id}` | Student JWT (self only) | Path `student_id`; query `status?`, `limit`, `offset` | `200 List<TestMetadata>` | `401`, `403` (other student), `422` | `ChildDashboardPage`, `ChildTestsHubPage` | Show tests error + retry |
| `GET` | `/api/analytics/student/{student_id}` | Student JWT (self) / Parent (linked) | Path `student_id`; query `limit`, `offset` | `200 List<AnalyticsReport>` | `401`, `403` | `ChildDashboardPage` | Show analytics error + retry |
| `GET` | `/api/schedule/student/{student_id}` | Student JWT (self) / Parent (linked) | Query `status_filter=active` | `200 Schedule` or `null` | `401`, `403` | `ChildDashboardPage` | Empty state if `null` |
| `GET` | `/api/hermes/entitlements` | Student / Parent JWT | Query `child_id?` | `200` flags (`plan`, `plan_id`, `source`, `hermes_chat_daily_cap`, `hermes_score_prediction`, `ai_rank_prediction`, …) | `401`, `403` | Shell lock badges, Dashboard, Tools | Treat as Free on error; never unlock locally |

> Full Pydantic field definitions: `Backend/models/hermes_models.py` (`TodayResponse`, `GamificationState`), `Backend/models/diagnostic_test_models.py` (`TestMetadata`), `Backend/models/analytics_models.py` (`AnalyticsReport`), `Backend/models/schedule_models.py` (`Schedule`), and live `/api/docs`.

---

## G. Database Documentation

| Collection | Key verified fields | Read/Write via FastAPI | Ownership |
|---|---|---|---|
| `children` | `child_id`, `parent_id`, `name`, `username`, `email`, `grade`, `target_exam` | Read on login/session | Student self; linked parent |
| `sessions` | `token_hash`, `refresh_token_hash`, `revoked`, `access_expires_at`, `refresh_expires_at` | Written on login/refresh/logout | Server-only |
| `exam_selections` | `student_id`, `exam_type`, `exam_date`, `subject_preferences` | Read by `/hermes/today` | Student / linked parent |
| `micro_topics` & `micro_states` | `micro_topic_id`, `name`, `subject`, `chapter`; per-student `state`, `concept_wall_locked` | Read by `/hermes/today`, `/topics` | Student self |
| `hermes_gamification` | `xp`, `streak_days`, `badges`, `counters` | Updated on quiz/daily-dose/chat | Student self |
| `daily_activity` & `daily_goals` | Monthly question counts, Daily Dose attempts, XP | Written by `/targets/daily-dose/submit` | Student self |
| `diagnostic_tests`, `test_submissions`, `analytics_reports`, `schedules` | Test metadata, submissions, reports, schedule days | Read by dashboard slices | Student self; parent read-only |
| `subscriptions` & `plan_overrides` | `plan_id`, `status`, `end_date`, `cancel_at_period_end`; plan entitlements | Read by `FeatureGatingService` | Own payer / parent payer |

*Flutter never queries these collections directly (`firestore.rules`: `allow read, write: if false;`).*

---

## H. Flutter Implementation Specification (No Code)

- **Shell widget:** Reuse `ChildShellPage`; add `(path: AppRoutes.childSubscription, label: 'Subscription & Plans', icon: Icons.workspace_premium_rounded)` to `kChildMoreDestinations` (`STU-18`).
- **State management:** Keep `ChildDashboardController` (`StateNotifierProvider.autoDispose`) and its 7 independent slice states. Verify and correct `hasPendingAnalysis` semantics in `STU-11`/`STU-02` after checking `ChildSubmissionStatusPage` usage.
- **DTOs:** Reuse `child_home_dtos.dart` and `dashboard_habit_dtos.dart`; add `EntitlementsDto` in `features/payment/data/dtos/`.
- **Repositories:** `ChildHomeRepository` (existing) + `EntitlementsRepository` (shared with payment module).
- **Theme:** Replace dark `EklavyaColors` with Light Lavender Luxury tokens (`GAP-07`) and wrap dashboard hero/stat tiles in soft-3D cards; keep `GlassBackground` opaque fallback on low-RAM devices.
- **Routing:** Add `AppRoutes.childSubscription = '/child/subscription'` inside the `ChildShellPage` `ShellRoute`; keep fullscreen CBT runners outside the shell.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Verify Student login → `ChildShellPage` redirect & session restore on cold start | Unauthenticated `/child/*` redirects to `/auth/login-child`; valid student lands on Dashboard | `STU-01` |
| 2 | Add `/child/subscription` route constant + `GoRoute` inside `ShellRoute` (placeholder until `STU-18`) | Route resolves without shell crash | Step 1 |
| 3 | Add `Subscription & Plans` entry to `kChildMoreDestinations` | More sheet shows 6 destinations with ≥48dp targets | Step 2 |
| 4 | Verify all 7 dashboard repository calls fire concurrently with student JWT | Network log shows 7 parallel requests, zero parent/admin calls | Step 1 |
| 5 | Verify per-slice error isolation (force 500 on `/api/hermes/today`) | Other 6 slices render; Today card shows retry | Step 4 |
| 6 | Investigate & fix `hasPendingAnalysis` flag (`child_dashboard_controller.dart:310`) | Flag accurately reflects pending analysis rather than non-empty history | Step 4 |
| 7 | Port Light Lavender Luxury colors, soft-3D stat tiles & progress sheen | Visual parity with web `StudentDashboard.tsx`; AA contrast | Phase 5 theme tokens |
| 8 | Add tablet layout (`NavigationRail` + 2-column hero/stats) | No overflow at 768×1024 and 1280×800 | Step 7 |
| 9 | Wire `PremiumLockCard` on Predicted Score → `/child/subscription` | Free student taps lock → opens Student Subscription | Step 2, `STU-18` |
| 10 | Run Student shell + dashboard widget & integration tests | All positive/negative/RBAC tests pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Expected result (Pass criteria) |
|---|---|---|
| Valid Student login lands on `/child/dashboard` with 5 bottom tabs | Positive | Dashboard renders greeting with real `displayName`; 7 slices load |
| Cold restart with valid stored student session | Persistence | Session restores; dashboard reloads without re-login |
| Parent session attempts `/child/dashboard` | RBAC | Redirected to `/auth/login-child` (no student API calls fired) |
| Student requests `/api/diagnostic-test/student/{other_child_id}` | Negative / RBAC | Backend returns `403`; UI shows permission error, never other student's data |
| Expired access token + valid refresh token | Auth refresh | Single-flight `/api/auth/token/refresh/child` → retried request succeeds |
| Revoked refresh token | Auth failure | Session cleared; `SessionExpired(Role.child)` → redirected to login |
| One dashboard endpoint returns `500` | API failure | Other 6 slices render normally; failed slice shows inline retry |
| New student with 0 tests, 0 schedule, 0 XP | Empty data | Honest empty cards ("No tests assigned yet", "No active schedule") — no demo data |
| Submit Daily Dose with blank NAT answer | Invalid/partial input | Sent as `unattempted` (`null` value); server grades without crash |
| Submit Daily Dose offline | Network failure | Answers retained in state; error message shown; retry succeeds when online |
| Free student views Predicted Score / Rank | Premium gate | Lock icon shown; zero calls to `/rank/predict` or `/score-prediction` |
| Phone 360×800, tablet 768×1024, desktop 1280×800 | Responsive | Zero horizontal overflow; bottom nav / rail usable; ≥48dp targets |
| End-to-end: Login → Dashboard → Daily Dose → Tests → Results → More → Subscription | E2E | Entire flow completes with real backend data and 0 uncaught exceptions |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **GAP-03 / GAP-04 (P1):** Student self-subscription route and billing-management methods are missing in Flutter.
2. **GAP-07 (P2):** Student shell & dashboard still use dark `#0B1026` glass tokens instead of Light Lavender Luxury.
3. **GAP-01 (P1, conditional):** `/api/v1/syllabi` & `/api/v1/me/syllabus-progress` reject custom student JWTs outside `TESTING_MODE`.
4. **GAP-08 (P2):** Free-tier "1 diagnostic test / 50 practice questions" limits are advertised but unenforced.
5. **`hasPendingAnalysis` logic (`child_dashboard_controller.dart:310`):** Currently set to `data.isNotEmpty` (true whenever any analytics report exists). Whether this drives an incorrect "pending" badge on `ChildDashboardPage` requires checking consumers — **Requires investigation** (not assumed broken).

### Recommendations (Not Confirmed Bugs)
- Add `Subscription & Plans` to `kChildMoreDestinations` in `STU-18` so students can upgrade directly from Rank Predictor / Similar Questions lock cards.
- Introduce a shared `EntitlementsProvider(childId)` so Dashboard, Mentor, AI Hub, PYQ, and Tools share one cached entitlement snapshot invalidated after payment verification.
- Keep `/api/v1/*` syllabus routes out of the initial Student release until GAP-01 is resolved.
