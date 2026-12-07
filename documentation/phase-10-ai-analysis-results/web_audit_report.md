# Phase 10 AI Analytics — Strict Web Application Audit Report

**Date:** 2026-11-20  
**Audit Scope:** Comparison of Eklavya Web Application (`Frontend_Website/src`) against the Official Phase 10 Specification (`flutter-docs/phase-10-ai-analysis-results/` & `documentation/phase-10-ai-analysis-results/`), the verified Flutter implementation (`Android_App/lib/features/analytics/`), and the live FastAPI backend (`Backend/routers/analytics_router.py`).  
**Audit Mode:** Strict Inspection & Runtime Verification (Audit Only — Code Unmodified).  

---

## 1. Executive Summary

A comprehensive, strict audit of Phase 10 (*AI Analysis & Results*) was conducted across the Web application, Flutter implementation, and FastAPI backend.

While the **Flutter client** has a fully verified implementation with 34 passing tests across 5 test suites, the **Web application currently has NO implementation of Phase 10**. 
- In the Web application, all Analytics Data Transfer Objects (DTOs), the analytics repository/service layer, the processing state machine, the `AiProcessingStatusPage`, all five shared report widgets, and both the Student and Parent results viewers are **NOT IMPLEMENTED**.
- Furthermore, the Phase 09 $\rightarrow$ Phase 10 handoff in `StudentTestsAndCbt.tsx` contains a dead-end link: clicking *"Continue to AI Analytics (Phase 10)"* navigates to `/student/revision?testId=...` (which renders Phase 11 Flashcards, Smart Notebooks, and Rank Predictor tools) instead of triggering analytics processing.
- The submitted answers map from Phase 09 is cleared immediately upon submission without saving the required `submitted_answers_{test_id}` handoff key in `localStorage`.
- On the backend, live verification revealed that while all five `/api/analytics/*` endpoints are defined, calling `POST /api/analytics/generate` triggers an unhandled `500 Internal Server Error` due to documented **Gap #4** (`analytics_service.py` expects `test_data["questions"]` to be a top-level list, whereas diagnostic tests persist questions within `sections: [{ "questions": [...] }]`).

---

## 2. Comprehensive Requirements Audit Matrix

