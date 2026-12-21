# ARC-08 — Responsive Design, Adaptive Layouts & Accessibility Scaling

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-08` |
| **Module Name** | Canonical Responsive Design System: Window Size Classes, Adaptive Navigation/Grids/Tables/Dialogs, SafeArea, Keyboard Insets & Text Scaling |
| **Persona** | **Architecture (Shared)** — Public/Auth, Student, Parent, and SuperAdmin across Android phones, foldables, tablets, iOS, and Web |
| **Priority** | **P1 / P2** (**zero width breakpoints or `NavigationRail` in Flutter — all 51 pages stretch on tablets & landscape** `ARC08-GAP-01`; **hardcoded `crossAxisCount: 5`, fixed `0.75 × height` sheets & nested 2-col `Row`s** `ARC08-GAP-02`; **whole-object `MediaQuery.of(context)` keyboard rebuilds & unclamped text scaling** `ARC08-GAP-03`; **Web `DataTable` mobile horizontal scroll** `SHR11-GAP-04`) |
| **Dependencies** | `SHR-10` (`THEME_AND_DESIGN_SYSTEM.md` — spacing/radii/touch targets), `SHR-11` (`COMMON_WIDGETS.md` — `ResponsiveDataTable`, `GlassBottomSheet`, `GlassDialog`), `ARC-04` (`ROUTING_AND_NAVIGATION.md` — role shells); verified in Phase 6 (`06_QA_AND_RELEASE/RESPONSIVE` / `PERFORMANCE_TESTING.md`) |
| **Current implementation status** | **Partially implemented (Web) / Not implemented for width adaptation (Flutter).** **Web:** 257 Tailwind responsive prefixes (`sm:`/`md:`/`lg:`/`xl:`) across 41 files (`AppShell.tsx` 23, `ParentPortal.tsx` 21, `AuthSplitLayout.tsx` 9); `DataTable.tsx:53` uses `overflow-x-auto`. **Flutter:** Grep across all 51 `lib/` files finds **zero** width-based breakpoints (`width >`, `width >=`, `width <`), **zero** `NavigationRail`, and **one** `LayoutBuilder` (`glass_progress.dart:117` for wave animation). Only 3 layout `MediaQuery` calls exist (`viewInsets.bottom`, `size.height * 0.75`, `size.height * 0.7`) |
| **Source files analysed** | `Android_App/lib/features/child/presentation/pages/child_test_runner_page.dart:73-106, 357`, `Android_App/lib/features/parent/presentation/pages/parent_dashboard_page.dart:78-410`, `Android_App/lib/features/schedule/presentation/{pages/schedule_history_page.dart:195, widgets/day_completion_sheet.dart:141}`, `Android_App/lib/core/design_system/{glass_capabilities.dart:36, components/glass_progress.dart:117, components/glass_bottom_sheet.dart}`, `Android_App/ios/Runner/Info.plist:61-73`, `Android_App/android/app/src/main/AndroidManifest.xml`, `Frontend_Website/src/components/{AppShell,auth/AuthSplitLayout,glass/DataTable}.tsx` |

---

## B. Module Purpose & Device Targets

- **Why this module exists:** eKLAVYA runs on **360dp Android phones, foldables, 10–13" Android/iPad tablets, landscape exam modes, and desktop browsers**. Today Flutter renders a stretched phone column on every screen size (`ARC08-GAP-01`). This specification defines **one breakpoint system and adaptive component contract** so every portal works cleanly from `360×800` phones to `1440×900` desktops without forking pages.
- **Supported targets:**
  - **Phones:** `360×800`, `390×844`, `412×915` (portrait & landscape), gesture/nav-bar insets, notches/punch-holes.
  - **Foldables:** Hinge-aware split avoidance (`MediaQuery.displayFeatures`).
  - **Tablets:** `768×1024`, `800×1280`, `1024×768`, `1280×800` (iPad supports all 4 orientations per `Info.plist:61-73` — **do not lock orientation**).
  - **Desktop Web / large tablets:** `1280×800`, `1440×900`, `1920×1080`.
  - **Accessibility:** Dynamic text scaling (`1.0×` to `2.0×`), TalkBack/VoiceOver, hardware keyboards, ≥48dp touch targets (`SHR-10` §G).

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Flutter Responsiveness Audit (`Android_App/lib/`)

| Check | Verified Result | Consequence |
|---|---|---|
| Width breakpoints (`width <`, `width >=`, `LayoutBuilder` for layout) | **0** across 51 files (the sole `LayoutBuilder` at `glass_progress.dart:117` sizes the indeterminate wave) | Dashboards, forms, admin tables, and auth pages render identically at `360dp` and `1366dp` |
| `NavigationRail` / adaptive sidebar | **0** (`ChildShellPage` always uses bottom `NavigationBar`; Parent/Admin have no shell) | Tablets waste horizontal space; bottom bar stretches awkwardly in landscape |
| `SafeArea` | Only 1 explicit usage (`child_test_runner_page.dart:357`) + default `Scaffold`/`AppBar` behavior | Custom headers, fullscreen runners, and bottom sheets risk gesture-bar/notch overlap |
| Keyboard insets (`viewInsets`) | Only 1 usage (`day_completion_sheet.dart:141`) | Forms inside modals/sheets (`RegenerateModal`, chat composer, admin dialogs) can be covered by the IME |
| Hardcoded grids & heights | `crossAxisCount: 5` question palette (`child_test_runner_page.dart:106`); `size.height * 0.75` sheet (`schedule_history_page.dart:195`); `size.height * 0.7` palette (`child_test_runner_page.dart:73`); paired `Row(Expanded, Expanded)` KPI cards (`parent_dashboard_page.dart:271-310`) | Cramped 5-across palette on 360dp phones; excessive empty space on tablets; overflow at 1.5×–2.0× text scale |
| `MediaQuery.of(context)` usage | 3 layout calls use whole-object `MediaQuery.of(context)` | Subscribes widgets to **all** `MediaQuery` changes (including keyboard open/close), causing full-screen rebuilds when typing |

### C.2 Web Responsiveness Audit (`Frontend_Website/src/`)

- **Strengths:** Tailwind v4 responsive prefixes used **257 times across 41 files**; `AppShell.tsx` (23) implements sidebar ↔ mobile drawer; `AuthSplitLayout.tsx` (9) implements split-screen ↔ stacked auth; `tokens.css` includes reduced-motion and Light Lavender surfaces.
- **Gaps (`SHR11-GAP-04`, `PAR-20` §E.10):** `DataTable.tsx:53` wraps `<table>` in `overflow-x-auto` (horizontal scroll on 390px rather than stacked cards); dense KPI grids and SuperAdmin editors need 390px/768px verification; hover-only affordances lack touch equivalents.

---

## D. Canonical Window Size Classes & Grid Specification

### D.1 Breakpoints (Material 3 Window Size Classes Aligned with Web Tailwind)

| Size Class | Width Range (logical px / dp) | Web Tailwind Equivalent | Page Padding | Content Max Width | Primary Navigation (`ARC-04` Shells) | Grid Columns |
|---|---|---|---|---|---|---|
| **Compact** | `< 600` | base / `< sm (640)` | `16dp` (`space4`) | `100%` | Bottom `NavigationBar` (5 tabs) or top bar + drawer | **1 col** (KPI pairs allowed only if each ≥160dp & text scale ≤1.15) |
| **Medium** | `600 – 839` | `sm (640)` – `< md (768)` | `24dp` (`space6`) | `720dp` centered | `NavigationRail` (72dp, icons + labels) or bottom bar in landscape height `<500` | **2 cols** |
| **Expanded** | `840 – 1199` | `md (768)` – `< lg (1024)` | `32dp` (`space8`) | `1080dp` centered | `NavigationRail` (80–96dp) or extended sidebar | **2–3 cols** |
| **Large** | `1200 – 1599` | `lg (1024)` / `xl (1280)` | `32dp` (`space8`) | `1200dp` centered | Full frosted **sidebar (260dp)** with labels + badges | **3–4 cols** (12-col grid: main `8` + aside `4`) |
| **XLarge** | `≥ 1600` | `2xl (1536)` | `40dp` | `1440dp` centered (never stretch text lines edge-to-edge) | Full sidebar (260dp) | **4 cols** (12-col grid) |

> **Table ↔ Card switch point:** Switch `ResponsiveDataTable` between stacked cards and a full `<table>` at **`768dp`** (matching Web `md:`), regardless of the 600dp size-class boundary.

### D.2 12-Column Dashboard Grid

- Use a 12-column conceptual grid with `16dp` (compact) / `24dp` (medium+) gutters:
  - **KPI / Stat cards:** Compact `6/12` (2-up if width ≥360dp & text fits, else `12/12`); Medium `6/12` or `3/12` (4-up); Expanded `4/12` (3-up) or `3/12`; Large+ `3/12` (4-up).
  - **Primary + Secondary split (Parent Dashboard, SuperAdmin Dashboard, Analytics):** Compact/Medium `12/12` stacked; Expanded+ main `8/12` + side `4/12`.
  - **Auth screens (`AuthSplitLayout`):** `< 840dp` single centered frosted card (`maxWidth: 460dp`) over lavender orbs; `≥ 840dp` two-pane split (`5/12` brand/illustration panel + `7/12` form pane, form `maxWidth: 440dp`).
  - **Reading / Briefings / Notebooks:** Cap prose width at **`720–760dp`** for readability even on `1440dp` screens.

---

## E. Adaptive Component Rules

### E.1 Navigation Shells (`ARC-04`)
- **Compact (`<600`):** `Scaffold` + `NavigationBar` (bottom) for primary 5 branches; secondary destinations in a `GlassBottomSheet` "More" menu; `AppBar` with menu/back.
- **Medium/Expanded (`600–1199`):** `Row` with `NavigationRail` (frosted white, `SafeArea` left) + `VerticalDivider` (`glassBorder`) + `Expanded(content)`.
- **Large+ (`≥1200`):** Persistent 260dp frosted sidebar with icon + label + active pill (`SHR-10` §E.4); optional collapsible rail toggle.

### E.2 Tables, Filters & Lists
- **`ResponsiveDataTable` (`SHR-11` §H.2):**
  - `< 768dp`: Stacked `GlassCard` list — primary column as card title, secondary columns as `label: value` rows, row actions as a bottom `Wrap` of `GlassButton`s (≥48dp). **No page-level horizontal scroll.**
  - `≥ 768dp`: Semantic `<table>` (Web) / `SingleChildScrollView(scrollDirection: Axis.horizontal)` only if columns exceed available width, with sticky header and paginated footer.
- **`FilterBar`:** Horizontally scrollable chip row on Compact; wrapped chip bar + "Reset" button on Medium+.

### E.3 Dialogs, Sheets & Forms
- **Dialogs & Sheets:**
  - `< 600dp` (and keyboard-heavy forms): `GlassBottomSheet` anchored to bottom with `Padding(bottom: MediaQuery.viewInsetsOf(context).bottom + 16)` and `isScrollControlled: true`, max height `90%` of viewport (replaces fixed `size.height * 0.75` at `schedule_history_page.dart:195`).
  - `≥ 600dp`: Centered `GlassDialog` (`maxWidth: 480dp` for confirmations, `640dp` for editors, `840dp` for question preview), max height `85%` with internal scroll.
- **Forms:** Single column on Compact; 2-column field pairs (`first_name`/`last_name`, `exam`/`grade`) on Medium+ (`≥720dp` form container); primary submit button full-width on Compact, right-aligned `minWidth: 200dp` on Medium+.

### E.4 Test Runner (Diagnostic & CBT)
- **Compact / landscape height `<500dp`:** Question stem + options in scrollable body; bottom bar with `Prev`, `Mark for Review`, `Next`, and "Palette (n/N)" button opening a `GlassBottomSheet` grid (`crossAxisCount: 6–8` depending on width, **not** hardcoded `5` at `child_test_runner_page.dart:106`).
- **Expanded+ (`≥840dp` & height `≥600dp`):** Two-pane exam layout — question pane (`flex: 7`) + sticky question-palette/subject-summary rail (`flex: 3`, `maxWidth: 320dp`).
- **Options & NAT:** Options stack vertically full-width (`≥48dp` min height, radio + letter badge); NAT/numerical questions use a numeric input with `-` sign toggle for integer-type answers.

### E.5 Math, Charts & Code
- **Wide LaTeX / tables:** Wrap display equations (`$$…$$`) and wide charts in `SingleChildScrollView(scrollDirection: Axis.horizontal)` inside a clipped container so long formulas never clip or overflow the card (`SHR-11` §D.6).
- **Charts:** Use `AspectRatio(aspectRatio: width < 600 ? 1.4 : 2.0)` with `LayoutBuilder` so axis labels stay legible.

### E.6 SafeArea, Keyboard & Text Scaling (`ARC08-GAP-03`)
- **Granular `MediaQuery` subscriptions:** Use `MediaQuery.sizeOf(context)`, `MediaQuery.viewInsetsOf(context)`, `MediaQuery.paddingOf(context)`, and `MediaQuery.textScalerOf(context)` (Flutter 3.13+) instead of `MediaQuery.of(context)` so opening the keyboard rebuilds only the sheet/composer, not the whole page.
- **SafeArea:** Wrap custom top bars in `SafeArea(bottom: false)` and bottom action bars in `SafeArea(top: false)`; respect `MediaQuery.displayFeaturesOf(context)` to keep interactive controls off foldable hinges.
- **Text scaling:**
  - **Body, questions, briefings, forms:** Respect full system text scale (up to `2.0×`) — never clip with fixed-height containers; use `minHeight` + intrinsic height.
  - **Dense chrome (bottom-nav labels, status pills, compact badges):** Clamp `textScaler` to `maxScaleFactor: 1.3` via `MediaQuery.withClampedTextScaling(minScaleFactor: 1.0, maxScaleFactor: 1.3, child: ...)` to prevent label wrapping/overflow while keeping touch targets ≥48dp.

---

## F. Adaptive Layout Resolution Flow

```mermaid
flowchart TD
    A[Window constraints / MediaQuery.sizeOf] --> B{Width & Height}
    B -->|width < 600| C[Compact<br/>Bottom NavigationBar • 1-col grid • 16dp pad<br/>Cards for tables • Bottom sheets]
    B -->|600 ≤ width < 840| D[Medium<br/>NavigationRail • 2-col grid • 24dp pad<br/>720dp max content]
    B -->|840 ≤ width < 1200| E{Height ≥ 600?}
    E -->|Yes| F[Expanded<br/>Rail / extended sidebar • 2–3 col grid<br/>Split exam runner + palette rail]
    E -->|No landscape phone| C
    B -->|width ≥ 1200| G[Large / XLarge<br/>260dp frosted sidebar • 3–4 col / 8+4 grid<br/>1200–1440dp max content]
    C & D & F & G --> H[Apply SafeArea + viewInsets + clamped chrome textScaler]
    H --> I[Render same feature widgets — zero business-logic forks]
