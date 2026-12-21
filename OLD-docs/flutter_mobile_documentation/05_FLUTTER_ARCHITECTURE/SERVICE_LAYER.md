# ARC-07 — Flutter Service Layer (Platform Gateways & Runtime Services)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-07` |
| **Module Name** | Canonical Flutter Service Layer: Platform Gateways, Exam Clock, Backoff Polling, Clipboard Privacy, Log Sanitization & Orchestration Services |
| **Persona** | **Architecture (Shared)** — Student, Parent, and SuperAdmin runtime/device services in `Android_App/` |
| **Priority** | **P1** (**decrementing `Timer.periodic` exam clock drifts when backgrounded/throttled** `ARC07-GAP-01`; **plaintext student password copied to system clipboard with no auto-clear** `ARC07-GAP-02`; **`AiProcessingController` trusts stale local report without server check & polls `401`s for 5 min** `ARC07-GAP-04`; **`LogSanitizer` misses `signature`, `id_token`, `code` & `api_key`** `ARC07-GAP-03`) |
| **Dependencies** | `ARC-02` (`ARCHITECTURE_PATTERN.md`), `ARC-03` (`STATE_MANAGEMENT.md`), `ARC-06` (`REPOSITORY_LAYER.md`); `SHR-01`, `SHR-03`, `SHR-04`, `SHR-07`, `SHR-08`, `SHR-09`; release permissions in `06_QA_AND_RELEASE/ANDROID_RELEASE.md` / `IOS_RELEASE.md` (Phase 6) |
| **Current implementation status** | **Partially implemented.** Only **2** platform gateways exist (`RazorpayGateway`, `ImagePickerGateway` — both in `data/datasources/`), plus `SessionEventBus` and `LogSanitizer` in `core/`. Timers and polling are hand-rolled inside controllers (`TestSessionController`, `CtgController`, `AiProcessingController`, verify OTP pages); clipboard access is called directly from 4 UI files. No `core/services/` layer exists yet |
| **Source files analysed** | `Android_App/lib/features/payment/data/datasources/razorpay_gateway.dart`, `Android_App/lib/features/ai_hub/data/datasources/image_picker_gateway.dart`, `Android_App/lib/features/analytics/presentation/controllers/ai_processing_controller.dart` (full 295 lines), `Android_App/lib/features/child/presentation/controllers/test_session_controller.dart:177-180, 340-395`, `Android_App/lib/features/custom_test/presentation/controllers/ctg_controller.dart:424, 756-759`, `Android_App/lib/features/child/presentation/pages/child_profile_create_page.dart:492-513`, `Android_App/lib/core/logging/log_sanitizer.dart`, `Android_App/lib/core/session/session_events.dart`, `Backend/services/` (boundary reference) |

---

## B. Module Purpose & Three-Way Boundary

- **Why this module exists:** To separate **device/platform capabilities and cross-repository runtime workflows** from both UI controllers and HTTP repositories — and to prevent mobile developers from re-implementing **server-side** business rules in Dart.

| Layer | Owns | Examples in eKLAVYA | Must Never Do |
|---|---|---|---|
| **Backend Services** (`Backend/services/`) | Authoritative business rules, RBAC, entitlements, HMAC verification, Gemini prompts, Firestore transactions, OTP generation | `SubscriptionService`, `FeatureGatingService`, `PaymentService`, `HermesAgentService` (`SHR-06`–`09`) | Trust client-supplied role/amount/answers |
| **Flutter Repositories** (`features/*/data/repositories/`, `ARC-06`) | Fetching/persisting domain data via FastAPI `/api/*` + namespaced local cache | `ScheduleRepository`, `SubscriptionRepository`, `SuperAdminRepository` | Call platform plugins directly (`Razorpay`, `ImagePicker`, `Clipboard`); duplicate server rules |
| **Flutter Service Layer** (`lib/core/services/` + `features/*/data/services/` + multi-repo orchestrators) | **(a) Platform gateways** wrapping plugins/channels behind interfaces; **(b) runtime utilities** (wall-clock exam clock, backoff poller, log sanitizer, cache purger); **(c) multi-repository orchestration** (`ARC-02` §D.4) | `RazorpayGateway`, `ImagePickerGateway`, `ExamClockService`, `BackoffPoller`, `ClipboardService`, `RestorePendingPaymentService` | Hold `BuildContext`, render widgets, bypass repositories to call REST endpoints directly |

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Existing Services & Platform Touchpoints

