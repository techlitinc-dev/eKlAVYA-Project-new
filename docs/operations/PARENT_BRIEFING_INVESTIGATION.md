# Parent Portal — "Weekly Report & Daily Parent Briefings" Investigation

**Date:** 2026-12-14
**Scope:** Parent Portal → Reports tab ("Weekly Report & Daily Parent Briefings"), Daily Briefing generation, Voice Briefing, Weekly Report, subscription/entitlement resolution, Gemini generation, and Firestore persistence.
**Mode:** Read-only investigation. No source code, payment/subscription logic, Firestore records, or Premium restrictions were modified or bypassed. Personal identifiers are redacted (`prefix…`).

---

## 1. Executive Summary — Why the Buttons Are Disabled

**The disabled buttons on your current account are the intended Free-plan gate, not a broken subscription fetch.**

Live evidence from your running backend (`localhost:8000`) and Cloud Firestore:

1. Your active parent session (`lgxJTNCY…`, owner of child `child_157d8ebd5603` and Smart Notebook `nb_965e9601`) called `GET /api/payment/subscription/lgxJTNCY…` at `15:17:27` and received **`200 OK` → `plan_id: "free"`, `plan_name: "Free Plan"`**.
2. In Cloud Firestore, **no document exists at `subscriptions/lgxJTNCY…`**. `SubscriptionService.is_premium_active()` returns `False` when no subscription exists (`subscription_service.py:481-483`).
3. Across the entire Cloud Firestore `subscriptions` collection, **only one parent** (`parent_d…`) has an active paid plan (`premium_yearly`); their child (`child_de…`) correctly resolves to `plan: "premium"`, `hermes_daily_summary: true`, `hermes_weekly_report: true`. The other 27 registered parents have no subscription document and resolve to `free`.
4. In `Frontend_Website/src/pages/ParentPortal.tsx:221-223`:
   ```tsx
   const [planId, setPlanId] = useState<string>('free');
   const isPremium = planId !== 'free';
   ```
   Because `sub.plan_id === "free"`, `isPremium` is `false`, which:
   - Renders the amber banner (`ParentPortal.tsx:1643-1657`).
   - Disables **Generate Fresh Briefing Now** via `disabled={generatingSummary || !isPremium}` (`ParentPortal.tsx:1672`).
   - Disables **Listen (Voice Briefing)** via `disabled={!isPremium || !(summaryData?.text || summaryData?.summary_text)}` (`ParentPortal.tsx:1681`) — disabled both by `!isPremium` and because no briefing exists yet.
   - Skips calling the Premium endpoints client-side (`ParentPortal.tsx:330-335`) to avoid `403` responses.

**Conclusion on your immediate issue:** If you have not purchased Premium on this parent account, the buttons are correctly locked. If you *did* complete a payment on this account, the payment never activated a subscription document in Firestore (no `subscriptions/{parent_id}` record exists) — that would be a payment-activation issue, not a briefing-UI issue.

**However, tracing the full workflow behind the gate uncovered 6 real defects** (§5) that affect Premium parents and the accuracy/honesty of briefings, weekly reports, and voice playback.

---

## 2. Complete End-to-End Workflow Trace

### 2.1 Daily Parent Briefing

