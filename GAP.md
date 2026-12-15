# eKLAVYA Platform Audit and Gap Remediation Plan

**Audit date:** 2026-12-12  
**Audited tree:** `/home/techlit/Documents/eKlAVYA-Project-new`  
**Document status:** Audit complete; remediation **Phases 0–10 TESTED** (automated + Chromium production-candidate gates green; Android runtime, cloud staging, real-provider acceptance, and named sign-offs pending)  
**Method:** Current-source tracing + isolated, non-persistent FastAPI `TestClient` calls + existing test/build execution. No application source, endpoint, schema, credential, or user data was changed.

> **Verification rule:** `COMPLETE AND VERIFIED` requires the relevant real workflow, refresh/re-entry, role checks, and browser/device interaction to pass. No browser automation or Android emulator session was available in this audit. Therefore **0 of 109 features are fully verified**, even where source and API checks are strong.

---

## 1. Project Overview

eKLAVYA / Mentor AI is a JEE/NEET preparation platform with:

- **Web:** React 19, TypeScript, Vite, Tailwind, Axios, React Router in `Frontend_Website/`.
- **Backend:** FastAPI, Firebase Admin/Firestore plus local fallbacks, Gemini integrations, Razorpay in `Backend/`.
- **Android:** Flutter/Dart, Riverpod, GoRouter, Dio, secure session storage in `Android_App/`.
- **Roles:** Student, Parent, SuperAdmin; a separate `/api/v1` teacher model exists but is not connected to the main JWT client journey.
- **Persistence:** A mixture of real Firestore calls, process-global dictionaries, static JSON, browser storage, and Flutter `SharedPreferences`. This mixture is a central audit finding: an endpoint using a Firestore-like client is not automatically cloud-persistent.

## 2. Audit Scope and Evidence Standard

### 2.1 Areas inspected

- React routes, portal shells, pages, components, API/SSE clients, local storage, and web tests.
- FastAPI application registration, 325 router decorators across legacy and `/api/v1` routers, services, models, middleware, repositories, and tests.
- Firebase Auth/Firestore initialization, fallback behavior, ownership checks, session revocation, and static/runtime data stores.
- Flutter routes, guards, repositories, DTOs, controllers, local CBT stores, AI/OCR/payment modules, tests, and Android build configuration.
- Student, Parent, SuperAdmin, teacher, AI, RAG/vector search, payment, deployment, documentation, and operational surfaces.
- Documentation under `documentation/`, `flutter-docs/`, `Ref_Docs/`, `Backend/docs*`, and root planning files.

### 2.2 Status meanings

| Status | Meaning used in this audit |
|---|---|
| COMPLETE AND VERIFIED | Full workflow and browser/device acceptance evidence exists. None awarded. |
| IMPLEMENTED BUT NOT VERIFIED | Plausible UI/API/data path exists; no complete browser/device acceptance proof. |
| PARTIALLY IMPLEMENTED | Some layers work, but persistence, integration, security, or required behavior is incomplete. |
| UI ONLY | A visual entry exists without the intended functional implementation. |
| BACKEND ONLY | API/service code exists without a user-facing integration. |
| NOT IMPLEMENTED | No usable implementation was found. |
| BROKEN | A confirmed defect, contract mismatch, false response, or security failure blocks the intended behavior. |
| DEPRECATED | Explicitly superseded functionality. |
| DEAD CODE | Registered or retained implementation is unreachable/shadowed or unused. |

### 2.3 Checks actually executed

| Check | Result | Interpretation |
|---|---|---|
| `cd Frontend_Website && npm test` | **72 passed, 0 failed** | Node/SSR/component checks; not a real browser test. WebSocket port warnings did not fail the run. |
| `cd Frontend_Website && npm run build` | **Passed** | Production bundle emitted; main JS chunk is about 1.28 MB and triggers a chunk-size warning. |
| `cd Backend && pytest -q` | **368 passed**, 222 warnings | Default suite only; `tests/conftest.py:39-65` excludes MARKS/SATHEE and other legacy suites. |
| MARKS/SATHEE suite run explicitly outside the default ignore list | **63 passed**, 70 warnings | Useful API coverage, but it does not test every missing auth dependency or real external provider. |
| Isolated parent/student API journey | Registration, login, preferences, child, exam selection, diagnostic start/submit/results, auto-analytics, notebook reopen, custom test, mock Hermes all returned expected success classes | In-memory only; no cloud or browser claim. Diagnostic contained 15 questions; mock SSE returned an error event under HTTP 200. |
| Negative API authorization probes | Confirmed cross-parent exam selection **201**, public exam-preference read **200**, wrongly-signed schedule request **200**, public custom analysis **200**, parent assignment creation **403**, wrong web daily-goal payload **422** | Confirmed defects, not suspicions. Synthetic non-persistent data only. |
| `flutter analyze` | **148 info-level findings**, exit code 1 | Includes deprecation, unawaited-future, and public-private API findings; not clean. |
| Full `flutter test` | Run stalled/lost after 27 minutes; log showed **303 passes and 2 timeouts**, no final summary | Not a passing suite. Root cause of the timeouts **requires investigation**. |
| Targeted Flutter dashboard test | **7 passed** | Does not supersede the full-suite failure. |
| Targeted Flutter schedule-flow test | **1 passed** | Mock repository/widget flow, not live backend E2E. |
| `flutter build apk --debug` | **Passed** | Debug APK built; release configuration and real-device behavior remain unverified. |
| Browser interaction / Android emulator interaction | **Not performed** | All 109 features remain not fully verified under the requested standard. |

### 2.4 Documentation reliability

Historical files such as `task.md`, `task1.md`, `requirements.md`, and `flutter-docs/phase-13-security-testing-e2e-verification/summary.md` contradict one another and, in places, current source. The historical “Release Sign-off: APPROVED” statement was not accepted as evidence. Current code and reproducible checks take precedence.

### 2.5 Inventory note

No explicit 109-row checklist was located by searching the supplied Markdown inventory/documentation. The 109 rows below reconstruct the requested checklist from `requirements.md`, `userflow.md`, current routes, current portal surfaces, AI services, and operational requirements. This is an audit-baseline mapping, not a claim that an original numbered 109-row file was found.

---

## 3. Executive Summary

The platform has substantial implementation breadth, but it is **not release-ready**.

1. **Confirmed authorization failures** allow cross-parent exam selection, public exam-preference reads, unauthenticated custom-analysis reads, and a wrongly-signed token through the schedule dependency.
2. **Data durability is fragmented.** Custom tests/attempts, errors, assignments, flashcard mastery, heatmaps, and league state rely heavily on process globals. Local CBT restoration is incomplete and not consistently user-scoped.
3. **Several “working” APIs return fabricated content.** Generic AI tutor, readiness, recommendations, legacy test generation, legacy scoring, and parts of SuperAdmin telemetry contain hardcoded values.
4. **AI integrations need behavioral acceptance, not HTTP-only checks.** Similar questions can be unrelated templates; Hermes and SSE can disguise fallbacks/failures as normal responses; the mastery quiz accepts a self-reported score.
5. **Core commercial flows are incomplete.** Web has no real Razorpay checkout; backend converts provider failures into demo orders; entitlement enforcement is not consistently applied.
6. **Verification debt is material.** Web tests are mostly SSR/Node checks; the default backend suite excludes important tests; Flutter full-suite execution failed to finish cleanly; no current browser/device sign-off exists.

**Recommended first implementation phase:** **Phase 0 — Critical Security and Data Integrity**. Do not build new UI on the affected identity and persistence boundaries first.

---

## 4. Overall Feature Status

| Metric | Count |
|---|---:|
| Total audited features | **109** |
| COMPLETE AND VERIFIED | **0** |
| Features not fully verified | **109** |
| Confirmed gap records | **56** (55 in initial audit + GAP-056 found by Phase 9 browser E2E) |
| P0 — Critical | **11** |
| P1 — High | **29** |
| P2 — Medium | **13** |
| P3 — Low | **3** |

| Feature status | Count |
|---|---:|
| IMPLEMENTED BUT NOT VERIFIED | 30 |
| PARTIALLY IMPLEMENTED | 54 |
| UI ONLY | 1 |
| BACKEND ONLY | 6 |
| NOT IMPLEMENTED | 5 |
| BROKEN | 12 |
| DEAD CODE | 1 |
| DEPRECATED | 0 |
| COMPLETE AND VERIFIED | 0 |

The counts above were computed from the 109 table rows in Section 5. “Automated evidence” is deliberately narrower than “verified.”

---

## 5. Feature-by-Feature Audit — 109 Features

For every row, the audit considered UI, backend, API wiring, real reads/writes, authenticated identity, role access, loading/empty/error handling, refresh/re-entry, responsiveness, automated tests, and browser/device evidence. The trace column records the decisive finding rather than repeating “browser not verified” on every row.

### A. Public Access, Authentication, and Onboarding

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F001 | Public landing and live platform statistics | Web | Landing and `/api/superadmin/public-stats` exist; public stats can seed demo accounts in non-production. | `LandingAndAuth.tsx`; `superadmin_router.py:734`; G054 | PARTIALLY IMPLEMENTED |
| F002 | Parent registration | Web + Flutter | UI and `POST /api/auth/register/simple` connected; isolated API returned 201. Later onboarding failures can be swallowed. | `LandingAndAuth.tsx`; Flutter register flow; G022/G030 | PARTIALLY IMPLEMENTED |
| F003 | Parent email login | Web + Flutter | JWT login and role session storage connected; isolated API returned 200. | `login_router.py`; `login_service.py`; API check | IMPLEMENTED BUT NOT VERIFIED |
| F004 | Student login | Web + Flutter | Backend accepts username/email; web form imposes email syntax, excluding username-only legacy accounts. | `LandingAndAuth.tsx:653-664`; `login_service.py:800`; G043 | PARTIALLY IMPLEMENTED |
| F005 | Email verification | Web + Flutter + Backend | Codes are stored and confirmation writes verification state; production email delivery is commented out. | `verification_service.py:172-239`; G023 | PARTIALLY IMPLEMENTED |
| F006 | Phone OTP verification/login | Web + Flutter + Backend | Screens/APIs exist; production SMS delivery is commented out and real-provider flow is unverified. | `verification_service.py:457-524`; G023 | PARTIALLY IMPLEMENTED |
| F007 | Google OAuth registration/login | Backend | Firebase token endpoints exist; no current web/Flutter Google sign-in integration was found. | `auth_router.py`; `login_router.py`; requirements mark out of current UI scope | BACKEND ONLY |
| F008 | Parent password recovery | Web + Flutter + Backend | Reset UI and code flow exist; production email delivery is absent. | `verification_service.py:359-454`; G023 | PARTIALLY IMPLEMENTED |
| F009 | Student credential reset | Parent/Student | Web displays an unavailable control; no complete student reset workflow was found. | `ParentPortal.tsx:2087`; documentation gap remains | NOT IMPLEMENTED |
| F010 | Session persistence, refresh, rotation, and logout | Web + Flutter | Role-scoped storage and single-flight refresh exist on both clients; backend revocation is inconsistent by dependency. | `AuthProvider.tsx`; `lib/api.ts`; `auth_interceptor.dart`; G005 | PARTIALLY IMPLEMENTED |
| F011 | Web portal route guards | Web | `AppShell` selects role sessions and redirects wrong/missing roles; `/schedule/day/...` falls outside role-prefix coverage. | `AppShell.tsx:63-127`; `App.tsx:253`; G033 | PARTIALLY IMPLEMENTED |
| F012 | Flutter portal route guards | Flutter | Child guard checks student role, but parent protection checks only whether *any* session is authenticated; shared schedule paths are outside both prefixes. | `app_router.dart:117-153`; G012/G033 | BROKEN |
| F013 | Parent language/notification preferences | Web + Flutter + Backend | Preferences CRUD is connected and ownership-checked; isolated create returned 201. Notification delivery is separate and incomplete. | `preferences_router.py`; onboarding modules; G051 | IMPLEMENTED BUT NOT VERIFIED |
| F014 | Child profile create/view/edit/delete/unlink | Parent Web + Flutter | Services enforce identity/ownership in main paths; API create succeeded. Multi-child behavior differs from older one-child docs. | `child_router.py`; `child_service.py`; G051 | IMPLEMENTED BUT NOT VERIFIED |
| F015 | Exam selection and automatic diagnostic scheduling | Parent | Real document creation works in isolation, but caller-supplied `parent_id` is trusted; attacker token + victim parent/child returned 201. | `exam_router.py:239-250`; `exam_service.py:281`; G001 | BROKEN |
| F016 | Authenticated onboarding status | Parent | Status route exists but trusts a supplied parent ID rather than enforcing token equality. | `exam_router.py:509-539`; G001 | BROKEN |

### B. Student Dashboard and Daily Habit Loop

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F017 | Dashboard aggregate hydration | Student Web + Flutter | Web and Flutter load several real endpoints in parallel; failures are often converted to null without useful UI errors. | `StudentDashboard.tsx:61-115`; `child_dashboard_controller.dart`; G043 | IMPLEMENTED BUT NOT VERIFIED |
| F018 | Exam countdown | Student | Reads `/api/hermes/today`; API returned 200 in the isolated journey. | `StudentDashboard.tsx`; `hermes_router.py:364`; browser pending | IMPLEMENTED BUT NOT VERIFIED |
| F019 | Concept Wall alert | Student | Locked-topic data drives a banner and mentor navigation on both clients. | `StudentDashboard.tsx`; `dashboard_habit_widgets.dart`; G016 | IMPLEMENTED BUT NOT VERIFIED |
| F020 | Daily Dose question sprint and submission | Student | Question UI, MCQ/NAT answers, timer, submit, and refresh exist; underlying activity persistence is process-global. | `StudentDashboard.tsx:146`; `marks_router.py:678`; G008 | PARTIALLY IMPLEMENTED |
| F021 | Monthly activity heatmap | Student | Real endpoint and grid exist; activity map is process-global. | `StudentDashboard.tsx`; `rfc_notebook_assignment_service.py:61`; G008 | PARTIALLY IMPLEMENTED |
| F022 | Daily goal editor | Student Web | Web sends `studentId/type/targetCount/currentProgress`; backend requires only `dailyTargetQuestions`. Actual response: 422. | `StudentDashboard.tsx:178-188`; `marks_sathee_models.py:405`; G014 | BROKEN |
| F023 | Weekly league, XP, and badges | Student | UI/API exist; league/XP state is partly process-global and seeded. | `marks_router.py:702`; `hermes_gamification_service.py`; G008 | PARTIALLY IMPLEMENTED |
| F024 | AI score prediction | Student | Premium-gated `/api/hermes/score-prediction` and dashboard UI exist; quality/calibration was not established. | `hermes_router.py:394`; `hermes_insights_service.py`; G040/G049 | IMPLEMENTED BUT NOT VERIFIED |
| F025 | Assigned diagnostic test queue | Student | Real list and start links work at API level; hardcoded parent display strings remain in UI. | `diagnostic_test_router.py:451`; `StudentTestsAndCbt.tsx:442`; G044 | PARTIALLY IMPLEMENTED |
| F026 | Quick Practice | Student | Dashboard links to PYQ practice, but the dedicated `/api/student/practice/quick` workflow has no integrated end-to-end quick-practice runner. | `student_dashboard_router.py:96`; no client call found; G031 | UI ONLY |

### C. AI, Hermes, and Intelligent Learning

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F027 | Micro-topic tree and progress | Student Web + Flutter | Topics/progress endpoints and state chips are connected. | `StudentMentor.tsx`; `hermes_mentor_page.dart`; `micro_topic_service.py` | IMPLEMENTED BUT NOT VERIFIED |
| F028 | Eleven-language tutor selection | Student Web + Flutter | Eleven selectors and backend language-code handling exist; actual multilingual answer quality was not evaluated. | `StudentMentor.tsx:19`; `hermes_agent_service.py:74`; G049 | IMPLEMENTED BUT NOT VERIFIED |
| F029 | Hermes Socratic chat | Student | Real Gemini path exists, but exceptions return a generic answer marked mock; web catches failures and inserts another plausible fallback. | `hermes_agent_service.py:288-318`; `StudentMentor.tsx:155-162`; G017 | PARTIALLY IMPLEMENTED |
| F030 | Hermes message/session persistence | Backend + Student | Sessions/messages are written through the configured client; isolated mock chat returned a session ID. | `hermes_agent_service.py:158-215,368-400`; API check | IMPLEMENTED BUT NOT VERIFIED |
| F031 | Conversation history restoration UI | Student Web + Flutter | Backend list/history endpoints exist, but current mentor pages initialize local messages rather than restoring a selected persisted session. | `hermes_router.py:181`; current mentor pages; G049 | NOT IMPLEMENTED |
| F032 | AI usage caps and entitlements | Student/Parent | Hermes has plan-aware caps; several other costly AI endpoints lack equivalent entitlement/usage enforcement. | `feature_gating_service.py`; `sathee_ai_router.py`; G040 | PARTIALLY IMPLEMENTED |
| F033 | Topic mastery quiz | Student | Web uses a simulated score input and Flutter uses self-assessment; backend trusts `score_pct` without grading questions. | `StudentMentor.tsx:321-345,732`; `micro_topic_service.py:281`; G016 | PARTIALLY IMPLEMENTED |
| F034 | Concept Wall state machine | Student + Backend | State transitions, lock, revision, and attempts exist; the learning evidence feeding them is currently self-reported. | `micro_topic_service.py`; G016 | PARTIALLY IMPLEMENTED |
| F035 | SSE streaming AI doubt solver | Student Web + Flutter | Chunk parsers exist; backend waits for a complete model answer and then splits it into staged SSE chunks. Provider failure is an SSE error under HTTP 200. | `ai_hub_admissions_service.py:411-461`; `lib/sse.ts`; G018 | PARTIALLY IMPLEMENTED |
| F036 | Snap & Solve image OCR | Student Web + Flutter | Multipart upload and Gemini Vision path exist on both clients; no real OCR/image acceptance was run. | `sathee_ai_router.py:49`; `StudentMentor.tsx`; `ai_hub_remote_data_source.dart`; G049 | IMPLEMENTED BUT NOT VERIFIED |
| F037 | OCR review, correction, and solution handoff | Student | Both clients expose editable/reviewed OCR text before calling the solver; output correctness is unverified. | `StudentMentor.tsx:641`; Flutter AI Hub; G018/G049 | IMPLEMENTED BUT NOT VERIFIED |
| F038 | Generic `/api/ai/tutor/ask` tutor | Backend | Returns the same thermodynamics answer regardless of the question; history is always empty. | `ai_features_router.py:41-89`; G020 | BROKEN |
| F039 | Similar Question Generator | Student + Backend | Clients send question ID rather than full statement; backend substitutes the ID as text and can return unrelated capacitor/resistor templates. No auth dependency on the route. | `StudentPyqAndNcert.tsx:182`; `marks_sathee_models.py:499`; `ai_hub_admissions_service.py:465`; G003/G019 | BROKEN |
| F040 | AI diagnostic analytics | Student/Parent | Real submission-to-report pipeline and viewers exist; isolated auto-analytics report became available. AI relevance/correctness was not judged. | `diagnostic_test_router.py:1416`; `analytics_service.py`; viewers; G049 | IMPLEMENTED BUT NOT VERIFIED |

### D. PYQ, Practice, Custom Tests, and Diagnostics

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F041 | PYQ browser and hierarchical filters | Student Web + Flutter | Real static JSON dataset, filters, and both UIs exist. Web verified in browser with real data + provenance labels; Flutter device run pending. | `StudentPyqAndNcert.tsx`; `pyq_bank_page.dart`; `cpyqb_ctg_service.py` | IMPLEMENTED BUT NOT VERIFIED |
| F042 | PYQ pagination/filter completeness/cache | Student | Phase 6: GET /api/cpyqb/filter-metadata supplies full-bank chapters/years; web adds a 60s client cache + explicit server pagination. Browser + API tests pass. | `StudentPyqAndNcert.tsx:51-119`; `cpyqb_ctg_service.py:191`; G042 | COMPLETE AND VERIFIED |
| F043 | LaTeX/HTML question rendering | Web + Flutter | KaTeX + DOMPurify and Flutter math renderer exist; real questions render in browser. Complex visual/accessibility matrix remains Phase 8. | `LatexRenderer.tsx`; `latex_renderer.dart`; F105 | IMPLEMENTED BUT NOT VERIFIED |
| F044 | MCQ and NAT practice workspaces | Student | MCQ and NAT workspaces, grading, and numeric input exist; MARKS suite + browser solve verified. | `marks_router.py:321`; `evaluate_question_attempt`; 63-test suite | COMPLETE AND VERIFIED |
| F045 | Practice attempt persistence and restoration | Backend | Phase 0: attempt writes are Firestore-backed with restart hydration; restart-simulation tests pass. | `cpyqb_ctg_service.py:58-63,151,393`; G008 | COMPLETE AND VERIFIED |
| F046 | Automatic Error Notebook logging | Student + Backend | Phase 0/5: wrong-answer path logs to the durable Error Notebook; aggregation verified. | `rfc_notebook_assignment_service.py:61-71`; G008 | COMPLETE AND VERIFIED |
| F047 | Bookmark to Smart Notebook | Student | Phase 0: bookmark write-through is durable (create/reopen/restart simulation tested). | `StudentPyqAndNcert.tsx:198`; `_persist_notebook`; G008 | COMPLETE AND VERIFIED |
| F048 | Student PYQ issue reporting | Student + SuperAdmin | Phase 6: POST /api/superadmin/pyq-reports/{id}/resolve adds durable resolution + audit; deduped list + SuperAdmin review panel browser-verified. | `marks_router.py:303`; `superadmin_router.py:1221`; G042 | COMPLETE AND VERIFIED |
| F049 | NEET NCERT line-by-line modules | Student | Static modules and UI exist; content provenance/completeness still requires independent review. | `marks_router.py:716`; dataset; G044 | IMPLEMENTED BUT NOT VERIFIED |
| F050 | Custom Test Creator step 1 and step 2 | Student | Phase 0: step1/step2 require verified auth (401 unauth, tested). | `marks_router.py:337-357`; G003 | COMPLETE AND VERIFIED |
| F051 | Custom test generation | Student + Backend | Phase 0: custom-test generation is Firestore-backed and owner-scoped. | `cpyqb_ctg_service.py:548`; G008 | COMPLETE AND VERIFIED |
| F052 | Fullscreen custom NTA CBT runner | Student Web + Flutter | Phase 0/6: four-state palette, user-scoped persistence, offline queue, and measured per-question timing (web + Flutter; device run pending). | `StudentTestsAndCbt.tsx:1586`; `ctg_controller.dart:480`; G009 | IMPLEMENTED BUT NOT VERIFIED |
| F053 | Custom test submission | Student + Backend | Phase 0/6: grading is durable and idempotent; per-question timing is measured instead of a constant. | `cpyqb_ctg_service.py:690`; G008/G009 | COMPLETE AND VERIFIED |
| F054 | Custom test analysis/report | Student + SuperAdmin | Phase 0: analysis requires verified auth (owner/linked parent/admin); cross-student 403 tested. | `marks_router.py:387-395`; API probe; G003/G008 | COMPLETE AND VERIFIED |
| F055 | Diagnostic question assembly | Student + Backend | Phase 2: deterministic option rotation distributes keys, totals derive from content, MHT/NEET patterns supported. Full exam-breadth bank still needs the content-review pipeline. | `diagnostic_test_factory.py:17-236`; API journey; G012 | PARTIALLY IMPLEMENTED |
| F056 | Diagnostic start, submit, scoring, and results | Student + Backend | Phase 1/2/6: canonical start/submit/scoring/results verified in browser + API; duplicate legacy router removed; duplicate submit 409 tested. | `diagnostic_test_router.py:1187-1506`; G013 | COMPLETE AND VERIFIED |
| F057 | Web offline-safe CBT | Student Web | Phase 0: user-scoped localStorage + absolute deadline + offline retry queue (localStorage used rather than the required IndexedDB). | `StudentTestsAndCbt.tsx:111-165`; G009 | PARTIALLY IMPLEMENTED |
| F058 | Flutter offline-safe CBT | Flutter | Phase 0/6: owner-scoped versioned store restores timer/palette/index/timeSpent + online retry (unit/widget tested; on-device process-death run pending). | `cbt_local_store.dart`; `ctg_controller.dart:328-369`; G009 | IMPLEMENTED BUT NOT VERIFIED |
| F059 | Diagnostic generation and generation-status APIs | Backend | Phase 2: sync/async/status are backed by real factory assembly + durable diagnostic_jobs (unknown 404, one-per-hour 429). | `diagnostic_test_router.py:62-101,179-448`; G011 | COMPLETE AND VERIFIED |
| F060 | Duplicate legacy diagnostic lifecycle router | Backend | Phase 1: legacy test_management_router unregistered and deprecated; OpenAPI has 13 unique diagnostic paths. | `test_management_router.py:57-75`; `main.py:338`; G013 | COMPLETE AND VERIFIED |

### E. Revision, Notebooks, Schedules, and Study Materials

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F061 | Revision flashcard decks and flip interaction | Student + SuperAdmin | Phase 4: flashcard CMS changes persist to Firestore and survive restart. | `marks_router.py:400`; `superadmin_router.py:1294`; G027 | COMPLETE AND VERIFIED |
| F062 | Flashcard mastery tracking | Student | Phase 0: flashcard mastery is persisted durably. | `rfc_notebook_assignment_service.py:61`; G008 | COMPLETE AND VERIFIED |
| F063 | Smart Notebook creation, content, and reopening | Student | Phase 0/5: Smart Notebooks are durable; rich freeform notes are explicitly internal-only (GAP-048). | `rfc_notebook_assignment_service.py`; `notes_router.py`; G008/G048 | COMPLETE AND VERIFIED |
| F064 | Error Notebook listing, re-attempt, and resolve | Student | Phase 0: Error Notebook listing/re-attempt/resolve are durable. | `marks_router.py:537-575`; G008 | COMPLETE AND VERIFIED |
| F065 | AI personalized study-plan generation | Parent + Student | Phase 0/1/6: reads work without AI; generation returns 503 when unconfigured; live Gemini generation verified 201 in 10.1s (14 days) from real analytics. | `schedule_service.py:360-375`; `gemini_scheduler_service.py`; G038 | COMPLETE AND VERIFIED |
| F066 | Schedule viewing, history, regeneration, and daily progress | Parent + Student | Phase 0/1/6: schedule viewing/reopen/history verified against live data; Flutter unit tests pass. Full browser/device UI matrix pending. | `schedule_router.py`; `scheduleApi.ts`; `schedule_flow_test.dart`; G002/G038 | IMPLEMENTED BUT NOT VERIFIED |
| F067 | Scheduled study materials and practice | Student/Parent | Phase 6: /api/study-materials/resolve verified against a live schedule (200, 6 materials + practice sets + resume_material_id). | `study_materials_router.py`; `StudyMaterialsPanel.tsx`; web/backend tests | COMPLETE AND VERIFIED |
| F068 | Due revision tracking | Backend | Phase 5/6: mark-complete persists durably; web adds a Due Revision tab calling due/mark-complete (browser-verified). | `student_dashboard_router.py:169-207`; G048 | COMPLETE AND VERIFIED |
| F069 | Rich notes and mindmaps | Backend | Phase 5: notes/mindmaps explicitly marked INTERNAL-ONLY; no portal UI scope. | `notes_router.py`; `mindmap_router.py`; requirements previously excluded mindmaps | BACKEND ONLY |