| Component | Location | What It Does | Assessment |
|---|---|---|---|
| `RazorpayGateway` / `RazorpayGatewayImpl` | `features/payment/data/datasources/razorpay_gateway.dart` | Wraps `razorpay_flutter` event channels into sealed `RazorpayOutcome`; 5-min timeout; `_razorpay.clear()` in `finally` (`:100-114`) | **Good pattern** — relocate to `data/services/` (not a remote data source); pass `keyId` (`STU18-GAP-02`) |
| `ImagePickerGateway` / `ImagePickerGatewayImpl` | `features/ai_hub/data/datasources/image_picker_gateway.dart` | Wraps `image_picker` camera/gallery (`imageQuality: 85`) | **Good pattern** — add `maxWidth`/`maxHeight: 2048` (`SHR08-GAP-04`) |
| `SessionEventBus` | `core/session/session_events.dart` | Broadcast stream of `SessionExpired` / `LoggedOut` events consumed by `SessionExpirationController` | Working cross-layer event service |
| `LogSanitizer` | `core/logging/log_sanitizer.dart` | Redacts sensitive header/body keys and `Bearer <token>` strings | **Incomplete key list (`ARC07-GAP-03`)**: misses `signature`, `razorpay_signature`, `id_token`, `code`, `api_key`, `key_secret` |
| `AiProcessingController` | `features/analytics/presentation/controllers/ai_processing_controller.dart` | Trigger → poll (`1, 3, 6, 12, 24, 30`s backoff, 5-min cap, injectable `delayFn`) → completed/failed | Testable polling, **but** two logic defects (`ARC07-GAP-04`) and lives in presentation instead of a reusable poller service |
| Exam countdown timers | `test_session_controller.dart:359-379`, `ctg_controller.dart:424` | `Timer.periodic(1s)` decrementing `remainingSeconds - 1`; cancelled in `dispose()` | **Drifts in background/throttled isolate (`ARC07-GAP-01`)** |
| Clipboard calls | `child_profile_create_page.dart:492-513`, `schedule_success_page.dart:148`, `test_status_detail_sheet.dart:239` | Direct `Clipboard.setData(...)` from UI | **Plaintext password + username copied without auto-clear (`ARC07-GAP-02`)** |

### C.2 Confirmed Service-Layer Defects

1. **`ARC07-GAP-01` (P1 — Decrementing `Timer.periodic` exam clock drifts when backgrounded):**
   - `test_session_controller.dart:360-378` decrements `state.remainingSeconds - 1` on each 1-second tick. On Android, background execution / Doze / heavy UI load delays timer callbacks — so a 3-hour exam can run **longer or shorter** than real wall-clock time (`STU-10`).
2. **`ARC07-GAP-02` (P1 — Plaintext credentials copied to system clipboard without auto-clear):**
   - `child_profile_create_page.dart:503-513` (`_shareCredentials`) copies `Username: …\nPassword: …` to the OS clipboard; `:492-501` copies passwords with only a SnackBar warning. On Android/iOS, other apps and keyboard clipboard history can read retained clipboard text.
3. **`ARC07-GAP-03` (P2 — `LogSanitizer` misses payment-signature, ID-token, OTP-code & API-key fields):**
   - `log_sanitizer.dart:6-17` `_sensitiveKeys` omits `'signature'`, `'razorpay_signature'`, `'id_token'`, `'code'` (verification codes), `'api_key'`, `'key_secret'`, and `'razorpay_payment_id'` is fine but `prefill` contact/email PII is not redacted if body logging is ever enabled.
