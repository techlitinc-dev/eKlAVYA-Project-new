# ADM-21 — SuperAdmin Implementation Plan (Dependency-Ordered Remediation & Build Roadmap)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-21` |
| **Module Name** | SuperAdmin Implementation Plan (Wave-by-Wave Backend Hardening + Web Shell/Portal Completion + Flutter Admin App + Verification) |
| **Persona** | SuperAdmin (`role: "superadmin"`); explicit coordination boundaries for shared Student/Parent backend files (`PAR19-GAP-01` / `ADM21-GAP-01`) |
| **Priority** | **P0** (master execution sequence for all SuperAdmin modules `ADM-00`…`ADM-22`; resolves **P0 production fail-open defaults** `ADM16-GAP-01`, **P0 Docker/Python ≤3.13 startup crash** `PAR15-GAP-01`, **P0/P1 in-flight payment stranding on plan edits** `ADM07-GAP-01`, **P0/P1 dead AI config** `ADM13-GAP-01`, and **P1 internal vector/embedding route exposure** `ADM06-GAP-02` / `ADM20-GAP-05` before any UI work) |
| **Dependencies** | Approved `00_SUPERADMIN_OVERVIEW.md` through `20_SUPERADMIN_API_MAPPING.md`; Phase 1 `../00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md` & `../00_MASTER_DOCUMENTATION/MODULE_ROADMAP.md`; `../01_STUDENT_DOCUMENTATION/23_STUDENT_IMPLEMENTATION_PLAN.md` (`STU-23`), `../02_PARENT_DOCUMENTATION/19_PARENT_IMPLEMENTATION_PLAN.md` (`PAR-19`); existing `Android_App/` & `Frontend_Website/` codebases |
| **Current implementation status** | **Plan ready for review (`ADM21-GAP-01`–`03` document cross-persona backend PR-train coordination, unresolved policy decisions, and unapproved additive endpoints/plugins).** Backend exposes **36 `/api/superadmin/*` routes** (AST-verified) but has **3 P0/P0–P1 blockers** (`ADM16-GAP-01`, `PAR15-GAP-01`, `ADM07-GAP-01`) and multiple P1 N+1² scans, dead governance knobs, non-durable CMS/audit state, unguarded internal vector/embedding routes, and unsanitized answer-key feeds. Web has a duplicate nav bar (`ADM19-GAP-01`), pre-login error-card guard (`ADM19-GAP-02`), false "Demo Data Environment" banner (`ADM16-GAP-03`), dead 939-line `SuperAdminPortal.tsx`, role-inverted assignment UI (`ADM12-GAP-04`), and amber/slate dark styling. Flutter has **zero SuperAdmin support** (`ADM00-GAP-01`) and would misclassify an admin session as Parent (`ADM19-GAP-05`) |
| **Source files analysed** | Synthesizes verified findings from `ADM-00`–`ADM-20` (137 module-owned `ADMxx-GAP-*` IDs), `STU-23`, `PAR-19`, `00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md`, `Backend/main.py`, `Backend/core/config.py`, `Backend/Dockerfile`, `Backend/start-prod.sh`, `Backend/routers/{superadmin_router,payment_router,vector_search_router,embedding_router,hermes_router,marks_router,analytics_router}.py`, `Backend/services/`, `Frontend_Website/src/{App.tsx,components,superadmin,pages}`, `Android_App/lib/`, `firestore.rules`, `firestore.indexes.json` |

---

## B. Module Purpose & Execution Principles

- **Why this plan exists:** So another developer or AI coding agent can pick up **Wave 0, Step 0.1** and complete the entire SuperAdmin control plane — FastAPI backend, React Web portal, and Flutter admin app — in small, reviewable, verifiable increments **without repeating the audit**.
- **Non-negotiable rules:**
  1. **Security, startup & data integrity before UI.** Never hide a backend outage with `200` zeroed KPIs, a false success toast, a client-only guard, or a hardcoded counter.
  2. **One coordinated backend PR train (`ADM21-GAP-01`).** `superadmin_router.py`, `payment_router.py`, `main.py`, `core/config.py`, `hermes_router.py`, `marks_router.py`, `analytics_router.py`, `diagnostic_test_router.py`, and `verification_service.py` overlap with `STU-23` Wave 0 and `PAR-19` Wave 0. Land **one sequenced Wave 0 backend PR train** — never run two agents editing the same router concurrently.
  3. **Preserve working functionality & architecture.** Reuse `superadmin/api.ts` (expanded to 36/36 endpoints), `RequireSuperadmin`, `AppShell`, `Android_App/` `DioClient`/`AuthInterceptor`/`Session`, `GlassCard`/`GlassButton`, and canonical `/api/*` endpoints. Keep FastAPI + Firebase Auth + Firestore; do not build a parallel Firebase-only admin client.
  4. **No dummy data, no fabricated telemetry, no weakened auth/RBAC, no payment verification bypass, no Premium grant without an auditable server-side action or verified Razorpay capture.**
  5. **No destructive Firestore migrations, credential rotations, pushes, or deployments without explicit owner approval.**
  6. **Isolated test environment only:** dedicated test Firebase project + Razorpay **`rzp_test_*`** keys + test SuperAdmin/Parent/Student fixtures.
  7. **Keep `20_SUPERADMIN_API_MAPPING.md` (and `18_PARENT_API_MAPPING.md` / `22_STUDENT_API_MAPPING.md` for shared routes) updated in the same PR** whenever an endpoint, DTO, status code, or provider changes.
  8. **Scope boundaries:**
     - `/api/v1/*` teacher/inbox modules stay **out of the initial SuperAdmin release** until dual-auth (`GAP-01`) and teacher-scoping (`ADM15-GAP-02`) are resolved.
     - `ADM-15` (Notifications & Announcements) is **deferred post-MVP (`P3`)** unless the owner selects launch notices/alerts (`P2`, §K.1).
     - Google Play Billing (`GAP-06`) is a store-compliance decision required **before public Play Store release**, not before internal testing.

---

## C. Pre-Implementation Setup (Do Before Wave 0 Code Changes)

| Step | Action | Expected output |
|---|---|---|
| C.1 | Create a backup branch (e.g., `backup/pre-superadmin-hardening`) and working branch (e.g., `feat/superadmin-completion`) from the current approved baseline | Reversible local checkpoint; no force-push |
| C.2 | Provision an **isolated test Firebase project** (`GOOGLE_APPLICATION_CREDENTIALS` → test service account) with `firestore.rules` (`allow read, write: if false`) deployed and test Admin IAM permissions (`firebaseauth.users.*`, Firestore read/write) verified | Zero risk to real user, payment, or content data |
| C.3 | Configure backend `.env`: Python **3.12** (matches `Backend/Dockerfile` `python:3.12-slim`) **and** 3.14 smoke checks; `ENVIRONMENT=production` with `ALLOW_LOCAL_DEV_DEFAULTS` unset/false (to verify fail-closed boot), plus a separate dev profile with `ALLOW_LOCAL_DEV_DEFAULTS=true`; `FIREBASE_API_KEY` set; `HERMES_MOCK=false` for live Gemini smoke (and `true` for honest mock-labelled tests); Razorpay **`rzp_test_*`** keys + `RAZORPAY_WEBHOOK_SECRET`; test SMTP; strong `JWT_SECRET`; `TESTING_MODE=false` | Reproduces production boot, auth, rate-limit, AI & webhook behavior safely |
| C.4 | Create isolated fixtures: **ADM** (SuperAdmin), **P1** (Free Parent, 1 child **S1** JEE Main Free), **P2** (Premium Monthly Parent, child **S2** NEET), **P3** (Free Parent, 2 children **S3a** Free + **S3b** student-owned Premium), **P4** (Premium Yearly, 2 linked children), **S5** (unlinked Student), plus **in-flight Razorpay order O1** created before a plan price edit, **PYQ report R1** (Firestore-backed) & **R2** (worker-memory-only), **flashcard deck**, **cutoff branch-year grid**, and **CSV question import** with MCQ + NAT rows | Covers RBAC, family linking, entitlement parity, payment edit race, orphan moderation, and CMS regressions |
| C.5 | Run baseline suites to record pre-existing pass/fail counts: `cd Backend && pytest` (incl. `test_phase4_superadmin.py` 14 tests & `test_superadmin_security.py` 20 tests), `cd Frontend_Website && npm test && npm run build`, `cd Android_App && flutter test && flutter analyze`; also run `python -c "from main import app"` inside `Backend/Dockerfile` (`python:3.12-slim`) to reproduce `PAR15-GAP-01` | Baseline report — never claim pre-existing failures as new regressions |

---

## D. Ordered Implementation Waves

```mermaid
flowchart LR
    W0["Wave 0<br/>Backend P0/P1<br/>Startup, Security &<br/>Data Integrity"] --> W1["Wave 1<br/>Web Shell/Guards,<br/>Flutter Session/Router<br/>& Typed API Clients"]
    W1 --> W2["Wave 2<br/>Dashboard, Users,<br/>Parent/Student 360°<br/>& Roles UI"]
    W2 --> W3["Wave 3<br/>Plans, Subscriptions<br/>& Payments UI"]
    W3 --> W4["Wave 4<br/>Content, Syllabus,<br/>Question Bank, Issues<br/>& Assignments UI"]
    W4 --> W5["Wave 5<br/>AI Config, Analytics,<br/>Settings, Audit,<br/>& Light Lavender"]
    W5 --> W6["Wave 6<br/>Full RBAC/E2E/<br/>Persistence QA &<br/>Gate to ADM-22"]
```

---

### WAVE 0 — Backend P0/P1 Security, Startup, Durability & Data Integrity

- **Objective:** Eliminate container startup crashes, fail-open production auth/config, payment stranding on plan edits, unguarded internal AI routes, N+1² directory scans, fake billing/XP mutations, answer-key leaks, destructive question/plan updates, and false-success audits before any Web or Flutter screen relies on them.
- **Gap IDs addressed:** `ADM16-GAP-01`, `PAR15-GAP-01`, `ADM01-GAP-02`/`03`/`04`/`06` (backend), `ADM06-GAP-01`/`02`, `ADM07-GAP-01`/`02`, `ADM03-GAP-01`/`03`/`04`/`05`, `ADM04-GAP-01`/`02`/`05`, `ADM05-GAP-01`/`02`, `ADM12-GAP-01`/`02`/`06` (backend), `ADM10-GAP-01`/`03` (backend), `ADM16-GAP-02`/`04`, `ADM13-GAP-01`/`03` (backend), `ADM17-GAP-01`/`02`/`03`/`04` (backend), `ADM18-GAP-01`/`02`/`04` (backend), `ADM11-GAP-01`/`02`/`04` (backend), `ADM14-GAP-01`/`02`/`03` (backend), `ADM02-GAP-01`/`02`/`03`/`05` (backend), `ADM09-GAP-01`/`03` (backend), `ADM00-GAP-02`/`03`/`04`, `ADM20-GAP-03`/`04`/`05` (backend), plus coordinated `STU-23`/`PAR-19` Wave 0 items.
- **Files to modify:**
  - `Backend/Dockerfile`, `Backend/start-prod.sh`, `Backend/core/config.py`, `Backend/main.py`, `Backend/core/auth*.py` / `Backend/services/token_service.py`
  - `Backend/routers/{superadmin_router,payment_router,vector_search_router,embedding_router,hermes_router,marks_router,analytics_router,parent_dashboard_router,diagnostic_test_router,login_router}.py`
  - `Backend/services/{payment_service,subscription_service,hermes_insights_service,diagnostic_test_service,assignment_service,pyq_service,flashcard_service,audit_service,system_config_service}.py` (reuse existing modules; create `audit_service`/`system_config_service` only if absent)
  - `Backend/models/payment_models.py` (+ admin Pydantic request/response models)
  - `firestore.indexes.json` (additive indexes only; deploy to test project first)
- **Dependencies:** Setup C.1–C.5; owner sign-off on §K.1 Wave 0 decisions; **single coordinated backend PR train with `STU-23` Wave 0 and `PAR-19` Wave 0 (`ADM21-GAP-01`).**

