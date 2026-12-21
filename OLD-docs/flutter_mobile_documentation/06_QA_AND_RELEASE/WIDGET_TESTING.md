# QA-03 — Widget & Component Testing Specification (Flutter & React Web)

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-03` |
| **Module Name** | Widget & Component Testing Standard: Screen State Rendering, User Interaction, Semantics, Responsive Overflow, Keyboard Insets & Light Lavender Goldens |
| **Persona** | **QA & Release (Shared)** — Flutter (`flutter_test` `testWidgets` + goldens) and React Web (Vitest + React Testing Library) across Student, Parent, SuperAdmin & Auth |
| **Priority** | **P1** (**goldens pin dark `#0B1026` and cover only 2 components; 0 SuperAdmin & 0 real Web DOM component tests; pre-fix bug assertions still in suite** `QA03-GAP-01`; **119 `pumpAndSettle()` calls risk hanging on infinite animations; manual semantics-handle disposal** `QA03-GAP-02`; **missing IME-inset, 2.0× text-scale & partial-failure widget tests** `QA03-GAP-03`) |
| **Dependencies** | `QA-01` (`TESTING_STRATEGY.md` Tier 1), `QA-02` (`UNIT_TESTING.md`), `SHR-04` (`ERROR_HANDLING.md`), `SHR-10` (`THEME_AND_DESIGN_SYSTEM.md`), `SHR-11` (`COMMON_WIDGETS.md`), `ARC-03` (`STATE_MANAGEMENT.md`), `ARC-04` (`ROUTING_AND_NAVIGATION.md`), `ARC-08` (`RESPONSIVE_DESIGN.md`) |
| **Current implementation status** | **Partially implemented (Flutter) / Not implemented for real DOM (Web).** Flutter has **114 `testWidgets` across 28 files** with good semantics/touch-target patterns, **but only 2 goldens** (one hardcoding `#0B1026`), **119 `pumpAndSettle()` calls**, toy orientation/shell tests, pre-fix bug assertions (`parent_pages_test.dart:347-358`, `payment_test.dart:175-184`), and 0 SuperAdmin widget tests. Web has **no** Vitest/React Testing Library/jsdom — only SSR `renderToString` and `readFileSync` checks (`ADM22-GAP-01`) |
| **Source files analysed** | `Android_App/test/core/{accessibility_semantics_test.dart, design_system/{golden_test,components_test,theme_test,catalog_test,glass_surface_test}.dart}`, `Android_App/test/features/child/{child_shell_test,test_taking_pages_test,child_dashboard_page_test}.dart`, `Android_App/test/features/parent/{parent_pages_test,schedule_test_page_test}.dart`, `Android_App/test/features/payment/payment_test.dart`, `Android_App/test/helpers/fake_secure_storage.dart`, `Frontend_Website/package.json`, `Frontend_Website/test/*.mjs`, `Frontend_Website/vite.config.ts` |

---

## B. Module Purpose & Widget-Test Scope

