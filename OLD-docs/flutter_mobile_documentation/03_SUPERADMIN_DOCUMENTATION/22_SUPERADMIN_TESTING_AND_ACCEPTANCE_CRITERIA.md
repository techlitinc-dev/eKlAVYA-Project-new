# ADM-22 — SuperAdmin Testing & Acceptance Criteria (Evidence-Based QA & Release Sign-Off)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-22` |
| **Module Name** | SuperAdmin Testing & Acceptance Criteria (Unit, Widget, API Contract, Cross-Role RBAC, Payment Integrity, Multi-Worker Persistence, Real Browser & Android Device Verification) |
| **Persona** | SuperAdmin (`role: "superadmin"`); Student & Parent included wherever they intersect RBAC, family 360° reads, plan entitlements, assignments, and PYQ moderation |
| **Priority** | **P0** (final SuperAdmin quality gate; prevents marking `readFileSync`/duplicated-logic Web checks, pre-effect SSR renders, `TESTING_MODE=true` header-auth tests, or unexecuted Flutter admin flows as verified) |
| **Dependencies** | `ADM-00`–`ADM-21` (especially `21_SUPERADMIN_IMPLEMENTATION_PLAN.md` Waves 0–6); `../01_STUDENT_DOCUMENTATION/24_STUDENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`STU-24`), `../02_PARENT_DOCUMENTATION/20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`PAR-20`); Phase 6 `../06_QA_AND_RELEASE/TESTING_STRATEGY.md` |
| **Current implementation status** | **Existing suites audited in source (not executed in this documentation task).** Backend has **85** SuperAdmin security cases (covering only **20 of 36** `/api/superadmin/*` routes and **0 of 8** internal vector/embedding routes — `ADM22-GAP-03`), **17** Phase 4 cases (**1 pins the `200` zeroed-KPI outage bug** `ADM02-GAP-02` — `ADM22-GAP-02`), plus partial coverage in `test_phase6_exam_prep.py` (6), `test_subscriptions_all_roles.py` (10), `test_phase7_payments.py` (8), and `test_phase9_performance.py` (4) — **all under forced `TESTING_MODE=true` header auth, `InMemoryFirestoreClient`, and neutralized rate limits**. Web `superadmin.test.mjs` (3 suites / 10 subtests) tests **copy-pasted reimplementations** of `logLocalAudit`/`toPanelError`, **pre-effect SSR** renders asserting the misleading `"LIVE MONITORING ACTIVE"` badge (`ADM04-GAP-06`), and `readFileSync` import strings (`ADM22-GAP-01`). Flutter has **zero** SuperAdmin tests (`ADM22-GAP-03`) |
| **Source files analysed** | `Backend/tests/conftest.py` (`:18-30`, `:40-74`), `Backend/tests/{test_phase4_superadmin,test_superadmin_security,test_phase6_exam_prep,test_subscriptions_all_roles,test_phase7_payments,test_phase9_performance,test_phase0_security_data_integrity,test_token_service}.py` (AST-counted), `Backend/Dockerfile`, `Backend/start-prod.sh`, `Frontend_Website/package.json`, `Frontend_Website/test/superadmin.test.mjs`, `Android_App/test/`, `Android_App/integration_test/` (grep-verified: 0 SuperAdmin matches) |

---

## B. Module Purpose & Evidence Rules

- **Why it exists:** Define **exact, measurable pass/fail acceptance criteria** for every SuperAdmin module (`ADM-01`–`ADM-20`) and end-to-end administrative journey so QA can prove the control plane works with real HS256 authentication, real Firestore persistence across restarts/workers, enforced rate limits, truthful error states, and server-verified payments — not passing mocks, pinned bugs, or source-string checks.
- **Mandatory evidence statuses (never inflate):**

| Status | Required evidence |
|---|---|
| **NOT STARTED / IN PROGRESS** | Work not finished or actively being implemented |
| **BLOCKED** | Cannot proceed due to an unresolved owner decision (`ADM21-GAP-02`) or missing environment/credential (state exact blocker) |
| **IMPLEMENTED — TESTING PENDING** | Code written; automated suites not yet run or failing |
| **TESTED — BROWSER VERIFICATION PENDING** | Unit/widget/API/staging integration tests pass, but real browser/Android-device journey not yet executed |
| **COMPLETE AND VERIFIED** | All applicable automated tests pass **AND** the real end-to-end SuperAdmin journey has been executed in an actual browser or Android/iOS device against the isolated staging backend with recorded evidence (date, build/commit, fixture ID, screenshots/logs) |

- **Strict rules:**
  1. **Source inspection, `readFileSync` checks, copy-pasted helper clones in `.mjs` tests, `renderToString` SSR output, `TestClient`, fake-session widget flows, and mocked AI responses are NOT real browser/device verification.**
  2. **Never run destructive tests against production user data.** Use the isolated test Firebase project and Razorpay **`rzp_test_*`** keys only.
  3. **Never fabricate test results, payment captures, AI telemetry, or screenshots.** If a flow cannot be executed in the current environment (e.g., iOS on a Linux host), mark it **`NOT VERIFIED`** and provide exact manual steps (§H).
  4. **An HTTP `200` does not prove correctness.** Verify that an outage never renders as `0` KPIs, a failed Firestore write returns `503` (not `200`/`201`), a failed mutation never logs `outcome="success"`, a plan price edit never strands an in-flight Razorpay order, and manual Premium grants never count as collected revenue.
  5. **Tests that pin known bugs must be updated in the same PR as the fix** (e.g., `test_error_path_never_substitutes_demo_records` asserting `200` + `0` KPIs, and SSR tests asserting `"LIVE MONITORING ACTIVE"`).

---

## C. Existing SuperAdmin Test Suite Audit (Verified in Source)

### C.1 Backend (`Backend/pytest.ini`, `Backend/tests/conftest.py`)

- **Default `pytest` behavior (`conftest.py`):**
  - Forces `TESTING_MODE="true"` (`X-User-Id` / `X-User-Role` header auth), `DEMO_SEEDING="true"`, nonexistent `FIREBASE_CREDENTIALS_PATH` → `InMemoryFirestoreClient`, `IN_MEMORY_PERSIST="false"` (`:18-30`).
  - Neutralizes global rate limits (`RATE_LIMITS["default"] = 1_000_000`, `GLOBAL_RATE_LIMIT = 1_000_000_000`, `:72-74`) — so **login throttling (`ADM01-GAP-02`) and `429` CORS behavior (`ADM16-GAP-02`) are never exercised by default**.
  - `collect_ignore` (`:40-65`) excludes **24 files**, including `test_marks_and_sathee_endpoints.py`, `test_hermes.py`, `test_hermes_features.py`, and `comprehensive_endpoint_test.py`.