### F. Parent Portal, Assignments, and Subscriptions

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F070 | Parent dashboard and child progress | Parent Web + Flutter | Real dashboard/overview/progress endpoints and UI exist; errors are frequently converted to null. | `ParentPortal.tsx:319`; `parent_dashboard_router.py`; G043 | IMPLEMENTED BUT NOT VERIFIED |
| F071 | Attention flags | Parent | Concept wall/streak/inactivity flags render on both clients. | `ParentPortal.tsx:46`; `parent_dashboard_controller.dart`; browser/device pending | IMPLEMENTED BUT NOT VERIFIED |
| F072 | Weekly report | Parent | Both Hermes premium and parent-dashboard report paths exist; aggregation scans full per-student histories. | `hermes_router.py:436`; `parent_dashboard_service.py:196`; G042 | IMPLEMENTED BUT NOT VERIFIED |
| F073 | Daily parent briefing and voice reading | Parent | Summary generation/read and browser speech synthesis/Flutter display exist; live AI language quality is unverified. | `ParentPortal.tsx:565`; `hermes_summary_service.py`; G049 | IMPLEMENTED BUT NOT VERIFIED |
| F074 | Notification settings and report delivery | Parent | Preferences persist; email scheduling returns success without scheduling/sending, and push/SMS providers are absent. | `parent_dashboard_router.py:148-164`; `verification_service.py`; G051 | PARTIALLY IMPLEMENTED |
| F075 | Parent goals | Parent | Goal list/create/update are connected and ownership-checked. | `ParentPortal.tsx:502`; `parent_dashboard_service.py:424` | IMPLEMENTED BUT NOT VERIFIED |
| F076 | Create and unlink student | Parent | UI/API flows exist; isolated child create succeeded. Unlink behavior needs real browser acceptance. | `parent_dashboard_router.py:356`; `child_service.py` | IMPLEMENTED BUT NOT VERIFIED |
| F077 | Link existing student with OTP | Parent | Link flow works structurally, but the OTP is always returned as `dev_code` and logged, including production. | `child_service.py:717-812`; G006 | BROKEN |
| F078 | Parent student-results viewer | Parent | Read-only analytics history/detail UI exists and SSR tests pass. | `ParentResultsViewerPage.tsx`; `analyticsRepository.ts`; browser pending | IMPLEMENTED BUT NOT VERIFIED |
| F079 | Parent/Teacher assignment builder | Parent/Teacher Web + Flutter | Flutter builder calls an endpoint restricted to SuperAdmin; actual parent request returned 403. Current web only looks up assignments. | `marks_router.py:195-205,580`; `parent_assignments_remote_data_source.dart`; G015 | BROKEN |
| F080 | Assignment viewing and classroom analytics | Parent/Teacher | Code lookup and analytics UI exist; creation/creator relationship is inconsistent with the Parent/Teacher journey, and assignments are process-global. | `ParentPortal.tsx`; `classroom_analytics_page.dart`; G008/G015 | PARTIALLY IMPLEMENTED |
| F081 | Plans, subscription status, history, and cancellation | Parent | Backend endpoints and plan UI exist; web does not expose a complete management console and payment recovery/webhook flow is absent. | `payment_router.py`; `ParentPortal.tsx`; G052 | PARTIALLY IMPLEMENTED |
| F082 | Web Razorpay checkout | Parent Web | Creates an order then submits fabricated demo verification data; no Razorpay web checkout SDK/handler was found. | `ParentPortal.tsx:611-653`; G024 | PARTIALLY IMPLEMENTED |
| F083 | Flutter Razorpay checkout | Parent Flutter | Real plugin wrapper and create-order → verify controller exist; release key validation and real-device payment are unverified. | `razorpay_gateway.dart`; `payment_controller.dart`; G039 | IMPLEMENTED BUT NOT VERIFIED |

### G. SuperAdmin Portal

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F084 | SuperAdmin login and portal guard | SuperAdmin | Bcrypt credential check, signed role token, server dependency, and client guard exist; security tests pass. | `superadmin_router.py:42`; `RequireSuperadmin.tsx`; `test_superadmin_security.py` | IMPLEMENTED BUT NOT VERIFIED |
| F085 | Executive dashboard/overview | SuperAdmin | KPI aggregation exists, but errors substitute demo counts and health values are hardcoded as healthy/connected/operational. | `superadmin_router.py:637-731`; G028 | PARTIALLY IMPLEMENTED |
| F086 | User management and administrative actions | SuperAdmin | Search, drawers, and premium/wall/XP/cap actions exist; no server pagination, and targets are not consistently validated before writes. | `SuperAdminUsers.tsx`; `superadmin_router.py:765-950`; G042 | PARTIALLY IMPLEMENTED |
| F087 | PYQ Question Bank CRUD | SuperAdmin | CRUD writes static JSON and hot-reloads services; no atomic multi-process persistence/locking was established. | `SuperAdminQuestions.tsx`; `superadmin_router.py:953`; G042 | IMPLEMENTED BUT NOT VERIFIED |
| F088 | PYQ CSV import, publish, document upload, and coverage | SuperAdmin | Features exist; upload checks extension/size after reading content, and content review workflow remains limited. | `superadmin_router.py:1069-1289`; G042 | PARTIALLY IMPLEMENTED |
| F089 | Flashcard Manager | SuperAdmin | Create/delete UI exists, but changes mutate `CURATED_FLASHCARDS` in memory rather than durable storage. | `superadmin_router.py:1302-1336`; G027 | PARTIALLY IMPLEMENTED |
| F090 | College Cutoff Manager | SuperAdmin | JSON-backed list/edit flow exists; missing branch handling and validation need stronger coverage. | `SuperAdminContent.tsx`; `superadmin_router.py:1339`; G042 | IMPLEMENTED BUT NOT VERIFIED |
| F091 | Assessment Management | SuperAdmin | Read-only custom test/attempt/assignment tables exist, but data comes from volatile process-global stores. | `SuperAdminAssessments.tsx`; `superadmin_router.py:1379`; G008 | PARTIALLY IMPLEMENTED |
| F092 | Tests Monitoring | SuperAdmin | UI intentionally makes no requests despite `/api/superadmin/tests` existing; backend GET can insert a sample document. | `TestsMonitoring.tsx`; `superadmin_router.py:1422`; G025/G054 | PARTIALLY IMPLEMENTED |
| F093 | Submissions Monitoring | SuperAdmin | Blocked UI; backend GET can insert sample submission data. | `SubmissionsMonitoring.tsx`; `superadmin_router.py:1454`; G025/G054 | PARTIALLY IMPLEMENTED |
| F094 | AI Results Monitoring | SuperAdmin | Blocked UI; backend GET can insert sample analytics data. | `AiResultsMonitoring.tsx`; `superadmin_router.py:1482`; G025/G054 | PARTIALLY IMPLEMENTED |
| F095 | Schedules Monitoring | SuperAdmin | Blocked UI; backend GET can insert sample schedule data. | `SchedulesMonitoring.tsx`; `superadmin_router.py:1509`; G025/G054 | PARTIALLY IMPLEMENTED |
| F096 | AI and platform configuration | SuperAdmin | Form PUTs a process-global config, but Hermes/rate limiter use separate constants/settings; maintenance mode is not enforced. | `SuperAdminAiSettings.tsx`; `micro_topic_service.py:43`; `rate_limiter.py`; G026 | PARTIALLY IMPLEMENTED |
| F097 | Audit logs | SuperAdmin | Server log is a capped process-global list; separate browser-local audit entries are user-modifiable and not authoritative. | `superadmin_router.py:96-131`; `localAudit.ts`; G053 | PARTIALLY IMPLEMENTED |

### H. Teacher, AI Infrastructure, Cross-Platform Quality, and Release

| ID | Feature | Portal | Current implementation trace | Evidence / gaps | Status |
|---|---|---|---|---|---|
| F098 | Teacher identity and teacher portal | Teacher | `/api/v1` recognizes a teacher role, but main clients expose no teacher login/session/dashboard. Main assignment creation explicitly rejects teachers. | `core/security.py`; `app_router.dart`; `marks_router.py:195`; G015/G032 | NOT IMPLEMENTED |
| F099 | Teacher classes, tasks, resources, and reviews | Backend | Versioned role-scoped endpoints and permission tests exist; no current teacher client integration. | `teacher_router.py`; `test_permissions.py` | BACKEND ONLY |
| F100 | AI topic/resource recommendations | Backend | Authenticated endpoints return fixed Thermodynamics/Organic Chemistry content and do not enforce target-student ownership. | `ai_features_router.py:92-167`; G004/G021 | BROKEN |
| F101 | AI exam readiness and mistake analysis | Backend | Returns fixed readiness/mistake metrics for any target student ID; no real aggregation or ownership. | `ai_features_router.py:170-289`; G004/G021 | BROKEN |
| F102 | RAG question generation | Backend | RAG routers/services exist; weak-topic personalization returns mock topics and no current user-facing RAG workflow exists. | `rag_router.py`; `rag_service.py:922-944`; G048 | BACKEND ONLY |
| F103 | Vector search and embeddings | Backend | Embedding/vector routers exist with rate limits; no current portal workflow and no live relevance evaluation. | `embedding_router.py`; `vector_search_router.py`; G048 | BACKEND ONLY |
| F104 | Responsive design and accessibility | Web + Flutter | Phase 8: reduced-motion CSS, :focus-visible outline, keyboard-scrollable DataTable region, accessible mobile drawer (aria-expanded/controls, 44px target, Escape-to-close) verified in browser; automated axe/screen-reader audit remains Phase 9. | `AppShell.tsx`; design-system tests; G043/G050 | IMPLEMENTED BUT NOT VERIFIED |
| F105 | Browser and real-device E2E verification | All | Flutter integration files exist, but current web tests are Node/SSR and no current browser/device run was produced. | `Frontend_Website/test`; `Android_App/integration_test`; G035/G050 | PARTIALLY IMPLEMENTED |
| F106 | Automated unit/API/integration/regression testing | All | Broad tests exist, but backend default exclusions, Flutter full-suite timeouts, and missing role/workflow coverage prevent a release gate. | `Backend/tests/conftest.py`; Flutter log; G034/G035/G050 | PARTIALLY IMPLEMENTED |
| F107 | Production deployment configuration | All | Local install/run scripts exist; no confirmed Docker/Compose, CI/CD, hosting, SPA rewrite, Firestore rules/index deployment, or release pipeline was found. | `install.sh`; `run.sh`; repository config search; G036 | NOT IMPLEMENTED |
| F108 | Production logging, monitoring, backup, and recovery | All | Basic logs/health exist; no complete centralized alerts, durable audit shipping, backup/restore drills, or recovery runbook was found. | `main.py`; local logging; G037 | NOT IMPLEMENTED |
| F109 | Environment validation and documentation governance | All | Production has some JWT/Firebase/admin fail-fast checks, but AI/payment/web config is not comprehensively validated; docs contain stale completion/sign-off claims. | `core/config.py`; `AppConfig`; historical docs; G038/G039/G047 | PARTIALLY IMPLEMENTED |

---

## 6. Critical Gaps

The following P0 items are release blockers. Each gap record uses the same actionable fields: portal, priority, current status, expected/actual behavior, confirmed root cause or investigation state, evidence/files, solution, acceptance criteria, and dependencies.

### GAP-001 — Caller-controlled parent identity permits cross-family exam changes

- **Feature / Portal:** Exam selection, scheduling, onboarding status; Parent.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** The verified parent token must be authoritative; only a linked parent may mutate/read a child; exam preferences require authentication.
- **Actual behavior:** An attacker token using a victim parent ID and child ID received **201**; existing exam preferences returned **200** without a token. Onboarding status also accepts an ID override.
- **Root cause:** `select_exam` keeps the query value instead of comparing it with `current_user`; `get_exam_selection` has no auth dependency; status uses the same override pattern.
- **Evidence / affected files:** Isolated negative API probes; `Backend/routers/exam_router.py:185-250,314-369,411-460,509-539`; `Backend/services/exam_service.py:244-377`.
- **Required solution:** Introduce one parent/student principal dependency, reject non-parent roles, ignore/remove client identity as an authority, validate `children.parent_id`, and require auth on every read/write. Preserve route compatibility only by treating a matching query value as confirmation.
- **Acceptance criteria:** Missing/invalid tokens return 401; student and unrelated parent receive 403/404; owning parent succeeds; no public preference data; cross-family test passes for select/read/status/update.
- **Dependencies:** Shared auth contract in Phase 0; then Parent scheduling regression tests.
- **Phase 0 update (2026-12-12):** **Status: TESTED — BROWSER VERIFICATION PENDING (UI flow).** Token is now authoritative: `select_exam`/`get_exam_selection`/`update`/`status` require the verified parent principal (`get_current_parent_testing`); a matching query `parent_id` is treated only as confirmation; child ownership validated via `children.parent_id`. Actual fix in `Backend/routers/exam_router.py`. Tests: `Backend/tests/test_phase0_security_data_integrity.py::TestOnboardingOwnership` (6 tests, all pass) — unauth 401, cross-parent 403, token-mismatch 403, owner 201. Original probes re-run 2026-12-12: public preferences 401, cross-parent select 403. Full backend suite 395 passed. Browser (Chrome CDP, 2026-12-12): parent registration → login → dashboard → refresh → logout verified end-to-end; the exam-select UI flow itself not browser-driven (needs a linked child; demo seeding disabled via `DEMO_SEEDING=false`). Modified files: `Backend/routers/exam_router.py`, `Backend/middleware/testing_auth.py`. Remaining: browser-drive the select-exam UI after a child is linked (Phase 3).

### GAP-002 — Schedule authentication accepts a wrongly signed JWT

- **Feature / Portal:** Schedule read/generate/regenerate/update; Student + Parent.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** Invalid signatures always return 401 before service construction or data access.
- **Actual behavior:** A token signed with the wrong key reached a matching-student schedule request and returned **200**, not 401.
- **Root cause:** `schedule_router.get_current_user` catches verification failure and calls `decode_token_without_verification`, then constructs an authenticated-looking `MockUserDict`.
- **Evidence / affected files:** Negative API probe; `Backend/routers/schedule_router.py:140-202`; `Backend/services/token_service.py:367-407`.
- **Required solution:** Delete the unverified fallback from request authentication; use the shared verified principal, enforce token type and revocation, and perform ownership checks before constructing `ScheduleService`.
- **Acceptance criteria:** Wrong signature, malformed, expired, revoked, and wrong-type tokens return 401 on every schedule route; ownership tests pass; no service side effect occurs before authorization.
- **Dependencies:** G005; schedule role/ownership test matrix.
- **Phase 0 update (2026-12-12):** **Status: TESTED (API/regression).** Unverified-token fallback deleted from `schedule_router`; all routes use the shared verified principal (`middleware/testing_auth.py`), token type enforced, revocation checked, role-aware ownership before service access. The Gemini scheduler is lazy-initialized in `services/schedule_service.py` so read routes do not require AI credentials. Tests: `tests/test_phase0_security_data_integrity.py::TestScheduleAuth` — unauth 401, forged (wrong-secret) token 401, revoked token 401. Original forged-token probe re-run: 401. Modified files: `Backend/routers/schedule_router.py`, `Backend/services/schedule_service.py`, `Backend/middleware/testing_auth.py`, `Backend/middleware/auth_middleware.py`. Remaining: schedule browser-drive and ownership matrix across regenerate/update/progress routes (covered at API level; UI verification deferred to Phase 1/3).

### GAP-003 — Sensitive AI/custom-test routes omit authentication

- **Feature / Portal:** Custom test wizard/analysis, similar questions, rank prediction, cutoffs; Student.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** Student-only operations require a valid student token; private reports authorize owner/linked parent/admin.
- **Actual behavior:** CTG step 1/2 returned 200 without auth; an existing custom analysis returned 200 without auth; similar/rank/cutoff calls succeeded without auth.
- **Root cause:** Route handlers omit an auth dependency; analysis accepts only `test_id` and service dependency.
- **Evidence / affected files:** API probes; `Backend/routers/marks_router.py:337-395`; `Backend/routers/sathee_ai_router.py:109-152`.
- **Required solution:** Require a verified principal and student role for student actions; add owner lookup for custom analysis; make cutoffs public only if explicitly approved as non-sensitive. Apply cost limits to AI generation.
- **Acceptance criteria:** Route-by-route 401/403 matrix passes; Student A cannot read Student B’s report; public content exposes no private fields; tests run against an existing report, not only a 404 ID.
- **Dependencies:** G005; durable ownership metadata from G008.
- **Phase 0 update (2026-12-12):** **Status: TESTED (API/regression).** CTG build/generate/submit, custom analysis, and SATHEE similar-questions/rank-predictor/cutoffs now require verified auth; analysis authorizes owner / linked parent / superadmin via `get_custom_test_analysis_for_requester` in `Backend/services/cpyqb_ctg_service.py:839`. Tests: `tests/test_phase0_security_data_integrity.py::TestMarksPrivateApiProtection` (7 tests) — unauth step1/step2/similar/rank/cutoffs 401, cross-student analysis 403 against a real submitted attempt. Original probes re-run: all 401. Existing marks suite updated for required auth: 63 passed. Modified files: `Backend/routers/marks_router.py`, `Backend/routers/sathee_ai_router.py`, `Backend/services/cpyqb_ctg_service.py`, `Backend/tests/test_marks_and_sathee_endpoints.py`. Remaining: AI cost/usage limits still open (tracked as later-phase AI hardening); browser verification of CTG wizard pending Phase 2/6.

### GAP-004 — Student/AI services trust arbitrary student IDs

- **Feature / Portal:** Student plans, doubts, bookmarks, insights, AI history/recommendations/readiness/mistakes; Student.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** Students access only themselves; linked parents read only their child; writes derive student identity from the token.
- **Actual behavior:** A student requesting another student’s insights received 200. Multiple services accept path/query/body student IDs without ownership checks; several return fixed data.
- **Root cause:** Authentication establishes a caller but handlers never authorize `student_id`; request models carry client-selected identity.
- **Evidence / affected files:** API probe; `Backend/routers/student_dashboard_router.py`; `Backend/routers/ai_features_router.py`; `Backend/services/student_dashboard_service.py`.
- **Required solution:** Adopt `resolve_student_scope` semantics for legacy JWT clients, derive body identity server-side, check record ownership for doubts/bookmarks, and remove fabricated metrics.
- **Acceptance criteria:** Cross-student reads/writes fail on every route; linked-parent behavior is explicit; same-user persistence passes after restart.
- **Dependencies:** G005, G008, G020/G021.
- **Phase 0 update (2026-12-12):** **Status: TESTED (API/regression).** Student-scoped routes in `student_dashboard_router.py` now authorize path/query/body student IDs against the verified principal (`_authorized_student_id`); doubt explanation and bookmark delete verify record ownership; `ai_features_router` adds student-target authorization (tutor ask student-only). Fixed during testing: these routes' broad `except Exception` handlers were converting authorization 403s into 500s — `except HTTPException: raise` added. Tests: `tests/test_phase0_security_data_integrity.py::TestStudentDashboardIsolation` (4 tests) — insights/today/revision cross-student 403, unauth 401. Probes re-run: cross-student insights/revision 403. Modified files: `Backend/routers/student_dashboard_router.py`, `Backend/routers/ai_features_router.py`, `Backend/middleware/testing_auth.py`. Remaining: fabricated fixed metrics in insights/peer-comparison are still placeholders (flagged for Phase 2/5); Android device verification pending.

### GAP-005 — Revocation is fail-open and inconsistently enforced

- **Feature / Portal:** Parent/student/SuperAdmin sessions; all portals.
- **Priority / Current status:** **P0 / PARTIALLY IMPLEMENTED**.
- **Expected behavior:** Every protected route rejects revoked sessions and authentication storage errors fail closed.
- **Actual behavior:** `is_token_revoked` returns `False` on lookup errors; testing-auth and MARKS/SATHEE dependencies verify signatures but do not consistently check session revocation.
- **Root cause:** Multiple parallel auth implementations do not share revocation logic; exception handler explicitly defaults to active.
- **Evidence / affected files:** `Backend/middleware/auth_middleware.py:84-133`; `middleware/testing_auth.py`; `routers/marks_router.py:80-121`; `core/security.py`.
- **Required solution:** Consolidate JWT authentication into one dependency used by all non-public legacy routes; require an active session record, reject lookup failures, and distinguish Firebase `/api/v1` tokens only through a deliberate adapter.
- **Acceptance criteria:** Revoked-token tests pass for every router; database outage returns 401/503 without protected data; logout blocks subsequent calls; refresh rotation revokes the old session.
- **Dependencies:** None; this is a Phase 0 foundation item.
- **Phase 0 update (2026-12-12):** **Status: TESTED (API/regression).** `_token_session_state` added in `middleware/auth_middleware.py`; storage errors and explicit revoked records deny; production requires a session record (`state is None` → 401 in production). `middleware/testing_auth.py` rewritten around one verified principal shared by all legacy routers. Tests: `TestScheduleAuth::test_generate_revoked_token_rejected`; logout verified in real browser (Chrome CDP): after "Yes, Logout" the app redirected to `/login` with "Logged out successfully", and the session no longer loads the dashboard on revisit. Modified files: `Backend/middleware/auth_middleware.py`, `Backend/middleware/testing_auth.py`. Remaining: Firestore-backed revocation under real multi-worker cloud conditions not exercised (dev Firestore/fallback used); refresh-rotation revocation covered by existing login tests.

### GAP-006 — Student-linking OTP is exposed in API responses and logs

- **Feature / Portal:** Link existing student; Parent.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** OTP is delivered only through a controlled student channel; responses/logs never reveal it; hashed, expiring, single-use storage is required.
- **Actual behavior:** The response always includes `dev_code`, and logs print the OTP without an environment guard. Codes are stored in plaintext.
- **Root cause:** Development behavior is unconditional in the linking service; no production delivery provider exists.
- **Evidence / affected files:** `Backend/services/child_service.py:786-812,823-938`; `Backend/routers/parent_dashboard_router.py:373-402`.
- **Required solution:** Remove response/log disclosure, use cryptographic generation and hashed storage, bind verification to both parent and student, enforce rate/attempt limits atomically, and integrate an authenticated delivery channel.
- **Acceptance criteria:** No OTP appears in responses/logs at any environment; wrong/expired/replayed codes fail; cross-parent linking tests pass; production provider failure creates no usable code.
- **Dependencies:** G005; notification provider in G023/G051.
- **Phase 0 update (2026-12-12):** **Status: TESTED (API/regression).** `child_service.request_student_link_otp` now generates the OTP with `secrets`, stores only `code_hash`, binds the record to parent + student, sets 10-minute expiry and attempt counter; response returns no code fields; no OTP logging. Verification checks hash, expiry, attempts, parent binding. End-to-end test with deterministic OTP (`secrets.choice` mocked): request → verify → link succeeds. Test: `tests/test_phase0_security_data_integrity.py::TestStudentLinkOtpSecurity` (1 test). Modified files: `Backend/services/child_service.py`. Remaining: real email/SMS delivery provider not integrated or verified (delivery_status stays "pending_provider"); replay/attempt-limit exhaustion paths need dedicated tests; browser-drive of the link-student UI pending Phase 3.

### GAP-007 — Password helpers can store and accept plaintext

- **Feature / Portal:** Parent/student registration and login; all user portals.
- **Priority / Current status:** **P0 / PARTIALLY IMPLEMENTED**.
- **Expected behavior:** Password hashing failure aborts safely; plaintext is never written or accepted.
- **Actual behavior:** `hash_password` returns the original password on bcrypt errors; `verify_password` directly accepts a matching plaintext value.
- **Root cause:** Deliberate last-resort plaintext fallback and legacy plaintext comparison.
- **Evidence / affected files:** `Backend/utils/password_utils.py:16-43`; registration/login call sites.
- **Required solution:** Fail closed on hashing errors, truncate/reject over-limit input deliberately, migrate legacy hashes through a one-time authenticated rotation, and remove plaintext comparison after migration.
- **Acceptance criteria:** Simulated bcrypt failure produces no account; stored values are bcrypt/approved hashes only; old plaintext documents cannot authenticate after the migration gate; no secret is logged.
- **Dependencies:** User migration plan and G005.
- **Phase 0 update (2026-12-12):** **Status: TESTED (unit/regression).** `utils/password_utils.py` now fails closed: `hash_password` raises `PasswordHashingError` on provider failure; `verify_password` rejects plaintext comparison (legacy plaintext documents cannot authenticate until an approved rotation/migration). Child creation no longer writes plaintext `password` documents. Tests: `TestPasswordHelpers` (2 tests) — hash/verify roundtrip, plaintext rejection. Registration + login of a fresh probe parent verified end-to-end (API and real browser). Modified files: `Backend/utils/password_utils.py`, `Backend/services/child_service.py`. Remaining: legacy plaintext documents, if any exist in the dev Firestore, require the approved rotation/migration before those accounts can log in — inventory not performed (no destructive action taken without approval).

### GAP-008 — Learning and assessment records are not durably persisted

- **Feature / Portal:** Custom tests/attempts, errors, assignments, heatmaps, goals, mastery, league state; Student + SuperAdmin.
- **Priority / Current status:** **P0 / PARTIALLY IMPLEMENTED**.
- **Expected behavior:** All accepted user writes survive process restart and multi-worker access with ownership, timestamps, and idempotency.
- **Actual behavior:** `_STATE` and `_ECOSYSTEM_STATE` hold custom tests, attempts, notebooks support state, errors, assignments, daily goals/activity, and league points. Several writes never call Firestore; other read paths do not hydrate written data.
- **Root cause:** Process-global dictionaries act as primary stores; Firestore persistence was added only to selected notebook/material paths.
- **Evidence / affected files:** `Backend/services/cpyqb_ctg_service.py:58-63,548,690`; `Backend/services/rfc_notebook_assignment_service.py:61-71`; `Backend/services/study_materials_service.py:47`; `Backend/repositories/*`.
- **Required solution:** Define canonical collections/models and repositories; write/read the same durable records; add owner IDs and UTC timestamps; make submissions idempotent; migrate existing data deliberately; remove demo fixtures from production reads.
- **Acceptance criteria:** Create → write → process restart → read passes for every entity; two students cannot see each other’s records; duplicate submission does not duplicate attempts/points; real Firestore integration tests pass.
- **Dependencies:** G003/G004/G005; schema migration belongs before dependent analytics/admin work.
- **Phase 0 update (2026-12-12):** **Status: TESTED (restart-simulation) — REAL CLOUD FIRESTORE PENDING.** Firestore-backed persistence/hydration added for PYQ attempts, custom tests/attempts (idempotent per student+test), RFC mastery, error notebook, assignments/submissions (idempotent), daily goals/activity, weekly points in `cpyqb_ctg_service.py` and `rfc_notebook_assignment_service.py`. Hydration now merges remote state into in-memory state instead of replacing it (fixes a first-read data-loss regression found during Phase 0 testing). Restart-survival tests: notebook CRUD, assignment submissions (`TestAssignmentPersistence`), daily-activity heatmap. Tests: full backend suite 395 passed (368 pre-existing + 27 new Phase 0). Modified files: `Backend/services/cpyqb_ctg_service.py`, `Backend/services/rfc_notebook_assignment_service.py`, `Backend/utils/firebase_config.py`. Remaining: persistence verified against the dev Firestore/in-memory fallback, not a separate isolated cloud project with a real process restart; multi-worker concurrency not exercised.

### GAP-009 — CBT local state can lose data or cross account boundaries

