# ADM-17 — Audit Logs & Security

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-17` |
| **Module Name** | Audit Logs & Security (Durable Admin Audit Trail, Security Incident Capture, Forensic Filtering & Integrity) |
| **Persona** | SuperAdmin (`role: "superadmin"`) |
| **Priority** | **P1** (**Security incidents & privileged mutations bypass `audit_events`; `outcome="failure"` never recorded** `ADM17-GAP-01`; **audit events logged even when Firestore mutation failed** `ADM17-GAP-02`; **full-collection `audit_events` scan on every `/system-config` call; no dedicated audit API/filters/pagination/index** `ADM17-GAP-03`) · **P2** (**unstructured schema without `target_id`/`request_id`/diff** `ADM17-GAP-04`; **write-only forgeable `localAudit.ts` in `localStorage`** `ADM17-GAP-05`; **no retention/export/tamper-evidence** `ADM17-GAP-06`) |
| **Dependencies** | `ADM-00`, `ADM-01` (`ADM01-GAP-02` shared root identity & login throttling), `ADM-02` (`ADM02-GAP-05` Dashboard per-worker audit), `ADM-03` (`ADM03-GAP-03` orphan grant audits), `ADM-06`, `ADM-10` (`ADM10-GAP-03` flashcard false-success audits), `ADM-12` (`ADM12-GAP-04` unaudited assignment creation), `ADM-13` (`ADM13-GAP-04` embedded audit table), `ADM-16` (`ADM16-GAP-04` config false-success audit), `PAR-15` (`PAR15-GAP-01` webhook security incidents), `STU-20` (`STU20-GAP-04` report resolution) |
| **Current implementation status** | **Backend:** `_log_audit` (`superadmin_router.py:154-182`) writes 25 admin/security actions to Firestore `audit_events` (best-effort) + a 100-entry per-worker memory cache, and `_load_audit_events` (`:185-201`) reads them inside `GET /system-config` — **but payment security incidents & assignment creation are never audited, `outcome` is always `"success"`, several events log success after swallowed Firestore failures, reads stream the whole collection, and schema lacks `target_id`/`request_id`/structured diffs** (`ADM17-GAP-01`–`04`/`06`) · **Web:** Audit UI is an unfilterable 100-row slice in `SuperAdminAiSettings.tsx:338-379` + 10-row per-worker slice on Dashboard; `localAudit.ts` writes up to 500 forgeable entries to `localStorage` under hardcoded `'admin@eklavya.ai'` that **nothing ever reads** (`ADM17-GAP-05`/`07`) · **Flutter:** **Not implemented** (`ADM17-GAP-07`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:154-201`, all 25 `_log_audit` call sites), `Backend/routers/payment_router.py` (`:820`, `:867-876`, `:946`), `Backend/services/payment_service.py` (`:324`), `Backend/routers/marks_router.py` (`:568-580`), `Backend/services/rfc_notebook_assignment_service.py` (`:917-960`), `Backend/core/observability.py` (`:219`), `Frontend_Website/src/superadmin/{localAudit.ts,pages/SuperAdminAiSettings.tsx,pages/SuperAdminDashboard.tsx}`, `Backend/tests/test_phase4_superadmin.py` (`:118-145`) |

---

## B. Module Purpose

Audit Logs & Security provides a **trustworthy, queryable forensic record** of every privileged action and security-relevant event on the platform:

1. **Complete accountability:** Record who (`actor` + unique admin ID), did what (`action`), to which resource (`target_type` + `target_id`), when (`timestamp`), from where (`request_id`, IP/user-agent where lawful), and with what result (`outcome: "success" | "failure"`, structured `changes` diff).
2. **Honest success/failure semantics:** Write `success` **only after** the durable mutation commits; record `failure` for rejected/unauthorized/tampered attempts (bad webhook signatures, cross-account access, validation failures).
3. **Security incident visibility:** Capture Razorpay signature/amount/currency mismatches, cross-account reconcile attempts, SuperAdmin brute-force/lockout events, and BOLA probes in a dedicated, alertable security stream (`ADM-13`/`ADM-15`).
4. **Fast forensic search:** Paginated, indexed queries by date range, actor, action, outcome, target ID, and severity — without full-collection scans.
5. **Retention & compliance:** Defined retention/TTL, redaction of secrets/PII in `detail`, and tamper-evident export (DPDP accountability).

**Expected outcome:** Every privileged mutation and security incident leaves an accurate, immutable-in-practice, queryable trail on Web and Flutter — never false success logs, forgeable browser logs, or full-table scans.

---

## C. Existing Application Analysis

### C.1 Audit Write Path (`_log_audit`, `superadmin_router.py:154-182`)