- **Active SuperAdmin-relevant suites (AST-verified function & parametrized case counts):**

| Suite | Test Functions / Cases | What It Actually Covers | What It Misses or Pins (Confirmed) |
|---|---|---|---|
| `test_phase4_superadmin.py` | 14 funcs / **17 cases** | Side-effect-free GETs on `/tests`, `/submissions`, `/analytics`, `/schedules`, `/public-stats` (`GAP-054`); health enum values & no demo fallback on `/overview` error (`GAP-028`); durable `audit_events` actor on `PUT /system-config` (`GAP-053`); `system_config` persistence + `422` on `free_daily_chat_cap=100000` (`GAP-026`); flashcard create/reload/tombstone (`GAP-027`); `limit` bounds on `/questions`, `/users`, `/tests` & `status` filter (`GAP-042`) | **`test_error_path_never_substitutes_demo_records:107-111` explicitly asserts `200` + `kpis.total_parents == 0` when Firestore throws** — pinning `ADM02-GAP-02`! No `expected_version` `409`, no failed-write `503`, no cross-worker reload, no `maintenance_mode`/rate-limit enforcement, no orphan-report resolve |
| `test_superadmin_security.py` | 20 funcs / **85 cases** | Missing header `401`, bad signature `401`, expired JWT `401`, 5 malformed headers `401`, Parent `403`, Student `403`, valid admin `200`, 5 bad logins `401`, valid dev login `200`; 20 `PROTECTED_ENDPOINTS` × (unauth `401`, Student `403`, Parent `403`) = 60 cases; no traceback/secret leak on SQLi string; prod missing creds/default password/custom bcrypt/JWT secret validation; `/demo-session` `403` in prod & no superadmin demo role; `/logout` revokes token (`401` on reuse) | **`PROTECTED_ENDPOINTS` lists only 20 of 36 admin routes** (`ADM22-GAP-03`): omits `/plans/manage`, `PUT /plans/{id}`, `/subscriptions`, `/payments/report`, `/questions/{id}/publish`, `/questions/import-csv`, `/pyq-coverage`, `/pyq-reports*`, `/pyq-documents*`, and all **8** `/api/vector-search/*` & `/embeddings/*` routes. Valid-login tests hardcode `"SuperAdmin123!"` in non-prod (`:194, 418, 441`); no login `429` throttling test |
| `test_phase6_exam_prep.py` | 6 funcs / **6 cases** | 1 SuperAdmin moderation flow (`:85-122`): resolve requires `note` (`422`), persists `status="resolved"` + `resolved_by`, open-list exclusion, missing report `404`, Parent `401`/`403` | Only covers Firestore-backed report `R1`; **never** tests memory-only orphan report `R2` (`ADM18-GAP-01`), `409` re-resolve, `status` boolean collision, or 200-row queue cap |
| `test_subscriptions_all_roles.py` | 10 funcs / **10 cases** | 2 admin tests: Parent `403` on `/subscriptions`, `/plans/manage`, `PUT /plans/{id}`, `/payments/report`; plan price/discount override; `is_active=False` blocks new orders; `/subscriptions?status=active` & `/payments/report` happy path | Does **not** test editing price with an in-flight pending order (`ADM07-GAP-01`), preserving existing subscriber entitlements on deactivation (`ADM07-GAP-02`), `Pending`/`Cancelled` counts (`ADM08-GAP-01`), `₹0` paid plan (`ADM07-GAP-04`), or refund webhooks |
| `test_phase7_payments.py` | 5 funcs / **8 cases** | Webhook HMAC, replay dedupe, underpaid webhook `400`, reconcile ownership & unpaid order | No admin revenue reconciliation, `payment.failed`/refund webhook recording (`ADM09-GAP-01`), or Docker Python 3.12 import (`PAR15-GAP-01`) |
| `test_phase9_performance.py` | 4 funcs / **4 cases** | Unique OpenAPI `operationId`s; `/api/superadmin/users?limit=50&offset=450` on 500+500 docs completes `< 5.0s` **in-memory** (`:52-71`) | Wall-clock `<5s` on `InMemoryFirestoreClient` does **not** bound Firestore read amplification (N+1² `ADM03-GAP-01`) against real Firestore; no `/overview` or `/payments/report` perf budget |
| `test_phase0_security_data_integrity.py` & `test_token_service.py` | 27 + 9 funcs / **36 cases** | Shared JWT signing/expiry, Phase 0 ownership & security helpers (1 SuperAdmin reference each) | No multi-worker `system_config` cache invalidation, no `TESTING_MODE=false` full 36-route admin matrix |

### C.2 Web (`Frontend_Website/test/superadmin.test.mjs`)

- **3 top-level suites / 10 subtests (`node --test`):**
  1. **`Local Audit Log Suite` (2 subtests, `:19-121`):** Defines a **local copy** of `logLocalAudit`/`getLocalAuditLogs` inside the test file (`:19-60`) instead of importing `src/superadmin/localAudit.ts`. It tests the test's own clone — and validates the forgeable `localStorage` audit log (`ADM17-GAP-05`).
  2. **`Error Mapping toPanelError Suite` (3 subtests, `:63-166`):** Defines a **local copy** of `toPanelError` (`:63-87`) instead of importing `src/superadmin/api.ts`. It does not test the real Axios interceptor, `429` `retry_after`, or `{status: false}` outage envelopes.
  3. **`Workflow Monitoring Live Pages Suite` (5 subtests, `:168-225`):** Uses Vite `ssrLoadModule` + `renderToString` (`:177-199`) — `useEffect` **never runs**, so it only asserts the pre-effect `"Refreshing..."` skeleton, the endpoint path string, and the **misleading `"LIVE MONITORING ACTIVE"` banner** (`ADM04-GAP-06`). Subtest 5 (`:211-224`) uses **`fs.readFileSync`** to assert import strings.
- **Confirmed (`ADM22-GAP-01`):** `package.json` has **no** Vitest, React Testing Library, Playwright, or Cypress. Passing `npm test` cannot detect duplicate nav bars (`ADM19-GAP-01`), pre-login error-card guards (`ADM19-GAP-02`), hardcoded "Demo Data Environment" (`ADM16-GAP-03`), unconfirmed one-click `Revoke` (`ADM05-GAP-03`), role-inverted assignment UI (`ADM12-GAP-04`), or dark amber/slate styling (`GAP-07`).

