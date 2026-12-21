# ARC-04 — Flutter Routing & Navigation (GoRouter)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-04` |
| **Module Name** | Canonical GoRouter Architecture: Role-Isolated `StatefulShellRoute`s, Route Freeze, Deep-Link Safety, Guards & Back-Button Contract |
| **Persona** | **Architecture (Shared)** — Public/Auth, Student, Parent, and SuperAdmin navigation in `Android_App/` |
| **Priority** | **P1** (**stateless `ShellRoute` recreates Student tabs on every switch; zero Parent or SuperAdmin shells** `ARC04-GAP-01`; **cold-open `DayDetailPage` forces `isParent=false`, unchecked `extra as` casts, missing edit-profile route** `ARC04-GAP-02`; **no `errorBuilder` 404, zero SuperAdmin routes, no Student Subscription/Help routes** `ARC04-GAP-03`) |
| **Dependencies** | `ARC-01` (`FLUTTER_PROJECT_STRUCTURE.md`), `ARC-03` (`STATE_MANAGEMENT.md` — bootstrap & router refresh `ARC03-GAP-02`), `SHR-01` (`AUTHENTICATION.md`); canonical persona maps `../01_STUDENT_DOCUMENTATION/21_STUDENT_NAVIGATION_MAP.md` (`STU-21`), `../02_PARENT_DOCUMENTATION/17_PARENT_NAVIGATION_MAP.md` (`PAR-17`), `../03_SUPERADMIN_DOCUMENTATION/19_SUPERADMIN_NAVIGATION_MAP.md` (`ADM-19`) |
| **Current implementation status** | **Partially implemented / Broken–inconsistent.** `go_router: ^18.1.3` is configured in `lib/router/{routes,app_router}.dart` with ~45 flat `GoRoute`s + **one stateless `ShellRoute`** (`ChildShellPage` 4 tabs + More sheet). **Defects:** switching Student tabs calls `context.go` and destroys tab state/scroll; Parent pages have no shell; SuperAdmin has 0 routes; no `errorBuilder`; `DayDetailPage` cold-open defaults `isParent: false`; unchecked `state.extra as` casts; `parentChildProfileEdit` constant has no registered route; cold start always begins at `/welcome` |
| **Source files analysed** | `Android_App/lib/router/routes.dart` (full 183 lines), `Android_App/lib/router/app_router.dart` (full 581 lines), `Android_App/lib/features/child/presentation/pages/child_shell_page.dart` (full file), `Android_App/test/core/route_test.dart`; cross-checked against `STU-21`, `PAR-17`, `ADM-19` |

---

## B. Module Purpose & Navigation Principles

- **Why this module exists:** To define **one canonical navigation contract** for splitting the 581-line `app_router.dart`, migrating to state-preserving `StatefulShellRoute.indexedStack` shells for all three personas, and guaranteeing that deep links, refresh/cold-open, and Android Back never lose context or bypass role guards.
- **Non-negotiable principles:**
  1. **URL is the source of truth:** Every screen must be reconstructible from its **path + query parameters alone** (`extra` may optimize first paint, never be required for correctness — `GAP-033`).
  2. **Preserve existing route paths:** All documented `/child/*`, `/parent/*`, `/schedule/*`, and `/auth/*` paths remain valid (aliases redirect where needed) — see §F route freeze.
  3. **Role isolation at the router:** Students cannot enter `/parent/*` or `/superadmin/*`; Parents cannot enter `/child/*` or `/superadmin/*`; SuperAdmin enters `/superadmin/*` — **never** by swapping tokens (`SHR-01`).
  4. **Shells preserve state:** Switching bottom-nav tabs keeps each branch's scroll position, loaded data, and form state alive via `StatefulShellRoute.indexedStack`.
  5. **Focus-preserving fullscreen flows:** Test runners, CTG builder steps, and checkout stay **outside** the bottom-nav shell so exam timers and payments are not accidentally popped by a tab tap.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Current Route Structure (`lib/router/app_router.dart`)

