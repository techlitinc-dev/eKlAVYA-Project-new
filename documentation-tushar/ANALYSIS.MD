# eKlAVYA (Mentor AI) — Complete Source-Code Analysis

**Analysis date:** 2026-12-16
**Audited tree:** `/home/techlit/Documents/eKlAVYA-Project-new`
**Baseline commit:** `db90a353ea943e9987a9b144428eb20f6daea8f9` — *feat: all-roles subscription billing & light lavender luxury UI redesign* (2026-12-15)
**Auditor context:** This analysis was performed to ground two new workstreams documented in this folder — **Task 1: Super Admin development** (`TASK-1-SUPER-ADMIN/`) and **Task 2: Android application development** (`TASK-2-ANDROID-APP/`). Both workstreams already have partial/complete implementations in the tree; the phase documents in this folder are written as complete, standalone build instructions so an AI agent can reproduce, extend, or harden them.

> **Verification standard used in this analysis:** source tracing + the automated evidence recorded in `GAP.md` (the project's own 2026-12-12 audit). No browser or Android-emulator sessions were run for this analysis; where a claim rests on code tracing only, it is marked `[INFERRED]`.

---

## 1. What the System Is

eKlAVYA / Mentor AI is a JEE/NEET exam-preparation platform with three roles and three clients:

| Role | Authenticates via | Client(s) |
|---|---|---|
| **Parent** | `POST /api/auth/login/email` (JWT, `role=parent`) | Web (`Frontend_Website/`), Flutter (`Android_App/`) |
| **Student (Child)** | `POST /api/auth/login/child` (JWT, `role=student`) | Web, Flutter |
| **SuperAdmin** | `POST /api/superadmin/login` (bcrypt + JWT, `role=superadmin`) | Web only (`/superadmin/*`) |

- **Backend:** FastAPI (`Backend/main.py`), Firestore with an in-memory fallback, Gemini AI integrations, Razorpay payments, FAISS/vector RAG. ~40 routers under `Backend/routers/`, ~70 services under `Backend/services/`.
- **Web:** React 19 + TypeScript + Vite + Tailwind CSS v4 (`Frontend_Website/src/`). Current design system = **Light Lavender Luxury** (see §4.1).
- **Android:** Flutter + Riverpod + GoRouter + Dio (`Android_App/lib/`), feature-first clean architecture.
- **Run:** `./run.sh` → backend on `:8000`, web on `:3000`.

---

## 2. Verified State of the Codebase (from project audit evidence)

The project's own audit (`GAP.md`) recorded these check results (all re-quoted, not re-executed here):

| Check | Result |
|---|---|
| `cd Frontend_Website && npm test` | **72 passed, 0 failed** (Node/SSR/component checks — not real-browser) |
| `cd Frontend_Website && npm run build` | **Passed** (~1.28 MB main chunk; size warning) |
| `cd Backend && pytest -q` | **395 passed** (368 default + 27 Phase-0 security tests; conftest excludes some legacy suites) |
| MARKS/SATHEE suite (explicit) | **63 passed** |
| Isolated parent/student API journey | Registration → login → preferences → child → exam → diagnostic start/submit/results → analytics → notebook → custom test → Hermes all returned expected success classes (in-memory) |
| `flutter analyze` | **148 info-level findings**, exit code 1 (not clean) |
| Full `flutter test` | Stalled after ~27 min; log showed **303 passes, 2 timeouts**, no final summary |
| `flutter build apk --debug` | **Passed** (release unverified) |
| Browser / Android-emulator E2E | **Not performed** — therefore **0 of 109 audited features are "COMPLETE AND VERIFIED"** under the audit's own standard |

**Bottom line:** the codebase has substantial breadth and its API-level security posture was materially improved by the 2026-12-12 "Phase 0" remediation (GAP-001…GAP-010 re-tested), but it is **not release-ready** and carries heavy verification debt.

---

## 3. Architecture Map (as implemented)

### 3.1 Backend (`Backend/`)

- **Entry:** `main.py` — CORS (explicit origins in prod), `RateLimitMiddleware`, `no_store_api_responses`, request-ID + observability middleware, documented error envelope (`core/errors.py`), `/health`, `/ready`, `/metrics` (bearer-protected).
- **Auth model:** HS256 JWT with `sub`, `role`, `exp`. Roles: `parent`, `student`, `superadmin` (+ legacy `/api/v1` teacher role not connected to the main client journey).
- **Shared principal:** `middleware/testing_auth.py` provides one verified principal used by legacy routers after the Phase-0 rewrite; `middleware/auth_middleware.py` handles session revocation state (fails closed in production).
- **Key domains** (router → service): Auth/Login/Verification; Onboarding (preferences, child, exam); Hermes AI mentor (SOUL prompt, micro-topic state machine, 11 languages, Concept Wall, daily summaries); MARKS ecosystem (CPYQB PYQ bank, 2-step Custom Test Generator, NTA-style CBT, RFC flashcards, Smart/Error Notebooks, homework assignments, heatmaps/leagues, NEET NCERT modules); SATHEE AI Hub (Vision OCR, SSE doubt solver, similar questions, OMR grader, rank predictor, college cutoffs); Diagnostic tests; Adaptive schedules; Study center + study materials; Analytics; Payments (Razorpay); Gamification; RAG/vector search; **SuperAdmin** (`superadmin_router.py`, ~1,970 lines, 40+ endpoints).
- **Persistence:** mixed — real Firestore for selected paths (PYQ attempts, custom tests/attempts, RFC mastery, error notebook, assignments, daily activity), process-global dictionaries for others, static JSON for PYQ/colleges/flashcard seeds. This mix is a central finding (§5).

### 3.2 Web (`Frontend_Website/src/`)

- `App.tsx` route table; `context/AuthContext.tsx` multi-role session + demo role switcher; `lib/api.ts` (Axios + 401 refresh), `lib/sse.ts` (POST-initiated chunked SSE).
- Pages: `LandingAndAuth`, `ParentPortal`, `SuperAdminPortal`, `DesignSystemPreview`, `student/*` (Dashboard, Mentor, PyqAndNcert, TestsAndCbt, RevisionAndTools, AiProcessingStatus, ChildResults, ChildSchedule), `parent/*`, `schedule/DayDetail`.
- **SuperAdmin module** `src/superadmin/`: `SuperadminPanel.tsx` sidebar + `RequireSuperadmin.tsx` guard; pages — Login, Dashboard, Users, Questions, Content, Assessments, Subscriptions, AiSettings, plus `pages/monitoring/` (Tests/Submissions/AiResults/Schedules monitoring shell).
- **Design system:** `src/styles/tokens.css` (Tailwind v4 `@theme`) + `src/components/glass/` (24 glass primitives), `components/schedule/`, `components/analytics/`.

### 3.3 Android (`Android_App/lib/`)

- Feature-first clean architecture: `core/` (config, design_system, network, session, logging), `router/`, `features/` — implemented: `auth`, `parent`, `child`, `analytics`, `schedule`, `custom_test`, `mentor`, `pyq`, `revision`, `tools`, `ai_hub`, `payment`, `onboarding`.
- Riverpod `StateNotifier` controllers, `ApiResult<T>` sealed type, Dio with Bearer + 401-refresh interceptor, `flutter_secure_storage` role-isolated sessions, `shared_preferences` offline-first CBT payloads + submission queue.
- ⚠ **The Flutter design tokens are stale** (see §4.1).

### 3.4 Supporting material

- `endpoints.md` (root, 1,280 lines) — accurate, current API reference for the eKlAVYA backend; the canonical input for any agent work.
- `Ref_Docs/openapi.yaml` + `Backend/openapi.json` — machine-readable specs.
- `GAP.md` — 56-record audit (P0×11, P1×29, P2×13, P3×3); authoritative gap register.
- `documentation/` + `flutter-docs/` — 13 phase folders each (historic build docs for the web and Android workstreams).

---

## 4. Documentation / Code Inconsistencies Found (documentation drift)

1. **Stale color tokens in `design.md` (root), §7.1.** It documents a dark-first palette (`--color-primary: #1589EE`, `#38BDF8`, `#F59E0B`, `#8B5CF6` review color, `--heatmap-*` tokens) and claims tokens live in `src/index.css`. **Actual:** the site was redesigned to **Light Lavender Luxury** on 2026-12-15; tokens live in `src/styles/tokens.css` (`--color-primary: #a78bfa`, `--color-primary-mid: #8b5cf6`, `--color-primary-strong: #6d45c6`, canvas `#faf8ff→#f1eaff`, pearl-white glass surfaces, deep-purple text `#30204f`). Any new client work must follow `tokens.css`, not `design.md` §7.1.
2. **Flutter palette mismatch.** `Android_App/lib/core/design_system/tokens/colors.dart` still ships the **old dark** palette (`#0B1026`, `#6C5CE7`, `#A29BFE`, white-alpha glass). This contradicts the current web theme and must be re-mapped to the lavender tokens (Task-2 Phase 02 specifies the exact mapping).
3. **`Ref_Docs/api.md`, `Ref_Docs/design.md`, `Ref_Docs/userflow.md`, `Ref_Docs/screenflow.md`, `Ref_Docs/spec.md`, `Ref_Docs/endpoints.md` describe a different application** — the decompiled **MARKS / ScoreMarks** competitor app (`production.getmarks.app`, Cashfree, VdoCipher, Kotlin/Room/Dagger). They are competitive-reference material, **not** eKlAVYA documentation. Only `Ref_Docs/openapi.yaml` is eKlAVYA-related. Agents must be instructed to ignore these for build work (the root `endpoints.md` and `Backend/userflow.md` are the correct eKlAVYA references).
4. **`GAP.md` verification rule vs. its own status columns.** Some rows carry "COMPLETE AND VERIFIED" in §5 while §2 states 0/109 features are fully verified (the mark means "API/browser-verified within audit scope"). Treat the GAP register, not the per-row labels, as the source of truth.
5. **`Super_Admin/` folder at repo root contains no application code** — only a README redirecting to `Frontend_Website/src/superadmin/` and `Backend/routers/superadmin_router.py`. The folder name invites confusion; the actual portal lives in the web app.
6. **Historic phase docs** (`documentation/`, `flutter-docs/`, `kiro docs/`, root `updatedplan.md`) contradict each other and, in places, current source (per GAP-047). The two new doc sets in this folder supersede them for the Super Admin and Android workstreams.

---

## 5. Gap & Error Register (what an AI agent must know before building)

Severity: **P0** = release blocker / security, **P1** = high, **P2** = medium, **P3** = low. Full records with file:line evidence live in `GAP.md`; this is the actionable distillation.

### 5.1 Security (P0 — several already re-tested 2026-12-12)

| # | Gap | State at analysis time |
|---|---|---|
| GAP-001 | Caller-controlled `parent_id` permitted cross-family exam changes | **Fixed & API-tested** (token authoritative; browser-drive of select-exam UI pending) |
| GAP-002 | Schedule auth accepted wrongly-signed JWT (unverified-decode fallback) | **Fixed & tested** (fallback deleted) |
| GAP-003 | CTG/similar-questions/rank/cutoffs had no auth | **Fixed & tested** (401 matrix; analysis authorizes owner/linked-parent/admin) |
| GAP-004 | Student/AI services trusted arbitrary student IDs | **Fixed & tested** (403 matrix; fabricated fixed metrics remain — see GAP-020/021) |
| GAP-005 | Revocation fail-open, inconsistent | **Fixed & tested** (fails closed in production) |
| GAP-006 | Student-link OTP returned as `dev_code` + logged, plaintext storage | **Fixed & tested** (hashed, expiring, bound, no disclosure); real delivery provider still absent |
| GAP-007 | Password helpers could store/accept plaintext | **Fixed & tested** (fail-closed; legacy plaintext docs need migration) |
| GAP-041 | Error responses can leak internal exception details | **Open (P1)** — broad `except` + `str(e)` echoes exist across routers |
| GAP-033 | Shared `/schedule/day/...` routes sit outside complete role guards (web **and** Flutter) | **Open (P1)** — Flutter parent guard checks only "any session", not role (BROKEN) |

### 5.2 Data durability (P0/P1)

- **GAP-008** — Learning records were process-global; Phase 0 added Firestore persistence for PYQ attempts, custom tests/attempts (idempotent), RFC mastery, error notebook, assignments, daily activity. **Still open:** multi-worker concurrency untested; several other stores remain volatile.
- **GAP-027** — SuperAdmin flashcard CMS mutates in-memory `CURATED_FLASHCARDS`; changes are lost on restart.
- **GAP-053** — Audit log is a capped process-global list; browser-local audit entries (`localAudit.ts`) are user-modifiable and not authoritative.
- **GAP-054** — Read endpoints insert demo/sample records on GET (SuperAdmin tests/submissions/analytics/schedules monitoring); misleading telemetry.
- **GAP-055** — Timestamp/persistence formats inconsistent across stores.
- **GAP-042** — List endpoints lack bounded pagination/efficient queries (SuperAdmin users list loads unbounded).

### 5.3 Fabricated / degraded content presented as real (P1)

- **GAP-020/021** — `/api/ai/tutor/ask` returns a fixed thermodynamics answer; readiness/mistake-analysis/recommendations return hardcoded payloads regardless of input.
- **GAP-017** — Hermes returns plausible fallback answers labeled mock; the web UI can silently insert another fallback.
- **GAP-018** — SSE doubt solver buffers the full model answer then replays it as staged chunks; provider failure surfaces as an SSE error under HTTP 200.
- **GAP-019** — Similar-question generator can return unrelated templates (sends question ID, not statement).
- **GAP-028** — SuperAdmin overview substitutes demo counts on error; health values hardcoded "healthy/connected/operational".

### 5.4 Commercial flows (P0/P1)

- **GAP-010** — Razorpay `create_order` failure is silently converted into a `order_demo_*` order recorded as pending transaction. **Open.**
- **GAP-024** — Web checkout fabricates verification; no real Razorpay web checkout SDK/handler. Flutter path is real (`razorpay_flutter`) but release-key validation/real-device payment unverified (GAP-039).
- **GAP-052** — No payment reconciliation/webhooks; subscription management console incomplete.
- **GAP-040** — Premium entitlements not consistently enforced across costly AI endpoints.

### 5.5 Feature / UX gaps (P1/P2)

- **GAP-012** — Diagnostic bank is a fixed 15-question set with uniform key; full exam-breadth bank pending.
- **GAP-014** — Web daily-goal payload mismatches backend model (422 on real call).
- **GAP-015** — Parent/Teacher assignment builder calls an endpoint that 403s parents (Flutter builder hits SuperAdmin-only route).
- **GAP-016** — Mastery is self-reported, not quiz-graded.
- **GAP-022/023/051** — No production email/SMS/push delivery; notification preferences don't lead to notifications.
- **GAP-025** — Four SuperAdmin monitoring pages are intentionally disconnected (UI makes no requests).
- **GAP-026** — `system-config` PUT is process-global; Hermes/rate-limiter don't consume it; maintenance mode not enforced.
- **GAP-029** — Student pages keep hardcoded demo identity fallbacks.
- **GAP-030** — Onboarding child step can advance without a child being created.
- **GAP-031** — `/api/student/practice/quick` has no integrated client runner.
- **GAP-032** — Teacher role exists in `/api/v1` but no client journey; assignment creation rejects teachers.
- **GAP-043/044** — Inconsistent loading/empty/error handling; UI copy hardcodes demo strings.
- **GAP-045** — Web bundle ~1.28 MB without code-splitting budget.
- **GAP-046** — `flutter analyze` not clean (148 info findings).
- **GAP-034/035** — Flutter full suite stalls (2 timeouts); no current browser/device acceptance evidence.

### 5.6 Operations / release (P1)

- **GAP-036/037** — No confirmed Docker/Compose, CI/CD, hosting, backup/recovery drills, or alerting runbook. (`docker-compose.yml` exists at root — [INFERRED] unmaintained; `Dockerfile`s exist for Backend/Frontend.)
- **GAP-038** — Schedule service construction required AI credentials even for reads (fixed for read paths; keep lazy-init pattern).
- **GAP-047** — Stale doc claims (superseded by this folder for the two workstreams).
- **GAP-048/049/050** — RAG/vector/recommendation surfaces have no user acceptance path; AI outputs/limits not uniformly governed; mobile accessibility automation incomplete.

---

## 6. Recommended Modifications (priority order for any follow-up agent)

1. **Close the P0s that remain open:** GAP-010 (no demo-order fabrication), GAP-024 (real web Razorpay checkout + webhook verification), GAP-006 delivery provider (email/SMS), GAP-007 legacy-hash migration.
2. **Harden SuperAdmin before extending it:** durable audit log (append-only, server-owned), server-side pagination on `/users`, make the four monitoring pages consume real (non-seeding) endpoints (GAP-025/054), persist flashcard CMS to disk/Firestore (GAP-027), make `system-config` actually drive Hermes caps + rate limiter + maintenance mode (GAP-026), stop demo-count substitution in `/overview` (GAP-028).
3. **Unify design tokens:** re-map `Android_App` colors/typography/spacing to the Light Lavender system (exact mapping in Task-2 Phase 02); fix `design.md` §7.1 or point it at `tokens.css`.
4. **Fix Flutter route guards (GAP-012/F012):** parent routes must require `role=parent` (currently any session passes).
5. **Verification debt:** one real browser E2E pass + one Android on-device pass; make `flutter test` finish green (investigate the 2 timeouts); wire CI for backend/web/Flutter.
6. **Performance:** code-split the web bundle (GAP-045); add pagination to all list APIs consumed by mobile (GAP-042).
7. **Doc hygiene:** mark `Ref_Docs/{api,design,userflow,screenflow,spec,endpoints}.md` as *competitive reference (MARKS app)* to stop agents consuming them as eKlAVYA specs.

---

## 7. Implications for the Two Workstreams

### 7.1 Task 1 — Super Admin (`TASK-1-SUPER-ADMIN/`)

A SuperAdmin portal **already exists** (backend `superadmin_router.py` ~1,970 lines; frontend `src/superadmin/` 8 pages + monitoring shell; README at `Super_Admin/README.md`). The Task-1 phase documents therefore:
- Are written as **complete build instructions** (an AI agent can recreate the portal from scratch against the canonical API in `endpoints.md`), **and**
- Call out, per phase, the known defects from §5 that must be fixed **inside** that phase (e.g., durable audit, real monitoring feeds, config enforcement) so the rebuilt portal is production-grade rather than a copy of the current gaps.

### 7.2 Task 2 — Android App (`TASK-2-ANDROID-APP/`)

A Flutter app **already exists** (`Android_App/`) covering auth, parent portal, child dashboard, diagnostic CBT, analytics, schedule, mentor, PYQ, custom tests, revision/tools, AI hub, payments. The Task-2 phase documents:
- Reproduce the **same userflow as the website** (parent registration → login → child profile → exam selection → diagnostic → analytics → schedule loop → PYQ/practice → custom tests → revision/tools → mentor/AI hub → subscription) with **all options present**;
- Use the **current Light Lavender Luxury** palette and glass design language (exact token mapping provided), with elevated, "impressive" UI: animated gradients, glass surfaces, micro-interactions, skeletons, haptics;
- Preserve the existing architecture (Riverpod + GoRouter + Dio + secure storage) and hard-known defects (role guards, offline CBT, analyze-clean).

---

## 8. Sign-off Rule for This Analysis

- [x] Backend, web, and Flutter trees traced; `main.py` router registration confirmed.
- [x] Design tokens read from source (`tokens.css`, `colors.dart`) — not from docs.
- [x] `GAP.md` register cross-checked against current source paths cited therein.
- [x] SuperAdmin API surface enumerated from `superadmin_router.py` decorators.
- [x] Both workstream doc sets grounded on `endpoints.md` + `Backend/userflow.md` (not `Ref_Docs/*`).
- [ ] Browser/device verification — **out of scope for this analysis** (see `GAP.md` §2.3).
