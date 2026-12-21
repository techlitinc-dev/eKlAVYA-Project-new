# ADM-06 — Role & Permission Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-06` |
| **Module Name** | Role & Permission Management (RBAC Model, Auth-Stack Alignment, Privileged-Action Policies & Admin Role Oversight) |
| **Persona** | SuperAdmin (`role: "superadmin"`), with cross-persona boundaries for Student (`student`), Parent (`parent`), and internal-only Teacher (`teacher`) |
| **Priority** | **P1** (**Three incompatible auth/role stacks & vocabularies** — `testing_auth` `MockUserDict` (`student`/`parent`/`superadmin`) vs `auth_middleware.get_current_user` (`str`, ignores `role`) vs `core/security.py` (`student`/`teacher`/`parent`/`admin`, no `superadmin`, no custom-claims writer) `ADM06-GAP-01`; **internal-only `vector_search_router` & `embedding_router` lack role guards** `ADM06-GAP-02`; **no role/status management API or UI & non-canonical JWT claims** `ADM06-GAP-03`) |
| **Dependencies** | `ADM-00`, `ADM-01` (`01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md` — `ADM01-GAP-02`/`03`/`04`), `ADM-03` (`03_USER_MANAGEMENT.md` — `ADM03-GAP-05` suspension), `ADM-04` (`ADM04-GAP-05` Hermes admin `401`), `ADM-05` (`ADM05-GAP-01` Parent ownership bypass), `STU-01`, `PAR-01`, `PAR-18` (`PAR18-GAP-01` fragmented guards), Phase 1 `AUTHENTICATION_AND_AUTHORIZATION.md` (`GAP-01`), Phase 5 `SECURITY_GUIDELINES.md` |
| **Current implementation status** | **Backend:** Fixed roles enforced via per-router dependencies — **no dynamic role-editor or permission API exists** (`MODULE_ROADMAP.md:99`), and **three parallel auth stacks** use different role names, token types, and return types (`ADM06-GAP-01`); internal-only vector/embedding routers accept any authenticated user (`ADM06-GAP-02`); no `set_custom_user_claims` writer exists for `/api/v1/*` (`ADM06-GAP-03`) · **Web:** `RequireSuperadmin` guards `/superadmin/*` (`role === 'superadmin'`); **no Roles & Permissions screen or role editor exists** (`ADM06-GAP-05`) · **Flutter:** `Role` enum has only `parent`/`child` (`session_scope.dart:2-14`) — **no `superadmin` role and no Roles & Permissions UI** (`ADM06-GAP-06`) |
| **Source files analysed** | `Backend/middleware/testing_auth.py` (full, 222 lines), `Backend/middleware/auth_middleware.py` (`:142-299`), `Backend/core/security.py` (full, 124 lines), `Backend/services/token_service.py` (`:175-224`, `:480-531`), `Backend/routers/{teacher_router,marks_router,hermes_router,vector_search_router,embedding_router,exam_router,parent_dashboard_router,superadmin_router}.py`, `Frontend_Website/src/{context/AuthContext.tsx,superadmin/components/RequireSuperadmin.tsx,superadmin/pages/SuperAdminUsers.tsx}`, `Android_App/lib/core/session/session_scope.dart`, `Backend/tests/{test_superadmin_security,test_phase3_parent_portal}.py` |

---

## B. Module Purpose

Role & Permission Management defines **who can do what** across eKLAVYA and how those boundaries are enforced in code. Because the platform currently uses **fixed roles** (no self-service or admin role-editor API), this module serves two purposes:

1. **Document and unify the authoritative RBAC contract** across Student, Parent, SuperAdmin, and internal-only Teacher surfaces — eliminating the three divergent auth stacks and role vocabularies (`student`/`parent`/`superadmin` vs `admin`/`teacher`).
2. **Specify the minimal, safe admin oversight surface:** a read-only **Roles & Permissions** reference view in SuperAdmin (Web & Flutter), plus (only if approved) audited **account suspension / session revocation** (`ADM-03`) — **not** a free-form role editor that could let an operator accidentally mint SuperAdmins or break family ownership.

**Expected outcome:** One canonical role vocabulary, one principal-resolution dependency, explicit guards on internal-only routers, a tested cross-router RBAC matrix, and an honest read-only Roles & Permissions screen in the SuperAdmin portal.

---

## C. Existing Application Analysis

### C.1 The Three Parallel Auth Stacks & Role Vocabularies (`ADM06-GAP-01` — P1)

