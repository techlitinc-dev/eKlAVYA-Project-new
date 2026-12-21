# Student Module — AI Hub (Doubt Solver, Snap & Solve Entry & AI Tools)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student AI Hub (Text Doubt Solver with SSE Streaming, Explanation Modes & Snap & Solve Entry) |
| **Persona** | Student |
| **Module ID** | `STU-12` |
| **Priority** | **P1** |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-04` (`04_STUDENT_ACADEMIC_PROFILE.md` — exam scope), `STU-03` (language preference); detailed OCR capture spec in `STU-13` (`13_STUDENT_SNAP_AND_SOLVE.md`); related `STU-16` (Hermes Mentor), `STU-17` (Rank & Cutoffs), `STU-18` (Premium) |
| **Current implementation status** | **Backend:** Fully implemented (`/api/ai-hub/chat/stream` SSE with typed `stage: "error"` events + `503` preflight; `/vision/ocr`; `/qa/generate-similar-questions`; `/rank/predict`; `/colleges/cutoffs`) · **Web:** Integrated into `StudentMentor.tsx` tabs · **Flutter:** **Partially implemented** (`AiHubPage` + `AiHubController` + `SseClient` + `ImagePickerGateway` work, but **SSE `stage: "error"` events drop the `error` message and end as `done`** (`STU12-GAP-01`, P1), **`exam = 'jee_main'` & `language = 'en'` hardcoded** (`STU12-GAP-02`), **cursor jump in OCR text sync** (`STU12-GAP-03`), **no conversation continuity**) |
| **Source files analysed** | `Backend/routers/sathee_ai_router.py`, `Backend/services/{ai_hub_admissions_service,ai_contract}.py`, `Backend/models/marks_sathee_models.py`, `Frontend_Website/src/pages/student/StudentMentor.tsx`, `Android_App/lib/features/ai_hub/presentation/{pages/ai_hub_page.dart,controllers/ai_hub_controller.dart,providers/ai_hub_providers.dart}`, `Android_App/lib/features/ai_hub/data/{datasources/{ai_hub_remote_data_source,image_picker_gateway}.dart,dtos/ai_hub_dtos.dart}`, `Android_App/lib/core/network/sse_client.dart` |

---

## B. Module Purpose

- **Why it exists:** Gives students a dedicated AI problem-solving workspace outside the syllabus-tree chat — paste or type any JEE/NEET doubt (or scan it via Snap & Solve), choose **Step-by-Step** or **Socratic Hint** mode, and watch a staged, token-by-token explanation stream in real time.
- **Problem it solves:** Handles ad-hoc doubts that aren't tied to a single micro-topic node, with genuine Gemini streaming, provider preflight checks, cancellation, and honest error reporting.
- **Who uses it:** Authenticated students (Free and Premium).
- **Expected outcome:** Students receive grounded, streamed explanations in their chosen language and exam context, can cancel mid-stream, and see explicit error messages (never silent blank "Done" states) when the AI provider fails.

---

## C. Existing Application Analysis

### C.1 Backend (`sathee_ai_router.py`, `ai_hub_admissions_service.py`)
- **`POST /api/ai-hub/chat/stream`** (`sathee_ai_router.py:105-136`):
  - Auth: `_principal_from_authorization(authorization)` (Student / Parent / Admin JWT).
  - **Preflight:** Calls `require_provider(mock=AI_HUB_MOCK)` **before** creating `StreamingResponse` — returns **`503`** if live provider is required but unconfigured.
  - Headers: `media_type="text/event-stream"`, `Cache-Control: no-cache`, `Connection: keep-alive`, `X-Accel-Buffering: no`.
- **SSE event format (`ai_hub_admissions_service.py:408-502`):**
  - Every event is `data: {json}\n\n`, terminated by `data: [DONE]\n\n`.
  - Stages:
    1. `{"id": "msg_...", "stage": "analyzing", "delta": ""}`
    2. `{"id": "msg_...", "stage": "reasoning", "delta": "<chunk>"}` (as provider tokens arrive)
    3. `{"id": "msg_...", "stage": "solution", "delta": "<chunk>"}`
    4. `data: [DONE]`
  - **Error events:** `{"id": "msg_...", "stage": "error", "error": "<message>"}` followed by `data: [DONE]` — used for empty query (line 421), unconfigured provider (line 436), or Gemini failure (line 501: *"The AI solver could not generate a solution right now. Please try again in a moment."*).
  - Mock mode explicitly prefixes `[MOCK solver] HERMES_MOCK=true...`.
  - Mode instruction: `socratic_hint` ends with a single guiding question without revealing the answer; otherwise ends with the complete final answer and a brief check.
- **Related AI Hub endpoints:**
  - `POST /api/ai-hub/vision/ocr` (multipart `image`, `detectMath`, `language`, `textHint` — detailed in `STU-13`).
  - `POST /api/ai-hub/qa/generate-similar-questions` (**Premium** `ai_similar_questions`, `STU-07`).
  - `POST /api/ai-hub/rank/predict` (**Premium** `ai_rank_prediction`, `STU-17`).
  - `GET /api/ai-hub/colleges/cutoffs` (Free, `STU-17`).

### C.2 Existing Flutter Implementation
- **Screen (`ai_hub_page.dart`, `/child/ai-hub`):**
  - `AppBar` titled `AI Doubt Hub`.
  - `SegmentedButton<int>`: `Snap & Solve` (tab 0) | `Text Doubt` (tab 1).
  - Shared bottom section: Explanation mode selector (`Step-by-Step` vs `Socratic Hint`), Subject selector, stream trigger/stop button, and SSE response viewer with `LatexRenderer`.
- **Controller (`ai_hub_controller.dart`):**
  - `ExplanationMode { socraticHint ('socratic_hint'), stepByStep ('step_by_step') }`.
  - `SseStreamStatus { idle, analyzing, reasoning, solution, done, error }`.
  - `effectiveQuery`: `editableText` (OCR tab) or `textDoubtInput` (Text tab).
  - `startExplanation()` cancels prior `_subscription`, resets `streamBuffer`, and listens to `repository.streamExplanation(...)`:
    - Maps `'analyzing'`, `'reasoning'`, `'solution'`; appends `event.delta`.
    - `onError` → `SseStreamStatus.error` + `err.toString()`.
    - `onDone` → **`SseStreamStatus.done`**.
  - `stopExplanation()` cancels subscription and marks `done`; `dispose()` cancels subscription.
- **SSE parser (`core/network/sse_client.dart`):**
  - POSTs with `ResponseType.stream` and `Accept: text/event-stream`.
  - UTF-8 decodes chunks with carry-over line buffering; parses `data:` lines; returns on `[DONE]`.
  - **Drops `error` field:** `SseEvent` only carries `{stage, delta}` (`lines 50-54`); `stage == 'error'` falls into `_ => state.streamStatus` in `AiHubController`, and `[DONE]` triggers `onDone` → **`done`** with empty/partial text and `streamError == null` (`STU12-GAP-01`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Text Doubt Input | Type/paste a question in any subject | Switch to `Text Doubt` tab, type query | Non-empty query enables Explain button | Fully implemented | `StreamingDoubtRequest.query` | Student JWT | — |
| Snap & Solve Entry | Camera/gallery capture → OCR → editable text | Switch to `Snap & Solve` tab | Extracted LaTeX text placed in editable field before streaming | Fully implemented on Android / Broken on iOS | `POST /api/ai-hub/vision/ocr` | Student JWT | iOS plist keys missing (`STU-13` / GAP-05); cursor jump (STU12-GAP-03) |
| Explanation Modes | `step_by_step` (full solution) vs `socratic_hint` (guiding question) | Toggle mode chips | Prompt instructs Gemini accordingly | Fully implemented | `StreamingDoubtRequest.mode` | Student JWT | — |
| Subject & Exam Context | Ground answer in subject, exam & language | Pick subject; exam/language from profile | Uses student's actual exam & language | **Partially implemented** | `StreamingDoubtRequest.{subject,exam,language}` | Student JWT | `exam = 'jee_main'` & `language = 'en'` hardcoded (`ai_hub_remote_data_source.dart:20-21`) |
| Staged SSE Streaming | Real-time `analyzing → reasoning → solution` tokens | Tap Explain | Tokens append live with stage indicator | Fully implemented | `POST /api/ai-hub/chat/stream` | Student JWT | — |
| Cancel / Stop Stream | Stop generation mid-stream | Tap Stop | Cancels subscription; backend cancels between chunks | Fully implemented | Client disconnect + `CancelledError` | Student JWT | Stopped state labeled `done` (indistinguishable from full completion) |
| Stream Error Surfacing | Show typed SSE `error` events | Provider fails mid-stream | Show `error` message + Retry | **Broken (P1)** | `stage: "error"` + `error` field | Student JWT | `SseClient` drops `error` field → blank/partial `done` (STU12-GAP-01) |
| Provider Preflight | Reject unconfigured provider before stream | Tap Explain when backend unconfigured | `503` before headers → error banner | Fully implemented | `require_provider` (`503`) | Student JWT | — |
| Conversation Continuity | Follow-up questions in same doubt thread | Ask follow-up | Sends `conversationId` to retain context | **Not implemented (Flutter)** | `StreamingDoubtRequest.conversationId` | Student JWT | `conversationId` never sent or stored |
| Related AI Tools | Similar Questions (Premium), Rank Predictor (Premium), Cutoffs (Free) | Navigate to PYQ / Exam Tools | Gated by `entitlementsProvider` | Covered in `STU-07` & `STU-17` | `/qa/generate-similar-questions`, `/rank/predict`, `/colleges/cutoffs` | Premium for Similar/Rank | — |

---

## E. Screen-by-Screen Documentation

### E.1 `AiHubPage` (`/child/ai-hub`)
1. **Screen name & purpose:** `AiHubPage` (`AI Doubt Hub`) — unified workspace for Snap & Solve OCR and Text Doubt streaming.
2. **Entry point:** `ChildShellPage` → `More` sheet → `AI Hub`; also linked from `ChildDashboardPage` quick actions.
3. **Navigation destinations:**
   - Back → `/child/dashboard`.
   - `Continue in Hermes Mentor` (proposed) → `/child/mentor` with query pre-filled (`STU-16`).
   - Premium lock (on Similar/Rank shortcuts) → `/child/subscription` (`STU-18`).
4. **UI layout:**
   - `AppBar`: `AI Doubt Hub`.
   - `SegmentedButton`: `Snap & Solve` | `Text Doubt`.
   - Input pane:
     - *Snap & Solve:* image preview + Camera/Gallery buttons + `Extract Text` + editable OCR text field (`STU-13`).
     - *Text Doubt:* multiline `GlassTextField` (`maxLines: 5`, LaTeX `$...$` supported).
   - Controls card:
     - Subject chips (`Physics`, `Chemistry`, `Mathematics`, `Biology` — filtered to student's scope).
     - Mode selector (`Step-by-Step` | `Socratic Hint`).
     - Primary `Explain Doubt` button (disabled when `effectiveQuery.isEmpty || isStreaming`) / `Stop` button while streaming.
   - Stream viewer card:
     - Stage pill (`Analyzing…`, `Reasoning…`, `Writing solution…`, `Completed`, `Stopped`, `Error`).
     - Streaming `LatexRenderer` content (`streamBuffer`) + blinking cursor while active.
     - `Copy`, `Ask Follow-up` (proposed), `Clear` actions when finished.
5. **Buttons & actions:** Tab switch, Camera/Gallery, Extract Text, Subject chip, Mode toggle, Explain, Stop, Retry, Copy, Clear.
6. **Forms & validation:**
   - Query trimmed; empty → Explain disabled (backend also emits `stage: "error"` on empty query).
   - OCR editable text must be non-empty before streaming.
7. **Loading state:** `isExtractingOcr` spinner on OCR; `analyzing` shimmer before first token arrives.
8. **Empty state:** Initial placeholder (*"Type a question or snap a photo to get a step-by-step explanation."*).
9. **Error state:**
   - `ocrError` banner with retry.
   - HTTP `503` preflight or Dio error → `ErrorState` banner.
   - **SSE `stage: "error"` event (fix required):** Surface the event's `error` string in `streamError` and set `SseStreamStatus.error` (not `done`).
   - Mid-stream disconnect without `[DONE]` → mark `error` (*"Response interrupted — tap to retry"*), keeping partial text.
10. **Success state:** `[DONE]` after `solution` chunks → `Completed` pill + Copy/Follow-up actions.
11. **Responsive & accessibility:**
    - Phone: single scrollable column; input collapses above stream viewer.
    - Tablet (`≥900dp`, proposed): two-pane (input & controls on left 40%, streamed answer on right 60%).
    - Semantics: stage pill `liveRegion` announces stage changes (not every token); Stop button ≥48dp; LaTeX scrolls horizontally if wide.
12. **API calls triggered:** `POST /api/ai-hub/vision/ocr` (Snap tab); `POST /api/ai-hub/chat/stream` (SSE).
13. **Permissions:** Student JWT; pass `exam` from `todayProvider.examScope.first` and `language` from `studentPreferencesProvider`.

### E.2 `SseClient` & `AiHubController` Contract (Core Fix Specification)
- **Extend `SseEvent`:** Add `final String? error; final String? id;` and parse `decoded['error']?.toString()` and `decoded['id']?.toString()`.
- **Handle `stage == 'error'` in `AiHubController`:**
  - Set `streamStatus = SseStreamStatus.error` and `streamError = event.error ?? 'AI solver failed. Please retry.'`.
  - Set a `_sawTerminalError` flag so the subsequent `[DONE]` / `onDone` does **not** overwrite `error` with `done`.
- **Distinguish user Stop from Completed:** Add `SseStreamStatus.stopped` (or `wasCancelled` flag) so tapping Stop shows *"Stopped by you"* rather than *"Completed"*.
- **Preserve cursor on OCR sync:** In `AiHubPage`, only assign `_ocrTextController.value` when text actually differs and preserve `TextSelection.collapsed(offset: newText.length)`.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/ai-hub/chat/stream` | Student JWT (`Authorization: Bearer <token>`) | `StreamingDoubtRequest { query*, subject*, exam*, language*, conversationId?, mode: "socratic_hint"\|"step_by_step" }` | `200 text/event-stream` (`data: {"id","stage","delta"}\n\n` … `data: [DONE]`) | **`503` preflight** (provider unconfigured), `401`, `422`; in-stream `stage: "error"` + `error` field | `AiHubPage` | `503`/Dio error → banner; `stage: "error"` → `streamError` + `error` state (never silent `done`) |
| `POST` | `/api/ai-hub/vision/ocr` | Student JWT | Multipart: `image`*, `detectMath=true`, `language`, `textHint?` | `200 OCRResponse` (`ocrText`, `confidence`, `hasEquations`, `detectedSubject`, …) | `401`, `422` (no/small/invalid image) | `AiHubPage` (Snap tab) | Show OCR error; keep selected image for retry |
| `POST` | `/api/ai-hub/qa/generate-similar-questions` | Student JWT (**Premium**) | `{ questionText?/questionId?, subject*, difficulty, count }` | `200 GenerateSimilarQuestionsResponse` | `403` (Free), `503` | PYQ / AI Hub shortcut | `403` → Upgrade CTA (`STU-18`) |
| `POST` | `/api/ai-hub/rank/predict` | Student JWT (**Premium**) | `RankPredictRequest` | `200 RankPredictResponse` | `403` (Free), `503` | `ExamToolsPage` (`STU-17`) | `403` → Upgrade CTA |
| `GET` | `/api/ai-hub/colleges/cutoffs` | Student JWT | `collegeId?`, `exam?`, `category`, `studentAir?`, `studentPercentile?` | `200` cutoffs map | `401`, `422` | `ExamToolsPage` (`STU-17`) | Retry |

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant UI as AiHubPage
    participant C as AiHubController
    participant SSE as SseClient (Dio stream)
    participant API as FastAPI /api/ai-hub/chat/stream
    participant G as Gemini API
    S->>UI: Enter doubt / confirm OCR text + mode + subject
    S->>UI: Tap "Explain Doubt"
    UI->>C: startExplanation()
    C->>SSE: POST /api/ai-hub/chat/stream { query, subject, exam, language, mode }
    alt Provider unconfigured
        API-->>SSE: 503 JSON (before headers)
        SSE-->>C: DioException(503)
        C-->>UI: streamStatus = error + message
    else Stream accepted
        API-->>SSE: data: {stage: "analyzing"}
        API->>G: Stream Socratic / Step-by-Step prompt
        loop Provider chunks
            G-->>API: token chunk
            API-->>SSE: data: {stage: "reasoning"|"solution", delta}
            SSE-->>C: SseEvent(stage, delta)
            C-->>UI: Append to streamBuffer + update stage pill
        end
        alt Provider fails mid-stream
            API-->>SSE: data: {stage: "error", error: "..."} + [DONE]
            SSE-->>C: SseEvent(stage="error", error="...") [FIX REQUIRED]
            C-->>UI: streamStatus = error (NOT overwritten by onDone)
        else Success
            API-->>SSE: data: [DONE]
            SSE-->>C: onDone
            C-->>UI: streamStatus = done
        end
    end
    Note over S,C: Tapping "Stop" cancels subscription -> status = stopped
