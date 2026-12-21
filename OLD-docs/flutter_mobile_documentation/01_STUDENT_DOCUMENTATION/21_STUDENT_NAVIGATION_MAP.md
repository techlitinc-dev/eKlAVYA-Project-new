# Student Module — Navigation Map (Routes, Role Guards, Shell Tabs & Deep Links)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Portal Navigation Map (GoRouter Routes, Role-Isolated Redirects, Bottom-Nav Shell, Fullscreen Runners & Deep-Link Contracts) |
| **Persona** | Student (primary); Parent & SuperAdmin route isolation boundaries documented where shared routes exist (`/schedule/*`) |
| **Module ID** | `STU-21` |
| **Priority** | **P1** (Student Subscription/Help/Notifications/Profile routes missing `STU21-GAP-01`; completed-test results route opens `ChildSubmissionStatusPage` dead-end `STU21-GAP-02`; `extra`-dependent & ignored URL params break refresh/role state `STU21-GAP-03`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-02`–`STU-20` (all Student feature screens), `STU-15` (shared `/schedule/*`), `PAR-01` / `PAR-17` (Parent route guard & navigation) |
| **Current implementation status** | **Implemented:** 22 Student-matching route registrations in `app_router.dart` behind role-isolated guards + 5-tab `ChildShellPage` + GAP-033 `DayDetailPage` backend reload · **Gaps:** `/child/subscription`, `/child/help`, `/child/notifications`, `/child/profile`, `/child/settings` **do not exist** (`STU21-GAP-01`); `/child/results/:testId` renders **`ChildSubmissionStatusPage`** instead of results (`STU21-GAP-02`); plain `ShellRoute` + `context.go` **resets all tab state/scroll on every switch** (`STU21-GAP-04`); **no `GoRouter.errorBuilder`** (`STU21-GAP-05`); Student logout lands on Parent `/welcome` and unauthenticated `/schedule/*` redirects to `/parent/login` (`STU21-GAP-06`) |
| **Source files analysed** | `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/child/presentation/pages/{child_shell_page,child_dashboard_page,child_profile_view_page,child_profile_edit_page}.dart`, `Android_App/lib/features/custom_test/presentation/pages/{custom_test_runner_page,custom_test_report_card_page}.dart`, `Android_App/lib/features/schedule/presentation/pages/{child_schedule_page,day_detail_page}.dart`, `Android_App/lib/features/revision/presentation/pages/revision_hub_page.dart`, `Android_App/lib/features/tools/presentation/pages/exam_tools_page.dart`, `Android_App/lib/features/ai_hub/presentation/pages/ai_hub_page.dart` |

---

## B. Module Purpose

- **Why it exists:** Defines the single source of truth for **how a student moves through the Flutter app** — which URLs exist, which widget each URL builds, how role guards keep Parent and Student sessions isolated, how the 5-tab shell behaves, and which screens survive browser refresh, Android process death, or cross-device deep links.
- **Who uses it:** Flutter developers implementing or debugging navigation, QA engineers writing deep-link/RBAC tests, and coding agents adding new Student screens without creating duplicate or shadowed routes.
- **Expected outcome:** Every Student feature (`STU-01`–`STU-20`) has an explicit, guarded, refresh-safe route; back navigation and tab switching preserve context; and unauthorized roles are redirected cleanly.

---

## C. Existing Application Analysis

### C.1 Router Architecture (`Android_App/lib/router/app_router.dart`)
- **Provider:** `appRouterProvider` (`lines 114-581`) creates a single `GoRouter` with `initialLocation: AppRoutes.parentWelcome` (`/welcome`).
- **No `errorBuilder` / `errorPageBuilder` (`STU21-GAP-05`):** Unknown or unregistered paths fall through to GoRouter's default exception/error UI rather than a branded recovery screen.
- **Top-level structure:**
  1. Public Parent auth routes (`/welcome`, `/parent/register`, `/parent/login`, `/parent/verify-*`, `/parent/forgot-password`) + `/auth/login-parent`, `/auth/register-parent`.
  2. Public **Student login**: `/auth/login-child` (`AppRoutes.childLogin` / `loginChild`, `lines 209-213`). **There is no `/child/login` path** — `/auth/login-child` is the only student login URL.
  3. Parent-protected routes (`/parent/*`, plus `/parent/schedule/*` and `/parent/schedule/history/:childId`).
  4. **`ShellRoute` (`lines 352-507`)** wrapping 19 Student routes in `ChildShellPage` (persistent bottom `NavigationBar`).
  5. **Fullscreen routes outside the shell (`lines 510-571`):** exam runners (`/child/tests/:testId/runner`, `/child/tests/custom/runner`), shared `/schedule/day/:scheduleId/:dayNumber`, and Parent schedule generator/viewer/history.
  6. Debug-only `/design-system` (`kDebugMode` only, line 574).

### C.2 Redirect & Role Guards (`app_router.dart:119-166`, `resolveChildRedirect` lines 102-111)
- **Parent guard (`lines 125-146`):**
  - `isParentSession = isAuthenticated && !session.isStudent`.
  - Authenticated parent on `/welcome` or `/parent/login` → `/parent/dashboard`.
  - Non-parent (unauthenticated, expired, or **Student**) visiting any `/parent/*` (except auth routes) → `/parent/login`.
  - **Consequence:** `ChildProfileViewPage` is mounted at `/parent/child-profile` (`lines 282-286`), so **students cannot open it** (they are redirected to `/parent/login`).
- **Shared schedule guard (`lines 150-153`):**
  - Any `/schedule/*` requires *some* non-expired session; unauthenticated users → **`/parent/login`** (even if they are a student — `STU21-GAP-06`).
- **Student guard (`resolveChildRedirect`, lines 102-111, 157-163):**
  - `childAuthenticated = session != null && session.isStudent && !session.isExpired()`.
  - Unauthenticated or **Parent** session on any `/child/*` → `/auth/login-child`.
  - Authenticated student on `/auth/login-child` → `/child/dashboard`.
  - **Note:** `/child` (exact, without trailing slash) does **not** match `location.startsWith('/child/')` and has no route registered → hits missing-route error.

### C.3 Student Shell (`child_shell_page.dart`)
- **Bottom tabs (`kChildTabs`, lines 11-16):**
  | Index | Label | Route | Icon |
  |---|---|---|---|
  | 0 | `Dashboard` | `/child/dashboard` | `Icons.home_rounded` |
  | 1 | `Mentor` | `/child/mentor` | `Icons.psychology_rounded` |
  | 2 | `PYQ` | `/child/pyq` | `Icons.menu_book_rounded` |
  | 3 | `Tests` | `/child/tests` | `Icons.assignment_rounded` |
  | 4 | `More` | Opens modal bottom sheet | `Icons.grid_view_rounded` |
- **`More` sheet destinations (`kChildMoreDestinations`, lines 19-25):**
  1. `Revision Hub` → `/child/revision`
  2. `AI Hub` → `/child/ai-hub`
  3. `Exam Tools` → `/child/tools`
  4. `Join Homework` → `/child/homework/join`
  5. `Study Schedule` → `/child/schedule`
  - Uses deferred `router.push(dest.path)` after sheet pop (`lines 111-118`) to avoid mid-pop tree races.
  - **Missing entries (`STU21-GAP-01`):** `Subscription & Plans` (`STU-18`), `My Test Results & Analytics` list/history (`STU-11` — reachable only via Dashboard cards), `Profile & Settings` (`STU-03`), `Help & Support` (`STU-20`), `Notifications` (`STU-19`).
- **Tab-state loss on switch (`STU21-GAP-04`):**
  - Uses plain `ShellRoute` (not `StatefulShellRoute.indexedStack`), and tab taps call `context.go(kChildTabs[index].path)` (`line 62`).
  - Every tab switch **disposes the previous page and its `autoDispose` controllers**, resetting scroll position, selected sub-tabs (`RevisionHubPage` → Flashcards, `AiHubPage` → Snap & Solve, `HermesMentorPage` → Socratic Chat), and re-fetching all providers.
- **Active-tab resolution (`resolveChildTabIndex`, lines 29-41):**
  - Prefix match on the 4 tab paths; `/child/results*` and `/child/analytics*` map to `Tests` (index 3); everything else maps to `More` (index 4).

### C.4 Student Profile & Settings Routing Reality (`STU21-GAP-01`)
- `ChildProfileViewPage` (`child_profile_view_page.dart`) is titled **"Child Profile"**, imports `parent_dashboard_controller.dart` and `child_profile_delete_dialog.dart`, and is mounted **only** at `/parent/child-profile` (`app_router.dart:282-286`).
- `ChildProfileEditPage` (`child_profile_edit_page.dart`) requires an in-memory `ChildProfileResponse profile` constructor argument (`line 22`) and is pushed imperatively from `ChildProfileViewPage`; `AppRoutes.nameChildProfileEdit` / `parentChildProfileEdit` (`routes.dart:35, 69`) are **never registered as a `GoRoute`**.
- `ChildDashboardPage` has **only a Logout action** in its app bar (`child_dashboard_page.dart:45-50`) — no Profile or Settings icon, and logout navigates to **`AppRoutes.parentWelcome` (`/welcome`)** (`STU21-GAP-06`).

---

## D. Feature Inventory (Navigation Capabilities)

| Capability | Description | User action | Expected behaviour | Status | Route / guard | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Role-Isolated Route Guards | Keep Student and Parent sessions out of each other's portals | Deep-link or navigate to `/child/*` or `/parent/*` | Wrong role → respective login page; authenticated user on own login → dashboard | Fully implemented | `redirect` (`app_router.dart:119-166`) | Student vs Parent JWT | Unauthenticated `/schedule/*` always sends to `/parent/login` (`STU21-GAP-06`); `/child` exact unhandled |
| Persistent Bottom-Nav Shell | Switch between Dashboard, Mentor, PYQ, Tests & More | Tap bottom `NavigationBar` | Instant tab switch preserving scroll & sub-tab state | Partially implemented (P2) | `ShellRoute` + `ChildShellPage` | Student session | Plain `ShellRoute` + `context.go` destroys state on every switch (`STU21-GAP-04`) |
| More Sheet Secondary Destinations | Open Revision Hub, AI Hub, Exam Tools, Join Homework, Study Schedule | Tap `More` → destination | Sheet closes cleanly, then pushes route | Partially implemented | `kChildMoreDestinations` | Student session | Missing Subscription, Results History, Profile/Settings, Help (`STU21-GAP-01`) |
| Diagnostic Test Flow Navigation | Instructions → Runner (fullscreen) → Submission Status → AI Processing → Results | Tap scheduled test → Start → Submit → View Results | Correct screen per attempt state; refresh-safe | Partially implemented (P1) | `/child/tests/:testId/*`, `/child/analytics/processing/:testId`, `/child/results*` | Student self | `/child/results/:testId` opens `ChildSubmissionStatusPage` (fresh-device dead-end for completed tests, `STU21-GAP-02`) |
| Custom Test Generator (CTG) Navigation | Step 1 → Step 2 → Fullscreen Runner → Report Card | Build custom test → run → view report | Refresh restores in-progress test locally; report fetches by `testId` | Mostly implemented | `/child/tests/custom/{step1,step2,runner,report}` | Student self | Runner cold-open on a new device/cleared storage has no backend `GET` fallback (`STU08`) |
| Learning Tools Navigation | AI Hub (Snap & Solve / Text), Revision Hub (Flashcards / Notebooks / Errors), Hermes (Chat / Quiz), Exam Tools | Open from `More` or bottom tab | Sub-tabs addressable via URL (`?tab=`) so back/refresh stay in place | Partially implemented (P2) | `/child/ai-hub`, `/child/revision`, `/child/mentor`, `/child/tools` | Student self | Sub-tabs stored only in widget/controller state, not URL (`STU21-GAP-03`) |
| Shared Schedule Day Deep Link | Open a specific schedule day from Student or Parent portal | Tap day card or open `/schedule/day/:scheduleId/:dayNumber` | Reloads from backend if `extra` absent; role-appropriate actions & back target | Partially implemented (P2) | `/schedule/day/:scheduleId/:dayNumber` | Any authenticated session (owner/linked parent checked by API) | `isParent` lost on refresh (`STU15-GAP-10`); cold-open back button dead-ends (`STU21-GAP-06`) |
| Subscription, Profile, Help & Notification Routes | Open billing, profile/settings, help & inbox | Tap `More` / paywall / app bar | Guarded Student routes exist | **Not implemented (P1)** | None registered | Student session | `/child/subscription`, `/child/profile`, `/child/settings`, `/child/help`, `/child/notifications` missing (`STU21-GAP-01`) |
| Unknown Route Recovery | Branded 404 / recovery screen for mistyped or retired links | Open invalid `/child/...` URL | Branded page with `Go to Dashboard` | **Not implemented (P2)** | `GoRouter.errorBuilder` absent | Any | Framework error screen (`STU21-GAP-05`) |

---

## E. Screen-by-Screen Documentation (Route & Deep-Link Specification)

### E.1 Complete Student Route Inventory (Verified in `app_router.dart`)

#### A. Authentication (Public)
| Path | Name | Widget | Shell? | Params | Refresh / Deep-link behavior | Module |
|---|---|---|---|---|---|---|
| `/auth/login-child` (alias const `loginChild`) | `child_login` | `ChildLoginPage` | No | — | Authenticated student → redirected to `/child/dashboard`; Parent session can view (logging in overwrites/switches scope) | `STU-01` |

#### B. Inside `ChildShellPage` (Bottom Navigation Visible)
| Path | Name | Widget | Path / Query params | Refresh / Deep-link behavior | Module |
|---|---|---|---|---|---|
| `/child/dashboard` | `child_dashboard` | `ChildDashboardPage` | — | Fully refresh-safe; re-fetches dashboard providers | `STU-02` |
| `/child/mentor` | `child_mentor` | `HermesMentorPage` | None (`_tab` in widget state) | Resets to `Socratic Chat` tab; chat history in memory lost (`STU16-GAP-06`) | `STU-16` |
| `/child/pyq` | `child_pyq` | `PyqBankPage` | None (filters in controller) | Reloads default PYQ list; filter/scroll state reset | `STU-07` |
| `/child/tests` | *(unnamed)* | `ChildTestsHubPage` | — | Refresh-safe; re-fetches scheduled & custom tests | `STU-09` |
| `/child/tests/:testId` | *(unnamed)* | `ChildTestInstructionsPage` | `testId`; `?exam_type=`, `?exam_date=` | Reloads instructions by `testId` | `STU-09` |
| `/child/tests/:testId/instructions` | `child_test_instructions` | `ChildTestInstructionsPage` | `testId`; `?exam_type=`, `?exam_date=` | Reloads instructions by `testId` | `STU-09` |
| `/child/tests/:testId/submission` | `child_submission_status` | `ChildSubmissionStatusPage` | `testId` | Known P1: completed tests on fresh devices hit `ineligibleCompleted` (`STU-11`) | `STU-10`, `STU-11` |
| `/child/analytics/processing/:testId` | `child_ai_processing` | `AiProcessingStatusPage` | `testId` | Polls analytics status for `testId` (sync-backend `202` caveat in `STU-11`) | `STU-11` |
| `/child/results` | *(unnamed)* | `ChildResultsPage` | `?analyticsId=` | With `analyticsId` loads that report; **without** `analyticsId` lacks a history picker (`STU-11`) | `STU-11` |
| `/child/results/:testId` | `child_results` | **`ChildSubmissionStatusPage`** | `testId` | **Misrouted (`STU21-GAP-02`):** builds submission status, **not** `ChildResultsPage` | `STU-11` |
| `/child/results/detail/:analyticsId` | `child_results_detail` | `ChildResultsPage` | `analyticsId` | Loads report by `analyticsId` — preferred deep link | `STU-11` |
| `/child/schedule` | `child_schedule` | `ChildSchedulePage` | `?scheduleId=` (**ignored** by widget, `STU15-GAP-11`) | Always loads active schedule | `STU-15` |
| `/child/tests/custom/step1` | `child_ctg_step1` | `CtgStep1Page` | — | Resets wizard to step 1 | `STU-08` |
| `/child/tests/custom/step2` | `child_ctg_step2` | `CtgStep2Page` | — | Depends on Step 1 state in `CtgController`; cold-open without step 1 needs guard/redirect to step 1 | `STU-08` |
| `/child/tests/custom/report` | `child_custom_report` | `CustomTestReportCardPage` | `?testId=` | Calls `loadAnalysis(testId)` from backend — refresh-safe when `testId` present | `STU-08` |
| `/child/homework/join` | `child_homework_join` | `HomeworkJoinPage` | None (`?code=` not read) | Refresh-safe; manual code entry | `STU-08` |
| `/child/ai-hub` | `child_ai_hub` | `AiHubPage` | None (`activeTab` in controller) | Resets to `Snap & Solve` tab (`STU-12`) | `STU-12`, `STU-13` |
| `/child/revision` | `child_revision` | `RevisionHubPage` | None (`activeTab` in controller) | Resets to `Flashcards` tab (`STU14-GAP-11`) | `STU-14` |
| `/child/revision/notebook` | `child_revision_notebook` | `NotebookQuestionsPage` | `?notebookId=`, `?title=` | Calls `openNotebook(notebookId)` in post-frame — refresh-safe when `notebookId` valid (`STU-14`) | `STU-14` |
| `/child/tools` | `child_tools` | `ExamToolsPage` | None (`activeTab` in controller) | Resets to broken `OMR Grader` tab (`STU17-GAP-01`) | `STU-17` |

#### C. Fullscreen Routes Outside `ChildShellPage` (Distraction-Free / Shared)
| Path | Name | Widget | Params / `extra` | Refresh / Deep-link behavior | Module |
|---|---|---|---|---|---|
| `/child/tests/:testId/runner` | `child_test_runner` | `ChildTestRunnerPage` | `testId` | Guarded by `/child/*` student check; restores CBT local state (`STU-10` 24h-lock caveat) | `STU-10` |
| `/child/tests/custom/runner` | `child_custom_runner` | `CustomTestRunnerPage` | `?testId=` | Restores from **local storage only** (`restoreTestFromLocal`); new device/cleared storage shows *"Test payload unavailable"* (no backend GET fallback) | `STU-08` |
| `/schedule/day/:scheduleId/:dayNumber` | `day_detail` | `DayDetailPage` | `scheduleId`, `dayNumber`; `extra: {day, schedule, isParent}` | **GAP-033:** fetches schedule by `scheduleId` when `extra == null`; **`isParent` resets to `false`** (`STU15-GAP-10`); cold-open back button has no stack fallback (`STU21-GAP-06`) | `STU-15`, `PAR-12` |

#### D. Missing Student Routes Referenced by Approved Modules (`STU21-GAP-01`)
| Proposed Path | Purpose | Module | Current behavior if navigated to |
|---|---|---|---|
| `/child/subscription` | Student Plans, Razorpay checkout, status, history | `STU-18` | **Unregistered** (`SubscriptionPage` exists only at `/parent/subscription`) → GoRouter error |
| `/child/profile` | Student read-only academic/personal profile | `STU-03`, `STU-04` | **Unregistered** (`ChildProfileViewPage` is Parent-only at `/parent/child-profile`) |
| `/child/settings` | Language, preferences, logout, about | `STU-03` | **Unregistered** (no Student Settings screen exists) |
| `/child/results` (with history list) | `My Test Results & Analytics` index | `STU-11` | Route exists, but renders `ChildResultsPage(analyticsId: null)` rather than a navigable history list |
| `/child/notifications` | Notification Center | `STU-19` | **Unregistered / feature not implemented** |
| `/child/help` | Help & Support / My Reports | `STU-20` | **Unregistered / feature not implemented** |

### E.2 Navigation Tree Diagram

```mermaid
flowchart TD
    Start["App Start (/welcome)"] --> Guard{"Session check"}
    Guard -->|"Student JWT (valid)"| Shell["ChildShellPage (Bottom Nav)"]
    Guard -->|"Parent JWT (valid)"| ParentDash["Parent Portal (/parent/dashboard)"]
    Guard -->|"No / expired session"| AuthChoice["/welcome or /auth/login-child"]

    subgraph Shell["Student Shell (Plain ShellRoute -> context.go resets state)"]
        T0["Tab 0: Dashboard<br/>/child/dashboard"]
        T1["Tab 1: Mentor<br/>/child/mentor"]
        T2["Tab 2: PYQ<br/>/child/pyq"]
        T3["Tab 3: Tests<br/>/child/tests"]
        T4["Tab 4: More Sheet"]
    end

    T0 -->|Test card| Instr["/child/tests/:testId/instructions"]
    T0 -->|Latest results card| SubMisroute["/child/results/:testId<br/>-> ChildSubmissionStatusPage [BUG STU21-GAP-02]"]
    T0 -->|Concept Wall banner| T1
    T0 -->|Study plan card| Sched["/child/schedule"]
    T0 -->|Logout icon| WelcomeBug["/welcome (Parent page) [STU21-GAP-06]"]

    T3 --> Instr
    T3 --> CTG1["/child/tests/custom/step1 -> step2"]
    T3 --> SubStat["/child/tests/:testId/submission"]
    SubStat -->|Submitted| Proc["/child/analytics/processing/:testId"]
    Proc -->|Ready| ResDetail["/child/results/detail/:analyticsId<br/>(ChildResultsPage)"]

    Instr -->|Start Test| Runner["/child/tests/:testId/runner<br/>(Fullscreen, outside shell)"]
    Runner -->|Submit| SubStat
    CTG1 --> CTGRun["/child/tests/custom/runner?testId=<br/>(Fullscreen, local restore only)"]
    CTGRun --> CTGRep["/child/tests/custom/report?testId="]

    T4 --> More1["/child/revision (Flashcards/Notebooks/Errors)"]
    T4 --> More2["/child/ai-hub (Snap & Solve / Text)"]
    T4 --> More3["/child/tools (OMR / Predictor / Cutoffs)"]
    T4 --> More4["/child/homework/join"]
    T4 --> More5["/child/schedule"]
    Sched --> Day["/schedule/day/:scheduleId/:dayNumber<br/>(Shared with Parent)"]

    T4 -.->|"MISSING [STU21-GAP-01]"| Missing["/child/subscription · /child/profile<br/>/child/settings · /child/help · /child/notifications"]
```

### E.3 Guard Decision Flow

```mermaid
flowchart TD
    A["Incoming location"] --> B{"Session exists & not expired?"}
    B -->|"No"| C{"Path prefix?"}
    C -->|"/child/*"| D["Redirect /auth/login-child"]
    C -->|"/schedule/*"| E["Redirect /parent/login [role-unaware: STU21-GAP-06]"]
    C -->|"/parent/* (protected)"| F["Redirect /parent/login"]
    C -->|"Public auth / debug"| G["Allow"]
    B -->|"Yes"| H{"Session role"}
    H -->|"Student"| I{"Path prefix?"}
    I -->|"/parent/* (protected)"| F
    I -->|"/auth/login-child"| J["Redirect /child/dashboard"]
    I -->|"/child/* or /schedule/*"| G
    H -->|"Parent"| K{"Path prefix?"}
    K -->|"/child/*"| D
    K -->|"/welcome or /parent/login"| L["Redirect /parent/dashboard"]
    K -->|"/parent/* or /schedule/*"| G
    G --> M{"Route registered?"}
    M -->|"Yes"| N["Build widget"]
    M -->|"No (e.g. /child/subscription)"| O["GoRouter default error [no errorBuilder: STU21-GAP-05]"]
```

---

## F. API Documentation (Navigation-Triggered Entry Calls)

Navigation itself is client-side (`go_router`), but each route's entry triggers specific backend calls documented in the feature modules:

| Route entered | Primary entry API call(s) | Auth header | Feature module |
|---|---|---|---|
| `/auth/login-child` | `POST /api/auth/login/child` | None | `STU-01` |
| `/child/dashboard` | `GET /api/hermes/today`, dashboard home/tests/schedule providers | Student JWT | `STU-02` |
| `/child/mentor` | `GET /api/hermes/topics`, `GET /api/hermes/progress` | Student JWT | `STU-16` |
| `/child/pyq` | `GET /api/cpyqb/questions*` | Student JWT | `STU-07` |
| `/child/tests`, `/child/tests/:testId/instructions` | Student tests list & test detail (⚠️ P0 `correct_answer` leak in `GET /api/diagnostic-test/{test_id}`) | Student JWT | `STU-09` |
| `/child/tests/:testId/runner` | Start/resume attempt + local CBT store | Student JWT | `STU-10` |
| `/child/tests/:testId/submission`, `/child/results/:testId` | Submission status check (⚠️ fresh-device `ineligibleCompleted`) | Student JWT | `STU-10`, `STU-11` |
| `/child/results/detail/:analyticsId` | `GET /api/analytics/{analytics_id}` / report fetch | Student JWT | `STU-11` |
| `/child/schedule`, `/schedule/day/:scheduleId/:dayNumber` | `GET /api/schedule/student/{id}`, `GET /api/schedule/{schedule_id}`, `GET /api/schedule/progress/{id}` | Student or linked Parent JWT | `STU-15` |
| `/child/tests/custom/report?testId=` | `loadAnalysis(testId)` (`GET /api/custom-test/{test_id}/analysis`) | Student JWT | `STU-08` |
| `/child/revision`, `/child/revision/notebook` | `GET /api/rfc/...`, `GET /api/notebook/smart`, `GET /api/notebook/errors` | Student JWT | `STU-14` |
| `/child/ai-hub` | `POST /api/ai-hub/vision/ocr`, SSE `POST /api/ai-hub/chat/stream` | Student JWT | `STU-12`, `STU-13` |
| `/child/tools` | `GET /api/ai-hub/colleges/cutoffs` (Free), `POST /api/ai-hub/rank/predict` (Premium) | Student JWT | `STU-17` |
| `/parent/subscription` (Parent-only today) | `GET /api/payment/plans` | Public / Parent JWT | `STU-18`, `PAR-14` |

---

## G. Database Documentation

- **No direct database collections** belong to navigation. Route guards depend exclusively on the **local `SessionManager` state** (`Session.isStudent`, `Session.actorId`, `Session.isExpired()`, secure-storage token).
- **Session persistence across restart:**
  - On cold start, `SessionManager` restores the per-tab/session-bound credentials from secure storage (`per-tab-auth-v4`); until restoration completes, guards must not flash `/auth/login-child` for an already-authenticated user (verify splash/restore gate in `app_router.dart` — currently `redirect` reads `sessionManager.currentSession` synchronously).
  - Backend revocation (`assert_token_not_revoked`) is enforced on API calls, not in the client `redirect` — a revoked-but-unexpired token still passes client guards until the first `401` triggers session invalidation (`STU-01`).
- **URL vs. `extra` state:** `go_router` `state.extra` is **in-memory only** and is lost on web refresh, deep links, and Android process death. Any route requiring `extra` must have a URL-parameter fallback (`scheduleId`, `notebookId`, `testId`, `analyticsId`).

---

## H. Flutter Implementation Specification (No Code)

- **Register missing Student routes (`STU21-GAP-01`):**
  - In `routes.dart`, add:
    - `nameChildSubscription = 'child_subscription'`, `childSubscription = '/child/subscription'`
    - `nameChildProfile = 'child_profile'`, `childProfile = '/child/profile'`
    - `nameChildSettings = 'child_settings'`, `childSettings = '/child/settings'`
    - `nameChildHelp = 'child_help'`, `childHelp = '/child/help'`
    - `nameChildNotifications = 'child_notifications'`, `childNotifications = '/child/notifications'`
  - In `app_router.dart`, mount `SubscriptionPage` at `/child/subscription` (inside the Student guard); create Student read-only `ChildProfilePage` / `ChildSettingsPage` (`STU-03`), `HelpAndSupportPage` (`STU-20`), and `NotificationCenterPage` (`STU-19`).
  - Add `Subscription & Plans`, `My Test Results & Analytics`, `Help & Support`, and `Profile & Settings` to `kChildMoreDestinations` (or app-bar avatar menu).
- **Fix the results misroute (`STU21-GAP-02`):**
  - Change `/child/results/:testId` (`app_router.dart:416-421`) to a dedicated `ChildTestResultsResolverPage(testId:)` that resolves `testId → analyticsId` (via the student's analytics history / submission status API) and renders `ChildResultsPage(analyticsId: ...)` when graded, or redirects to `/child/tests/:testId/submission` only while grading is genuinely in progress — never stranding completed tests on *"No submission in progress"*.
  - Make `/child/results` render a real **My Test Results & Analytics** history list (from `analyticsRepository.getStudentHistory`) when `analyticsId` is absent (`STU-11`).
- **Make sub-tabs & shared pages URL-driven (`STU21-GAP-03`, `STU21-GAP-06`):**
  - Accept `?tab=` on `/child/ai-hub` (`snap|text`), `/child/revision` (`flashcards|notebooks|errors`), `/child/mentor` (`chat|quiz`), `/child/tools` (`predictor|cutoffs|omr`), and `/child/homework/join?code=`.
  - Honor `ChildSchedulePage.scheduleId` (read-only historical view when present).
  - On `DayDetailPage`, derive `isParent` from `sessionManager.currentSession.role` (not `extra`), and set the app-bar back fallback to `/child/schedule` for students or `/parent/schedule/{childId}` for parents when `!context.canPop()`.
  - Add a backend `GET /api/custom-test/{test_id}` recovery path (or explicit message) for cross-device CTG runner deep links.
- **Preserve tab state (`STU21-GAP-04`):**
  - Replace `ShellRoute` with **`StatefulShellRoute.indexedStack`** (`StatefulShellRoute.indexedStack(builder: (_, __, shell) => ChildShellPage(shell: shell), branches: [...])`), and switch tabs with `shell.goBranch(index)` instead of `context.go(...)` so scroll position, text inputs, and sub-tabs survive bottom-nav switches. Keep fullscreen runners outside the `StatefulShellRoute`.
- **Add branded error handling & role-aware redirects (`STU21-GAP-05`, `STU21-GAP-06`):**
  - Add `errorBuilder: (context, state) => const AppNotFoundPage()` with role-aware `Go to Dashboard` / `Back to Login` actions.
  - Add a `/child` → `/child/dashboard` redirect.
  - On Student logout (`child_dashboard_page.dart:48`), navigate to `AppRoutes.childLogin` (`/auth/login-child`) instead of `/welcome`.
  - For unauthenticated `/schedule/*` deep links, route to a role chooser or remember `redirect` return URL and send students to `/auth/login-child?next=...`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add missing Student route constants (`childSubscription`, `childProfile`, `childSettings`, `childHelp`, `childNotifications`) and register `/child/subscription` (`SubscriptionPage`) | Student billing route exists and is guarded (`STU21-GAP-01`) | `STU-01`, `STU-18` |
| 2 | Fix `/child/results/:testId` to resolve `testId → analyticsId` → `ChildResultsPage` (or genuine in-progress status), and add a real `My Test Results & Analytics` list at `/child/results` | Completed tests open real results on any device (`STU21-GAP-02`) | `STU-11` |
| 3 | Migrate `ShellRoute` to `StatefulShellRoute.indexedStack` with `goBranch` in `ChildShellPage` | Bottom-nav switches preserve scroll, sub-tabs, and controller state (`STU21-GAP-04`) | Step 1 |
| 4 | Add `?tab=` support to AI Hub, Revision Hub, Hermes, and Exam Tools; honor `?scheduleId=` on `ChildSchedulePage` and `?code=` on `HomeworkJoinPage` | Refresh/back/deep links restore exact sub-view (`STU21-GAP-03`) | `STU-08`–`STU-17` |
| 5 | Make `DayDetailPage` derive `isParent` from session role + add cold-open back fallback; fix Student logout target to `/auth/login-child` and add `/child` redirect | Role-correct shared schedule links and clean auth exits (`STU21-GAP-03/06`) | `STU-01`, `STU-15` |
| 6 | Add `GoRouter.errorBuilder` (`AppNotFoundPage`) with role-aware recovery actions | Mistyped/unregistered links show branded recovery UI (`STU21-GAP-05`) | Step 1 |
| 7 | Build Student `ProfilePage`, `SettingsPage`, `HelpAndSupportPage`, `NotificationCenterPage` and add them to `More` / app bar | All approved Student modules reachable via navigation (`STU21-GAP-01`) | `STU-03`, `STU-19`, `STU-20` |
| 8 | Add backend cross-device CTG test fetch (or explicit handoff) for `/child/tests/custom/runner?testId=` | Custom tests recoverable across devices | `STU-08` |
| 9 | Execute navigation, RBAC redirect, refresh/deep-link & back-stack tests (§J) on Android & web | All §J criteria pass | Steps 1–8 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student session opens `/parent/dashboard` or `/parent/child-profile` | **RBAC guard** | Redirected to `/parent/login`; no parent data rendered |
| Parent session opens `/child/dashboard` or `/child/mentor` | **RBAC guard** | Redirected to `/auth/login-child`; no student data rendered |
| Unauthenticated user opens `/child/schedule` | **Auth guard** | Redirected to `/auth/login-child`; after login lands on `/child/dashboard` (or intended `next` URL) |
| Student opens `/child/subscription` from More menu or `403` Upgrade CTA | **Missing route (P1)** | Opens `SubscriptionPage` inside Student session — no GoRouter error (`STU21-GAP-01`) |
| Student taps completed test → `View Results` (`/child/results/:testId`) on a fresh device | **Results route (P1)** | Resolves to `ChildResultsPage` with real analytics — **never** *"No submission in progress"* (`STU21-GAP-02`) |
| Switch Dashboard → Mentor (select topic & scroll) → PYQ → back to Mentor | **Tab state (P2)** | Mentor topic selection and scroll offset preserved (`StatefulShellRoute.indexedStack`, `STU21-GAP-04`) |
| Refresh browser on `/child/revision?tab=errors` and `/child/tools?tab=cutoffs` | **Sub-tab deep link** | Opens directly on `Errors` and `Cutoffs` tabs (`STU21-GAP-03`) |
| Refresh browser on `/schedule/day/{id}/3` as Parent vs. Student | **Shared route role** | Parent sees read-only notice; Student sees `Mark Day Complete`; back button returns to respective schedule view even on cold open (`STU21-GAP-06`) |
| Student taps Logout on Dashboard | **Logout navigation** | Session cleared and lands on `/auth/login-child` (not Parent `/welcome`) (`STU21-GAP-06`) |
| Navigate to `/child/does-not-exist` | **404 fallback** | Branded `AppNotFoundPage` with working `Go to Dashboard` button (`STU21-GAP-05`) |
| Cold-open `/child/revision/notebook?notebookId=<valid_id>` | **Query-param fallback** | Loads notebook questions from backend without requiring `extra` |
| Android system Back from fullscreen exam runner | **Exam integrity** | Confirmation dialog before leaving active test (`STU-10`); no accidental exit |
| Phone 360×800 & tablet 1024×768 | **Responsive shell** | Bottom nav / navigation rail adapts cleanly; no overlapping app bars or double back buttons |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU21-GAP-01 (P1 — Missing Student routes for Subscription, Profile, Settings, Help & Notifications):**
   - **Evidence:** `routes.dart` and `app_router.dart` register `SubscriptionPage` only at `/parent/subscription` (`app_router.dart:304-308`). `kChildMoreDestinations` (`child_shell_page.dart:19-25`) has only 5 entries. `ChildProfileViewPage` is mounted only at `/parent/child-profile` (`lines 282-286`); `AppRoutes.nameChildProfileEdit` (`routes.dart:35`) has no `GoRoute`; no Student Profile, Settings, Help, or Notifications routes exist.
   - **Impact:** Students cannot reach billing (`STU-18`), profile/settings (`STU-03`), help (`STU-20`), or notifications (`STU-19`).
2. **STU21-GAP-02 (P1 — `/child/results/:testId` builds `ChildSubmissionStatusPage` instead of results):**
   - **Evidence:** `app_router.dart:416-421` maps `AppRoutes.childResults` (`/child/results/:testId`) to `ChildSubmissionStatusPage(testId: testId)`. Dashboard's *"View Latest Results"* (`child_dashboard_page.dart:215`) and completed `_TestCard` (`line 297`) navigate to `AppRoutes.childResultsPath(testId)`.
   - **Impact:** On fresh devices, viewing completed test results hits `ChildSubmissionStatusPage`'s `ineligibleCompleted` *"No submission in progress"* dead-end (`STU-11`).
3. **STU21-GAP-03 (P2 — URL parameters ignored & sub-tab state not addressable):**
   - **Evidence:** `ChildSchedulePage` ignores `widget.scheduleId` (`child_schedule_page.dart:44`); `DayDetailPage` `isParent` defaults to `false` when `extra` is null (`app_router.dart:560`); `AiHubPage`, `RevisionHubPage`, `HermesMentorPage`, and `ExamToolsPage` keep active tabs in memory only; `HomeworkJoinPage` ignores `?code=`; `CustomTestRunnerPage` restores only from local storage (`custom_test_runner_page.dart:42-45`).
   - **Impact:** Refresh, back navigation, and cross-device deep links lose context or show wrong-role actions.
4. **STU21-GAP-04 (P2 — Plain `ShellRoute` + `context.go` resets all tab state on every switch):**
   - **Evidence:** `app_router.dart:352` uses `ShellRoute`; `child_shell_page.dart:62` calls `context.go(kChildTabs[index].path)`.
   - **Impact:** Every bottom-nav tap destroys the page and `autoDispose` controllers, resetting scroll, sub-tabs, and triggering redundant network fetches.
5. **STU21-GAP-05 (P2 — No `GoRouter.errorBuilder` / 404 page):**
   - **Evidence:** `GoRouter` constructor (`app_router.dart:117-580`) defines no `errorBuilder` or `errorPageBuilder`.
   - **Impact:** Unregistered or mistyped routes show raw framework errors instead of a recovery screen.
6. **STU21-GAP-06 (P3 — Role-unaware `/schedule/*` redirect, cold-open back dead-end & Student logout to Parent `/welcome`):**
   - **Evidence:** `app_router.dart:150-153` sends all unauthenticated `/schedule/*` visitors to `/parent/login`; `DayDetailPage` back relies on `Navigator.pop` with no `canPop()` fallback; `child_dashboard_page.dart:48` routes Student logout to `AppRoutes.parentWelcome`; `/child` (exact) is neither routed nor redirected.
   - **Impact:** Confusing auth handoffs and dead-end back buttons on cold-open deep links.

### Recommendations (Not Confirmed Bugs)
- Use **`StatefulShellRoute.indexedStack`** with 5 branches (Dashboard, Mentor, PYQ, Tests, More) so each tab owns an independent navigation stack — tapping a tab icon a second time can then pop-to-root / scroll-to-top per Material guidelines.
- Prefer **path parameters for resource identity** (`/child/results/detail/:analyticsId`, `/child/revision/notebook/:notebookId`) and **query parameters for view state** (`?tab=`, `?filter=`), keeping `extra` strictly as an optional prefetch optimization.
- Standardize on named routes (`context.pushNamed(AppRoutes.nameChildResultsDetail, pathParameters: {'analyticsId': id})`) instead of string interpolation so route refactors fail at compile time.
