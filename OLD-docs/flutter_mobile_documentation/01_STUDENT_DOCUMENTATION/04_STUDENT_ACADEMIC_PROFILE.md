# Student Module — Academic Profile

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Academic Profile (Target Exam, Exam Date, Subject Weightages & Syllabus Scope) |
| **Persona** | Student |
| **Module ID** | `STU-04` |
| **Priority** | **P1** |
| **Dependencies** | `STU-00` (`00_STUDENT_OVERVIEW.md`), `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-03` (`03_STUDENT_PROFILE_AND_SETTINGS.md`); feeds `STU-05` (Subjects & Syllabus), `STU-09` (Diagnostic Tests), `STU-15` (Personalized Study Plan) |
| **Current implementation status** | **Backend:** Fully implemented for **Parent-managed** exam selection & weightages (`exam_router.py` uses `get_current_parent_testing` — **students receive `403`**); student read-only academic summary available via `GET /api/hermes/today` + `GET /api/auth/me/child` · **Web:** Parent onboarding wizard complete; no Student academic-profile editor · **Flutter:** `OnboardingExamSelectPage` (Parent Step 3) complete; **no Student Academic Profile screen exists** |
| **Source files analysed** | `Backend/routers/{exam,hermes,preferences}_router.py`, `Backend/models/exam_models.py`, `Backend/services/{exam_service,child_service,hermes_insights_service}.py`, `Backend/data/exam_dates.json`, `Frontend_Website/src/pages/LandingAndAuth.tsx`, `Frontend_Website/src/components/AppShell.tsx`, `Android_App/lib/features/onboarding/presentation/pages/{onboarding_exam_select_page,onboarding_preferences_page}.dart`, `Android_App/lib/features/onboarding/presentation/controllers/onboarding_controller.dart`, `Android_App/lib/features/onboarding/data/datasources/onboarding_wizard_remote_data_source.dart`, `Android_App/lib/features/parent/data/dto/exam_dtos.dart`, `Android_App/lib/router/{routes,app_router}.dart` |

---

## B. Module Purpose

- **Why it exists:** Shows the student their target exam (`JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`), exam date & countdown, subject weightages, class/level, and syllabus scope — and lets them choose a **local practice-focus filter** without mutating parent-owned exam configuration.
- **Problem it solves:** Prevents students from accidentally calling parent-only onboarding endpoints (`POST /exam/select` creates a new diagnostic test; `GET/PUT /exam/preferences` return `403` for student tokens).
- **Who uses it:** Authenticated students (read-only academic record + local practice filter); parents own academic configuration via the Parent Portal.
- **Expected outcome:** Students see an accurate, read-only academic profile synchronized with `exam_selections` and `children`, with a clear "Managed by your parent" notice.

---

## C. Existing Application Analysis

### C.1 Role Boundary (Verified in `Backend/routers/exam_router.py`)

| Endpoint | Dependency | Student token allowed? | Reason |
|---|---|---|---|
| `GET /api/onboarding/exams/available` | None (OPEN) | ✅ Yes | Public list of future exam dates & subjects |
| `POST /api/onboarding/exam/select` | `Depends(get_current_parent_testing)` + `_resolve_parent_scope` + `authorize_student_target` | ❌ **`403`** (`This endpoint requires a parent account.`) | Creates `exam_selections/{child_id}` AND auto-creates a diagnostic test |
| `GET /api/onboarding/exam/preferences` | `Depends(get_current_parent_testing)` + `authorize_student_target` | ❌ **`403`** | Parent-only read of `exam_selections` |
| `PUT /api/onboarding/exam/preferences` | `Depends(get_current_parent_testing)` + `_resolve_parent_scope` | ❌ **`403`** | Parent-only update of weightages / `exam_date` |
| `GET /api/onboarding/status` | `Depends(get_current_parent_testing)` | ❌ **`403`** | Parent onboarding checklist |
| `GET /api/hermes/today` | `resolve_child_access` (Student self ✅) | ✅ Yes | Returns `exam_scope`, `days_until_exam`, `targets`, `completion_pct`, `plan` |
| `GET /api/hermes/progress` | `resolve_child_access` (Student self ✅) | ✅ Yes | Returns `exam_scope`, `total_in_scope`, `counts`, `completion_pct` |
| `GET /api/auth/me/child` | Student JWT | ✅ Yes | Returns `grade`, `age`, `current_level`, `target_exam` |