### C.3 Flutter (`Android_App/test/`, `Android_App/integration_test/`)

- **Zero SuperAdmin tests (`ADM22-GAP-03`):** Case-insensitive grep for `superadmin|superAdmin|SuperAdmin` across `Android_App/test/` and `Android_App/integration_test/` returns **0 matches**.
- Existing router/session tests assume Student vs. Parent only; an admin session would be classified as Parent (`ADM19-GAP-05`). There are zero tests for `Role.superadmin`, admin interceptors, `SuperAdminShellPage`, confirmation dialogs, sanitized DTOs, Light Lavender admin goldens, or tablet layouts.

---

## D. Test Environments, Fixtures & Commands

### D.1 Test Accounts & Data Fixtures (Isolated Staging Only)

| Fixture | Role / Type | State | Purpose |
|---|---|---|---|
| `ADM` | SuperAdmin | Env/bcrypt or named account + MFA (per §K.1 of `ADM-21`) | Primary admin actor; verified `actor_id` in `audit_events` |
| `ADM2` | Second admin session | Concurrent tab/worker session | `system_config` optimistic-lock `409` conflict & concurrent moderation `409` |
| `P1` / `S1` | Free Parent + Child | JEE Main, Free | Free-tier visibility, manual grant/revoke target |
| `P2` / `S2` | Premium Monthly Parent + Child | NEET-UG, Parent-payer Premium | Entitlement parity across `/users` & `/subscriptions`; plan deactivation grandfathering |
| `P3` / `S3a`, `S3b` | Free Parent + 2 Children | `S3a` Free, `S3b` student-owned Premium | Family 360° drill-down, student-owned Premium status, broken-link remediation |
| `P4` / `S4` | Premium Yearly Parent | `cancel_at_period_end=true` & expired variants | `Cancelling`/`Expired` filters, expiry sweeper |
| `S5` | Unlinked Student | JEE Advanced | Cross-family negative tests; non-admin `403` matrix |
| `O1` | Razorpay test order | `created`/`pending` at ₹999 | Plan price edit → capture `O1` at ₹999 → Premium activates (`ADM07-GAP-01`) |
| `R1` / `R2` | PYQ reports | `R1` Firestore-backed; `R2` worker-memory-only | Orphan-free resolution (`ADM18-GAP-01`), `409` re-resolve |
| Perf seed | 500 parents, 1,500 students, 5,000 transactions, 10,000 questions | Test Firestore project | Query-count bounds & p95 latency gates (`ADM03-GAP-01`, `ADM09-GAP-03`) |

### D.2 Exact Test Commands

```bash
# ── Tier 0: Container / Python-version startup & fail-closed env smoke (PAR15-GAP-01, ADM16-GAP-01) ──
docker build -t eklavya-api-test ./Backend
docker run --rm eklavya-api-test python -c "from main import app; print('startup OK')"
docker run --rm -e ENVIRONMENT=production -e JWT_SECRET= -e SUPERADMIN_PASSWORD_HASH= eklavya-api-test \
  python -c "from core.config import load_settings; load_settings()" && exit 1 || echo "fail-closed OK"

# ── Tier 1A: Backend unit & API contract tests (in-memory, fast) ──
cd Backend
pytest -q
pytest -q tests/test_superadmin_security.py tests/test_phase4_superadmin.py \
  tests/test_phase6_exam_prep.py tests/test_subscriptions_all_roles.py \
  tests/test_phase7_payments.py tests/test_phase9_performance.py \
  tests/test_phase0_security_data_integrity.py tests/test_token_service.py \
  tests/test_marks_and_sathee_endpoints.py   # explicitly included despite collect_ignore

# ── Tier 1B: Web static checks, TypeScript & production build (+ DOM tests once approved) ──
cd Frontend_Website
npm test
npm run build   # tsc -b && vite build (must pass with 0 TS errors)
# After ADM22-GAP-01 approval: npx vitest run src/superadmin

# ── Tier 1C: Flutter static analysis, unit & widget tests ──
cd Android_App
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after admin DTO changes
flutter analyze
flutter test --coverage
flutter test test/features/superadmin/ test/core/ test/router/

# ── Tier 1D: Widget-level integration flows (fake repos — NOT live E2E) ──
flutter test integration_test/

# ── Tier 2: Isolated staging E2E (TESTING_MODE=false + real HS256 + 2 Uvicorn workers + test Firestore + rzp_test_*) ──
# Start two workers against the TEST Firebase project (ENVIRONMENT=staging, HERMES_MOCK=false, rate limits enabled), then:
EKLAVYA_STAGING_BASE_URL=http://127.0.0.1:8000 EKLAVYA_STAGING_WORKER2_URL=http://127.0.0.1:8001 \
  pytest -q tests/staging/test_superadmin_e2e.py

# ── Release build verification ──
cd Android_App
flutter build apk --release --dart-define=EKLAVYA_BASE_URL=https://<staging-api-host>
```

---

## E. Feature-by-Feature Acceptance Criteria (`ADM-01`–`ADM-20`)

### E.1 SuperAdmin Authentication, Session & Route Guards (`ADM-01`, `ADM-19`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-AUTH-01` | Fail-closed production boot | Docker + pytest | `ENVIRONMENT=production` with missing/placeholder `JWT_SECRET`, missing `SUPERADMIN_PASSWORD_HASH`, or default dev hash refuses login/boot (`ADM16-GAP-01`); unset `ENVIRONMENT` never silently enables dev credentials; `/ready` returns `503` on `memory_fallback` in production |
| `ADM22-AUTH-02` | Container startup on Python 3.12 & 3.14 | Tier 0 + CI | `from main import app` succeeds inside `python:3.12-slim` and on 3.14 (`PAR15-GAP-01`) |
| `ADM22-AUTH-03` | Login throttling & MFA | Backend staging (`TESTING_MODE=false`) | >N failed `/api/superadmin/login` attempts from one IP/identity → `429` with `Retry-After` **and** CORS headers (`ADM01-GAP-02`, `ADM16-GAP-02`); unknown email & wrong password return identical `401`; MFA challenge enforced if approved |
| `ADM22-AUTH-04` | JWT claims & demo guard | Backend API | Admin JWT has no bogus `parent_id: "superadmin_root"` and TTL matches session policy (`ADM01-GAP-03`); `/demo-session` returns `403` in production and can never mint a `superadmin` session (`ADM01-GAP-06`) |
| `ADM22-AUTH-05` | Web guard, deep link & real logout | Web DOM + Chrome E2E | Logged-out visit to `/superadmin/payments` → `replace` redirect to `/superadmin/login?redirect=%2Fsuperadmin%2Fpayments` (no pre-login error card `ADM19-GAP-02`); external `?redirect=https://evil.example` rejected; expired token redirects; Logout calls `POST /api/superadmin/logout` → reused token gets `401` (`ADM01-GAP-01`) |
| `ADM22-AUTH-06` | Single admin shell & canonical routes | Web DOM + Chrome E2E | Exactly **1** nav bar rendered (`ADM19-GAP-01`); longest-prefix active link, legible badges, mobile drawer, no Student/Parent-only links; all 14 module routes + in-shell 404 resolve (`ADM19-GAP-03`/`04`); false "Demo Data Environment" banner replaced by real env status (`ADM16-GAP-03`) |
| `ADM22-AUTH-07` | Flutter admin session & router | Flutter unit/widget + device | `Role.superadmin` cold-opens to `/superadmin` (never Parent `ADM19-GAP-05`); Bearer attached to admin calls, omitted on `/login`; `401`/`403` clears admin session safely |