```python
entry = {
    "id": f"aud_{uuid.uuid4().hex[:8]}",       # 32-bit random suffix
    "timestamp": datetime.now(timezone.utc).isoformat(),
    "actor": actor or "system",
    "action": action,
    "detail": detail,                          # free-form string (often Python dict/list repr)
    "outcome": outcome,                        # defaults to "success"
}
_SUPERADMIN_STATE["audit_logs"].insert(0, entry)
del _SUPERADMIN_STATE["audit_logs"][100:]
try:
    db.collection("audit_events").add(dict(entry))
except Exception as e:
    logger.warning(f"Audit persistence failed for {action}: {e}")
```

- **Best-effort durability:** If Firestore `.add()` fails, the event exists **only** in the current worker's 100-item memory list and vanishes on restart (`:196-199` labels it `storage="memory_fallback"` only when the entire collection read returns empty).
- **Always `"success"` (`ADM17-GAP-01`):** `outcome: str = "success"` (`:158`) — **no call site in `Backend/` ever passes `outcome="failure"`** (verified by grep). Even `SUPERADMIN_LOGIN_FAILED` (`:614`) is stored with `outcome="success"`.

### C.2 Complete Audit Action Catalog (Verified — 25 Call Sites)

| Category | Action(s) (`superadmin_router.py`) | Actor Passed | Confirmed Gaps |
|---|---|---|---|
| Admin Auth | `SUPERADMIN_LOGIN` (`:629`), `SUPERADMIN_LOGIN_FAILED` (`:614`), `SUPERADMIN_LOGOUT` (`:680`) | Attempted/verified email | `LOGIN_FAILED` records `outcome="success"`; no IP/UA; no throttling (`ADM01-GAP-02`); Web logout never calls `/logout` (`ADM01-GAP-01`) |
| Demo Seeding | `DEMO_SESSION_BLOCKED` (`:700`), `DEMO_SESSION_DISABLED` (`:706`), `DEMO_SESSION_SUPERADMIN_DENIED` (`:714`), `DEMO_SESSION_SWITCH` (`:723`) | **`"system"`** (no actor passed on unauthenticated endpoint) | Unauthenticated endpoint (`ADM00-GAP-06`); no caller IP |
| User / Billing Actions | `GRANT_PREMIUM` (`:993`), `REVOKE_PREMIUM` (`:1016`), `UNLOCK_CONCEPT_WALL` (`:1028`), `TRIGGER_CONCEPT_WALL` (`:1052`), `AWARD_XP` (`:1062`), `RESET_CHAT_CAP` (`:1070`) | Verified admin email | **Logged on nonexistent `target_id`** (orphan grant, `ADM03-GAP-03`); grant detail always says `"parent {tid}"` even for students (`:993`); `detail` embeds raw list/dict reprs (`:1028`); `AWARD_XP` accepts unbounded/negative values (`ADM03-GAP-04`) |
| Plans & Config | `UPDATE_PLAN` (`:1208`), `UPDATE_SYSTEM_CONFIG` (`:1835`) | Verified admin email | **`UPDATE_SYSTEM_CONFIG` logged even when Firestore write failed** (`:1832-1835`, `ADM16-GAP-04`); `detail` embeds Python dict repr (`:1835`) |
| PYQ & Content CMS | `CREATE_PYQ` (`:1335`), `UPDATE_PYQ` (`:1360`), `DELETE_PYQ` (`:1378`), `PUBLISH_PYQ` / `UNPUBLISH_PYQ` (`:1394`), `IMPORT_PYQ_CSV` (`:1470`), `UPLOAD_PYQ_DOC` (`:1659`), `CREATE_FLASHCARD` (`:1707`), `DELETE_FLASHCARD` (`:1729`), `UPDATE_CUTOFFS` (`:1764`) | Verified admin email | **`CREATE_FLASHCARD` & `DELETE_FLASHCARD` logged even when Firestore write failed** (`ADM10-GAP-03`); PYQ/cutoff writes are per-worker local JSON lost on redeploy (`ADM00-GAP-03`); no before/after diff (`UPDATE_PYQ` strips `published`/`contentType` silently, `ADM12-GAP-01`) |
| Moderation | `RESOLVE_PYQ_REPORT` (`:1604`) | Verified admin email | No student notification (`STU20-GAP-04`); list capped at 200 (`STU20-GAP-03`) |
| **Missing privileged events (`ADM17-GAP-01`)** | **`POST /api/assignment/teacher/create` (`marks_router.py:574-580`)** | — | **Zero audit log** on SuperAdmin homework creation |
| **Missing security incidents (`ADM17-GAP-01`)** | **Invalid Razorpay webhook signature (`payment_router.py:820`), amount/currency/plan-price mismatch (`:867, 870, 876`), cross-account reconcile (`:946`), invalid payment signature (`payment_service.py:324`), BOLA `403` probes** | — | Only Python `logger.warning/error("SECURITY INCIDENT…")` — **never persisted to `audit_events`** or surfaced in admin UI |

### C.3 Audit Read Path (`_load_audit_events`, `superadmin_router.py:185-201`) — `ADM17-GAP-03`