| # | Requirement | Flutter Implementation | Web Implementation | Backend Reality | Audit Status |
|---|-------------|------------------------|--------------------|-----------------|:------------:|
| **1.1** | `AnalyticsRequest` DTO (generate request) | `analytics_dtos.dart:56-85`: `@JsonSerializable()` with `test_id`, `student_id`, `answers` map, `include_ai_insights: true`, `use_cache: true`. | **None**. No TypeScript interface or type definition exists in `Frontend_Website/src`. | `analytics_models.py:89-146`: `AnalyticsRequest` accepts `test_id`, `student_id`, `answers` (`Dict[int, str]` or `List[QuestionAnswer]`), `include_ai_insights`, `use_cache`. | **NOT IMPLEMENTED** |
| **1.2** | `AnalyticsResponse` DTO (202 generate response) | `analytics_dtos.dart:88-114`: decodes `analytics_id`, `status: "pending"`, `message`. | **None**. No type or parser exists in Web. | `analytics_models.py:796-829`: `AnalyticsResponse` returning `analytics_id`, `status="pending"`. | **NOT IMPLEMENTED** |
| **1.3** | `AnalyticsReport` DTO (bare report) | `analytics_dtos.dart:397-440`: decodes bare report JSON without status wrapper. | **None**. Only mentioned as a dummy shape comment in `superadmin/pages/monitoring/spec.ts`. | `analytics_models.py:706-762`: `AnalyticsReport` top-level model. Endpoint `GET /{id}` returns bare report (`response_model=AnalyticsReport`). | **NOT IMPLEMENTED** |
| **1.4** | `AnalyticsOverview` DTO | `analytics_dtos.dart:117-182`: `total_score`, `max_score`, `percentage`, `percentile`, `accuracy`, `time_taken`, `total_questions`, `attempted/correct/incorrect/unattempted`. | **None**. | `analytics_models.py:149-241`: `AnalyticsOverview` with required fields. | **NOT IMPLEMENTED** |
| **1.5** | `SubjectAnalysis` DTO | `analytics_dtos.dart:185-249`: `subject`, `score`, `max_score`, `percentage`, `accuracy`, `strengths`, `weaknesses`, `top_topics`, `weak_topics`, `ai_insights`. | **None**. | `analytics_models.py:244-335`: `SubjectAnalysis`. | **NOT IMPLEMENTED** |
| **1.6** | `TopicAnalysis` DTO | `analytics_dtos.dart:252-301`: `topic`, `subject`, `accuracy`, `priority` (`HIGH|MEDIUM|LOW`), `estimated_hours`, `recommendation`, `performance_level`, `gap_from_benchmark`. | **None**. | `analytics_models.py:338-422`: `TopicAnalysis`. | **NOT IMPLEMENTED** |
| **1.7** | `AnalyticsInsights` DTO | `analytics_dtos.dart:304-333`: `overall_assessment`, `study_strategy`, `strengths`, `weaknesses`, `learning_patterns`. Nullable. | **None**. | `analytics_models.py:425-498`: `AnalyticsInsights`. | **NOT IMPLEMENTED** |
| **1.8** | `PriorityTopic` DTO | `analytics_dtos.dart:336-370`: `topic`, `subject`, `priority`, `reason`, `estimated_hours`, `current_accuracy`, `target_accuracy`, `action_items`. | **None**. | `analytics_models.py:629-703`: `PriorityTopic`. | **NOT IMPLEMENTED** |
| **1.9** | `VisualizationData` DTO | `analytics_dtos.dart:373-394`: optional chart data bundles; tolerant to null. | **None**. | `analytics_models.py:559-626`: `VisualizationData`. | **NOT IMPLEMENTED** |
| **2.1** | API: `POST /api/analytics/generate` | Consumed in `analytics_remote_data_source.dart:45-58`. | **None**. Endpoint is never called in `Frontend_Website/src`. | Defined in `analytics_router.py:77`. Returns HTTP 202. Live test returned 500 due to Gap #4. | **NOT IMPLEMENTED** |
| **2.2** | API: `GET /api/analytics/{analytics_id}` | Consumed in `analytics_remote_data_source.dart:61-73`. | **None**. | Defined in `analytics_router.py:193`. Returns bare `AnalyticsReport` or 404. | **NOT IMPLEMENTED** |
| **2.3** | API: `GET /api/analytics/student/{student_id}` | Consumed in `analytics_remote_data_source.dart:76-92` with `limit` and `offset`. | **None**. | Defined in `analytics_router.py:262`. Queries `analytics_reports` collection. Live test returned `200 []`. | **NOT IMPLEMENTED** |
| **2.4** | API: `GET /api/analytics/{analytics_id}/insights` | Consumed in `analytics_remote_data_source.dart:95-108`. 404 handled gracefully as null. | **None**. | Defined in `analytics_router.py:410`. Returns `report.ai_insights` or 404. | **NOT IMPLEMENTED** |
| **2.5** | API: `GET /api/analytics/{analytics_id}/weak-topics` | Consumed in `analytics_remote_data_source.dart:111-125`. Filters HIGH priority weak topics. | **None**. | Defined in `analytics_router.py:485`. Returns `List[PriorityTopic]` filtered to HIGH. | **NOT IMPLEMENTED** |
| **2.6** | Placeholder `GET /api/analytics/test/{test_id}` | Deliberately ignored in Flutter per spec. | Ignored by omission (no analytics calls exist). | Defined in `analytics_router.py:333`. Hardcoded placeholder returning `[]`. | **PASS** *(by omission)* |
| **3.1** | Child Analytics Repository | `ChildAnalyticsRepository` in `analytics_repository.dart:36-47` & `analytics_repository_impl.dart`. Real implementation. | **None**. No repository or service layer exists. | N/A (Client abstraction). | **NOT IMPLEMENTED** |
| **3.2** | Parent Analytics Repository (Read-Only) | `AnalyticsRepository` in `analytics_repository.dart:11-34`. Strictly read-only; exposes zero trigger methods. | **None**. `ParentPortal.tsx` calls Phase 05 `/api/parent/dashboard`, but zero Phase 10 endpoints. | N/A (Client abstraction). | **NOT IMPLEMENTED** |
| **3.3** | No Parent Trigger Action | Verified: parent UI has no trigger button or method. | Verified: no trigger method exists on Web. | Router lacks auth guard (Gap #7), but parent role does not call generate. | **PASS** *(no parent trigger exists)* |
| **4.1** | State Machine: `TRIGGERING -> POLLING -> COMPLETED / FAILED / FAILED_RETRYABLE` | `ai_processing_controller.dart:11-68`. Implements exact state transitions. | **None**. No controller or state machine exists. | N/A (Client state machine). | **NOT IMPLEMENTED** |
| **4.2** | Polling Interval Schedule | `ai_processing_controller.dart:82`: `[1, 3, 6, 12, 24, 30]`, doubles then caps at 30s. | **None**. | Backend pipeline runs synchronously (Gap #5), but poller handles contract safely. | **NOT IMPLEMENTED** |
| **4.3** | 5-Minute Overall Timeout | `ai_processing_controller.dart:83, 198-207`: transitions to `failedRetryable`. | **None**. | N/A. | **NOT IMPLEMENTED** |
| **4.4** | 404 Treated as Pending During Polling | `ai_processing_controller.dart:236-238`: 404 continues polling until timeout. | **None**. | Router returns 404 when report doc is not found. | **NOT IMPLEMENTED** |
| **4.5** | 500 Counted and Retried | `ai_processing_controller.dart:247-249`: 5xx/transport counts attempt and continues polling. | **None**. | Router returns 500 when Firestore/Gemini fails. | **NOT IMPLEMENTED** |
| **4.6** | 400/403 Treated as Unrecoverable | `ai_processing_controller.dart:239-246`: maps to terminal `failed`. | **None**. | Router returns 400/403 for invalid parameters or access denial. | **NOT IMPLEMENTED** |
| **4.7** | Indeterminate Progress (No Fake Stages/Percentages) | `ai_processing_status_page.dart:125-132`: indeterminate `GlassProgress`; no fake percent/stages. | **None**. | Backend returns no numeric progress or stages. | **NOT IMPLEMENTED** |
| **5.1** | `AiProcessingStatusPage` | `ai_processing_status_page.dart`: complete UI with `StatusPill`, elapsed timer, cancel button. | **None**. No processing screen exists on Web. | N/A. | **NOT IMPLEMENTED** |
| **5.2** | Accessibility: `aria-live` Region | `ai_processing_status_page.dart:79-100`: `Semantics(liveRegion: true)` announces transitions without timer spam. | **None**. | N/A. | **NOT IMPLEMENTED** |
| **5.3** | Client Cancellation Policy | `ai_processing_controller.dart:94, 216` & page: Cancel button returns to dashboard without blocking navigation. | **None**. | Backend does not cancel server-side generation, but re-entry is safe via LRU cache. | **NOT IMPLEMENTED** |
| **6.1** | Shared Widget: `OverviewCard` | `overview_card.dart`: wraps `ResultCard`, score ring, accuracy, percentile, question counts. | **None**. (Web has generic atom `ResultCard.tsx`, but no `OverviewCard` component). | `AnalyticsOverview` model. | **NOT IMPLEMENTED** |
| **6.2** | Shared Widget: `SubjectAnalysisCard` | `subject_analysis_card.dart`: subject score, accuracy bar with semantics, top/weak topic chips. | **None**. (Web has generic atom `AnalysisCard.tsx`, but no `SubjectAnalysisCard`). | `SubjectAnalysis` model. | **NOT IMPLEMENTED** |
| **6.3** | Shared Widget: `TopicAnalysisTable` | `topic_analysis_table.dart`: topic, subject, accuracy, performance chip, priority chip (`HIGH|MEDIUM|LOW`), estimated hours, expandable recommendation. | **None**. | `TopicAnalysis` model. | **NOT IMPLEMENTED** |
| **6.4** | Shared Widget: `AiInsightsCard` | `ai_insights_card.dart`: assessment, study strategy, strengths/weaknesses bullet lists, learning patterns. Gracefully hidden when null. | **None**. | `AnalyticsInsights` model. 404 returned when null. | **NOT IMPLEMENTED** |
| **6.5** | Shared Widget: `PriorityTopicsList` | `priority_topics_list.dart`: HIGH priority topics from `/weak-topics`, accuracy targets, action items checklist. | **None**. | `PriorityTopic` model. | **NOT IMPLEMENTED** |
| **6.6** | Shared Widget: `AnalyticsReportViewer` | `analytics_report_viewer.dart`: unified scrollable viewer combining all 5 shared cards. | **None**. | N/A. | **NOT IMPLEMENTED** |
| **6.7** | Student Viewer: `ChildResultsPage` | `child_results_page.dart`: dual-mode (detail view if `analyticsId` present; history list if omitted). | **None**. No results page or history list exists for students. | N/A. | **NOT IMPLEMENTED** |
| **6.8** | Parent Viewer: `ParentResultsViewerPage` | `parent_results_page.dart`: read-only history list for `childId` and detail viewer. | **None**. In `ParentPortal.tsx`, diagnostic tests only show "Edit Preferences", no analytics viewer. | N/A. | **NOT IMPLEMENTED** |
| **7.1** | Phase 09 Handoff Wiring | `child_submission_status_page.dart` navigates to `/child/analytics/processing/:testId` passing `testId`. | `StudentTestsAndCbt.tsx:1184`: navigates to `/student/revision?testId=...`. Dead-end to Phase 11 tools. | Submission completes in Phase 09, but Phase 10 trigger is not invoked. | **FAIL** |
| **7.2** | Storage of Submitted Answers Map | `test_local_data_source.dart`: persists `submitted_answers_{testId}`. Cleared only upon terminal analytics state. | `StudentTestsAndCbt.tsx:372`: removes `test_in_progress_{testId}` upon submission, but does not write `submitted_answers_{testId}`. | Request requires answers map in body. | **FAIL** |
| **7.3** | Analytics ID Cache (`last_analytics_{testId}`) | `analytics_local_data_source.dart`: cached for instant re-entry. | **None**. No caching in `localStorage`. | LRU cache returns identical ID on re-trigger. | **NOT IMPLEMENTED** |
| **7.4** | Offline Report Caching | `analytics_local_data_source.dart`: stores `cached_report_{analyticsId}` with offline banner. | **None**. | N/A. | **NOT IMPLEMENTED** |
| **7.5** | No Temporary Answers Leaked into Logs | `analytics_remote_data_source.dart` redacts answers map from console logs. | Web does not make request, but `StudentTestsAndCbt.tsx` logs payload to network tab only. | Router logs request length, not answers dict. | **PASS** |
| **8.1** | Automated Tests | Flutter: 34 tests across 5 test files (`analytics_dtos_test.dart`, `analytics_remote_data_source_test.dart`, `analytics_repository_test.dart`, `ai_processing_controller_test.dart`, `analytics_widgets_test.dart`) with 100% pass rate. | **0 tests**. No unit, widget, or flow tests exist for Phase 10 on Web. | Router tested via FastAPI tests. | **NOT IMPLEMENTED** |

---

## 3. Detailed Inspection of the Web Application

### 3.1 Routing & Navigation Gap
In `Frontend_Website/src/App.tsx`:
```tsx
// Current student routes in App.tsx
<Route path="/student/dashboard" element={<AppShell><StudentDashboard /></AppShell>} />
<Route path="/student/tests" element={<AppShell><StudentTestsAndCbt /></AppShell>} />
<Route path="/student/exam/:testId" element={<AppShell><StudentTestsAndCbt /></AppShell>} />
<Route path="/student/revision" element={<AppShell><StudentRevisionAndTools /></AppShell>} />
<Route path="/student/tools" element={<AppShell><StudentRevisionAndTools /></AppShell>} />
```
**Missing Routes:**
1. `/student/analytics/processing/:testId` — Processing status page with backoff polling.
2. `/student/results` — Student analytics history list.
3. `/student/results/:analyticsId` — Student analytics detailed report viewer.
4. `/parent/results` — Parent view of linked child's analytics history.
5. `/parent/results/:analyticsId` — Parent view of specific analytics report.

### 3.2 Phase 09 Handoff Dead-End
In `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx` (lines 1182–1189):
```tsx
<button
  onClick={() => {
    navigate(`/student/revision?testId=${encodeURIComponent(diagResults.test_id || diagTestId)}`);
  }}
  className="px-6 py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-extrabold cursor-pointer flex items-center gap-1.5 shadow-lg shadow-purple-600/30"
>
  Continue to AI Analytics (Phase 10) <ArrowRight className="w-4 h-4" />
</button>
```
**Gap:** Clicking this button navigates to `/student/revision?testId=...`. However, `StudentRevisionAndTools.tsx` does not inspect `testId`, does not trigger `POST /api/analytics/generate`, does not poll `GET /api/analytics/{id}`, and does not display any test report. It merely renders Phase 11 tools (3D Flashcards, Error Notebook, AI Rank Predictor, etc.).

### 3.3 Premature Answers Cleanup
In `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx` (lines 371–372):
```tsx
localStorage.setItem(getSubmittedKey(diagTestId), 'true');
localStorage.removeItem(getStorageKey(diagTestId));
```
**Gap:** Phase 10 specification (`text.md §8`) mandates:
> `submitted_answers_{test_id}` — the exact answers map, retained until terminal analytics state (phase-09 writes it; this phase consumes it).

In the Web application, `test_in_progress_{diagTestId}` is purged from `localStorage` during submission without saving `submitted_answers_{testId}`. As a result, when the student attempts to transition to Phase 10, the submitted answers are already lost from the client state.

### 3.4 Existing Glass UI Components vs Phase 10 Requirements
In `Frontend_Website/src/components/glass/`:
- `ResultCard.tsx`: An isolated presentation card with a circular score SVG, taking `percentage`, `score`, `totalMarks`, and `examType`. It lacks the required `AnalyticsOverview` fields (`accuracy`, `percentile`, `total_questions`, `attempted`, `correct`, `incorrect`, `unattempted`, `time_taken`).
- `AnalysisCard.tsx`: A generic card accepting an array of `{ topic, accuracy, priority, performance }`. It is not the required `SubjectAnalysisCard` (which requires subject score, max score, accuracy bar, top topics, weak topics, strengths/weaknesses glass chips, and optional AI paragraph) nor `TopicAnalysisTable` (which requires expandable rows, estimated hours, and recommendations).
- None of `OverviewCard`, `SubjectAnalysisCard`, `TopicAnalysisTable`, `AiInsightsCard`, `PriorityTopicsList`, or `AnalyticsReportViewer` exist in the Web application.

---

## 4. Backend Reality & Live Verification Findings

Direct live testing of the FastAPI backend (`http://127.0.0.1:8000`) confirmed the exact backend contracts and documented failure modes:

### 4.1 `POST /api/analytics/generate`
- **Missing Parameters:** Calling with `{}` returned `HTTP 422 VALIDATION_ERROR` requiring `test_id`, `student_id`, and `answers`:
  ```json
  {"error":{"code":"VALIDATION_ERROR","message":"The request failed validation.","details":{"errors":[{"loc":["body","test_id"],"msg":"Field required"},{"loc":["body","student_id"],"msg":"Field required"},{"loc":["body","answers"],"msg":"Field required"}]},"request_id":"..."}}
  ```
- **Real Test Call (Live Verification):**
  Executing `POST /api/analytics/generate` with real test `test_b5da78359b71` and student `child_demo_aarav`:
  ```bash
  curl -X POST http://127.0.0.1:8000/api/analytics/generate \
    -H "Content-Type: application/json" \
    -d '{"test_id":"test_b5da78359b71","student_id":"child_demo_aarav","answers":{"1":"A","2":"B"},"include_ai_insights":true,"use_cache":true}'
  ```
  **Observed Response:** `HTTP 500 Internal Server Error`:
  ```json
  {"error":{"code":"VALIDATION_ERROR","message":"Failed to generate analytics. Please try again later.","details":{},"request_id":"..."}}
  ```
  **Root Cause in `task-794.log`:**
  ```text
  services.analytics_service.PipelineStepError: Test retrieval failed: No valid questions found in test: test_b5da78359b71
  services.analytics_service.AnalyticsServiceError: Pipeline failed: Test retrieval failed: No valid questions found in test: test_b5da78359b71
  ```
  In `Backend/services/analytics_service.py` (lines 408–428), `_retrieve_test_questions` fetches the diagnostic test document from `diagnostic_tests` and executes:
  ```python
  if "questions" in test_data:
      for q_data in test_data["questions"]:
          ...
  if not questions:
      raise PipelineStepError(f"No valid questions found in test: {test_id}")
  ```
  In the official Phase 08 / Phase 09 diagnostic tests schema, questions are nested inside `sections: [{ "section_name": "Physics", "questions": [...] }]`, **not** in a top-level `questions` field.
  This causes `analytics_service.py` to raise `PipelineStepError`, which surfaces as a `500` error to the client. This matches **Gap #4** documented in the specification.

### 4.2 `GET /api/analytics/{analytics_id}`
- Calling `GET /api/analytics/analytics_test_xyz789_child_abc123_1699999999` returned `HTTP 404 NOT_FOUND`:
  ```json
  {"error":{"code":"NOT_FOUND","message":"Analytics report not found: analytics_test_xyz789_child_abc123_1699999999","details":{},"request_id":"..."}}
  ```
- When a report exists, the endpoint returns the **bare `AnalyticsReport`** model directly without any `status`, `progress`, or `report` wrapper.

### 4.3 `GET /api/analytics/student/{student_id}`
- Calling `GET /api/analytics/student/child_demo_aarav?limit=10&offset=0` returned `HTTP 200 OK` with `[]`.

### 4.4 `GET /api/analytics/{analytics_id}/insights`
- Calling `GET /api/analytics/{analytics_id}/insights` returned `HTTP 404 NOT_FOUND` when report or insights are absent.

### 4.5 `GET /api/analytics/{analytics_id}/weak-topics`
- Calling `GET /api/analytics/{analytics_id}/weak-topics` returned `HTTP 404 NOT_FOUND` when report is absent. When report exists, it filters strictly to `priority == "HIGH"`.

### 4.6 Placeholder Endpoint `GET /api/analytics/test/{test_id}`
- In `Backend/routers/analytics_router.py` (lines 380–384), `reports = []` is hardcoded. Calling `GET /api/analytics/test/test_b5da78359b71` returned `HTTP 200 OK` with `[]`. This endpoint must remain unconsumed per specification.

---

## 5. Prioritized Gap Breakdown

### Priority 0 — Critical Functionality (Blockers for Phase 10)
1. **P0-1: Missing Phase 10 Analytics DTOs and API Layer**
   - Web has zero TypeScript models for `AnalyticsRequest`, `AnalyticsResponse`, `AnalyticsReport`, `AnalyticsOverview`, `SubjectAnalysis`, `TopicAnalysis`, `AnalyticsInsights`, and `PriorityTopic`.
   - Web has zero API integration for `POST /api/analytics/generate`, `GET /api/analytics/{id}`, `GET /api/analytics/student/{id}`, `GET /api/analytics/{id}/insights`, and `GET /api/analytics/{id}/weak-topics`.
2. **P0-2: Missing AI Processing Status Page & Polling Controller**
   - Web lacks `AiProcessingStatusPage` and the state machine (`TRIGGERING -> POLLING -> COMPLETED / FAILED / FAILED_RETRYABLE`).
   - Web lacks backoff polling schedule (`[1, 3, 6, 12, 24, 30]`), 5-minute timeout handling, and 404-pending detection.
3. **P0-3: Broken Phase 09 $\rightarrow$ Phase 10 Handoff & Premature Answer Deletion**
   - In `StudentTestsAndCbt.tsx:1184`, the button navigates to `/student/revision?testId=...` instead of triggering analytics processing.
   - Submitted answers are deleted from `localStorage` in Phase 09 without persisting `submitted_answers_{testId}` for Phase 10 trigger.
4. **P0-4: Missing Shared Report Widgets & Viewers**
   - Web has no `OverviewCard`, `SubjectAnalysisCard`, `TopicAnalysisTable`, `AiInsightsCard`, `PriorityTopicsList`, or `AnalyticsReportViewer`.
   - Web has no `ChildResultsPage` (report viewer + student history list) or `ParentResultsViewerPage` (read-only viewer).
5. **P0-5: Backend Gap #4 Schema Incompatibility**
   - `analytics_service.py:418-428` fails with `PipelineStepError: No valid questions found in test` because diagnostic test questions reside in `sections` rather than a flat `questions` list. The client must be prepared to handle real 500 responses with `FAILED_RETRYABLE` per specification.

### Priority 1 — High (Core User Experience & Contracts)
1. **P1-1: Missing Routes in `App.tsx`**
   - Add routes: `/student/analytics/processing/:testId`, `/student/results`, `/student/results/:analyticsId`, `/parent/results`, `/parent/results/:analyticsId`.
2. **P1-2: Bare Report & Nullable Insights Handling**
   - Web must handle bare `AnalyticsReport` responses without expecting a `{ status, report }` wrapper.
   - Endpoint 404 from `/insights` must be treated as `null` insights (silently hiding the card) rather than a page failure.
3. **P1-3: Strict Read-Only Parent Access**
   - Parent portal must only consume `GET /api/analytics/student/{childId}` and `GET /api/analytics/{analyticsId}`.
   - No parent trigger button or API call must exist.
4. **P1-4: Accessible Indeterminate Indicator**
   - Indeterminate progress indicator with `aria-live="polite"` announcing state transitions without fabricating progress percentages or server stages.

### Priority 2 — Medium (Resilience, Error Handling & Navigation)
1. **P2-1: Local Persistent Storage Cache Keys**
   - Store `last_analytics_{testId}` for instant re-entry.
   - Store `cached_report_{analyticsId}` for offline viewing.
   - Clear `submitted_answers_{testId}` only after reaching terminal analytics state (`completed` or `failed`).
2. **P2-2: Parent & Student Dashboard Navigation Entry Points**
   - Add a *"My Results"* link on Student Dashboard (`StudentDashboard.tsx`) pointing to `/student/results`.
   - Add a *"Test Results"* action in Parent Portal (`ParentPortal.tsx`) under completed tests pointing to `/parent/results?childId=...`.
3. **P2-3: Charts with Text Equivalents**
   - Any charts derived from `visualization_data` must be accompanied by text values and tolerate null data.

### Priority 3 — Low (Testing & Polish)
1. **P3-1: Automated Test Suite**
   - Add comprehensive TypeScript tests covering DTO decoding, bare report responses, 404-pending polling, 500 retry, timeout, and parent read-only enforcement.
2. **P3-2: Offline Cache Label**
   - Display an *"Offline: Viewing cached report"* notice when viewing a report from `localStorage` without internet.

---

## 6. Audit Conclusion & Next Steps

The audit confirms that the Web application has **not yet implemented Phase 10 AI Analytics**. While Phase 09 diagnostic test taking and submission is complete and fully verified, the transition to Phase 10 currently leads to an unhandled route (`/student/revision?testId=...`), and the analytics processing and reporting architecture is absent.

When Phase 10 implementation begins, the engineering team must follow the 7-step plan outlined in the Phase 10 specification, adapting the Flutter architecture cleanly to React/TypeScript while strictly adhering to the real backend contracts.
