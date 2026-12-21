# QA-07 — Performance, Scalability & Resource-Budget Testing

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-07` |
| **Module Name** | Performance Testing Standard: API Latency (p50/p95/p99), Firestore Read/Write Amplification, Multi-Worker Load & Soak, Web Bundle/Core Web Vitals & Flutter Frame/Memory Budgets |
| **Persona** | **QA & Release (Shared)** — FastAPI + Cloud Firestore, React Web, Flutter Android/iOS across Student, Parent & SuperAdmin |
| **Priority** | **P1** (**in-memory-only `<5s` perf tests while `superadmin_router.py` alone has 25 `.stream()` calls & N+1² hotspots** `QA07-GAP-01`; **no Web bundle-budget or Core Web Vitals gate; render-blocking CDN assets** `QA07-GAP-02`; **no Flutter frame/jank/memory gate; per-card `BackdropFilter` & `MediaQuery` rebuilds** `QA07-GAP-03`; **no Firestore read-count/index/cost assertions or p95/p99 route histograms** `QA07-GAP-04`) |
| **Dependencies** | `QA-01` (`TESTING_STRATEGY.md` §E), `QA-04` (`INTEGRATION_TESTING.md` L4 staging), `QA-05` (`API_TESTING.md` §D), `SHR-02` (`FIREBASE_INTEGRATION.md` — indexes/transactions), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-06` (`SHR06-GAP-01`), `SHR-08` (streaming uploads), `SHR-10` (blur performance), `ARC-08` (`RESPONSIVE_DESIGN.md`) |
| **Current implementation status** | **Partially implemented.** `test_phase9_performance.py` has 4 tests (OpenAPI unique IDs, 500+500 `/users` `< 5.0s`, CBT generate+submit+analysis `< 2.5s`, SSE unconfigured preflight `503` `< 1.0s`) — **all against `InMemoryFirestoreClient` in a single process**. `vite.config.ts:36-47` splits vendor chunks (`<500 KB` target in comment) but no CI step enforces it. Flutter has no profile/frame/memory benchmark |
| **Source files analysed** | `Backend/tests/test_phase9_performance.py` (full 121 lines), `Backend/routers/superadmin_router.py` (25 `.stream()` sites), `Backend/services/{payment_service,subscription_service,feature_gating_service,query_cache_service,parent_dashboard_service}.py`, `Backend/core/observability.py`, `Backend/utils/firebase_config.py:492-544`, `firestore.indexes.json`, `Frontend_Website/{vite.config.ts,index.html}`, `scripts/verify_release.sh:53-54`, `Android_App/lib/core/design_system/{glass_surface,glass_capabilities}.dart`, `Android_App/lib/features/parent/presentation/pages/parent_dashboard_page.dart` |

---

## B. Module Purpose & Performance Dimensions

- **Why this module exists:** eKLAVYA combines Firestore reads (billed per document), synchronous Gemini calls (2–30s), multi-worker Uvicorn deployment (`WEB_WORKERS=2`), heavy KaTeX/Markdown Web bundles, and `BackdropFilter` glassmorphism on mid-range Android phones. Passing functional tests (`200 OK`) does **not** prove the platform scales or stays smooth.
- **Six dimensions covered:**
  1. **API latency:** p50 / p95 / p99 per endpoint under realistic concurrency.
  2. **Firestore efficiency & cost:** Documents read/written per request, index coverage, elimination of N+1² fan-outs and unbounded `.stream()` scans.
  3. **Event-loop & worker health:** No blocking sync I/O (`requests.post` without timeout, `file.read()` RAM buffering, CPU-heavy JSON sorts) stalling Uvicorn workers.
  4. **Web delivery:** Bundle size, code splitting, LCP / CLS / INP on throttled 4G.
  5. **Flutter rendering & memory:** Frame build/raster times (60fps), cold-start time, memory stability across tab switches, keyboard/rotation rebuild efficiency.
  6. **AI & streaming responsiveness:** Time-to-first-token (TTFT) for SSE, bounded retry/backoff latency, and payload sizes.

---

## C. Existing Performance Audit (Source-Verified)

### C.1 Existing Performance Tests (`Backend/tests/test_phase9_performance.py`)