### E.2 Dashboard & System Health (`ADM-02`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-DASH-01` | Firestore outage never renders zeroed KPIs | Backend + Web/Flutter widget | With Firestore throwing, `/overview` returns approved outage contract (`503` or `200` + `status:false`/`errors` — **test updated from pinned `200`+`0` at `test_phase4_superadmin.py:107-111`**) and UI renders error/retry cards, **never** `0` parents or `₹0` revenue (`ADM02-GAP-02`) |
| `ADM22-DASH-02` | KPI parity & bounded reads | Backend staging + perf seed | Dashboard revenue & active-premium counts match `/payments/report` and `/subscriptions` under the approved definition (`ADM02-GAP-03`); Firestore read count bounded independent of total users (`ADM02-GAP-01`) |
| `ADM22-DASH-03` | Health pills & audit feed | Backend + widget | Health pills reflect real Firestore/Auth/Gemini/mock-mode states (cached probe), never hardcoded amber/`unknown` forever (`ADM02-GAP-04`); Recent Audit Trail reads durable `audit_events`, not worker memory (`ADM02-GAP-05`); Concept Walls paginate; Demo Seed hidden in prod (`ADM02-GAP-06`) |

### E.3 User Directory, Student 360° & Parent 360° (`ADM-03`–`ADM-05`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-USER-01` | Server pagination & search beyond 50 | Backend + Web/Flutter widget | With 500 parents / 1,500 students, search & page 2+ return exact records; Firestore reads ≤ `O(page_size)` (no N+1² `ADM03-GAP-01`/`02`); no fabricated defaults on partial failure (`ADM03-GAP-06`) |
| `ADM22-USER-02` | Validated, confirmed user actions | Backend API + widget | Accessible dialog (focus trap + Escape, no native `prompt()` `ADM03-GAP-07`) requires reason; `grant_premium` validates target (`404`), records `amount_paid: 0`, `granted_by`, `reason` (never fake `799900`/`auto_renew:true` `ADM03-GAP-03`); `award_xp` rejects negative/huge/non-numeric with `422` and increments atomically without fake `640` (`ADM03-GAP-04`); `reset_chat_cap` uses same day key as Hermes (`ADM03-GAP-05`) |
| `ADM22-FAM-01` | Canonical submissions & sanitized monitoring | Backend API | `submissions_24h` & `/submissions` reflect real submissions (`ADM04-GAP-01`); list endpoints omit `correct_answer`/solutions/heavy blobs (`ADM04-GAP-02`, `ADM20-GAP-03`); columns/filters match real schema (`ADM04-GAP-03`); sorted + `student_id` filter + pager (`ADM04-GAP-04`) |
| `ADM22-FAM-02` | Authorized Student/Parent 360° & parity | Staging E2E + widget | SuperAdmin reads `/api/parent/*` family views & Hermes student reads with audit entry (`ADM05-GAP-01`, `ADM04-GAP-05`); `/users`, `/subscriptions`, and Parent 360° show identical `effective_status` incl. student-owned Premium & cancelling (`ADM05-GAP-02`); one-click `Revoke`/plan-disable replaced by confirmation dialogs (`ADM05-GAP-03`); honest last-synced label replaces "LIVE MONITORING ACTIVE" (`ADM04-GAP-06`) |

### E.4 Role-Based Access Control & Internal Routes (`ADM-06`, `ADM-20`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-RBAC-01` | Full 36-route + 8-internal-route RBAC matrix | Backend staging (`TESTING_MODE=false`) | Every one of the **36** `/api/superadmin/*` routes returns `401` (unauth/expired/revoked) and `403` (Student/Parent); all **8** `/api/vector-search/*` & `/embeddings/*` routes reject Student/Parent JWTs (`ADM06-GAP-02`, `ADM20-GAP-05`) — expanding `PROTECTED_ENDPOINTS` from 20 to all routes (`ADM22-GAP-03`) |
| `ADM22-RBAC-02` | Unified principal & privileged-action policy | Backend API | All three auth stacks resolve one normalized principal (`ADM06-GAP-01`); SuperAdmin blocked from user payer routes (`/api/payment/*/P1`) and Student-only learning mutations; Roles reference screen matches enforced matrix (`ADM06-GAP-04`/`05`); role/status changes (if approved) sync Firebase custom claims + `users/{uid}.role` (`ADM06-GAP-03`) |
| `ADM22-RBAC-03` | OpenAPI ↔ TS/Dart contract parity | CI contract test | Every endpoint in `20_SUPERADMIN_API_MAPPING.md` matches FastAPI OpenAPI method/path/status and typed Dart/TS DTOs (`ADM20-GAP-01`/`06`) |

### E.5 Plans, Subscriptions & Payments (`ADM-07`–`ADM-09`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-BILL-01` | In-flight order grandfathering on plan edit | Backend staging (`rzp_test_*`) | Create order `O1` at ₹999 → `PUT /plans/premium_monthly` to ₹1,299 → capture `O1` → verifies ₹999, activates Premium, and records ₹999 revenue (`ADM07-GAP-01`) |
| `ADM22-BILL-02` | Plan deactivation & `₹0` guard | Backend API + widget | Deactivating `premium_monthly` blocks **new** orders but preserves `P2`'s Premium until `end_date` (`ADM07-GAP-02`); `price_inr <= 0` on paid plans → `422` (`ADM07-GAP-04`); savings strings computed dynamically (`ADM07-GAP-03`); override metadata & confirmation shown (`ADM07-GAP-05`) |
| `ADM22-BILL-03` | Truthful subscription monitoring | Backend + widget | `Pending` & `Cancelled`/`Revoked` tabs return real records (never hardcoded `0` `ADM08-GAP-01`); validated `status` filter, search & pager >200 (`ADM08-GAP-02`/`05`); expiring-soon filter & sweeper status per policy (`ADM08-GAP-04`) |
| `ADM22-BILL-04` | Payments & revenue integrity | Backend + Web/Flutter widget | `Pending Checkouts (24h)` replaces misleading "Pending Revenue"; refunds recorded via webhook (`ADM09-GAP-01`); `account_id`/date/status filters + pager (`ADM09-GAP-02`); `error_message`, copyable `payment_id`, and accurate `refunded` pill shown (`ADM09-GAP-05`); time-series/CSV export (if approved) match filtered rows (`ADM09-GAP-04`) |

