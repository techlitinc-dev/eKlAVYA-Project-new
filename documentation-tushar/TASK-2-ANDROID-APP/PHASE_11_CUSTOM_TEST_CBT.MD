# PHASE 11 — Custom Test Generator & NTA CBT

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** The 2-step Custom Test Generator wizard and fullscreen custom-test CBT — reusing the Phase-06 test engine, with homework join-code entry for parity with `StudentTestsAndCbt.tsx`.
**Prerequisites:** Phases 06, 10.
**Estimated effort:** 3–4 days.

---

## Task 11.1 — Contract

**Subtasks**

| App page | Route | API (see `endpoints.md` §6–7) | Web equivalent |
|---|---|---|---|
| CTG step 1 | `/child/tests/custom/step1` | `GET /api/custom-test/build/step1` | CTG wizard step 1 |
| CTG step 2 | `/child/tests/custom/step2` | `POST /api/custom-test/build/step2`, `POST /api/custom-test/generate` | wizard step 2 |
| Custom CBT runner | `/child/tests/custom/:testId/runner` | `POST /api/custom-test/submit` | fullscreen CBT |
| Homework join | join entry on tests hub | assignment code lookup + fetch (marks router §9) | homework join |
| Custom analysis | results reuse | `GET /api/custom-test/analysis/{test_id}` (owner-scoped) | analysis view |

---

## Task 11.2 — CTG wizard

**Subtasks**

1. `features/custom_test/presentation/pages/ctg_step1_page.dart` — exam + subject selector from `build/step1` (subject cards with `availableQuestions` counts, multi-select).
2. `ctg_step2_page.dart` — chapters for selected subjects with per-chapter question allocation steppers (max = chapter total), suggested durations chips (30/45/60/90/180) + custom minutes (30–180); summary strip (total questions, total time); "Generate Test" → `POST /api/custom-test/generate` → on success navigate to runner with the returned payload (the Phase-06 engine persists it pre-timer, per GAP-009 contract).
3. Validation: at least 1 question total; duration within bounds; chapter allocation ≤ available.

**Test:** controller/widget tests — step1 fetch; allocation steppers clamp at chapter totals; generate success → navigation with payload; validation errors block generate.
**Expected output:** Green.

---

## Task 11.3 — Custom CBT runner (engine reuse)

**Subtasks**

1. `custom_test_runner_page.dart` — identical UX to the Phase-06 runner (immersive, palette sheet, NAT keypad, submit summary), driven by the same `TestSessionController` with the custom-test submit endpoint configured per test type.
2. Custom specifics: exam-derived marking scheme from the payload (+4/−1 default, NEET-style variants honored); per-section palette grouping when subjects > 1 (section tabs above the palette grid).
3. After confirmed submit → custom analysis fetch → reuse Phase-07 results UI (discriminate `type: custom`; percentile card only when provided).

**Test:** engine-level tests already cover persistence/offline; add widget tests — section tabs filter palette; marking scheme banner; analysis hand-off with custom payload.
**Expected output:** Green.

---

## Task 11.4 — Homework join + assignments

**Subtasks**

1. Join entry on the tests hub: 6-character code input → lookup → assignment summary sheet (title, subject, question count, due date, teacher/parent name) → "Start Assignment" → launches the assignment runner (timed, no palette marking — answered/not-answered states only) → submit → score + rank display.
2. Classroom/homework honesty (GAP-015): parent-created assignments are currently backend-blocked (403) — the app surfaces the API error verbatim ("creation restricted") rather than faking; student-side join/submit works against the real endpoints.

**Test:** widget tests — join lookup success/not-found; assignment runner submit; restricted-creation error surface.
**Expected output:** Green.

---

## Phase 11 test files

`test/features/custom_test/**` (wizard controllers/pages, runner reuse, join flow).

## Expected Output of Phase 11

1. Full CTG wizard → generation → CBT → analysis loop on mobile.
2. Homework join/run flow with honest backend-error surfacing.

## Definition of Done

- [ ] Custom runner reuses the shared engine (no forked palette/timer logic).
- [ ] Offline/restore/idempotency guarantees identical to diagnostic (engine-level).
- [ ] Analysis view renders custom payload with owner-scoped fetch.
- [ ] Parity rows implemented.