| Test | Assertion | Limitation (`QA07-GAP-01` / `QA05-GAP-04`) |
|---|---|---|
| `test_openapi_has_unique_operation_ids_and_paths` (`:42-50`) | No duplicate `operationId` | Contract hygiene, not runtime performance |
| `test_large_user_collection_paginates_within_budget` (`:52-71`) | 500 parents + 500 students, `/users?limit=50&offset=450` `< 5.0s` | Runs on **`InMemoryFirestoreClient`** (no network, no Firestore query planner, no composite index requirement). `<5.0s` is far above the `<1.0s` p95 target and does not bound document reads — N+1² (`ADM03-GAP-01`) still passes if CPU is fast enough |
| `test_custom_cbt_write_and_grade_latency` (`:73-106`) | Generate + submit + analysis `< 2.5s` | In-memory, single request, 2 responses only |
| `test_sse_unconfigured_preflight_is_fast_503` (`:108-121`) | Unconfigured SSE returns `503` `< 1.0s` | Good preflight guard; live Gemini TTFT/streaming throughput untested |

### C.2 Confirmed Backend & Firestore Hotspots

| Hotspot | Verified Evidence | Performance / Cost Impact |
|---|---|---|
| **Unbounded `.stream()` scans** | `superadmin_router.py` alone contains **25** `.stream()` calls (`/overview`, `/users`, `/subscriptions`, `/payments/report`, `/audit_events` in `/system-config`, `/public-stats`, `/pyq-reports`) | Full-collection reads grow linearly with platform size; blocks event loop & inflates Firestore bill (`ADM02-GAP-01`, `ADM09-GAP-03`, `ADM14-GAP-03`, `ADM17-GAP-03`) |
| **N+1² in `/users`** | `ADM03-GAP-01`: per-parent/child nested lookups | O(N×M) document reads per page request |
| **Python in-memory sort on timestamps** | `payment_service.py:541-547` streams all user transactions & sorts `str(created_at)`; `firebase_config.py:536-540` sorts `str(value)`; `simulated_call_service.py:594-600` sorts in Python | O(N log N) CPU + full collection transfer on every request (`SHR02-GAP-05`) |
| **Per-request plan JSON + override reload** | `feature_gating_service.py:62-87, 142` re-reads `subscription_plans.json` & streams all `plan_overrides` on **every** AI call; `SubscriptionService()` reloads JSON on init | Extra Firestore round-trip + disk I/O on every chat/quiz/briefing (`SHR06-GAP-01`) |
| **Parent progress N+1×3** | `PAR10-GAP-07`: 3× per-topic reads in progress calculation | Slow Parent Dashboard/Progress under multi-child load |
| **Blocking external HTTP without timeout** | `login_service.py:259-266` `requests.post(Identity Toolkit)` with no `timeout` (`SHR02-GAP-07`) | Stalled Google API can pin a Uvicorn worker indefinitely |
| **Full-RAM upload buffering** | `sathee_ai_router.py:82` (`await image.read()`), `superadmin_router.py:1642` (`await file.read()` before 25 MB check) (`SHR08-GAP-02`, `ADM10-GAP-02`) | Memory spike / OOM kill under concurrent uploads |
| **Missing composite indexes** | `firestore.indexes.json` defines only **3** indexes (`GAP-10`) | Real Cloud Firestore queries fail with `FAILED_PRECONDITION` or force client-side scans |
| **Per-worker in-memory rate limiter deques** | `rate_limiter.py:94-97` (`SHR03-GAP-02`) | Unbounded memory growth per unique `user_id`/`X-User-ID` spoof |

### C.3 Web & Flutter Hotspots

- **Web (`QA07-GAP-02`):** `vite.config.ts:36-47` splits `react-vendor`, `math-renderer` (KaTeX), `icons`, **but** `scripts/verify_release.sh:53-54` only runs `npm run build` — **no chunk-size budget check**. `index.html:12-22` loads render-blocking KaTeX CSS from jsDelivr and 2 font families (12 weights) from Google Fonts without self-hosting (`ARC09-GAP-03`).
- **Flutter (`QA07-GAP-03`):**
  - `glass_surface.dart:73` instantiates a live `BackdropFilter` inside **every** `GlassCard`/`GlassSurface` (scroll lists with 20+ cards can drop frames on mid-range GPUs if not isolated/fallback-enabled, `SHR-10` §G).
  - Whole-object `MediaQuery.of(context)` (`ARC08-GAP-03`) rebuilds entire screens when the keyboard opens/closes.
  - `parent_dashboard_page.dart` (1,570 lines) and 119 `pumpAndSettle()` calls (`QA03-GAP-02`) indicate heavy widget trees and unbounded animations.

