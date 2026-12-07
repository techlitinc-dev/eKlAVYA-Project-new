# Implementation Plan (`plan.md`)
## eKlAVYA / Mentor AI — Multi-Platform Delivery (React Web ✅ | FastAPI Backend ✅ | Flutter Android Gap Completion)

> **Document Purpose:** Comprehensive architectural implementation plan derived from `kiro docs/requirements.md`, `kiro docs/design.md`, and `kiro docs/task.md`. This plan covers the full platform and details the execution strategy for the **remaining work: Flutter Android app gap completion (task.md Phases 9–19)**.
>
> **Stack reality check:** The Android app is **Flutter/Dart** (Riverpod + GoRouter + Dio), not Kotlin/Jetpack Compose. All Flutter work targets `Android_App/lib/`.

---

## 1. Scope & Current State

### 1.1. Platforms

| Platform | Location | Stack | State |
| :--- | :--- | :--- | :--- |
| **Web App** | `Frontend_Website/` | Vite + React 19 + TypeScript + Tailwind + Axios + KaTeX | ✅ Complete (all 10 journeys + SuperAdmin) |
| **Backend** | `Backend/` | FastAPI + Firestore + in-memory cache + Gemini 2.5 Flash | ✅ Complete (18 API domains) |
| **Flutter App** | `Android_App/` | Flutter 3.13 + Riverpod + GoRouter + Dio + flutter_secure_storage | ⚠️ Partial — J1/J2 basics only |

### 1.2. Flutter App — What Exists vs. What Is Missing

**Implemented feature modules** (`lib/features/`): `auth`, `parent`, `child`, `analytics`, `schedule`.

**Implemented journeys (partial):**
- J1 — Parent register/login, child profile creation (⚠️ no preferences or exam-select step)
- J2 — Child login + basic dashboard (scheduled tests + schedule only)
- Diagnostic test runner (CBT pattern exists — reusable for CTG in Phase 13)
- Study schedule, weekly reports, results/analytics viewing

**Missing entirely (the gap this plan closes):**

| Gap | Journeys | Flutter Phase |
| :--- | :--- | :--- |
| Onboarding wizard (preferences → child → exam select → seed topics) | J1 | Phase 9 |
| Dashboard daily habit loop (countdown, Concept Wall, Daily Dose, heatmap, leagues) | J2 | Phase 10 |
| Hermes AI Mentor (topic tree, Socratic chat, mastery quiz, SSE doubt solver) | J3 | Phase 11 |
| PYQ Bank + practice workspace (MCQ + NAT keypad, error logging, similar questions) | J4 | Phase 12 |
| Custom Test Generator + NTA CBT + homework join | J5 | Phase 13 |
| AI Hub (Snap & Solve OCR, SSE streaming solver, mode selector) | J6 | Phase 14 |
| Revision Hub (flashcards, smart notebooks, error notebook) | J7 | Phase 15 |
| Exam utilities (OMR grader, rank predictor, cutoff explorer) | J9 | Phase 16 |
| Parent monitoring + subscription + homework builder | J8/J10 | Phase 17 |
| Student bottom navigation + routing guards | Cross-cutting | Phase 18 |
| Documentation cleanup (stale Kotlin refs) | N/A | Phase 19 |

---

## 2. Target Architecture

