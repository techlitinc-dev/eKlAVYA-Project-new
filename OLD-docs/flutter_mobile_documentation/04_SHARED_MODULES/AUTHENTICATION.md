# SHR-01 — Shared Authentication & Session Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-01` |
| **Module Name** | Shared Authentication, JWT Lifecycle, Role-Isolated Session Storage & Refresh Pipeline |
| **Persona** | **Shared** — Student, Parent, and SuperAdmin (persona-specific registration/OTP/onboarding screens live in `../01_STUDENT_DOCUMENTATION/01_STUDENT_AUTHENTICATION.md`, `../02_PARENT_DOCUMENTATION/01_PARENT_AUTHENTICATION.md`, and `../03_SUPERADMIN_DOCUMENTATION/01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md`; this file defines the single cross-persona contract) |
| **Priority** | **P0** (every protected API call on Web and Flutter depends on this contract; contains P0/P1 production fail-open defaults `ADM16-GAP-01`, dual-auth `/api/v1` mismatch `GAP-01`, missing Flutter SuperAdmin role `GAP-02`, non-CSPRNG OTP generation `SHR01-GAP-01`, and `/verify/*` Bearer stripping `PAR01-GAP-03`) |
| **Dependencies** | `../00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md` (`GAP-01`, `GAP-02`), `../00_MASTER_DOCUMENTATION/AUTHENTICATION_AND_AUTHORIZATION.md`; consumed by `SHR-02` (`FIREBASE_INTEGRATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`), and `../05_FLUTTER_ARCHITECTURE/SECURITY_GUIDELINES.md` (planned Phase 5) |
| **Current implementation status** | **Partially implemented / Broken–inconsistent at integration boundaries.** Backend issues custom **HS256 JWTs** (24h access, 30d Parent/Student refresh, no SuperAdmin refresh) with SHA-256 session revocation in Firestore `sessions`. Web implements 3-slot per-tab auth (`per-tab-auth-v4`) with single-flight refresh. Flutter implements encrypted dual-session storage (`parent`, `child`) with per-role single-flight Dio refresh — **but cannot represent `superadmin`** (`GAP-02`), strips Bearer on `/verify/*` (`PAR01-GAP-03`), and uses a boolean `isStudent` instead of a 3-role enum. Backend runs **three incompatible auth stacks** (`ADM06-GAP-01`) and generates OTPs with non-CSPRNG `random.choices` (`SHR01-GAP-01`) |
| **Source files analysed** | `Backend/main.py:31-33, 369-395, 531`, `Backend/services/token_service.py` (full 685 lines), `Backend/services/login_service.py` (`:80-165, 480-720`), `Backend/services/verification_service.py` (`:35-160, 215-330, 415-630`), `Backend/middleware/testing_auth.py` (full 222 lines), `Backend/middleware/auth_middleware.py` (`:34-180`), `Backend/core/security.py` (full 124 lines), `Backend/routers/{auth_router,login_router,verification_router,superadmin_router}.py`, `Frontend_Website/src/context/{AuthContext,AuthProvider}.tsx`, `Frontend_Website/src/lib/api.ts`, `Android_App/lib/core/session/{session,session_scope,session_manager,secure_session_storage}.dart`, `Android_App/lib/core/network/auth_interceptor.dart`, `Android_App/lib/features/auth/data/datasources/auth_remote_data_source.dart` |

---

## B. Module Purpose

- **Why this module exists:** To give every Flutter screen, repository, and interceptor **one deterministic answer** to four questions:
  1. *Who is calling?* (JWT claims → normalized principal)
  2. *Where is the credential stored?* (role-isolated keys on Web and Flutter; never shared across roles)
  3. *What happens when the access token expires?* (single-flight refresh, atomic rotation, retry once)
  4. *What happens on logout, revocation, or role switch?* (server revocation + local purge + cache isolation)
- **Who uses it:** Every Student, Parent, and SuperAdmin feature module. Feature documents reference `SHR-01` instead of re-implementing token parsing, storage, or refresh logic.
- **Expected outcome:** A Student tab/device session, a Parent session, and a SuperAdmin session can coexist without token fights, `401` loops, or cross-role identity leaks; expired tokens rotate transparently; revoked/expired sessions fail closed to the correct role's login screen.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Token Model (`Backend/services/token_service.py`)

All canonical `/api/*` routes use **custom HS256 JWTs** signed with `JWT_SECRET` (fallback legacy env name `JWT_SECRET_KEY`, `:70`). In `ENVIRONMENT=production`, `_get_jwt_secret()` (`:53-91`) rejects missing secrets, known placeholders (`INSECURE_JWT_SECRETS`, `:43-50`), and secrets shorter than 32 characters. **Caveat:** neither `Backend/Dockerfile` nor `Backend/start-prod.sh` sets `ENVIRONMENT=production` (`ADM16-GAP-01`).

| Token Kind | Generator (`token_service.py`) | TTL | Exact JWT Claims | Refresh Token? |
|---|---|---|---|---|
| **Parent access** | `generate_access_token` (`:94`) | `86400`s (24h) | `parent_id`, `role: "parent"`, `jti` (uuid4 hex), `iat`, `exp`, `type: "access"`, optional `email`, `phone` | Yes — `generate_refresh_token` (`:227`): `{parent_id, iat, exp, type: "refresh"}` (**no `jti`**, no `role`) |
| **Student access** | `generate_student_access_token` (`:463`) | `86400`s (24h) | `child_id`, `student_id` (both = child UID), `username`, `is_student: true`, `jti`, `iat`, `exp`, `type: "access"`, optional `name` — **omits `role: "student"`** (`SHR01-GAP-06`) | Yes — `generate_student_refresh_token` (`:543`): `{child_id, student_id, username, is_student: true, iat, exp, type: "refresh"}` |
| **SuperAdmin access** | `generate_superadmin_access_token` (`:175`) | `86400`s (24h) | `admin_id` (`"superadmin_root"`), `parent_id` (= `admin_id`, `ADM01-GAP-03`), `email`, `name`, `role: "superadmin"`, `jti`, `iat`, `exp`, `type: "access"` | **No** — `/api/superadmin/login` returns no `refresh_token` and no `expires_in` (`superadmin_router.py:639-650`) |

