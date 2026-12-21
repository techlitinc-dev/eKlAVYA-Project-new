# SHR-05 — Shared Notification System & Preferences

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-05` |
| **Module Name** | Shared Notification Preferences, Delivery Adapters, Derived Reminders, In-App Inbox & Push Scope |
| **Persona** | **Shared** — Parent (9-toggle settings & email report schedules), Student (derived pull-based reminders; no persisted inbox), SuperAdmin (announcements/alerts not implemented — `ADM-15`) |
| **Priority** | **P1 / P2** (**9 notification toggles & email schedules have no dispatcher/cron reading them** `SHR05-GAP-01`; **full-document overwrite + unserialized optimistic toggles clobber rapid changes; Push enabled in Flutter onboarding/settings despite `422` GAP-051** `SHR05-GAP-02`; **`/api/v1/messages` unusable with app HS256 JWTs & has zero student producers** `SHR05-GAP-03`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`), `SHR-02` (`FIREBASE_INTEGRATION.md`); persona details in `../01_STUDENT_DOCUMENTATION/19_STUDENT_NOTIFICATIONS.md` (`STU-19`), `../02_PARENT_DOCUMENTATION/13_PARENT_NOTIFICATIONS.md` (`PAR-13`), `../03_SUPERADMIN_DOCUMENTATION/15_NOTIFICATIONS_AND_ANNOUNCEMENTS.md` (`ADM-15`) |
| **Current implementation status** | **Partially implemented / Broken–inconsistent.** Backend stores Parent notification toggles (`notification_settings/{pid}`), onboarding preferences (`parents/{pid}/preferences/settings`), and email report schedules (`report_schedules` + `delivery_logs`), and provides SMTP/Twilio adapters (`delivery_service.py`) used for OTPs. **No background job or event dispatcher reads the 9 toggles or sends scheduled reports.** Push (FCM) is **explicitly out of scope** (`GAP-051`, `requirements.md:575`) and rejected with `422` on `PUT /api/parent/notifications/settings`, yet accepted on `/api/onboarding/preferences` and enabled by default in Flutter onboarding. `/api/v1/messages` & `/simulated-calls` exist under incompatible Firebase-token auth (`GAP-01`) with no student/parent producers. Neither Web nor Flutter has a notification inbox/bell or FCM/local-notification plugin |
| **Source files analysed** | `Backend/routers/{parent_dashboard_router,preferences_router,communication_router,parent_router}.py`, `Backend/services/{parent_dashboard_service,preferences_service,delivery_service,simulated_call_service}.py`, `Backend/models/{parent_models,preferences_models,communication}.py`, `Frontend_Website/src/pages/{ParentPortal,LandingAndAuth}.tsx`, `Android_App/lib/features/parent/{presentation/pages/parent_settings_page,data/datasources/parent_remote_data_source,data/dto/parent_dtos}.dart`, `Android_App/lib/features/onboarding/{presentation/controllers/onboarding_controller,presentation/pages/onboarding_preferences_page,data/dtos/onboarding_wizard_dtos}.dart`, `Android_App/pubspec.yaml` |

---

## B. Module Purpose

- **Why this module exists:** Notifications in eKLAVYA span **four different mechanisms** that are easy to confuse:
  1. **Stored preferences** (Parent 9 toggles, onboarding email/SMS/push flags, v1 communication preferences).
  2. **Transactional delivery** (SMTP email / Twilio SMS for OTPs & password reset — working when configured).
  3. **Derived pull-based reminders** (on-screen cards computed from live schedule, test, streak, and payment APIs — what users actually see today).
  4. **Push / broadcast / inbox messaging** (FCM push — **out of scope**; `/api/v1/messages` inbox — auth-incompatible & unproduced; SuperAdmin announcements — **not implemented**).