```mermaid
flowchart TD
    subgraph Clients ["Client Applications"]
        WebApp["React Web App ✅<br/>(Frontend_Website/)"]
        FlutterApp["Flutter Android App ⚠️<br/>(Android_App/ — phases 9-17 build-out)"]
    end

    subgraph FastAPIBackend ["FastAPI Backend (Backend/main.py) ✅"]
        Middleware["CORS + RateLimitMiddleware<br/>+ JWT Auth & Role Resolver"]
        CoreRouters["Auth & Onboarding<br/>(/api/auth/*, /api/onboarding/*)"]
        HermesRouter["Hermes (/api/hermes/*)"]
        MarksRouter["MARKS (/api/cpyqb, /custom-test, /rfc,<br/>/notebook, /assignment, /targets, /leaderboard)"]
        SatheeRouter["SATHEE AI Hub (/api/ai-hub/*)<br/>OCR · SSE · Similar Qs · Rank · Cutoffs · OMR"]
    end

    subgraph StorageAndAI ["Persistence & Cognitive Engines"]
        Firestore[("Firestore + In-Memory Cache")]
        DataJSON[("Backend/data/*.json — PYQ, syllabus,<br/>colleges, flashcards")]
        Gemini["Gemini 2.5 Flash"]
        Razorpay["Razorpay"]
    end

    WebApp <-->|"REST JSON + SSE"| Middleware
    FlutterApp <-->|"REST JSON + SSE (Dio stream)"| Middleware
    Middleware --> CoreRouters & HermesRouter & MarksRouter & SatheeRouter
    CoreRouters --> Firestore
    HermesRouter --> Firestore & DataJSON & Gemini
    MarksRouter --> Firestore & DataJSON
    SatheeRouter --> Gemini & DataJSON
```

**Key point:** The backend already exposes every endpoint the Flutter app needs. No backend changes are required for Phases 9–19. The entire remaining program is Flutter client work against the existing API contract.

---

## 3. Flutter Architecture Blueprint (applies to every new feature)

Every feature module built in Phases 9–17 follows the existing **feature-first clean architecture** (`design.md` §3.2) and the **Riverpod controller pattern** (`design.md` §3.3):

```
lib/features/<feature>/
├── data/
│   ├── datasources/<feature>_remote_datasource.dart   # Dio calls only
│   ├── dto/*.dart                                      # json_serializable DTOs
│   └── repositories/<feature>_repository_impl.dart
├── domain/
│   ├── models/*.dart                                   # immutable domain models
│   └── repositories/<feature>_repository.dart          # interface
└── presentation/
    ├── controllers/<feature>_controller.dart           # StateNotifier<FeatureState>
    ├── providers/*.dart                                # Riverpod wiring
    ├── pages/*.dart                                    # ConsumerStatefulWidget
    └── widgets/*.dart                                  # Feature-private widgets
```

**Conventions every phase must follow:**
1. Network access only through `dioProvider` (`lib/core/network/api_client.dart`) — never instantiate `Dio` directly; Bearer token + 401 refresh are handled by the interceptor.
2. Return values wrapped in `ApiResult<T>` (`lib/core/network/api_result.dart`); controllers map `ApiError` → user-facing state via `ApiErrorMapper`.
3. All UI built from `lib/core/design_system/components/` glass primitives (`GlassCard`, `GlassButton`, `GlassChip`, `StatusPill`, `GlassBottomSheet`, `SkeletonLoader`, `EmptyState`, `ErrorState`) and `EklavyaSpacing`/`EklavyaColors` tokens — no ad-hoc colors or raw Material widgets for feature screens.
4. State classes immutable with `copyWith`; loading/error fields per data slice (`isLoadingX`, `xError`).
5. Parallel fetches via `Future.wait([...])` (NFR-7) — never sequential `await`s for independent dashboard hydration calls.

---

## 4. Phase-by-Phase Execution Plan

### Phase 9 — Parent Onboarding Wizard Completion (J1 gap)

**Goal:** Register → preferences → child profile → exam select → topic seeding, replacing the current register-straight-to-dashboard flow.

1. Create `lib/features/onboarding/` skeleton (data/domain/presentation).
2. `OnboardingRemoteDataSource`: `POST /api/onboarding/preferences`, `GET /api/onboarding/exams/available`, `POST /api/onboarding/exam/select`, `POST /api/hermes/admin/seed-topics`.
3. `OnboardingController` (`StateNotifier<OnboardingState>`): step index, parentId, childId, selected language, notification opt-in, selected exam, target date, subject weightages.
4. `OnboardingPreferencesPage`: 11-language `GlassChip` grid + notification toggle → posts preferences → navigates to `ChildProfileCreatePage`.
5. Reuse existing `ChildProfileCreatePage`; on success navigate to `OnboardingExamSelectPage` (pass childId).
6. `OnboardingExamSelectPage`: exam cards from `GET /api/onboarding/exams/available`, target-date picker, subject weightage sliders → `POST /api/onboarding/exam/select` → `POST /api/hermes/admin/seed-topics` → `/parent/dashboard`.
7. `AppRoutes`: add `onboardingPreferences`, `onboardingExamSelect`; register `GoRoute`s; redirect parent login/register success into the wizard.

