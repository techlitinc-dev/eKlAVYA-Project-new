# QA-01 — Master Testing & Quality Assurance Strategy

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-01` |
| **Module Name** | Master QA Strategy: Test Pyramid, Environment Tiers, Coverage & Performance Gates, CI/CD Release Pipeline & Evidence Rules |
| **Persona** | **QA & Release (Shared)** — Student, Parent, SuperAdmin across FastAPI, React Web, Flutter Android/iOS, Firebase/Firestore, Razorpay & Gemini |
| **Priority** | **P0** (**CI venv mismatch breaks fresh runners** `QA01-GAP-01`; **backend tests forced to header auth + in-memory store with rate limits disabled & 24 files ignored; no Docker 3.12 smoke or coverage gate** `QA01-GAP-02`; **Web SSR/`readFileSync` & fake-session Flutter flows; 0 SuperAdmin Flutter tests** `QA01-GAP-03`; **no security scans, real-Firestore 2-worker staging tier, real Razorpay test-mode or macOS iOS runner** `QA01-GAP-04`) |
| **Dependencies** | `../03_SUPERADMIN_DOCUMENTATION/22_SUPERADMIN_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`ADM-22`), `../02_PARENT_DOCUMENTATION/20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`PAR-20`), `../01_STUDENT_DOCUMENTATION/24_STUDENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`STU-24`), `../05_FLUTTER_ARCHITECTURE/SECURITY_GUIDELINES.md` (`ARC-09`); parent spec for `QA-02`–`QA-10` |
| **Current implementation status** | **Partially implemented.** `.github/workflows/release-gate.yml` + `scripts/verify_release.sh` run backend `pytest`, Web `node --test` + `vite build`, `flutter analyze` + `flutter test`, **real headless-Chrome CDP E2E** (`e2e_browser_check.mjs`, `e2e_subscription_flow.mjs` over Node 22 `WebSocket`), and a debug APK build, writing `artifacts/qa/release_gate_summary.json`. **However:** CI creates `Backend/venv` while the script calls `venv_linux/bin/python3`; backend tests pin `TESTING_MODE=true` + in-memory store + disabled rate limits; Web/Flutter component tests rely on SSR/source checks/fakes; security, Docker, real-Firestore multi-worker, and iOS gates are missing |
| **Source files analysed** | `.github/workflows/release-gate.yml`, `scripts/verify_release.sh`, `scripts/e2e_browser_check.mjs` (486 lines), `scripts/e2e_subscription_flow.mjs` (341 lines), `Backend/pytest.ini`, `Backend/tests/conftest.py` (full 125 lines), `Backend/requirements.txt`, `Frontend_Website/package.json`, `Frontend_Website/vite.config.ts`, `Frontend_Website/test/*.mjs`, `Android_App/pubspec.yaml`, `Android_App/analysis_options.yaml`, `Android_App/test/`, `Android_App/integration_test/` (7 files), `Backend/Dockerfile`, `Backend/.dockerignore` |

---

## B. Module Purpose & Quality Philosophy

- **Why this strategy exists:** To define **what must be tested, at which tier, with which real vs. mocked dependencies, and with what pass/fail evidence** before any eKLAVYA feature or release candidate can be called verified.
- **Core principles:**
  1. **Fast, deterministic PR gate; realistic staging & device gates:** Unit/widget/contract tests run offline in seconds on every PR; isolated staging E2E (real Firestore, 2 workers, Razorpay test mode, live Gemini smoke) runs nightly and before release.
  2. **Never mask defects with test configuration:** Production code paths must be tested with `TESTING_MODE=false` + real HS256 JWTs and enabled rate limits in dedicated suites — not only header auth (`QA01-GAP-02`).
  3. **Honest evidence statuses:** Source inspection, SSR (`renderToString`), `readFileSync` assertions, fake-session widget flows, and in-memory `TestClient` runs are **not** real browser/device verification (`STU-24`, `PAR-20`, `ADM-22`).
  4. **Isolated data only:** All destructive, payment, upload, and concurrency tests run against a **dedicated test Firebase project** (or Firestore emulator), Razorpay **`rzp_test_*`**, and synthetic users — **never** production user data.
  5. **Zero fabricated passes:** No retry loops that swallow flaky failures, no hardcoded test successes, no skipped P0/P1 tests without an explicit owner-approved waiver.

