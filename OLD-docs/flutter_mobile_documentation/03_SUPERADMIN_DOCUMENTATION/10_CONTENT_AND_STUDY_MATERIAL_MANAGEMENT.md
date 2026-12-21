# ADM-10 — Content & Study Material Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-10` |
| **Module Name** | Content & Study Material Management (Revision Flashcards, College Cutoffs, PYQ Source PDFs & Study Materials) |
| **Persona** | SuperAdmin (`role: "superadmin"`) curating content consumed by Student & Parent portals |
| **Priority** | **P1** (**College cutoff save wipes other categories for that year & silently `200`s on unknown branch** `ADM10-GAP-01`; **PYQ PDFs stored on ephemeral local disk with no download URL & pre-check RAM buffering** `ADM10-GAP-02`; **Flashcard CMS returns `200` on Firestore failure, lacks update & pre-fills sample content** `ADM10-GAP-03`) · **P2** (**unvalidated inputs, hardcoded 2023–2025 years & missing MHT-CET categories** `ADM10-GAP-04`; **no Study Material CMS** `ADM10-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-12` (`12_TEST_AND_QUESTION_MANAGEMENT.md` — PYQ JSON durability `ADM00-GAP-03`, PDF upload button in `SuperAdminQuestions.tsx`), `ADM-11` (`11_SUBJECT_AND_SYLLABUS_MANAGEMENT.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `STU-06` (Study Materials), `STU-07` (PYQ/NCERT), `STU-14` (Flashcards), `STU-17` (Rank & Cutoffs) |
| **Current implementation status** | **Backend:** `/flashcards*` (`superadmin_router.py:1675-1733`), `/colleges*` (`:1734-1774`), `/pyq-documents*` (`:1612-1669`) exist — **but cutoff updates replace the entire year dict, PDFs write to local disk without a retrieval URL, flashcard writes swallow Firestore failures into `200`, inputs are unvalidated, and study materials have zero admin endpoints** (`ADM10-GAP-01`–`05`) · **Web:** `SuperAdminContent.tsx` manages flashcards (with sanitized `LatexRenderer` preview & typed-ID delete) and college cutoffs, while `SuperAdminQuestions.tsx:147` holds the PDF upload button — **but cutoff saves wipe sibling categories, years are hardcoded to 2023–2025, MHT-CET categories are missing, new flashcards pre-fill sample Gauss's Law text, uploaded PDFs are never listed, drawers lack focus/Escape handling, and styling is dark `slate-900/950`** (`ADM10-GAP-01`/`04`/`06`) · **Flutter:** **Not implemented** (`ADM10-GAP-07`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:314-330`, `:1612-1774`), `Backend/routers/study_materials_router.py` (`:146-252`), `Backend/routers/sathee_ai_router.py` (`:183-202`), `Backend/services/{rfc_notebook_assignment_service,cpyqb_ctg_service,study_materials_service}.py`, `Frontend_Website/src/superadmin/pages/{SuperAdminContent,SuperAdminQuestions}.tsx` (`:140-160`), `Frontend_Website/src/superadmin/{api.ts,types.ts,localAudit.ts}`, `Backend/tests/test_phase4_superadmin.py` (`:175-206`) |

---

## B. Module Purpose

Content & Study Material Management lets SuperAdmins keep eKLAVYA's learning and admissions reference content accurate and durable:

1. **Revision Flashcards (RFC):** Create, preview (sanitized LaTeX), edit, list/filter, and delete formula/concept flashcards that students use for rapid revision.
2. **College Cutoffs & Seats:** Maintain branch-wise, category-wise closing ranks and seat counts across years (JEE Main/Advanced, NEET, MHT-CET) **without overwriting sibling categories**.
3. **Official PYQ Source Papers:** Upload official question-paper PDFs to durable cloud storage, list/search past uploads, and link them as verified source references for transcribed PYQs.
4. **Study Materials:** Curate topic notes, video lectures, NCERT/exemplar references, and practice sets (currently **no admin CMS exists** — `ADM10-GAP-05`).

**Expected outcome:** Every content edit is validated, durably persisted in shared cloud storage (surviving restarts, redeploys, and multi-worker routing), reflected honestly in the UI, and rendered consistently in the Light Lavender design system on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 College Cutoffs (`GET /colleges`, `PUT /colleges/{college_id}` — `superadmin_router.py:1734-1774`)

- **Read (`:1734-1739`):** `load_pyq_dataset().get("colleges", [])` — returns full college list unbounded.
- **Update (`:1743-1769`):**
  - `CollegeCutoffUpdateRequest` (`:326-330`): `{ branchCode: str, year: str = "2025", cutoffs: Dict[str, int], seats?: int }`.
  - **Data-loss bug (`ADM10-GAP-01`):** `:1756` executes `br.setdefault("cutoffs", {})[request.year] = request.cutoffs` — **replaces the entire category map for that year**. Web sends `cutoffs: { [cutoffCategory]: Number(cutoffRank) }` (`SuperAdminContent.tsx:131-133`), so updating `EWS` rank for 2025 **deletes `OPEN`, `OBC-NCL`, `SC`, `ST` ranks for 2025** on that branch!
  - **Silent no-op (`ADM10-GAP-01`):** If `college_id` exists but `branchCode` matches no branch (`:1754-1758`), `target_college` is truthy → writes the unchanged dataset and returns **`200 OK "College cutoffs updated"`** without changing anything.
  - **Durability (`ADM00-GAP-03`):** `_save_pyq_dataset(dataset)` (`:1763`) writes local JSON `pyq_and_colleges.json` + hot-reloads only the current worker.
- **Web drawer limitations (`SuperAdminContent.tsx:122-147`, `:434-556`):**
  - `cutoffYear` dropdown is **hardcoded to `2025`, `2024`, `2023`** (`:489-491`) — cannot enter 2026 cutoffs.
  - Category dropdown (`:502-506`) has only `OPEN`, `EWS`, `OBC-NCL`, `SC`, `ST` — **omits MHT-CET categories** (`OBC`, `VJ-DT`, `NT`, `SBC`, etc., cf. `sathee_ai_router.py:190`).
  - `parseInt(e.target.value) || 0` (`:519`) allows `0` or negative ranks/seats; no `min={1}`.

### C.2 PYQ Source Documents (`POST /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents` — `:1612-1669`)

- **`POST /pyq-documents` (`:1612-1621`):** Unconditional **`400` stub** (*"Use POST /api/superadmin/pyq-documents/upload with multipart form data."*).
- **`POST /pyq-documents/upload` (`:1627-1660`):**
  - Validates only `file.filename.lower().endswith(".pdf")` (`:1635`) — no MIME or `%PDF-` magic-byte check; `examId` & `year` unvalidated (`int` accepts any year).
  - **Memory buffering (`ADM10-GAP-02`):** `content = await file.read()` (`:1642`) reads the **entire upload into RAM before** checking `len(content) > 25 * 1024 * 1024` (`:1643`).
  - **Ephemeral storage & no retrieval URL (`ADM10-GAP-02`):** Writes bytes to local disk `Backend/local_data/uploads/pyq/{doc_id}_{safe_name}` (`:1637-1646`) and stores only `meta` (`document_id`, `filename`, `examId`, `year`, `sourceRef`, `size_bytes`, `uploaded_at`, `note`) in Firestore `pyq_documents/{doc_id}` (`:1657-1658`). On Docker redeploy or another worker, **the PDF bytes are gone**; no endpoint returns a download/preview URL.
- **`GET /pyq-documents` (`:1664-1669`):** `.limit(200).stream()` — unsorted, no pagination, no `examId`/`year` filter, no delete endpoint.
- **Web placement:** Upload button lives in `SuperAdminQuestions.tsx:147` (`POST /api/superadmin/pyq-documents/upload`), **not** `SuperAdminContent.tsx`, and **no Web screen ever calls `GET /api/superadmin/pyq-documents`** — uploaded papers cannot be viewed or verified in the UI (`ADM00-GAP-05`).

### C.3 Revision Flashcards (`GET`/`POST /flashcards`, `DELETE /flashcards/{card_id}` — `:1674-1733`)

- **List (`:1675-1679`):** Returns all `eco.cards` unbounded (no subject/chapter filter or pagination).
- **Create (`:1683-1708`):**
  - `FlashCardCreateRequest` (`:314-323`): `cardId?`, `subjectId`, `chapterId`, `chapterName`, `topicName`, `title`, `frontText`, `backFormulaHtml`, `keyTakeaways: List[str] = []` — **no length caps or HTML sanitization**.
  - Inserts into `CURATED_FLASHCARDS` in-memory list (`:1699`) first, then tries `db.collection("curated_flashcards").document(cid).set(...)` inside `try/except` that only logs (`:1701-1705`) — **returns `200 OK` even if Firestore write failed**, so the card disappears on restart (`ADM10-GAP-03`).
- **Delete (`:1712-1730`):** Removes from memory and writes `{deleted: true}` tombstone to Firestore inside `try/except` (`:1722-1728`) — **returns `200 OK` even if tombstone persistence failed** (deleted card resurrects on restart).
- **No Update endpoint:** `PUT/PATCH /flashcards/{card_id}` does not exist — fixing a typo requires deleting and recreating (`ADM10-GAP-03`).
- **Web drawer (`SuperAdminContent.tsx:41-50`, `:325-432`):**
  - **Pre-filled sample content (`ADM10-GAP-03`):** `newCard` state initializes with hardcoded *"Gauss’s Law & Hollow Conductor"* prompt and LaTeX — opening `Add Flashcard` and clicking `Save Flashcard` without editing publishes that sample card under a fresh `rfc_custom_<hex6>` ID.
  - `keyTakeaways` is never exposed in the form (always `[]`).
  - Good: uses `LatexRenderer` for live sanitized preview (`:410`) and typed-ID `ConfirmDialog` for delete (`:559-569`).

### C.4 Study Materials (`study_materials_router.py:146-252`)

- Student/linked-parent read endpoints: `GET /resolve`, `GET /material/{material_id}`, `GET /progress`; Student-only writes: `POST /progress`, `POST /practice/{set_id}/submit`.
- Content comes from `StudyMaterialsService._by_id` (bundled dataset). **Zero SuperAdmin CMS endpoints** exist to add or update study notes, video URLs, NCERT links, or practice sets (`ADM10-GAP-05`).

### C.5 Shared Web UX & Flutter Status

- **Drawers & theme (`ADM10-GAP-06`):** `SuperAdminContent.tsx` drawers (`:326-556`) have no Escape key handler, focus trap, or backdrop click close; duplicate `logLocalAudit` calls (`:91, 97, 111, 117, 138, 144`); dark `bg-slate-900`, `bg-slate-950`, `text-white` classes throughout.
- **Flutter (`ADM10-GAP-07`):** **Not implemented** — no admin content screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Flashcard Directory & Filter | Browse/search flashcards by subject & chapter | Open Content → Flashcards | Paginated, filterable list with LaTeX preview | Web: Partially implemented (P2) · Flutter: Not implemented | `GET /api/superadmin/flashcards` (+ `subject_id`/`chapter_id`/`limit`/`offset`) | SuperAdmin JWT | Unbounded list (`ADM10-GAP-03`) |
| Create / Edit Flashcard | Add or fix a formula/concept card with key takeaways | `Add Flashcard` / `Edit` → fill blank form → preview → Save | Blank form by default; validated lengths; sanitized HTML; **fails with `500` if Firestore write fails**; durable across workers | Web: **False success on FS error (P1)** · Flutter: Not implemented | `POST /flashcards`, `PUT /flashcards/{id}` (missing) | SuperAdmin JWT | `200` on FS failure (`ADM10-GAP-03`); pre-filled sample text (`ADM10-GAP-03`); no update endpoint; unbounded fields (`ADM10-GAP-04`) |
| Delete Flashcard | Tombstone a card with typed-ID confirmation | `Delete` → type `cardId` → confirm | Durable tombstone (`500` on FS failure); removed across all workers | Web: Partially implemented (P1) · Flutter: Not implemented | `DELETE /flashcards/{card_id}` | SuperAdmin JWT | `200` on tombstone failure (`ADM10-GAP-03`); per-worker memory drift |
| College & Branch Cutoff Editor | Update closing ranks per year & category + seats without losing sibling categories | `Edit Cutoffs` → pick branch/year → edit categories → Save | **Merges** category ranks (`cutoffs.{year}.{category}`); `404` on unknown branch; any valid year incl. 2026 & MHT-CET; durable Firestore storage | Web: **Data-loss bug (P1)** · Flutter: Not implemented | `GET /colleges`, `PUT /colleges/{id}` (or `PATCH /colleges/{id}/branches/{code}/cutoffs`) | SuperAdmin JWT | Overwrites whole year dict (`ADM10-GAP-01`); silent `200` on unknown branch; local JSON storage (`ADM00-GAP-03`); 2023–25 only & no MHT-CET (`ADM10-GAP-04`) |
| PYQ Source PDF Upload & Library | Upload official paper PDFs to cloud storage & list/search past uploads | Upload PDF → view/download in document library | Streamed upload to Cloud Storage/Firebase Storage; magic-byte + size check before buffering; signed download URL; paginated list | Web: **Ephemeral disk, no list/download (P1)** · Flutter: Not implemented | `POST /pyq-documents/upload`, `GET /pyq-documents`, `GET /pyq-documents/{id}/url`, `DELETE /pyq-documents/{id}` | SuperAdmin JWT | Local disk loss (`ADM10-GAP-02`); RAM buffering before size check; no download URL or Web library (`ADM10-GAP-02`) |
| Study Material CMS | Curate topic notes, videos, NCERT links & practice sets | Content → Study Materials → Edit | Admin CRUD persisted to Firestore | **Not implemented** (P2) | None (`study_materials_router.py` has no admin routes) | SuperAdmin JWT | Bundled read-only dataset (`ADM10-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminContentManagementPage` (Web `/superadmin/content` · Flutter `/superadmin/content`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminContentManagementPage` (Web `SuperAdminContent.tsx`; new Flutter `features/superadmin/presentation/pages/admin_content_management_page.dart`) with 3 tabs: **Flashcards**, **College Cutoffs**, **Source Papers** (+ **Study Materials** if `ADM10-GAP-05` approved) |
| **2. Screen purpose** | Curate durable flashcards, branch/category cutoffs, and official PYQ source papers with honest persistence feedback |
| **3. Entry point** | SuperAdmin shell → `Content & Cutoffs` (`/superadmin/content`); deep links `?tab=cutoffs&college_id=`, `?tab=papers` |
| **4. Navigation destination** | `Source Papers` → upload sheet / PDF preview; `View Student Flashcards` → preview Student RFC view (`STU-14`); `Cutoffs` → Student Rank & Cutoffs preview (`STU-17`) |
| **5. UI layout** | Light Lavender `GlassBackground` + `GlassCard` tab bar (`Flashcards`, `College Cutoffs`, `Source Papers`). Filter bar per tab (search + subject/chapter or exam/year filters + pagination). Flashcards: table/cards with subject chip, chapter, title, front preview, `Edit` & `Delete`. Cutoffs: college table → `Edit Cutoffs` drawer showing an **editable category grid for the selected year** (all existing categories pre-populated so saving never wipes siblings) + `Add Year` / `Add Category`. Source Papers: upload dropzone + paginated table (`filename`, `exam`, `year`, `size`, `uploaded_at`, `View/Download`, `Delete`) |
| **6. Header and app bar** | Title `Content & Study Materials`, subtitle *"Manage revision flashcards, college cutoffs, and official PYQ source papers"*, `Refresh` |
| **7. Buttons and actions** | `Add Flashcard` (opens **blank** form — never pre-filled sample content, `ADM10-GAP-03`), `Edit` / `Delete` (typed-ID confirm), `Edit Cutoffs`, `Upload PDF`, `Download` / `Delete` paper |
| **8. Forms and input fields** | Flashcard: `subjectId` select, `chapterName`, `topicName`, `title` (1–160 chars), `frontText` (1–2,000), `backFormulaHtml` (1–4,000 + sanitized LaTeX preview), `keyTakeaways` chip list (≤10, each ≤300). Cutoffs: `branchCode` select, `year` number (`2000..currentYear+1`, default current year), per-category closing rank (`int ≥ 1`), `seats` (`int ≥ 0`). Upload: `file` (`.pdf`, ≤25 MB), `examId` select (incl. `mht_cet`), `year` (`2000..currentYear+1`), `sourceRef` |
| **9. Validation rules** | Client + server bounds on all text fields; `cutoffs` rank `ge=1`; unknown `branchCode` → `404`; **merge** category cutoffs (`cutoffs[year].update(request.cutoffs)`) instead of replacing (`ADM10-GAP-01`); verify `%PDF-` magic bytes & stream to storage with a hard byte cap before writing (`ADM10-GAP-02`); **return `500`/`503` if durable write fails** — never `200` (`ADM10-GAP-03`) |
| **10. Loading state** | Skeleton tables on initial load; per-row/drawer spinner while saving; upload progress bar for PDFs |
| **11. Empty state** | *"No flashcards match these filters"* + `Add Flashcard`; *"No source papers uploaded yet"* + dropzone CTA |
| **12. Error state** | Persistence failure → keep drawer open with entered data intact and show *"Save failed — changes were not persisted. Please retry."* (`ADM10-GAP-03`); `413`/`400` on oversize/invalid PDF |
| **13. Success state** | `SnackBar` + refreshed list; LaTeX preview rendered sanitized |
| **14. Responsive behaviour** | Phone: stacked cards & full-screen bottom-sheet editors; Tablet/Desktop: filterable tables & side drawers (`max-w-xl`) |
| **15. Accessibility requirements** | Focus-trapped drawers/dialogs with Escape & backdrop close and focus restoration (`ADM10-GAP-06`); labeled inputs; upload dropzone keyboard-accessible |
| **16. API calls triggered** | `GET/POST /api/superadmin/flashcards`, `PUT`/`DELETE /flashcards/{id}`; `GET /colleges`, `PUT`/`PATCH /colleges/{id}`; `GET /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents/{id}/url`, `DELETE /pyq-documents/{id}` |
| **17. Data displayed** | Flashcard fields, college/branch/cutoff maps, document metadata + signed URL |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); all mutations audited server-side |

### E.2 Safe Cutoff Merge & Durable CMS Write Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminContentManagementPage
    participant API as FastAPI /api/superadmin
    participant FS as Firestore / Cloud Storage

    A->>UI: Edit Cutoffs → IIT Bombay → CSE → Year 2025
    UI->>UI: Pre-populate ALL existing categories for 2025 (OPEN, OBC-NCL, SC, ST, EWS)
    A->>UI: Change EWS rank → Save
    UI->>API: PATCH /colleges/iit_bombay/branches/CSE/cutoffs { year: "2025", cutoffs: { EWS: 2500 } }
    Note over API,FS: [FIX ADM10-GAP-01] Verify college & branch exist (404 if not);<br/>merge cutoffs["2025"]["EWS"] = 2500 in Firestore — preserve OPEN/OBC/SC/ST
    API->>FS: Transactional update + audit_events (old → new diff)
    alt Durable write fails
        API-->>UI: 503 "Cutoff update could not be persisted" [FIX ADM10-GAP-03]
        UI->>A: Keep drawer open with error — never show false success
    else Success
        API-->>UI: 200 { college }
        UI->>A: SnackBar + refresh — all 5 categories intact across all workers
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/flashcards` | **SuperAdmin JWT** | *(Needs `subject_id?`, `chapter_id?`, `limit?`, `offset?`)* | `200` → `{ status: true, totalCount, cards: [...] }` | `401`, `403` | Flashcards tab | Error banner + Retry |
| `POST` | `/api/superadmin/flashcards` | **SuperAdmin JWT** | `FlashCardCreateRequest` `{ cardId?, subjectId, chapterId, chapterName, topicName, title, frontText, backFormulaHtml, keyTakeaways? }` | `201` → `{ status: true, message, card }` | `401`, `403`, `422`; **currently `201` even if Firestore write fails (`ADM10-GAP-03`)** | `Add Flashcard` | **Must return `503` on durable-write failure** |
| `PUT` / `PATCH` | `/api/superadmin/flashcards/{card_id}` *(missing)* | **SuperAdmin JWT** | Partial card fields | Updated card | `401`, `403`, `404`, `503` | `Edit Flashcard` | **NOT IMPLEMENTED** (`ADM10-GAP-03`) |
| `DELETE` | `/api/superadmin/flashcards/{card_id}` | **SuperAdmin JWT** | Path `card_id` | `200` → `{ status: true, message }` | `401`, `403`, `404`; **currently `200` even if tombstone write fails** | Delete `ConfirmDialog` | **Must return `503` on tombstone failure** |
| `GET` | `/api/superadmin/colleges` | **SuperAdmin JWT** | *(Needs `exam?`, `search?`, `limit?`, `offset?`)* | `200` → `{ status: true, totalCount, colleges: [...] }` | `401`, `403` | Cutoffs tab | Error banner + Retry |
| `PUT` / `PATCH` | `/api/superadmin/colleges/{college_id}` | **SuperAdmin JWT** | `{ branchCode, year, cutoffs: { CATEGORY: rank }, seats? }` | `200` → `{ status: true, message, college }` | `401`, `403`, `404` unknown college (**currently `200` on unknown branch!**), `422` rank `< 1` | `Edit Cutoffs` drawer | **Must merge categories & `404` unknown branch (`ADM10-GAP-01`)** |
| `POST` | `/api/superadmin/pyq-documents` | **SuperAdmin JWT** | — | **Always `400`** *"Use POST /api/superadmin/pyq-documents/upload…"* (`:1621`) | `400`, `401`, `403` | — | Stub — deprecate/remove after migration |
| `POST` | `/api/superadmin/pyq-documents/upload` | **SuperAdmin JWT** | `multipart/form-data`: `file` (PDF ≤25 MB), `examId`, `year`, `sourceRef` | `200` → `{ status: true, message, document: { document_id, filename, examId, year, sourceRef, size_bytes, uploaded_at, note, download_url? } }` | `400` non-PDF / >25 MB, `401`, `403`, `413`, `503` storage failure | `SuperAdminQuestions.tsx:147` / Source Papers tab | **Must stream to Cloud Storage & return signed URL (`ADM10-GAP-02`)** |
| `GET` | `/api/superadmin/pyq-documents` | **SuperAdmin JWT** | *(Needs `examId?`, `year?`, `limit?`, `offset?`)* | `200` → `{ status: true, totalCount, documents: [...] }` (`.limit(200)` unsorted today) | `401`, `403` | Source Papers tab (**no Web caller today**) | Add pagination + signed URLs |

### Actual JSON Schemas

**`POST /api/superadmin/flashcards` — Request (`FlashCardCreateRequest`, `superadmin_router.py:314-323`):**
```json
{
  "subjectId": "physics",
  "chapterId": "electrostatics",
  "chapterName": "Electrostatics",
  "topicName": "Gauss's Law",
  "title": "Gauss's Law & Hollow Conductor",
  "frontText": "State Gauss's Law and explain the field inside a hollow conductor.",
  "backFormulaHtml": "$\\oint \\vec{E} \\cdot d\\vec{A} = \\frac{q_{enc}}{\\varepsilon_0}$. Inside a hollow conductor $q_{enc}=0 \\implies \\vec{E}=0$.",
  "keyTakeaways": ["Electric field inside a hollow conductor in electrostatic equilibrium is zero."]
}
```
**`201 Created`:** `{ "status": true, "message": "Flashcard added to RFC deck", "card": { "cardId": "rfc_custom_a1b2c3", "subjectId": "physics", "…": "…" } }`

**`PUT /api/superadmin/colleges/iit_bombay` — Request (`CollegeCutoffUpdateRequest`, `:326-330`):**
```json
{
  "branchCode": "CSE",
  "year": "2025",
  "cutoffs": { "EWS": 2500 },
  "seats": 120
}
```
**Target behavior (`ADM10-GAP-01`):** Merges `EWS: 2500` into `branches[CSE].cutoffs["2025"]`, **preserving** existing `OPEN`, `OBC-NCL`, `SC`, `ST` entries; returns `404` if `CSE` is not a branch of `iit_bombay`; persists to Firestore.

**`POST /api/superadmin/pyq-documents/upload` — `200 OK` (`:1647-1660`):**
```json
{
  "status": true,
  "message": "PYQ paper stored as source reference",
  "document": {
    "document_id": "pyqdoc_1a2b3c4d",
    "filename": "jee_main_2024_shift1.pdf",
    "examId": "jee_main",
    "year": 2024,
    "sourceRef": "NTA Official JEE Main 2024 Shift 1",
    "size_bytes": 1843200,
    "uploaded_at": "2026-12-16T09:00:00+00:00",
    "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official."
  }
}
```
*(Notice: **no `storage_path` or `download_url`** — the file was written to local disk `Backend/local_data/uploads/pyq/` and cannot be retrieved via any API — `ADM10-GAP-02`.)*

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `curated_flashcards` | `cardId`, `subjectId`, `chapterId`, `chapterName`, `topicName`, `title`, `frontText`, `backFormulaHtml`, `keyTakeaways`, `deleted` (tombstone), `updated_at` | Written on create/delete (`:1703, 1724`); **read into `CURATED_FLASHCARDS` at service load** | Propagate write failures (`503`) instead of returning `200` (`ADM10-GAP-03`); add `updated_at`/`updated_by`; paginate/filter at query level (`subjectId + chapterId`) |
| `Backend/data/pyq_and_colleges.json` (**local JSON file**) | `colleges[]` → `branches[]` → `cutoffs: { year: { CATEGORY: rank } }`, `seats` | Rewritten wholesale by `_save_pyq_dataset` (`:234-243, 1763`) | **Move colleges/cutoffs to Firestore `colleges/{college_id}`** (`ADM00-GAP-03`); **merge** `cutoffs[year][category]` instead of overwriting year dict (`ADM10-GAP-01`) |
| `pyq_documents` | `document_id`, `filename`, `examId`, `year`, `sourceRef`, `size_bytes`, `uploaded_at`, `note` | `.set()` on upload (`:1658`); `.limit(200).stream()` on list (`:1668`) | Add `storage_path` (Cloud Storage object key), `content_hash` (SHA-256 dedupe), `uploaded_by`, `deleted`; index `(examId ASC, year DESC)` & `uploaded_at DESC`; generate signed download URLs |
| **Local disk `Backend/local_data/uploads/pyq/`** | Raw PDF bytes | Written by `open(path, "wb")` (`:1645`) | **Replace with Firebase Storage / Google Cloud Storage** (`ADM10-GAP-02`) — local container disk is ephemeral |
| `study_materials` (bundled dataset / `learning_materials`) | Topic notes, video URLs, NCERT refs, practice sets | Read via `StudyMaterialsService._by_id` (`study_materials_router.py:183`) | Add admin CRUD endpoints only if Study Material CMS approved (`ADM10-GAP-05`) |
| `audit_events` | `CREATE_FLASHCARD`, `DELETE_FLASHCARD`, `UPDATE_CUTOFFS`, `UPLOAD_PYQ_DOC` | Written on mutations | Record only **after** durable write succeeds; include structured diff (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_content_dtos.dart`):**
   - `AdminFlashcardDto` (`cardId`, `subjectId`, `chapterId`, `chapterName`, `topicName`, `title`, `frontText`, `backFormulaHtml`, `keyTakeaways`, `updatedAt`).
   - `AdminCollegeDto` / `AdminBranchDto` (`id`, `name`, `city`, `state`, `exam`, `branches[]` with `branchCode`, `branchName`, `seats`, `cutoffs: Map<String, Map<String, int>>`).
   - `PyqDocumentDto` (`documentId`, `filename`, `examId`, `year`, `sourceRef`, `sizeBytes`, `uploadedAt`, `downloadUrl`, `note`).
2. **Repository & Controllers:**
   - `SuperAdminRepository`: paginated/filtered `getFlashcards`, `createFlashcard`, `updateFlashcard` (once added), `deleteFlashcard`; `getColleges`, `updateBranchCutoffs` (sending only changed category entries); `getPyqDocuments`, `uploadPyqDocument` (multipart streamed via `MultipartFile.fromFile` with progress callback — never loading bytes into Dart heap all at once), `getPyqDocumentUrl`, `deletePyqDocument`.
   - AutoDispose controllers per tab with dirty-state guards, inline validation, and **error-preserving forms** (never close the drawer or show success on failure).
3. **UI (`admin_content_management_page.dart` + sheets):**
   - Light Lavender `GlassCard` tabs: **Flashcards**, **College Cutoffs**, **Source Papers**.
   - Flashcard editor opens **blank** (no sample text); renders sanitized math preview using existing `flutter_math_fork` (already in `pubspec.yaml`); key-takeaway chip input.
   - Cutoff editor pre-loads all existing categories for the selected year into editable rows (`≥1` ranks) + `Add Category` / `Add Year` (including 2026 & MHT-CET categories).
   - Source Papers tab lists uploaded PDFs with `Download` (`url_launcher` — pending approval, `PAR16-GAP-03`) and upload progress.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - **Merge** cutoff categories & return `404` on unknown branch; move colleges/cutoffs to Firestore (`ADM10-GAP-01`, `ADM00-GAP-03`).
   - Stream PDF uploads to **Firebase Storage / GCS** with magic-byte + streamed size cap, store `storage_path`, and expose signed `download_url` + paginated list (`ADM10-GAP-02`).
   - Return `503` when Firestore flashcard/tombstone writes fail; add `PUT /flashcards/{id}` and field bounds (`ADM10-GAP-03`/`04`).
5. **Web fixes (`SuperAdminContent.tsx`, `SuperAdminQuestions.tsx`, `api.ts`):**
   - Fix cutoff save to send merged category map (or backend merge) & `404` handling; make year dynamic (`2000..currentYear+1`) and include MHT-CET categories; enforce `min={1}` (`ADM10-GAP-01`/`04`).
   - Initialize `newCard` to **blank** fields; add `keyTakeaways` editor and `Edit Flashcard` (`ADM10-GAP-03`).
   - Add `Source Papers` tab listing `GET /pyq-documents` with download/delete (`ADM10-GAP-02`).
   - Add Escape/focus-trap/backdrop close to drawers, remove duplicate `logLocalAudit`, and apply Light Lavender tokens (`ADM10-GAP-06`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fix cutoff data loss & durability (`ADM10-GAP-01`, `ADM00-GAP-03`):** Merge `cutoffs[year][category]` instead of replacing the year dict; return `404` for unknown branch; validate rank `ge=1` & year; migrate colleges/cutoffs to Firestore | Saving one category never deletes sibling categories; edits survive restarts/workers | `PAR-19` Wave 0 coordination; owner approval |
| **2** | **Move PYQ PDFs to durable cloud storage (`ADM10-GAP-02`):** Stream uploads to Firebase Storage/GCS with `%PDF-` magic-byte + streamed 25 MB cap; store `storage_path` + SHA-256; add signed `download_url` & `DELETE /pyq-documents/{id}`; paginate `GET /pyq-documents`; deprecate `POST /pyq-documents` stub | PDFs survive redeploys and can be viewed/downloaded from admin library | Step 1; storage bucket IAM in test project |
| **3** | **Harden flashcard CMS (`ADM10-GAP-03`, `ADM10-GAP-04`):** Fail with `503` when Firestore write/tombstone fails; add `PUT /flashcards/{id}`; add Pydantic length bounds & HTML sanitization; paginate/filter list | Honest, editable, bounded flashcard management | Step 1 |
| **4** | **Fix Web Content UI (`ADM10-GAP-01`–`06`):** Dynamic year + MHT-CET categories + merged category editor; blank new-flashcard form + takeaways + edit; `Source Papers` tab with list/download; accessible drawers; Light Lavender theme | Safe, complete Web Content Management | Steps 1–3 |
| **5** | **Build Flutter Content Management (and Study Material CMS if approved, `ADM10-GAP-05`):** DTOs, repository, 3-tab responsive UI, streamed PDF upload, tests | Full Content Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Cutoff category preservation | Backend integration | Seed branch `cutoffs["2025"] = {"OPEN": 1500, "OBC-NCL": 4000, "SC": 8000}` → `PUT` `{ year: "2025", cutoffs: {"EWS": 2500} }` | Resulting `cutoffs["2025"]` has **all 4** categories (`OPEN: 1500, OBC-NCL: 4000, SC: 8000, EWS: 2500`) (`ADM10-GAP-01`) |
| Unknown branch / invalid rank | Backend API | `PUT /colleges/iit_bombay { branchCode: "UNKNOWN", ... }`; rank `0` or `-5`; year `"2026"` & MHT-CET category | Unknown branch → `404` (never `200` no-op); rank `< 1` → `422`; `2026` & MHT-CET categories accepted (`ADM10-GAP-01`/`04`) |
| Cross-worker / restart cutoff & flashcard durability | Backend integration | Update cutoff / create & delete flashcard → restart service / hit second worker | Changes persist and are visible on all workers (`ADM10-GAP-01`/`03`, `ADM00-GAP-03`) |
| Flashcard Firestore failure honesty | Backend integration (mock FS failure) | Force Firestore `.set()` to raise on create & delete | Returns `503` (not `201`/`200`); UI keeps drawer open with error (`ADM10-GAP-03`) |
| Blank new-flashcard form & edit | Web DOM + Flutter widget | Tap `Add Flashcard` → inspect fields; create → tap `Edit` → fix typo → save | Form starts empty (no Gauss's Law sample); `PUT` updates card in place (`ADM10-GAP-03`) |
| Streamed PDF validation & durable download | Backend + integration | Upload 30 MB file; upload fake `.pdf` (text bytes); upload valid 2 MB PDF → restart container/worker → `GET /pyq-documents` → download | Oversize rejected **without buffering 30 MB** (`413`/`400`); fake PDF rejected; valid PDF downloads identically after restart (`ADM10-GAP-02`) |
| PDF library pagination & RBAC | Backend + UI widget | Seed 45 documents → page 2; Parent/Student calls `/flashcards`, `/colleges`, `/pyq-documents*` | All 45 reachable; non-admin → `403` (`ADM10-GAP-02`/`07`) |
| Drawer accessibility & Light Lavender | Web DOM + Flutter golden | Open drawers → press Escape / tap backdrop; render at `360×800` & `1440×900` | Focus trapped & restored; responsive Light Lavender cards with zero `slate-900` panels (`ADM10-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM10-GAP-01` (P1 — College cutoff updates overwrite all sibling categories for the year and silently `200` on unknown branches):**
   - **Evidence:** `update_college_cutoffs` (`superadmin_router.py:1754-1758`) assigns `br.setdefault("cutoffs", {})[request.year] = request.cutoffs`. Web sends only `{ [cutoffCategory]: rank }` (`SuperAdminContent.tsx:131-133`), wiping all other categories for that year. If `branchCode` matches no branch, the loop does nothing yet returns `200 "College cutoffs updated"` (`:1760-1769`). Data is written to local JSON (`:1763`, `ADM00-GAP-03`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminContent.tsx`.
   - **Required fix:** Merge per-category keys (`cutoffs[year].update(...)`), return `404` for unknown branch, and persist in Firestore.

2. **`ADM10-GAP-02` (P1 — PYQ PDFs stored on ephemeral local disk with no retrieval URL, pre-check RAM buffering & stub route):**
   - **Evidence:** `upload_pyq_document_multipart` (`superadmin_router.py:1637-1646`) buffers `await file.read()` before checking 25 MB (`:1642-1644`), checks only `.endswith(".pdf")` (`:1635`), writes to local `Backend/local_data/uploads/pyq/`, and stores no path/URL in Firestore `pyq_documents` (`:1647-1658`) — files are lost on redeploy and cannot be downloaded via any API. `POST /pyq-documents` is a `400` stub (`:1621`); `GET /pyq-documents` caps at 200 unsorted (`:1668`) with no Web library (`SuperAdminQuestions.tsx:147` only uploads).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/{SuperAdminQuestions,SuperAdminContent}.tsx`.
   - **Required fix:** Stream to Firebase Storage/GCS with magic-byte + streamed size cap, store `storage_path`, add signed download URLs + paginated list/delete + `Source Papers` tab.

3. **`ADM10-GAP-03` (P1 — Flashcard CMS returns success on Firestore failure, lacks update endpoint & pre-fills sample content):**
   - **Evidence:** `create_flashcard` (`superadmin_router.py:1699-1708`) and `delete_flashcard` (`:1717-1730`) catch Firestore errors with `logger.error` and still return `201`/`200`. No `PUT/PATCH /flashcards/{id}` exists; `GET /flashcards` is unpaginated (`:1675-1679`). `SuperAdminContent.tsx:43-50` pre-populates `newCard` with hardcoded Gauss's Law text (one click publishes duplicate sample cards) and never exposes `keyTakeaways`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminContent.tsx`.
   - **Required fix:** Propagate Firestore failures as `503`, add update endpoint + pagination, start the form blank, and support key takeaways.

4. **`ADM10-GAP-04` (P2 — Unvalidated CMS inputs, hardcoded 2023–2025 years & missing MHT-CET categories):**
   - **Evidence:** `FlashCardCreateRequest` (`superadmin_router.py:314-323`) and `CollegeCutoffUpdateRequest` (`:326-330`) have no string length caps or `cutoffs` rank `ge=1` validation. `SuperAdminContent.tsx:489-491` hardcodes years `2025`/`2024`/`2023`; `:502-506` omits MHT-CET categories; `:519` `parseInt(...) || 0` permits `0`/negative ranks.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminContent.tsx`.
   - **Required fix:** Add server-side bounds/sanitization and dynamic year/category options with `min={1}`.

5. **`ADM10-GAP-05` (P2 — No Study Material CMS):**
   - **Evidence:** `study_materials_router.py:146-252` exposes only student/parent read & student progress/practice endpoints over bundled `StudyMaterialsService._by_id`; no admin endpoints exist to curate notes, videos, NCERT links, or practice sets.
   - **Affected files:** `Backend/routers/study_materials_router.py`, `Backend/services/study_materials_service.py`.
   - **Required fix:** Add SuperAdmin study-material CRUD only if approved by owner.

6. **`ADM10-GAP-06` (P2 — Web drawers lack focus/Escape handling, duplicate local audit & dark theme):**
   - **Evidence:** `SuperAdminContent.tsx:326-556` drawers have no Escape/backdrop close or focus trap; `:91, 97, 111, 117, 138, 144` duplicate `logLocalAudit`; dark `bg-slate-900`, `bg-slate-950`, `text-white` throughout (`ADM00-GAP-07`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminContent.tsx`.
   - **Required fix:** Accessible `GlassDrawer` + server-only audit + Light Lavender tokens.

7. **`ADM10-GAP-07` (P1 — Flutter Content Management missing & missing durability/category-preservation tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `test_phase4_superadmin.py:175-206` tests question create-reload only — no tests for cutoff category preservation, unknown branch `404`, flashcard Firestore-failure honesty, or PDF persistence across restart.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Content versioning & preview-before-publish:** Save flashcards/cutoffs as `draft` and publish after a second operator (or preview) check for high-traffic admissions data.
- **PDF-to-PYQ transcription link:** Link each `pyq_documents` entry to the `pyq_questions` created from it so admins can trace every `official` question back to its source page.

---

## Unresolved Questions for Owner

1. **Cloud PDF storage:** Approve using **Firebase Storage / Google Cloud Storage** for official PYQ PDFs (required so uploads survive redeploys and can be downloaded)?
2. **Study Material CMS:** Should SuperAdmins be able to add/edit study notes, video links, and NCERT references in v1 (`ADM10-GAP-05`), or keep study materials bundled in code for now?
3. **Cutoff editing model:** Prefer editing **all categories of a branch-year in one grid** (recommended, with per-category merge on the backend) over single-category saves?
