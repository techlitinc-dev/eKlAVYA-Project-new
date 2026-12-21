# Parent Module — Performance Analytics (Test Trends, Subject & Topic Accuracy, Percentiles & Shared Report Viewer)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Performance Analytics (`ParentResultsPage` History & Detail, `AnalyticsReportViewer`, Trends & Peer Benchmarks) |
| **Persona** | Parent (strictly read-only analytics for linked children); Student (shares `AnalyticsReportViewer` & `/api/analytics/*` read endpoints) |
| **Module ID** | `PAR-06` |
| **Priority** | **P1** (Parent history cards show **"Score pending" & no date** due to nested `overview.*` / `generated_at` mismatch `PAR06-GAP-01`; **history unsorted & truncated before offset** `PAR06-GAP-04`; **no multi-test trend analytics** `PAR06-GAP-07`; **"Percentile" is a 6-band score lookup, not cohort-relative** `PAR06-GAP-02`; **`/analytics/test/{id}` is a `[]` stub** `PAR06-GAP-03`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md` — recent score & weak areas), `PAR-05` (`05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` — subject focus), `PAR-07` (`07_PARENT_TEST_RESULTS.md` — test list & entry points), `PAR-08` (weekly report & briefings), `PAR-12` (`Generate Personalized Study Plan` CTA), `STU-11` (`11_STUDENT_TEST_RESULTS_AND_ANALYTICS.md` — shared viewer & backend fixes) |
| **Current implementation status** | **Backend:** `POST /api/analytics/generate` (sync despite `202`), `GET /{analytics_id}`, `/student/{id}` (with legacy backfill), `/{id}/insights`, `/{id}/weak-topics` exist, but **history applies `.limit()` without `order_by` or Python sort** (`PAR06-GAP-04`), **percentile is a 6-band lookup** (`PAR06-GAP-02`), and **`/test/{test_id}` returns hardcoded `[]`** (`PAR06-GAP-03`) · **Web:** `ParentResultsViewerPage.tsx` + `ParentPortal.tsx` overview cards (no multi-test trend chart) · **Flutter:** `ParentResultsPage` (history + detail + `Generate Personalized Study Plan` CTA) and shared `AnalyticsReportViewer` (`OverviewCard`, `SubjectAnalysisCard`, `TopicAnalysisTable`, `AiInsightsCard`, `PriorityTopicsList`) exist, but **history cards miss nested score/date** (`PAR06-GAP-01`), **`visualization_data` is parsed but never rendered** (`PAR06-GAP-06`), **no trend view exists** (`PAR06-GAP-07`), **offline banner claims nonexistent disk cache** (`PAR06-GAP-05`), and **dark `Colors.white*` styles remain** (`PAR06-GAP-08`) |
| **Source files analysed** | `Backend/routers/{analytics_router,student_dashboard_router}.py`, `Backend/services/{analytics_service,analytics_report_builder,performance_analyzer,score_calculator}.py`, `Backend/models/analytics_models.py`, `Frontend_Website/src/pages/parent/ParentResultsViewerPage.tsx`, `Frontend_Website/src/components/analytics/{OverviewCard,SubjectAnalysisCard,PriorityTopicsList,AiInsightsCard}.tsx`, `Android_App/lib/features/parent/presentation/pages/parent_results_page.dart`, `Android_App/lib/features/parent/data/datasources/parent_remote_data_source.dart`, `Android_App/lib/features/analytics/{data/datasources/analytics_remote_data_source.dart,data/dto/analytics_dtos.dart,data/repositories/analytics_repository_impl.dart,presentation/providers/analytics_providers.dart,presentation/widgets/{analytics_report_viewer,overview_card,subject_analysis_card,topic_analysis_table,ai_insights_card,priority_topics_list}.dart}`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Helps parents understand **how their child is performing academically over time** — overall scores and accuracy, subject-by-subject strengths and weaknesses, granular topic accuracy vs. benchmarks, AI-generated study insights, high-priority weak topics, and progress trends across diagnostic tests.
- **Who uses it:** Authenticated parents (Free and Premium — basic analytics are **Free**; Premium gates apply to AI daily/weekly briefings, score prediction, and similar-question generation, **not** to viewing existing analytics reports).
- **Expected outcome:** Parents see accurate score/date summaries in history, honest labels on estimated percentiles, meaningful charts and multi-test trends, and a one-tap path from weak areas to a personalized study plan — all strictly scoped to their own linked children.

---

## C. Existing Application Analysis

### C.1 Backend Analytics Surface (`analytics_router.py`, `analytics_service.py`)
- **Ownership (`verify_user_access_to_student(current_user, student_id)`):** Allows Student self or linked Parent (`403` otherwise). `ParentResultsPage` never triggers generation (`parent_results_page.dart:108`).
- **`GET /api/analytics/student/{student_id}?limit=10&offset=0` (`analytics_router.py:353-428`, `analytics_service.py:893-952`):**
  1. Calls `_backfill_reports_from_results(student_id)` (`line 919`) — synchronously scans completed diagnostic submissions and creates missing `analytics_reports` docs for legacy tests on **every read**.
  2. Queries `analytics_reports.where("overview.student_id", "==", student_id).limit(limit)` (`lines 923-927`) — **no `order_by`**.
  3. Parses each doc into `AnalyticsReport` (injecting `analytics_id = doc.id` if absent) and appends to `reports`.
  4. **Confirmed P1 (`PAR06-GAP-04`):** `get_student_analytics` **never sorts `reports`** (returns Firestore doc-ID order — and since IDs look like `analytics_{test_id}_{student_id}_{epoch}`, doc-ID order groups alphabetically by `test_id`, not by date!). Worse, `.limit(limit)` is applied **in Firestore before any sort or offset**, and the router then slices `reports = reports[offset:]` (`analytics_router.py:412-413`) — so once a student has >`limit` reports, newer reports can be permanently invisible and `offset >= limit` always returns `[]`.
- **`GET /api/analytics/{analytics_id}` (`analytics_router.py:278-351`, `analytics_service.py:717-757`):** Returns full `AnalyticsReport` (`analytics_id`, `overview`, `subject_analysis[]`, `topic_analysis[]`, `ai_insights?`, `priority_topics[]`, `visualization_data`, `metadata`, `generated_at`).
- **`GET /api/analytics/{analytics_id}/insights` & `/{analytics_id}/weak-topics` (`lines 515-673`):** Return `AnalyticsInsights` and `List[PriorityTopic]` (HIGH priority) extracted from the stored report.
- **Confirmed P2 (`PAR06-GAP-02`) — Percentile is a 6-band lookup (`analytics_report_builder.py:723-737`):**
  ```python
  def _estimate_percentile(self, percentage: float) -> float:
      if percentage >= 90: return 95.0
      elif percentage >= 80: return 85.0
      elif percentage >= 70: return 70.0
      elif percentage >= 60: return 55.0
      elif percentage >= 50: return 40.0
      else: return 25.0
  ```
  - A score of **5%** and a score of **49%** both yield **`25.0 %ile`**; **90%** and **99.9%** both yield **`95.0 %ile`**.
  - Yet `OverviewCard` (`overview_card.dart:63-68`) and web `OverviewCard.tsx:193-201` display it as plain **`Percentile: X %ile`** with no estimate disclaimer, leading parents to believe it reflects cohort rank.
- **Confirmed P2 (`PAR06-GAP-03`) — `/api/analytics/test/{test_id}` is a stub (`analytics_router.py:472-500`):**
  - Blocks students (`403`), then literally executes `reports = []  # This would be implemented in the service` and returns `[]`.
  - **No real test-wide rank, cohort size, topper score, or peer comparison exists** (`student_dashboard_router.py:369` `/compare/percentile` is a separate legacy surface).

### C.2 Existing Flutter Implementation
- **`ParentResultsPage` (`/parent/results?child_id=&analyticsId=` and `/parent/results/detail/:analyticsId`, `parent_results_page.dart`):**
  - `ParentResultsController` (`lines 57-97`): fetches `_parentRepo.getStudentAnalytics(childId)` → returns **untyped `List<Map<String, dynamic>>`** (`parent_remote_data_source.dart:192-203`).
  - **Confirmed P1 (`PAR06-GAP-01`) — `_AnalyticsSummaryCard` (`lines 316-402`):**
    - `title = analytics['title'] ?? analytics['test_name'] ?? analytics['exam_type'] ?? 'Diagnostic Test'`
    - `score = analytics['score'] ?? analytics['percentage'] ?? analytics['total_score']`
    - `date = analytics['created_at'] ?? analytics['date'] ?? analytics['completed_at']`
    - **Mismatch with actual `AnalyticsReport` JSON:** Score and percentage live at **`overview.total_score` / `overview.percentage`**; exam type at **`overview.exam_type`**; timestamp at **`generated_at`** (or `metadata`).
    - **Impact:** Every history card renders generic *"Diagnostic Test"*, **"Score pending"**, and **no date**! Even when top-level `percentage` exists (e.g., legacy backfilled docs), it prints `Score: 68.5` **without a `%` sign or `/ maxScore`**.
  - **Confirmed P2 (`PAR06-GAP-05`):** `_OfflineResultsBanner` (`line 302`) claims *"Showing last cached results"*, but `ParentResultsController` has **no disk cache** (only in-memory `state.results`); `isOffline` merely distinguishes network errors on refresh.
  - `_ParentReportDetailView` (`lines 156-207`): watches `analyticsReportProvider(analyticsId)`, renders `AnalyticsReportViewer(report: report)`, and shows a bottom **`Generate Personalized Study Plan`** button → `context.push('/parent/schedule/generate/{report.overview.studentId}?analyticsId={report.analyticsId}')` (`PAR-12`).
- **Shared `AnalyticsReportViewer` (`analytics_report_viewer.dart:15-84`):**
  - Renders: `OverviewCard` → `SubjectAnalysisCard` per subject → `TopicAnalysisTable` → `AiInsightsCard` (fetches `/insights` if `report.aiInsights == null`) → `PriorityTopicsList` (fetches `/weak-topics`, falls back to `report.priorityTopics`).
  - **Confirmed P2 (`PAR06-GAP-06`):** `AnalyticsReportDto.visualizationData` (`analytics_dtos.dart:428-429`) is parsed from backend chart data **but never rendered** by `AnalyticsReportViewer`.
  - **Confirmed P1 (`PAR06-GAP-07`):** **No multi-test trend analytics exist** on web or Flutter — no score/accuracy trend line, no subject improvement/decline comparison across tests, and no topic-level progress delta between attempts. Parents must open each report individually to guess progress.
- **Confirmed P3 (`PAR06-GAP-08`) — Dark styling in `parent_results_page.dart`:** `Colors.white`, `Colors.white38/54/70`, `Colors.amber` (`lines 273, 298-303, 353-394`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Analytics History List | Browse all completed diagnostic reports newest-first with score, % & date | Open `Test & Diagnostic Results` | Typed summaries showing real exam title, `score / maxScore (%)`, and generation date; paginated | **Broken summary & pagination (P1)** | `GET /api/analytics/student/{id}` | Student self / linked Parent | Cards read top-level keys → "Score pending" & no date (`PAR06-GAP-01`); backend unsorted & limits before offset (`PAR06-GAP-04`) |
| Report Detail Viewer | View full overview, subject cards, topic table, AI insights & priority topics | Tap a history card | Complete read-only report with working Back & `Generate Study Plan` CTA | Mostly implemented | `GET /api/analytics/{id}`, `/insights`, `/weak-topics` | Student self / linked Parent | No percentile-estimate disclaimer (`PAR06-GAP-02`); dark styles in parent wrapper (`PAR06-GAP-08`) |
| Score & Accuracy Charts | Visual subject comparison & accuracy/score distribution from `visualization_data` | View report detail | Bar/radar/donut charts rendered from real report data | **Parsed but not rendered (P2)** | `AnalyticsReport.visualization_data` | Student self / linked Parent | `AnalyticsReportViewer` ignores `visualizationData` (`PAR06-GAP-06`) |
| Multi-Test Performance Trends | Track score %, accuracy & subject mastery across attempts; detect improving/declining topics | Open `Trends` tab on Academic Overview / Results | Chronological line/bar charts + topic delta between latest & previous test | **Not implemented (P1)** | Client-side from `/student/{id}` (once sorted) or proposed `/trends` endpoint | Linked Parent | Absent on both web & Flutter (`PAR06-GAP-07`); blocked by unsorted/truncated history (`PAR06-GAP-04`) |
| Percentile & Peer Benchmark | Show estimated percentile honestly + real cohort rank when available | View overview card | Explicit *"Estimated from score band"* label; real cohort rank only when test-wide data exists | **Misleading label / stub backend (P2)** | `_estimate_percentile`; `/api/analytics/test/{test_id}` | Parent/Admin for test-wide | 6-band lookup presented as Percentile (`PAR06-GAP-02`); test endpoint returns `[]` (`PAR06-GAP-03`) |
| Generate Study Plan from Report | Convert report's weak topics into a 14-day study schedule | Tap `Generate Personalized Study Plan` | Opens schedule generator pre-selecting this `analyticsId` | Fully implemented (navigation) | `POST /api/schedule/generate` (`PAR-12`) | Parent (linked child) | Subject to `STU-15` schedule backend fixes |
| Offline Viewing | Read previously loaded analytics without network | Open Results offline | Honest cached/in-memory state with last-synced time | Partially implemented (P2) | Client cache | Parent | Claims disk cache that doesn't exist (`PAR06-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentResultsPage` — History & Trends (`/parent/results?child_id={childId}`)
1. **Screen name & purpose:** Read-only list of the selected child's diagnostic test reports with score/% summaries, dates, and a **Trends** view across attempts.
2. **Entry point:**
   - Parent Dashboard → `View Results` (**use `AppRoutes.parentResultsChildPath(activeChildId)`** — fix `PAR02-GAP-04`).
   - Academic Overview → `View Weak-Topic Analysis`.
3. **Navigation destinations:**
   - Tap report card → `/parent/results/detail/{analyticsId}` (`_ParentReportDetailView`).
   - `Trends` tab → trend charts on the same screen (or `/parent/results/trends?child_id=`).
   - Back → `/parent/dashboard` (or Academic Overview).
4. **UI layout (Light Lavender Luxury):**
   - Header: child name + segmented control **`Reports`** | **`Trends`**.
   - **Reports tab:**
     - Summary strip: `Tests taken: N` • `Latest: X%` • `Best: Y%` • `Avg accuracy: Z%` (computed from loaded typed reports).
     - Typed `_AnalyticsSummaryCard` list:
       - Title: `{examType display name}` + test date (`DD MMM YYYY`).
       - Score: **`{totalScore} / {maxScore}`** + `{percentage.toStringAsFixed(1)}%` pill.
       - Accuracy & attempted count subtitle; chevron affordance.
   - **Trends tab (`PAR06-GAP-07`):**
     - `Score % Over Time` line chart (chronological `generated_at` ascending).
     - `Accuracy % Over Time` line/bar chart.
     - `Subject Progress` grouped bars (previous test vs. latest test per subject, with `+X%` / `-X%` delta chips).
     - `Topic Watchlist`: topics still `<50%` across the last 2 tests (persistent weak areas) vs. newly improved topics (`+20%` or more).
5. **Buttons & actions:** Segmented `Reports`/`Trends`, pull-to-refresh, refresh icon, card tap, `Load More` (cursor/offset pagination once backend fixed).
6. **Forms & validation:** None (read-only).
7. **Loading state:** 3-card `SkeletonLoader` on initial load; bottom loader on `Load More`.
8. **Empty state:**
   - 0 reports: *"No diagnostic test results yet — results will appear here once your child completes diagnostic tests."*
   - 1 report on Trends tab: *"Take one more diagnostic test to see progress trends."* (never draw a fake flat trend from one point).
9. **Error state:**
   - Load failure with empty list → `ErrorState('Unable to load results', message, onRetry)`.
   - Refresh failure with existing items → honest banner *"Couldn't refresh — showing results from {lastSyncedTime}"* (only claim "cached" if actually persisted to disk, fix `PAR06-GAP-05`).
   - `403` → *"You don't have access to this student's results."*
10. **Success state:** Cards display real `{totalScore}/{maxScore}`, `{percentage}%`, and `generated_at` date (fix `PAR06-GAP-01`); Trends tab plots real chronological data.
11. **Responsive & accessibility:**
    - Phone: single column; charts horizontally scrollable or full-width with touch tooltips.
    - Tablet (`≥900 dp`): 2-column report grid; side-by-side trend charts.
    - Charts include a semantic summary (`Semantics(label: 'Score improved from 62 percent to 74 percent across 3 tests')`) and an accessible data-table fallback.
12. **API calls triggered:**
    - `GET /api/analytics/student/{childId}?limit=20&offset=0` (parsed into typed `List<AnalyticsReport>` or lightweight `AnalyticsSummaryDto` — fix `PAR06-GAP-01`, `PAR06-GAP-05`).
    - (Optional scale optimization) `GET /api/analytics/student/{childId}/trends` — **PROPOSED — NOT IMPLEMENTED** if server-side aggregation is preferred.
13. **Permissions:** Linked Parent JWT (or Student self); backend `verify_user_access_to_student` enforces ownership.

### E.2 `ParentResultsPage` — Report Detail (`/parent/results/detail/:analyticsId`)
1. **Screen name & purpose:** `_ParentReportDetailView` — full read-only analytics report for one test attempt.
2. **Entry point:** Tap history card or deep link `/parent/results/detail/{analyticsId}`.
3. **Navigation destinations:**
   - Back → `/parent/results?child_id={report.overview.studentId}`.
   - Bottom sticky CTA **`Generate Personalized Study Plan`** → `/parent/schedule/generate/{report.overview.studentId}?analyticsId={analyticsId}` (`PAR-12`).
4. **UI layout (extends `AnalyticsReportViewer`):**
   - **Overview section:** `ResultCard` (`percentage`, `totalScore / maxScore`, `examType`, `generatedAt`) + `Performance Breakdown` (`Accuracy`, `Percentile` **with `(estimated)` badge & info tooltip**, `Time Taken`, `Attempted / Correct / Incorrect / Unattempted`).
   - **Charts section (fix `PAR06-GAP-06`):** Render `report.visualizationData` (subject score/accuracy bar chart & topic distribution) using Light Lavender chart palette (`#A78BFA`, `#6D45C6`, `#EADFFF`).
   - **Subject Analysis cards:** Score/max, %, accuracy, attempted/correct/incorrect, strengths & weaknesses.
   - **Topic Analysis table:** Topic, subject, accuracy, priority pill (`HIGH`/`MEDIUM`/`LOW`), estimated hours, recommendation.
   - **AI Insights card:** Strengths, weaknesses, learning patterns, overall assessment, study strategy.
   - **Priority Topics list:** High-priority weak topics with action items.
   - **Sticky bottom bar:** `Generate Personalized Study Plan` gradient button (Parent role only; hidden for Student self-view).
5. **Loading / empty / error / success:**
   - Skeleton cards while `analyticsReportProvider(analyticsId)` loads.
   - `404`/`403` → `ErrorState('Analysis not found', ...)` with Back / Retry (never show another child's report).
   - Missing `aiInsights` → non-blocking section loader; `503`/error on `/insights` → *"AI insights unavailable for this report"* while keeping quantitative charts visible.
6. **API calls triggered:** `GET /api/analytics/{analyticsId}`; conditionally `GET /{id}/insights` and `GET /{id}/weak-topics`.
7. **Permissions:** Student self or linked Parent (`verify_user_access_to_student` on backend).

### E.3 Analytics History & Trends Flow

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/results)
    participant C as ParentResultsController
    participant API as FastAPI /api/analytics
    participant SVC as AnalyticsService
    participant FS as Firestore (analytics_reports)

    P->>C: loadResults(childId)
    C->>API: GET /api/analytics/student/{childId}?limit=20&offset=0 (Parent JWT)
    API->>API: verify_user_access_to_student(parent, childId)
    Note over SVC: [FIX PAR06-GAP-04] Query ALL matching IDs (or order_by generated_at desc<br/>with composite index), sort by generated_at desc BEFORE limit/offset
    SVC->>FS: analytics_reports.where("overview.student_id", "==", childId)
    Note over SVC: Run legacy backfill only when missing results detected (not heavy write-on-read every call)
    API-->>C: 200 List<AnalyticsReport> (newest first, typed!)
    Note over C: [FIX PAR06-GAP-01] Read overview.totalScore, overview.maxScore,<br/>overview.percentage, overview.examType, generatedAt
    C-->>P: Reports tab (real score/max, %, date) + Trends tab (chronological charts [FIX PAR06-GAP-07])
    P->>API: GET /api/analytics/{analyticsId}
    API-->>P: Full AnalyticsReport (incl. visualization_data [FIX PAR06-GAP-06])
    Note over P: OverviewCard shows "Estimated Percentile" tooltip [FIX PAR06-GAP-02]
    P->>API: POST /api/schedule/generate { student_id, analytics_id, ... } (via CTA)
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/analytics/student/{student_id}` | Student self / linked Parent (`verify_user_access_to_student`) | Path: `student_id`; Query: `limit` (default 10), `offset` (default 0) | `200` → `List[AnalyticsReport]` (docstring says newest-first; **currently unsorted & pre-limited `PAR06-GAP-04`**) | `401`, `403`, `500` | History list & Trends tab | `ErrorState` + Retry; typed parsing |
| `GET` | `/api/analytics/{analytics_id}` | Student self / linked Parent | Path: `analytics_id` | `200` → `AnalyticsReport` | `401`, `403`, `404`, `500` | Report Detail | `ErrorState` + Retry/Back |
| `GET` | `/api/analytics/{analytics_id}/insights` | Student self / linked Parent | Path: `analytics_id` | `200` → `AnalyticsInsights { strengths[], weaknesses[], learning_patterns[], overall_assessment, study_strategy }` | `401`, `403`, `404`, `500` | `AiInsightsCard` | Non-blocking section message |
| `GET` | `/api/analytics/{analytics_id}/weak-topics` | Student self / linked Parent | Path: `analytics_id` | `200` → `List[PriorityTopic]` | `401`, `403`, `404`, `500` | `PriorityTopicsList` | Fall back to `report.priorityTopics` |
| `POST` | `/api/analytics/generate` | Student self / linked Parent (Parent UI never calls) | `{ test_id*, student_id*, answers*, include_ai_insights=true, use_cache=true }` | **`202`** → `AnalyticsResponse` (**computed synchronously on backend**, `STU-11`) | `400`, `401`, `403`, `404`, `422`, `500` | Student post-submit only | Timeout/retry handling |
| `GET` | `/api/analytics/test/{test_id}` | Parent / SuperAdmin (**Student `403`**) | Query: `limit` (1..100, default 50) | **Stub: always `200` → `[]`** (`analytics_router.py:485`) | `401`, `403`, `500` | Peer benchmark (not wired) | Do not use until implemented (`PAR06-GAP-03`) |
| `GET` | `/api/student/compare/percentile` | Legacy student router | — | Legacy peer comparison | `401`, `403` | Unused | Do not adopt without verifying data source |

### Actual JSON Schemas (`AnalyticsReport` — `Backend/models/analytics_models.py:788+`)

```json
{
  "analytics_id": "analytics_test_123_child_456_1797331500",
  "overview": {
    "test_id": "test_123",
    "student_id": "child_456",
    "exam_type": "JEE_MAIN",
    "total_score": 186,
    "max_score": 300,
    "total_marks": 186,
    "max_marks": 300,
    "percentage": 62.0,
    "percentile": 55.0,
    "accuracy": 64.3,
    "time_taken": 5400,
    "total_questions": 75,
    "attempted": 70,
    "correct": 45,
    "incorrect": 25,
    "unattempted": 5
  },
  "subject_analysis": [
    {
      "subject": "Physics",
      "score": 58,
      "max_score": 100,
      "percentage": 58.0,
      "accuracy": 60.0,
      "total_questions": 25,
      "attempted": 24,
      "correct": 14,
      "incorrect": 10,
      "strengths": ["Kinematics"],
      "weaknesses": ["Rotational Motion"],
      "top_topics": [],
      "weak_topics": ["Rotational Motion"]
    }
  ],
  "topic_analysis": [
    {
      "topic": "Rotational Motion",
      "subject": "Physics",
      "accuracy": 25.0,
      "total_questions": 4,
      "correct": 1,
      "incorrect": 3,
      "priority": "HIGH",
      "estimated_hours": 12.0,
      "recommendation": "Review fundamental concepts and practice problems",
      "performance_level": "weak",
      "gap_from_benchmark": -55.0
    }
  ],
  "ai_insights": {
    "strengths": [{"topic": "Kinematics", "reason": "Consistent high accuracy"}],
    "weaknesses": [{"topic": "Rotational Motion", "priority": "HIGH", "estimated_hours": 12.0}],
    "learning_patterns": ["Strong in formula-based direct questions"],
    "overall_assessment": "Good foundation but needs work on advanced topics",
    "study_strategy": "Allocate 12 hours to Rotational Motion this week"
  },
  "priority_topics": [
    {
      "topic": "Rotational Motion",
      "subject": "Physics",
      "priority": "HIGH",
      "reason": "Very low accuracy (25%) with high exam weightage",
      "estimated_hours": 12.0,
      "current_accuracy": 25.0,
      "target_accuracy": 80.0,
      "action_items": ["Revise moment of inertia", "Solve 20 PYQs"]
    }
  ],
  "visualization_data": {},
  "metadata": {},
  "generated_at": "2026-12-15T13:00:00Z"
}
```
*(Notice `overview.percentile: 55.0` is simply the `percentage >= 60? 55 : ...` band — here `62% → 55.0`, **not** a cohort rank.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client access; all reads/writes go through FastAPI Admin SDK.
- **Collections:**

| Collection | Document ID | Fields read | Ownership & consumers | Known issues |
|---|---|---|---|---|
| `analytics_reports` | `analytics_{test_id}_{student_id}_{epoch}` (or doc ID) | `analytics_id`, `overview{ test_id, student_id, exam_type, total_score, max_score, percentage, percentile, accuracy, time_taken, attempted, correct, incorrect, unattempted }`, `subject_analysis[]`, `topic_analysis[]`, `ai_insights`, `priority_topics[]`, `visualization_data`, `metadata`, `generated_at` | `overview.student_id` → child; read by Student self & linked Parent | Queried with `.where("overview.student_id", "==", uid).limit(n)` **without `order_by`** and never sorted in Python (`PAR06-GAP-04`); single-field dot-path query needs no composite index unless adding `order_by("generated_at")` (which **will** require a composite index `(overview.student_id ASC, generated_at DESC)` in `firestore.indexes.json`, `GAP-10`) |
| `analytics` (legacy fallback) | `{analytics_id}` | Same shape | Read by `schedule_service` / `parent_dashboard_service` | `AnalyticsService.get_student_analytics` only queries `analytics_reports`, not `analytics` |
| `diagnostic_tests` / `test_submissions` | `{test_id}` / `{submission_id}` | `status`, section aggregates, `student_id` | Scanned by `_backfill_reports_from_results(student_id)` on every history GET | Write-on-read latency on every history request (`PAR06-GAP-07`); legacy submissions lack per-question answers so backfilled topic analysis is limited (`analytics_service.py:765-767`) |
- **Local device state (Flutter):**
  - `analyticsReportProvider` / `reportInsightsProvider` / `reportWeakTopicsProvider` (Riverpod `FutureProvider.autoDispose.family`) cache parsed reports in memory.
  - `ParentResultsController` holds raw `List<Map<String, dynamic>>` in memory only (non-autoDispose `.family(childId)`); **no disk persistence** despite offline banner copy (`PAR06-GAP-05`).

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR06-GAP-02`–`04`, `PAR06-GAP-07`):**
  1. **Fix history ordering & pagination:** In `AnalyticsService.get_student_analytics`, remove `.limit(limit)` before sorting; sort parsed reports by `generated_at` (fallback `metadata.generated_at` / doc epoch) descending **before** slicing `[offset : offset + limit]` — or use `.order_by("generated_at", direction=DESCENDING).limit(limit).offset(offset)` with the required composite index added to `firestore.indexes.json` (`GAP-10`). Avoid running `_backfill_reports_from_results` on every read (gate behind a per-student check or run on submission).
  2. **Label percentile honestly:** Rename API field or add `percentile_source: "score_band_estimate" | "cohort"` to `AnalyticsOverview`, and update UI copy to **"Estimated Percentile (score-band)"** until real cohort distributions exist (`PAR06-GAP-02`).
  3. **Implement or retire `/api/analytics/test/{test_id}`:** Either compute real cohort stats (`cohort_size`, `rank`, `topper_score`, `average_score`) restricted to Parent/Admin, or mark the endpoint deprecated so clients never show fabricated peer comparisons (`PAR06-GAP-03`).
- **Flutter typed history & summary cards (`PAR06-GAP-01`, `PAR05`/`PAR06-GAP-05`):**
  - Replace `ParentRepository.getStudentAnalytics` returning `List<Map<String, dynamic>>` with **`List<AnalyticsReport>`** (reuse `AnalyticsRemoteDataSource.getStudentHistory`, consolidating per `STU22-GAP-03`).
  - Update `_AnalyticsSummaryCard` to read `report.overview.examType`, `report.overview.totalScore`, `report.overview.maxScore`, `report.overview.percentage`, and `report.generatedAt` — displaying **`{totalScore} / {maxScore}`** and **`{percentage}%`** plus formatted date (`PAR06-GAP-01`).
  - Make `parentResultsControllerProvider` `autoDispose` and update offline copy to reflect in-memory state unless a real timestamped disk cache is added.
- **Render charts & add multi-test Trends (`PAR06-GAP-06`, `PAR06-GAP-07`):**
  - Add a `VisualizationCharts` widget in `AnalyticsReportViewer` that renders `report.visualizationData` (subject accuracy/score bars, topic distribution) with Light Lavender colors and semantic summaries.
  - Add a **`Trends` tab** on `ParentResultsPage` that sorts loaded reports by `generatedAt` ascending and plots:
    - Score % & Accuracy % line charts across attempts.
    - Previous-vs-latest subject accuracy grouped bars with delta chips.
    - Persistent weak topics (accuracy `<50%` in both of the last 2 attempts) vs. improved topics (`+20` percentage points).
    - Handle 0-report and 1-report states honestly (no fabricated trend lines).
- **Light Lavender re-theme (`PAR06-GAP-08`):**
  - Replace `Colors.white`, `Colors.white38/54/70`, and `Colors.amber` in `parent_results_page.dart` with `EklavyaColors.textPrimary`, `textSecondary`, and `warning` tokens.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P1):** Fix `get_student_analytics` to sort newest-first before limit/offset (in-memory sort before slice, or indexed `order_by` + composite index); reduce backfill write-on-read overhead | Chronological, fully paginated history (`PAR06-GAP-04`, `GAP-10`) | `PAR-01` |
