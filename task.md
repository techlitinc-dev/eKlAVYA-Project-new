# Task Breakdown & Checklist (`task.md`)
## eKlAVYA / Mentor AI — Complete React Website, Real Data, SuperAdmin & Flutter Student Portal

> **HISTORICAL CHECKLIST (Phases 1–8 planning snapshot):** Retained for implementation history. For current gap statuses, security fixes, and reproducible test/browser evidence, see [`GAP.md`](GAP.md).

> **Stack reality check:** The Android app is **Flutter/Dart** (Riverpod + GoRouter + Dio), not Kotlin/Jetpack Compose. All Flutter tasks below target `Android_App/lib/`.

---

## Completed Phases (1–8)

- [x] **Phase 1: Documentation & Planning**
  - [x] Write comprehensive architectural implementation plan in `plan.md`
  - [x] Write granular engineering checklist in `task.md`

- [x] **Phase 2: Backend Real Data Enrichment & SuperAdmin API (`Backend/`)**
  - [x] Enrich `Backend/data/pyq_and_colleges.json` with comprehensive JEE Main, JEE Advanced, and NEET-UG PYQs (Physics, Chemistry, Mathematics, Biology; MCQ & NAT), NCERT modules, and IIT/NIT/AIIMS college cutoffs
  - [x] Create `Backend/routers/superadmin_router.py` exposing `/api/superadmin/*` endpoints:
    - [x] `POST /api/superadmin/login` (SuperAdmin authentication)
    - [x] `GET /api/superadmin/overview` (Live platform telemetry, counts, revenue, active Concept Walls)
    - [x] `GET /api/superadmin/users`, `POST /api/superadmin/demo-session`, `POST /api/superadmin/users/action`
    - [x] `GET /api/superadmin/questions`, `POST /api/superadmin/questions`, `PUT /api/superadmin/questions/{question_id}`, `DELETE /api/superadmin/questions/{question_id}` (Live PYQ CRUD persisted to disk & memory)
    - [x] `GET /api/superadmin/flashcards`, `POST /api/superadmin/flashcards`, `DELETE /api/superadmin/flashcards/{card_id}` (Live RFC Flashcard CRUD)
    - [x] `GET /api/superadmin/colleges`, `PUT /api/superadmin/colleges/{college_id}` (College cutoff management)
    - [x] `GET /api/superadmin/assessments` (Platform-wide assessment monitoring)
    - [x] `GET /api/superadmin/system-config` & `PUT /api/superadmin/system-config` (AI mentor turn caps, mastery threshold, audit logs)
  - [x] Add resilient fallback / demo seeding in Hermes & Marks services so Student, Parent, and SuperAdmin flows work seamlessly with real data out-of-the-box
  - [x] Register `superadmin_router` and update CORS in `Backend/main.py`

- [x] **Phase 3: React Web Application Setup & Shared Components (`Frontend_Website/`)**
  - [x] Initialize React 19 + TypeScript + Vite + Tailwind CSS project in `Frontend_Website/` (configured on port `3000`)
  - [x] Install dependencies (`axios`, `lucide-react`, `katex`, `react-router-dom`)
  - [x] Build `LatexRenderer` component (`src/components/LatexRenderer.tsx`) for inline `$...$` and block `$$...$$` math + HTML rendering
  - [x] Build API client (`src/lib/api.ts`) & SSE stream reader (`src/lib/sse.ts`)
  - [x] Build `AuthContext` (`src/context/AuthContext.tsx`) supporting Student, Parent, and SuperAdmin sessions + 1-click Demo Role Switcher

- [x] **Phase 4: Public Landing, Authentication & 3-Step Onboarding**
  - [x] Build Interactive Landing Page (`/`) with live platform stats, feature showcase, and 1-click Demo Launchers (Student / Parent / SuperAdmin)
  - [x] Build Parent Login & Registration (`/login`, `/register`) wired to `/api/auth/login/email` and `/api/auth/register/simple`
  - [x] Build 3-Step Parent Onboarding Wizard (`/onboarding`) wired to `/api/onboarding/preferences`, `/api/onboarding/child`, `/api/onboarding/exams/available`, and `/api/onboarding/exam/select`
  - [x] Build Student Login (`/login`) wired to `/api/auth/login/child`

