# ARC-01 — Flutter Project Structure & Module Boundaries

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-01` |
| **Module Name** | Flutter Project Structure, Feature Module Boundaries, Folder Conventions & Incremental Migration Map |
| **Persona** | **Architecture (Shared)** — governs Student, Parent, and SuperAdmin code organization in `Android_App/` |
| **Priority** | **P1** (**`parent/` and `child/` are multi-context god-features with duplicate onboarding data sources and a 1,570-line dashboard page** `ARC01-GAP-01`; **37 files still use `flutter_riverpod/legacy.dart` `StateNotifier`/`StateProvider`** `ARC01-GAP-02`; **zero `superadmin`, `notifications`, or `help` feature modules** `ARC01-GAP-03`; **`dto/` vs `dtos/` & `domain/` layout drift + committed golden failure diffs** `ARC01-GAP-04`) |
| **Dependencies** | Approved Phase 2–4 navigation/API maps (`STU-21`–`23`, `PAR-17`–`19`, `ADM-19`–`21`) and Phase 5 `SHR-01`–`SHR-11`; parent documents for `ARC-02` (`ARCHITECTURE_PATTERN.md`), `ARC-03` (`STATE_MANAGEMENT.md`), and `ARC-04` (`ROUTING_AND_NAVIGATION.md`) |
| **Current implementation status** | **Partially implemented (evolvable, not a rewrite).** `Android_App/lib/` already separates `core/`, `router/`, and **13** `features/<name>/{data,domain,presentation}` modules with `json_serializable` `.g.dart` codegen and matching `test/features/<name>/` tests. **However:** `parent/` mixes auth, onboarding, child CRUD, goals, homework, and analytics; `child/` mixes student home, profile, and diagnostic test-taking; onboarding data sources exist in **both** `onboarding/` and `parent/`; `superadmin/` is absent (`GAP-02`); `app_router.dart` is a 581-line flat route table |
| **Source files analysed** | Full recursive tree of `Android_App/lib/` (all `.dart` files excluding `.g.dart`), `Android_App/test/`, `Android_App/integration_test/` (7 files), `Android_App/analysis_options.yaml`, `Android_App/pubspec.yaml`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/{parent,child,onboarding,payment}/` |

---

## B. Module Purpose

- **Why this module exists:** To define **where every new Dart file belongs** so that adding SuperAdmin (`ADM-00`–`22`), completing Parent/Student features, and applying Light Lavender UI (`SHR-10`/`11`) does not deepen the existing god-features or create duplicate repositories.
- **Migration philosophy — Strangler Fig, never big-bang rewrite:**
  1. Keep `Android_App/` as the single Flutter codebase (`applicationId = "ai.eklavya.app"`).
  2. Establish uniform conventions first; move/split existing files **incrementally with passing tests after each move**, keeping temporary export shims where needed so imports never break mid-migration.
  3. Reuse the existing FastAPI `/api/*` backend, custom HS256 sessions (`SHR-01`), Dio client (`SHR-03`), and glass design system (`SHR-10`/`11`).

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Current `Android_App/lib/` Layout (Actual)

