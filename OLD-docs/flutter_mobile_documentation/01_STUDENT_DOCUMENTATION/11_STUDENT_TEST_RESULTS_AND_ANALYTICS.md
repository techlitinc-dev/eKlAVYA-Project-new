# Student Module — Test Results & Analytics (`My Test Results & Analytics`)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Test Results & Analytics (AI Processing Polling, Score Overview, Subject/Topic Breakdown, AI Insights & Priority Weak Topics) |
| **Persona** | Student |
| **Module ID** | `STU-11` |
| **Priority** | **P0** |
| **Dependencies** | `STU-09` (`09_STUDENT_DIAGNOSTIC_TESTS.md`), `STU-10` (`10_STUDENT_TEST_TAKING.md` — submitted answers handoff); feeds `STU-15` (Personalized Study Plan) |
| **Current implementation status** | **Backend:** **Partially implemented / inconsistent** — full report pipeline + `/generate`, `/{id}`, `/student/{id}`, `/{id}/insights`, `/{id}/weak-topics` work, but **`/generate` runs synchronously despite `202 pending`** (`STU11-GAP-01`), **blocks event loop with `time.sleep`** (`STU11-GAP-02`), **`/test/{test_id}` is a `403`/`[]` stub** (`STU11-GAP-03`), **history `offset` sliced after `limit`** (`STU11-GAP-04`), **AI insights not Premium-gated** (`STU11-GAP-05`) · **Web:** Fully implemented (`AiProcessingStatusPage`, `ChildResultsPage`, `AnalyticsReportViewer`) · **Flutter:** **Mostly implemented** (`AiProcessingController` backoff polling + local cache + `ChildResultsPage` + 5 shared report widgets; needs longer trigger timeout, history pagination fix awareness & redundant `/weak-topics` fetch cleanup) |
| **Source files analysed** | `Backend/routers/analytics_router.py`, `Backend/models/analytics_models.py`, `Backend/services/{analytics_service,gemini_analytics_service,analytics_report_builder,performance_analyzer,score_calculator}.py`, `Frontend_Website/src/pages/student/{AiProcessingStatusPage,ChildResultsPage}.tsx`, `Frontend_Website/src/components/analytics/*`, `Android_App/lib/features/analytics/presentation/{pages/{ai_processing_status_page,child_results_page}.dart,controllers/ai_processing_controller.dart,providers/analytics_providers.dart,widgets/*}`, `Android_App/lib/features/analytics/data/{datasources/{analytics_remote_data_source,analytics_local_data_source}.dart,dto/analytics_dtos.dart}` |

---

## B. Module Purpose

- **Why it exists:** Transforms a submitted diagnostic test into an actionable learning report — overall score & accuracy, per-subject performance, granular topic priorities (`HIGH`, `MEDIUM`, `LOW`), Gemini-generated strengths/weaknesses/study strategy, and top priority focus areas that seed the Personalized Study Plan.
- **Problem it solves:** Gives students clear, honest feedback without fabricating insights when Gemini is unavailable, and handles long-running analysis gracefully via local caching and polling.
- **Who uses it:** Authenticated students (linked parents reuse the same read-only viewer in `PAR-07`).
- **Expected outcome:** After test submission, the app reliably triggers/retrieves the report, shows real progress states, renders every report section defensively (including missing percentile, time, or AI insights), and offers one-tap study-plan generation from weak topics.

---

## C. Existing Application Analysis

### C.1 Backend Pipeline & Endpoints (`analytics_router.py`, `analytics_service.py`)
- **6 routes:**
  1. `POST /api/analytics/generate` (`202 AnalyticsResponse { analytics_id, status: "pending", message }`).
  2. `GET /api/analytics/{analytics_id}` → `200 AnalyticsReport` (`404` while not yet stored).
  3. `GET /api/analytics/student/{student_id}?limit=10&offset=0` → `List[AnalyticsReport]` (newest first).
  4. `GET /api/analytics/test/{test_id}` → **stub** (`STU11-GAP-03`).
  5. `GET /api/analytics/{analytics_id}/insights` → `AnalyticsInsights` (`404` if `ai_insights is None`).
  6. `GET /api/analytics/{analytics_id}/weak-topics` → `List[PriorityTopic]` filtered to `priority.upper() == "HIGH"`.
