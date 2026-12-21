# ADM-01 — SuperAdmin Authentication & Security

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-01` |
| **Module Name** | SuperAdmin Authentication & Security (Credential Verification, JWT Lifecycle, Session Revocation, Route Guards & Demo-Session Boundary) |
| **Persona** | SuperAdmin (`role: "superadmin"`, `admin_id: "superadmin_root"`) |
| **Priority** | **P1** (**Web Logout never revokes the SuperAdmin JWT on the backend** — `LogoutButton.tsx` falsely calls it "stateless" `ADM01-GAP-01`; **no login rate limiting / MFA, shared root identity, and fail-open `ENVIRONMENT` default** `ADM01-GAP-02`; **Flutter cannot represent or guard a SuperAdmin session and would mis-refresh admin `401`s** `ADM01-GAP-04`) |
| **Dependencies** | `ADM-00` (`00_SUPERADMIN_OVERVIEW.md`), `PAR-01` (`01_PARENT_AUTHENTICATION.md` — shared `token_service` & `sessions` store), `STU-01` (Student auth), `ADM-16` (System Settings), `ADM-17` (Audit Logs), `ADM-19` (Navigation Map), `ADM-20` (API Mapping), Phase 5 `04_SHARED_MODULES/{AUTHENTICATION,SECURITY_GUIDELINES}.md` |
| **Current implementation status** | **Backend:** `POST /api/superadmin/login`, `POST /logout`, and `get_current_superadmin` (`auth_middleware.py:229-299`) implement bcrypt credential checks, HS256 24h JWTs, fail-closed revocation-store error handling, and strict `role == "superadmin"` checks — **but `/login` has no rate limit/MFA, defaults to dev credentials when `ENVIRONMENT` is unset, embeds `parent_id: "superadmin_root"` in admin JWTs, and has mismatched 24h JWT vs 7d session TTLs** (`ADM01-GAP-02/03`) · **Web:** `SuperAdminLogin.tsx` + `RequireSuperadmin.tsx` + per-role `AuthProvider` work, **but `LogoutButton.tsx` never calls `/api/superadmin/logout`** (`ADM01-GAP-01`), stores the admin token in `localStorage`, and embeds dev admin credentials behind `import.meta.env.DEV` (`ADM01-GAP-05`) · **Flutter:** **Not implemented** — `Role` has only `parent`/`child`, `Session` requires `refreshToken`, and `AuthInterceptor` treats `/api/superadmin/login` as non-public (`ADM01-GAP-04`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:39-95`, `:245-262`, `:266-273`, `:343-368`, `:610-734`), `Backend/middleware/auth_middleware.py` (`:34-140`, `:229-299`), `Backend/services/token_service.py` (`:36-40`, `:175-224`, `:300-340`), `Frontend_Website/src/superadmin/pages/SuperAdminLogin.tsx`, `Frontend_Website/src/superadmin/components/{RequireSuperadmin,SuperadminSecurityNotice}.tsx`, `Frontend_Website/src/components/LogoutButton.tsx`, `Frontend_Website/src/context/{AuthContext,AuthProvider}.tsx`, `Frontend_Website/src/superadmin/api.ts`, `Android_App/lib/core/{session/session.dart,session/session_scope.dart,network/auth_interceptor.dart}`, `Android_App/lib/router/app_router.dart` (`:119-166`), `Backend/tests/test_superadmin_security.py` (`:97-449`) |

---

## B. Module Purpose

SuperAdmin Authentication & Security protects the platform's highest-privilege control plane. It governs:

1. How an operator authenticates (`POST /api/superadmin/login`) without allowing Student/Parent credentials, demo tokens, or brute-force attacks.
2. How the backend verifies every admin request (`get_current_superadmin`): JWT signature, expiry, Firestore `sessions` revocation, and explicit `role == "superadmin"`.
3. How logout actually terminates access server-side (revoking the token hash in Firestore, not merely deleting local storage).
4. How Web and Flutter isolate the admin session from Parent and Student sessions so role switching never leaks privileges or triggers wrong-scope token refreshes.
5. How demo-session minting (`/demo-session`) is strictly confined to local development and never usable to mint admin tokens.

**Expected outcome:** Only a verified operator with valid, non-revoked SuperAdmin credentials can reach `/superadmin/*` or `/api/superadmin/*`; logging out immediately invalidates the token on the server; Flutter stores and guards the admin session in its own isolated scope.

---

## C. Existing Application Analysis

### C.1 Backend Login, JWT & Revocation Pipeline (Verified in Source)

1. **Credential verification (`superadmin_router.py:39-95`):**
   - Allowed emails: `SUPERADMIN_EMAIL` (default `admin@eklavya.ai`) + comma-separated `SUPERADMIN_ALLOWED_EMAILS`.
   - If `os.getenv("ENVIRONMENT", "development") == "production"` (`:70`): requires `SUPERADMIN_PASSWORD_HASH`, rejects missing or default dev hash (`$2b$12$xaGSvIezWdLZjtmp5lXAGOrnr28mXIb00SkaA.4VFZe97VQ6URR26` = `SuperAdmin123!`, `:40`), verifies with `bcrypt.checkpw`.
   - Otherwise (including **when `ENVIRONMENT` is unset**): accepts plaintext `SUPERADMIN_PASSWORD` if set, else falls back to `DEV_DEFAULT_SUPERADMIN_HASH` (`:88-92`).
   - **Gap (`ADM01-GAP-02`):** No rate limiting or account lockout on `POST /login` (`:610-650`); each failed attempt runs cost-12 bcrypt (CPU exhaustion / brute-force vector); no MFA; all admins share `admin_id="superadmin_root"`.
