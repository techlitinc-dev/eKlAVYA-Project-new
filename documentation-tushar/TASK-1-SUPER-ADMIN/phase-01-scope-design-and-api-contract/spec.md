# Phase 01 — SuperAdmin Portal Specification (spec.md)

**Status:** Authoritative for Task 1 (all later phases MUST reference this document).
**Produced by:** Task 1.1 execution, 2026-12-17.
**Evidence basis:** `Backend/routers/superadmin_router.py` (source trace), `Backend/services/token_service.py`, `Backend/middleware/auth_middleware.py`, `Backend/openapi.json` (static).

---

## 1. Actor definition (verified against source)

**Single actor: platform operator, role `superadmin`.**

| Property | Specified value | Verified implementation |
|---|---|---|
| Login endpoint | `POST /api/superadmin/login` | ✅ `superadmin_router.py:610` |
| Credential check | bcrypt | ✅ `verify_superadmin_credentials()` — `bcrypt.checkpw`, cost-12 hashes (`$2b$12$…`). Production requires env `SUPERADMIN_PASSWORD_HASH` (dev-default hash explicitly rejected in production); non-production allows env `SUPERADMIN_PASSWORD` or the dev default hash. Allowed emails: `SUPERADMIN_EMAIL` (default `admin@eklavya.ai`) + comma-separated `SUPERADMIN_ALLOWED_EMAILS`. |
| Token | HS256 JWT | ✅ `token_service.generate_superadmin_access_token()` — claims: `admin_id="superadmin_root"`, `parent_id` (alias), `email`, `name`, `role="superadmin"`, `jti=uuid4().hex`, `exp = now + 86400 s` (**24 h — note: PHASE_01 doc said 8 h; actual is 24 h, the doc is corrected hereby**), signed with the shared JWT secret. |
| Session | durable, revocable | ✅ Login registers a Firestore `sessions` document keyed by `sha256(token)[:32]` with role/user_id. `POST /logout` (`superadmin_router.py:653`) sets `revoked=true`. |
| AuthZ dependency | shared principal | ✅ `middleware/auth_middleware.get_current_superadmin` — enforces Bearer presence (401), signature + expiry (401), **revocation check** (401), explicit `role=="superadmin"` (403 for parent/student tokens). |
| Rate limit on login | required | ⚠️ **Not implemented** — recorded as Phase-02 subtask (HARDEN-01). |
| Public exceptions | `/login`, `/public-stats` | ✅ Verified unauthenticated by design. `/public-stats` is side-effect free (GAP-054 fix confirmed in code comment). |

**Actor section sign-off:** identity model matches the Phase-01 contract except token TTL (24 h actual vs 8 h drafted — spec adopts 24 h) and the login rate limit (absent — Phase 02).

---

## 2. Feature matrix (authoritative)

Every row must be implemented by the end of Phase 10. API prefix: `/api/superadmin`.

| ID | Feature | Portal route | API endpoints | Phase |
|---|---|---|---|---|
| SA-01 | Login / logout | `/superadmin/login` | `POST /login`, `POST /logout` | 02, 09 |
| SA-02 | Executive dashboard | `/superadmin/dashboard` | `GET /overview`, `POST /demo-session` ⚠️ see D-01 | 03, 09 |
| SA-03 | Public landing stats feed | (landing page) | `GET /public-stats` | 03 |
| SA-04 | User directory & admin actions | `/superadmin/users` | `GET /users`, `POST /users/action` | 04 |
| SA-05 | Subscriptions & billing | `/superadmin/subscriptions` | `GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}`, `GET /payments/report` | 04 |
| SA-06 | PYQ question bank CMS | `/superadmin/questions` | `GET\|POST /questions`, `PUT\|DELETE /questions/{id}`, `POST /questions/{id}/publish`, `POST /questions/import-csv`, `GET /pyq-coverage` | 05 |
| SA-07 | PYQ issue reports | `/superadmin/questions` (reports tab) | `GET /pyq-reports`, `POST /pyq-reports/{id}/resolve` | 05 |
| SA-08 | PYQ source documents | `/superadmin/questions` (docs tab) | `POST /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents` | 05 |
| SA-09 | Flashcard decks CMS | `/superadmin/content` | `GET\|POST /flashcards`, `DELETE /flashcards/{id}` (durable store: `Backend/data/flashcards.json` via `rfc_notebook_assignment_service.py` — resolves GAP-027) | 06 |
| SA-10 | College cutoff matrix | `/superadmin/content` (cutoffs tab) | `GET /colleges`, `PUT /colleges/{id}` | 06 |
| SA-11 | Assessments monitoring | `/superadmin/assessments` | `GET /assessments` | 07 |
| SA-12 | Live monitoring (tests/submissions/analytics/schedules) | `/superadmin/monitoring/*` | `GET /tests`, `GET /submissions`, `GET /analytics`, `GET /schedules`, `GET /workflow-stats` | 07 |
| SA-13 | AI guardrails & config | `/superadmin/ai-settings` | `GET\|PUT /system-config` | 08 |
| SA-14 | Audit logs | `/superadmin/ai-settings` (audit tab) | included in `GET /system-config` (must become server-owned durable — GAP-053) | 02, 08 |