| Step | Implementation task | Expected output |
|---|---|---|
| 0.1 | **Fix P0 Docker/Python ≤3.13 startup crash (`PAR15-GAP-01`):** In `Backend/routers/payment_router.py` import `Any`, `Optional` (`from typing import Any, List, Optional`) and add `from __future__ import annotations` before route definitions (line ~82 uses `Any`/`Optional` in annotations); add a CI smoke step running `python -c "from main import app"` inside `Backend/Dockerfile` (`python:3.12-slim`) | FastAPI boots cleanly on Python 3.12 and 3.14; container import smoke passes |
| 0.2 | **Fail-closed environment & production boot (`ADM16-GAP-01`, `ADM01-GAP-02`, `ADM00-GAP-04`):** In `Backend/core/config.py:132-156`, make `ENVIRONMENT` explicit (`development` / `staging` / `production`) with **no silent fallback** to dev admin credentials, demo seeds, or weak JWT secrets when `ENVIRONMENT` is unset; require `ALLOW_LOCAL_DEV_DEFAULTS=true` to enable dev defaults; set `ENVIRONMENT=production` in `Backend/Dockerfile` and `Backend/start-prod.sh`; refuse to boot in production if `JWT_SECRET`, `SUPERADMIN_PASSWORD_HASH`, or Firebase credentials are missing/weak | Production never fails open to dev admin credentials; `/ready` fails (`503`) if Firestore is in `memory_fallback` while `ENVIRONMENT=production` |
| 0.3 | **Harden SuperAdmin auth, JWT claims & demo guard (`ADM01-GAP-02`/`03`/`06`, `ADM00-GAP-06`):** Add per-IP + per-identity login throttling (`429` with `Retry-After`), optional TOTP MFA hook (per §K.1), short admin access TTL (e.g., 1h vs 24h per decision) with explicit refresh/re-login, remove bogus `parent_id: "superadmin_root"` claim, unify TTL metadata; gate `POST /api/superadmin/demo-session` behind non-production env + explicit enable flag (or remove in prod) | Brute-force blocked; JWT contains only valid claims; prod demo-session disabled |
| 0.4 | **Unify auth stacks & lock internal vector/embedding routes (`ADM06-GAP-01`/`02`, `ADM20-GAP-05`):** Introduce one canonical principal dependency (`get_current_principal`) returning normalized `{uid, role, student_id, parent_id}` across all three auth stacks (`Bearer` JWT, Firebase ID token, session cookie); apply `require_superadmin` to all **8** `/api/vector-search/*` and `/embeddings/*` routes (or disable them if unused — §K.1); normalize privileged-action checks across routers | Student/Parent JWTs receive `403` on all 8 internal routes; one principal contract across routers |
| 0.5 | **Protect in-flight payments & plan entitlements (`ADM07-GAP-01`/`02`, `ADM07-GAP-04`, `ADM09-GAP-01`, `STU18-GAP-04`–`07`):** On `PUT /api/superadmin/plans/{plan_id}`, validate against existing `transactions` in `created`/`pending` state — keep order-time `amount`/`currency`/`plan_snapshot` immutable at order creation and grandfather in-flight orders (or block price edits while pending orders exist); preserve active subscribers' entitlements when `is_active=false` (grandfather until `end_date`); reject `price_inr <= 0` for paid plans (`422`); record `refund.created`/`refund.processed` webhooks; align `/overview` and `/payments/report` revenue definitions | Editing plan price never strands a captured payment; deactivating a plan never strips paid access; zero-rupee paid plans rejected |
| 0.6 | **Repair User Directory scalability & safe admin mutations (`ADM03-GAP-01`/`03`/`04`/`05`, `ADM03-GAP-06`):** Replace N+1² `/users` fan-out with paginated `parents`/`students` queries (`limit`/`offset`/`cursor`, indexed filters, bounded batch `get_all` only for the current page); add Pydantic discriminated `UserActionRequest` with target-existence validation (`404`), idempotency keys, and explicit `amount_paid: 0`, `granted_by`, `reason` on manual `grant_premium` (never fake `799900` or `auto_renew: true`); bound `award_xp` (`ge=0, le=...`, atomic increment, real league points or remove fake `640`); make `reset_chat_cap` use the same IST/UTC day key as `hermes_router`; add audited `suspend_user` / `activate_user` / `revoke_sessions` if approved | `/users` reads bounded to O(page_size); manual grants never masquerade as paid revenue; no `500` on bad XP input |
| 0.7 | **Canonical submissions store & sanitized monitoring feeds (`ADM04-GAP-01`/`02`, `ADM14-GAP-02`, `ADM20-GAP-03`):** Unify submission analytics on `diagnostic_tests.results` (or dual-write `test_submissions` transactionally — §K.1) so `/workflow-stats` `submissions_24h` and Student Monitoring reflect real submissions; replace raw full-document list responses with sanitized summary DTOs (strip `correct_answer`, `solution`, full schedules); add `student_id` filter, deterministic `order_by created_at desc`, and `limit`/`offset` pagination | Real 24h submission counts; zero answer keys or heavy blobs leaked in list endpoints |
| 0.8 | **SuperAdmin family-read parity & entitlement consistency (`ADM05-GAP-01`/`02`):** Allow `role == "superadmin"` (with audit log entry) in `_enforce_parent_ownership` / `_enforce_child_ownership` for read-only Parent/child 360° views; share one `_effective_sub_status` resolver across `/users`, `/subscriptions`, and `/overview` (active, expired, cancelling, revoked, student-owned Premium) | Admin can inspect linked family views without impersonating a Parent; `/users` and `/subscriptions` never disagree |
| 0.9 | **Transactional `system_config`, AI config effectiveness & middleware order (`ADM16-GAP-02`/`04`, `ADM13-GAP-01`/`03`, `ADM00-GAP-02`):** Persist `system_config` in Firestore with `expected_version` optimistic locking (`409` on conflict) and honest `503` on write failure; wire all 8 knobs (or remove dead ones per §K.1) into enforcing services with a short-TTL cross-worker cache invalidation; expose all 8 AI keys incl. editable `gemini_model` with one canonical default (`gemini-2.5-flash-lite` vs `gemini-3.5-flash-lite` — §K.1); in `main.py` register CORS **outermost** (before `RateLimitMiddleware`), stop trusting spoofable `X-User-ID` for anonymous clients, use trusted-proxy IP extraction, exempt `/health`/`/ready`, and enforce `maintenance_mode` (exempting admin + webhooks) and shared/distributed rate limiting if multi-worker | Config changes take effect across workers without restart; `409`/`503` surfaced honestly; `429` responses include CORS headers |
| 0.10 | **Non-destructive Question, Cutoff, Flashcard & Syllabus writes (`ADM12-GAP-01`/`02`/`06`, `ADM10-GAP-01`/`03`, `ADM11-GAP-01`/`02`/`04`):** Make `PUT /questions/{id}` a partial patch (preserve `status` unless `publish` called, preserve `official`, `sourceRef`, `videoSolutionUrl` — never fabricate video solutions); fix CSV `negativeMarks` default (`+1` → `-1` or explicit column), default `published=false`, and parse NAT answers; persist custom PYQ tests (`_CPYQB_STATE`) and question store in Firestore; merge cutoff updates per `(branch, year, category)` and return `404` on unknown branch; return `503` on flashcard Firestore write failure; restrict `/hermes/admin/seed-topics` `force=true` to SuperAdmin, chunk batches, and populate NEET-UG & MHT-CET micro-topics (§K.1); dry-run migration before changing `mt_*` hash keys | Question edits never wipe metadata; CSV imports never auto-publish with positive negative marks; cutoffs/cards fail honestly |
| 0.11 | **Audit integrity & moderation queue repair (`ADM17-GAP-01`–`04`, `ADM18-GAP-01`/`02`/`04`, `ADM02-GAP-05`):** Emit `audit_events` for security incidents (login failures, `403`s sampled, rate limits) and privileged mutations with `outcome="success"` **only after** the mutation commits (`outcome="failure"` otherwise); add structured `actor_id`, `target_id`, `request_id`, redacted diff; back `GET /system-config` recent audit & Dashboard audit trail with a paginated `GET /api/superadmin/audit-events` (if approved) instead of full scans / worker memory; fix `superadmin_router.py:1602` orphan report resolution (resolve memory-only reports without writing orphan Firestore docs), paginate/sort `pyq_reports`, return `409` on re-resolve, and separate boolean `success` from `report_status: "resolved"` | Audit trail is durable, tamper-evident-ready, and never records false successes; orphan report resolution creates zero orphan docs |

- **Wave 0 testing requirements:** `pytest Backend/tests/` on Python **3.12 & 3.14** (new tests: Docker `from main import app` smoke, fail-closed `ENVIRONMENT` matrix, prod `/ready` `503` on `memory_fallback`, admin login `429`, demo-session disabled in prod, all 8 vector/embedding routes `403` for Student/Parent, in-flight Razorpay order capture after plan price edit, plan deactivation preserves active entitlements, `/users` Firestore read-count bound, `award_xp` bounds & atomicity, sanitized monitoring lists contain no `correct_answer`, SuperAdmin family read audit, `system_config` `409` version conflict & cross-worker reload, CORS header present on `429`, `PUT /questions/{id}` preserves `official`/`sourceRef`, CSV NAT/`published=false`, cutoff sibling-category preservation, orphan report resolve leaves 0 orphan docs, failed mutation emits `outcome="failure"`).
- **Wave 0 acceptance criteria:** Container boots on `python:3.12-slim`; production fails closed without secrets; all P0/P1 backend tests green; zero cross-role access on the 8 internal routes; list endpoints bounded & sanitized; OpenAPI diff backward-compatible or explicitly documented in §F.
- **Potential risks:** Fail-closed env or stricter `403`s can break local dev scripts or Web calls that relied on open routes (ship `.env.example` update + Wave 1 client fixes in the same train); cutoff/topic key migrations can orphan existing progress if run without a dry-run report.

---

### WAVE 1 — Web Shell/Guards, Flutter Session/Router & Typed API Clients

- **Objective:** Establish refresh-safe, role-isolated navigation, lossless error/envelope handling, and complete typed API clients on Web and Flutter before rebuilding admin screens.
- **Gap IDs addressed:** `ADM19-GAP-01`–`05`, `ADM01-GAP-01`/`04`/`05`, `ADM00-GAP-01`, `ADM20-GAP-01`/`02`/`03` (client DTOs), `ADM06-GAP-06` (RBAC matrix harness), `ADM02-GAP-02`/`04` (client `status:false` & health types), `ADM03-GAP-02` (client pager/search state), `ADM04-GAP-03`/`04` (client filters/pager), `ADM12-GAP-03` (client search debounce/pager), `ADM13-GAP-05` (client feed filters), `ADM16-GAP-03`/`05`/`06` (client cache/banner/dead notice), `ADM17-GAP-05` (client audit removal), `ADM18-GAP-06` (client form labels), `ADM00-GAP-05` (typed client completion).
- **Files to modify / create:**
  - `Frontend_Website/src/App.tsx`, `Frontend_Website/src/components/{AppShell,RequireSuperadmin}.tsx` (or `superadmin/components/RequireSuperadmin.tsx`)
  - `Frontend_Website/src/superadmin/{api.ts,types.ts,SuperadminPanel.tsx,SuperadminSecurityNotice.tsx,localAudit.ts}`
  - `Frontend_Website/src/pages/{LandingAndAuth.tsx,SuperAdminPortal.tsx}`
  - `Android_App/lib/core/session/` (`Session`, `Role.superadmin`, secure storage), `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/core/network/{auth_interceptor,api_error_mapper,dio_client}.dart`
  - `Android_App/lib/features/superadmin/data/{datasources,repositories,models}/` (new feature module)
- **Dependencies:** Wave 0 contract shapes confirmed (Steps 0.1–0.4, 0.7, 0.9, 0.11).

