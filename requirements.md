# Functional Requirements (`requirements.md`)
## eKlAVYA / Mentor AI — Web Application, Flutter Android App & FastAPI Backend

> **BASELINE NOTE (2026-12-14):** This file is the historical requirements specification. Per-feature verification statuses and current release evidence are maintained in [`GAP.md`](GAP.md) and `artifacts/qa/`; checked items here are not proof of current browser/device verification.

> **Document Purpose:** Authoritative functional and non-functional requirements for the eKlAVYA platform derived from `userflow.md`. Each requirement is tagged with implementation status per platform. Use this document to identify gaps and prioritise work.
>
> **Platforms:**
> - **Web App** — Vite + React 19 + TypeScript + react-router-dom (SPA at `Frontend_Website/`)
> - **Flutter App** — Flutter (Dart) + Riverpod + GoRouter + Dio (at `Android_App/`)
> - **Backend** — FastAPI + Firestore + Google Gemini 2.5 Flash (at `Backend/`)

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Platform Technology Constraints](#2-platform-technology-constraints)
3. [Implementation Status Matrix](#3-implementation-status-matrix)
4. [Functional Requirements by Journey](#4-functional-requirements-by-journey)
   - [FR-J1: Parent Registration, Child Onboarding & Exam Selection](#fr-j1-parent-registration-child-onboarding--exam-selection)
   - [FR-J2: Student Login, Home Dashboard & Daily Habit Loop](#fr-j2-student-login-home-dashboard--daily-habit-loop)
   - [FR-J3: Hermes AI Mentor, Micro-Topic Quiz & Concept Wall](#fr-j3-hermes-ai-mentor-micro-topic-quiz--concept-wall)
   - [FR-J4: Chapter-wise PYQ Bank, Practice Mode & Error Notebook](#fr-j4-chapter-wise-pyq-bank-practice-mode--error-notebook)
   - [FR-J5: Custom Test Generator (CTG) & NTA CBT Examination](#fr-j5-custom-test-generator-ctg--nta-cbt-examination)
   - [FR-J6: AI Hub — Snap & Solve, SSE Doubt Solver & Similar Questions](#fr-j6-ai-hub--snap--solve-sse-doubt-solver--similar-questions)
   - [FR-J7: Revision Flash Cards, Smart Notebooks & Error Notebook](#fr-j7-revision-flash-cards-smart-notebooks--error-notebook)
   - [FR-J8: Homework Assignment Creation, Join Code & Classroom Analytics](#fr-j8-homework-assignment-creation-join-code--classroom-analytics)
   - [FR-J9: AI Rank Predictor, College Cutoff Explorer & OMR Grader](#fr-j9-ai-rank-predictor-college-cutoff-explorer--omr-grader)
   - [FR-J10: Parent Monitoring, Bilingual Summaries & Subscription](#fr-j10-parent-monitoring-bilingual-summaries--subscription)
5. [Non-Functional Requirements](#5-non-functional-requirements)
6. [Out of Scope](#6-out-of-scope)

---

## 1. Project Overview

eKlAVYA (Mentor AI) is a personalized JEE Main, JEE Advanced, and NEET-UG preparation platform serving three distinct user roles:

| Role | Description | Primary Platform |
| :--- | :--- | :--- |
| **Student (Child)** | JEE/NEET aspirant who studies, takes tests, chats with the AI mentor, and practices PYQs | Web App + Flutter App |
| **Parent / Teacher** | Monitors the child's progress, creates homework assignments, and manages the subscription | Web App + Flutter App |
| **SuperAdmin** | Platform operator managing users, content (PYQ/RFC/Colleges), and AI configuration | Web App only |

The platform covers **10 user journeys** (`userflow.md`) mapped to **18 backend API domains** (`endpoints.md`).

---

## 2. Platform Technology Constraints

### 2.1. Backend (`Backend/`)
| Constraint | Value |
| :--- | :--- |
| Framework | FastAPI (Python) |
| Database | Google Cloud Firestore + deterministic in-memory cache |
| AI Engine | Google Gemini 2.5 Flash (via `google-generativeai`) |
| Static Data | JSON files at `Backend/data/` (PYQ, syllabus, colleges, flashcards) |
| Payment | Razorpay / Cashfree |
| Auth | JWT (HS256), two-role model: Parent token vs. Student token |
| Rate Limiting | `RateLimitMiddleware`: 200 req/min global; 5 turns/day (free) or 50/day (premium) for Hermes |
| Streaming | Server-Sent Events (`text/event-stream`) for `/api/ai-hub/chat/stream` |

### 2.2. Web Application (`Frontend_Website/`)
| Constraint | Value |
| :--- | :--- |
| Framework | Vite + React 19 + TypeScript |
| Routing | react-router-dom v7 (SPA, `BrowserRouter`) |
| Styling | Tailwind CSS + custom glass design system |
| HTTP Client | Axios with `Authorization: Bearer` interceptor |
| SSE Client | Fetch-based `EventSource` reader (`src/lib/sse.ts`) |
| Math Rendering | KaTeX (`katex` npm package, `LatexRenderer.tsx` component) |
| Auth State | React `AuthContext` with multi-role session (`student`, `parent`, `superadmin`) |
| Dev Port | `localhost:3000` |

### 2.3. Flutter Android Application (`Android_App/`)
| Constraint | Value |
| :--- | :--- |
| Framework | Flutter (Dart), SDK `^3.13.7` |
| State Management | Riverpod (`flutter_riverpod ^3.4.3`) with ConsumerWidget / ConsumerStatefulWidget pattern |
| Navigation | GoRouter (`go_router ^18.1.3`) with declarative route table and redirect guards |
| HTTP Client | Dio (`dio ^5.11.1`) with Bearer token interceptor |
| Secure Storage | `flutter_secure_storage ^11.2.0` for JWT tokens |
| Session Persistence | `shared_preferences ^2.5.6` |
| Serialization | `json_annotation` + `json_serializable` + `build_runner` |
| Design System | Custom glass design system at `lib/core/design_system/` |
| Testing | `flutter_test`, `integration_test`, `mocktail` |

---

## 3. Implementation Status Matrix

Legend: ✅ Implemented | 🔲 Not Yet Implemented | ⚠️ Partial

| Feature / Journey | Web App | Flutter App | Backend |
| :--- | :---: | :---: | :---: |
| **J1 — Parent Registration** | ✅ | ✅ | ✅ |
| **J1 — Child Profile Creation** | ✅ | ✅ | ✅ |
| **J1 — Onboarding Preferences Step** | ✅ | ⚠️ Register only, no preferences/exam select | ✅ |
| **J1 — Exam Selection & Topic Seeding** | ✅ | 🔲 | ✅ |
| **J2 — Student Login** | ✅ | ✅ | ✅ |
| **J2 — Student Dashboard (basic)** | ✅ | ⚠️ Tests + schedule only | ✅ |
| **J2 — Exam Countdown Card** | ✅ | 🔲 | ✅ |
| **J2 — Concept Wall Alert Banner** | ✅ | 🔲 | ✅ |
| **J2 — Daily Dose 5-Q Sprint** | ✅ | 🔲 | ✅ |
| **J2 — GitHub-style Heatmap** | ✅ | 🔲 | ✅ |
| **J2 — Weekly League Standings** | ✅ | 🔲 | ✅ |
| **J3 — Hermes Mentor Screen** | ✅ | 🔲 | ✅ |
| **J3 — Syllabus Micro-Topic Tree** | ✅ | 🔲 | ✅ |
| **J3 — 11-Language Selector** | ✅ | 🔲 | ✅ |
| **J3 — Socratic Chat (POST /hermes/chat)** | ✅ | 🔲 | ✅ |
| **J3 — Topic Mastery Quiz** | ✅ | 🔲 | ✅ |
| **J3 — Concept Wall State Machine** | ✅ | 🔲 | ✅ |
| **J4 — PYQ Bank Browser** | ✅ | 🔲 | ✅ |
| **J4 — MCQ Practice Workspace** | ✅ | 🔲 | ✅ |
| **J4 — NAT Virtual Keypad** | ✅ | 🔲 | ✅ |
| **J4 — Error Notebook Auto-Logging** | ✅ | 🔲 | ✅ |
| **J4 — Generate Similar Questions** | ✅ | 🔲 | ✅ |
| **J5 — Custom Test Generator (CTG)** | ✅ | 🔲 | ✅ |
| **J5 — Fullscreen NTA CBT Interface** | ✅ | 🔲 (Diagnostic CBT exists; CTG CBT missing) | ✅ |
| **J5 — Post-Test Report Card** | ✅ | ⚠️ Diagnostic report exists, CTG analysis missing | ✅ |
| **J5 — Homework Assignment Join (Student)** | ✅ | 🔲 | ✅ |
| **J6 — Snap & Solve Vision OCR** | ✅ | 🔲 | ✅ |
| **J6 — SSE Streaming Doubt Solver** | ✅ | 🔲 | ✅ |
| **J6 — Mode Selector (Socratic/Step-by-Step)** | ✅ | 🔲 | ✅ |
| **J7 — Revision Flash Cards (RFC)** | ✅ | 🔲 | ✅ |
| **J7 — Smart Notebooks** | ✅ | 🔲 | ✅ |
| **J7 — Error Notebook Viewer & Resolve** | ✅ | 🔲 | ✅ |
| **J8 — Homework Assignment Builder (Parent)** | ✅ | 🔲 | ✅ |
| **J8 — Join Code Display & Share** | ✅ | 🔲 | ✅ |
| **J8 — Classroom Analytics** | ✅ | 🔲 | ✅ |
| **J9 — AI Rank Predictor** | ✅ | 🔲 | ✅ |
| **J9 — College Cutoff Explorer** | ✅ | 🔲 | ✅ |
| **J9 — Physical OMR Grader** | ✅ | 🔲 | ✅ |
| **J10 — Parent Dashboard Attention Flags** | ✅ | ⚠️ Basic overview only, no flags UI | ✅ |
| **J10 — Bilingual Daily Summary Generation** | ✅ | 🔲 | ✅ |
| **J10 — Subscription Plans UI** | ✅ | 🔲 | ✅ |
| **J10 — Razorpay Checkout** | ✅ | 🔲 | ✅ |
| **SuperAdmin Portal** | ✅ | N/A | ✅ |
| **Study Schedule (AI-generated)** | ✅ | ✅ | ✅ |
| **Child Test Runner (Diagnostic)** | ✅ | ✅ | ✅ |
| **Parent Reports (Weekly)** | ✅ | ✅ | ✅ |
| **Design System / Glass Components** | ✅ | ✅ | N/A |

---

## 4. Functional Requirements by Journey

---

### FR-J1: Parent Registration, Child Onboarding & Exam Selection

**Goal:** A parent registers, sets their language preferences, creates the child's login credentials, selects the target exam and subject weightages, and seeds the micro-topic syllabus.

#### FR-J1-1: Parent Registration
- The system shall allow a parent to register with name, email, mobile number, and password via `POST /api/auth/register/simple`.
- **Web:** ✅ Implemented at `/register`
- **Flutter:** ✅ Implemented at `/parent/register` (`ParentRegisterPage`)
- **Backend:** ✅ `simple_register_router.py` + `simple_register_service.py`

#### FR-J1-2: Parent Login
- The system shall authenticate a parent with email and password and return a JWT via `POST /api/auth/login/email`.
- **Web:** ✅ Implemented at `/login`
- **Flutter:** ✅ Implemented at `/parent/login` (`ParentLoginPage`)
- **Backend:** ✅ `login_router.py` + `login_service.py`

#### FR-J1-3: Onboarding — Language & Notification Preferences
- After registration, the system shall present a step to select the preferred language (`en`, `hi`, `mr`, `hinglish`, etc.) and notification preferences, posting to `POST /api/onboarding/preferences`.
- **Web:** ✅ Implemented in onboarding wizard
- **Flutter:** 🔲 Not implemented — after registration, app goes directly to dashboard without preferences step
- **Backend:** ✅ `preferences_router.py` + `preferences_service.py`

#### FR-J1-4: Child Profile Creation
- The system shall allow a parent to create a child profile with name, age, grade, and generate student login credentials (username + password) via `POST /api/onboarding/child`.
- **Web:** ✅ Implemented in onboarding wizard step 2
- **Flutter:** ✅ Implemented as standalone page (`ChildProfileCreatePage`) — not yet wired into onboarding sequence post-preferences
- **Backend:** ✅ `child_router.py` + `child_service.py`

#### FR-J1-5: Exam Selection & Topic Seeding
- The system shall present available target exams (`GET /api/onboarding/exams/available`), allow selection of exam type, target date, and subject weightages (`POST /api/onboarding/exam/select`), then seed the syllabus micro-topics (`POST /api/hermes/admin/seed-topics`).
- **Web:** ✅ Implemented in onboarding wizard step 3
- **Flutter:** 🔲 Not implemented — no exam selection screen in the Flutter app
- **Backend:** ✅ `exam_router.py` + `exam_service.py`, `hermes_router.py`

**Key API Endpoints:** `POST /api/auth/register/simple`, `POST /api/auth/login/email`, `POST /api/onboarding/preferences`, `POST /api/onboarding/child`, `GET /api/onboarding/exams/available`, `POST /api/onboarding/exam/select`, `POST /api/hermes/admin/seed-topics`

---

### FR-J2: Student Login, Home Dashboard & Daily Habit Loop

**Goal:** A student logs in, lands on their dashboard with an exam countdown, sees any active Concept Wall, completes the Daily Dose sprint, and watches their heatmap and league rank update.

#### FR-J2-1: Student Login
- The system shall authenticate a student with username and password via `POST /api/auth/login/child`.
- **Web:** ✅ Implemented
- **Flutter:** ✅ Implemented (`ChildLoginPage`)
- **Backend:** ✅ `login_router.py`

#### FR-J2-2: Dashboard Hydration
- On load, the student dashboard shall parallel-fetch: today's summary (countdown, Concept Wall, chat cap), monthly heatmap, league achievements, and daily dose questions.
- **Web:** ✅ Implemented (`StudentDashboard.tsx`)
- **Flutter:** ⚠️ Dashboard fetches scheduled tests and schedule only; countdown/heatmap/dose not fetched
- **Backend:** ✅ `student_dashboard_router.py`, `gamification_router.py`, `marks_router.py`

#### FR-J2-3: Exam Countdown Card
- The dashboard shall display days remaining to the target exam date, fetched from `GET /api/hermes/today`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J2-4: Concept Wall Alert Banner
- When a micro-topic Concept Wall is active, the dashboard shall show an amber banner identifying the locked topic and linking to the Hermes Mentor.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ State returned in `GET /api/hermes/today` and `GET /api/hermes/progress`

#### FR-J2-5: Daily Dose 5-Question Sprint
- The dashboard shall provide a "Start Daily Dose" action that opens a 3-minute sprint of 5 questions fetched from `GET /api/targets/daily-dose`. On submission (`POST /api/targets/daily-dose/submit`), the student earns +15 pts/correct and +25 streak bonus. The heatmap cell for today turns green.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `marks_router.py` → `rfc_notebook_assignment_service.py`

#### FR-J2-6: GitHub-style Monthly Heatmap
- The dashboard shall render a grid of daily activity cells (levels 0–4, colour-coded from `--heatmap-0` to `--heatmap-4`) from `GET /api/targets/heatmap?month=YYYY-MM`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J2-7: Weekly League Standings
- The dashboard shall display the student's current league tier (Bronze → Master) and rank from `GET /api/leaderboard/achievements`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `gamification_router.py`

**Key API Endpoints:** `POST /api/auth/login/child`, `GET /api/hermes/today`, `GET /api/targets/heatmap`, `GET /api/leaderboard/achievements`, `GET /api/targets/daily-dose`, `POST /api/targets/daily-dose/submit`

---

### FR-J3: Hermes AI Mentor, Micro-Topic Quiz & Concept Wall

**Goal:** A student selects a micro-topic from the syllabus tree, chats with the Socratic AI mentor in their chosen language, takes a mastery quiz, and transitions the topic state machine. Three consecutive quiz failures lock a Concept Wall.

#### FR-J3-1: Syllabus Micro-Topic Tree
- The mentor screen shall display all in-scope micro-topics with their current state (`UNTOUCHED`, `LEARNING`, `MASTERED`, `WALL`) fetched from `GET /api/hermes/topics` and `GET /api/hermes/progress`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `hermes_router.py` + `micro_topic_service.py`

#### FR-J3-2: 11-Language Selector
- The student shall be able to select their preferred interaction language from: English, हिंदी (Hindi), Hinglish, मराठी (Marathi), தமிழ் (Tamil), తెలుగు (Telugu), ਪੰਜਾਬੀ (Punjabi), বাংলা (Bengali), ગુજરાતી (Gujarati), ಕನ್ನಡ (Kannada), and മലയാളം (Malayalam).
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `language` field accepted by `POST /api/hermes/chat`

#### FR-J3-3: Socratic Chat Interface
- The student shall be able to send messages to the Hermes mentor via `POST /api/hermes/chat` with `{ message, micro_topic_id, language }`. Responses shall render KaTeX-formatted formulas and display remaining daily turn count. Hermes shall never provide final numerical answers — only Socratic hints and formula scaffolding.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `hermes_agent_service.py` with non-overridable `SOUL_PROMPT`

#### FR-J3-4: Concept Wall State Visualization
- The mentor screen shall clearly distinguish topic states with colour-coded chips: grey (`UNTOUCHED`), blue (`LEARNING`), green (`MASTERED`), amber (`WALL`). An active wall shall show a persistent banner directing the student to revise that topic.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J3-5: Topic Mastery Quiz
- The student shall be able to trigger a 5–10 question mastery quiz on the selected micro-topic. Results are submitted via `POST /api/hermes/quiz/attempt`. Two consecutive passes (≥70%) advance the topic to `MASTERED`; three consecutive failures lock a Concept Wall.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `hermes_agent_service.py` state machine

#### FR-J3-6: SSE Streaming Doubt Solver (Mentor Context)
- The student shall be able to trigger an SSE-streamed explanation for any question from within the Mentor screen via `POST /api/ai-hub/chat/stream`. The UI shall show 3 progressive stages: `analyzing` → `reasoning` → `solution`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `sathee_ai_router.py`

**Key API Endpoints:** `GET /api/hermes/topics`, `GET /api/hermes/progress`, `POST /api/hermes/chat`, `POST /api/hermes/quiz/attempt`, `POST /api/ai-hub/chat/stream`

---

### FR-J4: Chapter-wise PYQ Bank, Practice Mode & Error Notebook

**Goal:** Students browse 20+ years of JEE/NEET PYQs filtered by exam, subject, chapter, year, type, and NEET revision zone, attempt them in practice mode, and get wrong answers automatically logged to the Error Notebook.

#### FR-J4-1: PYQ Question Browser
- The PYQ screen shall allow hierarchical filtering: Exam → Subject → Chapter → Topic, plus chips for Year, Type (`MCQ`/`NAT`), Attempt Status (`unattempted`, `incorrect`, `starred`), and NEET Revision Zone (`high_yield`, `must_revise`, `trap_zone`). Questions are fetched from `GET /api/cpyqb/questions` with the applied query params.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `question_router.py` → `cpyqb_ctg_service.py`

#### FR-J4-2: Question Statement Rendering
- Question statements shall render LaTeX-formatted math (`$...$` inline, `$$...$$` display), HTML tags (`<p>`, `<i>`, `<b>`), NCERT page badges, and shift year tags.
- **Web:** ✅ via `LatexRenderer.tsx`
- **Flutter:** 🔲 (design system exists; PYQ screen does not)
- **Backend:** ✅ questions stored with LaTeX markup

#### FR-J4-3: MCQ Practice Workspace
- For MCQ questions, the student shall see four labelled option cards (A/B/C/D). Selecting and submitting via `POST /api/solving-modes/practice/start` returns `isCorrect`, marks awarded (+4 or −1), and the step-by-step solution.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `study_center_router.py`

#### FR-J4-4: NAT Virtual Numeric Keypad
- For NAT (Numerical Answer Type) questions, the student shall be presented with an on-screen virtual keypad supporting decimal input. The entered value is submitted with the same `POST /api/solving-modes/practice/start` endpoint.
- **Web:** ✅ custom `VirtualNumericKeypad` component
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J4-5: Automated Error Notebook Logging
- When a student submits a wrong answer in practice mode, the backend automatically logs the error. The frontend shall show a "Logged to Error Notebook" indicator with the error ID.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `rfc_notebook_assignment_service.py`

#### FR-J4-6: Bookmark to Smart Notebook
- The student shall be able to bookmark any question to their default Smart Notebook via `POST /api/notebook/question`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `notes_router.py`

#### FR-J4-7: Generate 3 Similar Questions
- After a wrong attempt, the student shall be able to request 3 AI-synthesized isomorphic questions via `POST /api/ai-hub/qa/generate-similar-questions`. These render in a bottom sheet.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `sathee_ai_router.py`

**Key API Endpoints:** `GET /api/cpyqb/questions`, `POST /api/solving-modes/practice/start`, `POST /api/notebook/question`, `POST /api/ai-hub/qa/generate-similar-questions`

---

### FR-J5: Custom Test Generator (CTG) & NTA CBT Examination

**Goal:** A student builds a custom test through a 2-step wizard, takes it in a fullscreen NTA-style CBT interface with a countdown timer and 4-state question palette, then reviews their report card with topper comparison.

#### FR-J5-1: CTG Step 1 — Exam & Subject Selection
- The student shall select the target exam (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`) and subjects. Options are fetched from `GET /api/custom-test/build/step1`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `test_management_router.py` + `cpyqb_ctg_service.py`

#### FR-J5-2: CTG Step 2 — Chapter Allocation & Duration
- The student shall select chapters, allocate question counts per chapter, and set test duration (30–180 min). Sent to `POST /api/custom-test/build/step2`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J5-3: Test Generation
- On confirmation, the backend generates the full test payload via `POST /api/custom-test/generate`. The entire question payload shall be persisted locally before the timer starts (offline-safety).
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J5-4: Fullscreen NTA CBT Interface
- The CBT screen shall implement the NTA exam interface: section tabs, question palette with 4 states (`Not Visited` / `Unattempted` / `Answered` / `Marked for Review`), `Save & Next`, `Mark for Review & Next`, `Clear Response`, and a live countdown timer. All palette state mutations shall update local storage within 5ms.
- **Web:** ✅ fullscreen at `/student/exam/:testId`
- **Flutter:** ⚠️ Diagnostic test runner (`ChildTestRunnerPage`) exists but CTG/Custom Test CBT is not wired up
- **Backend:** ✅

#### FR-J5-5: Test Submission & Report Card
- On timer expiry or manual submit, the test is submitted via `POST /api/custom-test/submit`. The report card shows score, accuracy %, percentile, subject-wise breakdown, and deep analysis via `GET /api/custom-test/analysis/{testId}`.
- **Web:** ✅
- **Flutter:** 🔲 (Diagnostic report card exists; CTG-specific analysis screen does not)
- **Backend:** ✅

#### FR-J5-6: Homework Assignment Join (Student Side)
- The student shall be able to enter a 6-character join code to fetch and attempt a teacher-assigned homework test via `GET /api/assignment/student/id/{code}` and `POST /api/assignment/student/id/{code}/submit`. Their score and live classroom rank shall be shown post-submit.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `teacher_router.py`

**Key API Endpoints:** `GET /api/custom-test/build/step1`, `POST /api/custom-test/build/step2`, `POST /api/custom-test/generate`, `POST /api/custom-test/submit`, `GET /api/custom-test/analysis/{testId}`, `GET /api/assignment/student/id/{code}`, `POST /api/assignment/student/id/{code}/submit`

---

### FR-J6: AI Hub — Snap & Solve, SSE Doubt Solver & Similar Questions

**Goal:** A student photographs a printed problem, extracts its LaTeX via Vision OCR, then streams a real-time step-by-step or Socratic explanation over SSE.

#### FR-J6-1: Snap & Solve Vision OCR
- The student shall be able to capture or upload an image of a problem. The image is sent to `POST /api/ai-hub/vision/ocr` (multipart/form-data). The response includes extracted LaTeX text and detected subject. The student shall be able to edit the extracted text before sending.
- **Web:** ✅ drag-and-drop + file picker
- **Flutter:** 🔲 (camera/image picker integration missing)
- **Backend:** ✅ `scan_router.py` / `sathee_ai_router.py` + `scan_service.py`

#### FR-J6-2: Explanation Mode Selector
- After OCR, the student shall choose between "Socratic Hint Mode" and "Step-by-Step Solution" modes before initiating the stream.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `mode` field accepted by `POST /api/ai-hub/chat/stream`

#### FR-J6-3: SSE Streaming Doubt Solver
- The explanation shall stream via `POST /api/ai-hub/chat/stream` with `Accept: text/event-stream`. The UI shall display progressive stage labels (`analyzing` → `reasoning` → `solution`) and render arriving LaTeX chunks in real time. The stream ends with `[DONE]`.
- **Web:** ✅ `SseStreamViewer` component
- **Flutter:** 🔲 — requires Dio SSE or manual chunked HTTP reader
- **Backend:** ✅ `sathee_ai_router.py` + `enhanced_gemini_service.py`

**Key API Endpoints:** `POST /api/ai-hub/vision/ocr`, `POST /api/ai-hub/chat/stream`

---

### FR-J7: Revision Flash Cards, Smart Notebooks & Error Notebook

**Goal:** A student revises through interactive flashcards, organises bookmarked questions in colour-coded smart notebooks, and re-solves past errors to clear them from the Error Notebook.

#### FR-J7-1: Flashcard Deck Browser
- The student shall browse flashcard decks by subject and chapter. Cards are fetched from `GET /api/rfc/subject/{subjectId}/chapter/{chapterId}/cards`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `marks_router.py` + `rfc_notebook_assignment_service.py`

#### FR-J7-2: Flip Card Interaction
- Each flashcard shall display a front prompt. Tapping flips it to reveal the back with LaTeX-formatted formulas and key takeaways. The student rates their recall ("Got It" / "Needs Revision") via swipe or button, posting mastery via `POST /api/rfc/mastery`.
- **Web:** ✅ 3D flip animation
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J7-3: Smart Notebook Management
- The student shall view existing notebooks (`GET /api/notebook/smart`), create new colour-coded notebooks (`POST /api/notebook`), and view questions saved inside a notebook (`GET /api/notebook/{notebookId}/questions`).
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `notes_router.py` + `notes_service.py`

#### FR-J7-4: Error Notebook Viewer
- The student shall view their automatically-logged errors filtered by status (`unresolved`) and mistake type (`formula_mixup`, etc.) via `GET /api/notebook/errors`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

#### FR-J7-5: Error Resolution
- The student shall re-attempt a logged error and, upon correct resolution, tap "Mark Mastered" to call `POST /api/notebook/errors/{errorId}/resolve`, earning +10 League Points.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

**Key API Endpoints:** `GET /api/rfc/subject/{s}/chapter/{c}/cards`, `POST /api/rfc/mastery`, `GET /api/notebook/smart`, `POST /api/notebook`, `GET /api/notebook/{notebookId}/questions`, `GET /api/notebook/errors`, `POST /api/notebook/errors/{errorId}/resolve`

---

### FR-J8: Homework Assignment Creation, Join Code & Classroom Analytics

**Goal:** A parent or teacher selects PYQs, sets a due date and time limit, generates a 6-character join code that students use to access the assignment, and reviews classroom performance.

#### FR-J8-1: Assignment Builder (Parent/Teacher)
- From the parent portal, the user shall filter and select PYQ question IDs, set a due date and time limit, and submit to `POST /api/assignment/teacher/create`. The response contains a 6-character `joinCode` and deep link.
- **Web:** ✅ `/parent/assignments`
- **Flutter:** 🔲 — no homework builder screen in parent Flutter portal
- **Backend:** ✅ `teacher_router.py`

#### FR-J8-2: Join Code Display & Sharing
- The join code shall be displayed prominently with a one-tap copy action. A WhatsApp share deep link shall be provided.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ (code returned in creation response)

#### FR-J8-3: Classroom Analytics (Parent/Teacher)
- After students submit, the parent/teacher shall view classroom average score, a leaderboard, and question-level error rates via `GET /api/assignment/student/id/{code}/analysis`.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

**Key API Endpoints:** `POST /api/assignment/teacher/create`, `GET /api/assignment/student/id/{code}/analysis`

---

### FR-J9: AI Rank Predictor, College Cutoff Explorer & OMR Grader

**Goal:** A student enters their raw marks (or pipes them from the OMR grader) to receive an AI-predicted All India Rank, percentile, category rank, and a list of eligible IIT/NIT/AIIMS branches.

#### FR-J9-1: Physical OMR Grader
- The student shall upload a photo of their completed OMR sheet and select the template (JEE/NEET) via `POST /api/ai-hub/omr/evaluate`. The result shows detected bubble choices, correct/incorrect count, and net marks.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `scan_router.py` / `sathee_ai_router.py`

#### FR-J9-2: AI Rank Predictor
- The student shall enter exam type, raw marks, max marks, category, and shift difficulty, submitting to `POST /api/ai-hub/rank/predict`. The UI shall display predicted percentile, AIR, category rank, and a 2-year historical trend chart.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `ai_hub_admissions_service.py`

#### FR-J9-3: College Cutoff Explorer
- The student shall view eligible IIT/NIT/AIIMS branches highlighted in green, fetched from `GET /api/ai-hub/colleges/cutoffs?exam=...&category=...&studentAir={predictedAIR}`. OMR result marks shall pipe directly into the rank predictor input.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅

**Key API Endpoints:** `POST /api/ai-hub/omr/evaluate`, `POST /api/ai-hub/rank/predict`, `GET /api/ai-hub/colleges/cutoffs`

---

### FR-J10: Parent Monitoring, Bilingual Summaries & Subscription

**Goal:** A parent checks their child's progress overview and attention flags, reads an AI-generated bilingual daily summary, and optionally upgrades to a premium subscription via Razorpay.

#### FR-J10-1: Parent Overview & Attention Flags
- The parent dashboard shall fetch `GET /api/hermes/parent/overview?child_id={cid}` and render `attention_flags` (`concept_wall_active`, `streak_at_risk`, `inactive_48h`) as high-priority action alert cards when present.
- **Web:** ✅
- **Flutter:** ⚠️ Dashboard shows child summary but doesn't render attention flags
- **Backend:** ✅ `hermes_router.py` + `parent_dashboard_service.py`

#### FR-J10-2: Bilingual Daily Summary Generation
- The parent shall trigger `POST /api/hermes/summary/generate/{cid}` to generate a daily summary, then read it via `GET /api/hermes/summary/{cid}?audience=parent`. The summary is rendered in the parent's preferred language.
- **Web:** ✅
- **Flutter:** 🔲
- **Backend:** ✅ `hermes_summary_service.py`

#### FR-J10-3: Subscription Plans
- The parent shall view a comparison of Free vs. Premium Monthly vs. Premium Yearly plans, fetched from `GET /api/payment/plans`.
- **Web:** ✅ `/parent/billing`
- **Flutter:** 🔲
- **Backend:** ✅ `payment_router.py` + `payment_service.py`

#### FR-J10-4: Razorpay Checkout
- The parent shall be able to create a Razorpay order (`POST /api/payment/create-order`) and verify payment (`POST /api/payment/verify`) to unlock premium entitlements (unlimited Hermes turns, weekly reports, score prediction).
- **Web:** ✅
- **Flutter:** 🔲 — requires `razorpay_flutter` package integration
- **Backend:** ✅ `razorpay_client.py` + `subscription_service.py`

**Key API Endpoints:** `GET /api/hermes/parent/overview`, `POST /api/hermes/summary/generate/{cid}`, `GET /api/hermes/summary/{cid}`, `GET /api/payment/plans`, `POST /api/payment/create-order`, `POST /api/payment/verify`

---

## 5. Non-Functional Requirements

### NFR-1: Security & Role Isolation
- **Requirement:** Parent JWT tokens shall be rejected with `403 Forbidden` on all student-only endpoints (`/api/hermes/chat`, `/api/cpyqb/*`, `/api/targets/*`). Student tokens shall be rejected on all parent-only endpoints (`/api/hermes/parent/*`, `/api/assignment/teacher/*`, `/api/payment/*`).
- **Requirement:** Parent ownership of child data is verified server-side (`child.parent_id == current_user.id`) before returning any analytics or summaries.
- **Requirement:** The Hermes `SOUL_PROMPT` is prepended server-side on every turn and cannot be overridden by client payloads.
- **Status:** ✅ Implemented in `Backend/core/access.py` and `hermes_agent_service.py`

### NFR-2: Offline-First CBT (Zero Data Loss)
- **Requirement:** When a CBT exam (custom or diagnostic) loads, the full question payload shall be persisted locally (IndexedDB on Web; local JSON/SharedPreferences on Flutter) before the countdown begins.
- **Requirement:** Every palette mutation (`Save & Next`, `Mark for Review`, `Clear Response`) and per-question `timeTaken` update shall write to local storage within 5ms.
- **Requirement:** If the device is offline at submission time, the payload shall be queued and uploaded automatically on next connectivity.
- **Status:** ✅ Web (IndexedDB). ⚠️ Flutter Diagnostic runner exists; CTG offline queue not yet implemented.

### NFR-3: Mathematical LaTeX Rendering
- **Requirement:** All question statements, solutions, and Hermes replies shall render `$...$` (inline) and `$$...$$` (display) LaTeX via KaTeX (web) or an equivalent Flutter math widget.
- **Requirement:** HTML tags (`<p>`, `<i>`, `<b>`, `<sub>`, `<sup>`) within question content shall be rendered correctly with sanitization (DOMPurify on Web).
- **Status:** ✅ Web (`LatexRenderer.tsx`). 🔲 Flutter — no math rendering package in `pubspec.yaml` yet; must add `flutter_math_fork` or `katex_flutter`.

### NFR-4: SSE Streaming (Doubt Solver)
- **Requirement:** The SSE stream from `POST /api/ai-hub/chat/stream` shall be consumed as a chunked HTTP stream. Each `data:` event carries `{ stage, delta }`. The UI shall append arriving deltas to a live buffer and render LaTeX incrementally.
- **Requirement:** The connection shall terminate gracefully on `data: [DONE]`.
- **Status:** ✅ Web (`src/lib/sse.ts`). 🔲 Flutter — Dio supports chunked streaming; SSE client not yet implemented.

### NFR-5: Rate Limiting & AI Cost Guardrails
- **Requirement:** The backend enforces 200 requests/minute globally via `RateLimitMiddleware`.
- **Requirement:** Per-student daily Hermes turn caps: `free` = 5 turns/day, `premium` = 50 turns/day. Caps are configurable via `/api/superadmin/system-config`.
- **Requirement:** Rolling memory compression (`MEMORY_ROLLUP_TURNS = 10`) limits LLM context window consumption.
- **Status:** ✅ Fully implemented in backend.

### NFR-6: Bilingual / 11-Language Support
- **Requirement:** The Hermes mentor (`POST /api/hermes/chat`) and daily summaries (`POST /api/hermes/summary/generate/{cid}`) shall support 11 languages: English, Hindi, Hinglish, Marathi, Tamil, Telugu, Punjabi, Bengali, Gujarati, Kannada, Malayalam.
- **Requirement:** Parent daily summaries shall default to the parent's preferred language stored from the onboarding preferences step.
- **Status:** ✅ Backend enforces language from request payload.

### NFR-7: Performance
- **Requirement:** Local CBT palette mutations shall complete within 5ms (local state only, no network call on each keypress).
- **Requirement:** Dashboard parallel-fetch: all 4 hydration calls shall be initiated simultaneously, not sequentially.
- **Requirement:** PYQ question list shall use a stable query key (exam + subject + chapter + filters) to cache results for 60 seconds before re-fetching.
- **Status:** ✅ Web. ⚠️ Flutter — existing dashboard sequential fetches need refactoring to `Future.wait`.

---

## 6. Out of Scope

The following items are explicitly outside the current project scope:

| Item | Reason |
| :--- | :--- |
| **iOS App Store deployment** | Flutter iOS target exists but not a current delivery objective |
| **Push notifications (FCM)** | Mentioned in preferences step; not implemented on any platform |
| **Offline LLM / on-device inference** | All AI runs server-side via Gemini API |
| **Social login (Google OAuth)** | Backend endpoint exists (`POST /api/auth/login/google`) but no frontend wiring |
| **Phone OTP verification** | Backend endpoint exists; web and Flutter screens exist but not wired to production SMS provider |
| **Multi-child accounts** | Current parent model supports one active child profile per parent session |
| **Windows / macOS / Web Flutter targets** | Only Android target is in scope |
| **SuperAdmin Flutter app** | SuperAdmin portal is web-only by design |
| **Mind maps / Study Center diagrams** | `mindmap_router.py` exists in backend; no frontend implementation planned in current scope |
| **Vector search / RAG generation** | Backend routers exist (`rag_router.py`, `vector_search_router.py`); not surfaced to end users in scope |
