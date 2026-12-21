# PHASE 14 — Premium UX, Motion & Polish

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Make the app genuinely impressive — the "wow" layer: signature motion, micro-interactions, haptics, accessibility, and performance budgets. This phase turns a feature-complete app into a delightful one, without breaking parity or budgets.
**Prerequisites:** Phases 04–13 (feature-complete).
**Estimated effort:** 3–4 days.

---

## Task 14.1 — Signature motion system

**Subtasks**

1. **Page transitions** (`core/motion/page_transitions.dart`): GoRouter-level fades + 8 px rise (duration `motionBase`, curve `standard`) matching the web's `pageEnter`; bottom-nav tabs use a shared-axis transition; sheets slide 24 px with scrim fade (150 ms).
2. **Animated canvas** (upgrade Phase-02 `FloatingOrbs`): 4 orbs (lavender `#A78BFA`, soft pink `#EADFFF`, orchid `#D946EF` at low alpha, cyan accent rare) on slow sine drifts (7 s/9 s offsets), `RepaintBoundary` + single `CustomPainter`, **paused when not visible**; honor `MediaQuery.disableAnimations` (reduced motion → static canvas).
3. **Progress sheen** on all progress indicators (already tokenized — ensure every progress bar uses `GlassProgress` sheen variant).
4. **Count-up animations** for KPI/score numbers (`CountUpText` widget, 600 ms, `standard` curve) on dashboard, results, rank predictor.
5. **Celebration moments**: streak kept (heatmap), test submitted, mastery gained — a 1.2 s lavender confetti burst (`confetti`-free custom painter; ≤ 40 particles; once per event; disabled with reduced motion).

**Test:** widget tests — transitions route correctly with animations pumped; `CountUpText` lands on exact value; reduced-motion flag disables orbs/confetti.
**Expected output:** Green; no jank in debug-profile timeline (Task 14.5).

---

## Task 14.2 — Micro-interactions & haptics

**Subtasks**

1. Press feedback everywhere: 0.96 scale + `pressedOverlay` on cards/buttons (150 ms); option selection springs (slight overshoot on exam-pattern option tiles).
2. Haptics (`HapticFeedback`): light impact on palette taps, medium on submit/confirm, selection tick on chips. Central `Haptics` helper with a settings toggle (Settings → "Vibration").
3. Pull-to-refresh: custom lavender spinner + sheen; overshoot bounce on lists.
4. Empty/error states animate in (fade + rise); skeletons shimmer (already in kit — verify all pages swapped loaders for them).

**Test:** widget tests — haptic helper fires expected feedback types (mocked); toggle disables.
**Expected output:** Green.

---

## Task 14.3 — Signature screens pass

**Subtasks** (elevate the five screens a user sees most):

1. **Welcome** — animated logo reveal (scale+fade), staggered feature-card entrance, gradient text title.
2. **Child dashboard** — greeting header with date-aware copy, countdown ring animated on load, section entrances staggered 40 ms.
3. **CBT runner** — question card parallax-safe fade between questions, palette bottom-sheet spring, timer chip pulse under 5 minutes (rose), submit summary stagger.
4. **Mentor chat** — bubble entrance (8 px rise), typing dots, streaming text reveal per delta (30 ms char cadence cap), stage chips crossfade.
5. **Results** — score ring sweep animation, bars grow from 0, insights stagger.

**Test:** widget tests for each animation's end-state (pump until settled); golden tests for the five screens against approved captures (`test/goldens/premium/`).
**Expected output:** Goldens approved; tests green.

---

## Task 14.4 — Accessibility & inclusion

**Subtasks**

1. Every touch target ≥ 44×44; contrast checked against the lavender palette (text primary `#30204F` on white glass ≥ 12:1; secondary `#6B5B85` ≥ 4.5:1 — write a token contrast test).
2. Semantics: page titles announced, bottom-nav labels, option tiles read as "Option A, <content>, selected/not selected", palette squares read "Question 5, answered", images/icon-only buttons labeled; input fields with labels + error announcements.
3. Dynamic text scaling to 130% without overflow (run an overflow sweep test at `textScaleFactor` 1.3 on the top 15 screens).
4. Reduced-motion honored globally (canvas, confetti, transitions, shimmer).

**Test:** `test/a11y/` — contrast test (table-driven), semantics traversal on the top 15 screens, 1.3× text-scale overflow sweep, reduced-motion flag test.
**Expected output:** Green.

---

## Task 14.5 — Performance budgets

**Subtasks**

1. Cold start < 3 s to Welcome on a mid-range Android (measure with `flutter run --profile` + timeline; defer non-critical init; keep `main()` minimal).
2. Dashboard parallel fetch (single `Future.wait`) — already architected; verify with a network-stall test.
3. Image caching via `cached_network_image`; PYQ/NCERT lists paginated (never > 50 items in memory per page).
4. Palette mutations < 5 ms (engine test from Phase 06) and no rebuilds outside the palette region during CBT (verify with `RepaintBoundary` audit — add boundaries around question card, palette, timer).
5. Timeline audit: no raster > 16.7 ms frames on dashboard scroll / CBT navigation in profile mode; document results in phase notes.

**Test:** performance test harness (`integration_test/perf_test.dart`) asserting the budgets; unit test for palette latency.
**Expected output:** Budgets met or documented deviations approved.

---

## Phase 14 test files

`test/core/motion/*_test.dart`, `test/a11y/*_test.dart`, `test/goldens/premium/*`, `integration_test/perf_test.dart`.

## Expected Output of Phase 14

1. A coherent, restrained-luxury motion system faithful to the web feel.
2. Accessibility sweep + performance budgets green.

## Definition of Done

- [ ] All animations honor reduced motion.
- [ ] A11y suite green; contrast tests pass on tokens.
- [ ] Performance budgets measured and met.
- [ ] `flutter analyze` baseline not exceeded.