| Stack | Where Used | Credential Type | Role Vocabulary | Principal Return Type | Confirmed Defects |
|---|---|---|---|---|---|
| **A. Legacy `/api/*` (`middleware/testing_auth.py`)** | Most `/api/*` routers (`parent_dashboard`, `diagnostic_test`, `analytics`, `schedule`, `payment`, `marks`, `sathee_ai`, `exam`, `preferences`, `study_center`, `verification`) | Custom **HS256 JWT** (`Authorization: Bearer`) verified by `token_service.verify_token` + `assert_token_not_revoked` | `"student"`, `"parent"`, `"superadmin"` (`:90-97`) | `MockUserDict` (`:106-119`: `user_id`, `role`, `parent_id`, `student_id`, `child_id`, `is_student`, `is_parent`, `is_superadmin`) | Student JWTs lack `"role": "student"` (`token_service.py:506-515`), inferred via `is_student`/`student_id`; SuperAdmin JWTs carry `parent_id: "superadmin_root"` (`ADM01-GAP-03`); helper guards still fragmented (`PAR18-GAP-01`, `ADM05-GAP-01`) |
| **B. `middleware/auth_middleware.py`** | `hermes_router.py:26`, `embedding_router.py`, `vector_search_router.py:48` (prod) | Custom **HS256 JWT** | **Ignores `payload["role"]`** (`:175-188`) | **`str`** — returns `parent_id or student_id` (`:176-178, 212`) | Returns `"superadmin_root"` for SuperAdmin JWTs → `hermes_router.resolve_child_access` raises **`401 "Unknown user"`** (`ADM04-GAP-05`); incompatible return type (`str` vs `MockUserDict`) invites `.get()` crashes if swapped (`ADM06-GAP-01`) |
| **C. `/api/v1/*` (`core/security.py`)** | `teacher_router`, `notes_router`, `mindmap_router`, `planner_router`, `parent_router`, `scan_router`, `speech_router`, `syllabus_router`, `communication_router` | **Firebase ID token** (`auth_client.verify_id_token`, `:63-84`); dev headers `X-User-Id`/`X-User-Role` only when `TESTING_MODE=true` | `ROLES = ("student", "teacher", "parent", "admin")` (`:31`) — **`"superadmin"` NOT included** | Pydantic `Principal(user_id, role, name)` | Custom HS256 `/api/*` JWTs are **not** Firebase ID tokens → rejected (`GAP-01`); Firebase claim `role: "superadmin"` coerced to `"student"` (`:81-82`); **no `set_custom_user_claims` anywhere in `Backend/`** so real Firebase tokens default to `"student"` (`ADM06-GAP-03`); `_assert_teacher_or_admin` (`teacher_router.py:57-59`) expects `"admin"`, not `"superadmin"` |

### C.2 Unprotected Internal-Only Routers (`ADM06-GAP-02` — P1)

- **`vector_search_router.py` (`/api/vector-search/*`):**
  - Header docstring (`:18-20`) explicitly states: *"INTERNAL-ONLY (GAP-048, Phase 5 scope decision): this surface has no approved user-facing portal workflow. Backend infrastructure for operators — not a complete user feature."*
  - **Reality:** All 5 endpoints (`:181, 334, 468, 605, 718`) use only `user_id: str = Depends(get_current_user)` with **zero role checks**. In production (`TESTING_MODE=false`), `get_current_user` is `auth_middleware.get_current_user` (`:45-48`), so **any Student or Parent JWT can call vector search and syllabus index/status endpoints**. Rate limiting (`:60-62`, 50 req/min) is per-worker in-memory.
- **`embedding_router.py` (`/api/embeddings/*` or `/api/embedding/*`):**
  - Imports `middleware.auth_middleware.get_current_user` (plain `str`, no role check) — any authenticated Student/Parent can invoke embedding generation (cost/abuse risk). Exact endpoint list to be enumerated in `ADM-20`.

### C.3 Privileged-Action Policies Across Personas (Verified)