---

## C. Existing QA & CI Audit (Source-Verified)

### C.1 Current CI & Release Gate (`.github/workflows/release-gate.yml`, `scripts/verify_release.sh`)

| Step in `verify_release.sh` | Command | What It Actually Verifies | Confirmed Gap |
|---|---|---|---|
| 1. `backend-pytest` (`:47-48`) | `cd Backend && venv_linux/bin/python3 -m pytest -q --junitxml=...` | Default `pytest` suite (minus 24 ignored files) on Python from local venv | **1)** `release-gate.yml:34` creates `Backend/venv`, **not `venv_linux`** → fails on fresh CI runner (`QA01-GAP-01`). **2)** No Python 3.14 leg, no Docker `python:3.12-slim` import smoke (`PAR15-GAP-01`), no coverage |
| 2. `frontend-node-test` (`:50-51`) | `npm test` (`node --test` 16 `.mjs` files) | Static/SSR/duplicated-helper checks (`ADM22-GAP-01`, `PAR20-GAP-01`) | No Vitest/React Testing Library DOM/router tests |
| 3. `frontend-build` (`:53-54`) | `npm run build` (`tsc -b && vite build`) | TypeScript + production bundle (`manualChunks` in `vite.config.ts:38-47`) | No bundle-size budget assertion or CSP/header check |
| 4. `flutter-analyze` (`:56-57`) | `flutter analyze` (requires `'No issues found!'`) | Static analysis | `material_ui: any` unpinned (`SHR10-GAP-03`); `legacy.dart` imports allowed |
| 5. `flutter-test` (`:59-60`) | `flutter test --reporter json` | Unit/widget/golden tests | Golden failure PNGs committed (`ARC01-GAP-04`); 0 SuperAdmin tests (`ADM22-GAP-03`); `integration_test/` not run in script |
| 6. `browser-e2e-a11y` (`:62-63`) | `node scripts/e2e_browser_check.mjs` | **Real headless Chrome via CDP (Node 22 `WebSocket`)** against spawned FastAPI (`TESTING_MODE=false`, in-memory repo, mock AI) + Vite: auth, role isolation, refresh, logout, mobile drawer/overflow, keyboard focus, reduced motion | Uses in-memory repo + mock AI + single worker (not real Firestore / multi-worker / live Gemini) |
| 7. `browser-e2e-subscriptions` (`:65-66`) | `node scripts/e2e_subscription_flow.mjs` | Real FastAPI HMAC + React subscription UI with **in-process synthetic Razorpay boundary** (`:39-75`) | Does not call real Razorpay `rzp_test_*` API or native Android sheet |
| 8. `android-debug-apk` (`:68-71`) | `flutter build apk --debug` (skippable via `SKIP_APK=1`) | Debug APK packaging | Debug only — no R8/minified **release** AAB/APK smoke (`ARC09-GAP-01`) |
| Summary & upload | `release_gate_summary.json`; `upload-artifact@v4` on failure (`release-gate.yml:47-53`) | Machine-readable pass/fail + JUnit/JSON logs | Screenshots/evidence not uploaded on success; no security scan jobs (`QA01-GAP-04`) |

### C.2 Backend Test Configuration (`Backend/pytest.ini`, `tests/conftest.py`, `requirements.txt`)

