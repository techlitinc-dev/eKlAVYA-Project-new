# Task 2 — Android Application (Flutter): Build Instructions for an AI Agent

This folder contains the complete, ordered instruction set for developing the **eKlAVYA Android application** in **Flutter** — the parent + student companion app for the platform. It must reproduce the **same userflow as the website**, present **all options**, and look **impressive**: the current web **Light Lavender Luxury** design system translated faithfully to mobile, with elevated motion and polish.

## Ground rules

1. **Stack (fixed):** Flutter + Dart (SDK `^3.13.7`), `flutter_riverpod` (^3.4.x, `StateNotifier` via `flutter_riverpod/legacy.dart`), `go_router` (^18.x), `dio` (^5.x), `flutter_secure_storage` (^11.x), `shared_preferences` (^2.5.x), `flutter_math_fork` (^0.7.x) for LaTeX, `image_picker` (^1.1.x) for OCR/OMR uploads, `razorpay_flutter` (^1.3.x) for checkout, `cached_network_image`, `mocktail` for tests.
2. **Architecture (fixed):** feature-first clean architecture per feature = `data/` (datasources, DTOs, repositories) → `domain/` (models, repository interfaces) → `presentation/` (controllers, pages, providers, widgets). Shared code lives in `lib/core/`.
3. **Canonical API reference:** repo-root `endpoints.md` + `Backend/userflow.md`. Ignore `Ref_Docs/*` (competitor app — see `../ANALYSIS.MD` §4.3).
4. **Design source of truth:** `Frontend_Website/src/styles/tokens.css` + `src/components/glass/*`. The app's old dark tokens are **stale** and are re-mapped in Phase 02.
5. **Parity rule:** every option visible on the website's student/parent portals must exist in the app (feature matrix in Phase 01). If the backend lacks an endpoint for a website feature, document it — do not fake it client-side.
6. Execute phases in order; each phase's tests must pass before starting the next.

## Run & test commands (used throughout)

```bash
cd Android_App
flutter pub get
flutter analyze                # must be info-clean at the end (GAP-046)
flutter test                   # full suite must finish green (GAP-034)
flutter test <path>            # targeted
flutter build apk --debug      # each phase's build gate
flutter build apk --release    # final gate with --dart-define=EKLAVYA_BASE_URL=... RAZORPAY_KEY_ID=...
```

Backend for development: `./run.sh backend` on `http://10.0.2.2:8000` (Android emulator) via `EKLAVYA_BASE_URL` dart-define.

## Phase index

| Phase | Document | Deliverable |
|---|---|---|
| 01 | `PHASE_01_ANALYSIS_PROJECT_SETUP.MD` | Repo/API analysis, feature-parity matrix, project scaffold, lint baseline |
| 02 | `PHASE_02_DESIGN_SYSTEM_TOKENS.MD` | Light Lavender token re-map + full glass component kit + theme |
| 03 | `PHASE_03_CORE_NETWORK_SESSION_ROUTER.MD` | Dio client, refresh interceptor, ApiResult, secure sessions, GoRouter guards |
| 04 | `PHASE_04_PARENT_AUTH_AND_ONBOARDING.MD` | Welcome, register, login, verify email/phone, forgot password — parent flow |
| 05 | `PHASE_05_CHILD_MANAGEMENT_AND_CHILD_AUTH.MD` | Child profile CRUD, child login, role-isolated sessions |
| 06 | `PHASE_06_CHILD_DASHBOARD_AND_DIAGNOSTIC_CBT.MD` | Student dashboard, test instructions, offline-safe CBT runner |
| 07 | `PHASE_07_ANALYTICS_AND_RESULTS.MD` | AI processing status, results/report cards, analytics viewer |
| 08 | `PHASE_08_SCHEDULE_MODULE.MD` | Schedule view, day detail, parent generation/history flows |
| 09 | `PHASE_09_MENTOR_HERMES.MD` | Socratic chat, 11 languages, micro-topics, Concept Wall, SSE doubt solver, OCR |
| 10 | `PHASE_10_PYQ_BANK_AND_PRACTICE.MD` | PYQ browser, filters, practice mode MCQ/NAT, bookmarks |
| 11 | `PHASE_11_CUSTOM_TEST_CBT.MD` | CTG wizard + fullscreen NTA CBT runner |
| 12 | `PHASE_12_REVISION_NOTEBOOKS_AND_TOOLS.MD` | Flashcards, smart/error notebooks, rank predictor, cutoffs, OMR |
| 13 | `PHASE_13_PAYMENTS_AND_SUBSCRIPTION.MD` | Plans, Razorpay checkout, entitlement state |
| 14 | `PHASE_14_PREMIUM_UX_POLISH.MD` | Motion, micro-interactions, haptics, accessibility, performance |
| 15 | `PHASE_15_TESTING_RELEASE_SIGNOFF.MD` | Full gates, integration tests, release build, sign-off |

## Final acceptance gate (all phases)

- [ ] `flutter analyze` — 0 errors, infos only from an approved ignore list.
- [ ] `flutter test` — completes with 0 failures and 0 timeouts.
- [ ] `flutter build apk --release` — succeeds with production dart-defines.
- [ ] Feature-parity matrix (Phase 01) 100% implemented or explicitly documented as backend-blocked.
- [ ] Design diff vs web: every token in Phase 02 table matches `tokens.css`.