```text
Android_App/
├── pubspec.yaml                  # Riverpod 3.4.3, dio 5.11.1, go_router 18.1.3, material_ui: any
├── analysis_options.yaml         # flutter_lints + 4 custom rules; excludes build/android/ios/*.g.dart
├── lib/
│   ├── main.dart                 # SharedPreferences init + ProviderScope
│   ├── app.dart                  # MaterialApp.router (inline deepPurple seed — SHR10-GAP-01)
│   ├── core/
│   │   ├── config/               # app_config.dart (EKLAVYA_BASE_URL, release validation)
│   │   ├── design_system/        # tokens/, components/ (16), glass_surface, glass_background, catalog
│   │   ├── logging/              # log_sanitizer.dart
│   │   ├── network/              # dio_provider, auth_interceptor, api_error(_mapper), api_result, sse_client
│   │   └── session/              # session, session_scope (parent|child), session_manager, secure_storage, events
│   ├── router/                   # routes.dart (183 lines), app_router.dart (581 lines)
│   └── features/                 # 13 modules:
│       ├── ai_hub/               # OCR + SSE doubt solver + image_picker_gateway
│       ├── analytics/            # results viewer, AI processing status, local + remote DS
│       ├── auth/                 # child_login + session_repository (Parent auth lives in parent/!)
│       ├── child/                # student dashboard, profile CRUD, diagnostic runner, test_local_data_source
│       ├── custom_test/          # CTG 2-step builder, CBT runner/report, cbt_local_store, homework_join_page
│       ├── mentor/               # Hermes Socratic chat
│       ├── onboarding/           # preferences + exam select wizard
│       ├── parent/               # Parent login/register/forgot/verify/welcome, dashboard (1,570 lines),
│       │                         # goals, homework_builder, classroom_analytics, schedule_test, settings,
│       │                         # PLUS onboarding_remote_data_source.dart (duplicate of onboarding/)
│       ├── payment/              # plans, checkout, razorpay_gateway, subscription_page
│       ├── pyq/                  # PYQ bank & filters
│       ├── revision/             # notebooks, error notebook, flashcards (revision_hub_page 752 lines)
│       ├── schedule/             # study schedule generate/day/week/history + local DS
│       └── tools/                # rank predictor, cutoffs, OMR (phantom endpoint SHR08-GAP-01)
├── test/                         # core/, features/<name>/, helpers/fake_secure_storage.dart
│   └── core/design_system/failures/  # 8 committed *_isolatedDiff/*_maskedDiff/*_testImage PNGs (ARC01-GAP-04)
└── integration_test/             # 7 widget-level flows using fake sessions/repos (PAR20-GAP-03)
```

### C.2 Confirmed Structural Findings

1. **`ARC01-GAP-01` (P1 — God-features & duplicate onboarding data sources):**
   - `features/parent/` contains **4 bounded contexts**: (a) Parent authentication (`parent_login_page`, `parent_register_page`, `parent_forgot_password_page`, `verify_email_page`, `verify_phone_page`, `welcome_page`), (b) child/family management, (c) parent monitoring (dashboard, results, classroom analytics, schedule test), and (d) goals/homework/settings. It also carries `data/datasources/onboarding_remote_data_source.dart` + `data/repositories/onboarding_repository_impl.dart` **in parallel with** `features/onboarding/data/...` (`onboarding_wizard_remote_data_source.dart`).
   - `features/child/` mixes student dashboard, profile CRUD, diagnostic test-taking (`child_test_runner_page.dart` 738 lines, `test_session_controller.dart`), and `test_local_data_source.dart`.
   - `parent_dashboard_page.dart` is **1,570 lines**; `ctg_controller.dart` is **760 lines**; `revision_hub_page.dart` is **752 lines**.
2. **`ARC01-GAP-02` (P1 — Legacy Riverpod API across 37 files):** 37 controller/provider/page files import `package:flutter_riverpod/legacy.dart` (`StateNotifier`/`StateProvider`) despite `flutter_riverpod: ^3.4.3`, while newer code (`session_expiration_controller.dart`) uses `Notifier`. See `ARC-03`.
3. **`ARC01-GAP-03` (P1 — Missing feature modules & monolithic router):** No `features/superadmin/` (`GAP-02`), no `features/notifications/` (`SHR-05`), no `features/help/` (`PAR-16`/`STU-20`). All 581 lines of route parsing/guards live in one `router/app_router.dart` instead of per-role route modules (`ARC-04`).
4. **`ARC01-GAP-04` (P2 — Folder & repo hygiene drift):**
   - DTO directory is `data/dto/` in 5 modules (`analytics`, `auth`, `child`, `parent`, `schedule`) and `data/dtos/` in 8 modules.
   - Domain repositories sit directly in `domain/` in `auth` (`auth_repository.dart`), `parent` (`parent_repository.dart`), and `child` (`child_repository.dart`, `child_profile_validators.dart`), vs. `domain/repositories/` elsewhere.
   - `test/core/design_system/failures/` contains 8 committed golden-diff PNGs (`*_isolatedDiff.png`, `*_maskedDiff.png`, `*_testImage.png`).
   - `pubspec.yaml:48` uses unpinned `material_ui: any` (`SHR10-GAP-03`).

---

## D. Target Flutter Folder Structure

The target keeps the existing `core/` + `features/<context>/{data,domain,presentation}` architecture and splits only the overloaded contexts:

