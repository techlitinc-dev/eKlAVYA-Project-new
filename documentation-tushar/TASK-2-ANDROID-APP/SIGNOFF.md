# Task 2 — Android Application (`eKlAVYA`) Release Sign-off (`SIGNOFF.md`)

**Date:** 2026-12-21  
**Workstream:** Task 2 — Android Application (`Android_App/`)  
**Flutter / Dart:** Flutter `3.50.3` / Dart `3.14.3`  
**Phase Spec:** [PHASE_15_TESTING_RELEASE_SIGNOFF.MD](PHASE_15_TESTING_RELEASE_SIGNOFF.MD)

---

## 1. Automated Gate & Release Summary

| Gate | Command / Artifact | Result |
|---|---|---|
| **Static Analysis** | `cd Android_App && flutter analyze` | `No issues found!` |
| **Unit & Widget Suite** | `cd Android_App && flutter test --concurrency=4 --coverage` | `+710` passed, `0` failures, `0` timeouts (`71.8%` line coverage — `19318/26891` lines; see [coverage-summary.md](../../artifacts/qa/flutter-coverage/coverage-summary.md)) |
| **Mocked Integration Journey** | `test/integration_journey_test.dart` & `integration_test/app_flow_test.dart` | Headless `+1` passed; real-backend suite `integration_test/real_backend_flow_test.dart` gated on `EKLAVYA_BASE_URL` |
| **Device Matrix Verification** | [android-matrix.md](../../artifacts/qa/android-matrix.md) & `test/device_matrix_verification_test.dart` | `+17` headless/CBT/WCAG AA tests passed across `360x640`, `393x852`, `412x915` (on-device screenshots pending physical/AVD connection) |
| **Signed Release APK & AAB** | `flutter build apk --release` & `flutter build appbundle --release` (`https://app.eklavya.in`, `rzp_live_eklavya_prod`) | `app-release.apk` (`68.0MB`), `app-release.aab` (`65.5MB`), `+14` negative-config guard tests passed |

---

## 2. Design-Fidelity Diff (Web Light Lavender vs. Android App)

### 2.1 Token-Level Verification Checklist
Verified against `Android_App/lib/core/design_system/tokens/` (`94.9%` line coverage in `core/design_system`):

- **Canvas Gradient (`colors.dart`):** `#FAF8FF` (`glassBgGradientStart`) → `#F8F5FF` (`glassBgGradientMid`) → `#F1EAFF` (`glassBgGradientEnd`), rendered via `GlassPageBackground` / `GlassBackground`.
- **Glass Surfaces (`colors.dart` & `glass_surface.dart`):** `glassSurface` (`#9EFFFFFF`, White @ 62%), `glassSurfaceStrong` (`#D6FFFFFF`, White @ 84%), `glassBorder` (`#42A78BFA`, `#A78BFA` @ 26%), `glassHighlight` (`#F2FFFFFF`, White @ 95%), opaque fallback `glassFallbackSolid` (`#FBF9FF`).
- **Token Colors (`colors.dart`):**
  - Brand: `primary` (`#A78BFA`), `primaryMid` (`#8B5CF6`), `primaryStrong` (`#6D45C6`), `primaryDeep` (`#5732A8`), `secondary` (`#7C3AED`), `accentOrchid` (`#D946EF`), `softPink` (`#EADFFF`).
  - Text: `textPrimary` (`#30204F`), `textSecondary` (`#6B5B85`), `textMuted` (`#807394`).
  - Semantic: `success` (`#059669`) / `emeraldBg` (`#ECFDF5`) / `emeraldText` (`#047857`), `warning` (`#B45309`) / `amberBg` (`#FFFBEB`), `error` (`#E11D48`) / `dangerText` (`#BE123C`) / `roseBg` (`#FFF1F2`).
- **Typography Scale (`typography.dart`):** `Inter` (`['Roboto', 'sans-serif']` offline-safe fallback) — `display` (`32/40/700`), `h1` (`28/36/700`), `h2` (`22/30/600`), `h3` (`18/26/600`), `body` (`16/24/400`), `bodySmall` (`14/20/400`), `caption` (`12/16/500`).
- **Radius & Shadows (`shapes.dart`, `elevation.dart`):** Radii `s=8.0`, `m=16.0`, `l=24.0`, `xl=32.0`, `chip=999.0`; Blur `8.0/16.0/24.0`; Shadows `sm` (`0 2 8 -2`), `md` (`0 6 20 -6`), `lg` (`0 14 36 -12`), `xl` (`0 22 48 -16`), `glowPurple` (`0 6 22 -5`).

### 2.2 Surface-by-Surface Design Diff & Screenshot References

