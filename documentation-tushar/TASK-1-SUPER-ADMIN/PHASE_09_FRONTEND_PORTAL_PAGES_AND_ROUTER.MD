# PHASE 09 — Frontend: Portal Pages, Shell & Router

**Workstream:** Task 1 — Super Admin Portal
**Goal:** Build the complete React portal under `Frontend_Website/src/superadmin/` consuming every Phase 02–08 endpoint, in the Light Lavender design system, with role-guarded routing.
**Prerequisites:** Phases 02–08 (APIs live).
**Estimated effort:** 3–5 days.

---

## Task 9.1 — Module scaffold, API client & types

**Subtasks**

1. Files (create under `Frontend_Website/src/superadmin/`):
   - `types.ts` — DTO interfaces mirroring every Phase-01 contract (KPIs, users, questions, flashcards, colleges, assessments, monitoring feeds, system config, audit entries).
   - `api.ts` — thin typed wrappers over the shared Axios instance (`src/lib/api.ts`): one function per endpoint, errors surfaced as `ApiError {code, message, details, request_id}`.
   - `components/SuperadminPanel.tsx` — sidebar shell: grouped nav (Overview / Governance: Users, Subscriptions / Content: Questions, Content / Operations: Assessments, Monitoring / System: AI Settings), top bar with env badge + admin email + logout.
   - `components/RequireSuperadmin.tsx` — route guard reading `AuthContext`; requires `role === 'superadmin'`, else redirect `/superadmin/login`.
2. Wire routes in `src/App.tsx` (inside a `/superadmin` route tree wrapped by `RequireSuperadmin`, except `/superadmin/login`):
   `/superadmin/login`, `/superadmin/dashboard`, `/superadmin/users`, `/superadmin/subscriptions`, `/superadmin/questions`, `/superadmin/content`, `/superadmin/assessments`, `/superadmin/monitoring/:feed(tests|submissions|analytics|schedules)`, `/superadmin/ai-settings`.
3. Store the SuperAdmin session via the existing `AuthContext` multi-role session; logout calls `POST /logout` then clears.

**Files:** `src/superadmin/{types.ts, api.ts}`, `src/superadmin/components/*`, `src/App.tsx`, `src/context/AuthContext.tsx` (only if the role type needs `superadmin` added).

**Test:**
```bash
cd Frontend_Website && npm test -- superadmin
```
**Expected output:** Component smoke tests pass — guard redirects non-superadmin sessions to login; sidebar renders all 9 nav targets; `api.ts` functions map 1:1 to contracts (snapshot test on URL paths).

---

## Task 9.2 — Login page

**Subtasks**

1. `pages/SuperAdminLogin.tsx` — centered glass card on `.glass-page-bg`: email + password fields (`GlassTextField`), gradient CTA (`.btn-glow`), error banner on 401 (generic copy), 429 shows `Retry-After` countdown, loading state on the button.
2. On success: persist session via `AuthContext`, navigate `/superadmin/dashboard`.
3. Accessibility: labels tied to inputs, `aria-invalid` on errors, keyboard-submit works.

**Test:** unit test mocks `api.login` — 200 navigates; 401 shows error; 429 shows countdown.
**Expected output:** Green.

---

## Task 9.3 — Executive dashboard

**Subtasks**

1. `pages/SuperAdminDashboard.tsx` consuming `GET /overview`:
   - KPI strip (8 stat cards with count-up animation), subject/exam distribution bars, health panel (per-dependency StatusPill + storage backend label), audit tail list (last 20, relative timestamps), "1-Click Demo" buttons (student/parent) calling `POST /demo-session` then showing a toast with the demo role activated via the demo role switcher.
2. Poll `/overview` every 60 s with `AbortController` cleanup; manual refresh button; skeleton loaders for every section; `ErrorState` with retry on failure (show the 502 code from H-5).
3. Every number renders from the API — hardcoded values are a defect (regression test: mock API returns distinctive values, assert they appear).

**Test:** unit + SSR render tests with mocked API.
**Expected output:** Green — all sections render mocked values; error path shows `ErrorState` with the upstream code.

---

## Task 9.4 — Users & Subscriptions pages

**Subtasks**

1. `pages/SuperAdminUsers.tsx`:
   - `DataTable` with server pagination (limit/offset controls), `FilterBar` (search input, role, plan chips).
   - Row actions open `GlassBottomSheet` with the five actions (grant/revoke premium, unlock/trigger Concept Wall, award XP, reset chat cap); each action: confirmation `GlassDialog` → reason input for wall actions → success `StatusPill` toast; errors surfaced with the API code.
   - Idempotency: generate a fresh `Idempotency-Key` (crypto.randomUUID) per action attempt.