```text
Android_App/
├── pubspec.yaml
├── analysis_options.yaml
├── lib/
│   ├── main.dart                         # Bootstrap: WidgetsFlutterBinding, env config, (optional Firebase), ProviderScope
│   ├── app.dart                          # EklavyaApp: ThemeData + EklavyaThemeExtension + MaterialApp.router
│   ├── core/
│   │   ├── config/                       # app_config.dart, env/flavor definitions
│   │   ├── design_system/                # tokens/, glass_surface, glass_background, glass_capabilities, components/ (SHR-10/11)
│   │   ├── error/                        # (re-export api_error) + screen_error_boundary.dart (SHR-04)
│   │   ├── logging/                      # log_sanitizer.dart (no tokens/PII)
│   │   ├── network/                      # dio_provider, auth_interceptor, request_id_interceptor, api_error(_mapper),
│   │   │                                 # api_result, sse_client (SHR-03/04)
│   │   ├── session/                      # session, app_role (student|parent|superadmin), session_manager,
│   │   │                                 # secure_session_storage, session_events, session_providers (SHR-01)
│   │   ├── utils/                        # date/ist_utils.dart, progress_normalizer.dart (SHR11-GAP-01), validators.dart
│   │   └── widgets/                      # app-level composites: screen_error_boundary, offline_banner,
│   │                                     # upgrade_prompt_card, otp_input_row, responsive_data_table, filter_bar,
│   │                                     # confirm_dialog, permission_denied_state, soft_3d_icon_tile (SHR-11)
│   ├── router/
│   │   ├── routes.dart                   # Canonical path & name constants (grouped by persona)
│   │   ├── app_router.dart               # GoRouter assembly + root redirect + errorBuilder only
│   │   ├── guards.dart                   # Role/auth redirect & safe ?redirect= validation
│   │   ├── auth_routes.dart              # Public/Auth/Onboarding routes
│   │   ├── student_routes.dart           # Student StatefulShellRoute branches
│   │   ├── parent_routes.dart            # Parent StatefulShellRoute branches
│   │   └── superadmin_routes.dart        # SuperAdmin StatefulShellRoute branches (ADM-19)
│   └── features/
│       ├── auth/                         # Shared & role login/register/forgot/reset/verify + session_repository
│       │   ├── data/{datasources,dtos,repositories}/
│       │   ├── domain/{repositories,models}/
│       │   └── presentation/{controllers,pages,providers,widgets}/
│       ├── onboarding/                   # SINGLE owner of wizard preferences + exam selection (merges parent duplicate)
│       ├── student_home/                 # Renamed from child/ home+dashboard portion (Student Dashboard, Home Hub)
│       ├── student_profile/              # Student academic profile view/edit + Parent child create/edit/link
│       │                                 # (or child_management/ for Parent-side child CRUD — see §G)
│       ├── test_taking/                  # Diagnostic & CBT instructions, runner, local draft store, submission status
│       ├── custom_test/                  # CTG builder + custom test reports (uses test_taking runner or shared runner)
│       ├── homework/                     # Student join-code + assignment taking; Parent/Admin code lookup & analytics
│       ├── mentor/                       # Hermes Socratic chat, sessions, mastery quizzes
│       ├── ai_hub/                       # Snap & Solve OCR, SSE doubt solver, image picker gateway
│       ├── analytics/                    # My Test Results & Analytics + AI processing status
│       ├── schedule/                     # Personalized Study Schedule (generate, day/week, history, progress)
│       ├── pyq/                          # PYQ & NCERT Bank
│       ├── revision/                     # Smart Notebooks, Error Notebook, Flashcards
│       ├── tools/                        # AI Rank Predictor, College Cutoffs (OMR hidden until backend exists)
│       ├── parent_dashboard/             # Split from parent/: Parent Dashboard, Child Academic Overview, Progress
│       ├── parent_reports/               # Split from parent/: Child Test Results, Weekly Report & Daily Parent Briefings
│       ├── goals/                        # Split from parent/: Academic Goals
│       ├── notifications/                # Derived Reminder Center + notification preferences controller (SHR-05)
│       ├── subscription/                 # Renamed from payment/ (plans, Razorpay checkout, history, reconcile, entitlements)
│       ├── help/                         # FAQs, Contact Support, safe Copy Diagnostics (PAR-16 / STU-20)
│       └── superadmin/                   # NEW — SuperAdmin 14 modules (ADM-00–22):
│           ├── data/{datasources,dtos,repositories}/
│           ├── domain/{repositories,models}/
│           └── presentation/
│               ├── pages/                # dashboard, users, student_360, parent_360, roles, plans, subscriptions,
│               │                         # payments, content, syllabus, questions, assessments, issues, ai_config,
│               │                         # analytics, settings, audit (+ notifications if approved)
│               ├── controllers/
│               ├── providers/
│               └── widgets/
└── test/
    ├── core/                             # Mirrors lib/core (design_system, network, session, utils, widgets)
    ├── router/                           # Route table, guard matrix, deep-link & redirect tests (replaces flat route_test)
    ├── features/<context>/               # Mirrors lib/features/<context> (dtos, data_source, repository, controller, page)
    ├── helpers/                          # fake_secure_storage, pump_with_role_router, fake_dio_adapter, fixtures
    └── golden/                           # Light Lavender golden masters (failures/ gitignored)
```