- `pytest.ini`: `pythonpath = .`, `testpaths = tests`.
- `conftest.py:18-30` pins `TESTING_MODE="true"`, `DEMO_SEEDING="true"`, nonexistent `FIREBASE_CREDENTIALS_PATH` → `InMemoryFirestoreClient`, `IN_MEMORY_PERSIST="false"`.
- `conftest.py:40-65` `collect_ignore` excludes **24 files** (`comprehensive_endpoint_test.py`, `test_marks_and_sathee_endpoints.py`, `test_hermes*.py`, debug scripts, etc.).
- `conftest.py:72-74` sets `RATE_LIMITS["default"] = 1_000_000` and `GLOBAL_RATE_LIMIT = 1_000_000_000`.
- `fresh_repository` autouse fixture (`:110-119`) installs a fresh seeded `InMemoryRepository` per test for `/api/v1`.
- `requirements.txt:37-38` pins `pytest==7.4.3`, `pytest-asyncio==0.21.1` — **no `pytest-cov` / `coverage`** (`QA01-GAP-02`); `python-jose[cryptography]`, `faiss-cpu`, `black`, `flake8` unpinned; `google-generativeai==0.3.2` (old SDK).

### C.3 Confirmed QA/CI Gaps

1. **`QA01-GAP-01` (P1 — CI creates `venv` but `verify_release.sh` invokes `venv_linux/bin/python3`):**
   - **Evidence:** `.github/workflows/release-gate.yml:34-35` (`python -m venv venv`) vs. `scripts/verify_release.sh:48` (`venv_linux/bin/python3`). Both `Backend/venv` and `Backend/venv_linux` exist on this dev machine, masking the failure locally while breaking clean GitHub runners.
2. **`QA01-GAP-02` (P1 — Backend suite never exercises production auth/rate-limit/Docker paths and has no coverage gate):**
   - **Evidence:** `conftest.py:18-30, 40-65, 72-74`; `requirements.txt` lacks `pytest-cov`; no test runs `from main import app` inside `python:3.12-slim` (`PAR15-GAP-01`), fail-closed unset/prod `ENVIRONMENT` (`ADM16-GAP-01`), or 2-worker shared rate limits/config (`SHR03-GAP-02`, `ADM13-GAP-01`).
3. **`QA01-GAP-03` (P1 — Web tests rely on SSR/source strings, Flutter `integration_test/` uses fakes, and SuperAdmin Flutter tests = 0):**
   - **Evidence:** `Frontend_Website/test/superadmin.test.mjs` (duplicated helper clones + SSR + `readFileSync`, `ADM22-GAP-01`); all 7 `Android_App/integration_test/*.dart` files inject fake sessions/repos (`PAR20-GAP-03`); 0 SuperAdmin matches in `Android_App/test/` (`ADM22-GAP-03`).
4. **`QA01-GAP-04` (P1 — Missing security scans, real-Firestore staging tier, real Razorpay test mode & macOS iOS CI):**
   - **Evidence:** `release-gate.yml:38` runs `npm ci --no-audit`; zero `gitleaks`/`trivy`/`pip-audit`/OSV steps (`ARC-09` §F.4); no Cloud Firestore + 2-Uvicorn-worker staging job; `ubuntu-latest` cannot build/test iOS (`ADM22-GAP-04`).

---

## D. Test Pyramid & Environment Tiers

```mermaid
flowchart TD
    T0["Tier 0 — Static, Build, Container & Security Gates<br/>tsc / flutter analyze / OpenAPI diff / Docker 3.12 import<br/>gitleaks • Trivy + image secret check • pip-audit • npm audit • OSV"]
    T1["Tier 1 — Fast Unit, Widget & Contract Tests (every PR)<br/>pytest (in-memory + explicit JWT/RBAC modules) • Vitest + RTL DOM tests<br/>flutter test (unit/widget/golden + ProviderContainer fakes)"]
    T2["Tier 2 — Real Headless-Chrome CDP E2E (every PR)<br/>scripts/e2e_browser_check.mjs + e2e_subscription_flow.mjs<br/>TESTING_MODE=false + real HS256 + isolated in-memory FastAPI + Vite build"]
    T3["Tier 3 — Isolated Staging E2E (nightly & release candidate)<br/>TESTING_MODE=false + 2 Uvicorn workers + real TEST Cloud Firestore<br/>rzp_test_* API + test SMTP + live Gemini smoke + query-count/p95 budgets"]
    T4["Tier 4 — Signed Release Build & Physical Device QA (release gate)<br/>Minified signed AAB/APK + iOS TestFlight build on real devices<br/>Razorpay native UPI/card sheet • lock-screen exam clock • TalkBack • goldens"]
    T0 --> T1 --> T2 --> T3 --> T4
```