| Group | Count (approx.) | Shell | Guard / Notes |
|---|---|---|---|
| Welcome & Parent Auth | 8 (`/welcome`, `/parent/register`, `/parent/verify-email`, `/parent/verify-phone`, `/parent/login`, `/parent/forgot-password`, `/auth/login-parent`, `/auth/register-parent`) | None | `redirect:128-146` checks `isAuthRoute` for `/parent/*` auth paths only; aliases handled implicitly |
| Parent Feature Pages | 14 (`/parent/dashboard`, `/reports`, `/goals`, `/settings`, `/results`, `/results/detail/:analyticsId`, `/parent/child-profile[/create]`, `/parent/onboarding/*`, `/parent/subscription`, `/parent/homework-builder`, `/parent/classroom-analytics`, `/parent/schedule-test`, `/parent/schedule-success`, `/parent/scheduled-tracker`) | **None** (flat routes) | `!isParentSession && loc.startsWith('/parent/')` → `/parent/login` (`:144-146`); loses return URL |
| Student Pages | 20 | **`ShellRoute` → `ChildShellPage`** (4 tabs: Dashboard, Mentor, PYQ, Tests + More sheet) | `resolveChildRedirect` (`:102-111`) checks `/child/*` + `session.isStudent` |
| Fullscreen Runners & Shared Schedule | 6 (`/child/tests/:testId/runner`, `/child/tests/custom/runner`, `/parent/schedule/generate/:childId`, `/parent/schedule/:childId`, `/schedule/day/:scheduleId/:dayNumber`, `/parent/schedule/history/:childId`) | None (outside `ChildShellPage`) | `/schedule/*` requires any session (`:150-153`); `/parent/schedule/*` requires Parent |
| Debug Catalog | 1 (`/design-system`, `kDebugMode` only) | None | Compiled out of release |

### C.2 Confirmed Routing Defects

1. **`ARC04-GAP-01` (P1 — Stateless `ShellRoute` destroys Student tab state; zero Parent/SuperAdmin shells):**
   - `ChildShellPage` (`child_shell_page.dart:56-63`) calls `context.go(kChildTabs[index].path)` inside a plain `ShellRoute` (`app_router.dart:352-353`). Switching tabs disposes the previous branch's widget tree — losing scroll position, PYQ filters, and loaded dashboard state (`PAR17-GAP-05`).
   - Parent has **no** `ParentShellPage` (flat routes only); SuperAdmin has **0** routes (`GAP-02`, `ADM19-GAP-05`).
2. **`ARC04-GAP-02` (P1 — Cold-open context loss, unchecked `extra` casts & missing route registration):**
   - **`DayDetailPage` (`app_router.dart:551-561`):** `isParent: extra?['isParent'] as bool? ?? false` — a cold-open/deep link by a **Parent** (where `extra == null`) renders the day view with **Student permissions** (`PAR17-GAP-04`).
   - **Unchecked casts:** `state.extra as ExamSelectionResponse?` (`:334`) and `state.extra as Map<String, dynamic>?` (`:551`) throw `TypeError` if `extra` holds an unexpected type (e.g., string from a restored state).
   - **`ParentResultsPage` deep link (`:258-262`):** `/parent/results/detail/:analyticsId` passes `childId: ''`, dropping multi-child context.
   - **Missing route:** `AppRoutes.parentChildProfileEdit` (`'/parent/child-profile/edit'`, `routes.dart:69`) and `nameChildProfileEdit` are declared **but no `GoRoute` registers them** (`PAR04-GAP-06`).
   - **Student dual-purpose paths (`:388-421`):** `/child/results/:testId` renders `ChildSubmissionStatusPage` (not results); `/child/tests/:testId` renders instructions — preserve as aliases, but navigate new flows to canonical `/child/results/detail/:analyticsId` (`PAR07-GAP-01`).
3. **`ARC04-GAP-03` (P1 — No `errorBuilder`, no SuperAdmin routes, missing Student Subscription/Help/Profile routes):**
   - `GoRouter` has **no `errorBuilder`** — unknown URLs show the default GoRouter error page outside the app shell (`PAR17-GAP-05`, `ADM19-GAP-04`).
   - Missing Student routes: `/child/subscription` (`GAP-03`), `/child/profile` & `/child/settings` (`STU-03`), `/child/reminders` (`SHR-05`), `/help` (`PAR-16`/`STU-20`), and all `/superadmin/*` (`ADM-19`).