2. **Token issuance (`token_service.py:175-224`, `superadmin_router.py:622-650`):**
   - HS256 JWT, `ACCESS_TOKEN_EXPIRY = 86400` (**24 hours**, `token_service.py:36`).
   - Claims: `{ admin_id: "superadmin_root", parent_id: "superadmin_root", email, name, role: "superadmin", jti, iat, exp, type: "access" }`.
   - **Gap (`ADM01-GAP-03`):** `"parent_id": admin_id` (`:201`) injects a parent-shaped claim into an admin token — any endpoint reading `parent_id` without checking `role` first risks privilege confusion. No `refresh_token` is issued, so admins are hard-logged-out mid-task every 24h.
   - `_register_active_session_token` (`:245-261`) writes `sessions/{sha256(token)[:32]}` with `revoked: false` and **`expires_at = now + 7 days`** — inconsistent with the 24h JWT `exp`.
3. **Request authorization (`auth_middleware.py:229-299`):**
   - `extract_token` requires `Bearer <token>` (`401` otherwise).
   - `token_service.verify_token` → `401` on `ExpiredSignatureError` / `InvalidTokenError`.
   - `assert_token_not_revoked(token)` (`:113-139`): fails closed with `401` if the revocation store errors or `revoked == True`. **However**, if no session record exists (`state is None`), it rejects **only when `ENVIRONMENT == "production"`** (`:133`) — in dev/unset environments, a validly signed token without a `sessions` record is accepted (`ADM01-GAP-02`).
   - Role check: `payload.get("role") != "superadmin" or payload.get("is_student", False)` → `403 "SuperAdmin privileges required"` (`:291-296`).
4. **Logout (`superadmin_router.py:653-685`):**
   - `POST /api/superadmin/logout` verifies `get_current_superadmin`, hashes the Bearer token, and writes `sessions/{token_hash[:32]}` with `revoked: true, revoked_at` (`merge=True`), then audits `SUPERADMIN_LOGOUT`. Subsequent calls with that token return `401 "Token has been revoked. Please login again."` (tested in `test_superadmin_security.py:413-437`).
5. **Demo session boundary (`superadmin_router.py:688-734`):**
   - `POST /api/superadmin/demo-session` is **unauthenticated**. Blocks `ENVIRONMENT == "production"` (`403`), `DEMO_SEEDING=false` (`403`), and `role == "superadmin"` (`403`, `:713-718`).
   - Calls `ensure_demo_accounts_seeded()` (`:352-368+`), which upserts `parent_demo_eklavya`, `child_demo_aarav`, Premium subscription, micro-topics, and mints demo JWTs.

### C.2 Web Authentication & Session Handling

- **Login (`SuperAdminLogin.tsx:49-74`):** Validates email client-side (`isValidEmail`), calls `loginSuperAdmin` (`api.ts:56-61` → `POST /api/superadmin/login`), then `loginWithSession({ token, role: 'superadmin', name, email, userId: res.admin_id })` and navigates to `/superadmin/dashboard`. "Forgot password?" honestly explains that operator-provisioned rotation is required (`:195-214`).
- **Storage (`AuthContext.tsx:73-74`, `AuthProvider.tsx:104-115, 243-261`):** Persists `eklavya_superadmin_session` in **`localStorage`** (alongside `parent`/`child` keys); per-tab active-role pointer lives in `sessionStorage` (`eklavya_tab_role`). Coherence checks on load (`isSessionCoherent`) drop mismatched payloads.
- **Dev auto-login (`AuthProvider.tsx:127-147`):** `switchDemoRole('superadmin')` posts hardcoded `admin@eklavya.ai` / `SuperAdmin123!` — gated by `import.meta.env.DEV` so Vite statically removes it from production bundles.
- **Route guard (`RequireSuperadmin.tsx:15-42`):** Shows skeletons while `loading`, else `PermissionDeniedState` → `/superadmin/login` if `user?.role !== 'superadmin'`. Does **not** check JWT `exp` proactively; expiry surfaces on the next API `401`.
- **Confirmed Logout bug (`ADM01-GAP-01` — P1):**
  - `LogoutButton.tsx:10-11` comments *"the superadmin JWT is stateless and simply discarded client-side"* — **false**, because the backend explicitly checks Firestore `sessions` revocation.
  - `REVOKE_ENDPOINT` (`:17-20`) contains **only** `parent: '/api/auth/logout'` and `student: '/api/auth/logout/child'`.
  - Clicking **Logout** in SuperAdmin clears `localStorage` and redirects to `/superadmin/login` **without calling `/api/superadmin/logout`** — the 24h JWT remains valid on the server if copied from `localStorage`, logs, or a stolen device.

### C.3 Flutter Authentication Reality