- **Who uses it:** Parent Settings & Onboarding, Student Dashboard/Tests/Schedule, SuperAdmin (`ADM-15`), and QA verifying that no toggle or button promises an alert that never arrives.
- **Expected outcome:** Flutter implements honest, race-free preference management and a real derived notification surface, while clearly marking unavailable channels (Push/SMS) until backend dispatchers and owner scope approval exist.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Notification & Preference Endpoints

| Endpoint / Module | Storage & Logic | Confirmed Behavior / Defect |
|---|---|---|
| `GET /api/parent/notifications/settings?parent_id=...` (`parent_dashboard_router.py:261-283`) | Reads `notification_settings/{parent_id}`; returns default `NotificationSettings(parent_id=...)` if absent (`parent_dashboard_service.py:386-402`) | **`403` → `500` bug (`SHR05-GAP-04`):** `_enforce_parent_ownership` raises `HTTPException(403)`, but `except Exception` (`:277`) catches it and re-raises `500 "Failed to get notification settings"` |
| `PUT /api/parent/notifications/settings` (`parent_dashboard_router.py:285-323`) | Validates `push_notifications == false` (`422` otherwise, `GAP-051`), then **full-document overwrite** `set(settings.model_dump())` (`parent_dashboard_service.py:413-415`) | **No PATCH semantics:** concurrent/rapid toggles overwrite the whole document. **No dispatcher reads any of the 9 toggles** (`SHR05-GAP-01`) |
| `POST /api/parent/reports/email-schedule` (`parent_dashboard_router.py:148-258`, `201`) | Supersedes prior `(parent_id, child_id, frequency)` rows in `report_schedules`; writes `delivery_logs`; sets `delivery_status = "scheduled"` only if `delivery_service.email_delivery_configured()` (SMTP), else `"configuration_required"` or `"disabled"` | Honest status string, **but no cron/scheduler ever sends the report** (`PAR13-GAP-01`). `EmailScheduleRequest.email` is plain `str` (no `EmailStr` format validation, `parent_models.py:106`); `day_of_week` not required when `frequency="weekly"`; compound `.where(parent_id, child_id, frequency)` lacks a declared index in `firestore.indexes.json` |
| `POST` / `GET` / `PUT /api/onboarding/preferences` (`preferences_router.py`, `preferences_service.py`) | Stores `language` (`en\|hi\|mr`), `email_notifications`, `sms_notifications`, `push_notifications`, `teaching_involvement` (`high\|medium\|low`) at `parents/{pid}/preferences/settings`; `POST` returns `400` if already exists | **`PreferencesRequest` defaults `sms_notifications=True` and `push_notifications=True`** (`preferences_models.py:56-64`) and **accepts & stores `push_notifications: true`** — directly contradicting `GAP-051` (`PAR03-GAP-02`, `STU19-GAP-03`). Separate store from `notification_settings` (no sync) |
| `GET` / `PUT /api/v1/parent/communication-preferences` (`parent_router.py:83-107`) | v1 `PrefsOut` / `PrefsUpdate` via `parent_service` | Uses `/api/v1` Firebase ID-token auth (`GAP-01` → `401` for app HS256 JWTs); consumed only by `simulated_call_service` quiet-hours validation (`STU19-GAP-01`) |
| `GET /api/v1/messages`, `POST /api/v1/messages/{id}/read` (`communication_router.py:217-246`) | Cursor-paginated `Page[MessageOut]` (`{items, next_cursor}`), `unread` filter, owner-only idempotent read | **Auth mismatch (`GAP-01`)** + **zero production student/parent message producers** (only `seed.py` and simulated-call dismiss/complete history, `STU19-GAP-02`) |
| `POST/GET /api/v1/simulated-calls*`, `/me/simulated-calls*` (`communication_router.py:45-215`) | One-way in-app audio announcement deliveries with `Idempotency-Key`, accept/dismiss/playback/complete state machine | Sender must be `"teacher"` or `"admin"`; no portal UI calls it; incompatible `/api/v1` auth |
| `delivery_service.py` (`:34-141`) | `SmtpEmailProvider` (`SMTP_SSL`, 30s timeout) & `TwilioSmsProvider` (urllib Basic auth, 30s timeout); `DeliveryError` redacts credentials | Used for verification/reset codes (`verification_service.py`) and SMTP presence check; **not wired to alert digests or weekly report delivery** |
| SuperAdmin notifications (`ADM-15`) | None | **Not implemented** (`ADM15-GAP-01`–`06`) |

