# Student Module — PYQ & NCERT Bank

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student PYQ & NCERT Bank (Chapter-wise PYQs, Filters, Practice Workspace, Similar Questions & Bookmarks) |
| **Persona** | Student |
| **Module ID** | `STU-07` |
| **Priority** | **P0** |
| **Dependencies** | `STU-04` (`04_STUDENT_ACADEMIC_PROFILE.md` — local practice focus), `STU-05` (`05_STUDENT_SUBJECTS_AND_SYLLABUS.md`); links to `STU-12`/`STU-16` (Similar Questions / Hermes), `STU-14` (Smart Notebooks), `STU-18` (Premium upgrade), `STU-20` (Report issue) |
| **Current implementation status** | **Backend:** Fully implemented (`/api/cpyqb/*`, `/api/solving-modes/practice/start`, `/api/neet/ncert/*`) · **Web:** Fully implemented (`StudentPyqAndNcert.tsx` — independent filter metadata, 60s cache, pagination, NCERT tab, issue reporting, Premium lock link) · **Flutter:** **Partially implemented** (`PyqBankPage` list + MCQ/NAT workspace + similar + bookmark work, but **hardcoded 60s timing**, **page-derived chapter/year chips**, **no pagination beyond 50**, **no MHT-CET chip**, **no NCERT modules tab**, **no Report Issue**, **first-notebook-only bookmark**, **no Premium pre-check**) |
| **Source files analysed** | `Backend/routers/{marks,sathee_ai}_router.py`, `Backend/models/marks_sathee_models.py`, `Backend/services/cpyqb_ctg_service.py`, `Frontend_Website/src/pages/student/StudentPyqAndNcert.tsx`, `Frontend_Website/test/phase2-student-portal.test.mjs` (`F042`, `F048`), `Android_App/lib/features/pyq/presentation/pages/pyq_bank_page.dart`, `Android_App/lib/features/pyq/presentation/controllers/pyq_controller.dart`, `Android_App/lib/features/pyq/data/datasources/pyq_remote_data_source.dart`, `Android_App/lib/features/pyq/data/dtos/pyq_dtos.dart`, `Android_App/lib/features/pyq/data/repositories/pyq_repository_impl.dart` |

---

## B. Module Purpose

- **Why it exists:** Gives students a filterable repository of 20+ years of JEE Main, JEE Advanced, NEET-UG, and MHT-CET Previous Year Questions (official, memory-based, and practice) plus NEET NCERT line-by-line modules, with an immediate server-graded practice workspace.
- **Problem it solves:** Enables targeted chapter/year/zone revision with LaTeX rendering, automatic Error Notebook logging on wrong answers, AI isomorphic twin generation (Premium), and one-tap bookmarking into Smart Notebooks.
- **Who uses it:** Authenticated students.
- **Expected outcome:** Every filter choice (exam, subject, chapter, year, type, difficulty, revision zone) loads complete, independent filter metadata and paginated results; practice attempts record real elapsed time and grade exclusively on the server.

---

## C. Existing Application Analysis

### C.1 Backend Routes (`Backend/routers/marks_router.py`, `sathee_ai_router.py`)
- **`GET /api/cpyqb/questions`** (`marks_router.py:233-266` → `PYQQuestionListResponse`):
  - Query params: `examId`, `subjectId`, `chapterId`, `topicId`, `pyqFilter` (`all | unattempted | incorrect | correct | starred`), `years` (comma-separated), `qType` (`MCQ | NAT`), `difficulty` (`easy | medium | hard`), `revisionZone` (`high_yield | must_revise | trap_zone`), `offset` (≥0), `limit` (1–100).
  - Returns `{ status, code, message, totalCount, questions: List[PYQQuestionItem] }` — **no answer key** in list items.