---

## D. Performance Budgets & SLOs (Measurable Pass/Fail Targets)

### D.1 Backend API & Firestore Budgets (Staging: 2 Uvicorn Workers + Test Cloud Firestore)

| Endpoint / Operation | Concurrency Profile | Latency SLO (warm) | Firestore Read Budget | Notes |
|---|---|---|---|---|
| `GET /health`, `/ready` | 50 RPS | p95 **< 50ms** / **< 200ms** | 0 (ready check ≤1 lightweight probe) | Exempt from rate limits (`SHR03-GAP-02`) |
| `GET /api/superadmin/users?limit=50` | 20 concurrent admins, 10k users | p95 **< 1.0s**, p99 < 2.0s | **≤ 2 × page_size + 10** (≤110 docs) | Zero N+1² (`ADM03-GAP-01`) |
| `GET /api/superadmin/overview` & `/public-stats` | 20 concurrent / 50 RPS public | p95 **< 1.5s** / **< 300ms** (cached) | Bounded aggregates/counters; `/public-stats` cached ≥60s | Never full `.stream()` of all users (`ADM02-GAP-01`, `ADM14-GAP-03`) |
| `GET /api/superadmin/payments/report` & `/subscriptions` | 20 concurrent, 100k txns | p95 **< 1.0s** | ≤ `page_size + 5` | Firestore `order_by` + composite index (`ADM09-GAP-03`) |
| `GET /api/superadmin/questions`, `/audit-events`, `/pyq-reports` | 20 concurrent, 50k questions / 500k audits | p95 **< 800ms** | ≤ `page_size + 5` | Server-side sort/pagination |
| Student/Parent reads (dashboard, schedule, results, briefings, notebooks, PYQ) | 100 concurrent mixed users | p95 **< 800ms**, p99 < 2.0s | ≤ **25 docs** per screen section (batched `get_all`) | Parent progress N+1×3 eliminated (`PAR10-GAP-07`) |
| Simple writes (profile, settings, notebook save, admin grant) | 50 concurrent | p95 **< 1.0s** | ≤ 10 reads + ≤ 5 writes | Transactional where read-modify-write (`SHR02-GAP-04`) |
| CBT / diagnostic submit + local grade | 50 concurrent students | p95 **< 2.5s** (matches `test_phase9_performance.py:106`) | Bounded by section count | Idempotent under retry |
| Hermes chat (non-stream) / OCR / Similar Qs / Rank | 20 concurrent AI calls | p95 **< 15s** (Gemini Flash-Lite); unconfigured/quota preflight **< 200ms** | ≤ 8 docs + 1 usage write | `run_in_threadpool` for sync SDK (`SHR-09`) |
| SSE `/api/ai-hub/chat/stream` | 30 concurrent streams | **TTFT p95 < 3.0s** (live Gemini); preflight `503` **< 200ms** | ≤ 3 docs | Steady chunk flow; cancellation stops provider iterator |
| Diagnostic / schedule generation (sync) | 10 concurrent | p95 **< 30s** or **`202` async job** | Bounded syllabus reads | Prefer async job + `BackoffPoller` (`ARC-07`) |
| **Error rate & memory** | All load/soak scenarios | HTTP `5xx` **< 0.1%** (excluding injected faults); **0** OOMs | Worker RSS growth **< 10%** over 30-min soak | Uploads stream to disk/GCS (`SHR-08`) |

### D.2 Web & Flutter Client Budgets