### E.6 Content, Syllabus, Question Bank, Assignments & Moderation (`ADM-10`–`ADM-12`, `ADM-18`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-CMS-01` | Non-destructive question edit & CSV import | Backend + Web/Flutter widget | `PUT /questions/{id}` preserves `status` (draft stays draft), `official`, `sourceRef`, and real `videoSolutionUrl` (`ADM12-GAP-01`); CSV import sets `negativeMarks=-1` default, `published=false`, and parses NAT answers (`ADM12-GAP-02`); 300ms debounced search + pager >50 + unpublish confirm (`ADM12-GAP-03`); Firestore-backed store survives restart (`ADM12-GAP-06`) |
| `ADM22-CMS-02` | Cutoffs, flashcards & durable PYQ storage | Backend + staging | Cutoff update merges one `(branch, year, category)` without wiping siblings and returns `404` on unknown branch (`ADM10-GAP-01`); flashcard Firestore failure → `503` (never `201` `ADM10-GAP-03`); PYQ PDF uploads stream to Firebase/GCS Storage with retrieval URL & size guard (`ADM10-GAP-02`); dynamic years + MHT-CET categories (`ADM10-GAP-04`) |
| `ADM22-SYL-01` | Syllabus completeness & safe seeding | Backend + widget | NEET-UG & MHT-CET have >0 micro-topics (`ADM11-GAP-01`); Parent `force=true` reseed → `403` (`ADM11-GAP-02`); chapter-aware merge preserves weightages after dry-run migration (`ADM11-GAP-04`); tree view & honest coverage labels (`ADM11-GAP-03`/`05`) |
| `ADM22-ASSIGN-01` | Assignment creation role alignment (`GAP-015`) | Staging E2E + Web/Flutter | SuperAdmin Assessments reads Firestore `assignments` (`ADM12-GAP-05`) and provides **Create Assignment** builder → linked Student `S1` fetches by join code, submits, and appears in analytics; Parent builder removed/gated (`PAR00-GAP-03`) unless Parent-create approved |
| `ADM22-ISSUE-01` | Orphan-free, paginated moderation | Backend + Web/Flutter widget | Resolving memory-only report `R2` leaves **0** orphan Firestore docs (`ADM18-GAP-01`); queue sorted + paginated beyond 200 (`ADM18-GAP-02`); re-resolve → `409`; response separates `success: true` from `report_status: "resolved"` (`ADM18-GAP-04`); dedicated Issues queue shows question preview, reporter context & red error styling (`ADM18-GAP-03`/`06`) |

### E.7 AI Config, System Analytics, System Settings, Audit Logs & Announcements (`ADM-13`–`ADM-17`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-AI-01` | Live, versioned AI governance | Backend (2 workers) + widget | All 8 AI knobs exposed & enforced without restart across both workers within cache TTL (`ADM13-GAP-01`); destructive toggles require confirmation; canonical Gemini model shown from server (`ADM13-GAP-03`); versioned SOUL prompt viewer (`ADM13-GAP-04`); real/mock-labelled usage, error & latency telemetry (`ADM13-GAP-02`) |
| `ADM22-ANLY-01` | Truthful public & system analytics | Backend + Web/Chrome | Landing page shows real `/public-stats` values or hides the bar on failure — **zero** `?? 10` / `?? 17` fabricated counts (`ADM14-GAP-01`); `/public-stats` cached & rate-limited (`ADM14-GAP-03`); DAU/WAU/MAU & funnel series (if approved) match underlying collections (`ADM14-GAP-04`/`05`) |
| `ADM22-SET-01` | Middleware order, maintenance mode & concurrency | Backend staging + Web/Flutter | CORS headers present on `429` (`ADM16-GAP-02`); `X-User-ID` spoof ignored for anonymous limits; `/health`/`/ready` exempt; `maintenance_mode` blocks non-admin traffic (`503`) while allowing admin + Razorpay webhooks; concurrent `PUT /system-config` with stale `expected_version` → `409`; failed write → `503` (`ADM16-GAP-04`); `/public-stats` cacheable (`ADM16-GAP-05`) |
| `ADM22-AUD-01` | Post-commit durable audit & export | Backend staging + widget | Successful mutation writes `audit_events` with `actor_id`, `target_id`, `request_id`, redacted diff; **failed** mutation (`503`/`409`) writes `outcome="failure"` (or none for success-only action), **never** `success` (`ADM17-GAP-01`/`02`); login failures & sampled `403`s recorded; paginated filter by actor/target/outcome/date (`ADM17-GAP-03`/`04`); `localAudit.ts` removed (`ADM17-GAP-05`); CSV/JSON export & retention honored (`ADM17-GAP-06`) |
| `ADM22-NOT-01` | Announcements & operational alerts | Backend + widget (if P2 approved; else post-MVP) | Payment failure / AI outage / new report alerts reach SuperAdmin (`ADM15-GAP-04`); broadcasts enforce idempotency, audience consent & audit (`ADM15-GAP-05`) — or nav item honestly omitted/deferred (`ADM15-GAP-01`) |

### E.8 Light Lavender UI, Responsiveness, Accessibility & Performance (`GAP-07`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ADM22-UI-01` | Light Lavender theme on 100% of SuperAdmin surfaces | Golden + Chrome visual check | Background `#F8F5FF`, frosted white glass cards (`blur(16px)`), `#30204F` / `#807394` text, `#A78BFA→#6D45C6` gradient buttons; **zero** amber/slate dark backgrounds, black inputs, or white-on-white badges (`ADM02-GAP-07`, `ADM19-GAP-03`, `GAP-07`) |
| `ADM22-UI-02` | Responsive & accessibility | Widget + Chrome/Android device | `390×844`, `768×1024`, `1440×900` without horizontal overflow on users/payments/questions/audit tables; drawers trap focus & close on Escape; labeled inputs (`ADM18-GAP-06`); TalkBack/VoiceOver labels; ≥48dp targets; WCAG AA contrast |
| `ADM22-PERF-01` | Firestore query-count & p95 latency budgets | Staging + perf seed (§D.1) | `/users`, `/overview`, `/subscriptions`, `/payments/report`, `/questions`, `/audit-events` p95 < 800ms (warm) and Firestore document reads ≤ `2 × page_size + 10` per request on real test Firestore (`ADM03-GAP-01`, `ADM09-GAP-03`, `ADM14-GAP-03`) |