- **Definition:** A **widget/component test** mounts one widget, dialog, shell, or screen in a headless Flutter/Web test renderer with fake repositories/providers, simulates taps, text entry, scrolling, back/escape, rotation, keyboard insets, and text scaling, and asserts rendered output, callbacks, semantics, and visual goldens.
- **What widget tests prove (and what they don't):**
  - **Prove:** Correct loading/empty/error/data/partial-failure rendering, form validation messages, button disabled/loading states, navigation callbacks, ≥48dp targets, semantics labels, zero layout overflow at target sizes, and Light Lavender visual consistency.
  - **Do NOT prove:** Real FastAPI/Firestore persistence, real Chrome layout/compositing, native Razorpay sheets, or OS permissions — those belong to Tiers 2–4 (`QA-01`, `STU-24`, `PAR-20`, `ADM-22`).
- **Determinism rules:** Offline only (`flutter_test_config.dart` HTTP deny / MSW or fetch mock on Web); fake repositories/Dio; injected clocks; reduced-motion enabled by default for non-animation tests.

---

## C. Existing Widget-Test Audit (Source-Verified)

### C.1 Flutter (`Android_App/test/`)

| Area | Verified State | Confirmed Issue |
|---|---|---|
| **Volume & coverage** | **114 `testWidgets`** across 28 files (`components_test.dart` 17, `parent_pages_test.dart` 12, `schedule_pages_test.dart` 11, `analytics_widgets_test.dart` 10, `test_taking_pages_test.dart` 8) | **0** SuperAdmin widget tests (`ADM22-GAP-03`); no Student Subscription/Settings/Reminders/Help widget tests |
| **Semantics & touch targets** | `accessibility_semantics_test.dart:8-62` & `components_test.dart:26-90` verify `SemanticsAction.tap`, disabled non-tappability, and `≥ EklavyaSpacing.minTouchTarget` (48dp) | `accessibility_semantics_test.dart:10, 35, 40, 61` calls `handle.dispose()` manually at the end instead of `addTearDown(handle.dispose)` — a failed assertion leaks semantics and breaks later tests (`QA03-GAP-02`) |
| **Responsive / orientation** | `:64-92` flips `tester.view.physicalSize` `375×812` ↔ `812×375` with `addTearDown(tester.view.reset)` | Tests two buttons in a `SingleChildScrollView`, **not** real dashboards/tables/runners; zero width-breakpoint tests (`ARC08-GAP-01`) |
| **Shell & router widgets** | `child_shell_test.dart:71-178` taps bottom-nav destinations | Builds a test-local **stateless `ShellRoute`** (`:77`), pinning the state-loss bug (`ARC04-GAP-01`) instead of testing `StatefulShellRoute.indexedStack` via `appRouterProvider` |
| **Animation settling** | **119 `pumpAndSettle()`** calls across 23 files | `SkeletonLoader` shimmer, indeterminate `GlassProgress`, and decorative orbs animate indefinitely → `pumpAndSettle()` times out unless reduced-motion or bounded pumps are used (`QA03-GAP-02`) |
| **Golden tests** | Only **2** `matchesGoldenFile` (`golden_test.dart:17-88`): `glass_surface_gradient.png`, `result_card_fallback.png` | `golden_test.dart:68` hardcodes **`Color(0xFF0B1026)` dark navy** (`SHR10-GAP-01`); 8 failure diff PNGs committed in `test/core/design_system/failures/` (`ARC01-GAP-04`) |
| **Pinned pre-fix bugs** | `parent_pages_test.dart:347-358` asserts `"Password Reset Not Available"` stub; `payment_test.dart:175-184` asserts `"demo"` checkout suffix (`PAR20-GAP-03`) | Tests **must be updated in the same PR** as the feature fixes — never keep tests green by preserving broken UX |

### C.2 React Web (`Frontend_Website/`)

- **Zero real DOM component tests (`QA03-GAP-01`):** `package.json` has no Vitest, React Testing Library, or jsdom/happy-dom. `superadmin.test.mjs:177-209` uses `renderToString` (SSR), where `useEffect` never runs — so loading → data/error transitions, focus traps, tab↔URL sync, and `401` refresh are untested (`ADM22-GAP-01`, `PAR20-GAP-01`).

---

## D. Widget-Test Harness Specification

### D.1 Standard Flutter Harnesses (`test/helpers/`)

1. **`pumpGlassWidget(tester, widget, {size, textScale, reducedMotion = true, blurEnabled = true})`:**
   - Wraps `widget` in `MaterialApp(theme: <Light Lavender ThemeData + EklavyaThemeExtension>, home: GlassBackground(child: SafeArea(child: widget)))`.
   - Sets `GlassCapabilities.overrideReducedMotion = true` and `overrideBlurEnabled = blurEnabled` by default, resetting both in `addTearDown`.
   - Sets `tester.view.physicalSize = size`, `devicePixelRatio = 1.0`, `platformDispatcher.textScaleFactorTestValue = textScale`, with `addTearDown(tester.view.reset)`.
2. **`pumpWithRoleRouter(tester, {required AppRole role, required String initialLocation, required Map<Type, Object> overrides, SharedPreferences? prefs})`:**
   - Builds a real `ProviderScope` overriding `sharedPreferencesProvider`, `secureStorageProvider` (`FakeSecureStorage` pre-populated with a valid non-expired session for `role`), repository providers, and `FakeDioAdapter`.
   - Mounts `MaterialApp.router(routerConfig: appRouterProvider.read(...))` (the **real** `GoRouter` with `StatefulShellRoute`s, guards, and `errorBuilder`, `ARC-04`).
   - Enables `tester.ensureSemantics()` with `addTearDown(handle.dispose)`.
3. **Bounded `pumpUntilFound(tester, finder, {maxPumps = 20, step = const Duration(milliseconds: 100)})`:**
   - Replaces `pumpAndSettle()` on screens with shimmer/orbs/indeterminate progress: pumps fixed steps until `finder` is present (failing with a clear message if not found within `maxPumps`), never hanging on infinite animations (`QA03-GAP-02`).
   - Reserve `pumpAndSettle()` **only** for finite transitions when `overrideReducedMotion = false` in dedicated animation tests.

### D.2 Web Component Harness (Vitest + React Testing Library — Owner Approval Required)

- Render with real `MemoryRouter` (initialEntries `[route]`), `AuthContext` test provider (or real `AuthProvider` with seeded `sessionStorage`/`localStorage`), and mocked `api`/`apiFetch` module (`vi.mock`).
- Assert **post-effect** states with `await screen.findByRole(...)` / `findByText(...)` — never SSR `renderToString` (`ADM-22` Step 2).

---

## E. Mandatory Widget-Test Matrix

### E.1 Shared Primitives (`SHR-11` — every widget)

| Widget | Required Widget Tests |
|---|---|
| `GlassButton` / `GlassIconButton` | Enabled tap fires once; `loading` shows spinner + `aria-busy`/live region + blocks double-tap; `disabled` blocks tap & has no tap semantics; ≥48×48dp; white label on gradient (`SHR10-T02`); required `semanticsLabel` on icon-only |
| `GlassTextField` / `OtpInputRow` | Label↔input association; error/helper text rendered; obscure toggle updates `aria-label` ("Show"/"Hide password"); OTP auto-advance + paste + resend cooldown; `viewInsets` keeps focused field visible (`ARC08-T05`) |
| `GlassDialog` / `ConfirmDialog` / `GlassBottomSheet` | Focus trapped inside; Escape/back dismisses unless `preventScrimClose`/loading; type-to-confirm & checkbox gate confirm; `409`/`503` keeps dialog open with inline error (`SHR04-T10`); `child`-only content works (`SHR11-GAP-03`) |
| `GlassProgress` / `ResultCard` / `ScheduleCard` / `AnalysisCard` | `0.0`/`0.5`/`1.0`/`null` render `0%`/`50%`/`100%`/indeterminate; normalized `75%` never asserts (`SHR11-T01`); `null` optional metrics render `—`, never `0` |
| `StatusPill` | Icon + text for all statuses (never color alone); unknown status renders neutral pill without crash (`ARC05-T05`); 1.3× clamped text scale |
| `ResponsiveDataTable` / `FilterBar` | `<768dp` stacked cards with zero horizontal overflow; `≥768dp` sortable/paginated table; filter select/reset callbacks; loading skeleton rows; empty state (`SHR11-T05`/`06`) |
| `ErrorState` / `EmptyState` / `PermissionDeniedState` / `UpgradePromptCard` / `OfflineBanner` | `liveRegion`/`role="alert"` announced; Retry/CTA/Back callbacks fire; offline banner shows `cachedAt` timestamp (`ARC06-T03`) |

### E.2 Screen State Transitions (Every Async Screen — `SHR-04`)

For **every** Student, Parent, and SuperAdmin screen, write the 6-state widget test:

1. **Initial loading** → `SkeletonLoader` (no flash of empty/error or hardcoded stats).
2. **Success with data** → real DTO fields rendered; no `0` placeholders for missing optional data.
3. **Success empty (`200 []` / optional `404`)** → `EmptyState` with contextual CTA (e.g., "Generate Schedule", `PAR12-GAP-03`).
4. **Retryable failure (`503` / offline)** → `ErrorState` + Retry; tapping Retry re-calls repository and recovers to data.
5. **Partial-section failure (Dashboards/Reports)** → failed card shows its own error/retry while healthy cards keep real data (`ADM02-GAP-02`, `PAR15-GAP-05`).
6. **Auth/role/premium failure** → `401` redirects to role login; `403` role → `PermissionDeniedState`/role home; `403` Premium → `UpgradePromptCard` (no blind retry loop).

### E.3 Persona & Responsive Coverage Priorities

| Persona | Priority Screens for Widget Tests | Key Interactions & Edge Cases |
|---|---|---|
| **Auth & Shared** | Login (Parent/Student/SuperAdmin), Register, Forgot/Reset, OTP Verify, Onboarding wizard | Uniform `401` error; prod reset inputs always visible (`PAR16-GAP-01`); Push switch disabled & default `false` (`SHR05-T03`); `?redirect=` round-trip (`ARC04-T03`) |
| **Student** | Dashboard, Tests Hub, Instructions, **Test Runner**, Submission Status, Results & Analytics, Hermes Mentor + Quiz, Snap & Solve/AI Hub, PYQ Bank, Revision Hub/Notebooks, Study Schedule, Tools/Rank, **Subscription & Plans**, Profile/Settings | Palette open/select/flag; wall-clock timer expiry → single auto-submit (`ARC07-T03`); `PopScope` leave confirmation; `0.75` vs `75` progress; `DEV MOCK` pill (`SHR09-T03`); SSE error card (never blank bubble `SHR04-T01`); Razorpay `key_id` passed (`SHR07-T11`) |
| **Parent** | Dashboard (multi-child), Child Create/Link/Edit, Child Overview, Test Results, **`Weekly Report & Daily Parent Briefings`**, Goals, Schedule Test & Tracker, Study Schedule Viewer, Homework & Codes, **Subscription & Plans + Payment History**, Settings, Reminders | Rapid 5-toggle flips persist final state (`SHR05-T02`); child A↔B switch never leaks briefings/results (`PAR20-CHLD-04`); student-owned Premium unlocks (`PAR14-GAP-04`); Voice Briefing play/pause/stop states |
| **SuperAdmin** | All **14** routes (`ADM-19`) + Login + in-shell 404 | Single nav bar (`ADM19-GAP-01`); Firestore outage cards (never `0` KPIs `ADM02-GAP-02`); user search/page >50 + confirm dialog (no `prompt()` `ADM03-GAP-07`); plan price-edit in-flight warning; draft question preserved; `409` config/report conflict; audit filter/export; false "Demo Data Environment" banner absent (`ADM16-GAP-03`) |
| **Responsive & Localization** | Representative screen per shell + tables + auth + runner at `360×800`, `390×844`, `768×1024`, `1024×768`, `1440×900` | `tester.takeException()` is `null` (zero `RenderFlex` overflow); rotation preserves state; text scale `1.0`/`1.3`/`2.0`; Hindi (`hi`) & Marathi (`mr`) labels wrap without clipping (`ARC-08` §G.5) |

---

## F. Golden & Visual Regression Rules

1. **Light Lavender masters only (`QA03-GAP-01`):** Remove hardcoded `Color(0xFF0B1026)` in `golden_test.dart:68`; regenerate masters on `#F8F5FF` canvas with frosted white glass and deep-purple text (`SHR-10`).
2. **Required golden set:**
   - **Primitives:** `GlassButton` (primary/secondary/ghost/danger × enabled/disabled/loading), `GlassTextField` (default/focus/error), `GlassCard` (blur vs. opaque fallback), `StatusPill` (all statuses), `GlassDialog`, `ResponsiveDataTable` (card mode vs. table mode).
   - **Screens (`390×844` & `768×1024`):** Auth login/register, Student Dashboard, Test Runner, Results, Parent Dashboard, `Weekly Report & Daily Parent Briefings` (Free Upgrade vs. Premium), Subscription & Plans, SuperAdmin Dashboard, Admin Users, Admin Payments.
3. **Determinism:** `devicePixelRatio = 1.0`, bundled/test fonts (no network font fetch), fixed clock/locale, `overrideReducedMotion = true`, and both `blurEnabled = true` and `false` variants for glass surfaces.
4. **Update & hygiene workflow:** Update goldens only via explicit `flutter test --update-goldens` in a dedicated visual PR with before/after screenshots reviewed by the owner; **never** auto-accept goldens in CI. Add `**/test/**/failures/` to `.gitignore` and remove committed diff PNGs (`ARC01-GAP-04`).
5. **Web visual checks:** Capture Chrome screenshots at `390×844`, `768×1024`, `1440×900` via the existing CDP script (`QA-01` §H.5) and attach to `artifacts/qa/screenshots/` for review.

---

## G. Accessibility & Semantics Widget Tests

- **Handle safety:** Always `final handle = tester.ensureSemantics(); addTearDown(handle.dispose);` (`QA03-GAP-02`).
- **Required assertions:**
  - Interactive widgets expose `SemanticsAction.tap` when enabled and **omit** it when disabled/loading (`accessibility_semantics_test.dart:29-31, 59-60`).
  - `ErrorState` has `Semantics(liveRegion: true)` / `role="alert"`; loading buttons announce `"Loading"`.
  - Icon-only buttons have non-empty labels (`SHR11-GAP-03`); text fields expose label + error semantics.
  - Dialogs trap focus and restore focus to the invoking control on close (`SHR11-T10`).
  - Chrome text respects `withClampedTextScaling(maxScaleFactor: 1.3)` while body text scales to `2.0×` (`ARC08-T06`).

---

## H. Flutter & Web Implementation Specification (No Code at This Stage)

1. **Build the shared Flutter harnesses (`test/helpers/`):**
   - Implement `pumpGlassWidget`, `pumpWithRoleRouter`, and bounded `pumpUntilFound` per §D.1; update `fake_secure_storage.dart` helpers to seed role sessions (`student`, `parent`, `superadmin`).
   - Replace `pumpAndSettle()` with `pumpUntilFound` (or `pump` + `overrideReducedMotion = true`) on all screens containing `SkeletonLoader`, indeterminate `GlassProgress`, or `FloatingOrbs` (`QA03-GAP-02`).
2. **Fix golden & semantics hygiene (`QA03-GAP-01`/`02`):**
   - Remove `Color(0xFF0B1026)` from `golden_test.dart:68` (use `EklavyaColors.glassBgGradientMid`); regenerate Light Lavender masters; expand goldens per §F.2; gitignore `test/**/failures/` (`ARC01-GAP-04`).
   - Convert all manual `handle.dispose()` calls in `accessibility_semantics_test.dart` to `addTearDown(handle.dispose)`.
3. **Replace toy shell/orientation tests & pre-fix assertions (`QA03-GAP-01`/`02`):**
   - Migrate `child_shell_test.dart` to `student_shell_test.dart` using `pumpWithRoleRouter` with `StatefulShellRoute.indexedStack`, asserting scroll/filter preservation across tab switches (`ARC04-T04`).
   - Replace the two-button orientation test with real Dashboard, DataTable, Auth, and TestRunner rotation tests (`ARC08-T03`).
   - Update `parent_pages_test.dart:347-358` and `payment_test.dart:175-184` in the same PRs as `PAR16-GAP-02` and `PAR14-GAP-01` fixes so they assert real behavior.
4. **Add SuperAdmin & missing Student/Parent widget suites (`QA03-GAP-01`):**
   - Create `Android_App/test/features/superadmin/` covering all 14 admin screens' 6-state matrix (§E.2) + confirmation dialogs + RBAC redirects (`ADM-22` Step 3).
   - Add widget tests for Student Subscription/Settings/Reminders/Help and Parent Payment History, Reminders, and Help.
5. **Add real Web DOM component tests (`QA03-GAP-01`):**
   - Configure Vitest + React Testing Library + jsdom; test `RequireSuperadmin` (`?redirect=`), `AppShell` (single admin nav, active prefix, mobile drawer/Escape), `SubscriptionPlansPanel` (decoupled loaders, student-owned Premium, pending reconcile), `ParentPortal` (tab↔URL sync), `GlassDialog`/`ConfirmDialog` focus & error states, and `ErrorState`/`EmptyState`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Build Flutter widget harnesses & eliminate `pumpAndSettle` hangs (`QA03-GAP-02`):** Add `pumpGlassWidget`, `pumpWithRoleRouter`, `pumpUntilFound`; migrate infinite-animation screens; fix `addTearDown(handle.dispose)` | Deterministic widget tests that never time out on shimmer/orbs | `ARC-03` Step 7; `ARC-04` Step 1 |
| 2 | **Re-baseline Light Lavender goldens & responsive/IME/text-scale tests (`QA03-GAP-01`/`03`):** Remove `#0B1026` golden pin; add §F.2 goldens; replace toy orientation test with real-page rotation + 360/768/1440 + 2.0× text-scale + IME-inset tests (`ARC08-T03`/`05`/`06`) | Visual regression coverage across all 3 personas with zero dark-theme masters | `SHR-10` Steps 1–2; `ARC-08` Step 1 |
| 3 | **Update pinned-bug tests & add SuperAdmin/missing persona suites (`QA03-GAP-01`):** Fix `parent_pages_test`/`payment_test` assertions alongside feature fixes; add `test/features/superadmin/` + Student Subscription/Help + Parent History/Reminders tests | 100% of personas and 14 admin routes covered by the 6-state widget matrix | `PAR-19` / `ADM-21` waves |
| 4 | **Add real Web DOM component tests (`QA03-GAP-01`):** Configure Vitest + RTL + jsdom; implement §H.5 component/router tests and upload coverage | Real post-effect Web component regressions run in Tier 1 | Owner dev-dep approval (`QA-01` Step 3) |
| 5 | **Enforce widget/golden gates in CI:** Run `flutter test --coverage` + Web component tests on every PR; fail on any `RenderFlex` overflow, uncaught exception, or unreviewed golden change | Zero layout-overflow or visual regressions merged unnoticed | Steps 1–4 |

---

## J. Widget-Testing Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA03-T01` | Deterministic settling (`QA03-GAP-02`) | No `pumpAndSettle` timeout on screens with shimmer, indeterminate progress, or orbs; animation-specific tests pass with reduced-motion off |
| `QA03-T02` | Semantics handle cleanup (`QA03-GAP-02`) | Every `ensureSemantics()` uses `addTearDown(handle.dispose)`; intentional failure in one test never cascades into later tests |
| `QA03-T03` | 6-state coverage on all async screens (`SHR-04`) | Every Student, Parent & SuperAdmin screen tests loading, data, empty, retryable error→recovery, partial failure (where applicable), and `401`/`403` handling |
| `QA03-T04` | Light Lavender goldens (`QA03-GAP-01`) | 0 `#0B1026`/dark-navy backgrounds in widget/golden tests; §F.2 primitive + screen goldens pass at `390×844` & `768×1024` |
| `QA03-T05` | SuperAdmin widget coverage (`ADM22-GAP-03`) | All 14 admin routes have widget tests covering outage cards, pagers, confirmation dialogs, and `403` guard redirects |
| `QA03-T06` | Real Web DOM coverage (`ADM22-GAP-01`) | Web tests mount real components in jsdom, run `useEffect`/router transitions, and fail when `RequireSuperadmin` or `toPanelError` is mutated |
| `QA03-T07` | Responsive & rotation safety (`ARC-08`) | `tester.takeException()` is `null` at 360/390/768/1024/1440dp and across portrait↔landscape rotation on real pages |
| `QA03-T08` | IME & text scaling (`ARC08-T05`/`06`) | Focused inputs stay visible with keyboard open; body text scales to 2.0× without overflow; chrome clamps at 1.3× |
| `QA03-T09` | Pinned-bug assertions removed (`PAR20-GAP-03`) | 0 tests asserting `"Password Reset Not Available"`, `"demo account already carries Premium"`, `"LIVE MONITORING ACTIVE"`, or `200`+`0` KPIs |
| `QA03-T10` | Golden & failure-artifact hygiene (`ARC01-GAP-04`) | `git status` clean after `flutter test`; `test/**/failures/` ignored; golden updates only via reviewed PRs |
| `QA03-T11` | Accessibility assertions | ≥48dp targets, tap semantics present/absent correctly, live-region errors, labeled icon buttons, and focus-trapped dialogs verified |
| `QA03-T12` | Offline & no platform-channel flakiness | Widget suite passes with zero real HTTP and zero missing-plugin `MissingPluginException` (gateways mocked/faked) |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA03-GAP-01` (P1 — Dark-pinned & minimal goldens, pre-fix bug assertions, 0 SuperAdmin Flutter widget tests & 0 real Web DOM tests):**
   - **Evidence:** `golden_test.dart:68` (`Color(0xFF0B1026)`) + only 2 goldens; `parent_pages_test.dart:347-358` & `payment_test.dart:175-184` (`PAR20-GAP-03`); 0 SuperAdmin matches in `Android_App/test/` (`ADM22-GAP-03`); no Vitest/RTL/jsdom in `Frontend_Website/package.json` (`ADM22-GAP-01`).
   - **Required fix:** Steps 2–4.

2. **`QA03-GAP-02` (P2 — 119 `pumpAndSettle()` animation-hang hazards, manual semantics-handle disposal & toy shell/orientation tests):**
   - **Evidence:** 119 `pumpAndSettle()` calls across 23 files; `accessibility_semantics_test.dart:10, 35, 40, 61` manual `handle.dispose()`; `:64-92` two-button rotation test; `child_shell_test.dart:74-90` stateless `ShellRoute` (`ARC04-GAP-01`).
   - **Required fix:** Steps 1 & 3.

3. **`QA03-GAP-03` (P2 — Missing systematic 6-state, partial-failure, IME-inset & 2.0× text-scale widget coverage):**
   - **Evidence:** Only 1 `viewInsets` usage in `lib/` (`ARC08-GAP-03`); dashboards previously masked section errors (`PAR15-GAP-05`, `ADM02-GAP-02`).
   - **Required fix:** Steps 2–3.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Owner approvals needed:** `vitest`, `@testing-library/react`, `@testing-library/user-event`, `@testing-library/jest-dom`, and `jsdom` (Web dev dependencies). Flutter uses existing `flutter_test` + `mocktail` (no new package needed unless `golden_toolkit` is explicitly approved — standard `matchesGoldenFile` suffices).
- **Recommendation:** Run golden tests on a pinned Flutter SDK version in CI (`QA-01` §K) because font rasterization changes across Flutter engine upgrades can cause false golden diffs.
- **Recommendation:** Keep widget tests fast by overriding repositories/controllers rather than mocking Dio for every page; reserve `FakeDioAdapter` widget tests for interceptor/error-envelope integration (`QA-05`).
