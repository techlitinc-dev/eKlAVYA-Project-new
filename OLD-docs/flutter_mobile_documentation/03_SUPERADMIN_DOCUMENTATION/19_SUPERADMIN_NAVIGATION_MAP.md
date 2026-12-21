# ADM-19 — SuperAdmin Navigation Map

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-19` |
| **Module Name** | SuperAdmin Navigation Map (Routes, Role Guards, Admin Shell, Deep Links & Back-Stack Rules) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P1** (**Guard redirect defect: logged-out `/superadmin/*` renders "Privileges Required" instead of redirecting to login with return URL** `ADM19-GAP-02`; **missing canonical routes for Phase 4 modules & no in-shell 404** `ADM19-GAP-04`; **Flutter SuperAdmin navigation absent & current router treats admin as Parent** `ADM19-GAP-05`) · **P2** (**duplicate 11-link nav bars on every admin page** `ADM19-GAP-01`; **`AppShell` active-link/badge/drawer/footer defects** `ADM19-GAP-03`; **zero SuperAdmin navigation tests** `ADM19-GAP-06`) |
| **Dependencies** | `ADM-00` (`ADM00-GAP-01`/`05`), `ADM-01` (`ADM01-GAP-01`/`04`/`05` — session, logout revocation & Flutter `Role.superadmin`), `ADM-03`–`ADM-18` (all admin destination modules), `PAR-17` (`17_PARENT_NAVIGATION_MAP.md` — shared `AppShell` & GoRouter patterns), `STU-21` (`21_STUDENT_NAVIGATION_MAP.md`) |
| **Current implementation status** | **Web:** Nested `/superadmin/*` routes (`App.tsx:341-367`) render `RequireSuperadmin` → `AppShell` → `SuperadminPanel` → 11 pages — **but `AppShell` sidebar AND `SuperadminPanel` both render the exact same 11 nav links** (`ADM19-GAP-01`); logged-out users see `PermissionDeniedState` instead of redirecting with `?redirect=` (`ADM19-GAP-02`); `AppShell` has active-link, white-on-white badge, mobile-drawer, `Onboarding`/`/login` footer/header defects (`ADM19-GAP-03`); unknown URLs hit global `*` → `/` (`ADM19-GAP-04`) · **Flutter:** **Not implemented** — no `/superadmin/*` routes, no `Role.superadmin`, and `app_router.dart:125` treats any `!isStudent` session as Parent (`ADM19-GAP-05`) |
| **Source files analysed** | `Frontend_Website/src/App.tsx` (`:59-100`, `:341-369`), `Frontend_Website/src/components/AppShell.tsx` (`:54-149`, `:156-241`, `:300-484`), `Frontend_Website/src/superadmin/components/{RequireSuperadmin,SuperadminPanel}.tsx`, `Frontend_Website/src/components/LogoutButton.tsx`, `Android_App/lib/router/{routes,app_router}.dart` (`:102-166`, `:303-353`), `Android_App/lib/core/session/session_scope.dart`, `Frontend_Website/test/superadmin.test.mjs` |

---

## B. Module Purpose

This document is the **single source of truth for SuperAdmin navigation** across React Web and Flutter:

1. **Canonical route table:** Every existing and Phase 4 SuperAdmin route, its guard, deep-link parameters, and active-navigation mapping.
2. **Single, responsive admin shell:** Replace the duplicate Web nav bars with one coherent navigation system — sidebar on desktop, drawer on mobile Web, and `NavigationRail` + `NavigationBar`/`Drawer` in Flutter.
3. **Fail-safe role guards:** Unauthenticated or wrong-role visitors are redirected cleanly to `/superadmin/login?redirect=...` (never shown a dead-end error card first), and return to their original deep link after login.
4. **Predictable back-stack & drill-down:** Detail pages (Parent 360°, Student 360°, Question editor, Audit detail) preserve filter/page state and pop correctly on Android Back / browser Back.

**Expected outcome:** An operator can navigate every SuperAdmin module on Web, tablet, and phone with one consistent menu, accurate active states, working deep links, and zero cross-role leaks.

---

## C. Existing Application Analysis

### C.1 Existing Web Route Inventory (Verified in `App.tsx:341-367`)

| Web Path | Component (`AppShell > SuperadminPanel > …`) | Guard | Status & Notes |
|---|---|---|---|
| `/superadmin/login` | `SuperAdminLogin` (standalone, outside `AppShell`) | Public (does not redirect already-authenticated admins) | Wired (`SuperAdminLogin.tsx`); dark amber/slate (`ADM00-GAP-07`) |
| `/superadmin` | `Navigate to="/superadmin/dashboard" replace` (`:355`) | `RequireSuperadmin` + `AppShell` | Works |
| `/superadmin/dashboard` | `SuperAdminDashboard` | `RequireSuperadmin` + `AppShell` | Wired (`ADM-02`) |
| `/superadmin/users` | `SuperAdminUsers` | Same | Wired (`ADM-03`); `?role=`/`?child_id=` deep links not yet implemented (`ADM-03`/`ADM-04`) |
| `/superadmin/subscriptions` | `SuperAdminSubscriptions` | Same | Combines Plan editor (`ADM-07`), Subscription monitor (`ADM-08`) & Payments (`ADM-09`) on one long page |
| `/superadmin/questions` | `SuperAdminQuestions` (+ embedded `PyqReportsPanel` at `:964`) | Same | Wired (`ADM-12`, `ADM-18`); stuck at 50 rows (`ADM12-GAP-03`) |
| `/superadmin/content` | `SuperAdminContent` | Same | Flashcards & Colleges (`ADM-10`) |
| `/superadmin/assessments` | `SuperAdminAssessments` | Same | Read-only (`ADM12-GAP-04`) |
| `/superadmin/ai-settings` | `SuperAdminAiSettings` | Same | Mixes AI knobs (`ADM-13`), System settings (`ADM-16`) & 100-row audit slice (`ADM-17`) |
| `/superadmin/monitoring/tests` | `TestsMonitoring` | Same | Wired (`ADM-04`); 50-row cap (`ADM04-GAP-04`) |
| `/superadmin/monitoring/submissions` | `SubmissionsMonitoring` | Same | Empty collection (`ADM04-GAP-01`) |
| `/superadmin/monitoring/ai-results` | `AiResultsMonitoring` | Same | Wrong keys (`ADM13-GAP-05`) |
| `/superadmin/monitoring/schedules` | `SchedulesMonitoring` | Same | `days_count` mismatch (`ADM04-GAP-03`) |
| Any other `/superadmin/*` or unknown URL | `<Route path="*" element={<Navigate to="/" replace />} />` (`:369`) | None | Silently dumps logged-in admins to public `/` (`ADM19-GAP-04`) |

### C.2 Confirmed Web Navigation Defects

1. **Duplicate navigation bars on every page (`ADM19-GAP-01` — P2):**
   - `App.tsx:346-353` wraps `SuperadminPanel` inside `AppShell`.
   - `AppShell.tsx:222-234` defines `superAdminNav` (11 items) and renders them in the left sidebar (`:423-460`).
   - `SuperadminPanel.tsx:25-40` defines `GOVERNANCE_NAV_ITEMS` (same 7 items) + `MONITORING_NAV_ITEMS` (same 4 items) and renders **both rows again** (`:51-118`) directly above `<Outlet />`.
2. **Guard shows error card before login & drops return URL (`ADM19-GAP-02` — P1):**
   - `RequireSuperadmin` is the **outermost** wrapper (`App.tsx:347-352`), so it runs before `AppShell`'s redirect (`AppShell.tsx:147-149`).
   - Unauthenticated (or Parent/Student) visitors to `/superadmin/dashboard` see a **`PermissionDeniedState`** ("SuperAdmin Privileges Required") with a `Go to Login` button calling `navigate('/superadmin/login')` (`RequireSuperadmin.tsx:28-39`) — a history **push** (Back returns to the error card), with **no `redirect`/`from` URL**, and **no JWT `exp` check** (`ADM01-GAP-05`).
   - `SuperAdminLogin.tsx:67` always navigates to `/superadmin/dashboard` after login, ignoring any intended destination.
3. **`AppShell` active-link, badge, drawer & irrelevant-link defects (`ADM19-GAP-03` — P2):**
   - **Active-link matching (`:426-428`):** `location.pathname === item.to || location.pathname.startsWith(item.to)` — detail routes like `/superadmin/students/child_1` or `/superadmin/parents/parent_1` match **no** nav item (no highlighted section).
   - **Unreadable badge contrast (`:449`):** Non-Blocked badges (`Root`, `Billing`, `Live`) use `bg-white/80 text-slate-200` — **light-gray text on a white pill** (fails WCAG contrast in Light Lavender theme).
   - **Irrelevant SuperAdmin links:** Top-right user chip links to `/login` ("Switch Account / Onboarding Wizard", `:339-346`); sidebar footer renders an **`Onboarding`** button → `/onboarding` (`:465-471`) even for SuperAdmins.
   - **Mobile drawer (`:57`, `:352-366`):** Closes on nav-link tap (`:433`) and Escape (`:135-142`), but **not** on programmatic navigation / role switch (`:168-170`) or browser Back, and does not lock body scroll.
   - **Remount & scroll (`:479`):** `<div key={location.pathname} className="animate-page-enter">` remounts the whole subtree on path changes without scroll restoration on Back.
4. **Dead legacy portal (`ADM00-GAP-05`):** `SuperAdminPortal.tsx` is lazy-imported at `App.tsx:59-61` and never routed.

### C.3 Flutter Navigation Reality (`app_router.dart:102-166`, `session_scope.dart`)

- **Zero SuperAdmin routes or shell:** `Android_App/lib/router/routes.dart` has no `/superadmin/*` constants; `app_router.dart` registers none (`ADM19-GAP-05`).
- **Role guard hazard:** `app_router.dart:125` defines `isParentSession = isAuthenticated && !session.isStudent` — an admin session stored as `isStudent: false` would be redirected to `/parent/dashboard` (`ADM00-GAP-01`, `ADM01-GAP-04`).
- **Shell precedent:** Students use `ShellRoute` → `ChildShellPage` (`:352`); `STU-23` Wave 1 migrates to `StatefulShellRoute.indexedStack`. SuperAdmin needs its own `StatefulShellRoute.indexedStack` with `NavigationRail` (≥900dp) + `NavigationBar`/`Drawer` (<900dp).

---

## D. Feature Inventory (Navigation Capabilities)

| Capability | Description | User Action | Expected Behaviour | Status | Backend / Session Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Admin Route Guard & Return URL | Protect all `/superadmin/*` routes by verified admin role | Open admin URL while logged out / as Parent | Redirect to `/superadmin/login?redirect=<safe path>` → return after login; `401`/`403` enforced server-side | Web: Partially implemented (P1) · Flutter: Not implemented | `superadminSession` (Web) / `Role.superadmin` (Flutter) + `get_current_superadmin` | SuperAdmin | Error card before login; push not replace; no `redirect` or `exp` check (`ADM19-GAP-02`); Flutter misclassifies admin (`ADM19-GAP-05`) |
| Single Responsive Admin Shell | One sidebar/rail/drawer for all admin modules | Navigate between modules | One nav component, grouped sections, accurate active state on list & detail routes | Web: **Duplicated (P2)** · Flutter: Not implemented | React Router / GoRouter `StatefulShellRoute` | SuperAdmin | Duplicate nav bars (`ADM19-GAP-01`); prefix match & white-on-white badges (`ADM19-GAP-03`) |
| Entity Deep Links & Drill-Down | Open Parent 360°, Student 360°, Question editor, Audit detail directly | Click row/card → detail → Back | URL-addressable detail routes; Back restores list filters & scroll | **Not implemented (P1)** | Existing/approved admin endpoints (`ADM-03`–`ADM-18`) | SuperAdmin | No detail routes (`ADM19-GAP-04`); no scroll restoration (`ADM19-GAP-03`) |
| In-Shell 404 & Error Boundary | Handle unknown `/superadmin/*` paths gracefully | Open `/superadmin/typo` | In-shell `NotFoundState` with `Back to Dashboard` — never eject to `/` | **Not implemented (P2)** | Router `errorBuilder` / `*` child route | SuperAdmin | Global `*` → `/` (`App.tsx:369`, `ADM19-GAP-04`) |

---

## E. Screen-by-Screen Documentation (Route & Deep-Link Specification)

### E.1 Complete Target SuperAdmin Route Inventory (Existing + Phase 4)

| Canonical Path | Screen / Module | Deep-Link Query / Params | Active Nav Section | Status |
|---|---|---|---|---|
| `/superadmin/login` | `SuperAdminLoginPage` (`ADM-01`) | `?redirect=` (validated `/superadmin/*` only) | None (public) | Web exists; add redirect/exp guard; Flutter new |
| `/superadmin` → `/superadmin/dashboard` | Redirect (`App.tsx:355`) | — | Dashboard | Web exists; Flutter new |
| `/superadmin/dashboard` | `SuperAdminDashboardPage` (`ADM-02`) | — | **Dashboard** | Web exists; Flutter new |
| `/superadmin/users` | `AdminUserDirectoryPage` (`ADM-03`) | `?role=parents\|students&search=&offset=&child_id=` | **Users** | Web exists (add query sync); Flutter new |
| `/superadmin/parents/:parentId` | `AdminParentDetailPage` (`ADM-05`) | `:parentId` | **Users** (highlighted) | **New (Web & Flutter)** |
| `/superadmin/students/:childId` | `AdminStudentDetailPage` (`ADM-04`) | `:childId` | **Users** (highlighted) | **New (Web & Flutter)** |
| `/superadmin/subscriptions` | `AdminSubscriptionMonitoringPage` (`ADM-08`) | `?status=&plan_id=&account_role=&offset=` | **Subscriptions** | Web exists (split from plans/payments); Flutter new |
| `/superadmin/plans` | `AdminSubscriptionPlansPage` (`ADM-07`) | — | **Plans** (or Subscriptions tab) | **New route** (or `?tab=plans` on `/superadmin/subscriptions`) |
| `/superadmin/payments` | `AdminPaymentsAndRevenuePage` (`ADM-09`) | `?from=&to=&status=&plan_id=&account_id=&offset=` | **Payments** (or Subscriptions tab) | **New route** (or `?tab=payments` on `/superadmin/subscriptions`) |
| `/superadmin/questions` | `AdminQuestionBankPage` (`ADM-12`) | `?examId=&subjectId=&chapterId=&published=&edit={qid}&offset=` | **Question Bank** | Web exists (add pager/edit deep link); Flutter new |
| `/superadmin/content` | `AdminContentManagementPage` (`ADM-10`) | `?tab=flashcards\|cutoffs\|papers&college_id=` | **Content & Cutoffs** | Web exists (add tabs/papers); Flutter new |
| `/superadmin/syllabus` | `AdminSyllabusManagementPage` (`ADM-11`) | `?exam=&subject=&chapter=` | **Syllabus** | **New (Web & Flutter)** |
| `/superadmin/issues` | `AdminIssueModerationPage` (`ADM-18`) | `?status=open&question_id=&report_id=` | **Issue Moderation** (badge: open count) | **New** (move out of `SuperAdminQuestions.tsx:964`) |
| `/superadmin/assessments` | `AdminAssessmentsPage` (`ADM-12`) | `?tab=assignments\|custom_tests&create=1` | **Assessments** | Web exists (add Create Assignment); Flutter new |
| `/superadmin/ai-settings` | `AdminAiConfigurationPage` (`ADM-13`) | — | **AI Configuration** | Web exists (remove system/audit mix); Flutter new |
| `/superadmin/ai-monitoring` | `AdminAiMonitoringPage` (`ADM-13`) | `?from=&to=&feature=` | **AI Monitoring** | **New (Web & Flutter)** |
| `/superadmin/monitoring/tests` · `/submissions` · `/ai-results` · `/schedules` | `AdminMonitoringFeedPage` (`ADM-04`) | `?status=&exam_type=&student_id=&offset=` | **Monitoring** (matching sub-item) | Web exists (fix filters/pager); Flutter new |
| `/superadmin/analytics` | `AdminSystemAnalyticsPage` (`ADM-14`) | `?range=30d&granularity=day&tab=growth` | **System Analytics** | **New (Web & Flutter)** |
| `/superadmin/audit-logs` | `AdminAuditLogsPage` (`ADM-17`) | `?category=&action=&outcome=&target_id=&cursor=` | **Audit Logs** | **New (Web & Flutter)** |
| `/superadmin/roles` | `AdminRolesAndPermissionsPage` (`ADM-06`) | — | **Roles & Permissions** | **New (Web & Flutter)** |
| `/superadmin/settings` | `AdminSystemSettingsPage` (`ADM-16`) | — | **System Settings** | **New** (split from `/superadmin/ai-settings`) |
| `/superadmin/announcements` | `AdminAnnouncementsPage` (`ADM-15`) | — | **Announcements** *(only if approved)* | **Deferred / New if approved** |
| `/superadmin/*` (unmatched) | `AdminNotFoundPage` (inside admin shell) | — | None | **New** (replaces global `*` → `/`) |

### E.2 `SuperAdminShellPage` Specification (Web & Flutter)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `SuperAdminShellPage` (Web: refactored `AppShell` admin variant **without** duplicate `SuperadminPanel` tab rows; Flutter: `StatefulShellRoute.indexedStack` + `SuperAdminShellPage`) |
| **2. Screen purpose** | Provide one persistent, role-guarded navigation frame for all SuperAdmin modules |
| **3. Entry point** | Any authenticated `/superadmin/*` route |
| **4. Navigation destination** | Top-level branches preserve tab state; detail routes push onto the current branch's stack |
| **5. UI layout** | **Desktop (`≥1024dp`):** Fixed left `NavigationRail`/sidebar (260dp) with grouped sections: *Overview* (Dashboard, System Analytics), *Users & Billing* (Users, Subscriptions, Plans, Payments), *Content & Assessments* (Question Bank, Content & Cutoffs, Syllabus, Issue Moderation [badge], Assessments), *AI & Monitoring* (AI Configuration, AI Monitoring, Tests, Submissions, AI Results, Schedules), *System* (Audit Logs, Roles & Permissions, System Settings[, Announcements]). **Mobile (`<1024dp`):** Top app bar with hamburger → modal `Drawer` (or 5-item bottom `NavigationBar`: Dashboard, Users, Questions, Monitoring, More) |
| **6. Header and app bar** | Page title, environment/mock badge (`ADM-16` — truthful, not hardcoded demo), global search (optional), admin email menu (`Profile / Sign out` — **never** links to `/login` or `/onboarding`) |
| **7. Buttons and actions** | Nav items (`goBranch` on Flutter / `<NavLink>` on Web); `Refresh` per page; `Logout` → `POST /api/superadmin/logout` (`ADM01-GAP-01`) → clear admin session → `/superadmin/login` |
| **8. Forms and input fields** | Optional nav filter on mobile drawer; no global data-entry forms in shell |
| **9. Validation rules** | Redirect target validated: must start with `/superadmin/` and not `/superadmin/login` (prevents open redirects & loops); Parent/Student sessions never render admin shell |
| **10. Loading state** | Session-restore splash before guard decision (prevents flash of admin content or false error card) |
| **11. Empty state** | Nav badges show `0`/hidden when no open issues/alerts |
| **12. Error state** | API `401` anywhere in admin → clear admin session → `/superadmin/login?redirect=...`; `403` → `PermissionDeniedState` with `Sign in as SuperAdmin` |
| **13. Success state** | Smooth branch switch preserving scroll & filters |
| **14. Responsive behaviour** | Breakpoints: `<768dp` phone (bottom nav + drawer), `768–1023dp` tablet (collapsible rail), `≥1024dp` desktop (full sidebar) |
| **15. Accessibility requirements** | `aria-current="page"` on active link; Escape & scrim close drawer + body scroll lock; visible focus ring; sufficient badge contrast (`ADM19-GAP-03`) |
| **16. API calls triggered** | Session validation on cold start (e.g. `GET /api/superadmin/overview` or `/health` + `/system-config`); `GET /api/superadmin/pyq-reports?status=open&limit=1` (badge, optional); `POST /api/superadmin/logout` |
| **17. Data displayed** | Nav groups, open-issue badge, admin email, environment/mock indicator |
| **18. Permission requirements** | `Role.superadmin` + non-expired, non-revoked JWT |

### E.3 Target Admin Navigation Tree & Guard Flow

```mermaid
flowchart TD
    Start([Open /superadmin/* URL]) --> Restore{Restoring session?}
    Restore -- Yes --> Splash[Splash / Skeleton — no error flash]
    Restore -- No --> Auth{Valid, non-expired<br/>Role.superadmin session?}
    Auth -- No --> Login[/superadmin/login?redirect=original URL<br/>FIX ADM19-GAP-02: replace, not error card/]
    Login -->|Login success + server JWT verified| Shell
    Auth -- Yes --> Shell[SuperAdminShellPage<br/>FIX ADM19-GAP-01: ONE nav bar]

    Shell --> OV[Overview: Dashboard · System Analytics]
    Shell --> UB[Users & Billing: Users → Parent 360° / Student 360°<br/>Subscriptions · Plans · Payments]
    Shell --> CA[Content: Question Bank → Editor<br/>Content & Cutoffs · Syllabus · Issue Moderation · Assessments]
    Shell --> AIM[AI & Monitoring: AI Config · AI Monitoring<br/>Tests · Submissions · AI Results · Schedules]
    Shell --> SYS[System: Audit Logs · Roles & Permissions · System Settings]

    UB --> DetailPush[Push detail on branch stack<br/>Back restores list filters & scroll]
    CA --> DetailPush
    Shell --> Unknown{Matched route?}
    Unknown -- No --> InShell404[In-shell 404 → Back to Dashboard<br/>FIX ADM19-GAP-04: never eject to /]
```

---

## F. API Documentation (Navigation-Triggered Entry Calls)

Navigation itself has no dedicated backend endpoint; guards and shell badges rely on verified existing/proposed endpoints:

| Method | Endpoint | Triggered On | Auth & Role | Purpose in Navigation | Failure Behaviour |
|---|---|---|---|---|---|
| `POST` | `/api/superadmin/login` | `/superadmin/login` submit | Public | Establish admin session before returning to `?redirect=` | `401` inline error; `429` once throttled (`ADM01-GAP-02`) |
| `POST` | `/api/superadmin/logout` | Shell `Logout` → confirm | SuperAdmin JWT | Revoke server session before clearing local admin state (`ADM01-GAP-01`) | Best-effort with timeout; always clear local admin session |
| `GET` | `/api/superadmin/system-config` (or `/ai/health`) | Shell cold start | SuperAdmin JWT | Validate token + load environment/mock banner (`ADM-16`, `ADM-13`) | `401` → clear admin session → login with `redirect`; `403` → permission denied |
| `GET` | `/api/superadmin/pyq-reports?status=open&limit=1` *(once paginated)* | Shell mount (optional badge) | SuperAdmin JWT | Open-issue count badge on `Issue Moderation` nav item | Fail silently (hide badge) — never block shell render |
| Section entry GETs | `/overview`, `/users`, `/subscriptions`, `/questions`, `/content`, `/assessments`, `/tests`, `/audit-events`, etc. | Branch/detail mount | SuperAdmin JWT | Load destination screen (`ADM-20` maps all 36+ endpoints) | Section-level error + Retry; preserve shell navigation |

---

## G. Database Documentation

Navigation introduces **no new collections**. It relies on verified session and ownership fields:

| Store | Fields Used for Navigation | Notes / Constraints |
|---|---|---|
| HS256 Admin JWT | `role: "superadmin"`, `admin_id`, `email`, `exp` (target: **no `parent_id`**, `ADM01-GAP-03`) | Decoded client-side for proactive `exp` check; verified server-side on every request |
| `sessions` | `token_hash`, `role: "superadmin"`, `revoked` | Revocation checked on every API call (`auth_middleware.py:285`); Web logout must call `/logout` (`ADM01-GAP-01`) |
| `parents/{uid}`, `children/{child_id}`, `pyq_questions/{id}`, `pyq_reports/{id}`, `audit_events/{id}` | Resource IDs in deep links (`:parentId`, `:childId`, `?edit=`, `?target_id=`) | Every detail route re-authorizes via SuperAdmin JWT on fetch; `404` shows in-shell not-found |
| Client session storage (Web) | `eklavya_superadmin_session` (target: per-tab `sessionStorage` or httpOnly cookie, `ADM01-GAP-05`), `?redirect=` | Never store `redirect` from untrusted external origins |
| Client session storage (Flutter) | `FlutterSecureStorage` `admin_session` namespace (`ADM01-GAP-04`) | Isolated from `parent_session` and `child_session` |

---

## H. Flutter Implementation Specification (No Code)

1. **Route constants (`Android_App/lib/router/routes.dart`):**
   - Add `nameSuperAdminLogin = 'superadmin_login'` / `superAdminLogin = '/superadmin/login'`, `superAdminDashboard = '/superadmin/dashboard'`, `superAdminUsers = '/superadmin/users'`, `superAdminParentDetail = '/superadmin/parents/:parentId'`, `superAdminStudentDetail = '/superadmin/students/:childId'`, `superAdminSubscriptions`, `superAdminPlans`, `superAdminPayments`, `superAdminQuestions`, `superAdminContent`, `superAdminSyllabus`, `superAdminIssues`, `superAdminAssessments`, `superAdminAiSettings`, `superAdminAiMonitoring`, `superAdminMonitoringTests/Submissions/AiResults/Schedules`, `superAdminAnalytics`, `superAdminAuditLogs`, `superAdminRoles`, `superAdminSettings` (+ `superAdminAnnouncements` only if `ADM-15` approved), and typed path helpers (`superAdminParentPath(id)`, etc.).
2. **Role-aware redirect (`app_router.dart:119-166`, `ADM19-GAP-02`/`05`):**
   - Use `session.role == Role.superadmin` (never `!session.isStudent`).
   - Add `isSuperAdminAuthRoute = loc == AppRoutes.superAdminLogin`.
   - Unauthenticated/wrong-role on `/superadmin/*` → `/superadmin/login?redirect=${Uri.encodeComponent(state.uri.toString())}`.
   - Authenticated admin on `/superadmin/login` → `/superadmin/dashboard` (or validated `redirect`).
   - Add `errorBuilder` → `AdminNotFoundPage` when inside admin scope (never fall back to `/welcome` silently).
3. **`StatefulShellRoute.indexedStack` → `SuperAdminShellPage` (`ADM19-GAP-01`/`03`/`05`):**
   - 5 primary branches for bottom nav (`Dashboard`, `Users`, `Questions`, `Monitoring`, `More`), with the full grouped menu in `NavigationRail` (`≥900dp`) / `Drawer`:
     - Branch 0: Dashboard, System Analytics
     - Branch 1: Users (Parent 360°, Student 360°), Subscriptions, Plans, Payments
     - Branch 2: Question Bank, Content & Cutoffs, Syllabus, Issue Moderation, Assessments
     - Branch 3: Monitoring (Tests, Submissions, AI Results, Schedules, AI Monitoring)
     - Branch 4 (More): AI Configuration, Audit Logs, Roles & Permissions, System Settings, Logout
   - Detail routes (`/superadmin/parents/:parentId`, `/superadmin/students/:childId`, question editor) live **inside** their branch's navigator so Android Back pops to the filtered list before switching tabs or exiting.
   - Use `shell.goBranch(index)` (not `context.go` to arbitrary paths) for top-level switches; `context.push` for detail drill-downs.
4. **Deep-link query sync:**
   - Controllers read initial filters from `state.uri.queryParameters` (`role`, `status`, `exam`, `offset`, `edit`) and update the URL on filter/page change so rotation/process-death restore the exact view.
5. **Web fixes (`App.tsx`, `AppShell.tsx`, `SuperadminPanel.tsx`, `RequireSuperadmin.tsx`):**
   - **Remove duplicate nav:** Make `SuperadminPanel` a thin optional header/breadcrumb wrapper (or remove it and render `<Outlet />` directly under `RequireSuperadmin > AppShell`) so only **one** nav bar renders (`ADM19-GAP-01`).
   - **Fix guard:** In `RequireSuperadmin.tsx`, if `!loading && user?.role !== 'superadmin'`, render `<Navigate to="/superadmin/login" replace state={{ from: location.pathname + location.search }} />`; check JWT `exp`; `SuperAdminLogin` navigates back to validated `from` (`ADM19-GAP-02`).
   - **Fix `AppShell`:** Explicit `activePrefixes` per nav item (so `/superadmin/students/*` highlights Users); fix badge classes (`bg-[var(--color-primary)]/12 text-[var(--color-primary-strong)]`); hide `Onboarding` for SuperAdmin; make user chip open an admin menu (not `/login`); close mobile drawer on `location` change + lock body scroll (`ADM19-GAP-03`).
   - **Add routes & in-shell 404:** Register Phase 4 routes (§E.1), move `PyqReportsPanel` to `/superadmin/issues`, split `/superadmin/settings` & `/superadmin/payments`, and remove dead `SuperAdminPortal` lazy import (`ADM19-GAP-04`, `ADM00-GAP-05`).
   - Light Lavender cleanup (`ADM00-GAP-07`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fix Web guard & duplicate nav (`ADM19-GAP-01`, `ADM19-GAP-02`):** Redirect unauthenticated/expired users from `RequireSuperadmin` with `replace` + `state.from`; return to `from` after login; collapse `SuperadminPanel` duplicate tab rows into single `AppShell` sidebar | Clean login redirect & one nav bar on Web | `ADM-01` Web session fixes |
| **2** | **Fix `AppShell` active states, badges, drawer & role-specific links (`ADM19-GAP-03`):** Explicit `activePrefixes`, accessible badge contrast, hide `Onboarding` for admins, admin account menu instead of `/login`, drawer close-on-navigate + scroll lock | Polished, accessible Web shell | Step 1 |
| **3** | **Register Phase 4 routes & in-shell 404 on Web (`ADM19-GAP-04`):** Add `/superadmin/issues`, `/settings`, `/payments`, `/plans`, `/syllabus`, `/ai-monitoring`, `/analytics`, `/audit-logs`, `/roles`, `/parents/:id`, `/students/:id`; add admin `*` child route; remove dead `SuperAdminPortal` import | Every admin screen URL-addressable with safe 404 | `ADM-03`–`ADM-18` module screens |
| **4** | **Extend Flutter `Role` & GoRouter for SuperAdmin (`ADM19-GAP-05`, `ADM01-GAP-04`):** Add `Role.superadmin`, `/superadmin/*` route constants, `?redirect=` guard, `errorBuilder`, and `StatefulShellRoute` `SuperAdminShellPage` (rail/drawer/bottom nav) | Role-isolated, refresh-safe Flutter admin shell | `ADM-01` Steps 4–5 |
| **5** | **Wire Flutter admin screens into shell & add navigation tests (`ADM19-GAP-06`):** Connect module pages (`ADM-02`–`ADM-18`), query-param restore, Android Back tests, Web DOM router tests | Fully verified SuperAdmin navigation on Web & Flutter | Step 4 + module implementations |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Unauthenticated deep link → login → return | Web DOM E2E + Flutter widget | Logged out → open `/superadmin/issues?status=open` | Redirected **straight** to `/superadmin/login?redirect=...` (no "Privileges Required" card first); after login lands on `/superadmin/issues?status=open`; browser/Android Back does not return to error card (`ADM19-GAP-02`) |
| Open-redirect & wrong-role guard | Web + Flutter router test | `?redirect=https://evil.com`; Parent session (`isStudent=false` in legacy model) opens `/superadmin/users` | External redirect rejected (falls back to `/superadmin/dashboard`); Parent session sent to `/superadmin/login` — **never** treated as admin or Parent dashboard (`ADM19-GAP-02`/`05`) |
| Single navigation bar | Web DOM test | Render `/superadmin/dashboard` and `/superadmin/users` | Exactly **one** navigation landmark containing the 11+ admin links (no duplicate `SuperadminPanel` tab rows) (`ADM19-GAP-01`) |
| Active state on detail routes & badge contrast | Web DOM + Flutter widget | Open `/superadmin/parents/P1` and `/superadmin/students/S1` | **Users** nav item has `aria-current="page"`; badges meet WCAG AA contrast (no `text-slate-200` on `bg-white/80`) (`ADM19-GAP-03`) |
| Role-appropriate shell actions | Web DOM + Flutter widget | Inspect header & drawer as SuperAdmin | **No** `Onboarding` button and **no** user-chip link to `/login`; `Logout` calls `/api/superadmin/logout` (`ADM19-GAP-03`, `ADM01-GAP-01`) |
| Mobile drawer behavior | Web DOM + Flutter widget | Open drawer → navigate programmatically / switch role / press Escape | Drawer closes, body scroll unlocked, focus returned to menu button (`ADM19-GAP-03`) |
| In-shell 404 | Web + Flutter widget | Open `/superadmin/does-not-exist` while authenticated | Renders in-shell 404 with `Back to Dashboard` — URL stays in `/superadmin/*`, never ejects to `/` or `/welcome` (`ADM19-GAP-04`) |
| Flutter branch state & Android Back | Flutter integration test | Users → search "rajesh" → open Parent 360° → Back → switch to Questions → Back to Users | Search & scroll preserved; Back pops detail → list → exits only from root (`ADM19-GAP-05`) |
| Route-table completeness | Flutter unit + Web route test | Iterate all `AppRoutes.superAdmin*` constants and Web admin paths | Every route resolves to a real screen behind the admin guard (`ADM19-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM19-GAP-01` (P2 — Duplicate SuperAdmin navigation bars rendered on every admin page):**
   - **Evidence:** `App.tsx:346-353` nests `SuperadminPanel` inside `AppShell`. `AppShell.tsx:222-234, 423-460` renders all 11 admin links in the sidebar, and `SuperadminPanel.tsx:25-40, 51-118` renders the **same 11 links again** in two tab rows above `<Outlet />`.
   - **Affected files:** `Frontend_Website/src/App.tsx`, `Frontend_Website/src/superadmin/components/SuperadminPanel.tsx`, `Frontend_Website/src/components/AppShell.tsx`.
   - **Required fix:** Render a single navigation component (sidebar/drawer on Web; rail/bottom-nav/drawer in Flutter).

2. **`ADM19-GAP-02` (P1 — Guard shows "Privileges Required" error card before login, pushes history, drops return URL & ignores JWT expiry):**
   - **Evidence:** `RequireSuperadmin` wraps `AppShell` (`App.tsx:347-352`) and renders `PermissionDeniedState` (`RequireSuperadmin.tsx:28-39`) instead of `<Navigate replace>` when logged out; `navigate('/superadmin/login')` pushes history without `from`/`redirect`; `SuperAdminLogin.tsx:67` always goes to `/superadmin/dashboard`; no `exp` check (`ADM01-GAP-05`).
   - **Affected files:** `Frontend_Website/src/superadmin/components/RequireSuperadmin.tsx`, `Frontend_Website/src/superadmin/pages/SuperAdminLogin.tsx`.
   - **Required fix:** `<Navigate to="/superadmin/login" replace state={{ from: ... }} />` with proactive `exp` check and validated return navigation.

3. **`ADM19-GAP-03` (P2 — `AppShell` active-link prefix, white-on-white badges, mobile drawer & SuperAdmin-irrelevant header/footer links):**
   - **Evidence:** `AppShell.tsx:426-428` prefix match misses `/superadmin/parents/:id` & `/superadmin/students/:id`; `:449` uses `bg-white/80 text-slate-200` on badges; `:339-346` user chip links to `/login`; `:465-471` shows `Onboarding` to SuperAdmins; mobile drawer (`:57, 352-366`) doesn't close on programmatic navigation/Back or lock scroll; `:479` `key={location.pathname}` lacks scroll restoration.
   - **Affected files:** `Frontend_Website/src/components/AppShell.tsx`.
   - **Required fix:** Explicit `activePrefixes`, Light Lavender accessible badges, admin-only footer/menu, drawer close-on-location + scroll lock, and scroll restoration.

4. **`ADM19-GAP-04` (P1 — Missing canonical routes for Phase 4 modules, no in-shell 404 & dead `SuperAdminPortal` import):**
   - **Evidence:** `App.tsx:341-367` registers only the original 11 admin routes — none for `/superadmin/issues`, `/settings`, `/payments`, `/plans`, `/syllabus`, `/ai-monitoring`, `/analytics`, `/audit-logs`, `/roles`, `/parents/:id`, or `/students/:id`. Unknown URLs hit global `*` → `/` (`:369`). `SuperAdminPortal` is lazily imported unused at `:59-61` (`ADM00-GAP-05`).
   - **Affected files:** `Frontend_Website/src/App.tsx`, `Frontend_Website/src/superadmin/`.
   - **Required fix:** Register §E.1 routes, add an in-shell `*` admin 404, and remove the dead import.

5. **`ADM19-GAP-05` (P1 — Flutter SuperAdmin navigation absent & current router would classify an admin session as Parent):**
   - **Evidence:** `Android_App/lib/router/routes.dart` & `app_router.dart` have zero `/superadmin/*` routes; `app_router.dart:125` sets `isParentSession = isAuthenticated && !session.isStudent`; `session_scope.dart:2-14` lacks `superadmin`; no admin `StatefulShellRoute` exists (`ADM00-GAP-01`, `ADM01-GAP-04`).
   - **Affected files:** `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/superadmin/` (new shell).
   - **Required fix:** Implement Step 4 (`Role.superadmin`, guarded `StatefulShellRoute.indexedStack`, `NavigationRail`/drawer/bottom nav).

6. **`ADM19-GAP-06` (P2 — Zero runtime navigation/RBAC tests for SuperAdmin on Web or Flutter):**
   - **Evidence:** `Frontend_Website/test/superadmin.test.mjs` uses `readFileSync` string assertions; no Web DOM test verifies single nav bar, guard redirect with return URL, or detail-route active state; zero Flutter admin router tests exist.
   - **Affected files:** `Frontend_Website/test/`, `Android_App/test/router/`.
   - **Required fix:** Implement the Section J navigation test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Tabbed Billing vs Separate Routes:** Keep `/superadmin/subscriptions`, `/superadmin/plans`, and `/superadmin/payments` as **separate sidebar destinations** (recommended for deep-linking from Parent 360° and Dashboard) rather than one long scrolling page.
- **Command Palette (`Ctrl/Cmd+K`):** Optional quick-jump to any admin module, user ID, or question ID once detail routes exist.
- **Breadcrumbs on Detail Views:** Show `Users › Parents › Rajesh Sharma` / `Content › Issue Moderation › rep_123` for clear orientation on desktop.

---

## Unresolved Questions for Owner

1. **Billing navigation:** Separate sidebar entries for **Subscriptions**, **Plans**, and **Payments** (recommended), or tabs inside `/superadmin/subscriptions`?
2. **Mobile admin navigation:** 5-tab bottom bar (`Dashboard`, `Users`, `Questions`, `Monitoring`, `More`) + full drawer/rail on tablet/desktop (recommended), or drawer-only on phones?
3. **Web `SuperadminPanel`:** Remove the duplicate top tab rows and keep `AppShell` sidebar as the single Web admin navigation (recommended)?