- [x] **Phase 5: Student Portal (`/student/*`)**
  - [x] **Home Dashboard (`/student/dashboard`)**: Exam countdown, Concept Wall alert banner, Daily Dose 5-Q Sprint modal, GitHub-style Monthly Heatmap, Daily Goal editor, Weekly League standings, Badges & AI Score Prediction
  - [x] **Hermes 1-to-1 Socratic AI Mentor (`/student/mentor`)**: Syllabus Micro-Topic state tree (`UNTOUCHED`, `LEARNING`, `MASTERED`, `WALL`), 11-language selector, Socratic Chat (`/api/hermes/chat`), Multi-Stage SSE Streaming Doubt Solver (`/api/ai-hub/chat/stream`), Snap & Solve Vision OCR (`/api/ai-hub/vision/ocr`), and Topic Mastery Quiz (`/api/hermes/quiz/attempt`)
  - [x] **Chapter-wise PYQ Bank & NEET NCERT Hub (`/student/pyq`)**: Multi-facet filter bar, NEET NCERT Line-by-Line modules tab, MCQ & Virtual Numeric Keypad (NAT) problem solver, Bookmark to Smart Notebook modal, and "Generate 3 Similar Questions" modal (`/api/ai-hub/qa/generate-similar-questions`)
  - [x] **Tests, Custom Test Generator & Fullscreen NTA CBT Interface (`/student/tests` & `/student/exam/:testId`)**: 2-Step CTG Wizard, Fullscreen NTA CBT Exam screen with 4-state palette & timer, Diagnostic Report Card & Topper Comparison (`/api/custom-test/analysis/{testId}`), and Homework Assignment code joiner (`/api/assignment/student/id/{code}`)
  - [x] **Revision Hub — Flashcards & Notebooks (`/student/revision`)**: 3D Flip Revision Flash Cards (`/api/rfc/*`), Custom Color-Coded Smart Notebooks (`/api/notebook/*`), and Automated Error Notebook (`/api/notebook/errors`)
  - [x] **Exam Utilities (`/student/tools`)**: AI Rank & Percentile Predictor (`/api/ai-hub/rank/predict`), IIT/NIT/AIIMS Cutoff Explorer (`/api/ai-hub/colleges/cutoffs`), and Physical OMR Sheet Grader (`/api/ai-hub/omr/evaluate`)

- [x] **Phase 6: Parent Portal (`/parent/*`)**
  - [x] **Parent Command Center (`/parent/dashboard`)**: 7-day child overview, attention flags, syllabus mastery breakdown
  - [x] **Bilingual Daily & Weekly Reports (`/parent/reports`)**: Localized daily summary generator & voice reader (`/api/hermes/summary/*`) and 7-day weekly report (`/api/hermes/parent/weekly`)
  - [x] **Homework Assignment Builder & Classroom Analytics (`/parent/assignments`)**: PYQ picker, 6-char `joinCode` generator (`/api/assignment/teacher/create`), and classroom leaderboard & question error rate analytics (`/api/assignment/student/id/{code}/analysis`)
  - [x] **Subscription & Billing (`/parent/billing`)**: Subscription plans comparison (`/api/payment/plans`), Razorpay order checkout (`/api/payment/create-order`), and payment verification (`/api/payment/verify`)

- [x] **Phase 7: SuperAdmin Portal (`/superadmin/*` & `Super_Admin/`)**
  - [x] **Executive Overview**: Live KPIs, user/content counts, active Concept Walls, subscription metrics, and 1-click Demo Seed trigger
  - [x] **User & Role Administration**: Inspect/search Parents & Students, unlock/trigger Concept Walls, toggle Premium status, award XP, reset chat caps
  - [x] **PYQ Question Bank CMS**: Live CRUD table + form with KaTeX preview to add/edit/delete JEE & NEET PYQ questions
  - [x] **Flashcards & College Cutoffs CMS**: Add/delete RFC formula cards and edit IIT/NIT/AIIMS branch cutoffs
  - [x] **AI & Syllabus Governance**: Adjust daily AI turn caps & mastery thresholds, inspect SOUL prompt, and view audit logs
  - [x] Populate `Super_Admin/` directory with direct portal documentation