4. **`ARC07-GAP-04` (P1 — `AiProcessingController` stale-cache shortcut & `401` polling):**
   - **Stale shortcut (`ai_processing_controller.dart:113-127`):** If a cached report exists locally, `startProcessing` returns `completed` immediately **without checking the server**, even if the student just re-submitted a new attempt.
   - **`401` retry loop (`:172, 239, 246-249`):** Only `400`/`403` stop polling; `401` (expired/revoked token) falls into `else { continue; }` and polls until the 5-minute timeout instead of surfacing re-authentication.
   - **Side effect in provider body (`analytics_providers.dart:58-60`, `ARC03-GAP-03`):** `startProcessing` is invoked during provider construction.

---

## D. Canonical Service Layer Specification

### D.1 Folder Placement

```text
Android_App/lib/
├── core/services/                  # Cross-feature runtime & platform services
│   ├── exam_clock_service.dart     # Wall-clock deadline timer (AppLifecycle-aware)
│   ├── backoff_poller.dart         # Reusable cancellable polling with injectable clock/delay
│   ├── clipboard_service.dart      # Safe copy + timed auto-clear for sensitive text
│   ├── local_user_data_purger.dart # Logout/role-switch cache purge (ARC-02 §G)
│   ├── app_lifecycle_service.dart  # WidgetsBindingObserver stream for pause/resume
│   ├── crash_reporter.dart         # Abstract interface + NoopCrashReporter (opt-in provider only if approved)
│   └── gateways/                   # Optional device gateways (only when plugin approved):
│       ├── tts_gateway.dart            # flutter_tts (GAP-09 — Parent Voice Briefing / readout)
│       ├── url_launcher_gateway.dart   # url_launcher (mailto:/https support links — PAR-16)
│       ├── share_gateway.dart          # share_plus (non-sensitive report/invite sharing)
│       ├── app_info_gateway.dart       # package_info_plus (version/build in safe diagnostics — SHR-04 §F.1)
│       └── local_notification_gateway.dart # flutter_local_notifications (opt-in study reminders — SHR-05)
└── features/
    ├── payment/data/services/razorpay_gateway.dart   # Moved from data/datasources/
    └── ai_hub/data/services/image_picker_gateway.dart # Moved from data/datasources/
```

### D.2 Gateway Interface Rules

1. **Interface in domain/data contract, plugin adapter isolated:** Controllers and repositories depend on the abstract interface (`abstract interface class TtsGateway`), never importing `razorpay_flutter`, `image_picker`, `flutter_tts`, or `url_launcher` directly.
2. **Typed outcomes, never raw platform exceptions:** Convert `PlatformException`, plugin error codes, and user cancellation into sealed outcomes (`RazorpaySuccess/Failure/Cancelled`) or `ApiError` (`SHR-04`).
3. **Always release resources:** Cancel timers, clear plugin listeners (`_razorpay.clear()`), stop TTS on dispose/logout, and close streams.
4. **Explicit owner approval per plugin (`ADM21-GAP-03` / `PAR19-GAP-03`):** Never add a plugin to `pubspec.yaml` without owner sign-off and iOS/Android permission review (`GAP-05`).

### D.3 Wall-Clock `ExamClockService` (`ARC07-GAP-01`)

- **Source of truth:** A fixed **`endAtUtc = startedAtUtc + duration`** (from server `start_test` response where provided, else local monotonic anchor adjusted on resume).
- **Tick calculation:** Every UI tick computes `remaining = endAtUtc.difference(clock.now())` — **never** `remainingSeconds - 1`.
- **Lifecycle behavior:**
  - On `AppLifecycleState.paused` / `inactive`: keep local draft saved; do **not** pause the exam clock.
  - On `resumed`: recompute `remaining` immediately from `endAtUtc`; if `remaining <= 0`, trigger the **single-flight auto-submit** path (`SubmitTestAttemptService`).
  - If server `end_time` disagrees with local clock by >5s on sync, **server deadline wins** (prevents device clock tampering).
- **Testability:** Inject `DateTime Function() now` (clock) and `Ticker`/`Timer` factory so unit tests simulate background jumps without real waiting.

### D.4 Reusable `BackoffPoller` (`ARC07-GAP-04`)

