# Eklavya Android App — Backend API Inventory & User Flow Mapping

> **Task 1.1 Deliverable** for [PHASE_01_ANALYSIS_PROJECT_SETUP.MD](../PHASE_01_ANALYSIS_PROJECT_SETUP.MD)
> **Canonical Sources:** [endpoints.md](../../../endpoints.md) (Domains 1–18, lines 55–1261) · [Backend/userflow.md](../../../Backend/userflow.md) (Flows 1–10) · [Backend/routers](../../../Backend/routers) · [Frontend_Website/src](../../../Frontend_Website/src) · [routes.dart](../../../Android_App/lib/router/routes.dart)

---

## 1. Scope, Auth Conventions & Discrepancy Notes

- **Canonical Endpoint Count:** **139** endpoints across Domains 1–18 of `endpoints.md` (137 explicit `METHOD /path` definitions plus `GET /api/onboarding/preferences` and `PUT /api/onboarding/preferences` documented in `endpoints.md` §4.1).
- **Out of Scope (Mobile App):** All `/api/superadmin/*` endpoints (`Backend/routers/superadmin_router.py`) are web-only governance surfaces (`get_current_superadmin`) and are excluded from the Android application. (Web landing fetches `GET /api/superadmin/public-stats` publicly; mobile does not require SuperAdmin auth.)
- **Auth Token & Dependency Mapping (`Backend/routers/`):**
  - `public` — No `Authorization` header required (note: registration, login, plan listing, `/verify/email/confirm`, and `omr/evaluate` spec).
  - `parent` — Requires Parent Firebase/JWT Bearer token (e.g., `get_current_parent_testing`, `/api/auth/me`, parent summary/overview/weekly, `POST /api/parent/goals/{child_id}` scoped to linked child).
  - `student` — Requires Child/Student JWT Bearer token (`resolve_student_actor` rejects non-`student` tokens with HTTP `403`, or `POST /api/hermes/chat` / student session).
  - `parent|student` — Accepts either a Student JWT (acting as self) or a Parent JWT authorized over the linked `student_id`/`child_id` (`resolve_acting_user` with optional `?student_id=`, `get_current_user`, or `get_verified_principal`).
  - `parent|student|superadmin` — General authenticated `get_current_user` / `get_verified_principal` routes; `POST /api/assignment/teacher/create` enforces `require_assignment_creator` (`superadmin` only per `Backend/routers/marks_router.py:155-173`, though documented under Domain 9 for teacher/parent flows).
- **Important Route Prefix Note:** `Backend/main.py:385-395` mounts `verification_router` **twice**: unprefixed (`/verify/*`, matching `endpoints.md` §3.4 and Flutter legacy config) and `/api`-prefixed (`/api/verify/*`, used by `LandingAndAuth.tsx`).

---

## 2. Canonical Endpoint Inventory (by Domain)

### 2.1 Health & System Metadata (2)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /health` | `public` | None (`§2.1`) | `{ status, service }` | `pages/SuperAdminPortal.tsx`, `superadmin/pages/SuperAdminDashboard.tsx` (status badge) |
| `GET /` | `public` | None (`§2.2`) | `{ name, version, status, documentation: { swagger, redoc } }` | — (Not called by web UI) |

### 2.2 Authentication, Verification & Session Management (18)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/auth/register/simple` | `public` | Body: `{ name, email_address, password, repeat_password, mobile_number }` (`§3.1`) | `201`: `{ parent_id, email, phone, verification_required, message }` | `pages/LandingAndAuth.tsx` |
| `POST /api/auth/register/parent/email` | `public` | Body: `{ name, email, password, phone }` (`§3.2`) | `201`: `{ parent_id, email, verification_required, ... }` | — (Web uses `/register/simple`) |
| `POST /api/auth/register/parent/phone` | `public` | Body: `{ name, phone }` (`§3.3`) | `201`: `{ parent_id, phone, verification_required, ... }` | — |
| `POST /api/auth/register/parent/google` | `public` | Body: `{ id_token }` (`§3.3`) | `201`: `{ parent_id, email, token, ... }` | — |
| `POST /verify/email/send` | `parent` | Body: `{ email }` (`§3.4`; also mounted at `/api/verify/email/send`) | `{ message, expires_in, ... }` | `pages/LandingAndAuth.tsx` (calls `/api/verify/email/send`) |
| `POST /verify/email/confirm` | `public` | Body: `{ email, code }` (`§3.4`; also mounted at `/api/verify/email/confirm`) | `{ verified, email, message }` | `pages/LandingAndAuth.tsx` (calls `/api/verify/email/confirm`) |
| `POST /verify/phone/send` | `parent` | Body: `{ phone }` (`§3.4`; also mounted at `/api/verify/phone/send`) | `{ message, expires_in, ... }` | `pages/LandingAndAuth.tsx` (calls `/api/verify/phone/send`) |
| `POST /verify/phone/confirm` | `parent` | Body: `{ phone, otp }` (`§3.4`; also mounted at `/api/verify/phone/confirm`) | `{ verified, phone, message }` | `pages/LandingAndAuth.tsx` (calls `/api/verify/phone/confirm`) |
| `POST /api/auth/login/email` | `public` | Body: `{ email, password }` (`§3.5`) | `{ token, refresh_token, parent_id, email, phone, expires_in }` | `pages/LandingAndAuth.tsx` |
| `POST /api/auth/login/phone` | `public` | Body: `{ phone, otp }` / Firebase phone token (`§3.6`) | `{ token, refresh_token, parent_id, ... }` | — |
| `POST /api/auth/login/google` | `public` | Body: `{ id_token }` (`§3.6`) | `{ token, refresh_token, parent_id, email, ... }` | — |
| `POST /api/auth/login/child` | `public` | Body: `{ username, password }` (`§3.7`; web accepts email/username identifier) | `{ token, refresh_token, student_id, username, name, is_student: true, expires_in }` | `pages/LandingAndAuth.tsx` |
| `GET /api/auth/me` | `parent` | `Authorization: Bearer <parent_token>` (`§3.8`) | `{ parent_id, email, name, phone, ... }` | — (Web hydrates from login + `/api/parent/children`) |
| `GET /api/auth/me/child` | `student` | `Authorization: Bearer <child_token>` (`§3.8`) | `{ student_id, username, name, parent_id, ... }` | — |
| `POST /api/auth/token/refresh` | `public` (refresh token) | Body: `{ refresh_token }` (`§3.8`) | `{ token, refresh_token, expires_in }` | `lib/api.ts` (Axios 401 interceptor) |
| `POST /api/auth/token/refresh/child` | `public` (refresh token) | Body: `{ refresh_token }` (`§3.8`) | `{ token, refresh_token, expires_in }` | `lib/api.ts` (Axios 401 interceptor) |
| `POST /api/auth/logout` | `parent` | `Authorization: Bearer <parent_token>` (`§3.8`) | `{ message }` | `components/LogoutButton.tsx` |
| `POST /api/auth/logout/child` | `student` | `Authorization: Bearer <child_token>` (`§3.8`) | `{ message }` | `components/LogoutButton.tsx` |