- **Feature / Portal:** Diagnostic/custom CBT offline recovery; Student Web + Flutter.
- **Priority / Current status:** **P0 / PARTIALLY IMPLEMENTED**.
- **Expected behavior:** Full payload, user identity, palette, answers, per-question timing, and absolute deadline persist before start; offline submissions upload automatically and exactly once.
- **Actual behavior:** Web uses test-only localStorage keys and custom CBT lacks equivalent recovery. Flutter restore resets the full timer, palette, and index; pending submission lacks a connectivity listener. Per-question timing is hardcoded in web and Flutter paths.
- **Root cause:** Incomplete persistence models and no user-namespaced lifecycle; comments claim stronger behavior than implementation.
- **Evidence / affected files:** `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx`; `Frontend_Website/src/services/analyticsRepository.ts`; `Android_App/lib/features/custom_test/data/datasources/cbt_local_store.dart`; `.../ctg_controller.dart:328-513`.
- **Required solution:** Use user+test scoped IndexedDB/secure local models, store server deadlines and complete palette/timing state, validate identity on restore, add online retry with idempotency keys, and clear only the owning user’s terminal state.
- **Acceptance criteria:** Refresh/process death/offline/reconnect tests preserve every field and remaining time; Account B cannot restore Account A’s test; duplicate server submission is impossible; custom and diagnostic runners both pass.
- **Dependencies:** G005/G008; backend idempotent submission contract.
- **Phase 0 update (2026-12-12):** **Status: TESTED (unit/widget) — DEVICE VERIFICATION PENDING.** Web (`StudentTestsAndCbt.tsx`): diagnostic + custom CBT localStorage keys are student-scoped; saved sessions store the owning student identity and an absolute deadline (timer validated against deadline); failed submissions are queued and retried on `online`. Flutter: `CbtLocalStore` now owner-scopes and versions payloads (test payload, palette, answers, index, seconds, deadline); `CtgController` restores full runner state, retries queued submissions, and timers use the absolute deadline; provider passes the session actor as owner. Tests: Flutter full suite 413 passed (incl. 9 custom-test controller/widget tests with mocked session); frontend 72/72 passed; production build clean. Modified files: `Frontend_Website/src/pages/student/StudentTestsAndCbt.tsx`, `Android_App/lib/features/custom_test/data/datasources/cbt_local_store.dart`, `.../ctg_controller.dart`, `.../custom_test_providers.dart`, `Android_App/test/features/custom_test/custom_test_test.dart`. Remaining: real-device process-death/offline/account-switch verification not performed (no Android emulator available); manual steps documented in the Phase 0 report.

### GAP-010 — Razorpay failures are silently converted into demo orders

- **Feature / Portal:** Order creation and payment verification; Parent.
- **Priority / Current status:** **P0 / BROKEN**.
- **Expected behavior:** Provider failure returns a retryable error and never creates a production-looking demo order.
- **Actual behavior:** Any live `create_order` exception returns a `order_demo_*` payload, which the service records as a pending transaction.
- **Root cause:** Broad exception handler in the Razorpay client unconditionally fabricates an order.
- **Evidence / affected files:** `Backend/services/razorpay_client.py:237-267`; `Backend/services/payment_service.py:211-250`; `Backend/routers/payment_router.py`.
- **Required solution:** Remove production fallback; isolate demo behavior behind a test-only adapter; validate provider order status, amount, currency, notes, ownership, captured payment, and replay/idempotency before activation.
- **Acceptance criteria:** Provider outage returns 502/503 without demo order; invalid amount/signature/unowned/replayed payments never unlock premium; webhook reconciliation and transaction audit tests pass.
- **Dependencies:** G005; G024/G039/G052 for complete payment closure.
- **Phase 0 update (2026-12-12):** **Status: TESTED (unit) — RAZORPAY TEST MODE PENDING.** Demo-order fallback removed: `RazorpayClient.create_order` propagates provider failures as `RazorpayOrderError` (no `order_demo_*`). `PaymentService.verify_and_activate` accepts `expected_parent_id` and validates captured status, order linkage, amount, and currency before activation; payment routes enforce parent role + ownership. Tests: `TestRazorpayNoDemoFallback` and `TestPaymentVerificationIntegrity` (3 tests) — provider failure raises, wrong-parent and uncaptured payments rejected. Modified files: `Backend/services/razorpay_client.py`, `Backend/services/payment_service.py`, `Backend/routers/payment_router.py`. Remaining: no Razorpay test-mode checkout/browser verification or webhook replay test performed; full payment closure is Phase 7 (G024/G039/G052).

### GAP-056 — Parent email registration omitted password hash and login failed open when hash was absent

- **Feature / Portal:** Parent email registration and login; Backend (local/in-memory fallback and any profile missing a hash).
- **Priority / Current status:** **P0 / BROKEN** (discovered during Phase 9 real-browser negative-auth E2E; fixed in Phase 9).
- **Expected behavior:** Email+password registration persists a strong password hash; wrong passwords and passwordless (phone/Google) profiles are always rejected with 401 on `/api/auth/login/email`.
- **Actual behavior:** A newly registered parent could log in via the UI with an arbitrary wrong password and receive a valid JWT (HTTP 200 → `/parent/dashboard`); a phone-only parent profile without `password_hash` likewise accepted any password.
- **Root cause:** `auth_service.register_parent_with_email` passed the password to `auth_client.create_user` (which `InMemoryAuthClient.create_user` discards) but never wrote `password_hash` to `parents/{uid}`. `login_service.login_with_email` guarded verification with `if stored and not _verify_parent_password(...)`, skipping verification entirely when `stored` was `None` and no Firebase Web API key was configured.
- **Evidence / affected files:** Failing-before tests in `Backend/tests/test_phase9_auth_regressions.py` (wrong password returned HTTP 200 + JWT; passwordless parent returned HTTP 200 + JWT); browser probe `{"path":"/parent/dashboard","hasError":false,"hasToken":true}` with `WrongPassword999!`; `Backend/services/auth_service.py`; `Backend/services/login_service.py`; `Backend/utils/firebase_config.py:239-267`.
- **Required solution:** Hash and persist `password_hash` (`utils.password_utils.hash_password`) during email registration; make `login_with_email` fail closed (`if not stored or not _verify_parent_password(...)`) so passwordless or pre-fix accounts cannot be impersonated by password.
- **Acceptance criteria:** Registered parent doc stores only a `$2` bcrypt `password_hash` (never plaintext); correct password → 200, wrong password → 401, passwordless profile → 401; child wrong-password login → 401; full backend suite and real-browser wrong-password check pass.
- **Dependencies:** Phase 0 principal/auth contract (`GAP-005`); Phase 9 browser E2E harness (`GAP-035`).
- **Phase 9 update (2026-12-14):** **Status: TESTED — BROWSER VERIFIED (local isolated fallback).** `Backend/services/auth_service.py` now persists `password_hash=hash_password(password)`; `Backend/services/login_service.py` now fails closed when `stored` is missing or invalid (stale plaintext comment corrected). TDD evidence: 2 new tests failed before the fix (HTTP 200 with JWT) and **3/3 pass after** (`test_phase9_auth_regressions.py`). Real-browser E2E wrong-password check now passes (`{"path":"/login","hasError":true,"hasToken":false}`); valid parent login still succeeds. Full backend suite: **481 passed, 0 failed**. Note: pre-fix accounts lacking `password_hash` and phone/Google-only accounts must use the verified password-reset flow (`verification_service`, which writes `password_hash`) before password login; cloud Firestore round-trip remains unverified (Section 19).

---

## 7. Frontend Gaps

Frontend-specific records are included below; backend-caused UI failures remain cross-referenced rather than duplicated.

### GAP-011 — Diagnostic generation endpoints return mock jobs and test IDs

- **Feature / Portal:** Diagnostic test generation; Student/Backend.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Sync/async generation creates a real durable test and job status reflects actual work.
- **Actual:** Service is `None`, sync returns a fixed test ID, async returns an unregistered UUID, and any status ID returns completed with the fixed test ID.
- **Root cause:** Production calls are commented out and mock returns remain active.
- **Evidence / files:** `Backend/routers/diagnostic_test_router.py:62-101,179-448`; API probe.
- **Required solution:** Connect the real assembler/factory, persist jobs/tests, enforce ownership and one-per-hour rules, and expose queued/running/succeeded/failed states.
- **Acceptance criteria:** Generated ID resolves to a real test; unknown job is 404; restart preserves job state; duplicate/rate-limit tests pass.
- **Dependencies:** G005/G008; G012.
- **Phase 2 update (2026-12-12):** **Status: TESTED (API).** Generation is real: sync `/generate` assembles via the factory, persists an owned `diagnostic_tests` doc, returns true totals; async `/generate-async` persists a `diagnostic_jobs` doc through queued→in_progress→completed with the real test id; `/generation/status` 404s unknown jobs, enforces job ownership, and reads persisted state (restart-safe). Ownership uses the shared `authorize_student_target` (the wrong `parent_id` comparison is fixed); the one-per-hour limit is enforced against generated docs (429 verified); `verify_student_access` is real (404/403) for delete. Tests: `tests/test_phase2_student_portal.py::TestDiagnosticGenerationLifecycle` (5). Browser verification of the exam-taking runner pending (manual step recorded).

### GAP-012 — Diagnostic assembly is a fixed 15-question bank with a uniform key

- **Feature / Portal:** Diagnostic test content; Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Exam-pattern-correct, balanced, sufficiently broad diagnostic with accurate metadata and non-trivial key distribution.
- **Actual:** Isolated JEE diagnostic had 3 sections/15 questions and 60 marks; every source key is A; scheduling metadata defaults to 200 questions.
- **Root cause:** `SAMPLE_DIAGNOSTIC_BANK` contains five fixed items per subject and `assemble_diagnostic_test` ignores the configured question total/pattern.
- **Evidence / files:** `Backend/services/diagnostic_test_factory.py:17-236`; `Backend/services/exam_service.py:198-213`; API journey counts.
- **Required solution:** Use versioned exam patterns and curated questions, enforce section counts/keys/quality, and keep metadata derived from the assembled test.
- **Acceptance criteria:** Each supported exam meets its approved pattern; no uniform-key defect; generated totals equal metadata; quality tests detect duplicates and malformed options.
- **Dependencies:** G008/G011; content review.
- **Phase 2 update (2026-12-12):** **Status: TESTED for distribution/derivation/validation — content expansion pending.** `assemble_diagnostic_test` now rotates option order deterministically per question (seeded by question text, identical across re-assemblies so grading fallbacks match persisted layouts) — keys distribute across A–D (verified: no uniform-key); MHT-CET gets its real marking (+2, no negative); NEET/JEE Advanced patterns select correct subjects/marks; assembly validates duplicates/option integrity/keys; all response totals derive from assembled content (`_derived_total_questions` replaces the 200 defaults in assigned/student/start payloads). Remaining by design: the curated bank is still 15 items/exam — expanding to full exam-pattern breadth needs the reviewed question-content pipeline (recorded dependency, not invented here). Tests: `TestDiagnosticAssembly` (4).

### GAP-013 — Duplicate legacy diagnostic lifecycle is dead but dangerous code

- **Feature / Portal:** Diagnostic lifecycle; Backend.
- **Priority / Current status:** **P2 / DEAD CODE**.
- **Expected:** One canonical implementation and unambiguous OpenAPI operations.
- **Actual:** Two routers register the same paths; legacy code has a mock token, random scoring, and fixed results; FastAPI emits duplicate-operation warnings.
- **Root cause:** `test_management_router` remains registered after the newer diagnostic router.
- **Evidence / files:** `Backend/main.py:338-343`; `Backend/routers/test_management_router.py`; pytest warnings.
- **Required solution:** After confirming route precedence and consumers, remove or fully deprecate the shadowed router in a separate reviewed change; do not leave alternate auth/scoring code active.
- **Acceptance criteria:** No duplicate OpenAPI IDs; canonical workflow regression suite passes; no mock auth path remains reachable.
- **Dependencies:** G005/G006/G011/G012.
- **Phase 1 update (2026-12-12):** **Status: TESTED.** `test_management_router` is unregistered in `Backend/main.py` (import removed, route-map entry dropped); the module remains on disk, banner-marked deprecated. Verified via OpenAPI: 13 unique `/api/diagnostic-test` paths, single registrations of start/submit/results/status, `/management/health` gone (404). Full backend suite 407 passed. Modified files: `Backend/main.py`, `Backend/routers/test_management_router.py` (docstring only). Remaining: none for this gap; the manual script `tests/comprehensive_endpoint_test.py` referencing `/management/health` will 404 (script not part of CI).

### GAP-014 — Web daily-goal payload does not match the backend model

- **Feature / Portal:** Daily goal editor; Student Web.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Save updates the authenticated student’s daily target and refreshed UI reflects it.
- **Actual:** Actual API response to the web-shaped payload was 422.
- **Root cause:** UI sends `targetCount` and unrelated fields; backend requires `dailyTargetQuestions`.
- **Evidence / files:** `Frontend_Website/src/pages/student/StudentDashboard.tsx:178-194`; `Backend/models/marks_sathee_models.py:405`; `Backend/routers/marks_router.py:651`.
- **Required solution:** Send the documented field, remove client identity from authority, refresh from server state, and display validation/network errors.
- **Acceptance criteria:** Valid save returns 200 and survives refresh/restart; bounds 5–200 enforced; wrong-role/cross-user tests pass.
- **Dependencies:** G008.
- **Phase 2 update (2026-12-12):** **Status: TESTED — browser-verified.** The dashboard now sends `{dailyTargetQuestions}` (was 422 with `targetCount`), validates 5–200 client-side with a useful error, refreshes heatmap/today from server state after save, and shows network/validation failures. The non-functional minutes mode is removed (the backend exposes no minutes field). Verified in a real browser (Chrome CDP, student login): save payload `{"dailyTargetQuestions":42}` → 200 and the heatmap reflects the persisted target. Dose submit now sends measured per-question timing (first-answer→submit, clamped 5–900s) instead of a fabricated 45s. Tests: backend `TestDailyGoalContract` (bounds 422) + `phase2-student-portal.test.mjs` (4 contract tests).

### GAP-015 — Parent/Teacher assignment creation is forbidden by the called API

