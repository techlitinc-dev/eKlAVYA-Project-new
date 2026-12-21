# Phase 01 — Per-Endpoint API Contracts (`contracts.md`)

**Status:** Authoritative 6-field API contracts for every SuperAdmin endpoint (Task 1.2 deliverable).  
**Evidence basis:** `Backend/routers/superadmin_router.py` (36 live routes), `Backend/middleware/auth_middleware.py`, `Backend/services/token_service.py`, `Backend/models/payment_models.py`, `Backend/core/errors.py`, and `Backend/data/pyq_and_colleges.json`.  
**Note on `endpoints.md`:** Repo-root `endpoints.md` currently has no `§"SuperAdmin"` section (verified by search); therefore the live FastAPI router and `Backend/core/errors.py` are the authoritative sources of record for Task 1.2.

---

## Global Conventions & Error Envelope

1. **Base prefix:** `/api/superadmin`
2. **Authentication (`AuthN`):** Unless explicitly marked `*public*` (or flagged by defect `D-01`), every endpoint uses `Depends(get_current_superadmin)`:
   - **401 Unauthorized** when `Authorization` header is missing, malformed, expired, invalid signature, or revoked in Firestore `sessions`.
   - **403 Forbidden** when a valid JWT has `role != "superadmin"` (e.g., parent or student token) or `is_student=True`.
3. **Standard Error Envelope (`Backend/core/errors.py`):** All errors return:
   ```json
   {
     "error": {
       "code": "VALIDATION_ERROR",
       "message": "Human-readable description",
       "details": {},
       "request_id": "req_01abc..."
     }
   }
   ```
   - `RequestValidationError` (Pydantic / query / path / form validation) → HTTP `422`, `code: "VALIDATION_ERROR"`, `details: {"errors": [...]}`.
   - `StarletteHTTPException` raised in-router or in `get_current_superadmin` → `code: "NOT_FOUND"` for HTTP `404`, and `code: "VALIDATION_ERROR"` for all other HTTPException status codes (`400`, `401`, `403`, `422`) — tracked as drift `D-10`.

---

## SA-01 — Authentication (`POST /login`, `POST /logout`)

