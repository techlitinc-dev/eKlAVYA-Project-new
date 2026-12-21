# Parent Module — Parent Dashboard (Child Overview, Attention Flags, Daily Briefing & Quick Actions)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Dashboard (`ParentDashboardPage` / Web `ParentPortal` Overview Tab) |
| **Persona** | Parent (linked-child read access + parent-initiated navigation to scheduling, results, briefings & billing) |
| **Module ID** | `PAR-02` |
| **Priority** | **P0** (`GET /api/parent/dashboard/{id}` **`500` crash on string `weak_topics`** `PAR02-GAP-01`; **streak/hours/last_active always zero** from unused `progress` collection `PAR02-GAP-02`; **wrong schedule status/upcoming tasks/exam countdown** `PAR02-GAP-03`; Flutter **View Results misroute** `PAR02-GAP-04`; **blind Premium briefing call** `PAR02-GAP-05`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-04` (child linking & `AddChildModalDialog`), `PAR-05` (academic profile/exam selection), `PAR-07` (test results), `PAR-08` (Weekly Report & Daily Parent Briefings), `PAR-11` (AI insights/attention flags), `PAR-12` (study schedule), `PAR-14` (subscription), `STU-14` (seed-data & notebook P0 backend fixes), `STU-15` (schedule fixes) |
| **Current implementation status** | **Backend:** `GET /api/parent/dashboard/{child_id}` + `GET /api/hermes/parent/overview` exist with ownership checks, but **crash (`500`) when `weak_topics` contains strings** (`PAR02-GAP-01`), **read top-level `progress` (never written by live services → 0 hrs / 0 streak)** (`PAR02-GAP-02`), **miscompute schedule drift, upcoming tasks & exam countdown** (`PAR02-GAP-03`), and **flag active non-Hermes students as `inactive_48h`** (`PAR02-GAP-07`) · **Web:** `ParentPortal.tsx` `overview` tab works (with `PAR00-GAP-05` URL/theme gaps) · **Flutter:** `ParentDashboardPage` has multi-child switcher, create/link/unlink modal, attention flags, daily summary & metric cards, but **View Results misroutes `childId` as `analyticsId`** (`PAR02-GAP-04`), **Daily Briefing calls Premium API blindly without Upgrade CTA/TTS** (`PAR02-GAP-05`), **Homework button opens SuperAdmin-only builder** (`PAR02-GAP-09`), and **dark `#0B1026`/`#0F172A`/neon tokens remain** (`PAR02-GAP-08`) |
| **Source files analysed** | `Backend/routers/{parent_dashboard_router,hermes_router,diagnostic_test_router,schedule_router}.py`, `Backend/services/{parent_dashboard_service,hermes_insights_service,analytics_report_builder,micro_topic_service}.py`, `Backend/models/{parent_models,hermes_models}.py`, `Frontend_Website/src/pages/ParentPortal.tsx` (overview tab), `Android_App/lib/features/parent/{presentation/pages/parent_dashboard_page.dart,presentation/controllers/parent_dashboard_controller.dart,presentation/providers/parent_providers.dart,data/datasources/{parent_remote_data_source,parent_monitoring_remote_data_source,onboarding_remote_data_source}.dart,data/repositories/{parent_repository_impl,onboarding_repository_impl}.dart,data/dto/parent_dtos.dart}`, `Android_App/lib/core/design_system/tokens/design_tokens.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Gives a parent a single, accurate at-a-glance view of their selected child's **exam countdown, study streak, hours studied, schedule adherence, recent diagnostic score, weak areas, upcoming tasks, Hermes attention flags, and daily AI briefing** — plus one-tap actions to schedule tests, view results, manage study plans, and upgrade.
- **Who uses it:** Authenticated parents (Free and Premium) with zero or more linked children.
- **Expected outcome:** Every number on the dashboard comes from real, owned child data; switching children updates every slice atomically; Free parents see honest Premium lock cards instead of hidden `403`s; and every CTA opens the correct child-scoped screen.

---

## C. Existing Application Analysis

### C.1 Backend Slice 1 — `GET /api/parent/dashboard/{child_id}` (`parent_dashboard_router.py:91-116`, `parent_dashboard_service.py:35-195`)
- **Auth & ownership:** `get_current_user` (verified JWT) → `_enforce_child_ownership(child_id, current_user)` (`lines 74-88`): allows the student themself (`token_uid == child_id`) or the parent whose UID matches `children/{child_id}.parent_id`; `404` if child missing, `403` otherwise.
- **Data aggregation (`get_child_dashboard`):**
  1. Reads `children/{child_id}` → `child_name`.
  2. Streams `schedules.where("student_id", "==", child_id)` and takes the **first** doc with `status == "active"` (`lines 58-67` — **no newest-first sort**).
  3. Reads latest `analytics_reports.where("student_id", "==", child_id)` sorted by `created_at` desc (fallback `analytics` collection) (`lines 72-95`).
  4. **Confirmed P1 (`PAR02-GAP-02`):** Reads top-level **`progress.where("student_id", "==", child_id)`** sorted by `date` desc, limit 7 (`lines 100-108`) to compute `_calculate_streak`, `_calculate_hours_today`, `_calculate_hours_week`, and `last_active` (`lines 167-172`).
     - **No live service writes to top-level `progress`!** Schedule progress is stored in **`schedules/{schedule_id}/progress/{day_number}`** (`progress_tracker.py:134-140`), and daily question activity in **`daily_activity/{student_id}_{date}`** (`rfc_notebook_assignment_service.py:135-145`). Only test fixtures (`test_phase6_exam_prep.py:277`) and legacy `student_dashboard_service.py` touch top-level `progress`.
     - **Impact:** `current_streak = 0`, `hours_studied_today = 0.0`, `hours_studied_week = 0.0`, and `last_active = datetime.utcnow()` on every real parent dashboard.
  5. **Schedule status & exam countdown (`lines 115-132`):**
     - Defaults `days_until_exam = 0`, `schedule_status = "on_track"`, `overall_progress = 0.0` when no active schedule exists — **ignoring `exam_selections/{child_id}.exam_date`** (`PAR02-GAP-03`).
     - When active schedule exists: `expected_progress = (1 - (days_until_exam / schedule_data.get("total_days", 1))) * 100`.
     - **Bug (`PAR02-GAP-03`):** `total_days` is capped at **14** (`PLAN_WINDOW_DAYS = 14`, `STU-15`), while `days_until_exam` can be 100+. For `days_until_exam=100, total_days=14`, `expected_progress = -614%`, so `overall_progress (0%) > -614% + 10` → **`schedule_status = "ahead"`** on a 0%-complete plan!
  6. **Confirmed P1 crash (`PAR02-GAP-01`):** `weak_topics = analytics_data.get("weak_topics", [])[:3]` → `topic.get("subject", "Unknown")` (`lines 137-143`).
     - `analytics_report_builder.py:380-412` builds `weak_topics = [t[0] for t in sorted_topics if t[1].accuracy < 50][-3:]` — **a list of strings** (also `analytics_models.py:372` example: `["Thermodynamics", "Modern Physics", "Waves"]`).
     - Calling `.get()` on a `str` raises **`AttributeError`** → router `except Exception` → **`500 "Failed to get dashboard"`** whenever a child has string weak topics!
  7. **Upcoming tasks (`lines 145-160`):** Iterates **`schedule_data["days"][:5]`** (the *first* 5 days of the plan, not the *next* 5 days from today) and filters `day_date >= today`. From day 6 onward, `upcoming_tasks` is **always empty** (`PAR02-GAP-03`).
  8. **Recent test score (`line 165`):** Reads top-level `analytics_data.get("percentage")`, missing reports that nest it under `overview.percentage` (which `schedule_service.py:153-162` explicitly normalizes elsewhere).

### C.2 Backend Slice 2 — `GET /api/hermes/parent/overview?child_id=` (`hermes_router.py:488-500`, `hermes_insights_service.py:78-94, 231-253`)
- **Auth:** Parent-only (`_require_parent_role`) + linked-child ownership via `resolve_child_access`. **Free** (not Premium-gated).
- **Response (`ParentOverview`):**
  - `active_days`, `chat_turns`, `quiz_attempts` over the last 7 days from `hermes_usage/{child_id}_{YYYY-MM-DD}`.
  - `completion_pct`, `counts` (`UNTOUCHED`/`LEARNING`/`MASTERED`), `locked_topics` from `MicroTopicService.get_progress` (N+1 reads, `STU16-GAP-08`).
  - `streak_days`, `xp`, `badges` from `HermesGamificationService`, `plan` from `FeatureGatingService`.
  - `attention_flags` from `build_attention_flags`:
    - `inactive_48h`: no `chat_turns` and no `quiz_attempts` today **and** yesterday.
    - `streak_at_risk`: `streak_days >= 3` and no `chat_turns`/`quiz_attempts` today.
    - `concept_wall_active`: `locked_topics` non-empty.
  - **Confirmed P2 (`PAR02-GAP-07`):** Both `inactive_48h` and `streak_at_risk` **ignore PYQ practice, CBT tests, Daily Dose, and schedule progress** — a student who solved 40 PYQs and took a mock test today without opening Hermes is flagged *"Inactive for 48+ Hours"*, and Flutter renders `streak_at_risk` as *"Today's Daily Dose is not complete yet"* (`parent_dashboard_page.dart:1422-1427`) even though Daily Dose was never checked.

### C.3 Backend Slice 3 — `GET /api/hermes/summary/{child_id}` (Premium — `PAR-08`)
- **Premium-gated** (`gating.require(resolved_child_id, "hermes_daily_summary")`, `hermes_router.py:388`).
- **Side-effect on GET:** If no summary exists for `date` (default `today_ist()`), it **calls `service.generate(...)` (a live Gemini call)** before returning (`lines 390-397`).
- **Flutter issue (`PAR02-GAP-05`):** `ParentDashboardController._loadMonitoring` (`parent_dashboard_controller.dart:283-293`) calls `monitoring.getSummary(childId)` **unconditionally** on every dashboard load — causing a `403` for every Free parent (silently swallowed) and **triggering a Gemini generation on a GET request** for Premium parents merely opening the dashboard.

### C.4 Existing Flutter Implementation (`Android_App/lib/features/parent/`)
- **Controller (`parent_dashboard_controller.dart`):**
  - `parentDashboardControllerProvider` is a **non-autoDispose `StateNotifierProvider`** (`lines 452-465`), so in-memory `_cachedDashboard` / `_cachedOnboardingComplete` survive in-app navigation but **not** process death.
  - `loadDashboard([String? targetChildId])` (`lines 156-270`) runs **sequentially**:
    1. `GET /api/parent/children` (`_parentRepo.getChildren(parentId)`).
    2. Resolves `resolvedChildId` from `targetChildId ?? state.activeChildId` if present in `children`, else `children.first`; falls back to `_onboardingRepo.getChild(parentId)` only if the list is empty.
    3. `GET /api/onboarding/status`.
    4. `GET /api/parent/dashboard/{resolvedChildId}`.
    5. `_loadMonitoring(resolvedChildId)` → `GET /api/hermes/parent/overview` + unconditional `GET /api/hermes/summary/{childId}`.
  - **Latency note:** Steps 1 → 3 → 4 → 5 are awaited sequentially rather than parallelized where independent.
  - `selectChild(childId)` (`lines 327-329`) reloads the dashboard for the chosen child — **but `activeChildId` is not shared/persisted** to `ParentResultsPage`, `WeeklyReportPage`, `GoalsPage`, `ScheduleTestPage`, or `ParentSettingsPage` (`PAR02-GAP-08`).
  - `createStudentAccount` / `verifyStudentLinkOtp` auto-select the new/linked child; `unlinkChild` reloads and falls back to `children.first` (`lines 399-418`).
- **UI (`parent_dashboard_page.dart`, 1,570 lines):**
  - App bar: `Homework & Codes` (`context.push('/parent/homework-builder')` — **SuperAdmin-only backend, `403` for parents, `PAR02-GAP-09`**), `Subscription` (`push`), `Refresh`, `Settings` (`context.go`).
  - Offline banner (`isOffline`) + `ErrorState` banner (`state.error`) — note both can render simultaneously when offline with no cache (`_handleOffline` sets `isOffline: true` AND `error: 'No internet connection.'`, lines 440-447).
  - `_buildChildSwitcher` (`lines 654-829`): `Linked Students (N)`, `Unlink` button, `Add Child` button, horizontal child chips (`Class X • Exam`).
  - `_AttentionFlagCard` (`lines 1407-1484`) for each flag.
  - `_DailySummaryCard` (`lines 1486-1570`): shows summary text or *"No summary generated today yet."*, raw `summaryError`, and an always-enabled `Generate Today's Summary` button (**no Premium lock, no Upgrade CTA, no TTS Listen button — `PAR02-GAP-05`**).
  - Header/schedule status card, metric tiles (`Studied Today`, `This Week`), `Recent Diagnostic Score`, `Weak Areas`, `Upcoming Tasks`, and CTA row (`Schedule Test`, **`View Results` — misrouted `PAR02-GAP-04`**, `Weekly Report`, `Goals`).
  - **`AddChildModalDialog` (`lines 890-1402`):**
    - Option A (Create): name, grade (`9..13`), target exam (`'JEE'`, `'NEET'`, `'CET'`, `'Foundation'`), email, password.
      - **Exam mismatch (`PAR02-GAP-06`):** Sends `target_exam: 'CET'`/`'Foundation'`/`'JEE'` to `children.target_exam`, but `MicroTopicService.get_exam_scope` (`micro_topic_service.py:182-190`) reads **`exam_selections/{child_id}`** (defaulting to `["JEE_MAIN"]` when absent). Unless the parent completes `OnboardingExamSelectPage`, a "NEET" or "CET" child is still scoped to JEE Main in Hermes!
      - Password client check only enforces `length >= 8` (`line 940`), while `StudentAccountCreateRequest` requires letters + numbers and `max_length=50` (`child_models.py:627, 651+`) → server `422` on weak-but-8-char passwords.
    - Option B (Link): registered student email → `request-otp` → 6-digit OTP → `verify-otp` (no numeric-only check on OTP, no resend cooldown).
    - Heavy dark-theme hardcoding: `Color(0xFF0B1026)`, `Color(0xFF0F172A)`, `Color(0xFF6C5CE7)`, `Colors.white`, `Colors.white70`, `Colors.white60` (`PAR02-GAP-08`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Child Switcher | List linked children & switch active child | Tap child chip in `Linked Students` | All dashboard slices reload for selected child; selection shared across portal | Partially implemented | `GET /api/parent/children`, `GET /api/parent/dashboard/{id}` | Parent (own children) | Selection not shared/persisted across Results/Reports/Schedule/Settings (`PAR02-GAP-08`); sequential reload |
| Add / Link / Unlink Child | Create new student account (Option A) or link via email OTP (Option B); unlink | Tap `Add Child` / `Unlink` → confirm | Child linked/unlinked without deleting student data; dashboard updates | Partially implemented | `/api/parent/children/create`, `/link/request-otp`, `/link/verify-otp`, `/children/{id}/unlink` | Parent self | Exam choice not synced to `exam_selections`; weak client password/OTP validation; dark dialog (`PAR02-GAP-06/08`) |
| Core Progress & Hours | Streak, hours studied today & this week, last active | View metric tiles | Real study time & streak from schedule progress & daily activity | **Broken (P1)** | `GET /api/parent/dashboard/{child_id}` | Linked parent | Reads unused top-level `progress` collection → always `0.0 hrs` / `0` (`PAR02-GAP-02`) |
| Schedule Status & Exam Countdown | `On Track` / `Ahead` / `Behind` pill, days until exam, overall % | View header card | Accurate drift vs. plan & real `exam_selections` countdown | **Broken (P1)** | `GET /api/parent/dashboard/{child_id}` | Linked parent | 14-day `total_days` vs. exam horizon marks 0% "ahead"; no-schedule ignores `exam_selections` (`PAR02-GAP-03`) |
| Recent Diagnostic Score & Weak Areas | Latest test % + top 3 weak topics with accuracy | View cards → tap to full results | Real latest score & weak topics without crashing | **Broken (P1 crash)** | `GET /api/parent/dashboard/{child_id}` | Linked parent | `500` on string `weak_topics` (`PAR02-GAP-01`); nested `overview.percentage` missed |
| Upcoming Tasks | Next scheduled study topics & durations | View card → tap day | Next 5 upcoming days from today | **Broken (P1)** | `GET /api/parent/dashboard/{child_id}` | Linked parent | Slices `days[:5]` — empty after plan day 5 (`PAR02-GAP-03`) |
| Attention Flags | Concept Wall, inactivity, streak-at-risk cards | View banner → tap to act | Accurate flags across all study activity (Hermes + PYQ + CBT) | Partially implemented (P2) | `GET /api/hermes/parent/overview` | Parent-only | Counts only Hermes chat/quiz → false `inactive_48h` (`PAR02-GAP-07`); cards have no action CTA |
| Daily Parent Briefing (Preview) | Read/generate today's bilingual Hermes summary | Tap `Generate Today's Summary` | Premium: generate/read + Listen (TTS); Free: lock + Upgrade CTA | **Broken for Free / incomplete (P1)** | `GET/POST /api/hermes/summary/{child_id}` (**Premium**) | Parent (linked child) + Premium | Blind `403` on load; raw error text; no Upgrade CTA; GET triggers Gemini; no TTS (`PAR02-GAP-05`, `GAP-09`) |
| Quick Actions | Schedule Test, View Results, Weekly Report, Goals, Homework, Subscription, Settings | Tap CTA | Opens correct child-scoped route with working Back | Partially implemented (P1) | Navigation to feature routes | Parent | View Results passes `childId` as `analyticsId` (`PAR02-GAP-04`); Homework opens `403` builder (`PAR02-GAP-09`); `context.go` wipes back stack |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentDashboardPage` (`/parent/dashboard`)
1. **Screen name & purpose:** `ParentDashboardPage` — parent's home monitoring dashboard for the active linked child.
2. **Entry point:** Post-login (after onboarding-status check, `PAR-01`), `/welcome` redirect for authenticated parents, or bottom-nav/sidebar `Dashboard`.
3. **Navigation destinations (corrected):**
   - `Add Child` → `AddChildModalDialog` (Option A create / Option B OTP link).
   - `Child Profile` → `/parent/child-profile`.
   - `Schedule Test` → `/parent/schedule-test?child_id={activeChildId}` (`context.push`).
   - `View Results` → **`/parent/results?child_id={activeChildId}`** (`AppRoutes.parentResultsChildPath`, fix `PAR02-GAP-04`).
   - `Weekly Report` → `/parent/reports?child_id={activeChildId}` (`Weekly Report & Daily Parent Briefings`).
   - `Goals` → `/parent/goals?child_id={activeChildId}`.
   - `Study Schedule` → `/parent/schedule/{activeChildId}` (or `/parent/schedule/generate/{activeChildId}` if none).
   - `Upgrade` → `/parent/subscription`.
   - `Settings` → `/parent/settings` (`context.push`, preserving Back).
   - `Homework & Codes` → read-only child codes/submissions view (hide SuperAdmin-only builder, fix `PAR02-GAP-09`).
4. **UI layout (Light Lavender Luxury):**
   - **App bar:** `Parent Dashboard` + actions (`Child switching` on tablet, `Subscription`, `Refresh`, `Settings`).
   - **Child switcher bar:** Frosted white glass (`blur(16px)`), horizontal child chips (`Avatar`, `Name`, `Class X • Exam`), `Add Child` outlined button, `Unlink` in overflow menu (destructive confirmation).
   - **Attention flags:** Dismissible/actionable cards (`Concept Wall Active` → view topic; `Streak at Risk` → view today's plan; `Inactive` → view activity).
   - **Hero row (2-col on tablet):** Child greeting + `Days until Exam` countdown + `Schedule Status` pill (`On Track` / `Ahead` / `Behind`) + overall progress bar; `Recent Diagnostic Score` card.
   - **Metric tiles (3-col):** `Current Streak` (days), `Studied Today` (hrs), `This Week` (hrs) — from real progress/activity sources.
   - **Two-column body (tablet) / stacked (phone):**
     - Left: `Weak Areas` (top 3 topics + accuracy pill + `Practice / View Analysis` link) and `Upcoming Tasks` (next 5 days from today).
     - Right: `Weekly Report & Daily Parent Briefings` preview card (Premium lock + `Upgrade to Premium` for Free; summary text + `Generate Fresh` + `Listen` TTS for Premium) and quick-action grid.
5. **Buttons & actions:**
   - Refresh icon + pull-to-refresh → parallel reload of children, dashboard, and overview.
   - Child chip tap → switch active child (persist selection to shared `activeChildProvider`).
   - Briefing `Listen` (Premium, `flutter_tts` if approved) / `Stop`.
6. **Forms & validation:** None on dashboard itself (modal validation in §E.2).
7. **Loading state:**
   - Initial load: per-card `SkeletonLoader`s (never block the whole page on monitoring/briefing slices).
   - Child switch: show subtle linear progress at top while keeping previous child's data dimmed or skeleton cards; guard against out-of-order responses when switching quickly.
8. **Empty state:**
   - **No linked child:** Illustration + *"No Child Profile Linked — add your child's academic profile or link an existing student account to begin tracking."* + `Add / Link Child Profile` CTA.
   - **No tests yet:** *"No diagnostic tests taken yet. Schedule your child's first diagnostic test."* + `Schedule Test` button.
   - **No active schedule:** *"No active study plan. Generate one from your child's latest test analysis."* + `Generate Study Plan` button.
   - **No weak areas / upcoming tasks:** Honest empty cards (already present).
9. **Error state:**
   - Dashboard `500`/`403` → `ErrorState('Could not load dashboard', message, onRetry)`; never show stale data from a *different* child when switching (`_handleOffline` must match `childId`!).
   - Offline with matching cached child → amber *"You're offline — showing last loaded data"* banner (without duplicate `ErrorState` banner).
   - Monitoring/briefing failure → isolated card error; never block core metrics.
10. **Success state:** All metrics match Firestore; switching children updates every card consistently; Premium briefing generates on explicit tap and plays via TTS.
11. **Responsive behaviour:**
    - Phone (`<600 dp`): single scroll column; metric tiles 2-col grid; horizontal child chips.
    - Tablet (`≥900 dp`): 2-column hero + 2-column body; optional `NavigationRail`.
12. **Accessibility requirements:**
    - Selected child chip exposes `Semantics(selected: true, label: 'Viewing {name}, Class {grade}')`.
    - Status pills include text (`Ahead`/`Behind`), not color alone; ≥48 dp CTA heights; `RefreshIndicator` + refresh button.
13. **API calls triggered:**
    - `GET /api/parent/children`
    - `GET /api/parent/dashboard/{child_id}`
    - `GET /api/onboarding/status`
    - `GET /api/hermes/parent/overview?child_id={child_id}`
    - `GET /api/hermes/entitlements?child_id={child_id}` (check before any summary call)
    - `GET /api/hermes/summary/{child_id}` (**only when `hermes_daily_summary == true`**)
14. **Permissions:** Verified Parent JWT; backend `_enforce_child_ownership` rejects unlinked children with `403`.

### E.2 `AddChildModalDialog` (Dashboard Modal — Cross-ref `PAR-04`)
1. **Screen name & purpose:** Modal with `Create Account` (Option A) and `Link Existing` (Option B) tabs.
2. **UI layout:** Segmented tab control, form fields, inline error/success banners, gradient submit buttons — **re-themed to Light Lavender** (remove `#0B1026`/`#0F172A`/`Colors.white`).
3. **Validation rules (fix `PAR02-GAP-06`):**
   - Name `2..100` chars; valid email; grade `9..13`.
   - Target exam mapped to canonical codes (`JEE_MAIN`/`JEE_COMBO`, `NEET`, `MHT_CET`) and **synced to `exam_selections`** (or prompt exam wizard immediately after creation).
   - Password `8..50` chars **with at least one letter and one number** (matching `StudentAccountCreateRequest`).
   - Link OTP: exactly 6 **digits** (`^\d{6}$`), 60s resend cooldown.
4. **API calls:** `POST /api/parent/children/create`, `POST /api/parent/children/link/request-otp`, `POST /api/parent/children/link/verify-otp`.

### E.3 Parent Dashboard Data & Navigation Flow

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/dashboard)
    participant C as ParentDashboardController
    participant API as FastAPI
    participant SVC as ParentDashboardService / HermesInsightsService
    participant FS as Firestore

    P->>C: loadDashboard()
    C->>API: GET /api/parent/children (Parent JWT)
    API->>FS: children.where("parent_id", "==", uid)
    API-->>C: Linked children[] -> resolve activeChildId (shared provider)
    par Parallel slices (fix sequential await)
        C->>API: GET /api/parent/dashboard/{childId}
        API->>API: _enforce_child_ownership(childId, parent)
        Note over SVC: [FIX PAR02-GAP-01/02/03] Handle string|dict weak_topics;<br/>read schedules/{id}/progress + daily_activity;<br/>use exam_selections.exam_date & next 5 days from today
        SVC->>FS: children/{id}, schedules, analytics_reports, exam_selections, progress
        API-->>C: ChildDashboard (real streak, hours, status, tasks)
    and
        C->>API: GET /api/hermes/parent/overview?child_id={childId}
        Note over SVC: [FIX PAR02-GAP-07] Include PYQ/CBT/Daily Dose inactivity
        API-->>C: ParentOverview (attention_flags, locked_topics, plan)
    and
        C->>API: GET /api/hermes/entitlements?child_id={childId}
        API-->>C: { hermes_daily_summary: bool, plan, source }
    end
    alt hermes_daily_summary == true (Premium)
        C->>API: GET /api/hermes/summary/{childId}?audience=parent
        API-->>C: Cached summary (avoid Gemini side-effect on GET [PAR02-GAP-05])
    else Free plan
        C-->>P: Render Premium lock card + "Upgrade to Premium" -> /parent/subscription
    end
    P->>C: Tap "View Results"
    C-->>P: push /parent/results?child_id={childId} [FIX PAR02-GAP-04]
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/parent/children` | **Parent JWT** | — | `200` → `List[ChildProfileResponse]` | `401`, `403` (Student token), `500` | Child switcher | Fallback to `/api/onboarding/child`; show retry |
| `GET` | `/api/parent/dashboard/{child_id}` | **Parent (linked)** or Student self | Path: `child_id` | `200` → `ChildDashboard` (see JSON below) | `401`, **`403` (unlinked)**, `404` (child missing), **`500` (currently on string `weak_topics`)** | Metric cards, weak areas, tasks | `ErrorState` + Retry; never show another child's cache |
| `GET` | `/api/hermes/parent/overview` | **Parent-only JWT** | Query: `child_id` (defaults to first child if omitted — pass explicitly!) | `200` → `ParentOverview { child_id, window_days, active_days, chat_turns, quiz_attempts, completion_pct, counts, locked_topics, streak_days, xp, badges, attention_flags, plan }` | `401`, `403` (Student or unlinked), `400` (no children) | Attention flags, plan badge | Non-blocking; hide flags on error |
| `GET` | `/api/hermes/entitlements` | Parent (linked) / Student self | Query: `child_id` | `200` → `{ hermes_daily_summary, hermes_weekly_report, ..., plan, plan_id, source }` | `401`, `403`, `404` | Briefing lock gate | Fail closed to Free in UI |
| `GET` | `/api/hermes/summary/{child_id}` | Parent (linked) / Student self + **Premium** | Query: `date?`, `audience=student\|parent` | `200` → `SummaryResponse` (**auto-generates via Gemini if missing!**) | `401`, **`403` (Free)**, `404`, `503` (AI unavailable) | `_DailySummaryCard` | **Gate by entitlement first**; on `403` show Upgrade card, never raw error |
| `POST` | `/api/hermes/summary/generate/{child_id}` | Parent (linked) / Student self + **Premium** | Path: `child_id`; optional `{ date? }` or `?date=` | `200` → `SummaryResponse` (idempotent per child+date) | `401`, `403` (Free), `503` | `Generate Today's Summary` | Show error + Retry; `403` → Upgrade CTA |
| `GET` | `/api/onboarding/status` | JWT | Query: `parent_id` (must match token) | `200` → `OnboardingStatusResponse { onboarding_complete, ... }` | `401`, `403`, `500` | Onboarding banner/gate | Non-blocking |
| `POST` | `/api/parent/children/create` | **Parent JWT** | `StudentAccountCreateRequest { name, grade (9..13), target_exam, email, password (8..50, letter+number), age?, current_level? }` | `201` → `ChildProfileResponse` | `400`, `401`, `403`, `422` | `AddChildModalDialog` | Inline error; sync `exam_selections` after create |
| `POST` | `/api/parent/children/link/request-otp` | **Parent JWT** | `{ student_email* }` | `200` → `{ message, ... }` | `400` (already linked / ineligible), `401`, `403` | Option B Step 1 | Inline error |
| `POST` | `/api/parent/children/link/verify-otp` | **Parent JWT** | `{ student_email*, otp* (6 digits) }` | `200` → `{ child_id, message, ... }` | `400` (invalid/expired OTP), `401`, `403` | Option B Step 2 | Inline error + resend |
| `POST` | `/api/parent/children/{child_id}/unlink` | **Parent JWT** (owner) | Path: `child_id` | `200` → `{ message, ... }` | `401`, `403`, `404` | `Unlink` confirmation | Snackbar error; keep child in list |

### Actual JSON Schemas

**`GET /api/parent/dashboard/{child_id}` → `ChildDashboard` (`parent_models.py` + `parent_dashboard_service.py:174-187`):**
```json
{
  "child_id": "child_123",
  "child_name": "Aarav Sharma",
  "overall_progress": 35.5,
  "current_streak": 0,
  "hours_studied_today": 0.0,
  "hours_studied_week": 0.0,
  "schedule_status": "ahead",
  "days_until_exam": 100,
  "weak_areas": [
    {"subject": "Physics", "topic": "Rotational Motion", "accuracy": "35%"}
  ],
  "upcoming_tasks": [
    {"date": "2026-12-15", "topic": "Physics - Thermodynamics", "duration": "2.0 hours"}
  ],
  "recent_test_score": 68.5,
  "last_active": "2026-12-15T12:00:00"
}
```
*(Values shown reflect the current bugs: `current_streak: 0` / `hours_*: 0.0` from the unused `progress` collection, and `schedule_status: "ahead"` at `35.5%` because `days_until_exam=100 > total_days=14` — both fixed in `PAR02-GAP-02/03`. Note also that `weak_areas` crashes with `500` whenever `analytics_reports.weak_topics` holds strings.)*

**`GET /api/hermes/parent/overview` → `200 OK` (`hermes_models.py:238-251`):**
```json
{
  "child_id": "child_123",
  "window_days": 7,
  "active_days": 4,
  "chat_turns": 12,
  "quiz_attempts": 3,
  "completion_pct": 18.5,
  "counts": {"UNTOUCHED": 180, "LEARNING": 22, "MASTERED": 41},
  "locked_topics": ["Gauss Law"],
  "streak_days": 5,
  "xp": 420,
  "badges": ["first_quiz_pass", "streak_3"],
  "attention_flags": ["concept_wall_active"],
  "plan": "free"
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client access; all reads go through FastAPI Admin SDK.
- **Collections read by the dashboard:**

| Collection | Fields read | Used for | Ownership / issue |
|---|---|---|---|
| `children` | `name`, `grade`, `target_exam`, `parent_id`, `child_id` | Child switcher, ownership check, child name | `parent_id == caller parent_id` required (`_enforce_child_ownership`) |
| `schedules` | `student_id`, `status`, `completion_percentage`, `exam_date`, `total_days`, `days[]` | Overall progress, schedule status, exam countdown, upcoming tasks | First `active` doc picked without newest-first sort (`PAR02-GAP-03`) |
| `schedules/{schedule_id}/progress` | `day_number`, `status`, `total_time_spent`, `update_date` | **Actual** daily schedule progress | **Not read by `get_child_dashboard`** — root cause of `PAR02-GAP-02` |
| `daily_activity` | `student_id`, `date`, `solved_count`, `weekly_points` | **Actual** daily study activity / heatmap | **Not read by `get_child_dashboard`**; also polluted by fake seeds (`STU14-GAP-02`) until Wave 0 |
| `analytics_reports` (fallback `analytics`) | `student_id`, `created_at`, `percentage` / `overview.percentage`, `weak_topics[]`, `topic_analysis[]` | Recent test score & weak areas | `weak_topics` is `List[str]` in `analytics_report_builder` → crashes `.get()` (`PAR02-GAP-01`); nested `overview.percentage` missed |
| `progress` (top-level, legacy) | `student_id`, `date`, `timestamp`, hours fields | Currently queried for streak/hours/last_active | **Unused by live writers** — always empty (`PAR02-GAP-02`) |
| `exam_selections` | `exam_types[]`/`exam_type`, `exam_date` | Real exam target & countdown | **Ignored by `get_child_dashboard`**; required for accurate countdown & Hermes scope |
| `hermes_usage` | `chat_turns`, `quiz_attempts` | 7-day active days, `inactive_48h`, `streak_at_risk` | Counts Hermes only — misses PYQ/CBT activity (`PAR02-GAP-07`) |
| `micro_states/{child_id}/topics`, `micro_topics`, `hermes_gamification` | `state`, `wall_locked`, `xp`, `streak_days`, `badges` | Mastery %, locked topics, XP/streak | N+1 reads in `get_progress` (`STU16-GAP-08`) |
| `hermes_daily_summaries` (via `HermesSummaryService`) | `child_id`, `date`, `audience`, `text`, `language`, `recommended_parent_action` | Daily Parent Briefing | Premium-gated; GET auto-generates when missing (`PAR02-GAP-05`) |
| `subscriptions`, `plan_overrides` | `plan_id`, `status`, `end_date` | Resolved `plan` & feature entitlements | Student's own sub OR parent's active sub (`STU-18`) |

- **Local cache (Flutter):** `ParentDashboardController._cachedDashboard` holds only the **last loaded child** in memory (non-autoDispose provider). If the parent switches from Child A (cached) to Child B while offline, `_handleOffline(childId: B)` renders **Child A's `_cachedDashboard` data** (`parent_dashboard_controller.dart:421-439` sets `childId: d.childId`) while the switcher still highlights B! Fix: key the cache by `childId` (`Map<String, ChildDashboard>`) and persist timestamped snapshots to disk if offline support across restarts is required (`PAR02-GAP-08`).

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR02-GAP-01`–`03`, `PAR02-GAP-07`):**
  1. **Fix `weak_areas` crash:** Handle both `str` and `dict` items in `analytics_data["weak_topics"]` (look up subject/accuracy from `topic_analysis` by topic name when given a string).
  2. **Fix hours, streak & last_active:** Aggregate from `schedules/{schedule_id}/progress` (`total_time_spent`, `update_date`) and/or `daily_activity` (`solved_count`, `date`), not top-level `progress`.
  3. **Fix schedule status, countdown & tasks:**
     - Read `exam_selections/{child_id}.exam_date` as fallback (or primary) for `days_until_exam` even when no schedule exists.
     - Compute drift using elapsed days within the **14-day rolling plan** (`days_since_start` vs completed days, matching `ProgressTracker.calculate_schedule_drift`), not `days_until_exam / total_days`.
     - Sort active schedules newest-first; compute `upcoming_tasks` from **today forward** (skip `days[:5]` head-slicing).
     - Normalize `recent_test_score` from `percentage` or `overview.percentage`.
  4. **Fix attention flags:** Include `daily_activity` / `pyq_user_attempts` / CBT submissions when computing `inactive_48h` and `streak_at_risk`, or relabel flags explicitly as *"No Hermes mentor activity"*.
  5. **Avoid Gemini side-effects on GET:** Make `GET /api/hermes/summary/{child_id}` return `404` when not yet generated (let `POST /summary/generate/{child_id}` perform generation), or add `?auto_generate=false` default.
- **Flutter controller & state (`PAR02-GAP-05`, `PAR02-GAP-08`):**
  - Create a shared, persisted **`activeChildProvider`** (selected `childId` per parent) consumed by Dashboard, Results, Reports, Goals, Schedule, and Test Scheduling.
  - Parallelize independent fetches (`children` → then `Future.wait([dashboard, overview, entitlements])`) and guard against stale responses when switching children rapidly (check `state.activeChildId == requestedChildId` before applying).
  - **Gate briefings by entitlement:** Only call `getSummary` when `entitlements.hermes_daily_summary == true`; otherwise set `isBriefingLocked = true` and render `PremiumLockCard` → `/parent/subscription`.
  - Handle `403` on `generateDailySummary` by showing the Upgrade card instead of `e.toString()`.
  - Key offline cache by `childId` (`Map<String, ChildDashboard>`) and suppress the duplicate `ErrorState` banner when `isOffline == true`.
- **Flutter UI fixes (`PAR02-GAP-04`, `PAR02-GAP-08`, `PAR02-GAP-09`):**
  - Change `parent_dashboard_page.dart:534` to `context.push(AppRoutes.parentResultsChildPath(state.childId!))`.
  - Use `context.push` for `Settings`, `Schedule Test`, `Weekly Report`, and `Goals` so Android Back returns to the dashboard.
  - Replace the `Homework & Codes` builder link with a read-only `ChildHomeworkCodesPage` (view join codes & submission status) or hide it until Parent homework creation is approved.
  - Add `Listen` / `Stop` TTS button on `_DailySummaryCard` (if `flutter_tts` is approved and added to `pubspec.yaml`, matching web `speechSynthesis` — `GAP-09`).
  - Port `AddChildModalDialog`, child switcher, and metric cards to Light Lavender Luxury tokens (remove `#0B1026`, `#0F172A`, `0xFF6C5CE7`, `Colors.white*`, `electricCyan`, `primaryTeal`); tighten password (`8..50`, letter+number) and numeric OTP validation, and sync selected exam to `exam_selections` after child creation.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P1):** Fix `get_child_dashboard` string/dict `weak_topics` crash; read real hours/streak/last_active from schedule `progress` + `daily_activity`; use `exam_selections.exam_date`; fix rolling-window drift & next-5-days tasks; normalize nested `overview.percentage` | `GET /api/parent/dashboard/{id}` returns `200` with accurate, non-zero real metrics (`PAR02-GAP-01/02/03`) | `PAR-01`, `STU-23` Wave 0 |