- **Inputs:** `poll()` returning a sealed `PollOutcome<T>` (`Pending`, `Ready(T)`, `TerminalFailure(ApiError)`), `intervals` (default `[1, 3, 6, 12, 24, 30]`s), `overallTimeout` (default 5 min), `CancelToken`/`isCancelled`.
- **Terminal vs. retryable classification:**
  - `200` → `Ready`.
  - `404` / `202` / `status in (queued, in_progress)` → `Pending` (keep polling).
  - **`401` / `403` / `400` / `422`** → `TerminalFailure` immediately (**never** poll `401` for 5 minutes).
  - `408` / `429` / `5xx` / network timeout → transient: back off (honor `Retry-After` on `429`) until `overallTimeout`.
- **No stale short-circuit:** Always revalidate with the server on a fresh submission (`forceRefresh: true`); serve local cached report immediately only as an optimistic placeholder while revalidating (`SHR-04` §H.3).

### D.5 `ClipboardService` & Privacy (`ARC07-GAP-02`)

- **API:** `copy({required String text, required String label, bool sensitive = false, Duration clearAfter = const Duration(seconds: 60)})`.
- **Sensitive behavior (`sensitive: true` — passwords, OTPs, tokens, diagnostics with IDs):**
  - Show confirmation warning before copying a password ("Password will be cleared from clipboard in 60 seconds").
  - Schedule a timer that overwrites the clipboard **only if the clipboard still contains the exact copied string** (never clobber something the user copied afterwards).
  - Cancel prior clear-timer on new copy or logout.
- **Never log clipboard contents.**

### D.6 `LogSanitizer` Hardening (`ARC07-GAP-03`)

- Expand `_sensitiveKeys` with: `'signature'`, `'razorpay_signature'`, `'id_token'`, `'code'`, `'api_key'`, `'apikey'`, `'key_secret'`, `'secret'`, `'email'`, `'phone'`, `'contact'` (for release/crash reporting; debug may keep non-sensitive labels).
- Add JWT regex redaction (`eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}`) in `sanitizeString` in addition to `Bearer …`.

---

## E. Service Workflows

### E.1 Wall-Clock Exam Timer Across Background / Resume

```mermaid
sequenceDiagram
    autonumber
    actor U as Student
    participant UI as TestRunnerPage (PopScope)
    participant Ctrl as TestSessionController
    participant Clock as ExamClockService
    participant Draft as TestLocalDataSource
    participant Sub as SubmitTestAttemptService
    participant BE as FastAPI /diagnostic-test/{id}

    U->>UI: Start / resume test
    UI->>Ctrl: init(testId)
    Ctrl->>BE: start/metadata (server start_time & duration)
    BE-->>Ctrl: start_time, duration_seconds, draft?
    Ctrl->>Clock: start(endAt = serverStart + duration)
    loop Every 1s while foregrounded
        Clock->>Clock: remaining = endAt - now() (never -1 per tick)
        Clock-->>UI: Stream<int> remainingSeconds
    end
    U->>UI: App backgrounded (Home / call / lock screen)
    UI->>Draft: Flush latest answers + flagged + endAt
    Note over Clock: Wall clock keeps running (Doze-safe)
    U->>UI: App resumed after 10 minutes
    UI->>Clock: recomputeNow()
    alt remaining > 0
        Clock-->>UI: Jump directly to true remaining time
    else remaining <= 0
        Clock-->>Ctrl: onExpired()
        Ctrl->>Sub: submitOnce(idempotencyKey = testId+studentId)
        Sub->>BE: submit (duplicate-safe)
        BE-->>UI: Submitted → navigate to processing/status
    end
```

---

## F. Service Inventory & Plugin Approval Matrix

