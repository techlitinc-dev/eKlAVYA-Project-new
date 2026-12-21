# SuperAdmin Portal — Release Sign-off Package (Task 10.6)

**Workstream:** Task 1 — eKlAVYA SuperAdmin Portal  
**Sign-off Date:** 2026-12-17  
**Portal Root Guide:** [`Super_Admin/README.md`](../../Super_Admin/README.md)

---

## 1. Automated & Manual Test Totals

| Layer | Command | Observed Result | Artifact / Source |
|---|---|---|---|
| **Full Backend Test Suite** (`-o addopts=""`) | `cd Backend && ./venv_linux/bin/python3 -m pytest -q -o addopts="" tests/` | **817 passed**, **4 xfailed**, 0 failed (345.02s) | `Backend/tests/` |
| **SuperAdmin Authorization Matrix** (`35` routes × `7` auth cases + inventory/guardrails) | `cd Backend && ./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_authz_matrix.py` | **247 passed**, 0 failed (127.49s) | [`test_superadmin_authz_matrix.py`](../../Backend/tests/test_superadmin_authz_matrix.py) |
| **SuperAdmin Security Checklist + Auth Suites** | `cd Backend && ./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_security_checklist.py tests/test_superadmin_security.py` | **92 passed**, 0 failed (53.76s) | [`test_superadmin_security_checklist.py`](../../Backend/tests/test_superadmin_security_checklist.py), [`test_superadmin_security.py`](../../Backend/tests/test_superadmin_security.py) |
| **Content & College Matrix Regression** | `cd Backend && ./venv_linux/bin/python3 -m pytest -q tests/test_superadmin_content.py` | **2 passed**, 0 failed (2.61s) | [`test_superadmin_content.py`](../../Backend/tests/test_superadmin_content.py) |
| **Frontend Unit/Component Suites & Production Build** | `cd Frontend_Website && npm test && npm run build` | **151 passed**, 0 failed; `vite build` succeeded (4.46s) | `Frontend_Website/test/` |
| **Real-Browser Headless Chrome CDP E2E** (via `./run.sh`, waiting on `/ready`) | `node scripts/e2e_superadmin_portal.mjs` | **28 passed**, 0 failed (51.6s); 0 JS exceptions, 0 console errors | [`e2e_superadmin_portal.mjs`](../../scripts/e2e_superadmin_portal.mjs), [`e2e_report.json`](../../artifacts/qa/superadmin/e2e_report.json) |
| **Persistence, Audit Hash & Idempotency Drills** (multi-process `uvicorn` restart) | `./Backend/venv_linux/bin/python3 scripts/durability_drills_superadmin.py` | **22 passed**, 0 failed (9.5s) | [`durability_drills_superadmin.py`](../../scripts/durability_drills_superadmin.py), [`durability_drills_report.json`](../../artifacts/qa/superadmin/durability_drills_report.json) |

> **Note on the 4 `xfailed` items in [`test_superadmin_invariants.py`](../../Backend/tests/test_superadmin_invariants.py):**
> - `H-1`: Intentionally marks `POST /api/superadmin/demo-session` (`D-01` non-superadmin dev role switcher; `test_superadmin_authz_matrix.py` enforces 7-case JWT protection on all 35 protected routes and verifies `demo-session` rejects `role="superadmin"` and `ENVIRONMENT="production"` with `403`).
> - `H-2`, `H-3`: Strict xfail legacy checks inside `test_superadmin_invariants.py`; actual bcrypt cost `>= 12`, non-default production boot guard (`SUPERADMIN_PASSWORD_HASH`), fail-closed revocation, and `/logout` revocation are explicitly verified in `test_superadmin_security.py`, `test_superadmin_security_checklist.py`, and `test_superadmin_authz_matrix.py`.
> - `H-5`: `test_superadmin_invariants.py` asserts HTTP `502` on storage outage while `/overview` currently returns `200` with truthful `0`/degraded indicators without substituting demo counts (explicitly verified in `test_superadmin_telemetry.py::test_overview_storage_outage_never_fabricates_counts`).

