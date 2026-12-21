# QA-04 — Integration Testing Specification (Client ↔ API ↔ Firestore ↔ Providers)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-04` |
| **Module Name** | Integration Testing Standard: Multi-Component Backend Flows, Flutter Dio/Session↔FastAPI, Web CDP↔FastAPI, Razorpay/Gemini/SMTP Boundaries & Multi-Worker Firestore Durability |
| **Persona** | **QA & Release (Shared)** — Student, Parent, SuperAdmin across FastAPI, Flutter, React Web, Firestore, Razorpay, Gemini & SMTP |
| **Priority** | **P1** (**all 4 QA scripts hardcode `Backend/venv_linux/bin/python3` & CDP pins misleading `"LIVE MONITORING ACTIVE"` banner** `QA04-GAP-01`; **Flutter `integration_test/` injects fake sessions/repos — zero live client↔server traffic** `QA04-GAP-02`; **backend integration seeds ISO strings into in-memory store — misses timestamp drift, transactions & 2-worker races** `QA04-GAP-03`; **live Razorpay `rzp_test_*`, SMTP & Gemini integration not automated** `QA04-GAP-04`) |
| **Dependencies** | `QA-01` (`TESTING_STRATEGY.md` Tiers 1.5–4), `QA-02` (`UNIT_TESTING.md`), `QA-03` (`WIDGET_TESTING.md`), `ARC-02`–`ARC-07`, `ARC-09`; persona E2E criteria in `STU-24`, `PAR-20`, `ADM-22` |
| **Current implementation status** | **Partially implemented.** **Backend:** Strong multi-component `TestClient` suites (`test_phase7_payments.py`, `test_subscriptions_all_roles.py`, `test_phase4_superadmin.py`, `test_phase6_exam_prep.py`) exercising routers → services → `InMemoryFirestoreClient` with real HS256 JWTs. **Web:** Zero-dependency Node 22 CDP scripts (`e2e_browser_check.mjs` ~37 checks, `e2e_subscription_flow.mjs`, `e2e_lavender_screenshots.mjs`) driving real Chrome against spawned FastAPI + Vite. **Flutter:** 7 `integration_test/` files — **all fake sessions/repositories** except a 13-line launch smoke (`PAR20-GAP-03`). **All 4 QA scripts hardcode `venv_linux/bin/python3`**, breaking clean CI runners |
| **Source files analysed** | `scripts/verify_release.sh:48`, `scripts/e2e_browser_check.mjs` (`:150, 181-469`), `scripts/e2e_subscription_flow.mjs` (`:39-117`), `scripts/e2e_lavender_screenshots.mjs:41-60`, `Android_App/integration_test/{app_flow_test,test_taking_flow_test,scheduling_flow_test}.dart`, `Android_App/test/features/{child/test_taking_flow_test,analytics/analytics_flow_test,schedule/schedule_flow_test}.dart`, `Backend/tests/{test_phase7_payments,test_subscriptions_all_roles,test_phase4_superadmin,test_phase6_exam_prep,conftest}.py`, `.github/workflows/release-gate.yml` |

---

## B. Module Purpose & Integration Scope

- **Definition:** **Integration testing** verifies that two or more real architectural layers work together across a boundary — FastAPI router ↔ auth principal ↔ service ↔ Firestore; Flutter `Dio` ↔ `AuthInterceptor` ↔ `SessionManager` ↔ repository ↔ local store ↔ FastAPI; React router ↔ `AuthProvider` ↔ `api.ts` ↔ FastAPI; and FastAPI ↔ Firebase Auth / Cloud Firestore / Razorpay / Gemini / SMTP.
- **What may be replaced by a test double:** Only **external third-party network boundaries** in lower tiers (Gemini HTTP API, Razorpay HTTP API, SMTP server) — and even then, using **real HMAC/signature algorithms** (`e2e_subscription_flow.mjs:45-74`).
- **What must never be faked in an integration test:** Internal repositories, controllers, route guards, token signing/verification, ownership checks, DTO serialization, or Riverpod/Dio wiring. A test that injects `IntegrationChildSessionManager` + fake repositories (`test_taking_flow_test.dart:24-70`) is a **widget flow test**, not a client↔server integration test (`QA04-GAP-02`).

