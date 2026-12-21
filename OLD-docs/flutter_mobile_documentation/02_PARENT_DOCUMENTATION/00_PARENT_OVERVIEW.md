# Parent Module — Overview, Persona Boundary & Portal Map

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Portal Overview (Persona Boundary, Ownership Model, Onboarding & Module Map) |
| **Persona** | Parent (`role: "parent"`, JWT `parent_id`); interacts with linked Student (`children/{child_id}.parent_id == parent_id`) and platform plans (`subscriptions/{parent_id}`) |
| **Module ID** | `PAR-00` |
| **Priority** | **P0** (foundation for all Parent modules `PAR-01`…`PAR-20`) |
| **Dependencies** | Phase 1 Master Docs (`PERSONA_OVERVIEW.md`, `AUTHENTICATION_AND_AUTHORIZATION.md`, `DATABASE_OVERVIEW.md`, `GAP_ANALYSIS.md`); approved Phase 2 Student docs (`STU-01`, `STU-03`, `STU-11`, `STU-14`–`STU-19`) for shared child-data contracts |
| **Current implementation status** | **Backend:** Comprehensive `/api/parent/*`, `/api/onboarding/*`, `/api/hermes/parent/*`, `/api/schedule/*`, `/api/diagnostic-test/*`, `/api/payment/*` surfaces with token-authoritative ownership checks (`_enforce_parent_ownership`, `_enforce_child_ownership`, `verify_schedule_access`), but **child `PUT`/`DELETE` missing auth dependency (`500`)** (`STU-03`), **dead notification toggles & onboarding push contradiction** (`STU19-GAP-03`), and **student-seeded fake activity pollutes parent views** (`STU14-GAP-02`) · **Web:** `ParentPortal.tsx` (7 tabs) + dedicated results/schedule pages — **tab clicks don't sync URL** and **dark Tailwind classes remain** · **Flutter:** Most screens exist (dashboard, onboarding, child create/view/edit, link OTP, results, reports, schedule test/viewer/generator/history, goals, homework, subscription, settings), but **"View Results" misroutes `childId` as `analyticsId`** (`PAR00-GAP-01`), **Daily Briefing hits Premium API blindly without Upgrade CTA & lacks TTS** (`PAR00-GAP-02`), **homework builder exists in Flutter despite GAP-015 SuperAdmin-only creation (`403`)** (`PAR00-GAP-03`), and **dark `DesignTokens` neon accents remain** |
| **Source files analysed** | `Backend/routers/{parent_dashboard_router,parent_router,child_router,exam_router,preferences_router,hermes_router,schedule_router,diagnostic_test_router,payment_router,marks_router}.py`, `Backend/services/{parent_dashboard_service,child_service,preferences_service,feature_gating_service}.py`, `Backend/models/{parent_models,child_models,preferences_models}.py`, `Frontend_Website/src/App.tsx`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/pages/parent/{ScheduleGeneratePage,ScheduleHistoryPage,ParentScheduleViewerPage,ParentResultsViewerPage}.tsx`, `Android_App/lib/features/parent/**`, `Android_App/lib/features/onboarding/**`, `Android_App/lib/features/payment/presentation/pages/subscription_page.dart`, `Android_App/lib/core/design_system/tokens/design_tokens.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Defines the **Parent persona contract** — what a parent can see and do for their own account and linked children, how parent-child linking and multi-child families work, how Premium entitlements propagate from parent to child, and how the 21 Parent modules (`PAR-00`…`PAR-20`) fit together across FastAPI, React web, and Flutter.
- **Problem it solves:** Prevents cross-family data exposure (BOLA/IDOR), role confusion (parents attempting student-only actions), misleading Premium upsells, and broken navigation between dashboard cards and detail screens.
- **Who uses it:** Parents/guardians of students in Classes 9–12 preparing for JEE Main, JEE Advanced, NEET-UG, and MHT-CET.
- **Expected outcome:** A parent registers/logs in, completes onboarding (preferences → create or OTP-link child → exam selection), monitors real child progress and test results, schedules diagnostic tests and study plans, receives Premium AI briefings/reports when entitled, manages family billing, and never encounters dead buttons or another family's data.

---

## C. Existing Application Analysis

### C.1 Parent Permission & Ownership Model (Verified in Source)

| Capability | Parent (own / linked child) | Student (self) | SuperAdmin | Enforcement point |
|---|---|---|---|---|
| Own profile, language & notification preferences | **Read/Write own** | Read own child record; no student prefs API | Read/Write all | `_enforce_parent_ownership` (`parent_dashboard_router.py:58-71`) — token UID wins; mismatched `parent_id` → `403` |
| List linked children | **Read own children** (`GET /api/parent/children`) | Self only | All | `ChildService.get_children_for_parent(parent_id)` |
| Create new child account (Option A) | **Create** (`POST /api/onboarding/child`, `/api/parent/children/create`) | Cannot self-register | Can manage | `child_router.py` / `parent_dashboard_router.py:463` |
| Link existing student via 6-digit OTP (Option B) | **Request & verify OTP; unlink** | Approves via OTP sent to student email | Can manage | `parent_dashboard_router.py:480-524` → `ChildService` |
| Edit / delete child profile | **Intended Parent-only**, but **`PUT`/`DELETE /api/onboarding/child/{id}` crash with `500`** (missing `Depends(get_current_user)`) | Read-only | Can manage | `child_router.py` (`STU-03` P1) |
| Select child's exam & preferences | **Write** (`/api/onboarding/exam/*`) | Read | Write | `exam_router.py` + ownership check |
| View child dashboard, analytics, test results, notebooks, errors, topics | **Read-only** for **linked** children | Read/Write own | Read all | `_enforce_child_ownership` (`parent_dashboard_router.py:74-88`), `authorize_student_target` (`testing_auth.py:145-159`) |
| Schedule diagnostic tests for child | **Create/schedule/cancel** | Take assigned tests only | Full management | `diagnostic_test_router.py` (`POST /schedule`, `/generate*`) |
| Generate / regenerate / update / delete study schedule | **Full management** (also Student self in backend; **Flutter restricts to Parent**) | View + log daily progress | Full management | `verify_schedule_access` (`schedule_router.py:141-178`) |
| Mark daily schedule progress | Backend allows linked parent; **Flutter enforces Student-only (`Role.child`)** | **Primary actor** | Allowed | `ChildScheduleRepository.updateProgress` (`schedule_repository_impl.dart:153`) |
| Hermes Socratic chat & Mastery Quizzes | **Forbidden (`403`)** | **Student-only** | Forbidden (`403` on chat) | `hermes_router.py:168-172`, `_require_student_role` |
| Hermes Parent Overview (7-day activity, attention flags) | **Parent-only** (`GET /api/hermes/parent/overview`) | `403` | `403` | `_require_parent_role` (`hermes_router.py:480-485`) |
| **Weekly Report & Daily Parent Briefings** | Basic `/api/parent/reports/weekly/{id}` & `/dashboard/{id}` = **Free**; Hermes `/parent/weekly`, `/summary/*` = **Premium** (`hermes_weekly_report`, `hermes_daily_summary`) | Student can read own summary if entitled | `403` on parent-only routes | `FeatureGatingService.require` |
| Family Subscription & Payments | **Own payer account** (`subscriptions/{parent_id}`); Premium unlocks **all linked children** | Own payer account (`subscriptions/{child_id}`) | Manage plans/grants via `/api/superadmin/*`; `403` on `/api/payment/*` user routes | `_resolve_payer_scope` (`payment_router.py:82-101`), `FeatureGatingService.get_entitlements` |
| Homework / Assignments | **View** child submissions & classroom analytics; **creation is SuperAdmin-only (GAP-015)** | Join via code & submit | **Create** (`POST /api/assignment/teacher/create`) | `marks_router.py:158-165`, `require_assignment_creator` |
| Parent Goals (`/api/parent/goals/{child_id}`) | **Create / read / update** goals for linked child | Read own goals (if exposed) | Manage | `parent_dashboard_router.py:325-409` |

### C.2 Parent-Child Linking & Multi-Child Support
- **Storage:** `children/{child_id}` holds `parent_id` (single owning parent). `ChildService.get_children_for_parent(parent_id)` queries `children.where("parent_id", "==", parent_id)`.
- **Two onboarding paths (`ParentPortal.tsx:1004-1169`, `ChildProfileCreatePage`):**
  - **Option A — Create child account:** Parent creates username/password child profile; child logs in at `/auth/login-child`.
  - **Option B — Link existing student:** `POST /api/parent/children/link/request-otp` (`student_email`) → 6-digit OTP → `POST /api/parent/children/link/verify-otp`; checks student eligibility and no prior parent link. `POST /api/parent/children/{child_id}/unlink` removes the link while preserving the student's account, tests, and progress.
- **Multi-child behavior & pitfalls:**
  - `GET /api/parent/children` returns all linked children; web `ParentPortal` has an `activeChildId` switcher.
  - **Default-child ambiguity:** When `child_id` is omitted, several backends pick the **first** linked child:
    - `hermes_router.resolve_child_access` (`lines 131-133`): first `children.where("parent_id", "==", uid)` doc.
    - `default_student_scope` (`testing_auth.py:167-170`): **alphabetically first** child ID — used by `_gate_ai_feature` for `/api/ai-hub/rank/predict` & `/qa/generate-similar-questions` (`STU17-GAP-08`).
  - Flutter `ParentDashboardController` / `ParentSettingsController` resolve the child via `getChild(parentId)` (`_onboardingRepo.getChild(parentId)`) rather than an explicit multi-child switcher on every screen (`PAR00-GAP-04`).

### C.3 Web Parent Portal (`Frontend_Website/src/App.tsx:239-338`, `ParentPortal.tsx`)
- **Routes:**
  - `/parent/dashboard`, `/parent/reports`, `/parent/assignments`, `/parent/billing`, `/parent/diagnostic-tests`, `/parent/schedule-test` → all render `ParentPortal` inside `AppShell` (`requiredRole='parent'`).
  - `/parent/results`, `/parent/results/:analyticsId` → `ParentResultsViewerPage`.
  - `/parent/schedule/:childId?` → `ParentScheduleViewerPage`; `/parent/schedule/generate/:childId?` → `ScheduleGeneratePage`; `/parent/schedule/:childId/history` → `ScheduleHistoryPage`.
  - `/schedule/day/:scheduleId/:dayNumber` → shared `DayDetailPage`.
- **Tabs (`ParentPortal.tsx:156-171`):** `overview`, `reports` (**Weekly Report & Daily Parent Briefings**), `diagnostic_tests`, `goals`, `assignments`, `billing`, `child_profile`.
- **Confirmed web gaps (`PAR00-GAP-05`):**
  - Tab buttons call `setActiveTab(...)` **without updating the URL** (`lines 846-905`) — refreshing while on `billing` or `reports` resets to `overview` unless the URL was opened directly.
  - Dark Tailwind classes (`bg-slate-900`, `bg-slate-950`, `text-white`, `text-slate-400`, `bg-emerald-600`) remain throughout `ParentPortal.tsx`, inconsistent with the Light Lavender Luxury redesign (`GAP-07`).

### C.4 Flutter Parent Portal (`Android_App/lib/features/parent/`, `onboarding/`, `router/app_router.dart`)
- **Routes (`app_router.dart`):**
  - Auth: `/welcome`, `/parent/register`, `/parent/login`, `/parent/forgot-password`, `/parent/verify-email?email=`, `/parent/verify-phone?phone=`, aliases `/auth/login-parent`, `/auth/register-parent`.
  - Onboarding: `/parent/onboarding/preferences`, `/parent/child-profile/create(?next=onboarding_exam)`, `/parent/onboarding/exam-select?child_id=`.
  - Dashboard & child: `/parent/dashboard`, `/parent/child-profile`, (`nameChildProfileEdit` unregistered — pushed imperatively).
  - Monitoring & planning: `/parent/results(?child_id=&analyticsId=)`, `/parent/results/detail/:analyticsId`, `/parent/reports?child_id=`, `/parent/goals?child_id=`, `/parent/schedule-test?child_id=`, `/parent/schedule-success`, `/parent/scheduled-tracker?child_id=`, `/parent/schedule/generate/:childId`, `/parent/schedule/:childId`, `/parent/schedule/history/:childId`, `/schedule/day/:scheduleId/:dayNumber`.
  - Homework, billing & settings: `/parent/homework-builder`, `/parent/classroom-analytics`, `/parent/subscription`, `/parent/settings`.
- **Navigation pattern:** `ParentDashboardPage` uses app-bar icons (`Homework & Codes`, `Subscription`, `Settings`) + card buttons (`Schedule Test`, `View Results`, `Weekly Report`, `Goals`) using `context.go(...)` — replacing the stack rather than pushing (`parent_dashboard_page.dart:50-66, 520-567`).
- **Confirmed Flutter gaps:**
  1. **PAR00-GAP-01 (P1 — "View Results" passes `childId` as `analyticsId`):** `parent_dashboard_page.dart:534` calls `AppRoutes.parentResultsPath(state.childId)` → `/parent/results?analyticsId=<childId>` with `child_id=''`. Should use `AppRoutes.parentResultsChildPath(state.childId!)` (`routes.dart:147`).
  2. **PAR00-GAP-02 (P1 — Daily Briefing hits Premium API blindly, no Upgrade CTA, no TTS):** `parent_dashboard_controller.dart:285` calls `GET /api/hermes/summary/{childId}` on every dashboard load even for Free parents (swallowing `403` silently), and `_DailySummaryCard` (`parent_dashboard_page.dart:1486-1570`) always shows an enabled `Generate Today's Summary` button with `summaryError: e.toString()` on `403`, no entitlement pre-check, no link to `/parent/subscription`, and **no `Listen` / TTS support** (`flutter_tts` absent, `GAP-09`).
  3. **PAR00-GAP-03 (P1 — Homework Builder offered to Parents despite SuperAdmin-only backend):** Dashboard app bar links to `/parent/homework-builder` (`parent_dashboard_page.dart:50-51`), but GAP-015 (`marks_router.py:158-165`) restricts assignment creation to **SuperAdmin** (`require_assignment_creator`) — parents receive `403` when trying to create.
  4. **PAR00-GAP-06 (P2 — Dark-theme tokens & hardcoded colors):** `DesignTokens` (`design_tokens.dart:24-27`) still defines neon `primaryTeal = 0xFF00B894` and `electricCyan = 0xFF00CEC9` (used in `_DailySummaryCard`, `parent_dashboard_page.dart:1505`), and `parent_settings_page.dart:542, 603, 713` uses `Colors.white` / `Colors.white12` / `Colors.white54` (`STU19-GAP-06`).

---

## D. Feature Inventory (Phase 3 Module Map)

| Order | Module ID | File | Feature scope | Primary backend dependencies | Existing Flutter status | Priority |
|---|---|---|---|---|---|---|
| 1 | `PAR-00` | `00_PARENT_OVERVIEW.md` | Persona boundary, ownership, onboarding & portal map | `/api/parent/*`, `/api/onboarding/*` | Shell/dashboard exist; gaps §C.4 | P0 |
| 2 | `PAR-01` | `01_PARENT_AUTHENTICATION.md` | Parent register (email/phone/Google), login, OTP verification, forgot password, token refresh/logout | `/api/auth/register/*`, `/api/auth/login/*`, `/api/auth/token/refresh`, `/api/auth/logout`, `/api/verification/*` | Wired (`auth_remote_data_source`, `parent_remote_data_source`) | P0 |
| 3 | `PAR-02` | `02_PARENT_DASHBOARD.md` | Child KPIs, upcoming tests, active schedule, attention flags, child switcher | `/api/parent/dashboard/{id}`, `/api/hermes/parent/overview`, `/api/diagnostic-test/student/{id}` | Exists; **View Results misroute (`PAR00-GAP-01`)**, single-child resolution | P0 |
| 4 | `PAR-03` | `03_PARENT_PROFILE_AND_SETTINGS.md` | Parent profile, language, 9 notification toggles, email schedule, quiet hours, logout | `GET/PUT /api/parent/notifications/settings`, `/api/onboarding/preferences`, `/api/v1/parent/communication-preferences` | `ParentSettingsPage` exists; push disabled (GAP-051); dead toggles (`STU19-GAP-03`) | P1 |
| 5 | `PAR-04` | `04_PARENT_CHILD_LINKING_AND_MANAGEMENT.md` | Create child (Option A), OTP link (Option B), view/edit/delete child, unlink, multi-child | `/api/onboarding/child*`, `/api/parent/children*` | Create/view/link/unlink exist; **`PUT`/`DELETE` `500` (`STU-03`)**; edit route unregistered | P0 |
| 6 | `PAR-05` | `05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` | Exam target, syllabus mastery, weak areas, upcoming tasks, goals | `/api/onboarding/exam/*`, `/api/hermes/progress`, `/api/parent/goals/{id}` | Exam wizard + `GoalsPage` exist | P0 |
| 7 | `PAR-06` | `06_PARENT_PERFORMANCE_ANALYTICS.md` | Subject/topic accuracy trends, mastery breakdown, peer/percentile comparison | `/api/analytics/student/{id}`, `/api/analytics/{id}/*`, `/api/student/compare/percentile` | `AnalyticsReportViewer` shared; trend depth limited | P1 |
| 8 | `PAR-07` | `07_PARENT_TEST_RESULTS.md` | Read-only child test results list & report detail | `/api/analytics/student/{id}`, `/api/diagnostic-test/{id}/results` | `ParentResultsPage` exists; **dashboard entry misrouted (`PAR00-GAP-01`)** | P0 |
| 9 | `PAR-08` | `08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md` | Basic weekly metrics (Free) + Premium Hermes daily briefing, voice readout & 7-day AI weekly report | `/api/parent/reports/weekly/{id}`, `/api/hermes/summary/*`, `/api/hermes/parent/weekly` | Text summary exists; **blind `403` & no Upgrade CTA (`PAR00-GAP-02`)**, **no TTS (`GAP-09`)** | P0 |
| 10 | `PAR-09` | `09_PARENT_ATTENDANCE_AND_ACTIVITY.md` | Active days, streak, monthly heatmap, chat/quiz activity (no school attendance API) | `/api/hermes/parent/overview`, `/api/hermes/parent/weekly`, `/api/targets/heatmap` | Partial (`active_days`, heatmap); fake seed risk (`STU14-GAP-02`) | P1 |
| 11 | `PAR-10` | `10_PARENT_STUDY_PROGRESS.md` | Syllabus coverage, schedule completion %, hours studied, drift | `/api/schedule/progress/{id}`, `/api/syllabus/coverage/{id}`, `/api/study-center/parent-progress/{id}` | Partial via schedule viewer | P1 |
| 12 | `PAR-11` | `11_PARENT_AI_INSIGHTS.md` | Hermes attention flags, Concept Wall alerts, recommended parent action | `/api/hermes/parent/overview`, `/api/hermes/summary/{id}` (`recommended_parent_action`) | Attention flags shown; action linkage limited | P1 |
| 13 | `PAR-12` | `12_PARENT_STUDY_SCHEDULE.md` | Generate from analytics, view week strip, regenerate, pause/update, history, day detail | `/api/schedule/*`, `/api/study-materials/*` | Full flow exists; backend P1 fixes in `STU-15` (partial progress, mass assignment, past-exam, silent fallback) | P0 |
| 14 | `PAR-13` | `13_PARENT_NOTIFICATIONS.md` | Notification toggles, email report scheduling (SMTP), quiet hours, push scope | `/api/parent/notifications/settings`, `/api/parent/reports/email-schedule` | Settings UI exists; no alert dispatcher (`STU19-GAP-03`); SMTP-dependent (`GAP-12`) | P2 |
| 15 | `PAR-14` | `14_PARENT_SUBSCRIPTION_AND_PAYMENTS.md` | Family plans, Razorpay checkout, status/expiry, renewal & cancellation | `/api/payment/plans`, `/create-order`, `/verify`, `/subscription/{id}`, `/cancel/{id}`, `/reconcile/{id}` | `SubscriptionPage` shared; **drops `key_id` (`STU18-GAP-02`)**, missing status/history/cancel/reconcile (`GAP-04`) | P0 |
| 16 | `PAR-15` | `15_PARENT_PAYMENT_HISTORY.md` | Transaction ledger, statuses, invoices/receipts, pending-order recovery | `GET /api/payment/transactions/{id}`, `POST /api/payment/reconcile/{id}` | **Backend ready — Flutter method missing (`GAP-04`)** | P1 |
| 17 | `PAR-16` | `16_PARENT_SUPPORT_AND_HELP.md` | Password recovery help, FAQs, verified support channel | `/api/auth/*` recovery; no ticket API (`GAP-18`) | Forgot password exists; no Help/FAQ screen | P3 |
| 18 | `PAR-17` | `17_PARENT_NAVIGATION_MAP.md` | Complete Parent GoRouter map, guards, deep links & back-stack rules | N/A (client router + `verify_schedule_access`) | 20+ routes; `context.go` stack replacement & misroute (`PAR00-GAP-01`) | P1 |
| 19 | `PAR-18` | `18_PARENT_API_MAPPING.md` | Consolidated Parent Endpoint → DTO → Repository → Provider → Screen matrix | All Parent routers | To consolidate | P0 |
| 20 | `PAR-19` | `19_PARENT_IMPLEMENTATION_PLAN.md` | Ordered Parent remediation & build waves + traceability | `STU-23` shared backend fixes | To author | P0 |
| 21 | `PAR-20` | `20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` | Parent RBAC, ownership, Premium, Razorpay & real-device acceptance suite | `STU-24` harness | To author | P0 |

### Preserved Display Names (Mandatory)
- `Diagnostic Tests`
- `My Test Results & Analytics`
- `Weekly Report & Daily Parent Briefings`

---

## E. Screen-by-Screen Documentation (Portal Entry & Shell)

### E.1 `ParentDashboardPage` (`/parent/dashboard`) — Portal Home
1. **Screen name & purpose:** Central parent monitoring hub showing linked child's academic status, upcoming tests, study schedule, Hermes attention flags, daily briefing, and quick actions.
2. **Entry point:** Successful parent login (`/parent/login`) or authenticated parent visiting `/welcome` / `/parent/login` (redirected by `app_router.dart:138-140`).
3. **Navigation destinations:**
   - App bar: `Homework & Codes` → `/parent/homework-builder` (**blocked by GAP-015**), `Subscription` → `/parent/subscription`, `Settings` → `/parent/settings`.
   - Header card: `Child Profile` → `/parent/child-profile`.
   - Quick actions: `Schedule Test` → `/parent/schedule-test?child_id=...`, `View Results` → **currently misrouted** (`PAR00-GAP-01`), `Weekly Report` → `/parent/reports?child_id=...`, `Goals` → `/parent/goals?child_id=...`.
   - Schedule card → `/parent/schedule/:childId` / `/parent/schedule/generate/:childId`.
4. **UI layout (target Light Lavender Luxury):**
   - Top child selector (required for multi-child families — currently missing/single-child).
   - Child summary & exam countdown card; upcoming diagnostic tests; active study schedule progress; Concept Wall / attention flags card; **Weekly Report & Daily Parent Briefings** preview card (with Premium lock + Upgrade CTA for Free parents); quick-action grid.
5. **Buttons & actions:** Refresh, child switcher, Schedule Test, View Results, Generate/Read Briefing (Premium), Upgrade (Free).
6. **Forms & validation:** None directly on dashboard (delegated to child/schedule/test flows).
7. **Loading state:** Per-section skeletons; monitoring failures (`/api/hermes/parent/overview`) are additive and must not blank the main dashboard (`parent_dashboard_controller.dart:294-296`).
8. **Empty state:**
   - No linked child → CTA *"Add or link your child"* → `/parent/child-profile/create` or OTP link sheet.
   - No active schedule → *"Generate a personalized study plan from your child's latest test analysis."*
   - Free plan briefing → *"Daily AI briefings and AI weekly reports are Premium features"* + `Upgrade to Premium` (never a raw `403` error string).
9. **Error state:** Inline retryable banners per failed slice; `403` on linked child → re-select child / re-link.
10. **Success state:** Real Firestore-backed metrics; zero fabricated demo activity (`STU14-GAP-02` fixed).
11. **Responsive & accessibility:** Phone single column; tablet 2-column grid (`≥900 dp`); ≥48 dp action buttons; semantic labels on icon-only app-bar buttons (already has `tooltip`).
12. **API calls triggered:** `GET /api/parent/children` (or `/api/onboarding/child`), `GET /api/parent/dashboard/{child_id}`, `GET /api/diagnostic-test/student/{child_id}`, `GET /api/schedule/student/{child_id}`, `GET /api/hermes/parent/overview?child_id=...`, `GET /api/hermes/summary/{child_id}` (**only if Premium** — fix `PAR00-GAP-02`).
13. **Permissions:** Verified Parent JWT; `_enforce_child_ownership(child_id, parent)` on every child-scoped call.

### E.2 Parent Onboarding Flow (Web `/onboarding` & Flutter Wizard)
1. **Purpose:** Guide newly registered parents through language/notification preferences → child creation or OTP linking → exam selection & topic seeding.
2. **Steps (`exam_router.py:498-500`, `MODULE_ROADMAP.md`):**
   - Step 1: `OnboardingPreferencesPage` (`POST /api/onboarding/preferences?parent_id=...`) — language (`en|hi|mr`), email/SMS/push toggles (**disable Push per `STU19-GAP-03`**), teaching involvement.
   - Step 2: `ChildProfileCreatePage` (`POST /api/onboarding/child` or OTP link) → `?next=onboarding_exam`.
   - Step 3: `OnboardingExamSelectPage` (`GET /api/onboarding/exams/available`, `POST /api/onboarding/exam/select`, `PUT /api/onboarding/exam/preferences`, `POST /api/hermes/admin/seed-topics`).
3. **Validation:** Age/grade/class rules in `exam_validators.dart` & `child_models.py`; language restricted to `en|hi|mr` on preferences; exam date in future.
4. **Completion gate:** `GET /api/onboarding/status` determines whether to enter wizard or `/parent/dashboard`.

### E.3 Parent Journey Diagram

```mermaid
flowchart TD
    A["/welcome → /parent/register or /parent/login"] --> B["Verify Email / Phone OTP (if required)"]
    B --> C{"GET /api/onboarding/status"}
    C -->|"Incomplete"| D["1. Preferences (disable Push)<br/>2. Create Child OR Link via OTP<br/>3. Select Exam + Seed Topics"]
    C -->|"Complete"| E["/parent/dashboard"]
    D --> E
    E --> F["Child Academic Overview & Goals (/parent/goals)"]
    E --> G["Diagnostic Tests: Schedule (/parent/schedule-test) → Tracker → Results (/parent/results)"]
    E --> H["Weekly Report & Daily Parent Briefings (/parent/reports)"]
    E --> I["Study Schedule: Generate (/parent/schedule/generate/:childId) → Viewer → Day Detail"]
    E --> J["Subscription & Payments (/parent/subscription) → Razorpay → History"]
    E --> K["Settings (/parent/settings) → Preferences / Logout"]
    H -.->|"Free plan 403"| J
    G -.->|"Results button PAR00-GAP-01 FIX"| G
```

---

## F. API Documentation (Parent API Families Summary)

| Family | Key endpoints | Auth & role | Premium gate | Detailed module |
|---|---|---|---|---|
| Parent Auth | `POST /api/auth/register/simple`, `/register/parent/email`, `/register/parent/phone`, `/register/parent/google`, `/login/email`, `/login/phone`, `/login/google`, `/token/refresh`, `/logout`, `GET /me` | Public / Parent JWT | Free | `PAR-01` |
| OTP & Verification | `/api/verification/*`, `/api/auth/*` verify endpoints | Public / JWT | Free | `PAR-01` |
| Preferences & Onboarding | `POST/GET/PUT /api/onboarding/preferences`, `GET /api/onboarding/status` | Parent self (`_enforce_parent_ownership`) | Free | `PAR-03`, `PAR-04` |
| Child Management | `POST/GET /api/onboarding/child`, **`PUT`/`DELETE /api/onboarding/child/{id}` (broken `500`)**, `GET /api/parent/children`, `POST /api/parent/children/create`, `/link/request-otp`, `/link/verify-otp`, `POST /children/{id}/unlink`, `GET /api/parent/of-child/{id}` | Parent self + child ownership | Free | `PAR-04` |
| Exam Selection | `GET /api/onboarding/exams/available`, `POST /api/onboarding/exam/select`, `GET/PUT /api/onboarding/exam/preferences`, `POST /api/hermes/admin/seed-topics` | Parent (linked child) / SuperAdmin | Free | `PAR-05` |
| Child Dashboard & Goals | `GET /api/parent/dashboard/{child_id}`, `POST/GET/PUT /api/parent/goals/{child_id}[/{goal_id}]` | Parent (linked child) | Free | `PAR-02`, `PAR-05` |
| Reports & Briefings | `GET /api/parent/reports/weekly/{child_id}` (Free basic), `GET /api/hermes/parent/overview` (Free), `GET /api/hermes/parent/weekly` (**Premium**), `POST /api/hermes/summary/generate/{id}` & `GET /api/hermes/summary/{id}` (**Premium**) | Parent (linked child; Hermes parent routes strictly Parent-only) | Basic Free; Hermes AI **Premium** (`hermes_weekly_report`, `hermes_daily_summary`) | `PAR-08`, `PAR-11` |
| Notifications & Email | `GET/PUT /api/parent/notifications/settings` (`push=true` → `422`), `POST /api/parent/reports/email-schedule` | Parent self + child ownership | Free (SMTP required for actual email, `GAP-12`) | `PAR-13` |
| Analytics & Coverage | `GET /api/analytics/student/{id}`, `GET /api/analytics/{id}`, `/insights`, `/weak-topics`, `GET /api/syllabus/coverage/{id}/*`, `GET /api/study-center/parent-progress/{id}` | Parent (linked child) | Free | `PAR-06`, `PAR-10` |
| Test Scheduling | `POST /api/diagnostic-test/generate`, `/generate-async`, `GET /generation/status/{job_id}`, `POST /schedule`, `GET /student/{id}`, `GET /{id}/status`, `GET /{id}/results`, `DELETE /{id}` | Parent (linked child) / SuperAdmin | Free-tier "1 diagnostic test" advertised (unenforced, `GAP-08`) | `PAR-02`, `PAR-07` |
| Study Schedule | `POST /api/schedule/generate`, `GET /student/{id}`, `/history`, `GET /{id}`, `POST /{id}/regenerate`, `PUT /{id}`, `DELETE /{id}`, `GET /progress/{id}`, `/progress/today` | `verify_schedule_access` (Parent linked child) | Free (no entitlement check) | `PAR-12` |
| Homework / Assignments | `GET /api/assignment/student/id/{id}/analysis`; **`POST /api/assignment/teacher/create` is SuperAdmin-only** | Parent view / SuperAdmin create | Free | `PAR-02`, `ADM-12` |
| Subscription & Payments | `GET /api/payment/plans` (public), `POST /create-order`, `/verify`, `GET /subscription/{uid}`, `/transactions/{uid}`, `POST /cancel/{uid}`, `/reconcile/{order_id}` | Own Parent (or Student) payer only; SuperAdmin `403` | Paid plans | `PAR-14`, `PAR-15` |
| v1 Parent (avoid initially) | `/api/v1/parent/children*`, `/api/v1/parent/communication-preferences` | **Firebase ID token in prod (`GAP-01`)** | — | Defer (`REC-02`) |

---

## G. Database Documentation (Parent-Owned & Child-Scoped Collections)

| Collection | Key fields | Parent access pattern | Ownership & known issues |
|---|---|---|---|
| `parents` | `parent_id`, `name`, `email_address`/`email`, `phone`, auth metadata | Read own doc | `parent_id` = JWT `parent_id` |
| `parents/{parent_id}/preferences/settings` | `language` (`en\|hi\|mr`), `email_notifications`, `sms_notifications`, `push_notifications`, `teaching_involvement` | Read/Write own | Also read by `HermesAgentService.resolve_language` for child's Hermes chat (`STU16-GAP-07`); accepts unsupported `push_notifications: true` (`STU19-GAP-03`) |
| `notification_settings` | `parent_id`, 9 alert booleans + `email_notifications` + `push_notifications` | Read/Write own (`GET/PUT /api/parent/notifications/settings`) | Never read by any alert dispatcher (`STU19-GAP-03`) |
| `children` | `child_id`, `parent_id`, `name`, `username`, `grade`, `target_exam`, `is_active` | Query `.where("parent_id", "==", uid)`; verify `doc.parent_id == uid` | Single `parent_id` per child; `PUT`/`DELETE` broken in `child_router.py` (`STU-03`) |
| `exam_selections` | `student_id` (`child_id`), `exam_types[]`/`exam_type`, `exam_date`, `subject_preferences` | Read/Write for linked child | Defaults to `JEE_MAIN` if absent (`micro_topic_service.py:185`) |
| `goals` (via `ParentDashboardService`) | `goal_id`, `child_id`, `parent_id`, `goal_type`, `target`, `status` | CRUD for linked child | Verify collection name & indexes in `PAR-05` |
| `report_schedules`, `delivery_logs` | `parent_id`, `child_id`, `email`, `frequency`, `quiet_hours_*`, `delivery_status` | Create via `/reports/email-schedule` | `delivery_status = configuration_required` when SMTP unset (`GAP-12`) |
| `subscriptions` & `subscriptions/{uid}/history` | `plan_id`, `status`, `start_date`, `end_date`, `cancel_at_period_end`, `payer_role` | Own `subscriptions/{parent_id}`; children's entitlements check this doc | Renewals discard remaining days (`STU18-GAP-06`); cancel leaves `status="active"` (`STU18-GAP-04`) |
| `transactions` | `parent_id` (payer UID), `order_id`, `payment_id`, `amount`, `status`, `plan_id` | Query `.where("parent_id", "==", uid)` | Invalid-signature pre-auth failure mark (`STU18-GAP-05`); `payment.failed` ignored (`STU18-GAP-07`) |
| Child academic collections (read-only for parent) | `diagnostic_tests`, `test_submissions`, `analytics_reports`, `schedules` (+ `/progress`), `micro_states`, `hermes_usage`, `hermes_sessions`, `daily_activity`, `smart_notebooks`, `error_notebook`, `pyq_reports` | Read scoped to linked `child_id` | **Parents must never see other families' children**; fake `daily_activity` seeds (`STU14-GAP-02`) and global `notebook_questions` leak (`STU14-GAP-01`) distort parent views until Wave 0 fixes land |

*Flutter & Web never query Firestore directly (`firestore.rules`: `allow read, write: if false;`).*

---

## H. Flutter Implementation Specification (No Code)

- **Persona & session guard:**
  - Keep `session.isStudent == false` + `Role.parent` as the parent boundary (`app_router.dart:125-146`); preserve parent sessions when a child logs out (`ChildDashboardController.logout` only clears `Role.child`).
  - When SuperAdmin mobile arrives in Phase 4 (`GAP-02`), extend `Session` to an explicit `AppRole { student, parent, superAdmin }` enum instead of relying on `!isStudent` (so a future admin session isn't treated as a parent!).
- **Shared child-context provider:**
  - Introduce a single `activeChildProvider` (persisted selected `childId` per parent, defaulting to first linked child) used by Dashboard, Results, Reports, Goals, Schedule, and Test Scheduling — eliminating single-child `getChild(parentId)` assumptions and `default_student_scope` ambiguity (`PAR00-GAP-04`).
- **Fix immediate navigation & paywall defects:**
  - Replace `AppRoutes.parentResultsPath(state.childId)` with `AppRoutes.parentResultsChildPath(state.childId!)` in `parent_dashboard_page.dart:534` (`PAR00-GAP-01`).
  - Gate `_DailySummaryCard` and weekly AI report calls behind `entitlementsProvider` (`GET /api/hermes/entitlements`): Free parents see a Premium lock card + `Upgrade to Premium` → `/parent/subscription` instead of calling `/api/hermes/summary/*` and printing raw `403` errors (`PAR00-GAP-02`).
  - Hide or disable `Homework & Codes` builder for parents (or make it a read-only submissions/codes viewer) since GAP-015 restricts creation to SuperAdmin (`PAR00-GAP-03`).
  - Use `context.push` (not `context.go`) for dashboard → detail navigation so Android Back returns to the dashboard (`PAR-17`).
- **Shared widgets (`REC-04`):** Reuse `AnalyticsReportViewer`, `SubscriptionPage`/`SubscriptionPlansPanel`, `ScheduleViewer`, and `DayDetailPage` with explicit `readOnly` / `role` flags rather than forking Parent copies.
- **Theme:** Replace `DesignTokens.primaryTeal`/`electricCyan` and `Colors.white*` leftovers with Light Lavender Luxury tokens (`GAP-07`, `PAR00-GAP-06`).

---

## I. Implementation Steps (Phase 3 Documentation & Build Sequence)

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Approve `PAR-00` persona boundary & module map | Approved Parent foundation | Phase 1 & 2 approved |
| 2 | Document `PAR-01` → `PAR-08` one module at a time (auth → dashboard → settings → child linking → academic → analytics → results → briefings), verifying source & updating `DOCUMENTATION_PROGRESS.md` after each | Verified Parent core modules | `PAR-00` approved |
| 3 | Document `PAR-09` → `PAR-16` (activity → study progress → AI insights → schedule → notifications → subscription → payment history → support) | Verified Parent planning & billing modules | Prior modules approved |
| 4 | Document `PAR-17` → `PAR-20` (navigation map, API mapping, implementation plan, testing & acceptance criteria) | Complete Phase 3 Parent documentation | `PAR-01`–`16` approved |
| 5 | **Build execution (after docs):** Land shared backend Wave 0 fixes (`STU-23`) that unblock Parent views (fake seeds, child `PUT`/`DELETE`, schedule crashes, payment fixes) | Stable Parent backend contracts | `STU-23` Wave 0 |
| 6 | **Build execution:** Fix `PAR00-GAP-01` (results route), `PAR00-GAP-02` (Premium briefing gate), `PAR00-GAP-03` (homework builder `403`), `key_id` & payment methods (`GAP-04`), active-child switcher, and Light Lavender theme (`GAP-07`) | Functional, verified Parent Flutter portal | Steps 2–5 |

---

## J. Testing & Acceptance Criteria (Overview Gate)

| Test case | Type | Pass criteria |
|---|---|---|
| Parent registers → verifies OTP → completes onboarding → lands on Dashboard | Positive E2E | Real `parents`, `preferences/settings`, `children`, `exam_selections` docs created; `micro_topics` seeded |
| Parent A requests `/api/parent/dashboard/{Child_of_B}`, `/reports/weekly/{Child_of_B}`, `/goals/{Child_of_B}`, `/api/analytics/student/{Child_of_B}`, `/api/schedule/student/{Child_of_B}` | **RBAC / BOLA** | `403 Forbidden` on every endpoint; zero data leaked |
| Parent passes `?parent_id={Other_Parent}` or path `{parent_id}` ≠ token UID | **Token authority** | `403 "You can only access your own account's data."` |
| Parent attempts Student-only actions (`/api/hermes/chat`, `/quiz/submit`, `/notebook`, `/api/ai-hub/rank/predict` for unlinked child) | **Role isolation** | `403`; no student state mutated |
| Free Parent opens Dashboard & Weekly Report & Daily Parent Briefings | **Premium gate** | Basic dashboard/weekly metrics render; Hermes AI briefing/weekly report show **Premium lock + Upgrade CTA** — no blind `403` calls or raw `e.toString()` errors (`PAR00-GAP-02`) |
| Parent upgrades via Razorpay test payment → child's Hermes cap & weekly report unlock | **Entitlement propagation** | `FeatureGatingService.get_entitlements(child_id)` returns `plan: "premium"`, `source: "parent"`; `S3` Hermes cap becomes `50` |
| Parent taps `View Results` on Dashboard | **Navigation regression (P1)** | Opens `/parent/results?child_id=<childId>` listing that child's real test results (`PAR00-GAP-01`) |
| Multi-child parent switches between Child A and Child B | **Multi-child isolation** | Every card, report, schedule & test list updates to the selected child; no stale cross-child cache |
| Parent taps `Homework & Codes` | **Scope honesty (GAP-015)** | Read-only child codes/submissions view (or hidden create button) — no `403` surprise on create (`PAR00-GAP-03`) |
| Phone `360×800` & tablet `1024×768`; Light Lavender theme | **UI/UX** | No dark `slate`/`electricCyan`/`Colors.white` leftovers; no overflow; ≥48 dp targets |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR00-GAP-01 (P1 — Flutter Parent Dashboard "View Results" misroutes `childId` as `analyticsId`):**
   - **Evidence:** `parent_dashboard_page.dart:534` calls `AppRoutes.parentResultsPath(state.childId)`, which builds `/parent/results?analyticsId=<childId>` (`routes.dart:143-144`). `app_router.dart:245-251` passes `childId: ''` and `analyticsId: <childId>` to `ParentResultsPage`.
   - **Impact:** Tapping View Results tries to load an analytics report whose ID is the child's user ID instead of listing the child's results. Fix: use `AppRoutes.parentResultsChildPath(state.childId!)`.
2. **PAR00-GAP-02 (P1 — Flutter Daily Briefing calls Premium endpoint blindly, lacks Upgrade CTA & TTS):**
   - **Evidence:** `parent_dashboard_controller.dart:283-293` calls `monitoring.getSummary(childId)` unconditionally (backend `hermes_router.py:388` enforces `hermes_daily_summary` Premium → `403` on Free); `_DailySummaryCard` (`parent_dashboard_page.dart:1486-1570`) always renders `Generate Today's Summary`, prints raw `e.toString()` on failure, has no Upgrade button, and has no voice readout (`flutter_tts` absent, `GAP-09`).
   - **Impact:** Free parents hit hidden `403`s and dead-end errors; Premium parents get no native voice briefing on mobile.
3. **PAR00-GAP-03 (P1 — Flutter offers Parent Homework Builder despite SuperAdmin-only creation policy):**
   - **Evidence:** `parent_dashboard_page.dart:50-51` routes to `/parent/homework-builder`; `marks_router.py:158-165` documents GAP-015 (assignment creation is SuperAdmin-only) and `require_assignment_creator` rejects parents with `403`.
   - **Impact:** Parents can open a builder that cannot succeed. Convert to read-only child codes/submissions or hide create controls.
4. **PAR00-GAP-04 (P2 — Single-child assumptions & default-first-child ambiguity):**
   - **Evidence:** `ParentSettingsController` / dashboard onboarding lookup rely on `getChild(parentId)`; `hermes_router.py:131-133` and `testing_auth.py:167-170` silently pick the first linked child when `child_id` is omitted.
   - **Impact:** Multi-child families can view or meter the wrong child (`STU17-GAP-08`).
5. **PAR00-GAP-05 (P2 — Web Parent Portal tab state not synced to URL & dark Tailwind classes remain):**
   - **Evidence:** `ParentPortal.tsx:846-905` calls `setActiveTab(...)` without `navigate(...)`; dark `bg-slate-900`/`text-white`/`bg-emerald-600` classes persist across tabs.
   - **Impact:** Browser refresh loses the active tab; visual inconsistency with Light Lavender Luxury (`GAP-07`).
6. **PAR00-GAP-06 (P2 — Flutter Parent screens retain neon/dark `DesignTokens` & `Colors.white*` styles):**
   - **Evidence:** `design_tokens.dart:24-27` (`primaryTeal`, `electricCyan` used at `parent_dashboard_page.dart:1505`); `parent_settings_page.dart:542, 603, 713` (`Colors.white`, `Colors.white12`, `Colors.white54`).
   - **Impact:** Incomplete Light Lavender Luxury migration in Parent portal.
7. **Shared backend blockers affecting Parent portal (documented in Phase 2, must land in Wave 0):**
   - `PUT`/`DELETE /api/onboarding/child/{id}` missing auth dependency → `500` (`STU-03`).
   - Fake `daily_activity`/`weekly_points`/error/notebook seeds shown to parents of new students (`STU14-GAP-02`) and P0 cross-student `notebook_questions` leak (`STU14-GAP-01`).
   - Schedule generation/regeneration event-loop blocking, silent deterministic fallback, partial-progress `500`, past-exam `500`, `PUT` mass assignment (`STU15-GAP-01`–`07`).
   - Payment `key_id` dropped in Flutter (`STU18-GAP-02`), missing status/history/cancel/reconcile (`GAP-04`), cancel docs mismatch (`STU18-GAP-04`).
   - Dead parent notification toggles & onboarding Push contradiction (`STU19-GAP-03`).

### Recommendations (Not Confirmed Bugs)
- Keep `/api/v1/parent/*` out of the initial Flutter Parent release (`REC-02`) until dual-auth (`GAP-01`) is resolved.
- Treat `ParentDashboardPage` as a **read-mostly monitoring hub**: child profile edits, exam changes, test scheduling, and schedule generation are the parent's primary write actions; daily study progress and quizzes belong to the student.
- Reuse the same `SubscriptionPage` and `AnalyticsReportViewer` across Student and Parent with explicit role/read-only flags (`REC-04`) to prevent contract drift.