4. **`ARC04-GAP-04` (P2 — Guard & navigation nuances):**
   - Unauthenticated deep links redirect to `/parent/login` or `/child/login` **without `?redirect=`**, so users land on Dashboard instead of their intended destination after login (`PAR17-GAP-04`).
   - `/auth/login-parent` and `/auth/register-parent` aliases (`:267-274`) are not in `isAuthRoute` (`:128-133`), so an authenticated Parent visiting `/auth/login-parent` is bounced to `/parent/dashboard` (`PAR17-GAP-04`).
   - Cold start hardcodes `initialLocation: AppRoutes.parentWelcome` (`/welcome`) regardless of role (`:118`; `ARC03-GAP-02`).
   - `NotebookQuestionsPage` receives `title` via query parameter (`:495-496`) — stale if the notebook is renamed; load title from repository by `notebookId`.

---

## D. Target GoRouter Architecture

### D.1 File Split (`ARC-01` §D)

- `lib/router/routes.dart` — all path/name constants + typed path builders (existing constants kept; new SuperAdmin/Student/Parent routes added).
- `lib/router/guards.dart` — pure, unit-testable `resolveRedirect({required AppSessionState session, required Uri uri})` + `sanitizeInternalRedirect(String? raw, AppRole role)`.
- `lib/router/auth_routes.dart` — public, login/register/verify/onboarding routes.
- `lib/router/student_routes.dart` — `StatefulShellRoute.indexedStack` (Student) + fullscreen student routes.
- `lib/router/parent_routes.dart` — `StatefulShellRoute.indexedStack` (Parent) + fullscreen schedule/payment routes.
- `lib/router/superadmin_routes.dart` — `StatefulShellRoute.indexedStack` (SuperAdmin) + detail routes.
- `lib/router/app_router.dart` — `GoRouter` assembly (`initialLocation`, `refreshListenable`/`ref.watch(activeSessionProvider)`, `redirect`, `errorBuilder`, `routes`).

### D.2 Role Shells (Phone Bottom Bar + Tablet/Desktop NavigationRail/Drawer)

| Persona | Shell Widget | Branches (`StatefulShellRoute.indexedStack`) | Outside Shell (Fullscreen / Push) |
|---|---|---|---|
| **Student** | `StudentShellPage` (replaces/renames `ChildShellPage`) | 1. `Home` (`/child/dashboard`) 2. `Mentor` (`/child/mentor`) 3. `Tests` (`/child/tests`) 4. `Practice` (`/child/pyq`) 5. `More` (`/child/more` → menu + nested routes for Schedule, Revision, AI Hub, Tools, Homework, Subscription, Reminders, Profile/Settings, Help) | `/child/tests/:testId/runner`, `/child/tests/custom/*`, `/child/analytics/processing/:testId` |
| **Parent** | `ParentShellPage` (new) | 1. `Dashboard` (`/parent/dashboard`) 2. `Results` (`/parent/results`) 3. `Schedule` (`/parent/schedule`) 4. `Weekly Report & Daily Parent Briefings` (`/parent/reports`) 5. `More` (`/parent/more` → Goals, Diagnostic Scheduling & Tracker, Homework & Codes, Classroom Analytics, Subscription & Plans, Reminders, Settings, Help) | `/parent/schedule/generate/:childId`, `/parent/schedule/:childId` (or branch subroute), `/schedule/day/:scheduleId/:dayNumber` |
| **SuperAdmin** | `SuperAdminShellPage` (new — `ADM-19`) | 1. `Dashboard` (`/superadmin`) 2. `Users` (`/superadmin/users`) 3. `Subscriptions` (`/superadmin/subscriptions`) 4. `Content` (`/superadmin/content`) 5. `More` / Drawer (`plans`, `payments`, `syllabus`, `questions`, `assessments`, `issues`, `ai-config`, `analytics`, `settings`, `audit`, `roles`) | `/superadmin/login`, detail editors (`/superadmin/students/:id`, `/superadmin/parents/:id`, `/superadmin/questions/:id/edit`) |

### D.3 Android Back-Button Contract (`PopScope`)