### 2.3 Onboarding, Child Profile & Exam Selection (12)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/onboarding/preferences` | `parent` | Query: `parent_id`; Body: `{ language, email_notifications, sms_notifications, push_notifications, teaching_involvement }` (`§4.1`) | `{ parent_id, language, email_notifications, ... }` | `pages/LandingAndAuth.tsx` |
| `GET /api/onboarding/preferences` | `parent` | Query: `parent_id` (`§4.1` compound note) | `{ parent_id, language, email_notifications, ... }` | `pages/LandingAndAuth.tsx` |
| `PUT /api/onboarding/preferences` | `parent` | Query: `parent_id`; Body: preferences fields (`§4.1` compound note) | `{ parent_id, language, ... }` | `pages/LandingAndAuth.tsx` |
| `POST /api/onboarding/child` | `parent` | Query: `parent_id`; Body: `{ name, age, grade, current_level, username, password }` (`§4.2`) | `201`: `{ child_id, parent_id, name, age, grade, current_level, username, created_at, updated_at }` | `pages/LandingAndAuth.tsx` |
| `GET /api/onboarding/child` | `parent` | Query: `parent_id` (`§4.2`) | Child profile object / array `{ child_id, name, grade, current_level, ... }` | `pages/LandingAndAuth.tsx` |
| `PUT /api/onboarding/child/{child_id}` | `parent` | Path: `child_id`; Body: partial child profile fields (`§4.2`) | Updated child profile JSON | — |
| `DELETE /api/onboarding/child/{child_id}` | `parent` | Path: `child_id` (`§4.2`) | Deletion confirmation JSON | — |
| `GET /api/onboarding/exams/available` | `public` | None (`§4.3`) | `{ exams: [{ exam_type, exam_name, available_dates, subjects }] }` | `pages/LandingAndAuth.tsx`, `pages/ParentPortal.tsx` |
| `POST /api/onboarding/exam/select` | `parent` | Query: `parent_id, child_id`; Body: `{ exam_type, exam_date, subject_preferences }` (`§4.4`) | `201`: `{ child_id, exam_type, exam_date, subject_preferences }` | `pages/LandingAndAuth.tsx`, `pages/ParentPortal.tsx` |
| `GET /api/onboarding/exam/preferences` | `parent` | Query: `parent_id, child_id` (`§4.4`) | `{ exam_type, exam_date, subject_preferences }` | `pages/ParentPortal.tsx` |
| `PUT /api/onboarding/exam/preferences` | `parent` | Query: `parent_id, child_id`; Body: updated `{ subject_preferences, ... }` (`§4.4`) | `{ exam_type, subject_preferences }` | `pages/ParentPortal.tsx` |
| `GET /api/onboarding/status` | `parent` | Query: `parent_id` (`§4.4`) | `{ preferences_completed, child_created, exam_selected, onboarding_complete }` | `pages/LandingAndAuth.tsx` |

### 2.4 Hermes 1-to-1 Socratic AI Mentor & Micro-Topic State Machine (15)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/hermes/admin/seed-topics` | `parent|student|superadmin` | None / optional body (`§5.1`, `get_verified_principal`) | `{ already_seeded, micro_topics_count, exams }` | `pages/LandingAndAuth.tsx` |
| `POST /api/hermes/chat` | `student` (`get_current_user`) | Body: `{ message, session_id, micro_topic_id, language }` (`§5.2`) | `{ session_id, answer, language, micro_topic_id, concept_wall_locked, ... }` | `pages/student/StudentMentor.tsx` |
| `GET /api/hermes/sessions` | `parent|student` | None (`§5.3`) | `{ sessions: [...] }` | — |
| `GET /api/hermes/sessions/{session_id}/messages` | `parent|student` | Path: `session_id` (`§5.3`) | Ordered list `[{ role: "student"|"hermes", content, created_at }]` | — |
| `POST /api/hermes/sessions/{session_id}/end` | `parent|student` | Path: `session_id` (`§5.3`) | Session summary / end status | — |
| `POST /api/hermes/quiz/attempt` | `parent|student` | Body: `{ micro_topic_id, score_pct, total_questions }` (`§5.4`) | `{ micro_topic_id, topic_name, previous_state, new_state, passed, consecutive_passes, consecutive_failures, concept_wall_locked }` | — (Web uses `/api/hermes/quiz/issue` + `/submit`) |
| `GET /api/hermes/topics` | `parent|student` | Optional filters (`§5.5`) | Micro-topics catalog with subject/chapter metadata | `pages/student/StudentMentor.tsx` |
| `GET /api/hermes/progress` | `parent|student` | Optional `student_id` (`§5.5`) | Micro-topic state progress (`UNTOUCHED`, `LEARNING`, `MASTERED`) | — |
| `POST /api/hermes/summary/generate/{child_id}` | `parent` (`get_current_user`) | Path: `child_id`; Query: `?date=YYYY-MM-DD` (`§5.6`) | Idempotent localized daily summary | `pages/ParentPortal.tsx` |
| `GET /api/hermes/summary/{child_id}` | `parent|student` | Path: `child_id`; Query: `date, audience=student|parent` (`§5.6`) | `{ summary, date, language, audience, ... }` | `pages/ParentPortal.tsx` |
| `GET /api/hermes/today` | `student` (`get_current_user`) | None (`§5.6`) | `{ exam_countdown, suggested_micro_topics, concept_wall, streak_days, xp, daily_chat_usage }` | `pages/student/StudentDashboard.tsx`, `components/AppShell.tsx` |
| `GET /api/hermes/gamification` | `student` (`get_current_user`) | None (`§5.6`) | `{ xp, streak_days, badges, counters }` | — |
| `GET /api/hermes/score-prediction` | `student` (`get_current_user`) | None (`§5.6`) | `{ predicted_total, total_low, total_high, subject_breakdown }` | `pages/student/StudentDashboard.tsx` |
| `GET /api/hermes/parent/overview` | `parent` (`get_current_user`) | Query: `child_id` (`§5.6`) | `{ activity_7d, syllabus_progress, attention_flags }` | `pages/ParentPortal.tsx` |
| `GET /api/hermes/parent/weekly` | `parent` (`get_current_user`) | Query: `child_id, date=YYYY-MM-DD` (`§5.6`) | `{ daily_breakdown, narrative_summary }` | `pages/ParentPortal.tsx` |

