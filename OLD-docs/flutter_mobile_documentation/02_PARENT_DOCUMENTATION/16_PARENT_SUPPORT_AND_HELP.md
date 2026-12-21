# PAR-16 — Parent Support & Help

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `PAR-16` |
| **Module Name** | Support & Help (Account Recovery, Parent FAQ / Self-Help, Contact & Escalation, About & Diagnostics) |
| **Persona** | Parent (shared recovery/ticketing infrastructure with Student `STU-20`, but distinct Parent-only workflows: OTP password reset, child-linking help, billing/refund escalation) |
| **Priority** | **P1** (**Web Parent password reset cannot be completed in production** — code/new-password inputs render only when `res.data.code` is returned, which the backend sends **only in dev** `PAR16-GAP-01`; **Flutter Parent Forgot Password falsely claims backend reset is unsupported** and tells locked-out parents to "contact platform support" when **no support channel exists anywhere** `PAR16-GAP-02`) |
| **Dependencies** | `PAR-01` (`01_PARENT_AUTHENTICATION.md`), `PAR-04` (`PAR04-GAP-02` child-link OTP gap), `PAR-08` / `PAR-11` (briefing & insight Premium help), `PAR-13` (notification help), `PAR-14` / `PAR-15` (billing & payment escalation), `STU-01` (auth), `STU-20` (`20_STUDENT_HELP_AND_SUPPORT.md` — shared `STU20-GAP-01..05` report/FAQ/ticket gaps), `PAR-17` (Navigation Map), Phase 5 `04_SHARED_MODULES/AUTHENTICATION.md` & `ERROR_HANDLING.md` |
| **Current implementation status** | **Backend:** Parent OTP password recovery (`POST /api/auth/password/forgot`, `POST /api/auth/password/reset`) **is implemented** with enumeration-safe responses, SHA-256 code hashing, 10-minute expiry and single-use semantics — but lacks endpoint rate limiting / attempt lockout and performs non-atomic password + code-used writes (`PAR16-GAP-05`); **zero** support-ticket, Parent FAQ, or Parent report endpoints exist (`pyq_reports` is Student-only `403` for Parents) (`PAR16-GAP-04`, `STU20-GAP-05`) · **Web:** Parent Forgot Password UI in `LandingAndAuth.tsx` **breaks in production** because code/new-password inputs are gated on `resetDevCode` (`PAR16-GAP-01`); Parent Portal has **no Help & Support tab or contact link** (`HelpCircle` imported at `ParentPortal.tsx:37` and never used) (`PAR16-GAP-03`) · **Flutter:** `ParentForgotPasswordPage` is a static **"Feature Unavailable"** stub with **0 network calls** and a widget test asserting the false stub (`PAR16-GAP-02`); **no Help & Support / FAQ / Contact / About screen or route**, and `pubspec.yaml` lacks `url_launcher` / `package_info_plus` (`PAR16-GAP-03`) |
| **Source files analysed** | `Backend/routers/login_router.py` (`:1149-1201`), `Backend/services/verification_service.py` (`:390-507`), `Backend/routers/parent_dashboard_router.py` (`:296-309`), `Frontend_Website/src/pages/LandingAndAuth.tsx` (`:639-685`, `:1732`, `:1915-1988`), `Frontend_Website/src/pages/ParentPortal.tsx` (`:37`, `:155-164`, `:844-908`, `:2027-2215`), `Android_App/lib/features/parent/presentation/pages/parent_forgot_password_page.dart` (`:10-88`), `Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart` (`:375-399`, `:680-749`), `Android_App/lib/router/routes.dart`, `Android_App/pubspec.yaml`, `Android_App/test/features/parent/parent_pages_test.dart` (`:340-359`), `Backend/tests/` (grep for password reset & support tests) |

---

## B. Module Purpose

Support & Help ensures a Parent can resolve problems without abandoning the platform — especially when **locked out of their account**, **unable to link a child**, **confused about Premium briefings/limits**, or **missing a payment credit**.

Specifically, this module must:
1. Let a locked-out Parent reset their password via emailed OTP on **both Web and Flutter** (the backend already supports this).
2. Provide accurate, role-aware self-help (FAQ / guided troubleshooting) for Parent-only tasks: linking a child, scheduling diagnostic tests, understanding Free vs. Premium briefings, and reconciling payments.
3. Provide an **honest, working escalation channel** (verified support email via `mailto:` and/or a real backend support-ticket system) — never a dead "Contact Support" button or a false claim that backend recovery is unavailable.
4. Expose non-sensitive app/session diagnostics (app version, build, parent UID, active child ID) so support can investigate quickly without exposing secrets.

**Expected outcome:** A Parent on Web or Flutter can recover their account end-to-end, find accurate help for Parent workflows, and reach a real support channel with diagnostic context attached.

---

## C. Existing Application Analysis

### C.1 Parent Password Recovery (Backend Ready — Both Frontends Broken)

**Backend (`Backend/routers/login_router.py:1149-1201`, `Backend/services/verification_service.py:390-507`):**
- `POST /api/auth/password/forgot` (`login_router.py:1164-1183`, public/unauthenticated by design):
  - Body: `ForgotPasswordRequest { email: EmailStr }`.
  - `send_password_reset_code` (`verification_service.py:390-453`):
    - Normalizes email, looks up Firebase Auth user (`:404-410`) and checks `parents/{uid}` exists (`:413`).
    - **Enumeration-safe (`GAP-023`):** unknown or non-parent emails receive the identical `200 {"message": "Password reset code sent to your email"}` without creating a code (`:414-416`).
    - Generates a 6-character code, supersedes previous `password_reset` codes (`:419`), stores **only SHA-256 `code_hash`** in `verification_codes` with `expires_at = now + 10 min`, `used: False` (`:420-429`).
    - Sends via `delivery_service.build_email_provider()` (`:432-440`); on delivery failure marks code superseded and raises (`:441-444`); in production without a provider marks `not_configured` and raises (`:445-448`).
    - Returns `{"message": ...}` and adds `"code"` **only when `_is_dev_environment()` is true** (`:450-453`).