1. **Inside a non-root tab or pushed detail:** Pop the current route/branch stack (return to branch root).
2. **At a non-primary tab root:** Switch back to the persona's primary tab (`Dashboard`) rather than exiting the app immediately.
3. **At the primary tab root:** Require a double-back-to-exit toast or move task to background (`SystemNavigator.pop()`), never unexpectedly landing on another role's welcome screen.
4. **Inside a fullscreen test runner:** Intercept Back with `PopScope(canPop: false)` → `ConfirmDialog` ("Leave test? Your answers are saved locally as a draft; the timer keeps running.") (`STU-10`).

---

## E. Deep-Link & Guard Resolution Flow

```mermaid
flowchart TD
    A[App cold open / deep link / session change] --> B{sessionBootstrapProvider<br/>completed? ARC-03}
    B -->|Loading| C[Branded Splash — hold route resolution]
    B -->|Ready| D[resolveRedirect session + uri]
    D --> E{Route requires auth?}
    E -->|No public/auth route| F{Already authenticated on login/welcome?}
    F -->|Yes| G[Redirect to session role home]
    F -->|No| H[Render public/auth page]
    E -->|Yes| I{Session exists & not expired?}
    I -->|No| J[Redirect to role login<br/>?redirect=<sanitized internal URI>]
    I -->|Yes| K{Session role matches route prefix?}
    K -->|No — wrong role| L[Redirect to caller's OWN role home<br/>never swap tokens]
    K -->|Yes| M[Enter role StatefulShellRoute branch]
    M --> N{Route matched a registered GoRoute?}
    N -->|No| O[In-shell 404 Page Not Found + Back to Dashboard]
    N -->|Yes| P[Rebuild screen from path + query params<br/>extra used only as optional prefetch]
```

---

## F. Complete Route Inventory & Guard Matrix

### F.1 Public, Authentication & Shared Routes (Preserved + Canonical)

| Path | Name | Access | Parameters / Query | Screen / Module |
|---|---|---|---|---|
| `/welcome` | `parent_welcome` | Public (authenticated → role home) | — | `WelcomePage` (`auth`) |
| `/parent/login` · `/auth/login-parent` | `parent_login` | Public | `?redirect=` (internal `/parent/*` or `/schedule/*`) | `ParentLoginPage` (`auth`) |
| `/parent/register` · `/auth/register-parent` | `parent_register` | Public | — | `ParentRegisterPage` (`auth`) |
| `/parent/forgot-password` | `parent_forgot_password` | Public | — | `ParentForgotPasswordPage` (`auth`) |
| `/parent/verify-email` · `/parent/verify-phone` | `parent_verify_email` / `parent_verify_phone` | Authenticated (send requires Bearer `SHR-01`) | `?email=`, `?phone=` | `VerifyEmailPage` / `VerifyPhonePage` |
| `/auth/login-child` | `child_login` | Public | `?redirect=` (internal `/child/*`) | `ChildLoginPage` (`auth`) |
| `/superadmin/login` *(new)* | `superadmin_login` | Public | `?redirect=` (internal `/superadmin/*`) | `SuperAdminLoginPage` (`auth` / `ADM-01`) |
| `/parent/onboarding/preferences` · `/parent/onboarding/exam-select` | `onboarding_preferences` / `onboarding_exam_select` | Parent | `?child_id=` | `OnboardingPreferencesPage` / `OnboardingExamSelectPage` |
| `/schedule/day/:scheduleId/:dayNumber` | `day_detail` | **Student or Parent** (role derived from **session**, never `extra` — `ARC04-GAP-02`) | Path `scheduleId`, `dayNumber` (int ≥1) | `DayDetailPage` (`schedule`) |
| `/design-system` | — | `kDebugMode` only | — | `DesignSystemCatalogPage` |
| `*` (unmatched) | — | Any | — | In-shell `NotFoundPage` (`errorBuilder`) |

### F.2 Student Routes (Existing Frozen Paths + New Additions)