---

## 3. Cross-check execution (Task 1.1 test)

**Step 1 — static OpenAPI per the phase instructions:**

```
13 superadmin paths (Backend/openapi.json)
  /assessments /colleges /colleges/{college_id} /demo-session /flashcards
  /flashcards/{card_id} /login /overview /questions /questions/{question_id}
  /system-config /users /users/action
```

**Step 2 — live source trace** (authoritative; `openapi.json` is a generated artifact last refreshed 2026-11-05 and predates 23 added endpoints):

```
36 live routes in superadmin_router.py   →  full list verified, all summaries match the matrix cells
```

**Step 3 — matrix coverage against live routes:**

| Matrix row | Live route(s) | Covered |
|---|---|---|
| SA-01 | `/login`, `/logout` | ✅ |
| SA-02 | `/overview`, `/demo-session` | ✅ route exists — ⚠️ auth defect D-01 |
| SA-03 | `/public-stats` | ✅ (public by design, side-effect free) |
| SA-04 | `/users`, `/users/action` | ✅ (`/users` already paginated `limit 1–200, default 50` — H-7 partially pre-satisfied) |
| SA-05 | `/subscriptions`, `/plans/manage`, `/plans/{plan_id}`, `/payments/report` | ✅ |
| SA-06 | `/questions` (GET/POST), `/questions/{id}` (PUT/DELETE), `/questions/{id}/publish`, `/questions/import-csv`, `/pyq-coverage` | ✅ |
| SA-07 | `/pyq-reports`, `/pyq-reports/{id}/resolve` | ✅ |
| SA-08 | `/pyq-documents` (GET/POST), `/pyq-documents/upload` | ✅ |
| SA-09 | `/flashcards` (GET/POST), `/flashcards/{id}` (DELETE) | ✅ |
| SA-10 | `/colleges`, `/colleges/{id}` (PUT) | ✅ |
| SA-11 | `/assessments` | ✅ |
| SA-12 | `/tests`, `/submissions`, `/analytics`, `/schedules`, `/workflow-stats` | ✅ |
| SA-13 | `/system-config` (GET/PUT) | ✅ |
| SA-14 | audit tail inside `/system-config` (currently `_SUPERADMIN_STATE["audit_logs"]` — in-memory; must be replaced per Phase 02/08) | ✅ endpoint surface exists, durability defect tracked (GAP-053) |

**Result: every SA-01…SA-14 API cell is covered by a live route. No matrix row lacked an endpoint; nothing was added.**

---

## 4. Drift & defect register (appended per the phase sign-off rule)

| # | Kind | Finding | Disposition |
|---|---|---|---|
| D-01 | **Backend defect (security)** | `POST /api/superadmin/demo-session` (`superadmin_router.py:689`) has **no auth dependency** — no `Depends(get_current_superadmin)`, no in-body check. In any non-production environment with seeding enabled, an **unauthenticated** caller can mint live parent/student JWTs. Contradicts SA-02's AuthN contract ("Bearer required"). | **Phase 02** must add the dependency + a regression test (unauthenticated → 401; parent/student token → 403). Until fixed, SA-02 remains spec-covered but non-compliant. |
| D-02 | Doc artifact | `Backend/openapi.json` is stale (13 of 36 superadmin paths; generated 2026-11-05, pre-dates subscriptions/plans/payments/pyq-reports/documents/monitoring/workflow-stats/public-stats/logout). | Not a backend defect. Regenerate from a running server (`GET /api/openapi.json`) at Phase-10 sign-off; do not edit by hand. The **live router source is the schema of record** until then. |
| D-03 | Spec correction | Token TTL is **24 h** (`ACCESS_TOKEN_EXPIRY = 86400`), not the 8 h drafted in PHASE_01. | PHASE_01's Task 2.3 response example (`expires_in: 28800`) is corrected to 86400 wherever Phase-02 tests assert it. |
| D-04 | Gap note | Login has **no rate limiting** (only the global 200 req/min middleware applies). | Phase-02 subtask HARDEN-01: 5 attempts / 5 min per IP+email → 429 + `Retry-After`. |

