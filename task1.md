# Engineering Checklist (`task1.md`)
## eKlAVYA / Mentor AI — Flutter Android App Gap Completion (Phases 9–19)

> **HISTORICAL CHECKLIST (Flutter planning snapshot):** Checked boxes reflect planned/implemented code at the time of writing, not current device or release sign-off. See [`GAP.md`](GAP.md) for verified statuses.

> **Granular, file-level checklist for the remaining Flutter program.** Derived from `kiro docs/task.md` (Phases 9–19), `kiro docs/requirements.md`, and `kiro docs/design.md`. Phases 1–8 (backend + React web) are complete — see `task.md`.
>
> Every task follows the conventions in `plan.md` §3: feature-first architecture, `dioProvider`, `ApiResult<T>`, glass design system, immutable state with `copyWith`, `Future.wait` for parallel fetches.

---

## Phase 9 — Parent Onboarding Wizard Completion

- [x] **9.1** Scaffold `lib/features/onboarding/` (data/domain/presentation) — `OnboardingWizardRemoteDataSource`, repository interface + impl, DTOs (hand-written JSON, no codegen step)
- [x] **9.2** `OnboardingPreferencesPage` — language GlassChips (en/hi/mr per backend contract) + notification toggles + teaching-involvement chips → `POST /api/onboarding/preferences?parent_id=` → navigates to child profile creation
- [x] **9.3** `ChildProfileCreatePage` wired into the sequence via `?next=onboarding_exam`: after the credentials-reveal step it routes to exam selection with `child_id` (standalone entry still goes to dashboard)
- [x] **9.4** `OnboardingExamSelectPage` — exam chips from `GET /api/onboarding/exams/available`, backend date chips + `showDatePicker`, subject weightage sliders (100% validation, 5% steps, PCB 25/25/50 / PCM 35/30/35) → `POST /api/onboarding/exam/select?parent_id=&child_id=`
- [x] **9.5** `POST /api/hermes/admin/seed-topics` after exam-select success; partial-failure surfaced honestly (selection kept, seed error shown)
- [x] **9.6** Routes `onboarding_preferences` / `onboarding_exam_select` in `routes.dart` + registered in `app_router.dart` (parent-protected by the existing `/parent/*` guard)
- [x] **9.7** `ParentRegisterPage` success handler: auto-login via `SessionRepository.loginWithEmail` (register issues no token) → `OnboardingPreferencesPage`; falls back to email-verification route on login failure
- [x] **9.8** `OnboardingController` (`StateNotifier<OnboardingState>`) — step, parentId (from session), childId, language, notifications, involvement, exams, selected exam/date, weightages, submit flags, errors
- [x] **9.9** Tests: `test/features/onboarding/` — weight-distribution unit tests, controller state-machine tests, page render tests with mocked repositories + fake session

## Phase 10 — Student Dashboard Full Feature Set (J2)

- [x] **10.1** `loadDashboard()` extended: single `Future.wait` over tests, analytics, schedule + `GET /api/hermes/today` + `GET /api/targets/daily-dose` + `GET /api/targets/heatmap?month=YYYY-MM` + `GET /api/leaderboard/achievements`; state stores countdown, wall topic, chat cap, dose, heatmap, league with per-slice errors
- [x] **10.2** Exam Countdown Card — large numeric days-remaining, exam label from `exam_scope`, turns-left line, "Exam Tomorrow!" variant + amber urgency styling
- [x] **10.3** Concept Wall Alert Banner — amber GlassCard with locked topic name, resolves via `/child/mentor` (placeholder route registered; Phase 11 replaces it)
- [x] **10.4** Daily Dose Sprint — CTA card (points badge) + `showGlassBottomSheet` with 3-minute countdown timer, one-question pager (MCQ option cards / NAT text field), `POST /api/targets/daily-dose/submit` with typed responses, points-earned completion state; heatmap/today/league refreshed after submit
- [x] **10.5** Activity Heatmap — 7-column GridView, 5 intensity levels from `solvedCount` vs `dailyTargetQuestions`, tap cell → GlassDialog (date + solved count)
- [x] **10.6** Weekly League Card — tier icon (Bronze→Master), rank/competitors/weekly XP stats, XP-to-next-league line, top-5 rankers with self-highlight
- [x] **10.7** Page layout restructured: Countdown → Wall banner (conditional) → Daily Dose → Heatmap → League → tests → schedule
- [x] **10.8** All 7 dashboard fetches parallel in one `Future.wait` (NFR-7)
- [x] **10.9** Tests: mock repository extended with 5 new endpoints; habit-loop widget test (all five widgets render) + dose-submit controller test (typed responses posted, result stored)