### C.2 Web Notification UI (`Frontend_Website/src/pages/`)

- **`ParentPortal.tsx`:**
  - Initializes 9-toggle state (`:240-250`); loads via `apiFetch('/api/parent/notifications/settings?parent_id=...').catch(() => null)` (`:349`) — **silently swallows load failures** (including the `403`→`500` bug).
  - Push row is marked `unavailable: true` (`:2182-2184`); clicking it shows `"Push notifications are not available on this platform yet — use email notifications."` (`:523-527`).
  - Other toggles send the full settings object and on failure revert to the pre-request snapshot (`:538-546`) — same stale-clobber race as Flutter.
  - No notification bell, unread badge, or inbox anywhere in `AppShell.tsx`. Toggle styling still uses dark `bg-slate-700` / `bg-emerald-500` (`:2201`).

### C.3 Flutter Notification UI & Plugins (`Android_App/lib/`)

- **`ParentSettingsPage` (`parent_settings_page.dart`):**
  - **Push switch is interactive** (`:610-617`): subtitle says *"Not available on this platform yet"*, but `onChanged` still fires → sends `push_notifications: true` → backend `422` → error banner + full-state revert.
  - **Toggle race (`PAR03-GAP-04`, `SHR05-GAP-02`):** `toggleSetting` (`:225-280`) snapshots all 9 booleans, optimistically updates, sends the **entire** `NotificationSettings` object, and on failure restores the **entire old snapshot**. Flipping 3 toggles quickly (or a slow failure resolving after a newer success) clobbers newer toggle states.
- **Onboarding (`onboarding_controller.dart:55-56`, `onboarding_preferences_page.dart:131-139`):**
  - Defaults `smsNotifications = false`, **`pushNotifications = true`**, and renders an **enabled** Push switch labeled *"Concept Wall & streak alerts in-app"* — neither push nor in-app Concept Wall/streak alerts exist.
- **Plugins & inbox:** `pubspec.yaml` contains **neither `firebase_messaging` nor `flutter_local_notifications`** (`GAP-09`). No notification inbox screen, bell icon, or unread count exists. What students/parents see today are **pull-based cards** computed from `/api/schedule/progress/today`, `/api/diagnostic-test/*`, `/api/hermes/progress`, and `/api/payment/subscription/*` (`STU-19`).

---

## D. Feature Inventory

| Capability | Persona | Implementation Status | Reality Today | Flutter MVP Action |
|---|---|---|---|---|
| Parent 9-toggle preferences | Parent | **Partially implemented** (stored, never dispatched `SHR05-GAP-01`; race `SHR05-GAP-02`) | Saved to `notification_settings/{pid}`; only `push=true` is rejected | Serialize/patch updates; label delivery scope honestly |
| Onboarding preferences | Parent | **Broken / inconsistent** (`push=true` default & accepted `PAR03-GAP-02`) | Saved to `parents/{pid}/preferences/settings` | Default push/SMS `false`, disable push, sync with settings |
| Scheduled email reports | Parent | **Partially implemented** (schedule saved, **no sender job** `SHR05-GAP-01`) | `report_schedules` row + `delivery_status` | Show honest status; hide or label "requires email dispatch" until cron exists |
| Transactional OTP / reset email & SMS | Parent / Student | **Partially implemented** (`SHR01-GAP-01`, `PAR04-GAP-02`) | SMTP/Twilio adapters work when env configured | Use backend endpoints (`SHR-01`) |
| Push notifications (FCM) | All | **Not implemented — out of scope** (`GAP-051`, `GAP-09`) | `422` on Parent settings; no FCM backend or plugin | **Disabled** in UI; never request notification permission for FCM |
| Student in-app notification inbox | Student | **Not implemented** (`STU19-GAP-01`/`02`) | `/api/v1/messages` exists but `401`s with app JWTs and has no producers | Build **derived reminder center** from real APIs, or defer until v1 auth unified |
| Derived study/test/streak reminders | Student & Parent | **Partially implemented** (pull-based cards) | Real data on Dashboard/Tests/Schedule/Hermes | Aggregate into an honest in-app "Reminders" view |
| Local on-device study reminders | Student | **Not implemented** | No `flutter_local_notifications` | Optional plugin — owner approval required |
| SuperAdmin announcements & alerts | SuperAdmin | **Not implemented** (`ADM15-GAP-01`–`06`) | No endpoints or UI | Post-MVP unless P2 approved (`ADM-21` §K.1) |

