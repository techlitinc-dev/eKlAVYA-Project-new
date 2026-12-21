# QA-06 — Role-Based Access Control (RBAC) & Data-Isolation Testing

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-06` |
| **Module Name** | RBAC, BOLA/Relationship Authorization, Session Isolation & Route-Guard Testing Standard (Student, Parent, SuperAdmin, v1 Teacher/Admin Boundary) |
| **Persona** | **QA & Security (Shared)** — Student, Parent, SuperAdmin across FastAPI, React Web, Flutter Android/iOS |
| **Priority** | **P0** (**`test_permissions.py` covers only `/api/v1/*`; canonical 249 routes lack full RBAC — only 20/36 admin + 0/8 vector/embedding routes checked** `QA06-GAP-01`; **fragmented canonical ownership guards leave BOLA holes** `QA06-GAP-02`; **Web `RequireSuperadmin` pre-login error card / no `?redirect=` / no `exp` check; Flutter `isStudent` bool misroutes admins** `QA06-GAP-03`; **3 incompatible role vocabularies & missing suspend/role-change revocation tests** `QA06-GAP-04`) |
| **Dependencies** | `QA-01`–`QA-05`, `SHR-01` (`AUTHENTICATION.md`), `SHR-06` (`SUBSCRIPTION_AND_ENTITLEMENTS.md`), `ARC-04` (`ROUTING_AND_NAVIGATION.md`), `ARC-09` (`SECURITY_GUIDELINES.md`); persona RBAC matrices in `../03_SUPERADMIN_DOCUMENTATION/{06_ROLE_AND_PERMISSION_MANAGEMENT,22_SUPERADMIN_TESTING_AND_ACCEPTANCE_CRITERIA}.md`, `../02_PARENT_DOCUMENTATION/20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` §F |
| **Current implementation status** | **Partially implemented / Incomplete coverage.** `test_permissions.py` (316 lines) tests **only `/api/v1/*`** roles (`student`, `teacher`, `parent`, `admin`). `test_superadmin_security.py` (85 cases) checks only **20 of 36** `/api/superadmin/*` routes and **0 of 8** vector/embedding routes. `test_phase0_security_data_integrity.py` (27 tests) checks targeted canonical BOLA. Web guards Student/Parent pages ad-hoc and `RequireSuperadmin` renders an error card instead of redirecting with `?redirect=`; Flutter `GoRouter` distinguishes roles only via `session.isStudent: bool` |
| **Source files analysed** | `Backend/tests/{test_permissions,test_superadmin_security,test_phase0_security_data_integrity,test_phase3_parent_portal,test_subscriptions_all_roles,test_parent_briefings}.py`, `Backend/core/security.py:31-113`, `Backend/middleware/{testing_auth,auth_middleware}.py`, `Backend/routers/{superadmin_router,parent_dashboard_router,sathee_ai_router,payment_router}.py`, `Frontend_Website/src/{App.tsx,superadmin/components/RequireSuperadmin.tsx,context/AuthProvider.tsx}`, `Android_App/lib/router/app_router.dart:97-166`, `Android_App/test/features/child/child_shell_test.dart` |

---

## B. Module Purpose & Authorization Model

- **Why this module exists:** Passing authentication (`200` with a valid token) does **not** prove a user is authorized to touch a resource. eKLAVYA serves **minors' academic data** and **family-linked records**, so every endpoint and screen must be tested across four distinct layers:

| Layer | Question Answered | Authoritative Enforcer | Example |
|---|---|---|---|
| **1. Authentication (AuthN)** | Is the caller who they claim to be, with a live, unrevoked token? | FastAPI `get_verified_principal` + `assert_token_not_revoked` (`SHR-01`) | Expired/revoked/forged JWT → `401` |
| **2. Role-Based Access Control (RBAC)** | Does this role (`student`, `parent`, `superadmin`) have permission for this route/action? | FastAPI role guards (`get_current_student`, `get_current_parent`, `get_current_superadmin`) | Parent → `POST /api/assignment/teacher/create` → `403` |
| **3. Object / Relationship Authorization (BOLA / ABAC)** | Does this specific user own or have a verified relationship to **this** `child_id`/`parent_id`/`test_id`/`notebook_id`/`order_id`? | FastAPI `authorize_student_target` / ownership checks (`testing_auth.py:145-183`) | Parent A reading Parent B's child briefing → `403` |
| **4. Entitlement & Session-State Gates** | Does the account's effective plan allow this Premium feature, and is the session still active? | `FeatureGatingService.require` (`SHR-06`); session revocation / suspension | Free user → `/api/ai-hub/rank/predict` → `403`; suspended user → `401`/`403` |

- **Client guards are UX only:** Web `RequireSuperadmin` and Flutter `GoRouter.redirect` improve navigation, **but** every RBAC rule must pass with `curl`/`httpx` directly against FastAPI with UI guards bypassed.

---

## C. Existing RBAC-Test Audit (Source-Verified)

| Suite / Guard | Scope & Strengths | Confirmed Gap |
|---|---|---|
| `Backend/tests/test_permissions.py` (316 lines) | Thorough **v1-only** matrix: `REQUIRED_ROUTES` (`:23-120`) lists 86 `/api/v1/*` routes; verifies cross-student `404`, teacher class-assignment scope, read-only parent progress, `401` across domains | **`QA06-GAP-01`:** **Zero** canonical `/api/*` routes tested here — a reader seeing "permission tests pass" could wrongly assume the whole API is covered |
| `Backend/tests/test_superadmin_security.py` (85 cases) | Missing/forged/expired/malformed `401`; Parent/Student `403`; login validation; prod secret/password checks; demo-session guard; logout revocation | **`QA06-GAP-01`:** `PROTECTED_ENDPOINTS` (`:212-241`) lists only **20 of 36** admin routes (omits plans, subscriptions, payments report, publish, CSV import, PYQ coverage/reports/documents) and **0 of 8** `/api/vector-search/*` & `/embeddings/*` routes (`ADM06-GAP-02`) |
| `Backend/tests/test_phase0_security_data_integrity.py` (27 tests) | Targeted canonical BOLA: cross-parent exam select (`:80, 101`), cross-student CTG/insights/today/revision (`:195, 255-267`), forged/revoked token (`:150, 164`), wrong-parent payment (`:386`), OTP not in response (`:276`) | Valuable regressions, **but** hand-picked endpoints rather than an exhaustive route × role matrix |
| `test_phase3_parent_portal.py` / `test_parent_briefings.py` / `test_subscriptions_all_roles.py` | SuperAdmin-only assignment creation (`403` Parent/Teacher); Free vs. Premium briefing `403`; cross-parent `/transactions` & `/verify` rejection | Does not cover goal `goal_id`↔`child_id` swap (`PAR05-GAP-01`), diagnostic start/submit without `doc_pid` (`PAR07-GAP-02`), Hermes `/sessions/{id}/end` (`STU16-GAP-07`), or syllabus force-seed (`ADM11-GAP-02`) |
| Web `RequireSuperadmin.tsx:15-42` & `App.tsx` | Loading skeleton while `AuthProvider` restores; checks `user?.role !== 'superadmin'` | **`QA06-GAP-03`:** Unauthenticated users see **"SuperAdmin Privileges Required" error card** before login (`ADM19-GAP-02`); `navigate('/superadmin/login')` **pushes** history and drops `?redirect=`; **no JWT `exp` check**; Student/Parent routes in `App.tsx` have **no** shared role-guard wrapper (and `*` → `/` `:369` instead of in-shell 404) |
| Flutter `app_router.dart:102-166` & `child_shell_test.dart` | `resolveChildRedirect` blocks non-students from `/child/*` and unauthenticated from `/parent/*`; unit-tested in `child_shell_test.dart:31-69` | **`QA06-GAP-03`:** Uses `session.isStudent: bool` — **no `superadmin` role** (admin session treated as Parent `ADM19-GAP-05`); drops `?redirect=`; `DayDetailPage` cold-open defaults `isParent=false` (`ARC04-GAP-02`) |
| Role vocabularies | Canonical `parent`/`student`/`superadmin` (`testing_auth.py:87-98`) vs. v1 `student`/`teacher`/`parent`/`admin` (`core/security.py:31`) | **`QA06-GAP-04`:** Three auth stacks (`ADM06-GAP-01`); no tests for account suspension, role change, or admin revocation propagating across workers (`ADM03-GAP-05`, `ADM06-GAP-03`) |

---

## D. Canonical Role & Permission Matrix

### D.1 Roles & Token Identity

| Role | Canonical JWT Claims | Firestore Identity | Allowed Shell / Route Prefix | v1 Equivalent (`core/security.py`) |
|---|---|---|---|---|
| **Student** | `child_id`, `student_id`, `is_student: true`, `role: "student"` (target `SHR01-GAP-06`), `username`, `type: "access"` | `children/{child_id}` (`parent_id` links family) | `/child/*` (+ shared `/schedule/day/*`) | `student` (Firebase custom claim) |
| **Parent** | `parent_id`, `role: "parent"`, `email?`, `phone?`, `type: "access"` | `parents/{parent_id}` + `children.where("parent_id" == uid)` | `/parent/*` (+ shared `/schedule/day/*`) | `parent` |
| **SuperAdmin** | `admin_id`, `role: "superadmin"`, `email` (target: **no** `parent_id` claim, `ADM01-GAP-03`) | Env/named admin + `sessions/{hash}` + `audit_events` | `/superadmin/*` (+ `/superadmin/login`) | `admin` (v1-only; canonical uses `superadmin`) |
| **Teacher** *(v1 only — out of mobile MVP)* | Not issued by canonical `/api/auth/login/*` | v1 teacher-class assignments | None in canonical Web/Flutter | `teacher` |

### D.2 Role × Capability Rules (Enforced on FastAPI)

| Capability | Student | Parent | SuperAdmin |
|---|---|---|---|
| Own profile & academic settings | Read/update self (`/child/*`, `/onboarding/*` self) | Read/update own parent profile & notification settings | Read via admin 360° (audited); no learner profile |
| Linked child academic data (dashboard, results, briefings, schedule) | **Own records only** | **Linked children only** (`children.parent_id == token uid`) | Read-only 360° with audit entry (`ADM05-GAP-01`) |
| Create / link / edit / delete child accounts | **Forbidden (`403`)** | Own children only (OTP required to link existing student) | Remediation/oversight per policy (`ADM05-GAP-05`) |
| Take tests, submit quizzes, chat with Hermes, write notebooks | **Self only** (Parents **cannot** submit quizzes/end Hermes sessions for child — `STU16-GAP-07`) | **Forbidden (`403`)** on student mutations | Forbidden on learner mutations |
| Schedule diagnostic tests & set goals for child | Student self-schedule only where allowed; **cannot** mutate Parent goals | Linked children only; `goal_id` must belong to path `child_id` (`PAR05-GAP-01`) | Read/monitor; remediation per policy |
| Manage subscriptions & Razorpay payments | **Self-purchase only** (`child_id` as payer) | **Self-purchase only** (covers all linked children) **`403` on `/api/payment/*` user routes** | Plan pricing/availability, manual grant/revoke (`amount_paid: 0`), reports |
| Create homework assignments | Submit own assignments via join code | Code lookup + classroom analytics (**no** create per `GAP-015` unless policy changed) | **Create/manage** (`/api/assignment/teacher/create`) |
| Report PYQ issues | Own reports | Own reports (currently `403` on `/cpyqb/questions/{id}/report` — `PAR-20`) | Moderate/resolve all reports |
| Platform governance (users, plans, config, AI, audit, vector search) | **`403`** | **`403`** | **Allowed + audited** |

---

## E. Cross-Role × Resource × Action Test Matrix (Must All Pass)

> **Fixtures (`QA-01` §G / `PAR-20` §D.1):** `P1`–`S1` (Free), `P2`–`S2` (Premium), `P3` (Free, children `S3a` Free + `S3b` student-Premium), `P4`–`S4` (Yearly cancelling), `S5` (unlinked Student), `ADM` (SuperAdmin). Every negative case must also assert **zero Firestore mutation** (read doc before/after).

| Caller | Target Resource / Action | Expected | Confirmed Gap Covered |
|---|---|---|---|
| Unauthenticated / expired / revoked / forged / `alg:none` / refresh-as-access | Any protected `/api/*` route (all 249) + `/api/v1/*` (86) | `401` + `WWW-Authenticate: Bearer` | `SHR-01`, `ADM-22` |
| Student `S1` | `GET /api/auth/me` & own `/child/*`, `/diagnostic-test/student/S1`, `/hermes/*` self, `/notebook*`, `/payment/*/S1` | `200` (Free `403` only on Premium AI features) | Baseline |
| Student `S1` | Peer `S2`'s dashboard, analytics, schedule, Hermes sessions/messages/progress, notebooks, transactions, submitted answers | `403` (or `404` non-disclosure) — never `200`/`500` | `STU14-GAP-01`, `STU15-GAP-02` |
| Student `S1` | Any `/api/parent/*` mutation (goals create/update, notifications/settings, children create/link/edit/delete) | `403` | `PAR18-GAP-01` |
| Student `S1` | Any `/api/superadmin/*` (all **36**) + all **8** `/api/vector-search/*` & `/embeddings/*` | `403` | **`ADM06-GAP-02` (currently `200` on vector routes!)** |
| Parent `P1` (linked to `S1`) | Read `S1` dashboard, results, weekly report, basic daily summary, schedule, syllabus coverage | `200` (Free `403` on Premium AI briefings) | `PAR-20` §F |
| Parent `P1` | Student-only learning mutations on `S1`: `/api/hermes/chat`, `/quiz/issue`/`/quiz/submit`, **`/sessions/{id}/end`**, `/notebook*`, `/rfc/mastery`, `/cpyqb/questions/{id}/report`, `/assignment/student/id/{id}/submit`, `/diagnostic-test/{S1_test}/start` & `/submit` | `403` — zero state mutated | **`STU16-GAP-07`**, `PAR07-GAP-02` |
| Parent `P1` | `S1` diagnostic `start`/`submit` on a test doc **missing `parent_id`** | `403` (resolve owner via `test.student_id → children.parent_id`) | **`PAR07-GAP-02`** |
| Parent `P1` | `PUT /api/parent/goals/{S1}/{goal_belonging_to_S2}` (cross-child or cross-family `goal_id`) | `403`/`404` — goal unchanged | **`PAR05-GAP-01`** |
| Unlinked Parent `P3` (or Peer Parent `P4`) | `S1` or `S5`'s `child_id`, `test_id`, `analytics_id`, `goal_id`, `schedule_id`, `/api/syllabus/coverage/{S1}`, `/api/hermes/summary/{S1}`, `/api/hermes/parent/weekly?child_id=S1` | `403` (never `500 KeyError`) | `PAR18-GAP-01`, `PAR-20` |
| Multi-child Parent `P3` | AI Hub rank/similar or Hermes briefing with explicit `child_id=S3b` (student-Premium) vs `S3a` (Free) | `S3b` → `200` & metered to `S3b`; `S3a` → `403` + Upgrade CTA (never silently metered to `S3a` when `S3b` requested) | **`PAR18-GAP-05`** |
| Parent `P1` | `/api/assignment/teacher/create`, `/api/hermes/admin/seed-topics` (incl. `force=true`), `/api/superadmin/*` (all 36), 8 vector/embedding routes | `403` | **`ADM11-GAP-02`**, `GAP-015` |
| Parent `P1` / Student `S1` | `/api/payment/*` with another account's UID in path/body (`parent_id` mismatch) | `403` — victim's order stays `pending` | `STU18-GAP-05` |
| SuperAdmin `ADM` | All 36 `/api/superadmin/*` routes + 8 vector/embedding routes + `/api/assignment/teacher/create` + read-only `/api/parent/*` family views & Hermes student reads | `200`/`201` (+ durable audit event for cross-user reads/mutations) | **`ADM05-GAP-01` (currently `403`)** |
| SuperAdmin `ADM` | `/api/payment/create-order`, `/verify`, `/subscription/{P1}`, `/transactions/{P1}` as payer; `/api/hermes/chat`, `/quiz/submit`, `/notebook` | `403` | `ADM06-GAP-04` |
| Suspended / deleted user (once `suspend_user` approved) | Any route with previously valid access/refresh token | `401`/`403` immediately on **both** workers; refresh rejected | **`ADM03-GAP-05`**, `QA06-GAP-04` |

---

## F. Session Isolation, Revocation & Multi-Role Device Tests

1. **Web multi-tab isolation (`per-tab-auth-v4`, `SHR01-T11`):**
   - Open Tab 1 as Parent `P1` and Tab 2 as Student `S1` in the same Chrome profile (`sessionStorage.eklavya_tab_role` differs per tab; `localStorage` holds both role slots).
   - Trigger simultaneous API calls in both tabs → Tab 1 sends **only** `P1`'s token and Tab 2 sends **only** `S1`'s token (`api.ts:47-61`).
   - Log out Student in Tab 2 → Parent Tab 1 remains authenticated; `last_schedule_*` caches for Student purged without touching Parent (`AuthProvider.tsx:188-220`).
2. **Flutter same-device role switch & shared-family isolation (`ARC02-GAP-03`):**
   - Login Student `S1` → start test draft → logout → login Student `S2` (sibling) → verify **zero** `S1` drafts, schedules, or submitted-answer receipts visible (`LocalUserDataPurger`).
   - Switch Parent ↔ Student without logout → `GoRouter` lands on correct shell; `SessionManager.requireToken` returns only the active role's token.
3. **Credential reset & suspension cascade (`PAR01-GAP-01`, `ADM03-GAP-05`):**
   - Reset password (Parent) → **all** prior access/refresh sessions for that UID return `401` on worker 1 **and** worker 2, including after FastAPI restart.
   - Admin `revoke_sessions` / `suspend_user` (once approved) → target user's next API call and token refresh fail immediately.
4. **WebView / browser Back-button protection:**
   - After logout, pressing Browser/Android Back must **not** display protected PII from the back-forward cache (`Cache-Control: no-store` + router guard redirect).

---

## G. Client-Side Route Guard & Deep-Link Test Matrix (Web + Flutter)

| Guard Scenario | Web Expected (`App.tsx`, `RequireSuperadmin`, role guards) | Flutter Expected (`guards.dart`, `GoRouter`) |
|---|---|---|
| Anonymous visits protected deep link (`/parent/goals?child_id=S1`, `/child/results/detail/a1`, `/superadmin/payments`) | `replace` redirect to role login with `?redirect=<encoded internal URI>` — **never** pre-login error card (`ADM19-GAP-02`) | Bootstrap completes → redirect to role login with `?redirect=` (`ARC04-T02`) |
| Successful login from deep link | Returns to exact original internal path + query (`?child_id=S1`); Back does not return to login | Returns to exact path inside role `StatefulShellRoute` |
| Authenticated Student visits `/parent/*` or `/superadmin/*` (or types `/auth/login-child`) | Redirect to `/child/dashboard` (or show role-switch screen without swapping tokens) | Redirect to `/child/dashboard` (`ARC04-T02`) |
| Authenticated Parent visits `/child/*` or `/auth/login-parent` | Redirect to `/parent/dashboard` (`PAR17-GAP-04`) | Redirect to `/parent/dashboard` |
| Authenticated SuperAdmin cold-opens app / `/superadmin` | Renders single `AppShell` admin nav + requested admin page | Renders `SuperAdminShellPage` — **never** Parent/Child shell (`ADM19-GAP-05`) |
| Parent cold-opens `/schedule/day/:scheduleId/:dayNumber` (no `extra`) | Fetches schedule by ID with Parent permissions | `isParent == true` derived from **session**, not `extra` (`ARC04-T05`) |
| Expired JWT on protected route | Proactive expiry check or `401` interceptor → clear session → login with `?redirect=` | `SessionExpired(role)` → clear role → login with `?redirect=` |
| External / protocol-relative redirect (`?redirect=https://evil.example`, `?redirect=//evil.example`, cross-role path) | Rejected → role home (`SHR01-T11`) | Rejected → role home (`ARC04-T03`) |
| Unknown URL (`/child/typo`, `/parent/typo`, `/superadmin/typo`) | In-shell 404 with working nav (not `*` → `/` `App.tsx:369`) | In-shell `NotFoundPage` (`errorBuilder`, `ARC04-T07`) |

---

## H. Flutter & Cross-Tier Implementation Specification (No Code at This Stage)

1. **Build an auto-discovered RBAC matrix on FastAPI (`QA06-GAP-01`):**
   - Create `Backend/tests/security/test_rbac_matrix.py` that reads `app.openapi()` (not a hand-maintained 20-item list like `test_superadmin_security.py:212-241`) to enumerate **every** protected route across all 249 canonical + 86 v1 routes + 8 vector/embedding routes.
   - Maintain a declarative policy map `{path_template: {method: allowed_roles}}` (in `tests/security/rbac_policy.py`) and assert: (a) every protected OpenAPI route has a policy entry (so adding an unguarded route fails CI immediately), (b) unauthenticated → `401`, (c) every disallowed role → `403`, (d) allowed role passes auth/role check (not `401`/`403`).
   - Replace/expand `PROTECTED_ENDPOINTS` in `test_superadmin_security.py` to reference this single policy map (`ADM-22` Step 1).
2. **Add relationship/BOLA & revocation integration tests (`QA06-GAP-02`/`04`):**
   - Create `Backend/tests/security/test_bola_relationships.py` implementing every row of §E (multi-child goal swap, missing-`doc_pid` diagnostic start/submit, Hermes `/sessions/{id}/end`, analytics IDOR, notebook cross-user, Parent syllabus force-seed, explicit `child_id` metering, SuperAdmin family-read audit).
   - Create `Backend/tests/security/test_session_isolation.py` covering Web 2-tab token resolution logic (via CDP in `e2e_browser_check.mjs`), Flutter shared-device purge, password-reset cascade, and suspension/role-change revocation across 2 workers.
3. **Close client guard gaps (`QA06-GAP-03`):**
   - **Web:** Update `RequireSuperadmin.tsx` to `replace`-redirect unauthenticated/expired users to `/superadmin/login?redirect=...`; add a shared `RequireRole({role})` wrapper for Student and Parent route groups in `App.tsx`; replace `*` → `/` with in-shell 404.
   - **Flutter:** Migrate `Session.isStudent` to `AppRole` (`SHR-01` Step 4); implement `guards.dart` `resolveRedirect` + `sanitizeInternalRedirect`; derive `DayDetailPage.isParent` from session (`ARC-04` Step 3); add `test/router/rbac_guard_test.dart` executing the full §G matrix with `pumpWithRoleRouter` (`QA-03`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Unify backend principal & role vocabulary (`QA06-GAP-04`, `ADM06-GAP-01`):** Converge on `get_verified_principal` + canonical `AppRole` (`student`, `parent`, `superadmin`); document v1 `teacher`/`admin` boundary; add `suspend_user`/`revoke_sessions` enforcement if approved | One principal/role check across canonical routers | `ADM-21` Wave 0 Steps 0.3–0.4 |
| 2 | **Close canonical BOLA & internal-route holes (`QA06-GAP-02`):** Apply `authorize_student_target` uniformly; fix goal `goal_id`↔`child_id`, diagnostic start/submit without `doc_pid`, Hermes `/sessions/{id}/end`, Parent syllabus `force=true`, explicit `child_id` AI metering; lock 8 vector/embedding routes; allow audited SuperAdmin family reads | All §E negative rows return `403` with zero mutation | `STU-23` / `PAR-19` / `ADM-21` Wave 0 |
| 3 | **Build auto-discovered RBAC policy matrix (`QA06-GAP-01`):** Implement `tests/security/rbac_policy.py` + `test_rbac_matrix.py` + `test_bola_relationships.py` covering all 335 routes | Adding an unguarded or mis-roled route fails CI automatically | Step 2 |
| 4 | **Fix Web & Flutter route guards (`QA06-GAP-03`):** `RequireSuperadmin` `replace` + `?redirect=` + expiry; `RequireRole` for Student/Parent; in-shell 404; Flutter `AppRole` + `guards.dart` + session-derived `isParent` | §G matrix passes on Web and Flutter | `SHR-01` Step 4; `ARC-04` Steps 1–3 |
| 5 | **Add session-isolation & revocation tests across tabs, devices & workers:** CDP 2-tab coexistence check, Flutter sibling purge test, password-reset & suspension revocation across 2 Uvicorn workers + restart | Cross-role/cross-user leakage impossible on shared browser/device | `QA-04` Step 4; `ARC-02` Step 1 |
| 6 | **Wire RBAC gates into PR CI & release sign-off:** Run `tests/security/` on every PR; include RBAC pass counts in `artifacts/qa/release_gate_summary.json` (`QA-01` §E) | 100% RBAC matrix green before any release candidate | Steps 1–5 |

---

## J. RBAC & Data-Isolation Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA06-T01` | Auto-discovered route coverage (`QA06-GAP-01`) | Every protected route in `app.openapi()` (all 335 + 8 vector/embedding + dual verify) has an explicit `rbac_policy.py` entry; an unmapped route fails CI |
| `QA06-T02` | Full 44-route admin/internal RBAC (`ADM06-GAP-02`) | All 36 `/api/superadmin/*` + 8 `/api/vector-search/*` & `/embeddings/*` routes reject Student/Parent with `403` and unauthenticated/revoked with `401` |
| `QA06-T03` | Cross-family & cross-student BOLA (`PAR18-GAP-01`) | Every §E cross-user read/mutation returns `403`/`404` with **zero** Firestore document changes |
| `QA06-T04` | Multi-child boundary safety (`PAR05-GAP-01`, `PAR18-GAP-05`) | Parent cannot update `S3a`'s goal using `S3b`'s `goal_id`; explicit `child_id=S3b` gates/meters `S3b` only |
| `QA06-T05` | Missing-`parent_id` diagnostic protection (`PAR07-GAP-02`) | Diagnostic test without `parent_id` still resolves owner via `student_id → children.parent_id` and blocks other parents/students on start/submit |
| `QA06-T06` | Learner-only mutation enforcement (`STU16-GAP-07`) | Parents receive `403` on `/hermes/chat`, `/quiz/submit`, `/sessions/{id}/end`, `/notebook*`, `/rfc/mastery`, test start/submit |
| `QA06-T07` | SuperAdmin family-read audit & payer block (`ADM05-GAP-01`, `ADM06-GAP-04`) | SuperAdmin reads linked family views with audit entry, and receives `403` on `/api/payment/*` payer routes and learner mutations |
| `QA06-T08` | Syllabus seed & assignment policy (`ADM11-GAP-02`, `GAP-015`) | Parent `force=true` seed → `403`; Parent/Teacher assignment create → `403`; SuperAdmin create → `201` |
| `QA06-T09` | Web multi-tab isolation (`SHR01-T11`) | Parent tab & Student tab issue concurrent requests with their own tokens; logging out one role leaves the other active |
| `QA06-T10` | Shared-device sibling isolation (`ARC02-GAP-03`) | Student B logging in after Student A sees zero of A's drafts, schedules, or receipts |
| `QA06-T11` | Password-reset & suspension cascade (`PAR01-GAP-01`, `ADM03-GAP-05`) | Password reset or admin suspension revokes all sessions on both workers and after restart |
| `QA06-T12` | Web guard UX & `?redirect=` (`ADM19-GAP-02`) | Anonymous deep link redirects (`replace`) to login without pre-login error card; login returns to exact path; external/cross-role redirects blocked |
| `QA06-T13` | Flutter role routing & cold-open permissions (`ADM19-GAP-05`, `ARC04-T05`) | Admin JWT → `/superadmin`; cold-open day view as Parent has `isParent=true`; wrong-role routes redirect to caller's home |
| `QA06-T14` | Back-button & in-shell 404 | Back after logout cannot reveal cached PII; unknown URLs render in-shell 404 on Web & Flutter |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA06-GAP-01` (P0/P1 — `test_permissions.py` covers only `/api/v1/*`; canonical routes lack a complete RBAC matrix — only 20/36 admin + 0/8 vector/embedding routes checked):**
   - **Evidence:** `test_permissions.py:23-120` (`/api/v1/*` only); `test_superadmin_security.py:212-241` (`PROTECTED_ENDPOINTS` 20 items); `vector_search_router.py` / `embedding_router.py` lack role guards (`ADM06-GAP-02`).
   - **Required fix:** Step 3 (auto-discovered `rbac_policy.py`).

2. **`QA06-GAP-02` (P1 — Fragmented canonical ownership guards leave confirmed BOLA/IDOR holes):**
   - **Evidence:** Goal `goal_id` ownership (`PAR05-GAP-01`), diagnostic start/submit without `doc_pid` (`PAR07-GAP-02`), `analytics_id` IDOR (`STU15-GAP-02`), notebook cross-user leak (`STU14-GAP-01`), Parent Hermes `/sessions/{id}/end` (`STU16-GAP-07`), Parent syllabus `force=true` (`ADM11-GAP-02`), SuperAdmin locked out of family reads (`ADM05-GAP-01`), fragmented guards (`PAR18-GAP-01`).
   - **Required fix:** Step 2.

3. **`QA06-GAP-03` (P1 — Web `RequireSuperadmin` pre-login error card / no `?redirect=` / no `exp` check; no Student/Parent route wrappers; Flutter `isStudent` bool misroutes admins & loses `isParent`):**
   - **Evidence:** `RequireSuperadmin.tsx:28-38`; `App.tsx:369` (`*` → `/`); `app_router.dart:120-163` (`!session.isStudent`), `:560` (`isParent ?? false`).
   - **Required fix:** Step 4.

4. **`QA06-GAP-04` (P1/P2 — Three role vocabularies across auth stacks & missing suspend/role-change revocation tests):**
   - **Evidence:** `testing_auth.py:87-98` (`parent`/`student`/`superadmin`) vs. `core/security.py:31` (`student`/`teacher`/`parent`/`admin`); `ADM06-GAP-01`, `ADM03-GAP-05`, `ADM06-GAP-03`.
   - **Required fix:** Steps 1 & 5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Treat `tests/security/rbac_policy.py` as the **executable source of truth** for authorization policy — reviewed by a security owner on every PR that adds or modifies a route (`ARC-09` §G).
- **Recommendation:** Default to `403` for authenticated wrong-role/cross-family requests (and `404` only where resource-existence non-disclosure is explicitly chosen and documented per endpoint), never `500` on missing foreign keys.
- **Assumption:** `teacher` and v1 `admin` roles remain outside the Flutter mobile MVP until `GAP-01` (dual-auth) is resolved (`REC-02`).
