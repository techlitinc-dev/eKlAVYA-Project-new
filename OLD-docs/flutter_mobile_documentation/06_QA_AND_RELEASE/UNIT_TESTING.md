# QA-02 — Unit Testing Specification (Backend, Flutter & Web)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-02` |
| **Module Name** | Unit Testing Standard: Pure Functions, Validators, DTO/Mappers, Error Normalizers, Domain Services & Isolated Repository/Service Logic |
| **Persona** | **QA & Release (Shared)** — FastAPI (`pytest`), Flutter (`flutter_test`), React Web (Vitest / Node test runner) |
| **Priority** | **P1** (**Web unit tests clone production decoders/helpers instead of importing real modules** `QA02-GAP-01`; **missing boundary tests for live error envelopes, strict DTO decode failures, CSPRNG OTPs, CSV/cutoff/question preservation, wall-clock exam clock & cache-write isolation** `QA02-GAP-02`; **broad `pytest.raises(Exception)`, singleton cache leakage & missing coverage tooling** `QA02-GAP-03`) |
| **Dependencies** | `QA-01` (`TESTING_STRATEGY.md` Tiers 0–1 & §E coverage gates), `ARC-02` (`ARCHITECTURE_PATTERN.md`), `ARC-05` (`DATA_MODELS.md`), `ARC-06` (`REPOSITORY_LAYER.md`), `ARC-07` (`SERVICE_LAYER.md`), `ARC-09` (`SECURITY_GUIDELINES.md`) |
| **Current implementation status** | **Partially implemented.** **Backend:** 9 token-service unit tests (`test_token_service.py`) + 115 `monkeypatch`/`patch` call sites across 22 test files, but no `pytest-cov`/`pytest-mock`/`respx` and broad `raises(Exception)` assertions. **Flutter:** Strong pure-Dart unit tests for `ChildProfileValidators`, `ApiErrorMapper`, DTOs, and `FakeSecureStorage` — **but** error-mapper tests miss the live `core/errors.py` override and string-`error` `429`, and DTO tests tolerate coercive `0` defaults. **Web:** `node --test` files **re-implement production decoders/helpers inside the test file** (`analytics.test.mjs:22-60`, `superadmin.test.mjs:19-87`) rather than importing the real TypeScript modules |
| **Source files analysed** | `Backend/tests/test_token_service.py`, `Backend/tests/conftest.py`, `Backend/pytest.ini`, `Backend/requirements.txt:36-43`, `Backend/tests/{test_phase4_superadmin,test_phase7_payments,test_phase5_ai_governance}.py` (mock patterns), `Android_App/test/features/child/child_profile_validators_test.dart`, `Android_App/test/core/api_error_mapper_test.dart`, `Android_App/test/helpers/fake_secure_storage.dart`, `Android_App/pubspec.yaml:49-63`, `Frontend_Website/test/{analytics,superadmin}.test.mjs` |

---

## B. Module Purpose & Unit-Test Scope

- **Definition:** A **unit test** verifies one pure function, validator, DTO mapper, error normalizer, domain service, or single class orchestration with all I/O (HTTP, Firestore, clock, randomness, secure storage, plugins) replaced by in-memory fakes/mocks.
- **Performance & determinism budget:**
  - **< 10ms per test** on average; **zero** real sockets, DNS, subprocesses, browser windows, Firebase emulators, or wall-clock `sleep`.
  - Entire Tier 1 unit suite must finish in **< 60s (Backend)**, **< 90s (Flutter)**, and **< 20s (Web)** on CI (`QA-01` §E).
  - 100% repeatable across Python 3.12 & 3.14, UTC & IST (`TZ=Asia/Calcutta`), and random test ordering.
- **Why unit tests matter here:** Every P0/P1 bug found in this audit — positive CSV `negativeMarks` (`ADM12-GAP-02`), cutoff sibling overwrite (`ADM10-GAP-01`), `200` zeroed KPIs (`ADM02-GAP-02`), `0–100` progress clamp (`SHR11-GAP-01`), `429` string-error drop (`SHR03-GAP-01`), decrementing exam timer (`ARC07-GAP-01`), and cache-write `500`s (`ARC06-GAP-03`) — is cheapest to catch at the unit boundary.

---

## C. Existing Unit-Test Audit (Source-Verified)

### C.1 Backend (`pytest`)

