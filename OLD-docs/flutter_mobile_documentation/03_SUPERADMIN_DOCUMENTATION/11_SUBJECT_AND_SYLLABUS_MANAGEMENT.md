# ADM-11 — Subject & Syllabus Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-11` |
| **Module Name** | Subject & Syllabus Management (Exam Syllabus Coverage, Micro-Topic Seeding, PYQ-vs-Syllabus Gap Audit) |
| **Persona** | SuperAdmin (`role: "superadmin"`) managing syllabus structure for Student & Parent learning modules |
| **Priority** | **P1** (**NEET-UG & MHT-CET have zero syllabus micro-topics** — only JEE Main/Advanced JSONs exist, so NEET/CET students get empty scope `ADM11-GAP-01`; **any Parent can `force=true` reseed the global syllabus** — no SuperAdmin-only guard, orphan cleanup, batch chunking, or cross-worker invalidation `ADM11-GAP-02`; **no syllabus/micro-topic CRUD API or UI** `ADM11-GAP-03`) · **P2** (**lossy `(subject, subtopic_name)` merge key drops chapter context & per-exam weightage** `ADM11-GAP-04`; **`/pyq-coverage` is a PYQ histogram, not syllabus-vs-PYQ coverage, and fails silently on Web** `ADM11-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-06` (`06_ROLE_AND_PERMISSION_MANAGEMENT.md` — role guards), `ADM-10` (`10_CONTENT_AND_STUDY_MATERIAL_MANAGEMENT.md`), `ADM-12` (`12_TEST_AND_QUESTION_MANAGEMENT.md`), `ADM-13` (`13_AI_CONFIGURATION_AND_MONITORING.md`), `STU-05` (Subjects & Syllabus), `STU-07` (PYQ), `STU-15` (Schedule), `STU-16` (`STU16-GAP-03` quiz sampling on empty scope), `PAR-05` (`PAR05-GAP-06` exam select) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/pyq-coverage` (`superadmin_router.py:1475-1531`) audits PYQ counts/quality from local JSON, and `POST /api/hermes/admin/seed-topics` (`hermes_router.py:330-344` → `micro_topic_service.py:154-178`) bulk-seeds `micro_topics` from `Backend/data/syllabus/*.json` — **but only JEE Main/Advanced files exist (126 merged subtopics; NEET/MHT-CET get 0 topics), Parents are allowed to force-reseed, there is no CRUD API, merge keys collide across chapters, and `/pyq-coverage` never compares against syllabus topics** (`ADM11-GAP-01`–`05`) · **Web:** PYQ coverage is a toggle inside `SuperAdminQuestions.tsx:112-124` with silent `catch {}` and **no dedicated Subject & Syllabus screen** (`ADM11-GAP-05`/`06`) · **Flutter:** **Not implemented** (`ADM11-GAP-06`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:1475-1531`), `Backend/routers/hermes_router.py` (`:330-344`), `Backend/routers/syllabus_router.py` (`:51-234`), `Backend/services/micro_topic_service.py` (`:106-235`), `Backend/data/syllabus/*.json` (6 files, 126 merged subtopics), `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx` (`:107-155`), `Frontend_Website/src/pages/LandingAndAuth.tsx` (`:893`, `:1030`), `Backend/tests/{test_phase4_superadmin,smoke_test_hermes}.py` |

---

## B. Module Purpose

Subject & Syllabus Management defines **what topics exist for each exam** and ensures every student — regardless of whether they prepare for JEE Main, JEE Advanced, NEET-UG, or MHT-CET — receives a complete, accurate syllabus tree that drives:

1. **Hermes AI Mentor & Mastery Quizzes:** In-scope micro-topics, Concept Walls, and topic-targeted question sampling.
2. **Personalized Study Schedules:** Chapter/topic weightages, exam-date countdowns, and daily task generation.
3. **PYQ & Study-Material Coverage:** Knowing which syllabus chapters have **zero** PYQs or study materials so content gaps can be filled deliberately.
4. **Admin Syllabus Governance:** SuperAdmin-only viewing, seeding, and (if approved) CRUD editing of subjects, chapters, micro-topics, exam mappings, and weightages.

**Expected outcome:** All 4 supported exams have complete syllabus coverage in Firestore; only SuperAdmins can mutate syllabus structure; updates propagate safely without orphan topics or stale worker caches; and a dedicated Syllabus & Coverage screen shows real syllabus-vs-content gaps on Web and Flutter.

---

## C. Existing Application Analysis

### C.1 Syllabus Sources & Micro-Topic Seeding (`ADM11-GAP-01`, `ADM11-GAP-02`, `ADM11-GAP-04`)

1. **Source files (`Backend/data/syllabus/`):**
   - Exactly **6 JSON files** exist: `JEE_MAIN_{Physics,Chemistry,Mathematics}.json` and `JEE_ADVANCED_{Physics,Chemistry,Mathematics}.json`.
   - **No `NEET` / `NEET_UG` and no `MHT_CET` syllabus files exist.**
2. **Lossy aggregation (`load_syllabus_topics`, `micro_topic_service.py:106-142`):**
   - Iterates `chapters → topics → subtopics`.
   - Keys each subtopic by **`f"{subject}|{name}"`** (`:128`) and sets `doc_id = "mt_" + sha1(key)[:12]` (`:130`).
   - **Chapter collision (`ADM11-GAP-04`):** If two chapters in the same subject have a subtopic with the same name, they collapse into one doc keeping only the **first** chapter/topic name (`:131-139`).
   - **Weightage loss (`ADM11-GAP-04`):** `weightage` is copied from the first file (`:138`); when `exam` is merged into `exam_codes` (`:140-141`) for JEE Main + Advanced, per-exam weightage differences are lost.
   - Result: **126 unique merged micro-topics** across JEE Main + JEE Advanced (e.g. JEE Advanced Physics has only 13 subtopics total).
3. **Seeding endpoint (`POST /api/hermes/admin/seed-topics`, `hermes_router.py:330-344`):**
   - **Over-permissive role check (`ADM11-GAP-02`):** `if principal.get("role") not in ("parent", "superadmin"): raise 403` (`:339`) — **any Parent account can invoke `?force=true` to overwrite the platform-wide syllabus**. Called automatically during Web Parent onboarding (`LandingAndAuth.tsx:893, 1030`).
   - **Seeder logic (`seed_micro_topics`, `micro_topic_service.py:154-178`):**
     - Checks `SEED_META_DOC`; if present and `not force`, returns `SeedResult(already_seeded=True, ...)` (`:157-163`) — **deploying updated JSON files never re-seeds unless someone manually passes `force=true`**.
     - Uses a **single unchunked `db.batch()`** for all topics (`:166-176`) — works at 126 topics today, but **fails with `ValueError` if topics exceed Firestore's 500-write batch limit**.
     - **No orphan cleanup:** Topics removed or renamed in JSON remain in Firestore `micro_topics` forever.
     - **No cross-worker invalidation:** Other Uvicorn workers keep stale in-memory syllabus/dataset caches (`ADM00-GAP-03`).
4. **Scope resolution (`get_in_scope_topics`, `micro_topic_service.py:182-200`):**
   - Reads `exam_selections/{child_id}` (`exam_types` / `exam_type`, default `DEFAULT_EXAM`), uppercases codes (`:190`), then queries `micro_topics.where("exam_codes", "array_contains", exam)`.
   - **NEET-UG & MHT-CET defect (`ADM11-GAP-01`):** Because no seeded topic has `"NEET"` or `"MHT_CET"` in `exam_codes`, NEET/MHT-CET students receive **`[]`** → empty Hermes topic list, `0%` progress, empty schedules, and broken quiz sampling (`STU16-GAP-03`).

### C.2 Separate `/api/v1/syllabi` Store (`syllabus_router.py:51-234`)

- `/api/v1/syllabi/*` manages `SyllabusProfile`, progress, and teacher `SyllabusTemplate`s (`:140-234`) via `core.security.get_current_principal` (Firebase ID tokens, `GAP-01`) and the v1 `Repository` — **completely separate from Hermes `micro_topics`**. Teacher template creation/publish (`:169-234`) checks role inside `service.create_template`/`publish_template`, not in the router.

### C.3 PYQ Coverage Audit (`GET /api/superadmin/pyq-coverage`, `superadmin_router.py:1475-1531`)

- **What it actually computes:** Loads `load_pyq_dataset()` from **local JSON** (`:1483`) and counts `pyq_questions` by `examId`, `year`, `subject`, and `chapter` (`:1486-1516`), plus `contentTypes` (`official`, `memory_based`, `practice`) and `dataQuality` ID lists (`missingExplanation`, `missingAnswerKey`, `missingSourceRef`, `unpublished`, `:1492-1505, 1525-1530`).
- **What it does NOT do (`ADM11-GAP-05`):**
  - Despite the name `pyq-coverage`, it **never joins against `micro_topics` / syllabus chapters** — it cannot tell an admin *"Chapter X has 0 PYQs"* or *"12% of JEE Main Physics micro-topics have no PYQ"*.
  - Returns **unbounded arrays of question IDs** in `dataQuality` (no pagination/summary counts only).
  - Reads per-worker local JSON rather than a shared Firestore source (`ADM00-GAP-03`).
- **Web UI (`SuperAdminQuestions.tsx:112-124`):**
  - Fetched on mount inside `try { ... } catch {}` — **silent failure** (admin sees nothing if the endpoint errors).
  - Hidden behind a `showCoverage` toggle inside Question Bank; there is **no dedicated Subject & Syllabus Management screen** on Web or Flutter (`ADM11-GAP-06`).

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Exam Syllabus Tree (JEE Main & Advanced) | View subjects → chapters → topics → micro-topics & weightages | Open Subject & Syllabus → select exam | Complete, chapter-scoped tree from Firestore | **Backend-only** (seeded; no admin tree view) (P1) | `GET /api/superadmin/syllabus?exam=` (missing; `/api/hermes/topics` requires student/parent) | SuperAdmin JWT | No admin read endpoint or UI (`ADM11-GAP-03`); lossy chapter merge (`ADM11-GAP-04`) |
| NEET-UG & MHT-CET Syllabus | Full syllabus micro-topics for NEET & MHT-CET | Select `NEET` / `MHT_CET` | Complete subject/chapter/micro-topic coverage | **Not implemented (P1)** | Seed data + `micro_topics` | SuperAdmin JWT | **Zero topics for NEET/MHT-CET** (`ADM11-GAP-01`) |
| Syllabus & Micro-Topic CRUD | Add/edit/deactivate subjects, chapters, micro-topics, exam mappings & weightages | `Add Topic` / `Edit` → Save | Validated CRUD persisted to Firestore with version bump & cache invalidation | **Not implemented (P1)** | None (JSON + bulk seed only) | SuperAdmin JWT | No CRUD endpoints (`ADM11-GAP-03`) |
| Safe Syllabus Seed / Sync | Seed missing topics or sync updated JSON to Firestore | `Sync Syllabus` → confirm | **SuperAdmin-only**; chunked batches (≤500); reports added/updated/orphaned; invalidates caches | Web: Auto-called as **Parent** on onboarding (P1) · Flutter: Not implemented | `POST /api/hermes/admin/seed-topics` | **Currently Parent or SuperAdmin** | Parent can `force=true` (`ADM11-GAP-02`); unchunked batch; orphans kept |
| Syllabus-vs-PYQ Coverage Matrix | See PYQ count per syllabus chapter/micro-topic & identify empty chapters | Open Coverage → select exam/subject | Shows `pyq_count` per chapter/topic, flags `0`-PYQ chapters, paginated quality issues | **Not implemented (P2)** (histogram exists) | `GET /api/superadmin/pyq-coverage` (needs syllabus join) | SuperAdmin JWT | PYQ histogram only; unbounded ID arrays; silent Web `catch {}` (`ADM11-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminSyllabusManagementPage` (Proposed Web `/superadmin/syllabus` · Flutter `/superadmin/syllabus`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminSyllabusManagementPage` (new Web & Flutter module) |
| **2. Screen purpose** | Inspect and maintain exam syllabus trees, safely sync micro-topics, and identify syllabus chapters lacking PYQs or study materials |
| **3. Entry point** | SuperAdmin shell → Content group → `Subject & Syllabus` (`/superadmin/syllabus`); deep link from Question Bank coverage banner (`?exam=jee_main&subject=physics`) |
| **4. Navigation destination** | Chapter row → filtered `Question Bank` (`/superadmin/questions?examId=&chapterId=`, `ADM-12`) to add missing PYQs; `Sync Syllabus` → confirmation dialog showing diff summary |
| **5. UI layout** | Light Lavender `GlassBackground`. Top bar: Exam selector (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`), `Sync / Seed Syllabus` button (SuperAdmin only), `Refresh`. KPI strip: `Subjects`, `Chapters`, `Micro-Topics`, `Chapters with 0 PYQs`, `Last Seeded At`. Body: 2-pane layout on desktop (left: Subject → Chapter tree with PYQ count badges & red `0 PYQs` warning chips; right: selected chapter's micro-topics table with `name`, `topic`, `weightage`, `exam_codes`, `pyq_count`, `Edit`/`Deactivate`) or stacked accordion on phone. Below: collapsible `Data Quality Issues` summary (counts + paginated ID lists) |
| **6. Header and app bar** | Title `Subject & Syllabus`, subtitle *"Manage exam micro-topics, weightages, and question-bank coverage"*, seed status chip (`Seeded: 126 topics · JEE_MAIN, JEE_ADVANCED`) |
| **7. Buttons and actions** | Exam tabs; `Sync Syllabus` (non-destructive add/update) / `Force Resync` (destructive — typed confirm, SuperAdmin-only); `Add Micro-Topic` / `Edit` (if CRUD approved); `View PYQs` deep link per chapter |
| **8. Forms and input fields** | Search topics (`name`, `chapter`); micro-topic edit form (if approved): `name` (1–160), `chapter`, `topic`, `exam_codes` multi-select (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`), `weightage` (`0.0..100.0`) |
| **9. Validation rules** | Only `role == "superadmin"` may seed or mutate (`ADM11-GAP-02`); micro-topic key must include `exam + subject + chapter + name` to avoid cross-chapter collisions (`ADM11-GAP-04`); warn before deactivating a topic referenced by `micro_states` |
| **10. Loading state** | Skeleton tree + table rows; progress spinner on sync with result summary (*"Added 12, updated 4, orphaned 0"*) |
| **11. Empty state** | Exam with no syllabus (e.g. NEET today) shows explicit amber warning card: *"No syllabus micro-topics seeded for NEET yet — students selecting NEET will have an empty syllabus"* + `Seed / Add Topics` CTA (`ADM11-GAP-01`) — never a silent blank tree |
| **12. Error state** | `403` for non-admin; sync failure (`500`/`503`) shows error banner with Retry; coverage fetch failure shows inline error (never silent `catch {}` `ADM11-GAP-05`) |
| **13. Success state** | Updated tree & coverage badges; sync summary `SnackBar` |
| **14. Responsive behaviour** | Phone: exam chips + subject/chapter accordions + bottom-sheet topic editor; Tablet/Desktop: 2-pane tree + table |
| **15. Accessibility requirements** | Tree items expose `aria-expanded`; `0 PYQs` conveyed by icon + text; dialogs focus-trapped |
| **16. API calls triggered** | `GET /api/superadmin/syllabus?exam=` (proposed), `GET /api/superadmin/pyq-coverage` (joined with syllabus), `POST /api/hermes/admin/seed-topics?force=` (SuperAdmin-only after fix), `POST`/`PUT`/`DELETE /api/superadmin/syllabus/topics*` (if CRUD approved) |
| **17. Data displayed** | Exam/subject/chapter/micro-topic hierarchy, `weightage`, `exam_codes`, per-chapter PYQ counts, `SeedResult` metadata, data-quality summary |
| **18. Permission requirements** | SuperAdmin JWT only for syllabus management & seeding |

### E.2 Target Safe Syllabus Sync & Coverage Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminSyllabusManagementPage
    participant API as FastAPI
    participant FS as Firestore

    A->>UI: Open Subject & Syllabus → select NEET
    UI->>API: GET /api/superadmin/syllabus?exam=NEET (+ coverage join)
    alt No topics seeded for NEET [FIX ADM11-GAP-01]
        API-->>UI: 200 { topics: [], warning: "syllabus_missing" }
        UI->>A: Amber "No syllabus micro-topics seeded for NEET" + Add/Sync CTA
    else Topics exist
        API-->>UI: 200 { tree, chapters_with_zero_pyqs, last_seeded_at }
        UI->>UI: Render chapter tree with PYQ counts (0 PYQs highlighted) [FIX ADM11-GAP-05]
    end

    A->>UI: Click "Sync Syllabus" → Confirm
    UI->>API: POST /api/hermes/admin/seed-topics?force=true (SuperAdmin JWT)
    Note over API: [FIX ADM11-GAP-02] Require get_current_superadmin (Parent → 403)
    API->>FS: Chunked batches (≤450 writes) + diff (added/updated/orphans) + cache version bump
    Note over API,FS: [FIX ADM11-GAP-04] Key by exam+subject+chapter+subtopic (no chapter collision)
    API-->>UI: 200 { added, updated, orphaned, micro_topics_count, exams }
    UI->>A: Summary SnackBar + refreshed tree across all workers
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/pyq-coverage` | **SuperAdmin JWT** | — | `200` → `{ status: true, totalQuestions, exams: [{ examId, total, byYear, bySubject, chapterCount, chapters }], contentTypes, pendingVerification, officialVerified, dataQuality: { missingExplanation[], missingAnswerKey[], missingSourceRef[], unpublished[] } }` | `401`, `403`, `500` | `SuperAdminQuestions.tsx:117` (silent `catch {}`) | Show inline error + Retry (`ADM11-GAP-05`) |
| `POST` | `/api/hermes/admin/seed-topics` | **Currently `parent` OR `superadmin`** (`hermes_router.py:339`) — **must become SuperAdmin-only** | Query `force?: bool = false` | `200` → `SeedResult { already_seeded: bool, micro_topics_count: int, exams: string[] }` | `401`, `403` (Student today; Parent too after fix), `500` on batch failure | `LandingAndAuth.tsx:893, 1030` (Parent onboarding — make seeding automatic/server-side or idempotent system init, not a Parent privilege) | Show honest error; restrict `force=true` to SuperAdmin (`ADM11-GAP-02`) |
| `GET` | `/api/hermes/topics?child_id=` | Student / linked Parent (**SuperAdmin `401`** — `ADM04-GAP-05`) | `child_id?` | `200` → `MicroTopicItem[]` (in-scope only) | `401`, `403` | Student Hermes (not admin syllabus tree) | Empty `[]` for NEET/MHT-CET today (`ADM11-GAP-01`) |
| *(Proposed)* | `GET /api/superadmin/syllabus?exam=&subject=` · `POST /api/superadmin/syllabus/topics` · `PUT /api/superadmin/syllabus/topics/{id}` · `DELETE /api/superadmin/syllabus/topics/{id}` | **SuperAdmin JWT** | Exam filter / topic CRUD | Syllabus tree + coverage / mutated topic | `401`, `403`, `404`, `409` in-use, `422` | `AdminSyllabusManagementPage` | **NOT IMPLEMENTED** (`ADM11-GAP-03`) |

### Actual JSON Schemas

**`POST /api/hermes/admin/seed-topics?force=false` → `200 OK` (`SeedResult`):**
```json
{
  "already_seeded": true,
  "micro_topics_count": 126,
  "exams": ["JEE_ADVANCED", "JEE_MAIN"]
}
```
*(Notice `exams` contains **only** `JEE_ADVANCED` and `JEE_MAIN` — `NEET` and `MHT_CET` are absent — `ADM11-GAP-01`.)*

**`GET /api/superadmin/pyq-coverage` → `200 OK` (`superadmin_router.py:1518-1531`):**
```json
{
  "status": true,
  "totalQuestions": 1840,
  "exams": [
    {
      "examId": "jee_main",
      "total": 1100,
      "byYear": { "2022": 240, "2023": 260, "2024": 300, "2025": 300 },
      "bySubject": { "Physics": 380, "Chemistry": 360, "Mathematics": 360 },
      "chapterCount": 28,
      "chapters": { "Rotational Motion": 64, "Electrostatics": 58 }
    }
  ],
  "contentTypes": { "official": 1400, "memory_based": 240, "practice": 200 },
  "pendingVerification": 240,
  "officialVerified": 1400,
  "dataQuality": {
    "missingExplanation": ["q_..."],
    "missingAnswerKey": [],
    "missingSourceRef": ["q_..."],
    "unpublished": ["q_..."]
  }
}
```
*(Notice: `examId` is lowercase `jee_main` here while `micro_topics.exam_codes` uses uppercase `JEE_MAIN` — joins must normalize casing; `dataQuality` arrays are unbounded; no `syllabus_topics_total` or `chapters_with_zero_pyqs` field exists — `ADM11-GAP-05`.)*

---

## G. Database Documentation

| Collection / File | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `Backend/data/syllabus/*.json` (**6 local files**) | `exam`, `subject`, `chapters[] → topics[] → subtopics[]`, `weightage` | Read by `load_syllabus_topics()` (`micro_topic_service.py:106-142`) | Add complete **NEET-UG** & **MHT-CET** files (or move syllabus source of truth to Firestore); key by `exam + subject + chapter + subtopic` (`ADM11-GAP-04`) |
| `micro_topics` | `micro_topic_id` (`mt_<sha1[:12]>`), `name`, `subject`, `chapter`, `topic`, `exam_codes: string[]`, `weightage`, `active?`, `updated_at?` | Bulk `.set()` in single batch on seed (`:166-176`); queried `.where("exam_codes", "array_contains", exam)` (`:196`) | Single-field `array_contains` index on `exam_codes`; chunk writes ≤450/batch; mark removed topics `active: false` (soft-delete) instead of leaving orphans; add `version` for cache invalidation (`ADM11-GAP-02`) |
| `micro_topics_seed/meta` (`SEED_META_DOC`) | `count`, `exams`, `seeded_at` | Read on seed (`:155-163`) | Store `syllabus_version` (content hash) so deploys detect stale seeds automatically |
| `exam_selections` | `child_id`, `exam_type` / `exam_types` | Read by `get_exam_scope` (`:183-190`) | Normalize exam codes (`NEET` vs `NEET_UG`, `MHT_CET` vs `CET`) consistently with `exam_codes` (`PAR12-GAP-01`) |
| `micro_states/{cid}/topics` | `state`, `wall_locked` | Read per topic (N+1 `STU16-GAP-08`) | Check references before hard-deleting any micro-topic |
| `pyq_and_colleges.json` (`pyq_questions`) | `examId` (lowercase), `subject`, `chapter`, `topic`, `contentType`, `published` | Read by `/pyq-coverage` (`superadmin_router.py:1483`) | Normalize `examId` ↔ `exam_codes` casing; move to Firestore (`ADM00-GAP-03`); aggregate per-chapter counts for syllabus coverage join |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_syllabus_dtos.dart`):**
   - `SeedResultDto` (`alreadySeeded`, `microTopicsCount`, `exams`, `added?`, `updated?`, `orphaned?`).
   - `AdminSyllabusTreeDto` (`exam`, `subjects: List<AdminSubjectNode>`, `totalTopics`, `chaptersWithZeroPyqs`, `lastSeededAt`, `warning`).
   - `AdminMicroTopicDto` (`microTopicId`, `name`, `subject`, `chapter`, `topic`, `examCodes`, `weightage`, `pyqCount`, `active`).
   - `PyqCoverageDto` (`totalQuestions`, `exams`, `contentTypes`, `pendingVerification`, `officialVerified`, `dataQualitySummary`) — bound `dataQuality` lists or paginate them.
2. **Repository & Controller:**
   - `SuperAdminRepository.getSyllabusTree({required String exam, String? subject})`, `getPyqCoverage()`, `seedSyllabus({required bool force})`, plus `createTopic`/`updateTopic`/`deactivateTopic` if CRUD approved.
   - `AdminSyllabusController` (autoDispose family by `exam`): loads tree + coverage with independent error states; `syncSyllabus({force})` shows a confirmation dialog (typed `SYNC` for `force=true`) and renders the diff summary.
3. **UI (`admin_syllabus_management_page.dart`):**
   - Exam `ChoiceChip`s (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`), KPI strip, searchable subject/chapter accordion tree with `0 PYQs` warning chips, micro-topic table/cards, and explicit amber empty-syllabus warning for unseeded exams (`ADM11-GAP-01`).
   - Light Lavender `GlassCard` styling throughout.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Restrict `POST /api/hermes/admin/seed-topics` to `get_current_superadmin` (`ADM11-GAP-02`); replace automatic Parent-onboarding seed calls (`LandingAndAuth.tsx:893, 1030`) with a server-side startup/lazy idempotent ensure or SuperAdmin action.
   - Chunk seed batches (≤450 writes), soft-delete orphans (`active: false`), store content-hash version, and invalidate worker caches (`ADM11-GAP-02`).
   - Author & seed **NEET-UG and MHT-CET** syllabus micro-topics (`ADM11-GAP-01`).
   - Fix merge key to include chapter (`ADM11-GAP-04`); add `GET /api/superadmin/syllabus` joining `micro_topics` with per-chapter PYQ counts (`ADM11-GAP-03`/`05`).
5. **Web fixes (`SuperAdminQuestions.tsx` + new `AdminSyllabusManagementPage`):**
   - Replace silent `catch {}` (`SuperAdminQuestions.tsx:119`) with visible error state; link coverage panel to `/superadmin/syllabus` (`ADM11-GAP-05`).
   - Remove Parent-onboarding `seed-topics` privilege dependency (`LandingAndAuth.tsx:893, 1030`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Lock down syllabus seeding (`ADM11-GAP-02`):** Change `seed_topics` (`hermes_router.py:339`) to `get_current_superadmin`; remove Parent-onboarding calls to `/admin/seed-topics` (use idempotent server startup check instead); chunk writes ≤450, soft-delete orphans, add content-hash version & cross-worker cache invalidation | Only SuperAdmins can sync syllabus; safe for >500 topics; no orphan drift | `ADM-01`/`ADM-06` coordination; owner approval |
| **2** | **Close NEET-UG & MHT-CET syllabus gap & fix merge key (`ADM11-GAP-01`, `ADM11-GAP-04`):** Author/ingest complete NEET-UG (Physics, Chemistry, Biology) & MHT-CET (Physics, Chemistry, Mathematics) syllabus sources; key micro-topics by `exam + subject + chapter + subtopic` with per-exam weightage; migrate existing `mt_*` references safely (no destructive migration without dry-run approval) | All 4 exams resolve non-empty, chapter-accurate in-scope topics | Step 1; owner sign-off on ID migration strategy |
| **3** | **Add syllabus tree & true coverage endpoint (`ADM11-GAP-03`, `ADM11-GAP-05`):** Implement `GET /api/superadmin/syllabus?exam=` joining `micro_topics` with normalized PYQ chapter counts & bounded data-quality summaries; (optional) topic CRUD endpoints | Admins can see exact chapters with zero PYQs for every exam | Steps 1–2 |
| **4** | **Build Web Subject & Syllabus screen (`ADM11-GAP-05`/`06`):** Add `/superadmin/syllabus` with tree, coverage badges, sync confirmation & summary, visible error states, Light Lavender theme; link from `SuperAdminQuestions` | Full Web syllabus governance | Step 3 |
| **5** | **Build Flutter Subject & Syllabus screen:** DTOs, repository, responsive tree/coverage UI, sync dialog, tests | Full Syllabus Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Step 3 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Parent cannot seed syllabus | Backend RBAC | Parent JWT calls `POST /api/hermes/admin/seed-topics?force=true`; SuperAdmin calls same | Parent → `403`; SuperAdmin → `200` (`ADM11-GAP-02`) |
| NEET & MHT-CET syllabus coverage | Backend integration + Student app | Seed syllabus → select `NEET` and `MHT_CET` for test students → `GET /api/hermes/topics` & `/progress` | Both exams return non-empty subject/chapter/micro-topic lists; mastery quiz samples on-topic questions (`ADM11-GAP-01`, `STU16-GAP-03`) |
| Chapter-name collision prevention | Backend unit | Two chapters in Physics both contain subtopic `"Energy"` | Produces **two** distinct micro-topics with correct chapter names (`ADM11-GAP-04`) |
| Large syllabus batch chunking & orphans | Backend integration | Seed >500 synthetic topics → sync → remove 1 topic from source → sync again | Commits in ≤450-write batches without error; removed topic marked `active: false` / excluded from scope; diff counts accurate (`ADM11-GAP-02`) |
| Deploy detects stale seed | Backend unit | Change syllabus content hash → call seed with `force=false` | Detects version mismatch and updates instead of returning stale `already_seeded=true` (`ADM11-GAP-02`) |
| Syllabus-vs-PYQ coverage accuracy | Backend + Web/Flutter widget | Seed chapter A (5 PYQs) & chapter B (0 PYQs) → open Subject & Syllabus | Chapter B shows `0 PYQs` warning & `Add PYQs` deep link; chapter A shows `5`; coverage fetch failure shows visible error (never silent) (`ADM11-GAP-05`) |
| RBAC, responsive & Light Lavender | Backend security + golden | Student/Parent opens `/superadmin/syllabus` APIs; render at `360×800` & `1440×900` | `403` for non-admins; responsive Light Lavender tree & cards (`ADM11-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM11-GAP-01` (P1 — NEET-UG & MHT-CET have zero syllabus micro-topics):**
   - **Evidence:** `Backend/data/syllabus/` contains only 6 files (`JEE_MAIN_*`, `JEE_ADVANCED_*` → 126 merged subtopics). `load_syllabus_topics` (`micro_topic_service.py:106-142`) tags topics with only `JEE_MAIN`/`JEE_ADVANCED`, and `get_in_scope_topics` (`:192-200`) filters `micro_topics.where("exam_codes", "array_contains", exam)`. NEET/MHT-CET students get `[]`, `0%` progress, and broken quiz sampling (`STU16-GAP-03`).
   - **Affected files:** `Backend/data/syllabus/`, `Backend/services/micro_topic_service.py`.
   - **Required fix:** Add complete NEET-UG & MHT-CET syllabus sources and seed them (Step 2).

2. **`ADM11-GAP-02` (P1 — Any Parent can force-reseed the global syllabus; unchunked batch, orphan retention & stale-deploy skips):**
   - **Evidence:** `hermes_router.py:339` allows `role in ("parent", "superadmin")` on `POST /api/hermes/admin/seed-topics`, and Web Parent onboarding calls it (`LandingAndAuth.tsx:893, 1030`). `seed_micro_topics` (`micro_topic_service.py:154-178`) uses one unchunked `db.batch()` (fails >500 writes), never removes renamed/deleted topics, skips updates when `SEED_META_DOC` exists unless `force=true`, and doesn't invalidate other workers' caches.
   - **Affected files:** `Backend/routers/hermes_router.py`, `Backend/services/micro_topic_service.py`, `Frontend_Website/src/pages/LandingAndAuth.tsx`.
   - **Required fix:** Restrict to `get_current_superadmin`, remove Parent-onboarding seed calls, chunk writes, soft-delete orphans, and version seeds by content hash.

3. **`ADM11-GAP-03` (P1 — No syllabus/micro-topic CRUD API or dedicated admin tree view):**
   - **Evidence:** Syllabus structure can only be changed by editing JSON files and reseeding; no `GET /api/superadmin/syllabus` or topic CRUD exists. `/api/v1/syllabi/*` (`syllabus_router.py:51-234`) manages a separate Firebase-authenticated profile/template store (`GAP-01`), not `micro_topics`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/micro_topic_service.py`.
   - **Required fix:** Add admin syllabus tree read (+ optional CRUD if approved).

4. **`ADM11-GAP-04` (P2 — Lossy `(subject, subtopic_name)` merge key drops chapter context & per-exam weightages):**
   - **Evidence:** `micro_topic_service.py:128-141` keys by `f"{subject}|{name}"` — identically named subtopics in different chapters collide into one doc, and `weightage` (`:138`) is taken from the first file even when merged across JEE Main & Advanced.
   - **Affected files:** `Backend/services/micro_topic_service.py`.
   - **Required fix:** Include `chapter` (and per-exam weightage map) in the canonical key/model, with a dry-run migration plan for existing `mt_*` IDs (`STU16-GAP-03` also depends on stable `mt_*` hashing).

5. **`ADM11-GAP-05` (P2 — `/pyq-coverage` is a PYQ histogram, not syllabus-vs-PYQ coverage, and fails silently on Web):**
   - **Evidence:** `get_pyq_coverage` (`superadmin_router.py:1475-1531`) reads local JSON (`:1483`), counts PYQs by chapter (`examId` lowercase vs `exam_codes` uppercase), never joins `micro_topics` to find zero-PYQ chapters, and returns unbounded `dataQuality` ID arrays (`:1525-1530`). `SuperAdminQuestions.tsx:115-124` swallows errors with `catch {}`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`.
   - **Required fix:** Join syllabus topics with normalized PYQ counts, bound/paginate quality lists, and surface errors visibly.

6. **`ADM11-GAP-06` (P1 — Flutter Subject & Syllabus Management missing, dark Web coverage UI & missing syllabus tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). Web coverage lives inside dark-themed `SuperAdminQuestions.tsx`. `test_phase4_superadmin.py` and `smoke_test_hermes.py:111` do not test Parent seed denial, NEET/MHT-CET coverage, chapter collisions, or >500 batch chunking.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **NCERT chapter mapping:** Add `ncert_class` (`11`/`12`) and `ncert_chapter` metadata to each micro-topic so Study Materials (`ADM-10`) and NCERT exemplar links resolve deterministically.
- **Syllabus change impact preview:** Before activating a syllabus update, show how many students have `micro_states` on affected topics and whether weightages changed enough to trigger schedule regeneration (`STU-15`).

---

## Unresolved Questions for Owner

1. **NEET-UG & MHT-CET syllabus source:** Do you have approved NEET-UG and MHT-CET syllabus JSON/Excel files to ingest, or should we derive them from the existing `PYQ/` / `data/syllabus` structure for your review?
2. **Syllabus CRUD:** Should SuperAdmins be able to add/edit/deactivate individual micro-topics and weightages in the admin UI, or is file-based sync + SuperAdmin-only seed sufficient for v1?
3. **Micro-topic ID migration:** Existing `mt_<sha1(subject|name)>` IDs are referenced by student `micro_states`. Approve a dry-run migration plan before changing the ID hash to include chapter (`ADM11-GAP-04`)?