**Acceptance:** Fresh parent registration completes all 3 steps; syllabus micro-topics seeded (verifiable via `GET /api/hermes/topics` with parent token).

### Phase 10 — Student Dashboard Daily Habit Loop (J2 gap)

**Goal:** Full dashboard hydration matching the web `StudentDashboard.tsx`.

1. Extend `ChildDashboardController.loadDashboard()` to `Future.wait` over: existing tests/schedule calls + `GET /api/hermes/today` + `GET /api/targets/heatmap?month=YYYY-MM` + `GET /api/leaderboard/achievements` + `GET /api/targets/daily-dose`.
2. State additions: `countdownDays`, `conceptWallActive/Topic`, `dailyChatCap`, `heatmapCells`, `league`, `dailyDoseQuestions`.
3. Widgets (all in `child/presentation/widgets/`):
   - **Exam Countdown Card** — large days-remaining numeral + target exam label.
   - **Concept Wall Banner** — amber `GlassCard`, locked topic name, CTA → `/child/mentor` (route lands in Phase 11; guard the navigation until then).
   - **Daily Dose Sprint** — `GlassBottomSheet`, 3-minute timer, 5 MCQ cards, `POST /api/targets/daily-dose/submit`, points earned screen.
   - **Heatmap** — 7-column grid, 5 intensity levels from heatmap tokens; tap → `GlassDialog` with date + solved count.
   - **League Card** — tier badge, rank, XP via `StatusPill` + `GlassCard`.
4. Restructure `ChildDashboardPage`: Countdown → Wall banner (conditional) → Daily Dose CTA → Heatmap → League → existing tests → existing schedule.

**Acceptance:** Dashboard renders all 5 new widgets with real API data; all fetches parallel (single `Future.wait`).

### Phase 11 — Hermes AI Mentor (J3, new `mentor` module)

**Goal:** Full Socratic mentor parity with web `/student/mentor`.

1. **Dependency:** add `flutter_math_fork: ^0.7.2` to `pubspec.yaml`; build `lib/core/design_system/components/latex_renderer.dart` (tokenise `$...$`/`$$...$$`, alternate `Text`/`Math.tex` in a `Wrap`). This component is reused by Phases 12, 13, 15.
2. `MentorRemoteDataSource`: `GET /api/hermes/topics`, `GET /api/hermes/progress`, `POST /api/hermes/chat`, `POST /api/hermes/quiz/attempt`; SSE via `ResponseType.stream` for `POST /api/ai-hub/chat/stream` (parser per `design.md` §3.6).
3. `MentorController` + `MentorState`: topic list with state map, selected topic, chat messages, language (11 codes), turn count remaining, wall flag, quiz sheet visibility, SSE stage/text.
4. `HermesMentorPage`:
   - Drawer: micro-topic tree grouped by subject/chapter, `StatusPill` per state (grey/blue/green/amber).
   - Top bar: language selector (`GlassChip` row or `DropdownButton`).
   - Conditional Concept Wall banner.
   - Chat: bubble `ListView`, assistant bubbles via `LatexRenderer`, remaining-turns indicator.
   - Input bar: `GlassTextField` + send → `POST /api/hermes/chat { message, micro_topic_id, language }`.
   - "Verify Mastery" → quiz `GlassBottomSheet` (5–10 MCQs) → `POST /api/hermes/quiz/attempt` → state-transition result badge.
   - SSE doubt-solver panel: stage steps `analyzing → reasoning → solution`, live delta buffer rendered with `LatexRenderer`, ends on `[DONE]`.
5. Route `childMentor = '/child/mentor'` + registration (final wiring into bottom nav in Phase 18).

**Acceptance:** Full chat loop in two languages; quiz attempt transitions topic state; SSE stream renders staged LaTeX end-to-end against live backend.

### Phase 12 — Chapter-wise PYQ Bank (J4, new `pyq` module)

