# PHASE 01 — Scope, Design & API Contract

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Lock the exact scope, route map, data contracts, and visual language of the SuperAdmin portal **before any code is written**. This phase produces the specification every later phase implements against.
**Prerequisites:** None (read-only analysis of the existing codebase).
**Estimated effort:** 0.5–1 day.

---

## Task 1.1 — Define the actor and feature matrix

**Subtasks**

1. Identify the single actor: platform operator (`role=superadmin`), authenticated via `POST /api/superadmin/login` (bcrypt-verified credentials → HS256 JWT with `role="superadmin"`, `exp`, `jti`).
2. Enumerate the portal's feature surface as a matrix (this is the authoritative list — every row must be implemented by the end of Phase 10):

| ID | Feature | Portal route | API endpoints (prefix `/api/superadmin`) | Phase |
|---|---|---|---|---|
| SA-01 | Login / logout | `/superadmin/login` | `POST /login`, `POST /logout` | 02, 09 |
| SA-02 | Executive dashboard | `/superadmin/dashboard` | `GET /overview`, `POST /demo-session` | 03, 09 |
| SA-03 | Public landing stats feed | (landing page) | `GET /public-stats` | 03 |
| SA-04 | User directory & admin actions | `/superadmin/users` | `GET /users`, `POST /users/action` | 04 |
| SA-05 | Subscriptions & billing | `/superadmin/subscriptions` | `GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}`, `GET /payments/report` | 04 |
| SA-06 | PYQ question bank CMS | `/superadmin/questions` | `GET|POST /questions`, `PUT|DELETE /questions/{id}`, `POST /questions/{id}/publish`, `POST /questions/import-csv`, `GET /pyq-coverage` | 05 |
| SA-07 | PYQ issue reports | `/superadmin/questions` (reports tab) | `GET /pyq-reports`, `POST /pyq-reports/{id}/resolve` | 05 |
| SA-08 | PYQ source documents | `/superadmin/questions` (docs tab) | `POST /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents` | 05 |
| SA-09 | Flashcard decks CMS | `/superadmin/content` | `GET|POST /flashcards`, `DELETE /flashcards/{id}` | 06 |
| SA-10 | College cutoff matrix | `/superadmin/content` (cutoffs tab) | `GET /colleges`, `PUT /colleges/{id}` | 06 |
| SA-11 | Assessments monitoring | `/superadmin/assessments` | `GET /assessments` | 07 |
| SA-12 | Live monitoring (tests/submissions/analytics/schedules) | `/superadmin/monitoring/*` | `GET /tests`, `GET /submissions`, `GET /analytics`, `GET /schedules`, `GET /workflow-stats` | 07 |
| SA-13 | AI guardrails & config | `/superadmin/ai-settings` | `GET|PUT /system-config` | 08 |
| SA-14 | Audit logs | `/superadmin/ai-settings` (audit tab) | included in `GET /system-config` (server-owned) | 02, 08 |

3. Write the matrix into a `spec.md` inside this phase's working notes; every later phase must reference it.

**Test:** Cross-check the matrix against the live OpenAPI schema.
```bash
cd Backend && ./venv/bin/python - <<'PY'
import json
schema = json.load(open("openapi.json"))
paths = [p for p in schema["paths"] if p.startswith("/api/superadmin")]
print(f"{len(paths)} superadmin paths")
for p in sorted(paths): print(" ", p)
PY
```
**Expected output:** The printed path set covers every API cell of the matrix above (SA-01…SA-14). If any matrix row has no endpoint, add the endpoint to the matrix and to the phase that owns it.

---

## Task 1.2 — Author the per-endpoint contracts

**Subtasks**

For **each** endpoint in the matrix, write a contract block containing:
1. Method + path + summary.
2. AuthN: `Bearer <superadmin JWT>`; every endpoint 401 without it, 403 with any other role.
3. Request schema (Pydantic model name + field table with types/constraints).
4. Success response schema + example JSON.
5. Error table (401 / 403 / 404 / 409 / 422 + envelope `{"error": {"code", "message", "details", "request_id"}}`).
6. Data source it reads/writes (Firestore collection or `Backend/data/*.json`) and whether the write is durable.

Authoritative examples to copy from (do not invent new shapes): repo-root `endpoints.md` §"SuperAdmin" tables and the response envelope in `Backend/core/errors.py`.

**Test:** Contract completeness lint — a script asserts every matrix API cell has a contract block with all 6 fields.
**Expected output:** Lint prints `0 missing contracts`.

