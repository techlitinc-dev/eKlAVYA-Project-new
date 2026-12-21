# Authentication & Authorization (Master)

## A. Document Information
- **Module ID:** MASTER-08
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `SYSTEM_ARCHITECTURE.md`
- **Source files analysed:** `Backend/services/{token_service,login_service,auth_service,verification_service,child_service}.py`, `Backend/middleware/{auth_middleware,testing_auth}.py`, `Backend/core/security.py`, `Backend/routers/{auth,login,verification,superadmin,payment}_router.py`, `Android_App/lib/core/{network/auth_interceptor.dart,session/*}`, `Android_App/lib/router/app_router.dart`

---

## B. Authentication Boundaries

| Boundary | Verifier | Token type | Routes |
|---|---|---|---|
| **A — Canonical product APIs** | `get_current_user` / `get_verified_principal` / `get_current_superadmin` | Custom **HS256 JWT** + Firestore `sessions` revocation check | All `/api/*` product routes except `/api/v1/*` |
| **B — eKlAVYA v1** | `core/security.get_current_principal` | **Firebase Auth ID token** (`verify_id_token`); `X-User-Id`/`X-User-Role` headers **only** when `TESTING_MODE=true` | `/api/v1/*` |

> **Mobile rule:** Authenticate via Boundary A. Never send Boundary A's JWT to `/api/v1/*` expecting it to pass Firebase verification.

---

## C. Credential & Registration Rules

| Flow | Endpoint | Validation rules (verified in Pydantic models) |
|---|---|---|
| Parent email register | `POST /api/auth/register/parent/email` | Valid `EmailStr`, password ≥ 8 chars, optional `name`, `phone`, `language` |
| Parent phone register | `POST /api/auth/register/parent/phone` | `phone` matches `^\+91[6-9]\d{9}$`, 6-digit OTP |
| Google register/login | `POST /api/auth/register/parent/google`, `/login/google` | Non-empty Google ID token (≥ 50 chars), verified via Firebase Admin |
| Parent email login | `POST /api/auth/login/email` | `EmailStr` + password ≥ 8 chars |
| Parent phone login | `POST /api/auth/login/phone` | `+91` 10-digit mobile + 6-digit numeric OTP |
| Student login | `POST /api/auth/login/child` | `username` (≥ 3 chars, `[a-zA-Z0-9_@.+-]+`) OR `email` + password (8–50 chars, ≥ 1 letter & ≥ 1 number) |
| SuperAdmin login | `POST /api/superadmin/login` | Env-provisioned email + password; returns 24h JWT (no refresh token) |
| Student creation | `POST /api/parent/children/create`, `/api/onboarding/child` | Authenticated Parent only; creates Firebase Auth user + `children` doc + link |
| Password reset | `POST /api/auth/password/forgot`, `/password/reset` | Email code (10-min expiry); generic response prevents enumeration |

---

## D. OTP Lifecycle (`services/verification_service.py`)

- **Email code:** 6-char alphanumeric; **Phone OTP:** 6-digit numeric.
- **Expiry:** `VERIFICATION_CODE_EXPIRY_MINUTES = 10` minutes; unparseable/missing timestamps fail closed (expired).
- **Storage:** `verification_codes` stores `code_hash` only (never plaintext); resending invalidates previous unused codes.
- **Delivery:** SMTP / Twilio when env-configured (`delivery_service.py`); dev-only code convenience outside production.

---

## E. JWT Lifecycle

| Property | Access token | Refresh token |
|---|---|---|
| Algorithm | HS256 (`JWT_SECRET` ≥ 32 chars in production) | HS256 |
| Lifetime | **86,400 s (24 hours)** | **2,592,000 s (30 days)** |
| Parent claims | `parent_id`, `role: "parent"`, `email?`, `phone?`, `jti`, `iat`, `exp`, `type: "access"` | `parent_id`, `iat`, `exp`, `type: "refresh"` |
| Student claims | `child_id`, `student_id`, `username`, `is_student: true`, `name?`, `jti`, `iat`, `exp`, `type: "access"` | `child_id`, `student_id`, `username`, `is_student: true`, `iat`, `exp`, `type: "refresh"` |
| SuperAdmin claims | `admin_id`, `parent_id`, `email`, `name`, `role: "superadmin"`, `jti`, `iat`, `exp`, `type: "access"` | None |
| Rotation | Re-issued on `/api/auth/token/refresh[/child]` | Rotated on every refresh; old hash replaced in `sessions` |

---

## F. Authorization & Ownership Matrix

| Resource / action | Student | Parent | SuperAdmin |
|---|---|---|---|
| Own profile & sessions | ✅ | ✅ | ✅ |
| Another student's data (`child_id`) | ❌ `403` | ✅ **only if linked** (`_linked_child_ids`) | ✅ |
| Create / link / unlink child | ❌ | ✅ | ✅ (via admin tools) |
| Trigger/retake diagnostic test | ✅ (own) | ✅ (schedule/generate for linked child; results **read-only**) | ✅ |
| Hermes chat, notebooks, bookmarks | ✅ (own) | ❌ (summaries/overview only) | Read/audit |
| AI Premium endpoints (rank, similar Qs, briefings, weekly, score) | If own or parent's plan is Premium | If own plan is Premium (for linked child) | N/A (gated for student scope) |
| Payments (`create-order`, `verify`, `subscription`, `transactions`, `cancel`, `reconcile`) | **Own `child_id` only** | **Own `parent_id` only** | ❌ (`403` on user payment routes) |
| `/api/superadmin/*` | ❌ `403` | ❌ `403` | ✅ |

---

## G. Flutter Session & Route Guard Specification

1. **Session model:** Extend `Android_App/lib/core/session/session.dart` from `isStudent: bool` to `AppRole { parent, student, superAdmin }` (keeping backward compatibility).
2. **Storage keys:** `eklavya_session_parent`, `eklavya_session_student`, `eklavya_session_admin` in `flutter_secure_storage`.
3. **Dio interceptor:**
   - Skip token attachment on `/api/auth/login`, `/api/auth/register`, `/api/auth/token/refresh`, `/verify/`, `/health`, `/api/superadmin/login`, `/api/superadmin/public-stats`.
   - On `401`: single-flight refresh per role using `refreshDioProvider`; persist rotated tokens atomically; retry original request once (`is_auth_retry`).
   - On refresh failure: clear role session, emit `SessionExpired(role)`.
4. **GoRouter redirect (`app_router.dart`):**
   - `/parent/*` (except login/register/verify/forgot) → requires unexpired `parent` session.
   - `/child/*` (except `/auth/login-child`) → requires unexpired `student` session.
   - `/superadmin/*` (except `/superadmin/login`) → requires unexpired `superAdmin` session.
   - `/schedule/*` → requires any authenticated session.
5. **Logout:** Call role logout endpoint (best-effort) → clear secure storage for that role → reset Riverpod providers → `context.go(roleLoginPath)`.

---

## H. Security Checklist

- No secrets in Dart code, assets, or `--dart-define` (only public Razorpay key ID and HTTPS base URL).
- No tokens, passwords, OTPs, or Authorization headers in logs (`_createSanitizingLogInterceptor`).
- Never trust `X-User-Id` / `X-User-Role` outside local `TESTING_MODE=true`.
- Always handle backend `401`/`403` even when client-side route guards pass.
