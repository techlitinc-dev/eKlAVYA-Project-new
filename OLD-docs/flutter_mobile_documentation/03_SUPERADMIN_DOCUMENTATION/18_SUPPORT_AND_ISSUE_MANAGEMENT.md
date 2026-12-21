# ADM-18 — Support & Issue Management

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ADM-18` |
| **Module Name** | Support & Issue Management (PYQ Issue Moderation Queue, Question-Fix Workflow, Student Report Tracking & Support Escalation) |
| **Persona** | SuperAdmin (`role: "superadmin"`) moderating Student PYQ reports; Students (reporters); Parents (currently blocked from reporting, `PAR16-GAP-04`) |
| **Priority** | **P1** (**Resolving a memory-only report writes an incomplete orphan Firestore doc missing `question_id`/`student_id`/`reason`** `ADM18-GAP-01`; **unsorted 200-cap queue merged with volatile memory, no pagination/filters** `ADM18-GAP-02`; **moderation panel buried at bottom of Question Bank with no question preview, student context, status tabs, and errors styled green** `ADM18-GAP-03`) · **P2** (**unvalidated/unduplicated intake, silent re-resolution & no student outcome visibility** `ADM18-GAP-04`; **no Parent/general support ticket channel** `ADM18-GAP-05`) |
| **Dependencies** | `ADM-00`, `ADM-01`, `ADM-12` (`12_TEST_AND_QUESTION_MANAGEMENT.md` — Question CMS 50-row cap `ADM12-GAP-03`, `PUT` metadata loss `ADM12-GAP-01`), `ADM-15` (`15_NOTIFICATIONS_AND_ANNOUNCEMENTS.md` — notifications), `ADM-17` (`17_AUDIT_LOGS_AND_SECURITY.md` — `RESOLVE_PYQ_REPORT` audit), `STU-07`, `STU-20` (`20_STUDENT_HELP_AND_SUPPORT.md` — `STU20-GAP-01`–`05`), `PAR-16` (`PAR16-GAP-04` Parent escalation) |
| **Current implementation status** | **Backend:** `POST /api/cpyqb/questions/{id}/report` (`cpyqb_ctg_service.py:408-428`), `GET /api/superadmin/pyq-reports` (`superadmin_router.py:1534-1552`), and `POST /pyq-reports/{id}/resolve` (`:1555-1609`) exist — **but memory-only resolution writes orphan docs missing question/student fields, listing caps at 200 unsorted with no filters/pagination, intake is unvalidated/unduplicated, re-resolution overwrites history, and students never see outcomes** (`ADM18-GAP-01`/`02`/`04`) · **Web:** `PyqReportsPanel` is embedded at the **bottom of `SuperAdminQuestions.tsx:964, 970-1080`** (calling `/pyq-reports` directly via `api`, **not** wrapped in `superadmin/api.ts` and **not** a dedicated page) — **shows plain-text `question_id` without question preview, hides `student_id`, has no status tabs, renders `Failed:` errors in green `text-emerald-300`, and uses dark styling** (`ADM18-GAP-03`/`06`) · **Flutter:** **Not implemented** (`ADM18-GAP-07`) |
| **Source files analysed** | `Backend/routers/superadmin_router.py` (`:1534-1609`), `Backend/routers/marks_router.py` (`:284-297`), `Backend/services/cpyqb_ctg_service.py` (`:408-428`), `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx` (`:963-1080`), `Frontend_Website/src/superadmin/api.ts`, `Backend/tests/test_phase6_exam_prep.py` (`:75-124`), `01_STUDENT_DOCUMENTATION/20_STUDENT_HELP_AND_SUPPORT.md` |

---

## B. Module Purpose

Support & Issue Management closes the loop when a student flags a broken question (wrong answer key, typo, unclear statement, duplicate, or other issue):

1. **Actionable moderation queue:** See **open** reports newest-first (with filters for status, reason, exam/subject, question ID, and reporter), paginated across **all** reports — never capped arbitrarily at 200.
2. **In-context question review:** Preview the exact reported question (statement, options, marked correct answer, solution, and source reference) **side-by-side** with the student's note, and jump directly to **Edit Question** (`ADM-12`) when a fix is needed.
3. **Safe, complete resolution:** Resolve (with mandatory note) or reject (with reason) atomically — never creating orphan records — and prevent silent overwriting of closed reports.
4. **Reporter feedback:** Let students see their report status and resolution note (`STU20-GAP-04`) and notify them on resolution (`ADM-15`).
5. **General support escalation (if approved):** Provide a categorized ticket path for Parent-only issues (billing, child linking, account access — `PAR16-GAP-04`).

**Expected outcome:** Every student report is reviewed with full question context, resolved durably without data loss, tracked to completion by the reporter, and manageable from a dedicated Web & Flutter moderation screen in Light Lavender.

---

## C. Existing Application Analysis

### C.1 Report Intake (`POST /api/cpyqb/questions/{question_id}/report`, `cpyqb_ctg_service.py:408-428`)

- Guarded by `resolve_student_actor` (`marks_router.py:291`) — **Student JWT only** (Parents/SuperAdmins `403`, `PAR16-GAP-04`).
- Rejects missing or `published is False` questions (`:410-412`).
- Builds `{ question_id, student_id, reason, note: note or "", status: "open", created_at }` (`:414-421`).
- Writes to Firestore `pyq_reports.add(report)` when DB is available (`:422-424`), else appends to **in-memory `_STATE["pyq_reports"]`** with `report_id = f"rep_{hex8}"` (`:425-427`).
- **Confirmed intake gaps (`ADM18-GAP-04`, tracked as `STU20-GAP-01`/`02`):**
  - `PyqReportRequest.reason` is an unvalidated `str`; `note` has no `max_length` (`STU20-GAP-01`).
  - No duplicate-open-report check or rate limit — repeated submissions create unlimited duplicate `open` reports (`STU20-GAP-02`).
  - When `_try_get_db()` is `None` (or Firestore write path falls back), reports live **only in worker memory** and vanish on restart (`ADM00-GAP-03`).

### C.2 Admin Queue (`GET /api/superadmin/pyq-reports`, `superadmin_router.py:1534-1552`) — `ADM18-GAP-02`

- Queries `db.collection("pyq_reports").limit(200).stream()` (`:1542`) — **no `order_by`** (Firestore document-ID order, not newest-first), **hard cap 200**, **no `offset`/cursor**, **no `question_id`/`student_id`/`reason` filters**.
- Merges volatile `_CPYQB_STATE["pyq_reports"]` (`:1544-1548`) — per-worker inconsistent.
- `status_filter` is an unvalidated `str` (`:1536, 1550-1551`) — `?status=bogus` returns `200 { totalCount: 0, reports: [] }`.
- Returns `{ status: true, totalCount: len(reports), reports: [...] }` (note: `totalCount` is the **filtered** count, not the total open count).

### C.3 Resolve / Reject (`POST /pyq-reports/{report_id}/resolve`, `superadmin_router.py:1555-1609`)

- Accepts untyped `request: dict` (`:1558`).
- Validates `status ∈ {"resolved", "rejected"}` (`422` otherwise, `:1562-1567`) and requires non-empty `note` when `resolved` (`422`, `:1568-1573`); **`rejected` allows an empty note**.
- **Orphan-write bug (`ADM18-GAP-01` — P1):** If `pyq_reports/{report_id}` does not exist in Firestore, it searches in-memory `_CPYQB_STATE2["pyq_reports"]` (`:1591-1601`); if found there, it updates memory and runs:
  ```python
  doc_ref.set({"report_id": report_id, **resolution})   # :1602
  ```
  This creates a Firestore document containing **only** `report_id`, `status`, `resolution_note`, `resolved_by`, `resolved_at`, `updated_at` — **`question_id`, `student_id`, `reason`, `note`, and `created_at` are permanently lost**!
- **Silent re-resolution (`ADM18-GAP-04`):** No check on existing `status` — calling `/resolve` again on a closed report overwrites `resolved_by`/`resolved_at`/`resolution_note` with `200 OK` instead of `409 Conflict`.
- **Audit:** Logs `RESOLVE_PYQ_REPORT` (`:1604-1608`) with `detail = f"Report {report_id} -> {new_status}"` (omits `question_id` and note).
- **No reporter notification (`STU20-GAP-04`):** Student gets no status endpoint or notification.

### C.4 Web Moderation UI (`PyqReportsPanel` in `SuperAdminQuestions.tsx:963-1080`)

> **Cross-reference correction to `ADM-00`:** `ADM-00` §C.3/§D noted `/pyq-reports` was not in `superadmin/api.ts` and had no dedicated page. More precisely, **`PyqReportsPanel` IS rendered at the bottom of `SuperAdminQuestions.tsx:964`** and calls `/api/superadmin/pyq-reports` directly via `api.get`/`api.post` (`:982, 999`), bypassing `superadmin/api.ts`.

Verified UI defects (`ADM18-GAP-03`, `ADM18-GAP-06`):
1. **Buried & unfiltered:** Rendered below the entire Question Bank CMS (`:964`); fetches all statuses at once (`:982`) with **no `open`/`resolved`/`rejected` tabs**, no search, and no pagination — resolved reports from months ago mix with open ones in arbitrary order.
2. **No question preview or deep link:** Header shows plain text `{rid} • question {r.question_id}` (`:1041`) — the moderator **cannot see the question statement, options, marked answer, or solution** without manually finding the question (which may not even be in the first 50 loaded by Question Bank, `ADM12-GAP-03`).
3. **Reporter context hidden:** `r.student_id` is never rendered (`:1040-1047`) — moderators cannot spot duplicate/spam reporters.
4. **Errors styled as success (`:1007, 1030`):** On failure, `setMsg("Failed: ...")` is rendered in **`text-emerald-300` (green)** — indistinguishable from success.
5. **Weak resolution UX:** Single-line unlabeled `<input>` (`:1050-1055`); `Reject` requires no note and no confirmation (`:1064-1071`); no **"Edit Question & Resolve"** action linking to the question editor (`ADM-12`) or recording which question revision fixed the issue.
6. **Dark styling:** `bg-slate-900/50`, `bg-slate-950`, `bg-slate-900`, `text-white` (`:1014-1074`).

### C.5 Flutter Support & Issue Management

**Not implemented** (`ADM18-GAP-07`). No admin moderation queue or student report-tracking screen exists in `Android_App/`.

---

## D. Feature Inventory

| Feature | Description | User Action | Expected Behaviour | Status | Backend Dependency | Required Permission | Known Gaps |
|---|---|---|---|---|---|---|---|
| Moderation Queue & Filters | Browse open/resolved/rejected reports newest-first | Open Issue Moderation → filter status/reason/exam | Server-paginated, newest-first, validated filters, open-count badge | Web: Partially implemented (P1) · Flutter: Not implemented | `GET /api/superadmin/pyq-reports?status=&reason=&question_id=&limit=&offset=` | SuperAdmin JWT | 200-cap unsorted; no filters/pagination; memory merge (`ADM18-GAP-02`) |
| In-Context Question & Reporter Preview | Read question + student note side-by-side before deciding | Click report row → detail drawer | Shows full question (options, key, solution, source), reporter ID & prior reports, `Edit Question` link | **Not implemented (P1)** | `GET /api/superadmin/questions/{id}` (or include snapshot in report) | SuperAdmin JWT | Plain-text `question_id`; `student_id` hidden (`ADM18-GAP-03`) |
| Resolve / Reject with Note | Record moderation outcome & notify reporter | Enter note → `Resolve` / `Reject` (confirm) | Atomic full-record update; mandatory note on both resolve & reject; `409` if already closed; durable reporter notification | Web: Partially implemented (P1) · Flutter: Not implemented | `POST /pyq-reports/{id}/resolve` | SuperAdmin JWT | **Orphan write on memory-only reports (`ADM18-GAP-01`)**; silent re-resolve; empty reject note; green error text (`ADM18-GAP-03`/`04`) |
| Validated, Deduplicated Intake | Student submits bounded report once per question while open | Student taps `Report` → reason + note → submit | Enum `reason`, `note ≤ 1000`, dedupe open `(student_id, question_id)`, rate limit | Partially implemented (P2) | `POST /api/cpyqb/questions/{id}/report` | Student JWT | Unvalidated reason/unbounded note; duplicates allowed (`STU20-GAP-01`/`02`) |
| Student "My Reports" & Outcome Notification | Reporter tracks status & reads resolution note | Student opens Help → `My Reports` | Shows own reports + `resolution_note` + notification on close | **Not implemented (P2)** | `GET /api/cpyqb/reports/mine` + notification (`ADM-15`) | Student self | Missing (`STU20-GAP-04`) |
| Parent / General Support Tickets | Categorized escalation for billing, linking, account access | Parent/Student submits ticket → admin triages | Persisted ticket with category, status, assignee, replies & SLA | **Not implemented (P2)** | None (`PAR16-GAP-04` Step 6) | Parent/Student self; SuperAdmin queue | No ticket system (`PAR16-GAP-04`, `ADM15-GAP-01`) |

---

## E. Screen-by-Screen Documentation

### E.1 `AdminIssueModerationPage` (Proposed Web `/superadmin/issues` · Flutter `/superadmin/issues`)

| Attribute | Specification |
|---|---|
| **1. Screen name** | `AdminIssueModerationPage` (new dedicated Web & Flutter screen; replaces `PyqReportsPanel` embedded at `SuperAdminQuestions.tsx:964`) |
| **2. Screen purpose** | Triage student PYQ reports with full question context, fix content, and record durable, reporter-visible resolutions |
| **3. Entry point** | SuperAdmin shell → Content group → `Issue Moderation` (`/superadmin/issues`, with open-count badge); deep link from Question Bank `Reported` row badge (`?question_id=`) |
| **4. Navigation destination** | `Edit Question` → Question Bank editor for `question_id` (`/superadmin/questions?edit={question_id}`, `ADM-12`); `View Reporter` → Student 360° (`/superadmin/students/{student_id}`, `ADM-04`); on save question → return to report drawer to `Resolve` with linked revision |
| **5. UI layout** | Light Lavender `GlassBackground`. Header: `Issue Moderation` + KPI chips (`Open`, `Resolved (7d)`, `Rejected (7d)`). Filter bar: status tabs (`Open` default, `Resolved`, `Rejected`, `All`), `Reason` select, `Exam`/`Subject` select, `Question ID` / `Reporter ID` search, `Refresh`. Master-detail layout on desktop (left: paginated report list newest-first; right: selected report detail + **read-only question preview** + resolution box) or list → full-screen drawer on phone |
| **6. Header and app bar** | Title `Issue Moderation`, subtitle *"Review student-reported question issues and track resolutions"* |
| **7. Buttons and actions** | `Refresh`; `Edit Question` (deep link to CMS); `Resolve` (requires note ≥5 chars); `Reject` (requires reason note + confirm dialog); `Copy Report ID` / `Copy Question ID` |
| **8. Forms and input fields** | Moderation `note` textarea (multiline, `5..1000` chars, live counter, labeled); filter selects & search |
| **9. Validation rules** | Both `resolved` and `rejected` require a non-empty note (`5..1000` chars); if report already closed → show `409` read-only state with original resolver & note; **never** write resolution without preserving original `question_id`/`student_id`/`reason`/`note`/`created_at` (`ADM18-GAP-01`) |
| **10. Loading state** | Skeleton list rows + detail placeholder; per-action spinner on Resolve/Reject; keep drawer open while saving |
| **11. Empty state** | *"No open issue reports — all caught up!"* (positive empty state on Open tab); *"No reports match these filters"* on filtered tabs |
| **12. Error state** | Errors rendered in **rose `role="alert"`** (never green `text-emerald-300`, `ADM18-GAP-03`); keep typed note intact on failure; missing/deleted question shows *"Question no longer exists in bank"* warning while still allowing report closure |
| **13. Success state** | Rose/mint `SnackBar` *"Report {id} resolved — reporter notified"*; report moves out of Open list; `RESOLVE_PYQ_REPORT` audit written with `question_id` & note summary |
| **14. Responsive behaviour** | Phone: filter chips + card list → full-screen detail sheet; Tablet/Desktop: 2-pane master-detail |
| **15. Accessibility requirements** | Labeled note textarea; status not conveyed by color alone; focus-trapped drawer/dialog with Escape/backdrop close |
| **16. API calls triggered** | `GET /api/superadmin/pyq-reports?status=&limit=&offset=`; `GET /api/superadmin/questions/{question_id}` (or question snapshot included in report detail); `POST /api/superadmin/pyq-reports/{report_id}/resolve` |
| **17. Data displayed** | `report_id`, `question_id`, `student_id` (+ reporter display name), `reason`, `note`, `status`, `created_at`, `resolution_note`, `resolved_by`, `resolved_at`, embedded/fetched question preview |
| **18. Permission requirements** | SuperAdmin JWT only for queue & resolution; Student self-only for `GET /api/cpyqb/reports/mine` |

### E.2 Target Safe Moderation & Reporter Feedback Loop

```mermaid
sequenceDiagram
    autonumber
    actor S as Student
    participant API as FastAPI
    participant FS as Firestore
    actor A as SuperAdmin
    participant UI as AdminIssueModerationPage

    S->>API: POST /api/cpyqb/questions/{qid}/report { reason, note } (Student JWT)
    Note over API,FS: [FIX STU20-GAP-01/02] Validate reason enum + note ≤1000;<br/>dedupe open (student_id, question_id)
    API->>FS: pyq_reports.add({ ..., status: "open", question_snapshot: {…} })

    A->>UI: Open Issue Moderation (Open tab, newest-first)
    UI->>API: GET /api/superadmin/pyq-reports?status=open&limit=25&offset=0
    Note over API,FS: [FIX ADM18-GAP-02] order_by created_at DESC + filters + pagination (no 200 cap / memory merge)
    API-->>UI: 200 { totalCount, openCount, reports: [...] }
    A->>UI: Select report → preview question + student note [FIX ADM18-GAP-03]
    opt Content fix needed
        A->>UI: Edit Question → Save (PATCH preserving metadata ADM12-GAP-01)
        UI->>API: PUT/PATCH /api/superadmin/questions/{qid}
    end
    A->>UI: Enter resolution note → Resolve
    UI->>API: POST /api/superadmin/pyq-reports/{rid}/resolve { status: "resolved", note }
    Note over API,FS: [FIX ADM18-GAP-01] Load existing report (404 if missing — NEVER create orphan);<br/>[FIX ADM18-GAP-04] Transaction: fail 409 if already closed; write full record + audit
    API->>FS: Update pyq_reports/{rid} + notifications/{student_id} + audit_events
    API-->>UI: 200 { status: true, ... }
    UI->>A: Mint success SnackBar (rose on error!)
    S->>API: GET /api/cpyqb/reports/mine → sees resolved + resolution_note [FIX STU20-GAP-04]
