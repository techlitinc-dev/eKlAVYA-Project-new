# Parent Module — AI Insights (Diagnostic AI Evaluation, Priority Topics, Hermes Flags & Actionable Recommendations)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent AI Insights (Per-Test Gemini Evaluation, Strengths/Weaknesses & Study Strategy, Priority Topics, Hermes Attention Flags & Weekly Insights) |
| **Persona** | Parent (read-only consumer of AI-generated & rule-based insights for linked children); Student (shares `AnalyticsReportViewer` & `AiInsightsCard`) |
| **Module ID** | `PAR-11` |
| **Priority** | **P1** (**Gemini failure stores an empty `ai_insights` object instead of `null`, silently hiding the Flutter card & blocking Web/Flutter `/insights` fallback** `PAR11-GAP-01`; **Priority Topics include 100%-accuracy topics, use hardcoded action items & drop Gemini `recommendations`** `PAR11-GAP-02`; **no longitudinal/cross-test Parent AI insights** `PAR11-GAP-04`; **inconsistent AI entitlement policy & AI-vs-rule-based labeling confusion** `PAR11-GAP-03`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-06` (`06_PARENT_PERFORMANCE_ANALYTICS.md` — report viewer & `PAR06-GAP-*`), `PAR-07` (test → report handoff), `PAR-08` (`08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md` — daily briefing & 7-day Hermes insights), `PAR-09` (`PAR09-GAP-04` attention-flag actions), `PAR-10` (syllabus mastery), `PAR-12` (`12_PARENT_STUDY_SCHEDULE.md` — `ScheduleGeneratePage` CTA), `PAR-14` (subscription plans), `STU-11` (`11_STUDENT_TEST_RESULTS_AND_ANALYTICS.md` — `STU11-GAP-01..07` shared analytics pipeline defects), `STU-16` (Hermes) |
| **Current implementation status** | **Backend:** `AnalyticsService` generates per-test Gemini insights via `GeminiAnalyticsService` with retries, **returning `None` on failure**; however `AnalyticsReportBuilder._build_ai_insights_section(None)` writes an **empty `AIInsightsSection()` object** (`PAR11-GAP-01`), `_build_priority_topics` includes strong topics & hardcodes action items while Gemini-powered `recommendations` is dropped on read (`PAR11-GAP-02`), `GET /{id}/insights` never regenerates missing insights, and **per-test AI insights have no Premium gate** (`STU11-GAP-05`). Hermes parent flags & weekly counts are **deterministic (no LLM)** · **Web:** `ParentResultsViewerPage.tsx` + `AnalyticsReportViewer` + `AiInsightsCard` render real insights and an *"AI Insights Unavailable"* empty card, **but `if (!report.ai_insights)` is false for empty objects** (`PAR11-GAP-01`), enrichment errors are silently swallowed, and `Try Again` reloads the whole page · **Flutter:** Shared `AnalyticsReportViewer`, `AiInsightsCard` & `PriorityTopicsList` exist, **but `report.aiInsights == null` is false for empty objects → card collapses to `SizedBox.shrink()` with zero explanation or retry** (`PAR11-GAP-01`), `/weak-topics` is fetched redundantly, and insight action items are static text with no practice/Hermes deep links (`PAR11-GAP-05`) |
| **Source files analysed** | `Backend/routers/{analytics_router,hermes_router}.py`, `Backend/services/{analytics_service,analytics_report_builder,gemini_analytics_service,hermes_insights_service,hermes_summary_service,parent_dashboard_service,feature_gating_service}.py`, `Backend/models/analytics_models.py`, `Backend/data/subscription_plans.json`, `Frontend_Website/src/pages/parent/ParentResultsViewerPage.tsx`, `Frontend_Website/src/components/analytics/{AnalyticsReportViewer,AiInsightsCard,PriorityTopicsList}.tsx`, `Frontend_Website/src/App.tsx`, `Android_App/lib/features/analytics/{data/dto/analytics_dtos.dart,presentation/providers/analytics_providers.dart,presentation/widgets/{analytics_report_viewer,ai_insights_card,priority_topics_list}.dart}`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Translate raw scores and activity logs into **plain-language, actionable guidance** for parents:
  1. **Per-Test AI Evaluation (Gemini):** Overall diagnostic assessment, observed strengths, areas needing intervention, learning/test-taking patterns, and a recommended study strategy.
  2. **Priority Focus Areas:** Ranked weak topics with current accuracy → target accuracy, estimated study hours, and concrete action items that seed the Personalized Study Plan (`PAR-12`).
  3. **Ongoing Monitoring Insights:** Attention flags (`inactive_48h`, `streak_at_risk`, `concept_wall_active`), weekly concerns, and daily/weekly summaries (`PAR-08`) that tell parents **where to intervene this week**.
- **Who uses it:** Authenticated parents with linked children (strictly read-only).
- **Expected outcome:**
  - Parents can **distinguish AI-generated insights from deterministic rule-based alerts**, and see honest empty/error states when Gemini is unavailable (never silent blank spaces).
  - Priority topics contain **only genuine weak areas** with topic-specific actions and one-tap remediation links (practice, Hermes revision, or study plan).
  - Parents get **longitudinal insights** across multiple tests ("improving in X, still struggling with Y") rather than isolated per-test snapshots.

---

## C. Existing Application Analysis

### C.1 Per-Test AI Insight Pipeline & the Empty-Object Bug (`PAR11-GAP-01`)

1. **Generation (`analytics_service.py:267-395, 583-660`):**
   - Triggered automatically in a background thread after `POST /api/diagnostic-test/{test_id}/submit` (`PAR-07`) or manually via `POST /api/analytics/generate` (`include_ai_insights=True`).
   - `_generate_ai_insights` calls `GeminiAnalyticsService.generate_analytics` (up to `gemini_max_retries=3`, inner `max_retries=2`, blocking `time.sleep(2 ** retry_count)` — `STU11-GAP-01/02`).
   - **On failure (outage, missing `GOOGLE_API_KEY`, invalid JSON):** returns **`None`** (`:656-660`) so quantitative grading still succeeds.
2. **Storage bug (`PAR11-GAP-01`):**
   - `AnalyticsReportBuilder._build_ai_insights_section(None)` (`analytics_report_builder.py:485-491`) does **not** return `None` — it returns **`AIInsightsSection()`**, an object with `strengths: []`, `weaknesses: []`, `learning_patterns: []`, `overall_assessment: ""`, `study_strategy: ""`.
   - `_store_report` (`analytics_service.py:699`) persists this **empty object** into `analytics_reports/{analytics_id}.ai_insights`.
   - On read, `get_analytics` (`:745`) validates `AnalyticsReport(**report_dict)` (`models/analytics_models.py:824`: `ai_insights: Optional[AnalyticsInsights]`). Because the stored value is a dict (not `None`), Pydantic constructs a **non-null, empty `AnalyticsInsights` instance**!
3. **Client impact (`PAR11-GAP-01`):**
   - **Flutter (`analytics_report_viewer.dart:30-34`):**
     ```dart
     final insightsAsync = analyticsId.isNotEmpty && report.aiInsights == null
         ? ref.watch(reportInsightsProvider(analyticsId)) : null;
     ```
     `report.aiInsights == null` is **`false`** (empty object!) → `/insights` is **never fetched**. `AiInsightsCard` (`ai_insights_card.dart:21, 24-30`) computes `hasContent == false` and returns **`SizedBox.shrink()`** — **the AI Insights section silently disappears** with no message, no loading indicator, and no Retry.
   - **Web (`ParentResultsViewerPage.tsx:102`):** `if (!report.ai_insights)` is **`false`** in JavaScript (empty object is truthy) → `/insights` is **never fetched**. `AiInsightsCard.tsx:57-71` renders a static *"AI Insights Unavailable — AI insights are currently not available for this assessment."* card with **no Retry button** and no distinction between "still generating", "Gemini outage", or "Free plan".
   - **`GET /api/analytics/{analytics_id}/insights` (`analytics_router.py:532-594`):** Merely returns `report.ai_insights` from the same stored document (`:564`). It only raises `404` if `insights is None` (`:566`) — which **never happens** for empty-object docs — and **never regenerates** missing insights on demand.

### C.2 Priority Topics & Dropped Gemini Recommendations (`PAR11-GAP-02`)

- **Topic collection (`analytics_report_builder.py:418-483`):** `_build_topic_analysis` appends **every topic** from `score_result`, including topics with **100% accuracy**.
- **Priority ranking (`:570-620`):** `_build_priority_topics` computes an urgency score for **all** topics and slices `[:max_topics]` **without filtering out strong topics** (unlike `_build_recommendations` at `:536`, which filters `t.accuracy < 60`).
  - **Consequence:** On a short 15-question diagnostic (5 topics/subject), high-scoring topics can appear in `priority_topics` with:
    - Hardcoded `reason`: `"Current accuracy is 95.0% in Physics."` (`:616`)
    - Hardcoded `action_items`: `["Review fundamental concepts of X", "Practice 25 problems in X"]` (`:617`)
  - **`ai_insights` is never consulted** in `_build_priority_topics`.
- **Dropped Gemini recommendations:**
  - `_build_recommendations` (`:527-568`) **does** filter `accuracy < 60` and uses `_get_action_items(..., ai_insights)` (splitting Gemini's weakness recommendation into up to 3 steps, `:840-861`).
  - However, `models.analytics_models.AnalyticsReport` (`analytics_models.py:788-836`) has **no `recommendations` field**, so `get_analytics` (`AnalyticsReport(**report_dict)`) **silently drops it** on every read! Neither Flutter's `AnalyticsReport` DTO (`analytics_dtos.dart:398-440`) nor Web's `AnalyticsReportViewer` exposes it.

### C.3 AI vs. Rule-Based Insights & Entitlement Policy (`PAR11-GAP-03`)

| Surface | How it is produced | Uses Gemini? | Backend gate today | Plan marketing (`subscription_plans.json`) |
|---|---|---|---|---|
| Per-test `ai_insights` (`AnalyticsReport`) | LLM qualitative evaluation | **Yes** | **None** (`STU11-GAP-05`) — no entitlement key exists for it | Free: "Basic analytics" · Premium: "Advanced AI analytics" |
| `priority_topics` / `topic_analysis` | Deterministic accuracy/urgency formulas + hardcoded templates | **No** | Same as report (Free) | Basic analytics |
| Daily Parent Briefing (`/api/hermes/summary/*`) | LLM synthesis (+ static template on quiet days) | **Yes** (except quiet days) | Premium `hermes_daily_summary` | Premium: "Daily parent summaries in local language" |
| AI Weekly Insights (`/api/hermes/parent/weekly`) | Deterministic 7-day sums of `hermes_usage` + mastery % | **No** | Premium `hermes_weekly_report` | Premium: "Weekly parent reports" |
| Attention flags (`/api/hermes/parent/overview`) | Rule-based (`inactive_48h`, `streak_at_risk`, `concept_wall_active`) | **No** | **Free** (Parent role) | Not listed explicitly |
| Weekly `areas_of_concern` (`/api/parent/reports/weekly/{id}`) | Rule-based `if` thresholds (`attendance < 70`, `avg < 60`, hours drop) — **currently broken (`PAR08-GAP-01`)** | **No** | **Free** | Basic analytics |
| Score / Rank prediction (`/api/hermes/score-prediction`, `/api/ai-hub/rank/predict`) | Deterministic mastery heuristic / admissions predictor | **No** | Premium `hermes_score_prediction` / `ai_rank_prediction` | Premium |

- **Confirmed inconsistency (`PAR11-GAP-03`):** There is **no entitlement key** for per-test Gemini `ai_insights`, so Free accounts consume Gemini tokens on every test while deterministic 7-day Hermes counts are paywalled as "AI Weekly Insights". UI labels (`ParentPortal.tsx:1719` "AI Weekly Insights", `:1697` "Areas of Concern (Backend Service Alerts)") blur the line between AI-generated text and deterministic counters/thresholds.

### C.4 Fragmented & Non-Longitudinal Insights (`PAR11-GAP-04`, `PAR11-GAP-05`, `PAR11-GAP-06`)

- **No cross-test AI insights (`PAR11-GAP-04`):** Every insight is scoped to **one test** (`AnalyticsReport.ai_insights`) or **one day** (`daily_summaries`). Nothing detects recurring weak topics across attempts ("Rotational Motion <50% in 3 consecutive tests"), improvement trajectories, or exam-readiness trends. Web `ParentPortal.tsx` `Areas of Concern` is rule-based on dead collections (`PAR08-GAP-01`), and Flutter Dashboard shows raw flag banners (`PAR09-GAP-04`).
- **Static action items (`PAR11-GAP-05`):** `PriorityTopicsList` (`priority_topics_list.dart:216-253`) and Web `PriorityTopicsList.tsx` render `action_items` as **non-interactive checkboxes** — a parent cannot tap *"Practice Rotational Motion"*, *"Revise with Hermes"*, or *"Add to Study Plan"* from the insight card. Only a generic page-level `Generate Personalized Study Plan →` CTA exists (`ParentResultsViewerPage.tsx:256-268` → `/parent/schedule/generate/:childId?analyticsId=...`, verified route `App.tsx:317`; Flutter `_ParentReportDetailView` → `PAR-12`).
- **Silent errors & redundant fetches (`PAR11-GAP-06`):**
  - Flutter `AnalyticsReportViewer` (`:37-41`) calls `/weak-topics` on **every** report view even when `report.priorityTopics` is already populated (`STU11-GAP-07`), and `.asData?.value` silently drops loading/error states (`403`, `500`, offline).
  - Web `ParentResultsViewerPage.tsx:108-110, 120-122` catches all enrichment errors silently (`catch {}`), and `:365` implements `Try Again` via `window.location.reload()`.
  - Web `ParentPortal.tsx` insight/concern panels use dark `bg-slate-900` / `bg-slate-950` styling.

### C.5 Target Parent AI Insights Architecture

```mermaid
flowchart TD
    subgraph Inputs["Verified Student Evidence"]
        T["Diagnostic / CBT Reports<br/>(analytics_reports)"]
        M["Syllabus Mastery & Walls<br/>(micro_states)"]
        A["All-Source Daily Activity<br/>(PAR09 ActivityAggregationService)"]
    end

    subgraph Engine["Insight Engine (FastAPI)"]
        Q["Quantitative Rules<br/>(weak topics <60%, recurring gaps,<br/>subject deltas across attempts)"]
        G["Gemini Qualitative Layer<br/>(per-test evaluation +<br/>multi-test parent synthesis)"]
        E{"Entitlement Check<br/>[FIX PAR11-GAP-03]<br/>explicit insight entitlement keys"}
        ST["Persist insights_status:<br/>ready | generating | unavailable | locked<br/>[FIX PAR11-GAP-01: null when absent]"]
    end

    subgraph UI["Parent AI Insights (Web & Flutter)"]
        C1["Per-Test AI Evaluation Card<br/>(honest empty / retry / locked state)"]
        C2["Recurring Weak Topics &<br/>Cross-Test Trend Insights [FIX PAR11-GAP-04]"]
        C3["Priority Topic Action Cards<br/>[Practice] [Ask Hermes] [Add to Plan]<br/>[FIX PAR11-GAP-05]"]
    end

    T & M & A --> Q
    Q --> E
    E -->|Entitled| G --> ST
    E -->|Not entitled| ST
    ST --> C1 & C2 & C3
```

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission / Entitlement | Known gaps |
|---|---|---|---|---|---|---|---|
| Per-Test AI Evaluation | Overall assessment, strengths, weaknesses, learning patterns & study strategy | Open a completed test report (`/parent/results/detail/:id`) | Real Gemini insights when available; explicit Generating / Unavailable + Retry / Locked state otherwise | **Broken fallback & empty UX (P1)** | `AnalyticsReport.ai_insights`, `GET /api/analytics/{id}/insights` | Currently ungated (`STU11-GAP-05`); marketed Premium | Empty object stored on Gemini failure hides Flutter card & blocks fallback (`PAR11-GAP-01`); no regeneration endpoint |
| Subject & Topic AI Recommendations | Per-subject & per-topic qualitative recommendation | View Subject Analysis & Topic Table | Gemini recommendation when topic matches; honest generic tip otherwise | Partially implemented | `SubjectAnalysis.ai_insights`, `TopicAnalysis.recommendation` | Same as report | Exact string match `weakness.topic == topic` (`analytics_report_builder.py:794`) misses paraphrased LLM topic names |
| Priority Focus Areas | Ranked weak topics with accuracy target, est. hours & action items | View `PriorityTopicsList` on report | Only genuinely weak topics (<60–70%), with topic-specific AI action items | **Broken relevance & dropped AI actions (P1)** | `AnalyticsReport.priority_topics`, `GET /{id}/weak-topics` | Free / same as report | Includes 100%-accuracy topics; hardcoded reason/action items; Gemini `recommendations` dropped (`PAR11-GAP-02`) |
| Remediation Deep Links | Act on an insight directly (practice topic, ask Hermes, add to plan) | Tap an action item / topic card | Opens targeted practice, Hermes chat scoped to topic, or pre-filled study plan | **Not implemented (P2)** | Existing practice/Hermes/schedule routes (requires topic/micro-topic mapping) | Parent (navigates child context) | Action items are static text checkboxes (`PAR11-GAP-05`); SHA1 topic-ID mismatch (`STU16-GAP-03`) blocks Hermes deep link until fixed |
| Attention & Monitoring Flags | Inactivity, streak-at-risk & Concept Wall alerts | View Dashboard / Insights feed | Accurate rule-based alerts with working navigation | Partially implemented (P1) | `GET /api/hermes/parent/overview` | Free (Parent role) | Hermes-only activity check, false Daily Dose copy & no-op CTAs (`PAR09-GAP-04`); not labeled as rule-based (`PAR11-GAP-03`) |
| Daily & Weekly AI Summaries | Plain-language daily briefing + 7-day activity insights | View `Weekly Report & Daily Parent Briefings` | Daily Gemini briefing + honest 7-day activity metrics | Partially implemented (P1) | `/api/hermes/summary/*`, `/api/hermes/parent/weekly` | Premium (`hermes_daily_summary`, `hermes_weekly_report`) | See `PAR08-GAP-01..09` (no force refresh, ignores tests, deterministic weekly mislabeled "AI") |
| Longitudinal / Cross-Test AI Insights | Multi-test improvement, recurring weak areas & readiness trends | Open `Insights` tab / Trends view | AI + quantitative synthesis across last N tests with cited test dates | **Not implemented (P1)** | **Not implemented** (can combine sorted `/api/analytics/student/{id}` + new synthesis endpoint) | Proposed Premium (`ai_longitudinal_insights`) | Absent on backend, Web & Flutter (`PAR11-GAP-04`); blocked by unsorted history (`PAR06-GAP-04`) |

---

## E. Screen-by-Screen Documentation

### E.1 Report Detail — AI Evaluation & Priority Topics (`/parent/results/detail/:analyticsId`)
*(Existing: Flutter `_ParentReportDetailView` + `AnalyticsReportViewer`; Web `ParentResultsViewerPage.tsx` + `AnalyticsReportViewer`.)*

1. **Screen name & purpose:** Display quantitative test results alongside qualitative AI evaluation and prioritized, actionable weak topics for the selected child.
2. **Entry point:** `ParentResultsPage` history card, `TestStatusDetailSheet` → `View results` (after `PAR07-GAP-01` fix), deep link `/parent/results/detail/{analyticsId}`.
3. **Navigation destinations:**
   - Back → `/parent/results?child_id={report.overview.studentId}`.
   - `Generate Personalized Study Plan` → `/parent/schedule/generate/{childId}?analyticsId={analyticsId}` (`PAR-12`).
   - Per-topic actions (`PAR11-GAP-05`): `Practice Topic` → targeted practice/CBT setup (`PAR-06` / `STU-08`), `Revise in Hermes` → child Hermes context / parent guidance sheet (`PAR-11`/`STU-16`), `View Study Progress` → `/parent/progress?child_id=` (`PAR-10`).
4. **UI layout (Light Lavender Luxury):**
   - Quantitative sections first (Overview, Charts, Subject Cards, Topic Table — `PAR-06`).
   - **`AiInsightsCard` states (fix `PAR11-GAP-01`):**
     - **Ready:** Header `AI Evaluation & Insights` + subtitle *"Generated by Gemini from this test's answers · {generated_at}"*; Overall Assessment callout; Recommended Study Strategy box; 2-column Strengths / Areas Needing Intervention grid (topic, subject badge, reason, recommendation); Learning Patterns bullet list.
     - **Loading (`insights_status == "generating"` or `/insights` in flight):** Shimmer card *"Preparing AI evaluation…"* (quantitative sections remain interactive).
     - **Unavailable (`ai_insights` null/empty & not generating):** *"AI evaluation is unavailable for this test"* + explanation (*"The AI provider didn't respond when this report was created. Your scores and topic analysis above are complete."*) + **`Retry AI Evaluation`** button (calls proposed `POST /api/analytics/{id}/insights/regenerate`).
     - **Locked (if product gates AI insights under Premium, `PAR11-GAP-03`):** *"Advanced AI evaluation is a Premium feature"* + `View Plans` CTA.
   - **`PriorityTopicsList` (fix `PAR11-GAP-02`, `PAR11-GAP-05`):**
     - Section title `Priority Focus Areas` + subtitle *"Topics below 60% accuracy, ranked by exam impact"*.
     - Each card: topic, subject, priority pill, `{currentAccuracy}% → {targetAccuracy}% target`, `≈X h`, specific reason, 2–3 concrete action items, and action buttons: **`Practice Topic`**, **`Add to Study Plan`** (or included in bottom sticky CTA).
5. **Buttons & actions:** Back, Retry AI Evaluation, per-topic Practice / Add to Plan, sticky `Generate Personalized Study Plan`.
6. **Forms & validation rules:** Read-only; no parent editing of AI insights.
7. **Loading / empty / error / success states:**
   - Full report skeleton on initial load.
   - `/insights` or `/weak-topics` failure (`403`/`500`/offline): non-blocking inline section error with `Retry` — never silently swallowed (`PAR11-GAP-06`).
   - Zero weak topics (all topics ≥80%): *"No critical weak areas in this test — strong performance across all assessed topics!"* (never pad the list with 95%-accuracy "priority" topics, `PAR11-GAP-02`).
   - Success: real AI text + real weak topics with working remediation actions.
8. **Responsive & accessibility:**
   - Phone: single-column strengths/weaknesses stack; sticky bottom CTA above safe-area inset.
   - Tablet (`≥900 dp`): 2-column strengths/weaknesses grid; priority topic cards in 2-column grid.
   - `Semantics(liveRegion: true)` when AI evaluation finishes loading; priority badges include text (`HIGH`/`MEDIUM`/`LOW`); ≥48 dp action buttons.
9. **API calls triggered:**
   - `GET /api/analytics/{analyticsId}` (primary).
   - `GET /api/analytics/{analyticsId}/insights` — **only** when `report.aiInsights` is null/empty and status is not `generating` (fix `PAR11-GAP-01`).
   - `GET /api/analytics/{analyticsId}/weak-topics` — **only** when `report.priorityTopics` is empty (fix `PAR11-GAP-06`, `STU11-GAP-07`).
   - **PROPOSED:** `POST /api/analytics/{analyticsId}/insights/regenerate` (Parent/Student retry after Gemini outage).
10. **Permissions:** Student self or linked Parent (`verify_user_access_to_student`).

### E.2 Proposed Parent `AI Insights` Feed / Longitudinal View (`/parent/insights?child_id={childId}`)
*(Not implemented today — target for `PAR11-GAP-04`. Can live as a tab on `ChildStudyProgressPage` (`PAR-10`) or `ParentResultsPage` (`PAR-06`) to avoid navigation bloat.)*

1. **Purpose:** Consolidate what the AI and monitoring rules have learned about the child across recent weeks and tests.
2. **Entry point:** Parent Dashboard → `AI Insights` card / `View All Insights`; Weekly Report & Daily Parent Briefings → `View Trends & Insights`.
3. **UI layout:**
   - **This Week's Top Takeaways (3 cards):**
     - `Improving`: e.g. *"Physics accuracy rose from 48% → 67% across the last 2 diagnostics (Dec 8 → Dec 14)."*
     - `Needs Attention`: e.g. *"Rotational Motion scored <50% in 2 consecutive tests — 4 priority questions missed."*
     - `Recommended Parent Action`: from latest daily briefing + open Concept Walls.
   - **Recurring Weak Topics table:** Topic, Subject, Attempts below 60%, Latest accuracy, Trend (`↑` / `↓` / `→`), `Open in Study Plan`.
   - **Chronological Insight Feed:** Dated entries (Daily Briefing action, Test AI Assessment summary, Concept Wall raised/cleared, Weekly concern) with source badges (`AI` vs `Auto-alert`) — clearly distinguishing Gemini text from rule-based flags (`PAR11-GAP-03`).
4. **States & permissions:** Loading skeleton; empty state *"Insights will appear after your child's first diagnostic test or Hermes session."*; `403`/offline error with Retry; linked Parent JWT only.

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. Parents can only read insights belonging to linked children.

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/analytics/{analytics_id}` | Student self / linked Parent (`verify_user_access_to_student`) | Path: `analytics_id*` | — | `200` → `AnalyticsReport` (**`ai_insights` is `{}` empty object on Gemini failure, not `null` — `PAR11-GAP-01`; `recommendations` dropped — `PAR11-GAP-02`**) | `401`, `403`, `404`, `500` | Report detail & AI Evaluation | Full-page `ErrorState` + Retry |
| `GET` | `/api/analytics/{analytics_id}/insights` | Student self / linked Parent | Path: `analytics_id*` | — | `200` → `AnalyticsInsights` (**returns stored empty object; never regenerates** — `PAR11-GAP-01`) | `401`, `403`, `404` (report or `ai_insights is None`), `500` | Optional insights fallback | Treat empty `overall_assessment` + empty lists as unavailable (`PAR11-GAP-01`) |
| `GET` | `/api/analytics/{analytics_id}/weak-topics` | Student self / linked Parent | Path: `analytics_id*` | — | `200` → `List[PriorityTopic]` filtered to `priority == "HIGH"` (**may still include high-accuracy topics** — `PAR11-GAP-02`) | `401`, `403`, `404`, `500` | `PriorityTopicsList` | Inline section error + Retry; skip fetch if `report.priorityTopics` non-empty |
| `POST` | `/api/analytics/generate` | Student self / linked Parent | Body `AnalyticsRequest` | `{ test_id*, student_id*, answers*, include_ai_insights=true, use_cache=true }` | `202` → `AnalyticsResponse` (**synchronous** `STU11-GAP-01`; degrades to empty `ai_insights` on Gemini failure) | `400`, `401`, `403`, `404`, `422`, `500` | Student post-submit / parent report open | Parent UI does not trigger manually |
| `GET` | `/api/hermes/parent/overview` | **Parent role only** + linked child (**Free**) | Query: `child_id?` | — | `200` → `ParentOverview` (`attention_flags`, `locked_topics`, `counts`, `completion_pct`) | `401`, `403`, `500` | Monitoring flags | See `PAR09-GAP-03/04` |
| `GET` | `/api/hermes/parent/weekly` | **Parent role only** + linked child (**Premium `hermes_weekly_report`**) | Query: `child_id?`, `date?` | — | `200` → `ParentWeeklyReport` (**deterministic counts, no LLM**) | `401`, `403`, `422`, `500` | AI Weekly Insights (`PAR-08`) | `403` → Premium upsell |
| `GET` / `POST` | `/api/hermes/summary/{child_id}`, `/summary/generate/{child_id}` | Student self / linked Parent (**Premium `hermes_daily_summary`**) | Path/Query `date?`, `audience=parent` | Optional `{ date? }` | `200` → `SummaryResponse` (`text`, `recommended_parent_action`) | `401`, `403`, `404`, `503` | Daily briefing insights (`PAR-08`) | See `PAR08-GAP-02/03` |
| `POST` | `/api/analytics/{analytics_id}/insights/regenerate` | — | — | — | **PROPOSED — NOT IMPLEMENTED** (regenerate missing `ai_insights` from stored `submitted_answers` + `sections`) | — | `Retry AI Evaluation` button | Until implemented, show honest unavailable copy without dead Retry |

### Actual JSON Schemas

**`AnalyticsInsights` (`Backend/models/analytics_models.py:484-525`) — populated:**
```json
{
  "strengths": [
    {"topic": "Kinematics", "subject": "Physics", "accuracy": 90.0, "reason": "Consistent accuracy on formula-based questions", "recommendation": "Maintain with weekly mixed practice"}
  ],
  "weaknesses": [
    {"topic": "Rotational Motion", "subject": "Physics", "accuracy": 25.0, "reason": "Difficulty applying moment of inertia theorems", "priority": "HIGH", "estimated_study_hours": 6.0, "recommendation": "Revise parallel-axis theorem and solve 15 PYQs. Focus on free-body diagrams."}
  ],
  "learning_patterns": ["Strong in direct formula substitution; loses marks on multi-step numerical reasoning"],
  "overall_assessment": "Solid foundation in Mechanics basics, but rotational dynamics needs structured revision.",
  "study_strategy": "Allocate 6 hours over the next 4 days to Rotational Motion, starting with parallel-axis derivations and followed by 15 previous-year questions."
}
```

**`ai_insights` stored on Gemini failure today (`PAR11-GAP-01`):**
```json
{
  "strengths": [],
  "weaknesses": [],
  "learning_patterns": [],
  "overall_assessment": "",
  "study_strategy": ""
}
```
*(This **non-null empty object** is why `!report.ai_insights` and `report.aiInsights == null` both fail to detect missing insights.)*

**`PriorityTopic` (`Backend/models/analytics_models.py:688-740`):**
```json
{
  "topic": "Rotational Motion",
  "subject": "Physics",
  "priority": "HIGH",
  "reason": "Current accuracy is 25.0% in Physics.",
  "estimated_hours": 6.0,
  "current_accuracy": 25.0,
  "target_accuracy": 80.0,
  "action_items": [
    "Review fundamental concepts of Rotational Motion",
    "Practice 25 problems in Rotational Motion"
  ]
}
```
*(Note: `reason` and `action_items` are currently hardcoded templates from `_build_priority_topics` — `PAR11-GAP-02`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client access; all reads/writes go through FastAPI with `verify_user_access_to_student`.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `analytics_reports` | `analytics_{test_id}_{student_id}_{epoch}` | `analytics_id`, `overview`, `subject_analysis[]`, `topic_analysis[]`, **`ai_insights` (map — empty strings/lists when Gemini fails)**, `priority_topics[]` (top 10, includes strong topics), **`recommendations[]` (stored by builder, dropped by `get_analytics` model!)**, `visualization_data`, `metadata`, `generated_at`, `created_at` | Written by `AnalyticsService._store_report`; read by `get_analytics`, `/insights`, `/weak-topics` | **Empty-object `ai_insights` (`PAR11-GAP-01`)**; **`recommendations` dropped by response model (`PAR11-GAP-02`)**; unsorted history (`PAR06-GAP-04`) |
| `diagnostic_tests` | `{test_id}` | `sections[].questions[]` (with `correct_answer`), `submitted_answers`, `results`, `analytics_id` | Source for regenerating missing AI insights on demand | Contains answer keys — must never be exposed to Parent/Student clients (`PAR07-GAP-02`) |
| `hermes_usage` / `micro_states` / `hermes_gamification` | `{child_id}_{date}` / `{child_id}/topics/{id}` / `{child_id}` | Activity counters, topic mastery/walls, streaks/badges | Read by `HermesInsightsService` for flags & weekly insights | Deterministic only; Hermes-only activity (`PAR08-GAP-03`, `PAR09-GAP-04`) |
| `daily_summaries` | `{child_id}_{YYYY-MM-DD}` | `parent_version`, `student_version`, `recommended_parent_action`, `quiet_day`, `mock` | Written once per day (`PAR-08`) | Single-day scope; no longitudinal synthesis (`PAR11-GAP-04`) |
| `plan_overrides` / `subscriptions` | `{plan_id}` / `{uid}` | Plan entitlements & active subscription | Read by `FeatureGatingService` | **No entitlement key exists for per-test `ai_insights` (`PAR11-GAP-03`)** |

- **Local device state (Flutter):** `analyticsReportProvider`, `reportInsightsProvider`, and `reportWeakTopicsProvider` are `FutureProvider.autoDispose.family` (in-memory only). `AnalyticsLocalDataSource` (`SharedPreferences`) caches Student-side processing state; Parent report views have no disk cache.

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR11-GAP-01`–`04`):**
  1. **Fix missing-insight representation & add regeneration (`PAR11-GAP-01`):**
     - In `AnalyticsReportBuilder._build_ai_insights_section`, return `None` (and type `ai_insights: Optional[AIInsightsSection] = None`) when `ai_insights` is `None` or has no content — never persist an empty object.
     - In `AnalyticsService._generate_ai_insights` / `metadata`, record `insights_status: "ready" | "unavailable"` and a non-sensitive `insights_error_reason` (e.g. `"provider_unavailable"`).
     - Add `POST /api/analytics/{analytics_id}/insights/regenerate` (authorized via `verify_user_access_to_student`, subject to the entitlement policy in `PAR11-GAP-03`) that rebuilds context from stored `submitted_answers` + `sections`, calls Gemini once, updates `analytics_reports/{id}.ai_insights`, and returns `200`/`503` honestly.
     - Make `GET /{id}/insights` return `404` when `ai_insights` is `None` **or empty** (`not insights.overall_assessment and not insights.strengths and not insights.weaknesses`).
  2. **Fix Priority Topics & expose Gemini recommendations (`PAR11-GAP-02`):**
     - Filter `_build_priority_topics` to weak topics only (`accuracy < 60`, or `< MASTERY_THRESHOLD`); return `[]` when all topics are strong.
     - Merge `_build_recommendations`'s AI-derived `action_items` into `priority_topics` (or add `recommendations: List[RecommendationItem]` to `models.analytics_models.AnalyticsReport` so it survives `get_analytics` re-parsing).
     - Match Gemini weaknesses to topics **case-insensitively and by normalized subject+topic** rather than exact case-sensitive string equality (`:794, 809, 849`).
  3. **Define an explicit AI entitlement matrix (`PAR11-GAP-03`):**
     - Product decision required: either (a) keep per-test `ai_insights` **Free** for all diagnostic tests and add `"ai_test_insights": true` to both Free and Premium in `subscription_plans.json` (updating Premium marketing copy to emphasize daily/weekly briefings, score/rank prediction & longitudinal insights), or (b) add `"ai_test_insights": false` to Free / `true` to Premium and enforce `gating.require(child_id, "ai_test_insights")` in `generate_analytics` / `/insights` / `/regenerate`.
     - Label deterministic surfaces honestly in API/UI (`source: "ai" | "rule_based"` on insight feed items; rename "AI Weekly Insights" → "Weekly Activity & Mastery Insights" unless a Gemini weekly narrative is added).
  4. **Add longitudinal Parent insights (`PAR11-GAP-04`):**
     - Once `PAR06-GAP-04` (sorted, paginated history) is fixed, add `GET /api/analytics/student/{child_id}/insights/summary?limit=5` that computes deterministic cross-test deltas (subject accuracy trend, topics `<60%` in ≥2 consecutive tests, mastery change) and optionally caches a Gemini-written 3-bullet parent synthesis (`source: "ai"`).
- **Flutter DTOs, providers & widgets (`PAR11-GAP-01`–`06`):**
  - Add `hasAiInsights` helper on `AnalyticsInsights` (`overallAssessment.isNotEmpty || studyStrategy.isNotEmpty || strengths.isNotEmpty || weaknesses.isNotEmpty || learningPatterns.isNotEmpty`).
  - In `AnalyticsReportViewer`, treat empty `report.aiInsights` as missing (`report.aiInsights?.hasContent == true`), show an `AiInsightsLoadingCard` while `reportInsightsProvider` is loading, and render `AiInsightsUnavailableCard` with `Retry` on empty/`AsyncError` — never `SizedBox.shrink()`.
  - Only watch `reportWeakTopicsProvider(analyticsId)` when `report.priorityTopics.isEmpty` (fix `STU11-GAP-07`).
  - Add `recommendations` / enriched `actionItems` to `AnalyticsReport` DTO; add per-topic **`Practice Topic`** and **`Add to Study Plan`** buttons on `_PriorityTopicCard` (deep-linking only after `STU16-GAP-03` topic-ID mapping is fixed for Hermes).
  - Build the longitudinal insights section/tab (§E.2) once the backend summary endpoint exists.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend missing-insight fix (P1):** Store `ai_insights: null` (not `{}`) when Gemini fails; return `404` from `/insights` for empty insights; add `POST /{id}/insights/regenerate` (`PAR11-GAP-01`) | Missing AI evaluations are detectable and retryable without re-taking the test | `PAR-07`, `STU-11` |
| 2 | **Backend priority & recommendations fix (P1):** Filter priority topics to genuine weak areas; preserve Gemini action items / `recommendations` in `AnalyticsReport`; normalize topic matching (`PAR11-GAP-02`) | Only weak topics listed, with specific AI action items | Step 1 |
| 3 | **Product & backend entitlement matrix (P2):** Add explicit `ai_test_insights` flag (Free or Premium per owner decision) and enforce consistently; tag insight sources `ai` vs `rule_based` (`PAR11-GAP-03`) | Predictable gating and honest AI vs. auto-alert labels | Step 1, `PAR-14` |
| 4 | **Backend longitudinal insights (P1):** Fix history sort/pagination (`PAR06-GAP-04`); add `GET /api/analytics/student/{id}/insights/summary` computing recurring weak topics & subject deltas (`PAR11-GAP-04`) | Cross-test parent insights grounded in real attempts | Step 1, `PAR-06` |
| 5 | **Flutter viewer resilience & actions:** Add `hasContent` check, loading/unavailable+Retry card, conditional `/weak-topics` fetch, typed `recommendations`, and per-topic Practice / Add-to-Plan actions (`PAR11-GAP-01`–`06`) | No silent blank AI card; actionable weak-topic cards | Steps 1–3, `STU16-GAP-03` for Hermes links |
| 6 | **Flutter & Web longitudinal UI:** Render Top Takeaways, Recurring Weak Topics & sourced Insight Feed; replace Web `window.location.reload()` retry with refetch (`PAR11-GAP-04`, `PAR11-GAP-06`) | Unified parent AI insight experience on Web & Flutter | Steps 4–5 |
| 7 | **Theme & full test matrix (§J):** Light Lavender styling on Web insight/concern panels; run isolated Free/Premium, Gemini-up/down & multi-test tests | All §J criteria pass | Steps 1–6, Phase 5 theme |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Gemini times out / returns invalid JSON during diagnostic analytics generation | **Missing-insight representation (P1)** | `analytics_reports/{id}.ai_insights` is `null` (not `{}`); Flutter shows *"AI evaluation unavailable"* + Retry (not a blank gap); Web shows unavailable card + working Retry (`PAR11-GAP-01`) |
| Parent taps `Retry AI Evaluation` on a report whose initial Gemini call failed | **Regeneration (P1)** | `POST /{id}/insights/regenerate` calls Gemini, updates `ai_insights`, and renders the evaluation without re-taking the test; a second outage returns `503` and keeps quantitative sections intact |
| Legacy report already stored with empty `ai_insights: {strengths: [], ...}` | **Backward compatibility (P1)** | Both Web & Flutter detect empty content, call `/insights` (gets `404`), and show the unavailable/retry state (`PAR11-GAP-01`) |
| Student scores 100% on 2 topics and 25% on 1 topic in a short test | **Priority relevance (P1)** | `priority_topics` contains **only** the 25% topic (plus any other `<60%` topics) — never the 100% topics; action items come from Gemini when available (`PAR11-GAP-02`) |
| Student scores ≥85% on every topic | **Zero weak areas** | `priority_topics` is `[]`; UI shows *"No critical weak areas in this test"* instead of padding with strong topics |
| Free vs. Premium account views per-test AI insights, daily briefing & weekly Hermes insights | **Entitlement consistency (P2)** | Behavior matches the explicit `subscription_plans.json` matrix (`ai_test_insights`, `hermes_daily_summary`, `hermes_weekly_report`); UI distinguishes `AI` text from `Auto-alert` rules (`PAR11-GAP-03`) |
| Child has 3 diagnostics over 3 weeks (Physics 45% → 58% → 70%; Rotational Motion <50% in all 3) | **Longitudinal insights (P1)** | Insights summary flags Physics `+25 pts` improvement and Rotational Motion as a 3-test recurring weak area, citing real test IDs/dates (`PAR11-GAP-04`) |
| Tap `Practice Topic` / `Add to Study Plan` on a Priority Topic card | **Actionability (P2)** | Opens the relevant practice flow or pre-selects the topic in study-plan generation (`PAR-12`); no dead checkboxes (`PAR11-GAP-05`) |
| `/weak-topics` returns `500` while `report.priorityTopics` is already populated | **Redundant fetch regression (P3)** | No `/weak-topics` request is fired; report renders from embedded `priorityTopics` (`PAR11-GAP-06`) |
| Parent A opens `/api/analytics/{Child_B_report}/insights` or `/weak-topics` | **BOLA / RBAC** | `403 Forbidden`; no insight text or weak topics leaked |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | Strengths/weaknesses stack cleanly on phone; semantic announcement on AI load; no dark `slate-900` panels on Web |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR11-GAP-01 (P1 — Gemini failure stores an empty `ai_insights` object, silently hiding Flutter's card and blocking `/insights` fallback):**
   - **Evidence:** `AnalyticsService._generate_ai_insights` returns `None` after retries (`analytics_service.py:656-660`), but `AnalyticsReportBuilder._build_ai_insights_section(None)` returns `AIInsightsSection()` (`analytics_report_builder.py:490-491`), persisted as an object (`analytics_service.py:699`) and re-parsed as a non-null `AnalyticsInsights` (`analytics_models.py:824`). Consequently:
     - Flutter `analytics_report_viewer.dart:30` (`report.aiInsights == null`) is `false` → skips `/insights`; `AiInsightsCard` (`ai_insights_card.dart:21, 30`) returns `SizedBox.shrink()`.
     - Web `ParentResultsViewerPage.tsx:102` (`if (!report.ai_insights)`) is `false` → skips `/insights`; `AiInsightsCard.tsx:57-71` shows a static message with no Retry.
     - `GET /{id}/insights` (`analytics_router.py:564-571`) only checks `is None` and never regenerates.
   - **Impact:** Whenever Gemini is unavailable, parents get no explanation on Flutter and no recovery path on either platform.
2. **PAR11-GAP-02 (P1 — Priority Topics include strong topics, hardcode action items & drop Gemini `recommendations`):**
   - **Evidence:** `_build_topic_analysis` includes all topics (`analytics_report_builder.py:428-481`); `_build_priority_topics` (`:579-618`) slices top N without filtering accuracy, hardcodes `reason` and `action_items`, and ignores `ai_insights`. `_build_recommendations` (`:527-568`) filters `<60%` and uses Gemini action items (`:840-861`), but `models.analytics_models.AnalyticsReport` (`analytics_models.py:788-836`) lacks a `recommendations` field, so `get_analytics` (`analytics_service.py:745`) drops it on read.
   - **Impact:** High-scoring topics can be labeled "High Priority Focus Areas", and Gemini's tailored action steps never reach parents.
3. **PAR11-GAP-03 (P2 — Inconsistent AI entitlement policy & AI-vs-rule-based labeling confusion):**
   - **Evidence:** Per-test Gemini `ai_insights` run without `FeatureGatingService` (`STU11-GAP-05`) and have no key in `subscription_plans.json`, while deterministic `/api/hermes/parent/weekly` is Premium-gated (`hermes_weekly_report`) and marketed as "AI Weekly Insights" (`ParentPortal.tsx:1719`). Rule-based `areas_of_concern` (`ParentPortal.tsx:1697`) and attention flags are not labeled as automated rules.
   - **Impact:** Unclear value proposition for Premium, uncontrolled Gemini spend on Free accounts, and confusion over what is AI-generated.
4. **PAR11-GAP-04 (P1 — No longitudinal / cross-test Parent AI insights & fragmented surfaces):**
   - **Evidence:** AI insights exist only per-test (`AnalyticsReport.ai_insights`) or per-day (`daily_summaries`). No endpoint or UI synthesizes trends across attempts or recurring weak topics; Web `Areas of Concern` reads dead collections (`PAR08-GAP-01`), and Flutter has no consolidated insight feed.
   - **Impact:** Parents must open individual reports and manually compare scores to spot persistent problems.
5. **PAR11-GAP-05 (P2 — Insight action items are static text without remediation deep links):**
   - **Evidence:** `priority_topics_list.dart:216-253` and Web `PriorityTopicsList.tsx` render `action_items` as non-interactive rows; only a generic bottom `Generate Personalized Study Plan` CTA exists (`ParentResultsViewerPage.tsx:256-268`). Hermes topic deep links are also blocked by `STU16-GAP-03`.
   - **Impact:** Parents read recommendations but cannot act on a specific weak topic in one tap.
6. **PAR11-GAP-06 (P3 — Silent error swallowing, redundant `/weak-topics` fetch, full-page reload retry & dark Web styling):**
   - **Evidence:** Flutter `AnalyticsReportViewer` (`:37-41`) always fetches `/weak-topics` (`STU11-GAP-07`) and drops errors via `.asData?.value`; Web `ParentResultsViewerPage.tsx:108-122` silently catches all enrichment errors and `:365` retries via `window.location.reload()`; `ParentPortal.tsx` insight panels use `bg-slate-900` / `bg-slate-950`.
   - **Impact:** Unnecessary network calls, invisible failures, jarring full-page reloads, and inconsistent theming.

### Recommendations (Not Confirmed Bugs)
- **Cache per-test insights immutably, version longitudinal insights:** Per-test evaluations should be generated once and cached permanently (with explicit regeneration on failure), while longitudinal summaries can be keyed by `(child_id, latest_analytics_id)` so they only recompute when a new test completes.
- **Parent-friendly prompt framing:** When adding longitudinal synthesis, prompt Gemini to address the parent directly ("Your child...", "This week, focus on..."), cite specific test dates, avoid shaming language, and cap length (~150 words) with 3 concrete home-support actions.
- **Unify topic identifiers across analytics & Hermes:** Adopt a shared canonical `topic_id` (resolving `STU16-GAP-03`) so Priority Topic cards can deep-link directly into Hermes revision, targeted PYQ practice, and study-plan tasks without fragile name matching.