| Platform | Metric | Budget |
|---|---|---|
| **Web Bundle** | Initial route JS (gzip) | **≤ 350 KB** total initial; entry chunk **≤ 200 KB**; lazy route chunks **< 500 KB** (`vite.config.ts:36`) |
| **Web Fonts/CSS** | Render-blocking third-party requests | **0** (self-host KaTeX CSS/fonts & Inter/JetBrains Mono subsets, `ARC09-GAP-03`) |
| **Web Vitals (4G throttling: 1.6 Mbps / 150ms RTT / 4× CPU)** | LCP / CLS / INP | LCP **< 2.5s**, CLS **< 0.10**, INP **< 200ms** on Login, Dashboard, Results, Subscription |
| **Flutter Startup** | Cold start → interactive role shell (mid-range Android, e.g., 4–6 GB RAM) | **≤ 2.5s** (warm **≤ 1.0s**) including `sessionBootstrapProvider` (`ARC-03`) |
| **Flutter Scrolling & Animation** | Frame build + raster time on 20-card Dashboard, PYQ list, Admin Users, chat stream | Avg **≤ 16ms** (60fps), p99 **≤ 24ms**; **0** jank frames > 32ms during keyboard open/close |
| **Flutter Memory & Lifecycle** | 10× tab switches + 5× open/close Hermes SSE & dialogs | Heap/RSS growth **≤ 20 MB** after GC; **0** leaked `Timer`/`StreamSubscription`/`BackdropFilter` layers |
| **Flutter Rebuilds** | Typing 20 chars in a form/chat field | Only the input/composer rebuilds — **0** full-screen rebuilds from `MediaQuery.of` (`ARC08-GAP-03`) |

---

## E. Load, Concurrency, Stress & Endurance Scenarios

| Scenario | Dataset Seed (Test Firestore) | Load Profile | What It Proves |
|---|---|---|---|
| **P1 — Baseline single-user latency** | 1 family per persona + 500 questions | 1 VU, 20 sequential iterations per endpoint | Warm p50/p95 baseline without queueing noise |
| **P2 — Mixed-role load** | **10,000 parents, 30,000 students, 100,000 transactions, 50,000 questions, 500,000 audit_events** | **50 concurrent VUs** (60% Student reads, 25% Parent dashboards/reports, 15% Admin lists) for 10 min | Meets §D.1 p95 SLOs & read budgets at production-like data volume |
| **P3 — Auth & public-stats spike** | Same seed | **200 concurrent VUs** hammering `/api/auth/login/*`, `/token/refresh`, `/public-stats`, `/health` for 2 min | Rate limiter returns clean `429` + CORS (`SHR03-T01`), `/public-stats` cache absorbs load, zero event-loop stalls |
| **P4 — Upload & AI burst** | 20 students + 5 admins | 10 concurrent 8 MB OCR uploads + 5 concurrent 20 MB PYQ PDF uploads + 20 concurrent SSE streams for 5 min | Worker RSS stays bounded (streaming, no full-RAM buffering `SHR08-GAP-02`); SSE TTFT <3s; zero dropped streams |
| **P5 — Endurance / soak & leak check** | Moderate seed | 20 VUs looping login → dashboard → Hermes chat → schedule → logout for **30 min** | Worker RSS growth <10%; in-memory rate-limiter deques & query caches bounded; 0 leaked Firestore listeners/timers |
| **P6 — Failure & recovery under load** | P2 seed + kill 1 of 2 Uvicorn workers mid-run | 30 VUs during worker kill + restart | Remaining worker serves traffic; restarted worker rejoins with identical Firestore state (`ADM-22` §G) |

---

## F. Firestore Query, Index & Cost Testing

1. **Read-count instrumentation (`QA07-GAP-04`):**
   - Wrap the Firestore client in staging/perf runs (`CountingFirestoreClient` in `tests/perf/`) counting `document.get`, `collection.stream`, `get_all`, and batch writes per `X-Request-Id`.
   - Assert **per-request document-read ceilings** from §D.1 (`≤ 2 × page_size + 10` for admin lists, `≤ 25` per Student/Parent section). A single `<1s` fast machine must **not** allow an O(N) query to pass (`QA07-GAP-01`).
2. **Composite index coverage (`GAP-10`, `SHR-02` §G.3):**
   - Deploy `firestore.indexes.json` to the test Firebase project before P1–P6.
   - Run every compound query in the app and assert **zero** `FAILED_PRECONDITION` / `The query requires an index` errors in backend logs.
   - Verify `firestore.indexes.json` contains all §`SHR-02` G.3 indexes (`sessions`, `verification_codes`, `diagnostic_tests`, `transactions`, `pyq_reports`, `audit_events`, `questions`, `report_schedules`).
