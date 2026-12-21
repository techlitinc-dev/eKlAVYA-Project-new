# ADM-03 — User Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-03` |
| **Module Name** | User Management (Parent & Student Directory, Search/Pagination, Detail Drawers & Administrative Actions) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P1** (**Severe N+1² Firestore read amplification** — `/users` calls `get_progress(cid)` per student, which reads state **per in-scope micro-topic** (~20,000 reads per 50-student page) `ADM03-GAP-01`; **broken pagination/search beyond first 50 users** `ADM03-GAP-02`; **`grant_premium` records fake ₹7,999 paid + `auto_renew:true` without checking user existence** `ADM03-GAP-03`; **unbounded/non-atomic `award_xp` seeded with fake `640` league points** `ADM03-GAP-04`) |
| **Dependencies** | `ADM-00`, `ADM-01` (`01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md`), `ADM-02` (`02_SUPERADMIN_DASHBOARD.md` — Concept Wall deep links), `ADM-04` (`04_STUDENT_MANAGEMENT.md`), `ADM-05` (`05_PARENT_MANAGEMENT.md`), `ADM-08` (`08_SUBSCRIPTION_MONITORING.md`), `ADM-09` (`09_PAYMENT_AND_REVENUE_ANALYTICS.md`), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md`), `STU-16` (`STU16-GAP-08` N+1 `micro_states`), `STU-14` (`STU14-GAP-02` fake `640` seeds), `STU-18` (`STU18-GAP-04` history/auto-renew) |
| **Current implementation status** | **Backend:** `GET /api/superadmin/users` (`superadmin_router.py:884-962`) and `POST /users/action` (`:966-1073`, 6 actions) are implemented and audited, **but suffer N+1² reads, independent parent/student pagination, fabricated `640`/`grade=12`/`JEE_MAIN` defaults, orphan-target grants, fake `amount_paid`/`auto_renew` on admin grants, unbounded XP, and a UTC-vs-local `reset_chat_cap` date bug** (`ADM03-GAP-01`–`06`) · **Web:** `SuperAdminUsers.tsx` renders role filter, client-side search, tables, detail drawers, and `ConfirmDialog` (with typed-ID confirmation for destructive actions), **but fetches only the first 50 rows with no pagination controls, uses native `prompt()` for XP, has non-focus-trapped drawers, and uses dark `slate-900/950` styling** (`ADM03-GAP-02`/`07`) · **Flutter:** **Not implemented** (`ADM03-GAP-08`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:275-282`, `:884-1074`), `Backend/services/micro_topic_service.py` (`:237-256`), `Backend/services/hermes_agent_service.py` (`:223-230`, `:326-330`), `Backend/services/hermes_gamification_service.py` (`:41-46`, `:140-150`), `Frontend_Website/src/superadmin/pages/SuperAdminUsers.tsx` (full, 687 lines), `Frontend_Website/src/superadmin/{api.ts,types.ts,localAudit.ts}` (`:69-80`, `:59-112`), `Frontend_Website/src/components/glass/{DataTable,FilterBar,ConfirmDialog}.tsx`, `Backend/tests/{test_phase4_superadmin,test_superadmin_security}.py` |

---

## B. Module Purpose

User Management lets a SuperAdmin locate any Parent or Student account and perform supported support/governance interventions safely:

1. **Directory & lookup:** Browse, filter by role, search by name/email/username/ID, and paginate through **all** registered parents and students.
2. **Account inspection:** View profile details, linked family (`parent_id`), exam scope, micro-topic progress, Concept Wall locks, and gamification state.
3. **Subscription intervention:** Grant or revoke Premium access (with honest audit classification as an admin grant, never fake paid revenue).
4. **Learning support:** Unlock or trigger Concept Walls, award bounded XP adjustments, and reset a student's daily Hermes chat cap (using the same date bucket Hermes reads).
5. **Account safety (gap):** Suspend/reactivate compromised accounts and revoke active sessions (currently **not implemented** in backend).

**Expected outcome:** An operator can find **any** user regardless of directory size, inspect real (non-fabricated) telemetry without timing out the API, and execute confirmed, validated, audited admin actions from Web or Flutter.

---

## C. Existing Application Analysis

### C.1 Backend Directory Endpoint (`GET /api/superadmin/users`, `superadmin_router.py:884-962`)

- **Query params:** `limit` (default `50`, `ge=1, le=200`), `offset` (default `0`, `ge=0`). **No server-side `role`, `search`, `exam`, or `plan` filter.**
- **Read amplification (`ADM03-GAP-01` — P1):**
  1. Streams **all** `subscriptions` into `subs_by_parent` (`:895-897`), **all** `parents` (`:898`), and **all** `children` (`:917`) — unpaginated at the database level.
  2. For **each** student in the full `children` stream (before slicing the page!), performs:
     - `db.collection("hermes_gamification").document(cid).get()` (`:920`).
     - `topic_svc.get_progress(cid)` (`:923`) → `MicroTopicService.get_progress` (`micro_topic_service.py:237-256`) loops over **every in-scope micro-topic** and calls `self.get_student_state(child_id, t["micro_topic_id"])` (`:242`) — **one Firestore document read per topic** (`STU16-GAP-08`).
     - For 50 students × ~400 in-scope topics, a single `/users` request can issue **~20,000+ sequential Firestore reads** inside `async def`.