- Called on **every** `GET /api/superadmin/system-config` (`:1800`).
- Streams **all** documents in `audit_events` (`db.collection("audit_events").stream()` `:190`), sorts in Python by `timestamp` descending (`:200`), slices `[:limit]` (`limit=200`, `:201`).
- **No filters** (`actor`, `action`, `outcome`, `target_id`, date range), **no cursor/offset pagination**, **no composite/single-field descending index** in `firestore.indexes.json`.
- **`GET /overview`** (`:806, 845`) does **not** call `_load_audit_events()` — it reads `_SUPERADMIN_STATE["audit_logs"][:10]` (per-worker memory), so Dashboard audit entries disappear on restart and miss other workers (`ADM02-GAP-05`).

### C.4 Browser-Local `localAudit.ts` (`ADM17-GAP-05` — P2)

- `Frontend_Website/src/superadmin/localAudit.ts:19-56` (`logLocalAudit`) writes up to **500** entries to `localStorage['eklavya_superadmin_audit']`.
- **Hardcoded fallback actor (`:25-35`):** Tries `localStorage.getItem('eklavya_user')` — a key **not used** by `per-tab-auth-v4` (`AuthContext.tsx:70-74` uses `eklavya_*_session`) — so it almost always records **`actor: 'admin@eklavya.ai'`** (the exact placeholder persona `test_phase4_superadmin.py:145` forbids on the server).
- **Write-only dead code:** `getLocalAuditLogs()` (`:61-68`) has **zero callers** anywhere in `Frontend_Website/src` (verified by grep). It is called from `SuperAdminUsers.tsx:17`, `SuperAdminQuestions.tsx:24`, `SuperAdminContent.tsx:20`, and `SuperAdminAiSettings.tsx:14` (including on failed actions), accumulating forgeable, unread action history in browser storage.

### C.5 Web Audit UI & Flutter (`ADM17-GAP-07`)

