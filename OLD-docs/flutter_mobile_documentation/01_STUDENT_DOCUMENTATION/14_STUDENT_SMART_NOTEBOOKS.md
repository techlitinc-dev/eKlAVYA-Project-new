# Student Module — Smart & Error Notebooks (Bookmarks, Revision Flashcards Entry & Mistake Ledger)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Smart & Error Notebooks (Custom Smart Notebooks, Question Bookmarking, Automated Error Notebook & RFC Flashcard Decks) |
| **Persona** | Student (read-only access for linked Parent / SuperAdmin via `authorize_student_target`) |
| **Module ID** | `STU-14` |
| **Priority** | **P0** (cross-student notebook cache collision `STU14-GAP-01`, fake seeded errors/points `STU14-GAP-02`, duplicate error entries `STU14-GAP-03`, point-farming on resolve `STU14-GAP-04`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md` — Student JWT), `STU-04` (exam/subject scope), `STU-07` (`07_STUDENT_PYQS.md` — PYQ bookmark & mistake source), `STU-08` (`08_STUDENT_PRACTICE_AND_QUIZZES.md` — CTG & Flashcard self-assessment), `STU-12` / `STU-13` (Save from AI Hub / Snap & Solve), `STU-16` (Ask Hermes about a mistake) |
| **Current implementation status** | **Backend:** Functional (`/api/notebook*`, `/api/notebook/errors*`, `/api/rfc/*`) but **has a P0 cross-student global `notebook_questions` cache key collision** (`STU14-GAP-01`), **seeds fabricated demo notebooks/errors/activity into real new accounts** (`STU14-GAP-02`), **creates duplicate error docs after restart** (`STU14-GAP-03`), **awards +10 pts on every repeated resolve** (`STU14-GAP-04`), and **lacks delete/unbookmark/edit-note endpoints** · **Web:** `StudentRevisionAndTools.tsx` (create/list/view notebooks & resolve errors) · **Flutter:** **Partially implemented** (`RevisionHubPage` + `NotebookQuestionsPage` work for basic list/create/resolve, but **notebook color dots are invisible (`alpha=0`)** (`STU14-GAP-06`), **create-dialog errors are never shown & double-tap pops early** (`STU14-GAP-07`), **no pin/rename/archive/bookmark methods**, **MCQ options dropped**, **Error Notebook capped at first 20 unresolved items**, and **flashcard mastery labels reset on reload** (`STU14-GAP-08`–`10`)) |
| **Source files analysed** | `Backend/routers/{marks_router,notes_router}.py`, `Backend/services/{rfc_notebook_assignment_service,cpyqb_ctg_service}.py`, `Backend/models/marks_sathee_models.py`, `Frontend_Website/src/pages/student/StudentRevisionAndTools.tsx`, `Android_App/lib/features/revision/{data/datasources/revision_remote_data_source.dart,data/dtos/revision_dtos.dart,data/repositories/revision_repository_impl.dart,domain/repositories/revision_repository.dart,presentation/controllers/revision_controller.dart,presentation/providers/revision_providers.dart,presentation/pages/{revision_hub_page,notebook_questions_page}.dart}`, `Android_App/lib/router/{routes,app_router}.dart`, `firestore.rules` |

---

## B. Module Purpose

- **Why it exists:** Gives students three connected revision tools in one `Revision Hub`:
  1. **Smart Notebooks:** colour-coded folders of bookmarked PYQs with personal notes (e.g., *"Rotational Motion Traps"*).
  2. **Error Notebook:** an automated ledger of every question the student got wrong in PYQ Practice, Custom Tests (CTG), or Homework, with attempt counts and mastery resolution (+10 pts).
  3. **Revision Flashcards (RFC):** chapter-wise formula/concept flip cards with `mastered` / `needs_revision` tracking (interactive flip workflow detailed in `STU-08` §E.5).
- **Problem it solves:** Consolidates mistakes and saved questions into a persistent, user-scoped revision workspace that survives logout, device change, and backend restart.
- **Who uses it:** Authenticated students (Free and Premium — **no Premium gate** on notebooks, errors, or RFC); linked parents and SuperAdmins have **read-only** access via `studentId` override.
- **Expected outcome:** A student's bookmarks, notes, flashcard mastery, and resolved errors are **strictly isolated per student**, contain **zero fabricated seed data**, persist across backend restarts without duplication, and cannot be farmed for points.

---

## C. Existing Application Analysis

### C.1 Which Notebook Backend Is Real? (Critical Scope Distinction)
- **Use `/api/notebook*` and `/api/notebook/errors*` (`Backend/routers/marks_router.py`, Domain 5).** This is the live surface used by both React web and Flutter.
- **Do NOT use `/api/v1/notes*` (`Backend/routers/notes_router.py`).** Despite having richer features (versions, attachments, links, export, share, AI actions), its module docstring (`notes_router.py:13-15`) explicitly states: *"INTERNAL-ONLY (GAP-048, Phase 5 scope decision): this surface has no current portal workflow. Student note-taking lives in the Smart Notebooks surface."* Its `/ai-actions` endpoint is also a deterministic mock.

### C.2 Backend Routes & Authorization (`marks_router.py:113-153`, `388-564`)
- **Router prefix:** `/api`.
- **Read dependencies (`resolve_acting_user`, `resolve_student_override`):**
  - Verify Bearer JWT via `verified_principal_from_authorization`.
  - Optional `student_id` / `studentId` query param → `authorize_student_target(principal, target_id)`: allows **self**, **linked parent** (`_linked_child_ids` fails closed to `set()`), or **SuperAdmin**; otherwise `403`.
- **Mutation dependency (`resolve_student_actor`):**
  - Requires `principal["role"] == "student"` — Parents and Admins receive **`403 "Only the student account can modify this record."`** (`marks_router.py:136-140`).
  - If `student_id` query param is passed, it must match the authenticated student.
- **Endpoints (`marks_router.py:388-564`):**
  - `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/cards` → `FlashCardDeckResponse`
  - `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/card/{card_id}` → `{status, code, data: FlashCardItem}`
  - `POST /api/rfc/mastery` → `{cardId, masteryLevel: "mastered"|"needs_revision"}` (+5 weekly pts on `mastered`; also lacks idempotency guard on repeat calls, `rfc_notebook_assignment_service.py:605-606`)
  - `POST /api/notebook` (**201**) → `CreateNotebookRequest` → `NotebookItem`
  - `GET /api/notebook` → `{status: true, notebooks: [...]}` (used by web)
  - `GET /api/notebook/smart` → raw `List[NotebookItem]` (used by Flutter)
  - `PATCH /api/notebook/{notebook_id}` → rename / recolor / pin / archive (`UpdateNotebookRequest`) — **not called by Flutter**
  - `POST /api/notebook/question` → bookmark question(s) with `studentNote` — **not called by Flutter**
  - `GET /api/notebook/{notebook_id}/questions` → `{status, code, notebook, totalQuestions, questions[]}`
  - `GET /api/notebook/errors` → `ErrorNotebookListResponse` (`subject?`, `status=unresolved|mastered|all`, `mistakeType?`, `page>=1`, `1<=limit<=100`)
  - `POST /api/notebook/errors/{error_id}/resolve` → marks mastered (+10 weekly pts)

### C.3 Backend Service & Persistence (`rfc_notebook_assignment_service.py`)
- **Hybrid memory + Firestore architecture:**
  - `_ECOSYSTEM_STATE` (`lines 66-76`) holds process-local dicts for `rfc_mastery`, `notebooks`, `notebook_questions`, `error_notebook`, `daily_goals`, `daily_solved`, `weekly_points`.
  - `_ensure_student_seeded(student_id)` (`lines 397-534`) runs once per process per student (`hydrated_students`):
    1. Streams `rfc_mastery`, `error_notebook`, `daily_goals/{student_id}`, and `daily_activity` from Firestore.
    2. **If no remote docs exist (`remote_found == False`), it seeds fake demo data** (`STU14-GAP-02`): 14 days of `daily_solved` counts, `weekly_points = 640`, two notebooks (`nb_rotational_traps`, `nb_high_yield_kinetics`) with pre-filled notes, and two fake unresolved error entries (`err_seed_ph_03`, `err_seed_ph_02`).
  - **Confirmed P0 cross-student collision (`STU14-GAP-01`):** `_ECOSYSTEM_STATE["notebook_questions"]` is keyed **only by `notebook_id`**, not `(student_id, notebook_id)`:
    - Seed notebooks share the same IDs across every student; `setdefault` (`lines 483, 498`) only seeds once globally, so any student bookmarking into `nb_rotational_traps` writes into the shared bucket read by all other students (`lines 746-752`, `788`).
    - `BookmarkToNotebookRequest` defaults empty `notebookIds` to `["nb_rotational_traps"]` (`marks_sathee_models.py:308`), and `bookmark_question` auto-creates arbitrary client-supplied IDs (`lines 734-745`), causing further collisions; `_sync_notebooks_from_firestore` (`line 666`) overwrites `_ECOSYSTEM_STATE["notebook_questions"][nb_id]` with whichever student's Firestore doc synced last.
  - **Confirmed P1 duplicate errors after restart (`STU14-GAP-03`):** `record_error` keys `err_map` by `questionId` (`lines 832, 858`), but hydration keys `err_bucket` by `errorId` (`line 416`). After a restart, repeat mistakes on the same question miss `if qid in err_map` and write a second Firestore document instead of incrementing `attemptCount`.
  - **Confirmed P1 point farming (`STU14-GAP-04`):** `resolve_error` (`lines 896-909`) calls `add_weekly_points(student_id, 10)` unconditionally, even when `entry["isMastered"]` is already `True`.
  - **Single-document Firestore storage (`_persist_notebook`, `lines 148-174`):** Writes `smart_notebooks/{notebookId}` with `student_id` and the **entire `questions` map** (unbounded `studentNote` strings). Returns `503 "Notebook storage is temporarily unavailable. Please try again."` on real-Firestore write failure and rolls back in-memory state (good failure honesty, but vulnerable to Firestore's 1 MiB document limit — `STU14-GAP-05`).
- **What actually feeds the Error Notebook:**
  - Incorrect PYQ Practice attempts (`cpyqb_ctg_service.py:465-476`, uses `request.mistakeTag` or `commonMistakeType`).
  - Incorrect **attempted** CTG questions (`cpyqb_ctg_service.py:772-780`).
  - Incorrect Homework assignment answers (`rfc_notebook_assignment_service.py:1099-1105`).
  - **Not captured:** Unattempted CTG questions (`cpyqb_ctg_service.py:745-757` hits `continue`), despite the React web copy claiming *"wrong or unattempted"* (`StudentRevisionAndTools.tsx:714`).

### C.4 Existing Flutter Implementation (`Android_App/lib/features/revision/`)
- **Routes (`routes.dart:105-106`, `app_router.dart:486-498`):**
  - `/child/revision` → `RevisionHubPage` (`SegmentedButton`: `Flashcards` | `Notebooks` | `Errors`).
  - `/child/revision/notebook?notebookId=<id>&title=<title>` → `NotebookQuestionsPage`.
- **Provider (`revision_providers.dart:23-27`):** `StateNotifierProvider.autoDispose<RevisionController, RevisionState>`.
  - Constructor immediately fires `loadDeck()`, `loadNotebooks()`, and `loadErrors()` in parallel (`revision_controller.dart:159-161`).
- **Data source (`revision_remote_data_source.dart`):**
  - Implements `getFlashcards`, `markCardMastery`, `getNotebooks` (`GET /api/notebook/smart`), `createNotebook` (`POST /api/notebook`), `getNotebookQuestions`, `getErrors` (hardcoded `status` param from controller = `'unresolved'`, no `page`/`limit`/`subject`), `resolveError`.
  - **Missing methods:** `PATCH /api/notebook/{id}` (pin/rename/archive), `POST /api/notebook/question` (bookmark), `GET /api/notebook/errors` pagination/status/subject.
- **UI defects confirmed in `revision_hub_page.dart` & `notebook_questions_page.dart`:**
  - **Invisible colors (`STU14-GAP-06`):** `Color(int.parse(hex.substring(1), radix: 16))` (`lines 402-403, 496-497`) omits the `0xFF` alpha channel → `0x00RRGGBB` (100% transparent) for notebook dots and dialog swatches.
  - **Silent create failure & double-tap race (`STU14-GAP-07`):** `_showCreateDialog` never displays `state.notebookMessage`; `Create` doesn't bind `isCreatingNotebook`; tapping Create twice while saving causes the second call to return `false` immediately (`revision_controller.dart:247`), popping the dialog before the first request finishes.
  - **Read-only, stripped question cards (`STU14-GAP-08`):** `NotebookQuestionDto` drops `options`, `shift`, and `addedAt`; `NotebookQuestionsPage` renders only `statementHtml` + `studentNote` — no options, no answer reveal, no edit-note, no unbookmark, no "Practice notebook" action.
  - **Error tab limits (`STU14-GAP-09`):** Only `unresolved` + `mistakeType` filters; first 20 items only (no pagination); `_ErrorCard` re-attempt compares strings locally (`given == correct`), hints "option key or value" though MCQs only accept `"A"`–`"D"`, never calls `/api/cpyqb/practice/attempt`, and leaves `+10 pts — Mark Mastered` enabled regardless of re-attempt outcome.
  - **Flashcard mastery lost on reload (`STU14-GAP-10`):** `FlipFlashcard(mastery: state.masteryByCard[cardId])` (`line 159`) ignores `card.userMasteryLevel` returned by the backend; `kRevisionChapters` (`revision_controller.dart:15-22`) hardcodes 5 Physics/Chemistry chapters for every subject.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| List Smart Notebooks | View pinned-first, colour-coded notebooks with live question counts | Open `Revision Hub` → `Notebooks` | Shows only current student's non-archived notebooks | **Broken (P0 isolation)** | `GET /api/notebook/smart` | Student JWT (read: self/linked parent/admin) | Cross-student `notebook_questions` collision on shared IDs (`STU14-GAP-01`); fake seed notebooks (`STU14-GAP-02`) |
| Create Smart Notebook | Create notebook with title (1–100 chars), color, optional subject | Tap `New Notebook` → enter title & color → `Create` | Persists to Firestore; shows in list with `0 saved questions` | Partially implemented | `POST /api/notebook` (201) | Student JWT only | Invisible swatches (`STU14-GAP-06`); silent errors & double-tap pop (`STU14-GAP-07`) |
| Pin / Rename / Recolor / Archive | Manage notebook metadata | Long-press / overflow menu | Updates notebook and persists across refresh | Backend ready; **Flutter missing** | `PATCH /api/notebook/{notebook_id}` | Student JWT only | No Flutter data-source method or UI (`STU14-GAP-08`) |
| Delete Notebook | Permanently delete an empty/unwanted notebook | Overflow → Delete → confirm | Removes notebook and its bookmarks | **Not implemented (backend & Flutter)** | None (no `DELETE /api/notebook/{id}`) | Student JWT only | API gap (`STU14-GAP-08`) |
| Bookmark Question with Note | Save a PYQ / AI Hub / Snap & Solve question into one or more notebooks | Tap bookmark → pick notebook(s) → add optional note | Adds `{questionId, studentNote, addedAt}` to selected notebooks; stars PYQ attempt | Backend ready; **Flutter missing** | `POST /api/notebook/question` | Student JWT only | Empty `notebookIds` defaults to shared `nb_rotational_traps`; unbounded `studentNote` (`STU14-GAP-01/05/08`) |
| View Notebook Questions | Reopen notebook and review saved questions + notes | Tap notebook card | Shows statement, MCQ options, personal note, shift/date; survives refresh | Partially implemented | `GET /api/notebook/{notebook_id}/questions` | Student JWT (read: self/linked parent/admin) | `options`/`shift`/`addedAt` dropped; cross-student seed leak (`STU14-GAP-01/08`) |
| Edit Note / Unbookmark | Update personal note or remove a saved question | Swipe / edit icon on question card | Updates or removes bookmark without deleting the question | **Not implemented (backend & Flutter)** | None (no `PATCH`/`DELETE /api/notebook/question`) | Student JWT only | API gap (`STU14-GAP-08`) |
| Practice Saved Notebook | Launch a CTG/custom session from notebook questions | Tap `Practice Notebook` | Generates a timed test from bookmarked `questionIds` | **Not implemented** | `POST /api/custom-test/generate` (`questionIds` support requires verification) | Student JWT | Proposed enhancement (`STU14-GAP-08`) |
| Automated Error Logging | Capture wrong answers from Practice, CTG & Homework | Submit wrong answer | Upserts one entry per `(student, question)` with `attemptCount`, `mistakeType`, solution | **Partially implemented (P1)** | `record_error` via `cpyqb_ctg_service` & `submit_assignment` | Server-side on student activity | Duplicate docs after restart (`STU14-GAP-03`); fake seed errors (`STU14-GAP-02`); unattempted CTG skipped |
| Filter & Page Errors | Filter by subject, status (`unresolved`/`mastered`/`all`), mistake type; paginate | Tap filter chips / scroll | Accurate filtered pages with `totalCount` | Partially implemented | `GET /api/notebook/errors` | Student JWT (read: self/linked parent/admin) | Flutter hardcodes `unresolved`, omits `subject` & `page` (stuck at 20 items) (`STU14-GAP-09`) |
| Re-attempt & Resolve Mistake | Retry a mistake and mark it mastered for +10 pts | Re-attempt → submit → `Mark Mastered` | Server records attempt; +10 pts awarded **once** on first resolve | **Partially implemented (P1)** | `POST /api/cpyqb/practice/attempt` + `POST /api/notebook/errors/{id}/resolve` | Student JWT only | Resolve not idempotent (`STU14-GAP-04`); Flutter re-attempt is local string match & doesn't gate resolve (`STU14-GAP-09`) |
| Revision Flashcards (RFC) | Browse chapter formula cards, flip, mark `mastered`/`needs_revision` | Flip card → `Got It` / `Needs Revision` | Persists mastery; pill reflects saved state after reload | Partially implemented | `GET /api/rfc/.../cards`, `POST /api/rfc/mastery` | Student JWT | Saved `userMasteryLevel` ignored on reload; hardcoded chapters; no optimistic rollback (`STU-08`, `STU14-GAP-10`) |

---

## E. Screen-by-Screen Documentation

### E.1 `RevisionHubPage` (`/child/revision`) — Notebooks Tab (Tab 1)
1. **Screen name & purpose:** `RevisionHubPage` → `_NotebooksTab` — create, organize, pin, archive, and open colour-coded Smart Notebooks.
2. **Entry point:** `ChildShellPage` → `More` → `Flashcards & Notebooks` (`/child/revision?tab=notebooks` — add `tab` query param); quick action from `PYQ Bank` bookmark sheet (`STU-07`).
3. **Navigation destinations:**
   - Tap notebook → `/child/revision/notebook?notebookId=<id>&title=<encoded title>`.
   - `New Notebook` → modal dialog / bottom sheet.
   - Back → `/child/dashboard`.
4. **UI layout (Light Lavender Luxury):**
   - Top segmented control: `Flashcards` | `Notebooks` | `Errors` (with unresolved error count badge).
   - `Notebooks` header row: `My Smart Notebooks` + filter chips `Active` / `Archived` + primary `New Notebook` button.
   - Notebook grid/list: 2-column grid on tablet/desktop, 1-column list on phone. Each frosted glass card shows an **opaque** color bar/dot, title, `subjectId` tag (if set), `N saved questions`, `Pinned` icon, and overflow menu (`Pin/Unpin`, `Rename`, `Change colour`, `Archive` / `Restore`).
5. **Header & app bar:** Transparent `AppBar` over `GlassBackground`, title `Revision Hub`.
6. **Buttons & actions:**
   - `New Notebook`: opens create sheet; disabled while `isCreatingNotebook`.
   - Notebook card tap: opens `NotebookQuestionsPage`.
   - Overflow actions: call `PATCH /api/notebook/{id}` and refresh list (or update in place).
7. **Forms & validation:**
   - Title: trimmed, `1..100` characters (matches `CreateNotebookRequest`); show inline error if empty or >100 chars.
   - Colour: palette of 5–8 hex values converted with **`0xFF000000 | rgb`** so dots/swatches are opaque; selected swatch shows a check icon + border.
   - Subject (optional): `physics`, `chemistry`, `mathematics`, `biology` filtered to the student's exam scope.
   - Double-submit guard: disable `Create` while `isCreatingNotebook` is true; do **not** pop the dialog on a rejected duplicate tap.
8. **Loading state:** `SkeletonLoader` cards while `isLoadingNotebooks`; spinner inside `Create` button during save.
9. **Empty state:** For brand-new students (once demo seeds are removed): *"No notebooks yet — create your first notebook or bookmark a tough PYQ from the Question Bank."*
10. **Error state:** List load failure → `ErrorState('Could not load notebooks', message, onRetry)`. Create failure → inline error inside the dialog (`role="alert"` / `liveRegion`) keeping entered title intact.
11. **Success state:** Snackbar *"Notebook created"*; new card appears immediately with opaque color dot and `0 saved questions`.
12. **Responsive behaviour:** Phone: single-column list + FAB/primary button; Tablet (≥900 dp): 2–3 column `GridView`.
13. **Accessibility requirements:** Color dot has text label (never color-only identification); swatches ≥48×48 dp touch targets with `Semantics(label: 'Blue colour, selected')`; overflow menu keyboard/screen-reader accessible.
14. **API calls triggered:** `GET /api/notebook/smart` (`?includeArchived=true` when `Archived` selected); `POST /api/notebook`; `PATCH /api/notebook/{id}`.
15. **Data displayed:** `notebookId`, `title`, `colorHex`, `subjectId`, `questionCount`, `isPinned`, `isArchived`, `createdAt` (add `createdAt` to `SmartNotebookDto` — currently dropped).
16. **Permission requirements:** Student JWT for create/update; read-only view for linked Parent / SuperAdmin (hide `New Notebook` and overflow menus when acting as parent/admin).

### E.2 `NotebookQuestionsPage` (`/child/revision/notebook`)
1. **Screen name & purpose:** Displays all bookmarked questions and personal notes inside one Smart Notebook.
2. **Entry point:** Tap notebook card in `_NotebooksTab`; deep link `/child/revision/notebook?notebookId=...` (fetch notebook metadata if `title` query param is absent).
3. **Navigation destinations:**
   - Back → `/child/revision?tab=notebooks`.
   - `Practice Notebook` (proposed) → `/child/tests/custom/run` (`STU-08`).
   - `Ask Hermes` on a question → `/child/mentor` with question pre-filled (`STU-16`).
4. **UI layout:**
   - `AppBar` with notebook title + subtitle `N saved questions` + overflow (`Rename`, `Pin`, `Archive`).
   - Optional `Practice Notebook` gradient banner button when `totalQuestions > 0`.
   - Question cards: exam/year/shift badge, subject • chapter • topic, `LatexRenderer(statementHtml)`, **expandable MCQ options / NAT input** (using existing `options` payload), collapsible **Personal Note** editor, and actions (`Edit Note`, `Remove Bookmark` [requires backend endpoint], `Ask Hermes`).
5. **Header & app bar:** Notebook title; back button preserves `Notebooks` tab via query param.
6. **Buttons & actions:** Expand options, Reveal answer/solution (via practice attempt or PYQ detail), Edit note, Remove, Practice Notebook, Ask Hermes.
7. **Forms & validation:** Personal note multiline field; enforce client + server max length (recommend 2,000 chars; currently unbounded in `BookmarkToNotebookRequest`).
8. **Loading state:** `SkeletonLoader` list while `isLoadingNotebookQuestions`.
9. **Empty state:** *"No saved questions in this notebook yet. Bookmark PYQs from the Question Bank or save questions from Snap & Solve."* + `Browse PYQ Bank` CTA.
10. **Error state:** `ErrorState('Could not load questions', ...)` with Retry (covers `404` if notebook was archived/deleted by another session).
11. **Success state:** Saved note updates inline; removed question animates out and notebook `questionCount` decrements on return.
12. **Responsive behaviour:** Phone: full-width cards; Tablet: two-column grid or master-detail with Hermes panel.
13. **Accessibility requirements:** Expandable options expose `Semantics(expanded: ...)`; LaTeX scrolls horizontally without clipping.
14. **API calls triggered:** `GET /api/notebook/{notebook_id}/questions`; (proposed) `PATCH`/`DELETE /api/notebook/question`; `POST /api/cpyqb/practice/attempt` when answering inside notebook.
15. **Data displayed:** Full `NotebookQuestionDto` **extended** with `options` (`List<String>`/map — verify `FlashCardItem`/PYQ option shape), `shift`, `addedAt`, plus existing fields.
16. **Permission requirements:** Student JWT (or linked parent/admin read-only; hide edit/remove/practice for read-only viewers).

### E.3 `RevisionHubPage` — Errors Tab (Tab 2)
1. **Screen name & purpose:** `_ErrorsTab` — review automatically logged mistakes from Practice, Custom Tests, and Homework; re-attempt, view solution, and mark mastered.
2. **Entry point:** `Revision Hub` → `Errors` segment (`/child/revision?tab=errors`); post-test CTA *"Review N mistakes in Error Notebook"* (`STU-08`, `STU-11`).
3. **Navigation destinations:** `Ask Hermes` → `/child/mentor`; `Practice similar` → `STU-07` (Premium Similar Questions) or `STU-08`.
4. **UI layout:**
   - Filter bar:
     - Status chips: `Unresolved` (default) | `Mastered` | `All`.
     - Subject dropdown: `All` + student's exam subjects.
     - Mistake type chips: `formula_mixup`, `calculation`, `conceptual`, `silly` (toggleable).
   - Summary strip: `Showing X of totalCount mistakes`.
   - `_ErrorCard` list: mistake-type `StatusPill`, `subject • chapter • from testName`, `LatexRenderer(questionText)`, `Your answer` vs `Correct key`, `N attempts`, collapsible solution (`solutionText`), and actions.
5. **Header & app bar:** Shared `Revision Hub` app bar.
6. **Buttons & actions:**
   - `Re-attempt`: expands option buttons (for MCQs, rendered from question options — or numeric field for NAT) instead of free-text "key or value".
   - `Submit Re-attempt`: calls `POST /api/cpyqb/practice/attempt` so `attemptCount`, heatmap, and mastery are server-verified.
   - `Mark Mastered (+10 pts)`: enabled after a verified correct re-attempt (or via explicit confirmation if allowing manual resolve); disabled while `resolvingErrorId == errorId`; removed from `Unresolved` list on success.
   - `Load more` / infinite scroll: increments `page` until `items.length >= totalCount`.
7. **Forms & validation:** MCQ selection required before submit; NAT numeric input validated.
8. **Loading state:** Skeleton cards on initial load / filter change; inline spinner on `Mark Mastered` and `Submit Re-attempt`.
9. **Empty state:** *"No unresolved errors! Mistakes from PYQ practice, custom tests, and homework appear here automatically."*
10. **Error state:** Retryable `ErrorState` on fetch failure; snackbar on resolve/re-attempt failure (card stays in list).
11. **Success state:** *"+10 pts — error marked mastered"* banner; card moves to `Mastered` filter.
12. **Responsive behaviour:** Phone: single column; Tablet: filter rail on left, error cards on right.
13. **Accessibility requirements:** Correct/incorrect feedback includes icon + text (not color alone); `liveRegion` announces resolve success.
14. **API calls triggered:** `GET /api/notebook/errors?status=&subject=&mistakeType=&page=&limit=`; `POST /api/cpyqb/practice/attempt`; `POST /api/notebook/errors/{error_id}/resolve`.
15. **Data displayed:** `errorId`, `questionId`, `testName`, `subject`, `chapter`, `topic`, `questionText`, `studentSelectedOption`, `correctOption`, `solutionText`, `mistakeType`, `attemptCount`, `isMastered`, `createdAt`, `totalCount`, `page`.
16. **Permission requirements:** Student JWT for resolve/re-attempt; read-only for linked Parent / SuperAdmin.

### E.4 End-to-End Workflow Diagram

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant UI as RevisionHubPage / NotebookQuestionsPage
    participant C as RevisionController
    participant DS as RevisionRemoteDataSource
    participant API as FastAPI marks_router (/api)
    participant SVC as MarksEcosystemService
    participant FS as Firestore (Admin SDK)

    Note over S,FS: Fix STU14-GAP-02 first: stop injecting fake demo notebooks/errors/points
    S->>UI: Open Revision Hub -> Notebooks tab
    UI->>C: loadNotebooks() (lazy per active tab)
    C->>DS: GET /api/notebook/smart
    DS->>API: Bearer <student JWT>
    API->>SVC: list_notebooks(student_id=jwt.sub)
    SVC->>FS: smart_notebooks.where("student_id", "==", uid)
    Note over SVC: [FIX STU14-GAP-01] key question buckets by "{uid}:{nb_id}", never global nb_id
    SVC-->>UI: List<SmartNotebookDto> (pinned first)
    S->>UI: Tap "New Notebook" -> title + opaque color -> Create
    UI->>C: createNotebook(title, colorHex)
    C->>DS: POST /api/notebook
    DS->>API: 201 NotebookItem (503 -> keep dialog open + show error)
    C-->>UI: Snackbar + refresh list
    S->>UI: Tap notebook card
    UI->>C: openNotebook(notebookId)
    C->>DS: GET /api/notebook/{notebookId}/questions
    DS-->>UI: Questions incl. options, studentNote, addedAt
    S->>UI: Switch to Errors tab -> filter subject/type/status -> scroll
    UI->>C: loadErrors(status, subject, mistakeType, page)
    C->>DS: GET /api/notebook/errors?page=1&limit=20
    DS-->>UI: ErrorNotebookListResponse { totalCount, page, items }
    S->>UI: Re-attempt -> Submit (server-graded) -> Mark Mastered
    UI->>DS: POST /api/cpyqb/practice/attempt -> POST /api/notebook/errors/{id}/resolve
    Note over API,SVC: [FIX STU14-GAP-04] award +10 pts only if isMastered was false (idempotent)
    SVC->>FS: Update error_notebook/{errorId} (keyed consistently by questionId [FIX STU14-GAP-03])
    DS-->>UI: Card removed from Unresolved; +10 pts snackbar
```

---

## F. API Documentation

### F.1 Smart Notebooks (`/api/notebook*`)

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/notebook/smart` | JWT (self, linked parent via `?studentId=`, or SuperAdmin) | Query: `includeArchived` (`bool=false`), `studentId?` | `200` → `List[NotebookItem]` (pinned first, then `createdAt` asc) | `401`, `403` (unlinked student) | `_NotebooksTab` | `ErrorState` + Retry |
| `GET` | `/api/notebook` | Same as above | `includeArchived=false`, `studentId?` | `200` → `{ "status": true, "notebooks": [...] }` | `401`, `403` | Web `StudentRevisionAndTools.tsx` | Web uses this envelope variant |
| `POST` | `/api/notebook` | **Student JWT only** (`resolve_student_actor`) | `{ title (1..100)*, colorHex="#1589EE", subjectId? }` | `201` → `NotebookItem` (`questionCount: 0`) | `401`, `403` (parent/admin), `422` (title empty/>100), `503` (Firestore write failed) | Create Notebook sheet | Keep sheet open, show `detail`, re-enable Create |
| `PATCH` | `/api/notebook/{notebook_id}` | **Student JWT only** | `{ title?, colorHex?, isPinned?, isArchived? }` | `200` → `NotebookItem` | `401`, `403`, `404`, `422`, `503` | Notebook overflow menu | Roll back optimistic tile; snackbar |
| `POST` | `/api/notebook/question` | **Student JWT only** | `{ questionId*, notebookIds?: [], notebookId?, studentNote?, personalNote? }` | `200` → `{ status, code, message, data: { questionId, notebookIds, studentNote } }` | `401`, `403`, `404` (question not found/unpublished), `422`, `503` | PYQ Bank / AI Hub / Notebook picker | Show error; never default silently to shared `nb_rotational_traps` (fix validator) |
| `GET` | `/api/notebook/{notebook_id}/questions` | JWT (self, linked parent, SuperAdmin) | Path: `notebook_id` | `200` → `{ status, code, notebook, totalQuestions, questions[] }` | `401`, `403`, `404` | `NotebookQuestionsPage` | `ErrorState` + Retry |
| ~~`DELETE`~~ | `/api/notebook/{notebook_id}` | — | — | **NOT IMPLEMENTED** | `404`/`405` | — | Requires new backend endpoint (Phase 2 backend task) |
| ~~`PATCH` / `DELETE`~~ | `/api/notebook/question` | — | — | **NOT IMPLEMENTED** (no edit-note or unbookmark route) | — | — | Requires new backend endpoint |

### F.2 Error Notebook (`/api/notebook/errors*`)

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/notebook/errors` | JWT (self, linked parent, SuperAdmin) | Query: `subject?`, `status=unresolved\|mastered\|all`, `mistakeType?`, `page>=1`, `limit` (1..100, default 20) | `200` → `ErrorNotebookListResponse { success, status, totalCount, page, items[] }` | `401`, `403`, `422` (page<1 or limit>100) | `_ErrorsTab` | `ErrorState` + Retry; append pages |
| `POST` | `/api/notebook/errors/{error_id}/resolve` | **Student JWT only** | Path: `error_id` (accepts `errorId` or `questionId`) | `200` → `{ success: true, status: 200, message, data: ErrorNotebookEntry }` | `401`, `403`, `404`, `422` | `_ErrorCard` | Snackbar error; keep card in list |

### F.3 Revision Flashcards (`/api/rfc/*`, cross-ref `STU-08` §E.5)

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen |
|---|---|---|---|---|---|---|
| `GET` | `/api/rfc/subject/{subject_id}/chapter/{chapter_id}/cards` | JWT (self, linked parent, SuperAdmin) | Path: `subject_id`, `chapter_id` (`all` supported) | `200` → `FlashCardDeckResponse` | `401`, `403` | `_FlashcardsTab` |
| `GET` | `/api/rfc/subject/{subject_id}/chapter/{chapter_id}/card/{card_id}` | JWT | Path params | `200` → `{ status, code, data: FlashCardItem }` | `401`, `404` | Card detail |
| `POST` | `/api/rfc/mastery` | **Student JWT only** | `{ cardId*, masteryLevel: "mastered"\|"needs_revision" }` | `200` → `{ status, code, message, data: { cardId, userMasteryLevel } }` | `401`, `403`, `404`, `422` | `FlipFlashcard` |

### F.4 Actual JSON Schemas (From `marks_sathee_models.py` & Service)

**`NotebookItem` (`lines 280-288`):**
```json
{
  "notebookId": "nb_965e9601",
  "title": "Organic Named Reactions",
  "colorHex": "#8B5CF6",
  "subjectId": "chemistry",
  "questionCount": 3,
  "isPinned": false,
  "isArchived": false,
  "createdAt": "2026-12-15T10:30:00.123456+00:00"
}
```

**`GET /api/notebook/{notebook_id}/questions` (`rfc_notebook_assignment_service.py:809-815`):**
```json
{
  "status": true,
  "code": 200,
  "notebook": {
    "notebookId": "nb_965e9601",
    "title": "Organic Named Reactions",
    "colorHex": "#8B5CF6",
    "subjectId": "chemistry",
    "isPinned": false,
    "isArchived": false,
    "createdAt": "2026-12-15T10:30:00.123456+00:00"
  },
  "totalQuestions": 1,
  "questions": [
    {
      "questionId": "q_jee_2024_ch_01",
      "exam": "JEE Main",
      "year": 2024,
      "shift": "Shift 1",
      "subject": "Chemistry",
      "chapter": "Chemical Kinetics",
      "topic": "First Order Reactions",
      "statementHtml": "For a first-order reaction, $t_{99.9\\%}$ is how many times $t_{1/2}$?",
      "options": ["2", "5", "10", "100"],
      "studentNote": "t_99.9% = 10 × t_1/2 for any first-order reaction.",
      "addedAt": "2026-12-15T10:31:00+00:00"
    }
  ]
}
```

**`GET /api/notebook/errors` → `ErrorNotebookListResponse` (`marks_sathee_models.py:314-336`):**
```json
{
  "success": true,
  "status": 200,
  "totalCount": 1,
  "page": 1,
  "items": [
    {
      "errorId": "err_4f8a2c1d",
      "questionId": "q_jee_2023_ph_03",
      "testName": "CPYQB Practice Mode",
      "subject": "Physics",
      "chapter": "Electrostatics",
      "topic": "Gauss Law",
      "questionText": "<p>Three charges are placed along a line...</p>",
      "studentSelectedOption": "A",
      "correctOption": "C",
      "solutionText": "<p>Consider equilibrium of the extreme charge $Q$...</p>",
      "mistakeType": "conceptual",
      "attemptCount": 2,
      "isMastered": false,
      "createdAt": "2026-12-15T09:15:00+00:00"
    }
  ]
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK reads/writes (`allow read, write: if false;`). All persistence goes through FastAPI using the Firebase Admin SDK. Flutter must **never** query these collections directly.
- **Collections used by `MarksEcosystemService`:**

| Collection | Document ID | Fields written | Relationships & ownership | Known issues |
|---|---|---|---|---|
| `smart_notebooks` | `nb_<hex8>` (or semantic `nb_*`) | `notebookId`, `title`, `colorHex`, `subjectId?`, `isPinned`, `isArchived`, `createdAt` (ISO string), `student_id`, `questions: Map<questionId, {questionId, studentNote, addedAt}>` | `student_id` → `students/{student_id}`; `questions` keys → PYQ dataset question IDs | **P0:** in-memory `_ECOSYSTEM_STATE["notebook_questions"]` keyed only by `nb_id` (`STU14-GAP-01`); **P2:** entire `questions` map embedded in 1 MiB-limited doc (`STU14-GAP-05`); no `updatedAt` |
| `error_notebook` | `err_<hex8>` (or `err_seed_*` demo) | `errorId`, `questionId`, `testName`, `subject`, `chapter`, `topic`, `questionText`, `studentSelectedOption`, `correctOption`, `solutionText`, `mistakeType`, `attemptCount`, `isMastered`, `createdAt`, `student_id`, `updated_at` | `student_id` → student; `questionId` → PYQ question | **P1:** memory keyed by `questionId` vs Firestore hydrated by `errorId` → duplicates after restart (`STU14-GAP-03`); `resolve_error` re-awards +10 pts (`STU14-GAP-04`); demo seeds (`STU14-GAP-02`) |
| `rfc_mastery` | `{student_id}_{card_id}` | `student_id`, `card_id`, `mastery_level` (`mastered`\|`needs_revision`), `updated_at` | Composite key ties card mastery to one student | No idempotency guard on `+5` weekly pts for repeat `mastered` calls (`rfc_notebook_assignment_service.py:605-606`) |
| `pyq_user_attempts` (via `_persist_user_attempt`) | Per student/question | `status`, `isStarred: true`, etc. | Updated when a question is bookmarked (`lines 763-766`) | Best-effort persist |
| `daily_activity` | `{student_id}_{YYYY-MM-DD}` | `student_id`, `date`, `solved_count`, `weekly_points`, `updated_at` | Aggregated points from resolve (+10) & flashcards (+5) | Inflated by non-idempotent resolve (`STU14-GAP-04`) and seeded `640` starting points (`STU14-GAP-02`) |
| `daily_goals` | `{student_id}` | `student_id`, `daily_target`, `updated_at` | Student daily target | Seeded activity when no remote state (`STU14-GAP-02`) |

- **Firestore indexes:** Queries filter only on `.where("student_id", "==", student_id)` (single-field index, no composite index required); sorting and pagination happen **in Python memory** after streaming all matching docs — unbounded read cost as error/activity history grows (`STU14-GAP-05`).
- **Persistence after restart:** Real notebooks and errors reload from Firestore on first access, **but** with the keying mismatch (`STU14-GAP-03`) and in-memory cross-student bucket overwrites (`STU14-GAP-01`) documented above.

---

## H. Flutter Implementation Specification (No Code)

- **Backend prerequisites (coordinate as Phase 2 P0/P1 blockers — do not silently expand Flutter scope):**
  1. **Namespace in-memory notebook questions (`STU14-GAP-01`):** Key `_ECOSYSTEM_STATE["notebook_questions"]` by `f"{student_id}:{notebook_id}"` (or eliminate the shared global bucket and read/write through the student's own `nb_map` + Firestore doc). Reject arbitrary unknown `notebookIds` in `bookmark_question` with `404` instead of auto-creating global semantic buckets, and remove the `"nb_rotational_traps"` default in `BookmarkToNotebookRequest.normalize_fields` (`marks_sathee_models.py:308`).
  2. **Remove production demo seeding (`STU14-GAP-02`):** Gate `_ensure_student_seeded` demo notebooks, fake `err_seed_*` entries, and fake `daily_solved`/`weekly_points = 640` behind an explicit `SEED_DEMO_DATA=true` dev/test flag (default `false`).
  3. **Unify Error Notebook keying (`STU14-GAP-03`):** Key `err_map` consistently by `questionId` on hydration (`err_bucket[data["questionId"]] = data`), and migrate/deduplicate any existing `error_notebook` docs per `(student_id, questionId)` with an approved migration plan (requires owner approval before touching existing data).
  4. **Make resolve (and flashcard mastery) idempotent (`STU14-GAP-04`):** In `resolve_error`, if `entry["isMastered"]` is already `True`, return `200` with the existing entry without calling `add_weekly_points`; use Firestore transactions or atomic increments for points.
  5. **Add missing notebook APIs (`STU14-GAP-08`):** `DELETE /api/notebook/{notebook_id}` (or document archive-only policy), `PATCH /api/notebook/question` (update `studentNote`), `DELETE /api/notebook/question` (unbookmark), add `max_length` on `studentNote` (e.g., 2,000), and move bookmarked questions to a subcollection `smart_notebooks/{nb_id}/questions/{question_id}` to avoid the 1 MiB document cap (`STU14-GAP-05`).
- **Flutter `RevisionRemoteDataSource` & DTOs:**
  - Add `updateNotebook(notebookId, {title, colorHex, isPinned, isArchived})` (`PATCH /api/notebook/{id}`), `bookmarkQuestion(questionId, notebookIds, {studentNote})` (`POST /api/notebook/question`), and (once backend lands) `deleteNotebook`, `updateNotebookQuestionNote`, `removeNotebookQuestion`.
  - Extend `getErrors` with `subject`, `status`, `page`, `limit` and return `ErrorNotebookPageDto { totalCount, page, items }` instead of dropping `totalCount`.
  - Extend `NotebookQuestionDto` with `options` (`List<String>` or `Map<String, String>` — handle both from `options` JSON), `shift`, and `addedAt`; add `createdAt` to `SmartNotebookDto`.
- **Flutter Controllers (`RevisionController` → split or lazy-load):**
  - Do not fire all three loaders in the constructor; load lazily when each tab is first selected (`ensureTabLoaded(tab)`).
  - Read initial tab from `/child/revision?tab=notebooks|errors` so back navigation and web refresh stay on the right segment.
  - `createNotebook`: guard double taps without returning a premature `false` that pops the dialog; expose `notebookError` separately from success `notebookMessage`.
  - `markMastery`: initialize `masteryByCard` from `deck.cards` (`userMasteryLevel`) and roll back on failure (`STU-08`).
  - `resolveError`: disable while in-flight; only remove card after `ApiSuccess`.
- **Flutter UI fixes:**
  - **Opaque colors (`STU14-GAP-06`):** parse hex with `Color(0xFF000000 | int.parse(hex.replaceFirst('#', ''), radix: 16))`.
  - **Create dialog (`STU14-GAP-07`):** render inline `notebookError`, bind `isLoading: state.isCreatingNotebook` and `onPressed: state.isCreatingNotebook ? null : ...`.
  - **`NotebookQuestionsPage`:** render MCQ `options` in a collapsible panel, add `Practice Notebook` and `Ask Hermes` actions, and add note edit/remove once endpoints exist.
  - **`_ErrorsTab`:** add `Unresolved | Mastered | All` chips, subject dropdown, paginated loading (`page`, `totalCount`), server-graded re-attempt via `POST /api/cpyqb/practice/attempt` (`STU-07`), and gate `Mark Mastered` appropriately.
  - **`_FlashcardsTab`:** fall back to `card.userMasteryLevel` for the status label and derive chapter list dynamically from syllabus (`STU-05`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P0):** Namespace `notebook_questions` per `(student_id, notebook_id)`, reject unknown `notebookIds`, and remove `nb_rotational_traps` fallback in `BookmarkToNotebookRequest` | Zero cross-student notebook question/note leakage (`STU14-GAP-01`) | `STU-01` |
| 2 | **Backend (P1):** Disable demo notebook/error/activity seeding unless explicit dev flag is set; unify `error_notebook` hydration key to `questionId`; make `resolve_error` & `update_card_mastery` point awards idempotent | Real new accounts start empty; no duplicate errors after restart; no point farming (`STU14-GAP-02/03/04`) | Step 1; owner approval before any existing-data dedupe |
| 3 | **Backend (P2):** Add `PATCH`/`DELETE /api/notebook/question`, `DELETE /api/notebook/{id}` (or archive-only contract), `studentNote` max length, and subcollection storage plan | Full notebook CRUD + safe Firestore document sizes (`STU14-GAP-05/08`) | Step 1 |
| 4 | **Flutter:** Add `PATCH /api/notebook/{id}` & `POST /api/notebook/question` to `RevisionRemoteDataSource`/repository; extend `SmartNotebookDto`, `NotebookQuestionDto` (`options`, `shift`, `addedAt`, `createdAt`), and `ErrorNotebookPageDto` | Complete typed API coverage matching backend | Steps 1–3 |
| 5 | **Flutter:** Fix opaque `Color(0xFF...)` parsing, create-dialog inline errors/loading/double-tap guard, and lazy per-tab loading with `?tab=` route param | Visible swatches/dots; no silent failures or premature dialog pop (`STU14-GAP-06/07/11`) | `STU-01` |
| 6 | **Flutter:** Add notebook overflow actions (Pin/Unpin, Rename, Archive/Restore), Notebook Picker sheet for bookmarking from PYQ/AI Hub/Snap & Solve, and Delete confirmation | Students can organize and bookmark without leaving the flow (`STU-07`, `STU-13`) | Steps 3–5 |
| 7 | **Flutter:** Upgrade `NotebookQuestionsPage` to show MCQ options, personal notes (edit/remove once Step 3 lands), `Practice Notebook`, and `Ask Hermes` | Saved questions are actionable revision material (`STU14-GAP-08`) | Step 4 |
| 8 | **Flutter:** Upgrade `_ErrorsTab` with status/subject/mistake filters, pagination (`totalCount`/`Load more`), server-graded re-attempt, and idempotent `Mark Mastered` | All errors reachable; accurate attempt counts & +10 pts (`STU14-GAP-09`) | Steps 2, 4 |
| 9 | **Flutter:** Hydrate flashcard mastery pills from `userMasteryLevel`, roll back failed mastery updates, and replace hardcoded `kRevisionChapters` with syllabus chapters | Reload-safe flashcard state (`STU14-GAP-10`, `STU-08`) | `STU-05` |
| 10 | **Web (minor copy fix):** Correct `StudentRevisionAndTools.tsx:714` copy to say "wrong attempted questions" unless unattempted logging is intentionally added | UI copy matches actual backend behavior | Step 2 |
| 11 | **Theme & a11y:** Apply Light Lavender Luxury glass cards, responsive 2-col tablet grid, ≥48 dp targets, and live-region announcements | Consistent visual quality across phone & tablet | Phase 5 theme |
| 12 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project, including backend restart & two-student isolation | All §J pass/fail criteria green | Steps 1–11 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| **Two students bookmark into notebooks on a fresh backend** | **Security (P0)** | Student B never sees Student A's bookmarked questions or `studentNote` in any notebook (including former seed IDs) (`STU14-GAP-01`) |
| **Brand-new student (zero Firestore docs) opens Revision Hub & Dashboard** | **Data integrity (P1)** | 0 notebooks, 0 errors, 0 fake `daily_solved` history, `0` starting weekly points (`STU14-GAP-02`) |
| **Create notebook → restart backend → reopen notebook** | Persistence | Created notebook and its bookmarks/notes reload from Firestore with identical `questionCount` |
| **Get Question Q wrong → restart backend → get Q wrong again** | **Persistence (P1)** | Exactly **one** `error_notebook` doc for `(student, Q)`; `attemptCount` increments from 1 → 2 (`STU14-GAP-03`) |
| **Tap `Mark Mastered` twice / replay resolve request** | **Idempotency (P1)** | First call awards +10 pts; second call returns `200` with `isMastered=true` and awards **0** additional points (`STU14-GAP-04`) |
| Parent JWT calls `POST /api/notebook` or `POST /api/notebook/errors/{id}/resolve` | RBAC | `403 "Only the student account can modify this record."`; no state mutated |
| Student A calls `GET /api/notebook/smart?studentId=<Student B>` or `GET /api/notebook/errors?studentId=<Student B>` | RBAC / Ownership | `403 Forbidden` |
| Linked Parent / SuperAdmin reads child's notebooks & errors with `?studentId=` | RBAC | `200 OK` read-only data; Flutter hides mutation buttons in read-only mode |
| Create notebook with empty / 101-char title; Firestore unavailable (`503`) | Negative / Failure | Client blocks empty/>100 chars; on `503`, dialog stays open with inline error and title preserved (`STU14-GAP-07`) |
| Rapid double-tap `Create` | Race condition | Exactly one notebook created; dialog closes only after first request completes |
| Notebook color swatches & list dots | UI regression | Render opaque colors (`alpha = 255`), not invisible (`STU14-GAP-06`) |
| Notebook with >20 bookmarked questions (after subcollection migration) | Scale (P2) | All questions load/paginate without Firestore 1 MiB document `503` (`STU14-GAP-05`) |
| Error Notebook with 25 unresolved errors across Physics & Chemistry | Pagination / Filter | Page 1 shows 20 + `totalCount=25`; `Load more` fetches remaining 5; subject & `mastered` filters work (`STU14-GAP-09`) |
| Re-attempt MCQ in Error Notebook | Positive / Negative | Select option `B` → server grades incorrect → `attemptCount` updates; select correct option → `Mark Mastered` succeeds and card moves to `Mastered` |
| Mark flashcard `mastered` → pull-to-refresh / reopen tab | State hydration | Pill still shows `Marked as mastered` from `userMasteryLevel` (`STU14-GAP-10`) |
| Bookmark a PYQ from `PYQ Bank`, `Snap & Solve` (`STU-13`), or `AI Hub` (`STU-12`) | Cross-module E2E | Notebook picker lists student's notebooks + inline `Create new`; saved question appears in chosen notebook |
| Unattempted CTG question | Negative | Not logged to Error Notebook (or web copy updated to match); attempted wrong CTG & Homework questions are logged |
| Phone 360×800 & tablet 1024×768 | Responsive / a11y | No overflow; opaque color + title labels; TalkBack/VoiceOver announces errors and +10 pts confirmation |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU14-GAP-01 (P0 — Cross-student notebook question & private note exposure in backend memory):**
   - **Evidence:** `_ECOSYSTEM_STATE["notebook_questions"]` is keyed solely by `notebook_id` (`rfc_notebook_assignment_service.py:69`). Seed IDs `nb_rotational_traps` / `nb_high_yield_kinetics` are shared across all students (`lines 82, 461-462`), seeded via global `setdefault` (`lines 483, 498`), written on bookmark (`lines 746-752`), and read on open (`line 788`). `BookmarkToNotebookRequest` defaults missing IDs to `["nb_rotational_traps"]` (`marks_sathee_models.py:308`), and `bookmark_question` auto-creates arbitrary client IDs (`lines 734-745`). `_sync_notebooks_from_firestore` (`line 666`) also overwrites the global bucket with whichever student's Firestore doc synced last.
   - **Impact:** One student's bookmarked questions and private notes can appear in another student's notebook (and be overwritten) within the same backend process.
2. **STU14-GAP-02 (P1 — Fabricated demo data seeded into real new student accounts):**
   - **Evidence:** `_ensure_student_seeded` (`lines 449-534`) populates 14 days of fake `daily_solved` counts, `weekly_points = 640`, two demo notebooks with pre-written notes, and two fake unresolved errors (`err_seed_ph_03`, `err_seed_ph_02`) whenever no remote docs exist.
   - **Impact:** New students and their parents see fabricated mistakes, phantom notebooks, and fake streak/points history; modifying a seed notebook persists the fake data to Firestore (`lines 673-675`).
3. **STU14-GAP-03 (P1 — Duplicate Error Notebook documents after restart):**
   - **Evidence:** `record_error` indexes `err_map` by `questionId` (`lines 832, 858`), but hydration indexes `err_bucket` by `errorId` (`line 416`).
   - **Impact:** After a backend restart or on a second worker, repeat mistakes on the same question insert a new Firestore document instead of incrementing `attemptCount`.
4. **STU14-GAP-04 (P1 — Non-idempotent +10 pt award on `resolve_error`):**
   - **Evidence:** `resolve_error` (`lines 896-909`) sets `isMastered = True` and calls `add_weekly_points(student_id, 10)` even when `isMastered` was already `True`. Same pattern in `update_card_mastery` (`lines 605-606`, +5 pts).
   - **Impact:** Repeated taps or API replays inflate `weekly_points` in `daily_activity` without limit.
5. **STU14-GAP-05 (P2 — Single-document Firestore notebook storage & unbounded in-memory reads):**
   - **Evidence:** `_persist_notebook` (`lines 148-165`) embeds all `questions` (with unbounded `studentNote`) into one `smart_notebooks/{id}` document; `get_error_notebook` (`lines 872-894`) streams and slices all entries in Python.
   - **Impact:** Large notebooks hit Firestore's 1 MiB document limit (`503`); large error histories increase Firestore read costs linearly on every page request.
6. **STU14-GAP-06 (P2 — Flutter notebook color dots and swatches are invisible):**
   - **Evidence:** `Color(int.parse(hex.substring(1), radix: 16))` (`revision_hub_page.dart:402-403, 496-497`) omits the `0xFF` alpha channel (`0x00RRGGBB`).
   - **Impact:** Notebook color indicators and picker swatches render fully transparent.
7. **STU14-GAP-07 (P2 — Flutter create-notebook dialog swallows errors & pops on double-tap):**
   - **Evidence:** `_showCreateDialog` (`revision_hub_page.dart:364-450`) never renders `state.notebookMessage`; `Create` doesn't bind `isCreatingNotebook`; a second tap during an in-flight save returns `false` (`revision_controller.dart:247`), popping the dialog early.
   - **Impact:** Validation/server errors appear to do nothing; double-taps dismiss the dialog before creation finishes.
8. **STU14-GAP-08 (P2 — Missing notebook management APIs & stripped Flutter question view):**
   - **Evidence:** `marks_router.py:435-564` has no `DELETE /notebook/{id}`, no `PATCH`/`DELETE /notebook/question`; Flutter `RevisionRemoteDataSource` lacks `PATCH /notebook/{id}` and `POST /notebook/question`; `NotebookQuestionDto` (`revision_dtos.dart:125-158`) drops `options`, `shift`, `addedAt`.
   - **Impact:** Students cannot pin/rename/archive/bookmark/unbookmark/edit notes from Flutter, and cannot view MCQ options in saved notebooks.
9. **STU14-GAP-09 (P2 — Error Notebook pagination/filters missing & local-only re-attempt):**
   - **Evidence:** `revision_controller.dart:307-311` hardcodes `status: 'unresolved'` and omits `page`/`limit`/`subject`; `_ErrorCard._checkReAttempt` (`revision_hub_page.dart:635-643`) does a local string comparison, hints "option key or value" for MCQs, and never calls the practice API.
   - **Impact:** Errors beyond the first 20 are unreachable; re-attempts don't update attempt counts; `Mark Mastered` is enabled without verification.
10. **STU14-GAP-10 (P2 — Saved flashcard mastery ignored on reload & hardcoded chapters):**
    - **Evidence:** `revision_hub_page.dart:159` reads only `state.masteryByCard[cardId]` (initially empty) instead of falling back to `card.userMasteryLevel`; `revision_controller.dart:15-22` hardcodes 5 chapters for all subjects.
    - **Impact:** Mastery labels disappear on refresh; non-Physics/Chemistry subjects show irrelevant chapters.
11. **STU14-GAP-11 (P3 — Eager triple-fetch, unpreserved tab route & inaccurate web copy):**
    - **Evidence:** `RevisionController` constructor calls all three loaders (`revision_controller.dart:159-161`); `/child/revision` has no `tab` query param; `StudentRevisionAndTools.tsx:714` claims unattempted CTG questions are captured, but `cpyqb_ctg_service.py:745-757` skips them (`continue`). `/api/v1/notes*` is internal-only (`notes_router.py:13-15`, GAP-048).
    - **Impact:** Unnecessary network calls on open; cold-start/back resets to Flashcards; misleading web helper text.

### Recommendations (Not Confirmed Bugs)
- Prefer Firestore subcollections (`smart_notebooks/{notebookId}/questions/{questionId}`) with cursor-based queries (`orderBy("addedAt", descending: true).limit(20)`) over embedded maps and Python-side slicing before scaling beyond small test cohorts.
- Any deduplication or cleanup of existing `error_notebook` / `smart_notebooks` documents in shared environments requires an explicit owner-approved migration plan; do not run destructive cleanup automatically.
- Consider requiring one server-graded correct re-attempt before enabling `Mark Mastered` to reinforce active recall (product decision; currently manual resolve is allowed by the backend).
