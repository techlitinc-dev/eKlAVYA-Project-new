# Parent Module — Implementation Plan (Dependency-Ordered Remediation & Build Roadmap)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Portal Implementation Plan (Wave-by-Wave Backend Hardening + Web Fixes + Flutter Completion + Verification) |
| **Persona** | Parent (with explicit coordination boundaries for shared Student/SuperAdmin backend files) |
| **Module ID** | `PAR-19` |
| **Priority** | **P0** (master execution sequence for all Parent modules `PAR-00`…`PAR-20`; resolves **P0 startup crash** `PAR15-GAP-01`, **P0 password-reset lockout** `PAR01-GAP-01`, and **P1 cross-family BOLA / child-management crashes** before UI work) |
| **Dependencies** | Approved `00_PARENT_OVERVIEW.md` through `18_PARENT_API_MAPPING.md`; Phase 1 `GAP_ANALYSIS.md` & `MODULE_ROADMAP.md`; `STU-15`, `STU-16`, `STU-18`, `STU-19`, `STU-20`, `STU-21`, `STU-23` (shared backend & Flutter foundations); existing `Android_App/` & `Frontend_Website/` codebases |
| **Current implementation status** | **Plan ready for review (`PAR19-GAP-01`–`03` document cross-agent coordination, policy conflicts, and unapproved dependencies).** Backend has ~55 Parent-relevant endpoints but **2 P0 blockers** (`PAR15-GAP-01`, `PAR01-GAP-01`) and multiple P1 BOLA/stub/fabricated-data defects; Web has broken production password reset (`PAR16-GAP-01`), desynchronized tabs (`PAR17-GAP-01`), and false "No Child Linked" schedule links (`PAR17-GAP-02`); Flutter has most screens but broken checkout (`STU18-GAP-02`), false forgot-password stub (`PAR16-GAP-02`), missing Payment History (`PAR15-GAP-02`), missing AI Weekly/Voice (`PAR08-GAP-05`), and pervasive dark styling |
| **Source files analysed** | Synthesizes verified findings from `PAR-00`–`PAR-18`, `STU-23`, `00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md`, `Backend/routers/`, `Backend/services/`, `Frontend_Website/src/`, `Android_App/lib/`, `Android_App/pubspec.yaml`, `firestore.rules`, `firestore.indexes.json` |

---

## B. Module Purpose & Execution Principles

- **Why this plan exists:** So another developer or AI coding agent can pick up **Wave 0, Step 0.1** and complete the entire Parent portal — backend, Web fixes, and Flutter app — in small, reviewable, verifiable increments **without repeating the audit**.
- **Non-negotiable rules:**
  1. **Backend security & data integrity first.** Never mask a backend BOLA, `500`, or fabricated metric with a Flutter/Web UI workaround.
  2. **Coordinate shared files with `STU-23` (`PAR19-GAP-01`).** `diagnostic_test_router.py`, `schedule_router.py`, `hermes_router.py`, `payment_router.py`, `verification_service.py`, `child_service.py`, and `marks_router.py` serve both personas. Land **one shared Wave 0 backend PR train** (or rebase sequentially) — never run two agents editing the same router concurrently.
  3. **Preserve working functionality & architecture.** Reuse `Android_App/` repositories, `ParentRepository`, `ScheduleRepository`, `PaymentRepository`, `GlassCard`/`GlassButton`, and canonical `/api/*` endpoints. Keep FastAPI + Firebase Auth + Firestore; do not build a parallel Firebase-only client.
  4. **No dummy data, no hardcoded stats, no weakened auth/RBAC, no bypassed payment verification, no Premium grants without verified capture.**
  5. **No destructive Firestore migrations, credential changes, pushes, or deployments without explicit owner approval.**
  6. **Isolated test environment only:** dedicated test Firebase project + Razorpay **`rzp_test_*`** keys + isolated Parent/Student fixtures.
  7. **Keep `18_PARENT_API_MAPPING.md` updated in the same PR** whenever an endpoint, DTO, or provider changes.
  8. **Scope boundary:** `/api/v1/*` modules (`/api/v1/parent/*`, Notes, Mindmaps) stay **out of the initial Parent release** until dual-auth (`GAP-01`) is resolved; push notifications stay disabled (`GAP-051`) unless scope changes.

---

## C. Pre-Implementation Setup (Do Before Wave 0 Code Changes)

| Step | Action | Expected output |
|---|---|---|
| C.1 | Create a backup branch (e.g., `backup/pre-parent-hardening`) and working branch (e.g., `feat/parent-portal-completion`) from the current approved baseline | Reversible local checkpoint; no force-push |
| C.2 | Provision an **isolated test Firebase project** (`GOOGLE_APPLICATION_CREDENTIALS` → test service account) with `firestore.rules` (`allow read, write: if false`) deployed | Zero risk to real Parent/Student data |
| C.3 | Configure backend `.env`: Python **3.12** (matches `Backend/Dockerfile`) **and** 3.14 smoke checks, `FIREBASE_API_KEY` set (to reproduce `PAR01-GAP-01`), `HERMES_MOCK=false` for live Gemini smoke tests (and `true` for honest mock tests), Razorpay **`rzp_test_*`** keys + `RAZORPAY_WEBHOOK_SECRET`, SMTP/email provider configured for OTP tests, strong `JWT_SECRET`, `TESTING_MODE=false` | Production-like auth, email, AI & payment verification |
| C.4 | Create isolated fixtures: **P1** (Free, 1 child **S1** JEE Main Free), **P2** (Premium Monthly, child **S2** NEET), **P3** (Free parent, 2 children **S3a** Free + **S3b** student-owned Premium), **P4** (Premium Yearly, 2 linked children), plus **Unlinked Student S5** (for Option B linking) | Covers Free, Premium own/inherited/student-owned, multi-child, and linking scenarios |
| C.5 | Run baseline suites to record pre-existing pass/fail counts: `cd Backend && pytest`, `cd Frontend_Website && npm test && npm run build`, `cd Android_App && flutter test && flutter analyze` | Baseline report — never claim pre-existing failures as new regressions |

---

## D. Ordered Implementation Waves

```mermaid
flowchart LR
    W0["Wave 0<br/>Backend P0/P1<br/>Security, Startup &<br/>Data Integrity"] --> W1["Wave 1<br/>Flutter Shell, Guards,<br/>DTOs & Networking"]
    W0 --> W1W["Wave 1W<br/>Web Portal URL,<br/>Child & Reset Fixes"]
    W1 --> W2["Wave 2<br/>Auth, Onboarding,<br/>Child Linking & Profile"]
    W1W --> W2
    W2 --> W3["Wave 3<br/>Dashboard, Diagnostic<br/>Scheduling & Results"]
    W3 --> W4["Wave 4<br/>Briefings, Activity,<br/>Progress & Schedule"]
    W4 --> W5["Wave 5<br/>Billing, History,<br/>Notifications, Help & UI"]
    W5 --> W6["Wave 6<br/>Full RBAC/E2E QA<br/>& Release Gate (PAR-20)"]
```

---

### WAVE 0 — Backend P0/P1 Security, Startup & Data-Integrity Blockers