- **Web:** `SuperAdminAiSettings.tsx:117, 338-379` renders `audit_logs.slice(0, 100)` in an unfilterable table with `key={idx}` (`:364`); `SuperAdminDashboard.tsx:375-412` renders 10 per-worker rows (`key={idx}`). Neither links to a full audit view.
- **Flutter:** **Not implemented** — no audit log or security events screen exists in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Durable Admin Action Audit | Record every privileged CMS/user/billing/config mutation | Automatic on admin action | Written **after** durable commit with verified actor ID/email, `target_type`, `target_id`, `outcome`, structured diff & `request_id` | Partially implemented (P1) | `_log_audit` → `audit_events` | SuperAdmin JWT | False success on FS error (`ADM17-GAP-02`); missing assignment audit; unstructured `detail` (`ADM17-GAP-04`) |
| Security Incident Stream | Capture webhook signature/amount tampering, cross-account probes, login failures & BOLA attempts | Automatic on security event; view `Security` tab | Persisted to `audit_events` (`category="security"`, `severity`, `outcome="failure"`) + deduplicated admin alert (`ADM-15`) | **Not implemented (P1)** | Instrument `payment_router.py`, `auth_middleware.py`, `login_router.py` | SuperAdmin JWT | Python logs only (`ADM17-GAP-01`); `LOGIN_FAILED` marked `"success"` |
| Paginated Audit Search & Filters | Filter by date range, actor, action, outcome, target ID & severity | Open Audit Logs → filter → paginate | Query-level indexed pagination (cursor/offset) across all history | **Not implemented (P1)** | `GET /api/superadmin/audit-events` (proposed) + `timestamp DESC` index | SuperAdmin JWT | Full-collection scan inside `/system-config`; 200 cap; no filters (`ADM17-GAP-03`) |
| Audit Detail & Diff Viewer | Inspect exact old → new values & correlated request trace | Click audit row → detail drawer | Shows structured `changes`, `request_id`, actor, target deep link & outcome | **Not implemented (P2)** | Structured `changes` + `request_id` fields | SuperAdmin JWT | Free-text Python reprs only (`ADM17-GAP-04`) |
| Retention, Export & Tamper Evidence | Comply with DPDP retention & export audit evidence | Select range → `Export CSV/JSON` | Bounded export with audit-of-export; configurable TTL/archive; optional hash-chain | **Not implemented (P2)** | Export endpoint + Firestore TTL policy | SuperAdmin JWT | Unbounded growth; no export or tamper evidence (`ADM17-GAP-06`) |
| Browser Diagnostic Log Removal | Eliminate forgeable `localStorage` audit trail | N/A (cleanup) | Server `audit_events` is the single source of truth; no PII/action history left in `localStorage` | **Write-only dead code (P2)** | Remove `logLocalAudit` calls | — | Hardcoded `'admin@eklavya.ai'`, unread 500-entry store (`ADM17-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminAuditLogsPage` (Proposed Web `/superadmin/audit-logs` · Flutter `/superadmin/audit-logs`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminAuditLogsPage` (new Web & Flutter — replaces embedded slices in `SuperAdminAiSettings` & `SuperAdminDashboard`) |
| **2. Screen purpose** | Search, filter, inspect, and export the authoritative server audit trail and security incident stream |
| **3. Entry point** | SuperAdmin shell → System group → `Audit Logs & Security` (`/superadmin/audit-logs`); `View full audit trail` links from Dashboard (`ADM-02`) & AI Settings (`ADM-13`); deep link `?target_id={uid}` from Parent/Student 360° (`ADM-05`) |
| **4. Navigation destination** | `target_id` link → Parent/Student 360° (`ADM-05`/`ADM-04`), Question Bank (`ADM-12`), or Plan Management (`ADM-07`); security alert → `ADM-09` / `ADM-13` |
| **5. UI layout** | Light Lavender `GlassBackground`. Top filter `GlassCard`: date-range picker, `Category` (`All`, `Admin Actions`, `Security Incidents`, `Auth`), `Action` dropdown (`UPDATE_PLAN`, `GRANT_PREMIUM`, `PAYMENT_WEBHOOK_TAMPER`, ...), `Outcome` (`All`/`Success`/`Failure`), `Actor` email/ID, `Target ID` search. KPI strip: `Events in Range`, `Failed / Denied`, `Security Incidents`, `Active Admins`. Paginated table (`≥768dp`) / cards (`<768dp`): `Timestamp (IST)`, `Actor`, `Action` pill, `Target`, `Outcome` pill (`success` mint / `failure` rose), `Summary`, chevron. Row tap → `AuditEventDetailDrawer` |
| **6. Header and app bar** | Title `Audit Logs & Security`, subtitle *"Authoritative server-side trail of privileged actions and security events"*, `Export` button (if approved), `Refresh` |
| **7. Buttons and actions** | Filter chips/dropdowns; `Clear filters`; `Previous`/`Next` (cursor/offset); row tap → detail drawer; copy `event_id` / `request_id` / `target_id`; `Export` (writes `EXPORT_AUDIT_LOG` event) |
| **8. Forms and input fields** | Filter inputs only (read-only trail — **no edit/delete audit buttons**); export range confirmation |
| **9. Validation rules** | Date range `from <= to` (max export window e.g. 90 days); never display secrets (`password`, `token`, `signature`, `GOOGLE_API_KEY`) in `changes` — backend redacts keys matching `password|secret|token|hash|signature|key` |
| **10. Loading state** | Skeleton table rows on initial load; retain rows with progress bar on filter/page change |
| **11. Empty state** | *"No audit events match these filters"* + `Clear filters`; *"No security incidents recorded"* on Security tab |
| **12. Error state** | `503`/network → inline `role="alert"` + `Retry`; if serving memory fallback (`storage="memory_fallback"`), show explicit amber **"Durable store unreachable — showing volatile worker cache"** banner |
| **13. Success state** | Real paginated events; detail drawer shows structured before/after diff |
| **14. Responsive behaviour** | Phone: stacked event cards (`action + outcome`, `actor + time`, `target`, tap for diff); Tablet/Desktop: full 6-column table + side drawer |
| **15. Accessibility requirements** | Outcome conveyed by icon + text; drawer focus-trapped with Escape/backdrop close; `aria-live` on result count |
| **16. API calls triggered** | `GET /api/superadmin/audit-events?from=&to=&category=&action=&outcome=&actor=&target_id=&limit=&cursor=` (proposed); `GET /api/superadmin/audit-events/export` (optional) |
| **17. Data displayed** | `event_id`, `timestamp`, `actor_id`, `actor_email`, `category`, `action`, `target_type`, `target_id`, `outcome`, `summary`, `changes` (redacted diff), `request_id`, `severity`, `storage` |
| **18. Permission requirements** | SuperAdmin JWT only (`get_current_superadmin`); audit events are append-only via API (no client update/delete) |

### E.2 Target Honest Audit & Security Capture Flow

```mermaid
sequenceDiagram
    autonumber
    actor A as SuperAdmin / Attacker
    participant API as FastAPI
    participant SVC as Domain Service
    participant FS as Firestore (domain + audit_events)

    alt Privileged Mutation (e.g. UPDATE_SYSTEM_CONFIG)
        A->>API: PUT /system-config (verified admin JWT)
        API->>FS: Transactional domain write (version N → N+1)
        alt Domain write fails / rolls back
            API->>FS: audit_events: { action, outcome: "failure", error_code, request_id, target_id } [FIX ADM17-GAP-02]
            API-->>A: 503 / 409 — never false success audit
        else Commit succeeds
            API->>FS: audit_events: { actor_id, actor_email, action, target_type: "system_config", target_id: "global", outcome: "success", changes: { rate_limit: [200, 300] }, request_id } [FIX ADM17-GAP-04]
            API-->>A: 200
        end
    else Security Incident (e.g. invalid Razorpay webhook signature)
        A->>API: POST /api/payment/webhook (bad X-Razorpay-Signature)
        API->>FS: audit_events: { category: "security", severity: "critical", action: "PAYMENT_WEBHOOK_BAD_SIGNATURE", outcome: "failure", actor: "anonymous", request_id, metadata: { ip_hash } } [FIX ADM17-GAP-01]
        API-->>A: 400 Invalid webhook signature
        Note over API,FS: Deduped admin alert (ADM-15) if threshold exceeded
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Query / Body | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/system-config` | **SuperAdmin JWT** | — | `200` → `{ status: true, config, soul_prompt, audit_logs: [...] }` (**currently embeds up to 200 audit events after full scan, `:1800`**) | `401`, `403`, `500` | Legacy AI Settings / Dashboard | **Remove `audit_logs` after migrating callers to `/audit-events` (`ADM17-GAP-03`)** |
| `GET` | `/api/superadmin/audit-events` *(proposed)* | **SuperAdmin JWT** | `from?`, `to?`, `category?` (`admin`\|`security`\|`auth`), `action?`, `outcome?` (`success`\|`failure`), `actor?`, `target_id?`, `limit?` (1–100, def 25), `cursor?` (or `offset?`) | `200` → `{ status: true, total, items: [AuditEvent], next_cursor, storage: "firestore"\|"memory_fallback" }` | `401`, `403`, `422` invalid filter/date range, `503` store unavailable (unless explicit fallback requested) | `AdminAuditLogsPage`, Dashboard recent 10 | Show `memory_fallback` banner if degraded; never silently drop events |
| `GET` | `/api/superadmin/audit-events/export` *(optional)* | **SuperAdmin JWT** | Same filters (bounded ≤10,000 rows) | `text/csv` or `application/json` download + `EXPORT_AUDIT_LOG` audit event | `401`, `403`, `422` range too large | Compliance export | **NOT IMPLEMENTED** (`ADM17-GAP-06`) |

### Actual JSON Schemas

**Current `audit_events` document (verified `superadmin_router.py:168-175`):**
```json
{
  "id": "aud_1a2b3c4d",
  "timestamp": "2026-12-16T09:15:00.123456+00:00",
  "actor": "admin@eklavya.ai",
  "action": "UPDATE_SYSTEM_CONFIG",
  "detail": "Updated system parameters: {'rate_limit_per_minute': 300}",
  "outcome": "success"
}
```
*(Plus `event_id`: Firestore auto-ID added on read at `:192`. Notice: Python dict repr inside `detail`, no `target_id`, no `request_id`, no `actor_id`, and `outcome` is `"success"` even on `SUPERADMIN_LOGIN_FAILED` or failed Firestore writes — `ADM17-GAP-01`/`02`/`04`.)*

**Target `AuditEvent` schema (proposed — backward-compatible additive fields):**
```json
{
  "event_id": "aud_9f2c1ab84d0e4b6a",
  "timestamp": "2026-12-16T09:15:00.123456+00:00",
  "category": "admin",
  "severity": "info",
  "actor_id": "superadmin_root",
  "actor_email": "admin@eklavya.ai",
  "action": "UPDATE_SYSTEM_CONFIG",
  "target_type": "system_config",
  "target_id": "global",
  "outcome": "success",
  "summary": "Updated rate_limit_per_minute from 200 to 300",
  "changes": {
    "rate_limit_per_minute": { "old": 200, "new": 300 }
  },
  "request_id": "req_7d21ab90",
  "ip_hash": "sha256:…",
  "user_agent": "Mozilla/5.0 …"
}
```
**Target security incident example:**
```json
{
  "event_id": "aud_77aa10bc56d24e90",
  "timestamp": "2026-12-16T09:20:00+00:00",
  "category": "security",
  "severity": "critical",
  "actor_id": "anonymous",
  "action": "PAYMENT_WEBHOOK_BAD_SIGNATURE",
  "target_type": "razorpay_webhook",
  "target_id": null,
  "outcome": "failure",
  "summary": "Rejected Razorpay webhook with invalid HMAC signature",
  "request_id": "req_91bc22e1"
}
```

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `audit_events` | `id`, `timestamp` (ISO UTC), `actor`, `action`, `detail`, `outcome` (+ target `event_id` on read) | `.add()` best-effort (`:180`); **full `.stream()` + Python sort on every `/system-config` GET** (`:190-201`) | Add `category`, `severity`, `actor_id`, `target_type`, `target_id`, `summary`, `changes` (redacted map), `request_id`, `ip_hash`; single-field index on `timestamp DESC` + composites `(category ASC, timestamp DESC)`, `(action ASC, timestamp DESC)`, `(outcome ASC, timestamp DESC)`, `(target_id ASC, timestamp DESC)`; server-side `order_by("timestamp", DESC).limit()` + cursor (`ADM17-GAP-03`/`04`) |
| `_SUPERADMIN_STATE["audit_logs"]` (**worker memory, 100 cap**) | Same entry map | Read by `/overview` (`:806, 845`) & fallback (`:199`) | Stop using as primary source; query `audit_events` for Dashboard recent 10 (`ADM02-GAP-05`); label fallback explicitly |
| `rate_limits` / security logs | `SECURITY INCIDENT` Python logs (`payment_router.py:820-876`, `payment_service.py:324`) | Stdout/log files only | Mirror into `audit_events` (`category="security"`, sampled/deduped to prevent log-flood DoS) (`ADM17-GAP-01`) |
| Browser `localStorage['eklavya_superadmin_audit']` | `{ ts, actor, action, targetId, detail }` (500 cap) | Written by `localAudit.ts:46-53`; **never read** | **Remove `logLocalAudit` & `getLocalAuditLogs`** and clear legacy key on next admin login (`ADM17-GAP-05`) |
| Firestore TTL / archive *(proposed)* | `expire_at` timestamp on `audit_events` | No retention policy today | Configure Firestore TTL policy (e.g. 365 days hot + export/archive to Cloud Storage before purge, per owner compliance decision) (`ADM17-GAP-06`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/audit_event_dtos.dart`):**
   - `AuditEventDto` (`eventId`, `timestamp`, `category`, `severity`, `actorId`, `actorEmail`, `action`, `targetType`, `targetId`, `outcome`, `summary`, `changes: Map<String, dynamic>`, `requestId`, `storage`) — parse legacy `detail` as `summary` when `changes` absent.
   - `AuditPageDto` (`total`, `items`, `nextCursor`, `storage`).
   - `AuditFilter` (`from`, `to`, `category`, `action`, `outcome`, `actor`, `targetId`).
2. **Repository & Controllers:**
   - `SuperAdminRepository.getAuditEvents({required AuditFilter filter, int limit = 25, String? cursor})`, `exportAuditEvents(...)` (if approved).
   - `AdminAuditLogsController` (autoDispose): debounced filters, cursor stack for Previous/Next, surfaces `storage == "memory_fallback"` as a visible degraded banner.
   - `DashboardRecentAuditProvider`: fetches `GET /audit-events?limit=10` so Dashboard (`ADM-02`) shows durable cross-worker events.
3. **UI (`admin_audit_logs_page.dart` + `audit_event_detail_sheet.dart`):**
   - Light Lavender `GlassCard` filter bar + KPI strip + paginated table (`≥768dp`) / cards (`<768dp`) + focus-trapped detail sheet rendering key/value diffs with redacted values.
   - Deep links from `target_type`/`target_id` to Parent/Student 360°, Question Bank, or Plans.
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Create `GET /api/superadmin/audit-events` with query-level filters, `timestamp DESC` + composite indexes, and cursor pagination (`ADM17-GAP-03`).
   - Enrich `_log_audit` with `actor_id`, `category`, `severity`, `target_type`, `target_id`, `changes` (with secret redaction), `request_id`; pass `outcome="failure"` on rejections (`ADM17-GAP-01`/`04`).
   - Move `_log_audit` calls to **after** durable commits (and log `failure` on rollback) in config/flashcards/user actions (`ADM17-GAP-02`); instrument `payment_router.py` security incidents & `create_teacher_assignment` (`ADM17-GAP-01`).
   - Remove `localAudit.ts` calls from all 4 Web pages and clear `eklavya_superadmin_audit` from `localStorage` (`ADM17-GAP-05`).
5. **Web fixes (`SuperAdminAiSettings.tsx`, `SuperAdminDashboard.tsx`, `App.tsx`, `SuperadminPanel.tsx`):**
   - Replace embedded 100-row/10-row tables with recent-5 preview + `View Full Audit Trail` → `/superadmin/audit-logs` (`ADM17-GAP-07`).
   - Remove `logLocalAudit` imports/calls (`SuperAdminUsers.tsx:17`, `SuperAdminQuestions.tsx:24`, `SuperAdminContent.tsx:20`, `SuperAdminAiSettings.tsx:14`) (`ADM17-GAP-05`); Light Lavender theme.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Add indexed, paginated `GET /api/superadmin/audit-events` (`ADM17-GAP-03`):** Implement query-level filters + `timestamp DESC` & composite indexes in `firestore.indexes.json` + cursor pagination; switch `/overview` recent 10 to it; remove `audit_logs` from `/system-config` once Web is migrated | Fast, complete audit queries without full-collection scans | `ADM-00` approved; test index deployment |
| **2** | **Enrich schema & capture security incidents (`ADM17-GAP-01`, `ADM17-GAP-04`):** Add structured fields (`actor_id`, `target_type`, `target_id`, `changes` redacted, `request_id`, `category`, `severity`); set `outcome="failure"` on `SUPERADMIN_LOGIN_FAILED` & rejections; persist payment webhook/tamper incidents & assignment creation | Complete, queryable forensic & security trail with zero secret leakage | `ADM-01` Step 2; `RequestIDMiddleware` |
| **3** | **Fix audit ordering & remove browser `localAudit` (`ADM17-GAP-02`, `ADM17-GAP-05`):** Emit `success` audits only after durable Firestore commits (and `failure` on rollback) in config, flashcards, user actions; validate `target_id` before grant audits; delete `localAudit.ts` usage & clear legacy `localStorage` key | Zero false-success audits and zero forgeable browser trails | Steps 1–2; `ADM03-GAP-03`, `ADM10-GAP-03`, `ADM16-GAP-04` |
| **4** | **Add retention & optional export (`ADM17-GAP-06`):** Configure Firestore TTL/archive policy per compliance decision; (optional) bounded audited CSV/JSON export | Controlled storage growth & DPDP-ready evidence export | Steps 1–2; owner retention decision |
| **5** | **Build Web & Flutter Audit Logs & Security screens (`ADM17-GAP-07`):** `/superadmin/audit-logs` with filters, KPIs, paginated table, diff drawer, target deep links, degraded-cache banner, Light Lavender theme, tests | Complete Audit & Security UI on Web, Android & iOS | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Failure outcome recorded accurately | Backend integration | (a) Failed SuperAdmin login; (b) tampered Razorpay webhook signature; (c) invalid admin action payload | Events persisted with `outcome="failure"`, correct `category`/`severity`, `request_id`, and **no secrets/signatures** in payload (`ADM17-GAP-01`) |
| No false-success audit on persistence failure | Backend integration | Force `system_config` or `curated_flashcards` write to fail → perform admin update | API returns `503`; **no** `outcome="success"` event exists; a `failure` event (or none, per policy) is recorded (`ADM17-GAP-02`) |
| Assignment creation audited | Backend integration | SuperAdmin creates homework via `POST /api/assignment/teacher/create` | `audit_events` contains `CREATE_ASSIGNMENT` with `target_id=assignmentId`, verified `actor_email`, and `joinCode` (no answers leaked) (`ADM17-GAP-01`) |
| Query-level pagination & filters >200 | Backend integration (read counter) | Seed 250 audit events across actors/actions/targets → query `target_id=X&outcome=failure` page 2 | Firestore query uses `where` + `order_by("timestamp", DESC)` + `limit` — **never** streams all 250; `next_cursor` pages correctly (`ADM17-GAP-03`) |
| Redaction of sensitive fields | Backend unit | Pass `changes={"password": "x", "razorpay_signature": "abc", "price": [99900, 109900]}` to audit writer | `password` & `razorpay_signature` redacted (`"[REDACTED]"`); `price` diff preserved (`ADM17-GAP-04`) |
| Dashboard ↔ Audit page consistency | Backend + Web/Flutter widget | Write event via worker A → open Dashboard recent 10 & Audit Logs on worker B | Both show the same durable event; memory fallback shows explicit amber banner (`ADM02-GAP-05`, `ADM17-GAP-03`) |
| Browser `localAudit` removal | Web unit/build check | Perform admin actions → inspect `localStorage` | `logLocalAudit` removed; legacy `eklavya_superadmin_audit` cleared; zero `'admin@eklavya.ai'` fallback entries (`ADM17-GAP-05`) |
| RBAC, Light Lavender & responsive | Backend security + golden | Parent/Student calls `/audit-events`; render at `360×800` & `1440×900` | `403` for non-admins; responsive Light Lavender table/cards & focus-trapped diff drawer (`ADM17-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM17-GAP-01` (P1 — Security incidents & privileged mutations bypass `audit_events`; `outcome="failure"` never recorded):**
   - **Evidence:** Payment security incidents (`payment_router.py:820, 867, 870, 876, 946`, `payment_service.py:324`) only emit Python `logger.warning/error`. `POST /api/assignment/teacher/create` (`marks_router.py:574-580`) has zero `_log_audit`. `_log_audit` defaults `outcome="success"` (`superadmin_router.py:158`), and grep confirms **no caller ever passes `outcome="failure"`** — even `SUPERADMIN_LOGIN_FAILED` (`:614`) is stored as `"success"`.
   - **Affected files:** `Backend/routers/{superadmin_router,payment_router,marks_router,login_router}.py`, `Backend/services/payment_service.py`.
   - **Required fix:** Persist security incidents (`category="security"`, deduped) and assignment creation; record `outcome="failure"` on failed/denied attempts.

2. **`ADM17-GAP-02` (P1 — Audit events logged even when the underlying mutation failed or is non-durable):**
   - **Evidence:** `UPDATE_SYSTEM_CONFIG` (`superadmin_router.py:1832-1835`), `CREATE_FLASHCARD` (`:1704-1707`), and `DELETE_FLASHCARD` (`:1727-1729`) log success after swallowing Firestore errors (`ADM16-GAP-04`, `ADM10-GAP-03`). `GRANT_PREMIUM`/`REVOKE_PREMIUM` (`:993, 1016`) log success on nonexistent `target_id` (`ADM03-GAP-03`) and label student grants `"parent {tid}"`. PYQ/cutoff audits cover per-worker local JSON writes lost on redeploy (`ADM00-GAP-03`).
   - **Affected files:** `Backend/routers/superadmin_router.py`.
   - **Required fix:** Emit `success` audits only after durable commit; emit `failure` on rollback/rejection; validate targets first.

3. **`ADM17-GAP-03` (P1 — Full-collection `audit_events` scan on every `/system-config` call; no dedicated audit API, filters, pagination, or index):**
   - **Evidence:** `_load_audit_events` (`superadmin_router.py:185-201`) streams the entire `audit_events` collection and sorts in Python on every `GET /system-config` (`:1800`), slicing `[:200]` without filters or pagination; `firestore.indexes.json` lacks `timestamp DESC`. `/overview` (`:806, 845`) reads per-worker memory instead (`ADM02-GAP-05`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `firestore.indexes.json`.
   - **Required fix:** Implement `GET /api/superadmin/audit-events` with query-level filters, indexes, and cursor pagination (Step 1).

4. **`ADM17-GAP-04` (P2 — Unstructured audit schema without `target_id`, `actor_id`, `request_id`, or redacted diff):**
   - **Evidence:** `entry` (`superadmin_router.py:168-175`) has only 8-hex `id`, `timestamp`, `actor` (shared email, `ADM01-GAP-02`), `action`, free-text `detail` (embedding Python dict/list reprs at `:1028, 1208, 1835`), and `outcome`. Cannot query by target user/question or correlate with `X-Request-ID`.
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/core/observability.py`.
   - **Required fix:** Add structured fields + secret redaction (§G).

5. **`ADM17-GAP-05` (P2 — Write-only, forgeable `localAudit.ts` stores 500 entries in `localStorage` under hardcoded `'admin@eklavya.ai'`):**
   - **Evidence:** `Frontend_Website/src/superadmin/localAudit.ts:25-35` reads nonexistent `localStorage['eklavya_user']` and defaults `actor` to `'admin@eklavya.ai'`; `getLocalAuditLogs()` (`:61-68`) has **zero callers**; `logLocalAudit` is called from 4 pages (`SuperAdminUsers.tsx:17`, `SuperAdminQuestions.tsx:24`, `SuperAdminContent.tsx:20`, `SuperAdminAiSettings.tsx:14`) including on failures.
   - **Affected files:** `Frontend_Website/src/superadmin/localAudit.ts` and the 4 importing pages.
   - **Required fix:** Remove all `logLocalAudit` calls, delete `localAudit.ts` (after owner confirmation), and clear `eklavya_superadmin_audit` from `localStorage`.

6. **`ADM17-GAP-06` (P2 — No audit retention/TTL, export, or tamper-evidence):**
   - **Evidence:** `audit_events` grows unboundedly with no TTL/archive policy, no export endpoint, and no hash-chain/WORM sink for compliance.
   - **Affected files:** `Backend/routers/superadmin_router.py`, Firestore TTL configuration.
   - **Required fix:** Configure TTL + archive/export per owner compliance decision (Step 4).

7. **`ADM17-GAP-07` (P1 — Flutter Audit Logs & Security missing, unfilterable embedded Web audit slices & missing negative-audit tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). Web shows only an unfilterable 100-row `key={idx}` table in `SuperAdminAiSettings.tsx:338-379` and a 10-row per-worker table in `SuperAdminDashboard.tsx:375-412`. `test_phase4_superadmin.py:118-145` tests only happy-path `UPDATE_SYSTEM_CONFIG` actor/outcome.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Frontend_Website/src/superadmin/`, `Backend/tests/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Tamper-evident hash chain:** Include `prev_hash` + `entry_hash` (HMAC with server key) on `audit_events` so any Firestore console edit/deletion is detectable during compliance review.
- **Alert routing for critical security events:** Connect `category="security", severity="critical"` events to deduplicated SuperAdmin alerts (`ADM-15` Step 4) and metrics (`ObservabilityMiddleware`).
- **PII minimization:** Store `ip_hash` (keyed HMAC) rather than raw IP addresses in audit logs unless lawful interception/abuse investigation requires raw IPs under a shorter TTL.

---

## Unresolved Questions for Owner

1. **Retention period:** What retention should `audit_events` have (e.g. **365 days** hot in Firestore + Cloud Storage archive, or 90 days / 7 years for financial compliance)?
2. **Export & tamper evidence:** Approve bounded CSV/JSON audit export and/or HMAC hash-chaining on `audit_events`?
3. **Security incident scope:** Should `403` BOLA probes on Student/Parent routes also write `audit_events` (rate-limited/sampled), or only SuperAdmin/payment/auth security events?
