# Student Module — Testing & Acceptance Criteria (Evidence-Based QA & Release Sign-Off)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Testing & Acceptance Criteria (Unit, Widget, API Contract, RBAC, Persistence, Razorpay Test-Mode, Real Browser & Android Device Verification) |
| **Persona** | Student (primary); Parent & SuperAdmin included where they intersect Student data ownership and entitlements |
| **Module ID** | `STU-24` |
| **Priority** | **P0** (final Student quality gate; prevents marking mocked or source-inspected flows as verified) |
| **Dependencies** | `STU-00`–`STU-23` (especially `23_STUDENT_IMPLEMENTATION_PLAN.md` Waves 0–6); Phase 6 `06_QA_AND_RELEASE/*` (cross-persona QA) |
| **Current implementation status** | **Existing suites verified in source:** Backend `pytest` suite (in-memory repo, `TESTING_MODE=true`, `collect_ignore` excludes `test_marks_and_sathee_endpoints.py` & `test_hermes*.py`) + 68 Flutter unit/widget test files + 7 Flutter `integration_test/` files (**all 7 use fake `SessionManager`/repositories — none hit a real backend or Firestore**) · **Missing:** Real staging HS256-JWT → FastAPI → isolated Firestore E2E, Razorpay native test checkout on device, iOS camera OCR run, and post-fix regression suites for Waves 0–5 |
| **Source files analysed** | `Backend/pytest.ini`, `Backend/tests/conftest.py`, `Backend/tests/{test_phase0_security_data_integrity,test_phase6_exam_prep,test_phase7_payments,test_subscriptions_all_roles,test_schedule_verification,test_marks_and_sathee_endpoints,test_token_service}.py`, `Android_App/pubspec.yaml`, `Android_App/test/**` (68 files), `Android_App/integration_test/*.dart` (7 files), `Android_App/test/helpers/fake_secure_storage.dart` |

---

## B. Module Purpose & Evidence Rules

- **Why it exists:** Define **exact, measurable pass/fail acceptance criteria** for every Student feature and workflow so QA can prove the portal works with real data, real auth, and real persistence — not just passing mocks.
- **Mandatory evidence statuses (never inflate):**

| Status | Required evidence |
|---|---|
| **NOT STARTED / IN PROGRESS** | Work not finished or actively being implemented |
| **BLOCKED** | Cannot proceed due to an unresolved dependency or owner decision (state exact blocker) |
| **IMPLEMENTED — TESTING PENDING** | Code written; automated suites not yet run or failing |
| **TESTED — BROWSER VERIFICATION PENDING** | Unit/widget/API/staging integration tests pass, but real browser/Android-device journey not yet executed |
| **COMPLETE AND VERIFIED** | All applicable automated tests pass **AND** the real end-to-end user journey has been executed in an actual browser or Android/iOS device against the isolated staging backend with recorded evidence (date, build/commit, account role, screenshots/logs) |

- **Strict rules:**
  1. **Mocks, fakes, `TestClient`, widget tests, and source inspection are NOT real browser/device verification.** The existing `Android_App/integration_test/*.dart` files use fake sessions/repos — label them *widget-level integration tests*, never *live E2E*.
  2. **Never test destructively against production user data.** Use the isolated test Firebase project and Razorpay **test** keys only.
  3. **Never fabricate test results or screenshots.** If a flow cannot be executed in the current environment (e.g., iOS build on a Linux host), mark it **`NOT VERIFIED`** and provide exact manual steps (§H).
  4. **A `200 OK` from an AI endpoint does not prove answer correctness.** Verify Socratic behavior, exam-scope adherence, on-topic quiz sampling, and honest failure states.

---

## C. Existing Test Suite Audit (Verified in Source)

### C.1 Backend (`Backend/pytest.ini`, `Backend/tests/conftest.py`)
- **Configuration:** `pythonpath = .`, `testpaths = tests`. Must be invoked from `Backend/` (or with `Backend/pytest.ini`).
- **Isolation behavior (`conftest.py:18-30`):**
  - Forces `TESTING_MODE = "true"` (header auth `X-User-Id` / `X-User-Role`), `DEMO_SEEDING = "true"`, nonexistent `FIREBASE_CREDENTIALS_PATH` (forces `InMemoryFirestoreClient`), `IN_MEMORY_PERSIST = "false"`.
  - Neutralizes global rate limits (`lines 70-74`).
  - Installs a freshly seeded `InMemoryRepository` before every test (`fresh_repository`, lines 110-119).
- **`collect_ignore` (`lines 40-65`) excludes 24 files**, including `test_marks_and_sathee_endpoints.py` (the main JWT/RBAC/PYQ/CTG/notebook suite!), `test_hermes.py`, `test_hermes_features.py`, and `comprehensive_endpoint_test.py`.
- **Active relevant suites:**
  - `test_phase0_security_data_integrity.py` — crafted-JWT rejection, ownership, security regressions.
  - `test_phase3_parent_portal.py`, `test_phase4_superadmin.py`, `test_superadmin_security.py` — parent/admin boundaries & PYQ report moderation.
  - `test_phase6_exam_prep.py` — PYQ report resolution & exam-prep endpoints.
  - `test_phase7_payments.py`, `test_subscriptions_all_roles.py` — payment signature, student self-purchase, role isolation.
  - `test_schedule_verification.py` — active schedule RBAC, route shadowing, hours/date validation, today-tasks parsing.
  - `test_token_service.py` — HS256 signing, expiry, malformed/wrong-secret rejection, timezone independence.