1. `PYQRemoteDataSource`: `GET /api/cpyqb/questions` (examId, subjectId, chapterId, year, type, zone, status), `POST /api/solving-modes/practice/start`, `POST /api/ai-hub/qa/generate-similar-questions`, `POST /api/notebook/question`.
2. `PYQController`: filter chips state, question list cache (60 s TTL per NFR-7), selected question, attempt result, similar-questions sheet.
3. `PYQBankPage`: horizontal `GlassChip` filter bar (Exam/Subject/Chapter/Year/Type/Zone/Status); `ListView` of question summary cards with year/shift/attempt-status badges.
4. `PYQSolvePage` (push route): statement via `LatexRenderer`; MCQ → 4 labelled option cards; NAT → **Virtual Numeric Keypad** widget (0–9, `.`, `−`, backspace); submit → result card (+4 green / −1 red) with expandable step-by-step solution.
5. Wrong answer → "Logged to Error Notebook" `StatusPill` + errorId; "Practice 3 Similar Questions" → `GlassBottomSheet` with AI-generated isomorphic questions.
6. Bookmark action → `POST /api/notebook/question` → success snackbar.
7. Route `childPyq = '/child/pyq'` + registration.

### Phase 13 — Custom Test Generator & NTA CBT (J5, new `custom_test` module)

1. `CustomTestRemoteDataSource`: `GET /api/custom-test/build/step1`, `POST /api/custom-test/build/step2`, `POST /api/custom-test/generate`, `POST /api/custom-test/submit`, `GET /api/custom-test/analysis/{testId}`; homework: `GET /api/assignment/student/id/{code}`, `POST /api/assignment/student/id/{code}/submit`.
2. `CTGController`: wizard step, exam, subjects, chapter allocations, duration (30–180 min).
3. `CTGStep1Page`: exam cards + subject multi-select → step 2. `CTGStep2Page`: per-chapter question-count fields + duration selector → generate.
4. `CustomTestRunnerPage`: extend the proven `TestSessionController`/`ChildTestRunnerPage` diagnostic pattern — full NTA palette (Not Visited / Unattempted / Answered / Marked for Review), `Save & Next`, `Mark for Review & Next`, `Clear Response`, live countdown, per-question `timeTaken`. **Offline-first per NFR-2:** persist full payload to `SharedPreferences` (`active_test_<testId>`) before countdown; debounced (<50 ms) state writes; on `DioExceptionType.connectionError` queue `pending_submission_<testId>` and auto-retry on reconnect.
5. `CustomTestReportCardPage`: score, accuracy, percentile, subject bars (`CustomPaint`), top-3 weak topics, per-question solution review.
6. `HomeworkJoinPage`: 6-char code input → fetch → runner with assignment payload → submit → rank card.
7. Routes: `childCtgStep1`, `childCtgStep2`, `childCustomRunner`, `childCustomReport`, `childHomeworkJoin`.

### Phase 14 — AI Hub: Snap & Solve + SSE Doubt Solver (J6, new `ai_hub` module)

1. **Dependency:** add `image_picker: ^1.1.2` (camera + gallery, Android).
2. `AIHubRemoteDataSource`: multipart `POST /api/ai-hub/vision/ocr`; Dio-stream `POST /api/ai-hub/chat/stream` (shared SSE parser with mentor — extract to `lib/core/network/sse_client.dart`).
3. `AIHubController` + state: image file, OCR result (latexText, subject), editable text, mode (`socratic`/`step_by_step`), stream stage (`analyzing`/`reasoning`/`solution`/`done`), delta buffer.
4. `AIHubPage` with two tabs:
   - **Snap & Solve**: take-photo / gallery buttons, image preview, extract → editable OCR text + subject badge, mode chips ("Socratic Hint" / "Step-by-Step"), "Get Explanation" → stream.
   - **Text Doubt**: plain text entry, same mode selector + stream.
5. `SseStreamViewer` widget: 3 stage progress steps with icons, live delta text via `LatexRenderer`, "Done" indicator on `[DONE]`.
6. Route `childAiHub = '/child/ai-hub'`.