| 2 | **Backend (P2):** Include non-Hermes study activity in `build_attention_flags`; prevent Gemini generation side-effect on plain `GET /summary/{id}` | Accurate attention flags & side-effect-free reads (`PAR02-GAP-05/07`) | Step 1 |
| 3 | **Flutter:** Add shared persisted `activeChildProvider`; parallelize dashboard slices; guard against out-of-order child switches; key offline cache by `childId` | Consistent multi-child state across portal (`PAR02-GAP-08`) | `PAR-01` |
| 4 | **Flutter:** Fix `View Results` route (`parentResultsChildPath`), switch detail CTAs to `context.push`, and replace Parent Homework Builder entry with read-only codes/submissions view | Working Back navigation & correct child results (`PAR02-GAP-04/09`) | Step 3 |
| 5 | **Flutter:** Gate `_DailySummaryCard` behind `hermes_daily_summary` entitlement (Premium lock + Upgrade CTA for Free); add `Listen` TTS if approved | No blind `403`s; clear upgrade path; voice parity (`PAR02-GAP-05`, `GAP-09`) | Step 3, `PAR-14` |
| 6 | **Flutter:** Fix `AddChildModalDialog` password/OTP validation, sync created child's exam to `exam_selections` (or route directly to exam wizard), and re-theme switcher/modal/cards to Light Lavender Luxury | Valid child creation with correct exam scope; zero dark-theme leftovers (`PAR02-GAP-06/08`) | `PAR-04`, Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Child with analytics report containing `weak_topics: ["Rotational Motion", "Thermodynamics"]` | **Crash regression (P1)** | `GET /api/parent/dashboard/{id}` returns `200` with populated `weak_areas` — **no `500`** (`PAR02-GAP-01`) |
| Child logs 2.5h study progress today + 8h this week via schedule progress | **Data accuracy (P1)** | Dashboard shows `2.5 hrs` today, `8.0 hrs` this week, and accurate `current_streak` (`PAR02-GAP-02`) |
| Child has exam in 100 days, 14-day plan 0% complete | **Drift calculation (P1)** | `days_until_exam == 100`; `schedule_status` is `on_track` or `behind` (never `ahead` at 0%) (`PAR02-GAP-03`) |
| Child has no schedule, but `exam_selections.exam_date` = +45 days | **Countdown fallback** | `days_until_exam == 45` (not `0`); empty schedule CTA shown (`PAR02-GAP-03`) |
| Plan is on day 8 of 14 | **Upcoming tasks** | Shows topics from day 8 onward (not empty from `days[:5]`) (`PAR02-GAP-03`) |
| Student solved 30 PYQs yesterday & today but sent 0 Hermes messages | **Attention flags (P2)** | **No** `inactive_48h` or `streak_at_risk` flag (`PAR02-GAP-07`) |
| Parent taps `View Results` for Child B | **Navigation (P1)** | Opens `/parent/results?child_id={B}` listing B's results (`PAR02-GAP-04`) |
| Free parent opens Dashboard | **Premium gate (P1)** | **Zero** calls to `/api/hermes/summary/*`; briefing card shows Premium lock + `Upgrade to Premium` → `/parent/subscription` (`PAR02-GAP-05`) |
| Premium parent opens Dashboard → taps `Generate Today's Summary` → `Listen` | **Briefing E2E** | Generates once (idempotent), renders bilingual text, plays/stops TTS audio (`GAP-09`) |
| Parent A requests `/api/parent/dashboard/{Child_of_B}` or `/api/hermes/parent/overview?child_id={Child_of_B}` | **RBAC / BOLA** | `403 Forbidden`; no data returned |
| Parent with 2 children switches A → B rapidly on slow network | **Race condition** | Final rendered data always belongs to B (no out-of-order overwrite); offline cache never shows A's data under B's name (`PAR02-GAP-08`) |
| Parent with 0 children opens Dashboard | **Empty state** | *"No Child Profile Linked"* + working `Add / Link Child Profile` modal (both tabs) |
| Create child with 8-char letters-only password; select NEET | **Validation & Scope** | Client blocks letters-only password (requires letter+number); after creation, Hermes `exam_scope` is `NEET`, not default `JEE_MAIN` (`PAR02-GAP-06`) |
| Parent taps `Homework & Codes` | **Scope honesty** | Read-only codes/submissions view (or hidden) — never a `403` builder (`PAR02-GAP-09`) |
| Airplane mode after loading Child A online | **Offline** | Single offline banner + Child A cached data; retry reloads when online |
| Phone `360×800` & tablet `1024×768`; Light Lavender theme | **UI / A11y** | No `#0B1026`/`#0F172A`/`Colors.white` leftovers; no overflow; selected child announced |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR02-GAP-01 (P1 — `GET /api/parent/dashboard/{child_id}` crashes with `500` on string `weak_topics`):**
   - **Evidence:** `analytics_report_builder.py:390` builds `weak_topics` as a list of topic-name strings; `parent_dashboard_service.py:137-143` calls `topic.get("subject", "Unknown")` on each item.
   - **Impact:** Any child whose latest analytics report uses string `weak_topics` gets a `500` and a broken Parent Dashboard.