| Surface | Web Reference Screenshot | Android Implementation | Parity Notes |
|---|---|---|---|
| **Welcome** | [light_lavender_01_landing.png](../../artifacts/qa/screenshots/light_lavender_01_landing.png) | `features/parent/presentation/pages/welcome_page.dart` | Lavender gradient canvas, `textGradientLavender` hero, role entry cards |
| **Parent Login** | [light_lavender_10_mobile_login.png](../../artifacts/qa/screenshots/light_lavender_10_mobile_login.png) | `features/parent/presentation/pages/parent_login_page.dart` | Frosted `GlassSurface` form card, `ctaGradient` primary CTA |
| **Parent Dashboard** | [light_lavender_11_mobile_parent_dashboard.png](../../artifacts/qa/screenshots/light_lavender_11_mobile_parent_dashboard.png) | `features/parent/presentation/pages/parent_dashboard_page.dart` | Multi-child switcher, 7-day consistency, AI summary & attention flags |
| **Child Dashboard** | [light_lavender_12_mobile_student_dashboard.png](../../artifacts/qa/screenshots/light_lavender_12_mobile_student_dashboard.png) | `features/dashboard/presentation/pages/child_dashboard_page.dart` | Exam countdown, Daily Dose, heatmap, Weekly League, score prediction |
| **CBT Runner** | — *(native fullscreen)* | `features/child/presentation/pages/child_test_runner_page.dart` & `features/custom_test/presentation/pages/custom_test_runner_page.dart` | 5-state NTA `CbtPaletteGrid`, NAT keypad, portrait sheet & landscape rail |
| **Mentor Chat** | [light_lavender_05_student_mentor.png](../../artifacts/qa/screenshots/light_lavender_05_student_mentor.png) | `features/mentor/presentation/pages/hermes_mentor_page.dart` | Socratic bubbles, LaTeX math, 11-language selector, Concept Wall & OCR |
| **PYQ Workspace** | — | `features/pyq/presentation/pages/pyq_bank_page.dart` & `practice_workspace.dart` | Hierarchical filters, immediate MCQ/NAT check, NCERT tab, bookmarking |
| **Results** | — | `features/analytics/presentation/pages/child_results_page.dart` & `parent_results_page.dart` | Weak-topics breakdown, accuracy charts, AI insights |
| **Billing** | [04_mobile_student_subscription.png](../../artifacts/qa/screenshots/04_mobile_student_subscription.png) & [06_parent_subscription.png](../../artifacts/qa/screenshots/06_parent_subscription.png) | `features/payment/presentation/pages/parent_billing_page.dart` & `student_subscription_sheet.dart` | Plan cards, Razorpay native checkout, read-only student entitlements |

> *Note:* Web reference screenshots are archived in `artifacts/qa/screenshots/`. Android on-device visual screenshots await an attached physical device or AVD (see [android-matrix.md](../../artifacts/qa/android-matrix.md)).

---

## 3. Feature-Parity Matrix Closure (60 / 60 Features)

Every Phase-01 parity row from [parity-matrix.md](analysis/parity-matrix.md) is accounted for (**57 `implemented` + 3 `blocked-by-backend` = 60/60; 0 uncovered**):