**Verification & revocation (`verify_token` `:289` + `middleware/auth_middleware.py:85-139`):**
1. `jwt.decode(..., algorithms=["HS256"])` verifies signature and `exp`.
2. Role inference (`:327-343`): `role == "superadmin"` → requires `admin_id`/`email`/`parent_id`; `is_student == True` or `role == "student"` → requires `child_id`/`student_id`; otherwise requires `parent_id`.
3. **Revocation check (`assert_token_not_revoked`):** hashes the raw access token with SHA-256, checks `sessions/{token_hash[:32]}` (fallback query `sessions.where("token_hash", "==", hash).limit(1)`):
   - Firestore exception → **fail closed (`401`)**.
   - `revoked == True` → `401 "Token has been revoked. Please login again."`
   - **No session document (`state is None`) → `401` only when `ENVIRONMENT == "production"`** (`:133`). In development/staging, any validly signed JWT is accepted even without a `sessions` record (`SHR01-GAP-02`).
4. `verify_token` does **not** check `type == "access"` itself — `middleware/testing_auth.py:77-82` enforces `type in (None, "access")` so a `refresh` token cannot call protected APIs.

### C.2 Three Backend Auth Stacks (`ADM06-GAP-01`, `GAP-01`)

| Stack | File & Dependency | Accepted Credential | Returned Principal | Used By |
|---|---|---|---|---|
| **1. Verified legacy principal** | `middleware/testing_auth.py` → `get_current_user` / `get_verified_principal` | Custom HS256 access JWT + Firestore revocation check | `MockUserDict(str)` (string UID with dict keys `uid`, `role` ∈ `parent`/`student`/`superadmin`, `parent_id`, `student_id`, `child_id`, `is_*`) | Most canonical `/api/*` routers (incl. `verification_router.py:31`) |
| **2. Legacy string / role guards** | `middleware/auth_middleware.py` → `get_current_user`, plus `get_current_superadmin` in `superadmin_router.py` | Custom HS256 access JWT + revocation check | Plain `str` (`parent_id or student_id`) or admin `dict` | Older `/api/auth/*` handlers & `/api/superadmin/*` |
| **3. v1 Firebase principal** | `core/security.py` → `get_current_principal` / `require_roles` | **Firebase ID token** via `auth.verify_id_token` (or `X-User-Id`/`X-User-Role` headers when `TESTING_MODE=true`) | Pydantic `Principal(user_id, role, name)` with roles `("student", "teacher", "parent", "admin")` | `/api/v1/*` routers — **rejects canonical HS256 JWTs with `401`** (`GAP-01`) |

- **Ownership helper (`testing_auth.py:145-183`):** `authorize_student_target(principal, target_student_id)` permits (a) Student self, (b) Parent whose `ChildService.get_children_for_parent(parent_id)` contains the target, or (c) SuperAdmin; otherwise raises `403`. `default_student_scope` picks the alphabetically first linked child for a Parent (`:168-171`) — multi-child Flutter screens must always pass `student_id`/`child_id` explicitly.
- **Firebase ID tokens** are also verified only inside Google OAuth exchange (`login_service.py:491`, `auth_service.py:279`) to mint canonical HS256 JWTs.

### C.3 Web Client (`Frontend_Website/src/context/`, `src/lib/api.ts`)

- **Storage layout (`AuthContext.tsx:67-76`, `AuthProvider.tsx:84-115`):**
  - Role session objects in `localStorage`: `eklavya_parent_session`, `eklavya_child_session`, `eklavya_superadmin_session`.
  - Global active pointer in `localStorage`: `eklavya_token`, `eklavya_user`, `eklavya_role`.
  - **Per-tab role pointer** in `sessionStorage`: `eklavya_tab_role` (bundle `per-tab-auth-v4`), allowing a Parent tab and a Student tab in the same browser profile without token fights.
- **Restore coherence check (`AuthProvider.tsx:34-51`):** `isSessionCoherent` decodes the JWT payload (base64url), rejects expired `exp` or fabricated non-JWT tokens, and requires at least one overlapping ID across `[parent_id, student_id, child_id, admin_id]` and session IDs.
- **Request & refresh (`lib/api.ts`):**
  - `getActiveToken()` (`:47-61`) reads `sessionStorage.eklavya_tab_role` → `localStorage[roleKey].token`, **falling back to global `localStorage.eklavya_token`** (`:60`) if the tab pointer is absent (`SHR01-GAP-04`).
  - On `401` (non-refresh URL, not yet `_retried`), `refreshAccessToken()` (`:112-146`) runs a **module-level single-flight promise**, calls `/api/auth/token/refresh/child` or `/api/auth/token/refresh` with `{refresh_token}` (15s timeout), persists rotated tokens via `persistRotatedTokens`, and retries the original request once. SuperAdmin has no refresh endpoint → `401` propagates to the caller.
  - **Dev-only SuperAdmin shortcut (`AuthProvider.tsx:133-146`):** `switchDemoRole('superadmin')` posts hardcoded `admin@eklavya.ai` / `SuperAdmin123!` guarded by `import.meta.env.DEV` (`ADM01-GAP-05`).
  - **Role-scoped logout (`:188-220`):** removes the role's storage key and clears `last_schedule_*` cache keys; does **not** call `/api/superadmin/logout` (`ADM01-GAP-01`).

### C.4 Flutter Client (`Android_App/lib/core/session/`, `core/network/auth_interceptor.dart`)

