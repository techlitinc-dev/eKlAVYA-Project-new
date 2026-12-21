# PHASE 08 — Backend: AI Guardrails, System Config & Enforcement

**Workstream:** Task 1 — Super Admin Portal
**Goal:** A single `/system-config` surface that actually governs runtime behavior: Hermes turn caps, mastery thresholds, rate limits, maintenance mode, SOUL prompt inspection, and the audit-log viewer — closing GAP-026.
**Prerequisites:** Phases 02–03 (audit service), Phase 07 (mock/fallback visibility).
**Estimated effort:** 2 days.

---

## Task 8.1 — Config authority model (fix GAP-026)

**Subtasks**

1. Create `Backend/services/system_config_service.py` holding the **single runtime config object** with:
   - `hermes_free_daily_turns` (default 5), `hermes_premium_daily_turns` (default 50)
   - `mastery_threshold_pct` (default 80)
   - `rate_limit_per_minute` (default 200)
   - `maintenance_mode: bool` (default false)
   - `concept_wall_max_locked` (default 3)
   - `updated_at`, `updated_by`
2. Persistence: Firestore doc `system/config` (durable), hydrated at boot, mirrored in-process. `PUT` writes Firestore **then** updates the in-memory mirror (never the reverse).
3. Enforcement wiring (the part that fixes GAP-026):
   - `hermes_agent_service` reads daily caps from the service (replace module constants with a getter; keep constants as defaults).
   - `middleware/rate_limiter.py` reads `rate_limit_per_minute` per request (bounded refresh ≤1 s).
   - **Maintenance mode middleware**: when on, every non-SuperAdmin `/api/*` request → 503 `MAINTENANCE_MODE` with `Retry-After: 120`; SuperAdmin + `/health` + `/ready` stay reachable.
   - `micro_topic_service` mastery threshold reads the config value.
4. Every consumer must tolerate config-read failure by failing closed to the last known good value (never to "unlimited").

**Files:** `Backend/services/system_config_service.py` (new), `Backend/routers/superadmin_router.py`, `Backend/services/hermes_agent_service.py`, `Backend/middleware/rate_limiter.py`, `Backend/services/micro_topic_service.py`, `Backend/main.py` (maintenance middleware registration).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_config.py -k authority
```
**Expected output:** All pass —
- PUT flips caps; a student at the old cap boundary is allowed/blocked per the **new** value on the very next request;
- rate-limiter honors a lowered limit without restart;
- maintenance mode on → student GET returns 503 with the maintenance code; SuperAdmin `/ping` still 200; off → normal;
- config survives restart-simulation (Firestore doc re-hydrated).

---

## Task 8.2 — `GET /api/superadmin/system-config` (read surface)

**Subtasks**

1. Returns: `{config: {...Task 8.1 fields...}, soul_prompt: {length_chars, hash_sha256, updated_at}, audit_logs: {items: [latest 100], total}, runtime: {hermes_turns_consumed_today, rate_limiter_current_limit, maintenance_mode}}`.
2. `soul_prompt` exposes **metadata only** (length + hash + timestamp) by default; full text only with query `?reveal=full` (still authenticated; always audited with `soul_prompt.reveal`).
3. `audit_logs` embed the latest 100 (paginated via `?audit_offset=`); sorting newest first.
4. `runtime` block proves enforcement is live — it reads the same objects the request path uses.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_config.py -k read_surface
```
**Expected output:** All pass —
- GET returns all four blocks;
- hash matches sha256 of the actual SOUL prompt in `hermes_agent_service`;
- `?reveal=full` returns full text + audit row; without it, no prompt text in the response;
- runtime numbers match reality (assert against the injected config service).

---

## Task 8.3 — `PUT /api/superadmin/system-config`

**Subtasks**

1. Body: partial update of the Task 8.1 fields; validate ranges:
   - turns: 1–500 (free), 1–5000 (premium), free ≤ premium
   - `mastery_threshold_pct`: 50–100
   - `rate_limit_per_minute`: 30–5000
   - `concept_wall_max_locked`: 0–20
2. Persist + enforce + audit `config.update` with before/after hashes. Response = the `GET` read surface (so the UI re-renders from the response).
3. Optimistic concurrency: accept `expected_updated_at`; mismatch → 409 `CONFIG_MODIFIED` (prevents two admins clobbering each other).

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_config.py -k write_surface
```
**Expected output:** All pass —
- each field validates at its bounds; out-of-range → 422 with field errors;
- stale `expected_updated_at` → 409;
- after PUT, `runtime` in the response reflects the new values immediately;
- audit row has correct before/after hashes.

---

## Task 8.4 — Maintenance-mode UX contract

**Subtasks**

1. Define the client contract: 503 responses carry `{"error": {"code": "MAINTENANCE_MODE", "message", "details": {"retry_after_seconds": 120}}}`.
2. Web/Flutter clients are out of scope here, but add a backend test asserting the shape so client phases can rely on it.

**Test:** shape assertion inside `TestWriteSurface`.
**Expected output:** Green.

---

## Phase 08 test file to create

`Backend/tests/test_superadmin_config.py` — classes `TestAuthority`, `TestReadSurface`, `TestWriteSurface`.

Flip invariant **H-8** to passing.

## Expected Output of Phase 08

1. One config surface, durably stored, actively enforced on the next request after any change.
2. SOUL prompt inspectable (hash always, full text audited).
3. Audit-log viewer endpoint with pagination.

## Definition of Done

- [ ] No module-level constant governs caps/rate limits/maintenance anymore (grep to prove).
- [ ] Config changes take effect without restart and survive it.
- [ ] Maintenance mode blocks users but never the admin.
- [ ] Invariant H-8 passes.
