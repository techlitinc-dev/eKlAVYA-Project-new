# ADM-20 — SuperAdmin API Mapping

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-20` |
| **Module Name** | SuperAdmin API Mapping (Master Endpoint → Screen → Flutter Repository Contract) |
| **Persona** | SuperAdmin (`role: "superadmin"`); shared admin-used endpoints explicitly separated from Parent/Student calls |
| **Priority** | **P1** (**Incomplete typed Web client & zero Flutter admin API layer** `ADM20-GAP-01`; **envelope/casing/status drift, false `200`/`201` on persistence failure & response `status` collision** `ADM20-GAP-02`; **unsanitized full-document payloads incl. answer keys in list endpoints** `ADM20-GAP-03`; **untyped `dict` request bodies** `ADM20-GAP-04`; **8 internal-only vector/embedding endpoints unguarded by role** `ADM20-GAP-05`) |
| **Dependencies** | `ADM-00`–`ADM-19` (module contracts & gaps), `PAR-18` (`18_PARENT_API_MAPPING.md`), `STU-22` (`22_STUDENT_API_MAPPING.md`), `PAR15-GAP-01` (payment router Python ≤3.13 startup crash), `PAR19-GAP-01` (shared backend PR train), `ADM-21`, `ADM-22` |
| **Current implementation status** | **Backend:** 36 endpoints under `/api/superadmin/*` (`superadmin_router.py`, AST-verified) + shared SuperAdmin-used endpoints (`/api/assignment/teacher/create`, `/api/assignment/student/id/{id}[/analysis]`, `/api/hermes/admin/seed-topics`, `/health`, `/ready`) + 8 internal-only `/api/vector-search/*` endpoints — **with envelope/casing/status drift, untyped `dict` bodies, raw full-document lists, and unguarded internal routes** (`ADM20-GAP-02`–`05`) · **Web:** `superadmin/api.ts` wraps 25/36 admin endpoints; 8 called ad-hoc; 3 uncalled (`ADM20-GAP-01`) · **Flutter:** **Not implemented** — zero admin DTOs, data sources, or repositories (`ADM20-GAP-01`) |
| **Source files analysed** | `Backend/main.py` (`include_router`), `Backend/routers/superadmin_router.py` (all 36 routes, AST-verified), `Backend/routers/{marks_router,hermes_router,analytics_router,schedule_router,vector_search_router,embedding_router}.py` (AST-verified), `Backend/models/payment_models.py`, `Frontend_Website/src/superadmin/{api.ts,types.ts}`, `Frontend_Website/src/superadmin/pages/*.tsx`, `Android_App/lib/features/` (0 admin files) |

---

## B. Module Purpose

This document is the **authoritative API contract index for the SuperAdmin Flutter application (and Web cleanup)**. For every SuperAdmin screen and module (`ADM-01`–`ADM-18`), it specifies:

1. The exact HTTP method and path registered in FastAPI (verified from decorators, not guessed).
2. Authentication, required role, request parameters/body, success status & envelope shape, and error codes.
3. Target Flutter data source / repository method and consuming screens.
4. Current Web client wiring and confirmed backend/frontend defects — so developers **never build against stubs, dead config, unsanitized list payloads, or Student-only endpoints**.

Full field-by-field JSON examples live in each module (`ADM-01`–`ADM-18`); this file is the single cross-module lookup and consistency contract.

---

## C. Existing Application Analysis (Networking Conventions)

### C.1 Base URL, Auth & Error Envelopes

- **Base URL:** `{API_BASE_URL}` (live admin routes are `/api/superadmin/*` — **no `/v1`**).
- **Headers:** `Authorization: Bearer <superadmin_access_token>` (custom **HS256 JWT**, `role: "superadmin"`, 24h expiry, **no refresh token** — `ADM01-GAP-03`); `Content-Type: application/json` (except `POST /pyq-documents/upload` → `multipart/form-data`, and Razorpay webhook raw body).
- **Never attach Parent/Student tokens** to `/api/superadmin/*` (backend returns `403 "SuperAdmin privileges required"`); on `401`, clear admin session and redirect to `/superadmin/login?redirect=...` (`ADM19-GAP-02`).
- **Error envelopes a client must parse (`ADM20-GAP-02`, `ADM16-GAP-02`):**
  1. `HTTPException`: `{ "detail": "message" }`
  2. FastAPI `422` validation: `{ "detail": [ { "type", "loc", "msg", "input" } ] }`
  3. `RateLimitMiddleware` `429`: `{ "error": "RATE_LIMIT_EXCEEDED", "message": "...", "limit", "retry_after", "reset" }` (no `detail`; currently missing CORS headers — `ADM16-GAP-02`).
  4. v1 `core/errors` handlers (only if `/api/v1` ever unified): `{ "error": { "code", "message", "details" } }`.

### C.2 Envelope, Casing & Status-Code Drift (`ADM20-GAP-02`)

| Endpoint Group | List Key | Total / Page Metadata | Field Casing | Success Code / Quirk |
|---|---|---|---|---|
| `/login`, `/logout`, `/demo-session` | — | — | snake_case | `200` |
| `/overview`, `/public-stats`, `/workflow-stats` | — (`distributions`, `kpis`) | — | snake_case | `200` even when `status: false` / errors swallowed (`ADM02-GAP-02`) |
| `/users` | `parents`, `students` (+ `parents_page.items`, `students_page.items`) | `total_parents`, `total_students`, `parents_page{total,limit,offset}` | snake_case | `200` |
| `/users/action` | — | — | snake_case request (`target_id`), `value: Any` | `200`; no target validation (`ADM03-GAP-03`) |
| `/subscriptions` | `items` | `total`, `total_accounts`, `status_counts`, `limit`, `offset` | snake_case | `200`; `Pending`/`Cancelled` always `0` (`ADM08-GAP-01`) |
| `/plans/manage`, `PUT /plans/{id}` | `plans` (+ `overrides` map) | — | Plan fields snake_case (`plan_id`, `duration_days`, `is_active`), request `price_inr` | `200` |
| `/payments/report` | `recent_transactions` | `total_transactions` (**no `total` key**), `status_counts`, `limit`, `offset` | snake_case, float `amount_inr` | `200`; omits `error_message` (`ADM09-GAP-05`) |
| `/questions` & `/questions/{id}` & `/publish` | `questions` | `totalCount`, `limit`, `offset` | **camelCase** (`examId`, `subjectId`, `statementHtml`, `correctOption`) | `GET/PUT/DELETE/publish` `200`; `POST` **`201`**; list returns full answer keys (`ADM20-GAP-03`) |
| `/questions/import-csv` | — | — | `{ csv }` → `imported`, `skipped`, `errors` | `200`; `negativeMarks=+1` bug (`ADM12-GAP-02`) |
| `/pyq-coverage` | `exams`, `dataQuality.*` | `totalQuestions` | **camelCase** | `200` |
| `/pyq-reports` | `reports` | `totalCount` (filtered count; **no limit/offset**) | snake_case | `200`; 200-cap unsorted (`ADM18-GAP-02`) |
| `/pyq-reports/{id}/resolve` | — | — | snake_case | `200` → `{ "status": true, ..., **resolution }` — **boolean `status: true` overwrites `"resolved"`** (`ADM18-GAP-04`) |
| `/pyq-documents` & `/upload` | `documents` | `totalCount` | **camelCase** (`examId`, `sourceRef`, `size_bytes` mixed) | `GET`/`upload` `200`; **`POST /pyq-documents` always `400` stub** |
| `/flashcards` & `/flashcards/{id}` | `cards` | `totalCount` | **camelCase** (`cardId`, `subjectId`, `frontText`) | `GET/DELETE` `200`; `POST` **`201`**; `201`/`200` even if Firestore write failed (`ADM10-GAP-03`) |
| `/colleges` & `/colleges/{id}` | `colleges` | `totalCount` | **camelCase** (`branchCode`, `cutoffs`) | `200`; `200` even if branch not found (`ADM10-GAP-01`) |
| `/assessments` | `custom_tests`, `custom_attempts`, `assignments` | — (unpaginated) | **camelCase inside assignment records** (`assignmentId`, `joinCode`) | `200`; in-memory only (`ADM12-GAP-05`) |
| `/system-config` | `audit_logs` | — | **snake_case** | `GET`/`PUT` `200`; `PUT` `200` even if Firestore write failed (`ADM16-GAP-04`) |
| `/tests`, `/submissions`, `/analytics`, `/schedules` | `tests` / `submissions` / `reports` / `schedules` | `total`, `limit`, `offset` | snake_case (raw Firestore docs) | `200`; full raw docs incl. `sections`/`days[]` (`ADM04-GAP-02`) |

### C.3 Wiring Status Legend

- **Web `api.ts`:** Typed wrapper exists in `Frontend_Website/src/superadmin/api.ts`.
- **Web ad-hoc:** Called via `api`/`apiFetch` directly inside a page (no `api.ts` wrapper).
- **Unused by Web:** Endpoint exists but no Web caller.
- **Flutter:** **All SuperAdmin endpoints are `Missing`** in `Android_App/` (`ADM00-GAP-01`).

---

## D. Master Endpoint → Flutter Mapping Tables (All 36 Admin Endpoints + Shared & Internal)

### D.1 Authentication, Demo & Public Counters (`ADM-01`, `ADM-14`)

| Method & Endpoint | Auth / Role | Request → Response (Status) | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `POST /api/superadmin/login` | Public (allowlisted email + bcrypt) | `{ email, password }` → `200 { status, message, token, admin_id, name, email, role, demo_accounts? }` | `SuperAdminAuthRepository.login` | `SuperAdminLoginPage` | `api.ts:56` | No throttle/MFA/refresh; dev fallback if `ENVIRONMENT` unset (`ADM01-GAP-02`) |
| `POST /api/superadmin/logout` | SuperAdmin JWT | — → `200 { status, message }` | `SuperAdminAuthRepository.logout` | Shell Logout | **Unused by Web** (`LogoutButton` skips it!) | **Add to Web `REVOKE_ENDPOINT`** (`ADM01-GAP-01`) |
| `POST /api/superadmin/demo-session` | Public (non-prod + `DEMO_SEEDING=true` only) | `{ role: "student"\|"parent" }` → `200 { status, role, active_session, all_sessions }` | **Do not include in Flutter release** | Web Dashboard seed / Landing demo | Web ad-hoc (`SuperAdminDashboard.tsx:111`) | `403` in prod / `DEMO_SEEDING=false` / `role=superadmin` (`ADM00-GAP-06`) |
| `GET /api/superadmin/public-stats` | **Public** | — → `200 { status, timestamp, kpis: { total_pyq_questions, total_flashcards, total_ncert_modules, total_colleges_tracked, syllabus_micro_topics } }` | Public Web only (not admin shell) | `LandingAndAuth` telemetry bar | Web ad-hoc (`LandingAndAuth.tsx:42`) | 10k-doc scan, no cache/rate limit; landing shows fake `10`/`17` (`ADM14-GAP-01`/`03`) |

### D.2 Dashboard & System Analytics (`ADM-02`, `ADM-14`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/overview` | SuperAdmin JWT | — → `200 { status, timestamp, kpis(12), distributions, active_concept_walls[], system_health(6), recent_audit_logs[] }` | `SuperAdminRepository.getOverview` | `SuperAdminDashboardPage` | `api.ts:64` | N+1 scans (`ADM02-GAP-01`); `200 status:false` zeros on outage (`ADM02-GAP-02`); revenue drift (`ADM02-GAP-03`); worker-memory audit (`ADM02-GAP-05`) |
| `GET /api/superadmin/workflow-stats` | SuperAdmin JWT | — → `200 { status, tests_by_status, submissions_24h, pipeline_lag_seconds: null }` | `SuperAdminRepository.getWorkflowStats` | `AdminSystemAnalyticsPage` | **Unused by Web** | Reads dead `test_submissions` (`ADM04-GAP-01`); swallows errors (`ADM02-GAP-02`); full scans (`ADM14-GAP-03`) |
| `GET /api/superadmin/analytics/timeseries` *(proposed)* | SuperAdmin JWT | `?from=&to=&granularity=` → growth/DAU/funnel series | `SuperAdminRepository.getSystemTimeseries` | `AdminSystemAnalyticsPage` | — | **NOT IMPLEMENTED** (`ADM14-GAP-04`) |

### D.3 User, Student & Parent Management (`ADM-03`, `ADM-04`, `ADM-05`, `ADM-06`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/users` | SuperAdmin JWT | `?limit=50&offset=0` → `200 { status, total_parents, total_students, parents[], students[], parents_page, students_page }` | `SuperAdminRepository.getUsers` | `AdminUserDirectoryPage` | `api.ts:70` (no params/pager!) | N+1² reads (`ADM03-GAP-01`); 50-row Web cap (`ADM03-GAP-02`); fake `640`/`JEE_MAIN` defaults (`ADM03-GAP-06`); raw sub status (`ADM05-GAP-02`) |
| `POST /api/superadmin/users/action` | SuperAdmin JWT | `{ action, target_id, value? }` → `200 { status, message, cleared_topics? }` (actions: `grant_premium`, `revoke_premium`, `unlock_concept_wall`, `trigger_concept_wall`, `award_xp`, `reset_chat_cap`) | `SuperAdminRepository.executeUserAction` | User rows, Parent 360°, Concept Walls | `api.ts:75` + Web ad-hoc (`SuperAdminSubscriptions.tsx:87`) | Orphan target & fake `799900`/`auto_renew:true` grant (`ADM03-GAP-03`); unbounded XP (`ADM03-GAP-04`); local-date reset cap (`ADM03-GAP-05`); no `suspend_user`/`revoke_sessions` (`ADM06-GAP-03`); one-click Revoke on Subscriptions (`ADM05-GAP-03`) |
| `GET /api/superadmin/parents/{parent_id}` *(proposed)* | SuperAdmin JWT | — → Parent 360° (profile + effective sub + children + recent txns) | `SuperAdminRepository.getParent360` | `AdminParentDetailPage` | — | **NOT IMPLEMENTED** (`ADM05-GAP-02`); `/api/parent/*` blocks admin (`ADM05-GAP-01`) |
| `GET /api/superadmin/students/{child_id}` *(proposed)* | SuperAdmin JWT | — → Student 360° | `SuperAdminRepository.getStudent360` | `AdminStudentDetailPage` | — | **NOT IMPLEMENTED** (`ADM04-GAP-05`) |
| `GET /api/superadmin/roles/matrix` *(proposed)* | SuperAdmin JWT | — → RBAC matrix & policy flags | `SuperAdminRepository.getRbacMatrix` | `AdminRolesAndPermissionsPage` | — | **NOT IMPLEMENTED** (`ADM06-GAP-05`) |

### D.4 Subscriptions, Plans & Payments (`ADM-07`, `ADM-08`, `ADM-09`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/subscriptions` | SuperAdmin JWT | `?status=&limit=50&offset=0` → `200 { status, status_counts, total_accounts, items[], total, limit, offset }` | `SuperAdminRepository.getSubscriptions` | `AdminSubscriptionMonitoringPage` | Web ad-hoc (`SuperAdminSubscriptions.tsx:29`, `limit=200` no pager) | `Pending`/`Cancelled` always `0` (`ADM08-GAP-01`); unvalidated `status`; full scans (`ADM08-GAP-02`) |
| `GET /api/superadmin/plans/manage` | SuperAdmin JWT | — → `200 { status, plans[] (incl. inactive), overrides{} }` | `SuperAdminRepository.getPlansAdmin` | `AdminSubscriptionPlansPage` | Web ad-hoc (`:30`) | Web ignores `overrides` metadata (`ADM07-GAP-05`) |
| `PUT /api/superadmin/plans/{plan_id}` | SuperAdmin JWT | `{ price_inr?: float (0..100000), discount_percentage?: int (0..90), is_active?: bool }` → `200 { status, plan }` | `SuperAdminRepository.updatePlan` | `PlanEditDialog` | Web ad-hoc (`:64`) | Strands in-flight orders (`ADM07-GAP-01`); deactivation strips entitlements (`ADM07-GAP-02`); ₹0 paid plan allowed (`ADM07-GAP-04`); no create/delete (`ADM07-GAP-05`) |
| `GET /api/superadmin/payments/report` | SuperAdmin JWT | `?limit=20&offset=0` → `200 { status, total_transactions, status_counts, total_collected_inr, total_pending_inr, recent_transactions[], limit, offset }` | `SuperAdminRepository.getPaymentsReport` | `AdminPaymentsAndRevenuePage`, Parent 360° | Web ad-hoc (`:31`, `limit=20` no pager) | Full scan (`ADM09-GAP-03`); abandoned pending sum & no refund netting (`ADM09-GAP-01`); omits `error_message`; no filters (`ADM09-GAP-02`/`05`) |
| `GET /api/superadmin/payments/timeseries` · `/export.csv` *(proposed)* | SuperAdmin JWT | Range/granularity → buckets / CSV | `SuperAdminRepository.getPaymentTimeSeries` / `exportPayments` | Revenue chart / Export | — | **NOT IMPLEMENTED** (`ADM09-GAP-04`) |

### D.5 Question Bank, Syllabus & Content CMS (`ADM-10`, `ADM-11`, `ADM-12`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/questions` | SuperAdmin JWT | `?examId=&subjectId=&search=&limit=50&offset=0` → `200 { status, totalCount, limit, offset, questions[] }` | `SuperAdminRepository.getQuestions` | `AdminQuestionBankPage` | `api.ts:83` (no limit/offset/pager!) | Full answer keys in list (`ADM20-GAP-03`); 50-row Web cap & no debounce (`ADM12-GAP-03`); disk read per call (`ADM12-GAP-06`) |
| `POST /api/superadmin/questions` | SuperAdmin JWT | `PYQQuestionUpsertRequest` → **`201`** `{ status, message, question }` | `SuperAdminRepository.createQuestion` | Question editor | `api.ts:92` | Hardcodes `hasVideoSolution=True` (`ADM12-GAP-01`); unvalidated fields (`ADM12-GAP-07`) |
| `PUT /api/superadmin/questions/{question_id}` | SuperAdmin JWT | `PYQQuestionUpsertRequest` → `200 { status, message, question }` | `SuperAdminRepository.updateQuestion` | Question editor | `api.ts:99` | **Overwrites omitted fields with defaults** (publishes drafts, strips `official`/`sourceRef`) (`ADM12-GAP-01`) |
| `DELETE /api/superadmin/questions/{question_id}` | SuperAdmin JWT | — → `200 { status, message }` | `SuperAdminRepository.deleteQuestion` | Delete `ConfirmDialog` | `api.ts:107` | Local JSON store (`ADM12-GAP-06`) |
| `POST /api/superadmin/questions/{question_id}/publish` | SuperAdmin JWT | `{ published: bool }` (**untyped `Dict`**) → `200 { status, message, published }` | `SuperAdminRepository.setQuestionPublished` | Publish toggle | Web ad-hoc (`SuperAdminQuestions.tsx:96`) | Untyped body (`ADM20-GAP-04`); no unpublish confirm (`ADM12-GAP-03`) |
| `POST /api/superadmin/questions/import-csv` | SuperAdmin JWT | `{ csv: str }` (**untyped, unbounded**) → `200 { status, imported, skipped, errors[≤10] }` | `SuperAdminRepository.importQuestionsCsv` | CSV import sheet | Web ad-hoc (`:129`) | **`negativeMarks=+1`**, forced `published=True`, NAT dropped, O(N²) prepend (`ADM12-GAP-02`) |
| `GET /api/superadmin/pyq-coverage` | SuperAdmin JWT | — → `200 { status, totalQuestions, exams[], contentTypes, pendingVerification, officialVerified, dataQuality }` | `SuperAdminRepository.getPyqCoverage` | Question Bank / Syllabus | Web ad-hoc (`:117`, silent `catch {}`) | PYQ histogram only, not syllabus join; unbounded ID lists (`ADM11-GAP-05`) |
| `GET /api/superadmin/syllabus` + topic CRUD *(proposed)* | SuperAdmin JWT | `?exam=&subject=` → syllabus tree + coverage | `SuperAdminRepository.getSyllabusTree` | `AdminSyllabusManagementPage` | — | **NOT IMPLEMENTED** (`ADM11-GAP-03`) |
| `POST /api/superadmin/pyq-documents` | SuperAdmin JWT | — → **always `400`** `"Use POST …/upload"` | — (do not call) | — | Unused | **Stub** (`ADM10-GAP-02`) |
| `POST /api/superadmin/pyq-documents/upload` | SuperAdmin JWT | `multipart: file, examId, year, sourceRef` → `200 { status, message, document }` | `SuperAdminRepository.uploadPyqDocument` (streamed) | Source Papers / Question Bank | Web ad-hoc (`SuperAdminQuestions.tsx:147`) | Local disk storage, no URL; pre-check RAM buffering (`ADM10-GAP-02`) |
| `GET /api/superadmin/pyq-documents` | SuperAdmin JWT | — → `200 { status, totalCount, documents[] }` | `SuperAdminRepository.getPyqDocuments` | Source Papers tab | **Unused by Web** | `.limit(200)` unsorted; no download URL (`ADM10-GAP-02`) |
| `GET /api/superadmin/flashcards` | SuperAdmin JWT | — → `200 { status, totalCount, cards[] }` | `SuperAdminRepository.getFlashcards` | Flashcards tab | `api.ts:115` | Unbounded (`ADM10-GAP-03`) |
| `POST /api/superadmin/flashcards` | SuperAdmin JWT | `FlashCardCreateRequest` → **`201`** `{ status, message, card }` | `SuperAdminRepository.createFlashcard` | Flashcard editor | `api.ts:120` | `201` even if Firestore write failed (`ADM10-GAP-03`); unbounded fields (`ADM10-GAP-04`) |
| `PUT /api/superadmin/flashcards/{card_id}` *(missing)* | SuperAdmin JWT | Partial card → `200 { status, card }` | `SuperAdminRepository.updateFlashcard` | Flashcard editor | — | **NOT IMPLEMENTED** (`ADM10-GAP-03`) |
| `DELETE /api/superadmin/flashcards/{card_id}` | SuperAdmin JWT | — → `200 { status, message }` | `SuperAdminRepository.deleteFlashcard` | Delete `ConfirmDialog` | `api.ts:127` | `200` even if tombstone write failed (`ADM10-GAP-03`) |
| `GET /api/superadmin/colleges` | SuperAdmin JWT | — → `200 { status, totalCount, colleges[] }` | `SuperAdminRepository.getColleges` | Cutoffs tab | `api.ts:135` | Unbounded; local JSON (`ADM00-GAP-03`) |
| `PUT /api/superadmin/colleges/{college_id}` | SuperAdmin JWT | `{ branchCode, year, cutoffs: {CAT: rank}, seats? }` → `200 { status, message, college }` | `SuperAdminRepository.updateCollegeCutoffs` | Cutoff editor | `api.ts:140` | **Wipes sibling categories** & `200` on unknown branch (`ADM10-GAP-01`) |

### D.6 Issue Moderation (`ADM-18`, shared `STU-20`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/pyq-reports` | SuperAdmin JWT | `?status=` → `200 { status, totalCount, reports[] }` | `SuperAdminRepository.getPyqReports` | `AdminIssueModerationPage` | Web ad-hoc (`SuperAdminQuestions.tsx:982`) | `.limit(200)` unsorted + memory merge; unvalidated `status` (`ADM18-GAP-02`) |
| `POST /api/superadmin/pyq-reports/{report_id}/resolve` | SuperAdmin JWT | `{ status: "resolved"\|"rejected", note }` (**untyped `dict`**) → `200 { status: true, message, report_id, resolution_note, resolved_by, resolved_at, updated_at }` | `SuperAdminRepository.resolvePyqReport` | Report detail | Web ad-hoc (`:999`) | **Orphan write on memory-only reports** (`ADM18-GAP-01`); silent re-resolve; empty reject note; boolean `status:true` overwrites `"resolved"` (`ADM18-GAP-04`) |

### D.7 AI, System Settings, Assessments & Monitoring (`ADM-04`, `ADM-12`, `ADM-13`, `ADM-16`, `ADM-17`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Web Wiring | Gaps |
|---|---|---|---|---|---|---|
| `GET /api/superadmin/system-config` | SuperAdmin JWT | — → `200 { status, config(8), soul_prompt, audit_logs[] }` | `SuperAdminRepository.getSystemConfig` | AI Settings / System Settings | `api.ts:155` | Dead config (`ADM13-GAP-01`); full `audit_events` scan per call (`ADM17-GAP-03`) |
| `PUT /api/superadmin/system-config` | SuperAdmin JWT | `SystemConfigUpdateRequest` (5 keys) → `200 { status, message, config }` | `SuperAdminRepository.updateSystemConfig` | Governance form | `api.ts:160` | Dead/per-worker (`ADM13-GAP-01`); lost-update race & `200` on FS failure (`ADM16-GAP-04`); only 5/8 keys (`ADM13-GAP-01`) |
| `GET /api/superadmin/assessments` | SuperAdmin JWT | — → `200 { status, custom_tests[], custom_attempts[], assignments[] }` | `SuperAdminRepository.getAssessments` | `AdminAssessmentsPage` | `api.ts:149` | In-memory only (ignores Firestore `assignments`); unpaginated (`ADM12-GAP-05`) |
| `GET /api/superadmin/tests` | SuperAdmin JWT | `?status=&exam_type=&limit=50&offset=0` → `200 { status, total, limit, offset, tests[] }` | `SuperAdminRepository.getTests` | `TestsMonitoringPage` | `api.ts:207` | Full `sections` + answer keys (`ADM04-GAP-02`); unsorted, no `student_id`, 50-cap (`ADM04-GAP-04`) |
| `GET /api/superadmin/submissions` | SuperAdmin JWT | `?exam_type=&limit=50&offset=0` → `200 { status, total, limit, offset, submissions[] }` | `SuperAdminRepository.getSubmissions` | `SubmissionsMonitoringPage` | `api.ts:214` | Reads dead `test_submissions` (`ADM04-GAP-01`) |
| `GET /api/superadmin/analytics` | SuperAdmin JWT | `?exam_type=&limit=50&offset=0` → `200 { status, total, limit, offset, reports[] }` | `SuperAdminRepository.getAnalyticsReports` | `AiResultsMonitoringPage` | `api.ts:222` | Full blobs; top-level vs `overview.*` (`ADM13-GAP-05`) |
| `GET /api/superadmin/schedules` | SuperAdmin JWT | `?status=&exam_type=&limit=50&offset=0` → `200 { status, total, limit, offset, schedules[] }` | `SuperAdminRepository.getSchedules` | `SchedulesMonitoringPage` | `api.ts:232` | Full `days[]`; `days_count` mismatch (`ADM04-GAP-02`/`03`) |
| `GET /api/superadmin/audit-events` · `/ai/health` · `/ai/usage` *(proposed)* | SuperAdmin JWT | Filters → paginated audit / AI health / usage | `SuperAdminRepository.getAuditEvents` / `getAiHealth` / `getAiUsage` | Audit Logs & AI Monitoring | — | **NOT IMPLEMENTED** (`ADM17-GAP-03`, `ADM13-GAP-02`) |

### D.8 Shared SuperAdmin-Used Endpoints (Outside `superadmin_router.py`)

| Method & Endpoint | Auth / Role | Request → Response | Target Flutter Repository / Method | Screens | Gaps |
|---|---|---|---|---|---|
| `POST /api/assignment/teacher/create` | **SuperAdmin JWT** (`require_assignment_creator`, `GAP-015`) | `CreateAssignmentRequest { title, subjectId, questionIds[], dueDate?, timeLimitMinutes? }` → **`201`** `{ assignmentId, joinCode, shareUrl, title, questionCount, timeLimitMinutes, dueDate }` | `SuperAdminRepository.createAssignment` | `AdminAssessmentsPage` → `Create Assignment` | **No Web UI button** (Read-Only page, `ADM12-GAP-04`); **unaudited** (`ADM17-GAP-01`); writes Firestore `assignments` |
| `GET /api/assignment/student/id/{identifier}` · `/analysis` | Verified principal (creator / SuperAdmin / linked) | Path `assignmentId` or 6-char `joinCode` → assignment / `AssignmentClassroomAnalytics` | `SuperAdminRepository.getAssignment` / `getAssignmentAnalysis` | Assignment detail & classroom analytics | Works for SuperAdmin (`marks_router.py:586-636`) |
| `POST /api/hermes/admin/seed-topics?force=` | **Currently Parent OR SuperAdmin** (`hermes_router.py:339`) | — → `200 SeedResult { already_seeded, micro_topics_count, exams }` | `SuperAdminRepository.seedSyllabus` | `AdminSyllabusManagementPage` | **Must restrict to SuperAdmin** (`ADM11-GAP-02`); unchunked batch; orphans |
| `GET /api/analytics/{analytics_id}` · `GET /api/schedule/{schedule_id}` | SuperAdmin / linked Parent / Student self | Path ID → full report / schedule | `SuperAdminRepository.getAnalyticsReport` / `getSchedule` | Report/schedule drill-down | Works for SuperAdmin (`analytics_router.py:112`, `schedule_router.py:144`) |
| `GET /api/hermes/progress?child_id=` · `/topics` · `/entitlements` · `/api/parent/children?parent_id=` | Student/Parent (**SuperAdmin currently `401`/`403`!**) | — | — | Student/Parent 360° | **Blocked** until read-only SuperAdmin bypass added (`ADM04-GAP-05`, `ADM05-GAP-01`) |
| `GET /health` · `GET /ready` | Public | — → liveness / dependency readiness (`main.py:266-345`) | `SuperAdminRepository.getHealth` | Environment banner & System Info | `/ready` passes on `memory_fallback` outside prod (`ADM16-GAP-01`); rate-limited (`ADM16-GAP-02`) |
| `/api/payment/*` user payer routes (`/create-order`, `/verify`, `/subscription/{uid}`, `/transactions/{uid}`, `/cancel/{uid}`, `/reconcile/{oid}`) | Payer self (`_resolve_payer_scope`) | — | **Do not call with admin JWT** | — | **`403` "Only student or parent accounts can manage subscriptions"** (`payment_router.py:89-93`); also Python ≤3.13 import crash `PAR15-GAP-01` |

### D.9 Internal-Only Vector Search & Embedding Endpoints (`ADM06-GAP-02` — Lock to SuperAdmin or Disable)

| Method & Endpoint | Current Auth (Verified) | Target Auth | Target Flutter Use |
|---|---|---|---|
| `POST /api/vector-search/query` · `POST /api/vector-search/query/batch` | Any valid JWT (`user_id: str = Depends(get_current_user)` — `vector_search_router.py:181, 334`) | **SuperAdmin only** (`get_current_superadmin`) or disabled | None in portal UI (operator diagnostics only) |
| `GET /api/vector-search/index/status` · `GET /api/vector-search/syllabus/stats` · `GET /api/vector-search/syllabus/{exam}/{subject}` | Any valid JWT (`:468, 605, 718`) | **SuperAdmin only** or disabled | Optional index/syllabus diagnostics in `ADM-11` |
| `POST /api/vector-search/embeddings/generate` · `/batch` · `GET /api/vector-search/embeddings/status` | Any valid JWT (`embedding_router.py` — prefix `/api/vector-search/embeddings`) | **SuperAdmin only** or disabled | None in portal UI (cost/abuse risk today) |

---

## E. Shared Endpoints Used by Multiple Admin Screens

| Endpoint | Consuming Admin Screens | Centralization Rule |
|---|---|---|
| `GET /api/superadmin/users` | User Directory, Parent/Student 360° fallback, issue reporter lookup | Single paginated repository with `role`/`search` params (once added); never fetch all rows to find one ID |
| `POST /api/superadmin/users/action` | User Directory, Parent 360°, Student 360°, Subscription Monitoring, Dashboard Concept Walls | Single `executeUserAction` method with typed action enum + confirmation tokens |
| `GET /api/superadmin/system-config` (+ `/ai/health`) | AI Configuration, System Settings, global environment/mock banner | Split `audit_logs` out (`ADM-17`) and cache versioned config (`ADM-16`) |
| `GET /api/superadmin/payments/report` | Payments & Revenue, Dashboard revenue cross-check, Parent 360° recent payments | Add `account_id`/`from`/`to`/`status` filters (`ADM-09`); integer paise fields |
| `GET /api/superadmin/audit-events` *(proposed)* | Audit Logs page, Dashboard recent 10, AI Settings link | Single paginated source replacing `_SUPERADMIN_STATE["audit_logs"]` (`ADM-17`) |

---

## F. Screens → API Dependency Summary

| Admin Screen (Module) | Primary APIs | Conditional / Drill-Down APIs |
|---|---|---|
| Login & Shell (`ADM-01`, `ADM-19`) | `POST /login`, `POST /logout`, `GET /system-config` (or `/ai/health`) | `GET /pyq-reports?status=open&limit=1` (badge, once paginated) |
| Dashboard (`ADM-02`) | `GET /overview` | `GET /payments/report?limit=1` (reconciled revenue), `POST /users/action` (`unlock_concept_wall`) |
| User Directory & Roles (`ADM-03`, `ADM-06`) | `GET /users`, `POST /users/action` | `GET /roles/matrix` (proposed) |
| Parent 360° (`ADM-05`) | `GET /parents/{id}` (proposed) | `POST /users/action`, `GET /payments/report?account_id=` (once added) |
| Student 360° (`ADM-04`) | `GET /students/{id}` (proposed) | `GET /analytics/{aid}`, `GET /schedule/{sid}`, `GET /hermes/progress?child_id=` (after admin fix) |
| Subscriptions & Plans (`ADM-07`, `ADM-08`) | `GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{id}` | `POST /users/action` (confirmed grant/revoke) |
| Payments & Revenue (`ADM-09`) | `GET /payments/report` | `GET /payments/timeseries` / `/export.csv` (proposed) |
| Question Bank (`ADM-12`) | `GET/POST /questions`, `PUT/DELETE /questions/{id}`, `POST /questions/{id}/publish`, `POST /questions/import-csv` | `GET /pyq-coverage`, `POST /pyq-documents/upload` |
| Content & Cutoffs (`ADM-10`) | `GET/POST /flashcards`, `PUT/DELETE /flashcards/{id}`, `GET /colleges`, `PUT /colleges/{id}` | `GET /pyq-documents`, `GET /pyq-documents/{id}/url` (proposed) |
| Syllabus (`ADM-11`) | `GET /syllabus` (proposed), `POST /api/hermes/admin/seed-topics` (SuperAdmin-only after fix) | `GET /pyq-coverage`, topic CRUD (if approved) |
| Issue Moderation (`ADM-18`) | `GET /pyq-reports`, `POST /pyq-reports/{id}/resolve` | `GET /questions/{id}` (or `?search=id`), `PUT /questions/{id}` |
| Assessments (`ADM-12`) | `GET /assessments`, `POST /api/assignment/teacher/create` | `GET /api/assignment/student/id/{id}/analysis` |
| AI Config & Monitoring (`ADM-13`) | `GET/PUT /system-config`, `GET /analytics` | `GET /ai/health`, `GET /ai/usage` (proposed) |
| System Analytics (`ADM-14`) | `GET /overview`, `GET /workflow-stats` | `GET /analytics/timeseries` (proposed) |
| Audit Logs (`ADM-17`) | `GET /audit-events` (proposed) | `GET /audit-events/export` (proposed) |
| System Settings (`ADM-16`) | `GET/PUT /system-config`, `GET /health` | `GET /ready` |

---

## G. Database Collections Touched per API Group

| API Group | Firestore Collections Read | Firestore Collections Written |
|---|---|---|
| Auth & Demo | `sessions`, `parents`, `children`, `subscriptions`, `audit_events` | `sessions`, `audit_events` (+ demo seeds in non-prod) |
| Overview & Analytics | `parents`, `children`, `subscriptions`, `micro_topics`, `micro_states`, `diagnostic_tests`, `test_submissions` (dead), `analytics_reports`, `schedules`, `audit_events` | `audit_events` (indirectly) |
| Users & Actions | `parents`, `children`, `subscriptions`, `hermes_gamification`, `micro_topics`, `micro_states` | `subscriptions`, `micro_states`, `hermes_gamification`, `hermes_usage`, `audit_events` |
| Plans & Payments | `plan_overrides`, `subscriptions`, `transactions` | `plan_overrides`, `audit_events` |
| Question & Content CMS | **Local JSON `pyq_and_colleges.json`**, `pyq_documents`, `curated_flashcards` | **Local JSON** (PYQs/colleges), `pyq_documents` (+ local disk PDFs), `curated_flashcards`, `audit_events` |
| Issue Moderation | `pyq_reports`, `_STATE["pyq_reports"]` (memory) | `pyq_reports`, `audit_events` |
| Assessments | `_CPYQB_STATE` & `_ECOSYSTEM_STATE` (memory — **ignores Firestore `assignments`**), `questions_by_id` | `assignments` (via shared `/assignment/teacher/create`), `audit_events` (missing today) |
| System Config & Audit | `system_config/global`, `audit_events` | `system_config/global`, `audit_events` |
| Rate Limiting | Per-worker memory deques | `rate_limits` (violations only) |

---

## H. Flutter Implementation Specification (No Code)

1. **Feature layout (`Android_App/lib/features/superadmin/`):**
   - `data/dtos/` — one DTO file per group (`auth`, `overview`, `user`, `subscription`, `plan`, `payment`, `question`, `content`, `syllabus`, `issue`, `assessment`, `ai`, `analytics`, `audit`) with explicit `@JsonKey`/manual `fromJson` handling **camelCase admin CMS fields vs snake_case monitoring fields** (`ADM20-GAP-02`).
   - `data/datasources/superadmin_remote_data_source.dart` — Dio methods for all approved endpoints; **never** attach Parent/Student tokens; **never** call `/api/v1/*` or payer `/api/payment/*` routes.
   - `data/repositories/superadmin_repository_impl.dart` — wraps calls in `ApiResult<T>` using a shared `_guard` that parses all **three** error envelopes (`detail: String`, `detail: List`, `429 {error, message}`).
2. **Contract-safety rules in the client (`ADM20-GAP-02`/`03`/`04`):**
   - **Never treat `200` with `status: false` as success** (`/overview`, `/public-stats`).
   - **Strip/ignore answer-key fields** in list DTOs; fetch full question detail only when opening the editor (`ADM20-GAP-03`).
   - Handle `/pyq-reports/{id}/resolve` HTTP `200` + `message` as success and re-fetch (because boolean `status: true` overwrites `"resolved"` until backend adds `report_status`, `ADM18-GAP-04`).
   - Send **only dirty fields** on `PUT /plans/{id}` and `PUT /system-config` (with `expected_version` once added).
   - Format money from **integer paise**; accept legacy float `*_inr` during transition (`ADM-09`).
3. **Backend prerequisites before production Flutter admin release (Wave 0 / `ADM-21`, owner approval):**
   - Complete typed Web `superadmin/api.ts` wrappers and delete ad-hoc calls (`ADM20-GAP-01`).
   - Normalize envelopes (`total`, `items` or explicit keys), status codes (`503` on persistence failure, `404` on unknown branch/report, `409` on re-resolve), and add `report_status` (`ADM20-GAP-02`).
   - Project summary fields only in all list endpoints (`ADM20-GAP-03`); replace untyped `dict` bodies with Pydantic models (`ADM20-GAP-04`).
   - Lock all 8 `/api/vector-search/*` & `/embeddings/*` endpoints to `get_current_superadmin` (`ADM20-GAP-05`).
4. **Web fixes (`Frontend_Website/src/superadmin/api.ts`):**
   - Add typed wrappers for all 36 endpoints (incl. `logoutSuperAdmin`, `getWorkflowStats`, `getPublicStats`, `getPlansAdmin`, `updatePlan`, `getPaymentsReport`, `publishQuestion`, `importQuestionsCsv`, `getPyqCoverage`, `getPyqReports`, `resolvePyqReport`, `uploadPyqDocument`, `getPyqDocuments`, `createDemoSession`) and replace every ad-hoc `api`/`apiFetch` call in pages (`ADM20-GAP-01`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Lock internal routes & sanitize payloads (`ADM20-GAP-05`, `ADM20-GAP-03`):** Add `get_current_superadmin` to all 8 `/api/vector-search/*` & `/embeddings/*` routes; project summary-only fields in `/questions`, `/tests`, `/submissions`, `/analytics`, `/schedules`, `/assessments` | Zero unguarded internal routes; zero answer keys in admin list payloads | `ADM-06` Step 1; `ADM-04` Step 2 |
| **2** | **Type untyped bodies & normalize envelopes/status codes (`ADM20-GAP-02`, `ADM20-GAP-04`):** Add Pydantic models for publish/CSV/resolve; add `total` & `report_status`; return `503` on FS failure, `404` on unknown branch/report, `409` on re-resolve | Consistent, validated OpenAPI schema across all 36 routes | `PAR19-GAP-01` Wave 0 coordination |
| **3** | **Complete Web `superadmin/api.ts` (`ADM20-GAP-01`):** Add typed wrappers for all 36 endpoints + shared admin endpoints; replace all 8 ad-hoc call sites; wire `/logout` & `/workflow-stats` | One typed Web client matching backend | Step 2 |
| **4** | **Build Flutter SuperAdmin data layer (`ADM20-GAP-01`):** DTOs, Dio data source, repository with 3-envelope error parser, unit/contract tests using real backend JSON fixtures | Complete typed Flutter admin API layer | `ADM-01` Steps 4–5; Step 2 |
| **5** | **Add OpenAPI ↔ client contract CI check (`ADM20-GAP-06`):** Export `/api/openapi.json` in CI and verify every documented admin method/path/request/response against Web TS types & Dart DTOs | CI blocks endpoint/envelope drift (`ADM00-GAP-08`) | Steps 3–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| OpenAPI ↔ Dart/TS contract parity | CI contract test | Export `/api/openapi.json` → validate all 36 `/api/superadmin/*` paths + shared admin routes | Every documented method/path/status/request/response matches Web `api.ts` & Flutter DTOs (`ADM20-GAP-06`) |
| RBAC on all 44 routes (36 admin + 8 internal) | Backend parametrized security | Call each route with no token, Student JWT, Parent JWT, SuperAdmin JWT | `401` unauthenticated; `403` Student/Parent (incl. all 8 vector/embedding routes!); `200`/`201`/`404` SuperAdmin (`ADM20-GAP-05`) |
| No answer keys in list payloads | Backend contract test | Seed questions/tests with answers → call `/questions`, `/tests`, `/assessments` | List items contain **no** `correct_answer`, `correctOption`, `numericalAnswer`, or `solutionHtml` (`ADM20-GAP-03`) |
| Honest status codes & envelopes | Backend integration | Force Firestore failure on config/flashcards; unknown branch/report; re-resolve closed report; invalid `status` query | `503` on FS failure; `404` unknown branch/report; `409` re-resolve; `422` invalid enum; `report_status` present on resolve (`ADM20-GAP-02`) |
| Three-envelope error parsing | Flutter unit | Feed `{"detail":"..."}`, `{"detail":[...]}`, and `429 {"error":"RATE_LIMIT_EXCEEDED","message":"..."}` into mapper | All produce readable `ApiError.message` without `TypeError` (`ADM20-GAP-02`) |
| Payer endpoint isolation | Backend + Flutter repository test | Admin JWT calls `/api/payment/transactions/{pid}` or `/api/hermes/chat` | `403` — Flutter admin repository never invokes payer/student endpoints (`ADM-06`) |
| Typed Web client coverage | Web unit + static check | Grep `Frontend_Website/src/superadmin/pages/` for direct `api.get/post/put/delete('/api/superadmin` | Zero ad-hoc calls outside `superadmin/api.ts` (`ADM20-GAP-01`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM20-GAP-01` (P1 — Incomplete typed Web client (25/36) & zero Flutter admin API layer):**
   - **Evidence:** `Frontend_Website/src/superadmin/api.ts` wraps 25 of 36 endpoints; 8 are called ad-hoc via `api`/`apiFetch` (`SuperAdminDashboard.tsx:111`, `LandingAndAuth.tsx:42`, `SuperAdminSubscriptions.tsx:29-31, 64, 87`, `SuperAdminQuestions.tsx:96, 117, 129, 147, 982, 999`) and 3 have no Web caller (`/logout`, `/workflow-stats`, `GET /pyq-documents`). `Android_App/lib/` has zero admin DTOs/data sources/repositories (`ADM00-GAP-01`).
   - **Affected files:** `Frontend_Website/src/superadmin/api.ts` & page components, `Android_App/lib/features/superadmin/` (new).
   - **Required fix:** Implement Steps 3–4.

2. **`ADM20-GAP-02` (P1 — Envelope, casing, status-code & error-envelope drift across admin endpoints):**
   - **Evidence:** §C.2 table: `totalCount` vs `total` vs `total_transactions` (no `total`); `items` vs named keys; camelCase CMS vs snake_case monitoring/config; `POST /pyq-documents` always `400` (`superadmin_router.py:1621`); `/overview` & `/workflow-stats` return `200` zeroed payloads on errors (`ADM02-GAP-02`); `PUT /system-config` & flashcards return `200`/`201` on Firestore failure (`ADM16-GAP-04`, `ADM10-GAP-03`); `PUT /colleges/{id}` returns `200` on unknown branch (`ADM10-GAP-01`); `/pyq-reports/{id}/resolve` boolean `status: true` overwrites `"resolved"` (`:1609`, `ADM18-GAP-04`); `RateLimitMiddleware` `429` uses `{"error", "message"}` without `detail` (`ADM16-GAP-02`).
   - **Affected files:** `Backend/routers/{superadmin_router,payment_router}.py`, `Backend/middleware/rate_limiter.py`, Web `toPanelError`, Flutter `ApiErrorMapper`.
   - **Required fix:** Normalize contracts and support all three error envelopes during transition.

3. **`ADM20-GAP-03` (P1 — List endpoints return unsanitized full documents including answer keys and heavy blobs):**
   - **Evidence:** `/questions` (`superadmin_router.py:1291`), `/tests` (`:1853-1860` — `sections[].questions[]` with `correct_answer`/`solutionHtml` + `submitted_answers`), `/submissions`, `/analytics`, `/schedules` (`days[]`), and `/assessments` (`custom_tests`) return raw stored documents (`ADM04-GAP-02`, `ADM12-GAP-06`).
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Project summary DTOs on lists; expose full documents only on single-resource GETs.

4. **`ADM20-GAP-04` (P1 — Untyped `dict` request bodies bypass OpenAPI schema validation):**
   - **Evidence:** `publish_pyq_question(request: Dict[str, Any])` (`superadmin_router.py:1385`), `import_pyq_csv(request: Dict[str, Any])` (`:1401` — unbounded CSV string), and `resolve_pyq_report(request: dict)` (`:1558`) accept arbitrary JSON, producing `500`s on wrong types and invisible request schemas in `/api/openapi.json`.
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Replace with typed Pydantic request models (`PublishRequest`, `CsvImportRequest` with `max_length`, `ResolveReportRequest`).

5. **`ADM20-GAP-05` (P1 — 8 internal-only vector-search & embedding endpoints accept any Student/Parent JWT):**
   - **Evidence:** `vector_search_router.py:181, 334, 468, 605, 718` and `embedding_router.py` (prefix `/api/vector-search/embeddings`: `/generate`, `/batch`, `/status`) depend only on `get_current_user` with no role check (`ADM06-GAP-02`).
   - **Affected files:** `Backend/routers/vector_search_router.py`, `Backend/routers/embedding_router.py`.
   - **Required fix:** Require `get_current_superadmin` (or disable in production).

6. **`ADM20-GAP-06` (P2 — Missing OpenAPI ↔ Dart/TS contract tests & stale router docstrings):**
   - **Evidence:** No CI check compares `/api/openapi.json` with `superadmin/api.ts` or Flutter DTOs (`ADM00-GAP-08`); several router docstrings still describe `parent_id` path auth on endpoints now using token-authoritative `get_current_superadmin`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, CI workflows, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and update docstrings in the same PR.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Dedicated `/superadmin/audit-events` & `/ai/*` namespaces:** Keep new admin endpoints under `/api/superadmin/*` so `get_current_superadmin` applies uniformly.
- **Integer paise everywhere:** Prefer `amount_paise` / `price_paise` on all new/updated payment DTOs while keeping `*_inr` temporarily for backward compatibility (`ADM-09`).
- **ETags / version fields:** Include `version` on `system_config` and `updated_at` on CMS entities to support optimistic concurrency (`ADM-16`).

---

## Unresolved Questions for Owner

1. **Internal vector/embedding routes:** Lock all 8 `/api/vector-search/*` & `/embeddings/*` endpoints to **SuperAdmin-only** (recommended) or disable them in production?
2. **Contract normalization:** Approve additive normalization (`total` alongside `totalCount`/`total_transactions`, `report_status` alongside `status`, `*_paise` alongside `*_inr`) so existing Web screens keep working during migration?
3. **New endpoints bundle:** Approve the proposed admin additions (`/audit-events`, `/ai/health`, `/ai/usage`, `/analytics/timeseries`, `/payments/timeseries`, `/parents/{id}`, `/students/{id}`, `/syllabus`) as a single OpenAPI extension review?