- **Session model (`session.dart:8-116`):** immutable `Session{token, refreshToken, actorId, displayName, isStudent, obtainedAtEpochMs, expiresInSeconds}`. `isExpired()` compares `DateTime.now()` against `obtainedAt + expiresIn*1000`. **Limitation:** `isStudent: bool` cannot distinguish `parent` from `superadmin`, and `fromJson` requires non-null `refresh_token` and `expires_in` (`:80, 85`) — both absent in `/api/superadmin/login` (`GAP-02`, `SHR01-GAP-05`).
- **Role enum (`session_scope.dart:2-14`):** `enum Role { parent, child }` with `storagePrefix` `parent_session` / `child_session` — **no `superadmin` value**.
- **Encrypted storage (`secure_session_storage.dart`):** writes 7 fields (`token`, `refresh_token`, `actor_id`, `display_name`, `is_student`, `obtained_at`, `expires_in`) to `FlutterSecureStorage` under `{role.storagePrefix}.{field}`; stores only `active_role` (`"PARENT"` / `"CHILD"`) in `SharedPreferences`. Corrupt numeric fields or read errors clear only the affected role (`:74-93`).
- **Session manager (`session_manager.dart:54-196`):** caches `_cachedParent` and `_cachedChild` in memory, exposes `activeSession` broadcast stream, switches fallback scope on `clear(role)` (`:141-163`), and throws `NoSessionException(role)` from `requireToken` / `switchTo`.
- **Dio interceptor (`auth_interceptor.dart`):**
  - **Public-route check (`:31-35`):** skips Bearer when path contains `/api/auth/login`, `/api/auth/register`, `/api/auth/token/refresh`, **`/verify/`**, or `/health`. Because backend `POST /verify/email/send` and `/verify/phone/send` require `Depends(get_current_user)` (`verification_router.py:70`), skipping `/verify/` strips the token and causes `401` (`PAR01-GAP-03`).
  - **Single-flight refresh (`:51-166`):** on `401` (not `/token/refresh`, not already retried), skips refresh if another request already rotated the token (`sentHeader != currentHeader`), otherwise coalesces concurrent `401`s per `Role` in `_inFlightRefreshes`. Uses a separate bare `refreshDio` to avoid interceptor recursion, persists both tokens atomically via `updateTokens`, marks `extra['is_auth_retry'] = true`, and retries once. On failure, clears that role and emits `SessionExpired(role)` on `SessionEventBus`.

---

## D. Shared Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter | Canonical Details / Cross-Reference |
|---|---|---|---|---|---|
| Parent email/phone/Google login & registration | **Partially implemented** | `auth_router.py`, `login_router.py` | `LandingAndAuth.tsx` | `AuthRemoteDataSource` + Parent pages | `../02_PARENT_DOCUMENTATION/01_PARENT_AUTHENTICATION.md` |
| Student username/password login & refresh | **Partially implemented** | `/api/auth/login/child`, `/token/refresh/child` | `LandingAndAuth.tsx` | `child_login_page.dart`, `AuthRemoteDataSource` | `../01_STUDENT_DOCUMENTATION/01_STUDENT_AUTHENTICATION.md` |
| SuperAdmin bcrypt login & token revocation | **Partially implemented** (no throttle/MFA `ADM01-GAP-02`) | `/api/superadmin/login`, `/logout` | `SuperAdminLogin.tsx` | **Not implemented** (`GAP-02`) | `../03_SUPERADMIN_DOCUMENTATION/01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md` |
| Email / phone OTP verification (10-min TTL) | **Broken / inconsistent** (non-CSPRNG `SHR01-GAP-01`, Flutter `/verify/` `401` `PAR01-GAP-03`) | `verification_router.py`, `verification_service.py` | `LandingAndAuth.tsx` | OTP screens exist; send calls lack Bearer | `PAR-01`, `STU-01` |
| Parent password reset via email code | **Broken / inconsistent** (Firebase lockout `PAR01-GAP-01`, Web prod inputs `PAR16-GAP-01`, Flutter stub `PAR16-GAP-02`) | `/api/auth/password/forgot`, `/reset` | `LandingAndAuth.tsx` | False unavailable stub | `PAR-01`, `PAR-20` |
| Role-isolated session storage & cold-start restore | **Partially implemented** | — | 3 roles (`per-tab-auth-v4`) | 2 roles only (`parent`, `child`) | `SHR01-GAP-04`, `SHR01-GAP-05` |
| Single-flight token refresh & retry-once | **Partially implemented** (Web & Flutter work for Parent/Student; no SuperAdmin refresh) | `/api/auth/token/refresh[/child]` | `lib/api.ts:110-172` | `auth_interceptor.dart:51-166` | `SHR-03` |
| Cross-role target authorization (`authorize_student_target`) | **Partially implemented** (fragmented across routers `PAR18-GAP-01`) | `testing_auth.py:145-183` | `RequireSuperadmin` & route guards | `GoRouter` redirect | `ADM-06`, `PAR-18` |
| Unified `/api/v1` Firebase-token auth | **Broken / inconsistent** (`GAP-01`) | `core/security.py` | Not used by Web | Out of MVP scope (`REC-02`) | `GAP-01`, `ADM15-GAP-02` |

---

## E. Shared Workflows & UI States

### E.1 Authenticated Request, Single-Flight Refresh & Retry (Target Contract Preserving Existing Design)