- `POST /api/auth/password/reset` (`login_router.py:1186-1201`, public):
  - Body: `ResetPasswordRequest { email: EmailStr, code: str (4–10 chars), new_password: str (8–100 chars) }`.
  - `reset_password_with_code` (`verification_service.py:461-507`): validates code hash + `type="password_reset"` (`:470-479`), rejects `used`/`superseded`/expired codes (`:482-487`), resolves Firebase Auth `uid`, updates `parents/{uid}.password_hash` (`:496-499`), marks code `used: True` (`:500`), returns `{"message": "Password updated successfully. Please log in with your new password."}`.
  - **Security gaps (`PAR16-GAP-05`):** Neither endpoint has rate limiting / IP throttling / failed-attempt lockout; the password update (`:497`) and code `used` update (`:500`) are **not in a Firestore transaction/batch**, so a crash between them leaves a changed password with a still-valid code. (Also note: `reset_password_with_code` updates the Firestore `password_hash` but does **not** call `auth_client.update_user(uid, password=...)` — if any login path verifies against Firebase Auth's password rather than `parents/{uid}.password_hash`, confirm which credential store `/api/auth/login/parent` checks — see Section K Unresolved Questions.)

**Web (`Frontend_Website/src/pages/LandingAndAuth.tsx:639-685`, `:1915-1988`):**
- `handleSendResetCode` (`:649-666`) calls `POST /api/auth/password/forgot` and sets `resetDevCode` **only if `res.data?.code` exists** (`:660`).
- `handleResetPassword` (`:668-685`) calls `POST /api/auth/password/reset`.
- **Confirmed P1 bug (`PAR16-GAP-01`):** The code input, new-password input, and `Reset Password` button are wrapped in **`{resetDevCode && (...)}`** (`:1945-1969`). In production, the backend never returns `code` (`verification_service.py:451-452`), so `resetDevCode` stays `null` and **the form to enter the emailed code never appears**. The parent receives the email and is stuck on *"Password reset code sent to your email."*
- **Additional Web UX bug:** When an unknown email is submitted, the backend returns the generic success message without `code`; in dev `resetDevCode` stays `null`, so the code inputs also stay hidden.
- Styling of the panel (`:1919-1987`) uses dark `bg-sky-950/20`, `bg-slate-950`, `text-white`, `bg-slate-800`.

**Flutter (`Android_App/lib/features/parent/presentation/pages/parent_forgot_password_page.dart:10-88`):**
- **Confirmed P1 bug (`PAR16-GAP-02`):** Renders a static amber `"Feature Unavailable"` pill, `"Password Reset Not Available"`, and *"Self-service password reset is not supported by the backend service. Please contact platform support to recover access to your parent account."* — **factually false** (the backend endpoints above exist and are used by Web). There is **no email field, no OTP field, and no API call**.
- Worse, it instructs locked-out parents to *"contact platform support"* — yet **no support email, phone, URL, or ticket screen exists anywhere in the app or backend**.
- Uses dark tokens `DesignTokens.textPrimaryDark` / `textSecondaryDark` (`:55`, `:64`).
- `Android_App/test/features/parent/parent_pages_test.dart:347-358` (`ParentForgotPasswordPage Tests (Gap #3 Backend Unavailable)`) **asserts the false stub** (`find.text('Password Reset Not Available')`, `find.text('Feature Unavailable')`), locking the bug in.

### C.2 Parent Portal Help & Contact Surfaces

- **Web (`Frontend_Website/src/pages/ParentPortal.tsx`):**
  - Imports `HelpCircle` from `lucide-react` (`:37`) but **never renders it** (unused import — confirmed by grep: 1 match, the import itself).
  - Tab bar (`:844-908`) has `Overview`, `Reports`, `Goals`, `Assignments`, `Billing`, `Profile & Settings`, `Diagnostic Tests` — **no Help & Support tab**.
  - `Profile & Settings` (`:2027-2215`) renders only Child Profile Details, Parent Session Isolation + Logout, and Notification Preferences. No FAQ, documentation link, support email, or app version.
  - `StudentTestsAndCbt.tsx:704` (Student portal) tells users *"contact support if the problem persists"* with no link or address.
- **Flutter (`Android_App/lib`):**
  - `router/routes.dart` defines **no** `/parent/help`, `/parent/support`, `/parent/faq`, or `/parent/about` route.
  - `ParentSettingsPage` `_QuickActionsCard` (`parent_settings_page.dart:680-749`) contains only `Weekly Progress Report` and `Switch to Child Mode` (also missing `Subscription & Plans` — `PAR14-GAP-01`). No `Help & Support` entry.
  - `Android_App/pubspec.yaml:30-48` has **no** `url_launcher`, `package_info_plus`, or `share_plus`. Opening `mailto:`/`https:` links or reading the real app version/build requires adding approved packages (or writing platform-channel code).
- **Backend support/ticket APIs:**
  - None exist (`STU20-GAP-05`). The only user-generated issue report endpoint is `POST /api/cpyqb/questions/{question_id}/report`, which uses `resolve_student_actor` — **Parents receive `403 Forbidden`** (`STU-20` Section F.1).

### C.3 Parent-Specific Support Scenarios Not Covered Anywhere

| Parent Problem | Existing In-App Guidance | Actual Backend / Gap |
|---|---|---|
| Forgot Parent password | Web: broken prod form (`PAR16-GAP-01`); Flutter: false "unavailable" (`PAR16-GAP-02`) | `POST /api/auth/password/forgot` + `/reset` work when email provider is configured |
| Child link code / OTP not received | None | `PAR04-GAP-02`: Option B link OTP is never delivered; no troubleshooting guide or admin fallback |
| "Premium required" on Daily Briefings / Weekly AI Report | Upsell banner only (`PAR08-GAP-04/05`) | No FAQ explaining Parent plan vs. Student-owned plan inheritance (`PAR14-GAP-04`) |
| Paid but Premium not active / refund request | Web Billing has Reconcile only while in-memory `pendingOrderId` survives (`PAR15-GAP-03`) | No billing-support category, no ticket API, no verified support email |
| Push notifications toggle disabled | Subtitle says *"Not available on this platform yet"* (`parent_dashboard_router.py:302-309`, `PAR13-GAP-01/06`) | No FAQ explaining email vs. push scope |
| Broken question / wrong answer key in child's test | Student-only PYQ report (`STU-20`) | Parent cannot flag a content issue from Parent Portal (`403` on `/cpyqb/.../report`) |

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Parent Password Reset — Request Code | Send 6-char reset OTP to registered parent email | Login → `Forgot password?` → enter email → `Send Reset Code` | `200` generic message; email delivered via provider; code hashed in `verification_codes` (10-min TTL) | Backend ready · Web partial (P1) · **Flutter stub (P1)** | `POST /api/auth/password/forgot` | Public (unauthenticated) | Web prod form breaks (`PAR16-GAP-01`); Flutter false stub (`PAR16-GAP-02`); no rate limit (`PAR16-GAP-05`) |
| Parent Password Reset — Verify & Set New Password | Enter emailed 6-char code + new password (≥8 chars) | Enter code & new password → `Reset Password` → log in | `200` success; code marked used; old password replaced; user logs in with new password | Backend ready · **Web broken in prod (P1)** · **Flutter missing (P1)** | `POST /api/auth/password/reset` | Public (possession of email code) | Web hides inputs unless `res.data.code` (`PAR16-GAP-01`); non-atomic write (`PAR16-GAP-05`) |
| Parent Help & FAQ Hub | Browse/search Parent-specific guides (link child, schedule tests, briefings, billing) | Settings / More → `Help & Support` | Role-aware, accurate articles matching actual backend rules & Premium gates | **Not implemented** (P2) | None (bundled content initially; optional CMS later) | Authenticated Parent (public for pre-login FAQ) | Absent on Web & Flutter (`PAR16-GAP-03`, `STU20-GAP-05`) |
| Contact Support / Escalation | Reach human support for account lockout, child-link failure, or billing issue | Help & Support → `Contact Support` | Verified `mailto:` with prefilled diagnostics **or** persisted support ticket with reference ID | **Not implemented** (P2) | None today (`mailto:` needs no backend; ticket API needs new endpoints) | Public / Parent self | Dead-end copy on Flutter forgot-password & Web CBT (`PAR16-GAP-02/04`) |
| Parent Support Tickets & Status | Submit categorized issue (`account`, `child_linking`, `billing`, `content`, `ai`) & track resolution | Help & Support → `My Tickets` / `New Ticket` | Ticket saved with `parent_id`, category, status, admin reply; parent notified on reply | **Not implemented** (P2) | None (proposed `POST/GET /api/support/tickets*`) | Parent self; SuperAdmin queue | `pyq_reports` is Student-only (`403` for Parents) (`PAR16-GAP-04`) |
| About & Diagnostics | View app version/build, API environment, parent UID & copy safe diagnostics | Help & Support → `About` | Real version/build from package info + copyable non-sensitive diagnostic summary | **Not implemented** (P3) | Local package info (`package_info_plus` not in `pubspec.yaml`) | Authenticated | Missing on Flutter & Web (`PAR16-GAP-03`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ParentForgotPasswordPage` (Flutter `/parent/forgot-password` & Web Parent Login → Forgot Password)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `ParentForgotPasswordPage` (2-step OTP reset flow replacing the static stub) |
| **2. Screen purpose** | Allow a locked-out Parent to request an emailed reset code and set a new password using the existing `/api/auth/password/*` endpoints |
| **3. Entry point** | `ParentLoginPage` → `Forgot password?` (`AppRoutes.parentForgotPassword`); Web `LandingAndAuth.tsx` Parent Login → `Forgot password?` |
| **4. Navigation destination** | Success → `Back to Login` (`context.go(AppRoutes.parentLogin)` / collapse Web reset panel); `Need help?` → pre-login `Help & Support` / verified `mailto:` |
| **5. UI layout** | Centered `GlassCard` (`maxWidth: 440`) on Light Lavender `GlassBackground`. Step 1: email field + `Send Reset Code`. Step 2 (always shown after Step 1 `200`, **not** gated on `devCode`): 6-character code input + new-password field (with show/hide) + confirm-password field + `Reset Password` + `Resend Code` (cooldown) + `Change email`. Optional dev-only banner when `res.data.code` is present |
| **6. Header and app bar** | AppBar `Reset Password` (transparent, back button to login); step indicator `Step 1 of 2: Verify Email` → `Step 2 of 2: Set New Password` |
| **7. Buttons and actions** | `Send Reset Code` / `Resend Code` (loading spinner, 60s client cooldown, disabled while invalid email); `Reset Password` (loading spinner, disabled until code length 4–10 & password ≥8 & passwords match); `Back to Login`; `Contact Support` (`mailto:` fallback if email delivery fails) |
| **8. Forms and input fields** | `email` (keyboardType emailAddress, autofill email); `code` (6-char alphanumeric, auto-uppercase, `textCapitalization: characters`, `autofillHints: [oneTimeCode]`); `newPassword` (obscured, min 8 chars); `confirmPassword` (obscured) |
| **9. Validation rules** | Email: valid RFC email (matches backend `EmailStr`); Code: `4–10` chars (UI expects 6); Password: `8–100` chars (matches `ResetPasswordRequest`); Confirm: exact match. Never display whether an email is registered (preserve enumeration safety) |
| **10. Loading state** | Button-level `CircularProgressIndicator` + disabled inputs during request; keep entered email/code intact on error |
| **11. Empty state** | Initial Step 1 with empty email; `Send Reset Code` disabled until valid email |
| **12. Error state** | Inline rose error banner (`role="alert"`): `400` → backend `detail` (e.g. *"Invalid reset code…"*, *"Reset code has expired…"*); `422` → invalid email format; `500` (incl. email provider not configured) → *"We couldn't send the reset email right now. Please try again later or contact support."* with working support link |
| **13. Success state** | Step 1 `200`: neutral info banner *"If this email is registered to a parent account, a 6-character reset code has been sent. It expires in 10 minutes."* + auto-advance to Step 2. Step 2 `200`: green success card *"Password updated successfully."* + `Back to Login` |
| **14. Responsive behaviour** | `360×800` phone: full-width card with `24dp` padding, scrollable on keyboard open; `≥768dp`: centered `440dp` card |
| **15. Accessibility requirements** | Labels announced by TalkBack/VoiceOver; error banner `liveRegion`; OTP field supports SMS/email autofill; password visibility toggle has semantic label |
| **16. API calls triggered** | `POST /api/auth/password/forgot` (`{email}`); `POST /api/auth/password/reset` (`{email, code, new_password}`) |
| **17. Data displayed** | Masked/partial email hint (optional), expiry hint (`10 minutes`), validation & server messages; **never** display `code` outside explicit dev builds |
| **18. Permission requirements** | Public (no JWT); rate-limited server-side per IP + email once `PAR16-GAP-05` is fixed |

### E.2 `ParentHelpAndSupportPage` (Proposed — `/parent/help`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `ParentHelpAndSupportPage` |
| **2. Screen purpose** | Single Parent support hub: search FAQs, fix common Parent issues, contact support, and view app diagnostics |
| **3. Entry point** | Flutter: Settings → Quick Actions → `Help & Support` (`parent_settings_page.dart:680`), Dashboard overflow menu, and Forgot Password `Need help?`; Web: Parent Portal `Help & Support` tab / header `HelpCircle` button (wires up the unused import at `ParentPortal.tsx:37`) |
| **4. Navigation destination** | FAQ article → deep link to relevant Parent screen (e.g. `/parent/schedule-test`, `/parent/subscription`, `/parent/reports`); `Contact Support` → email composer or `NewSupportTicketSheet` (once approved); `My Tickets` (once backend exists) |
| **5. UI layout** | `CustomScrollView` / `ListView`: (1) Search bar *"Search help (e.g. link child, briefing, payment)"*; (2) Quick-action help tiles (`Account & Login`, `Linking My Child`, `Tests & Results`, `Briefings & Premium`, `Payments & Refunds`); (3) Filtered `ExpansionTile` FAQ list in `GlassCard`s; (4) `Contact Support` card (shows real response channel, no fake "24/7 live chat"); (5) `About & Diagnostics` card |
| **6. Header and app bar** | AppBar `Help & Support` with optional `History` / `My Tickets` icon (visible only when ticket API exists) |
| **7. Buttons and actions** | FAQ tile → expand/collapse + `Open related screen`; `Email Support` → opens `mailto:{SUPPORT_EMAIL}?subject=...&body={diagnostics}`; `Copy Diagnostics` → copies safe JSON to clipboard + `SnackBar`; `Retry` on any remote FAQ/config load |
| **8. Forms and input fields** | FAQ search field (client-side filter over bundled articles); if ticket API is approved: category dropdown, subject (5–120 chars), description (20–2,000 chars), optional related `order_id` / `child_id` |
| **9. Validation rules** | Search trimmed, case-insensitive; ticket subject/description length enforced on both client and server (when implemented); never attach JWTs, passwords, OTPs, or Razorpay secrets to diagnostics |
| **10. Loading state** | Static bundled FAQs render instantly (no spinner); if remote FAQ/ticket list is added, show `SkeletonLoader` rows |
| **11. Empty state** | Search with 0 matches: *"No articles match '{query}'"* + `Contact Support` button prefilled with the search query |
| **12. Error state** | If `url_launcher` cannot open a mail client: show dialog with the support email address + `Copy Email` button (never silently fail); ticket submit failure keeps draft text |
| **13. Success state** | `Diagnostics copied` / `Email app opened`; ticket created (future): show reference ID (`ticket_id`) and status `open` |
| **14. Responsive behaviour** | Phone: single-column tiles & accordions; Tablet/Desktop (`≥768dp`): 2-column category grid + wider reading column (`maxWidth: 860`) |
| **15. Accessibility requirements** | `ExpansionTile` announces expanded/collapsed state; 48dp targets; semantic headings; high-contrast deep-purple text on frosted white glass |
| **16. API calls triggered** | None for bundled FAQs / `mailto:`; future (only if approved): `POST /api/support/tickets`, `GET /api/support/tickets/mine`, `GET /api/support/faqs` |
| **17. Data displayed** | FAQ content, verified support email, app version/build (`package_info_plus` or build-time `--dart-define`), API base host (non-secret), `parent_id`, selected `child_id`, platform/OS version |
| **18. Permission requirements** | Parent session for diagnostics (`parent_id`/`child_id`); pre-login variant hides child-specific data |

### E.3 Parent Support & Account-Recovery Workflow

```mermaid
flowchart TD
    A[Parent needs help] --> B{Can Parent log in?}
    B -- No --> C[Forgot Password screen<br/>Web /parent login · Flutter /parent/forgot-password]
    C --> D[POST /api/auth/password/forgot]
    D --> E{200 OK?}
    E -- No: 500/provider error --> F[Show honest error + verified support mailto<br/>FIX PAR16-GAP-02/04]
    E -- Yes --> G[Always show code + new-password inputs<br/>FIX PAR16-GAP-01: do NOT gate on res.data.code]
    G --> H[POST /api/auth/password/reset]
    H --> I{200 OK?}
    I -- No: invalid/expired --> G
    I -- Yes --> J[Success → Back to Login]
    B -- Yes --> K[Help & Support /parent/help<br/>FIX PAR16-GAP-03]
    K --> L[Search Parent FAQs]
    L --> M{Resolved?}
    M -- Yes --> N[Deep link to Parent feature]
    M -- No --> O{Channel configured?}
    O -- Verified email --> P[mailto: with safe diagnostics<br/>version, build, parent_id, child_id]
    O -- Ticket API approved --> Q[POST /api/support/tickets<br/>FIX PAR16-GAP-04]
    O -- Neither --> R[Do NOT render fake Contact button]
```

---

## F. API Documentation

### F.1 Existing Endpoints (Verified in Source)

| Method | Endpoint | Auth & Role | Request Body | Success Response | Error Responses | Screen | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/auth/password/forgot` | **Public** (no JWT) | `{ email: EmailStr* }` | `200` → `{ "message": "Password reset code sent to your email" }` (+ `"code": "<6-char>"` **in dev only**) | `400` (invalid value), `422` (invalid email format), `500` (`"Failed to send reset code. Please try again later."` — includes email provider failure / unconfigured prod provider) | `ParentForgotPasswordPage` (Web & Flutter) | Show generic anti-enumeration info on `200`; show honest retry + support link on `500`; **always** reveal code-entry step on `200` |
| `POST` | `/api/auth/password/reset` | **Public** (no JWT) | `{ email: EmailStr*, code: str* (4–10), new_password: str* (8–100) }` | `200` → `{ "message": "Password updated successfully. Please log in with your new password." }` | `400` (`"Invalid reset code…"`, `"Reset code has expired…"`, `"Reset code has already been used"`, `"This reset code was replaced by a newer one…"`, `"New password must be at least 8 characters long."`), `422` (schema), `500` | `ParentForgotPasswordPage` Step 2 | Keep code/email in form; show exact `detail`; offer `Resend Code` on expiry |
| `POST` | `/api/cpyqb/questions/{question_id}/report` | **Student JWT only** | `{ reason, note }` | `200` | **`403` for Parent JWT** | Student PYQ only | **Not usable by Parents** (`PAR16-GAP-04`) |
| `GET`/`PUT` | `/api/parent/notifications/settings` | Parent JWT (self) | `NotificationSettings` | `200` | `403`, `422` (`push_notifications=true` unsupported) | `PAR-13` | Referenced by FAQ troubleshooting only |

### F.2 Support / FAQ / Ticket Endpoints — **NOT IMPLEMENTED**

| Proposed Capability | Status | Notes |
|---|---|---|
| `POST /api/support/tickets` | **NOT IMPLEMENTED** | No router, Pydantic model, Firestore collection, or rate limit exists. Requires owner approval before adding. |
| `GET /api/support/tickets/mine` | **NOT IMPLEMENTED** | Would return caller's own tickets (`parent_id == uid` / `student_id == uid`) newest-first. |
| `GET/POST /api/superadmin/support/tickets*` | **NOT IMPLEMENTED** | SuperAdmin queue to triage & reply (`SA-18`). |
| `GET /api/support/faqs` | **NOT IMPLEMENTED** | Prefer bundled versioned Dart/TS FAQ content first so Help works offline and without new backend surface. |
| Verified `mailto:` support address | **NOT CONFIGURED** | No `SUPPORT_EMAIL` / contact address exists in `Backend/config`, Web env, or Flutter env. Owner must supply the real support mailbox before wiring `Contact Support`. |

### Actual JSON Schemas

**`POST /api/auth/password/forgot` — Request:**
```json
{ "email": "rajesh.parent@example.com" }
```
**Response `200 OK` (production):**
```json
{ "message": "Password reset code sent to your email" }
```
**Response `200 OK` (development only — `_is_dev_environment()`):**
```json
{ "message": "Password reset code sent to your email", "code": "2LHYE4" }
```

**`POST /api/auth/password/reset` — Request:**
```json
{
  "email": "rajesh.parent@example.com",
  "code": "2LHYE4",
  "new_password": "NewSecurePass#2026"
}
```
**Response `200 OK`:**
```json
{ "message": "Password updated successfully. Please log in with your new password." }
```
**Response `400 Bad Request` (invalid / expired / used code):**
```json
{ "detail": "Reset code has expired. Please request a new one." }
```
**Response `422 Unprocessable Entity` (invalid email / short password):**
```json
{
  "detail": [
    { "type": "string_too_short", "loc": ["body", "new_password"], "msg": "String should have at least 8 characters" }
  ]
}
```

---

## G. Database Documentation

No new collections are required for password recovery or bundled FAQs. Existing collections touched by Parent Support & Help:

| Collection | Document ID | Fields (Verified in Source) | Read / Write Operations | Ownership & Security Notes |
|---|---|---|---|---|
| `parents` | `{uid}` (Firebase Auth UID) | `parent_id`, `email`, `password_hash`, `name`, `phone`, `created_at`, `updated_at`, ... | Read `exists` in `send_password_reset_code` (`verification_service.py:413`); `update({"password_hash": hash_password(new_password)})` in `reset_password_with_code` (`:497-499`) | Only the email-code holder can trigger reset; direct client SDK denied by `firestore.rules` |
| `verification_codes` | Firestore auto-ID (`.add()`) | `email` (normalized str), `code_hash` (SHA-256 hex), `type` (`"password_reset"` / email / phone / link types), `created_at` (ISO UTC str), `expires_at` (ISO UTC str, +10 min), `used` (bool), `superseded` (bool, set on resend/failure), `used_at` (ISO str), `delivery_status` (`pending`/`sent`/`failed`/`not_configured`), `delivery_provider?` | Query `.where("email","==",email).where("code_hash","==",hash).where("type","==","password_reset").limit(1)` (`:470-477`); `.add()` on request (`:421`); `update({"used": True, "used_at": ...})` on reset (`:500`) | Plaintext code is **never** stored. Composite index `(email, code_hash, type)` required in real Firestore (`firestore.indexes.json` currently lacks it — verify deployment indexes). No attempt counter / rate-limit fields exist (`PAR16-GAP-05`). |
| `pyq_reports` | Auto-ID / `rep_<hex8>` | `question_id`, `student_id`, `reason`, `note`, `status`, `created_at`, ... | Student-only write; SuperAdmin read/resolve | **Not accessible to Parents** (`STU20-GAP-01..04`) |
| `support_tickets` *(proposed)* | `tkt_<hex>` | `ticket_id`, `requester_id`, `requester_role`, `category`, `subject`, `description`, `diagnostics` (safe map), `status`, `created_at`, `updated_at`, `replies[]` | **Does not exist** — requires schema & rules design if approved | Must enforce `requester_id == caller uid` on read/write |

**Required Firestore index check:** `verification_codes` uses a 3-field equality query (`email` + `code_hash` + `type`). `firestore.indexes.json` (root) currently lists only `learning_materials`, `mind_maps`, and `learning_sessions` — confirm whether `verification_codes` indexes were created manually in the Firebase console (`NOT VERIFIED — requires further investigation`).

---

## H. Flutter Implementation Specification (No Code)

1. **Replace the Flutter Forgot Password stub (`PAR16-GAP-02`):**
   - Convert `ParentForgotPasswordPage` (`parent_forgot_password_page.dart`) from a `StatelessWidget` static notice into a Riverpod `ConsumerStatefulWidget` / `ParentPasswordResetController` (`StateNotifier`).
   - Add `forgotPassword({required String email})` and `resetPassword({required String email, required String code, required String newPassword})` to the auth remote data source & repository (`features/auth/...`), calling `/api/auth/password/forgot` and `/api/auth/password/reset` via the existing Dio client **without** attaching an expired JWT (public endpoints).
   - Two-step state machine (`enterEmail` → `enterCodeAndPassword` → `success`), always advancing to Step 2 on `200` (never gate on `code` in response), preserving form values on `400`/`500`.
   - Replace dark `DesignTokens.textPrimaryDark` / `textSecondaryDark` with Light Lavender glass tokens.
2. **Fix Web production password reset (`PAR16-GAP-01`):**
   - In `Frontend_Website/src/pages/LandingAndAuth.tsx:1945`, change `{resetDevCode && (` to `{resetMsg && !resetDone && (` (i.e. show code/new-password inputs whenever the forgot request succeeded, regardless of whether `res.data.code` exists).
   - Keep the `DEV ONLY` code badge strictly behind `resetDevCode != null`; clear `resetDevCode` on email change / mode switch.
   - Re-theme the reset panel (`:1919-1987`) from `bg-sky-950`/`bg-slate-950` to Light Lavender frosted glass (`PAR16-GAP-06`).
3. **Harden recovery endpoints (`PAR16-GAP-05`):**
   - Add per-IP and per-email rate limiting (e.g. 5 `/password/forgot` requests per 15 min, 10 failed `/password/reset` attempts per 15 min → `429 Too Many Requests`) and an `attempts` counter / lockout on `verification_codes`.
   - Wrap the `parents/{uid}` password update and `verification_codes` `used=True` update in a single Firestore transactional/batch write (after verifying the code inside the transaction).
   - Confirm with backend owner whether Firebase Auth's password should also be updated (`auth_client.update_user`) or whether parent login exclusively verifies `parents/{uid}.password_hash` (see Unresolved Questions).
4. **Build the Parent Help & Support hub (`PAR16-GAP-03`):**
   - Create `features/parent/presentation/pages/parent_help_and_support_page.dart` + route `/parent/help` (`AppRoutes.parentHelp`) and add a `Help & Support` tile to `ParentSettingsPage._QuickActionsCard` (`parent_settings_page.dart:680`) alongside the missing `Subscription & Plans` tile (`PAR14-GAP-01`).
   - On Web, add a `Help & Support` tab/button in `ParentPortal.tsx` (using the already-imported `HelpCircle` at `:37`) rendering a shared Parent FAQ component.
   - Store Parent FAQs as typed, versioned local content (`ParentFaqItem { id, category, question, answer, relatedRoute }`) covering: password reset, child linking (`PAR04-GAP-02` workaround), scheduling diagnostic tests (`PAR-07`), Free vs. Premium briefings & student-owned plans (`PAR-08`/`PAR-14`), payment reconciliation (`PAR-15`), and push-notification scope (`PAR-13`).
5. **Contact channel & diagnostics (`PAR16-GAP-03/04`):**
   - **Do not** render `Contact Support` until the owner supplies a verified support email (`SUPPORT_EMAIL`) or approves a ticket backend.
   - For email support: request approval to add `url_launcher` (for `mailto:`/`https:`) and `package_info_plus` (for real version/build) to `Android_App/pubspec.yaml` (neither is currently present). Pre-fill subject `[Parent Support] {category}` and body with safe diagnostics (`app_version`, `build_number`, `platform`, `api_host`, `parent_id`, `child_id`) — **never** include tokens, passwords, OTPs, or payment secrets.
   - Provide a fallback dialog showing the support email with a `Copy` button if no mail app is installed.
   - If in-app ticketing is approved later, implement `POST /api/support/tickets` + `GET /api/support/tickets/mine` + SuperAdmin queue (`SA-18`) with category enum (`account_access`, `child_linking`, `billing`, `test_content`, `ai_briefing`, `other`), length caps, dedupe/rate limits, and `requester_id == uid` authorization.

---

## I. Implementation Steps

| Step | Task | Expected Output | Dependencies |
|---|---|---|---|
| **1** | **Fix Web production reset form (`PAR16-GAP-01`):** Gate code/new-password inputs on request success (`resetMsg`), not `resetDevCode`; verify in a production-mode build (`import.meta.env.DEV === false`) | Parent can request a code and enter it on Web in production | `PAR-01`; frontend-only fix |
| **2** | **Harden reset API (`PAR16-GAP-05`):** Add rate limits, attempt lockout, and atomic code-consume + password update; add backend pytest coverage for forgot/reset (currently 0 tests) | Brute-force & replay resistant recovery with `200`/`400`/`429` tests passing | `PAR-01`; owner approval for backend edits |
| **3** | **Replace Flutter Forgot Password stub (`PAR16-GAP-02`):** Implement 2-step OTP reset via `/api/auth/password/*`, add data-source/repo methods, update `parent_pages_test.dart:347-358` to test real request/verify/success/error flows, apply Light Lavender theme | Locked-out Parent can reset password on Android/iOS | Step 2 |
| **4** | **Build Parent Help & Support screen (`PAR16-GAP-03`):** Add `/parent/help` route, `Help & Support` Quick Action in Settings (+ `Subscription & Plans` per `PAR14-GAP-01`), Web Help tab using `HelpCircle`, searchable bundled Parent FAQs with deep links | Parent can self-serve accurate answers on Web & Flutter; no dark panels | `PAR-04`, `PAR-07`, `PAR-08`, `PAR-13`, `PAR-14`, `PAR-15` content inputs |
| **5** | **Wire verified Contact & About (`PAR16-GAP-03/04`):** Obtain real support email from owner; (with approval) add `url_launcher` + `package_info_plus`, implement `Email Support` + safe `Copy Diagnostics` + fallback copy-email dialog | Working escalation path — zero dead buttons | Owner provides `SUPPORT_EMAIL`; dependency approval |
| **6** | **(Optional, requires approval) Parent Support Tickets (`PAR16-GAP-04`):** Implement ticket create/list endpoints, Firestore collection + rules/indexes, Parent `New Ticket` / `My Tickets` UI, and SuperAdmin triage queue (`SA-18`) | Trackable in-app support loop for billing, linking & content issues | Steps 4–5; explicit owner approval |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Web prod build — request & complete reset | Web E2E (production mode) | Build Web with production env → Parent Login → Forgot password → valid parent email → enter emailed code + new password | Code & new-password inputs appear even when `res.data.code` is absent (`PAR16-GAP-01`); `200` → login succeeds with new password |
| Flutter Parent reset — happy path | Flutter unit + widget + integration | `/parent/forgot-password` → enter email → `Send Reset Code` → enter 6-char code + 8+ char password → `Reset Password` | Calls `/api/auth/password/forgot` & `/reset`; success card shown; `Back to Login` works; old stub text gone (`PAR16-GAP-02`) |
| Anti-enumeration | Backend API | `POST /password/forgot` with unknown email vs. registered parent email | Both return `200 {"message": "Password reset code sent to your email"}`; code generated **only** for existing parent |
| Invalid / expired / superseded / reused code | Backend + Flutter widget | Submit wrong code, >10-min-old code, older code after resend, and already-used code | `400` with specific `detail`; password unchanged; form keeps email & shows `Resend Code` |
| Weak / mismatched password | Flutter + Web validation | Password `<8` chars or confirm mismatch | Client blocks submit; backend returns `400`/`422` if bypassed |
| Brute-force / spam protection | Backend API | >5 forgot requests / 15 min for same email/IP; >10 wrong reset attempts | `429 Too Many Requests`; code locked after max failed attempts (`PAR16-GAP-05`) |
| Email provider down / unconfigured | Backend + Flutter widget | Force `DeliveryError` or missing prod provider | `500` surfaced honestly; code marked superseded/unusable; UI shows support fallback link (`mailto:`/copy email) |
| Help & Support navigation | Flutter + Web widget | Open Settings → Quick Actions → `Help & Support`; search `"link child"`, `"refund"`, `"briefing"` | `/parent/help` opens; FAQs filter accurately; deep links navigate to real Parent routes; unused `HelpCircle` now wired (`PAR16-GAP-03`) |
| Empty FAQ search & mail-client missing | Flutter widget | Search gibberish; simulate `url_launcher` returning `false` | Empty state offers `Contact Support` with query; fallback dialog shows copyable support email — no silent no-op |
| Diagnostics privacy | Flutter unit | Tap `Copy Diagnostics` | Clipboard contains version/build/host/parent_id/child_id only — **no** JWT, refresh token, password, OTP, or Razorpay key/secret |
| RBAC on support tickets (if implemented) | Backend security | Parent A reads/replies to Parent B's ticket; Student/Parent calls `/api/superadmin/support/*` | `403` on cross-user & non-admin access; `401` without token (`PAR16-GAP-04`) |
| Responsive & Light Lavender theme | Widget + visual check | `360×800`, `1024×768`; keyboard open on OTP/password fields | No overflow; deep-purple text on frosted white cards; zero `textPrimaryDark` / `bg-slate-950` surfaces (`PAR16-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues (Parent Support & Help)

1. **`PAR16-GAP-01` (P1 — Web Parent password reset cannot be completed in production):**
   - **Evidence:** `Frontend_Website/src/pages/LandingAndAuth.tsx:660` sets `resetDevCode` only when `res.data?.code` is truthy, and `:1945` wraps the reset-code input, new-password input, and `Reset Password` button in `{resetDevCode && (...)}`. The backend (`Backend/services/verification_service.py:450-453`) includes `"code"` in the response **only when `_is_dev_environment()` is true**. In production, the parent receives the email but the UI never renders any way to enter the code or new password.
   - **Affected files:** `Frontend_Website/src/pages/LandingAndAuth.tsx`.
   - **Required fix:** Render Step 2 whenever the `/password/forgot` call succeeds (`resetMsg != null && !resetDone`), keeping `resetDevCode` strictly for the dev-only code hint.

2. **`PAR16-GAP-02` (P1 — Flutter Parent Forgot Password falsely claims backend recovery is unsupported and points to a nonexistent support channel):**
   - **Evidence:** `Android_App/lib/features/parent/presentation/pages/parent_forgot_password_page.dart:40-68` displays `"Feature Unavailable"` / `"Password Reset Not Available"` / *"Self-service password reset is not supported by the backend service. Please contact platform support…"* and makes zero network calls — while `Backend/routers/login_router.py:1164-1201` and `verification_service.py:390-507` implement the exact OTP reset flow (and Web already calls it). No support email, phone, URL, or ticket system exists anywhere in the app or backend. `Android_App/test/features/parent/parent_pages_test.dart:347-358` asserts the false stub, preventing regression detection.
   - **Affected files:** `Android_App/lib/features/parent/presentation/pages/parent_forgot_password_page.dart`, `Android_App/lib/features/auth/**` (auth data source/repo), `Android_App/test/features/parent/parent_pages_test.dart`.
   - **Required fix:** Implement the real 2-step OTP reset flow and replace the test with real success/failure coverage.

3. **`PAR16-GAP-03` (P2 — No Parent Help & Support, FAQ, Contact, or About surface on Web or Flutter):**
   - **Evidence:** `Frontend_Website/src/pages/ParentPortal.tsx:37` imports `HelpCircle` but never uses it; tabs (`:844-908`) and `Profile & Settings` (`:2027-2215`) have no Help/Support entry. `Android_App/lib/router/routes.dart` has no help/support route; `ParentSettingsPage._QuickActionsCard` (`parent_settings_page.dart:680-749`) has only `Weekly Progress Report` and `Switch to Child Mode`. `Android_App/pubspec.yaml:30-48` lacks `url_launcher` and `package_info_plus`. Parent-specific gaps (`STU20-GAP-05` for shared help surface).
   - **Affected files:** `Frontend_Website/src/pages/ParentPortal.tsx`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/parent/presentation/pages/parent_settings_page.dart`, new `parent_help_and_support_page.dart`, `Android_App/pubspec.yaml`.
   - **Required fix:** Implement Step 4 (bundled role-aware Parent FAQs + `/parent/help` + Settings/Web entries) and Step 5 (verified `mailto:` + diagnostics).

4. **`PAR16-GAP-04` (P2 — No Parent escalation path for Parent-only issues: billing, child linking, briefing entitlements, or content flags):**
   - **Evidence:** Parents cannot submit `POST /api/cpyqb/questions/{id}/report` (Student-only `resolve_student_actor` → `403`). No support-ticket model, router, or SuperAdmin ticket queue exists (`Backend/routers/superadmin_router.py` has only `pyq-reports`). Yet Parent workflows have confirmed failure modes needing escalation: undelivered child-link OTP (`PAR04-GAP-02`), stuck `pending` Razorpay orders (`PAR15-GAP-03`), student-owned plan invisibility (`PAR14-GAP-04`), and locked-out accounts (`PAR16-GAP-02`).
   - **Affected files:** `Backend/routers/` (new `support_router.py` if approved), `Backend/routers/superadmin_router.py`, Parent Help UI.
   - **Required fix:** Short term: verified `mailto:` with safe diagnostics. Longer term (with approval): categorized `support_tickets` API + Parent `My Tickets` + SuperAdmin queue (`SA-18`).

5. **`PAR16-GAP-05` (P2 — Password-reset endpoints lack rate limiting / attempt lockout and use non-atomic writes):**
   - **Evidence:** `Backend/routers/login_router.py:1164-1201` has no rate-limit dependency on `/password/forgot` or `/password/reset`. `reset_password_with_code` (`verification_service.py:470-500`) has no failed-attempt counter/lockout on `verification_codes` and writes `parents/{uid}.password_hash` (`:497`) separately from `doc.reference.update({"used": True})` (`:500`) — if the second write fails, the code remains reusable. Also, `reset_password_with_code` updates Firestore `password_hash` only, not Firebase Auth's password (`auth_client.update_user` is never called) — verify login credential source below.
   - **Affected files:** `Backend/routers/login_router.py`, `Backend/services/verification_service.py`, `firestore.indexes.json`.
   - **Required fix:** Add IP/email rate limits (`429`), per-code attempt cap, transactional code consumption + password update, and confirm Auth-vs-Firestore password verification consistency.

6. **`PAR16-GAP-06` (P3 — Dark-theme remnants, dead imports/state names, and missing recovery/help tests):**
   - **Evidence:** Web reset panel uses `bg-sky-950/20`, `bg-slate-950`, `bg-slate-800`, `text-white` (`LandingAndAuth.tsx:1919-1987`); Flutter forgot-password uses `DesignTokens.textPrimaryDark` / `textSecondaryDark` (`parent_forgot_password_page.dart:55,64`); Web state names retain `showForgotPasswordGap3` (`:639`); `ParentPortal.tsx:37` has an unused `HelpCircle` import. Grep across `Backend/tests/` finds **0** tests for `/api/auth/password/forgot` or `/api/auth/password/reset`; Flutter tests assert the wrong stub (`parent_pages_test.dart:347-358`); zero Help/FAQ/Contact tests exist.
   - **Affected files:** `Frontend_Website/src/pages/{LandingAndAuth,ParentPortal}.tsx`, `Android_App/lib/features/parent/presentation/pages/parent_forgot_password_page.dart`, `Backend/tests/`, `Android_App/test/`.
   - **Required fix:** Apply Light Lavender tokens, clean up dead code, and add the Section J test suite.

### Shared Dependencies (Tracked Elsewhere — Do Not Duplicate)

- `STU20-GAP-01..04`: PYQ report validation, dedupe, 200-item unsorted admin cap, and missing student report tracking (`STU-20`).
- `STU20-GAP-05`: General Help/FAQ/Ticket/Contact/About unimplemented across the platform (`STU-20`) — `PAR16-GAP-03/04` specify the Parent persona's content, entry points, and escalation needs.
- `PAR04-GAP-02`: Option B child-link OTP is generated but never delivered — Parent Help must document the current linking method until fixed.
- `PAR14-GAP-01`: `Subscription & Plans` missing from Flutter Settings → Quick Actions (add alongside `Help & Support`).

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Bundled FAQs first:** Ship curated, versioned Parent FAQs in-app before building a remote FAQ CMS — avoids a new backend dependency and works offline.
- **In-app support tickets vs. email:** Start with a verified `mailto:` + safe diagnostics (zero backend attack surface); add `support_tickets` only if ticket volume justifies an admin queue.
- **Guided diagnostic attachments:** If ticketing is added later, allow attaching an optional screenshot via the existing secure upload pattern (never auto-attach child academic records without explicit parent consent).

---

## Unresolved Questions for Owner

1. **Support mailbox:** What is the official, monitored eKLAVYA support email address to configure for `Contact Support` (`mailto:`) on Web and Flutter?
2. **Plugin approval:** May we add `url_launcher` (for `mailto:` / external help links) and `package_info_plus` (for real app version/build in About & Diagnostics) to `Android_App/pubspec.yaml`?
3. **Parent credential store:** Does `POST /api/auth/login/parent` verify `parents/{uid}.password_hash` exclusively, or does any path verify Firebase Auth's password? If Firebase Auth password is also used, should `reset_password_with_code` update both atomically?
4. **Ticketing scope:** Do you want in-app Parent Support Tickets (`PAR16-GAP-04` Step 6) in the mobile MVP, or is verified email support sufficient for v1?