3. **Query-plan & pagination checks:**
   - Replace full-collection `.stream()` + Python sort with Firestore `.where(...).order_by(...).limit(page_size + 1)` (or cursor `start_after`) — verify reading page 100 costs the same bounded reads as page 1 (for cursor pagination).
   - Eliminate unbounded `.stream()` in `/overview`, `/public-stats`, `/users`, `/subscriptions`, `/payments/report`, and `/system-config` audit (`ADM02-GAP-01`, `ADM03-GAP-01`, `ADM09-GAP-03`, `ADM14-GAP-03`, `ADM17-GAP-03`) using maintained aggregate counters or bounded time-window queries.
4. **Cache effectiveness (`SHR06-GAP-01`, `ADM16-GAP-05`, `SHR02`):**
   - Verify `plan_overrides` and catalog JSON are cached in memory with short TTL + admin-write invalidation → repeated `/api/hermes/entitlements` calls perform **0** `plan_overrides.stream()` reads.
   - Verify `/public-stats` serves from 60s cache under P3 spike (≤1 Firestore aggregation per minute per worker or shared doc).
   - Verify `QueryCacheService` (`query_cache` 30-day TTL) never caches per-student private briefings/answers across users (cache keys must include `student_id` + entitlement scope).

---

## G. Web & Flutter Performance Test Protocols

### G.1 Web (`QA07-GAP-02`)

1. **Bundle budget gate (`scripts/check_bundle_budget.mjs`):** Run after `npm run build`; parse `dist/assets/*.js` + Vite manifest, compute gzip sizes, and fail CI if initial JS >350 KB gzip, entry >200 KB, or any lazy chunk >500 KB (`vite.config.ts:36`).
2. **Lighthouse / CDP metrics in headless Chrome:** Extend `scripts/e2e_browser_check.mjs` (or add `scripts/perf_web_vitals.mjs` using CDP `Performance.getMetrics` + `PerformanceObserver` for LCP/CLS/INP) with network (`1.6 Mbps`, 150ms RTT) and CPU (`4×`) throttling on Login, Student Dashboard, Results, and Subscription.
3. **Render & network checks:** Assert 0 render-blocking third-party origins (`cdn.jsdelivr.net`, `fonts.googleapis.com`), KaTeX chunk lazy-loaded only on math screens, and `no-store` honored on private API calls (`ADM16-GAP-05`).

### G.2 Flutter (`QA07-GAP-03`)

1. **Profile-mode frame timing (`integration_test/performance_test.dart`):**
   - Run on a **physical mid-range Android device** (and emulator baseline) in `--profile` mode (`flutter run --profile` / `flutter test integration_test/performance_test.dart --profile`).
   - Use `SchedulerBinding.instance.addTimingsCallback` to record `FrameTiming` (`buildDuration`, `rasterDuration`, `totalSpan`) while scrolling Dashboard/PYQ/Admin Users for 10s and switching all 5 tabs 10×.
   - Assert §D.2 budgets (avg ≤16ms, p99 ≤24ms; 0 frames >32ms during keyboard open/close).
2. **Glass blur fallback & isolation:**
   - Benchmark `GlassCapabilities.overrideBlurEnabled = true` vs. `false` (`SHR-10` §G); wrap static `GlassBackground` in `RepaintBoundary` and avoid animating `sigma` on scroll (`SHR10` §K).
3. **Memory & lifecycle leak check:**
   - Record `ProcessInfo.currentRss` / Dart VM service memory before and after 10× shell tab switches + 20× open/close Hermes SSE & dialogs + logout/login; force GC via VM service and assert growth ≤20 MB and 0 active timers/subscriptions after dispose (`ARC03-T06`).
4. **Rebuild-count test:** Instrument a debug `buildCount` on a test screen containing a `GlassTextField`; enter 20 characters and assert parent screen build count does not increase (`ARC08-GAP-03`).

---

## H. Flutter & Cross-Tier Implementation Specification (No Code at This Stage)

