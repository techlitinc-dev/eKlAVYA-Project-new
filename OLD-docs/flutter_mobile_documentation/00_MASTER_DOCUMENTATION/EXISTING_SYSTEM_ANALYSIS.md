# Existing System Analysis

## A. Document Information
- **Module ID:** MASTER-03
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PROJECT_OVERVIEW.md`, `TECHNOLOGY_STACK.md`
- **Source files analysed:** `Backend/main.py`, all `Backend/routers/*.py`, `Backend/services/*.py`, `Backend/middleware/*.py`, `Frontend_Website/src/App.tsx`, `Frontend_Website/src/components/AppShell.tsx`, `Frontend_Website/src/superadmin/**`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/**`, `firestore.rules`

---

## B. Status Classification Legend

Every feature below is classified using **actual source code**, not UI presence:

| Status | Meaning |
|---|---|
| **Fully implemented** | UI + backend route + service + persistence wired and covered by tests |
| **Partially implemented** | Works end-to-end on some surfaces or sub-flows, but missing pieces on others |
| **UI-only** | Screen/control exists without a real backend workflow (or marked unavailable) |
| **Backend-only** | FastAPI route + service exist, but no React or Flutter UI consumes them |
| **Not implemented** | Neither UI nor backend workflow exists |
| **Broken / inconsistent** | Conflicting contracts, dead/duplicate code, or mismatched auth/data shapes |

---

## C. Codebase Inventory

| Area | Verified inventory |
|---|---|
| FastAPI routers | **38 files** in `Backend/routers/`: **36 active** + `test_management_router.py` (deprecated, unmounted) + `eklavya_registry.py` |
| Registered route bindings | **337** (329 canonical router endpoints + 4 hidden `/api/verify/*` aliases + 4 app routes `/`, `/health`, `/ready`, `/metrics`) |
| Pydantic models | **361** `BaseModel` classes |
| Firestore collections | **68** collections (+ `subscriptions/{uid}/history` subcollection & `idempotency_keys`) |
| React web routes | **30+ routes** in `Frontend_Website/src/App.tsx` across Public, Student, Parent, SuperAdmin |
| Flutter app | **307 Dart files**, **47 feature page files**, **71 test files** (`Android_App/test/` + `integration_test/`) |

---

## D. Feature-by-Feature Status Matrix

### D.1 Identity, Onboarding & Roles

| Feature | Backend | React Web | Flutter | Overall status | Evidence / notes |
|---|---|---|---|---|---|
| Parent email registration | `auth_router.py` → `auth_service.py` | `LandingAndAuth.tsx` | `parent_register_page.dart` | **Fully implemented** | `POST /api/auth/register/parent/email` → `201` |
| Parent phone registration + OTP | `auth_router.py`, `verification_service.py` | `LandingAndAuth.tsx` | `parent_register_page.dart`, `verify_phone_page.dart` | **Fully implemented** | 6-digit OTP, 10-min expiry, hashed in `verification_codes` |
| Google OAuth login/register | `auth_router.py`, `login_router.py` (`verify_id_token`) | `LandingAndAuth.tsx` | `parent_login_page.dart` | **Partially implemented** | Backend verifies Google ID token; requires Firebase client config on device — **NOT VERIFIED on device** |
| Email verification | `verification_router.py` | `LandingAndAuth.tsx` | `verify_email_page.dart` | **Fully implemented** | 6-char code; mounted at `/verify/*` and `/api/verify/*` |
| Parent email / phone login | `login_router.py`, `login_service.py` | `LandingAndAuth.tsx` | `parent_login_page.dart` | **Fully implemented** | Custom HS256 JWT (24h) + refresh (30d) |
| Student (child) login | `login_router.py` (`/login/child`) | `LandingAndAuth.tsx` | `child_login_page.dart` | **Fully implemented** | Username or email + password (8–50 chars, letter+number) |
| Forgot / reset parent password | `login_router.py` (`/password/forgot`, `/reset`) | `LandingAndAuth.tsx` | `parent_forgot_password_page.dart` | **Fully implemented** | Anti-enumeration generic response |
| Student self-registration | None (by design) | Parent-created | Parent-created | **Not implemented (intentional)** | Students are created by parents (`/api/parent/children/create` or `/api/onboarding/child`) |
| Token refresh & revocation | `login_router.py`, `auth_middleware.py` | `AuthProvider.tsx` | `auth_interceptor.dart` (single-flight) | **Fully implemented** | `sessions` collection; fails closed on store error |
| SuperAdmin login & RBAC | `superadmin_router.py`, `get_current_superadmin` | `SuperAdminLogin.tsx` | **None** | **Partially implemented** | Web complete; Flutter has 0 admin screens |
| Teacher role | `teacher_router.py` (5 routes) | None | None | **Backend-only** | `/api/v1/teacher/*` requires Firebase ID token with `teacher`/`admin` role |
| `/api/v1` auth boundary | `core/security.py` (`verify_id_token`) | Not used | Not wired | **Broken / inconsistent** | Custom login JWT is rejected by `/api/v1/*` when `TESTING_MODE=false` |

### D.2 Student Learning & Assessment

| Feature | Backend | React Web | Flutter | Overall status | Evidence / notes |
|---|---|---|---|---|---|
| Student Home Hub / Dashboard | `hermes_router.py` (`/today`, `/gamification`), `marks_router.py` (`/targets/*`) | `StudentDashboard.tsx` | `child_dashboard_page.dart` | **Fully implemented** | Per-slice loading/error/retry |
| Diagnostic test generation (sync/async) | `diagnostic_test_router.py` | `ParentPortal.tsx`, `StudentTestsAndCbt.tsx` | `schedule_test_page.dart`, `child_tests_hub_page.dart` | **Fully implemented** | `test_management_router.py` unmounted (duplicate legacy) |
| Test scheduling by parent | `diagnostic_test_router.py` (`/schedule`, `scheduled_tests`) | `ParentPortal.tsx` | `schedule_test_page.dart`, `scheduled_tests_tracker_page.dart` | **Fully implemented** | Linked-child check enforced |
| Fullscreen CBT runner | `/start`, `/submit`, `/status` | `StudentTestsAndCbt.tsx` | `child_test_runner_page.dart` + `cbt_local_store.dart` | **Fully implemented** | Real per-question timing; local draft store |
| Custom Test Generator (CTG) | `marks_router.py` (`/api/custom-test/*`) | `StudentTestsAndCbt.tsx` | `ctg_step1_page.dart`, `ctg_step2_page.dart`, `custom_test_runner_page.dart`, `custom_test_report_card_page.dart` | **Fully implemented** | 2-step builder + CBT + report card |
| Homework / 6-char join codes | `marks_router.py` (`/api/assignment/*`) | `ParentPortal.tsx`, `StudentTestsAndCbt.tsx` | `homework_builder_page.dart`, `homework_join_page.dart`, `classroom_analytics_page.dart` | **Fully implemented** | Parent creates; student joins by code |
| PYQ Bank & practice | `marks_router.py` (`/api/cpyqb/*`, `/solving-modes/practice/start`) | `StudentPyqAndNcert.tsx` | `pyq_bank_page.dart` | **Fully implemented** | Independent filter metadata, stats, issue reporting |
| NEET NCERT modules | `marks_router.py` (`/api/neet/ncert/*`) | `StudentPyqAndNcert.tsx` | `pyq_bank_page.dart` | **Fully implemented** | Line-by-line modules |
| Study Materials | `study_materials_router.py`, `study_center_router.py` | `DayDetailPage.tsx` + `study-materials/*` | `day_detail_page.dart` + study-material widgets | **Fully implemented** | Notes/PDF/Video/Practice modals; progress tracking |
| Hermes AI Mentor (chat & sessions) | `hermes_router.py`, `hermes_agent_service.py` | `StudentMentor.tsx` | `hermes_mentor_page.dart` | **Fully implemented** | Daily cap: 5 Free / 50 Premium |
| Mastery Gate Quiz | `hermes_router.py` (`/quiz/issue`, `/quiz/submit`) | `StudentMentor.tsx` | `hermes_mentor_page.dart` | **Fully implemented** | Server-graded (`mastery_quiz_service.py`); legacy `/quiz/attempt` deprecated |
| Concept Wall | `micro_topic_service.py`, `hermes_router.py` | `StudentDashboard.tsx`, `StudentMentor.tsx` | `hermes_mentor_page.dart` | **Fully implemented** | Prerequisite remediation lock |
| Snap & Solve OCR | `sathee_ai_router.py` (`/vision/ocr`) | `StudentMentor.tsx` / AI Hub | `ai_hub_page.dart` | **Fully implemented (Android)** / **Broken on iOS** | Multipart `image` required; iOS `Info.plist` lacks camera/photo keys |
| Streaming Socratic Doubt Solver | `sathee_ai_router.py` (`/chat/stream` SSE) | `StudentMentor.tsx` | `ai_hub_page.dart` + `sse_client.dart` | **Fully implemented** | `503` preflight before headers if provider unconfigured |
| Similar Question Generator | `sathee_ai_router.py` (`/qa/generate-similar-questions`) | `StudentPyqAndNcert.tsx` | `ai_hub_page.dart` / PYQ | **Fully implemented** | **Premium** (`ai_similar_questions`), `503` on provider failure (no template fallback) |
| Flashcards (RFC) | `marks_router.py` (`/api/rfc/*`) | `StudentRevisionAndTools.tsx` | `revision_hub_page.dart` | **Fully implemented** | Spaced-repetition mastery |
| Smart Notebooks | `marks_router.py` (`/api/notebook*`) | `StudentRevisionAndTools.tsx` | `revision_hub_page.dart`, `notebook_questions_page.dart` | **Fully implemented** | Create, pin, archive, rename, bookmark questions |
| Error Notebook | `marks_router.py` (`/api/notebook/errors*`) | `StudentRevisionAndTools.tsx` | `revision_hub_page.dart` | **Fully implemented** | Auto-captured mistakes + resolve |
| Test Results & Analytics | `analytics_router.py`, `analytics_service.py` | `ChildResultsPage.tsx`, `AnalyticsReportViewer.tsx` | `ai_processing_status_page.dart`, `child_results_page.dart` | **Fully implemented** | `202` generate → poll → overview/subjects/topics/insights |
| Personalized Study Schedule | `schedule_router.py`, `schedule_service.py` | `ChildSchedulePage.tsx`, `DayDetailPage.tsx` | `child_schedule_page.dart`, `day_detail_page.dart` | **Fully implemented** | 2–8 daily study hours; regenerate & history |
| AI Score Prediction | `hermes_router.py` (`/score-prediction`) | `StudentDashboard.tsx` | Dashboard card | **Fully implemented** | **Premium** (`hermes_score_prediction`) |
| AI Rank Predictor | `sathee_ai_router.py` (`/rank/predict`) | `StudentRevisionAndTools.tsx` | `exam_tools_page.dart` | **Fully implemented** | **Premium** (`ai_rank_prediction`) |
| College Cutoffs | `sathee_ai_router.py` (`/colleges/cutoffs`) | `StudentRevisionAndTools.tsx` | `exam_tools_page.dart` | **Fully implemented** | JEE Main/Advanced, NEET, MHT-CET categories |
| Daily Dose & Leagues | `marks_router.py` (`/targets/daily-dose*`, `/leaderboard/achievements`) | `StudentDashboard.tsx` | `child_dashboard_page.dart` | **Fully implemented** | 5-question sprint + XP + monthly heatmap |
| OMR Grader | **None** | None | Comment only (`app_router.dart:500`) | **Not implemented** | No endpoint or screen exists |
| Quick Practice (`/api/student/practice/quick`) | `student_dashboard_router.py` | Replaced by PYQ flow (GAP-031) | Not used | **Deprecated / UI-removed** | Marked deprecated in backend summary |

### D.3 Parent Portal

| Feature | Backend | React Web | Flutter | Overall status | Evidence / notes |
|---|---|---|---|---|---|
| Parent Dashboard & child switcher | `parent_dashboard_router.py`, `hermes_router.py` (`/parent/overview`) | `ParentPortal.tsx` | `parent_dashboard_page.dart` | **Fully implemented** | Multi-child list supported (`children[]`) |
| Create / Link / Unlink child | `parent_dashboard_router.py` | `ParentPortal.tsx` | `child_profile_create_page.dart`, `child_profile_view_page.dart` | **Fully implemented** | Link existing child uses OTP (`request-otp`, `verify-otp`); edit opens sheet (`child_profile_edit_page.dart`) |
| Child Progress & Academic Goals | `parent_dashboard_router.py` (`/goals/*`) | `ParentPortal.tsx` | `goals_page.dart` | **Fully implemented** | Question-based targets (`dailyTargetQuestions`) |
| Read-only Child Test Results | `analytics_router.py` | `ParentResultsViewerPage.tsx` | `parent_results_page.dart` | **Fully implemented** | Parent cannot trigger/retake tests |
| Daily Parent Briefings | `hermes_router.py` (`/summary/generate/{child_id}`, `/summary/{child_id}`) | `ParentPortal.tsx` | `weekly_report_page.dart` | **Partially implemented** | Premium-gated; text works; **voice briefing on web only** (`speechSynthesis`), no native Flutter TTS |
| Weekly AI Report | `hermes_router.py` (`/parent/weekly`) | `ParentPortal.tsx` | `weekly_report_page.dart` | **Fully implemented** | **Premium** (`hermes_weekly_report`) |
| Email report scheduling | `parent_dashboard_router.py` (`/reports/email-schedule`) | `ParentPortal.tsx` | `parent_settings_page.dart` | **Partially implemented** | Persists `report_schedules` + `delivery_logs`; SMTP delivery depends on env config (`delivery_service.py`) |
| Notification settings | `parent_dashboard_router.py` (`/notifications/settings`) | `ParentPortal.tsx` | `parent_settings_page.dart` | **Partially implemented** | Email/preference toggles persist; **push toggle marked unavailable** (GAP-051, no FCM) |

### D.4 Subscriptions, Payments & SuperAdmin

| Feature | Backend | React Web | Flutter | Overall status | Evidence / notes |
|---|---|---|---|---|---|
| Plan catalog & overrides | `payment_router.py` (`/plans`), `subscription_service.py` (`plan_overrides`) | `SubscriptionPlansPanel.tsx` | `subscription_page.dart` | **Fully implemented** | Amounts in paise; Free cannot be disabled/repriced |
| Entitlement resolution | `feature_gating_service.py` (student → parent → free) | `SubscriptionPlansPanel.tsx`, lock cards | Partial (`entitlements` checks) | **Fully implemented (backend)** | Student self-plan takes precedence over parent's |
| Razorpay order & HMAC verify | `payment_router.py`, `payment_service.py` | `SubscriptionPlansPanel.tsx` | `payment_remote_data_source.dart`, `razorpay_flutter` | **Fully implemented (backend/web)** | No demo-order fallback; captured/amount/currency/ownership verified |
| Parent subscription UI | `/api/payment/*` | `/parent/billing` | `/parent/subscription` | **Partially implemented (Flutter)** | Flutter data source lacks status, history, cancel, reconcile methods |
| Student self-subscription UI | Same `/api/payment/*` (student JWT) | `/student/subscription` | **No route** | **Partially implemented (Flutter missing UI)** | `/child/subscription` absent from `routes.dart` & `ChildShellPage` |
| Webhook & reconcile | `/api/payment/webhook`, `/reconcile/{order_id}` | Reconcile button on web | Not wired in Flutter | **Partially implemented (Flutter missing UI)** | `webhook_events` replay ledger; ownership checked before mutation |
| SuperAdmin Dashboard & KPIs | `superadmin_router.py` (`/overview`, `/workflow-stats`) | `SuperAdminDashboard.tsx` | **None** | **Partially implemented** | Flutter missing |
| SuperAdmin Users & actions | `/users`, `/users/action` | `SuperAdminUsers.tsx` | **None** | **Partially implemented** | `grant_premium`, `revoke_premium`, concept wall, XP, chat cap |
| SuperAdmin Subscriptions & Payments | `/subscriptions`, `/plans/manage`, `/plans/{id}`, `/payments/report` | `SuperAdminSubscriptions.tsx` | **None** | **Partially implemented** | Flutter missing |
| SuperAdmin PYQ CMS & reports | `/questions*`, `/pyq-reports*`, `/pyq-documents*` | `SuperAdminQuestions.tsx` | **None** | **Partially implemented** | Flutter missing |
| SuperAdmin Flashcards & Cutoffs | `/flashcards*`, `/colleges*` | `SuperAdminContent.tsx` | **None** | **Partially implemented** | Flutter missing |
| SuperAdmin System/AI Config | `/system-config` | `SuperAdminAiSettings.tsx` | **None** | **Partially implemented** | Flutter missing |
| SuperAdmin Monitoring | `/tests`, `/submissions`, `/analytics`, `/schedules` | `monitoring/*.tsx` | **None** | **Partially implemented** | Flutter missing |
| Legacy `SuperAdminPortal.tsx` | Same APIs | `Frontend_Website/src/pages/SuperAdminPortal.tsx` | N/A | **Dead / legacy code** | Lazy-imported in `App.tsx:59-61` but never mounted on any `<Route>` |
| SuperAdmin Announcements | **None** | None | None | **Not implemented** | No announcement/broadcast endpoint exists |

### D.5 Backend-Only Modules (`/api/v1/*`)

| Module | Endpoints | Status |
|---|---|---|
| `/api/v1/notes*` (13 routes) | CRUD, versions, restore, attachments, links, export, share, AI actions | **Backend-only** (not in React or Flutter) |
| `/api/v1/mindmaps*` (14 routes) | Maps, nodes, edges, regenerate, revisions, export | **Backend-only** |
| `/api/v1/planner/*`, `/study-sessions`, `/revision/*` (14 routes) | Tasks, generate/replan, sessions, due revision | **Backend-only** |
| `/api/v1/scans*` (11 routes) | Scan pages, mock OCR, confirm, execute, save-note/mindmap/revision | **Backend-only** |
| `/api/v1/speech*` (3 routes) | Mock speech asset + playback URL | **Backend-only** |
| `/api/v1/simulated-calls*`, `/messages*` (11 routes) | Call scheduling, delivery accept/playback/complete, messages | **Backend-only** |
| `/api/v1/syllabi*`, `/me/syllabus-*`, `/teacher/syllabus-templates*` (10 routes) | Syllabus browser & profile | **Backend-only** |
| RAG / Vector Search / Embeddings / Questions (20 routes) | `rag_router.py`, `vector_search_router.py`, `embedding_router.py`, `question_router.py` | **Backend-only** (authoring/infra utilities) |

---

## E. Key Cross-Surface Inconsistencies Confirmed

1. **Dual-auth split:** `/api/v1/*` requires Firebase ID tokens; all React pages and Flutter login flows use custom HS256 JWTs.
2. **Theme drift:** React web uses Light Lavender Luxury v3 (`#F8F5FF`); Flutter `EklavyaColors` still uses dark `#0B1026`.
3. **Flutter billing gaps:** Parent billing lacks history/cancel/reconcile; Student has no subscription route at all.
4. **Dead/duplicate code:** `SuperAdminPortal.tsx` (unused lazy import), `test_management_router.py` (unmounted duplicate), `PlaceholderPage` in Flutter `app_router.dart:59` (defined but unused), `/api/ai/tutor/*` & `/api/hermes/quiz/attempt` (deprecated).
5. **Error envelopes:** Legacy FastAPI `{"detail": ...}` vs eKlAVYA `{"error": {"code", "message", "details", "request_id"}}`.