---

## E. Dependency & Import Rules (Enforced in Code Review / Lint)

```mermaid
flowchart LR
    P["presentation/<br/>pages • controllers • providers • widgets"] --> D["domain/<br/>repository interfaces • models • validators"]
    Data["data/<br/>datasources • dtos • repository impls"] --> D
    P --> Core["core/<br/>network • session • design_system • widgets • utils"]
    Data --> Core
    D --> CoreTypes["core/session (AppRole) & core/network (ApiResult) only"]
    Core -.->|NEVER imports| Features["features/*"]
    F1["features/A"] -.->|NEVER imports B's data/ or presentation/| F2["features/B"]
```

1. **Inside a feature:** `presentation` depends on `domain` (repository interfaces + models); `data` implements `domain`; `domain` never imports Flutter widgets, Dio, or `data/`.
2. **`core/` never imports `features/`** (prevents circular dependency graphs).
3. **Cross-feature communication:** Use `core/session` (`activeSessionProvider`), `core/widgets`, or a `domain` interface exposed via a provider — **never** import another feature's `data/` data source or `presentation/` page directly.
4. **Router imports pages:** `lib/router/*_routes.dart` is the composition root allowed to import `presentation/pages/` across features; feature pages navigate using `AppRoutes` constants, not by importing sibling pages.

---

## F. File & Class Naming Conventions

| Layer | File Pattern | Class Pattern | Example |
|---|---|---|---|
| Page (route destination) | `<feature>_<detail>_page.dart` | `<Feature><Detail>Page` (`ConsumerStatefulWidget` / `ConsumerWidget`) | `parent_weekly_report_page.dart` → `ParentWeeklyReportPage` |
| Controller (stateful logic) | `<feature>_controller.dart` | `<Feature>Controller extends Notifier<State>` / `AsyncNotifier<T>` (`ARC-03`) | `briefing_controller.dart` → `BriefingController` |
| Provider (DI / derived state) | `<feature>_providers.dart` | `<feature>RepositoryProvider`, `<feature>ControllerProvider` | `superadmin_providers.dart` |
| Domain repository contract | `<feature>_repository.dart` (always inside `domain/repositories/`) | `abstract interface class <Feature>Repository` | `payment_repository.dart` |
| Data repository implementation | `<feature>_repository_impl.dart` | `<Feature>RepositoryImpl implements <Feature>Repository` | `payment_repository_impl.dart` |
| Remote data source | `<feature>_remote_data_source.dart` | `<Feature>RemoteDataSource` + `Impl` (takes `Dio`) | `superadmin_remote_data_source.dart` |
| Local data source | `<feature>_local_data_source.dart` | `<Feature>LocalDataSource` (takes `SharedPreferences` / `SecureSessionStorage` / DB) | `test_draft_local_data_source.dart` |
| DTOs (wire format) | **Always `data/dtos/<feature>_dtos.dart`** (unify `dto/` → `dtos/`) | `<Feature>Dto` with `fromJson`/`toJson` (`json_serializable`) | `payment_dtos.dart` |
| Domain models (if distinct from DTO) | `domain/models/<feature>_model.dart` | Plain immutable Dart class / Freezed (if approved) | `entitlement.dart` |
| Validators / pure helpers | `domain/<feature>_validators.dart` or `core/utils/validators.dart` | Pure static functions (no Flutter imports) | `child_profile_validators.dart` |
| Generated code | `*.g.dart` (`json_serializable`), `*.freezed.dart` *(only if Freezed approved)* | Never hand-edit; excluded in `analysis_options.yaml` | `payment_dtos.g.dart` |