- **Objective:** Eliminate startup crashes, account lockouts, cross-family BOLA, undelivered link OTPs, child edit/delete `500`s, fabricated metrics, and stub/hardcoded endpoints before either client relies on them.
- **Gap IDs addressed:** `PAR15-GAP-01`, `PAR01-GAP-01`/`04`/`06`, `PAR16-GAP-05`, `PAR05-GAP-01`/`02`/`05`/`06`, `PAR18-GAP-01`, `PAR07-GAP-02`/`06`, `PAR04-GAP-01`–`05`, `PAR02-GAP-01`/`02`, `PAR08-GAP-01`, `PAR09-GAP-01`/`04`, `STU18-GAP-04`–`07`/`09`, `PAR15-GAP-03`/`04`, `PAR06-GAP-03`, `PAR18-GAP-03`, `PAR13-GAP-01` (backend), `PAR14-GAP-02` (backend decision), plus shared `STU14-GAP-01`–`04` & `STU15-GAP-01`–`08` & `STU16-GAP-03`/`04`/`07` (coordinated with `STU-23` Wave 0).
- **Files to modify:**
  - `Backend/routers/payment_router.py`, `Backend/services/{payment_service,subscription_service}.py`, `Backend/models/payment_models.py`, `Backend/data/subscription_plans.json`
  - `Backend/routers/{login_router,verification_router,parent_dashboard_router,diagnostic_test_router,syllabus_coverage_router,exam_router,child_router,analytics_router,student_dashboard_router,ai_features_router,marks_router,hermes_router,schedule_router}.py`
  - `Backend/services/{verification_service,login_service,token_service,child_service,parent_dashboard_service,hermes_insights_service,diagnostic_test_service,cpyqb_ctg_service,rfc_notebook_assignment_service}.py`
  - `firestore.indexes.json` (additive indexes only; deploy to test project first)
- **Dependencies:** Setup C.1–C.5; owner sign-off on policy decisions in §K.1; **single coordinated backend PR train with `STU-23` Wave 0 (`PAR19-GAP-01`)**.

| Step | Implementation task | Expected output |
|---|---|---|
| 0.1 | **Fix P0 Docker/Python ≤3.13 startup crash (`PAR15-GAP-01`):** In `payment_router.py:20`, import `Any`, `Optional` (`from typing import Any, List, Optional`) and add `from __future__ import annotations`; add a CI job running `python -c "from main import app"` inside `Backend/Dockerfile` (`python:3.12-slim`) | FastAPI boots cleanly on Python 3.12 and 3.14 |
| 0.2 | **Fix P0 password-reset lockout & harden auth (`PAR01-GAP-01`, `PAR16-GAP-05`, `PAR01-GAP-04`/`06`):** In `reset_password_with_code`, update **both** `parents/{uid}.password_hash` and `auth_client.update_user(uid, password=...)` with rollback/compensation on partial failure, consume the code transactionally, and revoke all active `sessions`/refresh tokens for that `uid`; add IP/email rate limits + per-code attempt caps on login/OTP/reset (`429`); normalize unknown-email & wrong-password login to identical `401`; fix ISO `refresh_expires_at` parsing and logout after token rotation | Reset password works with `FIREBASE_API_KEY` enabled; stolen sessions die on reset; brute-force/enumeration closed |
| 0.3 | **Unify child ownership & close BOLA (`PAR18-GAP-01`, `PAR05-GAP-01`/`05`, `PAR07-GAP-02`):** Use `authorize_student_target` for all child reads; require `role == "parent"` for goal create/update & diagnostic scheduling; in `update_goal` verify the stored goal's `child_id == path child_id`; in diagnostic `get`/`metadata`/`status`/`results` resolve owner via `test.student_id → children.parent_id` (never skip when `doc_pid` is absent); enforce parent/student ownership in `start_test` and `submit_test`; replace `current_user["student_id"]` in `syllabus_coverage_router.py` | Zero cross-family goal or diagnostic access; Students cannot mutate Parent goals; coverage never `500`s on Parent JWT |
| 0.4 | **Fix child linking, create, edit & delete (`PAR04-GAP-01`–`05`):** Actually deliver Option B link OTP via `delivery_service.build_email_provider()` (supersede prior codes, 5-attempt lockout, honest `500` if SMTP unconfigured); add missing `Depends(get_current_user)` + ownership to `PUT`/`DELETE /api/onboarding/child/{id}`; define explicit soft-delete vs hard-delete cascade (disable/delete Firebase Auth user, revoke sessions, handle academic PII per DPDP); unify wizard & modal create paths; remove hardcoded `"2027-01-24"` `exam_preferences` write — write `exam_selections/{child_id}`; rollback orphaned Firebase Auth user if Firestore create fails; enforce or remove the one-child limit per owner decision | Option B linking completes end-to-end; child edit/delete return `200` with safe cascade |
| 0.5 | **Fix Parent dashboard & activity truth (`PAR02-GAP-01`/`02`, `PAR08-GAP-01`, `PAR09-GAP-01`/`04`):** Coerce string `weak_topics` safely; replace dead top-level `progress` reads with real `schedule_progress` + submitted `diagnostic_tests` + `hermes_sessions`; remove fabricated `last_active=utcnow()` (return `null`/last real event); fix `days[:5]` slicing to filter from today | Dashboard & Free weekly reports show real hours/tests/streaks without `500`s |
| 0.6 | **Fix goals, exam-select idempotency & preferences (`PAR05-GAP-02`/`06`, `PAR03-GAP-02`, `PAR13-GAP-01`/`03`):** Compute goal `current_value` from real scores/hours; make `select_exam` reuse/supersede pending diagnostic tests instead of duplicating; allow Student self-read on `GET /exam/preferences`; synchronize `notification_settings` ↔ `preferences/settings` (`email_notifications`, `push_notifications` default `false`, `422` on `push=true` everywhere); fix `GET /notifications/settings` `403`→`500`; validate `report_schedules` email & add missing Firestore index or retire orphan endpoint | Consistent preferences, idempotent exam selection, working report schedule validation |
| 0.7 | **Harden payments & ledger (`STU18-GAP-04`–`07`/`09`, `PAR15-GAP-03`/`04`, `PAR15-GAP-05`):** Check order ownership **before** `handle_payment_failure`; return `403` (not `500`) on cross-account verify; handle `payment.failed` & refund webhooks + atomic `webhook_events` claim; mark failed orders `failed` in `/reconcile`; stack remaining days on same-plan renewal transactionally; record cancellations in `subscriptions/{uid}/history`; add `updated_at` to `TransactionRecord` & unify UTC timestamps; stop silently dropping malformed ledger rows; replace hardcoded plan IDs with active catalog lookup; fix `"Save ₹2,889"` → `"Save ₹1,989"` | Secure, idempotent, auditable payment lifecycle |
| 0.8 | **Eliminate stubs, hardcoded mocks & volatile AI state (`PAR06-GAP-03`, `PAR07-GAP-06`, `PAR18-GAP-03`, `PAR18-GAP-05`):** Implement `/api/analytics/test/{test_id}` (or remove callers), `POST /diagnostic-test/schedule` & `DELETE /{test_id}`; move `/diagnostic-test/health` above `/{test_id}`; compute real peer percentiles or remove `/api/student/compare/percentile` mock; persist MARKS state used by `/api/ai/readiness` & `/analysis/mistakes`; add optional authorized `child_id` to AI Hub rank/similar requests (or make them explicitly Student-only) | Every Parent-called endpoint returns real persisted data |
| 0.9 | **Land shared `STU-23` Wave 0 dependencies used by Parent views:** Strip answer keys from `GET /diagnostic-test/{id}` (`STU-09` P0), namespace notebook buckets & disable demo seeds (`STU14-GAP-01`–`04`), fix schedule `IN_PROGRESS` `500` / `analytics_id` IDOR / `PUT` allowlist / `paused` / past-exam reads / silent Gemini fallback (`STU15-GAP-01`–`08`), fix Hermes `micro_topic_id` quiz sampling & Student-only session end (`STU16-GAP-03`/`04`/`07`) | Shared Student→Parent data pipeline is secure and durable |

- **Wave 0 testing requirements:** `pytest Backend/tests/` on Python 3.12 & 3.14 (new tests: Docker import smoke, Firebase+Firestore password reset & session revocation, cross-family goal update, diagnostic start/submit BOLA with missing `doc_pid`, Option B OTP delivery, child PUT/DELETE, string `weak_topics`, webhook `payment.failed`, reconcile failed order, `/compare/percentile` removal).
- **Wave 0 acceptance criteria:** All P0/P1 backend tests green; zero cross-family access in RBAC matrix; OpenAPI diff backward-compatible (additive fields + documented status-code fixes only).
- **Potential risks:** Auth cascade changes could lock out test users if Firebase Admin permissions are missing (verify `firebaseauth.users.update` IAM in test project); stricter `403`s may surface previously hidden UI calls to Student-only endpoints (fixed in Waves 1–5).

