# Parent Module — Weekly Report & Daily Parent Briefings

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Weekly Report & Daily Parent Briefings (Basic Weekly Metrics, Hermes Daily Summary, Voice Readout, AI Weekly Insights) |
| **Persona** | Parent (read-only reports for linked children; Premium gates Hermes daily briefings, voice readout & 7-day AI weekly insights); Student (activity source; can also read own daily summary via `audience=student`) |
| **Module ID** | `PAR-08` |
| **Priority** | **P1** (**Free basic weekly report reads unwritten `progress` / `test_submissions` collections → always 0** `PAR08-GAP-01`; **"Generate Fresh Briefing Now" never refreshes & `GET /summary` auto-generates on read** `PAR08-GAP-02`; **briefings & inactivity flags ignore tests/CBT/study hours** `PAR08-GAP-03`; **Web checks only parent's plan, ignoring student-owned Premium** `PAR08-GAP-04`; **Flutter lacks Free-plan gate, shows raw `403`, drops `recommended_parent_action`, lacks AI Weekly & Voice UI** `PAR08-GAP-05`; **external-only nightly cron not wired** `PAR08-GAP-08`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md` — `_DailySummaryCard`, `PAR02-GAP-02` unwritten `progress` collection), `PAR-04` (child linking), `PAR-05` (goals/preferences), `PAR-06` (test analytics), `PAR-07` (`diagnostic_tests` activity), `PAR-10` / `PAR-12` (study schedule), `PAR-14` (`14_PARENT_SUBSCRIPTION_AND_PAYMENTS.md` — Razorpay & entitlements), `PAR-13` (`13_PARENT_NOTIFICATIONS.md` — `daily_summary` / `weekly_report` delivery prefs), `STU-16` (Hermes chat/quiz & `hermes_usage`), `STU-18` (subscription plans) |
| **Current implementation status** | **Backend:** Three separate report surfaces exist — Free `GET /api/parent/reports/weekly/{child_id}` (Monday–Sunday; **reads unwritten `progress`/`test_submissions` collections → zeros** `PAR08-GAP-01`), Premium `POST/GET /api/hermes/summary/*` (Gemini-generated `en`/`hi`/`mr` daily summary persisted to `daily_summaries`, **idempotent with no force-refresh & auto-generates on GET** `PAR08-GAP-02`; **only counts Hermes chat/quiz activity** `PAR08-GAP-03`), and Premium `GET /api/hermes/parent/weekly` (rolling 7-day `hermes_usage` breakdown). Entitlements resolve student-plan-then-parent-plan (`FeatureGatingService`), but **`today_ist()` uses server-local time** and **nightly batch script has no configured scheduler** (`PAR08-GAP-06/08`) · **Web:** `ParentPortal.tsx` `reports` tab (`Weekly Report & Daily Parent Briefings`) implements plan banner, generate button, browser `speechSynthesis` voice readout, basic weekly metrics & Premium 7-day Hermes insights, but **checks only `/api/payment/subscription/{parentId}`** (`PAR08-GAP-04`), **retains previous child's briefing while switching children** (`PAR08-GAP-06`), and **uses dark `slate-900` styling** (`PAR08-GAP-09`) · **Flutter:** `WeeklyReportPage` (`/parent/reports`) renders basic weekly metrics + week navigation (allows future weeks); Dashboard `_DailySummaryCard` calls `POST/GET /api/hermes/summary/*`, but **has no Free-plan gate (raw `403` error)**, **drops `recommended_parent_action` & `mock`**, **double-fetches after generate**, and **has no AI Weekly Insights or Voice Briefing UI** (`PAR08-GAP-05`) |
| **Source files analysed** | `Backend/routers/{hermes_router,parent_dashboard_router,payment_router}.py`, `Backend/services/{hermes_summary_service,hermes_insights_service,hermes_agent_service,feature_gating_service,parent_dashboard_service,subscription_service,preferences_service}.py`, `Backend/models/{hermes_models,parent_models,payment_models}.py`, `Backend/data/subscription_plans.json`, `Backend/scripts/generate_hermes_summaries.py`, `Backend/tests/test_parent_briefings.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/lib/featureNames.ts`, `Android_App/lib/features/parent/{data/datasources/{parent_monitoring_remote_data_source,parent_remote_data_source}.dart,data/dto/parent_dtos.dart,presentation/controllers/parent_dashboard_controller.dart,presentation/pages/{parent_dashboard_page,weekly_report_page}.dart}`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/pubspec.yaml`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Gives parents a **plain-language, actionable view** of their child's week without requiring them to interpret raw test analytics:
  1. **Weekly Progress Report (Free):** Study hours vs. previous week, topics completed, tests taken & average score, attendance regularity, subject breakdown, achievements, and areas of concern.
  2. **Daily Parent Briefing (Premium):** A 3–4 sentence Gemini-written summary of the child's day in the parent's language (`en`, `hi`, `mr`), plus **one concrete recommended parent action**.
  3. **Voice Briefing (Premium):** Hands-free audio readout of the daily briefing.
  4. **AI Weekly Insights (Premium):** 7-day Hermes mentor turns, quiz attempts, syllabus mastery %, streak/XP, and day-by-day activity grid.
- **Who uses it:** Authenticated parents (linked children only). Basic weekly metrics are **Free**; Hermes daily briefings, voice readout, and AI weekly insights require an active Premium plan on **either the parent or the student** (`FeatureGatingService`).
- **Expected outcome:**
  - Free parents see **real** weekly metrics (not zeros from dead collections) and a clear, accurate upgrade prompt on Premium sections.
  - Premium parents (whether the subscription is on the parent **or** the student) can generate, refresh, read, and listen to today's briefing, and see accurate 7-day trends that include **all** learning activity (tests, CBT, study sessions, and Hermes).

---

## C. Existing Application Analysis

### C.1 Entitlement Resolution & Why the Buttons Are Disabled

There are **two different plan checks** in play:

1. **Web client-side check (`ParentPortal.tsx:261-274`):**
   ```ts
   const sub = await apiFetch(`/api/payment/subscription/${encodeURIComponent(parentId)}`, authHeader)...
   if (sub) {
     setPlanId(sub.is_active && sub.plan_id ? sub.plan_id : 'free');
     setPlanLoadError(null);
   }
   // line 229: const isPremium = planId !== 'free';
   ```
   - `GET /api/payment/subscription/{parent_id}` (`payment_router.py:496-551` → `SubscriptionService.check_subscription_status`) returns `200 { is_active: true, plan_id: "free", status: "free", ... }` when no paid subscription exists (`subscription_service.py:396-411`).
   - **Confirmed behavior for a genuinely Free parent with a Free student:** `planId === 'free'` → `isPremium === false` → amber banner *"Hermes Daily Briefings, Voice Readout, and AI Weekly Insights require the Premium plan — your account is on the Free plan."* (`:1556-1570`), `Generate Fresh Briefing Now` `disabled={generatingSummary || !isPremium}` (`:1585`), and `Listen (Voice Briefing)` `disabled={!isPremium || !summaryText}` (`:1596`). **This is intentional product gating, not a UI malfunction.**
   - **Confirmed P1 bug (`PAR08-GAP-04`):** The Web check **only queries the parent's subscription**. If the **student** has their own active Premium subscription (student checkout or SuperAdmin grant on the child), the backend allows briefings, **but Web still disables both buttons and labels the account Free**.
   - If `/api/payment/subscription/{parentId}` fails (network/`500`), `planLoadError` is set, `planId` stays `'free'`, and a rose *"Could not verify your subscription status"* banner with Retry is shown (`:1545-1555`) — fail-closed, which is correct.

2. **Backend authoritative check (`FeatureGatingService`, `feature_gating_service.py:105-161`):**
   - `POST /api/hermes/summary/generate/{child_id}` → `gating.require(resolved_child_id, "hermes_daily_summary")` (`hermes_router.py:363`).
   - `GET /api/hermes/summary/{child_id}` → `gating.require(resolved_child_id, "hermes_daily_summary")` (`:388`).
   - `GET /api/hermes/parent/weekly` → `_require_parent_role(role)` + `gating.require(resolved_child_id, "hermes_weekly_report")` (`:516-517`).
   - `GET /api/parent/reports/weekly/{child_id}` → `_enforce_child_ownership` only; **no Premium gate** (`parent_dashboard_router.py:125-145`).
   - `FeatureGatingService.get_entitlements(child_id)` (`:117-147`) checks `subscriptions/{child_id}` first; if not active paid, looks up `children/{child_id}.parent_id` and checks `subscriptions/{parent_id}`. Active means `status == ACTIVE` **and** `start_date <= now <= end_date` (`payment_models.py:532-539`).
   - Plan flags come from `Backend/data/subscription_plans.json` (optionally filtered by SuperAdmin `plan_overrides`):
     - `free`: `hermes_daily_summary: false`, `hermes_weekly_report: false`, `hermes_chat_daily_cap: 5`.
     - `premium_monthly` (`₹999`, 30d): `hermes_daily_summary: true`, `hermes_weekly_report: true`, `hermes_monthly_report: false`, `hermes_chat_daily_cap: 50`.
     - `premium_yearly` (`₹9,999`, 365d): all `true` (including `hermes_monthly_report`).
   - **Edge case (`PAR08-GAP-04`):** If SuperAdmin disables all paid plans in `plan_overrides`, `resolve_entitlements` (`:96-102`) falls back to `free` flags, yet `get_entitlements` still reports `plan: "premium"` (`:144`).

### C.2 Daily Parent Briefing (`hermes_router.py` + `hermes_summary_service.py`)

- **Storage:** `daily_summaries/{child_id}_{YYYY-MM-DD}` with fields `child_id`, `date`, `language`, `student_version`, `parent_version`, `recommended_parent_action`, `quiet_day`, `mock`, `generated_at`.
- **Language (`:210-227`):** Reads `parents/{parent_id}/preferences/settings.language` (`en` / `hi` / `mr`, written by `PreferencesService` during onboarding); defaults to `en`.
- **Idempotency & the "Fresh" button bug (`PAR08-GAP-02`):**
  - `HermesSummaryService.generate` (`:82-91`) checks `daily_summaries/{child_id}_{date}` first — **if it exists, it returns the stored document without regenerating**.
  - `GET /api/hermes/summary/{child_id}` (`hermes_router.py:390-397`) **auto-generates** if none exists. Both Web (`loadParentData`, `:341`) and Flutter (`_loadMonitoring`, `:285`) call this GET on page open.
  - **Consequence:** Opening the page creates today's snapshot (incurring a Gemini call for active students). Tapping **"Generate Fresh Briefing Now"** later in the day after new tests/quizzes **just returns the old snapshot** — there is no `force=true` parameter anywhere.
- **Activity blindness (`PAR08-GAP-03`):**
  - `_get_usage` reads `hermes_usage/{child_id}_{date}` (`chat_turns`, `quiz_attempts`).
  - `quiet_day = (chat_turns == 0 and quiz_attempts == 0)` (`:100`). On quiet days, **zero Gemini calls** are made; a static localized template (`QUIET_DAY_TEMPLATES`, `:40-59`) is saved: *"No activity today. A rest day is fine — what matters is showing up tomorrow."*
  - `_build_prompt` (`:278-299`) only passes `chat_turns`, `quiz_attempts`, `progress.completion_pct`, `progress.counts`, and `locked_topics`. **Diagnostic tests, CBT tests, assignments, and study-schedule hours are completely ignored.** A student who takes a 3-hour diagnostic but never opens Hermes chat/quiz gets *"No activity today"* and a false `inactive_48h` flag (`hermes_insights_service.py:86-89`).
- **Gemini call & error honesty:**
  - Active days call `get_gemini_client().generate_content_async(prompt, temperature=0.6, max_output_tokens=700)` (`:253-258`) expecting strict JSON `{ student_version, parent_version, recommended_parent_action }`.
  - `HERMES_MOCK` (`hermes_agent_service.py:52`, env `HERMES_MOCK`, default `false`) returns canned `"Mock mode: ..."` strings with `mock: true` (`:238-248`).
  - On provider outage or invalid JSON, raises `AIProviderUnavailableError` → **`503 Service Unavailable`** and **persists nothing** (`:271-275`, `hermes_router.py:367-371`). Verified by `test_parent_briefings.py:101-133`.
- **Nightly batch (`PAR08-GAP-08`):** `Backend/scripts/generate_hermes_summaries.py` generates summaries for all entitled children idempotently, but its docstring states *"The app has no in-process cron; run this script from system cron / n8n."* Neither `run.sh`, `install.sh`, nor `Backend/main.py` schedules it — **deployment cron is NOT VERIFIED — requires further investigation.**

### C.3 Two Different Weekly Reports (`PAR08-GAP-01`, `PAR08-GAP-06`)

| Aspect | Basic Weekly Report (Free) | AI Weekly Insights (Premium) |
|---|---|---|
| **Endpoint** | `GET /api/parent/reports/weekly/{child_id}?week_start=YYYY-MM-DD` | `GET /api/hermes/parent/weekly?child_id={id}&date=YYYY-MM-DD` |
| **Handler** | `ParentDashboardService.get_weekly_report` (`parent_dashboard_service.py:196-331`) | `HermesInsightsService.parent_weekly` (`hermes_insights_service.py:255-274`) |
| **Date parameter meaning** | **`week_start`** = Monday of week (`week_end = week_start + 6d`) | **`date`** = **week-ENDING** date (rolling 7-day window `end-6d .. end`) |
| **Default window** | Current Monday–Sunday (`date.today()` server-local) | Last 7 days ending today (`today_ist()` — actually server-local `datetime.now()`, `hermes_router.py:148-150`) |
| **Data sources** | Top-level `progress` (`student_id == child_id`) + `test_submissions` (`student_id == child_id`) | `hermes_usage/{child_id}_{date}` per day + `micro_states` progress + gamification |
| **Confirmed defect** | **Neither `progress` nor `test_submissions` is written by any production code** (`PAR08-GAP-01`). Diagnostic scores live in `diagnostic_tests.results` / `submission_time`, not `test_submissions.percentage` / `submission_date` / `subject_scores`. Everything except static concern rules evaluates to `0` / `None`. | Real Hermes chat/quiz counts, but ignores diagnostic/CBT tests & study hours; also mislabels `window_days: 7` inherited from `ParentOverview`. |

- **False "Low study attendance" alert (`PAR08-GAP-01`):** `attendance_rate = 0` whenever `progress` is empty, triggering `if attendance_rate < 70: areas_of_concern.append("Low study attendance")` (`parent_dashboard_service.py:304-305`) — even for future weeks selected in Flutter.
- **Free basic weekly report still renders in Flutter:** `WeeklyReportPage` (`/parent/reports?child_id=`) supports Previous/Next week arrows (`weekly_report_page.dart:86-106`), but `nextWeek()` has **no upper bound** (can page into future weeks).

### C.4 Existing Flutter Implementation

- **Dashboard `_DailySummaryCard` (`parent_dashboard_page.dart:1487-1570`, `parent_dashboard_controller.dart:274-324`):**
  - `_loadMonitoring(childId)` fetches `GET /api/hermes/parent/overview` (stores only `attentionFlags` & `lockedTopics`; **discards `overview.plan`**), then calls `monitoring.getSummary(childId)` for **all** parents — Free parents get a swallowed `403`, Premium parents trigger auto-generation.
  - **Confirmed P1 (`PAR08-GAP-05`):** `Generate Today's Summary` button (`:1554-1564`) is **always enabled** regardless of plan. On tap, `generateDailySummary()` calls `POST /summary/generate/{childId}?audience=parent` and then **redundantly calls `GET /summary/{childId}` again** (`:308-309`). For Free parents, the `403` is caught and rendered as raw `e.toString()` (`:317-321`) instead of an upgrade prompt.
  - `DailySummaryDto` (`parent_monitoring_remote_data_source.dart:68-94`) parses `child_id`, `date`, `text`, `language`, `generated_at`, `quiet_day`, but **omits `recommended_parent_action` and `mock`** — Flutter parents never see the recommended action.
- **Missing Flutter surfaces (`PAR08-GAP-05`):**
  - No Flutter screen or provider calls `GET /api/hermes/parent/weekly` (AI Weekly Insights).
  - No Voice Briefing / TTS anywhere in Flutter (`pubspec.yaml:30-48` has no `flutter_tts` or equivalent dependency).
- **`WeeklyReportPage` (`weekly_report_page.dart`):**
  - Route: `/parent/reports?child_id={childId}` (`app_router.dart:221-228`), entered from Dashboard `Weekly Report` ghost button (`parent_dashboard_page.dart:547-555`, uses `context.go`).
  - Displays 4 metric tiles, Subject Breakdown (only surface that renders `subject_breakdown`), Achievements, and Areas of Concern. Has `isOffline` state flag but only renders generic `ErrorState` (`:188-196`).

### C.5 Voice Briefing on Web (`ParentPortal.tsx:573-612`)

- Uses browser **`window.speechSynthesis`** (client-side TTS; **no backend TTS endpoint exists**).
- Maps `summaryData.language` → `en-IN` / `hi-IN` / `mr-IN`, `rate = 0.98`, picks the first installed voice matching the language prefix, toggles `Speak` ↔ `Stop Voice`, and cancels speech on component unmount (`:608-612`).
- Limitations (`PAR08-GAP-07`): `Listen` is disabled until `summaryData.text` is non-empty (`:1596`); if the OS lacks a Hindi/Marathi voice it silently falls back to a default voice; switching children while speaking does **not** cancel the previous child's audio; Flutter has no equivalent.

### C.6 Daily Briefing & Weekly Report Flow

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Web / Flutter)
    participant Sub as GET /api/payment/subscription/{parentId}
    participant Ent as FeatureGatingService
    participant H as Hermes Router & Summary Service
    participant G as Gemini API
    participant FS as Firestore

    P->>Sub: Load parent's subscription
    Note over P: [FIX PAR08-GAP-04] Also check GET /api/hermes/entitlements?child_id=<br/>so student-owned Premium unlocks Web too
    alt Free on both parent & student
        Sub-->>P: 200 { plan_id: "free", is_active: true }
        Note over P: Show Free banner + Upgrade CTA; keep basic weekly metrics visible
        Note over P: [FIX PAR08-GAP-05] Flutter must ALSO disable Generate & show Upgrade CTA (not raw 403)
    else Active Premium on parent OR student
        Sub-->>P: Active plan (or child entitlements = premium)
        P->>H: GET /api/hermes/summary/{childId}?audience=parent
        H->>Ent: require(childId, "hermes_daily_summary") -> OK
        H->>FS: get daily_summaries/{childId}_{today}
        alt Not yet generated
            H->>H: Read hermes_usage + micro_states [FIX PAR08-GAP-03: + diagnostic_tests, CBT, study hours]
            alt Active day
                H->>G: generate_content_async(prompt, temp=0.6, max_tokens=700)
                alt Valid JSON
                    G-->>H: { student_version, parent_version, recommended_parent_action }
                    H->>FS: set daily_summaries/{childId}_{today}
                else Outage / invalid JSON
                    H-->>P: 503 Service Unavailable (zero Firestore writes)
                end
            else Quiet day (static template, 0 Gemini calls)
                H->>FS: set daily_summaries (quiet_day=true)
            end
        end
        H-->>P: 200 SummaryResponse (text, language, recommended_parent_action)
        Note over P: [FIX PAR08-GAP-02] "Refresh Briefing" must pass force=true to regenerate after new activity
        P->>P: Voice Readout (Web speechSynthesis / [FIX PAR08-GAP-05] Flutter TTS)
        P->>H: GET /api/hermes/parent/weekly?child_id={childId}
        H-->>P: 200 ParentWeeklyReport (7-day rolling Hermes activity)
    end
    P->>H: GET /api/parent/reports/weekly/{childId}?week_start={monday} (Free)
    Note over H,FS: [FIX PAR08-GAP-01] Aggregate real diagnostic_tests, CBT, schedules & micro_states<br/>instead of unwritten progress / test_submissions collections
    H-->>P: 200 WeeklyReport (hours, topics, tests, avg score, attendance, concerns)