- **Fabricated defaults & silent error masking (`ADM03-GAP-06` — P2):**
  - `weekly_league_points`: `_ECOSYSTEM_STATE["weekly_points"].get(cid, 640)` (`:949`) — **hardcoded `640`** default (worker-local memory).
  - On `get_progress` exception (`:928-932`): silently substitutes `completion_pct = 0.0`, `counts = {0,0,0}`, and **`exam_scope = ["JEE_MAIN"]`** (even for NEET/MHT-CET students).
  - Missing profile fields default to `"Parent"` / `"Student"`, `grade: 12`, `age: 17` (`:905, 938-941`).
- **Pagination contract (`:953-961`):**
  - Returns `{ status: true, total_parents, total_students, parents: [...page items], students: [...page items], parents_page: { items, total, limit, offset }, students_page: { items, total, limit, offset } }`.
  - `parents` and `students` are sliced with the **same** `limit`/`offset`, so paging is only coherent when viewing a single role segment at a time.

### C.2 Backend Admin Actions (`POST /api/superadmin/users/action`, `superadmin_router.py:966-1073`)

Request model (`UserAdminActionRequest`, `:275-282`): `{ action: str, target_id: str, value?: Any }`. Every successful branch calls `_log_audit(...)` with the verified admin email.

| Action | Lines | Actual Behavior | Confirmed Defects |
|---|---|---|---|
| `grant_premium` | `:975-994` | `subscriptions/{tid}.set(..., merge=True)` with `plan_id: "premium_yearly"`, `status: "active"`, `start_date: now`, `end_date: now + 365d`, **`auto_renew: True`**, **`amount_paid: 799900`** | **No existence check on `tid`** (typo creates orphan sub); hardcodes old `799900` paise ignoring `plan_overrides`; **records ₹7,999 as paid revenue without payment** (inflates `/overview` revenue `ADM02-GAP-03`); **`auto_renew: True`** contradicts one-time Orders (`STU18-GAP-04`); **skips `subscriptions/{tid}/history`**; no plan/duration choice (`ADM03-GAP-03`) |
| `revoke_premium` | `:996-1017` | Overwrites `subscriptions/{tid}` with full `SubscriptionDetails`-shaped Free doc (`status: "cancelled"`, `amount_paid: 0`, `end_date: now`) | No existence check on `tid`; overwrites `amount_paid` on current doc; skips `history` subcollection (`ADM03-GAP-03`) |
| `unlock_concept_wall` | `:1019-1033` | Streams `micro_states/{tid}/topics.where("wall_locked","==",True)` → updates each `{wall_locked: False, consecutive_failures: 0, updated_at}` | Unlocks **all** walls at once (no per-topic option); no student existence check; non-transactional loop (`ADM03-GAP-03`) |
| `trigger_concept_wall` | `:1035-1053` | Picks `request.value` or `in_scope[0]` → sets `micro_states/{tid}/topics/{mt_id}` `{state: "LEARNING", consecutive_passes: 0, consecutive_failures: 3, wall_locked: True}` | **Caller-supplied `value` (`mt_id`) is never validated** against `micro_topics` or student scope (`:1041`); hardcodes `3` failures instead of config (`ADM00-GAP-02`); only single topic (`ADM03-GAP-03`) |
| `award_xp` | `:1055-1063` | `pts = int(request.value or 100)` → reads `hermes_gamification/{tid}.xp` → `set({xp: cur_xp + pts}, merge=True)` → increments `_ECOSYSTEM_STATE["weekly_points"][tid]` | **No bounds check** (negative/zero/`10^18` XP accepted); non-numeric `value` raises unhandled `ValueError` → **`500`** instead of `422`; **non-atomic** read-modify-write; weekly points start from **fake `640`** in **worker-local memory** (`ADM03-GAP-04`) |
| `reset_chat_cap` | `:1065-1071` | `hermes_usage/{tid}_{today}.set({"chat_turns": 0}, merge=True)` | Uses naive **server-local** `datetime.now()` (`:1066`), while Hermes reads **UTC** `datetime.now(timezone.utc)` (`hermes_agent_service.py:327-329`) — on an IST host, between **00:00–05:30 IST** it resets tomorrow's UTC bucket and leaves today's cap unchanged (`ADM03-GAP-05`) |
| *(Unsupported)* | `:1073` | Any other action → `400 "Unsupported action: ..."` | **No `suspend_user`, `activate_user`, `revoke_sessions`, `delete_user`, or `reset_credentials` action exists** (`ADM03-GAP-05`) |

### C.3 Web User Management (`SuperAdminUsers.tsx`)

- **Fetch & pagination bug (`ADM03-GAP-02` — P1):**
  - `getUsers()` (`api.ts:70-73`) calls `GET /api/superadmin/users` **without `limit`/`offset`** → always receives page 1 (`50` parents + `50` students).
  - `UsersResponse` (`types.ts:94-100`) omits `parents_page` / `students_page`, and `SuperAdminUsers.tsx` renders **no pagination controls**.
  - Search (`:128-152`) and `DataTable` sorting operate **only on those first 50 records**; headers display `({filteredParents.length})` / `({filteredStudents.length})` (`:502, 519`), hiding `total_parents` / `total_students`.
- **Actions UI (`:210-253`, `:329-428`):**
  - Parent row: `Grant` (confirm dialog) and `Revoke` (destructive, requires typing `parent_id`).
  - Student row: `Unlock Wall` (if `locked_topics.length > 0`) or `Trigger Wall` (destructive, requires typing `child_id`), `+XP`, `Reset Cap`, and a permanently **disabled** `Reset Credentials` button (`:415-423`).
  - **`+XP` uses native browser `prompt()`** (`:379`) — blocking, unthemed, inaccessible on some webviews, and validates only `!isNaN && > 0` client-side. `awardXpAmount` state (`:59`) is unused dead state.