- **Testing gaps (`STU24-GAP-01`):**
  - In-memory + header auth does **not** exercise real Firestore indexes, real HS256 login → Bearer flow (`TESTING_MODE=false`), or real Gemini/Razorpay calls.
  - `test_marks_and_sathee_endpoints.py` is ignored by default `pytest` discovery — must be run explicitly (or re-enabled after verifying fixtures).
  - No tests yet for the Wave 0 fixes (answer-key stripping, two-student notebook bucket isolation, restart error dedupe, partial-progress `DayStatus.PARTIAL`, cross-student `analytics_id`, SHA1 quiz topic matching).

### C.2 Flutter (`Android_App/test/`, `Android_App/integration_test/`)
- **Unit & widget tests (68 files):**
  - **Core:** `core/network/auth_interceptor_test.dart`, `core/api_error_mapper_test.dart`, `core/session_storage_test.dart`, `core/route_test.dart`, `core/accessibility_semantics_test.dart`, `core/design_system/*` (tokens, theme, golden, components).
  - **Auth & session:** `features/auth/*` (7 files: login page/controller, remote data source, session repository/expiration, DTOs).
  - **Child / Tests / CBT:** `features/child/*` (12 files: dashboard, shell, test-taking flow/pages, session controller, diagnostic test DTOs/remote/repo/local store, profile pages/DTOs/validators/repo).
  - **Analytics & Schedule:** `features/analytics/*` (7 files), `features/schedule/*` (7 files).
  - **Learning & AI:** `features/pyq/pyq_test.dart`, `features/custom_test/custom_test_test.dart`, `features/ai_hub/ai_hub_test.dart`, `features/mentor/mentor_test.dart`, `features/revision/revision_test.dart`, `features/tools/tools_test.dart`, `features/payment/payment_test.dart`.
  - **Parent:** `features/parent/*` (10 files), `features/onboarding/*` (2 files).
- **Integration tests (`Android_App/integration_test/`, 7 files):**
  - `app_flow_test.dart`, `child_home_flow_test.dart`, `test_taking_flow_test.dart`, `analytics_flow_test.dart`, `schedule_flow_test.dart`, `scheduling_flow_test.dart`, `child_profile_flow_test.dart`.
  - **Confirmed (`STU24-GAP-02`):** Every file injects a **fake `SessionManager`** (e.g., `IntegrationChildSessionManager`, `FakeIntegSessionManager`) with hardcoded tokens (`child_integration_jwt`) and **fake repositories** (e.g., `FakeIntegrationScheduleRepo`). They run on a device/emulator or Chrome **without contacting FastAPI or Firestore**.
- **Testing gaps (`STU24-GAP-03`):**
  - No real-network E2E suite against staging.
  - Existing widget tests assert current (sometimes buggy) behavior — e.g., `route_test.dart` only checks path constants; `tools_test.dart` / `mentor_test.dart` / `payment_test.dart` must be updated when Waves 0–5 fix OMR, quiz retake, cap sync, and `key_id`.
  - No golden/responsive coverage yet for the **Light Lavender Luxury** theme (`GAP-07`).

---

## D. Test Environments, Fixtures & Commands

### D.1 Test Accounts & Data Fixtures (Isolated Staging Only)
| Fixture | Role | Plan | Exam | Purpose |
|---|---|---|---|---|
| `S1` | Student | Free | JEE Main | Free caps (`5` Hermes turns/day), `403` Premium gates, empty-state onboarding |
| `S2` | Student | Premium Monthly (own) | JEE Advanced | Paid entitlements (`50` turns/day, Rank Predictor, Similar Qs, Score Prediction) |
| `S3` | Student | Premium via Parent `P2` | NEET-UG | Inherited entitlement (`source: "parent"`), Biology scope, exam/language context |
| `S4` | Student | Free (new, zero history) | MHT-CET | Zero-seed verification (`STU14-GAP-02`), MHT-CET rank/cutoffs, no fake streaks/errors |
| `P1` | Parent of `S1`, `S2` | Free | — | Linked-parent read access; `403` on Student-only mutations; multi-child gating |
| `P2` | Parent of `S3` | Premium Yearly (own) | — | Parent-payer propagation, Razorpay parent checkout, schedule generation |
| `P3` | Parent of `S4` + `S5` | Free | — | Unlinked-parent `403` checks against `S1` |
| `ADM` | SuperAdmin | N/A | — | Cutoff/report moderation; `403` on `/api/payment/*` user endpoints & Student chat |

### D.2 Exact Test Commands

```bash
# ── Tier 1A: Backend unit & API contract tests (in-memory, fast) ──
cd Backend
pytest -q
# Explicitly run the JWT/RBAC/PYQ/CTG/notebook suite excluded by collect_ignore:
pytest -q tests/test_marks_and_sathee_endpoints.py tests/test_phase0_security_data_integrity.py \
  tests/test_phase6_exam_prep.py tests/test_phase7_payments.py tests/test_subscriptions_all_roles.py \
  tests/test_schedule_verification.py tests/test_token_service.py

# ── Tier 1B: Flutter static analysis, unit & widget tests ──
cd Android_App
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after DTO changes
flutter analyze
flutter test --coverage

# ── Tier 1C: Widget-level integration flows (fake repos — NOT live E2E) ──
flutter test integration_test/

# ── Tier 2: Isolated staging E2E (real FastAPI + isolated Firestore + Razorpay test mode) ──
# Start backend against the TEST Firebase project with TESTING_MODE=false, HERMES_MOCK=false,
# rzp_test_* keys, and strong JWT_SECRET. Then run the staging API/E2E harness (§I Step 4):
# EKLAVYA_STAGING_BASE_URL=http://127.0.0.1:8000 pytest -q tests/staging/

# ── Release build verification ──
cd Android_App
flutter build apk --release --dart-define=EKLAVYA_BASE_URL=https://<staging-api-host>
```

