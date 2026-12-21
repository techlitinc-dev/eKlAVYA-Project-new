# Student Module — API Mapping (Endpoint → DTO → Repository → Provider → Screen)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student API Mapping (Consolidated FastAPI Endpoint ↔ Flutter DataSource / DTO / Repository / Riverpod Provider / Screen Traceability) |
| **Persona** | Student (all `/api/*` endpoints callable with a Student JWT, plus shared read endpoints and Parent-gated generation dependencies) |
| **Module ID** | `STU-22` |
| **Priority** | **P0** (consolidated contract reference; flags **P0 answer-key leak** on `GET /api/diagnostic-test/{id}`, **phantom** `/api/ai-hub/omr/evaluate`, **deprecated** `/api/hermes/quiz/attempt` still called by Flutter, **Firebase-ID-token `/api/v1/*` mismatch**, and all missing Student methods) |
| **Dependencies** | `STU-01`–`STU-21` (all Student modules); Phase 5 `API_CLIENT_AND_INTERCEPTORS.md`, `DATA_MODELS.md`, `REPOSITORY_LAYER.md` |
| **Current implementation status** | **Verified by source extraction:** 19 Dart remote data sources in `Android_App/lib/features/` call ~70 distinct endpoint patterns; several backend Student endpoints have **no Dart method yet** (payment status/history/cancel/reconcile, Hermes sessions/entitlements/score-prediction, PYQ filter-metadata/stats/NCERT/report, notebook PATCH, study materials, syllabus coverage, gamification, student support) |
| **Source files analysed** | All `Android_App/lib/features/**/data/datasources/*_remote_data_source.dart`, `Android_App/lib/core/network/{dio_provider,api_result,api_error,api_error_mapper,sse_client}.dart`, `Backend/main.py` (router registry & GAP-013), `Backend/routers/{auth_router,login_router,verification_router,child_router,exam_router,preferences_router,student_dashboard_router,diagnostic_test_router,analytics_router,marks_router,study_materials_router,study_center_router,syllabus_coverage_router,gamification_router,sathee_ai_router,hermes_router,schedule_router,payment_router,communication_router}.py` |

---

## B. Module Purpose

- **Why it exists:** Give a Flutter developer or coding agent **one authoritative lookup table** answering: *"For this Student screen/feature, which exact FastAPI endpoint is called, with what auth/entitlement, through which Dart data source method, parsed into which DTO, exposed by which repository/provider, and what is still missing or broken?"*
- **Rules:**
  1. Every endpoint path and HTTP method below is verified against `Backend/routers/` and `Android_App/lib/features/**/data/datasources/`.
  2. **No invented endpoints.** Proposed endpoints are explicitly tagged **`PROPOSED — NOT IMPLEMENTED`**; nonexistent ones are tagged **`PHANTOM`**.
  3. Where multiple screens share an endpoint, the sharing is called out so fixes are made **once** in the shared data source/DTO.

---

## C. Existing Application Analysis (Networking Conventions)

### C.1 Base URL, Auth & Error Envelope
- **Base URL:** Configured via `AppConfig` (`--dart-define=EKLAVYA_BASE_URL=...`; required HTTPS in release mode).
- **Auth header:** `Authorization: Bearer <access_token>` injected by Dio auth interceptor from `SessionManager` (per-tab/session-bound credentials, `per-tab-auth-v4`), or passed explicitly via `Options(headers: {'Authorization': 'Bearer $authToken'})` in `ScheduleRemoteDataSourceImpl` / `AuthRemoteDataSourceImpl`.
- **Token model:** Custom backend **HS256 JWTs** (`services/token_service.py`). Student access tokens carry `child_id`/`student_id`, `role: "student"` (or `is_student: true`), `type: "access"`.
  - **Exception:** `/api/v1/*` routers (`communication_router`, `parent_router`, `notes_router`) use `core/security.get_current_principal` → **Firebase ID tokens** in production (`TESTING_MODE=false`) → **`401` with app JWTs** (`STU19-GAP-01`).
- **Standard success envelopes (3 styles coexist — DTOs must match each):**
  1. **Raw object / raw list:** `Schedule`, `List[NotebookItem]` (`/api/notebook/smart`), `List[SubscriptionPlan]`, `List[HermesSessionInfo]`, `List[MicroTopicItem]`, `null` (`GET /api/schedule/student/{id}` when none).
  2. **Domain envelope:** `{ "status": true, "notebooks": [...] }`, `{ "status": true, "questions": [...], "totalQuestions": N }`, `{ "success": true, "colleges": [...] }`, `{ "items": [...], "totalCount": N, "page": 1 }`.
  3. **V1 cursor page:** `{ "items": [...], "next_cursor": "..." | null }` (`/api/v1/*`).
- **Standard error envelope:**
  - FastAPI `HTTPException`: `{ "detail": "<message>" }` (or `{ "detail": [ { "loc": [...], "msg": "...", "type": "..." } ] }` for `422`).
  - Some legacy/v1 errors: `{ "error": { "code": "...", "message": "...", "details": {...} } }`.
  - Mapped centrally by `ApiErrorMapper.fromDioException` → `ApiError { code, message, httpStatus, type, details }` → `ApiResult<T> = ApiSuccess<T> | ApiFailure`.
- **SSE streaming:** `SseClient.streamEvents(path: '/api/ai-hub/chat/stream', body: ...)` with `ResponseType.stream`, `Accept: text/event-stream`, UTF-8 carry-over line buffer, terminated by `data: [DONE]\n\n`. **Known P1:** drops `error` field on `stage: "error"` events (`STU12-GAP-01`).

### C.2 Wiring Status Legend
| Status | Meaning |
|---|---|
| **Wired** | Dart data source + DTO + repository + UI call exist and target a live endpoint |
| **Partial** | Wired, but drops fields, hardcodes params, or has a confirmed contract/UI defect (cross-referenced) |
| **Deprecated call** | Flutter still calls an endpoint the backend retired (`410`) or that doesn't exist (`404`) |
| **Backend ready — Flutter missing** | Live FastAPI endpoint exists, but no Dart method/UI calls it |
| **Out of scope / Internal-only** | Explicitly excluded or internal-only; do **not** integrate |

---

## D. Master Endpoint → Flutter Mapping Tables

### D.1 Authentication & Session (`STU-01`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`auth_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/auth/login/child` | Public (`username`, `password`) | `loginChild(...)` (`_loginChildPath`) | `AuthResponse` / `Session` | `AuthRepository` → `SessionManager` | `ChildLoginPage` (`/auth/login-child`) | **Wired** |
| `POST /api/auth/token/refresh/child` | Public (child refresh token) | `refreshChildToken(...)` (`_refreshChildTokenPath`) | `AuthResponse` | `AuthRepository` / interceptor | Background refresh | **Wired** |
| `POST /api/auth/logout/child` | Student JWT | `logoutChild(...)` (`_logoutChildPath`) | `SuccessResponse` | `SessionManager.logout` | `ChildDashboardPage` logout icon | **Wired** (navigates to `/welcome` — `STU21-GAP-06`) |
| `GET /api/auth/me/child` | Student JWT | `getChildMe(...)` (`_meChildPath`) | `ChildProfile` DTO | `AuthRepository` | Session restore / profile | **Wired** |
| `POST /api/auth/login/email`, `/phone`, `/google` | Public (Parent) | `loginWithEmail/Phone/Google` | `AuthResponse` | `AuthRepository` | Parent auth | Parent-only — do not call from Student UI |
| `POST /api/auth/token/refresh`, `POST /api/auth/logout`, `GET /api/auth/me` | Parent JWT | `_refreshTokenPath`, `_logoutPath`, `_mePath` | `AuthResponse` | `AuthRepository` | Parent session | Parent-only |

