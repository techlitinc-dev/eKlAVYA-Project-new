# Student Module — Practice & Quizzes

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Practice & Quizzes (Custom Test Generator, NTA CBT Practice, Mastery Quizzes, Daily Dose, Flashcard Self-Assessment & Homework) |
| **Persona** | Student |
| **Module ID** | `STU-08` |
| **Priority** | **P0** |
| **Dependencies** | `STU-02` (`02_STUDENT_DASHBOARD.md` — Daily Dose), `STU-04` (`04_STUDENT_ACADEMIC_PROFILE.md`), `STU-05` (`05_STUDENT_SUBJECTS_AND_SYLLABUS.md` — state machine), `STU-07` (`07_STUDENT_PYQS.md`); detailed runner specs shared with `STU-10` (Test Taking) and `STU-16` (Hermes Mastery Quiz) |
| **Current implementation status** | **Backend:** Fully implemented (CTG, RFC, Mastery Quiz, Daily Dose, Homework; legacy `/api/student/practice/quick` deprecated) · **Web:** Fully implemented · **Flutter:** **Mostly implemented** (`CtgController` with measured per-question timing, deadline persistence, offline submission queue & idempotent retry; `RevisionController` flashcards; Mastery Quiz in Mentor; Daily Dose in Dashboard — minor gaps in palette-status mapping, optimistic flashcard rollback & heuristic topper labels) |
| **Source files analysed** | `Backend/routers/{marks,hermes,student_dashboard}_router.py`, `Backend/models/marks_sathee_models.py`, `Backend/services/{cpyqb_ctg_service,mastery_quiz_service,rfc_notebook_assignment_service,micro_topic_service}.py`, `Frontend_Website/src/pages/student/{StudentTestsAndCbt,StudentRevisionAndTools,StudentMentor}.tsx`, `Android_App/lib/features/custom_test/presentation/{controllers/ctg_controller.dart,pages/{ctg_step1_page,ctg_step2_page,custom_test_runner_page,custom_test_report_card_page,homework_join_page}.dart}`, `Android_App/lib/features/custom_test/data/{datasources/{custom_test_remote_data_source,cbt_local_store}.dart,dtos/ctg_dtos.dart}`, `Android_App/lib/features/revision/presentation/controllers/revision_controller.dart`, `Android_App/lib/features/revision/data/datasources/revision_remote_data_source.dart` |

---

## B. Module Purpose

- **Why it exists:** Unifies all active-recall and quiz modalities available to a student — building custom timed tests (CTG), taking server-graded NTA-style practice tests, passing Mastery Gate Quizzes, completing the Daily Dose sprint, self-assessing Revision Flashcards, and submitting homework via join codes.
- **Problem it solves:** Ensures every practice format uses server-side grading, measured timing, offline-safe submission, and consistent mastery/XP updates without fabricating scores or duplicating backend endpoints.
- **Who uses it:** Authenticated students (parents create homework assignments; parents have read-only visibility into results).
- **Expected outcome:** Students can configure and complete practice tests of any length/duration, recover safely from process death or network loss, and see immediate, server-derived score, accuracy, and weak-topic feedback.

---

## C. Existing Application Analysis

### C.1 Practice Modalities & Ownership

| Modality | Backend router / service | Flutter surface | Detailed spec |
|---|---|---|---|
| **Custom Test Generator (CTG)** | `marks_router.py` (`/api/custom-test/*`) → `cpyqb_ctg_service.py` | `CtgStep1Page`, `CtgStep2Page`, `CustomTestRunnerPage`, `CustomTestReportCardPage` (`CtgController`) | This document (§E.1–E.4) |
| **Mastery Gate Quiz** | `hermes_router.py` (`/quiz/issue`, `/quiz/submit`) → `mastery_quiz_service.py`, `micro_topic_service.py` | `HermesMentorPage` quiz sheet | `STU-05` (state machine) & `STU-16` |
| **Daily Dose Sprint** | `marks_router.py` (`/targets/daily-dose*`) → `rfc_notebook_assignment_service.py` | `ChildDashboardPage` + `_DailyDoseSprintSheet` | `STU-02` (fix `timeTaken = 45`) |
| **Revision Flashcards (RFC)** | `marks_router.py` (`/rfc/*`) → `rfc_notebook_assignment_service.py` | `RevisionHubPage` (`RevisionController`) | This document (§E.5) + `STU-14` |
| **Homework Join & Submit** | `marks_router.py` (`/api/assignment/student/id/{code}*`) | `HomeworkJoinPage` (`CtgController` homework methods) | This document (§E.6) |
| **Legacy Quick Practice** | `student_dashboard_router.py` (`POST /api/student/practice/quick`) | Replaced by PYQ flow (GAP-031) | **Deprecated — do not use** |