---

## E. Feature-by-Feature Acceptance Criteria (`STU-01`–`STU-20`)

> **How to use:** A feature passes only when every applicable row below is **Pass** in Tier 1/2 **and** the corresponding §H real-device/browser journey is executed.

### E.1 Authentication & Session (`STU-01`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| AUTH-01 | Valid Student `username` + `password` login | Positive | `POST /api/auth/login/child` → `200`; lands on `/child/dashboard`; 5 bottom tabs visible |
| AUTH-02 | Wrong password / nonexistent username / empty fields | Negative | Inline/client validation or `401`; no token stored; generic error (no user enumeration) |
| AUTH-03 | Cold restart with valid stored session | Persistence | Session restores from secure storage without login flash; dashboard loads with Student JWT |
| AUTH-04 | Expired access token + valid refresh token | Refresh | Single-flight `POST /api/auth/token/refresh/child`; queued requests retried once and succeed |
| AUTH-05 | Revoked / logged-out refresh token | Auth failure | Session cleared for `Role.child` only (parent tab session untouched); redirected to `/auth/login-child` |
| AUTH-06 | Student logout from Dashboard | Positive | `POST /api/auth/logout/child`; local credentials wiped; lands on `/auth/login-child` (not Parent `/welcome`, `STU21-GAP-06`) |
| AUTH-07 | Parent session navigates to `/child/*`; Student session navigates to `/parent/*` | RBAC | Redirected to respective login page; **zero** cross-role API calls fired |
| AUTH-08 | `TESTING_MODE=false` Bearer verification on `/api/v1/*` | Security | App HS256 JWT never rejected due to dual-auth if v1 used (`GAP-01`); initial release avoids `/api/v1/*` |

### E.2 Dashboard, Profile & Academic Scope (`STU-00`, `STU-02`–`STU-05`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| DASH-01 | Fresh Free student (`S1`) vs. brand-new student (`S4`) | Empty / Seed | Real name/exam shown; `S4` has **0** notebooks, **0** fake errors, **0** fake heatmap days, **0** starting weekly pts (`STU14-GAP-02`) |
| DASH-02 | One dashboard slice returns `500` (e.g., `/api/hermes/today`) | Fault isolation | Other 6 slices render; failed card shows inline Retry; no full-page blank screen |
| DASH-03 | NEET student (`S3`) opens Dashboard & Daily Dose | Context | `exam_scope` = `NEET`; Daily Dose requests `examId` for NEET (not hardcoded `jee_main`); Biology targets shown |
| DASH-04 | Student with `exam_date = null` vs. `exam_date = tomorrow` | Boundary | `null` shows *"Set your exam date"* — **never** *"Exam Tomorrow!"*; tomorrow shows `1` day / accurate copy |
| DASH-05 | Student views Profile & Settings (`/child/profile`, `/child/settings`) | Navigation | Student sees own read-only academic profile & editable preferences; **cannot** access Parent child-create/delete |
| DASH-06 | Parent updates child profile via `PUT /api/onboarding/child/{id}` | Backend fix | Returns `200` (not `500`); persists editable fields; unauthorized parent gets `403` |

### E.3 Diagnostic Tests & CBT Runner (`STU-09`, `STU-10`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| CBT-01 | Inspect `GET /api/diagnostic-test/{test_id}` network response | **Security (P0)** | Response JSON contains **no** `correct_answer`, `correctOption`, `numericalAnswer`, or `solutionHtml` |
| CBT-02 | Start scheduled test within window; attempt to start >24h after `generationDate` when `scheduledDate` is in future | Scheduling | Availability follows `scheduledDate`, not `generationDate + 1d` (`STU-10`) |
| CBT-03 | Answer MCQ + NAT, background app for 2 min / force-kill & reopen | Timer & Draft | Countdown reflects **wall-clock deadline** (did not pause); saved draft answers restored from local store |
| CBT-04 | Submit test twice (double-tap / retry after timeout) | Idempotency | Exactly one submission graded; no duplicate score or XP |
| CBT-05 | Submit while offline → reconnect | Offline queue | Answers queued locally with idempotency key; auto/manually retried on reconnect; honest pending banner |
| CBT-06 | Other student (`S2`) calls `/start`, `/submit`, `/results`, or `/status` for `S1`'s `test_id` | RBAC | `403 Forbidden`; zero state mutation |

### E.4 My Test Results & Analytics (`STU-11`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| RES-01 | Open completed test from Dashboard on a **fresh device** (`/child/results/:testId`) | **Regression (P1)** | Resolves `testId → analyticsId` and renders `ChildResultsPage` — **never** *"No submission in progress"* (`STU21-GAP-02`) |
| RES-02 | Open `/child/results` with ≥3 completed tests | History | `My Test Results & Analytics` lists all reports newest-first; tapping opens `/child/results/detail/:analyticsId` |
| RES-03 | Analytics pending vs. ready | Polling | Polls with bounded timeout; renders overview, subject breakdown, weak topics & AI insights once ready; honest error on failure |
| RES-04 | Empty history / `offset >= limit` | Pagination | Empty state shown cleanly; no crash on `[]`; `Load More` stops at end of list |