### D.2 Academic Profile, Onboarding & Syllabus (`STU-03`, `STU-04`, `STU-05`)

| Method & Endpoint | Auth / Gate | Dart DataSource | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/onboarding/exams/available` | JWT | `exam_remote_data_source.dart` | Exam option DTOs | `ExamRepository` | `OnboardingExamSelectPage`, academic profile | **Wired** |
| `POST /api/onboarding/exam/select` | Parent JWT (child owner) | `exam_remote_data_source.dart` | `ExamSelectionResponse` | `ExamRepository` | Parent onboarding / edit child exam | **Wired** — Parent manages child's exam selection |
| `GET /api/onboarding/exam/preferences` | JWT | `exam_remote_data_source.dart` | Preferences DTO | `ExamRepository` | `OnboardingExamSelectPage` | **Wired** |
| `PUT /api/onboarding/exam/preferences` | Parent JWT | `exam_remote_data_source.dart` | Preferences DTO | `ExamRepository` | Parent onboarding | **Wired** |
| `GET /api/onboarding/status` | JWT | `onboarding_remote_data_source.dart`, `child_profile_remote_data_source.dart` | `OnboardingStatusDto` | `OnboardingRepository` | Onboarding gate | **Wired** |
| `POST /api/onboarding/child` | Parent JWT | `child_profile_remote_data_source.dart`, `onboarding_remote_data_source.dart` | `ChildProfileResponse` | `ChildProfileRepository` | `ChildProfileCreatePage` | **Wired** — Parent-only |
| `GET /api/onboarding/child` | Parent JWT | `child_profile_remote_data_source.dart` | `ChildProfileResponse` | `ChildProfileRepository` | `ChildProfileViewPage` | **Wired** — Parent-only |
| `PUT /api/onboarding/child/{child_id}` | Parent JWT (**backend broken**) | `child_profile_remote_data_source.dart` | `ChildProfileResponse` | `ChildProfileRepository` | `ChildProfileEditPage` | **Backend broken (P1):** missing `Depends(get_current_user)` → `NameError` → `500`; ignores `password`/`username` (`STU-03`) |
| `DELETE /api/onboarding/child/{child_id}` | Parent JWT (**backend broken**) | `child_profile_remote_data_source.dart` | `SuccessResponse` | `ChildProfileRepository` | `ChildProfileDeleteDialog` | **Backend broken (P1):** same missing auth dependency → `500` (`STU-03`) |
| `POST/GET/PUT /api/onboarding/preferences` | Parent JWT | `onboarding_wizard_remote_data_source.dart` | `PreferencesRequest/Response` | `OnboardingWizardRepository` | `OnboardingPreferencesPage` | **Wired** — accepts unsupported `push_notifications: true` (`STU19-GAP-03`) |
| `POST /api/hermes/admin/seed-topics` | Parent or SuperAdmin JWT | `onboarding_wizard_remote_data_source.dart` | `SeedResult` | `OnboardingWizardRepository` | Post-exam-select seeding | **Wired** |
| `GET /api/hermes/topics` | Student self / owning Parent | `mentor_remote_data_source.dart#getTopics` | `MentorTopicDto` | `MentorRepository` → `mentorControllerProvider` | `HermesMentorPage` drawer | **Partial:** sends ignored `?exam=` (`STU16-GAP-10`) |
| `GET /api/hermes/progress` | Student self / owning Parent | `mentor_remote_data_source.dart#getProgress` | `MentorProgressDto` | `MentorRepository` → `mentorControllerProvider` | `HermesMentorPage` drawer header | **Wired** (N+1 backend reads, `STU16-GAP-08`) |
| `GET /api/syllabus/coverage/{student_id}` (+ `/untested`, `/weak`, `/recommendations`, `/progress`, `/topic/{topic_id}`) | Student self / linked Parent | **None** | **None** | **None** | `STU-05` / `STU-11` | **Backend ready — Flutter missing** |
| `GET /api/v1/syllabi*` | `/api/v1` Firebase-ID-token auth in prod | **None** | — | — | — | **Do not use** without unifying `/api/v1` auth (`STU19-GAP-01`) |

### D.3 Student Dashboard, Daily Dose, Heatmap & Gamification (`STU-02`, `STU-08`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`child_home_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/hermes/today` | **Student only** | `getToday()` | `ChildTodayDto` (`examScope`, `daysUntilExam`, `chatTurnsToday`, `chatDailyCap`, `targets`, `lockedTopics`, `streakDays`, `xp`) | `ChildHomeRepository` → `todayProvider`, `childDashboardControllerProvider` | `ChildDashboardPage` | **Wired** — but `MentorController` doesn't reuse it for chat cap (`STU16-GAP-02`); null `days_until_exam` coerced to `0` risk (`STU-02`) |
| `GET /api/diagnostic-test/student/{student_id}` | Student self / linked Parent | `getStudentTests(studentId)` | `List<TestMetadata>` | `ChildHomeRepository`, `DiagnosticTestRepository` | `ChildDashboardPage`, `ChildTestsHubPage` | **Wired** |
| `GET /api/analytics/student/{student_id}` | Student self / linked Parent | `getStudentAnalytics(studentId)` | `List<AnalyticsReport>` / summary | `ChildHomeRepository`, `AnalyticsRepository` | `ChildDashboardPage`, `ChildResultsPage` | **Wired** (backend `offset >= limit` returns `[]` quirk, `STU-11`) |
| `GET /api/schedule/student/{student_id}` | Student self / linked Parent | `getActiveSchedule(studentId)` | `Schedule?` | `ChildHomeRepository` | `ChildDashboardPage` Today's Plan card | **Wired** |
| `GET /api/targets/daily-dose` | Student JWT | `getDailyDose()` | `DailyDoseDto` | `ChildHomeRepository` | `ChildDashboardPage` Daily Dose card | **Partial:** hardcoded `45` marks in UI (`STU-08`) |
| `POST /api/targets/daily-dose/submit` | Student JWT | `submitDailyDose(...)` | `DailyDoseResultDto` | `ChildHomeRepository` | Daily Dose runner | **Wired** |
| `GET /api/targets/heatmap?month=` | Student JWT | `getHeatmap(month)` | `MonthlyHeatmapDto` | `ChildHomeRepository` | `ChildDashboardPage` heatmap | **Wired** (backend seeds fake 14-day history for new users, `STU14-GAP-02`) |
| `GET /api/leaderboard/achievements` | Student JWT | `getAchievements()` | `LeaderboardLeaguesDto` | `ChildHomeRepository` | `ChildDashboardPage` league/badges | **Wired** |
| `POST /api/targets/update` | Student JWT | **None** | — | — | `STU-02` / `STU-08` daily goal | **Backend ready — Flutter missing** |
| `GET /api/hermes/gamification` | **Student only** | **None** | — | — | XP / streak / badges detail | **Backend ready — Flutter missing** (today endpoint supplies summary) |
| `GET /api/gamification/achievements`, `POST /api/gamification/achievements/claim/{id}`, `GET/POST /api/gamification/challenge/daily*`, `GET /api/gamification/challenge/leaderboard`, `GET /api/gamification/streak`, `GET /api/gamification/points/history` | Student JWT | **None** | — | — | `STU-02` / `STU-08` | **Backend ready — Flutter missing** (parallel gamification surface to `/api/leaderboard/achievements` & `/api/hermes/gamification` — verify before adopting to avoid duplicate state) |

### D.4 Study Materials (`STU-06`)