---

### WAVE 1 — Flutter Navigation Shell, Guards, DTOs & Networking Foundation (+ Web Router Fixes)

- **Objective:** Establish refresh-safe, role-isolated navigation and lossless API contracts on both platforms before rebuilding screens.
- **Gap IDs addressed:** `PAR17-GAP-01`–`06`, `PAR01-GAP-03` (interceptor `/verify/` strip), `PAR18-GAP-04` (dual `422` parser), `STU18-GAP-02` (`key_id`), `PAR10-GAP-03` (`child_id` on Mentor DS), `PAR08-GAP-05` (Hermes weekly/summary DTOs), `PAR12-GAP-01` (`MHT_CET` mapping, `initialAnalyticsId`), `PAR15-GAP-02` (payment DTOs), `PAR03-GAP-03` (autoDispose/session-aware controllers), `PAR16-GAP-01` (Web prod reset inputs).
- **Files to modify:**
  - `Android_App/lib/router/{routes,app_router}.dart`, new `Android_App/lib/features/parent/presentation/pages/parent_shell_page.dart`
  - `Android_App/lib/core/network/{auth_interceptor,api_error_mapper,dio_client}.dart`
  - `Android_App/lib/features/{auth,parent,mentor,schedule,payment,child}/data/...` (DTOs & data sources)
  - `Frontend_Website/src/{App.tsx,components/AppShell.tsx,pages/ParentPortal.tsx,pages/LandingAndAuth.tsx}`
- **Dependencies:** Wave 0 contract shapes confirmed (Steps 0.1–0.3, 0.7).

| Step | Implementation task | Expected output |
|---|---|---|
| 1.1 | **Fix Flutter interceptors (`PAR01-GAP-03`, `PAR18-GAP-04`):** Remove `path.contains('/verify/')` from `isPublicRoute` so `/verify/email/send` & `/verify/phone/send` carry Bearer tokens (keep `/confirm` public); restrict silent refresh to authenticated requests; normalize FastAPI `422` `detail: [...]` and `HTTPException` `detail: "..."` in `ApiErrorMapper` | Email/phone verification sends `200` instead of `401`; zero `Map<String,String>` cast crashes |
| 1.2 | **Build `ParentShellPage` & unify routes (`PAR17-GAP-03`/`05`):** Add `StatefulShellRoute.indexedStack` with 5 tabs (`Dashboard`, `Results`, `Schedule`, `Reports`, `More`); align history (`/parent/schedule/:childId/history`), optional `:childId`, and result-detail paths with Web (+ redirects); register or remove `parentChildProfileEdit`; rename `nameParentChildProfile*`; add `GoRouter.errorBuilder` | Every Parent route resolves; tab state & scroll survive switching; Android Back is predictable |
| 1.3 | **Harden Flutter guards & cold-open role (`PAR17-GAP-04`):** Guard `/auth/login-parent` & `/auth/register-parent` aliases; add validated `?redirect=` round-trip (allow only `/parent/*` & `/schedule/*`); derive `DayDetailPage.isParent` from `session.isStudent == false`; route unauthenticated `/schedule/*` to role-choice login | Deep links survive login; cold-open day view renders Parent permissions |
| 1.4 | **Fix lossy DTOs & data sources (`STU18-GAP-02`, `PAR10-GAP-03`, `PAR08-GAP-05`, `PAR12-GAP-01`, `PAR15-GAP-02`):** Add `PaymentOrderDto.keyId` (+ pass to Razorpay); add `getSubscription`, `getTransactions`, `reconcileOrder`, `cancelSubscription`; add `childId` to `getEntitlements`/`getProgress`/`getTopics`; add `getParentWeekly` & `audience='parent'` on summaries; add `forgotParentPassword`/`resetParentPassword`; add `updateSchedule`/`deleteSchedule`; preserve `MHT_CET` & `initialAnalyticsId` | Lossless parsing; Razorpay sheet opens without `--dart-define`; multi-child gates accurate |
| 1.5 | **Fix Web router, tabs & production reset (`PAR17-GAP-01`/`02`/`05`, `PAR16-GAP-01`):** Make `ParentPortal` tab clicks `navigate(canonicalPath)`; register `/parent/goals` & `/parent/settings` in `App.tsx`; replace `*` catch-all with in-shell 404; use `linkedChildren` + shared `useResolvedParentChild()` in `AppShell` & schedule pages; render reset code/password inputs on `resetMsg` (not `resetDevCode`); complete sidebar links | Web refresh/Back/sidebar work; real parents never see false "No Child Linked"; Web prod password reset completes |

- **Wave 1 testing requirements:** `flutter analyze`, route-table completeness unit tests, guard matrix tests, `ApiErrorMapper` `422`/`403` tests, Web E2E for tab↔URL & schedule child resolution.
- **Wave 1 acceptance criteria:** `flutter analyze` clean; all `AppRoutes.parent*` constants resolve; `/verify/email/send` includes Bearer; Web `/parent/goals` loads directly; Web schedule sidebar opens first linked child.

---

### WAVE 2 — Authentication, Onboarding, Child Linking & Multi-Child Context (`PAR-01`, `PAR-03`, `PAR-04`, `PAR-05`)

- **Objective:** Complete the Parent entry journey: Register/Login → Verify → Onboarding → Create/Link Child → Multi-Child Dashboard Context → Academic Profile.
- **Gap IDs addressed:** `PAR01-GAP-02`/`03`/`05`, `PAR16-GAP-01`/`02`, `PAR04-GAP-01`–`06`, `PAR03-GAP-01`/`02`/`07`, `PAR05-GAP-03`/`04`/`07`/`08`/`09`, `PAR17-GAP-03` (wizard `next`).
- **Files to modify / create:**
  - `Android_App/lib/features/parent/presentation/pages/{parent_login_page,parent_register_page,parent_forgot_password_page,verify_email_page,verify_phone_page,onboarding_preferences_page,onboarding_exam_select_page}.dart` (or `features/onboarding/...`)
  - `Android_App/lib/features/child/presentation/pages/{child_profile_create_page,child_profile_view_page,child_profile_edit_page}.dart`
  - `Android_App/lib/features/parent/presentation/providers/parent_child_context_provider.dart` (new)
  - `Frontend_Website/src/pages/{LandingAndAuth,ParentPortal}.tsx`
- **Dependencies:** Waves 0 (0.2, 0.4, 0.6) & 1.

| Step | Implementation task | Expected output |
|---|---|---|
| 2.1 | **Complete Auth & Recovery UI (`PAR01-GAP-02`/`03`/`05`, `PAR16-GAP-02`):** Replace Flutter Forgot Password stub with 2-step OTP reset; fix register → login → `/verify-email` handoff; wire Phone-OTP & Google sign-in buttons (or hide until configured); check `GET /api/onboarding/status` after login to resume incomplete wizard | Locked-out & new parents complete auth on Web & Flutter |
| 2.2 | **Centralize `ParentChildContext` (`PAR04-GAP-01`, `PAR17-GAP-02`/`04`, `PAR03-GAP-07`):** Single Riverpod provider keyed by `parentId` fetching `/api/parent/children`, validating URL `child_id`, persisting selected child per parent (session-scoped on logout), and exposing `noChildrenLinked` only when truly empty; consume in Dashboard, Results, Schedule, Reports, Goals, Settings, Child Profile | Multi-child selection stays consistent everywhere; zero `child_id=""` API calls |
| 2.3 | **Unify Child Create / Link / Edit / Delete UI (`PAR04-GAP-01`–`06`):** Replace imperative `MaterialPageRoute` edit with GoRouter route; honor `?next=onboarding_exam` after create; surface real Option B OTP states; remove silent `age=16`/`grade=11` defaults; add explicit delete-cascade confirmation copy | Onboarding wizard, Option A/B linking, edit & safe delete work end-to-end |
| 2.4 | **Build Unified Child Academic Overview (`PAR05-GAP-03`/`04`/`07`/`08`/`09`):** Single read-only `ChildAcademicOverviewPage` (exam, subjects, weightages, exam date, upcoming tests, weak/untested topics) + functional deadline picker & deterministic goal-ID handling | Parents see one coherent academic profile per child instead of scattered cards |