---

## F. Cross-Role & Data-Isolation Matrix (Must All Pass)

| Caller | Target resource / action | Expected result |
|---|---|---|
| SuperAdmin `ADM` | All 36 `/api/superadmin/*` endpoints (per `20_SUPERADMIN_API_MAPPING.md`) | `200`/`201` on valid input; `422` on schema/range violation; `404` on unknown target; `409` on version/state conflict; `503` on persistence failure — **never** false `200` |
| SuperAdmin `ADM` | All 8 `/api/vector-search/*` & `/embeddings/*` routes (if retained) | `200` (SuperAdmin-only) |
| SuperAdmin `ADM` | Read-only `/api/parent/*` family views, `/api/hermes/*` student reads, `/api/assignment/teacher/create` | `200` + `audit_events` entry for cross-user reads/mutations |
| SuperAdmin `ADM` | `/api/payment/create-order`, `/verify`, `/subscription/{P1}`, `/transactions/{P1}` as payer; `POST /api/hermes/chat`, `/quiz/submit`, `/notebook` as learner | `403 Forbidden` (admins manage platform; they do not impersonate payers/learners) |
| Student `S1` / Parent `P1` | Any `/api/superadmin/*` route (all 36) | `403 Forbidden` — zero state mutated, sampled security audit logged |
| Student `S1` / Parent `P1` | Any of the 8 `/api/vector-search/*` & `/embeddings/*` routes | `403 Forbidden` (`ADM06-GAP-02` fixed) |
| Parent `P1` | `POST /api/hermes/admin/seed-topics` (incl. `force=true`), `/api/assignment/teacher/create` | `403 Forbidden` (`ADM11-GAP-02`, `GAP-015`) |
| Unauthenticated / expired / logged-out (revoked) / wrong-secret / `alg:none` token | Any `/api/superadmin/*` route | `401 Unauthorized` → Web `replace` to `/superadmin/login?redirect=...`; Flutter clears admin session |
| Suspended/ deactivated admin (if named accounts approved) | Any `/api/superadmin/*` route with previously valid token | `401`/`403` immediately after `revoke_sessions` |
| Unauthenticated public caller | `GET /api/superadmin/public-stats` | `200` with real counts (cached/rate-limited), or `429` with CORS headers — **no** fabricated `10`/`17` fallback |

---

## G. Backend-Restart, Multi-Worker & Firestore Persistence Matrix

Run against **2 Uvicorn workers** (`:8000`, `:8001`) connected to the isolated test Firestore project. Perform the write on worker 1, read on worker 2 (after cache TTL), then **restart both workers** and read again with a fresh session.

| Write operation | Read-back verification (worker 2 + after full restart) |
|---|---|
| `PUT /system-config` (with `expected_version`) | Worker 2 enforces new limits/maintenance/AI toggles within TTL; `version` incremented; stale write returns `409`; restart preserves exact config |
| `PUT /plans/{id}` (price/discount/`is_active`) + capture pre-existing order `O1` | `O1` verifies at original order-time amount; new orders use new price; deactivated plan blocks new orders but `P2` keeps Premium until `end_date` |
| `POST /users/action` (`grant_premium`, `revoke_premium`, `award_xp`, `suspend_user`) | `/users` & `/subscriptions` show identical status; `transactions`/revenue exclude manual `₹0` grants; suspended user's sessions revoked; audit event persisted |
| `POST` / `PUT` / `DELETE` `/questions*` & `/questions/import-csv` | Draft stays draft; `official`/`sourceRef` intact; CSV rows `published=false`, `negativeMarks=-1`, NAT answers preserved; survive worker restart |
| `POST` / `DELETE` `/flashcards*` & `PUT /colleges/{id}` | Flashcard reload returns created card / omits tombstoned card; cutoff sibling categories preserved; failed Firestore write returned `503` and left no partial doc |
| `POST /pyq-documents/upload` & `POST /pyq-reports/{id}/resolve` | Uploaded PDF retrievable via Storage URL after restart; `R1` resolution persisted with `resolved_by`; `R2` (memory-only) resolved with **0** orphan Firestore docs |
| `POST /assignment/teacher/create` → Student submit | Assignment, join code, and submission persist in Firestore `assignments` and appear in `/assessments` & Student Monitoring |
| Failed mutation (forced Firestore `503`) & failed admin login | `audit_events` records `outcome="failure"` (never `success`); no partial document written; login throttle counter persisted/shared per approved backend |

---

## H. Real Browser & Android Device Verification Protocol

> **When browser/device automation is unavailable in the agent environment**, mark the flow **`TESTED — BROWSER VERIFICATION PENDING`** (or **`NOT VERIFIED`** for iOS on Linux) and hand the tester these exact steps.