- **No SuperAdmin auth exists.** `Role` (`session_scope.dart:2-14`) declares only `parent, child` with a non-nullable `storagePrefix` switch. `Session` (`session.dart:8-37`) requires `refreshToken: String` and `bool isStudent`.
- **Router (`app_router.dart:119-166`):** `isParentSession = isAuthenticated && !session.isStudent` — an admin session modeled as `isStudent: false` would be treated as a **Parent** and redirected to `/parent/dashboard`!
- **Interceptor hazard (`ADM01-GAP-04`):**
  - `AuthInterceptor.onRequest` (`auth_interceptor.dart:31-35`) does **not** list `/api/superadmin/login` in `isPublicRoute` — it would attach an existing Parent/Student Bearer token to the admin login request.
  - `onError` (`:58-63`) triggers a refresh on **any** `401` when `currentSession.refreshToken.isNotEmpty` — a `401` from bad admin credentials would refresh the **Parent/Student** session and retry the admin login with the wrong role's token.
  - `_executeSingleFlightRefresh` (`:121-123`) maps non-child roles to `/api/auth/token/refresh`, which does not exist for SuperAdmin.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| SuperAdmin Login | Verify operator email + password & issue 24h JWT | `/superadmin/login` → submit credentials | `200 { token, admin_id, role: "superadmin" }`; generic `401` on failure; throttled | Backend & Web ready · **Flutter missing (P1)** | `POST /api/superadmin/login` | Public (allowlisted email + bcrypt) | No rate limit/MFA; fail-open `ENVIRONMENT` default (`ADM01-GAP-02`); Flutter session/interceptor gaps (`ADM01-GAP-04`) |
| Admin JWT Authorization | Verify signature, expiry, revocation & role on all 33 protected admin routes | Any `/api/superadmin/*` call | `401` missing/expired/invalid/revoked; `403` Parent/Student | Backend complete | `get_current_superadmin` | SuperAdmin JWT | Missing-session check skipped outside `production` (`ADM01-GAP-02`); `parent_id` claim in admin JWT (`ADM01-GAP-03`) |
| Server-Side Logout & Revocation | Revoke admin token in `sessions` and clear local session | Click `Logout` → confirm | `POST /api/superadmin/logout` marks `revoked: true`; old token → `401` | **Backend ready · Web broken (P1) · Flutter missing** | `POST /api/superadmin/logout` | SuperAdmin JWT | Web `LogoutButton` never calls it (`ADM01-GAP-01`); not in `superadmin/api.ts` |
| Session Persistence & Isolation | Keep admin session isolated from Parent/Student across reloads/tabs | Reload tab / switch portals | Coherent `role == "superadmin"` session restored; Parent/Student tokens untouched | Web partial · Flutter missing (P1) | Client storage | SuperAdmin | Web uses `localStorage` (`ADM01-GAP-05`); Flutter `Session` requires `refreshToken` & `isStudent` bool (`ADM01-GAP-04`) |
| Password Rotation / Recovery | Rotate compromised admin password | Operator rotates env hash / admin UI | Forced re-login of all admin sessions | Manual env-only | Env vars (`SUPERADMIN_PASSWORD_HASH`) | Deployment operator | No self-service rotation or MFA (`ADM01-GAP-02`) |
| Demo Session Minting | Seed demo Student/Parent for local testing | Landing demo buttons / Dashboard seed | `403` in prod, when `DEMO_SEEDING=false`, or `role=superadmin` | Backend guarded; staging risk (P2) | `POST /api/superadmin/demo-session` | Public (non-prod only) | Unauthenticated reseed on Dashboard (`ADM01-GAP-06`, `ADM00-GAP-06`) |

---

## E. Screen-by-Screen Documentation