- **`GET /api/cpyqb/filter-metadata`** (`marks_router.py:220-229`): independent chapter & year choices across the full bank (optionally scoped by `examId`, `subjectId`) via `resolve_acting_user`.
- **`GET /api/cpyqb/stats`** (`marks_router.py:269-276`): authenticated student's PYQ performance stats.
- **`GET /api/cpyqb/exam/{exam_id}/subject/{subject_id}/chapter/{chapter_id}/topic/{topic_id}/questions`** (`marks_router.py:179-193`): topic-scoped list with `pyqFilter`.
- **`POST /api/solving-modes/practice/start`** (`marks_router.py:303-313`, `resolve_student_actor` — student self / linked parent scope):
  - Body `PracticeAttemptRequest { questionId*, selectedOption?, numericalAnswer?, timeSpentSeconds (default 30, ≥0), mistakeTag? }` (`formula_mixup | calculation | conceptual | silly`).
  - Returns `PracticeAttemptResponse { isCorrect, correctOption, correctNumericalAnswer, marksAwarded, solutionHtml, userPointsEarned, loggedToErrorNotebook, errorId }` — awards points, updates heatmap, auto-logs mistakes to `error_notebook`.
- **`POST /api/cpyqb/questions/{question_id}/report`** (`marks_router.py:285-299`, `resolve_student_actor`):
  - Body `PyqReportRequest { reason: "wrong_answer"|"typo"|"unclear"|"duplicate"|"other", note? }` → writes `pyq_reports`; `404` if question missing.
- **`GET /api/neet/ncert/subject/{subject_id}/modules`** (`marks_router.py:703-712` → `NcertModuleListResponse`):
  - Returns `modules[]`: `moduleId`, `subjectId`, `book`, `chapterId`, `chapterName`, `ncertPages`, `totalQuestions`, `completedQuestions`, `highYieldCount`, `mustReviseCount`, `trapZoneCount`.
- **`POST /api/ai-hub/qa/generate-similar-questions`** (`sathee_ai_router.py:145-162`): **Premium** (`ai_similar_questions`); `403` on Free; `503` on provider failure (no template fallback).

### C.2 React Web Reference (`Frontend_Website/src/pages/student/StudentPyqAndNcert.tsx`)
- Loads `/api/cpyqb/filter-metadata` independently with a **60s cache** and paginates results (`F042`).
- Supports JEE Main, JEE Advanced, NEET, and MHT-CET.
- Has a dedicated **NCERT** tab (`/api/neet/ncert/...`) and **Report Issue** action (`F048`).
- Shows an amber Premium lock notice with **`View Subscription & Plans →`** link (`/student/subscription`) when similar-question generation is locked.

### C.3 Existing Flutter Implementation
- **Screen (`pyq_bank_page.dart`):** `PyqBankPage` (`/child/pyq`) toggles between `_QuestionList` (filter chips + cards) and `_PracticeWorkspace` (via `AnimatedSwitcher`, 200ms; app-bar back closes workspace).
- **Controller (`pyq_controller.dart`):** `PyqController` (`pyqControllerProvider`) holds filter strings, `questions`, `totalCount`, workspace answer state, `attemptResult`, `similarQuestions`, and `bookmarkMessage`.
  - Static filter lists: `kExamFilters` (`jee_main`, `jee_advanced`, `neet` — **no `mht_cet`**), `kSubjectFilters` (**all 4 subjects shown for every exam**), `kTypeFilters`, `kZoneFilters`.
  - `chapterOptions` & `yearOptions` (`lines 88-102`) are derived **only from the currently loaded `questions` page**.
  - `loadQuestions()` always uses default `offset = 0, limit = 50` — **no load-more/pagination state**.
  - `submitAnswer()` passes **`timeSpentSeconds: 60`** (hardcoded, line 246), then reloads the list.
  - `generateSimilar()` calls `/api/ai-hub/qa/generate-similar-questions` directly (no entitlement pre-check).
  - `bookmarkSelected()` fetches `/api/notebook` and **always bookmarks into `data.first.notebookId`** (line 310); if empty, shows `"No smart notebook available yet."`.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission / Premium | Known gaps |
