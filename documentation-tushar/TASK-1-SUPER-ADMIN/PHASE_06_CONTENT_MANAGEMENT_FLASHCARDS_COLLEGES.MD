# PHASE 06 — Backend: Flashcards & College Cutoff Matrix

**Workstream:** Task 1 — Super Admin Portal
**Goal:** CMS for RFC revision flashcards and the JoSAA/MCC college-branch cutoff matrix — with durable persistence (fixes GAP-027 for flashcards).
**Prerequisites:** Phases 02–03.
**Estimated effort:** 1–2 days.

---

## Task 6.1 — Flashcard CMS (durable)

**Subtasks**

1. Current defect to fix first (GAP-027): `POST/DELETE /flashcards` mutates the in-memory `CURATED_FLASHCARDS` list inside the RFC service and changes vanish on restart. Move curated cards to a persisted store:
   - Add a `flashcards` array inside `Backend/data/pyq_and_colleges.json` **or** a dedicated `Backend/data/flashcards.json` — pick one; document it in `spec.md`. All access goes through `rfc_notebook_assignment_service.py`.
2. Endpoints:
   - `GET /flashcards` — list curated + syllabus cards (paginated, filter by `subject`, `chapter`, `deck`), each with mastery stats summary.
   - `POST /flashcards` → 201. Body: `{deck, subject, chapter, front_text, back_formula_html, key_takeaways[]}`; server sets `card_id` (`fc_<uuid8>`), `created_at`, `created_by`. Validate HTML allow-list (same sanitizer as Phase 05).
   - `DELETE /flashcards/{card_id}` → 204; 404 if missing or if the card is syllabus-seeded (return 409 `SEEDED_CARD` unless `force:true` with reason).
3. After every mutation: atomic JSON write + in-memory hot reload; audit `flashcard.create|delete` with before/after hashes.
4. Student-facing RFC endpoints (`/api/rfc/*`) must see new cards immediately — regression test proves it.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/rfc_notebook_assignment_service.py`, `Backend/models/marks_sathee_models.py` (card models if absent).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_content.py -k flashcards
```
**Expected output:** All pass —
- create → card appears in `GET /flashcards` and in the student RFC listing for that chapter;
- restart-simulation (drop in-memory store, re-hydrate from disk) → created card survives, deleted card stays deleted;
- delete of a seeded card without force → 409; with force + reason → 204 + audit;
- HTML with `<script>` sanitized.

---

## Task 6.2 — College cutoff matrix

**Subtasks**

1. Storage: `pyq_and_colleges.json` `colleges` array via the existing marks ecosystem service. Shape per college: `{college_id, name, type (IIT|NIT|IIIT|AIIMS|GFTI), location, branches: [{branch, category (OPEN|OBC|SC|ST|EWS|PwD), quota (AI|HS), closing_rank, year}]}`.
2. Endpoints:
   - `GET /colleges` — filters `type, q, branch`, paginated; each item includes branch count, year range.
   - `PUT /colleges/{college_id}` — body targets one branch row: `{branch, category, quota, closing_rank, year}`; upsert semantics; validate ranks (int ≥ 1, ≤ 500,000), year 2015–current+1. Unknown college → 404; unknown branch → 422 (must exist in the canonical branch list for that college — no free-text branches).
   - Response returns the updated college with full branch matrix.
3. Atomic write + hot reload; audit `college.cutoff.update` with before/after hashes.
4. Rank-predictor (`/api/ai-hub/rank-predictor`) consumes these cutoffs — add a regression test that an updated closing rank changes the prediction output for a boundary rank.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/services/marks_*.py` (whichever owns the colleges store — `cpyqb_ctg_service.py`/`marks` ecosystem), `Backend/models/`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_content.py -k colleges
```
**Expected output:** All pass —
- GET filtering by type/branch/search works and is paginated;
- PUT upserts a branch row and survives restart;
- invalid category/rank/year → 422; unknown college → 404;
- rank-predictor regression shows updated cutoff taking effect.

---

## Phase 06 test file to create

`Backend/tests/test_superadmin_content.py` — classes `TestFlashcards`, `TestColleges`.

Flip invariant coverage for GAP-027 via the flashcard restart-simulation test.

## Expected Output of Phase 06

1. Flashcard CMS that survives restarts and propagates to students instantly.
2. Editable, validated college cutoff matrix feeding the rank predictor.

## Definition of Done

- [ ] Flashcard create/delete durable across restart-simulation.
- [ ] Cutoff edits validate category/quota/rank/year and propagate to predictions.
- [ ] Both surfaces fully audited.