- **Detail drawers (`:530-670`):** Right-side fixed panels (`role="dialog"`, `aria-modal="true"`) showing Parent fields or Student fields (grade/age, parent ID, exam scope, completion, XP/streak/league pts, locked topic chips, badges). **No Escape key handler, no focus trap, no backdrop-click close**, and dark `bg-slate-900` styling.
- **Date rendering:** `new Date(p.created_at).toLocaleDateString()` (`:206`) renders **`"Invalid Date"`** when `created_at` is `""` (the backend default at `:912`).
- **Local audit duplicate:** Calls `logLocalAudit(...)` (`localAudit.ts`) in addition to the backend `_log_audit` (`:91, 97`) — creates a second, browser-local audit trail that can diverge from server `audit_events` (`ADM-17`).
- **Styling:** Dark `bg-slate-900/60`, `bg-slate-950/80`, `text-white`, `bg-slate-800` throughout (`ADM00-GAP-07`).

### C.4 Flutter User Management

**Not implemented** (`ADM03-GAP-08`). No admin session, routes, data source, or screens exist in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| User Directory & Role Filter | List Parents and Students with plan, status, progress & XP | Open User Management → toggle All / Parents / Students | Server-paginated, fast (<500ms), real data | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/users` | SuperAdmin JWT | N+1² reads (`ADM03-GAP-01`); fabricated `640`/`12`/`17`/`JEE_MAIN` defaults (`ADM03-GAP-06`) |
| Search & Pagination | Find any user by name, email, username, phone, or ID; page through results | Type query / click page | Server-side search + cursor/offset pagination across all records | Web: **Broken beyond 50 (P1)** · Flutter: Not implemented | `GET /users?limit=&offset=&role=&search=` (search/role params missing on backend) | SuperAdmin JWT | Only first 50 fetched; no pager UI (`ADM03-GAP-02`) |
| User Detail Drawer / Page | Inspect full Parent or Student profile & linked family | Click user name | Accessible modal/drawer with real fields, timestamps & related links | Web: Partially implemented (P2) · Flutter: Not implemented | Same + `GET /api/parent/children?parent_id=` (for parent drawer) | SuperAdmin JWT | No Escape/focus trap; `Invalid Date` on empty `created_at` (`ADM03-GAP-07`) |
| Grant / Revoke Premium | Compassionate/support Premium grant or downgrade | Click `Grant` / `Revoke` → confirm (type ID to revoke) | Validate target exists; record `granted_by_admin` with `amount_paid: 0`, `auto_renew: false`, chosen plan/duration, history entry | Web: Partially implemented (P1) · Flutter: Not implemented | `POST /users/action` (`grant_premium`, `revoke_premium`) | SuperAdmin JWT | Orphan target allowed; fake `799900` paid & `auto_renew:true`; no history (`ADM03-GAP-03`) |
| Unlock / Trigger Concept Wall | Clear or set `wall_locked` on student micro-topic(s) | Click `Unlock Wall` / `Trigger Wall` → confirm | Validate topic in scope; unlock single or all; reset failure counter | Web: Partially implemented (P2) · Flutter: Not implemented | `POST /users/action` (`unlock_concept_wall`, `trigger_concept_wall`) | SuperAdmin JWT | Unvalidated `value` topic ID; hardcoded 3 failures (`ADM03-GAP-03`) |
| Award XP | Adjust student XP / league points | Click `+XP` → enter amount → confirm | Bounded integer (e.g. 1–10,000), atomic increment, durable league points | Web: Partially implemented (P1) · Flutter: Not implemented | `POST /users/action` (`award_xp`) | SuperAdmin JWT | Unbounded/500 on bad input; non-atomic; fake 640 base (`ADM03-GAP-04`); native `prompt()` (`ADM03-GAP-07`) |
| Reset Daily Chat Cap | Reset today's Hermes turns for support | Click `Reset Cap` → confirm | Resets the **same UTC/IST bucket** Hermes reads (`chat_turns: 0`) | Web: Partially implemented (P2) · Flutter: Not implemented | `POST /users/action` (`reset_chat_cap`) | SuperAdmin JWT | Server-local vs UTC date mismatch (`ADM03-GAP-05`) |
| Suspend / Reactivate / Revoke Sessions | Block compromised accounts immediately | Click `Suspend` / `Revoke Sessions` → confirm | Sets `disabled: true`, revokes all `sessions` for user; login blocked | **Not implemented** (P1) | None in `/users/action` | SuperAdmin JWT | No backend action; `Reset Credentials` disabled (`ADM03-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminUserDirectoryPage` (Web `/superadmin/users` · Flutter `/superadmin/users`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminUserDirectoryPage` (Web `SuperAdminUsers.tsx`; new Flutter `features/superadmin/presentation/pages/admin_user_directory_page.dart`) |
| **2. Screen purpose** | Search, paginate, inspect, and administer all Parent and Student accounts safely |
| **3. Entry point** | Sidebar/tab `User Management` (`/superadmin/users`); deep link `/superadmin/users?role=students&child_id={cid}` from Dashboard Concept Walls (`ADM-02`) |
| **4. Navigation destination** | Row tap → `AdminUserDetailDrawer` (or `/superadmin/users/{role}/{id}` on mobile); Parent drawer → linked children list (`ADM-05`); Student drawer → diagnostic tests/results (`ADM-04`); `Grant`/`Revoke` → `/superadmin/subscriptions` (`ADM-08`) |
| **5. UI layout** | Light Lavender `GlassCard` filter bar: Role segmented control (`All` / `Parents` / `Students`), Plan filter (`All`/`Free`/`Premium`), Exam filter, debounced Search field, `Refresh` button. Single active table at a time (or tabbed Parents / Students with independent cursors) — **never** two unpaginated tables stacked. Responsive card list on `<768dp`; data table on `≥768dp` |
| **6. Header and app bar** | Title `User Management`, subtitle *"Manage parent & student accounts, subscriptions, and learning interventions"*, live total count from server (`total_parents` / `total_students`) |
| **7. Buttons and actions** | Row actions with icons + labels: `Grant Premium` / `Revoke Premium`, `Unlock Wall` / `Trigger Wall`, `Award XP`, `Reset Chat Cap`, `Revoke Sessions` / `Suspend` (once backend supports). Destructive actions open `ConfirmDialog` requiring typed ID |
| **8. Forms and input fields** | Search (`min 2 chars`, 300ms debounce); Pagination (`pageSize` 25/50/100, `Next`/`Previous`); `AwardXpDialog` with numeric input (`1–10,000`, integer, reason optional); `GrantPremiumDialog` with plan selector (`premium_monthly`/`premium_yearly`), duration preview, and note that no charge is recorded |
| **9. Validation rules** | Never send empty `target_id`; XP must be integer `1..10000` (`ADM03-GAP-04`); `trigger_concept_wall` topic must belong to `micro_topics` & student exam scope; `grant_premium`/`revoke_premium` target must exist in `parents` (or `children` for student-owned plans) |
| **10. Loading state** | Initial: table skeleton rows; page/search change: keep table visible with linear progress overlay; action submit: disable dialog buttons + spinner |
| **11. Empty state** | No users at all → *"No accounts registered yet"*; no search matches → *"No {role} match '{query}'"* + `Clear filters` |
| **12. Error state** | Directory load failure → `ErrorState` with Retry; action failure (`400`/`404`/`422`/`500`) → keep dialog context or show inline `role="alert"` banner with server `detail`; `401` → `/superadmin/login` |
| **13. Success state** | `role="status"` / `SnackBar` with server `message` (e.g. *"Cleared 2 Concept Wall(s) for child_123"*); refresh current page preserving search & scroll |
| **14. Responsive behaviour** | Phone: filter sheet + stacked user cards with overflow action menu; Tablet/Desktop: full columns (Name/ID, Email/Username, Plan/Scope, Progress/XP, Status, Actions) |
| **15. Accessibility requirements** | Replace native `prompt()` with accessible `GlassDialog`; focus trap + Escape + backdrop close + focus return on drawers/dialogs; sortable column headers expose `aria-sort`; progress bars have text labels |
| **16. API calls triggered** | `GET /api/superadmin/users?limit=&offset=&role=&search=`; `POST /api/superadmin/users/action` |
| **17. Data displayed** | Parent: `parent_id`, `name`, `email`, `phone`, `language`, `plan_id`, `plan_name`, `subscription_status`, `end_date`, `created_at`. Student: `child_id`, `parent_id`, `name`, `username`, `grade`, `age`, `exam_scope`, `completion_pct`, `counts`, `locked_topics`, `xp`, `streak_days`, `badges`, `weekly_league_points` (real `0` default) |
| **18. Permission requirements** | SuperAdmin JWT only; all mutations audited server-side with verified admin email |