- **Good examples:**
  - `test_token_service.py:26-60` verifies true UTC `iat`/`exp` epochs (guarding against naive `utcnow()` on IST servers) and 24h/30d lifetimes across Student, Parent, SuperAdmin, and Refresh tokens.
  - 115 `monkeypatch.setattr` / `patch(...)` call sites across 22 files isolate Gemini, Razorpay, Firestore failures (`test_phase4_superadmin.py:100-112`), and AI mock flags (`test_phase5_ai_governance.py:159-239`).
- **Confirmed weaknesses (`QA02-GAP-03`):**
  - `test_token_service.py:17` manually calls `sys.path.insert(0, ...)` despite `pytest.ini:7` (`pythonpath = .`).
  - `:83, 88` uses `with pytest.raises(Exception):` — too broad: a `ValueError` from missing `JWT_SECRET` or a `TypeError` bug also passes. Must assert `jwt.ExpiredSignatureError` / `jwt.InvalidTokenError`.
  - No `pytest-cov`, `pytest-mock`, or `respx` in `requirements.txt:36-43`; `requests.post` (`login_service.py:259`) and `google.generativeai` calls lack a uniform HTTP mock fixture.
  - **Missing unit tests (`QA02-GAP-02`):** `secrets.choice` OTP generation & log non-leakage (`SHR01-GAP-01`), `http_error_handler` code mapping & header forwarding (`SHR03-GAP-01`), plan-deactivation grandfathering (`ADM07-GAP-02`), `PUT /questions/{id}` patch preservation (`ADM12-GAP-01`), CSV `negativeMarks`/NAT/`published=false` (`ADM12-GAP-02`), cutoff category merge (`ADM10-GAP-01`), `_extract_json` edge cases (`SHR09-GAP-04`), and `retry_with_backoff` not retrying `429` (`SHR09-GAP-04`).

### C.2 Flutter (`flutter_test`)

- **Good examples (keep as templates):**
  - `child_profile_validators_test.dart:5-73`: exhaustive boundary checks (`null`, `''`, whitespace, min−1, min, max, max+1, invalid chars).
  - `api_error_mapper_test.dart:7-90`: envelope parsing + `DioException` mapping.
  - `test/helpers/fake_secure_storage.dart:4-90`: clean in-memory `FlutterSecureStorage` fake.
- **Confirmed gaps (`QA02-GAP-02`):**
  - `api_error_mapper_test.dart` tests `{"detail": ...}` and `{"error": {...}}` shapes **but not** the live `core/errors.py` mislabeled `code: "VALIDATION_ERROR"` on `401`/`403`, `error.details.errors` `422` shape, or **string-`error` `429`** (`{"error": "RATE_LIMIT_EXCEEDED", "retry_after": 42}`) (`SHR03-T02`).
  - DTO tests do not assert `FormatException` on missing/renamed required IDs/scores (`ARC05-T02`), answer-key exclusion in `Question.toJson()` (`ARC05-T04`), admin camelCase fixtures, or float-INR→paise conversion.
  - No unit tests yet for `normalizeProgressFraction` (`SHR11-GAP-01`), `ExamClockService` (`ARC07-GAP-01`), `BackoffPoller` (`ARC07-GAP-04`), `ClipboardService` (`ARC07-GAP-02`), `guardCacheWrite` isolation (`ARC06-GAP-03`), or `LocalUserDataPurger` (`ARC02-GAP-03`).

### C.3 Web (`node --test` → Vitest)

- **`QA02-GAP-01` (P1 — Cloned-logic unit tests):**
  - `Frontend_Website/test/analytics.test.mjs:22-60` explicitly comments *"Replicate decoders from src/types/analytics.ts for testing in Node ESM environment"* and re-defines `toNum`, `toNullableNum`, `normalizePriority`, `decodeAnalyticsOverview`, etc. inside the test file.
  - `superadmin.test.mjs:19-87` re-defines `logLocalAudit` and `toPanelError` instead of importing `src/superadmin/api.ts`.
  - **Impact:** Production TypeScript decoders/error mappers can break or regress while `npm test` stays 100% green.
- **Root cause:** `package.json` has no Vitest/TS runner configured for importing `.ts`/`.tsx` source directly with DOM/Web API mocks (`ADM22-GAP-01`).

---

## D. Unit-Test Design Rules & Naming Conventions