```

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Basic Weekly Progress Report | Hours, topics, tests, avg score, attendance, subject breakdown, achievements & concerns | Open `Weekly Report & Daily Parent Briefings` / Flutter `Weekly Report` | Real metrics aggregated from actual diagnostic/CBT/study/mastery activity for Mon–Sun | **Broken data source (P1)** | `GET /api/parent/reports/weekly/{child_id}` | Student self / linked Parent (Free) | Reads unwritten `progress` & `test_submissions` → all zeros + false low-attendance alert (`PAR08-GAP-01`) |
| Week Navigation | Step backward/forward by 7-day week | Tap `‹` / `›` on Flutter `WeeklyReportPage` | Navigate past weeks; block future weeks | Partially implemented (P2) | `week_start` query param | Linked Parent | `nextWeek()` allows future weeks (`PAR08-GAP-06`) |
| Plan & Entitlement Check | Determine whether Premium briefing features are unlocked | Open Reports tab / Dashboard | Unlock when **either parent or student** has active paid plan; fail closed on lookup error | Partially implemented (P1) | `GET /api/payment/subscription/{pid}`, `GET /api/hermes/entitlements?child_id=` | Parent JWT | Web checks parent only (`PAR08-GAP-04`); Flutter ignores plan & shows raw `403` (`PAR08-GAP-05`) |
| Daily Parent Briefing | 3–4 sentence Gemini summary + recommended parent action in `en`/`hi`/`mr` | Open Reports tab / Dashboard briefing card | Accurate summary of ALL today's learning activity; persisted once per day | Partially implemented (P1) | `GET /api/hermes/summary/{child_id}?audience=parent` | Premium (parent or student plan) + linked child | Ignores tests/CBT/hours → false "No activity today" (`PAR08-GAP-03`); GET triggers generation (`PAR08-GAP-02`); Flutter drops `recommended_parent_action` (`PAR08-GAP-05`) |
| Generate / Refresh Briefing | Generate today's briefing or refresh after new activity | Tap `Generate Fresh Briefing Now` / `Generate Today's Summary` | Generate once; explicit refresh recomputes with latest activity | **Broken refresh (P1)** | `POST /api/hermes/summary/generate/{child_id}` | Premium + linked child | Always returns cached doc; never refreshes (`PAR08-GAP-02`); Flutter double-fetches & lacks Free gate (`PAR08-GAP-05`) |
| Voice Briefing Readout | Speak the daily briefing aloud in the briefing's language | Tap `Listen (Voice Briefing)` / `Stop Voice` | Audio playback in `en-IN`/`hi-IN`/`mr-IN` with stop control | Partially implemented (P2) | None (client TTS from `SummaryResponse.text`) | Premium + generated briefing | Web-only (`speechSynthesis`); no Flutter TTS; doesn't stop on child switch (`PAR08-GAP-05/07`) |
| AI Weekly Insights (7-Day Hermes) | Active days, mentor turns, quiz attempts, mastery %, streak/XP & daily grid | View AI Weekly Insights section | Real 7-day activity ending on selected date | Partially implemented (P1) | `GET /api/hermes/parent/weekly?child_id=&date=` | Premium + **Parent role only** + linked child | Ignores non-Hermes learning (`PAR08-GAP-03`); missing in Flutter (`PAR08-GAP-05`); server-local "IST" date (`PAR08-GAP-06`) |
| Multilingual Briefings | Generate & store summary in parent's preferred language | Set language in onboarding/preferences | Summary & action generated in `en`, `hi`, or `mr` | Fully implemented (backend) | `parents/{pid}/preferences/settings.language` | Parent preference | Defaults to `en` when unset; no per-briefing language override |
| Nightly Automatic Briefings | Pre-generate evening briefings for all entitled children | System cron / n8n | Runs nightly in IST without duplicating existing summaries | **Not wired in repo (P2)** | `scripts/generate_hermes_summaries.py` | Service account | No in-process/startup scheduler (`PAR08-GAP-08`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentBriefingsPage` — Web `reports` Tab & Proposed Unified Flutter Screen (`/parent/reports?child_id={childId}`)
*(Existing Web: `ParentPortal.tsx` `activeTab === 'reports'` (`:1542-1773`). Existing Flutter: `WeeklyReportPage` shows only basic metrics; Daily Briefing lives on Dashboard. Proposed Flutter consolidates all three sections under the approved title **`Weekly Report & Daily Parent Briefings`** while keeping the Dashboard summary card as a preview.)*

1. **Screen name & purpose:** Single parent destination for basic weekly metrics, daily AI briefing + voice readout, and Premium 7-day Hermes insights for the selected child.
2. **Entry point:**
   - Parent Dashboard → `Weekly Report` (**use `context.push(AppRoutes.parentReportsPath(childId))`**, fix `context.go`).
   - Dashboard `_DailySummaryCard` → `View Full Briefing` / tap card.
   - Web sidebar → `Weekly Report & Daily Parent Briefings` (`AppShell.tsx:217`).
3. **Navigation destinations:**
   - `View Plans` / `Upgrade` → `/parent/subscription` (`PAR-14`).
   - `Generate Personalized Study Plan` from concern/weak-topic CTA → `/parent/schedule/generate/{childId}` (`PAR-12`).
   - Back → `/parent/dashboard`.
4. **UI layout (Light Lavender Luxury):**
   - **App bar:** Title **`Weekly Report & Daily Parent Briefings`**, active child name/switcher, refresh icon.
   - **Section 1 — Today's Daily Parent Briefing (`GlassCard`, gradient accent border):**
     - Header: `Today's Briefing · {DD MMM YYYY}` + language pill (`EN`/`HI`/`MR`) + `quiet_day` / `Mock` badge when applicable.
     - Body: briefing text (3–4 sentences), `Recommended Parent Action` highlighted callout (`recommended_parent_action` — **must be added to Flutter DTO**, `PAR08-GAP-05`).
     - Actions:
       - Premium + no briefing yet: primary **`Generate Today's Briefing`**.
       - Premium + briefing exists: **`Refresh Briefing`** (calls `POST ...?force=true` after `PAR08-GAP-02` fix) + **`Listen` / `Stop`** voice button.
       - Free (parent & student): lock overlay *"Daily AI briefings & voice readout are Premium features"* + **`View Plans`** button; button **never fires a blind `403`** (`PAR08-GAP-05`).
   - **Section 2 — Weekly Progress Report (Free):**
     - Week selector: `‹` `{week_start} – {week_end}` `›` (`›` disabled when `week_end >= today`).
     - 4 metric tiles: `Total Hours` (with `Prev: Xh` delta), `Topics Done`, `Tests Taken` (with `Avg: X%`), `Attendance`.
     - Subject Breakdown rows/bars (hours + score); Achievements list; Areas of Concern list (suppressed for future weeks).
   - **Section 3 — AI Weekly Insights (Premium):**
     - Free: compact locked preview + `Upgrade to unlock 7-day Hermes insights`.
     - Premium: 5 stat tiles (`Active Days x/7`, `Mentor Turns`, `Quiz Attempts`, `Syllabus Mastery %`, `Streak / XP`) + 7-day activity grid (`chat_turns`C · `quiz_attempts`Q / Rest) + attention flags (`inactive_48h`, `streak_at_risk`, `concept_wall_active`).
5. **Buttons & actions:** Child switcher, refresh, Generate/Refresh Briefing, Listen/Stop Voice, Previous/Next Week, View Plans, Study Plan CTA.
6. **Forms & validation rules:** No text forms; week navigation constrained to valid Monday dates (`YYYY-MM-DD`) not exceeding current week; voice playback requires non-empty `text`.
7. **Loading / empty / error / success states:**
   - Initial: skeleton cards per section (sections load independently so a `503` on Gemini never hides Free weekly metrics).
   - Plan check failure: *"Could not verify subscription status"* + Retry; Premium actions stay disabled (fail closed).
   - Briefing `503`: *"Daily briefing generation is temporarily unavailable. Please try again later."* + Retry (never show fabricated text).
   - Empty week: *"No study or test activity recorded for this week yet."* (not *"Low study attendance"* when week hasn't started or data is simply absent).
   - Switching children: **clear `summaryData`, `weeklyReport`, `parentWeekly`, and stop voice playback immediately** before loading the new child (`PAR08-GAP-06/07`).
   - Success: real metrics, real briefing text + recommended action, working audio readout.
8. **Responsive & accessibility:**
   - Phone (`360×800`): single column; metric tiles in 2×2 grid; sticky `Listen`/`Refresh` bar optional.
   - Tablet (`≥900 dp`): two-column layout (Daily Briefing + AI Insights left; Weekly Metrics + Concerns right).
   - Semantics: live-region announcement when briefing finishes generating; voice button exposes `label: isSpeaking ? 'Stop voice briefing' : 'Listen to voice briefing'`; ≥48 dp targets; WCAG AA contrast on lavender glass.
9. **API calls triggered:**
   - `GET /api/hermes/entitlements?child_id={childId}` (**use this as the single source of truth for feature flags**, `PAR08-GAP-04`) + `GET /api/payment/subscription/{parentId}` (for plan/expiry display).
   - `GET /api/parent/reports/weekly/{childId}?week_start={monday}` (Free).
   - If `hermes_daily_summary`: `GET /api/hermes/summary/{childId}?audience=parent` (only if already generated, once backend separates read from generate — `PAR08-GAP-02`); `POST /api/hermes/summary/generate/{childId}?force={bool}` on explicit tap.
   - If `hermes_weekly_report` and role == parent: `GET /api/hermes/parent/weekly?child_id={childId}`.
10. **Permissions:** Linked Parent JWT; backend enforces `resolve_child_access` + `FeatureGatingService.require`.

### E.2 Flutter Dashboard `_DailySummaryCard` (Existing Preview Surface)
1. **Purpose & entry point:** Compact preview on `/parent/dashboard` (`parent_dashboard_page.dart:152, 1487-1570`).
2. **Required fixes (`PAR08-GAP-05`):**
   - Persist `plan` / `hermesDailySummary` entitlement from `ParentOverviewDto.plan` or `/api/hermes/entitlements` into `ParentDashboardUiState`.
   - For Free accounts: show *"Premium feature — upgrade to receive daily AI briefings"* with a small `Upgrade` text button instead of an enabled `Generate Today's Summary` button; do **not** call `getSummary` on dashboard load for Free users.
   - Use the `DailySummaryDto` returned by `POST /generate` directly (eliminate the redundant `GET`).
   - Map API errors through `ApiErrorMapper` so `403` → upgrade prompt, `503` → friendly retry message (never raw `DioException.toString()`).
   - Render `recommendedParentAction` below the summary text and add a `Listen` icon button once TTS is added.

### E.3 Voice Readout Controller (Web Existing / Flutter Proposed)
1. **Purpose:** Speak `SummaryResponse.text` using `SummaryResponse.language`.
2. **Existing Web behavior:** `window.speechSynthesis` with `en-IN` / `hi-IN` / `mr-IN`, `rate: 0.98`, `Stop Voice` toggle (`ParentPortal.tsx:573-612`).
3. **Proposed Flutter behavior:** Add `flutter_tts` (requires owner approval before adding dependency) wrapped in a `VoiceBriefingService` (`setLanguage('en-IN'|'hi-IN'|'mr-IN')`, `setSpeechRate(0.5)`, `speak(text)`, `stop()`), checking `getVoices` / engine availability and surfacing an honest message if Hindi/Marathi TTS data is not installed on the device.
4. **Lifecycle rules:** Stop playback on child switch, briefing refresh, route dispose, and app backgrounding; keep `isSpeaking` state synchronized with completion/error callbacks.

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. Parents can only access linked children (`resolve_child_access` / `_enforce_child_ownership` → `403` otherwise). Direct Firestore client access is denied (`firestore.rules:11-17`).

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/entitlements` | Student self / linked Parent / SuperAdmin | Query: `child_id?` | — | `200` → `{ plan, plan_id, source: "student"\|"parent"\|"free", hermes_daily_summary, hermes_weekly_report, hermes_chat_daily_cap, ... }` | `401`, `403`, `404` | Reports & Dashboard gating (**recommended single source of truth**, `PAR08-GAP-04`) | Fail closed + Retry banner |
| `GET` | `/api/payment/subscription/{parent_id}` | Parent self only (`_resolve_payer_scope`) | Path: `parent_id*` | — | `200` → `SubscriptionStatusResponse { is_active, plan_name, plan_id, days_remaining, expires_at, features[], auto_renew, status, cancel_at_period_end, amount_paid }` (Free returns `is_active: true, plan_id: "free"`) | `401`, `403`, `500` | Web `loadChildren` plan check | `planLoadError` banner; Premium stays locked |
| `POST` | `/api/hermes/summary/generate/{child_id}` | Student self / linked Parent; **requires `hermes_daily_summary`** | Path: `child_id*`; Query: `date?` (`YYYY-MM-DD`, default `today_ist()` — server-local!) | Optional `GenerateSummaryRequest { date? }` (**no `force` field today**) | `200` → `SummaryResponse` (**returns cached doc if already generated — `PAR08-GAP-02`**) | `401`, `403` (unlinked / non-Premium), `404` (child missing), `422`, `503` (Gemini outage/bad JSON), `500` | Generate / Refresh Briefing | `403` → Upgrade CTA; `503` → retry message, nothing persisted |
| `GET` | `/api/hermes/summary/{child_id}` | Student self / linked Parent; **requires `hermes_daily_summary`** | Path: `child_id*`; Query: `date?`, `audience` (`student`\|`parent`, default `student`) | — | `200` → `SummaryResponse` (**auto-generates if missing — `PAR08-GAP-02`**) | `401`, `403`, `404` (only if generation returns null), `422`, `503` | Web `loadParentData`, Flutter `_loadMonitoring` | **Do not call blindly for Free users or on every dashboard build** |
| `GET` | `/api/hermes/parent/weekly` | **Parent role only** + linked child; **requires `hermes_weekly_report`** | Query: `child_id?`, `date?` (**week-ENDING** `YYYY-MM-DD`, default `today_ist()`) | — | `200` → `ParentWeeklyReport` | `401`, `403` (Student role / unlinked / Free), `422`, `500` | AI Weekly Insights (Web only today) | Non-blocking section error; missing in Flutter (`PAR08-GAP-05`) |
| `GET` | `/api/hermes/parent/overview` | **Parent role only** + linked child (**Free allowed**) | Query: `child_id?` | — | `200` → `ParentOverview { active_days, chat_turns, quiz_attempts, completion_pct, counts, locked_topics, streak_days, xp, badges, attention_flags, plan }` | `401`, `403`, `500` | Dashboard attention flags; plan hint | Non-fatal on dashboard |
| `GET` | `/api/parent/reports/weekly/{child_id}` | Student self / linked Parent (**Free allowed**) | Path: `child_id*`; Query: `week_start?` (`YYYY-MM-DD`, **Monday week-START**, default current Monday) | — | `200` → `WeeklyReport` (**currently zeros from unwritten collections — `PAR08-GAP-01`**) | `401`, `403`, `404`, `500` | `WeeklyReportPage` & Web Weekly Metrics | `ErrorState` + Retry |
| `GET` / `PUT` | `/api/parent/notifications/settings` | Parent self | Query: `parent_id?`; body `NotificationSettings` | `{ daily_summary, weekly_report, email_notifications, ... }` | `200` → `NotificationSettings` | `401`, `403`, `422` | `PAR-13` delivery toggles | See `PAR-13` (email delivery status honest, `GAP-051`) |

### Actual JSON Schemas

**`SummaryResponse` (`Backend/models/hermes_models.py:161-170`):**
```json
{
  "child_id": "child_abc123",
  "date": "2026-12-15",
  "audience": "parent",
  "text": "Aarav completed 3 mentor chat turns and 1 quiz attempt today, bringing syllabus completion to 42%. He is currently stuck on Rotational Motion.",
  "language": "en",
  "generated_at": "2026-12-15T14:05:00.123456+00:00",
  "quiet_day": false,
  "mock": false,
  "recommended_parent_action": "Spend 10 minutes reviewing today's missed Rotational Motion quiz question together."
}
```
*(On quiet days `quiet_day: true`, `text` is the static localized rest-day template, and `recommended_parent_action` is `"No action needed today — encourage a fresh start tomorrow."` When `HERMES_MOCK=true`, `mock: true` and text begins with `"Mock mode:"`.)*

**`ParentWeeklyReport` (`Backend/models/hermes_models.py:238-257`, `hermes_insights_service.py:255-274`):**
```json
{
  "child_id": "child_abc123",
  "window_days": 7,
  "active_days": 4,
  "chat_turns": 12,
  "quiz_attempts": 5,
  "completion_pct": 42.0,
  "counts": {"UNTOUCHED": 30, "LEARNING": 20, "MASTERED": 15},
  "locked_topics": ["Rotational Motion"],
  "streak_days": 3,
  "xp": 240,
  "badges": [],
  "attention_flags": ["concept_wall_active"],
  "plan": "premium",
  "week_start": "2026-12-09",
  "week_end": "2026-12-15",
  "days": [
    {"date": "2026-12-15", "chat_turns": 3, "quiz_attempts": 1}
  ]
}
```
*(`ParentWeeklyReport` inherits `ParentOverview`; `week_start` is `days[-1].date` and `week_end` is `days[0].date` because `_window` returns newest-first.)*

**`WeeklyReport` (Free, `Backend/models/parent_models.py:58-76`):**
```json
{
  "child_id": "child_abc123",
  "week_start": "2026-12-14",
  "week_end": "2026-12-20",
  "total_hours_studied": 0.0,
  "previous_week_hours": 0.0,
  "topics_completed": 0,
  "tests_taken": 0,
  "average_test_score": null,
  "attendance_rate": 0.0,
  "subject_breakdown": {},
  "achievements": [],
  "areas_of_concern": ["Low study attendance"]
}
```
*(Shown with real-world values: because `progress` and `test_submissions` are never written by production code, even an active student currently produces all-zero metrics and a false `"Low study attendance"` concern — `PAR08-GAP-01`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client reads/writes; FastAPI Admin SDK performs all operations.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `daily_summaries` | `{child_id}_{YYYY-MM-DD}` | `child_id` (str), `date` (str), `language` (`en\|hi\|mr`), `student_version` (str), `parent_version` (str), `recommended_parent_action` (str?), `quiet_day` (bool), `mock` (bool), `generated_at` (ISO str) | Read by `get_summary`; written once by `generate` / nightly batch (`_write` uses `.set`, skipped if exists) | Idempotent per child/day — **no regeneration path (`PAR08-GAP-02`)**; stores both student & parent text in one doc (audience filtered in `_to_response`) |
| `hermes_usage` | `{child_id}_{YYYY-MM-DD}` | `child_id`, `date`, `chat_turns` (int), `quiz_attempts` (int), AI token/cost counters (see `ai_contract.py:94-127`) | Incremented by Hermes chat (`hermes_agent_service.py:329`), mastery quiz (`micro_topic_service.py:355`), and `ai_contract` ledger; read by summary & insights | **Only Hermes/AI activity** — diagnostic tests, CBT & study hours never increment `chat_turns`/`quiz_attempts` (`PAR08-GAP-03`) |
| `progress` (top-level) | auto / legacy | `student_id`, `date`, `hours_studied`, `topics_completed[]` (`{subject, hours}`) | **Read only** by `ParentDashboardService.get_weekly_report` (`:222`) & legacy dashboard code | **No production writer exists** → always empty (`PAR08-GAP-01`, `PAR02-GAP-02`) |
| `test_submissions` | auto / legacy | `student_id`, `submission_date`, `percentage`, `subject_scores` | **Read only** by `ParentDashboardService.get_weekly_report` (`:245`) & SuperAdmin monitoring | **No production writer exists**; diagnostics store `results.percentage`, `submission_time`, `section_scores` on `diagnostic_tests` instead (`PAR08-GAP-01`) |
| `diagnostic_tests` / `micro_states` / `schedules` | `{test_id}` / `{child_id}_{topic_id}` / `{schedule_id}` | Real test results, topic mastery states, daily study progress | Should become the real aggregation sources for weekly metrics & briefings | Currently ignored by both weekly report and daily briefing (`PAR08-GAP-01/03`) |
| `subscriptions` | `{parent_id}` or `{child_id}` | `subscription_id`, `parent_id`, `plan_id`, `status` (`active\|expired\|cancelled\|pending`), `start_date`, `end_date`, `auto_renew`, `amount_paid`, `currency`, `payment_id` | Read by `SubscriptionService.get_subscription` & `FeatureGatingService` | Student's own active plan takes precedence over parent's (`feature_gating_service.py:122-132`) |
| `plan_overrides` | `{plan_id}` | `is_active` (bool), pricing/plan overrides | Read on every `load_entitlements()` call | Disabling all paid plans yields free flags labeled `plan: "premium"` (`PAR08-GAP-04`) |
| `children` | `{child_id}` | `child_id`, `name`, `parent_id`, `target_exam`, ... | Read for ownership & `parent_id` lookup | Missing `children/{child_id}` → `404 Child not found` in `FeatureGatingService.get_parent_id` |
| `parents/{parent_id}/preferences` | `settings` | `language` (`en\|hi\|mr`), onboarding preference fields | Read by `_resolve_parent_language`; written by `PreferencesService` | Unset/invalid language silently falls back to `en` |

- **Local device state (Flutter):**
  - `ParentDashboardController` holds `dailySummary`, `summaryDate`, `summaryLanguage` in memory only (non-autoDispose controller).
  - `WeeklyReportController` (`autoDispose.family(childId)`) holds the current `WeeklyReport` in memory; `isOffline` is set on network errors but no disk cache is read.

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR08-GAP-01`–`04`, `PAR08-GAP-08`):**
  1. **Real weekly aggregation (`PAR08-GAP-01`):** Rewrite `ParentDashboardService.get_weekly_report` to aggregate from real sources:
     - **Tests & average score:** `diagnostic_tests` where `student_id == child_id` and `status == "completed"`, filtered by `submission_time` (or `results.submission_time`) within `[week_start, week_end]`; read `results.percentage` and `results.section_scores` (map `Section P - Physics` → subject). Include CBT/custom-test attempts once their canonical store is confirmed (`PAR-06`/`STU-08`).
     - **Topics completed & mastery:** `micro_states` transitions to `MASTERED` within the week (add `mastered_at` timestamp if absent — verify current fields in `micro_topic_service.py` first).
     - **Study hours & attendance:** completed schedule day logs / focus sessions (`schedules/{id}/progress` or canonical study-session store — verify before querying; do not read unwritten top-level `progress`).
     - Suppress `"Low study attendance"` and `"Study hours decreased"` concerns when the week has not started, has no prior baseline, or when activity data is unavailable.
  2. **Separate read from generate & support explicit refresh (`PAR08-GAP-02`):**
     - Make `GET /api/hermes/summary/{child_id}` **read-only** (return `404` when not yet generated, as its docstring already claims at `hermes_router.py:399-402`!) so opening a dashboard never silently spends Gemini tokens.
     - Add `force: bool = False` (query or body) to `POST /summary/generate/{child_id}`; when `force=true`, regenerate with latest activity and overwrite `daily_summaries/{child_id}_{date}` (optionally recording `previous_generated_at` / `revision`).
     - Add a short cooldown (e.g. 60s) or per-day refresh cap to prevent Gemini cost abuse from repeated taps.
  3. **Include all learning activity (`PAR08-GAP-03`):** Extend `_get_usage` and `_build_prompt` to include today's completed diagnostic/CBT tests (score %, weak sections), study-schedule hours/tasks completed, and newly mastered micro-topics. Define `quiet_day` as **no Hermes chat, no quizzes, no tests, and no study sessions**. Update `build_attention_flags` (`inactive_48h`) to consider all activity sources.
  4. **Unify entitlement source & timezone (`PAR08-GAP-04`, `PAR08-GAP-06`):**
     - Have Web and Flutter read `GET /api/hermes/entitlements?child_id={childId}` for feature flags so student-owned and parent-owned Premium behave identically.
     - Fix `plan_overrides` edge case so `plan` reflects `"free"` when no paid plan is actually active in `entitlements_map`.
     - Replace server-local `datetime.now()` in `today_ist()` (`hermes_router.py:148-150`) with `datetime.now(ZoneInfo("Asia/Kolkata"))` and align weekly boundaries across `parent_weekly`, `today_ist`, and `get_weekly_report`.
     - Wire `scripts/generate_hermes_summaries.py` into documented deployment cron (e.g. `30 15 * * *` UTC = `21:00` IST) or an in-process scheduler (`PAR08-GAP-08`).
- **Flutter DTOs & data layer (`PAR08-GAP-05`):**
  - Extend `DailySummaryDto` (`parent_monitoring_remote_data_source.dart`) with `recommendedParentAction` (`recommended_parent_action`), `mock` (`bool`), and `audience`.
  - Add `HermesEntitlementsDto` + `getEntitlements(childId)` and `ParentWeeklyReportDto` + `getParentWeekly(childId, {date})` to `ParentMonitoringRemoteDataSource` and a typed repository (replace `dynamic repository` in `WeeklyReportController`).
- **Riverpod state & UI (`PAR08-GAP-04`–`07`):**
  - Store `entitlements` in `ParentDashboardUiState` (or a shared `childEntitlementsProvider(childId)`).
  - Gate `_DailySummaryCard` and `ParentBriefingsPage` on `entitlements.hermesDailySummary`: Free users see an `Upgrade` CTA, never an active Generate button or raw `DioException`.
  - In `generateDailySummary()`, use the `POST` response directly (remove the extra `GET`), and add a separate `refreshBriefing()` that passes `force: true`.
  - Reset briefing/report state and stop voice playback on `selectChild`.
  - Build `ParentBriefingsPage` (`/parent/reports`) with the three sections in §E.1; disable `nextWeek()` when `weekEnd >= today`.
  - Wrap TTS in `VoiceBriefingService` (requires owner approval to add `flutter_tts` to `pubspec.yaml`; do not add dependencies during documentation).
- **Web parity fixes (`PAR08-GAP-04`, `PAR08-GAP-06`, `PAR08-GAP-09`):**
  - In `ParentPortal.tsx`, use `/api/hermes/entitlements?child_id=` for `isPremium` briefing/weekly flags.
  - Clear `summaryData`, `weeklyReport`, and `parentWeekly` at the start of `loadParentData` and call `handleStopSpeaking()` on child switch.
  - Render `parentWeekly.subject_breakdown` on Web (currently Flutter-only).
  - Re-theme the reports tab from `bg-slate-900`/`slate-950` to Light Lavender glass tokens.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend weekly data fix (P1):** Rebuild `get_weekly_report` on real `diagnostic_tests`, `micro_states`, and study-session sources; fix concern rules for empty/future weeks (`PAR08-GAP-01`) | Active students see real hours, topics, tests, scores & attendance instead of zeros | `PAR-02`, `PAR-07`, `STU-15`, `STU-16` |
| 2 | **Backend briefing lifecycle (P1):** Make `GET /summary/{child_id}` read-only (`404` if absent); add `force=true` + cooldown to `POST /summary/generate/{child_id}` (`PAR08-GAP-02`) | Page views never auto-spend Gemini tokens; "Refresh Briefing" recomputes with new activity | Step 1 |
| 3 | **Backend activity & time fixes (P1/P2):** Include tests/CBT/study hours in daily briefing prompt, `quiet_day`, and `inactive_48h` (`PAR08-GAP-03`); fix `today_ist()` to `Asia/Kolkata` and `plan_overrides` label edge case (`PAR08-GAP-04/06`); document/configure nightly cron (`PAR08-GAP-08`) | Briefings reflect full student day; IST date boundaries consistent; nightly job scheduled | Step 2 |
| 4 | **Flutter DTOs & repository:** Add `recommendedParentAction` & `mock` to `DailySummaryDto`; add `HermesEntitlementsDto`, `ParentWeeklyReportDto`, `getEntitlements`, `getParentWeekly`; type `WeeklyReportController` repository | Complete typed contract for all three report surfaces | Steps 1–3 |
| 5 | **Flutter gating & dashboard card:** Store entitlements in state; hide/disable Generate for Free users with `Upgrade` CTA; skip prefetch on Free; use `POST` response directly; map `403`/`503` to friendly messages; render `recommendedParentAction` (`PAR08-GAP-04/05`) | No raw `403` on Flutter; student- or parent-owned Premium both unlock; recommended action visible | Step 4 |
| 6 | **Flutter unified Reports screen:** Expand `/parent/reports` into `Weekly Report & Daily Parent Briefings` (Daily Briefing + Refresh + Basic Weekly + AI Weekly Insights); bound `nextWeek()`; reset state & use `context.push` (`PAR08-GAP-05/06`) | Feature parity with Web reports tab on Android/iOS | Steps 4–5, `PAR-02` |
| 7 | **Voice Briefing:** Add `VoiceBriefingService` (TTS, after dependency approval), `Listen`/`Stop` controls on Web & Flutter, stop on child switch/dispose (`PAR08-GAP-05/07`) | Working hands-free readout in `en`/`hi`/`mr` on both platforms | Step 6 |
| 8 | **Web parity & theme:** Use `/api/hermes/entitlements` for `isPremium`; clear stale child data on switch; render `subject_breakdown`; re-theme reports tab to Light Lavender (`PAR08-GAP-04/06/09`) | Consistent, non-stale Light Lavender Web reports | Steps 2–3, Phase 5 theme |
| 9 | **Execute full test matrix (§J)** on isolated Free/Premium parent & student accounts + separate test Firestore project | All §J criteria pass | Steps 1–8 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Free parent + Free student opens Reports (Web & Flutter) | **Free entitlement gate** | Basic weekly metrics load (`200`); Premium banners explain lock; Generate & Listen are disabled or replaced by `View Plans`; **zero `403` network calls** fired blindly; no raw `DioException` shown (`PAR08-GAP-04/05`) |
| Parent is Free, but **student** has active Premium subscription (or admin grant on child) | **Student-owned Premium (`PAR08-GAP-04`)** | `GET /api/hermes/entitlements?child_id=` returns `hermes_daily_summary: true, source: "student"`; both Web & Flutter enable Generate, Refresh, Listen & AI Weekly Insights |
| Parent has active Premium, student has no subscription | **Parent-owned Premium** | Both Web & Flutter unlock all Premium briefing features (`source: "parent"`) |
| Subscription expired (`end_date < now`) or status `cancelled`/`pending` | **Expiry enforcement** | Backend `403` on `/summary/*` and `/parent/weekly`; UI relocks Premium sections on next entitlement refresh |
| Parent A requests `/api/hermes/summary/{Child_B}`, `/generate/{Child_B}`, `/parent/weekly?child_id={Child_B}`, `/parent/reports/weekly/{Child_B}` | **Cross-family BOLA** | All return `403 Forbidden`; no briefing generated or leaked |
| Student JWT calls `GET /api/hermes/parent/weekly?child_id={self}` vs. `GET /api/parent/reports/weekly/{self}` | **Role separation** | `/parent/weekly` returns `403 "This endpoint is for the parent portal"`; basic weekly report returns `200` |
| Open Reports/Dashboard for Premium child with no summary yet | **No auto-generation on GET (`PAR08-GAP-02`)** | `GET /summary/{child_id}` returns `404` without calling Gemini or writing `daily_summaries`; explicit `Generate` tap creates it |
| Generate morning briefing → child completes a diagnostic test → tap `Refresh Briefing` | **Force refresh (`PAR08-GAP-02/03`)** | `POST ...?force=true` regenerates and overwrites `daily_summaries/{child_id}_{today}` with updated `generated_at` and text reflecting the new test; rapid repeated taps hit cooldown |
| Child takes a 3-hour diagnostic test and completes study-schedule tasks but sends **0** Hermes chats/quizzes | **Activity completeness (`PAR08-GAP-03`)** | `quiet_day` is `false`; briefing mentions test/study activity; no `"No activity today"` template; no false `inactive_48h` flag after 2 days of test/study activity |
| Active student with 2 diagnostics (62%, 78%), 3 mastered micro-topics, 6.5 study hours in Mon–Sun week | **Basic weekly metrics (`PAR08-GAP-01`)** | Free `WeeklyReport` shows `tests_taken: 2`, `average_test_score: 70.0`, real topics & hours, subject breakdown from section scores, and **no false `"Low study attendance"`** on empty/future weeks |
| Gemini API down / returns non-JSON on active day | **Provider failure honesty** | `503 Service Unavailable`; `daily_summaries` doc **not** written; UI shows retryable message while Free weekly metrics remain visible |
| Switch from Child A (while voice is playing) to Child B | **Multi-child isolation (`PAR08-GAP-06/07`)** | Child A's summary, weekly metrics & AI insights clear immediately; audio stops; Child B's data loads under Child B's name only |
| Server running in UTC at `2026-12-16 01:00 IST` (`2026-12-15 19:30 UTC`) | **IST date boundary (`PAR08-GAP-06`)** | `today_ist()` resolves to `2026-12-16`; briefing and weekly window use the IST calendar date |
| Flutter `WeeklyReportPage` on current week; Web reports tab in Light Lavender theme | **UI / navigation / theme** | `Next Week` (`›`) disabled on current week; Back returns to Dashboard with state intact; no dark `slate-900` panels on Web (`PAR08-GAP-06/09`) |
| Device without Hindi/Marathi TTS voice installed | **Voice fallback (`PAR08-GAP-07`)** | English works; missing regional voice surfaces an honest message rather than crashing or silently failing |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR08-GAP-01 (P1 — Basic Weekly Report reads unwritten collections → real activity shows as 0):**
   - **Evidence:** `ParentDashboardService.get_weekly_report` (`parent_dashboard_service.py:220-258`) queries top-level `progress` and `test_submissions`. Repository-wide search shows **no production code writes either collection** (only tests and SuperAdmin read `test_submissions`). Diagnostic submissions write `results` + `submission_time` onto `diagnostic_tests/{test_id}` (`diagnostic_test_router.py:1489-1495`), and mastery lives in `micro_states`. Additionally, `attendance_rate = 0 < 70` always appends `"Low study attendance"` (`:304-305`), and subject scores look for `subject_scores` instead of `section_scores` (`:288`).
   - **Impact:** Free weekly reports (Web & Flutter) show `0h`, `0` topics, `0` tests, no average score, and a false low-attendance warning regardless of real student work. (Same root cause as `PAR02-GAP-02`.)
2. **PAR08-GAP-02 (P1 — "Generate Fresh Briefing Now" never refreshes & `GET /summary` auto-generates on read):**
   - **Evidence:** `HermesSummaryService.generate` (`hermes_summary_service.py:82-91`) returns the existing `daily_summaries/{child_id}_{date}` doc whenever present — there is no `force` parameter. Meanwhile `GET /api/hermes/summary/{child_id}` (`hermes_router.py:390-397`) auto-generates when missing, contradicting its own `404` fallback message (`:398-402`), and is called automatically by Web `loadParentData` (`ParentPortal.tsx:341`) and Flutter `_loadMonitoring` (`parent_dashboard_controller.dart:285`).
   - **Impact:** Merely opening a page triggers Gemini cost; clicking "Generate Fresh Briefing Now" later in the day returns the stale earlier snapshot and never reflects new activity.
3. **PAR08-GAP-03 (P1 — Daily briefings & inactivity flags ignore diagnostic tests, CBT & study hours):**
   - **Evidence:** `quiet_day` (`hermes_summary_service.py:100`) and `_build_prompt` (`:278-299`) only consider `hermes_usage.chat_turns` and `quiz_attempts` plus overall mastery counts. `build_attention_flags` (`hermes_insights_service.py:86-89`) defines 48h inactivity solely as zero Hermes chat/quiz turns.
   - **Impact:** Students who study or take diagnostic/CBT tests without using Hermes chat/quiz are reported as *"No activity today. A rest day is fine..."* and flagged `inactive_48h` / `streak_at_risk`.
4. **PAR08-GAP-04 (P1 — Web checks only parent's subscription; `plan_overrides` label edge case):**
   - **Evidence:** `ParentPortal.tsx:266-274` derives `isPremium` solely from `GET /api/payment/subscription/{parentId}`, whereas `FeatureGatingService.get_entitlements(child_id)` (`feature_gating_service.py:117-147`) checks the student's own subscription first and then the parent's. Also, if SuperAdmin disables all paid plans in `plan_overrides`, `resolve_entitlements` (`:96-102`) returns free flags while `:144` still labels `plan: "premium"`.
   - **Impact:** Parents of students with student-owned Premium see *"your account is on the Free plan"* and disabled buttons despite valid backend entitlements. (For accounts where **both** parent and student are Free, the disabled buttons and Free banner are **expected behavior**.)
5. **PAR08-GAP-05 (P1 — Flutter Free-gate missing, raw `403`, dropped action/mock fields, double fetch, missing AI Weekly & Voice UI):**
   - **Evidence:** `_DailySummaryCard` (`parent_dashboard_page.dart:1554-1564`) always enables `Generate Today's Summary`; `_loadMonitoring` (`parent_dashboard_controller.dart:274-297`) discards `overview.plan` and prefetches summary for Free users; `generateDailySummary` (`:308-321`) calls `POST` then redundantly calls `GET`, and renders `e.toString()` on `403`. `DailySummaryDto` (`parent_monitoring_remote_data_source.dart:68-94`) omits `recommended_parent_action` and `mock`. No Flutter code calls `/api/hermes/parent/weekly`, and `pubspec.yaml` has no TTS dependency.
   - **Impact:** Free Flutter users get a raw error instead of an upgrade path; all Flutter users miss the recommended parent action, AI Weekly Insights, and Voice Briefing.
6. **PAR08-GAP-06 (P2 — Opposite week-date semantics, server-local "IST", future-week navigation & stale child switch):**
   - **Evidence:**
     - Basic weekly uses `week_start` (Monday–Sunday, `date.today()` server-local, `parent_dashboard_service.py:209-214`); AI weekly uses `date` as **week-ending** (`hermes_insights_service.py:255-263`).
     - `today_ist()` (`hermes_router.py:148-150`) returns `datetime.now().strftime("%Y-%m-%d")` (server-local, not `Asia/Kolkata`).
     - Flutter `WeeklyReportController.nextWeek()` (`weekly_report_page.dart:97-106`) has no upper bound; Dashboard `Weekly Report` CTA uses `context.go` (`parent_dashboard_page.dart:552`).
     - Web `loadParentData` (`ParentPortal.tsx:332-333`) clears `childDashboard`/`parentOverview` on child switch but leaves `summaryData`, `weeklyReport`, and `parentWeekly` visible until the new request finishes.
   - **Impact:** Confusing date windows, wrong briefing date around midnight IST, future-week false alerts, and brief display of the previous child's private briefing under the new child's name.
7. **PAR08-GAP-07 (P2 — Voice Briefing platform & lifecycle limitations):**
   - **Evidence:** Web `handleSpeakSummary` (`ParentPortal.tsx:580-606`) relies on browser `window.speechSynthesis` and installed OS voices (`en-IN`/`hi-IN`/`mr-IN`); switching children does not call `handleStopSpeaking()`; no Flutter TTS exists.
   - **Impact:** Regional voice quality/availability varies by browser/OS; audio from Child A can keep playing after switching to Child B; mobile app lacks voice readout entirely.
8. **PAR08-GAP-08 (P2 — Nightly briefing batch has no configured scheduler):**
   - **Evidence:** `Backend/scripts/generate_hermes_summaries.py:4` states *"The app has no in-process cron; run this script from system cron / n8n."* No invocation exists in `run.sh`, `install.sh`, or `Backend/main.py`.
   - **Impact:** Unless an external cron is manually configured on the host (`NOT VERIFIED — requires further investigation`), no automatic evening briefings are generated.
9. **PAR08-GAP-09 (P3 — Dark web styling, hidden Web subject breakdown & test coverage gaps):**
   - **Evidence:** Web reports tab uses `bg-slate-900`, `bg-slate-950`, `text-white` (`ParentPortal.tsx:1544-1772`); Web never renders `parentWeekly.subject_breakdown` (`:1640-1712`) although Flutter does (`weekly_report_page.dart:259-327`). Backend tests (`test_parent_briefings.py`) cover Free/expired/cross-parent `403`, quiet-day persistence, `503` on outage/bad JSON, and valid Gemini JSON, but **do not cover** student-owned Premium, force-refresh, non-Hermes activity, or IST boundaries; Flutter tests do not cover Free-plan gating or voice playback.

### Recommendations (Not Confirmed Bugs)
- **Unify the weekly report into one coherent payload (or clearly labeled tabs):** Long-term, merge basic weekly metrics and 7-day Hermes insights into a single `ParentWeeklyDigest` with explicit `window_start` / `window_end` and consistent Monday–Sunday (or rolling-7-day) semantics across Web and Flutter.
- **Weekly AI narrative (optional Premium enhancement):** Currently "AI Weekly Insights" is deterministic counts only (`hermes_insights_service.py` makes zero LLM calls). If a narrative weekly summary is desired, add an explicit `POST /api/hermes/summary/weekly/{child_id}` with its own persisted doc rather than overloading the daily summary endpoint.
- **Server-side TTS option:** For consistent Hindi/Marathi pronunciation across low-end Android devices, evaluate an optional cached server TTS endpoint later; keep client TTS as the zero-cost default.
- **Keep Premium enforcement server-side:** Never rely on hidden/disabled buttons for security — retain `FeatureGatingService.require(...)` on every Premium endpoint and verify entitlements on app resume / after payment verification (`PAR-14`).
