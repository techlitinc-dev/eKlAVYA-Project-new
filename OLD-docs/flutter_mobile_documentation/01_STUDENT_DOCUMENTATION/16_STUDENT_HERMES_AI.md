# Student Module — Hermes AI Mentor (Socratic Chat, Micro-Topic State Tree & Mastery Gate Quizzes)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Hermes AI Mentor (1-to-1 Socratic Chat, Syllabus Micro-State Tree, Concept Wall & Server-Graded Mastery Quizzes) |
| **Persona** | Student (chat & quizzes are Student-only); linked Parent (read-only topics, progress & sessions; Parent insights covered in Phase 3) |
| **Module ID** | `STU-16` |
| **Priority** | **P0** (mastery quizzes sample random questions from the entire dataset due to SHA1 `micro_topic_id` mismatch `STU16-GAP-03`; Flutter quiz cannot be retaken to reach 2 consecutive passes `STU16-GAP-01`; Free daily cap shown as 50 instead of 5 `STU16-GAP-02`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-04` (exam scope `exam_selections`), `STU-05` (`05_STUDENT_SUBJECTS_AND_SYLLABUS.md` — seeded `micro_topics`), `STU-07` (PYQ dataset source for quizzes), `STU-12` / `STU-13` (AI Hub / Snap & Solve handoff), `STU-18` (Premium entitlements — 50 chat turns/day, daily summary, score prediction), Parent daily/weekly reports (`PAR-08`) |
| **Current implementation status** | **Backend:** Chat, sessions, memory rollup, micro-topic state machine & server-graded quizzes implemented, but **quiz sampling never matches hashed `mt_*` IDs and falls back to the global question pool** (`STU16-GAP-03`), **`micro_topic_id` is ignored in the chat prompt** (`STU16-GAP-07`), **chat cap check is non-atomic** (`STU16-GAP-07`), **Concept Wall is only checked on submit, not issue** (`STU16-GAP-04`), and **RAG/vector search is intentionally not used** · **Web:** `StudentMentor.tsx` (shows `mock` badge & Concept Wall jump CTA; also lacks retake button after grading) · **Flutter:** **Partially implemented** (`HermesMentorPage` with drawer, chat, duplicate SSE tab & quiz, but **no retake-quiz button** (`STU16-GAP-01`), **hardcoded `dailyCap = 50`** (`STU16-GAP-02`), **11 languages offered vs. 4 supported** (`STU16-GAP-05`), **dead `quizResult` block & dropped transition details** (`STU16-GAP-04`), **stripped HTML instead of LaTeX in quizzes**, **no NAT input**, **no session history/end wiring** (`STU16-GAP-06`), and **no-op drawer Retry** (`STU16-GAP-10`)) |
| **Source files analysed** | `Backend/routers/hermes_router.py`, `Backend/models/hermes_models.py`, `Backend/services/{hermes_agent_service,mastery_quiz_service,micro_topic_service,feature_gating_service}.py`, `Frontend_Website/src/pages/student/StudentMentor.tsx`, `Android_App/lib/features/mentor/{data/datasources/mentor_remote_data_source.dart,data/dtos/mentor_dtos.dart,data/repositories/mentor_repository_impl.dart,presentation/controllers/mentor_controller.dart,presentation/providers/mentor_providers.dart,presentation/pages/hermes_mentor_page.dart}`, `Android_App/lib/core/network/sse_client.dart` |

---

## B. Module Purpose

- **Why it exists:** Provides a persistent, exam-scope-locked **Socratic AI mentor** ("hints, formulas, and guiding questions — never final answers to numericals" except CBSE board-style requests), paired with a deterministic **micro-topic mastery tree** and **Concept Wall** remediation gate.
- **Problem it solves:**
  - Keeps AI tutoring inside the student's selected exam syllabus (JEE Main, JEE Advanced, NEET).
  - Prevents answer-copying via the SOUL prompt.
  - Verifies conceptual mastery through **server-graded** quizzes (`≥70%` on **2 consecutive attempts** → `MASTERED`), and locks non-revision quizzes (**Concept Wall**, `409 Conflict`) after **3 consecutive failures** until the locked topic is revised and passed.
- **Explicit non-RAG architecture (verified in source):** `hermes_agent_service.py:19-21` and `micro_topic_service.py:15-16` state that **RAG, embeddings, and vector search are intentionally decoupled**. Hermes answers from Gemini's parametric knowledge bounded by the student's chapter scope, Concept Wall, last 10 messages, and a rolling memory summary.
- **Plan limits (`feature_gating_service.py:39-47`):**
  - **Free:** `5` chat turns/day; no daily AI summary, score prediction, or weekly report.
  - **Premium (student's own active plan OR linked parent's active plan):** `50` chat turns/day (per `subscription_plans.json` / `plan_overrides`), plus gated summaries/predictions.
- **Expected outcome:** Students chat with honest turn counters, resume past sessions across devices, take quizzes that genuinely test the selected micro-topic with LaTeX/NAT support, and can retake quizzes until mastery without leaving the screen.

---

## C. Existing Application Analysis

### C.1 Backend Router & Ownership (`Backend/routers/hermes_router.py`)
- **Prefix:** `/api/hermes`. Auth: `get_current_user` (`middleware.auth_middleware`).
- **`resolve_child_access(user_id, child_id_param)` (`lines 115-145`):**
  - If `user_id` exists in `children` → `(user_id, "student")` (ignores `child_id` param — students cannot impersonate others).
  - Else if `user_id` exists in `parents`:
    - Uses `child_id` param, or defaults to the **first** child where `parent_id == user_id` (`lines 131-133`).
    - Verifies `children/{child_id}.parent_id == user_id` else `403`.
  - Else → `401 "Unknown user"` (no demo fallback).
- **Role enforcement per endpoint:**
  - **Student-only (`403` for parents):** `POST /chat` (`lines 168-172`), `GET /today`, `GET /gamification`, `GET /score-prediction`.
  - **Parent-only (`403` for students):** `GET /parent/overview`, `GET /parent/weekly`.
  - **Shared (student self or owning parent):** `GET /sessions`, `GET /sessions/{id}/messages`, `POST /sessions/{id}/end` (**note:** lacks student-only check — `STU16-GAP-07`), `POST /quiz/issue`, `POST /quiz/submit`, `GET /topics`, `GET /progress`, `GET /entitlements`, `POST /summary/generate/{child_id}` (Premium), `GET /summary/{child_id}` (Premium).
  - **Deprecated:** `POST /quiz/attempt` → always **`410 Gone`** (GAP-016; client-computed scores rejected).

### C.2 Hermes Chat & Memory (`hermes_agent_service.py`)
- **Request flow (`chat`, `lines 319-416`):**
  1. UTC date `day = now.strftime("%Y-%m-%d")`; `_check_daily_cap(usage_ref, gating.chat_cap(child_id))` → **`429`** if `chat_turns >= cap`.
  2. Creates `hermes_sessions/{hs_<hex16>}` if `session_id` omitted; otherwise verifies `session.child_id == child_id` (else `404`).
  3. Resolves language: `language_override` if in `SUPPORTED_LANGUAGES` (`en`, `hi`, `mr`, `hinglish`), else **`parents/{parent_id}/preferences/settings.language`** (`lines 136-155`), else `en`.
  4. Loads exam scope (`exam_selections/{child_id}`, defaults to `["JEE_MAIN"]`), chapter scope summary, locked Concept Wall topic name, rolling memory (`hermes_memory/{child_id}`), and last 10 messages of the session.
  5. Calls `get_gemini_client().generate_content_async(temperature=0.7, max_output_tokens=600)`; on failure raises `AIProviderUnavailableError` → **`503`** (no fabricated fallback). If `HERMES_MOCK=true`, returns a labeled `[MOCK Hermes] ...` string with `mock: true`.
  6. Atomically batches two `hermes_messages` docs (`{id}_u` student, `{id}` hermes), updates `message_count += 2`, and increments `hermes_usage/{child_id}_{day}.chat_turns`.
  7. Every `MEMORY_ROLLUP_TURNS` (default 10) messages, and on `end_session`, calls `rollup_memory` (synchronous Gemini call compressing the last 30 messages into `hermes_memory/{child_id}` `{rolling_summary, struggling_with}`).
  8. Awards `chat_turn` XP via `HermesGamificationService` (best-effort).
- **Confirmed gaps:**
  - **`micro_topic_id` never enters the prompt (`STU16-GAP-07`):** `build_chat_prompt` (`lines 83-123`) receives no `micro_topic_id`; the selected node is only written to the student message doc (`line 377`). Selecting a node in the drawer does **not** focus the AI's answer on that micro-topic.
  - **Non-atomic daily cap (`STU16-GAP-07`):** `_check_daily_cap` reads before the Gemini call; `Increment(1)` happens after. Concurrent requests can exceed the cap. The `429` message hardcodes *"50 turns a day"* (`line 238`).
  - **Parent-coupled language & UTC day (`STU16-GAP-07/10`):** Student chat defaults to the *parent's* language setting; `today_ist()` (`hermes_router.py:148-150`) uses server-local/UTC date, not Asia/Kolkata.

### C.3 Micro-Topic State Machine (`micro_topic_service.py`)
- **Seeding (`seed_micro_topics`):** Reads `Backend/data/syllabus/*.json`, merges identical `(subject, subtopic)` across exams, assigns **`micro_topic_id = "mt_" + sha1(f"{subject}|{name}")[:12]`** (`line 130`) into `micro_topics/{micro_topic_id}`; records `hermes_meta/micro_topics_seed`.
- **States (`compute_transition`, `lines 64-103`):**
  - `passed = score_pct >= MASTERY_THRESHOLD` (env `HERMES_MASTERY_THRESHOLD`, default **`70`**).
  - Pass → `consecutive_passes += 1`, `consecutive_failures = 0`; `UNTOUCHED → LEARNING`; `consecutive_passes >= 2` → `MASTERED` (event `mastered`).
  - Fail → `consecutive_failures += 1`, `consecutive_passes = 0`; non-mastered → `LEARNING`; `consecutive_failures >= 3` → `wall_locked = True` (event `concept_wall_locked`). A `MASTERED` topic keeps `MASTERED` state even if wall-locked.
  - **Concept Wall gate (`record_quiz_attempt`, `lines 288-308`):** If any topic has `wall_locked == True`, attempts on any *other* `micro_topic_id` raise **`409 Conflict`** (*"Concept Wall is active for '{locked_name}'…"*). Passing the locked topic in `revision_mode` clears the wall (`concept_wall_cleared`).
  - State stored at `micro_states/{child_id}/topics/{micro_topic_id}`; history appended to `quiz_attempts`; `hermes_usage.quiz_attempts` incremented; XP awarded.

### C.4 Server-Graded Mastery Quizzes (`mastery_quiz_service.py`)
- **`issue_quiz` (`lines 78-105`):** Clamps `count` to `3..10` (default 5), samples questions, stores `mastery_quiz_attempts/{mq_<hex12>}` with `question_ids`, `expires_at = now + 30 min`, `graded: false` (no answers stored in the ledger), returns public questions (`questionId`, `statementHtml`, `subject`, `chapter`, `topic`, `type`, `options`, `marks`).
- **Confirmed P0/P1 sampling defect (`STU16-GAP-03`):** `_sample_questions` (`lines 43-62`) checks whether `micro_topic_id` (`"mt_<sha1hex>"`) is a **substring** of `f"{q['topic']} {q['chapter']} {q['subject']} {q['id']}".lower()`. A SHA1 hash never appears in those fields, so `selected` is empty; `subject_hint = topic_key.split("_")[0]` is `"mt"`, which also matches no subject; therefore **`selected = pool` — 5 completely random questions from the entire JEE/NEET dataset**, regardless of topic or subject! Passing twice marks the selected micro-topic `MASTERED`.
- **No Concept Wall pre-check on `issue_quiz` (`STU16-GAP-04`):** Locked students can start and answer a quiz on a blocked topic, only hitting `409` on `submit_quiz`.
- **`submit_quiz` (`lines 108-174`):** Verifies `attempt.child_id == child_id` (`403`), returns cached `result` if already `graded` (idempotent replay), rejects expired attempts (`410`), grades via `evaluate_question_attempt`, calls `record_quiz_attempt`, and stores `result`.
  - **Race condition (`STU16-GAP-04`):** The `graded` check-and-set is not transactional — two concurrent submits of the same `attempt_id` can both apply state transitions and XP.

### C.5 Existing Flutter Implementation (`Android_App/lib/features/mentor/`)
- **Screen (`hermes_mentor_page.dart`, `/child/mentor`):**
  - `AppBar` `Hermes AI Mentor` + language `DropdownButton` (`kMentorLanguages` — **11 languages**, `mentor_controller.dart:11-23`).
  - `Drawer` `_TopicDrawer`: groups flat `/api/hermes/topics` list by subject; shows `N syllabus nodes • X% complete`; status pills `UNTOUCHED` / `LEARNING` / `MASTERED` / `WALL`.
  - `SegmentedButton`: `Socratic Chat` (0) | `Doubt Solver` (1) | `Mastery Quiz` (2).
- **Confirmed Flutter defects:**
  1. **No retake button after grading (`STU16-GAP-01`):** `_QuizTab` (`hermes_mentor_page.dart:623-657`) shows the score card when `quizPhase == graded` and only renders `Start 5-question mastery quiz` in the `else` branch. Once graded, the student is stuck with no way to take the 2nd consecutive pass quiz without leaving the screen. (Web `StudentMentor.tsx` has the same dead-end.)
  2. **Hardcoded `dailyCap = 50`, `turnsUsed = 0` (`STU16-GAP-02`):** `mentor_controller.dart:60-61, 276` never fetches `/api/hermes/today` or `/api/hermes/entitlements`; Free students see `50 turns left` and hit `429` on turn 6.
  3. **11 languages vs. 4 backend languages (`STU16-GAP-05`):** Selecting Tamil/Telugu/etc. silently returns English from the backend (`resolve_language` fallback).
  4. **Quiz rendering & state drops (`STU16-GAP-04`):**
     - `MasteryQuizSubmitResponseDto` drops `details` and `graded_at`; `state.quizResult` (`MentorQuizResultDto`) is **never assigned** in `MentorController`, making the consecutive-passes/wall/events card (`hermes_mentor_page.dart:671-719`) dead code.
     - Question and option text use `.replaceAll(RegExp(r'<[^>]*>'), '')` (`lines 586, 600`) instead of `LatexRenderer` — math notation is mangled.
     - Only MCQ `RadioListTile` is rendered; `submitMasteryQuiz` only sends `selectedOption` (`mentor_remote_data_source.dart:116`) — **NAT questions cannot be answered**.
     - On `409` Concept Wall error, Flutter shows generic `ErrorState` without the web's *"Jump to locked topic revision"* button (`StudentMentor.tsx:825-848`), and `Start Quiz` isn't disabled/pre-checked for non-locked topics when a wall is active.
     - `submitQuizAnswers` calls `loadTopics()` but not `loadProgress()` (`mentor_controller.dart:401`).
  5. **No session history / resume / end (`STU16-GAP-06`):** `sessionId` and `messages` live only in memory; `GET /sessions`, `GET /sessions/{id}/messages`, and `POST /sessions/{id}/end` are never called.
  6. **Duplicate SSE Doubt Solver tab (`STU16-GAP-09`):** Uses `SseClient` → `DoubtSseChunkDto(id: '', stage, delta)`, dropping SSE `error` events and printing `Stream complete — [DONE]` on failure (`hermes_mentor_page.dart:527-535`); defaults `exam = 'jee_main'`.
  7. **No-op Retry & dropped `mock` flag (`STU16-GAP-10`):** `_TopicDrawer` error `onRetry: () {}` (`hermes_mentor_page.dart:171`); `MentorChatResponseDto` drops `mock` (web displays `⚠ DEMO MODE`); `getTopics(exam:)` sends `?exam=` which `list_topics` ignores.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Micro-Topic State Tree | Browse in-scope syllabus nodes grouped by subject with state pills | Open drawer in `Hermes AI Mentor` | Shows `UNTOUCHED` / `LEARNING` / `MASTERED` / `WALL` and completion % | Partially implemented | `GET /api/hermes/topics`, `GET /api/hermes/progress` | Student self / owning Parent | N+1 Firestore reads (`STU16-GAP-08`); `?exam=` ignored; no-op drawer Retry (`STU16-GAP-10`); stale % after quiz (`STU16-GAP-04`) |
| Socratic 1-to-1 Chat | Ask conceptual doubts; get hints/formulas in exam scope | Type message → `Ask` | Socratic reply (<200 words), never final numerical answer; persisted to session | Partially implemented | `POST /api/hermes/chat` | **Student only** (Parent `403`) | Selected `micro_topic_id` not injected into prompt (`STU16-GAP-07`); `mock` flag dropped (`STU16-GAP-10`); no retry on failed bubble |
| Daily Chat Turn Cap | Enforce plan daily budget (Free 5 / Premium 50) | View `turns left` pill; send messages | Pill reflects real `chat_turns_today` / `chat_daily_cap`; `429` at cap | **Broken in Flutter (P1)** | `GET /api/hermes/today`, `GET /api/hermes/entitlements`, `hermes_usage` | Student self (Parent `403` on `/today`) | Flutter hardcodes `50` & local `0` (`STU16-GAP-02`); backend check-then-increment race (`STU16-GAP-07`) |
| Multilingual Tutor | Reply in student's language with bilingual technical terms | Pick language in app bar | Supports `en`, `hi`, `mr`, `hinglish` accurately | Partially implemented | `HermesChatRequest.language`, `SUPPORTED_LANGUAGES` | Student JWT | UI offers 11 languages; 7 silently fall back to English (`STU16-GAP-05`); defaults to parent's language (`STU16-GAP-07`) |
| Session History & Memory | Resume past sessions across refresh/devices; roll up long-term memory | Open past session / end session | Lists `hermes_sessions`, loads `hermes_messages`, ends session & updates `hermes_memory` | Backend ready; **Flutter missing** | `GET /sessions`, `GET /sessions/{id}/messages`, `POST /sessions/{id}/end` | Student (end should be Student-only — `STU16-GAP-07`) | Not wired in Flutter (`STU16-GAP-06`); parent can call `/end` (`STU16-GAP-07`) |
| Issue Mastery Quiz | Get 5 server-sampled questions (no answers) for selected micro-topic | Tap `Start 5-question mastery quiz` | Questions strictly on the selected micro-topic; blocked early if another topic has Concept Wall | **Broken (P0/P1)** | `POST /api/hermes/quiz/issue` | Shared in router (should be Student-only for state changes) | SHA1 `mt_*` never matches PYQ fields → random global questions (`STU16-GAP-03`); no wall pre-check (`STU16-GAP-04`) |
| Take & Submit Quiz | Answer MCQ/NAT with LaTeX rendering; get server-graded score & state transition | Select options / enter NAT → `Submit answers for grading` | Renders LaTeX; supports NAT; shows per-question review, consecutive passes, wall events | Partially implemented | `POST /api/hermes/quiz/submit` | Shared in router | Stripped HTML instead of LaTeX; no NAT input; drops `details`; dead `quizResult` card (`STU16-GAP-04`) |
| Retake Quiz to Mastery | Take another quiz immediately to reach 2 consecutive passes | Tap `Take Another Quiz` after grading | Resets to `running` with fresh `attempt_id` while keeping pass streak visible | **Broken in Flutter & Web (P1)** | `POST /api/hermes/quiz/issue` | Student | No retake button in `graded` phase (`STU16-GAP-01`) |
| Concept Wall Remediation | Lock other topics after 3 straight fails; steer chat & unlock via revision pass | Tap `Jump to locked topic` → revise in chat → pass quiz | Only locked topic quiz allowed (`409` otherwise); pass clears wall (`concept_wall_cleared`) | Partially implemented | `get_locked_topic_name`, `record_quiz_attempt` | Student | No jump CTA in Flutter; wall checked only on submit; `micro_topic_id` ignored in chat prompt (`STU16-GAP-04/07`) |
| Adjacent Hermes Insights | Daily AI summary (Premium), Score prediction (Premium), XP/badges, Today targets | Dashboard / summary cards | Gated by `FeatureGatingService` | Backend ready; covered in `STU-02` / `STU-17` | `/summary/*`, `/score-prediction`, `/gamification`, `/today` | Student self; Parent overview/weekly | Parent reports detailed in `PAR-08` / `PAR-11` |

---

## E. Screen-by-Screen Documentation

### E.1 `HermesMentorPage` (`/child/mentor`) — Socratic Chat Tab (Tab 0)
1. **Screen name & purpose:** `HermesMentorPage` → `_ChatTab` — 1-to-1 Socratic conversation with Hermes grounded in the student's exam scope, selected micro-topic, Concept Wall, and rolling memory.
2. **Entry point:** Student Dashboard → `Hermes AI Mentor` card; `More` → `Hermes AI Mentor`; deep link from AI Hub / Snap & Solve (`?topicId=<mt_id>&prompt=<text>` — proposed handoff from `STU-12`/`STU-13`).
3. **Navigation destinations:**
   - Drawer topic select → stays on page, sets active `microTopicId`.
   - `New Chat` / session history icon (proposed) → session list sheet (`GET /api/hermes/sessions`).
   - `429` cap reached → `Upgrade for 50 turns/day` CTA → `/child/subscription` (`STU-18`).
4. **UI layout (Light Lavender Luxury):**
   - `AppBar`: `Hermes AI Mentor`, session-history icon (proposed), language dropdown (**restricted to `en`, `hi`, `mr`, `hinglish`** until backend adds more).
   - Persistent **Concept Wall banner** (amber glass) when `progress.lockedTopics.isNotEmpty`: *"Concept Wall active on '{topic}' — revise this topic and pass its quiz to unlock other topics."* + `Focus on this topic` button.
   - Context bar: `Node: {topic.name} ({topic.subject})` + **`{turnsRemaining} of {dailyCap} turns left today`** pill (loaded from `/api/hermes/today`).
   - Chat bubbles: student (right, soft lavender tint), Hermes (left, frosted white glass) with `LatexRenderer`, topic/language meta caption, and **`DEMO MODE`** badge when `response.mock == true`.
   - Session drawer / list tile showing past sessions (`updated_at`, `message_count`, `status`).
   - Bottom input bar: multiline `GlassTextField` (max 4,000 chars) + gradient `Ask` button.
5. **Header & app bar:** `Hermes AI Mentor`; drawer hamburger for `Micro-Topic State Tree`.
6. **Buttons & actions:** `Ask` (disabled when empty, `chatLoading`, or `turnsRemaining <= 0`), `New Chat` (calls `POST /sessions/{id}/end` on current session, then resets), `Retry` on failed message, language selector, `Upgrade` on `429`.
7. **Forms & validation:**
   - Trim message; `1..4000` chars (matches `HermesChatRequest`).
   - Keep failed draft in input (or provide inline `Retry` on the failed bubble) rather than leaving an unresendable orphan bubble.
8. **Loading state:** Typing indicator bubble (`Hermes is thinking…`) while `chatLoading`; disable input/send to prevent duplicate turns.
9. **Empty state:** Hermes welcome card: *"Hi! I'm Hermes. Pick a micro-topic from the menu or ask a conceptual doubt — I'll guide you with hints, not just hand over answers."*
10. **Error state:**
    - `429`: inline cap banner with real cap (`5` Free / `50` Premium) + `Upgrade` / `Come back tomorrow`.
    - `503`: *"Hermes is temporarily unavailable (provider error). Please retry."* + Retry button.
    - `401`: session expiry → re-login (`STU-01`).
11. **Success state:** Hermes bubble appended with `LatexRenderer`; `turnsUsed` synced from server (or incremented from verified `chat_turns_today`); session persisted.
12. **Responsive behaviour:**
    - Phone: `Drawer` for topic tree; single chat column.
    - Tablet (≥900 dp): persistent 3-pane layout (topic tree 25% | chat 50% | topic progress / Concept Wall / notes 25%).
13. **Accessibility requirements:** `Semantics(liveRegion: true)` announces new Hermes reply (not token spam); ≥48 dp send target; language dropdown has semantic label.
14. **API calls triggered:**
    - `GET /api/hermes/topics`, `GET /api/hermes/progress`, `GET /api/hermes/today` (for real `chat_turns_today` & `chat_daily_cap`).
    - `POST /api/hermes/chat`.
    - `GET /api/hermes/sessions`, `GET /api/hermes/sessions/{session_id}/messages`, `POST /api/hermes/sessions/{session_id}/end` (once wired).
15. **Data displayed:** `MentorTopicDto`, `MentorProgressDto`, `TodayResponse` (`chatTurnsToday`, `chatDailyCap`, `plan`), `HermesMessage` / `MentorChatMessage` (incl. `mock`).
16. **Permission requirements:** **Student JWT only** for chat (parents receive `403`; if a parent views topics, hide the chat input).

### E.2 `_TopicDrawer` (Micro-Topic State Tree)
1. **Screen name & purpose:** Navigation drawer listing all in-scope micro-topics grouped by subject and chapter, with live mastery/wall status.
2. **Entry point:** Hamburger icon in `HermesMentorPage` (or left pane on tablet).
3. **Navigation destination:** Selecting a topic closes drawer and sets `selectedTopicId`.
4. **UI layout:** Header `Micro-Topic State Tree`, `{totalInScope} syllabus nodes • {completionPct}% complete`, subject section headers, topic cards with name, chapter, and status pill.
5. **Buttons & actions:** Topic card tap (`selectTopic`); **`Retry` button wired to `controller.loadTopics()` and `controller.loadProgress()`** (fix no-op `onRetry: () {}`).
6. **Forms & validation:** Optional subject/search filter (client-side over loaded list).
7. **Loading state:** `SkeletonLoader` cards.
8. **Empty state:** If `totalInScope == 0` (unseeded `micro_topics` or missing exam selection): *"No syllabus topics found for your exam. Complete Exam Selection or ask support to seed topics."*
9. **Error state:** `ErrorState('Could not load topics', message, onRetry: loadTopics)` — functional retry.
10. **Success state:** Selecting a node updates chat context bar and quiz target.
11. **Responsive & accessibility:** Full-height drawer (300–340 dp) on phone; pinned sidebar on tablet; `Semantics(selected: ...)` on active topic.
12. **API calls triggered:** `GET /api/hermes/topics`, `GET /api/hermes/progress`.
13. **Permissions:** Student JWT (or owning Parent read-only).

### E.3 `_QuizTab` (Mastery Gate Quiz)
1. **Screen name & purpose:** Server-graded 5-question quiz for the selected micro-topic, enforcing the 2-pass mastery rule and Concept Wall remediation.
2. **Entry point:** `Mastery Quiz` segment in `HermesMentorPage`; *"Jump to locked topic revision"* CTA.
3. **Navigation destination:** `Ask Hermes to explain` on a wrong answer → switches to Tab 0 with question context; `Practice similar PYQs` → `STU-07`.
4. **UI layout:**
   - Header `Mastery Gate Quiz` + rules (*"Score ≥70% on 2 consecutive quizzes to master '{topic.name}'"*).
   - Current streak indicator: `Consecutive passes: X / 2 • Failures: Y / 3`.
   - **Idle phase:** `Start 5-question mastery quiz` button — **disabled with explanation if another topic has an active Concept Wall**, with a `Jump to '{lockedTopic}' revision` button (matching web).
   - **Running phase:** Question cards using **`LatexRenderer`** for `statementHtml` and option HTML (never strip tags); MCQ radio options (`key` + rendered `html`); **numeric `TextField` for `type == 'NAT'`**; `Submit answers for grading`.
   - **Graded phase:** Score hero (`scorePct%`, `correct/total`), state transition badge (`LEARNING` / `MASTERED` / `Concept Wall LOCKED` / `Wall Cleared`), per-question correct/incorrect review (`details`), **and primary `Take Another Quiz` / `Retake Quiz` button** (fix `STU16-GAP-01`) + secondary `Revise in Chat` button.
5. **Header & actions:** Shared `AppBar`; `Submit answers for grading` disabled while `quizSubmitting`.
6. **Forms & validation:** Require an answer for every question (or confirm partial submission) before submit; numeric validation for NAT.
7. **Loading state:** Skeleton/spinner while issuing; `Grading on the server…` on submit.
8. **Empty state:** Idle intro card with topic name and rules.
9. **Error state:**
   - `409` Concept Wall → dedicated amber card naming the locked topic + `Jump to revision` button.
   - `410` expired (30 min TTL) → *"Quiz expired. Start a fresh quiz."*
   - `503` no published questions → clear message.
10. **Success state:** Score + state transition shown; `loadTopics()` **and `loadProgress()`** refreshed; `Take Another Quiz` immediately issues a new attempt.
11. **Responsive & accessibility:** Phone single column; tablet centered 720 dp card; radio tiles ≥48 dp; score announced via live region.
12. **API calls triggered:** `POST /api/hermes/quiz/issue`, `POST /api/hermes/quiz/submit`, then `GET /api/hermes/topics` + `GET /api/hermes/progress`.
13. **Permissions:** Student JWT (prevent parent quiz submission on backend as well, or document read-only parent mode).

### E.4 Mastery & Concept Wall State Machine

```mermaid
stateDiagram-v2
    [*] --> UNTOUCHED
    UNTOUCHED --> LEARNING: Quiz score < 70% (fail=1) OR first pass (pass=1)
    LEARNING --> MASTERED: 2nd consecutive pass (score >= 70%)
    LEARNING --> LEARNING: Fail resets passes=0; 3rd consecutive fail -> wall_locked=true
    MASTERED --> MASTERED: Fail keeps MASTERED; 3rd consecutive fail -> wall_locked=true
    state ConceptWall <<choice>>
    LEARNING --> ConceptWall: wall_locked == true
    MASTERED --> ConceptWall: wall_locked == true
    ConceptWall --> LEARNING: Other topic submit -> 409 Conflict (issue_quiz pre-check [FIX])
    ConceptWall --> UNTOUCHED: Pass locked topic (>=70%) -> concept_wall_cleared (wall_locked=false)
    note right of ConceptWall
      [FIX STU16-GAP-03] _sample_questions must resolve
      micro_topic_id -> micro_topics/{id}.name/chapter/subject
      instead of substring-matching the SHA1 hash
    end note
```

### E.5 End-to-End Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant UI as HermesMentorPage
    participant C as MentorController
    participant API as FastAPI /api/hermes
    participant SVC as HermesAgentService / MasteryQuizService
    participant G as Gemini Flash-Lite
    participant FS as Firestore

    S->>UI: Open Hermes AI Mentor
    UI->>API: GET /topics + GET /progress + GET /today [FIX STU16-GAP-02]
    API-->>UI: Topics, progress & real { chat_turns_today, chat_daily_cap (5 free / 50 premium) }
    S->>UI: Select micro-topic -> send "Explain Newton's 2nd law"
    UI->>C: sendMessage(text, microTopicId, language in {en,hi,mr,hinglish}, sessionId)
    C->>API: POST /api/hermes/chat
    API->>SVC: chat(child_id=jwt, ...)
    SVC->>FS: Check hermes_usage/{uid}_{day} cap + load session/memory/scope
    alt Cap reached
        API-->>UI: 429 (show real cap + Upgrade CTA)
    else Within cap
        SVC->>SVC: Build SOUL + scope + [FIX: selected micro-topic] + memory + last 10 msgs
        SVC->>G: generate_content_async (temp=0.7, max_tokens=600)
        G-->>SVC: Socratic hint (never final numerical answer)
        SVC->>FS: Batch write hermes_messages (student+hermes), session count, Increment(chat_turns)
        API-->>UI: 200 { answer, session_id, language, mock }
        UI-->>S: Hermes bubble (+ DEMO MODE badge if mock)
    end
    S->>UI: Mastery Quiz -> Start 5-question quiz
    UI->>API: POST /quiz/issue { micro_topic_id, count: 5 }
    API->>SVC: [FIX STU16-GAP-03/04] Pre-check Concept Wall + resolve micro_topic -> matching questions only
    SVC->>FS: Save mastery_quiz_attempts/{mq_id} (30m TTL, no answers)
    API-->>UI: Questions (rendered with LatexRenderer; MCQ or NAT input)
    S->>UI: Answer -> Submit
    UI->>API: POST /quiz/submit { attempt_id, answers[] }
    API->>SVC: Transactional grade + record_quiz_attempt (>=70% pass, 2 passes=MASTERED, 3 fails=Wall)
    API-->>UI: { score_pct, passed, state, details, consecutive_passes, consecutive_failures, events }
    UI-->>S: Score + per-question review + "Take Another Quiz" [FIX STU16-GAP-01] + refreshed progress
```

---

## F. API Documentation

### F.1 Chat & Sessions

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/hermes/chat` | **Student JWT only** (`403` for parents) | `{ message* (1..4000), session_id?, micro_topic_id?, language?: en\|hi\|mr\|hinglish }` | `200` → `HermesChatResponse { message_id, session_id, answer, language, tokens_used, mock }` | `401`, `403` (parent), `404` (session not owned), `422`, `429` (daily cap), `503` (provider unavailable) | `_ChatTab` | Show retryable error; on `429` show real cap + Upgrade CTA |
| `GET` | `/api/hermes/sessions` | Student self / owning Parent | Query: `child_id?` | `200` → `List[HermesSessionInfo]` (newest `updated_at` first) | `400` (parent w/o children), `401`, `403` | Session history sheet (proposed) | Retryable error |
| `GET` | `/api/hermes/sessions/{session_id}/messages` | Student self / owning Parent | Path: `session_id` | `200` → `List[HermesMessage]` (`role: student\|hermes`, ascending `created_at`) | `401`, `403`, `404` | Session resume (proposed) | Show error; keep current session |
| `POST` | `/api/hermes/sessions/{session_id}/end` | Student self / owning Parent (**should be Student-only** — `STU16-GAP-07`) | Path: `session_id` | `200` → `{ status: "ended", session_id }` (triggers `rollup_memory`) | `401`, `403`, `404` | `New Chat` action (proposed) | Non-blocking warning if rollup fails |

### F.2 Micro-Topics & Mastery Quizzes

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/topics` | Student self / owning Parent | (`?exam=` sent by Flutter/web is **ignored** by backend) | `200` → `List[MicroTopicItem]` | `401`, `403` | `_TopicDrawer` | `ErrorState` + working Retry |
| `GET` | `/api/hermes/progress` | Student self / owning Parent | — | `200` → `HermesProgress { child_id, exam_scope, total_in_scope, counts, completion_pct, locked_topics }` | `401`, `403` | Drawer header & Wall banner | Retry |
| `POST` | `/api/hermes/quiz/issue` | Student self / owning Parent (router); mutations should be Student-only | `{ micro_topic_id*, count (3..10, default 5) }` | `200` → `MasteryQuizIssueResponse { attempt_id, micro_topic_id, expires_in_minutes: 30, questions[] }` (no answers) | `401`, `403`, `422`, `503` (no published questions); **should return `409` when another topic is wall-locked** | `_QuizTab` | If `409`, show locked-topic jump CTA |
| `POST` | `/api/hermes/quiz/submit` | Student self / owning Parent (router) | `{ attempt_id*, answers: [{ questionId*, selectedOption?, numericalValue? }] }` | `200` → `MasteryQuizSubmitResponse { attempt_id, micro_topic_id, score_pct, correct, total_questions, details[], passed, state, graded_at }` | `401`, `403` (other student's attempt), `404`, `409` (Concept Wall active), `410` (expired >30m) | `_QuizTab` | `409` → jump CTA; `410` → start new quiz; network retry safe (idempotent once graded) |
| ~~`POST`~~ | `/api/hermes/quiz/attempt` | — | — | **DEPRECATED → `410 Gone`** (GAP-016) | `410` | — | Never call from Flutter (`submitQuizAttempt` in `MentorRemoteDataSource` should be removed) |
| `POST` | `/api/hermes/admin/seed-topics` | **Parent or SuperAdmin** (`403` for students) | Query: `force=false` | `200` → `SeedResult { already_seeded, micro_topics_count, exams }` | `401`, `403` | Admin/parent setup only | Not a student screen action |

### F.3 Caps, Entitlements & Gated Insights

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen |
|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/today` | **Student only** | — | `200` → `TodayResponse` (`chat_turns_today`, `chat_daily_cap`, `plan`, `targets[]`, `days_until_exam`, `streak_days`, `xp`) | `401`, `403` | `_ChatTab` cap pill, `STU-02` Dashboard |
| `GET` | `/api/hermes/entitlements` | Student self / owning Parent | — | `200` → `{ hermes_chat_daily_cap, hermes_daily_summary, hermes_score_prediction, ..., plan, plan_id, source }` | `401`, `403`, `404` | Upgrade / feature gating (`STU-18`) |
| `GET` | `/api/hermes/gamification` | **Student only** | — | `200` → `GamificationState { xp, streak_days, badges[], counters }` | `401`, `403` | Dashboard / drawer footer |
| `GET` | `/api/hermes/score-prediction` | **Student only + Premium** | — | `200` → `ScorePrediction` | `401`, `403` (Free), `503` | `STU-17` |
| `POST` | `/api/hermes/summary/generate/{child_id}` | Student self / owning Parent + **Premium** | `{ date? }` or `?date=YYYY-MM-DD` | `200` → `SummaryResponse` | `401`, `403` (Free/role), `503` | Parent Briefings (`PAR-08`) |
| `GET` | `/api/hermes/summary/{child_id}` | Student self / owning Parent + **Premium** | `date?`, `audience=student\|parent` | `200` → `SummaryResponse` (auto-generates if missing) | `401`, `403`, `404`, `503` | Parent Briefings (`PAR-08`) |

### F.4 Actual JSON Examples

**`POST /api/hermes/chat` → `200 OK` (`hermes_models.py:43-49`):**
```json
{
  "message_id": "hm_9f8e7d6c5b4a3210",
  "session_id": "hs_1a2b3c4d5e6f7081",
  "answer": "Let's think about Newton's Second Law: what happens to acceleration if you double the net force while mass stays constant? ($$F_{net} = ma$$)\n\nTry expressing $a$ in terms of $F$ and $m$ first — you're on the right track!",
  "language": "en",
  "tokens_used": 412,
  "mock": false
}
```

**`POST /api/hermes/quiz/issue` → `200 OK` (`hermes_models.py:93-108`):**
```json
{
  "attempt_id": "mq_4d5c6b7a8910",
  "micro_topic_id": "mt_8f3a1c9d2e4b",
  "expires_in_minutes": 30,
  "questions": [
    {
      "questionId": "q_jee_2024_ph_01",
      "statementHtml": "<p>A solid sphere rolls down an incline. Its linear acceleration is:</p>",
      "subject": "Physics",
      "chapter": "Rotational Motion",
      "topic": "Rolling Motion",
      "type": "MCQ",
      "options": [
        {"key": "A", "html": "$\\frac{5}{7}g\\sin\\theta$"},
        {"key": "B", "html": "$\\frac{2}{5}g\\sin\\theta$"},
        {"key": "C", "html": "$g\\sin\\theta$"},
        {"key": "D", "html": "$\\frac{7}{5}g\\sin\\theta$"}
      ],
      "marks": 4
    }
  ]
}
```

**`POST /api/hermes/quiz/submit` → `200 OK` (`hermes_models.py:111-120` + `mastery_quiz_service.py:162-172`):**
```json
{
  "attempt_id": "mq_4d5c6b7a8910",
  "micro_topic_id": "mt_8f3a1c9d2e4b",
  "score_pct": 80.0,
  "correct": 4,
  "total_questions": 5,
  "details": [
    {"questionId": "q_jee_2024_ph_01", "isCorrect": true}
  ],
  "passed": true,
  "state": "LEARNING",
  "graded_at": "2026-12-15T11:20:00.123456+00:00"
}
```
*(Note: `consecutive_passes`, `consecutive_failures`, `concept_wall_locked`, and `events` are computed by `MicroTopicService.record_quiz_attempt` into `QuizAttemptResult`, but `submit_quiz` only copies `passed` and `state` into `result` — expose them in `MasteryQuizSubmitResponse` so Flutter doesn't need a second call or dead DTO.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client access; all reads/writes go through FastAPI Admin SDK.
- **Collections:**

| Collection | Document ID | Fields | Ownership & relationships | Known issues |
|---|---|---|---|---|
| `hermes_sessions` | `hs_<hex16>` | `session_id`, `child_id`, `created_at`, `updated_at` (ISO UTC), `message_count` (counts both user+hermes msgs), `status` (`active`\|`ended`) | `child_id` → `children/{child_id}` | Single-field `.where("child_id", "==", uid)` + in-memory sort (no composite index needed) |
| `hermes_messages` | `{message_id}_u` (student) and `{message_id}` (hermes) | `message_id`, `session_id`, `child_id`, `role`, `content`, `micro_topic_id?` (student only), `tokens_used?`, `mock?`, `created_at` | `session_id` → `hermes_sessions/{session_id}` | `micro_topic_id` stored but unused in prompt (`STU16-GAP-07`); single-field query + in-memory sort |
| `hermes_memory` | `{child_id}` | `rolling_summary` (≤150 words), `struggling_with[]`, `updated_at` | One rolling memory doc per student | Only rolled up on `/end` or every 10 msgs; Flutter never calls `/end` (`STU16-GAP-06`) |
| `hermes_usage` | `{child_id}_{YYYY-MM-DD}` (UTC date) | `child_id`, `date`, `chat_turns` (`Increment(1)`), `quiz_attempts` (`Increment(1)`) | Daily quota & Parent 7-day activity source | UTC date vs `today_ist()` naming (`STU16-GAP-10`); non-atomic cap pre-check (`STU16-GAP-07`) |
| `micro_topics` | `mt_<sha1(subject\|name)[:12]>` | `micro_topic_id`, `name`, `subject`, `chapter`, `topic`, `exam_codes[]`, `weightage` | Seeded from `Backend/data/syllabus/*.json` | `array_contains` query per exam + N+1 state reads (`STU16-GAP-08`) |
| `micro_states/{child_id}/topics` | `{micro_topic_id}` | `state` (`UNTOUCHED`\|`LEARNING`\|`MASTERED`), `consecutive_passes`, `consecutive_failures`, `wall_locked`, `updated_at` | Per-student mastery state | Non-transactional read-modify-write (`micro_topic_service.py:317-340`) |
| `mastery_quiz_attempts` | `mq_<hex12>` | `attempt_id`, `child_id`, `micro_topic_id`, `question_ids[]`, `total_questions`, `created_at`, `expires_at` (+30m), `graded`, `result?`, `graded_at?` | Server-side grading ledger (no answer key stored) | Sampling ignores micro-topic mapping (`STU16-GAP-03`); non-transactional `graded` flag (`STU16-GAP-04`) |
| `quiz_attempts` | auto-ID | `child_id`, `micro_topic_id`, `score_pct`, `total_questions`, `passed`, `revision_mode`, `created_at` (timestamp) | Historical attempt log | — |
| `exam_selections` | `{child_id}` | `exam_types[]` / `exam_type` | Determines syllabus scope (defaults `JEE_MAIN`) | — |
| `plan_overrides` + `data/subscription_plans.json` | `{plan_id}` | `entitlements{ hermes_chat_daily_cap, ... }`, `is_active` | Resolved via student's own active sub or parent's active sub | Fails closed to Free on lookup error (`feature_gating_service.py:136-139`) |

- **Indexes:** All Hermes queries use single-field filters (`child_id ==`, `session_id ==`, `exam_codes array_contains`, `wall_locked ==`) with in-memory sorting — **no composite indexes required** in `firestore.indexes.json`.
- **Local device state:** `MentorState` holds `sessionId`, `messages`, `turnsUsed`, quiz state in memory only (autoDispose); no chat transcripts cached on disk.

---

## H. Flutter Implementation Specification (No Code)

- **Backend prerequisites (P0/P1 blockers):**
  1. **Fix mastery quiz sampling (`STU16-GAP-03`):** In `mastery_quiz_service._sample_questions`, look up `micro_topics/{micro_topic_id}` first to get its `subject`, `chapter`, `topic`, and `name`. Match PYQs by normalized topic/subtopic name (and restrict fallback to the **same subject + chapter**, never the entire cross-subject `pool`). If fewer than 3 on-topic questions exist, return `503`/explicit *"Not enough practice questions for this micro-topic yet"* rather than testing unrelated subjects.
  2. **Pre-check Concept Wall on `issue_quiz` (`STU16-GAP-04`):** If another topic is `wall_locked`, return `409` with `detail` naming the locked topic and its `micro_topic_id` **before** issuing questions. Also restrict `quiz/issue`, `quiz/submit`, and `sessions/{id}/end` to `role == "student"`.
  3. **Expose transition details in `MasteryQuizSubmitResponse`:** Include `consecutive_passes`, `consecutive_failures`, `concept_wall_locked`, and `events` from `QuizAttemptResult`; make `submit_quiz` idempotency check-and-set transactional (`@firestore.transactional`).
  4. **Fix chat grounding, cap & language (`STU16-GAP-07`):**
     - Pass `micro_topic_id` → topic name/chapter into `build_chat_prompt` when provided (and validate it belongs to the student's exam scope).
     - Resolve default language from student preferences first, falling back to parent settings only if unset.
     - Enforce daily cap atomically (transaction or Firestore increment with rollback on provider failure, or pre-increment + decrement on `AIProviderUnavailableError`) and build the `429` message from the actual `cap` variable instead of hardcoded `"50"`.
     - Run blocking Firestore calls and `rollup_memory` in `run_in_threadpool` inside `async def chat`.
     - Use `ZoneInfo("Asia/Kolkata")` for daily caps if IST reset is intended (align `today_ist`).
- **Flutter `MentorRemoteDataSource` & DTOs (`mentor_remote_data_source.dart`, `mentor_dtos.dart`):**
  - **Remove** dead `submitQuizAttempt` (`POST /quiz/attempt` → `410 Gone`) and `MentorQuizAttemptRequest`.
  - Extend `MentorChatResponseDto` with `mock` (`bool`).
  - Extend `MasteryQuizSubmitResponseDto` with `details` (`List<MasteryQuizGradedDetail>`), `consecutivePasses`, `consecutiveFailures`, `conceptWallLocked`, and `events`.
  - Update `submitMasteryQuiz` to accept MCQ `selectedOption` **or** NAT `numericalValue` (e.g., `Map<String, MasteryQuizAnswer>`).
  - Add session methods: `getSessions()`, `getSessionMessages(sessionId)`, `endSession(sessionId)`, and `getTodayUsage()` (`GET /api/hermes/today` → `chatTurnsToday`, `chatDailyCap`, `plan`).
  - Remove ignored `?exam=` param or filter client-side by `examCodes`.
- **Flutter `MentorController` (`mentor_controller.dart`):**
  - Load real `chatTurnsToday` / `chatDailyCap` on init and after each chat turn; handle `429` by setting `turnsUsed = dailyCap` and showing the Upgrade banner.
  - Restrict `kMentorLanguages` to `en`, `hi`, `mr`, `hinglish` (matching `SUPPORTED_LANGUAGES`).
  - Add `retakeQuiz()` (resets `quizPhase = idle` or directly calls `startQuiz()` while preserving last score summary) so students can reach 2 consecutive passes without leaving the page.
  - Populate transition fields from `submitMasteryQuiz`; refresh **both** `loadTopics()` and `loadProgress()` after grading.
  - Block `startQuiz()` for non-locked topics when `conceptWallActive` is true and auto-suggest/select the locked topic.
  - Restore session history on init (`getSessions` → most recent active session → `getSessionMessages`), and call `endSession` on `New Chat`.
  - Remove or delegate the duplicate `Doubt Solver` tab to `AiHubPage` (`STU-12`) so SSE error handling isn't duplicated (`STU16-GAP-09`).
- **Flutter UI (`hermes_mentor_page.dart`):**
  - **`_QuizTab`:** Add **`Take Another Quiz`** primary button in the `graded` phase (`STU16-GAP-01`); render `statementHtml` and option `html` with `LatexRenderer`; add numeric input for `NAT` questions; render per-question review (`details`); replace dead `quizResult` block with real transition fields; add *"Jump to locked topic revision"* button on `409`.
  - **`_TopicDrawer`:** Wire `onRetry: () { controller.loadTopics(); controller.loadProgress(); }` (`STU16-GAP-10`).
  - **`_ChatTab`:** Show `DEMO MODE` badge when `mock == true`; add `New Chat` / history icon; show retry action on failed message; apply Light Lavender Luxury glass bubbles (≥48 dp send target, live-region announcements).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P0/P1):** Resolve `micro_topic_id` → `(subject, chapter, topic, name)` in `_sample_questions`; restrict fallback to same chapter/subject or return explicit insufficient-questions error | Mastery quizzes actually test the selected micro-topic (`STU16-GAP-03`) | `STU-05`, `STU-07` |
| 2 | **Backend (P1):** Pre-check Concept Wall in `issue_quiz` (`409` + locked topic id); enforce Student-only on quiz submit/issue & session end; expose `consecutive_passes/failures`, `wall_locked`, `events` in submit response; make submit idempotency transactional | Early wall enforcement, no parent state mutation, no double-grading race (`STU16-GAP-04/07`) | Step 1 |
| 3 | **Backend (P2):** Inject selected micro-topic into `build_chat_prompt`; prefer student language preference; make daily cap atomic with dynamic `cap` message; move sync Firestore/rollup off event loop; use IST date consistently | Grounded topic chat, correct language & cap enforcement, non-blocking API (`STU16-GAP-07/08/10`) | `STU-03`, `STU-18` |
| 4 | **Flutter:** Update DTOs & `MentorRemoteDataSource` (`mock`, quiz `details`/transition fields, MCQ+NAT answers, sessions endpoints, `getTodayUsage`); delete dead `/quiz/attempt` client method | Typed contract matching fixed backend (`STU16-GAP-04/06/10`) | Steps 1–3 |
| 5 | **Flutter:** Sync real `chatTurnsToday`/`chatDailyCap` from `/api/hermes/today`; handle `429` with Upgrade CTA; trim `kMentorLanguages` to the 4 supported codes | Free users see `5 turns/day`, Premium `50`; no silent English fallback (`STU16-GAP-02/05`) | Step 4 |
| 6 | **Flutter:** Fix `_QuizTab` — add `Take Another Quiz` button in `graded` phase, render LaTeX via `LatexRenderer`, support NAT numeric input, show per-question review & real transition events | Full 2-pass mastery achievable in one session with readable math (`STU16-GAP-01/04`) | Step 4 |
| 7 | **Flutter:** Add Concept Wall pre-check & `Jump to '{lockedTopic}' revision` CTA; refresh `loadProgress()` alongside `loadTopics()` after grading | Clear remediation loop; drawer % and wall banner update immediately | Step 6 |
| 8 | **Flutter:** Wire session list/resume (`GET /sessions`, `GET /sessions/{id}/messages`) and `New Chat` (`POST /sessions/{id}/end`) | Chat survives refresh & device change; memory rolls up on session end (`STU16-GAP-06`) | Step 4 |
| 9 | **Flutter:** Fix `_TopicDrawer` no-op Retry; add `DEMO MODE` badge for `mock: true`; replace duplicate `Doubt Solver` tab with `AiHubPage` embed or shared fixed SSE controller | No dead buttons or swallowed SSE errors (`STU16-GAP-09/10`, `STU-12`) | `STU-12` |
| 10 | **Web parity:** Add `Take Another Quiz` button to `StudentMentor.tsx` graded phase | Web & Flutter both support 2-pass mastery without navigation | Step 6 |
| 11 | **Theme, a11y & performance:** Light Lavender Luxury 3-pane tablet layout; batch `micro_states` reads (`get_all` / collection-group or single doc map) to eliminate N+1 reads | Polished responsive UI; `GET /topics` uses O(1) batched reads instead of N+1 (`STU16-GAP-08`) | Phase 5 theme |
| 12 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project (live Gemini + mock mode) | All §J criteria pass | Steps 1–11 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| **Issue quiz for `Rotational Motion` (`mt_<sha1>`) when dataset has ≥5 matching questions** | **Content validity (P0/P1)** | All 5 questions belong to Rotational Motion / selected micro-topic — **zero** Chemistry/Biology/unrelated questions (`STU16-GAP-03`) |
| Issue quiz for a micro-topic with <3 tagged questions | **Negative** | Returns explicit insufficient-questions error (or same-chapter fallback clearly bounded) — never random cross-subject questions |
| Pass Quiz 1 (`≥70%`) → tap `Take Another Quiz` → pass Quiz 2 | **Mastery E2E (P1)** | Without leaving the screen: Quiz 1 → `LEARNING` (`passes=1`); Quiz 2 → `MASTERED` (`passes=2`); drawer pill turns green (`STU16-GAP-01`) |
| Fail 3 consecutive quizzes on Topic A | **Concept Wall** | 3rd failure returns `wall_locked=true`; `issue_quiz` on Topic B returns **`409` immediately** (before answering); `Jump to Topic A` selects Topic A; passing Topic A clears wall (`STU16-GAP-04`) |
| Free student opens Hermes chat after using 4 turns today | **Entitlement (P1)** | Pill shows **`1 of 5 turns left`**; 5th turn succeeds; 6th returns `429` with Free cap + Upgrade CTA; refresh keeps `0 of 5` (`STU16-GAP-02`) |
| Premium student (own or parent's active plan) chats | **Entitlement** | Pill shows `50` daily cap; `GET /entitlements` `source` reflects `student` or `parent` |
| Two concurrent chat requests at `cap - 1` turns | **Concurrency** | At most 1 succeeds; `chat_turns` never exceeds `cap` (`STU16-GAP-07`) |
| Select `Tamil` in old build vs. updated language dropdown | **Language regression** | Dropdown only offers `English`, `Hindi`, `Marathi`, `Hinglish`; API `language` matches requested code (`STU16-GAP-05`) |
| Select micro-topic `Entropy` and ask *"Give me a hint"* | **Prompt grounding** | Prompt includes `Entropy` micro-topic context; reply stays Socratic (no final numerical answer) (`STU16-GAP-07`) |
| Parent JWT calls `POST /api/hermes/chat`, `POST /quiz/submit`, or `POST /sessions/{id}/end` | **RBAC** | `403 Forbidden`; student state unchanged (`STU16-GAP-07`) |
| Student A calls `GET /api/hermes/sessions/{Student B session}/messages` or `POST /quiz/submit` with B's `attempt_id` | **Ownership** | `404` (session) / `403` (attempt); no cross-student data returned |
| Send message → refresh browser / re-login on another device | **Persistence** | Past session appears in history; messages reload from `hermes_messages`; `New Chat` ends old session and rolls up `hermes_memory` (`STU16-GAP-06`) |
| Quiz with LaTeX integral + NAT numerical question | **Rendering / Input** | Integral renders via `LatexRenderer` (not stripped text); NAT numeric input submits `numericalValue` and grades correctly (`STU16-GAP-04`) |
| Submit same `attempt_id` twice concurrently | **Idempotency** | Second call returns stored `result`; `consecutive_passes` and XP awarded **once** (`STU16-GAP-04`) |
| Quiz expires (>30 min) before submit | **Boundary** | `410 Gone` → UI prompts to start a fresh quiz |
| `HERMES_MOCK=true` chat | **Mock honesty** | Response displays `⚠ DEMO MODE` badge (`mock: true`); no fabricated claim of live AI (`STU16-GAP-10`) |
| Live Gemini key missing / provider error | **AI failure** | `503` shown with Retry; user message preserved for retry; turn not consumed |
| Topic load failure → tap `Retry` in drawer | **UI regression** | Actually re-invokes `loadTopics()` (`STU16-GAP-10`) |
| `GET /api/hermes/topics` with 300 in-scope topics | **Performance** | Uses batched read (not 300 sequential `.get()` calls) (`STU16-GAP-08`) |
| Phone 360×800 & tablet 1024×768 | **Responsive / a11y** | Drawer on phone, 3-pane on tablet; ≥48 dp targets; new reply announced once |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU16-GAP-03 (P0/P1 — Mastery quizzes sample random questions from the entire dataset):**
   - **Evidence:** `micro_topic_service.py:130` generates `micro_topic_id = "mt_" + sha1(f"{subject}|{name}")[:12]`. `mastery_quiz_service._sample_questions` (`lines 43-62`) tests `topic_key = micro_topic_id.lower()` as a substring of `f"{q['topic']} {q['chapter']} {q['subject']} {q['id']}".lower()`. A SHA1 hash never matches; `subject_hint = "mt"` also matches nothing, so execution hits `selected = pool` (`line 59`) — the entire cross-subject PYQ dataset.
   - **Impact:** Every Mastery Gate Quiz tests random questions unrelated to the chosen micro-topic (or even subject), yet passing twice marks that micro-topic `MASTERED` and increments syllabus completion.
2. **STU16-GAP-01 (P1 — Flutter & Web quiz UI dead-ends after the first graded attempt):**
   - **Evidence:** `hermes_mentor_page.dart:623-657` renders `Start 5-question mastery quiz` only in the `else` (idle) branch; `quizPhase == graded` has no retake button. `StudentMentor.tsx` has the same single-attempt flow. `PASSES_FOR_MASTERY = 2` (`micro_topic_service.py:44`).
   - **Impact:** Students cannot earn `MASTERED` in a single visit without navigating away and back.
3. **STU16-GAP-02 (P1 — Flutter chat cap hardcoded to 50 and reset to 0 on refresh):**
   - **Evidence:** `mentor_controller.dart:60-61` initializes `turnsUsed = 0, dailyCap = 50` and increments locally (`line 276`); neither `/api/hermes/today` nor `/api/hermes/entitlements` is called. Free cap is `5` (`feature_gating_service.py:40`).
   - **Impact:** Free students see `50 turns left` and unexpectedly hit `429` on turn 6; refresh resets the counter to 0.
4. **STU16-GAP-04 (P2 — Quiz sampling/wall/rendering/state gaps):**
   - **Evidence:** `issue_quiz` (`mastery_quiz_service.py:78`) omits the Concept Wall check (only `record_quiz_attempt` checks at submit time, `micro_topic_service.py:288-308`); `submit_quiz` `graded` check-and-set (`lines 119-173`) is non-transactional and omits `consecutive_passes`/`events` from `result`; Flutter `hermes_mentor_page.dart:586, 600` strips HTML instead of rendering LaTeX, `mentor_remote_data_source.dart:116` only sends `selectedOption` (no NAT), `state.quizResult` is never set (dead block `lines 671-719`), and `submitQuizAnswers` skips `loadProgress()` (`mentor_controller.dart:401`).
   - **Impact:** Blocked students waste a quiz attempt before seeing `409`; concurrent submits double-count passes/XP; math is unreadable; NAT questions are unanswerable; wall/progress banners go stale.
5. **STU16-GAP-05 (P2 — 11 languages offered in Flutter vs. 4 supported by backend):**
   - **Evidence:** `kMentorLanguages` (`mentor_controller.dart:11-23`) includes `ta, te, pa, bn, gu, kn, ml`; `SUPPORTED_LANGUAGES` (`hermes_models.py:15-20`) only has `en, hi, mr, hinglish`; `resolve_language` coerces unknown codes to `en` (`hermes_agent_service.py:136-138`).
   - **Impact:** Students selecting 7 of the 11 languages silently receive English responses.
6. **STU16-GAP-06 (P2 — Flutter never loads session history or ends sessions):**
   - **Evidence:** `MentorController` never calls `GET /api/hermes/sessions`, `GET /sessions/{id}/messages`, or `POST /sessions/{id}/end`; `sessionId`/`messages` are memory-only.
   - **Impact:** Chat history disappears on refresh/re-login; sessions stay `active` indefinitely and memory rollup only fires at the 10-message boundary.
7. **STU16-GAP-07 (P2 — Backend chat grounding, cap race, parent-language coupling & `/end` RBAC):**
   - **Evidence:** `build_chat_prompt` (`hermes_agent_service.py:83-123`) ignores `micro_topic_id` (stored only at `line 377`); `resolve_language` reads `parents/{parent_id}/preferences/settings.language` (`lines 140-152`); `_check_daily_cap` + `Increment(1)` (`lines 223-241, 394-398`) is non-atomic and hardcodes `"50 turns a day"` in the `429` string; `POST /sessions/{id}/end` (`hermes_router.py:222-230`) allows parents; RAG/vector search is intentionally unused (`lines 19-21`).
   - **Impact:** Selected topic doesn't steer the AI; student chat language is tied to parent briefing settings; concurrent requests bypass the cap; parents can terminate student sessions.
8. **STU16-GAP-08 (P2 — N+1 Firestore reads & event-loop blocking in chat):**
   - **Evidence:** `list_topics` and `get_progress` call `get_student_state` (one `.get()` per topic) in a loop (`micro_topic_service.py:223, 242`); `async def chat` performs synchronous Firestore reads/writes and a synchronous Gemini `rollup_memory` every 10 turns (`hermes_agent_service.py:329-402`).
   - **Impact:** Hundreds of sequential Firestore reads per screen load; event-loop stalls during chat/memory compression.
9. **STU16-GAP-09 (P2 — Duplicate SSE Doubt Solver tab repeats `STU12-GAP-01`):**
   - **Evidence:** `mentor_remote_data_source.dart:133-144` maps `SseEvent` into `DoubtSseChunkDto(id: '', stage, delta)` dropping `error`; `hermes_mentor_page.dart:527-535` prints `Stream complete — [DONE]` after errors; `streamDoubtSolution` defaults `exam = 'jee_main'`.
   - **Impact:** Provider failures in the Mentor's Doubt Solver tab appear as successful completions; wrong exam context for NEET students.
10. **STU16-GAP-10 (P3 — No-op drawer Retry, dropped `mock` badge, ignored `?exam=`, UTC vs. IST):**
    - **Evidence:** `hermes_mentor_page.dart:171` has `onRetry: () {}`; `MentorChatResponseDto` (`mentor_dtos.dart:134-141`) omits `mock`; `list_topics` (`hermes_router.py:306`) ignores `?exam=`; `today_ist()` (`hermes_router.py:148-150`) uses server-local/UTC date while chat uses UTC (`hermes_agent_service.py:328`).
    - **Impact:** Broken retry button; mock responses indistinguishable from live AI in Flutter; daily cap resets at UTC midnight (05:30 IST).

### Recommendations (Not Confirmed Bugs)
- Keep the explicit non-RAG design if intentional for cost control, but document in product copy that Hermes relies on syllabus-bounded model knowledge rather than retrieved NCERT passages; if NCERT line-by-line grounding is later required, introduce it as a separately gated enhancement.
- Batch `micro_states/{child_id}/topics` reads via `db.get_all(refs)` (or store the per-student state map in a single document for small syllabi) to reduce Firestore read latency and cost.
- Surface `QuizAttemptResult` transition fields directly in `MasteryQuizSubmitResponse` so both web and Flutter can render consecutive-pass progress and wall events from one response.