1. **Backend query-count & latency harness (`tests/perf/`):**
   - Add `Backend/tests/perf/conftest.py` with `CountingFirestoreClient` (wrapping real/emulated Firestore) and seeded large datasets (P1/P2 sizes; use batched writes for setup).
   - Add `test_query_budgets.py` (asserts §D.1 read ceilings & zero `.stream()` full scans on hot routes) and `test_api_load.py` (`asyncio` + `httpx.AsyncClient` against 2 local Uvicorn workers for P1–P5; optionally **k6** or **Locust** if the owner approves a load tool — Python `asyncio` requires zero new dependencies).
   - Expose per-route latency histograms (p50/p95/p99) in `core/observability.py` / `/metrics` (prometheus-client if approved, or in-memory ring buffer + admin metrics endpoint).
2. **Web bundle & Web Vitals gates:**
   - Add `scripts/check_bundle_budget.mjs` to `verify_release.sh` after `frontend-build`.
   - Add `scripts/perf_web_vitals.mjs` (CDP throttling + `PerformanceObserver`) to the nightly/release gate; self-host KaTeX/fonts (`ARC-09` Step 3).
3. **Flutter profile benchmarks:**
   - Add `Android_App/integration_test/performance_test.dart` (`FrameTiming` scroll/tab benchmark + rebuild-count test + RSS check) and a `scripts/run_flutter_perf.sh` runner documenting exact `--profile` device commands.
   - Fix confirmed hotspots in the same PRs as their feature fixes: N+1² `/users` (`ADM03-GAP-01`), plan-override caching (`SHR06-GAP-01`), Identity Toolkit timeout (`SHR02-GAP-07`), streaming uploads (`SHR-08`), `RepaintBoundary` on `GlassBackground` (`SHR-10`).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Eliminate backend query hotspots & add indexes (`QA07-GAP-01`/`04`):** Replace 25 unbounded `.stream()` scans & `/users` N+1² with bounded indexed queries/aggregates; cache `plan_overrides` (`SHR06-GAP-01`); batch Parent progress reads (`PAR10-GAP-07`); add §`SHR-02` G.3 indexes; add Identity Toolkit timeout (`SHR02-GAP-07`); stream uploads (`SHR-08`) | Hot routes meet §D.1 read ceilings and have zero missing-index errors | `ADM-21` Wave 0; `SHR-02` Steps 4–5 |
| 2 | **Build Firestore read-count & API load harness (`QA07-GAP-01`/`04`):** Add `tests/perf/` (`CountingFirestoreClient`, `test_query_budgets.py`, `test_api_load.py` P1–P6) + per-route p50/p95/p99 observability histograms | Read-count & p95 SLOs enforced in nightly staging | Step 1; `QA-04` Step 4 |
| 3 | **Add Web bundle budget & Web Vitals gates (`QA07-GAP-02`):** Add `scripts/check_bundle_budget.mjs` to `verify_release.sh`; add CDP throttled LCP/CLS/INP check; self-host KaTeX/fonts | Oversized bundles & render-blocking CDN requests fail CI | `ARC-09` Step 3 |
| 4 | **Optimize Flutter glass/rebuild hotspots & add profile benchmarks (`QA07-GAP-03`):** `RepaintBoundary` on `GlassBackground`; replace `MediaQuery.of` with slice APIs (`ARC-08` Step 4); add `integration_test/performance_test.dart` + `scripts/run_flutter_perf.sh` | 60fps scroll, ≤2.5s cold start, ≤20 MB leak-free tab cycling verified on mid-range hardware | `SHR-10` Step 2; `ARC-08` Step 4 |
| 5 | **Wire performance gates into nightly & release CI:** Run bundle check on every PR; run P2/P3/P5 staging load + Web Vitals + Flutter profile benchmark on release candidates; archive JSON reports in `artifacts/qa/perf/` | Performance regressions block release promotion (`QA-01` §E) | Steps 1–4 |

---