| Tier | Auth Mode | Data Store | External Providers | Cadence & Blocking |
|---|---|---|---|---|
| **Tier 0** | N/A (static) | N/A / Docker build context | OSV / PyPI / npm advisory DBs | **Every PR** — blocks merge |
| **Tier 1** | Header auth (v1 unit) **+** explicit `TESTING_MODE=false` HS256 JWT modules | `InMemoryFirestoreClient` / `InMemoryRepository` + fake `SharedPreferences`/secure storage | Mocked HTTP (`respx`/`httpx.MockTransport`, `mocktail`), fake Razorpay HMAC, `HERMES_MOCK=true` | **Every PR** — blocks merge |
| **Tier 2** | `TESTING_MODE=false` real HS256 login | Isolated in-memory FastAPI repo + temp dirs | Mock AI providers; synthetic Razorpay HMAC boundary | **Every PR** — blocks merge |
| **Tier 3** | `TESTING_MODE=false` + `ENVIRONMENT=staging`, rate limits **enabled** | Dedicated **test Cloud Firestore** project (default-deny rules + indexes deployed), 2 Uvicorn workers | Real `rzp_test_*` orders/webhooks (via tunnel/CLI), test SMTP inbox, `HERMES_MOCK=false` for small live Gemini smoke | **Nightly + release candidate** — blocks staging promotion |
| **Tier 4** | Staging/production-like build | Staging backend | Real Razorpay native sheet (test keys), TTS, camera/gallery, OS backup/clipboard | **Release candidate & post-deploy smoke** — blocks store/production release |

---

## E. Coverage, Contract & Performance Gates

| Gate | Target | Enforcement |
|---|---|---|
| **Backend line / branch coverage** | ≥ **85% lines / 75% branches** overall; **≥ 95%** on `payment_service.py`, `subscription_service.py`, `feature_gating_service.py`, `token_service.py`, `auth_middleware.py`, `testing_auth.py` | Add `pytest-cov` (owner-approved dev dep); `pytest --cov --cov-fail-under=85` in Tier 1 |
| **Flutter coverage** | ≥ **80% lines** on `core/network`, `core/session`, `core/services`, `features/*/data`, `features/*/presentation/controllers`; **100%** of `AppRoutes` guarded by route-table tests | `flutter test --coverage` + `lcov` threshold check |
| **Web coverage** | ≥ **80% lines** on `src/lib/`, `src/components/glass/`, `src/context/`, `src/superadmin/api.ts` | Vitest `--coverage` (once approved, `ADM22-GAP-01`) |
| **RBAC matrix coverage** | **100%** of 36 `/api/superadmin/*` + 8 vector/embedding routes + all Student/Parent mutating endpoints tested for `401`, `403` (wrong role), `403` (cross-user), `200` (`ADM-22` §F, `PAR-20` §F) | Parameterized pytest + OpenAPI route diff (`ARC09-T04`) |
| **API contract parity** | 0 undocumented/mismatched paths, methods, or required DTO keys between FastAPI OpenAPI, `STU-22`/`PAR-18`/`ADM-20`, TypeScript types, and Dart DTOs | OpenAPI snapshot diff + shared JSON fixtures (`ARC-05` Step 6) |
| **Performance budgets** | Warm read p95 **< 800ms** on staging; Firestore doc reads ≤ **`2 × page_size + 10`** per list request (`ADM-21` Step 6.3); PDF/OCR byte cap enforced before full RAM buffering (`SHR-08`); **60fps** list scroll on mid-range Android (`ARC-08` §G) | Staging perf tests + Firestore read-count wrapper + Android profile run |
| **Flake policy** | **0 retries that hide failures** in PR gate; any flaky test quarantined with owner-visible issue within 24h, never silently re-run to green | CI retry count = 0 for PR gate |

