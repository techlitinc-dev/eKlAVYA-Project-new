# API Overview

## A. Document Information
- **Module ID:** MASTER-07
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `SYSTEM_ARCHITECTURE.md`, `AUTHENTICATION_AND_AUTHORIZATION.md`
- **Source files analysed:** `Backend/main.py`, `Backend/routers/eklavya_registry.py`, all 38 files in `Backend/routers/`, `Backend/core/errors.py`, `Backend/dependencies.py`
- **Full per-endpoint schemas:** Live OpenAPI at `/api/openapi.json` & `/api/docs` (`Backend/main.py:170-172`), with exact Pydantic definitions in `Backend/models/*.py` (verified via AST extraction of all 337 route bindings).

---

## B. API Surface Summary

| Metric | Count |
|---|---:|
| Canonical router endpoints | 329 |
| Hidden `/api/verify/*` aliases (`include_in_schema=False`) | 4 |
| Application routes (`/`, `/health`, `/ready`, `/metrics`) | 4 |
| **Total registered FastAPI route bindings** | **337** |
| Unmounted legacy router (`test_management_router.py`) | 6 *(excluded)* |
| Active routers | 36 (+ `eklavya_registry.py`) |

---

## C. Conventions

- **Base URL:** `EKLAVYA_BASE_URL` (no trailing `/api` — endpoint paths already include `/api/...`).
- **Auth header:** `Authorization: Bearer <token>`.
- **Content types:** `application/json`; `multipart/form-data` for `/api/ai-hub/vision/ocr`, `/api/v1/notes/{id}/attachments`, `/api/v1/scans/{id}/pages`, `/api/superadmin/pyq-documents/upload`.
- **Caching:** `Cache-Control: no-store` on all `/api/*` responses.
- **Correlation:** `X-Request-Id` request/response header.
- **Idempotency:** `Idempotency-Key` on `/api/v1/*` create/generate/execute endpoints; `payment_id` deduplication on `/api/payment/verify`; `event_id` deduplication on `/api/payment/webhook`.
- **Pagination:**
  - Legacy routers: `limit` / `offset` (or unpaginated lists — add client-side pagination where needed).
  - `/api/v1/*`: `limit` (default 20, max 100) + opaque `cursor`; response `Page[T]`.
- **Money:** Integer paise (`99900` = ₹999).
- **Pydantic optional fields:** Some models declare `Optional[T]` without `= None`; send explicit `null` for omitted optional keys.

### Error Envelopes

```json
// FastAPI HTTPException
{ "detail": "You are not authorized to access this student's records." }

// FastAPI 422 validation
{ "detail": [ { "loc": ["body", "email"], "msg": "value is not a valid email address", "type": "value_error" } ] }

// eKlAVYA /api/v1 & global 500
{ "error": { "code": "PERMISSION_DENIED", "message": "...", "details": {}, "request_id": "req_..." } }
```

---

## D. Endpoint Groups by Router

### D.1 Identity, Verification & Onboarding

| Router file | Mount | Endpoints | Auth | Primary persona |
|---|---|---|---|---|
| `auth_router.py` | `/api/auth` | `POST /register/parent/email`, `/register/parent/phone`, `/register/parent/google` | OPEN | Parent |
| `login_router.py` | `/api/auth` | `POST /login/email`, `/login/phone`, `/login/google`, `/login/child`, `/token/refresh`, `/token/refresh/child`, `/logout`, `/logout/child`, `/password/forgot`, `/password/reset`; `GET /me`, `/me/child` | OPEN / JWT | All |
| `verification_router.py` | `""` + `/api` | `POST /verify/email/send`, `/verify/email/confirm`, `/verify/phone/send`, `/verify/phone/confirm` (+ `/api/verify/*` aliases) | OPEN / JWT | Parent |
| `simple_register_router.py` | `/api/auth` | `POST /register/simple` | OPEN | Parent |
| `child_router.py` | `/api/onboarding` | `POST /child`, `GET /child`, `PUT /child/{child_id}`, `DELETE /child/{child_id}` | JWT-ROLE | Parent |
| `preferences_router.py` | `/api/onboarding` | `POST /preferences`, `GET /preferences`, `PUT /preferences` | JWT-ROLE | Parent |
| `exam_router.py` | `/api/onboarding` | `GET /exams/available`, `POST /exam/select`, `GET/PUT /exam/preferences`, `GET /status` | OPEN / JWT-ROLE | Parent / Student |