```

---

## G. Orientation, Foldable, Performance & Accessibility Rules

1. **No orientation lock:** Keep Android `MainActivity` (`AndroidManifest.xml:15` handles `orientation|screenSize|smallestScreenSize`) and iOS (`Info.plist:61-73`) rotation enabled; layouts must reflow on rotation without losing form/test state (`ARC-04` `StatefulShellRoute` + controllers).
2. **Foldable hinge awareness:** Read `MediaQuery.displayFeaturesOf(context)`; if a hinge/fold splits the width in two panes, avoid placing buttons/dialog actions directly under the hinge (use `TwoPane`-style splitting for list/detail on book-style foldables).
3. **Rebuild efficiency:**
   - Compute layout decisions once per screen/section via `LayoutBuilder` or `MediaQuery.sizeOf(context)` — **never** call `MediaQuery.of(context)` inside every list item (`ARC08-GAP-03`).
   - Prefer `Wrap` / `SliverGrid` with `mainAxisExtent` (or intrinsic-height cards) over fixed-height `SizedBox` cards that overflow when text wraps to 2 lines in Hindi/Marathi or at 1.5× text scale.
4. **Touch & pointer parity:**
   - Touch targets ≥ **48×48dp** (`SHR-10` §G); on Web/desktop, hover states (`hover:`) must have equivalent focus (`focus-visible`) and touch active states.
   - Support hardware keyboard navigation in test runners (arrow keys / A–D / Enter on Web & tablet with physical keyboard) without trapping focus.
5. **Localization readiness (`en`/`hi`/`mr`):** Hindi and Marathi strings are typically 20–35% longer than English — buttons and tabs must wrap or ellipsize gracefully with tooltips, never clip vertically (`SHR-09`/`PAR-03`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Create `lib/core/responsive/breakpoints.dart`:**
   - Define `enum WindowSizeClass { compact, medium, expanded, large, xlarge }` from `constraints.maxWidth` (§D.1), plus helpers: `pagePadding(sizeClass)`, `contentMaxWidth(sizeClass, {isProse})`, `gridColumns(sizeClass, {dense})`, and `useRailOrSidebar(sizeClass, orientation)`.
   - Provide a `ResponsiveValue<T>` helper (`compact`, `medium?`, `expanded?`, `large?`) resolved via `LayoutBuilder` so widgets never hardcode magic widths.
2. **Build `ResponsiveShellScaffold` in `core/widgets/`:**
   - Used by `StudentShellPage`, `ParentShellPage`, and `SuperAdminShellPage` (`ARC-04` Step 2/5): renders `NavigationBar` (<600 or landscape height <500), `NavigationRail` (600–1199), or 260dp frosted sidebar (≥1200) around the `StatefulShellRoute` child.
3. **Build adaptive primitives (`SHR-11`):**
   - `AdaptiveDialog` / `showAdaptiveGlassSheet`: bottom sheet <600dp (with `viewInsetsOf` padding + `90%` max height) ↔ centered `GlassDialog` ≥600dp (`480/640/840dp` widths).
   - `ResponsiveDataTable<T>`: stacked cards <768dp ↔ table ≥768dp.
   - `ResponsiveGrid`: `LayoutBuilder`-driven grid using `gridColumns` and `mainAxisExtent` sized for 2-line Hindi/Marathi titles at 1.3× text scale.
4. **Apply to existing pain points (`ARC08-GAP-01`/`02`):**
   - **`parent_dashboard_page.dart:271-310` & `child_dashboard_page.dart`:** Replace fixed 2-up `Row(Expanded, Expanded)` KPI pairs with `ResponsiveGrid`.
   - **`child_test_runner_page.dart:73-106` & `custom_test_runner_page.dart`:** Replace hardcoded `crossAxisCount: 5` / `0.7 * height` palette with adaptive bottom sheet (Compact) vs. side rail (Expanded+) per §E.4.
   - **`schedule_history_page.dart:195`:** Replace `size.height * 0.75` with `AdaptiveDialog`/sheet constraints.
   - **Auth pages (`parent_login_page`, `parent_register_page`, `child_login_page`, `superadmin_login`):** Adopt split-screen ≥840dp / single-card <840dp matching Web `AuthSplitLayout.tsx`.
   - **Admin tables (Users, Questions, Payments, Subscriptions, Audit):** Adopt `ResponsiveDataTable` + `FilterBar`.
5. **Replace whole-object `MediaQuery.of(context)` & clamp chrome text (`ARC08-GAP-03`):**
   - Migrate to `MediaQuery.sizeOf` / `viewInsetsOf` / `paddingOf` / `displayFeaturesOf`.
   - Wrap bottom-nav labels, `StatusPill`, and dense table badges in `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3)` while leaving question/briefing/body text unclamped.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Create breakpoint & adaptive-layout utilities (`ARC08-GAP-01`):** Add `core/responsive/breakpoints.dart` + `ResponsiveShellScaffold`, `AdaptiveDialog`, `ResponsiveGrid`, `ResponsiveDataTable` (`SHR-11` Step 3) | Reusable layout primitives with widget tests at 360 / 768 / 1024 / 1440dp | `SHR-10`, `SHR-11` |
| 2 | **Wire adaptive navigation into all 3 role shells (`ARC04` Steps 2 & 5):** Bottom bar ↔ rail ↔ 260dp sidebar; drawer on Compact for Admin/Parent More menus | Every persona adapts cleanly from 360dp phone to 1440dp desktop | `ARC-04` Steps 2 & 5 |
| 3 | **Fix hardcoded grids, sheets & palettes (`ARC08-GAP-02`):** Migrate Parent/Student dashboards, test runners, schedule history sheet, auth split-screen, and admin tables per §H.4 | Zero fixed-height overflows or stretched phone layouts on tablets | Step 1 |
| 4 | **Fix granular `MediaQuery` & text scaling (`ARC08-GAP-03`):** Replace `MediaQuery.of(context)` with slice APIs; clamp chrome text to 1.3× and verify unclamped body/question text at 2.0× | Typing in forms/chat no longer rebuilds entire pages; zero overflow at 2.0× text scale | Step 1 |
| 5 | **Add Web `DataTable` card mode & audit 390/768/1440 layouts (`SHR11-GAP-04`):** Extend `DataTable.tsx` and verify all portals in Chrome device toolbar | Web and Flutter share identical responsive behavior | `SHR-11` Step 4 |
| 6 | **Run multi-device & accessibility QA (§J):** Widget size-matrix tests, golden tests, foldable hinge check, and physical phone + tablet verification | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC08-T01` | Width size-class matrix (`360`, `390`, `600`, `768`, `840`, `1024`, `1280`, `1440` dp) | Widget test (`tester.view.physicalSize`) | Correct navigation mode, grid columns, padding, and max-width at every breakpoint (`ARC08-GAP-01`) |
| `ARC08-T02` | Zero horizontal page overflow at `360×800` | Widget test + Chrome device toolbar | All Auth, Student, Parent & Admin screens scroll vertically only (wide tables/math scroll inside their own container) |
| `ARC08-T03` | Tablet portrait & landscape rotation (`768×1024` ↔ `1024×768`) | Widget + Android/iPad tablet | Layout reflows without losing selected tab, scroll position, form inputs, or test draft (`ARC-04`) |
| `ARC08-T04` | `ResponsiveDataTable` <768 vs. ≥768 (`SHR11-GAP-04`) | Golden + widget test | 390dp renders stacked cards with all actions reachable; 1024dp renders sortable/paginated table |
| `ARC08-T05` | Keyboard (IME) open on forms, sheets & chat composer (`ARC08-GAP-03`) | Widget + Android device | Focused field & submit button stay visible above keyboard; only sheet/composer rebuilds (not whole page) |
| `ARC08-T06` | Text scale `1.3×` and `2.0×` | Widget + device accessibility setting | Body/questions/briefings scale without clipping; bottom-nav/pills clamp at 1.3× with ≥48dp targets; Hindi/Marathi strings don't overflow |
| `ARC08-T07` | SafeArea on notched / gesture-bar devices | Device + golden test | No button or header hidden under status bar, punch-hole, or gesture pill |
| `ARC08-T08` | Exam runner palette & timer in landscape phone (`800×360`) | Widget + device | Compact-height layout shows question + scrollable options + bottom bar; palette opens as sheet without covering timer |
| `ARC08-T09` | Foldable hinge avoidance | Widget test (`displayFeatures` hinge) | Primary actions and dialog buttons are not placed under the hinge region |
| `ARC08-T10` | Hover, focus & hardware keyboard on tablet/Web | Web Chrome + tablet keyboard | Visible 2px focus ring; Tab/Arrow/Enter navigate options, dialogs, and tables |
| `ARC08-T11` | Scroll performance during resize/rotation | Android profile build | Smooth rotation & 60fps list scroll (no per-item `MediaQuery.of` rebuild storm) |
| `ARC08-T12` | Screenshot matrix per portal | Release QA evidence | Auth, Student Dashboard/Runner, Parent Briefings, Subscription, and SuperAdmin Users captured at 390 / 768 / 1440 |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`ARC08-GAP-01` (P1 — Zero width breakpoints, `LayoutBuilder` layouts, or `NavigationRail` across all 51 Flutter files):**
   - **Evidence:** Grep across `Android_App/lib/` finds 0 `width >`/`>=`/`<` checks and 0 `NavigationRail`; sole `LayoutBuilder` is `glass_progress.dart:117`. iPad allows all 4 orientations (`Info.plist:61-73`).
   - **Required fix:** Steps 1–3 (§D, §H).

