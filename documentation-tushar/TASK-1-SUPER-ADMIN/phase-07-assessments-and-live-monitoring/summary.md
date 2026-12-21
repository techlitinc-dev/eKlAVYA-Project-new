# Phase 07 — Summary (`summary.md`)

**Workstream:** Task 1 — Super Admin Portal  
**Phase:** 07 — Backend: Assessments & Live Monitoring Feeds (`PHASE_07_ASSESSMENTS_AND_LIVE_MONITORING.MD`)  
**Status:** Tasks 7.1–7.4 Completed & Verified (all Phase 07 Definition of Done gates passed on 2026-12-17)

---

## 1. Deliverables Produced & Modified

| Component | Path | Purpose |
|---|---|---|
| Read-Only Monitoring Delegator | `Backend/services/superadmin_monitoring_service.py` *(new)* | Formal 5-store data-source contract (`MONITORING_DATA_SOURCE_CONTRACT`), read-only feed readers, PII minimization (`sanitize_admin_record()`), pagination (`_paginate()`), and `generated_at`/`durability` metadata |
| SuperAdmin Router Integration | `Backend/routers/superadmin_router.py` | Delegates `GET /assessments`, `/tests`, `/submissions`, `/analytics`, `/schedules`, and `/workflow-stats` to `superadmin_monitoring_service`; adds bounded pagination (`limit`/`offset`) on `/assessments` (`D-07`) plus `test_id`, `type`, `provider_status`, `source` filters and freshness metadata |
| Phase 07 Test Suite | `Backend/tests/test_superadmin_monitoring.py` *(new)* | Implements `TestNoSeedOnRead`, `TestAssessments`, and `TestFeeds` covering Tasks 7.1–7.4 |
| Security & Hardening Invariants | `Backend/tests/test_superadmin_invariants.py` | Flips both `H-6` (side-effect-free monitoring service) and `H-7` (bounded pagination across all 9 list endpoints, resolving `D-07`) to passing |

---

## 2. Task-by-Task Summary

### Task 7.1 — Data-Source Contract & Side-Effect-Free Reads
- Enumerated all 5 monitoring stores in `MONITORING_DATA_SOURCE_CONTRACT`:
  1. `custom_tests_and_attempts` (`services.cpyqb_ctg_service` → `custom_tests`, `custom_attempts`; `firestore_write_through`) via `read_custom_tests()` / `read_custom_attempts()`.
  2. `homework_assignments` (`services.rfc_notebook_assignment_service` → `assignments`; `firestore_write_through`) via `read_homework_assignments()` (reads Firestore directly so volatile `_seed_defaults()` fixture `as_demo_6x9a21` does not leak into admin feeds).
  3. `diagnostic_tests_and_submissions` (`routers.diagnostic_test_router` / `diagnostic_test_factory` / `repositories` → `diagnostic_tests`, `test_submissions`; `firestore_durable`) via `read_diagnostic_tests()` / `read_test_submissions()`.
  4. `ai_analytics_reports` (`services.analytics_service` / `services.analytics_report_builder` → `analytics_reports`; `firestore_durable`) via `read_analytics_reports()`.
  5. `schedules` (`services.schedule_service` → `schedules`; `firestore_durable`) via `read_schedules()`.
- Enforced strict PII minimization (`_PII_DENYLIST_KEYS` + explicit allow-lists): student/creator display names remain visible while contact details (`email`, `parent_email`, `phone`, `phone_number`, `mobile`, etc.), credential hashes/tokens, and raw answer sheets (`answers`, `submitted_answers`, `perQuestionCorrect`) are stripped.
- Monitoring GET handlers emit `monitoring.read` structured logs and perform zero Firestore writes; empty stores return `{"items": [], "total": 0}` alongside backward-compatible response keys (`tests`, `submissions`, `reports`, `schedules`).

### Task 7.2 — `GET /api/superadmin/assessments`
- Replaced legacy unpaginated volatile state reads with `read_assessments(db, limit=50, offset=0)` returning `{status, generated_at, durability, limit, offset, custom_tests: {items, total, limit, offset, durability}, assignments: {items, total, limit, offset, durability}}`.
- Joined latest `custom_attempts` onto `custom_tests` to populate `{test_id, student_id, exam, subjects, question_count, status, created_at}` plus optional `{score, accuracy, submitted_at}` when submitted.
- Projected assignments to `{assignment_id, title, creator ("parent" | "teacher"), subject, question_count, due_date, submissions_count, completed_count, created_at}`.
- Sorted both groups `created_at desc` by default with `limit` (`1..200`) / `offset` (`>= 0`) enforcement (`H-7`, resolving `D-07`).

