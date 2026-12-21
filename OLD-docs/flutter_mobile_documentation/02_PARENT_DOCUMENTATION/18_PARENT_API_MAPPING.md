# PAR-18 — Parent API Mapping

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `PAR-18` |
| **Module Name** | Parent API Mapping (Master Endpoint → Screen → Flutter Repository Contract) |
| **Persona** | Parent (cross-references Student `STU-22` for shared schedule, payment & auth endpoints; excludes SuperAdmin-only APIs) |
| **Priority** | **P1** (**Fragmented ownership/role guards across routers** — `update_goal` cross-child BOLA (`PAR05-GAP-01`), diagnostic `start`/`submit` parent BOLA & `doc_pid`-missing bypass (`PAR07-GAP-02`), `syllabus_coverage` `KeyError`→`500` for Parent tokens `PAR18-GAP-01`; **no unified Parent child-overview API** forcing 6–8-call fan-out `PAR18-GAP-02`) · **P2** (**envelope/casing drift, hardcoded `/api/student/compare/percentile` & stub endpoints** `PAR18-GAP-03`; **inconsistent `403`/`404`/`500`/`422` error shapes** `PAR18-GAP-04`; **inconsistent Parent AI gates & first-child metering** `PAR18-GAP-05`) |
| **Dependencies** | All Phase 3 modules `PAR-01`–`PAR-17` (request/response details & module gaps), `STU-15`, `STU-16`, `STU-18`, `STU-20`, `STU-22` (`22_STUDENT_API_MAPPING.md`), `PAR-19` (`19_PARENT_IMPLEMENTATION_PLAN.md`), Phase 5 `04_SHARED_MODULES/API_CLIENT_AND_INTERCEPTORS.md` |
| **Current implementation status** | **Backend:** ~55 existing endpoints across 12 routers serve Parent workflows (verified via AST inspection of `@router.*` decorators and guard calls). Core Parent CRUD, child linking, onboarding, diagnostic scheduling, analytics, Hermes briefings, schedules, payments, and OTP password reset exist — **but 5 different ownership helpers coexist**, several endpoints are stubs or hardcoded, and `/api/payment/*` crashes app startup on Python ≤3.13 (`PAR15-GAP-01`) · **Web:** Typed/untyped `apiFetch` / repository calls wired to most endpoints, with hardcoded peer-percentile & stub risks (`PAR18-GAP-03`) · **Flutter:** Parent repositories cover auth, children, dashboard, goals, notifications, diagnostic scheduling, reports, schedules, onboarding & basic Razorpay checkout — **missing** payment status/transactions/reconcile/cancel (`PAR15-GAP-02`), forgot/reset password (`PAR16-GAP-02`), Hermes parent weekly/AI weekly/voice (`PAR08-GAP-05`), support tickets (`PAR16-GAP-04`), and several schedule mutations (`PAR12-GAP-06`) |
| **Source files analysed** | `Backend/main.py` (`include_router` prefixes), `Backend/routers/{auth_router,simple_register_router,login_router,verification_router,parent_dashboard_router,student_dashboard_router,exam_router,diagnostic_test_router,analytics_router,syllabus_coverage_router,hermes_router,schedule_router,marks_router,sathee_ai_router,ai_features_router,payment_router}.py`, `Frontend_Website/src/{lib/api.ts,pages/ParentPortal.tsx,pages/parent/*.tsx,components/subscription/SubscriptionPlansPanel.tsx,services/analyticsRepository.ts,services/scheduleApi.ts}`, `Android_App/lib/features/{parent,auth,child,schedule,payment,mentor}/**/*.dart` |

---

## B. Module Purpose

This document is the **authoritative API contract index for the Parent Flutter application**. For every Parent screen and feature, it specifies:

1. The exact HTTP method and path registered in the FastAPI backend (verified from source, not guessed).
2. The authentication mechanism, allowed roles, parent-child ownership check, and Premium entitlement key.
3. Request parameters/body and response envelope shape (raw list vs. `{...}` wrapper, snake_case vs. camelCase).
4. The target Flutter data source / repository method, which Parent screens consume it, and its current wiring status.
5. Confirmed backend/frontend mismatches so developers **do not build against stub, hardcoded, or Student-only endpoints**.

Full JSON schemas and field-by-field tables live in each feature's module document (`PAR-01`–`PAR-16`); this file is the single cross-module lookup and consistency contract.

---

## C. Existing Application Analysis (Networking Conventions)

### C.1 Base URL, Authentication & Error Envelopes

- **Base URL:** `{API_BASE_URL}` (no `/v1` prefix on live Parent routes; legacy `/api/v1/parent/*` appears only in old docs and is **not registered** in `Backend/main.py`).
- **Headers:**
  - `Authorization: Bearer <parent_access_token>` (JWT with `role: "parent"`, `parent_id: "<uid>"`).
  - `Content-Type: application/json` (except Razorpay webhook raw body and OCR multipart `multipart/form-data`).
- **Token lifecycle:** Access token + refresh token stored in `FlutterSecureStorage` (`SessionManager`). Refresh via `POST /api/auth/token/refresh`; on `401` after refresh failure, clear Parent session and redirect to `/parent/login?redirect=...` (`PAR17-GAP-04`). Never attach a Student token to Parent endpoints or vice versa.
- **Two error JSON shapes every client must parse (`PAR18-GAP-04`):**
  1. `HTTPException` (`400`, `401`, `403`, `404`, `409`, `500`, `502`, `503`): `{ "detail": "Human-readable message" }`
  2. Pydantic `RequestValidationError` (`422`): `{ "detail": [ { "type": "...", "loc": ["body", "field"], "msg": "...", "input": ... } ] }`
     - **Do not** do `Map<String, String>.from(body)` or `body['detail'] as String` — it crashes on `422` (`PAR12-GAP-08`).
- **Anti-enumeration exception:** `POST /api/auth/password/forgot` always returns `200 {"message": "Password reset code sent to your email"}` for unknown/non-parent emails (`PAR-16`).

### C.2 Verified Backend Ownership & Role-Guard Matrix (`PAR18-GAP-01`)