| Step | Implementation task | Expected output |
|---|---|---|
| 1.1 | **Unify Web SuperAdmin shell & remove duplicate nav (`ADM19-GAP-01`/`03`/`04`):** Render a single `AppShell` admin variant (sidebar + topbar + mobile drawer) with the 14 canonical SuperAdmin destinations (§`19_SUPERADMIN_NAVIGATION_MAP.md`); delete the duplicate `SuperadminPanel` tab rows from every page; fix active-link longest-prefix matching, white-on-white badges, and hide Student/Parent-only header/footer links (`Onboarding`, child switcher); register canonical routes for Subscriptions, Plans, Payments, Content, Syllabus, Questions, Issues, AI Config, Analytics, Settings, Audit, Roles + an **in-shell 404** | One consistent navigation bar; direct URL load & refresh highlight the correct item; unknown admin paths render an in-shell 404 |
| 1.2 | **Fix Web route guard, token storage & real logout (`ADM19-GAP-02`, `ADM01-GAP-01`/`05`):** Make `RequireSuperadmin` check token expiry proactively: unauthenticated/expired → `replace` redirect to `/superadmin/login?redirect=<encoded_path>` (never push an error card before login); allow only `/superadmin/*` return URLs (open-redirect safe); switch admin JWT storage from persistent `localStorage` to per-tab `sessionStorage` (or httpOnly cookie per §K.1), remove any hardcoded dev password from `AuthProvider`; make Web Logout call `POST /api/superadmin/logout` before clearing local state | Deep links survive login; expired token redirects cleanly; logout revokes server token |
| 1.3 | **Complete typed Web `superadmin/api.ts` & remove dead code (`ADM20-GAP-01`, `ADM00-GAP-05`, `ADM16-GAP-03`/`06`, `ADM17-GAP-05`):** Add typed wrappers for all **36/36** `/api/superadmin/*` endpoints (plus shared assignment endpoints); add a shared response/error normalizer handling `{detail: string}`, `{detail: [...]}` (`422`), `{error: "RATE_LIMIT_EXCEEDED", retry_after}` (`429`), and `{status: false, errors}` (`503`/outage); replace `SuperadminSecurityNotice`'s hardcoded "Demo Data Environment" banner with real environment/maintenance status; add a targeted `no-store` exception for `/public-stats` while keeping admin responses uncached; mark dead `SuperAdminPortal.tsx` (939 lines), `BlockingNotice.tsx`, and `localAudit.ts` for removal **only after owner deletion approval** (§K.1) | Zero ad-hoc `fetch` calls in admin pages; honest environment banner; no forgeable `localStorage` audit entries |
| 1.4 | **Add Flutter `Role.superadmin`, session & interceptors (`ADM00-GAP-01`, `ADM01-GAP-04`, `ADM06-GAP-06`, `ADM19-GAP-05`):** Extend `Session`/`Role` with `superadmin`; update cold-start role resolution so an admin JWT routes to `/superadmin` (never Parent); update `AuthInterceptor` to attach the admin Bearer token, skip token attachment on `/superadmin/login` & `/demo-session`, parse dual `detail` + `429` envelopes in `ApiErrorMapper`, and clear admin session on `401`/`403` | Admin login persists across app restart; Student/Parent/Admin sessions never cross portals |
| 1.5 | **Build Flutter `SuperAdminShellPage` & typed admin repositories (`ADM19-GAP-04`/`05`, `ADM20-GAP-01`/`02`):** Add `StatefulShellRoute.indexedStack` with 5 primary tabs (`Dashboard`, `Users`, `Subscriptions`, `Content`, `More`) + drawer/rail for all 14 modules and `errorBuilder`; create `SuperAdminRemoteDataSource` + `SuperAdminRepository` with freezed/json_serializable DTOs matching Wave 0 sanitized responses and normalized snake/camelCase mapping; implement `SuperAdminRouteGuard` | Every admin route resolves on phone & tablet; typed repositories compile with null-safe DTOs |

- **Wave 1 testing requirements:** Web `tsc --noEmit` + `vite build`, real DOM tests (Vitest + React Testing Library — **not** `readFileSync` string checks) for guard redirect, `?redirect=` round-trip, single nav bar, active prefix, and `429`/`status:false` error mapping; Flutter `flutter analyze`, route-table & cold-start role tests (`superadmin` JWT → `/superadmin`), `ApiErrorMapper` tests.
- **Wave 1 acceptance criteria:** `flutter analyze` clean; Web production build succeeds; SuperAdmin deep link → login → returns to exact URL; Student/Parent tokens cannot render admin routes; all 36 endpoints callable via typed clients.
- **Potential risks:** Moving token storage from `localStorage` to `sessionStorage` signs out existing admin tabs on deploy (expected security improvement — document in release notes).

---

### WAVE 2 — Dashboard, User Directory, Parent 360°, Student 360° & Roles UI (`ADM-02`–`ADM-06`)

- **Objective:** Deliver accurate, drill-down operational visibility and safe user/family administration on Web and Flutter.
- **Gap IDs addressed:** `ADM02-GAP-01`–`07`, `ADM03-GAP-02`/`06`/`07`/`08`, `ADM04-GAP-03`–`07`, `ADM05-GAP-03`–`06`, `ADM06-GAP-03`/`04`/`05`/`06`.
- **Files to modify / create:**
  - `Frontend_Website/src/superadmin/pages/{SuperAdminDashboard,SuperAdminUsers,SuperAdminSubscriptions}.tsx` + new `SuperAdminStudentDetail.tsx`, `SuperAdminParentDetail.tsx`, `SuperAdminRoles.tsx`
  - `Android_App/lib/features/superadmin/presentation/pages/{admin_dashboard_page,admin_users_page,admin_user_detail_page,admin_student_360_page,admin_parent_360_page,admin_roles_page}.dart`
- **Dependencies:** Wave 0 Steps 0.6–0.8; Wave 1 clients; §K.1 Wave 2 decisions.

| Step | Implementation task | Expected output |
|---|---|---|
| 2.1 | **Truthful Dashboard & health pills (`ADM02-GAP-01`–`07`):** Consume bounded `/overview`; render explicit error/retry cards on `status:false` or `503` instead of zeroed KPIs; label revenue & active-premium KPIs with their exact definition (§K.1); map real Firestore/Auth/Gemini/mock-mode health (cached Gemini probe) with honest "Checking"/"Degraded" states; update `types.ts` to include all health/distribution fields; add Concept-Wall pagination & distribution empty states; gate Demo Seed to non-prod only; replace in-memory audit slice with durable `audit-events` feed | Dashboard never shows fake zeros or permanently amber "UNKNOWN" health pills |
| 2.2 | **Server-paginated User Directory & confirmed actions (`ADM03-GAP-02`/`06`/`07`/`08`):** Replace first-50 cap with server-side search + `limit`/`offset` pager; show loading/empty/error states without fabricated defaults; replace native `prompt()` with accessible, focus-trapped confirmation dialogs showing target name/ID and required reason (grant plan choice, XP amount bounds, chat-cap reset, suspend/activate, revoke sessions); fix `Invalid Date` formatting; remove duplicate local audit writes; complete Flutter `AdminUsersPage` & `AdminUserDetailPage` | Admin can search/page all users and perform safe, confirmed, audited mutations |
| 2.3 | **Student 360° & Parent 360° drill-downs (`ADM04-GAP-03`–`07`, `ADM05-GAP-03`–`06`):** Fix monitoring columns/filters to match real persisted schema; add `student_id` filter + pager; replace misleading "LIVE MONITORING ACTIVE" badge with last-synced timestamp; add pipeline remediation actions (e.g., retry analytics — if approved); add `/superadmin/students/{id}` & `/superadmin/parents/{id}` 360° views using authorized family reads; replace one-click unconfirmed `Revoke`/`Grant Premium`/plan-disable with confirmation modals; add search/pager to Subscriptions; surface broken-link repair guidance (OTP relink vs admin relink per §K.1) | Admin can trace any student's tests/submissions and any parent's children, plan, and billing state without one-click accidents |
| 2.4 | **Role & Permission reference & status management (`ADM06-GAP-03`–`06`):** Publish the canonical RBAC matrix (roles × route groups × privileged actions) in `SuperAdminRoles` + Flutter `AdminRolesPage`; if approved, add SuperAdmin-only role/suspend management backed by Firebase custom claims + `users/{uid}.role` sync and non-canonical JWT claim cleanup; enforce uniform privileged-action policy | Admins have an in-app RBAC reference; role changes propagate to Firebase claims and FastAPI consistently |

- **Wave 2 testing requirements:** Widget + Web DOM tests for `status:false` outage card (no `0` KPIs), user search/page >50 records, confirmation dialog cancel vs confirm, Student/Parent 360° RBAC (`403` for Parent/Student), and cross-endpoint plan-status parity (`/users` == `/subscriptions`).
- **Wave 2 acceptance criteria:** `/users` renders >50 parents/students via pagination; zero native `prompt()` calls; Parent 360° matches `/users` status; dashboard shows honest outage state when Firestore emulator is stopped.

---

### WAVE 3 — Subscription Plans, Subscription Monitoring & Payments UI (`ADM-07`–`ADM-09`)

- **Objective:** Provide safe commercial controls with full billing transparency and in-flight payment protection.
- **Gap IDs addressed:** `ADM07-GAP-03`/`04`/`05`/`06`, `ADM08-GAP-01`–`05`, `ADM09-GAP-01`–`06`, plus shared `STU18-GAP-02`–`09`.
- **Files to modify / create:**
  - `Frontend_Website/src/superadmin/pages/{SuperAdminPlans,SuperAdminSubscriptions,SuperAdminPayments}.tsx`
  - `Android_App/lib/features/superadmin/presentation/pages/{admin_plans_page,admin_subscriptions_page,admin_payments_page}.dart`
- **Dependencies:** Wave 0 Step 0.5; §K.1 Wave 3 decisions.

| Step | Implementation task | Expected output |
|---|---|---|
| 3.1 | **Safe Plan Editor (`ADM07-GAP-03`–`06`):** Compute displayed savings dynamically from base vs override price (remove contradictory hardcoded strings in `subscription_plans.json`); block `₹0` paid plans (`422` surfaced inline); warn before price edits when in-flight pending orders exist; show override metadata (`updated_by`, `updated_at`, `base_price`); add confirmation dialog for edits & plan deactivation; support duration/feature editing or plan CRUD only if approved (§K.1) | Plan edits show exact subscriber/payment impact and never break checkout |
| 3.2 | **Subscription Monitoring with real states (`ADM08-GAP-01`–`05`):** Populate `Pending` (open Razorpay orders / incomplete checkout) and `Cancelled`/`Revoked` from real state transitions (or relabel tabs per §K.1); add validated `status` filter, search, and pager beyond 200 rows; decouple loaders so one failed section doesn't blank the page; add drill-down to Parent 360° + expiring-soon filter; display hourly expiry sweeper status if approved | All subscription tabs return truthful counts; admins can find expiring/cancelling accounts |
| 3.3 | **Payments & Revenue workspace (`ADM09-GAP-01`–`06`):** Replace misleading "Pending Revenue" with `Pending Checkouts (24h)` (primary KPI per §K.1); add date range, status, plan, and `account_id` filters + pagination; surface `error_message`, full `payment_id` (copyable), refund state, and decoupled error cards; add revenue time-series, per-plan breakdown, AOV, conversion, and audited CSV export if approved (§K.1); implement Flutter `AdminPlansPage`, `AdminSubscriptionsPage`, `AdminPaymentsPage` | Revenue figures reconcile across Dashboard & Payments; failed/refunded payments are fully auditable |

- **Wave 3 testing requirements:** Edit plan price while fixture `O1` is pending → capture `O1` → verify original amount charged & Premium granted; deactivate plan → active subscriber keeps Premium; filter payments by `account_id` & date range; CSV export matches filtered rows; Flutter/Web widget tests for confirmation & error states.
- **Wave 3 acceptance criteria:** Zero stranded in-flight payments; `Pending`/`Cancelled` tabs match backend state machine; Dashboard & Payments Report show identical gross/net revenue for the same window.

---

### WAVE 4 — Content, Syllabus, Question Bank, Issue Moderation & Assignments UI (`ADM-10`–`ADM-12`, `ADM-18`)

- **Objective:** Make academic CMS safe, durable, chapter-aware, and role-consistent, and give moderators a first-class issue queue.
- **Gap IDs addressed:** `ADM10-GAP-02`/`04`–`07`, `ADM11-GAP-03`/`05`/`06`, `ADM12-GAP-03`–`08`, `ADM18-GAP-03`/`05`/`07`.
- **Files to modify / create:**
  - `Frontend_Website/src/superadmin/pages/{SuperAdminContent,SuperAdminSyllabus,SuperAdminQuestions,SuperAdminAssessments,SuperAdminIssues}.tsx`
  - `Android_App/lib/features/superadmin/presentation/pages/{admin_content_page,admin_syllabus_page,admin_questions_page,admin_assessments_page,admin_issues_page}.dart`
