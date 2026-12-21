# PHASE 03 — Backend: Platform Telemetry, Overview & Demo Seeding

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Deliver the executive dashboard data plane: real KPIs, subject/exam distributions, system health, and the 1-click demo-session trigger — with **no fabricated fallbacks** (invariant H-5).
**Prerequisites:** Phase 02 (auth + audit working — every route here is authenticated and audited).
**Estimated effort:** 1–2 days.

---

## Task 3.1 — Data-source inventory for telemetry

**Subtasks**

1. List every store the overview needs, and for each record: reader function + durability class:
   - Parents: Firestore `parents` collection.
   - Students/children: Firestore `children` collection.
   - Subscriptions: `parents.subscription_status` / transactions collection.
   - Active Concept Walls: Hermes micro-topic state (`UNTOUCHED→LEARNING→MASTERED`, locked topics).
   - Question bank: `Backend/data/pyq_and_colleges.json` (via `CPYQBAndCTGService`).
   - Flashcards: curated RFC store.
   - Assessments: custom tests + assignments stores.
   - System health: `/ready` probe internals (storage, AI provider, payment provider) + process uptime.
2. Where a store is process-global (see `ANALYSIS.MD` §5.2), mark it `VOLATILE` in a comment and open a follow-up ticket — do **not** silently substitute demo numbers when a read fails (H-5).

**Files:** read-only pass over `Backend/services/*`, `Backend/repositories/*`.

**Test:** N/A (inventory feeds Tasks 3.2–3.4).

---

## Task 3.2 — `GET /api/superadmin/overview`

**Subtasks**

1. Implement the endpoint (auth + audit `overview.read` — reads are audit-optional but cheap; log it).
2. Response contract (write it into Phase-01 `spec.md` first, then implement):
   ```json
   {
     "kpis": {"total_parents": 0, "total_students": 0, "premium_parents": 0,
              "active_concept_walls": 0, "questions_in_bank": 0, "flashcards": 0,
              "custom_tests_taken": 0, "assignments_active": 0},
     "distributions": {"students_by_exam": [{"exam": "jee_main", "count": 0}],
                       "students_by_subject_focus": [{"subject": "physics", "count": 0}]},
     "health": {"status": "ready|not_ready", "storage": {"ok": true, "backend": "cloud_firestore|memory_fallback"},
                "ai_provider": {"ok": true, "mode": "live|mock_or_unconfigured"},
                "payment_provider": {"ok": true}, "uptime_seconds": 0},
     "audit_tail": [{"audit_id": "", "action": "", "actor": "", "created_at": ""}],
     "generated_at": "<UTC ISO-8601>"
   }
   ```
3. KPI counts must come from real queries (`.count()` on Firestore or service readers). On read failure: return 502 `UPSTREAM_UNAVAILABLE` with the failing dependency named — **never** demo counts (fixes GAP-028).
4. `health` block reuses `_probe_dependencies()` from `main.py` (import, don't duplicate). Uptime from process start.
5. `audit_tail` = latest 20 audit records from Phase-02 `AuditService`.
6. Add server pagination invariants where lists are embedded (audit tail is bounded by definition).

**Files:** `Backend/routers/superadmin_router.py`, optionally `Backend/services/superadmin_telemetry_service.py`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_telemetry.py -k overview
```
**Expected output:** All pass —
- authenticated 200 with all keys present;
- each KPI equals the independently-counted value from the store;
- with storage stubbed to raise, response is 502 (not 200-with-demo-numbers);
- audit tail rows match `superadmin_audit` latest 20 in order.

---

## Task 3.3 — `GET /api/superadmin/public-stats`

**Subtasks**

1. **Unauthenticated** endpoint (feeds the landing page counters). Return a strict subset — never emails/phones/IDs:
   ```json
   {"parents": 0, "students": 0, "questions_solved": 0, "avg_score_improvement_pct": 0}
   ```
2. Cache for 60 s in-process to absorb landing-page traffic; stale-if-error off (fail to 502 per H-5).
3. Do not seed demo accounts from this endpoint; the existing `ensure_demo_accounts_seeded()` stays a boot-time dev-only behavior gated by environment (verify the gate — non-production only).

**Files:** `Backend/routers/superadmin_router.py`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_telemetry.py -k public_stats
```
**Expected output:** 200 without auth; body contains **only** the four public keys (test asserts key set exactly); two rapid calls within 60 s hit the cache (count store reads via mock).

---

## Task 3.4 — `POST /api/superadmin/demo-session` (1-click demo)

**Subtasks**

1. Authenticated. Body `{role: "student"|"parent"}`. Re-runs the deterministic demo seeding (`Backend/seed.py::bootstrap_development_data` + demo account seeder) restricted to **non-production only**; in production return 403 `NOT_AVAILABLE`.
2. Returns a ready-to-use session: `{role, access_token, parent_id?/student_id?, note: "demo"}` — token minted by the normal login service so the demo behaves identically to a real session.
3. Audit `demo_session.trigger` with target role. Rate-limit 10/hour.

**Files:** `Backend/routers/superadmin_router.py`.

**Test:**
```bash
cd Backend && pytest -q tests/test_superadmin_telemetry.py -k demo_session
```
**Expected output:** All pass —
- non-production: 200, returned token passes the `/ping`-style auth check for the requested role;
- production env override: 403;
- audit row written;
- 11th call in an hour → 429.

---

## Phase 03 test file to create

`Backend/tests/test_superadmin_telemetry.py` — classes `TestOverview`, `TestPublicStats`, `TestDemoSession`.

Flip invariant **H-5** to passing.

## Expected Output of Phase 03

1. Three live endpoints: `/overview`, `/public-stats`, `/demo-session`.
2. Telemetry tests green; no-demo-fallback proven by the stubbed-storage test.
3. Frontend dashboard page (Phase 09) has its full data contract ready.

## Definition of Done

- [ ] `/overview` returns only real counts and real health; failure → 502.
- [ ] `/public-stats` leaks no PII and is cache-bounded.
- [ ] Demo seeding is environment-gated and audited.
- [ ] Invariant H-5 passes.
