# eKlAVYA Mentor AI — Flutter Android App

The student + parent companion app for the eKlAVYA / Mentor AI JEE & NEET
preparation platform, built with **Flutter (Dart)** against the FastAPI backend
in [`../Backend`](../Backend).

Canonical Android workstream documentation and release sign-off live in
[`../documentation-tushar/TASK-2-ANDROID-APP/`](../documentation-tushar/TASK-2-ANDROID-APP/)
(see [`SIGNOFF.md`](../documentation-tushar/TASK-2-ANDROID-APP/SIGNOFF.md)).

## Stack

| Concern | Package | Version |
| :--- | :--- | :--- |
| Framework | Flutter + Dart | SDK `^3.13.7` (built on Flutter 3.50 / Dart 3.14) |
| State management | `flutter_riverpod` | `^3.4.3` (`StateNotifier` via `flutter_riverpod/legacy.dart`) |
| Navigation | `go_router` | `^18.1.3` (declarative routes + `ShellRoute` student shell + role guards) |
| HTTP | `dio` | `^5.11.1` (Bearer injection + 401 refresh via `auth_interceptor.dart`) |
| SSE | shared `core/network/sse_client.dart` | chunked `ResponseType.stream` parser |
| Secure tokens | `flutter_secure_storage` | `^11.2.0` (role-isolated parent/child sessions) |
| Local persistence | `shared_preferences`, `sqflite` | `^2.5.6` / `^2.4.5` (offline-first CBT drafts + submission queue) |
| Serialization | `json_annotation` + `json_serializable` | `^4.12.0` / `^6.15.2` (newer DTOs use hand-written JSON) |
| Math rendering | `flutter_math_fork` | `^0.7.2` (shared `LatexRenderer`) |
| Media | `image_picker` | `^1.1.2` (Snap & Solve OCR) |
| Payments | `razorpay_flutter` | `^1.3.7` (subscription checkout) |
| Images | `cached_network_image` | `^4.0.6` |
| Testing | `flutter_test`, `integration_test`, `mocktail` | SDK / `^1.0.5` |

## Architecture & Feature-First Layout (`lib/`)

```
lib/
├── main.dart / app.dart          # Entry point + MaterialApp.router
├── core/
│   ├── config/                   # AppConfig (--dart-define + release HTTPS/Razorpay guards)
│   ├── design_system/            # Light Lavender Glass system: tokens + components
│   │   └── components/           # GlassCard/Button/Chip/Dialog/BottomSheet,
│   │                             # StatusPill, SkeletonLoader, EmptyState,
│   │                             # ErrorState, AiFallbackBadge, LatexRenderer…
│   ├── logging/                  # Structured app logger
│   ├── motion/                   # Reduced-motion & haptics helpers
│   ├── network/                  # dio_provider, auth_interceptor, api_result,
│   │                             # api_error(+mapper), sse_client
│   └── session/                  # Role-isolated sessions (parent/child),
│                                 # secure storage, session manager
├── router/
│   ├── routes.dart               # AppRoutes — every path + name constant
│   └── app_router.dart           # GoRouter: parent + child guards, student ShellRoute
└── features/                     # Clean module slices: data/ -> domain/ -> presentation/
    ├── auth/                     # Child login
    ├── parent/                   # Parent portal (welcome, auth, dashboard, reports, goals, …)
    ├── onboarding/               # 3-step parent onboarding wizard
    ├── dashboard/                # Student home hub (countdown, Daily Dose, heatmap, leagues)
    ├── child/                    # Child profiles, OTP linking, diagnostic tests & CBT runner
    ├── test_engine/              # Shared NTA CBT engine (5-state palette, NAT keypad, offline queue)
    ├── mentor/                   # Hermes Socratic chat, SSE doubt solver, mastery quiz, 11 languages
    ├── pyq/                      # Chapter-wise PYQ bank, immediate practice, NCERT line-by-line
    ├── custom_test/              # 2-step CTG wizard, custom CBT runner, report, homework join
    ├── ai_hub/                   # Snap & Solve vision OCR + staged SSE solver
    ├── revision/                 # Due revisions, 3D flashcards, smart notebooks, error notebook
    ├── tools/                    # Rank predictor, college cutoffs, OMR unavailable notice
    ├── payment/                  # Subscription plans, Razorpay checkout, student entitlements sheet
    ├── analytics/                # Diagnostic results + AI processing status poller
    └── schedule/                 # Personalized AI study schedule, day detail & history
```

Every feature follows `data/` (datasources, DTOs, repository impl) -> `domain/`
(repository interface) -> `presentation/` (controller, providers, pages) with
`ApiResult<T>` error handling and per-slice loading/error state.

## Feature Map & Primary Routes (`lib/router/routes.dart`)