```mermaid
sequenceDiagram
    autonumber
    actor U as User (Student / Parent / SuperAdmin)
    participant UI as Flutter Screen / Web Page
    participant API as Dio / Axios Client
    participant SM as Role Session Store
    participant BE as FastAPI (/api/*)
    participant FS as Firestore (sessions)

    U->>UI: Open protected screen
    UI->>SM: Read session for active role
    alt No session or corrupt/expired beyond refresh
        SM-->>UI: null
        UI->>U: Redirect to role login (?redirect=<path>)
    else Valid or refreshable session
        UI->>API: GET /api/... (attach Bearer <access_token>)
        API->>BE: Authorized request
        BE->>BE: Verify HS256 signature + exp + type=access
        BE->>FS: Check sessions/{sha256(token)[:32]}.revoked
        alt Token valid & not revoked
            BE-->>API: 200 OK (real data)
            API-->>UI: Render data
        else 401 (expired / revoked)
            BE-->>API: 401 Unauthorized
            alt Role == superadmin (no refresh token)
                API->>SM: Clear superadmin session
                API-->>UI: Emit SessionExpired -> /superadmin/login
            else Role == student or parent
                API->>SM: Single-flight POST /api/auth/token/refresh[/child]
                alt Refresh succeeds
                    SM->>SM: Atomically persist rotated (token, refresh_token)
                    API->>BE: Retry original request once (is_auth_retry=true)
                    BE-->>API: 200 OK
                    API-->>UI: Render data
                else Refresh fails (401 / network)
                    API->>SM: Clear ONLY this role's session
                    API-->>UI: Emit SessionExpired(role) -> role login
                end
            end
        end
    end
```

### E.2 Cold-Start Role Resolution & Session Isolation

```mermaid
flowchart TD
    A[App launch / Web page refresh] --> B[Load stored sessions per role]
    B --> C{Coherence check<br/>signature shape, exp, matching UID}
    C -->|Invalid / expired & unrefreshable| D[Purge corrupt role slot only]
    C -->|Valid| E[Read active role pointer]
    D --> E
    E --> F{Active role?}
    F -->|student| G[/student shell/]
    F -->|parent| H[/parent shell/]
    F -->|superadmin| I[/superadmin shell/]
    F -->|none| J[Role-choice / Login screen]
    G & H & I --> K[Feature repositories call API client<br/>which attaches ONLY active role token]
```

### E.3 Shared UI State Requirements (Consumed by All Persona Login/Shell Screens)

| State | Trigger | Required UI behavior | Forbidden behavior |
|---|---|---|---|
| **Restoring session** | Cold start while reading secure storage / validating token | Branded splash / skeleton (`GlassCard` shimmer) with no flash of protected content | Rendering dashboard with stale demo/default IDs |
| **Submitting credentials** | Login / OTP / reset button pressed | Disable submit, show inline spinner, keep entered email/username (never log password) | Double-submit creating duplicate sessions/orders |
| **Invalid credentials (`401`)** | Wrong password, unknown email, bad OTP | Uniform inline error ("Invalid credentials" / "Invalid or expired code"); preserve email field | Revealing whether an email is registered (`404` vs `401`) |
| **Wrong role (`403`)** | Authenticated user hits role-restricted route/API | Clear message + switch-to-correct-portal action; never silently swap tokens | Calling `/demo-session` or retrying with another role's token |
| **Session expired** | Refresh token expired/revoked or SuperAdmin `401` | Dismiss user-scoped cached providers, show "Session expired — please sign in again", return to original `?redirect=` after login | Redirect loop between dashboard and login |
| **Offline / network timeout** | Refresh or `/me` fails with `DioExceptionType.connection*` | Keep encrypted session intact, show offline banner + Retry; do **not** wipe valid credentials on transient network loss | Treating a 15s timeout as a revoked session (current `auth_interceptor.dart:154-156` clears role on **any** exception — see `SHR-03`) |
| **Rate limited (`429`)** | Login/OTP throttle | Show `retry_after` countdown and disable resend until elapsed | Hammering resend in a tight loop |

---

## F. Shared API Contract (Verified Against Routers)

All paths below are mounted in `Backend/main.py:369-395, 531`. **No `/v1` prefix** is used for canonical auth. Flutter methods map to `Android_App/lib/features/auth/data/datasources/auth_remote_data_source.dart` unless noted.