### E.5 PYQ & NCERT Bank, Practice, CTG & Homework (`STU-06`–`STU-08`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| PYQ-01 | Filter by exam/chapter/year/difficulty + `Load More` (>50 questions) | Filters & Pagination | Chips come from `/api/cpyqb/filter-metadata`; all pages reachable; LaTeX renders correctly |
| PYQ-02 | Submit wrong MCQ/NAT practice answer with `mistakeTag` | Positive / Error log | Server grades (`isCorrect=false`, marks `0`/negative); entry appears in Error Notebook with selected tag |
| PYQ-03 | Bookmark PYQ → choose notebook (not silent first notebook) → reopen after backend restart | Persistence | Question + personal note appear in chosen notebook after restart |
| PYQ-04 | Free student taps `Generate Similar Questions`; Premium student (`S2`) taps same | Entitlement | Free → `403` → Upgrade card → `/child/subscription`; Premium → `200` with AI-generated isomorphic questions (or honest `503`) |
| PYQ-05 | Report broken question (`typo` + note); repeat submit; invalid reason / >1000-char note | Moderation (`STU-20`) | First `200` stored; repeat shows *"Already reported"*; invalid reason/note → `422`; visible in `My Reported Questions` |
| PYQ-06 | Open `NCERT` tab on NEET student | NCERT | Modules load from `/api/neet/ncert/subject/{id}/modules`; honest empty state for non-NEET/unsupported subjects |
| CTG-01 | Build CTG Step 1 → Step 2 → Generate → answer with measured per-question time → Submit → Report Card | E2E | Real elapsed seconds (no hardcoded `60`s); server-graded score; weak topics & CTAs work; wrong answers logged to Error Notebook |
| CTG-02 | Open `/child/tests/custom/runner?testId=` on second device | Cross-device recovery | Restores from backend (if Step 3.5 implemented) or shows explicit honest recovery message — never crashes |
| HW-01 | Join homework with valid 6-char code → submit; invalid code | Homework | Valid code loads assignment & grades server-side; invalid code shows clear `404` message |
| MAT-01 | Open study material from schedule day → mark complete → submit practice set | Study Materials | `/api/study-materials/*` persists view/completion and returns graded solutions |

### E.6 Hermes AI Mentor, AI Hub & Snap & Solve (`STU-12`, `STU-13`, `STU-16`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| AI-01 | SSE `step_by_step` & `socratic_hint` stream | Positive | `analyzing → reasoning → solution` tokens render with LaTeX; `[DONE]` → `Completed` |
| AI-02 | Mid-stream `stage: "error"` event + `[DONE]`; `503` preflight; tap `Stop` | Error / Cancel | Shows real `error` message + Retry (never blank `done`); `503` preflight banner; Stop shows `Stopped` |
| AI-03 | NEET student (`S3`) streams doubt in Hindi | Context | Request sends `exam: "neet"`, `language: "hi"` (not hardcoded `jee_main`/`en`) |
| OCR-01 | Snap clear printed/handwritten equation on Android & iOS (`HERMES_MOCK=false`) | Camera E2E | iOS does **not** crash (`Info.plist` keys); `200` returns LaTeX (`$...$`), subject pill & confidence `≥45%` |
| OCR-02 | OCR Question A → pick Question B → B OCR fails → inspect Explain button | **Regression (P1)** | Question A text cleared on pick; Explain disabled or uses only B's manually edited text (`STU13-GAP-01`) |
| OCR-03 | Blurry/blank photo, `20×20` image, iOS HEIC gallery photo, `HERMES_MOCK=true` | Negative / Format | Blurry → `422` + Retake + **manual edit fallback**; tiny rejected client-side; HEIC converted to JPEG; mock mode shows *"Vision OCR unavailable"* (never blames photo) |
| OCR-04 | Camera permission denied once vs. permanently denied | Permission | First: inline banner + Gallery fallback; permanent: `Open Settings` dialog |
| HERM-01 | Free student (`S1`) sends 5 chat turns; 6th turn; refresh; Premium (`S2`) checks cap | **Cap (P1)** | Pill shows `X of 5 turns left` from `/api/hermes/today`; 6th → `429` + Upgrade CTA; refresh preserves count; Premium shows `50` (`STU16-GAP-02`) |
| HERM-02 | Language dropdown & Socratic behavior | Language / Safety | Only `en/hi/mr/hinglish` selectable; numerical problem gets hint/formula, **never** final answer; out-of-syllabus topic redirected |
| HERM-03 | Select micro-topic `Entropy` → chat → start quiz | Grounding & Quiz validity | Prompt includes selected micro-topic; **all 5 quiz questions belong to that topic/chapter/subject** (`STU16-GAP-03`) |
| HERM-04 | Pass Quiz 1 (`≥70%`) → tap **`Take Another Quiz`** → pass Quiz 2 | **Mastery E2E (P1)** | Achieves `MASTERED` without leaving screen; drawer pill turns green; progress % updates (`STU16-GAP-01`) |
| HERM-05 | Fail 3 quizzes on Topic A → try starting quiz on Topic B → jump to A → pass A | Concept Wall | `issue_quiz` on B returns `409` immediately + Jump CTA; passing A clears wall (`concept_wall_cleared`) |
| HERM-06 | Quiz with LaTeX + NAT question; submit same `attempt_id` twice concurrently | Rendering / Idempotency | LaTeX rendered (not stripped); NAT numeric input accepted; concurrent submit grades & awards XP **once** |
| HERM-07 | Chat → refresh browser / re-login on second device → open session history → `New Chat` | Session persistence | Past messages reload from `hermes_messages`; `New Chat` ends old session & rolls up `hermes_memory` (`STU16-GAP-06`) |

