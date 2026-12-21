# QA-05 — API Contract & Endpoint Testing Specification

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-05` |
| **Module Name** | API Contract Testing Standard: Route Inventory, Status/Envelope Truthfulness, Schema & Sanitization, Pagination, Idempotency, Rate/Cache Headers, SSE Frames & OpenAPI↔Dart/TS Parity |
| **Persona** | **QA & Release (Shared)** — FastAPI `/api/*` (canonical), `/api/v1/*` (deferred), Flutter Dio client, React Web client |
| **Priority** | **P1** (**no automated OpenAPI ↔ `Ref_Docs/openapi.yaml` ↔ docs ↔ Dart/TS contract diff across 335 routes** `QA05-GAP-01`; **no exhaustive negative/pagination/idempotency/SSE/cache-header matrix across 249 canonical routes** `QA05-GAP-02`; **650-line `curl|grep` script ad-hoc & outside CI; `200`/`500` status drift** `QA05-GAP-03`; **in-memory-only perf checks & ISO-vs-Timestamp gaps** `QA05-GAP-04`) |
| **Dependencies** | `QA-01` (`TESTING_STRATEGY.md`), `QA-02` (`UNIT_TESTING.md`), `QA-04` (`INTEGRATION_TESTING.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `ARC-05` (`DATA_MODELS.md`), `ARC-09` (`SECURITY_GUIDELINES.md`); canonical maps `../01_STUDENT_DOCUMENTATION/22_STUDENT_API_MAPPING.md`, `../02_PARENT_DOCUMENTATION/18_PARENT_API_MAPPING.md`, `../03_SUPERADMIN_DOCUMENTATION/20_SUPERADMIN_API_MAPPING.md` |
| **Current implementation status** | **Partially implemented.** AST-verified **335 route decorators across 35 routers** (249 canonical `/api/*` across 26 routers; 86 `/api/v1/*` across 9 routers in `eklavya_registry.py`), plus `/health`, `/ready`, `/`, `/metrics` and 4 dual-mounted hidden `/api/verify/*` routes. Existing tests cover OpenAPI unique `operationId`s (`test_phase9_performance.py:42-50`), `limit` bounds (`test_phase4_superadmin.py:206-253`), v1 `Idempotency-Key`/cursor pagination, and happy/negative payment flows — **but** no automated spec/Dart/TS parity check, no uniform canonical negative matrix, and an un-CI'd 650-line `curl` script |
| **Source files analysed** | AST route scan of `Backend/routers/*.py` (35 routers, 335 decorators), `Backend/main.py:165-218, 369-568`, `Backend/routers/eklavya_registry.py`, `Backend/core/errors.py`, `Backend/middleware/rate_limiter.py`, `Backend/tests/{test_phase9_performance,test_phase4_superadmin,test_phase7_payments,test_simulated_call_api,test_all_endpoints_comprehensive.sh}`, `Ref_Docs/openapi.yaml`, `Frontend_Website/src/lib/api.ts`, `Android_App/lib/core/network/{dio_provider,api_error_mapper}.dart` |

---

## B. Module Purpose & API Contract Surface

- **Why this module exists:** With **335 route decorators** across legacy `/api/*` and `/api/v1/*` stacks — plus envelope, casing, status-code, and pagination drift (`ADM20-GAP-02`) — isolated happy-path tests are not enough. This specification defines **how every API endpoint's contract is tested** and how FastAPI OpenAPI, Markdown API maps, TypeScript types, and Dart DTOs are kept in lockstep.
- **Verified Route Inventory (AST scan, 2026-12-16):**

| Surface | Routers | Route Decorators | Auth / Status | Notes |
|---|---|---|---|---|
| **Canonical `/api/*`** | 26 (`superadmin` 36, `marks` 32, `hermes` 18, `diagnostic_test` 14 + `test_management` 6, `parent_dashboard` 14, `login` 12, `student_dashboard` 12, `study_center` 11, `schedule` 10, `payment` 8, `gamification` 7, `syllabus_coverage` 7, `ai_features` 6, `analytics` 6, `question` 6, `rag` 6, `exam` 5, `sathee_ai` 5, `study_materials` 5, `vector_search` 5, `child` 4, `verification` 4, `auth` 3, `preferences` 3, `embedding` 3, `simple_register` 1) | **249** | Custom HS256 JWT (`SHR-01`) | Mounted in `main.py` under `/api/*`; `verification_router` also dual-mounted at `/api/verify/*` (`include_in_schema=False`, `SHR01-GAP-03`) |
| **v1 `/api/v1/*`** | 9 (`syllabus` 10, `planner` 14, `notes` 13, `mindmap` 14, `scan` 11, `speech` 3, `communication` 11, `teacher` 5, `parent` 5) | **86** | Firebase ID token (`GAP-01`) | Registered via `eklavya_registry.py:22-32`; **out of Flutter MVP scope** (`REC-02`) |
| **System / ops** | `main.py` | 4+ (`/`, `/health`, `/ready`, `/metrics`) | Public / bearer-gated metrics | Exempt from rate limits (`/ready` fix `SHR03-GAP-02`) |
| **Total decorators** | **35 routers** | **335** (+ dual-mounted verify routes & ops endpoints) | — | — |

---

## C. Existing API-Test Audit (Source-Verified)

| Asset | What It Covers | Confirmed Gap |
|---|---|---|
| `test_phase9_performance.py:42-71` | Unique OpenAPI `operationId`s; `/api/superadmin/users?limit=50&offset=450` `< 5.0s` on 500+500 in-memory docs | Only checks `operationId` uniqueness — **no schema/path parity** with `Ref_Docs/openapi.yaml` or Dart/TS; `<5s` in-memory masks N+1² Firestore reads (`ADM03-GAP-01`) |
| `test_phase4_superadmin.py:206-253` | `limit=5`/`limit=500 → 422` on `/questions`; `limit=2` `/users`; `limit=3` `/tests`; `status=completed` filter | SuperAdmin-only; no `offset` overflow, negative `limit`, `limit=0`, cursor tampering, or cross-endpoint pagination envelope checks |
| v1 suites (`test_simulated_call_api.py`, `test_planner_api.py`, `test_mindmap_api.py`, `test_scan_api.py`) | `Idempotency-Key` replay vs. `409 IDEMPOTENCY_CONFLICT`, cursor pages, v1 `error.code` contract | v1 uses Firebase ID tokens (`GAP-01`) — canonical `/api/*` payment/order/assignment endpoints lack equivalent idempotency contract tests |
| `test_phase7_payments.py` & `test_subscriptions_all_roles.py` | Webhook HMAC, replay dedupe, underpayment `400`, RBAC `403`, signature/capture rejection | Cross-account `/verify` `500` vs. `403` (`PAR15-GAP-05`), plan-edit in-flight capture (`ADM07-GAP-01`), `payment.failed`/refund contracts missing |
| `test_all_endpoints_comprehensive.sh` (650 lines) | Ad-hoc `curl` + `grep` smoke against `http://localhost:8000` | **`QA05-GAP-03`:** Not run in CI, uses `grep` substring matching (false positives), no role-isolation matrix, depends on live local server state |
| `Ref_Docs/openapi.yaml` + `STU-22`/`PAR-18`/`ADM-20` | Human/AI reference specs | **`QA05-GAP-01`:** Static files — no CI check fails when a route decorator, request field, status code, or DTO changes without updating docs/clients; router docstrings still show `{"detail": ...}` while `core/errors.py` returns `{"error": {...}}` (`SHR03-GAP-01`) |

### Confirmed API-Testing Gaps

1. **`QA05-GAP-01` (P1 — No automated OpenAPI ↔ Markdown maps ↔ Dart/TS contract parity gate):** Drift between the 335 routes, `Ref_Docs/openapi.yaml`, persona API maps, hidden `/api/verify/*` mounts, and client DTOs is undetected (`ADM20-GAP-06`, `SHR01-GAP-03`).
2. **`QA05-GAP-02` (P1 — No uniform canonical negative, pagination, idempotency, SSE-frame, or cache-header matrix):** Malformed JSON, wrong `Content-Type`, `limit=0/-1/101/500`, `offset=-1`, cross-user cursor reuse, duplicate submit/order/verify, `Idempotency-Key` body mismatch (`409`), `/public-stats` cacheability (`ADM16-GAP-05`), and SSE `[DONE]`/`stage:"error"` frames lack systematic tests (`SHR04-GAP-03`).
3. **`QA05-GAP-03` (P1 — Status-code & envelope truthfulness drift + ad-hoc `curl` script):** Outages returning `200` + zeroed KPIs (`ADM02-GAP-02`), failed flashcard writes returning `201` (`ADM10-GAP-03`), failed `system_config` writes returning `200` (`ADM16-GAP-04`), and cross-account verify returning `500` (`PAR15-GAP-05`) are not guarded by a central contract suite; `test_all_endpoints_comprehensive.sh` is outside CI.
4. **`QA05-GAP-04` (P2 — Real-Firestore latency/read-count & timestamp contract gaps):** Performance assertions run only on in-memory data with wall-clock `<5s` (`test_phase9_performance.py:71`), with no Firestore read-count bound (`≤ 2 × page_size + 10`, `ADM-21` Step 6.3) or mixed `Timestamp`/ISO-string read contract (`SHR02-GAP-05`).

---

## D. API Contract Test Categories & Mandatory Assertions

For every endpoint in the canonical `/api/*` surface (and v1 where retained), apply the applicable categories below:

| Category | Mandatory Test Cases | Pass Criteria |
|---|---|---|
| **1. Routing & Method Contract** | Exact path (no `/v1` on canonical), HTTP method, trailing-slash behavior, `405 Method Not Allowed` on wrong verb, `HEAD`/`OPTIONS` CORS preflight | Matches OpenAPI & persona API map; `OPTIONS` returns correct `Access-Control-Allow-*` (`ADM16-GAP-02`) |
| **2. Authentication (`401`)** | Missing header, non-Bearer scheme, empty token, malformed JWT, `alg: none`, wrong-secret signature, expired `exp`, refresh-token-as-access, logged-out/revoked token | `401` + `WWW-Authenticate: Bearer` (`SHR03-T03`), safe envelope, zero handler side effects |
| **3. Authorization & BOLA (`403`/`404`)** | Student → Parent/Admin route; Parent → Student-only mutation/Admin route; Parent A → Parent B's `child_id`/`goal_id`/`test_id`/`analytics_id`/`order_id`/`notebook_id`; SuperAdmin → payer route | `403` (or `404` where non-disclosure is intentional); zero state mutated; sampled security audit (`ADM17-GAP-01`) |
| **4. Request Validation (`400`/`413`/`415`/`422`)** | Malformed JSON body, missing `Content-Type`, wrong multipart field name, missing required field, wrong type, out-of-range (`age=13`, `limit=0/-1/101/500`, `price=0`, `free_daily_chat_cap=100000`), oversized upload | `422` (`error.code="VALIDATION_ERROR"`, `details.errors[].loc`) / `413` / `415`; never `500` |
| **5. Response Schema & Sanitization (`200`/`201`)** | Validate JSON against OpenAPI response model + shared fixture; check list endpoints for `correct_answer`, `solutionHtml`, `password_hash`, tokens, full schedules | Exact typed keys/casing; **zero** sensitive/answer-key fields in list payloads (`ADM20-GAP-03`) |
| **6. Status & Envelope Truthfulness** | Firestore exception, provider unconfigured, provider timeout, malformed AI JSON, concurrent version conflict | Outage → `503` (or approved `status:false` + `errors`, never `200` zeroed KPIs `ADM02-GAP-02`); failed write → `503` (never `200`/`201` `ADM10-GAP-03`, `ADM16-GAP-04`); conflict → `409`; cross-account → `403` (never `500` `PAR15-GAP-05`) |
| **7. Pagination, Filtering & Sorting** | Page 1, middle page, last partial page, `offset` beyond total (`[]` + accurate `total`), deterministic tie-breaker sort, combined filters (`status` + `student_id` + `examId`), search | No duplicate/missing rows across pages; `total` matches unpaginated filter count; sorted newest-first (`ADM04-GAP-04`, `ADM18-GAP-02`) |
| **8. Idempotency & Duplicate Requests** | Same `Idempotency-Key` + same body → replayed response; same key + different body → `409 IDEMPOTENCY_CONFLICT`; duplicate `/verify`, webhook, quiz submit, test submit, admin grant | Exactly 1 mutation/ledger entry (`test_phase7_payments.py`, `test_simulated_call_api.py` pattern extended to canonical payment/admin routes) |
| **9. Concurrency & Race Safety** | `asyncio.gather` of 10 parallel cap/XP/config/plan-verify requests; 2-worker concurrent `system_config` update | Atomic counts (`SHR09-T04`), single activation (`SHR07-T06`), `409` on stale `expected_version` (`ADM16-GAP-04`) |
| **10. Rate-Limit & Cache Headers** | Exceed endpoint limit (`5/min` schedule generate, `10/min` diagnostic generate, `60/min` default); `GET /api/superadmin/public-stats` vs. authenticated `/api/*` | `429` + `Retry-After` + `X-RateLimit-*` + CORS headers (`SHR03-T01`); `public-stats` short `public` cache vs. `no-store` on private APIs (`ADM16-GAP-05`) |
| **11. SSE Stream Contract** | `POST /api/ai-hub/chat/stream`: unconfigured provider, empty query, mock mode, live chunks, mid-stream Gemini exception, client disconnect | Pre-header `503`; `Content-Type: text/event-stream`; `data: {"id","stage","delta"}` frames; `stage:"error"` + `error` + `[DONE]` on failure; **0** canned answers (`SHR-09`) |
| **12. Error Non-Leakage** | Trigger `500` via forced exception / SQLi-like strings / invalid IDs | Zero `Traceback`, file paths, `$2b$` hashes, env names, or provider secrets in body (`test_superadmin_security.py:279-291` generalized) |

---

## E. Endpoint Group Test Matrix (Canonical `/api/*`)

| Group (Routers) | Highest-Risk Contract Checks | Owning Spec |
|---|---|---|
| **Auth, Registration & Verification** (`auth`, `login`, `verification`, `simple_register`, `preferences`) | Uniform `401` anti-enumeration (`PAR01-GAP-04`); Firebase+Firestore reset & session revocation (`PAR01-GAP-01`); `/verify/*/send` requires Bearer (`PAR01-GAP-03`); single canonical verify path (`SHR01-GAP-03`); push `422` everywhere (`PAR03-GAP-02`) | `SHR-01`, `SHR-05`, `PAR-18` |
| **Student Dashboard, Profile & Home** (`student_dashboard`, `child`, `exam`, `gamification`) | Ownership on `/child/*`; no duplicate diagnostic on re-select exam (`PAR05-GAP-06`); gamification atomic XP (`ADM03-GAP-04`) | `STU-22` |
| **Diagnostic Tests, CBT & PYQ** (`diagnostic_test`, `test_management`, `question`, `study_center`, `study_materials`, `marks`) | Answer keys stripped on `GET /{id}` & start (`STU-09` P0); ownership on start/submit even without `doc_pid` (`PAR07-GAP-02`); `/health` not shadowed by `/{test_id}` (`PAR07-GAP-06`); `/generate-async` terminal `failed` status (`SHR04-GAP-02`); real `/schedule` & `DELETE /{id}` (`PAR07-GAP-06`) | `STU-22`, `PAR-18` |
| **Schedule & Syllabus Coverage** (`schedule`, `syllabus_coverage`) | `IN_PROGRESS` `500` fix (`STU15-GAP-01`); `analytics_id` IDOR (`STU15-GAP-02`); `PUT` allowlist (`STU15-GAP-06`); past-exam reads (`STU15-GAP-08`); Parent JWT never `KeyError` `500` (`PAR18-GAP-01`) | `STU-22`, `PAR-18` |
| **Analytics & AI Features** (`analytics`, `ai_features`) | `/analytics/test/{id}` real data not `[]` stub (`PAR06-GAP-03`); `overview.*` keys (`PAR06-GAP-01`); persisted MARKS state (`PAR18-GAP-03`) | `STU-22`, `PAR-18` |
| **Hermes & AI Hub (incl. SSE)** (`hermes`, `sathee_ai`, `rag`, `vector_search`, `embedding`) | Entitlement `403` before metering; daily-cap `429` atomic (`SHR09-GAP-03`); quiet-day 0 Gemini calls; `stage:"error"` SSE frame; `/sessions/{id}/end` Student-only (`STU16-GAP-07`); **8 vector/embedding routes locked to SuperAdmin** (`ADM06-GAP-02`); OMR route absent (`SHR08-GAP-01`) | `STU-22`, `ADM-20`, `SHR-09` |
| **Parent Dashboard, Reports, Goals & Linking** (`parent_dashboard`, `child`) | Option B OTP delivered (`PAR04-GAP-02`); child `PUT`/`DELETE` `200` (`PAR04-GAP-04`); goal `goal_id`↔`child_id` match (`PAR05-GAP-01`); `GET /notifications/settings` `403` not `500` (`PAR13-GAP-03`); weekly report real hours/tests (`PAR08-GAP-01`) | `PAR-18` |
| **Subscription & Razorpay** (`payment`) | Python 3.12 import (`PAR15-GAP-01`); ownership-before-failure (`STU18-GAP-05`); cross-account `403` (`PAR15-GAP-05`); order-time price snapshot (`ADM07-GAP-01`); atomic webhook dedupe + `order.paid` retry (`SHR07-GAP-01`); `payment.failed`/refund (`STU18-GAP-07`); renewal stacking (`STU18-GAP-06`); `updated_at` in `TransactionRecord` (`PAR15-GAP-04`) | `SHR-07`, `PAR-18`, `ADM-20` |
| **SuperAdmin Governance & CMS** (`superadmin` — **36 routes**) | Full 36+8 RBAC (`ADM-22` §F); bounded `/users` & `/overview` reads; sanitized monitoring lists; `system_config` `409`/`503`; plan grandfathering; question/CSV/cutoff/flashcard durability; orphan-free report resolve + `report_status` (`ADM18-GAP-04`); post-commit audit outcomes | `ADM-20`, `ADM-22` |
| **v1 Modules** (9 routers — **86 routes**) | Keep existing v1 suites green; verify **0** Flutter MVP calls to `/api/v1/*` until `GAP-01` resolved | `STU-19`, `ADM-15` |

---

## F. OpenAPI ↔ Docs ↔ Dart/TS Contract Parity Pipeline

```mermaid
flowchart LR
    A["FastAPI app.openapi()<br/>(generated in CI — no public /api/openapi.json in prod ARC09-GAP-02)"] --> B["Normalized contract snapshot<br/>path • method • operationId • request schema<br/>response schema • auth/role • status codes"]
    B --> C{CI Parity Checks}
    C --> D["1) Ref_Docs/openapi.yaml +<br/>STU-22 / PAR-18 / ADM-20 route tables<br/>(0 undocumented or phantom routes)"]
    C --> E["2) Shared JSON fixtures<br/>validated against Pydantic response_model<br/>(backend/tests/contract/)"]
    C --> F["3) Same fixtures parsed by<br/>Dart DTOs (flutter test)<br/>& TS decoders (Vitest)"]
    C --> G["4) RBAC inventory check<br/>every protected route in 401/403 matrix"]
    D & E & F & G --> H[Merge allowed only when all 4 pass]
```

1. **Canonical snapshot generation:** Add a CI script that imports `app` (in the Docker Python 3.12 environment) and dumps `app.openapi()` to `artifacts/qa/openapi.json` (do **not** rely on the production HTTP endpoint once `ARC09-GAP-02` disables it).
2. **Documentation sync:** Parse the endpoint tables in `../01_STUDENT_DOCUMENTATION/22_STUDENT_API_MAPPING.md`, `../02_PARENT_DOCUMENTATION/18_PARENT_API_MAPPING.md`, and `../03_SUPERADMIN_DOCUMENTATION/20_SUPERADMIN_API_MAPPING.md`; fail CI if a canonical route is added/removed/renamed without updating its owning map (and `Ref_Docs/openapi.yaml` if kept as a published reference).
3. **Backward-compatibility rules (`ADM-21` §F, `PAR-19` §F):**
   - **Allowed without version bump:** Additive optional request/response fields, new enum values (clients have `unknown` fallback `ARC-05`), bug-fix status codes documented in §D.6.
   - **Blocked without owner sign-off + coordinated client release:** Removing/renaming keys, changing snake_case ↔ camelCase in place, changing `0.0–1.0` vs `0–100` scales, or removing an endpoint.
4. **Deprecation policy:** Mark legacy endpoints `deprecated=True` in FastAPI (like `/api/hermes/quiz/attempt` and `/api/ai/tutor/ask`), keep them working for one release window, and assert zero calls from current Flutter/Web clients.

---

## G. Idempotency, Concurrency & Persistence Test Rules

1. **Idempotency matrix (`QA05-GAP-02`):**

| Operation | Key / Dedupe Mechanism | Same Request Replayed | Conflicting Replay |
|---|---|---|---|
| `POST /api/payment/verify` | `payment_id` + `order_id` (`subscription_service.py:256-273`) | `200` same `subscription_id`, 1 history row | Mismatched signature/owner → `400`/`403`, no mutation |
| `POST /api/payment/webhook` | `webhook_events/{event_id}` (atomic claim `SHR07-GAP-01`) | `200 {duplicate: true}` | Invalid HMAC → `400`; amount mismatch → `400` |
| `POST /api/payment/reconcile/{order_id}` | `order_id` + `payment_id` | `{reconciled: true}` idempotent | Other user's order → `403` |
| `POST /api/hermes/summary/generate/{cid}` | `{child_id}_{date}` doc ID | Returns existing summary (0 extra Gemini calls) | Different `child_id` owner → `403` |
| `POST /api/v1/simulated-calls` & v1 mutations | `Idempotency-Key` header + body hash | Cached status + body (`test_simulated_call_api.py:314`) | Same key + different body → `409 IDEMPOTENCY_CONFLICT` |
| Admin `POST /users/action` (target: `ADM-21` Step 0.6) | `idempotency_key` + `target_id` + `action` | Single grant/XP award | Same key + different `value` → `409` |

2. **Concurrency harness:** Use `httpx.AsyncClient(transport=ASGITransport(app=app))` (or real HTTP against 2 Uvicorn workers in L4) with `asyncio.gather` to fire 10–20 simultaneous requests; assert final stored counts and status codes, never just individual `200`s.
3. **Restart read-back:** Every mutating API integration test in `tests/integration/` / `tests/staging/` must include a read-back assertion after client/session reset (and process restart in L4) per `PAR-20` §G and `ADM-22` §G.

---

## H. Flutter & Cross-Tier Implementation Specification (No Code at This Stage)

1. **Create `Backend/tests/contract/` suite (`QA05-GAP-01`/`02`):**
   - `test_openapi_parity.py`: dumps/normalizes `app.openapi()`, asserts unique `operationId`s, verifies every canonical route appears in `STU-22`/`PAR-18`/`ADM-20`, flags newly introduced untyped `dict` bodies (`ADM20-GAP-04`), and diffs against the previous release's `openapi.json` snapshot for breaking changes.
   - `test_api_contract_matrix.py`: parameterized §D categories across all canonical router groups (auth, validation, sanitization, truthfulness, non-leakage) under `TESTING_MODE=false` with rate limits enabled.
   - `test_pagination_and_idempotency.py`: `limit`/`offset`/cursor boundaries, filter combinations, duplicate submits/verifies/grants, `Idempotency-Key` replay vs. `409`.
   - `test_sse_and_cache_headers.py`: `/api/ai-hub/chat/stream` pre-header `503`, `stage:"error"` + `[DONE]` frames, `/public-stats` cacheability vs. private `no-store`, `429` CORS + `Retry-After` headers.
2. **Share JSON fixtures across all 3 tiers (`QA05-GAP-01`, `ARC-05` Step 6):**
   - Store sanitized request/response fixtures in `Backend/tests/fixtures/contracts/` (and mirror/sync to `Android_App/test/fixtures/contracts/` and `Frontend_Website/test/fixtures/contracts/`).
   - Validate each fixture in Python (`ResponseModel.model_validate`), Dart (`Dto.fromJson`), and TypeScript (real decoder import, `QA-02` Step 3).
3. **Add Flutter & Web client contract tests:**
   - **Flutter:** `test/core/live_contract_test.dart` using `FakeDioAdapter` returning fixture JSON + headers (`429`, `503`, `409`) → asserts `AuthInterceptor`/`ApiErrorMapper`/repository produce exact typed outcomes (`SHR03-T02`, `ARC06-T06`).
   - **Web:** Vitest tests feeding the same fixtures through `api.ts`/`toPanelError` and `src/types/*` decoders.
4. **Retire ad-hoc `curl` script from release process (`QA05-GAP-03`):**
   - Mark `Backend/tests/test_all_endpoints_comprehensive.sh` as legacy/manual-only (or remove after owner approval) so release sign-off relies exclusively on the automated `pytest` + CDP + Flutter gates (`QA-01`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Generate CI OpenAPI snapshot & doc-parity check (`QA05-GAP-01`):** Implement `test_openapi_parity.py` comparing `app.openapi()` against `STU-22`/`PAR-18`/`ADM-20` and the previous snapshot; document the 249 canonical + 86 v1 split | Undocumented routes, phantom client paths, untyped `dict` bodies, or breaking schema changes fail CI | `ADM-21` Wave 0 |
| 2 | **Build canonical API contract matrix (`QA05-GAP-02`/`03`):** Implement `test_api_contract_matrix.py` (§D categories) under `TESTING_MODE=false` with rate limits on; enforce truthful `401`/`403`/`409`/`413`/`415`/`422`/`429`/`503` codes | Status/envelope drift caught across all 249 canonical routes | `SHR-03` Steps 1–3 |
| 3 | **Add pagination, idempotency, concurrency, SSE & cache-header suites (`QA05-GAP-02`):** Implement `test_pagination_and_idempotency.py` & `test_sse_and_cache_headers.py` per §D.7–§D.11 and §G | Duplicate/race/SSE/cache regressions blocked on every PR | `SHR-02` Step 4; `SHR-07` Step 4 |
| 4 | **Create shared JSON contract fixtures across Python, Dart & TS (`QA05-GAP-01`):** Add fixtures + Pydantic/Dart/TS validation tests (`FakeDioAdapter` + Vitest) | Client/server DTO drift caught in Tier 1 on all platforms | `ARC-05` Step 6; `QA-02` Step 3 |
| 5 | **Add Firestore read-count & p95 API budgets in staging (`QA05-GAP-04`):** Instrument test Firestore client to count document reads per request; assert `≤ 2 × page_size + 10` and p95 <800ms on 500-parent/5k-txn seed (`ADM-21` Step 6.3); retire `curl` script from release docs | Real-Firestore performance contracts enforced nightly | `QA-04` Step 4 |

---

## J. API-Testing Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA05-T01` | Route inventory accuracy (`QA05-GAP-01`) | CI inventory accounts for all **335** decorators (249 canonical + 86 v1) + dual `/api/verify/*` mounts + ops endpoints; 0 undocumented or phantom routes |
| `QA05-T02` | OpenAPI ↔ Dart ↔ TS fixture parity (`ARC05-T06`) | Every shared fixture validates in Pydantic, parses in Dart `fromJson`, and decodes in TS without error |
| `QA05-T03` | Breaking-change guard | Removing/renaming a response key or tightening a request field without an approved version/coordinated release fails `test_openapi_parity.py` |
| `QA05-T04` | Uniform `401` & `WWW-Authenticate` | Every protected canonical route returns `401` + `WWW-Authenticate: Bearer` for missing/expired/revoked/refresh-as-access tokens (`SHR03-T03`) |
| `QA05-T05` | Complete RBAC & BOLA matrix (`ADM-22` §F) | 100% of 36 admin + 8 vector/embedding routes and all Student/Parent mutating routes return `403` for wrong-role and cross-user callers with zero mutation |
| `QA05-T06` | Truthful failure status codes (`ADM02-GAP-02`, `ADM10-GAP-03`, `ADM16-GAP-04`, `PAR15-GAP-05`) | Forced Firestore/provider failures return `503`/`409`/`403` — never `200` zeroed KPIs, `201` failed flashcards, or `500` cross-account verify |
| `QA05-T07` | Sanitized list payloads (`ADM20-GAP-03`) | Recursive JSON scan finds 0 `correct_answer`, `solutionHtml`, `password_hash`, `token`, or `refresh_token` keys in any list endpoint response |
| `QA05-T08` | Pagination & filter consistency | Multi-page traversal yields exactly `total` unique rows in deterministic order across `/users`, `/questions`, `/payments/report`, `/pyq-reports`, `/analytics`, `/diagnostic-test` |
| `QA05-T09` | Idempotency & concurrency safety (`§G.1`) | Duplicate `/verify`, webhooks, summary generation, and admin actions produce exactly 1 mutation; conflicting `Idempotency-Key` → `409` |
| `QA05-T10` | SSE contract (`SHR04-T01`) | Pre-header `503` when unconfigured; `stage:"error"` + `error` + `[DONE]` on mid-stream failure; clean `[DONE]` on success; cancellation stops generator |
| `QA05-T11` | Rate-limit & cache headers (`SHR03-T01`, `ADM16-GAP-05`) | `429` includes CORS + `Retry-After` + `X-RateLimit-*`; `/public-stats` cacheable; private `/api/*` `no-store`; `/ready` exempt |
| `QA05-T12` | Real-Firestore read & latency budgets (`QA05-GAP-04`) | On staging seed, list endpoints read ≤ `2 × page_size + 10` docs and meet p95 <800ms; `curl` script no longer referenced in release gates |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA05-GAP-01` (P1 — No automated OpenAPI ↔ `Ref_Docs/openapi.yaml` ↔ Markdown maps ↔ Dart/TS parity gate across 335 routes):**
   - **Evidence:** AST scan of `Backend/routers/*.py` (35 routers, 335 decorators) + hidden `/api/verify/*` dual mount (`main.py:379-388`); `test_phase9_performance.py:42-50` checks only `operationId` uniqueness.
   - **Required fix:** Steps 1 & 4.

2. **`QA05-GAP-02` (P1 — Missing uniform negative, pagination, idempotency, concurrency, SSE & cache-header contract suites for canonical `/api/*`):**
   - **Evidence:** Existing coverage is concentrated in v1 (`test_simulated_call_api.py`, `test_planner_api.py`) and a few SuperAdmin `limit` checks (`test_phase4_superadmin.py:206-229`).
   - **Required fix:** Steps 2–3.

3. **`QA05-GAP-03` (P1 — Status/envelope truthfulness drift & 650-line ad-hoc `curl|grep` script outside CI):**
   - **Evidence:** `Backend/tests/test_all_endpoints_comprehensive.sh`; pinned `200`+`0` KPIs (`test_phase4_superadmin.py:107-111`), `201` on failed flashcards (`ADM10-GAP-03`), `200` on failed config write (`ADM16-GAP-04`), `500` on cross-account verify (`PAR15-GAP-05`).
   - **Required fix:** Steps 2 & 5.

4. **`QA05-GAP-04` (P2 — In-memory-only latency checks & ISO-string seeds miss Firestore read amplification and timestamp drift):**
   - **Evidence:** `test_phase9_performance.py:52-71` (`< 5.0s` in-memory); `test_phase7_payments.py:68-69` (ISO strings).
   - **Required fix:** Step 5 (`QA-04` Step 3).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation (optional, owner approval required):** Add property-based / fuzz API testing with **Schemathesis** against the CI-generated OpenAPI schema in a nightly job to auto-discover unhandled `500`s on boundary inputs — never run fuzzing against production.
- **Recommendation:** Keep `/api/v1/*` contract tests running in CI so existing v1 functionality doesn't regress while Flutter MVP stays exclusively on canonical `/api/*` (`REC-02`).
- **Recommendation:** Assign each persona API map (`STU-22`, `PAR-18`, `ADM-20`) an owner in PR review so every backend route change updates its contract table and shared fixtures in the same PR.