- [x] **Phase 8: Live Server Startup & End-to-End Verification**
  - [x] Start FastAPI backend on port `8000` and verify all endpoints including `/api/superadmin/*`
  - [x] Build & start React frontend on port `3000` and verify zero TypeScript/build errors
  - [x] Run end-to-end verification across Student, Parent, and SuperAdmin workflows

---

## Pending Phases (9–19) — Flutter App Gap Completion

---

- [ ] **Phase 9: Flutter App — Parent Onboarding Wizard Completion**

  The existing Flutter parent register flow (`ParentRegisterPage`) drops straight into `ParentDashboardPage` without collecting language preferences or exam selection. This phase wires the full 3-step onboarding sequence.

  - [ ] **9.1** Create `lib/features/onboarding/` feature directory with `data/`, `domain/`, and `presentation/` layers
  - [ ] **9.2** Build `OnboardingPreferencesPage` — language picker (11 options rendered as `GlassChip` rows) + notification toggle, posts to `POST /api/onboarding/preferences?parent_id={id}`; on success, navigates to child profile creation
  - [ ] **9.3** Wire `ChildProfileCreatePage` (already exists) into the onboarding sequence: on successful child creation, navigate to exam selection
  - [ ] **9.4** Build `OnboardingExamSelectPage` — calls `GET /api/onboarding/exams/available` to load exam options, renders exam cards (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`), date picker for target exam date, subject weightage sliders; posts to `POST /api/onboarding/exam/select?parent_id={pid}&child_id={cid}`
  - [ ] **9.5** On exam selection success, call `POST /api/hermes/admin/seed-topics` to seed micro-topics for the selected exam
  - [ ] **9.6** Add `onboarding_preferences` and `onboarding_exam_select` route constants to `AppRoutes` (`routes.dart`) and register in `app_router.dart`
  - [ ] **9.7** Update `ParentRegisterPage` success handler: navigate to `OnboardingPreferencesPage` instead of `ParentDashboardPage`
  - [ ] **9.8** Build `OnboardingController` (Riverpod `StateNotifier`) managing the multi-step onboarding state (current step, parent ID, child ID, selected exam)

---

- [ ] **Phase 10: Flutter App — Student Dashboard Full Feature Set (Journey 2)**

  The existing `ChildDashboardPage` only shows the student's scheduled diagnostic tests and study schedule. This phase adds the full daily habit loop widgets described in Journey 2.

  - [ ] **10.1** Add `GET /api/hermes/today` call to `ChildDashboardController.loadDashboard()` using `Future.wait` alongside existing calls; store `countdown`, `conceptWallActive`, `conceptWallTopic`, and `dailyChatCap` in `ChildDashboardState`
  - [ ] **10.2** Build **Exam Countdown Card** widget — large numeric days-remaining display with target exam label; pull from `today` response; show "Exam in X days" or "Exam Tomorrow!" variant
  - [ ] **10.3** Build **Concept Wall Alert Banner** — amber `GlassCard` shown when `conceptWallActive == true`; displays locked topic name; `GlassButton` navigates to Hermes Mentor (`/child/mentor`) once Phase 11 route exists
  - [ ] **10.4** Call `GET /api/targets/daily-dose?examId={examId}` and store 5 questions in state; build **Daily Dose Sprint Modal** — `GlassBottomSheet` containing a 3-minute countdown timer, one question at a time with MCQ option cards, submit button posting `POST /api/targets/daily-dose/submit`; show points earned on completion
  - [ ] **10.5** Call `GET /api/targets/heatmap?month=YYYY-MM` on dashboard load; build **Activity Heatmap Widget** — a 7-column `GridView` of coloured cells (5 intensity levels using `EklavyaColors` heatmap tokens); tapping a cell shows the date and questions solved count in a `GlassDialog`
  - [ ] **10.6** Call `GET /api/leaderboard/achievements` on dashboard load; build **Weekly League Card** — displays league tier badge icon (Bronze/Silver/Gold/Platinum/Diamond/Master), current rank, and XP total using `StatusPill` and `GlassCard`
  - [ ] **10.7** Restructure `ChildDashboardPage` layout: Countdown card → Concept Wall banner (conditional) → Daily Dose CTA → Heatmap → League card → Existing tests section → Existing schedule section
  - [ ] **10.8** Replace sequential `await` calls in `loadDashboard()` with `Future.wait([...])` so all 4+ endpoints are fetched in parallel

---

- [ ] **Phase 11: Flutter App — Hermes AI Mentor Screen (Journey 3)**

  Build the full Hermes 1-to-1 Socratic Mentor feature from scratch as a new `mentor` feature module.

  - [ ] **11.1** Create `lib/features/mentor/` feature directory with full `data/`, `domain/`, `presentation/` structure
  - [ ] **11.2** Build `MentorRemoteDataSource` — Dio calls for `GET /api/hermes/topics`, `GET /api/hermes/progress`, `POST /api/hermes/chat`, `POST /api/hermes/quiz/attempt`; SSE streaming via `ResponseType.stream` for `POST /api/ai-hub/chat/stream`
  - [ ] **11.3** Build `MentorController` (`StateNotifier<MentorState>`) managing: selected topic, chat history, language, loading states, Concept Wall flag, and quiz drawer visibility
  - [ ] **11.4** Build `HermesMentorPage` scaffold:
    - Left/bottom drawer: **Micro-Topic Tree** — `ListView` of topics grouped by subject/chapter with `StatusPill` showing `UNTOUCHED` (grey) / `LEARNING` (blue) / `MASTERED` (green) / `WALL` (amber); fetch from `GET /api/hermes/topics` + `GET /api/hermes/progress`
    - Top bar: **11-Language Selector** dropdown (`GlassChip` row or `DropdownButton`) with language codes `en`, `hi`, `hinglish`, `mr`, `ta`, `te`, `pa`, `bn`, `gu`, `kn`, `ml`
    - Concept Wall amber banner (conditional, persistent)
    - Chat area: scrollable `ListView` of message bubbles; assistant bubbles render LaTeX via `LatexRenderer`; show remaining daily turn count
    - Bottom input bar: `GlassTextField` + send button posting `POST /api/hermes/chat { message, micro_topic_id, language }`
  - [ ] **11.5** Add `flutter_math_fork: ^0.7.2` to `pubspec.yaml`; build `LatexRenderer` widget in `lib/core/design_system/components/latex_renderer.dart` splitting on `$...$` / `$$...$$` delimiters
  - [ ] **11.6** Build **Topic Mastery Quiz Drawer** — `GlassBottomSheet` opened via "Verify Mastery" button; renders up to 10 MCQ questions fetched from topic quiz endpoint; submit calls `POST /api/hermes/quiz/attempt { micro_topic_id, score_pct, total_questions }`; shows result with state transition badge (e.g. "→ MASTERED 🎉" or "Concept Wall Activated")
  - [ ] **11.7** Build **SSE Streaming Doubt Solver** panel — a secondary tab or expandable section in `HermesMentorPage`; streams `POST /api/ai-hub/chat/stream` using the Dio stream pattern from `design.md §3.6`; shows stage labels `analyzing` → `reasoning` → `solution` as progress steps above the streaming text
  - [ ] **11.8** Add route constant `nameChildMentor = 'child_mentor'` / `childMentor = '/child/mentor'` to `AppRoutes`; register `GoRoute` in `app_router.dart`
  - [ ] **11.9** Add "Mentor" tab to the student bottom navigation bar (Phase 18)

---

- [ ] **Phase 12: Flutter App — Chapter-wise PYQ Bank (Journey 4)**

  Build the PYQ browser and practice workspace as a new `pyq` feature module.

  - [ ] **12.1** Create `lib/features/pyq/` feature directory
  - [ ] **12.2** Build `PYQRemoteDataSource` — `GET /api/cpyqb/questions` with query params `examId`, `subjectId`, `chapterId`, `year`, `type`, `zone`, `status`; `POST /api/solving-modes/practice/start`; `POST /api/ai-hub/qa/generate-similar-questions`
  - [ ] **12.3** Build `PYQController` managing filter state (exam, subject, chapter, year, type, zone), question list, selected question, and attempt result
  - [ ] **12.4** Build `PYQBankPage`:
    - Filter bar: horizontal scrollable row of `GlassChip` widgets for Exam, Subject, Chapter, Year, Type (`MCQ`/`NAT`), Zone (`high_yield`/`must_revise`/`trap_zone`)
    - Question list: `ListView` of `GlassCard` items showing question summary, year tag, shift badge, and attempt status icon
    - Tap a question to open the practice workspace (push route or expand inline)
  - [ ] **12.5** Build **MCQ Practice Workspace** within `PYQBankPage` or as a separate `PYQSolvePage`: renders question statement with `LatexRenderer`; four `GlassCard` option cards (A/B/C/D) that highlight on tap; submit button calls `POST /api/solving-modes/practice/start`; shows green (+4 marks) or red (−1 mark) result card with step-by-step solution expandable
  - [ ] **12.6** Build **NAT Virtual Numeric Keypad** widget — custom on-screen keypad with digits 0–9, decimal point, negative sign, and backspace; displayed instead of option cards when `question.type == 'NAT'`; entered value is submitted as the answer
  - [ ] **12.7** On wrong answer, show "Logged to Error Notebook" `StatusPill` with the returned `errorId`; display "Practice 3 Similar Questions" `GlassButton` that calls `POST /api/ai-hub/qa/generate-similar-questions` and opens results in a `GlassBottomSheet`
  - [ ] **12.8** Add "Bookmark" action on question card: calls `POST /api/notebook/question { studentId, notebookId, questionId }`; shows success snackbar
  - [ ] **12.9** Add route constant `childPyq = '/child/pyq'` to `AppRoutes`; register `GoRoute`
  - [ ] **12.10** Add "PYQ" tab to student bottom navigation bar (Phase 18)

---

- [ ] **Phase 13: Flutter App — Custom Test Generator & NTA CBT (Journey 5)**

  Build the 2-step Custom Test Generator wizard and extend the existing CBT runner for custom tests. Also add homework assignment join flow.

  - [ ] **13.1** Create `lib/features/custom_test/` feature directory
  - [ ] **13.2** Build `CustomTestRemoteDataSource` — `GET /api/custom-test/build/step1`, `POST /api/custom-test/build/step2`, `POST /api/custom-test/generate`, `POST /api/custom-test/submit`, `GET /api/custom-test/analysis/{testId}`; also `GET /api/assignment/student/id/{code}`, `POST /api/assignment/student/id/{code}/submit`
  - [ ] **13.3** Build `CTGController` managing wizard step (1 or 2), selected exam, subjects, chapters, question allocations, and duration
  - [ ] **13.4** Build `CTGStep1Page` — exam selector cards (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`) + subject multi-select checkboxes; fetches available options from `GET /api/custom-test/build/step1`; "Next" posts `POST /api/custom-test/build/step2`
  - [ ] **13.5** Build `CTGStep2Page` — chapter allocation grid: each available chapter shows a `GlassTextField` for question count; duration selector (slider or dropdown: 30/45/60/90/120/180 min); "Generate Test" button posts `POST /api/custom-test/generate` and navigates to CBT runner
  - [ ] **13.6** Extend the existing `ChildTestRunnerPage` pattern for custom tests: wire `CustomTestRunnerPage` consuming the CTG-generated question payload; ensure the 4-state NTA palette (`Not Visited` / `Unattempted` / `Answered` / `Marked for Review`) is fully functional with per-question `timeTaken` tracking; persist payload to `SharedPreferences` before countdown starts
  - [ ] **13.7** Build `CustomTestReportCardPage` — calls `GET /api/custom-test/analysis/{testId}` on load; shows score, accuracy %, percentile, subject-wise bar chart (use `fl_chart` or simple `CustomPaint`), top 3 weak topics, and per-question solution review
  - [ ] **13.8** Build **Homework Assignment Join Flow**: add `HomeworkJoinPage` with a 6-character `GlassTextField` input; on submit calls `GET /api/assignment/student/id/{code}` to validate and fetch questions; navigates to `CustomTestRunnerPage` with the assignment payload; post-submit calls `POST /api/assignment/student/id/{code}/submit` and shows rank card
  - [ ] **13.9** Add route constants `childCtgStep1`, `childCtgStep2`, `childCustomRunner`, `childCustomReport`, `childHomeworkJoin` to `AppRoutes`; register all `GoRoute`s
  - [ ] **13.10** Add "Tests" tab to student bottom navigation bar (Phase 18)

