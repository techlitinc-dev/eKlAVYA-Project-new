# Parent Module — Testing & Acceptance Criteria (Evidence-Based QA & Release Sign-Off)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Testing & Acceptance Criteria (Unit, Widget, API Contract, Cross-Family RBAC, Persistence, Razorpay Test-Mode, Real Browser & Android Device Verification) |
| **Persona** | Parent (primary); Student & SuperAdmin included where they intersect child ownership, entitlements, and homework/report moderation |
| **Module ID** | `PAR-20` |
| **Priority** | **P0** (final Parent quality gate; prevents marking `readFileSync` source checks, fake-session widget flows, or mocked AI responses as verified) |
| **Dependencies** | `PAR-00`–`PAR-19` (especially `19_PARENT_IMPLEMENTATION_PLAN.md` Waves 0–6); `STU-24` (shared backend/Flutter QA harness); Phase 6 `06_QA_AND_RELEASE/*` |
| **Current implementation status** | **Existing suites audited in source:** Backend `pytest` (`test_phase3_parent_portal.py` 13 tests, `test_parent_briefings.py` 10 tests, `test_subscriptions_all_roles.py` 13 tests, `test_phase7_payments.py` 7 tests) — **all run under forced `TESTING_MODE=true` header auth + in-memory Firestore with rate limits neutralized** (`PAR20-GAP-02`) · Web `node --test` `phase3-parent-portal.test.mjs` & related files — **`readFileSync` string assertions only, no DOM/browser** (`PAR20-GAP-01`) · Flutter 10 `test/features/parent/*.dart` files + `integration_test/` — **fake `SessionManager`/repos, some asserting pre-fix bugs** (`PAR20-GAP-03`) · **Missing:** Python 3.12 Docker import test, Firebase+Firestore reset test, cross-family goal/diagnostic BOLA tests, Parent transaction-history tests, live staging HS256 → FastAPI → Firestore E2E, Razorpay native device checkout, TTS playback, and Light Lavender Parent goldens |
| **Source files analysed** | `Backend/tests/conftest.py` (`:18-30`, `:40-74`), `Backend/tests/{test_phase3_parent_portal,test_parent_briefings,test_subscriptions_all_roles,test_phase7_payments}.py`, `Frontend_Website/package.json` (`:6-11`), `Frontend_Website/test/{phase3-parent-portal,phase7-payments,subscriptions,analytics-viewers,schedule}.test.mjs`, `Android_App/test/features/parent/*.dart` (10 files), `Android_App/test/features/payment/payment_test.dart`, `Android_App/test/core/route_test.dart`, `Android_App/integration_test/*.dart` (7 files) |

---

## B. Module Purpose & Evidence Rules

- **Why it exists:** Define **exact, measurable pass/fail acceptance criteria** for every Parent feature and end-to-end journey so QA can prove the portal works with real authentication, real Firestore persistence, real entitlement checks, and real payment verification — not just passing mocks or source-string checks.
- **Mandatory evidence statuses (never inflate):**

| Status | Required evidence |
|---|---|
| **NOT STARTED / IN PROGRESS** | Work not finished or actively being implemented |
| **BLOCKED** | Cannot proceed due to an unresolved owner decision or missing environment/credential (state exact blocker) |
| **IMPLEMENTED — TESTING PENDING** | Code written; automated suites not yet run or failing |
| **TESTED — BROWSER VERIFICATION PENDING** | Unit/widget/API/staging integration tests pass, but real browser/Android-device journey not yet executed |
| **COMPLETE AND VERIFIED** | All applicable automated tests pass **AND** the real end-to-end Parent journey has been executed in an actual browser or Android/iOS device against the isolated staging backend with recorded evidence (date, build/commit, fixture ID, screenshots/logs) |

- **Strict rules:**
  1. **`readFileSync` assertions (`Frontend_Website/test/*.mjs`), `TestClient`, widget tests, fake-session `integration_test/` flows, and source inspection are NOT real browser/device verification.**
  2. **Never run destructive tests against production user data.** Use the isolated test Firebase project and Razorpay **`rzp_test_*`** keys only.
  3. **Never fabricate test results, OTPs, payment captures, or screenshots.** If a flow cannot be executed in the current environment (e.g., iOS on a Linux host), mark it **`NOT VERIFIED`** and provide exact manual steps (§H).
  4. **An HTTP `200` from Gemini or Razorpay does not prove correctness.** Verify AI output uses the selected child's real data and exam scope, persists honestly, and returns `503` (persisting nothing) on provider failure; verify Premium activates **only** after server-side signature + capture verification.

---

## C. Existing Parent Test Suite Audit (Verified in Source)

### C.1 Backend (`Backend/pytest.ini`, `Backend/tests/conftest.py`)

- **Default `pytest` behavior (`conftest.py`):**
  - Forces `TESTING_MODE="true"` (`X-User-Id` / `X-User-Role` header auth), `DEMO_SEEDING="true"`, nonexistent `FIREBASE_CREDENTIALS_PATH` → `InMemoryFirestoreClient`, `IN_MEMORY_PERSIST="false"` (`:18-30`).
  - Neutralizes global rate limits (`RATE_LIMITS["default"] = 1_000_000`, `GLOBAL_RATE_LIMIT = 1_000_000_000`, `:72-74`).
  - `collect_ignore` (`:40-65`) excludes **24 files**, including `test_marks_and_sathee_endpoints.py`, `test_hermes.py`, `test_hermes_features.py`, and `comprehensive_endpoint_test.py`.
- **Active Parent-relevant suites:**