2. **`ARC08-GAP-02` (P2 — Hardcoded grid columns, viewport-fraction sheet heights & nested 2-up `Row`s):**
   - **Evidence:** `child_test_runner_page.dart:73, 106` (`size.height * 0.7`, `crossAxisCount: 5`); `schedule_history_page.dart:195` (`size.height * 0.75`); `parent_dashboard_page.dart:271-310` (hardcoded `Row(Expanded, Expanded)` KPI pairs).
   - **Required fix:** Step 3.

3. **`ARC08-GAP-03` (P2 — Whole-object `MediaQuery.of(context)` rebuilds, minimal `SafeArea`/`viewInsets` coverage & unclamped chrome text):**
   - **Evidence:** Only `day_completion_sheet.dart:141` handles `viewInsets`; only `child_test_runner_page.dart:357` explicitly uses `SafeArea`; zero `textScaler` handling in `lib/`.
   - **Required fix:** Step 4.

4. **`ARC08-GAP-04` / `SHR11-GAP-04` (P2 — Web `DataTable` relies on horizontal scroll on mobile):**
   - **Evidence:** `Frontend_Website/src/components/glass/DataTable.tsx:53` (`overflow-x-auto` `<table>` with no card layout).
   - **Required fix:** Step 5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Use `LayoutBuilder` at **section/card-group boundaries** rather than `MediaQuery` in leaf widgets so embedded panels and split-screen panes size to their **actual constraints**, not the full window.
- **Recommendation:** Do not introduce a third-party responsive framework (`responsive_framework`, `flutter_screenutil`) — Flutter's built-in `LayoutBuilder` + `MediaQuery.*Of` + a 60-line `breakpoints.dart` covers all requirements with zero dependencies.
- **Assumption:** Desktop Web is supported down to `360px` width in Chrome/Safari; native Windows/macOS/Linux Flutter desktop builds are out of scope for MVP.