### 2.5 CPYQB (Chapter-wise PYQ Bank) & Practice Mode (3)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/cpyqb/exam/{exam_id}/subject/{subject_id}/chapter/{chapter_id}/topic/{topic_id}/questions` | `parent|student` (`resolve_acting_user`) | Path IDs; Query: `pyqFilter, years, qType, difficulty, revisionZone, offset, limit, student_id` (`§6.1`) | `{ status, code, message, totalCount, questions: [...] }` (`PYQQuestionListResponse`) | — (Web uses flat `GET /api/cpyqb/questions`) |
| `GET /api/cpyqb/questions` | `parent|student` (`resolve_acting_user`) | Query: `examId, subjectId, chapterId, topicId, pyqFilter, years, qType, difficulty, revisionZone, offset, limit, student_id` (`§6.2`) | `{ status, code, message, totalCount, questions: [...] }` (`PYQQuestionListResponse`) | `pages/student/StudentPyqAndNcert.tsx` |
| `POST /api/solving-modes/practice/start` | `student` (`resolve_student_actor`) | Query: optional `student_id`; Body: `{ questionId, selectedOption, numericalAnswer, timeSpentSeconds, mistakeTag }` (`§6.3`) | `{ status, code, message, questionId, isCorrect, correctOption, correctNumericalAnswer, marksAwarded, solutionHtml }` | `pages/student/StudentPyqAndNcert.tsx` |

### 2.6 CTG (Custom Test Generator) & CBT Engine (5)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/custom-test/build/step1` | `student` (`resolve_student_actor`) | Optional query `student_id` (`§7.1`) | `{ status, code, exams: [{ id, name, subjects: [{ id, name, availableQuestions }] }] }` | — (Web sends exam/subjects directly to `/generate`; Android `AppRoutes.childCtgStep1`) |
| `POST /api/custom-test/build/step2` | `student` (`resolve_student_actor`) | Body: `{ examId, subjectIds }` (`§7.2`) | `{ status, code, chapters: [{ id, name, subject, totalQuestions }] }` | — (Android `AppRoutes.childCtgStep2`) |
| `POST /api/custom-test/generate` | `student` (`resolve_student_actor`) | Body: `{ examId, title, subjectIds, chapterAllocations: [{ chapterId, questionCount }], ... }` (`§7.3`) | `201`: `{ status, code, message, testId, title, examId, durationMinutes, totalQuestions, totalMarks, questions }` | `pages/student/StudentTestsAndCbt.tsx` |
| `POST /api/custom-test/submit` | `student` (`resolve_student_actor`) | Body: `{ testId, timeTakenSeconds, responses: [{ questionId, selectedOption, numericalValue, status, timeTaken }] }` (`§7.4`) | `{ status, code, message, attemptId, testId, totalMarks, score, totalQuestions, attempted, correct, incorrect, unattempted }` | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/custom-test/analysis/{test_id}` | `parent|student` (`get_verified_principal`) | Path: `test_id` (`§7.5`) | `{ status, code, data: { attemptId, testId, testTitle, studentScore, totalMarks, topperScore, averageScore, ... } }` | `pages/student/StudentTestsAndCbt.tsx` |

### 2.7 RFC (Revision Flash Cards) & Formula Deck (3)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/cards` | `parent|student` (`resolve_acting_user`) | Path: `subject_id, chapter_id`; Query: optional `student_id` (`§8.1`) | `{ status, code, subjectId, chapterId, totalCards, masteredCount, needsRevisionCount, cards }` | `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/rfc/subject/{subject_id}/chapter/{chapter_id}/card/{card_id}` | `parent|student` (`resolve_acting_user`) | Path: `subject_id, chapter_id, card_id` (`§8.2`) | Single flashcard detail JSON | — |
| `POST /api/rfc/mastery` | `student` (`resolve_student_actor`) | Body: `{ cardId, masteryLevel }` (`§8.3`) | `{ status, code, message, data: { cardId, userMasteryLevel } }` | `pages/student/StudentRevisionAndTools.tsx` |