| Suite | Tests | What It Actually Covers | What It Misses (Confirmed) |
|---|---|---|---|
| `test_phase3_parent_portal.py` | 13 | SuperAdmin-only assignment creation (`403` for Parent/Teacher), internal teacher scope, owning-parent unlink, email-schedule config honesty, unlinked-child schedule rejection, `push=true` `422` | Option B OTP **delivery** (`PAR04-GAP-02`), child `PUT`/`DELETE` `500` (`PAR04-GAP-04`), goal `goal_id` ownership (`PAR05-GAP-01`) |
| `test_parent_briefings.py` | 10 | Free `403` on Premium summary/weekly while basic weekly `200`; cross-parent `403`; expired sub `403`; quiet-day template; Gemini outage/invalid JSON → `503` & nothing persisted; `GET /summary` doesn't swallow outage | Force-refresh policy (`PAR08-GAP-02`), week-date alignment & IST boundaries (`PAR08-GAP-06/07`), student-owned Premium inheritance (`PAR14-GAP-04`) |
| `test_subscriptions_all_roles.py` | 13 | Student Free defaults, Student self-purchase unlock & history (`len==1`), Parent purchase covering linked child, invalid signature/underpayment/uncaptured rejection, SuperAdmin payments report | **Parent** `/transactions/{pid}`, cross-parent `/transactions` `403`, descending order, `failed`/`refunded`/`error_message`, Docker/Python 3.12 import (`PAR15-GAP-06`) |
| `test_phase7_payments.py` | 7 | Webhook HMAC, replay dedupe, underpaid webhook `400`, reconcile ownership & unpaid order | `payment.failed` webhook (`STU18-GAP-07`), reconcile marking failed orders `failed` (`PAR15-GAP-03`), ownership-before-failure on `/verify` (`STU18-GAP-05`), renewal stacking (`STU18-GAP-06`) |

- **Critical backend gaps (`PAR20-GAP-02`):** No test runs with `TESTING_MODE=false` + real HS256 Bearer tokens against real Firestore; no test covers `PAR01-GAP-01` (Firebase Auth + Firestore reset), `PAR05-GAP-01` (cross-family `update_goal`), `PAR07-GAP-02` (Parent diagnostic `start`/`submit` BOLA), or `PAR18-GAP-01` (`syllabus_coverage` Parent `KeyError`).

### C.2 Web (`Frontend_Website/test/*.test.mjs`)

- `package.json:10` runs `node --test` on 16 `.mjs` files. `test/phase3-parent-portal.test.mjs:12-26` uses **`readFileSync(join(srcDir, 'pages', 'ParentPortal.tsx'), 'utf8')`** and `assert.ok(src.includes(...))`.
- **Confirmed (`PAR20-GAP-01`):** These are **static source-text checks**, not React DOM, router, or browser tests. `package.json` has **no** Vitest, React Testing Library, Playwright, or Cypress. Consequently, passing `npm test` **cannot** detect broken tab↔URL sync (`PAR17-GAP-01`), false "No Child Linked" (`PAR17-GAP-02`), hidden production reset inputs (`PAR16-GAP-01`), `Promise.all` coupling (`PAR15-GAP-05`), or wrong `overview.*` keys (`PAR06-GAP-01`).

### C.3 Flutter (`Android_App/test/`, `Android_App/integration_test/`)

- **Parent unit/widget files (10):** `parent_dtos_test.dart`, `parent_remote_data_source_test.dart`, `parent_repository_test.dart`, `exam_dtos_test.dart`, `exam_remote_data_source_test.dart`, `exam_repository_test.dart`, `parent_pages_test.dart`, `schedule_test_page_test.dart`, `scheduled_tests_tracker_page_test.dart`, `scheduling_flow_test.dart` — plus related `payment/payment_test.dart`, `schedule/*`, `onboarding/*`, `core/route_test.dart`.
- **Confirmed (`PAR20-GAP-03`):**
  - `scheduling_flow_test.dart:19-37` (`FlowSessionManager`) and all 7 `integration_test/*.dart` files inject **fake sessions** (`'flow_parent_token'`, `'child_integration_jwt'`) and **fake repositories** — zero FastAPI/Firestore/Razorpay traffic.
  - `parent_pages_test.dart:347-358` **asserts the false "Password Reset Not Available" stub** (`PAR16-GAP-02`).
  - `payment_test.dart:175-184` **asserts the misleading `"demo"` checkout failure suffix** (`PAR14-GAP-01`) and has **zero** Payment History tests (`PAR15-GAP-06`).
  - `route_test.dart:6-44` tests string constants/builders only (`PAR17-GAP-06`).
  - Zero tests for `ParentShellPage`, `ParentChildContext`, AI Weekly, Voice TTS, or Light Lavender Parent goldens.

---

## D. Test Environments, Fixtures & Commands

### D.1 Test Accounts & Data Fixtures (Isolated Staging Only)

| Fixture | Role | Plan | Exam / Children | Purpose |
|---|---|---|---|---|
| `P1` | Parent | Free | Child `S1` (JEE Main, Free) | Free gates (`403` on AI Weekly / Daily Summary), basic weekly metrics, Upgrade CTA |
| `P2` | Parent | Premium Monthly (own) | Child `S2` (NEET-UG, inherited Premium) | Parent-payer propagation (`source: "parent"`), Razorpay checkout, AI Weekly, Voice Briefing |
| `P3` | Parent | Free | Children `S3a` (Free) + `S3b` (student-owned Premium) | Multi-child context switching, per-child entitlement gates, student-owned Premium visibility (`PAR14-GAP-04`) |
| `P4` | Parent | Premium Yearly (expired / cancel-at-period-end variants) | Child `S4` (MHT-CET, zero history) | Expired fallback to Free, cancellation until `end_date`, MHT-CET schedule scope, zero-seed honesty |
| `S5` | Student (unlinked) | Free | JEE Advanced | Option B OTP linking target; cross-family BOLA negative tests against `P1`–`P4` |
| `ADM` | SuperAdmin | N/A | — | Assignment creation (`GAP-015`), plan overrides, PYQ report queue; `403` on `/api/payment/*` user routes |