---

## C. Existing Integration-Test Audit (Source-Verified)

### C.1 Backend Multi-Component Integration (`Backend/tests/`)

- **Strengths:**
  - `test_phase7_payments.py` & `test_subscriptions_all_roles.py` exercise real FastAPI routes + `PaymentService` + `SubscriptionService` + `FeatureGatingService` + HMAC webhook signatures + replay ledger (`webhook_events`) using real HS256 Bearer tokens from `token_service`.
  - `test_phase4_superadmin.py` verifies side-effect-free GETs, durable `audit_events`, `system_config` persistence, flashcard reload, and pagination bounds against Firestore collections.
- **Gaps (`QA04-GAP-03`):**
  - Runs under `conftest.py:18-30` (`TESTING_MODE=true`, `InMemoryFirestoreClient`, rate limits disabled).
  - Seeds documents with **ISO strings** (`test_phase7_payments.py:68-69` `start_date: now.isoformat()`) rather than real Firestore `Timestamp`s — masking mixed-type read/sort drift (`SHR02-GAP-05`).
  - `InMemoryFirestoreClient` lacks `transaction()` (`SHR02-GAP-04`) and runs in a single process — cannot catch multi-worker races (`SHR03-GAP-02`, `SHR07-GAP-01`, `ADM16-GAP-04`).

### C.2 Web ↔ FastAPI Real-Browser CDP (`scripts/e2e_*.mjs`)

- **`scripts/e2e_browser_check.mjs` (~37 checks, `:181-447`):**
  - Spawns isolated FastAPI (`TESTING_MODE=false`, `REPOSITORY_BACKEND=memory`, `IN_MEMORY_PERSIST=false`, `DEMO_SEEDING=false`, mock AI) + Vite + headless Chrome over Node 22 `WebSocket` CDP.
  - Covers: parent registration `201` + duplicate `400`/`409`, landing overflow, anonymous redirects, invalid login, UI parent login, fresh parent "no child" honesty, child create + refresh persistence, Free Premium banner + disabled briefing buttons, SuperAdmin API grant → unlocked Daily Briefing + AI Weekly + `en-IN` Voice start/stop, logout confirmation + Back protection, Student login + refresh + SuperAdmin `403`, Smart Notebook create, **fullscreen exam ↔ revision hook-order regression** (`:385`), Free Rank Predictor **zero** `/rank/predict` calls vs. Premium `200`, mobile overflow/drawer `44px`/Escape, reduced motion, keyboard focus outline, zero uncaught exceptions.
  - **Defect (`QA04-GAP-01`):** `:444` asserts `adminText.includes('LIVE MONITORING ACTIVE')` — **pinning the misleading always-on live badge** (`ADM04-GAP-06`, `SHR04` Step 1/3).
- **`scripts/e2e_subscription_flow.mjs`:** Real FastAPI HMAC signature verification + React UI against an in-process synthetic Razorpay SDK boundary (`:39-75`) — **not** the real Razorpay `rzp_test_*` API (`QA04-GAP-04`).
- **`QA04-GAP-01` (CI portability):** All **4** QA entrypoints hardcode `Backend/venv_linux/bin/python3`: `scripts/verify_release.sh:48`, `scripts/e2e_browser_check.mjs:150`, `scripts/e2e_lavender_screenshots.mjs:56`, `scripts/e2e_subscription_flow.mjs:117` — while `.github/workflows/release-gate.yml:34` creates `Backend/venv`.

### C.3 Flutter Integration (`Android_App/integration_test/` & `test/features/*/*_flow_test.dart`)