### E.2 Admin Action Validation & Execution Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin
    participant UI as AdminUserDirectoryPage
    participant API as FastAPI /api/superadmin
    participant FS as Firestore

    A->>UI: Open User Management (role=students, page=1)
    UI->>API: GET /users?role=students&limit=25&offset=0
    Note over API,FS: [FIX ADM03-GAP-01] Paginate at DB query level;<br/>batch micro_states per page (no per-topic N+1);
    Note over API,FS: [FIX ADM03-GAP-06] Real 0 / null defaults, no fake 640 or JEE_MAIN
    API-->>UI: 200 { students: [...25], students_page: { total: 57, limit: 25, offset: 0 } }
    UI->>UI: Render page 1 of 3 with working Next/Previous & server search [FIX ADM03-GAP-02]

    A->>UI: Select action (e.g. Grant Premium / Award XP / Unlock Wall)
    UI->>A: ConfirmDialog (typed ID for destructive; validated form for XP/plan)
    A->>UI: Confirm
    UI->>API: POST /users/action { action, target_id, value }
    API->>FS: Verify target user (and topic, if applicable) exists [FIX ADM03-GAP-03]
    alt Invalid target / out-of-range value
        API-->>UI: 404 / 422 (never 500 or orphan write)
        UI->>A: Show inline validation error; keep dialog open
    else Valid
        API->>FS: Transactional / batched mutation [FIX ADM03-GAP-04]
        Note over API,FS: grant_premium → amount_paid: 0, auto_renew: false, admin_granted: true + history<br/>reset_chat_cap → UTC/IST bucket matching Hermes [FIX ADM03-GAP-05]
        API->>FS: audit_events: { action, target_id, actor: admin.email }
        API-->>UI: 200 { status: true, message }
        UI->>UI: SnackBar + refresh current page
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/users` | **SuperAdmin JWT** | Query: `limit?` (1–200, default 50), `offset?` (≥0). *(Proposed: `role=parents\|students`, `search=`, `cursor=`)* | `200` → `UsersResponse` (incl. `parents_page`, `students_page`) | `401`, `403`; currently may timeout/500 under Firestore load due to N+1² | `AdminUserDirectoryPage` | Show `ErrorState` + Retry; never substitute demo rows |
| `POST` | `/api/superadmin/users/action` | **SuperAdmin JWT** | `{ action*: "grant_premium"\|"revoke_premium"\|"unlock_concept_wall"\|"trigger_concept_wall"\|"award_xp"\|"reset_chat_cap", target_id*: str, value?: any }` | `200` → `{ status: true, message: str, cleared_topics?: string[] }` | `400` unsupported action, `401`, `403`; **currently `500` on non-numeric XP or Firestore error**; *(target `404` / `422` after fix)* | Row action buttons / dialogs | Keep dialog open on `4xx`; show server `detail`; refresh list on `200` |

### Actual JSON Schemas

**`GET /api/superadmin/users?limit=2&offset=0` → `200 OK` (real keys from `superadmin_router.py:953-961`):**
```json
{
  "status": true,
  "total_parents": 42,
  "total_students": 57,
  "parents": [
    {
      "parent_id": "parent_abc123",
      "name": "Rajesh Sharma",
      "email": "rajesh@example.com",
      "phone": "+919876543210",
      "language": "en",
      "plan_id": "premium_monthly",
      "plan_name": "Premium Monthly",
      "subscription_status": "active",
      "created_at": "2026-11-02T08:15:00+00:00"
    }
  ],
  "students": [
    {
      "child_id": "child_abc123",
      "parent_id": "parent_abc123",
      "name": "Aarav Sharma",
      "username": "aarav_jee2026",
      "grade": 11,
      "age": 16,
      "exam_scope": ["JEE_MAIN"],
      "completion_pct": 34.5,
      "counts": { "UNTOUCHED": 210, "LEARNING": 140, "MASTERED": 210 },
      "locked_topics": ["Rotational Dynamics"],
      "xp": 1250,
      "streak_days": 4,
      "badges": ["first_steps"],
      "weekly_league_points": 640
    }
  ],
  "parents_page": { "items": [ "…same objects as parents…" ], "total": 42, "limit": 2, "offset": 0 },
  "students_page": { "items": [ "…same objects as students…" ], "total": 57, "limit": 2, "offset": 0 }
}
```
*(Note: `weekly_league_points: 640` above illustrates the **fabricated default** when no real league points exist — `superadmin_router.py:949`; target default is `0`. `counts` and `exam_scope` also fall back to zeros/`["JEE_MAIN"]` on error — `:928-932`.)*

**`POST /api/superadmin/users/action` — Examples:**
- Grant Premium: `{ "action": "grant_premium", "target_id": "parent_abc123" }` → `{ "status": true, "message": "Premium Yearly activated for parent_abc123" }`
- Unlock walls: `{ "action": "unlock_concept_wall", "target_id": "child_abc123" }` → `{ "status": true, "message": "Cleared 1 Concept Wall(s) for child_abc123", "cleared_topics": ["mt_9f2c1ab8"] }`
- Award XP: `{ "action": "award_xp", "target_id": "child_abc123", "value": 100 }` → `{ "status": true, "message": "Awarded +100 XP to child_abc123" }`
- Unsupported action (`400`): `{ "detail": "Unsupported action: ban_user" }`

---

## G. Database Documentation

| Collection / Store | Fields Read / Written | Operations | Confirmed Issues & Required Changes |
|---|---|---|---|
| `parents` | `parent_id`, `name`, `email`, `phone`, `language`, `created_at` (+ proposed `disabled`, `disabled_reason`) | Full `.stream()` (`:898`) | Paginate at query level; add composite index for created-at ordering; add `disabled` flag checked at login & token verification (`ADM03-GAP-05`) |
| `children` | `child_id`, `parent_id`, `name`, `username`, `grade`, `age` | Full `.stream()` (`:917`) | Paginate at query level; index on `parent_id` for family drawer |
| `subscriptions` | `plan_id`, `plan_name`, `status`, `start_date`, `end_date`, `auto_renew`, `amount_paid` | Streamed into map (`:895`); `set(merge=True)` on grant/revoke (`:977, 1000`) | **Grant writes `amount_paid: 799900`, `auto_renew: true`, no existence check, no `history` subcollection write** (`ADM03-GAP-03`); set `amount_paid: 0`, `auto_renew: false`, `granted_by_admin: actor`, write `subscriptions/{tid}/history` |
| `hermes_gamification` | `xp`, `streak_days`, `badges` | `.get()` per child (`:920`); read-modify-write `xp` (`:1057-1060`) | Batch reads for page; use `firestore.Increment(pts)` transactionally with bounds check (`ADM03-GAP-04`) |
| `micro_states/{cid}/topics` | `state`, `wall_locked`, `consecutive_failures` | **Per-topic `.get()`** via `get_progress` (`micro_topic_service.py:242`); `.where("wall_locked","==",True)` on unlock/trigger | Batch-read states per student (`micro_states/{cid}/topics.stream()` once, not per topic); validate `mt_id` on trigger (`ADM03-GAP-01/03`) |
| `micro_topics` | `name`, exam scope | Read per locked topic / in-scope topic | Cache syllabus metadata in memory (read-only reference data) instead of per-request reads |
| `hermes_usage` | `chat_turns` | `set({"chat_turns": 0}, merge=True)` on `hermes_usage/{tid}_{date}` (`:1067`) | Use UTC date (matching `hermes_agent_service.py:328`) or unify all Hermes services on `today_ist()` (`ADM03-GAP-05`) |
| `_ECOSYSTEM_STATE["weekly_points"]` (worker memory) | League points | `.get(cid, 640)` on read (`:949`); increment on award (`:1061`) | **Fake `640` default + non-durable across workers/restarts** — persist league points in Firestore (`ADM03-GAP-04`, `STU14-GAP-02`) |
| `sessions` | `user_id`, `revoked` | Not touched by `/users/action` today | Add `revoke_sessions` / `suspend_user` action marking all user sessions `revoked: true` (`ADM03-GAP-05`) |
| `audit_events` | `action`, `detail`, `actor`, `timestamp` | Best-effort `.add()` on every action | Include structured `target_id` & `value` fields for filterable audit queries (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_user_dtos.dart`):**
   - `ParentRowDto`, `StudentRowDto`, `MicroTopicCountsDto`, `PageMetaDto` (`items`, `total`, `limit`, `offset`), `AdminUsersPageDto` (`totalParents`, `totalStudents`, `parentsPage`, `studentsPage`), `UserActionRequestDto`, `UserActionResponseDto`.
   - Make `createdAt`, `grade`, `age`, `examScope`, `weeklyLeaguePoints` nullable/zero-safe — **do not** invent `12`/`17`/`JEE_MAIN`/`640` client-side (`ADM03-GAP-06`).
