# Student Module — Implementation Plan (Dependency-Ordered Remediation & Build Roadmap)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Portal Implementation Plan (Wave-by-Wave Backend Hardening + Flutter Completion + Verification) |
| **Persona** | Student (with shared backend/parent touchpoints explicitly bounded) |
| **Module ID** | `STU-23` |
| **Priority** | **P0** (master execution sequence for all Student modules `STU-00`…`STU-24`) |
| **Dependencies** | Approved `00_STUDENT_OVERVIEW.md` through `22_STUDENT_API_MAPPING.md`; Phase 1 `GAP_ANALYSIS.md`, `MODULE_ROADMAP.md` (§G); existing `Android_App/` codebase (`REC-01`) |
| **Current implementation status** | **Plan ready for review.** Existing Flutter app has ~47 pages, 19 remote data sources, and 71 test files (`REC-01`), with **4 P0 backend security/data-integrity bugs**, **multiple P1 contract/crash bugs**, **missing Student routes** (`/child/subscription`, profile, settings, help, notifications), and a **dark theme** still in place |
| **Source files analysed** | Synthesizes verified findings from `STU-00`–`STU-22`, `00_MASTER_DOCUMENTATION/{GAP_ANALYSIS,MODULE_ROADMAP,AUTHENTICATION_AND_AUTHORIZATION,DATABASE_OVERVIEW}.md`, `Backend/routers/`, `Backend/services/`, `Android_App/lib/`, `Android_App/pubspec.yaml`, `Android_App/ios/Runner/Info.plist`, `firestore.rules`, `firestore.indexes.json` |

---

## B. Module Purpose & Execution Principles

- **Why this plan exists:** So another developer or AI coding agent can pick up **Wave 0, Step 1** and implement the entire Student portal in small, reviewable, verifiable increments **without repeating the audit**.
- **Non-negotiable rules (from project instructions):**
  1. **Fix backend security/data-integrity blockers before building UI on top of them.** Never patch around a backend leak or crash in Flutter.
  2. **Preserve working functionality.** Reuse `Android_App/` (`REC-01`), existing repositories, `GlassCard`/`GlassButton`/`LatexRenderer`, and canonical `/api/*` routes.
  3. **No dummy data, no hardcoded stats, no weakened auth/RBAC, no bypassed payment verification, no fake test results.**
  4. **No destructive Firestore migrations, credential changes, pushes, or deployments without explicit owner approval.**
  5. **Isolated test environment only:** dedicated test Firebase project + Razorpay **test** keys + isolated test Student/Parent accounts.
  6. **Keep `22_STUDENT_API_MAPPING.md` updated in the same PR** whenever any endpoint, DTO, or provider changes.
  7. **Scope boundary:** `/api/v1/*` modules (Notes, Mindmaps, Planner, Scans, Calls) stay **out of the initial Student release** until dual-auth (`GAP-01`) is resolved (`REC-02`).

---

## C. Pre-Implementation Setup (Do Before Wave 0 Code Changes)

| Step | Action | Expected output |
|---|---|---|
| C.1 | Create a backup branch (e.g., `backup/pre-student-hardening`) and a working branch (e.g., `feat/student-portal-completion`) from the current approved baseline | Reversible local checkpoint; no force-push |
| C.2 | Provision an **isolated test Firebase project** (`GOOGLE_APPLICATION_CREDENTIALS` pointing to test service account) with `firestore.rules` (`allow read, write: if false`) deployed | Zero risk to real user data |
| C.3 | Configure backend `.env` for staging: `HERMES_MOCK=false` (for live Gemini tests; also test `true` separately for honest mock behavior), valid `GOOGLE_API_KEY`, Razorpay **`rzp_test_*`** `RAZORPAY_KEY_ID`/`RAZORPAY_KEY_SECRET`/`RAZORPAY_WEBHOOK_SECRET`, strong `JWT_SECRET`, `TESTING_MODE=false` | Production-like auth & provider verification |
| C.4 | Create isolated fixtures: Parent P1 + Student S1 (Free, JEE Main), Student S2 (Premium Monthly), Parent P2 + Student S3 (NEET, Premium inherited from P2), Parent P3 (multi-child: Free child + Premium child) | Covers Free, Premium (own & inherited), NEET, and multi-child RBAC scenarios |
| C.5 | Run baseline suites to record pre-existing pass/fail counts: `cd Backend && pytest`, `cd Android_App && flutter test`, `flutter analyze` | Baseline report — never claim pre-existing failures as new regressions |

---

## D. Ordered Implementation Waves

```mermaid
flowchart LR
    W0["Wave 0<br/>Backend P0/P1<br/>Contract Blockers"] --> W1["Wave 1<br/>Flutter Routes,<br/>Shell, Deps & DTOs"]
    W1 --> W2["Wave 2<br/>Dashboard, Tests,<br/>CBT & Results"]
    W1 --> W3["Wave 3<br/>PYQ, Practice,<br/>Materials & CTG"]
    W1 --> W4["Wave 4<br/>Hermes, Snap & Solve,<br/>Notebooks & Schedule"]
    W2 --> W5["Wave 5<br/>Billing, Profile,<br/>Help & Light Lavender UI"]
    W3 --> W5
    W4 --> W5
    W5 --> W6["Wave 6<br/>Full RBAC/E2E QA<br/>& Release Gate (STU-24)"]
```

---

### WAVE 0 — Backend P0/P1 Security & Contract Blockers

