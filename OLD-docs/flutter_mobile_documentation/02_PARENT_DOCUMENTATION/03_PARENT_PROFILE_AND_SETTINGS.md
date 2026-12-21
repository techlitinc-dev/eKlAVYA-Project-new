# Parent Module — Profile & Settings (Parent Profile, Language, Notification Toggles & Session Actions)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Profile & Settings (`ParentSettingsPage`) |
| **Persona** | Parent (`role: "parent"`, JWT `parent_id`) |
| **Module ID** | `PAR-03` |
| **Priority** | **P1** (fragmented, unsynchronized preference stores with **no way to change language or teaching involvement after onboarding** `PAR03-GAP-02`; **no parent profile update API/UI** `PAR03-GAP-01`; **rapid-toggle race condition** `PAR03-GAP-04`; **pervasive dark `Colors.white*` styling** `PAR03-GAP-05`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md` — session, `GET /api/auth/me`, logout), `PAR-00` (multi-child context), `PAR-04` (child profile link), `PAR-08` (language drives briefings), `PAR-13` (notification dispatch & email report schedules), `PAR-16` (support), `STU-16` (Hermes language resolution reads parent's `preferences/settings.language`) |
| **Current implementation status** | **Backend:** `GET /api/auth/me`, `GET/PUT /api/parent/notifications/settings` (9 toggles, rejects `push=true` `422`), `GET/PUT /api/onboarding/preferences` (language, email/SMS/push, teaching involvement), and `/api/v1/parent/communication-preferences` (quiet hours — incompatible prod auth `GAP-01`) exist, but **no profile-update endpoint exists** (`PAR03-GAP-01`), **`email_notifications` & `push_notifications` are split across two unsynchronized stores** (`PAR03-GAP-02`), and **9 toggles are never dispatched** (`STU19-GAP-03`) · **Web:** Notification toggles, quiet hours & email report schedule live inside `ParentPortal.tsx` `child_profile` tab · **Flutter:** `ParentSettingsPage` shows read-only profile card, 9 toggles with optimistic rollback, quick links & logout, but **cannot edit profile, language, or teaching involvement** (`PAR03-GAP-01/02`), **has a rapid-toggle race & stale non-autoDispose state** (`PAR03-GAP-03/04`), and **uses dark `Colors.white*` styles throughout** (`PAR03-GAP-05`) |
| **Source files analysed** | `Backend/routers/{login_router,parent_dashboard_router,preferences_router,parent_router}.py`, `Backend/services/{parent_dashboard_service,preferences_service}.py`, `Backend/models/{parent_models,preferences_models}.py`, `Frontend_Website/src/pages/ParentPortal.tsx` (`child_profile` / notification settings section), `Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart`, `Android_App/lib/features/parent/{data/datasources/parent_remote_data_source.dart,data/repositories/parent_repository_impl.dart,data/dto/parent_dtos.dart}`, `Android_App/lib/features/auth/{data/dto/auth_dtos.dart,data/repositories/session_repository_impl.dart}`, `Android_App/lib/router/app_router.dart` |

---

## B. Module Purpose

- **Why it exists:** Lets a parent view their account identity (name, verified email/phone, role), configure **language**, **teaching involvement**, and **notification/report preferences**, jump to child reports or Child Mode, and securely log out of the parent session without affecting any signed-in student session.
- **Who uses it:** Authenticated parents (Free and Premium).
- **Expected outcome:** A single, consistent settings model where every visible preference is persisted, honored by backend delivery, editable after onboarding, race-free on rapid taps, and rendered in the Light Lavender Luxury theme.

---

## C. Existing Application Analysis

### C.1 Backend Profile & Preference Stores (Three Parallel Stores — Verified)

| Store | Firestore path | Endpoints | Fields | Consumed by | Known issues |
|---|---|---|---|---|---|
| **A. Notification Settings** | `notification_settings/{parent_id}` | `GET /api/parent/notifications/settings?parent_id=` · `PUT /api/parent/notifications/settings` (`parent_dashboard_router.py:261-323`, `parent_dashboard_service.py:386-450`) | `parent_id`, `missed_days_alert` (T), `daily_summary` (F), `test_completion` (T), `schedule_milestones` (T), `weekly_report` (T), `low_performance_alert` (T), `achievement_notifications` (T), `email_notifications` (T), `push_notifications` (F) | `ParentSettingsPage` | **`push_notifications=true` → `422`** (GAP-051, `parent_dashboard_router.py:302-309`); **no worker/dispatcher ever reads these flags** (`STU19-GAP-03`); `GET` returns defaults if no doc exists (never 404) |
| **B. Onboarding Preferences** | `parents/{parent_id}/preferences/settings` | `POST /api/onboarding/preferences?parent_id=` (201; `400` if exists) · `GET /api/onboarding/preferences?parent_id=` · `PUT /api/onboarding/preferences?parent_id=` (partial update) (`preferences_router.py`, `preferences_service.py`) | `parent_id`, `language` (`en\|hi\|mr`), `email_notifications` (T), `sms_notifications` (T), `push_notifications` (**default `true`!** `preferences_models.py:61-64`), `teaching_involvement` (`high\|medium\|low`), `created_at`, `updated_at` | **`HermesAgentService.resolve_language`** (`hermes_agent_service.py:140-152` reads `language` for both child's Hermes chat and parent summaries) | **`language` & `teaching_involvement` not editable in Flutter Settings** (`PAR03-GAP-02`); accepts `push_notifications: true` (contradicts Store A's `422`); `email_notifications` duplicated with Store A without sync; `sms_notifications` has no alert workflow |
| **C. v1 Communication Preferences** | `communication_preferences/{id}` | `GET/PUT /api/v1/parent/communication-preferences` (`parent_router.py:83-107`) | `quiet_hours_enabled` (T), `quiet_hours_start` (21), `quiet_hours_end` (7), `max_calls_per_day` (5), `allow_ai_calls` (T) | `simulated_call_service.create_call` quiet-hours gate only | `/api/v1` Firebase-ID-token auth rejects app JWTs in prod (`GAP-01`); not wired in Flutter Settings; email-report quiet hours live separately in `report_schedules` (`PAR-13`) |

### C.2 Parent Profile (`GET /api/auth/me` — `login_router.py:592-716`)
- **Auth:** Verifies Bearer access token (`parent_id` claim required; expired → `401`), loads `parents/{parent_id}`, returns raw `parent_data` dict (`404` if missing).
- **Fields returned:** `parent_id`, `name`, `email` and/or `email_address`, `phone` and/or `mobile_number`, `language`, `role`, `email_verified`, `phone_verified`, `registration_method`, `created_at`, `last_login`.
- **Confirmed P2 (`PAR03-GAP-01`):** **No `PUT`/`PATCH /api/auth/me` or `/api/parent/profile` endpoint exists** anywhere in the backend, and Flutter `_ProfileCard` (`parent_settings_page.dart:425-516`) is strictly read-only. Parents cannot correct their display name, update their phone number, or change their password while logged in.

### C.3 Existing Flutter Implementation (`Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart`)
- **Provider lifecycle (`PAR03-GAP-03`):**
  - `parentSettingsControllerProvider` (`lines 290-303`) is a **non-autoDispose `StateNotifierProvider`**.
  - `loadSettings()` runs **only in the constructor** (`line 131`). Navigating away and back, switching parent accounts, or returning from Child Mode reuses cached state until the user manually pulls to refresh.
- **`loadSettings()` (`lines 139-216`):**
  1. Reads `parentId = session.actorId`.
  2. Calls `_sessionRepo.restoreProfile(Role.parent)` → `GET /api/auth/me` → `ParentProfileResponse` (`auth_dtos.dart:210-269` already normalizes `effectiveEmail => email ?? emailAddress` and `effectivePhone => phone ?? mobileNumber`).
  3. Calls `_onboardingRepo.getChild(parentId)` to resolve a single `childId` for the Weekly Report link — **ignores the dashboard's `activeChildId`** for multi-child families.
  4. Calls `_parentRepo.getNotificationSettings(parentId)` → `GET /api/parent/notifications/settings`.
  5. **Never calls `GET /api/onboarding/preferences`** — so `language` and `teaching_involvement` are invisible and uneditable in Settings (`PAR03-GAP-02`).
- **`toggleSetting(key, newValue)` (`lines 218-281` — Confirmed P2 race `PAR03-GAP-04`):**
  - Snapshots all 9 booleans into local `old*` variables.
  - Optimistically updates the tapped key.
  - Builds a **full `NotificationSettings` object** from current state and calls `PUT /api/parent/notifications/settings` (full-document overwrite).
  - On `ApiFailure`, **reverts all 9 booleans** to the pre-tap snapshot and shows a snackbar via `ref.listen` (`lines 315-324`).
  - **Race:** Tapping Toggle A then quickly tapping Toggle B sends overlapping full-document writes; an out-of-order response or failure rollback on A **clobbers B's newer value** both in UI and in Firestore.
- **`logout()` (`lines 283-287`, `401-422`):**
  - Confirmation dialog (`showGlassDialog`) → `_sessionRepo.logout(Role.parent)` → `context.go(AppRoutes.parentLogin)`.
- **Quick Actions (`_QuickActionsCard`, `lines 680-748`):**
  - `Weekly Progress Report` → `context.push('/parent/reports?child_id=...')` (or `/parent/reports` if no child).
  - `Switch to Child Mode` → `context.push('/auth/login-child')` (`AppRoutes.loginChild`). **Note:** `resolveChildRedirect` (`app_router.dart:109`) redirects straight to `/child/dashboard` if a valid child session already exists in `SessionManager` (isolated per-role sessions — intended behavior, document in UI copy).
- **Confirmed P2 dark-theme styling (`PAR03-GAP-05`):**
  - `_ProfileCard`: `Colors.white` name (`line 468`), `Colors.white60` icons (`484, 500`), `Colors.white70` email/phone (`489, 504`).
  - `_ToggleItem`: `Colors.white` / `Colors.white38` labels (`656`), `Colors.white54` subtitles (`663`).
  - `_QuickActionsCard`: `Colors.white` titles (`696, 710, 735`), `Colors.white54` subtitles (`713, 738`), `Colors.white70` chevrons (`715, 740`), `Colors.white12` dividers (`724`), `Colors.blueAccent` icon (`730-733`).
  - Error snackbar hardcoded `Colors.redAccent` (`line 320`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| View Parent Profile | Display avatar initial, name, `Parent` badge, email, phone | Open `Parent Settings` | Real profile from `GET /api/auth/me` | Partially implemented (read-only) | `GET /api/auth/me` | Parent JWT | No edit API or UI (`PAR03-GAP-01`); dark `Colors.white*` text (`PAR03-GAP-05`) |
| Edit Parent Profile | Update display name & phone number (with OTP re-verification on phone change) | Tap `Edit Profile` → save | Persists changes & updates session display name | **Not implemented** | None (no profile-update endpoint) | Parent self | API + UI missing (`PAR03-GAP-01`) |
| Language Preference | Choose `English` / `Hindi` / `Marathi` for briefings & Hermes | Settings → Language dropdown | Persists to `parents/{uid}/preferences/settings.language`; affects briefings & Hermes | Backend ready; **Settings UI missing** | `GET/PUT /api/onboarding/preferences` | Parent self | Only settable during onboarding; Hermes defaults to parent's language (`PAR03-GAP-02`, `STU16-GAP-07`) |
| Teaching Involvement | Choose `high` / `medium` / `low` involvement | Settings → Involvement selector | Persists & tailors briefing tone/recommendations | Backend stores; **Settings UI missing & unused by AI** | `GET/PUT /api/onboarding/preferences` | Parent self | Not editable in Settings; not injected into briefing prompts (`PAR03-GAP-02`) |
| Notification Toggles (9 flags) | Missed days, daily summary, test completion, milestones, weekly report, low score, achievements, email, push | Flip switch | Optimistic update, serialized writes, honored by alert dispatcher; push disabled (GAP-051) | Partially implemented (P1/P2) | `GET/PUT /api/parent/notifications/settings` | Parent self | Never dispatched (`STU19-GAP-03`); full-doc race on rapid taps (`PAR03-GAP-04`); split `email_notifications` with Store B (`PAR03-GAP-02`) |
| Quiet Hours & Email Report Schedule | Configure `21:00–08:00` quiet hours & weekly/daily email delivery | Settings → Report Delivery | Saved schedule + honest `delivery_status` (`scheduled` vs `configuration_required`) | Web only; **Flutter missing** | `POST /api/parent/reports/email-schedule`; `/api/v1/parent/communication-preferences` | Parent self + child ownership | Flutter has no UI (`PAR-13`); SMTP required (`GAP-12`); `/api/v1` auth mismatch (`GAP-01`) |
| Change Password (Logged In) | Verify current password → set new password → revoke other sessions | Settings → Security → Change Password | Updates Firebase Auth + Firestore & revokes other sessions | **Not implemented** | Only email-code `/api/auth/password/reset` exists (`PAR-01`) | Parent self | Missing (`PAR03-GAP-06`) |
| Quick Links & Child Mode | Open Weekly Report; switch to isolated Child login | Tap list tile | Navigates with working Back; child session isolated from parent | Fully implemented | Client navigation | Parent / Child sessions | Single-child `childId` resolution ignores active child (`PAR03-GAP-07`); dark styling (`PAR03-GAP-05`) |
| Logout | Revoke parent session & clear `parent.*` secure keys | Tap `Log Out` → confirm | Server session revoked; routed to `/parent/login`; child session preserved | Mostly implemented | `POST /api/auth/logout` | Parent JWT | Pre-refresh token `401` edge case (`PAR01-GAP-06`); non-autoDispose state not reset (`PAR03-GAP-03`) |
| Privacy, Data Export & Delete Account | Export child's/parent's data or request account deletion (DPDP) | Settings → Privacy | Honest request flow / export download | **Not implemented** | None | Parent self | Missing (`PAR03-GAP-06`) |
| Help & About | App version, build, Help & Support link | Settings → Help & About | Real version info + support entry | **Not implemented** | None (`PAR-16`) | Any | Missing (`PAR-16`, `PAR03-GAP-06`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentSettingsPage` (`/parent/settings`)
1. **Screen name & purpose:** `ParentSettingsPage` — account profile, communication preferences, notification controls, security, quick links, and logout.
2. **Entry point:** `ParentDashboardPage` app-bar `Settings` icon (use `context.push` so Back returns to dashboard — fix `PAR02-GAP-08`); web sidebar `Settings`.
3. **Navigation destinations:**
   - `Edit Profile` → `/parent/settings/profile` (modal/sheet).
   - `Weekly Progress Report` → `/parent/reports?child_id={activeChildId}`.
   - `Switch to Child Mode` → `/auth/login-child` (or `/child/dashboard` if child session active).
   - `Email Report Schedule` → `/parent/settings/notifications` (or section in `PAR-13`).
   - `Help & Support` → `/parent/help` (`PAR-16`).
   - Logout success → `/parent/login` (`context.go`).
4. **UI layout (Light Lavender Luxury):**
   - **Section 1 — Profile card (frosted white glass):** Lavender-tinted avatar with parent initial, name (`#30204F`), `Parent` pill, verified email & phone rows (`#766A91` icons), and `Edit` text button on the right.
   - **Section 2 — Communication & AI Language card:**
     - `Briefing & Mentor Language`: segmented/dropdown `English` | `हिन्दी (Hindi)` | `मराठी (Marathi)` (`en`/`hi`/`mr`).
     - `Teaching Involvement`: `High` / `Medium` / `Low` chips + helper text explaining how Hermes tailors parent guidance.
   - **Section 3 — Notification Preferences card:**
     - Grouped toggles: **Progress & Alerts** (`missed_days_alert`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `daily_summary`), **Channels** (`email_notifications`; `push_notifications` **disabled** with subtitle *"Not available on this platform yet — use email notifications"* per GAP-051).
     - Honest caption until backend dispatchers exist: *"Email report delivery depends on workspace email configuration."*
   - **Section 4 — Report Delivery & Quiet Hours card (from `PAR-13`):** Email schedule frequency + quiet-hours start/end pickers.
   - **Section 5 — Security & Privacy card:** `Change Password`, `Export Data` / `Delete Account` (when backend endpoints exist; otherwise omit — never fake buttons).
   - **Section 6 — Quick Actions card:** `Weekly Progress Report`, `Switch to Child Mode` (subtitle clarifies: *"Opens student login, or resumes the active student session"*).
   - **Section 7 — Help & About card:** `Help & Support`, `App Version` (`1.0.0 (1)`).
   - **Bottom:** Full-width danger/rose outlined `Log Out` button.
5. **Buttons & actions:**
   - Pull-to-refresh + app-bar refresh → reloads profile, onboarding preferences, and notification settings.
   - Toggle flip → **per-key serialized mutation queue** (see §H) with inline error snackbar + rollback of **only that key** on failure.
   - `Log Out` → destructive confirmation dialog → revoke & clear.
6. **Forms & validation:**
   - Edit profile: `name` `2..100` chars; phone `+91[6-9]\d{9}` (triggers OTP re-verification if changed).
   - Language: strictly `en`, `hi`, `mr` (matches `PreferencesRequest`).
   - Quiet hours: integer hours `0..23`.
7. **Loading state:** 3-card `SkeletonLoader` on cold load; subtle linear progress on pull-to-refresh; per-toggle pending indicator (optional) without blocking other switches.
8. **Empty state:** Unverified email/phone shows `Verify` badge linking to `PAR-01` verification flow.
9. **Error state:**
   - Profile load failure → inline banner with Retry (fall back to `session.displayName`).
   - Notification settings failure → error banner; never silently show default `true` values as if saved.
   - Toggle failure → rollback **only the failed toggle** + snackbar *"Couldn't update {label}. Try again."*
10. **Success state:** Saved language/involvement/toggles persist across refresh, re-login, and backend restart.
11. **Responsive behaviour:**
    - Phone: single scroll column; toggles full-width rows.
    - Tablet (`≥900 dp`): two-column grid (Profile + Language + Security on left; Notifications + Report Delivery + Quick Actions on right; Logout bottom-right).
12. **Accessibility requirements:**
    - Every switch has `Semantics(label: ..., value: enabled ? 'On' : 'Off', toggled: value)` and ≥48 dp row height.
    - Disabled Push switch announced as *"Push notifications, unavailable"*.
    - Text uses `#30204F` / `#766A91` (WCAG AA on white glass) — **remove all `Colors.white*` text** (`PAR03-GAP-05`).
13. **API calls triggered:**
    - `GET /api/auth/me`
    - `GET /api/onboarding/preferences?parent_id={uid}`
    - `GET /api/parent/notifications/settings?parent_id={uid}`
    - `PUT /api/onboarding/preferences?parent_id={uid}` (language / involvement)
    - `PUT /api/parent/notifications/settings` (serialized per-key updates)
    - `POST /api/auth/logout`
14. **Permissions:** Verified Parent JWT; `_enforce_parent_ownership` rejects any mismatched `parent_id` with `403`.

### E.2 Settings Data Flow & Toggle Serialization

```mermaid
sequenceDiagram
    autonumber
    participant P as Parent (Flutter /parent/settings)
    participant C as ParentSettingsController
    participant API as FastAPI
    participant FS as Firestore

    P->>C: loadSettings() (on init AND on resume/account change [FIX PAR03-GAP-03])
    par Parallel reads
        C->>API: GET /api/auth/me
        API-->>C: ParentProfileResponse (effectiveEmail / effectivePhone)
    and
        C->>API: GET /api/onboarding/preferences?parent_id={uid} [FIX PAR03-GAP-02]
        API->>FS: parents/{uid}/preferences/settings
        API-->>C: { language, teaching_involvement, ... } (404 -> prompt defaults)
    and
        C->>API: GET /api/parent/notifications/settings?parent_id={uid}
        API->>FS: notification_settings/{uid}
        API-->>C: NotificationSettings (defaults if absent; push=false)
    end
    P->>C: Change Language -> "hi"
    C->>API: PUT /api/onboarding/preferences?parent_id={uid} { language: "hi" }
    API->>FS: Update preferences/settings.language (drives Hermes & briefings)
    API-->>C: 200 OK (rollback language only on failure)
    P->>C: Rapid taps: Toggle A=ON, then Toggle B=OFF
    Note over C: [FIX PAR03-GAP-04] Serialize full-doc PUTs per parent;<br/>queue latest state; roll back ONLY failed key
    C->>API: PUT /api/parent/notifications/settings { ...A=ON, B=old }
    API-->>C: 200 OK
    C->>API: PUT /api/parent/notifications/settings { ...A=ON, B=OFF }
    API-->>C: 200 OK (no lost update / stale rollback)
    P->>C: Log Out -> Confirm
    C->>API: POST /api/auth/logout (Bearer)
    C->>C: Clear parent.* FlutterSecureStorage + invalidate parent providers
    C-->>P: context.go('/parent/login')
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/auth/me` | **Parent JWT** (`parent_id` claim) | Bearer header | `200` → raw parent map (`parent_id`, `name`, `email`/`email_address`, `phone`/`mobile_number`, `language`, `role`, `email_verified`, `phone_verified`, `created_at`, `last_login`) | `401`, `404` (profile missing), `500` | `_ProfileCard` | Fall back to session display name; Retry |
| ~~`PUT` / `PATCH`~~ | `/api/auth/me` or `/api/parent/profile` | — | — | **NOT IMPLEMENTED** | — | Edit Profile (proposed) | Requires backend endpoint (`PAR03-GAP-01`) |
| `GET` | `/api/parent/notifications/settings` | **Parent JWT** (self) | Query: `parent_id*` (must match token UID) | `200` → `NotificationSettings` (stored doc or defaults; `push_notifications: false`) | `401`, `403`, `500` | `_NotificationPreferencesCard` | Error banner + Retry; don't silently assume defaults saved |
| `PUT` | `/api/parent/notifications/settings` | **Parent JWT** (self) | Full `NotificationSettings { parent_id*, missed_days_alert, daily_summary, test_completion, schedule_milestones, weekly_report, low_performance_alert, achievement_notifications, email_notifications, push_notifications }` | `200` → `NotificationSettings` | `401`, `403`, **`422` if `push_notifications == true`**, `500` | Toggle switches | Serialize writes; roll back only failed key |
| `GET` | `/api/onboarding/preferences` | **Parent JWT** (self) | Query: `parent_id*` (must match token UID) | `200` → `PreferencesResponse { parent_id, language, email_notifications, sms_notifications, push_notifications, teaching_involvement, created_at, updated_at }` | `401`, `403`, `404` (not created yet), `500` | Language & Involvement card | On `404`, show unset/default UI prompting selection |
| `POST` | `/api/onboarding/preferences` | **Parent JWT** (self) | Query: `parent_id*`; body `PreferencesRequest { language*: en\|hi\|mr, email_notifications, sms_notifications, push_notifications, teaching_involvement*: high\|medium\|low }` | `201` → `PreferencesResponse` | `400` (already exists), `401`, `403`, `422` | First-time setup in Settings | Fall back to `PUT` if `400` already exists |
| `PUT` | `/api/onboarding/preferences` | **Parent JWT** (self) | Query: `parent_id*`; partial `PreferencesUpdate { language?, email_notifications?, sms_notifications?, push_notifications?, teaching_involvement? }` | `200` → `PreferencesResponse` | `400` (no fields), `401`, `403`, `404`, `422` | Language & Involvement card | Roll back changed field + snackbar |
| `GET` / `PUT` | `/api/v1/parent/communication-preferences` | `/api/v1` Firebase ID token in prod (**rejects app JWTs**) | `PrefsUpdate { quiet_hours_enabled?, quiet_hours_start?, quiet_hours_end?, max_calls_per_day?, allow_ai_calls? }` | `200` → `PrefsOut` | `401`, `403`, `422` | Deferred (`PAR-13`) | Do not wire until `GAP-01` resolved |
| `POST` | `/api/parent/reports/email-schedule` | **Parent JWT** + child ownership | `EmailScheduleRequest` (`PAR-13`) | `201` → `{ schedule_id, delivery_status, message }` | `401`, `403`, `422` | Report Delivery card (`PAR-13`) | Surface `configuration_required` honestly |
| `POST` | `/api/auth/logout` | **Parent JWT** | Bearer header | `200` → `{ message: "Logout successful" }` | `401`, `500` | `Log Out` button | Always clear local `parent.*` session even on `401` |

### Actual JSON Examples

**`GET /api/parent/notifications/settings` → `200 OK` (`parent_models.py:150-179`):**
```json
{
  "parent_id": "parent_9f8e7d6c5b4a",
  "missed_days_alert": true,
  "daily_summary": false,
  "test_completion": true,
  "schedule_milestones": true,
  "weekly_report": true,
  "low_performance_alert": true,
  "achievement_notifications": true,
  "email_notifications": true,
  "push_notifications": false
}
```

**`GET /api/onboarding/preferences?parent_id=parent_9f8e7d6c5b4a` → `200 OK`:**
```json
{
  "parent_id": "parent_9f8e7d6c5b4a",
  "language": "en",
  "email_notifications": true,
  "sms_notifications": false,
  "push_notifications": false,
  "teaching_involvement": "medium",
  "created_at": "2026-12-10T08:30:00Z",
  "updated_at": "2026-12-10T08:30:00Z"
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK access; all reads/writes go through FastAPI Admin SDK.
- **Collections:**

| Collection | Document ID | Fields | Ownership | Known issues |
|---|---|---|---|---|
| `parents` | `{parent_id}` (Firebase Auth UID) | `name`, `email`/`email_address`, `phone`/`mobile_number`, `language`, `email_verified`, `phone_verified`, `password_hash`, `role`, timestamps | Parent self (read via `/api/auth/me`) | No profile-update endpoint (`PAR03-GAP-01`); `email` vs `email_address` handled in Flutter DTO but split in backend (`PAR01-GAP-03`) |
| `notification_settings` | `{parent_id}` | 9 booleans (`missed_days_alert`, `daily_summary`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `email_notifications`, `push_notifications`) | Parent self | Full-doc overwrite → concurrent-write lost updates (`PAR03-GAP-04`); never read by any dispatcher (`STU19-GAP-03`); `push=true` rejected `422` |
| `parents/{parent_id}/preferences/settings` | `settings` (subcollection doc) | `parent_id`, `language` (`en\|hi\|mr`), `email_notifications`, `sms_notifications`, `push_notifications` (default `true`!), `teaching_involvement`, `created_at`, `updated_at` | Parent self | `language` read by `HermesAgentService.resolve_language` (`hermes_agent_service.py:140-152`) — changing it affects the child's Hermes chat too (`STU16-GAP-07`); duplicates `email_notifications` with `notification_settings`; `push_notifications` default contradicts GAP-051 |
| `report_schedules` / `delivery_logs` | Per parent+child+frequency | `email`, `frequency`, `quiet_hours_start/end`, `delivery_status` | Parent self + child ownership | Flutter UI missing (`PAR-13`) |
- **Local device state (Flutter):**
  - Profile display fields are read from `GET /api/auth/me` at runtime; only session tokens/actorId/displayName are kept in `FlutterSecureStorage` (`parent.*`).
  - Settings toggles are not cached on disk; non-autoDispose controller keeps them in memory until app restart (`PAR03-GAP-03`).

---

## H. Flutter Implementation Specification (No Code)

- **Unify preference reads & add missing controls (`PAR03-GAP-02`):**
  - Extend `ParentRemoteDataSource` / `OnboardingRepository` with `getPreferences(parentId)` (`GET /api/onboarding/preferences`) and `updatePreferences(parentId, PreferencesUpdate)` (`PUT`, falling back to `POST` on `404`).
  - In `ParentSettingsController.loadSettings()`, fetch profile, onboarding preferences, and notification settings in parallel (`Future.wait`).
  - Add `setLanguage(String code)` (`en|hi|mr`) and `setTeachingInvolvement(String level)` (`high|medium|low`) calling `PUT /api/onboarding/preferences` with per-field rollback.
  - **Single-source `email_notifications`:** Until backend merges the two stores, treat Store A (`notification_settings`) as authoritative for the toggle and mirror the same value to Store B (or hide duplicate channel flags) — and document the Hermes language coupling (changing parent language also changes child Hermes default language unless the student overrides per chat).
- **Serialize toggle writes & fix lifecycle (`PAR03-GAP-03`, `PAR03-GAP-04`):**
  - Convert `parentSettingsControllerProvider` to `StateNotifierProvider.autoDispose` (or reload on route resume / `SessionManager.activeSession` change) and reset state on logout/account switch.
  - Replace concurrent full-document `PUT`s with a **per-controller mutation queue** (`Future _pendingWrite = Future.value()`): each toggle updates local state immediately, and writes are chained sequentially sending the **latest** full `NotificationSettings` snapshot; on failure, re-fetch from server (or roll back only the failed key if no newer write is queued).
- **Fix multi-child link & navigation (`PAR03-GAP-07`, `PAR02-GAP-08`):**
  - Read `activeChildId` from the shared `activeChildProvider` (falling back to first linked child) for the Weekly Report quick link.
  - Enter Settings via `context.push('/parent/settings')` from the dashboard.
- **Add profile update & security endpoints (backend coordination, `PAR03-GAP-01`, `PAR03-GAP-06`):**
  - Add `PATCH /api/parent/profile` (`{ name?, mobile_number? }`, Parent JWT self-only; changing phone sets `phone_verified=false` and triggers OTP).
  - Add `POST /api/auth/password/change` (`{ current_password, new_password }`, verifies current password, updates Firebase Auth + Firestore, revokes other sessions).
- **Light Lavender Luxury re-theme (`PAR03-GAP-05`):**
  - Replace every `Colors.white`, `Colors.white38/54/60/70`, `Colors.white12`, `Colors.blueAccent`, and `Colors.redAccent` in `parent_settings_page.dart` with Light Lavender tokens (`EklavyaColors.textPrimary` `#30204F`, `textSecondary` `#766A91`, `primaryVariant` `#6D45C6`, `error`, frosted white `GlassCard`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P1/P2):** Consolidate or synchronize `notification_settings` & `preferences/settings` (`email_notifications`, `push_notifications` default `false`); reject `push=true` consistently (`422`); add `PATCH /api/parent/profile` & `POST /api/auth/password/change` | One coherent preference contract + profile/password management (`PAR03-GAP-01/02/06`) | `PAR-01` |
| 2 | **Flutter:** Add `getPreferences` / `updatePreferences` to data source & repository; load profile + preferences + notification settings in parallel; add Language (`en/hi/mr`) & Teaching Involvement controls | Language & involvement editable after onboarding (`PAR03-GAP-02`) | Step 1 |
| 3 | **Flutter:** Serialize toggle `PUT`s (or add a partial `PATCH` endpoint) with per-key/latest-state rollback; make settings controller autoDispose or session-aware | Zero lost updates on rapid taps; fresh state per account (`PAR03-GAP-03/04`) | Step 2 |
| 4 | **Flutter:** Build `EditParentProfileSheet` & `ChangePasswordSheet` wired to new endpoints; sync `activeChildProvider` for Weekly Report link; use `context.push` from dashboard | Complete profile/security management & Back navigation (`PAR03-GAP-01/07`) | Step 1, `PAR-02` |
| 5 | **Flutter:** Add Report Delivery / Quiet Hours section (`PAR-13`) and Help & About (`PAR-16`) entries | Complete settings parity with web | `PAR-13`, `PAR-16` |
| 6 | **Theme & a11y:** Replace all dark `Colors.white*`/accent leftovers in `parent_settings_page.dart` with Light Lavender tokens; semantic switch labels & ≥48 dp rows | Consistent, accessible Light Lavender settings (`PAR03-GAP-05`) | Phase 5 theme |
| 7 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Open `Parent Settings` after onboarding | **Load** | Profile shows real name, email & phone; Language & Teaching Involvement reflect `preferences/settings` (`PAR03-GAP-02`) |
| Change Language `en → hi` → check Hermes chat & Daily Briefing | **Cross-module propagation** | `preferences/settings.language == "hi"`; subsequent briefing & default Hermes reply in Hindi (unless student overrides) |
| Attempt `PUT /api/parent/notifications/settings` with `push_notifications: true` | **Scope gate (GAP-051)** | `422 Unprocessable Entity`; UI switch disabled with honest subtitle |
| Rapidly flip 3 toggles ON/OFF in <1 second | **Race regression (P2)** | Writes serialized; final Firestore doc and UI match the last tap for every toggle; no stale rollback (`PAR03-GAP-04`) |
| Toggle fails with `500` / offline | **Rollback** | Only affected state rolls back (or re-syncs from server); snackbar shown; other toggles keep user's choices |
| Edit parent display name → save → reopen Settings & Dashboard | **Profile update (once API added)** | `parents/{uid}.name` updated; avatar/name update everywhere (`PAR03-GAP-01`) |
| Change phone number | **Re-verification** | `phone_verified` reset to `false`; OTP sent to new `+91` number before marked verified |
| Change password while logged in (with active session on second device) | **Security** | Current password verified; Firebase Auth + Firestore updated; other device's session revoked (`PAR01-GAP-01`) |
| Parent A opens Settings → logs out → Parent B logs in on same device | **Account isolation (P2)** | Parent B never sees Parent A's cached toggles or profile (`PAR03-GAP-03`) |
| Parent A queries `GET/PUT /api/parent/notifications/settings?parent_id={Parent_B}` or `/api/onboarding/preferences?parent_id={Parent_B}` | **RBAC** | `403 "You can only access your own account's data."` |
| Multi-child parent selects Child B on Dashboard → opens Settings → taps `Weekly Progress Report` | **Active child context** | Opens `/parent/reports?child_id={B}` (not first child) (`PAR03-GAP-07`) |
| Tap `Switch to Child Mode` with no child session vs. existing child session | **Role switching** | No child session → `/auth/login-child`; existing child session → `/child/dashboard`; parent session remains intact |
| Log Out → confirm | **Logout** | `POST /api/auth/logout` called; `parent.*` secure keys deleted; lands on `/parent/login`; Back cannot re-enter `/parent/settings` |
| Inspect Settings on Light Lavender build (`360×800` & `1024×768`) | **Theme / A11y** | Zero `Colors.white*` dark styles; AA contrast; switches announced with On/Off state; two-column tablet layout |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **PAR03-GAP-01 (P2 — No parent profile update API or edit UI):**
   - **Evidence:** `login_router.py` exposes only `GET /api/auth/me` (`lines 592-716`) and email-code password reset; `_ProfileCard` (`parent_settings_page.dart:425-516`) has no edit action.
   - **Impact:** Parents cannot update their name, phone number, or password from Settings.
2. **PAR03-GAP-02 (P1 — Fragmented, unsynchronized preference stores & uneditable language/involvement):**
   - **Evidence:** `notification_settings/{uid}` (`NotificationSettings`) and `parents/{uid}/preferences/settings` (`PreferencesRequest`) store overlapping `email_notifications` and `push_notifications` independently. `PreferencesRequest.push_notifications` defaults to **`true`** (`preferences_models.py:61-64`) and is accepted by `preferences_router.py`, while `PUT /api/parent/notifications/settings` rejects `true` with `422` (`parent_dashboard_router.py:302-309`). `language` and `teaching_involvement` exist only in `preferences/settings`, which `ParentSettingsController.loadSettings()` never loads (`parent_settings_page.dart:139-216`). `language` also drives the child's Hermes chat (`hermes_agent_service.py:140-152`).
   - **Impact:** Parents cannot change language or involvement after onboarding; channel toggles drift between stores; onboarding can silently enable unsupported push.
3. **PAR03-GAP-03 (P2 — Non-autoDispose settings controller retains stale state across sessions):**
   - **Evidence:** `parentSettingsControllerProvider` (`parent_settings_page.dart:290-303`) is non-autoDispose and calls `loadSettings()` only in its constructor (`line 131`).
   - **Impact:** Account switches or external changes show stale settings until manual refresh.
4. **PAR03-GAP-04 (P2 — Rapid-toggle race condition & full-state rollback):**
   - **Evidence:** `toggleSetting` (`parent_settings_page.dart:218-281`) sends the entire 9-field `NotificationSettings` on every tap without serialization and reverts all 9 fields to pre-tap snapshots on failure.
   - **Impact:** Overlapping taps or out-of-order failures overwrite newer toggle choices locally and in Firestore.
5. **PAR03-GAP-05 (P2 — Pervasive dark-theme colors in Flutter Parent Settings):**
   - **Evidence:** `parent_settings_page.dart:320, 468, 484, 489, 500, 504, 542, 603, 656, 663, 696, 710-740` hardcodes `Colors.white`, `Colors.white38/54/60/70`, `Colors.white12`, `Colors.blueAccent`, and `Colors.redAccent`.
   - **Impact:** Low-contrast white text and dark dividers clash with the Light Lavender Luxury theme (`GAP-07`).
6. **PAR03-GAP-06 (P3 — Missing logged-in password change, privacy/DPDP controls & Help/About):**
   - **Evidence:** No `POST /api/auth/password/change`, account export/deletion endpoints, or Help/About section in `ParentSettingsPage`.
   - **Impact:** Security and privacy self-service options are incomplete.
7. **PAR03-GAP-07 (P3 — Single-child quick link & Child Mode redirect nuance):**
   - **Evidence:** `loadSettings` resolves `childId` via `_onboardingRepo.getChild(parentId)` (`lines 172-175`), ignoring the dashboard's active child; `Switch to Child Mode` (`lines 741-743`) pushes `/auth/login-child`, which `resolveChildRedirect` skips if a child session already exists.
   - **Impact:** Multi-child families may open the wrong child's report; Child Mode may skip login unexpectedly if copy doesn't explain session resume.

### Recommendations (Not Confirmed Bugs)
- Consolidate parent preferences into **one** backend document (`parents/{uid}/preferences/settings` or a single `/api/parent/preferences` endpoint supporting partial `PATCH`) and migrate `notification_settings` readers/writers to it, eliminating dual-store drift.
- Keep `push_notifications` defaulted to `false` everywhere and rejected until FCM is explicitly approved (`GAP-051`).
- Clarify in UI when a parent setting (language) also changes the default language of their child's Hermes mentor (`STU16-GAP-07`).