| 2 | **Backend (P2):** Add explicit `percentile_source` / disclaimer; implement real cohort stats on `/analytics/test/{id}` or deprecate it | Honest percentile labeling & no stub peer data (`PAR06-GAP-02/03`) | Step 1 |
| 3 | **Flutter:** Type `ParentResultsPage` history as `List<AnalyticsReport>` (shared `AnalyticsRemoteDataSource`); fix `_AnalyticsSummaryCard` to read `overview.*` & `generatedAt` (`score/max` + `%` + date); make provider autoDispose & fix offline copy | Accurate history cards (`PAR06-GAP-01/05`, `STU22-GAP-03`) | Step 1 |
| 4 | **Flutter:** Render `report.visualizationData` charts in `AnalyticsReportViewer`; add `(estimated)` percentile badge + tooltip in `OverviewCard` | Visual charts & honest percentile UX (`PAR06-GAP-02/06`) | Step 2 |
| 5 | **Flutter:** Add `Reports | Trends` tabs on `ParentResultsPage` with chronological score/accuracy lines, subject deltas & persistent-weak-topic watchlist (handling 0/1-test states) | Multi-test trend analytics for parents (`PAR06-GAP-07`) | Step 3 |
| 6 | **Theme & a11y:** Replace dark `Colors.white*` styles in `parent_results_page.dart`; add chart semantic summaries & data-table fallback | Accessible Light Lavender analytics (`PAR06-GAP-08`) | Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Open `ParentResultsPage` for child with 3 completed tests (`186/300 = 62%`, etc.) | **History card regression (P1)** | Each card shows real exam title, **`186 / 300`** + **`62.0%`**, and real `generated_at` date — **never "Score pending"** (`PAR06-GAP-01`) |
| Child has 15 analytics reports; request `limit=10&offset=0` then `offset=10` | **Pagination & order (P1)** | Page 1 returns the **10 newest** reports sorted `generated_at` desc; page 2 returns the remaining 5 (no duplicates, no missing newest reports, no premature `[]`) (`PAR06-GAP-04`) |
| View report with `percentage = 62%` (`percentile = 55.0`) | **Percentile honesty (P2)** | UI labels it *"Estimated Percentile"* with explanation that it's derived from score band, not live cohort rank (`PAR06-GAP-02`) |
| Report contains `visualization_data` | **Charts (P2)** | Subject/accuracy charts render from real data with Light Lavender palette (`PAR06-GAP-06`) |
| Child has 3 tests (scores 50% → 62% → 71%; Physics 40% → 55% → 72%) | **Trends (P1)** | Trends tab plots 3 chronological points; Physics delta shows `+32 pts` vs. previous test (`PAR06-GAP-07`) |
| Child has 0 tests vs. 1 test | **Trends empty state** | 0 tests → empty results state; 1 test → report card shown + *"Take one more test to see trends"* (no fabricated trend) |
| Parent A requests `/api/analytics/student/{Child_of_B}` or `/api/analytics/{Child_B_report_id}` | **BOLA / RBAC** | `403 Forbidden`; no data returned |
| Student JWT calls `GET /api/analytics/test/{test_id}` | **Role gate** | `403 Forbidden` (Student cannot read test-wide reports) |
| Refresh history while offline after viewing online | **Offline honesty** | Existing in-memory items stay visible with honest *"Couldn't refresh"* copy; cold offline open shows retryable `Offline` state (no false disk-cache claim) (`PAR06-GAP-05`) |
| Tap `Generate Personalized Study Plan` on report detail | **Cross-module CTA** | Opens `/parent/schedule/generate/{report.overview.studentId}?analyticsId={id}` with that report pre-selected (`PAR-12`) |
| Phone `360×800` & tablet `1024×768`; TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | No `Colors.white*` leftovers; chart trends announced via semantic summary; no overflow |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR06-GAP-01 (P1 — Parent Results history cards show "Score pending" & no date):**
   - **Evidence:** `_AnalyticsSummaryCard` (`parent_results_page.dart:323-336`) reads top-level `title`/`test_name`/`exam_type`, `score`/`percentage`/`total_score`, and `created_at`/`date`/`completed_at` from raw maps, whereas `GET /api/analytics/student/{id}` returns `AnalyticsReport` objects nesting score/%/exam under `overview.*` and timestamp under `generated_at`.
   - **Impact:** Parents cannot see scores or dates in the history list; raw percentages are mislabeled `Score: X`.