2. **Data Source & Repository:**
   - `getUsers({required AdminRoleSegment segment, int limit = 25, int offset = 0, String? search})` — always pass `limit`/`offset`; once backend adds `role`/`search`, pass them as query params (`ADM03-GAP-02`).
   - `executeUserAction({required String action, required String targetId, Object? value})` with typed action enum (`grantPremium`, `revokePremium`, `unlockConceptWall`, `triggerConceptWall`, `awardXp`, `resetChatCap`, plus `suspendUser`/`revokeSessions` once backend adds them).
3. **Riverpod Controllers:**
   - `adminUserDirectoryControllerProvider` (autoDispose): holds `segment`, `searchQuery` (debounced), `offset`, `limit`, `pageMeta`, `isLoading`, `isRefreshing`, `error`.
   - `adminUserActionControllerProvider`: tracks `submittingActionKey` (`"{action}:{targetId}"`) to prevent duplicate submissions; shows `SnackBar` + refreshes current page on success; surfaces `ApiError.message` on failure.
4. **UI Widgets:**
   - `AdminUserDirectoryPage` with `SegmentedButton` (Parents / Students), debounced `GlassTextField` search, paginated `DataTable` (≥768dp) / card list (<768dp), and `PaginationBar` wired to `total`.
   - Accessible `AdminUserDetailSheet` (`showGlassBottomSheet` / dialog with focus trap & Escape/backdrop dismiss).
   - `AwardXpDialog` (replaces native `prompt()`): `TextFormField` with integer validator `1..10000`.
   - `GrantPremiumDialog`: plan & duration picker displaying *"Admin grant — ₹0 charged, manual renewal"*.
   - Typed-ID `ConfirmDialog` for `revoke_premium`, `trigger_concept_wall`, `suspend_user`.