### C.2 CTG Grading & Idempotency Rules (`cpyqb_ctg_service.py`)
- **Generation (`generate_custom_test`, line 563):** Selects questions matching `examId`, `subjectIds`, `chapterAllocations` (`questionCount` 1–50 per chapter), `difficulty` (`easy | medium | hard | mixed`), and optional `years`; computes `totalMarks = sum(correctMarks default 4)`; persists `custom_tests/{testId}` with `studentId` owner.
- **Grading (`evaluate_question_attempt`, lines 130–166):**
  - MCQ: correct → `+4` (or `correctMarks`); wrong → `-1` (or `negativeMarks`).
  - NAT: within tolerance → `+4`; wrong → `0` (no negative marking on NAT).
  - Unattempted → `0`.
- **Submission (`submit_custom_test`, lines 698–740):**
  - **Idempotent per `(testId, student_id)`:** `_find_attempt_by_test_student` returns the already-graded attempt on duplicate submit.
  - **Ownership:** If `custom_tests/{testId}.studentId != student_id` → `403 "This custom test belongs to another student."`.
  - Computes `score`, `attempted`, `correct`, `incorrect`, `unattempted`, `accuracy`, `percentile`, `subjectBreakdown`, `weakTopics`.
- **Report Card (`get_custom_test_analysis`, lines 915–927):** Verifies requester is owner/linked parent/admin. **Note:** `topperScore = int(total_marks * 0.95)` and `averageScore = int(total_marks * 0.42)` are **heuristic constants**, not real cohort aggregates (STU08-GAP-03).

### C.3 Existing Flutter CTG Runner (`ctg_controller.dart`)
- **Wizard:** `loadStep1()` → select exam & subjects → `goToStep2()` (`POST /step2`, defaults first 3 chapters to 5 questions each, suggested durations `[30, 45, 60, 90, 180]`) → `generateTest()` (`POST /generate` `201`).
- **Persistence & timing (NFR-2, F052/F053):**
  - Persists generated test via `CbtLocalStore.persistTest(data)` before starting countdown.
  - Stores absolute `deadlineAt` (survives process kill; auto-submits if `secondsLeft <= 0` on restore).
  - `_flushQuestionTime()` accumulates real per-question seconds into `_timeSpent` and persists it in `persistPaletteStateDebounced`.
- **NTA palette:** `CbtPaletteState { notVisited, unattempted, answered, markedForReview }` with `Save & Next`, `Mark for Review & Next`, `Clear Response`.
- **Offline queue:** On submit network failure, `queueSubmission(testId, payload)` sets `submissionQueuedOffline = true`; `retryPendingSubmission(testId)` replays safely against the backend idempotency guard.
- **Minor state-mapping gap:** `submitTest()` maps non-empty answers to `status: 'answered'` even when marked for review (`ctg_controller.dart:550-552`), rather than `'marked_for_review'` / `'answered_and_marked'`.