---

## 5. Sign-off for Task 1.1

- [x] Actor identified and verified against source (§1).
- [x] Feature matrix SA-01…SA-14 enumerated (§2) — this is the authoritative list for Phases 02–10.
- [x] Matrix written into `spec.md` (this file) inside the phase's working-notes folder.
- [x] OpenAPI cross-check executed (§3): static file + live source trace; **0 uncovered matrix rows**.
- [x] Drift recorded: D-02 (stale generated file — regenerate at Phase 10).
- [x] Genuine defects appended: **D-01 (demo-session unauthenticated — P0, owned by Phase 02)**, D-03 (TTL correction), D-04 (login rate limit).
- [x] Verified side facts: `/public-stats` public + side-effect free (GAP-054 already fixed in code); `/users` already paginated (H-7 partially pre-satisfied); logout revokes via Firestore `sessions`.

---

## 6. Sign-off for Task 1.2

- [x] Per-endpoint 6-field contracts (`C-01`…`C-36`) authored in [`contracts.md`](./contracts.md) covering all 36 live routes and every SA-01…SA-14 matrix cell.
- [x] Each contract includes: (1) method + path + summary, (2) AuthN rules, (3) Pydantic/parameter schema table, (4) valid JSON response example, (5) error table (401/403/404/409/422 + `Backend/core/errors.py` envelope), and (6) data source & durability.
- [x] Contract completeness lint executed: `36` live routes, `36` contract blocks, `37` matrix cells checked, `0` field/JSON/error issues, `0 missing contracts`.
- [x] Drift `D-06`…`D-21` recorded in `contracts.md` (including `D-21`: repo-root `endpoints.md` has no `§"SuperAdmin"` section; live router is source of record).

---

## 7. Sign-off for Task 1.3

- [x] Design binding recorded in [`design-binding.md`](./design-binding.md) referencing `Frontend_Website/src/styles/tokens.css` values verbatim (`.glass-page-bg`, `.bg-abstract-grid`, `.glass`/`.glass-strong`/`.glass-panel`, `.soft-3d-card`, `.glass-well`, brand, status, and text tokens).
- [x] Bound all 13 shared primitives in `Frontend_Website/src/components/glass/` (`GlassCard`, `GlassButton`, `GlassTextField`, `GlassChip`, `GlassDialog`, `GlassBottomSheet`, `StatusPill`, `DataTable`, `FilterBar`, `SkeletonLoader`, `EmptyState`, `ErrorState`, `ConfirmDialog`).
- [x] Target shell layout defined (`SuperadminPanel.tsx` 5-group left sidebar + top bar with environment badge, admin identity, and logout; layout refactor drift `D-22` assigned to Phase 09).
- [x] Temporary render-check route `/superadmin/design-check` mounted (`SuperAdminDesignCheck.tsx`, wired in `App.tsx`) and verified with `npm run build` (`tsc -b && vite build`) + `node --test test/superadmin.test.mjs test/phase8-uiux.test.mjs` (18/18 pass).

---

## 8. Sign-off for Task 1.4 (Phase 01 Complete)

- [x] Invariant scaffold added at [`Backend/tests/test_superadmin_invariants.py`](../../../../Backend/tests/test_superadmin_invariants.py) encoding H-1…H-8 with `@pytest.mark.xfail(strict=True)`:
  - `H-1` (Phase 02): all `/api/superadmin/*` routes except `/login` & `/public-stats` return `401` unauthenticated (`D-01` currently fails on `/demo-session`).
  - `H-2` (Phase 02): `SUPERADMIN_PASSWORD_HASH` requires bcrypt cost ≥ 12 in production.
  - `H-3` (Phase 02): single active SuperAdmin session family (second login revokes first token).
  - `H-4` (Phase 02): durable `audit_events` record contains `actor`, `action`, `target`, `before_hash`, `after_hash`, `timestamp`, `request_id`.
  - `H-5` (Phase 03): `/overview` returns `502` + `errors.py` envelope on storage failure (no `200` fallback).
  - `H-6` (Phase 07): read endpoints side-effect free and backed by `services.superadmin_monitoring_service`.
  - `H-7` (Phase 04): all list endpoints bounded (`limit` default 50, max 200 → `422`).
  - `H-8` (Phase 08): `/system-config` `maintenance_mode=True` enforces `503` at runtime.
- [x] Executed `cd Backend && ./venv_linux/bin/python3 -m pytest tests/test_superadmin_invariants.py -v`: `8 xfailed` in `13.41s`.

**Phase 01 Definition of Done satisfied. Phase 02 may start, with D-01, D-04, and H-1…H-4 in scope.**