| Method & Endpoint | Auth / Gate | Dart DataSource | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/study-materials/resolve?...` | Student JWT | **None** (in `Android_App`; used by web `studyMaterialsApi.ts`) | — | — | `DayDetailPage` / Study Materials panel | **Backend ready — Flutter missing** |
| `GET /api/study-materials/material/{material_id}` | Student JWT | **None** | — | — | Material reader | **Backend ready — Flutter missing** |
| `GET /api/study-materials/progress` | Student JWT | **None** | — | — | Material completion map | **Backend ready — Flutter missing** |
| `POST /api/study-materials/progress` | Student JWT | **None** | — | — | Track view/complete | **Backend ready — Flutter missing** |
| `POST /api/study-materials/practice/{set_id}/submit` | Student JWT | **None** | — | — | Material practice check | **Backend ready — Flutter missing** |
| `GET /api/study-center/topics`, `/topics/{id}`, `/materials/{topic_id}`, `/mindmap/{topic_id}`, `/teach/{topic_id}`, `/progress/{student_id}`, `/journey/{student_id}`; `POST /materials/generate`, `/progress/start`, `/progress/complete` | Student JWT | **None** | — | — | Legacy/alternate Study Center | **Backend ready — unused by Flutter & web schedule panel; do not adopt without checking overlap with `/api/study-materials*` and `STU-05`/`06`** |

### D.5 PYQ Bank & NCERT (`STU-07`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`pyq_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/cpyqb/questions?...` | Student JWT | `getQuestions(...)` | `PyqQuestionDto`, `PyqListResponseDto` | `PyqRepository` → `pyqControllerProvider` | `PyqBankPage` (`/child/pyq`) | **Partial:** page-derived chapter/year chips; no pagination beyond 50 (`STU-07`) |
| `GET /api/cpyqb/exam/{exam_id}/subject/{subject_id}/chapter/{chapter_id}/topic/{topic_id}/questions` | Student JWT | **None** (uses flat `/questions` instead) | — | — | Hierarchical drill-down | **Backend ready — Flutter missing** |
| `GET /api/cpyqb/filter-metadata?exam=&subject=` | Student JWT | **None** | — | — | `PyqBankPage` filter sheet | **Backend ready — Flutter missing** (60s cache on web) |
| `GET /api/cpyqb/stats` | Student JWT | **None** | — | — | `PyqBankPage` accuracy/weak chapters | **Backend ready — Flutter missing** (`STU07-GAP-04`) |
| `POST /api/cpyqb/questions/{question_id}/report` | **Student only** | **None** | — | — | `ReportQuestionSheet` (`STU-20`) | **Backend ready — Flutter missing** (`STU07-GAP-04`); backend lacks enum/max_length/dedupe (`STU20-GAP-01/02`) |
| `POST /api/solving-modes/practice/start` | **Student only** | `submitPracticeAttempt(...)` | `PracticeAttemptResultDto` | `PyqRepository` → `pyqControllerProvider` | `PyqBankPage` workspace | **Wired** (auto-logs wrong answers to Error Notebook; `mistakeTag` not sent by Flutter) |
| `GET /api/neet/ncert/subject/{subject_id}/modules` | Student JWT | **None** | — | — | NCERT line-by-line tab | **Backend ready — Flutter missing** (`STU07-GAP-04`) |

### D.6 Custom Test Generator (CTG) & Homework (`STU-08`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`custom_test_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/custom-test/build/step1` | Student JWT | `getStep1()` | `CtgStep1Dto` | `CtgRepository` → `ctgControllerProvider` | `CtgStep1Page` | **Wired** |
| `POST /api/custom-test/build/step2` | Student JWT | `getStep2(...)` | `CtgStep2Dto` | `CtgRepository` → `ctgControllerProvider` | `CtgStep2Page` | **Wired** |
| `POST /api/custom-test/generate` | Student JWT | `generateTest(...)` | `CtgGeneratedTestDto` | `CtgRepository` → `ctgControllerProvider` | `CtgStep2Page` → `/child/tests/custom/runner` | **Wired** (no cross-device `GET /custom-test/{id}` for runner restore) |
| `POST /api/custom-test/submit` | Student JWT | `submitTest(...)` | `CtgSubmitResultDto` | `CtgRepository` → `ctgControllerProvider` | `CustomTestRunnerPage` | **Wired** (offline queue + idempotent retry; wrong answers → Error Notebook) |
| `GET /api/custom-test/analysis/{test_id}` | Student JWT | `getAnalysis(testId)` | `CtgAnalysisDto` | `CtgRepository` → `ctgControllerProvider` | `CustomTestReportCardPage` | **Wired** (heuristic topper labels, `STU-08`) |
| `GET /api/assignment/student/id/{identifier}` | Student JWT | `getAssignmentByCode(code)` | `AssignmentDto` | `CtgRepository` / Homework repo | `HomeworkJoinPage` | **Wired** |
| `POST /api/assignment/student/id/{identifier}/submit` | **Student only** | `submitAssignment(code, ...)` | `AssignmentSubmitResultDto` | Homework repo | Homework runner | **Wired** |
| `GET /api/assignment/student/id/{identifier}/analysis` | Creator / SuperAdmin / linked Parent | `parent_assignments_remote_data_source.dart` | `AssignmentAnalyticsDto` | Parent repo | `ClassroomAnalyticsPage` | **Parent/Admin view** (not for Student self unless creator) |

### D.7 Diagnostic Tests & CBT Taking (`STU-09`, `STU-10`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`diagnostic_test_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/diagnostic-test/student/{student_id}` | Student self / linked Parent | `child_home_remote_data_source.dart`, `exam_remote_data_source.dart` | `List<TestMetadata>` | `ChildHomeRepository` | `ChildDashboardPage`, `ChildTestsHubPage` | **Wired** |
| `GET /api/diagnostic-test/assigned` | Student JWT | **None** (uses `/student/{id}`) | — | — | Assigned tests | **Backend ready — Flutter missing** (redundant with `/student/{id}` — verify parity before switching) |
| `GET /api/diagnostic-test/{test_id}` | Student self / linked Parent | `getTest(testId)` | `DiagnosticTestDto` | `DiagnosticTestRepository` → `childTestRunnerControllerProvider` | `ChildTestRunnerPage` | **Partial / P0 SECURITY:** backend embeds **`correct_answer`** on every question (`STU-09` P0) — client must never read/log it; backend must strip it |
| `GET /api/diagnostic-test/{test_id}/metadata` | Student self / linked Parent | `getMetadata(testId)` | `TestMetadata` | `DiagnosticTestRepository` | `ChildTestInstructionsPage` | **Wired** |
| `GET /api/diagnostic-test/{test_id}/status` | Student self / linked Parent | `getStatus(testId)` | `TestStatusDto` | `DiagnosticTestRepository` | `ChildTestInstructionsPage`, `ChildSubmissionStatusPage` | **Wired** (fresh-device completed-test `ineligibleCompleted` bug, `STU-11`) |
| `POST /api/diagnostic-test/{test_id}/start` | Student self | `startTest(testId)` | `StartTestResponse` | `DiagnosticTestRepository` | `ChildTestInstructionsPage` → Runner | **Wired** (`generationDate + 1d` 24h-lock bug ignores `scheduledDate`, `STU-10`) |
| `POST /api/diagnostic-test/{test_id}/submit` | Student self | `submitTest(testId, answers)` | `SubmitTestResponse` | `DiagnosticTestRepository` | `ChildTestRunnerPage` | **Wired** (server-graded) |
| `GET /api/diagnostic-test/{test_id}/results` | Student self / linked Parent | `getResults(testId)` | `TestResultsDto` | `DiagnosticTestRepository` | Results / status | **Wired** |
| `POST /api/diagnostic-test/generate`, `/generate-async`, `GET /generation/status/{job_id}`, `POST /schedule`, `DELETE /{test_id}`, `PATCH /{test_id}/status` | Parent / SuperAdmin | `parent_monitoring` / schedule flow | — | Parent repos | Parent Test Scheduling | **Parent/Admin only** — never call from Student UI |

### D.8 Test Results & Analytics (`STU-11`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`analytics_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/analytics/generate` | Student self / linked Parent | `generateAnalytics(...)` | `AnalyticsReport` | `AnalyticsRepository` → `aiProcessingControllerProvider` | `AiProcessingStatusPage` | **Partial:** synchronous on backend despite `202 pending` (`STU-11`) |
| `GET /api/analytics/{analytics_id}` | Student self / linked Parent | `getAnalytics(analyticsId)` | `AnalyticsReport` | `AnalyticsRepository` → `childResultsProvider` | `ChildResultsPage` (`/child/results/detail/:analyticsId`) | **Wired** |
| `GET /api/analytics/student/{student_id}` | Student self / linked Parent | `getStudentHistory(studentId, {limit})` | `List<AnalyticsReport>` | `AnalyticsRepository` (also used by `ScheduleGenerateController`) | `ChildResultsPage`, Parent schedule generator | **Wired** (repo method exists, but no Student history-list UI route, `STU21-GAP-02`) |
| `GET /api/analytics/{analytics_id}/insights` | Student self / linked Parent | `getInsights(analyticsId)` | `AiInsightsDto` | `AnalyticsRepository` | `ChildResultsPage` AI Insights card | **Wired** |
| `GET /api/analytics/{analytics_id}/weak-topics` | Student self / linked Parent | `getWeakTopics(analyticsId)` | `List<WeakTopicDto>` | `AnalyticsRepository` | `ChildResultsPage` priority topics | **Wired** |
| `GET /api/analytics/test/{test_id}` | — | **None** | — | — | — | **Backend stub:** returns `403` / `[]` (`STU-11`) — do not use |

### D.9 AI Hub, Snap & Solve & Similar Questions (`STU-12`, `STU-13`)

| Method & Endpoint | Auth / Gate | Dart DataSource | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/ai-hub/vision/ocr` (multipart) | Any JWT (Free allowed); **requires `HERMES_MOCK=false` + `GOOGLE_API_KEY`** | `ai_hub_remote_data_source.dart#extractOcr` | `OcrResultDto` (drops `requestId`, `imageSha256`) | `AiHubRepository` → `aiHubControllerProvider` | `AiHubPage` Snap & Solve tab (`_SnapSolveTab`) | **Partial:** stale `editableText` on new pick (`STU13-GAP-01`), no HEIC/downscale (`STU13-GAP-02`), iOS plist crash (`GAP-05`) |
| `POST /api/ai-hub/chat/stream` (**SSE**) | Any JWT; `503` preflight if provider unconfigured | `ai_hub_remote_data_source.dart#streamExplanation` AND `mentor_remote_data_source.dart#streamDoubtSolution` | `SseEvent` → `DoubtSseChunkDto` | `AiHubRepository` / `MentorRemoteDataSource` | `AiHubPage` stream viewer, `HermesMentorPage` Doubt Solver tab | **Partial / P1:** `SseClient` drops `error` field → silent `done` (`STU12-GAP-01`); `exam='jee_main'` & `language='en'` hardcoded in AI Hub (`STU12-GAP-02`); stateless (no Firestore write) |
| `POST /api/ai-hub/qa/generate-similar-questions` | **Premium** (`ai_similar_questions`) | `pyq_remote_data_source.dart#generateSimilarQuestions` | `SimilarQuestionsDto` | `PyqRepository` → `pyqControllerProvider` | `PyqBankPage` Similar Questions | **Wired** — `403` for Free (needs Upgrade CTA → `/child/subscription`, `STU-18`) |