---

## G. Existing-to-Target Migration Map (No File Deletion Without Approval)

| Existing Path (`Android_App/lib/`) | Target Path | Action & Compatibility Note |
|---|---|---|
| `features/auth/` (child login + session repo) | `features/auth/` | **Keep & expand:** move Parent login/register/forgot/verify pages from `features/parent/presentation/pages/` here; add SuperAdmin login (`ADM-01`). Leave re-export shims at old paths for one release if needed |
| `features/parent/data/datasources/onboarding_remote_data_source.dart` + `onboarding_repository*.dart` | `features/onboarding/` | **Consolidate (`ARC01-GAP-01`):** merge into `features/onboarding/` so one wizard repository owns `/api/onboarding/preferences` & `/exam/*`; update callers and remove duplicate only after tests pass |
| `features/parent/presentation/pages/{parent_dashboard_page,parent_results_page,classroom_analytics_page,schedule_test_page,scheduled_tests_tracker_page,schedule_success_page}.dart` | `features/parent_dashboard/` & `features/parent_reports/` | **Split by context:** Dashboard/child overview/schedule-test tracker → `parent_dashboard/`; test results & `Weekly Report & Daily Parent Briefings` (`weekly_report_page.dart`) → `parent_reports/`. Break `parent_dashboard_page.dart` (1,570 lines) into section widgets |
| `features/parent/presentation/pages/{goals_page,homework_builder_page}.dart` | `features/goals/`, `features/homework/` | **Move:** Parent homework builder is SuperAdmin-only per `GAP-015` (`PAR00-GAP-03`) — gate/remove Parent builder per `ADM-21` Wave 4 |
| `features/child/presentation/pages/{child_dashboard_page,child_tests_hub_page}.dart` | `features/student_home/` | **Rename context** (Student-facing Home Hub & Tests Hub); keep route paths `/child/*` unchanged (`STU-21`) |
| `features/child/presentation/pages/{child_profile_*}.dart` & `child_profile_*` DS/repo | `features/student_profile/` (or `child_management/` for Parent create/edit) | **Split by actor:** Student self-view/edit vs. Parent child create/link/edit (`PAR-04`) sharing `domain` models |
| `features/child/presentation/pages/{child_test_instructions,child_test_runner,child_submission_status}_page.dart` + `test_session_controller.dart` + `test_local_data_source.dart` | `features/test_taking/` | **Extract:** Single durable test-taking engine shared by Diagnostic Tests and Custom CBT (`PAR19-GAP-01` coordination) |
| `features/custom_test/` | `features/custom_test/` | **Keep:** CTG builder + reports; reuse `test_taking/` runner rather than duplicating timer/draft logic |
| `features/payment/` | `features/subscription/` (or keep folder name `payment/` and add subscription controllers) | **Optional rename:** keeping `payment/` avoids churn; document `payment/` as owning Subscription & Plans (`SHR-06`/`07`) |
| `features/{ai_hub,analytics,mentor,onboarding,pyq,revision,schedule,tools}/` | Same names | **Keep:** standardize `data/dto/` → `data/dtos/` and `domain/*.dart` → `domain/repositories/` |
| *(new)* `features/superadmin/`, `features/notifications/`, `features/help/` | Create per §D | **Add:** SuperAdmin (`ADM-00`–`22`), Derived Reminder Center (`SHR-05`), Help & Safe Diagnostics (`PAR-16`) |
| `lib/router/app_router.dart` (581 lines) | Split into `router/{guards,auth_routes,student_routes,parent_routes,superadmin_routes}.dart` | **Split (`ARC-04`):** `app_router.dart` composes route lists + `StatefulShellRoute`s |
| `Android_App/test/core/design_system/failures/*.png` | Delete generated diffs + add `test/**/failures/` to `.gitignore` | **Repo hygiene (`ARC01-GAP-04`):** failure diffs are regenerated by `flutter test` on golden mismatch — requires owner deletion approval |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Standardize conventions non-destructively:**
   - Choose **`data/dtos/`** and **`domain/repositories/`** as canonical (plural `dtos`, nested `repositories` — matches the majority of existing modules).
   - Keep `lib/core/design_system/` as the home of base glass primitives (`SHR-10`/`11`) and place cross-feature composite widgets (`UpgradePromptCard`, `OfflineBanner`, `ResponsiveDataTable`, `ConfirmDialog`, `OtpInputRow`) in `lib/core/widgets/` (or `design_system/components/` — pick one and document; recommended: `core/design_system/components/` so all UI primitives live together).