- **Ownership (`verify_user_access_to_student`, lines 110–152):** Students only their own `student_id` (`403`); parents only children whose `children/{id}.parent_id == caller_pid` (`403`); SuperAdmin allowed.
- **7-step synchronous pipeline (`analytics_service.generate_analytics`, lines 267–397):**
  1. `_retrieve_test_questions` (falls back to `assemble_diagnostic_test` if test doc missing).
  2. `_calculate_scores` (`ScoreCalculator`).
  3. `_analyze_performance` (`PerformanceAnalyzer`).
  4–5. `_build_ai_context` + `_generate_ai_insights` (Gemini with retries + `time.sleep(2 ** retry_count)`; **returns `None` after retries exhausted** so the report still saves without AI insights, lines 656–660).
  6. `_build_report` (`AnalyticsReportBuilder`).
  7. `_store_report` (Firestore `analytics_reports`) + in-memory cache (`_generate_cache_key`).
- **Confirmed backend inconsistencies:**
  - **Synchronous `202` (`STU11-GAP-01`):** `service.generate_analytics(...)` runs all 7 steps **inside** `POST /generate` before returning `analytics_id` — despite docstrings claiming background execution. With Gemini retries, this can exceed 30–90s.
  - **Event-loop blocking (`STU11-GAP-02`):** `async def generate_analytics` calls synchronous `service.generate_analytics` (which calls blocking `time.sleep`) directly on the event loop.
  - **Stub `/test/{test_id}` (`STU11-GAP-03`):** Students → `403 "Students cannot access test-wide summary reports"`; parents/admins → `reports = []` hardcoded (`analytics_router.py:476-500`).
  - **Broken `offset` (`STU11-GAP-04`):** `service.get_student_analytics(..., limit=limit)` fetches only `limit` rows first, then slices `reports[offset:]` (`analytics_router.py:404-413`) → `offset >= limit` always returns `[]`.
  - **No Premium gate (`STU11-GAP-05`):** `include_ai_insights` is not checked against `FeatureGatingService`.

### C.2 Existing Flutter Implementation
- **Processing (`AiProcessingStatusPage` + `AiProcessingController`):**
  - States: `idle`, `triggering`, `polling`, `completed`, `failed` (400/403), `failedRetryable` (network/5xx/timeout).
  - On `startProcessing`: checks local `getLastAnalyticsId(testId)` + `getCachedReport` → returns immediately if cached; otherwise loads `getSubmittedAnswers(testId)` and calls `triggerAnalysis(..., includeAiInsights: true, useCache: true)`.
  - Polling `_startPolling(analyticsId)` (`lines 191-252`): backoff `[1, 3, 6, 12, 24, 30]` seconds, **5-minute overall timeout**; `GET /api/analytics/{analytics_id}` → `200` → caches report, **clears submitted answers** (`_local.clearSubmittedAnswers`), sets `completed`; `404` → keep polling; `400`/`403` → `failed`; `5xx`/transport → keep polling until timeout.
- **Results (`ChildResultsPage`):**
  - `/child/results` (or `?analyticsId=`) → `_StudentHistorySection` (`studentAnalyticsHistoryProvider(studentId)`).
  - `/child/results/detail/:analyticsId` → `_ReportDetailSection` (`analyticsReportProvider(analyticsId)` → `AnalyticsReportViewer`).