## Phase 11 — Hermes AI Mentor (J3)

- [x] **11.1** `lib/features/mentor/` module — DTOs (hand-written JSON), datasource, repository interface + impl, controller, providers, page
- [x] **11.2** `MentorRemoteDataSource` — `GET /api/hermes/topics` (flat list, tolerant of `data` nesting), `GET /api/hermes/progress`, `POST /api/hermes/chat` (`micro_topic_id`/`session_id`/`language` per contract), `POST /api/hermes/quiz/attempt` (`score_pct`); SSE via `ResponseType.stream` with carry-over line buffer and `[DONE]` termination (design.md §3.6)
- [x] **11.3** `MentorController` + `MentorState` — topics, selected node, 11-language selector, chat history + session continuity + turn counter, wall flag, SSE stage/buffer/streaming, quiz score/result
- [x] **11.4** `HermesMentorPage` — Drawer topic tree grouped by subject with StatusPill (grey/blue/green/amber), top-bar language dropdown (11 codes), persistent amber Concept Wall banner, chat bubbles via LatexRenderer with turns-remaining pill, input bar posting the contract payload
- [x] **11.5** `flutter_math_fork ^0.7.2` added; shared `LatexRenderer` in `core/design_system/components/latex_renderer.dart` — `$$` display then `$` inline tokenization, alternating Text/Math.tex in a Wrap, error-fallback to plain text; Phase 10 dose sprint upgraded to use it
- [x] **11.6** Mastery Quiz tab — self-assessment slider (no quiz-questions endpoint exists; score_pct → `quiz/attempt`), result card with state transition, consecutive pass/fail counts, wall-lock badge, topic-tree refresh after submit
- [x] **11.7** SSE Doubt Solver tab — prompt field, staged progress badges (analyzing→reasoning→solution with active/check states), live LaTeX delta buffer, [DONE] indicator, stop control, error state
- [x] **11.8** `nameChildMentor` / `childMentor = '/child/mentor'` registered; placeholder replaced with the real page
- [x] **11.9** Mentor tab lands with Phase 18 bottom navigation
- [x] **11.10** Tests — tokenizer units, controller (topics/chat session+turns/chat failure/quiz post+result), page renders (chat tab, wall banner, language dropdown) + quiz-submit badge flow

## Phase 12 — Chapter-wise PYQ Bank (J4)

- [x] **12.1** `lib/features/pyq/` module — DTOs (hand-written JSON), datasource, repository interface + impl, controller, providers, page
- [x] **12.2** `PyqRemoteDataSource` — `GET /api/cpyqb/questions` via typed `PyqQuery` (examId/subjectId/chapterId/qType/revisionZone/years/offset/limit), `POST /api/solving-modes/practice/start`, `POST /api/ai-hub/qa/generate-similar-questions`, plus notebook list + `POST /api/notebook/question` for bookmarking
- [x] **12.3** `PyqController` — filter state, question list with totalCount, selected question + answer, attempt result, similar questions, bookmark message; chapter/year chip options derived dynamically from the loaded list
- [x] **12.4** `PYQBankPage` — horizontal scrollable GlassChip filter rows (exam/subject/type/zone + dynamic chapter/year), question tiles with year/shift badge, LaTeX preview, and attempt-status pills (WRONG/DONE)
- [x] **12.5** MCQ Practice Workspace — statement + 4 labelled option cards (highlight on tap) via LatexRenderer; server grading; green (+4 pts) / red (−1 marks, correct key) result card with step-by-step solution
- [x] **12.6** NAT Virtual Numeric Keypad — 4×3 grid (digits, '.', '−', backspace, clear) feeding a read-only display; parsed numeric submitted as `numericalAnswer`
- [x] **12.7** Wrong answer → amber "Logged to Error Notebook (errorId)" StatusPill + "Practice 3 Similar Questions" → twin questions in a GlassBottomSheet (question + answer + explanation via LatexRenderer)
- [x] **12.8** Bookmark action → first smart notebook via `POST /api/notebook/question`; result surfaced as a snackbar
- [x] **12.9** Route `childPyq = '/child/pyq'` registered in app_router
- [x] **12.10** "PYQ" tab lands with Phase 18 bottom navigation
- [x] **12.11** Tests — controller (list+derivations, MCQ key submission, NAT numeric parsing, bookmark target) + page renders (filters/list) + workspace grading flow (wrong answer → error pill → similar CTA)

