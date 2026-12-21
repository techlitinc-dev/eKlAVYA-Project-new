# PHASE 07 — Analytics & Results

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The post-test experience: AI-processing polling, diagnostic + custom-test report cards, and the full analytics report viewer — parity with the website's results pages (student) and read-only results viewer (parent).
**Prerequisites:** Phase 06.
**Estimated effort:** 2–3 days.

---

## Task 7.1 — Contract

**Subtasks**

| App page | Route | API | Web equivalent |
|---|---|---|---|
| AI processing status | `/child/analytics/processing/:testId` | analytics status/generate polling (diagnostic router §14; see `endpoints.md`) | `AiProcessingStatusPage.tsx` |
| Results detail (student) | `/child/results/detail/:analyticsId` | `GET /api/testing/diagnostic/results/{test_id}` + analytics report fetch | `ChildResultsPage.tsx` |
| Parent results viewer | `/parent/results` + detail | parent analytics history/detail (read-only) | `ParentResultsViewerPage.tsx` |

Report card fields (web parity): score, total marks, accuracy %, percentile (if provided), per-subject bars, per-topic accuracy table, time analysis (total, per-question avg), AI insights (weak topics, strategies), improvement plan.

---

## Task 7.2 — AI processing status page

**Subtasks**

1. `features/analytics/presentation/pages/ai_processing_status_page.dart` — animated "Analyzing with AI" state (lavender progress sheen + step labels: scoring → topic analysis → strategy generation), polling the status endpoint with exponential backoff (2 s → 4 s → 8 s, cap 30 s, max 5 min total), cancel-safe (`Timer` disposal).
2. Terminal states: `ready` → auto-navigate to results detail; `failed` → `ErrorState` with retry + "view raw score" fallback; timeout → honest timeout state with support action.
3. Premium-gated prediction card placeholder only if the API reports it (GAP-040 honesty — never fabricate a prediction).

**Test:** controller test with fake timer — backoff sequence, terminal transitions, cancel disposal; widget test for each terminal state.
**Expected output:** Green.

---

## Task 7.3 — Results detail page (student)

**Subtasks**

1. `features/analytics/presentation/pages/child_results_page.dart`:
   - **Hero card** — score ring (animated count-up), total marks, accuracy chip, percentile chip when present.
   - **Subject breakdown** — horizontal lavender bars with per-subject accuracy.
   - **Topic table** — topic, questions, correct, accuracy; sorted worst-first; top 8 with "show all" expansion.
   - **Time analysis** — total time, avg per question, slowest-question callout.
   - **AI insights** — weak-topics chips + strategy list rendered with `LatexRenderer` (formulas).
   - **Actions** — "View schedule impact" (→ Phase 08), "Practice weak topics" (→ Phase 10 PYQ prefiltered), share-to-parent summary (deep link text).
2. Handles both diagnostic and custom-test report shapes (discriminate on payload `type`).

**Test:** widget tests with fixture reports (both types) — all sections render values; weak-topics sorted; LaTeX insight renders without overflow.
**Expected output:** Green.

---

## Task 7.4 — Analytics report viewer widget

**Subtasks**

1. `features/analytics/presentation/widgets/analytics_report_viewer.dart` — reusable viewer consumed by the student results page and the parent viewer: normalized over the analytics report schema (headline, sections[] with tables/bullets/bars). Defensive against missing sections (conditional rendering, never crash — GAP-043).
2. Pull-to-refresh + last-updated label (parity with web).

**Test:** widget test — each section type renders; missing sections skip gracefully.
**Expected output:** Green.

---

## Task 7.5 — Parent results viewer

**Subtasks**

1. `features/parent/presentation/pages/parent_results_page.dart` (route `/parent/results`): child selector (when multiple children), test-history list (date, type chip, score pill, status), tap → read-only report (reuse `AnalyticsReportViewer`).
2. Read-only guard: no retake/edit actions; "Discuss with <child>" info card (same guidance copy as web).

**Test:** widget tests — child switching refetches; read-only assertion (no action buttons render).
**Expected output:** Green.

---

## Task 7.6 — Error & retry contract

**Subtasks**

1. Any analytics fetch failure → `ErrorState` with retry; 404 (report not found/expired) → dedicated empty state explaining regeneration from the test page.
2. Polling stops on widget dispose (no setState-after-dispose).

**Test:** error-path widget tests.
**Expected output:** Green.

---

## Phase 07 test files

`test/features/analytics/**` (controller, pages, viewer widget), parent results page test.

## Expected Output of Phase 07

1. Full post-test journey: processing → report card → practice-weak-topics loop.
2. Parent read-only viewer with multi-child support.

## Definition of Done

- [ ] Polling backoff + disposal correct; terminal states honest.
- [ ] Report renders both diagnostic and custom shapes.
- [ ] No fabricated AI numbers — everything from the API (GAP-020/021 honesty in UI).
- [ ] Parity rows implemented.