### D.10 Revision Flashcards, Smart Notebooks & Error Notebook (`STU-14`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`revision_remote_data_source.dart` unless noted) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/cards` | Student self / linked Parent | `getFlashcards(s, c)` | `RfcDeckDto`, `RfcCardDto` | `RevisionRepository` → `revisionControllerProvider` | `RevisionHubPage` Flashcards tab | **Partial:** saved `userMasteryLevel` ignored on reload; hardcoded chapters (`STU14-GAP-10`) |
| `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/card/{card_id}` | Student self / linked Parent | **None** | — | — | Single card detail | **Backend ready — Flutter missing** |
| `POST /api/rfc/mastery` | **Student only** | `markCardMastery(cardId, masteryLevel)` | `void` | `RevisionRepository` → `revisionControllerProvider` | `FlipFlashcard` Got It / Needs Revision | **Partial:** no rollback on failure (`STU08-GAP-02`); backend non-idempotent +5 pts (`STU14-GAP-04`) |
| `GET /api/notebook/smart` (raw list) | Student self / linked Parent | `getNotebooks()` | `List<SmartNotebookDto>` | `RevisionRepository` → `revisionControllerProvider` | `RevisionHubPage` Notebooks tab | **Partial:** invisible color dots (`STU14-GAP-06`); backend P0 shared-bucket leak (`STU14-GAP-01`) |
| `GET /api/notebook` (`{status, notebooks}` envelope) | Student self / linked Parent | `pyq_remote_data_source.dart` (line 137) | `SmartNotebookDto` | `PyqRepository` → `pyqControllerProvider` | `PyqBankPage` bookmark (saves to first notebook) | **Partial:** no notebook picker (`STU-07`) |
| `POST /api/notebook` (`201`) | **Student only** | `createNotebook(title, colorHex, subjectId)` | `SmartNotebookDto` | `RevisionRepository` → `revisionControllerProvider` | `_NotebooksTab` New Notebook dialog | **Partial:** silent errors & double-tap pop (`STU14-GAP-07`) |
| `PATCH /api/notebook/{notebook_id}` | **Student only** | **None** | — | — | Pin / Rename / Archive | **Backend ready — Flutter missing** (`STU14-GAP-08`) |
| `POST /api/notebook/question` | **Student only** | `pyq_remote_data_source.dart` (line 154) | `void` | `PyqRepository` | `PyqBankPage` bookmark | **Partial:** silent first-notebook fallback; no `RevisionRemoteDataSource` method (`STU14-GAP-08`) |
| `GET /api/notebook/{notebook_id}/questions` | Student self / linked Parent | `getNotebookQuestions(notebookId)` | `List<NotebookQuestionDto>` (drops `options`, `shift`, `addedAt`) | `RevisionRepository` → `revisionControllerProvider` | `NotebookQuestionsPage` | **Partial:** MCQ options not shown (`STU14-GAP-08`) |
| `GET /api/notebook/errors?status=&mistakeType=&subject=&page=&limit=` | Student self / linked Parent | `getErrors({status, mistakeType})` | `List<ErrorNotebookItemDto>` (drops `totalCount`, `page`) | `RevisionRepository` → `revisionControllerProvider` | `RevisionHubPage` Errors tab | **Partial:** hardcoded `unresolved`, stuck at first 20 (`STU14-GAP-09`) |
| `POST /api/notebook/errors/{error_id}/resolve` | **Student only** | `resolveError(errorId)` | `void` | `RevisionRepository` → `revisionControllerProvider` | `_ErrorCard` Mark Mastered | **Partial:** backend awards +10 pts on every replay (`STU14-GAP-04`); local-only re-attempt (`STU14-GAP-09`) |
| `DELETE /api/notebook/{id}`, `PATCH`/`DELETE /api/notebook/question` | — | — | — | — | — | **NOT IMPLEMENTED in backend** (`STU14-GAP-08`) |