| Service / Gateway | Plugin / Mechanism | Used By | Current Status | Owner Approval Needed? |
|---|---|---|---|---|
| `RazorpayGateway` | `razorpay_flutter: ^1.3.7` (already in `pubspec.yaml:46`) | Student & Parent Subscription checkout | Exists (`data/datasources/` → move to `data/services/`); pass `keyId` | Already approved |
| `ImagePickerGateway` | `image_picker: ^1.1.2` (`pubspec.yaml:45`) | Snap & Solve / Hermes OCR | Exists; add `maxWidth`/`maxHeight: 2048` + iOS plist keys (`GAP-05`) | Already approved |
| `ExamClockService` | Pure Dart (`Timer` + injected clock + `AppLifecycleState`) | Diagnostic & Custom CBT runners | **New** (fixes `ARC07-GAP-01`) | No new dependency |
| `BackoffPoller` | Pure Dart (`Future.delayed` + cancellation) | `AiProcessingController`, diagnostic `/generate-async` polling (`SHR-04`), admin manual refresh | **New** (extracted from `ai_processing_controller.dart:191-252`) | No new dependency |
| `ClipboardService` | `flutter/services.dart` `Clipboard` | Child credentials dialog, test ID copy, safe diagnostics | **New** (fixes `ARC07-GAP-02`) | No new dependency |
| `LocalUserDataPurger` | `SharedPreferences` + `SecureSessionStorage` | Logout / role switch (`ARC-02` Step 1) | **New** | No new dependency |
| `LogSanitizer` | Pure Dart regex/map redaction | Debug HTTP logger, diagnostics, crash reporter | Exists — expand key/JWT rules (`ARC07-GAP-03`) | No new dependency |
| `CrashReporter` (`NoopCrashReporter` default) | Interface only; Crashlytics/Sentry **not** installed | Global error hooks (`SHR-04` §H.2) | **New interface** (no-op until approved) | **Yes** for any crash SDK |
| `TtsGateway` | `flutter_tts` *(not installed)* | Parent Voice Briefing (`PAR08-GAP-05`), Hermes readout | **Not implemented** (`GAP-09`) | **Yes** |
| `UrlLauncherGateway` | `url_launcher` *(not installed)* | `mailto:` support, external cutoff/NCERT links | **Not implemented** (`PAR16-GAP-03`) | **Yes** |
| `AppInfoGateway` | `package_info_plus` *(not installed)* | Version/build in safe diagnostics (`SHR-04` §F.1) | **Not implemented** — use compile-time constant until approved | **Yes** |
| `LocalNotificationGateway` | `flutter_local_notifications` *(not installed)* | On-device study reminders (`SHR-05` Step 5) | **Not implemented** | **Yes** |
| `ConnectivityGateway` | `connectivity_plus` *(not installed)* — or passive Dio network-error detection | Offline banner (`SHR-04`) | **Not implemented** — MVP uses passive `ApiErrorType.network` detection (zero new deps) | **Yes** (optional) |
| `FirebaseMessagingGateway` | `firebase_messaging` *(not installed)* | Push notifications (`GAP-051` out of scope) | **Out of scope** | **Yes + scope change** |

---

## G. Lifecycle, Error Handling & Security Rules

