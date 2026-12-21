# Parent Module — Child Linking & Management (Create Account, OTP Link, View/Edit/Delete & Unlink)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Child Linking & Management (Option A Create, Option B OTP Link, Profile View/Edit/Delete, Unlink & Multi-Child Consistency) |
| **Persona** | Parent (creates/links/manages own children); Student (account being created/linked; can still log in after unlink) |
| **Module ID** | `PAR-04` |
| **Priority** | **P0** (Option B linking **never delivers the OTP** `PAR04-GAP-02`; **`PUT`/`DELETE /api/onboarding/child/{id}` crash with `500` (`NameError`)** `PAR04-GAP-04`; **three divergent create paths with unenforced one-child rule & single-child profile view** `PAR04-GAP-01`; **hardcoded fake exam date written to wrong collection** `PAR04-GAP-03`; **delete leaves orphaned Auth users, active sessions & academic PII** `PAR04-GAP-04`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-02` (`02_PARENT_DASHBOARD.md` — `AddChildModalDialog`, child switcher), `PAR-05` (`05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` — exam selection wizard), `STU-01` (`login_child` contract), `STU-03` (profile edit/delete `500` blocker) |
| **Current implementation status** | **Backend:** Two create endpoints (`/api/onboarding/child` with Firebase Auth user; `/api/parent/children/create` without), OTP link endpoints (5-attempt lockout & 60s cooldown present, **but OTP never sent**), `unlink` (sets `parent_id=None`, preserves data), single-child `GET /api/onboarding/child`, and broken `PUT`/`DELETE` (`500`) · **Web:** `ParentPortal.tsx` Add Child modal (Option A / Option B) + `child_profile` tab · **Flutter:** Two separate create UIs (`ChildProfileCreatePage` username flow expecting a one-child `400` that never comes; `AddChildModalDialog` email flow + OTP link), single-child `ChildProfileViewPage` with imperative `MaterialPageRoute` edit & typed-name `ChildProfileDeleteDialog` |
| **Source files analysed** | `Backend/routers/{child_router,parent_dashboard_router,login_router}.py`, `Backend/services/{child_service,login_service}.py`, `Backend/models/child_models.py`, `Frontend_Website/src/pages/ParentPortal.tsx` (`addChildTab`, `child_profile` tab), `Android_App/lib/features/child/{data/datasources/child_profile_remote_data_source.dart,data/dto/child_profile_dtos.dart,presentation/controllers/{child_profile_create_controller,child_profile_view_controller,child_profile_edit_controller}.dart,presentation/pages/{child_profile_create_page,child_profile_view_page,child_profile_edit_page}.dart,presentation/widgets/child_profile_delete_dialog.dart}`, `Android_App/lib/features/parent/presentation/{pages/parent_dashboard_page.dart,controllers/parent_dashboard_controller.dart,data/datasources/parent_remote_data_source.dart}`, `Android_App/lib/features/onboarding/presentation/pages/onboarding_exam_select_page.dart` |

---

## B. Module Purpose

- **Why it exists:** Enables a parent to establish and manage the **parent ↔ student ownership link** that gates all academic monitoring:
  - **Option A — Create a new student account** with login credentials for the child.
  - **Option B — Link an existing student account** via a 6-digit OTP verified by the student.
  - **View / Edit / Delete / Unlink** child profiles while preserving data isolation between families.
- **Core invariants:**
  1. A student can be linked to **at most one parent** at a time (`children/{child_id}.parent_id`).
  2. **Unlink** removes the parent's access **without** deleting the student's account, login, tests, or progress.
  3. **Delete** (if offered) must have honest, well-defined semantics for login credentials, active sessions, and academic records — never leave orphaned auth users or misleading promises.
  4. Multi-child parents must be able to select **which** child they are viewing/editing — never silently operate on the first child.
- **Expected outcome:** One canonical create flow, a working OTP-link flow with real delivery, consistent multi-child profile management, and explicit product-approved delete/unlink semantics.

---

## C. Existing Application Analysis

### C.1 The Three Divergent Creation Paths & Unenforced One-Child Rule (`PAR04-GAP-01`)

| Path | Endpoint | Service method | Firebase Auth user? | Fields collected | Limit enforced? | Downstream issues |
|---|---|---|---|---|---|---|
| **1. Onboarding Wizard (Flutter `ChildProfileCreatePage`)** | `POST /api/onboarding/child?parent_id=` (`201`) | `ChildService.create_child_profile` (`child_service.py:91-228`) | **Yes** (`{username}@mentor-ai.local`, stores `firebase_uid`) | `name`, `age` (14–19), `grade` (9–12), `current_level`, `username` (globally unique), `password` | **NO** — docstring & router (`child_router.py:49-51, 148`) and Flutter `isOneChildConflict` (`child_profile_create_controller.dart:249-250`, `child_profile_create_page.dart:134`) expect `400 "one child profile"`, but **`create_child_profile` never calls `has_child()`** | No `target_exam` collected; creates unlimited children; `GET /api/onboarding/child` then returns only the **first** child, hiding later ones from `ChildProfileViewPage` |
| **2. Dashboard Modal Option A (`AddChildModalDialog`)** | `POST /api/parent/children/create` (`201`) | `ChildService.create_student_account` (`child_service.py:624-712`) | **NO** (Firestore `password_hash` only — sufficient for `login_child`, which reads Firestore only) | `name`, `email`, `password` (8–50, letter+number), `grade` (9–13), `target_exam` (`JEE`/`NEET`/`CET`/`Foundation`), optional `age` (default 16), `current_level` | **NO** | Auto-derives `username = email.split("@")[0]` (+ 4-hex suffix on collision); **writes fake `exam_date: "2027-01-24T00:00:00Z"` to `exam_preferences` (`PAR04-GAP-03`)** |
| **3. Dashboard Modal Option B (`AddChildModalDialog`) / Web Link Tab** | `POST /api/parent/children/link/request-otp` → `/verify-otp` | `request_student_link_otp` / `verify_student_link_otp` (`child_service.py:715-961`) | Existing student | `student_email` → 6-digit `otp` | Single parent per student enforced (`400` if already linked) | **OTP is never delivered to anyone (`PAR04-GAP-02`)** — flow cannot complete |

- **Single-child profile retrieval (`PAR04-GAP-01`):**
  - `GET /api/onboarding/child?parent_id=` → `ChildService.get_child_profile(parent_id)` returns **one** child (first match) or `404`.
  - Flutter `ChildProfileViewController.loadProfile()` (`child_profile_view_controller.dart:62-99`) calls this endpoint — so in a multi-child family, `ChildProfileViewPage` **always shows the first child**, ignoring the dashboard's `activeChildId`.
  - By contrast, `GET /api/parent/children` → `ChildService.get_children_for_parent` (`lines 569-621`) returns **all** linked children (defaulting missing `age=16`, `grade=11`, `current_level="intermediate"`, `target_exam="JEE"`).

### C.2 Option B — OTP Linking (`PAR04-GAP-02`)
- **`request_student_link_otp(parent_id, student_email)` (`child_service.py:715-827`):**
  1. Looks up `children.where("email", "==", email)`; if none and `@` present, falls back to `username == email.split("@")[0]` (`PAR04-GAP-05`).
  2. `404` if no student found; `400` if linked to another parent or already linked to this parent.
  3. **60s cooldown:** rejects with `429` if an unused `student_link` code for this email was created `< 60s` ago (`lines 764-789`).
  4. Generates a cryptographically random 6-digit OTP (`secrets.choice`), stores **SHA-256 hash** in `verification_codes` (`{email, code_hash, parent_id, student_id, type: "student_link", attempts: 0, created_at, expires_at: +10m, used: false}`).
  5. **Confirmed P1 (`PAR04-GAP-02`):** Returns `{"message": f"Verification OTP sent to {clean_email}", "student_email": clean_email, "expires_in_minutes": 10, "delivery_status": "pending_provider"}` — **no call to `delivery_service.build_email_provider()`, no SMS, no dev echo, no notification.** The OTP is unrecoverable (hash-only), so **no parent can ever complete Option B linking**.
  6. Resend after 60s does **not** mark prior unused codes `superseded`, leaving multiple valid OTPs active concurrently.
- **`verify_student_link_otp(parent_id, student_email, otp)` (`lines 829-961`):**
  - Queries active `student_link` codes matching `(email, parent_id, used=false)`.
  - **5-attempt lockout (`lines 866-876`):** Wrong hash increments `attempts` on all active docs; at `>= 5`, marks `used: true, locked_at` (good — stronger than email/phone verification in `PAR-01`).
  - Validates 10-minute expiry (fail-closed on unparseable timestamps), marks code `used: true`, re-checks single-parent cardinality, and sets `children/{id}.parent_id = parent_id`.

### C.3 Option A — Hardcoded Exam Date to Wrong Collection (`PAR04-GAP-03`)
- In `create_student_account` (`child_service.py:678-689`):
  ```python
  exam_ref = db.collection("exam_preferences").document(f"{parent_id}_{child_id}")
  exam_ref.set({
      "parent_id": parent_id, "child_id": child_id,
      "exam_type": request.target_exam,
      "exam_date": "2027-01-24T00:00:00Z",  # HARDCODED FAKE DATE
      "created_at": SERVER_TIMESTAMP
  })
  ```
- **`MicroTopicService.get_exam_scope`** (`micro_topic_service.py:183`) reads **`exam_selections/{child_id}`**, and **`HermesInsightsService._days_until_exam`** (`hermes_insights_service.py:111`) reads **`exam_selections/{child_id}`**.
- **Impact:** The hardcoded `"2027-01-24"` date sits in an unread collection (`exam_preferences`), while the child's real `exam_selections` doc is missing — so Hermes defaults to `JEE_MAIN` and countdowns show `null` even when the parent selected `NEET` or `CET`.

### C.4 Edit & Delete (`PAR04-GAP-04`)
- **`PUT /api/onboarding/child/{child_id}` (`child_router.py:321-402`):**
  - Signature is `(child_id: str = Path(...), request: ChildProfileUpdate = None, parent_id: str = Query(...))` — **`current_user` is missing from the signature**, yet line 370 executes `token_parent_id = str(current_user)` → **`NameError`** → caught by `except Exception` → **`500 "Failed to update child profile. Please try again later."`**.
  - Even after adding `current_user: str = Depends(get_current_user)`:
    - `ChildProfileUpdate` (`child_models.py:372-400+`) declares `name`, `age`, `grade`, `current_level`, `username`, `password`.
    - `ChildService.update_child_profile` (`child_service.py:433-446`) copies **only** `name`, `age`, `grade`, `current_level` — **`username` and `password` are silently ignored** (no re-hash, no uniqueness check, no Firebase Auth update).
    - Also lacks an explicit `role == "parent"` check (relies on `parent_id` query == token UID).
- **`DELETE /api/onboarding/child/{child_id}` (`child_router.py:447-510`):**
  - Same missing `current_user` parameter (`line 479`) → **`NameError` → `500`**.
  - Even after fixing the router, `ChildService.delete_child_profile` (`child_service.py:493-567`) **only calls `child_ref.delete()` on `children/{child_id}`**:
    - **Firebase Auth user** (`firebase_uid` from Option A wizard) is **not deleted/disabled** (orphaned).
    - **Active student sessions** (`sessions` created by `create_child_session`) are **not revoked** — `assert_token_not_revoked` checks only `sessions.revoked`, so already-issued access/refresh tokens keep working until expiry (up to 30 days).
    - **All academic & personal data** (`analytics_reports`, `test_submissions`, `schedules` + `/progress`, `hermes_sessions`, `hermes_messages`, `hermes_memory`, `hermes_usage`, `micro_states/{child_id}`, `smart_notebooks`, `error_notebook`, `subscriptions/{child_id}`, `exam_selections`) is **left orphaned in Firestore** — contradicting the router docstring (*"All data associated with the child profile will be deleted"*, `child_router.py:419-420`) and Flutter's `ChildProfileDeleteDialog` (*"Your child's login will stop working immediately"*, `child_profile_delete_dialog.dart:106-107`).
- **Student login after delete/unlink (`login_service.login_child`, `lines 785-880`):**
  - Authenticates strictly against Firestore `children` (`email`/`username` + bcrypt `password_hash`); does **not** check `is_active` or `parent_id is None`.
  - After **unlink** (`parent_id = None`), student login continues to work (intended), and the student can later be linked to another parent via Option B.
  - After **delete** (once router fixed), new logins fail (`children` doc gone), but existing tokens and Firebase Auth user survive unless explicitly revoked/deleted.

### C.5 Existing Flutter Implementation
- **Onboarding create (`ChildProfileCreatePage` + `ChildProfileCreateController`):**
  - Collects `name`, `age`, `grade`, `currentLevel`, `username`, `password` → `POST /api/onboarding/child` (`child_profile_remote_data_source.dart:44-54`).
  - On success holds `createdPassword` **in memory only** for a one-time credential reveal step, blanks form password (`child_profile_create_controller.dart:236-245`), then routes to `/parent/onboarding/exam-select?child_id=...` (`?next=onboarding_exam`) or `/parent/dashboard` (`child_profile_create_page.dart:73-76`).
  - Has `isOneChildConflict` UI card (`child_profile_create_page.dart:134+`) that **never triggers** because backend never returns the one-child `400`.
- **Dashboard modal (`AddChildModalDialog` in `parent_dashboard_page.dart:890-1402`):**
  - Option A → `ParentDashboardController.createStudentAccount` → `POST /api/parent/children/create` → auto-selects new child.
  - Option B → `requestStudentLinkOtp` / `verifyStudentLinkOtp` → always fails at OTP entry because no OTP is ever sent (`PAR04-GAP-02`).
  - Dark `#0B1026`/`#0F172A` styling (`PAR02-GAP-08`).
- **View / Edit / Delete (`ChildProfileViewPage`):**
  - Fetches single child via `GET /api/onboarding/child` (`child_profile_view_controller.dart:73`).
  - `Edit` opens `ChildProfileEditPage` via **imperative `Navigator.push(MaterialPageRoute(...))`** (`child_profile_view_page.dart:57-61, 244-248`) — bypasses GoRouter (no URL/deep-link on web refresh); submits `PUT` → hits **`500`** (`PAR04-GAP-04`).
  - `Delete Child Profile` opens `ChildProfileDeleteDialog` (requires typing child's name case-insensitively to enable destructive button — good UX) → submits `DELETE` → hits **`500`** (`PAR04-GAP-04`).
  - Back button uses `context.go(AppRoutes.parentDashboard)` (`lines 48, 283`), wiping the navigation stack instead of `pop`.
  - Empty state offers only `Create Child Profile` (`lines 83-88`) — no `Link Existing Student` action.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Create Student (Wizard) | Create child with username + password during onboarding | Fill form → `Create` → reveal credentials once | One canonical create contract; clear multi-child policy; rollback Auth user on failure | Partially implemented (P1) | `POST /api/onboarding/child` | Parent self | One-child limit advertised in UI/docs but unenforced (`PAR04-GAP-01`); orphaned Firebase user if Firestore write fails (`PAR04-GAP-05`) |
| Create Student (Dashboard Modal) | Create child with email + password + exam | `Add Child` → Option A → submit | Same canonical student model, Auth strategy & exam selection as wizard | Partially implemented (P1) | `POST /api/parent/children/create` | Parent self | Duplicate create path; no Firebase Auth user; hardcoded fake `exam_preferences` date (`PAR04-GAP-01/03`) |
| Link Existing Student via OTP | Request 6-digit OTP to student's email → verify → link | `Add Child` → Option B → email → OTP | Real OTP delivered to student; 60s cooldown, 10m TTL, 5-attempt lockout, prior codes superseded | **Broken (P1)** | `/link/request-otp`, `/link/verify-otp` | Parent self; student owns inbox | **OTP never delivered** (`PAR04-GAP-02`); old codes not superseded on resend |
| Unlink Student | Remove parent-child link while keeping student login & data | `Unlink` → confirm | `parent_id=None`; parent loses access immediately; student keeps login & history; can re-link later | Fully implemented (backend & dashboard) | `POST /api/parent/children/{child_id}/unlink` | Owning Parent | Already-issued parent read tokens are stateless JWTs, but ownership checks query Firestore live → `403` immediately (good) |
| View Child Profile | View selected child's details & credentials metadata | Tap `Child Profile` on dashboard | Shows the **active** child (or child picker when >1 child) | Partially implemented (P1) | `GET /api/onboarding/child` (single) vs `GET /api/parent/children` | Parent (linked child) | Always shows **first** child in multi-child families (`PAR04-GAP-01`); silent field defaults (`age=16`, `grade=11`) (`PAR04-GAP-06`) |
| Edit Child Profile | Update name, age, grade, level (and optionally reset username/password) | Tap `Edit` → save | Persists allowed fields; explicit policy on credential changes | **Broken (`500`)** | `PUT /api/onboarding/child/{child_id}` | Owning Parent | Missing `current_user` → `NameError` → `500`; `username`/`password` silently ignored (`PAR04-GAP-04`); imperative `MaterialPageRoute` (`PAR04-GAP-06`) |
| Delete Child Profile | Permanently remove child account & access | Tap `Delete` → type child name → confirm | Honest cascade/soft-delete semantics; Firebase Auth disabled/deleted; sessions revoked | **Broken (`500`) & unsafe cascade** | `DELETE /api/onboarding/child/{child_id}` | Owning Parent | `NameError` → `500`; deletes only `children` doc, leaving Auth user, sessions & PII (`PAR04-GAP-04`) |
| Multi-Child List | List all children linked to parent | Dashboard child switcher | All linked children returned; selection respected everywhere | Mostly implemented | `GET /api/parent/children` | Parent self | Selection not consumed by `ChildProfileViewPage` / Settings (`PAR04-GAP-01`) |
| Get Parent of Child | Student (or parent) resolves linked parent's basic info | Student profile → "Linked Parent" | Returns `{parent_id, name, email}` only to student or owning parent | Fully implemented | `GET /api/parent/of-child/{child_id}` | Student self / linked Parent | `404` when unlinked (`PAR-00`) |

---

## E. Screen-by-Screen Documentation

### E.1 Unified `AddOrLinkChildSheet` (Consolidating `ChildProfileCreatePage` & `AddChildModalDialog`)
1. **Screen name & purpose:** Single canonical entry for adding a child — used in onboarding (Step 2) and from the Parent Dashboard (`Add Child`).
2. **Entry point:**
   - Onboarding wizard (`/parent/onboarding/child?next=exam-select`).
   - Parent Dashboard → `Add Child` (`/parent/children/add`).
   - `ChildProfileViewPage` empty state (`Add or Link Child`).
3. **Navigation destinations:**
   - After Option A create → one-time **Credentials Reveal** sheet (username/email + password shown once, `Copy` button, never persisted) → if `next=exam-select`, `/parent/onboarding/exam-select?child_id={newId}`; otherwise `/parent/dashboard?child_id={newId}`.
   - After Option B link → `/parent/dashboard?child_id={linkedId}`.
4. **UI layout (Light Lavender Luxury):**
   - Segmented tabs: **`Create New Account`** | **`Link Existing Student`**.
   - **Tab 1 — Create New Account:**
     - `Student Full Name`, `Registered Email` (used for login & linking), `Class/Grade` (`9–12`, `Dropper`), `Target Exam` (`JEE Main + Advanced`, `JEE Main`, `NEET-UG`, `MHT-CET`), `Preparation Level` (`Beginner`/`Intermediate`/`Advanced`), `Password` (`8–50` chars, letter + number, visibility toggle), `Confirm Password`.
     - Optional `Username` (auto-suggested from email, editable, uniqueness-checked).
     - Info banner if parent already has children: state the product rule explicitly (multi-child allowed vs. limit).
   - **Tab 2 — Link Existing Student:**
     - Step 1: `Student's Registered Email` + `Send Verification Code` button (60s cooldown after send).
     - Step 2: *"Ask your child to open their email (or check with them directly) for the 6-digit code."* + 6-digit numeric OTP boxes + `Verify & Link` + `Resend Code` (cooldown).
5. **Buttons & actions:**
   - `Create Student Account` (disabled while submitting or invalid).
   - `Send Verification Code` / `Resend` (disabled during 60s cooldown).
   - `Verify & Link` (disabled until 6 digits entered).
6. **Forms & validation:**
   - Name `2..100` chars; valid email (`EmailStr`).
   - Password `8..50` chars with **≥1 letter and ≥1 number** (matches `StudentAccountCreateRequest.validate_password_strength`); confirmation must match.
   - Age `14..19` (if collected); grade `9..13` (`13` = Dropper).
   - OTP `^\d{6}$` numeric only.
7. **Loading state:** Inline button spinners; disable tab switching while a request is in flight.
8. **Empty state:** N/A (modal/sheet).
9. **Error state:**
   - `400` duplicate email/username → inline field error with *"Already have an account? Switch to Link Existing Student"* shortcut.
   - `400` already linked to another parent → clear error (*"This student is already linked to another parent account. Ask the student to unlink first."*).
   - `429` OTP cooldown → show remaining seconds.
   - `400` invalid/expired/locked OTP (5 attempts) → inline OTP error + `Request a new code`.
   - `500` email delivery failure → *"We couldn't send the verification email. Please try again."* (once `PAR04-GAP-02` fixed).
10. **Success state:**
    - Create → show generated credentials **once** with explicit *"Save these details — the password won't be shown again"* warning before proceeding.
    - Link → snackbar *"Student linked successfully"* + dashboard refreshes with new child selected.
11. **Responsive & accessibility:** Bottom sheet on phone, centered 520 dp dialog on tablet/web; semantic tab selection, OTP digit labels, live-region errors; Light Lavender tokens only.
12. **API calls triggered:**
    - Create: `POST /api/parent/children/create` (canonical — after backend aligns Auth & exam behavior with wizard).
    - Link: `POST /api/parent/children/link/request-otp`, `POST /api/parent/children/link/verify-otp`.
13. **Permissions:** Verified Parent JWT (`_enforce_parent_ownership`).

### E.2 `ChildProfileManagementPage` (Replacing single-child `ChildProfileViewPage` — `/parent/children/:childId`)
1. **Screen name & purpose:** View and manage **one explicitly addressed child** (`childId` from route, verified against linked children).
2. **Entry point:**
   - Dashboard header card → `/parent/children/{activeChildId}`.
   - Settings → `Manage Children` → list of all linked children → tap a child.
3. **Navigation destinations:**
   - Back → `/parent/dashboard` (`context.pop()` with fallback `go`).
   - `Edit Profile` → `/parent/children/{childId}/edit` (GoRouter route, not imperative `MaterialPageRoute`).
   - `Unlink Student` → confirmation dialog → `/parent/dashboard`.
   - `Delete Account` (destructive, separate from Unlink) → typed-name confirmation → `/parent/dashboard`.
4. **UI layout:**
   - **Header card:** Avatar, name, username/email (copyable), linked-parent status, `Active`/`Unlinked` badge.
   - **Academic details card:** Age, Class/Grade, Preparation Level, Target Exam + `Edit` button.
   - **Login & Security card:** Username/email, `Reset Student Password` (explicit action, never silently ignored).
   - **Danger zone:**
     - `Unlink from My Account` (neutral/amber): explains *"Removes your access. The student's login, tests, and progress are preserved."*
     - `Delete Student Account` (rose/destructive): explains **exactly** what happens to login, sessions, and academic data (per owner-approved cascade policy).
5. **Buttons & actions:**
   - `Edit Profile Details` → GoRouter edit screen (`name`, `age`, `grade`, `current_level`, `target_exam`; optional `new_password` with explicit confirmation).
   - `Unlink` → `GlassDialog` confirm → `POST /api/parent/children/{child_id}/unlink`.
   - `Delete` → `ChildProfileDeleteDialog` (type child name) → `DELETE /api/parent/children/{child_id}` (fixed backend).
6. **Forms & validation:** Edit form validates `name` `2..100`, `age` `14..19`, `grade` `9..13`, `current_level` enum; password `8..50` letter+number if provided.
7. **Loading state:** Skeleton card while fetching `/api/parent/children` (or `GET /api/parent/children/{child_id}`); spinner on save/unlink/delete.
8. **Empty state:** If `childId` not in linked children → *"This student is not linked to your account"* + `Back to Dashboard` (never silently show another child).
9. **Error state:**
   - `403` → permission error + Back.
   - `404` → profile not found + Back.
   - Save/unlink/delete failure → inline error banner inside dialog/screen (keep typed confirmation intact on failure).
10. **Success state:** Updated fields reflected immediately; unlink/delete refreshes `activeChildProvider` to next available child (or empty state).
11. **Responsive & accessibility:** Max-width 720 dp centered cards on tablet; semantic destructive buttons; screen-reader confirmation prompts.
12. **API calls triggered:**
    - Read: `GET /api/parent/children` (or `GET /api/parent/children/{child_id}`).
    - Update: `PATCH /api/parent/children/{child_id}` (fixed router + explicit field allowlist).
    - Unlink: `POST /api/parent/children/{child_id}/unlink`.
    - Delete: `DELETE /api/parent/children/{child_id}` (fixed router + cascade/session revocation).
13. **Permissions:** Verified Parent JWT + live `children/{child_id}.parent_id == caller_uid` check.

### E.3 Child Linking, Unlink & Delete Lifecycle

```mermaid
stateDiagram-v2
    [*] --> UnlinkedStudent: Student self-registered / previously unlinked
    [*] --> LinkedStudent: Parent creates via Option A
    UnlinkedStudent --> LinkedStudent: Option B: request-otp [FIX PAR04-GAP-02: actually send email]<br/>+ verify-otp (60s cooldown, 10m TTL, 5-attempt lock)
    LinkedStudent --> LinkedStudent: Edit profile (PATCH) [FIX PAR04-GAP-04: add current_user dep]
    LinkedStudent --> UnlinkedStudent: Unlink (parent_id = null)<br/>Student login & all history preserved
    LinkedStudent --> [*]: Delete Account [FIX PAR04-GAP-04]<br/>Revoke sessions + disable/delete Firebase Auth + cascade/soft-delete policy
    note right of LinkedStudent
      Exactly ONE parent_id per student.
      Every read/write verifies live children/{id}.parent_id == JWT parent_id.
      Multi-child UI always passes explicit childId — never "first child".
    end note
```

### E.4 Option A & Option B Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter AddOrLinkChildSheet)
    participant API as FastAPI
    participant CS as ChildService
    participant FA as Firebase Auth
    participant EM as Email Provider (SMTP)
    participant FS as Firestore

    alt Option A — Create New Student
        P->>API: POST /api/parent/children/create { name, email, password, grade, target_exam, current_level }
        API->>API: _enforce_parent_ownership(token)
        CS->>FS: Check duplicate email / username
        CS->>FA: Create Auth user (or canonical Firestore-only student identity — decide once!)
        CS->>FS: children/{child_id}.set({ parent_id, username, email, password_hash, target_exam })
        CS->>FS: exam_selections/{child_id}.set({ exam_type: mapped_exam }) [FIX PAR04-GAP-03: no fake date]
        Note over CS,FA: Compensating rollback: delete Auth user if Firestore write fails [FIX PAR04-GAP-05]
        API-->>P: 201 ChildProfileResponse -> one-time credential reveal -> Exam Select / Dashboard
    else Option B — Link Existing Student
        P->>API: POST /api/parent/children/link/request-otp { student_email }
        CS->>FS: Verify student exists & parent_id is null
        CS->>CS: Enforce 60s cooldown; supersede prior unused codes
        CS->>FS: verification_codes.add({ code_hash: SHA256(otp), type: "student_link", parent_id, attempts: 0, expires_at: +10m })
        CS->>EM: Send 6-digit OTP to student_email [FIX PAR04-GAP-02 — currently MISSING!]
        API-->>P: 200 { message, expires_in_minutes: 10, delivery_status: "sent" }
        P->>API: POST /api/parent/children/link/verify-otp { student_email, otp }
        CS->>FS: Check hash, attempts (<5), expiry, single-parent cardinality
        CS->>FS: children/{id}.update({ parent_id: uid }); code.used = true
        API-->>P: 200 { child_id, name, message } -> Dashboard
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/onboarding/child` | **Parent JWT** (token UID authoritative; mismatched `?parent_id=` → `403`) | Query: `parent_id*`; body `ChildProfileRequest { name* (2..100), age* (14..19), grade* (9..12), current_level*: beginner\|intermediate\|advanced, username* (3..30), password* (8..50) }` | `201` → `ChildProfileResponse { child_id, parent_id, name, age, grade, current_level, username, created_at, updated_at }` | `400` (username taken — **not** one-child limit), `401`, `403`, `422`, `500` | `ChildProfileCreatePage` | Inline error; orphaned Firebase user possible on `500` (`PAR04-GAP-05`) |
| `GET` | `/api/onboarding/child` | **Parent JWT** | Query: `parent_id*` | `200` → single `ChildProfileResponse` (first match) | `401`, `403`, `404` (no child) | `ChildProfileViewPage` | `404` → empty state; **hides 2nd+ children (`PAR04-GAP-01`)** |
| `PUT` | `/api/onboarding/child/{child_id}` | **Broken — missing `current_user` dep** | Query: `parent_id*`; body `ChildProfileUpdate { name?, age?, grade?, current_level?, username?, password? }` (`username`/`password` ignored by service) | **Always `500` (`NameError`)** | `400` (no fields), `401`, `403`, `404`, `422`, **`500`** | `ChildProfileEditPage` | Show error; fix router + explicit field policy (`PAR04-GAP-04`) |
| `DELETE` | `/api/onboarding/child/{child_id}` | **Broken — missing `current_user` dep** | Query: `parent_id*` | **Always `500` (`NameError`)** (service deletes only `children` doc) | `401`, `403`, `404`, **`500`** | `ChildProfileDeleteDialog` | Show error; fix router + cascade/session revocation (`PAR04-GAP-04`) |
| `GET` | `/api/parent/children` | **Parent JWT** (self) | Query: `parent_id?` (must match token if sent) | `200` → `List[ChildProfileResponse]` (all linked children) | `401`, `403`, `500` | Child switcher / Manage Children | Retryable error |
| `POST` | `/api/parent/children/create` | **Parent JWT** (self) | Query: `parent_id?`; body `StudentAccountCreateRequest { name*, grade* (9..13), target_exam="JEE", email*, password* (8..50, letter+number), age? (14..25, default 16), current_level? }` | `201` → `ChildProfileResponse` (incl. `email`, `target_exam`) | `400` (duplicate email), `401`, `403`, `422` (weak password/email), `500` | `AddChildModalDialog` Option A | Inline error; **fake `exam_preferences` date written (`PAR04-GAP-03`)** |
| `POST` | `/api/parent/children/link/request-otp` | **Parent JWT** (self) | `{ student_email* }` | `200` → `{ message, student_email, expires_in_minutes: 10, delivery_status: "pending_provider" }` (**OTP never sent!**) | `400` (already linked / already yours), `404` (student not found), `429` (60s cooldown), `422` | Option B Step 1 | **Dead end until delivery implemented (`PAR04-GAP-02`)** |
| `POST` | `/api/parent/children/link/verify-otp` | **Parent JWT** (self) | `{ student_email*, otp* (exactly 6 chars) }` | `200` → `{ message, child_id, name, email }` | `400` (no active OTP / invalid / expired / locked after 5 attempts / already linked), `404`, `422` | Option B Step 2 | Inline error; after 5 wrong tries require new OTP |
| `POST` | `/api/parent/children/{child_id}/unlink` | **Parent JWT** (owner) | Path: `child_id` | `200` → `{ message, child_id, student_name }` (`parent_id` set to `null`) | `401`, `403`, `404`, `500` | `Unlink` confirmation | Snackbar error; keep link on failure |
| `GET` | `/api/parent/of-child/{child_id}` | Student self / linked Parent | Path: `child_id` | `200` → `{ parent_id, name, email }` | `401`, `403`, `404` (unlinked / no parent doc) | Student profile | Show "Not linked to a parent" |

### Actual JSON Examples

**`POST /api/parent/children/create` → `201 Created` (`child_service.py:692-704`):**
```json
{
  "child_id": "child_4f8a2c1d9e3b",
  "parent_id": "parent_9f8e7d6c5b4a",
  "name": "Aarav Sharma",
  "age": 16,
  "grade": 11,
  "current_level": "intermediate",
  "username": "aarav",
  "email": "aarav@example.com",
  "target_exam": "JEE",
  "created_at": "2026-12-15T12:30:00Z",
  "updated_at": "2026-12-15T12:30:00Z"
}
```

**`POST /api/parent/children/link/request-otp` → `200 OK` (current response — `child_service.py:813-818`):**
```json
{
  "message": "Verification OTP sent to aarav@example.com",
  "student_email": "aarav@example.com",
  "expires_in_minutes": 10,
  "delivery_status": "pending_provider"
}
```
*(Despite `"Verification OTP sent…"`, no email/SMS is dispatched — `PAR04-GAP-02`.)*

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client access; all operations go through FastAPI Admin SDK.
- **Collections:**

| Collection | Document ID | Fields written/read | Ownership & relationships | Known issues |
|---|---|---|---|---|
| `children` | `child_<hex12>` (wizard & modal) or Firebase UID in legacy docs | `child_id`, `parent_id` (nullable after unlink), `firebase_uid?` (wizard only), `name`, `age`, `grade`, `current_level`, `username`, `email`, `password_hash` (bcrypt), `target_exam?` (modal only), `created_at`, `updated_at`, `last_login?` | `parent_id` → `parents/{uid}`; **at most 1 parent per child** | Two divergent schemas (wizard has `firebase_uid`, no `target_exam`; modal has `target_exam`, no `firebase_uid`) (`PAR04-GAP-01`); silent defaults `age=16`/`grade=11`/`target_exam="JEE"` in `get_children_for_parent` (`PAR04-GAP-06`) |
| `verification_codes` | Auto-ID | `email`, `code_hash` (SHA-256), `parent_id`, `student_id`, `type: "student_link"`, `attempts` (0→5 lock), `locked_at?`, `created_at`, `expires_at` (+10m), `used` | Server-only | OTP never delivered (`PAR04-GAP-02`); prior unused codes not superseded on resend |
| `exam_preferences` | `{parent_id}_{child_id}` | `parent_id`, `child_id`, `exam_type` (raw `"JEE"`/`"CET"`), `exam_date: "2027-01-24T00:00:00Z"` (**hardcoded**), `created_at` | Written by `create_student_account` | **Wrong collection + fake hardcoded date** (`PAR04-GAP-03`); real readers use `exam_selections/{child_id}` |
| `exam_selections` | `{child_id}` | `exam_type` / `exam_types[]`, `exam_date`, `subject_preferences` | Written by `OnboardingExamSelectPage` (`POST /api/onboarding/exam/select`) | **Not written** by either create endpoint |
| `sessions` | `{session_id}` | `child_id`/`student_id`, `token_hash`, `refresh_token_hash`, `revoked`, `refresh_expires_at` | Created on student login | **Not revoked** when child is unlinked (intended) **or deleted** (security gap, `PAR04-GAP-04`) |
| Child academic data (`analytics_reports`, `schedules`, `hermes_*`, `micro_states/{child_id}`, `smart_notebooks`, `error_notebook`, `subscriptions/{child_id}`) | Various | Child's academic & personal records | Owned by `child_id` | **Left orphaned on hard delete** (`PAR04-GAP-04`) |
- **Indexes:** `children.where("parent_id", "==", uid)`, `.where("email", "==", e)`, `.where("username", "==", u)` are single-field queries; `verification_codes` filters by `(email, type, used[, parent_id])` (single-field indexes, small result sets).
- **Local device state (Flutter):** `ChildProfileCreateController` holds `createdPassword` **in memory only** for the one-time reveal step and blanks the form password (`child_profile_create_controller.dart:236-245`) — good practice; preserve this and clear it on dispose.

---

## H. Flutter Implementation Specification (No Code)

- **Consolidate creation into one flow (`PAR04-GAP-01`, `PAR04-GAP-03`):**
  - Make `ChildProfileCreatePage` (onboarding) and the Dashboard `Add Child` button use **one** `AddOrLinkChildSheet` / route (`/parent/children/add?next=...`) backed by a **single canonical endpoint** (`POST /api/parent/children/create`, extended with optional `username` & explicit multi-child policy).
  - Remove dead `isOneChildConflict` branching (or enforce the limit on the backend if the owner reinstates a one-child rule — multi-child support in `GET /api/parent/children` and the dashboard switcher strongly indicates multi-child is intended).
  - **Backend alignment:** Choose one identity strategy (either create Firebase Auth users for all students or use Firestore-bcrypt student auth consistently — document why `login_child` doesn't need Firebase Auth) with compensating rollback on Firestore failure (`PAR04-GAP-05`). Replace the `exam_preferences` write with `exam_selections/{child_id}` using canonical `ExamType` (`JEE_MAIN`, `NEET`, `MHT_CET`) and **no hardcoded `exam_date`** (collect exam date in the wizard or leave unset).
- **Fix OTP linking (`PAR04-GAP-02`):**
  - Backend `request_student_link_otp` must call `delivery_service.build_email_provider().send(...)` (and in non-production optionally return `dev_otp` like `verification_service`), mark prior unused codes `superseded`, and return honest `delivery_status`.
  - Flutter `AddOrLinkChildSheet` Option B enforces 60s resend cooldown, numeric 6-digit OTP, and surfaces `429`/`400` lockout states.
- **Fix Edit & Delete (`PAR04-GAP-04`):**
  - **Backend router:** Add `current_user: Any = Depends(get_current_user)` + `_enforce_parent_ownership` / `role == "parent"` check to `PUT` and `DELETE` (or introduce `/api/parent/children/{child_id}` `PATCH`/`DELETE`).
  - **Update policy:** Explicitly allow `name`, `age`, `grade`, `current_level`, `target_exam`; if `username`/`password` are accepted in the schema, implement uniqueness checks + bcrypt re-hash + Firebase Auth update + session revocation — otherwise remove them from `ChildProfileUpdate` so callers aren't silently ignored.
  - **Delete policy (owner decision required):** Implement either:
    - **Soft-delete / disable** (`is_active=false`, revoke all `sessions`, disable Firebase Auth user, retain academic records for audit), **or**
    - **Full cascade delete** (revoke sessions, delete Firebase Auth user, delete `children` doc + owned subcollections/docs in batches).
    - Update `ChildProfileDeleteDialog` copy to match the exact behavior.
- **Make profile management child-explicit & GoRouter-native (`PAR04-GAP-01`, `PAR04-GAP-06`):**
  - Register `/parent/children/:childId` and `/parent/children/:childId/edit` in `routes.dart` / `app_router.dart` (replacing imperative `MaterialPageRoute` in `child_profile_view_page.dart:57-61, 244-248`).
  - Load the requested `childId` from `/api/parent/children` (shared `activeChildProvider`), verify ownership, and show a child picker when `children.length > 1`.
  - Replace `context.go('/parent/dashboard')` back buttons with `context.pop()` (fallback `go`).
  - Add `Link Existing Student` option to the empty state (`child_profile_view_page.dart:83-88`).
  - Re-theme all child profile/modal screens to Light Lavender Luxury (`#F8F5FF`, frosted white glass, `#30204F` text — remove `#0B1026`/`#0F172A`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P0/P1):** Deliver `student_link` OTP via `delivery_service` (with non-prod dev echo), supersede prior unused codes on resend, and return honest `delivery_status` | Option B linking works end-to-end (`PAR04-GAP-02`) | `PAR-01` (SMTP/SMS config) |
| 2 | **Backend (P1):** Fix `PUT`/`DELETE` missing `current_user` dependency + role check; define explicit update allowlist (handle or remove `username`/`password`); implement owner-approved delete cascade/soft-delete + session revocation + Firebase Auth cleanup | Edit & delete return `200` with honest, complete semantics (`PAR04-GAP-04`) | Owner delete-policy decision |
| 3 | **Backend (P1):** Unify create endpoint/schema; enforce chosen multi-child policy; replace fake `exam_preferences` write with canonical `exam_selections/{child_id}` (no hardcoded date); add compensating Firebase Auth rollback | One consistent student-creation contract (`PAR04-GAP-01/03/05`) | Step 2 |
| 4 | **Flutter:** Build unified `AddOrLinkChildSheet` (Create + OTP Link tabs, credential one-time reveal, cooldowns, numeric OTP, validation) and use it in both onboarding and Dashboard `Add Child` | Single create/link UX with zero dark styling (`PAR04-GAP-01/02/06`) | Steps 1–3 |
| 5 | **Flutter:** Register `/parent/children/:childId` & `/edit` GoRouter routes; make profile view/edit operate on the active/explicit child; add `Manage Children` list & `Link Existing` empty-state action; replace `context.go` back with `pop` | Multi-child-safe, deep-linkable profile management (`PAR04-GAP-01/06`) | Step 4, `PAR-02` |
| 6 | **Theme & a11y:** Apply Light Lavender Luxury tokens to child create/view/edit/delete screens & dialogs; semantic confirmation prompts | Consistent visual quality | Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated Firebase Auth + test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Option B: Parent requests link OTP for existing unlinked student | **Delivery (P1)** | Email provider receives 6-digit OTP for student's email; response never exposes plaintext OTP in production (`PAR04-GAP-02`) |
| Option B: Enter correct OTP within 10 min → verify | **Link E2E** | `children/{id}.parent_id == parent_uid`; child appears in `GET /api/parent/children` and Dashboard switcher |
| Option B: Request 2nd OTP after 60s → use 1st OTP | **Supersession** | 1st OTP rejected as superseded; only latest OTP works |
| Option B: 5 wrong OTP attempts → 6th attempt with correct OTP | **Brute force** | Code locked after 5 failures (`used=true`); correct OTP rejected until a new code is requested |
| Option B: Request OTP for student already linked to another parent / already linked to self | **Cardinality** | `400` with clear message; no OTP created |
| Option B: Request OTP 30s after previous request | **Rate limit** | `429 Too Many Requests` with wait message |
| Create student (canonical flow) with `NEET` → check Hermes `exam_scope` & dashboard countdown | **Exam consistency (P1)** | `exam_selections/{child_id}` has `NEET`; Hermes `exam_scope == ["NEET"]`; **no** `2027-01-24` hardcoded date anywhere (`PAR04-GAP-03`) |
| Create student when Firestore write fails after Firebase Auth user creation | **Rollback (P2)** | Compensating Auth delete runs; retrying same email does not fail with false "already exists" (`PAR04-GAP-05`) |
| Edit child name/grade/level → save → reopen & restart backend | **Edit persistence (P1)** | `PUT`/`PATCH` returns `200` (no `NameError` `500`); changes persist (`PAR04-GAP-04`) |
| Edit child `username` or `password` | **Credential policy** | Either updated & re-hashed (with old sessions revoked) or fields rejected `422` — never silently ignored |
| Delete child profile (typed-name confirmation) | **Delete cascade (P1)** | `200`; student's new login fails; **existing access/refresh tokens revoked (`401`)**; Firebase Auth user disabled/deleted; academic data handled per approved policy (`PAR04-GAP-04`) |
| Unlink child → student logs in → another parent links student via OTP | **Unlink preservation** | `parent_id` becomes `null`; old parent immediately gets `403` on child's data; student login & history intact; new parent can link |
| Multi-child parent selects Child B on Dashboard → opens Child Profile → Edit/Delete | **Multi-child targeting (P1)** | Operates on **Child B** (not first child); Child A untouched (`PAR04-GAP-01`) |
| Parent A attempts `PUT`/`DELETE`/`unlink` on Parent B's child | **RBAC** | `403 Forbidden`; no changes |
| Web browser refresh on `/parent/children/{childId}/edit` | **GoRouter deep link** | Loads edit screen for that child (no imperative-route loss) (`PAR04-GAP-06`) |
| Phone `360×800` & tablet `1024×768`; Light Lavender theme | **UI / A11y** | No `#0B1026`/`#0F172A`/`Colors.white*` dark leftovers; OTP boxes & dialogs accessible |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR04-GAP-01 (P1 — Divergent create paths, unenforced one-child rule & single-child profile view):**
   - **Evidence:** `POST /api/onboarding/child` (`child_service.py:91-228`) creates Firebase Auth users and claims a one-child limit in docs (`child_router.py:49-51`) and Flutter (`child_profile_create_controller.dart:249-250`, `child_profile_create_page.dart:134`), but never calls `has_child()`. `POST /api/parent/children/create` (`lines 624-712`) skips Firebase Auth and has no limit. `ChildProfileViewController` (`child_profile_view_controller.dart:73`) uses `GET /api/onboarding/child`, which returns only the first child.
   - **Impact:** Inconsistent student schemas/credentials, invisible 2nd+ children on the profile page, and dead conflict UI.
2. **PAR04-GAP-02 (P1 — Option B linking OTP is never delivered):**
   - **Evidence:** `request_student_link_otp` (`child_service.py:791-818`) hashes and stores the OTP, returns `"Verification OTP sent…"` with `delivery_status: "pending_provider"`, and **never calls `delivery_service`** or echoes in dev. Resend also doesn't supersede prior unused codes.
   - **Impact:** Linking an existing student is impossible to complete in any environment.
3. **PAR04-GAP-03 (P1 — Hardcoded fake exam date written to unread `exam_preferences` collection):**
   - **Evidence:** `create_student_account` (`child_service.py:678-689`) writes `exam_preferences/{parent_id}_{child_id}` with `"exam_date": "2027-01-24T00:00:00Z"` and raw `target_exam`. Actual readers (`micro_topic_service.py:183`, `hermes_insights_service.py:111`) read `exam_selections/{child_id}`.
   - **Impact:** Fabricated date in database; real exam scope/date unset (Hermes defaults to `JEE_MAIN`).
4. **PAR04-GAP-04 (P1 — Edit & Delete crash with `500`; ignored credential fields; orphaned Auth/sessions/PII on delete):**
   - **Evidence:** `update_child_profile` (`child_router.py:321-325, 370`) and `delete_child_profile` (`lines 447-450, 479`) omit `current_user` from their signatures yet reference it → `NameError` → `500`. `ChildService.update_child_profile` (`lines 433-446`) ignores `username`/`password` declared in `ChildProfileUpdate`. `ChildService.delete_child_profile` (`lines 547-554`) deletes only `children/{child_id}`, leaving Firebase Auth users, active `sessions`, and all academic Firestore records behind — contradicting `ChildProfileDeleteDialog` (`child_profile_delete_dialog.dart:106-107`) and router docs (`child_router.py:419-420`).
   - **Impact:** Edit/Delete always fail; even when fixed naively, deletion leaves active credentials and orphaned student PII.
5. **PAR04-GAP-05 (P2 — Orphaned Firebase Auth users on partial failure & loose email-prefix matching):**
   - **Evidence:** `create_child_profile` (`child_service.py:156-196`) creates the Firebase Auth user before `children_ref.set()` without rollback on Firestore failure. `login_child` (`login_service.py:818-820`) and `request_student_link_otp` (`child_service.py:729-731`) fall back to matching `username == email.split("@")[0]`.
   - **Impact:** Failed creates block retries with "already exists"; email-prefix fallback can match an unintended student sharing a username prefix.
6. **PAR04-GAP-06 (P2 — Single-child defaults, imperative edit navigation & `context.go` back buttons):**
   - **Evidence:** `get_children_for_parent` (`child_service.py:604-609`) defaults missing `age=16`, `grade=11`, `target_exam="JEE"`; `child_profile_view_page.dart:57-61, 244-248` uses imperative `MaterialPageRoute` for edit; `lines 48, 283` use `context.go('/parent/dashboard')`; empty state (`lines 83-88`) offers only Create (no Link).
   - **Impact:** Masked missing data, broken web refresh on edit, and wiped back stack.

### Recommendations (Not Confirmed Bugs)
- **Prefer Unlink over Delete for parents:** Because a student's tests, analytics, and study history have long-term value (and may be linked to a school/coaching record), make **Unlink** the primary parent action and restrict permanent **Delete** to unlinked/fresh accounts or SuperAdmin workflows — subject to owner approval.
- Keep the typed-name confirmation in `ChildProfileDeleteDialog` and 5-attempt OTP lockout in `verify_student_link_otp` — both are solid patterns worth preserving.
- Always pass `childId` explicitly in parent routes (`/parent/children/:childId`) rather than relying on "first child" lookups.
