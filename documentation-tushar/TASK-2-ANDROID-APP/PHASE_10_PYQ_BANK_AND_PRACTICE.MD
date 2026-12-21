# PHASE 10 — PYQ Bank & Practice Mode

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The chapter-wise PYQ bank with hierarchical filters and the MCQ/NAT practice workspace (immediate checking, solutions, bookmarks, issue reports) — parity with `StudentPyqAndNcert.tsx` including NEET NCERT modules.
**Prerequisites:** Phase 06 (student shell).
**Estimated effort:** 3–4 days.

---

## Task 10.1 — Contract

**Subtasks**

| App page | Route | API (see `endpoints.md` §5–6, §11) | Web equivalent |
|---|---|---|---|
| PYQ bank browser | `/child/pyq` | `GET /api/cpyqb/filter-metadata`, `GET /api/cpyqb/chapter-questions` | `StudentPyqAndNcert.tsx` |
| Practice workspace | `/child/pyq/practice` (in-page) | `POST /api/solving-modes/practice/start` | practice mode |
| NEET NCERT modules | tab in `/child/pyq` | `GET /api/neet/ncert/modules` (marks router §11) | NCERT tab |
| Bookmarks → notebooks | bookmark action | `POST /api/notebook/question` (Phase 12 surface) | bookmark sheet |
| Report issue | question overflow | `POST /api/superadmin/pyq-reports` route used by web | report dialog |

Filters (web parity): exam (JEE Main/JEE Adv/NEET/MHT CET) → subject → chapter → topic; years multi-select chips; type chips (MCQ/NAT); attempt-state chips (All/Unattempted/Incorrect/Starred); server pagination (limit/offset) + 60 s client cache.

---

## Task 10.2 — `features/pyq` data + domain

**Subtasks**

1. `data/datasources/pyq_remote_data_source.dart` — filter metadata, paged questions, practice attempt submit. DTOs per contract: `PyqQuestion {id, exam, year, shift, type, statementHtml, options[], userAttemptStatus, hasVideoSolution}`.
2. Client cache: in-memory `AsyncValue` cache keyed by filter hash with 60 s TTL (web parity), invalidated after a practice attempt.
3. `practice_controller.dart` — question queue, per-question timer, submit attempt → result `{isCorrect, correctOption?, marksAwarded, solutionHtml}` → reveal solution; wrong answers log to Error Notebook server-side (display "Saved to Error Notebook" pill when the API reports it).

**Test:** controller tests — paged fetch with filters; cache hit within TTL / refetch after; attempt submit → solution reveal; error notebook pill on wrong answer.
**Expected output:** Green.

---

## Task 10.3 — Bank browser page

**Subtasks**

1. `pyq_bank_page.dart` — exam selector row (segmented glass chips), subject tabs, chapter list (question counts), topic filter chips; **filter bottom sheet**: years chips, type chips, attempt-state chips, "Reset".
2. Question list: cards with year/shift/type pills + statement preview (`LatexRenderer`), attempt-status icon (✓ emerald / ✗ rose / ○ neutral), tap → practice workspace.
3. Pagination: infinite scroll triggering offset fetches; total count label; skeleton rows while loading.

**Test:** widget tests — filter chips apply to queries; infinite scroll fires next page; status icons per attempt state.
**Expected output:** Green.

---

## Task 10.4 — Practice workspace (MCQ + NAT)

**Subtasks**

1. In-page workspace (`practice_workspace.dart`): question card with full `LatexRenderer` statement; MCQ option tiles (A–D, LaTeX options, select → "Check Answer" CTA enabled); NAT numeric keypad with input field (decimal + negative support).
2. Check → API result: correct → emerald banner "+4" (or exam marks) + solution reveal; incorrect → rose banner "−1" + solution reveal (web parity). Solution panel: step-by-step HTML/LaTeX, "Explain with AI" (→ Phase 09 doubt solver with question context), "Similar questions" (→ API similar-question with the **full statement** — note GAP-019: the app sends statement text per current client contract; if the backend substitutes IDs server-side, surface the "AI fallback" badge), "Bookmark" (→ notebook sheet), "Report issue" (dialog: issue type chips + note → submit → success toast).
3. Navigation: Previous/Next, per-question timer chip, exit confirm (progress is server-side via attempts, so exit is safe).
4. NAT input validation: numeric only, range hint from exam.

**Test:** widget tests — MCQ correct/incorrect flows reveal proper banners and solution; NAT keypad entry + submit; report dialog submit; bookmark sheet opens (full save lands in Phase 12).
**Expected output:** Green.

---

## Task 10.5 — NEET NCERT modules tab

**Subtasks**

1. Tab in the bank page (visible when exam == NEET): module list (book, chapter, NCERT pages, question counts, completion progress bar) → module question list (same workspace).
2. "High-yield" badges where the dataset marks them (web parity styling: emerald pill).

**Test:** widget tests — tab visibility per exam; module progress bar math.
**Expected output:** Green.

---

## Phase 10 test files

`test/features/pyq/**` (datasource, controller, bank page, workspace, ncert tab).

## Expected Output of Phase 10

1. Filter-complete PYQ browser with server pagination and cache.
2. MCQ/NAT practice with immediate grading, solution reveal, AI hand-offs, bookmark and report actions.
3. NEET NCERT module browsing.

## Definition of Done

- [ ] All web filters present and functionally identical.
- [ ] Practice grading banners match exam marking scheme.
- [ ] No client-side answer fabrication; every result from the API.
- [ ] Parity rows implemented.