5. **Backend fixes required before Flutter release (Wave 0 / `ADM-21`, owner approval):**
   - Eliminate N+1² in `/users` (`ADM03-GAP-01`); add `role`/`search` DB filters or cursor pagination (`ADM03-GAP-02`).
   - Validate `target_id` existence; fix `grant_premium` (`amount_paid: 0`, `auto_renew: false`, dynamic plan, history entry); validate `trigger_concept_wall` topic (`ADM03-GAP-03`).
   - Bound & atomically increment `award_xp`; remove fake `640` (`ADM03-GAP-04`).
   - Fix `reset_chat_cap` UTC/IST bucket; add `suspend_user`/`revoke_sessions` (`ADM03-GAP-05`).
6. **Web fixes (`SuperAdminUsers.tsx`, `api.ts`, `types.ts`):**
   - Wire `limit`/`offset` + `parents_page`/`students_page` types + pagination controls (`ADM03-GAP-02`).
   - Replace `prompt()` with an accessible dialog; remove unused `awardXpAmount` state (`ADM03-GAP-07`).
   - Add Escape/focus-trap/backdrop close to drawers; guard `created_at` formatting (`formatDate` helper); remove redundant `logLocalAudit` in favor of server `audit_events`; Light Lavender re-theme.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Optimize `/users` reads (`ADM03-GAP-01`, `ADM03-GAP-06`):** Paginate `parents`/`children` at the Firestore query level; batch-read `micro_states/{cid}/topics` once per student (or precompute progress summaries); remove `640`, `grade=12`, `age=17`, `JEE_MAIN` fabrications; persist weekly league points in Firestore with default `0` | `/users` executes <100 reads per 25-row page instead of ~20,000; honest defaults | `ADM-00` approved; `STU16-GAP-08` batching |