- **7 `integration_test/` files:** `app_flow_test.dart:9-13` only launches `app.main()` and checks `find.byType(EklavyaApp)` (also calling `pumpAndSettle()` on animated UI, `QA03-GAP-02`).
- **Fake-session flows (`QA04-GAP-02`):** `test_taking_flow_test.dart:24-70` defines `IntegrationChildSessionManager` returning hardcoded `'child_integration_jwt'` (`obtainedAtEpochMs: 100000`) and overrides repositories with in-memory fakes — **zero HTTP requests reach FastAPI** (`PAR20-GAP-03`). `scheduling_flow_test.dart`, `child_home_flow_test.dart`, `child_profile_flow_test.dart`, `schedule_flow_test.dart`, and `analytics_flow_test.dart` follow the same pattern.
- **Not run in CI:** `scripts/verify_release.sh:59-60` runs `flutter test` (which ignores `integration_test/`), and no `flutter test integration_test/ -d <device>` step exists.

---

## D. Integration Test Levels & Environment Matrix

| Level | Scope | Real Components | Stubbed Boundary | Runner & Cadence |
|---|---|---|---|---|
| **L1 — FastAPI Component Integration** | Router → Principal → Service → Repository → Firestore | FastAPI `TestClient`/`httpx.AsyncClient`, real HS256 JWTs, real services | Firestore emulator or test Cloud Firestore; `httpx.MockTransport` for Gemini/Razorpay; SMTP sink | `pytest tests/integration/` — **every PR** (emulator) & nightly (test Cloud Firestore) |
| **L2 — Flutter Client ↔ Local/Staging FastAPI** | Real `EklavyaApp` + `GoRouter` + `SessionManager` + `FlutterSecureStorage` (or fake in unit) + `dioProvider` + `AuthInterceptor` + repositories ↔ live FastAPI | Full Flutter app on emulator/device/desktop test runner hitting `http://127.0.0.1:<port>` or staging URL | Local FastAPI with in-memory repo (PR) or test Cloud Firestore (nightly) | `flutter test integration_test/ -d <device> --dart-define=EKLAVYA_BASE_URL=...` — **PR smoke + nightly** |
| **L3 — Web Browser ↔ FastAPI (CDP)** | Real Chrome + Vite preview/build ↔ spawned FastAPI | Real Chrome, real React router/auth/axios/fetch, FastAPI | In-memory repo (PR) / test Cloud Firestore (nightly); mock or live Gemini | `node scripts/e2e_*.mjs` — **every PR** |
| **L4 — Multi-Worker Staging & Provider Integration** | 2 Uvicorn workers + real Cloud Firestore + Firebase Auth + Razorpay `rzp_test_*` + test SMTP + live Gemini | All server infrastructure, real webhooks (Razorpay CLI/tunnel), real test email inbox | None (synthetic test accounts only) | `pytest tests/staging/` — **nightly & release candidate** |
| **L5 — Physical Device ↔ Staging** | Signed minified Android APK / iOS build on real hardware | Native Razorpay sheet, camera/gallery, TTS, OS clipboard/backup, lock-screen lifecycle | Staging backend (test keys) | Manual + `integration_test/` device run — **release gate** |

---

## E. Mandatory End-to-End Integration Scenarios

### E.1 Authentication, Session & Revocation (`SHR-01`, `ARC-03`)
1. Register Parent via API (`201`) → verify email via SMTP sink code → login via **Flutter/Web UI** → `GET /api/auth/me` returns exact UID.
2. Force access-token expiry → fire 5 parallel screen requests → **exactly 1** `/api/auth/token/refresh` call → all retry with rotated Bearer → UI stays logged in.
3. Restart FastAPI → session persists; call `/logout` → old access & refresh tokens return `401` (`revoked`) on **both** workers; other role's session on device remains active.
4. Cold-open deep link `/parent/results/detail/:analyticsId` (Web & Flutter) → redirects to login with `?redirect=` → after login lands on exact report.