### E.7 Smart & Error Notebooks, Flashcards & Study Plan (`STU-14`, `STU-15`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| NB-01 | Student A bookmarks question + private note into a notebook; Student B lists & opens all notebooks | **Security (P0)** | Student B **never** sees Student A's bookmarks or notes (including former seed IDs) (`STU14-GAP-01`) |
| NB-02 | Create notebook (opaque color dot), Pin, Rename, Archive/Restore, Delete | CRUD & UI | Colors render opaque (`alpha=255`); create errors shown inline; double-tap doesn't pop early; all mutations persist |
| NB-03 | Open saved notebook → view MCQ options → edit note → unbookmark | Question view | Options visible; note edit & unbookmark persist (`STU14-GAP-08`) |
| ERR-01 | Get Q wrong → restart backend → get Q wrong again | **Persistence (P1)** | Exactly **one** `error_notebook` doc for `(student, Q)`; `attemptCount` increments `1 → 2` (`STU14-GAP-03`) |
| ERR-02 | Tap `Mark Mastered` twice / replay resolve API | **Idempotency (P1)** | First call `+10` pts; second call `+0` pts (`STU14-GAP-04`) |
| ERR-03 | 25 unresolved errors across subjects → filter `Mastered`/`All`/subject/type → `Load More` → server-graded re-attempt | Pagination & Filters | All 25 reachable; MCQ options rendered (not "key or value" free text); re-attempt calls practice API (`STU14-GAP-09`) |
| RFC-01 | Mark flashcard `mastered` → refresh; mark while offline | Flashcards | Pill hydrates from `userMasteryLevel` on reload; offline failure rolls back optimistic pill (`STU14-GAP-10`, `STU08-GAP-02`) |
| SCH-01 | Parent generates 14-day plan → Student views → marks `Partial` (50%) → presses Back immediately | **Progress (P1)** | `200` (no `DayStatus.IN_PROGRESS` `500`); slider/status synced; header & day card update **without** pull-to-refresh (`STU15-GAP-01/09`) |
| SCH-02 | Student A generates using Student B's `analytics_id`; `PUT` with `student_id`/`days`; `PUT {status: "paused"}` | **Security (P1)** | Cross-student analytics `403`/`404`; mass assignment `400`; `paused` returns `200` and appears in `?status_filter=paused` (`STU15-GAP-02/03`) |
| SCH-03 | Open schedule on/after `exam_date`; morning streak check after studying yesterday | **Boundary (P1/P2)** | `GET /{id}`, `/history`, `/progress/{id}` return `200` (never `500`/dropped); yesterday's streak still counts this morning (`STU15-GAP-04/08`) |
| SCH-04 | Gemini missing key / invalid key / quota; exam 60 days away regenerate; concurrent `/api/health` | **AI & Scale (P1)** | Honest `503`/`502` (no silent deterministic plan unless explicitly labeled); regen capped at 14 days; event loop responsive (`STU15-GAP-05/07`) |
| SCH-05 | Parent refreshes `/schedule/day/{id}/3`; Student opens `?scheduleId=<historical>`; offline reopen | Refresh & Offline | Parent stays read-only; historical schedule loads; cached schedule shows *"Offline — last synced"*; deleted plan clears cache (`STU15-GAP-10/11`) |

### E.8 Rank Predictor, Cutoffs, Subscription & Payments (`STU-17`, `STU-18`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| RANK-01 | Open `/child/tools` on fresh install; open Cutoffs before predicting | **Regression (P1)** | No `/omr/evaluate` `404` call, no dummy `'1:A, 2:C…'`; Cutoffs show real cutoffs — **never** `closing #0` or false `Out of Range` (`STU17-GAP-01/02`) |
| RANK-02 | Free student taps Predict; Premium student predicts; NEET student opens Predictor | Paywall & Context | Free → `403` → **`Upgrade to Premium`** card → `/child/subscription`; Premium → `200` + **disclaimer rendered**; NEET defaults to `720` with synced controller (`STU17-GAP-03/05/06`) |
| RANK-03 | MHT-CET predict & cutoff percentile check; Free manual AIR check in Cutoffs | State / Free tier | `state_merit_rank` + reference institutes + CET Cell notice; Free manual eligibility works without Premium |
| PAY-01 | Student opens `More` → `Subscription & Plans` (`/child/subscription`) | **Navigation (P1)** | Route resolves; plans + current status + history load (`STU18-GAP-01`) |
| PAY-02 | Standard Flutter build (no `--dart-define`) starts Razorpay checkout | **Checkout (P1)** | `PaymentOrderDto.keyId` used; Razorpay test sheet opens with matching `rzp_test_*` key (`STU18-GAP-02`) |
| PAY-03 | Complete Razorpay **test-mode** payment (`S1` Free → Premium Monthly) | **Payment E2E** | `/verify` `200`; `subscriptions/{uid}` + `history` written; transaction `completed`; entitlements invalidated → Hermes cap becomes `50` immediately |
| PAY-04 | Tampered signature; User B verifies User A's `order_id` with bad signature | **Security** | `400` / `403`; Premium never activated; User A's transaction **not** marked `failed` (`STU18-GAP-05`) |
| PAY-05 | Pay → kill app before `/verify` → reopen → tap `Reconcile`; reconcile unpaid order | **Recovery (P1)** | Pending `order_id` restored; captured payment activates idempotently (no double charge); unpaid returns `reconciled: false` (`STU18-GAP-03`) |
| PAY-06 | Replay `/verify` & webhook with same `payment_id`/`event_id`; send `payment.failed` webhook | Idempotency / Webhook | No double expiry extension; failed payment marks transaction `failed` (`STU18-GAP-07`) |
| PAY-07 | Student A reads/cancels `P2`'s subscription; SuperAdmin calls `/api/payment/subscription/{uid}` | RBAC | `403` on both |
| PAY-08 | Cancel renewal; renew with 10 days left; SuperAdmin 10% discount; rapid Monthly+Yearly tap; card decline | Lifecycle & UX | `cancel_at_period_end=true` with access until `end_date` + history updated; renewal stacks days; ₹899 displayed & charged; second tap blocked; honest decline reason (no "demo mode" text) (`STU18-GAP-04/06/08`) |
| PAY-09 | Student `S3` whose parent `P2` has Premium opens Plans page | Inherited plan | Shows *"Premium unlocked via parent's subscription"*; hides cancel button for parent's plan |