| Method & Path | Auth Header | Request Body (JSON) | Success (`200`/`201`) Keys | Error Codes | Flutter / Web Consumer |
|---|---|---|---|---|---|
| `POST /api/auth/register/parent/email` | None | `{email, password, language}` (`en`/`hi`/`mr`) | `201`: `{parent_id, email, phone, verification_required, message}` | `400` (duplicate/weak pw), `422`, `500` | `AuthRemoteDataSource` / `LandingAndAuth.tsx` |
| `POST /api/auth/register/parent/phone` | None | `{phone (+91…), language}` | `201`: `{parent_id, email: null, phone, verification_required, message}` | `400`, `422`, `500` | `AuthRemoteDataSource` |
| `POST /api/auth/register/parent/google` | None | `{id_token, language}` | `201`: `AuthResponse` | `400`, `401`, `500` | `auth_router.py` |
| `POST /api/auth/login/email` | None | `{email, password}` | `200`: `LoginResponse` (below) | `401` (invalid), `404` (profile missing — to normalize to `401`, `PAR01-GAP-04`), `422`, `500` | `loginWithEmail` |
| `POST /api/auth/login/phone` | None | `{phone, otp}` | `200`: `LoginResponse` | `400`/`401`, `422`, `500` | `loginWithPhone` |
| `POST /api/auth/login/google` | None | `{id_token}` | `200`: `LoginResponse` | `401` (bad Firebase token), `422`, `500` | `loginWithGoogle` |
| `POST /api/auth/login/child` | None | `{username, password}` | `200`: `LoginResponse` (student variant) | `401`, `500`, `422` | `loginChild` |
| `POST /api/auth/token/refresh` | None | `{refresh_token}` | `200`: `{token, refresh_token, expires_in: 86400}` | `401`/`400` (expired/revoked/not found), `422` | `refreshToken` (bare Dio) |
| `POST /api/auth/token/refresh/child` | None | `{refresh_token}` | `200`: `{token, refresh_token, expires_in: 86400}` | `401`/`400`, `422` | `refreshChildToken` (bare Dio) |
| `POST /api/auth/logout` | `Bearer <parent access>` | — | `200`: `{message: "..."}` (`LogoutResponse`) | `401`, `500` | `logout` |
| `POST /api/auth/logout/child` | `Bearer <student access>` | — | `200`: `LogoutResponse` | `401`, `500` | `logoutChild` |
| `GET /api/auth/me` | `Bearer <parent access>` | — | `200`: parent profile dict | `401`, `404`, `500` | `getParentProfile` |
| `GET /api/auth/me/child` | `Bearer <student access>` | — | `200`: child profile dict | `401`, `404`, `500` | `getChildProfile` |
| `POST /api/auth/password/forgot` | None | `{email}` | `200`: `{message, ...}` (dev may include `code`) | `400`, `422`, `500` | `PAR-01` / `PAR-16` |
| `POST /api/auth/password/reset` | None | `{email, code, new_password}` | `200`: `{message}` | `400` (invalid/expired code), `422`, `500` | `PAR-01` (`PAR01-GAP-01`) |
| `POST /verify/email/send` *(also mounted at `/api/verify/email/send`, hidden from OpenAPI)* | **Required** (`get_current_user`) | `{email}` | `200`: `{message, code?}` (10-min 6-char code) | `400`, **`401`** (missing Bearer), `422`, `500` | `PAR01-GAP-03`, `SHR01-GAP-03` |
| `POST /verify/email/confirm` *(also `/api/verify/email/confirm`)* | None | `{email, code}` (6-char) | `200`: `VerificationResponse` | `400` (invalid/expired), `404`, `422`, `500` | `PAR-01`, `STU-01` |
| `POST /verify/phone/send` *(also `/api/verify/phone/send`)* | **Required** (`get_current_user`) | `{phone}` | `200`: `{message, ...}` (10-min 6-digit OTP) | `400`, **`401`**, `422`, `500` | `PAR01-GAP-03` |
| `POST /verify/phone/confirm` *(also `/api/verify/phone/confirm`)* | None | `{phone, otp}` | `200`: `VerificationResponse` | `400`, `404`, `422`, `500` | `PAR-01` |
| `POST /api/superadmin/login` | None | `{email, password}` | `200`: `{status: true, message, token, admin_id, name, email, role: "superadmin", demo_accounts?}` — **no `refresh_token`, no `expires_in`** | `401` (uniform), `422`, `500` (`ADM01-GAP-02` adds `429`) | `ADM-01` (`SHR01-GAP-05`) |
| `POST /api/superadmin/logout` | `Bearer <admin access>` | — | `200`: `{status: true, message}` | `401`, `403`, `500` | `ADM-01` (`ADM01-GAP-01`) |
| `POST /api/superadmin/demo-session` | None (disabled in prod) | `{role: "student"\|"parent"}` | `200`: `{active_session, all_sessions}` | `403` (prod / superadmin role), `422` | Dev only (`ADM01-GAP-06`) |

### F.1 Canonical `LoginResponse` Shape (`Backend/models/login_models.py`)

```json
{
  "token": "<hs256_access_jwt>",
  "refresh_token": "<hs256_refresh_jwt>",
  "parent_id": "parent_or_child_uid",
  "email": "user@example.com",
  "phone": null,
  "expires_in": 86400,
  "name": "Display Name",
  "username": "student_username",
  "is_student": false,
  "role": "parent"
}
```

> **Client parsing rule (`SHR01-GAP-05` / `SHR01-GAP-06`):** Student login responses and JWTs historically rely on `is_student: true`, `child_id`, and `student_id` rather than a uniform `role: "student"` claim, and SuperAdmin login returns neither `refresh_token` nor `expires_in`. Clients must tolerate optional `refresh_token`/`expires_in`/`role` and normalize role from the **login endpoint used** + token claims, never from a single field alone.

### F.2 Error Envelopes Clients Must Handle

| HTTP | Body shape | Source |
|---|---|---|
| `401` | `{"detail": "Invalid or expired token. Please login again."}` (+ `WWW-Authenticate: Bearer`) | `middleware/testing_auth.py:71-75`, `auth_middleware.py` |
| `403` | `{"detail": "SuperAdmin privileges required"}` / `{"detail": "This endpoint requires a student account."}` | `testing_auth.py:200`, `superadmin_router.py` |
| `422` | `{"detail": [{"type": "...", "loc": ["body", "field"], "msg": "...", "input": ...}]}` | FastAPI / Pydantic validation |
| `429` | `{"error": "RATE_LIMIT_EXCEEDED", "message": "...", "limit": ..., "retry_after": ..., "reset": ...}` | `middleware/rate_limiter.py` (CORS header fix `ADM16-GAP-02`) |

---

## G. Database & Client Storage Contract

### G.1 Firestore Collections (Server-Only; `firestore.rules` default-deny)

| Collection | Document ID | Key Fields Written by Auth | Used By |
|---|---|---|---|
| `sessions` | `{sha256(access_token)[:32]}` (SuperAdmin) or auto-ID `.add()` (Parent/Student `login_service.py:113`) | `token_hash` (SHA-256 hex), `refresh_token_hash` (Parent/Student), `parent_id` / `user_id`, `role`, `revoked` (bool), `created_at`, `expires_at`, `refresh_expires_at`, `last_activity`, `revoked_at?` | `auth_middleware._token_session_state` (`:85-100`), `login_service.refresh_access_token` (`:623-645`), all three logout endpoints |
| `verification_codes` | Auto-ID | `email` or `phone`, `code_hash` (`_code_hash`), `type` (`"email"` / `"phone"` / reset), `created_at`, `expires_at` (10 min), `used` / consumed flag | `verification_service.py:219-245, 306, 423-438, 535-561` |
| `parents` | `{parent_id}` (Firebase Auth UID) | `email`, `phone`, `password_hash`, `language`, `email_verified`, `phone_verified`, `created_at` | `auth_service.py`, `login_service.py:648` |
| `children` | `{child_id}` | `username`, `password_hash`, `parent_id`, `name`, `target_exam` / `exam_type` | `child_service.py`, `login_service.login_with_child` |
| `audit_events` | Auto-ID | `action` (`SUPERADMIN_LOGIN`, `SUPERADMIN_LOGIN_FAILED`, `SUPERADMIN_LOGOUT`), `actor`, `detail`, `ts` | `superadmin_router.py:614, 629, 680` |