---

## F. CI/CD Pipeline Design (`.github/workflows/release-gate.yml`)

### F.1 PR Gate (Blocking on Every PR & Push to `main`)

1. **Job `security-and-container` (parallel):**
   - `gitleaks` secret scan (`ARC-09` §F.4).
   - Build `Backend/Dockerfile` (`python:3.12-slim`) → run `python -c "from main import app"` + fail-closed env check (`ARC09-T02`) → `trivy image` + assert **0** `firebase-credentials.json` / `in_memory_store.json` in image (`SHR02-GAP-01`).
   - Run `pip-audit`, `npm audit --audit-level=high` (remove `--no-audit` bypass or add explicit audit step), and OSV scan on `pubspec.lock`.
2. **Job `backend-tests` (matrix: Python `3.12`, `3.14`):**
   - Create `python -m venv venv` → install `requirements.txt` (+ approved `pytest-cov`).
   - Run default `pytest -q --junitxml=... --cov=... --cov-fail-under=85`.
   - Run **explicit JWT/RBAC suites** omitted by `collect_ignore`: `test_marks_and_sathee_endpoints.py`, `test_phase0_security_data_integrity.py`, `test_superadmin_security.py`, `test_phase4_superadmin.py`, `test_phase6_exam_prep.py`, `test_phase7_payments.py`, `test_subscriptions_all_roles.py`, `test_token_service.py`, plus new `tests/security/` (`TESTING_MODE=false`, rate limits enabled).
3. **Job `web-tests`:**
   - `npm ci` → `npm test` → Vitest + React Testing Library DOM/router tests (once approved) → `npm run build` → assert chunk-size budget (`<500 KB` warning limit per `vite.config.ts:36-37`) → CSP/header smoke on `vite preview`.
4. **Job `flutter-tests`:**
   - Pin Flutter version (match `.metadata` / CI stable revision, not floating `stable`) → `flutter pub get` → `dart run build_runner build --delete-conflicting-outputs` + assert zero `.g.dart` diff (`ARC05-T11`) → `flutter analyze` → `flutter test --coverage` (goldens with `test/**/failures/` gitignored, `ARC01-GAP-04`).
5. **Job `browser-e2e`:**
   - Install `google-chrome` on `ubuntu-latest` (`CHROME_PATH=/usr/bin/google-chrome`) → run `scripts/e2e_browser_check.mjs` + `scripts/e2e_subscription_flow.mjs` → upload `artifacts/qa/` (JSON reports, JUnit, lcov, **screenshots on both pass and failure**, 14-day retention).

### F.2 Nightly & Release-Candidate Staging Gate (Tier 3 + Tier 4)

- **Nightly (`schedule: cron` + `workflow_dispatch`):** Provision/reset isolated staging namespace in the **test Firebase project** → start **2 Uvicorn workers** against real Cloud Firestore → run `tests/staging/` (RBAC matrix, payment/webhook/reconcile, multi-worker config propagation, restart durability, query-count & p95 budgets, Razorpay `rzp_test_*`, test SMTP, small live Gemini smoke with `HERMES_MOCK=false`).
- **Release candidate (`workflow_dispatch` with signed tag):** Build **signed, minified release AAB/APK** (`isMinifyEnabled=true`, `ARC09-GAP-01`) and iOS IPA on a **`macos-latest`** runner → deploy to internal track / TestFlight → execute physical-device checklist (`STU-24`, `PAR-20`, `ADM-22` §H) → upload evidence bundle → only then allow production promotion (`06_QA_AND_RELEASE/RELEASE_CHECKLIST.md`).