### E.1 `SuperAdminLoginPage` (Web `/superadmin/login` · Flutter `/superadmin/login`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `SuperAdminLoginPage` (Web `SuperAdminLogin.tsx`; new Flutter `features/superadmin/presentation/pages/super_admin_login_page.dart`) |
| **2. Screen purpose** | Authenticate a platform operator and establish an isolated `Role.superadmin` session |
| **3. Entry point** | Direct URL `/superadmin/login`; redirect from `RequireSuperadmin` / GoRouter when unauthenticated on `/superadmin/*`; "SuperAdmin" link on main login (Web `LandingAndAuth`) |
| **4. Navigation destination** | Success → validated `?redirect=` inside `/superadmin/*` (default `/superadmin/dashboard`); `Back to Main Login` → `/login` (Web) / role chooser (Flutter) |
| **5. UI layout** | Light Lavender `GlassBackground` (`#F8F5FF` gradient + soft orbs); centered frosted white `GlassCard` (`maxWidth: 440–520`) with `SuperadminSecurityNotice` **above** the form; shield icon, title `SuperAdmin Governance Login`, email field, password field with visibility toggle, error/success banners, gradient primary button |
| **6. Header and app bar** | Web: standalone centered page (no portal sidebar); Flutter: transparent AppBar `Restricted Admin Sign-In` with back button to role chooser |
| **7. Buttons and actions** | `Sign in to SuperAdmin` (loading spinner, disabled while invalid/submitting); show/hide password (`aria-label`); `Forgot password?` → honest operator-rotation notice (or MFA/reset flow if approved); `Back to Main Login` |
| **8. Forms and input fields** | `email` (`EmailStr`, trimmed/lowercased, `autofillHints: [username]`); `password` (obscured, `autofillHints: [password]`, never logged or persisted) |
| **9. Validation rules** | Valid email format client-side; non-empty password; server allowlist + bcrypt check; never reveal whether an email is allowlisted (always `"Invalid SuperAdmin credentials"`) |
| **10. Loading state** | Button spinner + `Signing in to SuperAdmin…`; inputs disabled; session-restore splash while reading secure storage on cold start |
| **11. Empty state** | Initial blank form; submit disabled until valid email + non-empty password |
| **12. Error state** | `401` → inline rose `role="alert"` banner *"Invalid SuperAdmin credentials"*; `429` (after `ADM01-GAP-02` fix) → *"Too many attempts. Try again in N minutes."*; network/500 → *"Unable to reach the authentication service. Please retry."* — never clear the email field on error |
| **13. Success state** | `200` → persist `{ token, role: superadmin, actorId: admin_id, displayName: name, email, obtainedAt, expiresIn: 86400 }` in isolated admin storage → navigate to `/superadmin/dashboard` (or safe `redirect`); optional *"Logged out successfully."* notice when arriving from logout |
| **14. Responsive behaviour** | `360×800` phone: full-width card, scrollable above keyboard; `≥1024dp` tablet/desktop: centered `480dp` card with ambient lavender branding panel (optional split-screen matching `PAR-16`/`STU-01`) |
| **15. Accessibility requirements** | Labeled inputs (`label htmlFor` / `InputDecoration.labelText`), password toggle semantics, `liveRegion` on errors & logout notice, autofocus email (not password) |
| **16. API calls triggered** | `POST /api/superadmin/login` (public — **no** Parent/Student Bearer attached); on logout: `POST /api/superadmin/logout` |
| **17. Data displayed** | Security notice, validation/server error text, logout confirmation notice; never display tokens or password hashes |
| **18. Permission requirements** | Public route, but already-authenticated SuperAdmin visiting `/superadmin/login` redirects to `/superadmin/dashboard`; Parent/Student sessions must **not** be silently upgraded or overwritten |

### E.2 Token Lifecycle & Logout Sequence

```mermaid
sequenceDiagram
    autonumber
    actor A as Operator
    participant UI as SuperAdminLogin / Shell
    participant API as FastAPI /api/superadmin
    participant MW as get_current_superadmin
    participant FS as Firestore (sessions, audit_events)

    A->>UI: Submit email + password
    UI->>API: POST /login (no Bearer header)
    Note over API: [FIX ADM01-GAP-02] Rate limit per IP+email (429);<br/>require explicit ENVIRONMENT; optional MFA
    API->>API: verify_superadmin_credentials (bcrypt)
    alt Invalid
        API->>FS: audit_events: SUPERADMIN_LOGIN_FAILED
        API-->>UI: 401 "Invalid SuperAdmin credentials"
    else Valid
        API->>API: Sign HS256 JWT (24h) [FIX ADM01-GAP-03: drop parent_id claim]
        API->>FS: sessions/{sha256(token)[:32]} { revoked: false, expires_at = JWT exp }
        API->>FS: audit_events: SUPERADMIN_LOGIN
        API-->>UI: 200 { token, admin_id, role: "superadmin" }
        UI->>UI: Save in isolated admin storage (Web: memory/sessionStorage or httpOnly cookie;<br/>Flutter: FlutterSecureStorage 'admin_session' [FIX ADM01-GAP-04/05])
    end

    loop Every admin request
        UI->>API: Bearer <token>
        API->>MW: verify_token + assert_token_not_revoked + role == "superadmin"
        MW-->>API: 401 (expired/revoked) or 403 (wrong role) or payload
    end

    A->>UI: Logout → Confirm
    UI->>API: POST /logout (Bearer <token>) [FIX ADM01-GAP-01: Web currently skips this!]
    API->>FS: sessions/{hash[:32]} { revoked: true, revoked_at }
    API-->>UI: 200 "Session has been revoked"
    UI->>UI: Clear ONLY admin session → /superadmin/login?loggedOut=true
    Note over API,MW: Subsequent use of old token → 401 "Token has been revoked"
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request Body / Headers | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/superadmin/login` | **Public** (allowlisted email + password) | `{ email: EmailStr*, password: str* }` (min/max length not bounded in `SuperAdminLoginRequest` — add `min_length=1, max_length=128` on password) | `200` → `{ status: true, message, token, admin_id: "superadmin_root", name, email, role: "superadmin", demo_accounts? }` | `401` `"Invalid SuperAdmin credentials"`, `422` invalid email, `500` JWT secret missing | `SuperAdminLoginPage` | Show generic error; never attach Parent/Student token or trigger their refresh (`ADM01-GAP-04`) |
| `POST` | `/api/superadmin/logout` | **SuperAdmin JWT** (`get_current_superadmin`) | Header `Authorization: Bearer <token>` | `200` → `{ status: true, message: "SuperAdmin logout successful. Session has been revoked." }` | `401` missing/expired/invalid/already-revoked, `403` non-admin | `LogoutButton` (Web — **currently not called!**), Flutter admin shell | Always clear local admin session even if network fails, but **attempt server revocation first** |
| `POST` | `/api/superadmin/demo-session` | Public (non-prod + `DEMO_SEEDING=true` only) | `{ role: "student" \| "parent" \| "superadmin" }` | `200` → `{ status: true, role, active_session, all_sessions }` | `403` in production, `DEMO_SEEDING=false`, or `role="superadmin"` | Web demo buttons / Dashboard seed | Never expose in Flutter release builds; require admin auth + confirm if kept on Dashboard (`ADM01-GAP-06`) |
| `GET` | `/api/superadmin/overview` (probe) | **SuperAdmin JWT** | `Authorization: Bearer <token>` | `200` → overview payload | `401` (`"Authorization header required"`, `"Token has expired. Please login again."`, `"Token has been revoked. Please login again."`, `"No active session was found. Please login again."` in prod), `403` `"SuperAdmin privileges required"` | Session validation on cold start | `401` → clear admin session → `/superadmin/login`; `403` → `PermissionDeniedState` |