|---|---|---|---|---|---|---|---|
| Filter PYQs (Exam, Subject, Type, Zone, Difficulty) | Narrow bank by metadata | Tap filter chips | Only matching questions returned; exam-appropriate subjects shown | Partially implemented | `GET /api/cpyqb/questions` | Student JWT | Static 4-subject list for all exams; no MHT-CET chip; no difficulty/`pyqFilter` UI |
| Independent Chapter & Year Filters | Full-bank chapter/year choices | Open chapter/year filter | All chapters/years for chosen exam+subject available (60s cache) | **Broken / inconsistent in Flutter** | `GET /api/cpyqb/filter-metadata` | Student JWT | Derived only from current 50-item page (`pyq_controller.dart:88-102`) |
| Pagination / Load More | Browse beyond first 50 results | Scroll / tap Load More | Fetches `offset += limit` until `questions.length == totalCount` | **Missing in Flutter** | `offset`, `limit`, `totalCount` | Student JWT | Stuck at first 50 items |
| Question List Cards | LaTeX statement, year/shift, chapter, zone & status badges | Tap question card | Opens practice workspace | Fully implemented | `PYQQuestionItem` | Student JWT | — |
| Practice Workspace (MCQ + NAT) | Solve single question with virtual NAT keypad | Select option / enter number → Submit | Server grades instantly, reveals `solutionHtml`, awards points, logs errors | Partially implemented | `POST /api/solving-modes/practice/start` | Student JWT | Hardcoded `timeSpentSeconds: 60` |
| Optional Mistake Tag | Classify why a mistake happened | Select tag after wrong answer | Improves Error Notebook categorization | Backend ready; Flutter missing | `PracticeAttemptRequest.mistakeTag` | Student JWT | Not exposed in Flutter UI |
| AI Similar Questions | Generate 3 isomorphic practice twins | Tap Generate Similar (after wrong attempt) | Returns `generatedQuestions` with answers & explanations | Partially implemented | `POST /api/ai-hub/qa/generate-similar-questions` | **Premium** (`ai_similar_questions`) | No entitlement pre-check or Upgrade CTA on `403` (GAP-03) |
| Bookmark to Smart Notebook | Save question + personal note | Tap Bookmark → pick notebook | Saves to chosen notebook (or creates one) | Partially implemented | `GET /api/notebook`, `POST /api/notebook/question`, `POST /api/notebook` | Student JWT | Always uses first notebook; no notebook picker/create prompt |
| NEET NCERT Modules | Line-by-line NCERT chapter progress & zones | Open NCERT tab | Shows `completed/total`, high-yield/must-revise/trap counts | **Backend & Web complete; Flutter missing** | `GET /api/neet/ncert/subject/{subject_id}/modules` | Student JWT | Only `ncertPages` caption shown in Flutter |
| PYQ Performance Stats | Accuracy & attempt summary | View stats header | Real attempt/correct counts | Backend & Web complete; Flutter missing | `GET /api/cpyqb/stats` | Student JWT | Not called in Flutter |
| Report Broken Question | Flag wrong answer / typo / duplicate | Tap Report → choose reason + note | Stored in `pyq_reports` for SuperAdmin review | **Backend & Web complete; Flutter missing** | `POST /api/cpyqb/questions/{id}/report` | Student JWT | Not implemented in Flutter (`STU-20`) |

---

## E. Screen-by-Screen Documentation

### E.1 `PyqBankPage` — Question List (`/child/pyq`)
1. **Screen name & purpose:** `PyqBankPage` (`_QuestionList`) — filter and browse PYQs + NCERT modules.
2. **Entry point:** `ChildShellPage` tab 2 (`PYQ`), or Dashboard Quick Practice / `StudentAcademicProfilePage` local focus.
3. **Navigation destinations:** Tap card → `_PracticeWorkspace`; NCERT module → chapter PYQ list; Premium lock → `/child/subscription`.
4. **UI layout:**
   - `AppBar`: `PYQ & NCERT Bank` with `PYQs | NCERT (NEET)` segmented tabs.
   - Horizontally scrollable filter rows: **Exam** (JEE Main, JEE Advanced, NEET-UG, MHT-CET), **Subject** (filtered by exam stream), **Chapter** (from `/filter-metadata`), **Year** (from `/filter-metadata`), **Type** (MCQ/NAT), **Difficulty**, **Revision Zone** (High-Yield, Must-Revise, Trap Zone), **Attempt Status** (`pyqFilter`).
   - Stats summary strip (total matching `totalCount`, attempted/accuracy from `/stats`).
   - Paginated question cards: year + shift, subject/chapter, `LatexRenderer` statement preview, `StatusPill` for zone & attempt state.
   - `Load More` button / infinite scroll when `questions.length < totalCount`.
