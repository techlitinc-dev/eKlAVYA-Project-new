# PHASE 05 — Child Management & Child Authentication

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Everything about children: parent creates/manages child profiles, generates credentials, links an existing student with OTP, and the child logs in with username/password — matching the website's parent-portal child management exactly.
**Prerequisites:** Phase 04 (parent session exists).
**Estimated effort:** 2–3 days.

---

## Task 5.1 — Contract

**Subtasks**

| App page | Route | API | Web equivalent |
|---|---|---|---|
| Child list & create | `/parent/children` | `POST /api/onboarding/child`, `GET /api/onboarding/child?parent_id=` | ParentPortal children section |
| Child profile view/edit | `/parent/children/:childId` | `GET/PUT/DELETE /api/onboarding/child...` (per `child_router`) | profile drawer |
| Link existing student | `/parent/children/link` | request-link-OTP + verify endpoints (`parent_dashboard_router`) | link flow |
| Reset student credentials | child profile page | parent-initiated reset endpoint (if absent: mark `blocked-by-backend`, show honest state — see GAP/F009) | web currently shows unavailable control; app must match, not fake |
| Child login | `/auth/login-child` | `POST /api/auth/login/child` | web student login |

Note the onboarding invariant from GAP-030: never advance onboarding state if child creation failed — the create call must succeed (and return `child_id`) before the UI proceeds.

---

## Task 5.2 — `features/child` data + domain (parent side)

**Subtasks**

1. `features/child/data/datasources/child_remote_data_source.dart` — list/create/update/delete child, request link OTP, verify link OTP, reset credentials (when available). DTOs with JSON serialization.
2. `data/repositories/child_repository_impl.dart` + `domain/repositories/child_repository.dart`; domain models `ChildProfile {childId, name, age, grade, currentLevel, exam?, username, createdAt}`.
3. `presentation/controllers/child_profiles_controller.dart` — list with pull-to-refresh; create with field validation (name required; age 6–18; grade/class from enum; level from enum); optimistic-off mutations with loading states; delete with `GlassDialog` confirm.

**Test:** controller + repository tests (mocked data source): CRUD transitions; validation errors; delete confirms.
**Expected output:** Green.

---

## Task 5.3 — Child list & create pages (parent)

**Subtasks**

1. `children_list_page.dart` (route `/parent/children`, entry from parent dashboard "Children" tile): child cards (avatar initial in soft-3d circle, name, grade chip, exam chip, "Linked" pill), FAB "Add Child".
2. `child_create_page.dart` — form identical to the website's create-child fields; on success: show the generated **username + temporary password** in a `GlassDialog` with copy buttons and a "I saved these" acknowledgement (the web shows them once — match that); only then navigate back and refresh the list.
3. `child_profile_page.dart` — view fields, edit (same form prefilled), delete/unlink (confirm dialog → success snackbar), link-existing entry, reset-credentials action (honest unavailable state if backend endpoint missing — GAP/F009).

**Test:** widget tests — create flow shows credentials dialog before popping; validation messages; delete confirm; list refresh after mutations.
**Expected output:** Green.

---

## Task 5.4 — Link existing student (OTP)

**Subtasks**

1. `link_child_page.dart` — enter student's username → request OTP (backend sends to the student channel; **never display the code** — GAP-006 fixed server-side; app must not expect it) → 6-digit input → verify → linked child appears in list.
2. States: wrong code (attempts remaining hint if the API provides it), expired code, student-not-found.

**Test:** widget tests with mocked controller — full link flow; error states.
**Expected output:** Green.

---

## Task 5.5 — Child login (student session)

**Subtasks**

1. `features/auth/presentation/pages/child_login_page.dart` (route `/auth/login-child`): username + password (support username OR email entry — web form wrongly enforces email-only for legacy username accounts per GAP/F004; the app accepts both, matching the backend), login → save `role: student` session with `childId` + parent linkage from the response → `context.go('/child/dashboard')`.
2. "A parent manages this account" hint linking to `/welcome`; maintenance-mode honest state.
3. Multiple children on one device: sessions are role-isolated (Phase 03); switching children = logout → login (document in settings).

**Test:** widget/controller — success creates student session; 401 generic error; username-without-email accepted (regression for F004).
**Expected output:** Green.

---

## Task 5.6 — Settings: logout & session info

**Subtasks**

1. `parent_settings_page.dart` (route `/parent/settings`): profile summary card, notification preference link (Phase 08 dashboard wiring), "Sign out" (confirm dialog → `SessionManager.clear(parent)` + router event → `/parent/login`), version/env footer.
2. Same page for student shell (`/child/settings` inside "More" tab): sign out clears student session only.

**Test:** widget tests — logout clears only the active role's session and redirects.
**Expected output:** Green.

---

## Phase 05 test files

`test/features/child/**`, `test/features/auth/pages/child_login_page_test.dart`, settings widget tests.

## Expected Output of Phase 05

1. Parent can create, view, edit, delete, and link children; sees generated credentials once.
2. Child logs in with username/password into an isolated student session.
3. Logout is role-scoped and secure.

## Definition of Done

- [ ] Create-child success gates progression (GAP-030 pattern).
- [ ] No OTP ever displayed or logged in the link flow.
- [ ] Username-only child login works.
- [ ] Parity-matrix rows for this phase marked implemented.