- **Objective:** Eliminate cross-student data exposure, answer-key leakage, fabricated seed data, and `500` crashes in core Student endpoints before Flutter relies on them.
- **Gap IDs addressed:** `STU09` P0 (`correct_answer` leak), `STU14-GAP-01`–`04`, `STU15-GAP-01`–`06`, `STU16-GAP-03`, `STU18-GAP-04`/`05`/`07`, `STU19-GAP-01` (decision), `STU20-GAP-01`–`03`, `STU-03` (`PUT`/`DELETE` child `500`), `STU-10` 24h-lock, `STU-11` fresh-device completed status, `STU12-GAP-01` (backend already sends `error`; verified in Wave 4 client).
- **Required APIs (contract-preserving fixes):** `/api/diagnostic-test/{id}`, `/api/notebook*`, `/api/rfc/mastery`, `/api/schedule/*`, `/api/hermes/quiz/*`, `/api/hermes/sessions/{id}/end`, `/api/payment/verify`, `/api/payment/webhook`, `/api/onboarding/child/{id}`, `/api/cpyqb/questions/{id}/report`, `/api/superadmin/pyq-reports*`.
- **Files to modify:**
  - `Backend/routers/diagnostic_test_router.py`, `Backend/models/diagnostic_test_models.py`
  - `Backend/services/rfc_notebook_assignment_service.py`, `Backend/models/marks_sathee_models.py`, `Backend/routers/marks_router.py`
  - `Backend/services/{schedule_service,progress_tracker,adaptive_scheduler,gemini_scheduler_service}.py`, `Backend/models/schedule_models.py`, `Backend/routers/schedule_router.py`
  - `Backend/services/mastery_quiz_service.py`, `Backend/routers/hermes_router.py`, `Backend/models/hermes_models.py`, `Backend/services/micro_topic_service.py`
  - `Backend/services/{payment_service,subscription_service}.py`, `Backend/routers/payment_router.py`, `Backend/models/payment_models.py`, `Backend/data/subscription_plans.json`
  - `Backend/routers/child_router.py`, `Backend/services/child_service.py`
  - `Backend/services/cpyqb_ctg_service.py`, `Backend/routers/superadmin_router.py`
- **Dependencies:** Setup C.1–C.5; owner approval before any existing-data deduplication.

| Step | Implementation task | Expected output |
|---|---|---|
| 0.1 | **Strip answer keys from test delivery:** In `GET /api/diagnostic-test/{test_id}`, serialize a student-safe question schema that **omits `correct_answer` / `correctOption` / `numericalAnswer` / `solutionHtml`** until after submission/grading | Students can never read answer keys from network payloads or logs |
| 0.2 | **Fix P0 notebook cross-student cache (`STU14-GAP-01`):** Key `_ECOSYSTEM_STATE["notebook_questions"]` by `f"{student_id}:{notebook_id}"` (or eliminate the global bucket); reject unknown `notebookIds` with `404`; remove `"nb_rotational_traps"` default in `BookmarkToNotebookRequest.normalize_fields` | Zero cross-student bookmark/note leakage |
| 0.3 | **Stop fabricated seed data (`STU14-GAP-02`) & fix error keying/idempotency (`STU14-GAP-03/04`):** Gate demo notebooks/errors/`daily_solved`/`weekly_points=640` behind `SEED_DEMO_DATA=true` (default `false`); hydrate `error_notebook` keyed by `questionId`; make `resolve_error` and `update_card_mastery` point awards idempotent (transactional) | Real new accounts start at 0; no duplicate errors after restart; no point farming |
| 0.4 | **Add notebook management endpoints (`STU14-GAP-05/08`):** `PATCH /api/notebook/question` (edit note, `max_length=1000`), `DELETE /api/notebook/question`, `DELETE /api/notebook/{id}`; plan subcollection migration `smart_notebooks/{id}/questions/{qid}` to avoid 1 MiB doc cap | Full notebook CRUD with bounded document sizes |
| 0.5 | **Fix schedule crashes & security (`STU15-GAP-01`–`04`):** Replace `DayStatus.IN_PROGRESS` with `DayStatus.PARTIAL`; verify `analytics_data["student_id"] == request.student_id`; allowlist `PUT` fields (`status`, `notes`, `daily_study_hours`); add `PAUSED` to `ScheduleStatus`; move `exam_date > today` check from `Schedule` to `ScheduleRequest` only | Partial progress saves `200`; cross-student analytics blocked; `paused` works; past schedules readable |
| 0.6 | **Fix schedule AI honesty & event loop (`STU15-GAP-05/06/07/08`):** Return `503`/`502` on Gemini auth/quota/parse failure (remove silent `_build_deterministic_schedule` or gate behind explicit owner opt-in); wrap blocking calls in `run_in_threadpool`; cap regeneration at `PLAN_WINDOW_DAYS`; key completion by `(day, topic)`; fix morning streak; pass real trigger inputs & return `reschedule_suggestion`; set `update_date` server-side | Honest AI errors, responsive server, accurate progress & working adaptive triggers |
| 0.7 | **Fix Hermes mastery quizzes & RBAC (`STU16-GAP-03/04/07`):** Resolve `micro_topic_id` → `(subject, chapter, topic, name)` in `_sample_questions` (never global cross-subject pool); pre-check Concept Wall in `issue_quiz` (`409` + locked topic id); restrict `quiz/issue`, `quiz/submit`, `sessions/{id}/end` to `role == "student"`; expose `consecutive_passes/failures`, `wall_locked`, `events` in submit response; make submit idempotency transactional; inject selected micro-topic into chat prompt; make daily cap atomic with dynamic `cap` message | Quizzes test the actual topic; 2-pass mastery & Concept Wall work fairly; no cap bypass |
| 0.8 | **Harden payments (`STU18-GAP-04/05/06/07/09`):** Check order ownership before `handle_payment_failure`; align `cancel_subscription` docs & update `history` subcollection; stack same-plan renewal days transactionally; handle `payment.failed` webhook; claim `webhook_events` atomically; replace hardcoded plan-ID list with active catalog lookup; fix `"Save ₹2,889"` → `"Save ₹1,989"` | Secure, idempotent billing lifecycle matching docs |
| 0.9 | **Fix child update/delete `500` (`STU-03`), CBT lock & results lookup (`STU-10`, `STU-11`):** Add `Depends(get_current_user)` + parent ownership to `PUT`/`DELETE /api/onboarding/child/{id}` and honor editable fields; anchor CBT availability to `scheduledDate` (not `generationDate + 1d`); make `GET /{test_id}/status` and `/results` resolve completed attempts on fresh devices; make `/api/analytics/generate` honest about sync vs async; validate `examId` in Daily Dose & real marks | Core test → submit → results loop works on any device |
| 0.10 | **Validate & paginate PYQ reports (`STU20-GAP-01`–`03`):** Enforce `reason` Literal + `note` `max_length=1000`; dedupe open `(student_id, question_id)`; add `GET /api/cpyqb/reports/mine`; sort/paginate `/api/superadmin/pyq-reports` newest-first | Clean, trackable content-moderation loop |

- **Wave 0 testing requirements:** `pytest Backend/tests/` (existing + new security/persistence tests: two-student notebook isolation, backend restart error dedupe, resolve replay, partial schedule progress, past-exam schedule read, cross-student `analytics_id`, quiz topic match, invalid-signature ownership).
- **Wave 0 acceptance criteria:** All P0/P1 backend tests green; zero answer-key fields in `GET /api/diagnostic-test/{id}` response; OpenAPI diff reviewed and backward-compatible (only additive fields / bug fixes).
- **Potential risks:** Removing demo seeds changes local dev fixtures (mitigate with `SEED_DEMO_DATA=true` in dev `.env`); `run_in_threadpool` increases thread usage under load (cap retry budget).