2. **PAR02-GAP-02 (P1 — Streak, hours studied today/week & `last_active` always `0`/`now()`):**
   - **Evidence:** `parent_dashboard_service.py:100-113, 167-172` (and `get_weekly_report`, line 222) query top-level `collection("progress")`, which no live service writes to (real data is in `schedules/{id}/progress` and `daily_activity`).
   - **Impact:** Parents always see `0.0 hrs` studied and `0` streak regardless of actual student work.
3. **PAR02-GAP-03 (P1 — Wrong schedule status, exam countdown & upcoming tasks):**
   - **Evidence:** `parent_dashboard_service.py:58-67` picks the first `active` schedule unsorted; `lines 116-132` ignore `exam_selections` when no schedule exists and compute `expected_progress = (1 - days_until_exam / total_days) * 100` against a ≤14-day `total_days`; `lines 147-160` slice `days[:5]`.
   - **Impact:** 0%-complete plans show `AHEAD`, exam countdown shows `0` without a schedule, and upcoming tasks disappear after day 5.
4. **PAR02-GAP-04 (P1 — Flutter "View Results" CTA misroutes `childId` as `analyticsId`):**
   - **Evidence:** `parent_dashboard_page.dart:534` calls `AppRoutes.parentResultsPath(state.childId)` (`routes.dart:143-144` → `?analyticsId=<childId>`).
   - **Impact:** Opens a broken report lookup instead of the child's results list. Use `parentResultsChildPath`.