### D.2 Exact Test Commands

```bash
# ── Tier 0: Container / Python-version startup smoke (PAR15-GAP-01) ──
docker build -t eklavya-api-test ./Backend
docker run --rm eklavya-api-test python -c "from main import app; print('startup OK')"
cd Backend && python3 --version && python3 -c "from main import app; print('local startup OK')"

# ── Tier 1A: Backend unit & API contract tests (in-memory, fast) ──
cd Backend
pytest -q
# Explicitly include JWT/RBAC suites excluded by collect_ignore:
pytest -q tests/test_marks_and_sathee_endpoints.py tests/test_phase0_security_data_integrity.py \
  tests/test_phase3_parent_portal.py tests/test_parent_briefings.py \
  tests/test_phase7_payments.py tests/test_subscriptions_all_roles.py \
  tests/test_schedule_verification.py tests/test_token_service.py

# ── Tier 1B: Web static checks, TypeScript & production build ──
cd Frontend_Website
npm test
npm run build   # tsc -b && vite build (must pass with 0 TS errors)

# ── Tier 1C: Flutter static analysis, unit & widget tests ──
cd Android_App
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after DTO changes
flutter analyze
flutter test --coverage
flutter test test/features/parent/ test/features/payment/ test/features/schedule/ test/router/

# ── Tier 1D: Widget-level integration flows (fake repos — NOT live E2E) ──
flutter test integration_test/

# ── Tier 2: Isolated staging E2E (TESTING_MODE=false + real HS256 + isolated Firestore + rzp_test_*) ──
# Start FastAPI against the TEST Firebase project (HERMES_MOCK=false, SMTP configured), then:
EKLAVYA_STAGING_BASE_URL=http://127.0.0.1:8000 pytest -q tests/staging/

# ── Release build verification ──
cd Android_App
flutter build apk --release --dart-define=EKLAVYA_BASE_URL=https://<staging-api-host>
```

---

## E. Feature-by-Feature Acceptance Criteria (`PAR-01`–`PAR-18`)

### E.1 Authentication, Verification & Password Recovery (`PAR-01`, `PAR-16`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-AUTH-01` | Register → login → verify email/phone | Backend + Flutter widget | `/verify/email/send` & `/verify/phone/send` include Bearer (`200`, not `401` `PAR01-GAP-03`); 6-char code confirms; resend supersedes old code |
| `PAR20-AUTH-02` | Uniform login errors & throttling | Backend API | Unknown email and wrong password both return `401` (never `404`); >limit attempts → `429` (`PAR01-GAP-04`) |
| `PAR20-AUTH-03` | Web production password reset | Web E2E (prod build) | Request code → code & new-password inputs **always render** even without `res.data.code` (`PAR16-GAP-01`); reset → login succeeds |
| `PAR20-AUTH-04` | Flutter 2-step password reset | Flutter widget + staging | Real `/password/forgot` & `/password/reset` calls; false "Feature Unavailable" stub removed (`PAR16-GAP-02`) |
| `PAR20-AUTH-05` | Firebase + Firestore reset & revocation | Backend staging (`FIREBASE_API_KEY` set) | **Both** Firebase Auth and Firestore passwords updated; **neither** old nor mismatched credential lockout (`PAR01-GAP-01`); all prior refresh tokens revoked |
| `PAR20-AUTH-06` | Onboarding resume & token refresh | Flutter integration | Login checks `/api/onboarding/status` (`PAR01-GAP-05`); parallel `401`s trigger a single-flight refresh; logout after rotation revokes cleanly (`PAR01-GAP-06`) |

### E.2 Onboarding, Child Linking, Multi-Child Context & Academic Profile (`PAR-03`, `PAR-04`, `PAR-05`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-CHLD-01` | Option A create → wizard advance | Flutter widget + staging | `?next=onboarding_exam` navigates to `/parent/onboarding/exam-select?child_id={newId}` (`PAR17-GAP-03`); writes `exam_selections/{child_id}`, **never** fake `"2027-01-24"` in `exam_preferences` (`PAR04-GAP-03`) |
| `PAR20-CHLD-02` | Option B OTP link | Backend + staging SMTP | Real OTP email delivered (`PAR04-GAP-02`); resend supersedes old code; 5 wrong attempts lock code; already-linked student → `400` |
| `PAR20-CHLD-03` | Edit & delete child | Backend + Flutter widget | `PUT`/`DELETE /api/onboarding/child/{id}` return `200` (no `NameError` `500`); GoRouter edit route works (`PAR04-GAP-06`); delete executes approved cascade (Auth disabled, sessions revoked) (`PAR04-GAP-04`) |
| `PAR20-CHLD-04` | Multi-child context persistence | Web E2E + Flutter widget | Select Child B → navigate Dashboard → Results → Schedule → Reports → Settings → Weekly Report: **every** screen uses Child B (`PAR03-GAP-07`, `PAR17-GAP-01/02`); logout/login as another parent never leaks cached child (`PAR03-GAP-03`) |
| `PAR20-CHLD-05` | Unified Academic Overview & Goals | Backend + Flutter widget | One overview shows real exam, weightages, deadlines & weak topics (`PAR05-GAP-09`); `current_value` reflects real scores/hours (`PAR05-GAP-02`); re-selecting exam does not duplicate pending tests (`PAR05-GAP-06`) |

