# Phase 05 — Summary (`summary.md`)

**Workstream:** Task 1 — Super Admin Portal  
**Phase:** 05 — Backend: PYQ Question Bank CMS (`PHASE_05_PYQ_QUESTION_BANK_CMS.MD`)  
**Status:** Tasks 5.1–5.4 Completed & Verified (all Phase 05 Definition of Done gates passed on 2026-12-17)

---

## 1. Deliverables Produced & Modified

| Component | Path | Purpose |
|---|---|---|
| CMS Question Models & Sanitizer | `Backend/models/question_models.py` | Adds `CMSOption`, `CMSQuestionRecord`, `CMSQuestionCreate`, `CMSQuestionUpdate`, `sanitize_cms_html()` (allow-list stripping `<script>`, `<style>`, `<iframe>`, `on*=` while preserving LaTeX blocks verbatim), `20 KB`/`50 KB` HTML caps, strict exam/subject/type/difficulty enums, and NAT float bounds (`\|value\| <= 10^6`) |
| Canonical Dataset Gateway & CMS Service | `Backend/services/cpyqb_ctg_service.py` | Adds `threading.RLock()` (`_DATASET_LOCK`), atomic writes (`_atomic_write_json()` via `tempfile.mkstemp` + `os.fsync` + `os.replace`), live `WeakSet` instance hot-reload, college gateway methods (`get_colleges()`, `update_college_cutoffs()`), and PYQ CMS methods (`cms_list_questions()`, `cms_get_question()`, `cms_create_question()`, `cms_update_question()`, `cms_delete_question()`, `cms_set_published()`) |
| Bulk CSV Import, Coverage, Reports & Documents Service | `Backend/services/superadmin_import_service.py` *(new)* | Implements `import_pyq_csv_bulk()`, `compute_pyq_coverage()`, `list_pyq_reports_dedup()`, `resolve_pyq_report_action()`, `upload_pyq_pdf_document()`, and `list_pyq_documents_meta()` |
| SuperAdmin Router Integration | `Backend/routers/superadmin_router.py` | Removes all direct `pyq_and_colleges.json` reads/writes; wires `/questions` CRUD + publish, `/questions/import-csv`, `/pyq-coverage`, `/pyq-reports`, `/pyq-reports/{report_id}/resolve`, `/pyq-documents`, `/pyq-documents/upload`, and `_sync_secondary_dataset_caches()` |
| Phase 05 Test Suite | `Backend/tests/test_superadmin_questions.py` *(new)* | Adds `TestStorageContract`, `TestCrud`, `TestCsvImport`, and `TestReportsAndDocuments` (`7` tests across Tasks 5.1–5.4) |

---

## 2. Task-by-Task Summary

### Task 5.1 — Storage Contract
- Enforced `Backend/services/cpyqb_ctg_service.py` (`CPYQBAndCTGService`) as the sole reader/writer for `Backend/data/pyq_and_colleges.json` (removed `DATA_FILE` and `load_pyq_dataset()` from `Backend/routers/superadmin_router.py`).
- Guarded all dataset mutations with `_DATASET_LOCK` (`threading.RLock`) + atomic `os.replace` writes (`_atomic_write_json`) + in-process live instance reload (`_LIVE_INSTANCES`).
- Added HTML validation and allow-list sanitization in `Backend/models/question_models.py`: `statement_html` max `20 KB`, `solution_html` max `50 KB`, `<script>`/`on*=` removal, verbatim LaTeX delimiter preservation, `MCQ|NAT` answer rules, `\|value\| <= 10^6` NAT bounds, and canonical exam/subject enum normalization.

### Task 5.2 — CRUD + Publish Endpoints
- `GET /api/superadmin/questions`: Supports filters (`exam`/`examId`, `subject`/`subjectId`, `chapter`, `year`, `type`, `published`, `q`/`search`) and bounded pagination (`limit` `1..200`, `offset >= 0`), returning full solutions and publish flags. Also added `GET /api/superadmin/questions/{question_id}`.
- `POST /api/superadmin/questions`: Returns `201` with server-generated ID `q_<exam>_<year>_<slug>_<uuid4[:8]>`, rejects ID collisions with `409`, syncs CPYQB/Ecosystem/AI Hub caches, and audits `question.create`.
- `PUT /api/superadmin/questions/{question_id}`: Partial update via `CMSQuestionUpdate`, re-validates merged state via `CMSQuestionCreate`, bumps `updated_at`, and audits `question.update`.
- `DELETE /api/superadmin/questions/{question_id}`: Hard deletes question, returns `204 No Content` (`404` on subsequent GET/DELETE), and audits `question.delete`.
- `POST /api/superadmin/questions/{question_id}/publish`: Accepts `{published: bool}` via `PYQPublishRequest`, toggles visibility immediately across student `GET /api/cpyqb/*` routes, and audits `question.publish` (`before_hash`/`after_hash` on all mutations).

