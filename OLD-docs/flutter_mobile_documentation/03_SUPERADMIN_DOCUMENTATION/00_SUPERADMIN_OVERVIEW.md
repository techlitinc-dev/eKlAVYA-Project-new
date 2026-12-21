# SuperAdmin Module — Overview, Persona Boundary & Portal Map

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | SuperAdmin Portal Overview (Persona Boundary, Governance Model, Endpoint Surface & Module Map) |
| **Persona** | SuperAdmin (`role: "superadmin"`, JWT `admin_id: "superadmin_root"`, env-provisioned credentials — `Backend/routers/superadmin_router.py:39-95`, `:610-650`) |
| **Module ID** | `ADM-00` (canonical per `00_MASTER_DOCUMENTATION/MODULE_ROADMAP.md:93-115`; earlier `SA-xx` cross-references in `PAR-*` docs map to `ADM-xx` — e.g. `SA-09` → `ADM-09`, `SA-18` → `ADM-18`) |
| **Priority** | **P0** (foundation for all SuperAdmin modules `ADM-00`…`ADM-22`; **zero SuperAdmin support exists in Flutter** `ADM00-GAP-01`; **System Config is dead & per-worker stale** `ADM00-GAP-02`; **P1 auth hardening & CMS durability gaps** `ADM00-GAP-03`/`04`) |
| **Dependencies** | Phase 1 Master Docs (`PERSONA_OVERVIEW.md`, `AUTHENTICATION_AND_AUTHORIZATION.md`, `DATABASE_OVERVIEW.md`, `GAP_ANALYSIS.md`); Phase 2 `STU-07`, `STU-14`, `STU-16`, `STU-17`, `STU-18`, `STU-20` (PYQ, flashcards, cutoffs, reports moderation); Phase 3 `PAR-05`, `PAR-13`, `PAR-14`, `PAR-15`, `PAR-18` (plan overrides, homework creation `GAP-015`, payments) |
| **Current implementation status** | **Backend:** 36 endpoints under `/api/superadmin/*` (`superadmin_router.py`, 1,970 lines) guarded by `get_current_superadmin` (HS256 JWT + Firestore `sessions` revocation + `role == "superadmin"`), **but** `/login` has no rate limit/MFA and defaults to insecure dev credentials when `ENVIRONMENT` is unset (`ADM00-GAP-04`); **System Config is never read by any service** (`ADM00-GAP-02`); PYQ/college CMS writes to local JSON per worker, `/assessments` reads in-memory state, and `/overview` audit logs read per-worker memory (`ADM00-GAP-03`) · **Web:** Nested `/superadmin/*` portal (`RequireSuperadmin` → `AppShell` → `SuperadminPanel` → 11 pages) works against the API, **but `SuperAdminPortal.tsx` (939 lines) is dead code**, `superadmin/api.ts` wraps only 25/36 endpoints (`ADM00-GAP-05`), a "1-Click Demo Seed" button hits `/demo-session` (`ADM00-GAP-06`), and dark amber/`slate-900` styling remains (`ADM00-GAP-07`) · **Flutter:** **Not implemented** — no `features/superadmin/`, no `/superadmin/*` routes, and `Session` cannot represent an admin principal (requires `refreshToken`, boolean `isStudent` only) (`ADM00-GAP-01`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (all 36 endpoints, `:37-262`, `:600-1970`), `Backend/middleware/auth_middleware.py` (`:229-274+`), `Backend/services/token_service.py` (`:175-200+`), `Backend/services/{cpyqb_ctg_service,rfc_notebook_assignment_service,feature_gating_service}.py`, `Frontend_Website/src/App.tsx` (`:59-100`, `:341-369`), `Frontend_Website/src/superadmin/{api.ts,types.ts,localAudit.ts,components/*.tsx,pages/*.tsx,pages/monitoring/*.tsx}`, `Frontend_Website/src/pages/SuperAdminPortal.tsx` (`:1-45`), `Android_App/lib/core/session/session.dart`, `Android_App/lib/router/{routes,app_router}.dart`, `Backend/tests/{test_phase4_superadmin,test_superadmin_security}.py` |

---

## B. Module Purpose

- **Why it exists:** Defines the **SuperAdmin persona contract** — platform-wide governance, user & subscription administration, plan pricing, payment/revenue oversight, content/question CMS, AI configuration, live operational monitoring, audit logging, and issue moderation — and maps the 23 SuperAdmin modules (`ADM-00`…`ADM-22`) across FastAPI, React web, and Flutter.
- **Problem it solves:** Prevents unauthorized privilege escalation (Student/Parent → SuperAdmin), destructive unconfirmed admin mutations, fabricated telemetry, cross-worker config drift, and building Flutter screens against dead, stubbed, or non-durable admin endpoints.
- **Who uses it:** Platform operators / administrators managing eKLAVYA users, plans, content, assessments, and system health.
- **Expected outcome:** An authenticated SuperAdmin can log in securely, monitor real platform KPIs and dependency health, manage users/subscriptions/plans, curate PYQs/flashcards/cutoffs, review assessments and AI results, inspect audit trails, and resolve reported issues — on Web today and Flutter after Phase 4 implementation.

---

## C. Existing Application Analysis

### C.1 SuperAdmin Authentication & Authorization Model (Verified in Source)

| Concern | Actual Implementation (Verified) | Security / Architecture Implication |
|---|---|---|
| Credential store | Environment variables only: `SUPERADMIN_EMAIL` (default `admin@eklavya.ai`), `SUPERADMIN_ALLOWED_EMAILS`, `SUPERADMIN_PASSWORD_HASH` (bcrypt), or dev-only `SUPERADMIN_PASSWORD` (`superadmin_router.py:39-95`) | **No Firestore admin user collection**, no in-app admin invite/role editor, no self-service password rotation (`SuperAdminLogin.tsx:195-214` states recovery unavailable) |
| Production guard | When `ENVIRONMENT == "production"`, `SUPERADMIN_PASSWORD_HASH` must be set and cannot equal `DEV_DEFAULT_SUPERADMIN_HASH` (`:70-84`) | **If `ENVIRONMENT` is unset**, it defaults to `"development"` (`:70`, `:698`), enabling the known dev hash (`SuperAdmin123!`) and `/demo-session` (`ADM00-GAP-04`) |
| Token issuance | `POST /api/superadmin/login` → `token_service.generate_superadmin_access_token(admin_id="superadmin_root", email, name)` (`:622-626`; `token_service.py:175-200`) | **24h JWT**, shared `admin_id="superadmin_root"` for all admins, **no `refresh_token`** returned |
| Session revocation | `_register_active_session_token` writes `sessions/{token_hash[:32]}` (`revoked: false`, `expires_at: now + 7d`, `:245-261`); `POST /logout` sets `revoked: true` (`:653-685`) | `get_current_superadmin` (`auth_middleware.py:229-274+`) verifies signature, expiry, revocation, and `role == "superadmin"` (`401` missing/expired/invalid/revoked; `403` valid Parent/Student token) |
| Login throttling / MFA | **None** on `/api/superadmin/login` (`:610-650`) | Bcrypt (cost 12) per attempt without IP/email rate limiting → brute-force & CPU-exhaustion risk; no MFA (`ADM00-GAP-04`) |
| Web route guard | `RequireSuperadmin.tsx:28` checks `user?.role === 'superadmin'`; `AppShell.tsx:72-86` requires `superadminSession` | Client guard is UX only; backend `get_current_superadmin` is the real enforcement. No proactive JWT-expiry check in `RequireSuperadmin` |
| Flutter session model | `Session` (`session.dart:8-37`) has `required String refreshToken` and `bool isStudent`; `app_router.dart:125` treats `!isStudent` as Parent | **Cannot represent a SuperAdmin session** without adding `Role.superadmin` / nullable `refreshToken` (`ADM00-GAP-01`) |

### C.2 Complete Backend Endpoint Surface (36 Endpoints, Verified via AST)

All paths below are prefixed with `/api/superadmin`. Every endpoint except `POST /login`, `POST /demo-session`, and `GET /public-stats` requires `Depends(get_current_superadmin)`.

| Group | Method & Path (under `/api/superadmin`) | Handler (`superadmin_router.py`) | Backing Store | Web Client (`superadmin/api.ts` / pages) | Flutter |
|---|---|---|---|---|---|
| Auth | `POST /login` | `superadmin_login` (`:611`) | Env + `sessions` + `audit_events` | `loginSuperAdmin` (`api.ts:56`) | **Missing** |
| Auth | `POST /logout` | `superadmin_logout` (`:654`) | `sessions` (`revoked: true`) | **Not in `api.ts`** (LogoutButton calls `/auth/logout`? verify in `ADM-01`) | **Missing** |
| Demo | `POST /demo-session` | `create_demo_session` (`:689`) | Seeds demo parent/student/sub/topics (non-prod only) | Called ad-hoc in `SuperAdminDashboard.tsx:111` | **Missing** |
| Telemetry | `GET /overview` | `get_superadmin_overview` (`:738`) | Firestore + JSON + **in-memory audit cache** (`:806, :845`) | `getOverview` (`api.ts:64`) | **Missing** |
| Telemetry | `GET /public-stats` | `get_public_platform_stats` (`:850`) | Public aggregate counts | **Not in `api.ts`** | **Missing** |
| Telemetry | `GET /workflow-stats` | `get_workflow_stats` (`:1932`) | Firestore / pipeline counts | **Not in `api.ts`** | **Missing** |
| Users | `GET /users` · `POST /users/action` | `list_platform_users` (`:885`), `execute_user_admin_action` (`:966`) | `parents`, `children`, `sessions`, `subscriptions` | `getUsers`, `executeUserAction` | **Missing** |
| Subs & Plans | `GET /subscriptions` | `list_subscriptions_admin` (`:1102`) | `subscriptions` | Called in `SuperAdminSubscriptions.tsx` | **Missing** |
| Subs & Plans | `GET /plans/manage` · `PUT /plans/{plan_id}` | `get_plans_admin` (`:1167`), `update_plan_admin` (`:1178`) | `plan_overrides` | Called in `SuperAdminSubscriptions.tsx` | **Missing** |
| Payments | `GET /payments/report` | `get_payments_report_admin` (`:1214`) | `transactions` (full stream + Python sort, `:1222-1234`) | Called in `SuperAdminSubscriptions.tsx` | **Missing** |
| PYQ CMS | `GET` / `POST /questions` · `PUT` / `DELETE /questions/{id}` · `POST /questions/{id}/publish` · `POST /questions/import-csv` | `:1266`–`:1474` | **Local JSON `DATA_FILE`** via `_save_pyq_dataset` (`:234-243`) + per-worker hot reload | `getQuestions`/`create`/`update`/`delete` in `api.ts`; publish/import ad-hoc | **Missing** |
| Syllabus | `GET /pyq-coverage` | `get_pyq_coverage` (`:1475`) | JSON dataset vs syllabus topics | **Not in `api.ts`** | **Missing** |
| Moderation | `GET /pyq-reports` · `POST /pyq-reports/{id}/resolve` | `list_pyq_reports` (`:1535`), `resolve_pyq_report` (`:1556`) | `pyq_reports` (**hard `.limit(200)` unsorted**, `STU20-GAP-03`) | Ad-hoc `PyqReportsPanel` in `SuperAdminQuestions.tsx:964, 982, 999` (**not in `api.ts`**; `ADM-18`) | **Missing** |
| Documents | `POST /pyq-documents` · `POST /pyq-documents/upload` · `GET /pyq-documents` | `:1613`–`:1674` | JSON / local storage | **Not in `api.ts`** | **Missing** |
| Flashcards | `GET` / `POST /flashcards` · `DELETE /flashcards/{id}` | `:1675`–`:1733` | Firestore `curated_flashcards` + `CURATED_FLASHCARDS` memory | `api.ts:115-132` | **Missing** |
| Colleges | `GET /colleges` · `PUT /colleges/{id}` | `:1734`–`:1774` | **Local JSON `DATA_FILE`** | `api.ts:135-146` | **Missing** |
| Assessments | `GET /assessments` | `list_platform_assessments` (`:1775`) | **In-memory `_CPYQB_STATE` & `_ECOSYSTEM_STATE`** (`:1778-1782`) | `api.ts:149` | **Missing** |
| Config & Audit | `GET` / `PUT /system-config` | `:1792`–`:1836` | Firestore `system_config/global` + **dead per-worker cache** (`ADM00-GAP-02`); returns `SOUL_PROMPT` + durable `audit_events` | `api.ts:155-165` | **Missing** |
| Monitoring | `GET /tests` · `/submissions` · `/analytics` · `/schedules` | `:1842`–`:1931` | Firestore (`diagnostic_tests`, submissions, `analytics_reports`, `schedules`) | `api.ts:207-239` | **Missing** |

### C.3 Confirmed Platform-Wide SuperAdmin Defects

1. **System Config is dead & per-worker stale (`ADM00-GAP-02` — P0/P1):**
   - `_SUPERADMIN_STATE["config"]` (`:97-118`) holds `free_daily_chat_cap` (5), `premium_daily_chat_cap` (50), `mastery_threshold_pct` (70), `passes_for_mastery` (2), `failures_for_concept_wall` (3), `rate_limit_per_minute` (200), `maintenance_mode` (false), and `gemini_model`.
   - `GET/PUT /system-config` (`:1791-1836`) reads/writes this dict (and persists `system_config/global` to Firestore), hydrated once at import (`_load_system_config()`, `:144`).
   - **Grep across all of `Backend/` confirms zero consumers** of `_SUPERADMIN_STATE` or `system_config` outside `superadmin_router.py`: `FeatureGatingService` / Hermes chat caps (`STU16-GAP-02` hardcoded 50), mastery grading, rate limiter, maintenance mode, and Gemini model selection **never read these values**. Toggling `maintenance_mode` or changing chat caps in the admin UI changes nothing for users.
   - With `uvicorn --workers 4` (`install.sh:134`), each worker loads its own cache at boot; a `PUT` updates only the worker that handled the request.
2. **Durability & multi-worker drift in CMS, Assessments & Audit (`ADM00-GAP-03` — P1):**
   - **PYQ & College CMS:** `_save_pyq_dataset` (`:234-243`) writes `Backend/data/pyq_and_colleges.json` to the **local filesystem** and reloads singletons **only in the current worker**. On ephemeral Docker containers, edits vanish on redeploy; across 4 workers, other workers keep serving stale PYQs/cutoffs until restart.
   - **Assessments:** `GET /assessments` (`:1778-1782`) reads process-local `_CPYQB_STATE` and `_ECOSYSTEM_STATE` — empty after restart and inconsistent across workers.
   - **Overview audit logs:** `GET /overview` returns `_SUPERADMIN_STATE["audit_logs"][:10]` (`:806`, `:845`) — only events that hit that worker since boot — instead of the durable `_load_audit_events()` (`:185-201`, used only by `/system-config`).
3. **Dead Web code, incomplete client & demo seeding (`ADM00-GAP-05`, `ADM00-GAP-06`):**
   - `Frontend_Website/src/pages/SuperAdminPortal.tsx` (939 lines) is an **older duplicate portal**: lazy-imported in `App.tsx:59-61` but **never referenced by any `<Route>`** (grep confirms 0 usages). The live portal is `superadmin/components/SuperadminPanel.tsx` + nested routes (`App.tsx:344-367`).
   - `superadmin/api.ts` exports typed wrappers for **25 of 36** endpoints; of the remaining 11, 8 are called ad-hoc via `api`/`apiFetch` (`/demo-session` in `SuperAdminDashboard.tsx:111`, `/public-stats` in `LandingAndAuth.tsx:42`, `/plans/manage` & `/payments/report` in `SuperAdminSubscriptions.tsx:29-31`, `/pyq-coverage` in `SuperAdminQuestions.tsx:117`, `/pyq-reports*` in `SuperAdminQuestions.tsx:982, 999`, `POST /pyq-documents/upload` in `SuperAdminQuestions.tsx:147`) and 3 have no Web caller (`/logout` on the admin client — `ADM01-GAP-01`, `/workflow-stats`, `GET /pyq-documents`).
   - `SuperAdminDashboard.tsx:103-127` renders **"1-Click Demo Seed"** calling `/api/superadmin/demo-session` — unauthenticated and enabled whenever `ENVIRONMENT != "production"` and `DEMO_SEEDING != false` (`:698-710`), risking accidental demo-data reseeding on misconfigured staging.
4. **Dark amber/slate theme (`ADM00-GAP-07` — P2/P3):** `SuperAdminLogin.tsx` (`bg-slate-950/70` inputs `:143, 182`, `text-white` `:91`, amber button `:228`), `SuperAdminDashboard.tsx` (`bg-slate-900/60` cards `:147`, `text-white` `:97, 150`), `SuperadminPanel.tsx` (`text-slate-400` `:71`), and `SuperAdminSubscriptions.tsx` (`bg-slate-900` `:308`) do not follow the Light Lavender Luxury design system (`GAP-07`).

---

## D. Feature Inventory (Phase 4 Module Map — `ADM-00`…`ADM-22`)

| Order | Module ID | File | Feature scope | Primary backend dependencies | Web status | Flutter status | Priority |
|---|---|---|---|---|---|---|---|
| 1 | `ADM-00` | `00_SUPERADMIN_OVERVIEW.md` | Persona boundary, auth/governance model, 36-endpoint & portal map | `/api/superadmin/*` | Live portal + dead `SuperAdminPortal.tsx` (`ADM00-GAP-05`) | **Not implemented** (`ADM00-GAP-01`) | P0 |
| 2 | `ADM-01` | `01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md` | Env credential login, JWT + revocation, logout, demo-session guard | `/login`, `/logout`, `/demo-session`, `get_current_superadmin` | Wired; no rate limit/MFA (`ADM00-GAP-04`) | **Not implemented** | P0 |
| 3 | `ADM-02` | `02_SUPERADMIN_DASHBOARD.md` | KPIs, distributions, Concept Walls, health probes, recent audit | `/overview` | Wired; per-worker audit logs (`ADM00-GAP-03`) | **Not implemented** | P0 |
| 4 | `ADM-03` | `03_USER_MANAGEMENT.md` | Search/filter all users, suspend/activate/reset/delete actions | `/users`, `/users/action` | Wired (`SuperAdminUsers.tsx`) | **Not implemented** | P0 |
| 5 | `ADM-04` | `04_STUDENT_MANAGEMENT.md` | Student records, exam scope, diagnostic tests & progress oversight | `/users`, `/users/action`, `/tests`, `/submissions` | Partial (via Users & Monitoring) | **Not implemented** | P1 |
| 6 | `ADM-05` | `05_PARENT_MANAGEMENT.md` | Parent accounts, linked children, family plans | `/users`, `/subscriptions` | Partial (via Users & Subscriptions) | **Not implemented** | P1 |
| 7 | `ADM-06` | `06_ROLE_AND_PERMISSION_MANAGEMENT.md` | Fixed JWT roles (`student`/`parent`/`superadmin`), teacher internal-only | No dynamic role-editor API | Read-only policy display | **Not implemented** | P2 |
| 8 | `ADM-07` | `07_SUBSCRIPTION_PLAN_MANAGEMENT.md` | Edit plan price, discount %, active availability | `/plans/manage`, `PUT /plans/{plan_id}` | Wired (`SuperAdminSubscriptions.tsx`) | **Not implemented** | P0 |
| 9 | `ADM-08` | `08_SUBSCRIPTION_MONITORING.md` | Active/expired/pending/cancelled subs, manual grant/revoke | `/subscriptions`, `/users/action` | Wired | **Not implemented** | P0 |
| 10 | `ADM-09` | `09_PAYMENT_AND_REVENUE_ANALYTICS.md` | Collected/pending totals, status counts, recent transactions | `/payments/report` | Wired | **Not implemented** | P0 |
| 11 | `ADM-10` | `10_CONTENT_AND_STUDY_MATERIAL_MANAGEMENT.md` | Flashcards, college cutoffs, PYQ PDF uploads | `/flashcards*`, `/colleges*`, `/pyq-documents*` | Wired (durability gap `ADM00-GAP-03`) | **Not implemented** | P1 |
| 12 | `ADM-11` | `11_SUBJECT_AND_SYLLABUS_MANAGEMENT.md` | Micro-topic seeding, PYQ syllabus coverage | `/hermes/admin/seed-topics`, `/pyq-coverage` | Partial; no full syllabus CMS | **Not implemented** | P2 |
| 13 | `ADM-12` | `12_TEST_AND_QUESTION_MANAGEMENT.md` | PYQ CRUD, publish/unpublish, CSV import, assessments & assignments | `/questions*`, `/import-csv`, `/assessments` | Wired (JSON file durability `ADM00-GAP-03`) | **Not implemented** | P0 |
| 14 | `ADM-13` | `13_AI_CONFIGURATION_AND_MONITORING.md` | SOUL prompt view, Gemini model config, AI results monitoring | `/system-config`, `/analytics` | Wired (**config dead** `ADM00-GAP-02`) | **Not implemented** | P1 |
| 15 | `ADM-14` | `14_SYSTEM_ANALYTICS.md` | Platform telemetry, public stats, workflow funnel | `/overview`, `/workflow-stats`, `/public-stats` | Partial | **Not implemented** | P1 |
| 16 | `ADM-15` | `15_NOTIFICATIONS_AND_ANNOUNCEMENTS.md` | Platform announcements / broadcast | **Not implemented** in backend | Not implemented | **Not implemented** | P3 |
| 17 | `ADM-16` | `16_SYSTEM_SETTINGS.md` | Governance parameters, maintenance mode, rate limits | `GET`/`PUT /system-config` | Wired (**dead config** `ADM00-GAP-02`) | **Not implemented** | P1 |
| 18 | `ADM-17` | `17_AUDIT_LOGS_AND_SECURITY.md` | Durable `audit_events` trail, login/security events | `audit_events` via `/system-config` (**no dedicated list API**) | Embedded in AI Settings | **Not implemented** | P1 |
| 19 | `ADM-18` | `18_SUPPORT_AND_ISSUE_MANAGEMENT.md` | PYQ issue moderation queue & resolution | `/pyq-reports`, `/pyq-reports/{id}/resolve` | Embedded `PyqReportsPanel` at bottom of `SuperAdminQuestions.tsx:964` (no dedicated page / `api.ts` wrapper; `ADM18-GAP-03`) | **Not implemented** | P2 |
| 20 | `ADM-19` | `19_SUPERADMIN_NAVIGATION_MAP.md` | Admin routes, `RequireSuperadmin`, nested shell, deep links | N/A (client router + `get_current_superadmin`) | Nested `SuperadminPanel` | **To design** | P1 |
| 21 | `ADM-20` | `20_SUPERADMIN_API_MAPPING.md` | All 36 admin endpoints → Dart DTOs/repos | `/api/superadmin/*` (36) | 25 in `api.ts` + ad-hoc calls | **To design** | P0 |
| 22 | `ADM-21` | `21_SUPERADMIN_IMPLEMENTATION_PLAN.md` | Wave-by-wave remediation & Flutter build plan | All above | — | **To design** | P0 |
| 23 | `ADM-22` | `22_SUPERADMIN_TESTING_AND_ACCEPTANCE_CRITERIA.md` | Admin RBAC, destructive-action, durability & E2E criteria | All above | Existing `test_phase4_superadmin.py`, `test_superadmin_security.py`, `superadmin.test.mjs` | **To design** | P0 |

---

## E. Screen-by-Screen Documentation (Portal Shell & Overview Contract)

### E.1 Existing Web Shell (`/superadmin/*`) & Target Flutter `SuperAdminShellPage`

| Attribute | Specification |
|---|---|
| **1. Screen name** | Web: `RequireSuperadmin` → `AppShell` → `SuperadminPanel` (`/superadmin/*`) · Flutter (proposed): `SuperAdminShellPage` (`/superadmin/*`) |
| **2. Screen purpose** | Authenticated control plane for platform governance, CMS, billing, and live monitoring |
| **3. Entry point** | Web `/superadmin/login` (`SuperAdminLogin.tsx`) → `/superadmin/dashboard`; Flutter `/superadmin/login` (new, isolated `Role.superadmin` session) |
| **4. Navigation destination** | Core Governance: Dashboard, User Management, Subscriptions & Plans, Question Bank, Content & Cutoffs, Assessments, AI & System Settings · Monitoring: Tests, Submissions, AI Results, Schedules · Moderation: PYQ Reports (`ADM-18`, missing on Web) |
| **5. UI layout** | **Web today:** Non-dismissible `SuperadminSecurityNotice` (`SuperadminPanel.tsx:48`), two-row wrapping `NavLink` bar (Core Governance + Workflow Monitoring "Live" badges `:51-118`), `<Outlet />`. **Target Flutter:** `NavigationRail` (≥900dp) / `Drawer` + `NavigationBar` (phone) grouped into *Overview*, *Users & Billing*, *Content & Assessments*, *AI & Monitoring*, *Audit & Support* |
| **6. Header and app bar** | Title per section, admin email badge, environment badge (`Production` / `Staging` / `Development`), Refresh action, Logout (`POST /api/superadmin/logout` → revoke → clear admin session) |
| **7. Buttons and actions** | Destructive actions (delete user/question/flashcard, revoke Premium, edit pricing, maintenance mode) must require explicit confirmation dialogs showing exact target ID and impact |
| **8. Forms and input fields** | Section-specific (documented in `ADM-03`…`ADM-16`): search/filter bars with debounce, pagination controls (`limit`/`offset`), validated numeric bounds matching backend (`superadmin_router.py:1812-1825`) |
| **9. Validation rules** | Never rely on hidden buttons for security; every mutation re-checked by `get_current_superadmin`. Client validates bounds (e.g. `free_daily_chat_cap` 1–100, `premium_daily_chat_cap` 1–500, `mastery_threshold_pct` 0–100) |
| **10. Loading state** | `SkeletonLoader` grids/cards on initial load; per-row spinner on mutations; disable duplicate submits |
| **11. Empty state** | Explicit zero-count cards (`0` parents/students/reports) — never substitute demo numbers |
| **12. Error state** | `401` → clear admin session → `/superadmin/login`; `403` → `PermissionDeniedState`; `422` → field-level bound error; `500`/network → `ErrorState` with Retry (`toPanelError` pattern) |
| **13. Success state** | Inline confirmation + refreshed query + audit event recorded (`_log_audit`) |
| **14. Responsive behaviour** | Phone: stacked KPI cards, card-list fallback for wide tables (`SuperAdminUsers`, `SuperAdminSubscriptions`, monitoring feeds); Tablet/Desktop: multi-column grids & data tables |
| **15. Accessibility requirements** | Semantic nav landmarks (`aria-label` already on Web navs `:58, 91`), `role="alert"` on errors, keyboard-focusable dialogs, status not conveyed by color alone |
| **16. API calls triggered** | `GET /api/superadmin/overview` on Dashboard; section-specific endpoints per `ADM-20` |
| **17. Data displayed** | Real Firestore/dataset aggregates only (`kpis`, `distributions`, `active_concept_walls`, `system_health`, `recent_audit_logs`) |
| **18. Permission requirements** | `role == "superadmin"` + non-revoked JWT; **never** accessible to Parent or Student sessions |

### E.2 SuperAdmin Request Authorization Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin (Web / Flutter)
    participant UI as SuperAdmin Shell
    participant API as FastAPI /api/superadmin/*
    participant MW as get_current_superadmin
    participant FS as Firestore

    A->>UI: POST /login { email, password }
    UI->>API: POST /api/superadmin/login
    Note over API: [FIX ADM00-GAP-04] Enforce IP/email rate limit + MFA;<br/>reject dev hash unless ENVIRONMENT != production
    API->>API: verify_superadmin_credentials (bcrypt)
    alt Invalid credentials
        API->>FS: audit_events: SUPERADMIN_LOGIN_FAILED
        API-->>UI: 401 "Invalid SuperAdmin credentials"
    else Valid
        API->>API: generate_superadmin_access_token (24h JWT)
        API->>FS: sessions/{hash[:32]} { role: "superadmin", revoked: false }
        API->>FS: audit_events: SUPERADMIN_LOGIN
        API-->>UI: 200 { token, admin_id, role: "superadmin" }
        Note over UI: [FIX ADM00-GAP-01] Store in isolated admin session<br/>(nullable refreshToken, Role.superadmin)
    end

    A->>UI: Open section / perform mutation
    UI->>API: Request + Authorization: Bearer <token>
    API->>MW: Verify signature, exp, sessions.revoked, role == superadmin
    alt Missing / expired / revoked
        MW-->>UI: 401 → clear session → /superadmin/login
    else Parent / Student token
        MW-->>UI: 403 PermissionDeniedState
    else Verified SuperAdmin
        API->>FS: Read/mutate durable store + audit_events
        Note over API,FS: [FIX ADM00-GAP-02/03] Read live config from Firestore;<br/>move PYQ/college/assessment reads off local JSON & worker memory
        API-->>UI: 200 real data
    end
```

---

## F. API Documentation (Overview & Conventions)

| Method | Endpoint | Auth | Response Summary | Key Gaps |
|---|---|---|---|---|
| `POST` | `/api/superadmin/login` | Public (rate-limit needed) | `{ status, message, token, admin_id, name, email, role: "superadmin", demo_accounts? }` | No throttling/MFA/refresh token; dev fallback if `ENVIRONMENT` unset (`ADM00-GAP-04`) |
| `POST` | `/api/superadmin/logout` | SuperAdmin JWT | `{ status: true, message }` | Not wrapped in `superadmin/api.ts` (`ADM00-GAP-05`) |
| `GET` | `/api/superadmin/overview` | SuperAdmin JWT | `{ status, kpis, distributions, active_concept_walls, system_health, recent_audit_logs }` | `recent_audit_logs` is per-worker memory (`ADM00-GAP-03`) |
| `GET` | `/api/superadmin/public-stats` | Public | Public platform counts | Unused by Web |
| `GET` | `/api/superadmin/system-config` | SuperAdmin JWT | `{ status, config, soul_prompt, audit_logs }` | `config` is dead/per-worker (`ADM00-GAP-02`); `audit_logs` capped at 200 after full collection stream (`:185-201`) |
| `PUT` | `/api/superadmin/system-config` | SuperAdmin JWT | `{ status, message, config }` (`422` out of bounds) | Updates have **zero effect** on services (`ADM00-GAP-02`) |

**Actual `POST /api/superadmin/login` JSON (`200 OK`):**
```json
{
  "status": true,
  "message": "SuperAdmin login successful",
  "token": "<HS256 JWT>",
  "admin_id": "superadmin_root",
  "name": "eKlAVYA SuperAdmin",
  "email": "admin@eklavya.ai",
  "role": "superadmin"
}
```
**Error `401`:** `{ "detail": "Invalid SuperAdmin credentials" }` · **Non-SuperAdmin JWT on protected routes `403`:** `{ "detail": "SuperAdmin privileges required" }` (see `ADM-01` for exact `detail` strings).

---

## G. Database Documentation

All admin access goes through FastAPI (Firebase Admin SDK); `firestore.rules:11-16` denies all direct client SDK reads/writes.

| Collection / Store | Purpose in SuperAdmin | Write / Read Pattern | Confirmed Risk |
|---|---|---|---|
| `sessions` | Admin JWT revocation (`token_hash[:32]`, `role: "superadmin"`, `revoked`) | Written on login/logout; checked by `get_current_superadmin` | `expires_at` is `+7d` while JWT expires in `24h` (`:259` vs `token_service.py:183`) — harmless but inconsistent |
| `audit_events` | Durable admin audit trail (`id`, `timestamp`, `actor`, `action`, `detail`, `outcome`) | `.add()` best-effort (`:180`); **full `.stream()`** + Python sort capped at 200 (`:190-201`) | Full-collection scan on every `/system-config` load; `/overview` ignores it and reads worker memory (`ADM00-GAP-03`); no composite index in `firestore.indexes.json` |
| `system_config/global` | `{ config: {...}, updated_at }` | Written on `PUT /system-config`; read once at worker boot (`:144`) | **Dead config** — no service consumes it; stale across workers (`ADM00-GAP-02`) |
| `parents`, `children`, `subscriptions`, `plan_overrides`, `transactions` | User, family, plan & revenue administration | Streamed/queried by `/users`, `/subscriptions`, `/plans/*`, `/payments/report` | Full-collection streams in `/payments/report` (`:1222`) & `/users`; needs pagination at scale |
| `Backend/data/pyq_and_colleges.json` (**local file, not Firestore**) | PYQ questions & college cutoffs CMS | Rewritten wholesale by `_save_pyq_dataset` (`:234-243`) | Lost on container redeploy; inconsistent across workers (`ADM00-GAP-03`) |
| `curated_flashcards` | Durable flashcards (`deleted` tombstone) | `.set()` on create/delete (`:1703, 1724`) | Durable, but in-memory `CURATED_FLASHCARDS` diverges across workers until reload |
| `_CPYQB_STATE`, `_ECOSYSTEM_STATE` (**process memory**) | Custom tests, attempts, assignments in `/assessments` | Read directly (`:1778-1782`) | Lost on restart; per-worker inconsistent (`ADM00-GAP-03`) |

---

## H. Flutter Implementation Specification (No Code)

1. **Extend the session model safely (`ADM00-GAP-01`):**
   - Introduce an explicit `enum SessionRole { student, parent, superadmin }` (or `Role.superadmin`) instead of relying on `bool isStudent`, keeping `isStudent` as a derived getter for backward compatibility with existing Parent/Student code.
   - Make `refreshToken` nullable (`String?`) or issue an admin refresh mechanism — SuperAdmin `/login` returns **no `refresh_token`**.
   - Store the admin session under a **separate secure-storage namespace** (`admin.*`) so logging in/out as SuperAdmin never overwrites or activates Parent/Student tokens.
   - Update `app_router.dart:119-166`: `/superadmin/*` requires `session.role == SessionRole.superadmin` (a Parent `!isStudent` session must **never** satisfy admin routes); unauthenticated → `/superadmin/login?redirect=...`; authenticated non-admin → `PermissionDeniedPage`.
2. **Build `features/superadmin/` feature module (new):**
   - `data/datasources/superadmin_remote_data_source.dart` covering all 36 endpoints (or the approved subset per wave) with typed DTOs matching `Backend/routers/superadmin_router.py` (note camelCase PYQ/college fields like `examId`, `subjectId`, `branchCode` vs snake_case monitoring params).
   - `SuperAdminRepository` returning `ApiResult<T>`; reuse `ApiErrorMapper` (dual `422`/`detail` parsing).
   - Riverpod controllers per module (`superAdminAuthControllerProvider`, `superAdminOverviewProvider`, `adminUsersProvider`, `adminPlansProvider`, etc.) with autoDispose/session scoping.
3. **Guard destructive & dead operations (`ADM00-GAP-02`/`04`/`06`):**
   - **Do not** build UI toggles for `system-config` values as "live" until Wave 0 wires real consumers (`ADM00-GAP-02`); label them honestly if backend is not yet wired.
   - **Omit** `1-Click Demo Seed` from Flutter production builds entirely (kDebugMode/staging-only if ever needed).
   - Require typed confirmation (e.g., type user ID / question ID) for delete/revoke/reset actions, and never expose `soul_prompt` editing without audit + confirmation.
4. **Apply Light Lavender Luxury design system (`ADM00-GAP-07`):**
   - Use the same `#F8F5FF` / frosted white glass / `#30204F` text tokens as Student & Parent portals, with a subtle amber/purple "Restricted Admin" badge — no `slate-900` dark admin theme.

---

## I. Implementation Steps (Phase 4 Documentation & Build Sequence)

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Document `ADM-01`…`ADM-18` module by module** (one file per owner approval), verifying exact request/response models, destructive-action safeguards, and Web gaps | Complete source-verified SuperAdmin spec | `ADM-00` approved |
| 2 | **Wave 0 backend fixes (during `ADM-21` execution):** Add `/login` rate limiting + fail-closed `ENVIRONMENT` check (`ADM00-GAP-04`); wire `system_config` consumers or remove dead knobs (`ADM00-GAP-02`); move PYQ/college CMS & assessments/audit reads to durable shared storage (`ADM00-GAP-03`) | Secure, multi-worker-safe admin backend | Owner approval (`PAR19-GAP-01` coordination) |
| 3 | **Web cleanup:** Remove dead `SuperAdminPortal.tsx` + unused lazy import (only after owner confirms unused, `ADM00-GAP-05`); complete `superadmin/api.ts`; gate Demo Seed to non-prod; add PYQ Reports moderation page (`ADM-18`); Light Lavender re-theme | Clean, consistent Web admin portal | Step 2 |
| 4 | **Flutter SuperAdmin build (`ADM-19`…`ADM-21`):** Session role extension → `/superadmin/login` → `SuperAdminShellPage` → Users/Billing → CMS/Assessments → Monitoring/Audit | Full admin control plane on tablet/desktop & phone | Steps 1–2 |
| 5 | **Verification (`ADM-22`):** Cross-role RBAC matrix, destructive-action confirmation tests, multi-worker/restart durability tests, real browser/tablet verification | Evidence-based release sign-off | Steps 2–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Pass Criteria |
|---|---|---|
| Parent/Student token on any `/api/superadmin/*` | Backend RBAC | `403 Forbidden` (except public `/public-stats` & `/demo-session` in non-prod); zero data returned |
| Revoked / expired admin JWT | Backend security | `POST /logout` revokes `sessions` doc → subsequent `/overview` returns `401` |
| Production credential guard | Backend security | With `ENVIRONMENT=production` and missing/default `SUPERADMIN_PASSWORD_HASH`, `/login` always returns `401` (`ADM00-GAP-04`) |
| Brute-force protection | Backend security | >N failed `/login` attempts from one IP/email → `429 Too Many Requests` (once `ADM00-GAP-04` fixed) |
| System config effectiveness | Backend integration | Setting `free_daily_chat_cap = 7` actually allows 7 Hermes turns and blocks the 8th; `maintenance_mode = true` blocks non-admin writes across **all** workers (`ADM00-GAP-02`) |
| CMS durability across restart & workers | Backend integration | Create PYQ / update college cutoff → restart FastAPI (or hit a second worker) → change persists (`ADM00-GAP-03`) |
| Destructive-action audit | Backend + UI | Every user/plan/question/config mutation writes an `audit_events` doc with the **verified admin email** as `actor`, visible in `/overview` recent logs (`ADM00-GAP-03`) |
| Flutter role isolation | Flutter router test | Authenticated Parent (`isStudent=false`) opening `/superadmin/dashboard` is **denied**; SuperAdmin session opens admin shell without a `refreshToken` (`ADM00-GAP-01`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM00-GAP-01` (P1 — Flutter has zero SuperAdmin support and its `Session` model cannot represent an admin):**
   - **Evidence:** No `features/superadmin/` or `/superadmin/*` routes exist in `Android_App/lib/`. `Session` (`Android_App/lib/core/session/session.dart:8-37`) requires `refreshToken` and models only `isStudent: bool`; `POST /api/superadmin/login` returns **no `refresh_token`** (`superadmin_router.py:639-647`), and `app_router.dart:125` treats any `!session.isStudent` session as a Parent.
   - **Affected files:** `Android_App/lib/core/session/{session,session_manager,secure_session_storage,session_scope}.dart`, `Android_App/lib/router/{routes,app_router}.dart`, new `Android_App/lib/features/superadmin/**`.
   - **Required fix:** Add explicit `SessionRole.superadmin` + nullable `refreshToken` + isolated `admin.*` storage namespace and router guards.

2. **`ADM00-GAP-02` (P0/P1 — System Governance Config is dead and per-worker stale):**
   - **Evidence:** `_SUPERADMIN_STATE["config"]` (`superadmin_router.py:97-145`, `:1791-1836`) is read **only** inside `superadmin_router.py` (grep across `Backend/` = 0 service consumers). Chat caps, mastery thresholds, `maintenance_mode`, `rate_limit_per_minute`, and `gemini_model` never affect `FeatureGatingService`, Hermes, rate limiter, or Gemini calls (`STU16-GAP-02`). With `--workers 4` (`install.sh:134`), `PUT /system-config` updates only one worker's memory.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{feature_gating_service,hermes_agent_service,micro_topic_service}.py`, `Backend/middleware/rate_limiter.py`, Gemini client config.
   - **Required fix:** Read `system_config/global` (with short TTL cache + invalidation) in the actual enforcing services, or remove/disable non-functional knobs in the UI until wired.

3. **`ADM00-GAP-03` (P1 — Non-durable / per-worker CMS, assessments, payments scan & audit logs):**
   - **Evidence:** `_save_pyq_dataset` (`superadmin_router.py:234-243`) writes local JSON `DATA_FILE` and hot-reloads only the current worker (used by `/questions*`, `/import-csv`, `/pyq-documents*`, `/colleges/{id}`); `GET /assessments` (`:1778-1782`) reads in-memory `_CPYQB_STATE`/`_ECOSYSTEM_STATE`; `GET /overview` (`:806, :845`) reads per-worker `_SUPERADMIN_STATE["audit_logs"][:10]` instead of durable `_load_audit_events()`; `_load_audit_events` (`:190`) and `/payments/report` (`:1222`) stream entire collections into memory.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{cpyqb_ctg_service,rfc_notebook_assignment_service}.py`, `firestore.indexes.json`.
   - **Required fix:** Persist PYQs/colleges/assessments in Firestore (or shared DB), serve `/overview` audit logs from `audit_events` ordered by `timestamp desc` with a limit, and paginate queries server-side.

4. **`ADM00-GAP-04` (P1 — SuperAdmin login lacks throttling/MFA and fails open to dev credentials when `ENVIRONMENT` is unset):**
   - **Evidence:** `POST /login` (`superadmin_router.py:610-650`) has no rate limit or MFA, uses a single shared `admin_id="superadmin_root"`, env-only credentials, and a 24h token without refresh. `os.getenv("ENVIRONMENT", "development")` (`:70`, `:698`) enables `DEV_DEFAULT_SUPERADMIN_HASH` (`SuperAdmin123!`, `:40`) and `/demo-session` whenever `ENVIRONMENT` is not explicitly `"production"`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/token_service.py`, deployment env config.
   - **Required fix:** Fail closed unless `ENVIRONMENT` is explicitly a safe local dev value; add IP/email login throttling (`429`), short admin token TTL + refresh or re-auth, per-admin identities, and MFA for production.

5. **`ADM00-GAP-05` (P2 — Dead 939-line `SuperAdminPortal.tsx` & incomplete `superadmin/api.ts`):**
   - **Evidence:** `Frontend_Website/src/pages/SuperAdminPortal.tsx` is lazy-imported at `App.tsx:59-61` but never used in any route (live portal is `SuperadminPanel` + nested routes `App.tsx:344-367`). `superadmin/api.ts` wraps only 25 of 36 endpoints; 8 others are called ad-hoc via `api`/`apiFetch` (see §C.3), while `/logout` (Web `LogoutButton` skips it — `ADM01-GAP-01`), `/workflow-stats`, and `GET /pyq-documents` have neither a typed wrapper nor a Web caller.
   - **Affected files:** `Frontend_Website/src/App.tsx`, `Frontend_Website/src/pages/SuperAdminPortal.tsx`, `Frontend_Website/src/superadmin/api.ts`.
   - **Required fix:** Remove dead import/file after owner confirmation, complete typed API wrappers, and add the missing Moderation & Audit views.

6. **`ADM00-GAP-06` (P2 — "1-Click Demo Seed" in admin dashboard calls unauthenticated `/demo-session`):**
   - **Evidence:** `SuperAdminDashboard.tsx:103-127` calls `POST /api/superadmin/demo-session` (`superadmin_router.py:688-734`), which reseeds demo parent/student/premium/micro-topics without authentication whenever `ENVIRONMENT != "production"` and `DEMO_SEEDING != false`.
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Hide the button outside explicit local development, require SuperAdmin auth + confirmation on the endpoint, and keep `ENVIRONMENT=production` + `DEMO_SEEDING=false` enforced in staging/prod.

7. **`ADM00-GAP-07` (P2/P3 — Dark amber/slate SuperAdmin Web theme & client-only expiry blind spot):**
   - **Evidence:** `SuperAdminLogin.tsx:77-258` (`bg-slate-950/70`, `text-white`, amber CTA), `SuperAdminDashboard.tsx:97-156` (`bg-slate-900/60`, `text-white`), `SuperadminPanel.tsx:86-113`, and `SuperAdminSubscriptions.tsx:308` use dark styling; `RequireSuperadmin.tsx:28` checks `user?.role` without checking token expiry.
   - **Affected files:** `Frontend_Website/src/superadmin/**`.
   - **Required fix:** Apply Light Lavender glass tokens (`GAP-07`) and handle `401` globally by clearing the admin session.

8. **`ADM00-GAP-08` (P2 — Missing tests for config effectiveness, multi-worker CMS durability & Flutter admin RBAC):**
   - **Evidence:** `Backend/tests/{test_phase4_superadmin,test_superadmin_security}.py` test RBAC and config bounds (`test_phase4_superadmin.py:122, 167`), but never assert that updating `system-config` changes runtime behavior or that CMS edits survive restart/second worker; `Frontend_Website/test/superadmin.test.mjs` uses source/string checks; Flutter has zero admin tests.
   - **Affected files:** `Backend/tests/`, `Frontend_Website/test/`, `Android_App/test/`.
   - **Required fix:** Add the Section J test matrix in `ADM-22`.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Mobile scope for SuperAdmin:** Given dense tables (Question CMS, CSV import, bulk user actions), consider making Flutter SuperAdmin **tablet/desktop-first** (`NavigationRail` + data tables) with phone support focused on Monitoring, Approvals, and User/Subscription lookup.
- **Dedicated audit & moderation APIs:** Add `GET /api/superadmin/audit-events?limit=&cursor=` and a Web/Flutter page for `ADM-17` and `ADM-18` instead of embedding audit logs inside `/system-config`.
- **Admin identity & MFA:** Move from a single env-var password to named admin accounts (or Firebase Auth custom claims `role: "superadmin"` + MFA) before multi-operator production use.

---

## Unresolved Questions for Owner

1. **Flutter SuperAdmin scope:** Should the Flutter app include the **full** SuperAdmin portal (including Question CMS & CSV import), or a focused mobile admin subset (Dashboard, Users, Subscriptions/Plans, Payments, Monitoring, PYQ Report moderation)?
2. **Admin identity model:** Keep env-var SuperAdmin credentials for v1 (hardened with throttling + fail-closed `ENVIRONMENT`), or migrate to named admin accounts / Firebase Auth custom claims + MFA?
3. **Dead code removal:** Approve deleting the unused `Frontend_Website/src/pages/SuperAdminPortal.tsx` (939 lines) and its dead lazy import in `App.tsx:59-61` during Web cleanup?
4. **System Config direction:** Wire all 8 `system_config` parameters into the enforcing services (chat caps, mastery thresholds, maintenance mode, rate limit, Gemini model), or remove the non-functional controls from the admin UI?