### Actual JSON Schemas

**`POST /api/superadmin/login` — Request:**
```json
{ "email": "admin@eklavya.ai", "password": "<operator-password>" }
```
**Response `200 OK`:**
```json
{
  "status": true,
  "message": "SuperAdmin login successful",
  "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "admin_id": "superadmin_root",
  "name": "eKlAVYA SuperAdmin",
  "email": "admin@eklavya.ai",
  "role": "superadmin"
}
```
*(In non-production with demo seeding enabled, `demo_accounts: { parent_id, child_id }` is also returned — `superadmin_router.py:631-649`.)*

**Decoded JWT payload (current — verified `token_service.py:199-209`):**
```json
{
  "admin_id": "superadmin_root",
  "parent_id": "superadmin_root",
  "email": "admin@eklavya.ai",
  "name": "eKlAVYA SuperAdmin",
  "role": "superadmin",
  "jti": "<32-hex>",
  "iat": 1797400000,
  "exp": 1797486400,
  "type": "access"
}
```
**Target JWT payload (after `ADM01-GAP-03` fix):** omit `parent_id`; keep `admin_id`, `email`, `role: "superadmin"`, `jti`, `iat`, `exp`, `type: "access"` (shorter TTL e.g. 1h + secure re-auth/refresh if approved).

**`POST /api/superadmin/logout` — Response `200 OK`:**
```json
{ "status": true, "message": "SuperAdmin logout successful. Session has been revoked." }
```
**Revoked token reuse — `401 Unauthorized`:**
```json
{ "detail": "Token has been revoked. Please login again." }
```

---

## G. Database Documentation

| Collection | Document ID | Fields (Verified) | Read / Write Operations | Security & Consistency Notes |
|---|---|---|---|---|
| `sessions` | `sha256(token).hex[:32]` (`superadmin_router.py:249, 669`) | `session_id`, `user_id: "superadmin_root"`, `parent_id: "superadmin_root"` (set when `role != "student"`, `:253`), `student_id: null`, `role: "superadmin"`, `token_hash`, `revoked` (bool), `created_at` (ISO UTC), `expires_at` (`now + 7d` ISO, `:259`), `revoked_at?` | `set()` on login (`:249`); `set(..., merge=True)` `revoked: true` on logout (`:669`); read by `_token_session_state` on every protected admin request | Revocation store errors **fail closed** (`401`, `auth_middleware.py:117-123`). **Gaps:** `parent_id: "superadmin_root"` written on session doc; `expires_at` (7d) ≠ JWT `exp` (24h); missing session record allowed outside `production` (`:133`) |
| `audit_events` | Firestore auto-ID | `id` (`aud_<hex8>`), `timestamp` (ISO UTC), `actor` (verified admin email), `action` (`SUPERADMIN_LOGIN`, `SUPERADMIN_LOGIN_FAILED`, `SUPERADMIN_LOGOUT`, `DEMO_SESSION_*`), `detail`, `outcome` | Best-effort `.add()` via `_log_audit` (`superadmin_router.py:168-182`) | Audit write failure never blocks auth (`:181-182`); failed logins log the attempted email (`:614`) — ensure log access is restricted |
| *(Env, not Firestore)* | `SUPERADMIN_EMAIL`, `SUPERADMIN_ALLOWED_EMAILS`, `SUPERADMIN_PASSWORD_HASH`, `SUPERADMIN_PASSWORD` (dev), `ENVIRONMENT`, `DEMO_SEEDING` | Operator credentials & environment mode | Read at login / demo-session | Never ship in Flutter/Web env; rotate immediately if dev default was ever exposed outside local dev |

---

## H. Flutter Implementation Specification (No Code)