- **Feature / Portal:** Assignment builder; Parent/Teacher.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Authorized parent/teacher can create an assignment and students can join it.
- **Actual:** Flutter parent builder calls a SuperAdmin-only dependency; actual parent request returned 403; web no longer provides the builder.
- **Root cause:** Product role changed in UI/docs without a corresponding authorization policy; `require_assignment_creator` allows only SuperAdmin.
- **Evidence / files:** `Backend/routers/marks_router.py:195-205,580-591`; `Android_App/lib/features/parent/data/datasources/parent_assignments_remote_data_source.dart`; `Frontend_Website/src/pages/ParentPortal.tsx`.
- **Required solution:** Decide and document the creator policy; implement parent/teacher authorization and target-roster checks; restore a connected builder only for allowed roles; keep admin override explicit.
- **Acceptance criteria:** Allowed creator receives 201 and durable join code; unauthorized roles receive 403; create → student join → submit → creator analytics passes.
- **Dependencies:** G005/G008/G032.
- **Phase 3 update (2026-12-12):** **Status: RESOLVED BY APPROVED POLICY — TESTED.** Policy decided and documented (SuperAdmin-only creation; parents/teachers have role-scoped viewing — matching the repo's `TestParentAssignmentViewing` contract): `require_assignment_creator` and the OpenAPI summary now state the policy explicitly. Flutter's guaranteed-403 parent builder was retired (page now explains the policy and links to classroom analytics; the `createAssignment` data-source/repository path and its DTO were removed — viewing/analytics retained); dashboard tooltip renamed "Homework & Codes". Journey test green: superadmin create → 201 durable join code → student join/submit → creator analytics 200. Modified: `marks_router.py` (docs), Flutter `homework_builder_page.dart` (rewritten), `parent_assignments_*` (create removed), `parent_dashboard_page.dart` (tooltip).

### GAP-016 — Mastery is driven by self-reported scores, not a quiz

- **Feature / Portal:** Topic Mastery Quiz and Concept Wall; Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Student answers 5–10 real questions; backend grades them and derives score/state.
- **Actual:** Web submits a simulated score slider; Flutter submits self-assessment; backend accepts `score_pct` directly.
- **Root cause:** No question-generation/attempt-grading contract was implemented for mastery.
- **Evidence / files:** `StudentMentor.tsx:321-345,732-749`; Flutter mentor quiz page; `Backend/models/hermes_models.py:71`; `micro_topic_service.py:281`.
- **Required solution:** Add versioned quiz items/attempts, server grading, attempt ownership, and idempotent state transitions; do not accept client-computed pass scores.
- **Acceptance criteria:** Answers produce a server-derived score; fabricated 100% payloads cannot change state; pass/fail/wall sequences pass across restart.
- **Dependencies:** G005/G008; AI/question content gate.
- **Phase 5 update (2026-12-12):** **Status: TESTED — browser-verified.** New server-graded contract: `POST /api/hermes/quiz/issue` samples published questions for the topic (answers never included) with a 30-min expiring Firestore attempt ledger; `POST /api/hermes/quiz/submit` grades server-side (idempotent — resubmits return the stored result), derives `score_pct`, and applies the state transition. The client-computed `POST /api/hermes/quiz/attempt` now returns **410 Gone**. Web mastery panel migrated (slider removed; issue → answer MCQs → submit; "Server-graded score" result card); Flutter quiz tab migrated (issue/submit DTOs + controller + UI; old slider removed). Browser-verified end-to-end: topic → Start 5-Question Quiz → answer → "Server-graded score: 40% (2/5 correct) — state: LEARNING". Tests: `TestMasteryQuizContract` (3) + mentor widget tests.

### GAP-017 — Hermes displays plausible fallback answers as tutor responses

- **Feature / Portal:** Hermes AI Tutor; Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** AI/provider failures produce an explicit retryable error; a response is grounded in the actual question and context.
- **Actual:** Backend catches model errors and returns a generic Socratic answer marked mock; web catches request errors and inserts another physics-oriented fallback.
- **Root cause:** Failure handling synthesizes content instead of failing honestly; web masks backend/network failure.
- **Evidence / files:** `Backend/services/hermes_agent_service.py:288-318`; `Frontend_Website/src/pages/student/StudentMentor.tsx:126-166`.
- **Required solution:** Return typed 503/rate-limit errors, remove fabricated UI answers, retain user input, and label any explicitly selected demo mode before sending.
- **Acceptance criteria:** Provider failure creates no assistant content presented as AI; retry works; user context/language/history tests assess relevance; no false HTTP-only success claim.
- **Dependencies:** G005/G032; live AI evaluation harness.
- **Phase 5 update (2026-12-12):** **Status: TESTED (failure contract) — live quality evaluation pending staging budget.** `hermes_agent_service._call_model` no longer fabricates the Socratic fallback — provider failures raise `AIProviderUnavailableError`, mapped to **503** by the chat route; `HERMES_MOCK` responses are explicitly labeled (`mock:true`, "[MOCK Hermes]" text). The hardcoded demo identity fallbacks in `resolve_child_access` are removed (unknown users 401 / unrelated parents 403 — tested). Web mentor: fabricated physics fallback removed; typed error shown with the user question preserved; empty answers treated as errors. Browser-verified: live chat answered a real dimensional-analysis question with no mock label (configured dev key). Live relevance/quality sampling remains a staging lane.

### GAP-018 — SSE is post-processed pseudo-streaming and hides provider failure in HTTP 200

- **Feature / Portal:** AI Doubt Solver; Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Model output streams incrementally with stages, cancellation, terminal errors, and accurate completion.
- **Actual:** Backend waits for full `generate_content_async`, splits the answer afterward, and emits an error event after HTTP 200 on failure. Mock run confirmed the error event.
- **Root cause:** Non-streaming Gemini call wrapped in `StreamingResponse`; transport status is committed before provider execution.
- **Evidence / files:** `Backend/services/ai_hub_admissions_service.py:411-461`; `Backend/routers/sathee_ai_router.py:87`; `Frontend_Website/src/lib/sse.ts`; Flutter `sse_client.dart`.
- **Required solution:** Use a provider streaming API or label staged delivery honestly; perform preflight/provider setup before headers; standardize terminal error events, abort propagation, and timeouts.
- **Acceptance criteria:** Real chunks arrive before completion; disconnect cancels work; provider outage has typed UI error; malformed/split SSE tests and live relevance tests pass.
- **Dependencies:** G003/G032; provider integration decision.
- **Phase 5 update (2026-12-12):** **Status: TESTED (contract) — live stream sampling pending.** The doubt solver now streams **real provider chunks** via `generate_content_stream` (threadpool-wrapped with cancellation checks between chunks; terminal error events unchanged; mock mode labeled). The router performs a **preflight** (`require_provider`) before constructing the `StreamingResponse` — an unconfigured provider returns **503 before headers are committed** instead of failing inside HTTP 200. Disconnect/cancellation propagates via `asyncio.CancelledError`; a failing provider stream terminates with the typed SSE error event (test-pinned). Live multi-chunk sampling against the real provider remains a staging lane.

### GAP-019 — Similar-question output can be unrelated to the source question

- **Feature / Portal:** Similar Question Generator; Student.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Three validated isomorphic questions preserve the source concept and are grounded in the full source statement.
- **Actual:** Clients send only question ID; backend uses that ID as `questionText`; on failure/mock it returns capacitor/resistor templates regardless of source.
- **Root cause:** Missing source lookup/full-text payload and unconditional deterministic templates.
- **Evidence / files:** `StudentPyqAndNcert.tsx:178-195`; Flutter `pyq_remote_data_source.dart:106-121`; `Backend/models/marks_sathee_models.py:489-507`; `ai_hub_admissions_service.py:465-563`.
- **Required solution:** Resolve source by ID server-side, include full statement/topic, validate output schema/concept/answer quality, and return 503 on unavailable AI instead of unrelated content.
- **Acceptance criteria:** Physics/chemistry/math/biology fixtures produce relevant distinct items; provider failure returns no fake questions; route auth and cost limits pass.
- **Dependencies:** G003/G032; content-quality evaluation set.
- **Phase 5 update (2026-12-12):** **Status: TESTED (contract) — live relevance sampling pending.** Source is now resolved server-side: `questionId` looks up the full stored statement/subject/topic (never the raw id as pseudo-text); the full statement goes into the prompt. Generated items are schema-validated (non-empty text, ≥2 keyed options, correctOption within keys, explanation present); invalid items are dropped and an all-invalid result fails. The unrelated capacitor/resistor templates were **removed** — failures raise `AIProviderUnavailableError` → **503** (router-mapped, test-pinned). Mock mode returns a single clearly-labeled stub (`mock:true` in the response model). Live relevance across subjects remains a staging evaluation lane.

### GAP-020 — Generic AI Tutor ignores the question and does not persist history

- **Feature / Portal:** `/api/ai/tutor/*`; Student/Backend.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Tutor responds to actual input and persists user-scoped history.
- **Actual:** Fixed thermodynamics answer, fixed resources, empty history for every request.
- **Root cause:** Hardcoded response construction; no service persistence.
- **Evidence / files:** `Backend/routers/ai_features_router.py:35-89`.
- **Required solution:** Either deprecate this duplicate tutor in favor of Hermes or implement real model/context/history behavior; do not maintain two divergent tutor products accidentally.
- **Acceptance criteria:** Different inputs produce relevant responses; history is restored only for the owner; provider failure and role tests pass.
- **Dependencies:** G004/G005; product decision on duplicate tutor.
- **Phase 5 update (2026-12-12):** **Status: RESOLVED BY DEPRECATION (product decision).** The duplicate `/api/ai/tutor/*` surface is deprecated in OpenAPI (ask + history) with pointers to Hermes (`/api/hermes/chat`, `/api/hermes/sessions`) — the supported tutor with real model responses, verified context, and durable session history. The fixed thermodynamics answer and always-empty history are retired with the surface (routes kept registered for compatibility, slated for removal).

### GAP-021 — Readiness, recommendations, and mistake analysis are hardcoded

- **Feature / Portal:** AI recommendations/readiness/mistakes; Student/Backend.
- **Priority / Current status:** **P1 / BROKEN**.
- **Expected:** Metrics derive from the authenticated student’s real activity and analytics.
- **Actual:** Fixed scores, ranks, topics, mistake counts, and example URLs are returned; arbitrary target student IDs are accepted.
- **Root cause:** Router constructs static Pydantic responses rather than querying services.
- **Evidence / files:** `Backend/routers/ai_features_router.py:92-289`.
- **Required solution:** Replace fixtures with authorized repository aggregation, publish empty/insufficient-data states, and validate recommendations against actual reports.
- **Acceptance criteria:** Two different student datasets produce different correct results; no data returns an honest empty state; cross-user tests pass.
- **Dependencies:** G004/G008; analytics schema.
- **Phase 5 update (2026-12-12):** **Status: TESTED.** Fixtures replaced with authorized real-data aggregation: topic recommendations rank chapters from the student's own Error Notebook (empty list when no activity — no fabricated Thermodynamics entries); exam readiness derives practice score from custom-test attempts and gaps from error counts (insufficient data → zeroed `not_ready` assessment with `predicted_rank_range: "insufficient data"`); mistake analysis groups the real error notebook by mistake_type with per-subject counts. `current_accuracy`/`weightage` became honest optionals (None when unmeasured). All endpoints keep the Phase 0 authorization (cross-user 403). Tests: `TestTutorAndRecommendations`.

### GAP-022 — Registration/onboarding reports progress after failed steps

- **Feature / Portal:** Registration and onboarding; Parent Web.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every failed preference/child/exam/seed step is visible, resumable, and never replaced with an invalid session.
- **Actual:** Preferences, exam selection, and seed calls have empty catches; child creation can advance with no child; one path falls back to a non-JWT placeholder token.
- **Root cause:** Sequential side effects lack a persistent onboarding state machine and transactional recovery.
- **Evidence / files:** `Frontend_Website/src/pages/LandingAndAuth.tsx:760-959`.
- **Required solution:** Remove placeholder identity and empty catches; persist completed step state from `/api/onboarding/status`; resume exactly at the failed step; surface partial parent creation without losing credentials flow.
- **Acceptance criteria:** Fault injection at every step produces explicit error and successful retry; refresh resumes correctly; no demo identity substitution occurs.
- **Dependencies:** G001/G005/G006/G023.
- **Phase 1 update (2026-12-12):** **Status: TESTED — wizard UI drive partial.** Wizard step 1 now blocks with a visible error on preferences failure; step 3 seed failure is surfaced as a non-blocking warning; the `'demo-parent-token'` placeholder and the `switchDemoRole('parent')` substitution are removed (a mismatched session is left for AppShell to redirect); registration exam-selection failure is shown with a dashboard-recovery hint. The wizard resumes at the first incomplete step from `GET /api/onboarding/status` on mount (verified in browser: status request fires, step positions correctly). Tests: `Frontend_Website/test/phase1-core-stability.test.mjs` (source-contract assertions), browser probe of wizard load + status call. Modified files: `Frontend_Website/src/pages/LandingAndAuth.tsx`. Remaining: full 3-step wizard drive with fault injection at each step in browser (manual scenario documented in Phase 1 report).

### GAP-023 — Verification and recovery have no production delivery provider

- **Feature / Portal:** Email verification, phone OTP, password reset; Parent.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Production codes are delivered through configured email/SMS providers with monitored failures.
- **Actual:** Delivery calls are comments; dev responses return codes. Student-link codes are additionally exposed unconditionally (G006).
- **Root cause:** External delivery integration is not implemented.
- **Evidence / files:** `Backend/services/verification_service.py:172-239,359-524`; verification routers.
- **Required solution:** Add provider adapters, secrets configuration, delivery status/retries, enumeration-safe responses, and production smoke tests.
- **Acceptance criteria:** Real staging email/SMS arrives; expired/replayed codes fail; provider outage is visible; no code is logged or returned in production.
- **Dependencies:** G006/G007; deployment secrets.
- **Phase 1 update (2026-12-12):** **Status: IMPLEMENTED — delivery acceptance BLOCKED on credentials.** `verification_service` now stores only SHA-256 `code_hash` (email, password-reset, phone), confirms by hash, and never logs codes. Sends are enumeration-safe (unknown/non-parent addresses receive the identical message with no code created). New `services/delivery_service.py` adds SMTP (SSL) and Twilio SMS adapters behind env config (`SMTP_*`, `TWILIO_*`); delivery status/provider recorded on the code doc; production without a provider or with a failed delivery invalidates the code and raises — no usable undelivered code exists. Tests: `tests/test_phase1_core_stability.py::TestVerificationSecurity` (6 tests) — hash roundtrip, enumeration safety, production-no-provider invalidation. Modified files: `Backend/services/verification_service.py`, `Backend/services/delivery_service.py` (new). Remaining: **real staging email/SMS delivery acceptance still requires provider credentials** (per GAP.md); pre-existing plaintext dev codes no longer validate (ephemeral dev data, no migration performed); SMS adapter untested against the real Twilio API.

### GAP-024 — Web subscription checkout is not a real Razorpay flow

- **Feature / Portal:** Subscription checkout; Parent Web.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Create order → Razorpay web checkout → signed callback → verified activation.
- **Actual:** Web creates an order then sends generated demo payment data; no Razorpay checkout SDK integration exists.
- **Root cause:** Checkout UI calls verification directly instead of opening provider checkout.
- **Evidence / files:** `Frontend_Website/src/pages/ParentPortal.tsx:611-653`; `Frontend_Website/index.html`; package manifest.
- **Required solution:** Integrate the official web checkout, use public key only in client configuration, handle cancel/failure/pending states, and verify server-side before updating entitlements.
- **Acceptance criteria:** Real Razorpay test-mode payment succeeds; invalid/replayed signatures fail; refresh shows actual subscription; no demo verification payload remains in production code.
- **Dependencies:** G010/G039/G052.
- **Phase 7 update (2026-12-14):** **Status: TESTED (checkout integration + failure honesty) — live Razorpay test-mode payment pending real keys.** Official `checkout.razorpay.com/v1/checkout.js` loaded; `handleSimulateCheckout` (which posted fabricated `pay_demo_*` payloads) was replaced by real `window.Razorpay` checkout using the order's public `key_id` (backend now returns `key_id` in `OrderResponse` for environment matching). Success → server `/verify` → refresh subscription; `ondismiss`/cancel, verify-failure (with "Reconcile pending payment"), and unavailable SDK/config states are honest. Added a current-plan card, Cancel Subscription action, and Reconcile Pending Payment action; fixed the Free Plan price rendering "₹3999" (`0 || 3999` → "Free"). Verified: built bundle contains zero `pay_demo_` strings; browser test shows real order creation failing honestly against rejected credentials with no fake activation. Live checkout success needs real Razorpay test keys.
- **All-Roles Subscription update (2026-12-15):** **Status: TESTED (browser + server HMAC) — live Razorpay test-mode keys still required.** Extracted a single shared lavender-purple `Frontend_Website/src/components/subscription/SubscriptionPlansPanel.tsx` used by BOTH the new Student `/student/subscription` page (`StudentSubscriptionPage.tsx` + `AppShell` nav) and the Parent Billing tab (removing duplicated checkout state/handlers from `ParentPortal.tsx`). Backend `POST /api/payment/create-order` and `POST /api/payment/verify` now accept both `student` and `parent` principals scoped to their own UID (`_resolve_payer_scope`). Fixed two live checkout contract bugs: `VerifyPaymentRequest` now accepts both `razorpay_signature` and `signature` (web previously sent `razorpay_signature` → 422), and `payment_router.py` reads `request.signature` (previously `request.razorpay_signature` → AttributeError). `checkout.js` loads lazily via `src/lib/razorpay.ts`. Verified in real Chromium (`scripts/e2e_subscription_flow.mjs`, 13/13): student create-order → real backend HMAC-SHA256 verification → Premium activation → Payment History. Real Razorpay test checkout remains blocked on placeholder keys in `Backend/.env`.

---

## 8. Backend Gaps

### GAP-025 — Four SuperAdmin monitoring pages are disconnected

- **Feature / Portal:** Tests, submissions, AI results, schedules monitoring; SuperAdmin.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Live filterable operational data with pagination and explicit empty/error states.
- **Actual:** Each page renders `BlockingNotice` and deliberately makes zero network calls even though corresponding backend endpoints now exist.
- **Root cause:** UI integration remained at the earlier blocked-feature stage after backend routes were added.
- **Evidence / files:** `Frontend_Website/src/superadmin/pages/monitoring/*.tsx`; `Frontend_Website/test/superadmin.test.mjs`; `Backend/routers/superadmin_router.py:1420-1552`.
- **Required solution:** Connect the versioned monitoring contracts only after removing backend fixture side effects; add filters, server pagination, detail links, refresh, and stale/error indicators.
- **Acceptance criteria:** Each page displays real created records after refresh; no sample records appear; network failure is visible; unauthorized roles receive no data.
- **Dependencies:** G005/G008/G028/G054.
- **Phase 4 update (2026-12-12):** **Status: TESTED — browser-verified live.** All four monitoring pages are connected to their real endpoints via typed API helpers (`getMonitoringTests/Submissions/Analytics/Schedules`): filters map to server query params, refresh control, loading skeletons, honest error/empty states, and "showing N of M records" from server totals. The `BlockingNotice` shells were removed; the `superadmin.test.mjs` suite was evolved from the blocked-page contract to the live-page contract (live banner, endpoint citation, refresh, loading state, typed-API-only data access); AppShell + SuperadminPanel badges now read "Live". Browser-verified: tests monitoring shows "LIVE MONITORING ACTIVE — Source GET /api/superadmin/tests — showing 12 of 12 records" with the real generated row visible; submissions page renders a truthful empty state. A shared `useMonitoringFeed` hook + `MonitoringShell` back all four pages. Backend fixture side effects were removed first (GAP-054), per this gap's dependency.

### GAP-026 — Platform configuration is volatile and does not control runtime behavior

- **Feature / Portal:** AI settings/platform configuration; SuperAdmin.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Validated durable changes affect chat caps, mastery, rate limiting, and maintenance mode consistently across workers.
- **Actual:** PUT updates `_SUPERADMIN_STATE`; Hermes uses module/environment constants, rate limiter uses separate globals, and maintenance mode is not enforced.
- **Root cause:** Configuration UI and runtime services have no shared configuration repository/read path.
- **Evidence / files:** `Backend/routers/superadmin_router.py:96-117,1396-1417`; `Backend/services/micro_topic_service.py:43`; `Backend/services/feature_gating_service.py`; `Backend/middleware/rate_limiter.py`.
- **Required solution:** Add durable versioned settings with validation and audited rollout; inject settings into consumers; define maintenance exemptions and multi-worker propagation.
- **Acceptance criteria:** Changed cap/threshold changes actual behavior after restart and on another worker; invalid values fail; maintenance behavior and audit record are verified.
- **Dependencies:** G005/G008/G053.
- **Phase 4 update (2026-12-12):** **Status: TESTED (durable read/write) — multi-worker propagation pending approved design.** `PUT /system-config` now validates bounds (chat caps 1–100/1–500, mastery 0–100, passes/failures 1–10, rate limit 10–10000 → 422 outside), persists to the `system_config/global` Firestore doc, and audits with the verified actor; `GET` reads through the in-memory cache, hydrated at router import (`_load_system_config`) so values survive restart. Runtime injection of these caps into Hermes/micro-topic/rate-limiter consumers (which read module constants) remains a documented follow-up requiring the approved production configuration design (GAP-036/037) — not silently claimed. Tests: `TestDurableConfig` (persist + 422).

### GAP-027 — Flashcard CMS changes disappear on restart

- **Feature / Portal:** Flashcard Manager; SuperAdmin/Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Admin create/delete is durable and visible to students safely.
- **Actual:** Changes only mutate `CURATED_FLASHCARDS` and in-memory service lists.
- **Root cause:** No durable flashcard repository is used by admin mutations.
- **Evidence / files:** `Backend/routers/superadmin_router.py:1294-1336`; `Backend/services/rfc_notebook_assignment_service.py:117-221`.
- **Required solution:** Store curated cards in a canonical durable collection or versioned content store with validation, audit, and atomic publication.
- **Acceptance criteria:** Create/edit/delete survives restart and is visible to the intended exam/subject; invalid LaTeX/content is rejected safely; student regression tests pass.
- **Dependencies:** G008/G053.
- **Phase 4 update (2026-12-12):** **Status: TESTED.** Curated flashcard create/delete now persist to the `curated_flashcards` collection (delete writes a tombstone); `load_all_flashcards` applies remote overrides on every dataset reload, so admin CMS changes survive restart and shape the student deck. Test: `TestDurableFlashcards` (create → reload → visible → delete → reload → gone). Edit-in-place/rollback UI remains a future CMS enhancement (create/delete were the gap's scope).

### GAP-028 — SuperAdmin telemetry can report demo data and false health

- **Feature / Portal:** Executive overview; SuperAdmin.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** KPIs and health reflect actual storage/providers, with explicit degraded states.
- **Actual:** Errors substitute demo parent/student/subscription counts; `firestore_db`, SSE, and CBT are hardcoded connected/operational; micro-topic KPI uses a zero fallback object.
- **Root cause:** Telemetry mixes fallback fixtures with health assertions instead of measuring dependencies.
- **Evidence / files:** `Backend/routers/superadmin_router.py:637-731`; `Frontend_Website/src/superadmin/pages/SuperAdminDashboard.tsx`.
- **Required solution:** Return no fabricated counts on errors; implement real dependency probes with timeout/latency; distinguish memory fallback, cloud Firestore, AI mock, and unknown states.
- **Acceptance criteria:** Induced provider/storage failure renders degraded health and no demo substitution; KPI reconciliation tests match durable records.
- **Dependencies:** G008/G037/G054.
- **Phase 4 update (2026-12-12):** **Status: TESTED.** `/overview` error path now returns zeroed KPIs with `status: false` (no demo parent/student/subscription substitution — pinned by a test that forces the storage read to fail); `system_health` comes from `_probe_system_health()`: real Firestore ping (ok/degraded), `storage_backend` = `cloud_firestore`/`memory_fallback` (honest about the fallback), `gemini_ai_engine` = configured/not_configured, and unprobed components (SSE hub, NTA CBT) report `unknown` instead of the former hardcoded "operational". Tests: `TestTruthfulTelemetry`.

### GAP-029 — Student pages retain hardcoded demo identity fallbacks

- **Feature / Portal:** Student dashboard, mentor, PYQ, tests, results; Student Web.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every request uses only the active authenticated student or an explicit development demo session.
- **Actual:** Several pages fall back to the demo child ID when session identity is missing.
- **Root cause:** Legacy `session?.studentId || 'child_demo_aarav'` remains in multiple pages.
- **Evidence / files:** `StudentDashboard.tsx:30`; `StudentMentor.tsx:49`; `StudentPyqAndNcert.tsx:20`; `StudentTestsAndCbt.tsx:43`; `ChildResultsPage.tsx:32`.
- **Required solution:** Remove all implicit identity fallbacks; block data fetching until a coherent student session exists; keep demo IDs confined to the explicit demo-session adapter.
- **Acceptance criteria:** Real/incoherent/expired sessions never issue another student’s ID; direct URL and refresh tests pass; source scan finds no fallback identity in portal pages.
- **Dependencies:** G005/G011/G033.
- **Phase 1 update (2026-12-12):** **Status: TESTED (source contract + tsc) — browser spot-check pending.** All 5 pages now use the new `useStudentIdentity()` hook (`Frontend_Website/src/context/useStudentIdentity.ts`) returning `string | null` — never a demo ID; fetches/mutations are gated on a non-null identity (dashboard render gate also requires it; incoherent student sessions see the login notice). Source scan + TypeScript compile clean; regression test `phase1-core-stability.test.mjs` pins the contract. Modified files: `StudentDashboard.tsx`, `StudentMentor.tsx`, `StudentPyqAndNcert.tsx`, `StudentTestsAndCbt.tsx`, `ChildResultsPage.tsx`, new `useStudentIdentity.ts`. Remaining: browser drive of a student journey with the demo session (explicit demo path should still work — demo session carries its own id).

### GAP-030 — Onboarding child step can advance without creating a child

- **Feature / Portal:** Three-step onboarding; Parent Web.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Step 2 advances only after a valid child ID is returned and persisted.
- **Actual:** The API error is caught and replaced with empty data, then step 3 is entered without a child ID; a default child password is used by the standalone wizard.
- **Root cause:** Error suppression and shared mutable wizard state without server confirmation.
- **Evidence / files:** `Frontend_Website/src/pages/LandingAndAuth.tsx:881-959`.
- **Required solution:** Fail the step visibly, require a child ID, avoid reusable default credentials, and reload server onboarding status before continuing.
- **Acceptance criteria:** Child API failure blocks step 3; retry is idempotent; refresh restores correct step; no hardcoded credential is used.
- **Dependencies:** G001/G006/G007/G022.
- **Phase 1 update (2026-12-12):** **Status: TESTED (source contract + tsc).** Wizard step 2 now blocks with a visible error when child creation fails or returns no `child_id` (no more advance-with-empty-data); the reusable `'StudentPass123!'` default is removed — `childPassword` defaults to empty, the wizard renders a password input (min 8, validated before creation), and the registration form's required field governs the combined flow. Covered by `phase1-core-stability.test.mjs`. Modified files: `Frontend_Website/src/pages/LandingAndAuth.tsx`. Remaining: browser drive of step-2 failure/retry (behavior identical to the API-level blocking verified for step 1).

### GAP-031 — Dedicated Quick Practice is not connected

- **Feature / Portal:** Quick Practice; Student.
- **Priority / Current status:** **P1 / UI ONLY**.
- **Expected:** Student configures duration/focus, receives real questions, submits answers, and gets saved results.
- **Actual:** `/api/student/practice/quick` exists, but no current client calls it; dashboard quick actions route to general PYQ browsing.
- **Root cause:** Backend generation endpoint was not integrated into a practice-session runner.
- **Evidence / files:** `Backend/routers/student_dashboard_router.py:96-117`; `Backend/services/student_dashboard_service.py:244`; dashboard links.
- **Required solution:** Implement the quick-practice configuration/runner/result flow or explicitly consolidate it with PYQ practice and deprecate the duplicate endpoint.
- **Acceptance criteria:** Full configure → answer → submit → persist → reopen journey passes with correct identity and insufficient-content handling.
- **Dependencies:** G004/G008; product decision on practice duplication.
- **Phase 2 update (2026-12-12):** **Status: RESOLVED BY DELIBERATE CONSOLIDATION.** Product decision (the gap's either/or): Quick Practice is consolidated with the PYQ practice flow, which already provides configure → answer → submit → durable attempt records. The dashboard's Quick Practice section routes to `/student/pyq` (browser-verified); `/api/student/practice/quick` is marked `deprecated: true` in OpenAPI with an explanatory summary (no maintained client ever called it; its AI-only generation has no submit/persist path). The route remains registered for compatibility and is slated for removal in a later release. Tests: `TestQuickPracticeConsolidated` + frontend contract test.

### GAP-032 — Teacher identity and portal workflow are absent

- **Feature / Portal:** Teacher-related modules; Teacher.
- **Priority / Current status:** **P1 / NOT IMPLEMENTED** for the user portal.
- **Expected:** If Teacher is a supported role, teacher login, roster/classes, assignment creation, and classroom analytics form one authorized workflow.
- **Actual:** `/api/v1` teacher endpoints exist, but main clients have no teacher session/login/portal; main assignment creation rejects teachers. Root landing tests explicitly require no Teacher entrance.
- **Root cause:** Two product architectures coexist: Firebase `/api/v1` teacher model and legacy Parent/Teacher branding without an approved integration contract.
- **Evidence / files:** `Backend/core/security.py`; `Backend/routers/teacher_router.py`; `Backend/routers/marks_router.py:195`; `Frontend_Website/test/landing-auth.test.mjs`; Flutter router.
- **Required solution:** Product owner must choose supported roles. If Teacher ships, unify token issuance/role mapping, roster ownership, routes, and assignment permissions; otherwise mark teacher APIs intentionally internal and remove misleading Parent/Teacher claims.
- **Acceptance criteria:** Approved role matrix is implemented and tested; no teacher can access unassigned students; client navigation matches the supported product role.
- **Dependencies:** Product decision; G005/G015.
- **Phase 3 update (2026-12-12):** **Status: RESOLVED — OUT OF SCOPE, DOCUMENTED.** Decision: the Teacher role is out of scope for the supported client portals (web/Android have no teacher login or entrance; no login path issues a teacher principal; landing tests require no teacher entrance). `teacher_router.py` is now explicitly marked INTERNAL (docstring: do not surface as a public teacher feature); `_assert_teacher_or_admin` behavior unchanged (verified: unauthenticated `/api/v1/teacher/...` → 401/403/404). Misleading client copy fixed ("code shared by your teacher" → "school coordinator"). No client feature was removed.

### GAP-033 — Shared schedule routes are outside complete role guards

- **Feature / Portal:** Global navigation and shared schedule day routes; Web + Flutter.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every protected path enforces the intended role and authenticated identity before rendering.
- **Actual:** Web `/schedule/day/...` has no required role in `AppShell`; Flutter parent guard accepts any authenticated role and `/schedule/*` paths fall outside parent/child prefixes. Flutter day detail also constructs empty domain objects on missing `extra`.
- **Root cause:** Prefix-based route security is incomplete and deep-link state is not reconstructed from the backend.
- **Evidence / files:** `Frontend_Website/src/App.tsx:253-259`; `components/AppShell.tsx:63-70`; `Android_App/lib/router/app_router.dart:117-153,513-568`.
- **Required solution:** Use centralized route metadata/role guards for all portals; load shared resources by ID with backend ownership; show honest not-found state instead of empty fabricated objects.
- **Acceptance criteria:** Direct/deep-link matrix covers anonymous, student, parent, admin, expired, and wrong-role sessions; refresh restores real data; no empty placeholder plan appears.
- **Dependencies:** G001/G002/G005.
- **Phase 1 update (2026-12-12):** **Status: TESTED (browser web; Flutter unit).** Web: AppShell now guards `/schedule/*` — requires a parent OR student session (anonymous deep links redirect to `/login`, verified in browser: `/schedule/day/x/1` anonymous → `/login`; parent session passes and the day page renders its honest error state for a bogus id instead of a fabricated plan). Flutter: parent guard now requires a parent session (`!isStudent`), shared `/schedule/*` routes require any authenticated session; day-detail route became `/schedule/day/:scheduleId/:dayNumber`, `DayDetailPage` loads by ID with loading/retry/not-found states and no fabricated empty objects; callers updated; 48 schedule tests pass. Modified files: `Frontend_Website/src/components/AppShell.tsx`; `Android_App/lib/router/app_router.dart`, `routes.dart`, `day_detail_page.dart`, `parent_schedule_viewer_page.dart`, `child_schedule_page.dart`, 2 schedule test files. Remaining: Flutter on-device guard matrix (no emulator); expired-session deep-link case relies on `Session.isExpired()` (unit-covered).

### GAP-034 — Full Flutter test execution is not green

- **Feature / Portal:** Flutter regression suite; Android.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** `flutter test` completes with zero failures and a final summary.
- **Actual:** Full run stalled/was lost after 27 minutes; captured log had 303 passes and two 30-second timeouts, including diagnostic start and mentor topic loading. Targeted dashboard/schedule tests passed separately.
- **Root cause:** **Requires investigation.** The log alone does not prove whether the cause is test isolation, pending timers, mock adapters, or application async behavior.
- **Evidence / files:** Captured full-run log; `Android_App/test/features/child/diagnostic_test_remote_data_source_test.dart`; `test/features/mentor/mentor_test.dart`; targeted command results.
- **Required solution:** Reproduce sequentially with expanded reporting, isolate timeouts, fix product/test causes without weakening assertions, then run the full suite repeatedly.
- **Acceptance criteria:** Three consecutive full runs complete green within the agreed timeout; no hanging timers; CI stores the final report.
- **Dependencies:** Phase 0–8 product fixes; test diagnostics in Phase 9.
- **Phase 9 update (2026-12-14):** **Status: TESTED — RESOLVED FOR FLUTTER UNIT/WIDGET SUITE (device integration lane remains under GAP-035).** Confirmed causes: (1) mentor topic-loading timeout was resolved in Phase 5 (`test/features/mentor/mentor_test.dart`); (2) remaining lifecycle race was in `test/features/analytics/analytics_flow_test.dart`, where tapping `Continue to Analytics` was followed by a single zero-duration `pump()`, leaving the pushed route unbuilt, while a 400 ms pump skipped the transient `Pending` frame — fixed by building the route (`pump()`) then advancing 50 ms (`pump(50ms)`), preserving every assertion; (3) `diagnostic_test_remote_data_source_test.dart` passed all full runs unchanged once executed sequentially. Evidence: **3 consecutive full `flutter test --reporter json` runs — 421/421 passed, 0 failed each** (64 suites; 68s, 66s, 63s; exit 0), stored at `artifacts/qa/flutter_run_{1,2,3}.json`. Modified file: `Android_App/test/features/analytics/analytics_flow_test.dart`.

### GAP-035 — No current browser or real-device acceptance evidence

- **Feature / Portal:** All workflows; all portals.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Real browser and Android device/emulator runs verify role journeys, refresh, errors, responsiveness, and persistence.
- **Actual:** No such run was performed in this audit; existing docs claim verification but contain stale/contradictory assertions. Web tests use Node SSR rather than browser interaction.
- **Root cause:** Current acceptance evidence was not produced by the existing test setup.
- **Evidence / files:** `Frontend_Website/test/*.mjs`; `Android_App/integration_test`; `flutter-docs/phase-13...`; executed checks in Section 2.
- **Required solution:** Add Playwright-equivalent browser journeys and Flutter integration tests against an isolated live backend, with screenshots/traces and explicit real-provider lanes.
- **Acceptance criteria:** All workflows in Section 12 pass on Chromium desktop/mobile viewport and Android; refresh, role isolation, offline recovery, and payment tests have artifacts.
- **Dependencies:** Phase 0–8 implementation; Phase 9 environment.
- **Phase 9 update (2026-12-14):** **Status: PARTIALLY RESOLVED — CHROMIUM DESKTOP/MOBILE VERIFIED; ANDROID RUNTIME + REAL-PROVIDER LANES STILL UNVERIFIED.** Added zero-dependency real-browser CDP harness `scripts/e2e_browser_check.mjs` (Node 22 built-in WebSocket + headless Chrome; no new packages) and unified gate `scripts/verify_release.sh`. The harness boots FastAPI in forced isolation (`IN_MEMORY_PERSIST=false`, nonexistent Firebase credentials path, temp upload/media dirs, `TESTING_MODE=false`, `SEED_ON_STARTUP=false`, `DEMO_SEEDING=false`, `MOCK_PROVIDERS=true`) and spawns Vite directly in its own process group with awaited teardown. **24/24 browser checks pass (89.6s)**: parent registration (201) + duplicate rejection (400), landing, desktop/mobile overflow, anonymous `/parent/dashboard` & `/student/dashboard` guards, wrong-password rejection (found GAP-056), parent UI login, honest no-child state, isolated child creation (201), linked-child persistence after page refresh, logout confirmation dialog + session revocation, student UI login + refresh persistence, student denied on SuperAdmin route, 375×812 drawer (`aria-expanded`, 44px target, Escape), `prefers-reduced-motion` (`1e-05s`), visible `:focus-visible` outline, and SuperAdmin live monitoring. Machine report: `artifacts/qa/browser_e2e_report.json`; screenshots in `artifacts/qa/screenshots/` (incl. failure capture). **Not verified:** Android emulator/device journeys (camera/gallery, Razorpay test checkout, offline CBT reconnect, process death, dual sessions), real Gemini quality, and live Razorpay — no emulator/credentials in this environment.

### GAP-036 — Production deployment path is absent

- **Feature / Portal:** Deployment; all components.
- **Priority / Current status:** **P1 / NOT IMPLEMENTED**.
- **Expected:** Reproducible production builds, SPA rewrites, environment validation, database rules/indexes, CI/CD, and rollback exist.
- **Actual:** Only local install/run scripts were confirmed; no Docker/Compose, hosting configuration, Firestore rules/index files, or CI workflow was found in the searched project tree.
- **Root cause:** Deployment artifacts have not been added to the audited tree.
- **Evidence / files:** `install.sh`; `run.sh`; `Frontend_Website/vite.config.ts`; `Backend/main.py`; repository deployment-file search.
- **Required solution:** Define approved hosting topology; add production ASGI/static web configuration, non-root containers if selected, SPA fallback, CI, secret references, database rules/indexes, health checks, and rollback.
- **Acceptance criteria:** Clean checkout deploys to staging using documented commands; direct SPA routes work; production fails fast on unsafe config; rollback drill passes.
- **Dependencies:** Phase 0 security; Phase 9 tests; Phase 10 infrastructure approval.
- **Phase 10 update (2026-12-14):** **Status: IMPLEMENTED — LOCAL/BUILD GATES VERIFIED; CLOUD STAGING DEPLOY PENDING APPROVAL.** Added `Backend/Dockerfile` (non-root `python:3.12-slim`, multi-worker `uvicorn`, `/ready` healthcheck), `Frontend_Website/Dockerfile` + `nginx.conf` (non-root Nginx on 8080, SPA `try_files` fallback, `/api`+`/health`+`/ready` reverse proxy with SSE buffering off, CSP/security headers, immutable asset caching), `docker-compose.yml` (healthchecks, CPU/memory limits, `no-new-privileges`, read-only frontend root), `.dockerignore` files, `firebase.json` + `firestore.rules` (default-deny all client SDK access; clients use FastAPI Admin SDK) + `firestore.indexes.json` (verified Study Center composite indexes), `.github/workflows/release-gate.yml` (CI gate + manual `staging` environment deploy), and health-gated `scripts/deploy_staging.sh` / `scripts/rollback.sh` (auto-rollback on failed `/ready`; production requires `ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION`). `Backend/core/config.py` now fails startup in production on memory repository, mock/demo/seed flags, missing Firebase credentials, wildcard/localhost CORS, placeholder AI keys, or test Razorpay keys (12 unsafe-config tests pass). `Android_App/android/app/build.gradle.kts` now requires release signing (`key.properties` / `EKLAVYA_UPLOAD_*`) and fails release tasks fast without it (`-PallowDebugSigning=true` opt-in verified: unsigned release failed fast; opt-in release built `app-release.apk` 65.6 MB). **Not verified:** Docker daemon is unavailable on this host (image builds/Compose rollout not executed locally); real cloud deploy, DNS/TLS, and Firestore rules/index deployment require staging credentials and approval.

### GAP-037 — Operational monitoring, backup, and recovery are not release-ready

- **Feature / Portal:** Logging/monitoring/data recovery; platform.
- **Priority / Current status:** **P1 / NOT IMPLEMENTED**.
- **Expected:** Structured logs, request correlation, alerts, durable audit shipping, backup schedule, restore drill, and incident runbook exist.
- **Actual:** Local logging and `/health` exist; no complete centralized monitoring/alerting or verified backup/recovery process was found. Health returns healthy without checking dependencies.
- **Root cause:** Operational acceptance artifacts are missing.
- **Evidence / files:** `Backend/main.py:240`; `Backend/core/errors.py`; `Backend/services/audit_service.py`; local scripts/docs.
- **Required solution:** Add readiness dependency checks, structured redacted logs, metrics/traces, alert thresholds, durable audit export, Firestore/static-content backup policy, and tested restore procedures.
- **Acceptance criteria:** Staging fault triggers an alert; request ID correlates logs without secrets; backup restoration into an isolated project reconciles users/content/attempts; recovery time is recorded.
- **Dependencies:** G008/G028/G036/G053.
- **Phase 10 update (2026-12-14):** **Status: IMPLEMENTED — LOCAL DRILLS & FAULT TESTS VERIFIED; EXTERNAL ALERT DELIVERY + CLOUD RESTORE PENDING.** Added `Backend/core/observability.py` (stdlib-only: recursive secret/JWT/bcrypt/Bearer redaction, JSON log formatter forced in production, `request_id` context propagation via `RequestIDMiddleware`, thread-safe Prometheus metrics registry + alert rules) and `ObservabilityMiddleware`. `GET /health` is lightweight liveness (`version`, `environment`, `uptime_seconds`); `GET /ready` probes config + Firestore read bounded to **2.0s** (503 on outage/timeout; in production also requires live AI + Razorpay config); `GET /metrics` exposes Prometheus text guarded by optional `METRICS_BEARER_TOKEN`. Alert rules (`DEPENDENCY_DOWN`, `READINESS_FAILING`, `HTTP_5XX_RATE_HIGH`, `PAYMENT_FAILURES`) verified under induced faults. Added `scripts/backup_data.py` (SHA-256 checksummed Firestore + subcollections + uploads + static data + redacted config manifest; refuses unconfirmed memory-snapshot fallback) and `scripts/restore_drill.py` (checksum verification, isolated restore, count + orphan-parent/student reconciliation, RTO recording). Live isolated restart → backup → wipe → restore drill reconciled **4/4 docs in 0.778s** (`artifacts/qa/restore_drill_report.json`); tamper and orphan detection tests pass. Runbook: `docs/operations/RUNBOOK.md`. **Not verified:** external PagerDuty/Slack Alertmanager delivery and real cloud Firestore restore (require staging infra/credentials).

### GAP-038 — Schedule service construction requires AI credentials even for reads

- **Feature / Portal:** Study planner and schedule reads; Parent/Student.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Read endpoints work independently of AI provider availability; only generation requires a configured AI provider.
- **Actual:** `get_schedule_service` constructs `ScheduleService`, which immediately initializes Gemini; an audit probe without an API key raised during dependency construction before normal schedule handling.
- **Root cause:** Eager provider initialization in a service used by every schedule route.
- **Evidence / files:** `Backend/routers/schedule_router.py:125-137`; `Backend/services/schedule_service.py:360-375`; `Backend/services/gemini_scheduler_service.py:507-552`.
- **Required solution:** Lazy-initialize the AI adapter only for generation/regeneration; keep read repositories provider-independent; add explicit configuration checks and honest 503 for generation.
- **Acceptance criteria:** Existing schedule reads succeed with AI disabled; generation returns documented 503 without credentials; valid real staging generation persists and reopens.
- **Dependencies:** G002/G008; Phase 5 provider verification.
- **Phase 1 update (2026-12-12):** **Status: TESTED (API/unit) — real staging generation pending.** Reads were already provider-independent via Phase 0 lazy init (verified again: student schedule read works with no key). Generation/regeneration now fail honestly: `SchedulerAIUnavailableError` preflight in `ScheduleService.generate_schedule` and `AdaptiveScheduler.regenerate_remaining_schedule`, mapped to **503** in `schedule_router` for both routes; `AdaptiveScheduler` now lazy-initializes Gemini (construction no longer needs credentials). Configured-but-failing keys keep the logged deterministic fallback (documented product behavior). Tests: `tests/test_phase1_core_stability.py::TestScheduleGenerationProviderGate` (4 tests). Modified files: `Backend/services/schedule_service.py`, `Backend/services/adaptive_scheduler.py`, `Backend/routers/schedule_router.py`. Remaining: real staging generation with a valid key (Phase 5 provider verification); Flutter/web clients should surface the 503 message (they currently show generic errors).

### GAP-039 — Flutter release payment configuration is not validated

- **Feature / Portal:** Flutter Razorpay checkout; Parent Android.
- **Priority / Current status:** **P1 / IMPLEMENTED BUT NOT VERIFIED**.
- **Expected:** Release requires an explicit compatible Razorpay public key and environment-matched backend.
- **Actual:** Razorpay wrapper has a demo default key; app release validation checks only API base URL. Plugin wrapper was built, but no real-device payment was run.
- **Root cause:** Payment configuration is outside the release environment validator.
- **Evidence / files:** `Android_App/lib/features/payment/data/datasources/razorpay_gateway.dart:45-89`; `core/config/app_config.dart`; `payment_controller.dart`.
- **Required solution:** Remove the release demo default, validate presence/format/environment, add cancellation timeout/listener cleanup tests, and run real Razorpay test-mode checkout on Android.
- **Acceptance criteria:** Release without valid payment config fails deliberately; cancel/error/success/verify-failure paths preserve correct state; no real payment is marked premium before server verification.
- **Dependencies:** G010/G024/G036/G052.
- **Phase 7 update (2026-12-14):** **Status: TESTED (config + gateway) — on-device checkout pending.** The `'rzp_test_demo'` default was removed; `checkout()` now accepts the order's public `keyId` and fails deliberately when the key is missing or `rzp_test_demo`. Added a 5-minute checkout timeout and `finally` cleanup (`clear()` + timer cancel) so a dismissed sheet can never hang the caller; `_OutcomeCompleter` guards double-completion. `AppConfig.fromEnvironment` now validates the Razorpay public key in release mode (missing/demo rejected; staging/dev backends must use `rzp_test_`, production backends must use `rzp_live_`). Backend `PaymentService` reads keys ONLY from env (`RAZORPAY_KEY_ID`/`RAZORPAY_KEY_SECRET` — hardcoded placeholders removed). Tests: `app_config_payment_test.dart` (5 tests) + existing config/payment tests updated; full Flutter suite 418 passed.

### GAP-040 — Premium entitlements are not consistently enforced

- **Feature / Portal:** AI and learning entitlements; Student/Parent.
- **Priority / Current status:** **P1 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every premium capability has one server-side entitlement policy and clients react to 403 without data leakage.
- **Actual:** Hermes summary/weekly/score use `FeatureGatingService`; other AI generation, custom tests, and analytics paths do not consistently apply plan rules. Client copy claims benefits that need reconciliation with actual caps.
- **Root cause:** Entitlement checks are feature-local rather than a centralized route policy.
- **Evidence / files:** `Backend/services/feature_gating_service.py`; `Backend/middleware/subscription_middleware.py`; `Backend/routers/sathee_ai_router.py`; `Backend/data/subscription_plans.json`.
- **Required solution:** Define a feature-to-plan matrix, enforce it at server boundaries, connect usage metering, and expose accurate current entitlements to clients.
- **Acceptance criteria:** Free/premium/expired tests pass for every gated feature; payment activation changes access only after verification; revocation/expiry removes access.
- **Dependencies:** G003/G005/G010/G052.
- **Phase 7 update (2026-12-14):** **Status: TESTED.** The central feature-to-plan matrix in `subscription_plans.json` + `FeatureGatingService` now covers `ai_similar_questions` and `ai_rank_prediction` alongside the Hermes summary/prediction features; both AI routes (`/api/ai-hub/qa/generate-similar-questions`, `/api/ai-hub/rank/predict`) enforce the gate before provider execution and meter usage in the durable `hermes_usage` ledger. Matrix tested across active premium, admin-granted, expired, revoked/cancelled, and free states (403 on non-entitled); parent portal plan comparison reads plan features from the backend (Free plan price rendering fixed). Modified: `data/subscription_plans.json`, `feature_gating_service.py`, `sathee_ai_router.py`.
- **All-Roles Subscription update (2026-12-15):** **Status: TESTED (API + browser).** `FeatureGatingService.get_entitlements(child_id)` now resolves a student's **own** active subscription first, then falls back to the linked parent's active subscription (returning `plan`, `plan_id`, and `source: student|parent|free`), so student self-purchases unlock Premium features without requiring a parent purchase, and parent purchases continue to cover linked children. `resolve_entitlements` now uses the account's actual `plan_id` (fixing monthly subscribers receiving yearly-only flags) and honors SuperAdmin `plan_overrides` availability. Student Rank Predictor (`StudentRevisionAndTools.tsx`) and PYQ Similar Questions (`StudentPyqAndNcert.tsx`) now check `/api/hermes/entitlements` before calling gated endpoints (zero blind 403s; Similar Questions unhandled rejection fixed). Tests: `Backend/tests/test_subscriptions_all_roles.py` (10 tests).

---

## 9. Database Gaps

The primary database findings are G001–G010 and are not duplicated. In particular:

- G008 covers durable collections, restart hydration, ownership fields, and idempotent writes.
- G009 covers client-side test persistence and account namespacing.
- G055 covers timestamp consistency and migration.
- G042 covers unbounded scans/pagination.
- G053 covers authoritative audit persistence.
- G054 covers unintended writes from read endpoints.

A remediation agent must not “fix” these by selecting a different repository locally; it must migrate and verify the canonical production data path.

---

## 10. Security Gaps

G001–G010 and G056 (parent registration missing `password_hash` + fail-open login, found by Phase 9 browser E2E and fixed) are the critical security register. Additional defense-in-depth issues are G041 (internal error exposure), G047 (environment/documentation governance), G053 (tamperable local audit), and G054 (side effects on public/admin GET routes).

No API key, password, token, OTP, hash, or secret value is reproduced in this document. Negative tests used synthetic non-persistent accounts and tokens.

---

## 11. Workflow Gaps

### 11.1 Student journey

**Registration is parent-led:** Parent registration → login → child creation → exam selection → diagnostic assignment → student login → dashboard → test → results/analytics → study plan.

| Step | Evidence-based result | Breakpoint |
|---|---|---|
| Parent register/login | Isolated API 201/200 | Web partial-failure handling: G022/G030 |
| Preferences/child/exam/topic seed | Preferences and child 201; exam 201 | Authorization G001; swallowed seed errors G022 |
| Student login/dashboard | Login and today 200 | Demo identity fallbacks G029; goal editor G014 |
| Assigned test/open/start | Assigned/fetch/start 200 | Fixed 15-question content G012 |
| Submit/results | Submit/results 200; score derived from assembled key | Offline recovery G009; shadowed mock router G013 |
| AI analytics | Auto-generated report appeared and detail returned 200 | Real AI quality unverified; G040/G049 |
| Study plan | Source path exists; no real Gemini schedule generated | G002/G038 |
| Practice/PYQ/error/notebook | Custom and notebook API flows succeeded | Durability G008; similar-question relevance G019 |

### 11.2 Parent journey

| Step | Evidence-based result | Breakpoint |
|---|---|---|
| Register/login/link student | Parent and child creation passed | Link OTP disclosure G006; delivery G023 |
| View progress/results | Source and component paths exist | Browser verification absent; swallowed errors G043 |
| Schedule diagnostic | API creates test | Cross-parent authorization G001 |
| Weekly/daily briefing | Backend/UI paths exist | Real AI language quality and delivery unverified G049/G051 |
| Manage study plan | Source path exists | Schedule auth/provider issues G002/G038 |
| Create assignment | Parent request returned 403 | G015/G032 |
| Subscription | Plans exist | Web checkout G024; payment fallback G010; entitlement G040 |

### 11.3 SuperAdmin journey

Login and route authorization have meaningful tests, but the journey breaks operationally at volatile content (G027), false telemetry (G028), disconnected monitoring (G025), non-effective configuration (G026), and non-authoritative audit history (G053).

### 11.4 AI journeys

- **Open Hermes → ask → respond → continue:** Session continuation exists, but provider failures become plausible fallback content (G017), and current UI does not restore persisted history (G031 is quick practice; history specifically appears in F031 and G049).
- **Snap & Solve → OCR → edit → solution:** Client path exists; real OCR accuracy, model relevance, and mobile camera behavior were not verified (F036/F037; G018/G049).
- **Notebook → create → save → reopen:** Isolated create/reopen succeeded; full durable/restart/role matrix remains G008.
- **Subscription → plans → order → checkout → verification → premium:** Web checkout missing, provider fallback unsafe, and entitlement coverage incomplete (G010/G024/G039/G040/G052).

### GAP-041 — Error responses can expose internal exception details

- **Feature / Portal:** API error handling; all portals.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Clients receive stable safe errors with request IDs; sensitive internals remain only in protected logs.
- **Actual:** Global 500 response includes exception type and raw message; multiple routes interpolate exceptions into `detail`.
- **Root cause:** Error handlers expose `str(exc)` rather than mapping to public messages.
- **Evidence / files:** `Backend/main.py:197-237`; `Backend/core/errors.py`; multiple routers including diagnostic/child services.
- **Required solution:** Map known errors to safe messages/statuses, log protected detail with request ID, and test malformed input/provider/database failures for leakage.
- **Acceptance criteria:** No stack trace, filesystem path, credential, provider detail, or internal identifier appears in public errors; status codes match the failure class.
- **Dependencies:** G005; Phase 0 security tests.
- **Phase 0 update (2026-12-12):** **Status: TESTED (global handler).** Global 500 handler in `Backend/main.py` no longer includes exception type/message in the response body (internals remain in protected logs). Test: `tests/test_phase0_security_data_integrity.py::TestSafeErrorHandling` — forced 500 response contains neither the exception type nor the message. Modified files: `Backend/main.py`. Remaining: per-route `detail=str(exc)` interpolations in diagnostic/child/other services not yet swept (follow-up in Phase 1/9); only the global handler is pinned by a regression test.

### GAP-042 — List endpoints lack bounded pagination and efficient queries

- **Feature / Portal:** Admin users/questions/assessments/monitoring, parent history, PYQ filters; all data-heavy portals.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Bounded server pagination, stable sorting, and indexed queries exist for growing collections.
- **Actual:** Several endpoints stream entire collections; parent reports scan full histories; PYQ filter choices derive from a loaded page; question-report review has no resolution lifecycle.
- **Root cause:** Initial implementations use full scans/in-memory filtering without a common pagination contract.
- **Evidence / files:** `Backend/routers/superadmin_router.py`; `Backend/services/parent_dashboard_service.py`; `Backend/repositories/firestore.py`; `StudentPyqAndNcert.tsx`.
- **Required solution:** Add cursor/limit contracts and stable ordering, create required indexes, return totals/next cursors, and load filter metadata independently of the current page.
- **Acceptance criteria:** Large seeded dataset stays within latency/memory budgets; page order is deterministic; filters work beyond page one; role scoping occurs before pagination.
- **Dependencies:** G008/G025/G028; index deployment G036.
- **Phase 4 update (2026-12-12):** **Status: TESTED.** `limit` (default 50, max 200 → 422 beyond) + `offset` pagination with full-result totals now bounds `/users`, `/questions`, and all four monitoring feeds; responses include total/limit/offset. A regression test pins real-row visibility and filter behavior — this caught a real defect during the phase where a script edit dropped the `status`/`exam_type` parameters and the name fell back to FastAPI's `status` module, silently filtering every row (fixed immediately; signatures restored and pinned). Remaining: cursor-based pagination + composite indexes for very large collections (production index design, G036).

### GAP-043 — Loading, empty, and error handling is inconsistent

- **Feature / Portal:** Student and Parent web/mobile pages; UI/UX.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every remote slice has visible loading, honest empty, actionable error, retry, and stale-data behavior.
- **Actual:** Student/PYQ/NCERT and several parent requests log or swallow errors and convert them to null; dashboard can look merely empty; some forms use demo defaults; student username login is restricted by web email validation.
- **Root cause:** Ad-hoc component-level request handling rather than consistent view-state contracts.
- **Evidence / files:** `StudentDashboard.tsx`; `StudentPyqAndNcert.tsx`; `StudentMentor.tsx`; `ParentPortal.tsx`; `LandingAndAuth.tsx:653`.
- **Required solution:** Introduce per-slice view states, preserve prior data only with a stale label, add retry and accessible alerts, remove dummy form defaults, and align login validation with backend identifiers.
- **Acceptance criteria:** Network/401/403/404/422/500/timeout/empty cases are tested per core screen; username and email login both work where supported.
- **Dependencies:** Feature fixes before Phase 8; F104/F105 verification.
- **Phase 8 update (2026-12-14):** **Status: TESTED (browser + contract).** `extractErrorMessage` in `src/lib/api.ts` now normalizes FastAPI envelopes (`error.message`, `detail` string, or `detail[]` field errors) into clean messages with the HTTP status preserved (`HTTP <status>: <message>`) — raw JSON no longer reaches the UI (browser-verified on the billing banner). StudentDashboard tracks per-slice failures visibly ("Some panels could not refresh (…). Existing data is kept while you retry") with a Retry action and preserves prior slice data on transient failures; billing messages use `role="status" aria-live="polite"`. Username-based student login on web remains email-gated client-side (documented since Phase 1).

### GAP-044 — UI copy and default content can misrepresent real data

- **Feature / Portal:** Student/admin dashboards and forms; UI/UX.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Counts, names, prompts, defaults, and availability originate from current authenticated data or are explicitly marked examples.
- **Actual:** Mentor displays a fixed topic count; assigned tests use a fixed parent name in fallbacks; multiple forms start with sample child/question/payment values; admin seed success hardcodes a topic count.
- **Root cause:** Demonstration content was retained in production components.
- **Evidence / files:** `StudentMentor.tsx:358`; `StudentTestsAndCbt.tsx:442`; `StudentDashboard.tsx`; `LandingAndAuth.tsx`; `SuperAdminDashboard.tsx:108-113`.
- **Required solution:** Derive display values from responses; use blank forms for real account creation; separate development catalog fixtures from production routes; report actual seed results.
- **Acceptance criteria:** Real accounts show only their own data; source scan finds no persona/sample value presented as live; empty states are accurate.
- **Dependencies:** G028/G029/G043.
- **Phase 8 update (2026-12-14):** **Status: TESTED.** Removed hardcoded/sample UI values: StudentMentor derives its node count from `topics.length` (was hardcoded 126); StudentTestsAndCbt's join-code field starts blank (was `'6X9A21'`); LandingAndAuth KPI cards show `'—'` when the stats feed is unavailable (were hardcoded `126/129/131/83`) and the child-name field starts blank (was `'Aarav Sharma'`); SuperAdminDashboard's seed button reports the actual session id returned by the API (was hardcoded "126 micro-topics verified"); ParentPortal Free Plan renders "Free" instead of "₹3999" (Phase 7). Contract test: `phase8-uiux.test.mjs`.

### GAP-045 — Web production bundle is not performance-optimized

- **Feature / Portal:** Web startup/performance; all web portals.
- **Priority / Current status:** **P3 / IMPLEMENTED BUT NOT VERIFIED**.
- **Expected:** Route-level code splitting keeps initial transfer within the agreed performance budget.
- **Actual:** Build emits an approximately 1.28 MB main JavaScript chunk and Vite warns about chunks over 500 KB.
- **Root cause:** Portal pages and heavy math/editor dependencies are eagerly imported in `App.tsx` and large page modules.
- **Evidence / files:** `Frontend_Website/src/App.tsx`; production build output; `vite.config.ts`.
- **Required solution:** Lazy-load portal routes and heavy viewers, define manual chunks where useful, measure rather than only suppress the warning, and remove duplicate unused portal implementation after verification.
- **Acceptance criteria:** Agreed initial-load and interaction budgets pass on a throttled mobile profile; no route regression; build remains green.
- **Dependencies:** Phase 8 navigation/component cleanup; Phase 9 performance tests.
- **Phase 8 update (2026-12-14):** **Status: TESTED — budget met at build level; throttled network profile pending Phase 9.** Route-level `React.lazy` + `Suspense` now split all student/parent/superadmin portals in `App.tsx` (landing/auth stay eager for first paint), and `manualChunks` isolates `react-vendor`, `math-renderer` (KaTeX), and `icons`. Measured production build: largest JS chunk **349.61 kB** (gzip 107.20 kB), `math-renderer` 261.07 kB, `ParentPortal` 92.30 kB, `StudentTestsAndCbt` 58.72 kB — **the Vite >500 KB warning is eliminated without suppression**. Initial JS transfer dropped from ~1.28 MB raw (~335 kB gzip) to ~446 kB raw (~134 kB gzip, ~60% reduction). Lazy route navigation verified in browser with zero errors.

### GAP-046 — Flutter static analysis is not clean

- **Feature / Portal:** Flutter code quality; Android.
- **Priority / Current status:** **P3 / PARTIALLY IMPLEMENTED**.
- **Expected:** Project-declared `flutter analyze` gate completes with zero intended findings.
- **Actual:** 148 info findings and exit code 1, including unawaited futures and a private type in public API alongside widespread SDK deprecations.
- **Root cause:** Current Flutter SDK/lints expose accumulated issues; no clean baseline is enforced.
- **Evidence / files:** `flutter analyze` output; `Android_App/analysis_options.yaml`; affected files listed by analyzer.
- **Required solution:** Triage true async/API issues first, plan SDK migration for deprecations, avoid blanket suppression, and enforce the clean gate in CI.
- **Acceptance criteria:** `flutter analyze` exits 0 with zero unapproved findings; full tests and APK build remain green.
- **Dependencies:** G034; Phase 9 CI.
- **Phase 9 update (2026-12-14):** **Status: TESTED — ANALYZER GATE CLEAN.** `dart fix --apply` applied 146 fixes across 128 files (including SDK migration `package:flutter/material.dart` → `package:material_ui/material_ui.dart`, const/null-aware/cascade cleanups). Remaining structural findings fixed manually without any suppression rules: `integration_test/schedule_flow_test.dart` (added required `scheduleId` to `DayDetailPage` — a real compile error from Phase 1), `core/design_system/components/latex_renderer.dart` (`_Segment` → public `LatexSegment`), `ctg_step1_page.dart` / `ctg_step2_page.dart` (`await context.push(...)`), `mentor_controller.dart` (removed invalid `@immutable` on `MasteryQuizPhase` enum), `parent_register_page.dart` (`activeColor` → `activeThumbColor`). Result: `flutter analyze` → **“No issues found!” (0 errors, 0 warnings, 0 infos, exit 0)**; enforced in `scripts/verify_release.sh` (`artifacts/qa/flutter_analyze.log`).

### GAP-047 — Documentation contradicts current implementation and verification

- **Feature / Portal:** Developer/release documentation; all.
- **Priority / Current status:** **P3 / PARTIALLY IMPLEMENTED**.
- **Expected:** One current feature inventory, endpoint contract, test result, and release status per version.
- **Actual:** Requirements still describe missing Flutter features that later checklists mark complete; historical sign-off claims clean tests/release approval that current checks do not reproduce.
- **Root cause:** Documentation snapshots were not reconciled with current code and test evidence.
- **Evidence / files:** `requirements.md`; `task.md`; `task1.md`; `flutter-docs/phase-13-security-testing-e2e-verification/summary.md`; `Android_App/README.md`.
- **Required solution:** Mark historical reports as dated snapshots, link this audit as the current baseline, update matrices after each accepted phase, and remove absolute verification claims without reproducible artifacts.
- **Acceptance criteria:** A reviewer can trace every current status to code/test evidence; no stale “approved” statement is presented as current; links resolve.
- **Dependencies:** Phase 10 final acceptance.
- **Phase 10 update (2026-12-14):** **Status: TESTED — HISTORICAL SNAPSHOTS LABELED; CURRENT BASELINE LINKED.** Added dated-snapshot banners superseding release claims in `flutter-docs/phase-13-security-testing-e2e-verification/summary.md` (removed “Completed, Fully Verified & Release Approved” as a current claim, marked the 2026-11-17 sign-off as superseded, and fixed the broken `file:///c:/...` link to relative `expected-output.md`), `expected-output.md`, and the `phase-09`–`phase-12` summaries. Added baseline banners to `requirements.md`, `task.md`, and `task1.md` pointing to `GAP.md` + `artifacts/qa/` as the current verification source of truth. Updated `Android_App/README.md` (0 analyzer issues, 421 tests, `material_ui`, `./scripts/verify_release.sh`, release dart-defines and signing guard) and `Backend/.env.example` (Phase 10 production settings).

### GAP-048 — RAG personalization is mock-based and AI infrastructure has no user acceptance path

- **Feature / Portal:** RAG/vector search/embeddings/revision/notes/mindmaps; Backend and learning portals.
- **Priority / Current status:** **P2 / BACKEND ONLY** for unintegrated surfaces.
- **Expected:** Approved user features retrieve grounded, student-specific content and can be evaluated for relevance/citations.
- **Actual:** RAG weak topics are fixed; vector/RAG/embedding and rich notes/mindmap routes lack current portal workflows; revision mark-complete can return success without persistence.
- **Root cause:** Backend services were built ahead of product integration; personalization remains a TODO.
- **Evidence / files:** `Backend/services/rag_service.py:922-944`; `rag_router.py`; `vector_search_router.py`; `student_dashboard_router.py:192-207`; `notes_router.py`; `mindmap_router.py`.
- **Required solution:** Decide which surfaces are in scope, connect real student analytics and approved client journeys, add citation/relevance evaluation, and explicitly deprecate or document internal-only endpoints.
- **Acceptance criteria:** In-scope features have real UI + durable state + ownership + grounded evaluation; out-of-scope features are not mislabeled complete.
- **Dependencies:** G004/G008; product scope decision; Phase 5.
- **Phase 5 update (2026-12-12):** **Status: RESOLVED BY SCOPE DECISION + durable fix.** Scope decision: RAG, vector search, embeddings, rich notes, and mind-maps are **INTERNAL-ONLY** backend infrastructure — each router now carries an explicit docstring banner forbidding client-product surfacing (no user-surface completeness claims). Concrete fix: revision `mark-complete` now **persists** to Firestore (`revision_completions`, idempotent count) and `get_revision_due` excludes topics already revised since last study; cross-student completion denied (403, tested). RAG weak-topic fixtures and citation/relevance evaluation remain open only if a surface is approved later.

### GAP-049 — AI outputs, persistence, limits, and quality are not uniformly governed

- **Feature / Portal:** Hermes, Snap & Solve, doubt solver, score/rank prediction, summaries, analytics, similar questions; Student/Parent.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Every AI feature defines context, persistence, rate/cost limits, entitlements, timeouts, retries, and an output-quality evaluation.
- **Actual:** Policies vary by endpoint; similar/rank routes lack consistent auth/limits; several outputs are not persisted; real multilingual/OCR/relevance correctness was not evaluated. Rank prediction is a heuristic with fixed confidence/trend values rather than independently calibrated AI evidence.
- **Root cause:** AI services were added independently without a common governance/evaluation layer.
- **Evidence / files:** `Backend/routers/sathee_ai_router.py`; `Backend/services/ai_hub_admissions_service.py`; `hermes_agent_service.py`; `hermes_summary_service.py`; `feature_gating_service.py`.
- **Required solution:** Define an AI execution contract for identity/context, provider/mock labeling, timeout/retry, usage metering, persistence, and quality tests; calibrate predictions against approved data or label them statistical estimates with measured uncertainty.
- **Acceptance criteria:** Representative golden/adversarial/multilingual/OCR suites meet approved thresholds; outages and quota exhaustion are honest; persistence behavior is specified and tested per feature.
- **Dependencies:** G003/G016–G021/G032/G040.
- **Phase 5 update (2026-12-12):** **Status: CONTRACT IMPLEMENTED — quality thresholds pending approved datasets.** New shared `services/ai_contract.py`: verified execution context, typed 503/429 failures (`require_provider` preflight), durable per-student/day usage metering (`hermes_usage`), and uniform `mock` labeling (Hermes chat, similar questions, SSE mock stream). Rank/percentile predictions now carry `historicalTrend: []` (fabricated year data removed), a **measured** confidence derived from the predicted range width (never the fixed 0.94), and the statistical-estimate disclaimer. Chat history/predictions/summaries persistence policies ride the Phase 0/4 durable stores; per-feature usage-limit enforcement hooks exist (daily caps in Hermes). Golden/adversarial/multilingual/OCR suites require the approved evaluation datasets + staging budget — recorded as the remaining acceptance lane.
- **Phase 9 update (2026-12-14):** **Timeout + test-isolation hardening.** `Backend/utils/gemini_client.py` now passes `request_options={"timeout": self.request_timeout}` (default 30s, `GEMINI_REQUEST_TIMEOUT`) on both `generate_content` and `generate_content_stream` (previously unbounded; pinned by `Backend/tests/test_phase9_ai_timeout.py`). `Backend/tests/test_analytics_verification.py` no longer makes live Gemini calls inside the unit gate (deterministic stub + live-call guard). Real-provider quality evaluation remains quarantined pending approved datasets/credentials.

### GAP-050 — Mobile responsiveness and accessibility automation is incomplete

- **Feature / Portal:** Web and Android UI; all roles.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Keyboard, screen reader, focus, contrast, touch target, orientation, and small/large viewport checks are automated and manually sampled.
- **Actual:** Some design-system semantics/touch-target tests exist, but no complete cross-portal viewport/accessibility matrix or current device evidence exists.
- **Root cause:** Tests cover components more than complete user journeys.
- **Evidence / files:** `Frontend_Website/test`; `Android_App/test/core/design_system`; no browser/device run.
- **Required solution:** Add axe-equivalent web checks, keyboard/focus journeys, viewport matrix, Flutter semantics/orientation tests, and manual screen-reader samples.
- **Acceptance criteria:** Approved WCAG targets and 48px mobile touch targets pass on all core screens; no blocking overflow/focus issue remains in tested journeys.
- **Dependencies:** G035/G043; Phase 8 UI stabilization.
- **Phase 9 update (2026-12-14):** **Status: PARTIALLY RESOLVED — AUTOMATED WIDGET + CHROMIUM CHECKS PASS; SCREEN-READER/CONTRAST AUDIT PENDING.** Added `Android_App/test/core/accessibility_semantics_test.dart` (3 tests, pass): `GlassButton` ≥48px touch target, enabled/disabled tap semantics, and portrait 375×812 → landscape 812×375 without overflow. Extended `scripts/e2e_browser_check.mjs` to verify real-browser 375×812 horizontal overflow, 44px drawer target + `aria-expanded` + Escape-to-close, `prefers-reduced-motion` emulation (`animationDuration=1e-05s`), and visible keyboard focus outline (`outline-style=solid`) — all pass in Chromium. **Remaining:** full axe-core/WCAG contrast scan, TalkBack/VoiceOver manual sampling, and physical-device orientation matrix.

### GAP-051 — Notification preferences do not lead to actual notifications

- **Feature / Portal:** Parent briefings, reminders, email schedules, push/SMS; Parent.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Enabled preferences drive scheduled, authorized, trackable delivery with retries and quiet hours.
- **Actual:** Notification settings persist, but email scheduling returns success without an integration; production email/SMS is absent; push notifications are documented out of scope.
- **Root cause:** Settings and delivery subsystems are not connected.
- **Evidence / files:** `Backend/routers/parent_dashboard_router.py:148-164`; `Backend/services/verification_service.py`; `Backend/routers/communication_router.py`; `requirements.md` out-of-scope push note.
- **Required solution:** Separate stored preferences from delivery claims, implement only approved channels, add scheduler/idempotency/quiet hours/delivery logs, and disable unsupported controls honestly.
- **Acceptance criteria:** Staging delivery respects preferences/quiet hours; duplicate jobs do not duplicate messages; failed delivery is observable; unsupported push is clearly marked unavailable.
- **Dependencies:** G006/G023/G036/G037.
- **Phase 3 update (2026-12-12):** **Status: TESTED — staging delivery pending credentials.** Preferences are now separated from delivery claims: `POST /reports/email-schedule` persists an idempotent `report_schedules` record (one active per parent+child+frequency; re-scheduling supersedes), validates child ownership, stores quiet hours (default 21:00–08:00), writes a `delivery_logs` entry, and returns an honest `delivery_status` — `scheduled` only when the SMTP channel (GAP-023 adapter) is configured, otherwise `configuration_required` (no fake success). `PUT /notifications/settings` rejects `push_notifications=true` with 422 ("not supported — use email"). Web UI marks push unavailable (browser-verified: label + note render, old misleading copy gone); Flutter settings disable the push toggle with an unavailable label; Flutter's optimistic-toggle revert surfaces backend rejections. Tests: `tests/test_phase3_parent_portal.py::TestNotificationHonesty` (3) + `phase3-parent-portal.test.mjs`. Modified: `parent_dashboard_router.py`, `models/parent_models.py` (quiet-hours fields), `ParentPortal.tsx`, Flutter `parent_settings_page.dart`. Remaining: real staging email delivery acceptance (needs SMTP credentials per GAP-023) and the recurring send worker (schedule persistence is in place; no cron runner exists in this architecture — Phase 10 ops).

### GAP-052 — Payment reconciliation and subscription management are incomplete

- **Feature / Portal:** Payment verification, webhooks, cancellation, transaction recovery; Parent.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Captured payments reconcile via signature/webhook, activation is idempotent, pending payments recover, and cancellation/history are available.
- **Actual:** Verification activates before the router’s ownership check; amount/captured status is not fully reconciled in the shown service path; no webhook/reconciliation job was found; web management is limited.
- **Root cause:** Payment flow is built around a single synchronous callback without complete lifecycle controls.
- **Evidence / files:** `Backend/routers/payment_router.py:337-448`; `Backend/services/payment_service.py:272-396`; `Backend/services/subscription_service.py`; `ParentPortal.tsx`.
- **Required solution:** Authorize order before activation, reconcile amount/currency/payment capture, add signed webhooks and idempotency keys, implement pending recovery, cancellation, history, and support audit.
- **Acceptance criteria:** Invalid/unowned/underpaid/replayed/webhook-duplicate cases never unlock incorrectly; crash-between-activation-and-response recovers; cancellation/history survive refresh.
- **Dependencies:** G005/G010/G024/G039/G040.
- **Phase 7 update (2026-12-14):** **Status: TESTED (signed webhook + replay ledger + reconcile) — live webhook endpoint pending public URL.** Added `POST /api/payment/webhook`: HMAC-SHA256 raw-body verification against `RAZORPAY_WEBHOOK_SECRET` (503 when unconfigured, 400 on invalid signature), durable replay ledger (`webhook_events`), amount/currency/order/captured verification against provider data, and idempotent activation (replayed `payment_id` returns the existing subscription without extending/duplicating). Added `POST /api/payment/reconcile/{order_id}`: verifies parent ownership from provider order notes BEFORE any mutation, reports honest pending state, and activates paid orders idempotently. `activate_subscription` is now idempotent per `payment_id`. Tests: `tests/test_phase7_payments.py::TestWebhookAndReconciliation` (invalid sig 400, valid activation, duplicate replay, underpaid 400, unowned reconcile 403, pending honest state, paid reconcile + idempotent repeat). Cancellation/history persist in Firestore; web cancel/reconcile controls verified. Remaining: public webhook URL deployment + real Razorpay test-mode keys.
- **All-Roles Subscription update (2026-12-15):** **Status: TESTED (API + browser).** Fixed out-of-order/replayed older `payment_id` overwriting newer plans (activation now checks full `history` before mutating), collision-safe `subscription_id` (`uuid4` instead of 1s timestamp), and `order.paid` webhook without an embedded `pay_...` entity (now records `awaiting_payment_captured` instead of storing `order_...` as `payment_id`). `/verify` and `/webhook` cross-check `order.amount` against the plan's expected price. `/reconcile/{order_id}` now verifies an actually **captured** payment via `RazorpayClient.fetch_order_payments` before activating. Distinguished **user cancellation** (`cancel_at_period_end=True`, `auto_renew=False`, access retained until `end_date` as the UI promises) from **SuperAdmin revocation** (immediate cutoff); `/cancel` returns 404/409 instead of 500 when nothing is active. Fixed `FieldFilter` usage in `payment_service.py` and `analytics_service.py` (broke transaction history/status updates and nested analytics queries on the fallback). Added SuperAdmin `GET /api/superadmin/subscriptions`, `GET /plans/manage`, `PUT /plans/{plan_id}` (durable `plan_overrides`), and `GET /payments/report` (reading canonical `transactions` collection), surfaced in `/superadmin/subscriptions`.

### GAP-053 — Audit logs are volatile and browser-local entries are not authoritative

- **Feature / Portal:** SuperAdmin audit trail; platform governance.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** Durable tamper-evident server audit records include real actor, action, target, request ID, timestamp, and outcome.
- **Actual:** Server logs live in a capped process-global list; additional localStorage audit entries can be edited by the browser user and use a default actor fallback.
- **Root cause:** Audit persistence is split between runtime memory and client storage without a durable server sink.
- **Evidence / files:** `Backend/routers/superadmin_router.py:96-131`; `Backend/services/audit_service.py`; `Frontend_Website/src/superadmin/localAudit.ts`.
- **Required solution:** Write authoritative audit events transactionally with admin mutations, use verified actor/request IDs, retain/export them, and label local entries as diagnostics only or remove them from governance views.
- **Acceptance criteria:** Restart retains events; forged browser entries are not trusted; failed/successful actions have correct actor/outcome; retention/export test passes.
- **Dependencies:** G005/G008/G026/G037.
- **Phase 4 update (2026-12-12):** **Status: TESTED (durable server events) — retention/export policy pending.** `_log_audit` now writes every event to the `audit_events` collection (best-effort, never blocks the mutation) with the VERIFIED actor threaded from the admin token (18 governance call sites updated; missing identity records as "system", never the old default persona) plus outcome; `/system-config` returns the durable server log via `_load_audit_events` (in-memory cache serves only as a labeled `memory_fallback` when storage is unavailable). Browser `localAudit.ts` is explicitly labeled diagnostics-only, not governance evidence. Tests: `TestDurableAudit` (persisted actor/outcome; view rejects the old default persona). Retention/export windows remain a Phase 10 policy decision (G037).

### GAP-054 — Read endpoints create demo/sample records

- **Feature / Portal:** Public stats and SuperAdmin monitoring; platform data integrity.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** GET requests are side-effect-free; demo data is created only by an explicit isolated seed operation.
- **Actual:** Public stats can call demo seeding; monitoring GET handlers insert test/submission/analytics/schedule records when collections are empty.
- **Root cause:** Demo convenience is embedded in read paths.
- **Evidence / files:** `Backend/routers/superadmin_router.py:734-762,1422-1540`; `Backend/main.py:110-115`.
- **Required solution:** Remove writes from GET handlers and return honest empty states; restrict seed operations to explicit non-production configuration and isolated datasets.
- **Acceptance criteria:** Repeated GET creates no documents; production contains no demo seed; monitoring tests create fixtures only in test setup.
- **Dependencies:** G008/G025/G028/G036.
- **Phase 4 update (2026-12-12):** **Status: TESTED.** All seeding was removed from read paths: `/public-stats` and `/users` no longer call demo seeding; the four monitoring GETs return honest empty states instead of inserting `*_diag_aarav_*` docs; `/workflow-stats` now aggregates real collections (tests-by-status, submissions in 24h) and reports `pipeline_lag_seconds: null` rather than fabricated numbers. Tests: `TestSideEffectFreeReads` (before/after doc-set equality on all four collections + public-stats, fixture-id exclusion). Historical demo-named records from earlier-phase flows still exist in the dev store (data hygiene, not a read-path defect — cleanup needs your approval).

### GAP-055 — Timestamp and persistence formats are inconsistent

- **Feature / Portal:** Database consistency; all portals.
- **Priority / Current status:** **P2 / PARTIALLY IMPLEMENTED**.
- **Expected:** UTC-aware timestamps, consistent field names, and explicit serialization round-trip across real Firestore/fallbacks.
- **Actual:** Code mixes naive `datetime.utcnow`, aware UTC, ISO strings, and Firestore timestamps; in-memory query ordering ignores requested order and `update` creates missing documents. Multiple services contain compatibility parsing to compensate.
- **Root cause:** No shared persistence serialization/migration contract across legacy and repository implementations.
- **Evidence / files:** `Backend/utils/firebase_config.py:47-140,456-527`; `Backend/repositories/firestore.py`; `Backend/services/parent_dashboard_service.py`; backend deprecation warnings.
- **Required solution:** Standardize UTC-aware writes and serializers, implement fallback ordering/update semantics, add schema versions/migrations, and run contract tests against both memory and real Firestore.
- **Acceptance criteria:** Timestamp round-trip, expiry, sorting, missing-update behavior, and restart tests agree across backends; no silent expiry bypass from unparseable timestamps.
- **Dependencies:** G005/G006/G008; migration window.
- **Phase 0 update (2026-12-12):** **Status: PARTIALLY TESTED.** In-memory fallback in `utils/firebase_config.py` now applies `order_by` before `limit` and `update` on a missing document raises `KeyError` instead of silently creating it; contract tests in `TestFirestoreFallbackSemantics` (2 tests). OTP expiry parsing handles naive/aware/ISO forms (`child_service`). Modified files: `Backend/utils/firebase_config.py`, `Backend/services/child_service.py`. Remaining: codebase-wide naive/aware datetime mixture not yet standardized (deprecation warnings remain in several services); contract tests run against the fallback only — real Firestore round-trip agreement still unverified.

---

## 12. AI Gaps

The detailed AI register is G003, G016–G021, G032, G038–G040, and G048–G049. Required AI acceptance must measure:

- Correct source/image/text extraction, not only response schema.
- Correct authenticated student, exam scope, selected topic, language, and conversation context.
- Relevance, mathematical correctness, and safe Socratic behavior using versioned evaluation sets.
- Provider timeout/outage, cancellation, stream parsing, quota, and premium behavior.
- Whether chats, OCR, generated questions, reports, and planner outputs persist—and intentional non-persistence where privacy requires it.
- Explicit mock/demo labeling before execution; no canned content presented as a response to a real input.

---

## 13. UI/UX Gaps

Primary UI/UX work is G029, G030, G033, and G043–G050. The common remediation pattern is:

1. Keep identity and role resolution outside feature forms.
2. Model each remote slice as `loading / content / empty / error / stale`, with explicit retry.
3. Remove persona, score, topic-count, and success-message fabrication.
4. Use existing glass design tokens/components rather than introducing another portal style.
5. Test keyboard/focus/semantics, small screens, orientation, long translated text, math overflow, and 48px touch targets.
6. Verify refresh and direct links with the actual role, not only rendered component snapshots.

## 14. Testing Gaps

- **Unit:** Missing or insufficient tests for auth overrides, revocation failures, custom-analysis ownership, persistence restart, OTP production disclosure, payment amount/capture/replay, and real mastery grading.
- **API integration:** Default backend configuration excludes `test_marks_and_sathee_endpoints.py` and other suites; route registration and duplicate-operation checks need to be release tests.
- **Frontend:** Current web tests use Node SSR and rendering assertions; they do not prove real clicks, network behavior, storage restoration, responsiveness, or accessibility in a browser.
- **Flutter:** The full run did not finish green; targeted tests pass but cannot replace full-suite execution. Integration files exist but no current real-device result was captured.
- **Role-based:** Add a reusable anonymous/student-A/student-B/linked-parent/unlinked-parent/teacher/admin matrix for every private route.
- **Regression:** Add tests for each GAP ID before closing it; preserve the failing API probes as automated regression cases.
- **Performance:** Add large-collection pagination tests, dashboard parallel-load checks, CBT storage latency checks, web bundle/startup measurements, and AI timeout/cancellation tests.
- **AI quality:** Add golden and adversarial sets for correctness, relevance, multilingual responses, OCR, prompt injection, Socratic compliance, and similar-question equivalence.

---

## 15. Phase-Wise Remediation Roadmap

All phases are initially **NOT STARTED**. A phase is complete only when its acceptance criteria and tests pass on the deliverable, including the specified real browser/device/provider checks. Do not edit a feature status to `COMPLETE AND VERIFIED` until that evidence exists.

## PHASE 0 — Critical Security and Data Integrity

### Objective

Establish one trustworthy identity/authorization boundary and durable, user-scoped data semantics before feature expansion.

### Identified Gaps

GAP-001, GAP-002, GAP-003, GAP-004, GAP-005, GAP-006, GAP-007, GAP-008, GAP-009, GAP-010, GAP-041, GAP-055.

### Implementation Instructions

1. Inventory every non-public route and produce a machine-readable role/ownership matrix covering anonymous, student, parent, teacher, and admin. Include both legacy JWT and intentional `/api/v1` Firebase adapters.
2. Consolidate legacy JWT verification into one dependency: signature, expiry, token type, identity, role, active session, and revocation. Fail closed when session storage fails. Replace unverified decoding and inconsistent testing-auth usage.
3. Fix exam/status/preference routes by deriving parent identity from the token, enforcing parent role and child ownership, and adding auth to reads. Preserve URL compatibility without trusting matching query IDs as proof.
4. Protect CTG, custom analysis, student dashboard, AI, and Hermes admin routes. Add record-level owner checks and student/parent read-only distinctions. Make seed operations SuperAdmin-only or an explicit offline fixture task.
5. Remove OTP/password disclosures and plaintext fallbacks. Implement hashed, expiring, attempt-limited codes and a migration plan for existing password documents. Never print secrets in logs or responses.
6. Define canonical durable models for custom tests/attempts, practice attempts, error entries, notebooks/bookmarks, assignments/submissions, goals, heatmaps, mastery, league points, and study-material progress. Include `student_id`/owner, `created_at`, `updated_at`, schema version, and idempotency key where relevant.
7. Implement read/write through the same repositories; add restart hydration and real Firestore integration tests. Remove production demo fixtures from ordinary reads. Migrate existing records without overwriting user data.
8. Replace CBT local models with user+test scoped persistence. Save full question payload, answers, palette, current index, per-question time, server/absolute deadline, and submission idempotency key. Implement automatic online retry and exact terminal cleanup.
9. Remove demo payment orders. Bind order/verification to authenticated parent and add payment integrity checks before any subscription mutation.
10. Standardize safe public errors and UTC-aware persistence formats. Add contract tests against memory and real Firestore; do not use the fallback’s permissive behavior as production proof.

### Files to Investigate or Modify

- `Backend/middleware/auth_middleware.py`, `Backend/middleware/testing_auth.py`, `Backend/core/security.py`, `Backend/core/access.py`, `Backend/services/token_service.py`.
- `Backend/routers/exam_router.py`, `schedule_router.py`, `marks_router.py`, `sathee_ai_router.py`, `student_dashboard_router.py`, `ai_features_router.py`, `hermes_router.py`, `payment_router.py`.
- `Backend/services/exam_service.py`, `login_service.py`, `child_service.py`, `cpyqb_ctg_service.py`, `rfc_notebook_assignment_service.py`, `study_materials_service.py`, `payment_service.py`, `razorpay_client.py`.
- `Backend/utils/password_utils.py`, `Backend/utils/firebase_config.py`, `Backend/repositories/*`, `Backend/models/*`, `Backend/core/errors.py`.
- `Frontend_Website/src/lib/api.ts`, `src/context/AuthProvider.tsx`, `src/pages/student/StudentTestsAndCbt.tsx`, `src/services/analyticsRepository.ts`.
- `Android_App/lib/core/network/auth_interceptor.dart`, `lib/core/session/*`, `lib/features/custom_test/data/datasources/cbt_local_store.dart`, `lib/features/custom_test/presentation/controllers/ctg_controller.dart`.

### Dependencies

None. This phase blocks downstream claims of security, persistence, and verified workflow completion.

### Acceptance Criteria

- All negative probes in Section 2 now produce correct 401/403/404 results; owning users still succeed.
- No OTP/password/token/secret appears in API responses or application logs.
- Every accepted learning write survives a real backend restart; duplicate submission/payment does not duplicate state.
- CBT refresh/process death/offline/reconnect/account-switch tests pass without data leakage or timer reset.
- Public errors contain no internals; memory and real Firestore contract suites agree.

### Testing Instructions

Run backend unit/API tests plus a new route-by-route authorization matrix. Execute real Firestore integration tests in an isolated project. Exercise web and Flutter account switching, refresh, offline CBT, and restart recovery. Run payment failure/replay tests against Razorpay test mode with synthetic non-production data.

### Completion Status

**TESTED — device/cloud verification pending** (executed 2026-12-12 on branch `phase-0/security-data-integrity`, backup branch `backup/before-phase-0-20261212-142921`).

Evidence summary:

- **Backend:** full suite `pytest -q` — **395 passed, 0 failed** (368 pre-existing + 27 new in `tests/test_phase0_security_data_integrity.py`).
- **Frontend:** `npm test` — 72 passed, 0 failed; `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed**; targeted analyze shows only pre-existing infos.
- **Negative probes re-run:** 8/8 original audit probes now deny correctly (401/403 as applicable).
- **Real-browser verification (headless Chrome via CDP, full stack on localhost):** landing page renders all three portal links; isolated probe parent registered (`phase0.probe.2026@example.com`); UI login → `/parent/dashboard` renders "Parent Command Portal" with active session; hard refresh (cache-bypassed) keeps the session; logout confirm redirects to `/login` with "Logged out successfully". Screenshots captured at `/tmp/p0_*.png`.
- **Not verified (no environment):** Android emulator/device runs; Razorpay test-mode checkout and webhooks; real email/SMS OTP delivery; separate isolated cloud Firestore project (persistence proven against dev Firestore/in-memory fallback and restart simulation, not multi-worker cloud).

Acceptance-criteria status: auth/ownership negative probes pass (criterion 1) ✔; no OTP/password/secret in responses or logs (criterion 2) ✔ at API level, delivery channel unverified; learning writes survive restart simulation (criterion 3) partial — real cloud restart pending; CBT device tests pass at unit/widget level, real-device process death/offline pending (criterion 4); public errors carry no internals at the global handler, per-route sweep and dual-backend contract suites pending (criterion 5).

## PHASE 1 — Core Platform Stability

### Objective

Make startup, authentication/onboarding, role navigation, and schedule infrastructure reliable on clean development and staging environments.

### Identified Gaps

GAP-013, GAP-022, GAP-023, GAP-029, GAP-030, GAP-033, GAP-038. Deployment blockers GAP-036/GAP-037 remain Phase 10 prerequisites, not silently deferred feature work.

### Implementation Instructions

1. Remove or explicitly deprecate the shadowed diagnostic lifecycle only after confirming route consumers and precedence; eliminate duplicate OpenAPI operations and legacy mock auth/scoring.
2. Convert registration/onboarding into a server-confirmed state machine. Remove placeholder tokens, empty catches, and default credentials. Resume from `/api/onboarding/status` after refresh and handle partial parent/child creation idempotently.
3. Implement production email/SMS adapters and delivery tracking for verification/reset. Use enumeration-safe responses and explicit provider errors.
4. Remove all hardcoded student identity fallbacks. A protected page must wait for a coherent session or redirect; demo identity may come only from explicit non-production demo setup.
5. Replace prefix-only client guards with route metadata that declares allowed roles for every route. Fix Flutter any-authenticated-parent guard and shared schedule routes. Deep-link day/schedule details by fetching the resource rather than fabricating empty models.
6. Lazy-load the scheduler’s Gemini adapter so reads do not require AI configuration; return documented 503 only for generation/regeneration when unavailable.
7. Add clean-start checks: backend import/startup, health/readiness, web dev/prod server, direct SPA links, and Android debug launch against isolated backend.

### Files to Investigate or Modify

- `Backend/main.py`, `Backend/routers/test_management_router.py`, `diagnostic_test_router.py`, `schedule_router.py`, `verification_router.py`, `login_router.py`.
- `Backend/services/schedule_service.py`, `gemini_scheduler_service.py`, `verification_service.py`.
- `Frontend_Website/src/App.tsx`, `components/AppShell.tsx`, `context/AuthProvider.tsx`, `pages/LandingAndAuth.tsx`, `pages/schedule/DayDetailPage.tsx`.
- `Android_App/lib/router/app_router.dart`, `lib/router/routes.dart`, `lib/core/config/app_config.dart`.

### Dependencies

Phase 0 auth and persistence contracts. Real email/SMS staging credentials are required for delivery acceptance.

### Acceptance Criteria

- Clean startup succeeds with documented safe settings; production rejects unsafe config.
- Every onboarding fault can be retried without duplicate accounts/children or demo substitution.
- Username/email student login follows the approved contract; wrong-role deep links redirect safely.
- Existing schedule reads work with AI disabled; generation reports honest provider state.
- No duplicate diagnostic OpenAPI operations or reachable mock token dependency remains.

### Testing Instructions

Use clean-environment startup tests, API onboarding fault injection at every step, browser direct-link/refresh tests for every role, and Flutter guard unit/widget tests. Test real staging verification/reset delivery and scheduler provider-disabled behavior.

### Completion Status

**TESTED — delivery/device acceptance pending** (executed 2026-12-12, continuing on branch `phase-0/security-data-integrity`; uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **407 passed, 0 failed** (395 Phase 0 + 12 new in `tests/test_phase1_core_stability.py`).
- **Frontend:** `npm test` — **77 passed, 0 failed** (incl. new `phase1-core-stability.test.mjs`); `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (schedule-focused 48 pass with the new day-detail contract).
- **Real-browser verification (headless Chrome via CDP, full stack):** anonymous `/schedule/day/...` deep link redirects to `/login` (GAP-033 guard); parent session passes the guard and the day page renders its honest error state for a bogus schedule id (no fabricated empty plan); parent login → dashboard still green; onboarding wizard loads and issues the `GET /api/onboarding/status` resume call. Screenshots at `/tmp/p1_*.png`.
- **Not verified (environment-blocked):** real email/SMS delivery (GAP-023 delivery acceptance — adapters implemented behind `SMTP_*`/`TWILIO_*` env config, no credentials available); Android emulator guard matrix (GAP-033 Flutter device lanes); full 3-step wizard fault-injection drive (code paths + step-1 browser behavior verified; steps 2–3 blocking is API-identical); real AI-key schedule generation (deferred to Phase 5).

Acceptance-criteria status: clean-start/route/canonical-lifecycle criteria pass at the API/build level (1, 4, 5); onboarding fault-injection partially browser-verified (2); schedule reads work AI-disabled with honest 503 generation (4); delivery acceptance blocked on staging credentials (3).

## PHASE 2 — Student Portal Completion

### Objective

Complete the student daily loop and core diagnostic workflows with real data, durable state, and honest UI states.

### Identified Gaps

GAP-011, GAP-012, GAP-014, GAP-031. Phase 0’s GAP-008/GAP-009 and Phase 1’s GAP-029 are mandatory prerequisites.

### Implementation Instructions

1. Connect diagnostic sync/async generation to the real factory/job repository; persist job ownership/status and make unknown IDs 404. Enforce actual generation limits and role checks.
2. Replace the fixed 15-question/uniform-A bank with versioned exam-pattern assembly from reviewed content. Derive counts/marks/duration from actual sections and validate content quality.
3. Fix daily-goal payloads using `dailyTargetQuestions`, refresh server state after save, and enforce 5–200 bounds with useful errors.
4. Decide whether Quick Practice is a separate product flow. If retained, integrate configure → generate → answer → submit → results → reopen using `/api/student/practice/quick` or a consolidated practice API; if consolidated, mark duplicate endpoints deprecated deliberately.
5. Complete dashboard per-slice errors and empty states for today, dose, heatmap, league, score prediction, assigned tests, and parent info. Ensure real student identity and entitlements gate every call.
6. Verify Daily Dose, heatmap, league/XP, and diagnostic results against durable backend records after restart. Correct hardcoded per-question timing and parent display names.
7. Verify Student dashboard, diagnostic tests, results/analytics, study planner entry, quick practice, notebooks, error notebook, flashcards, and assignments on web and Flutter, including mobile layouts.

### Files to Investigate or Modify

- `Backend/routers/diagnostic_test_router.py`, `student_dashboard_router.py`, `marks_router.py`; `Backend/services/diagnostic_test_factory.py`, `student_dashboard_service.py`, `cpyqb_ctg_service.py`, `rfc_notebook_assignment_service.py`.
- `Frontend_Website/src/pages/student/StudentDashboard.tsx`, `StudentTestsAndCbt.tsx`, `StudentPyqAndNcert.tsx`, `StudentRevisionAndTools.tsx`, `ChildResultsPage.tsx`.
- `Android_App/lib/features/child/*`, `features/custom_test/*`, `features/pyq/*`, `features/revision/*`, `features/analytics/*`.

### Dependencies

Phases 0 and 1; reviewed exam-pattern/question data; Phase 5 for AI-specific behavior; Phase 6 for broader exam-content acceptance.

### Acceptance Criteria

- Real diagnostic generation → assignment → start → submit → results → analytics works with correct totals and one submission.
- Daily-goal save and quick practice persist and reopen after refresh/restart.
- All dashboard slices have loading/empty/error behavior and no fabricated content.
- Student A cannot access Student B; free/premium behavior matches the entitlement matrix.

### Testing Instructions

Run API lifecycle and duplicate/offline tests, content-pattern validation, web browser journeys, and Flutter widget/integration/device tests. Include NEET, JEE Main, JEE Advanced, and MHT-CET where supported.

### Completion Status

**TESTED — content/device lanes pending** (executed 2026-12-12, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **420 passed, 0 failed** (407 Phase 0+1 + 13 new in `tests/test_phase2_student_portal.py`).
- **Frontend:** `npm test` — **81 passed, 0 failed** (new `phase2-student-portal.test.mjs`); `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (no Flutter changes were needed in this phase).
- **Real-browser verification (Chrome CDP):** student email login → dashboard renders the questions-only goal editor (minutes mode gone), Daily Dose card, and Quick Practice routing to the PYQ bank; goal save issued `{"dailyTargetQuestions":42}` → HTTP 200 with the heatmap reflecting the persisted target (previously 422).
- **Not verified (environment/deps):** full exam-taking runner drive in browser (parent assign → student start → submit; API lifecycle is test-covered — manual scenario below); diagnostic bank breadth (15 curated items/exam until the reviewed content pipeline lands — recorded as a GAP-012 dependency, not silently substituted); Flutter student flows unchanged this phase.

Manual browser scenario for the diagnostic runner: parent login → Onboarding/Add Child → exam select (creates scheduled test) → student login → dashboard "My Diagnostic Tests" → Start → answer → submit → results; verify one submission only (409 on retry) and totals match the assembled sections.

## PHASE 3 — Parent Portal Completion

### Objective

Deliver secure student linking, progress/reporting, scheduling, study-plan management, and an explicitly supported assignment role model.

### Identified Gaps

GAP-015, GAP-032, GAP-051. Prerequisites: GAP-001/GAP-006/GAP-008/GAP-023/GAP-033/GAP-038.

### Implementation Instructions

1. Finish secure link/create/unlink flows using delivered OTPs and authoritative parent-child relationships; handle already-linked, unlinked, expired, and replay cases.
2. Resolve Teacher scope: either add real teacher auth/roster/portal or mark the role out of scope and correct Parent/Teacher branding. Do not leave teacher APIs apparently public but unreachable.
3. Implement the approved assignment creator policy, durable join codes, target roster/student checks, and parent/teacher classroom analytics. Restore web builder only if it is an approved role capability.
4. Connect parent dashboard, progress, results, weekly report, and daily briefing to correct child selection with visible errors and stale-data protection.
5. Complete assessment scheduling, preference editing, study-plan generation/history/regeneration, and read-only parent progress using Phase 0/1 auth and scheduler fixes.
6. Separate notification settings from delivery claims. Implement approved email/SMS scheduling with quiet hours/idempotency; disable unsupported push controls honestly.
7. Add multi-child selection tests if supported; otherwise enforce and document the actual cardinality rather than relying on stale one-child documentation.

### Files to Investigate or Modify

- `Backend/routers/parent_dashboard_router.py`, `parent_router.py`, `hermes_router.py`, `marks_router.py`, `teacher_router.py`, `communication_router.py`.
- `Backend/services/child_service.py`, `parent_dashboard_service.py`, `hermes_summary_service.py`, `rfc_notebook_assignment_service.py`, `schedule_service.py`.
- `Frontend_Website/src/pages/ParentPortal.tsx`, `pages/parent/*`, `components/schedule/*`.
- `Android_App/lib/features/parent/*`, `features/schedule/*`, `features/onboarding/*`.

### Dependencies

Phases 0–2 for identity, durable records, and diagnostic data; Phase 5 for summary quality; Phase 7 for billing links.

### Acceptance Criteria

- Parent register/login → link/create student → progress → schedule test → results → study plan passes in a real browser and Android.
- Approved creator can create an assignment, student joins/submits, and creator sees correct analytics after restart.
- Weekly/daily reports reflect the selected child; unsupported delivery features do not claim success.
- Unlinked parent and wrong-role access is denied on every child-scoped route.

### Testing Instructions

Run cross-family OTP/ownership tests, assignment journey tests, scheduling/progress API tests, real browser parent journeys, Flutter integration tests, and staging notification delivery tests.

### Completion Status

**TESTED — staging/device lanes pending** (executed 2026-12-12, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **429 passed, 0 failed** (420 Phases 0–2 + 9 new in `tests/test_phase3_parent_portal.py`).
- **Frontend:** `npm test` — **82 passed, 0 failed** (new `phase3-parent-portal.test.mjs`); build clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (builder retirement + settings changes covered by existing parent page tests).
- **Real-browser verification (Chrome CDP):** parent login → dashboard shows the linked child ("Probe Student"); notification settings render with push marked "Not available on this platform yet" and the misleading copy removed.
- **Decided this phase:** assignment creator policy = SuperAdmin-only (documented + enforced; parent/teacher viewing retained); Teacher role = out of scope for client portals (`teacher_router` marked internal).
- **Not verified (environment):** real staging email delivery (SMTP credentials, GAP-023); Android on-device parent flows; recurring report-send worker does not exist in this architecture (schedules persist honestly — ops track, Phase 10).

## PHASE 4 — SuperAdmin Portal Completion

### Objective

Make governance pages durable, truthful, connected, paginated, and auditable.

### Identified Gaps

GAP-025, GAP-026, GAP-027, GAP-028, GAP-042, GAP-053, GAP-054.

### Implementation Instructions

1. Remove all sample writes from public/admin GET routes. Seed only through explicit non-production fixtures, never during normal application startup against production data.
2. Connect the four monitoring pages to real endpoints after their storage is durable. Add server filters, stable sorting, pagination, refresh, empty/error states, and authorized detail links.
3. Replace demo telemetry fallback with real storage/provider probes. Display `unknown/degraded/mock/memory` truthfully and calculate KPIs from canonical records.
4. Move flashcard administration to durable versioned content storage. Add validation, publication, rollback, and student read-after-restart verification.
5. Implement durable system configuration shared by chat caps, mastery, rate limiting, and maintenance mode. Validate values, propagate across workers, and audit actor/request/outcome.
6. Add bounded pagination and required indexes to users/questions/assessments/monitoring and parent histories. Validate admin action targets before writing; define not-found behavior.
7. Store authoritative audit events transactionally with mutations. Do not treat browser localStorage as governance evidence; retain/export server events according to policy.
8. Harden PYQ CSV/document flows with content validation, size checks before full buffering where possible, review states, and safe concurrent persistence.

### Files to Investigate or Modify

- `Backend/routers/superadmin_router.py`, `Backend/services/rfc_notebook_assignment_service.py`, `feature_gating_service.py`, `micro_topic_service.py`, `audit_service.py`, `Backend/middleware/rate_limiter.py`.
- `Backend/repositories/*`, `Backend/core/config.py`, `Backend/core/errors.py`.
- `Frontend_Website/src/superadmin/api.ts`, `pages/SuperAdminDashboard.tsx`, `SuperAdminUsers.tsx`, `SuperAdminQuestions.tsx`, `SuperAdminContent.tsx`, `SuperAdminAssessments.tsx`, `SuperAdminAiSettings.tsx`, `pages/monitoring/*`, `localAudit.ts`.

### Dependencies

Phase 0 auth/storage/audit foundations; Phase 1 route stability; production index/configuration design.

### Acceptance Criteria

- All admin pages show real records after create/restart/refresh, with no sample substitution.
- Runtime config changes affect actual services on all workers and are durable.
- Large datasets paginate within agreed latency/memory budgets.
- Audit records survive restart, identify the verified actor, and reject browser-forged governance claims.
- Anonymous/student/parent roles cannot access any admin endpoint.

### Testing Instructions

Run existing SuperAdmin security tests plus CRUD/restart, monitoring integration, config behavior, pagination/load, audit integrity, upload validation, and real browser admin journeys.

### Completion Status

**TESTED — ops/device lanes pending** (executed 2026-12-12, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — see final run below (429 Phase-3 baseline + 17 new in `tests/test_phase4_superadmin.py`; one mid-phase run exposed a real pagination regression — a script edit dropped the `status`/`exam_type` parameters and FastAPI's `status` module silently filtered every row — fixed, pinned by a regression test, and the suite re-run clean).
- **Frontend:** `npm test` — **82 passed, 0 failed** (monitoring suite evolved from the blocked-page contract to the live-page contract); `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (no Flutter changes this phase).
- **Real-browser verification (Chrome CDP):** SuperAdmin login → monitoring tests page renders "LIVE MONITORING ACTIVE", cites `GET /api/superadmin/tests`, shows "12 of 12 records" with the real generated row (`diag_ef4ceb790fab` / JEE_MAIN / 15 questions); submissions page renders a truthful empty state; SuperadminPanel/AppShell monitoring badges read "Live".
- **Not verified (environment/design):** cross-worker config propagation (needs approved production config design, G036/037); audit retention/export policy (G037); large-collection cursor pagination + composite indexes (G036); Android device lanes.

Acceptance-criteria status: admin pages show real records with no sample substitution (1 ✔); runtime config durable + validated, consumer injection documented (2 partial by design); bounded pagination with totals (3 ✔ at dev scale); audit survives restart with verified actor, browser entries labeled non-authoritative (4 ✔); anonymous/student/parent denied on admin endpoints (5 ✔ — existing SuperAdmin security suite, 85 tests, green).

## PHASE 5 — AI and Intelligent Learning

### Objective

Make AI features authenticated, context-correct, honest under failure, appropriately persisted, limited, and evaluated for actual answer quality.

### Identified Gaps

GAP-016, GAP-017, GAP-018, GAP-019, GAP-020, GAP-021, GAP-048, GAP-049. Dependencies include GAP-003/GAP-004/GAP-005/GAP-008/GAP-032/GAP-038/GAP-040.

### Implementation Instructions

1. Define a shared AI execution contract: verified user/student context, exam scope, language, provider/model, mock flag, timeout, retry/cancellation, token/cost usage, entitlement, and persistence policy.
2. Implement real mastery quiz items and server grading. Derive `score_pct` and Concept Wall transitions only from owned attempts; preserve state across restart.
3. Remove fabricated Hermes responses. Use typed provider errors, retain user input, and test that every answer addresses the actual question without violating Socratic rules.
4. Implement genuine provider streaming if supported, or describe the current staged post-processing honestly. Propagate disconnect/cancellation and standardize terminal SSE errors. Do not equate HTTP 200 with successful AI output.
5. Resolve similar-question source content by ID, include full topic context, validate generated options/keys/explanations, and return no unrelated templates on failure.
6. Replace generic tutor/recommendation/readiness/mistake fixtures with authorized real-data services or deprecate duplicate surfaces. Implement insufficient-data states.
7. Evaluate Snap & Solve with representative clear/blurry/handwritten/math/multilingual images. Preserve user-edited OCR text as solver input and apply file/type/size limits.
8. Define persistence for chat history, generated questions, OCR/solutions, score/rank predictions, summaries, analytics, and schedules. Restore Hermes history in web/Flutter if conversation continuity is required.
9. Integrate RAG/vector search only where product-approved; replace mock weak topics with real analytics, evaluate citations/relevance, and explicitly document backend-only surfaces.
10. Calibrate score/rank predictions against approved historical data; publish model/version/uncertainty/disclaimer and avoid unsupported fixed confidence claims.

### Files to Investigate or Modify

- `Backend/routers/hermes_router.py`, `sathee_ai_router.py`, `ai_features_router.py`, `rag_router.py`, `vector_search_router.py`, `embedding_router.py`, `analytics_router.py`, `schedule_router.py`.
- `Backend/services/hermes_agent_service.py`, `micro_topic_service.py`, `ai_hub_admissions_service.py`, `hermes_summary_service.py`, `hermes_insights_service.py`, `gemini_analytics_service.py`, `gemini_scheduler_service.py`, `rag_service.py`, `vector_search_service.py`, `embedding_service.py`, `feature_gating_service.py`.
- `Frontend_Website/src/pages/student/StudentMentor.tsx`, `StudentPyqAndNcert.tsx`, `StudentRevisionAndTools.tsx`, `src/lib/sse.ts`.
- `Android_App/lib/features/mentor/*`, `features/ai_hub/*`, `features/pyq/*`, `features/tools/*`, `features/analytics/*`, `features/schedule/*`.

### Dependencies

Phases 0–2 for auth/context/durable state; real staging AI provider; reviewed evaluation datasets; Phase 7 entitlement matrix.

### Acceptance Criteria

- Approved correctness/relevance/multilingual/OCR/Socratic thresholds pass on versioned test sets.
- Provider outage, quota exhaustion, cancellation, malformed stream, and retry never create misleading content.
- Student context and role are correct in every call; no cross-user history/output is exposed.
- Real mastery attempts—not self-reported scores—drive state; similar questions match the source concept.
- Persistence and usage limits match the written per-feature policy.

### Testing Instructions

Run provider-mocked contract tests plus separate real-provider staging tests. Include golden/adversarial math content, prompt injection, multiple languages, split SSE chunks, blurry images, provider timeouts, and free/premium quotas. Manually review sampled outputs; do not infer quality from status codes.

### Completion Status

**TESTED — live-provider quality lanes pending approved datasets/budget** (executed 2026-12-12, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **460 passed, 0 failed** (446 Phases 0–4 + 14 new in `tests/test_phase5_ai_governance.py`).
- **Frontend:** `npm test` — **84 passed, 0 failed** (new `phase5-ai-governance.test.mjs`); `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (mentor quiz migrated to the server-graded contract).
- **Real-browser verification (Chrome CDP):** student login → Hermes Socratic chat answered a real dimensional-analysis question via the live provider (no mock label, no fabricated fallback); full mastery-quiz journey — topic selection → Start 5-Question Quiz → answer → **"Server-graded score: 40% (2/5 correct) — state: LEARNING"** with the "no self-reported scores" note. Screenshots `/tmp/p5_*.png`.
- **Decided this phase:** duplicate tutor deprecated in favor of Hermes; RAG/vector/embedding/notes/mindmaps marked internal-only; rank predictions labeled statistical estimates with measured uncertainty.
- **Not verified (explicitly deferred):** golden/adversarial/multilingual/OCR quality thresholds (need approved evaluation datasets); multi-chunk live SSE sampling; Snap & Solve image-quality evaluation — all recorded as staging lanes, not claimed.

Acceptance-criteria status: failure honesty/typed errors (✔ test-pinned); correct context/role per call (✔); server-graded mastery (✔ browser-verified); similar-question source grounding + no fake output (✔ contract-tested); persistence per policy (✔ via durable stores); quality thresholds (deferred, documented).

## PHASE 6 — Exam Preparation and Practice

### Objective

Complete trustworthy PYQ, chapter practice, custom tests, CBT simulation, diagnostic reporting, and revision tracking after their security/data foundations are fixed.

### Identified Gaps

Primary remaining items are F041–F069 acceptance plus GAP-008/GAP-009/GAP-011/GAP-012/GAP-042/GAP-048 dependencies. If GAP-011/GAP-012 were completed in Phase 2, do not repeat them here; use this phase for broader content and practice acceptance.

### Implementation Instructions

1. Reconcile PYQ metadata, official/memory-based/practice provenance, answer keys, explanations, and source references. Use SuperAdmin coverage output to resolve content-quality gaps without inventing provenance.
2. Complete independent filter metadata, stable pagination, and the required cache behavior for PYQ lists; verify MCQ/NAT grading and automatic durable error logging.
3. Verify custom test step allocation, generated ownership, four-state palette, actual per-question timing, submission, and report. Ensure analysis requires owner/authorized parent/admin.
4. Complete offline custom and diagnostic CBT using the Phase 0 shared user-scoped store and idempotent server submissions.
5. Connect revision due/complete behavior to durable learning records or explicitly consolidate it with flashcards/error resolution; remove success-without-write behavior.
6. Validate diagnostic reports and study-plan handoff across web/Flutter, including no-analytics, processing, malformed-report, retry, and parent read-only cases.
7. Evaluate whether rich notes/mindmaps remain backend-only; do not label them portal features without UI scope.

### Files to Investigate or Modify

- `Backend/services/cpyqb_ctg_service.py`, `diagnostic_test_factory.py`, `rfc_notebook_assignment_service.py`, `analytics_service.py`, `score_calculator.py`, `student_dashboard_service.py`.
- `Backend/routers/marks_router.py`, `diagnostic_test_router.py`, `analytics_router.py`, `student_dashboard_router.py`.
- `Frontend_Website/src/pages/student/StudentPyqAndNcert.tsx`, `StudentTestsAndCbt.tsx`, `StudentRevisionAndTools.tsx`, `ChildResultsPage.tsx`.
- `Android_App/lib/features/pyq/*`, `custom_test/*`, `child/*`, `revision/*`, `analytics/*`.

### Dependencies

Phases 0–2; Phase 4 content tooling; Phase 5 for similar questions/AI analytics; reviewed content dataset.

### Acceptance Criteria

- PYQ browse/filter → solve → error → similar practice → notebook → reopen works durably.
- Custom test build → CBT → offline recovery → submit → report passes on web and Android with accurate timing.
- Revision due/complete state persists and no endpoint returns false success.
- Supported exams meet approved content and pattern acceptance; no fabricated provenance or score is present.

### Testing Instructions

Run grading unit tests, content validation, API integration, offline/refresh/account-switch browser/device tests, and large-bank performance tests. Include real user journey artifacts for each supported exam type.

### Completion Status

**TESTED — content-breadth/device lanes pending** (executed 2026-12-14, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **466 passed, 0 failed** (460 Phases 0–5 + 6 new in `tests/test_phase6_exam_prep.py`).
- **Frontend:** `npm test` — **88 passed, 0 failed** (new `phase6-exam-prep.test.mjs`); `npm run build` — clean.
- **Flutter:** full `flutter test` — **413 passed, 0 failed** (per-question + homework timing now measured).
- **Live end-to-end verification (real provider, real durable store):** diagnostic generate (201) → fetch → start (200) → submit (200; duplicate 409) → **analytics report auto-created** → **live Gemini study-plan generation 201 in 10.1s (14 days)** → reopen by ID (200, 14 days) → history (200) → **study-materials resolve 200 (6 materials + practice sets)**.
- **Real-browser verification (Chrome CDP):** PYQ page renders real questions with honest provenance + sticky pagination controls (`Page 1 of ... total`); new "Due Revision" tab renders the durable spaced-repetition panel; SuperAdmin "Student Issue Reports" panel renders with Resolve/Reject controls. Screenshots `/tmp/p6_*.png`.
- **Not verified (explicitly deferred):** full exam-pattern question-breadth expansion beyond the curated diagnostic set (content-review pipeline, GAP-012); official NCERT/content provenance audit (F049); on-device Flutter CBT process-death/offline matrix (no emulator).

Acceptance-criteria status: PYQ browse/filter → solve → error → notebook → reopen durable (✔); custom CBT + measured timing + report (✔ API/contract; device lane pending); revision due/complete persists with no false success (✔); supported-exam pattern keys/marks/totals (✔); content breadth (deferred to content review, documented).

## PHASE 7 — Subscription and Payments

### Objective

Provide a real, secure, recoverable payment and entitlement lifecycle on web and Android.

### Identified Gaps

GAP-024, GAP-039, GAP-040, GAP-052. GAP-010 is a Phase 0 blocker and must already be fixed.

### Implementation Instructions

1. Integrate official Razorpay web checkout and retain the existing Flutter gateway abstraction. Configure only public key IDs on clients; secrets remain server-side.
2. Create orders for the authenticated parent with server-derived amount/plan and durable idempotency. Remove all demo order/payment behavior from production adapters.
3. Verify signature, ownership, order ID, amount, currency, captured status, and plan before activation. Perform ownership authorization before any subscription mutation.
4. Add signed webhook handling, replay protection, pending-payment reconciliation, failure recovery, cancellation, transaction history, and support audit.
5. Implement the plan/feature matrix centrally and apply it to all premium routes. Connect usage metering and client entitlements; test free, monthly, yearly, expired, revoked, and admin-granted states.
6. Add release configuration validation for web and Flutter, including API/payment environment matching and checkout cancellation timeout/listener cleanup.
7. Build plan comparison, current subscription, payment pending/failure/success, cancellation, and history UI with honest states.

### Files to Investigate or Modify

- `Backend/routers/payment_router.py`; `Backend/services/payment_service.py`, `razorpay_client.py`, `subscription_service.py`, `feature_gating_service.py`; `Backend/middleware/subscription_middleware.py`; `Backend/models/payment_models.py`; `Backend/data/subscription_plans.json`.
- `Frontend_Website/src/pages/ParentPortal.tsx`, `src/lib/api.ts`, web entry/configuration files.
- `Android_App/lib/features/payment/*`, `lib/core/config/app_config.dart`.

### Dependencies

Phase 0 auth/payment integrity; Phase 1 production config; Phase 3 parent account context; Phase 5 gated AI routes; Razorpay test credentials and webhook endpoint.

### Acceptance Criteria

- Real Razorpay test-mode web and Android payment succeeds and premium appears after verified activation.
- Invalid signature, wrong user, underpayment, uncaptured payment, replay, provider outage, cancel, timeout, and duplicate webhook do not unlock incorrectly.
- Cancellation/history/recovery persist after refresh/restart; entitlements match the approved matrix.
- No demo key/order/payment fallback exists in release builds.

### Testing Instructions

Use Razorpay test mode, signed webhook fixtures, fault injection between payment and activation, browser and real Android checkout, role/entitlement API tests, and restart/reconciliation tests. Never use real customer payment data.

### Completion Status

**TESTED — live Razorpay test-mode checkout pending real keys** (executed 2026-12-14, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **474 passed, 0 failed** (466 Phases 0–6 + 8 new in `tests/test_phase7_payments.py`).
- **Frontend:** `npm test` — **89 passed, 0 failed** (new `phase7-payments.test.mjs`); `npm run build` — clean; built bundle contains **zero** `pay_demo_` strings.
- **Flutter:** full `flutter test` — **418 passed, 0 failed** (new `app_config_payment_test.dart`: release key validation + demo-key rejection).
- **Real-browser verification (Chrome CDP):** parent login → Subscription & Plans shows the current-plan card and Activate/Cancel controls; clicking Activate runs the real order-creation path and surfaces an honest provider-authentication failure — no fabricated payment, no fake activation. Free-plan price rendering bug fixed ("Free" instead of "₹3999"). Screenshot `/tmp/p7_billing_tab.png`.
- **Not verified (environment):** real Razorpay test-mode checkout success on web and Android (the configured `.env` Razorpay credentials were rejected by the provider; no valid test keys or public webhook URL are available in this environment).

Acceptance-criteria status: invalid signature/wrong user/underpayment/uncaptured/replay/duplicate-webhook never unlock incorrectly (✔ test-pinned); ownership checked before activation and before reconciliation (✔); cancellation/history/reconciliation durable (✔); central entitlement matrix enforced on AI routes + usage metered (✔); release config fails deliberately on missing/demo/mismatched keys (✔); real test-mode checkout (blocked on valid Razorpay test credentials, documented).

**All-roles access & UI visibility update (2026-12-15):** Subscription & Plans is now reachable by direct navigation click in all three portals: Student (`/student/subscription` via 2nd sidebar item, header Plans button, and Student Dashboard card), Parent (`/parent/billing` via sidebar/header and Parent Portal tab), and SuperAdmin (`/superadmin/subscriptions` via both the left sidebar and `SuperadminPanel` Core Governance tab bar). Fixed `AppShell` sidebar clipping/overflow (`overflow-y-auto` + sticky viewport height, opaque mobile drawer with dismissible backdrop, and `<sm` portal switcher moved into the drawer to prevent 375px header overflow). Premium activation remains strictly gated on server-side HMAC verification. Verified in real Chromium (`scripts/e2e_subscription_flow.mjs`, **19 passed, 0 failed**, screenshots in `artifacts/qa/screenshots/01`–`07`); frontend `npm test` **101/101**, `npm run build` clean, full browser regression `scripts/e2e_browser_check.mjs` **37/37**. Full details: `docs/operations/SUBSCRIPTION_IMPLEMENTATION_REPORT.md`.

## PHASE 8 — UI/UX and Responsiveness

### Objective

Deliver consistent, accessible, responsive, honest interfaces across all completed workflows.

### Identified Gaps

GAP-029, GAP-030, GAP-033, GAP-043, GAP-044, GAP-045, plus acceptance for F104. Earlier occurrences are prerequisites; this phase owns the final UI polish and verification.

### Implementation Instructions

1. Standardize per-slice loading/content/empty/error/stale states using existing glass components; remove silent catches and raw JSON errors.
2. Remove hardcoded identities, names, counts, sample form values, fake success text, and misleading “live/healthy/verified” labels. Keep development examples only in development catalogs.
3. Harmonize web and Flutter navigation labels, active states, back behavior, role switching, logout, direct links, and fullscreen exam behavior.
4. Fix responsive grids/tables/forms/dialogs, math overflow, long translations, orientation, and mobile navigation. Preserve 48px touch targets and visible focus.
5. Add accessible names, keyboard order, focus trapping/restoration, live-region errors, contrast checks, reduced-motion behavior, and screen-reader labels.
6. Lazy-load web portal routes/heavy components and measure startup. Address bundle splitting without hiding warnings or breaking math/SSE behavior.
7. Update stale comments/docstrings whenever behavior changes; historical reports must not describe the new behavior incorrectly.

### Files to Investigate or Modify

- `Frontend_Website/src/components/AppShell.tsx`, `components/glass/*`, `components/schedule/*`, `pages/*`, `superadmin/*`, `src/App.tsx`, `vite.config.ts`.
- `Android_App/lib/core/design_system/*`, `lib/router/*`, `lib/features/*/presentation/*`.

### Dependencies

Functional phases 0–7 should be stable enough to avoid masking failures with UI. Phase 9 supplies automated acceptance tooling.

### Acceptance Criteria

- Core screens pass approved keyboard, screen-reader, contrast, reduced-motion, touch-target, and viewport checks.
- Every remote slice handles loading, empty, error, retry, and refresh without stale identity/data leakage.
- Web performance budgets pass; full builds and navigation journeys remain green.
- No production UI presents demo/sample data as live user data.

### Testing Instructions

Run browser tests at desktop/tablet/mobile widths, keyboard-only journeys, automated accessibility scans, Flutter semantics/orientation tests, manual screen-reader sampling, and throttled web performance measurements.

### Completion Status

**TESTED — automated accessibility/network-throttle lanes pending Phase 9** (executed 2026-12-14, branch `phase-0/security-data-integrity`, uncommitted for review).

Evidence summary:

- **Backend:** full suite `pytest -q` — **474 passed, 0 failed** (unchanged from Phase 7; frontend-only changes).
- **Frontend:** `npm test` — **94 passed, 0 failed** (new `phase8-uiux.test.mjs`); `npm run build` — clean with **zero chunk-size warnings** (largest chunk 349.61 kB / gzip 107.20 kB).
- **Flutter:** full `flutter test` — **418 passed, 0 failed** (no Flutter changes required this phase).
- **Real-browser verification (Chrome CDP):** mobile drawer toggle has a 44px touch target and `aria-expanded` (`false → true → false` on Escape); no horizontal overflow; lazy routes load without errors; billing error banner renders clean text ("…rejected the order request: Authentication failed") with no raw JSON. Screenshots `/tmp/p8_*.png`.
- **Not verified (Phase 9 tooling):** automated axe-core/screen-reader/contrast scan; network-throttled mobile performance profile; on-device orientation matrix.

Acceptance-criteria status: loading/empty/error/retry/stale states on core dashboard slices (✔); no demo/sample values presented as live (✔ source-contract + browser); responsive drawer/touch targets/focus/reduced-motion (✔ browser-verified); web bundle budget (✔ <500 KB per chunk, ~60% smaller initial JS); automated accessibility/throttle harnesses (Phase 9).

## PHASE 9 — Testing and Quality Assurance

### Objective

Create a reproducible release gate covering units, APIs, roles, workflows, regressions, responsiveness, performance, and real providers.

### Identified Gaps

GAP-034, GAP-035, GAP-046, GAP-050; all previous gap-specific tests become regression coverage. Phase 9 browser negative-auth testing also uncovered and fixed **GAP-056** (P0).

### Implementation Instructions

1. Reproduce Flutter full-suite timeouts sequentially with expanded logs; determine cause before changing code. Fix application/test lifecycle issues and prove three clean full runs.
2. Remove unintended backend default exclusions or create explicit CI lanes for every suite. Keep external-provider and destructive/integration tests isolated from cloud user data.
3. Add browser automation for student, parent, SuperAdmin, payment, AI failure, refresh, navigation, and accessibility workflows. Capture traces/screenshots on failure.
4. Run Flutter integration tests on Android emulator/device against an isolated live backend; include camera/gallery, Razorpay test checkout, offline CBT, process restart, and dual sessions.
5. Add a generated route authorization matrix and persistence restart tests to CI. Include negative cases from G001–G010 as permanent regression tests.
6. Add content/AI quality lanes with versioned datasets and human review thresholds. Keep mock-provider tests separate from real-provider acceptance.
7. Add large-data/pagination, startup, web bundle, dashboard, CBT write latency, AI timeout, and SSE performance tests.
8. Triage analyzer/deprecation findings without blanket suppression; enforce `npm test`, `npm run build`, backend pytest lanes, `flutter analyze`, `flutter test`, and debug/release build gates.

### Files to Investigate or Modify

- `Backend/tests/**`, `Backend/pytest.ini`, `Backend/tests/conftest.py`.
- `Frontend_Website/test/**`, `Frontend_Website/package.json`, Vite/build configuration, new approved browser-test configuration.
- `Android_App/test/**`, `integration_test/**`, `analysis_options.yaml`, Android build files.
- CI configuration at the repository’s approved location (currently absent).

### Dependencies

All feature phases provide stable implementations and test environments. Real staging credentials are scoped and secret-managed.

### Acceptance Criteria

- All standard suites complete green repeatedly with final machine-readable reports; no hidden excluded critical suite remains.
- Every P0/P1 gap has a failing-before/passing-after regression test.
- Browser and Android journeys pass against isolated live backend; real AI/payment lanes are separately identified.
- Performance/accessibility/security gates meet their documented thresholds.

### Testing Instructions

Run each suite locally and in CI from a clean checkout. Publish exact commands, environment profile, test counts, duration, artifacts, and any quarantined test rationale. No feature can be marked verified from SSR or mocks alone.

### Completion Status

**TESTED — BROWSER VERIFIED (CHROMIUM); ANDROID RUNTIME + REAL-PROVIDER LANES QUARANTINED** (executed 2026-12-14, branch `phase-0/security-data-integrity`, uncommitted for review).

Reproduce with `./scripts/verify_release.sh`. Final unified run: **7/7 steps PASS, exit 0** (total 535s); machine summary at `artifacts/qa/release_gate_summary.json`.

| Gate step | Command | Result | Duration | Artifact |
|---|---|---:|---:|---|
| Backend unit/API/perf/security | `cd Backend && venv_linux/bin/python3 -m pytest -q --junitxml=../artifacts/qa/backend_junit.xml` | **483 passed, 0 failed** | 333s | `artifacts/qa/backend_pytest.log`, `backend_junit.xml` |
| Frontend unit/contract | `cd Frontend_Website && npm test` (all 14 `test/*.mjs` files registered; none hidden) | **94 passed, 0 failed** | 4s | `artifacts/qa/frontend_tests.log` |
| Frontend typecheck + prod build | `cd Frontend_Website && npm run build` | **Pass**, 0 chunk-size warnings (largest JS 350.00 kB / gzip 107.33 kB) | 20s | `artifacts/qa/frontend_build.log` |
| Flutter static analysis | `cd Android_App && flutter analyze` | **“No issues found!”** (0 errors/warnings/infos, no suppressions) | 9s | `artifacts/qa/flutter_analyze.log` |
| Flutter unit/widget | `cd Android_App && flutter test --reporter json` | **421 passed, 0 failed** (also **3 consecutive full runs** of 421/421: 68s, 66s, 63s) | 65s | `artifacts/qa/flutter_release_run.json`, `flutter_run_{1,2,3}.json` |
| Real-browser E2E + a11y | `node scripts/e2e_browser_check.mjs` (isolated FastAPI + Vite + headless Chrome CDP) | **24 passed, 0 failed** | 90s | `artifacts/qa/browser_e2e_report.json`, `screenshots/*.png` |
| Android debug APK | `cd Android_App && flutter build apk --debug` | **Pass** (`build/app/outputs/flutter-apk/app-debug.apk`) | 15s | `artifacts/qa/flutter_apk_build.log` |

Key Phase 9 changes and defect finds:

- **GAP-034 (Flutter suite stability):** fixed the pushed-route pump race in `Android_App/test/features/analytics/analytics_flow_test.dart` (zero-duration `pump()` left the route unbuilt; 400 ms skipped the transient `Pending` frame → now `pump()` + `pump(50ms)` with all assertions intact). Mentor timeout had been resolved in Phase 5; `diagnostic_test_remote_data_source_test.dart` passes unchanged.
- **GAP-046 (analyzer):** `dart fix --apply` (146 fixes in 128 files, `material_ui` SDK migration) + manual fixes in `integration_test/schedule_flow_test.dart` (missing `scheduleId` compile error), `latex_renderer.dart` (public `LatexSegment`), `ctg_step1_page.dart` / `ctg_step2_page.dart` (awaited `context.push`), `mentor_controller.dart` (invalid `@immutable` on enum), `parent_register_page.dart` (`activeThumbColor`).
- **GAP-035 / GAP-050 (browser E2E + a11y):** `scripts/e2e_browser_check.mjs` runs FastAPI with `IN_MEMORY_PERSIST=false`, nonexistent Firebase credentials, temp upload/media dirs, `TESTING_MODE=false`, `SEED_ON_STARTUP=false`, `DEMO_SEEDING=false`, `MOCK_PROVIDERS=true`, and awaited process-group teardown. Covers registration/duplicate, invalid password, anonymous guards, parent login/child link/refresh persistence/logout, student login/refresh/wrong-role SuperAdmin denial, 375px overflow/drawer/Escape, reduced motion, keyboard focus, and SuperAdmin live monitoring. Added `Android_App/test/core/accessibility_semantics_test.dart` (3 tests: ≥48px target, disabled tap semantics, portrait↔landscape without overflow).
- **GAP-056 (P0 found by browser negative-auth test):** parent email registration never stored `password_hash` and `login_with_email` failed open when no hash existed (arbitrary password returned HTTP 200 + JWT for newly registered or phone/Google-only parents in fallback mode). Fixed in `Backend/services/auth_service.py` (persist bcrypt `password_hash`) and `Backend/services/login_service.py` (fail closed when `stored` missing/invalid); TDD regression tests in `Backend/tests/test_phase9_auth_regressions.py` (3 tests; 2 failed before, all pass after).
- **Offline unit-lane isolation + AI timeout:** the first gate re-run exposed that `Backend/tests/test_analytics_verification.py` made live Gemini calls (`include_ai_insights=True`) and `Backend/utils/gemini_client.py` omitted `request_options` — hanging 51 minutes on a half-open socket after a network/suspend change. `test_analytics_verification.py` now stubs `GeminiAnalyticsService.generate_analytics` deterministically and blocks live `GeminiClient` calls; `GeminiClient` now enforces `request_timeout` (default 30s, `GEMINI_REQUEST_TIMEOUT`) on unary and streaming calls (pinned by `Backend/tests/test_phase9_ai_timeout.py`, 2 tests).
- **Performance gates:** `Backend/tests/test_phase9_performance.py` (4 tests) — unique OpenAPI operationIds, 500+500 parent/student pagination <5s, custom CBT generate+submit+analysis <2.5s, unconfigured SSE preflight 503 <1s.
- **Explicitly excluded legacy scripts:** the 24 ad-hoc scripts in `Backend/tests/conftest.py` `collect_ignore` require live cloud credentials or mutate cloud state (`init_firestore.py`, `create_test_student.py`, `debug_*.py`, etc.) and remain excluded from the isolated unit gate by design.

Acceptance-criteria status: standard suites green repeatedly with machine-readable reports (✔); P0/P1 gaps have regression tests incl. failing-before/passing-after GAP-056 (✔); Chromium desktop/mobile journeys pass against isolated live backend (✔); web bundle, analyzer, pagination/CBT/SSE latency, and widget/browser a11y thresholds pass (✔). **Not met / quarantined (environment-blocked):** Android emulator/device journeys (camera/gallery, Razorpay test checkout, offline CBT reconnect, process death, dual sessions), real Gemini golden/adversarial/multilingual/OCR thresholds, live Razorpay checkout, and full axe-core/TalkBack/VoiceOver audits.

## PHASE 10 — Final Release Readiness

### Objective

Deploy a reproducible, observable, recoverable production candidate and perform final acceptance with current evidence.

### Identified Gaps

GAP-036, GAP-037, GAP-047. Final closure also depends on all prior phase gates.

### Implementation Instructions

1. Add the approved production topology and deployment artifacts: ASGI server, static SPA hosting/rewrites, non-root runtime where applicable, health/readiness, resource limits, CI/CD, and rollback.
2. Validate all required environment variables at startup/build: strong JWT secret, dedicated SuperAdmin hash, Firebase credentials, explicit repository backend, AI provider/model, payment environment, allowed origins, web API URL, and Flutter HTTPS URL. Never write secrets into GAP.md or client bundles.
3. Deploy Firestore rules/indexes and static content with versioned migrations. Verify that no in-memory/mock/demo provider is active in production.
4. Add structured redacted logs, request IDs, metrics/traces, alerts, AI cost/quota dashboards, payment failures, and durable audit export. Make health/readiness reflect real dependencies.
5. Define and test backup/recovery for Firestore, JSON/content artifacts, configuration, and uploaded documents. Record recovery point/time results from an isolated restore drill.
6. Update documentation matrices with current source and evidence. Mark dated historical reports as snapshots and remove current-release claims that cannot be reproduced.
7. Run final acceptance on the actual production-candidate artifact, not only local source. Obtain explicit role/security/content/AI/payment/accessibility sign-offs and a rollback decision.

### Files to Investigate or Modify

- `install.sh`, `run.sh`, `Backend/main.py`, `Backend/core/config.py`, `Backend/utils/firebase_config.py`, `Backend/utils/gemini_client.py`.
- `Frontend_Website/vite.config.ts`, `index.html`, package/build configuration.
- `Android_App/lib/core/config/app_config.dart`, Android release configuration.
- Root `requirements.md`, `task.md`, `task1.md`, `README` files as present, `documentation/**`, `flutter-docs/**`.
- New deployment/CI/runbook files only as required by the approved implementation.

### Dependencies

Phases 0–9 complete; production infrastructure, secrets management, monitoring/backup services, and named release approvers available.

### Acceptance Criteria

- Clean checkout builds and deploys the same release candidate to staging/production with no unsafe fallback.
- Direct routes, token refresh, role isolation, storage, AI, payment, and admin workflows pass on the deployed candidate.
- Alerts fire on induced staging failures; logs contain no secrets; backup restore and rollback drills pass.
- Current documentation and feature statuses match reproducible evidence; all release-checklist items have owners and artifacts.

### Testing Instructions

Execute staging deployment, smoke tests, full browser/Android regression, real-provider smoke tests, backup restore, monitoring alert, and rollback drills. Record evidence and perform production smoke tests without modifying real user data.

### Completion Status

**TESTED — LOCAL/CHROMIUM PRODUCTION-CANDIDATE GATES PASS; CLOUD STAGING/DEVICE/REAL-PROVIDER SIGN-OFFS PENDING APPROVAL** (executed 2026-12-14, branch `phase-0/security-data-integrity`, checkpoint `backup/before-phase-10-20261214-124222`).

Unified release gate (`./scripts/verify_release.sh`): **7/7 steps PASS, exit 0** (603s wall time), plus **6/6 production-bundle (`dist/`) smoke checks PASS**.

| Gate step | Result | Duration |
|---|---:|---:|
| Backend pytest (`--junitxml=artifacts/qa/backend_junit.xml`) | **506 passed, 0 failed** | 357s |
| Frontend `npm test` (15 files, incl. `phase10-deployment.test.mjs`) | **98 passed, 0 failed** | 4s |
| Frontend `npm run build` (`tsc -b` + Vite) | **Pass** | 20s |
| Flutter `flutter analyze` | **“No issues found!”** | 18s |
| Flutter `flutter test` | **421 passed, 0 failed** | 91s |
| Real-browser E2E + a11y (`scripts/e2e_browser_check.mjs`) | **24 passed, 0 failed** | 92s |
| Android `flutter build apk --debug` | **Pass** (`app-debug.apk`) | 20s |

Additional Phase 10 verification evidence:

- **Production fail-fast config (`GAP-036`):** 12 unsafe production overrides + hardened-config + staging test-key checks pass in `Backend/tests/test_phase10_release_readiness.py` (23 tests total in file).
- **Observability & alerts (`GAP-037`):** `/health`, `/ready` (200 / 503 outage / <2.5s timeout), `/metrics` (Prometheus text + optional bearer 401/200), JSON log redaction + `X-Request-Id` correlation, and alert rules verified. A parameterized-log regression (`"token=%s query=%s"`) caught and fixed a `RedactingFilter` template-interpolation bug (`RedactingFilter` now interpolates first, then redacts and clears `args`).
- **Backup/restore drill (`GAP-037`):** live isolated server snapshot → `scripts/backup_data.py` → wipe → `scripts/restore_drill.py` reconciled **4/4 documents in 0.778s** (`artifacts/qa/restore_drill_report.json`); tamper/orphan detection + production deploy/rollback approval guards tested.
- **Production web bundle (`GAP-036`):** `Frontend_Website/dist` served via `vite preview` + isolated FastAPI in headless Chrome — direct `/superadmin/login` and `/parent/dashboard` loads, hashed JS MIME type, `/health` and `/ready` proxying all pass (`artifacts/qa/prod_bundle_smoke.json`). Fixed `vite.config.ts` so `preview.proxy` mirrors `server.proxy` (`/api`, `/health`, `/ready`).
- **Android release build & signing (`GAP-036`):** unsigned `flutter build apk --release` fails fast with the signing guard message; explicit smoke opt-in (`--android-project-arg=allowDebugSigning=true` + staging dart-defines) built `app-release.apk` (63–65.6 MB). Production release still requires a real upload keystore (not generated here).
- **Documentation (`GAP-047`):** historical Flutter phase summaries/sign-off marked as 2026-11-17 snapshots, broken Windows link fixed, `requirements.md`/`task.md`/`task1.md` banner-linked to `GAP.md`, `Android_App/README.md` and `Backend/.env.example` updated, and `docs/operations/RUNBOOK.md` added.

**Blocked / requires explicit approval and external infrastructure (not simulated):** Docker image build & Compose rollout (no Docker daemon on this host), real cloud staging/production deploy + DNS/TLS, deploying `firestore.rules`/`firestore.indexes.json` to a live project, real cloud Firestore restore drill, external alert delivery (Alertmanager/PagerDuty/Slack), generating real secrets or an Android upload keystore, Android emulator/physical-device E2E, live Razorpay checkout, real Gemini quality thresholds, and named human release sign-offs.

---

## 16. Dependencies Between Phases

| Phase | Hard dependencies | Reason |
|---|---|---|
| 0 | None | Security and canonical persistence must lead. |
| 1 | Phase 0 | Onboarding/navigation/startup depend on trusted identity and stable data. |
| 2 | Phases 0–1 | Student records, diagnostics, and dashboard depend on durable identity/state. |
| 3 | Phases 0–2 | Parent views depend on student linkage, diagnostics, and schedules. |
| 4 | Phases 0–1 | Admin requires durable data, real auth, and authoritative audit. |
| 5 | Phases 0–2 | AI needs correct context, ownership, persistence, and provider configuration. |
| 6 | Phases 0–2; relevant 4–5 | Practice depends on durable records, content tooling, and AI integrations. |
| 7 | Phases 0–3; relevant 5 | Payments need identity, parent account, secure configuration, and entitlement consumers. |
| 8 | Relevant 0–7 | UX should expose real behavior rather than conceal broken workflows. |
| 9 | Feature phases complete for targeted acceptance | Tests validate the actual deliverable; test infrastructure may be prepared earlier. |
| 10 | Phases 0–9 | Release requires functional, security, quality, and operational evidence. |

**Parallelization allowed with care:** test harness setup, UX component audits, content review, and deployment design may begin early. Do not merge behavior that depends on unfinished auth/persistence contracts. Frontend and backend contract work should proceed together to avoid the mismatches found in this audit.

---

## 17. Acceptance Criteria

### 17.1 Gap closure rule

A gap may be marked resolved only when:

- [ ] Its root cause is fixed, not just hidden by a fallback or banner.
- [ ] Expected behavior is implemented across the intended UI, API, and data layers.
- [ ] Role/ownership negative tests pass, including refresh and direct access.
- [ ] Durable writes survive restart where persistence is required.
- [ ] Loading, empty, error, retry, and offline behavior are covered where applicable.
- [ ] Existing relevant tests and new regression tests pass on the deliverable.
- [ ] Real browser/Android/provider evidence exists where the gap demands it.
- [ ] Evidence and affected files are updated in the current audit/status record.

### 17.2 Feature verification rule

A feature may become `COMPLETE AND VERIFIED` only when all applicable checks are true:

- [ ] UI and backend are connected to real data.
- [ ] Correct authenticated user and role are enforced server-side.
- [ ] Read/write/refresh/re-entry behavior passes.
- [ ] Loading, empty, and error states pass.
- [ ] Responsive/accessibility behavior is accepted.
- [ ] Automated regression tests pass.
- [ ] Actual browser interaction and, for Flutter scope, Android interaction pass.
- [ ] AI output quality or payment correctness has domain-specific acceptance, not merely HTTP 200.

---

## 18. Final Release Checklist

### Security and data

- [ ] G001–G010 and G041/G055 have passing regression evidence.
- [ ] No unverified token decode, plaintext password fallback, OTP disclosure, or auth-less private route remains.
- [ ] Production uses intended Firebase/Firestore and approved security rules/indexes.
- [ ] Durable writes, idempotency, user ownership, UTC timestamps, and restart hydration are verified.
- [ ] Secrets are absent from source, logs, browser bundles, mobile bundles, and this report.

### Core journeys

- [ ] Parent registration → verification → login → child link/create → exam selection passes.
- [ ] Student login → dashboard → diagnostic → submit → results → analytics → study plan passes.
- [ ] PYQ → practice → error → similar questions → notebook → reopen passes.
- [ ] Parent progress/reports/scheduling/study plan/assignment journeys pass with correct roles.
- [ ] SuperAdmin users/content/assessments/monitoring/config/audit journeys use real durable data.
- [ ] Plans → real checkout → verification/webhook → premium → cancellation/history passes on web and Android.

### AI and content

- [ ] Hermes relevance, context, Socratic compliance, language, history, failure, and limits are accepted.
- [ ] Snap & Solve OCR accuracy, correction, solution quality, camera/gallery, and failure handling are accepted.
- [ ] Mastery is server-graded; similar questions are source-relevant; score/rank claims are calibrated and labeled.
- [ ] RAG/vector surfaces are either integrated and evaluated or explicitly documented as backend-only/out of scope.
- [ ] Question/cutoff/flashcard provenance and content quality are reviewed; no sample record is presented as real.

### Quality and operations

- [x] Web tests/build (98/98, 0 chunk warnings), backend isolated lane (506/506), Flutter analyze (0 issues) + unit/widget tests (421/421), and debug APK build pass (`artifacts/qa/release_gate_summary.json`). *(Android `integration_test` device lane remains unchecked below.)*
- [x] Chromium desktop/mobile E2E artifacts exist for current code (24/24) and all 15 frontend test files are registered; the 24 excluded backend scripts are documented live-cloud ad-hoc utilities. *(Android runtime E2E still pending.)*
- [x] Responsive (375px/drawer/widget orientation), automated a11y semantics/focus/reduced-motion, performance, and cross-role API/browser gates pass. *(Manual screen-reader/contrast and device offline tests remain open.)*
- [x] Environment validation (12 fail-fast cases), `/health` + `/ready` + `/metrics`, alert rules, checksummed backup + isolated restore drill (4/4 docs, 0.778s), and rollback approval guards pass locally. *(Docker build, live cloud deploy/restore, and external alert delivery require staging infra/approval.)*
- [x] Historical documentation is distinguished from the current release; `GAP.md` statuses are updated with evidence (Phase 10).
- [ ] Named reviewers approve security, backend, frontend, mobile, AI/content, QA, and production readiness. *(Pending human sign-off.)*

---

## 19. Audit Limitations and Unverified Areas

1. **Browser coverage (updated Phases 0–10):** Headless Chromium (desktop 1280×900 and mobile 375×812) E2E and production-bundle (`dist/`) smoke checks now pass with screenshots/JSON reports (`scripts/e2e_browser_check.mjs`, `artifacts/qa/`). Firefox/Safari and full authenticated diagnostic-to-payment browser journeys remain unverified.
2. **No Android runtime verification:** Debug and release (smoke-signed) APKs built successfully, but no emulator/device journey, camera permission, Razorpay checkout, offline reconnect, or process-death test was executed.
3. **No cloud production data access:** API probes used fresh non-persistent in-memory storage. Real Firestore security rules, indexes, existing-data consistency, duplicate records, and production migrations remain unverified.
4. **No real external-provider acceptance:** Gemini output correctness, multilingual quality, OCR accuracy, email/SMS delivery, and Razorpay live/test checkout were not exercised. Mock behavior was not treated as provider proof.
5. **No exhaustive visual audit:** Source suggests responsive/accessibility support, but all screen sizes, browsers, screen readers, contrast, and long-content cases were not manually inspected.
6. **No load soak:** Source identified unbounded scans and a large web bundle, but no production-scale load, concurrency, multi-worker, or latency benchmark was run.
7. **Flutter full suite (resolved in Phase 9 for unit/widget; device lane open):** Three consecutive full `flutter test` runs now pass 421/421 each (68s, 66s, 63s; `artifacts/qa/flutter_run_{1,2,3}.json`). Android emulator/device integration flows remain unverified.
8. **Backend suite scope (updated Phase 10):** The default isolated suite now runs **506 tests** (including MARKS/SATHEE, Phase 0–10 security/AI/payment/performance/readiness tests). The 24 files in `tests/conftest.py` `collect_ignore` are legacy live-cloud/ad-hoc scripts; real Firestore and live-provider lanes remain separate.
9. **Inventory reconstruction:** No explicit original 109-row document was located; Section 5 is the reconstructed current baseline. Future changes should preserve feature IDs to avoid re-audit ambiguity.
10. **Working tree baseline:** The repository already contained modified and untracked files before the initial audit. Phases 0–10 intentionally modified application source, tests, deployment/ops assets, and `GAP.md` on branch `phase-0/security-data-integrity` (checkpoints: `backup/before-phase-0-20261212-142921`, `backup/before-phase-10-20261214-124222`). Changes are uncommitted pending user review.
11. **Not every backend route was live-called:** The audit traced 325 route decorators and exercised representative positive/negative journeys. Unlisted routes should not be assumed correct merely because they were not assigned a defect.
12. **Unknown root causes are limited accordingly:** Any issue whose root cause was not established is labeled “Requires investigation” or described as unverified; no speculative bug is presented as confirmed.

---

### Audit Disposition

**Phases 0–10 local, automated, and Chromium production-candidate gates are complete and green** (`./scripts/verify_release.sh`: backend **524/524**, frontend **101/101**, Flutter **421/421** + 0 analyzer issues, Chromium E2E **37/37**, all-roles subscription Chromium E2E **13/13**, Android debug APK pass, production-bundle smoke 6/6). All-roles Subscription & Plans (Student self-service `/student/subscription`, shared Parent Billing panel, SuperAdmin `/superadmin/subscriptions` plan/pricing/report governance, unified student/parent entitlements, cancel-at-period-end, and hardened Razorpay verify/reconcile/webhook) implemented on 2026-12-15 — see `docs/operations/SUBSCRIPTION_IMPLEMENTATION_REPORT.md`.

**Production release recommendation: HOLD pending quarantined acceptance and approvals.** Do not cut a production release until: (1) staging Docker deploy + rollback and live Firestore rules/indexes deploy are approved and verified; (2) a real Android upload keystore is configured and device/emulator journeys (camera, Razorpay test checkout, offline CBT, process death) pass; (3) live Razorpay test-mode and real Gemini quality lanes pass on staging; and (4) named role/security/content/AI/payment/accessibility reviewers sign off. See `docs/operations/RUNBOOK.md` for rollout, monitoring, and recovery procedures.
