# Task 1 — Super Admin Portal: Build Instructions for an AI Agent

This folder contains the complete, ordered instruction set for developing the **eKlAVYA Super Admin portal** — the governance console for the platform operator (role: `superadmin`). The portal is a web module in `Frontend_Website/src/superadmin/` powered by the FastAPI router `Backend/routers/superadmin_router.py`, mounted at `/api/superadmin/*`, with UI routes under `/superadmin/*`.

## How to use these documents

1. Execute the phases **in order**. Each phase lists its prerequisites, tasks, subtasks, exact test commands, and the expected output of those tests.
2. Each phase ends with a **Definition of Done**. Do not start the next phase until every checkbox passes.
3. All backend work happens in `Backend/` (Python 3.11+, FastAPI). Run the backend with `./run.sh backend` (port 8000).
4. All frontend work happens in `Frontend_Website/` (React 19 + TS + Vite + Tailwind v4). Run with `./run.sh frontend` (port 3000).
5. The **canonical API reference** is the repo-root `endpoints.md`. Do **not** use `Ref_Docs/api.md` / `Ref_Docs/endpoints.md` — those describe a different (competitor) application. See `../ANALYSIS.MD` §4.3.
6. Where this portal already exists in the tree, these instructions double as a **hardening spec**: phases call out known defects (from `GAP.md`, summarized in `../ANALYSIS.MD` §5) that must be fixed as part of the phase, not after.

## Environment defaults (non-production only)

- SuperAdmin credentials come from env: `SUPERADMIN_EMAIL` (dev default `admin@eklavya.ai`), `SUPERADMIN_PASSWORD` (dev-only), or `SUPERADMIN_PASSWORD_HASH` (bcrypt, required in production).
- All SuperAdmin endpoints live under prefix `/api/superadmin`.
- Frontend route base: `/superadmin`.

## Phase index

| Phase | Document | Deliverable |
|---|---|---|
| 01 | `PHASE_01_SCOPE_DESIGN_AND_API_CONTRACT.MD` | Feature matrix, route map, data contracts, design-system binding, acceptance criteria |
| 02 | `PHASE_02_BACKEND_AUTH_SECURITY_AND_AUDIT.MD` | SuperAdmin identity, bcrypt login, JWT role, session revocation, durable audit log |
| 03 | `PHASE_03_PLATFORM_TELEMETRY_AND_DASHBOARD.MD` | `/overview`, `/public-stats`, health probes, 1-click demo seed |
| 04 | `PHASE_04_USER_AND_SUBSCRIPTION_GOVERNANCE.MD` | User directory + actions, subscriptions, plan management, payment report |
| 05 | `PHASE_05_PYQ_QUESTION_BANK_CMS.MD` | PYQ CRUD, publish, CSV import, coverage report, issue reports, document upload |
| 06 | `PHASE_06_CONTENT_MANAGEMENT_FLASHCARDS_COLLEGES.MD` | Flashcard decks CRUD, college cutoff matrix |
| 07 | `PHASE_07_ASSESSMENTS_AND_LIVE_MONITORING.MD` | Assessments/tests/submissions/analytics/schedules monitoring with real data feeds |
| 08 | `PHASE_08_AI_GUARDRAILS_SYSTEM_CONFIG.MD` | AI turn caps, SOUL prompt inspection, maintenance mode, config enforcement |
| 09 | `PHASE_09_FRONTEND_PORTAL_PAGES_AND_ROUTER.MD` | All React pages, sidebar shell, route guard, wiring to every Phase 02–08 endpoint |
| 10 | `PHASE_10_E2E_SECURITY_HARDENING_AND_SIGNOFF.MD` | Full test matrix, browser E2E, security checklist, release sign-off |

## Final acceptance gate (all phases)

- [ ] `cd Backend && pytest -q` — all tests pass, including every phase test file named in these documents.
- [ ] `cd Frontend_Website && npm test` and `npm run build` — green.
- [ ] Every SuperAdmin API endpoint is exercised by at least one automated test.
- [ ] Every portal page renders real data (no hardcoded placeholders) and handles loading/empty/error states.
- [ ] No known defect from `ANALYSIS.MD` §5 remains in the SuperAdmin scope.
