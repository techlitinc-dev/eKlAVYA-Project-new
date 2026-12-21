# Module Roadmap

## A. Document Information
- **Module ID:** MASTER-10
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PERSONA_OVERVIEW.md`, `GAP_ANALYSIS.md`
- **Source files analysed:** `Android_App/lib/router/{routes,app_router}.dart`, `Frontend_Website/src/App.tsx`, `Backend/main.py`

---

## B. Documentation & Implementation Sequence

Each phase is gated by explicit owner approval. Within Phases 2–4, modules are documented **one at a time**, verified against source, recorded in `DOCUMENTATION_PROGRESS.md`, and paused for review before moving to the next module.

```mermaid
flowchart LR
    P1["Phase 1<br/>Master Docs<br/>(CURRENT)"] --> P2["Phase 2<br/>Student Modules<br/>00 → 24"]
    P2 --> P3["Phase 3<br/>Parent Modules<br/>00 → 20"]
    P3 --> P4["Phase 4<br/>SuperAdmin Modules<br/>00 → 22"]
    P4 --> P5["Phase 5<br/>Shared Modules (11)<br/>+ Flutter Architecture (9)"]
    P5 --> P6["Phase 6<br/>QA & Release (10)"]
```

---

## C. Phase 2 — Student Modules (`01_STUDENT_DOCUMENTATION/`)

| Order | File | Module ID | Priority | Depends on | Existing Flutter status |
|---|---|---|---|---|---|
| 1 | `00_STUDENT_OVERVIEW.md` | STU-00 | P0 | Phase 1 | Shell exists (`ChildShellPage`) |
| 2 | `01_STUDENT_AUTHENTICATION.md` | STU-01 | P0 | STU-00 | `child_login_page.dart` ✅ |
| 3 | `02_STUDENT_DASHBOARD.md` | STU-02 | P0 | STU-01 | `child_dashboard_page.dart` ✅ |
| 4 | `03_STUDENT_PROFILE_AND_SETTINGS.md` | STU-03 | P1 | STU-01 | Partial (profile view/edit sheet; no unified settings page) |
| 5 | `04_STUDENT_ACADEMIC_PROFILE.md` | STU-04 | P1 | STU-03 | Exam selection / preferences ✅ |
| 6 | `05_STUDENT_SUBJECTS_AND_SYLLABUS.md` | STU-05 | P1 | STU-04 | Micro-topic tree ✅ (`/api/v1/syllabi` backend-only) |
| 7 | `06_STUDENT_STUDY_MATERIAL.md` | STU-06 | P1 | STU-05 | `day_detail_page.dart` + study-material widgets ✅ |
| 8 | `07_STUDENT_PYQS.md` | STU-07 | P0 | STU-04 | `pyq_bank_page.dart` ✅ |
| 9 | `08_STUDENT_PRACTICE_AND_QUIZZES.md` | STU-08 | P0 | STU-07 | Daily Dose, CTG, RFC mastery, Mastery Quiz ✅ |
| 10 | `09_STUDENT_DIAGNOSTIC_TESTS.md` | STU-09 | P0 | STU-01 | `child_tests_hub_page.dart`, instructions ✅ |
| 11 | `10_STUDENT_TEST_TAKING.md` | STU-10 | P0 | STU-09 | `child_test_runner_page.dart`, `cbt_local_store.dart` ✅ |
| 12 | `11_STUDENT_TEST_RESULTS_AND_ANALYTICS.md` | STU-11 | P0 | STU-10 | `ai_processing_status_page.dart`, `child_results_page.dart` ✅ |
| 13 | `12_STUDENT_AI_HUB.md` | STU-12 | P1 | STU-08 | `ai_hub_page.dart` ✅ |
| 14 | `13_STUDENT_SNAP_AND_SOLVE.md` | STU-13 | P1 | STU-12 | OCR ✅ Android; iOS plist keys missing |
| 15 | `14_STUDENT_SMART_NOTEBOOKS.md` | STU-14 | P1 | STU-07 | `revision_hub_page.dart`, `notebook_questions_page.dart` ✅ |
| 16 | `15_STUDENT_PERSONALIZED_STUDY_PLAN.md` | STU-15 | P0 | STU-11 | `child_schedule_page.dart`, `day_detail_page.dart` ✅ |
| 17 | `16_STUDENT_HERMES_AI.md` | STU-16 | P0 | STU-05 | `hermes_mentor_page.dart` ✅ |
| 18 | `17_STUDENT_RANK_PREDICTION.md` | STU-17 | P1 | STU-11 | `exam_tools_page.dart` ✅ (Premium) |
| 19 | `18_STUDENT_SUBSCRIPTION_AND_PAYMENTS.md` | STU-18 | P0 | STU-01 | **Missing route & history/cancel/reconcile** |
| 20 | `19_STUDENT_NOTIFICATIONS.md` | STU-19 | P2 | STU-02 | Local/in-app only; push not implemented |
| 21 | `20_STUDENT_HELP_AND_SUPPORT.md` | STU-20 | P3 | STU-07 | PYQ report issue exists; no general ticket API |
| 22 | `21_STUDENT_NAVIGATION_MAP.md` | STU-21 | P1 | STU-02–20 | `routes.dart` + `app_router.dart` |
| 23 | `22_STUDENT_API_MAPPING.md` | STU-22 | P0 | STU-02–20 | Consolidated Student endpoint → DTO → provider map |
| 24 | `23_STUDENT_IMPLEMENTATION_PLAN.md` | STU-23 | P0 | STU-21–22 | Step-by-step build/hardening plan |
| 25 | `24_STUDENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` | STU-24 | P0 | STU-23 | Positive/negative/RBAC/network E2E criteria |

---

## D. Phase 3 — Parent Modules (`02_PARENT_DOCUMENTATION/`)

| Order | File | Module ID | Priority | Existing Flutter status |
|---|---|---|---|---|
| 1 | `00_PARENT_OVERVIEW.md` | PAR-00 | P0 | Parent portal exists |
| 2 | `01_PARENT_AUTHENTICATION.md` | PAR-01 | P0 | Register/login/OTP/forgot ✅ |
| 3 | `02_PARENT_DASHBOARD.md` | PAR-02 | P0 | `parent_dashboard_page.dart` ✅ |
| 4 | `03_PARENT_PROFILE_AND_SETTINGS.md` | PAR-03 | P1 | `parent_settings_page.dart` ✅ |
| 5 | `04_PARENT_CHILD_LINKING_AND_MANAGEMENT.md` | PAR-04 | P0 | Create/view/edit sheet/OTP link/unlink ✅ |
| 6 | `05_PARENT_CHILD_ACADEMIC_OVERVIEW.md` | PAR-05 | P0 | KPIs, weak areas, upcoming tasks ✅ |
| 7 | `06_PARENT_PERFORMANCE_ANALYTICS.md` | PAR-06 | P1 | Mastery breakdown & trends ✅ |
| 8 | `07_PARENT_TEST_RESULTS.md` | PAR-07 | P0 | `parent_results_page.dart` (read-only) ✅ |
| 9 | `08_PARENT_WEEKLY_REPORT_AND_DAILY_BRIEFINGS.md` | PAR-08 | P0 | Text ✅ Premium; native voice TTS missing |
| 10 | `09_PARENT_ATTENDANCE_AND_ACTIVITY.md` | PAR-09 | P1 | `active_days`, streak, heatmap (no school attendance API) |
| 11 | `10_PARENT_STUDY_PROGRESS.md` | PAR-10 | P1 | Syllabus mastery + schedule progress ✅ |
| 12 | `11_PARENT_AI_INSIGHTS.md` | PAR-11 | P1 | Attention flags & recommended action ✅ |
| 13 | `12_PARENT_STUDY_SCHEDULE.md` | PAR-12 | P0 | Generate/viewer/history/day detail ✅ |
| 14 | `13_PARENT_NOTIFICATIONS.md` | PAR-13 | P2 | Email/report settings ✅; push unavailable |
| 15 | `14_PARENT_SUBSCRIPTION_AND_PAYMENTS.md` | PAR-14 | P0 | `subscription_page.dart` ✅; cancel/reconcile missing |
| 16 | `15_PARENT_PAYMENT_HISTORY.md` | PAR-15 | P1 | Backend ready; Flutter method missing |
| 17 | `16_PARENT_SUPPORT_AND_HELP.md` | PAR-16 | P3 | Password recovery & operator contact; no ticket API |
| 18 | `17_PARENT_NAVIGATION_MAP.md` | PAR-17 | P1 | `routes.dart` + `app_router.dart` |
| 19 | `18_PARENT_API_MAPPING.md` | PAR-18 | P0 | Consolidated Parent endpoint → DTO → provider map |
| 20 | `19_PARENT_IMPLEMENTATION_PLAN.md` | PAR-19 | P0 | Step-by-step build/hardening plan |
| 21 | `20_PARENT_TESTING_AND_ACCEPTANCE_CRITERIA.md` | PAR-20 | P0 | Positive/negative/RBAC/network E2E criteria |

---

## E. Phase 4 — SuperAdmin Modules (`03_SUPERADMIN_DOCUMENTATION/`)

All SuperAdmin modules are **new to Flutter** (backend & React web complete).

| Order | File | Module ID | Priority | Backend support |
|---|---|---|---|---|
| 1 | `00_SUPERADMIN_OVERVIEW.md` | ADM-00 | P0 | Complete |
| 2 | `01_SUPERADMIN_AUTHENTICATION_AND_SECURITY.md` | ADM-01 | P0 | `/login`, `/logout`, `get_current_superadmin` |
| 3 | `02_SUPERADMIN_DASHBOARD.md` | ADM-02 | P0 | `/overview`, `/workflow-stats` |
| 4 | `03_USER_MANAGEMENT.md` | ADM-03 | P0 | `/users`, `/users/action` |
| 5 | `04_STUDENT_MANAGEMENT.md` | ADM-04 | P1 | `/users` (students), `/users/action`, `/tests` |
| 6 | `05_PARENT_MANAGEMENT.md` | ADM-05 | P1 | `/users` (parents), `/subscriptions` |
| 7 | `06_ROLE_AND_PERMISSION_MANAGEMENT.md` | ADM-06 | P2 | Fixed JWT roles; no dynamic role-editor API |
| 8 | `07_SUBSCRIPTION_PLAN_MANAGEMENT.md` | ADM-07 | P0 | `/plans/manage`, `PUT /plans/{plan_id}` |
| 9 | `08_SUBSCRIPTION_MONITORING.md` | ADM-08 | P0 | `GET /subscriptions?status=` |
| 10 | `09_PAYMENT_AND_REVENUE_ANALYTICS.md` | ADM-09 | P0 | `GET /payments/report` |
| 11 | `10_CONTENT_AND_STUDY_MATERIAL_MANAGEMENT.md` | ADM-10 | P1 | `/flashcards*`, `/colleges*`, `/pyq-documents*` |
| 12 | `11_SUBJECT_AND_SYLLABUS_MANAGEMENT.md` | ADM-11 | P2 | `/hermes/admin/seed-topics`, `/pyq-coverage`; no full syllabus CMS |
| 13 | `12_TEST_AND_QUESTION_MANAGEMENT.md` | ADM-12 | P0 | `/questions*`, `/import-csv`, `/assessments` |
| 14 | `13_AI_CONFIGURATION_AND_MONITORING.md` | ADM-13 | P1 | `/system-config`, `/analytics` |
| 15 | `14_SYSTEM_ANALYTICS.md` | ADM-14 | P1 | `/overview`, `/workflow-stats`, `/public-stats` |
| 16 | `15_NOTIFICATIONS_AND_ANNOUNCEMENTS.md` | ADM-15 | P3 | **Not implemented** in backend |
| 17 | `16_SYSTEM_SETTINGS.md` | ADM-16 | P1 | `GET/PUT /system-config` |
| 18 | `17_AUDIT_LOGS_AND_SECURITY.md` | ADM-17 | P1 | `audit_events` written; no dedicated audit-list API |
| 19 | `18_SUPPORT_AND_ISSUE_MANAGEMENT.md` | ADM-18 | P2 | `/pyq-reports`, `/pyq-reports/{id}/resolve` |
| 20 | `19_SUPERADMIN_NAVIGATION_MAP.md` | ADM-19 | P1 | To design |
| 21 | `20_SUPERADMIN_API_MAPPING.md` | ADM-20 | P0 | 36 endpoints |
| 22 | `21_SUPERADMIN_IMPLEMENTATION_PLAN.md` | ADM-21 | P0 | Step-by-step build plan |
| 23 | `22_SUPERADMIN_TESTING_AND_ACCEPTANCE_CRITERIA.md` | ADM-22 | P0 | RBAC + admin workflow criteria |

---

## F. Phase 5 & Phase 6 — Shared, Architecture, QA & Release

- **Phase 5a — `04_SHARED_MODULES/` (11 files):** Authentication, Firebase Integration, API Client & Interceptors, Error Handling, Notification System, Subscription & Entitlements, Payment Integration, File Upload & Storage, AI Integration, Theme & Design System, Common Widgets. *(Referenced by persona docs — never duplicated.)*
- **Phase 5b — `05_FLUTTER_ARCHITECTURE/` (9 files):** Project Structure, Architecture Pattern, State Management, Routing & Navigation, Data Models, Repository Layer, Service Layer, Responsive Design, Security Guidelines.
- **Phase 6 — `06_QA_AND_RELEASE/` (10 files):** Testing Strategy, Unit Testing, Widget Testing, Integration Testing, API Testing, Role-Based Access Testing, Performance Testing, Android Release, iOS Release, Release Checklist.

---

## G. Implementation Order Within the Flutter Codebase (After Documentation Approval)

1. **Foundation fixes:** Pin `material_ui`, port Light Lavender Luxury tokens, add iOS camera/photo plist keys, extend `Session` with `AppRole.superAdmin`.
2. **Student gaps:** Add `/child/subscription`, extend payment data source (status/history/cancel/reconcile), unify settings/profile.
3. **Parent gaps:** Payment history/cancel/reconcile UI, optional `flutter_tts` voice briefing.
4. **SuperAdmin mobile module:** New `features/superadmin/` (auth → dashboard → users → subscriptions/plans → payments → CMS moderation → monitoring → settings).
5. **Hardening & release:** RBAC/E2E suites, staging Firestore indexes, signed Android AAB & iOS build.