---

- [ ] **Phase 14: Flutter App — AI Hub: Snap & Solve & SSE Doubt Solver (Journey 6)**

  Build the AI doubt hub as a new `ai_hub` feature module with camera integration and SSE streaming.

  - [ ] **14.1** Create `lib/features/ai_hub/` feature directory
  - [ ] **14.2** Add `image_picker: ^1.1.2` to `pubspec.yaml` for camera capture and gallery selection on Android
  - [ ] **14.3** Build `AIHubRemoteDataSource` — multipart `POST /api/ai-hub/vision/ocr`; Dio stream `POST /api/ai-hub/chat/stream` using `ResponseType.stream` (see `design.md §3.6`)
  - [ ] **14.4** Build `AIHubController` managing: selected image, OCR result (extracted LaTeX text, detected subject), editable text, selected mode, and streaming state (idle / analyzing / reasoning / solution / done)
  - [ ] **14.5** Build `AIHubPage` with two tabs: **Snap & Solve** and **Text Doubt**
    - **Snap & Solve tab**: "Take Photo" and "Choose from Gallery" `GlassButton`s using `image_picker`; image preview; "Extract Text" button posts multipart to `/api/ai-hub/vision/ocr`; OCR result preview in editable `GlassTextField` with detected subject badge
    - Mode selector: two `GlassChip`s — "Socratic Hint" / "Step-by-Step Solution"
    - "Get Explanation" button initiates SSE stream
    - **Text Doubt tab**: plain `GlassTextField` for direct question text entry without image upload; same mode selector and stream initiation
  - [ ] **14.6** Build **SSE Stream Viewer** widget — displays 3 stage progress steps (each with an icon and label: `analyzing` → `reasoning` → `solution`); appends arriving `delta` text to a live `Text` widget; renders LaTeX chunks via `LatexRenderer`; shows "Done" indicator when `[DONE]` is received
  - [ ] **14.7** Add route constant `childAiHub = '/child/ai-hub'` to `AppRoutes`; register `GoRoute`
  - [ ] **14.8** Add "AI Hub" to the "More" section of student navigation (Phase 18)