---

## Task 1.3 — Bind the design system

**Subtasks**

1. The portal **must** use the current Light Lavender system (`Frontend_Website/src/styles/tokens.css`), NOT the stale palette in root `design.md` §7.1 (see `ANALYSIS.MD` §4.1). Record the binding:
   - Canvas: `.glass-page-bg` gradient `#faf8ff → #f8f5ff → #f1eaff` + `.bg-abstract-grid` dot lattice.
   - Surfaces: `.glass` / `.glass-strong` / `.glass-panel` (pearl-white translucent), `.soft-3d-card`, `.glass-well`.
   - Brand: `--color-primary #a78bfa`, `--color-primary-mid #8b5cf6`, `--color-primary-strong #6d45c6`, `--color-primary-deep #5732a8`, accent orchid `#d946ef`.
   - Status: success `#059669`, warning `#b45309`, error `#e11d48`.
   - Text: primary `#30204f`, secondary `#6b5b85`, muted `#807394`.
2. Reuse the shared primitives in `src/components/glass/` (GlassCard, GlassButton, GlassTextField, GlassChip, GlassDialog, GlassBottomSheet, StatusPill, DataTable, FilterBar, SkeletonLoader, EmptyState, ErrorState, ConfirmDialog) — the portal must not fork its own component set except for domain widgets defined in Phase 09.
3. Define the layout: left sidebar (`SuperadminPanel.tsx`) with grouped nav — **Overview**, **Governance** (Users, Subscriptions), **Content** (Questions, Content), **Operations** (Assessments, Monitoring), **System** (AI Settings) — plus a top bar with environment badge, admin identity, and logout.

**Test:** Render check — add a temporary route `/superadmin/design-check` that mounts one instance of every bound primitive; confirm in `npm run build` that Tailwind resolves every token (no `class does not exist` warnings).
**Expected output:** Build passes; the page shows lavender canvas, pearl glass cards, gradient CTA buttons.

---

## Task 1.4 — Security & hardening requirements (apply to every phase)

**Subtasks** — encode these as phase invariants:

1. **H-1:** Every `/api/superadmin/*` route except `/login` and `/public-stats` requires the verified superadmin principal (shared dependency from Phase 02). Unit test: every route 401 unauthenticated.
2. **H-2:** Credentials: bcrypt (`passlib`) with cost ≥ 12. Dev defaults only outside production; production requires `SUPERADMIN_PASSWORD_HASH`, fail-fast at boot otherwise.
3. **H-3:** Sessions: single active session family, revocation list checked on every request, logout revokes. (GAP-005 pattern.)
4. **H-4:** Audit: every mutating SuperAdmin call appends a server-owned audit record (actor, action, target, before/after hash, UTC timestamp, request_id). Durable — not browser storage (fixes GAP-053).
5. **H-5:** No fabricated data paths: never substitute demo counts/health on error; return the real error envelope (fixes GAP-028).
6. **H-6:** Read endpoints must not create sample records (fixes GAP-054).
7. **H-7:** List endpoints bounded: pagination (`limit`/`offset`, default limit 50, max 200) on `/users`, `/questions`, `/tests`, `/submissions`, `/analytics`, `/schedules` (fixes GAP-042).
8. **H-8:** Config authority: `/system-config` writes must actually drive Hermes caps, the rate limiter, and maintenance mode at runtime (fixes GAP-026).

**Test:** Add `Backend/tests/test_superadmin_invariants.py` with one parametrized test per invariant H-1…H-8 (many will assert `NotImplementedError`/absence now and be filled in by later phases — mark them `xfail(strict=True)` until their phase lands).
**Expected output:** `pytest tests/test_superadmin_invariants.py` reports 8 xfail (strict) tests that flip to pass as phases land.

---

## Expected Output of Phase 01

1. `spec.md` with the feature matrix (Task 1.1) and 6-field contracts for every endpoint (Task 1.2).
2. Design binding note (Task 1.3) naming tokens, primitives, and layout.
3. `tests/test_superadmin_invariants.py` scaffold with 8 strict-xfail tests.
4. OpenAPI cross-check output showing full matrix coverage.

## Definition of Done

- [ ] Every SA-01…SA-14 row has a route, API endpoint(s), owning phase, and a 6-field contract.
- [ ] Design binding references `tokens.css` values verbatim (no stale hex codes from `design.md`).
- [ ] Invariant test scaffold runs (8 xfail).
- [ ] No code beyond the test scaffold and the throwaway `/superadmin/design-check` route was written.