### E.2 Diagnostic Scheduling → Test Taking → Analytics → Parent Report (`STU-09`–`11`, `PAR-07`)
1. Parent `P1` links/creates `S1` → schedules diagnostic → Student `S1` sees it available at the right time (`PAR07-GAP-04`).
2. Student starts test → answers Q1–Q5, flags Q2 → **backgrounds/locks app** → resumes with exact wall-clock remaining (`ARC07-T01`) → submits once (manual tap + timer race safe).
3. Draft cleared locally; `AiProcessingController` triggers/polls analytics (no stale-cache shortcut `ARC07-GAP-04`) → Parent opens exact report from Dashboard & Tracker using `analytics_id` (never `testId` `404`, `PAR07-GAP-01`).

### E.3 Hermes Mastery → Daily Briefing → Weekly Report (`SHR-09`, `PAR-08`)
1. Free Student hits 5-turn cap → 6th turn `429` (no 6th write under concurrency `SHR09-T04`).
2. Premium Student completes Hermes chat + server-graded quiz → `topic_mastery` updates → Parent generates `Weekly Report & Daily Parent Briefings` → real `chat_turns`/`quiz_attempts` counted; quiet day returns template with **0** Gemini calls.
3. Free Parent sees real basic weekly metrics + Upgrade CTA; student-owned Premium child unlocks briefings for Free Parent (`PAR14-GAP-04`).

### E.4 Razorpay Payment, Webhook, Reconcile & Entitlement Propagation (`SHR-06`/`07`)
1. Create order at ₹999 → admin edits plan price to ₹1,299 → pay original order → `/verify` **succeeds** against order snapshot (`ADM07-GAP-01`).
2. Simulate app kill after debit → reopen → `pending` row → `/reconcile/{order_id}` → activates once without double-charge.
3. Duplicate/concurrent `payment.captured` webhooks → 1 activation; `payment.failed` → `failed` + reason; `refund.processed` → `refunded` + access revoked per policy.
4. Cross-account bad signature → `403` and victim order stays `pending` (`STU18-GAP-05`).

### E.5 SuperAdmin Governance & CMS Propagation (`ADM-07`–`18`)
1. Admin updates `system_config` on worker 1 → worker 2 enforces new chat cap/maintenance mode within TTL; stale `expected_version` → `409`; failed Firestore write → `503` + `outcome="failure"` audit (`ADM16-GAP-04`, `ADM17-GAP-02`).
2. Admin edits draft question → stays draft, `official`/`sourceRef` intact; CSV import → `published=false`, `negativeMarks=-1`, NAT preserved.
3. Admin creates assignment (`GAP-015`) → Student joins with code & submits → appears in `/assessments` & Student Monitoring with sanitized fields (no answer keys).
4. Admin resolves Firestore report `R1` and memory-only report `R2` → re-resolve `409`; **0** orphan docs from `R2` (`ADM18-GAP-01`).

### E.6 Uploads & Durable Storage (`SHR-08`)
1. Student uploads >10 MB image → `413` before full RAM read; valid photo → OCR `200` → **0** files persisted on disk.
2. Admin uploads PYQ PDF → restart both workers → retrieve signed URL → downloaded bytes match `sha256` (`SHR08-T07`).

---

## F. Boundary Doubles vs. Real Components Rules

| Boundary | PR / Local Integration (L1–L3) | Staging / Release Integration (L4–L5) |
|---|---|---|
| FastAPI routes, auth, RBAC, services, DTOs | **Real** | **Real** |
| Flutter `Dio`, `AuthInterceptor`, `SessionManager`, `GoRouter`, repositories | **Real** (never `IntegrationChildSessionManager` fakes) | **Real** |
| React `AuthProvider`, `api.ts`/`apiFetch`, router, glass components | **Real** in Chrome | **Real** in Chrome |
| Cloud Firestore | Firestore emulator (L1) or isolated in-memory repo (L3) | **Real test Cloud Firestore** with `firestore.rules` + `firestore.indexes.json` deployed |
| Razorpay | Real HMAC signature code + synthetic HTTP boundary (`e2e_subscription_flow.mjs` pattern) | **Real `rzp_test_*` API** + Razorpay CLI/webhook tunnel |
| Gemini | Mocked HTTP / `HERMES_MOCK=true` (labeled `mock: true`) | **Live `HERMES_MOCK=false`** on a capped synthetic smoke set |
| SMTP / SMS | Local SMTP sink (e.g., MailHog/Mailtrap test inbox) or captured `SmtpEmailProvider` transport | **Real test SMTP provider** delivering OTP & scheduled report to test inbox |
| Clock / timers | Injected clock in unit; real short durations in integration | Real wall-clock on physical device (lock-screen test) |