---

- [ ] **Phase 15: Flutter App — Revision Hub: Flashcards & Notebooks (Journey 7)**

  Build the full revision suite — flashcard decks, smart notebooks, and error notebook — as a `revision` feature module.

  - [ ] **15.1** Create `lib/features/revision/` feature directory
  - [ ] **15.2** Build `RevisionRemoteDataSource` — `GET /api/rfc/subject/{s}/chapter/{c}/cards`, `POST /api/rfc/mastery`, `GET /api/notebook/smart`, `POST /api/notebook`, `GET /api/notebook/{notebookId}/questions`, `GET /api/notebook/errors`, `POST /api/notebook/errors/{errorId}/resolve`
  - [ ] **15.3** Build `RevisionHubPage` as a tab host with three tabs: **Flashcards**, **Smart Notebooks**, **Error Notebook**
  - [ ] **15.4** **Flashcards tab**: Subject and chapter selector (`GlassChip` rows); calls `GET /api/rfc/subject/{s}/chapter/{c}/cards`; renders a `PageView` of flip cards; front face shows prompt text; back face shows LaTeX formula + key takeaways via `LatexRenderer`; implement flip animation using `AnimationController` + `Transform` (or `flip_card` package); "Got It" (green) and "Needs Revision" (red) swipe/button calls `POST /api/rfc/mastery { cardId, masteryLevel }`
  - [ ] **15.5** **Smart Notebooks tab**: list of notebooks from `GET /api/notebook/smart`; "New Notebook" FAB opens `GlassDialog` with title + colour picker calling `POST /api/notebook`; tapping a notebook navigates to `NotebookQuestionsPage` showing bookmarked questions via `GET /api/notebook/{notebookId}/questions`; each question renders condensed with `LatexRenderer`
  - [ ] **15.6** **Error Notebook tab**: questions from `GET /api/notebook/errors?status=unresolved`; filter chips for `mistakeType`; each error card shows the question statement, attempt date, mistake type badge; "Re-attempt" action opens the MCQ/NAT workspace inline; "Mark Mastered" button calls `POST /api/notebook/errors/{errorId}/resolve` and removes the card; show "+10 pts" `StatusPill` on success
  - [ ] **15.7** Add route constant `childRevision = '/child/revision'` to `AppRoutes`; register `GoRoute`
  - [ ] **15.8** Add "Revision" tab to student bottom navigation bar (Phase 18)