- **Dependencies:** Wave 0 Step 0.10 & 0.11; §K.1 Wave 4 decisions.

| Step | Implementation task | Expected output |
|---|---|---|
| 4.1 | **Durable PYQ, Cutoffs & Flashcards (`ADM10-GAP-02`/`04`–`07`):** Move PYQ PDF uploads from ephemeral local disk to Firebase/GCS Storage with retrieval URL, streaming multipart size check (no full-RAM buffering), and remove or implement the `POST /pyq-documents` `400` stub; replace hardcoded 2023–2025 years & add MHT-CET categories; validate CMS inputs; surface Flashcard write `503`s and add `PUT /flashcards/{id}` if approved; remove pre-filled sample content; add Study Material CMS only if approved (§K.1) | Uploaded PYQ PDFs survive redeploys and can be downloaded by Students; cutoff edits preserve sibling categories |
| 4.2 | **Syllabus tree & honest coverage (`ADM11-GAP-03`/`05`/`06`):** Build an exam → subject → chapter → micro-topic tree view with search and (if approved) topic CRUD; show real per-exam weightages after chapter-aware key migration; label `/pyq-coverage` accurately as a PYQ histogram (or add true syllabus-vs-PYQ coverage) with visible error states | Admin can verify NEET-UG & MHT-CET topics exist before publishing diagnostics |
| 4.3 | **Question Bank & Assessments (`ADM12-GAP-03`–`08`):** Debounce search (300ms) + server pagination beyond 50 questions; add unpublish confirmation; validate question inputs & typed publish body; switch `/assessments` from in-memory dicts to Firestore `assignments` with correct key casing; **fix role-UI inversion (`GAP-015`):** add the **Create Assignment** builder to SuperAdmin (SuperAdmin-only per `GAP-015`, or linked-Parent if owner changes policy) while removing/gating the broken Parent builder (`PAR00-GAP-03`); accessible drawers (focus trap + Escape) | SuperAdmin can create, edit, publish/unpublish, and assign questions without losing metadata |
| 4.4 | **Dedicated Issue Moderation queue (`ADM18-GAP-03`/`05`/`07`):** Promote moderation out of the Question Bank tab into `/superadmin/issues` with status tabs (`Open`, `In Review`, `Resolved`, `Dismissed`), question preview, reporter context (sanitized), and labeled inputs; style errors red (not green); handle `409` already-resolved gracefully; support general support tickets only if `ADM18-GAP-05` backend is approved | Moderators resolve PYQ issues from a paginated, previewable queue on Web & Flutter |

- **Wave 4 testing requirements:** Upload >10MB PYQ PDF → verify streaming size limit & GCS retrieval URL; edit question → publish state & `sourceRef` preserved; CSV import NAT + MCQ → `published=false`, `negativeMarks=-1`; SuperAdmin creates assignment → linked Student receives & submits it; resolve memory-only report `R2` → zero orphan Firestore doc.
- **Wave 4 acceptance criteria:** Zero data loss on question/cutoff/flashcard edits; assignment builder works only for authorized role; moderation queue paginates and previews real questions.

---

### WAVE 5 — AI Config & Monitoring, System Analytics, System Settings, Audit Logs, Optional Announcements & Light Lavender Theme (`ADM-13`–`ADM-17`, `ADM-15`)

- **Objective:** Give operators live control over AI/platform governance, durable security auditability, real analytics, and a consistent Light Lavender Glassmorphism UI.
- **Gap IDs addressed:** `ADM13-GAP-02`/`04`/`05`/`06`, `ADM14-GAP-01`–`06`, `ADM15-GAP-01`–`06` (optional / post-MVP), `ADM16-GAP-05`–`07`, `ADM17-GAP-03`–`07`, `ADM02-GAP-07` (theme), `GAP-06` (Play Billing decision), `GAP-07` (Light Lavender theme).
- **Files to modify / create:**
  - `Frontend_Website/src/superadmin/pages/{SuperAdminAiSettings,SuperAdminAnalytics,SuperAdminSettings,SuperAdminAudit,SuperAdminNotifications}.tsx`, `Frontend_Website/src/pages/LandingAndAuth.tsx`
  - `Android_App/lib/features/superadmin/presentation/pages/{admin_ai_page,admin_analytics_page,admin_settings_page,admin_audit_page}.dart`
  - Shared Flutter/Web theme tokens (`04_SHARED_MODULES/THEME_AND_DESIGN_SYSTEM.md` — Phase 5 dependency for shared primitives)
- **Dependencies:** Wave 0 Steps 0.2, 0.9, 0.11; §K.1 Wave 5 decisions.

| Step | Implementation task | Expected output |
|---|---|---|
| 5.1 | **AI Config & operational telemetry (`ADM13-GAP-02`–`06`):** Bind all 8 config knobs with dirty-state review & destructive-toggle confirmation; add versioned, read-only SOUL prompt viewer with changelog link; record real AI usage/latency/error/mock-mode metrics (or explicitly label mock/unavailable); show actual active Gemini model from server config (not hardcoded label); fix AI Results feed filters/pagination | Admins see whether Hermes/AI Hub are live or mocked, which model is active, and real error rates |
| 5.2 | **Real System Analytics & landing telemetry (`ADM14-GAP-01`–`06`):** Replace `LandingAndAuth.tsx` fabricated `?? 10` / `?? 17` telemetry fallbacks with real `/public-stats` values or hide the bar when unavailable; cache/rate-limit `/public-stats`; add DAU/WAU/MAU, growth & funnel time-series if `/analytics/timeseries` is approved; align cross-endpoint metric definitions; build Flutter `AdminAnalyticsPage` | Public landing & admin analytics never display invented counts |
| 5.3 | **System Settings & durable Audit Logs (`ADM16-GAP-05`–`07`, `ADM17-GAP-03`–`07`):** Add system-info summary (version, commit, env, worker count, Firestore mode); build dedicated filterable/paginated Audit Log viewer (actor, action, target, outcome, date range) with redacted diff viewer and CSV/JSON export + retention policy (§K.1); remove any remaining `localAudit.ts` references | Security-relevant actions are searchable, durable, and exportable |
| 5.4 | **Optional Announcements & operational alerts (`ADM15-GAP-01`–`06`, post-MVP):** If approved for P2 launch: implement admin inbox/alerts for payment failures, AI outages, and new content reports + scoped broadcast composer with idempotency, consent, and audit; otherwise ship an honest "Planned post-MVP" placeholder or omit from MVP nav | No dead notification buttons; alerts reach SuperAdmin through the approved channel |
| 5.5 | **Apply Light Lavender Glassmorphism across all SuperAdmin surfaces (`ADM02-GAP-07`, `GAP-07`):** Replace amber/slate dark backgrounds, black inputs, and dark tables in every `SuperAdmin*.tsx`, drawer, modal, login, and Flutter admin page with shared Light Lavender tokens (`#F8F5FF` background, frosted white cards `blur(16px)`, `#30204F` primary / `#807394` secondary text, `#A78BFA→#6D45C6` gradient buttons); verify desktop, tablet & mobile layouts; resolve Play Billing policy (`GAP-06`) before store submission | Zero dark-theme remnants in SuperAdmin Web or Flutter; accessible contrast across all states |

- **Wave 5 testing requirements:** Toggle AI kill-switch → verify live Hermes request honors it without backend restart; stop Gemini key → health/telemetry shows degraded/mock honestly; query audit log by `target_id` & `outcome=failure`; visual + contrast check on all 14 admin routes in Light Lavender.
- **Wave 5 acceptance criteria:** Config changes propagate across workers within cache TTL; landing page shows zero hardcoded telemetry; every admin screen uses Light Lavender shared tokens.

---

### WAVE 6 — Full RBAC, E2E, Persistence, Performance QA & Handoff to `ADM-22`

- **Objective:** Prove end-to-end security, durability, and workflow correctness across Backend, Web, and Flutter before release sign-off.
- **Gap IDs addressed:** `ADM00-GAP-08`, `ADM19-GAP-06`, `ADM20-GAP-06`, `ADM06-GAP-06` (cross-router RBAC matrix), all residual verification gaps.
- **Files to modify / create:**
  - `Backend/tests/test_phase4_superadmin.py`, `Backend/tests/test_superadmin_security.py`, new `Backend/tests/test_superadmin_wave0_regressions.py` & `test_admin_rbac_matrix.py`
  - `Frontend_Website/test/superadmin*.test.{mjs,tsx}` (replace `readFileSync`-only assertions with real DOM/RTL tests)
  - `Android_App/test/features/superadmin/` & `Android_App/integration_test/` (replace fake-session-only checks with real router + repository + backend-emulator flows)
- **Dependencies:** Waves 0–5 complete.

| Step | Implementation task | Expected output |
|---|---|---|
| 6.1 | **Cross-role & cross-router RBAC matrix (`ADM06-GAP-06`, `ADM20-GAP-06`):** Parameterized pytest matrix over all 36 `/api/superadmin/*` endpoints + 8 vector/embedding endpoints + SuperAdmin-used shared endpoints, testing: valid SuperAdmin (`200`/`201`), unauthenticated (`401`), expired token (`401`), Student (`403`), Parent (`403`), revoked/suspended admin (`401`/`403`) | 100% of admin routes reject non-admin roles; OpenAPI ↔ Dart/TS DTO contract test passes |
| 6.2 | **Durability & multi-worker restart tests (`ADM00-GAP-03`/`08`):** Run 2 Uvicorn workers against the test Firestore project; mutate `system_config`, plans, questions, flashcards, and resolve reports → restart both workers → verify state, audit events, and entitlements persist identically on both workers | Zero state loss or per-worker drift after restart |
| 6.3 | **Performance & query-bound verification (`ADM02-GAP-01`, `ADM03-GAP-01`, `ADM09-GAP-03`, `ADM14-GAP-03`):** Seed 500 parents, 1,500 students, 5,000 transactions, 10,000 questions; assert Firestore read counts per request stay bounded (≤ page_size + small constant) and p95 latency meets targets (§J) | `/users`, `/overview`, `/payments/report`, `/questions` scale sub-linearly |
| 6.4 | **Real browser & device E2E verification (`ADM19-GAP-06`):** Execute the `ADM-22` manual + automated browser protocol on Chrome (desktop 1440px, tablet 768px, mobile 390px) and Android emulator/device against the production Web build + test backend; record screenshots & console logs; mark any unexecuted check `NOT VERIFIED` with exact steps | Evidence-backed handoff to `22_SUPERADMIN_TESTING_AND_ACCEPTANCE_CRITERIA.md` |

- **Wave 6 acceptance criteria:** All gates in §J pass; zero open P0/P1 defects; unverified items explicitly listed — never marked `COMPLETE AND VERIFIED` without runtime evidence.

---

## E. Complete Gap → Wave Traceability Matrix

### E.1 All 137 SuperAdmin Module Gaps + 3 Planning Gaps (`ADM00-GAP-01` … `ADM21-GAP-03`)