| Feature / Surface | Module | Primary `AppRoutes` Paths |
| :--- | :--- | :--- |
| Welcome & Parent Auth | `features/parent` | `/parent/welcome`, `/parent/login`, `/parent/register`, `/parent/verify-email`, `/parent/verify-phone`, `/parent/forgot-password` |
| Onboarding Wizard | `features/onboarding`, `features/child` | `/onboarding/preferences`, `/onboarding/exam`, `/parent/children/create` |
| Parent Portal & Billing | `features/parent`, `features/payment` | `/parent/dashboard`, `/parent/reports`, `/parent/goals`, `/parent/settings`, `/parent/billing`, `/parent/subscription` |
| Parent Children, Results & Schedule | `features/child`, `features/analytics`, `features/schedule` | `/parent/children`, `/parent/results`, `/parent/schedule-test`, `/parent/schedule`, `/parent/schedule/generate` |
| Child Login & Dashboard | `features/auth`, `features/dashboard` | `/child/login`, `/child/dashboard` |
| Hermes Mentor & AI Hub | `features/mentor`, `features/ai_hub` | `/child/mentor`, `/child/ai-hub` |
| PYQ Bank & NCERT | `features/pyq` | `/child/pyq` |
| Diagnostic & Custom CBT | `features/child`, `features/custom_test`, `features/test_engine` | `/child/tests`, `/child/test/instructions`, `/child/test/run`, `/child/ctg/step1`, `/child/ctg/step2`, `/child/custom-test/run`, `/child/homework/join` |
| Results & Study Schedule | `features/analytics`, `features/schedule` | `/child/analytics/processing`, `/child/results`, `/child/schedule`, `/schedule/day/:scheduleId/:dayNumber` |
| Revision & Tools | `features/revision`, `features/tools` | `/child/revision`, `/child/revision/notebook`, `/child/tools` |

- **Role Isolation:** Parent (`/parent/*`) and Student (`/child/*`) sessions are
  stored separately in `flutter_secure_storage`; `ChildShellPage` provides a
  5-tab `NavigationBar` (`Dashboard`, `Mentor`, `PYQ`, `Tests`, `More`) while
  fullscreen CBT runners live outside the shell.

## `dart-define` Environment Flags

| Flag | Debug Default | Release Requirement |
| :--- | :--- | :--- |
| `EKLAVYA_BASE_URL` | `http://10.0.2.2:8000` (Android) / `http://localhost:8000` | Required `https://...` URL (throws `StateError` if missing or `http://`) |
| `RAZORPAY_KEY_ID` | Empty / test key allowed | Required live/env-matched key; refuses empty or `rzp_test_demo` (`GAP-039`) |
| `SHOW_DEV_BANNER` | `false` | Always disabled in release builds |

## Run, Test & Build Commands

```bash
cd Android_App
flutter pub get
flutter analyze                              # 0 errors / 0 warnings / 0 infos
flutter test --concurrency=4 --coverage      # Full unit & widget suite

# Headless journey & device-matrix verification tests
flutter test test/integration_journey_test.dart
flutter test test/device_matrix_verification_test.dart
flutter test test/core/config/release_boot_guard_widget_test.dart

# Device/emulator integration tests (requires connected Android device/AVD)
flutter test integration_test/app_flow_test.dart -d <device_id>
flutter test integration_test/real_backend_flow_test.dart -d <device_id> \
  --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8000

# Debug run on Android emulator
flutter run \
  --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8000 \
  --dart-define=RAZORPAY_KEY_ID=rzp_test_your_key

# Production release APK + AAB
flutter build apk --release \
  --dart-define=EKLAVYA_BASE_URL=https://app.eklavya.in \
  --dart-define=RAZORPAY_KEY_ID=rzp_live_your_key
flutter build appbundle --release \
  --dart-define=EKLAVYA_BASE_URL=https://app.eklavya.in \
  --dart-define=RAZORPAY_KEY_ID=rzp_live_your_key
```

Release signing reads `android/key.properties` (copy from
`android/key.properties.example`; gitignored) or `EKLAVYA_UPLOAD_STORE_FILE`,
`EKLAVYA_UPLOAD_STORE_PASSWORD`, `EKLAVYA_UPLOAD_KEY_ALIAS`, and
`EKLAVYA_UPLOAD_KEY_PASSWORD`. Without signing credentials, release tasks fail
fast (`-PallowDebugSigning=true` is for local smoke builds only). Material
imports use `package:material_ui`.

## Known Issues & Backend-Blocked Capabilities

1. **Parent Assignment Creation (`GAP-015`):** `POST /api/assignment/teacher/create` is restricted to `superadmin` (`403` for parents). `HomeworkBuilderPage` shows an honest admin-only notice; join-code assignment viewing remains active.
2. **Physical OMR Grader (`STU-TOOL-OMR`):** `POST /api/ai-hub/omr/evaluate` is unmounted in `Backend/routers/sathee_ai_router.py`. The Tools screen renders an honest unavailable notice.
3. **Push Notifications (`GAP-051`):** `ParentSettingsPage` disables the push-notification toggle with a platform-unavailable note until FCM delivery is wired.
4. **Student Credential Reset (`F009`):** No student self-service password reset API exists; student login directs password resets to the parent/admin flow.
5. **Degraded AI & Payment Honesty (`GAP-017`, `GAP-018`, `GAP-038`, `GAP-049`, `GAP-039`):** AI fallback responses display `AiFallbackBadge`, unconfigured AI schedule generation refuses to fake plans, and release builds refuse `http://` URLs or demo Razorpay keys.
6. **On-Device Android QA:** Physical/AVD on-device screenshots and `adb shell am kill` process-death drills are tracked in [`../artifacts/qa/android-matrix.md`](../artifacts/qa/android-matrix.md).