---

- [ ] **Phase 16: Flutter App — Exam Utilities: Rank Predictor, Cutoffs & OMR Grader (Journey 9)**

  Build the three exam utility tools as a `tools` feature module.

  - [ ] **16.1** Create `lib/features/tools/` feature directory
  - [ ] **16.2** Build `ToolsRemoteDataSource` — multipart `POST /api/ai-hub/omr/evaluate`, `POST /api/ai-hub/rank/predict`, `GET /api/ai-hub/colleges/cutoffs`
  - [ ] **16.3** Build `ExamToolsPage` with three sections (expandable cards or sub-tabs): **OMR Grader**, **Rank Predictor**, **College Cutoffs**
  - [ ] **16.4** **OMR Grader section**: "Upload OMR Sheet" `GlassButton` using `image_picker`; template selector chips (`JEE`/`NEET`); "Evaluate" button posts multipart to `POST /api/ai-hub/omr/evaluate`; result card shows detected bubble grid overview, correct/incorrect count, and net marks; "Use These Marks" button pre-fills the Rank Predictor input
  - [ ] **16.5** **Rank Predictor section**: form with `GlassTextField`s and dropdowns for exam type, raw marks, max marks, category (`General`/`OBC-NCL`/`EWS`/`SC`/`ST`), and shift difficulty; submit calls `POST /api/ai-hub/rank/predict`; result shows predicted percentile, AIR, and category rank in prominent `GlassCard`; 2-year trend (simple `CustomPaint` bar or `fl_chart`)
  - [ ] **16.6** **College Cutoffs section**: auto-populates with predicted AIR from rank predictor; calls `GET /api/ai-hub/colleges/cutoffs?exam=...&category=...&studentAir={air}`; renders a `ListView` of colleges with branch name, cutoff rank, and a green "Eligible" or grey "Out of Range" `StatusPill`
  - [ ] **16.7** Add route constant `childTools = '/child/tools'` to `AppRoutes`; register `GoRoute`
  - [ ] **16.8** Add "Tools" to student bottom navigation bar or "More" section (Phase 18)

