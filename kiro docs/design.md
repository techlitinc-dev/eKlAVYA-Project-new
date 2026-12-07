# Technical Architecture & System Design (`design.md`)
## eKlAVYA / Mentor AI — Web Application, Flutter Android App & FastAPI Backend

> **Scope:** End-to-end technical architecture, design system tokens, state management, offline synchronisation, networking pipelines, LaTeX rendering, and security engineering for the **Web Application (Vite + React 19 + TypeScript)**, **Flutter Android Application (Flutter + Dart + Riverpod + GoRouter)**, and **FastAPI Backend (`Backend/main.py`)**.
>
> **Important:** The Android app is built with Flutter/Dart, not Kotlin/Jetpack Compose. All architecture decisions, package choices, and design patterns in this document reflect the actual codebase under `Android_App/`.

---

## Table of Contents

1. [High-Level Multi-Platform Architecture](#1-high-level-multi-platform-architecture)
2. [Web Application Architecture (Vite + React 19 + TypeScript)](#2-web-application-architecture-vite--react-19--typescript)
3. [Flutter Android Application Architecture](#3-flutter-android-application-architecture)
4. [Backend Service & Data Architecture (FastAPI + Firestore + Gemini)](#4-backend-service--data-architecture-fastapi--firestore--gemini)
5. [Networking, SSE Streaming & Token Refresh Pipeline](#5-networking-sse-streaming--token-refresh-pipeline)
6. [Offline-First CBT Execution & Synchronisation Engine](#6-offline-first-cbt-execution--synchronisation-engine)
7. [UI/UX Design System, Color Tokens & LaTeX Rendering Pipeline](#7-uiux-design-system-color-tokens--latex-rendering-pipeline)
8. [Security, Role Isolation & Performance Engineering](#8-security-role-isolation--performance-engineering)

---

## 1. High-Level Multi-Platform Architecture

```mermaid
flowchart TD
    subgraph Clients ["Client Applications"]
        WebApp["Web Application\n(Vite + React 19, TypeScript, Tailwind CSS,\nreact-router-dom v7, Axios, KaTeX, IndexedDB)"]
        FlutterApp["Flutter Android Application\n(Flutter/Dart, Riverpod, GoRouter,\nDio, flutter_secure_storage, SharedPreferences)"]
    end

    subgraph FastAPIBackend ["FastAPI Backend (Backend/main.py)"]
        Middleware["Middleware Layer\n(CORS, RateLimitMiddleware, JWT Auth & Role Resolver)"]
        HermesRouter["Hermes Router (/api/hermes/*)\n(SOUL Mentor, Micro-State Machine, Daily Summaries)"]
        MarksRouter["MARKS Router (/api/cpyqb, /custom-test, /rfc, /notebook, /assignment, /targets)"]
        SatheeRouter["SATHEE AI Hub Router (/api/ai-hub/*)\n(Vision OCR, SSE Stream, Similar Qs, Rank/Cutoffs, OMR)"]
        CoreRouters["Core Routers (/api/auth, /onboarding, /study-center, /diagnostic-test, /schedule, /payment)"]
    end

    subgraph StorageAndAI ["Persistence & Cognitive Engines"]
        Firestore[("Google Cloud Firestore\n+ Deterministic In-Memory Cache")]
        SyllabusData[("Static Syllabus & Curated PYQ/Cutoff JSONs\n(Backend/data/*.json)")]
        GeminiAPI["Google Gemini 2.5 Flash API\n(Socratic Chat, Vision OCR, RAG, Summaries)"]
        Razorpay["Razorpay Payment Gateway"]
    end

    WebApp <-->|"REST JSON + SSE (text/event-stream)"| Middleware
    FlutterApp <-->|"REST JSON + SSE (text/event-stream)"| Middleware

    Middleware --> HermesRouter
    Middleware --> MarksRouter
    Middleware --> SatheeRouter
    Middleware --> CoreRouters

    HermesRouter --> Firestore
    HermesRouter --> SyllabusData
    HermesRouter --> GeminiAPI

    MarksRouter --> Firestore
    MarksRouter --> SyllabusData

    SatheeRouter --> GeminiAPI
    SatheeRouter --> SyllabusData

    CoreRouters --> Firestore
    CoreRouters --> GeminiAPI
    CoreRouters --> Razorpay
```

---

## 2. Web Application Architecture (Vite + React 19 + TypeScript)

### 2.1. Technology Stack

| Concern | Library / Tool | Notes |
| :--- | :--- | :--- |
| Build & Dev Server | Vite | Port `3000`, HMR |
| Framework | React 19 + TypeScript | Strict mode |
| Routing | react-router-dom v7 | `BrowserRouter`, `Routes`, `Route` |
| Styling | Tailwind CSS + custom glass design system | Dark-first colour tokens |
| HTTP Client | Axios | Base URL `http://localhost:8000`, Bearer interceptor |
| SSE Client | Fetch-based chunked reader | `src/lib/sse.ts`, POST-initiated EventStream |
| Math Rendering | KaTeX | `LatexRenderer.tsx` wrapping `renderMathInElement` |
| Auth State | React `AuthContext` | Multi-role: `student`, `parent`, `superadmin` |
| Component Library | Custom glass primitives | `src/components/glass/` |
| Offline CBT | `IndexedDB` via `idb` or direct API | Active exam state persisted locally |

### 2.2. Actual Directory Structure (`Frontend_Website/src/`)

```text
src/
├── App.tsx                             # BrowserRouter root + all Route definitions
├── main.tsx                            # React root mount
├── index.css                           # Tailwind base + CSS custom properties
│
├── context/
│   └── AuthContext.tsx                 # Multi-role session (student / parent / superadmin)
│                                       # + 1-click Demo Role Switcher
│
├── lib/
│   ├── api.ts                          # Axios instance: Bearer JWT, 401 refresh
│   └── sse.ts                          # Fetch-based POST SSE reader for /api/ai-hub/chat/stream
│
├── components/
│   ├── AppShell.tsx                    # Sidebar nav + role-aware top bar
│   ├── LatexRenderer.tsx               # KaTeX wrapper for $...$ and $$...$$ + HTML
│   ├── glass/                          # Shared glass design system components
│   │   ├── GlassCard.tsx
│   │   ├── GlassButton.tsx
│   │   ├── StatusPill.tsx
│   │   ├── PermissionDeniedState.tsx
│   │   └── ...
│   ├── analytics/                      # Analytics chart components
│   └── schedule/                       # Schedule-specific UI components
│
├── pages/
│   ├── LandingAndAuth.tsx              # Public landing page + auth/onboarding wizard
│   ├── ParentPortal.tsx                # Parent portal shell
│   ├── SuperAdminPortal.tsx            # SuperAdmin portal shell
│   ├── DesignSystemPreview.tsx         # Dev-only design system catalog
│   │
│   ├── student/
│   │   ├── StudentDashboard.tsx        # Countdown, Concept Wall, Daily Dose, Heatmap, Leagues
│   │   ├── StudentMentor.tsx           # Hermes Socratic chat + SSE Doubt Solver + Vision OCR
│   │   ├── StudentPyqAndNcert.tsx      # PYQ Bank + NEET NCERT modules
│   │   ├── StudentTestsAndCbt.tsx      # CTG wizard + Fullscreen NTA CBT + Homework join
│   │   ├── StudentRevisionAndTools.tsx # RFC flashcards + Notebooks + Rank/OMR/Cutoffs
│   │   ├── AiProcessingStatusPage.tsx  # Post-submit AI analysis polling
│   │   ├── ChildResultsPage.tsx        # Diagnostic + CTG report card viewer
│   │   └── ChildSchedulePage.tsx       # Student study schedule view
│   │
│   ├── parent/
│   │   ├── ParentResultsViewerPage.tsx # Parent view of child test results
│   │   ├── ScheduleGeneratePage.tsx    # AI schedule generation trigger
│   │   ├── ParentScheduleViewerPage.tsx
│   │   └── ScheduleHistoryPage.tsx
│   │
│   └── schedule/
│       └── DayDetailPage.tsx           # Day-level schedule breakdown
│
├── superadmin/
│   ├── components/
│   │   ├── SuperadminPanel.tsx         # SuperAdmin sidebar navigation
│   │   └── RequireSuperadmin.tsx       # Route guard
│   └── pages/
│       ├── SuperAdminLogin.tsx
│       ├── SuperAdminDashboard.tsx     # Platform KPIs + demo seed
│       ├── SuperAdminUsers.tsx         # User + subscription management
│       ├── SuperAdminQuestions.tsx     # PYQ CRUD CMS
│       ├── SuperAdminContent.tsx       # RFC flashcards + college cutoffs
│       ├── SuperAdminAssessments.tsx   # Custom tests + assignment monitoring
│       └── SuperAdminAiSettings.tsx    # AI turn caps, SOUL prompt, audit logs
│
├── services/                           # Domain-specific API call helpers
├── controllers/                        # Form/page-level business logic hooks
├── hooks/                              # Shared React hooks
├── types/                              # TypeScript interfaces & enums
└── styles/                             # Additional CSS modules
```

### 2.3. Routing (react-router-dom v7)

All routes are registered in `App.tsx` using `<BrowserRouter>` + `<Routes>`. Route guards are enforced by `AuthContext` — unauthenticated users are redirected to the landing page.

| Path | Component | Role |
| :--- | :--- | :--- |
| `/` | `LandingPage` | Public |
| `/auth/*` | `AuthAndOnboardingPage` | Public |
| `/student/dashboard` | `StudentDashboard` | Student |
| `/student/mentor` | `StudentMentor` | Student |
| `/student/pyq` | `StudentPyqAndNcert` | Student |
| `/student/tests` | `StudentTestsAndCbt` | Student |
| `/student/revision` | `StudentRevisionAndTools` | Student |
| `/student/tools` | `StudentRevisionAndTools` | Student |
| `/student/results` | `ChildResultsPage` | Student |
| `/student/schedule` | `ChildSchedulePage` | Student |
| `/parent/*` | `ParentPortal` (shell) | Parent |
| `/parent/assignments` | Homework builder | Parent |
| `/parent/billing` | Subscription plans | Parent |
| `/superadmin/*` | `SuperAdminPortal` (shell) | SuperAdmin |

### 2.4. Auth & Session Model

`AuthContext` maintains a single session object with role (`student` / `parent` / `superadmin`), JWT token, and IDs (`studentId`, `parentId`). The context exposes a `Demo Role Switcher` component in the top bar for instant role switching during development without requiring real credentials.

### 2.5. SSE Client Pattern

```typescript
// src/lib/sse.ts — POST-initiated chunked stream
async function* streamDoubtSolver(payload: ChatStreamPayload) {
  const response = await fetch(`${BASE_URL}/api/ai-hub/chat/stream`, {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${getToken()}`,
      'Content-Type': 'application/json',
      'Accept': 'text/event-stream',
    },
    body: JSON.stringify(payload),
  });
  const reader = response.body!.getReader();
  const decoder = new TextDecoder();
  while (true) {
    const { value, done } = await reader.read();
    if (done) break;
    const chunk = decoder.decode(value);
    // Parse "data: {...}\n\n" lines and yield parsed objects
    for (const line of chunk.split('\n')) {
      if (line.startsWith('data: ')) {
        const raw = line.slice(6).trim();
        if (raw === '[DONE]') return;
        yield JSON.parse(raw) as { stage: string; delta: string };
      }
    }
  }
}
```

---

## 3. Flutter Android Application Architecture

### 3.1. Technology Stack

| Concern | Package | Version |
| :--- | :--- | :--- |
| Framework | Flutter + Dart | SDK `^3.13.7` |
| State Management | `flutter_riverpod` | `^3.4.3` |
| Navigation | `go_router` | `^18.1.3` |
| HTTP Client | `dio` | `^5.11.1` |
| Secure Token Storage | `flutter_secure_storage` | `^11.2.0` |
| Session Persistence | `shared_preferences` | `^2.5.6` |
| Serialisation | `json_annotation` + `json_serializable` | `^4.12.0` / `^6.15.2` |
| Image Caching | `cached_network_image` | `^4.0.6` |
| Code Generation | `build_runner` | `^2.17.1` |
| Test Mocking | `mocktail` | `^1.0.5` |

### 3.2. Feature-First Clean Architecture

The app is organised into self-contained feature modules under `lib/features/`. Each feature follows a three-layer structure:

```
lib/
├── main.dart                           # App entry point: SharedPreferences init + ProviderScope
├── app.dart                            # EklavyaApp root widget (MaterialApp.router)
│
├── core/
│   ├── config/                         # API base URL, environment constants
│   ├── design_system/                  # Shared UI tokens and components (see §7)
│   │   ├── tokens/
│   │   │   ├── colors.dart             # EklavyaColors semantic palette
│   │   │   ├── typography.dart         # EklavyaTypography text styles
│   │   │   ├── spacing.dart            # EklavyaSpacing 4px grid constants
│   │   │   ├── shapes.dart             # Border radius constants
│   │   │   └── design_tokens.dart      # Consolidated token export
│   │   ├── components/
│   │   │   ├── glass_card.dart
│   │   │   ├── glass_button.dart       # GlassButtonVariant: primary / secondary / danger
│   │   │   ├── glass_text_field.dart
│   │   │   ├── glass_dialog.dart
│   │   │   ├── glass_bottom_sheet.dart
│   │   │   ├── glass_chip.dart
│   │   │   ├── glass_progress.dart
│   │   │   ├── status_pill.dart        # StatusPillType: success/warning/error/info/neutral
│   │   │   ├── skeleton_loader.dart
│   │   │   ├── empty_state.dart
│   │   │   ├── error_state.dart
│   │   │   ├── result_card.dart
│   │   │   ├── analysis_card.dart
│   │   │   ├── schedule_card.dart
│   │   │   └── test_question_card.dart
│   │   ├── glass_background.dart
│   │   ├── glass_surface.dart
│   │   ├── glass_capabilities.dart
│   │   ├── eklavya_theme.dart
│   │   └── design_system_catalog_page.dart  # Debug-only component catalog
│   ├── network/
│   │   ├── dio_provider.dart           # Dio instance: baseUrl, Bearer interceptor, 401 refresh
│   │   ├── auth_interceptor.dart       # Token injection + refresh-on-401
│   │   ├── sse_client.dart             # Shared chunked SSE parser (design.md §3.6)
│   │   ├── api_result.dart             # ApiResult<T> sealed class (success / error)
│   │   └── api_error_mapper.dart       # Maps DioException to ApiError domain type
│   ├── session/
│   │   ├── session_model.dart          # Session data class (token, role, parentId, childId)
│   │   ├── session_manager.dart        # Read/write JWT via flutter_secure_storage
│   │   └── session_providers.dart      # Riverpod providers: sessionManagerProvider, sharedPreferencesProvider
│   └── logging/                        # Structured logging utilities
│
├── router/
│   ├── routes.dart                     # AppRoutes — all path and name constants
│   └── app_router.dart                 # appRouterProvider: GoRouter with redirect guards
│
└── features/
    │
    ├── auth/                           # ✅ IMPLEMENTED
    │   ├── data/
    │   │   ├── datasources/            # AuthRemoteDataSource (Dio calls)
    │   │   ├── dto/                    # LoginRequest/Response DTOs (json_serializable)
    │   │   └── repositories/           # AuthRepositoryImpl
    │   ├── domain/
    │   │   ├── models/                 # AuthUser domain model
    │   │   └── repositories/           # AuthRepository interface
    │   └── presentation/
    │       ├── controllers/            # LoginController (Riverpod StateNotifier)
    │       ├── pages/
    │       │   └── child_login_page.dart
    │       └── providers/              # loginControllerProvider
    │
    ├── parent/                         # ✅ IMPLEMENTED
    │   ├── data/ ...
    │   ├── domain/ ...
    │   └── presentation/
    │       ├── controllers/
    │       │   └── parent_dashboard_controller.dart
    │       ├── pages/
    │       │   ├── welcome_page.dart
    │       │   ├── parent_register_page.dart
    │       │   ├── parent_login_page.dart
    │       │   ├── parent_forgot_password_page.dart
    │       │   ├── verify_email_page.dart
    │       │   ├── verify_phone_page.dart
    │       │   ├── parent_dashboard_page.dart
    │       │   ├── parent_results_page.dart
    │       │   ├── parent_settings_page.dart
    │       │   ├── weekly_report_page.dart
    │       │   ├── goals_page.dart
    │       │   ├── schedule_test_page.dart
    │       │   ├── schedule_success_page.dart
    │       │   ├── scheduled_tests_tracker_page.dart
    │       │   └── welcome_page.dart
    │       ├── providers/
    │       └── widgets/
    │
    ├── child/                          # ✅ IMPLEMENTED
    │   ├── data/ ...
    │   ├── domain/ ...
    │   └── presentation/
    │       ├── controllers/
    │       │   ├── child_dashboard_controller.dart
    │       │   ├── child_profile_create_controller.dart
    │       │   └── test_session_controller.dart
    │       ├── pages/
    │       │   ├── child_dashboard_page.dart   # Tests list + schedule summary
    │       │   ├── child_profile_create_page.dart
    │       │   ├── child_profile_view_page.dart
    │       │   ├── child_profile_edit_page.dart
    │       │   ├── child_test_instructions_page.dart
    │       │   ├── child_test_runner_page.dart  # Diagnostic CBT
    │       │   └── child_submission_status_page.dart
    │       ├── providers/
    │       └── widgets/
    │
    ├── analytics/                      # ✅ IMPLEMENTED
    │   ├── data/ ...
    │   ├── domain/ ...
    │   └── presentation/
    │       ├── pages/
    │       │   ├── child_results_page.dart
    │       │   └── ai_processing_status_page.dart
    │       ├── providers/
    │       └── widgets/
    │           └── analytics_report_viewer.dart
    │
    ├── schedule/                       # ✅ IMPLEMENTED
    │   ├── data/ ...
    │   ├── domain/ ...
    │   └── presentation/
    │       ├── pages/
    │       │   ├── child_schedule_page.dart
    │       │   ├── day_detail_page.dart
    │       │   ├── parent_schedule_viewer_page.dart
    │       │   ├── schedule_generate_page.dart
    │       │   └── schedule_history_page.dart
    │       ├── providers/
    │       └── widgets/
    │
    │   ── ── ── ── PLANNED FEATURES (not yet implemented) ── ── ── ──
    │
    ├── onboarding/                     # 🔲 PLANNED — Phase 9
    │   └── presentation/
    │       └── pages/
    │           ├── onboarding_preferences_page.dart
    │           └── onboarding_exam_select_page.dart
    │
    ├── mentor/                         # 🔲 PLANNED — Phase 11
    │   └── presentation/
    │       └── pages/
    │           └── hermes_mentor_page.dart
    │
    ├── pyq/                            # 🔲 PLANNED — Phase 12
    │   └── presentation/
    │       └── pages/
    │           └── pyq_bank_page.dart
    │
    ├── custom_test/                    # 🔲 PLANNED — Phase 13
    │   └── presentation/
    │       └── pages/
    │           ├── ctg_step1_page.dart
    │           ├── ctg_step2_page.dart
    │           └── custom_test_runner_page.dart
    │
    ├── ai_hub/                         # 🔲 PLANNED — Phase 14
    │   └── presentation/
    │       └── pages/
    │           └── ai_hub_page.dart
    │
    ├── revision/                       # 🔲 PLANNED — Phase 15
    │   └── presentation/
    │       └── pages/
    │           ├── flashcard_deck_page.dart
    │           ├── smart_notebook_page.dart
    │           └── error_notebook_page.dart
    │
    ├── tools/                          # 🔲 PLANNED — Phase 16
    │   └── presentation/
    │       └── pages/
    │           ├── rank_predictor_page.dart
    │           ├── college_cutoff_page.dart
    │           └── omr_grader_page.dart
    │
    └── payment/                        # 🔲 PLANNED — Phase 17
        └── presentation/
            └── pages/
                └── subscription_page.dart
```

### 3.3. State Management Pattern (Riverpod)

Every screen follows a consistent Riverpod pattern:

```mermaid
classDiagram
    class ConsumerWidget {
        +build(context, ref)
    }

    class StateNotifier~S~ {
        +state S
        #ref Ref
    }

    class Controller {
        -repository Repository
        +loadData() Future~void~
        +handleAction(input) Future~void~
    }

    class Repository {
        -remoteDataSource RemoteDataSource
        +fetchData() Future~ApiResult~
    }

    class RemoteDataSource {
        -dio Dio
        +get(path) Future~Response~
        +post(path, body) Future~Response~
    }

    ConsumerWidget --> Controller : ref.watch(controllerProvider)
    Controller --|> StateNotifier~S~
    Controller --> Repository
    Repository --> RemoteDataSource
```

**Example — ChildDashboardController:**
```dart
// State is an immutable data class
@freezed
class ChildDashboardState with _$ChildDashboardState {
  const factory ChildDashboardState({
    @Default(false) bool isLoadingTests,
    @Default([]) List<TestMetadata> tests,
    String? testsError,
    Schedule? schedule,
    // ...
  }) = _ChildDashboardState;
}

// Controller extends StateNotifier and owns business logic
class ChildDashboardController extends StateNotifier<ChildDashboardState> {
  ChildDashboardController(this._repo) : super(const ChildDashboardState());

  final ChildRepository _repo;

  Future<void> loadDashboard() async {
    state = state.copyWith(isLoadingTests: true);
    final result = await _repo.fetchTests();
    result.when(
      success: (tests) => state = state.copyWith(tests: tests, isLoadingTests: false),
      error: (err) => state = state.copyWith(testsError: err.message, isLoadingTests: false),
    );
  }
}

// Provider wires the controller to its dependencies
final childDashboardControllerProvider =
    StateNotifierProvider<ChildDashboardController, ChildDashboardState>(
  (ref) => ChildDashboardController(ref.watch(childRepositoryProvider)),
);
```

### 3.4. Navigation (GoRouter)

All routes are declared in `app_router.dart` via `appRouterProvider` (a Riverpod `Provider<GoRouter>`).

**Redirect guards:**
- Unauthenticated users attempting any `/parent/*` protected route are redirected to `/parent/login`.
- Authenticated parents visiting `/welcome` or `/parent/login` are redirected to `/parent/dashboard`.
- Child (student) route guards will be added in Phase 18.

**Current route table summary:**

| Route Name | Path | Page |
| :--- | :--- | :--- |
| `parent_welcome` | `/welcome` | `WelcomePage` |
| `parent_register` | `/parent/register` | `ParentRegisterPage` |
| `parent_login` | `/parent/login` | `ParentLoginPage` |
| `parent_dashboard` | `/parent/dashboard` | `ParentDashboardPage` |
| `parent_reports` | `/parent/reports` | `WeeklyReportPage` |
| `parent_goals` | `/parent/goals` | `GoalsPage` |
| `parent_results` | `/parent/results` | `ParentResultsPage` |
| `parent_schedule_test` | `/parent/schedule-test` | `ScheduleTestPage` |
| `parent_scheduled_tracker` | `/parent/scheduled-tracker` | `ScheduledTestsTrackerPage` |
| `child_login` | `/auth/login-child` | `ChildLoginPage` |
| `child_dashboard` | `/child/dashboard` | `ChildDashboardPage` |
| `child_test_instructions` | `/child/tests/:testId/instructions` | `ChildTestInstructionsPage` |
| `child_test_runner` | `/child/tests/:testId/runner` | `ChildTestRunnerPage` |
| `child_submission_status` | `/child/tests/:testId/submission` | `ChildSubmissionStatusPage` |
| `child_ai_processing` | `/child/analytics/processing/:testId` | `AiProcessingStatusPage` |
| `child_results_detail` | `/child/results/detail/:analyticsId` | `ChildResultsPage` |
| `child_schedule` | `/child/schedule` | `ChildSchedulePage` |
| `schedule_generate` | `/parent/schedule/generate/:childId` | `ScheduleGeneratePage` |
| `parent_schedule` | `/parent/schedule/:childId` | `ParentScheduleViewerPage` |
| `day_detail` | `/schedule/day/:dayNumber` | `DayDetailPage` |
| `schedule_history` | `/parent/schedule/history/:childId` | `ScheduleHistoryPage` |

**Planned routes (Phase 18):**

| Route Name | Path | Feature Phase |
| :--- | :--- | :--- |
| `child_mentor` | `/child/mentor` | Phase 11 |
| `child_pyq` | `/child/pyq` | Phase 12 |
| `child_ctg_step1` | `/child/tests/custom/step1` | Phase 13 |
| `child_ctg_step2` | `/child/tests/custom/step2` | Phase 13 |
| `child_custom_runner` | `/child/tests/custom/:testId/runner` | Phase 13 |
| `child_ai_hub` | `/child/ai-hub` | Phase 14 |
| `child_revision` | `/child/revision` | Phase 15 |
| `child_tools` | `/child/tools` | Phase 16 |
| `parent_subscription` | `/parent/subscription` | Phase 17 |

### 3.5. Networking (Dio)

The Dio client is configured in `lib/core/network/dio_provider.dart` (with `auth_interceptor.dart` for token injection/refresh) and provided via a Riverpod provider:

```dart
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: AppConfig.baseUrl,       // e.g. 'http://10.0.2.2:8000'  (Android emulator)
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 60),
  ));

  // JWT injection interceptor
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, handler) async {
      final token = await ref.read(sessionManagerProvider).getAccessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      handler.next(options);
    },
    onError: (error, handler) async {
      if (error.response?.statusCode == 401) {
        // Attempt token refresh, then retry original request
        final refreshed = await ref.read(sessionManagerProvider).refreshToken();
        if (refreshed) {
          final retryOptions = error.requestOptions;
          final token = await ref.read(sessionManagerProvider).getAccessToken();
          retryOptions.headers['Authorization'] = 'Bearer $token';
          final response = await dio.fetch(retryOptions);
          return handler.resolve(response);
        }
      }
      handler.next(error);
    },
  ));

  return dio;
});
```

**ApiResult sealed class** (`lib/core/network/api_result.dart`):
```dart
sealed class ApiResult<T> {
  const ApiResult();
}
class ApiSuccess<T> extends ApiResult<T> {
  const ApiSuccess(this.data);
  final T data;
}
class ApiError<T> extends ApiResult<T> {
  const ApiError(this.error);
  final AppError error;
}
```

### 3.6. SSE Streaming in Flutter

Standard `dio` can read chunked HTTP responses using `ResponseType.stream`. For the AI Hub doubt solver (`POST /api/ai-hub/chat/stream`), the implementation uses `ResponseType.stream` with a line-by-line parser:

```dart
// Planned for Phase 14 — lib/features/ai_hub/data/datasources/ai_hub_remote_datasource.dart
Stream<SseChunk> streamDoubtSolver(ChatStreamRequest request) async* {
  final response = await _dio.post(
    '/api/ai-hub/chat/stream',
    data: request.toJson(),
    options: Options(
      responseType: ResponseType.stream,
      headers: {'Accept': 'text/event-stream'},
    ),
  );

  final stream = response.data!.stream as Stream<Uint8List>;
  final buffer = StringBuffer();

  await for (final chunk in stream.transform(utf8.decoder)) {
    buffer.write(chunk);
    final raw = buffer.toString();
    final lines = raw.split('\n');
    for (int i = 0; i < lines.length - 1; i++) {
      final line = lines[i].trim();
      if (line.startsWith('data: ')) {
        final payload = line.substring(6);
        if (payload == '[DONE]') return;
        yield SseChunk.fromJson(jsonDecode(payload));
      }
    }
    // Keep the last (possibly incomplete) line in the buffer
    buffer.clear();
    buffer.write(lines.last);
  }
}
```

### 3.7. LaTeX Rendering in Flutter

The existing app does not yet include a math rendering package. For the Hermes Mentor, PYQ Bank, and Flashcard screens, add `flutter_math_fork` to `pubspec.yaml`:

```yaml
# To add in Phase 11 (Hermes Mentor)
dependencies:
  flutter_math_fork: ^0.7.2
```

Usage pattern — a wrapper widget analogous to the web's `LatexRenderer`:

```dart
// Planned: lib/core/design_system/components/latex_renderer.dart
class LatexRenderer extends StatelessWidget {
  const LatexRenderer({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    // Split on $...$ and $$...$$ delimiters, alternate Text and Math widgets
    return _buildMixedContent(text, context);
  }
}
```

---

## 4. Backend Service & Data Architecture (FastAPI + Firestore + Gemini)

### 4.1. Router ↔ Service Mapping

| Domain | Router File | Service File(s) | Responsibilities |
| :--- | :--- | :--- | :--- |
| **Auth & Session** | `auth_router.py`, `login_router.py`, `simple_register_router.py`, `verification_router.py` | `auth_service.py`, `login_service.py`, `simple_register_service.py`, `token_service.py` | JWT minting, two-role model (Parent vs. Student), email/phone verification, token refresh |
| **Onboarding** | `preferences_router.py`, `child_router.py`, `exam_router.py` | `preferences_service.py`, `child_service.py`, `exam_service.py` | Language preferences, child profile creation, exam selection, topic seeding |
| **Hermes AI Mentor** | `hermes_router.py` | `hermes_agent_service.py`, `micro_topic_service.py`, `hermes_summary_service.py`, `hermes_gamification_service.py`, `hermes_insights_service.py` | Non-overridable `SOUL_PROMPT`, 11-language support, rolling memory compression (`MEMORY_ROLLUP_TURNS=10`), `UNTOUCHED→LEARNING→MASTERED` state machine, Concept Wall locking, daily summaries |
| **CPYQB & Custom Tests** | `marks_router.py`, `test_management_router.py` | `cpyqb_ctg_service.py`, `test_assembler.py`, `score_calculator.py`, `test_validator.py` | Chapter-wise PYQ filtering (exam/subject/chapter/year/type/zone), MCQ/NAT Practice Mode, 2-step CTG wizard, CBT grading, topper analytics |
| **RFC, Notebooks, Assignments & Leagues** | `marks_router.py`, `teacher_router.py` | `rfc_notebook_assignment_service.py` | Flashcard decks, Smart Notebooks, Automated Error Notebook, teacher homework (`joinCode`), GitHub-style monthly heatmap, Daily Dose 5-Q sprint, weekly leagues |
| **SATHEE AI Hub** | `sathee_ai_router.py`, `scan_router.py` | `ai_hub_admissions_service.py`, `scan_service.py`, `enhanced_gemini_service.py` | Handwritten/equation Vision OCR, SSE streaming doubt solver, isomorphic Similar Question Synthesiser, Physical OMR Grader, AI Rank Predictor, IIT/NIT/AIIMS Cutoff Explorer |
| **Study Center & Schedule** | `study_center_router.py`, `schedule_router.py`, `planner_router.py` | `study_center_service.py`, `schedule_service.py`, `adaptive_scheduler.py`, `planner_service.py` | AI-generated personalised study schedules, day-level topic task lists |
| **Diagnostic Tests** | `diagnostic_test_router.py` | `diagnostic_test_factory.py`, `analytics_service.py`, `enhanced_analytics_service.py` | Diagnostic test lifecycle (schedule → instructions → take → submit → AI analysis) |
| **Analytics & Dashboard** | `analytics_router.py`, `student_dashboard_router.py`, `parent_dashboard_router.py` | `analytics_service.py`, `student_dashboard_service.py`, `parent_dashboard_service.py`, `analytics_report_builder.py` | Per-test analytics reports, student dashboard hydration, parent overview with attention flags |
| **Payments** | `payment_router.py` | `payment_service.py`, `razorpay_client.py`, `subscription_service.py`, `feature_gating_service.py` | Razorpay order creation + verification, premium entitlement gating |
| **SuperAdmin** | `superadmin_router.py` | (inline or delegating to above services) | Live platform KPIs, user management, PYQ/RFC/College CRUD, AI turn cap configuration, audit logs |
| **Gamification** | `gamification_router.py` | `hermes_gamification_service.py`, `progress_tracker_service.py` | XP, league tiers, badges, heatmap, streak tracking |
| **Embedding & RAG** | `embedding_router.py`, `rag_router.py`, `vector_search_router.py`, `syllabus_coverage_router.py` | `embedding_service.py`, `rag_service.py`, `vector_search_service.py`, `syllabus_coverage_tracker.py` | Vector embeddings, semantic question retrieval, syllabus coverage tracking |

### 4.2. Data Layer

```text
Backend/data/
├── pyq_and_colleges.json       # PYQ questions, NCERT modules, IIT/NIT/AIIMS cutoffs
├── syllabus/
│   ├── jee_main_syllabus.json
│   ├── jee_advanced_syllabus.json
│   └── neet_syllabus.json
└── flashcards/                 # RFC formula card seeds (optional JSON)
```

All JSON files are loaded into a deterministic in-memory cache on startup. The `SuperAdmin` CMS endpoints write mutations back to disk in real time, hot-reloading the in-memory store.

### 4.3. Authentication Model

```mermaid
sequenceDiagram
    actor P as Parent
    actor S as Student
    participant API as FastAPI Backend

    P->>API: POST /api/auth/register/simple
    API-->>P: { parent_id, access_token }

    P->>API: POST /api/onboarding/child
    API-->>P: { child_id, username, temp_password }

    S->>API: POST /api/auth/login/child { username, password }
    API-->>S: { student_id, access_token }

    Note over API: Parent token: role=parent<br/>Student token: role=student<br/>Role enforced on every protected endpoint
```

---

## 5. Networking, SSE Streaming & Token Refresh Pipeline

```mermaid
sequenceDiagram
    autonumber
    actor Student as Student (Web / Flutter)
    participant Client as API / SSE Client
    participant API as FastAPI Backend
    participant Store as Firestore / Memory State

    Student->>Client: Upload Question Photo + tap "Explain Step-by-Step"
    Client->>API: POST /api/ai-hub/vision/ocr (multipart/form-data)
    API-->>Client: 200 OK { ocrText: "...$F = -k/r^2$...", detectedSubject: "Physics" }

    Client->>API: POST /api/ai-hub/chat/stream  (Accept: text/event-stream)
    API-->>Client: data: {"stage": "analyzing", "delta": "### Concept Analysis..."}
    API-->>Client: data: {"stage": "reasoning", "delta": "$$K = \\frac{1}{2}mv^2$$"}
    API-->>Client: data: {"stage": "solution",  "delta": "$$E = -\\frac{k}{2r}$$"}
    API-->>Client: data: [DONE]

    Student->>Client: Attempt Practice Question (wrong option)
    Client->>API: POST /api/solving-modes/practice/start
    API->>Store: Increment user_attempts + heatmap + append Error Notebook
    API-->>Client: 200 OK { isCorrect: false, marksAwarded: -1, loggedToErrorNotebook: true, errorId: "err_..." }

    Note over Client,API: Token Expiry Handling
    Client->>API: Any protected request with expired JWT
    API-->>Client: 401 Unauthorized
    Client->>API: POST /api/auth/token/refresh { refresh_token }
    API-->>Client: 200 OK { access_token }
    Client->>API: Retry original request with new token
```

---

## 6. Offline-First CBT Execution & Synchronisation Engine

To guarantee zero data loss during 180-minute JEE/NEET mock or custom tests over unstable mobile networks:

### 6.1. Web (IndexedDB)

1. **Pre-Fetch on Start:** When `POST /api/custom-test/generate` returns the question payload, the entire JSON is written to `IndexedDB` under key `exam_<testId>` before the countdown clock starts.
2. **Local-First Palette Mutations:** Every `Save & Next`, `Mark for Review`, and per-question `timeTaken` increment updates the IndexedDB record synchronously in `< 5ms` — no network call per keystroke.
3. **Resilient Submission Queue:** On timer expiry or manual submit, if the device is offline the `CTGSubmitRequest` payload is saved in an IndexedDB pending queue and retried with exponential backoff on `navigator.onLine` events.

### 6.2. Flutter (SharedPreferences / JSON File)

1. **Pre-Fetch on Start:** On test generation or diagnostic test load, the full question payload is serialised to JSON and written to `SharedPreferences` under key `active_test_<testId>` or a local file in the app's documents directory before the timer starts.
2. **Local-First Palette Mutations:** The `TestSessionController` Riverpod state holds the full palette in memory. Every mutation (`onSaveAndNext`, `onMarkForReview`, `onClearResponse`) updates in-memory state synchronously and debounces a `SharedPreferences` write of `< 50ms`.
3. **Submission Queue:** On timer expiry, if Dio throws a `DioExceptionType.connectionError`, the serialised `SubmitTestRequest` JSON is written to `SharedPreferences` under `pending_submission_<testId>`. A background connectivity check re-attempts submission when the network is restored.

> **Note:** Flutter's existing `ChildTestRunnerPage` and `TestSessionController` implement this pattern for Diagnostic Tests. The same pattern must be extended for Custom Test (CTG) sessions in Phase 13.

---

## 7. UI/UX Design System, Color Tokens & LaTeX Rendering Pipeline

### 7.1. Semantic Color Palette

#### Web (`src/index.css` CSS custom properties)

| Token Purpose | Token Name | Hex (Light / Dark) | Usage |
| :--- | :--- | :--- | :--- |
| **Primary Brand** | `--color-primary` | `#1589EE` / `#38BDF8` | Primary CTAs, active tabs, JEE Main accent |
| **Medical / NEET** | `--color-medical` | `#10B981` / `#34D399` | NEET NCERT modules, High-Yield badges, correct banners |
| **Concept Wall / Warning** | `--color-wall` | `#F59E0B` / `#FBBF24` | Active Concept Wall banner, Trap Zone badges |
| **Mistake / Negative** | `--color-danger` | `#EF4444` / `#F87171` | Incorrect attempt banner (`−1 Mark`), Error Notebook tags |
| **CBT Marked for Review** | `--color-review` | `#8B5CF6` / `#A78BFA` | NTA Question Palette "Marked for Review" state |
| **Heatmap Levels 0–4** | `--heatmap-0..4` | `#EBEDF0` → `#216E39` | Monthly consistency heatmap cells |

#### Flutter (`lib/core/design_system/tokens/colors.dart`)

| Token | Dart Constant | Hex |
| :--- | :--- | :--- |
| Primary | `EklavyaColors.primary` | `#1589EE` |
| Primary Variant | `EklavyaColors.primaryVariant` | `#38BDF8` |
| Text Primary | `EklavyaColors.textPrimary` | `#F1F5F9` |
| Text Secondary | `EklavyaColors.textSecondary` | `#94A3B8` |
| Glass Surface | `EklavyaColors.glassSurface` | `rgba(255,255,255,0.05)` |
| Glass Border | `EklavyaColors.glassBorder` | `rgba(255,255,255,0.1)` |
| Success | `EklavyaColors.success` | `#10B981` |
| Warning | `EklavyaColors.warning` | `#F59E0B` |
| Error | `EklavyaColors.error` | `#EF4444` |

### 7.2. Flutter Spacing Grid (`lib/core/design_system/tokens/spacing.dart`)

All spacing uses a 4px base grid via `EklavyaSpacing` constants:

```dart
abstract final class EklavyaSpacing {
  static const double space1 = 4.0;
  static const double space2 = 8.0;
  static const double space3 = 12.0;
  static const double space4 = 16.0;
  static const double space5 = 20.0;
  static const double space6 = 24.0;
  static const double space8 = 32.0;
}
```

### 7.3. Flutter Glass Component Contracts

| Component | Key Props | Variants / Notes |
| :--- | :--- | :--- |
| `GlassCard` | `child`, `padding`, `borderColor`, `onTap` | Frosted glass surface with optional border highlight |
| `GlassButton` | `text`, `onPressed`, `icon`, `variant`, `isLoading` | `primary` / `secondary` / `danger` / `ghost` |
| `GlassTextField` | `label`, `controller`, `obscureText`, `validator` | Matches glass surface aesthetic |
| `StatusPill` | `label`, `type` | `success` / `warning` / `error` / `info` / `neutral` |
| `SkeletonLoader` | `width`, `height`, `borderRadius` | Shimmer animation for loading states |
| `EmptyState` | `title`, `message`, `icon`, `action` | Honest zero-data state — no fake placeholder lists |
| `ErrorState` | `title`, `message`, `onRetry` | Displayed on API error; always offers retry |
| `GlassBottomSheet` | `child`, `title` | Modal bottom sheet with glass background |
| `GlassDialog` | `title`, `content`, `actions` | Confirmation/alert dialog |
| `GlassChip` | `label`, `isSelected`, `onTap` | Filter chip for PYQ/exam type selectors |
| `GlassProgress` | `value`, `label` | Linear progress bar for mastery/schedule |
| `TestQuestionCard` | `question`, `selectedOption`, `onOptionTap` | MCQ + NAT question renderer (extend for LaTeX) |

### 7.4. Mathematical LaTeX Rendering Pipeline

#### Web
1. Question `statementHtml` and `solutionHtml` are sanitised with `DOMPurify`.
2. `LatexRenderer.tsx` calls KaTeX's `renderMathInElement` on the sanitised DOM node with `{ delimiters: [{ left:'$$', right:'$$', display:true }, { left:'$', right:'$', display:false }] }`.
3. Hermes chat replies from the backend already contain LaTeX delimiters; the same `LatexRenderer` wraps all chat bubbles.

#### Flutter (Planned)
1. Add `flutter_math_fork: ^0.7.2` to `pubspec.yaml`.
2. Build a `LatexRenderer` widget that tokenises the string on `$` delimiters, rendering alternating `Text` and `Math.tex(...)` widgets in a `Wrap`.
3. Apply to: `TestQuestionCard`, Hermes chat bubbles (`HermesMentorPage`), flashcard back faces, and solution reveal panels.

---

## 8. Security, Role Isolation & Performance Engineering

### 8.1. Strict Parent / Student Role Separation

- Enforced server-side in `Backend/core/access.py` and within each router's dependency chain.
- Parent tokens calling `/api/hermes/chat`, `/api/cpyqb/*`, or `/api/targets/*` receive `403 Forbidden`.
- Student tokens calling `/api/hermes/parent/*`, `/api/assignment/teacher/create`, or `/api/payment/*` receive `403 Forbidden`.
- Parent ownership of child data is verified before returning any analytics or summaries: `child.parent_id == current_user.id`.
- On the Flutter app, the GoRouter `redirect` callback checks the session role and blocks cross-role navigation at the client side as a secondary guard (server-side is authoritative).

### 8.2. Prompt-Injection Hardening

- The Hermes `SOUL_PROMPT` (defined in `Backend/services/hermes_agent_service.py`) is prepended server-side on every mentor turn.
- It cannot be overridden by any client payload field (`message`, `micro_topic_id`, `language`).
- Syllabus scope boundaries are injected deterministically from `Backend/data/syllabus/*.json`, not from client input.
- Hermes is hard-wired to refuse to output final numerical answers — this constraint lives in the `SOUL_PROMPT` and is not configurable via client requests.

### 8.3. Rate Limiting & Cost Guardrails

- Global `RateLimitMiddleware`: 200 requests/minute across all routes.
- Per-student daily Hermes turn caps: `free` = 5 turns/day, `premium` = 50 turns/day. Caps are stored in Firestore and configurable via `/api/superadmin/system-config`.
- Rolling memory compression (`MEMORY_ROLLUP_TURNS = 10`): after every 10 turns, prior conversation is summarised into a compressed memory object to keep LLM context consumption bounded.
- Vision OCR and SSE Streaming Doubt Solver requests are gated behind authentication; anonymous usage is blocked.

### 8.4. JWT Security

- Tokens are HS256 JWTs containing `sub` (user ID), `role` (`parent` / `student` / `superadmin`), and `exp`.
- On the web, tokens are stored in `AuthContext` state (memory) and not in `localStorage` or cookies to avoid XSS exposure.
- On Flutter, tokens are stored in `flutter_secure_storage` (Android Keystore-backed encrypted storage).
- Token refresh is handled transparently by the Dio interceptor (Flutter) and Axios interceptor (Web) — the user is never involuntarily logged out during an active session.

### 8.5. Input Sanitisation

- All HTML returned by the backend for question statements and solutions must be sanitised before rendering.
- **Web:** `DOMPurify.sanitize()` before passing to `LatexRenderer`.
- **Flutter:** `flutter_html` or plain `HtmlUnescape` + manual tag stripping; no `webview_flutter` for question content (unnecessary overhead).
- User-supplied inputs (chat messages, notebook titles) are sent as JSON strings — no server-side SQL or Firestore injection risk due to Firestore's document model.

### 8.6. Performance Targets

| Metric | Target | Mechanism |
| :--- | :--- | :--- |
| CBT palette mutation latency | < 5ms | Local state only (Riverpod `state.copyWith`) |
| Dashboard parallel fetch | All 4 calls simultaneous | `Future.wait([...])` in Flutter; parallel `useEffect` in React |
| PYQ list cache TTL | 60 seconds | TanStack Query `staleTime` on Web; Riverpod `AsyncValue` with manual cache on Flutter |
| SSE first token latency | < 2s from request | Backend streams immediately; no buffering of full response |
| App cold start | < 3s to `WelcomePage` | Minimal `main()` work; SharedPreferences loaded before `runApp` |
