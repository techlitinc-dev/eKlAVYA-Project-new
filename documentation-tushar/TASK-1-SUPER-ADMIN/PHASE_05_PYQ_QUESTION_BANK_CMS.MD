# PHASE 05 — Backend: PYQ Question Bank CMS

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Full content-management of the PYQ bank: list/create/update/delete/publish questions, CSV import, coverage report, student issue-report resolution, and source-paper document upload.
**Prerequisites:** Phases 02–03.
**Estimated effort:** 2–3 days.

---

## Task 5.1 — Storage contract

**Subtasks**

1. Canonical store: `Backend/data/pyq_and_colleges.json`, accessed **only** through `Backend/services/cpyqb_ctg_service.py` (`CPYQBAndCTGService`) — never read the JSON directly from the router.
2. All mutations: update in-memory store → write JSON atomically (temp file + `os.replace`) → hot-reload already happens in-process (the service holds the same object). Acquire an inter-thread `threading.Lock` around read-modify-write to protect concurrent admin edits.
3. Every question row: `id`, `exam`, `year`, `shift`, `subject`, `chapter`, `topic`, `type` (`MCQ|NAT`), `statement_html`, `options[]` (MCQ), `correct_option`/`correct_numeric`, `solution_html`, `difficulty`, `source_ref?`, `published: bool`, `created_at`, `updated_at`.
4. Validation: `statement_html` max 20 KB, `solution_html` max 50 KB, HTML allow-list (strip `<script>`, `on*=` attributes), LaTeX delimiters preserved verbatim. NAT answers: float, |value| ≤ 10⁶.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/cpyqb_ctg_service.py` (add CMS methods), `Backend/models/question_models.py` (Pydantic models for the CMS).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_questions.py -k storage_contract
```
**Expected output:** Model validation tests pass — oversized HTML rejected (422), script tags stripped, NAT bounds enforced, unknown exam/subject enums rejected.

---

## Task 5.2 — CRUD + publish endpoints

**Subtasks**

1. `GET /questions` — filters: `exam, subject, chapter, year, type, published, q`, plus `limit/offset` (H-7). Response items include the full solution (admin context) and publish state.
2. `POST /questions` → 201 with the created row (server-generated `id` = `q_<exam>_<year>_<slug>_<uuid4[:8]>`; 409 on id collision).
3. `PUT /questions/{question_id}` — partial update; bumps `updated_at`; validates same as create.
4. `DELETE /questions/{question_id}` — hard delete + audit (with before-hash); returns 204; subsequent GET by id → 404.
5. `POST /questions/{question_id}/publish` — body `{published: bool}`; toggles visibility for student-facing CPYQB queries (unpublished questions must not appear in `GET /api/cpyqb/*` — add a regression test there).
6. All five endpoints audit `question.create|update|delete|publish` with before/after hashes.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_questions.py -k crud
```
**Expected output:** All pass —
- create → row visible via `GET /questions` and via the student CPYQB filter path when published;
- update changes only sent fields;
- delete → 404 thereafter, and student listings no longer include it;
- unpublish hides from student CPYQB but stays visible to admin;
- audit rows written for each mutation.

---

## Task 5.3 — CSV bulk import

**Subtasks**

1. `POST /questions/import-csv` — body `{csv_text, mode: "insert|upsert", dry_run: bool}`.
2. Expected header: `exam,year,shift,subject,chapter,topic,type,statement_html,option_a,option_b,option_c,option_d,correct_option,correct_numeric,solution_html,difficulty`.
3. Parse with `csv.DictReader`; per-row validation; response `{imported, skipped, errors: [{row, message}]}` — import valid rows even when others fail. `dry_run:true` validates and reports without writing.
4. Limits: max 2,000 rows / 1 MB per call. Upsert keyed on `(exam, year, shift, statement_html sha1)`.
5. Audit `question.import_csv` with counts.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/superadmin_import_service.py` (new).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_questions.py -k csv
```
**Expected output:** All pass — 50-row CSV with 3 bad rows imports 47 and reports 3 errors with row numbers; dry_run writes nothing; upsert re-run does not duplicate; >2,000 rows → 422.

---

## Task 5.4 — Coverage report, issue reports, documents

**Subtasks**

1. `GET /pyq-coverage` — aggregate over the bank: per `(exam, subject)`: chapters covered, questions count, year range, % with solutions, % with difficulty tags, duplicate-statement candidates (same sha1). Powers the "content health" UI tab.
2. Issue reports (student-facing reporting already posts to `POST /api/superadmin/pyq-reports` via `marks_router`):
   - `GET /pyq-reports` — deduplicated list (`question_id` + `issue_type` grouping), newest first, paginated.
   - `POST /pyq-reports/{report_id}/resolve` — body `{resolution: "fixed|rejected", note}`; writes durable resolution + audit; when `fixed`, optionally accept a `corrected` question payload and apply it via the Task 5.2 update path.
3. `POST /pyq-documents` + `POST /pyq-documents/upload` (multipart) and `GET /pyq-documents`:
   - Accept PDF only; validate extension **and** `%PDF` magic bytes **before** persisting (GAP-042-era hardening: current code checks extension/size after reading — fix to pre-read validation).
   - Size cap 25 MB; store under `Backend/local_data/uploads/pyq_documents/` (filename = uuid + sanitized original name); record metadata `{document_id, exam, year, shift?, original_name, size, sha256, uploaded_at, uploaded_by}` in Firestore collection `pyq_documents`.
   - `GET` lists metadata only (never streams the file in this phase).

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/superadmin_import_service.py`, `Backend/utils/firebase_config.py` (collection access).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_questions.py -k reports_docs
```
**Expected output:** All pass —
- coverage percentages equal hand-computed values from the bank;
- resolving a report marks it resolved durably and appends audit;
- `.pdf` with PNG magic bytes → 422 (rejected before write);
- upload stores file + metadata; GET returns metadata with sha256; 26 MB file → 413.

---

## Phase 05 test file to create

`Backend/tests/test_superadmin_questions.py` — classes `TestStorageContract`, `TestCrud`, `TestCsvImport`, `TestReportsAndDocuments`.

## Expected Output of Phase 05

1. A durable, hot-reloaded, audited PYQ CMS with CSV import and coverage analytics.
2. Issue-report workflow closed loop (student reports → admin resolve → optional content fix).
3. Source-paper document store with real validation.

## Definition of Done

- [ ] CRUD/publish reflected immediately in student CPYQB listings.
- [ ] Import, coverage, and resolution numbers match hand-computed fixtures.
- [ ] File validation happens before any bytes are persisted.
- [ ] Every mutation is audit-logged with before/after hashes.