---

## G. Data Isolation, Concurrency & Cleanup Rules

1. **Run-scoped namespaces:** Every integration run generates `runId` (e.g., `gh_${GITHUB_RUN_ID}_${GITHUB_RUN_ATTEMPT}` or UUID) and prefixes all created UIDs/emails (`p1_${runId}@example.test`, `s1_${runId}`) so parallel CI jobs never collide on email/phone uniqueness constraints.
2. **No shared mutable demo accounts:** Never run mutating integration tests against `parent_demo_eklavya` / `child_demo_aarav` (`test_phase7_payments.py` seeds isolated families via `_setup_family` — follow that pattern everywhere).
3. **Deterministic teardown:** Track every created Firestore document path, Firebase Auth UID, Storage object, and Razorpay test order in a run registry; delete them in `finally` / fixture teardown (even on assertion failure). Keep teardown bounded to the run's own IDs — never bulk-delete collections.
4. **Timestamp fidelity (`QA04-GAP-03`):** In L1/L4 Firestore integration tests, write **real Firestore `Timestamp`s / `SERVER_TIMESTAMP`** (plus explicit mixed-type fixtures only in dedicated legacy-tolerance tests) instead of seeding ISO strings (`test_phase7_payments.py:68-69`).
5. **Process & port hygiene:** Spawn FastAPI/Vite/Chrome with dynamic free ports (or strict isolated ports per suite as in `e2e_subscription_flow.mjs:21-22`), capture stdout/stderr to `artifacts/qa/`, and kill the entire process group in `finally` so orphaned Uvicorn/Chrome processes never leak between steps.
6. **Restart & multi-worker checks:** For durability scenarios, perform the write on worker 1 (`:8000`), read on worker 2 (`:8001`), terminate both, restart both, and re-verify with a fresh client (`ADM-22` §G).

---

## H. Flutter & Cross-Tier Implementation Specification (No Code at This Stage)

1. **Fix Python interpreter resolution in all 4 QA scripts (`QA04-GAP-01`):**
   - Add `scripts/_python_bin.mjs` exporting `resolvePythonBin(root)`: returns `process.env.PYTHON_BIN` if set, else `Backend/venv/bin/python3` if executable, else `Backend/venv_linux/bin/python3` if executable, else `python3`.
   - Use it in `e2e_browser_check.mjs:150`, `e2e_lavender_screenshots.mjs:56`, and `e2e_subscription_flow.mjs:117`; apply the same fallback in `scripts/verify_release.sh:48` (`PYTHON_BIN` / `venv/bin/python3` / `venv_linux/bin/python3`).
2. **Unpin misleading CDP assertions (`QA04-GAP-01`):**
   - Update `e2e_browser_check.mjs:444` to assert the honest monitoring header (real endpoint path + last-synced/refresh control, **not** `"LIVE MONITORING ACTIVE"`), matching `ADM04-GAP-06` / `SHR04` Step 3; add checks for SuperAdmin single nav bar, outage cards (no `0` KPIs), and Student Subscription page (`GAP-03`).
3. **Build real Flutter ↔ FastAPI integration harness (`QA04-GAP-02`):**
   - Create `Android_App/integration_test/live_backend_flow_test.dart` that runs the **real** `EklavyaApp` + `appRouterProvider` + `SessionManagerImpl` + `dioProvider` against `EKLAVYA_BASE_URL` (default `http://127.0.0.1:8010` on Android emulator via `10.0.2.2`, or staging URL on device) — **no** fake `SessionManager` or fake repositories.
   - Add a `scripts/e2e_flutter_live.sh` helper that spawns isolated FastAPI (via `resolvePythonBin`) on `:8010`, waits for `/ready`, runs `flutter test integration_test/live_backend_flow_test.dart -d <device> --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8010`, and tears down FastAPI.
   - Relabel existing fake-repository `integration_test/*.dart` flows as widget-level flow tests (or move under `test/features/`) so CI reports never count them as live integration (`PAR20-GAP-03`).