### D.11 Personalized Study Plan / Schedule (`STU-15`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`schedule_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/schedule/generate` (`201`) | Student self / linked Parent (Flutter: **Parent token enforced**) | `generateSchedule(request, {authToken})` | `ScheduleRequest`, `Schedule` | `ParentScheduleRepository` → `scheduleGenerateControllerProvider` | `ScheduleGeneratePage` (`/parent/schedule/generate/:childId`) | **Partial:** 60s timeout vs event-loop blocking retries; `404` mislabeled backend down (`STU15-GAP-07/10`) |
| `GET /api/schedule/student/{student_id}?status_filter=active` | Student self / linked Parent | `getActiveSchedule(studentId, {statusFilter})` | `Schedule?` | `ScheduleRepositoryImpl` → `activeScheduleProvider` | `ChildSchedulePage`, `ParentScheduleViewerPage` | **Partial:** past-exam `500` (`STU15-GAP-04`); write-only offline cache (`STU15-GAP-10`) |
| `GET /api/schedule/student/{student_id}/history?limit=` | Student self / linked Parent (Flutter: **Parent token enforced**) | `getStudentHistory(studentId, {limit})` | `List<Schedule>` | `ScheduleRepositoryImpl` → `scheduleHistoryProvider` | `ScheduleHistoryPage` | **Partial:** Parent-only token in repo (`STU15-GAP-10`); past-exam dropped (`STU15-GAP-04`) |
| `GET /api/schedule/{schedule_id}` | Student self / linked Parent | `getSchedule(scheduleId)` | `Schedule` | `ScheduleRepositoryImpl` | `DayDetailPage` (GAP-033 refresh fallback) | **Wired** (past-exam `500` `STU15-GAP-04`) |
| `POST /api/schedule/{schedule_id}/regenerate` | Student self / linked Parent (Flutter: **Parent token enforced**) | `regenerateSchedule(scheduleId, request)` | `RegenerateRequest`, `Schedule` | `ParentScheduleRepository` | Parent schedule viewer | **Partial:** uncapped regeneration window (`STU15-GAP-07`) |
| `PUT /api/schedule/{schedule_id}` | Student self / linked Parent (Flutter: **Parent token enforced**) | `updateSchedule(scheduleId, request)` | `UpdateScheduleRequest`, `Schedule` | `ParentScheduleRepository` | Parent schedule settings | **Partial:** backend mass-assignment & no `paused` (`STU15-GAP-03`); no Flutter pause/delete UI |
| `DELETE /api/schedule/{schedule_id}` | Student self / linked Parent | **None** | — | — | Abandon schedule | **Backend ready — Flutter missing** |
| `POST /api/schedule/progress/update` | Student self / linked Parent (Flutter: **Child token enforced**) | `updateProgress(request)` | `ProgressUpdate` | `ChildScheduleRepository` → `DayCompletionSheet` | `DayDetailPage` / `DayCompletionSheet` | **Partial / P1:** backend `DayStatus.IN_PROGRESS` `500` on 1–99% (`STU15-GAP-01`); Flutter slider/status desync (`STU15-GAP-09`) |
| `GET /api/schedule/progress/{schedule_id}` | Student self / linked Parent | `getProgressSummary(scheduleId)` | `ProgressSummary` | `ScheduleRepositoryImpl` → `progressSummaryProvider` | `ScheduleProgressHeader` | **Partial:** recurring topic double-count & morning streak=0 (`STU15-GAP-08`) |
| `GET /api/schedule/progress/today?schedule_id=` | Student self / linked Parent | `getTodayEnrichment(scheduleId)` | `List<TodayTopicItem>` | `ScheduleRepositoryImpl` → `todayEnrichmentProvider` | `ChildSchedulePage` Today banner | **Wired** (non-blocking; empty after day 14) |

### D.12 Hermes AI Mentor, Sessions, Entitlements & Score Prediction (`STU-16`, `STU-17`)

| Method & Endpoint | Auth / Gate | Dart DataSource | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/hermes/chat` | **Student only** (Free 5/day, Premium 50/day) | `mentor_remote_data_source.dart#sendChat` | `MentorChatRequest`, `MentorChatResponseDto` (drops `mock`) | `MentorRepository` → `mentorControllerProvider` | `HermesMentorPage` Socratic Chat | **Partial:** hardcoded `dailyCap=50` (`STU16-GAP-02`); 11 vs 4 languages (`STU16-GAP-05`); `micro_topic_id` unused in backend prompt (`STU16-GAP-07`) |
| `GET /api/hermes/sessions` | Student self / owning Parent | **None** | — | — | Session history | **Backend ready — Flutter missing** (`STU16-GAP-06`) |
| `GET /api/hermes/sessions/{session_id}/messages` | Student self / owning Parent | **None** | — | — | Resume session | **Backend ready — Flutter missing** (`STU16-GAP-06`) |
| `POST /api/hermes/sessions/{session_id}/end` | Student self / owning Parent (should be Student-only) | **None** | — | — | End session & roll up memory | **Backend ready — Flutter missing** (`STU16-GAP-06`) |
| `POST /api/hermes/quiz/issue` | Student self / owning Parent (mutations should be Student-only) | `mentor_remote_data_source.dart#issueMasteryQuiz` | `MasteryQuizIssueResponseDto`, `MasteryQuizQuestionDto` | `MentorRepository` → `mentorControllerProvider` | `HermesMentorPage` Mastery Quiz | **Partial / P0:** backend samples random global questions due to SHA1 ID mismatch (`STU16-GAP-03`); no wall pre-check; no NAT input (`STU16-GAP-04`) |
| `POST /api/hermes/quiz/submit` | Student self / owning Parent | `mentor_remote_data_source.dart#submitMasteryQuiz` | `MasteryQuizSubmitResponseDto` (drops `details`, transition fields) | `MentorRepository` → `mentorControllerProvider` | `_QuizTab` | **Partial:** no retake button (`STU16-GAP-01`); stripped HTML instead of LaTeX (`STU16-GAP-04`) |
| ~~`POST /api/hermes/quiz/attempt`~~ | — | `mentor_remote_data_source.dart#submitQuizAttempt` (**still present!**) | `MentorQuizAttemptRequest`, `MentorQuizResultDto` | `MentorRepository` | Dead legacy path | **Deprecated call:** backend returns **`410 Gone`** (GAP-016) — remove Dart method |
| `GET /api/hermes/entitlements` | Student self / owning Parent | **None** | — | — | Paywall pre-check, Plan status | **Backend ready — Flutter missing** (`STU-16`, `STU-17`, `STU-18`) |
| `GET /api/hermes/score-prediction` | **Premium + Student only** | **None** | — | — | Dashboard / Exam Tools score card | **Backend ready — Flutter missing** (`STU17-GAP-07`) |
| `GET /api/hermes/summary/{child_id}` & `POST /api/hermes/summary/generate/{child_id}` | Student self / owning Parent + **Premium** (`hermes_daily_summary`) | `parent_monitoring_remote_data_source.dart` | `DailySummaryDto` | Parent monitoring repo | Parent Daily Briefings | **Parent-facing** (`PAR-08`); Premium `403` for Free |
| `POST /api/ai/tutor/ask`, `GET /api/ai/tutor/history/{student_id}`, `/recommend/*`, `/readiness/{student_id}`, `/analysis/mistakes/{student_id}` | Student JWT | **None** | — | — | Legacy AI features | **Backend ready — unused by Flutter/web mentor; do not adopt without checking overlap with Hermes (`STU-16`)** |