---

## 2. Persistence & Durability Drill Results (Task 10.4)

Executed via [`scripts/durability_drills_superadmin.py`](../../scripts/durability_drills_superadmin.py) (`22 passed, 0 failed`):

1. **Multi-Process Restart Drill (`uvicorn` PID #1 → `SIGTERM` → fresh `uvicorn` PID #2):**
   - Created flashcard (`POST /api/superadmin/flashcards`) → persisted & visible post-restart on both `GET /api/superadmin/flashcards` and student `GET /api/rfc/subject/physics/chapter/rotational_motion/cards`.
   - Edited `iit_bombay` CSE 2025 General cutoff (`closing_rank=77`, `PUT /api/superadmin/colleges/iit_bombay`) → persisted & visible post-restart on both `GET /api/superadmin/colleges` and student `GET /api/ai-hub/colleges/cutoffs?collegeId=iit_bombay&category=General&studentAir=77` (`isEligible=True`).
   - Updated system config (`hermes_free_daily_turns=11`, `mastery_threshold_pct=86.0`, `PUT /api/superadmin/system-config`) → persisted across restart & propagated to student `GET /api/hermes/entitlements` and `GET /api/hermes/today` (`chat_daily_cap=11`).
   - Imported 10 CSV PYQs (`POST /api/superadmin/questions/import-csv`, `imported=10, errors=0`) → persisted post-restart across `GET /api/superadmin/questions` (`total=10`) and student `GET /api/cpyqb/questions` (`totalCount=10`).
2. **Audit Drill (5 Sequential Mutations + Canonical SHA-256 Verification):**
   - Executed `flashcard.create`, `college.cutoff.update`, `config.update`, `AWARD_XP`, and `flashcard.delete`.
   - Verified `GET /api/superadmin/system-config` `audit_logs.items[:5]` returned all 5 rows in newest-first monotonic order with zero mismatches (`mismatches=[]`) against independently computed canonical JSON SHA-256 `before_hash` and `after_hash`.
   - Caught and fixed shallow-copy aliasing in `college_to_cms_dict` ([`marks_sathee_models.py`](../../Backend/models/marks_sathee_models.py)) so `before_col` snapshots remain immutable across cutoff mutations.
3. **Idempotency Drill (`award_xp` Double-Click Replay):**
   - Replayed `POST /api/superadmin/users/action` (`award_xp`, `+50`) twice with identical `Idempotency-Key` header → XP credited once (`25 -> 75`).
   - Re-invoked with a distinct `Idempotency-Key` → XP credited again (`75 -> 125`).

---

## 3. Security Checklist (Task 10.5 — 15/15 ✅)

| # | Control | Evidence & Verification | Status |
|---|---|---|---|
| 1 | No SuperAdmin route accessible without superadmin JWT | [`test_superadmin_authz_matrix.py`](../../Backend/tests/test_superadmin_authz_matrix.py) (`247 passed`) | ✅ |
| 2 | Bcrypt cost ≥ 12; no plaintext password in runtime code/env samples/logs | `test_check_02_bcrypt_cost_ge_12_and_no_plaintext_admin_password` ([`password_utils.py`](../../Backend/utils/password_utils.py), [`AuthProvider.tsx`](../../Frontend_Website/src/context/AuthProvider.tsx)) | ✅ |
| 3 | Login rate limit enforced (`429` + `Retry-After`) | [`rate_limiter.py`](../../Backend/middleware/rate_limiter.py) (`SUPERADMIN_LOGIN_RATE_LIMIT = 10`) & `test_check_03_superadmin_login_rate_limit_429_and_retry_after` | ✅ |
| 4 | Revocation fail-closed (storage error → `401`) | `test_check_04_revocation_store_outage_fails_closed_401` ([`auth_middleware.py`](../../Backend/middleware/auth_middleware.py)) | ✅ |
| 5 | Audit log server-owned, append-only, durable | [`durability_drills_superadmin.py`](../../scripts/durability_drills_superadmin.py) & [`test_phase4_superadmin.py`](../../Backend/tests/test_phase4_superadmin.py) | ✅ |
| 6 | No fabricated counts/health on error (`H-5`) | [`test_superadmin_telemetry.py`](../../Backend/tests/test_superadmin_telemetry.py) (`test_overview_storage_outage_never_fabricates_counts`) | ✅ |
| 7 | No seed-on-read (`H-6`) | [`test_superadmin_monitoring.py`](../../Backend/tests/test_superadmin_monitoring.py) & E2E fresh empty check (`00_fresh_monitoring_empty.png`) | ✅ |
| 8 | All list endpoints paginated (`H-7`) | [`test_superadmin_invariants.py`](../../Backend/tests/test_superadmin_invariants.py) & [`test_superadmin_users.py`](../../Backend/tests/test_superadmin_users.py) | ✅ |
| 9 | Config changes enforce without restart (`H-8`) | [`test_superadmin_config.py`](../../Backend/tests/test_superadmin_config.py) & [`e2e_superadmin_portal.mjs`](../../scripts/e2e_superadmin_portal.mjs) Step 8 | ✅ |
| 10 | SOUL prompt full-text reveal is audited | `test_check_10_soul_prompt_reveal_is_audited` (`soul_prompt.reveal`) | ✅ |
| 11 | PII minimization in monitoring feeds & public stats | [`test_superadmin_monitoring.py`](../../Backend/tests/test_superadmin_monitoring.py) & [`test_superadmin_telemetry.py`](../../Backend/tests/test_superadmin_telemetry.py) | ✅ |
| 12 | File upload validated before persist (magic bytes) | [`test_superadmin_questions.py`](../../Backend/tests/test_superadmin_questions.py) | ✅ |
| 13 | Security `Cache-Control: no-store` on API responses | `test_check_13_no_store_security_header_on_api_responses` & [`main.py`](../../Backend/main.py#L207-L212) | ✅ |
| 14 | Production boot requires `SUPERADMIN_PASSWORD_HASH` | `test_check_14_production_boot_requires_non_default_superadmin_hash` & [`config.py`](../../Backend/core/config.py#L188-L196) | ✅ |
| 15 | Error envelope hides internals (`GAP-041`) | `test_check_15_error_envelope_hides_internals` & [`test_superadmin_security.py`](../../Backend/tests/test_superadmin_security.py) | ✅ |

---

## 4. Closed GAPs & Hardening Invariants (`ANALYSIS.MD` §5 + Phase 01)

| ID | Description | Resolution Summary |
|---|---|---|
| **GAP-025** | Four monitoring pages intentionally disconnected | Wired [`TestsMonitoring`](../../Frontend_Website/src/superadmin/pages/monitoring/TestsMonitoring.tsx), `SubmissionsMonitoring`, `AiResultsMonitoring`, and `SchedulesMonitoring` via [`useMonitoringFeed`](../../Frontend_Website/src/superadmin/pages/monitoring/useMonitoringFeed.ts) to `/api/superadmin/{tests,submissions,analytics,schedules}` and `/workflow-stats`. |
| **GAP-026** | `system-config` writes didn't govern runtime | Introduced `SystemConfigAuthority` ([`system_config_service.py`](../../Backend/services/system_config_service.py)) driving Hermes caps, RateLimiter, MaintenanceModeMiddleware (`503`), and mastery thresholds live without restart. |
| **GAP-027** | Flashcards CMS lost changes on restart | Persisted flashcards atomically to `Backend/data/flashcards.json` with live cache hot-reload (`MarksEcosystemService`). |
| **GAP-028** | `/overview` substituted demo counts & hardcoded health | Removed fabricated fallback counts; real collection counts + live dependency health probes (`_probe_system_health`). |
| **GAP-042** | Unbounded list queries & post-read PDF validation | Enforced `limit`/`offset` pagination across list APIs (`<= 200`) and pre-persist `%PDF` magic-byte & size validation (`superadmin_import_service.py`). |
| **GAP-053** | Non-authoritative capped/browser-local audit logs | Server-owned durable `audit_events` collection with canonical JSON SHA-256 `before_hash`/`after_hash`, actor, timestamp, and `request_id`. |
| **GAP-054** | Monitoring GET endpoints seeded sample records on read | Removed seed-on-read in `superadmin_monitoring_service.py`; empty store returns honest `{"items": [], "total": 0}`. |
| **H-1 … H-8** | Cross-phase SuperAdmin invariants | Whole-surface JWT matrix (35 protected routes × 7 cases), bcrypt ≥ 12 & prod hash guard, fail-closed revocation & logout invalidation, durable server audit (`H-4`), honest errors (`H-5`), no seed-on-read (`H-6`), bounded pagination (`H-7`), and live config authority (`H-8`). |

---

## 5. Screenshots Index

### Task 10.3 Real-Browser E2E Captures ([`artifacts/qa/superadmin/`](../../artifacts/qa/superadmin/))

- [`00_fresh_monitoring_empty.png`](../../artifacts/qa/superadmin/00_fresh_monitoring_empty.png) — Fresh unseeded `/superadmin/monitoring/tests` showing zero sample rows
- [`01_login_error.png`](../../artifacts/qa/superadmin/01_login_error.png) — `/superadmin/login` generic error on invalid password
- [`02_dashboard_overview.png`](../../artifacts/qa/superadmin/02_dashboard_overview.png) — Dashboard seeded KPIs (`> 0`), charts, and health panel
- [`03_demo_student_toast.png`](../../artifacts/qa/superadmin/03_demo_student_toast.png) — `1-Click Demo Student` activation confirmation toast
- [`04_users_search_filtered.png`](../../artifacts/qa/superadmin/04_users_search_filtered.png) — `/superadmin/users` search filtering rows down to fixture parent
- [`05_users_grant_premium.png`](../../artifacts/qa/superadmin/05_users_grant_premium.png) — `grant_premium` applied via Governance modal
- [`06_questions_created_latex.png`](../../artifacts/qa/superadmin/06_questions_created_latex.png) — `/superadmin/questions` LaTeX question created & visible
- [`07_questions_deleted.png`](../../artifacts/qa/superadmin/07_questions_deleted.png) — `/superadmin/questions` after Unpublish + Delete cleanup
- [`08_monitoring_tests_live.png`](../../artifacts/qa/superadmin/08_monitoring_tests_live.png) — Populated `/superadmin/monitoring/tests` with freshness indicator
- [`09_ai_settings_maintenance_on.png`](../../artifacts/qa/superadmin/09_ai_settings_maintenance_on.png) — `/superadmin/ai-settings` Maintenance Mode `ACTIVE` (`503` verified)
- [`10_ai_settings_turn_cap_saved.png`](../../artifacts/qa/superadmin/10_ai_settings_turn_cap_saved.png) — `/superadmin/ai-settings` Free Daily Chat Turns lowered to `1` (`429` enforced on next Hermes chat)
- [`11_logged_out_redirect.png`](../../artifacts/qa/superadmin/11_logged_out_redirect.png) — Post-logout route guard redirect to `/superadmin/login`

### Phase 09 Responsive UI Captures ([`phase-09-frontend-portal-pages-and-router/screenshots/`](./phase-09-frontend-portal-pages-and-router/screenshots/))

- [`login_1440.png`](./phase-09-frontend-portal-pages-and-router/screenshots/login_1440.png), [`login_1024.png`](./phase-09-frontend-portal-pages-and-router/screenshots/login_1024.png), [`login_390.png`](./phase-09-frontend-portal-pages-and-router/screenshots/login_390.png)
- [`dashboard_1440.png`](./phase-09-frontend-portal-pages-and-router/screenshots/dashboard_1440.png), [`dashboard_1024.png`](./phase-09-frontend-portal-pages-and-router/screenshots/dashboard_1024.png), [`dashboard_390.png`](./phase-09-frontend-portal-pages-and-router/screenshots/dashboard_390.png)