### H.1 SuperAdmin Web (Chrome) Journey — ~20 minutes
1. Start staging FastAPI (`TESTING_MODE=false`, `ENVIRONMENT=staging`, isolated test Firestore, rate limits enabled, `rzp_test_*` keys) and `npm run build && npm run preview`. Open Chrome DevTools → **Network** + **Console** → enable **Preserve log**.
2. Visit `/superadmin/payments` while logged out → confirm redirect to `/superadmin/login?redirect=%2Fsuperadmin%2Fpayments` (no error card). Submit 6 wrong passwords → confirm `429` with CORS headers → log in as `ADM` → confirm landing on `/superadmin/payments`.
3. Verify **only one** sidebar/topbar renders; check the environment banner reflects staging/production (never hardcoded "Demo Data Environment"); visit `/superadmin/typo` → in-shell 404; open a second tab and confirm per-tab session behavior.
4. **Dashboard:** Stop the test Firestore emulator (or revoke test credentials briefly) → refresh → confirm error/retry cards appear and **no `0` KPIs** are shown; restore → confirm KPIs match Payments & Subscriptions and health pills show real states.
5. **Users & 360°:** Search for user #87 → open Student 360° (`S3b`) and Parent 360° (`P3`) → verify plan status matches `/subscriptions` → open Grant Premium dialog → press Escape (closes, no mutation) → confirm with reason → verify `amount_paid: 0` in Payments and audit entry in Audit Logs.
6. **Plans & Payments:** Create a Razorpay test order as `P1` (do not pay yet) → edit `premium_monthly` price in Plans → pay the old checkout in Razorpay test mode → verify original amount captured & Premium active → deactivate plan → verify `P2` still has Premium.
7. **Content & Issues:** Edit a draft question → save → verify still unpublished & `official`/`sourceRef` intact → import a CSV with 1 MCQ + 1 NAT → verify `published=false`, `negativeMarks=-1` → open Assessments → Create Assignment → verify Student `S1` sees it → open Issues → resolve `R1` (and `R2`) → verify `409` on second resolve.
8. **AI Config, Settings & Audit:** Toggle an AI cap/kill-switch → verify enforced on `:8001` without restart → open two tabs, edit `system_config` in both → verify second save shows `409` conflict dialog → filter Audit Logs by `outcome=failure` → export CSV → verify no secrets/OTPs in CSV.
9. **Logout & responsive:** Click Logout → verify `/api/superadmin/logout` `200` and Back button cannot reopen admin data → resize to `768×1024` and `390×844` → verify drawer, zero horizontal overflow, Light Lavender cards/inputs, and **0 uncaught console errors**.

### H.2 Android Phone & Tablet (Physical / Emulator, Razorpay Test Mode) — ~15 minutes
1. Install release APK built with `--dart-define=EKLAVYA_BASE_URL=https://<staging>`. Log in as Student `S1` → confirm `/student`; log out → log in as Parent `P1` → confirm `/parent`; log out → log in as `ADM` → **confirm `/superadmin` shell (not Parent)**.
2. Open Dashboard → verify real KPIs and outage card when staging backend is stopped → open Users → search & paginate → open `P3` Parent 360° → Grant/Revoke with confirmation dialog.
3. Open Subscriptions & Plans → verify counts and confirmation before plan edit/deactivation → open Payments → filter by `P1` → verify `O1` amount & status.
4. Open Content → Questions (search debounce, pagination) → Issues → preview question & resolve → Assessments → create assignment → log in as `S1` on a second device/profile → submit → verify visible in admin monitoring.
5. Rotate to tablet landscape (`768×1024` / `1280×800`) → verify navigation rail/drawer and data tables without clipped actions → enable TalkBack → verify labels & ≥48dp targets → log out → confirm token cleared and `/superadmin/login` shown.

### H.3 Evidence Record Template (Attach to PR / Release Report)
```text
Feature / Gap ID:
Build / Commit SHA:
Environment: [Staging API URL] | [Test Firebase project ID] | Python 3.12/3.14 | Workers: 2 | HERMES_MOCK=false | Razorpay TEST | SMTP [provider]
Device / Browser & OS:
Test account role / fixture ID (no passwords/tokens/OTPs):
Steps executed:
Automated tests run + pass/fail counts:
Actual result (screenshots / HAR / log excerpts attached):
Status: COMPLETE AND VERIFIED | TESTED — BROWSER VERIFICATION PENDING | NOT VERIFIED
Remaining issues:
```

---

## I. Implementation Steps (Building the SuperAdmin QA Suite)

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend security & regression suite (`ADM22-GAP-02`/`03`):** Add Tier 0 Docker Python 3.12 import + fail-closed unset/prod `ENVIRONMENT` smoke; add `TESTING_MODE=false` HS256 module with rate limits enabled (login `429` + CORS, spoofed `X-User-ID`, maintenance mode); expand `PROTECTED_ENDPOINTS` from 20 to **all 36** admin routes + **8** vector/embedding routes; update `test_phase4_superadmin.py:107-111` to assert the approved outage contract instead of `200`+`0`; add `O1` in-flight plan-edit capture, plan-deactivation entitlement retention, `expected_version` `409`, failed-write `503`, post-commit `outcome="failure"`, and `R2` orphan-free resolve tests | Every Wave 0 fix protected by an automated regression test | `ADM-21` Wave 0 |
| 2 | **Real Web component & E2E tests (`ADM22-GAP-01`):** With owner approval, add Vitest + React Testing Library (and/or Playwright) to test the **real** `superadmin/api.ts` error mapper (incl. `429`/`status:false`), `RequireSuperadmin` `?redirect=`, single `AppShell` nav, confirmation dialogs, `409` config conflict, and truthful outage cards — delete the duplicated `logLocalAudit`/`toPanelError` clones and replace the `"LIVE MONITORING ACTIVE"` SSR assertion | Real DOM/router regression coverage for SuperAdmin Web | `ADM-21` Waves 1–5 |
| 3 | **Flutter SuperAdmin test suite (`ADM22-GAP-03`):** Create `Android_App/test/features/superadmin/` covering `Role.superadmin` cold-start routing, `AuthInterceptor`/`ApiErrorMapper` (`422` list, `429`, `409`, `503`), sanitized DTO parsing, `SuperAdminShellPage` navigation, confirmation dialogs, and Light Lavender golden tests at phone & tablet sizes | `flutter analyze` & `flutter test --coverage` green | `ADM-21` Waves 1–5 |
| 4 | **Live 2-worker staging E2E & perf harness (`tests/staging/`):** Opt-in suite (skipped unless `EKLAVYA_STAGING_BASE_URL` is set) executing §E–§G against two Uvicorn workers on the test Firestore project with Firestore read-count instrumentation (`≤ 2 × page_size + 10`) and p95 latency assertions | Live HS256 → 2×FastAPI → Firestore + Razorpay test verification | Isolated staging env (§D) |
| 5 | **Manual browser & Android execution:** Execute §H.1 and §H.2 scripts; record evidence template (§H.3); mark iOS items `NOT VERIFIED` until run on macOS/iPhone (`ADM22-GAP-04`) | Honest verification statuses with real artifacts | Steps 1–4 |

---

## J. Master Release Sign-Off Checklist & Report Format

