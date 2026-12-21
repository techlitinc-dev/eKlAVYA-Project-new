# PHASE 02 — Design System: Light Lavender Tokens & Glass Component Kit

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Replace the stale dark palette with the **exact Light Lavender Luxury system** from the website (`Frontend_Website/src/styles/tokens.css`) and build the full glass component kit every feature phase reuses.
**Prerequisites:** Phase 01.
**Estimated effort:** 2–3 days.
**Why this phase exists:** `ANALYSIS.MD` §4.2 — the app's `colors.dart` ships `#0B1026/#6C5CE7` (old dark theme) while the web is now light lavender. Parity requires a faithful re-map.

---

## Task 2.1 — Color token re-map (exact values)

**Subtasks**

Rewrite `lib/core/design_system/tokens/colors.dart` (delete every old constant):

| Token | Dart constant | Value (from `tokens.css`) |
|---|---|---|
| Canvas gradient start/mid/end | `glassBgGradientStart / Mid / End` | `#FAF8FF` / `#F8F5FF` / `#F1EAFF` |
| Pearl | `pearl` | `#FFFFFF` |
| Soft pink | `softPink` | `#EADFFF` |
| Primary | `primary` | `#A78BFA` |
| Primary mid | `primaryMid` | `#8B5CF6` |
| Primary strong | `primaryStrong` | `#6D45C6` |
| Primary deep | `primaryDeep` | `#5732A8` |
| Secondary | `secondary` | `#7C3AED` |
| Accent orchid | `accentOrchid` | `#D946EF` |
| Success | `success` | `#059669` |
| Warning | `warning` | `#B45309` |
| Error | `error` | `#E11D48` |
| Danger text | `dangerText` | `#BE123C` |
| Glass surface | `glassSurface` | `Colors.white.withValues(alpha: 0.62)` |
| Glass surface strong | `glassSurfaceStrong` | `Colors.white.withValues(alpha: 0.84)` |
| Glass border | `glassBorder` | `#A78BFA @ 26%` |
| Glass highlight | `glassHighlight` | `Colors.white @ 95%` |
| Text primary | `textPrimary` | `#30204F` |
| Text secondary | `textSecondary` | `#6B5B85` |
| Text muted | `textMuted` | `#807394` |
| Text disabled | `textDisabled` | `#807394 @ 48%` |
| Fallback solid | `glassFallbackSolid` | `#FBF9FF` |
| Pressed overlay | `pressedOverlay` | `#A78BFA @ 10%` |
| Focus ring | `focusRing` | `#8B5CF6 @ 28%` |
| Shadow | `shadow` | `#6D45C6 @ 10%` |
| Scrim | `scrim` | `#30204F @ 26%` |
| CTA gradient | `ctaGradient` (getter) | `linear 135°: #A78BFA → #8B5CF6 (48%) → #6D45C6` |
| Text gradient | `textGradientLavender` (getter) | `94°: #6D45C6 → #8B5CF6 (45%) → #C026D3` |

Also add status tints used on the web: emerald scale (success bg `#ECFDF5`, text `#047857`), amber (`#FFFbeb`/`#B45309`), rose (`#FFF1F2`/`#BE123C`).

**Files:** `lib/core/design_system/tokens/colors.dart`.

**Test:** `test/core/design_system/colors_test.dart` — asserts every constant's hex equals the table above (source of truth for the whole app).
**Expected output:** Green; grep proves no `#0B1026|#6C5CE7|#A29BFE` remains anywhere in `lib/`.

---

## Task 2.2 — Spacing, shape, typography, elevation, motion tokens

**Subtasks**

1. `spacing.dart` — 4 px grid: `s1=4, s2=8, s3=12, s4=16, s5=20, s6=24, s8=32, s12=48`.
2. `shapes.dart` — radii from tokens.css: `s=8, m=16, l=24, xl=32`; plus `chip=999`.
3. `typography.dart` — Inter-equivalent (bundle `Inter` via `google_fonts` OR ship assets; pick one and document): display 32/40 bold, h1 28/36, h2 22/30 semibold, h3 18/26 semibold, body 16/24, bodySmall 14/20, caption 12/16, button 16 semibold; colors default to `textPrimary`.
4. `elevation.dart` — shadows from tokens.css: sm `0 2 8 -2 / 7%`, md `0 6 20 -6 / 10%`, lg `0 14 36 -12 / 15%`, xl `0 22 48 -16 / 18%`, plus `glowPurple = 0 6 22 -5 / 38%`.
5. `motion.dart` — durations: fast 150 ms, base 250 ms, slow 400 ms; curves: `Cubic(0.2, 0, 0, 1)` standard.

**Files:** `lib/core/design_system/tokens/{spacing,shapes,typography,elevation,motion}.dart`.

**Test:** token tests assert every number/hex.
**Expected output:** Green.

---

## Task 2.3 — Theme + page background

**Subtasks**