- **Wave 2 acceptance criteria:** New parent registers → verifies → onboards → creates or links child → lands on Dashboard; resetting password works with Firebase Auth enabled; switching Child A ↔ Child B updates every screen without stale data.

---

### WAVE 3 — Dashboard, Diagnostic Scheduling, Test Results & AI Insights (`PAR-02`, `PAR-05`, `PAR-06`, `PAR-07`, `PAR-11`)

- **Objective:** Complete the assessment loop: Dashboard → Schedule Diagnostic → Track Status → Child Takes Test → My Test Results & Analytics → AI Insights → Goals.
- **Gap IDs addressed:** `PAR00-GAP-01`, `PAR02-GAP-03`/`04`/`08`, `PAR05-GAP-06`, `PAR06-GAP-01`–`07`, `PAR07-GAP-01`/`03`/`04`/`05`/`06`/`07`, `PAR09-GAP-06`, `PAR10-GAP-08`, `PAR11-GAP-01`–`06`, `PAR18-GAP-02`.
- **Files to modify:**
  - `Android_App/lib/features/parent/presentation/{controllers/parent_dashboard_controller.dart,pages/parent_dashboard_page.dart,pages/goals_page.dart,pages/parent_results_page.dart}`
  - `Android_App/lib/features/parent/presentation/pages/{schedule_test_page,scheduled_tests_tracker_page,schedule_success_page}.dart`, `widgets/test_status_detail_sheet.dart`
  - `Android_App/lib/features/analytics/**`
  - `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/pages/parent/ParentResultsViewerPage.tsx`, `Frontend_Website/src/components/analytics/**`
- **Dependencies:** Waves 0 (0.3, 0.5, 0.8, 0.9) & 2.

| Step | Implementation task | Expected output |
|---|---|---|
| 3.1 | **Fix Dashboard & Results routing (`PAR00-GAP-01`, `PAR02-GAP-04`, `PAR07-GAP-01`):** Dashboard `View Results` → `parentResultsChildPath(childId)`; add `analytics_id` to `TestMetadata`; `TestStatusDetailSheet` opens `parentResultsDetailPath(analyticsId)` (with pending-analysis polling); replace stack-clearing `context.go` with `push` on drill-downs; make `ScheduleSuccessPage` reload by `test_id` on cold open | Completed tests always open the exact real report (no `404`); refresh/Back work |
| 3.2 | **Fix Diagnostic Availability & Tracker UX (`PAR07-GAP-03`/`04`/`05`/`07`):** Decouple Edit Preferences from locking an already-available test; align availability & question-count copy (15 vs 200) with backend; support optional availability date per owner decision; add cancel confirmation | Scheduled tests unlock at the right time with honest counts |
| 3.3 | **Fix Analytics Mapping & Remove Fabrications (`PAR06-GAP-01`/`02`/`03`/`04`, `PAR09-GAP-06`, `PAR10-GAP-08`, `PAR18-GAP-02`):** Read `overview.*` fields in Web history cards; fix 6-band percentile display; remove `|| 126` fallbacks & hardcoded `/compare/percentile` usage; distinguish `404` (no data) from network/500; make offline banners reflect real connectivity; render `visualization_data` charts; isolate per-card failures (no whole-page blank on one `503`) | Real scores, trends & charts; zero fake numbers or false offline banners |
| 3.4 | **Fix AI Insights & Goals UX (`PAR11-GAP-01`–`06`, `PAR05-GAP-02`/`07`):** Treat empty `{}` `ai_insights` as "not generated yet" (allow `/insights` fetch); filter strong topics out of priority list; render `recommendations`; unify per-test insight entitlement label; wire real goal progress & actions | Accurate, actionable AI Insights & Goals |

- **Wave 3 acceptance criteria:** Parent schedules a diagnostic → child submits → parent opens report from both Dashboard and Tracker → sees real subject/topic analytics & AI insights → creates a goal that tracks real progress.

---

### WAVE 4 — Weekly Reports, Daily Briefings, Activity, Study Progress & Schedule (`PAR-08`, `PAR-09`, `PAR-10`, `PAR-12`)

- **Objective:** Complete ongoing monitoring: `Weekly Report & Daily Parent Briefings` (Free + Premium + Voice), Activity/Streaks, Study Progress & Personalized Study Schedule.
- **Gap IDs addressed:** `PAR00-GAP-02`, `PAR08-GAP-01`–`09`, `PAR09-GAP-01`–`08`, `PAR10-GAP-01`–`08`, `PAR12-GAP-01`–`08`, `STU15-GAP-09`/`10`/`11`.
- **Files to modify:**
  - `Android_App/lib/features/parent/presentation/pages/{weekly_report_page,parent_schedule_viewer_page}.dart` (or `features/schedule/...`), `Android_App/lib/features/schedule/**`
  - `Android_App/lib/features/mentor/data/datasources/mentor_remote_data_source.dart`
  - `Frontend_Website/src/pages/ParentPortal.tsx` (Reports & Briefings tabs), `Frontend_Website/src/pages/parent/{ParentScheduleViewerPage,ScheduleGeneratePage,ScheduleHistoryPage,DayDetailPage}.tsx`
- **Dependencies:** Waves 0 (0.5, 0.9) & 3; owner decisions on TTS (`flutter_tts`), force-refresh policy, and week window (§K.1).

| Step | Implementation task | Expected output |
|---|---|---|
| 4.1 | **Entitlement-Aware Briefings (`PAR00-GAP-02`, `PAR08-GAP-04`/`05`):** Check `GET /api/hermes/entitlements?child_id=` **before** calling Premium summary/weekly endpoints; show Free users an honest Premium card with `View Plans` CTA (and unlock when child has student-owned Premium); wire **AI Weekly** (`/api/hermes/parent/weekly`) & `audience=parent` in Flutter; never dump raw `e.toString()` on `403` | Free & Premium states match backend entitlements on Web & Flutter |
| 4.2 | **Briefing Freshness, Dates & Voice (`PAR08-GAP-02`/`03`/`06`/`07`):** Add explicit force-refresh with cooldown/revision policy; use Monday–Sunday (or rolling 7-day per decision) & server IST `today_ist()` consistently; fix opposite week dates & stale child-switch race; (with approval) add `flutter_tts` `Listen` voice readout (`en`/`hi`/`mr`) with playback states | Accurate dates, on-demand refresh, working Voice Briefing |
| 4.3 | **Real Activity, Streaks & Study Progress (`PAR09-GAP-01`–`08`, `PAR10-GAP-01`–`08`):** Derive active days/streak from real learning events (exclude mere login per decision); reconcile `0%` vs mastery %; allow parent drill-down into `micro_states` (with `child_id`); resolve `MASTERED`+`wall_locked` contradiction & surface weightage; batch Firestore reads to eliminate N+1 ×3 | Truthful attendance, streaks, and topic mastery |
| 4.4 | **Schedule Lifecycle & Date Safety (`PAR12-GAP-02`–`08`):** Show `Generate Schedule` CTA on `404` (not "BACKEND UNAVAILABLE"); clear `_overriddenSchedule` on child/week change; fix `GlassProgress` 0–100 vs 0–1 scale; unify UTC/local/IST "today"; wire Pause/Abandon (`PUT`/`DELETE`) in Flutter; fix `422` dialog parsing | Full schedule lifecycle works on Web & Flutter without crashes |

- **Wave 4 acceptance criteria:** Free parent sees real weekly metrics + Upgrade CTA; Premium parent generates, listens to, and refreshes briefings for the selected child; schedule pause/resume/regenerate works after refresh.

---

### WAVE 5 — Homework, Subscription, Payment History, Profile, Notifications, Help & Light Lavender UI (`PAR-00`, `PAR-03`, `PAR-13`, `PAR-14`, `PAR-15`, `PAR-16`)