| Path | Shell Branch | Access | Parameters / Query | Target Screen |
|---|---|---|---|---|
| `/child/dashboard` | Home | Student | — | `ChildDashboardPage` |
| `/child/mentor` | Mentor | Student | `?micro_topic_id=` (optional) | `HermesMentorPage` |
| `/child/tests` · `/child/tests/:testId` · `/child/tests/:testId/instructions` · `/child/tests/:testId/submission` | Tests | Student | `testId`; `?exam_type=`, `?exam_date=` | `ChildTestsHubPage`, `ChildTestInstructionsPage`, `ChildSubmissionStatusPage` |
| **`/child/tests/:testId/runner`** *(outside shell)* | Fullscreen | Student | `testId` | `ChildTestRunnerPage` (`PopScope` guard) |
| `/child/analytics/processing/:testId` *(outside shell)* | Fullscreen | Student | `testId` | `AiProcessingStatusPage` |
| `/child/results` · `/child/results/detail/:analyticsId` | Tests / Results | Student | `?analyticsId=` or path `analyticsId` | `ChildResultsPage` |
| `/child/results/:testId` | Tests | Student | `testId` | Legacy alias → redirect to submission status / resolved `analyticsId` (`PAR07-GAP-01`) |
| `/child/pyq` | Practice | Student | `?exam=&subject=&chapter=&year=` (filter state) | `PyqBankPage` |
| `/child/tests/custom/step1` · `/step2` · `/report` | Fullscreen / Practice | Student | `?testId=` (report) | `CtgStep1Page`, `CtgStep2Page`, `CustomTestReportCardPage` |
| **`/child/tests/custom/runner`** *(outside shell)* | Fullscreen | Student | `?testId=` | `CustomTestRunnerPage` (`PopScope` guard) |
| `/child/schedule?scheduleId=` | More → Schedule | Student | `?scheduleId=` | `ChildSchedulePage` |
| `/child/revision` · `/child/revision/notebook?notebookId=` | More → Revision | Student | `notebookId` (drop `title` query param — `ARC04-GAP-04`) | `RevisionHubPage`, `NotebookQuestionsPage` |
| `/child/ai-hub` | More → AI Hub | Student | — | `AiHubPage` |
| `/child/tools` | More → Tools | Student (Premium for rank) | — | `ExamToolsPage` |
| `/child/homework/join` | More → Homework | Student | `?code=` (optional prefill) | `HomeworkJoinPage` |
| **`/child/subscription`** *(new — `GAP-03`)* | More → Subscription | Student | — | `SubscriptionPage` (role-aware) |
| **`/child/profile` · `/child/settings` · `/child/reminders` · `/help`** *(new)* | More | Student | — | Student profile/settings, `ReminderCenterPage`, `HelpPage` |

### F.3 Parent Routes (Existing Frozen Paths + New Shell)

| Path | Shell Branch | Access | Parameters / Query | Target Screen |
|---|---|---|---|---|
| `/parent/dashboard` | Dashboard | Parent | `?child_id=` | `ParentDashboardPage` |
| `/parent/results` · `/parent/results/detail/:analyticsId` | Results | Parent (linked child) | `?child_id=`, `?analyticsId=` / path `analyticsId` | `ParentResultsPage` (preserve `childId` on detail) |
| `/parent/schedule/:childId` · `/parent/schedule/history/:childId` · `/parent/schedule/generate/:childId` | Schedule | Parent (linked child) | `childId`; `?analyticsId=` | `ParentScheduleViewerPage`, `ScheduleHistoryPage`, `ScheduleGeneratePage` |
| `/parent/reports?child_id=` | Weekly Report & Daily Parent Briefings | Parent (Premium for AI/voice) | `?child_id=` | `WeeklyReportPage` |
| `/parent/goals?child_id=` | More → Goals | Parent | `?child_id=` | `GoalsPage` |
| `/parent/schedule-test` · `/parent/scheduled-tracker` · `/parent/schedule-success` | More → Diagnostic Scheduling | Parent | `?child_id=` | `ScheduleTestPage`, `ScheduledTestsTrackerPage`, `ScheduleSuccessPage` |
| `/parent/child-profile` · `/parent/child-profile/create` · **`/parent/child-profile/edit/:childId`** *(register missing edit route — `PAR04-GAP-06`)* | More → Children | Parent | `childId`; `?next=onboarding_exam` | `ChildProfileViewPage`, `ChildProfileCreatePage`, `ChildProfileEditPage` |
| `/parent/homework-builder` · `/parent/classroom-analytics?code=` | More → Homework & Codes | Parent (builder gated by `GAP-015`) | `?code=` | `HomeworkBuilderPage` (per policy), `ClassroomAnalyticsPage` |
| `/parent/subscription` | More → Subscription & Plans | Parent | — | `SubscriptionPage` |
| `/parent/settings` · **`/parent/reminders` · `/help`** *(new)* | More | Parent | — | `ParentSettingsPage`, `ReminderCenterPage`, `HelpPage` |

