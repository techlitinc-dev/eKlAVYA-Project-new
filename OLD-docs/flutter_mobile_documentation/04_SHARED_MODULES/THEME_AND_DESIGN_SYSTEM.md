# SHR-10 — Shared Theme & Light Lavender Glassmorphism Design System

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-10` |
| **Module Name** | Shared Light Lavender Luxury Design Tokens, Glassmorphism Primitives, Typography, Motion & Accessibility Contract |
| **Persona** | **Shared** — Public/Auth, Student, Parent, and SuperAdmin across React Web and Flutter Android/iOS |
| **Priority** | **P1** (**Flutter design tokens are still 100% dark navy** `#0B1026`/`#F5F6FA` **and `app.dart` ignores `EklavyaThemeExtension`** `SHR10-GAP-01`; **Web Light Lavender is propped up by global utility-class overrides** `.text-white → deep purple`, leaving 913 dark-utility occurrences across 39 files + SuperAdmin amber/slate remnants `SHR10-GAP-02`; **unpinned `material_ui: any` dependency** `SHR10-GAP-03`) |
| **Dependencies** | `GAP-07` (`../00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md`); paired with `SHR-04` (`ERROR_HANDLING.md` — state widgets) and `SHR-11` (`COMMON_WIDGETS.md` — shared component APIs). Visual-only: **must not** alter any API, route, auth, Firestore, Gemini, or Razorpay behavior |
| **Current implementation status** | **Broken / inconsistent across platforms.** **Web:** `src/styles/tokens.css` defines Light Lavender Luxury tokens (`#f8f5ff` canvas, `#a78bfa→#6d45c6` gradient, frosted white `blur(16px) saturate(1.3)` cards, `#30204f` text) + `prefers-reduced-motion` & `:focus-visible` in `index.css`, **but** achieves this partly by globally overriding `.text-white`, `.bg-slate-900`, `.text-sky-400`, etc. (`tokens.css:238-357`), leaving dark markup in 39 files (913 matches) and amber/slate SuperAdmin styling. **Flutter:** `core/design_system/` has a well-structured 7-layer `GlassSurface`, `GlassCapabilities` (blur/reduced-motion), and 16 shared widgets, **but every color token is still dark navy/cyan** (`colors.dart`), `GlassBackground` is a dark 3-stop linear gradient, `GlassButton` uses solid `#6C5CE7` with `textPrimary` label color, and `app.dart:15-18` uses an inline `ColorScheme.fromSeed(seedColor: Colors.deepPurple)` |
| **Source files analysed** | `Frontend_Website/src/styles/tokens.css` (469 lines), `Frontend_Website/src/index.css` (96 lines), `Frontend_Website/src/components/glass/*.tsx` (21 components), `Android_App/lib/app.dart`, `Android_App/lib/core/design_system/{eklavya_theme,glass_surface,glass_background,glass_capabilities}.dart`, `Android_App/lib/core/design_system/tokens/{colors,design_tokens,shapes,spacing,typography,motion}.dart`, `Android_App/lib/core/design_system/components/glass_button.dart`, `Android_App/pubspec.yaml:48`, `Android_App/pubspec.lock:679-686` |

---

## B. Module Purpose & Design Direction