| Router / Helper | Where Used | Exact Behavior (Verified in Source) | Defect / Consequence |
|---|---|---|---|
| `_enforce_parent_ownership(parent_id, current_user)` (`parent_dashboard_router.py`) | `/children*`, `/notifications/settings`, `/reports/email-schedule` | Caller must be Parent (or SuperAdmin where allowed) and `parent_id == token.parent_id` | Enforced consistently on these routes |
| `_enforce_child_ownership(child_id, current_user)` (`parent_dashboard_router.py:74-88`) | `/dashboard/{child_id}`, `/reports/weekly/{child_id}`, `POST/GET/PUT /goals*`, `/of-child/{child_id}` | Returns if `token_uid == child_id` (**Student self**); else loads `children/{child_id}` (`404` if missing) and requires `doc.parent_id == token_uid` (`403`) | **Allows Students to create/update Parent goals** (`PAR05-GAP-05`); **`update_goal` (`:396-397`) never verifies `goal_id` belongs to `child_id`** → cross-child/cross-family goal BOLA (`PAR05-GAP-01`) |
| `diagnostic_test_router` inline checks (`:676, 780, 1251, 1561`) | `GET /{test_id}`, `/metadata`, `/status`, `/results` | Rejects if `role=="parent" and user_pid and doc_pid and user_pid != doc_pid` | **Bypassed when `doc_pid` is `None`/missing** on the test document (`PAR07-GAP-02`) |
| `start_test` / `submit_test` (`diagnostic_test_router.py:1296-1317, 1380-1398`) | CBT start & submit | `start_test`: for Parent token `caller_sid` is `None` → falls back to `req_sid`, **no parent check**. `submit_test`: checks `caller_sid != doc_sid` **only when `role=="student"`** | **Any Parent token can start/submit another family's test** (`PAR07-GAP-02`) |
| `syllabus_coverage_router.py:75` | `GET /api/syllabus/coverage/{student_id}/*` | `if student_id != current_user["student_id"]: raise 403` | **`KeyError: 'student_id'` → `500`** for Parent tokens (no `student_id` key) (`PAR18-GAP-01`) |
| `authorize_student_target` / `verify_user_access_to_student` / `verify_schedule_access` (`middleware/testing_auth.py`, `analytics_router.py`, `schedule_router.py:141-170`) | Analytics, Schedules, MARKS read (`resolve_acting_user`), Student Dashboard (`_authorized_student_id`), AI Features | Allows Student self, linked Parent (`children.parent_id == caller_pid`), or SuperAdmin; `403` otherwise | Correct pattern — **should be the single shared helper everywhere** |
| `resolve_child_access(user_id, child_id_param)` + `_require_parent_role` / `_require_student_role` (`hermes_router.py:115-145, 408-413`) | All `/api/hermes/*` | Student token acts as self; Parent token defaults to **first linked child** if `child_id` omitted, else verifies `children/{child_id}.parent_id == uid` (`400` if parent has no children; `403` if unowned). `_require_student_role` blocks Parents with `403`; `_require_parent_role` blocks Students | Defaults silently to first child when `child_id` omitted (multi-child hazard); `score-prediction` is Student-only (`403` for Parents) |
| `_resolve_payer_scope(current_user, requested_id)` (`payment_router.py:82-101`) | All `/api/payment/*` user routes | Parent → `parent_id`; Student → `student_id`/`child_id`; SuperAdmin/other → `403`; `requested_id != uid` → `403` | Self-only payer scope (correct); **module fails to import on Python ≤3.13** (`PAR15-GAP-01`) |
| `_gate_ai_feature(principal, feature)` (`sathee_ai_router.py:51-65`) | `/api/ai-hub/rank/predict`, `/qa/generate-similar-questions` | SuperAdmin bypasses; Student → self; **Parent → `default_student_scope(principal)` (first linked child)** → `FeatureGatingService.require(child_id, feature)` | Request DTOs have **no `child_id`**, so multi-child Parents always gate/meter the **first** child (`PAR18-GAP-05`) |
| `resolve_student_actor` (`marks_router.py:130-135`) | All MARKS writes (CTG, notebooks, flashcards, PYQ report, assignment submit, targets) | **Student JWT only** — Parent/Admin `403` | Parents must never call these from Parent Portal (`STU20-GAP-04`, `PAR16-GAP-04`) |

### C.3 Response Envelope & Naming Conventions (`PAR18-GAP-03`)

| Style | Endpoints | Flutter Parsing Rule |
|---|---|---|
| **Raw JSON array** | `GET /api/auth/...` (n/a), `GET /api/parent/children`, `GET /api/parent/goals/{child_id}`, `GET /api/payment/plans`, `GET /api/payment/transactions/{uid}`, `GET /api/analytics/{id}/weak-topics`, `GET /api/diagnostic-test/assigned` | Accept `List<dynamic>` directly (do not expect `{data: []}`) |
| **Wrapped envelope** | `GET /api/parent/notifications` (`{notifications, total, ...}`), `GET /api/diagnostic-test/student/{id}` (`{tests, ...}`), `GET /api/analytics/student/{id}` (`{reports, ...}`), `GET /api/schedule/student/{id}/history` (`{schedules, ...}`), `GET /api/hermes/sessions` (`{sessions, ...}`), `GET /api/ai-hub/colleges/cutoffs` (`{colleges/cutoffs, ...}`) | Read the specific collection key; verify exact key per module doc |
| **Flat object** | `/api/auth/*` token responses, `/api/hermes/entitlements`, `/api/hermes/parent/*`, `/api/payment/subscription/{uid}`, `/api/payment/verify`, `/api/onboarding/*`, `/api/parent/dashboard/{id}`, `/api/parent/reports/weekly/{id}` | Map directly to DTO |
| **snake_case (majority)** | `/api/parent/*`, `/api/payment/*`, `/api/schedule/*`, `/api/hermes/*`, `/api/auth/*` | `@JsonKey(name: '...')` or explicit `fromJson` |
| **camelCase (SATHEE AI Hub & MARKS legacy)** | `/api/ai-hub/rank/predict` (`rawMarks`, `maxMarks`), `/qa/generate-similar-questions` (`questionText`), `/colleges/cutoffs` (`collegeId`, `studentAir`, `studentPercentile`) | Explicit DTO mapping — do not reuse snake_case converters blindly |

### C.4 Wiring Status Legend

- **Both:** Wired in Web + Flutter (subject to listed gaps).
- **Web only:** Backend + Web exist; **missing in Flutter** (must be added for mobile parity).
- **Backend only:** Endpoint exists; neither Parent Web nor Flutter calls it (or it is a stub/dead route).
- **Broken:** Wired but fails due to a confirmed defect (see Gap ID).
- **Student-only / Admin-only:** **Do not call** from Parent Flutter app (`403`).

---

## D. Master Endpoint → Flutter Mapping Tables

### D.1 Authentication, Registration, Verification & Recovery (`PAR-01`, `PAR-16`)