4. **Add Firestore/2-worker backend integration suites (`QA04-GAP-03`):**
   - Create `Backend/tests/integration/` (L1, Firestore emulator or in-memory with transaction support) and `Backend/tests/staging/` (L4, opt-in via `EKLAVYA_STAGING_BASE_URL` + `EKLAVYA_STAGING_WORKER2_URL`) implementing §E.1–§E.6 with real `Timestamp`s, concurrent `asyncio.gather` requests, and process-restart checks.
   - Mock only external HTTP via `httpx.MockTransport` in L1; run live `rzp_test_*`, test SMTP, and capped live Gemini in L4.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix QA script Python resolution & unpin CDP banner (`QA04-GAP-01`):** Add `scripts/_python_bin.mjs` + `PYTHON_BIN` fallback in all 4 scripts; update `e2e_browser_check.mjs:444` and extend SuperAdmin/Student Subscription checks | All QA scripts run on clean GitHub runners and local machines; CDP no longer pins misleading live badge | `ADM-21` Wave 1 |
| 2 | **Build real Flutter ↔ FastAPI integration flow (`QA04-GAP-02`):** Add `live_backend_flow_test.dart` + `scripts/e2e_flutter_live.sh`; relabel fake-repo `integration_test/` files accurately; wire Android emulator job in CI | Real Dio → AuthInterceptor → FastAPI → Firestore flows verified on Android emulator | `SHR-01` Step 4; `ARC-03` Step 1 |
| 3 | **Add L1 Firestore/emulator integration suite (`QA04-GAP-03`):** Create `Backend/tests/integration/` covering auth/revocation, diagnostic→analytics handoff, Hermes→briefings, Razorpay snapshot/reconcile/webhooks, admin CMS/config/audit, uploads — with real `Timestamp`s and concurrency | Component integration bugs caught on every PR | `ADM-21` Wave 0 |
| 4 | **Add L4 nightly 2-worker staging suite (`QA04-GAP-03`/`04`):** Create `Backend/tests/staging/` running §E against 2 Uvicorn workers + test Cloud Firestore + `rzp_test_*` + test SMTP + capped live Gemini, with run-scoped fixtures & `finally` teardown | Multi-worker races, restart durability, and real provider integrations verified nightly | `QA-01` Step 5 |
| 5 | **Wire L1–L4 into CI & artifact reports:** Add JUnit/JSON reports + server logs on failure to `artifacts/qa/`; enforce zero orphan processes & zero cross-run residue | Reliable, auditable integration gates in `release-gate.yml` | Steps 1–4 |

---