### 2.8 Smart Notebooks & Automated Error Notebook (7)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/notebook` | `student` (`resolve_student_actor`) | Body: `{ title, colorHex, subjectId }` (`§9.1`) | `201`: `{ notebookId, title, colorHex, subjectId, questionCount, isPinned, isArchived, createdAt }` | `pages/student/StudentPyqAndNcert.tsx`, `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/notebook/smart` | `parent|student` (`resolve_acting_user`) | Query: `includeArchived` (bool), optional `student_id` (`§9.2`) | List/envelope of smart notebooks | — (Web calls `GET /api/notebook`) |
| `PATCH /api/notebook/{notebook_id}` | `student` (`resolve_student_actor`) | Path: `notebook_id`; Body: `{ title, isPinned, isArchived }` (`§9.3`) | Updated notebook metadata JSON | `pages/student/StudentPyqAndNcert.tsx`, `pages/student/StudentRevisionAndTools.tsx` |
| `POST /api/notebook/question` | `student` (`resolve_student_actor`) | Body: `{ questionId, notebookIds, studentNote }` (`§9.4`) | Bookmark link confirmation | `pages/student/StudentPyqAndNcert.tsx` |
| `GET /api/notebook/{notebook_id}/questions` | `parent|student` (`resolve_acting_user`) | Path: `notebook_id`; Query: optional `student_id` (`§9.5`) | List of bookmarked questions + student notes | `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/notebook/errors` | `parent|student` (`resolve_acting_user`) | Query: filters, pagination, optional `student_id` (`§9.6`) | `{ success, status, totalCount, page, items: [{ errorId, questionId, testName, subject, chapter, ... }] }` | `pages/student/StudentRevisionAndTools.tsx` |
| `POST /api/notebook/errors/{error_id}/resolve` | `student` (`resolve_student_actor`) | Path: `error_id` (`§9.7`) | Resolution confirmation JSON | `pages/student/StudentRevisionAndTools.tsx` |

### 2.9 Homework Assignments & Classroom Analytics (4)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/assignment/teacher/create` | `superadmin` (`require_assignment_creator`) | Body: `{ title, subjectId, questionIds, dueDate, timeLimitMinutes }` (`§10.1`) | `201`: `{ status, code, message, assignmentId, joinCode, shareUrl, title, ... }` | `superadmin/api.ts` |
| `GET /api/assignment/student/id/{identifier}` | `parent|student` (`get_verified_principal`) | Path: `identifier` (6-char `joinCode` or `assignmentId`) (`§10.2`) | Assignment metadata + questions JSON | `pages/ParentPortal.tsx`, `pages/student/StudentTestsAndCbt.tsx` |
| `POST /api/assignment/student/id/{identifier}/submit` | `student` (`resolve_student_actor`) | Path: `identifier`; Body: `{ timeTakenSeconds, responses: [{ questionId, selectedOption, timeTaken }] }` (`§10.3`) | `{ status, code, message, data: { submissionId, studentId, score, totalMarks, correct, incorrect, timeTakenSeconds } }` | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/assignment/student/id/{identifier}/analysis` | `parent|student` (note: router leaves open; treat as authenticated) | Path: `identifier` (`§10.4`) | `{ status, code, assignmentId, title, joinCode, totalSubmissions, averageScore, highestScore, averageTimeSeconds }` | — |

### 2.10 Daily Goals, Activity Heatmap, Daily Dose & Weekly Leagues (5)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/targets/update` | `student` (`resolve_student_actor`) | Body: `{ dailyTargetQuestions }` (`§11.1`) | Updated target confirmation | `pages/student/StudentDashboard.tsx` |
| `GET /api/targets/heatmap` | `parent|student` (`resolve_acting_user`) | Query: `month=YYYY-MM`, optional `student_id` (`§11.2`) | `{ status, code, month, dailyTargetQuestions, days: [{ date, solvedCount, targetMet }] }` | `pages/student/StudentDashboard.tsx` |
| `GET /api/targets/daily-dose` | `parent|student` (`resolve_acting_user`) | Query: optional `student_id` (`§11.3`) | Daily curated question set | `pages/student/StudentDashboard.tsx` |
| `POST /api/targets/daily-dose/submit` | `student` (`resolve_student_actor`) | Body: `{ date, responses: [{ questionId, selectedOption }] }` (`§11.3`) | `{ correct, incorrect, pointsEarned, weeklyPointsTotal }` | `pages/student/StudentDashboard.tsx` |
| `GET /api/leaderboard/achievements` | `parent|student` (`resolve_acting_user`) | Query: optional `student_id` (`§11.4`) | `{ status, code, currentLeague, userRank, totalCompetitors, weeklyPoints, nextLeagueThreshold, topRankers }` | `pages/student/StudentDashboard.tsx` |

### 2.11 NEET NCERT Line-by-Line Modules (1)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/neet/ncert/subject/{subject_id}/modules` | `parent|student` (`resolve_acting_user`) | Path: `subject_id`; Query: optional `student_id` (`§12.1`) | `{ status, code, subjectId, modules: [{ moduleId, subjectId, book, chapterId, chapterName, ... }] }` | `pages/student/StudentPyqAndNcert.tsx` |

### 2.12 AI Hub — OCR, SSE Streaming, Similar Questions, Rank, Cutoffs & OMR (6)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/ai-hub/vision/ocr` | `public` (no auth dep in `sathee_ai_router.py`; send student token from app) | Multipart `file` / image upload (`§13.1`) | `{ success, status, message, ocrText }` | `pages/student/StudentMentor.tsx` |
| `POST /api/ai-hub/chat/stream` | `public` (no auth dep in `sathee_ai_router.py`; send student token from app) | Body: `{ query, subject, exam, language, conversationId, mode }` (`§13.2`) | `text/event-stream` SSE chunks (`data:` frames with `token`, `done`) | `lib/sse.ts` -> `pages/student/StudentMentor.tsx` |
| `POST /api/ai-hub/qa/generate-similar-questions` | `parent|student` (`get_verified_principal`) | Body: `{ questionText, subject, topic, difficulty, count }` (`§13.3`) | `{ success, status, message, questions: [{ id, questionText, ... }] }` | `pages/student/StudentPyqAndNcert.tsx` |
| `POST /api/ai-hub/rank/predict` | `parent|student` (`get_verified_principal`) | Body: `{ exam, rawMarks, maxMarks, category, state, shiftDifficulty, session }` (`§13.4`) | `{ success, status, message, exam, predictedPercentile, predictedAIR, airRange: { min, max }, category, ... }` | `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/ai-hub/colleges/cutoffs` | `parent|student` (`get_verified_principal`) | Query filters (`exam`, `category`, `state`, `branch`, `college_id`) (`§13.5`) | `{ success, status, message, data: { id, name, exam, nirfRank, state, ... } }` (or list) | `pages/student/StudentRevisionAndTools.tsx` |
| `POST /api/ai-hub/omr/evaluate` | `student` (spec `§13.6`; *not wired in `sathee_ai_router.py`*) | OMR image / sheet payload (`§13.6`) | `{ success, status, message, templateId, detectedRollNumber, confidenceScore, totalBubblesDetected, totalAttempted, ... }` | — (Not wired on web or backend router yet) |