| **2** | **Fix directory pagination & search (`ADM03-GAP-02`):** Add `role` & `search` query params (or cursor pagination) to `GET /users`; update `types.ts`, `api.ts`, and `SuperAdminUsers.tsx` with working `Next`/`Previous` controls and true totals | All users beyond #50 are reachable and searchable on Web & Flutter | Step 1 |
| **3** | **Harden admin actions (`ADM03-GAP-03`, `ADM03-GAP-04`, `ADM03-GAP-05`):** Validate target user & topic existence (`404`); `grant_premium` uses `amount_paid: 0`, `auto_renew: false`, selected plan, `history` write; bound XP (`1..10000`, `422`) + atomic `Increment`; fix `reset_chat_cap` UTC bucket; add `revoke_sessions` & `suspend_user`/`activate_user` checked at login | Safe, validated, auditable admin actions with no fake revenue or orphaned docs | Owner sign-off on suspension/grant policy |
| **4** | **Fix Web UX & theme (`ADM03-GAP-07`):** Accessible XP dialog, drawer focus/Escape/backdrop handling, safe date formatting, remove duplicate local audit, Light Lavender tokens | Polished, accessible Web User Management | Steps 2–3 |
| **5** | **Build Flutter User Management:** DTOs, repository, directory controller with pagination/search, detail sheet, action dialogs, and unit/widget/RBAC tests | Complete User Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| N+1² query bound | Backend integration (read counter) | Seed 25 students × 300 in-scope topics → `GET /api/superadmin/users?limit=25` | Firestore reads bounded to O(page size + topics), **not** 25 × 300 per-topic `.get()` calls; responds <1s (`ADM03-GAP-01`) |
| Pagination >50 users | Backend + Web DOM + Flutter widget | Seed 60 parents & 75 students → open User Management → go to page 2 → search for user #60 | `parents_page.total == 60`, `students_page.total == 75`; page 2 loads remaining users; search finds any user across all pages (`ADM03-GAP-02`) |
| Grant Premium integrity | Backend integration | `grant_premium` on existing parent & on nonexistent `"typo_id"` | Existing parent gets chosen plan with `amount_paid == 0`, `auto_renew == false`, `history` entry, `actor` audit; `"typo_id"` → `404` and **no** orphan doc (`ADM03-GAP-03`) |
| Revenue not inflated by grant | Backend integration | Grant Premium → read `/overview` & `/payments/report` | Collected revenue does **not** increase by ₹7,999 (`ADM02-GAP-03`, `ADM03-GAP-03`) |
| Trigger wall validation | Backend API | `trigger_concept_wall` with `value: "mt_nonexistent"` | `404`/`422`; no state doc created for unknown topic (`ADM03-GAP-03`) |
| XP validation & atomicity | Backend API + concurrency test | `value: -50`, `value: "abc"`, `value: 10**12`, and 10 concurrent `+100` awards | `-50`/`10**12` → `422`; `"abc"` → `422` (never `500`); final XP increases by exactly `1000`; league points start from `0` (`ADM03-GAP-04`) |
| Reset chat cap near midnight IST | Backend unit (freezegun at `2026-12-16 01:00 IST` = `2026-12-15 19:30 UTC`) | Student at cap → admin calls `reset_chat_cap` → student sends Hermes message | Resets the exact bucket Hermes reads (`chat_turns: 0` → message succeeds) (`ADM03-GAP-05`) |
| Suspend / revoke sessions (once added) | Backend security | Admin suspends `P1` → `P1` calls `/api/parent/children` & tries login | Existing sessions `401` immediately; login blocked with honest disabled message (`ADM03-GAP-05`) |
| Web & Flutter dialog accessibility | Widget test | Open XP dialog & User drawer → press Escape / tap backdrop / submit invalid XP | Dialog closes & returns focus; invalid XP blocked inline; zero native `prompt()` calls (`ADM03-GAP-07`) |
| RBAC & audit attribution | Backend security | Parent/Student calls `/users` or `/users/action`; SuperAdmin performs action | Non-admin → `403`; admin action writes `audit_events` with verified `actor` email & `target_id` |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM03-GAP-01` (P1 — Severe N+1² Firestore read amplification in `GET /users`):**
   - **Evidence:** `superadmin_router.py:895-923` streams all `subscriptions`, `parents`, and `children`, then for **every** child calls `hermes_gamification.get()` and `topic_svc.get_progress(cid)`. `MicroTopicService.get_progress` (`micro_topic_service.py:241-242`) loops over every in-scope micro-topic and calls `get_student_state` individually (`STU16-GAP-08`). A 50-student page can trigger ~20,000 sequential Firestore reads inside `async def`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/micro_topic_service.py`.
   - **Required fix:** Paginate at the DB query level, batch-read each student's `micro_states/{cid}/topics` subcollection once (or maintain denormalized progress counters), and cache static `micro_topics` metadata.

2. **`ADM03-GAP-02` (P1 — Broken pagination & search beyond the first 50 parents/students):**
   - **Evidence:** Backend slices `parents` and `students` with `limit=50, offset=0` and returns `parents_page`/`students_page` (`superadmin_router.py:958-961`), but `api.ts:70-73` passes no params, `types.ts:94-100` omits the page metadata, and `SuperAdminUsers.tsx:61-77, 128-152, 502-527` has no pagination controls and searches only loaded rows.
   - **Affected files:** `Frontend_Website/src/superadmin/{api.ts,types.ts,pages/SuperAdminUsers.tsx}`, `Backend/routers/superadmin_router.py`, Flutter user directory.
   - **Required fix:** Add `role`/`search` query params + cursor/offset pagination and wire pager controls on both clients.

