# eKlAVYA — Mentor AI SuperAdmin Portal

The **SuperAdmin Portal** is part of the unified React 19 + TypeScript + Vite web
application in [`Frontend_Website/`](../Frontend_Website) (source at
[`Frontend_Website/src/superadmin/`](../Frontend_Website/src/superadmin)) and is powered
by the FastAPI backend router
[`Backend/routers/superadmin_router.py`](../Backend/routers/superadmin_router.py).

## Access

1. Start the stack: `./run.sh` (backend on `:8000`, web on `:3000`).
2. Open `http://localhost:3000/superadmin/login`.
3. Sign in with the SuperAdmin credentials (`SUPERADMIN_EMAIL` / dev default
   `admin@eklavya.ai` + `SuperAdmin123!`, non-production only — production requires a
   bcrypt `SUPERADMIN_PASSWORD_HASH`).

## Portal Routes (`http://localhost:3000`)

- **Executive Overview & Telemetry** — `GET /api/superadmin/overview` KPIs, subject/exam
  distributions, active Concept Walls, system health, audit trail, and the
  **1-click demo-seed trigger**: `/superadmin/dashboard`
- **User, Subscription & Concept Wall Governance** — inspect/search parents & students;
  actions: `grant_premium`, `revoke_premium`, `unlock_concept_wall`,
  `trigger_concept_wall`, `award_xp`, `reset_chat_cap`: `/superadmin/users`
- **PYQ Question Bank CMS** — live CRUD with KaTeX preview, persisted to
  `Backend/data/pyq_and_colleges.json` with in-memory hot reload: `/superadmin/questions`
- **Flashcard Decks & College Cutoff Matrix** — RFC card create/delete and JoSAA/MCC
  branch cutoff editing: `/superadmin/content`
- **Assessments Monitoring** — custom tests, attempts, homework assignments:
  `/superadmin/assessments`
- **Hermes AI Guardrails & Audit Logs** — turn caps, mastery threshold, rate limit,
  maintenance mode, SOUL prompt inspection, audit log viewer: `/superadmin/ai-settings`

## API Surface (`http://localhost:8000/api/superadmin/*`)

| Method | Path | Purpose |
| :--- | :--- | :--- |
| POST | `/login` | SuperAdmin authentication (bcrypt) |
| POST | `/logout` | Revoke session |
| POST | `/demo-session` | 1-click demo session (student/parent); re-runs demo seeding |
| GET | `/overview` | Live platform telemetry & KPIs |
| GET | `/public-stats` | Unauthenticated landing-page counters |
| GET/PUT | `/users`, `/users/action` | Directory + administrative actions |
| GET/POST/PUT/DELETE | `/questions[/{id}]` | PYQ CRUD (disk-persisted, hot reload) |
| GET/POST/DELETE | `/flashcards[/{id}]` | RFC flashcard CRUD |
| GET/PUT | `/colleges[/{id}]` | College cutoff management |
| GET | `/assessments`, `/tests`, `/submissions`, `/analytics`, `/schedules` | Assessment monitoring |
| GET/PUT | `/system-config` | AI guardrails + audit logs |

## Data Persistence

Content mutations write through to `Backend/data/pyq_and_colleges.json` immediately and
hot-reload the in-memory stores (`CPYQBAndCTGService`, `MarksEcosystemService`), so
student/parent portals see CMS changes without a restart.
