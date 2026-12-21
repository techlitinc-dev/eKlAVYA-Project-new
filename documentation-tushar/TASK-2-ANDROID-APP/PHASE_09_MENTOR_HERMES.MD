# PHASE 09 — Mentor (Hermes) & AI Hub

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The Socratic AI mentor and the AI Hub: multilingual chat, micro-topic Concept Wall, SSE streaming doubt solver, Snap & Solve OCR — with the website's full option set and honest failure states (GAP-017/018 patterns).
**Prerequisites:** Phase 06 (dashboard Concept Wall entry).
**Estimated effort:** 4–5 days.

---

## Task 9.1 — Contract

**Subtasks**

| App page | Route | API (see `endpoints.md` §4–5, §13) | Web equivalent |
|---|---|---|---|
| Mentor chat | `/child/mentor` | `POST /api/hermes/chat`, `GET /api/hermes/sessions`, `GET /api/hermes/sessions/{id}/messages`, micro-topic endpoints, `POST /api/hermes/quiz/attempt`, daily summary | `StudentMentor.tsx` |
| AI Hub | `/child/ai-hub` | `POST /api/ai-hub/vision/ocr`, `POST /api/ai-hub/chat/stream` (SSE), similar questions, rank predictor, cutoffs | mentor page AI-hub section |

Chat message roles: `user`, `mentor`, `system` (Concept Wall events). Turn-cap surfacing: when the API reports cap exhaustion, show remaining-turns chip and upgrade hint (never block silently — free=5/day, premium=50/day from system config).

---

## Task 9.2 — `features/mentor` chat core

**Subtasks**

1. `data/datasources/hermes_remote_data_source.dart` — send turn (`/api/hermes/chat` with `language`, `micro_topic_id?`, `session_id?`), list sessions, fetch session messages, quiz attempt, daily summary. DTOs per contract.
2. `domain/models/` — `ChatMessage {id, role, text, createdAt, metadata}`, `MentorSession {sessionId, title, createdAt, language}`, `MicroTopic {id, title, subject, chapter, state (untouched|learning|mastered|locked)}`.
3. `presentation/controllers/mentor_chat_controller.dart`:
   - `loadSessions()` → session list; `openSession(id)` hydrates messages (fixes "local-only messages" gap F031 — restore persisted history);
   - `send(text)` — optimistic append user bubble, call API, append mentor reply; on provider failure **show an explicit error bubble** "Mentor unavailable — try again" (GAP-017: never synthesize a plausible answer client-side);
   - turn-cap state from response headers/payload → `turnsRemaining`.
4. Language selector sheet: 11 languages (same list as web: en, hi, mr, ta, te, bn, kn, ml, gu, pa, ur) with native labels; persisted per session.

**Test:** controller tests — send success/failure (error bubble, no fake content), session restore, language switch, cap decrement.
**Expected output:** Green.

---

## Task 9.3 — Chat UI page

**Subtasks**

1. `hermes_mentor_page.dart` — chat scaffold: message list (user right/lavender gradient bubble; mentor left/white glass bubble; `LatexRenderer` inside bubbles), typing indicator (three-dot bounce), date dividers, auto-scroll to latest, input row with language chip + send button (disabled while sending).
2. **Micro-topic panel** (top collapsible): chips per topic with state colors (untouched = glass, learning = amber, mastered = emerald, locked = violet with lock icon); tap a locked topic → Concept Wall explainer sheet (why locked, how to unlock: complete prerequisite topic / request unlock via parent-SuperAdmin action).
3. **Mastery quiz sheet** — web parity: attempt quiz per topic; submit `score_pct` from the graded client-side quiz (the quiz itself must ask real generated questions from the API; self-report slider is NOT acceptable — GAP-016 honesty improvement mirrored).
4. Turn-cap chip in app bar with remaining count; opens premium info when exhausted (→ Phase 13).
5. Daily summary card when `GET /api/hermes/today` provides one.

**Test:** widget tests — bubble alignment per role; LaTeX bubble renders; locked-topic sheet; quiz sheet submit; cap chip states.
**Expected output:** Green.

---

## Task 9.4 — SSE streaming doubt solver

**Subtasks**

1. `core/network/sse_client.dart` — POST-initiated SSE over Dio `ResponseType.stream`: parse `data: {...}\n\n` lines, buffer partial lines, yield `SseEvent {stage, delta}`; terminate on `[DONE]`; map stream errors to `AppError`.
2. `features/ai_hub/data/datasources/ai_hub_remote_data_source.dart` — `streamDoubtSolver(ChatStreamRequest)` using the client; expose as `Stream<SseEvent>` to the controller.
3. `doubt_solver_controller.dart` — stage-aware state (`analyzing → reasoning → solution`): append deltas to a buffer per stage, render stage label chips, allow cancel (close stream), surface provider failure as an inline error state (GAP-018 honesty: even though the backend may buffer-then-replay, the client must show real stages and real failures).
4. UI: `doubt_solver_sheet.dart` — triggered from mentor input attachment icon and from PYQ solution pages (Phase 10): input (question text or OCR result) → streaming stages with animated progress → final answer with `LatexRenderer` → actions: "Ask follow-up in chat" (hands context to mentor), "Similar questions".

**Test:** `sse_client_test.dart` — chunked stream across partial `data:` frames; `[DONE]` termination; error mid-stream. Controller tests — stage transitions, cancel disposal.
**Expected output:** Green.

---

## Task 9.5 — Snap & Solve OCR

**Subtasks**

1. `snap_and_solve_sheet.dart` — `image_picker` (camera/gallery), compress to ≤ 2 MB JPEG, `POST /api/ai-hub/vision/ocr` (multipart) with loading shimmer; result screen: detected subject pill + OCR text in an **editable** field (GAP-037 parity) → "Solve" → hands text to the doubt solver (Task 9.4); "Looks wrong? Retake" loop.
2. Permission handling: camera denied → honest state with open-settings link.

**Test:** widget tests with mocked picker/data source — pick → OCR → edit → solve hand-off; permission-denied state.
**Expected output:** Green.

---

## Task 9.6 — Honest-AI invariants (app side)

**Subtasks**

1. Never render mock/fallback content as tutor truth: when API payload carries `mock: true` or provider-status metadata, badge the bubble "AI fallback" (transparency for GAP-049).
2. Errors never auto-retry silently more than once; every failure surface offers retry.

**Test:** widget tests — fallback badge renders on flagged payloads.
**Expected output:** Green.

---

## Phase 09 test files

`test/core/network/sse_client_test.dart`, `test/features/mentor/**`, `test/features/ai_hub/**`.

## Expected Output of Phase 09

1. Full mentor chat with persisted sessions, 11 languages, micro-topic/Concept Wall surfaces, mastery quiz.
2. Streaming doubt solver + OCR pipeline with honest stage/failure states.

## Definition of Done

- [ ] No client-fabricated mentor answers (error bubble instead).
- [ ] SSE parses fragmented frames; cancel-safe.
- [ ] Session history restores from the server (F031).
- [ ] Parity rows implemented.