### D.13 Rank Predictor, College Cutoffs & OMR (`STU-17`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`tools_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `POST /api/ai-hub/rank/predict` | **Premium** (`ai_rank_prediction`) / SuperAdmin | `predictRank(...)` | `RankPredictionDto` (drops `rankMetric`, `state`, `referenceInstitutes`, `disclaimer`) | `ToolsRepository` → `toolsControllerProvider` | `ExamToolsPage` Rank Predictor tab | **Partial:** deterministic heuristic (not AI); `403` retry loop without Upgrade CTA (`STU17-GAP-03`); hardcoded `245`/`jee_main` (`STU17-GAP-06`) |
| `GET /api/ai-hub/colleges/cutoffs?exam=&category=&studentAir=&studentPercentile=&collegeId=` | **Free** (any JWT) | `getCutoffs({exam, category, studentAir})` | `List<CollegeCutoffDto>`, `BranchCutoffDto` | `ToolsRepository` → `toolsControllerProvider` | `ExamToolsPage` Cutoffs tab | **Partial:** null `isEligible` coerced to `false` & `cutoffForCategory` to `0` (`STU17-GAP-02`); no `studentPercentile`/`collegeId`/MHT-CET (`STU17-GAP-05`) |
| ~~`POST /api/ai-hub/omr/evaluate`~~ | — | `evaluateOmr(...)` (**still called on default tab!**) | `OmrResultDto` | `ToolsRepository` → `toolsControllerProvider` | `ExamToolsPage` OMR Grader tab (default) | **PHANTOM endpoint:** no Python implementation → always **`404`**; dummy prefill `'1:A, 2:C…'` (`STU17-GAP-01`) |

### D.14 Subscription & Razorpay Payments (`STU-18`)