### 2.13 Study Center & AI Learning Journey (11)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/study-center/topics` | `parent|student` (`get_current_user`) | Query: `student_id, subject` (optional) (`§14`) | List of syllabus topics with completion % | — (Web uses `/api/study-materials/resolve`) |
| `GET /api/study-center/topics/{topic_id}` | `parent|student` (`get_current_user`) | Path: `topic_id` (`§14`) | Detailed topic metadata JSON | — |
| `GET /api/study-center/materials/{topic_id}` | `parent|student` (`get_current_user`) | Path: `topic_id` (`§14`) | AI revision notes (Markdown), mind map, teaching examples | — |
| `POST /api/study-center/materials/generate` | `parent|student` (`get_current_user`) | Body: `{ student_id, topic_id, material_type }` (`§14`) | Generated learning materials envelope | — |
| `GET /api/study-center/mindmap/{topic_id}` | `parent|student` (`get_current_user`) | Path: `topic_id` (`§14`) | Mind map nodes & edges JSON | — |
| `GET /api/study-center/teach/{topic_id}` | `parent|student` (`get_current_user`) | Path: `topic_id` (`§14`) | Step-by-step concept teaching content | — |
| `POST /api/study-center/progress/start` | `student` (`get_current_user`) | Body: `{ student_id, topic_id, topic_name, subject }` (`§14`) | Started study session record | — |
| `POST /api/study-center/progress/complete` | `student` (`get_current_user`) | Body: `{ student_id, topic_id, session_id }` (`§14`) | Updated completion status | — |
| `GET /api/study-center/progress/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§14`) | Study hours & topic completion counts | — |
| `GET /api/study-center/journey/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§14`) | Next recommended topics in sequence | — |
| `GET /api/study-center/parent-progress/{child_id}` | `parent` (`get_current_user`) | Path: `child_id` (`§14`) | Parent summary of child's Study Center progress | — |

### 2.14 Diagnostic Tests & Test Lifecycle Management (11)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/diagnostic-test/generate` | `parent|student` (`get_current_user`) | Generation params (`child_id`, `exam_type`, etc.) (`§15`) | Full generated 200-question diagnostic test | — |
| `POST /api/diagnostic-test/generate-async` | `parent|student` (`get_current_user`) | Generation params (`§15`) | `{ job_id, status }` | — |
| `GET /api/diagnostic-test/generation/status/{job_id}` | `parent|student` (`get_current_user`) | Path: `job_id` (`§15`) | Async job progress & resulting `test_id` | — |
| `POST /api/diagnostic-test/schedule` | `parent|student` (`get_current_user`) | Body: `{ child_id, exam_type, scheduled_date, test_id }` (`§15`) | Scheduled diagnostic test confirmation | — |
| `GET /api/diagnostic-test/{test_id}` | `parent|student` (`get_current_user`) | Path: `test_id` (`§15`) | Full test with sections and questions | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/diagnostic-test/{test_id}/metadata` | `parent|student` (`get_current_user`) | Path: `test_id` (`§15`) | Test metadata without questions | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/diagnostic-test/student/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§15`) | List of all diagnostic tests for student | `pages/ParentPortal.tsx`, `pages/student/StudentDashboard.tsx`, `pages/student/StudentTestsAndCbt.tsx` |
| `POST /api/diagnostic-test/{test_id}/start` | `student` (`get_current_user`) | Path: `test_id`; Body: `{ student_id }` (`§15`) | Started attempt state + start timestamp | `pages/student/StudentDashboard.tsx`, `pages/student/StudentTestsAndCbt.tsx` |
| `POST /api/diagnostic-test/{test_id}/submit` | `student` (`get_current_user`) | Path: `test_id`; Body: `{ test_id, student_id, answers, time_taken, submission_time }` (`§15`) | Graded submission summary & scores | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/diagnostic-test/{test_id}/results` | `parent|student` (`get_current_user`) | Path: `test_id` (`§15`) | Detailed score report & section breakdown | `pages/student/StudentTestsAndCbt.tsx` |
| `GET /api/diagnostic-test/{test_id}/status` | `parent|student` (`get_current_user`) | Path: `test_id` (`§15`) | `{ status: "pending"|"in_progress"|"completed"|"expired" }` | — |

### 2.15 Adaptive Study Schedule & Progress Tracking (8)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/schedule/generate` | `parent|student` (`get_current_user`) | Body: `{ student_id, analytics_id, exam_type, exam_date, daily_study_hours }` (`§16`) | Generated multi-day adaptive study schedule | `services/scheduleApi.ts` -> `pages/parent/ScheduleGeneratePage.tsx`, `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/schedule/{schedule_id}` | `parent|student` (`get_current_user`) | Path: `schedule_id` (`§16`) | Complete day-by-day study schedule | `services/scheduleApi.ts` -> `pages/schedule/DayDetailPage.tsx`, `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/schedule/student/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§16`) | Active schedule for student | `services/scheduleApi.ts` -> `pages/student/ChildSchedulePage.tsx`, `pages/parent/ParentScheduleViewerPage.tsx` |
| `GET /api/schedule/student/{student_id}/history` | `parent|student` (`get_current_user`) | Path: `student_id` (`§16`) | List of past schedules | `services/scheduleApi.ts` -> `pages/parent/ScheduleHistoryPage.tsx` |
| `POST /api/schedule/{schedule_id}/regenerate` | `parent|student` (`get_current_user`) | Path: `schedule_id`; Body: `{ current_day }` (`§16`) | Re-planned remaining days schedule | `services/scheduleApi.ts` -> `components/schedule/RegenerateModal.tsx` |
| `POST /api/schedule/progress/update` | `parent|student` (`get_current_user`) | Body: `{ schedule_id, day_number, completion_percentage, topics_completed, hours_studied, notes }` (`§16`) | Updated daily progress & streak | `services/scheduleApi.ts` -> `components/schedule/DayCompletionModal.tsx` |
| `GET /api/schedule/progress/{schedule_id}` | `parent|student` (`get_current_user`) | Path: `schedule_id` (`§16`) | Overall completion, streak, days ahead/behind | `services/scheduleApi.ts` -> `pages/student/ChildSchedulePage.tsx`, `pages/parent/ParentScheduleViewerPage.tsx` |
| `GET /api/schedule/progress/today` | `parent|student` (`get_current_user`) | Query: `schedule_id` (`§16`) | Today's scheduled topics and tasks | `services/scheduleApi.ts` -> `pages/student/ChildSchedulePage.tsx` |