### C.2 React Web Reference
- `Frontend_Website/src/pages/LandingAndAuth.tsx` (Parent Onboarding Step 2/3): fetches `/api/onboarding/exams/available`, renders exam cards, exam-date chips, and PCM/PCB subject weight sliders in 5% steps summing to 100%; submits `POST /api/onboarding/exam/select`.
- `Frontend_Website/src/components/AppShell.tsx:277-298`: client-side exam selector (`JEE Main 2026`, `JEE Advanced`, `NEET-UG (Medical)`, `MHT-CET`) stored in `AuthContext.selectedExam` (UI filter only).

### C.3 Existing Flutter Implementation
- **`OnboardingExamSelectPage`** (`Android_App/lib/features/onboarding/presentation/pages/onboarding_exam_select_page.dart`):
  - Titled `Parent Onboarding • Step 3 of 3` — **Parent wizard screen**, requires `child_id` query param.
  - `initState` calls `onboardingControllerProvider.notifier.onChildCreated(childId)` + `loadAvailableExams()`.
  - `_pickDate()` uses `showDatePicker(firstDate: now + 30 days, lastDate: now + 900 days)` — matching backend `validate_exam_date(..., min_days=30)` (`exam_service.py:293-298`).
  - Subject sliders: `Slider.adaptive(min: 10, max: 70, divisions: 12)` → **5% steps**; header shows `${state.weightTotal}%` in green when `== 100`, red otherwise.
  - Submit button `Finish & Seed Syllabus Topics` → `submitExamSelection()` → `/parent/dashboard`.
- **DTOs (`Android_App/lib/features/parent/data/dto/exam_dtos.dart`):** `AvailableExam`, `AvailableExamsResponse`, `ExamSelectionRequest` (`exam_type`, `exam_date`, `subject_preferences`), `ExamSelectionResponse` (`child_id`, `exam_type`, `exam_date`, `subject_preferences`, `days_until_exam`, `diagnostic_test_id`, `created_at`).