> **Ownership & security:** Clients **never** read or write `sessions`, `verification_codes`, or password hashes directly. All token verification and revocation run in FastAPI with the Firebase Admin SDK.

### G.2 Web Browser Storage Keys

| Storage | Key | Contents | Scope / Cleanup |
|---|---|---|---|
| `localStorage` | `eklavya_parent_session`, `eklavya_child_session`, `eklavya_superadmin_session` | Serialized `UserSession` (`token`, `refresh_token?`, `role`, IDs, profile) | Shared across tabs of one origin; removed per role on logout |
| `localStorage` | `eklavya_token`, `eklavya_user`, `eklavya_role` | Global active-role pointer (fallback) | Updated on role switch/login; removed when active session cleared |
| `localStorage` | `last_schedule_*` | Cached schedule payloads | Purged on `logoutRole` (`AuthProvider.tsx:191-193`) |
| `localStorage` | `eklavya_exam`, `eklavya_superadmin_audit` (legacy) | Selected exam; forgeable local audit (`ADM17-GAP-05`) | Audit key slated for removal (`ADM-21` Wave 1) |
| `sessionStorage` | `eklavya_tab_role` | Active role for **this tab** (`per-tab-auth-v4`) | Read first by `getActiveToken()` (`api.ts:49`) |

### G.3 Flutter On-Device Storage Keys

| Store | Key | Contents |
|---|---|---|
| `FlutterSecureStorage` | `parent_session.{token,refresh_token,actor_id,display_name,is_student,obtained_at,expires_in}` | Parent credentials (encrypted at rest: Keychain / EncryptedSharedPreferences) |
| `FlutterSecureStorage` | `child_session.{token,refresh_token,actor_id,display_name,is_student,obtained_at,expires_in}` | Student credentials |
| `FlutterSecureStorage` *(proposed — `SHR01-GAP-05`)* | `superadmin_session.{token,actor_id,display_name,role,obtained_at,expires_in}` | SuperAdmin credentials (no `refresh_token`) |
| `SharedPreferences` | `active_role` | Non-secret active role string (`"PARENT"`, `"CHILD"`, proposed `"SUPERADMIN"`) |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Role model (`core/session/session_scope.dart`):**
   - Replace the 2-value `Role { parent, child }` and `Session.isStudent: bool` with a canonical 3-value role enum (`student`, `parent`, `superadmin`), keeping `isStudent`/`isParent`/`isSuperAdmin` as derived getters for backward compatibility with existing widgets.
   - Add `storagePrefix` `superadmin_session` and a v1→v2 migration in `SecureSessionStorage.readSession` that infers `role` from the old key prefix when reading existing installs (never logging out existing Parent/Student users on upgrade).
2. **Session model (`core/session/session.dart`):**
   - Make `refreshToken` nullable (or empty-string normalized) and default `expiresInSeconds` from JWT `exp - iat` when absent (SuperAdmin login returns neither field).
   - Add a client-side `isCoherent` check mirroring Web `AuthProvider.tsx:34-51`: decode base64url JWT claims without trusting them for auth, verify `exp`, and verify `actorId` matches one of `parent_id`/`child_id`/`student_id`/`admin_id`.
3. **Session manager (`core/session/session_manager.dart`):**
   - Generalize `_cachedParent`/`_cachedChild` to a `Map<AppRole, Session?>` so adding `superadmin` never falls through to Parent (`ADM19-GAP-05`).
   - Keep `clear(role)` role-scoped: purging a Student session must never delete a Parent or SuperAdmin session, and user-scoped Riverpod caches (`ScheduleRepository`, `ParentChildContext`, AI chat controllers) must be invalidated on role change.
4. **Auth interceptor public-route allowlist (`core/network/auth_interceptor.dart`):**
   - Replace substring matching (`path.contains('/verify/')`) with an **exact normalized path allowlist** of genuinely unauthenticated endpoints: `/api/auth/login/email`, `/login/phone`, `/login/google`, `/login/child`, `/api/auth/register/*`, `/api/auth/token/refresh[/child]`, `/api/auth/password/forgot`, `/api/auth/password/reset`, `/verify/email/confirm`, `/verify/phone/confirm`, `/api/superadmin/login`, `/api/superadmin/demo-session`, `/health`, `/ready`, `/api/superadmin/public-stats`.
   - **Attach Bearer** on `/verify/email/send` and `/verify/phone/send` (`PAR01-GAP-03`).
   - Distinguish **definitive auth rejection** (`401`/`403` from refresh endpoint) from **transient network/5xx failure**: only clear the stored session on `401`/`403` or explicit logout; keep credentials and surface retryable offline state on timeout/`503` (see `SHR-03`).
5. **API service & repository:**
   - Extend `AuthRemoteDataSource` with `loginSuperAdmin`, `logoutSuperAdmin`, `forgotParentPassword`, `resetParentPassword`, `sendEmailVerification`, `confirmEmailVerification`, `sendPhoneOtp`, `confirmPhoneOtp`.
   - Keep refresh calls on a **bare Dio instance** (no auth interceptor) to prevent recursive refresh loops.
6. **Router contract (`GoRouter`):**
   - Centralize `redirect` logic on `SessionManager.activeSession`: unauthenticated → `/auth/role-select` (or `/superadmin/login` for `/superadmin/*`) with sanitized internal `?redirect=`; authenticated visiting a login route → role home; wrong-role route → role home (never auto-swap credentials).
