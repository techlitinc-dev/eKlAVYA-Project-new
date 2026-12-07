# Phase 03 — Expected Output & Sign-off

## Deliverables

1. Flutter `core/design_system/` contains the full token set, theme, glass surface/background, all
   shared components, and a development-only catalog with golden tests.
2. Web exposes equivalent Tailwind v4 tokens, glass utilities, all components, and `/design-system`.
3. Contrast, semantics, keyboard/focus, touch targets, reduced motion, and blur fallback pass.
4. Neither components nor catalogs provide fabricated runtime feature data.

## Verification checklist

### Token exactness

- [x] Colors match `text.md` §2.1, including all ARGB alpha values and `GlassFallbackSolid #1B2547`.
- [x] Blur is 8/16/24; elevations are 2/6/12 with black at 30%.
- [x] Radii are 8/16/24/32 and spacing is 4/8/12/16/24/32/48.
- [x] Typography is Display 32/40 Bold, H1 24/32 SemiBold, H2 20/28 SemiBold, Body 16/24 Regular,
      BodySmall 14/20 Regular, Caption 12/16 Medium, Button 14/20 SemiBold.
- [x] Motion is 150/250/400 ms and reduced-motion behavior works on Flutter and web.
- [x] CSS variables map one-to-one to Dart token semantics.

### Flutter

- [x] `cd Android_App && flutter analyze && flutter test` succeeds.
- [x] `flutter test test/core/design_system` passes all widget and golden tests.
- [x] Catalog renders every component/state on blur-capable and fallback configurations.
- [x] `BackdropFilter` affects only the backdrop; text and icons remain crisp.
- [x] `MediaQuery.disableAnimations` produces static skeletons and instant component transitions.
- [x] `/design-system` is unavailable in release configuration.
- [x] Long lists use opaque rows without per-row blur.

### Web

- [x] `npm run build` succeeds in `Frontend_Website`.
- [x] All components listed in `instructions.md` Step 13 exist.
- [x] `/design-system` renders every component and state toggle.
- [x] Icon-only controls have `aria-label`; sortable headers have `aria-sort`; errors use alerts.
- [x] No npm dependency was added.

### Accessibility

- [x] `TextPrimary` and `TextSecondary` meet contrast targets on gradient and opaque fallback.
- [x] `Error`/`Primary` are restricted to large text, icons, fills, and borders.
- [x] Every status uses icon + text, never color alone.
- [x] Focus is visible; dialogs/sheets trap and restore focus appropriately.
- [x] Flutter targets are at least 48 logical pixels; web targets are at least 44 px.
- [x] Dynamic text scaling does not hide labels, errors, scores, or actions.

### Real-data audit

- [x] Feature-card constructors require caller-provided values and contain no default domain records.
- [x] Production questions, scores, analytics, exams, schedules, and status values come from parsed
      endpoint models.
- [x] Fixed labels/state inputs exist only in design-system tests/catalogs and are not production data.
- [x] Empty, loading, and error components do not fabricate content.
- [x] Backend-derived value sets match Phase 01; unknown values use a labelled INFO state.

## Gap log

| # | Item | Handling |
|---|---|---|
| 1 | Backend writes `scheduled` outside `TestStatus` (Phase 01 gap #4) | Accept/map the real literal to SCHEDULED; never invent another status |
| 2 | Flutter system sans vs web Inter | Intentional; parity is scale/weight, not glyph identity |
| 3 | Blur performance varies by Flutter renderer/device | Use shared opaque fallback after real performance verification |

## Sign-off rule

Phases 04+ start only when all applicable checks pass. Token changes require updating this phase and
re-running Flutter golden/accessibility checks and the web build.