| feature_id | Phase | App Route / Module | Closure Status | Reference |
|---|---|---|---|---|
| `PUB-LANDING` | Phase 04 | `AppRoutes.parentWelcome` (`features/parent`) | `implemented` | — |
| `PUB-PARENT-REG` | Phase 04 | `AppRoutes.parentRegister` (`features/parent`) | `implemented` | — |
| `PUB-VERIFY-EMAIL` | Phase 04 | `AppRoutes.parentVerifyEmail` (`features/parent`) | `implemented` | `GAP-006` / `GAP-022` |
| `PUB-VERIFY-PHONE` | Phase 04 | `AppRoutes.parentVerifyPhone` (`features/parent`) | `implemented` | `GAP-022` |
| `PUB-PARENT-LOGIN` | Phase 04 | `AppRoutes.parentLogin` (`features/parent`) | `implemented` | — |
| `PUB-FORGOT-PW` | Phase 04 | `AppRoutes.parentForgotPassword` (`features/parent`) | `implemented` | — |
| `PUB-CHILD-LOGIN` | Phase 05 | `AppRoutes.childLogin` (`features/auth`) | `implemented` | — |
| `ONB-PREFS` | Phase 04 | `AppRoutes.onboardingPreferences` (`features/onboarding`) | `implemented` | — |
| `ONB-CHILD` | Phase 05 | `AppRoutes.parentChildProfileCreateWithNext` (`features/child`) | `implemented` | `GAP-030` |
| `ONB-EXAM` | Phase 04 | `AppRoutes.onboardingExamSelect` (`features/onboarding`) | `implemented` | `GAP-001` |
| `STU-DASH-CORE` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | `GAP-029` |
| `STU-DASH-WALL` | Phase 06 | `AppRoutes.childDashboard` → `AppRoutes.childMentor` | `implemented` | — |
| `STU-DASH-DOSE` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | — |
| `STU-DASH-HEATMAP` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | `GAP-014` |
| `STU-DASH-LEAGUE` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | — |
| `STU-DASH-PRED` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | — |
| `STU-DASH-LINKS` | Phase 06 | `AppRoutes.childDashboard` (`features/dashboard`) | `implemented` | — |
| `STU-MEN-CHAT` | Phase 09 | `AppRoutes.childMentor` (`features/mentor`) | `implemented` | `GAP-017` / `GAP-049` |
| `STU-MEN-LANG` | Phase 09 | `AppRoutes.childMentor` (`features/mentor`) | `implemented` | — |
| `STU-MEN-WALL` | Phase 09 | `AppRoutes.childMentor` (`features/mentor`) | `implemented` | — |
| `STU-MEN-SSE` | Phase 09 | `AppRoutes.childMentor` / `AppRoutes.childAiHub` | `implemented` | `GAP-018` (buffered SSE handled) |
| `STU-MEN-OCR` | Phase 09 | `AppRoutes.childMentor` / `AppRoutes.childAiHub` | `implemented` | `GAP-037` |
| `STU-PYQ-BANK` | Phase 10 | `AppRoutes.childPyq` (`features/pyq`) | `implemented` | — |
| `STU-PYQ-PRAC` | Phase 10 | `AppRoutes.childPyq` (`features/pyq`) | `implemented` | — |
| `STU-PYQ-BOOKMARK` | Phase 10 | `AppRoutes.childPyq` (`features/pyq` + `features/revision`) | `implemented` | — |
| `STU-PYQ-REPORT` | Phase 10 | `AppRoutes.childPyq` (`features/pyq`) | `implemented` | — |
| `STU-PYQ-NCERT` | Phase 10 | `AppRoutes.childPyq` (`features/pyq`) | `implemented` | — |
| `STU-TEST-ASSIGNED` | Phase 06 | `AppRoutes.childTestList` (`features/child`) | `implemented` | `GAP-012` |
| `STU-TEST-DIAG-CBT` | Phase 06 | `AppRoutes.childTestRunner` (`features/child` + `test_engine`) | `implemented` | — |
| `STU-TEST-CTG` | Phase 11 | `AppRoutes.childCtgStep1` → `AppRoutes.childCtgStep2` | `implemented` | `GAP-009` |
| `STU-TEST-CUSTOM-CBT` | Phase 11 | `AppRoutes.childCustomRunner` → `AppRoutes.childCustomReport` | `implemented` | — |
| `STU-TEST-HW` | Phase 11 | `AppRoutes.childHomeworkJoin` (`features/custom_test`) | `implemented` | — |
| `STU-RES-POLL` | Phase 07 | `AppRoutes.childAiProcessing` (`features/analytics`) | `implemented` | — |
| `STU-RES-DETAIL` | Phase 07 | `AppRoutes.childResultsList` / `AppRoutes.childResultsDetail` | `implemented` | `GAP-020` / `GAP-021` |
| `STU-SCH-VIEW` | Phase 08 | `AppRoutes.childSchedule` (`features/schedule`) | `implemented` | `GAP-043` |
| `STU-SCH-DAY` | Phase 08 | `AppRoutes.dayDetail` (`features/schedule`) | `implemented` | `GAP-033` |
| `STU-REV-DUE` | Phase 12 | `AppRoutes.childRevision` (`features/revision`) | `implemented` | — |
| `STU-REV-RFC` | Phase 12 | `AppRoutes.childRevision` (`features/revision`) | `implemented` | `GAP-016` |
| `STU-REV-NOTEBOOK` | Phase 12 | `AppRoutes.childRevisionNotebook` (`features/revision`) | `implemented` | — |
| `STU-REV-ERRBOOK` | Phase 12 | `AppRoutes.childRevision` (`features/revision` + `ai_hub`) | `implemented` | `GAP-019` |
| `STU-TOOL-RANK` | Phase 12 | `AppRoutes.childTools` / `AppRoutes.childAiHub` | `implemented` | — |
| `STU-TOOL-CUTOFF` | Phase 12 | `AppRoutes.childTools` / `AppRoutes.childAiHub` | `implemented` | — |
| `STU-TOOL-OMR` | Phase 12 | `AppRoutes.childTools` (`features/tools`) | `blocked-by-backend` | `POST /api/ai-hub/omr/evaluate` unmounted (`sathee_ai_router.py`) |
| `STU-SUB` | Phase 13 | `StudentSubscriptionSheet` (`features/payment`) | `implemented` | `GAP-040` |
| `PAR-DASH-OVW` | Phase 05 / 07 | `AppRoutes.parentDashboard` (`features/parent`) | `implemented` | `GAP-033` |
| `PAR-DASH-DAILY` | Phase 05 | `AppRoutes.parentDashboard` (`features/parent`) | `implemented` | — |
| `PAR-REPORTS` | Phase 07 | `AppRoutes.parentReports` (`features/parent`) | `implemented` | — |
| `PAR-GOALS` | Phase 05 / 07 | `AppRoutes.parentGoals`, `AppRoutes.parentSettings` | `blocked-by-backend` (Push toggle; Goal/Email/SMS `implemented`) | `GAP-051` |
| `PAR-SCHED-TEST` | Phase 08 | `AppRoutes.parentScheduleTest`, `AppRoutes.parentScheduledTracker` | `implemented` | — |
| `PAR-EXAM-PREFS` | Phase 04 / 05 | `AppRoutes.onboardingExamSelect` / `AppRoutes.parentChildProfile` | `implemented` | `GAP-001` |
| `PAR-ASSIGN-VIEW` | Phase 11 | `AppRoutes.parentAssignments`, `AppRoutes.parentClassroomAnalytics` | `implemented` | — |
| `PAR-ASSIGN-CREATE` | Phase 11 | `AppRoutes.parentHomeworkBuilder` (`features/parent`) | `blocked-by-backend` | `GAP-015` (SuperAdmin-only `403`) |
| `PAR-BILLING` | Phase 13 | `AppRoutes.parentBilling`, `AppRoutes.parentSubscription` | `implemented` | `GAP-010` / `GAP-039` |
| `PAR-CHILD-MGMT` | Phase 05 | `AppRoutes.parentChildren` / `Create` / `Edit` / `Profile` | `implemented` | `GAP-006` / `GAP-030` |
| `PAR-RESULTS` | Phase 07 | `AppRoutes.parentResults`, `AppRoutes.parentResultsDetail` | `implemented` | — |
| `PAR-SCH-GEN` | Phase 08 | `AppRoutes.scheduleGenerate` (`features/schedule`) | `implemented` | `GAP-038` |
| `PAR-SCH-VIEW` | Phase 08 | `AppRoutes.parentSchedule` (`features/schedule`) | `implemented` | — |
| `PAR-SCH-HIST` | Phase 08 | `AppRoutes.scheduleHistory` (`features/schedule`) | `implemented` | — |
| `PAR-SCH-DAY` | Phase 08 | `AppRoutes.dayDetail` (`features/schedule`) | `implemented` | `GAP-033` |
| `PAR-LOGOUT` | Phase 05 | `AppRoutes.parentSettings` → `AppRoutes.parentWelcome` | `implemented` | `GAP-005` |

