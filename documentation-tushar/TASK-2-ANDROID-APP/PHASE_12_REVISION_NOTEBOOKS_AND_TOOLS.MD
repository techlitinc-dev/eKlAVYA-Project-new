# PHASE 12 — Revision, Notebooks & Tools

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The revision & tools surface: RFC flashcards with 3D flip, Smart Notebooks + Automated Error Notebook, and the AI tools (rank predictor, college cutoffs, OMR grader) — parity with `StudentRevisionAndTools.tsx`.
**Prerequisites:** Phase 10 (bookmark action source).
**Estimated effort:** 3–4 days.

---

## Task 12.1 — Contract

**Subtasks**

| App surface | Route | API (see `endpoints.md` §7–9, §13) | Web equivalent |
|---|---|---|---|
| Flashcards | `/child/revision` (decks tab) | `GET /api/rfc/decks`, `GET /api/rfc/cards`, mastery endpoints (marks router §7) | flashcard section |
| Smart Notebooks | `/child/revision` (notebooks tab) | `GET/POST /api/notebook`, `POST /api/notebook/question`, notebook content (§8) | notebook section |
| Error Notebook | `/child/revision` (errors tab) | `GET /api/notebook/errors`, re-attempt, resolve (§8) | error notebook |
| Rank predictor | `/child/tools` | `POST /api/ai-hub/rank-predictor` | tools section |
| College cutoffs | `/child/tools` | `GET /api/ai-hub/college-cutoffs` | tools section |
| OMR grader | `/child/tools` | `POST /api/ai-hub/omr/grade` (multipart) | OMR tool |

---

## Task 12.2 — Flashcards (`features/revision`)

**Subtasks**

1. Decks tab: deck cards (subject/chapter, card count, mastery ring) → card runner.
2. `flashcard_runner.dart` — 3D flip cards (`Transform` + `Matrix4` rotation with perspective, back-face hidden): front = question text; back = formula (`LatexRenderer` on `backFormulaHtml`) + key takeaways list; swipe/fling to next; "Know it" / "Still learning" buttons posting mastery (durable per GAP-008 contract); spaced-repetition order (mastered last).
3. Mastery state chips on deck cards update from API after a session.

**Test:** widget tests — flip animation reaches 180°; mastery buttons call API with card id; deck ordering respects mastery.
**Expected output:** Green.

---

## Task 12.3 — Smart Notebooks

**Subtasks**

1. Notebooks tab: list + "New notebook" sheet (title + color tag from the web's palette).
2. Notebook detail: bookmarked questions (from Phase-10 bookmark sheet: existing notebooks checkboxes + optional student note → `POST /api/notebook/question`), each row: question preview, note text, "Practice this" → Phase-10 workspace, remove-from-notebook.
3. Freeform rich notes: **internal-only** per project scope (GAP-048) — do not add a client surface; if the user expects it, show an honest info state.

**Test:** widget/controller tests — create notebook; bookmark flow from PYQ adds to selected notebooks with note; remove updates list.
**Expected output:** Green.

---

## Task 12.4 — Error Notebook

**Subtasks**

1. Errors tab: list of error entries (question, topic, error count, last wrong at), chips for source (practice/diagnostic/custom), actions: "Re-attempt" (→ workspace with that question), "Resolve" (→ confirm → API resolve → item leaves list).
2. Empty state encourages practice ("Wrong answers collect here automatically").

**Test:** widget tests — re-attempt launches workspace with question; resolve calls API and removes.
**Expected output:** Green.

---

## Task 12.5 — Tools: rank predictor, cutoffs, OMR

**Subtasks**

1. `rank_predictor_page.dart` — inputs: exam, category (OPEN/OBC/SC/ST/EWS/PwD), expected score or percentile → `POST /api/ai-hub/rank-predictor` → result card: predicted rank range + confessed-confidence badge (honest about AI estimation); "Explore colleges at this rank" → cutoffs filtered.
2. `college_cutoff_page.dart` — filters (college type chips: IIT/NIT/IIIT/AIIMS/GFTI, branch dropdown, category, quota AI/HS, year) → cutoff table (college, branch, closing rank), search; data labeled with its year (GAP-044 honesty).
3. `omr_grader_page.dart` — image_picker (camera, good-light hint overlay), upload → `POST /api/ai-hub/omr/grade` → result: detected answers table with confidence, score vs answer key input (or detected key), "Save to Error Notebook" for wrong ones.
4. Tools hub entries with the web's icons/labels.

**Test:** widget tests — predictor form validation + result render; cutoff filters apply; OMR upload → result table; error states per API failure.
**Expected output:** Green.

---

## Phase 12 test files

`test/features/revision/**`, `test/features/tools/**`.

## Expected Output of Phase 12

1. Flashcards with flip + durable mastery, notebooks with bookmark intake, error notebook loop.
2. All three AI tools wired with honest result labeling.

## Definition of Done

- [ ] Bookmark-to-notebook path completes from PYQ practice.
- [ ] Mastery/re-attempt/resolve actions durable via API.
- [ ] No internal-only surfaces exposed (GAP-048).
- [ ] Parity rows implemented.