| Step | Layer | File / Location | Behavior |
|---|---|---|---|
| 1. Mount & load children + plan | Frontend | `Frontend_Website/src/pages/ParentPortal.tsx:261-319` (`loadChildren`) | Calls `GET /api/payment/subscription/{parentId}` with explicit parent token; `if (sub?.plan_id) setPlanId(sub.plan_id)`. Errors are swallowed (`.catch(() => null)`), leaving `planId='free'`. Then calls `GET /api/parent/children?parent_id={parentId}` and sets `activeChildId`. |
| 2. Load reports tab data | Frontend | `ParentPortal.tsx:321-388` (`loadParentData`) | Runs only when `childrenLoaded && activeChildId`. Calls `/api/hermes/summary/{childId}?audience=parent` **only if `isPremium`** (`:333-335`); otherwise resolves `null`. |
| 3. Click "Generate Fresh Briefing Now" | Frontend | `ParentPortal.tsx:573-591` (`handleGenerateDailySummary`), button `:1670-1676` | Disabled when `generatingSummary \|\| !isPremium`. On click: `POST /api/hermes/summary/generate/{childId}` (no body). |
| 4. Authenticate & authorize parent-child link | Backend | `Backend/routers/hermes_router.py:354-365`; `resolve_child_access` (`hermes_router.py:115-145`) | Verifies JWT via `get_current_user`; checks `children/{child_id}.parent_id == current_user` (403 otherwise). |
| 5. Subscription & entitlement check | Backend | `Backend/routers/hermes_router.py:363` → `Backend/services/feature_gating_service.py:98-123` | `gating.require(child_id, "hermes_daily_summary")` → `get_parent_id(child_id)` → `SubscriptionService.is_premium_active(parent_id)` → `db.collection("subscriptions").document(parent_id).get()` → `SubscriptionDetails.is_active()` (`status == ACTIVE` and `start <= now <= end`) and `plan_id != "free"`. Free → **403** `"'Daily parent summaries in your language' is a Premium feature."` |
| 6. Response generation | Backend | `Backend/services/hermes_summary_service.py:75-112, 216-263` | Idempotent doc ID `{child_id}_{YYYY-MM-DD}`. Resolves parent language (`en`/`hi`/`mr`). If 0 chat turns and 0 quiz attempts → localized static quiet-day template (0 AI calls). Otherwise builds prompt and calls `get_gemini_client().generate_content_async(...)` expecting JSON `{student_version, parent_version}`. **On any exception, silently returns a hardcoded English template (Defect D1).** |
| 7. Firestore persistence | Backend | `hermes_summary_service.py:167-187` | Writes `daily_summaries/{child_id}_{date}` with `child_id`, `date`, `language`, `student_version`, `parent_version`, `quiet_day`, `mock` (`HERMES_MOCK`), `generated_at`. |
| 8. Frontend display | Frontend | `ParentPortal.tsx:580, 1698-1709` | `setSummaryData(res)`; renders `summaryData.text` (from `parent_version`) and `summaryData.recommended_parent_action` (never returned by API — Defect D3). |

### 2.2 Voice Briefing ("Listen")

| Step | Layer | File / Location | Behavior |
|---|---|---|---|
| 1. Enablement | Frontend | `ParentPortal.tsx:1677-1685` | Disabled when `!isPremium` **or** when `summaryData?.text` / `summaryData?.summary_text` is empty. |
| 2. Click handler | Frontend | `ParentPortal.tsx:593-600` (`handleSpeakSummary`) | Uses browser **Web Speech API** (`window.speechSynthesis`), `rate = 0.98`. No backend/Gemini audio call. |
| 3. Playback | Browser | Chrome Speech Synthesis | Speaks text with the browser's default voice. **Does not set `utterance.lang`** and has **no Stop/Pause state** (Defect D4). |

### 2.3 Weekly Report — Two Separate APIs & Two Separate Checks

| Endpoint | Backend file | Premium gate? | Data source | Used by `ParentPortal.tsx`? |
|---|---|---|---|---|
| `GET /api/hermes/parent/weekly?child_id=…` | `hermes_router.py:495-509` → `HermesInsightsService.parent_weekly` (`hermes_insights_service.py:255-274`) | **Yes** — `gating.require(child_id, "hermes_weekly_report")` (403 on Free) | Real aggregation of `hermes_usage`, micro-topic progress, gamification streak/XP | Fetched only when `isPremium` (`ParentPortal.tsx:331`), stored in `weeklyReport` (`:346`), **never rendered in JSX** (Defect D2) |
| `GET /api/parent/reports/weekly/{child_id}` | `parent_dashboard_router.py:120-145` → `ParentDashboardService.get_weekly_report` (`parent_dashboard_service.py:196+`) | **No** — only `_enforce_child_ownership(child_id, current_user)` | Real aggregation of `progress` and `test_submissions` collections | Fetched for all plans (`:341`), stored in `parentWeekly` (`:349`), **rendered on Reports tab** (`:1717+`) even for Free users |

---

## 3. Subscription & Entitlement Verification (Questions 2, 3, 6, 8)

