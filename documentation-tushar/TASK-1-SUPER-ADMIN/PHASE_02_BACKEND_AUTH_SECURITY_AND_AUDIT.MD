# PHASE 02 — Backend: Authentication, Security & Audit Infrastructure

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Build the SuperAdmin security spine: credential store, bcrypt login, signed role JWT, session revocation, rate limiting, and a **durable, server-owned audit log** that every later phase writes to.
**Prerequisites:** Phase 01 complete (contracts + invariants H-1…H-8 written).
**Estimated effort:** 1–2 days.

---

## Task 2.1 — Configuration & credential bootstrap

**Subtasks**

1. In `Backend/core/config.py` (or the settings module used at boot) add:
   - `superadmin_email: str` ← env `SUPERADMIN_EMAIL` (default `admin@eklavya.ai`).
   - `superadmin_password_hash: str | None` ← env `SUPERADMIN_PASSWORD_HASH`.
   - `superadmin_dev_password: str | None` ← env `SUPERADMIN_PASSWORD` (dev/staging only).
2. Boot validation: if `environment == "production"` and no `SUPERADMIN_PASSWORD_HASH` → raise at startup (fail fast). If non-production and no hash, derive the hash from `superadmin_dev_password` once, log a single WARNING (never the password), and store it in the runtime settings object — never persist plaintext.
3. Add `.env.example` entries for all three variables with comments.

**Files:** `Backend/core/config.py`, `Backend/.env.example`.

**Test:**
```bash
cd Backend && ENVIRONMENT=production SUPERADMIN_PASSWORD_HASH= pytest -q tests/test_superadmin_security.py -k boot_validation
```
**Expected output:** Boot raises `RuntimeError` mentioning `SUPERADMIN_PASSWORD_HASH`. With a valid bcrypt hash set, boot succeeds.

---

## Task 2.2 — The `superadmin` API router skeleton + auth dependency

**Subtasks**

1. Create `Backend/routers/superadmin_router.py`:
   ```python
   router = APIRouter(prefix="/api/superadmin", tags=["SuperAdmin"])
   ```
2. Implement `get_current_superadmin` dependency (in `Backend/middleware/` or the router module) that:
   - Extracts `Authorization: Bearer <jwt>`; missing/malformed → 401 `UNAUTHENTICATED`.
   - Verifies HS256 signature, `exp`, and **token type == `access`**; any failure → 401.
   - Requires `role == "superadmin"`; other roles → 403 `FORBIDDEN`.
   - Checks revocation: session id (`jti`) must not be in the revoked set; storage error → 401 (fail closed; GAP-005 pattern).
3. Register the router in `Backend/main.py` with `app.include_router(superadmin_router)` and add the import.
4. Add an authenticated ping route `GET /api/superadmin/ping` returning `{"ok": true, "role": "superadmin"}` for smoke tests.

**Files:** `Backend/routers/superadmin_router.py`, `Backend/main.py`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_security.py -k ping
```
**Expected output:** All pass —
- no header → 401; `Bearer garbage` → 401;
- parent-signed token → 403;
- student-signed token → 403;
- valid superadmin token → 200 `{"ok": true}`.

---

## Task 2.3 — Login / logout

**Subtasks**

1. `POST /api/superadmin/login` — body `{email, password}`:
   - Constant-time-ish compare on email; bcrypt-verify password.
   - Fail: 401 `INVALID_CREDENTIALS` (generic message — never reveal which field failed).
   - Success: mint JWT `{sub: "superadmin", role: "superadmin", jti: <uuid>, exp: now+8h}`; record session (jti, issued_at, expires_at) in the durable session store; return `{"access_token", "token_type": "bearer", "expires_in": 28800}`.
   - Rate-limit: max 5 attempts / 5 min / IP+email → 429 with `Retry-After`.
   - Write an audit record `login` (actor email, success boolean, ip, request_id).
2. `POST /api/superadmin/logout` (authenticated) — add `jti` to the revoked set, delete the session record, audit `logout`. Subsequent calls with the same token → 401.
3. Password verify must never accept plaintext fallback (GAP-007 pattern: fail closed).

**Files:** `Backend/routers/superadmin_router.py`, session store module (see Task 2.4).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_security.py -k login_logout
```
**Expected output:** All pass —
- wrong password → 401 generic message;
- 6th rapid attempt → 429;
- correct login → 200 with token; `role` claim == `superadmin`;
- logout → 200; reusing token on `/ping` → 401;
- audit shows `login` + `logout` rows.

