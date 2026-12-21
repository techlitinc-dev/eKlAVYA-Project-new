# SHR-09 — Shared AI Integration (Gemini, Hermes, AI Hub & Analytics)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-09` |
| **Module Name** | Shared Gemini Client, AI Execution Contract, Hermes Socratic Mentor, AI Hub, Predictions & Usage Metering |
| **Persona** | **Shared** — Student (Hermes chat/quizzes, Snap & Solve, AI Hub, score/rank estimates, study plans), Parent (`Weekly Report & Daily Parent Briefings`, AI Insights), SuperAdmin (AI governance config, SOUL prompt, health — `ADM-13`) |
| **Priority** | **P1** (**model default drift `gemini-2.5-flash-lite` vs `gemini-3.5-flash-lite` → `404` on newer keys** `ADM13-GAP-03`; **dead AI governance config** `ADM13-GAP-01`; **Hermes cap race & misleading Premium cap copy** `SHR09-GAP-01`; **Flutter SSE drops `stage:"error"`** `SHR04-GAP-03`; **3 independent mock flags** `SHR09-GAP-02`; **silent deterministic schedule fallback** `STU15-GAP-05`) |
| **Dependencies** | `SHR-06` (`SUBSCRIPTION_AND_ENTITLEMENTS.md` — `FeatureGatingService`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md` — SSE/timeouts), `SHR-04` (`ERROR_HANDLING.md`), `SHR-08` (`FILE_UPLOAD_AND_STORAGE.md` — Vision OCR); persona modules `STU-12`, `STU-13`, `STU-15`, `STU-16`, `STU-17`, `PAR-08`, `PAR-11`, `ADM-13` |
| **Current implementation status** | **Backend: Partially implemented.** Uses `google-generativeai` (`utils/gemini_client.py`) with `GOOGLE_API_KEY`, 30s timeout, and 3-attempt backoff. `ai_contract.py` standardizes `AIProviderUnavailableError → 503`, `mock` labeling, `statistical_estimate` disclaimers, and `hermes_usage` metering. **Defects:** model default drift across services; 4 independent mock flags; dead `system_config` AI knobs; non-atomic UTC daily chat cap with Premium-misleading `429` copy; silent schedule fallback. **Web & Flutter:** Rich Hermes/AI Hub screens exist; Flutter drops SSE `stage:"error"` frames (`SHR04-GAP-03`) and lacks Voice TTS (`GAP-09`) |
| **Source files analysed** | `Backend/utils/gemini_client.py`, `Backend/services/{ai_contract,hermes_agent_service,hermes_summary_service,ai_hub_admissions_service,gemini_analytics_service,feature_gating_service}.py`, `Backend/routers/{hermes_router,sathee_ai_router,ai_features_router,superadmin_router}.py`, `Backend/core/config.py:138, 210, 230`, `Backend/.env.example:8-19`, `Frontend_Website/src/pages/{student/StudentMentor,student/StudentRevisionAndTools,ParentPortal}.tsx`, `Frontend_Website/src/lib/sse.ts`, `Android_App/lib/features/{mentor,ai_hub,tools}/` |

---

## B. Module Purpose

- **Why this module exists:** AI features in eKLAVYA share common failure modes, cost controls, safety rules, and UX requirements. This document defines them **once** so every persona module can reference a single contract for:
  1. How FastAPI calls Gemini (model selection, timeouts, retries, JSON extraction).
  2. How identity, exam scope, language, and Premium entitlements are enforced **before** spending tokens.
  3. How mock mode, heuristic estimates, quota exhaustion, and provider outages are labeled honestly.
  4. How Web and Flutter render streaming (SSE), structured JSON, LaTeX math, and error/retry states.
- **Non-negotiable product rules:**
  - **Hermes is a Socratic mentor, not an answer engine** (`SOUL_PROMPT`, `hermes_agent_service.py:63-66`): never hand over numerical final answers unless the student explicitly requests a CBSE board-style marking-scheme answer.
  - **Never fabricate AI output on failure:** provider errors return `503` (or SSE `stage:"error"`) and persist nothing (`GAP-018`/`019`).
  - **Never expose `GOOGLE_API_KEY` or raw provider errors** to Web/Flutter.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Gemini Client & Model Configuration (`Backend/utils/gemini_client.py`)

| Aspect | Verified Implementation | Confirmed Issue |
|---|---|---|
| **SDK & auth** | `google-generativeai` (`import google.generativeai as genai`, `:214`), configured with `GOOGLE_API_KEY` (`:226-250`). Docstrings still say "Vertex AI / Gemini 1.5 Flash" — stale comments | Direct Google AI API key (not Vertex AI service-account auth); `GOOGLE_APPLICATION_CREDENTIALS` is used separately by `vertex_ai_client.py` for embeddings |
| **Model default** | `DEFAULT_MODEL = os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")` (`:61`); `superadmin_router.py:107` also reads `gemini-2.5-flash-lite` | **`ADM13-GAP-03` (P2/P1):** `gemini_analytics_service.py:169` and `core/config.py:230` default to **`gemini-3.5-flash-lite`** because `gemini-2.5-flash-lite` returns `404` for newer API keys (`.env.example:15-18`). Unset `GEMINI_MODEL` splits the app across two models |
| **Generation defaults** | `temperature=0.7`, `top_p=0.9`, `top_k=40`, `max_output_tokens=2048`, `request_timeout=GEMINI_REQUEST_TIMEOUT` (default `30`s) (`:61-69`) | Singleton `_gemini_client_cache` freezes `GEMINI_MODEL` at first initialization — changing `gemini_model` in `system_config` has **no effect** (`ADM13-GAP-01`) |
| **Retries** | `@retry_with_backoff(max_retries=3, delay=1)` (`:96-154`) retries on `"timeout"`, `"temporarily"`, `"unavailable"`, `"503"`, `"429"`, `"deadline"`, `"resource exhausted"` with 1s→2s sleep | **Retries `429` quota errors blindly** up to 3 times before raising `GeminiQuotaExceededError` (`:353-357`), multiplying latency and quota burn (`SHR09-GAP-04`) |
| **JSON extraction** | `_extract_json` (`hermes_agent_service.py:419-430`) strips ```` ```json ```` fences and slices from first `{` to last `}` | Brittle on truncated output (`max_output_tokens` hit) or prose braces; callers catch `JSONDecodeError` → `503` |

### C.2 Four Independent Mock Flags (`SHR09-GAP-02`)

| Flag | Default | Read By | Effect |
|---|---|---|---|
| `HERMES_MOCK` | `"false"` | `hermes_agent_service.py:52`, `hermes_summary_service.py` | Hermes chat returns labeled mock (`mock: true`); daily summary writes `mock: true`; `test_marks_and_sathee_endpoints.py:24` pins `HERMES_MOCK=true` for the whole pytest session |
| `AI_HUB_MOCK` | Import-time alias of `HERMES_MOCK` (`ai_hub_admissions_service.py:41`) | `ai_hub_admissions_service.py:299, 428` | Bound once at module import (monkeypatched in tests); OCR returns `OcrUnreadableError` in mock (`:300`); SSE stream emits `[MOCK solver] HERMES_MOCK=true — deterministic development response...` (`:429`) |
| `USE_MOCK_SERVICES` | `"false"` | `vector_search_router.py:43`, `rag_router.py:53`, `mock_rag_service.py` | Swaps RAG/vector search to `MockRAGService` / `mock_gemini_client` |
| `MOCK_PROVIDERS` | **`"true"`** (`core/config.py:138`) | `/api/v1` providers; `load_settings` requires `false` in prod (`:210`) | v1 OCR/answering/speech/decisions mocks |

### C.3 AI Surface Inventory (Verified Routes & Services)

| AI Surface | Endpoint(s) | Premium Gate (`FeatureGatingService`) | Persistence | Failure & Labeling Behavior |
|---|---|---|---|---|
| **Hermes Socratic Chat** | `POST /api/hermes/chat`; `GET /sessions`, `/sessions/{id}/messages`; `POST /sessions/{id}/end` (`STU16-GAP-07`: Parent can call `/end`) | Chat is **free** for all, capped at `hermes_chat_daily_cap` (5 Free / 50 Premium) | `hermes_sessions`, `hermes_messages` (batched pair + `fs.Increment(1)` on `hermes_usage`), `hermes_memory` rolling summary every 10 turns | `429` at cap (`SHR09-GAP-01`); non-atomic check-then-increment (`SHR09-GAP-03`); returns `mock: bool`, `tokens_used` (approx char-based) |
| **Hermes Mastery Quiz** | `POST /api/hermes/quiz/issue`, `/quiz/submit` (`/quiz/attempt` **deprecated**) | Free (in-scope micro-topics) | Server-issued quiz + graded attempt → updates `topic_mastery` & Concept Walls | Off-topic sampling bug (`STU16-GAP-03`) |
| **Daily Parent/Student Briefing** | `POST /api/hermes/summary/generate/{child_id}`, `GET /api/hermes/summary/{child_id}?audience=parent\|student` | `hermes_daily_summary` (Premium) | `daily_summaries/{child_id}_{date}` (idempotent; dual `student_version` + `parent_version` + `recommended_parent_action` in `en`/`hi`/`mr`) | Quiet days (0 chat turns & 0 quiz attempts) use static localized template with **0 Gemini calls** (`hermes_summary_service.py:103-110`); Gemini outage/invalid JSON → `503`, nothing persisted |
| **Weekly Report & Score Prediction** | `GET /api/hermes/parent/weekly`, `GET /api/hermes/score-prediction` | `hermes_weekly_report`, `hermes_score_prediction` (Premium) | Computed from 7-day Hermes sessions/mastery | Free → `403` (`PAR-08`, `PAR-11`) |
| **AI Hub Vision OCR & SSE Doubt Solver** | `POST /api/ai-hub/vision/ocr`; `POST /api/ai-hub/chat/stream` | Authenticated; SSE preflight `require_provider` → `503` before headers | Ephemeral OCR (`SHR-08`); stream not persisted | Pre-header `503`; mid-stream `stage:"error"` frame (`SHR04-GAP-03`) |
| **Similar Question Generator** | `POST /api/ai-hub/qa/generate-similar-questions` | `ai_similar_questions` (Premium) | Returns generated questions; `meter_usage` (`sathee_ai_router.py:160-161`) | `503` on provider failure — no unrelated template (`GAP-019`) |
| **AI Rank Predictor & Cutoffs** | `POST /api/ai-hub/rank/predict`; `GET /api/ai-hub/colleges/cutoffs` | `ai_rank_prediction` (Premium) | Heuristic calibration from real cutoff datasets | Labeled `estimate_kind: "statistical_estimate"` + `ESTIMATE_DISCLAIMER` (`ai_contract.py:75-90`) |
| **AI Recommendations, Readiness & Mistakes** | `GET /api/ai/recommend/topics/{sid}`, `/recommend/resources/{tid}`, `/readiness/{sid}`, `/analysis/mistakes/{sid}` (`/tutor/ask`, `/tutor/history/{sid}` **deprecated**) | Authenticated student/parent | Reads persisted `analytics_reports` / MARKS state | Volatile/unpersisted MARKS state risk (`PAR18-GAP-03`) |
| **Personalized Study Schedule & Diagnostics** | `/api/schedule/generate`, `/api/diagnostic-test/generate` | Free limits advertised but unenforced (`GAP-08`) | `schedules`, `diagnostic_tests` | **Silent deterministic fallback on Gemini failure** (`STU15-GAP-05`) — mislabels fallback as AI-generated |
| **RAG / Vector Search & Embeddings** | `/api/vector-search/*`, `/embeddings/*` (8 routes) | **None today** (`ADM06-GAP-02` — any JWT allowed) | Local/JSON vector index + Vertex AI embeddings | Deferred/internal-only (`ADM-21` Step 0.4) |

### C.4 Usage Metering & Governance (`ai_contract.py`, `ADM-13`)

- **`meter_usage(student_id, feature, tokens_used)` (`ai_contract.py:93-117`):** Writes `hermes_usage/{student_id}_{UTC_YYYY-MM-DD}` `features.{feature}.{calls, tokens}` via non-transactional `get()` → `set()`, swallowing errors (`:116-117`).
- **Two writers share `hermes_usage` with different schemas:** `hermes_agent_service.py:394-398` writes top-level `chat_turns: Increment(1)`, while `ai_contract.py:108-114` writes nested `features` map — both use UTC date (`:98, 124` and `hermes_agent_service.py:328`), resetting at **05:30 IST** (`SHR09-GAP-05`).
- **SuperAdmin AI Config (`superadmin_router.py:107`, `ADM13-GAP-01`/`04`):** `system_config` exposes 5 of 8 knobs; `SOUL_PROMPT` is hardcoded read-only in `hermes_agent_service.py:63`; runtime services do not read `system_config` AI overrides.

---

## D. Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter |
|---|---|---|---|---|
| Gemini text/JSON generation | **Partially implemented** (`ADM13-GAP-03`, `SHR09-GAP-04`) | `GeminiClient` | N/A | N/A |
| Hermes Socratic chat & memory | **Partially implemented** (`SHR09-GAP-01`/`03`/`05`, `STU16-GAP-07`) | `/api/hermes/chat`, `/sessions*` | `StudentMentor.tsx` | `hermes_mentor_page.dart` |
| Server-graded mastery quizzes | **Partially implemented** (`STU16-GAP-03`) | `/quiz/issue`, `/quiz/submit` | `StudentMentor.tsx` | Hermes quiz UI |
| Daily Briefings (`en`/`hi`/`mr`) | **Partially implemented** (`PAR08-GAP-02`/`04`/`05`) | `/summary/generate`, `/summary/{cid}` | `ParentPortal.tsx` | Free-gate/Voice gaps |
| Weekly Report & Score Prediction | **Partially implemented** | `/parent/weekly`, `/score-prediction` | `ParentPortal.tsx` | AI Weekly missing in Flutter (`PAR08-GAP-05`) |
| Snap & Solve / AI Doubt Solver (SSE) | **Partially implemented** (`SHR04-GAP-03`, `SHR08-GAP-02`) | `/vision/ocr`, `/chat/stream` | `StudentMentor.tsx`, `lib/sse.ts` | `ai_hub_page.dart` (SSE error drop) |
| Similar Questions & Rank Predictor | **Partially implemented** (`PAR18-GAP-05`) | `/qa/generate-similar-questions`, `/rank/predict` | `StudentRevisionAndTools.tsx` | `tools/` pages |
| Personalized Study Schedule | **Partially implemented** (`STU15-GAP-05`) | `/api/schedule/generate` | Schedule pages | Schedule pages |
| Admin AI governance & monitoring | **Broken / inconsistent** (`ADM13-GAP-01`/`02`) | Dead config knobs; env-only probe | `SuperAdminAiSettings.tsx` | Not implemented |

---

## E. AI Execution & Streaming Workflows

### E.1 Governed AI Request Lifecycle (Target Contract)

```mermaid
sequenceDiagram
    autonumber
    actor U as Student / Parent
    participant App as Web / Flutter
    participant BE as FastAPI AI Route
    participant Gate as FeatureGatingService & Usage Ledger
    participant GM as GeminiClient (google-generativeai)
    participant FS as Firestore

    U->>App: Ask Hermes / Solve Doubt / Predict Rank / Generate Briefing
    App->>BE: POST /api/... (Bearer JWT, explicit child_id, X-Request-Id)
    BE->>Gate: 1) Authorize principal → child_id<br/>2) Check entitlement flag (Premium → 403 if Free)<br/>3) Check daily cap atomically (→ 429 with reset time)
    alt Unauthenticated / Wrong family / Free / Cap reached
        Gate-->>App: 401 / 403 / 429 (honest message + Upgrade or reset_at)
    else Allowed
        BE->>BE: require_provider(mock) → 503 if no GOOGLE_API_KEY
        BE->>GM: Prompt (SOUL + exam scope + language + child context)<br/>timeout=30s, max_output_tokens bounded
        alt Live Gemini succeeds
            GM-->>BE: Valid text / JSON (validated against schema)
            BE->>FS: Persist session/summary/usage atomically (mock=false)
            BE-->>App: 200 JSON (or SSE delta... + [DONE])
        else Mock mode enabled
            BE-->>App: 200 {..., mock: true} (UI shows "DEV MOCK" badge)
        else Gemini error / quota / invalid JSON
            GM-->>BE: Timeout / 429 / 503 / JSONDecodeError
            BE->>FS: Persist NOTHING (no partial summary / no canned answer)
            BE-->>App: 503 PROVIDER_UNAVAILABLE (or SSE stage:"error" + [DONE])<br/>or 429 RATE_LIMITED on quota
        end
    end
```

### E.2 Canonical AI Response Metadata & Disclaimers

| Field | Values | UI Requirement |
|---|---|---|
| `mock` | `true` / `false` | When `true`, render a visible **"Development Mock — not live AI"** pill (`GAP-049`) |
| `estimate_kind` | `"statistical_estimate"` (rank/score predictors) | Always show `disclaimer` (`ai_contract.py:75-79`) beneath the number — never claim guaranteed rank |
| `confidence` | `0.0–1.0` (OCR) | Below `0.45`, block auto-solve and ask for a clearer photo (`StudentMentor.tsx:277`) |
| `reset_at` / `retry_after` | UTC/IST timestamp or seconds | Show exact reset time on daily-cap `429` instead of infinite spinner |

---

## F. AI Endpoint Reference (Shared Cross-Persona Summary)

Full field-by-field JSON schemas live in `../01_STUDENT_DOCUMENTATION/12_STUDENT_AI_HUB.md`, `13_STUDENT_SNAP_AND_SOLVE.md`, `15_STUDENT_PERSONALIZED_STUDY_PLAN.md`, `16_STUDENT_HERMES_AI.md`, `17_STUDENT_RANK_PREDICTION.md`, `../02_PARENT_DOCUMENTATION/08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md`, `11_PARENT_AI_INSIGHTS.md`, and `../03_SUPERADMIN_DOCUMENTATION/13_AI_CONFIGURATION_AND_MONITORING.md`. All routes are mounted under `/api` (no `/v1`):

| Method & Path | Auth | Request Essentials | Success Keys | Errors |
|---|---|---|---|---|
| `POST /api/hermes/chat` | Student self / linked Parent | `{message, session_id?, child_id?, micro_topic_id?, language?}` | `200`: `{message_id, session_id, answer, language, tokens_used, mock}` | `401`, `403`, `422`, `429` (daily cap), `503` |
| `POST /api/hermes/quiz/issue` & `/quiz/submit` | Student self (Parent blocked on submit) | Issue: `{child_id?, micro_topic_id?}`; Submit: `{quiz_id, answers[]}` | Server-issued questions (no answer key leak) / graded score & mastery delta | `401`, `403`, `404`, `422`, `503` |
| `POST /api/hermes/summary/generate/{child_id}` & `GET /api/hermes/summary/{child_id}` | Linked Parent / Student self | `date?`, `audience=parent\|student` | `{child_id, date, language, student_version, parent_version, recommended_parent_action, quiet_day, mock}` | `401`, `403` (Free), `404` (not generated yet), `503` |
| `GET /api/hermes/parent/weekly?child_id=...` | Linked Parent (Premium) | `child_id` | 7-day per-day breakdown, quizzes, mastery, attention flags | `401`, `403` (Free / unlinked), `503` |
| `GET /api/hermes/score-prediction?child_id=...` | Student self / linked Parent (Premium) | `child_id` | Statistical marks estimate + `disclaimer` | `401`, `403`, `503` |
| `POST /api/ai-hub/vision/ocr` | Verified principal | Multipart `image`, `detectMath`, `language`, `textHint?` (`SHR-08`) | `{ocrText, confidence, hasEquations, detectedSubject, boundingBoxes: [], requestId}` | `401`, `413` (target), `415` (target), `422`, `503` |
| `POST /api/ai-hub/chat/stream` | Verified principal | `{query, subject, exam?, language?, mode: "socratic_hint"\|"step_by_step"}` | `text/event-stream`: `data: {"id", "stage": "analyzing"\|"reasoning"\|"solution", "delta"}` … `data: [DONE]`; error frame `stage: "error"`, `error` | `401`, `422`, `503` (pre-header), SSE `stage:"error"` (mid-stream) |
| `POST /api/ai-hub/qa/generate-similar-questions` | Student self / linked Parent (Premium) | `{questionId?, questionText, subject, topic, count?, child_id?}` | Isomorphic questions + `mock` | `401`, `403`, `422`, `503` |
| `POST /api/ai-hub/rank/predict` | Student self / linked Parent (Premium) | `{exam, rawMarks, maxMarks, category, shiftDifficulty?, child_id?}` | AIR/percentile estimate + `estimate_kind: "statistical_estimate"` + `disclaimer` | `401`, `403`, `422`, `503` |
| `GET /api/ai/recommend/topics/{sid}`, `/readiness/{sid}`, `/analysis/mistakes/{sid}` | Student self / linked Parent | Path `student_id` | Recommendations, readiness score, mistake taxonomy | `401`, `403`, `404`/`422` (insufficient data), `500`/`503` |
| `GET` / `PUT /api/superadmin/system-config` | SuperAdmin | AI config keys (`hermes_enabled`, `ai_hub_enabled`, `free_daily_chat_cap`, `premium_daily_chat_cap`, `gemini_model?`) | Versioned config (target `ADM-21` Step 0.9) | `401`, `403`, `409` (target), `422`, `503` |

---

## G. AI Data & Usage Storage Contract

| Collection | Document ID | Written By | Key Fields | Consistency Notes |
|---|---|---|---|---|
| `hermes_sessions` | `{session_id}` | `hermes_agent_service.py:161, 390` | `child_id`, `status`, `message_count`, `created_at`, `updated_at` | Ownership checked on chat (`:336`) |
| `hermes_messages` | `{message_id}_u` / `{message_id}` | `hermes_agent_service.py:371-389` | `session_id`, `child_id`, `role` (`student`/`hermes`), `content`, `micro_topic_id`, `tokens_used`, `mock`, `created_at` | Written in `db.batch()` with session count & usage increment |
| `hermes_memory` | `{child_id}` | `rollup_memory` (`:251-277`) | `rolling_summary`, `updated_session_id`, `updated_at` | Compressed every 10 turns / session end |
| `hermes_usage` | `{child_id}_{YYYY-MM-DD}` (UTC today) | `hermes_agent_service.py:394-398` (`chat_turns`) & `ai_contract.meter_usage` (`features{}`) | `child_id`/`student_id`, `date`, `chat_turns`, `features.{feature}.{calls,tokens}`, `updated_at` | Mixed schema writers; non-transactional cap check (`SHR09-GAP-03`); UTC vs IST day (`SHR09-GAP-05`) |
| `daily_summaries` | `{child_id}_{date}` | `hermes_summary_service.py:82-123` | `language`, `student_version`, `parent_version`, `recommended_parent_action`, `quiet_day`, `mock`, `created_at` | Idempotent per day; dual-audience document |
| `system_config/global` | `global` | `superadmin_router.py` | `config.{ai_knobs...}` | Currently **not read** by `GeminiClient` or Hermes (`ADM13-GAP-01`) |

**Data-privacy rules for AI:**
1. Prompts must include only the minimum necessary student context (first name, exam scope, current micro-topic, recent mastery summary) — never email, phone, payment details, or other children's data.
2. Never log full prompts, student chat messages, or OCR images at `INFO`/`DEBUG` in production (`gemini_client.py:315` logs prompt **length** only — preserve that).
3. Students cannot read another student's `hermes_sessions`, `hermes_messages`, or `daily_summaries`; Parents can read only linked children; SuperAdmin AI monitoring must use sanitized summaries (`ADM20-GAP-03`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Unified `AiFeatureState` & entitlement pre-check:**
   - Before invoking Premium AI (`rank/predict`, `similar-questions`, daily/weekly briefings, score prediction), read `entitlementProvider(childId)` (`SHR-06`). If `false`, show `UpgradePromptCard` instead of calling the API.
   - Always pass explicit `child_id` for Parent-initiated requests (`PAR18-GAP-05`).
2. **Streaming AI client (`SseClient` + `AiStreamController`):**
   - Consume the sealed SSE events from `SHR-04` Step 1 (`SseDelta`, `SseStreamError`, `SseDone`) with a `CancelToken` tied to screen lifecycle.
   - Render progressive markdown + LaTeX via `flutter_math_fork` inside a `GlassCard`; show stage chips (`Analyzing → Reasoning → Solution`).
   - On `SseStreamError` or stream drop before `[DONE]`, keep any partial text labeled *"Incomplete — connection lost"* and show a **Retry** button that re-sends the original prompt.
3. **Daily-cap & quota handling (`429`):**
   - Distinguish Hermes daily-cap `429` (`message` contains `"Daily mentor chat limit reached"`) from transport `429` (`SHR-03`).
   - On cap reached, disable the chat composer, show turns remaining (`0 / 5` or `0 / 50`), reset time, and — **only for Free users** — an Upgrade CTA (fixing `SHR09-GAP-01` copy for Premium users).
4. **Structured AI output & mock/estimate badges:**
   - Render a small `DEV MOCK` `StatusPill` whenever `mock == true`.
   - Render `disclaimer` in muted purple text (`#807394`) beneath every rank/score prediction (`estimate_kind == "statistical_estimate"`).
   - For Hermes mastery quizzes, render server-issued options and submit selected indices — never expect or cache answer keys on-device.
5. **Timeouts, retries & offline behavior:**
   - Use 60–120s `receiveTimeout` for synchronous generation endpoints (schedule/diagnostic/briefings) and 30s for chat/OCR (`SHR-03`).
   - Never auto-retry paid/metered generation on timeout without checking whether a result was persisted (e.g., `GET /api/hermes/summary/{child_id}` before regenerating).
   - Voice Briefing playback uses `flutter_tts` only after plugin approval (`GAP-09`), reading the persisted `parent_version` text.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Unify Gemini model & live config (`ADM13-GAP-03`, `ADM13-GAP-01`):** Set one canonical default (`gemini-3.5-flash-lite` or owner-chosen model) across `gemini_client.py:61`, `gemini_analytics_service.py:169`, `superadmin_router.py:107`, and `.env.example`; make `GeminiClient` read the live versioned `system_config` AI knobs (model, kill-switches, chat caps) with short-TTL invalidation instead of frozen import-time constants | One model across all services; admin AI toggles take effect without restart | `ADM-21` Wave 0 Step 0.9 |
| 2 | **Fix Hermes daily-cap atomicity, copy & timezone (`SHR09-GAP-01`/`03`/`05`, `ADM03-GAP-05`):** Enforce cap inside a Firestore transaction (`chat_turns < cap` before increment); show "Upgrade for 50 turns" only when `plan == "free"`; choose IST (`Asia/Calcutta`) or UTC day boundary consistently across chat, `meter_usage`, and admin `reset_chat_cap` | Concurrent requests never exceed cap; Premium users never see Free upsell copy | `SHR-02` Step 4 |
| 3 | **Stop blind `429` retries & harden JSON mode (`SHR09-GAP-04`):** Do not retry quota-exhaustion `429` in `retry_with_backoff` (`gemini_client.py:130-136`); map `GeminiQuotaExceededError` → `429` and `GeminiServiceUnavailableError`/timeout → `503`; use `response_mime_type="application/json"` (or schema-validated parsing) for structured outputs instead of brittle `_extract_json` slicing | Lower latency/cost on quota exhaustion; fewer `503`s from malformed JSON | Step 1 |
| 4 | **Remove silent schedule fallback & consolidate mock flags (`STU15-GAP-05`, `SHR09-GAP-02`):** Return `503` (or explicit `generation_source: "deterministic_fallback"` per owner decision) on schedule Gemini failure; unify `HERMES_MOCK`, `AI_HUB_MOCK`, `USE_MOCK_SERVICES`, and `MOCK_PROVIDERS` under one validated provider-mode setting (mock forbidden in prod) | No unlabeled fallback content; one source of truth for mock mode | Owner decision (`PAR-19` §K.1) |
| 5 | **Fix Flutter SSE errors, cancellation & AI states (`SHR04-GAP-03`, `SHR08-GAP-04`):** Implement §H sealed SSE events, `CancelToken`, `DEV MOCK`/`statistical_estimate` badges, cap-aware composer, and explicit `child_id` | Reliable, honest AI UX across Student & Parent Flutter screens | `SHR-04` Step 1, `SHR-06` Step 5 |
| 6 | **Add AI operational telemetry (`ADM13-GAP-02`):** Record per-feature call count, latency, token estimate, and failure rate in durable storage so SuperAdmin AI Monitoring shows real health instead of env-key presence | Admin AI dashboard reflects real usage/outages | Step 1 |
| 7 | **Run AI contract & failure-injection tests (§J):** Test Free/Premium/mock/live modes, cap races, invalid JSON, mid-stream failure, offline cancel, and cross-student isolation | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR09-T01` | Unconfigured `GOOGLE_API_KEY` (non-mock) | Backend API + SSE | Every AI route returns `503` **before** header commit or state mutation; SSE returns HTTP `503` (not empty `200` stream) |
| `SHR09-T02` | Gemini timeout, `429` quota & invalid JSON | Backend unit | Timeout/`5xx` → `503`; quota `429` not retried 3× (`SHR09-GAP-04`); invalid JSON → `503` with **zero** partial summary/session writes |
| `SHR09-T03` | Mock mode labeling | Backend + Web/Flutter widget | `HERMES_MOCK=true` responses carry `mock: true` and render a visible `DEV MOCK` pill; production boot rejects mock flags (`core/config.py:210`) |
| `SHR09-T04` | Hermes daily cap under concurrency (`SHR09-GAP-03`) | Backend concurrency | 10 parallel chat requests on a 5-turn Free plan → exactly 5 succeed, 5 return `429`, `chat_turns == 5` |
| `SHR09-T05` | Cap copy by plan (`SHR09-GAP-01`) | Backend + Flutter widget | Free user at cap sees Upgrade CTA; Premium user at 50 turns sees reset time **without** "Upgrade for 50 turns" copy |
| `SHR09-T06` | Day-boundary reset consistency (`SHR09-GAP-05`) | Backend unit | Chat cap, AI metering, and admin `reset_chat_cap` agree on the same calendar-day boundary (IST or approved UTC) |
| `SHR09-T07` | SSE mid-stream Gemini failure | Flutter widget + Web Chrome | Renders backend `error` frame with Retry; partial text marked incomplete; zero blank bubbles (`SHR04-GAP-03`) |
| `SHR09-T08` | Quiet-day daily briefing | Backend test | 0 chat turns & 0 quiz attempts → localized quiet-day template returned with `quiet_day: true` and 0 Gemini calls |
| `SHR09-T09` | Rank/score estimate disclaimer | Web DOM + Flutter widget | Every prediction displays `estimate_kind: "statistical_estimate"` and full `ESTIMATE_DISCLAIMER` |
| `SHR09-T10` | Socratic behavior & board-answer exception | Live staging smoke (`HERMES_MOCK=false`) | Numerical JEE question yields hint/guiding question without final answer; explicit CBSE board-style request yields marking-scheme answer |
| `SHR09-T11` | Cross-student & Free-tier isolation | Backend RBAC | Student B cannot read Student A's sessions/messages/summaries; Free user gets `403` on weekly/rank/similar; Parent accesses only linked child |
| `SHR09-T12` | Live admin AI kill-switch / model change | 2-worker staging | Disabling AI or changing model in `system_config` takes effect on both workers within cache TTL (`ADM13-GAP-01`) |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ADM13-GAP-03` / `ADM13-GAP-01` (P1/P2 — Gemini model default drift & dead admin AI config):**
   - **Evidence:** `utils/gemini_client.py:61` and `superadmin_router.py:107` default to `gemini-2.5-flash-lite` (gated/404 for newer keys per `.env.example:15-18`), while `gemini_analytics_service.py:169` and `core/config.py:230` default to `gemini-3.5-flash-lite`. `GeminiClient` caches at first init (`:272`) and never reads `system_config`.
   - **Required fix:** Step 1.

2. **`SHR09-GAP-01` (P1 — Hermes cap `429` mislabeled & misleading upsell for Premium users):**
   - **Evidence:** `hermes_agent_service.py:233-241` raises `HTTPException(429, detail="...Upgrade via /api/payment/plans for 50 turns a day...")` regardless of whether the caller is Free (5) or already Premium (50); `core/errors.py` serializes it as `code: "VALIDATION_ERROR"` (`SHR03-GAP-01`).
   - **Required fix:** Step 2.

3. **`SHR09-GAP-02` (P2 — Three independent mock flags with import-time binding):**
   - **Evidence:** `HERMES_MOCK` (`hermes_agent_service.py:52`, aliased as `AI_HUB_MOCK` at `ai_hub_admissions_service.py:41`), `USE_MOCK_SERVICES` (`vector_search_router.py:43`, `rag_router.py:53`), and `MOCK_PROVIDERS` (`core/config.py:138`, default `True`) are configured separately.
   - **Required fix:** Step 4.

4. **`SHR09-GAP-03` (P1 — Non-atomic Hermes daily-cap check):**
   - **Evidence:** `_check_daily_cap` (`hermes_agent_service.py:330`) reads `chat_turns` before calling Gemini; `fs.Increment(1)` happens later at `:394-398` outside a transaction.
   - **Required fix:** Step 2.

5. **`SHR09-GAP-04` (P2 — Blind retry on `429` quota errors & brittle `_extract_json`):**
   - **Evidence:** `retry_with_backoff` (`gemini_client.py:130-148`) retries `"429"`/`"resource exhausted"` up to 3 times; `_extract_json` (`hermes_agent_service.py:419-430`) slices first `{` to last `}` without JSON mode/schema enforcement.
   - **Required fix:** Step 3.

6. **`SHR09-GAP-05` (P2 — UTC usage day boundary & dual-schema `hermes_usage` writes):**
   - **Evidence:** Both `hermes_agent_service.py:327-328` and `ai_contract.py:98` use UTC dates (05:30 IST reset), while `ADM03-GAP-05` notes server-local reset in admin `reset_chat_cap`; `ai_contract.py:108-114` writes nested `features` while `hermes_agent_service.py:394` writes top-level `chat_turns`.
   - **Required fix:** Step 2.

7. **Cross-referenced AI gaps:** `SHR04-GAP-03` (Flutter drops SSE `stage:"error"`), `STU15-GAP-05` (silent deterministic schedule fallback), `STU16-GAP-03`/`07` (off-topic quiz sampling, Parent `/sessions/{id}/end`), `PAR08-GAP-04`/`05` (Free gate & Flutter AI Weekly/Voice gaps), `ADM13-GAP-02` (no AI operational telemetry).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Use Gemini structured output (`generation_config={"response_mime_type": "application/json", "response_schema": ...}` where supported by the installed SDK version) and pin/upgrade `google-generativeai` deliberately after checking `requirements.txt`.
- **Recommendation:** Keep `tokens_used` labeled as approximate unless read from Gemini `response.usage_metadata` (`prompt_token_count`, `candidates_token_count`) for accurate cost telemetry.
- **Assumption:** AI features remain **online-only**; no on-device LLM or offline AI caching is in scope.
- **Recommendation:** Never cache another student's AI responses in shared Riverpod providers — key all AI providers by `(role, child_id, session_id)`.