- **Objective:** Complete monetization, account self-management, support, and apply the **Light Lavender Luxury** design system consistently across every Parent screen.
- **Gap IDs addressed:** `PAR00-GAP-03`/`05`/`06`, `PAR03-GAP-01`–`07`, `PAR13-GAP-01`–`08`, `PAR14-GAP-01`–`06`, `PAR15-GAP-02`–`06`, `PAR16-GAP-02`/`03`/`04`/`06`, `STU18-GAP-01`/`02`/`03`/`08`/`09`, `GAP-06` (Play Billing), `GAP-07` (theme).
- **Files to modify / create:**
  - `Android_App/lib/core/design_system/tokens/{colors,typography,spacing,design_tokens}.dart` + shared glass widgets
  - `Android_App/lib/features/payment/**`, `Android_App/lib/features/parent/presentation/pages/{parent_settings_page,homework_builder_page,classroom_analytics_page}.dart`
  - New `Android_App/lib/features/payment/presentation/widgets/{payment_history_section,payment_transaction_detail_sheet}.dart`
  - New `Android_App/lib/features/parent/presentation/pages/{parent_help_and_support_page,edit_parent_profile_sheet}.dart`
  - `Android_App/pubspec.yaml` (only owner-approved plugins: `flutter_tts`, `url_launcher`, `package_info_plus`)
  - `Frontend_Website/src/pages/ParentPortal.tsx`, `Frontend_Website/src/components/{AppShell,subscription/SubscriptionPlansPanel}.tsx`
  - `Backend/routers/` (profile update / password change / notification dispatcher / support tickets — only if approved)
- **Dependencies:** Waves 0 (0.6, 0.7) & 1–4; owner decisions on homework policy, support email, plugins, Play Billing (§K.1).

| Step | Implementation task | Expected output |
|---|---|---|
| 5.1 | **Resolve Homework Policy (`PAR00-GAP-03`, `PAR18-GAP-01`):** If creation stays SuperAdmin-only (`GAP-015`), replace Parent `HomeworkBuilderPage` create form with **Join Code / Assignment Lookup + Child Submission & Classroom Analytics**; if Parents may create, add a dedicated Parent-authorized endpoint | Zero `403` dead-end on Homework & Codes |
| 5.2 | **Full Billing & Payment History (`STU18-GAP-02`/`03`/`08`, `PAR14-GAP-01`–`05`, `PAR15-GAP-02`–`06`):** Add status card (expiry, days left, cancel-at-period-end), per-child effective coverage via `/hermes/entitlements`, discounted 3-plan comparison (exact integer paise math, full accurate feature list, no `.take(6)`), remove "Billed every N days" & "demo account already carries Premium" copy, persist `pendingOrderId` per uid, per-row Reconcile + transaction detail sheet (copyable IDs, `error_message`, distinct `refunded` pill), Cancel Renewal with confirm; invalidate dashboard/entitlements on success; decouple Web `Promise.all`; add Settings → `Subscription & Plans` | Complete, honest Razorpay billing & ledger on Web & Flutter |
| 5.3 | **Profile, Preferences & Security (`PAR03-GAP-01`–`07`):** Add Language (`en`/`hi`/`mr`) & Teaching Involvement controls; serialize rapid toggle `PUT`s with per-key rollback; autoDispose/session-scope controllers; (with approval) add `PATCH /api/parent/profile` & `POST /api/auth/password/change` + privacy/DPDP request flow | Editable profile & race-free settings |
| 5.4 | **Honest Notifications (`PAR13-GAP-01`–`08`):** Keep Push disabled (`GAP-051`); wire real event producers/dispatcher for enabled toggles (or label unimplemented toggles honestly); wire weekly email scheduler job (SMTP) or remove orphan UI; optional in-app Notification Center if approved | Toggles reflect real delivered alerts |
| 5.5 | **Help & Support (`PAR16-GAP-03`/`04`/`06`):** Add `/parent/help` + Settings/Web entries with searchable bundled Parent FAQs & deep links; (with approved `SUPPORT_EMAIL`, `url_launcher`, `package_info_plus`) add `Email Support` + safe `Copy Diagnostics` + fallback copy dialog; optional ticket API (`PAR16-GAP-04` Step 6) | Real self-help & escalation — zero dead buttons |
| 5.6 | **Light Lavender Luxury Re-theme (`PAR00-GAP-05`/`06`, `PAR03-GAP-05`, `PAR06-GAP-08`, `PAR07-GAP-08`, `PAR08-GAP-09`, `PAR09-GAP-08`, `PAR13-GAP-07`, `PAR14-GAP-06`):** Replace `DesignTokens` neon teal/cyan, `Colors.white*`, and Tailwind `bg-slate-900/950`, `text-white`, `text-slate-100` across Parent Web & Flutter with `#F8F5FF` bg, frosted white glass (`blur(16px)`), `#30204F`/`#807394` text, lavender-purple gradient buttons, `NavigationRail` ≥900 dp | Zero dark-theme panels remain in Parent portal; WCAG AA contrast |
| 5.7 | **Play Billing policy review (`GAP-06`):** Complete product/legal review of Razorpay digital subscriptions vs. Google Play Billing before Play Store release | Documented store-compliance decision |

- **Wave 5 acceptance criteria:** Razorpay test payment unlocks Premium immediately after server verify; interrupted payment reconciles from history after app restart; every Parent screen renders in Light Lavender with zero dead Contact/Upgrade buttons.

---

### WAVE 6 — Full Regression, RBAC, Persistence & Release Gate (Handoff to `PAR-20`)

- **Objective:** Prove the entire Parent portal works end-to-end across roles, devices, network conditions, and backend restarts.
- **Dependencies:** Waves 0–5 complete.