| Gap ID(s) | Priority | Confirmed Issue Summary | Implementation Wave / Step |
|---|---|---|---|
| `ADM00-GAP-01` | **P1** | Flutter has zero SuperAdmin support; `Session` cannot represent an admin | Wave 1 Steps 1.4–1.5 |
| `ADM00-GAP-02` | **P0/P1** | System Governance Config is dead & per-worker stale | Wave 0 Step 0.9 |
| `ADM00-GAP-03` | **P1** | Non-durable / per-worker CMS, assessments, payments scan & audit logs | Wave 0 Steps 0.7/0.9/0.10/0.11 + Wave 6 Step 6.2 |
| `ADM00-GAP-04` | **P1** | SuperAdmin login lacks throttling/MFA & fails open when `ENVIRONMENT` is unset | Wave 0 Steps 0.2–0.3 |
| `ADM00-GAP-05` | **P2** | Dead 939-line `SuperAdminPortal.tsx` & incomplete `superadmin/api.ts` | Wave 1 Steps 1.1/1.3 |
| `ADM00-GAP-06` | **P2** | "1-Click Demo Seed" calls unauthenticated `/demo-session` | Wave 0 Step 0.3 + Wave 2 Step 2.1 |
| `ADM00-GAP-07` | **P2/P3** | Dark amber/slate Web theme & client-only expiry blind spot | Wave 1 Step 1.2 + Wave 5 Step 5.5 |
| `ADM00-GAP-08` | **P2** | Missing tests for config effectiveness, multi-worker durability & Flutter RBAC | Wave 6 Steps 6.1–6.4 |
| `ADM01-GAP-01` | **P1** | Web SuperAdmin Logout never revokes token on backend | Wave 1 Step 1.2 |
| `ADM01-GAP-02` | **P1** | No login throttling/MFA, shared root identity & fail-open env defaults | Wave 0 Steps 0.2–0.3 |
| `ADM01-GAP-03` | **P2** | Admin JWT carries `parent_id: "superadmin_root"` & mismatched 24h vs 7d TTLs | Wave 0 Step 0.3 |
| `ADM01-GAP-04` | **P1** | Flutter session, router & interceptor cannot support SuperAdmin auth | Wave 1 Steps 1.4–1.5 |
| `ADM01-GAP-05` | **P2** | Web admin JWT in `localStorage`, hardcoded dev admin password in `AuthProvider`, no proactive expiry | Wave 1 Step 1.2 |
| `ADM01-GAP-06` | **P2/P3** | Unauthenticated `/demo-session` reseed button & dark login/logout styling | Wave 0 Step 0.3 + Wave 1 Step 1.1 + Wave 5 Step 5.5 |
| `ADM02-GAP-01` | **P1** | N+1 Firestore fan-out & full-collection scans block event loop | Wave 0 Step 0.2/0.7 + Wave 6 Step 6.3 |
| `ADM02-GAP-02` | **P1** | Firestore outages returned as HTTP `200` zeroed KPIs rendered as real zeros | Wave 0 Step 0.7 + Wave 1 Step 1.3 + Wave 2 Step 2.1 |
| `ADM02-GAP-03` | **P1** | "Total Revenue" & "Active Premium" KPIs inaccurate & disagree with Payments | Wave 0 Steps 0.5/0.8 + Wave 2 Step 2.1 |
| `ADM02-GAP-04` | **P2** | Health pills never show healthy, Gemini probe checks env only, TS types omit fields | Wave 1 Step 1.3 + Wave 2 Step 2.1 |
| `ADM02-GAP-05` | **P2** | Recent Server Audit Trail reads per-worker in-memory logs | Wave 0 Step 0.11 + Wave 2 Step 2.1 |
| `ADM02-GAP-06` | **P2** | Concept Walls lack drill-down/pagination; distribution bars lack empty states; Demo Seed always visible | Wave 2 Step 2.1 |
| `ADM02-GAP-07` | **P1** | Flutter Dashboard missing; dark Web styling & missing accuracy/outage tests | Wave 2 Step 2.1 + Wave 5 Step 5.5 + Wave 6 |
| `ADM03-GAP-01` | **P1** | Severe N+1² Firestore read amplification in `GET /users` | Wave 0 Step 0.6 |
| `ADM03-GAP-02` | **P1** | Broken pagination & search beyond first 50 parents/students | Wave 0 Step 0.6 + Wave 1 Step 1.5 + Wave 2 Step 2.2 |
| `ADM03-GAP-03` | **P1** | `grant_premium`/`revoke_premium`/`trigger_concept_wall` lack target validation & fake `799900`/`auto_renew:true` | Wave 0 Step 0.6 |
| `ADM03-GAP-04` | **P1** | `award_xp` unbounded, `500` on non-numeric, non-atomic, fake `640` league points | Wave 0 Step 0.6 |
| `ADM03-GAP-05` | **P2** | `reset_chat_cap` UTC vs server-local mismatch & no suspension/session revocation | Wave 0 Step 0.6 |
| `ADM03-GAP-06` | **P2** | Fabricated defaults & silent error masking in `/users` | Wave 0 Step 0.6 + Wave 2 Step 2.2 |
| `ADM03-GAP-07` | **P2** | Web native `prompt()`, inaccessible drawers, `Invalid Date`, duplicate local audit & dark theme | Wave 1 Step 1.3 + Wave 2 Step 2.2 + Wave 5 Step 5.5 |
| `ADM03-GAP-08` | **P1** | Flutter User Management missing & backend/Web test gaps | Wave 2 Step 2.2 + Wave 6 |
| `ADM04-GAP-01` | **P1** | Submissions monitoring & 24h stats read `test_submissions` (no production writer) | Wave 0 Step 0.7 |
| `ADM04-GAP-02` | **P1** | Monitoring lists return full raw documents incl. answer keys & full schedules | Wave 0 Step 0.7 |
| `ADM04-GAP-03` | **P1** | Monitoring table columns & filter options mismatch real persisted schema | Wave 1 Step 1.5 + Wave 2 Step 2.3 |
| `ADM04-GAP-04` | **P1** | Unsorted streams, no `student_id` filter & hard 50-row cap | Wave 0 Step 0.7 + Wave 2 Step 2.3 |
| `ADM04-GAP-05` | **P1** | No Student 360° drill-down & SuperAdmin blocked from Hermes student reads | Wave 0 Step 0.8 + Wave 2 Step 2.3 |
| `ADM04-GAP-06` | **P2** | Misleading "LIVE MONITORING ACTIVE" badge & missing pipeline remediation actions | Wave 2 Step 2.3 |
| `ADM04-GAP-07` | **P1** | Flutter Student Management missing, dark monitoring UI & shallow tests | Wave 2 Step 2.3 + Wave 5 Step 5.5 + Wave 6 |
| `ADM05-GAP-01` | **P1** | SuperAdmin locked out of all `/api/parent/*` family reads | Wave 0 Step 0.8 |
| `ADM05-GAP-02` | **P1** | Subscription status drift between `/users` & `/subscriptions` & missing Parent 360° | Wave 0 Step 0.8 + Wave 2 Step 2.3 |
| `ADM05-GAP-03` | **P1** | One-click unconfirmed `Revoke` & `Grant Premium` on Subscriptions | Wave 2 Step 2.3 |
| `ADM05-GAP-04` | **P2** | No search/pagination beyond 200 in Subscriptions; no per-parent payment filter; unconfirmed plan disable | Wave 2 Step 2.3 + Wave 3 Steps 3.2–3.3 |
| `ADM05-GAP-05` | **P2** | No admin remediation path for broken family links or orphaned subscriptions | Wave 2 Step 2.3 (§K.1 policy) |
| `ADM05-GAP-06` | **P1** | Flutter Parent Management missing, dark UI & missing parity/confirmation tests | Wave 2 Step 2.3 + Wave 5 Step 5.5 + Wave 6 |
| `ADM06-GAP-01` | **P1** | Three incompatible auth stacks, role vocabularies & principal return types | Wave 0 Step 0.4 |
| `ADM06-GAP-02` | **P1** | Internal-only vector-search & embedding routers have no role restrictions | Wave 0 Step 0.4 |
| `ADM06-GAP-03` | **P1** | No role/status management API/UI, missing Firebase custom-claims writer & non-canonical JWT claims | Wave 0 Steps 0.3/0.6 + Wave 2 Step 2.4 |
| `ADM06-GAP-04` | **P2** | Privileged-action policy drift across routers & client portals | Wave 0 Step 0.4 + Wave 2 Step 2.4 |
| `ADM06-GAP-05` | **P2** | No centralized RBAC reference UI or matrix endpoint | Wave 2 Step 2.4 |
| `ADM06-GAP-06` | **P1** | Flutter `Role` lacks `superadmin`, no Roles UI & no cross-router RBAC matrix test | Wave 1 Steps 1.4–1.5 + Wave 2 Step 2.4 + Wave 6 Step 6.1 |
| `ADM07-GAP-01` | **P0/P1** | Editing plan price/discount strands in-flight captured Razorpay payments | Wave 0 Step 0.5 |
| `ADM07-GAP-02` | **P1** | Deactivating a plan strips entitlements from active subscribers & falls back to wrong plan | Wave 0 Step 0.5 |
| `ADM07-GAP-03` | **P2** | Hardcoded price/savings strings in `subscription_plans.json` contradict live overrides | Wave 3 Step 3.1 |
| `ADM07-GAP-04` | **P2** | `₹0` paid plans allowed, creating a broken checkout trap | Wave 0 Step 0.5 + Wave 3 Step 3.1 |
| `ADM07-GAP-05` | **P2** | No plan CRUD/feature/duration editing; Web ignores override metadata & lacks confirmation | Wave 3 Step 3.1 |
| `ADM07-GAP-06` | **P1** | Flutter Plan Management missing, dark plan editor & missing payment-impact tests | Wave 3 Step 3.1 + Wave 5 Step 5.5 + Wave 6 |
| `ADM08-GAP-01` | **P1** | `Pending` & `Cancelled` subscription tabs always return `0` | Wave 0 Step 0.8 + Wave 3 Step 3.2 |
| `ADM08-GAP-02` | **P1** | Full-collection scans, missing filters, unvalidated `status` param & dead service variable | Wave 0 Step 0.8 + Wave 3 Step 3.2 |
| `ADM08-GAP-03` | **P1** | Monitoring table lacks drill-down/billing visibility, couples loaders & fires unconfirmed actions | Wave 2 Step 2.3 + Wave 3 Step 3.2 |
| `ADM08-GAP-04` | **P2** | No scheduled expiry sweeper & no expiring-soon renewal visibility | Wave 3 Step 3.2 (§K.1) |
| `ADM08-GAP-05` | **P1** | Flutter Subscription Monitoring missing, 200-row cap, dark UI & source-only tests | Wave 3 Step 3.2 + Wave 5 Step 5.5 + Wave 6 |
| `ADM09-GAP-01` | **P1** | Misleading "Pending Revenue", unrecorded refunds & Dashboard ↔ Report mismatch | Wave 0 Step 0.5 + Wave 3 Step 3.3 |
| `ADM09-GAP-02` | **P1** | No filters, date ranges, per-parent lookup, or pagination beyond 20 in Web UI | Wave 3 Step 3.3 |
| `ADM09-GAP-03` | **P1** | Full-collection in-memory stream & string sort on every payments request | Wave 0 Step 0.5 + Wave 6 Step 6.3 |
| `ADM09-GAP-04` | **P2** | No revenue time-series, per-plan breakdown, AOV, conversion rate, or CSV export | Wave 3 Step 3.3 (§K.1) |
| `ADM09-GAP-05` | **P2** | Ledger omits failure reasons & `payment_id`, truncates account IDs, mislabels `refunded`, couples loads | Wave 3 Step 3.3 |
| `ADM09-GAP-06` | **P1** | Flutter Payment & Revenue Analytics missing, dark UI & shallow happy-path tests | Wave 3 Step 3.3 + Wave 5 Step 5.5 + Wave 6 |
| `ADM10-GAP-01` | **P1** | College cutoff updates overwrite sibling categories for the year & silently `200` on unknown branches | Wave 0 Step 0.10 |
| `ADM10-GAP-02` | **P1** | PYQ PDFs stored on ephemeral local disk with no retrieval URL, pre-check RAM buffering & stub route | Wave 4 Step 4.1 |
| `ADM10-GAP-03` | **P1** | Flashcard CMS returns success on Firestore failure, lacks update endpoint & pre-fills sample content | Wave 0 Step 0.10 + Wave 4 Step 4.1 |
| `ADM10-GAP-04` | **P2** | Unvalidated CMS inputs, hardcoded 2023–2025 years & missing MHT-CET categories | Wave 4 Step 4.1 |
| `ADM10-GAP-05` | **P2** | No Study Material CMS | Wave 4 Step 4.1 (§K.1 — approval required) |
| `ADM10-GAP-06` | **P2** | Web drawers lack focus/Escape handling, duplicate local audit & dark theme | Wave 1 Step 1.3 + Wave 4 Step 4.1 + Wave 5 Step 5.5 |
| `ADM10-GAP-07` | **P1** | Flutter Content Management missing & missing durability/category-preservation tests | Wave 4 Step 4.1 + Wave 6 |
| `ADM11-GAP-01` | **P1** | NEET-UG & MHT-CET have zero syllabus micro-topics | Wave 0 Step 0.10 |
| `ADM11-GAP-02` | **P1** | Any Parent can force-reseed global syllabus; unchunked batch, orphan retention & stale-deploy skips | Wave 0 Step 0.10 |
| `ADM11-GAP-03` | **P1** | No syllabus/micro-topic CRUD API or dedicated admin tree view | Wave 4 Step 4.2 (§K.1) |
| `ADM11-GAP-04` | **P2** | Lossy `(subject, subtopic_name)` merge key drops chapter context & per-exam weightages | Wave 0 Step 0.10 + Wave 4 Step 4.2 |
| `ADM11-GAP-05` | **P2** | `/pyq-coverage` is a PYQ histogram, not syllabus-vs-PYQ coverage, and fails silently on Web | Wave 4 Step 4.2 |
| `ADM11-GAP-06` | **P1** | Flutter Subject & Syllabus Management missing, dark UI & missing syllabus tests | Wave 4 Step 4.2 + Wave 5 Step 5.5 + Wave 6 |
| `ADM12-GAP-01` | **P1** | Editing a question silently re-publishes drafts, strips `official` & wipes `sourceRef`; `POST` fakes video solutions | Wave 0 Step 0.10 |
| `ADM12-GAP-02` | **P1** | CSV import defaults `negativeMarks` to `+1`, forces `published=True`, drops NAT answers | Wave 0 Step 0.10 |
| `ADM12-GAP-03` | **P1** | Question CMS stuck at first 50 questions, no search debounce & unconfirmed unpublish | Wave 1 Step 1.5 + Wave 4 Step 4.3 |
| `ADM12-GAP-04` | **P1** | Role-UI inversion: SuperAdmin-only assignment creation (`GAP-015`) has Read-Only UI while Parents get `403` builder | Wave 4 Step 4.3 |
| `ADM12-GAP-05` | **P1** | `/assessments` reads in-memory dicts instead of Firestore `assignments`, wrong key casing | Wave 0 Step 0.7/0.10 + Wave 4 Step 4.3 |
| `ADM12-GAP-06` | **P1** | Local JSON question store lost on redeploy & inconsistent across workers; lists return full answer keys | Wave 0 Steps 0.7/0.10 |
| `ADM12-GAP-07` | **P2** | Unvalidated question inputs, untyped publish body & Web drawer a11y/dark theme | Wave 0 Step 0.10 + Wave 4 Step 4.3 + Wave 5 Step 5.5 |
| `ADM12-GAP-08` | **P1** | Flutter Test & Question Management missing & missing CMS regression tests | Wave 4 Step 4.3 + Wave 6 |
| `ADM13-GAP-01` | **P0/P1** | AI governance config is dead & per-worker stale, exposes only 5 of 8 keys & saves destructive toggles w/o confirmation | Wave 0 Step 0.9 + Wave 5 Step 5.1 |
| `ADM13-GAP-02` | **P1** | Zero AI operational monitoring (usage, errors, latency, mock-mode invisible); env-only health probe | Wave 0 Step 0.9 + Wave 5 Step 5.1 (§K.1) |
| `ADM13-GAP-03` | **P2** | Gemini model default drift across services & misleading "Active Gemini Model" label | Wave 0 Step 0.9 + Wave 5 Step 5.1 |
| `ADM13-GAP-04` | **P2** | Unversioned read-only SOUL prompt & embedded 100-row audit table blocking `/system-config` | Wave 0 Step 0.11 + Wave 5 Step 5.1 |
| `ADM13-GAP-05` | **P2** | AI Results Monitoring inherits analytics-feed schema, payload & pagination defects | Wave 0 Step 0.7 + Wave 1 Step 1.5 + Wave 5 Step 5.1 |
| `ADM13-GAP-06` | **P1** | Flutter AI Config & Monitoring missing, dark UI & missing effectiveness/telemetry tests | Wave 5 Step 5.1 + Wave 6 |
| `ADM14-GAP-01` | **P1** | Public landing "Live Telemetry Bar" displays fabricated hardcoded counts (`?? 10` / `?? 17`) | Wave 0 Step 0.7/0.11 + Wave 5 Step 5.2 |
| `ADM14-GAP-02` | **P1** | `/workflow-stats` dead on Web & computes `submissions_24h` from dead `test_submissions` | Wave 0 Step 0.7 + Wave 2 Step 2.1 |
| `ADM14-GAP-03` | **P1** | Unbounded full-collection scans & unauthenticated `/public-stats` cost/DoS amplifier | Wave 0 Step 0.7 + Wave 1 Step 1.3 + Wave 5 Step 5.2 |
| `ADM14-GAP-04` | **P2** | No growth, DAU/WAU/MAU, retention, or funnel time-series analytics | Wave 5 Step 5.2 (§K.1) |
| `ADM14-GAP-05` | **P2** | Cross-endpoint metric drift & no dedicated System Analytics view | Wave 2 Step 2.1 + Wave 5 Step 5.2 |
| `ADM14-GAP-06` | **P1** | Flutter System Analytics missing, dark UI & shallow analytics tests | Wave 5 Step 5.2 + Wave 6 |
| `ADM15-GAP-01` | **P3** | Admin Notifications & Announcements entirely unimplemented across backend, Web & Flutter | Wave 5 Step 5.4 (post-MVP unless P2 approved) |
| `ADM15-GAP-02` | **P2** | Existing `/api/v1` communication & inbox cannot be reused by SuperAdmin (dual-auth & teacher scope) | Wave 5 Step 5.4 (blocked by `GAP-01`) |
| `ADM15-GAP-03` | **P1/P2** | Notification preferences & email schedules have no dispatcher; SMTP unused for notifications | `PAR-19` Wave 5 Step 5.4 + Wave 5 Step 5.4 (shared) |
| `ADM15-GAP-04` | **P2** | No operational alerting for SuperAdmins on payment failures, AI outages, or new content reports | Wave 5 Step 5.4 (§K.1) |
| `ADM15-GAP-05` | **P3** | No persistence, audience targeting, idempotency, consent, or audit model for broadcasts | Wave 5 Step 5.4 (post-MVP) |
| `ADM15-GAP-06` | **P3** | Zero Web/Flutter UI & zero tests for Notifications & Announcements | Wave 5 Step 5.4 (post-MVP) |
| `ADM16-GAP-01` | **P0/P1** | Unsafe config defaults when `ENVIRONMENT` unset; neither `Dockerfile` nor `start-prod.sh` sets it | **Wave 0 Step 0.2 (first PR train)** |
| `ADM16-GAP-02` | **P1** | `maintenance_mode` & `rate_limit_per_minute` unenforced; per-worker limiter, spoofable `X-User-ID`, CORS-bypassed `429` | Wave 0 Step 0.9 |
| `ADM16-GAP-03` | **P1** | `SuperadminSecurityNotice` hardcodes false "Demo Data Environment" warning on every admin page | Wave 1 Step 1.3 |
| `ADM16-GAP-04` | **P1** | `PUT /system-config` has lost-update race & returns `200 OK` even when Firestore persistence fails | Wave 0 Step 0.9 |
| `ADM16-GAP-05` | **P2** | Blanket `Cache-Control: no-store` on `/api/*` blocks public-stats caching; no system-info summary endpoint | Wave 1 Step 1.3 + Wave 5 Step 5.3 |
| `ADM16-GAP-06` | **P3** | Dead `BlockingNotice.tsx` component & dark amber/slate System Settings UI | Wave 1 Step 1.3 + Wave 5 Step 5.5 |
| `ADM16-GAP-07` | **P1** | Flutter System Settings missing & missing middleware-order, fail-closed env & concurrency tests | Wave 0 Step 0.9 + Wave 5 Step 5.3 + Wave 6 |
| `ADM17-GAP-01` | **P1** | Security incidents & privileged mutations bypass `audit_events`; `outcome="failure"` never recorded | Wave 0 Step 0.11 |
| `ADM17-GAP-02` | **P1** | Audit events logged even when underlying mutation failed or is non-durable | Wave 0 Step 0.11 |
| `ADM17-GAP-03` | **P1** | Full-collection `audit_events` scan on every `/system-config` call; no dedicated audit API/filters/index | Wave 0 Step 0.11 + Wave 5 Step 5.3 |
| `ADM17-GAP-04` | **P2** | Unstructured audit schema without `target_id`, `actor_id`, `request_id`, or redacted diff | Wave 0 Step 0.11 + Wave 5 Step 5.3 |
| `ADM17-GAP-05` | **P2** | Write-only, forgeable `localAudit.ts` stores 500 entries in `localStorage` under hardcoded `'admin@eklavya.ai'` | Wave 1 Step 1.3 + Wave 5 Step 5.3 |
| `ADM17-GAP-06` | **P2** | No audit retention/TTL, export, or tamper-evidence | Wave 5 Step 5.3 (§K.1) |
| `ADM17-GAP-07` | **P1** | Flutter Audit Logs missing, unfilterable embedded Web audit slices & missing negative-audit tests | Wave 5 Step 5.3 + Wave 6 |
| `ADM18-GAP-01` | **P1** | Resolving a memory-only report writes an incomplete orphan Firestore document | Wave 0 Step 0.11 |
| `ADM18-GAP-02` | **P1** | Moderation queue hard-capped at 200, unsorted, unvalidated filter & merged with volatile worker memory | Wave 0 Step 0.11 |
| `ADM18-GAP-03` | **P1** | Moderation panel buried in Question Bank; lacks question preview, reporter context & status tabs; styles errors green | Wave 4 Step 4.4 |
| `ADM18-GAP-04` | **P2** | Unvalidated/unduplicated intake, silent re-resolution, response `status` collision & no reporter outcome | Wave 0 Step 0.11 + Wave 4 Step 4.4 |
| `ADM18-GAP-05` | **P2** | No general support / Parent ticket moderation channel | Wave 4 Step 4.4 (§K.1 — approval required) |
| `ADM18-GAP-06` | **P2** | Dark Web moderation panel & unlabeled input accessibility gaps | Wave 1 Step 1.5 + Wave 4 Step 4.4 + Wave 5 Step 5.5 |
| `ADM18-GAP-07` | **P1** | Flutter Support & Issue Management missing & missing orphan/pagination/moderation E2E tests | Wave 4 Step 4.4 + Wave 6 |
| `ADM19-GAP-01` | **P2** | Duplicate SuperAdmin navigation bars rendered on every admin page | Wave 1 Step 1.1 |
| `ADM19-GAP-02` | **P1** | Guard shows "Privileges Required" error card before login, pushes history, drops return URL & ignores JWT expiry | Wave 1 Step 1.2 |
| `ADM19-GAP-03` | **P2** | `AppShell` active-link prefix, white-on-white badges, mobile drawer & SuperAdmin-irrelevant links | Wave 1 Step 1.1 |
| `ADM19-GAP-04` | **P1** | Missing canonical routes for Phase 4 modules, no in-shell 404 & dead `SuperAdminPortal` import | Wave 1 Step 1.1 |
| `ADM19-GAP-05` | **P1** | Flutter SuperAdmin navigation absent & current router would classify an admin session as Parent | Wave 1 Steps 1.4–1.5 |
| `ADM19-GAP-06` | **P2** | Zero runtime navigation/RBAC tests for SuperAdmin on Web or Flutter | Wave 6 Steps 6.1/6.4 |
| `ADM20-GAP-01` | **P1** | Incomplete typed Web client (25/36) & zero Flutter admin API layer | Wave 1 Steps 1.3/1.5 |
| `ADM20-GAP-02` | **P1** | Envelope, casing, status-code & error-envelope drift across admin endpoints | Wave 0 Step 0.11 + Wave 1 Steps 1.3/1.5 |
| `ADM20-GAP-03` | **P1** | List endpoints return unsanitized full documents incl. answer keys & heavy blobs | Wave 0 Steps 0.7/0.10 |
| `ADM20-GAP-04` | **P1** | Untyped `dict` request bodies bypass OpenAPI schema validation | Wave 0 Steps 0.6/0.9/0.10 |
| `ADM20-GAP-05` | **P1** | 8 internal-only vector-search & embedding endpoints accept any Student/Parent JWT | Wave 0 Step 0.4 |
| `ADM20-GAP-06` | **P2** | Missing OpenAPI ↔ Dart/TS contract tests & stale router docstrings | Wave 6 Step 6.1 |
| `ADM21-GAP-01` | **P1** | Cross-persona shared backend files require one sequenced Wave 0 PR train | §B rule 2 + Wave 0 gate |
| `ADM21-GAP-02` | **P1** | Unresolved product/security policy decisions block Waves 0, 3 & 5 | §K.1 owner decisions |
| `ADM21-GAP-03` | **P2** | Full parity depends on unapproved additive endpoints, plugins & optional `ADM-15` module | §F + §K.1 owner approvals |