### 2.16 Vector Search, RAG Question Generation & Syllabus Coverage (7)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `POST /api/vector-search/query` | `parent|student` (`get_current_user`) | Body: `{ query, top_k, filters: { exam, subject } }` (`§17`) | Ranked semantic syllabus topic matches | — |
| `GET /api/vector-search/syllabus/{exam}/{subject}` | `parent|student` (`get_current_user`) | Path: `exam` (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`), `subject` (`§17`) | Full structured JSON syllabus | — |
| `POST /api/rag/generate-questions` | `public` (no auth dep in `rag_router.py`; send Bearer token in app) | Body: `{ topic, exam_type, difficulty, num_questions, include_explanations, question_type }` (`§17`) | Generated questions with options & explanations | — |
| `GET /api/syllabus/coverage/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§17`) | Overall & subject-wise coverage percentages | — |
| `GET /api/syllabus/coverage/{student_id}/untested` | `parent|student` (`get_current_user`) | Path: `student_id` (`§17`) | List of topics not yet attempted | — |
| `GET /api/syllabus/coverage/{student_id}/weak` | `parent|student` (`get_current_user`) | Path: `student_id` (`§17`) | Topics with accuracy below 60% | — |
| `GET /api/syllabus/coverage/{student_id}/recommendations` | `parent|student` (`get_current_user`) | Path: `student_id` (`§17`) | Prioritized next topics to test | — |

### 2.17 Parent & Student Dashboards, Legacy Portal & Analytics (15)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/parent/dashboard/{child_id}` | `parent` (`get_current_user`) | Path: `child_id` (`§18`) | Overview of child's study hours, test scores, schedule status | `pages/ParentPortal.tsx` |
| `GET /api/parent/reports/weekly/{child_id}` | `parent` (`get_current_user`) | Path: `child_id` (`§18`) | Weekly parent report metrics & narratives | `pages/ParentPortal.tsx` |
| `POST /api/parent/goals/{child_id}` | `parent` (`get_current_user`) | Path: `child_id`; Body: target goal payload (`§18`) | Created goal object | `pages/ParentPortal.tsx` |
| `GET /api/parent/goals/{child_id}` | `parent` (`get_current_user`) | Path: `child_id` (`§18`) | List of parent-defined goals for child | `pages/ParentPortal.tsx` |
| `GET /api/student/today/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§18`) | Today's study plan and motivational quote | — |
| `POST /api/student/practice/quick` | `student` (`get_current_user`) | Quick practice params (`§18`) | Generated quick practice set | — |
| `POST /api/student/doubts` | `student` (`get_current_user`) | Doubt payload (`§18`) | Logged doubt record with `doubt_id` | — |
| `GET /api/student/doubts/{doubt_id}/explanation` | `parent|student` (`get_current_user`) | Path: `doubt_id` (`§18`) | AI doubt explanation payload | — |
| `GET /api/student/revision/due` | `parent|student` (`get_current_user`) | Query: `student_id` (`§18`) | Spaced-repetition topics due for revision | `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/student/insights/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§18`) | Performance insights summary | — |
| `GET /api/student/compare/percentile` | `parent|student` (`get_current_user`) | Query: `student_id` (`§18`) | Peer percentile comparison metrics | — |
| `POST /api/analytics/generate` | `parent|student` (`get_current_user`) | Body: `{ test_id, student_id, ... }` (`§18`) | Generated deep test analytics with `analytics_id` | `services/analyticsApi.ts` -> `pages/student/AiProcessingStatusPage.tsx` |
| `GET /api/analytics/{analytics_id}` | `parent|student` (`get_current_user`) | Path: `analytics_id` (`§18`) | Full deep analytics report | `services/analyticsApi.ts` -> `pages/student/ChildResultsPage.tsx`, `pages/parent/ParentResultsViewerPage.tsx`, `pages/parent/ScheduleGeneratePage.tsx`, `pages/student/StudentRevisionAndTools.tsx` |
| `GET /api/ai/readiness/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§18`) | Exam readiness score, rank range, topic gaps | — |
| `GET /api/ai/analysis/mistakes/{student_id}` | `parent|student` (`get_current_user`) | Path: `student_id` (`§18`) | Mistake breakdown (`calculation`, `conceptual`, `silly`) | — |

### 2.18 Subscriptions & Razorpay Payments (6)

| Method & Path | Auth Role | Request Shape (`endpoints.md` Ref) | Response Shape | Web Page Consumer |
| :--- | :--- | :--- | :--- | :--- |
| `GET /api/payment/plans` | `public` | None (`§19`) | Plans list (`free`, `premium_monthly`, `premium_yearly`) with INR pricing & entitlements | `components/subscription/SubscriptionPlansPanel.tsx` |
| `POST /api/payment/create-order` | `parent|student` (`get_current_user`) | Body: `{ parent_id, plan_id }` (`§19`) | Razorpay `{ order_id, amount, currency, ... }` | `components/subscription/SubscriptionPlansPanel.tsx` |
| `POST /api/payment/verify` | `parent|student` (`get_current_user`) | Body: `{ order_id, payment_id, razorpay_signature }` (`§19`) | Verified signature & active entitlement status | `components/subscription/SubscriptionPlansPanel.tsx` |
| `GET /api/payment/subscription/{parent_id}` | `parent|student` (`get_current_user`) | Path: `parent_id` (`§19`) | Active subscription status and `days_remaining` | `pages/ParentPortal.tsx`, `components/subscription/SubscriptionPlansPanel.tsx` |
| `GET /api/payment/transactions/{parent_id}` | `parent|student` (`get_current_user`) | Path: `parent_id` (`§19`) | Payment transaction history list | `components/subscription/SubscriptionPlansPanel.tsx` |
| `POST /api/payment/cancel/{parent_id}` | `parent|student` (`get_current_user`) | Path: `parent_id` (`§19`) | Cancelled subscription confirmation | `components/subscription/SubscriptionPlansPanel.tsx` |