---

- [ ] **Phase 17: Flutter App — Parent Monitoring Enhancements & Subscription (Journey 10)**

  Extend the existing parent portal with attention flags, bilingual summaries, homework builder, and in-app subscription checkout.

  - [ ] **17.1** Update `ParentDashboardController` to call `GET /api/hermes/parent/overview?child_id={cid}` and store `attention_flags` list in state
  - [ ] **17.2** Build **Attention Flags UI** in `ParentDashboardPage`: for each flag (`concept_wall_active`, `streak_at_risk`, `inactive_48h`), render a distinct high-priority `GlassCard` with an amber/red border, icon, descriptive message, and an action button (e.g., "View Mentor Progress")
  - [ ] **17.3** Build **Daily Summary Section** in `ParentDashboardPage`: "Generate Today's Summary" `GlassButton` calls `POST /api/hermes/summary/generate/{cid}`; on completion calls `GET /api/hermes/summary/{cid}?audience=parent` and renders the returned text in a `GlassCard` with the generation date; language is automatically the parent's preferred language from onboarding
  - [ ] **17.4** Create `lib/features/payment/` feature directory; build `PaymentRemoteDataSource` — `GET /api/payment/plans`, `POST /api/payment/create-order`, `POST /api/payment/verify`
  - [ ] **17.5** Build `SubscriptionPage` — plans comparison grid (Free / Premium Monthly / Premium Yearly) using `GlassCard`s with feature lists and price badges; "Upgrade" button calls `POST /api/payment/create-order { parent_id, plan_id }`; add `razorpay_flutter: ^1.3.7` to `pubspec.yaml` for in-app Razorpay checkout; on payment success calls `POST /api/payment/verify` and shows premium unlocked confirmation
  - [ ] **17.6** Build **Homework Assignment Builder** in parent portal (`HomeworkBuilderPage`): subject/chapter/type filter chips to browse PYQs (reuse `PYQRemoteDataSource`); question selection checkboxes; due date picker; time limit slider; "Create Assignment" button calls `POST /api/assignment/teacher/create`; display 6-char join code in a prominent `GlassCard` with one-tap copy and share text
  - [ ] **17.7** Build **Classroom Analytics Page** (`ClassroomAnalyticsPage`): calls `GET /api/assignment/student/id/{code}/analysis`; renders class average score bar, ranked leaderboard list, and question-level error rate cards
  - [ ] **17.8** Add route constants `parentSubscription`, `parentHomeworkBuilder`, `parentClassroomAnalytics` to `AppRoutes`; register `GoRoute`s
  - [ ] **17.9** Add "Subscription" and "Assignments" links to parent dashboard navigation (bottom nav or settings panel)