---

### WAVE 1 — Flutter Navigation, Shell, Dependencies & DTO Foundation

- **Objective:** Establish a stable, refresh-safe navigation shell, add missing routes, fix lossy DTOs, and remove dead endpoint calls.
- **Gap IDs addressed:** `STU21-GAP-01`–`06`, `GAP-05`, `GAP-17`, `STU22-GAP-01`–`03`, `STU18-GAP-01`/`02`, `STU15-GAP-10`/`11`, `STU17-GAP-01`/`02`.
- **Files to modify:**
  - `Android_App/pubspec.yaml` (pin `material_ui`, verify any new plugin before adding)
  - `Android_App/ios/Runner/Info.plist` (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`)
  - `Android_App/lib/router/{routes,app_router}.dart`
  - `Android_App/lib/features/child/presentation/pages/{child_shell_page,child_dashboard_page}.dart`
  - `Android_App/lib/core/network/{sse_client,api_error_mapper}.dart`
  - DTOs in `features/{payment,tools,mentor,schedule,revision,ai_hub}/data/...`
- **Dependencies:** Wave 0 contract shapes confirmed.

| Step | Implementation task | Expected output |
|---|---|---|
| 1.1 | Pin `material_ui` in `pubspec.yaml` (`GAP-17`); add iOS camera/photo usage keys (`GAP-05`) | Deterministic builds; iOS camera/gallery no longer crash |
| 1.2 | Migrate `ShellRoute` → `StatefulShellRoute.indexedStack` with 5 branches (`Dashboard`, `Mentor`, `PYQ`, `Tests`, `More`); use `shell.goBranch(index)` in `ChildShellPage`; keep fullscreen runners outside | Tab scroll & sub-tab state survive bottom-nav switches (`STU21-GAP-04`) |
| 1.3 | Register `/child/subscription` (mount existing `SubscriptionPage`), `/child` redirect, and `GoRouter.errorBuilder` (`AppNotFoundPage`); add `Subscription & Plans` to `kChildMoreDestinations`; fix Student logout → `/auth/login-child` and `/schedule/*` unauth redirect | All paywalls resolve; branded 404; role-correct auth exits (`STU21-GAP-01/05/06`) |
| 1.4 | Add `?tab=` query-param support (`ai-hub`, `revision`, `mentor`, `tools`), honor `ChildSchedulePage.scheduleId`, derive `DayDetailPage.isParent` from session role + back fallback, add `?code=` to `HomeworkJoinPage` | Refresh & deep links restore exact view and role (`STU21-GAP-03`) |
| 1.5 | Fix lossy DTOs & regenerate `.g.dart`: `PaymentOrderDto.keyId` (+ pass to `RazorpayGateway`), nullable `BranchCutoffDto.isEligible`/`cutoffForCategory`, `RankPredictionDto.disclaimer`/`rankMetric`/`referenceInstitutes`, `MentorChatResponseDto.mock`, `MasteryQuizSubmitResponseDto.details`/transitions, schedule `startDate`/`status`/`timeSpent`/`completionNotes` | Lossless parsing; Razorpay checkout opens without `--dart-define` (`STU18-GAP-02`, `STU22-GAP-02`) |
| 1.6 | Extend `SseEvent`/`SseClient` to parse `error` and `id`; handle `stage == 'error'` without `onDone` overwriting it; add `stopped` status | Mid-stream Gemini errors surface honestly (`STU12-GAP-01`) |
| 1.7 | Remove dead calls: `MentorRemoteDataSource.submitQuizAttempt` (`410`), `ToolsRemoteDataSource.evaluateOmr` (`404` — hide OMR tab behind `omrGraderEnabled=false`); consolidate duplicate wrappers (`STU22-GAP-03`) | Zero dead network calls; one canonical method per endpoint |

- **Wave 1 testing requirements:** `flutter analyze`, `flutter test test/features/schedule/ test/features/payment/ test/features/mentor/ test/features/tools/ test/router/` (update existing tests for `StatefulShellRoute`), widget tests for back/refresh/sub-tabs.
- **Wave 1 acceptance criteria:** `flutter analyze` clean; Student can open `/child/subscription`; switching tabs preserves scroll; refreshing `/child/revision?tab=errors` stays on Errors; Razorpay test sheet opens using backend `key_id`.
- **Potential risks:** `StatefulShellRoute` changes widget-test harnesses that pump a single page — provide a shared `testRouter` helper.

---

### WAVE 2 — Dashboard, Diagnostic Tests, CBT & Results (`STU-02`, `STU-09`, `STU-10`, `STU-11`)

- **Objective:** Complete the core assessment journey: Login → Dashboard → Diagnostic Tests → CBT Runner → Submit → AI Analysis → My Test Results & Analytics.
- **Gap IDs addressed:** `STU-00` (`hasPendingAnalysis` investigation), `STU-02` (null `days_until_exam`, `examId` hardcode), `STU-10` (relative `remainingSeconds` pause on app close), `STU-11` (history list, `/child/results/:testId` misroute, pagination), `STU21-GAP-02`.
- **Files to modify:**
  - `Android_App/lib/features/child/presentation/{controllers/child_dashboard_controller.dart,pages/child_dashboard_page.dart}`
  - `Android_App/lib/features/child/presentation/{controllers/child_test_runner_controller.dart,pages/child_test_runner_page.dart,pages/child_submission_status_page.dart}`
  - `Android_App/lib/features/child/data/datasources/diagnostic_test_remote_data_source.dart`
  - `Android_App/lib/features/analytics/presentation/{pages/child_results_page.dart,pages/ai_processing_status_page.dart,controllers/ai_processing_controller.dart}`
  - `Android_App/lib/router/app_router.dart`
- **Dependencies:** Waves 0 (0.1, 0.9) & 1.

| Step | Implementation task | Expected output |
|---|---|---|
| 2.1 | Investigate & fix `hasPendingAnalysis` (`child_dashboard_controller.dart:310`); pass student's real `exam_scope` to `getDailyDose`; keep `daysUntilExam == null` distinct from `0` | Accurate pending badge, exam-specific Daily Dose, no false "Exam Tomorrow!" |
| 2.2 | Add defensive assertion in test runner DTO/test verifying `correct_answer` is absent from `GET /api/diagnostic-test/{id}` | Answer-key leak verified closed end-to-end |
| 2.3 | Anchor CBT countdown to server `startedAt + duration` deadline persisted locally (survives app kill/reopen) instead of decrementing relative `remainingSeconds` | Clock never pauses when app is backgrounded/killed |
| 2.4 | Replace `/child/results/:testId` → `ChildSubmissionStatusPage` with a `testId → analyticsId` resolver; build `My Test Results & Analytics` history list at `/child/results` using `AnalyticsRepository.getStudentHistory` (paginated) | Completed tests always open real results on any device (`STU21-GAP-02`) |
| 2.5 | Poll `/api/analytics/generate` / status with timeout & retry; render empty/error states honestly; wire Premium `ScorePredictionCard` (`GET /api/hermes/score-prediction`) on Dashboard when entitled | Reliable post-test analysis UX + web score-prediction parity |

- **Wave 2 testing requirements:** Widget + integration tests for CBT background/resume, submit offline queue, fresh-device completed-test results, empty history, one dashboard slice `500`.
- **Wave 2 acceptance criteria:** Full assessment E2E passes on a fresh install with zero answer-key exposure and accurate timers.
- **Potential risks:** Server clock skew on deadline — compute offset from server `startedAt`/`serverTime` at start.

---

### WAVE 3 — PYQ Bank, Practice, Study Materials & Custom Tests (`STU-04`–`STU-08`)

- **Objective:** Bring PYQ & NCERT Bank, Practice/Daily Dose, Study Materials, and CTG/Homework to full web parity with validated inputs.
- **Gap IDs addressed:** `GAP-08` (Free-tier limits policy), `STU07-GAP-01`–`05`, `STU08-GAP-01`–`04`, `STU20-GAP-06` (Flutter Report UI).
- **Files to modify:**
  - `Android_App/lib/features/pyq/**` (`pyq_remote_data_source.dart`, DTOs, `pyq_controller.dart`, `pyq_bank_page.dart`, new `report_question_sheet.dart`)
  - `Android_App/lib/features/custom_test/**` (`ctg_controller.dart`, runner/report pages)
  - `Android_App/lib/features/schedule/presentation/pages/day_detail_page.dart` (study-materials panel)
  - New `Android_App/lib/features/study_materials/**` (once canonical API confirmed)
- **Dependencies:** Waves 0 (0.4, 0.10) & 1; owner decision on `/api/study-materials/*` vs `/api/study-center/*`.

| Step | Implementation task | Expected output |
|---|---|---|
| 3.1 | Wire `/api/cpyqb/filter-metadata` (60s cache), `/api/cpyqb/stats`, `Load More` pagination, MHT-CET chip, and `PYQs | NCERT` tab (`/api/neet/ncert/subject/{id}/modules`) | Full-bank filters, real stats, complete PYQ & NCERT parity |
| 3.2 | Add `mistakeTag` chips after wrong practice answers; add `ReportQuestionSheet` (`reason` chips + 1,000-char note + dedupe state) calling `POST /api/cpyqb/questions/{id}/report` | Tagged mistakes & mobile question reporting (`STU20`) |
| 3.3 | Add shared `NotebookPickerSheet` (choose target notebook + inline create) instead of silent first-notebook bookmark | Predictable bookmarking (`STU-07`, `STU-14`) |
| 3.4 | Fix Daily Dose hardcoded `45` marks & PYQ hardcoded `60`s timing (measure actual per-question elapsed time); add Premium pre-check + Upgrade CTA on Similar Questions | Honest timings & clean paywall |
| 3.5 | Add cross-device CTG test recovery (`GET /api/custom-test/{test_id}` backend endpoint or explicit unavailable state); enforce Free-tier limits (`GAP-08`) on backend or align plan copy | Consistent CTG recovery & honest Free limits |
| 3.6 | Wire `/api/study-materials/*` (`resolve`, `material/{id}`, `progress`, `practice/{set_id}/submit`) into `DayDetailPage` Study Materials panel | Students can read materials & track completion from schedule |

- **Wave 3 testing requirements:** PYQ filter/pagination widget tests, report dedupe test, NCERT empty state, CTG offline submit replay, Free-limit boundary tests.
- **Wave 3 acceptance criteria:** PYQ → Practice → Bookmark → Report → Similar (Premium/Free) journeys pass with real backend data.
- **Potential risks:** Large LaTeX/HTML question lists — paginate (20/page) and cache filter metadata.

---

### WAVE 4 — Hermes Mentor, Snap & Solve, Revision Notebooks & Study Plan (`STU-12`–`STU-15`)

- **Objective:** Complete AI tutoring, OCR capture, revision notebooks, and adaptive study planning.
- **Gap IDs addressed:** `STU12-GAP-02`–`04`, `STU13-GAP-01`–`05`, `STU14-GAP-06`–`11`, `STU15-GAP-08`–`11`, `STU16-GAP-01`/`02`/`04`/`05`/`06`/`08`/`09`/`10`, `STU17-GAP-04`.
- **Files to modify:**
  - `Android_App/lib/features/mentor/**` (`mentor_remote_data_source.dart`, `mentor_dtos.dart`, `mentor_controller.dart`, `hermes_mentor_page.dart`)
  - `Android_App/lib/features/ai_hub/**` (`ai_hub_controller.dart`, `ai_hub_page.dart`, `image_picker_gateway.dart`, `ai_hub_dtos.dart`)
  - `Android_App/lib/features/revision/**` (`revision_remote_data_source.dart`, `revision_dtos.dart`, `revision_controller.dart`, `revision_hub_page.dart`, `notebook_questions_page.dart`)
  - `Android_App/lib/features/schedule/**` (`day_completion_sheet.dart`, `day_detail_page.dart`, `child_schedule_page.dart`, `schedule_repository_impl.dart`, `schedule_generate_controller.dart`)
  - `Backend/services/micro_topic_service.py` (batch `micro_states` reads)
- **Dependencies:** Waves 0 (0.2–0.7) & 1 (SSE fix).

| Step | Implementation task | Expected output |
|---|---|---|
| 4.1 | **Hermes:** Sync real `chatTurnsToday`/`chatDailyCap` from `/api/hermes/today`; restrict languages to `en/hi/mr/hinglish`; add **`Take Another Quiz`** button in `graded` phase; render quiz questions/options with `LatexRenderer`; add NAT numeric input; show per-question `details` & real transition events; add `Jump to locked topic` CTA; wire `/sessions*` history & `New Chat` (`/end`); fix drawer `onRetry`; show `DEMO MODE` badge; refresh `loadProgress()` after quiz | Full Socratic + 2-pass mastery + Concept Wall + cross-device chat (`STU-16`) |
| 4.2 | Remove duplicate SSE Doubt Solver tab in `HermesMentorPage` (link to `AiHubPage` or share fixed controller); pass real `exam` & `language` from profile; preserve OCR text-field cursor | No swallowed SSE errors; correct exam context (`STU-12`, `STU16-GAP-09`) |
| 4.3 | **Snap & Solve:** Clear `editableText`/stream on new image pick; show `BoxFit.contain` preview + Retake/Remove; downscale to `≤2048px` & convert HEIC→JPEG; add manual text fallback on OCR `422`; permission rationale + `Open Settings`; pass `requestId`/`language` | Reliable camera/gallery OCR on Android & iOS (`STU-13`) |
| 4.4 | **Revision Hub:** Fix opaque `Color(0xFF000000 \| rgb)` dots/swatches; show create-dialog inline errors & loading (no double-tap pop); lazy-load per tab; add notebook `PATCH` (pin/rename/archive) & delete; show MCQ `options` in `NotebookQuestionsPage`; add Error status/subject filters + pagination + server-graded re-attempt; hydrate flashcard mastery from `userMasteryLevel` + rollback on failure; dynamic syllabus chapters; batch `micro_states` reads | Complete, isolated, persistent revision workspace (`STU-14`) |
| 4.5 | **Study Plan:** Fix `DayCompletionSheet` status/slider sync & unchecked-topic handling; invalidate schedule providers on save; derive `isParent` from session; read/clear offline schedule cache honestly; allow Student history; fix `404` analytics copy + diagnostic CTA; add Pause/Resume/Abandon actions; label 14-day rolling window + `reschedule_suggestion` banner | Accurate, refresh-safe study planning (`STU-15`) |

- **Wave 4 testing requirements:** Live Gemini + `HERMES_MOCK=true` tests, 2-pass quiz E2E, two-student notebook isolation, partial schedule progress, OCR blurry/mock/HEIC tests on Android & iOS.
- **Wave 4 acceptance criteria:** A student can snap a question → stream solution → bookmark to a notebook → take 2 mastery quizzes → log partial day progress with 100% state consistency after restart.
- **Potential risks:** iOS HEIC conversion may need a plugin — check `pubspec.yaml` and prefer `image_picker` built-in `maxWidth`/`maxHeight`/`imageQuality` first.

---

### WAVE 5 — Subscription, Profile & Settings, Notifications, Help & Light Lavender UI (`STU-03`, `STU-17`–`STU-20`, `GAP-06`/`07`)

- **Objective:** Complete monetization, account self-management, support, and apply the **Light Lavender Luxury** design system consistently across every Student screen.
- **Gap IDs addressed:** `GAP-03`, `GAP-04`, `GAP-06`, `GAP-07`, `GAP-09` (Student scope), `GAP-18`, `STU03`, `STU17-GAP-03`–`09`, `STU18-GAP-03`/`08`, `STU19-GAP-01`–`06`, `STU20-GAP-04`/`05`.
- **Files to modify / create:**
  - `Android_App/lib/core/design_system/tokens/{colors,typography,spacing}.dart` + shared glass widgets (port `UI_DESIGN_SYSTEM.md` v3 Light Lavender tokens)
  - `Android_App/lib/features/payment/**` (`payment_remote_data_source.dart`, DTOs, `payment_controller.dart`, `subscription_page.dart`)
  - `Android_App/lib/features/tools/presentation/pages/exam_tools_page.dart`
  - New `Android_App/lib/features/child/presentation/pages/{child_profile_page,child_settings_page}.dart`
  - New `Android_App/lib/features/notifications/**`, `Android_App/lib/features/help/**`
  - `Backend/routers/` (student notification preferences/inbox if approved; `/api/v1` auth unification if approved)
- **Dependencies:** Waves 1–4; owner decisions on Play Billing (`GAP-06`), push scope (`GAP-09`), support channel (`GAP-18`).

| Step | Implementation task | Expected output |
|---|---|---|
| 5.1 | **Subscription:** Implement `/subscription/{uid}`, `/transactions/{uid}`, `/cancel/{uid}`, `/reconcile/{orderId}`, `/hermes/entitlements`; persist `pendingOrderId` per UID; add `CurrentPlanCard` (expiry, days left, parent-inherited note, Cancel Renewal), accurate `Current Plan`/`Renew` buttons, discounted pricing, full feature list, `PaymentHistorySection` with Reconcile; fix "50 turns/day" copy & remove "demo mode" error suffix; global in-flight checkout lock | Complete Student & Parent billing in Flutter (`STU-18`) |
| 5.2 | **Paywalls & Rank Predictor:** Route all `403`s to `/child/subscription`; initialize Rank Predictor from `exam_scope` & latest test score with controlled inputs; add MHT-CET + disclaimer + reference institutes; add manual AIR/percentile eligibility check for Free users in Cutoffs | Honest, monetization-ready Exam Tools (`STU-17`) |
| 5.3 | **Profile & Settings:** Build Student read-only academic profile + editable preferences (language, daily target, reminder settings) + logout; keep child account create/delete Parent-only | Students can manage their own settings (`STU-03`, `STU-04`) |
| 5.4 | **Notifications (in-app):** Disable misleading Push switch in `OnboardingPreferencesPage` (`STU19-GAP-03`); if approved, add event producers + student inbox (`NotificationCenterPage` + real unread badge + deep links); optional opt-in `flutter_local_notifications` daily study reminder (no FCM without scope change) | Honest, actionable student reminders (`STU-19`) |
| 5.5 | **Help & Support:** Build `HelpAndSupportPage` (`/child/help`) with bundled role-aware FAQs, Account Recovery link (`STU-01`), `My Reported Questions` (`GET /api/cpyqb/reports/mine`), and `About`/version card; add verified support `mailto:` or real ticket API only after owner approval | Real self-help with zero fake ticket buttons (`STU-20`) |
| 5.6 | **Light Lavender Luxury UI (`GAP-07`):** Port `#F8F5FF` background, `#A78BFA`/`#6D45C6` primary, frosted white glass (`blur(16px)`), `#30204F`/`#807394` text, gradient pill buttons across shell, auth, dashboard, tests, results, PYQ, mentor, notebooks, schedule, tools, and subscription; add `NavigationRail` ≥900 dp; verify AA contrast | Zero dark-theme screens remain in Student portal |
| 5.7 | **Play Billing policy review (`GAP-06`):** Complete product/legal review of Razorpay digital-goods sales vs. Google Play Billing before Play Store release | Documented store-compliance decision |

- **Wave 5 testing requirements:** Razorpay test-mode success/failure/timeout/reconcile/cancel E2E; Free vs Premium vs parent-inherited gating; golden/widget tests for Light Lavender theme; responsive checks at 360×800, 768×1024, 1280×800.
- **Wave 5 acceptance criteria:** Every Student portal screen uses Light Lavender tokens, all `More` destinations work, and Premium activation unlocks features immediately after server verification.
- **Potential risks:** Play Store rejection if digital goods bypass Play Billing (`GAP-06`) — must be resolved before public Play release.

---

### WAVE 6 — Full Regression, RBAC, Performance & Release Gate (Handoff to `STU-24`)

- **Objective:** Prove the entire Student portal works end-to-end across roles, devices, network conditions, and backend restarts.
- **Dependencies:** Waves 0–5 complete.

| Step | Implementation task | Expected output |
|---|---|---|
| 6.1 | Run full `pytest` (backend), `flutter test` (unit/widget/integration), `flutter analyze`, and release build (`flutter build apk --release` / `appbundle`) | 0 analyzer errors; 0 new test failures |
| 6.2 | Execute cross-role RBAC matrix (Student S1/S2/S3, Parents P1/P2/P3, SuperAdmin, unauthenticated, expired/revoked tokens) | Zero cross-student or cross-role data access |
| 6.3 | Execute backend-restart & Firestore persistence verification for every write path | 100% durability after restart |
| 6.4 | Execute performance checks: Dashboard 7-slice parallel load, `/api/hermes/topics` batched reads, image downscaling memory, 60fps scroll on mid-range Android | Meets performance budgets |
| 6.5 | Update `22_STUDENT_API_MAPPING.md`, `DOCUMENTATION_PROGRESS.md`, and hand off to `24_STUDENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` (`STU-24`) | Complete, traceable release candidate |

---

## E. Complete Gap → Wave Traceability Matrix

### E.1 Master `GAP-01`…`GAP-18` (Student Scope)

| Master Gap ID | Priority | Title | Wave / Step | Owner |
|---|---|---|---|---|
| `GAP-01` | P1 (P0 if v1 ships) | Dual-auth `/api/v1` vs `/api/*` mismatch | Wave 0 Step 0 / Wave 5 Step 5.4 — keep Student on `/api/*`; unify only if v1 approved | Backend |
| `GAP-03` | P1 | Student self-subscription UI missing | Wave 1 Step 1.3 + Wave 5 Step 5.1 | Flutter |
| `GAP-04` | P1 | Payment client lacks status/history/cancel/reconcile | Wave 5 Step 5.1 | Flutter (+ Wave 0 Step 0.8 backend) |
| `GAP-05` | P1 (iOS) | Missing iOS camera/photo plist keys | Wave 1 Step 1.1 | Flutter / iOS |
| `GAP-06` | P1 | Play digital-goods billing policy | Wave 5 Step 5.7 | Product / Legal |
| `GAP-07` | P2 | Dark Phase 03 theme in Flutter | Wave 5 Step 5.6 | Flutter |
| `GAP-08` | P2 | Advertised Free-tier limits unenforced | Wave 3 Step 3.5 | Backend + Product |
| `GAP-09` | P2 | Push notifications absent (Student scope) | Wave 5 Step 5.4 (in-app inbox + optional local reminders; no FCM without approval) | Backend + Flutter |
| `GAP-10` | P2 | Incomplete Firestore composite indexes | Wave 0 Steps 0.4/0.10 + Wave 4/5 queries (`status+created_at`, `student_id+created_at`) | Backend |
| `GAP-11` | P2 | Untyped `dict` responses & dual error envelopes | Wave 1 Steps 1.5/1.6 + Wave 6 contract tests | Backend + Flutter |
| `GAP-13` | P3 | No OMR grading API | Wave 1 Step 1.7 (hide tab; implement only if specified) | Flutter / Backend |
| `GAP-16` | P3 | Dead/deprecated code (`/quiz/attempt`, `PlaceholderPage`) | Wave 1 Step 1.7 (remove calls; file deletion only with owner approval) | Flutter |
| `GAP-17` | P3 | Unpinned `material_ui: any` | Wave 1 Step 1.1 | Flutter |
| `GAP-18` | P3 | General support ticketing absent | Wave 5 Step 5.5 (honest FAQ + My Reports + verified channel) | Flutter + Product |
| `GAP-02`, `GAP-12`, `GAP-14`, `GAP-15` | — | SuperAdmin / Parent email items | Out of Student scope — covered in Phase 3 (`PAR-13`) & Phase 4 (`ADM-*`) | — |

### E.2 Module-Level `STUxx-GAP-yy` & Cross-Module Defects

| Gap IDs | Priority | Summary | Wave / Step |
|---|---|---|---|
| `STU-09` P0 (`correct_answer` leak) | **P0** | Diagnostic test payload exposes answers | Wave 0 Step 0.1 + Wave 2 Step 2.2 |
| `STU14-GAP-01` | **P0** | Global `notebook_questions` cross-student leak | Wave 0 Step 0.2 |
| `STU14-GAP-02`, `03`, `04` | **P1** | Fake seed data, restart duplicate errors, resolve point farming | Wave 0 Step 0.3 |
| `STU14-GAP-05`, `08` | P2 | 1 MiB embedded notebook doc, missing CRUD APIs | Wave 0 Step 0.4 + Wave 4 Step 4.4 |
| `STU14-GAP-06`, `07`, `09`, `10`, `11` | P2/P3 | Transparent colors, dialog errors, pagination, mastery hydration, eager fetch | Wave 4 Step 4.4 |
| `STU15-GAP-01`–`06` | **P1** | Partial-progress `500`, analytics IDOR, `PUT` mass assignment, past-exam `500`, silent fallback, dead triggers | Wave 0 Steps 0.5–0.6 |
| `STU15-GAP-07`, `08` | P1/P2 | Event-loop blocking, uncapped regen, completion/streak math | Wave 0 Step 0.6 + Wave 4 Step 4.5 |
| `STU15-GAP-09`, `10`, `11` | P2/P3 | Flutter sheet desync, `isParent` refresh loss, write-only cache, DTO drops | Wave 1 Steps 1.4/1.5 + Wave 4 Step 4.5 |
| `STU16-GAP-03` | **P0/P1** | SHA1 `micro_topic_id` → random global quiz questions | Wave 0 Step 0.7 |
| `STU16-GAP-01`, `02` | **P1** | No quiz retake button; hardcoded `dailyCap=50` | Wave 4 Step 4.1 |
| `STU16-GAP-04`–`10` | P2/P3 | Wall pre-check, 11 vs 4 languages, sessions unwired, prompt ignores topic, N+1 reads, duplicate SSE tab, no-op Retry | Wave 0 Step 0.7 + Wave 4 Steps 4.1–4.2 |
| `STU-03` (`PUT`/`DELETE` child `500`), `STU-10` (24h lock, relative timer), `STU-11` (fresh-device results, sync `202`) | P1 | Core test/account blockers | Wave 0 Step 0.9 + Wave 2 Steps 2.1–2.5 |
| `STU-12` `GAP-01`–`04` | P1/P2 | SSE `error` swallowed, hardcoded exam/lang, cursor jump, no `conversationId` | Wave 1 Step 1.6 + Wave 4 Step 4.2 |
| `STU-13` `GAP-01`–`05` (+ `GAP-05`) | P1/P2/P3 | iOS crash, stale OCR text, HEIC/memory, manual fallback, `422` mock masking | Wave 1 Step 1.1 + Wave 4 Step 4.3 |
| `STU-07` `GAP-01`–`05`, `STU-08` `GAP-01`–`04` | P1/P2 | Filter metadata/stats/NCERT/report missing, hardcoded timings, flashcard rollback | Wave 3 Steps 3.1–3.4 + Wave 4 Step 4.4 |
| `STU-17` `GAP-01`–`09` | P1/P2/P3 | Phantom OMR, `#0` cutoffs, `403` loop, stale exam handoff, MHT-CET/disclaimer, `245` default, heuristic disclosure | Wave 1 Steps 1.5/1.7 + Wave 5 Step 5.2 |
| `STU-18` `GAP-01`–`09` | P1/P2/P3 | Missing route, dropped `key_id`, missing billing APIs, cancel docs, pre-auth failure mark, renewal stacking, webhook gaps, copy/discount | Wave 0 Step 0.8 + Wave 1 Steps 1.3/1.5 + Wave 5 Step 5.1 |
| `STU-19` `GAP-01`–`06` | P1/P2/P3 | `/api/v1` auth mismatch, no producers, dead toggles/onboarding push, no deep links, no student prefs | Wave 5 Step 5.4 |
| `STU-20` `GAP-01`–`06` | P2 | Unvalidated/duplicate reports, 200-cap admin list, no student status, no Help center | Wave 0 Step 0.10 + Wave 3 Step 3.2 + Wave 5 Step 5.5 |
| `STU-21` `GAP-01`–`06` | P1/P2/P3 | Missing routes, results misroute, ignored params, `ShellRoute` state loss, no `errorBuilder`, logout/redirect | Wave 1 Steps 1.2–1.4 + Wave 2 Step 2.4 + Wave 5 Steps 5.3–5.5 |
| `STU-22` `GAP-01`–`05` | P0–P2 | Dead calls, lossy DTOs, duplicate wrappers, unwired endpoints, contract blockers | Waves 0, 1, 3, 4, 5 (tracked in `22_STUDENT_API_MAPPING.md`) |

---

## F. API Contract Freeze & Change Control

| Change type | Endpoints affected | Backward-compatibility rule |
|---|---|---|
| **Remove sensitive field** | `GET /api/diagnostic-test/{id}` (strip `correct_answer`, `solutionHtml`) | **Breaking for cheaters, safe for honest clients** — verify Flutter/web never read `correct_answer` before release |
| **Additive response fields** | `MasteryQuizSubmitResponse` (`consecutive_passes`, `events`), `get_college_cutoffs` (`isCategoryFallback`, `cutoffYear`), `MessageOut` (`deep_link`) | Optional fields with defaults — old clients keep working |
| **Bug-fix status codes** | `/api/schedule/progress/update` (1–99% `500` → `200`), `/api/onboarding/child/{id}` `PUT`/`DELETE` (`500` → `200`), past-exam schedule reads (`500` → `200`), `issue_quiz` during wall (`200` → `409` pre-check) | Restores documented behavior; update web/Flutter error handling in same release |
| **New endpoints** | `PATCH`/`DELETE /api/notebook/question`, `DELETE /api/notebook/{id}`, `GET /api/cpyqb/reports/mine`, `GET /api/custom-test/{id}` (if approved), student notifications (if approved) | Additive; register in `22_STUDENT_API_MAPPING.md` |
| **Behavioral policy** | Renewal day-stacking (`STU18-GAP-06`), Free-tier count enforcement (`GAP-08`), deterministic fallback removal (`STU15-GAP-05`) | **Requires explicit owner sign-off** before backend merge |

---

## G. Firestore Data & Migration Safety Plan

1. **No automatic production migrations.** All development and QA run against the isolated test Firebase project (Setup C.2).
2. **Optional existing-data cleanups (require separate owner approval & dry-run report):**
   - Deduplicating historical `error_notebook` docs per `(student_id, question_id)` after fixing the `questionId` hydration key (`STU14-GAP-03`).
   - Removing previously persisted `nb_rotational_traps` / `nb_high_yield_kinetics` demo notebooks or `err_seed_*` entries from real accounts (`STU14-GAP-02`).
   - Migrating embedded `smart_notebooks/{id}.questions` maps into subcollections if notebooks approach 1 MiB (`STU14-GAP-05`).
3. **Indexes (`GAP-10`):** Add composite indexes to `firestore.indexes.json` for every new compound query (`pyq_reports: status + created_at`, `error_notebook: student_id + created_at`, `notifications: recipient_id + created_at`, `schedules: student_id + generated_date` if moved server-side) and verify against staging Firestore before deploying rules/indexes.
4. **Security rules:** Keep `firestore.rules` default-deny (`allow read, write: if false`); all access stays in FastAPI.

---

## H. PR Sizing & Definition of Done (For Developers / Coding Agents)

- **PR sizing:** One wave step (or one tightly coupled backend+Flutter contract pair) per PR — e.g., `PR-01: fix(diagnostic): strip answer keys from student test payload`, `PR-02: fix(notebooks): namespace question buckets per student`, `PR-03: feat(router): StatefulShellRoute + /child/subscription`.
- **Definition of Done for every PR:**
  1. Root cause fixed (no UI workaround masking a backend bug).
  2. Backend `pytest` and/or Flutter `flutter test` + `flutter analyze` pass with new regression tests for the fixed bug.
  3. Positive + negative (wrong role, other user, invalid input, offline) cases verified.
  4. `22_STUDENT_API_MAPPING.md` updated if any endpoint/DTO/provider changed.
  5. No secrets, tokens, or real student PII in code, logs, or docs.
  6. Browser/device verification performed where possible; otherwise explicitly marked `NOT VERIFIED` with exact manual steps.

---

## I. Master Execution Checklist

- [ ] **Setup:** Backup branch, isolated test Firebase + Razorpay test keys, fixtures S1/S2/S3 & P1/P2/P3, baseline test counts (§C)
- [ ] **Wave 0:** Backend P0/P1 security, seed-data, schedule, quiz, payment & report fixes (Steps 0.1–0.10)
- [ ] **Wave 1:** Pinned deps, iOS plist keys, `StatefulShellRoute`, missing routes, `errorBuilder`, DTO nullability/`key_id`, SSE `error` parsing, dead-call removal (Steps 1.1–1.7)
- [ ] **Wave 2:** Dashboard flags/exam scope, CBT server deadline, results resolver & `My Test Results & Analytics` list, score prediction (Steps 2.1–2.5)
- [ ] **Wave 3:** PYQ filters/stats/NCERT/report/notebook picker, real timings, Free limits, CTG cross-device recovery, study materials (Steps 3.1–3.6)
- [ ] **Wave 4:** Hermes cap/languages/quiz retake/LaTeX/NAT/sessions, Snap & Solve stale-text/HEIC/manual fallback, Revision colors/CRUD/pagination, Schedule sheet sync & offline cache (Steps 4.1–4.5)
- [ ] **Wave 5:** Full Razorpay billing & reconcile, Exam Tools paywall/MHT-CET, Profile & Settings, Notifications, Help & Support, Light Lavender Luxury UI, Play Billing review (Steps 5.1–5.7)
- [ ] **Wave 6:** Full RBAC/E2E/persistence/performance regression & release handoff to `STU-24` (Steps 6.1–6.5)

---

## J. Testing & Acceptance Criteria (Wave Gates)

| Gate | Required evidence to pass |
|---|---|
| **Gate 0 → 1** | All new backend security/contract tests pass; `GET /api/diagnostic-test/{id}` contains no answer keys; two-student notebook isolation verified; partial schedule progress returns `200`; mastery quiz returns on-topic questions only |
| **Gate 1 → 2** | `flutter analyze` clean; `StatefulShellRoute` preserves tab state; `/child/subscription` resolves; Razorpay test checkout opens with backend `key_id`; SSE `stage: "error"` renders error UI |
| **Gate 2 → 3** | Fresh-device completed test opens real `ChildResultsPage`; CBT timer expires on wall-clock deadline even after app kill; Dashboard slice failure isolation verified |
| **Gate 3 → 4** | PYQ filter/pagination/NCERT/report E2E passes; Free-tier limit behavior matches plan copy |
| **Gate 4 → 5** | Student achieves `MASTERED` via 2 consecutive on-topic quizzes in one visit; Snap & Solve works on Android & iOS without stale text; Error Notebook paginates past 20; partial day progress updates header immediately |
| **Gate 5 → 6** | Razorpay test payment activates Premium after server verify; interrupted payment recovers via Reconcile; zero dark-theme screens in Student portal; no fake ticket/push buttons |
| **Final Release Gate (`STU-24`)** | 100% of `STU-24` positive/negative/RBAC/persistence/responsive tests pass on Android device & web build; remaining unverified items explicitly listed |

---

## K. Risks, Open Decisions & Recommendations

### Open Decisions Requiring Owner Input (Before the Relevant Wave)
1. **Wave 0:** Remove silent deterministic schedule fallback entirely (`503`/`502`, recommended per GAP-038 comment) vs. keep as an explicitly labeled `generation_source` option.
2. **Wave 0 / 3:** Enforce Free-tier "1 diagnostic test / 50 practice questions per month" on the backend (`GAP-08`) vs. update `subscription_plans.json` marketing copy to match actual unlimited access.
3. **Wave 0 / 5:** Renewal/upgrade proration — stack remaining days on same-plan renewal (recommended) and disclose replacement on plan change (`STU18-GAP-06`).
4. **Wave 3:** Canonical study-materials API — `/api/study-materials/*` (used by web) vs `/api/study-center/*` (unused by Flutter/web schedule panel).
5. **Wave 5:** Google Play digital-goods billing policy (`GAP-06`) — Razorpay direct checkout vs. Play Billing requirement for India/education apps.
6. **Wave 5:** Keep GAP-051 (no FCM push) and approve in-app Notification Center + optional local reminders; choose verified support email (`mailto:`) vs. building a ticket API (`GAP-18`).
7. **Existing data:** Approve or decline one-off cleanup of historical duplicate `error_notebook` docs and persisted demo seed notebooks/errors (§G.2).

### Key Risks & Mitigations
| Risk | Impact | Mitigation |
|---|---|---|
| Tight coupling between Parent schedule generation and Student schedule view | Breaking Student schedule while fixing Parent flow | Keep shared `Schedule` DTO backward-compatible; run Parent schedule tests alongside `STU-15` |
| `StatefulShellRoute` migration breaks existing widget tests | Temporary red test suite | Introduce shared `pumpWithRouter` test harness in Step 1.2 |
| Live Gemini latency/cost during E2E | Slow CI / flaky tests | Mock HTTP/SSE in unit/widget tests; run a small, dedicated live-Gemini smoke suite against staging |
| Firestore 1 MiB notebook document limit | `503` on large notebooks | Implement subcollection storage in Step 0.4 before heavy bookmark usage |
| Unverified browser/device claims | False completion status | Follow `STU-24` evidence rules — mark unverified flows `NOT VERIFIED` with exact manual steps |

### Recommendations
- Execute **Wave 0 and Wave 1 first** — they unblock every downstream module and eliminate the highest-severity security risks.
- Reuse the existing `Android_App/` pages and repositories (`REC-01`) rather than rewriting screens from scratch.
- Keep SuperAdmin (`Phase 4`) and Parent (`Phase 3`) feature work in their own documentation phases, touching shared backend files only where a Student P0/P1 fix requires it (and running their existing regression tests).
