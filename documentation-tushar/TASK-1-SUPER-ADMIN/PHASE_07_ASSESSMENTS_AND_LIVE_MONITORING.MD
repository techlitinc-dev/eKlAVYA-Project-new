# PHASE 07 — Backend: Assessments & Live Monitoring Feeds

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Real, read-only monitoring feeds for custom tests, homework assignments, diagnostic tests, submissions, AI analytics reports, and schedules — replacing the current disconnected/sample-seeding behavior (fixes GAP-025 and GAP-054).
**Prerequisites:** Phases 02–03.
**Estimated effort:** 2 days.

---

## Task 7.1 — Data-source contract for monitoring

**Subtasks**

1. Enumerate the exact stores (do not guess):
   - Custom tests + attempts → `cpyqb_ctg_service.py` (Firestore-backed after Phase 0).
   - Homework assignments + submissions → `rfc_notebook_assignment_service.py`.
   - Diagnostic tests + submissions → `diagnostic_test_router.py` services (`diagnostic_test_factory`, repositories).
   - AI analytics reports → `analytics_service.py` / `analytics_report_builder.py`.
   - Schedules → `schedule_service.py`.
2. For each store record: reader function, durability class, and the fields safe for admin display (PII minimization: names yes, contact info no).
3. **Remove seed-on-read:** audit the four current monitoring GETs (`/tests`, `/submissions`, `/analytics`, `/schedules`) — today a GET can insert sample documents (GAP-054). Delete that behavior; empty store → `{"items": [], "total": 0}`.

**Files:** `Backend/routers/superadmin_router.py` (cleanup), `Backend/services/superadmin_monitoring_service.py` (new, thin read-only delegator).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_monitoring.py -k no_seed_on_read
```
**Expected output:** With empty stores, each monitoring GET returns 200 with empty items and **zero** writes recorded to the underlying store (test counts store writes before/after).

---

## Task 7.2 — `GET /api/superadmin/assessments`

**Subtasks**

1. Combined operational view: `{custom_tests: {items, total}, assignments: {items, total}}` in one call for the Assessments page.
2. Custom-test item: `{test_id, student_id, exam, subjects, question_count, status, score?, accuracy?, created_at, submitted_at?}`.
3. Assignment item: `{assignment_id, title, creator (parent|teacher), subject, question_count, due_date, submissions_count, completed_count}`.
4. Both paginated (`limit/offset`, H-7), sortable by `created_at desc` default.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_monitoring.py -k assessments
```
**Expected output:** Counts match seeded fixtures; pagination consistent across the combined payload.

---

## Task 7.3 — Monitoring feeds: tests / submissions / analytics / schedules + workflow-stats

**Subtasks**

1. `GET /tests` — diagnostic tests + configurations: `{test_id, exam, total_questions, duration_minutes, status (generated|started|submitted|analyzed), student_count?, created_at}`.
2. `GET /submissions` — diagnostic + custom submissions: `{submission_id, test_id, student_id, type (diagnostic|custom), score, total_marks, accuracy, submitted_at}`, filter `test_id`, paginated.
3. `GET /analytics` — AI analysis reports: `{report_id, student_id, test_id, generated_at, summary_headline, weak_topics_count, ai_provider_status}`, filter by `provider_status` (`live|mock|fallback`).
4. `GET /schedules` — generated schedules: `{schedule_id, student_id, exam, days_total, days_completed, status, generated_at, source (gemini|fallback)}`.
5. `GET /workflow-stats` — pipeline counters for the monitoring overview cards: `{pending_analysis, analyses_last_24h, submissions_last_24h, schedules_generating_now}` — computed from the same stores, not new ones.
6. All five: authenticated, paginated, no writes, PII-minimized.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_monitoring.py -k feeds
```
**Expected output:** All pass — each feed returns the seeded rows with correct fields; `provider_status`/`source` accurately reflect live vs mock generation (supports GAP-018/GAP-049 transparency work); workflow-stats counters equal hand counts.

---

## Task 7.4 — Feed freshness indicators

**Subtasks**

1. Add `generated_at` (UTC ISO-8601) to every monitoring response; the frontend shows "updated HH:MM:SS ago".
2. For stores with known volatility (process-global), include `durability: "volatile"` per item group so the UI can badge it honestly (drives future GAP-008 work).

**Test:** contract assertions inside the feeds tests (keys exist, ISO-8601 parseable).
**Expected output:** Green.

---

## Phase 07 test file to create

`Backend/tests/test_superadmin_monitoring.py` — classes `TestNoSeedOnRead`, `TestAssessments`, `TestFeeds`.

Flip invariant **H-6** to passing.

## Expected Output of Phase 07

1. Five real monitoring feeds + assessments view + workflow stats, all read-only, paginated, audited-on-read (log `monitoring.read` with feed name — cheap and useful).
2. No endpoint creates data on GET.

## Definition of Done

- [ ] Empty stores return honest empty lists; no sample rows ever.
- [ ] All feeds paginated and PII-minimized.
- [ ] Mock/fallback AI generation is visible in feed metadata.
- [ ] Invariant H-6 passes.
