# eKlAVYA — Mentor AI SuperAdmin Portal

The **SuperAdmin Portal** is the governance, telemetry, CMS, monitoring, and runtime AI configuration console for the eKlAVYA platform. It lives inside [`Frontend_Website/src/superadmin/`](../Frontend_Website/src/superadmin) (React 19 + TypeScript + Vite + Tailwind v4 Light Lavender glassmorphism) and is backed by [`Backend/routers/superadmin_router.py`](../Backend/routers/superadmin_router.py) mounted at `/api/superadmin/*`.

> **Release Sign-off:** See [`documentation-tushar/TASK-1-SUPER-ADMIN/SIGNOFF.md`](../documentation-tushar/TASK-1-SUPER-ADMIN/SIGNOFF.md) for the full automated test matrix, browser E2E results, durability drills, 15-item security checklist (`15/15`), and closed defects inventory (`GAP-025`, `GAP-026`, `GAP-027`, `GAP-028`, `GAP-042`, `GAP-053`, `GAP-054`, and `H-1`–`H-8`).

---

## Running & Access

1. Configure local dev SuperAdmin credentials securely in `Backend/.env` (`ENVIRONMENT=development` only, never printed/logged):
   `./Backend/venv_linux/bin/python3 scripts/setup_superadmin_credentials.py` (or `--gui`).
2. Start or restart the full stack: `./run.sh` (Backend on `http://127.0.0.1:8000`, Web UI on `http://localhost:3000`).
3. Open `http://localhost:3000/superadmin/login` and sign in with your configured `SUPERADMIN_EMAIL` (validated via bcrypt cost ≥ 12 `SUPERADMIN_PASSWORD_HASH`; `staging`/`production` require dedicated `SUPERADMIN_PASSWORD_HASH` at boot).

---

## Frontend Routes (`/superadmin/*`)

Guarded by [`RequireSuperadmin.tsx`](../Frontend_Website/src/superadmin/components/RequireSuperadmin.tsx) inside [`SuperadminPanel.tsx`](../Frontend_Website/src/superadmin/components/SuperadminPanel.tsx):

| Route | Component | Capabilities |
|---|---|---|
| `/superadmin/login` | `SuperAdminLogin.tsx` | Bcrypt auth, `401` generic error, `429` + `Retry-After` lockout timer |
| `/superadmin/dashboard` | `SuperAdminDashboard.tsx` | Executive KPIs, subject/exam charts, active Concept Walls, health probes, server audit tail, 1-click demo switcher (`student`/`parent`) |
| `/superadmin/users` | `SuperAdminUsers.tsx` | Paginated directory, search + role/plan filters, idempotent governance actions (`grant_premium`, `revoke_premium`, `unlock_concept_wall`, `trigger_concept_wall`, `award_xp`, `reset_chat_cap`) |
| `/superadmin/subscriptions` | `SuperAdminSubscriptions.tsx` | Active/free/expired subscriptions table, Razorpay plan pricing/activation CRUD, payments summary report |
| `/superadmin/questions` | `SuperAdminQuestions.tsx` | PYQ CMS CRUD with live KaTeX preview, publish toggle, bulk CSV import (`dry_run`/`insert`/`upsert`), syllabus coverage table, PYQ issue reports & PDF magic-byte source upload |
| `/superadmin/content` | `SuperAdminContent.tsx` | RFC revision flashcard CRUD (`Backend/data/flashcards.json`) & JoSAA/MCC/MHT-CET college branch cutoff matrix (`Backend/data/pyq_and_colleges.json`) |
| `/superadmin/assessments` | `SuperAdminAssessments.tsx` | Combined custom tests, attempts, and classroom assignments monitor |
| `/superadmin/monitoring/tests` | `TestsMonitoring.tsx` | Live diagnostic test pipeline feed (30s auto-refresh, freshness badge, zero seed-on-read) |
| `/superadmin/monitoring/submissions` | `SubmissionsMonitoring.tsx` | Live test submissions feed (PII-minimized) |
| `/superadmin/monitoring/ai-results` | `AiResultsMonitoring.tsx` | Live AI analytics generation monitoring (fallback/mock surfaced transparently) |
| `/superadmin/monitoring/schedules` | `SchedulesMonitoring.tsx` | Live AI revision schedule generation feed |
| `/superadmin/ai-settings` | `SuperAdminAiSettings.tsx` | Runtime `SystemConfigAuthority` controls (Hermes daily caps, mastery threshold, rate limit, maintenance mode `503`), SOUL prompt hash/reveal (audit-logged), and durable audit log viewer |

---

## Backend API Surface (`/api/superadmin/*`, 38 Operations)

- **Auth & Demo:** `POST /login` (rate-limited), `POST /logout` (revokes JWT session), `POST /demo-session` (dev-only non-superadmin switcher).
- **Telemetry:** `GET /overview`, `GET /public-stats` (public landing counters), `GET /ping`.
- **Users & Billing Governance:** `GET /users`, `POST /users/action` (supports `Idempotency-Key`), `GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}`, `GET /payments/report`.
- **PYQ CMS & Sources:** `GET /questions`, `GET /questions/{question_id}`, `POST /questions`, `PUT /questions/{question_id}`, `DELETE /questions/{question_id}`, `POST /questions/{question_id}/publish`, `POST /questions/import-csv`, `GET /pyq-coverage`, `GET /pyq-reports`, `POST /pyq-reports/{report_id}/resolve`, `POST /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents`.
- **Flashcards & Colleges:** `GET /flashcards`, `POST /flashcards`, `DELETE /flashcards/{card_id}`, `GET /colleges`, `PUT /colleges/{college_id}`.
- **Live Monitoring & Guardrails:** `GET /assessments`, `GET /tests`, `GET /submissions`, `GET /analytics`, `GET /schedules`, `GET /workflow-stats`, `GET /system-config`, `PUT /system-config`.

---

## Durability, Security & Verification Suites

- **Authorization Matrix (`35` protected routes × `7` cases + inventory/guardrails):** `Backend/tests/test_superadmin_authz_matrix.py`
- **Security Checklist & Hardening:** `Backend/tests/test_superadmin_security_checklist.py` & `Backend/tests/test_superadmin_security.py`
- **Functional & Invariant Suites:** `test_superadmin_telemetry.py`, `test_superadmin_users.py`, `test_superadmin_questions.py`, `test_superadmin_content.py`, `test_superadmin_monitoring.py`, `test_superadmin_config.py`, `test_superadmin_invariants.py`, `test_phase4_superadmin.py`
- **Real-Browser E2E (Chrome CDP via `./run.sh`):** `scripts/e2e_superadmin_portal.mjs`
- **Restart, Audit & Idempotency Drills:** `scripts/durability_drills_superadmin.py`