| Method & Endpoint | Auth / Role | Req → Res (Shape) | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/auth/register/simple` | Public | `{name, email/email_address, phone, password}` → `201` user (no tokens) | `AuthRepository.registerParentSimple` | `ParentRegisterPage` | Both | Field mismatch & auto-login skips verification (`PAR01-GAP-03`) |
| `POST /api/auth/register/parent/email` · `/phone` · `/google` | Public | `ParentEmailRegisterRequest` etc. → tokens + parent profile | `AuthRepository.registerParent*` | Web Register; Flutter phone/email OTP | Both | (`PAR-01`) |
| `POST /api/auth/login/email` · `/phone` · `/google` | Public | credentials → `{access_token, refresh_token, parent_id, role:"parent", ...}` | `AuthRepository.loginParent*` | `ParentLoginPage` | Both | `404` vs `401` enumeration, no throttle (`PAR01-GAP-04`); skips `/onboarding/status` (`PAR01-GAP-05`) |
| `POST /api/auth/token/refresh` | Public (refresh token) | `{refresh_token}` → new token pair | Dio `refreshDio` interceptor | All authenticated screens | Both | — |
| `POST /api/auth/logout` | Parent JWT | — → `{message}` (revokes refresh token) | `AuthRepository.logoutParent` | Settings → Log Out | Both | — |
| `GET /api/auth/me` | Parent JWT | — → parent profile | `AuthRepository.getParentProfile` | Settings / Session restore | Both | — |
| `GET /api/auth/me/child` · `POST /api/auth/login/child` · `/token/refresh/child` · `/logout/child` | Student | Student session (for "Switch to Child Mode") | `AuthRepository` (child scope) | Switch to Child Mode | Both | Isolated session (`PAR-01`) |
| `POST /api/verify/email/send` · `/confirm` | `send`: Parent JWT · `confirm`: Public | `{email}` / `{email, code}` → status | `AuthRepository.sendEmailOtp/confirmEmailOtp` | `VerifyEmailPage` | Both | Mounted at both `/verify/*` and `/api/verify/*` (`PAR-01`) |
| `POST /api/verify/phone/send` · `/confirm` | Parent JWT | `{phone}` / `{phone, code}` → status | `AuthRepository.sendPhoneOtp/confirmPhoneOtp` | `VerifyPhonePage` | Both | SMS provider required in prod (`GAP-023`) |
| `POST /api/auth/password/forgot` · `/reset` | **Public** | `{email}` → `{message}` (+dev `code`); `{email, code, new_password}` → `{message}` | **Add** `AuthRepository.forgotParentPassword` / `resetParentPassword` | `ParentForgotPasswordPage` | **Broken** (Web prod hides inputs `PAR16-GAP-01`; Flutter false stub `PAR16-GAP-02`) | No rate limit / non-atomic write (`PAR16-GAP-05`) |

### D.2 Onboarding, Academic Profile & Preferences (`PAR-01`, `PAR-03`, `PAR-04`, `PAR-12`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/onboarding/exams/available` | Public / Auth | — → `{exams: [...]}` | `OnboardingRepository.getAvailableExams` | `OnboardingExamSelectPage`, `ScheduleTestPage` | Both | — |
| `GET /api/onboarding/status?parent_id={uid}` | Parent (`_resolve_parent_scope`) | Query `parent_id` → `{preferences_completed, child_profile_completed, exam_selected, ...}` | `OnboardingRepository.getStatus` | Post-login resume check | **Web only** (Flutter skips check `PAR01-GAP-05`) | — |
| `POST /api/onboarding/exam/select?parent_id={uid}&child_id={cid}` | Parent (verified) | `ExamSelectionRequest` → exam selection + auto-created diagnostic (`PAR05-GAP-06`) | `OnboardingRepository.selectExam` | `OnboardingExamSelectPage` | Both | Duplicate test creation on re-select (`PAR05-GAP-06`) |
| `GET /api/onboarding/exam/preferences?child_id={cid}` | Parent / Student | Query `child_id` → subject weightages & exam date | `OnboardingRepository.getExamPreferences` | `ScheduleTestPage`, Edit Preferences | Both | `403`→`null` on Web (`PAR12-GAP-03`); locks test until exam day (`PAR07-GAP-03`) |
| `PUT /api/onboarding/exam/preferences?child_id={cid}&parent_id={uid}` | Parent (`_resolve_parent_scope`) | `Dict[str, Any]` (subject weightages, exam date) → updated prefs | `OnboardingRepository.updateExamPreferences` | Edit Preferences modal | Both | Unvalidated `Dict` body (`PAR-01`) |
| `GET` / `POST` `/api/onboarding/preferences?parent_id={uid}` · `GET`/`POST` `/api/onboarding/child?parent_id={uid}` · `GET`/`PUT` `/api/onboarding/child/{child_id}` | Parent (`_resolve_parent_scope`) | Onboarding wizard step DTOs | `OnboardingRepository` | `OnboardingPreferencesPage`, `ChildProfileCreatePage` | Both | Wizard `?next=onboarding_exam` dropped on Flutter (`PAR17-GAP-03`) |

### D.3 Child Linking, Dashboard, Goals & Notifications (`PAR-02`, `PAR-04`, `PAR-05`, `PAR-13`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/parent/children?parent_id={uid}` | Parent self (`_enforce_parent_ownership`) | — → **raw list** of child summaries | `ParentRepository.getChildren` | Shell, Dashboard, Results, Schedule | Both | Web schedule pages don't call it (`PAR17-GAP-02`) |
| `POST /api/parent/children/create?parent_id={uid}` | Parent self | `CreateChildRequest` → `{child_id, ...}` | `ParentRepository.createChild` | Add Child (Option A) | Both | — |
| `POST /api/parent/children/link/request-otp?parent_id={uid}` · `/link/verify-otp?parent_id={uid}` | Parent self | `{child_email}` → OTP sent; `{child_email, otp}` → linked child | `ParentRepository.requestLinkOtp/verifyLinkOtp` | Add Child (Option B) | Both | **Link OTP never delivered** (`PAR04-GAP-02`) |
| `POST /api/parent/children/{child_id}/unlink?parent_id={uid}` | Parent self | — → `{message}` | `ParentRepository.unlinkChild` | Unlink confirm dialog | Both | — |
| `GET /api/parent/of-child/{child_id}` | Parent of child / Student self | — → `{parent_id, name, email, ...}` | `ParentRepository.getParentOfChild` | Child profile / Student dashboard | Both | — |
| `GET /api/parent/dashboard/{child_id}` | Parent of child / Student self | — → dashboard summary, streak, weak topics | `ParentRepository.getDashboard` | `ParentDashboardPage` | Both | `500` on string `weak_topics`, dead `progress` reads (`PAR02-GAP-01/02`) |
| `GET /api/parent/overview-summary` · `GET /api/parent/profile` · `GET`/`PUT` `/api/parent/preferences` | *(Referenced in older docs)* | — | — | — | **Not registered** in `parent_dashboard_router.py` | Do not call — use `/dashboard/{child_id}`, `/auth/me`, `/onboarding/preferences` (`PAR18-GAP-03`) |
| `POST /api/parent/goals/{child_id}` · `GET /api/parent/goals/{child_id}` · `PUT /api/parent/goals/{child_id}/{goal_id}` | Parent of child **or Student self** (`_enforce_child_ownership`) | `GoalRequest` / `GoalUpdateRequest` → **raw list** on GET | `ParentRepository.createGoal/getGoals/updateGoal` | `GoalsPage` | Both | **BOLA: `goal_id` not checked against `child_id`** (`PAR05-GAP-01`); Student can mutate (`PAR05-GAP-05`); `current_value` stuck 0 (`PAR05-GAP-02`) |
| `GET /api/parent/notifications/settings?parent_id={uid}` · `PUT /api/parent/notifications/settings` | Parent self | `NotificationSettings` → `NotificationSettings` | `ParentRepository.get/updateNotificationSettings` | `ParentSettingsPage`, Web Settings | Both | Toggles unread (`PAR13-GAP-01`); `push=true` → `422`; `GET` 403→500 (`PAR13-GAP-03`) |
| `POST /api/parent/reports/email-schedule` | Parent self | `{parent_id, child_id, email, frequency}` → schedule | — | — | **Backend only (orphan)** | No sender job; missing composite index (`PAR13-GAP-01`) |
| `GET /api/parent/notifications` · `POST /api/parent/notifications/{id}/read` · `GET/POST /api/parent/activity/{child_id}*` · `POST /api/parent/children/{child_id}/remind` | — | — | — | — | **NOT IMPLEMENTED** (proposals in `PAR-09` / `PAR-13`) | Requires owner approval (`PAR09`, `PAR13`) |

### D.4 Diagnostic Tests & Assessment Scheduling (`PAR-07`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/diagnostic-test/generate` | Parent / Student | `{student_id, exam_type, subjects, ...}` → generated test | `DiagnosticTestRepository.generateTest` | `ScheduleTestPage` | Both | 1/hr rate limit; `generate-async` + `/generation/status/{job_id}` exist for long jobs |
| `POST /api/diagnostic-test/schedule` | Parent (`current_user['parent_id']`) | `{child_id, exam_type, scheduled_date, test_id}` → confirmation | `DiagnosticTestRepository.scheduleTest` | `ScheduleTestPage` | **Stub / Broken** | `KeyError`→`500` if Student calls; stub persistence (`PAR07-GAP-06`) |
| `GET /api/diagnostic-test/student/{student_id}?status=&limit=&offset=` | Parent of child / Student self | Query filters → `{tests: [...], total, ...}` | `DiagnosticTestRepository.getStudentTests` | `ScheduledTestsTrackerPage`, Web Diagnostic tab | Both | Unsorted/pre-limited (`PAR07`); Web `0` vs 15 count (`PAR07-GAP-04`) |
| `GET /api/diagnostic-test/assigned?student_id={cid}` | Parent of child / Student self | — → **raw list** of assigned tests | `DiagnosticTestRepository.getAssignedTests` | Child test list / tracker | Both | — |
| `GET /api/diagnostic-test/{test_id}` · `/metadata` · `/status` | Parent (if `doc_pid` present) / Student self | — → test / metadata / status | `DiagnosticTestRepository.getTest*` | Tracker, Instructions | Both | **`doc_pid` missing → ownership bypass** (`PAR07-GAP-02`); **`GET /health` shadowed by `/{test_id}`** (`PAR07-GAP-06`) |
| `POST /api/diagnostic-test/{test_id}/start` | Student self (**Parent unchecked!**) | Optional `{student_id}` → started attempt | Student runner (Parent must not start) | Child Test Runner | **Broken (BOLA)** | Parent token can start any test (`PAR07-GAP-02`) |
| `POST /api/diagnostic-test/{test_id}/submit` | Student self (**Parent unchecked!**) | `{answers, ...}` → submission result | Student runner | Child Test Runner | **Broken (BOLA)** | Parent token can submit any test (`PAR07-GAP-02`) |
| `GET /api/diagnostic-test/{test_id}/results` | Parent (if `doc_pid` present) / Student self | — → score, percentile, topic breakdown | `DiagnosticTestRepository.getResults` | Results / Tracker | Both | `doc_pid` missing bypass (`PAR07-GAP-02`); Edit Prefs locks test (`PAR07-GAP-03`) |
| `DELETE /api/diagnostic-test/{test_id}` | Linked Parent / Student / Admin (`verify_student_access`) | — → `{message}` | — | Tracker (cancel) | **Stub** | No confirm dialog; stub delete (`PAR07-GAP-06`, `PAR12-GAP-06`) |

### D.5 Test Results, Analytics, AI Insights & Syllabus Coverage (`PAR-05`, `PAR-06`, `PAR-09`, `PAR-10`, `PAR-11`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/analytics/student/{student_id}?limit=10&offset=0` | Linked Parent / Student self | `limit` 1–50, `offset` → `{reports: [...], total, ...}` | `ParentAnalyticsRepository.getHistory` | `ParentResultsPage` | Both | Unsorted/pre-limited history (`PAR06-GAP-04`) |
| `GET /api/analytics/{analytics_id}` | Linked Parent / Student self | — → `AnalyticsReport` (`overview.*`) | `ParentAnalyticsRepository.getReport` | `ParentResultsPage` detail | Both | Web cards read top-level keys (`PAR06-GAP-01`) |
| `GET /api/analytics/test/{test_id}` | Parent/Admin only (Students `403`) | `?limit=` → **currently `[]` stub** | — | — | **Backend stub** | Do not use until implemented (`PAR06-GAP-03`) |
| `GET /api/analytics/{analytics_id}/insights` · `GET /api/analytics/{analytics_id}/weak-topics` | Linked Parent / Student self | — → AI insights / weak topic list | `ParentAnalyticsRepository.getInsights/getWeakTopics` | Results detail, AI Insights | Both | Empty `{}` hides card & blocks `/insights` (`PAR11-GAP-01`); `/insights/regenerate` **not registered** (`PAR18-GAP-03`) |
| `POST /api/analytics/generate` | Student/Parent (check ownership) | `{test_id, student_id}` → `AnalyticsReport` | — | Post-submit processing | Student flow | — |
| `GET /api/syllabus/coverage/{student_id}?exam_type=` · `/weak` · `/untested` · `/recommendations` · `/progress` · `/topic/{topic_id}` | **Student only (`current_user["student_id"]`)** | `exam_type` required → coverage breakdown | — | — | **Broken for Parents** | **`KeyError`→`500` for Parent JWT** (`PAR18-GAP-01`) — use `/hermes/progress` instead |
| `GET /api/student/compare/percentile?student_id={cid}` | Linked Parent / Student self (`_authorized_student_id`) | — → `PeerComparison` | — | — | **Hardcoded mock** | Returns fixed `78.5%`, `"2000-2500"`, `10000` students (`student_dashboard_router.py:376-387`) — **never display as real** (`PAR18-GAP-03`) |
| `GET /api/ai/readiness/{student_id}` · `/analysis/mistakes/{student_id}` · `/recommend/topics/{student_id}` | Linked Parent / Student self | — → readiness / mistakes / topics | — | AI Insights (optional) | Partially implemented | Reads **in-memory** `_ECOSYSTEM_STATE`/`_STATE` (`ai_features_router.py:39-54`) — lost on restart (`PAR18-GAP-03`) |

### D.6 Hermes AI Mentor, Progress, Briefings & Entitlements (`PAR-08`, `PAR-09`, `PAR-10`, `PAR-11`, `PAR-14`)

| Method & Endpoint | Auth / Role | Entitlement Key | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/hermes/entitlements?child_id={cid}` | Linked Parent / Student self | — (returns flags) | `MentorRemoteDataSource.getEntitlements` (**Flutter drops `child_id`!**) | Reports gate, Coverage list | Both | Add `childId` param in Flutter (`PAR10-GAP-03`, `PAR14-GAP-04`) |
| `GET /api/hermes/parent/overview?child_id={cid}` | **Parent only** (`_require_parent_role`) | Basic (Free) | `MentorRemoteDataSource.getParentOverview` | Dashboard attention flags, Reports | Both | Priority topics include strong topics (`PAR11-GAP-02`) |
| `GET /api/hermes/parent/weekly?child_id={cid}&date=YYYY-MM-DD` | **Parent only** | `hermes_weekly_report` (Premium) | **Missing in Flutter** | `Weekly Report & Daily Parent Briefings` (AI Weekly) | **Web only** | Flutter missing (`PAR08-GAP-05`) |
| `GET /api/hermes/summary/{child_id}?date=&audience=parent` | Linked Parent / Student self | `hermes_daily_summary` (Premium) | `MentorRemoteDataSource.getDailySummary` | Daily Parent Briefing | Both | Auto-generates on `GET` (`PAR08-GAP-02`); `audience` dropped in Flutter (`PAR08-GAP-05`) |
| `POST /api/hermes/summary/generate/{child_id}?date=` | Linked Parent / Student self | `hermes_daily_summary` (Premium) | `MentorRemoteDataSource.generateSummary` | `Generate Fresh Briefing Now` | Both | No force-refresh (`PAR08-GAP-02`); `503` on AI outage |
| `GET /api/hermes/progress?child_id={cid}&group_by=subject` · `GET /api/hermes/topics?child_id={cid}` | Linked Parent / Student self | Free | `MentorRemoteDataSource.getProgress/getTopics` (**Flutter omits `child_id`!**) | Study Progress, AI Insights | Both | `MASTERED`+`wall_locked` contradiction (`PAR10-GAP-04`); N+1 reads (`PAR10-GAP-07`) |
| `GET /api/hermes/score-prediction?child_id={cid}` | **Student only** (`_require_student_role` → **`403` for Parent**) | `hermes_score_prediction` | Student only | Student portal | **Student-only** | Do not call from Parent app (`PAR14-GAP-02`) |
| `POST /api/hermes/chat` · `/quiz/issue` · `/quiz/submit` · `/sessions/*` | Student (chat/quiz); `/sessions/{id}/end` unchecked | `hermes_chat_daily_cap` (5 Free / 50 Premium) | Student Mentor feature | Student Hermes | Student flow | Parent can call `/sessions/{id}/end` (`STU16-GAP-07`) — do not expose in Parent UI |

### D.7 Personalized Study Schedule (`PAR-12`, shared `STU-15`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/schedule/generate` | Linked Parent / Student self | `ScheduleRequest{student_id, exam_type, ...}` → `Schedule` | `ScheduleRepository.generateSchedule` | `ScheduleGeneratePage` | Both | `MHT_CET→JEE_MAIN` (`PAR12-GAP-01`); `initialAnalyticsId` ignored (`PAR12-GAP-01`); silent fallback (`STU15-GAP-05`) |
| `GET /api/schedule/student/{student_id}?status_filter=active` · `GET /api/schedule/student/{student_id}/history?limit=10` | Linked Parent / Student self | — → active `Schedule` (`404` if none) / `{schedules: [...]}` | `ScheduleRepository.getActiveSchedule/getHistory` | `ParentScheduleViewerPage`, History | Both | `404` shown as "BACKEND UNAVAILABLE" (`PAR12-GAP-03`) |
| `GET /api/schedule/{schedule_id}` · `GET /api/schedule/progress/{schedule_id}` | Linked Parent / Student self | — → `Schedule` / `ProgressSummary` | `ScheduleRepository.getSchedule/getProgress` | Viewer, `DayDetailPage` cold open | Both | Past-exam read `500` (`STU15-GAP-04`) |
| `POST /api/schedule/{schedule_id}/regenerate` | Linked Parent / Student self | `RegenerateRequest` → new `Schedule` | `ScheduleRepository.regenerateSchedule` | `RegenerateModal` | Both | — |
| `PUT /api/schedule/{schedule_id}` · `DELETE /api/schedule/{schedule_id}` | Linked Parent / Student self | `UpdateScheduleRequest` / — | **Missing in Flutter** | Pause / Abandon / Edit | **Web only** | Mass assignment + missing `paused` (`STU15-GAP-03`); Flutter missing (`PAR12-GAP-06`) |
| `POST /api/schedule/progress/update` · `GET /api/schedule/progress/today` | Linked Parent / Student self | `DailyProgressUpdate` → day status | `ScheduleRepository.updateProgress/getToday` | `DayDetailPage` | Both | `IN_PROGRESS` partial `500` (`STU15-GAP-01`); client `update_date` (`STU15-GAP-08`) |

### D.8 Homework, Assignments & PYQ Bank (Read-Only for Parent) (`PAR-03`, `PAR-09`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/assignment/teacher/create` | **SuperAdmin only** (`require_assignment_creator`, `marks_router.py:572-576`) | `CreateAssignmentRequest` → `201` `{join_code, ...}` | **Do not call from Parent app** | Web `HomeworkBuilderPage` currently calls this → **`403` for Parents!** | **Broken for Parents** | Web Parent `Homework & Codes` uses SuperAdmin-only teacher endpoint (`PAR18-GAP-01/03` — verify UI gate in `PAR-19`) |
| `GET /api/assignment/student/id/{identifier}` | Verified principal (linked Parent / Student / creator) | Assignment ID or 6-char code → assignment details | `HomeworkRepository.getAssignment` | `HomeworkBuilderPage`, `ClassroomAnalyticsPage` | Both | — |
| `GET /api/assignment/student/id/{identifier}/analysis` | Verified principal (creator / linked) | — → `AssignmentClassroomAnalytics` | `HomeworkRepository.getAnalysis` | `ClassroomAnalyticsPage` | Both | — |
| `POST /api/assignment/student/id/{identifier}/submit` | **Student only** (`resolve_student_actor`) | `AssignmentSubmitRequest` → result | Student only | Child Homework | Student flow | Parents `403` |
| `GET /api/cpyqb/questions` · `/filter-metadata` · `/stats` | Verified principal (read) | Filters → PYQ list / metadata / stats | `PyqRepository` (Student scope) | Study material reference | Web/Flutter Student | Write/report endpoints are Student-only (`STU20-GAP-04`) |
| `GET /api/targets/heatmap?month=YYYY-MM&student_id={cid}` | Linked Parent / Student self (`resolve_acting_user`) | — → `MonthlyHeatmapResponse` | `MarksRepository.getHeatmap` | Activity heatmap | Both | Read-only OK for Parent |

### D.9 AI Hub & Admissions (`PAR-11`, `PAR-17`)

| Method & Endpoint | Auth / Role | Entitlement Key | Req → Res | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/ai-hub/rank/predict` | Verified principal (Parent → first linked child) | `ai_rank_prediction` | `{exam, rawMarks, maxMarks, ...}` (camelCase) → `RankPredictResponse` | Student Rank Predictor | Student flow | Multi-child Parent gated/metered on first child (`PAR18-GAP-05`) |
| `POST /api/ai-hub/qa/generate-similar-questions` | Verified principal (Parent → first linked child) | `ai_similar_questions` | `{questionText, ...}` → similar questions (`503` on AI outage) | Student PYQ | Student flow | Same first-child metering (`PAR18-GAP-05`) |
| `GET /api/ai-hub/colleges/cutoffs?exam=&category=&collegeId=&studentAir=` | Verified principal (no Premium gate) | Free (auth required) | camelCase query → cutoffs & eligibility | Cutoff reference | Student flow | — |
| `POST /api/ai-hub/vision/ocr` | Verified principal (no Premium gate) | Free (auth required) | multipart `image` → `OCRResponse` | Snap & Solve | Student flow | — |

### D.10 Subscription & Razorpay Payments (`PAR-14`, `PAR-15`, shared `STU-18`)

| Method & Endpoint | Auth / Role | Req → Res | Target Flutter Repository / Method | Parent Screens | Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/payment/plans` | **Public** | — → **raw list** of `SubscriptionPlan` | `PaymentRepository.getPlans` | `SubscriptionPage`, Web Billing | Both | Hardcoded plan IDs on order (`STU18-GAP-09`) |
| `GET /api/payment/subscription/{parent_id}` | Payer self (`_resolve_payer_scope`) | — → `SubscriptionStatusResponse` | **Add** `getSubscription` | Current Plan card | **Web only** | Flutter missing (`PAR15-GAP-02`); no `plan_source` (`PAR14-GAP-04`) |
| `POST /api/payment/create-order` | Payer self | `{parent_id, plan_id}` → `201 {order_id, key_id, amount, currency, ...}` | `PaymentRepository.createOrder` | Upgrade button | Both | **Flutter DTO drops `key_id`** (`STU18-GAP-02`) |
| `POST /api/payment/verify` | Order owner | `{order_id, payment_id, razorpay_signature}` → `SubscriptionDetails` | `PaymentRepository.verifyPayment` | Checkout callback | Both | Marks `failed` before ownership check (`STU18-GAP-05`); cross-account → `500` (`PAR15-GAP-05`) |
| `GET /api/payment/transactions/{parent_id}` | Payer self | — → **raw list** of `TransactionRecord` | **Add** `getTransactions` | Payment History (`PAR-15`) | **Web only** | Flutter missing (`PAR15-GAP-02`) |
| `POST /api/payment/reconcile/{order_id}` | Order owner | — → `{status, reconciled, order_status, message?}` | **Add** `reconcileOrder` | Pending order recovery | **Web only** (in-memory `pendingOrderId` only) | Doesn't mark failed orders `failed` (`PAR15-GAP-03`); Flutter missing |
| `POST /api/payment/cancel/{parent_id}` | Payer self | — → `SubscriptionDetails` | **Add** `cancelSubscription` | Cancel Renewal | **Web only** | Leaves `status="active"` & skips history (`STU18-GAP-04`) |
| `POST /api/payment/webhook` | Razorpay HMAC (`X-Razorpay-Signature`) | Raw event JSON → `{status, duplicate, outcome}` | Server-to-server (never call from app) | — | Backend | `payment.failed`/refunds ignored (`STU18-GAP-07`) |
| `GET /api/payment/subscription-history/{parent_id}` · `/api/support/tickets*` · `/api/support/faqs` | — | — | — | — | **NOT IMPLEMENTED** | Proposed only — require approval (`PAR15-GAP-04`, `PAR16-GAP-04`) |

---

## E. Shared Endpoints Used by Multiple Parent Screens

| Endpoint | Parent Screens / Controllers That Call It | Why Centralization Matters |
|---|---|---|
| `GET /api/parent/children?parent_id={uid}` | `AppShell`, `ParentPortal`, `ParentResultsViewerPage`, `ParentDashboardController`, `ParentSettingsController` (and **should** be called by Schedule pages — `PAR17-GAP-02`) | Single `ParentChildContext` cache prevents stale-child 403s, duplicate fetches, and false "No Child Linked" states |
| `GET /api/hermes/entitlements?child_id={cid}` | Reports tab, Briefings card, AI Insights card, Subscription coverage list | Must accept `childId` in Flutter (currently dropped — `PAR10-GAP-03`) so multi-child gates are accurate |
| `GET /api/payment/plans` + `GET /api/payment/subscription/{uid}` | Web Billing `SubscriptionPlansPanel`, Flutter `SubscriptionPage`, Upgrade CTAs across locked cards | Independent fetch states so a `/transactions` failure never hides plans (`PAR15-GAP-05`) |
| `GET /api/analytics/student/{cid}` | Results list, Dashboard recent scores, Study Progress, Schedule generator analytics picker | One paginated repository method with normalized `overview.*` mapping (`PAR06-GAP-01`) |
| `GET /api/schedule/student/{cid}?status_filter=active` | Dashboard today's plan, Study Schedule viewer, Study Progress (`PAR-10`) | Distinguish `404` (no active plan → Generate CTA) from network/500 (`PAR12-GAP-03`) |
| `POST /api/auth/token/refresh` | Global Dio interceptor (all repositories) | Single-flight refresh mutex to prevent parallel `401`s from rotating refresh tokens multiple times |

---

## F. Screens → API Dependency Summary

| Parent Screen (Web ↔ Flutter) | Primary APIs (in call order) | Optional / Conditional APIs |
|---|---|---|
| Login / Register / Verify / Forgot Password | `/api/auth/login/email`, `/register/simple`, `/verify/email/*`, `/verify/phone/*`, `/password/forgot`, `/password/reset` | `GET /api/onboarding/status` (post-login resume — `PAR01-GAP-05`) |
| Parent Shell & Child Switcher | `GET /api/parent/children` | `GET /api/auth/me` |
| Parent Dashboard | `GET /api/parent/children` → `GET /api/hermes/entitlements?child_id=` → `GET /api/hermes/parent/overview?child_id=` + `GET /api/parent/dashboard/{cid}` | `POST /api/hermes/summary/generate/{cid}`, `GET /api/hermes/summary/{cid}?audience=parent`, `GET /api/schedule/student/{cid}` |
| Child Linking & Profile | `GET /api/parent/children`, `POST /children/create`, `/children/link/request-otp`, `/children/link/verify-otp`, `/children/{cid}/unlink` | `GET /api/onboarding/exam/preferences?child_id=` |
| Child's Test Results | `GET /api/analytics/student/{cid}` → `GET /api/analytics/{aid}` | `GET /api/analytics/{aid}/insights`, `/weak-topics` (**not** `/api/analytics/test/{id}` stub or `/compare/percentile` mock) |
| Diagnostic Tests & Tracker | `GET /api/diagnostic-test/student/{cid}`, `GET /api/onboarding/exams/available`, `GET/PUT /api/onboarding/exam/preferences` | `POST /api/diagnostic-test/generate` (+ `/generate-async`), `POST /api/diagnostic-test/schedule` (after `PAR07-GAP-06` fix) |
| Weekly Report & Daily Parent Briefings | `GET /api/hermes/entitlements?child_id=` → `GET /api/parent/reports/weekly/{cid}` + `GET /api/hermes/summary/{cid}?audience=parent` | `GET /api/hermes/parent/weekly?child_id=` (Premium AI Weekly — **add to Flutter**), `POST /api/hermes/summary/generate/{cid}` |
| Academic Goals | `GET /api/parent/goals/{cid}` | `POST /api/parent/goals/{cid}`, `PUT /api/parent/goals/{cid}/{gid}` (after `PAR05-GAP-01` fix) |
| Study Progress & AI Insights | `GET /api/hermes/progress?child_id=&group_by=subject`, `GET /api/hermes/topics?child_id=`, `GET /api/analytics/student/{cid}`, `GET /api/schedule/student/{cid}` | `GET /api/ai/readiness/{cid}` (after persistence fix) |
| Study Schedule & Day Detail | `GET /api/schedule/student/{cid}`, `GET /api/schedule/{sid}`, `GET /api/schedule/progress/{sid}`, `GET /api/schedule/student/{cid}/history` | `POST /api/schedule/generate`, `POST /{sid}/regenerate`, `POST /progress/update`, `PUT/DELETE /{sid}` (**add to Flutter**) |
| Homework & Codes | `GET /api/assignment/student/id/{identifier}`, `GET .../analysis` | `POST /api/assignment/teacher/create` (**SuperAdmin-only — hide from Parent until Parent-create policy is defined**) |
| Subscription & Plans + Payment History | `GET /api/payment/plans`, `GET /api/payment/subscription/{uid}`, `GET /api/payment/transactions/{uid}` | `POST /create-order` → Razorpay SDK → `POST /verify`; `POST /reconcile/{oid}`; `POST /cancel/{uid}` |
| Settings, Notifications & Help | `GET/PUT /api/parent/notifications/settings`, `POST /api/auth/logout`, `/password/forgot`, `/password/reset` | Bundled FAQs + `mailto:` (no backend call) |

---

## G. Database Collections Touched per API Group

| API Group | Firestore Collections Read | Firestore Collections Written |
|---|---|---|
| Auth, Verification & Recovery | `parents`, `children`, `verification_codes`, Firebase Auth | `parents`, `verification_codes`, `refresh_tokens` / session revocation store |
| Onboarding & Preferences | `parents`, `children`, `exam_configs` / `preferences` | `children`, `preferences`, `diagnostic_tests` (on exam select) |
| Children & Dashboard | `parents`, `children`, `diagnostic_tests`, `analytics_reports`, `hermes_daily_summaries`, `hermes_sessions`, `goals` | `children`, `parents` (link/unlink) |
| Goals & Notifications | `goals`, `parent_notification_settings` | `goals`, `parent_notification_settings`, `report_schedules` |
| Diagnostic Tests | `diagnostic_tests`, `children`, `question_bank` | `diagnostic_tests`, `test_attempts` / submissions |
| Analytics & AI Insights | `analytics_reports`, `diagnostic_tests`, `hermes_micro_states`, `error_notebook` (in-memory MARKS for `/ai/*`) | `analytics_reports` (insights regeneration) |
| Hermes Briefings & Progress | `children`, `hermes_topics`, `hermes_micro_states`, `hermes_quiz_attempts`, `hermes_daily_summaries`, `subscriptions`, `plan_overrides` | `hermes_daily_summaries`, `hermes_sessions`, `ai_usage` |
| Schedules | `schedules`, `schedule_progress`, `children` | `schedules`, `schedule_progress` |
| Assignments & PYQ | `assignments`, `pyq_questions`, `daily_targets` | `pyq_reports` (Student only), `assignment_submissions` (Student only) |
| Payments & Webhooks | `subscriptions`, `subscriptions/{uid}/history`, `transactions`, `plan_overrides`, `webhook_events`, `children` | `transactions`, `subscriptions`, `subscriptions/{uid}/history`, `webhook_events` |

---

## H. Flutter Implementation Specification (No Code)

1. **Centralize authorization contract expectations (`PAR18-GAP-01`):**
   - Treat every `403` as a role/ownership failure: stop retrying, clear stale child selection if `children/{cid}.parent_id` changed, and show an explicit "Not authorized for this child" state.
   - Do not work around backend BOLA in the UI — backend fixes in `PAR18-GAP-01` are mandatory before release.
2. **Build a typed `ParentApiClient` layer over Dio (`PAR18-GAP-03/04`):**
   - Normalize both error shapes in one place: `detail is String` → message; `detail is List` → join `"{loc.last}: {msg}"`; non-JSON/network → `NETWORK_UNAVAILABLE` / `SERVER_ERROR`.
   - Keep separate DTOs for raw-list endpoints (`getChildren`, `getGoals`, `getPlans`, `getTransactions`) vs. enveloped endpoints (`getStudentTests`, `getAnalyticsHistory`, `getScheduleHistory`).
   - Keep a dedicated `SatheeAiDtos` mapper for camelCase AI Hub payloads; never pass `RankPredictRequest` without confirming which child is metered (`PAR18-GAP-05`).
3. **Close missing Flutter data-source methods (`PAR18-GAP-03`):**
   - Auth: `forgotParentPassword`, `resetParentPassword` (`PAR16-GAP-02`).
   - Payment: `getSubscription`, `getTransactions`, `reconcileOrder`, `cancelSubscription` (`PAR15-GAP-02`).
   - Hermes: `getEntitlements(childId)`, `getProgress(childId)`, `getTopics(childId)`, `getParentWeekly(childId, date)`, `getDailySummary(childId, audience: 'parent')` (`PAR08-GAP-05`, `PAR10-GAP-03`).
   - Schedule: `updateSchedule`, `deleteSchedule` (`PAR12-GAP-06`).
   - Diagnostic: `generateTestAsync` + `getGenerationStatus` for slow Gemini generations.
4. **Block stub, hardcoded & Student-only endpoints in Parent code (`PAR18-GAP-03`):**
   - Add lint/code-review rules and repository tests asserting Parent Portal **never** calls:
     - `/api/student/compare/percentile` (hardcoded `78.5%`),
     - `/api/analytics/test/{id}` (`[]` stub),
     - `/api/syllabus/coverage/*` (`KeyError`→`500` for Parents until fixed),
     - `/api/hermes/score-prediction` (Student-only `403`),
     - `/api/assignment/teacher/create` (SuperAdmin-only `403`),
     - Any MARKS `resolve_student_actor` write endpoint (`403`).
5. **Parallelize with per-section fault isolation (`PAR18-GAP-02`):**
   - On Dashboard/Reports, fetch independent sections with `Future.wait` (or Riverpod `FutureProvider`s per card) so a failing AI Weekly call (`403`/`503`) never blanks basic weekly metrics or child profile data.

---

## I. Implementation Steps

| Step | Task | Expected Output | Dependencies |
|---|---|---|---|
| **1** | **Unify backend ownership & role guards (`PAR18-GAP-01`):** Route all child-scoped reads through `authorize_student_target`; require Parent role for goal create/update & diagnostic schedule; verify `goal.child_id == child_id` in `update_goal`; fix diagnostic `get`/`start`/`submit` unconditional parent checks; replace `current_user["student_id"]` in `syllabus_coverage_router.py`; hide/guard SuperAdmin-only assignment creation from Parent UI | Zero BOLA / `KeyError`→`500` paths across Parent APIs; negative RBAC tests pass | `PAR-01`, `PAR-04`, `PAR-05`, `PAR-07` |
| **2** | **Fix stub & hardcoded endpoints (`PAR18-GAP-03`):** Implement `/api/analytics/test/{test_id}` & `/api/diagnostic-test/schedule` & `DELETE`, compute or remove `/api/student/compare/percentile` mock, persist MARKS state used by `/api/ai/*`, and align OpenAPI docstrings with real `dict` principals | Every endpoint called by Parent UI returns real persisted data | Step 1 |
| **3** | **Standardize error & role semantics (`PAR18-GAP-04`, `PAR18-GAP-05`):** Consistent `403` (unowned) vs `404` (missing) policy; `403` (not `500`) on cross-account payment verify; optional `child_id` on AI Hub requests for multi-child Parents | Predictable client error handling & correct per-child metering | Step 1, `PAR-11`, `PAR-15` |
| **4** | **Implement Flutter DTOs, repositories & interceptors (`PAR18-GAP-03/04`):** Add missing auth/payment/Hermes/schedule methods; dual-shape `422` parser; single-flight token refresh; per-section providers | All Section D "Web only" rows become "Both" with unit tests | Steps 1–3 |
| **5** | **Add API contract tests (`PAR18-GAP-06`):** Pytest RBAC/ownership matrix for every Parent endpoint + Dart mock-Dio contract tests validating real backend JSON fixtures | CI blocks envelope, casing, and role regressions | Step 4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Cross-family goal update (`PAR05-GAP-01`) | Backend API | Parent A sends `PUT /api/parent/goals/{own_childA}/{goal_of_childB}` | `403`/`404` — goal of Child B unchanged (`PAR18-GAP-01`) |
| Student mutating Parent goals (`PAR05-GAP-05`) | Backend API | Student JWT calls `POST`/`PUT /api/parent/goals/{self}` | `403 Forbidden` |
| Parent diagnostic BOLA (`PAR07-GAP-02`) | Backend API | Parent A calls `GET`/`start`/`submit`/`results` on Parent B's `test_id` (both with and without `doc.parent_id` on test doc) | Always `403` (never starts, submits, or leaks questions/answers) |
| Syllabus coverage with Parent JWT (`PAR18-GAP-01`) | Backend API | Parent JWT calls `GET /api/syllabus/coverage/{linked_child}?exam_type=JEE_MAIN` | `200` for linked child (or explicit `403` if Student-only by design — never `500 KeyError`) |
| Dual `422` vs `400` error parsing | Flutter unit | Feed real FastAPI `422` array body and `403` string body into `ApiErrorMapper` | Both produce readable messages; zero `TypeError`/`CastError` (`PAR18-GAP-04`, `PAR12-GAP-08`) |
| Raw list vs envelope parsing | Flutter contract | Mock `/children`, `/goals/{id}`, `/plans`, `/transactions/{id}` (arrays) and `/diagnostic-test/student/{id}`, `/analytics/student/{id}` (objects) | DTOs parse without assuming a wrapper |
| Stub / mock endpoints blocked in Parent UI | Code + widget test | Inspect Parent repositories & screens for `/compare/percentile`, `/analytics/test/`, `/assignment/teacher/create`, `/hermes/score-prediction` | Zero calls from Parent screens (`PAR18-GAP-03`) |
| Multi-child AI metering (`PAR18-GAP-05`) | Backend + Flutter | Parent with Child A & Child B requests AI feature for Child B | Entitlement & usage meter apply to **Child B**, not Child A |
| Section-level fault isolation | Flutter + Web widget | `/hermes/parent/weekly` → `503`, `/parent/reports/weekly/{cid}` → `200` | Basic weekly report renders; only AI Weekly card shows retry/upsell (`PAR18-GAP-02`) |
| OpenAPI → Dart contract drift | CI check | Export `/openapi.json` and validate all Section D paths, methods & required fields | Every documented Parent endpoint exists with matching method & auth |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`PAR18-GAP-01` (P1 — Fragmented ownership & role guards across Parent-facing routers cause BOLA, Student writes, and `500` crashes):**
   - **Evidence:**
     - `parent_dashboard_router.py:74-88` (`_enforce_child_ownership`) allows `token_uid == child_id` (Student self) on `POST/PUT /goals*`, and `update_goal` (`:396-397`) calls `service.update_goal(goal_id, updates)` **without checking `goal_id` belongs to `child_id`** (`PAR05-GAP-01/05`).
     - `diagnostic_test_router.py:676, 780, 1251, 1561` skip parent checks when `doc_pid` is missing; `start_test` (`:1296-1317`) and `submit_test` (`:1398`) perform **no parent ownership check** (`PAR07-GAP-02`); `schedule_test` (`:1198`) indexes `current_user['parent_id']` on an untyped `dict`.
     - `syllabus_coverage_router.py:75` reads `current_user["student_id"]` directly → `KeyError`→`500` for Parent JWTs.
     - Web Parent `Homework & Codes` create flow relies on `POST /api/assignment/teacher/create`, which is **SuperAdmin-only** (`marks_router.py:572-576`).
   - **Affected files:** `Backend/routers/{parent_dashboard_router,diagnostic_test_router,syllabus_coverage_router}.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, Flutter Parent repositories.
   - **Required fix:** Consolidate on `authorize_student_target` + explicit `require_parent_role` for Parent-owned mutations; add per-resource ownership checks.

2. **`PAR18-GAP-02` (P1 — No unified Parent child-overview contract; 6–8-call fan-out with coupled failure domains):**
   - **Evidence:** `ParentPortal.tsx:336-349` fires 6–8 parallel requests per child switch; `PAR-09`, `PAR-10`, and `PAR-11` have no dedicated Parent aggregate endpoint and stitch Hermes, Analytics, Schedule, and in-memory MARKS data with inconsistent partial-failure handling (`PAR06-GAP-04`, `PAR09-GAP-06`, `PAR10-GAP-07`, `PAR11-GAP-01`).
   - **Affected files:** `Backend/routers/parent_dashboard_router.py`, `Frontend_Website/src/pages/ParentPortal.tsx`, Flutter dashboard/reports controllers.
   - **Required fix:** Short term: per-section providers + independent error states. Longer term (with approval): `GET /api/parent/children/{child_id}/overview` aggregate read model.

3. **`PAR18-GAP-03` (P2 — Envelope/casing drift, unregistered legacy paths, hardcoded peer percentile, stub endpoints & volatile in-memory AI reads):**
   - **Evidence:** Raw arrays (`/children`, `/goals`, `/plans`, `/transactions`) vs. envelopes (`/analytics/student/{id}`, `/diagnostic-test/student/{id}`); camelCase `/api/ai-hub/*` vs. snake_case elsewhere; `GET /api/student/compare/percentile` returns hardcoded `78.5%` / `"2000-2500"` / `10000` (`student_dashboard_router.py:376-387`); `GET /api/analytics/test/{test_id}` returns `[]` (`PAR06-GAP-03`); `/diagnostic-test/schedule` & `DELETE` are stubs (`PAR07-GAP-06`); `/api/ai/readiness` & `/analysis/mistakes` read process-local `_ECOSYSTEM_STATE`/`_STATE` (`ai_features_router.py:39-54`); older docs reference unregistered `/api/parent/overview-summary`, `/api/parent/profile`, `/api/parent/preferences`, `/api/v1/parent/*`, and `/api/analytics/{id}/insights/regenerate`.
   - **Affected files:** `Backend/routers/{student_dashboard_router,analytics_router,diagnostic_test_router,ai_features_router}.py`, Flutter DTOs.
   - **Required fix:** Remove/avoid mocks & stubs, persist backing stores, document exact envelope per endpoint, and generate DTO contract fixtures from real responses.

4. **`PAR18-GAP-04` (P2 — Inconsistent HTTP status codes & error envelopes across Parent APIs):**
   - **Evidence:** Unowned resources return `403` in `/api/parent/*`, `403`/`404` in analytics & diagnostic reads, `500` in cross-account `/api/payment/verify` (`PAR15-GAP-05`), `500` `KeyError` in syllabus coverage, `422` for unsupported push toggle (`PAR13`), and `503` for AI provider outages. FastAPI `422` returns `detail: [...]` while `HTTPException` returns `detail: "..."` (causes `Map<String,String>.from` crash — `PAR12-GAP-08`).
   - **Affected files:** All Parent-facing routers; `Android_App/lib/core/network/api_error_mapper.dart`; `Frontend_Website/src/lib/api.ts`.
   - **Required fix:** Adopt one status-code policy (`401` unauthenticated, `403` authenticated-but-unowned/wrong-role, `404` nonexistent, `409` state conflict, `422` schema validation, `429` rate limit, `503` AI provider down) and normalize both error shapes client-side.

5. **`PAR18-GAP-05` (P2 — Inconsistent Parent AI gating & first-child metering on multi-child accounts):**
   - **Evidence:** `GET /api/hermes/score-prediction` blocks Parents (`_require_student_role`, `hermes_router.py:408-413, 473`), whereas `/api/ai-hub/rank/predict` and `/qa/generate-similar-questions` accept Parent JWTs but resolve `default_student_scope(principal)` (`sathee_ai_router.py:51-65`) because `RankPredictRequest` and `GenerateSimilarQuestionsRequest` carry **no `child_id`** — always gating/metering the first linked child. `/vision/ocr` and `/colleges/cutoffs` require auth but no entitlement.
   - **Affected files:** `Backend/routers/{sathee_ai_router,hermes_router}.py`, `Backend/models/marks_sathee_models.py`.
   - **Required fix:** Add optional authorized `child_id` to AI Hub requests (or restrict them to Student tokens and expose a Parent-specific child-scoped endpoint), and align product copy (`PAR14-GAP-02`).

6. **`PAR18-GAP-06` (P3 — Missing automated OpenAPI → Flutter contract tests & stale router docstrings):**
   - **Evidence:** Router docstrings type `current_user: str` while `get_current_user_testing` returns a `dict`; `payment_router.py:627-640` example omits fields and includes non-returned shapes; no CI check compares `/openapi.json` against Flutter DTOs or verifies every Parent endpoint's role matrix.
   - **Affected files:** `Backend/routers/*.py`, `Backend/tests/`, `Android_App/test/`.
   - **Required fix:** Add OpenAPI export + schema/role contract tests in CI (Step 5).

### Shared Module Gaps Referenced (Not Redefined Here)

- `PAR15-GAP-01` (P0): `payment_router.py` unimported `Any`/`Optional` crashes FastAPI on Python ≤3.13 / `python:3.12-slim`.
- `STU18-GAP-02/04/05/07/09`: Razorpay `key_id`, cancel state/history, pre-ownership failure marking, ignored `payment.failed` webhooks, hardcoded plan IDs.
- `PAR01-GAP-03/04/05`, `PAR04-GAP-02`, `PAR06-GAP-01..04`, `PAR07-GAP-02..06`, `PAR08-GAP-02/05`, `PAR10-GAP-03`, `PAR11-GAP-01`, `PAR12-GAP-01/03/06/08`, `PAR13-GAP-01/03`, `PAR16-GAP-01/02/05`, `STU15-GAP-01..05`.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Aggregate Parent Overview endpoint:** `GET /api/parent/children/{child_id}/overview?sections=dashboard,progress,briefing` could cut cold-load latency and Firestore N+1 reads (`PAR10-GAP-07`), at the cost of a larger backend response model.
- **Versioned API prefix:** If breaking envelope cleanups are planned (e.g. wrapping raw lists in `{items, total}`), introduce `/api/v2/...` or additive envelope support rather than breaking the existing Web app.
- **Generated Dart clients:** Evaluate generating typed DTOs from `/openapi.json` for the ~55 Parent endpoints once response models are stabilized.

---

## Unresolved Questions for Owner

1. **Parent Homework Creation:** Should Parents be allowed to create homework assignments (`POST /api/assignment/teacher/create` is currently SuperAdmin-only per `GAP-015`), or should the Parent Portal only **view/share** existing assignment codes and classroom analytics?
2. **Parent AI Rank / Similar Questions:** Should `POST /api/ai-hub/rank/predict` and `/qa/generate-similar-questions` accept an explicit `child_id` for Parents, or remain Student-only tools that Parents view via the child's results?
3. **Aggregate Overview Endpoint:** Do you approve adding `GET /api/parent/children/{child_id}/overview` to replace the 6–8-request fan-out, or prefer keeping granular endpoints with per-section loading?