### E.3 Parent Dashboard & Diagnostic Scheduling (`PAR-02`, `PAR-07`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-DASH-01` | Dashboard with string `weak_topics` & upcoming tasks | Backend unit + widget | Returns `200` (no `500` `PAR02-GAP-01`); upcoming tasks start from today (not `days[:5]` `PAR02-GAP-03`); zero dead `progress` reads (`PAR02-GAP-02`) |
| `PAR20-DIAG-01` | Schedule → Track → Child takes test | Staging E2E | `POST /generate` (+ `/generate-async` polling) → `POST /schedule` persists (`PAR07-GAP-06`) → tracker shows accurate question count (`PAR07-GAP-04`) → child starts/submits at availability time (`PAR07-GAP-03`) |
| `PAR20-DIAG-02` | Edit preferences after generation | Web + Flutter widget | Editing subject weightages does **not** lock an already-available test until exam day (`PAR07-GAP-03`) |
| `PAR20-DIAG-03` | Cancel / delete scheduled test | Backend + widget | Confirm dialog → `DELETE /{test_id}` actually deletes/abandons per policy (`PAR07-GAP-06`, `PAR12-GAP-06`); `GET /diagnostic-test/health` returns health JSON (not shadowed by `/{test_id}`) |

### E.4 Child's Test Results, Performance Analytics & AI Insights (`PAR-06`, `PAR-07`, `PAR-11`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-RES-01` | Open exact report from Dashboard & Tracker | Flutter + Web E2E | Dashboard `View Results` uses `?child_id=` (`PAR00-GAP-01`); Tracker completed test uses `analytics_id` → `/parent/results/detail/{analyticsId}` (`PAR07-GAP-01`) — never `testId` → `404` |
| `PAR20-RES-02` | Real history cards & charts | Web DOM + Flutter widget | History cards read `overview.*` (`PAR06-GAP-01`); `visualization_data` charts render (`PAR06-GAP-06`); paginated/sorted newest-first (`PAR06-GAP-04`); `GET /api/analytics/test/{id}` returns real data (`PAR06-GAP-03`) |
| `PAR20-RES-03` | Zero fabricated stats & honest connectivity | Widget + staging | No `78.5%` peer mock (`PAR18-GAP-03`), no `|| 126` (`PAR09-GAP-06`, `PAR10-GAP-08`); offline banner appears **only** on real network failure (`PAR06-GAP-04`, `PAR09-GAP-05`) |
| `PAR20-AI-01` | AI Insights accuracy & empty state | Backend + widget | Empty `{}` `ai_insights` shows "Generate Insights" and allows `/insights` fetch (`PAR11-GAP-01`); strong topics excluded from priority gaps; `recommendations` rendered (`PAR11-GAP-02`); failed `/insights` shows retry without blanking report |

### E.5 `Weekly Report & Daily Parent Briefings` & Voice (`PAR-08`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-BR-01` | Free vs. Premium vs. student-owned Premium gate | Web + Flutter E2E | Free parent sees real basic weekly metrics + `View Plans` CTA (no blind Premium call / raw `e.toString()` `PAR00-GAP-02`); Parent Premium **or** Student-owned Premium unlocks briefings (`PAR08-GAP-04`, `PAR14-GAP-04`) |
| `PAR20-BR-02` | Real weekly hours/tests & freshness | Backend + staging | Basic weekly report counts real `schedule_progress` + submitted tests (`PAR08-GAP-01`); `Generate Fresh Briefing Now` honors approved force-refresh/cooldown policy (`PAR08-GAP-02`) |
| `PAR20-BR-03` | Dates, child-switch race & AI Weekly in Flutter | Flutter widget + staging | Monday–Sunday (or approved window) & IST `today_ist()` consistent (`PAR08-GAP-06/07`); switching child mid-request never shows Child A's briefing under Child B; Flutter renders AI Weekly (`/api/hermes/parent/weekly`) & `audience=parent` (`PAR08-GAP-05`) |
| `PAR20-BR-04` | Voice Briefing (`Listen`) | Android/iOS device | Generated briefing plays via TTS in `en`/`hi`/`mr` with play/pause/stop states and honest unavailable-language fallback (`PAR08-GAP-07`) |

### E.6 Activity, Study Progress & Personalized Study Schedule (`PAR-09`, `PAR-10`, `PAR-12`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-ACT-01` | Truthful activity & streaks | Backend unit + staging | `last_active` reflects last real learning event (`null` if none, never `utcnow()` `PAR09-GAP-01`); streak decays when inactive (`PAR09-GAP-03`); no dead `0` masking Hermes streak (`PAR09-GAP-02`) |
| `PAR20-PROG-01` | Unified study progress & drill-down | Backend + Flutter widget | Mastery % consistent across cards (`PAR10-GAP-01`); parent drill-down passes `child_id` (`PAR10-GAP-03`); `MASTERED` vs `wall_locked` reconciled (`PAR10-GAP-04`); batched reads (no N+1 ×3 `PAR10-GAP-07`) |
| `PAR20-SCH-01` | Schedule generate → view → day → pause/abandon | Web + Flutter E2E | `404` shows `Generate Schedule` (not "BACKEND UNAVAILABLE" `PAR12-GAP-03`); `MHT_CET` preserved & `initialAnalyticsId` honored (`PAR12-GAP-01`); `GlassProgress` scale correct (`PAR12-GAP-04`); Pause/Abandon wired in Flutter (`PAR12-GAP-06`); cold-open `/schedule/day/...` keeps `isParent=true` (`PAR17-GAP-04`) |