---

## E. Workflows & Diagrams

### E.1 Notification Capability Resolution & Honest UI Gating

```mermaid
flowchart TD
    A[Notification event occurs<br/>test submitted / missed days / schedule due / payment failed] --> B{Delivery channel?}
    B -->|In-app pull-based card| C[Read live APIs on screen open<br/>Schedule today / Upcoming tests / Hermes progress]
    C --> D[Render real reminder card<br/>or genuine EmptyState]
    B -->|Transactional OTP / reset| E[verification_service → delivery_service]
    E -->|SMTP / Twilio configured| F[Send code with 10-min TTL]
    E -->|Not configured| G[Fail honestly 500 in prod / dev-only code]
    B -->|Parent 9 toggles & email schedules| H[Stored in Firestore<br/>notification_settings / report_schedules]
    H --> I{Dispatcher / cron exists?}
    I -->|NO — current state| J[No alert or email is sent<br/>UI must not claim 'You will be notified']
    I -->|Future approved scope| K[Scheduler reads toggles + quiet hours<br/>→ delivery_service + delivery_logs]
    B -->|Push FCM| L[OUT OF SCOPE — GAP-051<br/>422 on settings; switch disabled in UI]
```

### E.2 Race-Free Preference Update (Target Flutter & Web Behavior)

```mermaid
sequenceDiagram
    autonumber
    actor U as Parent
    participant S as Settings Controller
    participant Q as Per-Parent Mutation Queue
    participant BE as FastAPI

    U->>S: Toggle A = false, then Toggle B = true (<1s)
    S->>S: Apply optimistic state locally
    S->>Q: Enqueue mutation (baseRevision + changed fields)
    Q->>BE: PUT /api/parent/notifications/settings (full latest snapshot #1)
    U->>S: Toggle C = false (while #1 in flight)
    S->>Q: Enqueue snapshot #2 (includes A=false, B=true, C=false)
    BE-->>Q: Response #1 (or failure)
    alt Response #1 fails and #2 is still pending
        Q->>BE: Send snapshot #2 (already contains desired final state)
        Note over S: Do NOT revert to pre-#1 snapshot while newer edits exist
    else Response #1 succeeds
        Q->>BE: Send snapshot #2
        BE-->>S: Response #2 -> confirm final state
    end
```

---

## F. API Contract (Verified Shapes)

### F.1 Parent Notification Settings — `GET` / `PUT /api/parent/notifications/settings`

- **Auth:** `Authorization: Bearer <parent JWT>`; `parent_id` must match token (`403` intended, currently `500` on `GET` — `SHR05-GAP-04`).
- **`NotificationSettings` JSON (`models/parent_models.py:150-179`):**