## Phase 13 — Custom Test Generator & NTA CBT (J5)

- [x] **13.1** `lib/features/custom_test/` module — DTOs, datasource, repository, controller, providers, 5 pages, CbtLocalStore
- [x] **13.2** `CustomTestRemoteDataSource` — step1/step2/generate/submit/analysis + homework fetch/submit (7 endpoints, contracts verified live)
- [x] **13.3** `CtgController` — wizard step/exam/subjects/chapters/allocations/duration/difficulty; runner palette/answers/timer; report; homework
- [x] **13.4** `CtgStep1Page` — exam chips from step1, subject multi-select with available-question counts, Next → step2 POST → push step2 page
- [x] **13.5** `CtgStep2Page` — per-chapter allocation sliders (0..min(available,20)), duration chips from `suggestedTimeDurations`, difficulty chips, Generate → persist + runner
- [x] **13.6** `CustomTestRunnerPage` — full NTA palette (Not Visited/Unattempted/Answered/Marked for Review) with color legend, Save & Next / Mark for Review & Next / Clear Response, live countdown with auto-submit at 0, per-question time tracking; NFR-2 offline-first: payload persisted to SharedPreferences before countdown, palette state debounce-written (50ms), submission queued on failure and cleared on success; deep-link restore from local store
- [x] **13.7** `CustomTestReportCardPage` — score/accuracy/percentile headline, topper + class-average comparison bars, subject breakdown with GlassProgress, top-3 weak topics, per-question review cards with LaTeX solutions
- [x] **13.8** `HomeworkJoinPage` — 6-char code input (validated), assignment fetch, inline MCQ/NAT attempt, submit → rank card (score / class rank #N of M / time)
- [x] **13.9** Routes `childCtgStep1/2`, `childCustomRunner` (+testId query), `childCustomReport`, `childHomeworkJoin` registered
- [x] **13.10** Tests — wizard (step1 defaults, step2 post+allocations, generate+runner start), NTA palette state machine (save&next/mark/clear), typed submit + analysis, offline queue persistence, homework join/submit/reject

## Phase 14 — AI Hub: Snap & Solve & SSE Doubt Solver (J6)

- [x] **14.1** `lib/features/ai_hub/` module — gateway, DTO, datasource, repository, controller, providers, page
- [x] **14.2** `image_picker ^1.1.2` added; CAMERA permission declared in AndroidManifest
- [x] **14.3** Shared `core/network/sse_client.dart` (chunked parser, carry-over buffer, [DONE]) — mentor datasource refactored to delegate to it; `AiHubRemoteDataSource` adds multipart OCR (FormData + MultipartFile) + SSE via the shared client
- [x] **14.4** `AiHubController` — active tab, image path, OCR state (result/error/editable text/subject), mode, stream status machine (idle/analyzing/reasoning/solution/done/error), buffer; injectable `ImagePickerGateway` for testability
- [x] **14.5** `AiHubPage` — two tabs (Snap & Solve: camera/gallery buttons, image preview with error fallback, Extract Text, confidence/subject/equations badges, editable OCR field; Text Doubt: direct entry); shared mode chips (Socratic Hint / Step-by-Step) + Get Explanation trigger
- [x] **14.6** `SseStreamViewer` — 3 staged steps with active/check icons, live LaTeX buffer, [DONE] indicator, stop control, error state
- [x] **14.7** Route `childAiHub = '/child/ai-hub'` registered
- [x] **14.8** "AI Hub" tab lands with Phase 18 navigation
- [x] **14.9** Tests — SSE parser units (split-line carry-over, malformed-event tolerance, [DONE] termination via a fake HttpClientAdapter), controller (pick, OCR success/failure, staged stream accumulation, mode wire values), page renders (tabs, camera/gallery, mode selector)

## Phase 15 — Revision Hub: Flashcards & Notebooks (J7)

- [x] **15.1** `lib/features/revision/` module — DTOs, datasource, repository, controller, providers, hub page + notebook questions page
- [x] **15.2** `RevisionRemoteDataSource` — all 7 endpoints: rfc cards, rfc mastery (`masteryLevel` wire values), notebook/smart (raw list), notebook create (`{title, colorHex, subjectId?}`), notebook questions, errors (`status`/`mistakeType` query params), error resolve
- [x] **15.3** `RevisionHubPage` — segmented tab host: Flashcards / Notebooks / Errors
- [x] **15.4** Flashcards tab — subject + chapter GlassChip rows, deck stats, PageView of `FlipFlashcard` (AnimationController + Matrix4 rotateY 3D flip, front prompt / back LaTeX formula + key takeaways), Got It / Needs Revision posting `POST /api/rfc/mastery`
- [x] **15.5** Notebooks tab — list with color dot + count + pinned badge, custom create dialog (title + 5-colour palette) → `POST /api/notebook`, tap → `NotebookQuestionsPage` (`/child/revision/notebook?notebookId=&title=`) rendering bookmarked questions with LatexRenderer + student notes
- [x] **15.6** Errors tab — mistake-type filter chips (toggle + refetch), error cards (question via LatexRenderer, your-answer vs correct-key, attempt count), inline re-attempt panel (answer check + solution reveal), "+10 pts — Mark Mastered" resolving and removing the card with a success banner
- [x] **15.7** Routes `childRevision` + `childRevisionNotebook` registered
- [x] **15.8** "Revision" tab lands with Phase 18 navigation
- [x] **15.9** Tests — controller (initial loads, deck failure, mastery wire values, create+refresh, open notebook, resolve removes card, filter toggle) + page renders (tabs, deck stats, error badge/resolve, notebook list)

## Phase 16 — Exam Utilities: Rank Predictor, Cutoffs & OMR Grader (J9)

- [x] **16.1** `lib/features/tools/` module — DTOs, datasource, repository, controller, providers, page
- [x] **16.2** `ToolsRemoteDataSource` — multipart OMR (`omrImage`/`templateId`/`scannedAnswersJson`), rank predict (`rawMarks`/`maxMarks`/`category`/`shiftDifficulty`), cutoffs (`exam`/`category`/`studentAir`)
- [x] **16.3** `ExamToolsPage` — segmented tab host: OMR Grader / Rank Predictor / Cutoffs
- [x] **16.4** OMR tab — template chips (3 backend templates), sheet photo upload via shared ImagePickerGateway, detected-pairs field → `scannedAnswersJson` builder, result card (score, attempted, correct/wrong, confidence), "Use These Marks in Rank Predictor" pipes marks + switches tab
- [x] **16.5** Predictor tab — exam chips with max-marks presets, raw/max fields, category chips (General/OBC-NCL/EWS/SC/ST), shift-difficulty chips, result card (percentile/AIR/category rank + AIR band + confidence), 2-year `TrendBarChart` (CustomPaint, no fl_chart), eligible-institute list
- [x] **16.6** Cutoffs tab — institute filter chips, auto-loads with predicted AIR after prediction, college cards with branch rows + green Eligible / grey Out of Range pills + NIRF badge
- [x] **16.7** Route `childTools = '/child/tools'` registered
- [x] **16.8** "Tools" tab lands with Phase 18 navigation
- [x] **16.9** Tests — parser unit (braced JSON object), OMR post + pipe-to-predictor, predict post + auto-cutoff AIR, predict failure, page renders (tabs, predictor result + trend + colleges, cutoff eligibility pills)

## Phase 17 — Parent Monitoring Enhancements & Subscription (J8/J10)

- [x] **17.1** `ParentDashboardController` loads `GET /api/hermes/parent/overview` (new `ParentMonitoringRemoteDataSource`) and stores `attentionFlags` + `lockedTopics`; summary prefetch is non-fatal
- [x] **17.2** Attention Flags UI — per-flag high-priority GlassCard (amber/red border, icon, message): concept_wall_active (with locked topic name), streak_at_risk, inactive_48h + safe default
- [x] **17.3** Daily Summary section — "Generate Today's Summary" → `POST /api/hermes/summary/generate/{cid}` then `GET /api/hermes/summary/{cid}?audience=parent`; renders text + date + language pill in the parent's preferred language
- [x] **17.4** `lib/features/payment/` — `PaymentRemoteDataSource` (plans raw list, create-order `{plan_id, parent_id?}`, verify `{order_id, payment_id, signature}`)
- [x] **17.5** `SubscriptionPage` — plans comparison grid (price badges, feature lists, BEST VALUE pill); full checkout pipeline via injectable `RazorpayGateway` (razorpay_flutter ^1.3.7→1.4.7): create-order → checkout → verify → premium unlocked; demo-mode failures surfaced honestly
- [x] **17.6** `HomeworkBuilderPage` — PYQ browser (shared PyqRepository) with selection checkboxes, subject filter, due-date picker, time-limit slider, `POST /api/assignment/teacher/create` → prominent join-code card with one-tap copy + share text + analytics deep link
- [x] **17.7** `ClassroomAnalyticsPage` — code input (or `?code=` deep link) → `GET /api/assignment/student/id/{code}/analysis`: class-average bar, ranked leaderboard, question-level error-rate cards with severity pills
- [x] **17.8** Routes `parentSubscription`, `parentHomeworkBuilder`, `parentClassroomAnalytics` registered (parent-protected)
- [x] **17.9** Parent dashboard app bar gains Homework Builder + Subscription actions
- [x] **17.10** Tests — payment controller (plans load, free-plan guard, success→verify→unlock, demo failure honesty, verify failure) + page renders (3 plans/prices/features, unlock confirmation)

## Phase 18 — Student Bottom Navigation & Routing Wiring

- [x] **18.1** All child route constants registered across Phases 11–16 (`nameChildMentor/Pyq/CtgStep1/2/CustomRunner/CustomReport/HomeworkJoin/AiHub/Revision/Tools` + paths)
- [x] **18.2** All GoRoutes registered with query/path parameter extraction
- [x] **18.3** `ChildShellPage` — Material 3 `NavigationBar` with Dashboard / Mentor / PYQ / Tests + "More" (modal sheet: Revision Hub, AI Hub, Exam Tools, Join Homework, Study Schedule); `/child/tests` placeholder replaced with a real `ChildTestsHubPage` (assigned diagnostics + CTG + homework entries)
- [x] **18.4** `ShellRoute` nests all child routes so the bottom nav persists; fullscreen exam runners (diagnostic + custom CBT) deliberately stay outside the shell to preserve exam focus
- [x] **18.5** Child redirect guards via pure `resolveChildRedirect()`: unauthenticated `/child/*` → child login; authenticated child at login → dashboard; role-isolated (an active parent session cannot enter `/child/*`)
- [x] **18.6** Deep-link compatibility verified — test instructions/runner/submission/results/schedule routes remain registered and reachable; shell test taps through to a More destination
- [x] **18.7** Tests — tab-resolution units (primary/sub-route/More mapping), guard units (all four cases), shell widget tests (5 destinations render, tab navigation, More sheet + tap-through)

## Phase 19 — Documentation Cleanup

- [x] **19.1** `userflow.md` header: "Kotlin / Jetpack Compose Android Application" → "Flutter / Dart Android Application"
- [x] **19.2** `screenflow.md` header → "Flutter / Dart + Riverpod"; Navigation Architecture table Android column → "Android Application (Flutter + GoRouter)"; entry/shell/exam-mode/bottom-sheet rows updated to the real Flutter mechanisms (GoRouter guards, ChildShellPage, fullscreen runners, glass bottom sheets)
- [x] **19.3** `screenflow.md` §1.1 added: authoritative legacy-Kotlin-Activity → Flutter-page mapping table (22 entries covering every Activity name in the screen inventory, incl. `OnBoardingAuthActivity`→onboarding wizard pages, `CustomTestQuestionActivity`→`CustomTestRunnerPage`, `HermesChatActivity`→`HermesMentorPage`)
- [x] **19.4** Internal links audited in `kiro docs/design.md` + `kiro docs/requirements.md` (16 slash-paths + 141 basenames resolved); one genuine broken reference fixed — `lib/core/network/api_client.dart` → `dio_provider.dart` (+ `auth_interceptor.dart` / `sse_client.dart` in the tree). Remaining "unresolved" tokens are directory mentions and a MIME type, not links
- [x] **19.5** `Android_App/README.md` rewritten — Flutter stack table with versions, feature-first `lib/` layout, per-feature module map (Phases 9–17), navigation model (parent guards + student shell), and develop/test commands

## Program-Wide Definition of Done

- [ ] `flutter analyze` — zero issues
- [ ] `flutter test` — green (existing + new controller/widget tests)
- [ ] `flutter build apk` — succeeds
- [ ] Student E2E against live backend (`:8000`): login → dashboard widgets → mentor chat + quiz → PYQ solve + error logged → CTG → CBT run → report → flashcards → error resolve → rank predictor
- [ ] Parent E2E: register → onboarding wizard → flags → daily summary → homework create → classroom analytics → subscription page
- [ ] No regressions: backend untouched (`git status` on `Backend/` clean); web untouched