### D.2 Student Learning, Tests & Analytics

| Router file | Mount | Endpoint count | Key endpoints | Auth |
|---|---|---|---|---|
| `diagnostic_test_router.py` | `/api/diagnostic-test` | 14 | `/generate`, `/generate-async`, `/generation/status/{job_id}`, `/assigned`, `/schedule`, `/{test_id}`, `/metadata`, `/start`, `/submit`, `/status`, `/results`, `/student/{student_id}`, `/health`, `DELETE /{test_id}` | JWT-ROLE (`/health` OPEN) |
| `analytics_router.py` | `/api/analytics` | 6 | `POST /generate` (202), `GET /{analytics_id}`, `/student/{student_id}`, `/test/{test_id}`, `/{id}/insights`, `/{id}/weak-topics` | JWT-ROLE |
| `schedule_router.py` | `/api/schedule` | 10 | `POST /generate`, `/regenerate`, `/progress/update`; `GET /{id}`, `/student/{id}`, `/student/{id}/history`, `/progress/today`, `/progress/{id}`; `PUT/DELETE /{id}` | JWT-ROLE |
| `study_materials_router.py` | `/api/study-materials` | 5 | `GET /resolve`, `/material/{id}`, `/progress`; `POST /progress`, `/practice/{set_id}/submit` | JWT-ROLE |
| `study_center_router.py` | `/api/study-center` | 11 | `/topics*`, `/materials*`, `/mindmap/{id}`, `/teach/{id}`, `/progress*`, `/journey/{id}`, `/parent-progress/{child_id}` | JWT-ROLE |
| `student_dashboard_router.py` | `/api/student` | 12 | `/today/{id}`, `/topic/{id}/resources`, `/doubts*`, `/revision/*`, `/bookmarks*`, `/insights/{id}`, `/compare/percentile` (`/practice/quick` deprecated) | JWT-ROLE |
| `gamification_router.py` | `/api/gamification` | 7 | `/achievements*`, `/challenge/daily*`, `/challenge/leaderboard`, `/streak`, `/points/history` | JWT-ROLE |
| `syllabus_coverage_router.py` | `/api/syllabus/coverage` | 7 | `/{student_id}*`, `/untested`, `/weak`, `/recommendations`, `/progress`, `/topic/{id}`, `/health` | JWT-ROLE (`/health` OPEN) |

### D.3 MARKS Ecosystem, Hermes & AI Hub

| Router file | Mount | Endpoint count | Key endpoints | Auth & Premium gates |
|---|---|---|---|---|
| `hermes_router.py` | `/api/hermes` | 18 | `/chat`, `/sessions*`, `/quiz/issue`, `/quiz/submit`, `/topics`, `/progress`, `/entitlements`, `/today`, `/gamification`, `/score-prediction`, `/summary/*`, `/parent/overview`, `/parent/weekly`, `/admin/seed-topics` | JWT-ROLE; `/score-prediction`, `/summary/*`, `/parent/weekly` **Premium** |
| `marks_router.py` | `/api` | 32 | `/cpyqb/*`, `/solving-modes/practice/start`, `/custom-test/*`, `/rfc/*`, `/notebook*`, `/assignment/*`, `/targets/*`, `/leaderboard/achievements`, `/neet/ncert/*` | JWT-ROLE |
| `sathee_ai_router.py` | `/api/ai-hub` | 5 | `POST /vision/ocr`, `POST /chat/stream` (SSE), `POST /qa/generate-similar-questions`, `POST /rank/predict`, `GET /colleges/cutoffs` | JWT-ROLE; similar & rank **Premium** |

### D.4 Parent Portal & Billing