- **Is subscription status retrieved correctly?** **Yes, for the current session.** Backend log (`15:17:27` and `15:19:54`) confirms `GET /api/payment/subscription/{parentId}` returned `200` with `Plan Free Plan`, matching the absence of a `subscriptions/{parentId}` document in Cloud Firestore.
- **Are Premium entitlements assigned/validated correctly?** Mostly yes, with caveats:
  - Active paid subscription (`parent_d…`, `premium_yearly`, `status: active`, ISO-string dates) parses cleanly, passes `is_active()` (timezone-aware comparison in `payment_models.py:517-524`), and yields all Premium entitlements for `child_de…`.
  - `FeatureGatingService.get_entitlements` fails closed to `free` on subscription lookup errors (`feature_gating_service.py:104-106`) — safe against unauthorized access, but a transient Firestore error would temporarily hide Premium features.
  - Known plan-resolution defect (from prior audit, still present): `resolve_entitlements` (`feature_gating_service.py:77-83`) checks `("premium_yearly", "premium_monthly")` in fixed order rather than the subscriber's actual `plan_id` (both currently share the same briefing flags, so daily/weekly briefing flags are unaffected).
- **Mock / hardcoded values found:**
  - `QUIET_DAY_TEMPLATES` (`hermes_summary_service.py:39-52`): intentional zero-API static text on days with 0 activity (documented cost rule).
  - `HERMES_MOCK` branch (`hermes_summary_service.py:225-234`): explicit mock text when `HERMES_MOCK=true` (currently `false` in `.env`).
  - **Undisclosed fallback (`hermes_summary_service.py:246-263`):** hardcoded English text returned on **any Gemini error** while `mock` is saved as `false` (Defect D1).
  - Billing fallback plans (`ParentPortal.tsx:363, 370`): hardcoded IDs `plan_monthly` / `plan_yearly` (wrong IDs vs `premium_monthly` / `premium_yearly`; only used if `/api/payment/plans` fails).

---

## 4. API Errors, Browser Console & Backend Logs (Question 5)

- **Backend logs:** Clean `200` responses for `GET /api/payment/subscription/...`, `GET /api/parent/children`, `GET /api/hermes/parent/overview`, `GET /api/parent/reports/weekly/{child_id}`, `GET /api/parent/dashboard/{child_id}`, `GET /api/parent/goals/{child_id}`, and `GET /api/parent/notifications/settings`. No `500`s or Gemini errors on the Reports tab.
- **Why no `/api/hermes/summary` or `/api/hermes/parent/weekly` requests appear:** The frontend deliberately skips them when `!isPremium` (`ParentPortal.tsx:330-335`) to avoid `403` noise.
- **Browser console:** Only informational React DevTools, bundle version log, and Razorpay's harmless `Unrecognized feature: 'web-share'` warning (plus the previously fixed `AppShell` hook-order error). No briefing API errors are logged because the buttons are disabled before any request can fire.

---

## 5. Defects Identified Behind the Gate

| ID | Severity | Defect | Evidence / Location | Impact |
|---|---|---|---|---|
| **D1** | **P1** | **Gemini failures silently become fake "real" briefings** | `Backend/services/hermes_summary_service.py:238-263` catches all exceptions from `generate_content_async` / JSON parsing and returns hardcoded English text; `_write(..., mock=HERMES_MOCK)` saves `mock: false` when mock mode is off. `GET /summary/{child_id}` (`hermes_router.py:385-388`) also swallows generation errors. | Violates `GAP-017`/`GAP-049` honesty contract: a Premium parent receives a canned template presented as an AI briefing on provider outage/quota/parse failure, and it is persisted to Firestore. |
| **D2** | **P2** | **Split-brain weekly report (two APIs, conflicting gates)** | `ParentPortal.tsx:214, 331, 341, 346-349, 1717+`; `hermes_router.py:495-509` vs `parent_dashboard_router.py:120-145` | Premium `/api/hermes/parent/weekly` is fetched into `weeklyReport` and **never displayed**; the visible "Weekly Progress Report" cards use ungated `/api/parent/reports/weekly/{child_id}` for both Free and Premium, contradicting the banner "AI weekly reports require the Premium plan". |
| **D3** | **P2** | **Dead "Recommended Parent Action" UI** | `ParentPortal.tsx:1705-1708` vs `Backend/models/hermes_models.py:161-169` & `hermes_summary_service.py:155-165, 274-286` | Frontend renders `summaryData.recommended_parent_action`, but `SummaryResponse` has no such field and neither the Gemini prompt nor templates produce it. It can never appear. |
| **D4** | **P2** | **Voice Briefing ignores language & has no stop state** | `ParentPortal.tsx:593-600, 1677-1685` | Uses `window.speechSynthesis` without `utterance.lang` (`hi-IN` / `mr-IN` / `en-IN`), so Hindi/Marathi briefings are read with an English voice; no Stop/Pause toggle or `speechSynthesis` unsupported fallback. Works in Chrome only after a summary exists and a user clicks. |
| **D5** | **P3** | **Fragile client plan state & stale effect deps** | `ParentPortal.tsx:221-223, 266-267, 384-388, 573-579` | `isPremium = planId !== 'free'` ignores `status`/`is_active`/`days_remaining` (an expired subscription still returning `plan_id: "premium_*"` would enable buttons client-side until backend 403); subscription fetch errors silently keep `'free'`; `loadParentData` effect omits `isPremium` from deps; `handleGenerateDailySummary` doesn't guard missing `childId` or parse `apiFetch`'s already-formatted error message correctly (`JSON.parse("HTTP 403: ...")` fails). |
| **D6** | **P3** | **Wrong fallback plan IDs in Billing** | `ParentPortal.tsx:363, 370` | Fallback plans use `plan_monthly`/`plan_yearly` instead of `premium_monthly`/`premium_yearly` (only hit when `/api/payment/plans` fails). |