```json
{
  "parent_id": "parent_123",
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

| Field | Default | Currently Triggers Real Delivery? |
|---|---|---|
| `missed_days_alert` | `true` | **No** (stored only) |
| `daily_summary` | `false` | **No** — briefings are generated on-demand in the portal (`PAR-08`) |
| `test_completion` | `true` | **No** (stored only) |
| `schedule_milestones` | `true` | **No** (stored only) |
| `weekly_report` | `true` | **No** (stored only; separate `report_schedules` row also has no sender) |
| `low_performance_alert` | `true` | **No** (stored only) |
| `achievement_notifications` | `true` | **No** (stored only) |
| `email_notifications` | `true` | Master email flag (stored; OTP/reset emails are transactional and do not check this flag) |
| `push_notifications` | `false` | **Unsupported** — `PUT` with `true` returns `422 {"error": {"code": "VALIDATION_ERROR", "message": "Push notifications are not supported on this platform yet. Use email notifications instead.", ...}}` |

### F.2 Email Report Schedule — `POST /api/parent/reports/email-schedule` (`201`)

- **Request (`EmailScheduleRequest`):**

```json
{
  "parent_id": "parent_123",
  "child_id": "child_456",
  "email": "parent@example.com",
  "frequency": "weekly",
  "day_of_week": 6,
  "enabled": true,
  "quiet_hours_start": 21,
  "quiet_hours_end": 8
}
```

- **Success (`201`) when SMTP is NOT configured:**

```json
{
  "success": true,
  "schedule_id": "rs_abc123",
  "message": "Schedule saved. Email delivery is not configured on this environment — enable SMTP to activate deliveries.",
  "frequency": "weekly",
  "delivery_status": "configuration_required",
  "delivery_enabled": false,
  "quiet_hours": { "start": 21, "end": 8 }
}
```

- **`delivery_status` values:** `"scheduled"` (SMTP configured & `enabled=true`), `"configuration_required"` (SMTP missing & `enabled=true`), `"disabled"` (`enabled=false`). **Note:** even `"scheduled"` means *eligible for delivery*, not that a cron job exists (`SHR05-GAP-01`).

### F.3 Onboarding Preferences — `POST` / `GET` / `PUT /api/onboarding/preferences`

- **Request (`PreferencesRequest`):** `{language: "en"|"hi"|"mr", email_notifications: bool, sms_notifications: bool, push_notifications: bool, teaching_involvement: "high"|"medium"|"low"}`.
- **Response (`PreferencesResponse`):** `{parent_id, language, email_notifications, sms_notifications, push_notifications, teaching_involvement, created_at, updated_at}`.
- **Errors:** `400` on `POST` if preferences already exist; `403` if `parent_id != token uid`; `422` on invalid enum; `500` on storage error.

### F.4 v1 Inbox (Out of MVP Scope — `GAP-01`)

- `GET /api/v1/messages?unread=true&limit=20&cursor=...` → `Page[MessageOut]` (`{items: [...], next_cursor}`); `POST /api/v1/messages/{message_id}/read` → `MessageOut`.
- **Blocked for Flutter:** requires Firebase ID token (`core/security.py:76`), returns `401` with canonical eKLAVYA HS256 JWTs when `TESTING_MODE=false`.

---

## G. Database & Collections Contract

| Collection / Path | Document ID | Owner & Access | Key Fields | Gaps |
|---|---|---|---|---|
| `notification_settings` | `{parent_id}` | Parent self (SuperAdmin bypass planned `ADM05-GAP-01`) | 9 booleans from `NotificationSettings` | Full overwrite; no `updated_at`; no dispatcher reads it |
| `report_schedules` | Auto-ID | Parent self for own `parent_id` + linked `child_id` | `parent_id`, `child_id`, `email`, `frequency`, `day_of_week`, `enabled`, `quiet_hours_start/end`, `delivery_status`, `channel`, `superseded`, `created_at`, `updated_at` | Missing composite index `(parent_id, child_id, frequency)` (`PAR13-GAP-01`); `email` unvalidated; no sender |
| `delivery_logs` | Auto-ID | Server-only | `kind`, `schedule_id`, `parent_id`, `child_id`, `status`, `detail`, `created_at` | Logs schedule-save decision only, not actual report sends |
| `parents/{parent_id}/preferences/settings` | `settings` (subcollection) | Parent self | `language`, `email_notifications`, `sms_notifications`, `push_notifications`, `teaching_involvement`, `created_at`, `updated_at` | Disconnected from `notification_settings`; accepts `push=true` |
| v1 `messages`, `simulated_calls`, call deliveries, `communication_preferences` | Repository-managed | `/api/v1` Firebase principal | `MessageOut`, `DeliveryOut`, `PrefsOut` | Incompatible auth (`GAP-01`); zero student/parent producers |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Honest channel gating (`GAP-051`):**
   - Render the **Push Notifications** switch **disabled** (`onChanged: null`) with subtitle *"Not available yet — email & in-app reminders only"* in both `ParentSettingsPage` and `OnboardingPreferencesPage`.
   - Change `OnboardingPreferencesController` defaults to `pushNotifications = false`, `smsNotifications = false` (`onboarding_controller.dart:55-56`); hide or disable the SMS switch until an SMS alert workflow exists.
2. **Race-free preference controller (`parent_settings_page.dart` & Web `ParentPortal.tsx`):**
   - Replace whole-snapshot optimistic revert with a **per-parent serialized mutation queue** (or `PATCH /api/parent/notifications/settings` with only changed keys once backend adds PATCH — `SHR05-GAP-02`).
   - Track a monotonically increasing local `editRevision`: a failed request rolls back **only if no newer edit has been queued**; otherwise the queued latest snapshot is sent next.
   - Surface `GET` failures explicitly (inline `ErrorState` + Retry) instead of silently showing defaults (`ParentPortal.tsx:349`).
3. **Derived in-app Reminder Center (MVP — no new backend required):**
   - Build a read-only `ReminderCenterProvider` aggregating **real** existing endpoints for the active role:
     - Student: today's schedule tasks (`GET /api/schedule/progress/today`), upcoming/scheduled diagnostics (`/api/diagnostic-test/student/{child_id}`), Concept Walls / daily chat cap (`/api/hermes/progress`, `/api/hermes/entitlements`), homework join-code hint, subscription expiry (`/api/payment/subscription/{uid}`).
     - Parent: child's scheduled tests & missed-day streak (`/api/parent/dashboard/{child_id}`), unread weekly briefing availability (`/api/parent/reports/weekly/{child_id}`), subscription expiry.
   - Each reminder card deep-links to its canonical screen (`STU-21`, `PAR-17`). Show an honest `EmptyState` ("You're all caught up") when zero items exist — **never** fabricate unread counts or badges.
   - Clearly label this surface "Reminders" (pull-based), not "Push notifications".
4. **Optional plugins (owner approval required — do not add unilaterally):**
   - `flutter_local_notifications` (+ timezone initialization) only if the owner approves on-device study reminders scheduled from the student's real `schedules` doc; cancel/reschedule on logout or role switch.
   - `firebase_messaging` **only** after FCM backend scope (`GAP-051`/`GAP-09`) is explicitly approved and implemented.
5. **Email schedule UI (`PAR-13`):**
   - Validate email format client-side; show `delivery_status` verbatim (`configuration_required` warning when SMTP is off); do not promise "You will receive weekly emails" until the backend dispatcher ships.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Fix preference API semantics (`SHR05-GAP-02`/`04`, `PAR03-GAP-02`):** Add `except HTTPException: raise` in `GET /api/parent/notifications/settings`; add `PATCH /api/parent/notifications/settings` (partial update + `updated_at`) or transactional merge; validate `EmailScheduleRequest.email` with `EmailStr` (or regex validator, no new dep required) and require `day_of_week` for weekly; reject `push_notifications=true` consistently in onboarding; add `(parent_id, child_id, frequency)` index | `403` stays `403`; partial updates cannot clobber other toggles; onboarding matches `GAP-051` | `PAR-19` Wave 0 Step 0.6 |
| 2 | **Build the notification/email dispatcher (`SHR05-GAP-01`, `PAR13-GAP-01`):** Implement a scheduled job (cron/Cloud Scheduler → authenticated FastAPI task endpoint) that reads `report_schedules` + `notification_settings`, respects `quiet_hours_*` (IST) and `superseded=false`, sends via `delivery_service.build_email_provider()`, and logs real send/failure rows to `delivery_logs` | Enabled weekly/daily reports and alerts actually send when SMTP is configured — or UI labels them clearly as in-app-only until deployed | Step 1; SMTP env (`GAP-12`) |
| 3 | **Fix Flutter & Web toggle controllers (`SHR05-GAP-02`):** Serialize/patch toggle updates with revision guard; disable Push switch in Flutter Settings & Onboarding; surface load errors honestly | Rapid 5-toggle flips persist exact final state after refresh | Step 1 |
| 4 | **Implement derived Reminder Center (Student & Parent):** Aggregate real schedule/test/Hermes/subscription APIs into a reminder list with deep links and genuine empty state | Students & parents see real actionable reminders without FCM or fake inbox rows | `SHR-03`, `SHR-04` |
| 5 | **(Optional, post-approval) Local notifications:** Add `flutter_local_notifications` to schedule on-device study reminders from real schedule days; cancel on logout | Local reminders fire at configured IST times without server push | Owner plugin approval |
| 6 | **(Post-MVP / separate approval) Unified inbox, FCM & SuperAdmin alerts:** Resolve `GAP-01` before reusing `/api/v1/messages`; add FCM token registry + dispatcher for `GAP-051`; implement `ADM-15` alerts/broadcasts if approved | Real push/inbox/broadcasts with RBAC & consent | `GAP-01`, `GAP-09`, `ADM-21` §K.1 |
| 7 | **Run notification test matrix (§J):** Toggle race tests, dispatcher quiet-hours/idempotency tests, derived reminder deep-link tests, and real Chrome/Android verification | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR05-T01` | Wrong-parent `GET /api/parent/notifications/settings` | Backend API | Returns `403` (not `500` `SHR05-GAP-04`); unauthenticated returns `401` |
| `SHR05-T02` | Rapid multi-toggle updates (5 flips in <1s) | Flutter widget + Web DOM + staging | Final persisted document matches exact UI state after refresh; no stale-response revert (`SHR05-GAP-02`) |
| `SHR05-T03` | Push toggle & onboarding defaults | Flutter widget + Backend API | Push switch is disabled in Settings & Onboarding; onboarding defaults `push=false`, `sms=false`; direct API `push=true` → `422` everywhere |
| `SHR05-T04` | Toggle network failure mid-queue | Flutter unit | Failed request shows inline error; queued newer edits still reach server; no silent `catch(() => null)` defaults |
| `SHR05-T05` | Email schedule validation & supersede | Backend API | Invalid email → `422`; re-scheduling same `(parent, child, frequency)` supersedes old row (1 active row); SMTP missing → `delivery_status="configuration_required"` |
| `SHR05-T06` | Scheduled report dispatcher | Staging cron + test SMTP | With SMTP configured, due schedule sends real weekly/daily report, respects `quiet_hours_start/end` (IST), skips `superseded`/`disabled`, and writes `delivery_logs` success/failure |
| `SHR05-T07` | Derived Student Reminder Center | Flutter widget + staging | Shows real scheduled test, today's plan task, and Concept Wall when present; tapping navigates to exact screen; zero items → honest empty state |
| `SHR05-T08` | Derived Parent Reminder Center | Flutter widget + staging | Shows real missed-day/test/subscription-expiry items for selected child only; switching child updates reminders without leakage |
| `SHR05-T09` | `/api/v1/messages` scope guard | Architecture/contract check | Flutter MVP makes **zero** calls to `/api/v1/messages` or `/api/v1/simulated-calls` until `GAP-01` is resolved |
| `SHR05-T10` | Logout & multi-role device switch | Flutter widget | Student logout clears any scheduled local reminders for that student; Parent session remains intact |
| `SHR05-T11` | Missing Firestore index check | Staging logs | `report_schedules` compound query executes with zero `FAILED_PRECONDITION` errors |
| `SHR05-T12` | No fabricated notification badges | UI audit | No unread badge or push-permission prompt appears unless backed by real persisted unread data / approved FCM |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR05-GAP-01` (P1 — 9 notification toggles and email report schedules have no dispatcher or scheduler):**
   - **Evidence:** `parent_dashboard_service.py:386-422` and `parent_dashboard_router.py:148-258` write `notification_settings`, `report_schedules`, and `delivery_logs`, but grep across `Backend/` finds **zero** readers of `notification_settings` outside `get_notification_settings` and **no cron/background job** sending scheduled reports. `delivery_service.py` is used only for OTP/reset codes.
   - **Impact:** Parents can enable "Missed Days Alert", "Test Completion", or "Weekly Email Report" and never receive anything.
   - **Required fix:** Step 2 (dispatcher) + honest UI labels until deployed.

2. **`SHR05-GAP-02` (P1 — Full-document overwrite + unserialized optimistic toggles clobber rapid changes; Push enabled in Flutter onboarding & settings):**
   - **Evidence:** `parent_dashboard_service.py:413-415` overwrites the entire `notification_settings` doc; `parent_settings_page.dart:225-280` and `ParentPortal.tsx:530-546` send full snapshots and revert to stale snapshots on failure. `onboarding_controller.dart:56` defaults `pushNotifications = true`, `onboarding_preferences_page.dart:136-139` enables the switch, `preferences_models.py:56-64` defaults `push/sms=True` and accepts `push=true`, and `parent_settings_page.dart:610-617` leaves Push `onChanged` active (`PAR03-GAP-02`, `PAR03-GAP-04`, `STU19-GAP-03`).
   - **Required fix:** Steps 1 & 3.

3. **`SHR05-GAP-03` (P1 — `/api/v1/messages` & simulated calls unusable with app JWTs and lack producers):**
   - **Evidence:** `communication_router.py` uses `core/security.get_current_principal` (Firebase ID tokens when `TESTING_MODE=false`, `GAP-01`); no student/parent workflow writes `Message` records (`STU19-GAP-01`/`02`).
   - **Required fix:** Keep out of Flutter MVP; build derived reminders (Step 4) until `GAP-01` is resolved.

4. **`SHR05-GAP-04` (P2 — `GET /notifications/settings` converts `403` → `500`; unvalidated schedule email & missing index):**
   - **Evidence:** `parent_dashboard_router.py:277-282` catches `HTTPException` in `except Exception`; `parent_models.py:106` declares `email: str` (no format validation); `firestore.indexes.json` lacks `(parent_id, child_id, frequency)` (`PAR13-GAP-01`/`03`).
   - **Required fix:** Step 1.

5. **`SHR05-GAP-05` (P2/P3 — SuperAdmin announcements & operational alerts unimplemented):**
   - **Evidence:** Tracked in `ADM15-GAP-01`–`06` (`ADM-15`); no admin broadcast or payment/AI outage alert channel exists.
   - **Required fix:** Step 6 (post-MVP unless P2 approved).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Ship **in-app derived reminders + transactional OTP email** as the MVP notification scope (zero new infrastructure), and add the email dispatcher (Step 2) before advertising weekly email reports.
- **Recommendation:** Consolidate `parents/{pid}/preferences/settings` and `notification_settings/{pid}` behind one preference service (keeping both read paths for backward compatibility) so `email_notifications` and quiet hours cannot drift.
- **Assumption:** `GAP-051` remains in force — push notifications are out of scope unless the owner explicitly reverses that product decision and approves `firebase_messaging` + backend token storage.
- **Recommendation:** Use IST (`Asia/Calcutta`) consistently for quiet hours and weekly-report scheduling, matching the Parent briefing window rules (`PAR-08`).