---

## 3. Runtime-Added Endpoints Consumed by Web (Beyond `endpoints.md`)

These endpoints exist in `Backend/routers/` and are actively called by `Frontend_Website/src/`, even though they were added after `endpoints.md`:

| Method & Path | Auth Role | Purpose & Caller |
| :--- | :--- | :--- |
| `POST /api/auth/password/forgot`, `POST /api/auth/password/reset` | `public` | Password recovery (`pages/LandingAndAuth.tsx`) |
| `GET /api/parent/children`, `POST /api/parent/children/create`, `POST /api/parent/children/link/request-otp`, `POST /api/parent/children/link/verify-otp`, `POST /api/parent/children/{child_id}/unlink` | `parent` | Multi-child listing, child linking/creation, unlink (`pages/LandingAndAuth.tsx`, `pages/ParentPortal.tsx`, `pages/parent/ParentResultsViewerPage.tsx`) |
| `GET /api/parent/notifications/settings`, `PUT /api/parent/notifications/settings`, `GET /api/parent/of-child/{child_id}` | `parent` / `student` | Parent notification prefs & linked parent badge (`pages/ParentPortal.tsx`, `pages/student/StudentDashboard.tsx`) |
| `GET /api/hermes/entitlements`, `POST /api/hermes/quiz/issue`, `POST /api/hermes/quiz/submit` | `student` | Plan quota check + generated 10Q quiz issue/submit (`pages/student/StudentDashboard.tsx`, `StudentPyqAndNcert.tsx`, `StudentRevisionAndTools.tsx`, `StudentMentor.tsx`) |
| `GET /api/cpyqb/filter-metadata`, `GET /api/cpyqb/stats`, `POST /api/cpyqb/questions/{question_id}/report` | `parent|student` / `student` | Filter dropdowns, solve stats, question reporting (`pages/student/StudentPyqAndNcert.tsx`) |
| `GET /api/notebook` | `parent|student` | Envelope alternative to `GET /api/notebook/smart` (`pages/student/StudentPyqAndNcert.tsx`) |
| `GET /api/diagnostic-test/assigned` | `parent|student` | Assigned diagnostic tests list (`pages/student/StudentDashboard.tsx`, `StudentTestsAndCbt.tsx`) |
| `GET /api/analytics/student/{student_id}`, `GET /api/analytics/{analytics_id}/insights`, `GET /api/analytics/{analytics_id}/weak-topics` | `parent|student` | Analytics history & AI insights (`services/analyticsApi.ts`, `pages/student/StudentRevisionAndTools.tsx`) |
| `PUT /api/schedule/{schedule_id}` | `parent|student` | Update schedule item (`services/scheduleApi.ts`) |
| `POST /api/student/revision/mark-complete/{topic_id}` | `student` | Mark due revision topic complete (`pages/student/StudentRevisionAndTools.tsx`) |
| `GET /api/study-materials/resolve`, `GET/POST /api/study-materials/progress`, `POST /api/study-materials/practice/{set_id}/submit` | `parent|student` | Active web study-materials panel (`services/studyMaterialsApi.ts` -> `components/study-materials/*`) |
| `GET /api/payment/checkout-config`, `POST /api/payment/reconcile/{order_id}` | `public` / `parent|student` | Razorpay runtime config & fallback order reconciliation (`components/subscription/SubscriptionPlansPanel.tsx`) |

---

## 4. End-to-End User Flows (`Backend/userflow.md` Flows 1–10) Mapped to Flutter App & `AppRoutes`

> **Mobile Navigation Strategy (replacing web multi-surface layout):**
> - **Public Stack:** Welcome → Parent Login / Register / Email+Phone Verify / Forgot Password ↔ Student Login (`AppRoutes.parentWelcome`, `parentLogin`, `parentRegister`, `parentVerifyEmail`, `parentVerifyPhone`, `parentForgotPassword`, `childLogin`).
> - **Parent Shell:** Bottom/Rail Navigation across **Overview** (`parentDashboard`), **Schedule Test / Tracker** (`parentScheduleTest`, `parentScheduledTracker`), **Results & Reports** (`parentResults`, `parentReports`), **Children / Goals / Subscription** (`parentChildren`, `parentGoals`, `parentSubscription`), plus Onboarding Wizard (`onboardingPreferences` → `parentChildProfileCreateWithNext` → `onboardingExamSelect`) and Schedule Generator (`scheduleGenerate`, `parentSchedule`, `scheduleHistory`).
> - **Student Shell:** 5 Primary Tabs covering core daily prep — **Home** (`childDashboard`), **Mentor** (`childMentor`), **PYQ & NCERT** (`childPyq`), **Tests** (`childTestList`), **Revision & Tools** (`childRevision`, `childTools`, `childAiHub`) — with focused push sub-routes for CBT runners, instructions, notebook editor, AI processing, and day detail (`dayDetail`).