### E.2 Shared Master, Student & Parent Gaps Blocking SuperAdmin

| Shared Gap IDs | Priority | SuperAdmin Impact | Coordination / Wave |
|---|---|---|---|
| `PAR15-GAP-01` | **P0** | `payment_router.py` unimported `Any`/`Optional` crashes FastAPI on Python ≤3.13 / Docker | **Wave 0 Step 0.1 (first PR)** |
| `GAP-015` / `PAR00-GAP-03` | **P1** | Assignment creation restricted to SuperAdmin, but SuperAdmin UI is read-only & Parent UI calls it and gets `403` | Wave 4 Step 4.3 (with `PAR-19` Wave 5 Step 5.1) |
| `STU18-GAP-02`–`09` / `PAR15-GAP-03`–`04` | **P1**/P2 | Shared Razorpay order verification, `key_id`, webhook idempotency, renewal stacking & ledger timestamps | Wave 0 Step 0.5 (with `STU-23`/`PAR-19` Wave 0) |
| `GAP-01` / `ADM15-GAP-02` | **P1**/P2 | Dual-auth `/api/v1/*` stack blocks reuse of inbox/communication & creates 3 auth stacks | Wave 0 Step 0.4 (canonical principal); `/api/v1` deferred |
| `STU-09` P0 / `STU14-GAP-01`–`04` / `STU15-GAP-01`–`11` / `STU16-GAP-03`/`04`/`07` | **P0/P1** | Answer-key leaks, notebook cross-user leaks, schedule `500`s & Hermes quiz bugs corrupt Student Monitoring & Analytics | `STU-23` Wave 0/1 → verified in Wave 2 Step 2.3 & Wave 6 |
| `GAP-06` | **P1** (store release) | Razorpay direct checkout vs Google Play Billing policy for digital subscriptions on Android | Wave 5 Step 5.5 decision gate before Play release |
| `GAP-07` | **P2** | Light Lavender Glassmorphism design tokens across all portals | Wave 5 Step 5.5 (aligned with Phase 5 `THEME_AND_DESIGN_SYSTEM.md`) |
| `GAP-10` / `GAP-12` | P1/P2 | Missing composite Firestore indexes; SMTP/email provider configuration for OTP & reports | Wave 0 Step 0.11 + §G.3 |