- **Report viewer (`AnalyticsReportViewer`):**
  - Composes `OverviewCard`, `SubjectAnalysisCard` list, `TopicAnalysisTable`, optional `AiInsightsCard` (uses `report.aiInsights` or `reportInsightsProvider` if null), and `PriorityTopicsList` (fetches `reportWeakTopicsProvider` + `fallbackPriorityTopics: report.priorityTopics`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission / Premium | Known gaps |
|---|---|---|---|---|---|---|---|
| Trigger Analytics Generation | Start analysis after CBT submit | Land on `AiProcessingStatusPage` | Returns `analytics_id` and begins polling | Partially implemented | `POST /api/analytics/generate` | Student self / linked parent | Synchronous pipeline can exceed 30s Dio timeout (STU11-GAP-01) |
| Backoff Polling & Local Cache | Poll until report stored; cache locally | Wait / leave & return | 1→3→6→12→24→30s backoff, 5m timeout; instant load on revisit | Fully implemented | `GET /api/analytics/{analytics_id}` | Owner / linked parent | Uses `GET /{id}` (correct — avoids broken `/test/{id}` stub) |
| Results History List | Browse all past diagnostic reports | Open `/child/results` | Newest-first cards with score & date → tap to open detail | Partially implemented | `GET /api/analytics/student/{student_id}` | Student self / linked parent | Backend `offset >= limit` always returns `[]` (STU11-GAP-04) |
| Performance Overview | Score, percentage, accuracy, percentile, time, counts | View `OverviewCard` | Hides percentile/time strictly when `null` | Fully implemented | `AnalyticsOverview` | Student self / linked parent | — |
| Subject Analysis | Per-subject score, accuracy bar, strengths/weaknesses, top/weak topics | View subject cards | Up to 3 top & weak topics per subject | Fully implemented | `SubjectAnalysis` | Student self / linked parent | — |
| Topic Analysis Table | Sortable topic accuracy + `HIGH/MEDIUM/LOW` priority pills | Expand topic rows | Sorted `HIGH` first; expandable recommendations & est. hours | Fully implemented | `TopicAnalysis` | Student self / linked parent | — |
| AI Insights | Strengths, weaknesses, learning patterns, overall assessment, study strategy | View `AiInsightsCard` | Hidden gracefully if `null`/`404` | Partially implemented | `AnalyticsReport.ai_insights`, `GET /{id}/insights` | Marketed Premium (unenforced — STU11-GAP-05) | `404` throws inside `reportInsightsProvider` (ignored by `.asData?.value`) |
| Priority Weak Topics | Top `HIGH`-priority topics with target accuracy & action items | View `PriorityTopicsList` | Shows HIGH topics with current → target accuracy & actions | Fully implemented | `GET /{id}/weak-topics` + `report.priority_topics` | Student self / linked parent | Redundant `/weak-topics` fetch even when `priorityTopics` present |
| Handoff to Study Plan | Generate personalized schedule from report | Tap `Generate Study Plan` | Opens schedule generator with `analytics_id` | Fully implemented | `POST /api/schedule/generate` (`STU-15`) | Student / linked parent | — |

---

## E. Screen-by-Screen Documentation

### E.1 `AiProcessingStatusPage` (`/child/analytics/processing/:testId`)
1. **Screen name & purpose:** `AiProcessingStatusPage` — visualizes analysis progress and handles retry/timeout recovery.
2. **Entry point:** `ChildSubmissionStatusPage` → `Continue to Analytics` (`context.go(childAiStatusPath(testId))`).
3. **Navigation destinations:**
   - Completed → auto-navigate (or CTA) to `/child/results/detail/{analyticsId}`.
   - Back/Cancel → `controller.cancel()` stops polling without blocking navigation → `/child/dashboard`.
4. **UI layout:**
   - Status icon / animated ring + elapsed timer (`elapsedSeconds`).
   - Step checklist (Retrieving questions → Calculating scores → Analyzing performance → Generating AI insights → Finalizing report — UI progress indicator, not fake server step events).
   - Poll attempt / reassurance caption (*"Usually takes under a minute. You can safely leave this page and return later."*).
   - On `failedRetryable`: error card + `Retry Analysis` + `Back to Dashboard`.
   - On `failed` (400/403): non-retryable error message + `Back to Dashboard`.
5. **Buttons & actions:** Retry Analysis, Back to Dashboard / Cancel.
6. **States:**
   - **Loading/processing:** `triggering` & `polling` indicators.
   - **Success:** Cached or freshly fetched `AnalyticsReport`.
   - **Timeout (> 5 min):** `failedRetryable` (*"Analysis is taking too long — check your connection and retry."*).
   - **Provider degraded:** Report completes with `ai_insights == null` → `AiInsightsCard` hidden, quantitative report still shown.
7. **Responsive & accessibility:** Centered card (`maxWidth: 560`); `Semantics(liveRegion: true)` announces **status transitions only** (not every elapsed second).
8. **API calls:** `POST /api/analytics/generate` (once, unless cached) → `GET /api/analytics/{analytics_id}` (backoff loop). **Never** calls `GET /api/analytics/test/{test_id}`.
9. **Timeout config:** Configure trigger Dio `receiveTimeout ≥ 90s` until backend makes `/generate` truly asynchronous (`STU11-GAP-01`).

### E.2 `ChildResultsPage` — History (`/child/results`)
1. **Purpose:** List all diagnostic analytics reports for the student.
2. **Layout:** `AppBar` titled `My Test Results & Analytics` (preserve approved display name; currently `My Results`); list of report summary cards (exam type, `score / maxScore`, `percentage%`, `generated_at`, chevron).
3. **States:** `SkeletonLoader` list; `EmptyState('No test results yet', 'Complete a diagnostic test to see your AI analysis here.')`; `ErrorState` + retry.
4. **Pagination:** Until backend `offset` bug is fixed (`STU11-GAP-04`), request `limit=50` (max allowed) on page 1; do not loop empty `offset` pages.

### E.3 `ChildResultsPage` — Detail (`/child/results/detail/:analyticsId`)
1. **Purpose:** Full diagnostic report rendered by `AnalyticsReportViewer`.
2. **Layout (top → bottom):**
   - `OverviewCard` (score ring/bar, percentage, accuracy, percentile if non-null, time taken if non-null, attempted/correct/incorrect/unattempted).
   - `SubjectAnalysisCard` per subject (accuracy bar, correct/incorrect chips, top 3 & weak 3 topic chips, subject AI insight).
   - `TopicAnalysisTable` (sorted `HIGH` → `MEDIUM` → `LOW`; expandable rows showing recommendation, `estimated_hours`, `gap_from_benchmark`).
   - `AiInsightsCard` (if present: strengths, weaknesses, learning patterns, overall assessment, study strategy).
   - `PriorityTopicsList` (`HIGH` weak topics with current vs target accuracy, reason, action items).
   - CTA: `Generate Personalized Study Plan` → `/parent/schedule/generate/:childId?analyticsId={id}` (parent) or prompt parent / student schedule view (`STU-15`).
3. **Responsive & accessibility:** 1-column phone; 2-column overview + subjects on tablet (`≥1024px`); tables horizontally scrollable; accuracy bars paired with text percentages.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/analytics/generate` | Student self / linked parent JWT | `AnalyticsRequest { test_id, student_id, answers: Map<String,String>\|List<QuestionAnswer>, include_ai_insights: true, use_cache: true }` | `202 AnalyticsResponse { analytics_id, status: "pending", message }` *(returned after synchronous pipeline completes)* | `400`, `401`, `403`, `422`, `429` (10/min), `500` | `AiProcessingStatusPage` | `400`/`403` → terminal `failed`; network/5xx/timeout → `failedRetryable` |
| `GET` | `/api/analytics/{analytics_id}` | Student self / linked parent JWT | Path `analytics_id` | `200 AnalyticsReport` (`overview`, `subject_analysis[]`, `topic_analysis[]`, `ai_insights?`, `priority_topics[]`, `visualization_data?`, `metadata`, `generated_at`) | `401`, `403`, `404` (pending), `500` | `AiProcessingStatusPage`, `_ReportDetailSection` | `404` during polling = pending; on detail page = not-found + retry |
| `GET` | `/api/analytics/student/{student_id}` | Student self / linked parent JWT | `limit` (1–50, default 10), `offset` | `200 List<AnalyticsReport>` (newest first) | `401`, `403`, `422`, `500` | `_StudentHistorySection` | `offset >= limit` returns `[]` (backend bug — use `limit=50`, `offset=0`) |
| `GET` | `/api/analytics/{analytics_id}/insights` | Student self / linked parent JWT | Path `analytics_id` | `200 AnalyticsInsights` (`strengths[]`, `weaknesses[]`, `learning_patterns[]`, `overall_assessment`, `study_strategy`) | `401`, `403`, `404` (no insights) | `AnalyticsReportViewer` (only when `report.aiInsights == null`) | Treat `404` as `null` (hide card), not fatal error |
| `GET` | `/api/analytics/{analytics_id}/weak-topics` | Student self / linked parent JWT | Path `analytics_id` | `200 List<PriorityTopic>` (`HIGH` only: `topic`, `subject`, `reason`, `estimated_hours`, `current_accuracy`, `target_accuracy`, `action_items[]`) | `401`, `403`, `404`, `500` | `PriorityTopicsList` | Fall back to `report.priorityTopics` |
| `GET` | `/api/analytics/test/{test_id}` | Parent/Admin only (**stub**) | `limit` | **`200 []` always** | **`403` for Students** | **Do not call from mobile** | Stub — unimplemented (`analytics_router.py:483-500`) |

> Full Pydantic schemas: `Backend/models/analytics_models.py` (`AnalyticsReport`, `AnalyticsOverview`, `SubjectAnalysis`, `TopicAnalysis`, `AnalyticsInsights`, `PriorityTopic`, `VisualizationData`, `AnalyticsResponse`).

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant P as AiProcessingStatusPage
    participant C as AiProcessingController
    participant L as AnalyticsLocalDataSource
    participant API as FastAPI /api/analytics/*
    S->>P: Tap "Continue to Analytics"
    P->>C: startProcessing(testId, studentId)
    C->>L: getLastAnalyticsId(testId) + getCachedReport(id)
    alt Cached report exists
        L-->>C: AnalyticsReport
        C-->>P: completed (instant render)
    else Not cached
        C->>L: getSubmittedAnswers(testId)
        C->>API: POST /api/analytics/generate (timeout >= 90s)
        Note over API: Runs 7-step pipeline synchronously;<br/>Gemini failure degrades to ai_insights=null
        API-->>C: 202 { analytics_id, status: "pending" }
        loop Backoff 1s, 3s, 6s, 12s, 24s, 30s... (max 5 min)
            C->>API: GET /api/analytics/{analytics_id}
            alt 404 Not Found
                API-->>C: Pending → continue polling
            else 200 OK
                API-->>C: AnalyticsReport
                C->>L: Cache report + clearSubmittedAnswers(testId)
                C-->>P: completed → navigate to /child/results/detail/{analyticsId}
            else 400 / 403
                C-->>P: failed (terminal)
            end
        end
    end
```

---

## G. Database Documentation

| Collection / store | Verified fields | Operation | Ownership |
|---|---|---|---|
| `analytics_reports/{analytics_id}` | `analytics_id`, `overview{test_id, student_id, exam_type, total_score, max_score, percentage, percentile?, accuracy, time_taken?, total_questions, attempted, correct, incorrect, unattempted}`, `subject_analysis[]`, `topic_analysis[]`, `ai_insights?`, `priority_topics[]`, `visualization_data?`, `metadata`, `generated_at` | Written once by `_store_report`; read by `/{id}`, `/student/{id}`, `/insights`, `/weak-topics` | Owning student & linked parent read; server writes |
| `diagnostic_tests/{test_id}` | `sections[]` (with server-held `correct_answer`), `exam_type`, `student_id` | Read by `_retrieve_test_questions` to grade analytics | Server-only during grading |
| In-memory backend cache (`self.cache`) | `cache_key(test_id, student_id, answers)` → `analytics_id` | Read/written when `use_cache=True` | Server process-local |
| Local `SharedPreferences` (`AnalyticsLocalDataSourceImpl`) | Last `analytics_id` per `testId`, cached report JSON, submitted answers handoff (`getSubmittedAnswers` → cleared on terminal success) | Device-local cache & handoff | Owner-scoped recommended; cleared after analytics success |

---

## H. Flutter Implementation Specification (No Code)

- **Reuse existing analytics feature:** `features/analytics/` already has clean DTOs (`analytics_dtos.dart`), `AiProcessingController`, local cache, and all 5 report widgets — harden rather than rewrite.
- **Increase trigger timeout:** In `AiProcessingController` / `AnalyticsRemoteDataSourceImpl.generateAnalytics`, pass `Options(receiveTimeout: const Duration(seconds: 120))` so synchronous Gemini generation + retries don't hit Dio's default 30s timeout (`STU11-GAP-01`).
- **Map `404` insights to `null`:** In `reportInsightsProvider` (`analytics_providers.dart:88-96`), return `null` on `httpStatus == 404` instead of throwing.
- **Avoid redundant `/weak-topics` call:** In `AnalyticsReportViewer`, only watch `reportWeakTopicsProvider` when `report.priorityTopics.isEmpty`.
- **History pagination workaround:** In `studentAnalyticsHistoryProvider`, request `limit: 50, offset: 0` until backend `offset` slicing (`analytics_router.py:404-413`) is fixed; never auto-paginate with `offset >= limit`.
- **Display-name parity:** Set history `AppBar` title to `My Test Results & Analytics` (matching web).
- **Premium UX readiness:** When backend enforces Premium on AI insights (`STU11-GAP-05`), pass `includeAiInsights` based on `entitlementsProvider` and show a Premium upsell on the hidden `AiInsightsCard` slot for Free users.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Set `receiveTimeout: 120s` on `POST /api/analytics/generate` | Long synchronous Gemini pipelines don't time out at 30s | `STU-10` |
| 2 | Return `null` on `404` in `reportInsightsProvider`; skip `/weak-topics` fetch when `priorityTopics` non-empty | No unnecessary 404 exceptions or duplicate network calls | Step 1 |
| 3 | Request `limit: 50, offset: 0` for history & update `AppBar` title to `My Test Results & Analytics` | Full first-page history without hitting backend `offset` bug; approved name preserved | Step 1 |
| 4 | Verify `AiProcessingController` handles app backgrounding / widget disposal (`cancel()`, `mounted` checks) | Leaving processing page never leaks timers or crashes | Step 1 |
| 5 | Verify `OverviewCard` hides `percentile` & `time_taken` strictly when `null` (never `0%`/`0s`) | Honest metrics matching web tests | Step 1 |
| 6 | Wire `Generate Personalized Study Plan` CTA with `analytics_id` handoff | Opens schedule generator pre-filled with weak topics (`STU-15`) | `STU-15` |
| 7 | Add graceful "Advanced AI insights unavailable / Premium" placeholder slot when `ai_insights == null` | Students understand why AI card is absent (Gemini failure vs Free plan) | Step 2 |
| 8 | Apply Light Lavender Luxury theme, sortable topic table & tablet 2-column layout | Visual parity with `AnalyticsReportViewer.tsx`; AA contrast | Phase 5 theme |
| 9 | Execute polling backoff, cache, timeout, 403/404 & E2E submit→analytics tests (§J) | All §J criteria pass | Steps 1–8 |
| 10 | Report backend items (`STU11-GAP-01..06`) to backend owner | Tracked for async `/generate`, threadpool, `/test/{id}` stub, offset & Premium gate | None |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Submit CBT → open `AiProcessingStatusPage` (uncached) | Positive / E2E | Triggers `/generate` once, polls with 1→3→6→12→24→30s backoff, renders report on `200` |
| Revisit processing page for already-cached `testId` | Cache | Renders instantly from `AnalyticsLocalDataSource`; zero `/generate` call |
| Slow synchronous `/generate` taking 55s | Timeout regression | Does **not** fail at 30s Dio timeout; completes and polls |
| `GET /{analytics_id}` returns `404` three times then `200` | Polling | Keeps polling on `404`; transitions to `completed` on `200`; clears submitted answers |
| Gemini unavailable during generation | Degraded AI | Report completes with `ai_insights == null`; Overview/Subjects/Topics still render; no fake AI text |
| `POST /generate` returns `403` (unlinked/other student) | RBAC | Terminal `failed` state (no infinite retry loop) |
| Polling exceeds 5 minutes | Timeout | Transitions to `failedRetryable`; `Retry` resumes polling existing `analytics_id` |
| Report with `percentile: null` and `time_taken: null` | Null handling | Percentile & time widgets strictly hidden (not `0`) |
| Topic list with mixed `LOW`, `HIGH`, `MEDIUM` | Sorting | `HIGH` topics sorted first with icon + text priority pills |
| History with > 10 reports | Pagination workaround | First 50 reports load via `limit=50&offset=0` |
| Student A requests Student B's `analytics_id` | RBAC | Backend returns `403`; UI shows access denied |
| Verify mobile never calls `GET /api/analytics/test/{test_id}` | Contract guard | Network log contains zero calls to the stubbed `/test/{id}` route |
| Phone 360×800 & tablet 1024×768 | Responsive / a11y | Topic table scrolls horizontally without page overflow; status changes announced politely |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU11-GAP-01 (P1/P2 — synchronous `202` pipeline):**
   - **Evidence:** `Backend/routers/analytics_router.py:243-257` awaits `service.generate_analytics(...)` synchronously before returning `202 pending`, despite docstrings claiming background execution (`analytics_service.py:331-393`).
   - **Impact:** The HTTP POST blocks for the entire grading + Gemini pipeline (often > 30s), exceeding default Dio timeouts.
2. **STU11-GAP-02 (P2 — event-loop blocking):** `async def generate_analytics` calls synchronous `service.generate_analytics` directly (no `run_in_threadpool`), which executes blocking `time.sleep(2 ** retry_count)` during Gemini retries (`analytics_service.py:640,649`).
3. **STU11-GAP-03 (P2 — unimplemented `/test/{test_id}` stub):** `analytics_router.py:476-500` returns `403` for students and hardcoded `reports = []` for parents/admins.
4. **STU11-GAP-04 (P2 — broken history `offset`):** `analytics_router.py:404-413` applies `limit=limit` in the Firestore query before slicing `reports[offset:]`, so `offset >= limit` always returns `[]`.
5. **STU11-GAP-05 (P2 — AI insights not Premium-gated):** Neither `analytics_router.py` nor `analytics_service.py` checks `FeatureGatingService` for `include_ai_insights=True`, though web markets advanced AI analytics as Premium.
6. **STU11-GAP-06 (P3 — insecure fallback in auth helper):** `analytics_router.py:85-92` catches any `verify_token` exception and calls `decode_token_without_verification(token)` before delegating to `get_current_user_testing` (dead/risky fallback).
7. **STU11-GAP-07 (P3 — redundant insights/weak-topics fetches):** `AnalyticsReportViewer` calls `/weak-topics` even when `report.priorityTopics` is populated, and `reportInsightsProvider` throws on `404`.

### Recommendations (Not Confirmed Bugs)
- Keep mobile polling `GET /api/analytics/{analytics_id}` (not `/test/{test_id}`), and use a dedicated ≥120s timeout on `/generate` until the backend runs the pipeline in a background worker/threadpool.
- Long-term backend fix (outside this doc task): offload `service.generate_analytics` via `run_in_threadpool` or `BackgroundTasks`, fetch `limit + offset` before slicing, and gate `include_ai_insights` through `FeatureGatingService`.
