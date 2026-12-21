# ADM-12 — Test & Question Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-12` |
| **Module Name** | Test & Question Management (PYQ Question Bank CMS, Bulk CSV Import, Publish Workflow, Custom Tests & Homework Assignments) |
| **Persona** | SuperAdmin (`role: "superadmin"`) managing assessment content consumed by Student & Parent portals |
| **Priority** | **P1** (**Editing a question in Web CMS silently re-publishes drafts, strips `official` status & wipes `sourceRef`** `ADM12-GAP-01`; **CSV import defaults `negativeMarks` to `+1` (rewards wrong answers), forces `published=True` & drops NAT answers** `ADM12-GAP-02`; **Question CMS stuck at first 50 questions with no pager/debounce** `ADM12-GAP-03`; **Role-UI inversion: SuperAdmin-only assignment creation (`GAP-015`) has a Read-Only UI while Parents get a broken builder** `ADM12-GAP-04`; **`/assessments` reads in-memory state instead of Firestore & assignment columns mismatch camelCase keys** `ADM12-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-06` (`06_ROLE_AND_PERMISSION_MANAGEMENT.md` — `GAP-015`), `ADM-10` (`10_CONTENT_AND_STUDY_MATERIAL_MANAGEMENT.md` — source PDFs), `ADM-11` (`11_SUBJECT_AND_SYLLABUS_MANAGEMENT.md` — topic linkage), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `ADM-18` (`18_SUPPORT_AND_ISSUE_MANAGEMENT.md` — student PYQ reports), `STU-07` (PYQ), `STU-08` (CTG & Homework), `PAR-00` (`PAR00-GAP-03` Parent homework `403`) |
| **Current implementation status** | **Backend:** `/questions*` CRUD/publish/CSV (`superadmin_router.py:1266-1471`), `/assessments` (`:1774-1788`), and `POST /api/assignment/teacher/create` (`marks_router.py:568-580`) exist — **but `PUT` overwrites omitted fields with defaults, `POST` fakes `hasVideoSolution=True`, CSV import sets `negativeMarks=+1` & forces `published=True`, question writes go to per-worker local JSON, and `/assessments` reads in-memory dicts instead of Firestore `assignments`** (`ADM12-GAP-01`/`02`/`05`/`06`/`07`) · **Web:** `SuperAdminQuestions.tsx` has LaTeX previews & typed-ID delete, **but omits `published`/`contentType`/`sourceRef` on edit, has no pagination beyond 50 or search debounce, and unpublishes without confirm**; `SuperAdminAssessments.tsx` is **Read-Only** (no Create Assignment button) and reads snake_case keys on camelCase records (`ADM12-GAP-01`/`03`/`04`/`07`) · **Flutter:** **Not implemented** (`ADM12-GAP-08`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:234-243`, `:284-311`, `:1266-1471`, `:1774-1788`), `Backend/routers/marks_router.py` (`:155-173`, `:568-636`), `Backend/services/cpyqb_ctg_service.py` (`:257-310`, `:408-440`, `:495-580`), `Backend/services/rfc_notebook_assignment_service.py` (`:117-122`, `:917-975`, `:1122-1143`), `Frontend_Website/src/superadmin/pages/{SuperAdminQuestions,SuperAdminAssessments}.tsx`, `Frontend_Website/src/superadmin/{api.ts,types.ts,localAudit.ts}`, `Backend/tests/test_phase4_superadmin.py` (`:175-253`) |

---

## B. Module Purpose

Test & Question Management is the SuperAdmin content pipeline for everything students are tested on:

1. **Question Bank CMS (CPYQB):** Create, edit, preview (sanitized LaTeX), publish/unpublish, filter, paginate, and delete MCQ / MSQ / NAT PYQs — **preserving** publication state, authenticity (`official` / `memory_based` / `practice`), and source attribution on edits.
2. **Bulk CSV Import:** Validate and import large question sets **as drafts by default**, with correct negative marking (`-1`), NAT numerical answers, row-level error reporting, and durable cloud persistence.
3. **Homework Assignments:** Since assignment creation is **SuperAdmin-only (`GAP-015`)**, provide the actual **Create Assignment** UI (select PYQs → title/due date/time limit → shareable 6-char `joinCode`) and inspect submissions/classroom analytics.
4. **Custom Tests & Attempts Monitoring:** Inspect persisted custom tests and attempts across all workers and restarts.

**Expected outcome:** Content edits never silently publish drafts or strip official status; CSV imports never corrupt grading; all questions and assignments are durably stored in Firestore and reachable via pagination; and SuperAdmin has a working Create Assignment flow on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 PYQ Question CMS (`superadmin_router.py:1266-1396`)

- **List (`GET /questions`, `:1266-1293`):**
  - Calls `load_pyq_dataset()` from **local JSON disk on every request** (`:1274`).
  - Filters `examId` (case-insensitive), `subjectId` (case-insensitive), and `search` (`statementHtml`, `chapter`, `topic`, `id`).
  - **No `published`, `contentType`, `year`, `chapterId`, or `topicId` filters**; no explicit sort (relies on in-file order).
  - Paginates via `_page(out, limit, offset)` (`limit` 1–200, default `50`).
- **Create (`POST /questions`, `:1310-1336`):**
  - `PYQQuestionUpsertRequest` (`:284-311`): camelCase fields (`examId`, `subjectId`, `chapterId`, `topicId`, `statementHtml`, `options`, `correctOption`, `numericalAnswer`, `correctMarks`, `negativeMarks`, `solutionHtml`, `contentType`, `sourceRef`, `published`).
  - Normalizes options via `_normalize_pyq_options` (`{id, text}` → `{key, html}`, `:1296-1307`).
  - **Fabricated video flags (`ADM12-GAP-01`):** `:1326-1327` unconditionally sets `new_q["hasVideoSolution"] = True` and `new_q["videoContentId"] = f"vdo_{q_id}"` even though no video exists.
- **Update (`PUT /questions/{question_id}`, `:1339-1361`) — destructive default overwrite (`ADM12-GAP-01`):**
  - `patch = request.model_dump()` (`:1350`) materializes **all Pydantic defaults** for omitted fields: **`published=True`** (`:307`), **`contentType="practice"`** (`:305`), **`sourceRef=None`** (`:306`), **`correctOption="A"`** (`:302`), `negativeMarks=-1`, etc.
  - `updated = {**q, **patch, "id": question_id}` (`:1352`) overwrites stored values with those defaults.
  - **Web trigger (`SuperAdminQuestions.tsx:251-274`):** `handleOpenEdit` builds `editingQuestion` **without `published`, `contentType`, or `sourceRef`** → saving any edit in Web CMS **silently re-publishes unpublished drafts, downgrades `official` → `practice`, and wipes `sourceRef` to `null`**.
- **Delete (`DELETE /questions/{question_id}`, `:1364-1379`):** Removes from JSON list (`404` if missing); Web uses typed-ID `ConfirmDialog`.
- **Publish toggle (`POST /questions/{question_id}/publish`, `:1382-1396`):**
  - Accepts untyped `request: Dict[str, Any]`; `published = bool(request.get("published", True))` (`:1388`).
  - Student reads (`cpyqb_ctg_service.py:260, 303, 411, 436, 501, 544, 573`) consistently exclude `published is False` — **but** already-generated CTG/custom tests that embedded the question keep their copy.
  - Web `handlePublishToggle` (`SuperAdminQuestions.tsx:94-105`) toggles publish/unpublish **without confirmation**.
- **Storage (`_save_pyq_dataset`, `:234-243`):** All writes rewrite local `Backend/data/pyq_and_colleges.json` and hot-reload singletons **only in the current worker** (`ADM00-GAP-03`).

### C.2 Bulk CSV Import (`POST /questions/import-csv`, `superadmin_router.py:1399-1471`)

Verified defects (`ADM12-GAP-02`):
1. **Wrong-answer reward (`:1459`):** `"negativeMarks": int(row.get("negativeMarks") or 1)` — defaults to **`+1`** instead of `-1`! Imported MCQs award positive marks for incorrect answers.
2. **NAT questions broken (`:1454`, `:1437-1461`):** Defaults `correctOption` to `"A"` regardless of `type`; never parses `numericalAnswer` or `numericalTolerance`.
3. **Forced live publish (`:1460`):** Hardcodes `"published": True` — CSV cannot stage drafts for review; invalid rows go live immediately.
4. **Enum/order/size issues:** `revisionZone` defaults to `"medium_yield"` (`:1451`, vs `"high_yield"` in `PYQQuestionUpsertRequest:298`); `questions.insert(0, record)` (`:1462`) is O(N²) and reverses CSV order; `csv` string unbounded; row errors truncated to `errors[:10]` (`:1471`); persists to local JSON (`:1469`).

### C.3 Web Question Bank UI (`SuperAdminQuestions.tsx`)

- **No pagination & no debounce (`ADM12-GAP-03`):** `fetchQuestions` (`:53-74`) passes only `examId`, `subjectId`, `search` — **never `limit`/`offset`**, and the file has **zero pagination controls**. Only the **first 50 questions** (out of ~1,840) are reachable in the CMS! Every `search` keystroke triggers an immediate API call (`:70-74`).
- **Silent metadata loss on edit (`ADM12-GAP-01`):** `:251-274` drops `published`, `contentType`, `sourceRef`.
- **Unconfirmed publish toggle (`:94-105`)** and duplicate `logLocalAudit` (`:84, 90, 337`).
- **PDF upload (`:139-155`):** Hardcodes `year = currentYear - 1` (`:145`) and `sourceRef = "Uploaded paper: {name}"` with no year/source inputs.
- **Drawer (`:650-940`):** Has client validation (`validationErrors` `:278-323`) and `LatexRenderer` previews, but lacks Escape/focus-trap/backdrop close and uses dark `bg-slate-900/950` / `text-white` (`ADM12-GAP-07`).

### C.4 Assessments & Homework Assignments (`SuperAdminAssessments.tsx`, `marks_router.py`, `rfc_notebook_assignment_service.py`)

1. **Role-UI inversion (`ADM12-GAP-04` — P1):**
   - `POST /api/assignment/teacher/create` (`marks_router.py:568-580`) is guarded by `require_assignment_creator` (`:155-173`) — **SuperAdmin-only** (`GAP-015`).
   - **`SuperAdminAssessments.tsx:172` renders *"Platform Assessments & Assignments (Read-Only)"* with NO `Create Assignment` button** — the only authorized role has no creation UI, while Parent Web/Flutter expose a builder that gets `403` (`PAR00-GAP-03`).
2. **Volatile `/assessments` feed (`ADM12-GAP-05` — P1):**
   - `list_platform_assessments` (`superadmin_router.py:1774-1788`) reads **in-memory** `_CPYQB_STATE["custom_tests"]`, `_CPYQB_STATE["custom_attempts"]`, and `_ECOSYSTEM_STATE["assignments"]`.
   - **Assignments ARE persisted to Firestore** (`_persist_assignment` → `db.collection("assignments").document(record["assignmentId"]).set(record)`, `rfc_notebook_assignment_service.py:117-121, 950, 1122`), **but `/assessments` never queries Firestore** — so after a restart or on another worker, existing assignments disappear from SuperAdmin!
   - Custom tests/attempts (`_CPYQB_STATE`) are memory-only, and `/assessments` returns **unpaginated full records** (including embedded question answers in custom tests).
3. **Assignment column key mismatch (`ADM12-GAP-05`):**
   - Stored assignment records use **camelCase** (`rfc_notebook_assignment_service.py:935-947`): `assignmentId`, `creatorId`, `title`, `subjectId`, `questionIds`, `dueDate`, `timeLimitMinutes`, `joinCode`, `shareUrl`, `submissions[]`, `createdAt`.
   - `SuperAdminAssessments.tsx:118, 128, 134` reads `asgn?.id ?? asgn?.assignment_id` → **`—`**; `asgn?.target_student ?? asgn?.child_id` → **`"All In-Scope"`**; `asgn?.status ?? 'active'` → **`ACTIVE`** (even past `dueDate`). `joinCode`, `dueDate`, and submission count are never displayed.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Question Bank Directory | Filter/search/paginate all PYQs by exam, subject, chapter, year, status, type | Open Question Bank → filter/search/page | Server-paginated (25/50/100) across all ~1,840+ questions; debounced search; draft/published filter | Web: **Stuck at 50 (P1)** · Flutter: Not implemented | `GET /api/superadmin/questions` (+ `published`, `contentType`, `year`, `chapter_id` filters) | SuperAdmin JWT | No Web pager (`ADM12-GAP-03`); no status/year filter; disk read per request (`ADM12-GAP-06`) |
| Create / Edit Question (MCQ/MSQ/NAT) | Author or fix a question with sanitized LaTeX preview | `Add Question` / `Edit` → Save | Preserve `published`, `contentType`, `sourceRef` on edit; honest `hasVideoSolution=false` unless video linked; validated marks/types | Web: **Silently publishes & strips official status (P1)** · Flutter: Not implemented | `POST /questions`, `PUT /questions/{id}` | SuperAdmin JWT | Default-overwrite on PUT (`ADM12-GAP-01`); fake `hasVideoSolution=True` (`ADM12-GAP-01`); unbounded fields (`ADM12-GAP-07`) |
| Publish / Unpublish | Control student visibility of a question | Click Eye/EyeOff → confirm | Confirm before unpublishing live official PYQ; immediate student filtering | Web: Partially implemented (P2) · Flutter: Not implemented | `POST /questions/{id}/publish` | SuperAdmin JWT | Untyped body; no Web confirm (`ADM12-GAP-03`/`07`); local JSON store (`ADM12-GAP-06`) |
| Delete Question | Remove defective question with typed-ID confirm | `Delete` → type `question_id` → confirm | Durable delete in Firestore; audit event | Web: Partially implemented (P1) · Flutter: Not implemented | `DELETE /questions/{id}` | SuperAdmin JWT | Local JSON store lost on redeploy (`ADM12-GAP-06`) |
| Bulk CSV Import | Import PYQ sets from CSV as drafts with validation | `Import CSV` → paste/upload → dry-run preview → confirm | Default `negativeMarks=-1`, NAT `numericalAnswer` support, `published=False` default, row-level error report, streamed/durable write | Web: **Corrupts marks & forces live (P1)** · Flutter: Not implemented | `POST /questions/import-csv` | SuperAdmin JWT | `+1` negative marks (`ADM12-GAP-02`); NAT dropped; forced publish; unbounded size |
| Create Homework Assignment | SuperAdmin selects PYQs → generates 6-char join code | `Create Assignment` → pick questions → set due date/limit → copy code | Working SuperAdmin creation UI (`GAP-015`); camelCase fields displayed accurately; persisted to Firestore | **UI missing / Read-Only (P1)** · Backend ready | `POST /api/assignment/teacher/create` | SuperAdmin JWT | SuperAdmin UI is Read-Only while Parents get broken builder (`ADM12-GAP-04`) |
| Assessments & Attempts Monitoring | Inspect custom tests, attempts & assignments across workers | Open Assessments → filter/paginate | Reads durable Firestore `assignments` (and custom tests once persisted); shows `assignmentId`, `joinCode`, `dueDate`, submissions | Web: **Memory-only feed + wrong keys (P1)** · Flutter: Not implemented | `GET /api/superadmin/assessments` (must read Firestore + paginate) | SuperAdmin JWT | Reads `_ECOSYSTEM_STATE`/`_CPYQB_STATE` (`ADM12-GAP-05`); snake_case column mismatch (`ADM12-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminQuestionBankPage` & `AdminAssessmentsPage` (Web `/superadmin/questions`, `/superadmin/assessments` · Flutter same paths)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminQuestionBankPage` (Web `SuperAdminQuestions.tsx`) and `AdminAssessmentsPage` (Web `SuperAdminAssessments.tsx`) — new Flutter `features/superadmin/presentation/pages/{admin_question_bank_page,admin_assessments_page}.dart` |
| **2. Screen purpose** | Manage durable, validated PYQ content & bulk imports, and create/monitor homework assignments and custom tests |
| **3. Entry point** | SuperAdmin shell → `Question Bank` / `Assessments`; deep links `/superadmin/questions?examId=&chapterId=&published=false` (from `ADM-11` coverage), `/superadmin/assessments?create=1` |
| **4. Navigation destination** | Question row → detail/edit drawer; `Source Paper` link → `Source Papers` (`ADM-10`); `Reported` badge → `Issue Moderation` (`ADM-18`); Assignment row → classroom analytics (`GET /api/assignment/student/id/{id}/analysis`) |
| **5. UI layout** | **Question Bank:** Light Lavender `GlassCard` filter bar (Exam, Subject, Chapter, Year, `Status: All/Published/Draft`, `Type: All/Official/Memory-based/Practice`, debounced search) + actions (`Add Question`, `Import CSV`, `Upload Source PDF`). Paginated table (`≥768dp`) / cards (`<768dp`) with `Previous`/`Next`. Editor drawer with MCQ/MSQ/NAT conditional fields, `published` switch, `contentType`, `sourceRef`, sanitized `LatexRenderer` preview. **Assessments:** Header with **`Create Assignment` primary button** + 3 paginated tabs (`Assignments`, `Custom Tests`, `Attempts`) |
| **6. Header and app bar** | `Question Bank` (*"Manage PYQs, authenticity & publication state"*) / `Assessments & Homework` (*"Create homework codes and monitor custom tests"*) |
| **7. Buttons and actions** | `Add Question`, `Import CSV` (with **Download Template** & dry-run preview), `Edit`, `Publish`/`Unpublish` (confirm on unpublish), `Delete` (typed-ID confirm), `Create Assignment` (SuperAdmin), `Copy Join Code` |
| **8. Forms and input fields** | Question: exam/subject/chapter/topic selects, year (`2000..currentYear+1`), shift, `type` (`MCQ`/`MSQ`/`NAT`), difficulty, `statementHtml`, options A–D (MCQ/MSQ), `correctOption`(s) or `numericalAnswer` + `numericalTolerance` (NAT), `correctMarks` (`>0`), `negativeMarks` (`≤0`, default `-1`), `solutionHtml`, `contentType`, `sourceRef`, `published` (default `false` for new). CSV: file/text + `defaultPublished=false` + `defaultNegativeMarks=-1`. Assignment: `title` (3–160), `subjectId`, `questionIds` picker (published only), `dueDate`, `timeLimitMinutes` (1–300) |
| **9. Validation rules** | Server: preserve omitted fields on update (`exclude_unset=True` or explicit merge `ADM12-GAP-01`); `negativeMarks <= 0` (`422` on positive); MCQ requires `correctOption ∈ options`; NAT requires `numericalAnswer` and `correctOption=None`; `contentType="official"` requires `sourceRef`; CSV row cap (e.g. 1,000 rows / 5 MB) & bounded HTML lengths (`ADM12-GAP-02`/`07`). Assignment: `questionIds` non-empty & all published (`400` otherwise, `rfc_notebook_assignment_service.py:925-929`) |
| **10. Loading state** | Skeleton table rows; drawer spinner on save; CSV import progress + per-row result summary |
| **11. Empty state** | *"No questions match these filters"* + `Clear filters` / `Add Question`; *"No assignments created yet"* + `Create Assignment` CTA |
| **12. Error state** | Validation/persistence errors keep drawer open with data intact; CSV import shows downloadable row-error report (not truncated to 10); `401` → `/superadmin/login` |
| **13. Success state** | `SnackBar` + refreshed page; assignment created → dialog showing **`joinCode`**, `shareUrl`, and `Copy` buttons |
| **14. Responsive behaviour** | Phone: card lists + full-screen editor sheets; Tablet/Desktop: full tables + `max-w-2xl` drawers |
| **15. Accessibility requirements** | Focus-trapped drawers/dialogs (Escape/backdrop close, focus return); `aria-sort` headers; conditional NAT/MCQ fields announced |
| **16. API calls triggered** | `GET/POST /api/superadmin/questions`, `PUT`/`DELETE /questions/{id}`, `POST /questions/{id}/publish`, `POST /questions/import-csv`; `GET /api/superadmin/assessments`; `POST /api/assignment/teacher/create`; `GET /api/assignment/student/id/{id}/analysis` |
| **17. Data displayed** | Sanitized question summaries in list (strip `correctOption`/`numericalAnswer`/`solutionHtml` from list payload; load full question on edit); assignments with `assignmentId`, `joinCode`, `dueDate`, `submissions.length` |
| **18. Permission requirements** | SuperAdmin JWT only for all CMS & assignment-creation operations |

### E.2 Safe Question Update & Assignment Creation Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminQuestionBank / Assessments
    participant API as FastAPI
    participant FS as Firestore

    A->>UI: Edit draft question q_123 (published=false, contentType=official)
    UI->>UI: Load FULL question incl. published, contentType, sourceRef [FIX ADM12-GAP-01]
    A->>UI: Fix typo in statementHtml → Save
    UI->>API: PATCH /questions/q_123 { statementHtml: "..." } (or PUT preserving metadata)
    Note over API,FS: [FIX ADM12-GAP-01] Merge ONLY provided fields —<br/>never overwrite published/contentType/sourceRef with defaults
    API->>FS: Durable update (Firestore, not local JSON) + audit diff
    API-->>UI: 200 { question } — still draft & official

    A->>UI: Assessments → "Create Assignment" [FIX ADM12-GAP-04]
    UI->>A: Select 10 published PYQs, title, dueDate, timeLimit → Confirm
    UI->>API: POST /api/assignment/teacher/create (SuperAdmin JWT)
    API->>FS: Validate questionIds published → write assignments/{assignmentId}<br/>with assignmentId, joinCode, dueDate, submissions: []
    API-->>UI: 201 { assignmentId, joinCode, shareUrl }
    UI->>A: Show & copy 6-char joinCode → visible in /assessments across all workers [FIX ADM12-GAP-05]
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/questions` | **SuperAdmin JWT** | `examId?`, `subjectId?`, `search?`, `limit?` (1–200, def 50), `offset?` (+ proposed `published?`, `contentType?`, `year?`, `chapterId?`) | `200` → `{ status: true, totalCount, limit, offset, questions: [...] }` (currently full docs incl. answer keys) | `401`, `403`, `422` (`limit > 200`) | `AdminQuestionBankPage` | Error banner + Retry |
| `POST` | `/api/superadmin/questions` | **SuperAdmin JWT** | `PYQQuestionUpsertRequest` (`statementHtml*`, `solutionHtml*`, camelCase) | `201` → `{ status: true, message, question }` | `401`, `403`, `422`; currently sets `hasVideoSolution=True` (`:1326`) | `Add Question` | Keep drawer open on error |
| `PUT` | `/api/superadmin/questions/{question_id}` | **SuperAdmin JWT** | `PYQQuestionUpsertRequest` (**currently overwrites omitted fields with defaults `ADM12-GAP-01`**) | `200` → `{ status: true, message, question }` | `401`, `403`, `404`, `422` | `Edit Question` | **Must preserve `published`/`contentType`/`sourceRef` when omitted** |
| `DELETE` | `/api/superadmin/questions/{question_id}` | **SuperAdmin JWT** | Path `question_id` | `200` → `{ status: true, message }` | `401`, `403`, `404` | Delete `ConfirmDialog` | Show error on failure |
| `POST` | `/api/superadmin/questions/{question_id}/publish` | **SuperAdmin JWT** | `{ published: bool }` (untyped `Dict` today) | `200` → `{ status: true, message, published }` | `401`, `403`, `404` | Publish toggle | Confirm before unpublishing |
| `POST` | `/api/superadmin/questions/import-csv` | **SuperAdmin JWT** | `{ csv: str }` (unbounded today) | `200` → `{ status: true, imported, skipped, errors: string[] (max 10) }` | `400` empty CSV, `401`, `403` | `Import CSV` | **Currently `negativeMarks=+1` & `published=True` (`ADM12-GAP-02`)** |
| `GET` | `/api/superadmin/assessments` | **SuperAdmin JWT** | *(Needs `limit?`, `offset?`, `type?`)* | `200` → `{ status: true, custom_tests: [...], custom_attempts: [...], assignments: [...] }` (**in-memory only today**) | `401`, `403` | `AdminAssessmentsPage` | **Must read Firestore `assignments` + paginate (`ADM12-GAP-05`)** |
| `POST` | `/api/assignment/teacher/create` | **SuperAdmin JWT** (`require_assignment_creator`, `GAP-015`) | `CreateAssignmentRequest { title, subjectId, questionIds[], dueDate?, timeLimitMinutes? }` | `201` → `{ assignmentId, joinCode, shareUrl, title, questionCount, timeLimitMinutes, dueDate }` | `400` no valid published `questionIds`, `401`, `403` (Parent/Teacher/Student) | **`Create Assignment` (missing on Web!)** | Show validation error; never call from Parent portal |
| `GET` | `/api/assignment/student/id/{identifier}/analysis` | Verified principal (creator / SuperAdmin / linked) | Path `identifier` (`assignmentId` or 6-char `joinCode`) | `200` → `AssignmentClassroomAnalytics` | `401`, `403`, `404` | Assignment detail drill-down | Read-only for SuperAdmin |

### Actual JSON Schemas

**`PYQQuestionUpsertRequest` (verified `superadmin_router.py:284-311`):**
```json
{
  "id": null,
  "examId": "jee_main",
  "exam": "JEE Main",
  "subjectId": "physics",
  "subject": "Physics",
  "chapterId": "rotational_motion",
  "chapter": "Rotational Motion",
  "topicId": "moment_of_inertia",
  "topic": "Moment of Inertia & Rolling Motion",
  "year": 2025,
  "shift": "24 Jan Shift 1",
  "type": "MCQ",
  "difficulty": "medium",
  "revisionZone": "high_yield",
  "ncertPages": "Class 11, pp. 164-170",
  "statementHtml": "<p>A solid sphere rolls without slipping…</p>",
  "options": [{ "id": "A", "text": "<p>…</p>" }, { "id": "B", "text": "<p>…</p>" }],
  "correctOption": "B",
  "numericalAnswer": null,
  "numericalTolerance": 0.1,
  "contentType": "practice",
  "sourceRef": null,
  "published": true,
  "correctMarks": 4,
  "negativeMarks": -1,
  "solutionHtml": "<p>Using $v = r\\omega$…</p>",
  "commonMistakeType": "conceptual"
}
```
*(Hazard: `contentType`, `sourceRef`, `published`, `correctOption` defaults overwrite existing values on `PUT` — `ADM12-GAP-01`.)*

**Stored Firestore assignment record (`rfc_notebook_assignment_service.py:935-947` — note camelCase):**
```json
{
  "assignmentId": "as_1a2b3c4d",
  "creatorId": "superadmin_root",
  "title": "Rotational Motion — Weekly Homework",
  "subjectId": "physics",
  "questionIds": ["q_jee_main_2024_ph_01", "q_jee_main_2024_ph_02"],
  "dueDate": "2026-12-23T18:30:00+00:00",
  "timeLimitMinutes": 30,
  "joinCode": "A7K9P2",
  "shareUrl": "https://link.getmarks.app/assignment/student?code=A7K9P2",
  "submissions": [],
  "createdAt": "2026-12-16T09:00:00+00:00"
}
```
*(Web `SuperAdminAssessments.tsx:118, 128` looks for `id`/`assignment_id` and `target_student`/`child_id` → renders `—` and `"All In-Scope"` — `ADM12-GAP-05`.)*

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `Backend/data/pyq_and_colleges.json` (**local JSON file**) | `pyq_questions[]` (full question + answer + solution) | Read from disk on every `/questions` & `/pyq-coverage`; rewritten wholesale by `_save_pyq_dataset` (`:234-243`) | **Migrate `pyq_questions` to Firestore** (`question_bank/{question_id}`) (`ADM00-GAP-03`); paginate/filter at query level; project list summaries without answer keys |
| `question_bank` *(target Firestore)* | `examId`, `subjectId`, `chapterId`, `topicId`, `year`, `type`, `contentType`, `published`, `sourceRef`, `statementHtml`, `options`, `correctOption`, `numericalAnswer`, `solutionHtml`, `correctMarks`, `negativeMarks`, `hasVideoSolution` (honest), `updated_at`, `updated_by` | Currently file-backed | Composite indexes `(examId ASC, subjectId ASC, year DESC)`, `(published ASC, created_at DESC)`, `(chapterId ASC, year DESC)` |
| `assignments` (**Firestore — already written!**) | `assignmentId`, `creatorId`, `title`, `subjectId`, `questionIds[]`, `dueDate`, `timeLimitMinutes`, `joinCode`, `shareUrl`, `submissions[]`, `createdAt` | Written by `_persist_assignment` (`rfc_notebook_assignment_service.py:121, 950, 1122`); **ignored by `/assessments`** (`superadmin_router.py:1782` reads `_ECOSYSTEM_STATE`) | Query `db.collection("assignments").order_by("createdAt", DESC)` with pagination in `/assessments`; index `joinCode` for lookup |
| `_CPYQB_STATE` (**worker memory**) | `custom_tests`, `custom_attempts` | Read by `/assessments` (`:1778-1781`) | Persist custom tests/attempts to Firestore (`custom_tests`, `custom_attempts`) so `/assessments` survives restarts (`ADM00-GAP-03`) |
| `audit_events` | `CREATE_PYQ`, `UPDATE_PYQ`, `DELETE_PYQ`, `PUBLISH_PYQ`, `UNPUBLISH_PYQ`, `IMPORT_PYQ_CSV`, `CREATE_ASSIGNMENT` | Best-effort `_log_audit` | Add `CREATE_ASSIGNMENT` audit in `create_teacher_assignment`; structured diffs (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_question_dtos.dart`):**
   - `AdminQuestionSummaryDto` (list view — no answer fields) and `AdminQuestionDetailDto` / `QuestionUpsertDto` (editor — **includes `published`, `contentType`, `sourceRef`** so edits never drop them, `ADM12-GAP-01`).
   - `CsvImportResultDto` (`imported`, `skipped`, `errors`, `errorReportUrl?`).
   - `AdminAssignmentDto` (**camelCase** `assignmentId`, `creatorId`, `title`, `subjectId`, `questionIds`, `dueDate`, `timeLimitMinutes`, `joinCode`, `shareUrl`, `submissionCount`, `createdAt`), `CreateAssignmentRequestDto` / `CreateAssignmentResponseDto`, `AdminCustomTestSummaryDto`, `AdminCustomAttemptDto`.
2. **Repository & Controllers:**
   - `SuperAdminRepository`: paginated/filtered `getQuestions`, `getQuestion(id)`, `createQuestion`, `updateQuestion` (sends full preserved state or `PATCH`), `deleteQuestion`, `setQuestionPublished`, `importQuestionsCsv` (with size guard), `getAssessments`, `createAssignment`, `getAssignmentAnalysis`.
   - `AdminQuestionBankController` (autoDispose): 300ms debounced search, filters incl. `published`/`contentType`/`year`, `offset`/`limit` pagination, stale-response guard.
   - `AdminAssessmentsController` (autoDispose): paginated tabs + `createAssignment()` flow with question picker.
3. **UI (`admin_question_bank_page.dart`, `admin_assessments_page.dart`):**
   - Light Lavender `GlassCard` filters + paginated tables/cards + full-screen editor sheet on phone (`max-w-2xl` drawer on tablet/desktop) with `flutter_math_fork` sanitized preview (already in `pubspec.yaml`).
   - Editor preserves `published`/`contentType`/`sourceRef`; new questions default to `published: false` (draft) and `hasVideoSolution: false`.
   - CSV import sheet with **Download Template**, `defaultPublished=false`, `defaultNegativeMarks=-1`, and row-error list.
   - Assessments page has a prominent **`Create Assignment`** button (SuperAdmin-only) → question picker → success dialog with copyable `joinCode` & `shareUrl`.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Fix `PUT /questions/{id}` to preserve omitted fields (`exclude_unset=True` or explicit patch model) & stop hardcoding `hasVideoSolution=True` (`ADM12-GAP-01`).
   - Fix CSV import (`negativeMarks=-1`, NAT `numericalAnswer`, `published` from CSV/default `False`, chunked/ordered insert, size cap) (`ADM12-GAP-02`).
   - Migrate `pyq_questions` & custom tests to Firestore and read `assignments` from Firestore in `/assessments` with pagination (`ADM12-GAP-05`/`06`).
   - Add Pydantic validators (`negativeMarks <= 0`, MCQ/NAT invariants, bounded HTML) & typed `PublishRequest` (`ADM12-GAP-07`).
5. **Web fixes (`SuperAdminQuestions.tsx`, `SuperAdminAssessments.tsx`, `api.ts`):**
   - Include `published`, `contentType`, `sourceRef` in `handleOpenEdit` (`:251-274`); add `Previous`/`Next` pagination + 300ms search debounce + status/year filters (`ADM12-GAP-03`).
   - Fix CSV import defaults (`negativeMarks=-1`, NAT columns, draft mode) + template download + full error report (`ADM12-GAP-02`).
   - Add **`Create Assignment`** modal to `SuperAdminAssessments.tsx` (`ADM12-GAP-04`) and fix camelCase columns (`assignmentId`, `joinCode`, `dueDate`, `submissions.length`) (`ADM12-GAP-05`).
   - Accessible drawers, server-only audit, Light Lavender re-theme (`ADM12-GAP-07`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Stop edit-time metadata loss & fake video flags (`ADM12-GAP-01`):** Make `PUT /questions/{id}` merge only explicitly provided fields; include `published`/`contentType`/`sourceRef` in Web `handleOpenEdit`; set `hasVideoSolution` only when a real video ID is supplied | Editing a draft or official PYQ never publishes it or strips authenticity/source | `ADM-00` approved; Web + backend same PR |
| **2** | **Fix CSV import grading & draft staging (`ADM12-GAP-02`):** Default `negativeMarks=-1` (reject positive), parse `numericalAnswer`/`numericalTolerance`, honor `published` (default `False`), preserve row order without O(N²) inserts, enforce row/byte caps & return full downloadable error report | Safe bulk imports that never reward wrong answers or force-publish unverified rows | Step 1 |
| **3** | **Migrate question bank & assessments to durable Firestore (`ADM12-GAP-05`, `ADM12-GAP-06`):** Move `pyq_questions` and custom tests/attempts to Firestore with dry-run backfill; update `/assessments` to query Firestore `assignments` (camelCase) with pagination; strip answer keys from question list payloads | CMS & assessments survive restarts/redeploys and work identically across all workers | `PAR-19` Wave 0 coordination; dry-run approval (`PAR19-GAP-01`) |
| **4** | **Add validation & SuperAdmin Create Assignment UI (`ADM12-GAP-04`, `ADM12-GAP-07`):** Add Pydantic question validators & typed `PublishRequest`; add `Create Assignment` modal to `SuperAdminAssessments.tsx` and fix camelCase columns; confirm unpublish | Working homework-code creation for the authorized role & validated content | Step 3; `GAP-015` policy |
| **5** | **Fix Web Question Bank pagination/debounce/a11y/theme (`ADM12-GAP-03`, `ADM12-GAP-07`):** Add pager, 300ms debounce, status/year filters, accessible drawers, Light Lavender tokens | Complete, fast Web Question & Assessment Management | Steps 1–4 |
| **6** | **Build Flutter Test & Question Management:** DTOs, repository, Question Bank CMS + CSV import + Assessments/Create Assignment screens, tests | Full Test & Question Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Edit preserves draft & official metadata | Backend integration + Web DOM + Flutter widget | Seed question `{published: false, contentType: "official", sourceRef: "NTA 2024"}` → edit only `statementHtml` via Web/Flutter | Saved question still has `published == false`, `contentType == "official"`, `sourceRef == "NTA 2024"` (`ADM12-GAP-01`) |
| Honest video flag | Backend API | `POST /questions` without video → inspect `GET /api/cpyqb/questions` | `hasVideoSolution == false` (never fabricated `True`/`vdo_*`) (`ADM12-GAP-01`) |
| CSV import grading & NAT safety | Backend integration | Import CSV with MCQ row (no `negativeMarks`) and NAT row (`type=NAT, numericalAnswer=42.5`) | MCQ has `negativeMarks == -1` (wrong answer deducts, never `+1`); NAT has `numericalAnswer == 42.5` and no `"A"` key; rows imported as `published == false` unless explicitly published (`ADM12-GAP-02`) |
| CSV size/order/error report | Backend API | Import 1,000-row CSV with 15 bad rows | Order preserved; all 15 row errors retrievable (not truncated to 10); >cap rejected with `413`/`422` (`ADM12-GAP-02`) |
| Question pagination & filters beyond 50 | Backend + Web DOM + Flutter widget | Seed 120 questions → filter `published=false` → page 2 → type search rapidly | All 120 reachable via pager; search debounced (1 request per pause); `totalCount` accurate (`ADM12-GAP-03`) |
| SuperAdmin Create Assignment E2E | Backend + Web DOM + Flutter widget | SuperAdmin opens Assessments → `Create Assignment` → picks 3 published PYQs → submits → student joins with `joinCode` | `201` returns `joinCode`; assignment visible in `/assessments` **after backend restart**; UI shows real `assignmentId`, `joinCode`, `dueDate`; Parent/Student create → `403` (`ADM12-GAP-04`/`05`) |
| Cross-worker durability & list sanitization | Backend integration | Create question → hit second worker / restart → `GET /questions` | Question persists; list items contain **no** `correctOption`/`numericalAnswer`/`solutionHtml` (`ADM12-GAP-06`) |
| Validation & RBAC | Backend security | Positive `negativeMarks`, MCQ without `correctOption`, NAT without `numericalAnswer`, untyped publish body, Parent JWT on any CMS route | `422` on invalid payloads; `403` for non-SuperAdmin (`ADM12-GAP-07`) |
| Light Lavender & responsive | Golden + device | Render Question Bank & Assessments at `360×800` & `1440×900` | Responsive Light Lavender UI with zero `slate-900` panels (`ADM12-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM12-GAP-01` (P1 — Editing a question silently re-publishes drafts, strips `official` status & wipes `sourceRef`; `POST` fakes video solutions):**
   - **Evidence:** `SuperAdminQuestions.tsx:251-274` omits `published`, `contentType`, and `sourceRef` when building `editingQuestion`. `PUT /questions/{id}` (`superadmin_router.py:1350-1352`) merges `request.model_dump()`, overwriting stored values with Pydantic defaults `published=True` (`:307`), `contentType="practice"` (`:305`), `sourceRef=None` (`:306`). `POST /questions` (`:1326-1327`) hardcodes `hasVideoSolution=True` and `videoContentId=f"vdo_{q_id}"` with no video.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`.
   - **Required fix:** Merge only provided fields on update, include metadata in the Web edit form, and set video flags only when a real video exists.

2. **`ADM12-GAP-02` (P1 — CSV import defaults `negativeMarks` to `+1`, forces `published=True`, and drops NAT answers):**
   - **Evidence:** `import_pyq_csv` (`superadmin_router.py:1459`) sets `"negativeMarks": int(row.get("negativeMarks") or 1)` (rewards wrong answers); `:1454` defaults `correctOption="A"` and never parses `numericalAnswer`/`numericalTolerance`; `:1460` hardcodes `published=True`; `:1451` uses `"medium_yield"`; `:1462` O(N²) prepend reverses order; `csv` unbounded; `errors[:10]` truncated (`:1471`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`.
   - **Required fix:** Default `negativeMarks=-1` (reject positive), support NAT, stage as drafts by default, preserve order, and enforce size/row caps with full error reporting.

3. **`ADM12-GAP-03` (P1 — Question CMS stuck at first 50 questions, no search debounce & unconfirmed unpublish):**
   - **Evidence:** `SuperAdminQuestions.tsx:53-74` never passes `limit`/`offset` and has no pagination controls (backend defaults `limit=50`, `superadmin_router.py:1270`); fires `fetchQuestions` on every `search` keystroke (`:70-74`); `handlePublishToggle` (`:94-105`) unpublishes without confirmation; backend lacks `published`/`contentType`/`year` filters (`:1266-1293`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Add pagination controls, 300ms debounce, status/year filters, and unpublish confirmation.

4. **`ADM12-GAP-04` (P1 — Role-UI inversion: SuperAdmin-only assignment creation (`GAP-015`) has a Read-Only UI while Parents get a `403` builder):**
   - **Evidence:** `POST /api/assignment/teacher/create` is SuperAdmin-only (`marks_router.py:155-173, 568-580`), yet `SuperAdminAssessments.tsx:172` renders *"Platform Assessments & Assignments (Read-Only)"* with no Create button — while Parent Web/Flutter expose a builder that receives `403` (`PAR00-GAP-03`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminAssessments.tsx`, Parent Web/Flutter homework UI (`PAR00-GAP-03`).
   - **Required fix:** Add `Create Assignment` UI to SuperAdmin Assessments and restrict Parent UI to code lookup/analytics unless policy changes.

5. **`ADM12-GAP-05` (P1 — `/assessments` reads in-memory dicts instead of Firestore `assignments`, and assignment columns use wrong key casing):**
   - **Evidence:** `superadmin_router.py:1778-1782` reads `_CPYQB_STATE` and `_ECOSYSTEM_STATE["assignments"]` — even though `_persist_assignment` writes Firestore `assignments/{assignmentId}` (`rfc_notebook_assignment_service.py:117-121, 950`) — so assignments vanish from admin after restart. Records use camelCase (`assignmentId`, `joinCode`, `dueDate`, `submissions`), while `SuperAdminAssessments.tsx:118, 128, 134` reads `id ?? assignment_id`, `target_student ?? child_id`, `status` → renders `—`, `"All In-Scope"`, and `ACTIVE`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminAssessments.tsx`.
   - **Required fix:** Query Firestore `assignments` (and persist custom tests) with pagination; bind columns to camelCase keys.

6. **`ADM12-GAP-06` (P1 — Local JSON question store lost on redeploy & inconsistent across workers; list endpoints return full answer keys):**
   - **Evidence:** `_save_pyq_dataset` (`superadmin_router.py:234-243`) rewrites local `pyq_and_colleges.json` and reloads only the current worker; `GET /questions` re-reads disk per request (`:1274`) and returns full question docs including `correctOption`/`solutionHtml` (`:1291`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/cpyqb_ctg_service.py`.
   - **Required fix:** Migrate question bank to Firestore with query-level pagination and summary projections.

7. **`ADM12-GAP-07` (P2 — Unvalidated question inputs, untyped publish body & Web drawer a11y/dark theme):**
   - **Evidence:** `PYQQuestionUpsertRequest` (`superadmin_router.py:284-311`) has no bounds on `year`, `negativeMarks`, `type`, or HTML lengths/sanitization; `publish` takes `Dict[str, Any]` (`:1385`). `SuperAdminQuestions.tsx:650-940` drawer lacks Escape/focus-trap/backdrop close, duplicates `logLocalAudit`, and uses dark `bg-slate-900/950` / `text-white`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`.
   - **Required fix:** Add Pydantic model validators, typed `PublishRequest`, accessible drawers, and Light Lavender tokens.

8. **`ADM12-GAP-08` (P1 — Flutter Test & Question Management missing & missing CMS regression tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `test_phase4_superadmin.py:207-216` tests only `/questions` limit bounds — no tests for PUT metadata preservation, CSV `negativeMarks` sign/NAT handling, or SuperAdmin assignment creation UI.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 6 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Draft → Review → Publish workflow:** Require `sourceRef` + `solutionHtml` + preview before allowing `published=true` or `contentType="official"`, and show open student reports (`ADM-18`) as a badge on question rows.
- **Assignment expiry display:** Derive `status` (`active` / `expired` / `closed`) from `dueDate` vs now, and allow SuperAdmin to extend `dueDate` or close submissions early.

---

## Unresolved Questions for Owner

1. **Assignment policy confirmation:** Keep assignment creation **SuperAdmin-only** (`GAP-015`) and add the Create Assignment UI to SuperAdmin Assessments (removing the Parent builder), or open creation to Parents/Teachers?
2. **Default import state:** Should CSV imports always land as **unpublished drafts** (`published=false`) for review before going live (recommended)?
3. **Custom tests persistence:** Approve persisting `_CPYQB_STATE` custom tests/attempts to Firestore so SuperAdmin Assessments survives restarts?