| Method & Endpoint | Auth / Gate | Dart DataSource (`payment_remote_data_source.dart`) | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/payment/plans` | **Public** | `getPlans()` | `List<PaymentPlanDto>` | `PaymentRepository` → `paymentControllerProvider` | `SubscriptionPage` (`/parent/subscription` only!) | **Partial:** discount ignored in card price (`STU18-GAP-08`); no `/child/subscription` route (`STU18-GAP-01`) |
| `POST /api/payment/create-order` (`201`) | Own Student/Parent JWT | `createOrder({planId, parentId})` | `PaymentOrderDto` (**drops `key_id`!**) | `PaymentRepository` → `paymentControllerProvider` | `_PlanCard` Upgrade button | **Partial / P1:** `key_id` dropped → checkout fails without `--dart-define` (`STU18-GAP-02`) |
| `POST /api/payment/verify` | Own Student/Parent JWT (order owner) | `verifyPayment({orderId, paymentId, signature})` | `Map<String, dynamic>` (untyped) | `PaymentRepository` → `paymentControllerProvider` | `PaymentController.upgrade` | **Partial:** loses `order_id` on failure (`STU18-GAP-03`) |
| `GET /api/payment/subscription/{uid}` | Own Student/Parent JWT | **None** | — | — | Current Plan status card | **Backend ready — Flutter missing** (`STU18-GAP-03`) |
| `GET /api/payment/transactions/{uid}` | Own Student/Parent JWT | **None** | — | — | Payment History | **Backend ready — Flutter missing** (`STU18-GAP-03`) |
| `POST /api/payment/cancel/{uid}` | Own Student/Parent JWT | **None** | — | — | Cancel Renewal | **Backend ready — Flutter missing** (`STU18-GAP-03`); backend keeps `status=active` (`STU18-GAP-04`) |
| `POST /api/payment/reconcile/{order_id}` | Own Student/Parent JWT (order owner) | **None** | — | — | Recover interrupted payment | **Backend ready — Flutter missing** (`STU18-GAP-03`) |
| `POST /api/payment/webhook` | Razorpay HMAC (`X-Razorpay-Signature`) | N/A (server-to-server) | — | — | — | **Backend only** — never call from Flutter |

### D.15 Notifications & Help / Support (`STU-19`, `STU-20`)

| Method & Endpoint | Auth / Gate | Dart DataSource | DTO | Repository / Provider | Screen(s) | Status & Notes |
|---|---|---|---|---|---|---|
| `GET /api/v1/messages`, `POST /api/v1/messages/{id}/read` | `/api/v1` Firebase ID token in prod (**rejects app JWTs**) | **None** | — | — | Proposed Notification Center | **Do not wire as-is** — fix `STU19-GAP-01` auth & `STU19-GAP-02` producers first |
| `GET /api/parent/notifications/settings`, `PUT /api/parent/notifications/settings` | Parent self (`push_notifications=true` → `422`) | `parent_remote_data_source.dart` | `NotificationSettings` | `ParentRepository` | `ParentSettingsPage` | **Parent-only**; toggles never dispatched (`STU19-GAP-03`) |
| Student notification preferences / list | — | **None** | — | — | — | **NOT IMPLEMENTED in backend** (`STU19-GAP-05`) |
| `POST /api/cpyqb/questions/{id}/report` | **Student only** | **None** | — | — | Help → My Reports / PYQ Flag | **Backend ready — Flutter missing** (`STU-20`) |
| Support tickets / FAQs / My PYQ reports (`GET`) | — | **None** | — | — | `HelpAndSupportPage` | **NOT IMPLEMENTED in backend** (`STU20-GAP-04/05`) |

---

## E. Shared Endpoints Used by Multiple Screens / Modules

| Endpoint | Consumers in Flutter | Single-point-of-fix location |
|---|---|---|
| `GET /api/diagnostic-test/student/{student_id}` | `ChildHomeRemoteDataSource` (Dashboard), `ExamRemoteDataSource` (Parent scheduling) | Share one `DiagnosticTestRemoteDataSource.getStudentTests` DTO |
| `GET /api/analytics/student/{student_id}` | `ChildHomeRemoteDataSource` (Dashboard), `AnalyticsRemoteDataSource` (Results + `ScheduleGenerateController` prefetch) | `AnalyticsRemoteDataSource.getStudentHistory` |
| `GET /api/schedule/student/{student_id}` | `ChildHomeRemoteDataSource` (Dashboard Today's Plan), `ScheduleRemoteDataSource` (`activeScheduleProvider`) | `ScheduleRemoteDataSource.getActiveSchedule` |
| `GET /api/notebook` & `GET /api/notebook/smart` | `PyqRemoteDataSource` (bookmark target list), `RevisionRemoteDataSource` (Notebooks tab) | Unify on `/api/notebook/smart` in `RevisionRemoteDataSource` + shared Notebook Picker (`STU-14`) |
| `POST /api/ai-hub/chat/stream` | `AiHubRemoteDataSource` (`AiHubPage`), `MentorRemoteDataSource` (`HermesMentorPage` Doubt Solver) | Single `SseClient` fix (`STU12-GAP-01`) + remove duplicate Mentor SSE tab |
| `GET /api/hermes/topics` & `/progress` | `MentorController` (drawer), `ChildDashboardController` (Concept Wall banner / completion) | Shared `hermesProgressProvider` |
| `GET /api/payment/plans` | `SubscriptionPage` (Parent today, Student after `STU18-GAP-01`) | `PaymentRemoteDataSource.getPlans` |

---

## F. Screens → API Dependency Summary

| Screen (route) | Required APIs on entry | Mutations / streaming | Premium gate handling |
|---|---|---|---|
| `ChildLoginPage` (`/auth/login-child`) | — | `POST /api/auth/login/child` | — |
| `ChildDashboardPage` (`/child/dashboard`) | `/api/hermes/today`, `/api/diagnostic-test/student/{id}`, `/api/analytics/student/{id}`, `/api/schedule/student/{id}`, `/api/targets/daily-dose`, `/api/targets/heatmap`, `/api/leaderboard/achievements` | `POST /api/targets/daily-dose/submit`, `POST /api/auth/logout/child` | Score prediction card only if `hermes_score_prediction` (`STU17-GAP-07`) |
| `ChildTestsHubPage` & `ChildTestInstructionsPage` | `/api/diagnostic-test/student/{id}`, `/api/diagnostic-test/{id}/metadata`, `/status` | `POST /api/diagnostic-test/{id}/start` | — |
| `ChildTestRunnerPage` (`/child/tests/:testId/runner`) | `/api/diagnostic-test/{id}` (strip `correct_answer`!), local CBT store | `POST /api/diagnostic-test/{id}/submit` | — |
| `AiProcessingStatusPage` & `ChildResultsPage` | `/api/analytics/student/{id}`, `/api/analytics/{analyticsId}`, `/insights`, `/weak-topics` | `POST /api/analytics/generate` | — |
| `CtgStep1Page` / `CtgStep2Page` / `CustomTestRunnerPage` / `CustomTestReportCardPage` | `/api/custom-test/build/step1`, local saved test | `/build/step2`, `/generate`, `/submit`, `GET /analysis/{testId}` | — |
| `HomeworkJoinPage` | — | `GET /api/assignment/student/id/{code}`, `POST .../submit` | — |
| `PyqBankPage` (`/child/pyq`) | `/api/cpyqb/questions` (+ missing `/filter-metadata`, `/stats`) | `/api/solving-modes/practice/start`, `/api/notebook/question`, `POST /api/ai-hub/qa/generate-similar-questions`, (missing `/report`) | Similar Questions `403` → `/child/subscription` |
| `AiHubPage` (`/child/ai-hub`) | — | `POST /api/ai-hub/vision/ocr`, SSE `/api/ai-hub/chat/stream` | Free allowed |
| `RevisionHubPage` & `NotebookQuestionsPage` | `/api/rfc/.../cards`, `/api/notebook/smart`, `/api/notebook/errors`, `/api/notebook/{id}/questions` | `POST /api/rfc/mastery`, `POST /api/notebook`, `POST /api/notebook/errors/{id}/resolve` (+ missing `PATCH /notebook/{id}`) | Free allowed |
| `ChildSchedulePage` & `DayDetailPage` | `/api/schedule/student/{id}`, `/api/schedule/{id}`, `/api/schedule/progress/{id}`, `/progress/today` | `POST /api/schedule/progress/update` | Free allowed |
| `HermesMentorPage` (`/child/mentor`) | `/api/hermes/topics`, `/progress` (+ missing `/today` for real cap, `/sessions`) | `POST /api/hermes/chat`, `/quiz/issue`, `/quiz/submit` (+ missing `/sessions/{id}/end`) | `429` cap → `/child/subscription` |
| `ExamToolsPage` (`/child/tools`) | `/api/ai-hub/colleges/cutoffs` (Free) | `POST /api/ai-hub/rank/predict` (Premium); **remove** `/omr/evaluate` | Rank Predictor `403` → `/child/subscription` |
| `SubscriptionPage` (Parent today; add `/child/subscription`) | `/api/payment/plans` (+ missing `/subscription/{uid}`, `/transactions/{uid}`, `/hermes/entitlements`) | `/create-order` → Razorpay SDK → `/verify` (+ missing `/reconcile/{orderId}`, `/cancel/{uid}`) | Own Student/Parent account only |

---

## G. Database Collections Touched per API Group

| API group | Firestore collections read/written (via FastAPI Admin SDK) |
|---|---|
| Auth (`/api/auth/*`) | `parents`, `children`, `superadmins`, token revocation store |
| Onboarding / Profile / Exam | `children`, `parents/{id}/preferences/settings`, `exam_selections`, `hermes_meta`, `micro_topics` |
| Dashboard / Daily Dose / Heatmap | `hermes_usage`, `hermes_gamification`, `daily_goals`, `daily_activity`, `error_notebook`, `pyq_user_attempts` |
| PYQ / CTG / Homework | PYQ dataset (memory/JSON), `pyq_user_attempts`, `custom_tests`, `assignments`, `error_notebook`, `daily_activity` |
| Diagnostic Tests & Analytics | `diagnostic_tests`, `test_attempts` / submissions, `analytics_reports` (fallback `analytics`) |
| AI Hub / Snap & Solve | Stateless (`hermes_usage` metered for Similar Questions only) |
| Revision / Notebooks / Errors | `smart_notebooks`, `error_notebook`, `rfc_mastery`, `daily_activity` |
| Schedule | `schedules`, `schedules/{id}/progress`, `analytics_reports`, `children` |
| Hermes Mentor | `hermes_sessions`, `hermes_messages`, `hermes_memory`, `hermes_usage`, `micro_topics`, `micro_states/{uid}/topics`, `mastery_quiz_attempts`, `quiz_attempts` |
| Payments | `subscriptions`, `subscriptions/{uid}/history`, `transactions`, `webhook_events`, `plan_overrides` |
| Reports & Notifications | `pyq_reports`, `audit_events`, `messages` (v1, seed/call-history only), `communication_preferences` |

---

## H. Flutter Implementation Specification (No Code)

- **Unify remote data sources by domain (no duplicate endpoint wrappers):**
  - Consolidate duplicate student-test, analytics, schedule, notebook, and SSE calls into the canonical data sources listed in §E.
  - Every data source method returns typed DTOs via `ApiResult<T>` at the repository layer (`_guard` pattern in `RevisionRepositoryImpl` / `PaymentRepositoryImpl`).
- **DTO hygiene:**
  - Preserve backend nullability (`bool? isEligible`, `int? daysUntilExam`, `String? keyId`) — never coerce "unknown/absent" into `false`/`0`/`""`.
  - Include all fields needed for disclaimers, deep links, and state transitions (`disclaimer`, `mock`, `details`, `totalCount`, `requestId`).
  - Regenerate `*.g.dart` via `build_runner` after changing `@JsonSerializable` DTOs.
- **Auth & entitlement interceptors:**
  - Attach the active session's JWT automatically; never accept `student_id`/`parent_id` from UI text fields as authority.
  - Centralize `403` Premium handling: when `ApiError.httpStatus == 403` on a gated feature (`ai_rank_prediction`, `ai_similar_questions`, `hermes_daily_summary`, `hermes_score_prediction`), surface a `PremiumGate` state that routes to `/child/subscription` (Student) or `/parent/subscription` (Parent).
  - Centralize `401` → token refresh (`/api/auth/token/refresh/child`) → retry once → logout to `/auth/login-child`.
- **Remove dead/phantom calls:**
  - Delete `MentorRemoteDataSource.submitQuizAttempt` (`/api/hermes/quiz/attempt` → `410`).
  - Disable/remove `ToolsRemoteDataSource.evaluateOmr` (`/api/ai-hub/omr/evaluate` → `404`) until implemented on the backend.
  - Do not integrate `/api/v1/*` until `core/security` accepts platform JWTs (`STU19-GAP-01`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Fix shared SSE parser (`error`/`id`) and remove deprecated `/api/hermes/quiz/attempt` + phantom `/api/ai-hub/omr/evaluate` calls | Zero `410`/`404` calls and no swallowed SSE errors (`STU12-GAP-01`, `STU16-GAP-01`, `STU17-GAP-01`) | `STU-12`, `STU-16`, `STU-17` |
| 2 | Fix DTO nullability & missing fields (`PaymentOrderDto.keyId`, `BranchCutoffDto.isEligible/cutoffForCategory`, `RankPredictionDto.disclaimer/rankMetric/referenceInstitutes`, `MentorChatResponseDto.mock`, `MasteryQuizSubmitResponseDto.details`, schedule DTOs) | Lossless JSON parsing across all Student modules | Steps 1, `STU-18` |
| 3 | Consolidate duplicate data-source calls (student tests, analytics history, active schedule, notebooks) per §E | One canonical Dart method per endpoint | Step 2 |
| 4 | Add missing payment & entitlement methods (`/subscription/{uid}`, `/transactions/{uid}`, `/cancel/{uid}`, `/reconcile/{orderId}`, `/hermes/entitlements`) | Full billing & paywall support (`STU-18`) | Step 2 |
| 5 | Add missing Hermes methods (`/today` cap sync, `/sessions*`, `/score-prediction`) and fix quiz answer payload (MCQ + NAT) | Complete mentor & score-prediction parity (`STU-16`, `STU-17`) | Step 2 |
| 6 | Add missing PYQ & Revision methods (`/cpyqb/filter-metadata`, `/stats`, `/questions/{id}/report`, `/neet/ncert/...`, `PATCH /notebook/{id}`, Error Notebook pagination/status/subject) | Full content & revision parity (`STU-07`, `STU-14`, `STU-20`) | Step 2 |
| 7 | Add study-materials & syllabus-coverage mappings after confirming canonical surface (`/api/study-materials*` vs `/api/study-center*`) | No duplicate study-material stacks (`STU-05`, `STU-06`) | Owner/architecture confirmation |
| 8 | Add contract tests for every mapped endpoint (success, `401`, `403` Free/role, `404`, `422`, `429`, `503`, network failure) | All §J criteria pass | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Static audit of `Android_App/lib/features/**/data/datasources/` | **Dead-call check** | Zero calls to `/api/hermes/quiz/attempt` (`410`), `/api/ai-hub/omr/evaluate` (`404`), or `/api/analytics/test/{id}` (stub) |
| Every Student screen's repository call against staging backend | **Contract E2E** | All Wired endpoints return `2xx` with DTOs parsing without type/null exceptions |
| Free student calls Premium endpoints (`/rank/predict`, `/qa/generate-similar-questions`, `/hermes/score-prediction`, `/hermes/summary/*`) | **Entitlement** | `403` → branded Upgrade card → `/child/subscription` (never silent retry loop) |
| Parent JWT calls Student-only mutations (`/hermes/chat`, `/quiz/submit`, `/notebook`, `/notebook/errors/{id}/resolve`, `/cpyqb/questions/{id}/report`) | **RBAC** | `403` from backend; Flutter hides mutation controls in read-only mode |
| Student A passes Student B's ID in path/query (`/analytics/student/{B}`, `/schedule/student/{B}`, `/notebook/smart?studentId={B}`) | **Ownership** | `403 Forbidden`; no cross-student data parsed or cached |
| Null/absent optional fields (`days_until_exam: null`, `isEligible` absent, `studentAir` omitted, `key_id` present) | **DTO nullability** | Parsed faithfully (`null` stays `null`, `keyId` passed to Razorpay) — no `0`/`false` coercion bugs |
| Expired access token → auto refresh → retry | **Session resilience** | Single refresh call; original request retried once; persistent `401` logs out cleanly to `/auth/login-child` |
| Backend restart after writes (notebook, progress, payment, quiz) | **Persistence** | Re-fetch via mapped GET endpoints returns identical persisted state |
| Airplane mode / timeout on every repository method | **Network failure** | `ApiFailure` with user-safe message; no unhandled exceptions or fake success states |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU22-GAP-01 (P1 — Deprecated & phantom endpoints still wired in Flutter):**
   - **Evidence:** `mentor_remote_data_source.dart:88` calls `POST /api/hermes/quiz/attempt` (backend returns `410 Gone`, `hermes_router.py:253-256`); `tools_remote_data_source.dart:62` calls `POST /api/ai-hub/omr/evaluate` (no Python route exists → `404`).
   - **Impact:** Guaranteed runtime failures on reachable UI paths (`STU16`, `STU17`).
2. **STU22-GAP-02 (P1 — Lossy DTOs & null-coercion across features):**
   - **Evidence:** `PaymentOrderDto` drops `key_id` (`STU18-GAP-02`); `BranchCutoffDto` coerces missing `isEligible`/`cutoffForCategory` to `false`/`0` (`STU17-GAP-02`); `RankPredictionDto` drops `disclaimer`/`rankMetric`/`referenceInstitutes` (`STU17-GAP-05`); `MentorChatResponseDto` drops `mock` (`STU16-GAP-10`); `MasteryQuizSubmitResponseDto` drops `details`/transitions (`STU16-GAP-04`); `ErrorNotebookItemDto` list drops `totalCount` (`STU14-GAP-09`); schedule DTOs drop `start_date`/`time_spent`/`completion_notes` (`STU15-GAP-11`).
   - **Impact:** Paywalls break, unknown eligibility renders as "Out of Range", and required disclaimers/state transitions vanish.
3. **STU22-GAP-03 (P2 — Duplicate data-source wrappers for the same backend resources):**
   - **Evidence:** Student tests fetched in both `ChildHomeRemoteDataSource` and `ExamRemoteDataSource`; analytics history in both `ChildHomeRemoteDataSource` and `AnalyticsRemoteDataSource`; active schedule in both `ChildHomeRemoteDataSource` and `ScheduleRemoteDataSource`; notebooks in both `PyqRemoteDataSource` (`/api/notebook`) and `RevisionRemoteDataSource` (`/api/notebook/smart`); SSE stream in both `AiHubRemoteDataSource` and `MentorRemoteDataSource`.
   - **Impact:** Fixes (like SSE `error` parsing or schedule caching) must be applied in multiple places and drift apart.
4. **STU22-GAP-04 (P1 — Live backend endpoints with no Flutter mapping):**
   - **Evidence:** Payment status/history/cancel/reconcile (`STU18-GAP-03`); Hermes sessions/entitlements/score-prediction (`STU16-GAP-06`, `STU17-GAP-07`); PYQ filter-metadata/stats/report/NCERT (`STU07-GAP-04`); notebook `PATCH` & error pagination (`STU14-GAP-08/09`); study-materials & syllabus-coverage endpoints (`STU-05`, `STU-06`); student support/notifications (`STU-19`, `STU-20`).
   - **Impact:** Significant backend functionality is unreachable from the mobile app.
5. **STU22-GAP-05 (P0/P1 — Security & contract blockers on existing mappings):**
   - **Evidence:** `GET /api/diagnostic-test/{test_id}` exposes `correct_answer` (`diagnostic_test_models.py:384` — P0); `/api/v1/*` rejects app JWTs in production (`STU19-GAP-01`); `/api/onboarding/child/{id}` `PUT`/`DELETE` crash with `500` (`STU-03`); `/api/schedule/progress/update` crashes on partial completion (`STU15-GAP-01`); `/api/analytics/test/{id}` is a `403`/`[]` stub (`STU-11`).
   - **Impact:** Mobile implementation cannot be marked verified until these backend contracts are fixed.

### Recommendations (Not Confirmed Bugs)
- Maintain this file as the **living API contract index**: whenever a backend route or Dart DTO changes, update the corresponding row in §D and §E in the same PR.
- Choose **one** canonical surface per domain before wiring new Flutter code: `/api/hermes/*` + `/api/leaderboard/achievements` vs `/api/gamification/*`; `/api/study-materials/*` vs `/api/study-center/*`; `/api/ai-hub/*` + `/api/hermes/*` vs legacy `/api/ai/*`.
- Generate a CI check (or simple script) that greps Dart data sources for `/api/` paths and diffs them against FastAPI's `/openapi.json` to catch phantom or renamed endpoints automatically.