2. **Split god-features using the Strangler Fig pattern:**
   - Create the new folder (`parent_reports/`, `test_taking/`, etc.) and move **one vertical slice at a time** (DTO → data source → repository → controller → page → test).
   - Run `flutter analyze` and the module's existing `test/features/<name>/` suite after each slice; update `router/app_router.dart` imports in the same commit.
3. **Decouple page widgets from monolithic controllers:**
   - Break `parent_dashboard_page.dart` (1,570 lines) into `dashboard_header.dart`, `child_progress_card.dart`, `upcoming_tests_card.dart`, and `briefing_teaser_card.dart` under `presentation/widgets/`, each watching its own section provider (`SHR-04` fault isolation).
   - Break `ctg_controller.dart` (760 lines) into builder-form state vs. runner-session state.
4. **Configure `analysis_options.yaml` & `.gitignore`:**
   - Add `"**/*.freezed.dart"` to `analyzer.exclude` if Freezed is approved (`ARC-02`).
   - Keep existing lint rules (`unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `prefer_const_constructors`); consider adding `avoid_dynamic_calls` once `dynamic` icon props are removed (`SHR11-GAP-03`).
   - Add `**/test/**/failures/` to root/Android `.gitignore` (`ARC01-GAP-04`).
5. **Dependency hygiene (`pubspec.yaml`):**
   - Pin `material_ui` to `1.10.0` (or migrate imports to `package:flutter/material.dart`) — never leave `any` (`SHR10-GAP-03`).
   - Do not add `freezed`, `flutter_tts`, `google_sign_in`, `firebase_*`, `flutter_local_notifications`, or `package_info_plus` without explicit owner approval (`ADM21-GAP-03`, `PAR19-GAP-03`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Repo & lint hygiene (`ARC01-GAP-04`, `SHR10-GAP-03`):** Pin `material_ui` (or migrate to `flutter/material.dart`); add `**/test/**/failures/` to `.gitignore`; remove committed golden failure PNGs (with owner approval); add `*.freezed.dart` exclude if Freezed approved | Clean `git status` after golden test runs; reproducible dependency resolution | Owner deletion approval for PNGs |
| 2 | **Unify folder conventions:** Rename `data/dto/` → `data/dtos/` and move root-level `domain/*_repository.dart` → `domain/repositories/` in `auth`, `parent`, `child`, `analytics`, `schedule`; update imports in one mechanical PR | Uniform `data/{datasources,dtos,repositories}` + `domain/repositories` across all 13 modules | None |
| 3 | **Consolidate duplicate onboarding & auth (`ARC01-GAP-01`):** Merge `parent/` onboarding DS/repo into `onboarding/`; move Parent auth/verify/welcome pages into `auth/`; update router imports | One onboarding repository; all role login/register flows in `features/auth/` | `SHR-01` Step 4 |
| 4 | **Extract `test_taking/` & split `parent/` god-features (`ARC01-GAP-01`):** Move diagnostic/CBT runner + local draft store into `test_taking/`; split `parent/` into `parent_dashboard/`, `parent_reports/`, `goals/`, `homework/` per §G; decompose `parent_dashboard_page.dart` into section widgets | Bounded features <500-line pages; all existing route paths unchanged | Step 3; `PAR-19` Wave 1 |
| 5 | **Split `router/app_router.dart` (`ARC01-GAP-03`):** Extract `guards.dart` + per-persona route modules (`ARC-04`) | `app_router.dart` <150 lines; role routes independently testable | Step 4; `SHR-01` |
| 6 | **Scaffold `superadmin/`, `notifications/`, `help/` (`ARC01-GAP-03`):** Create feature skeletons following §D–§F and implement per `ADM-21`, `SHR-05`, `PAR-16` | New modules follow canonical structure from day one | `SHR-03`–`SHR-06` |
| 7 | **Verify build, tests & import boundaries (§J):** Run `flutter analyze`, `flutter test`, `flutter build apk --debug`, and import-boundary checks | Zero broken imports, zero test regressions | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC01-T01` | Static analysis after every move | CI (`flutter analyze`) | 0 errors, 0 warnings; no unresolved imports after `dto→dtos` and feature splits |
| `ARC01-T02` | Existing unit/widget suite parity | CI (`flutter test`) | Every pre-existing test passes (or is moved with its module and passes); no test deleted to make a move pass |
| `ARC01-T03` | Route path stability | Router tests (`ARC01-T03` + `STU-21`/`PAR-17`/`ADM-19`) | All existing `/child/*`, `/parent/*`, `/schedule/*`, `/auth/*` URLs resolve to the same screens after folder moves |
| `ARC01-T04` | Dependency direction | Import-boundary script / lint | 0 imports of `features/*` inside `lib/core/`; 0 imports of `features/B/{data,presentation}` inside `features/A/` |
| `ARC01-T05` | Single onboarding repository | Grep / DI test | Exactly one `OnboardingRepository` implementation registered; Parent wizard & settings share it |
| `ARC01-T06` | Page size & section isolation | Code review + widget tests | No page >600 lines; dashboard section failure isolated to its card (`SHR-04`) |
| `ARC01-T07` | SuperAdmin module placement | Grep / router test | All admin pages/DS/DTOs live under `features/superadmin/`; `Role.superadmin` routes resolve (`GAP-02`) |
| `ARC01-T08` | Golden test hygiene | `git status` after `flutter test` | `test/**/failures/` ignored; no diff PNGs committed (`ARC01-GAP-04`) |
| `ARC01-T09` | Release build integrity | `flutter build apk --release` | Release APK/AAB compiles with no missing assets or tree-shaken DTO factory errors |
| `ARC01-T10` | Documentation sync | Doc check | `API_TO_FLUTTER_MAPPING` / persona implementation docs updated whenever a repository/provider moves |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC01-GAP-01` (P1 — `parent/` and `child/` god-features, duplicate onboarding data sources, and 1,570-line pages):**
   - **Evidence:** `features/parent/` holds Parent auth, onboarding DS (`onboarding_remote_data_source.dart` alongside `features/onboarding/`), child CRUD, dashboard (1,570 lines), results, goals, homework, and settings; `features/child/` holds dashboard, profile CRUD, and diagnostic test-taking; `ctg_controller.dart` is 760 lines; `revision_hub_page.dart` is 752 lines.
   - **Required fix:** Steps 3–4 (§G strangler-fig split).

2. **`ARC01-GAP-02` (P1 — 37 files import `package:flutter_riverpod/legacy.dart`):**
   - **Evidence:** Grep finds 37 controller/provider/page files using legacy `StateNotifier`/`StateProvider` under `flutter_riverpod: ^3.4.3`.
   - **Required fix:** Migrate incrementally per `ARC-03` (`STATE_MANAGEMENT.md`) whenever a controller is touched for a feature gap.

3. **`ARC01-GAP-03` (P1 — Missing `superadmin`, `notifications`, `help` modules & 581-line monolithic `app_router.dart`):**
   - **Evidence:** `lib/features/` has 13 modules (none for SuperAdmin, notifications, or help); `lib/router/app_router.dart` is 581 lines.
   - **Required fix:** Steps 5–6.

4. **`ARC01-GAP-04` (P2 — `dto/` vs `dtos/` & `domain/` layout drift, committed golden failure PNGs, unpinned `material_ui: any`):**
   - **Evidence:** 5 modules use `data/dto/`, 8 use `data/dtos/`; `auth`, `parent`, `child` place repositories directly in `domain/`; 8 diff PNGs committed under `test/core/design_system/failures/`; `pubspec.yaml:48` uses `material_ui: any`.
   - **Required fix:** Steps 1–2.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Do **not** create a multi-package Melos/monorepo split for MVP — a single `Android_App/` package with strict folder/import boundaries is simpler to build and test for a 3-persona app.
- **Recommendation:** Keep `lib/features/payment/` named `payment/` unless the team prefers `subscription/`; avoiding cosmetic renames reduces merge conflicts with ongoing bug fixes.
- **Assumption:** Existing `Android_App/` code is the baseline to evolve — a greenfield rewrite is explicitly **out of scope**.
- **Recommendation:** Pair every folder move with its unit/widget tests in the **same PR**, and update `00_MASTER_DOCUMENTATION/DOCUMENTATION_PROGRESS.md` / mapping docs if provider names change.