---

## G. Test Data, Fixtures & Secret Management

1. **Synthetic fixtures only:** Use fabricated names/emails (`parent_p1@example.test`, `student_s1@example.test`), Razorpay test cards/UPI IDs, and generated PDFs/images — **never** copy real student/parent records into test fixtures or screenshots (`ARC-09` §B).
2. **Deterministic vs. live AI:**
   - PR tiers (`1–2`): `HERMES_MOCK=true` / mocked HTTP so tests are deterministic, fast, and free — responses must still assert `mock: true` labeling (`SHR09-T03`).
   - Staging/nightly (Tier 3): `HERMES_MOCK=false` with a strict per-run token/call budget for a small live Gemini smoke suite (Socratic hint behavior, JSON validity, OCR readability, quiet-day zero-call rule).
3. **Secrets injection:** CI uses GitHub Actions `secrets.*` / OIDC workload identity for the **test** Firebase service account, `rzp_test_*`, test SMTP, and `E2E_SUPERADMIN_PASSWORD` — never hardcoded dev passwords (`test_superadmin_security.py:194` hardcodes `SuperAdmin123!` locally; staging must inject a test-only secret).
4. **Cleanup & isolation:** Namespace every staging run (`run_{github_run_id}_{uid}`) and tear down created test documents/Storage objects in `finally` teardown so parallel runs never collide or accumulate PII.

---

## H. Flutter & Cross-Tier QA Implementation Specification (No Code at This Stage)

1. **Fix CI venv & Python matrix (`QA01-GAP-01`):**
   - In `scripts/verify_release.sh:48`, resolve the interpreter dynamically: use `Backend/venv/bin/python3` if present, else `Backend/venv_linux/bin/python3`, else `python3` (and align `release-gate.yml` to create `venv`).
   - Add a `docker-smoke` step building `Backend/Dockerfile` and running `from main import app` on `python:3.12-slim` (`PAR15-GAP-01`).
2. **Split backend pytest profiles (`QA01-GAP-02`):**
   - Keep `tests/conftest.py` for fast in-memory tests; add `tests/security/conftest.py` that overrides env **before** importing `main` (`TESTING_MODE=false`, `ENVIRONMENT=staging`, real rate limits restored, real HS256 tokens from `token_service`).
   - Add `tests/staging/` marked with `@pytest.mark.staging`, skipped unless `EKLAVYA_STAGING_BASE_URL` is set; add `pytest-cov` (owner-approved dev dependency).
3. **Real Web DOM/router tests (`QA01-GAP-03`):**
   - With owner approval, add `vitest`, `@testing-library/react`, `@testing-library/user-event`, and `jsdom` (or `@playwright/test` for full browser E2E) to `Frontend_Website` devDependencies.
   - Replace duplicated `logLocalAudit`/`toPanelError` clones and pre-effect `renderToString` checks (`superadmin.test.mjs`) with tests importing the **real** modules and asserting post-effect loading → success / empty / error / `429` / `409` states (`ADM-22` Step 2).
4. **Shared Flutter test harness & live-device integration tests (`QA01-GAP-03`):**
   - Expand `test/helpers/` with `pumpWithRoleRouter({required AppRole role, required Map<Type, Object> repoFakes})`, `FakeDioAdapter` (records request count, headers, `CancelToken`), and `FakeClock` (`ARC-07`).
   - Add `test/features/superadmin/` (`ADM-22` Step 3) and replace fake-session `integration_test/` claims with either (a) widget-level flow tests accurately labeled as such, or (b) true device integration tests running against the staging URL on an emulator/device (`flutter test integration_test/ -d <device> --dart-define=EKLAVYA_BASE_URL=...`).