| Capability | Student | Parent | SuperAdmin | Teacher (Internal) | Enforcement Point & Known Drift |
|---|---|---|---|---|---|
| Own profile & academic records | Read/Write self | Read linked children (write academic prefs/goals) | Read all (bypass missing on `/api/parent/*` — `ADM05-GAP-01`) | Class-scoped via `/api/v1/teacher/*` | `authorize_student_target` (`testing_auth.py:145-159`) allows all 3; `_enforce_parent_ownership`/`_enforce_child_ownership` do **not** (`ADM05-GAP-01`) |
| Student-only learning writes (PYQ practice/report, CTG, flashcards, notebooks, error resolve, assignment submit, daily target/dose, Hermes chat/quiz) | **Allowed** | **`403`** | **`403`** | `403` | `resolve_student_actor` (`marks_router.py:130-141`), `get_current_student_testing` (`testing_auth.py:193-203`), `_require_student_role` (`hermes_router.py:408-413`). **Exception:** `POST /api/hermes/sessions/{id}/end` lacks role check (`STU16-GAP-07`) |
| Parent goal management (`/api/parent/goals/*`) | **Should be `403`** | Create/Read/Update linked child | Read (currently `403` `ADM05-GAP-01`) | — | `_enforce_child_ownership` (`parent_dashboard_router.py:78-79`) lets `token_uid == child_id` → **Student can mutate goals** (`PAR05-GAP-05`); `update_goal` BOLA (`PAR05-GAP-01`) |
| Assignment creation (`POST /api/assignment/teacher/create`) | `403` | **`403` (SuperAdmin-only per `GAP-015`)** | **Allowed** | `403` | `require_assignment_creator` (`marks_router.py:155-173`). Parent Web/Flutter still show builder UI (`PAR00-GAP-03`) |
| Diagnostic test start / submit | Self only | **Must be `403`** (currently unchecked! `PAR07-GAP-02`) | Read/oversight | — | `diagnostic_test_router.py:1296-1317, 1398` |
| Payer subscription & Razorpay checkout | Own payer account | Own payer account (covers linked children) | **`403` on user payer routes**; manage plans/overrides via `/api/superadmin/*` | — | `_resolve_payer_scope` (`payment_router.py:82-101`); `get_current_superadmin` |
| Platform governance (`/api/superadmin/*`) | `403` | `403` | **Allowed** (33 protected routes) | — | `get_current_superadmin` (`auth_middleware.py:229-299`) |
| `/api/v1/*` teacher routes | `403` | `403` | **Currently `403`** (`role="superadmin"` ≠ `"admin"`, and HS256 ≠ Firebase token) | Allowed if Firebase custom claim `role="teacher"` set manually | `teacher_router.py:57-59`, `core/security.py:31, 81-82` |

### C.4 Missing Role Management Surface (`ADM06-GAP-03`, `ADM06-GAP-05`)