5. **PAR02-GAP-05 (P1 — Daily Briefing hits Premium API blindly, triggers Gemini on GET, lacks Upgrade CTA & TTS):**
   - **Evidence:** `parent_dashboard_controller.dart:283-293` calls `getSummary` unconditionally (swallowing `403`); `hermes_router.py:390-397` auto-generates via Gemini inside `GET`; `_DailySummaryCard` (`parent_dashboard_page.dart:1486-1570`) always shows `Generate Today's Summary`, prints raw `e.toString()`, and lacks Upgrade/TTS.
   - **Impact:** Free parents hit hidden `403`s; Premium parents trigger AI cost on page load; no mobile voice readout (`GAP-09`).
6. **PAR02-GAP-06 (P2 — Add Child modal exam-scope mismatch & weak client validation):**
   - **Evidence:** `AddChildModalDialog` (`parent_dashboard_page.dart:1258-1262, 927-958`) sends `'JEE'`/`'NEET'`/`'CET'`/`'Foundation'` to `children.target_exam`, while `MicroTopicService.get_exam_scope` reads `exam_selections` (default `JEE_MAIN`); password check omits letter+number/`max_length=50`; OTP allows non-digits.
   - **Impact:** NEET/CET children can be scoped to JEE Main until the exam wizard is completed; avoidable `422`s.