5. **Extend Chrome CDP E2E coverage (`scripts/e2e_browser_check.mjs`):**
   - Add the 14 SuperAdmin routes (single nav bar, `?redirect=`, outage cards, plan-edit warning, question edit preservation, audit filter/export), Student Subscription (`GAP-03`), and Light Lavender screenshot capture at `390×844`, `768×1024`, `1440×900` with `0` console errors and `0` CSP violations (`ARC-09` §J).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix CI runner parity & add Docker/security gates (`QA01-GAP-01`/`04`):** Fix `venv` path in `verify_release.sh:48`; add Docker 3.12 import + fail-closed smoke, Trivy image secret check, `gitleaks`, `pip-audit`, `npm audit`, OSV scan (`ARC-09` Step 6) | Fresh `ubuntu-latest` runner passes; leaked keys/vulnerable deps block PRs | `ARC-09` Steps 1 & 6 |
| 2 | **Add backend security/staging profiles & coverage gate (`QA01-GAP-02`):** Add `tests/security/` (`TESTING_MODE=false`, rate limits on) + `tests/staging/` (2-worker test Firestore) + `pytest-cov` threshold; explicitly run non-ignored JWT suites | Real HS256/RBAC/rate-limit regressions run in CI with ≥85% line coverage | `ADM-21` Wave 0 |
| 3 | **Introduce real Web component/router tests (`QA01-GAP-03`):** Add Vitest + RTL (owner approval); replace SSR/`readFileSync`/cloned-helper assertions in `superadmin.test.mjs` and Parent/Student `.mjs` tests | Real post-effect Web regressions caught in Tier 1 | Owner dev-dep approval; `ADM-22` Step 2 |
| 4 | **Build Flutter role-router harness & SuperAdmin tests (`QA01-GAP-03`):** Add `pumpWithRoleRouter`, `FakeDioAdapter`, `test/features/superadmin/`, and Light Lavender responsive goldens; gitignore `test/**/failures/` | `flutter test --coverage` covers all 3 roles with zero committed failure PNGs | `ARC-03` Step 7; `ARC-01` Step 1 |
| 5 | **Expand Chrome CDP E2E & add nightly 2-worker staging workflow:** Cover SuperAdmin 14 routes, outage cards, `429` CORS, CSP console check, 390/768/1440 screenshots; schedule nightly staging + signed release build + `macos-latest` iOS job | Automated Tier 2/3/4 pipeline producing auditable `artifacts/qa/` bundles | Steps 1–4 |
| 6 | **Publish QA dashboards & release sign-off template:** Aggregate JUnit/lcov/E2E JSON into a per-release QA summary (`PAR-20` §J.2, `ADM-22` §J.2) | Every release has a single evidence-backed go/no-go report | Step 5 |

---