1. **AAA structure (Arrange → Act → Assert):** One logical behavior per test; avoid multiple unrelated `act` blocks in one test.
2. **Naming:**
   - **Python:** `test_<function_or_method>_<condition>_<expected>` inside `class Test<Component>` (e.g., `test_import_csv_negative_marks_defaults_to_minus_one`).
   - **Dart:** `group('<ClassName>', () { test('<method>: <condition> → <expected>', ...) })`.
   - **TypeScript (Vitest):** `describe('<module>', () => { it('<function>: <condition> → <expected>') })`.
3. **Boundary-value tables over single happy paths:** Always test `null`/`None`, empty string/list, min−1, min, max, max+1, wrong type, malformed encoding, and unknown enum values.
4. **Inject time & randomness:**
   - Never call `DateTime.now()`/`datetime.now()` inside testable logic without an injectable clock (`ARC-07` §D.3) or `freezegun`/`monkeypatch` of the module's clock.
   - For OTP tests, mock `secrets.choice` to verify alphabet/length **and** assert the production code calls `secrets`, not `random`.
5. **Isolate global/singleton state:**
   - **Backend:** Autouse fixture resetting `core.config.reset_settings_cache()`, `token_service` env, `GeminiClient` `_gemini_client_cache`, and `rate_limiter` deques between tests (`QA02-GAP-03`).
   - **Flutter:** Fresh `ProviderContainer` + `FakeSecureStorage` per test; dispose containers in `tearDown`/`addTearDown` (`ARC-03` §H.6).
   - **Web:** `vi.restoreAllMocks()` / fresh `localStorage`/`sessionStorage` stubs in `beforeEach`; **import the real exported function** — never copy production logic into a test (`QA02-GAP-01`).

---

## E. Mandatory Unit-Test Catalog (Priority Order)

### E.1 Backend Unit Tests (`Backend/tests/unit/` + existing modules)

| Unit Under Test | Required Cases (Positive + Negative + Boundary) | Gap ID Covered |
|---|---|---|
| `token_service` | Exact `ExpiredSignatureError` / `InvalidTokenError` (not broad `Exception`); `alg: none` rejected; refresh token rejected as access; missing/placeholder/short prod secret → `ValueError`; canonical `role` + `jti` claims (`SHR01-GAP-06`) | `QA02-GAP-03`, `SHR-01` |
| `verification_service` OTP generation & hashing | Uses `secrets.choice` (alphabet `A–Z0–9` len 6 email; `0–9` len 6 phone); 10-min expiry boundary (9:59 valid, 10:01 expired); single-use consumption; zero plaintext code in `caplog` | `SHR01-GAP-01` |
| `core/errors.py` handlers | `HTTPException(401/403/404/409/422/500)` → status-derived `code` (not blanket `VALIDATION_ERROR`); `exc.headers` (`WWW-Authenticate`) forwarded; `422` `ctx` exceptions stringified | `SHR03-GAP-01` |
| `FeatureGatingService` & `SubscriptionService` | Student-own > parent-inherited > free precedence; expired/revoked → free; **deactivated plan retains subscriber entitlements** (`ADM07-GAP-02`); `₹0` paid override rejected; override read failure → `503` (not silent base price) | `ADM07-GAP-02`/`04`, `SHR06-GAP-02` |
| `PaymentService` & webhook/reconcile helpers | HMAC signature verify; **ownership checked before `handle_payment_failure`**; order-time price snapshot vs. live plan edit; `payment.failed`/refund transitions; `order.paid` `awaiting_payment_captured` retryable | `STU18-GAP-05`, `ADM07-GAP-01`, `SHR07-GAP-01` |
| `superadmin_router` question/CSV/cutoff helpers | Partial `PUT /questions/{id}` preserves `status`/`official`/`sourceRef`; CSV `negativeMarks` default `-1`, `published=False`, NAT parsing; cutoff merge preserves sibling categories & `404` unknown branch | `ADM12-GAP-01`/`02`, `ADM10-GAP-01` |
| `ai_contract` & `gemini_client` | `require_provider` `503`; `estimate_payload` disclaimer present; `retry_with_backoff` retries `503`/timeout **but not `429`**; `_extract_json` fenced/prose/truncated JSON | `SHR09-GAP-04`, `GAP-049` |
| Upload validators (`SHR-08`) | Magic-byte sniffing (PDF/JPEG/PNG/WebP vs spoofed); streaming byte cap `413` before full read; filename sanitization (`../../etc` → basename); Pillow pixel bomb guard | `SHR08-GAP-02` |