### E.9 Notifications, Help & Support, UI/UX & Performance (`STU-19`, `STU-20`, `GAP-07`)
| ID | Scenario | Type | Pass criteria |
|---|---|---|---|
| NOTIF-01 | Parent Onboarding → Notification Preferences | **Scope honesty (P1)** | Push switch **disabled** with *"Not available yet"*; API rejects `push_notifications: true` with `422` (`STU19-GAP-03`) |
| NOTIF-02 | In-app notification (if approved): test scheduled / Concept Wall / report resolved | Producer & Deep link | Real unread badge; tap marks read & navigates to target; survives refresh/re-login; empty inbox shows honest *"All caught up"* |
| HELP-01 | Open `More` → `Help & Support`; search FAQ; view `My Reported Questions` | Self-help | Working FAQs, Account Recovery link (`STU-01`), real report statuses + admin notes; **zero** fake ticket buttons (`STU20-GAP-05`) |
| UI-01 | Inspect every Student screen (auth, shell, dashboard, tests, runner, results, PYQ, mentor, AI Hub, revision, schedule, tools, subscription, profile, help) | **Theme (`GAP-07`)** | Light Lavender `#F8F5FF` background, frosted white glass cards, `#30204F` text, gradient buttons — **zero** dark `#0B1026` screens remain |
| UI-02 | Viewports `360×800`, `768×1024`, `1280×800`; TalkBack/VoiceOver; 200% font scale | Responsive & A11y | No horizontal overflow; bottom nav/rail adapts; ≥48 dp targets; progress/errors announced via live regions; WCAG AA contrast |
| PERF-01 | Dashboard load, Hermes `/topics` (300 nodes), 48 MP OCR capture, long LaTeX list scroll | Performance | 7 dashboard slices fire in parallel; `/topics` uses batched reads (not N+1); OCR image downscaled without OOM; smooth scroll on mid-range Android |

---

## F. Cross-Role & Data-Isolation Matrix (Must All Pass)

| Caller | Target resource | Expected result |
|---|---|---|
| Student `S1` | Own dashboard, tests, results, notebooks, errors, schedule, chat, subscription | `200 OK` (subject to Free `403` on Premium features) |
| Student `S1` | Student `S2`'s `test_id`, `analytics_id`, `session_id`, `attempt_id`, `notebook_id`, `order_id`, or `?studentId=S2` | `403` or `404` — zero data returned, zero state mutated |
| Student `S1` | `POST /api/ai-hub/rank/predict`, `/qa/generate-similar-questions`, `GET /api/hermes/score-prediction` | `403` Premium gate → Upgrade CTA |
| Linked Parent `P1` | `GET` child `S1` schedule, progress, analytics, notebooks, errors, topics | `200 OK` read-only; Flutter hides student mutation buttons |
| Linked Parent `P1` | `POST /api/hermes/chat`, `/quiz/submit`, `/sessions/{id}/end`, `POST /api/notebook`, `POST /api/notebook/errors/{id}/resolve`, `POST /api/cpyqb/questions/{id}/report` | `403 "Only the student account can modify this record."` |
| Unlinked Parent `P3` | Any `/api/*/student/S1`, `/api/schedule/student/S1`, `/api/hermes/*?child_id=S1`, `/api/payment/*/S1` | `403 Forbidden` (fails closed) |
| Multi-child Parent `P1` | `POST /api/payment/create-order` / `/verify` / `/reconcile` | Operates strictly on `P1`'s own payer account (or explicitly authorized `studentId` for `S1`/`S2`) |
| SuperAdmin `ADM` | `/api/superadmin/pyq-reports*`, `/api/ai-hub/rank/predict` | `200 OK` (bypasses Premium metering) |
| SuperAdmin `ADM` | `/api/payment/subscription/{uid}`, `/api/hermes/chat` | `403 Forbidden` (user/payer & student-only endpoints) |
| Unauthenticated / expired / forged JWT | Any protected `/api/*` endpoint | `401 Unauthorized` |

---

## G. Backend-Restart & Firestore Persistence Matrix

For each row: perform the write against the isolated staging backend, **restart the FastAPI process**, then read back using a fresh client/session.

| Write operation | Read-back verification after restart |
|---|---|
| Create/rename/pin notebook + bookmark question with note | `GET /api/notebook/smart` & `GET /api/notebook/{id}/questions` return identical notebook & note; `questionCount` unchanged |
| Submit wrong PYQ/CTG/Homework answer → re-attempt same question | Single `error_notebook` doc per `(student, question)`; `attemptCount` incremented, not duplicated (`STU14-GAP-03`) |
| Resolve error (`+10` pts) | `isMastered=true`; replaying resolve after restart awards `0` additional points |
| Flashcard mastery `mastered` | `GET /api/rfc/.../cards` returns `userMasteryLevel: "mastered"` |
| Hermes chat + quiz pass ×2 + `New Chat` (`/end`) | Session `ended`; messages intact; `micro_states` = `MASTERED`; `hermes_memory` updated |
| Submit daily schedule progress (partial & completed) | `schedules/{id}` day status/% and `schedules/{id}/progress/{day}` intact; past-exam schedules still readable |
| Complete CBT submit + generate analytics | Submission status `completed`; `GET /api/analytics/student/{id}` & `/{analyticsId}` return full report on a fresh device |
| Verify Razorpay test payment / reconcile | `subscriptions/{uid}` active with correct `end_date`; `transactions` `completed`; replayed verify returns idempotently |
| Submit PYQ issue report + admin resolve | `GET /api/cpyqb/reports/mine` shows `resolved` + `resolution_note` |