### Phase 15 — Revision Hub: Flashcards & Notebooks (J7, new `revision` module)

1. `RevisionRemoteDataSource`: `GET /api/rfc/subject/{s}/chapter/{c}/cards`, `POST /api/rfc/mastery`, `GET /api/notebook/smart`, `POST /api/notebook`, `GET /api/notebook/{id}/questions`, `GET /api/notebook/errors`, `POST /api/notebook/errors/{id}/resolve`.
2. `RevisionHubPage` tab host — **Flashcards / Smart Notebooks / Error Notebook**.
3. Flashcards: subject+chapter selectors → `PageView` of flip cards (`AnimationController` + `Transform`, 3D flip); front prompt, back formula via `LatexRenderer`; "Got It" / "Needs Revision" → `POST /api/rfc/mastery`.
4. Smart Notebooks: notebook list; new-notebook `GlassDialog` (title + colour); `NotebookQuestionsPage` with bookmarked questions via `LatexRenderer`.
5. Error Notebook: `GET /api/notebook/errors?status=unresolved`; mistake-type filter chips; inline re-attempt workspace; "Mark Mastered" → resolve → "+10 pts" `StatusPill`.
6. Route `childRevision = '/child/revision'`.

### Phase 16 — Exam Utilities (J9, new `tools` module)

1. `ToolsRemoteDataSource`: multipart `POST /api/ai-hub/omr/evaluate`, `POST /api/ai-hub/rank/predict`, `GET /api/ai-hub/colleges/cutoffs`.
2. `ExamToolsPage` with three sections:
   - **OMR Grader**: upload via `image_picker`, template chips (JEE/NEET), evaluate → detected answers + net marks; "Use These Marks" pre-fills predictor.
   - **Rank Predictor**: exam, raw marks, max marks, category, shift difficulty → percentile/AIR/category rank card + 2-year trend (`CustomPaint`).
   - **Cutoff Explorer**: auto-pipe predicted AIR → eligibility list with green "Eligible" / grey "Out of Range" `StatusPill`.
3. Route `childTools = '/child/tools'`.

### Phase 17 — Parent Portal Enhancements (J8/J10 gaps)

