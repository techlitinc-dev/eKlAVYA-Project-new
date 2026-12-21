# eKlAVYA Mentor AI — Flutter Android App

The student + parent companion app for the eKlAVYA / Mentor AI JEE & NEET
preparation platform, built with **Flutter (Dart)** against the FastAPI backend
in [`../Backend`](../Backend).

## Stack

| Concern | Package | Version |
| :--- | :--- | :--- |
| Framework | Flutter + Dart | SDK `^3.13.7` (built on Flutter 3.50 / Dart 3.14) |
| State management | `flutter_riverpod` | `^3.4.3` (`StateNotifier` via `flutter_riverpod/legacy.dart`) |
| Navigation | `go_router` | `^18.1.3` (declarative routes + `ShellRoute` student shell + redirect guards) |
| HTTP | `dio` | `^5.11.1` (Bearer injection + 401 refresh via `auth_interceptor.dart`) |
| SSE | shared `core/network/sse_client.dart` | chunked `ResponseType.stream` parser |
| Secure tokens | `flutter_secure_storage` | `^11.2.0` (role-isolated parent/child sessions) |
| Local persistence | `shared_preferences` | `^2.5.6` (offline-first CBT payloads + submission queue) |
| Serialization | `json_annotation` + `json_serializable` | `^4.12.0` / `^6.15.2` (newer DTOs use hand-written JSON) |
| Math rendering | `flutter_math_fork` | `^0.7.2` (shared `LatexRenderer`) |
| Media | `image_picker` | `^1.1.2` (Snap & Solve OCR, OMR sheet upload) |
| Payments | `razorpay_flutter` | `^1.3.7` (subscription checkout) |
| Images | `cached_network_image` | `^4.0.6` |
| Testing | `flutter_test`, `integration_test`, `mocktail` | SDK / `^1.0.5` |

## Feature-first layout (`lib/`)

```
lib/
├── main.dart / app.dart          # Entry point + MaterialApp.router
├── core/
│   ├── config/                   # API base URL / environment
│   ├── design_system/            # Glass design system: tokens + components
│   │   └── components/           # GlassCard/Button/Chip/Dialog/BottomSheet,
│   │                             # StatusPill, SkeletonLoader, EmptyState,
│   │                             # ErrorState, LatexRenderer (flutter_math_fork)…
│   ├── network/                  # dio_provider, auth_interceptor, api_result,
│   │                             # api_error(+mapper), sse_client
│   └── session/                  # Role-isolated sessions (parent/child),
│                                 # secure storage, session manager
├── router/
│   ├── routes.dart               # AppRoutes — every path + name constant
│   └── app_router.dart           # GoRouter: parent + child guards, student ShellRoute
└── features/                     # One self-contained module per domain:
    ├── auth/                     # Child login
    ├── parent/                   # Parent portal (dashboard, reports, goals,
    │                             # homework builder, classroom analytics, …)
    ├── onboarding/               # 3-step parent onboarding wizard (Phase 09)
    ├── child/                    # Student dashboard + habit loop, tests hub,
    │                             # diagnostic CBT runner, student shell (Phase 18)
    ├── mentor/                   # Hermes Socratic chat, SSE doubt solver,
    │                             # mastery quiz, 11-language selector (Phase 11)
    ├── pyq/                      # Chapter-wise PYQ bank + practice workspace (Phase 12)
    ├── custom_test/              # CTG wizard, NTA CBT runner (offline-first),
    │                             # report card, homework join (Phase 13)
    ├── ai_hub/                   # Snap & Solve vision OCR + staged SSE solver (Phase 14)
    ├── revision/                 # Flashcards (3D flip), smart notebooks,
    │                             # error notebook (Phase 15)
    ├── tools/                    # OMR grader, rank predictor, college cutoffs (Phase 16)
    ├── payment/                  # Subscription plans + Razorpay checkout (Phase 17)
    ├── analytics/                # Diagnostic results + AI processing status
    └── schedule/                 # AI study schedule views
```

Every feature follows `data/` (datasources, DTOs, repository impl) →
`domain/` (repository interface) → `presentation/` (controller, providers,
pages) with `ApiResult<T>` error handling and per-slice loading/error state.

## Navigation

- **Parent**: guarded `/parent/*` routes (unauthenticated → `/parent/login`).
- **Student**: `ChildShellPage` `ShellRoute` with a 5-tab `NavigationBar`
  (Dashboard / Mentor / PYQ / Tests / More). Fullscreen exam runners
  (`ChildTestRunnerPage`, `CustomTestRunnerPage`) intentionally live outside
  the shell. Guards are role-isolated: only a valid student session enters
  `/child/*`.

## Develop

```bash
flutter pub get
flutter analyze        # "No issues found!" (0 errors / 0 warnings / 0 infos)
flutter test           # Run unit & widget tests
flutter run            # Emulator/simulator (defaults to http://10.0.2.2:8000 on Android)

# Debug run with explicit dart-defines (physical device / custom host & Razorpay test key)
flutter run \
  --dart-define=EKLAVYA_BASE_URL=http://10.0.2.2:8000 \
  --dart-define=RAZORPAY_KEY_ID=rzp_test_your_key
```

From the repository root, `./scripts/verify_release.sh` runs the full release
gate (backend pytest, web tests + build, `flutter analyze`, `flutter test`,
headless-Chrome E2E/a11y, and `flutter build apk --debug`).

The Android emulator reaches a local backend at `http://10.0.2.2:8000`
(configured in `core/config/`). Material imports use `package:material_ui`.

## Release builds

Release builds require an HTTPS API URL and a non-demo Razorpay public key:

```bash
flutter build appbundle --release \
  --dart-define=EKLAVYA_BASE_URL=https://api.eklavya.example \
  --dart-define=RAZORPAY_KEY_ID=rzp_live_...
```

Release signing reads `android/key.properties` (copy from
`android/key.properties.example`; gitignored) or the `EKLAVYA_UPLOAD_STORE_FILE`,
`EKLAVYA_UPLOAD_STORE_PASSWORD`, `EKLAVYA_UPLOAD_KEY_ALIAS`, and
`EKLAVYA_UPLOAD_KEY_PASSWORD` environment variables. Without signing
credentials, release tasks fail fast; `-PallowDebugSigning=true` (or
`--android-project-arg=allowDebugSigning=true`) is permitted only for local
smoke builds. Current release status and unverified device lanes are tracked in
[`../GAP.md`](../GAP.md).