### F.4 SuperAdmin Routes (New — `ADM-19` Canonical)

| Path | Access | Target Screen (`features/superadmin/`) |
|---|---|---|
| `/superadmin` (`/superadmin/dashboard` alias) | SuperAdmin | `AdminDashboardPage` |
| `/superadmin/users` · `/superadmin/students/:childId` · `/superadmin/parents/:parentId` | SuperAdmin | `AdminUsersPage`, `AdminStudent360Page`, `AdminParent360Page` |
| `/superadmin/roles` | SuperAdmin | `AdminRolesPage` |
| `/superadmin/plans` · `/superadmin/subscriptions` · `/superadmin/payments` | SuperAdmin | `AdminPlansPage`, `AdminSubscriptionsPage`, `AdminPaymentsPage` |
| `/superadmin/content` · `/superadmin/syllabus` · `/superadmin/questions` · `/superadmin/assessments` · `/superadmin/issues` | SuperAdmin | `AdminContentPage`, `AdminSyllabusPage`, `AdminQuestionsPage`, `AdminAssessmentsPage`, `AdminIssuesPage` |
| `/superadmin/ai-config` · `/superadmin/analytics` · `/superadmin/settings` · `/superadmin/audit` | SuperAdmin | `AdminAiConfigPage`, `AdminAnalyticsPage`, `AdminSettingsPage`, `AdminAuditLogsPage` |

---

## G. Navigation State & Deep-Link Safety Rules

1. **Never trust `extra` for identity or required data (`ARC04-GAP-02`):**
   - Replace `isParent: extra?['isParent'] ?? false` with `final isParent = ref.read(sessionManagerProvider).currentSession?.role == AppRole.parent`.
   - Read `state.extra` via safe type checks (`final extra = state.extra; final map = extra is Map<String, dynamic> ? extra : null;`) — never `as` casts that crash on cold restore.
   - Load `ParentResultsPage` child context from the fetched report's `student_id` when `childId` is empty.
2. **Sanitize `?redirect=`:** Accept only relative paths starting with `/` (not `//`) that match the authenticated role's prefix (`/child/`, `/parent/`, `/superadmin/`, or shared `/schedule/`). Reject `http(s)://`, `javascript:`, and cross-role paths → fall back to role home.
3. **Canonical ID semantics (`PAR07-GAP-01`):**
   - `:testId` identifies a test attempt/assignment (`diagnostic_tests.test_id`).
   - `:analyticsId` identifies a generated report (`analytics_reports.analytics_id`).
   - Never pass `testId` into `ChildResultsPage(analyticsId: ...)`; resolve via `/child/analytics/processing/:testId` or submission status first.
4. **Register every `AppRoutes` constant:** Any `static const String` path in `routes.dart` must have a matching `GoRoute` (or explicit redirect) verified by an automated route-table test (`PAR04-GAP-06`).
5. **In-shell `errorBuilder`:** Render `NotFoundPage` inside the active role's shell with "Go to Dashboard" so users never hit a dead-end system error screen.

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Migrate `ChildShellPage` → `StudentShellPage` with `StatefulShellRoute.indexedStack` (`ARC04-GAP-01`):**
   - Create 5 `StatefulShellBranch`es (Home, Mentor, Tests, Practice/PYQ, More) with `navigatorKey`s so each tab keeps its `Navigator` stack, scroll offset, and loaded state.
   - On wide screens (`≥768dp`), render `NavigationRail` / frosted sidebar instead of `NavigationBar` (`SHR-10` §E.4).