## J. Performance-Testing Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA07-T01` | Firestore read-count ceilings (`QA07-GAP-04`) | Every hot list endpoint reads ≤ `2 × page_size + 10` docs and every Student/Parent section ≤ 25 docs on 10k-parent/100k-txn seed |
| `QA07-T02` | Zero unbounded full-collection scans (`QA07-GAP-01`) | `/users`, `/overview`, `/subscriptions`, `/payments/report`, `/public-stats`, `/system-config` audit never call unbounded `.stream()` on large collections |
| `QA07-T03` | Composite index coverage (`GAP-10`) | All app queries execute against test Cloud Firestore with **0** `FAILED_PRECONDITION` index errors |
| `QA07-T04` | Mixed-load API SLOs (P2: 50 VUs, 10 min) | All §D.1 p95/p99 targets met; `5xx` < 0.1%; zero worker OOMs |
| `QA07-T05` | Auth/public-stats spike (P3: 200 VUs) | Clean `429` + CORS headers under rate limit; `/public-stats` cached; `/health` p95 < 50ms |
| `QA07-T06` | Upload & SSE burst (P4) | Bounded worker RSS during concurrent 8 MB OCR + 20 MB PDF uploads; live Gemini SSE TTFT p95 < 3.0s; preflight `503` < 200ms |
| `QA07-T07` | 30-min soak & worker kill/recovery (P5/P6) | RSS growth < 10%; surviving worker serves traffic during kill; restarted worker matches Firestore state |
| `QA07-T08` | Plan-override & public-stats cache hits (`SHR06-GAP-01`, `ADM16-GAP-05`) | Repeated AI entitlement checks issue 0 `plan_overrides.stream()` calls within TTL; admin override write invalidates cache immediately |
| `QA07-T09` | Web bundle & CDN budget (`QA07-GAP-02`) | Initial JS ≤ 350 KB gzip, entry ≤ 200 KB, lazy chunks < 500 KB; 0 render-blocking third-party CSS/font requests |
| `QA07-T10` | Web Core Web Vitals (4G / 4× CPU) | LCP < 2.5s, CLS < 0.10, INP < 200ms on Login, Dashboard, Results, Subscription |
| `QA07-T11` | Flutter frame, startup & memory budgets (`QA07-GAP-03`) | Mid-range device profile run: cold start ≤ 2.5s, scroll avg ≤ 16ms / p99 ≤ 24ms, 10× tab cycle RSS growth ≤ 20 MB |
| `QA07-T12` | Keyboard/rebuild efficiency (`ARC08-GAP-03`) | Typing 20 chars triggers 0 full-screen rebuilds; keyboard open/close produces 0 frames > 32ms |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA07-GAP-01` (P1 — Performance tests run only on in-memory store with loose `<5s` bounds while `superadmin_router.py` has 25 `.stream()` calls & N+1²/blocking hotspots):**
   - **Evidence:** `test_phase9_performance.py:52-106`; `superadmin_router.py` (25 `.stream()`); `ADM02-GAP-01`, `ADM03-GAP-01`, `ADM09-GAP-03`, `ADM14-GAP-03`, `ADM17-GAP-03`, `PAR10-GAP-07`, `SHR02-GAP-07`, `SHR08-GAP-02`.
   - **Required fix:** Steps 1–2.

2. **`QA07-GAP-02` (P1 — No Web bundle-budget or Core Web Vitals CI gate; render-blocking third-party CDN CSS/fonts):**
   - **Evidence:** `scripts/verify_release.sh:53-54` (build only); `vite.config.ts:36-47` (unenforced `<500 KB` comment); `index.html:12-22`.
   - **Required fix:** Step 3.

3. **`QA07-GAP-03` (P1/P2 — No Flutter frame/jank/memory/startup benchmark; per-card `BackdropFilter` & whole-object `MediaQuery` rebuilds):**
   - **Evidence:** `glass_surface.dart:73`; `ARC08-GAP-03`; 0 matches for `SchedulerBinding`/`FrameTiming` in `Android_App/test/` or `integration_test/`.
   - **Required fix:** Step 4.

4. **`QA07-GAP-04` (P2 — Missing Firestore read-count/index assertions & per-route p95/p99 observability histograms):**
   - **Evidence:** `firestore.indexes.json` has only 3 indexes (`GAP-10`); `core/observability.py` logs per-request latency without aggregated p95/p99 SLO checks.
   - **Required fix:** Steps 1–2.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Enforce **deterministic query/read-count budgets** in PR/nightly CI (which fail reliably regardless of CPU speed) and reserve wall-clock p95/p99 load gates for the controlled staging environment (`QA-01` Tier 3).
- **Recommendation:** Use Python `asyncio` + `httpx` (already installed) for load generation to avoid new dependencies unless the team explicitly approves k6/Locust for distributed load testing.
- **Recommendation:** Track Firestore read/write cost per 1,000 active users as a release metric alongside latency — unbounded `.stream()` scans are both a latency risk and a direct billing multiplier.