---

## H. Real Browser & Android Device Verification Protocol

> **When browser/device automation is unavailable in the agent environment**, mark the flow **`TESTED — BROWSER VERIFICATION PENDING`** (or **`NOT VERIFIED`** for iOS on Linux) and hand the tester these exact steps.

### H.1 Student Web (Chrome) Journey — ~15 minutes
1. Start staging FastAPI (`TESTING_MODE=false`, isolated test Firestore) and serve the Flutter web release build (`flutter build web --dart-define=EKLAVYA_BASE_URL=...`).
2. Open Chrome DevTools → **Network** + **Console**; enable **Preserve log**.
3. Visit `/child/dashboard` → confirm redirect to `/auth/login-child`.
4. Log in as `S1` (Free JEE) → verify 7 dashboard slices load; check Console has **0 uncaught errors**.
5. Open `More` → `Subscription & Plans` → verify Free plan shows `Current Plan`; open Rank Predictor → tap Predict → verify `403` shows **Upgrade to Premium** and navigates back to `/child/subscription`.
6. Open `Tests` → start assigned test → answer 2 MCQs + 1 NAT → refresh browser mid-test → confirm draft & wall-clock timer survive → submit → view `My Test Results & Analytics`.
7. Open `Mentor` → send 5 messages → verify pill shows `0 of 5 turns left` → send 6th → verify `429` Upgrade prompt; open `Mastery Quiz` → pass twice using `Take Another Quiz` → verify `MASTERED`.
8. Open `AI Hub` → `Snap & Solve` → upload a clear question image → edit LaTeX → `Explain Doubt` → stop mid-stream → verify `Stopped`.
9. Open `Revision Hub?tab=errors` → refresh → verify `Errors` tab stays active → mark an error mastered → verify `+10 pts` once.
10. Open `More` → `Help & Support` → verify FAQs & `My Reported Questions`; resize to `360×800` and `768×1024` → verify zero overflow; log out → verify `/auth/login-child`.

### H.2 Android Device (Physical mid-range phone, Razorpay Test Mode) — ~15 minutes
1. Install release APK built with `--dart-define=EKLAVYA_BASE_URL=https://<staging>` (no `RAZORPAY_KEY_ID` dart-define).
2. Log in as `S2` (or `S1` upgrading): `More` → `Subscription & Plans` → `Upgrade via Razorpay` on Premium Monthly → verify Razorpay sheet opens (proves `key_id` fix).
3. Complete payment with Razorpay **test UPI/card** → verify *"Premium activated"* → immediately open Hermes → verify `50` turns/day.
4. Repeat purchase, but **swipe-kill the app** right after Razorpay success before verification completes → reopen → tap **Reconcile** → verify Premium activates without a second charge.
5. Open `AI Hub` → `Take Photo` → grant/deny camera permission to verify both flows → snap a printed physics question → verify OCR LaTeX → edit → stream solution.
6. Background the app during an active CBT for 2 minutes → reopen → verify timer kept running; rotate device → verify no state loss.
7. Enable TalkBack → navigate Dashboard → Tests → Mentor → verify labels and ≥48 dp touch targets.

### H.3 Evidence Record Template (Attach to PR / Release Report)
```text
Feature / Gap ID:
Build / Commit SHA:
Environment: [Staging API URL] | [Test Firebase project ID] | HERMES_MOCK=false | Razorpay TEST
Device / Browser & OS:
Test account role / fixture ID (no passwords/tokens):
Steps executed:
Automated tests run + pass/fail counts:
Actual result (screenshots / HAR / log excerpts attached):
Status: COMPLETE AND VERIFIED | TESTED — BROWSER VERIFICATION PENDING | NOT VERIFIED
Remaining issues:
```

---

## I. Implementation Steps (Building the QA Suite)

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend regression tests (Waves 0–5):** Add tests for answer-key stripping, two-student notebook isolation, restart error dedupe, idempotent resolve/mastery, partial schedule progress, past-exam schedule reads, cross-student `analytics_id`, `PUT` allowlist, on-topic quiz sampling, wall pre-check, payment ownership-before-failure, renewal stacking & `payment.failed` webhook | Every Wave 0–5 fix protected by an automated test | `STU-23` Wave 0 |
| 2 | **Re-enable / explicitly run ignored JWT suites:** Run `test_marks_and_sathee_endpoints.py` & `test_hermes*.py` in CI (or document why each remains ignored); add a `TESTING_MODE=false` JWT auth test module | Default CI covers HS256 JWT + RBAC paths (`STU24-GAP-01`) | Step 1 |
| 3 | **Flutter unit/widget updates:** Update `tools_test.dart`, `mentor_test.dart`, `payment_test.dart`, `revision_test.dart`, `schedule_*_test.dart`, `route_test.dart` + add `StatefulShellRoute` harness, nullable-cutoff tests, `key_id` passthrough test, SSE `error` test, Light Lavender golden tests (`GAP-07`) | `flutter analyze` & `flutter test --coverage` green (`STU24-GAP-03`) | `STU-23` Waves 1–5 |
| 4 | **Real staging E2E harness (`tests/staging/`):** Add opt-in staging suite (skipped unless `EKLAVYA_STAGING_BASE_URL` is set) that logs in via real `/api/auth/login/child` against isolated Firestore and executes §E/F/G read/write/RBAC checks | Live HS256 → FastAPI → Firestore verification (`STU24-GAP-02`) | Isolated staging env (§D) |
| 5 | **Manual browser & Android execution:** Execute §H.1 and §H.2 scripts; record evidence template (§H.3); mark iOS items `NOT VERIFIED` until run on macOS/iPhone | Honest verification statuses with real artifacts | Steps 1–4 |

