# PHASE 10 — E2E Verification, Security Hardening & Sign-off

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Prove the whole portal end-to-end: full automated matrix, real-browser E2E, security checklist, and a documented sign-off that closes every SuperAdmin-scoped item from `ANALYSIS.MD` §5.
**Prerequisites:** Phases 01–09 complete.
**Estimated effort:** 2–3 days.

---

## Task 10.1 — Master test matrix (automated)

**Subtasks**

1. Ensure these backend suites exist and are green (created in Phases 02–08):
   - `tests/test_superadmin_security.py`, `test_superadmin_telemetry.py`, `test_superadmin_users.py`, `test_superadmin_questions.py`, `test_superadmin_content.py`, `test_superadmin_monitoring.py`, `test_superadmin_config.py`, `test_superadmin_invariants.py`.
2. Run the full backend suite (not the default-ignore subset):
   ```bash
   cd Backend && pytest -q -o addopts="" tests/
   ```
3. Ensure frontend suites from Phase 09 are green, then the production build:
   ```bash
   cd Frontend_Website && npm test && npm run build
   ```

**Expected output:** Backend all-pass; frontend all-pass; build clean (chunk warnings acceptable, errors not).

---

## Task 10.2 — Authorization & negative-path matrix

**Subtasks**

Write `Backend/tests/test_superadmin_authz_matrix.py` — a parametrized test that, for **every** route in the SuperAdmin OpenAPI tag (discover them from `app.routes` at test time — new routes are automatically covered):
- no token → 401
- valid parent token → 403
- valid student token → 403
- tampered signature → 401
- expired token → 401
- revoked token (after logout) → 401
- valid superadmin token → not 401/403 (assert the success class recorded in the Phase-01 contract)

**Expected output:** All parametrized cases pass for every discovered route (≈ 40 routes × 7 cases). This is invariant H-1 at the whole-surface level.

---

## Task 10.3 — Browser E2E (production-like)

**Subtasks**

1. Add `scripts/e2e_superadmin_portal.mjs` (follow the pattern of `scripts/e2e_browser_check.mjs` — Chromium via CDP or Playwright):
   1. Start stack via `./run.sh`, wait for `/ready`.
   2. Visit `/superadmin/login` → wrong password shows generic error.
   3. Login with dev SuperAdmin credentials → dashboard loads with KPI numbers > 0 (seeded dev data), health panel shows storage backend label.
   4. Trigger `POST /demo-session` (student) via the dashboard button → confirm toast; verify the demo student token works on a student endpoint.
   5. `/superadmin/users` → search filter reduces rows; run `grant_premium` on a fixture parent; verify the parent's gating probe now returns premium; `revoke_premium` reverts.
   6. `/superadmin/questions` → create a question with LaTeX in the statement; verify it appears in the student CPYQB listing when published; unpublish hides it; delete removes it.
   7. `/superadmin/monitoring/tests` → rows render with freshness label; **assert no sample rows appear when the store is empty** (fresh environment check first).
   8. `/superadmin/ai-settings` → toggle maintenance mode on, verify a student request returns 503 `MAINTENANCE_MODE`, toggle off; change free-turn cap and verify enforcement on the next Hermes call.
   9. Logout → session no longer loads any `/superadmin/*` route (redirect to login).
2. Run headless + capture screenshots into `artifacts/qa/superadmin/`.

**Expected output:** Script exits 0; screenshots present for every step; no console errors.

---

## Task 10.4 — Persistence & durability drills

**Subtasks**

1. **Restart drill:** with Firestore (or the dev fallback) active — create flashcard, edit a college cutoff, change system config, import 10 CSV questions → restart backend → all changes present; student surfaces reflect them.
2. **Audit drill:** perform 5 mutations → query `superadmin_audit` (via the read surface) → 5 rows, correct order, before/after hashes verify against the canonical JSON of each touched record.
3. **Idempotency drill:** replay an `award_xp` call with the same `Idempotency-Key` (simulate double-click) → XP credited once.

**Expected output:** All drills pass; results appended to the phase sign-off notes.

---

## Task 10.5 — Security checklist (must all be ✅)

| # | Check | Method |
|---|---|---|
| 1 | No SuperAdmin route accessible without superadmin JWT | Task 10.2 matrix |
| 2 | Bcrypt cost ≥ 12; no plaintext password anywhere in repo/env samples/logs | grep + config test |
| 3 | Login rate limit enforced (429 + Retry-After) | API test |
| 4 | Revocation fail-closed (storage error → 401) | stub test |
| 5 | Audit log server-owned, append-only, durable | Task 10.4 drill |
| 6 | No fabricated counts/health on error (H-5) | stubbed-storage test |
| 7 | No seed-on-read (H-6) | Task 7.1 test |
| 8 | All list endpoints paginated (H-7) | contract tests |
| 9 | Config changes enforce without restart (H-8) | Task 10.3 step 8 |
| 10 | SOUL prompt full-text reveal is audited | audit assertion |
| 11 | PII minimization: no emails/phones/hashes in monitoring feeds | response-shape tests |
| 12 | File upload validated before persist (magic bytes) | Phase-05 tests |
| 13 | Security headers/no-store on API responses | middleware test |
| 14 | Production boot requires `SUPERADMIN_PASSWORD_HASH` | boot test |
| 15 | Error envelope hides internals (GAP-041 pattern) | response-shape tests |

**Expected output:** 15/15 ✅ recorded in the sign-off.

---

## Task 10.6 — Sign-off package

**Subtasks**

1. Write `TASK-1-SUPER-ADMIN/SIGNOFF.md` containing: test totals (backend/frontend/E2E), the 15-item security checklist, durability drill results, screenshots index, and the list of SuperAdmin-scoped GAP items closed (GAP-025, GAP-026, GAP-027, GAP-028, GAP-042, GAP-053, GAP-054 + H-1…H-8).
2. Update `Super_Admin/README.md` (the root folder README) to describe the final portal and point to this sign-off.

**Expected output:** Sign-off doc complete; README accurate.

---

## Expected Output of Phase 10

1. Full automated matrix green; browser E2E green with artifacts.
2. Security checklist 15/15.
3. `SIGNOFF.md` published.

## Definition of Done (whole Task 1)

- [ ] Every phase Definition-of-Done checkbox in Phases 01–09 is checked.
- [ ] Task 10.1–10.5 all green.
- [ ] `SIGNOFF.md` exists and is accurate.
- [ ] No SuperAdmin-scoped defect from `ANALYSIS.MD` §5 remains open.