1. `eklavya_theme.dart` — `ThemeData` (useMaterial3): colorScheme from tokens (primary `#8B5CF6`, surface `#FBF9FF`, error `#E11D48`), scaffold background transparent, textTheme wired to tokens, splash/ripple in `pressedOverlay`.
2. `glass_page_background.dart` — the signature canvas: `Container` with linear gradient `#FAF8FF→#F8F5FF→#F1EAFF` + three radial lavender glows (top-left `#A78BFA @ 28%`, top-right `#EADFFF @ 85%`, bottom `#C4B5FD @ 32%`) + a custom-painted dot lattice (28 px grid, 1 px dots `#6D45C6 @ 5.5%`) + **floating orbs**: 3–4 softly blurred circles (`BackdropFilter` only where cheap; prefer pre-blurred `Image`/`MaskFilter`) drifting on 7–9 s sine loops (Phase 14 tunes this; here provide `FloatingOrbs` with a `static` mode).
3. Dark-mode note: web is light-only; ship light-only and document the decision.

**Files:** `lib/core/design_system/eklavya_theme.dart`, `lib/core/design_system/glass_page_background.dart`, `lib/core/design_system/components/floating_orbs.dart`.

**Test:** golden test `glass_background_test.dart` — renders background + orbs; compared against approved golden (store under `test/goldens/`).
**Expected output:** Golden matches (tolerance 0.2%); no "A RenderFlex overflow" logs.

---

## Task 2.4 — Glass component kit

**Subtasks** — implement each in `lib/core/design_system/components/`, mirroring the web component contracts (`src/components/glass/*`):

1. `glass_card.dart` — translucent white fill (`glassSurface`), 1 px `glassBorder`, top specular highlight (1 px white gradient line), radius `l`, elevation `md`; variants: `standard`, `strong`, `well`, `soft3d` (layered gradient + inner shadows).
2. `glass_button.dart` — variants `primary` (CTA gradient + glow shadow, white text, −1.5 px lift on press), `secondary` (outlined lavender), `danger`, `ghost`; `isLoading` swaps label for 16 px spinner; disabled = desaturated lavender fill (`#EDE9FE→#E3D9FA`, `#71648C` text) — never grey.
3. `glass_text_field.dart` — label, hint (`textMuted`), filled `glassSurfaceStrong`, radius `m`, focus ring `focusRing`, error text `dangerText`, optional prefix/suffix icon.
4. `glass_chip.dart` + `glass_filter_chip.dart` — selected state: `#A78BFA @ 12%` bg + `primaryStrong` border + text; unselected: glass surface, `textSecondary`.
5. `status_pill.dart` — types success/warning/error/info/neutral per web StatusPill colors.
6. `glass_dialog.dart`, `glass_bottom_sheet.dart` — scrim `#30204F @ 26%`, strong glass surface, radius `xl` top for sheets.
7. `glass_progress.dart` — linear progress with animated lavender sheen (`progressSheen`: 200% wide gradient, 2.8 s loop) + circular variant.
8. `skeleton_loader.dart` — shimmer: `glassSurfaceStrong` base + moving white 40% gradient (respect reduced-motion via `MediaQuery.disableAnimations`).
9. `empty_state.dart`, `error_state.dart` — icon tile (soft-3d), title, message, action button (`onRetry` for errors).
10. `data_table.dart` — column headers with sort arrows, row hover/press, horizontal scroll, keyboard-scrollable semantics label.
11. `glass_icon_button.dart` — 44×44 min touch target, `pressedOverlay` feedback.
12. `latex_renderer.dart` — tokenizes `$...$` / `$$...$$`; renders alternating `Text` (typography body) and `Math.tex` (flutter_math_fork); HTML entities unescaped; display-mode centered with 8 px vertical padding.
13. `app_shell.dart` — shared scaffold: `GlassPageBackground` + content; student shell gets bottom nav (Dashboard, Mentor, Tests, Revision, More) with animated indicator; parent shell gets bottom nav (Home, Reports, Schedule, More).

**Files:** all under `lib/core/design_system/components/`, exported from `design_system.dart`.

**Test:**
```bash
flutter test test/core/design_system/
```
Widget tests: every component renders all variants; button loading/disabled states; LatexRenderer splits 3 inline + 2 display math segments correctly; golden tests for card/button/chip/pill.
**Expected output:** All green; goldens approved.

---

## Task 2.5 — Design-system catalog page

**Subtasks**

1. `design_system_catalog_page.dart` (debug-only route `/dev/design-system`): renders every token swatch + component variant, mirroring the web's `DesignSystemPreview.tsx`.
2. Used by Phase 14 for visual QA vs the website screenshots.

**Test:** widget test — catalog renders without overflow at 390×844 and 1024×768.
**Expected output:** Green.

---

## Expected Output of Phase 02

1. Exact Light Lavender token set + theme + signature background.
2. 15+ glass components with tests and goldens.
3. Zero references to the old dark palette.

## Definition of Done

- [ ] `colors_test.dart` passes with values verbatim from the table (cross-checked against `tokens.css`).
- [ ] Old dark hex codes absent from `lib/`.
- [ ] Component kit tests + goldens green.
- [ ] Catalog page renders every component.