1. **Extend `Role` and `Session` without breaking Parent/Student (`ADM01-GAP-04`):**
   - Add `superadmin` to `enum Role` (`session_scope.dart`) with `storagePrefix => 'admin_session'` and `bool get isSuperAdmin => this == Role.superadmin`. Keep `isParent`/`isChild` exhaustive switches updated everywhere (`AuthInterceptor`, `SessionManager`, `SessionScope`).
   - In `Session` (`session.dart`), change `refreshToken` to `String?` (or default `''`) and add `final Role role` (serialized as `'role'`, with `isStudent` kept as a derived/legacy getter `role == Role.child` so existing code compiles).
   - In `SecureSessionStorage` / `SessionManager`, store admin sessions under `admin_session` keys in `FlutterSecureStorage`, completely separate from `parent_session` and `child_session`. Never require a refresh token for `Role.superadmin`.
2. **Fix `AuthInterceptor` for public admin login & non-refreshable admin `401`s (`ADM01-GAP-04`):**
   - Add `/api/superadmin/login` and `/api/superadmin/demo-session` to `isPublicRoute` so no Parent/Student Bearer token is attached.
   - In `onError`, **skip token refresh entirely** for `/api/superadmin/login`, `/api/auth/login/*`, `/api/auth/password/*`, and `/verify/*/confirm`.
   - Attach tokens by **request scope**, not just `currentSession`: requests to `/api/superadmin/*` must use `sessionManager.getSession(Role.superadmin)` and never fall back to a Parent/Student token.
   - On `401` from `/api/superadmin/*` when `Role.superadmin` has no refresh token: clear `Role.superadmin`, emit `SessionExpired(Role.superadmin)`, and let the router redirect to `/superadmin/login`.
3. **Add Admin Auth Repository & Controller:**
   - `SuperAdminAuthRemoteDataSource.login({email, password})` → `POST /api/superadmin/login`; `logout()` → `POST /api/superadmin/logout`.
   - `SuperAdminAuthController` (`StateNotifier`): `login()` validates input, calls repo, persists `Session(role: Role.superadmin, token, refreshToken: null, actorId: admin_id, expiresInSeconds: 86400)`, and decodes `exp` from JWT for proactive expiry checks.
   - `logout()` calls `POST /api/superadmin/logout` (best-effort with timeout) **before** clearing local admin storage, then navigates to `/superadmin/login`.
4. **Update GoRouter guards (`app_router.dart:119-166`):**
   - Check `session.role == Role.superadmin` for `/superadmin/*` (never `!session.isStudent`).
   - Redirect authenticated SuperAdmins away from `/superadmin/login` → `/superadmin/dashboard`.
   - Preserve `?redirect=` (validated to start with `/superadmin/`) across login.