### E.7 Homework & Codes (`PAR-00`, `PAR-18`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-HW-01` | Homework & Codes per approved policy | Backend + Web/Flutter widget | If SuperAdmin-only creation (`GAP-015`): Parent UI shows code lookup + submissions + classroom analytics with **zero** create calls (`PAR00-GAP-03`); if Parent-create approved: linked-parent create succeeds and unlinked-child create returns `403` |

### E.8 Subscription, Razorpay Payments & Payment History (`PAR-14`, `PAR-15`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-PAY-01` | Catalog, pricing & copy parity | Web + Flutter widget | Exact integer-paise discount (`PAR14-GAP-03`); "One-time payment · valid N days" (no "Billed every N days"); accurate feature/turn limits (`PAR14-GAP-02`); yearly savings `₹1,989` (`STU18-GAP-09`); all active admin plans purchasable |
| `PAR20-PAY-02` | Razorpay checkout & server verify | Android device + staging (test mode) | Release build **without** `--dart-define=RAZORPAY_KEY_ID` opens sheet via `OrderResponse.key_id` (`STU18-GAP-02`); tampered signature/amount → `400` & no activation; valid capture → server verify → Premium unlocks immediately on Dashboard & Briefings (`PAR14-GAP-05`) |
| `PAR20-PAY-03` | Ownership-before-failure & renewal/cancel | Backend API | Parent B submitting bad signature on Parent A's `order_id` → `400`, Parent A's order **stays `pending`** (`STU18-GAP-05`); cross-account verify → `403` (not `500`); early renewal stacks days (`STU18-GAP-06`); cancel sets `cancel_at_period_end=true`, keeps access until `end_date`, writes history (`STU18-GAP-04`) |
| `PAR20-PAY-04` | Webhook & interrupted-payment recovery | Backend + Android device | `payment.captured` idempotent; `payment.failed` marks transaction `failed` (`STU18-GAP-07`); swipe-kill app after payment → reopen → `pendingOrderId` restored → row `Check Status` / Reconcile activates Premium without re-paying (`PAR15-GAP-03`) |
| `PAR20-PAY-05` | Payment History ledger & fault isolation | Backend + Web + Flutter widget | Newest-first real records; exact paise (`₹999.00` / `₹849.19`); distinct `completed`/`pending`/`failed`/`refunded` pills; `error_message` & copyable receipt IDs; skeleton before empty state; `/transactions` `500` leaves plans & status usable (`PAR15-GAP-02`/`05`) |

### E.9 Profile, Settings, Notifications, Help & Navigation Shell (`PAR-03`, `PAR-13`, `PAR-16`, `PAR-17`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-SET-01` | Profile, language & serialized toggles | Flutter widget + staging | Language (`en`/`hi`/`mr`) & Teaching Involvement editable (`PAR03-GAP-02`); rapid 3-toggle flips in <1s persist exact final state (`PAR03-GAP-04`); profile edit & password change work if approved (`PAR03-GAP-01/06`) |
| `PAR20-NOT-01` | Honest notifications | Backend + widget | Enabled toggles dispatch real alerts (or labeled unavailable); `push=true` → `422` everywhere; weekly email schedule validates email, has index, and sends via job (`PAR13-GAP-01`) |
| `PAR20-HLP-01` | Help & Support + safe diagnostics | Web + Flutter widget | `/parent/help` & Settings/Web entries open searchable Parent FAQs with working deep links; `Contact Support` opens verified `mailto:` or shows copy-email fallback; clipboard diagnostics contain **no** JWT/OTP/secrets (`PAR16-GAP-03/04`) |
| `PAR20-NAV-01` | Route completeness, guards & return URL | Flutter unit + Web E2E | Every `AppRoutes.parent*` resolves; `/parent/goals` & `/parent/settings` direct-load; unknown URL shows in-shell 404; `/auth/login-parent` redirects authenticated parent; `?redirect=` returns to original deep link and blocks external URLs (`PAR17-GAP-03`–`05`) |

### E.10 Light Lavender UI, Responsiveness, Accessibility & Performance (`GAP-07`)

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `PAR20-UI-01` | Light Lavender theme on 100% of Parent screens | Golden + visual inspection | Background `#F8F5FF`, frosted white glass cards (`blur(16px)`), `#30204F` / `#807394` text, lavender-purple gradient buttons; **zero** `bg-slate-900/950`, `textPrimaryDark`, neon teal/cyan remnants (`PAR00-GAP-05/06`, `PAR03-GAP-05`) |
| `PAR20-UI-02` | Responsive & accessibility | Widget + device | `360×800`, `768×1024`, `1280×800` without horizontal overflow (including history & analytics tables); TalkBack/VoiceOver labels; ≥48dp targets; WCAG AA contrast |
| `PAR20-PERF-01` | Load & scroll performance | Staging + mid-range Android | Dashboard section loads parallel & isolated; Hermes progress batched (no N+1); 60fps scroll on long results/schedule lists |

---

## F. Cross-Role & Data-Isolation Matrix (Must All Pass)