### Task 5.3 — CSV Bulk Import
- Implemented `import_pyq_csv_bulk()` + `PYQImportCsvRequest` (`csv_text` with legacy `csv` alias, `mode: "insert|upsert"`, `dry_run: bool`) at `POST /api/superadmin/questions/import-csv`.
- Parses via `csv.DictReader` against canonical header (`exam,year,shift,subject,chapter,topic,type,statement_html,option_a..option_d,correct_option,correct_numeric,solution_html,difficulty`) plus legacy camelCase aliases, returning `{imported, updated, skipped, errors: [{row, message}]}` so valid rows still import when invalid rows fail.
- Enforces `1 MB` and `2,000` row caps (`422` when exceeded), skips writes on `dry_run=true`, keys upserts on `(exam, year, shift, sha1(statement_html))` without duplicates, and audits `question.import_csv`.

### Task 5.4 — Coverage Report, Issue Reports & Source-Paper Documents
- `GET /api/superadmin/pyq-coverage`: Aggregates live per-`(exam, subject)` `chapters_covered`, `questions_count`, `year_min`/`year_max`/`year_range`, `pct_with_solutions`, `pct_with_difficulty`, and `duplicate_statement_candidates` (statement SHA-1 matches) while preserving C-18 top-level keys.
- `GET /api/superadmin/pyq-reports`: Merges Firestore `pyq_reports` and legacy `_STATE["pyq_reports"]`, deduplicates by `(question_id, issue_type, status)`, sorts newest first, and paginates (`limit`, `offset`).
- `POST /api/superadmin/pyq-reports/{report_id}/resolve`: Accepts `resolution: "fixed|rejected|resolved"` (and legacy `status`), requires non-empty `note` on resolution, optionally applies a `corrected` `CMSQuestionUpdate` payload via Task 5.2 update flow, closes open duplicates in the group, persists durably to Firestore `pyq_reports`, and audits with `before_hash`/`after_hash`.
- `POST /api/superadmin/pyq-documents` + `POST /api/superadmin/pyq-documents/upload` & `GET /api/superadmin/pyq-documents`: Validates `.pdf` extension and `%PDF` magic bytes on initial streamed bytes (`422` pre-write) and `25 MB` size cap (`413` pre-write), writes atomically to `Backend/local_data/uploads/pyq_documents/`, persists SHA-256 + metadata (`document_id, exam, year, shift, original_name, size, sha256, uploaded_at, uploaded_by`) to `pyq_documents`, audits `UPLOAD_PYQ_DOC`, and returns metadata only on `GET`.

---

## 3. Verification Results

All checks ran after final code edits using `Backend/venv_linux/bin/python3 -m pytest`:

| Check | Command | Result |
|---|---|---|
| Task 5.1 storage contract slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_questions.py -k storage_contract` | **`4 passed, 3 deselected`** (`1.86s`) |
| Task 5.2 CRUD + publish slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_questions.py -k crud` | **`1 passed, 6 deselected`** (`1.91s`) |
| Task 5.3 CSV import slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_questions.py -k csv` | **`1 passed, 6 deselected`** (`1.93s`) |
| Task 5.4 coverage, reports & docs slice | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_questions.py -k reports_docs` | **`1 passed, 6 deselected`** (`2.05s`) |
| Combined Phase 05, CPYQB, Phase 04, security & invariants suite | `./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_questions.py tests/test_phase6_exam_prep.py tests/test_marks_and_sathee_endpoints.py tests/test_phase4_superadmin.py tests/test_superadmin_security.py tests/test_superadmin_invariants.py` | **`179 passed, 8 xfailed`** (`61.63s`) |

---

## 4. Definition of Done Status

- **Immediate sync with student CPYQB:** Verified (`POST`, `PUT`, `POST /publish`, and `DELETE` reflect immediately in `GET /api/cpyqb/questions`, topic listings, and `/api/cpyqb/filter-metadata`).
- **Exact import, coverage & report numbers:** Verified against hand-computed 50-row CSV fixtures, per-`(exam, subject)` coverage aggregates, SHA-1 duplicate detection, and `(question_id, issue_type)` deduplication.
- **Pre-write file validation:** Verified (`0` bytes written on fake-magic `.pdf`, wrong extensions, and `26 MB` uploads).
- **Full hash audit trails:** Verified (`before_hash`/`after_hash` persisted in `audit_events` for question create/update/delete/publish, CSV import, report resolution, and PDF upload).