### C.4 Backend Business Rules (`exam_models.py`, `exam_service.py`)
- **Exam types:** `JEE_MAIN`, `JEE_ADVANCED`, `NEET`, `MHT_CET`.
- **Subjects:** JEE → `{Physics, Chemistry, Mathematics}`; NEET → `{Physics, Chemistry, Biology}`; MHT-CET → **either** PCM **or** PCB (`exam_models.py:162-173`).
- **Weightages:** Non-negative integers summing to **exactly 100**.
- **Exam date:** Pydantic requires `> now`; service `select_exam` additionally requires **≥ 30 days in the future** (`400 "Exam date must be at least 30 days in the future"`).
- **Side effect of `/exam/select`:** Creates `exam_selections/{child_id}` and immediately creates a diagnostic test (`create_diagnostic_test`, default `scheduled_date = now`).
- **`PUT /exam/preferences`:** Accepts a raw weightage map `{"Physics": 40, ...}` or wrapped `{"subject_preferences": {...}, "exam_date": "..."}` (`exam_router.py:454-458`); `ExamService.update_subject_preferences` pops optional `exam_date` and updates `subject_preferences` + `updated_at`.
- **Available dates:** `ExamService.get_available_exams()` reads `Backend/data/exam_dates.json` and filters out past dates (`>= today_iso`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| View Academic Identity | Name, class (9–12), age, current level | Open `/child/academic-profile` | Read-only fields from student profile | Backend ready; Flutter UI missing | `GET /api/auth/me/child` | Student self | No Student screen yet |
| View Target Exam & Countdown | Selected exam(s), exam date, days remaining | View Exam Target card | Shows real `exam_scope` & `days_until_exam`; neutral prompt if unset | Backend ready; Flutter UI missing | `GET /api/hermes/today` | Student self | Null exam date must not show 0 days (see `STU-02`) |
| View Subject Weightages & Syllabus Progress | PCM/PCB split + mastered/in-scope counts | View Progress card | Shows weightage chips + `completion_pct` | Partially implemented | `GET /api/hermes/today`, `GET /api/hermes/progress` | Student self | Exact weightage map lives in parent-only `exam_selections`; student sees `exam_scope` + mastery counts |
| Browse Available Exams & Dates | Reference list of upcoming JEE/NEET/MHT-CET dates | Tap "View exam calendar" | Lists future official dates from config | Fully implemented | `GET /api/onboarding/exams/available` (OPEN) | Any authenticated user | — |
| Local Practice-Focus Filter | Choose which in-scope exam/subject to practice right now | Select chip (e.g. JEE Main vs Advanced) | Filters PYQ/Practice queries locally; persisted on device | Partially implemented | Local `SharedPreferences` + `/api/cpyqb/*` | Local UI | Does not mutate `exam_selections` |
| Change Target Exam / Exam Date | Switch exam board or date | Tap Change Exam | **Parent-only** — show "Ask your parent to update your exam target" | Parent-only | `POST /api/onboarding/exam/select`, `PUT /api/onboarding/exam/preferences` | Parent JWT | Student gets `403` |
| Adjust Subject Weightages | Change PCM/PCB % split | Move sliders | **Parent-only** | Parent-only (reference UI exists in `OnboardingExamSelectPage`) | `PUT /api/onboarding/exam/preferences` | Parent JWT | Student gets `403` |

---

## E. Screen-by-Screen Documentation

### E.1 `StudentAcademicProfilePage` (`/child/academic-profile` 🆕)
1. **Screen name & purpose:** `StudentAcademicProfilePage` — read-only academic identity, target exam summary, syllabus progress, and local practice-focus selector.
2. **Entry point:** `StudentSettingsPage` → `Academic Profile` (`STU-03`), or `ChildDashboardPage` exam-countdown card tap.
3. **Navigation destinations:**
   - Back → `/child/settings` (or `/child/dashboard`).
   - `Browse Syllabus Tree` → `STU-05` (`/child/mentor` topics or syllabus view).
   - `Practice PYQs` → `/child/pyq` with local focus applied.
   - `View Study Plan` → `/child/schedule`.
4. **UI layout:**
   - `AppBar`: `Academic Profile`.
   - Card 1 — **Academic Identity:** Class (`Class 11`), Age, Current Level (`StatusPill`), Target Exam(s) chips (`JEE MAIN`, `JEE ADVANCED`).
   - Card 2 — **Exam Countdown & Scope:** Days until exam (or "Exam date not set"), `completion_pct` progress bar (`GlassProgress`), in-scope topic count.
   - Card 3 — **Subjects in Scope:** Subject chips derived from selected exam(s) (`Physics`, `Chemistry`, `Mathematics` / `Biology`) + per-subject mastery summary where available.
   - Card 4 — **Practice Focus (On This Device):** Segmented chips for in-scope exams/subjects; caption *"Only changes what you practice on this device. Your parent manages your official exam target."*
   - Card 5 — **Exam Calendar (Reference):** Expandable list from `GET /api/onboarding/exams/available`.
   - Informational banner: *"Target exam, exam date, and subject weightages are managed by your parent."*
5. **Buttons & actions:** Practice-focus chips (save locally), Retry, Browse Syllabus, Practice PYQs.
6. **Forms & validation:** No backend-mutating forms for students. Local practice focus must be one of the student's `exam_scope` entries (fallback to first scope entry).
7. **Loading state:** `SkeletonLoader` cards while `/api/auth/me/child`, `/api/hermes/today`, `/api/hermes/progress`, and `/api/onboarding/exams/available` resolve in parallel.
8. **Empty state:** If `exam_scope` is empty / `days_until_exam` is `null`, show: *"No exam target set yet. Ask your parent to complete Exam Selection in the Parent Portal."*
9. **Error state:** Per-card retry on network/500 failure; on `401`, trigger single-flight refresh first.
10. **Success state:** Snackbar "Practice focus updated" when local focus changes.
11. **Responsive & accessibility:** Single column on phone; 2-column grid on tablet (`Identity + Exam Countdown` left, `Subjects + Practice Focus` right); progress bar exposes `Semantics(value: "X% syllabus mastered")`; ≥48dp chips.
12. **API calls triggered:** `GET /api/auth/me/child`, `GET /api/hermes/today`, `GET /api/hermes/progress`, `GET /api/onboarding/exams/available`. **Never** calls `/api/onboarding/exam/preferences` or `/exam/select` with a student token.
13. **Permission requirements:** Student JWT.

### E.2 Reference — Parent `OnboardingExamSelectPage` (Not for Student Shell)
- **Purpose:** Documents where academic-profile writes actually happen (Parent wizard Step 3).
- **Controls:** Exam `GlassChip`s → future date `GlassChip`s / `showDatePicker` (30–900 days out) → 3 subject sliders (10–70%, 5% steps, live total must equal 100%) → `POST /api/onboarding/exam/select` → seed micro-topics → `/parent/dashboard`.
- **Student boundary:** Must never be routed from `ChildShellPage`.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/auth/me/child` | Student JWT | — | `200` `{ child_id, name, age, grade, current_level, target_exam?, ... }` | `401`, `404`, `500` | `StudentAcademicProfilePage` | Show retry banner; keep local focus usable |
| `GET` | `/api/hermes/today` | Student JWT | `child_id?` | `200 TodayResponse` (`exam_scope`, `days_until_exam: int?`, `completion_pct`, `targets[]`, `locked_topics[]`, `plan`) | `401`, `403`, `500` | `StudentAcademicProfilePage` | Countdown card retry |
| `GET` | `/api/hermes/progress` | Student JWT | `child_id?` | `200 HermesProgress` (`child_id`, `exam_scope`, `total_in_scope`, `counts: Map<String,int>`, `completion_pct`, `locked_topics`) | `401`, `403`, `500` | `StudentAcademicProfilePage` | Progress card retry |
| `GET` | `/api/onboarding/exams/available` | OPEN (JWT attached if present) | — | `200 AvailableExamsResponse` (`exams[]`: `exam_type`, `exam_name`, `available_dates[]`, `subjects[]`) | `500` (missing/invalid `exam_dates.json`) | `StudentAcademicProfilePage` (reference section) | Hide calendar section with retry; do not block profile |
| `POST` | `/api/onboarding/exam/select` | **Parent JWT** (`parent_id`, `child_id` query) | `ExamSelectionRequest` | `201 ExamSelectionResponse` | **`403` for Student**, `400` (<30d / weights ≠ 100), `404` | Parent `OnboardingExamSelectPage` only | Never call from Student UI |
| `GET` / `PUT` | `/api/onboarding/exam/preferences` | **Parent JWT** (`child_id` query) | PUT: weightage map or `{subject_preferences, exam_date?}` | `200 ExamSelectionResponse` | **`403` for Student**, `400`, `404` | Parent Portal only | Never call from Student UI |

```mermaid
flowchart LR
    subgraph StudentApp["Student App (Student JWT)"]
        P["StudentAcademicProfilePage"]
        P -->|Read identity| A1["GET /api/auth/me/child"]
        P -->|Read exam scope & countdown| A2["GET /api/hermes/today"]
        P -->|Read mastery counts| A3["GET /api/hermes/progress"]
        P -->|Reference dates| A4["GET /api/onboarding/exams/available (OPEN)"]
        P -->|Local filter only| LS[("SharedPreferences<br/>practice_focus")]
        P -. "403 — blocked" .-> X["/api/onboarding/exam/select<br/>/api/onboarding/exam/preferences"]
    end
    subgraph ParentApp["Parent App (Parent JWT)"]
        W["OnboardingExamSelectPage / Parent Portal"] -->|Writes exam & weights| X
    end
```

---

## G. Database Documentation

| Collection / store | Verified fields | Student operation | Ownership |
|---|---|---|---|
| `children` | `grade`, `age`, `current_level`, `target_exam` | Read via `/api/auth/me/child` | Parent writes; Student reads self |
| `exam_selections` (doc ID = `child_id`) | `child_id`, `parent_id`, `exam_type`, `exam_date` (ISO), `subject_preferences: Map<String,int>`, `days_until_exam`, `diagnostic_test_id`, `created_at`, `updated_at` | Read **indirectly** via `/api/hermes/today` & `/progress` (direct `/exam/preferences` is parent-only) | Parent writes; Student reads scoped summary |
| `exam_preferences` | `{parent_id}_{child_id}` preferences | Managed during child creation/onboarding | Parent |
| `micro_states` & `micro_topics` | `exam_codes`, `state`, `concept_wall_locked` | Aggregated by `/api/hermes/progress` (`counts`, `total_in_scope`, `completion_pct`) | Student self |
| Local `SharedPreferences` | `student.practice_focus` | Read/write on device (non-sensitive filter) | Local device only |

---

## H. Flutter Implementation Specification (No Code)

- **New screen:** `Android_App/lib/features/child/presentation/pages/student_academic_profile_page.dart` (`StudentAcademicProfilePage`).
- **Route:** `AppRoutes.childAcademicProfile = '/child/academic-profile'` inside `ChildShellPage`; linked from `StudentSettingsPage` (`STU-03`).
- **Providers:**
  - Reuse `studentProfileProvider` (`STU-03`), `todayProvider` (`/api/hermes/today`), and add `hermesProgressProvider` (`GET /api/hermes/progress`).
  - Add `availableExamsProvider` (`FutureProvider` wrapping `GET /api/onboarding/exams/available`, cached for the session).
  - Add `practiceFocusProvider` (`NotifierProvider` persisted in `SharedPreferences`, validated against `exam_scope`).
- **DTOs:** Reuse `HermesTodayDto`, add `HermesProgressDto` (`exam_scope`, `total_in_scope`, `counts`, `completion_pct`, `locked_topics`), reuse `AvailableExamsResponse` from `exam_dtos.dart`.
- **Do not reuse `OnboardingExamSelectPage` for students** — it writes `exam_selections` and requires a Parent token. If weightage sliders are ever needed for a local "focus preview", keep them strictly local and clearly labeled as a preview.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add `HermesProgressDto` + `getHermesProgress()` to Student home/Hermes data source | Typed `/api/hermes/progress` response | `STU-01` |
| 2 | Add `availableExamsProvider` wrapping `GET /api/onboarding/exams/available` | Cached list of future exam dates & subjects | Step 1 |
| 3 | Create `/child/academic-profile` route + link from `StudentSettingsPage` | Guarded Student route | `STU-03` |
| 4 | Build `StudentAcademicProfilePage` Cards 1–3 (Identity, Countdown, Subjects & Mastery) | Real read-only data; neutral state when `days_until_exam == null` | Steps 1–3 |
| 5 | Build Card 4 (Local Practice Focus chips) persisted in `SharedPreferences` | Validated against `exam_scope`; survives restart | Step 4 |
| 6 | Build Card 5 (Reference Exam Calendar) + "Managed by your parent" notice | Future dates render; no write buttons to parent endpoints | Step 2 |
| 7 | Wire "Practice PYQs" to pass local focus into `PyqBankPage` initial filter | PYQ list opens pre-filtered to chosen exam/subject | Step 5 (`STU-07`) |
| 8 | Add responsive 2-column tablet layout & semantic progress labels | Zero overflow; AA contrast; ≥48dp chips | Phase 5 theme |
| 9 | Verify zero calls to parent-only `/exam/select` or `/exam/preferences` in Student mode | Network inspector shows only allowed GETs | Steps 4–8 |
| 10 | Execute widget, RBAC, empty-date & offline tests (§J) | All §J criteria pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student with `JEE_MAIN` + `JEE_ADVANCED` scope opens Academic Profile | Positive | Both exam chips render; PCM subjects shown; real `completion_pct` displayed |
| Student with `NEET` scope | Positive | `Physics`, `Chemistry`, `Biology` shown (no Mathematics) |
| Student with `MHT_CET` (PCB or PCM) | Positive | Correct stream subjects displayed from `exam_scope`/config |
| Student without exam selection (`exam_scope: []`, `days_until_exam: null`) | Empty data | Honest "Ask your parent to complete Exam Selection" prompt; **no** "Exam Tomorrow!" or `0 days` countdown |
| Tap `/api/onboarding/exam/preferences` with Student JWT (API test) | Negative / RBAC | Backend returns `403 This endpoint requires a parent account.`; UI never calls it |
| Change Local Practice Focus → restart app | Persistence | Selected focus restored; invalid stored focus falls back to first `exam_scope` entry |
| `/api/onboarding/exams/available` returns `500` | Partial failure | Identity & Countdown cards still render; calendar section shows retry |
| Past dates in `exam_dates.json` | Config filtering | Backend omits past dates (`>= today_iso`); UI never offers past dates |
| Weightage validation (Parent reference test) | Boundary | Total ≠ 100% disables/blocks submit; exam date < 30 days returns `400` |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | Zero overflow; progress bar announces percentage; chips ≥48dp |
| E2E: Parent sets exam → Student views Academic Profile → practices filtered PYQs | E2E | Student sees parent's exam scope immediately and practices the right subject set |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU04-GAP-01 (P1 — parent-only academic endpoints):** All `/api/onboarding/exam/*` write/read-preference routes and `/status` enforce `get_current_parent_testing` (`exam_router.py:209,336,437,534`). Any Student UI attempting to read `/exam/preferences` or edit weightages receives `403`.
2. **STU04-GAP-02 (P2 — no Student academic-profile screen):** Neither React web nor Flutter exposes a Student academic-profile view; students currently see only fragments on the Dashboard.
3. **STU04-GAP-03 (P2 — exam-date floor mismatch between schema and service):** `ExamSelectionRequest` Pydantic validator allows any future date (`exam_models.py:113`), while `ExamService.select_exam` rejects dates `< 30 days` with `400` (`exam_service.py:293-298`). Flutter's date picker already enforces 30 days; document this so API tests expect `400` (service) vs `422` (Pydantic).
4. **STU04-GAP-04 (P2 — side effect of `/exam/select`):** Re-selecting an exam via `POST /exam/select` unconditionally calls `create_diagnostic_test` (`exam_service.py:318-324`). Keeping exam changes parent-only prevents students from accidentally spawning duplicate diagnostic tests.

### Recommendations (Not Confirmed Bugs)
- If students need to read exact subject weightages in a future release, expose them through a read-only student-safe field in `/api/hermes/today` or `/api/auth/me/child` rather than relaxing `/api/onboarding/exam/preferences` (which is tied to parent onboarding).
- Keep "Local Practice Focus" clearly labeled as a device filter so students understand it does not change their parent-configured study plan.