### E.2 Flutter Unit Tests (`Android_App/test/`)

| Unit Under Test | Required Cases | Gap ID Covered |
|---|---|---|
| `core/utils/json_parsing.dart` (`ARC-05`) | `reqString`/`reqInt`/`reqDouble` accept valid `int`/`double`/numeric-string; reject `null`/`"abc"`/renamed key with `FormatException`; `optInt`/`optDouble` preserve `null`; `stringListOrSingle`; `utcDateTime` vs `localDate` (`"2026-12-16"` never shifts day in `TZ=America/New_York` or `Asia/Calcutta`); float INR → exact paise | `ARC05-GAP-02`, `PAR02-GAP-01` |
| `ApiErrorMapper` (`core/network/`) | All **4 live envelopes** (`SHR-03` §C.2): `401`/`403` `error.code` overridden to `AUTHENTICATION_REQUIRED`/`PERMISSION_DENIED`; `error.details.errors` → `fieldErrors`; string-`error` `429` + `Retry-After` header → `retryAfter`; `x-request-id` header precedence; Dio timeout/connectionError/badCertificate → `network` | `SHR03-GAP-01` |
| `normalizeProgressFraction` (`SHR-11`) | `0.0→0`, `0.5→0.5`, `1.0→1`, `75 (pct)→0.75`, `-5→0`, `120→1.0`, `null` handling | `SHR11-GAP-01`, `PAR12-GAP-04` |
| DTOs & `toDomain()` mappers | `LoginResponse` without `refresh_token` → SuperAdmin session; `Question.toJson()` has **no** `correct_answer`; admin camelCase `examId`/`statementHtml`/`totalCount`; unknown enum → `unknown` with raw value kept; redacted `toString()` | `SHR01-GAP-05`, `ARC05-GAP-03` |
| `ExamClockService` (`ARC-07`) | Fake clock jump +10 min while backgrounded → remaining drops by exactly 10 min; `remaining <= 0` fires `onExpired` once; server deadline wins over skewed local clock | `ARC07-GAP-01` |
| `BackoffPoller` (`ARC-07`) | `404` → continues; `200` → completes; **`401`/`403` → terminal immediately**; `503`/timeout → backs off `[1,3,6,12,24,30]`s until 5-min cap; cancel stops promptly | `ARC07-GAP-04` |
| `ClipboardService` & `LogSanitizer` (`ARC-07`) | Sensitive copy schedules clear at 60s; newer clipboard content **not** overwritten; `signature`/`id_token`/`code`/`api_key`/raw JWT/`Bearer` redacted | `ARC07-GAP-02`/`03` |
| `guardApiCall` & `guardCacheWrite` (`ARC-06`) | `DioException` → typed `ApiError`; `TypeError` → `decode`; `guardCacheWrite` throw swallowed + logged, never fails `ApiSuccess` | `ARC06-GAP-02`/`03` |
| `LocalUserDataPurger` (`ARC-02`) | Purges `draft:{A}:*`, `cache:{A}:*`, legacy `last_schedule_*`/`submitted_*` on A logout; leaves Parent session & B's keys untouched | `ARC02-GAP-03` |

### E.3 Web Unit Tests (`Frontend_Website/src/**/*.test.ts` via Vitest)

| Unit Under Test | Required Cases | Gap ID Covered |
|---|---|---|
| `src/types/analytics.ts` decoders (**real import**) | Import actual exported decoders; `overview.*` mapping (`PAR06-GAP-01`), `toNum`/`toNullableNum` boundaries, `normalizePriority`/`normalizePerformance`, invalid payload throw | `QA02-GAP-01`, `PAR06-GAP-01` |
| `src/lib/api.ts` (`getActiveToken`, `extractErrorMessage`/`normalizeApiError`) | Per-tab `sessionStorage.eklavya_tab_role` wins over global pointer; `error.message`, `detail` string/array, `429` `retry_after`, `422` `details.errors`; `isSessionCoherent` (`AuthProvider.tsx:34-51`) | `SHR01-GAP-04`, `SHR03-GAP-01` |
| `src/superadmin/api.ts` `toPanelError` (**real import**) | Import real `toPanelError`; `422` field list, `429` retry-after, `status:false` outage envelope, network `Error` | `ADM22-GAP-01` |
| Guards & pure helpers (`RequireSuperadmin`, `resolveChildTabIndex` equivalent, savings calculator) | `sanitizeInternalRedirect` blocks `https://evil.example` & `//evil.example`; yearly savings `(12*monthly - yearly)/100` = `1989` (`STU18-GAP-09`); `formatDate` invalid → `—` | `ADM19-GAP-02`, `STU18-GAP-09` |