| Step | Implementation task | Expected output |
|---|---|---|
| 6.1 | Run full `pytest` (Python 3.12 Docker + 3.14), Web `npm test` + `npm run build`, Flutter `flutter test` + `flutter analyze`, and release build (`flutter build apk --release` / `appbundle`) | 0 analyzer errors; 0 new test failures |
| 6.2 | Execute cross-role RBAC matrix (Parents P1–P4, Children S1–S5, SuperAdmin, unauthenticated, expired/revoked tokens) across every `PAR-18` endpoint | Zero cross-family or cross-role data access |
| 6.3 | Execute backend-restart & Firestore persistence verification for every Parent write path (linking, goals, prefs, diagnostic schedule, briefings, schedule edits, payment verify/reconcile/cancel) | 100% durability after restart |
| 6.4 | Execute performance checks: batched Hermes progress reads, paginated analytics/history, Dashboard parallel section loads, 60fps scroll on mid-range Android | Meets performance budgets |
| 6.5 | Update `18_PARENT_API_MAPPING.md`, `DOCUMENTATION_PROGRESS.md`, and hand off to `20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`PAR-20`) | Complete, traceable release candidate |

---

## E. Complete Gap → Wave Traceability Matrix

### E.1 Module-Level `PARxx-GAP-yy` Traceability

| Gap IDs | Priority | Summary | Wave / Step |
|---|---|---|---|
| `PAR00-GAP-01` | **P1** | Dashboard `View Results` passes `childId` as `analyticsId` | Wave 1 Step 1.4 + Wave 3 Step 3.1 |
| `PAR00-GAP-02` | **P1** | Daily Briefing hits Premium API blindly, no Upgrade CTA, no TTS | Wave 4 Steps 4.1–4.2 |
| `PAR00-GAP-03` | **P1** | Parent Homework Builder hits SuperAdmin-only create (`403`) | Wave 0 Step 0.8 + Wave 5 Step 5.1 |
| `PAR00-GAP-04` | P2 | Single-child resolution across controllers | Wave 2 Step 2.2 (`ParentChildContext`) |
| `PAR00-GAP-05` / `06` | P2 | Dark Tailwind / neon Flutter tokens | Wave 5 Step 5.6 |
| `PAR01-GAP-01` | **P0** | Password reset updates only Firestore → total lockout + sessions unrevoked | Wave 0 Step 0.2 |
| `PAR01-GAP-02` | **P1** | Flutter Forgot Password false "unsupported" stub | Wave 2 Step 2.1 |
| `PAR01-GAP-03` | **P1** | `/verify/` Bearer strip, register→verify handoff, `email_address` mismatch | Wave 1 Step 1.1 + Wave 2 Step 2.1 |
| `PAR01-GAP-04` / `06` | P1/P2 | Login/OTP enumeration & no throttle; refresh/logout edge cases | Wave 0 Step 0.2 + Wave 1 Step 1.1 |
| `PAR01-GAP-05` | P2 | Phone/Google login UI & onboarding-resume check missing | Wave 2 Step 2.1 |
| `PAR02-GAP-01`–`04` | **P1** | Dashboard `500` on string `weak_topics`, dead `progress`, drift formula, `childId` as `analyticsId` | Wave 0 Steps 0.5 + Wave 3 Step 3.1 |
| `PAR02-GAP-05`–`08` | P2/P3 | Dashboard UX/empty states, single-child link, dark styling | Wave 2 Step 2.2 + Wave 3 Step 3.3 + Wave 5 Step 5.6 |
| `PAR03-GAP-01`–`07` | P1–P3 | No profile edit API, split preference stores, stale controller, toggle race, dark theme, DPDP/password change, quick link | Wave 0 Step 0.6 + Wave 2 Step 2.2 + Wave 5 Steps 5.3/5.6 |
| `PAR04-GAP-01`–`06` | **P0/P1** | 3 create paths, Option B OTP never sent, fake `2027-01-24` exam date in wrong collection, `PUT`/`DELETE` `500` & unsafe cascade, orphaned Auth, imperative edit route | Wave 0 Step 0.4 + Wave 2 Step 2.3 |
| `PAR05-GAP-01`–`09` | **P1**/P2 | Goal BOLA, `current_value=0`, ID collision, Student writes, duplicate tests on exam select, dead deadline picker, no unified overview | Wave 0 Steps 0.3/0.6 + Wave 2 Step 2.4 + Wave 3 Step 3.4 |
| `PAR06-GAP-01`–`08` | P1/P2/P3 | Top-level vs `overview.*` keys, 6-band percentile, `/analytics/test/{id}` stub, unsorted history, false offline banner, unrendered charts, no trends, dark UI | Wave 0 Step 0.8 + Wave 3 Step 3.3 + Wave 5 Step 5.6 |
| `PAR07-GAP-01`–`08` | **P1**/P2 | `testId` as `analyticsId` `404`, diagnostic BOLA, Edit-Prefs lock, availability/count mismatch, `/schedule` & `DELETE` stubs + `/health` shadowed, tracker UX, dark UI | Wave 0 Steps 0.3/0.8 + Wave 3 Steps 3.1–3.2 |
| `PAR08-GAP-01`–`09` | **P1**/P2 | Dead weekly collections, no force-refresh, tests/hours ignored, parent-only plan check, Flutter Free-gate/AI Weekly/Voice missing, date/child-switch bugs, TTS limits, unwired cron, dark UI | Wave 0 Step 0.5 + Wave 1 Step 1.4 + Wave 4 Steps 4.1–4.2 |
| `PAR09-GAP-01`–`08` | **P1**/P2 | Fabricated `last_active`, dead `0` streak, stored streak never decays, Hermes-only flags, dead `missed_days_alert`, partial `500`, `|| 126` / dict `.map`, dark UI | Wave 0 Step 0.5 + Wave 3 Step 3.3 + Wave 4 Step 4.3 |
| `PAR10-GAP-01`–`08` | **P1**/P2 | 3 conflicting progress metrics, Hermes-only mastery, no parent drill-down / dropped `child_id`, `MASTERED`+`wall_locked`, `days[:5]` & past-exam `500`, double-count, N+1 ×3, `|| 126` | Wave 0 Steps 0.5/0.9 + Wave 1 Step 1.4 + Wave 4 Step 4.3 |
| `PAR11-GAP-01`–`06` | P1/P2 | Empty `{}` hides card, strong topics in priority list, inconsistent entitlements, no longitudinal insights, static actions, silent errors | Wave 3 Step 3.4 |
| `PAR12-GAP-01`–`08` | P1/P2 | Flutter ignores `initialAnalyticsId` & `MHT_CET→JEE_MAIN`, `404` "BACKEND UNAVAILABLE", `_overriddenSchedule` staleness, 0–100 progress scale, UTC/local "today", no Pause/Abandon, `422` crash | Wave 1 Steps 1.1/1.4 + Wave 4 Step 4.4 |
| `PAR13-GAP-01`–`08` | P1/P2/P3 | Unread toggles, orphan email-schedule + missing index, Flutter error clobber, `GET` 403→500 + toggle race, no inbox/push, Free `daily_summary` copy, dark UI, test gaps | Wave 0 Step 0.6 + Wave 5 Steps 5.3–5.4/5.6 |
| `PAR14-GAP-01`–`06` | **P1**/P2/P3 | Flutter checkout/demo copy, advertised limits contradict backend, "Billed every N days" + 1-paisa rounding, student-owned Premium invisible on Web, single-child copy & stale state, dark panels | Wave 0 Step 0.7 + Wave 5 Steps 5.2/5.6 |
| `PAR15-GAP-01` | **P0** | `payment_router.py` unimported `Any`/`Optional` crashes FastAPI on Python ≤3.13 / Docker | **Wave 0 Step 0.1 (first PR)** |
| `PAR15-GAP-02`–`06` | **P1**/P2 | Flutter history missing, stuck `pending` + lost Reconcile, schema drift/unexposed sub history, Web `Promise.all`/formatting/`500` verify, test gaps | Wave 0 Step 0.7 + Wave 1 Step 1.4 + Wave 5 Step 5.2 |
| `PAR16-GAP-01`–`06` | **P1**/P2/P3 | Web prod reset inputs hidden, Flutter false stub, no Parent Help/FAQ/About, no Parent escalation/tickets, reset rate-limit/atomicity, dark UI & test gaps | Wave 0 Step 0.2 + Wave 1 Step 1.5 + Wave 2 Step 2.1 + Wave 5 Step 5.5 |
| `PAR17-GAP-01`–`06` | **P1**/P2/P3 | Web tab URL desync, false "No Child Linked" schedule, Flutter route/wizard/`childId` defects, guard/`isParent`/return-URL gaps, missing routes/shell, test gaps | Wave 1 Steps 1.2–1.5 + Wave 2 Step 2.2 |
| `PAR18-GAP-01`–`06` | **P1**/P2/P3 | Fragmented ownership guards, 6–8-call fan-out, envelope/stub/mock drift, status/error shapes, first-child AI metering, contract test gaps | Wave 0 Steps 0.3/0.8 + Wave 1 Step 1.1 + Wave 3 Step 3.3 + Wave 6 Step 6.5 |
| `PAR19-GAP-01`–`03` | P1/P2 | Cross-persona shared-file coordination, conflicting policy decisions, unapproved plugins/endpoints | §B rule 2, §K.1 decisions, Wave 0 Step 0 gate |

### E.2 Shared Master & Student Gaps Blocking Parent (`STU-23` Coordination)

| Shared Gap IDs | Priority | Parent Impact | Coordination / Wave |
|---|---|---|---|
| `STU-09` P0 (`correct_answer` leak) | **P0** | Diagnostic integrity before Parent views results | `STU-23` Wave 0 → `PAR` Wave 0 Step 0.9 |
| `STU14-GAP-01`–`04` | **P0/P1** | Cross-student notebook leak & fake seeds pollute Parent insights | `STU-23` Wave 0 → `PAR` Wave 0 Step 0.9 |
| `STU15-GAP-01`–`11` | **P1**/P2 | Schedule `500`s, IDOR, past-exam crash, `isParent` cold-open loss | `STU-23` Wave 0/1 → `PAR` Wave 0 Step 0.9 + Wave 4 Step 4.4 |
| `STU16-GAP-03`/`04`/`07` | **P0/P1** | Off-topic mastery quizzes & Parent-accessible `/sessions/{id}/end` distort progress | `STU-23` Wave 0 → `PAR` Wave 0 Step 0.9 |
| `STU18-GAP-01`–`09` | **P1**/P2 | Shared Razorpay checkout, `key_id`, cancel, webhooks, renewal | `PAR` Wave 0 Step 0.7 + Wave 1 Step 1.4 + Wave 5 Step 5.2 |
| `STU19-GAP-01`–`06` / `GAP-051` | P1/P2 | Dead notification toggles, push disabled, `/api/v1` auth mismatch | `PAR` Wave 0 Step 0.6 + Wave 5 Step 5.4 |
| `STU20-GAP-01`–`05` / `GAP-18` | P2/P3 | Shared Help/FAQ/Ticket absence; Parent `403` on PYQ report | `PAR` Wave 5 Step 5.5 |
| `GAP-01`, `GAP-06`, `GAP-07`, `GAP-08`, `GAP-10`, `GAP-12` | P1–P3 | Dual-auth `/api/v1`, Play Billing, Light Lavender theme, Free limits, indexes, SMTP | Waves 0, 5, 6 (see §K.1) |

---

## F. API Contract Freeze & Change Control

| Change type | Endpoints affected | Backward-compatibility rule |
|---|---|---|
| **Bug-fix status codes** | `/api/auth/login/email` (`404` → `401` on unknown email), `/api/payment/verify` (`500` → `403` on cross-account), `/api/syllabus/coverage/*` (`500` → `200`/`403`), `/api/onboarding/child/{id}` `PUT`/`DELETE` (`500` → `200`), `/api/parent/notifications/settings` `GET` (`500` → `403`) | Restores secure/documented behavior; update Web & Flutter error handling in the same release |
| **Additive request fields** | `/api/ai-hub/rank/predict`, `/qa/generate-similar-questions` (`child_id?`), `/api/hermes/summary/generate/{cid}` (`force?` if approved), `/api/diagnostic-test/schedule` (`available_from?` if approved) | Optional fields with safe defaults; multi-child Parents must pass `child_id` explicitly |
| **Additive response fields** | `TestMetadata.analytics_id`, `TransactionRecord.updated_at`, `SubscriptionDetails` audit fields, `ParentDashboard` real activity timestamps | Optional/nullable fields — old clients keep working |
| **Removed mocks / stubs** | `/api/student/compare/percentile` hardcoded values, `/api/analytics/test/{id}` `[]`, `/api/diagnostic-test/schedule` & `DELETE` stubs, silent deterministic schedule fallback | Clients must stop calling mocks in the same PR; stubs return real data or explicit `501`/`503` until implemented |
| **New endpoints (approval required)** | `PATCH /api/parent/profile`, `POST /api/auth/password/change`, `GET /api/payment/subscription-history/{uid}`, `POST/GET /api/support/tickets*`, `GET /api/parent/children/{cid}/overview`, notification inbox, Parent homework create | Additive only; register in `18_PARENT_API_MAPPING.md` before client integration |
| **Behavioral policy (owner sign-off)** | Renewal day-stacking, Free "1 diagnostic test" enforcement, child delete cascade (soft vs hard), Parent homework creation, deterministic schedule fallback removal | **Do not merge** until owner decision in §K.1 is recorded |

---

## G. Firestore Data & Migration Safety Plan

1. **No automatic production migrations.** All development and QA run against the isolated test Firebase project (Setup C.2). Keep `firestore.rules` default-deny (`allow read, write: if false`).
2. **Optional existing-data repairs (require separate owner approval + dry-run report before touching real data):**
   - **`children.parent_id` backfill (`PAR14-GAP-05`):** Scan `children` docs missing `parent_id` and match against verified link records before backfilling — never guess ownership.
   - **`exam_preferences` → `exam_selections` (`PAR04-GAP-03`):** Remove/ignore the hardcoded `"2027-01-24"` date written by `create_student_account`; migrate only real parent-selected exam dates.
   - **Diagnostic tests missing `parent_id` (`PAR07-GAP-02`):** Backfill `parent_id` from `diagnostic_tests.student_id → children.parent_id` after Step 0.3 makes ownership checks independent of `doc_pid`.
   - **`transactions` timestamp normalization (`PAR15-GAP-04`):** Optionally normalize mixed naive Timestamps / ISO strings to UTC Timestamps; add `updated_at` on read fallback (`updated_at ?? completed_at ?? created_at`).
   - **Orphaned child Auth users (`PAR04-GAP-04`/`05`):** Audit Auth users with no `children` doc before any cleanup — never bulk-delete Auth users automatically.
3. **Indexes (`GAP-10`, `PAR13-GAP-01`, `PAR16-GAP-05`):** Add composite indexes to `firestore.indexes.json` for every compound query introduced or fixed (`report_schedules: parent_id + child_id`, `verification_codes: email + code_hash + type`, `pyq_reports: status + created_at`, `analytics_reports: student_id + created_at`, `notifications: recipient_id + created_at` if inbox approved) and verify in the test Firebase project first.

---

## H. PR Sizing & Definition of Done (For Developers / Coding Agents)

- **PR sizing:** One wave step (or one tightly coupled backend + Web/Flutter contract pair) per PR. Examples:
  - `PR-P00: fix(payment): import Any/Optional so FastAPI boots on Python 3.12`
  - `PR-P01: fix(auth): update Firebase Auth + revoke sessions on password reset`
  - `PR-P02: fix(parent): close goal & diagnostic cross-family BOLA`
  - `PR-P03: fix(child): deliver link OTP and repair child update/delete`
  - `PR-P04: feat(router): ParentShellPage + unified ParentChildContext + Web URL tabs`
- **Definition of Done for every PR:**
  1. Actual root cause fixed (no UI workaround masking a backend bug).
  2. Backend `pytest` (3.12 & 3.14) and/or Web/Flutter tests + `flutter analyze` pass, including new positive + negative regression tests (wrong role, other family, invalid input, offline, refresh/restart).
  3. Shared-file changes coordinated with `STU-23` / SuperAdmin docs (`PAR19-GAP-01`).
  4. `18_PARENT_API_MAPPING.md` updated if any endpoint, DTO, or provider changed.
  5. No secrets, tokens, OTPs, or real family PII in code, logs, screenshots, or docs.
  6. Browser/device verification performed where possible; otherwise explicitly marked `NOT VERIFIED` with exact manual steps.

---

## I. Master Execution Checklist

- [ ] **Setup:** Backup branch, Python 3.12 + 3.14 test envs, isolated Firebase + Razorpay test keys + SMTP, fixtures P1–P4 & S1–S5, baseline test counts (§C)
- [ ] **Wave 0:** Startup import fix, Firebase-safe password reset + throttling, unified ownership/BOLA fixes, Option B OTP delivery, child edit/delete cascade, real dashboard/weekly metrics, payment ledger/webhook hardening, stub/mock removal, shared `STU-23` P0 fixes (Steps 0.1–0.9)
- [ ] **Wave 1:** `/verify/` Bearer fix, dual `422` parser, `ParentShellPage`, unified routes & guards, `?redirect=`, lossless DTOs (`key_id`, `child_id`, payment history, AI weekly), Web tab↔URL + schedule child resolver + prod reset inputs (Steps 1.1–1.5)
- [ ] **Wave 2:** Auth/verify/onboarding-resume UI, `ParentChildContext`, unified child create/link/edit/delete, `?next=onboarding_exam`, unified Child Academic Overview (Steps 2.1–2.4)
- [ ] **Wave 3:** Dashboard & Tracker result deep links, diagnostic availability/count fixes, `overview.*` analytics mapping, mock removal, per-section fault isolation, AI Insights & Goals fixes (Steps 3.1–3.4)
- [ ] **Wave 4:** Entitlement-aware Briefings + Upgrade CTA, AI Weekly & Voice TTS, IST date & refresh fixes, real activity/streaks/mastery, schedule Pause/Abandon & `404`/progress-scale fixes (Steps 4.1–4.4)
- [ ] **Wave 5:** Homework policy UI, full Razorpay billing + Payment History + Reconcile, Profile/Language/Security, notification dispatcher/email job, Help & Support + verified contact, Light Lavender re-theme, Play Billing review (Steps 5.1–5.7)
- [ ] **Wave 6:** Full RBAC/E2E/persistence/performance regression & release handoff to `PAR-20` (Steps 6.1–6.5)

---

## J. Testing & Acceptance Criteria (Wave Gates)

| Gate | Required evidence to pass |
|---|---|
| **Gate 0 → 1** | `import main` succeeds in `python:3.12-slim` container; Firebase-enabled password reset allows login with new password & revokes old refresh tokens; cross-family goal/diagnostic tests return `403`; Option B OTP delivered via test SMTP; child `PUT`/`DELETE` return `200`; Docker + backend `pytest` green |
| **Gate 1 → 2** | `flutter analyze` clean; every `AppRoutes.parent*` resolves; `/verify/email/send` carries Bearer; `422` array errors render cleanly; Razorpay test sheet opens with backend `key_id`; Web tab clicks update URL and survive refresh; Web sidebar `Study Schedule` opens real child schedule |
| **Gate 2 → 3** | New parent registers → verifies → onboards → creates & links child on Web & Flutter; `?next=onboarding_exam` advances wizard; switching Child A ↔ B updates all screens without cross-child leakage |
| **Gate 3 → 4** | Scheduled diagnostic unlocks correctly → child submits → parent opens exact report from Dashboard & Tracker (no `404`); zero hardcoded `78.5%`/`126` stats; single-card `503` leaves rest of page intact |
| **Gate 4 → 5** | Free parent sees real weekly metrics + Upgrade CTA (student-owned Premium also unlocks); Premium parent generates & plays Voice Briefing for selected child; Pause/Resume schedule survives refresh |
| **Gate 5 → 6** | Razorpay test payment activates Premium after server verify; app restart preserves `pendingOrderId` and reconciles from Payment History; every Parent screen uses Light Lavender tokens with zero dead buttons |
| **Final Release Gate (`PAR-20`)** | 100% of `PAR-20` positive/negative/RBAC/persistence/responsive tests pass on Android device & Web production build; unverified items explicitly listed |

---

## K. Risks, Open Decisions & Recommendations

### Confirmed Planning Gaps (`PAR19-GAP-01`–`03`)

1. **`PAR19-GAP-01` (P1 — Cross-persona shared-file contention without a single Wave 0 backend PR train):**
   - **Evidence:** `payment_router.py`, `verification_service.py`, `child_service.py`, `diagnostic_test_router.py`, `schedule_router.py`, `hermes_router.py`, and `marks_router.py` are modified by both `STU-23` Wave 0 and this plan (plus SuperAdmin moderation in `PAR-18`/`STU-20`). Concurrent uncoordinated edits risk merge conflicts, duplicate fixes, or re-introduced BOLA.
   - **Mitigation:** Execute Wave 0 Steps 0.1–0.9 as **one sequenced backend PR train** (shared fixes first, Persona-specific fixes second) with the full `pytest` suite green after each PR.
2. **`PAR19-GAP-02` (P1 — Unresolved product-policy contradictions block Wave 0/5 implementation):**
   - **Evidence:** Homework creation is SuperAdmin-only (`GAP-015`) while Parent UI exposes a builder (`PAR00-GAP-03`); Free plan advertises "1 diagnostic test" while backend allows unlimited (`PAR14-GAP-02`); onboarding defaults `push_notifications: true` while settings reject `push=true` with `422` (`PAR03-GAP-02`); renewal resets `start_date=now` (`STU18-GAP-06`).
   - **Mitigation:** Record owner decisions (below) **before** starting Wave 0 Steps 0.6–0.8 and Wave 5 Step 5.1.
3. **`PAR19-GAP-03` (P2 — Full feature parity depends on unapproved plugins & additive endpoints):**
   - **Evidence:** Voice Briefing needs `flutter_tts`; Contact/About need `url_launcher` & `package_info_plus`; profile edit, password change, support tickets, subscription history, aggregate overview, and in-app notifications have no backend endpoints yet.
   - **Mitigation:** Ship bundled FAQs + honest disabled states first; add plugins/endpoints only after explicit owner approval (§K.1).

### Open Decisions Requiring Owner Input (Before the Relevant Wave)

1. **Wave 0 — Homework policy:** Keep assignment creation SuperAdmin-only (Parent app becomes code-lookup + analytics only) or allow linked Parents to create assignments for their own children?
2. **Wave 0 — Free-tier limits:** Enforce Free "1 diagnostic test" (and any monthly practice caps) on the backend, or update `subscription_plans.json` marketing copy to match actual unlimited generation (`PAR14-GAP-02`)?
3. **Wave 0 — Schedule AI fallback:** Remove silent deterministic fallback on Gemini failure (`503`/`502`, recommended) vs. label `generation_source: "deterministic_fallback"` explicitly (`STU15-GAP-05`)?
4. **Wave 0 — Child deletion:** Soft-delete (revoke login, retain anonymized academic records) vs. hard-delete cascade across Auth + sessions + child PII (`PAR04-GAP-04`)? Approve/decline one-off backfills in §G.2.
5. **Wave 0 — Renewals & multi-child billing:** Stack remaining days on same-plan renewal (`STU18-GAP-06`); confirm one Parent Premium plan covers **all** linked children (`PAR14-GAP-05`).
6. **Wave 3 — Diagnostic availability:** Optional future availability date vs. always-immediately-available once generated (`PAR07-GAP-04`).
7. **Wave 4 — Briefings & Activity:** Force-refresh overwrite vs. revision history + cooldown (`PAR08-GAP-02`); Monday–Sunday vs. rolling 7-day window; active-day definition (exclude mere login?) & streak grace (`PAR09`); does diagnostic ≥80% count as a mastery pass (`PAR10`)?
8. **Wave 5 — Plugins & Contact:** Approve `flutter_tts`, `url_launcher`, `package_info_plus`; provide verified `SUPPORT_EMAIL`; choose email-only support vs. in-app `support_tickets`; approve `PATCH /api/parent/profile` & `POST /api/auth/password/change`.
9. **Wave 5 — Store compliance:** Razorpay direct checkout vs. Google Play Billing for digital subscriptions (`GAP-06`) before public Play release.

### Key Risks & Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Fixing backend BOLA (`403`s) breaks Web/Flutter screens that silently relied on cross-role calls | Previously "working" screens show errors | Ship Wave 1 client fixes in the same release train; run full RBAC + UI smoke suite per PR |
| Updating Firebase Auth password fails after Firestore write (or vice versa) | Partial credential state | Use compensating rollback + transactional code consumption; test with `FIREBASE_API_KEY` enabled (`PAR01-GAP-01`) |
| `StatefulShellRoute` migration breaks existing Flutter widget tests | Temporary red suite | Add shared `pumpWithParentRouter` test harness in Step 1.2 |
| Live Gemini latency/cost & SMTP sandbox limits in CI | Flaky E2E | Mock HTTP/SMTP in unit/widget tests; run a small staging smoke suite with real Gemini + test SMTP |
| Unverified browser/device claims | False completion status | Follow `PAR-20` evidence rules — mark unverified flows `NOT VERIFIED` with exact manual steps |

### Recommendations

- Execute **Wave 0 Step 0.1 (`PAR15-GAP-01`) and Step 0.2 (`PAR01-GAP-01`) first** — they are P0 production blockers.
- Reuse the existing `Android_App/` and `Frontend_Website/` screens and repositories rather than rewriting from scratch.
- Keep SuperAdmin (`Phase 4`) work in its own phase, coordinating only on shared backend files (`marks_router.py` assignment policy, `superadmin_router.py` report queues).