7. **Reusable UI widgets:**
   - `AuthTextField` (obscure toggle, autofill hints, Light Lavender focus ring), `OtpInputRow` (6-char alphanumeric for email, 6-digit numeric for phone, paste support, resend countdown), `SessionExpiredBanner`, and `RoleGuard` — specified visually in `THEME_AND_DESIGN_SYSTEM.md` and `COMMON_WIDGETS.md`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Unify backend principal & fail-closed env (`ADM06-GAP-01`, `ADM16-GAP-01`):** Set `ENVIRONMENT=production` in `Dockerfile`/`start-prod.sh` with `ALLOW_LOCAL_DEV_DEFAULTS=true` for local dev; converge routers on `get_verified_principal` / `authorize_student_target`; keep `/api/v1/*` out of mobile MVP until Firebase-token exchange or unified verification is approved (`GAP-01`) | One principal contract on canonical `/api/*`; stateless tokens rejected outside explicit dev mode (`SHR01-GAP-02`) | `STU-23` / `PAR-19` / `ADM-21` Wave 0 PR train |
| 2 | **Harden OTP & password security (`SHR01-GAP-01`, `PAR01-GAP-01`/`04`):** Replace `random.choices` with `secrets.choice` in `verification_service.py:128, 148`; remove plaintext code `logger.debug` calls; normalize unknown-email login to `401`; make password reset update Firebase Auth + Firestore atomically and revoke all `sessions` for the UID | CSPRNG OTPs; no code leakage in logs; zero reset lockouts | Step 1; test SMTP + `FIREBASE_API_KEY` |
| 3 | **Normalize auth DTOs & canonical verification path (`SHR01-GAP-03`/`05`/`06`):** Add explicit `role: "student"` + `jti` to student/refresh tokens (accept legacy claims during transition); add `expires_in: 86400` to `/api/superadmin/login`; deprecate the hidden `/api/verify/*` duplicate mount after confirming zero callers | OpenAPI accurately documents every auth/verify route | Step 1 |
| 4 | **Upgrade Flutter `Session`, `AppRole` & `SecureSessionStorage` (`GAP-02`, `SHR01-GAP-05`):** Add `superadmin`, nullable refresh token, coherence check, and non-destructive v1→v2 key migration | Existing Parent/Student sessions survive app upgrade; admin sessions persist across restart | Step 3 contract |
| 5 | **Fix Flutter `AuthInterceptor` allowlist & offline handling (`PAR01-GAP-03`, `SHR-03`):** Exact-match public routes; attach Bearer on `/verify/*/send`; clear session only on `401`/`403`, not network timeouts | Email/phone send returns `200`; airplane-mode blip does not log the user out | Step 4 |
| 6 | **Complete Web session hardening (`ADM01-GAP-01`/`05`, `SHR01-GAP-04`):** Call `/api/superadmin/logout` on admin logout; keep admin token per-tab (`sessionStorage`) or httpOnly cookie per owner decision; remove global-pointer fallback ambiguity once all tabs set `eklavya_tab_role` | Zero cross-tab token fights; no persistent admin token in `localStorage` | Step 3 |
| 7 | **Wire router guards, role-scoped cache invalidation & shared auth widgets:** Implement `GoRouter.redirect` + `?redirect=` round-trip, Riverpod `autoDispose`/role-keyed providers, and shared `OtpInputRow` / `AuthTextField` | Deep links survive login; switching roles never shows prior user's data | Steps 4–6 |
| 8 | **Execute cross-role auth test matrix (§J) on staging:** Run Backend pytest (3.12 & 3.14), Web build/DOM tests, Flutter unit/widget tests, and real Chrome + Android login/refresh/logout journeys | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR01-T01` | Parent, Student & SuperAdmin login | Backend + Flutter widget + Chrome/Android | Each role receives a working token, lands on its own shell, and `/me` (or `/overview`) returns that exact UID |
| `SHR01-T02` | Missing / malformed / expired / wrong-secret / `alg:none` token | Backend API | `401` with `WWW-Authenticate: Bearer`; zero handler execution; Web/Flutter redirect to the correct role login |
| `SHR01-T03` | Refresh token used as access token | Backend API | `401 "An access token is required"` (`testing_auth.py:77-82`) |
| `SHR01-T04` | Logout & revocation persistence | Backend + staging restart | After `/logout`, `/logout/child`, or `/superadmin/logout`, reusing the old access token returns `401 "revoked"` **even after FastAPI restarts**; other role's session on the same device stays logged in |
| `SHR01-T05` | Concurrent `401`s trigger single-flight refresh | Flutter unit + Web test | Fire 5 parallel requests with an expired access token → **exactly 1** `/token/refresh` call → all 5 retry once with the rotated token |
| `SHR01-T06` | Refresh token expired / revoked | Backend + Flutter widget | Clears **only** the expired role, emits `SessionExpired(role)`, preserves other role sessions, returns to `?redirect=` after re-login |
| `SHR01-T07` | Offline / `503` during refresh or `/me` | Flutter unit + widget | Stored credentials **not** wiped; offline/retry UI shown; recovers automatically when connectivity returns |
| `SHR01-T08` | `/verify/email/send` & `/verify/phone/send` | Flutter + Backend | Requests carry `Authorization: Bearer` and return `200`; confirm endpoints work without Bearer; OTPs expire after 10 min and are single-use |
| `SHR01-T09` | Wrong-role access | Backend + Flutter + Web | Student JWT → `403` on `/api/superadmin/*` & `/api/auth/me`; Parent JWT → `403` on `/api/superadmin/*` & `/api/auth/me/child`; SuperAdmin JWT → `403` on payer routes |
| `SHR01-T10` | Corrupt secure storage / app upgrade | Flutter unit | Truncated/corrupt fields clear only the affected role; v1 (`parent_session.*`, `child_session.*`) installs migrate to v2 role enum without logout |
| `SHR01-T11` | Open redirect & cross-tab isolation | Web DOM + Chrome | `?redirect=https://evil.example` ignored; Parent tab and Student tab open simultaneously issue API calls with their own tokens |
| `SHR01-T12` | Log hygiene | Backend log inspection | No plaintext passwords, JWTs, OTPs, or verification codes appear in application logs (`SHR01-GAP-01`) |

---

## K. Gaps & Recommendations

### Confirmed Issues (Cross-Referenced + Newly Confirmed Shared Gaps)

1. **`SHR01-GAP-01` (P1 — Non-CSPRNG OTP generation & plaintext OTP debug logging):**
   - **Evidence:** `Backend/services/verification_service.py:128` (`random.choices(characters, k=6)`) and `:148` (`random.choices(string.digits, k=6)`) use Python's Mersenne Twister PRNG instead of `secrets`, and `:129, 149` log the plaintext code at `DEBUG` level.
   - **Impact:** Predictable PRNG state and log exposure weaken email/phone verification and password-reset codes.
   - **Required fix:** Use `secrets.choice` and remove plaintext code logging (Step 2).

2. **`SHR01-GAP-02` (P1 — Session-existence check is enforced only when `ENVIRONMENT=production`):**
   - **Evidence:** `Backend/middleware/auth_middleware.py:133-139` rejects tokens with no `sessions` record (`state is None`) **only** if `ENVIRONMENT == "production"`; `Dockerfile` and `start-prod.sh` never set `ENVIRONMENT` (`ADM16-GAP-01`). Additionally, `login_service.py:113` uses `.add()` (auto-ID) for Parent/Student sessions while `auth_middleware.py:91` first probes `sessions/{hash[:32]}` and falls back to a `where("token_hash", ...)` query on every request.
   - **Required fix:** Fail closed consistently outside explicit `ALLOW_LOCAL_DEV_DEFAULTS=true`, standardize session doc IDs on `token_hash[:32]`, and add a composite index on `refresh_token_hash` if queried (`login_service.py:624`).

3. **`SHR01-GAP-03` (P1 — Dual-mounted verification routes & Flutter `/verify/` Bearer stripping):**
   - **Evidence:** `Backend/main.py:379-388` mounts `verification_router` at both `""` and `"/api"` (`include_in_schema=False`), hiding `/api/verify/*` from OpenAPI. `verification_router.py:70` requires `get_current_user` on `/verify/email/send`, while `Android_App/lib/core/network/auth_interceptor.dart:34` treats any path containing `/verify/` as public (`PAR01-GAP-03`).
   - **Required fix:** Keep canonical `/api/verify/*` (or `/verify/*`) as the single documented path and use an exact public-route allowlist in Flutter (Steps 3 & 5).

4. **`SHR01-GAP-04` (P2 — Web tokens in `localStorage` with global-pointer fallback):**
   - **Evidence:** All three role sessions (including SuperAdmin) persist in `localStorage` (`AuthContext.tsx:67-76`), and `getActiveToken()` falls back to global `localStorage.eklavya_token` (`api.ts:60`) when `sessionStorage.eklavya_tab_role` is unset — exposing tokens to any XSS payload and risking wrong-role attachment in untagged tabs (`ADM01-GAP-05`).
   - **Required fix:** Move SuperAdmin token to per-tab `sessionStorage` (or httpOnly cookie per owner decision), ensure every protected route initializes `eklavya_tab_role`, and keep `isSessionCoherent` enforcement.

5. **`SHR01-GAP-05` (P1 — Flutter `Session` & `Role` cannot represent SuperAdmin):**
   - **Evidence:** `session_scope.dart:2-4` defines only `parent` and `child`; `session.dart:15, 80-85` uses `isStudent: bool` and requires non-null `refresh_token` and `expires_in`, both absent from `/api/superadmin/login` (`superadmin_router.py:639-647`). Cross-references `GAP-02`, `ADM00-GAP-01`, `ADM19-GAP-05`.
   - **Required fix:** Implement Step 4 (3-role enum + nullable refresh token + JWT-derived expiry).

6. **`SHR01-GAP-06` (P2 — Inconsistent role & `jti` claims across token types):**
   - **Evidence:** `generate_student_access_token` (`token_service.py:506-515`) omits `role: "student"` (relying on `is_student: true`), `generate_refresh_token` (`:260-265`) omits `jti` and `role`, and `generate_superadmin_access_token` (`:201`) sets `parent_id: admin_id` (`ADM01-GAP-03`).
   - **Required fix:** Emit canonical `role` + `jti` on all new tokens while accepting legacy claims during a transition window (Step 3).

7. **Cross-referenced persona/master auth gaps (tracked in their owning modules):**
   - `GAP-01` / `ADM06-GAP-01`: Dual-auth `/api/v1` Firebase-token boundary vs. custom HS256 `/api/*` (`core/security.py:63-99`).
   - `PAR01-GAP-01` / `PAR01-GAP-04` / `PAR16-GAP-01` / `PAR16-GAP-02`: Password-reset Firebase lockout, `404` enumeration, hidden Web prod reset inputs, Flutter false stub.
   - `ADM01-GAP-01` / `ADM01-GAP-02` / `ADM01-GAP-06` / `ADM16-GAP-01`: Web admin logout not revoking, no admin login throttle/MFA, demo-session guard, unset production `ENVIRONMENT`.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Assumption (owner decision pending):** Initial Flutter release stays on canonical `/api/*` HS256 JWTs and defers `/api/v1/*` (`REC-02`) until the backend either exchanges Firebase custom tokens or accepts canonical JWTs in `core/security.py`.
- **Recommendation:** Keep access-token TTL at 24h for Student/Parent (with 30d rotating refresh) and shorten SuperAdmin access TTL (e.g., 1h, per `ADM-21` §K.1) once admin workflows stabilize.
- **Recommendation:** Add refresh-token reuse detection (if an already-rotated `refresh_token_hash` is presented, revoke the whole session family) in a future hardening iteration — currently `login_service.py:623-679` rotates the hash without family revocation.
- **Recommendation:** Do not introduce third-party auth SDKs in Flutter; reuse `dio`, `flutter_secure_storage`, and `shared_preferences` already in `Android_App/pubspec.yaml`. Google Sign-In on mobile requires `google_sign_in` plugin approval before implementing `/api/auth/login/google` natively.