---

## F. Mocking, Fakes & Test-Double Rules

| Test Double | When to Use | Backend (`pytest`) | Flutter (`flutter_test`) | Web (Vitest) |
|---|---|---|---|---|
| **Pure value / fixture** | DTOs, JSON payloads, domain inputs | Dict literals / `test/fixtures/*.json` | `test/fixtures/*.json` + const constructors | JSON fixtures / factory builders |
| **Fake (in-memory implementation)** | Storage, preferences, repositories, clocks | `InMemoryFirestoreClient` (with added `transaction()` `SHR02-GAP-04`), dict-backed repos | `FakeSecureStorage`, `SharedPreferences.setMockInitialValues({})`, `FakeClock`, fake repositories | In-memory `Storage` stub (`Map`-backed) |
| **Stub (canned answers)** | External HTTP / SDK calls | `httpx.MockTransport` (or `respx` if approved), `monkeypatch` on `get_gemini_client` / `RazorpayClient` | `FakeDioAdapter` / `Dio` with custom `HttpClientAdapter` returning `ResponseBody` | `vi.stubGlobal('fetch', vi.fn())` / MSW (if approved) |
| **Mock (interaction assertion)** | Verify call count, args, or **zero** calls (e.g., quiet-day 0 Gemini calls, single-flight 1 refresh) | `unittest.mock.Mock` / `AsyncMock` / `monkeypatch` (`pytest-mock` optional) | `mocktail` (`verify(() => repo.get(...)).called(1)`, `verifyZeroInteractions`) | `vi.fn()` (`toHaveBeenCalledTimes(1)`) |

**Strict rules:**
1. **Never mock the unit under test** — mock only its collaborators at the boundary (HTTP adapter, Firestore client, clock, storage, plugin gateway).
2. **Assert both result AND side effects:** For failure paths, verify **zero** writes occurred (`verifyNever(() => subRepo.activate(...))`, `mock_gemini.assert_not_called()`, no `audit_events` `success` row).
3. **No real HTTP in unit tests:** Add a CI guard or autouse fixture that fails any unit test attempting real socket/DNS connections (`socket.socket` guard in Python; `HttpOverrides` deny in Dart; `vitest` `server.listen` MSW error / fetch guard).

---

## G. Coverage, Mutation Spot-Checks & Speed Gates

1. **Coverage thresholds (`QA-01` §E):**
   - Backend: ≥85% lines / ≥75% branches overall; **≥95%** on `token_service.py`, `auth_middleware.py`, `testing_auth.py`, `payment_service.py`, `subscription_service.py`, `feature_gating_service.py`, `core/errors.py`.
   - Flutter: ≥80% lines on `core/network`, `core/session`, `core/services`, `core/utils`, `features/*/data`, and controllers.
   - Web: ≥80% lines on `src/lib/`, `src/types/`, `src/context/`, `src/components/glass/`, `src/superadmin/api.ts`.
