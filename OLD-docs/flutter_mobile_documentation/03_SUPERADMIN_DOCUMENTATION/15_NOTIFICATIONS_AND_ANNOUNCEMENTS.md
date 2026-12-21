# ADM-15 — Notifications & Announcements

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-15` |
| **Module Name** | Notifications & Announcements (Admin Broadcast Composer, Audience Targeting, Delivery & Notification Infrastructure) |
| **Persona** | SuperAdmin (`role: "superadmin"`) sending platform announcements to Student & Parent audiences |
| **Priority** | **P3** (per `MODULE_ROADMAP.md:108` — non-critical for core learning MVP, **entirely Not implemented**; **P2** if operational alerts for payment/AI outages or maintenance notices are required before launch `ADM15-GAP-04`) |
| **Dependencies** | `ADM-00`, `ADM-01` (`01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md`), `ADM-06` (`06_ROLE_AND_PERMISSION_MANAGEMENT.md` — `GAP-01`, `GAP-051`), `ADM-13` (`13_AI_CONFIGURATION_AND_MONITORING.md` — AI outage alerts), `ADM-16` (`16_SYSTEM_SETTINGS.md` — maintenance notices), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `PAR-13` (`13_PARENT_NOTIFICATIONS.md` — `PAR13-GAP-01`/`05`/`06`), `STU-19` (`19_STUDENT_NOTIFICATIONS.md` — `STU19-GAP-03`) |
| **Current implementation status** | **Backend: Not implemented** — **zero** `/api/superadmin/announcements*` or admin broadcast endpoints exist (all 36 `/api/superadmin/*` routes verified in `ADM-00`). `/api/v1/simulated-calls` & `/api/v1/messages` (`communication_router.py`) are teacher-scoped in-app audio/messages behind Firebase auth (`GAP-01`), unusable by SuperAdmin HS256 JWTs. `delivery_service.py` provides SMTP/Twilio providers for OTP/reset only. Parent notification toggles (`parent_dashboard_router.py:261-323`) & email schedules (`:148-259`) have **no dispatcher/sender job** (`PAR13-GAP-01`) · **Web: Not implemented** — zero announcement/notification UI in `Frontend_Website/src/superadmin/` · **Flutter: Not implemented** — no admin broadcast or user notification-inbox UI in `Android_App/lib/` |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (all 36 endpoints), `Backend/routers/communication_router.py` (`:1-62`, `:215-246`), `Backend/routers/parent_dashboard_router.py` (`:148-323`), `Backend/services/delivery_service.py` (`:26-140`), `Backend/models/communication.py` (`:79`, `:120`), `Backend/core/security.py` (`:31`, `:81-82`), `Frontend_Website/src/superadmin/` (grep: 0 matches), `Android_App/lib/` (grep: settings/session events only), `00_MASTER_DOCUMENTATION/MODULE_ROADMAP.md` (`:108`) |

---

## B. Module Purpose

> **Documentation status note:** This module is **Not implemented** in the current codebase. Sections C, F.1, and G.1 document verified existing infrastructure; Sections D (proposed rows), E, F.2, G.2, and H describe a **proposed** design that **requires explicit owner approval** before any backend endpoint, collection, or Flutter screen is built.

Notifications & Announcements would allow SuperAdmins to:

1. **Communicate platform notices:** Maintenance windows, new exam syllabus additions (e.g. NEET-UG launch), schedule changes, or policy updates to targeted audiences.
2. **Target audiences safely:** Send to `all_parents`, `all_students`, specific `exam_type` (`JEE_MAIN`, `NEET`, `MHT_CET`), or plan tier (`free`, `premium`) — never leaking one family's data to another.
3. **Deliver across honest channels:** In-app notification inbox (once built, `PAR-13`/`STU-19`) and/or transactional email via existing `delivery_service.py` (`SmtpEmailProvider`), with **Push kept disabled (`GAP-051`)** unless scope changes.
4. **Receive operational alerts (P2 if approved):** Notify SuperAdmins of payment failures, Gemini `503` spikes (`ADM-13`), or new PYQ issue reports (`ADM-18`).
5. **Audit & control:** Draft → preview → confirm → send (with idempotency key, rate limits, audit trail, and delivery counts).

**Expected outcome (if approved):** Operators can send accurate, auditable announcements to the right audience on Web and Flutter, and users see them in an honest in-app inbox / email — with zero fake "sent" confirmations or dead Push toggles.

---

## C. Existing Application Analysis

### C.1 Verified Absence of Admin Broadcast (`ADM15-GAP-01`)

- **Backend:** None of the 36 endpoints in `Backend/routers/superadmin_router.py` (`ADM-00` §C.2) create, list, schedule, or send announcements or admin notifications. Grep for `announcement|broadcast|notify_all|send_notification` across `Backend/` matches only `/api/v1` simulated calls, seed fixtures, and tests.
- **Web:** Grep for `announcement|broadcast|notification` across `Frontend_Website/src/superadmin/` returns **0 matches**. `SuperadminPanel.tsx:25-40` has no Notifications or Announcements nav item.
- **Flutter:** Grep across `Android_App/lib/` finds only:
  - Parent notification preference toggles (`parent_settings_page.dart`, `parent_dtos.dart`, `parent_remote_data_source.dart`).
  - Onboarding preference toggles (`onboarding_preferences_page.dart`, `onboarding_controller.dart`).
  - Session expiration events (`session_events.dart`, `session_expiration_controller.dart`).
  - Generic design-system copy (`error_state.dart`, `empty_state.dart`, `result_card.dart`).
  - **No notification inbox, no announcement banner feed, and no admin composer exist.**

### C.2 Existing Infrastructure That Exists (But Does Not Provide Admin Announcements)

| Existing Component | Verified Capability | Why It Cannot Be Used As-Is for Admin Announcements |
|---|---|---|
| `/api/v1/simulated-calls` & `/api/v1/messages` (`communication_router.py:45-246`) | Teacher/admin-sender one-way in-app audio "calls", per-recipient delivery actions (`accept`/`dismiss`/`playback-started`/`complete`), and cursor-paginated `/messages` inbox with `MessageKind.announcement` (`models/communication.py:79`) | **Dual-auth (`GAP-01`):** Uses `core.security.get_current_principal` (Firebase ID tokens, `ROLES = ("student","teacher","parent","admin")`, `core/security.py:31`) — rejects custom HS256 SuperAdmin JWTs and coerces `"superadmin"` to `"student"` (`:81-82`). Teacher-oriented simulated-call UX, not platform broadcast. No SuperAdmin Web/Flutter UI calls it (`ADM15-GAP-02`). |
| `delivery_service.py` (`:26-140`) | `SmtpEmailProvider` (`email_delivery_configured()`, `build_email_provider()`), `TwilioSmsProvider` (`sms_delivery_configured()`, `build_sms_provider()`), typed `DeliveryError` | Used only by verification & password-reset emails (`verification_service.py`). No announcement template, batch/throttled sender, unsubscribe/consent check, or delivery log (`ADM15-GAP-03`). |
| Parent Notification Settings (`parent_dashboard_router.py:261-323`) & Email Schedule (`:148-259`) | Stores 9 preference booleans (`notification_settings/{parent_id}`) and `report_schedules` docs; rejects `push_notifications=true` with `422` (`GAP-051`) | **No dispatcher reads the toggles** (`PAR13-GAP-01`, `STU19-GAP-03`); email-schedule has no sender job and misses a composite index (`PAR13-GAP-01`). |
| Audit & Rate-Limit Primitives | `_log_audit` (`superadmin_router.py:154-182` → `audit_events`), `IdempotencyManager` (v1), `middleware/rate_limiter.py` | Available to reuse if an admin announcement endpoint is approved (`ADM15-GAP-05`). |

---

## D. Feature Inventory (Existing vs. Proposed)

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Admin Announcement Composer | Draft title, body, severity (`info`/`maintenance`/`critical`), CTA deep link | SuperAdmin → `New Announcement` → preview → confirm → send | Validated content; explicit audience & channel review; idempotent send; audited | **Not implemented (P3)** | None — proposed `POST /api/superadmin/announcements` | SuperAdmin JWT | No endpoint, model, or UI (`ADM15-GAP-01`) |
| Audience Targeting & Estimate | Target parents/students by exam & plan tier; preview recipient count | Select audience filters → `Estimate Reach` | Server-computed count; never exposes other users' PII in composer | **Not implemented (P3)** | Proposed `POST /api/superadmin/announcements/estimate` | SuperAdmin JWT | Not implemented (`ADM15-GAP-05`) |
| Announcement History & Delivery Status | Track draft/scheduled/sent/failed announcements & delivery counts | View `Announcements` list → open detail | Real persisted status (`queued`/`sent`/`failed`), sent/failed counts, actor, timestamp | **Not implemented (P3)** | Proposed `GET /api/superadmin/announcements`, `GET /announcements/{id}` | SuperAdmin JWT | Not implemented (`ADM15-GAP-05`) |
| In-App User Inbox & Banners | Students/Parents read announcements & mark read | User opens Notification Bell / Maintenance banner | Real unread count, mark-read persistence, role-scoped deep links | **Not implemented (P3)** (only v1 `/messages` behind `GAP-01`) | Proposed `/api/notifications*` + `/api/v1` auth unification (`GAP-01`) | Student/Parent self | No canonical `/api/*` inbox (`PAR13-GAP-05`, `STU19-GAP-05`) |
| Email Channel Delivery | Send announcement emails via SMTP with consent & throttling | Toggle `Email` channel on composer (if configured) | Uses `delivery_service.build_email_provider()`; honest `503`/partial-failure reporting; transactional vs promotional consent | **Backend provider ready; broadcast sender Not implemented (P3)** | `delivery_service.py` + background job | SuperAdmin JWT | No batch sender, throttle, or consent check (`ADM15-GAP-03`) |
| Push Notifications | FCM/APNs device push | Toggle Push | **Out of scope (`GAP-051`)** — rejected `422` today | **Not implemented / Disabled by policy** | None | — | Keep disabled unless owner changes `GAP-051` (`PAR13-GAP-06`) |
| SuperAdmin Operational Alerts | Alert admins on payment failure spike, AI `503` outage, or new PYQ report | Admin receives in-app/email alert → opens relevant admin page | Deduplicated, rate-limited alerts linking to `ADM-09`/`ADM-13`/`ADM-18` | **Not implemented (P2 if required for launch)** | Proposed `admin_alerts` + SMTP/in-app | SuperAdmin JWT | Silent failures today (`ADM13-GAP-02`, `ADM15-GAP-04`) |

---

## E. Screen-by-Screen Documentation (Proposed — Requires Owner Approval)

### E.1 `AdminAnnouncementsPage` (Proposed Web `/superadmin/announcements` · Flutter `/superadmin/announcements`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminAnnouncementsPage` (new Web & Flutter — **do not build until backend endpoints are approved & implemented**) |
| **2. Screen purpose** | Compose, target, confirm, and audit platform announcements and view delivery outcomes |
| **3. Entry point** | SuperAdmin shell → Engagement/System group → `Announcements` (`/superadmin/announcements`) |
| **4. Navigation destination** | Announcement row → `AnnouncementDetailSheet` (recipient/delivery summary + audit actor); operational alert → `ADM-09` / `ADM-13` / `ADM-18` |
| **5. UI layout** | Light Lavender `GlassBackground`. Header with `New Announcement` primary button. Two tabs: **Sent & Scheduled** (paginated table/cards: title, audience, channels, status pill, sent/failed counts, created by/at) and **Operational Alerts** (if approved: deduplicated system alerts with severity & deep links). Composer opens a 2-step wizard: **Step 1 Compose** (title, sanitized body, severity, optional in-app CTA route) → **Step 2 Audience & Channels** (role, exam, plan tier, live recipient estimate, Email toggle disabled with reason if SMTP unconfigured) → **Review & Confirm Dialog** |
| **6. Header and app bar** | Title `Notifications & Announcements`, subtitle *"Send targeted platform notices and review delivery status"* |
| **7. Buttons and actions** | `New Announcement`; `Estimate Reach`; `Review & Send` → `Confirm Send` (disabled until estimate loaded & content valid); `Cancel Draft`; `Copy Announcement ID` |
| **8. Forms and input fields** | `title` (3–120 chars), `body` (10–2,000 chars, plain text / sanitized markdown — no raw HTML scripts), `severity` (`info`/`maintenance`/`critical`), `cta_route?` (must start with `/parent/`, `/child/`, or `/student/` — allowlisted deep links only), `audience.roles` (`parent`/`student`), `audience.exam_type?`, `audience.plan_tier?` (`all`/`free`/`premium`), `channels` (`in_app` required if email off; `email` optional), `idempotency_key` (UUID generated per draft) |
| **9. Validation rules** | Require non-empty audience (never default silently to "everyone" without explicit selection); `Estimate Reach` required before `Send`; `critical` severity requires typed `SEND` confirmation; **never** send Push (`GAP-051`); sanitize all body text (XSS prevention) |
| **10. Loading state** | Skeleton history table; spinner on `Estimate Reach`; progress state `Queued → Sending → Sent` (never instantly claim "Delivered" before worker/provider confirms) |
| **11. Empty state** | *"No announcements sent yet"* + `Create your first announcement` CTA |
| **12. Error state** | `503` SMTP unconfigured → honest message (*"Email provider is not configured; send in-app only or configure SMTP"*); `409` duplicate `idempotency_key` → return original announcement instead of double-sending; `422` invalid CTA/audience |
| **13. Success state** | Announcement persisted with status `queued`/`sent` (per channel result), audit event `SEND_ANNOUNCEMENT` written, list refreshed |
| **14. Responsive behaviour** | Phone: stacked cards & full-screen 2-step composer sheet; Tablet/Desktop: table + `max-w-2xl` composer dialog |
| **15. Accessibility requirements** | `role="alert"` for critical preview; focus-trapped wizard/confirm dialog; status conveyed by icon + text |
| **16. API calls triggered** | **Proposed:** `POST /api/superadmin/announcements/estimate`, `POST /api/superadmin/announcements`, `GET /api/superadmin/announcements`, `GET /api/superadmin/announcements/{id}` |
| **17. Data displayed** | Announcement metadata, audience filter summary, recipient count estimate, per-channel queued/sent/failed counts, actor email, timestamps |
| **18. Permission requirements** | SuperAdmin JWT only; recipient inboxes enforce `recipient_id == caller uid` |

### E.2 Proposed Announcement Send Flow (Idempotent & Honest)

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminAnnouncementsPage
    participant API as FastAPI (proposed /api/superadmin/announcements)
    participant FS as Firestore
    participant SMTP as delivery_service (SMTP)

    A->>UI: Compose notice → select audience (Parents, NEET, All plans)
    UI->>API: POST /announcements/estimate { audience }
    API-->>UI: 200 { recipient_count: 42, email_configured: true }
    A->>UI: Review & Send → type SEND → Confirm
    UI->>API: POST /announcements { ..., idempotency_key: uuid } (SuperAdmin JWT)
    API->>FS: Check idempotency_key (return existing if duplicate — no double-send)
    API->>FS: Create announcements/{id} { status: "queued", audience, actor } + audit_events
    alt In-app channel
        API->>FS: Write notifications/{recipient_uid}/items (batched ≤450) — inbox visible immediately
    end
    opt Email channel selected
        API->>SMTP: Throttled background send via SmtpEmailProvider
        SMTP-->>API: Per-recipient success / DeliveryError
        API->>FS: Update email_sent / email_failed counts (status: "sent" | "partial_failed")
    end
    API-->>UI: 202/200 { announcement_id, status }
    UI->>A: Honest status tracker — never fake "Delivered to all" before completion
```

---

## F. API Documentation

### F.1 Existing Related Endpoints (Verified — None Provide Admin Announcements)

| Method | Endpoint | Auth & Role | Purpose Today | Why Not Admin Announcements |
|---|---|---|---|---|
| `GET` / `PUT` | `/api/parent/notifications/settings` | Parent self (`_enforce_parent_ownership`) | Stores 9 parent preference booleans (`parent_dashboard_router.py:261-323`) | Preferences only; no dispatcher or admin send |
| `POST` | `/api/parent/reports/email-schedule` | Parent self | Writes `report_schedules` doc (`:148-259`) | Orphan schedule — no sender job (`PAR13-GAP-01`) |
| `POST` | `/api/v1/simulated-calls` · `GET /api/v1/messages` · `POST /api/v1/messages/{id}/read` | Firebase `Principal` (`teacher`/`admin` sender; owner recipient) | v1 simulated audio calls & message inbox (`communication_router.py:45-246`) | **Blocked by `GAP-01`** for SuperAdmin HS256 JWTs; teacher-call model |
| `POST` | `/api/superadmin/announcements*` | — | — | **DOES NOT EXIST** (any call returns `404`) |

### F.2 Proposed Endpoints — **NOT IMPLEMENTED (Require Owner Approval)**

| Method | Proposed Endpoint | Auth & Role | Request Body | Proposed Success Response | Proposed Error Responses |
|---|---|---|---|---|---|
| `POST` | `/api/superadmin/announcements/estimate` | SuperAdmin JWT | `{ audience: { roles: ["parent"\|"student"], exam_type?: str, plan_tier?: "all"\|"free"\|"premium" } }` | `200` → `{ status: true, recipient_count: 42, email_configured: true, push_enabled: false }` | `401`, `403`, `422` |
| `POST` | `/api/superadmin/announcements` | SuperAdmin JWT | `{ title: str (3..120), body: str (10..2000), severity: "info"\|"maintenance"\|"critical", cta_route?: str, audience: {...}, channels: { in_app: bool, email: bool }, scheduled_for?: ISO, idempotency_key: str (UUID) }` | `201`/`202` → `{ status: true, announcement_id, status: "queued"\|"scheduled", recipient_count }` | `401`, `403`, `409` duplicate key, `422` validation, `503` email requested but unconfigured |
| `GET` | `/api/superadmin/announcements` | SuperAdmin JWT | `status?`, `limit?` (1–100), `offset?` / `cursor?` | `200` → `{ status: true, total, items: [...] }` | `401`, `403` |
| `GET` | `/api/superadmin/announcements/{announcement_id}` | SuperAdmin JWT | Path `announcement_id` | `200` → announcement + per-channel delivery summary + audit actor | `401`, `403`, `404` |
| `GET` | `/api/notifications` · `POST /api/notifications/{id}/read` · `GET /api/notifications/unread-count` *(user inbox — `PAR-13`/`STU-19`)* | Student/Parent self | `limit?`, `cursor?`, `unread_only?` | Paginated caller's notifications only | `401`, `403` (cross-user) |

---

## G. Database Documentation

### G.1 Existing Collections (Verified)

| Collection | Fields | Relevance |
|---|---|---|
| `notification_settings` | `{parent_id}` → 9 preference booleans (`missed_days_alert`, `daily_summary`, `test_completion`, `schedule_milestones`, `weekly_report`, `low_performance_alert`, `achievement_notifications`, `email_notifications`, `push_notifications`) | **Written, never read by any dispatcher** (`PAR13-GAP-01`) |
| `report_schedules` | `parent_id`, `child_id`, `email`, `frequency`, `created_at` | Orphan weekly email schedule; missing composite index (`PAR13-GAP-01`) |
| `audit_events` | `id`, `timestamp`, `actor`, `action`, `detail`, `outcome` | Reuse for `SEND_ANNOUNCEMENT` audit if approved |
| v1 `messages` / `simulated_calls` (Repository) | `MessageKind.announcement`, deliveries | Separate `/api/v1` Firebase-auth store (`GAP-01`) — do not mix silently |

### G.2 Proposed Collections — **NOT IMPLEMENTED (Require Schema & Rules Approval)**

| Proposed Collection | Document ID | Proposed Fields | Ownership & Security |
|---|---|---|---|
| `announcements` | `ann_<hex12>` | `announcement_id`, `title`, `body` (sanitized), `severity`, `cta_route?`, `audience` (map), `channels` (map), `status` (`draft`/`scheduled`/`queued`/`sending`/`sent`/`partial_failed`/`failed`), `recipient_count`, `in_app_sent`, `email_sent`, `email_failed`, `idempotency_key` (unique), `created_by`, `created_at`, `sent_at?`, `updated_at` | SuperAdmin-only read/write via FastAPI; unique index on `idempotency_key`; index `(status ASC, created_at DESC)` |
| `notifications` *(or `notifications/{uid}/items`)* | `ntf_<hex12>` | `recipient_id`, `recipient_role`, `announcement_id?`, `kind`, `title`, `body`, `deep_link?`, `read` (bool), `created_at`, `read_at?` | **Strict ownership:** `recipient_id == caller uid` on every read/mark-read; index `(recipient_id ASC, created_at DESC)` & `(recipient_id ASC, read ASC, created_at DESC)` |
| `admin_alerts` *(optional P2)* | `alt_<dedupe_hash>` | `alert_type` (`payment_failure_spike`/`ai_outage`/`pyq_report`), `severity`, `summary`, `target_route`, `dedupe_key`, `occurrence_count`, `first_seen_at`, `last_seen_at`, `acknowledged_by?` | SuperAdmin-only; dedupe window prevents alert spam |

---

## H. Flutter Implementation Specification (No Code — Build Only After Backend Approval)

1. **Prerequisite gate:** Do **not** build `AdminAnnouncementsPage` or user inbox screens against mocks presented as live. First obtain owner approval for the endpoints in §F.2 (or decide to defer `ADM-15` post-MVP per P3).
2. **If approved — DTOs (`features/superadmin/data/dtos/admin_announcement_dtos.dart`):**
   - `AnnouncementAudienceDto` (`roles`, `examType`, `planTier`), `AnnouncementEstimateDto` (`recipientCount`, `emailConfigured`, `pushEnabled = false`), `CreateAnnouncementRequestDto` (`title`, `body`, `severity`, `ctaRoute`, `audience`, `channels`, `idempotencyKey`), `AdminAnnouncementDto` (status, counts, actor, timestamps).
3. **Repository & Controllers:**
   - `SuperAdminRepository.estimateAnnouncementReach`, `sendAnnouncement` (generates/persists one `idempotencyKey` UUID per composer session so retries never double-send), `getAnnouncements`, `getAnnouncementDetail`.
   - `AdminAnnouncementsController` (autoDispose): 2-step wizard state, debounced reach estimation, `SEND` typed confirmation for `critical` severity, honest `queued`/`sending`/`sent`/`partial_failed` status tracking.
4. **UI (`admin_announcements_page.dart`):**
   - Light Lavender `GlassCard` history list + 2-step composer sheet; Email toggle disabled with subtitle when `emailConfigured == false`; **no Push toggle** (`GAP-051`).
   - Deep-link validation: only allow internal `/parent/...`, `/child/...` routes that exist in `AppRoutes`.
5. **If user inbox is approved (`PAR-13`/`STU-19`):**
   - Shared `features/notifications/` module with role-scoped `NotificationInboxPage`, unread badge on `ParentShellPage`/`ChildShellPage`, mark-read persistence, and deep-link navigation.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Owner scope decision (gate):** Decide whether `ADM-15` is deferred post-MVP (P3) or required for launch (e.g. maintenance notices / admin operational alerts P2) | Recorded scope decision — no speculative code | `ADM-00` approved |
| **2** | **Unify notification storage & dispatcher foundation (if approved):** Fix `PAR13-GAP-01` (composite index, validated email schedule, dispatcher reading `notification_settings`); choose canonical `/api/*` inbox vs resolving `GAP-01` for `/api/v1/messages` | Working notification persistence & consent-aware delivery foundation | `PAR-13`, `STU-19`, `ADM-06` (`GAP-01`) |
| **3** | **Implement SuperAdmin announcement endpoints (if approved):** `estimate`, idempotent `POST`, paginated `GET` list/detail, `announcements` collection, audit events, SMTP throttle + background sender, RBAC & duplicate-send tests | Secure, idempotent, audited admin broadcast API | Step 2; owner approval |
| **4** | **Implement user inbox & operational admin alerts (if approved):** `/api/notifications*` with strict `recipient_id == uid`, unread count, deep links; optional `admin_alerts` for `ADM-09`/`ADM-13`/`ADM-18` events | Users & admins receive real, deduplicated notifications | Step 3 |
| **5** | **Build Web & Flutter Announcements UI + User Inbox:** 2-step composer with reach estimate & `SEND` confirm, status tracking, Light Lavender theme, inbox screens, widget/E2E tests | Complete Notifications & Announcements on Web & Flutter | `ADM-01` Steps 4–5, Steps 3–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Endpoint existence (current state) | Backend API | Call `POST /api/superadmin/announcements` today | Returns `404` (confirms Not implemented — do not claim complete) |
| RBAC on admin announcements (once built) | Backend security | Student/Parent JWT calls `/estimate`, `POST`, `GET /announcements*` | All return `403`; unauthenticated → `401` |
| Idempotent send / double-tap / retry | Backend integration | Submit `POST /announcements` twice with same `idempotency_key` | Exactly **one** `announcements` doc and one set of recipient notifications created; second call returns original `announcement_id` (`200`/`409`) |
| Audience targeting isolation | Backend integration | Target `role=student, exam_type=NEET` → inspect `notifications` written | Only NEET students receive rows; JEE/Parent users never see them; `GET /api/notifications` for User B never returns User A's rows (`403` on cross-user mark-read) |
| SMTP unconfigured honesty | Backend + Web/Flutter widget | Select `email: true` with no SMTP env → send | `503` (or `email` blocked at estimate with `email_configured: false`); UI never claims email delivered |
| Partial email failure | Backend integration | Mock `SmtpEmailProvider.send` failing for 2 of 5 recipients | Status `partial_failed` with `email_sent=3, email_failed=2`; in-app deliveries intact; audit records outcome |
| XSS & deep-link validation | Backend + Web DOM | Submit `<script>` in body or `cta_route: "https://evil.com"` | HTML sanitized/escaped; external/unallowlisted CTA rejected `422` |
| Push policy (`GAP-051`) | Backend API + UI | Attempt `push: true` channel | Rejected `422` (or Push control absent/disabled with honest note) |
| Light Lavender & responsive | Golden + device | Render Announcements & Inbox at `360×800` & `1440×900` | Responsive Light Lavender UI with accessible confirm dialog |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM15-GAP-01` (P3 — Admin Notifications & Announcements are entirely unimplemented across backend, Web, and Flutter):**
   - **Evidence:** `MODULE_ROADMAP.md:108` marks ADM-15 **Not implemented**. None of the 36 `/api/superadmin/*` endpoints (`superadmin_router.py`) handle announcements or broadcasts; grep finds 0 announcement/broadcast matches in `Frontend_Website/src/superadmin/` and no composer/inbox in `Android_App/lib/`.
   - **Affected files:** New backend endpoints/models, `Frontend_Website/src/superadmin/`, `Android_App/lib/features/superadmin/` & `features/notifications/`.
   - **Required fix:** Obtain owner scope decision (Step 1); if approved, implement Steps 2–5.

2. **`ADM15-GAP-02` (P2 — Existing `/api/v1` communication & message inbox cannot be reused by SuperAdmin due to dual-auth and teacher scope):**
   - **Evidence:** `communication_router.py:45-246` (`/api/v1/simulated-calls`, `/api/v1/messages`) uses `core.security.get_current_principal` (Firebase ID tokens, `ROLES = ("student","teacher","parent","admin")`, `core/security.py:31, 81-82`), which rejects custom HS256 SuperAdmin JWTs and coerces `"superadmin"` to `"student"` (`GAP-01`, `ADM06-GAP-01`). It models teacher-to-class audio calls, not platform-wide admin broadcasts.
   - **Affected files:** `Backend/routers/communication_router.py`, `Backend/core/security.py`, `Backend/services/simulated_call_service.py`.
   - **Required fix:** Do not wire SuperAdmin Flutter to `/api/v1/*`; either unify auth (`GAP-01`) or implement canonical `/api/superadmin/announcements` + `/api/notifications`.

3. **`ADM15-GAP-03` (P1/P2 — Notification preferences & email schedules have no dispatcher, and SMTP provider is unused for notifications):**
   - **Evidence:** `parent_dashboard_router.py:261-323` stores 9 toggles never read by any alert job (`PAR13-GAP-01`, `STU19-GAP-03`); `:148-259` writes `report_schedules` with no sender cron and a missing composite index; `delivery_service.py:110-140` (`SmtpEmailProvider`/`TwilioSmsProvider`) is used only for OTP/password reset (`verification_service.py`).
   - **Affected files:** `Backend/routers/parent_dashboard_router.py`, `Backend/services/delivery_service.py`, scheduled jobs.
   - **Required fix:** Build a consent-aware notification dispatcher and scheduled email job before offering email announcements (Step 2).

4. **`ADM15-GAP-04` (P2 — No operational alerting for SuperAdmins on payment failures, AI outages, or new content reports):**
   - **Evidence:** Payment failures (`PAR15-GAP-03`), Gemini `503` spikes (`ADM13-GAP-02`), and new `pyq_reports` (`ADM-18`) are only visible if an admin manually opens the portal — no `admin_alerts`, email, or in-app admin notification exists.
   - **Affected files:** `Backend/routers/{payment_router,superadmin_router}.py`, `Backend/services/ai_contract.py`.
   - **Required fix:** If operational alerting is required for launch, add deduplicated `admin_alerts` (Step 4).

5. **`ADM15-GAP-05` (P3 — No persistence, audience targeting, idempotency, consent, or audit model for broadcasts):**
   - **Evidence:** No `announcements` or canonical `/api/*` `notifications` collection exists; no idempotency key, audience estimator, unsubscribe/promotional-consent check, or deep-link allowlist exists.
   - **Affected files:** Proposed models, Firestore collections, `firestore.indexes.json`.
   - **Required fix:** Implement §F.2 / §G.2 with unique `idempotency_key`, strict recipient ownership, and sanitized content.

6. **`ADM15-GAP-06` (P3 — Zero Web/Flutter UI and zero tests for Notifications & Announcements):**
   - **Evidence:** `SuperadminPanel.tsx:25-40` has no Announcements destination; Flutter has no inbox or admin composer; no backend or frontend tests cover admin announcements.
   - **Affected files:** `Frontend_Website/src/superadmin/`, `Android_App/lib/features/`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 after backend approval, with Section J tests.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Defer promotional broadcasts post-MVP (P3):** Prioritize transactional/operational notices (maintenance mode, schedule changes, payment receipts) over marketing broadcasts for the initial Flutter release.
- **In-app inbox first, email second:** Ship a canonical `/api/*` in-app inbox with real unread counts before enabling bulk email, avoiding SMTP deliverability/spam risk at launch.
- **Keep Push disabled (`GAP-051`):** Revisit FCM/APNs only as a separately approved phase with device-token registration and privacy review.

---

## Unresolved Questions for Owner

1. **Scope & priority:** Should `ADM-15` remain **deferred post-MVP (P3)**, or do you want **maintenance/system notices** and/or **SuperAdmin operational alerts** (payment/AI/report alerts) in the initial release (P2)?
2. **Channel scope:** Is an **in-app notification inbox** sufficient for v1, or is **SMTP email broadcast** also required at launch?
3. **Architecture choice:** Build canonical `/api/superadmin/announcements` + `/api/notifications` on the existing HS256 `/api/*` stack (recommended), or unify `/api/v1` Firebase auth (`GAP-01`) first?
