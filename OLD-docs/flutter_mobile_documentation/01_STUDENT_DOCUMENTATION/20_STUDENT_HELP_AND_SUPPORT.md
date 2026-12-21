# Student Module — Help & Support (PYQ Issue Reporting, Moderation Loop & Support Center)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Help & Support (PYQ Question Issue Reporting, SuperAdmin Moderation Loop, Self-Help & Support Center Scope) |
| **Persona** | Student (submits question reports & seeks help); SuperAdmin (reviews/resolves/rejects `pyq_reports` — detailed in `ADM-18`); Parent (account/billing help — cross-ref `PAR-16`) |
| **Module ID** | `STU-20` |
| **Priority** | **P2** (content-quality loop incomplete: Flutter lacks Report Issue UI [`STU07-GAP-04`], unvalidated/unbounded report fields & no dedupe [`STU20-GAP-01/02`], admin list capped at 200 unsorted [`STU20-GAP-03`], no student report-status visibility [`STU20-GAP-04`], and **no general Help/FAQ/Ticket/Contact surface at all** [`STU20-GAP-05`]) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md` — account/OTP self-help), `STU-07` (`07_STUDENT_PYQS.md` — PYQ workspace hosting Report Issue), `STU-12` / `STU-16` (Hermes for *academic* doubts, not technical support), `STU-19` (notifications — needed to notify students when a report is resolved), `ADM-18` (SuperAdmin Support & Issue Management) |
| **Current implementation status** | **Backend:** `POST /api/cpyqb/questions/{id}/report` + SuperAdmin `GET /api/superadmin/pyq-reports` & `POST /api/superadmin/pyq-reports/{id}/resolve` implemented, but **`reason`/`note` are unvalidated & unbounded** (`STU20-GAP-01`), **no duplicate/rate-limit guard** (`STU20-GAP-02`), **admin list hard-capped at 200 without newest-first sort** (`STU20-GAP-03`), and **no student "My Reports" or resolution notification** (`STU20-GAP-04`) · **Web:** Report Question modal in `StudentPyqAndNcert.tsx` works; **no general Help/FAQ/Ticket page** · **Flutter:** **Mostly missing** — **no Report Issue button/method in `features/pyq`** (`STU07-GAP-04`) and **no Help & Support / FAQ / Contact / About screen, no `url_launcher`** (`STU20-GAP-05`) |
| **Source files analysed** | `Backend/routers/{marks_router,superadmin_router}.py`, `Backend/services/cpyqb_ctg_service.py`, `Frontend_Website/src/pages/student/StudentPyqAndNcert.tsx`, `Android_App/lib/features/pyq/presentation/pages/pyq_bank_page.dart`, `Android_App/pubspec.yaml`, `Android_App/lib/features/child/presentation/pages/{child_shell_page,child_test_instructions_page}.dart` |

---

## B. Module Purpose

- **Why it exists:**
  1. **Content quality loop:** Lets students flag broken PYQs (wrong answer key, typo/LaTeX formatting, unclear wording, duplicate, other) so SuperAdmins can review, fix, resolve, or reject them with an audit trail.
  2. **Self-help & support:** Gives students a safe place to resolve account/login issues (`STU-01`), understand platform features (FAQ), and reach human support for technical or billing problems that Hermes (academic-only) cannot solve.
- **Who uses it:** Authenticated students (Free and Premium); SuperAdmins moderate reports.
- **Expected outcome:** Every broken question reported by a student is validated, deduplicated, visible to admins (beyond 200 rows), and trackable by the reporting student — and students have an honest Help & Support screen instead of hunting for hidden contact options.

---

## C. Existing Application Analysis

### C.1 Student PYQ Issue Reporting (`marks_router.py:279-299`, `cpyqb_ctg_service.py:408-428`)
- **Endpoint:** `POST /api/cpyqb/questions/{question_id}/report` (default `200 OK`).
- **Authorization:** `resolve_student_actor` (`marks_router.py:130-141`) — **Student JWT only**; parents and SuperAdmins receive `403 "Only the student account can modify this record."`
- **Request model (`PyqReportRequest`, `marks_router.py:279-281`):**
  - `reason: str = Field(default="wrong_answer", description="wrong_answer | typo | unclear | duplicate | other")`.
  - `note: Optional[str] = None`.
  - **Confirmed P2 (`STU20-GAP-01`):** `reason` is a plain `str` — **not** a `Literal`/`Enum`, so arbitrary values are accepted; `note` has **no `max_length`** (unbounded payload).
- **Service behavior (`report_question`, `lines 408-428`):**
  - Looks up `question_id` in `questions_by_id`; if missing or `published == False`, raises `ValueError` → router maps to **`404 Not Found`**.
  - Builds `{question_id, student_id, reason, note: note or "", status: "open", created_at: ISO-UTC}`.
  - Writes `db.collection("pyq_reports").add(report)` (auto-ID) when Firestore is available; otherwise appends to in-memory `_STATE["pyq_reports"]` with `rep_<hex8>`.
  - Returns `{status: true, message: "Report submitted. Our team will review this question.", report: {...}}`.
  - **Confirmed P2 (`STU20-GAP-02`):** No check for an existing open report by the same `(student_id, question_id)` and no rate limiting — repeated taps/retries create duplicate open reports.

### C.2 SuperAdmin Moderation (`superadmin_router.py:1534-1605`, cross-ref `ADM-18`)
- **`GET /api/superadmin/pyq-reports?status=open|resolved|rejected|all`** (`get_current_superadmin`):
  - Streams `db.collection("pyq_reports").limit(200)` (`line 1542`) and merges any in-memory `_STATE["pyq_reports"]` not already in Firestore.
  - Filters by `status` in Python (default `"open"` per item if missing).
  - Returns `{status: true, totalCount, reports: [...]}`.
  - **Confirmed P2 (`STU20-GAP-03`):** Hard `.limit(200)` makes older reports unreachable once >200 exist, and results are **not sorted** by `created_at` (Firestore document-ID order, not chronological).
- **`POST /api/superadmin/pyq-reports/{report_id}/resolve`** (`get_current_superadmin`):
  - Body: `{status: "resolved" | "rejected", note?: string}`.
  - Validates `status` (`422` otherwise) and **requires non-empty `note` when `status == "resolved"`** (`422` otherwise).
  - Updates `status`, `resolution_note`, `resolved_by` (`_admin_actor`), `resolved_at`, `updated_at` on the Firestore doc (or updates in-memory report and persists a resolution record); returns `404` if unknown; writes `_log_audit(...)`.

### C.3 Student Visibility & General Support Surfaces (`STU20-GAP-04`, `STU20-GAP-05`)
- **No student report tracking:** There is **no** `GET /api/cpyqb/reports/mine` (or `/api/support/my-reports`) endpoint, and resolving a report emits **no notification** (`STU-19`). Students get a one-time toast (*"Report submitted…"*) and never learn the outcome.
- **Web (`StudentPyqAndNcert.tsx:195-211, 861-903`):** Implements a Report modal with 5 reason options (`wrong_answer`, `typo`, `unclear`, `duplicate`, `other`) and an optional note (`maxLength` not set on `<textarea>` either), showing `res.message` for 2 seconds.
- **Flutter (`Android_App/lib/features/pyq/presentation/pages/pyq_bank_page.dart`):**
  - Has `Bookmark` (`Icons.bookmark_border_rounded`, line 343), Submit, and Similar Questions actions — **no Report Issue action or data-source method** (`STU07-GAP-04`).
- **General Help & Support — Not Implemented Anywhere:**
  - **No backend endpoints** for support tickets, FAQs, feedback, or contact requests (verified across all `Backend/routers/*.py`).
  - **No Flutter Help & Support screen**, no FAQ accordion, no `mailto:`/support link, no `url_launcher` package in `pubspec.yaml`, and no app-version / About card in `ChildShellPage` or Student Profile (`STU-03`).
  - **Existing self-help alternatives:**
    - **Account / login / OTP / password issues:** `STU-01` (`Forgot Password`, OTP verification, session re-login).
    - **Academic doubts:** Hermes AI Mentor (`STU-16`) or Snap & Solve (`STU-13`) — explicitly *not* for technical/billing support.
    - **Broken PYQ content:** `POST /api/cpyqb/questions/{id}/report` (web only today).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Report Broken PYQ | Flag wrong answer, typo, unclear text, duplicate, or other issue on a question | Tap `Report` → pick reason + optional note → submit | Validated report saved to `pyq_reports` (`status: "open"`); duplicate submissions prevented | Backend & Web ready; **Flutter missing** | `POST /api/cpyqb/questions/{question_id}/report` | **Student JWT only** (Parent/Admin `403`) | Missing in Flutter (`STU07-GAP-04`); `reason` not enum-validated & `note` unbounded (`STU20-GAP-01`); no dedupe/rate limit (`STU20-GAP-02`) |
| SuperAdmin Report Queue | Review open question reports newest-first with full context | Admin opens Support/Issues → filters `open` | Paginated, chronological list beyond 200 reports | Partially implemented (P2) | `GET /api/superadmin/pyq-reports?status=` | SuperAdmin only | Hard `.limit(200)` & unsorted (`STU20-GAP-03`); merged with volatile in-memory `_STATE` |
| Resolve / Reject Report | Admin marks report resolved (with mandatory note) or rejected + audit log | Admin enters note → `Resolve` / `Reject` | Durable status update + `resolved_by`/`resolved_at` + `audit_events` | Fully implemented (admin) | `POST /api/superadmin/pyq-reports/{report_id}/resolve` | SuperAdmin only | Note required on resolve (`422` if empty); details in `ADM-18` |
| My Reported Issues & Outcome | Student views their past reports and admin resolution notes | Open Help & Support → `My Reports` | Shows `open` / `resolved` / `rejected` + `resolution_note`; notifies student on resolution | **Not implemented** | None (no student GET endpoint) | Student self | No endpoint or notification (`STU20-GAP-04`) |
| Account & Login Self-Help | Recover password, resend OTP, resolve session expiry | Login screen → `Forgot Password` / OTP help | Existing `STU-01` flows guide recovery | Fully implemented | `/api/auth/*`, `/api/verification/*` (`STU-01`) | Public / authenticated | Link from Help screen needed in Flutter |
| FAQ / Getting Started Guide | Browse common questions on tests, subscriptions, parent linking & AI tools | Open Help & Support → search/browse FAQs | Accurate, role-aware help articles | **Not implemented** | None (static bundled content or CMS needed) | Authenticated (or public) | No FAQ content or endpoint (`STU20-GAP-05`) |
| Contact Human Support / Technical Ticket | Submit a technical/billing bug with diagnostics & track status | Open Help & Support → `Contact Support` → describe issue → submit | Ticket persisted with status & reference ID; support team responds | **Not implemented** | None (no ticket API) | Student/Parent JWT | No ticket system (`STU20-GAP-05`); must not expose fake "24/7 chat" |
| About & Diagnostics | View app version, build number, environment & copy diagnostic info for support | Open Help & Support → `About` | Real package version/build + non-sensitive diagnostics copied to clipboard | **Not implemented** | Local device info (`package_info_plus` not in `pubspec.yaml`) | Authenticated | Missing (`STU20-GAP-05`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ReportQuestionSheet` (PYQ Workspace — `PyqBankPage`, `/child/pyq`)
1. **Screen name & purpose:** Modal bottom sheet / dialog launched from a PYQ question card so students can report content errors without leaving practice (`STU-07`).
2. **Entry point:** Flag icon button (`Icons.flag_outlined`, tooltip *"Report an issue with this question"*) in the PYQ question workspace action row alongside `Bookmark` (`pyq_bank_page.dart:343`) and `Similar Questions`.
3. **Navigation destination:** Dismisses back to the question on cancel or successful submit.
4. **UI layout (Light Lavender Luxury):**
   - Header: flag icon + `Report Question` + subtitle `{exam} {year} • {subject} • {chapter}`.
   - Reason selector (radio chips / dropdown): `Wrong answer key` (`wrong_answer`), `Typo / formatting issue` (`typo`), `Question is unclear` (`unclear`), `Duplicate question` (`duplicate`), `Other` (`other`).
   - Optional `Details` multiline `GlassTextField` (max 1,000 chars with counter; **required** when reason is `other` or `wrong_answer` to give admins actionable context — product recommendation; backend currently requires note only on admin resolve).
   - Primary gradient/rose-accent button `Submit Report` + `Cancel`.
5. **Buttons & actions:** Reason select, note input, `Submit Report` (disabled while submitting or if `other` with empty note), `Cancel`.
6. **Forms & validation:**
   - `reason` restricted to the 5 allowed enum values client-side (and enforced server-side per `STU20-GAP-01`).
   - `note` trimmed, `≤ 1,000` chars.
   - If the student already has an open report on this question, show *"You already reported this question — our team is reviewing it."* instead of creating a duplicate (`STU20-GAP-02`).
7. **Loading state:** `Submit Report` shows spinner; inputs disabled during request.
8. **Empty state:** N/A (modal).
9. **Error state:**
   - `404` (question unpublished/removed) → *"This question is no longer available."*
   - `403` → *"Only student accounts can submit question reports."*
   - Network failure → inline error; keep reason & note intact for retry.
10. **Success state:** Snackbar *"Report submitted. Our team will review this question."* + optional reference ID; sheet closes.
11. **Responsive & accessibility:** Bottom sheet on phone, centered 480 dp dialog on tablet; semantic labels on radio options; ≥48 dp submit target.
12. **API calls triggered:** `POST /api/cpyqb/questions/{question_id}/report`.
13. **Permissions:** Student JWT only.

### E.2 Recommended `HelpAndSupportPage` (Proposed — `/child/help`)
1. **Screen name & purpose:** Central self-help and support hub for students — **only listing capabilities that actually work**.
2. **Entry point:** `ChildShellPage` → `More` → `Help & Support` (`kChildMoreDestinations`); Student Profile (`STU-03`) → `Help & Support`.
3. **Navigation destinations:**
   - `Account & Login Help` → FAQ section + `/child/login` forgot-password flow (`STU-01`).
   - `Ask Hermes (Academic Doubts)` → `/child/mentor` (`STU-16`) — clearly labeled *"For study questions, not technical support"*.
   - `My Reported Questions` (once `STU20-GAP-04` endpoint exists) → list of own `pyq_reports`.
   - `Contact Support` (once ticket API or verified support email exists) → ticket form or `mailto:` via `url_launcher` (requires adding `url_launcher` to `pubspec.yaml` — verify before adding).
4. **UI layout (Light Lavender Luxury):**
   - Search bar `Search help topics…` (filters bundled/server FAQs).
   - Quick-action cards: `Account & Password`, `Tests & Submissions`, `Subscription & Payments` (`STU-18`), `AI Tools & Hermes`, `Report a Question Issue`.
   - `My Support Requests / Reported Questions` section (status pills `Open` / `Resolved` / `Rejected` + admin `resolution_note`).
   - `About eKLAVYA` card: app version & build (from `PackageInfo`), environment (never show secrets), `Copy Diagnostics` (app version, OS, device model, last error code — **no tokens, emails, or student IDs unless user consents**).
5. **Forms & validation (Contact Support form, if ticket API approved):**
   - Category (`Technical issue`, `Billing / Payment`, `Account access`, `Content feedback`, `Other`).
   - Subject (`5..120` chars), description (`20..2,000` chars), optional related `order_id` / `test_id`.
   - Honest expectation copy: *"Our support team reviews requests during business hours"* — never claim instant live chat or fake SLA.
6. **Loading / empty / error / success states:**
   - FAQ search empty → *"No matching articles — try 'password', 'test', or 'premium'."*
   - Ticket submit → loading spinner → success card with real `ticket_id` (never a fabricated ID); network error preserves draft.
7. **Responsive & accessibility:** Phone single column; tablet 2-column (categories left, articles/tickets right); semantic headings and ≥48 dp tiles.
8. **API calls triggered:**
   - Today: **none** (no support endpoints exist). Can render bundled offline FAQ content honestly labeled as app guide.
   - **PROPOSED — NOT IMPLEMENTED:** `GET /api/cpyqb/reports/mine`, `POST /api/support/tickets`, `GET /api/support/tickets/mine`, `GET /api/support/faqs`.
9. **Permissions:** Authenticated Student JWT (public FAQ/login-recovery links accessible pre-login where appropriate).

### E.3 PYQ Issue Reporting & Moderation Workflow

```mermaid
sequenceDiagram
    autonumber
    participant S as Student (Flutter / Web)
    participant API as FastAPI /api/cpyqb
    participant FS as Firestore (pyq_reports)
    participant ADM as SuperAdmin (/api/superadmin/pyq-reports)
    participant N as Notification Service (STU-19, proposed)

    S->>API: POST /api/cpyqb/questions/{question_id}/report { reason, note } (Student JWT)
    API->>API: resolve_student_actor (Parent/Admin -> 403)
    API->>API: Verify question exists & published (else 404)
    Note over API: [FIX STU20-GAP-01/02] Validate reason enum + note <=1000 chars;<br/>dedupe open (student_id, question_id)
    API->>FS: Add pyq_reports/{report_id} (status="open", created_at)
    API-->>S: 200 { status: true, message, report.report_id }
    ADM->>API: GET /api/superadmin/pyq-reports?status=open (SuperAdmin JWT)
    Note over ADM,FS: [FIX STU20-GAP-03] order_by created_at desc + cursor pagination (no 200 cap)
    API->>FS: Query pyq_reports where status == "open"
    API-->>ADM: Paginated reports (incl. question context)
    ADM->>API: POST /api/superadmin/pyq-reports/{report_id}/resolve { status: "resolved", note: "Fixed answer key" }
    API->>FS: Update status, resolution_note, resolved_by, resolved_at + audit_events
    API-->>ADM: 200 OK
    Note over S,N: [FIX STU20-GAP-04] Notify student + expose GET /api/cpyqb/reports/mine
    N-->>S: "Your report on {question_id} was resolved"
```

---

## F. API Documentation

### F.1 Existing Endpoints (Verified in Source)

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/cpyqb/questions/{question_id}/report` | **Student JWT only** (`resolve_student_actor`) | `{ reason: str = "wrong_answer" (desc: wrong_answer\|typo\|unclear\|duplicate\|other — **not enum-enforced**), note?: str (**no max_length**) }` | `200` → `{ status: true, message: "Report submitted. Our team will review this question.", report: { question_id, student_id, reason, note, status: "open", created_at, report_id } }` | `401`, `403` (Parent/Admin), `404` (question missing/unpublished), `422` (malformed JSON) | `ReportQuestionSheet` (`PyqBankPage`) | Keep sheet open with inline error; preserve note |
| `GET` | `/api/superadmin/pyq-reports` | **SuperAdmin JWT** (`get_current_superadmin`) | Query: `status?` (`open`\|`resolved`\|`rejected`\|`all`; default all) | `200` → `{ status: true, totalCount, reports: [...] }` (**max 200 Firestore docs, unsorted**) | `401`, `403` (non-SuperAdmin) | SuperAdmin Issues (`ADM-18`) | Retryable error |
| `POST` | `/api/superadmin/pyq-reports/{report_id}/resolve` | **SuperAdmin JWT** | `{ status: "resolved"\|"rejected", note?: string (**required non-empty when resolved**) }` | `200` → resolution payload + `_log_audit` | `401`, `403`, `404` (unknown report), `422` (invalid status or missing resolution note) | SuperAdmin Issues (`ADM-18`) | Inline validation error |

### F.2 Student-Facing Support Endpoints — **NOT IMPLEMENTED**

| Capability | Status | Notes |
|---|---|---|
| `GET` student "my reported questions" | **NOT IMPLEMENTED** | Students cannot read back their own `pyq_reports` or `resolution_note`. |
| Support tickets (`POST/GET /api/support/tickets*`) | **NOT IMPLEMENTED** | No ticket model, router, or admin queue exists. |
| FAQs (`GET /api/support/faqs`) | **NOT IMPLEMENTED** | No FAQ collection or endpoint; use bundled app-guide content until a CMS exists. |
| Feedback / Contact form | **NOT IMPLEMENTED** | No email/Slack/webhook relay or `url_launcher` link configured in Flutter. |

### F.3 Actual JSON Examples

**`POST /api/cpyqb/questions/q_jee_2024_ph_01/report` → `200 OK`:**
```json
{
  "status": true,
  "message": "Report submitted. Our team will review this question.",
  "report": {
    "question_id": "q_jee_2024_ph_01",
    "student_id": "child_123",
    "reason": "typo",
    "note": "Option B has an unrendered LaTeX fraction.",
    "status": "open",
    "created_at": "2026-12-15T12:05:00.123456+00:00",
    "report_id": "8f3a1c9d2e4b6a708192"
  }
}
```

**`POST /api/superadmin/pyq-reports/{report_id}/resolve` request:**
```json
{
  "status": "resolved",
  "note": "Verified against JEE 2024 official key; option B LaTeX corrected."
}
```

---

## G. Database Documentation

- **Client access:** `firestore.rules` denies all direct client SDK access; all reads/writes go through FastAPI.
- **Collections:**

| Collection | Document ID | Fields | Ownership & access | Known issues |
|---|---|---|---|---|
| `pyq_reports` | Firestore auto-ID (from `.add()`) or `rep_<hex8>` (memory fallback) | `question_id`, `student_id`, `reason`, `note`, `status` (`open`\|`resolved`\|`rejected`), `created_at` (ISO UTC string), `resolution_note?`, `resolved_by?`, `resolved_at?`, `updated_at?` | Created by Student (`student_id` = JWT `student_id`); read/resolved by SuperAdmin only | Unbounded `note` & arbitrary `reason` (`STU20-GAP-01`); duplicate open reports allowed (`STU20-GAP-02`); admin list capped at 200 & unsorted (`STU20-GAP-03`); no student read path (`STU20-GAP-04`) |
| `audit_events` (via `_log_audit`) | Auto-ID | Admin resolution action, actor, timestamp, target `report_id` | SuperAdmin audit trail (`ADM-17`) | — |
| `_STATE["pyq_reports"]` (in-memory fallback) | `rep_<hex8>` | Same report dict | Used only when Firestore is unavailable (`_try_get_db()` returns `None`) | Volatile across restarts; merged into admin list (`superadmin_router.py:1544-1548`) |

- **Indexes:** Currently no `where` filters on `pyq_reports` (admin streams `.limit(200)` and filters in Python). Adding student "My Reports" (`where("student_id", "==", uid)`) and admin filtered/sorted queries (`where("status", "==", s).order_by("created_at", descending=True)`) will require single-field and `status + created_at` composite indexes (`STU20-GAP-03/04`).
- **Local device state:** None (report drafts live only in the modal controller).

---

## H. Flutter Implementation Specification (No Code)

- **Add PYQ Report Issue to Flutter (`STU07-GAP-04`, `STU20-GAP-01`):**
  - In `features/pyq/data/datasources/pyq_remote_data_source.dart` (and domain repository), add `reportQuestion({required String questionId, required String reason, String? note})` → `POST /api/cpyqb/questions/{question_id}/report`.
  - Add `PyqReportReason` enum (`wrong_answer`, `typo`, `unclear`, `duplicate`, `other`) and `PyqReportResultDto` (`reportId`, `status`, `message`).
  - Add `Flag` `IconButton` in `pyq_bank_page.dart`'s question action row (next to `Bookmark` at line 343) opening `ReportQuestionSheet` with reason chips, 1,000-char note counter, in-flight guard, inline errors, and success snackbar.
- **Backend validation & dedupe (`STU20-GAP-01`, `STU20-GAP-02`):**
  - Change `PyqReportRequest.reason` to `Literal["wrong_answer", "typo", "unclear", "duplicate", "other"]` and `note` to `Field(default=None, max_length=1000)`.
  - In `report_question`, check for an existing `status == "open"` report for `(student_id, question_id)`; if present, return `200` with `{duplicate: true, message: "You already reported this question…", report_id}` (or `409` — choose one contract and keep web/Flutter consistent).
- **Admin queue scale (`STU20-GAP-03`):**
  - Replace `.limit(200)` + Python filter with Firestore `where("status", "==", status).order_by("created_at", direction=DESCENDING).limit(limit)` + cursor pagination, and add the composite index to `firestore.indexes.json`.
- **Student report visibility (`STU20-GAP-04`):**
  - Add `GET /api/cpyqb/reports/mine` (Student JWT, `.where("student_id", "==", uid)` sorted newest-first, returning `report_id`, `question_id`, `reason`, `status`, `resolution_note`, `created_at`, `resolved_at`).
  - Emit an in-app notification (`STU-19`) when an admin resolves/rejects the student's report.
- **Help & Support screen (`STU20-GAP-05`):**
  - Add `/child/help` route and `More` → `Help & Support` entry in `kChildMoreDestinations`.
  - Ship a bundled, versioned FAQ/help guide covering: Account & Password (`STU-01`), Diagnostic Tests & CBT (`STU-09`/`10`), Subscription & Refunds (`STU-18`), AI Tools & Premium (`STU-12`/`16`/`17`), and How to Report a Question.
  - Add `My Reported Questions` once `GET /api/cpyqb/reports/mine` exists.
  - **Do not add a fake "Submit Ticket" button** until a real ticket endpoint (or verified support email via `url_launcher`, after checking/adding it to `pubspec.yaml`) is available.
  - Show real app version/build in an `About` card (add `package_info_plus` only after confirming it in `pubspec.yaml`; otherwise read from build-time `--dart-define` app version constants).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Backend (P2):** Enforce `reason` Literal/enum & `note` `max_length=1000` on `PyqReportRequest`; dedupe open `(student_id, question_id)` reports | Clean, bounded, deduplicated `pyq_reports` (`STU20-GAP-01/02`) | `STU-01` |
| 2 | **Backend (P2):** Add `GET /api/cpyqb/reports/mine` (Student-only) and emit resolution notification on admin resolve/reject | Students can track report outcomes (`STU20-GAP-04`) | Step 1; `STU-19` |
| 3 | **Backend (P2):** Paginate & sort `GET /api/superadmin/pyq-reports` newest-first with composite index | All reports reviewable beyond 200 (`STU20-GAP-03`) | Step 1 |
| 4 | **Flutter:** Add `reportQuestion` to PYQ data source/repository + `ReportQuestionSheet` (reason chips, note counter, in-flight guard, duplicate/error states) and Flag button in `PyqBankPage` | Mobile parity with web question reporting (`STU07-GAP-04`) | Step 1; `STU-07` |
| 5 | **Flutter:** Create `HelpAndSupportPage` (`/child/help` + `More` entry) with bundled role-aware FAQ, Account Recovery link (`STU-01`), Hermes academic-help link (`STU-16`), and `My Reported Questions` list | Honest, functional student Help & Support hub (`STU20-GAP-05`) | Steps 2, 4 |
| 6 | **Support channel decision (owner):** Choose verified support email (`url_launcher` `mailto:`) or implement real support-ticket API before showing `Contact Support`; add `About` version/diagnostics card | No dead or fake support buttons (`STU20-GAP-05`) | Owner decision; check `pubspec.yaml` before adding plugins |
| 7 | **Theme & a11y:** Light Lavender Luxury cards/sheets, responsive tablet layout, semantic radio groups & status pills | Consistent, accessible help experience | Phase 5 theme |
| 8 | **Execute full test matrix (§J)** on isolated test accounts + separate test Firestore project | All §J criteria pass | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student reports a PYQ (`reason: "typo"`, note) from Flutter | **Positive E2E** | `POST /report` returns `200`; doc in `pyq_reports` with `status: "open"` and JWT `student_id`; success snackbar shown |
| Student submits invalid `reason` (`"hack"`) or `note` > 1,000 chars | **Validation (P2)** | `422 Unprocessable Entity` (after `STU20-GAP-01` fix); nothing written |
| Student taps `Submit Report` twice / retries same question while open | **Idempotency / Dedupe (P2)** | Only one `open` report exists for `(student_id, question_id)`; UI shows *"Already reported"* (`STU20-GAP-02`) |
| Parent or SuperAdmin JWT calls `POST /api/cpyqb/questions/{id}/report` | **RBAC** | `403 "Only the student account can modify this record."` |
| Report nonexistent or unpublished `question_id` | **Negative** | `404 Not Found`; sheet shows clear message |
| Student views `My Reported Questions` → admin resolves with note | **Moderation loop (P2)** | Student sees `resolved` + `resolution_note` and receives an in-app notification; other students cannot read it (`STU20-GAP-04`) |
| Admin marks `resolved` with empty `note`; invalid status `"closed"` | **Admin validation** | `422` for both; report remains `open` |
| >250 reports in `pyq_reports` | **Admin scale (P2)** | Admin queue paginates and returns newest-first across all pages — none hidden by `.limit(200)` (`STU20-GAP-03`) |
| Non-SuperAdmin calls `/api/superadmin/pyq-reports*` | **RBAC** | `403 Forbidden` |
| Student opens `Help & Support` from `More` | **Navigation / Content** | `/child/help` opens; FAQ search filters real articles; Account Help links to working `STU-01` recovery; **no dead Contact/Ticket buttons** (`STU20-GAP-05`) |
| Airplane mode during report submit | **Network failure** | Inline error; reason & note preserved for retry |
| Unauthenticated request to `/report` or `/reports/mine` | **Auth** | `401` → login flow (`STU-01`) |
| Phone 360×800 & tablet 1024×768 | **Responsive / a11y** | Sheet/dialog fits without keyboard overflow; radio options and status pills announced |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU20-GAP-01 (P2 — Unvalidated `reason` and unbounded `note` on PYQ reports):**
   - **Evidence:** `PyqReportRequest` (`marks_router.py:279-281`) declares `reason: str` (only a description mentions allowed values) and `note: Optional[str] = None` with no `max_length`. Web `<textarea>` (`StudentPyqAndNcert.tsx:880-885`) also has no `maxLength`.
   - **Impact:** Arbitrary reason strings and oversized notes can be stored in `pyq_reports`.
2. **STU20-GAP-02 (P2 — No duplicate-report or rate-limit guard):**
   - **Evidence:** `report_question` (`cpyqb_ctg_service.py:408-428`) unconditionally calls `db.collection("pyq_reports").add(report)` on every request.
   - **Impact:** Double-taps, retries, or repeated submissions flood the admin queue with identical open reports.
3. **STU20-GAP-03 (P2 — SuperAdmin report list hard-capped at 200 and unsorted):**
   - **Evidence:** `list_pyq_reports` (`superadmin_router.py:1542-1552`) streams `.limit(200)` without `order_by`, then filters in Python.
   - **Impact:** Once more than 200 reports exist, older reports become invisible to admins, and new reports aren't reliably surfaced first.
4. **STU20-GAP-04 (P2 — No student visibility into report status or resolution):**
   - **Evidence:** `marks_router.py` exposes only `POST /cpyqb/questions/{id}/report`; there is no student `GET` for `pyq_reports`, and `resolve_pyq_report` (`superadmin_router.py:1555-1605`) does not notify the reporter.
   - **Impact:** Students never learn whether a wrong answer key they flagged was fixed.
5. **STU20-GAP-05 (P2 — General Help & Support, FAQ, Tickets, Contact & About are entirely unimplemented):**
   - **Evidence:** Zero support/FAQ/ticket endpoints in `Backend/routers/`; no Help screen or `More` entry in `child_shell_page.dart:19-25`; no `url_launcher` or `package_info_plus` in `Android_App/pubspec.yaml`.
   - **Impact:** Students with technical, billing, or account issues (beyond self-serve password reset) have no in-app support path.
6. **STU07-GAP-04 (P1/P2 — Flutter missing PYQ Report Issue UI):**
   - **Evidence:** `pyq_bank_page.dart` has Bookmark/Similar/Submit actions but no Flag/Report action or `reportQuestion` Dart method (already recorded in `07_STUDENT_PYQS.md`).
   - **Impact:** Mobile students cannot report broken questions at all.

### Recommendations (Not Confirmed Bugs)
- Start Help & Support with **honest bundled FAQs + Account Recovery + My Reported Questions**; only add a `Contact Support` button once a real ticket API or verified support mailbox is configured.
- Require a short note when reporting `wrong_answer` so admins can verify against official keys faster, and show students the official-key verification status when resolved.
- Never route technical/billing support questions to Hermes as a substitute for human support — Hermes's SOUL prompt is scoped strictly to exam syllabus tutoring (`STU-16`).