---

## J. Master Release Sign-Off Checklist & Report Format

### J.1 Release Sign-Off Checklist
- [ ] **Security:** Zero answer keys in test delivery; zero cross-student notebook/error/session/analytics leaks; HS256 JWT + revocation enforced; no secrets in Flutter or logs.
- [ ] **Data integrity:** Zero fabricated seed notebooks/errors/heatmap days in real accounts; idempotent error resolve, quiz submit, CBT submit & payment activation; 100% persistence across backend restart.
- [ ] **Core journeys:** Login → Dashboard → Diagnostic Test → Submit → `My Test Results & Analytics`; PYQ → Bookmark → Error Notebook → Mastery Quiz (2 passes) → Study Plan progress all pass.
- [ ] **Payments:** Razorpay **test-mode** order → checkout (via `key_id`) → server verify → Premium entitlements → reconcile → history → cancel renewal all pass; Play Billing policy (`GAP-06`) resolved before store submission.
- [ ] **Plan gates:** Free `403` → Upgrade CTA → `/child/subscription`; Premium (own & parent-inherited) unlocks all 7 entitlements; expired/cancelled-past-expiry falls back to Free.
- [ ] **UI/UX:** Light Lavender Luxury theme on 100% of Student screens; responsive at 360 / 768 / 1280 widths; accessibility semantics verified.
- [ ] **Tests:** Backend `pytest` (including explicitly run JWT suites) + staging E2E + `flutter analyze` + `flutter test` all green; real browser & Android evidence recorded (or unverified items explicitly listed).

### J.2 QA Summary Report Template
| Metric | Count / Value |
|---|---|
| Total Student acceptance checks (§E + §F + §G) | *(fill from run)* |
| Passed (automated) | |
| Passed (real browser / Android device) | |
| Failed | |
| Blocked (owner decision / missing env) | |
| NOT VERIFIED (e.g., iOS camera on Linux host) | |
| Critical (P0/P1) open blockers | |
| Release recommendation | **HOLD** / **APPROVE FOR STAGING** / **APPROVE FOR RELEASE** |

---

## K. Confirmed Testing Gaps & Recommendations

### Confirmed Issues
1. **STU24-GAP-01 (P1 — Backend default pytest ignores key JWT/PYQ/CTG/notebook suites & uses header auth + in-memory store):**
   - **Evidence:** `Backend/tests/conftest.py:18-30` forces `TESTING_MODE=true` and in-memory Firestore; `collect_ignore` (`lines 40-65`) excludes `test_marks_and_sathee_endpoints.py`, `test_hermes.py`, and `test_hermes_features.py`.
   - **Impact:** Running `pytest` alone misses major Student RBAC/contract suites and never exercises real Firestore indexes or `TESTING_MODE=false` Bearer auth.
2. **STU24-GAP-02 (P1 — Flutter `integration_test/` suite uses only fakes, not live backend E2E):**
   - **Evidence:** All 7 files in `Android_App/integration_test/` inject fake `SessionManager`s (`IntegrationChildSessionManager`, `FakeIntegSessionManager`, etc.) with hardcoded tokens and fake repositories.
   - **Impact:** Passing `flutter test integration_test/` does **not** prove backend connectivity, Firestore persistence, Razorpay checkout, or camera OCR.
3. **STU24-GAP-03 (P1 — Existing Flutter tests encode pre-fix behavior and lack Light Lavender golden/responsive coverage):**
   - **Evidence:** `test/core/route_test.dart` checks constants only; feature tests (`tools_test.dart`, `mentor_test.dart`, `payment_test.dart`, `revision_test.dart`) were written before the `STU-12`–`STU-21` gap fixes; `test/core/design_system/golden_test.dart` targets the dark Phase 03 tokens (`GAP-07`).
   - **Impact:** Tests must be updated alongside Waves 1–5 and expanded with real-network staging E2E and Light Lavender goldens.
4. **STU24-GAP-04 (P2 — Platform verification asymmetry):**
   - **Evidence:** Host environment is Linux (`Android_App/`); iOS `Info.plist` crash (`GAP-05`) and iOS HEIC/camera flows cannot be executed without macOS + Xcode + an iOS device/simulator.
   - **Impact:** iOS flows must be marked `NOT VERIFIED` until tested on Apple hardware — never inferred from Android passes.

### Recommendations (Not Confirmed Bugs)
- Split CI into **PR checks** (Tier 1: backend pytest incl. explicit JWT suites + `flutter analyze` + `flutter test`) and **nightly/release checks** (Tier 2: isolated staging E2E + Razorpay test-mode + live Gemini smoke + golden screenshots).
- Add an OpenAPI ↔ Dart path diff check (`22_STUDENT_API_MAPPING.md` §K) to CI so phantom or renamed endpoints fail the build automatically.
- Keep a persistent `QA_EVIDENCE/` artifact bundle per release candidate (outside source control if it contains screenshots) so every `COMPLETE AND VERIFIED` claim is auditable.