2. `pages/SuperAdminSubscriptions.tsx`: status filter tabs, plan table (with active subscribers + MRR), inline edit drawer for plan price/discount/active (PUT), payments report cards (totals + recent transactions).
3. Both pages: skeletons, empty states, error states with retry.

**Test:** unit tests with mocked API for: pagination math, filter application, action dialogs (award XP idempotency key regenerated on retry), plan edit round-trip.
**Expected output:** Green.

---

## Task 9.5 — Questions CMS page

**Subtasks**

1. `pages/SuperAdminQuestions.tsx` with four tabs:
   - **Bank** — `DataTable` of questions (exam/year/subject/chapter/type/published), server pagination + filters; row opens an editor drawer: all fields, live KaTeX preview of statement/solution (reuse `LatexRenderer`), options editor for MCQ, numeric answer for NAT; save → POST/PUT; publish toggle; delete with `ConfirmDialog`.
   - **Import** — CSV paste/upload box, `dry_run` toggle, results panel showing `{imported, skipped, errors[]}` per row.
   - **Coverage** — per-(exam, subject) table: chapters, questions, % with solutions, duplicate candidates.
   - **Reports** — deduplicated issue list, resolve action (`fixed` with optional corrected payload / `rejected` with note), plus Documents sub-tab: upload PDF (client pre-checks size ≤ 25 MB + `.pdf` extension; server re-validates), metadata list with sha256.
2. Optimistic UI off for destructive actions; every mutation refetches the affected slice only.

**Test:** unit tests — editor validation mirrors backend bounds; CSV error table renders row messages; publish toggle flips StatusPill.
**Expected output:** Green.

---

## Task 9.6 — Content, Assessments, Monitoring, AI Settings pages

**Subtasks**

1. `pages/SuperAdminContent.tsx` — tabs: **Flashcards** (deck/subject/chapter filters, create form with front/back + takeaways, delete with seeded-card guard), **Cutoffs** (college table + branch-matrix editor per college, validated numeric inputs, PUT per branch row).
2. `pages/SuperAdminAssessments.tsx` — two sections (custom tests, assignments) with their columns from Phase 7.2, paginated, filters by status/date.
3. `pages/monitoring/MonitoringShell.tsx` + `TestsMonitoring.tsx`, `SubmissionsMonitoring.tsx`, `AiResultsMonitoring.tsx`, `SchedulesMonitoring.tsx` + `useMonitoringFeed.ts` hook:
   - Feed pages consume their Phase-07 endpoints (this replaces the current disconnected UI — GAP-025), auto-refresh 30 s, show `generated_at` freshness ("updated 12 s ago"), mock/fallback badges from `provider_status`/`source`, volatility badges where `durability: "volatile"`, and workflow-stats cards on the shell.
4. `pages/SuperAdminAiSettings.tsx` — config form bound to the read surface (all numeric fields with min/max from Phase 8.3), optimistic-concurrency token (`expected_updated_at`), SOUL prompt card (hash + length; "Reveal full prompt" button → `?reveal=full` with audit note), audit-log table (paginated `audit_offset`), runtime status chips (turns consumed today, current rate limit, maintenance toggle **with its own confirm dialog**).

**Test:** unit tests for every page with mocked APIs; monitoring hook test asserts polling with cleanup and empty-feed honesty (renders EmptyState, not sample rows).
**Expected output:** Green.

---

## Task 9.7 — Cross-cutting UI quality

**Subtasks**

1. Every page: `SkeletonLoader` → content → `EmptyState`/`ErrorState` patterns; no dead buttons.
2. All timestamps relative + title with absolute ISO; all amounts in ₹ with 2 dp.
3. Responsive: sidebar collapses to a drawer < 1024 px (reuse the accessible drawer pattern from `AppShell.tsx` — aria-expanded/controls, Escape to close, 44px targets).
4. Reduced-motion respected (global CSS already handles it).

**Test:** `npm run build` clean; `npm test` full suite green; manual checklist renders at 1440/1024/390 widths (record screenshots in the phase notes).
**Expected output:** Green build + tests; screenshots attached.

---

## Phase 09 test files to create

- `Frontend_Website/test/superadmin/api.test.ts` (URL map)
- `Frontend_Website/test/superadmin/guard.test.tsx`
- `Frontend_Website/test/superadmin/pages/*.test.tsx` (one per page, mocked API)

## Expected Output of Phase 09

1. A fully wired portal: 10 routes, 9 nav targets, every Phase 02–08 endpoint consumed.
2. All monitoring feeds live (no disconnected pages).
3. Consistent loading/empty/error UX across the portal.

## Definition of Done

- [ ] `npm test` and `npm run build` green.
- [ ] No page renders hardcoded data (mocked-API regression tests prove it).
- [ ] Every destructive action has a confirmation + reason where required.
- [ ] Accessibility pass on login + shell (labels, focus, keyboard).