---

- [ ] **Phase 18: Flutter App — Student Bottom Navigation Bar & Routing Wiring**

  Wire all new Phase 11–17 screens into a cohesive navigation structure for the student (child) session.

  - [ ] **18.1** Add all new route constants to `routes.dart` (`AppRoutes`):
    - `nameChildMentor`, `childMentor = '/child/mentor'`
    - `nameChildPyq`, `childPyq = '/child/pyq'`
    - `nameChildCtgStep1`, `childCtgStep1 = '/child/tests/custom/step1'`
    - `nameChildCtgStep2`, `childCtgStep2 = '/child/tests/custom/step2'`
    - `nameChildCustomRunner`, `childCustomRunner = '/child/tests/custom/:testId/runner'`
    - `nameChildCustomReport`, `childCustomReport = '/child/tests/custom/:testId/report'`
    - `nameChildHomeworkJoin`, `childHomeworkJoin = '/child/homework/join'`
    - `nameChildAiHub`, `childAiHub = '/child/ai-hub'`
    - `nameChildRevision`, `childRevision = '/child/revision'`
    - `nameChildTools`, `childTools = '/child/tools'`
  - [ ] **18.2** Register all new `GoRoute`s in `app_router.dart`, including parameterised routes with correct `pathParameters` extraction
  - [ ] **18.3** Build **Student Shell Page** (`ChildShellPage`) wrapping all child routes with a `BottomNavigationBar` (or `NavigationBar` Material 3) with 5 tabs:
    - Tab 1: **Dashboard** (`/child/dashboard`) — home icon
    - Tab 2: **Mentor** (`/child/mentor`) — brain/AI icon
    - Tab 3: **PYQ** (`/child/pyq`) — book icon
    - Tab 4: **Tests** (`/child/tests`) — clipboard icon (links to test list + CTG)
    - Tab 5: **More** — grid icon (drawer or modal with Revision, AI Hub, Tools links)
  - [ ] **18.4** Use GoRouter `ShellRoute` to nest all child routes under `ChildShellPage` so the bottom nav persists across navigations
  - [ ] **18.5** Add child session redirect guards to `app_router.dart`: unauthenticated access to any `/child/*` route redirects to `/auth/login-child`; authenticated child visiting `/auth/login-child` redirects to `/child/dashboard`
  - [ ] **18.6** Verify existing test, results, submission, and schedule routes remain accessible within the shell (deep-link compatible)

---

- [ ] **Phase 19: Documentation Cleanup**

  Correct stale Kotlin references in the remaining documentation files.

  - [ ] **19.1** Update `userflow.md` header line 4: change "Kotlin / Jetpack Compose Android Application" to "Flutter / Dart Android Application"
  - [ ] **19.2** Update `screenflow.md` header: change all references to "Kotlin / Jetpack Compose" and "Kotlin + Jetpack Compose" to "Flutter / Dart"; update the Navigation Architecture table (line ~20) Android column header from "Android Application (Kotlin + Jetpack Compose)" to "Android Application (Flutter + GoRouter)"
  - [ ] **19.3** Review `screenflow.md` for any screen names that reference Kotlin Activity classes (e.g., `OnBoardingAuthActivity`, `CustomTestQuestionActivity`, `HermesChatActivity`) and annotate them with their Flutter equivalents (e.g., `OnboardingPreferencesPage`, `CustomTestRunnerPage`, `HermesMentorPage`)
  - [ ] **19.4** Confirm all internal file links in `design.md` and `requirements.md` resolve correctly within the workspace
  - [ ] **19.5** Update `Android_App/README.md` to reflect the Flutter stack, describe the feature-first directory layout, and list the `pubspec.yaml` dependencies