## J. Meta-QA Acceptance Criteria (Is the QA System Itself Working?)

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA01-T01` | Clean GitHub Actions runner execution (`QA01-GAP-01`) | Fresh `ubuntu-latest` job runs `verify_release.sh` with zero missing-venv errors |
| `QA01-T02` | Docker Python 3.12 & 3.14 parity (`PAR15-GAP-01`) | `from main import app` succeeds in `python:3.12-slim` and CI Python 3.14 |
| `QA01-T03` | Production auth & rate limits actually tested (`QA01-GAP-02`) | `tests/security/` runs with `TESTING_MODE=false` and real rate limits: forged/expired/revoked tokens → `401`, wrong role → `403`, >limit → `429` with CORS headers |
| `QA01-T04` | Coverage gates enforced | Backend <85% lines or <95% on payment/auth modules, or Flutter <80% on data/controllers, fails CI |
| `QA01-T05` | Web tests exercise real modules (`QA01-GAP-03`) | Mutating `toPanelError` or `RequireSuperadmin` in source causes Web tests to fail (proves tests no longer test cloned logic) |
| `QA01-T06` | Flutter tests cover all 3 roles & real router | `test/features/superadmin/` exists and passes; cold-start deep-link & tab-state tests run through `StatefulShellRoute` |
| `QA01-T07` | Real browser E2E captures console/CSP/overflow errors | Any uncaught console error, CSP violation, failed network request (unexpected), or horizontal overflow at 390px fails `browser-e2e` |
| `QA01-T08` | Nightly staging uses real Firestore & 2 workers | Staging run verifies cross-worker `system_config` propagation, restart persistence, and Razorpay `rzp_test_*` reconcile (`ADM-22` §G) |
| `QA01-T09` | Security scans block bad inputs (`QA01-GAP-04`) | Test PR containing a dummy private key or known-vulnerable package fails `security-and-container` |
| `QA01-T10` | Zero production data access | Staging credentials point only to the test Firebase project; production project IDs/secrets absent from CI test jobs |
| `QA01-T11` | Evidence bundle completeness | Every release candidate has JUnit XML, lcov, `release_gate_summary.json`, E2E JSON, and 390/768/1440 screenshots archived |
| `QA01-T12` | iOS build verified on macOS (`ADM22-GAP-04`) | `macos-latest` job builds unsigned/debug or signed IPA and runs iOS smoke tests; unexecuted iOS device flows explicitly marked `NOT VERIFIED` |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA01-GAP-01` (P1 — CI creates `Backend/venv` while `verify_release.sh` invokes `venv_linux/bin/python3`):**
   - **Evidence:** `.github/workflows/release-gate.yml:34-35` vs. `scripts/verify_release.sh:48`.
   - **Required fix:** Step 1 (interpreter resolution + CI alignment).

2. **`QA01-GAP-02` (P1 — Backend pytest pins `TESTING_MODE=true`, in-memory store, disabled rate limits, ignores 24 files, and has no Docker 3.12 smoke or coverage gate):**
   - **Evidence:** `Backend/tests/conftest.py:18-30, 40-65, 72-74`; `Backend/requirements.txt:37-38` (no `pytest-cov`).
   - **Required fix:** Steps 1–2.

3. **`QA01-GAP-03` (P1 — Web tests are SSR/`readFileSync`/cloned-logic checks; Flutter `integration_test/` uses fake sessions; 0 SuperAdmin Flutter tests):**
   - **Evidence:** `Frontend_Website/test/superadmin.test.mjs:19-87, 177-224` (`ADM22-GAP-01`, `PAR20-GAP-01`); `Android_App/integration_test/*.dart` (`PAR20-GAP-03`); `Android_App/test/` grep (`ADM22-GAP-03`).
   - **Required fix:** Steps 3–4.

4. **`QA01-GAP-04` (P1 — Missing security/supply-chain scans, real-Firestore multi-worker staging tier, real Razorpay test mode & macOS iOS runner):**
   - **Evidence:** `.github/workflows/release-gate.yml:38, 55-69` (`npm ci --no-audit`, SSH staging deploy only, no security/nightly/iOS jobs).
   - **Required fix:** Steps 1 & 5 (`ARC-09` §F.4).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Owner approvals needed for new dev/test dependencies:** `pytest-cov` (Python), `vitest` + `@testing-library/react` + `jsdom` (or `@playwright/test`) (Web), and any optional Firebase emulator / staging runner setup.
- **Recommendation:** Reuse the existing zero-dependency **Node 22 CDP scripts** (`scripts/e2e_browser_check.mjs`) for Tier 2 rather than adding a heavy browser framework if bundle/CI simplicity is preferred; use Vitest + RTL for component/router tests.
- **Recommendation:** Pin the Flutter SDK version in CI (e.g., via `.fvmrc` or explicit `flutter-version` in `subosito/flutter-action`) so `channel: stable` upgrades never unexpectedly break goldens or `go_router`/Riverpod APIs.
- **Assumption:** Production data is **never** used in any automated test tier; live Gemini smoke runs only against synthetic test students in staging.