5. **Buttons & actions:** Filter chips, Clear Filters, Load More, question card tap, Report Issue.
6. **Forms & validation:** Filter state only; changing Exam resets incompatible Subject/Chapter filters and reloads `/filter-metadata`.
7. **Loading state:** `SkeletonLoader` cards; filter metadata cached for 60s (`F042` parity).
8. **Empty state:** `EmptyState('No questions found', 'Try adjusting your filters.')` + Clear Filters button.
9. **Error state:** `ErrorState` + Retry for list or metadata failure.
10. **Success state:** Updated attempt badges after returning from workspace.
11. **Responsive & accessibility:** Filter chips ≥48dp with `Semantics(selected: ...)`; 2-column card grid on tablet (`≥840dp`).
12. **API calls:** `GET /api/cpyqb/filter-metadata`, `GET /api/cpyqb/questions`, `GET /api/cpyqb/stats`, `GET /api/neet/ncert/subject/{id}/modules` (NCERT tab).
13. **Permissions:** Student JWT; initial filters seeded from `practiceFocusProvider` (`STU-04`).

### E.2 `_PracticeWorkspace` (Single-Question Solver)
1. **Purpose:** Solve one PYQ with server grading and AI remediation.
2. **Layout:** Back button → question metadata (exam, year, shift, chapter, NCERT pages) → `LatexRenderer` statement → MCQ option tiles or virtual NAT keypad → Submit → Result panel (`isCorrect`, marks, points, `solutionHtml`) → actions (`Generate Similar Questions`, `Bookmark`, `Report Issue`, `Ask Hermes`).
3. **Timing:** Record `_openedAt` in `openQuestion()`; send `max(0, now.difference(_openedAt).inSeconds)` as `timeSpentSeconds`.
4. **States:**
   - **Answering:** Submit disabled until non-empty valid option/number.
   - **Submitting:** Spinner; keypad locked.
   - **Graded:** Correct (mint) or Incorrect (rose) + solution; mistake-tag chips on incorrect (`formula_mixup`, `calculation`, `conceptual`, `silly`).
   - **Similar Questions:** Loading → 3 twin cards with LaTeX + answer/explanation; `403` → `PremiumLockCard` with `View Subscription & Plans →`; `503` → honest provider-unavailable retry.
   - **Bookmark:** Notebook picker sheet (existing notebooks + `Create New Notebook`); success snackbar.
   - **Report Issue:** Reason dropdown + optional note → confirmation snackbar.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Failure behavior |