7. **PAR02-GAP-07 (P2 — `inactive_48h` & `streak_at_risk` ignore non-Hermes study):**
   - **Evidence:** `build_attention_flags` (`hermes_insights_service.py:86-91`) checks only `chat_turns` and `quiz_attempts`; Flutter labels `streak_at_risk` as incomplete Daily Dose (`parent_dashboard_page.dart:1422-1427`).
   - **Impact:** Active students who practice PYQs/CBTs without Hermes are falsely flagged inactive.
8. **PAR02-GAP-08 (P2 — Unshared child selection, single-slot offline cache & dark-theme leftovers):**
   - **Evidence:** `activeChildId` lives only in `ParentDashboardController` (`parent_dashboard_controller.dart:178`); `_cachedDashboard` holds one child (`lines 153, 420-439`); `context.go` wipes back stack (`parent_dashboard_page.dart:66, 520-567`); hardcoded `#0B1026`/`#0F172A`/`0xFF6C5CE7`/`Colors.white*` and neon `DesignTokens` (`lines 667, 718, 1220-1262`).
   - **Impact:** Cross-screen child mismatch, wrong-child offline cache, lost Back navigation, and inconsistent dark UI.
9. **PAR02-GAP-09 (P2 — Parent Homework Builder entry leads to SuperAdmin-only `403`):**
   - **Evidence:** `parent_dashboard_page.dart:48-52` opens `/parent/homework-builder`; GAP-015 (`marks_router.py:158-165`) restricts creation to SuperAdmin.
   - **Impact:** Parents can open a workflow that cannot succeed.

### Recommendations (Not Confirmed Bugs)
- Add a lightweight **`GET /api/parent/overview-summary`** (or extend `/api/parent/dashboard/{id}`) that aggregates tests, schedule drift, and activity in one Firestore-efficient call, reducing the Parent Dashboard from 5+ sequential requests to 2 parallel calls.
- Make every `_AttentionFlagCard` actionable (e.g., `Concept Wall Active` → open child's locked topic; `Streak at Risk` → open today's study plan) instead of static text.
- Persist the selected child per parent locally so returning to the app restores the same child's dashboard, results, and schedule consistently.