### C.4 Flashcard Mastery (`revision_controller.dart:201-218`)
- `markMastery(cardId, mastered: bool)` optimistically updates `masteryByCard[cardId]`, then calls `POST /api/rfc/mastery` (`masteryLevel: "mastered" | "needs_revision"`).
- On failure, it sets `masteryMessage = error.message` **without rolling back** the optimistic `masteryByCard` entry (STU08-GAP-02).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| CTG Step 1 (Exam & Subjects) | Pick target exam and ≥1 subject | Select exam + subject chips → Next | Validates selection before `/step2` | Fully implemented | `GET /api/custom-test/build/step1`, `POST /step2` | Student JWT | Seed from `practiceFocusProvider` (`STU-04`) |
| CTG Step 2 (Chapter Allocation) | Choose chapters, questions/chapter (1–50), duration (10–240m), difficulty | Adjust counts & duration → Generate | Shows total allocated questions; blocks empty allocation | Fully implemented | `POST /api/custom-test/generate` (`201`) | Student JWT | Verify 0-allocation guard in UI |
| NTA Practice Runner | Timed MCQ/NAT test with question palette | Answer, Save & Next, Mark for Review, Clear | Countdown auto-submits at 0; draft survives restart | Fully implemented | `POST /api/custom-test/submit` | Student self | Marked-for-review status flattened to `answered` |
| Offline Submission Queue | Queue submit payload on network failure | Retry when back online | Idempotent retry returns single graded attempt | Fully implemented | `CbtLocalStore` + idempotent `/submit` | Local + Student JWT | — |
| Custom Test Report Card | Score, accuracy, percentile, subject & weak-topic breakdown | View report after submit | Renders server analysis + estimated topper/average | Partially implemented | `GET /api/custom-test/analysis/{test_id}` | Owner / linked parent | Topper/average are heuristic constants (STU08-GAP-03) |
| Mastery Gate Quiz | 5-question server-graded topic quiz | Issue → answer → submit | ≥70% twice → MASTERED; 3 fails → Concept Wall | Fully implemented | `/api/hermes/quiz/issue`, `/quiz/submit` | Student JWT | Blocked on other topics during Concept Wall |
| Daily Dose Sprint | 5 daily high-yield questions | Answer → submit | Server XP + streak update | Partially implemented | `/api/targets/daily-dose*` | Student JWT | `timeTaken = 45` bug (`STU-02`) |
| Flashcard Flip & Self-Assessment | Flip front prompt → back formula → Got It / Review Again | Tap card → mark mastery | Persists `mastered` / `needs_revision` | Partially implemented | `/api/rfc/.../cards`, `POST /api/rfc/mastery` | Student JWT | No rollback of optimistic pill on failure |
| Homework Join & Submit | Enter 6-char code → solve → submit | Join → answer → submit | Graded with classroom rank/analytics | Fully implemented | `/api/assignment/student/id/{code}*`, `/submit` | Student JWT | Measured first-answer→submit time (clamped 5–900s) |

---

## E. Screen-by-Screen Documentation

### E.1 `CtgStep1Page` (`/child/tests/custom/step1`)
1. **Purpose:** Select exam and one or more subjects for a custom practice test.
2. **Entry point:** `ChildTestsHubPage` → `Create Custom Test`.
3. **Navigation:** Next → `/child/tests/custom/step2`; Back → `/child/tests`.
4. **Layout & controls:** Exam `GlassChip` list (`CTGExamSummary`), subject multi-select chips with `availableQuestions` count, error banner (`optionsError` / `chaptersError`), primary `Next` button.
5. **Validation:** Exam required; `selectedSubjectIds.isNotEmpty` (otherwise `"Select an exam and at least one subject."`).
6. **States:** `SkeletonLoader` while `isLoadingOptions`; `ErrorState` + retry on `optionsError`; empty catalog message if `exams.isEmpty`.
7. **Responsive & a11y:** 2-column subject grid on tablet; `Semantics(selected: ...)` on chips; ≥48dp targets.
8. **API:** `GET /api/custom-test/build/step1`, `POST /api/custom-test/build/step2`.