```

---

## G. Database Documentation

- **Stateless stream:** `POST /api/ai-hub/chat/stream` does **not** persist a Firestore document in `ai_hub_admissions_service.py` (it streams Gemini chunks directly and honors `asyncio.CancelledError` on disconnect). Conversation memory across app restarts is **not** stored for AI Hub (unlike `hermes_sessions` / `hermes_messages` used by `STU-16`).
- **Related collections (for adjacent AI Hub tools):**
  - `hermes_usage` — meters `ai_similar_questions` and `ai_rank_prediction` calls (`services/ai_contract.py`).
  - `error_notebook`, `pyq_attempts`, `smart_notebooks` — written when saving/streaming from PYQ practice (`STU-07` / `STU-14`).
- **Local device state:** `AiHubState` holds `selectedImagePath`, `ocrResult`, `editableText`, `textDoubtInput`, `streamBuffer` in memory only; image files come from `image_picker` cache. No tokens or answer keys are stored.

---

## H. Flutter Implementation Specification (No Code)

- **Fix `SseClient` (`core/network/sse_client.dart`):**
  - Add `error` and `id` fields to `SseEvent`; parse `decoded['error']` and `decoded['id']`.
  - Handle `\r\n` line endings (`line.trim()` already handles `\r`).
- **Fix `AiHubController` (`ai_hub_controller.dart`):**
  - Track `_sawErrorEvent` and `_stoppedByUser`; in the listener, on `event.stage == 'error'` set `_sawErrorEvent = true`, `streamStatus = error`, `streamError = event.error`.
  - In `onDone`, only set `done` if `!_sawErrorEvent && !_stoppedByUser`.
  - Pass `exam` and `language` from providers into `streamExplanation` instead of hardcoded `'jee_main'` / `'en'`.
- **Fix `AiHubPage` text sync:** Update `_ocrTextController.value` only when `text` changes, preserving selection at end of text.
- **Optional follow-up continuity:** Generate a client UUID `conversationId` per doubt thread and include it in `StreamingDoubtRequest` so multi-turn context can be supported without new endpoints.
- **Deep-link from Snap & Solve:** Detailed camera/gallery/OCR validation lives in `STU-13`; reuse `ImagePickerGateway` and `extractText()` as-is.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Extend `SseEvent` + `SseClient` to parse `error` and `id` fields | `stage: "error"` events carry their message to listeners | `STU-01` |
| 2 | Handle `stage == 'error'` + `_sawErrorEvent` guard in `AiHubController` so `onDone` never masks errors | Mid-stream Gemini failures display the real error + Retry instead of blank `done` | Step 1 |
| 3 | Add `SseStreamStatus.stopped` for user-initiated Stop | Clear distinction between Completed, Stopped, and Error | Step 2 |
| 4 | Wire `exam` (from `todayProvider.examScope`) & `language` (from `studentPreferencesProvider`) into `streamExplanation` | Prompts use the student's real exam & language | `STU-03`, `STU-04` |
| 5 | Fix `_ocrTextController` sync in `AiHubPage.build` to preserve cursor selection | Typing/editing OCR text no longer jumps cursor to start | Step 1 |
| 6 | Add `conversationId` per doubt thread + `Ask Follow-up` input | Multi-turn doubt clarification in one session | Step 4 |
| 7 | Add `Continue in Hermes Mentor` handoff carrying query text | Seamless escalation to syllabus-aware chat (`STU-16`) | `STU-16` |
| 8 | Add tablet two-pane layout (input left, stream right) & stage-only semantics announcements | Accessible, responsive AI workspace | Phase 5 theme |
| 9 | Apply Light Lavender Luxury theme & markdown/LaTeX stream rendering | Visual parity with web; smooth token appends | Phase 5 theme |
| 10 | Execute SSE parser, mid-stream error, 503 preflight, cancel & E2E tests (§J) | All §J criteria pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Text Doubt with `step_by_step` mode | Positive | Streams `analyzing → reasoning → solution` tokens; `[DONE]` → `Completed` |
| Text Doubt with `socratic_hint` mode | Positive | Sends `mode: "socratic_hint"`; response ends with guiding question |
| NEET student with Hindi language preference opens AI Hub | Context | Request sends `exam: "neet"` and `language: "hi"` (not hardcoded `jee_main`/`en`) |
| Mid-stream Gemini failure (`stage: "error"` + `[DONE]`) | Regression (P1) | UI shows *"The AI solver could not generate a solution right now…"* + Retry — **never** blank `done` |
| Empty query (`stage: "error"`) | Negative | Explain disabled client-side; if sent, `error` message surfaced |
| Backend provider unconfigured (`503` before headers) | API failure | Error banner shown immediately; no fake stream |
| Tap Stop mid-stream | Cancellation | Subscription cancelled; status shows `Stopped` (not `Completed`); backend cancels |
| Chunk split mid-UTF-8 / mid-JSON line | Parser robustness | Carry-over buffer reassembles event without dropping tokens |
| Edit OCR text after extraction | Cursor regression | Cursor stays at edit position instead of jumping to offset 0 |
| Ask Follow-up with same `conversationId` | Continuity | Follow-up request includes `conversationId` and retains context |
| Free vs Premium adjacent tools (Similar / Rank) | Premium gate | `403` routes to `/child/subscription` Upgrade card |
| Phone 360×800 & tablet 1024×768 | Responsive / a11y | Single column on phone, two-pane on tablet; stage changes announced without per-token spam |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU12-GAP-01 (P1 — SSE `error` events silently swallowed):**
   - **Evidence:** Backend emits `{"stage": "error", "error": "..."}` (`ai_hub_admissions_service.py:421,436,501`), but `SseClient` (`core/network/sse_client.dart:50-54`) only extracts `stage` and `delta`, and `AiHubController` (`ai_hub_controller.dart:187-206`) ignores `'error'` stage and sets `done` in `onDone`.
   - **Impact:** Provider failures after headers (or unconfigured provider inside generator) produce a blank/partial answer labeled `done` with `streamError == null`.
2. **STU12-GAP-02 (P2 — hardcoded exam & language):** `ai_hub_remote_data_source.dart:20-21` defaults `exam = 'jee_main'` and `language = 'en'`, ignoring the student's actual `exam_scope` and language preference.
3. **STU12-GAP-03 (P3 — cursor reset on OCR sync):** `ai_hub_page.dart:44-46` assigns `_ocrTextController.text = state.editableText` during `build()` without preserving `selection`.
4. **STU12-GAP-04 (P2 — no conversation continuity):** `StreamingDoubtRequest.conversationId` exists in the backend model but is never sent by Flutter (`ai_hub_remote_data_source.dart:64-70`).
5. **STU12-GAP-05 (P1, iOS):** Snap & Solve tab crashes on iOS camera/photo access until `Info.plist` usage keys are added (`GAP-05`; detailed in `STU-13`).

### Recommendations (Not Confirmed Bugs)
- Keep `SseClient` generic (parse all JSON fields or expose `Map<String, dynamic>` payload) so future SSE event types (`usage`, `citations`, `conversation_id`) don't require parser changes.
- Use `SseStreamStatus.stopped` for user cancellation so analytics and UI never confuse a partial stopped answer with a complete solution.