```

---

## F. API Documentation

| Method | Endpoint | Auth & Role | Request | Success Response | Error Responses | Screen / Caller | Failure Behaviour |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/superadmin/pyq-reports` | **SuperAdmin JWT** | `status?` (unvalidated `str` today: `open`\|`resolved`\|`rejected`\|`all`). **Needs:** `reason?`, `question_id?`, `student_id?`, `limit?` (1–100), `offset?`/`cursor?` | `200` → `{ status: true, totalCount, reports: [...] }` (+ proposed `openCount`, `limit`, `offset`, `next_cursor`) | `401`, `403`; *(target `422` invalid status)* | `PyqReportsPanel` / `AdminIssueModerationPage` | **Currently `.limit(200)` unsorted + memory merge (`ADM18-GAP-02`)** |
| `POST` | `/api/superadmin/pyq-reports/{report_id}/resolve` | **SuperAdmin JWT** | `{ status: "resolved"\|"rejected", note: str }` (untyped `dict` today) | `200` → `{ status: true, message, report_id, status, resolution_note, resolved_by, resolved_at, updated_at }` | `401`, `403`, `404` unknown report, `422` invalid status / empty note on resolve; *(target `422` empty reject note, `409` already closed)* | `PyqReportsPanel:999` | **Currently writes orphan doc for memory-only reports (`ADM18-GAP-01`) & allows re-resolve (`ADM18-GAP-04`)** |
| `POST` | `/api/cpyqb/questions/{question_id}/report` | **Student JWT only** | `{ reason: str = "wrong_answer", note?: str }` | `200` → `{ status: true, message, report: {...} }` | `401`, `403` (Parent/Admin), `404`/`400` unknown/unpublished question, `422`; *(target `409` duplicate open report)* | Student PYQ (`STU-07`/`STU-20`) | Unvalidated reason/note & duplicates today (`STU20-GAP-01`/`02`) |
| `GET` | `/api/cpyqb/reports/mine` *(proposed)* | **Student JWT (self)** | `limit?`, `offset?` | `200` → `{ status: true, reports: [...] }` | `401`, `403` | Student Help → My Reports (`STU-20`) | **NOT IMPLEMENTED** (`STU20-GAP-04`) |
| `GET` | `/api/superadmin/questions/{question_id}` *(proposed, or reuse list `search=id`)* | **SuperAdmin JWT** | Path `question_id` | `200` → full `PyqQuestion` for preview | `401`, `403`, `404` | Moderation question preview | Currently must search `GET /questions?search={id}` (`:1282-1289`) |