---

## F. API Contract Freeze & Change Control

| Change type | Endpoints affected | Backward-compatibility rule |
|---|---|---|
| **Bug-fix status codes & error honesty** | `/api/superadmin/overview` (`200` zeroed KPIs → `503` or `200` + `status:false`/`errors` per §K.1), `/api/superadmin/flashcards` (`200`/`201` on failed write → `503`), `/api/superadmin/system-config` `PUT` (`200` on failed write / lost update → `503` / `409`), `/api/superadmin/pyq-reports/{id}/resolve` (silent re-resolve → `409`; response `status:true` collision → `success:true` + `report_status:"resolved"`), `/api/superadmin/users/action` (orphan/invalid target → `404`/`422`), `PUT /api/superadmin/cutoffs` (unknown branch `200` → `404`) | Restores truthful semantics; Web & Flutter error mappers must handle `409`/`503`/`errors` in the same release train |
| **Sanitized list responses** | `/questions`, `/questions/{id}`, `/analytics/*` monitoring feeds, `/hermes/admin/*`, `/users` | Remove `correct_answer`, full solutions, and heavy blobs from **list** endpoints; keep full detail on single-item `GET` for authorized editors; coordinate Dart/TS DTO updates in the same PR |
| **Additive request fields** | `/users/action` (`reason`, `idempotency_key`, `plan_id`), `/system-config` `PUT` (`expected_version`), `/plans/{id}` `PUT` (optional `duration_days`, `features` if approved), `/payments/report` (`account_id`, `from`, `to`, `cursor`), `/analytics/*` (`student_id`, `limit`, `offset`) | Optional fields with safe defaults; existing Web payloads continue to work |
| **Additive response fields** | `/users` & `/subscriptions` (`effective_status`, `student_owned_premium`), `/payments/report` (`error_message`, `razorpay_payment_id`, `amount_paise`), `/system-config` (`version`, `environment`, `maintenance_mode`), `/questions` (`total` alias alongside `totalCount` if normalized — §K.1) | Additive only; do not rename existing keys in-place without an alias/deprecation window |
| **Restricted internal routes** | All 8 `/api/vector-search/*` & `/embeddings/*` routes | Now require `role == "superadmin"` (or disabled); verify zero Web/Flutter Student/Parent callers before merging |
| **New endpoints (owner approval required — `ADM21-GAP-03`)** | `GET /api/superadmin/audit-events`, `GET /api/superadmin/ai/health`, `GET /api/superadmin/ai/usage`, `GET /api/superadmin/analytics/timeseries`, `GET /api/superadmin/syllabus`, `GET /api/superadmin/students/{child_id}`, `GET /api/superadmin/parents/{parent_id}`, `GET /api/superadmin/payments/timeseries`, `GET /api/superadmin/payments/export`, `POST /api/superadmin/tests/{id}/retry-analytics`, `PUT /api/superadmin/flashcards/{id}`, role/status endpoints, support tickets & broadcasts | Register in `20_SUPERADMIN_API_MAPPING.md` (and shared maps) **before** client integration; never create duplicate routes |
| **Behavioral policy (owner sign-off — `ADM21-GAP-02`)** | Plan edit grandfathering, plan deactivation entitlement retention, revenue definition, canonical submissions store, assignment creator role (`GAP-015`), syllabus key migration, AI config knobs & default Gemini model | **Do not merge** until the corresponding §K.1 decision is recorded |

---

## G. Firestore Data & Migration Safety Plan

1. **No automatic production migrations.** All development and QA run against the isolated test Firebase project (Setup C.2). Keep `firestore.rules` default-deny (`allow read, write: if false`); all admin reads/writes go through FastAPI with Firebase Admin SDK + audit logging.
2. **Existing-data repairs (each requires separate owner approval + dry-run report before touching real data):**
   - **Plan overrides & in-flight orders (`ADM07-GAP-01`):** Before enabling plan edits, snapshot `transactions` where `status in ("created", "pending")` and ensure each order stores immutable `plan_snapshot` / order-time `amount` so later `subscription_plans` edits never alter pending checkout verification.
   - **Orphaned moderation reports (`ADM18-GAP-01`):** Audit `pyq_reports` for incomplete documents created by memory-only resolutions (missing `question_id`/`exam_id`/`created_at`); produce a dry-run list before any cleanup — never bulk-delete automatically.
   - **Chapter-aware micro-topic keys (`ADM11-GAP-04`):** Changing `mt_*` hash inputs from `(subject, subtopic_name)` to `(exam, subject, chapter, subtopic_name)` affects `topic_mastery`, `hermes_sessions`, and `flashcards`. Run a read-only dry-run mapping old → new IDs, verify zero collisions, and provide a backward-compatible alias/lookup window before switching writers.
   - **`test_submissions` vs `diagnostic_tests.results` (`ADM04-GAP-01`):** If dual-write is chosen, backfill `test_submissions` from completed `diagnostic_tests.results` in the test project first; if single-source is chosen, update all readers and leave legacy docs untouched.
   - **Manual premium grants (`ADM03-GAP-03`):** Flag historical admin grants that carry fake `amount_paid: 799900` / `auto_renew: true` with `granted_manually: true` (additive flag) so revenue reports exclude them — never rewrite historical Razorpay `transactions`.
   - **Audit `system_config` schema (`ADM16-GAP-04`):** Add `version: 1`, `updated_at`, `updated_by` on first write after deploy; preserve existing keys.
3. **Indexes (`GAP-10`, `ADM17-GAP-03`, `ADM18-GAP-02`, `ADM04-GAP-04`):** Add composite indexes to `firestore.indexes.json` (additive only) for every compound query introduced or fixed — e.g., `audit_events: actor_id + created_at`, `audit_events: target_id + created_at`, `audit_events: outcome + created_at`, `pyq_reports: status + created_at`, `diagnostic_tests: student_id + created_at`, `transactions: account_id + created_at`, `transactions: status + created_at`, `questions: examId + subjectId + published + createdAt`, `subscriptions: effective_status + end_date` — and verify in the test Firebase project first.
4. **Audit retention & PII:** Redact OTPs, tokens, passwords, Razorpay signatures, and full student answers from `audit_events` diffs; apply the retention policy chosen in §K.1.

---

## H. PR Sizing & Definition of Done (For Developers / Coding Agents)

- **PR sizing:** One wave step (or one tightly coupled backend + Web/Flutter contract pair) per PR. Suggested sequence:
  - `PR-A00: fix(payment): import Any/Optional so FastAPI boots on Python 3.12`
  - `PR-A01: fix(config): fail-closed ENVIRONMENT, prod Dockerfile/start-prod.sh & ready check`
  - `PR-A02: fix(auth): unify principal, throttle superadmin login & lock 8 vector/embedding routes`
  - `PR-A03: fix(billing): grandfather in-flight orders & preserve entitlements on plan deactivation`
  - `PR-A04: fix(admin): bound /users reads & validate audited user actions`
  - `PR-A05: fix(admin): transactional versioned system_config, CORS/rate-limit order & live AI knobs`
  - `PR-A06: fix(cms): non-destructive question patch, safe CSV import, cutoff merge & durable storage`
  - `PR-A07: fix(audit): post-commit outcome auditing, paginated audit-events & orphan-free report resolve`
  - `PR-A08: feat(shell): single Web SuperAdmin shell, safe RequireSuperadmin redirect & 36/36 typed api.ts`
  - `PR-A09: feat(flutter): Role.superadmin, session/interceptor, SuperAdminShellPage & admin repositories`
  - `PR-A10`…`PR-A15`: Waves 2–5 feature screens (Web + Flutter per module)