### C-01 — `POST /api/superadmin/login`
1. **Method + Path + Summary:** `POST /api/superadmin/login` — Authenticate SuperAdmin (`SA-01`, Phase 02/09)
2. **AuthN:** *Public* (no Bearer token required). Login rate limiting is absent today (tracked as `D-04`, Phase 02 `HARDEN-01`).
3. **Request Schema:** Pydantic model `SuperAdminLoginRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `email` | body | `EmailStr` | Yes | — | Valid email; matched case-insensitively against `SUPERADMIN_EMAIL` (default `admin@eklavya.ai`) + `SUPERADMIN_ALLOWED_EMAILS` |
   | `password` | body | `str` | Yes | — | Verified with `bcrypt.checkpw`; production requires `SUPERADMIN_PASSWORD_HASH` (non-dev hash); non-prod allows `SUPERADMIN_PASSWORD` or dev default hash |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (omits `demo_accounts` in production or when `DEMO_SEEDING=false`; `expires_in` is absent, JWT TTL is 86400s — `D-03`/`D-13`).
   ```json
   {
     "status": true,
     "message": "SuperAdmin login successful",
     "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJhZG1pbl9pZCI6InN1cGVyYWRtaW5fcm9vdCIsInJvbGUiOiJzdXBlcmFkbWluIn0.sig",
     "admin_id": "superadmin_root",
     "name": "eKlAVYA SuperAdmin",
     "email": "admin@eklavya.ai",
     "role": "superadmin",
     "demo_accounts": {
       "parent_id": "parent_demo_eklavya",
       "child_id": "child_demo_aarav"
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Invalid email or password | `VALIDATION_ERROR` | `"Invalid SuperAdmin credentials"` (generic; logs `SUPERADMIN_LOGIN_FAILED` audit event) |
   | `403` | Not raised | — | N/A (public login endpoint) |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Invalid email format or missing `email`/`password` | `VALIDATION_ERROR` | `"The request failed validation."` with `details.errors` |

6. **Data Source & Durability:** Reads environment config (`SUPERADMIN_EMAIL`, `SUPERADMIN_ALLOWED_EMAILS`, `SUPERADMIN_PASSWORD_HASH`, `SUPERADMIN_PASSWORD`, `ENVIRONMENT`, `DEMO_SEEDING`). Writes Firestore `sessions/{sha256(token)[:32]}` (`revoked: false`, 7-day expiry) — **Durable**. In non-prod with seeding enabled, idempotently seeds demo docs in `parents`, `children`, `exam_selections`, `subscriptions`, `micro_topics`, `micro_states`, `hermes_usage`, `hermes_gamification` and mints demo tokens in `sessions`. Writes audit `SUPERADMIN_LOGIN` / `SUPERADMIN_LOGIN_FAILED` to `audit_events` (best-effort durable) + `_SUPERADMIN_STATE["audit_logs"]`.

---

### C-02 — `POST /api/superadmin/logout`
1. **Method + Path + Summary:** `POST /api/superadmin/logout` — Logout SuperAdmin & Revoke Session (`SA-01`, Phase 02/09)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no body; token extracted from `Authorization` header)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `Authorization` | header | `str` | Yes | — | `Bearer <jwt>` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "SuperAdmin logout successful. Session has been revoked."
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or already revoked session | `VALIDATION_ERROR` | `"Authorization header required"` / `"Token has expired. Please login again."` / `"Invalid token..."` |
   | `403` | Non-superadmin JWT (parent/student) | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** Merges `{revoked: true, revoked_at, session_id, token_hash, user_id, role}` into Firestore `sessions/{sha256(token)[:32]}` — **Durable**. Writes audit `SUPERADMIN_LOGOUT` to `audit_events`.

---

## SA-02 — Executive Dashboard & Demo (`POST /demo-session`, `GET /overview`)

### C-03 — `POST /api/superadmin/demo-session`
1. **Method + Path + Summary:** `POST /api/superadmin/demo-session` — 1-Click Live Demo Session for Student or Parent (`SA-02`, Phase 03/09)
2. **AuthN:** ⚠️ **Defect `D-01`:** Currently *public* in code (missing `Depends(get_current_superadmin)`). **Target contract (Phase 02):** `Bearer <superadmin JWT>` required (`401` unauthenticated, `403` non-superadmin).
3. **Request Schema:** Pydantic model `DemoSessionRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `role` | body | `str` | No | `"student"` | `"student"` or `"parent"` (`"superadmin"` rejected with `403`; other strings fall back to `"student"`) |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "role": "student",
     "active_session": {
       "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.student.sig",
       "student_id": "child_demo_aarav",
       "child_id": "child_demo_aarav",
       "parent_id": "parent_demo_eklavya",
       "name": "Aarav Sharma",
       "username": "aarav_jee2026",
       "target_exam": "JEE_MAIN",
       "role": "student"
     },
     "all_sessions": {
       "parent": {
         "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.parent.sig",
         "parent_id": "parent_demo_eklavya",
         "name": "Dr. Rajesh Sharma",
         "email": "rajesh.sharma@eklavya.ai",
         "phone": "+919876543210",
         "child_id": "child_demo_aarav",
         "role": "parent"
       },
       "student": {
         "token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.student.sig",
         "student_id": "child_demo_aarav",
         "child_id": "child_demo_aarav",
         "parent_id": "parent_demo_eklavya",
         "name": "Aarav Sharma",
         "username": "aarav_jee2026",
         "target_exam": "JEE_MAIN",
         "role": "student"
       }
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Target contract (after `D-01` fix): missing/invalid/revoked token | `VALIDATION_ERROR` | `"Authorization header required"` |
   | `403` | `ENVIRONMENT=production`, `DEMO_SEEDING=false`, `role="superadmin"`, or (after `D-01` fix) non-superadmin JWT | `VALIDATION_ERROR` | `"Demo sessions are disabled in production environment"` / `"SuperAdmin demo sessions are prohibited..."` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Invalid JSON body or non-string `role` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Idempotently seeds Firestore collections `parents`, `parents/{id}/preferences`, `children`, `exam_selections`, `subscriptions`, `micro_topics`, `micro_states`, `hermes_usage`, `hermes_gamification`, and registers tokens in `sessions` — **Durable**. Also seeds in-memory `_ECOSYSTEM_STATE` defaults. Audits `DEMO_SESSION_SWITCH` / `DEMO_SESSION_*` to `audit_events`.

---

### C-04 — `GET /api/superadmin/overview`
1. **Method + Path + Summary:** `GET /api/superadmin/overview` — Get Real-Time Platform Telemetry & KPIs (`SA-02`, Phase 03/09)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (on Firestore exception, returns HTTP `200` with `"status": false`, `"error": "telemetry_unavailable"`, zeroed Firestore KPIs, and real `_probe_system_health()` values per `GAP-028`).
   ```json
   {
     "status": true,
     "timestamp": "2026-12-17T05:00:00+00:00",
     "kpis": {
       "total_parents": 12,
       "total_students": 15,
       "active_premium_subscriptions": 4,
       "total_revenue_inr": 31996,
       "total_pyq_questions": 240,
       "total_flashcards": 48,
       "total_ncert_modules": 18,
       "total_colleges_tracked": 30,
       "syllabus_micro_topics": 1450,
       "custom_tests_generated": 7,
       "homework_assignments": 3,
       "active_concept_walls": 1
     },
     "distributions": {
       "pyq_by_subject": {
         "Physics": 80,
         "Chemistry": 80,
         "Mathematics": 80
       },
       "pyq_by_exam": {
         "JEE Main": 150,
         "NEET": 90
       }
     },
     "active_concept_walls": [
       {
         "child_id": "child_demo_aarav",
         "student_name": "Aarav Sharma",
         "micro_topic_id": "phy_rot_moi_01",
         "topic_name": "Moment of Inertia of Rigid Bodies"
       }
     ],
     "system_health": {
       "fastapi_backend": "ok",
       "storage_backend": "cloud_firestore",
       "firestore_db": "ok",
       "gemini_ai_engine": "configured",
       "sse_streaming_hub": "unknown",
       "nta_cbt_engine": "unknown"
     },
     "recent_audit_logs": [
       {
         "id": "aud_1a2b3c4d",
         "timestamp": "2026-12-17T04:55:00+00:00",
         "actor": "admin@eklavya.ai",
         "action": "SUPERADMIN_LOGIN",
         "detail": "SuperAdmin logged in (admin@eklavya.ai)",
         "outcome": "success"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `parents`, `children`, `subscriptions`, `micro_topics`, `micro_states/{cid}/topics`, plus CPYQB/Ecosystem services (`Backend/data/pyq_and_colleges.json` + `_CPYQB_STATE` / `_ECOSYSTEM_STATE`), and `_SUPERADMIN_STATE["audit_logs"][:10]` (in-memory tail).

---

## SA-03 — Public Landing Stats (`GET /public-stats`)

### C-05 — `GET /api/superadmin/public-stats`
1. **Method + Path + Summary:** `GET /api/superadmin/public-stats` — Public Platform Statistics (Landing Page) (`SA-03`, Phase 03)
2. **AuthN:** *Public* by design (`GAP-054`: unauthenticated landing-page counters; side-effect free, exposes zero PII/revenue/audit data).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (on internal failure, returns `{"status": false, "kpis": null}`).
   ```json
   {
     "status": true,
     "timestamp": "2026-12-17T05:00:00+00:00",
     "kpis": {
       "total_pyq_questions": 240,
       "total_flashcards": 48,
       "total_ncert_modules": 18,
       "total_colleges_tracked": 30,
       "syllabus_micro_topics": 1450
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Not raised | — | Public endpoint |
   | `403` | Not raised | — | Public endpoint |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `micro_topics` (count up to 10,000) + CPYQB/Ecosystem services (`Backend/data/pyq_and_colleges.json`).

---

## SA-04 — User Directory & Admin Actions (`GET /users`, `POST /users/action`)

### C-06 — `GET /api/superadmin/users`
1. **Method + Path + Summary:** `GET /api/superadmin/users` — List All Parents & Students with Telemetry (`SA-04`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`limit`, `offset`). (Filter params `q`/`role`/`plan` are currently absent — drift `D-06`.)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total_parents": 1,
     "total_students": 1,
     "parents": [
       {
         "parent_id": "parent_demo_eklavya",
         "name": "Dr. Rajesh Sharma",
         "email": "rajesh.sharma@eklavya.ai",
         "phone": "+919876543210",
         "language": "en",
         "plan_id": "premium_yearly",
         "plan_name": "Premium Yearly",
         "subscription_status": "active",
         "created_at": "2026-12-17T04:00:00+00:00"
       }
     ],
     "students": [
       {
         "child_id": "child_demo_aarav",
         "parent_id": "parent_demo_eklavya",
         "name": "Aarav Sharma",
         "username": "aarav_jee2026",
         "grade": 12,
         "age": 17,
         "exam_scope": ["JEE_MAIN"],
         "completion_pct": 12.5,
         "counts": {
           "UNTOUCHED": 1435,
           "LEARNING": 9,
           "MASTERED": 6
         },
         "locked_topics": ["phy_rot_moi_01"],
         "xp": 740,
         "streak_days": 7,
         "badges": ["first_steps", "first_mastered"],
         "weekly_league_points": 640
       }
     ],
     "parents_page": {
       "items": [
         {
           "parent_id": "parent_demo_eklavya",
           "name": "Dr. Rajesh Sharma",
           "email": "rajesh.sharma@eklavya.ai",
           "phone": "+919876543210",
           "language": "en",
           "plan_id": "premium_yearly",
           "plan_name": "Premium Yearly",
           "subscription_status": "active",
           "created_at": "2026-12-17T04:00:00+00:00"
         }
       ],
       "total": 1,
       "limit": 50,
       "offset": 0
     },
     "students_page": {
       "items": [
         {
           "child_id": "child_demo_aarav",
           "parent_id": "parent_demo_eklavya",
           "name": "Aarav Sharma",
           "username": "aarav_jee2026",
           "grade": 12,
           "age": 17,
           "exam_scope": ["JEE_MAIN"],
           "completion_pct": 12.5,
           "counts": {
             "UNTOUCHED": 1435,
             "LEARNING": 9,
             "MASTERED": 6
           },
           "locked_topics": ["phy_rot_moi_01"],
           "xp": 740,
           "streak_days": 7,
           "badges": ["first_steps", "first_mastered"],
           "weekly_league_points": 640
         }
       ],
       "total": 1,
       "limit": 50,
       "offset": 0
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `parents`, `children`, `subscriptions`, `hermes_gamification`, `MicroTopicService.get_progress()` (`micro_topics`, `micro_states`, `exam_selections`), plus volatile `_ECOSYSTEM_STATE["weekly_points"]`.

---

### C-07 — `POST /api/superadmin/users/action`
1. **Method + Path + Summary:** `POST /api/superadmin/users/action` — Execute Administrative Action on Parent or Student (`SA-04`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Pydantic model `UserAdminActionRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `action` | body | `str` | Yes | — | Case-insensitive; one of `grant_premium`, `revoke_premium`, `unlock_concept_wall`, `trigger_concept_wall`, `award_xp`, `reset_chat_cap` |
   | `target_id` | body | `str` | Yes | — | `parent_id` (`grant_premium`/`revoke_premium`) or `child_id` (other actions) |
   | `value` | body | `Optional[Any]` | No | `None` | `int` XP points for `award_xp` (default `100`); `micro_topic_id: str` override for `trigger_concept_wall` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (shape varies slightly by action; `unlock_concept_wall` includes `cleared_topics`).
   ```json
   {
     "status": true,
     "message": "Cleared 1 Concept Wall(s) for child_demo_aarav",
     "cleared_topics": ["phy_rot_moi_01"]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `400` | Unsupported `action` value | `VALIDATION_ERROR` | `"Unsupported action: <action>"` |
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `trigger_concept_wall` when student has no in-scope topics | `NOT_FOUND` | `"No in-scope topics found for student"` |
   | `409` | Not raised | — | N/A |
   | `422` | Missing `action` or `target_id` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Writes Firestore `subscriptions/{tid}`, `micro_states/{tid}/topics/{mt_id}`, `hermes_gamification/{tid}`, `hermes_usage/{tid}_{YYYY-MM-DD}` — **Durable**. `award_xp` also mutates volatile `_ECOSYSTEM_STATE["weekly_points"]` (drift `D-08`). Audits `GRANT_PREMIUM`, `REVOKE_PREMIUM`, `UNLOCK_CONCEPT_WALL`, `TRIGGER_CONCEPT_WALL`, `AWARD_XP`, or `RESET_CHAT_CAP` to `audit_events`.

---

## SA-05 — Subscriptions & Billing (`GET /subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}`, `GET /payments/report`)

### C-08 — `GET /api/superadmin/subscriptions`
1. **Method + Path + Summary:** `GET /api/superadmin/subscriptions` — List all parent & student subscriptions with status filter (`SA-05`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`status`, `limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `status` | query | `Optional[str]` | No | `None` | Filter by effective status: `active`, `expired`, `pending`, `cancelled`, `free` |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "status_counts": {
       "active": 1,
       "expired": 0,
       "pending": 0,
       "cancelled": 0,
       "free": 1
     },
     "total_accounts": 2,
     "items": [
       {
         "account_id": "parent_demo_eklavya",
         "account_role": "parent",
         "name": "Dr. Rajesh Sharma",
         "email": "rajesh.sharma@eklavya.ai",
         "plan_id": "premium_yearly",
         "plan_name": "Premium Yearly",
         "status": "active",
         "stored_status": "active",
         "start_date": "2026-12-17T04:00:00+00:00",
         "end_date": "2027-12-17T04:00:00+00:00",
         "auto_renew": true,
         "cancel_at_period_end": false,
         "amount_paid": 799900,
         "payment_id": "pay_demo_verified"
       }
     ],
     "total": 2,
     "limit": 50,
     "offset": 0
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `parents`, `children`, `subscriptions`; computes effective `status` (`expired` when `stored_status == "active"` and `end_date < now`).

---

### C-09 — `GET /api/superadmin/plans/manage`
1. **Method + Path + Summary:** `GET /api/superadmin/plans/manage` — Get full plan catalog including inactive plans and overrides (`SA-05`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (`plans` items are serialized `SubscriptionPlan` models with overrides merged).
   ```json
   {
     "status": true,
     "plans": [
       {
         "plan_id": "premium_yearly",
         "name": "Premium Yearly",
         "price": 799900,
         "duration_days": 365,
         "features": [
           "Unlimited Hermes AI Mentor chats",
           "Full PYQ bank & NTA mock tests"
         ],
         "currency": "INR",
         "is_active": true,
         "description": "Complete access for 365 days",
         "discount_percentage": 20
       }
     ],
     "overrides": {
       "premium_yearly": {
         "price": 799900,
         "discount_percentage": 20,
         "is_active": true,
         "updated_at": "2026-12-17T04:30:00+00:00",
         "updated_by": "admin@eklavya.ai"
       }
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads static plan catalog via `SubscriptionService.get_all_plans(include_inactive=True)` merged with Firestore `plan_overrides`.

---

### C-10 — `PUT /api/superadmin/plans/{plan_id}`
1. **Method + Path + Summary:** `PUT /api/superadmin/plans/{plan_id}` — Update plan pricing, discount, or availability (`SA-05`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `plan_id` + Pydantic model `PlanUpdateRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `plan_id` | path | `str` | Yes | — | Must exist in `SubscriptionService.plans` |
   | `price_inr` | body | `Optional[float]` | No | `None` | `0 <= price_inr <= 100000`; converted to integer paise (`round(price_inr * 100)`); must be `0` if `plan_id == "free"` |
   | `discount_percentage` | body | `Optional[int]` | No | `None` | `0 <= discount_percentage <= 90` |
   | `is_active` | body | `Optional[bool]` | No | `None` | Cannot be `false` for `plan_id == "free"`; at least one of the 3 body fields must be non-null |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (returns updated `SubscriptionPlan` dump).
   ```json
   {
     "status": true,
     "plan": {
       "plan_id": "premium_yearly",
       "name": "Premium Yearly",
       "price": 699900,
       "duration_days": 365,
       "features": [
         "Unlimited Hermes AI Mentor chats",
         "Full PYQ bank & NTA mock tests"
       ],
       "currency": "INR",
       "is_active": true,
       "description": "Complete access for 365 days",
       "discount_percentage": 25
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `plan_id` not in catalog | `NOT_FOUND` | `"Unknown plan: <plan_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | Deactivating `"free"`, setting `"free"` price > 0, empty body, or out-of-range fields | `VALIDATION_ERROR` | `"The Free plan cannot be deactivated"` / `"Provide at least one field to update"` |

6. **Data Source & Durability:** Merges override into Firestore `plan_overrides/{plan_id}` (`price` in paise, `discount_percentage`, `is_active`, `updated_at`, `updated_by`) — **Durable**. Audits `UPDATE_PLAN` to `audit_events`.

---

### C-11 — `GET /api/superadmin/payments/report`
1. **Method + Path + Summary:** `GET /api/superadmin/payments/report` — Subscription payment totals, status counts & recent transactions (`SA-05`, Phase 04)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `limit` | query | `int` | No | `20` | `1 <= limit <= 100` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total_transactions": 1,
     "status_counts": {
       "completed": 1,
       "pending": 0,
       "failed": 0,
       "refunded": 0
     },
     "total_collected_inr": 7999.0,
     "total_pending_inr": 0.0,
     "recent_transactions": [
       {
         "transaction_id": "txn_01",
         "account_id": "parent_demo_eklavya",
         "order_id": "order_demo_verified",
         "payment_id": "pay_demo_verified",
         "plan_id": "premium_yearly",
         "amount_inr": 7999.0,
         "currency": "INR",
         "status": "completed",
         "created_at": "2026-12-17T04:00:00+00:00",
         "completed_at": "2026-12-17T04:01:00+00:00"
       }
     ],
     "limit": 20,
     "offset": 0
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 100` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `transactions` (`TRANSACTIONS_COLLECTION`), converts integer paise amounts to 2-decimal INR.

---

## SA-06 — PYQ Question Bank CMS (`GET|POST /questions`, `PUT|DELETE /questions/{id}`, `POST /questions/{id}/publish`, `POST /questions/import-csv`, `GET /pyq-coverage`)

### C-12 — `GET /api/superadmin/questions`
1. **Method + Path + Summary:** `GET /api/superadmin/questions` — List All PYQ Questions with Full Solutions & Metadata (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`examId`, `subjectId`, `search`, `limit`, `offset`). (Filter params `chapter`/`year`/`type`/`published` are absent — drift `D-06`.)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `examId` | query | `Optional[str]` | No | `None` | Case-insensitive match (`"all"` disables filter) |
   | `subjectId` | query | `Optional[str]` | No | `None` | Case-insensitive match (`"all"` disables filter) |
   | `search` | query | `Optional[str]` | No | `None` | Case-insensitive substring match against `statementHtml`, `chapter`, `topic`, or `id` |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "totalCount": 1,
     "limit": 50,
     "offset": 0,
     "questions": [
       {
         "id": "q_mht_cet_2026_ch_6aca",
         "examId": "mht_cet",
         "exam": "MHT-CET",
         "subjectId": "chemistry",
         "subject": "Chemistry",
         "chapterId": "biomolecules",
         "chapter": "Biomolecules",
         "topicId": "amino_acids",
         "topic": "Essential Amino Acids",
         "year": 2026,
         "shift": "Memory-based recall",
         "type": "MCQ",
         "difficulty": "easy",
         "revisionZone": "medium_yield",
         "statementHtml": "Which of the following is an essential amino acid?",
         "options": [
           {"key": "A", "html": "Serine"},
           {"key": "B", "html": "Histidine"},
           {"key": "C", "html": "Tyrosine"},
           {"key": "D", "html": "Glycine"}
         ],
         "correctOption": "B",
         "solutionHtml": "Histidine is an essential amino acid.",
         "contentType": "memory_based",
         "sourceRef": "MHT-CET 2026 Recall",
         "correctMarks": 4,
         "negativeMarks": -1,
         "published": true
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes). Reads `Backend/data/pyq_and_colleges.json` (`pyq_questions`).

---

### C-13 — `POST /api/superadmin/questions`
1. **Method + Path + Summary:** `POST /api/superadmin/questions` — Create New PYQ Question (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Pydantic model `PYQQuestionUpsertRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `id` | body | `Optional[str]` | No | `None` | If omitted, generates `q_{examId}_{year}_{subjectId[:2]}_{uuid4[:4]}`; existing `id` is replaced |
   | `examId` | body | `str` | No | `"jee_main"` | Exam identifier |
   | `exam` | body | `str` | No | `"JEE Main"` | Exam display name |
   | `subjectId` | body | `str` | No | `"physics"` | Subject identifier |
   | `subject` | body | `str` | No | `"Physics"` | Subject display name |
   | `chapterId` | body | `str` | No | `"rotational_motion"` | Chapter identifier |
   | `chapter` | body | `str` | No | `"Rotational Motion"` | Chapter display name |
   | `topicId` | body | `str` | No | `"moment_of_inertia"` | Topic identifier |
   | `topic` | body | `str` | No | `"Moment of Inertia & Rolling Motion"` | Topic display name |
   | `year` | body | `int` | No | `2025` | Exam year |
   | `shift` | body | `str` | No | `"24 Jan Shift 1"` | Shift label |
   | `type` | body | `str` | No | `"MCQ"` | Question type (`MCQ` / `NAT`) |
   | `difficulty` | body | `str` | No | `"medium"` | Difficulty tag |
   | `revisionZone` | body | `str` | No | `"high_yield"` | Revision zone tag |
   | `ncertPages` | body | `str` | No | `"Class 11, pp. 164-170"` | NCERT page reference |
   | `statementHtml` | body | `str` | **Yes** | — | Question HTML statement (unsanitized/uncapped — `D-17`) |
   | `options` | body | `List[Dict[str, str]]` | No | `[]` | Normalized from `{key\|id, html\|textHtml\|text}` to `{key, html}` |
   | `correctOption` | body | `Optional[str]` | No | `"A"` | Correct option key for MCQ |
   | `numericalAnswer` | body | `Optional[float]` | No | `None` | Expected value for NAT |
   | `numericalTolerance` | body | `float` | No | `0.1` | Tolerance for NAT |
   | `contentType` | body | `str` | No | `"practice"` | Coerced to `"practice"` if not in `official\|memory_based\|practice` |
   | `sourceRef` | body | `Optional[str]` | No | `None` | Defaults to `"Manually added via SuperAdmin CMS"` if empty |
   | `published` | body | `bool` | No | `true` | Publication flag |
   | `correctMarks` | body | `int` | No | `4` | Marks for correct answer |
   | `negativeMarks` | body | `int` | No | `-1` | Marks for wrong answer |
   | `solutionHtml` | body | `str` | **Yes** | — | Detailed solution HTML |
   | `commonMistakeType` | body | `str` | No | `"conceptual"` | Mistake classification |

4. **Success Response Schema & Example JSON:** HTTP `201 Created`
   ```json
   {
     "status": true,
     "message": "PYQ Question saved and hot-reloaded",
     "question": {
       "id": "q_jee_main_2025_ph_9f1a",
       "examId": "jee_main",
       "exam": "JEE Main",
       "subjectId": "physics",
       "subject": "Physics",
       "chapterId": "rotational_motion",
       "chapter": "Rotational Motion",
       "topicId": "moment_of_inertia",
       "topic": "Moment of Inertia & Rolling Motion",
       "year": 2025,
       "shift": "24 Jan Shift 1",
       "type": "MCQ",
       "difficulty": "medium",
       "revisionZone": "high_yield",
       "ncertPages": "Class 11, pp. 164-170",
       "statementHtml": "<p>Find the moment of inertia of a uniform disc.</p>",
       "options": [
         {"key": "A", "html": "MR^2 / 2"},
         {"key": "B", "html": "MR^2"}
       ],
       "correctOption": "A",
       "numericalAnswer": null,
       "numericalTolerance": 0.1,
       "contentType": "practice",
       "sourceRef": "Manually added via SuperAdmin CMS",
       "published": true,
       "correctMarks": 4,
       "negativeMarks": -1,
       "solutionHtml": "<p>I = MR^2 / 2 about central perpendicular axis.</p>",
       "commonMistakeType": "conceptual",
       "hasVideoSolution": true,
       "videoContentId": "vdo_q_jee_main_2025_ph_9f1a"
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised (same `id` overwrites) | — | N/A |
   | `422` | Missing `statementHtml` / `solutionHtml` or invalid field types | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Writes `Backend/data/pyq_and_colleges.json` (`pyq_questions`) — **Durable** (file write is non-atomic `open(w)` — `D-18`), hot-reloads CPYQB, Ecosystem, and AI Hub singletons. Audits `CREATE_PYQ` to `audit_events`.

---

### C-14 — `PUT /api/superadmin/questions/{question_id}`
1. **Method + Path + Summary:** `PUT /api/superadmin/questions/{question_id}` — Update Existing PYQ Question (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `question_id` + Pydantic model `PYQQuestionUpsertRequest` (all fields from `C-13`; `{**existing, **request.model_dump()}` merges defaults over omitted fields).

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `question_id` | path | `str` | Yes | — | Must match an existing `id` in `pyq_questions` |
   | `statementHtml` | body | `str` | **Yes** | — | Required by `PYQQuestionUpsertRequest` |
   | `solutionHtml` | body | `str` | **Yes** | — | Required by `PYQQuestionUpsertRequest` |
   | *(other fields)* | body | *(same as C-13)* | No | *(C-13 defaults)* | Omitted optional fields overwrite stored values with model defaults |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "PYQ Question updated",
     "question": {
       "id": "q_jee_main_2025_ph_9f1a",
       "examId": "jee_main",
       "exam": "JEE Main",
       "subjectId": "physics",
       "subject": "Physics",
       "chapterId": "rotational_motion",
       "chapter": "Rotational Motion",
       "topicId": "moment_of_inertia",
       "topic": "Moment of Inertia & Rolling Motion",
       "year": 2025,
       "shift": "24 Jan Shift 1",
       "type": "MCQ",
       "difficulty": "hard",
       "revisionZone": "high_yield",
       "ncertPages": "Class 11, pp. 164-170",
       "statementHtml": "<p>Updated statement.</p>",
       "options": [
         {"key": "A", "html": "MR^2 / 2"},
         {"key": "B", "html": "MR^2"}
       ],
       "correctOption": "A",
       "numericalAnswer": null,
       "numericalTolerance": 0.1,
       "contentType": "official",
       "sourceRef": "JEE Main 2025 Official Key",
       "published": true,
       "correctMarks": 4,
       "negativeMarks": -1,
       "solutionHtml": "<p>Updated solution.</p>",
       "commonMistakeType": "conceptual"
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `question_id` not found | `NOT_FOUND` | `"Question not found: <question_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | Missing `statementHtml` / `solutionHtml` or invalid types | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Writes `Backend/data/pyq_and_colleges.json` (`pyq_questions`) — **Durable** (non-atomic `D-18`), hot-reloads singletons. Audits `UPDATE_PYQ` to `audit_events`.

---

### C-15 — `DELETE /api/superadmin/questions/{question_id}`
1. **Method + Path + Summary:** `DELETE /api/superadmin/questions/{question_id}` — Delete PYQ Question (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `question_id` (no body)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `question_id` | path | `str` | Yes | — | Must match an existing `id` in `pyq_questions` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (returns 200 body rather than 204 — `D-11`).
   ```json
   {
     "status": true,
     "message": "Deleted q_jee_main_2025_ph_9f1a"
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `question_id` not found | `NOT_FOUND` | `"Question not found: <question_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** Hard-deletes item from `Backend/data/pyq_and_colleges.json` (`pyq_questions`) — **Durable** (`D-18`), hot-reloads singletons. Audits `DELETE_PYQ` to `audit_events`.

---

### C-16 — `POST /api/superadmin/questions/{question_id}/publish`
1. **Method + Path + Summary:** `POST /api/superadmin/questions/{question_id}/publish` — Publish or unpublish a PYQ (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `question_id` + Raw JSON `Dict[str, Any]` (no Pydantic model)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `question_id` | path | `str` | Yes | — | Must match an existing `id` in `pyq_questions` |
   | `published` | body | `bool` | No | `true` | Coerced via `bool(request.get("published", True))` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "Question published",
     "published": true
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `question_id` not found | `NOT_FOUND` | `"Question not found: <question_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | Non-object JSON body | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Updates `published` on question in `Backend/data/pyq_and_colleges.json` — **Durable** (`D-18`), hot-reloads singletons. Audits `PUBLISH_PYQ` / `UNPUBLISH_PYQ` to `audit_events`.

---

### C-17 — `POST /api/superadmin/questions/import-csv`
1. **Method + Path + Summary:** `POST /api/superadmin/questions/import-csv` — Bulk import PYQs from CSV text (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Raw JSON `Dict[str, Any]` (no Pydantic model; no dry-run/size-cap/row-cap — `D-19`). Note: CSV rows default `negativeMarks` to `1` if omitted.

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `csv` | body | `str` | Yes | — | Non-empty CSV text with header row; required CSV columns: `examId,subjectId,chapterId,topicId,year,statementHtml,correctOption`; optional: `id,exam,subject,chapter,topic,shift,type,difficulty,revisionZone,optionA..optionD,solutionHtml,contentType,sourceRef,correctMarks,negativeMarks` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (`errors` capped at first 10 entries).
   ```json
   {
     "status": true,
     "imported": 12,
     "skipped": 1,
     "errors": [
       "row 5: invalid literal for int() with base 10: 'abc'"
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `400` | Missing or whitespace-only `csv` text | `VALIDATION_ERROR` | `"No CSV content provided."` |
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised (duplicate IDs are skipped) | — | N/A |
   | `422` | Non-object JSON body | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Appends rows to `Backend/data/pyq_and_colleges.json` (`pyq_questions`) and hot-reloads singletons when `imported > 0` — **Durable** (`D-18`). Audits `IMPORT_PYQ_CSV` to `audit_events`.

---

### C-18 — `GET /api/superadmin/pyq-coverage`
1. **Method + Path + Summary:** `GET /api/superadmin/pyq-coverage` — PYQ bank coverage & data-quality report (`SA-06`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "totalQuestions": 240,
     "exams": [
       {
         "examId": "jee_main",
         "total": 150,
         "byYear": {"2024": 70, "2025": 80},
         "bySubject": {"Physics": 50, "Chemistry": 50, "Mathematics": 50},
         "chapterCount": 18,
         "chapters": {"Rotational Motion": 12, "Electrostatics": 10}
       }
     ],
     "contentTypes": {
       "official": 90,
       "memory_based": 60,
       "practice": 90
     },
     "pendingVerification": 60,
     "officialVerified": 90,
     "dataQuality": {
       "missingExplanation": ["q_jee_main_2024_ph_0012"],
       "missingAnswerKey": [],
       "missingSourceRef": [],
       "unpublished": ["q_jee_main_2025_ch_0099"]
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Computed per request from `Backend/data/pyq_and_colleges.json` (`pyq_questions`).

---

## SA-07 — PYQ Issue Reports (`GET /pyq-reports`, `POST /pyq-reports/{id}/resolve`)

### C-19 — `GET /api/superadmin/pyq-reports`
1. **Method + Path + Summary:** `GET /api/superadmin/pyq-reports` — List student PYQ reports (`SA-07`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameter `status` (`status_filter` alias)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `status` | query | `Optional[str]` | No | `None` | Filter by `open`, `resolved`, `rejected`, or `"all"` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (up to 200 Firestore docs merged & deduplicated with legacy in-memory reports).
   ```json
   {
     "status": true,
     "totalCount": 1,
     "reports": [
       {
         "report_id": "rep_a1b2c3d4",
         "question_id": "q_mht_cet_2026_ch_6aca",
         "student_id": "child_demo_aarav",
         "reason": "wrong_answer_key",
         "note": "Option B should be marked correct.",
         "status": "open",
         "created_at": "2026-12-17T04:15:00+00:00"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `pyq_reports` (limit 200, durable) merged with legacy `_CPYQB_STATE["pyq_reports"]` (volatile).

---

### C-20 — `POST /api/superadmin/pyq-reports/{report_id}/resolve`
1. **Method + Path + Summary:** `POST /api/superadmin/pyq-reports/{report_id}/resolve` — Resolve or reject a student PYQ issue report (`SA-07`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `report_id` + Raw JSON `dict` (no Pydantic model)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `report_id` | path | `str` | Yes | — | Must exist in Firestore `pyq_reports` or legacy `_CPYQB_STATE["pyq_reports"]` |
   | `status` | body | `str` | Yes | — | Case-insensitive; must be `"resolved"` or `"rejected"` |
   | `note` | body | `Optional[str]` | Conditional | `""` | Non-empty string **required** when `status == "resolved"` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "Report resolved",
     "report_id": "rep_a1b2c3d4",
     "resolution_note": "Verified against official NTA key; answer updated to B.",
     "resolved_by": "admin@eklavya.ai",
     "resolved_at": "2026-12-17T05:00:00+00:00",
     "updated_at": "2026-12-17T05:00:00+00:00"
   }
   ```
   *(Note: in Python dict unpacking `{..., **resolution}`, `"status"` inside `resolution` (`"resolved"`/`"rejected"`) overwrites the leading `"status": true` key in the serialized JSON response; `status` in the JSON payload is `"resolved"` or `"rejected"`.)*
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `report_id` not found in Firestore or memory | `NOT_FOUND` | `"Report not found: <report_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | `status` not in `resolved\|rejected`, or `status=="resolved"` with empty `note` | `VALIDATION_ERROR` | `"status must be 'resolved' or 'rejected'"` / `"A resolution note is required..."` |

6. **Data Source & Durability:** Updates Firestore `pyq_reports/{report_id}` (or writes a standalone Firestore resolution doc if originally in legacy `_CPYQB_STATE["pyq_reports"]`) — **Durable**. Audits `RESOLVE_PYQ_REPORT` to `audit_events`.

---

## SA-08 — PYQ Source Documents (`POST /pyq-documents`, `POST /pyq-documents/upload`, `GET /pyq-documents`)

### C-21 — `POST /api/superadmin/pyq-documents`
1. **Method + Path + Summary:** `POST /api/superadmin/pyq-documents` — Upload an official PYQ paper PDF (legacy stub redirecting to `/upload`) (`SA-08`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (placeholder stub — any request body is ignored; drift `D-16`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | Stub route; clients must use `POST /api/superadmin/pyq-documents/upload` |

4. **Success Response Schema & Example JSON:** *None* — endpoint unconditionally raises `400` after AuthN passes (`D-16`). Placeholder schema if ever enabled would mirror `C-22`, currently:
   ```json
   {
     "error": {
       "code": "VALIDATION_ERROR",
       "message": "Use POST /api/superadmin/pyq-documents/upload with multipart form data.",
       "details": {},
       "request_id": "req_01abc..."
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `400` | Always raised when authenticated | `VALIDATION_ERROR` | `"Use POST /api/superadmin/pyq-documents/upload with multipart form data."` |
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **None** (no reads or writes).

---

### C-22 — `POST /api/superadmin/pyq-documents/upload`
1. **Method + Path + Summary:** `POST /api/superadmin/pyq-documents/upload` — Upload official PYQ paper PDF (`SA-08`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Multipart form (`multipart/form-data`; note size checked post-read, no `%PDF` magic-byte check, oversize returns `400` not `413` — `D-12`).

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `file` | form-file | `UploadFile` | Yes | — | Filename must end with `.pdf` (case-insensitive); max `25 * 1024 * 1024` bytes (25 MB) |
   | `examId` | form | `str` | No | `"jee_main"` | Target exam identifier |
   | `year` | form | `int` | No | `2024` | Paper year |
   | `sourceRef` | form | `str` | No | `""` | Source citation; defaults to `"Uploaded by SuperAdmin (<safe_name>)"` if empty |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "PYQ paper stored as source reference",
     "document": {
       "document_id": "pyqdoc_1a2b3c4d",
       "filename": "jee_main_2024_jan27_s1.pdf",
       "examId": "jee_main",
       "year": 2024,
       "sourceRef": "NTA Official Shift 1 Paper",
       "size_bytes": 1048576,
       "uploaded_at": "2026-12-17T05:00:00+00:00",
       "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official."
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `400` | Filename does not end with `.pdf` or size > 25 MB | `VALIDATION_ERROR` | `"Only PDF files are accepted."` / `"PDF too large (max 25 MB)."` |
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Missing `file` part or non-integer `year` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Writes PDF bytes to `Backend/local_data/uploads/pyq/{doc_id}_{safe_name}` and metadata to Firestore `pyq_documents/{doc_id}` — **Durable**. Audits `UPLOAD_PYQ_DOC` to `audit_events`.

---

### C-23 — `GET /api/superadmin/pyq-documents`
1. **Method + Path + Summary:** `GET /api/superadmin/pyq-documents` — List uploaded PYQ source papers (`SA-08`, Phase 05)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "totalCount": 1,
     "documents": [
       {
         "document_id": "pyqdoc_1a2b3c4d",
         "filename": "jee_main_2024_jan27_s1.pdf",
         "examId": "jee_main",
         "year": 2024,
         "sourceRef": "NTA Official Shift 1 Paper",
         "size_bytes": 1048576,
         "uploaded_at": "2026-12-17T05:00:00+00:00",
         "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official."
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads Firestore `pyq_documents` (limit 200).

---

## SA-09 — Flashcard Decks CMS (`GET|POST /flashcards`, `DELETE /flashcards/{card_id}`)

### C-24 — `GET /api/superadmin/flashcards`
1. **Method + Path + Summary:** `GET /api/superadmin/flashcards` — List All Curated & Syllabus Revision Flashcards (`SA-09`, Phase 06)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no filters/pagination — drift `D-06`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "totalCount": 1,
     "cards": [
       {
         "cardId": "gauss_law",
         "subjectId": "physics",
         "chapterId": "electrostatics",
         "chapterName": "Electrostatics",
         "topicName": "Electric Flux & Gauss's Law",
         "title": "Gauss's Law & Electric Flux",
         "frontText": "What is the net electric flux through any closed Gaussian surface?",
         "backFormulaHtml": "<p>$$\\oint \\vec{E} \\cdot d\\vec{A} = \\frac{q_{\\text{enclosed}}}{\\varepsilon_0}$$</p>",
         "keyTakeaways": [
           "Net flux is independent of the shape or size of the closed Gaussian surface."
         ]
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads `get_ecosystem_service().cards` (merges `CURATED_FLASHCARDS`, syllabus-derived cards, and Firestore `curated_flashcards` overrides).

---

### C-25 — `POST /api/superadmin/flashcards`
1. **Method + Path + Summary:** `POST /api/superadmin/flashcards` — Create New Revision Flashcard (`SA-09`, Phase 06)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Pydantic model `FlashCardCreateRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `cardId` | body | `Optional[str]` | No | `None` | Generates `rfc_custom_{uuid4[:6]}` if omitted |
   | `subjectId` | body | `str` | No | `"physics"` | Lowercased on store |
   | `chapterId` | body | `str` | No | `"electrostatics"` | Lowercased with spaces replaced by `_` |
   | `chapterName` | body | `str` | No | `"Electrostatics"` | Chapter display name |
   | `topicName` | body | `str` | No | `"Gauss's Law"` | Topic display name |
   | `title` | body | `str` | **Yes** | — | Card title |
   | `frontText` | body | `str` | **Yes** | — | Prompt / question side |
   | `backFormulaHtml` | body | `str` | **Yes** | — | Formula / answer HTML side |
   | `keyTakeaways` | body | `List[str]` | No | `[]` | Bullet takeaways |

4. **Success Response Schema & Example JSON:** HTTP `201 Created`
   ```json
   {
     "status": true,
     "message": "Flashcard added to RFC deck",
     "card": {
       "cardId": "rfc_custom_1a2b3c",
       "subjectId": "physics",
       "chapterId": "electrostatics",
       "chapterName": "Electrostatics",
       "topicName": "Gauss's Law",
       "title": "Spherical Shell Field",
       "frontText": "What is the electric field inside a uniformly charged thin spherical shell?",
       "backFormulaHtml": "<p>$$E_{\\text{inside}} = 0$$</p>",
       "keyTakeaways": ["Enclosed charge is zero for r < R."]
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Missing `title`, `frontText`, or `backFormulaHtml` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Prepends to in-memory `CURATED_FLASHCARDS`, reloads Ecosystem service, and writes Firestore `curated_flashcards/{cid}` (`deleted: false`, best-effort durable per `GAP-027`) — **Hybrid (Durable with best-effort Firestore write)**. Audits `CREATE_FLASHCARD` to `audit_events`.

---

### C-26 — `DELETE /api/superadmin/flashcards/{card_id}`
1. **Method + Path + Summary:** `DELETE /api/superadmin/flashcards/{card_id}` — Delete Revision Flashcard (`SA-09`, Phase 06)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `card_id` (no body)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `card_id` | path | `str` | Yes | — | Flashcard ID (missing ID does not return 404 — `D-11`) |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "Deleted flashcard rfc_custom_1a2b3c"
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised (idempotent delete — `D-11`) | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** Removes from `CURATED_FLASHCARDS` & Ecosystem cache and writes tombstone `{cardId, deleted: true, updated_at}` to Firestore `curated_flashcards/{card_id}` (best-effort durable per `GAP-027`) — **Hybrid**. Audits `DELETE_FLASHCARD` to `audit_events`.

---

## SA-10 — College Cutoff Matrix (`GET /colleges`, `PUT /colleges/{college_id}`)

### C-27 — `GET /api/superadmin/colleges`
1. **Method + Path + Summary:** `GET /api/superadmin/colleges` — List All Colleges & Branch Cutoffs (`SA-10`, Phase 06)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no filters/pagination — drift `D-06`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "totalCount": 1,
     "colleges": [
       {
         "id": "iit_bombay",
         "name": "Indian Institute of Technology Bombay",
         "exam": "jee_advanced",
         "nirfRank": 3,
         "state": "Maharashtra",
         "city": "Mumbai",
         "branches": [
           {
             "branchCode": "CSE",
             "branchName": "Computer Science and Engineering",
             "seats": 120,
             "cutoffs": {
               "2025": {
                 "General": 68,
                 "OBC-NCL": 145,
                 "SC": 890,
                 "ST": 420,
                 "EWS": 210
               }
             }
           }
         ]
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads `Backend/data/pyq_and_colleges.json` (`colleges`).

---

### C-28 — `PUT /api/superadmin/colleges/{college_id}`
1. **Method + Path + Summary:** `PUT /api/superadmin/colleges/{college_id}` — Update College Branch Cutoff Ranks (`SA-10`, Phase 06)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Path parameter `college_id` + Pydantic model `CollegeCutoffUpdateRequest` (`application/json`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `college_id` | path | `str` | Yes | — | Must match an existing `id` in `colleges` |
   | `branchCode` | body | `str` | **Yes** | — | Matched case-insensitively (`upper()`); unknown branch silently no-ops (`D-20`) |
   | `year` | body | `str` | No | `"2025"` | Cutoff year key |
   | `cutoffs` | body | `Dict[str, int]` | **Yes** | — | Category → closing rank mapping (e.g., `General`, `OBC-NCL`, `SC`, `ST`, `EWS`) |
   | `seats` | body | `Optional[int]` | No | `None` | Updates `br["seats"]` when provided |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "College cutoffs updated",
     "college": {
       "id": "iit_bombay",
       "name": "Indian Institute of Technology Bombay",
       "exam": "jee_advanced",
       "nirfRank": 3,
       "state": "Maharashtra",
       "city": "Mumbai",
       "branches": [
         {
           "branchCode": "CSE",
           "branchName": "Computer Science and Engineering",
           "seats": 125,
           "cutoffs": {
             "2025": {
               "General": 65,
               "OBC-NCL": 140,
               "SC": 880,
               "ST": 410,
               "EWS": 205
             }
           }
         }
       ]
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | `college_id` not found | `NOT_FOUND` | `"College not found: <college_id>"` |
   | `409` | Not raised | — | N/A |
   | `422` | Missing `branchCode`/`cutoffs` or non-int cutoff values | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** Updates `Backend/data/pyq_and_colleges.json` (`colleges`) — **Durable** (`D-18`), hot-reloads singletons. Audits `UPDATE_CUTOFFS` to `audit_events`.

---

## SA-11 — Assessments Monitoring (`GET /assessments`)

### C-29 — `GET /api/superadmin/assessments`
1. **Method + Path + Summary:** `GET /api/superadmin/assessments` — List All Custom Tests & Homework Assignments (`SA-11`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no pagination — drift `D-07` / `H-7`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "custom_tests": [
       {
         "testId": "ctg_1a2b3c4d",
         "studentId": "child_demo_aarav",
         "title": "Physics Rotational & Electrostatics Sprint",
         "examId": "jee_main",
         "durationMinutes": 45,
         "totalQuestions": 15,
         "totalMarks": 60,
         "questionIds": ["q_jee_main_2025_ph_9f1a"],
         "createdAt": "2026-12-17T04:10:00+00:00"
       }
     ],
     "custom_attempts": [
       {
         "attemptId": "att_1a2b3c4d",
         "testId": "ctg_1a2b3c4d",
         "studentId": "child_demo_aarav",
         "score": 48,
         "submittedAt": "2026-12-17T04:40:00+00:00"
       }
     ],
     "assignments": [
       {
         "assignmentId": "asg_1a2b3c4d",
         "creatorId": "parent_demo_eklavya",
         "title": "Weekend Mechanics Practice",
         "subjectId": "physics",
         "questionIds": ["q_jee_main_2025_ph_9f1a"],
         "dueDate": "2026-12-20T18:00:00+00:00",
         "timeLimitMinutes": 30,
         "joinCode": "EKL901",
         "shareUrl": "/assignments/EKL901",
         "submissions": [],
         "createdAt": "2026-12-17T04:05:00+00:00"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads in-memory `_CPYQB_STATE["custom_tests"]`, `_CPYQB_STATE["custom_attempts"]` (excluding `by_test_*` index keys), and `_ECOSYSTEM_STATE["assignments"]` — **Mixed durability** (process memory backed by write-through to Firestore `custom_tests`, `custom_attempts`, `assignments` on creation).

---

## SA-13 & SA-14 — AI Guardrails, System Config & Audit Logs (`GET|PUT /system-config`)

### C-30 — `GET /api/superadmin/system-config`
1. **Method + Path + Summary:** `GET /api/superadmin/system-config` — Get System Governance Config, SOUL Prompt & Audit Logs (`SA-13`, `SA-14`, Phase 02/08)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (returns up to 200 durable `audit_events` sorted newest-first, or `_SUPERADMIN_STATE["audit_logs"]` labeled `storage: "memory_fallback"` when Firestore yields none).
   ```json
   {
     "status": true,
     "config": {
       "free_daily_chat_cap": 5,
       "premium_daily_chat_cap": 50,
       "mastery_threshold_pct": 70.0,
       "passes_for_mastery": 2,
       "failures_for_concept_wall": 3,
       "rate_limit_per_minute": 200,
       "maintenance_mode": false,
       "gemini_model": "gemini-2.5-flash-lite"
     },
     "soul_prompt": "You are Hermes, the 1-to-1 Socratic AI Mentor for JEE & NEET...",
     "audit_logs": [
       {
         "event_id": "fs_doc_001",
         "id": "aud_1a2b3c4d",
         "timestamp": "2026-12-17T04:55:00+00:00",
         "actor": "admin@eklavya.ai",
         "action": "UPDATE_SYSTEM_CONFIG",
         "detail": "Updated system parameters: {'free_daily_chat_cap': 5}",
         "outcome": "success"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Reads `_SUPERADMIN_STATE["config"]` (hydrated from Firestore `system_config/global` at boot), `SOUL_PROMPT` constant (`Backend/services/hermes_agent_service.py`), and Firestore `audit_events` (durable; memory fallback if empty/unavailable) — **Mixed durability**.

---

### C-31 — `PUT /api/superadmin/system-config`
1. **Method + Path + Summary:** `PUT /api/superadmin/system-config` — Update System Governance Config (`SA-13`, Phase 08)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Pydantic model `SystemConfigUpdateRequest` (`application/json`). *(Note: `bounds` in handler also lists `passes_for_mastery` 1–10 and `failures_for_concept_wall` 1–10, though the Pydantic model currently exposes only the 5 fields below; no optimistic concurrency token — `D-09`.)*

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `free_daily_chat_cap` | body | `Optional[int]` | No | `None` | `1 <= value <= 100` |
   | `premium_daily_chat_cap` | body | `Optional[int]` | No | `None` | `1 <= value <= 500` |
   | `mastery_threshold_pct` | body | `Optional[float]` | No | `None` | `0.0 <= value <= 100.0` |
   | `rate_limit_per_minute` | body | `Optional[int]` | No | `None` | `10 <= value <= 10000` |
   | `maintenance_mode` | body | `Optional[bool]` | No | `None` | Boolean flag |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "message": "System configuration updated",
     "config": {
       "free_daily_chat_cap": 8,
       "premium_daily_chat_cap": 60,
       "mastery_threshold_pct": 75.0,
       "passes_for_mastery": 2,
       "failures_for_concept_wall": 3,
       "rate_limit_per_minute": 300,
       "maintenance_mode": false,
       "gemini_model": "gemini-2.5-flash-lite"
     }
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Parameter outside allowed bounds or invalid type | `VALIDATION_ERROR` | `"<key> must be between <lo> and <hi>"` |

6. **Data Source & Durability:** Updates `_SUPERADMIN_STATE["config"]` and writes Firestore `system_config/global` (`config`, `updated_at`) — **Durable** (best-effort; runtime enforcement wiring across Hermes/rate-limiter/maintenance is Phase 08 `GAP-026` / `H-8`). Audits `UPDATE_SYSTEM_CONFIG` to `audit_events`.

---

## SA-12 — Live Monitoring (`GET /tests`, `GET /submissions`, `GET /analytics`, `GET /schedules`, `GET /workflow-stats`)

### C-32 — `GET /api/superadmin/tests`
1. **Method + Path + Summary:** `GET /api/superadmin/tests` — List All Student Diagnostic Tests & Configurations (`SA-12`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`status`, `exam_type`, `limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `status` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `exam_type` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total": 1,
     "limit": 50,
     "offset": 0,
     "tests": [
       {
         "test_id": "diag_test_001",
         "student_id": "child_demo_aarav",
         "exam_type": "JEE_MAIN",
         "status": "generated",
         "total_questions": 30,
         "created_at": "2026-12-17T04:00:00+00:00"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes; side-effect free per `GAP-054`). Reads Firestore `diagnostic_tests`.

---

### C-33 — `GET /api/superadmin/submissions`
1. **Method + Path + Summary:** `GET /api/superadmin/submissions` — List All Diagnostic Test Submissions (`SA-12`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`exam_type`, `limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `exam_type` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total": 1,
     "limit": 50,
     "offset": 0,
     "submissions": [
       {
         "test_id": "diag_test_001",
         "student_id": "child_demo_aarav",
         "exam_type": "JEE_MAIN",
         "score": 84,
         "max_score": 120,
         "submission_time": "2026-12-17T04:45:00+00:00"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes; `GAP-054`). Reads Firestore `test_submissions`.

---

### C-34 — `GET /api/superadmin/analytics`
1. **Method + Path + Summary:** `GET /api/superadmin/analytics` — List AI Diagnostic Analysis Reports (`SA-12`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`exam_type`, `limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `exam_type` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total": 1,
     "limit": 50,
     "offset": 0,
     "reports": [
       {
         "analytics_id": "an_001",
         "test_id": "diag_test_001",
         "student_id": "child_demo_aarav",
         "exam_type": "JEE_MAIN",
         "weak_topics": ["Rotational Motion"],
         "generated_at": "2026-12-17T04:46:00+00:00"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes; `GAP-054`). Reads Firestore `analytics_reports`.

---

### C-35 — `GET /api/superadmin/schedules`
1. **Method + Path + Summary:** `GET /api/superadmin/schedules` — List Personalized Study Schedules (`SA-12`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** Query parameters (`status`, `exam_type`, `limit`, `offset`)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | `status` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `exam_type` | query | `Optional[str]` | No | `None` | Exact match (`"all"` disables filter) |
   | `limit` | query | `int` | No | `50` | `1 <= limit <= 200` |
   | `offset` | query | `int` | No | `0` | `offset >= 0` |

4. **Success Response Schema & Example JSON:** HTTP `200 OK`
   ```json
   {
     "status": true,
     "total": 1,
     "limit": 50,
     "offset": 0,
     "schedules": [
       {
         "schedule_id": "sched_001",
         "student_id": "child_demo_aarav",
         "exam_type": "JEE_MAIN",
         "status": "active",
         "start_date": "2026-12-17",
         "end_date": "2027-01-17"
       }
     ]
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | `limit < 1` or `limit > 200` or `offset < 0` | `VALIDATION_ERROR` | `"The request failed validation."` |

6. **Data Source & Durability:** **Read-only** (no writes; `GAP-054`). Reads Firestore `schedules`.

---

### C-36 — `GET /api/superadmin/workflow-stats`
1. **Method + Path + Summary:** `GET /api/superadmin/workflow-stats` — Get Pipeline Workflow Stats (`SA-12`, Phase 07)
2. **AuthN:** `Bearer <superadmin JWT>` required (`401` without/invalid/revoked token; `403` with any non-superadmin role).
3. **Request Schema:** `None` (no query, path, or body parameters)

   | Field | Location | Type | Required | Default | Constraints |
   |---|---|---|---|---|---|
   | — | — | — | — | — | No parameters |

4. **Success Response Schema & Example JSON:** HTTP `200 OK` (`pipeline_lag_seconds` is `null` because latency is not yet instrumented per `GAP-054`).
   ```json
   {
     "status": true,
     "tests_by_status": {
       "generated": 5,
       "completed": 3
     },
     "submissions_24h": 2,
     "pipeline_lag_seconds": null
   }
   ```
5. **Error Table:** Envelope `{"error": {"code", "message", "details", "request_id"}}`

   | Status | Condition | `error.code` | Message / Notes |
   |---|---|---|---|
   | `401` | Missing/malformed header, expired/invalid JWT, or revoked session | `VALIDATION_ERROR` | Auth middleware rejection |
   | `403` | Non-superadmin JWT | `VALIDATION_ERROR` | `"SuperAdmin privileges required"` |
   | `404` | Not raised | — | N/A |
   | `409` | Not raised | — | N/A |
   | `422` | Not raised | — | N/A |

6. **Data Source & Durability:** **Read-only** (no writes). Aggregates Firestore `diagnostic_tests` (`status` counts) and `test_submissions` (`submission_time >= now - 24h`) per request.

---

## Drift Register (Contract-vs-Code)

| # | Drift | Where | Owner |
|---|---|---|---|
| D-06 | Missing filters: `/users` lacks `q`/`role`/`plan`; `/questions` lacks `chapter`/`year`/`type`/`published`; `/flashcards` & `/colleges` lack filters+pagination | C-06, C-12, C-24, C-27 | Phase 04–06 |
| D-07 | `/assessments` unpaginated (H-7) | C-29 | Phase 07 |
| D-08 | `users/action`: no idempotency-key, no reason; `award_xp` also writes volatile weekly points | C-07 | Phase 04 |
| D-09 | `system-config`: full SOUL prompt unguarded; no optimistic concurrency; `passes_for_mastery`/`failures_for_concept_wall` checked in `bounds` but omitted from `SystemConfigUpdateRequest`; enforcement gap `GAP-026` | C-30, C-31 | Phase 08 |
| D-10 | In-router `HTTPException`s map to code `VALIDATION_ERROR` (`400`/`401`/`403`/`422`); only `404` maps to `NOT_FOUND` — envelope codes are coarser than `core/errors.py` classes | All | Phase 02 |
| D-11 | `DELETE`s return `200` bodies (not `204`); flashcard delete lacks `404` | C-15, C-26 | Phase 05–06 (contract adopts `200`) |
| D-12 | Upload: no `%PDF` magic-byte check; size checked post-read; `400` instead of `413` | C-22 | Phase 05 |
| D-13 | Login response lacks `expires_in` (24 h TTL) | C-01 | Phase 02 (spec adopts actual shape) |
| D-16 | `POST /pyq-documents` is a `400` stub | C-21 | Phase 05 |
| D-17 | Question upsert: no HTML size caps or sanitizer | C-13, C-14 | Phase 05 |
| D-18 | Dataset writes are non-atomic (direct `open(w)`) | C-13…C-17, C-28 | Phase 05–06 |
| D-19 | CSV import: no dry-run/row-cap/byte-cap; `negativeMarks` defaults to `1` vs `-1` in `PYQQuestionUpsertRequest` | C-17 | Phase 05 |
| D-20 | College `PUT` silently ignores unknown branch codes | C-28 | Phase 06 |
| D-21 | `endpoints.md` lacks `§"SuperAdmin"` tables; live router source is the contract source of record | All | Phase 01 |

*Reference: D-01…D-04 live in `spec.md` §4 (D-01 `demo-session` unauthenticated, D-02 stale `openapi.json`, D-03 24 h TTL, D-04 login rate limit).*