## J. Integration-Testing Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA04-T01` | Clean-runner QA script execution (`QA04-GAP-01`) | All 4 scripts resolve `PYTHON_BIN`/`venv`/`venv_linux`/`python3` and pass on a fresh `ubuntu-latest` runner |
| `QA04-T02` | Honest CDP assertions (`ADM04-GAP-06`) | `e2e_browser_check.mjs` contains 0 assertions requiring `"LIVE MONITORING ACTIVE"`; verifies single admin nav, outage cards, and console/CSP cleanliness |
| `QA04-T03` | Live Flutter ↔ FastAPI auth & refresh (`QA04-GAP-02`) | Real app login → parallel expired-token requests → 1 refresh → retry succeeds → logout revokes token on server |
| `QA04-T04` | Diagnostic → submit → analytics → Parent report | Scheduled test taken on Flutter/Web → wall-clock resume → submit → analytics generated → Parent opens exact `analyticsId` report on Web & Flutter |
| `QA04-T05` | Hermes → mastery → Parent briefings | Real chat + quiz update mastery; active day calls Gemini once (or labeled mock); quiet day calls 0; Free `403` vs. student/parent Premium `200` |
| `QA04-T06` | Razorpay snapshot, reconcile & cross-account safety (`SHR-07`) | Plan price edit mid-checkout does not strand capture; app-kill reconcile activates once; cross-account bad signature leaves victim order `pending` |
| `QA04-T07` | Multi-worker config & rate-limit consistency (`ADM13-GAP-01`, `SHR03-GAP-02`) | Worker 1 config write enforced on worker 2 within TTL; split traffic across workers hits shared limit; `429` carries CORS headers |
| `QA04-T08` | Restart durability (`ADM-22` §G) | Config, plan overrides, questions, flashcards, cutoffs, assignments, subscriptions, and audit events survive full 2-worker restart |
| `QA04-T09` | Timestamp fidelity (`QA04-GAP-03`) | Firestore `Timestamp`, ISO-string legacy docs, and `null` coexist without sort/serialization errors (`SHR02-GAP-05`) |
| `QA04-T10` | Upload durability & ephemeral OCR (`SHR-08`) | OCR leaves 0 disk docs; PYQ PDF retrievable with matching `sha256` after worker restart |
| `QA04-T11` | Orphan-free moderation & assignment handoff (`ADM18-GAP-01`, `GAP-015`) | Memory-only report resolve writes 0 orphan docs; admin-created assignment reaches Student and returns submission to admin |
| `QA04-T12` | Isolation & cleanup (`§G`) | Two parallel CI runs with distinct `runId`s pass without collision; post-run query finds 0 leftover test Auth users/Firestore docs in test project |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA04-GAP-01` (P1 — All 4 QA scripts hardcode `Backend/venv_linux/bin/python3`; CDP pins `"LIVE MONITORING ACTIVE"`):**
   - **Evidence:** `scripts/verify_release.sh:48`, `scripts/e2e_browser_check.mjs:150, 444`, `scripts/e2e_lavender_screenshots.mjs:56`, `scripts/e2e_subscription_flow.mjs:117` vs. `.github/workflows/release-gate.yml:34` (`venv`).
   - **Required fix:** Steps 1 & 5.

2. **`QA04-GAP-02` (P1 — Flutter `integration_test/` uses fake sessions/repositories and is not run against a live backend in CI):**
   - **Evidence:** `Android_App/integration_test/test_taking_flow_test.dart:24-70` (`'child_integration_jwt'`, fake repos); `app_flow_test.dart:9-13` (launch smoke only); `verify_release.sh:59-60` runs `flutter test` (ignores `integration_test/`).
   - **Required fix:** Step 2.

3. **`QA04-GAP-03` (P1 — Backend integration seeds ISO strings into single-process in-memory store, missing timestamp drift, transactions & multi-worker races):**
   - **Evidence:** `test_phase7_payments.py:68-69`; `conftest.py:18-30, 72-74`; `InMemoryFirestoreClient` lacks `transaction()` (`SHR02-GAP-04`).
   - **Required fix:** Steps 3–4.

4. **`QA04-GAP-04` (P2 — Real Razorpay `rzp_test_*`, SMTP & live Gemini integration not automated):**
   - **Evidence:** `e2e_subscription_flow.mjs:39-75` stubs the Razorpay SDK boundary; `e2e_browser_check.mjs` uses mock AI providers.
   - **Required fix:** Step 4.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Reuse the existing zero-dependency Node 22 CDP harness (`scripts/e2e_browser_check.mjs`) for L3 and add a tiny shared `scripts/_python_bin.mjs` + `scripts/_cdp.mjs` helper module rather than rewriting working E2E scripts in a new framework.
- **Recommendation:** Run L2 Flutter live integration on an Android emulator in CI (Linux KVM) against local FastAPI, and run L5 physical-device tests as a release-candidate checklist (`STU-24`, `PAR-20`, `ADM-22` §H).
- **Assumption:** Firestore Emulator Suite (via `firebase-tools` in CI) or a dedicated test Firebase project is approved for L1/L4 — never the production Firebase project.