---

## 6. Proposed Fix (Awaiting Your Approval — No Code Changed Yet)

All changes preserve Premium restrictions, never grant paid features to Free users, do not touch payment/subscription activation, and do not alter unrelated Parent Portal features.

1. **Honest AI failure handling (D1) — `Backend/services/hermes_summary_service.py`, `Backend/routers/hermes_router.py`:**
   - Remove the silent hardcoded fallback in `_generate_versions`. On Gemini timeout/quota/provider error or invalid JSON, raise `AIProviderUnavailableError` so `POST /api/hermes/summary/generate/{child_id}` returns **503** and **nothing is persisted** (keep the documented zero-activity quiet-day template, clearly flagged as a quiet-day template).
   - Stop swallowing generation exceptions in `GET /summary/{child_id}`.
2. **Unify weekly report display & gating (D2) — `Frontend_Website/src/pages/ParentPortal.tsx` (and `parent_dashboard_router.py` only if product confirms weekly metrics are Premium):**
   - **Decision needed from you:** Is the Weekly Progress Report supposed to be **Premium-only** (as the banner and `subscription_plans.json` state) or **Free basic metrics + Premium AI insights**?
     - *Option A (match banner/copy):* Gate `/api/parent/reports/weekly/{child_id}` with `hermes_weekly_report` (403 on Free) and render `weeklyReport` from `/api/hermes/parent/weekly` for Premium users; keep the upgrade prompt for Free users.
     - *Option B (basic Free metrics + Premium AI weekly):* Keep `/api/parent/reports/weekly/{child_id}` as Free basic metrics, update the banner copy so it doesn't claim all weekly reports are Premium, and render the Premium Hermes weekly breakdown (`weeklyReport.days`, chat/quiz totals, streak) for Premium users.
3. **Add `recommended_parent_action` end-to-end (D3) — `hermes_models.py`, `hermes_summary_service.py`:**
   - Add optional `recommended_parent_action: Optional[str] = None` to `SummaryResponse`, include it in the Gemini JSON prompt/quiet-day templates, persist it, and return it in `_to_response`.
4. **Voice Briefing language & controls (D4) — `ParentPortal.tsx`:**
   - Set `utterance.lang` from `summaryData.language` (`en` → `en-IN`, `hi` → `hi-IN`, `mr` → `mr-IN`), pick a matching browser voice when available, add a Play/Stop toggle (`speechSynthesis.cancel()` on stop and unmount), and show an honest message if `speechSynthesis` is unavailable.
5. **Harden frontend entitlement state (D5, D6) — `ParentPortal.tsx`:**
   - Derive `isPremium` from `Boolean(sub?.is_active && sub?.plan_id && sub.plan_id !== 'free')`, surface subscription fetch errors instead of silently defaulting to Free, add `isPremium` to the `loadParentData` effect dependencies, guard empty `childId`, use `extractErrorMessage` for clean error text, and fix fallback plan IDs to `premium_monthly` / `premium_yearly`.