- **Design direction:** **Light Lavender Luxury + Modern Glassmorphism + Restrained Soft 3D** — bright, airy, premium, and readable. **Never dark mode, black, or navy backgrounds.**
- **Why this module exists:** To establish **one canonical token set** shared conceptually by Web (`tokens.css`) and Flutter (`core/design_system/tokens/`), so that migrating Flutter to Light Lavender (and cleaning up Web's utility overrides) is a **token-and-primitive change**, not a page-by-page rewrite.
- **Non-negotiable preservation rule:** This is a **visual-only** contract. No token, widget, or stylesheet change may alter API calls, DTOs, authentication, role guards, Firestore writes, Razorpay checkout, or Gemini prompts.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Web (`Frontend_Website/src/styles/tokens.css`, `index.css`, `components/glass/`)

- **Light tokens already in place (`tokens.css:1-159`):**
  - Canvas gradient `#faf8ff → #f8f5ff → #f1eaff` + radial lavender orbs + 3.5% violet SVG dot lattice (`.glass-page-bg`, `.bg-abstract-grid`, `:162-176`).
  - Brand: `#a78bfa` (primary), `#8b5cf6` (mid), `#6d45c6` (strong), `#5732a8` (deep), `#eadfff` (soft pink).
  - Glass: `rgb(255 255 255 / 0.62)` surface, `/ 0.84` strong, `rgb(167 139 250 / 0.26)` border, `blur(16px) saturate(1.3)` (`:199-219`) with `@supports not` fallback to `#fbf9ff`.
  - Text: `#30204f` primary, `#6b5b85` secondary, `#807394` muted.
  - Soft 3D utilities: `.soft-3d-icon`, `.soft-3d-card`, `.glass-well` (`:247-273`); `.btn-glow` gradient `135deg, #a78bfa 0%, #8b5cf6 48%, #6d45c6 100%` (`:330-338`).
- **Confirmed fragility (`SHR10-GAP-02`):**
  - Tailwind v4 `@theme` **remaps neutral/brand scales** (`--color-slate-900: rgb(255 255 255 / 0.66)`, `--color-sky-500: #8b5cf6`, `:38-95`), and `@layer utilities` **hijacks semantic classes**: `.text-white { color: var(--color-text-primary) }` (`:276`), re-whitelisting only `button.text-white, a.text-white, [role="button"].text-white, .btn-glow, ...` (`:291-308`).
  - **Consequence:** A `<span className="text-white">` inside a gradient `<div onClick>` or a `<GlassButton>` rendering a non-`button` element turns **deep purple on purple gradient** (illegible). Nested opacity variants (`bg-slate-800/50`, `border-white/10`) and SuperAdmin `amber-*`/hardcoded slate styles (`SuperAdminAiSettings.tsx`, `SuperAdminQuestions.tsx`, `SuperAdminLogin.tsx`) still leak dark-theme assumptions (913 utility matches across 39 files).
- **Accessibility baseline (`index.css:81-96`):** `:focus-visible` 2px `#6d45c6` outline; `@media (prefers-reduced-motion: reduce)` collapses animations to `0.01ms`. `html { color-scheme: light }` (`:6`).

### C.2 Flutter (`Android_App/lib/core/design_system/`, `app.dart`)

| File | Current Value (Verified) | Gap vs. Light Lavender Target |
|---|---|---|
| `tokens/colors.dart:6-66` | Background `#0B1026 / #141E3A / #0B1026`; primary `#6C5CE7`; secondary `#00CEC9` (neon cyan); glass surface `White 8% / 14%`; border `White 25%`; text `#F5F6FA` / `72% white`; fallback `#1B2547` | **100% dark theme** (`SHR10-GAP-01`, `GAP-07`) |
| `tokens/design_tokens.dart:24-28` | `primaryTeal #00B894`, `electricCyan #00CEC9`, `textPrimaryDark`, `textSecondaryDark`, `borderDark` | Dark-named aliases still referenced by feature screens |
| `tokens/typography.dart:8-61` | System font; `display 32/40 w700`, `h1 24/32 w600`, `h2 20/28 w600`, `body 16/24 w400`, `bodySmall 14/20`, `caption 12/16 w500`, `button 14/20 w600` — **all colored `textPrimary` or `textSecondary`** | Sizes match Web scale, **but** `button` uses `textPrimary` (`:60`) — flipping `textPrimary` to `#30204F` makes primary-button labels dark-on-purple unless button label color is separated |
| `tokens/shapes.dart` & `spacing.dart` | Radii `8 / 16 / 24 / 32`; blur `8 / 16 / 24`; elevation `2 / 6 / 12`; spacing `4, 8, 12, 16, 24, 32, 48` | **Already aligned** with Light Lavender target |
| `glass_surface.dart` | 7-layer `Stack` with `ClipRRect` + `BackdropFilter` strictly behind child (keeps text crisp), specular top highlight, border, shadow; falls back to `glassFallbackSolid` when blur disabled | Architecture is sound — **only colors/shadows need updating** |
| `glass_background.dart:16-28` | Fixed 3-stop vertical `LinearGradient` (`glassBgGradientStart/Mid/End`) | Needs radial gradient orbs + optional subtle dot lattice to match Web |
| `components/glass_button.dart:75-92` | Primary = **solid** `EklavyaColors.primary` (`#6C5CE7`) with `text = EklavyaColors.textPrimary`; min 48dp target, loading/disabled/focus states | Needs lavender-purple gradient + soft purple glow + **explicit `Colors.white` label** on primary |
| `eklavya_theme.dart` & `app.dart:13-21` | `EklavyaThemeExtension` exists (265 lines), **but `app.dart` never registers it** — builds `ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple))` | Material widgets (dialogs, snackbars, inputs, progress) fall back to default purple seed instead of eKLAVYA tokens |
| `pubspec.yaml:48` & `pubspec.lock:679-686` | `material_ui: any` (resolves to hosted `material_ui 1.10.0` re-exporting Material) | Unpinned `any` constraint risks breaking builds on pub upgrade (`SHR10-GAP-03`) |

---

## D. Canonical Cross-Platform Design Tokens (Light Lavender Luxury)

These values are the **single source of truth** for both `Frontend_Website/src/styles/tokens.css` and `Android_App/lib/core/design_system/tokens/colors.dart`:

| Token | Web CSS Variable / Value | Flutter `EklavyaColors` ARGB | Usage & Contrast Rule |
|---|---|---|---|
| `bgGradientStart` | `--color-glass-bg-gradient-start: #FAF8FF` | `0xFFFAF8FF` | Top canvas gradient stop |
| `bgGradientMid` | `--color-glass-bg-gradient-mid: #F8F5FF` | `0xFFF8F5FF` | Main app canvas (`Scaffold` background) |
| `bgGradientEnd` | `--color-glass-bg-gradient-end: #F1EAFF` | `0xFFF1EAFF` | Bottom canvas gradient stop |
| `pearl` | `--color-pearl: #FFFFFF` | `0xFFFFFFFF` | Solid cards/inputs, primary button text |
| `softPink` | `--color-soft-pink: #EADFFF` | `0xFFEADFFF` | Decorative orb / soft tint |
| `primary` | `--color-primary: #A78BFA` | `0xFFA78BFA` | Gradient start, active accents (not body text on white) |
| `primaryMid` | `--color-primary-mid: #8B5CF6` | `0xFF8B5CF6` | Gradient middle stop |
| `primaryStrong` | `--color-primary-strong: #6D45C6` | `0xFF6D45C6` | Gradient end, links, active icons, focus outline (**AA on white**) |
| `primaryDeep` | `--color-primary-deep: #5732A8` | `0xFF5732A8` | Pressed gradient / high-emphasis links |
| `primaryVariant` | `--color-primary-variant: #6D45C6` | `0xFF6D45C6` | Secondary/ghost button text & borders |
| `accentOrchid` | `--color-accent-orchid: #D946EF` | `0xFFD946EF` | Sparingly for Premium/AI highlights |
| `glassSurface` | `--color-glass-surface: rgb(255 255 255 / 0.62)` | `0x9EFFFFFF` | Standard frosted card fill (`blur(16px)`) |
| `glassSurfaceStrong` | `--color-glass-surface-strong: rgb(255 255 255 / 0.84)` | `0xD6FFFFFF` | Inputs, nav bars, dialogs (`blur(24px)`) |
| `glassBorder` | `--color-glass-border: rgb(167 139 250 / 0.26)` | `0x42A78BFA` | 1px card/input border |
| `glassHighlight` | `--color-glass-highlight: rgb(255 255 255 / 0.95)` | `0xF2FFFFFF` | 1px top specular highlight |
| `glassFallbackSolid` | `--color-glass-fallback-solid: #FBF9FF` | `0xFFFBF9FF` | Opaque surface when blur is disabled |
| `textPrimary` | `--color-text-primary: #30204F` | `0xFF30204F` | Headings & body on light glass (**>10:1 on white**) |
| `textSecondary` | `--color-text-secondary: #6B5B85` | `0xFF6B5B85` | Supporting text (**>5.5:1 on white**) |
| `textMuted` | `--color-text-muted: #807394` | `0xFF807394` | Captions, placeholders, disclaimers (**~4.2:1 — use ≥12px w500**) |
| `textDisabled` | `--color-text-disabled: rgb(128 115 148 / 0.48)` | `0x7A807394` | Disabled labels only |
| `onPrimary` *(new — `SHR10-GAP-01`)* | `#FFFFFF` (on gradient buttons) | `0xFFFFFFFF` | **Explicit** label/icon color on gradient/colored buttons |
| `success` / `successBg` | `#059669` (text `#047857`) / `#ECFDF5` | `0xFF047857` / `0xFFECFDF5` | Passed / active / completed pills |
| `warning` / `warningBg` | `#B45309` / `#FFFBEB` | `0xFFB45309` / `0xFFFFFBEB` | Pending / expiring / concept-wall warnings |
| `error` / `errorBg` | `#E11D48` (text `#BE123C`) / `#FFF1F2` | `0xFFBE123C` / `0xFFFFF1F2` | Failed / destructive actions & inline errors |
| `shadow` | `rgb(109 69 198 / 0.10)` | `0x1A6D45C6` | Soft purple-tinted elevation shadow (never black 30%) |
| `scrim` | `rgb(48 32 79 / 0.26)` | `0x4230204F` | Modal/bottom-sheet barrier (translucent deep purple) |
| `focusRing` | `rgb(139 92 246 / 0.28)` | `0x478B5CF6` | Outer focus halo + 2px `#6D45C6` outline |

### D.1 Non-Color Tokens (Already Aligned — Keep Unchanged)

| Category | Tokens |
|---|---|
| **Radii** | `radiusS = 8`, `radiusM = 16` (cards/inputs), `radiusL = 24` (panels/dialogs), `radiusXL = 32` / pill `999` (chips, CTA buttons) |
| **Blur** | `blurSmall = 8` (chips/inputs), `blurMedium = 16` (cards/nav), `blurLarge = 24` (modals/sheets) + `saturate(1.3)` on Web |
| **Spacing** | 4pt grid: `4, 8, 12, 16, 20, 24, 32, 48` (`space1`…`space12`) |
| **Typography** | System / Inter: `display 32/40 w700`, `h1 24/32 w600`, `h2 20/28 w600`, `body 16/24 w400`, `bodySmall 14/20 w400`, `caption 12/16 w500`, `button 14/20 w600`; code/math mono `JetBrains Mono` (Web) |
| **Motion** | `fast = 150ms` (hover/press), `base = 250ms` (card elevation/tab fade), `slow = 400ms` (sheet/dialog); curve `easeOutCubic`; **0ms when reduced motion enabled** |

---

## E. Component Visual Recipes

### E.1 Canvas (`GlassBackground` / `.glass-page-bg`)
- Base `#F8F5FF` with 3 soft radial orbs (top-left `#A78BFA` @ 28%, top-right `#EADFFF` @ 85%, bottom-center `#C4B5FD` @ 32%) over a `#FAF8FF → #F8F5FF → #F2EBFF` linear gradient.
- Optional 28×28 dot lattice at ≤5.5% `#6D45C6` opacity. Must never reduce text contrast.

### E.2 Glass Card (`GlassSurface` / `.glass`, `.glass-strong`, `.soft-3d-card`)
1. Outer `Container`: `borderRadius: 16` (cards) or `24` (panels), soft purple shadow (`0 10px 30px -10px` @ 10% `#6D45C6`).
2. Clipped `BackdropFilter(blur: 16, saturate: 1.3)` (or opaque `#FBF9FF` fallback) filled with `White @ 62%` (or `84%` strong).
3. 1px border `rgb(167 139 250 / 0.26)` + 1px top inner specular highlight `White @ 95%`.
4. Child content rendered **outside** `BackdropFilter` so text and math stay razor-sharp.
5. Hover (Web/tablet): translateY `-2px`, shadow deepens to `0 16px 36px -14px` over `250ms`; no hover transform on touch phones.

### E.3 Buttons (`GlassButton` / `.btn-glow`)
| Kind | Background | Border | Label/Icon | Shadow / State |
|---|---|---|---|---|
| **Primary** | Linear gradient `135deg: #A78BFA → #8B5CF6 (48%) → #6D45C6` | 1px `White @ 30%` inner highlight | **`#FFFFFF` (`onPrimary`) w600** | Glow `0 6px 20px -4px rgb(139 92 246 / 0.45)`; hover/press deepens; loading shows white 20dp spinner |
| **Secondary** | `White @ 84%` frosted | 1px `#6D45C6` @ 40% | `#5732A8` (`primaryDeep`) | Subtle shadow; press overlay `#A78BFA @ 10%` |
| **Ghost** | Transparent | 1px `#A78BFA @ 26%` (or none) | `#6D45C6` | Hover fill `#A78BFA @ 10%` |
| **Danger** | `#FFF1F2` (or `#E11D48` gradient for confirm-destructive) | 1px `#E11D48` @ 40% | `#BE123C` (or `#FFFFFF` on solid destructive confirm) | Destructive confirmations use `ConfirmDialog` |
| **Disabled** | `#A78BFA @ 25%` (primary) / `#F1EAFF` | None | `#807394 @ 60%` | `onPressed: null`, no glow |

### E.4 Inputs, Pills, Navigation & Soft 3D
- **Inputs (`GlassTextField` / `.glass-well`):** Fill `White @ 86%`, 1px `#A78BFA @ 30%` border, radius `12–16`, text `#30204F`, placeholder `#807394`, focus border `#8B5CF6` + 3px `#8B5CF6 @ 28%` halo; error border `#E11D48` + inline `#BE123C` message.
- **Status Pills:** Tinted pastel background + AA dark foreground (`success` `#ECFDF5`/`#047857`, `warning` `#FFFBEB`/`#B45309`, `error` `#FFF1F2`/`#BE123C`, `premium` `#F3E8FF`/`#7E22CE`, `mock` `#FEF3C7`/`#B45309`).
- **Navigation Shell:** Frosted white sidebar/rail (`White @ 84%`, `blur(16px)`); active item pill `#EDE9FE` with `#6D45C6` icon/label and 3px left gradient indicator; inactive `#6B5B85`.
- **Soft 3D Icon Tile:** `56×56` rounded-2xl tile, `145deg #FFFFFF → #F2EAFF` gradient, inset top white highlight + bottom lavender shade, soft purple drop shadow, centered `#6D45C6` Lucide/Material icon.

---

## F. Token-to-Code Mapping & Logic-Preservation Contract

| Layer | Canonical Location | How Screens Consume It | Migration Rule |
|---|---|---|---|
| **Web CSS variables & utilities** | `Frontend_Website/src/styles/tokens.css` (`@theme` + `.glass*`, `.btn-glow`, `.soft-3d-*`) + `src/index.css` | Tailwind v4 utilities + glass classes + `components/glass/*.tsx` | Replace utility-hijack rules (`:238-357`) gradually with explicit light classes in shared components; keep temporary shims until all 39 files are migrated so no page flashes dark/unstyled |
| **Web shared components** | `Frontend_Website/src/components/glass/*.tsx` (21 components) | Props (`kind`, `isLoading`, `message`, `onRetry`) | Update component internals once; **do not change component prop signatures** used by pages |
| **Flutter color/shape/text tokens** | `Android_App/lib/core/design_system/tokens/{colors,design_tokens,typography}.dart` | `EklavyaColors.*`, `EklavyaTypography.*`, `DesignTokens.*` | Replace hex values in `colors.dart` first; keep deprecated `*Dark`/`primaryTeal` aliases mapped to new light tokens until call sites are renamed |
| **Flutter theme & extension** | `eklavya_theme.dart` (`EklavyaThemeExtension`) + `app.dart` (`ThemeData`) | `Theme.of(context).extension<EklavyaThemeExtension>()` + Material `ThemeData` | Register `EklavyaThemeExtension` in `app.dart` `ThemeData(extensions: [...])` and set `scaffoldBackgroundColor`, `colorScheme`, `inputDecorationTheme`, `dialogTheme`, `snackBarTheme` from §D |
| **Flutter glass primitives** | `glass_surface.dart`, `glass_background.dart`, `glass_capabilities.dart`, `components/*.dart` | `GlassCard`, `GlassButton`, `GlassTextField`, `GlassDialog`, `StatusPill` | Update primitive styling only; preserve all existing constructor parameters (`label`/`text`, `kind`/`variant`, `isLoading`/`loading`, etc.) so zero feature screens break |

**Logic-preservation guarantee:** No changes to `lib/features/*/data/`, `Backend/`, `Frontend_Website/src/lib/api.ts`, `AuthProvider`, `GoRouter` paths, or Razorpay/Gemini call sites are permitted in theme PRs.

---

## G. Accessibility, Contrast & Performance Budget

| Requirement | Measurable Target | Verification |
|---|---|---|
| **Body & label contrast** | ≥ **4.5:1** (`#30204F` & `#6B5B85` on white/frosted glass; `#FFFFFF` on `#6D45C6` gradient end) | Contrast checker + golden inspection on `#F8F5FF` canvas (worst-case orb overlap) |
| **Muted captions & placeholders** | `#807394` ≥ 4.2:1 → use ≥12px w500 or darken to `#6B5B85` for essential instructions | Widget/DOM audit |
| **Touch targets** | ≥ **48×48 dp** (Flutter) / **44×44 px** (Web) with ≥8dp spacing | Widget tests & Chrome device toolbar |
| **Keyboard & focus** | Visible 2px `#6D45C6` focus ring on Web; focus traversal on dialogs/drawers; Escape closes modals | Keyboard-only walkthrough |
| **Screen readers** | `role="alert"` / `Semantics(liveRegion: true)` on errors; labeled icon buttons (`tooltip` / `Semantics(label:)`) | TalkBack + NVDA/VoiceOver smoke |
| **Reduced motion** | Honor `prefers-reduced-motion` (Web) and `MediaQuery.disableAnimations` (Flutter `GlassCapabilities.getDuration`) → `0ms` transitions | Accessibility settings toggle test |
| **Blur fallback & frame rate** | `GlassCapabilities.isBlurEnabled == false` → opaque `#FBF9FF`; ≤ **16ms/frame** (60fps) when scrolling a 20-card list on a mid-range Android device | `flutter run --profile` + `RepaintBoundary` around static glass backdrops; avoid nested `BackdropFilter`s inside list items where a single page-level blur suffices |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Step A — Flip color tokens in `tokens/colors.dart`:**
   - Replace all §C.2 dark values with §D ARGB values (`glassBgGradientStart/Mid/End`, `primary`, `primaryVariant`, `secondary → primaryMid`, `glassSurface`, `glassSurfaceStrong`, `glassBorder`, `glassHighlight`, `textPrimary`, `textSecondary`, `textDisabled`, `glassFallbackSolid`, `pressedOverlay`, `focusRing`, `shadow`, `scrim`).
   - Add `onPrimary = Color(0xFFFFFFFF)`, `primaryMid = Color(0xFF8B5CF6)`, `primaryDeep = Color(0xFF5732A8)`, `textMuted = Color(0xFF807394)`, and pastel status backgrounds (`successBg`, `warningBg`, `errorBg`).
   - Update `tokens/design_tokens.dart` so `primaryTeal`, `electricCyan`, `textPrimaryDark`, `textSecondaryDark`, `borderDark` alias the new Light Lavender tokens (deprecated) rather than cyan/dark hexes.
2. **Step B — Separate button/foreground colors in `typography.dart` & `glass_button.dart`:**
   - Change `EklavyaTypography.button.color` to `EklavyaColors.onPrimary` (`#FFFFFF`).
   - In `glass_button.dart:75-92`: give `primary` a `LinearGradient([primary, primaryMid, primaryStrong])` decoration + glow shadow + `onPrimary` label/spinner; give `secondary` `textPrimary`/`primaryDeep` label; give `danger` `#BE123C` label on `#FFF1F2` (or white on solid error for final destructive confirm).
3. **Step C — Update `GlassBackground` & status/feedback primitives:**
   - Replace the 3-stop dark `LinearGradient` in `glass_background.dart` with the §E.1 radial-orb + linear-gradient canvas (wrapped in `RepaintBoundary`, ignoring pointer events).
   - Update `StatusPill`, `GlassTextField`, `GlassDialog`, `GlassBottomSheet`, `SkeletonLoader` (shimmer `#EDE9FE → #FFFFFF`), and `GlassProgress` to use §D/§E tokens.
4. **Step D — Wire `EklavyaThemeExtension` & Material `ThemeData` in `app.dart`:**
   - Replace the inline `ColorScheme.fromSeed(seedColor: Colors.deepPurple)` (`app.dart:15-18`) with a full `ThemeData(useMaterial3: true, brightness: Brightness.light, scaffoldBackgroundColor: EklavyaColors.glassBgGradientMid, colorScheme: ..., extensions: const [EklavyaThemeExtension()], inputDecorationTheme: ..., dialogTheme: ..., snackBarTheme: ...)`.
   - Ensure `GlassBackground` wraps the router's `builder` child so every route shares one canvas.
5. **Step E — Sweep hardcoded feature colors:**
   - Grep `Android_App/lib/features/` for `Color(0xFF0`, `Color(0xFF1`, `Colors.white`, `Colors.black`, `Colors.cyan`, `Colors.teal`, `textPrimaryDark` and replace with token references.
6. **Step F — Golden & accessibility tests:**
   - Add golden tests for `GlassButton` (all kinds × enabled/disabled/loading), `GlassCard`, `GlassTextField` (focused/error), `ErrorState`, `EmptyState`, and one screen per persona (Student Dashboard, Parent Briefings, SuperAdmin Users) at `390×844` and `768×1024`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Pin `material_ui` & wire Flutter theme (`SHR10-GAP-03`, `SHR10-GAP-01`):** Pin `material_ui` to the locked compatible version (or migrate imports to `package:flutter/material.dart` in a separate mechanical PR); register `EklavyaThemeExtension` + Light Lavender `ThemeData` in `app.dart` | Material dialogs/inputs/snackbars use eKLAVYA tokens; reproducible builds | None |
| 2 | **Migrate Flutter tokens & glass primitives to Light Lavender (`SHR10-GAP-01`, `GAP-07`):** Execute §H Steps A–E (`colors.dart`, `design_tokens.dart`, `typography.dart`, `glass_button.dart`, `glass_background.dart`, feature hardcoded colors) | Zero dark navy/cyan surfaces or white-on-white labels anywhere in Flutter | Step 1 |
| 3 | **De-hijack Web utility overrides in batches (`SHR10-GAP-02`):** Update `components/glass/*.tsx` & `AppShell.tsx` to explicit light classes (`text-[var(--color-text-primary)]`, `btn-glow`), then migrate Student, Parent, and Auth pages off `text-white`/`bg-slate-900` shims; keep shims until the last batch lands | No dark markup relying on global `.text-white` overrides | None (parallel with Step 2) |
| 4 | **Clean up SuperAdmin amber/slate styling (`ADM02-GAP-07`, `ADM16-GAP-06`):** Replace amber/slate dark cards, black inputs, and white-on-white badges in `src/superadmin/**` with shared glass primitives (and remove dead `SuperAdminPortal.tsx`/`BlockingNotice.tsx` after owner deletion approval) | All 14 SuperAdmin routes match Light Lavender | Step 3; `ADM-21` Wave 1 |
| 5 | **Apply restrained Soft 3D & motion polish:** Standardize `.soft-3d-icon` / `.soft-3d-card` tiles on dashboards & Premium cards; enforce `GlassCapabilities.getDuration` / `prefers-reduced-motion` on all hover, page, and progress animations | Polished, non-distracting motion with 60fps scroll | Steps 2–4 |
| 6 | **Run accessibility, responsive & visual QA (§J):** Contrast audit, keyboard/TalkBack pass, `390 / 768 / 1440` layouts, Flutter golden tests, and real Chrome/Android screenshots per `STU-24`, `PAR-20`, `ADM-22` | Evidence-backed UI sign-off; zero dark-theme remnants | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR10-T01` | Flutter token & theme audit | Static check + widget test | `colors.dart` contains zero `#0B1026`, `#141E3A`, `#1B2547`, `#F5F6FA`, `#00CEC9`; `app.dart` registers `EklavyaThemeExtension` (`SHR10-GAP-01`) |
| `SHR10-T02` | Primary button contrast & states | Flutter golden + Web DOM | Gradient `#A78BFA→#6D45C6` with **white** label/spinner in enabled, pressed, and loading states; disabled state legible and non-interactive |
| `SHR10-T03` | Nested text on gradient containers | Web DOM audit | No deep-purple `.text-white` text on purple gradients (`SHR10-GAP-02`); utility-hijack rules removed after migration |
| `SHR10-T04` | Input readability & autofill | Web Chrome + Flutter widget | White/light-lavender fill, `#30204F` text, `#807394` placeholder, visible `#6D45C6` focus ring, `#BE123C` error text |
| `SHR10-T05` | Blur-disabled fallback | Flutter widget (`overrideBlurEnabled=false`) + Web `@supports` fallback | Opaque `#FBF9FF` cards with lavender border; text contrast unchanged |
| `SHR10-T06` | Reduced motion | Web Chrome + Flutter widget | `prefers-reduced-motion` / `disableAnimations=true` → transitions complete in ≤1ms (`GlassCapabilities.getDuration` → `instant`) |
| `SHR10-T07` | Contrast audit (all 3 portals + Auth) | Automated contrast + visual | All body text ≥4.5:1; icons/large text/focus indicators ≥3:1 on worst-case glass-over-orb background |
| `SHR10-T08` | Responsive layouts | Widget + Chrome `390×844`, `768×1024`, `1440×900` | Zero horizontal overflow; sidebar → drawer/rail; tables scroll or stack cleanly |
| `SHR10-T09` | Scroll & animation performance | Android profile build (mid-range device) | 60fps scroll on Dashboard, PYQ list, and Admin Users; no jank from nested `BackdropFilter`s |
| `SHR10-T10` | Zero functionality regression | Full regression suites | Backend `pytest`, Web `npm run build` + tests, and `flutter analyze` + `flutter test` pass with **zero** changes to data/API/auth logic |
| `SHR10-T11` | Screen-reader labels & live regions | TalkBack + NVDA/VoiceOver | Error/empty states announced; icon-only buttons have labels; ≥48dp touch targets |
| `SHR10-T12` | Visual evidence | Chrome & Android screenshots | Screenshots of Auth, Student Dashboard, Parent Briefings, Subscription, and SuperAdmin Dashboard attached to release report |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR10-GAP-01` (P1 — Flutter design system is still dark navy and `app.dart` bypasses `EklavyaThemeExtension`):**
   - **Evidence:** `Android_App/lib/core/design_system/tokens/colors.dart:6-66` uses `#0B1026`/`#141E3A` backgrounds, `White 8%/14%` glass, `#00CEC9` cyan secondary, and `#F5F6FA` text; `design_tokens.dart:24-28` exposes `primaryTeal`/`electricCyan`/`*Dark`; `typography.dart:60` and `glass_button.dart:79` tie primary-button text to `textPrimary`; `glass_background.dart` is a dark linear gradient; `app.dart:15-18` uses `ColorScheme.fromSeed(seedColor: Colors.deepPurple)` without registering `EklavyaThemeExtension`.
   - **Required fix:** Steps 1–2 (§H).

2. **`SHR10-GAP-02` (P1 — Web Light Lavender relies on global utility-class hijacking; 913 dark-utility occurrences & SuperAdmin amber/slate remnants):**
   - **Evidence:** `Frontend_Website/src/styles/tokens.css:238-357` globally overrides `.text-white`, `.bg-slate-900`, `.text-sky-400`, etc.; grep finds **913** `slate-900/950`, `amber-*`, dark-hex, or `textPrimaryDark` occurrences across **39** `src/` files (e.g., `SuperAdminQuestions.tsx` 45, `SuperAdminDashboard.tsx` 36, `SuperAdminAiSettings.tsx` 26, `ParentPortal.tsx` 136, `StudentTestsAndCbt.tsx` 81).
   - **Required fix:** Steps 3–4 (migrate shared components first, then portal batches, then remove shims).

3. **`SHR10-GAP-03` (P2 — Unpinned third-party `material_ui: any` dependency & stale Flutter docstrings):**
   - **Evidence:** `Android_App/pubspec.yaml:48` declares `material_ui: any` (locked to hosted `material_ui 1.10.0` in `pubspec.lock:679-686`) and is imported across `lib/` instead of `package:flutter/material.dart`; `eklavya_theme.dart`/`glass_button.dart` docstrings still reference the old dark Phase 03 spec.
   - **Required fix:** Step 1 + docstring sweep.

4. **Cross-referenced UI gaps:** `GAP-07` (Light Lavender across app), `PAR00-GAP-05`/`06` (Parent/Student dark remnants), `ADM02-GAP-07` / `ADM16-GAP-06` (SuperAdmin amber/slate & dead `BlockingNotice.tsx`), `PAR17-GAP-06` / `ADM19-GAP-03` (white-on-white nav badges).

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Migrate Flutter to Light Lavender **by changing tokens and shared primitives first** (Steps 1–2) — this updates ~80% of screens in one reviewable PR without touching feature logic.
- **Recommendation:** Avoid adding a custom font-download dependency at runtime; keep system/Inter fonts (bundle Inter locally as an asset only if offline brand consistency is required).
- **Recommendation:** Use `RepaintBoundary` around static `GlassBackground` and avoid animating `BackdropFilter.sigma` on scroll (animate opacity/elevation instead) to protect mid-range Android frame rates.
- **Assumption:** Light Lavender is the **only** theme — no dark-mode toggle or `ThemeMode.dark` should be introduced.