- **No role-mutation or permission APIs:** `Backend/` contains **zero** calls to `auth_client.set_custom_user_claims`, no `PUT /users/{id}/role`, and no permission-matrix endpoint. `UserAdminActionRequest` (`superadmin_router.py:275-282`) supports only `grant_premium`, `revoke_premium`, `unlock_concept_wall`, `trigger_concept_wall`, `award_xp`, `reset_chat_cap`.
- **No Web Roles & Permissions screen:** Neither `SuperadminPanel.tsx` nor `SuperAdminUsers.tsx` exposes role definitions, permission boundaries, or admin session management.
- **Flutter `Role` enum (`session_scope.dart:2-14`):** Only `parent, child` — `superadmin` is missing (`ADM00-GAP-01`).

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Canonical Role & Claims Contract | Single role vocabulary & JWT/Firebase claim schema across all routers | N/A (platform foundation) | One principal type (`role ∈ {student, parent, superadmin}`), explicit `role` claim on every JWT, custom-claims sync for `/api/v1` if used | **Broken / fragmented (P1)** | `token_service`, `testing_auth`, `auth_middleware`, `core/security` | N/A | 3 stacks, 2 vocabularies, `str` vs `MockUserDict` (`ADM06-GAP-01`); missing role claim on student JWTs (`ADM06-GAP-03`) |
| Internal-Only Router Protection | Restrict operator/infrastructure endpoints to SuperAdmin | Student/Parent calls `/api/vector-search/*` or embedding endpoints | `403 Forbidden` for non-SuperAdmin | **Broken (P1)** | `vector_search_router.py`, `embedding_router.py` | SuperAdmin JWT | No role guard on any endpoint (`ADM06-GAP-02`) |
| Read-Only Roles & Permissions Matrix | View role definitions, portal access, and privileged-action policies | SuperAdmin opens `Roles & Permissions` | Accurate, versioned RBAC matrix matching backend enforcement | **Not implemented** (P2) | Static/versioned spec or `GET /api/superadmin/roles/matrix` (proposed) | SuperAdmin JWT | No UI or endpoint (`ADM06-GAP-05`) |
| Account Status & Session Revocation | Suspend compromised user / force re-login | User row → `Suspend` / `Revoke Sessions` → confirm | Sets `disabled` + revokes all `sessions` for UID; enforced at login & request time | **Not implemented** (P1) | Extend `POST /users/action` (`ADM03-GAP-05`) | SuperAdmin JWT | No action exists (`ADM06-GAP-03`, `ADM03-GAP-05`) |
| Admin Role Provisioning (Out of Scope for v1 UI) | Grant/revoke SuperAdmin privileges | Operator env / identity admin | Never exposed as an unguarded in-app dropdown | **Manual env-only (by design)** | Env `SUPERADMIN_EMAIL` / Firebase custom claims | Deployment operator | Shared root identity & no MFA (`ADM01-GAP-02`); must not be added without MFA + step-up auth |
| Cross-Router RBAC Regression Suite | Automated matrix test of every protected route × role | CI run | Every route asserts `401` unauthenticated, `403` wrong role, `200/404` authorized | Partially implemented (P1) | `Backend/tests/` | N/A | No single matrix covering all routers (`ADM06-GAP-06`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminRolesAndPermissionsPage` (Proposed Web `/superadmin/roles` · Flutter `/superadmin/roles`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminRolesAndPermissionsPage` (new Web & Flutter read-only governance reference) |
| **2. Screen purpose** | Give operators a truthful, centralized view of platform roles, portal boundaries, privileged-action policies, and active admin session controls — **without** pretending a dynamic role editor exists |
| **3. Entry point** | SuperAdmin shell → Settings / Security group → `Roles & Permissions` (`/superadmin/roles`) |
| **4. Navigation destination** | Role card → filtered User Directory (`/superadmin/users?role=parents` / `students`, `ADM-03`); `Manage Admin Credentials` → operator runbook notice (env rotation, `ADM-01`); `Revoke My Other Sessions` → confirm dialog |
| **5. UI layout** | Light Lavender `GlassBackground`. Banner: *"Roles are fixed by the platform. SuperAdmin credentials are operator-provisioned; in-app role editing is disabled for security."* Grid of 4 role `GlassCard`s (**Student**, **Parent**, **SuperAdmin**, **Teacher — Internal Only**): principal source, JWT/session TTL, allowed portals, key permissions, explicit restrictions. Below: **Permission Matrix table** (capability rows × 4 role columns with ✓ / Read-only / ✗ icons + text) and **Privileged Policy Notices** (Assignment creation `GAP-015` SuperAdmin-only; Push notifications `GAP-051` disabled; `/api/v1` dual-auth `GAP-01` internal-only) |
| **6. Header and app bar** | Title `Roles & Permissions`, subtitle *"Platform access control model and privileged-action policies"*, `Refresh` (if fetched from `/roles/matrix`) |
| **7. Buttons and actions** | `View Parents` / `View Students` deep links; `Copy Role Matrix` (for support/audit); **no** `Edit Role` or `Make SuperAdmin` buttons in v1 |
| **8. Forms and input fields** | Optional capability search filter (*"filter permissions, e.g. 'assignments'"*); no role-editing forms |
| **9. Validation rules** | Displayed matrix must come from a single shared backend/frontend constant verified by contract tests so UI never drifts from actual guards (`ADM06-GAP-05`) |
| **10. Loading state** | Skeleton cards if fetched remotely; instant render if bundled constant |
| **11. Empty state** | Search with no matching capability → *"No permissions match '{query}'"* |
| **12. Error state** | Non-SuperAdmin → `PermissionDeniedState` / GoRouter redirect to `/superadmin/login`; remote matrix fetch failure → bundled read-only copy + retry notice |
| **13. Success state** | Accurate matrix rendered; deep links open filtered directory |
| **14. Responsive behaviour** | Phone: stacked role cards + horizontally scrollable matrix (or per-capability cards); Tablet/Desktop: 4-column role cards + full matrix table |
| **15. Accessibility requirements** | ✓ / ✗ accompanied by text (`Allowed`, `Read-only`, `Denied`), not color alone; table headers use `scope="col"` |
| **16. API calls triggered** | Optional `GET /api/superadmin/roles/matrix` (proposed — or bundled versioned constant); `POST /api/superadmin/users/action` (`revoke_sessions`, once approved in `ADM03-GAP-05`) |
| **17. Data displayed** | Role names, token/session TTLs, permission matrix, policy notices |
| **18. Permission requirements** | SuperAdmin JWT only |

### E.2 Target Unified Authorization Flow

```mermaid
flowchart TD
    Req[Incoming Request + Bearer Token] --> Which{Route prefix}
    Which -- "/api/superadmin/*" --> SA[get_current_superadmin<br/>HS256 + sessions + role == superadmin]
    Which -- "/api/* (legacy canonical)" --> PA[resolve_principal<br/>HS256 + sessions → Principal<br/>role ∈ student, parent, superadmin]
    Which -- "/api/v1/* (internal / deferred)" --> FB[Firebase verify_id_token<br/>role ∈ student, parent, admin/teacher<br/>GAP-01: unify or keep internal-only]
    Which -- "/api/vector-search/* & embeddings" --> INT{Internal-only guard<br/>FIX ADM06-GAP-02}

    SA --> CheckRole{Role & Ownership Check}
    PA --> CheckRole
    INT -->|role != superadmin| Deny403[403 Forbidden]
    INT -->|superadmin| Allow[Handler]

    CheckRole -->|Unauthenticated / revoked| Deny401[401 Unauthorized]
    CheckRole -->|Student-only write & role != student<br/>resolve_student_actor| Deny403
    CheckRole -->|Parent-only write & role != parent| Deny403
    CheckRole -->|Target student ≠ self & not linked parent & not superadmin-read<br/>authorize_student_target| Deny403
    CheckRole -->|Authorized| Allow
```

---

## F. API Documentation

### F.1 Existing Role Enforcement Dependencies (No Role-Management CRUD Exists)

| Dependency / Endpoint | File & Lines | Accepted Roles | Returns / Raises | Used By |
|---|---|---|---|---|
| `get_current_superadmin` | `auth_middleware.py:229-299` | `role == "superadmin"` (and `is_student != True`) | `Dict` JWT payload; `401` missing/expired/invalid/revoked; `403 "SuperAdmin privileges required"` | All 33 protected `/api/superadmin/*` routes |
| `get_current_user_testing` (`get_verified_principal`) | `testing_auth.py:62-124, 186-190` | `student`, `parent`, `superadmin` (verified HS256 + revocation) | `MockUserDict` (`role`, `parent_id`, `student_id`, `is_superadmin`, ...) | Most `/api/*` routers |
| `get_current_student_testing` | `testing_auth.py:193-203` | `student` only | `MockUserDict`; `403 "This endpoint requires a student account."` | Student-only routes |
| `get_current_parent_testing` | `testing_auth.py:206-216` | `parent` only (**blocks SuperAdmin**) | `MockUserDict`; `403 "This endpoint requires a parent account."` | `exam_router.py:334, 532` (`/api/onboarding/*`) |
| `auth_middleware.get_current_user` | `auth_middleware.py:142-226` | **Any valid HS256 token with `parent_id` or `student_id`** (no role check) | **`str`** (`parent_id or student_id`) — `"superadmin_root"` for admin | `hermes_router`, `embedding_router`, `vector_search_router` (prod) |
| `resolve_student_actor` | `marks_router.py:130-141` | `student` only | `student_id: str`; `403 "Only the student account can modify this record."` | MARKS write endpoints |
| `require_assignment_creator` | `marks_router.py:155-173` | `superadmin` only (`GAP-015`) | `principal`; `403 "Only administrators can create assignments."` | `POST /api/assignment/teacher/create` |
| `core.security.get_current_principal` | `core/security.py:87-124` | `student`, `teacher`, `parent`, `admin` (Firebase ID token) | `Principal(user_id, role, name)`; `401`/`403`/`422` | `/api/v1/*` routers incl. `teacher_router` |
| `POST /api/superadmin/users/action` | `superadmin_router.py:966-1073` | `superadmin` | `{ status, message }` | 6 support actions — **no role/status actions today** (`ADM06-GAP-03`) |

### F.2 Proposed Additions (Require Owner Approval)

| Method | Endpoint | Purpose | Status |
|---|---|---|---|
| `GET` | `/api/superadmin/roles/matrix` | Return the canonical RBAC capability matrix & policy flags (`assignment_creation: "superadmin"`, `push_notifications: false`, `api_v1_enabled: false`) so Web & Flutter render identical rules | **NOT IMPLEMENTED** |
| `POST` | `/api/superadmin/users/action` (`revoke_sessions`, `suspend_user`, `activate_user`) | Account safety controls (`ADM03-GAP-05`) | **NOT IMPLEMENTED** |

### Actual Role & Error JSON Examples

**Canonical HS256 JWT claims (target after `ADM06-GAP-03` / `ADM01-GAP-03` cleanup):**
```json
// Student
{ "role": "student", "student_id": "child_abc123", "child_id": "child_abc123", "jti": "…", "iat": 1797400000, "exp": 1797486400, "type": "access" }
// Parent
{ "role": "parent", "parent_id": "parent_abc123", "jti": "…", "iat": 1797400000, "exp": 1797486400, "type": "access" }
// SuperAdmin
{ "role": "superadmin", "admin_id": "superadmin_root", "email": "admin@eklavya.ai", "jti": "…", "iat": 1797400000, "exp": 1797486400, "type": "access" }
```

**Wrong-role `403` responses (verified strings):**
```json
{ "detail": "SuperAdmin privileges required" }
{ "detail": "Only the student account can modify this record." }
{ "detail": "Only administrators can create assignments." }
{ "detail": "This endpoint requires a parent account." }
```

---

## G. Database Documentation

No `roles` or `permissions` collection exists — authorization is code-enforced against JWT claims + ownership fields in Firestore.

| Collection / Claim Store | Role-Related Fields | How Used | Consistency / Security Notes |
|---|---|---|---|
| HS256 JWT (stateless + `sessions`) | `role` (absent on Student JWTs today), `is_student`, `parent_id`, `student_id`, `child_id`, `admin_id` | Primary role signal for `/api/*` | **Add explicit `role` to Student JWTs; remove `parent_id` from SuperAdmin JWTs** (`ADM06-GAP-03`, `ADM01-GAP-03`) |
| Firebase Auth custom claims (`auth.users`) | `role` (`student`/`parent`/`teacher`/`admin` per `core/security.py:31`) | Read by `/api/v1/*` `get_principal_from_token` (`:81-82`) | **Never written by backend code** (`set_custom_user_claims` absent) → defaults to `"student"`; `"superadmin"` not in `ROLES` (`ADM06-GAP-01/03`) |
| `parents/{uid}` | `role: "parent"`, `disabled?` (proposed) | Profile & login | No role changes permitted via API |
| `children/{child_id}` | `parent_id`, `role: "student"` | Ownership (`authorize_student_target`, `_enforce_child_ownership`) | `parent_id` drives linked-parent read access (`PAR14-GAP-05`) |
| `sessions` | `user_id`, `parent_id`, `student_id`, `role`, `revoked` | Revocation check on every request | Add `suspend_user`/`revoke_sessions` to bulk-revoke by `user_id` (`ADM03-GAP-05`) |
| `classes/{class_id}` (internal `/api/v1`) | `teacher_ids: []` | `teacher_service` class-scope check (`teacher_router.py:6`) | Out of client scope; do not expose in SuperAdmin mobile v1 |

---

## H. Flutter Implementation Specification (No Code)

1. **Canonical `SessionRole` & claims (`ADM06-GAP-01`, `ADM06-GAP-06`):**
   - Extend `Role` (`session_scope.dart`) to `{ student, parent, superadmin }` (keeping `child` as a deprecated alias or migrating call sites cleanly) with explicit `storagePrefix` (`child_session`, `parent_session`, `admin_session`).
   - Decode `role` from the JWT payload (falling back to `is_student` for legacy student tokens) and **never** infer admin from `!isStudent`.
2. **Scope-aware request routing (`ADM06-GAP-01`):**
   - `AuthInterceptor` attaches the token belonging to the target route's required role (`/superadmin/*` → `Role.superadmin`, `/parent/*` → `Role.parent`, `/child/*` → `Role.student`); shared read routes (`/api/analytics/*`, `/api/schedule/*`) use the active portal's session explicitly.
   - **Never call `/api/v1/*`** from Flutter until `GAP-01` dual-auth is resolved (`REC-02`).
3. **`AdminRolesAndPermissionsPage` (Flutter):**
   - Feature: `features/superadmin/presentation/pages/admin_roles_permissions_page.dart` + route `/superadmin/roles`.
   - Render role cards & permission matrix from a typed `RbacMatrix` model (bundled constant verified against `GET /api/superadmin/roles/matrix` if approved), with capability search, deep links to filtered User Directory, and Light Lavender glass styling.
4. **Backend alignment required (Wave 0 / `ADM-21`, owner approval):**
   - Deprecate `auth_middleware.get_current_user` (`str`) in favor of `testing_auth.get_current_user` (`MockUserDict`) in `hermes_router`, `embedding_router`, and `vector_search_router` (`ADM06-GAP-01`).
   - Add `Depends(get_current_superadmin)` (or explicit operator guard) to all `vector_search_router` and `embedding_router` endpoints (`ADM06-GAP-02`).
   - Add `"role": "student"` to `generate_student_access_token`, remove `"parent_id"` from `generate_superadmin_access_token`, and add a single startup/CI check that every protected route declares an explicit role dependency (`ADM06-GAP-03`, `ADM06-GAP-06`).
   - Add `revoke_sessions` / `suspend_user` to `/users/action` (`ADM03-GAP-05`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Protect internal-only routers (`ADM06-GAP-02`):** Add `get_current_superadmin` to all `/api/vector-search/*` and `/api/embedding*` endpoints; add regression tests asserting Student/Parent JWTs get `403` | Internal infrastructure endpoints no longer callable by students/parents | `ADM-00` approved; owner sign-off |
| **2** | **Unify legacy principal resolution (`ADM06-GAP-01`, `ADM06-GAP-03`):** Replace `auth_middleware.get_current_user` with `testing_auth.get_current_user` in `hermes_router`, `embedding_router`, `vector_search_router`; add `"role": "student"` to student JWTs and drop `parent_id` from admin JWTs; document `/api/v1` as internal-only until `GAP-01` is resolved | One canonical principal type & role vocabulary across `/api/*` | `PAR-19` Wave 0 coordination (`PAR19-GAP-01`) |
| **3** | **Close privileged-action drift (`ADM06-GAP-04`):** Enforce Student-only on `/api/hermes/sessions/{id}/end` (`STU16-GAP-07`), Parent-only + `goal_id` ownership on `/api/parent/goals/*` (`PAR05-GAP-01/05`), diagnostic start/submit ownership (`PAR07-GAP-02`), and SuperAdmin read-only bypass on Parent/Hermes reads (`ADM04-GAP-05`, `ADM05-GAP-01`) | Every cell in §C.3 RBAC matrix matches actual backend behavior | Step 2 |
| **4** | **Add account safety actions (`ADM06-GAP-03`, `ADM03-GAP-05`):** Implement `revoke_sessions` & `suspend_user`/`activate_user` in `/users/action` + login/request enforcement + audit | Compromised accounts can be locked immediately | Owner approval |
| **5** | **Build read-only Roles & Permissions UI (Web & Flutter) + RBAC matrix CI test (`ADM06-GAP-05`/`06`):** Add `/superadmin/roles` (bundled/shared matrix + policy notices + deep links), Light Lavender theme, and a parametrized cross-router RBAC test suite | Truthful admin reference UI and CI-enforced permission boundaries | Steps 1–4; `ADM-01` Flutter session |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Internal routers locked down | Backend RBAC | Student JWT & Parent JWT call all `/api/vector-search/*` and `/api/embedding*` endpoints | All return `403 Forbidden`; SuperAdmin succeeds (`ADM06-GAP-02`) |
| Single principal contract on `/api/*` | Backend unit / static AST check | Scan all `/api/*` routers for `auth_middleware.get_current_user` vs `testing_auth.get_current_user` | Zero legacy `str`-returning dependencies on `/api/*`; `hermes` SuperAdmin read no longer `401`s (`ADM06-GAP-01`, `ADM04-GAP-05`) |
| Canonical JWT claims | Backend unit | Decode Student, Parent, and SuperAdmin access tokens | Every token has explicit `role`; Student has `student_id` (no `parent_id`); SuperAdmin has `admin_id` (no `parent_id`) (`ADM06-GAP-03`) |
| Full cross-router RBAC matrix | Backend parametrized test | For every protected endpoint in `/openapi.json`, call with (a) no token, (b) Student, (c) unlinked Parent, (d) linked Parent, (e) SuperAdmin | Matches §C.3 expected `401` / `403` / `200`/`404` for **every** route — zero unguarded routes (`ADM06-GAP-06`) |
| Privileged-action boundaries | Backend security | Parent calls `/assignment/teacher/create`; Student calls `/parent/goals/{self}`; Parent calls `/diagnostic-test/{id}/start` & `/hermes/sessions/{id}/end` | All return `403` (`ADM06-GAP-04`, `PAR00-GAP-03`, `PAR05-GAP-05`, `STU16-GAP-07`) |
| `/api/v1` isolation | Backend security | Custom HS256 `/api/*` JWT sent to `/api/v1/teacher/classes/{id}/progress` | Rejected (`401`) — never accepted as Firebase token (`GAP-01`) |
| Roles & Permissions UI | Web DOM + Flutter widget + router test | Non-admin opens `/superadmin/roles`; admin opens & filters `"assignments"` | Non-admin redirected/denied; admin sees SuperAdmin-only assignment policy, internal-only teacher badge, and working directory deep links (`ADM06-GAP-05`/`06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM06-GAP-01` (P1 — Three incompatible auth stacks, role vocabularies, and principal return types):**
   - **Evidence:**
     - `middleware/testing_auth.py:62-119` (`/api/*`) verifies custom HS256 JWTs → `MockUserDict` with `student`/`parent`/`superadmin`.
     - `middleware/auth_middleware.py:142-226` (`get_current_user`, used by `hermes_router.py:26`, `embedding_router.py`, `vector_search_router.py:48`) ignores `payload["role"]` and returns a plain `str` (`parent_id or student_id`), turning SuperAdmin tokens into `"superadmin_root"` (`401` in `hermes_router.resolve_child_access`, `ADM04-GAP-05`).
     - `core/security.py:10, 31, 81-82` (`/api/v1/*`) verifies Firebase ID tokens with `ROLES = ("student", "teacher", "parent", "admin")` — `"superadmin"` is coerced to `"student"`, HS256 tokens are rejected (`GAP-01`), and `teacher_router.py:57-59` expects `"admin"`.
   - **Affected files:** `Backend/middleware/{testing_auth,auth_middleware}.py`, `Backend/core/security.py`, `Backend/routers/{hermes_router,embedding_router,vector_search_router,teacher_router}.py`.
   - **Required fix:** Standardize all `/api/*` routers on `testing_auth.get_current_user` (`MockUserDict`), and keep `/api/v1/*` explicitly internal-only until `GAP-01` is resolved.

2. **`ADM06-GAP-02` (P1 — Internal-only vector-search and embedding routers have no role restrictions):**
   - **Evidence:** `vector_search_router.py:18-20` declares itself *"INTERNAL-ONLY (GAP-048)… for operators"*, yet all 5 endpoints (`:181, 334, 468, 605, 718`) require only `Depends(get_current_user)` with no role check — any Student/Parent JWT can call them in production. `embedding_router.py` also uses `auth_middleware.get_current_user` without an admin check.
   - **Affected files:** `Backend/routers/vector_search_router.py`, `Backend/routers/embedding_router.py`.
   - **Required fix:** Require `get_current_superadmin` (or an explicit internal-operator credential) on every endpoint in both routers.

3. **`ADM06-GAP-03` (P1 — No role/status management API or UI, missing Firebase custom-claims writer & non-canonical JWT claims):**
   - **Evidence:** Grep across `Backend/` finds **zero** `set_custom_user_claims` calls, so real Firebase ID tokens on `/api/v1/*` default to `role="student"` (`core/security.py:81`). No endpoint exists to suspend a user, revoke a user's sessions, or manage roles (`superadmin_router.py:275-282`, `:1073`). `generate_student_access_token` (`token_service.py:506-515`) omits `"role": "student"`, while `generate_superadmin_access_token` (`:201`) injects `parent_id: "superadmin_root"`.
   - **Affected files:** `Backend/services/token_service.py`, `Backend/routers/superadmin_router.py`, `Frontend_Website/src/superadmin/`.
   - **Required fix:** Emit canonical `role` claims, implement `revoke_sessions`/`suspend_user` in `/users/action` (`ADM03-GAP-05`), and keep SuperAdmin provisioning operator-only (or Firebase custom claims + MFA if approved in `ADM01-GAP-02`).

4. **`ADM06-GAP-04` (P2 — Privileged-action policy drift across routers and client portals):**
   - **Evidence:** `require_assignment_creator` (`marks_router.py:155-173`, `GAP-015`) restricts assignment creation to SuperAdmin while Parent Web/Flutter show builder UI (`PAR00-GAP-03`); `POST /api/hermes/sessions/{id}/end` lacks a Student-only check (`STU16-GAP-07`); `_enforce_child_ownership` (`parent_dashboard_router.py:78-79`) lets Students mutate Parent goals (`PAR05-GAP-05`); diagnostic `start`/`submit` omit Parent checks (`PAR07-GAP-02`); `get_current_parent_testing` (`testing_auth.py:206-216`) blocks SuperAdmin read on `/api/onboarding/*`.
   - **Affected files:** `Backend/routers/{hermes_router,parent_dashboard_router,diagnostic_test_router,exam_router}.py`, Parent Web/Flutter homework UI.
   - **Required fix:** Enforce §C.3 matrix uniformly and align client navigation/actions.

5. **`ADM06-GAP-05` (P2 — No centralized RBAC reference UI or matrix endpoint in SuperAdmin):**
   - **Evidence:** `SuperadminPanel.tsx:25-40` has no Roles & Permissions destination; `MODULE_ROADMAP.md:99` notes "Fixed JWT roles; no dynamic role-editor API" but provides no in-app reference or contract-verified permission matrix for operators.
   - **Affected files:** `Frontend_Website/src/superadmin/`, `Android_App/lib/features/superadmin/`, `Backend/routers/superadmin_router.py` (optional `/roles/matrix`).
   - **Required fix:** Implement the read-only `AdminRolesAndPermissionsPage` (Step 5).

6. **`ADM06-GAP-06` (P1 — Flutter `Role` lacks `superadmin`, no Roles UI, and no single cross-router RBAC matrix test):**
   - **Evidence:** `Android_App/lib/core/session/session_scope.dart:2-14` declares only `parent, child`; zero Flutter admin screens exist (`ADM00-GAP-01`). Backend tests (`test_superadmin_security.py`, `test_phase3_parent_portal.py:47-106`) test selected routers in isolation — no parametrized test iterates all `/openapi.json` routes against all roles, which allowed `ADM06-GAP-02`, `STU16-GAP-07`, and `PAR05-GAP-05` to persist.
   - **Affected files:** `Android_App/lib/core/session/session_scope.dart`, `Android_App/lib/features/superadmin/**`, `Backend/tests/`.
   - **Required fix:** Extend `Role` and add the OpenAPI-driven cross-router RBAC matrix test in CI (Step 5).

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Keep role editing out of the mobile app:** Even after named admin accounts (`ADM01-GAP-02`) are introduced, provisioning new SuperAdmins should require out-of-band operator action + MFA, never a mobile dropdown.
- **Fine-grained admin scopes (future):** If multiple staff operators are added, introduce read-only `support_admin` vs `billing_admin` vs `superadmin` claims rather than a general-purpose permission editor.
- **Startup route-guard audit:** Add a FastAPI startup/CI check that fails the build if any non-public route lacks a recognized auth dependency.

---

## Unresolved Questions for Owner

1. **Internal routers:** Confirm `/api/vector-search/*` and `/api/embedding*` should be locked to **SuperAdmin-only** (recommended per `GAP-048`), or disabled entirely in production?
2. **Account safety actions:** Approve adding `revoke_sessions` and `suspend_user`/`activate_user` to `/api/superadmin/users/action`?
3. **Roles & Permissions UI:** Approve adding the read-only `/superadmin/roles` reference screen (Web & Flutter) without any in-app role editor?