2. **Mutation spot-checks (run before merging test suites — proves tests aren't vacuous):**
   - Flip CSV default `negativeMarks` from `-1` to `+1` → a backend unit test **must fail** (`ADM12-GAP-02`).
   - Remove `expected_parent_id` check in `verify_and_activate` → a unit test **must fail** (`STU18-GAP-05`).
   - Change `ApiErrorMapper` to throw away `retry_after` on `429` → Flutter/Web unit tests **must fail** (`SHR03-GAP-01`).
   - Change `ExamClockService` from `endAt - now()` to `-1` per tick → background-jump unit test **must fail** (`ARC07-GAP-01`).
   - Re-introduce a cloned decoder in a Web test → code-review/CI grep for `Replicate decoders` / duplicated helper definitions **must fail** (`QA02-GAP-01`).
3. **Determinism matrix:** Run backend unit tests with `TZ=UTC` and `TZ=Asia/Calcutta` (`test_token_service.py` UTC guarantee); run Flutter DTO date tests across two timezones; run Web tests with fake timers (`vi.useFakeTimers()`) for debounce/countdown/auto-clear.

---

## H. Flutter & Cross-Tier Implementation Specification (No Code at This Stage)

1. **Eliminate cloned Web unit tests (`QA02-GAP-01`):**
   - Configure Vitest (`vitest.config.ts` using the existing Vite React/ESM alias from `vite.config.ts:15-24`) to import `.ts`/`.tsx` source directly.
   - Rewrite `test/analytics.test.mjs:22-60` and `test/superadmin.test.mjs:19-87` to **import** `decodeAnalyticsOverview`, `toPanelError`, etc. from `src/` and delete the duplicated implementations; keep any still-valid Node-only tests on `node --test` until migrated.
2. **Add backend unit-test hygiene & pure-service suites (`QA02-GAP-02`/`03`):**
   - Remove `sys.path.insert` from `test_token_service.py:17`; replace `pytest.raises(Exception)` with `pytest.raises(jwt.ExpiredSignatureError)` / `pytest.raises(jwt.InvalidTokenError)`.
   - Add an autouse fixture in `tests/conftest.py` snapshotting/restoring env + calling `reset_settings_cache()` and clearing `_gemini_client_cache` / rate-limiter deques after each test.
   - Create `Backend/tests/unit/` for the pure service/converter tests in §E.1 (no `TestClient` startup cost); add `pytest-cov` (owner-approved) and `httpx.MockTransport` helpers.
3. **Expand Flutter unit suites (`QA02-GAP-02`):**
   - Add `test/core/json_parsing_test.dart`, `test/core/exam_clock_service_test.dart`, `test/core/backoff_poller_test.dart`, `test/core/clipboard_service_test.dart`, `test/core/local_user_data_purger_test.dart`, and `test/core/guard_api_call_test.dart`.
   - Extend `test/core/api_error_mapper_test.dart` with the 4 live-envelope cases (`SHR03-T02`) and `test/features/payment/` + `test/features/superadmin/` DTO/domain-mapper tests using `test/fixtures/`.
   - Set `TestWidgetsFlutterBinding.ensureInitialized()` + `HttpOverrides` deny in `test/flutter_test_config.dart` (Flutter's automatic test-config entrypoint) so no unit/widget test accidentally opens a real socket.
4. **Wire coverage & speed reporting in CI:** Emit `coverage.xml` (Backend), `coverage/lcov.info` (Flutter), and `coverage/lcov.info` (Web) into `artifacts/qa/` with threshold checks (`QA-01` §E).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix backend unit-test isolation & assertion precision (`QA02-GAP-03`):** Autouse env/singleton reset fixture; remove `sys.path.insert`; narrow `raises(Exception)` to JWT exceptions; add `TZ=UTC` + `TZ=Asia/Calcutta` CI legs | Order-independent backend unit tests with precise failure diagnostics | None |
| 2 | **Write backend pure-service unit suites (`QA02-GAP-02`):** Cover §E.1 (OTP CSPRNG/log hygiene, error handler mapping/headers, entitlement grandfathering, payment ownership-before-failure & snapshot price, question/CSV/cutoff preservation, AI retry/JSON, upload magic bytes/caps) | Every Wave 0 backend fix protected by fast pure unit tests | `ADM-21` Wave 0 |
| 3 | **Replace cloned Web tests with real-module Vitest unit tests (`QA02-GAP-01`):** Configure Vitest; delete cloned decoders/helpers in `analytics.test.mjs` & `superadmin.test.mjs`; cover §E.3 | Web unit tests fail when production decoders/mappers break | Owner Vitest approval (`QA-01` Step 3) |
| 4 | **Expand Flutter unit suites & block real sockets (`QA02-GAP-02`):** Add `flutter_test_config.dart` HTTP deny; cover §E.2 (strict JSON, live error envelopes, progress fraction, DTO security, exam clock, poller, clipboard, sanitizer, cache purge, guard helpers) | ≥80% Flutter data/core coverage; zero real network in unit tests | `ARC-05`–`ARC-07` specs |
| 5 | **Enforce coverage, mutation spot-checks & runtime budgets in CI:** Wire lcov/XML thresholds + §G.2 mutation checks into `verify_release.sh` / `release-gate.yml`; upload reports to `artifacts/qa/` | CI fails on coverage drop or vacuous tests; Tier 1 finishes within budget (`QA-01` §E) | Steps 1–4 |

---

## J. Unit-Testing Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA02-T01` | Zero cloned production logic in tests (`QA02-GAP-01`) | `Frontend_Website/test/` imports real `src/` exports; 0 `Replicate decoders` / local `function toPanelError` clones |
| `QA02-T02` | Zero real network in Tier 1 unit tests | Unit suites pass with network disabled / `HttpOverrides` deny active |
| `QA02-T03` | Precise backend auth exceptions (`QA02-GAP-03`) | Expired → `ExpiredSignatureError`; bad signature/`alg:none`/malformed → `InvalidTokenError`; missing secret → `ValueError` |
| `QA02-T04` | Singleton & env isolation across tests (`QA02-GAP-03`) | Running the full backend suite in random order (`-p no:randomly` vs shuffled) yields identical results |
| `QA02-T05` | All 4 live error envelopes covered on both clients (`SHR03-T02`) | Flutter & Web unit tests cover `HTTPException` override, `422` `details.errors`, string-`error` `429` + `retry_after`, and `500` `INTERNAL_ERROR` |
| `QA02-T06` | Strict DTO decode vs. optional null (`ARC05-T02`) | Missing required `order_id`/`total_score` → `FormatException`; optional `confidence`/`pipeline_lag_seconds` → `null` |
| `QA02-T07` | Answer-key & secret redaction (`ARC05-T04`, `ARC07-GAP-03`) | `Question.toJson()` omits `correct_answer`; `LogSanitizer` redacts signatures, ID tokens, OTP codes, API keys, and JWTs |
| `QA02-T08` | Non-destructive CMS & payment ownership unit proofs (`ADM12-GAP-01`/`02`, `STU18-GAP-05`) | Draft stays draft on edit; CSV `negativeMarks=-1` & `published=false`; sibling cutoffs preserved; cross-account verify never calls `handle_payment_failure` |
| `QA02-T09` | Wall-clock timer & poller classification (`ARC07-GAP-01`/`04`) | Fake-clock background jump exact; `401`/`403` stop poller immediately; `429` not blindly retried by Gemini client |
| `QA02-T10` | Cache-write isolation & logout purge (`ARC06-GAP-03`, `ARC02-GAP-03`) | Throwing local write keeps `ApiSuccess`; purging Student A leaves Parent & Student B data intact |
| `QA02-T11` | Coverage thresholds met (`QA-01` §E) | Backend ≥85%/75% (≥95% auth/payment); Flutter & Web ≥80% on target modules |
| `QA02-T12` | Speed & determinism budget | Backend unit tier <60s, Flutter <90s, Web <20s; passes under both `TZ=UTC` and `TZ=Asia/Calcutta` |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA02-GAP-01` (P1 — Web unit tests clone production decoders/helpers instead of importing the real modules):**
   - **Evidence:** `Frontend_Website/test/analytics.test.mjs:22-60` (*"Replicate decoders from src/types/analytics.ts"*); `test/superadmin.test.mjs:19-87` (local copies of `logLocalAudit` and `toPanelError`).
   - **Required fix:** Step 3 (Vitest importing real TypeScript exports).

2. **`QA02-GAP-02` (P1 — Missing boundary unit tests for live error envelopes, strict DTO parsing, CSPRNG OTPs, CMS/payment integrity, wall-clock timer, poller & cache isolation):**
   - **Evidence:** `api_error_mapper_test.dart` lacks live-envelope/`429` `retry_after` cases (`SHR03-T02`); `test_token_service.py` / `test_phase4_superadmin.py` don't cover §E.1 pure units.
   - **Required fix:** Steps 2 & 4.

3. **`QA02-GAP-03` (P2 — Broad `pytest.raises(Exception)`, redundant `sys.path.insert`, singleton/env leakage risk & missing coverage tooling):**
   - **Evidence:** `test_token_service.py:17, 83, 88`; `Backend/requirements.txt:36-43` (no `pytest-cov`); `core/config.py` / `gemini_client.py:72-73` module-level caches.
   - **Required fix:** Steps 1 & 5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Owner approvals needed:** `pytest-cov` (Backend) and `vitest` + `@vitest/coverage-v8` (Web) as dev dependencies; no runtime dependencies are added by this spec.
- **Recommendation:** Keep unit tests close to the code they verify (`Backend/tests/unit/`, `Android_App/test/` mirroring `lib/`, co-located `*.test.ts` or `Frontend_Website/test/unit/`), and run the mutation spot-checks in §G.2 whenever a P0/P1 regression test is added.
- **Recommendation:** Avoid mocking Pydantic models or Dart DTOs — construct real immutable values so schema changes break compilation/parsing immediately.