6. **Tests (isolated only):**
   - Backend: Free 403 vs Premium 200 on both summary endpoints; Gemini outage → 503 with **no** Firestore write; quiet-day template; `recommended_parent_action` round-trip; weekly endpoint gate tests.
   - Frontend + real Chromium CDP (isolated backend): Free parent sees locked buttons and zero Premium calls; Premium parent generates → sees text + parent action → clicks Listen/Stop; verify no unrelated Parent Portal regressions; run `npm test`, `npm run build`, and `scripts/e2e_browser_check.mjs`.

---

## 7. Resolution — Implemented with Option B (2026-12-14)

Approved by user (**Option B**: basic weekly metrics remain Free; Premium Hermes weekly insights shown to Premium users). Premium restrictions were **not** weakened, and no payment/subscription activation logic or unrelated Parent Portal features were modified.

### Files changed
- `Backend/models/hermes_models.py` — added optional `recommended_parent_action` to `SummaryResponse`.
- `Backend/services/hermes_summary_service.py` — removed silent hardcoded Gemini fallback (now raises `AIProviderUnavailableError` → 503 with **no** Firestore write); added localized `QUIET_DAY_ACTIONS`; validates model JSON; includes `recommended_parent_action` in the Gemini prompt, mock output, persistence, and response mapping.
- `Backend/routers/hermes_router.py` — `POST /summary/generate/{child_id}` and `GET /summary/{child_id}` now map `AIProviderUnavailableError` to **503** instead of returning canned text / swallowing errors.
- `Frontend_Website/src/pages/ParentPortal.tsx` —
  - **D2 (Option B):** clarified Free banner copy ("Basic weekly metrics below remain available"); rendered the previously-unused `weeklyReport` as the Premium **AI Weekly Insights (Hermes 7-Day Activity)** section (active days, mentor turns, quiz attempts, mastery %, streak/XP, 7-day grid).
  - **D4:** Voice Briefing sets `utterance.lang` (`en-IN`/`hi-IN`/`mr-IN`), selects a matching browser voice when available, toggles **Listen ↔ Stop Voice**, cancels speech on stop/unmount, and reports unsupported-browser/playback errors.
  - **D5/D6:** `planId` now honors `sub.is_active && sub.plan_id`; subscription fetch errors show a Retry notice instead of silently assuming Free; `isPremium` added to `loadParentData` effect deps; empty `childId` guarded; `apiFetch`'s normalized error message displayed directly; fallback plan IDs corrected to `premium_monthly`/`premium_yearly`.
- `Backend/tests/test_parent_briefings.py` (new) — 8 tests: Free 403 on Premium endpoints + 200 on basic weekly report, cross-parent 403, expired 403, quiet-day persistence with parent action, Gemini outage → 503 with zero Firestore writes, invalid JSON → 503 with zero writes, valid Gemini JSON round-trip, and `GET /summary` 503 on outage.
- `scripts/e2e_browser_check.mjs` — added `HERMES_MOCK=true` to the isolated backend and 8 real-Chromium checks covering Free locked state → SuperAdmin `grant_premium` → unlocked Premium briefing generation → `Recommended Parent Action` → AI Weekly Insights → Voice Play/Stop (`en-IN`).

### Verification results (isolated, non-production)
- **Backend targeted suites** (`test_parent_briefings.py` + Phase 5 AI + Phase 7 payments): **30 passed, 0 failed** (5 new honesty tests failed before the fix, all pass after).
- **Backend full suite** (`pytest -q`): **514 passed, 0 failed** (201.50s, exit 0).
- **Frontend:** `npm test` — **98 passed, 0 failed**; `npm run build` (`tsc -b` + Vite) — **pass** (max chunk 350.00 kB, `ParentPortal` 96.83 kB).
- **Real Chromium E2E** (`FRONTEND_PORT=3002 BACKEND_PORT=8016 node scripts/e2e_browser_check.mjs`): **35 passed, 0 failed** (112.9s), zero uncaught exceptions.
- **Flutter:** `flutter analyze` — **No issues found!**; `flutter test` — **421 passed, 0 failed** (unchanged).

### Remaining notes
- **Your live parent account (`lgxJTNCY…`) is still on the Free plan** because no subscription exists in Cloud Firestore for it — Generate/Listen will remain locked until a valid payment activates Premium. Live Gemini briefing quality and physical-device voice output remain unverified (mock-provider lane verified here).