3. **`ADM03-GAP-03` (P1 — `grant_premium`/`revoke_premium`/`trigger_concept_wall` lack target validation and write misleading billing state):**
   - **Evidence:** `superadmin_router.py:975-1017` never checks that `target_id` exists; `grant_premium` hardcodes `plan_id="premium_yearly"`, `amount_paid=799900` (recorded as paid revenue without payment, ignoring `plan_overrides`), `auto_renew=True`, and skips `subscriptions/{tid}/history`. `trigger_concept_wall` (`:1041-1048`) accepts an arbitrary `value` topic ID without validating existence/scope and hardcodes `consecutive_failures: 3`.
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Validate `target_id` (`404`), write `amount_paid: 0`, `auto_renew: false`, `granted_by_admin`, selected plan/duration, and a `history` entry; validate topic ID & read failure threshold from config.

4. **`ADM03-GAP-04` (P1 — `award_xp` is unbounded, crashes with `500` on non-numeric input, is non-atomic, and uses fake `640` league points):**
   - **Evidence:** `superadmin_router.py:1056-1061` uses `int(request.value or 100)` with no min/max bounds (negative/huge values allowed; `"abc"` → unhandled `ValueError` → `500`), performs non-atomic read-modify-write on `xp`, and increments `_ECOSYSTEM_STATE["weekly_points"]` starting from `.get(tid, 640)` (also returned at `:949`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/hermes_gamification_service.py`.
   - **Required fix:** Validate integer `1..10000` (`422`), use atomic `Increment` in a transaction, and persist league points in Firestore with default `0`.

5. **`ADM03-GAP-05` (P2 — `reset_chat_cap` UTC vs server-local date mismatch & missing account suspension/session revocation):**
   - **Evidence:** `reset_chat_cap` (`superadmin_router.py:1066`) uses naive `datetime.now()`, whereas Hermes chat cap reads `hermes_usage/{cid}_{utc_date}` using `datetime.now(timezone.utc)` (`hermes_agent_service.py:327-329`). On an IST server between 00:00–05:30 IST, the reset misses today's bucket. Also, no `suspend_user`, `activate_user`, or `revoke_sessions` action exists in `/users/action` (`:1073`), and Web `Reset Credentials` buttons are permanently disabled (`SuperAdminUsers.tsx:415-423, 656-666`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/{login_service,token_service}.py`.
   - **Required fix:** Use the exact same date helper as Hermes (`today_ist()` or UTC consistently across all services); add `suspend_user`/`activate_user`/`revoke_sessions` actions that set `disabled` and revoke `sessions`.

6. **`ADM03-GAP-06` (P2 — Fabricated defaults and silent error masking in `/users`):**
   - **Evidence:** `superadmin_router.py:905-949` substitutes `"Parent"`/`"Student"`, `grade=12`, `age=17`, `weekly_league_points=640`, and on `get_progress` failure silently returns `completion_pct=0.0` and `exam_scope=["JEE_MAIN"]`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, Flutter/Web DTOs.
   - **Required fix:** Return `null`/`0`/real values and surface per-row telemetry errors explicitly instead of mislabeling NEET students as `JEE_MAIN`.

7. **`ADM03-GAP-07` (P2 — Web native `prompt()`, inaccessible drawers, `Invalid Date`, duplicate local audit & dark theme):**
   - **Evidence:** `SuperAdminUsers.tsx:379` uses `prompt()` for XP; `:59` has unused `awardXpAmount`; drawers (`:531-670`) lack Escape/focus-trap/backdrop close; `:206` renders `new Date("")` → `"Invalid Date"`; `:91, 97` writes `logLocalAudit` duplicating server audit; dark `bg-slate-900/950` / `text-white` classes throughout.
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminUsers.tsx`.
   - **Required fix:** Use accessible `GlassDialog`, focus-trapped drawers, safe date formatting, server-only audit trail, and Light Lavender tokens.

8. **`ADM03-GAP-08` (P1 — Flutter User Management missing & backend/Web test gaps):**
   - **Evidence:** Zero Flutter admin code exists (`ADM00-GAP-01`). Existing backend tests (`test_phase4_superadmin.py`, `test_superadmin_security.py`) do not test N+1 read bounds, pagination >50, orphan `target_id`, negative/non-numeric XP, or IST-midnight `reset_chat_cap`; Web `superadmin.test.mjs` uses `readFileSync`.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 5 and the Section J test matrix.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Denormalized admin user summary:** Maintain an `admin_user_summaries/{uid}` projection (role, name, email, plan, completion_pct, xp, locked_count) updated by backend writes so the directory is a single paginated query.
- **Bulk actions:** CSV export of filtered users (with PII-access audit logging) and bulk Premium grant/revoke with typed confirmation.
- **Support impersonation (read-only):** If support needs to see what a student sees, implement a short-lived, audited, **read-only** impersonation token (never full write access) — requires explicit owner/security approval.

---

## Unresolved Questions for Owner

1. **Admin Premium Grants:** When an admin grants Premium, should they be able to choose **Monthly vs Yearly** and enter a **reason** (e.g. "Contest winner", "Support goodwill")? (Recommended: yes, with `amount_paid: 0` and `granted_by_admin`.)
2. **Account Suspension vs Deletion:** Should `/users/action` add `suspend_user` (blocks login + revokes sessions, preserves data) and `revoke_sessions` (force re-login), leaving hard deletion to a separate DPDP workflow?
3. **League Points:** Should `award_xp` also award weekly league points (persisted in Firestore), or keep XP and league points as separate actions?