1. `GET /api/hermes/parent/overview?child_id={cid}` in `ParentDashboardController`; **Attention Flags UI** — per-flag (`concept_wall_active`, `streak_at_risk`, `inactive_48h`) high-priority `GlassCard` with icon, message, action button.
2. **Daily Summary**: "Generate Today's Summary" → `POST /api/hermes/summary/generate/{cid}` → `GET /api/hermes/summary/{cid}?audience=parent` → rendered in `GlassCard` (parent's preferred language).
3. New `payment` module: `GET /api/payment/plans`, `POST /api/payment/create-order`, `POST /api/payment/verify`; **Dependency:** `razorpay_flutter: ^1.3.7`. `SubscriptionPage`: plan comparison cards, Razorpay checkout, verify → premium confirmation.
4. **Homework Builder** (`HomeworkBuilderPage`): PYQ browser (reuse Phase 12 datasource), question checkboxes, due-date picker, time-limit slider → `POST /api/assignment/teacher/create` → join-code card with copy + share.
5. **Classroom Analytics** (`ClassroomAnalyticsPage`): `GET /api/assignment/student/id/{code}/analysis` → class average, leaderboard, question error-rate cards.
6. Routes: `parentSubscription`, `parentHomeworkBuilder`, `parentClassroomAnalytics` + dashboard links.

### Phase 18 — Student Bottom Navigation & Routing Wiring

1. Add all route constants (Phases 11–17) to `AppRoutes` (`routes.dart`) and register `GoRoute`s in `app_router.dart` with correct `pathParameters`.
2. `ChildShellPage` + `ShellRoute`: 5-tab `NavigationBar` — Dashboard / Mentor / PYQ / Tests / More (Revision, AI Hub, Tools).
3. Child session redirect guards: unauthenticated `/child/*` → `/auth/login-child`; authenticated child at `/auth/login-child` → `/child/dashboard`; parent-token session blocked from `/child/*` and vice versa (client-side mirror of server-side role isolation, NFR-1).
4. Verify deep links: test runner, results detail, submission status, schedule remain reachable inside the shell.

### Phase 19 — Documentation Cleanup

1. `userflow.md` line 4: "Kotlin / Jetpack Compose" → "Flutter / Dart".
2. `screenflow.md`: all Kotlin references → Flutter/GoRouter; annotate legacy Activity names with Flutter page equivalents.
3. Confirm internal links in `design.md` / `requirements.md` resolve.
4. `Android_App/README.md`: Flutter stack, feature-first layout, dependency list.

---

## 5. Cross-Cutting Engineering Requirements

| Concern | Requirement | Where |
| :--- | :--- | :--- |
| **LaTeX** (NFR-3) | `flutter_math_fork` `LatexRenderer` shared component; all question/chat/solution text rendered through it | Phase 11, reused 12/13/15 |
| **SSE** (NFR-4) | Single chunked-stream parser in `core/network/`; stage machine `analyzing→reasoning→solution`; graceful `[DONE]` | Phases 11, 14 |
| **Offline CBT** (NFR-2) | Payload persisted pre-countdown; palette mutations <5 ms in-memory, <50 ms debounced write; submission retry queue | Phase 13 |
| **Parallel fetch** (NFR-7) | `Future.wait` for all dashboard hydration; 60 s PYQ cache | Phases 10, 12 |
| **Role isolation** (NFR-1) | Server 403 is authoritative; GoRouter redirect mirrors it client-side | Phases 17, 18 |
| **i18n** (NFR-6) | 11 language codes on all Hermes/summary calls; parent summary defaults to onboarding preference | Phases 9, 11, 17 |
| **Design system** | Glass primitives + tokens only; honest EmptyState/ErrorState everywhere | All phases |
| **Dependencies** | Add once in the earliest phase needing them: `flutter_math_fork` (P11), `image_picker` (P14), `razorpay_flutter` (P17) | — |

---

## 6. Verification Strategy

1. **Per phase:** `flutter analyze` clean; `flutter test` (existing suite + new controller tests with `mocktail`-mocked repositories); widget smoke tests for each new page.
2. **Integration:** backend on `:8000` + app against `10.0.2.2:8000` (emulator); exercise real endpoints — no mocked data for acceptance.
3. **End-of-program (Phase 18/19 gate):**
   - Full student journey: login → dashboard widgets → mentor chat + quiz → PYQ solve + error logged → CTG build → CBT offline-safe run → report card → flashcards → error resolve → rank predictor.
   - Full parent journey: register → onboarding → flags → daily summary → homework create + join code → analytics → subscription page.
   - `flutter build apk` succeeds; `flutter test` green.
4. Existing web/backend behaviour must not regress — no backend file changes in this program; web untouched.

---

## 7. Risks & Mitigations

| Risk | Mitigation |
| :--- | :--- |
| SSE chunk splitting mid-`data:` line | Buffer carry-over parser (keep last incomplete line) — `design.md` §3.6 |
| Razorpay Flutter SDK build friction | Isolate behind `PaymentRemoteDataSource`; verify on real device early in Phase 17 |
| `flutter_math_fork` version conflict with Flutter 3.13 | Pin `^0.7.2`; fall back to `katex_flutter` if resolution fails |
| CBT state loss on process death | NFR-2 persistence pattern already proven in diagnostic runner — reuse, don't reinvent |
| Large PYQ lists jank | `ListView.builder`, pagination via query params, 60 s cache |
| Phase 10 Concept Wall CTA → route not yet existing (Phase 11) | Soft-guard navigation; final wiring lands in Phase 18 |

---

## 8. Completed Work (for traceability — task.md Phases 1–8)

- **Backend & data:** `Backend/data/pyq_and_colleges.json` enrichment; `superadmin_router.py` (`/api/superadmin/*`); demo seeding; registered in `main.py`.
- **React web app:** full design system, auth/onboarding, student portal (dashboard, mentor, PYQ, CBT, revision, tools), parent portal (dashboard, reports, assignments, billing), SuperAdmin portal; verified live on `:3000` + `:8000`.