---

## 4. Known-Issue Honesty Register

Every backend-blocked or degraded capability is surfaced honestly in-app and never silently faked:

1. **Parent Assignment Creation (`GAP-015` — `PAR-ASSIGN-CREATE`):** `POST /api/assignment/teacher/create` is restricted to `superadmin` (`403`). `homework_builder_page.dart` displays an explicit administrator-only notice while `parent_assignments` supports join-code lookup (`PAR-ASSIGN-VIEW`).
2. **Physical OMR Grader (`STU-TOOL-OMR`):** `POST /api/ai-hub/omr/evaluate` is unmounted in `Backend/routers/sathee_ai_router.py`. Tools surface displays an honest unavailable state.
3. **Push Notifications (`GAP-051` — `PAR-GOALS`):** `parent_settings_page.dart` disables the push-notification toggle with an explicit platform-unavailable notice until FCM delivery is wired.
4. **Student Credential Reset (`F009`):** No student self-service password reset endpoint exists; student login directs credential issues to the linked parent / administrator flow.
5. **Degraded AI & Fallback Honesty (`GAP-017`, `GAP-018`, `GAP-038`, `GAP-049`):** `AiFallbackBadge` surfaces degraded/mocked AI responses; SSE parser handles buffered chunks and HTTP-200 error events; `schedule_generate_controller.dart` refuses to fake a schedule when the AI planner is unconfigured (`GAP-038`).
6. **Payment & Auth Guardrails (`GAP-010`, `GAP-039`, `GAP-006`, `GAP-022`):** `AppConfig` and `RazorpayGatewayImpl` refuse demo keys or `http://` URLs in release builds; `link_child_page.dart` never exposes or fabricates server-side OTPs (`GAP-006`).
7. **On-Device Android QA Pending:** Automated widget, unit, coverage, and release APK/AAB builds are verified; physical/AVD Android screenshots & `adb am kill` runs remain pending an attached device/emulator ([android-matrix.md](../../artifacts/qa/android-matrix.md)).