### J.1 Release Sign-Off Checklist
- [ ] **Startup & Auth:** FastAPI boots on `python:3.12-slim` and 3.14; production fails closed without secrets and `/ready` returns `503` on `memory_fallback`; login throttling/MFA active; Web logout revokes token; Flutter `Role.superadmin` routes to `/superadmin`.
- [ ] **RBAC & data isolation:** All 36 `/api/superadmin/*` routes + 8 internal vector/embedding routes reject Student/Parent (`403`) and unauthenticated/revoked (`401`); SuperAdmin family reads audited; SuperAdmin blocked from payer/learner mutations; assignment creation matches `GAP-015` policy.
- [ ] **Data & billing integrity:** In-flight Razorpay orders survive plan price edits; plan deactivation preserves active subscribers; manual grants record `₹0` (never fake `799900`); question edits/CSV imports/cutoff merges/flashcard writes are non-destructive and fail honestly (`503`); `R2` resolution creates 0 orphan docs; 100% persistence across 2-worker restart.
- [ ] **Truthful operations:** Firestore outage never renders `0` KPIs; landing page has zero fabricated telemetry; `system_config` changes propagate across workers with `409` conflict protection and maintenance mode; audit log records post-commit outcomes (`success`/`failure`) and exports redacted CSV.
- [ ] **UI/UX:** Light Lavender Luxury theme on 100% of SuperAdmin Web & Flutter screens; single Web nav bar; responsive at 390 / 768 / 1440 widths; drawers/dialogs keyboard-accessible; Play Billing policy (`GAP-06`) resolved before store submission.
- [ ] **Tests:** Backend `pytest` (incl. explicit JWT suites & 2-worker staging E2E) + Web build/DOM tests + `flutter analyze` + `flutter test` all green; real Chrome & Android evidence recorded (or unverified items explicitly listed).

### J.2 QA Summary Report Template
| Metric | Count / Value |
|---|---|
| Total SuperAdmin acceptance checks (§E + §F + §G) | *(fill from run)* |
| Passed (automated) | |
| Passed (real browser / Android device) | |
| Failed | |
| Blocked (owner decision / missing env) | |
| NOT VERIFIED (e.g., iOS on Linux host) | |
| Critical (P0/P1) open blockers | |
| Release recommendation | **HOLD** / **APPROVE FOR STAGING** / **APPROVE FOR RELEASE** |

---

## K. Confirmed Testing Gaps & Recommendations

### Confirmed Issues

1. **`ADM22-GAP-01` (P1 — Web SuperAdmin tests clone implementation logic, render pre-effect SSR only, and pin misleading UI):**
   - **Evidence:** `Frontend_Website/test/superadmin.test.mjs:19-87` defines local copies of `logLocalAudit` and `toPanelError` instead of importing `src/superadmin/localAudit.ts` / `api.ts`. `:177-209` uses `renderToString` (no `useEffect`/network) and asserts `"LIVE MONITORING ACTIVE"` (`ADM04-GAP-06`); `:211-224` uses `fs.readFileSync` import-string checks. `package.json` has no Vitest, React Testing Library, or Playwright.
   - **Impact:** `npm test` passes even when the real client breaks on `429`/`status:false`, the guard drops `?redirect=`, duplicate nav bars render, or outages show `0` KPIs.
   - **Required fix:** Implement Step 2 (real DOM/router tests against production exports) and execute §H.1 in Chrome before any `COMPLETE AND VERIFIED` claim.

2. **`ADM22-GAP-02` (P1 — Backend pytest runs on forced header auth + in-memory store with rate limits disabled, ignores 24 files, and pins the `200` zeroed-KPI outage bug):**
   - **Evidence:** `Backend/tests/conftest.py:18-30, 72-74` forces `TESTING_MODE="true"`, `InMemoryFirestoreClient`, and `RATE_LIMITS=1_000_000`; `:40-65` ignores 24 files. `test_phase4_superadmin.py:107-111` (`test_error_path_never_substitutes_demo_records`) explicitly asserts `r.status_code == 200` and `body["kpis"]["total_parents"] == 0` when Firestore throws (`ADM02-GAP-02`). No suite tests Python 3.12 Docker import (`PAR15-GAP-01`), unset `ENVIRONMENT` fail-closed boot (`ADM16-GAP-01`), `expected_version` `409` (`ADM16-GAP-04`), 2-worker config propagation, `O1` plan-edit capture (`ADM07-GAP-01`), or memory-only orphan report `R2` (`ADM18-GAP-01`).
   - **Required fix:** Implement Steps 1 & 4, updating pinned-bug assertions in the same PR as the backend fix.

3. **`ADM22-GAP-03` (P1 — RBAC suite checks only 20 of 36 admin routes and 0 of 8 internal vector/embedding routes; Flutter has zero SuperAdmin tests):**
   - **Evidence:** `test_superadmin_security.py:212-241` `PROTECTED_ENDPOINTS` omits 16 admin routes (plans, subscriptions, payments report, publish, CSV import, PYQ coverage/reports/documents) and all 8 `/api/vector-search/*` & `/embeddings/*` routes (`ADM06-GAP-02`). Grep for `superadmin|superAdmin|SuperAdmin` in `Android_App/test/` and `Android_App/integration_test/` returns **0 matches**.
   - **Required fix:** Expand the RBAC matrix to 44 routes in Step 1 and build `test/features/superadmin/` in Step 3 alongside `ADM-21` Waves 1–5.

4. **`ADM22-GAP-04` (P2 — Platform & external-provider verification asymmetry):**
   - **Evidence:** The development host is Linux; iOS builds (Razorpay iOS sheet, Keychain session storage, camera/PDF upload permissions) cannot run without macOS + Xcode + an Apple device/simulator. Live Gemini quality/latency, real SMTP delivery, multi-worker production WSGI/ASGI behavior, and Razorpay native UPI/card sheets require real staging credentials and physical devices.
   - **Required fix:** Mark iOS and unexecuted live-provider journeys `NOT VERIFIED` with §H manual steps until executed on real hardware — never infer from Linux/Android or mock passes.

### Recommendations (Not Confirmed Bugs)

- Split CI into **PR checks** (Tier 0 Docker import + fail-closed env + Tier 1 backend pytest incl. explicit JWT suites + Web `tsc`/build + DOM tests + `flutter analyze` + `flutter test`) and **nightly/release checks** (Tier 2 2-worker isolated staging E2E + Razorpay test mode + live Gemini/SMTP smoke + golden screenshots).
- Add an OpenAPI ↔ Dart/TS path/role diff check (`20_SUPERADMIN_API_MAPPING.md`) to CI so any of the 36 admin routes or 8 internal routes missing an RBAC test or DTO fails the build automatically.
- Instrument Firestore read counts in staging tests (assert `≤ 2 × page_size + 10`) rather than relying on in-memory wall-clock assertions like `< 5.0s`.
- Keep a persistent `QA_EVIDENCE/` artifact bundle per release candidate (outside source control if it contains screenshots) so every `COMPLETE AND VERIFIED` claim is auditable.