- **Definition of Done for every PR:**
  1. Actual root cause fixed (no UI workaround masking a backend bug, no fabricated metric, no hardcoded success).
  2. Backend `pytest` (3.12 & 3.14) and/or Web DOM tests + `tsc`/build + `flutter analyze` & `flutter test` pass, including negative tests (wrong role, expired token, other user's resource, invalid input, offline/`503`, conflict `409`, refresh/restart).
  3. Shared-file changes coordinated with `STU-23` / `PAR-19` (`ADM21-GAP-01`).
  4. `20_SUPERADMIN_API_MAPPING.md` (and shared maps if applicable) updated in the same PR.
  5. No secrets, tokens, OTPs, or real user PII in code, logs, screenshots, or docs.
  6. Browser/device verification performed where possible; otherwise explicitly marked `NOT VERIFIED` with exact manual steps.

---

## I. Master Execution Checklist

- [ ] **Setup:** Backup branch, Python 3.12 + 3.14 test envs, isolated Firebase + Razorpay test keys + SMTP, fixtures ADM/P1–P4/S1–S5/O1/R1–R2, baseline test counts (§C)
- [ ] **Wave 0:** Docker import fix, fail-closed `ENVIRONMENT` + prod boot, admin login throttle/MFA + JWT cleanup + demo guard, unified principal + 8 internal routes locked, in-flight payment grandfathering + plan entitlement retention, bounded `/users` + validated admin actions, canonical submissions + sanitized lists, SuperAdmin family-read parity, transactional versioned `system_config` + live AI knobs + CORS/rate-limit order, non-destructive CMS/CSV/cutoff/syllabus writes, post-commit durable audit + orphan-free moderation (Steps 0.1–0.11)
- [ ] **Wave 1:** Single Web `AppShell` admin nav + canonical routes + in-shell 404, `RequireSuperadmin` `?redirect=` + proactive expiry + real `/logout` + per-tab storage, 36/36 typed `api.ts` + real env banner + `no-store` exception, Flutter `Role.superadmin` + `SuperAdminShellPage` + admin repositories (Steps 1.1–1.5)
- [ ] **Wave 2:** Truthful Dashboard KPIs/health/audit feed, server-paginated User Directory + accessible confirmation dialogs, Student 360° & Parent 360° drill-downs, RBAC reference & role/status management (Steps 2.1–2.4)
- [ ] **Wave 3:** Safe Plan Editor, real Pending/Cancelled/Expiring subscription monitoring, filterable Payments & Revenue workspace + CSV/time-series (if approved) (Steps 3.1–3.3)
- [ ] **Wave 4:** Durable PYQ Storage + Cutoffs + Flashcards, Syllabus tree & honest coverage, Question Bank pager + SuperAdmin Create Assignment builder, dedicated Issue Moderation queue (Steps 4.1–4.4)
- [ ] **Wave 5:** AI Config & live telemetry, real System Analytics + landing telemetry fix, System Info + filterable/exportable Audit Logs, optional Announcements/Alerts, Light Lavender re-theme + Play Billing decision (Steps 5.1–5.5)
- [ ] **Wave 6:** Full cross-router RBAC matrix, multi-worker restart durability, query-count/p95 performance bounds, real Chrome/tablet/Android E2E handoff to `ADM-22` (Steps 6.1–6.4)

---

## J. Testing & Acceptance Criteria (Wave Gates)

| Gate | Required evidence to pass |
|---|---|
| **Gate 0 → 1** | `from main import app` succeeds in `python:3.12-slim`; production boot fails closed without `ENVIRONMENT`/secrets and `/ready` returns `503` on `memory_fallback`; Student/Parent JWTs get `403` on all 8 vector/embedding routes; pending Razorpay order captures at original price after plan edit; deactivated plan preserves active subscriber access; `/users` read count bounded on 500-parent seed; failed mutations emit `outcome="failure"`; memory-only report resolve creates 0 orphan docs |
| **Gate 1 → 2** | Web `tsc` + `vite build` clean; `flutter analyze` clean; single admin nav bar; `/superadmin/payments` while logged out redirects to `/superadmin/login?redirect=%2Fsuperadmin%2Fpayments` and returns after login; Logout calls `/api/superadmin/logout`; `429` & `status:false` render honest error states; Flutter admin JWT cold-opens to `/superadmin` (not Parent) |
| **Gate 2 → 3** | Stopping test Firestore shows outage cards (never `0` KPIs); searching user #87 returns correct record; cancel/confirm dialogs work for grant/revoke/suspend; Student 360° & Parent 360° show matching plan status across `/users` and `/subscriptions` |
| **Gate 3 → 4** | `₹0` paid plan rejected; in-flight payment impact warning shown; `Pending`/`Cancelled` counts match real state; Payments filter by `account_id` + date range reconciles with Dashboard revenue; CSV export (if approved) matches filtered rows |
| **Gate 4 → 5** | Uploaded PYQ PDF retrievable after backend restart; editing a draft question keeps it unpublished and preserves `official`/`sourceRef`; CSV NAT import creates `published=false` questions with `-1` negative marks; SuperAdmin creates assignment → Student submits → visible in Assessments; orphan-free report resolution verified |
| **Gate 5 → 6** | Disabling Hermes in AI Config blocks new Hermes sessions across 2 workers within cache TTL; landing page shows real `/public-stats` or hides bar; audit log filters by `target_id` & `outcome=failure` and exports redacted CSV; zero dark-theme styling on any of the 14 admin routes |
| **Final Release Gate (`ADM-22`)** | 100% of `ADM-22` positive/negative/RBAC/persistence/performance/responsive tests pass on Android device & Web production build; unverified items explicitly listed |

---

## K. Risks, Open Decisions & Recommendations

### Confirmed Planning Gaps (`ADM21-GAP-01`–`03`)

1. **`ADM21-GAP-01` (P1 — Cross-persona shared-file contention without a single Wave 0 backend PR train):**
   - **Evidence:** `payment_router.py`, `main.py`, `core/config.py`, `hermes_router.py`, `marks_router.py`, `analytics_router.py`, `diagnostic_test_router.py`, `parent_dashboard_router.py`, and `verification_service.py` are touched by `STU-23` Wave 0, `PAR-19` Wave 0, and this plan (`PAR19-GAP-01`). Concurrent uncoordinated edits risk merge conflicts, duplicate dependencies, or re-introduced BOLA.
   - **Mitigation:** Execute Wave 0 Steps 0.1–0.11 as **one sequenced backend PR train** (shared P0 startup/auth/payment fixes first, SuperAdmin-specific config/CMS/audit fixes second) with the full `pytest` suite green on Python 3.12 & 3.14 after each PR.
2. **`ADM21-GAP-02` (P1 — Unresolved product/security policy decisions block Waves 0, 3 & 5):**
   - **Evidence:** Production env is unset in `Dockerfile`/`start-prod.sh` (`ADM16-GAP-01`); 3 of 8 `system_config` knobs and AI governance toggles have no enforcing consumer (`ADM00-GAP-02`, `ADM13-GAP-01`); plan edits can strand pending orders (`ADM07-GAP-01`); assignment creation is SuperAdmin-only while Parent UI exposes a builder (`GAP-015`/`PAR00-GAP-03`); landing telemetry is fabricated (`ADM14-GAP-01`).
   - **Mitigation:** Record owner decisions (below) **before** starting the affected wave.
3. **`ADM21-GAP-03` (P2 — Full feature parity depends on unapproved additive endpoints, plugins & optional modules):**
   - **Evidence:** Dedicated audit search, AI usage/latency telemetry, DAU/WAU/MAU time-series, revenue CSV export, Study Material CMS, general support tickets, role/status management, and `ADM-15` broadcasts have no backend endpoints today; Firebase/GCS Storage, TOTP MFA, and shared rate-limit backends may need infrastructure approval.
   - **Mitigation:** Ship truthful read-only/empty states first; add endpoints or infrastructure only after explicit owner approval (§F, §K.1).

### Open Decisions Requiring Owner Input (`ADM21-GAP-02` — Before the Relevant Wave)

1. **Wave 0 — Flutter admin scope:** Full 14-module CMS parity with Web vs. a focused mobile admin subset (Dashboard, Users, Subscriptions/Plans, Payments, Monitoring, PYQ Moderation) with heavy CMS editing kept on Web?
2. **Wave 0 — Admin identity & session:** Keep single env-var SuperAdmin (hardened with throttle + short TTL) vs. named admin accounts + TOTP MFA? Web token in per-tab `sessionStorage` (recommended) vs. httpOnly cookie? Access TTL: 1h with re-login/step-up confirmation vs. 24h?
3. **Wave 0 — Dead code deletion approval:** Approve deleting unused `Frontend_Website/src/pages/SuperAdminPortal.tsx` (939 lines), `src/superadmin/components/BlockingNotice.tsx`, and `src/superadmin/localAudit.ts` after Wave 1 cutover?
4. **Wave 0 — `ENVIRONMENT` & rate limiting:** Confirm setting `ENVIRONMENT=production` in `Dockerfile`/`start-prod.sh` + `ALLOW_LOCAL_DEV_DEFAULTS=true` for local dev; choose per-worker in-memory rate limiting (documented single-worker constraint) vs. Redis/shared Firestore rate limiting for multi-worker deploys.
5. **Wave 0 — Config & AI knobs:** Wire all 8 `system_config` knobs into enforcing services vs. remove dead controls; make `passes_for_mastery`, `failures_for_concept_wall`, and `gemini_model` editable; choose canonical Gemini default (`gemini-2.5-flash-lite` vs. `gemini-3.5-flash-lite`).
6. **Wave 0 — Submissions & RBAC internals:** Canonical submission store: `diagnostic_tests.results` single-source vs. dual-write `test_submissions`; lock all 8 `/api/vector-search/*` & `/embeddings/*` routes to SuperAdmin vs. disable them; contract normalization aliases (`total` alongside `totalCount`, `report_status`, `*_paise`).
7. **Wave 0/2 — Users, families & moderation:** Approve `grant_premium` plan choice + required reason (`amount_paid: 0`); add `suspend_user`/`activate_user`/`revoke_sessions`; XP vs. durable league points; approve additive `GET /students/{child_id}`, `GET /parents/{parent_id}`, `/payments/report?account_id=`, `/tests/{id}/retry-analytics`; manual refresh + 15s polling vs. live stream; Parent relink/unlink repair vs. OTP-only; PII masking in lists.
8. **Wave 3 — Plans, subscriptions & revenue:** Revenue definition: all-time gross vs. net of refunds vs. rolling 30d; `/overview` failure contract: `503` vs. `200` + `errors`/`null` + cached Gemini probe; same-plan renewal stacking (`STU18-GAP-06`); dynamic plan CRUD/features vs. 3 built-ins + "Reset to Base" override; refunds via Razorpay Dashboard webhook vs. in-app refund action; approve `/payments/timeseries` & audited CSV export; `Pending Checkouts (24h)` primary KPI; `Cancelling` vs. `Revoked` labels; hourly expiry sweeper.
9. **Wave 4 — Content, syllabus & assignments:** Approve Firebase/GCS Storage for PYQ PDFs; Study Material CMS vs. bundled content; branch-year cutoff grid + per-category merge; authoritative NEET-UG & MHT-CET syllabus source; topic CRUD vs. SuperAdmin-only file sync; approve dry-run migration for chapter-aware `mt_*` keys; assignment creation stays SuperAdmin-only (`GAP-015`) vs. linked-Parent/Teacher; CSV imports default `published=false`; persist `_CPYQB_STATE` custom tests to Firestore.
10. **Wave 5 — Analytics, settings, notifications & audit:** Landing `/public-stats` caching TTL & hide-on-error behavior; approve `/ai/health`, `/ai/usage`, `/analytics/timeseries`, `/audit-events`; audit retention (365d hot + archive vs. 90d vs. 7y) & HMAC hash-chain tamper evidence; sampled Student/Parent `403` security logging; separate sidebar entries for Subscriptions/Plans/Payments vs. grouped tabs; 5-tab bottom bar + drawer/rail vs. drawer-only; remove duplicate `SuperadminPanel` tab rows; `ADM-15` deferred post-MVP (P3) vs. launch alerts/notices (P2), in-app inbox vs. SMTP, canonical `/api/*` vs. unifying `GAP-01`.
11. **Wave 5/6 — Store compliance & theme:** Razorpay direct checkout vs. Google Play Billing for digital subscriptions (`GAP-06`) before public Play release; confirm Light Lavender tokens (`GAP-07`) as the single SuperAdmin theme.

### Key Risks & Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Fail-closed `ENVIRONMENT` or locking 8 internal routes breaks local scripts or hidden Web callers | Local startup failure or `403` in existing screens | Grep all Web/Flutter callers first; ship `.env.example` + `ALLOW_LOCAL_DEV_DEFAULTS=true` + Wave 1 client fixes in the same train |
| Plan price edit / deactivation changes behavior for existing subscribers | Billing disputes or lost paid access | Grandfather in-flight orders by order-time snapshot; retain entitlements until `end_date`; test with `rzp_test_*` fixtures |
| `system_config` optimistic locking conflicts with concurrent admin saves | `409` errors in UI | Surface "Config changed by another admin — reload" dialog with diff; never silently overwrite |
| Chapter-aware `mt_*` key migration orphans existing mastery/Hermes progress | Students lose mastery history | Mandatory dry-run mapping + alias window in test project; no production migration without explicit approval |
| `StatefulShellRoute` & `Role.superadmin` changes break existing Student/Parent Flutter tests | Temporary red suite | Add shared `pumpWithRoleRouter` harness; run full `flutter test` on every PR |
| Live Gemini latency/cost & SMTP sandbox limits in CI | Flaky E2E | Mock HTTP/SMTP in unit/widget tests; run a small staging smoke suite with real Gemini + test SMTP |
| Unverified browser/device claims | False completion status | Follow `ADM-22` evidence rules — mark unverified flows `NOT VERIFIED` with exact manual steps |

### Recommendations

- Execute **Wave 0 Step 0.1 (`PAR15-GAP-01`) and Step 0.2 (`ADM16-GAP-01`) first** — they are P0 container-startup and production-security blockers.
- Reuse the existing `Frontend_Website/src/superadmin/` pages and `Android_App/` networking/session primitives rather than rewriting from scratch.
- Coordinate Wave 0 exclusively through the shared `STU-23` / `PAR-19` backend PR train (`ADM21-GAP-01`), then build SuperAdmin UI modules in Waves 2–5.
- Keep `ADM-15` (Announcements) and unapproved analytics/CMS extensions out of the MVP critical path so security, billing integrity, and core admin workflows ship first.
