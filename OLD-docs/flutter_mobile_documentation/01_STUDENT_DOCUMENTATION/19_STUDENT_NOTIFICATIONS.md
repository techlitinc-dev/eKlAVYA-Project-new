# Student Module — Notifications (In-App Reminders, Message Inbox & Notification Preferences)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Notifications (Derived Study/Test Reminders, `/api/v1` Message Inbox Contract, Notification Preferences & Push Scope) |
| **Persona** | Student (primary); Parent (notification toggles & email report schedules — cross-ref `PAR-13`); SuperAdmin (announcements — not implemented, `ADM-15`) |
| **Module ID** | `STU-19` |
| **Priority** | **P2** (no student inbox/reminder persistence or preferences; **P1** auth mismatch if `/api/v1/messages` is reused with app JWTs `STU19-GAP-01`; **P1** zero production student message producers `STU19-GAP-02`; **P1** dead notification toggles & enabled onboarding Push switch contradicting GAP-051 `STU19-GAP-03`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md` — custom HS256 JWTs), `STU-02` (Dashboard reminders), `STU-09` (scheduled diagnostic tests), `STU-15` (study plan days), `STU-16` (Concept Wall / streak / daily cap), `STU-18` (payment status), `PAR-13` (Parent notification settings & email schedules) |
| **Current implementation status** | **Push (FCM):** **NOT IMPLEMENTED on any platform — explicitly out of scope** (`requirements.md:575`, GAP-051) · **Student In-App Inbox UI:** **NOT IMPLEMENTED** in Flutter or React web · **Backend `/api/v1/messages*`:** Exists, but **verifies Firebase ID tokens instead of the app's custom HS256 JWTs when `TESTING_MODE=false` (`401` for app sessions)** (`STU19-GAP-01`) and **no production student workflow writes a `Message`** (only `seed.py` and simulated-call history) (`STU19-GAP-02`) · **Notification Preferences:** Parent-only storage with **no alert dispatcher reading the 9 toggles** (`STU19-GAP-03`); **Student preferences:** Not implemented · **What students actually have:** **Pull-based on-screen cards** derived from existing API reads (Today's Study Plan, Upcoming Tests, Daily Dose, Streak/XP, Homework) |
| **Source files analysed** | `requirements.md` (line 575), `Backend/routers/{communication_router,parent_router,parent_dashboard_router,preferences_router,superadmin_router}.py`, `Backend/models/{communication,parent_models,preferences_models}.py`, `Backend/services/{simulated_call_service,preferences_service,parent_dashboard_service,delivery_service}.py`, `Backend/core/security.py`, `Backend/middleware/testing_auth.py`, `Backend/repositories/firestore.py`, `Backend/seed.py`, `Android_App/pubspec.yaml`, `Android_App/lib/features/onboarding/presentation/pages/onboarding_preferences_page.dart`, `Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart`, `Android_App/lib/features/child/presentation/pages/child_shell_page.dart`, `Frontend_Website/src/components/AppShell.tsx` |

---

## B. Module Purpose

- **Why it exists:** Students need timely, non-intrusive prompts for **upcoming diagnostic tests**, **today's study-plan topics**, **Daily Dose practice**, **Concept Wall remediation**, **streak continuity**, and **newly graded results / homework**, plus control over reminder timing and quiet hours.
- **Verified product scope boundary (do not violate):**
  - `requirements.md:575` explicitly classifies **Push notifications (FCM)** as *"Mentioned in preferences step; not implemented on any platform."*
  - GAP-051 (`parent_dashboard_router.py:299-309`) states *"push notifications are out of scope for the supported product"* and rejects `push_notifications: true` with `422`.
  - Therefore, **do not add FCM / background push** without explicit owner approval to change product scope. The achievable near-term scope is **in-app notification center + derived reminders + opt-in on-device local reminders** (with owner approval).
- **Who uses it:** Authenticated students (Free and Premium).
- **Expected outcome:** Students have a single, honest notification surface showing real actionable items (never fabricated alerts), can mark items read, and can configure reminder preferences that actually take effect.

---

## C. Existing Application Analysis

### C.1 What Exists Today for Students (Pull-Based Derived Reminders Only)
There is **no Student notification inbox, bell icon, unread badge, or notification service** in `Android_App/lib/` or `Frontend_Website/src/components/AppShell.tsx`. What students see today are **on-screen widgets computed from live API responses**:
- **Scheduled Diagnostic Tests:** Parent-scheduled tests fetched from the diagnostic-test APIs (`STU-09`) appear as cards/badges on `ChildDashboardPage` and `ChildTestsHubPage`.
- **Today's Study Plan:** Active schedule day matching `today` (`STU-15`, `/api/schedule/progress/today`).
- **Daily Dose & Streak/XP:** `/api/targets/daily-dose*` (`STU-08`) and `/api/hermes/today`, `/api/hermes/gamification` (`STU-16`).
- **Concept Wall:** `locked_topics` from `/api/hermes/progress` (`STU-16`) shown only when the student opens Hermes Mentor.
- **Homework:** Join-code entry (`/child/homework/join`, `STU-08`) — students must already know the code; no inbound assignment notification is generated when a SuperAdmin creates an assignment.

### C.2 Backend `/api/v1` Message Inbox & Simulated Calls (`communication_router.py`)
Registered under `/api/v1` (`main.py:218`, `API_V1_PREFIX` default `/api/v1`):
- **`GET /api/v1/messages`** (`lines 217-233`): Query `unread: Optional[bool]`, `limit`, `cursor` → `Page[MessageOut]` (`{items: [...], next_cursor}`), sorted newest-first in Python (`simulated_call_service.py:594-600`).
- **`POST /api/v1/messages/{message_id}/read`** (`lines 236-246`): Owner-only, idempotent read marking (`read: true`, `read_at`).
- **`GET /api/v1/me/simulated-calls`** + `accept` / `dismiss` / `playback-started` / `complete` (`lines 144-215`): In-app audio announcement deliveries (`simulated_call_service.py`). Dismissing/completing writes a `MessageKind.call_history` `Message` (`lines 418-445`).
- **`POST /api/v1/simulated-calls`** (`lines 45-97`): Sender role must be `"teacher"` or `"admin"` (`simulated_call_service.py:184-198`); enforces recipient relationship, quiet hours (`communication_preferences`), and content-hash dedupe.
- **Confirmed P1 auth & role mismatch (`STU19-GAP-01`):**
  - `/api/v1/*` uses `core/security.get_current_principal` (`core/security.py:87-99`). When `TESTING_MODE=false`, `get_principal_from_token` (`lines 63-84`) calls **Firebase Admin `verify_id_token`**.
  - The React web and Flutter apps authenticate with **custom HS256 backend JWTs** issued by `services/token_service.py` and verified everywhere else via `middleware/testing_auth.get_verified_principal`.
  - **Impact:** The app's own `Authorization: Bearer <token>` fails with **`401 Invalid or expired token`** on `/api/v1/messages` in production.
  - Additionally, `core/security.ROLES = ("student", "teacher", "parent", "admin")` does **not** include `"superadmin"` (coerced to `"student"` at line 82), and `create_call` rejects `"superadmin"` — so eKLAVYA SuperAdmins cannot send simulated calls or announcements through this API.
- **Confirmed P1 zero production producers (`STU19-GAP-02`):**
  - `MessageKind.announcement` and `MessageKind.system` are written **only in `Backend/seed.py:380-400`** (dev seed fixtures).
  - No live endpoint (test scheduling, grading/analytics completion, homework assignment, Concept Wall lock, payment verification, study-plan reminder) ever writes to the `messages` collection.
  - No portal UI calls `POST /api/v1/simulated-calls`.

### C.3 Notification Preferences & Delivery Channels
- **Parent Dashboard Notification Settings (`GET/PUT /api/parent/notifications/settings`, `parent_dashboard_router.py:261-323`):**
  - Stores 9 booleans (`missed_days_alert`, `daily_summary`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `email_notifications`, `push_notifications`) in `parent_models.NotificationSettings`.
  - Rejects `push_notifications: true` with `422` (GAP-051).
  - **Confirmed P1 (`STU19-GAP-03`):** No backend service, cron, or event handler ever reads `missed_days_alert`, `test_completion`, `low_performance_alert`, etc. to send an alert — toggles are stored but never acted on.
- **Parent v1 Communication Preferences (`GET/PUT /api/v1/parent/communication-preferences`, `parent_router.py:83-107`):**
  - Stores `quiet_hours_enabled` (default `true`), `quiet_hours_start` (`21`), `quiet_hours_end` (`7`), `max_calls_per_day` (`5`), `allow_ai_calls` (`true`) in `communication_preferences`.
  - Only consumed by `simulated_call_service.create_call` quiet-hours validation (`lines 266-285`); also uses the incompatible `/api/v1` auth (`STU19-GAP-01`).
- **Onboarding Preferences (`POST/GET/PUT /api/onboarding/preferences`, `preferences_router.py`, `preferences_service.py`):**
  - Stores `language` (`en|hi|mr`), `email_notifications`, `sms_notifications`, `push_notifications`, `teaching_involvement` at `parents/{pid}/preferences/settings`.
  - **Confirmed P1 contradiction (`STU19-GAP-03`):** Unlike `PUT /api/parent/notifications/settings`, `POST /api/onboarding/preferences` **accepts and stores `push_notifications: true`**, and Flutter's `OnboardingPreferencesPage` (`onboarding_preferences_page.dart:136-139`) renders an **enabled** `Push notifications` switch (*"Concept Wall & streak alerts in-app"*), while `ParentSettingsPage` (`parent_settings_page.dart:610-617`) correctly disables it. Neither push nor in-app Concept Wall/streak alerts are ever sent. `sms_notifications` is also stored without any student/parent SMS alert workflow.
- **Email Delivery (`delivery_service.py`, GAP-023/GAP-051):**
  - SMTP email (`SMTP_HOST`, `SMTP_PORT=465`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_FROM`) is implemented for **Parent scheduled reports** (`POST /api/parent/reports/email-schedule` reports `scheduled` only when SMTP is configured, else `configuration_required`). No student email notifications exist.
- **Flutter dependencies (`Android_App/pubspec.yaml:30-48`):**
  - Contains **neither `firebase_messaging` nor `flutter_local_notifications`**. No background push or local scheduled notifications exist on device.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Upcoming Test Reminders (On-Screen) | Show parent-scheduled diagnostic tests on Dashboard / Tests Hub | Open Dashboard or Tests tab | Real scheduled tests with date/time; overdue/completed states accurate | Partially implemented (pull-based) | Diagnostic-test student list APIs (`STU-09`) | Student self | No notification inbox entry or reminder badge count; not persisted as notifications |
| Today's Study Plan Reminder | Show today's topics & progress on Dashboard | Open Dashboard / Schedule | Real active-plan tasks for today | Partially implemented (pull-based) | `GET /api/schedule/progress/today`, active schedule (`STU-15`) | Student self | Empty outside 14-day rolling window (`STU15-GAP-08`); no notification record |
| Daily Dose & Streak Indicator | Show Daily Dose progress and streak flame | View Dashboard | Real solved/total count & streak | Fully implemented (pull-based) | `/api/targets/daily-dose*`, `/api/hermes/today` | Student self | No streak-saver alert if student hasn't practiced by evening |
| Concept Wall Alert | Notify student when 3 consecutive quiz failures lock a topic | Take mastery quiz | Immediate post-quiz banner + persistent alert until cleared | Partially implemented | `/api/hermes/quiz/submit`, `/api/hermes/progress` (`STU-16`) | Student self | Visible only inside Hermes Mentor; no Dashboard/inbox alert |
| In-App Message Inbox (`/api/v1/messages`) | List announcements/system/call messages & mark read | Open notification bell → list → tap item / mark read | Paginated real messages scoped to `recipient_id` | **Backend-only & incompatible auth (P1); no UI/producers** | `GET /api/v1/messages`, `POST /api/v1/messages/{id}/read` | Currently Firebase ID token (`core/security.py`) — rejects app JWTs | `401` with app JWTs (`STU19-GAP-01`); zero production producers (`STU19-GAP-02`); no deep-link field or unread-count endpoint (`STU19-GAP-04`) |
| Simulated Call Deliveries | Receive/accept/dismiss/play teacher/admin audio announcements | Open incoming call sheet → accept/dismiss | State machine + call-history message | Backend-only; unused by portals | `/api/v1/me/simulated-calls*` | Recipient only; sender `teacher`/`admin` | SuperAdmin role rejected (`STU19-GAP-01`); no sender or receiver UI |
| Student Notification Preferences | Configure daily study reminder time, test reminders, streak-saver, quiet hours | Open Settings → Notifications → toggle/save | Persisted per student and honored by reminder engine | **Not implemented** | None for students | Student self | Only parent preferences exist (`STU19-GAP-05`) |
| On-Device Local Study Reminder | Opt-in daily local notification at chosen study time | Enable reminder & pick time in Settings | Local notification fires at scheduled time even if app closed | **Not implemented** | Local device only (`flutter_local_notifications` not in `pubspec.yaml`) | OS notification permission | No plugin or scheduler (`STU19-GAP-05`) |
| Push Notifications (FCM) | Remote push for tests, results, Concept Wall, parent nudges | — | — | **NOT IMPLEMENTED — out of scope** | None | — | Explicitly excluded (`requirements.md:575`, GAP-051); onboarding toggle misleadingly enabled (`STU19-GAP-03`) |
| Parent Notification Toggles & Email Reports | Parent configures 9 alert flags & weekly/daily email schedule | Parent Settings / Onboarding | Stored preferences actually drive alerts | **Stored only — no alert dispatcher (P1)** | `/api/parent/notifications/settings`, `/api/parent/reports/email-schedule` | Parent self | 9 toggles never read by any dispatcher (`STU19-GAP-03`); SMTP required for email; details in `PAR-13` |

---

## E. Screen-by-Screen Documentation

> **Guidance:** Sections E.1–E.3 specify **(a)** what exists today (derived reminder cards) and **(b)** the recommended **In-App Notification Center** design if the owner approves adding student notifications. Any new endpoint paths in E.2/E.3 are explicitly marked **PROPOSED — NOT IMPLEMENTED** (or reuse `/api/v1/messages` **only after** fixing its auth mismatch `STU19-GAP-01`).

### E.1 Existing Derived Reminder Surfaces (`ChildDashboardPage` & `ChildShellPage`)
1. **Screen name & purpose:** Surface time-sensitive study obligations on the Dashboard without claiming a push/inbox system exists.
2. **Entry point:** `/child/dashboard` (default tab after student login).
3. **Navigation destinations:**
   - Scheduled test card → `/child/tests/instructions?testId=<id>` (`STU-09`).
   - Today's plan card → `/child/schedule` (`STU-15`).
   - Daily Dose card → Daily Dose runner (`STU-08`).
   - Concept Wall card (proposed on Dashboard) → `/child/mentor` (`STU-16`).
4. **UI layout:** Existing Light Lavender glass cards for Today's Study Plan, Upcoming Tests, Daily Dose, and Streak. Do **not** add a fake bell icon with a hardcoded red dot.
5. **Loading / empty / error states:** Each card already handles its own provider loading, empty (e.g., *"No upcoming tests"*), and error states (`STU-02`).
6. **API calls triggered:** Existing dashboard providers only (no notification endpoint).
7. **Permissions:** Student JWT.

### E.2 Recommended `NotificationCenterPage` (Proposed — `/child/notifications`)
1. **Screen name & purpose:** Unified, student-scoped inbox combining **system-generated event notifications** (once `STU19-GAP-02` producers exist) and **derived actionable reminders** (tests due today, Concept Wall, uncompleted Daily Dose).
2. **Entry point:** Bell icon in `ChildDashboardPage` / `ChildShellPage` app bar with **real** unread count badge (hidden when `0`), plus `More` → `Notifications`.
3. **Navigation destinations (deep links per item):**
   - `test_scheduled` / `test_reminder` → `/child/tests/instructions?testId={entityId}`.
   - `results_ready` → `/child/results?analyticsId={entityId}` (`STU-11`).
   - `concept_wall_locked` → `/child/mentor?topicId={entityId}` (`STU-16`).
   - `study_plan_reminder` → `/child/schedule` (`STU-15`).
   - `homework_assigned` → `/child/homework/join?code={entityId}` (`STU-08`).
   - `subscription_expiring` → `/child/subscription` (`STU-18`).
4. **UI layout (Light Lavender Luxury):**
   - Filter chips: `All` | `Unread` | `Tests` | `Study Plan` | `Alerts`.
   - Grouped sections: `Today`, `Earlier this week`, `Older`.
   - Notification tile: leading icon in soft lavender circle, bold title (if unread), 2-line body preview, relative timestamp (`2h ago`), trailing unread dot + overflow (`Mark as read`, `Dismiss`).
   - Top-right `Mark all as read` text button (visible only when unread > 0).
5. **Header & app bar:** `AppBar(title: Text('Notifications'), actions: [Mark all read, Settings icon → Notification Preferences])`.
6. **Buttons & actions:**
   - Tap tile → mark read (idempotent) + navigate to `deepLink`.
   - `Mark all as read` → batch update with optimistic UI + rollback on failure.
7. **Forms & validation:** None on list screen.
8. **Loading state:** `SkeletonLoader` list tiles on initial load; pull-to-refresh supported.
9. **Empty state:** Soft lavender bell illustration + *"You're all caught up! Test reminders, results, and study nudges will appear here."*
10. **Error state:**
    - `401` → session refresh/re-login (`STU-01`).
    - Network/server error → `ErrorState('Could not load notifications', onRetry)` — never show fake seed notifications.
11. **Success state:** Unread badge decrements immediately and stays in sync after refresh/re-login.
12. **Responsive behaviour:** Phone: full-screen list; Tablet (≥900 dp): two-pane (notification list 40% | selected item detail + CTA 60%).
13. **Accessibility requirements:** Unread state announced (`"Unread: Diagnostic test tomorrow at 10 AM"`); ≥48 dp tiles; swipe actions have button alternatives.
14. **API calls triggered:**
    - If adapting `/api/v1`: `GET /api/v1/messages?unread=&limit=20&cursor=` and `POST /api/v1/messages/{message_id}/read` — **requires fixing `STU19-GAP-01` (JWT auth) & `STU19-GAP-02` (producers) first**.
    - Or a dedicated `/api/notifications*` router under `middleware.testing_auth.get_verified_principal` (**PROPOSED — NOT IMPLEMENTED**).
15. **Data displayed:** `MessageOut` (`id`, `kind`, `title`, `body`, `read`, `read_at`, `created_at`) — **requires adding `deep_link` / `entity_type` / `entity_id`** (`STU19-GAP-04`).
16. **Permission requirements:** Authenticated Student JWT; `recipient_id` always enforced from verified token (never client-supplied).

### E.3 Recommended `NotificationPreferencesPage` (Student Settings → Notifications)
1. **Screen name & purpose:** Let students control which reminders they receive and when (quiet hours / daily study reminder).
2. **Entry point:** `NotificationCenterPage` settings icon, or `Profile & Settings` (`STU-03`) → `Notifications`.
3. **UI layout & controls:**
   - Toggles: `Upcoming test reminders`, `Study plan daily nudge`, `Streak-saver reminder`, `Concept Wall alerts`, `Results & homework alerts`.
   - `Daily study reminder time` (`TimePicker`, e.g. `18:00`).
   - `Quiet hours` (`Switch` + start/end `TimePicker`, default `21:00 – 07:00`).
   - **Push Notifications (FCM):** Do **not** show an enabled switch while GAP-051 excludes push; if shown for transparency, keep it disabled with *"Push notifications are not available yet."*
4. **Validation:** Quiet-hours start/end in `0..23`; reminder time required when daily nudge enabled.
5. **Loading / error / success:** Optimistic switch with rollback + error snackbar on failure (pattern used in `parent_settings_page.dart:233-280`); success snackbar *"Notification preferences saved"*.
6. **API calls triggered:** **PROPOSED — NOT IMPLEMENTED:** `GET/PUT /api/student/notification-preferences` (must use `get_verified_principal`, not `/api/v1` Firebase-ID-token auth).
7. **Permissions:** Student JWT (own preferences only).

### E.4 Current vs. Required Notification Architecture

```mermaid
flowchart LR
    subgraph Current["CURRENT (Verified in Source)"]
        A1["Test / Schedule / Hermes APIs"] -->|Pull on screen open| B1["Dashboard Cards<br/>(no inbox, no badge, no push)"]
        A2["seed.py only"] --> C1["messages collection<br/>(announcement / system)"]
        A3["Simulated calls<br/>(no portal UI)"] --> C1
        C1 --> D1["/api/v1/messages<br/>Firebase verify_id_token<br/>-> 401 with app JWT!"]
        D1 -.->|No UI| E1["No Student Inbox"]
        F1["9 Parent toggles +<br/>Onboarding Push switch"] --> G1["Stored in Firestore<br/>(never dispatched)"]
    end
    subgraph Target["RECOMMENDED TARGET (After Approval)"]
        H1["Test scheduled / graded<br/>Homework / Wall / Payment"] -->|Event producers| H2["Notification Service<br/>(custom HS256 JWT auth)"]
        H2 --> H3["notifications collection<br/>+ deep_link + read_at"]
        H3 --> H4["Flutter NotificationCenterPage<br/>+ real unread badge"]
        H5["Student Preferences<br/>(quiet hours, reminder time)"] --> H2
        H5 --> H6["Optional local reminder<br/>(on-device, opt-in)"]
    end
```

---

## F. API Documentation

### F.1 Existing Backend Endpoints Related to Notifications

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Used by Student Flutter? | Notes / gaps |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/v1/messages` | `get_current_principal` — **`TESTING_MODE=true`: `X-User-Id`/`X-User-Role` headers; `false`: Firebase ID token** (`401` with app JWT!) | Query: `unread?` (`bool`), `limit`, `cursor` | `200` → `Page[MessageOut] { items: [...], next_cursor }` | `401`, `422` | **No** | Auth mismatch (`STU19-GAP-01`); no producers (`STU19-GAP-02`); in-memory sort/pagination (`STU19-GAP-04`) |
| `POST` | `/api/v1/messages/{message_id}/read` | Same as above (owner only) | Path: `message_id` | `200` → `MessageOut` (`read: true`, `read_at`) | `401`, `403`/`404` (not owner) | **No** | Idempotent; no mark-all-read |
| `GET` | `/api/v1/me/simulated-calls` | Same as above (recipient only) | `limit`, `cursor` | `200` → `Page[MyDeliveryOut]` | `401`, `422` | **No** | Simulated audio calls only |
| `POST` | `/api/v1/me/simulated-calls/{delivery_id}/{action}` | Recipient only | `action`: `accept`, `dismiss`, `playback-started`, `complete` | `200` → `DeliveryOut` | `401`, `404`, `409` (invalid transition) | **No** | `dismiss`/`complete` write `call_history` message |
| `POST` | `/api/v1/simulated-calls` | `teacher` or `admin` only (**`superadmin` rejected**) | `CallCreate { recipient_ids[], title, transcript, sender_type, ... }` | `201` (or `200` dedup) → `CallOut` | `401`, `403`, `422` (quiet hours / unknown recipients), `429` (rate limit) | **No** | No portal UI calls it |
| `GET` / `PUT` | `/api/v1/parent/communication-preferences` | Parent (Firebase ID token in prod) | `PrefsUpdate { quiet_hours_enabled?, quiet_hours_start?, quiet_hours_end?, max_calls_per_day?, allow_ai_calls? }` | `200` → `PrefsOut` | `401`, `403`, `422` | **No** (Parent `PAR-13`) | Only gates simulated calls; incompatible prod auth |
| `GET` / `PUT` | `/api/parent/notifications/settings` | Custom JWT — **Parent self** | `NotificationSettings` (9 bool flags + `parent_id`) | `200` → `NotificationSettings` | `401`, `403`, **`422` if `push_notifications=true`** (GAP-051) | **No** (Parent `PAR-13`) | Stored but never dispatched (`STU19-GAP-03`) |
| `POST` / `GET` / `PUT` | `/api/onboarding/preferences` | Custom JWT — **Parent self** (`?parent_id=` must match token) | `PreferencesRequest { language: en\|hi\|mr, email_notifications, sms_notifications, push_notifications, teaching_involvement }` | `201` / `200` → `PreferencesResponse` | `400`, `401`, `403`, `404`, `500` | **No** (Parent onboarding) | Accepts `push_notifications: true` without rejection (`STU19-GAP-03`) |
| `POST` | `/api/parent/reports/email-schedule` | Custom JWT — Parent self + child ownership | `EmailScheduleRequest` | `201` → `{ schedule_id, delivery_status: scheduled\|configuration_required\|disabled, ... }` | `401`, `403`, `422` | **No** (Parent `PAR-13`) | SMTP-backed (`delivery_service.py`) |
| — | **Student notification endpoints** | — | — | **NOT IMPLEMENTED** | — | — | Any `/api/notifications*` or `/api/student/notification-preferences` is **PROPOSED** |

### F.2 Actual `MessageOut` Schema (`Backend/models/communication.py:191-202`)

```json
{
  "id": "msg_01JEXAMPLE",
  "recipient_id": "child_123",
  "sender_id": "admin_1",
  "kind": "announcement",
  "title": "Scheduled maintenance",
  "body": "eKLAVYA will undergo maintenance tonight from 11 PM to 12 AM.",
  "call_id": null,
  "delivery_id": null,
  "read": false,
  "read_at": null,
  "created_at": "2026-12-15T10:00:00Z"
}
```

`kind` enum (`MessageKind`, lines 76-80): `call_delivery` | `call_history` | `announcement` | `system`.
`Page[MessageOut]` envelope: `{ "items": [MessageOut, ...], "next_cursor": "..." | null }`.

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK reads/writes; all access is via FastAPI.
- **Collections:**

| Collection | Document ID | Fields | Producer / consumer today | Known issues |
|---|---|---|---|---|
| `messages` (`Message.__collection__`) | `msg_<...>` (`Message.new("msg", ...)`) | `id`, `recipient_id`, `sender_id?`, `kind`, `title`, `body`, `call_id?`, `delivery_id?`, `read` (default `false`), `read_at?`, `created_at` | Written by `seed.py` (`announcement`, `system`) and `simulated_call_service._ensure_call_history_message` (`call_history`) | No live student event producers (`STU19-GAP-02`); no `deep_link`/`entity_id` (`STU19-GAP-04`); full scan + Python sort/paginate (`STU19-GAP-04`) |
| `simulated_calls` | `call_<...>` | `sender_id`, `sender_type`, `recipient_ids[]`, `title`, `subject?`, `transcript`, `speech_asset_id?`, syllabus context, `content_hash`, `status`, `quiet_hours_deferred`, `created_by`, timestamps | `POST /api/v1/simulated-calls` (unused by portals) | `superadmin` role rejected (`STU19-GAP-01`) |
| `call_deliveries` | `dlv_<...>` | `call_id`, `recipient_id`, `state`, `event_version`, `state_timestamps` | Simulated-call recipient actions | Unused by portals |
| `communication_preferences` | `commpref_<...>` | `user_id`, `quiet_hours_enabled`, `quiet_hours_start`, `quiet_hours_end`, `max_calls_per_day`, `allow_ai_calls` | `GET/PUT /api/v1/parent/communication-preferences`; read by `create_call` | Only gates simulated calls; `/api/v1` auth mismatch |
| `parents/{parent_id}/preferences/settings` | `settings` | `parent_id`, `language`, `email_notifications`, `sms_notifications`, `push_notifications`, `teaching_involvement`, `created_at`, `updated_at` | Onboarding wizard; read by `HermesAgentService.resolve_language` (`STU-16`) | Accepts unsupported `push_notifications: true` (`STU19-GAP-03`) |
| Parent notification settings (via `ParentDashboardService`) | Per `parent_id` | 9 alert booleans + `email_notifications` + `push_notifications` | `GET/PUT /api/parent/notifications/settings` | Never read by any alert dispatcher (`STU19-GAP-03`) |
| Parent email report schedules | Per parent+child+frequency | `parent_id`, `child_id`, `email`, `frequency`, `quiet_hours_*`, `delivery_status`, `superseded` | `POST /api/parent/reports/email-schedule` (`PAR-13`) | Requires SMTP env vars; not a student channel |

- **Indexes:** `FirestoreRepository.find` filters by equality (`recipient_id ==`, `read ==`) without `order_by`; sorting happens in Python (`simulated_call_service.py:600`). No composite indexes required, but scaling requires a `recipient_id + created_at` composite index and cursor-based Firestore queries (`STU19-GAP-04`).
- **Local device state:** No notification data or FCM tokens stored on device (no messaging plugin in `pubspec.yaml`).

---

## H. Flutter Implementation Specification (No Code)

- **Do not fake notifications:**
  - Never add a bell icon with hardcoded unread counts or seed-style placeholder announcements.
  - Until real producers exist, keep Dashboard reminder cards clearly labeled as *Today's Plan* / *Upcoming Tests* / *Daily Dose* (their current honest form).
- **If owner approves building the In-App Notification Center (`STU-19` implementation phase):**
  1. **Unify auth first (`STU19-GAP-01`):** Either update `core/security.get_principal_from_token` to verify the platform's HS256 JWTs via `token_service.verify_token` (mapping `student_id`/`parent_id`/`admin_id` and `superadmin` role), **or** expose student notification endpoints under `/api/notifications` using `middleware.testing_auth.get_verified_principal` (preferred to avoid destabilizing `/api/v1`). Do not weaken auth.
  2. **Add event producers (`STU19-GAP-02`):** Write student-scoped notifications (with `recipient_id`, `kind`, `title`, `body`, `deep_link`, `entity_id`, `created_at`, `read: false`) from:
     - Parent schedules a diagnostic test (`STU-09`).
     - Test analytics/grading completes (`STU-11`).
     - SuperAdmin assigns homework to the student (`STU-08`).
     - Concept Wall locks (`STU-16`).
     - Subscription activated / expiring soon (`STU-18`).
  3. **Fix preference honesty (`STU19-GAP-03`):**
     - Disable the `Push notifications` switch in `OnboardingPreferencesPage` (`onboarding_preferences_page.dart:136-139`) with subtitle *"Not available on this platform yet — use email notifications"* (matching `ParentSettingsPage` and GAP-051), and reject `push_notifications: true` in `PreferencesService.create_preferences`/`update_preferences`.
     - Either implement dispatchers for the parent alert toggles or label them accurately as report preferences until workers exist.
  4. **Flutter data & state:**
     - Create `features/notifications/` (`data/dtos/notification_dtos.dart`, `data/datasources/notification_remote_data_source.dart`, `data/repositories/notification_repository_impl.dart`, `presentation/controllers/notification_controller.dart`, `presentation/pages/notification_center_page.dart`).
     - Provide `unreadCountProvider` (polled on Dashboard resume / pull-to-refresh, or returned in dashboard bootstrap) — badge shows only real unread count.
     - Route `/child/notifications` and `/child/settings/notifications` under the Student guard.
     - Map each notification's `deep_link` to existing GoRouter routes (§E.2) and validate internal routes before navigating.
  5. **Optional on-device local study reminders (`STU19-GAP-05`, requires approval):**
     - Only if approved, add `flutter_local_notifications` (check version compatibility with `pubspec.yaml` SDK `^3.13.7`), request Android 13+ `POST_NOTIFICATIONS` permission at the moment the student enables a reminder (never on cold start), and schedule a daily local notification at the student's chosen study time, respecting quiet hours.
     - **Do not add `firebase_messaging`** unless the owner explicitly reverses the GAP-051 push exclusion.
  6. **Theme cleanup:** Replace remaining `Colors.white` / `Colors.white12` dark-theme styles in `parent_settings_page.dart` notification card (`lines 542, 603, 713`) with Light Lavender tokens.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Product decision:** Confirm scope — keep GAP-051 (no FCM push) and approve in-app Notification Center + student preferences (+ optional local reminders) | Clear, bounded scope with no unauthorized push work | Owner approval |
| 2 | **Immediate honesty fix (P1):** Disable `Push notifications` switch in `OnboardingPreferencesPage` and reject `push_notifications=true` in `POST/PUT /api/onboarding/preferences` (matching GAP-051) | Onboarding no longer sells a nonexistent push/in-app alert feature (`STU19-GAP-03`) | `STU-01` |
| 3 | **Backend auth (`STU19-GAP-01`):** Expose student notifications under `get_verified_principal` (or teach `core/security` to verify platform HS256 JWTs + `superadmin` role) | App Bearer tokens authenticate without `401`; role isolation preserved | `STU-01` |
| 4 | **Backend model & producers (`STU19-GAP-02/04`):** Add `deep_link`/`entity_type`/`entity_id` + `GET` unread count + `POST` mark-all-read; emit notifications on test scheduled, results ready, homework assigned, Concept Wall locked & subscription events | Real, navigable student notifications in Firestore | Step 3; `STU-08`–`STU-18` |
| 5 | **Backend preferences & dispatch (`STU19-GAP-03/05`):** Add student notification preferences (quiet hours, reminder toggles) and honor parent alert flags in real event dispatchers (or relabel unimplemented toggles) | Saved preferences actually control delivered notifications | Step 4 |
| 6 | **Backend query scale (`STU19-GAP-04`):** Query `notifications.where("recipient_id", "==", uid).order_by("created_at", descending=True).limit(...)` with cursor pagination + composite index | No full-user-table scans or Python in-memory pagination | Step 4 |
| 7 | **Flutter feature:** Create `features/notifications/` (DTOs, remote data source, repository, `NotificationController`, `NotificationCenterPage`, `NotificationPreferencesPage`) and register `/child/notifications` | Functional student inbox with real unread badge, deep links & pull-to-refresh | Steps 3–5 |
| 8 | **Optional local reminders (if approved):** Integrate `flutter_local_notifications` with runtime permission prompt & quiet-hours-aware daily study reminder | Opt-in daily study nudge works on-device without FCM | Step 5; owner approval |
| 9 | **Theme & a11y:** Light Lavender Luxury tiles, tablet two-pane layout, clean up `Colors.white` leftovers in `parent_settings_page.dart`, semantic unread announcements | Consistent visual quality across phone & tablet | Phase 5 theme |
| 10 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 2–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Fresh student account with zero notifications opens Notification Center | **Empty state** | Honest *"You're all caught up"* state; no seed/demo announcements; unread badge hidden (`STU19-GAP-02`) |
| Parent schedules a diagnostic test for Child A | **Producer E2E (once implemented)** | Child A receives a `test_scheduled` notification; tapping it opens `/child/tests/instructions?testId=...`; Child B receives nothing |
| Student fails 3 consecutive mastery quizzes on Topic A | **Concept Wall alert** | Notification appears in inbox and on Dashboard; deep-links to locked topic in Hermes (`STU-16`) |
| Authenticated app session (HS256 JWT) calls notification endpoints in production mode (`TESTING_MODE=false`) | **Auth regression (P1)** | `200 OK` (not `401`); `recipient_id` derived strictly from JWT (`STU19-GAP-01`) |
| Student A tries to read/mark-read Student B's `message_id` | **RBAC / Ownership** | `404`/`403`; Student B's `read` state unchanged |
| Parent JWT calls student notification endpoints (without student context) | **RBAC** | `403` (or explicit linked-child read-only scope if designed); cannot mark student's notifications read |
| Mark single read → refresh / re-login; tap `Mark all as read` | **Persistence** | Unread badge and `read_at` persist across refresh, re-login, and backend restart |
| Toggle `Push notifications` during Parent Onboarding | **Scope honesty (GAP-051)** | Switch is disabled with *"Not available yet"* copy; API rejects `push_notifications: true` with `422` (`STU19-GAP-03`) |
| Change student quiet hours / reminder toggles → trigger event during quiet hours | **Preference enforcement** | Quiet hours respected (deferred or in-app-only per spec); disabled categories not sent (`STU19-GAP-03/05`) |
| Airplane mode / `500` on fetch or mark-read | **Network failure** | Retryable `ErrorState`; optimistic mark-all-read rolls back on failure |
| >50 notifications in account | **Pagination / Performance** | Cursor pagination fetches 20 at a time without loading all docs into Python memory (`STU19-GAP-04`) |
| Unauthenticated request (no/expired token) | **Auth** | `401` → routed to login (`STU-01`) |
| Phone 360×800 & tablet 1024×768; TalkBack/VoiceOver | **Responsive / a11y** | Unread state and timestamps announced; ≥48 dp targets; Light Lavender theme only |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU19-GAP-01 (P1 — `/api/v1/messages` & `/api/v1/*` auth/role mismatch with app sessions):**
   - **Evidence:** `core/security.py:63-99` verifies Firebase ID tokens (`get_auth_client().verify_id_token`) when `TESTING_MODE=false`, while all app clients use custom HS256 JWTs from `services/token_service.py` (`middleware/testing_auth.py:62-119`). `core/security.ROLES` (`line 31`) omits `"superadmin"` (coerced to `"student"` at line 82), and `simulated_call_service.create_call` (`lines 184-198`) only allows `"teacher"`/`"admin"`.
   - **Impact:** The app's own Bearer tokens get `401` on `/api/v1/messages`, `/api/v1/me/simulated-calls`, and `/api/v1/parent/communication-preferences` in production; SuperAdmins cannot send simulated calls/announcements.
2. **STU19-GAP-02 (P1 — Zero production student notification producers):**
   - **Evidence:** `MessageKind.announcement` and `MessageKind.system` are only written in `Backend/seed.py:380-400`. The only runtime `Message` writer is `_ensure_call_history_message` (`simulated_call_service.py:418-445`) for simulated calls, which no portal UI creates.
   - **Impact:** Even with a working inbox UI, real students would see an empty list — test schedules, results, homework, Concept Walls, and payments emit no notifications.
3. **STU19-GAP-03 (P1 — Dead notification toggles & onboarding Push switch contradicts GAP-051):**
   - **Evidence:** `PUT /api/parent/notifications/settings` persists 9 flags (`parent_dashboard_router.py:286-313`) that no worker/handler ever reads. `OnboardingPreferencesPage` (`onboarding_preferences_page.dart:136-139`) enables `Push notifications` (*"Concept Wall & streak alerts in-app"*), and `POST /api/onboarding/preferences` (`preferences_service.py:93-105`) stores `push_notifications: true` without the `422` rejection enforced in `parent_dashboard_router.py:302-309`. `ParentSettingsPage` (`parent_settings_page.dart:610-617`) disables it. `sms_notifications` also has no alert workflow.
   - **Impact:** Users enable alerts that never fire; onboarding and settings screens contradict each other on platform capabilities.
4. **STU19-GAP-04 (P2 — `/api/v1/messages` lacks deep links, unread count, mark-all-read & scalable queries):**
   - **Evidence:** `MessageOut` (`communication.py:191-202`) has only `call_id`/`delivery_id` (no `deep_link` or generic `entity_id`). `list_messages` (`simulated_call_service.py:594-600`) fetches all user messages and sorts/filters in Python before in-memory `paginate`; no unread-count or mark-all-read endpoint exists.
   - **Impact:** Tapping an item cannot navigate to the relevant screen; unread badges require extra work; large inboxes degrade linearly.
5. **STU19-GAP-05 (P2 — No student notification preferences or local reminder scheduling):**
   - **Evidence:** No student preferences model/router exists; `Android_App/pubspec.yaml:30-48` includes neither `firebase_messaging` nor `flutter_local_notifications`.
   - **Impact:** Students cannot configure reminder times, streak-saver nudges, or quiet hours, and receive no on-device reminders when the app is closed.
6. **STU19-GAP-06 (P3 — Dark-theme leftovers in Parent notification settings UI):**
   - **Evidence:** `parent_settings_page.dart:542` (`Colors.white` heading), `603` (`Colors.white12` divider), `713` (`Colors.white54` subtitle).
   - **Impact:** Inconsistent with the Light Lavender Luxury theme.

### Recommendations (Not Confirmed Bugs)
- Keep GAP-051 (no FCM push) unless the product owner explicitly expands scope; an **in-app Notification Center + derived Dashboard reminders + opt-in local notifications** covers most student study nudges without background-push infrastructure.
- Reuse one unified notification service on the **existing custom JWT auth** rather than maintaining two parallel auth stacks (`core/security` vs `middleware/testing_auth`).
- Every notification should carry a validated internal `deep_link` and be idempotently keyed (e.g., `test_scheduled:{test_id}:{student_id}`) so retries never spam duplicate alerts.