### E.2 `CtgStep2Page` (`/child/tests/custom/step2`)
1. **Purpose:** Allocate question counts per chapter and configure test parameters.
2. **Layout & controls:**
   - Header: `Custom Test • Step 2 of 2`, live `${state.totalAllocated} questions`.
   - Per-chapter `GlassCard`: chapter name, subject, `totalQuestions` available, question-count stepper (0 = excluded; 1–50).
   - Duration chips (`suggestedDurations`, default `suggestedDurations[1]` = 45 min; allowed 10–240 min).
   - Difficulty chips: `easy`, `mixed`, `medium`, `hard`.
   - `Generate Custom Test` button (`isGenerating`).
3. **Validation:** `totalAllocated >= 1`; per-chapter count `1..50`; warn if requested count > `availableQuestions` (backend caps to available).
4. **States:** Skeletons while chapters load; `generateError` banner + retry; disables Generate while `isGenerating`.
5. **API:** `POST /api/custom-test/generate` (`201 CTGGeneratedTestResponse`) → persists locally → `/child/tests/custom/runner`.

### E.3 `CustomTestRunnerPage` (`/child/tests/custom/runner`)
1. **Purpose:** Distraction-free timed NTA CBT practice (outside `ChildShellPage`).
2. **Layout:**
   - Top bar: test title, countdown timer (`mm:ss`, turns rose ≤ 60s), `Submit Test` button.
   - Main pane: `LatexRenderer` question statement, MCQ options / NAT keypad.
   - Bottom action bar: `Clear Response`, `Mark for Review & Next`, `Save & Next`.
   - Right/drawer palette: numbered grid color-coded by `CbtPaletteState` (never color alone — include legend labels).
3. **Behavior:**
   - Restores persisted test + palette + `_timeSpent` + `deadlineAt` on cold open via `restoreTestFromLocal(testId)`.
   - Flushes elapsed seconds on every navigation/submit; auto-submits when timer reaches 0.
4. **States:** Restored-from-local banner; submitting spinner; `submissionQueuedOffline` banner with `Retry Now`; `submitError` message.
5. **Accessibility:** Timer announced at 5m/1m remaining (not every second); palette buttons expose state (`"Question 4, answered and marked for review"`).

### E.4 `CustomTestReportCardPage` (`/child/tests/custom/report`)
1. **Purpose:** Display graded score and diagnostic breakdown.
2. **Layout:** Score hero (`score / totalMarks`, `accuracy%`, `percentile`), attempted/correct/incorrect/unattempted counts, `subjectBreakdown` bars, `weakTopics` list → CTAs (`Practice Weak PYQs`, `Ask Hermes`, `Revise Flashcards`, `Back to Tests`).
3. **Honesty requirement:** Label `topperScore` / `averageScore` as *"Estimated benchmark"* (since backend computes `0.95×` / `0.42×` constants) until real cohort stats exist.
4. **States:** `SkeletonLoader` while `isLoadingAnalysis`; `ErrorState` + retry on `analysisError`; queued-offline state if not yet graded.

### E.5 Flashcard Self-Assessment (`RevisionHubPage` — Flashcards tab)
1. **Purpose:** Active-recall formula/concept revision with spaced self-assessment.
2. **Layout:** Subject → Chapter deck selector; 3D flip card (`frontText` prompt → `backFormulaHtml` via `LatexRenderer` + `keyTakeaways`); deck progress (`masteredCount / totalCards`).
3. **Actions:** `Got It (Known)` → `POST /api/rfc/mastery { cardId, masteryLevel: "mastered" }`; `Review Again` → `masteryLevel: "needs_revision"`.
4. **States:** Deck skeleton / empty chapter / `deckError` retry; **rollback** optimistic pill if `markCardMastery` fails.