### Task 7.3 — Live Monitoring Feeds & Pipeline Workflow Stats
- `GET /api/superadmin/tests`: `{test_id, exam, total_questions, duration_minutes, status, student_count?, created_at}`, filterable by `status` (including `generated|started|submitted|analyzed` and legacy values) and `exam_type`.
- `GET /api/superadmin/submissions`: Combines diagnostic (`test_submissions`) and custom (`custom_attempts`) submissions as `{submission_id, test_id, student_id, type ("diagnostic" | "custom"), score, total_marks, accuracy, submitted_at}`, sorted `submitted_at desc`, filterable by `test_id`, `type`, and `exam_type`.
- `GET /api/superadmin/analytics`: Reports `{report_id, student_id, test_id, generated_at, summary_headline, weak_topics_count, ai_provider_status ("live" | "mock" | "fallback")}`, filterable by `provider_status` and `exam_type`.
- `GET /api/superadmin/schedules`: Lists `{schedule_id, student_id, exam, days_total, days_completed, status, generated_at, source ("gemini" | "fallback")}`, filterable by `status`, `exam_type`, and `source`.
- `GET /api/superadmin/workflow-stats`: Aggregates `{pending_analysis, analyses_last_24h, submissions_last_24h, schedules_generating_now}` alongside `tests_by_status`, `submissions_24h`, and `pipeline_lag_seconds: null` strictly read-only from the existing stores.

### Task 7.4 — Feed Freshness & Durability Indicators
- Added timezone-aware UTC ISO-8601 `generated_at` to every monitoring endpoint response (`/assessments`, `/tests`, `/submissions`, `/analytics`, `/schedules`, `/workflow-stats`).
- Added honest `durability` badges (`"volatile"` when operating against process-global/in-memory stores, `"durable"` on live Cloud Firestore) at top level and per item group (`custom_tests`, `assignments`) in `/assessments`.

---

## 3. Verification Results

All checks ran after final edits using `Backend/venv_linux/bin/pytest`:

| Check | Command | Result |
|---|---|---|
| Read-only static audit | `grep` write-method audit on `superadmin_monitoring_service.py` | **0 Firestore/DB writes** (`set`/`update`/`add`/`delete` absent) |
| Task 7.1 slice | `./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py -k no_seed_on_read` | **`2 passed, 2 deselected`** (`1.41s`) |
| Task 7.2 slice | `./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py -k assessments` | **`1 passed, 3 deselected`** (`1.33s`) |
| Task 7.3 & 7.4 slice | `./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py -k feeds` | **`2 passed, 2 deselected`** (`1.43s`) |
| Phase 07 + invariants | `./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py tests/test_superadmin_invariants.py -rxX` | **`6 passed, 6 xfailed`** (`7.30s`; `H-6` & `H-7` pass) |
| 5-file SuperAdmin suite | `./venv_linux/bin/pytest -q tests/test_superadmin_monitoring.py tests/test_superadmin_invariants.py tests/test_superadmin_security.py tests/test_superadmin_questions.py tests/test_superadmin_content.py -rxX` | **`100 passed, 6 xfailed`** (`57.35s`) |
| Phase 4 monitoring & pagination regression | `./venv_linux/bin/pytest -q tests/test_phase4_superadmin.py -k "TestSideEffectFreeReads or TestBoundedPagination"` | **`11 passed, 6 deselected`** (`1.40s`) |

---

## 4. Definition of Done Status

- [x] Empty stores return honest empty lists; no sample rows ever (`TestNoSeedOnRead` + write-spy assertions).
- [x] All feeds paginated (`limit`/`offset`, `H-7`) and PII-minimized (`sanitize_admin_record()`).
- [x] Mock/fallback vs live AI generation is visible in feed metadata (`ai_provider_status` on `/analytics`, `source` on `/schedules`).
- [x] Invariant `H-6` passes (alongside `H-7` across all 9 list endpoints).