| Flow (`userflow.md`) | Actors | Canonical Backend Sequence | Flutter App Journey & `AppRoutes` Constants |
| :--- | :--- | :--- | :--- |
| **Flow 1: Parent Registration & Verification** | Parent | `POST /api/auth/register/simple` (or `/register/parent/email\|phone\|google`) → `/verify/email/send` & `/confirm` → `/verify/phone/send` & `/confirm` → `POST /api/auth/login/email` (or `/phone\|google`) | `AppRoutes.parentWelcome` → `AppRoutes.parentRegister` → `AppRoutes.parentVerifyEmail` → `AppRoutes.parentVerifyPhone` → `AppRoutes.parentLogin` (persists JWT + `refresh_token` via `SessionRepository`, triggers onboarding check via `GET /api/onboarding/status`). |
| **Flow 2: Preferences & Child Profile Creation** | Parent | `POST /api/onboarding/preferences` → `POST /api/onboarding/child` (creates student login credentials) | Onboarding Step 1 `AppRoutes.onboardingPreferences` → Step 2 `AppRoutes.parentChildProfileCreateWithNext` (or post-onboarding child manager `AppRoutes.parentChildren` / `parentChildrenCreate`). |
| **Flow 3: Exam Selection & Initial Test Generation** | Parent | `GET /api/onboarding/exams/available` → `POST /api/onboarding/exam/select` → `POST /api/diagnostic-test/generate` (or `/generate-async` + `/generation/status/{job_id}`) → `POST /api/diagnostic-test/schedule` | Step 3 `AppRoutes.onboardingExamSelect` → `AppRoutes.parentScheduleTest` / `parentScheduleSuccess` / `parentScheduledTracker`. |
| **Flow 4: Student Taking Scheduled Test** | Student | `POST /api/auth/login/child` → `GET /api/diagnostic-test/student/{student_id}` → `POST /api/diagnostic-test/{test_id}/start` → `POST /api/diagnostic-test/{test_id}/submit` | `AppRoutes.childLogin` → `AppRoutes.childDashboard` / `AppRoutes.childTestList` → `AppRoutes.childTestInstructions` → `AppRoutes.childTestRunner` (fullscreen CBT, timer, palette) → `AppRoutes.childSubmissionStatus`. *(Also covers Homework via `AppRoutes.childHomeworkJoin` and CTG via `AppRoutes.childCtgStep1` → `childCtgStep2` → `childCustomRunner` → `childCustomReport`.)* |
| **Flow 5: AI Analytics Generation & Viewing** | Student & Parent | `POST /api/analytics/generate` → `GET /api/analytics/{analytics_id}` + `GET /api/ai/readiness/{student_id}` + `GET /api/ai/analysis/mistakes/{student_id}` + `GET /api/syllabus/coverage/{student_id}` | Student: `AppRoutes.childAiProcessing` (`childAiStatusPath(testId)`) polls analytics → navigates to `AppRoutes.childResults` / `AppRoutes.childResultsDetail`. Parent: `AppRoutes.parentResults` / `AppRoutes.parentResultsDetail` (`parentResultsDetailPath(analyticsId)`). |
| **Flow 6: Adaptive Study Schedule Generation & Tracking** | Student & Parent | `POST /api/schedule/generate` → `GET /api/schedule/{schedule_id}` / `student/{student_id}` → `GET /api/schedule/progress/today` → `POST /api/schedule/progress/update` → `GET /api/schedule/progress/{schedule_id}` / `POST /api/schedule/{schedule_id}/regenerate` | Parent generates/views via `AppRoutes.scheduleGenerate` → `AppRoutes.parentSchedule` / `AppRoutes.scheduleHistory`; Student views & logs daily progress via `AppRoutes.childSchedule` → `AppRoutes.dayDetail` (`dayDetailPath(scheduleId, dayNumber)`, role `anyAuthenticated`). |
| **Flow 7: AI Study Center & Learning Journey** | Student & Parent | `GET /api/study-center/topics` → `/materials/{id}` (or `POST /materials/generate`) → `/mindmap/{id}` & `/teach/{id}` → `POST /progress/start` & `/complete` → `GET /journey/{student_id}`; Parent: `GET /study-center/parent-progress/{child_id}` | Hosted under Student Revision/Tools & PYQ/NCERT tabs (`AppRoutes.childRevision`, `AppRoutes.childPyq`, `AppRoutes.childTools`) using in-screen sheets/views for Markdown notes, mind-map renderer, and practice runner; Parent progress surfaces inside `AppRoutes.parentDashboard` / `AppRoutes.parentReports`. |
| **Flow 8: Student Doubts, Practice & Gamification** | Student | `GET /api/student/today/{student_id}` · `POST /api/hermes/chat` / `POST /api/ai-hub/chat/stream` + `POST /api/ai-hub/vision/ocr` · `POST /api/solving-modes/practice/start` · `POST /api/student/doubts` · `GET /api/student/revision/due` · `POST /api/targets/daily-dose/submit` · `GET /api/leaderboard/achievements` | Home widgets on `AppRoutes.childDashboard` (Heatmap, Daily Dose, Leagues); Socratic Chat + OCR camera sheet on `AppRoutes.childMentor`; PYQ Practice & NCERT on `AppRoutes.childPyq`; Flashcards, Smart/Error Notebooks & Rank/Cutoff tools on `AppRoutes.childRevision`, `AppRoutes.childRevisionNotebook`, `AppRoutes.childAiHub`, `AppRoutes.childTools`. |
| **Flow 9: Parent Monitoring & Goal Setting** | Parent | `GET /api/parent/dashboard/{child_id}` · `GET /api/hermes/parent/overview` · `GET /api/hermes/parent/weekly` · `GET /api/hermes/summary/{child_id}` (`POST /summary/generate/{child_id}`) · `GET /api/parent/reports/weekly/{child_id}` · `GET/POST /api/parent/goals/{child_id}` | `AppRoutes.parentDashboard` (7-day consistency, Concept Wall alerts, AI daily summary) → `AppRoutes.parentReports` → `AppRoutes.parentGoals` (`parentGoalsPath(childId)`) → `AppRoutes.parentSettings`. |
| **Flow 10: Subscription & Payments** | Parent | `GET /api/payment/plans` → `POST /api/payment/create-order` → Razorpay checkout → `POST /api/payment/verify` → `GET /api/payment/subscription/{parent_id}` / `GET /api/payment/transactions/{parent_id}` / `POST /api/payment/cancel/{parent_id}` | `AppRoutes.parentSubscription` / `AppRoutes.parentBilling` inside Parent Portal triggers Razorpay Android SDK (`razorpay_flutter` / web checkout fallback) and refreshes subscription entitlements for all child portals. |