| Router file | Mount | Endpoint count | Key endpoints | Auth |
|---|---|---|---|---|
| `parent_dashboard_router.py` | `/api/parent` | 14 | `/dashboard/{child_id}`, `/reports/weekly/{child_id}`, `/reports/email-schedule`, `/notifications/settings`, `/goals/{child_id}*`, `/of-child/{child_id}`, `/children`, `/children/create`, `/children/link/request-otp`, `/children/link/verify-otp`, `/children/{child_id}/unlink` | JWT-ROLE (linked child) |
| `payment_router.py` | `/api/payment` | 8 | `GET /plans` (OPEN), `POST /create-order`, `POST /verify`, `GET /subscription/{uid}`, `GET /transactions/{uid}`, `POST /cancel/{uid}`, `POST /reconcile/{order_id}`, `POST /webhook` (HMAC) | JWT-ROLE (own payer UID) |

### D.5 SuperAdmin Governance

| Router file | Mount | Endpoint count | Key groups | Auth |
|---|---|---|---|---|
| `superadmin_router.py` | `/api/superadmin` | 36 | `/login`, `/logout`, `/demo-session`, `/overview`, `/public-stats`, `/users`, `/users/action`, `/subscriptions`, `/plans/manage`, `/plans/{id}`, `/payments/report`, `/questions*`, `/pyq-coverage`, `/pyq-reports*`, `/pyq-documents*`, `/flashcards*`, `/colleges*`, `/assessments`, `/system-config`, `/tests`, `/submissions`, `/analytics`, `/schedules`, `/workflow-stats` | ADMIN (except `/login`, `/public-stats`, `/demo-session`) |

### D.6 AI Infrastructure & Backend-Only `/api/v1` Modules

| Router file | Mount | Count | Status |
|---|---|---|---|
| `ai_features_router.py` | `/api/ai` | 6 | `/tutor/*` deprecated; `/recommend/*`, `/readiness/{id}`, `/analysis/mistakes/{id}` backend-only |
| `question_router.py` | `/api/questions` | 6 | Backend-only question/RAG utilities |
| `rag_router.py` | `/api/rag` | 6 | Backend-only RAG pipeline |
| `embedding_router.py` | `/api/vector-search/embeddings` | 3 | Backend-only embeddings |
| `vector_search_router.py` | `/api/vector-search` | 5 | Backend-only semantic search |
| `syllabus_router.py` | `/api/v1` | 10 | Backend-only (Firebase ID token) |
| `planner_router.py` | `/api/v1` | 14 | Backend-only (Firebase ID token) |
| `notes_router.py` | `/api/v1` | 13 | Backend-only (Firebase ID token) |
| `mindmap_router.py` | `/api/v1` | 14 | Backend-only (Firebase ID token) |
| `scan_router.py` | `/api/v1` | 11 | Backend-only (Firebase ID token) |
| `speech_router.py` | `/api/v1` | 3 | Backend-only (Firebase ID token) |
| `communication_router.py` | `/api/v1` | 11 | Backend-only (Firebase ID token) |
| `teacher_router.py` | `/api/v1` | 5 | Backend-only (Firebase ID token, `teacher`/`admin`) |
| `parent_router.py` | `/api/v1` | 5 | Backend-only (Firebase ID token) |

---

## E. Mobile API Usage Rules

1. **Do not call `/api/superadmin/demo-session` in release builds.**
2. **Do not call `/api/hermes/admin/seed-topics` from Student/Parent UI** (used only during dev onboarding wizard).
3. **Always gate Premium calls** (`/api/ai-hub/rank/predict`, `/api/ai-hub/qa/generate-similar-questions`, `/api/hermes/summary/*`, `/api/hermes/parent/weekly`, `/api/hermes/score-prediction`) on `GET /api/hermes/entitlements` first, and still handle `403`.
4. **Use `aiDio` timeouts (≥ 60–90s)** for synchronous Gemini endpoints (`/api/hermes/chat`, `/vision/ocr`, `/generate-similar-questions`, `/schedule/generate`).
5. **Never invent fallback responses** on `500`/`503` — surface an honest retryable error.