2. **Build `ParentShellPage` & `SuperAdminShellPage`:** Mirror the same `StatefulShellRoute.indexedStack` pattern (5 tabs + drawer/More) per §D.2 and `PAR-17` / `ADM-19`.
3. **Split `app_router.dart` (581 lines) into `guards.dart` + `auth_routes.dart` + `student_routes.dart` + `parent_routes.dart` + `superadmin_routes.dart` (`ARC-01` §G):**
   - `appRouterProvider` watches `activeSessionProvider` (or bridges `refreshListenable`) and gates on `sessionBootstrapProvider` (`ARC-03` Step 1).
   - Preserve all existing path strings and `/auth/login-parent` aliases via `redirect` to canonical routes; add missing `/parent/child-profile/edit/:childId`, `/child/subscription`, `/help`, and `/superadmin/*`.
4. **Harden page builders & `PopScope`:**
   - Remove all unchecked `state.extra as` casts; derive `isParent` from session; wrap test runners in `PopScope` with draft-save confirmation; add `errorBuilder` rendering in-shell `NotFoundPage`.
5. **Bridge Web route parity:** Ensure Flutter paths match Web `App.tsx` canonical paths documented in `STU-21`, `PAR-17`, and `ADM-19` so shared deep links (e.g., from email reports or WhatsApp) open the same screen on Web and Android App Links (App Links configuration is post-MVP unless approved).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Add bootstrap-aware, reactive guards (`ARC03-GAP-02`, `ARC04-GAP-04`):** Implement `guards.dart` with `resolveRedirect` + `sanitizeInternalRedirect`; wire `activeSessionProvider`/`refreshListenable` and `sessionBootstrapProvider`; include `/auth/*` aliases | Cold start, login, logout, and wrong-role navigation all redirect deterministically | `ARC-03` Step 1 |
| 2 | **Migrate Student shell to `StatefulShellRoute.indexedStack` (`ARC04-GAP-01`):** Convert `ChildShellPage` → `StudentShellPage` with 5 indexed branches + tablet rail | Switching Student tabs preserves scroll, filters, and loaded data | Step 1; `SHR-10` |
| 3 | **Fix deep-link & `extra` hazards + register missing routes (`ARC04-GAP-02`/`03`):** Derive `DayDetailPage.isParent` from session; safe-cast `extra`; register `/parent/child-profile/edit/:childId`, `/child/subscription`, `/help`; drop `title` query param on notebook route; add in-shell `errorBuilder` | Cold-open day view shows Parent actions for Parents; zero `TypeError` on `extra`; unknown URLs show in-shell 404 | Step 1; `GAP-03` |
| 4 | **Split `app_router.dart` into per-persona route modules:** Extract `auth_routes.dart`, `student_routes.dart`, `parent_routes.dart`, `superadmin_routes.dart` | `app_router.dart` <150 lines; every route covered by table tests | Steps 1–3 |
| 5 | **Build `ParentShellPage` & `SuperAdminShellPage` (`ARC04-GAP-01`/`03`):** Add Parent 5-tab shell and SuperAdmin 5-tab + drawer/rail shell with all §F.4 routes | All 3 personas have persistent, role-isolated navigation | `PAR-19` Wave 1; `ADM-21` Wave 1 |
| 6 | **Implement `PopScope` Back-button contract:** Root-tab → Dashboard → exit; fullscreen test runners confirm exit & keep wall-clock timer/draft | Predictable Android Back behavior on phones & tablets | Steps 2–5 |
| 7 | **Run full navigation & deep-link test matrix (§J):** Route-table completeness, guard matrix, cold-open deep links, tab state preservation, Back behavior on Android device | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC04-T01` | Every `AppRoutes` path resolves | Unit test (`routes.dart` ↔ `GoRouter` table) | 100% of declared route constants match a `GoRoute` or explicit redirect (`PAR04-GAP-06`); `/parent/child-profile/edit/:childId` resolves |
| `ARC04-T02` | Role guard matrix | Widget/router test | Unauthenticated `/parent/*`, `/child/*`, `/superadmin/*` → respective login with `?redirect=`; Student token on `/parent/*`/`/superadmin/*` → `/child/dashboard`; Parent on `/child/*` → `/parent/dashboard` |
| `ARC04-T03` | Safe `?redirect=` validation | Unit test | Internal role-matching path restored after login; `https://evil.example`, `//evil.example`, and cross-role redirects rejected |
| `ARC04-T04` | Tab state preservation (`ARC04-GAP-01`) | Widget test | Scroll PYQ list & set filter → switch to Dashboard → return to PYQ → scroll offset & filter preserved (`StatefulShellRoute.indexedStack`) |
| `ARC04-T05` | Cold-open `/schedule/day/:scheduleId/:dayNumber` as Parent (`ARC04-GAP-02`) | Widget test | With Parent session and `extra == null`, `isParent == true` and schedule fetched by ID |
| `ARC04-T06` | Malformed `extra` & `analyticsId` vs `testId` (`PAR07-GAP-01`) | Widget test | Wrong-type `extra` never throws `TypeError`; `testId` is never passed as `analyticsId` to results viewer |
| `ARC04-T07` | Unknown route 404 (`ARC04-GAP-03`) | Widget + Android device | `/child/typo`, `/parent/typo`, `/superadmin/typo` render in-shell `NotFoundPage` with working "Go to Dashboard" |
| `ARC04-T08` | SuperAdmin cold-open & session routing (`GAP-02`, `ADM19-GAP-05`) | Widget/router test | Admin JWT opens `/superadmin` shell (never `/parent/*` or `/child/*`); all 14 admin destinations reachable |
| `ARC04-T09` | Android Back behavior | Widget + physical device | Detail → branch root → Dashboard → exit prompt; Back inside test runner shows draft/timer confirmation |
| `ARC04-T10` | Alias compatibility | Router test | `/auth/login-parent`, `/auth/register-parent`, `/auth/login-child`, `/child/tests/:testId`, `/child/results/:testId` resolve without loops |
| `ARC04-T11` | Static/dynamic segment precedence | Router test | `/parent/schedule/history/c1` resolves to `ScheduleHistoryPage`, not `ParentScheduleViewerPage(childId: 'history')` |
| `ARC04-T12` | Route module size & boundaries | Static check | `app_router.dart` <150 lines; pages navigate via `AppRoutes` helpers, not hardcoded strings |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC04-GAP-01` (P1 — Stateless `ShellRoute` recreates Student tabs on switch; no Parent or SuperAdmin shells):**
   - **Evidence:** `app_router.dart:352-353` uses `ShellRoute`; `child_shell_page.dart:62` calls `context.go(...)`. Parent routes (`:216-348`) are flat; SuperAdmin has 0 routes (`GAP-02`, `PAR17-GAP-05`, `ADM19-GAP-05`).
   - **Required fix:** Steps 2 & 5 (`StatefulShellRoute.indexedStack`).

2. **`ARC04-GAP-02` (P1 — Cold-open `isParent=false`, unchecked `extra as` casts, missing edit-profile route & dual-purpose test/result paths):**
   - **Evidence:** `app_router.dart:560` (`extra?['isParent'] ?? false`), `:334` & `:551` (`as` casts), `:258-262` (`childId: ''`), `routes.dart:69` edit constant unregistered, `:388-421` `/child/results/:testId` → `ChildSubmissionStatusPage` (`PAR17-GAP-04`, `PAR04-GAP-06`, `PAR07-GAP-01`).
   - **Required fix:** Step 3.

3. **`ARC04-GAP-03` (P1 — No `errorBuilder`, missing Student Subscription/Settings/Reminders/Help routes & 581-line monolithic router):**
   - **Evidence:** `app_router.dart` (581 lines) has no `errorBuilder`, no `/child/subscription` (`GAP-03`), no `/help`, and no `/superadmin/*`.
   - **Required fix:** Steps 3–5.

4. **`ARC04-GAP-04` (P2 — Lost return URLs, alias guard inconsistency, `/welcome` hardcoded initial location & query-param notebook title):**
   - **Evidence:** `app_router.dart:118` (`initialLocation: '/welcome'`), `:144-153` (no `?redirect=`), `:128-133` vs `:267-274` (`/auth/*` aliases), `:495-496` (`title` query param).
   - **Required fix:** Steps 1 & 3.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Keep **path-based deep links** (not `extra`-driven navigation) as the default everywhere; use `extra` only to avoid a loading shimmer when data is already in memory.
- **Recommendation:** Defer Android App Links / iOS Universal Links (`assetlinks.json`, Associated Domains) until Web staging/production domains are finalized; design routes now so enabling them later requires zero path changes.
- **Assumption:** Existing `/child/*` and `/parent/*` paths remain frozen for backward compatibility even though UI display names use "Student" (`STU-21`).