|---|---|---|---|---|---|---|
| `GET` | `/api/cpyqb/filter-metadata` | Student JWT (`resolve_acting_user`) | `examId?`, `subjectId?` | `200` map of chapters & years across full bank | `401`, `403`, `500` | Fallback to basic filters + retry banner |
| `GET` | `/api/cpyqb/questions` | Student JWT | `examId`, `subjectId`, `chapterId`, `topicId`, `pyqFilter`, `years`, `qType`, `difficulty`, `revisionZone`, `offset`, `limit` | `200 PYQQuestionListResponse` (`totalCount`, `questions[]` — no answer key) | `401`, `403`, `422` | `ErrorState` + retry; keep prior page on load-more failure |
| `GET` | `/api/cpyqb/stats` | Student JWT | — | `200` PYQ stats map | `401`, `403` | Hide stats strip |
| `POST` | `/api/solving-modes/practice/start` | Student JWT (`resolve_student_actor`) | `PracticeAttemptRequest { questionId, selectedOption?, numericalAnswer?, timeSpentSeconds, mistakeTag? }` | `200 PracticeAttemptResponse` (`isCorrect`, `correctOption`, `correctNumericalAnswer`, `marksAwarded`, `solutionHtml`, `userPointsEarned`, `loggedToErrorNotebook`, `errorId`) | `400`, `401`, `403`, `404`, `422` | Keep answer; show retryable submit error |
| `POST` | `/api/ai-hub/qa/generate-similar-questions` | Student JWT (**Premium**) | `{ questionId, subject, topic?, chapter?, difficulty, count: 3 }` | `200 GenerateSimilarQuestionsResponse` (`generatedQuestions[]` / `questions[]`) | **`403` (Free)**, `401`, `503` (provider) | `403` → Upgrade CTA; `503` → retry |
| `GET` | `/api/neet/ncert/subject/{subject_id}/modules` | Student JWT | Path `subject_id` (`physics`, `chemistry`, `biology`) | `200 NcertModuleListResponse` (`modules[]`) | `401`, `403`, `404` | NCERT tab error + retry |
| `POST` | `/api/cpyqb/questions/{question_id}/report` | Student JWT (`resolve_student_actor`) | `{ reason: "wrong_answer"\|"typo"\|"unclear"\|"duplicate"\|"other", note? }` | `200 { status: true, message, report }` | `401`, `403`, `404` | Keep dialog open with error |
| `GET` / `POST` | `/api/notebook`, `/api/notebook/question` | Student JWT | Bookmark: `{ questionId, notebookId, personalNote? }` | `200` / `201` | `401`, `403`, `404` | Offer notebook picker / create |

```mermaid
sequenceDiagram
    autonumber
    participant S as Student (PyqBankPage)
    participant C as PyqController
    participant API as FastAPI (/api/cpyqb, /api/ai-hub)
    participant FS as Firestore
    S->>C: Select Exam + Subject
    par Independent metadata + list + stats
        C->>API: GET /api/cpyqb/filter-metadata?examId&subjectId
        C->>API: GET /api/cpyqb/questions?...&offset=0&limit=20
        C->>API: GET /api/cpyqb/stats
    end
    API-->>C: Full chapter/year choices + page 1 + stats
    S->>C: Open question & submit answer (measured seconds)
    C->>API: POST /api/solving-modes/practice/start
    API->>FS: Save pyq_attempts, update heatmap & Error Notebook (if wrong)
    API-->>C: 200 isCorrect + solutionHtml + points
    alt Wrong answer & Premium student
        S->>C: Tap Generate Similar Questions
        C->>API: POST /api/ai-hub/qa/generate-similar-questions
        API-->>C: 200 generatedQuestions (or 403 if Free → Upgrade CTA)
    end
    S->>C: Bookmark → choose notebook → POST /api/notebook/question
```

---

## G. Database Documentation

| Collection | Verified fields / usage | Operation | Ownership |
|---|---|---|---|
| `pyq_attempts` | `student_id`, `question_id`, `selected_option`/`numerical_answer`, `is_correct`, `time_spent_seconds`, `created_at` | Written by `/solving-modes/practice/start`; read for `pyqFilter` badges & stats | Student self; linked parent read |
| `error_notebook` | Auto-created mistake entry (`errorId`) when `isCorrect == false` | Written by `submit_practice_attempt` | Student self |
| `daily_activity` & `hermes_gamification` | Solved counts, XP (`userPointsEarned`) | Updated on practice submit | Student self |
| `pyq_reports` | `report_id`, `student_id`, `question_id`, `reason`, `note`, `status` | Written by `/report`; reviewed by SuperAdmin (`/api/superadmin/pyq-reports`) | Student creates own; Admin resolves |
| `smart_notebooks` | `notebook_id`, `student_id`, bookmarked `questionId`s, `personalNote` | Read/written by bookmark picker | Student self |
| `hermes_usage` | `ai_similar_questions` metering | Incremented on live similar-question generation | Student self |
| Curated PYQ & NCERT seed (`Backend/data/pyq_and_colleges.json` + SuperAdmin `questions` collection) | `id`, `examId`, `subjectId`, `chapterId`, `topicId`, `year`, `shift`, `type`, `difficulty`, `revisionZone`, `ncertPages`, `statementHtml`, `options` | Served via `/api/cpyqb/*` & `/api/neet/ncert/*` | Read-only to students |