### Actual JSON Schemas

**Stored `pyq_reports/{report_id}` document (verified `cpyqb_ctg_service.py:414-424` + resolution `:1577-1587`):**
```json
{
  "question_id": "q_jee_main_2024_ph_01",
  "student_id": "child_abc123",
  "reason": "wrong_answer",
  "note": "Option B and Option C appear swapped compared to the official key.",
  "status": "resolved",
  "created_at": "2026-12-15T14:20:00+00:00",
  "resolution_note": "Verified against NTA final answer key; corrected option key to C.",
  "resolved_by": "admin@eklavya.ai",
  "resolved_at": "2026-12-16T09:10:00+00:00",
  "updated_at": "2026-12-16T09:10:00+00:00"
}
```
*(Read adds `report_id: doc.id` at `superadmin_router.py:1543`. **Bug:** when resolving a memory-only report, `:1602` writes **only** `{ "report_id", "status", "resolution_note", "resolved_by", "resolved_at", "updated_at" }` — losing `question_id`, `student_id`, `reason`, `note`, `created_at` — `ADM18-GAP-01`.)*

**`POST /api/superadmin/pyq-reports/rep_123/resolve` — Request & `200 OK`:**
```json
{ "status": "resolved", "note": "Verified against NTA final answer key; corrected option key to C." }
```
```json
{
  "status": true,
  "message": "Report resolved",
  "report_id": "rep_123",
  "resolution_note": "Verified against NTA final answer key; corrected option key to C.",
  "resolved_by": "admin@eklavya.ai",
  "resolved_at": "2026-12-16T09:10:00+00:00",
  "updated_at": "2026-12-16T09:10:00+00:00"
}
```
*(Notice: top-level `"status": true` **overwrites** `"status": "resolved"` in the response merge `{ "status": True, "message": ..., **resolution }` at `:1609` — so the response's `status` field is boolean `true`, not `"resolved"`! Clients must read `message` or re-fetch — an additional response-shape inconsistency.)*

**Error `422` (resolve without note):**
```json
{ "detail": "A resolution note is required when marking a report resolved." }
```

---

## G. Database Documentation

| Collection / Store | Fields | Current Access Pattern | Required Fix / Index |
|---|---|---|---|
| `pyq_reports` | `question_id`, `student_id`, `reason`, `note`, `status` (`open`/`resolved`/`rejected`), `created_at` (ISO UTC), `resolution_note?`, `resolved_by?`, `resolved_at?`, `updated_at?` (+ proposed `question_snapshot`, `resolved_question_rev?`) | `.add()` on student report (`cpyqb_ctg_service.py:423`); `.limit(200).stream()` on admin list (`:1542`); `.document(id).update()` on resolve (`:1587`) | Add `order_by("created_at", DESC)` + filters (`status`, `reason`, `question_id`, `student_id`) + composite indexes `(status ASC, created_at DESC)`, `(question_id ASC, status ASC)`, `(student_id ASC, created_at DESC)`; dedupe open `(student_id, question_id)`; never `set()` partial resolution-only docs (`ADM18-GAP-01`); optional `question_snapshot` so deleted questions remain reviewable |
| `_STATE["pyq_reports"]` (**worker memory**) | Same report dicts | Written when `_try_get_db()` is `None` (`:425-427`); merged on list/resolve (`:1544-1548, 1591-1602`) | Eliminate silent memory-only reports in deployed envs (fail intake honestly if DB unavailable); provide one-off dry-run migration if any exist (`ADM18-GAP-01`, `ADM00-GAP-03`) |
| `notifications` *(proposed, `ADM-15`)* | `recipient_id: student_id`, `kind: "pyq_report_resolved"`, `report_id`, `resolution_note`, `read` | Does not exist | Notify reporter on resolve/reject (`STU20-GAP-04`) |
| `support_tickets` *(proposed, `PAR16-GAP-04`)* | `ticket_id`, `requester_id`, `requester_role`, `category`, `subject`, `status`, `assignee?`, `created_at`, `updated_at` | Does not exist | Only if Parent/general ticketing approved (`PAR16-GAP-04` Step 6) |
| `audit_events` | `RESOLVE_PYQ_REPORT`, `actor`, `detail` | Written on resolve (`:1604-1608`) | Include `target_type="pyq_report"`, `target_id=report_id`, `question_id`, `outcome`, and prior/new status (`ADM-17`) |

---

## H. Flutter Implementation Specification (No Code)

1. **DTOs (`features/superadmin/data/dtos/admin_issue_dtos.dart`):**
   - `PyqReportDto` (`reportId`, `questionId`, `studentId`, `reason`, `note`, `status`, `createdAt`, `resolutionNote`, `resolvedBy`, `resolvedAt`, `questionSnapshot`), `PyqReportsPageDto` (`totalCount`, `openCount`, `reports`, `limit`, `offset`), `ResolveReportRequestDto` (`status`, `note`).
   - Handle current `/resolve` response quirk (`status: true` boolean at `:1609`) by treating the call as success on HTTP `200` + `message`, then refreshing the list (`ADM18-GAP-04`).
2. **Repository & Controllers:**
   - `SuperAdminRepository.getPyqReports({status, reason, questionId, studentId, limit, offset})`, `getQuestion(questionId)` (for preview), `resolvePyqReport(reportId, {status, note})`, `updateQuestion(...)` (reuse `ADM-12`).
   - `AdminIssueModerationController` (autoDispose): status tabs (`open` default), filters, pagination, selected report + fetched question preview, note validation (`5..1000` chars for both resolve & reject), confirm dialog on Reject.
3. **UI (`admin_issue_moderation_page.dart` + `issue_report_detail_sheet.dart`):**
   - Light Lavender `GlassCard` layout: status tabs with counts, filter bar, paginated report list, and detail sheet showing student note **above a read-only question preview** (using `flutter_math_fork` for LaTeX), reporter link (`ADM-04`), `Edit Question` deep link (`ADM-12`), and multiline resolution box.
   - Errors always shown in rose `ErrorState`/inline banner (never green).
4. **Backend prerequisites (Wave 0 / `ADM-21`, owner approval):**
   - Fix orphan resolution write (`:1602` → fetch full report or `404`; never `set` partial resolution-only docs) (`ADM18-GAP-01`).
   - Add `order_by created_at DESC` + validated filters + pagination + indexes; remove volatile memory merge in deployed envs (`ADM18-GAP-02`).
   - Enforce note on reject, `409` on already-closed reports, fix response `status` collision (`report_status` field), add `GET /api/superadmin/questions/{id}` (or snapshot) (`ADM18-GAP-03`/`04`).
   - Fix intake validation/dedupe (`STU20-GAP-01`/`02`) and add `GET /api/cpyqb/reports/mine` + reporter notification (`STU20-GAP-04`).
5. **Web fixes (`SuperAdminQuestions.tsx` `PyqReportsPanel:970-1080` → dedicated `/superadmin/issues`):**
   - Move moderation to its own route/tab with status filters, pagination, clickable question preview/editor link, visible `student_id`, **rose error banner** (`:1030`), labeled multiline note, Reject confirmation, and Light Lavender theme (`ADM18-GAP-03`/`06`).
   - Wrap endpoints in `superadmin/api.ts` (`ADM00-GAP-05`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| **1** | **Fix orphan resolution & re-resolution (`ADM18-GAP-01`, `ADM18-GAP-04`):** Never `set()` partial resolution-only docs (`404` if report missing; dry-run migration for any existing partial docs); require note on both resolve & reject; return `409` if already closed; separate `report_status` from boolean `status` in response | Zero data loss on resolution and no silent overwrites | `ADM-00` approved; owner sign-off |
| **2** | **Paginate, sort & filter moderation queue (`ADM18-GAP-02`):** Add `order_by created_at DESC` + validated `status`/`reason`/`question_id`/`student_id` filters + composite indexes; remove volatile `_STATE` merge in deployed envs | Complete, newest-first, filterable queue beyond 200 reports | Step 1; test index deployment |
| **3** | **Harden intake & close reporter loop (`STU20-GAP-01`/`02`/`04`):** Validate `reason` enum + `note ≤ 1000`; dedupe open `(student_id, question_id)`; add `GET /api/cpyqb/reports/mine` and reporter notification on resolve | Clean queue and reporter-visible outcomes | `PAR-19`/`STU-23` Wave 0 coordination; `ADM-15` |
| **4** | **Build dedicated Web Issue Moderation page (`ADM18-GAP-03`, `ADM18-GAP-06`):** Move `PyqReportsPanel` out of `SuperAdminQuestions.tsx` into `/superadmin/issues` with question preview + `Edit Question` link, reporter context, rose error banner, labeled note + Reject confirm, `api.ts` wrappers, Light Lavender theme | Context-rich, accessible Web moderation | Steps 1–3 |
| **5** | **Build Flutter Issue Moderation & Student My Reports (and Parent tickets if approved, `ADM18-GAP-05`):** DTOs, repository, master-detail moderation UI, Student My Reports, tests | Complete Support & Issue Management on Android/iOS/tablet | `ADM-01` Steps 4–5, Steps 1–4 |

---

## J. Testing & Acceptance Criteria

| Scenario | Test Type | Steps / Input | Pass Criteria |
|---|---|---|---|
| Memory-only report resolution never loses fields | Backend integration | Seed report in memory-only store (or legacy partial state) → resolve | Either migrates **all** original fields (`question_id`, `student_id`, `reason`, `note`, `created_at`) or returns `404` — **never** writes a partial orphan doc (`ADM18-GAP-01`) |
| Re-resolution blocked | Backend API | Resolve `rep_1` → call `/resolve` again with different note | Second call → `409 Conflict`; original `resolved_by`/`resolved_at`/`resolution_note` unchanged (`ADM18-GAP-04`) |
| Reject requires note & response shape | Backend API + UI widget | `POST /resolve { status: "rejected", note: "" }`; valid resolve | Empty reject → `422`; response exposes `report_status: "resolved"` alongside boolean `status: true` (`ADM18-GAP-04`) |
| Queue pagination & newest-first >200 | Backend integration (read counter) | Seed 230 reports → `GET /pyq-reports?status=open&limit=25&offset=200` | Newest-first order; all 230 reachable; query uses `where`/`order_by`/`limit`, **not** `.limit(200)` full scan (`ADM18-GAP-02`) |
| Question preview & fix-and-resolve E2E | Web DOM + Flutter widget | Student reports wrong key → admin opens report → sees question & options → taps `Edit Question` → fixes → returns → resolves with note | Preview shows real statement/options/key; `PUT` preserves `published`/`contentType` (`ADM12-GAP-01`); report closes with full note; forced API error renders in **rose** (`ADM18-GAP-03`) |
| Intake dedupe & validation | Backend API | Student submits invalid `reason`, 2,000-char `note`, and 3 duplicate reports on same question | `422` on invalid reason/note; only one `open` report per `(student_id, question_id)` (`STU20-GAP-01`/`02`) |
| Reporter outcome visibility | Backend + Student widget | Admin resolves with note → student opens Help → My Reports | Student sees `resolved` + `resolution_note`; another student cannot read it (`403`) (`STU20-GAP-04`) |
| RBAC, responsive & Light Lavender | Backend security + golden | Parent/Student calls `/api/superadmin/pyq-reports*`; render at `360×800` & `1440×900` | `403` for non-admins; responsive Light Lavender master-detail UI (`ADM18-GAP-07`) |

---

## K. Gaps and Recommendations

### Confirmed Issues

1. **`ADM18-GAP-01` (P1 — Resolving a memory-only report writes an incomplete orphan Firestore document):**
   - **Evidence:** `resolve_pyq_report` (`superadmin_router.py:1585-1602`) falls back to `_CPYQB_STATE2["pyq_reports"]` when `pyq_reports/{id}` is absent in Firestore, then executes `doc_ref.set({"report_id": report_id, **resolution})` (`:1602`) — persisting **only** resolution fields and dropping `question_id`, `student_id`, `reason`, `note`, and `created_at` (`cpyqb_ctg_service.py:414-427`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `Backend/services/cpyqb_ctg_service.py`.
   - **Required fix:** Never create partial resolution-only docs; return `404` for unknown IDs and migrate any memory-only reports with their full payload.

2. **`ADM18-GAP-02` (P1 — Moderation queue hard-capped at 200, unsorted, unvalidated filter & merged with volatile worker memory):**
   - **Evidence:** `list_pyq_reports` (`superadmin_router.py:1534-1552`) runs `.limit(200).stream()` with no `order_by` or `offset`/cursor, merges `_CPYQB_STATE["pyq_reports"]` (`:1544-1548`), and accepts any `status_filter` string (`:1550-1551`).
   - **Affected files:** `Backend/routers/superadmin_router.py`, `firestore.indexes.json`.
   - **Required fix:** Query-level `order_by("created_at", DESC)` + validated filters + pagination + indexes; remove memory merge outside local dev.

3. **`ADM18-GAP-03` (P1 — Moderation panel buried in Question Bank lacks question preview, reporter context & status tabs, and styles errors green):**
   - **Evidence:** `PyqReportsPanel` (`SuperAdminQuestions.tsx:964, 970-1080`) renders below the CMS with no status tabs/pagination; shows plain-text `question {r.question_id}` (`:1041`, not previewable/clickable, while CMS loads only 50 questions `ADM12-GAP-03`); omits `r.student_id`; renders `setMsg("Failed: …")` (`:1007`) in **`text-emerald-300`** (`:1030`); single-line placeholder-only note input (`:1050-1055`); unconfirmed empty-note Reject (`:1064-1071`).
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`, `Frontend_Website/src/superadmin/api.ts`.
   - **Required fix:** Move to dedicated `/superadmin/issues` with question preview/editor deep link, reporter context, status tabs + pager, rose error alerts, and Reject confirmation.

4. **`ADM18-GAP-04` (P2 — Unvalidated/unduplicated intake, silent re-resolution, response `status` collision & no reporter outcome):**
   - **Evidence:** Intake `reason`/`note` unvalidated and duplicates allowed (`cpyqb_ctg_service.py:408-428`, `STU20-GAP-01`/`02`). `resolve_pyq_report` takes untyped `dict` (`:1558`), allows re-resolving closed reports (`:1585-1602`), and returns `{ "status": True, ..., **resolution }` (`:1609`) so boolean `status: true` **overwrites** `status: "resolved"`. No `GET /api/cpyqb/reports/mine` or resolution notification (`STU20-GAP-04`).
   - **Affected files:** `Backend/routers/{superadmin_router,marks_router}.py`, `Backend/services/cpyqb_ctg_service.py`.
   - **Required fix:** Validate/dedupe intake, require notes on both outcomes, return `409` on closed reports, fix response field collision, and expose reporter tracking + notification.

5. **`ADM18-GAP-05` (P2 — No general support / Parent ticket moderation channel):**
   - **Evidence:** `POST /api/cpyqb/questions/{id}/report` is Student-only (`403` for Parents, `PAR16-GAP-04`); no `support_tickets` model, categories, assignment, or SLA queue exists for billing, child-linking (`PAR04-GAP-02`), or account-access issues.
   - **Affected files:** `Backend/routers/` (new support router if approved), `Frontend_Website/src/superadmin/`, Flutter admin.
   - **Required fix:** Implement Parent/general ticketing only if approved (`PAR16-GAP-04` Step 6).

6. **`ADM18-GAP-06` (P2 — Dark Web moderation panel & unlabeled input accessibility gaps):**
   - **Evidence:** `PyqReportsPanel` (`SuperAdminQuestions.tsx:1014-1074`) uses `bg-slate-900/50`, `bg-slate-950`, `bg-slate-900`, `text-white`; note `<input>` (`:1050-1055`) relies on placeholder only.
   - **Affected files:** `Frontend_Website/src/superadmin/pages/SuperAdminQuestions.tsx`.
   - **Required fix:** Dedicated accessible Light Lavender moderation UI.

7. **`ADM18-GAP-07` (P1 — Flutter Support & Issue Management missing & missing orphan/pagination/moderation E2E tests):**
   - **Evidence:** No Flutter admin screens (`ADM00-GAP-01`). `test_phase6_exam_prep.py:75-124` seeds a Firestore report directly and tests happy-path resolve/note/RBAC — never testing memory-only orphan writes (`ADM18-GAP-01`), >200 pagination, or UI question-preview moderation.
   - **Affected files:** `Android_App/lib/features/superadmin/**` (new), `Backend/tests/`, `Frontend_Website/test/`.
   - **Required fix:** Implement Step 5 and the Section J test suite.

### Recommendations (Not Confirmed Bugs — Require Owner Decision)

- **Question snapshot on report:** Store a compact `question_snapshot` (`statementHtml`, `options`, `correctOption`, `contentType`) on each new `pyq_report` so moderators can still review reports even if the original question is later deleted.
- **Link fix revision to resolution:** Record `resolved_question_updated_at` (or `question_rev`) when resolving as `resolved` after an edit, so reporters and auditors can verify what changed.
- **Spam/abuse controls:** Rate-limit reports per student (e.g. 10/day) and collapse multiple open reports on the same `question_id` into one moderation thread with a reporter count.

---

## Unresolved Questions for Owner

1. **Dedicated route:** Approve moving Issue Moderation out of `SuperAdminQuestions.tsx` into its own `/superadmin/issues` destination (Web & Flutter)?
2. **Re-resolution policy:** Return `409 Conflict` on already-closed reports (recommended), with a separate explicit "Reopen" action if needed?
3. **Parent/general support tickets:** Include a categorized `support_tickets` queue (`PAR16-GAP-04`) in v1, or keep ADM-18 scoped to PYQ issue moderation + verified email escalation?
