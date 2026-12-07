# Phase 06 — Child Profile & Account Management: Summary Report

## 1. Executive Summary

Phase 06 delivers the complete child profile management and student account creation lifecycle for the eKlavya Flutter application. The implementation strictly adheres to the backend contracts and security specifications outlined in `text.md` and `instructions.md`, integrating with the Phase 03 glassmorphism design system, the Phase 04 dual-session/network stack, and real parent-scoped endpoints (E1–E5).

Key outcomes include:
- **Real-Data Only:** No fixed child IDs, fake credentials, or placeholder fallback profiles exist in the codebase.
- **Credentials Security (Gap #1):** The child password is held strictly in controller memory for the one-time reveal step, never persisted to disk or cache, never logged, and permanently cleared upon navigation or confirmation.
- **Honest Gap Handling (Gap #2):** Student credential resetting is explicitly disabled in the UI with a transparent notice explaining the backend limitation; no unsupported reset endpoints are fabricated.
- **Dual Session & Ownership (Gap #7):** All requests transmit the parent Bearer access token and use session-derived `parent_id` and response-derived `child_id`.
- **Quality Assurance:** Clean static analysis (`flutter analyze` with 0 issues) and full test suite passing (165 automated tests).

---

## 2. Architecture & File Structure

The child feature follows clean architectural layer separation under `lib/features/child/`:

```
Android_App/lib/features/child/
├── data/
│   ├── datasources/
│   │   └── child_profile_remote_data_source.dart   # Real Dio HTTP calls for E1–E5
│   ├── dto/
│   │   ├── child_profile_dtos.dart                 # JsonSerializable DTOs (E1–E5)
│   │   └── child_profile_dtos.g.dart               # Generated code (build_runner)
│   └── repositories/
│       └── child_profile_repository_impl.dart      # Maps Dio calls to ApiResult<T>
├── domain/
│   ├── child_profile_validators.dart               # Contractual validation rules (§9)
│   ├── child_repository.dart                       # Future phases contract
│   └── repositories/
│       └── child_profile_repository.dart           # Domain repository interface
└── presentation/
    ├── controllers/
    │   ├── child_profile_create_controller.dart    # Form validation & memory-only reveal
    │   ├── child_profile_edit_controller.dart      # Mutable fields PUT handling
    │   └── child_profile_view_controller.dart      # GET E2 & 404 empty state resolution
    ├── pages/
    │   ├── child_profile_create_page.dart          # Create form + CredentialsRevealStep
    │   ├── child_profile_edit_page.dart            # Editable fields (name/age/grade/level)
    │   └── child_profile_view_page.dart            # Profile details + read-only credentials
    ├── providers/
    │   └── child_profile_providers.dart            # Riverpod DI providers
    └── widgets/
        └── child_profile_delete_dialog.dart        # GlassDialog with typed confirmation
```

---

## 3. Detailed Step Breakdown

### Step 1: DTOs & Remote Data Source
- **File:** [child_profile_dtos.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/dto/child_profile_dtos.dart)
- Implemented models:
  - `ChildProfileRequest`: Required fields `name`, `age`, `grade`, `current_level`, `username`, `password` matching wire contract.
  - `ChildProfileResponse`: Read-only fields `child_id`, `parent_id`, `name`, `age`, `grade`, `current_level`, `username`, `created_at`, `updated_at`. **Excludes password**.
  - `ChildProfileUpdate`: Nullable fields with `@JsonSerializable(includeIfNull: false)` ensuring only modified fields are sent.
  - `ChildProfileDeleteResponse`: Parses `message` string.
  - `OnboardingStatusResponse`: Re-exported from onboarding DTOs.
- **File:** [child_profile_remote_data_source.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/datasources/child_profile_remote_data_source.dart)
  - Implements E1–E5 via configured `Dio` client with `parent_id` query parameters and `child_id` path parameters.

### Step 2: Domain Repository & Providers
- **Files:** [child_profile_repository.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/domain/repositories/child_profile_repository.dart), [child_profile_repository_impl.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/data/repositories/child_profile_repository_impl.dart)
- Returns typed `ApiResult<T>` (`ApiSuccess` / `ApiFailure`).
- Dio exceptions mapped through `ApiErrorMapper` preserving HTTP status codes (201, 200, 400, 403, 404, 422).
- **File:** [child_profile_providers.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/providers/child_profile_providers.dart) exposes Riverpod providers.

### Step 3 & 4: Create Profile Form & Credentials Reveal
- **Files:** [child_profile_create_controller.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/controllers/child_profile_create_controller.dart), [child_profile_create_page.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_profile_create_page.dart)
- **Form Validation (§9):**
  - Name: 2–100 characters, trimmed, non-blank.
  - Age: Integer 14–19.
  - Grade: Integer 9–12 (Class 9, 10, 11, 12 selectable chips).
  - Level: Single-select cards (`beginner`, `intermediate`, `advanced`).
  - Username: 3–30 characters, regex `^[a-zA-Z0-9_@.]+$`.
  - Password: 8–50 characters, at least one letter (`[a-zA-Z]`) and one digit (`[0-9]`). Obscured with visibility toggle.
- **Error Handling:**
  - 400 One-Child Rule: Surfaces as a navigational card ("Child Profile Already Exists — View Existing Profile").
  - 400 Username Taken: Mapped inline to `usernameError`.
- **One-time Credentials Reveal Step:**
  - Activated only upon 201 creation success.
  - Displays returned username and form-entered password.
  - Copy buttons with floating snackbars indicating sensitive data.
  - Share credentials button with formatted message.
  - Warning banner: *"This is the only time the password is shown. Save it now."*
  - Primary button *"I've saved these"* pops back to dashboard and clears credentials from memory.
  - Handled via `PopScope`: back navigation also triggers immediate memory clearance.

### Step 5: View & Edit Profile
- **Files:** [child_profile_view_page.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_profile_view_page.dart), [child_profile_edit_page.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/pages/child_profile_edit_page.dart)
- **View Screen:**
  - Fetches profile via E2 using parent session `parent_id`.
  - 404 handled gracefully as empty state with "Create Child Profile" CTA.
  - Shows student name, status pill for level, class, age, child ID, formatted timestamps.
  - Credentials section: view-only username; disabled password reset button with Gap #2 caption.
- **Edit Screen:**
  - Allows editing only mutable fields: `name`, `age`, `grade`, `currentLevel`.
  - Read-only username field.
  - Sends PUT E3 with non-null changed fields only.
  - On success, updates view state and triggers dashboard/onboarding refetch.

### Step 6: Delete Profile Dialog
- **File:** [child_profile_delete_dialog.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/child/presentation/widgets/child_profile_delete_dialog.dart)
- Uses `GlassDialog` with destructive styling.
- Requires typed confirmation matching the child's exact name before the delete button is enabled.
- Displays contractual consequence text: *"Deleting this profile is permanent. Your child's login will stop working immediately. You can create a new child profile afterwards."*
- Calls DELETE E4. On 200, dismisses dialog, refreshes parent dashboard, and returns to dashboard. Parent session is preserved.

### Step 7: Routes & Dashboard Wiring
- **Files:** [routes.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/routes.dart), [app_router.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/router/app_router.dart), [parent_dashboard_page.dart](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/Android_App/lib/features/parent/presentation/pages/parent_dashboard_page.dart)
- Routes registered in GoRouter parent branch:
  - `AppRoutes.parentChildProfileCreate` (`/parent/child-profile/create`)
  - `AppRoutes.parentChildProfile` (`/parent/child-profile`)
- Parent dashboard wired:
  - "Set up Child's Profile" CTA routes to `/parent/child-profile/create`.
  - When profile exists, child card header provides view navigation to `/parent/child-profile`.

---

## 4. Endpoint Inventory & Mapping

| Endpoint | Method | Path | Request DTO | Response DTO | Error Handling |
|---|---|---|---|---|---|
| **E1** | POST | `/api/onboarding/child?parent_id=` | `ChildProfileRequest` | `ChildProfileResponse` (201) | 400 One-child card; 400 Username inline; 422 Validation |
| **E2** | GET | `/api/onboarding/child?parent_id=` | Query only | `ChildProfileResponse` (200) | 404 Empty State ("No Child Profile Linked"); 401 Re-auth |
| **E3** | PUT | `/api/onboarding/child/{id}?parent_id=` | `ChildProfileUpdate` | `ChildProfileResponse` (200) | 400 "No fields" no-op; 403 Forbidden; 404 Not Found |
| **E4** | DELETE | `/api/onboarding/child/{id}?parent_id=` | Path/Query | `ChildProfileDeleteResponse` (200) | 403 Forbidden; 404 Not Found |
| **E5** | GET | `/api/onboarding/status?parent_id=` | Query only | `OnboardingStatusResponse` (200) | Refreshed after E1, E3, E4 |

---

## 5. Security & Gap Compliance Log

| Gap | Backend Constraint | Client Implementation & Containment |
|---|---|---|
| **#1** | Plaintext child password stored in backend (`child_service.py:172`) | Held strictly in memory in `ChildProfileCreateController`. Never written to disk, secure storage, or session. Excluded from HTTP logging and analytics. Immediately erased upon exiting reveal screen. |
| **#2** | Password reset dropped silently by backend (`child_service.py:416-428`) | Credential reset row in `ChildProfileViewPage` is strictly disabled with honest copy: *"Coming soon — requires a backend change (gap #2)"*. Client PUT never sends `password` or `username`. Proposed reset endpoint is never called. |
| **#7** | Backend testing bypass ignores Bearer header in dev | Client always sends `Authorization: Bearer <parent token>` from `SessionManager`. All `parent_id` values derived from active parent session; `child_id` derived from server response. |

---

## 6. Verification & Quality Gates

### Static Analysis
```bash
flutter analyze
```
**Result:** `No issues found!` (0 errors, 0 warnings, 0 lints).

### Automated Test Suite
```bash
flutter test
```
**Result:** **165 tests passed** across all suites with 100% pass rate.
- `child_profile_dtos_test.dart` (8 tests): JSON serialization, field coercion, missing password verification, unknown field resilience.
- `child_profile_validators_test.dart` (6 tests): Exact validation bounds for name, age (14–19), grade (9–12), level, username regex, password requirements.
- `child_profile_repository_test.dart` (7 tests): Real CRUD results, 400 one-child, 400 username taken, 404 not found, 403 permissions.
- `child_profile_pages_test.dart` (5 tests): Create form submission, one-time reveal step, view mode, edit mode, typed confirmation delete dialog.
- Core & parent test suites (139 tests): Full regression suite passing.

All items in [expected-output.md](file:///c:/Users/admin/Documents/eKlAVYA-Project-main/flutter-docs/phase-06-child-profile-account-management/expected-output.md) are signed off (`[x]`).