---

## Task 2.4 — Durable session & audit stores

**Subtasks**

1. Sessions: store in Firestore collection `superadmin_sessions` (document id = `jti`; fields `issued_at`, `expires_at`, `revoked: bool`). Use the existing firestore client wrapper (`Backend/utils/firebase_config.py`) so the in-memory fallback keeps dev working. Add TTL cleanup of expired sessions on read.
2. Audit log (**fixes GAP-053**): new Firestore collection `superadmin_audit` — append-only from the server. Record: `audit_id` (uuid), `actor` (`superadmin:<email>`), `action` (e.g. `login`, `question.create`), `target_type`, `target_id`, `before_hash`, `after_hash` (sha256 of canonical JSON, `null` when N/A), `metadata` (ip, user_agent, request_id), `created_at` (UTC ISO-8601).
3. Provide `AuditService.log(...)` used by every mutating endpoint in all later phases; reads go through `GET /system-config` (Phase 08). Capped reads only (latest 500 default, paginated) — the collection itself is never trimmed.
4. Keep a tiny in-memory ring buffer only as a redundancy copy — the Firestore collection is authoritative.

**Files:** `Backend/services/audit_service.py` (new), `Backend/utils/firebase_config.py` (client reuse).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_security.py -k audit
```
**Expected output:** All pass —
- audit write → readable in collection within the same request;
- restart-simulation test (drop in-memory cache, re-hydrate from Firestore) preserves audit rows;
- browser-local storage plays no role in audit (assert no endpoint accepts client-supplied audit entries).

---

## Task 2.5 — Hardening pass (headers, errors, env)

**Subtasks**

1. Reuse global middleware only; add no SuperAdmin-specific CORS exceptions.
2. Ensure the global error envelope (`core/errors.py`) is returned for all SuperAdmin errors — no stack traces or provider internals in responses (GAP-041 pattern).
3. Add tests that `verify_password` raises on bcrypt failure instead of falling back (mirrors `Backend/utils/password_utils.py` Phase-0 contract).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_security.py
```
**Expected output:** Full file green (this is the phase gate — every test in the file must pass).

---

## Phase 02 test file to create

`Backend/tests/test_superadmin_security.py` with classes:
- `TestBootValidation` (Task 2.1)
- `TestPingAuth` (Task 2.2)
- `TestLoginLogout` (Task 2.3)
- `TestAuditService` (Task 2.4)
- `TestHardening` (Task 2.5)

Also flip invariant **H-1, H-2, H-3, H-4** in `tests/test_superadmin_invariants.py` from xfail to implemented.

## Expected Output of Phase 02

1. `POST /api/superadmin/login|logout` and `GET /api/superadmin/ping` fully working against durable stores.
2. `AuditService` with Firestore-backed append-only log.
3. `pytest tests/test_superadmin_security.py` green; invariants H-1…H-4 passing.

## Definition of Done

- [ ] Unauthenticated/wrong-role access → 401/403 on every SuperAdmin route (ping proves the pattern).
- [ ] Logout revokes; revoked tokens fail closed.
- [ ] Audit records survive an in-memory reset (durable).
- [ ] No plaintext password anywhere (source, env samples, logs).
- [ ] Production boot without `SUPERADMIN_PASSWORD_HASH` fails fast.