### E.6 `HomeworkJoinPage` (`/child/homework/join`)
1. **Purpose:** Join a parent/teacher assignment via 6-character code and submit answers.
2. **Layout:** 6-char uppercase code input → `Load Assignment` → assignment title/instructions + questions → `Submit Homework` → rank/score result.
3. **Validation:** Exactly 6 characters (`homeworkError = 'Enter the 6-character join code.'`).
4. **Timing:** Records `_hwStartedAt` and `_hwFirstAnswered[qid]` (clamped 5–900s per answered question).

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen |
|---|---|---|---|---|---|---|
| `GET` | `/api/custom-test/build/step1` | Student JWT | — | `200 CTGStep1Response` (`exams[]` → `subjects[]` with `availableQuestions`) | `401`, `403` | `CtgStep1Page` |
| `POST` | `/api/custom-test/build/step2` | Student JWT | `{ examId, subjectIds: List[str] (min 1) }` | `200 CTGStep2Response` (`chapters[]`, `suggestedTimeDurations`) | `401`, `403`, `422` | `CtgStep1Page` → Step 2 |
| `POST` | `/api/custom-test/generate` | Student JWT | `{ examId, title?, subjectIds[], chapterAllocations[{chapterId, questionCount 1..50}], durationMinutes 10..240, difficulty?, years? }` | `201 CTGGeneratedTestResponse` (`testId`, `totalQuestions`, `totalMarks`, `questions[]`) | `400`, `401`, `403`, `422` | `CtgStep2Page` |
| `POST` | `/api/custom-test/submit` | Student JWT (owner) | `{ testId, timeTakenSeconds ≥ 0, responses[{questionId, selectedOption?, numericalValue?, status, timeTaken ≥ 0}] }` | `200 CTGSubmitResponse` (`attemptId`, `score`, `accuracy`, `percentile`, `subjectBreakdown`, `weakTopics`) | `401`, **`403` (other student's test)**, `404`, `422` | `CustomTestRunnerPage` |
| `GET` | `/api/custom-test/analysis/{test_id}` | Student owner / linked parent / admin | Path `test_id` | `200` report card map (incl. heuristic `topperScore`, `averageScore`) | `401`, `403`, `404` | `CustomTestReportCardPage` |
| `POST` | `/api/hermes/quiz/issue` | Student JWT | `{ micro_topic_id, count }` | `200 MasteryQuizIssueResponse` | `401`, `403` (Concept Wall) | `HermesMentorPage` |
| `POST` | `/api/hermes/quiz/submit` | Student JWT | `{ attempt_id, answers[] }` | `200 MasteryQuizSubmitResponse` (`score_pct`, `passed`, `state`) | `400` expired, `401`, `404` | `HermesMentorPage` |
| `GET` / `POST` | `/api/targets/daily-dose`, `/daily-dose/submit` | Student JWT | See `STU-02` | `200` dose / graded XP | `401`, `403` | `ChildDashboardPage` |
| `GET` | `/api/rfc/subject/{subject_id}/chapter/{chapter_id}/cards` | Student self / linked parent | Path params | `200 FlashCardDeckResponse` (`totalCards`, `masteredCount`, `cards[]`) | `401`, `403` | `RevisionHubPage` |
| `POST` | `/api/rfc/mastery` | **Student JWT** | `{ cardId, masteryLevel: "mastered"\|"needs_revision" }` | `200` updated card map | `401`, `403`, `404`, `422` | `RevisionHubPage` |
| `GET` / `POST` | `/api/assignment/student/id/{code}`, `.../submit` | Student JWT | 6-char `code`; submit `{ timeTakenSeconds, responses[] }` | `200` assignment / graded rank | `400`, `401`, `403`, `404` | `HomeworkJoinPage` |

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant C as CtgController + CbtLocalStore
    participant API as FastAPI /api/custom-test/*
    participant FS as Firestore
    S->>C: Step 1 & Step 2 → Generate Test
    C->>API: POST /api/custom-test/generate
    API->>FS: Save custom_tests/{testId} (owner = studentId)
    API-->>C: 201 CTGGeneratedTestResponse
    C->>C: Persist test + deadlineAt locally; start timer & _flushQuestionTime()
    loop Each question
        S->>C: Answer / Save & Next / Mark for Review
        C->>C: Persist palette + answers + timeSpent (debounced)
    end
    S->>C: Submit (or timer = 0)
    C->>API: POST /api/custom-test/submit (measured timeTaken per question)
    alt Network failure
        C->>C: queueSubmission(testId) → retryPendingSubmission on reconnect
    end
    API->>FS: Idempotent per (testId, student_id); owner check (403)
    API-->>C: 200 CTGSubmitResponse
    C->>API: GET /api/custom-test/analysis/{testId}
    API-->>C: 200 Report Card (score, accuracy, weak topics)
```

---

## G. Database Documentation

| Collection | Verified fields / usage | Operation | Ownership |
|---|---|---|---|
| `custom_tests` | `testId`, `studentId`, `title`, `questionIds[]`, `totalMarks`, `durationMinutes`, `created_at` | Written on `/generate`; read on `/submit` & `/analysis` | Owning student; linked parent read |
| `custom_attempts` | `attemptId`, `testId`, `student_id`, `responses[]`, `score`, `accuracy`, `subjectBreakdown`, `weakTopics`, `timeTakenSeconds` | Written once per `(testId, student_id)` (idempotent) | Owning student; linked parent read |
| `mastery_quiz_attempts` | `attempt_id`, `micro_topic_id`, `questions` (with server answers), `expires_at`, `score_pct` | Issued & graded server-side | Student self |
| `micro_states/{child_id}/topics/{id}` | `state`, `consecutive_passes`, `consecutive_failures`, `wall_locked` | Updated by Mastery Quiz result | Student self |
| `rfc_mastery` | `{student_id, cardId, masteryLevel, updated_at}` | Upserted by `/api/rfc/mastery` | Student self |
| `assignments` | `joinCode`, `questions[]`, `submissions[]` | Read on join; appended on homework submit | Assigned student / parent creator |
| `error_notebook`, `daily_activity`, `hermes_gamification` | Mistakes & XP from CTG / Daily Dose / Mastery Quiz | Updated by backend grading services | Student self |

---

## H. Flutter Implementation Specification (No Code)

- **Reuse existing modules:** `features/custom_test/` (`CtgController`, `CbtLocalStore`, `ctg_dtos.dart`) and `features/revision/` (`RevisionController`, `revision_dtos.dart`) already implement the core flows — harden rather than rewrite.
- **Fix CTG status mapping:** In `CtgController.submitTest()` and `_advance()`, preserve `'marked_for_review'` / `'answered_and_marked'` (accepted by backend `cpyqb_ctg_service.py:742`) instead of collapsing all non-empty answers to `'answered'`.
- **Add Step 2 allocation guard:** Disable `Generate Custom Test` when `state.totalAllocated == 0` and clamp chapter steppers to `[0, c.totalQuestions]`.
- **Rollback flashcard optimism:** In `RevisionController.markMastery()`, revert `masteryByCard[cardId]` to its previous value on `ApiFailure` and show a retryable snackbar.
- **Honest benchmark labels:** In `CustomTestReportCardPage`, label `topperScore` / `averageScore` as *"Estimated benchmark"* until real cohort aggregates exist.
- **Practice Focus seeding:** Initialize `CtgStep1Page` selected exam/subjects from `practiceFocusProvider` (`STU-04`).
- **Shared CBT widgets:** Extract shared MCQ option tile, NAT keypad, and palette grid between `CustomTestRunnerPage` and `ChildTestRunnerPage` (`STU-10`) without merging their controllers.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add `totalAllocated == 0` guard & available-question clamp on `CtgStep2Page` | Cannot generate an empty custom test | `STU-01` |
| 2 | Preserve `marked_for_review` / `answered_and_marked` status in `CtgController.submitTest()` | Submitted palette statuses match NTA states | Step 1 |
| 3 | Seed CTG Step 1 exam/subjects from `practiceFocusProvider` | Custom test defaults to student's focus | `STU-04` |
| 4 | Verify `CbtLocalStore` owner-scoping on shared devices (`ownerId` check on restore/retry) | Student B cannot restore Student A's queued test | `STU-01` |
| 5 | Add rollback on failed `RevisionController.markMastery()` | Failed API call restores previous pill state + shows retry | Step 1 |
| 6 | Label CTG report `topperScore`/`averageScore` as estimated benchmarks | No misleading "real topper" claim | Step 1 |
| 7 | Extract shared `CbtQuestionPalette`, `NatKeypad`, `McqOptionTile` widgets | Reused by CTG & Diagnostic runners (`STU-10`) | Step 2 |
| 8 | Cross-link Report Card weak topics → filtered PYQs (`STU-07`) & Hermes (`STU-16`) | One-tap remediation from weak topics | `STU-07`, `STU-16` |
| 9 | Apply Light Lavender Luxury theme, tablet split runner & semantics | AA contrast; palette states have text/icon cues | Phase 5 theme |
| 10 | Execute timing, offline-queue, idempotency, RBAC & E2E CTG tests (§J) | All §J criteria pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Generate CTG with 2 subjects, 3 chapters × 5 Qs, 45 min, mixed | Positive | `201` returns 15 questions; persisted locally before runner starts |
| Try to generate CTG with 0 allocated questions | Negative | Generate button disabled / blocked; zero API call |
| Select `easy` / `hard` / `years: "2023,2024"` | Filter accuracy | Returned questions match requested difficulty/year filters |
| Spend 12s on Q1, 48s on Q2, switch back to Q1 for 5s | Timing | Q1 `timeTaken` ≈ 17s, Q2 ≈ 48s (accumulated, never constant) |
| Kill app mid-test with 10m left; relaunch after 2m | Persistence | Restores same test, answers, palette & `_timeSpent`; countdown resumes at ~8m |
| Relaunch after `deadlineAt` has passed | Auto-submit | Immediately submits stored answers once |
| Submit CTG offline → reconnect → retry | Offline queue | Payload queued; retry returns graded attempt; no duplicate attempt created |
| Submit same `testId` twice | Idempotency | Backend returns identical `attemptId`/`score`; no duplicate grading |
| Student B submits Student A's `testId` | RBAC | Backend returns `403 This custom test belongs to another student.` |
| Answer wrong MCQ (-1) vs wrong NAT (0) vs unattempted (0) | Grading | Score, correct/incorrect/unattempted counts match backend rules |
| Mark question for review with an answer selected | NTA state | Submitted `status` is `answered_and_marked` / `marked_for_review`; answer still graded |
| Mark flashcard `mastered` while offline | Rollback | Optimistic pill reverts on failure; error snackbar shown |
| Concept Wall active → issue quiz on another topic | RBAC / state | Backend returns `403`; UI directs student to locked topic remediation |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | Runner palette & keypad fit without overflow; timer announcements polite |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU08-GAP-01 (P2 — NTA review status flattened):** `ctg_controller.dart:550-552` maps every non-empty response to `status: 'answered'`, discarding `markedForReview` even though backend `evaluate/submit` accepts `answered_and_marked` (`cpyqb_ctg_service.py:742`).
2. **STU08-GAP-02 (P2 — optimistic flashcard state not rolled back):** `revision_controller.dart:201-217` leaves `masteryByCard[cardId]` updated when `POST /api/rfc/mastery` fails.
3. **STU08-GAP-03 (P2 — heuristic topper/average benchmarks):** `cpyqb_ctg_service.py:926-927` computes `topperScore = int(total_marks * 0.95)` and `averageScore = int(total_marks * 0.42)` rather than real cohort statistics; UI must label them as estimates.
4. **STU08-GAP-04 (P2 — Daily Dose timing):** Dashboard Daily Dose submits hardcoded `timeTaken = 45` (`STU02-GAP-02`), unlike CTG/Homework which measure real time.
5. **STU08-GAP-05 (P3 — deprecated Quick Practice endpoint):** `POST /api/student/practice/quick` is marked deprecated (`student_dashboard_router.py`); mobile must use PYQ practice (`STU-07`) or CTG instead.

### Recommendations (Not Confirmed Bugs)
- Share stateless CBT sub-widgets (palette, keypad, option tiles) between CTG and Diagnostic Tests while keeping separate controllers and draft keys per `testId`.
- Scope `CbtLocalStore` pending submissions strictly by `ownerId` so shared family devices never submit one student's queued test under another student's token.