| Caller | Target resource / action | Expected result |
|---|---|---|
| Linked Parent `P1` | Own `/api/parent/children`, `/dashboard/{S1}`, `/reports/weekly/{S1}`, `/goals/{S1}`, `/notifications/settings`, `/payment/*/{P1}`, `/analytics/*` for `S1`, `/schedule/*` for `S1` | `200 OK` (subject to Free `403` on Premium AI briefings) |
| Linked Parent `P1` | Student-only mutations: `POST /api/hermes/chat`, `/quiz/submit`, `/sessions/{id}/end`, `POST /api/notebook`, `/rfc/mastery`, `/cpyqb/questions/{id}/report`, `/assignment/student/id/{id}/submit`, `/diagnostic-test/{S2_test}/start` & `/submit` | `403 Forbidden` — zero state mutated (`PAR07-GAP-02`, `STU16-GAP-07`) |
| Unlinked Parent `P3` | `S1` or `S5`'s `child_id`, `test_id`, `analytics_id`, `goal_id`, `schedule_id`, `/api/syllabus/coverage/{S1}`, `/api/ai-hub/*` | `403` (or `404` where non-disclosure applies) — never `200` or `500 KeyError` |
| Multi-child Parent `P3` | `PUT /api/parent/goals/{S3a}/{goal_of_S3b}` (or another family's `goal_id`) | `403`/`404` — goal not updated (`PAR05-GAP-01`) |
| Multi-child Parent `P3` | AI briefings for `S3a` (Free) vs `S3b` (student-owned Premium) | `S3a` → `403` + Upgrade CTA; `S3b` → `200` |
| Student `S1` | `POST`/`PUT /api/parent/goals/{S1}`, `/api/parent/children*`, `/api/parent/notifications/settings`, `/api/payment/*/P1` | `403 Forbidden` (Students cannot manage Parent goals, links, settings, or Parent billing) |
| Student `S1` | Own `/api/payment/*/{S1}`, `/api/hermes/entitlements`, `/api/analytics/student/{S1}` | `200 OK` |
| SuperAdmin `ADM` | `/api/assignment/teacher/create`, `/api/superadmin/plans*`, `/api/superadmin/payments/report`, `/api/superadmin/pyq-reports*` | `200 OK` |
| SuperAdmin `ADM` | `/api/payment/subscription/{P1}`, `/api/payment/transactions/{P1}`, `/api/auth/login/child` parent routes | `403 Forbidden` |
| Unauthenticated / expired / forged / wrong-secret JWT | Any protected Parent endpoint | `401 Unauthorized` → redirect to `/parent/login?redirect=...` |

---

## G. Backend-Restart & Firestore Persistence Matrix

For each row: perform the write against the isolated staging backend, **restart the FastAPI process**, then read back using a fresh client/session.

| Write operation | Read-back verification after restart |
|---|---|
| Register parent + verify email/phone | `GET /api/auth/me` returns verified flags; login works |
| Create child (wizard & modal) / Link existing child via OTP | `GET /api/parent/children` lists child with `parent_id` set; `exam_selections/{child_id}` intact |
| Edit child profile / Unlink / Delete child | Edited fields persist; unlinked/deleted child returns `403`/`404` and revoked sessions stay revoked |
| Update onboarding preferences & notification toggles | `GET /api/onboarding/preferences` & `GET /api/parent/notifications/settings` return identical values |
| Create & update Academic Goal | Goal persists under correct `child_id` with accurate `current_value`; no duplicate IDs |
| Select exam & generate/schedule diagnostic test | Exam selection & scheduled test appear in `/api/diagnostic-test/student/{cid}` after restart |
| Child submits diagnostic → analytics generated | `GET /api/analytics/student/{cid}` & `/{analyticsId}` return full report on a fresh device |
| Generate / force-refresh Daily Briefing & AI Weekly | `GET /api/hermes/summary/{cid}?audience=parent` & `/api/hermes/parent/weekly` return persisted briefing |
| Generate / regenerate / pause / update schedule progress | Active schedule, day status, and history intact; past-exam schedules readable |
| Create homework assignment (SuperAdmin) → child submits | Assignment, join code, submission, and classroom analytics intact |
| Razorpay order → verify / webhook / reconcile → cancel renewal | `transactions/{id}` `completed` (or `failed`), `subscriptions/{uid}` active/cancel-at-period-end, `subscriptions/{uid}/history` & `webhook_events` intact; replayed verify/reconcile idempotent |

---

## H. Real Browser & Android Device Verification Protocol

> **When browser/device automation is unavailable in the agent environment**, mark the flow **`TESTED — BROWSER VERIFICATION PENDING`** (or **`NOT VERIFIED`** for iOS on Linux) and hand the tester these exact steps.

### H.1 Parent Web (Chrome) Journey — ~15 minutes
1. Start staging FastAPI (`TESTING_MODE=false`, isolated test Firestore, `FIREBASE_API_KEY` set, test SMTP) and `npm run build && npm run preview` (or staging URL). Open Chrome DevTools → **Network** + **Console** → enable **Preserve log**.
2. Visit `/parent/dashboard` → confirm redirect to `/login`. Open **Forgot password?** → send code to `P1` → **confirm code & new-password inputs appear in production mode** → reset → log in as `P1`.
3. Click every portal tab (`Progress Overview`, `Weekly Report & Daily Parent Briefings`, `Diagnostic Tests`, `Academic Goals`, `Homework & Codes`, `Subscription & Plans`, `Profile & Settings`) → **verify URL changes on each click** → refresh on `Academic Goals` → confirm `goals` stays active → use Browser Back.
4. Click sidebar **Study Schedule** → **verify it opens `S1`'s schedule (not "No Child Linked")**; open `/parent/goals` and `/parent/settings` directly in a new tab; open `/parent/typo` → confirm in-shell 404.
5. Log in as `P3` (2 children) → select `S3b` → open Dashboard, Results, Schedule, Reports → **verify `S3b` stays selected** and Premium briefings unlock via `S3b`'s student plan; switch to `S3a` → verify Upgrade CTA.
6. As `P2` (Premium) → open `Weekly Report & Daily Parent Briefings` → `Generate Fresh Briefing Now` → verify real child activity, dates, and AI Weekly → open `Subscription & Plans` → verify status, expiry, discounted pricing, and Payment History (refresh mid-pending order → Reconcile still available).
7. Resize to `360×800` and `768×1024` → open mobile drawer (Escape closes) → verify zero horizontal overflow and no dark `slate-900` cards → check Console has **0 uncaught errors**.

### H.2 Android Device (Physical mid-range phone, Razorpay Test Mode) — ~15 minutes
1. Install release APK built with `--dart-define=EKLAVYA_BASE_URL=https://<staging>` (**no** `RAZORPAY_KEY_ID` dart-define).
2. Log in as `P1` (Free) → Dashboard shows real metrics → tap `Generate Today's Summary` → verify Premium Upgrade card → `View Plans` → `/parent/subscription`.
3. Tap `Upgrade via Razorpay` on Premium Monthly → **verify Razorpay sheet opens** (proves `key_id` fix) → pay with Razorpay **test UPI/card** → verify Premium activates immediately and Dashboard/Briefings unlock without app restart.
4. Repeat with a second order, **swipe-kill the app** right after Razorpay success before verification completes → reopen → Subscription → Payment History → tap `Check Status` on the `pending` row → verify Premium activates without a second charge.
5. Open `Weekly Report & Daily Parent Briefings` → verify AI Weekly → tap **Listen** → verify Voice Briefing plays/pauses/stops.
6. Open `Schedule Test` → schedule diagnostic → verify Tracker → switch child / rotate device / background app → verify state survives; test Pause/Resume on Study Schedule.
7. Open Settings → flip 3 notification toggles rapidly → verify final state after refresh; open **Help & Support** → search FAQ → tap `Copy Diagnostics` → verify no tokens in clipboard → log out → verify `/parent/login`.
8. Enable TalkBack → navigate bottom tabs & forms → verify labels and ≥48 dp touch targets.

### H.3 Evidence Record Template (Attach to PR / Release Report)
```text
Feature / Gap ID:
Build / Commit SHA:
Environment: [Staging API URL] | [Test Firebase project ID] | Python 3.12/3.14 | HERMES_MOCK=false | Razorpay TEST | SMTP [provider]
Device / Browser & OS:
Test account role / fixture ID (no passwords/tokens/OTPs):
Steps executed:
Automated tests run + pass/fail counts:
Actual result (screenshots / HAR / log excerpts attached):
Status: COMPLETE AND VERIFIED | TESTED — BROWSER VERIFICATION PENDING | NOT VERIFIED
Remaining issues:
```

---

## I. Implementation Steps (Building the Parent QA Suite)

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend security & contract regressions (Waves 0–5):** Add Python 3.12 Docker import smoke, `TESTING_MODE=false` HS256 Bearer module, Firebase+Firestore reset & revocation, cross-family goal/diagnostic BOLA, `syllabus_coverage` Parent JWT, Option B OTP delivery, child PUT/DELETE, string `weak_topics`, Parent `/transactions` + cross-parent `403`, ownership-before-failure, renewal stacking, `payment.failed` webhook, reconcile-failed-order | Every Wave 0–5 fix protected by an automated test (`PAR20-GAP-02`) | `PAR-19` Wave 0 |
| 2 | **Real Web component & E2E tests (`PAR20-GAP-01`):** Introduce Vitest + React Testing Library (or Playwright) with owner approval to test `ParentPortal` tab↔URL, `useResolvedParentChild`, prod reset form, and `SubscriptionPlansPanel` history states — replace reliance on `readFileSync` assertions | Real DOM/router regression coverage for Web Parent flows | `PAR-19` Waves 1–5 |
| 3 | **Flutter unit/widget updates (`PAR20-GAP-03`):** Replace stub assertions in `parent_pages_test.dart:347-358` & `payment_test.dart:175-184`; add `ParentShellPage`, `ParentChildContext`, route-table completeness, dual `422` parser, Payment History/Reconcile, AI Weekly, Voice TTS, and Light Lavender golden tests | `flutter analyze` & `flutter test --coverage` green | `PAR-19` Waves 1–5 |
| 4 | **Live staging E2E harness (`tests/staging/`):** Opt-in suite (skipped unless `EKLAVYA_STAGING_BASE_URL` is set) executing real login → child link → diagnostic → results → briefing → Razorpay verify/reconcile → RBAC matrix (§E–§G) | Live HS256 → FastAPI → Firestore verification (`STU24-GAP-02`) | Isolated staging env (§D) |
| 5 | **Manual browser & Android execution:** Execute §H.1 and §H.2 scripts; record evidence template (§H.3); mark iOS items `NOT VERIFIED` until run on macOS/iPhone (`PAR20-GAP-04`) | Honest verification statuses with real artifacts | Steps 1–4 |

---

## J. Master Release Sign-Off Checklist & Report Format

### J.1 Release Sign-Off Checklist
- [ ] **Startup & Auth:** FastAPI boots on `python:3.12-slim` and 3.14; Firebase + Firestore password reset works and revokes old sessions; `/verify/*` sends carry Bearer; rate limits & uniform `401`s active.
- [ ] **Data isolation:** Zero cross-family goal, diagnostic, analytics, schedule, briefing, or transaction leaks; Students blocked from Parent mutations; Parents blocked from Student mutations; SuperAdmin blocked from payer routes.
- [ ] **Data integrity:** Zero fabricated `last_active`, `78.5%` percentile, `|| 126` stats, or `"2027-01-24"` exam dates; Option B OTP delivered; child edit/delete safe; 100% persistence across backend restart.
- [ ] **Core journeys:** Register/Login → Onboard → Create/Link Child → Dashboard → Schedule Diagnostic → Child Submits → Child's Test Results → AI Insights → `Weekly Report & Daily Parent Briefings` → Study Schedule all pass on Web & Flutter.
- [ ] **Payments:** Razorpay **test-mode** order → checkout (via `key_id`) → server verify → Premium entitlements (Parent & student-owned) → restart-safe Reconcile → Payment History → renewal stacking → cancel renewal all pass; Play Billing policy (`GAP-06`) resolved before store submission.
- [ ] **UI/UX:** Light Lavender Luxury theme on 100% of Parent screens; responsive at 360 / 768 / 1280 widths; accessibility verified.
- [ ] **Tests:** Backend `pytest` (incl. explicit JWT suites & staging E2E) + Web build/DOM tests + `flutter analyze` + `flutter test` all green; real browser & Android evidence recorded (or unverified items explicitly listed).

### J.2 QA Summary Report Template
| Metric | Count / Value |
|---|---|
| Total Parent acceptance checks (§E + §F + §G) | *(fill from run)* |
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

1. **`PAR20-GAP-01` (P1 — Web Parent tests are `readFileSync` source-string assertions, not DOM, router, or browser tests):**
   - **Evidence:** `Frontend_Website/test/phase3-parent-portal.test.mjs:12-26` reads `ParentPortal.tsx` as UTF-8 text and asserts `src.includes(...)`; `Frontend_Website/package.json:10, 21-32` uses `node --test` with **no** Vitest, React Testing Library, Playwright, or Cypress.
   - **Impact:** `npm test` passes even when tab clicks don't update the URL (`PAR17-GAP-01`), schedule links show false "No Child Linked" (`PAR17-GAP-02`), production reset inputs are hidden (`PAR16-GAP-01`), or history cards read wrong keys (`PAR06-GAP-01`).
   - **Required fix:** Add real component/router tests (Step 2) and execute §H.1 in Chrome before any `COMPLETE AND VERIFIED` claim.

2. **`PAR20-GAP-02` (P1 — Backend default pytest forces header auth + in-memory store, disables rate limits, ignores JWT suites, and misses key Parent security regressions):**
   - **Evidence:** `Backend/tests/conftest.py:18-30` forces `TESTING_MODE="true"`, `DEMO_SEEDING="true"`, and in-memory Firestore; `:72-74` sets rate limits to `1_000_000`; `:40-65` ignores 24 files including `test_marks_and_sathee_endpoints.py` and `test_hermes*.py`. Existing Parent suites (`test_phase3_parent_portal.py`, `test_parent_briefings.py`, `test_subscriptions_all_roles.py`, `test_phase7_payments.py`) have zero coverage for `PAR15-GAP-01` (Docker import), `PAR01-GAP-01` (Firebase reset lockout), `PAR05-GAP-01` (goal BOLA), `PAR07-GAP-02` (diagnostic Parent BOLA), `PAR04-GAP-02` (undelivered link OTP), or Parent `/transactions`.
   - **Required fix:** Implement Step 1 (including a `TESTING_MODE=false` HS256 module and Python 3.12 container smoke check).

3. **`PAR20-GAP-03` (P1 — Flutter Parent tests use fake sessions/repos, assert pre-fix bugs, and omit live E2E & Light Lavender goldens):**
   - **Evidence:** All 7 `Android_App/integration_test/*.dart` files and `test/features/parent/scheduling_flow_test.dart:19-37` (`FlowSessionManager`, `'flow_parent_token'`) use fakes. `parent_pages_test.dart:347-358` asserts `"Password Reset Not Available"` (`PAR16-GAP-02`); `payment_test.dart:175-184` asserts the `"demo"` failure suffix (`PAR14-GAP-01`) and lacks history tests; `route_test.dart` checks constants only.
   - **Required fix:** Implement Step 3 alongside `PAR-19` Waves 1–5 and add the Step 4 staging harness.

4. **`PAR20-GAP-04` (P2 — Platform & external-provider verification asymmetry):**
   - **Evidence:** The development host is Linux; iOS builds (`GAP-05` camera plist, HEIC, Razorpay iOS sheet, TTS) cannot run without macOS + Xcode + an Apple device/simulator. Live Gemini quality, real SMTP/SMS delivery, and Razorpay native UPI/card sheets require real staging credentials and a physical device.
   - **Required fix:** Mark iOS and unexecuted live-provider journeys `NOT VERIFIED` with §H manual steps until executed on real hardware — never infer from Android or mock passes.

### Recommendations (Not Confirmed Bugs)

- Split CI into **PR checks** (Tier 0 Docker import + Tier 1 backend pytest incl. explicit JWT suites + Web `tsc`/build + `flutter analyze` + `flutter test`) and **nightly/release checks** (Tier 2 isolated staging E2E + Razorpay test mode + live Gemini/SMTP smoke + golden screenshots).
- Add an OpenAPI ↔ Dart path/role diff check (`18_PARENT_API_MAPPING.md` §J) to CI so phantom or renamed endpoints fail the build automatically.
- Keep a persistent `QA_EVIDENCE/` artifact bundle per release candidate (outside source control if it contains screenshots) so every `COMPLETE AND VERIFIED` claim is auditable.
