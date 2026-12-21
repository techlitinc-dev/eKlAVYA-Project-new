# PAR-17 — Parent Navigation Map

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `PAR-17` |
| **Module Name** | Parent Navigation Map (Routes, Role Guards, Shells, Deep Links & Child Context) |
| **Persona** | Parent (cross-references shared `/schedule/day/...` routes with Student `STU-21`) |
| **Priority** | **P1** (**Web Parent Portal tab clicks don't update the URL** — breaks refresh, Back button, deep links & sidebar re-clicks `PAR17-GAP-01`; **Web sidebar `Study Schedule` dead-ends at "No Child Linked" for real parents** `PAR17-GAP-02`; **Flutter route defects** — unregistered `/parent/child-profile/edit`, dropped `?next=onboarding_exam`, `childId` passed as `analyticsId`, inverted history path `PAR17-GAP-03`) |
| **Dependencies** | `PAR-01` (Auth & session), `PAR-02` (`PAR02-GAP-04`), `PAR-03` (Profile & Settings), `PAR-04` (Child linking), `PAR-07` (Diagnostic scheduling), `PAR-08` (Weekly reports), `PAR-12` (Study schedule `STU15-GAP-10`), `PAR-14` (`PAR14-GAP-01`), `PAR-15`, `PAR-16`, `PAR-18` (`18_PARENT_API_MAPPING.md`), `STU-21` (`21_STUDENT_NAVIGATION_MAP.md`) |
| **Current implementation status** | **Web:** `AppShell.tsx:65-149` enforces role-isolated portal guards and `App.tsx:240-339` registers 11 Parent route patterns, **but `ParentPortal.tsx:845-907` tab buttons mutate local state only** (URL never changes → refresh/Back/sidebar re-click broken, `PAR17-GAP-01`); **`AppShell.tsx:211` + schedule pages never resolve linked children from `/api/parent/children`** → real parents see *"No Child Linked"* on Study Schedule (`PAR17-GAP-02`); `getTabFromPath` maps `/parent/goals`, `/parent/child-profile`, `/parent/settings`, **none of which exist in `App.tsx`** (catch-all `*` redirects to `/`, `PAR17-GAP-05`) · **Flutter:** `app_router.dart:119-166` guards `/parent/*` by `!session.isStudent`, but **`parentChildProfileEdit` has no `GoRoute`**, **`?next=onboarding_exam` is dropped**, **`DayDetailPage` defaults `isParent=false` on cold open**, **`parent_dashboard_page.dart:533` passes `childId` as `analyticsId`**, and **no Parent `ShellRoute`/bottom nav exists** (`PAR17-GAP-03/04/05`) |
| **Source files analysed** | `Frontend_Website/src/App.tsx` (`:109-139`, `:239-339`, `:369`), `Frontend_Website/src/components/AppShell.tsx` (`:59-149`, `:156-241`, `:244-275`), `Frontend_Website/src/context/AuthContext.tsx` (`:23-65`), `Frontend_Website/src/pages/ParentPortal.tsx` (`:96-172`, `:275-368`, `:844-908`, `:920-924`), `Frontend_Website/src/pages/parent/{ParentResultsViewerPage,ParentScheduleViewerPage,ScheduleGeneratePage,ScheduleHistoryPage}.tsx`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/parent/presentation/pages/{parent_dashboard_page,parent_settings_page,weekly_report_page}.dart`, `Android_App/lib/features/child/presentation/pages/child_profile_create_page.dart`, `Android_App/lib/features/onboarding/presentation/pages/onboarding_preferences_page.dart`, `Android_App/lib/features/schedule/presentation/pages/{parent_schedule_viewer_page,child_schedule_page}.dart`, `Android_App/test/core/route_test.dart`, `Android_App/test/features/child/child_shell_test.dart` |

---

## B. Module Purpose

This document is the **single source of truth for Parent navigation** across the existing React web app and the Flutter mobile app. It defines:

1. Every existing Web and Flutter Parent route, path parameter, query parameter, and route guard.
2. How the active **Parent session**, **selected child (`child_id`)**, and **return URL** must survive tab switches, page refreshes, cold starts, and logins.
3. Exact Web ↔ Flutter path parity rules so deep links, notifications, and shared schedule screens behave identically on both platforms.
4. Concrete fixes for confirmed broken links, dead-end "No Child Linked" states, lost wizard steps, and missing navigation shells.

**Expected outcome:** A developer implementing Flutter Parent navigation (or fixing Web navigation) can wire every screen, guard, and deep link without guessing parameter names or role rules.

---

## C. Existing Application Analysis

### C.1 Web Router & Portal Guard (`App.tsx`, `AppShell.tsx`, `AuthContext.tsx`)

- **Route registration (`Frontend_Website/src/App.tsx:240-339`):** Every Parent page is wrapped in `<AppShell>`. `ParentPortal` is a single component reused across 6 paths (`/parent/dashboard`, `/parent/reports`, `/parent/assignments`, `/parent/billing`, `/parent/diagnostic-tests`, `/parent/schedule-test`); schedule and results pages are separate components.
- **Role guard (`Frontend_Website/src/components/AppShell.tsx:59-149`):**
  - `requiredRole` is derived from the URL prefix (`/parent` → `'parent'`, `/student` → `'student'`, `/superadmin` → `'superadmin'`; `/schedule/...` allows either `parentSession ?? childSession`).
  - `usableRoleSession` rejects a demo session when a real account is active (`:88-94`).
  - If `guardApplies && !loading && !usableRoleSession`, renders `<Navigate to={requiredRole === 'superadmin' ? '/superadmin/login' : '/login'} replace />` (`:147-149`) — **without preserving the original `location` as a `from` / `redirect` parameter**, so deep links are lost after login.
  - When both Parent and Student sessions exist in per-tab storage, `switchActiveRole(requiredRole)` activates the matching role's token (`:98-103`).
- **Catch-all (`App.tsx:369`):** `<Route path="*" element={<Navigate to="/" replace />} />` silently sends **any** unmatched URL — including `/parent/goals`, `/parent/settings`, `/parent/child-profile`, or a typo like `/parent/result` — back to the public landing page `/`, even for authenticated parents.

### C.2 Confirmed Web Navigation Defects

1. **Tab state vs. URL desynchronization (`PAR17-GAP-01` — P1):**
   - `ParentPortal.tsx:156-172` derives `activeTab` from `location.pathname` (`getTabFromPath`) in a `useEffect`.
   - However, the tab bar buttons (`:845-907`) call **only `setActiveTab(...)`** — never `navigate(...)`:
     - `Progress Overview` → `setActiveTab('overview')`
     - `Weekly Report & Daily Parent Briefings` → `setActiveTab('reports')`
     - `Diagnostic Tests` → `setActiveTab('diagnostic_tests')`
     - `Academic Goals` → `setActiveTab('goals')`
     - `Homework & Codes` → `setActiveTab('assignments')`
     - `Subscription & Plans` → `setActiveTab('billing')`
     - `Profile & Settings` → `setActiveTab('child_profile')`
     - (Only `Child's Test Results` at `:870` navigates: `navigate('/parent/results?childId=...')`.)
   - **Breakage:** (a) Refreshing the browser on `Academic Goals` while URL is `/parent/dashboard` resets to `overview`; (b) Browser Back exits the portal instead of returning to the previous tab; (c) On `/parent/reports`, switching to `Academic Goals` leaves URL at `/parent/reports`, so clicking the sidebar `Weekly Report & Daily Parent Briefings` (`/parent/reports`) is a **no-op** (`location.pathname` unchanged → effect doesn't re-fire); (d) Clicking sidebar `Overview` (`/parent/dashboard`) while already on `/parent/dashboard` showing `Profile & Settings` also does nothing.
   - **Unregistered tab paths:** `getTabFromPath` checks `/goals`, `/child-profile`, `/settings` (`:158, 161`), but `App.tsx` has **no routes** for them.
2. **Sidebar `Study Schedule` dead-ends at "No Child Linked" (`PAR17-GAP-02` — P1):**
   - `AppShell.tsx:211` sets `const parentChildId = user?.child_id || user?.studentId;`. Real Parent sessions carry `parent_id` (see `AuthContext.tsx:59-63`), **not** `child_id` — even though `AppShell` already fetches `linkedChildren` from `/api/parent/children` at `:110-131`! It never uses `linkedChildren` for the nav link (`:216`).
   - `ParentScheduleViewerPage.tsx:28`, `ScheduleGeneratePage.tsx:27`, and `ScheduleHistoryPage.tsx:22` all compute `effectiveChildId = childId || session?.child_id || session?.studentId || ''` and **never call `/api/parent/children`** (confirmed by grep across `pages/parent/`).
   - Result: A real parent with linked children clicks **Study Schedule** → navigates to `/parent/schedule` → `effectiveChildId === ''` → renders *"No Child Linked — Link a child from the Parent Dashboard to view their study schedule"* (`ParentScheduleViewerPage.tsx:68-75`).
3. **Selected child & query-param inconsistencies (`PAR17-GAP-01/03`):**
   - `ParentPortal.tsx:108` initializes `activeChildId` from `session?.studentId || ''` and ignores `?childId=` / `?child_id=` and any persisted preference; `loadChildren` (`:279-281`) snaps to `validIds[0]`. Switching children on Dashboard and then navigating away/back resets to the first child.
   - Results pages use camelCase **`?childId=`** (`ParentPortal.tsx:870, 2437`, `ParentResultsViewerPage.tsx:33`), while schedule pages use path params and `?analyticsId=` (`ParentResultsViewerPage.tsx:259`).
   - Sidebar `parentNav` (`AppShell.tsx:213-220`) omits `Diagnostic Tests` (`/parent/diagnostic-tests`), `Academic Goals`, and `Profile & Settings`.
   - `/parent/schedule-test` renders `ParentPortal`'s diagnostic list tab, **not** a scheduling form — yet `ScheduleGeneratePage.tsx:303` and `ParentResultsViewerPage.tsx:388` push `/parent/schedule-test` expecting the user to schedule a test (they must click `Schedule New Test` again inside the tab).
   - Dark-theme remnants remain in `AppShell` header (`text-slate-100` `:244`, `bg-slate-900` hamburger `:254`, `text-white` brand `:264`).

### C.3 Flutter Router & Role Guards (`routes.dart`, `app_router.dart`)

- **Single `GoRouter` (`app_router.dart:114-581`):** `initialLocation = AppRoutes.parentWelcome` (`/welcome`). There is **no `ShellRoute` for Parents** — only `ChildShellPage` for Students (`:352`).
- **Redirect logic (`app_router.dart:119-166`):**
  - `isParentSession = isAuthenticated && !session.isStudent` (`:125`).
  - `isAuthRoute` matches `/welcome`, `/parent/login`, `/parent/register`, `/parent/verify-email`, `/parent/verify-phone`, `/parent/forgot-password` (`:128-133`).
  - `isParentProtectedRoute = loc.startsWith('/parent/') && !isAuthRoute` (`:135`) → unauthenticated or Student sessions redirect to `/parent/login` (`:144-146`).
  - Authenticated Parent visiting `/welcome` or `/parent/login` → `/parent/dashboard` (`:138-140`). **Aliases `/auth/login-parent` & `/auth/register-parent` are NOT in `isAuthRoute`** (`:267-274`), so an authenticated Parent can still open the login/register forms (`PAR17-GAP-04`).
  - `/schedule/*` requires any authenticated session (`:150-153`), defaulting unauthenticated users to `/parent/login` (even Students).
  - `resolveChildRedirect` (`:102-111`) sends non-Student sessions on `/child/*` to `/auth/login-child` and authenticated Students on `/auth/login-child` to `/child/dashboard`.
  - **No return-URL preservation:** redirected deep links are dropped on both roles (`PAR17-GAP-04`).

### C.4 Confirmed Flutter Navigation Defects

1. **Unregistered & broken wizard/profile routes (`PAR17-GAP-03` — P1):**
   - `AppRoutes.parentChildProfileEdit` (`/parent/child-profile/edit`, `routes.dart:69`) is declared but has **no `GoRoute`** in `app_router.dart` — navigating to it throws a GoRouter `no route found` error.
   - `OnboardingPreferencesPage` (`onboarding_preferences_page.dart:207`) navigates to `AppRoutes.parentChildProfileCreateWithNext` (`/parent/child-profile/create?next=onboarding_exam`), but `app_router.dart:277-281` builds `const ChildProfileCreatePage()` ignoring `next`, and `child_profile_create_page.dart:171` always runs `context.go(AppRoutes.parentChildProfile)` — **the onboarding wizard never reaches exam selection**.
   - Route names `nameChildProfileCreate` / `nameChildProfileView` are reused for `/parent/child-profile/*` (`app_router.dart:278, 283`), conflating Parent-managed child profiles with Student self-profile routes (`PAR17-GAP-06`).
2. **Wrong argument & cold-start `extra` loss (`PAR17-GAP-03/04`):**
   - `ParentDashboardPage` `View Results` (`parent_dashboard_page.dart:533-534`) calls `AppRoutes.parentResultsPath(state.childId)`. `parentResultsPath` takes **`analyticsId`** (`routes.dart:143-144`), producing `/parent/results?analyticsId={childId}` instead of `parentResultsChildPath` (`?child_id=`) — `PAR02-GAP-04`.
   - `DayDetailPage` (`app_router.dart:555-561`) reads `isParent: extra?['isParent'] as bool? ?? false`. In-app pushes pass `extra: {'isParent': true}` (`parent_schedule_viewer_page.dart:246-250`), **but on cold start / deep link (`extra == null`) `isParent` becomes `false` even for an authenticated Parent** (`STU15-GAP-10`).
   - `ScheduleSuccessPage` (`app_router.dart:330-340`) reads `state.extra as ExamSelectionResponse?`; on cold start/refresh (`extra == null`) it silently renders `ScheduleTestPage()` with no explanation.
3. **Cross-platform path mismatches (`PAR17-GAP-03`):**
   - Schedule history: Web `/parent/schedule/:childId/history` (`App.tsx:325`) vs. Flutter `/parent/schedule/history/:childId` (`routes.dart:116`) — **segment order inverted**, breaking shared deep links.
   - Schedule viewer: Web `/parent/schedule/:childId?` (optional) vs. Flutter `/parent/schedule/:childId` (required) (`routes.dart:109`).
   - Result detail: Web `/parent/results/:analyticsId` (`App.tsx:297`) vs. Flutter `/parent/results/detail/:analyticsId` (`routes.dart:95`).
4. **Empty-child calls & inconsistent stack behavior (`PAR17-GAP-04/05`):**
   - `ParentSettingsPage` (`parent_settings_page.dart:720`) pushes `AppRoutes.parentReports` without `child_id` when no child is loaded; `WeeklyReportController` (`weekly_report_page.dart:53-68`) immediately calls `getWeeklyReport('')` instead of resolving the first linked child or showing a child picker.
   - Dashboard mixes `context.go` (Settings `:66`, Schedule Test `:520`, View Results `:533`, Weekly Report `:552`, Goals `:565`) with `context.push` (Homework `:51`, Subscription `:56`, View Child Profile `:239` uses `go`). Without a Parent bottom-nav shell, Android Back behavior is unpredictable.

---

## D. Feature Inventory (Navigation Capabilities)

| Capability | Description | User Action | Expected Behaviour | Status | Backend / Session Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Role-Isolated Portal Guard | Block unauthenticated or Student sessions from `/parent/*` | Open any Parent URL / deep link | Valid Parent JWT required; else redirect to Parent login and **return to original URL after login** | Web & Flutter: Partially implemented (P2) | `parentSession` (Web) / `Session.isStudent == false` (Flutter) | Parent role | Return URL dropped (`PAR17-GAP-04`); Flutter auth aliases unguarded (`PAR17-GAP-04`) |
| URL-Synchronized Portal Tabs | Keep active tab, URL, refresh, Back & sidebar in sync | Click any Parent Portal tab or sidebar item | URL updates (`/parent/goals`, `/parent/settings`, etc.); refresh & Back restore exact tab | Web: **Broken (P1)** · Flutter: N/A (separate routes) | React Router `navigate` | Parent role | Tab clicks don't change URL (`PAR17-GAP-01`); `/parent/goals` & `/parent/settings` routes missing (`PAR17-GAP-05`) |
| Multi-Child Context Preservation | Keep selected child across Dashboard, Results, Schedule, Reports, Goals | Tap child chip → navigate to another feature | Selected `child_id` persists in URL/storage; cold open defaults to first linked child after validation | Web & Flutter: Partially implemented (P1) | `GET /api/parent/children?parent_id={uid}` | Linked child only | Web Portal resets to first child on remount (`PAR17-GAP-01`); Web Schedule pages never load children (`PAR17-GAP-02`) |
| Cross-Platform Deep-Link Parity | Open notification/email links identically on Web & Flutter | Open `/parent/...` or `/schedule/...` link | Identical path grammar, query names, and role-aware fallback | **Broken / inconsistent (P1)** | GoRouter / React Router | Parent (or shared schedule role) | Inverted history path, optional vs required `:childId`, `/detail/` segment mismatch (`PAR17-GAP-03`) |
| Onboarding & Post-Action Redirects | Complete child-create → exam-select → dashboard wizard and schedule-test → success → tracker | Finish child profile / schedule test | `?next=onboarding_exam` honored; success page survives refresh via persisted ID | **Broken in Flutter (P1)** | `ExamSelectionResponse` / `schedule_id` | Parent role | `next` ignored (`PAR17-GAP-03`); `/parent/schedule-success` drops state on cold open (`PAR17-GAP-03`) |
| Persistent Parent Navigation Shell | Switch between Dashboard, Results, Schedule, Reports & More with 1 tap and predictable Back | Tap bottom nav (mobile) / sidebar (Web) | Parent `ShellRoute` + `NavigationBar` (Flutter); complete sidebar + 404 page (Web) | Web: Partial · Flutter: **Not implemented (P2)** | Riverpod / GoRouter `StatefulShellRoute` | Parent role | No Flutter Parent shell (`PAR17-GAP-05`); Web sidebar incomplete & dark remnants (`PAR17-GAP-05`) |

---

## E. Screen-by-Screen Documentation (Route & Deep-Link Specification)

### E.1 Complete Web Parent Route Inventory (Verified in `App.tsx` & `ParentPortal.tsx`)

| Web Path | Component | Tab / View | Query / Params | Guard | Status & Notes |
|---|---|---|---|---|---|
| `/parent/dashboard` | `AppShell > ParentPortal` | `overview` | — | `AppShell` (`parent`) | Works; resets `activeChildId` to first child on mount (`PAR17-GAP-01`) |
| `/parent/reports` | `AppShell > ParentPortal` | `reports` (`Weekly Report & Daily Parent Briefings`) | — | `AppShell` (`parent`) | Path→tab works; switching away via tab bar leaves URL here (`PAR17-GAP-01`) |
| `/parent/diagnostic-tests` | `AppShell > ParentPortal` | `diagnostic_tests` | — | `AppShell` (`parent`) | Missing from sidebar `parentNav` (`PAR17-GAP-05`) |
| `/parent/schedule-test` | `AppShell > ParentPortal` | `diagnostic_tests` | — | `AppShell` (`parent`) | Opens test list, **not** schedule form (`PAR17-GAP-05`) |
| `/parent/assignments` | `AppShell > ParentPortal` | `assignments` (`Homework & Codes`) | — | `AppShell` (`parent`) | Tab bar doesn't update URL when switching away (`PAR17-GAP-01`) |
| `/parent/billing` | `AppShell > ParentPortal` | `billing` (`Subscription & Plans`) | — | `AppShell` (`parent`) | Same URL desync (`PAR17-GAP-01`) |
| `/parent/results` | `AppShell > ParentResultsViewerPage` | History list | `?childId=` (camelCase) | `AppShell` (`parent`) | Loads `/api/parent/children` & validates selection (`:40-62`) |
| `/parent/results/:analyticsId` | `AppShell > ParentResultsViewerPage` | Read-only report detail | `:analyticsId`, `?childId=` | `AppShell` (`parent`) | Flutter uses `/parent/results/detail/:analyticsId` (`PAR17-GAP-03`) |
| `/parent/schedule/:childId?` | `AppShell > ParentScheduleViewerPage` | Active schedule viewer | `:childId?` | `AppShell` (`parent`) | **Broken from sidebar** — never resolves linked children (`PAR17-GAP-02`) |
| `/parent/schedule/generate/:childId?` | `AppShell > ScheduleGeneratePage` | Generate / regenerate schedule | `:childId?`, `?analyticsId=` | `AppShell` (`parent`) | Never resolves linked children when `:childId` absent (`PAR17-GAP-02`) |
| `/parent/schedule/:childId/history` | `AppShell > ScheduleHistoryPage` | Past schedules | `:childId` | `AppShell` (`parent`) | Path order **inverted** vs Flutter (`PAR17-GAP-03`) |
| `/schedule/day/:scheduleId/:dayNumber` | `AppShell > DayDetailPage` | Shared day detail | `:scheduleId`, `:dayNumber` | `AppShell` (parent **or** student) | Shared with Student (`STU-21`) |
| `/parent/goals` · `/parent/child-profile` · `/parent/settings` | *(Mapped in `ParentPortal.tsx:158, 161` but **NOT in `App.tsx`**)* | `goals` / `child_profile` | — | None (catch-all `*`) | **Silently redirected to `/`** (`PAR17-GAP-05`) |
| Any unknown path | `Navigate to="/" replace` (`App.tsx:369`) | Public landing | — | None | No 404 / unauthorized feedback (`PAR17-GAP-05`) |

### E.2 Complete Flutter Parent Route Inventory (Verified in `routes.dart` & `app_router.dart`)

| Route Name (`AppRoutes`) | Path | Screen | Params / `extra` | Guard (`app_router.dart:119-166`) | Status & Notes |
|---|---|---|---|---|---|
| `nameParentWelcome` | `/welcome` | `WelcomePage` | — | Authenticated Parent → `/parent/dashboard` | Initial location |
| `nameParentRegister` | `/parent/register` | `ParentRegisterPage` | — | Public (`isAuthRoute`) | Authenticated Parent **not** redirected (only welcome/login are, `:138`) |
| `nameParentVerifyEmail` | `/parent/verify-email` | `VerifyEmailPage` | `?email=` | Public | — |
| `nameParentVerifyPhone` | `/parent/verify-phone` | `VerifyPhonePage` | `?phone=` | Public | — |
| `nameParentLogin` | `/parent/login` | `ParentLoginPage` | — | Public; Parent → `/parent/dashboard` | No `?redirect=` return URL (`PAR17-GAP-04`) |
| `nameParentForgotPassword` | `/parent/forgot-password` | `ParentForgotPasswordPage` | — | Public | Static false stub (`PAR16-GAP-02`) |
| *(unnamed alias)* | `/auth/login-parent` · `/auth/register-parent` | `ParentLoginPage` / `ParentRegisterPage` | — | **Not in `isAuthRoute`** | Authenticated Parent not redirected (`PAR17-GAP-04`) |
| `nameParentDashboard` | `/parent/dashboard` | `ParentDashboardPage` | — | Parent only | AppBar: Homework (`push`), Subscription (`push`), Settings (`go`) |
| `nameParentReports` | `/parent/reports` | `WeeklyReportPage` | `?child_id=` | Parent only | Empty `child_id` calls API with `''` (`PAR17-GAP-04`) |
| `nameParentGoals` | `/parent/goals` | `GoalsPage` | `?child_id=` | Parent only | Requires linked child |
| `nameParentSettings` | `/parent/settings` | `ParentSettingsPage` | — | Parent only | Quick Actions lacks Subscription & Help (`PAR14-GAP-01`, `PAR16-GAP-03`) |
| `nameParentResults` | `/parent/results` | `ParentResultsPage` | `?child_id=`, `?analyticsId=` | Parent only | Dashboard `:533` mistakenly passes `childId` as `analyticsId` (`PAR17-GAP-03`) |
| `nameParentResultsDetail` | `/parent/results/detail/:analyticsId` | `ParentResultsPage(childId: '', analyticsId)` | `:analyticsId` | Parent only | Differs from Web `/parent/results/:analyticsId` (`PAR17-GAP-03`) |
| *(misnamed `nameChildProfileCreate`)* | `/parent/child-profile/create` | `ChildProfileCreatePage` | `?next=onboarding_exam` (**ignored**) | Parent only | Wizard `next` dropped (`PAR17-GAP-03`) |
| *(misnamed `nameChildProfileView`)* | `/parent/child-profile` | `ChildProfileViewPage` | — | Parent only | — |
| *(constant only — **NO `GoRoute`**)* | `/parent/child-profile/edit` | — | — | Parent only | **Unregistered → GoRouter error** (`PAR17-GAP-03`) |
| `nameOnboardingPreferences` | `/parent/onboarding/preferences` | `OnboardingPreferencesPage` | — | Parent only | Links to `?next=onboarding_exam` (`:207`) |
| `nameOnboardingExamSelect` | `/parent/onboarding/exam-select` | `OnboardingExamSelectPage` | `?child_id=` | Parent only | — |
| `nameParentScheduleTest` | `/parent/schedule-test` | `ScheduleTestPage` | `?child_id=` | Parent only | — |
| `nameParentScheduleSuccess` | `/parent/schedule-success` | `ScheduleSuccessPage` | `extra: ExamSelectionResponse` | Parent only | `extra == null` → silently shows `ScheduleTestPage()` (`PAR17-GAP-03`) |
| `nameParentScheduledTracker` | `/parent/scheduled-tracker` | `ScheduledTestsTrackerPage` | `?child_id=` | Parent only | — |
| `nameParentSubscription` | `/parent/subscription` | `SubscriptionPage` | — | Parent only | Shared widget also used by Student route (`STU18-GAP-01`) |
| `nameParentHomeworkBuilder` | `/parent/homework-builder` | `HomeworkBuilderPage` | — | Parent only | — |
| `nameParentClassroomAnalytics` | `/parent/classroom-analytics` | `ClassroomAnalyticsPage` | `?code=` | Parent only | — |
| `nameScheduleGenerate` | `/parent/schedule/generate/:childId` | `ScheduleGeneratePage` | `:childId`, `?analyticsId=` | Parent only | `initialAnalyticsId` ignored by page (`PAR12-GAP-01`) |
| `nameParentSchedule` | `/parent/schedule/:childId` | `ParentScheduleViewerPage` | `:childId` (**required**) | Parent only | Web makes `:childId` optional (`PAR17-GAP-03`) |
| `nameScheduleHistory` | `/parent/schedule/history/:childId` | `ScheduleHistoryPage` | `:childId` | Parent only | **Inverted** vs Web `/parent/schedule/:childId/history` (`PAR17-GAP-03`) |
| `nameDayDetail` | `/schedule/day/:scheduleId/:dayNumber` | `DayDetailPage` | `:scheduleId`, `:dayNumber`, `extra{day, schedule, isParent}` | Any authenticated role | **Cold open defaults `isParent=false`** (`PAR17-GAP-04`, `STU15-GAP-10`) |
| *(proposed `PAR-15`)* | `/parent/subscription?section=history` | `SubscriptionPage` (history anchor) | `?section=history` | Parent only | Pending `PAR15-GAP-02` |
| *(proposed `PAR-16`)* | `/parent/help` | `ParentHelpAndSupportPage` | — | Parent (public variant pre-login) | Pending `PAR16-GAP-03` |

### E.3 Target Parent Navigation Tree (Web & Flutter)

```mermaid
flowchart TD
    Start([App Launch / Deep Link]) --> Guard{Valid Parent Session?}
    Guard -- No --> Login[Parent Login / Register / Forgot Password<br/>preserve ?redirect= return URL]
    Login -->|Login success| Guard
    Guard -- Yes --> Shell[Parent Navigation Shell<br/>Web: AppShell sidebar · Flutter: StatefulShellRoute bottom nav]

    Shell --> Dash[Dashboard /parent/dashboard]
    Shell --> Results[Child's Test Results /parent/results]
    Shell --> Sched[Study Schedule /parent/schedule/:childId]
    Shell --> Reports[Weekly Report & Daily Parent Briefings /parent/reports?child_id=]
    Shell --> More[More / Quick Actions]

    Dash --> ChildSw[Child Switcher / Add / Link / Unlink]
    Dash --> Diag[Diagnostic Tests & Scheduling<br/>/parent/diagnostic-tests · /parent/schedule-test]
    Dash --> Goals[Academic Goals /parent/goals?child_id=]
    Dash --> Settings[Profile & Settings /parent/settings]

    Results --> ResDetail[Report Detail /parent/results/:analyticsId]
    ResDetail -->|Generate Study Plan| SchedGen[Schedule Generator /parent/schedule/generate/:childId?analyticsId=]
    Sched --> SchedGen
    Sched --> SchedHist[Schedule History /parent/schedule/:childId/history]
    Sched --> DayDet[Shared Day Detail /schedule/day/:scheduleId/:dayNumber<br/>isParent derived from session, NOT extra]

    More --> Hw[Homework & Codes /parent/assignments · Flutter /parent/homework-builder]
    More --> Sub[Subscription & Plans /parent/billing · Flutter /parent/subscription<br/>+ Payment History PAR-15]
    More --> Help[Help & Support /parent/help PAR-16]
    More --> SwitchMode[Switch to Child Mode /auth/login-child]
```

### E.4 Target Guard & Child-Resolution Flow

```mermaid
sequenceDiagram
    autonumber
    actor U as User (Cold Open / Tab Click / Deep Link)
    participant R as Router (React Router / GoRouter)
    participant S as Session Store
    participant CS as ChildContextProvider
    participant API as GET /api/parent/children

    U->>R: Navigate to /parent/schedule (or any /parent/* URL)
    R->>S: Read active session
    alt No valid Parent session
        R-->>U: Redirect to /parent/login?redirect=<encoded original URL>
        U->>R: Login succeeds
        R-->>U: Redirect back to original URL
    else Valid Parent session
        R->>CS: Ensure linked children loaded (uid)
        CS->>API: GET /api/parent/children?parent_id={uid}
        API-->>CS: [child_1, child_2, ...]
        alt URL has :childId or ?child_id=
            CS->>CS: Validate requested child ∈ linked children (else 403/empty state)
        else URL omits child
            CS->>CS: Use persisted selected child if still linked, else children.first
        end
        CS-->>R: Effective childId (or explicit "No Child Linked" ONLY if list is truly empty)
        R-->>U: Render screen with URL ↔ tab ↔ child in sync
    end
```

---

## F. API Documentation (Navigation-Triggered Entry Calls)

Navigation itself calls **no navigation-specific backend API**. Entry guards and child resolution rely on the following verified endpoints (full contracts in `PAR-18`):

| Method | Endpoint | Triggered On | Auth & Role | Purpose in Navigation | Failure Behaviour |
|---|---|---|---|---|---|
| `GET` | `/api/parent/children?parent_id={parent_id}` | Portal shell mount / cold open of any child-scoped route lacking a validated child | Parent JWT (`parent_id` = own uid) | Resolve linked children, validate requested `child_id`, pick default first child | `401` → login; `403` → wrong account; network error → retry banner, never fall back to another family's/demo child |
| `GET` | `/api/parent/dashboard/{child_id}` | `/parent/dashboard` after child validation | Linked Parent JWT | Populate dashboard & attention-flag deep links | Inline error + Retry (`PAR-02`) |
| `GET` | `/api/analytics/student/{child_id}?limit=10` | `/parent/results` history & schedule generator | Linked Parent JWT | List reports; open `/parent/results/:analyticsId` | Empty state → schedule diagnostic CTA (`PAR-06`) |
| `GET` | `/api/analytics/test/{analytics_id}` | `/parent/results/:analyticsId` detail | Linked Parent JWT | Load read-only report detail | `404` → not found / unowned (`PAR-07`) |
| `GET` | `/api/schedule/student/{child_id}/active` (via `scheduleApi.getActiveSchedule`) | `/parent/schedule/:childId` | Linked Parent JWT | Load active schedule; `404` → offer `Generate Schedule` | Distinguish `404` (no plan) from network/500 (`PAR12-GAP-03`) |
| `GET` | `/api/schedule/{schedule_id}` | `/schedule/day/:scheduleId/:dayNumber` cold open (`extra == null`) | Parent (linked) or Student (self) | Reload schedule so `isParent` & day data survive cold start | Error state + Retry; derive `isParent` from session role (`PAR17-GAP-04`) |
| `GET` | `/api/hermes/parent/weekly?child_id={child_id}` | `/parent/reports?child_id=` | Linked Parent JWT (Premium for AI briefing) | Weekly report & daily briefing | Free `403` → Premium upsell with `View Plans` link (`PAR-08`) |

---

## G. Database Documentation

Navigation introduces **no new Firestore collections**. It reads existing ownership and session fields:

| Source | Fields Used for Navigation | Notes / Constraints |
|---|---|---|
| `parents/{uid}` | `parent_id`, `email`, `name` | Establishes Parent principal (`uid`) for `/api/parent/children` |
| `children/{child_id}` | `child_id`, `parent_id`, `name`, `exam_type`, `grade` | **Authoritative link check:** `children.parent_id == caller uid` (also backfilled on link/create per `PAR14-GAP-05`) |
| `schedules/{schedule_id}` | `schedule_id`, `student_id`, `exam_type`, `status`, `days[]` | Shared `/schedule/day/...` route verifies caller is the student or the linked parent of `student_id` |
| Client local state (Web) | Per-tab session storage (`parentSession`, `childSession`), `activeTab`, `activeChildId` | `activeChildId` currently in-memory only (`ParentPortal.tsx:108`) — persist per-parent selected child (e.g. `localStorage['selected_child_{parentId}']`) + URL param |
| Client local state (Flutter) | `SessionManager` (`SecureSessionStorage` + `SharedPreferences`), Riverpod `parentDashboardControllerProvider` | Persist `selectedChildId` per `parentId`; never store `isParent` solely in navigation `extra` |

---

## H. Flutter Implementation Specification (No Code)

1. **Unify route constants & cross-platform paths (`PAR17-GAP-03`):**
   - Standardize on **one canonical path grammar** shared by Web and Flutter (keep existing Web paths where already deployed, and update Flutter to match — or add redirects on both):
     - Schedule history: `/parent/schedule/:childId/history` (change Flutter `routes.dart:116` from `/parent/schedule/history/:childId`; optionally keep a redirect from the old Flutter path for one release).
     - Schedule viewer: `/parent/schedule/:childId?` (make `:childId` optional on Flutter so `/parent/schedule` resolves the selected/first child instead of failing route matching).
     - Result detail: `/parent/results/:analyticsId` (align Flutter `routes.dart:95` with Web, or support both via redirect).
   - Rename `nameChildProfileCreate` / `nameChildProfileView` usages on `/parent/child-profile*` to `nameParentChildProfileCreate` / `nameParentChildProfileView`.
2. **Fix broken Flutter routes (`PAR17-GAP-03`):**
   - Register `GoRoute(path: AppRoutes.parentChildProfileEdit, ...)` (or remove the constant and route Edit through `/parent/child-profile?mode=edit` until an edit screen exists — **do not leave an unregistered constant**).
   - Read `final next = state.uri.queryParameters['next'];` in the `/parent/child-profile/create` builder, pass `nextStep: next` into `ChildProfileCreatePage`, and on success navigate to `AppRoutes.onboardingExamSelect` (`?child_id={newChildId}`) when `next == 'onboarding_exam'`, else `/parent/child-profile`.
   - In `parent_dashboard_page.dart:533-534`, replace `AppRoutes.parentResultsPath(state.childId)` with `AppRoutes.parentResultsChildPath(state.childId!)` (fixes `PAR02-GAP-04`).
   - Make `/parent/schedule-success` resilient: pass `exam_selection_id` / `test_id` in the path or query (`/parent/schedule-success?test_id=...`) and reload from `GET /api/diagnostic-tests/{id}` when `extra == null`, instead of silently rendering `ScheduleTestPage()`.
3. **Add a Parent `StatefulShellRoute` (`PAR17-GAP-05`):**
   - Mirror `ChildShellPage` with `ParentShellPage` (`StatefulShellRoute.indexedStack`) containing 5 destinations: **Dashboard** (`/parent/dashboard`), **Results** (`/parent/results`), **Schedule** (`/parent/schedule`), **Reports** (`/parent/reports`), **More** (`/parent/more` → Homework, Subscription & Plans + Payment History, Help & Support, Settings, Switch to Child Mode).
   - Use `context.go` only for top-level tab switches and `context.push` for detail/drill-down pages so Android Back pops the detail stack predictably before exiting.
4. **Harden guards & cold-open role resolution (`PAR17-GAP-04`):**
   - Include `/auth/login-parent` and `/auth/register-parent` in the auth-route check, and redirect already-authenticated Parents away from all Parent auth screens (except when explicitly switching accounts after logout).
   - Pass `?redirect={Uri.encodeComponent(state.uri.toString())}` when redirecting to `/parent/login`, validate that `redirect` starts with `/parent/` or `/schedule/` (open-redirect guard), and navigate back after login.
   - For shared `/schedule/day/:scheduleId/:dayNumber`, derive `isParent` from `sessionManager.currentSession?.isStudent == false` in the route builder (never default to `false` from missing `extra`).
   - When unauthenticated on `/schedule/*`, route to a role-choice login (or `/login` with `redirect`) rather than assuming Parent.
5. **Centralize `ParentChildContext` (`PAR17-GAP-01/02/04`):**
   - Create a Riverpod `parentChildContextProvider` keyed by `parentId` that fetches `/api/parent/children`, validates any URL `child_id`, falls back to the persisted per-parent selection, then the first linked child, and exposes an explicit `noChildrenLinked` state **only** when the fetch succeeded and returned `[]`.
   - Use it in `ParentDashboardPage`, `WeeklyReportPage`, `GoalsPage`, `ParentResultsPage`, `ParentScheduleViewerPage`, `ScheduleGeneratePage`, and `ScheduleHistoryPage` — eliminating `getWeeklyReport('')` calls and duplicate child-fetch logic.
   - Mirror the same resolver on Web: use `linkedChildren` in `AppShell.tsx:211-216`, make `ParentPortal` tab buttons call `navigate(canonicalPathForTab(tab))`, add `/parent/goals` & `/parent/settings` (or `/parent/child-profile`) routes in `App.tsx`, replace the `*` catch-all with an in-shell `NotFoundState`, and fix `ParentScheduleViewerPage` / `ScheduleGeneratePage` / `ScheduleHistoryPage` to resolve linked children.
6. **Light Lavender shell theme (`PAR17-GAP-05`):**
   - Replace remaining `text-slate-100`, `bg-slate-900`, and `text-white` classes in `AppShell.tsx:244-275` with shared Light Lavender glass tokens.

---

## I. Implementation Steps

| Step | Task | Expected Output | Dependencies |
|---|---|---|---|
| **1** | **Fix Web Portal tab ↔ URL sync (`PAR17-GAP-01`):** Map each tab to its canonical path (`overview → /parent/dashboard`, `reports → /parent/reports`, `diagnostic_tests → /parent/diagnostic-tests`, `goals → /parent/goals`, `assignments → /parent/assignments`, `billing → /parent/billing`, `child_profile → /parent/settings`); call `navigate(path)` in tab `onClick`; register `/parent/goals` and `/parent/settings` in `App.tsx` | Refresh, Back/Forward, and sidebar re-clicks always show the correct tab | `PAR-03`, `PAR-05` |
| **2** | **Fix Web child resolution & sidebar links (`PAR17-GAP-02`):** Use `linkedChildren` in `AppShell.tsx:211`; add shared `useResolvedParentChild()` hook (fetch `/api/parent/children` when `:childId` absent) to `ParentScheduleViewerPage`, `ScheduleGeneratePage`, `ScheduleHistoryPage`; persist `activeChildId` per parent in `ParentPortal` | Real parents with linked children never see a false "No Child Linked" screen | Step 1 |
| **3** | **Fix Flutter route table & dashboard arguments (`PAR17-GAP-03`):** Align history/viewer/detail paths with Web, register or remove `parentChildProfileEdit`, honor `?next=onboarding_exam`, fix `parentResultsChildPath` at `parent_dashboard_page.dart:533`, and make `/parent/schedule-success` reload by `test_id` on cold open | Every `AppRoutes.parent*` constant resolves to a real screen; wizard & cold links work | `PAR-04`, `PAR-07` |
| **4** | **Centralize `ParentChildContext` & return-URL guards (`PAR17-GAP-04`):** Add Riverpod child-context provider; guard auth aliases; derive `DayDetailPage.isParent` from session; add validated `?redirect=` round-trip on Web & Flutter | Cold deep links survive login and render the correct role view | Step 3, `PAR-01` |
| **5** | **Add Flutter `ParentShellPage` & complete Web nav (`PAR17-GAP-05`):** Add 5-tab `StatefulShellRoute` (Dashboard, Results, Schedule, Reports, More); add missing Web sidebar entries, in-shell 404 page, and Light Lavender header cleanup | Consistent, accessible navigation on phone, tablet, and desktop | Steps 1–4, `PAR-14`, `PAR-15`, `PAR-16` |
| **6** | **Add navigation regression tests (`PAR17-GAP-06`):** Unit-test route-table completeness (every `AppRoutes` parent constant has a `GoRoute`), guard matrix, `childId` vs `analyticsId` builders, and Web tab/URL/child-resolution flows | CI blocks route regressions on both platforms | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Web tab ↔ URL ↔ refresh ↔ Back | Web E2E | Open `/parent/dashboard` → click `Academic Goals` → refresh → click `Profile & Settings` → Browser Back | URL becomes `/parent/goals`; refresh keeps `goals`; Back returns to `/parent/goals` (`PAR17-GAP-01`) |
| Web sidebar re-click after local switch | Web E2E | On `/parent/reports`, switch to another tab, then click sidebar `Weekly Report & Daily Parent Briefings` | Navigates back to `/parent/reports` and renders reports (`PAR17-GAP-01`) |
| Web sidebar `Study Schedule` with 1 & 2 linked children | Web E2E | Real Parent (JWT has `parent_id`, no `child_id`) clicks `Study Schedule` | Loads first/selected child's schedule — **never** shows "No Child Linked" when children exist (`PAR17-GAP-02`) |
| Direct `/parent/goals` & `/parent/settings` | Web E2E | Paste URL in authenticated browser tab | Renders `ParentPortal` on `goals` / `child_profile` — not redirected to `/` (`PAR17-GAP-05`) |
| Unknown URL (`/parent/typo`) | Web E2E | Open `/parent/typo` while logged in | Shows in-shell 404 with `Back to Dashboard` — does not silently dump user on `/` |
| Flutter route-table completeness | Flutter unit | Iterate all `AppRoutes` Parent path constants and match against `appRouterProvider` | Zero unmatched routes (`parentChildProfileEdit` fixed); no misnamed child-profile routes (`PAR17-GAP-03/06`) |
| Onboarding wizard `?next=onboarding_exam` | Flutter widget | `/parent/onboarding/preferences` → `Create Child Profile` → submit valid profile | Lands on `/parent/onboarding/exam-select?child_id={newId}` (`PAR17-GAP-03`) |
| Dashboard `View Results` argument | Flutter widget | On `/parent/dashboard` with `child_123`, tap `View Results` | Navigates to `/parent/results?child_id=child_123` — `analyticsId` is **null** (`PAR17-GAP-03`, `PAR02-GAP-04`) |
| Cold-open shared day link as Parent | Flutter unit + widget | Authenticated Parent opens `/schedule/day/sched_1/2` with `extra == null` | `DayDetailPage.isParent == true`; loads real schedule; back goes to `/parent/schedule/{childId}` (`PAR17-GAP-04`, `STU15-GAP-10`) |
| Role guard matrix | Flutter unit + Web E2E | Unauthenticated, Student JWT, Parent JWT, SuperAdmin JWT attempt `/parent/dashboard` and `/auth/login-parent` | Unauthenticated/Student → Parent login; Parent on `/auth/login-parent` → `/parent/dashboard`; SuperAdmin blocked from Parent data |
| Return-URL round-trip | Web + Flutter integration | Unauthenticated open `/parent/reports?child_id=c2` → log in as Parent | Returns to `/parent/reports?child_id=c2`; external `?redirect=https://evil.com` rejected (open-redirect guard) |
| Cross-platform deep-link parity | Contract test | Open `/parent/schedule/c1/history`, `/parent/schedule`, `/parent/results/a1` on Web & Flutter | Both resolve the same screen & parameters (`PAR17-GAP-03`) |
| Empty-child safety | Flutter widget | Open `/parent/reports` and `/parent/goals` with no linked children | Shows explicit "Link a child first" CTA; **zero** API calls with `child_id=""` (`PAR17-GAP-04`) |
| Android Back & accessibility | Flutter device + a11y | Navigate Dashboard → Results → Detail → Back; TalkBack traversal of bottom nav | Back pops Detail → Results → Dashboard → exits only from root; selected tab announced |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`PAR17-GAP-01` (P1 — Web `ParentPortal` tab bar does not update the URL, breaking refresh, Back, and sidebar navigation):**
   - **Evidence:** `Frontend_Website/src/pages/ParentPortal.tsx:845-907` tab buttons call `setActiveTab(...)` only; `:170-172` syncs URL → tab one-way. Switching tabs leaves the old path in the address bar, so refresh resets the tab, Back exits the portal, and clicking the matching sidebar item (`AppShell.tsx:214-219`) is a no-op when `location.pathname` is unchanged. `activeChildId` (`:108`) also resets to `session?.studentId || ''` → first linked child (`:279-281`) on every remount.
   - **Affected files:** `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/App.tsx`.
   - **Required fix:** Navigate on tab click using a canonical `tab ↔ path` map; persist selected child per `parentId` + URL.

2. **`PAR17-GAP-02` (P1 — Web sidebar `Study Schedule` and schedule pages show false "No Child Linked" for real parents):**
   - **Evidence:** `AppShell.tsx:211` reads `user?.child_id || user?.studentId` (absent on real Parent sessions — `AuthContext.tsx:59-63`) instead of the `linkedChildren` already fetched at `:110-131`, linking to `/parent/schedule`. `ParentScheduleViewerPage.tsx:28`, `ScheduleGeneratePage.tsx:27`, and `ScheduleHistoryPage.tsx:22` fall back only to `session?.child_id || session?.studentId || ''` and **never call `/api/parent/children`**, rendering *"No Child Linked"* (`ParentScheduleViewerPage.tsx:68-75`).
   - **Affected files:** `Frontend_Website/src/components/AppShell.tsx`, `Frontend_Website/src/pages/parent/{ParentScheduleViewerPage,ScheduleGeneratePage,ScheduleHistoryPage}.tsx`.
   - **Required fix:** Shared `useResolvedParentChild()` hook backed by `/api/parent/children`.

3. **`PAR17-GAP-03` (P1 — Flutter route defects: unregistered edit path, dropped onboarding `next`, `childId` passed as `analyticsId`, inverted history path, fragile `extra`-only success page):**
   - **Evidence:**
     - `routes.dart:69` declares `/parent/child-profile/edit` with **no `GoRoute`** in `app_router.dart`.
     - `onboarding_preferences_page.dart:207` passes `?next=onboarding_exam`, but `app_router.dart:277-281` and `child_profile_create_page.dart:171` ignore it and always go to `/parent/child-profile`.
     - `parent_dashboard_page.dart:533-534` calls `AppRoutes.parentResultsPath(state.childId)`, which maps its argument to `?analyticsId=` (`routes.dart:143-144`) instead of `parentResultsChildPath` (`PAR02-GAP-04`).
     - Schedule history is `/parent/schedule/history/:childId` on Flutter (`routes.dart:116`) vs `/parent/schedule/:childId/history` on Web (`App.tsx:325`); `:childId` is required on Flutter (`routes.dart:109`) vs optional on Web (`App.tsx:309`); result detail is `/parent/results/detail/:analyticsId` on Flutter (`routes.dart:95`) vs `/parent/results/:analyticsId` on Web (`App.tsx:297`).
     - `/parent/schedule-success` (`app_router.dart:330-340`) falls back to `ScheduleTestPage()` whenever `state.extra` is null (refresh/cold open).
   - **Affected files:** `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/parent/presentation/pages/parent_dashboard_page.dart`, `Android_App/lib/features/child/presentation/pages/child_profile_create_page.dart`.
   - **Required fix:** Unify path grammar, register/validate every route, honor `next`, use `parentResultsChildPath`, and reload success state by ID.

4. **`PAR17-GAP-04` (P2 — Flutter guard & cold-open gaps: `isParent=false` on cold day links, unguarded auth aliases, dropped return URLs, empty-`childId` API calls):**
   - **Evidence:** `app_router.dart:560` defaults `isParent` to `extra?['isParent'] ?? false` (`STU15-GAP-10`); `:128-133` omits `/auth/login-parent` & `/auth/register-parent` (`:267-274`); `:144-153` redirects without a `redirect` return parameter (Web `AppShell.tsx:148` likewise); `/schedule/*` unauthenticated always goes to `/parent/login`; `parent_settings_page.dart:720` opens `parentReports` without `child_id`, causing `WeeklyReportController` (`weekly_report_page.dart:53-68`) to request `getWeeklyReport('')`.
   - **Affected files:** `Android_App/lib/router/app_router.dart`, `Android_App/lib/features/parent/presentation/pages/{parent_settings_page,weekly_report_page,parent_login_page}.dart`, `Frontend_Website/src/components/AppShell.tsx`.
   - **Required fix:** Derive `isParent` from session, guard aliases, add validated `?redirect=`, centralize `ParentChildContext`.

5. **`PAR17-GAP-05` (P2 — Missing Web routes for mapped tabs, silent `*` redirect to `/`, incomplete nav shells, and dark header remnants):**
   - **Evidence:** `ParentPortal.tsx:158, 161` maps `/parent/goals`, `/parent/child-profile`, `/parent/settings`, but `App.tsx:240-339` registers none of them; `App.tsx:369` `<Route path="*" element={<Navigate to="/" replace />} />` silently ejects logged-in users to the landing page. `AppShell.tsx:213-220` omits `Diagnostic Tests`, `Academic Goals`, and `Profile & Settings`; `/parent/schedule-test` opens the test list rather than the scheduler (`ScheduleGeneratePage.tsx:303`, `ParentResultsViewerPage.tsx:388`). Flutter has no Parent `ShellRoute` (`app_router.dart:352` has Student shell only) and mixes `context.go`/`context.push`. `AppShell.tsx:244, 254, 264` retains `text-slate-100` / `bg-slate-900` / `text-white`.
   - **Affected files:** `Frontend_Website/src/{App.tsx,components/AppShell.tsx}`, `Android_App/lib/router/app_router.dart`, new `parent_shell_page.dart`.
   - **Required fix:** Add routes + in-shell 404, complete sidebar, add 5-tab Flutter Parent shell, Light Lavender header tokens.

6. **`PAR17-GAP-06` (P3 — Missing navigation regression tests & mislabeled Flutter route names):**
   - **Evidence:** `Android_App/test/core/route_test.dart:6-44` tests string builders only; `Android_App/test/features/child/child_shell_test.dart:31-64` tests only `resolveChildRedirect`. Zero tests cover the Parent redirect block (`app_router.dart:119-166`), route-table completeness, or `parentResultsPath` vs `parentResultsChildPath`. No Web tests cover Parent tab/URL sync or schedule child resolution. `app_router.dart:278, 283` names Parent child-profile routes `nameChildProfileCreate` / `nameChildProfileView`.
   - **Affected files:** `Android_App/test/core/route_test.dart`, new `Android_App/test/router/parent_router_test.dart`, `Frontend_Website/test/`.
   - **Required fix:** Add the Section J navigation test suite and rename Parent route constants.

### Shared Dependencies (Tracked Elsewhere)

- `PAR02-GAP-04`: Dashboard `View Results` passes `childId` as `analyticsId` (fixed at the call site in `PAR17-GAP-03` Step 3).
- `STU15-GAP-10`: Shared schedule `isParent` lost on cold open (fixed in `PAR17-GAP-04` Step 4).
- `PAR12-GAP-01`: `ScheduleGeneratePage` ignores `initialAnalyticsId` (`PAR-12`).
- `PAR14-GAP-01` / `PAR16-GAP-03`: Missing Settings Quick Actions for `Subscription & Plans` and `Help & Support` (surfaced in `ParentShellPage` More tab).

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Query parameter casing:** Keep `?child_id=` (snake_case, matching backend & Flutter) as canonical across Web and Flutter, and accept legacy `?childId=` as a read-only alias on Web for backward compatibility with existing bookmarks.
- **Android App Links / iOS Universal Links:** If notification deep links will open the native app directly, configure `https://<domain>/parent/...` and `/schedule/...` intent filters / associated domains once the production domain is confirmed.
- **Remember last visited Parent tab:** Optional per-device preference to reopen the last Parent tab on cold start (default: Dashboard).

---

## Unresolved Questions for Owner

1. **Canonical result-detail & history paths:** Should we standardize both platforms on the existing Web paths (`/parent/results/:analyticsId` and `/parent/schedule/:childId/history`), adding redirects for the Flutter variants?
2. **Pre-login `/welcome` on mobile:** Should Flutter keep `/welcome` as the initial route for signed-out users, or go straight to `/parent/login` (with a "Switch to Student" option)?
3. **Child selection persistence:** Should the selected child be remembered per device across logouts, or reset to the first linked child on each fresh login for privacy on shared devices?