2. **PAR06-GAP-02 (P2 — "Percentile" is a 6-band score lookup presented as cohort percentile):**
   - **Evidence:** `analytics_report_builder._estimate_percentile` (`lines 723-737`) maps score bands (`≥90→95`, `≥80→85`, `≥70→70`, `≥60→55`, `≥50→40`, `<50→25`); `OverviewCard` (`overview_card.dart:63-68`, web `OverviewCard.tsx:193-201`) displays plain `Percentile: X %ile` without disclaimer.
   - **Impact:** Misleading precision (5% and 49% both report `25.0 %ile`).
3. **PAR06-GAP-03 (P2 — `/api/analytics/test/{test_id}` is a hardcoded `[]` stub):**
   - **Evidence:** `analytics_router.py:482-500` literally assigns `reports = []` with comment *"Since it's not implemented, we'll simulate it"*.
   - **Impact:** No real test-wide rank, topper score, or peer comparison exists.
4. **PAR06-GAP-04 (P1 — Analytics history is unsorted and truncated before offset):**
   - **Evidence:** `AnalyticsService.get_student_analytics` (`analytics_service.py:922-948`) applies `.limit(limit)` in Firestore without `order_by` and never sorts in Python; `analytics_router.py:412-413` slices `reports[offset:]` afterward.
   - **Impact:** History is in doc-ID order (grouped by `test_id`, not newest-first), newer reports vanish beyond `limit`, and `offset >= limit` returns `[]`.
