# Parent Module — Notifications (Preferences, Report Email Scheduling & Delivery)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Parent Notifications (Notification Preferences, Scheduled Email Reports, Quiet Hours & Delivery Channels) |
| **Persona** | Parent (configures alert & report preferences; recipient of emails/alerts); Student (activity trigger source) |
| **Module ID** | `PAR-13` |
| **Priority** | **P1** (**All 8 alert toggles + `email_notifications` are stored but never read by any job/hook** `PAR13-GAP-01`; **`POST /reports/email-schedule` has no UI, lacks a composite index in `firestore.indexes.json`, accepts invalid emails & has no sender job** `PAR13-GAP-02`; **Flutter hides settings-load errors and overwrites server prefs with hardcoded defaults on next tap** `PAR13-GAP-03`; **`GET /notifications/settings` turns `403` into `500`** `PAR13-GAP-04`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-03` (`03_PARENT_PROFILE_AND_SETTINGS.md`), `PAR-08` (`08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md` — daily/weekly briefings & `PAR08-GAP-08` missing scheduler), `PAR-09` (`PAR09-GAP-05` dead `missed_days_alert`), `PAR-12` (schedule milestones), `PAR-14` (Premium `hermes_daily_summary` gate), `GAP-023` (SMTP/Twilio env config), `GAP-051` (honest delivery & push rejection) |
| **Current implementation status** | **Backend:** `GET/PUT /api/parent/notifications/settings` persist 9 boolean flags per parent (push enablement honestly rejected with `422`); `POST /api/parent/reports/email-schedule` idempotently stores `report_schedules` and reports `scheduled` vs. `configuration_required` based on SMTP env vars (`delivery_service.py`). **However:** no service/job/hook reads `notification_settings` or `report_schedules` to send alerts/reports (`PAR13-GAP-01/02`), `firestore.indexes.json` lacks the 3-field `report_schedules` index (`PAR13-GAP-02`), `email` is unvalidated `str`, quiet-hours validator is a no-op, `GET /settings` converts `403`→`500` (`PAR13-GAP-04`), and **no in-app inbox or push channel exists** (`PAR13-GAP-05`) · **Web:** `ParentPortal.tsx` `child_profile` tab renders 9 toggles with optimistic full-object `PUT` (rapid-tap race; green error text `PAR13-GAP-04`), **never calls `/reports/email-schedule`**, and uses dark `slate-900/950` styling · **Flutter:** `ParentSettingsPage` (`/parent/settings`) renders the same 9 toggles with optimistic rollback & disabled Push toggle, **but never renders `state.error` on load failure → shows hardcoded defaults that overwrite server settings on next tap** (`PAR13-GAP-03`), has no email-schedule UI, and has dark `Colors.white*` leftovers |
| **Source files analysed** | `Backend/routers/parent_dashboard_router.py`, `Backend/services/{parent_dashboard_service,delivery_service,verification_service}.py`, `Backend/models/parent_models.py`, `Backend/tests/test_phase3_parent_portal.py`, `firestore.indexes.json`, `firestore.rules`, `Frontend_Website/src/pages/ParentPortal.tsx`, `Android_App/pubspec.yaml`, `Android_App/lib/features/parent/{data/dto/parent_dtos.dart,data/datasources/parent_remote_data_source.dart,data/repositories/parent_repository_impl.dart,presentation/pages/parent_settings_page.dart}` |

---

## B. Module Purpose

- **Why it exists:** Let parents control **which events** notify them (missed study days, daily briefing, test completion, schedule milestones, weekly report, low performance, achievements), **which channel** delivers them (email today; in-app/push when implemented), and **when** scheduled email reports arrive (frequency, day of week, quiet hours).
- **Who uses it:** Authenticated parents (account-level preferences apply across all linked children; scheduled email reports are configured per parent + child + frequency).
- **Expected outcome:**
  - Every toggle and scheduled report corresponds to a **real, running delivery path** — never a saved preference that silently does nothing.
  - Delivery respects `email_notifications`, quiet hours (in the parent's timezone), and Premium entitlements (e.g. Hermes daily summary).
  - Load/save failures are visible and never cause default values to overwrite saved server preferences.

---

## C. Existing Application Analysis

### C.1 Notification Preferences (`GET` / `PUT /api/parent/notifications/settings`)

- **Model (`parent_models.py:150-179`):**
  | Field | Default | UI promise (Web `ParentPortal.tsx:2174-2181` / Flutter `parent_settings_page.dart:561-609`) | Actual consumer today |
  |---|---|---|---|
  | `missed_days_alert` | `true` | Alert when study streak is interrupted / misses 2+ days | **None** (`PAR09-GAP-05`, `PAR13-GAP-01`) |
  | `daily_summary` | `false` | Hermes evening briefing delivery / daily overview | **None** — nightly script `generate_hermes_summaries.py` generates summaries but **never sends email/notifications** |
  | `test_completion` | `true` | Instant notify on mock submission | **None** — `/api/diagnostic-test/{id}/submit` never reads settings |
  | `schedule_milestones` | `true` | Chapter & unit completion alerts | **None** — `ProgressTracker` never reads settings |
  | `weekly_report` | `true` | Monday morning executive briefing | **None** — no weekly email job exists |
  | `low_performance_alert` | `true` | Trigger on topic accuracy below 60% | **None** — analytics/analyzer never reads settings |
  | `achievement_notifications` | `true` | Celebrate consistency & mastery streaks | **None** — `HermesGamificationService.award_activity` returns `new_badges` to the student caller only |
  | `email_notifications` | `true` | Master email channel switch | **None** — only OTP/verification emails use SMTP (`verification_service.py`) |
  | `push_notifications` | `false` | Honestly marked *"Not available on this platform yet"* | **Rejected `422`** on `PUT` (`parent_dashboard_router.py:302-309`) — verified honest (`GAP-051`) |

- **Confirmed P1 (`PAR13-GAP-01`):** Repository-wide search shows `notification_settings` is read **only** by `ParentDashboardService.get_notification_settings` (`parent_dashboard_service.py:386-402`). No event hook, service, or cron job consumes any of these flags.

### C.2 Scheduled Email Reports (`POST /api/parent/reports/email-schedule`)

- **Existing behavior (`parent_dashboard_router.py:148-258`):**
  - Enforces `_enforce_parent_ownership(request.parent_id)` + `_enforce_child_ownership(request.child_id)`.
  - Checks `delivery_service.email_delivery_configured()` (`delivery_service.py:110-111`: requires `SMTP_HOST`, `SMTP_USER`, `SMTP_PASSWORD`; port defaults to `465` SSL; sender defaults to `SMTP_FROM` or `SMTP_USER`).
  - Sets `delivery_status` = `scheduled` (SMTP ready + `enabled`), `disabled` (`!enabled`), or `configuration_required` (SMTP missing + `enabled`).
  - Writes/updates one `report_schedules` doc per `(parent_id, child_id, frequency)`, marking prior matching docs `superseded: true`.
  - Writes a `delivery_logs` entry (`kind: "report_schedule"`, `detail: "smtp_configured" | "smtp_not_configured"`).
- **Confirmed gaps (`PAR13-GAP-02`):**
  1. **Orphan API:** Neither Web nor Flutter calls `/api/parent/reports/email-schedule` (zero client references).
  2. **Missing composite index:** The idempotency lookup (`:196-202`) chains **three equality filters** (`parent_id`, `child_id`, `frequency`). `firestore.indexes.json` defines indexes only for `learning_materials`, `mind_maps`, and `learning_sessions` — **no `report_schedules` index**. On real Firestore this raises `FAILED_PRECONDITION` → `500` unless an index was created manually in the console (`NOT VERIFIED — requires further investigation`).
  3. **No sender job:** Nothing reads `report_schedules` to compile or send daily/weekly/monthly report emails. `delivery_logs` only logs the *scheduling decision*, never an email delivery attempt.
  4. **Missing `GET` endpoint:** There is no way for a client to retrieve existing `report_schedules` for a parent/child.
  5. **Validation gaps (`parent_models.py:105-134`):** `email` is plain `str` (accepts `"not-an-email"`); `_validate_quiet_hours` is a **no-op** (`start == end`, ambiguous overnight windows, and undefined "local" timezone — `parents` profile has no verified `timezone` field).

### C.3 Web UI Defects (`ParentPortal.tsx:522-551, 2155-2213`)

- **Rapid-toggle race (`PAR13-GAP-04` — P2):** `handleToggleNotification` spreads the **closure's `notificationSettings`** and sends the **entire object** via `PUT`. Tapping toggle A then toggle B quickly causes B's request to carry A's **old** value, reverting A on the server.
- **Misleading status color:** `notifMsg` (`:2167-2169`) always renders in `text-emerald-400` — including *"Failed to update preferences on server."* and the push-unavailable notice.
- **Load failure swallowed:** `loadParentData` (`:349`) `.catch(() => null)` leaves hardcoded initial state (`:240-251`) on failure without an error banner.
- **Dark styling:** `bg-slate-900/60`, `bg-slate-950`, `bg-emerald-500` toggles (`:2156-2212`).

### C.4 Flutter UI Defects (`parent_settings_page.dart`)

- **Confirmed P1 (`PAR13-GAP-03`) — Load failure shows defaults & clobbers server settings:**
  - `ParentSettingsController.loadSettings` (`:197-206`) sets `state.error` when `getNotificationSettings` fails.
  - **`ParentSettingsPage.build` (`:340-396`) never reads or renders `state.error`!**
  - The 8 toggles stay at their Dart defaults (`:35-43`). When the parent taps **any one** toggle, `toggleSetting` (`:248-259`) constructs a full `NotificationSettings` from state and sends it via `PUT` — **overwriting all server-side preferences with Flutter's defaults**.
- **Push toggle (`:610-618`):** Correctly rendered with `enabled: false` and honest subtitle.
- **Dark-theme leftovers (`PAR13-GAP-07` — P3):** `_ProfileCard` and `_NotificationPreferencesCard` hardcode `Colors.white`, `Colors.white70/60/54`, `Colors.white12`, `Colors.redAccent` (`:320, 465-505, 539-560, 603`).

### C.5 Missing Delivery Infrastructure (`PAR13-GAP-05`, `PAR13-GAP-06`)

- **No in-app inbox or push (`PAR13-GAP-05`):** `firebase_messaging` is **not** in `Android_App/pubspec.yaml`; no web push/service worker exists; and neither Web `AppShell` nor Flutter has a notification bell/inbox screen. Even if alert generation were added, parents currently have **no in-app surface** to read alerts.
- **Premium mismatch (`PAR13-GAP-06`):** Free parents can enable `daily_summary` (*"Hermes evening briefing delivery"*) without any Premium badge or explanation, although `hermes_daily_summary` requires Premium (`feature_gating_service.py:41`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission / Entitlement | Known gaps |
|---|---|---|---|---|---|---|---|
| View Notification Preferences | Load saved toggles for the authenticated parent | Open Settings / `child_profile` tab | Real saved flags; visible error + Retry on failure | **Broken on error (P1)** | `GET /api/parent/notifications/settings?parent_id=` | Parent self | `403`→`500` on backend (`PAR13-GAP-04`); Flutter hides `state.error` & shows defaults (`PAR13-GAP-03`); Web swallows error |
| Update Notification Preferences | Toggle individual alert types & email master switch | Tap switch | Persist atomically without losing concurrent toggles; honest error on failure | Partially implemented (P1) | `PUT /api/parent/notifications/settings` | Parent self | Saved flags **never trigger any alert** (`PAR13-GAP-01`); Web rapid-tap race & green error text (`PAR13-GAP-04`); Flutter default-clobbering (`PAR13-GAP-03`) |
| Push Notifications | Mobile/browser push alerts | View Push toggle | Honestly marked unavailable until FCM/web-push exists | Honestly disabled (`GAP-051`) | `422` if `push_notifications: true` | N/A | Disabled in both UIs (verified); no `firebase_messaging` (`PAR13-GAP-05`) |
| Schedule Email Reports | Configure daily/weekly/monthly email report per child + quiet hours | Settings → `Email Reports` → pick child, frequency, day, quiet hours, email | Validate email; persist idempotently; show real delivery status; actually send on schedule | **Orphan API / no UI / no sender (P1)** | `POST /api/parent/reports/email-schedule` (**no `GET`**) | Parent self + linked child | No Web/Flutter UI; missing composite index in `firestore.indexes.json`; unvalidated email; no-op quiet-hours validator; no sender job (`PAR13-GAP-02`) |
| Event-Driven Alerts | Test completion, low score, missed days, milestones, achievements, daily/weekly briefings | Automatic on student events / schedule | Generate in-app/email alert respecting toggles, quiet hours & Premium gates | **Not implemented (P1)** | **Not implemented** (requires notification dispatcher + hooks/cron) | Per-toggle + Premium for `daily_summary` | None of the 8 toggles are wired (`PAR13-GAP-01/06`) |
| In-App Notification Inbox | Read past alerts & mark as read in app | Tap bell icon → Notifications screen | Paginated list of real delivered alerts with deep links | **Not implemented (P2)** | **Not implemented** | Parent self | Absent on Web & Flutter (`PAR13-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentNotificationSettingsSection` (Flutter `ParentSettingsPage` & Web Settings)
*(Existing: Flutter `/parent/settings` `parent_settings_page.dart`; Web `ParentPortal.tsx` `child_profile` tab `:2155-2213`. Target: shared specification for both.)*

1. **Screen name & purpose:** Configure alert categories, delivery channels, and per-child scheduled email reports.
2. **Entry point:** Parent Dashboard → Settings / Profile → `Notifications`.
3. **Navigation destinations:**
   - `Upgrade to Premium` (on `Daily AI Summary` for Free parents) → `/parent/subscription` (`PAR-14`).
   - Notification inbox (once implemented) → `/parent/notifications`.
4. **UI layout (Light Lavender Luxury):**
   - **Card 1 — Alert Preferences (`GlassCard`):**
     - Rows with icon, title, honest subtitle, and `Switch` (≥48 dp hit area):
       - `Missed Study Days` — *"Email/in-app alert after 2 missed scheduled study days"*.
       - `Daily AI Summary` — *"Evening Hermes briefing"* + **`Premium`** badge when `!isPremium` (tapping Premium toggle prompts `View Plans`, `PAR13-GAP-06`).
       - `Test Completion` — *"When your child submits a diagnostic or CBT test"*.
       - `Schedule Milestones` — *"When a study day or chapter target is completed"*.
       - `Weekly Report` — *"Monday summary of the previous week's progress"*.
       - `Low Performance` — *"When test score or topic accuracy falls below 60%"*.
       - `Achievements` — *"Badges and 7/30-day streak milestones"*.
     - Until a category's delivery hook is live, either wire it (§H) or show an honest *"In-app feed coming soon"* note — never promise "Instant email" while no dispatcher exists (`PAR13-GAP-01`).
   - **Card 2 — Delivery Channels:**
     - `Email Notifications` master switch + recipient email display (from verified parent profile).
     - `Push Notifications` — disabled switch + *"Not available on this platform yet — use email notifications"* (keep existing `GAP-051` honesty).
   - **Card 3 — Scheduled Email Reports (`PAR13-GAP-02`):**
     - Child selector (for multi-child parents).
     - Frequency chips: `Daily`, `Weekly`, `Monthly`; `Day of week` selector (when Weekly, `0=Mon..6=Sun`).
     - Recipient email field (defaults to verified parent email; validated with email regex/`EmailStr`).
     - Quiet hours start/end pickers (IANA timezone label, e.g. `Asia/Kolkata (IST)`).
     - Status banner reflecting backend `delivery_status`: `Scheduled` (green) / `Disabled` (neutral) / `Email delivery not configured on server` (amber, honest `GAP-051` state).
     - `Save Report Schedule` + `Disable` button.
5. **Forms & validation rules:**
   - Email must match valid email format (`422` otherwise).
   - Quiet hours `0..23`; reject `quiet_hours_start == quiet_hours_end` (`422`); overnight windows (`21 → 8`) explicitly supported and evaluated in `Asia/Kolkata`.
   - Serialize toggle saves (or send single-field `PATCH`) so rapid taps cannot revert each other (`PAR13-GAP-04`).
6. **Loading / empty / error / success states:**
   - Initial: skeleton cards.
   - **Load error (fix `PAR13-GAP-03`):** Full-width `ErrorState('Unable to load notification preferences', message, onRetry)` — **disable all toggles** until real server settings load so defaults can never overwrite saved settings.
   - Save error: rollback toggle + **red/error** SnackBar (`PAR13-GAP-04`).
   - Save success: subtle *"Preferences saved"* confirmation (auto-dismiss ~2s).
7. **Responsive & accessibility:**
   - Phone: single-column switch rows; email-schedule form stacks vertically.
   - Tablet (`≥900 dp`): 2-column alert grid + full-width email schedule card.
   - `Switch` exposes `Semantics(toggled: value, label: title)`; disabled Push toggle announces *"disabled, unavailable"*; ≥48 dp rows.
8. **API calls triggered:**
   - `GET /api/parent/notifications/settings?parent_id={pid}`
   - `PUT /api/parent/notifications/settings`
   - `GET /api/parent/reports/email-schedule?parent_id={pid}&child_id={cid}` (**PROPOSED — NOT IMPLEMENTED**)
   - `POST /api/parent/reports/email-schedule`
   - `GET /api/hermes/entitlements?child_id={cid}` (for Premium badge on `daily_summary`, `PAR13-GAP-06`).
9. **Permissions:** Parent JWT only (backend `_enforce_parent_ownership` must return `403`, not `500`, on mismatch — `PAR13-GAP-04`).

### E.2 Proposed `ParentNotificationsInboxPage` (`/parent/notifications`)
*(Not implemented today — required before in-app alerts can be read, `PAR13-GAP-05`.)*

1. **Purpose:** Central in-app feed of alerts generated for the parent across all linked children.
2. **UI layout:** App bar with unread count + `Mark all read`; filter chips (`All`, `Unread`, `Alerts`, `Reports`, `Achievements`); paginated cards showing child name, event title, summary, timestamp, read/unread indicator, and deep link (`View Test Report`, `Open Study Schedule`, `View Weekly Report`).
3. **States:** Skeleton; empty *"You're all caught up — no notifications yet."*; error + Retry.
4. **Backend dependency:** **PROPOSED — NOT IMPLEMENTED:** `notifications` collection + `GET /api/parent/notifications?limit=&offset=&unread_only=`, `POST /api/parent/notifications/{id}/read` (or `PATCH`), all scoped to `parent_id` from JWT. If real-time push is later approved, add `firebase_messaging` (FCM) only with owner approval.

---

## F. API Documentation

All endpoints require `Authorization: Bearer <access_jwt>`. No direct client Firestore access (`firestore.rules:11-17`).

| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|---|
| `GET` | `/api/parent/notifications/settings` | Parent self (`_enforce_parent_ownership`) | Query: `parent_id*` | — | `200` → `NotificationSettings` (defaults if no doc exists) | `401`, **`500` (currently also on `403`! `PAR13-GAP-04`)** | Settings load | Must show blocking `ErrorState` + Retry; never render editable defaults (`PAR13-GAP-03`) |
| `PUT` | `/api/parent/notifications/settings` | Parent self | Body `NotificationSettings` | All 9 bool fields + `parent_id*` (**full-object replace**) | `200` → saved `NotificationSettings` | `401`, `403`, **`422` (`push_notifications: true`)**, `500` | Toggle save | Rollback toggle + red error SnackBar; serialize rapid taps |
| `POST` | `/api/parent/reports/email-schedule` | Parent self + linked child | Body `EmailScheduleRequest` | `{ parent_id*, child_id*, email* (unvalidated str today!), frequency*: daily\|weekly\|monthly, day_of_week? (0..6), enabled=true, quiet_hours_start? (0..23), quiet_hours_end? (0..23) }` | `201` → `{ success: true, schedule_id, message, frequency, delivery_status: scheduled\|disabled\|configuration_required, delivery_enabled, quiet_hours }` | `401`, `403`, `422`, **`500` (missing composite index on real Firestore `PAR13-GAP-02`)** | Email Reports form (not built yet) | Show honest `configuration_required` when SMTP unset; never claim email sent |
| `GET` | `/api/parent/reports/email-schedule` | — | — | — | **PROPOSED — NOT IMPLEMENTED** (list non-superseded schedules for parent/child) | — | Email Reports form pre-fill | Until added, form cannot show saved schedule |
| `GET` | `/api/parent/notifications` | — | — | — | **PROPOSED — NOT IMPLEMENTED** (in-app notification feed) | — | Notification Inbox | Do not fabricate client-side alerts |

### Actual JSON Schemas

**`GET` / `PUT /api/parent/notifications/settings` (`NotificationSettings`, `parent_models.py:150-179`):**
```json
{
  "parent_id": "parent_abc123",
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

**`POST /api/parent/reports/email-schedule` → `201` (SMTP not configured, `parent_dashboard_router.py:241-258`):**
```json
{
  "success": true,
  "schedule_id": "rep_sched_abc123",
  "message": "Schedule saved. Email delivery is not configured on this environment — enable SMTP to activate deliveries.",
  "frequency": "weekly",
  "delivery_status": "configuration_required",
  "delivery_enabled": false,
  "quiet_hours": {"start": 21, "end": 8}
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules:11-17` denies all direct client reads/writes; FastAPI Admin SDK performs all operations.

| Collection | Document ID | Verified fields & types | Read/write operations | Ownership & known issues |
|---|---|---|---|---|
| `notification_settings` | `{parent_id}` | `parent_id`, `missed_days_alert`, `daily_summary`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `email_notifications`, `push_notifications` (all bool) | Read/written by `ParentDashboardService` (`:386-422`) — **never read by any alert/delivery job** | **Dead preferences (`PAR13-GAP-01`)**; full-object `PUT` causes lost updates on concurrent toggles (`PAR13-GAP-04`); account-level (not per-child) |
| `report_schedules` | auto-ID (`add`) or existing doc ID | `parent_id`, `child_id`, `email` (unvalidated str), `frequency` (`daily\|weekly\|monthly`), `day_of_week` (int?), `enabled` (bool), `quiet_hours_start` / `quiet_hours_end` (int 0..23), `delivery_status`, `channel` (`email`?), `superseded` (bool), `created_at`, `updated_at` | Written by `POST /reports/email-schedule` (`:195-228`); **never read by any sender job** | **Missing composite index `(parent_id ASC, child_id ASC, frequency ASC)` in `firestore.indexes.json` (`PAR13-GAP-02`)**; no `GET` endpoint; `superseded` docs accumulate without cleanup |
| `delivery_logs` | auto-ID | `kind` (`report_schedule`), `schedule_id`, `parent_id`, `child_id`, `status`, `detail`, `created_at` | Appended on schedule creation/update (`:231-239`) | Logs scheduling decisions only — **no actual email delivery records** (`PAR13-GAP-02`) |
| `notifications` (in-app inbox) | — | — | **Does not exist** | **PROPOSED ONLY** (`PAR13-GAP-05`) — do not assume it exists |
| `parents` | `{parent_id}` | `email`, `name`, ... (**no verified `timezone` field**) | Read for recipient email / language | Quiet hours currently say "local" without a stored parent timezone (`PAR13-GAP-02`) |

- **Local device state (Flutter):** `ParentSettingsController` (`parentSettingsControllerProvider`, **not** `autoDispose`) holds all 9 booleans in memory, initialized to hardcoded defaults (`parent_settings_page.dart:35-43`) — the root of the `PAR13-GAP-03` clobbering bug. No push tokens or local notification store exist.

---

## H. Flutter Implementation Specification (No Code)

- **Backend fixes required first (`PAR13-GAP-01`–`06`):**
  1. **Fix `GET /settings` error mapping (`PAR13-GAP-04`):** Add `except HTTPException: raise` before `except Exception` in `get_notification_settings` (`parent_dashboard_router.py:273-282`) so cross-parent access returns `403`, not `500`.
  2. **Add `report_schedules` composite index & validation (`PAR13-GAP-02`):**
     - Add `(parent_id ASC, child_id ASC, frequency ASC)` to `firestore.indexes.json` (and deploy indexes).
     - Change `EmailScheduleRequest.email` to `EmailStr` (requires `email-validator`, already used if present in `Backend/requirements.txt` — verify before relying on it, otherwise regex/Pydantic pattern).
     - Implement `_validate_quiet_hours` to reject `start == end` when both are provided; store `timezone: "Asia/Kolkata"` (default IST) on the schedule.
     - Add `GET /api/parent/reports/email-schedule?parent_id=&child_id=` returning active (non-superseded) schedules.
  3. **Implement the notification dispatcher (`PAR13-GAP-01`, `PAR13-GAP-05`, `PAR13-GAP-06`):**
     - Create a single `ParentNotificationDispatcher.notify(parent_id, child_id, event_type, payload)` that:
       1. Reads `notification_settings/{parent_id}` and checks the matching toggle (`missed_days_alert`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `daily_summary`).
       2. For `daily_summary`, verifies `FeatureGatingService.get_entitlements(child_id)["hermes_daily_summary"]`.
       3. Applies quiet hours (`Asia/Kolkata`) for non-urgent emails, deferring to quiet-hours end.
       4. Writes an in-app `notifications/{parent_id}/items/{id}` doc (if inbox approved) and/or sends email via `delivery_service.build_email_provider()` when `email_notifications` is true.
       5. Records real outcomes in `delivery_logs` (`sent`, `failed`, `suppressed_quiet_hours`, `suppressed_preference`, `suppressed_entitlement`).
     - Wire hooks at the **real** event sources: diagnostic `/submit` (`test_completion`, `low_performance_alert`), `ProgressTracker.update_daily_progress` (`schedule_milestones`), `HermesGamificationService.award_activity` (`achievement_notifications`), nightly summary/weekly cron (`daily_summary`, `weekly_report`), and missed-day checker (`missed_days_alert`, `PAR09-GAP-05`).
     - Add a scheduled worker for `report_schedules` (`daily`/`weekly` on `day_of_week`/`monthly`) that compiles real reports and logs delivery attempts (`PAR13-GAP-02`).
  4. **Prevent lost toggle updates (`PAR13-GAP-04`):** Accept single-field `PATCH /api/parent/notifications/settings` (`{ parent_id, key, value }` or partial body) or serialize writes per parent.
- **Flutter UI & state fixes (`PAR13-GAP-03`–`07`):**
  - **Critical (`PAR13-GAP-03`):** Track `settingsLoaded: bool` separately from defaults in `ParentSettingsUiState`. When `getNotificationSettings` fails, render a blocking `ErrorState` with `Retry` and **disable all switches** until real server settings are loaded.
  - Serialize `toggleSetting` calls (queue or disable switches while `savingSettings` is true) so full-object `PUT`s never race.
  - Add `daily_summary` Premium badge/lock for Free parents (`PAR13-GAP-06`).
  - Build the **Scheduled Email Reports** card (§E.1) using `GET` + `POST /reports/email-schedule`, showing honest `delivery_status`.
  - Replace `Colors.white`, `Colors.white60/70/54`, `Colors.white12`, and `Colors.redAccent` in `parent_settings_page.dart` with `EklavyaColors.textPrimary`, `textSecondary`, `glassBorder`, and `error` (`PAR13-GAP-07`).
  - Add `ParentNotificationsInboxPage` (`/parent/notifications`) once the backend feed exists; do **not** add `firebase_messaging` without owner approval.
- **Web parity fixes (`PAR13-GAP-01`–`07`):**
  - `ParentPortal.tsx`: surface settings-load errors instead of `.catch(() => null)`; serialize toggle saves or send `PATCH`; render `notifMsg` in rose on error and amber on push-unavailable notice; add Premium badge on `Daily AI Summary`; add the Scheduled Email Reports UI; re-theme the card to Light Lavender glass.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend correctness & index (P1):** Fix `GET /settings` `403`→`500`; add `report_schedules` composite index to `firestore.indexes.json`; validate `email` & quiet hours; add `GET /reports/email-schedule`; add single-field `PATCH` for toggles (`PAR13-GAP-02/04`) | Honest status codes, deployable queries, validated email schedules, race-free toggles | `PAR-01` |
| 2 | **Flutter load-failure guard (P1):** Add `settingsLoaded` gate + visible `ErrorState` + Retry in `ParentSettingsPage`; disable switches until loaded; serialize toggle saves (`PAR13-GAP-03/04`) | Server preferences can never be overwritten by hardcoded defaults | Step 1 |
| 3 | **Backend notification dispatcher & hooks (P1):** Implement `ParentNotificationDispatcher` respecting toggles, quiet hours & Premium; wire test-submit, schedule-progress, gamification, missed-day & nightly/weekly jobs (`PAR13-GAP-01/05/06`, `PAR09-GAP-05`) | Enabled toggles produce real, logged notifications | Step 1, `PAR-08`, `PAR-09`, `PAR-12` |
| 4 | **Scheduled email report worker (P1):** Implement cron/worker that reads active `report_schedules`, compiles real child reports, sends via SMTP (respecting quiet hours), and writes real `delivery_logs` (`PAR13-GAP-02`) | Scheduled daily/weekly/monthly emails actually deliver | Step 1, `PAR08-GAP-08` |
| 5 | **Email Reports UI (Web & Flutter):** Build child selector, frequency/day, validated email, quiet hours & honest `delivery_status` banner (`PAR13-GAP-02`); add Premium badge on `Daily AI Summary` (`PAR13-GAP-06`) | Parents can configure and inspect scheduled email reports | Steps 1–4 |
| 6 | **In-app notification inbox (P2, if approved):** Add `notifications` store + `GET` / `mark-read` endpoints + Web/Flutter inbox screen & unread badge (`PAR13-GAP-05`) | Parents can read alerts inside the app | Step 3 |
| 7 | **Theme & full test matrix (§J):** Remove dark `Colors.white*` / `slate-900` styles; run isolated SMTP-mocked, quiet-hours, RBAC & rapid-toggle tests | All §J criteria pass | Steps 1–6, Phase 5 theme |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Parent A calls `GET /api/parent/notifications/settings?parent_id={Parent_B}` | **RBAC status code (P1)** | Returns **`403 Forbidden`** (not `500`) (`PAR13-GAP-04`) |
| Simulate `500`/offline on `GET /notifications/settings` in Flutter Settings | **No default-clobbering (P1)** | Blocking `ErrorState` + Retry is shown; all switches are **disabled**; tapping cannot send default values to `PUT` (`PAR13-GAP-03`) |
| Rapidly tap two toggles within 200 ms on Web & Flutter | **Lost-update race (P2)** | Both changes persist on the server after refresh/re-login (`PAR13-GAP-04`) |
| `POST /reports/email-schedule` against real Firestore rules/indexes | **Index readiness (P1)** | Query succeeds without `FAILED_PRECONDITION`; re-scheduling same `(parent, child, frequency)` supersedes prior doc (`PAR13-GAP-02`) |
| `POST /reports/email-schedule` with `email: "not-an-email"` or `quiet_hours_start == quiet_hours_end` | **Input validation (P2)** | Returns **`422`**; nothing persisted (`PAR13-GAP-02`) |
| SMTP unset → schedule weekly report; then configure mock SMTP & run report worker | **Honest & real delivery (P1)** | Initial response is `configuration_required` (`delivery_enabled: false`); once SMTP + worker run, a real email is sent, `delivery_logs` records `sent`, and overnight quiet hours (`21→8` IST) defer non-urgent sends until `08:00` (`PAR13-GAP-02`) |
| Enable `test_completion` → child submits diagnostic; disable toggle → child submits another | **Event hook (P1)** | First submit generates a logged notification/email to the linked parent; second submit is suppressed (`suppressed_preference`) (`PAR13-GAP-01`) |
| Free parent enables `daily_summary` | **Entitlement enforcement (P2)** | UI shows `Premium` badge + `View Plans` prompt; backend dispatcher suppresses Hermes summary delivery for Free accounts (`PAR13-GAP-06`) |
| Toggle `push_notifications: true` via API | **Unsupported channel honesty (`GAP-051`)** | `422` returned; stored value remains `false`; UI switch stays disabled |
| Multi-child parent opens inbox / email schedules | **Child isolation & BOLA** | Only linked children appear; Parent A cannot read Parent B's `notification_settings`, `report_schedules`, or inbox items (`403`) |
| Phone `360×800`, tablet `1024×768`, TalkBack/VoiceOver; Light Lavender theme | **UI / A11y** | Switches ≥48 dp with semantic labels; no `Colors.white*` / dark `slate-900` leftovers (`PAR13-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **PAR13-GAP-01 (P1 — All 8 alert toggles & `email_notifications` are stored but never consumed):**
   - **Evidence:** `notification_settings` (`parent_models.py:150-162`) is read only by `ParentDashboardService.get_notification_settings` (`parent_dashboard_service.py:386-402`). No diagnostic submit hook, schedule hook, gamification hook, or cron job reads it, yet Web (`ParentPortal.tsx:2174-2181`) and Flutter (`parent_settings_page.dart:561-609`) promise instant/daily/weekly alerts.
   - **Impact:** Parents enable notifications that never fire.
2. **PAR13-GAP-02 (P1 — `POST /reports/email-schedule` is an orphan API with missing index, weak validation & no sender):**
   - **Evidence:** Zero calls from Web or Flutter. Idempotency query (`parent_dashboard_router.py:196-202`) filters on `(parent_id, child_id, frequency)`, but `firestore.indexes.json` has **no `report_schedules` composite index** (production `FAILED_PRECONDITION` risk; manual console index `NOT VERIFIED`). `EmailScheduleRequest.email` is unvalidated `str` (`parent_models.py:106`); `_validate_quiet_hours` (`:131-134`) is a no-op; no `GET` endpoint exists; no job reads `report_schedules` to send emails (`delivery_logs` only logs the scheduling decision, `:231-239`).
   - **Impact:** Scheduled email reports cannot be configured in the UI and would never be sent even if configured via API.
3. **PAR13-GAP-03 (P1 — Flutter hides settings-load errors and overwrites server preferences with defaults):**
   - **Evidence:** `ParentSettingsController.loadSettings` sets `state.error` on failure (`parent_settings_page.dart:197-206`), but `ParentSettingsPage.build` (`:340-396`) never renders `state.error`. Toggles remain at hardcoded defaults (`:35-43`), and `toggleSetting` (`:248-259`) sends the full `NotificationSettings` object on the next tap.
   - **Impact:** A transient network error silently resets all of a parent's saved notification preferences on their next toggle.
4. **PAR13-GAP-04 (P2 — `GET /settings` converts `403`→`500`; Web rapid-toggle race & green error text):**
   - **Evidence:** `get_notification_settings` (`parent_dashboard_router.py:273-282`) catches all `Exception`s (including `HTTPException(403)`) and raises `500`. Web `handleToggleNotification` (`ParentPortal.tsx:529-548`) sends full-object `PUT`s built from stale closure state on rapid taps, and `notifMsg` (`:2167-2169`) renders errors in `text-emerald-400`.
   - **Impact:** Wrong status codes for unauthorized reads and lost toggle updates under fast interaction.
5. **PAR13-GAP-05 (P2 — No in-app notification inbox or push channel):**
   - **Evidence:** Push is honestly rejected (`422`, `parent_dashboard_router.py:302-309`; disabled in both UIs — verified `GAP-051`), `firebase_messaging` is absent from `Android_App/pubspec.yaml`, and no notification bell/inbox screen or `notifications` collection exists on either platform.
   - **Impact:** Even after alert hooks are built, parents have no in-app place to read them.
6. **PAR13-GAP-06 (P2 — Premium mismatch on `daily_summary` toggle):**
   - **Evidence:** `daily_summary` (*"Hermes evening briefing delivery"*) can be enabled by Free parents without any Premium badge or entitlement check, while `hermes_daily_summary` is Premium-only (`feature_gating_service.py:41`, `PAR-08`).
   - **Impact:** Free parents opt into a paid delivery that cannot run.
7. **PAR13-GAP-07 (P3 — Dark-theme leftovers in Flutter Settings & Web Notifications card):**
   - **Evidence:** `parent_settings_page.dart:320, 465-505, 539-560, 603` hardcodes `Colors.white`, `Colors.white60/70/54`, `Colors.white12`, `Colors.redAccent`; `ParentPortal.tsx:2156-2212` uses `bg-slate-900/60`, `bg-slate-950`, `bg-emerald-500`.
   - **Impact:** Inconsistent with the Light Lavender Luxury design system.
8. **PAR13-GAP-08 (P3 — Notification test coverage gaps):**
   - **Evidence:** `test_phase3_parent_portal.py:205-297` covers email-schedule persistence/superseding (against local/emulated Firestore without real composite-index enforcement), unlinked-child rejection, and push `422`. Missing: `GET` `403`-vs-`500`, invalid email/quiet-hours validation, real worker delivery & quiet-hours suppression, all 8 toggle hooks, Flutter load-failure clobbering, and Web rapid-toggle race.

### Recommendations (Not Confirmed Bugs)
- **Start with in-app + email, defer push:** Keep `GAP-051`'s honest push rejection until FCM (`firebase_messaging`) and web push are explicitly scoped, then store per-device FCM tokens in a `parent_devices/{parent_id}/tokens/{token_id}` subcollection with logout cleanup.
- **Digest low-priority events:** Batch `achievement_notifications` and `schedule_milestones` into a single daily digest email (while keeping `test_completion` and `low_performance_alert` immediate) to avoid notification fatigue.
- **Unsubscribe footer:** Every scheduled report email should include a one-click signed unsubscribe link that flips `report_schedules.enabled = false` (and optionally `email_notifications = false`) without requiring login.