1. **No `BuildContext` in services:** Services emit streams/results; widgets/controllers own UI feedback (`SnackBar`, dialogs, navigation).
2. **App-lifecycle awareness:** Long-running services (`ExamClockService`, `BackoffPoller`) observe `AppLifecycleState` via a `WidgetsBindingObserver` adapter registered in `core/services/app_lifecycle_service.dart` and removed in `dispose`.
3. **Single-flight terminal actions:** Auto-submit on exam expiry, payment verify, and analysis trigger must guard against concurrent invocation (`_inFlight` future) so timer expiry + manual submit tap never double-submit (`SHR-07` / `ARC-06` §D.2).
4. **Credential hygiene:** Passwords are never copied without `sensitive: true` + auto-clear; tokens/OTPs are never copied to clipboard by app flows; logs pass through `LogSanitizer`.
5. **Server authority:** Device clock, local drafts, and cached reports never override server deadlines, entitlements, or scores (`SHR-02`, `SHR-06`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Implement `ExamClockService` & migrate both runners (`ARC07-GAP-01`):**
   - Create `core/services/exam_clock_service.dart` per §D.3 (injected `now()`, `endAt` deadline, lifecycle recompute, `Stream<int>` ticks, `onExpired`).
   - Replace `_startCountdownTimer` in `test_session_controller.dart:359-379` and `ctg_controller.dart:424` with `ExamClockService`; cancel subscription in `dispose()`.
2. **Extract `BackoffPoller` & fix `AiProcessingController` (`ARC07-GAP-04`):**
   - Create `core/services/backoff_poller.dart` per §D.4; refactor `AiProcessingController._startPolling` (`:191-252`) to use it.
   - Remove the unvalidated local-report early return (`:113-127`): show cached report as placeholder if present, but always revalidate with `getReport` when online.
   - Classify `401` as `TerminalFailure` (trigger re-login via `SessionManager`, never 5-min polling); move `startProcessing` invocation out of `analytics_providers.dart:58-60` into the page (`ARC-03` Step 3).
3. **Implement `ClipboardService` & replace direct `Clipboard.setData` calls (`ARC07-GAP-02`):**
   - Create `core/services/clipboard_service.dart` per §D.5; update `child_profile_create_page.dart:492-513` (require confirmation + `sensitive: true` + 60s auto-clear for `_shareCredentials`), `schedule_success_page.dart:148`, and `test_status_detail_sheet.dart:239`.
4. **Expand `LogSanitizer` (`ARC07-GAP-03`):** Add §D.6 keys and JWT regex; add unit tests asserting zero leakage of signatures, ID tokens, OTP codes, and Bearer tokens.
5. **Relocate gateways & add orchestration services:**
   - Move `razorpay_gateway.dart` and `image_picker_gateway.dart` from `data/datasources/` to `data/services/` (leave export shims if needed).
   - Add `RestorePendingPaymentService` and `SubmitTestAttemptService` (`ARC-02` §D.4); register `NoopCrashReporter` behind `crashReporterProvider`.
6. **(Only after owner plugin approval) Add optional gateways:** Implement `TtsGateway`, `UrlLauncherGateway`, `AppInfoGateway`, and/or `LocalNotificationGateway` behind interfaces with iOS/Android permission checks and graceful "unavailable on this device" fallbacks.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Build `ExamClockService` & replace decrementing timers (`ARC07-GAP-01`):** Implement §D.3 + unit tests simulating background jumps; wire into `TestSessionController` & `CtgController` | Exam time matches wall-clock/server deadline across lock screen, calls, and Doze | `ARC-03` Step 3 |
| 2 | **Extract `BackoffPoller` & fix `AiProcessingController` (`ARC07-GAP-04`):** Implement §D.4 (`401`/`403` terminal, `404` pending, `429`/`5xx` backoff); revalidate cached reports; move trigger out of provider body | Zero stale-cache short-circuits and zero 5-minute `401` polling loops | `ARC-03` Steps 2–3 |
| 3 | **Implement `ClipboardService` & purge direct clipboard calls (`ARC07-GAP-02`):** Add `sensitive` confirmation + conditional 60s auto-clear; replace all 4 direct `Clipboard.setData` sites | Copied passwords auto-clear without overwriting newer clipboard content | None |
| 4 | **Harden `LogSanitizer` (`ARC07-GAP-03`):** Add §D.6 keys + JWT regex + tests | Signatures, ID tokens, OTP codes, and API keys always redacted | None |
| 5 | **Relocate gateways & add multi-repo orchestration services:** Move Razorpay/ImagePicker gateways to `data/services/`; add `SubmitTestAttemptService` & `RestorePendingPaymentService`; bind `NoopCrashReporter` | Clean service/repository boundaries (`ARC-02` §D.4) | `SHR-07` Step 5 |
| 6 | **(Post-approval) Integrate optional device gateways:** Add `TtsGateway` / `UrlLauncherGateway` / `AppInfoGateway` / `LocalNotificationGateway` per owner approvals (`GAP-09`, `PAR-16`, `SHR-05`) | Voice Briefing, support links, versioned diagnostics, local reminders | Owner plugin approvals |
| 7 | **Run service-layer lifecycle & privacy test matrix (§J):** Background/resume clock tests, polling cancellation, clipboard auto-clear, log redaction, real Android device lock-screen test | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC07-T01` | Exam clock across 10-minute background suspension (`ARC07-GAP-01`) | Unit test (fake clock) + Android device | Resume computes `endAt - now()` immediately; auto-submits once if expired; zero drift from missed ticks |
| `ARC07-T02` | Device clock tampering vs. server deadline | Unit test | Server `end_time` overrides local clock skew >5s |
| `ARC07-T03` | Runner dispose cancels clock & auto-submit race | Widget test | Leaving runner cancels ticker; manual submit + timer expiry at 0s trigger **1** submission |
| `ARC07-T04` | `BackoffPoller` status classification (`ARC07-GAP-04`) | Unit test | `404` → keeps polling; `200` → completes & clears submitted answers; **`401`/`403` → stops immediately**; `503`/timeout → backs off until 5-min cap |
| `ARC07-T05` | Fresh submission bypasses stale cached report (`ARC07-GAP-04`) | Unit + widget test | Cached report shown as placeholder (if any) but server revalidated; new `analyticsId` returned on re-submit |
| `ARC07-T06` | Poller cancellation on dispose | Widget test | Popping processing screen cancels pending delay & stops network calls |
| `ARC07-T07` | Sensitive clipboard auto-clear (`ARC07-GAP-02`) | Unit/widget test | Copy password → clipboard cleared after 60s; if user copies other text at 30s, clipboard **not** overwritten at 60s |
| `ARC07-T08` | `LogSanitizer` coverage (`ARC07-GAP-03`) | Unit test | `signature`, `razorpay_signature`, `id_token`, `code`, `api_key`, `password`, raw JWTs, and `Bearer …` all redacted |
| `ARC07-T09` | Gateway plugin exceptions mapped cleanly | Unit test (fake gateway) | `PlatformException` / Razorpay error / picker cancel map to typed outcomes without crashing controller |
| `ARC07-T10` | Optional gateway absent/unapproved | `pubspec.yaml` + build check | No unapproved plugin added; code compiles with `Noop`/disabled adapters |
| `ARC07-T11` | TTS stops on screen exit / logout (once approved) | Android/iOS device | Navigating away or switching role stops audio immediately (`PAR-08`) |
| `ARC07-T12` | Lock-screen & phone-call exam E2E | Physical mid-range Android device | 15-min test locked for 3 min resumes with exact remaining time and auto-submits at zero |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC07-GAP-01` (P1 — Decrementing `Timer.periodic` exam clock drifts in background/throttled states):**
   - **Evidence:** `test_session_controller.dart:359-379` (`remainingSeconds - 1` per tick); `ctg_controller.dart:424`. Timers are cancelled in `dispose()` (`:177-180`, `:756-759`) but do not account for background elapsed wall time.
   - **Required fix:** Step 1 (§D.3).

2. **`ARC07-GAP-02` (P1 — Plaintext student password copied to system clipboard without auto-clear):**
   - **Evidence:** `child_profile_create_page.dart:503-513` (`_shareCredentials` copies `Username` + `Password`) and `:492-501` (password copy) with no auto-clear; direct `Clipboard.setData` also at `schedule_success_page.dart:148` and `test_status_detail_sheet.dart:239`.
   - **Required fix:** Step 3 (§D.5).

3. **`ARC07-GAP-03` (P2 — `LogSanitizer` omits signature, ID-token, OTP-code & API-key fields):**
   - **Evidence:** `log_sanitizer.dart:6-17` `_sensitiveKeys` lacks `signature`, `razorpay_signature`, `id_token`, `code`, `api_key`, `key_secret`.
   - **Required fix:** Step 4.

4. **`ARC07-GAP-04` (P1 — `AiProcessingController` stale-cache short-circuit & `401` 5-minute polling):**
   - **Evidence:** `ai_processing_controller.dart:113-127` returns cached report without server revalidation; `:172, 239, 246-249` treats `401` as retryable until the 5-minute timeout; `analytics_providers.dart:58-60` triggers `startProcessing` in the provider body (`ARC03-GAP-03`).
   - **Required fix:** Step 2.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Use **passive network detection** (Dio `connectionError`/timeout) for MVP offline banners rather than adding `connectivity_plus` — connectivity APIs report interface state, not actual FastAPI reachability.
- **Recommendation:** Inject `DateTime Function() now` and `Future<void> Function(Duration) delay` into clock/poller services (matching the existing `delayFn` pattern in `AiProcessingController:79`) so all timing tests run in milliseconds.
- **Assumption:** Push notifications (`firebase_messaging`), TTS, local notifications, and third-party crash SDKs remain **opt-in pending owner approval** — the service interfaces allow adding them later without refactoring controllers.
