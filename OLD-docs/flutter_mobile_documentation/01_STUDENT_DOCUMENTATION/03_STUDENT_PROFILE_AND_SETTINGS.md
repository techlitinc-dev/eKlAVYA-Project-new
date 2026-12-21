# Student Module — Profile & Settings

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Profile & Settings (Self-Profile, Preferences, Session & Account Actions) |
| **Persona** | Student |
| **Module ID** | `STU-03` |
| **Priority** | **P1** |
| **Dependencies** | `STU-00` (`00_STUDENT_OVERVIEW.md`), `STU-01` (`01_STUDENT_AUTHENTICATION.md`); links to `STU-04` (Academic Profile), `STU-18` (Subscription), `STU-19` (Notifications), `STU-20` (Help & Support) |
| **Current implementation status** | **Web:** **Not implemented** (no `/student/profile` or `/student/settings` route; header user chip links to `/login`) · **Backend:** **Partially implemented** (read-only `GET /api/auth/me/child` + logout exist; `PUT`/`DELETE /api/onboarding/child/{child_id}` are parent-scoped and **broken with `NameError` → `500`**; password updates ignored) · **Flutter:** **Partially implemented** (`ChildProfileViewPage` / `ChildProfileEditPage` are **parent-side** screens; **no Student Profile/Settings screen exists**) |
| **Source files analysed** | `Frontend_Website/src/App.tsx`, `Frontend_Website/src/components/AppShell.tsx`, `Backend/routers/{child,login,preferences,exam}_router.py`, `Backend/services/{child_service,login_service,preferences_service}.py`, `Backend/models/child_models.py`, `Android_App/lib/features/child/presentation/pages/{child_profile_view_page,child_profile_edit_page,child_profile_create_page}.dart`, `Android_App/lib/features/child/presentation/widgets/child_profile_delete_dialog.dart`, `Android_App/lib/features/child/data/datasources/child_profile_remote_data_source.dart`, `Android_App/lib/features/child/data/dto/child_profile_dtos.dart`, `Android_App/lib/features/auth/data/repositories/session_repository_impl.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Gives students a safe place to view their own identity and academic details, manage personal learning preferences (language, target exam shortcut, reduced motion/theme), access Subscription & Help, and sign out — **without** exposing parent-only child-management actions (edit credentials, delete profile).
- **Problem it solves:** Today, Flutter's only profile screen (`ChildProfileViewPage`) belongs to the **Parent** persona and passes `parent_id` to `/api/onboarding/child`. Exposing it to students would either fail authorization (`403`) or hit the backend `NameError` (`500`) on update/delete.
- **Who uses it:** Authenticated students.
- **Expected outcome:** A dedicated `/child/settings` (and `/child/profile`) screen that reads real data from `GET /api/auth/me/child`, clearly marks parent-managed fields as read-only, persists safe local preferences, and signs out cleanly.

---

## C. Existing Application Analysis

### C.1 React Web
- `Frontend_Website/src/App.tsx` has **no** `/student/profile` or `/student/settings` route.
- `AppShell.tsx:337-344` renders the user name chip linking to `/login` ("Switch Account / Onboarding Wizard"); `AppShell.tsx:269` stores `selectedExam` in `AuthContext` (client-side exam selector: JEE Main 2026, JEE Advanced, NEET-UG, MHT-CET).

### C.2 Existing Flutter Profile Screens Are Parent-Scoped
- **`ChildProfileViewPage`** (`Android_App/lib/features/child/presentation/pages/child_profile_view_page.dart`):
  - Back button → `AppRoutes.parentDashboard` (line 48).
  - After edit/delete → calls `ref.read(parentDashboardControllerProvider.notifier).loadDashboard()` (lines 65, 252, 275).
  - Shows `Child ID`, `Academic Class`, `Student Age`, `Created On`, `Last Updated`, `Username`.
  - Contains a **disabled** `Reset Password` row: *"Coming soon — requires a backend change (gap #2). Password updates are disabled."* (lines 192–231).
  - Destructive `Delete Child Profile` button → `ChildProfileDeleteDialog`.
- **`ChildProfileEditPage`** (`child_profile_edit_page.dart`) opens via `MaterialPageRoute` (sheet/page) from `ChildProfileViewPage`.
- **`ChildProfileRemoteDataSourceImpl`** (`child_profile_remote_data_source.dart`):
  - Sends `queryParameters: {'parent_id': parentId}` on `POST/GET/PUT/DELETE /api/onboarding/child*`.
  - `ChildProfileUpdate` DTO includes `name`, `age`, `grade`, `currentLevel`, `username`, `password`.

### C.3 Backend Reality (`child_router.py`, `child_service.py`, `login_router.py`)
1. **Student self-profile (works):**
   - `GET /api/auth/me/child` (`login_router.py:1016-1044`) verifies the student JWT via `auth_middleware` and returns the caller's own `children/{child_id}` document (excluding `password_hash`). Already wrapped in Flutter by `AuthRemoteDataSourceImpl.getChildProfile()` and `SessionRepositoryImpl.restoreProfile(Role.child)`.
2. **Parent child-profile management (`/api/onboarding/child*`):**
   - `ChildService.update_child_profile` (`child_service.py:425-430`) requires `child_data["parent_id"] == parent_id` — a student passing their `child_id` as `parent_id` fails ownership (`403`).
   - **Confirmed backend bug (`NameError`):** `update_child_profile` (`child_router.py:321-325`) and `delete_child_profile` (`child_router.py:447-450`) do **not** declare `current_user: str = Depends(get_current_user)`, yet execute `token_parent_id = str(current_user)` (lines 370, 479). This raises `NameError`, caught by `except Exception` → **`500`**. (`POST` and `GET /child` do inject `Depends(get_current_user)`.)
   - **Password/username updates ignored:** `ChildService.update_child_profile` (`child_service.py:435-446`) only copies `name`, `age`, `grade`, and `current_level` into `update_data`. `updates.password` and `updates.username` are **silently ignored** (and if sent alone, trigger `400 "No fields provided to update"`). This confirms the disabled Reset Password button is intentional until a backend endpoint exists.
3. **Preferences & academic settings:**
   - `GET/PUT /api/onboarding/exam/preferences` (`exam_router.py`) updates subject preferences (covered in `STU-04`).
   - `GET/PUT /api/onboarding/preferences` (`preferences_router.py`) manages parent preferences (language, notification/report settings — parent-scoped).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| View own Student Profile | Read name, username/email, class, age, level, target exam | Open `/child/profile` or `/child/settings` | Loads real profile from token identity | **Backend ready; Flutter UI missing** | `GET /api/auth/me/child` | Student self | No Student UI consumes `getChildProfile()` today |
| Edit academic details (name, age, grade, level) | Update class/level | Tap Edit Profile | **Parent-only**; students see read-only fields + "Managed by your parent" | Parent-only (backend `PUT` currently broken) | `PUT /api/onboarding/child/{child_id}` | Parent JWT | `NameError` → `500` on `PUT` (STU03-GAP-01) |
| Change student password | Update login password | Tap Reset Password | Disabled with honest explanation | **Not implemented** | None (ignored by `ChildService.update_child_profile`) | Parent-only concept | Disabled in parent UI; no backend support (STU03-GAP-02) |
| Delete own account | Remove student profile | Tap Delete Profile | **Not allowed for students** (parent-only, and currently `500`) | Not allowed for Student | `DELETE /api/onboarding/child/{child_id}` | Parent JWT | `NameError` → `500` on `DELETE` (STU03-GAP-01) |
| Learning language preference | Choose Hermes/summary language (`en`, `hi`, `mr`, …) | Select language | Persisted locally + passed as `language` in Hermes requests | Partially implemented | `HermesChatRequest.language` | Student self | No dedicated settings screen to persist choice |
| Default target exam selector | Quick-switch exam context (JEE Main, Advanced, NEET, MHT-CET) | Tap exam chip | Filters practice/PYQ views | Partially implemented | `exam_scope` from `/api/hermes/today`; `PUT /api/onboarding/exam/preferences` | Student self | Persist selected exam across restarts |
| Theme & reduced motion | Light Lavender Luxury theme; respect OS reduced motion | Toggle / OS setting | Frosted white glass or opaque fallback | Partially implemented | Local (`SharedPreferences`) | Local | Flutter currently dark-only tokens (GAP-07) |
| Subscription shortcut | View current plan & manage billing | Tap Subscription & Plans | Opens `/child/subscription` | Missing in Flutter | `/api/payment/*`, `/api/hermes/entitlements` | Student own payer | `STU-18` (GAP-03) |
| Notifications & Help shortcuts | Open notification prefs / help | Tap rows | Navigates to `STU-19` / `STU-20` | Partially implemented | See `STU-19`, `STU-20` | Student self | — |
| Sign Out | End student session | Tap Sign Out → confirm | Revokes server session; clears child keys; keeps parent session | Fully implemented | `POST /api/auth/logout/child` | Student JWT | — |

---

## E. Screen-by-Screen Documentation (Proposed Flutter Screens)

> **Existing behavior:** No Student Profile/Settings screen exists in Flutter (`ChildProfileViewPage` is parent-only and must **not** be linked from `ChildShellPage`).
> **Proposed Flutter behavior:** Add `StudentSettingsPage` (`/child/settings`) with an embedded or linked `StudentProfileCard` (`/child/profile`).

### E.1 `StudentSettingsPage` (`/child/settings` 🆕)
1. **Screen name & purpose:** `StudentSettingsPage` — central hub for Student Profile, Preferences, Subscription, Support, and Sign Out.
2. **Entry point:** `ChildShellPage` → `More` sheet → `Profile & Settings` (and/or avatar tap on `ChildDashboardPage` app bar).
3. **Navigation destinations:**
   - Profile card → `/child/profile` (read-only self-profile detail).
   - Academic Profile → `STU-04` (exam date & subject preferences).
   - Subscription & Plans → `/child/subscription` (`STU-18`).
   - Notifications → `STU-19`; Help & Support → `STU-20`.
   - Switch to Parent (visible only if `SessionManager.getSession(Role.parent) != null`) → parent session switch/login.
   - Sign Out → confirmation dialog → `/welcome`.
4. **UI layout:**
   - `AppBar`: `Profile & Settings` (back → `/child/dashboard`).
   - Section 1: **Student Profile Card** (avatar/soft-3D icon, name, `@username`, `Class X • currentLevel` `StatusPill`, chevron → `/child/profile`).
   - Section 2: **Learning Preferences** (Hermes Language dropdown, Default Exam Practice Target selector, Reduced Motion / Glass Fallback toggle).
   - Section 3: **Account & Plan** (Subscription & Plans row with current plan badge; Academic Profile row).
   - Section 4: **Support & Session** (Help & Support row; Switch to Parent row if available; destructive `Sign Out` button).
5. **Buttons & actions:** Dropdowns save immediately to `SharedPreferences`; Sign Out opens `GlassDialog` confirmation.
6. **Forms & validation:** Language limited to supported Hermes codes (`en`, `hi`, `mr`, etc.); exam target limited to `jee_main`, `jee_advanced`, `neet`, `mht_cet`.
7. **Loading state:** `SkeletonLoader` on the profile header while `restoreProfile(Role.child)` completes.
8. **Empty state:** If `/api/auth/me/child` returns `404`, show profile header fallback from session (`displayName` + `actorId`) with a retry banner — never block settings/logout.
9. **Error state:** Inline retry banner if profile fetch fails (`401` triggers token refresh first).
10. **Success state:** Snackbar "Preferences saved" on change; clean navigation on logout.
11. **Responsive & accessibility:** Single column on phone (`maxWidth: 720` centered on tablet); semantic headers (`Settings section: Learning Preferences`); ≥48dp list tiles; AA contrast.
12. **API calls triggered:** `GET /api/auth/me/child` (via `SessionRepository.restoreProfile(Role.child)`); `POST /api/auth/logout/child` on confirm.
13. **Permission requirements:** Student JWT; **never** renders Edit/Delete Child Profile buttons (those are parent-only).

### E.2 `StudentProfileDetailPage` (`/child/profile` 🆕)
1. **Purpose:** Read-only view of the student's own academic & login identity.
2. **Layout:** Reuses `_ProfileDetailRow` styling from `ChildProfileViewPage` (name + level pill, Class, Age, Username, Email, Child ID, Created On, Last Updated).
3. **Parent-managed notice:** Informational `GlassCard`: *"Your name, class, age, and password are managed by your parent. Contact your parent to update them."* (No disabled fake buttons; just an honest note.)
4. **States:** Loading skeleton / `ErrorState` with retry / read-only data / `404` fallback.
5. **API:** `GET /api/auth/me/child`.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/auth/me/child` | Student JWT | Header `Authorization: Bearer <token>` | `200` child profile map (`child_id`, `name`, `username`, `email`, `age`, `grade`, `current_level`, `parent_id`, `created_at`, `updated_at`; **no `password_hash`**) | `401` expired/revoked, `404` not found, `500` | `StudentSettingsPage`, `StudentProfileDetailPage` | Refresh once on `401`; show retry banner on failure; keep Sign Out usable |
| `POST` | `/api/auth/logout/child` | Student JWT | None | `200 { "message": "Logged out successfully" }` | `401`, `500` | `StudentSettingsPage` | Always clear local child session in `finally` and navigate to `/welcome` |
| `PUT` | `/api/onboarding/child/{child_id}` | **Parent only** (`parent_id` query must match parent token) | `ChildProfileUpdate` (`name?`, `age?`, `grade?`, `current_level?`) | `200 ChildProfileResponse` | **`500` (`NameError` bug)**, `403`, `400`, `404` | **Parent only — do not call from Student UI** | Document as blocked until backend injects `Depends(get_current_user)` |
| `DELETE` | `/api/onboarding/child/{child_id}` | **Parent only** | `parent_id` query | `200 { message, child_id }` | **`500` (`NameError` bug)**, `403`, `404` | **Parent only — do not call from Student UI** | Never expose to students |

---

## G. Database Documentation

| Collection | Verified fields | Read/Write via FastAPI | Student access |
|---|---|---|---|
| `children` | `child_id`, `parent_id`, `name`, `username`, `email`, `age`, `grade`, `current_level`, `created_at`, `updated_at`, `password_hash` (never returned) | Read by `GET /api/auth/me/child`; written by parent-only `ChildService` | **Read-only** (self only) |
| `sessions` | `revoked`, `last_activity`, `token_hash` | Read on `/me/child`; `revoked: true` on `/logout/child` | Server-managed |
| `preferences` / `exam_preferences` | Language & exam/subject preferences | Read/written by preference & exam routers | Parent-scoped for `/api/onboarding/preferences`; student exam prefs in `STU-04` |
| Local device (`SharedPreferences`) | `student.language`, `student.practice_exam`, `ui.reduced_motion` | Read/written on device (non-sensitive only) | Never store tokens, passwords, or PII beyond display prefs |

*Security rule: Students must never receive `password_hash`, and students cannot mutate `children` or delete accounts.*

---

## H. Flutter Implementation Specification (No Code)

- **New screens:**
  - `Android_App/lib/features/child/presentation/pages/student_settings_page.dart` (`StudentSettingsPage`)
  - `Android_App/lib/features/child/presentation/pages/student_profile_detail_page.dart` (`StudentProfileDetailPage`)
- **Routes (`routes.dart` + `app_router.dart`):** Add `AppRoutes.childSettings = '/child/settings'` and `AppRoutes.childProfile = '/child/profile'` inside the `ChildShellPage` `ShellRoute`; add `Profile & Settings` to `kChildMoreDestinations`.
- **State management:** Add `studentProfileProvider` (`FutureProvider.autoDispose`) calling `SessionRepository.restoreProfile(Role.child)`; add `studentPreferencesProvider` (`NotifierProvider`) backed by `SharedPreferences`.
- **Strict persona separation:** Do **not** reuse `ChildProfileViewPage` or `ChildProfileEditPage` in the Student shell — they depend on `parentDashboardControllerProvider` and `parent_id` query params. Extract only the stateless `_ProfileDetailRow` into a shared widget if desired.
- **Logout:** Reuse `SessionRepository.logout(Role.child)` inside a `GlassDialog` confirmation; on completion `context.go(AppRoutes.parentWelcome)`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add `/child/profile` and `/child/settings` route constants + `GoRoute`s inside `ChildShellPage` | Routes guarded by `resolveChildRedirect` | `STU-00`, `STU-01` |
| 2 | Add `Profile & Settings` to `kChildMoreDestinations` | More sheet navigates to `/child/settings` | Step 1 |
| 3 | Create `studentProfileProvider` wrapping `SessionRepository.restoreProfile(Role.child)` | Returns real profile map from `/api/auth/me/child` with `AsyncValue` states | Step 1 |
| 4 | Build `StudentProfileDetailPage` (read-only rows + parent-managed notice) | Displays real profile; zero Edit/Delete/Reset buttons | Step 3 |
| 5 | Build `StudentSettingsPage` (profile header, preferences, subscription/help links, Sign Out) | All rows navigate to correct Student modules | Steps 2–4 |
| 6 | Implement `studentPreferencesProvider` persisted in `SharedPreferences` (language, practice exam, reduced motion) | Preferences survive cold restart and feed Hermes/PYQ defaults | Step 5 |
| 7 | Add Sign Out confirmation dialog wired to `logout(Role.child)` | Revokes server session, clears child keys only, lands on `/welcome` | Step 5 |
| 8 | Apply Light Lavender Luxury theme & semantic labels | AA contrast, ≥48dp tiles, tablet centered layout | Phase 5 theme |
| 9 | *(Backend dependency — report, do not change here)* Flag `NameError` in `PUT`/`DELETE /api/onboarding/child/{child_id}` & ignored password updates to backend owner | Tracked for Parent module `PAR-04` | None |
| 10 | Run widget, RBAC & persistence tests (§J) | Student cannot reach parent edit/delete; profile & logout work end-to-end | Steps 1–8 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student opens `/child/settings` | Positive | Profile header loads real `name`, `@username`, `Class X` from `/api/auth/me/child` |
| Student opens `/child/profile` | Positive | Read-only academic details render; `password_hash` never present in UI or logs |
| Check action buttons on Student Profile | RBAC / negative | **No** `Edit Profile`, `Delete Child Profile`, or enabled `Reset Password` buttons exist |
| Student attempts `PUT /api/onboarding/child/{id}` with student JWT | Negative / RBAC | Never triggered by UI; backend rejects/does not mutate parent-owned record |
| Change Hermes language & default practice exam → kill & relaunch app | Persistence | Selections restored from `SharedPreferences`; Hermes requests send chosen `language` |
| `/api/auth/me/child` returns `500` | API failure | Settings page still renders; header shows session name + retry banner; Sign Out still works |
| `/api/auth/me/child` returns `401` (expired access token) | Auth refresh | Single-flight refresh succeeds; profile loads |
| Sign Out → Cancel | Negative | Dialog dismisses; session remains active |
| Sign Out → Confirm | Positive / security | Server session revoked; child keys deleted; parent keys preserved; lands on `/welcome` |
| Back button from `/child/settings` | Navigation | Returns to `/child/dashboard` (never `/parent/dashboard`) |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | No overflow; section headers & tiles announced correctly; ≥48dp targets |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU03-GAP-01 (P1 — broken backend endpoints):**
   - **Evidence:** `Backend/routers/child_router.py:321-325` (`update_child_profile`) and `:447-450` (`delete_child_profile`) use `token_parent_id = str(current_user)` without declaring `current_user: str = Depends(get_current_user)` (unlike `POST`/`GET` at lines 93, 214).
   - **Impact:** Any call to `PUT` or `DELETE /api/onboarding/child/{child_id}` raises `NameError` → `500 Internal Server Error`. Affects Parent `ChildProfileEditPage` and `ChildProfileDeleteDialog` too.
   - **Action:** Documented for backend fix; Student UI must not call these endpoints.
2. **STU03-GAP-02 (P2 — password/username updates unsupported):**
   - **Evidence:** `Backend/services/child_service.py:435-446` only copies `name`, `age`, `grade`, `current_level` into `update_data`, ignoring `username` and `password`.
   - **Impact:** Even after fixing `STU03-GAP-01`, sending only `password`/`username` returns `400 "No fields provided to update"`. Flutter's disabled Reset Password notice ("gap #2") is accurate.
3. **STU03-GAP-03 (P1 — missing Student Profile/Settings UI):** Neither React web nor Flutter has a Student Profile/Settings screen; existing `ChildProfileViewPage` is strictly parent-side (`child_profile_view_page.dart:48,65`).
4. **GAP-07:** Flutter theme tokens are still dark (`#0B1026`).

### Recommendations (Not Confirmed Bugs)
- Keep Student profile strictly read-only on mobile until a dedicated student-self endpoint (e.g., `PATCH /api/auth/me/child` with explicit allowed fields) is designed and approved by the backend team.
- Persist only non-sensitive UI/learning preferences locally; keep exam-date and subject-weight changes in `STU-04` via backend APIs.