5. **PAR06-GAP-05 (P2 — Untyped raw-map history & false offline-cache banner):**
   - **Evidence:** `ParentRepository.getStudentAnalytics` returns `List<Map<String, dynamic>>`; `ParentResultsController` (`parent_results_page.dart:57-97`) has no disk cache, yet `_OfflineResultsBanner` (`line 302`) says *"Showing last cached results"*.
   - **Impact:** Type-unsafe parsing caused `PAR06-GAP-01`; misleading offline messaging.
6. **PAR06-GAP-06 (P2 — `visualization_data` parsed but never rendered):**
   - **Evidence:** `AnalyticsReportDto.visualizationData` (`analytics_dtos.dart:428-429`) is populated from the backend, but `AnalyticsReportViewer` (`analytics_report_viewer.dart:45-81`) renders only text/tables/cards.
   - **Impact:** Backend chart payloads are wasted; parents get no visual subject/accuracy charts.
7. **PAR06-GAP-07 (P1 — No multi-test trend analytics & write-on-read backfill):**
   - **Evidence:** Neither backend, web (`ParentResultsViewerPage.tsx`, `ParentPortal.tsx`), nor Flutter provides cross-test score/accuracy/subject trends; `AnalyticsService.get_student_analytics` runs `_backfill_reports_from_results(student_id)` synchronously on every GET (`analytics_service.py:919`).
   - **Impact:** Parents cannot see improvement or decline over time; history reads incur avoidable write-scan latency.
8. **PAR06-GAP-08 (P3 — Dark-theme styling in `parent_results_page.dart`):**
   - **Evidence:** `parent_results_page.dart:273, 298-303, 353-394` hardcodes `Colors.white`, `Colors.white38/54/70`, `Colors.amber`.
   - **Impact:** Inconsistent with Light Lavender Luxury (`GAP-07`).

### Recommendations (Not Confirmed Bugs)
- Add a lightweight `AnalyticsSummary` projection (or `?fields=summary` query param) for history lists so fetching 20 reports doesn't transfer full `topic_analysis` and `ai_insights` payloads over mobile networks.
- Reuse the same typed `AnalyticsReport` model and `AnalyticsReportViewer` across Student, Parent, and (later) SuperAdmin (`REC-04`) so fixes like percentile disclaimers and chart rendering apply everywhere at once.
- Keep Parents strictly read-only on analytics — all test generation, submission, and analysis triggering belong to the Student/assessment pipeline.