5. **Web security parity fixes (`ADM01-GAP-01`, `ADM01-GAP-05`, `ADM01-GAP-06`):**
   - Add `superadmin: '/api/superadmin/logout'` to `REVOKE_ENDPOINT` in `LogoutButton.tsx:17-20` and export `logoutSuperAdmin()` in `superadmin/api.ts`; correct the false "stateless JWT" comment.
   - Prefer `sessionStorage` (per-tab, cleared on browser close) or an httpOnly SameSite cookie over `localStorage` for the admin token; add JWT `exp` check in `RequireSuperadmin`.
   - Hide `1-Click Demo Seed` (`SuperAdminDashboard.tsx:103-127`) unless `import.meta.env.DEV` and an explicit `VITE_ENABLE_DEMO_SEED=true` flag are set; require SuperAdmin auth on `/demo-session` when invoked from the admin dashboard.
   - Re-theme `SuperAdminLogin.tsx` and `LogoutButton` dialog to Light Lavender glass tokens (`ADM00-GAP-07`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fix Web logout revocation (`ADM01-GAP-01`):** Add `superadmin: '/api/superadmin/logout'` to `LogoutButton.tsx`, add `logoutSuperAdmin` to `superadmin/api.ts`, and verify old token returns `401` after Web logout | Clicking Logout in SuperAdmin actually revokes the server session | `ADM-00` approved; backend `/logout` already exists |
| **2** | **Harden backend admin auth (`ADM01-GAP-02`, `ADM01-GAP-03`, `ADM01-GAP-06`):** Add IP+email login throttling (`429`), password length bounds, fail-closed `ENVIRONMENT` validation at startup (refuse to boot in deployed envs without explicit `ENVIRONMENT` and non-default hash), remove `parent_id` from admin JWT & session docs, align `sessions.expires_at` with JWT `exp`, enforce session-record presence for admin tokens in all deployed envs, and require SuperAdmin auth for dashboard demo-seed | Brute-force resistant, least-privilege admin tokens; no accidental dev-mode exposure | Owner approval for backend edits (`PAR19-GAP-01`) |
| **3** | **Harden Web storage & guards (`ADM01-GAP-05`, `ADM00-GAP-07`):** Move admin token out of `localStorage` (sessionStorage or httpOnly cookie), add `exp` check in `RequireSuperadmin`, gate `1-Click Demo Seed`, and apply Light Lavender theme to `SuperAdminLogin` & logout dialog | Reduced XSS/persistence exposure and consistent UI | Step 1 |
| **4** | **Extend Flutter session & interceptor (`ADM01-GAP-04`):** Add `Role.superadmin`, nullable `refreshToken`, `admin_session` secure namespace, public admin-login route handling, scope-aware Bearer attachment, and no-refresh `401` handling | Flutter securely stores and attaches admin tokens without touching Parent/Student sessions | Step 2 (contract confirmed) |
| **5** | **Build Flutter `SuperAdminLoginPage` & router guards:** Implement `/superadmin/login`, `/superadmin/*` `Role.superadmin` guard, `?redirect=` round-trip, logout confirm dialog, and unit/widget/router tests | Operator can log in/out on Android/iOS/tablet with full role isolation | Step 4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Web logout revokes server session | Web E2E + backend | Log in as SuperAdmin on Web → copy token → click `Logout` → confirm → replay `GET /api/superadmin/overview` with copied token | `LogoutButton` calls `/api/superadmin/logout`; replayed token returns `401 "Token has been revoked…"` (`ADM01-GAP-01`) |
| Wrong-role tokens rejected | Backend RBAC | Valid Parent JWT and Student JWT call all 33 protected `/api/superadmin/*` routes | All return `403 "SuperAdmin privileges required"` (existing `test_superadmin_security.py:245-277` stays green) |
| Revocation-store outage fails closed | Backend unit | Force Firestore exception inside `_token_session_state` | `401 "Unable to verify session. Please login again."` — never fail open |
| Missing session record in staging/prod | Backend security | Validly signed SuperAdmin JWT with no `sessions` doc and `ENVIRONMENT=staging`/`production` | `401 "No active session was found…"` in **all** deployed environments (`ADM01-GAP-02`) |
| Unset `ENVIRONMENT` fails closed | Backend startup/security | Unset `ENVIRONMENT` with default dev hash | Startup refuses default credentials outside explicit `development` (`ADM01-GAP-02`) |
| Brute-force / CPU-exhaustion guard | Backend API | 10+ failed `/api/superadmin/login` attempts from same IP/email | `429 Too Many Requests`; valid Parent/Student login unaffected (`ADM01-GAP-02`) |
| Least-privilege JWT claims | Backend unit | Decode token from `/api/superadmin/login` | Contains `role: "superadmin"`, `admin_id`, `jti`, `exp`; **no `parent_id`** (`ADM01-GAP-03`) |
| Flutter role isolation | Flutter router + interceptor test | Save Parent session (`isStudent=false`), then open `/superadmin/dashboard` | Redirected to `/superadmin/login` (never treated as Parent dashboard); admin request never carries Parent token (`ADM01-GAP-04`) |
| Flutter bad admin password | Flutter widget + mock Dio | Existing Parent session active → submit wrong admin password (`401`) | **Zero** calls to `/api/auth/token/refresh`; Parent session stays intact; inline error shown (`ADM01-GAP-04`) |
| Flutter admin session restore & expiry | Flutter unit + widget | Log in as admin → restart app → open `/superadmin/dashboard`; simulate expired `exp` | Restores `Role.superadmin` from `admin_session` without `refreshToken`; expired token clears only admin session (`ADM01-GAP-04`) |
| Demo seeding lockout | Backend + Web build | `ENVIRONMENT=production` or `DEMO_SEEDING=false` → `/demo-session`; prod Web bundle inspection | `403` from API; `"SuperAdmin123!"` absent from production JS bundle; Dashboard seed button hidden outside explicit dev flag (`ADM01-GAP-06`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM01-GAP-01` (P1 — Web SuperAdmin Logout never revokes the token on the backend):**
   - **Evidence:** `Frontend_Website/src/components/LogoutButton.tsx:10-11` claims *"the superadmin JWT is stateless and simply discarded client-side"* and `REVOKE_ENDPOINT` (`:17-20`) maps only `parent` and `student`. The backend explicitly registers admin sessions in Firestore (`superadmin_router.py:245-261`) and enforces revocation (`auth_middleware.py:285`, `:113-131`), and `POST /api/superadmin/logout` works (`test_superadmin_security.py:413-437`) — but Web never calls it.
   - **Affected files:** `Frontend_Website/src/components/LogoutButton.tsx`, `Frontend_Website/src/superadmin/api.ts`.
   - **Required fix:** Add `superadmin: '/api/superadmin/logout'`, fix the comment, and add a Web E2E test asserting server-side revocation.

2. **`ADM01-GAP-02` (P1 — No login throttling/MFA, shared root identity, and fail-open environment defaults):**
   - **Evidence:** `superadmin_router.py:610-650` has no rate limit, lockout, or MFA on `/login`, hardcodes `admin_id="superadmin_root"` (`:623`), and reads credentials only from env vars (`:39-95`). `os.getenv("ENVIRONMENT", "development")` (`:70`, `:698`) enables the known `DEV_DEFAULT_SUPERADMIN_HASH` (`SuperAdmin123!`, `:40`) and `/demo-session` whenever `ENVIRONMENT` is unset. `auth_middleware.py:133` also skips the missing-session-record `401` unless `ENVIRONMENT == "production"`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/middleware/auth_middleware.py`, `Backend/core/config.py`.
   - **Required fix:** Add IP+email rate limiting (`429`), startup validation requiring explicit non-dev `ENVIRONMENT` + strong hash, per-admin identities (or Firebase Auth + custom claims + MFA), and fail-closed session checks in all deployed environments.

3. **`ADM01-GAP-03` (P2 — Admin JWT carries `parent_id: "superadmin_root"` and mismatched 24h vs 7-day TTLs):**
   - **Evidence:** `token_service.py:199-209` sets `"parent_id": admin_id` (`"superadmin_root"`) on SuperAdmin JWTs with `ACCESS_TOKEN_EXPIRY = 86400` (24h, `:36`) and no refresh token. `_register_active_session_token` (`superadmin_router.py:249-260`) also writes `parent_id: user_id` (since `role != "student"`) and `expires_at = now + 7 days`.
   - **Affected files:** `Backend/services/token_service.py`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Remove `parent_id` from admin JWTs and `sessions` docs, align session `expires_at` with JWT `exp`, and introduce shorter admin access TTLs with secure re-authentication or an admin refresh flow.

4. **`ADM01-GAP-04` (P1 — Flutter session, router & interceptor cannot support SuperAdmin authentication):**
   - **Evidence:** `Android_App/lib/core/session/session_scope.dart:2-14` has only `parent, child`; `session.dart:20-32` requires `refreshToken: String` and `bool isStudent`; `app_router.dart:125` classifies `!isStudent` as Parent. `auth_interceptor.dart:31-35` omits `/api/superadmin/login` from `isPublicRoute` (attaching Parent/Student tokens), `:58-63` refreshes the current Parent/Student session on any `401` (including a failed admin login), and `:121-123` maps non-child refresh to `/api/auth/token/refresh`.
   - **Affected files:** `Android_App/lib/core/session/{session,session_scope,session_manager,secure_session_storage}.dart`, `Android_App/lib/core/network/auth_interceptor.dart`, `Android_App/lib/router/app_router.dart`.
   - **Required fix:** Implement Step 4 (`Role.superadmin`, nullable `refreshToken`, isolated `admin_session` storage, scope-aware interceptor, no-refresh on auth endpoints).

5. **`ADM01-GAP-05` (P2 — Web admin JWT persisted in `localStorage`, hardcoded dev admin password in `AuthProvider`, and no proactive expiry check):**
   - **Evidence:** `AuthContext.tsx:73-74` + `AuthProvider.tsx:168, 243` store `eklavya_superadmin_session` (24h bearer token) in `localStorage`, exposed to any same-origin XSS and surviving browser restarts. `AuthProvider.tsx:137-140` embeds `admin@eklavya.ai` / `SuperAdmin123!` (mitigated by `import.meta.env.DEV` dead-code elimination, but still a footgun if dev builds are deployed). `RequireSuperadmin.tsx:28` checks `user?.role` without verifying `exp`.
   - **Affected files:** `Frontend_Website/src/context/{AuthContext,AuthProvider}.tsx`, `Frontend_Website/src/superadmin/components/RequireSuperadmin.tsx`.
   - **Required fix:** Use `sessionStorage` (per-tab) or httpOnly SameSite cookies for admin credentials, block dev auto-login outside `localhost`, and check JWT `exp` in `RequireSuperadmin`.

6. **`ADM01-GAP-06` (P2/P3 — Unauthenticated `/demo-session` reseeding button & dark login/logout styling):**
   - **Evidence:** `SuperAdminDashboard.tsx:103-127` exposes "1-Click Demo Seed" calling unauthenticated `/api/superadmin/demo-session` (`superadmin_router.py:688-734`), which reseeds `parent_demo_eklavya` / `child_demo_aarav` + Premium whenever non-prod and `DEMO_SEEDING != false`. `SuperAdminLogin.tsx:77-258` and `LogoutButton.tsx:72-115` use dark `bg-slate-950/70` / `bg-slate-900` / `text-white` styling (`ADM00-GAP-07`), and no Web test verifies logout revocation (`superadmin.test.mjs` uses `readFileSync`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/{SuperAdminDashboard,SuperAdminLogin}.tsx`, `Frontend_Website/src/components/LogoutButton.tsx`, `Backend/routers/superadmin_router.py`.
   - **Required fix:** Gate demo seeding behind explicit dev-only config + admin auth + confirmation, and re-theme to Light Lavender glass.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Named admin accounts + MFA:** For production governance, replace shared env-var credentials with Firebase Auth (or a `superadmins` collection) + TOTP/WebAuthn MFA and per-admin `admin_id` claims, so audit logs (`ADM-17`) attribute actions to individuals rather than a shared inbox.
- **Short-lived admin tokens:** Reduce SuperAdmin JWT TTL from 24h to 15–60 minutes with explicit re-authentication for destructive actions (delete user, edit pricing, change system config).
- **IP allowlisting / VPN:** Restrict `/api/superadmin/*` (or `/superadmin/*`) at the ingress/load-balancer level to operator networks where feasible.

---

## Unresolved Questions for Owner

1. **Admin identity upgrade:** Keep the env-var single SuperAdmin for v1 (with throttling + fail-closed env checks), or migrate to named admin accounts with MFA now?
2. **Web token storage:** Prefer per-tab `sessionStorage` (cleared when the tab closes, consistent with `per-tab-auth-v4`) or an httpOnly SameSite cookie for the SuperAdmin token?
3. **Session duration:** Keep 24h admin sessions, or shorten to 1h with re-login / step-up confirmation for destructive actions?