---

## H. Flutter Implementation Specification (No Code)

- **Extend `PyqRemoteDataSource` & `PyqRepository`:**
  - Add `getFilterMetadata({String? examId, String? subjectId})` (`GET /api/cpyqb/filter-metadata`) with a 60-second in-memory cache keyed by `(examId, subjectId)`.
  - Add `getStats()`, `getNcertModules(String subjectId)`, and `reportQuestion(String questionId, String reason, {String? note})`.
- **Refactor `PyqState` & `PyqController`:**
  - Add `offset`, `limit` (20 on mobile), `isLoadingMore`, `chapters`, `years`, `stats`, `activeTab` (`pyqs` | `ncert`), and `_questionOpenedAt`.
  - `setExamFilter` resets `subjectFilter` & `chapterFilter` to valid stream subjects (`PCM` for JEE/MHT-CET PCM, `PCB` for NEET/MHT-CET PCB), adds `mht_cet` to `kExamFilters`, and reloads metadata + page 1.
  - Add `loadMore()` appending `data.questions` when `questions.length < totalCount`.
  - Replace `timeSpentSeconds: 60` with real elapsed seconds.
  - Check `entitlementsProvider` before `generateSimilar()`; on Free or `403`, emit a `premiumLocked` state rendered as `PremiumLockCard` → `/child/subscription`.
  - Replace first-notebook auto-save with a notebook-picker bottom sheet + `createNotebook` fallback.
- **UI (`pyq_bank_page.dart`):** Add `PYQs | NCERT` tabs, filter bottom sheet for Chapter/Year/Difficulty/Status on narrow screens, mistake-tag chips, Report Issue dialog, and Light Lavender Luxury styling.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add `getFilterMetadata` (60s cache), `getStats`, `getNcertModules`, `reportQuestion` to data source & repository | All CPYQB/NCERT endpoints typed in Dart | `STU-01` |
| 2 | Fix `kExamFilters` (+ `mht_cet`) & make Subject chips stream-aware (PCM vs PCB) | NEET never shows Mathematics; JEE never shows Biology | Step 1 |
| 3 | Wire `chapterOptions` & `yearOptions` to `/filter-metadata` instead of current page items | All chapters & years selectable across the full bank | Step 1 |
| 4 | Add `offset`/`limit`/`isLoadingMore` pagination + `Load More` to `PyqController` & list | Students can browse beyond 50 results up to `totalCount` | Step 1 |
| 5 | Seed initial exam/subject filters from `practiceFocusProvider` (`STU-04`) | Dashboard/Academic Profile shortcuts open pre-filtered PYQs | `STU-04` |
| 6 | Measure real per-question elapsed time in `_PracticeWorkspace` | `timeSpentSeconds` reflects actual solving time (no `60` constant) | Step 1 |
| 7 | Add mistake-tag chips + Report Issue dialog | Wrong answers optionally tagged; broken questions reported to `pyq_reports` | Step 1 |
| 8 | Gate Similar Questions on `entitlementsProvider` + show Upgrade CTA on Free/`403`/`503` | Free users see lock & link to `/child/subscription`; zero blind `403` loops | `STU-18` |
| 9 | Add Notebook Picker sheet + Create Notebook fallback for bookmarks | Students choose target notebook instead of silent first-notebook save | `STU-14` |
| 10 | Add `PYQs \| NCERT` tab with NCERT module progress cards → chapter practice | NEET line-by-line modules browsable on mobile | Step 1 |
| 11 | Apply Light Lavender Luxury theme, tablet 2-column layout & semantics | Visual parity with `StudentPyqAndNcert.tsx`; zero overflow | Phase 5 theme |
| 12 | Execute unit, widget, RBAC, Premium-gate & pagination tests (§J) | All §J criteria pass | Steps 1–11 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Select NEET exam filter | Positive | Subject chips show Physics, Chemistry, Biology only; `examId=neet` sent |
| Select MHT-CET exam filter | Positive | `mht_cet` chip present and queries backend successfully |
| Open Chapter filter on JEE Main + Physics | Full-bank metadata | Chapters not present in the first 20 questions still appear (sourced from `/filter-metadata`) |
| Bank has 135 matching questions | Pagination | Initial load 20; tapping Load More appends 20 at a time until 135 loaded; no duplicates |
| Solve MCQ & NAT questions taking 15s and 95s | Timing / positive | `timeSpentSeconds` sent as ~15 and ~95 respectively (not `60`) |
| Wrong answer submitted | Error logging | Response `loggedToErrorNotebook == true`; mistake-tag chips shown; list badge updates to incorrect |
| Free student taps Generate Similar Questions | Premium gate | Upgrade card + `View Subscription & Plans →` shown; zero repeated blind `403` calls |
| Premium student generates Similar Questions | Positive | 3 LaTeX twin questions render with answers & explanations |
| Provider returns `503` on Similar Questions | API failure | Honest "AI service temporarily unavailable" + retry (no template content) |
| Bookmark question → choose 2nd notebook | Positive | Saved to chosen `notebookId`; with 0 notebooks, prompts to create one |
| Report question (`reason: "typo"`, note) | Positive | `201`/`200` stored in `pyq_reports`; confirmation snackbar shown |
| NCERT tab (NEET Physics) | Positive | Modules list shows `completedQuestions / totalQuestions` & zone counts |
| Student A passes another student's ID where accepted | RBAC | Rejected with `403`; practice actor always from verified student JWT |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | Filters collapse cleanly; 2-column cards on tablet; LaTeX never overflows horizontally |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU07-GAP-01 (P2 — hardcoded practice timing):** `pyq_controller.dart:246` passes `timeSpentSeconds: 60` (and `pyq_remote_data_source.dart:49` defaults to `60`), fabricating attempt duration.
2. **STU07-GAP-02 (P1 — incomplete filter metadata & pagination):**
   - `PyqState.chapterOptions` & `yearOptions` (`pyq_controller.dart:88-102`) derive choices only from the loaded 50-item page instead of `GET /api/cpyqb/filter-metadata` (web `F042` contract).
   - `loadQuestions()` never advances `offset`, trapping students on the first 50 results even when `totalCount` is larger.
3. **STU07-GAP-03 (P2 — static subject list & missing MHT-CET):** `kExamFilters` omits `mht_cet`; `kSubjectFilters` shows all 4 subjects for every exam (`pyq_controller.dart:9-19`).
4. **STU07-GAP-04 (P1 — missing NCERT tab, stats & issue reporting in Flutter):** `/api/neet/ncert/*`, `/api/cpyqb/stats`, and `/api/cpyqb/questions/{id}/report` have no Dart methods or UI (`F048` parity gap).
5. **STU07-GAP-05 (P2 — notebook bookmark UX & Premium pre-check):** `bookmarkSelected()` silently saves to `data.first.notebookId` (`pyq_controller.dart:310`); `generateSimilar()` has no entitlement pre-check or Upgrade CTA (GAP-03).
6. **STU07-GAP-06 (P2):** Local Practice Focus from `STU-04` is not yet consumed by `PyqController`.

### Recommendations (Not Confirmed Bugs)
- Use `limit = 20` on mobile (vs 50) with cached filter metadata to keep initial payload and LaTeX rendering fast on low-end devices.
- Debounce filter changes (or apply immediately on chip tap as today) while cancelling any in-flight list request so rapid chip taps cannot render out-of-order responses.
