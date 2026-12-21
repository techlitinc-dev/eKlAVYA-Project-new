# Student Module — Rank Prediction, Score Prediction & College Cutoffs

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Rank Predictor (AIR / Percentile / Category Rank), Mastery Score Prediction & College Cutoff Explorer |
| **Persona** | Student (Rank Predictor: Premium; Cutoffs: Free; Hermes Score Prediction: Premium Student-only); SuperAdmin (Rank Predictor bypass); Parent (gated by linked child's resolved plan, multi-child ambiguity noted) |
| **Module ID** | `STU-17` |
| **Priority** | **P1** (Flutter default OMR tab calls unimplemented `POST /api/ai-hub/omr/evaluate` → `404` `STU17-GAP-01`; Cutoffs show `closing #0` / `Out of Range` before prediction `STU17-GAP-02`; `403` paywall lacks Upgrade CTA `STU17-GAP-03`; OMR→Predictor keeps wrong exam `STU17-GAP-04`) |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md`), `STU-04` (exam scope & category), `STU-11` (`11_STUDENT_TEST_RESULTS_AND_ANALYTICS.md` — actual test marks for grounded prediction), `STU-16` (`16_STUDENT_HERMES_AI.md` — `micro_topics` mastery weights feed `/api/hermes/score-prediction`), `STU-18` (`18_STUDENT_SUBSCRIPTION_AND_PAYMENTS.md` — Premium upgrade & entitlements), SuperAdmin College Cutoff Manager (`ADM-10`) |
| **Current implementation status** | **Backend:** `/rank/predict` and `/colleges/cutoffs` implemented as **deterministic heuristics** (not Gemini) with Premium gating on `/rank/predict`; `/api/hermes/score-prediction` computes mastery-weighted marks (Premium); **`POST /api/ai-hub/omr/evaluate` does NOT exist in Python source** (only in stale `Backend/openapi.json` and `Backend/docs/*.md`) · **Web:** `StudentRevisionAndTools.tsx` (`predictor`, `colleges` tabs with `403` Premium message) + `StudentDashboard.tsx` (score prediction) · **Flutter:** **Partially implemented / Broken in places** (`ExamToolsPage` defaults to a **`404` OMR tab pre-filled with dummy answers**, **Cutoffs render `closing #0` / `Out of Range` before prediction**, **`403` shows a retry loop with no Upgrade CTA**, **OMR→Predictor keeps stale exam**, **MHT-CET & disclaimer dropped**, **hardcoded `245` marks / `jee_main`**, and **`/api/hermes/score-prediction` is never called**) |
| **Source files analysed** | `Backend/routers/{sathee_ai_router,hermes_router,marks_router}.py`, `Backend/services/{ai_hub_admissions_service,hermes_insights_service,feature_gating_service,cpyqb_ctg_service}.py`, `Backend/models/{marks_sathee_models,hermes_models}.py`, `Backend/middleware/testing_auth.py`, `Backend/main.py`, `Frontend_Website/src/pages/student/{StudentRevisionAndTools,StudentDashboard}.tsx`, `Android_App/lib/features/tools/{data/datasources/tools_remote_data_source.dart,data/dtos/tools_dtos.dart,data/repositories/tools_repository_impl.dart,presentation/controllers/tools_controller.dart,presentation/providers/tools_providers.dart,presentation/pages/exam_tools_page.dart}`, `Android_App/lib/features/ai_hub/data/datasources/image_picker_gateway.dart` |

---

## B. Module Purpose

- **Why it exists:** Helps students translate raw mock/test marks into an estimated percentile, All-India Rank (AIR), category rank, and realistic college/branch options based on recent closing cutoffs — and (for Premium students) estimate exam marks from syllabus mastery.
- **Important architecture truth (verified in source):** Despite the "AI Rank Predictor" label, **neither `/api/ai-hub/rank/predict` nor `/api/hermes/score-prediction` calls Gemini or any ML model.** Both are **pure deterministic Python functions**:
  - `compute_rank_prediction` (`ai_hub_admissions_service.py:55-181`): non-linear logistic percentile curve + hardcoded candidate pool + shift offset + category multiplier, matched against verified 2025 cutoffs.
  - `predict_score_from_mastery` (`hermes_insights_service.py:40-70`): `mastered_weight / total_weight × subject_max_marks` with a ±10% band.
- **Plan gating (`feature_gating_service.py:39-47`):**
  - **College Cutoff Explorer (`GET /api/ai-hub/colleges/cutoffs`):** **Free** for all authenticated users.
  - **Rank Predictor (`POST /api/ai-hub/rank/predict`):** **Premium** (`ai_rank_prediction`).
  - **Hermes Score Prediction (`GET /api/hermes/score-prediction`):** **Premium**, **Student JWT only**.
  - **OMR Grader (`POST /api/ai-hub/omr/evaluate`):** **Not implemented in the backend.**
- **Expected outcome:** Students see honest heuristic estimates (with mandatory counselling disclaimers), never see phantom `#0` cutoffs or dead OMR forms, land on an Upgrade screen when hitting a `403`, and explore cutoffs for their actual exam (including MHT-CET where supported).

---

## C. Existing Application Analysis

### C.1 Rank Predictor (`sathee_ai_router.py:165-180`, `ai_hub_admissions_service.py:55-181`)
- **Endpoint:** `POST /api/ai-hub/rank/predict` → `RankPredictRequest` → `RankPredictResponse`.
- **Gating (`_gate_ai_feature`, `lines 51-65`):**
  - `superadmin` → bypasses gating and usage metering (`metered_sid = None`).
  - `student` → `FeatureGatingService().require(student_id, "ai_rank_prediction")` → **`403`** if Free/expired.
  - `parent` → resolves `default_student_scope(principal)` (`testing_auth.py:167-170` → **alphabetically first linked child ID**), checks that child's entitlements, and meters usage against that child (`meter_usage(metered_sid, "ai_rank_prediction")`).
- **Deterministic formula (`compute_rank_prediction`):**
  - `raw = clamp(rawMarks, -0.25 × maxMarks, maxMarks)`.
  - `diff_adj = {"easy": -0.025, "moderate": 0.0, "tough": +0.03}`.
  - `score_ratio = clamp(raw / maxMarks + diff_adj, 0, 1)`.
  - `percentile = clamp(100 × (1 - (1 - score_ratio)^2.6), min=10.0, max=99.99)` — **floored at 10.0 even for 0 or negative marks** (`line 87`).
  - `total_candidates = {"jee_main": 1_250_000, "jee_advanced": 180_000, "neet": 2_300_000, "mht_cet": 560_000}` (default `1_200_000`).
  - `predictedAIR = max(1, round(total_candidates × (100 - percentile) / 100))`.
  - `spread = max(5, round(predictedAIR × 0.08))`; `airRange = {min: max(1, AIR - spread), max: AIR + spread}`.
  - `category_factors = {GENERAL: 1.0, OBC-NCL: 0.23, OBC: 0.23, EWS: 0.11, SC: 0.075, ST: 0.032}`; `categoryRank = max(1, round(AIR × factor))`.
  - `eligibleColleges`: branches where `predictedAIR <= cutoffs["2025"][category]` (or `General` fallback), sorted ascending by `closingRank`, top **8**.
  - `confidenceScore = clamp(1.0 - 3.0 × (spread / AIR), 0.3, 0.9)` — since `spread ≈ 0.08 × AIR`, this evaluates to **`0.76` for almost every prediction** (`lines 152-153`).
  - `historicalTrend`: **always `[]`** (GAP-049 removed fabricated year trends).
  - MHT-CET (`exam == "mht_cet"`): returns `rankMetric: "state_merit_rank"`, `state: "Maharashtra"`, `eligibleColleges: []`, plus 6 hardcoded factual `referenceInstitutes` (`lines 140-147`).
  - `disclaimer`: `ESTIMATE_DISCLAIMER` + JoSAA/MCC (or Maharashtra CET Cell) verification notice (`lines 172-180`).

### C.2 College Cutoffs (`sathee_ai_router.py:183-202`, `ai_hub_admissions_service.py:638-695`)
- **Endpoint:** `GET /api/ai-hub/colleges/cutoffs` (Free; any valid JWT via `get_verified_principal`).
- **Query params:** `collegeId?`, `exam?` (`jee_advanced | jee_main | neet | mht_cet`), `category=General`, `studentAir?` (`≥1`), `studentPercentile?` (`0..100`).
- **Data source:** `load_pyq_dataset()["colleges"]` (in-memory dataset loaded at service init).
- **Behavior:**
  - **JEE/NEET:** reads `br.cutoffs["2025"]` (**hardcoded year**); `cat_cutoff = latest.get(category) or latest.get("General", 1000)` — **silently falls back to General (or `1000`)** when the requested category is absent (`line 681`). If `student_air` is provided, sets `isEligible = student_air <= cat_cutoff` and `cutoffForCategory`; **if `student_air` is `None`, neither field is added to the response**.
  - **MHT-CET:** reads `br.mhtCetCutoffs[]` filtered by `category`; sets `dataAvailable`; if `student_percentile` and records exist, picks the latest/highest record and sets `isEligible = student_percentile >= closingPercentile`; otherwise `isEligible = None` (tri-state unknown).
  - Returns `{success, status, message, colleges: [...], data: matched[0] if single collegeId else {colleges, totalCount}}`.

### C.3 Hermes Score Prediction (`hermes_router.py:461-475`, `hermes_insights_service.py:40-70, 190-204`)
- **Endpoint:** `GET /api/hermes/score-prediction` — **Student JWT only** (`_require_student_role`), **Premium** (`gating.require(child_id, "hermes_score_prediction")`).
- **Logic:** Iterates in-scope `micro_topics`, sums `weightage` (default 1) per subject, sums weights of `MASTERED` topics, and computes `predicted_marks = (mastered_weight / total_weight) × SUBJECT_MAX_MARKS` with `[0.9×, 1.1×]` low/high bounds.
- **Edge case:** If `micro_topics` has not been seeded (`total_weight == 0`), returns `0.0` predicted marks across subjects.
- **Usage:** Called on **React web** `StudentDashboard.tsx:101` (only when `canPredict` is true). **Never called anywhere in Flutter.**

### C.4 OMR Grader — Phantom Endpoint (`STU17-GAP-01`)
- Flutter `ToolsRemoteDataSource.evaluateOmr` (`tools_remote_data_source.dart:46-66`) POSTs multipart to **`/api/ai-hub/omr/evaluate`** with `omrImage`, `templateId`, and `scannedAnswersJson`.
- **Verified against source:** No `.py` file in `Backend/routers/` or `Backend/services/` defines `omr/evaluate` or any OMR grading logic; it appears only in stale `Backend/openapi.json` and `Backend/docs/{endpoints,userflow}.md`. `sathee_ai_router.py` registers only 5 routes (`vision/ocr`, `chat/stream`, `qa/generate-similar-questions`, `rank/predict`, `colleges/cutoffs`).
- **Impact:** The call always returns **`404 Not Found`**.

### C.5 Existing Flutter Implementation (`Android_App/lib/features/tools/`)
- **Screen (`exam_tools_page.dart`, `/child/tools`):** `ExamToolsPage` with `SegmentedButton`: `OMR Grader` (0, **default**) | `Rank Predictor` (1) | `Cutoffs` (2).
- **Confirmed defects:**
  1. **Default tab is broken & pre-filled with dummy data (`STU17-GAP-01`):** `ToolsState.activeTab = 0`, `omrDetectedAnswers = '1:A, 2:C, 3:B, 4:D, 5:A'` (`tools_controller.dart:34, 38`). Tapping `Grade OMR Sheet` hits a `404` endpoint.
  2. **Cutoffs render `closing #0` + `Out of Range` before prediction (`STU17-GAP-02`):** `BranchCutoffDto` (`tools_dtos.dart:172-173`) maps missing `isEligible` → `false` and missing `cutoffForCategory` → `0`; `_CutoffsTab` (`exam_tools_page.dart:561, 568`) renders `closing #0` and an `Out of Range` pill on every branch on initial load.
  3. **`403` paywall has no Upgrade CTA (`STU17-GAP-03`):** `_PredictorTab` (`exam_tools_page.dart:278-285`) shows `ErrorState(title: 'Prediction failed', onRetry: controller.predict)` on `403`, looping the same forbidden request instead of offering `/child/subscription`.
  4. **OMR → Predictor exam mismatch (`STU17-GAP-04`):** `useOmrMarksInPredictor` (`tools_controller.dart:207-215`) copies marks/maxMarks but leaves `predictorExam` unchanged (e.g., NEET OMR `720` marks → JEE Main predictor).
  5. **MHT-CET & disclaimer dropped (`STU17-GAP-05`):** `kPredictorExams` and `_CutoffsTab._exams` omit `mht_cet`; `RankPredictionDto` drops `rankMetric`, `state`, `referenceInstitutes`, and `disclaimer`.
  6. **Hardcoded `245` marks / `jee_main` & uncontrolled inputs (`STU17-GAP-06`):** `ToolsState` defaults `predictorExam = 'jee_main'`, `rawMarks = 245` (`lines 43-45`); `GlassTextField`s have only `hint` text (no controller), so changing exam updates `state.maxMarks` invisibly while the field keeps showing old text; invalid input silently keeps prior state (`double.tryParse(v) ?? state.rawMarks`).
  7. **Category filter & eager fetch (`STU17-GAP-09`):** Constructor calls `loadCutoffs()` for **all exams** on page open; `onCategoryChanged` doesn't refresh cutoffs; `EligibleCollegeDto` drops `collegeId`/`state`; `_TrendPainter` uses dark-theme colors (`0xFF38BDF8`, `0xFF94A3B8`) for an always-empty trend list.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Rank & Percentile Prediction | Estimate percentile, AIR, AIR band & category rank from marks + shift difficulty | Select exam, enter marks/max, pick category & shift → `Predict` | Returns heuristic estimate + mandatory disclaimer | Partially implemented | `POST /api/ai-hub/rank/predict` | **Premium** (`ai_rank_prediction`), SuperAdmin | Not AI (deterministic); `403` has no Upgrade CTA (`STU17-GAP-03`); hardcoded `245`/`jee_main` (`STU17-GAP-06`); disclaimer dropped (`STU17-GAP-05`) |
| Eligible Institutes List | Top 8 branches whose 2025 closing rank ≥ predicted AIR | Run Rank Predictor | Shows institute, branch, state & closing rank; tap opens Cutoff Explorer | Partially implemented | `eligibleColleges` in `RankPredictResponse` | Premium | `EligibleCollegeDto` drops `collegeId`/`state`; cards not tappable (`STU17-GAP-09`) |
| MHT-CET State Merit & Reference Institutes | Percentile-based state merit estimate + factual reference colleges | Select MHT-CET | Shows `state_merit_rank`, reference institutes & CET Cell disclaimer | Backend ready; **Flutter missing** | `exam: "mht_cet"`, `studentPercentile` | Premium for predict; Free for cutoffs | Omitted from Flutter exams & DTOs (`STU17-GAP-05`) |
| College Cutoff Explorer | Browse IIT/NIT/IIIT/AIIMS branches, seats, NIRF & closing cutoffs by category | Open `Cutoffs` tab; filter exam & category | Shows real cutoffs; eligibility pill only after rank/percentile entered | **Broken initial state (P1)** | `GET /api/ai-hub/colleges/cutoffs` | **Free** (any valid JWT) | Shows `closing #0` & `Out of Range` before prediction (`STU17-GAP-02`); silent General fallback (`STU17-GAP-07`); category change doesn't refetch (`STU17-GAP-09`) |
| Hermes Mastery Score Prediction | Estimate subject & total exam marks from `MASTERED` micro-topic weights (±10% band) | View Dashboard / Exam Tools score card | Premium students see mastery-based marks estimate; Free see Upgrade prompt | Backend & Web ready; **Flutter missing** | `GET /api/hermes/score-prediction` | **Premium + Student JWT only** | Never called in Flutter; returns `0` if `micro_topics` unseeded (`STU17-GAP-07`) |
| OMR Sheet Grader | Scan physical OMR sheet photo → bubble detection → `+4/−1` score → pipe to predictor | Upload OMR photo / edit bubbles → `Grade OMR Sheet` | Graded score from real backend | **Not implemented (backend); Broken in Flutter (P1)** | **None** (`POST /api/ai-hub/omr/evaluate` missing) | — | Always `404`; default tab pre-filled with dummy `'1:A, 2:C…'` (`STU17-GAP-01`); stale exam on handoff (`STU17-GAP-04`) |
| Historical Percentile Trend | Compare same-marks percentile across past 2 years | View prediction chart | Only rendered when verified multi-year data exists | Intentionally empty (`[]`) | `historicalTrend` | Premium | Always empty (GAP-049); painter uses dark-theme colors (`STU17-GAP-09`) |

---

## E. Screen-by-Screen Documentation

### E.1 `ExamToolsPage` (`/child/tools`) — Rank Predictor Tab (Tab 1, make default)
1. **Screen name & purpose:** `_PredictorTab` — Premium marks-to-rank/percentile estimator with category and shift-difficulty normalization.
2. **Entry point:** Student Dashboard → `Rank & Cutoffs`; `More` → `Rank Predictor`; post-test CTA on `My Test Results & Analytics` (`Use my score: 184/300`, `STU-11`).
3. **Navigation destinations:**
   - `403` / `Upgrade to Premium` → `/child/subscription` (`STU-18`).
   - Tap an eligible institute → `/child/tools?tab=cutoffs&collegeId=<id>` (`Cutoffs` tab filtered to that college).
4. **UI layout (Light Lavender Luxury):**
   - **Premium header badge:** `Premium` pill + *"Heuristic estimate based on multi-year normalization — not an official NTA rank."*
   - Exam chips: `JEE Main (300)` | `JEE Advanced (360)` | `NEET-UG (720)` | `MHT-CET (200/300)` — initialized from the student's `exam_scope` (`STU-04`).
   - Input card: `Raw marks` (signed decimal keyboard, allows negative marking down to `-0.25×max`), `Max marks` (auto-filled from exam preset, editable with visible `TextEditingController`), optional `Use my latest test score` chip.
   - Category chips: `General` | `OBC-NCL` | `EWS` | `SC` | `ST`.
   - Shift difficulty chips: `Easy shift` | `Moderate shift` | `Tough shift`.
   - Primary gradient button: `Predict Rank & Percentile` (lock icon for Free users).
   - **Free-user paywall card (on `403` or pre-check via `entitlementsProvider`):** frosted lavender card with `Icons.lock_rounded`, *"AI Rank Prediction is a Premium feature"*, and gradient `Upgrade to Premium` button → `/child/subscription`.
   - **Result card:** 3 metric columns (`Percentile`, `AIR` / `State Merit Rank` for MHT-CET, `{category} Rank`), `AIR band: #min – #max`, `Model confidence: X%` (labeled *"band tightness"*, not statistical accuracy).
   - **Disclaimer card (always visible with results):** renders `p.disclaimer` verbatim in muted purple text.
   - **Top Eligible Institutes:** tappable cards (`institute`, `branch`, `state`, `Closing #rank`).
   - **MHT-CET:** `Reference Institutes` list + `eligibleColleges.isEmpty` explanation (*"MHT-CET CAP cutoffs are percentile- and round-specific; check cetcell.mahacet.org"*).
5. **Header & app bar:** `Exam Utilities` with segmented control (`Rank Predictor` | `Cutoffs` | `OMR Grader` [hidden/disabled until backend exists]).
6. **Buttons & actions:** Exam/category/shift chips, `Use my latest test score`, `Predict`, `Upgrade to Premium`, tappable eligible college cards.
7. **Forms & validation rules:**
   - `maxMarks > 0` and `≤ 1000` (client sanity bound; backend only enforces `> 0`).
   - `rawMarks` between `-0.25 × maxMarks` and `maxMarks` (matches backend clamp; warn inline instead of silently clamping).
   - Controllers synced when exam preset changes `maxMarks`.
8. **Loading state:** Button spinner `Predicting…` (fast deterministic call; <1s expected).
9. **Empty state:** Before prediction: illustrative card *"Enter your mock test marks to estimate your percentile, AIR band, and eligible branches."*
10. **Error state:**
    - **`403`:** Dedicated Premium paywall card with `Upgrade to Premium` CTA (**never** a generic Retry loop).
    - `422`: Inline field errors (e.g., `maxMarks > 0`, `rawMarks >= -75`).
    - Network error: Retryable banner preserving inputs.
11. **Success state:** Result card + disclaimer + eligible colleges; automatically refreshes Cutoffs tab with `studentAir`/`studentPercentile` and current category.
12. **Responsive behaviour:** Phone: single column; Tablet (≥900 dp): inputs on left (40%), results + eligible colleges on right (60%).
13. **Accessibility requirements:** Metrics grouped with semantic labels (`"Predicted All India Rank 42,500"`); paywall button ≥48 dp; disclaimer readable contrast (`#766A91` on white glass).
14. **API calls triggered:** `POST /api/ai-hub/rank/predict`; `GET /api/hermes/entitlements` (to show lock state before tapping).
15. **Data displayed:** Full `RankPredictionDto` **including** `rankMetric`, `state`, `referenceInstitutes`, and `disclaimer`.
16. **Permission requirements:** Student JWT with active Premium plan (own or linked parent's plan per `FeatureGatingService`); SuperAdmin bypass; Free users can view the form but must see the lock/Upgrade state.

### E.2 `ExamToolsPage` — College Cutoffs Tab (Tab 2)
1. **Screen name & purpose:** `_CutoffsTab` — Free explorer for verified institute/branch closing cutoffs and optional eligibility check.
2. **Entry point:** `Cutoffs` segment; deep link from eligible college card (`?tab=cutoffs&collegeId=...`); after running Rank Predictor.
3. **Navigation destinations:** Back to Rank Predictor tab; external official counselling portal link (optional).
4. **UI layout:**
   - Exam filter chips: `All Institutes` | `IITs (JEE Advanced)` | `NITs / IIITs (JEE Main)` | `Medical (NEET)` | `Maharashtra (MHT-CET)`.
   - Category chips (synced with predictor, but independently changeable → triggers refetch).
   - Optional manual `Check my AIR / Percentile` input (so Free users can check eligibility without Premium prediction!).
   - Helper caption: *"Showing 2025 closing cutoffs for {category}. Enter a rank or run the Rank Predictor to see eligibility."*
   - College cards: name, `NIRF #rank`, city/state, expandable branch rows:
     - Branch name + seats + **`Closing #<cutoff>`** (or *"Cutoff not available"*).
     - Eligibility pill **only when `isEligible != null`**: `Eligible` (green) / `Out of Range` (neutral); when `null`, show `Check eligibility` / no pill (**never** `closing #0` or false `Out of Range`).
5. **Header & actions:** Exam/category filters, manual rank input, pull-to-refresh.
6. **Forms & validation:** Manual AIR `≥ 1` integer or percentile `0..100`.
7. **Loading state:** `SkeletonLoader` cards on filter change.
8. **Empty state:** *"No institutes found for this filter."*
9. **Error state:** `ErrorState('Could not load cutoffs', message, onRetry: loadCutoffs)`.
10. **Success state:** Real cutoffs displayed; if backend fell back to General for a missing category, show *"Category cutoff unavailable — showing General cutoff"* once backend exposes `isFallback` (see `STU17-GAP-07`).
11. **Responsive & accessibility:** Phone single column; tablet 2-column grid; branch rows wrap cleanly without clipping long branch names.
12. **API calls triggered:** `GET /api/ai-hub/colleges/cutoffs?exam=&category=&studentAir=&studentPercentile=&collegeId=`.
13. **Data displayed:** `CollegeCutoffDto` (`id`, `name`, `exam`, `nirfRank`, `state`, `city`, `branches[]`), `BranchCutoffDto` with **`bool? isEligible`**, **`int? cutoffForCategory`**, `dataAvailable`, `closingPercentile`, `cutoffRecord`.
14. **Permission requirements:** Any valid JWT (**Free allowed**).

### E.3 `ExamToolsPage` — OMR Grader Tab (Tab 0) — **Blocked / Not Implemented**
1. **Current status:** **Backend endpoint `POST /api/ai-hub/omr/evaluate` does not exist.** Do not ship this tab as functional.
2. **Required action:**
   - **Remove the hardcoded `omrDetectedAnswers = '1:A, 2:C, 3:B, 4:D, 5:A'`** immediately (`STU17-GAP-01`).
   - Either **hide/disable the OMR tab** behind a feature flag (`omrGraderEnabled = false`) with an honest *"Coming soon"* state, **or** implement the backend endpoint first (multipart image + template validation + bubble detection + answer-key grading) before enabling the tab.
3. **If implemented later:** Must default `predictorExam` from `templateId` (`jee_main_paper1_2026 → jee_main`, `jee_advanced_paper1_2026 → jee_advanced`, `neet_ug_2026 → neet`) in `useOmrMarksInPredictor()` (`STU17-GAP-04`), and start with an empty detected-bubbles field.

### E.4 Workflow & Paywall Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant UI as ExamToolsPage
    participant C as ToolsController
    participant API as FastAPI
    participant Gate as FeatureGatingService
    participant SVC as AIHubAdmissionsService

    S->>UI: Open Rank & Cutoffs (/child/tools -> Rank Predictor default)
    UI->>API: GET /api/hermes/entitlements (and/or GET /colleges/cutoffs [Free])
    API->>Gate: get_entitlements(student_id)
    Gate-->>UI: { ai_rank_prediction: false, plan: "free" } (for Free student)
    alt Free student taps Predict (or locked button)
        UI-->>S: Premium lock card + "Upgrade to Premium" -> /child/subscription [FIX STU17-GAP-03]
        Note over UI,API: If called directly: POST /rank/predict -> 403 (no Retry loop)
    else Premium student enters marks & taps Predict
        UI->>C: predict(exam, rawMarks, maxMarks, category, shiftDifficulty)
        C->>API: POST /api/ai-hub/rank/predict (Bearer JWT)
        API->>Gate: require(student_id, "ai_rank_prediction")
        API->>SVC: compute_rank_prediction(request, colleges)
        Note over SVC: Deterministic logistic curve + 2025 cutoffs (no Gemini call)
        SVC-->>UI: 200 { predictedPercentile, predictedAIR, airRange, categoryRank, eligibleColleges, disclaimer, ... }
        UI-->>S: Result card + disclaimer [FIX STU17-GAP-05] + eligible colleges
        UI->>API: GET /colleges/cutoffs?exam=&category=&studentAir= [Free]
        API-->>UI: Branches with isEligible true/false
        Note over UI: Before prediction (studentAir omitted): isEligible == null -> NO pill, real cutoff (never #0) [FIX STU17-GAP-02]
    end
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/ai-hub/rank/predict` | **Premium** Student (self) / Parent (first linked child — `STU17-GAP-08`) / SuperAdmin | `RankPredictRequest { exam="jee_main", rawMarks=150 (-75..720), maxMarks=300 (>0), category="General", shiftDifficulty="moderate", state?, session? }` (aliases: `expectedScore`, `maxScore`, `homeState`) | `200` → `RankPredictResponse` | `401`, **`403` (Free/expired)**, `422` (`rawMarks` out of `-75..720`, `maxMarks <= 0`) | `_PredictorTab` | `403` → Upgrade paywall card; `422` → inline field error |
| `GET` | `/api/ai-hub/colleges/cutoffs` | **Free** — any valid JWT | Query: `collegeId?`, `exam?` (`jee_advanced\|jee_main\|neet\|mht_cet`), `category=General`, `studentAir?` (`≥1`), `studentPercentile?` (`0..100`) | `200` → `{ success, status, message, colleges: [...], data }` | `401`, `422` (`studentAir < 1` or percentile out of range) | `_CutoffsTab` | Retryable `ErrorState`; keep filters |
| `GET` | `/api/hermes/score-prediction` | **Premium + Student JWT only** (`403` for Parent & Free) | — | `200` → `ScorePrediction { child_id, subjects: { subj: { mastery_pct, predicted_marks, low, high, max_marks } }, predicted_total, total_low, total_high, max_marks, generated_at }` | `401`, `403` (Parent or Free), `404` (child missing) | Dashboard / Exam Tools score card (to wire) | `403` → Upgrade card; `total_weight=0` → prompt to seed/complete quizzes |
| ~~`POST`~~ | `/api/ai-hub/omr/evaluate` | — | — | **NOT IMPLEMENTED in FastAPI** (stale `Backend/openapi.json` only) | **`404 Not Found`** at runtime | `_OmrTab` | Hide tab / mark Coming Soon; never prefill dummy bubbles |

### Actual JSON Examples

**`POST /api/ai-hub/rank/predict` → `200 OK` (Premium JEE Main, 245/300, General, moderate):**
```json
{
  "success": true,
  "status": 200,
  "message": "Rank prediction successful.",
  "exam": "jee_main",
  "predictedPercentile": 98.11,
  "predictedAIR": 23625,
  "predictedAir": 23625,
  "airRange": { "min": 21735, "max": 25515 },
  "predictedRankRange": { "min": 21735, "max": 25515 },
  "category": "General",
  "categoryRank": 23625,
  "confidenceScore": 0.76,
  "historicalTrend": [],
  "eligibleColleges": [
    {
      "collegeId": "nit_trichy",
      "institute": "NIT Tiruchirappalli",
      "branch": "Civil Engineering",
      "closingRank": 24100,
      "state": "Tamil Nadu"
    }
  ],
  "rankMetric": "all_india_rank",
  "state": null,
  "referenceInstitutes": null,
  "disclaimer": "Estimates are indicative only and do not guarantee admission or rank. Verify closing ranks on the official JoSAA / MCC portals before counselling."
}
```

**`GET /api/ai-hub/colleges/cutoffs?exam=jee_main&category=OBC-NCL` (no `studentAir`):**
```json
{
  "success": true,
  "status": 200,
  "message": "College details retrieved.",
  "colleges": [
    {
      "id": "nit_trichy",
      "name": "NIT Tiruchirappalli",
      "exam": "jee_main",
      "nirfRank": 9,
      "state": "Tamil Nadu",
      "city": "Tiruchirappalli",
      "branches": [
        {
          "branchCode": "CE",
          "branchName": "Civil Engineering",
          "seats": 120,
          "cutoffs": { "2025": { "General": 24100, "OBC-NCL": 8100 } }
        }
      ]
    }
  ],
  "data": { "colleges": ["..."], "totalCount": 1 }
}
```
*(Notice: without `studentAir`, `isEligible` and `cutoffForCategory` are **absent** — Flutter must treat them as nullable, never `false`/`0`.)*

---

## G. Database Documentation

- **Primary persistence:** `POST /api/ai-hub/rank/predict` and `GET /api/ai-hub/colleges/cutoffs` **do not write prediction history to Firestore**. College cutoffs are read from the in-memory `pyq_dataset["colleges"]` loaded by `load_pyq_dataset()` (SuperAdmin cutoff management updates this dataset / its backing store — see `ADM-10`).
- **Firestore collections touched:**
  - `hermes_usage` (`services/ai_contract.py:meter_usage`): increments `ai_rank_prediction` usage count for the metered student on each successful `/rank/predict` call.
  - `children`, `parents` (via `SubscriptionService` / `FeatureGatingService`): reads active subscription for the student or their parent; reads `plan_overrides` for plan entitlements.
  - `micro_topics` and `micro_states/{child_id}/topics` (for `/api/hermes/score-prediction`): reads `weightage` and `state == "MASTERED"` per in-scope topic (`STU-16`).
- **Security rules:** `firestore.rules` denies all direct client SDK access; all gating and reads go through FastAPI.
- **Local state:** `ToolsState` holds form inputs and the latest `RankPredictionDto` in memory only; nothing is persisted across app restarts, and no sensitive data is stored locally.

---

## H. Flutter Implementation Specification (No Code)

- **Stop the broken OMR default (`STU17-GAP-01`, `STU17-GAP-04`):**
  - Remove the hardcoded `omrDetectedAnswers = '1:A, 2:C, 3:B, 4:D, 5:A'` from `ToolsState`.
  - Default `activeTab` to `1` (Rank Predictor) or `2` (Cutoffs, Free-friendly), and hide the `OMR Grader` segment behind a disabled/Coming-Soon flag until `POST /api/ai-hub/omr/evaluate` is actually implemented in FastAPI.
  - If OMR is ever enabled, map `omrTemplate` → `predictorExam` in `useOmrMarksInPredictor()`.
- **Fix nullable cutoff eligibility (`STU17-GAP-02`):**
  - Change `BranchCutoffDto.isEligible` to `bool?` (`json['isEligible'] as bool?`) and `cutoffForCategory` to `int?` (`json['cutoffForCategory'] == null ? null : _toInt(...)`); add `dataAvailable` (`bool?`) and `closingPercentile` (`double?`).
  - In `_CutoffsTab`, render `Closing #<cutoff>` only when `cutoffForCategory != null` (otherwise *"Cutoff not listed"*), and render `Eligible` / `Out of Range` pills **only when `b.isEligible != null`**.
- **Fix Premium paywall UX (`STU17-GAP-03`):**
  - Check `entitlementsProvider` (`GET /api/hermes/entitlements`) on entering `_PredictorTab`; show a `Premium` lock banner and route Free users to `/child/subscription` (or let them tap Predict and catch `403`).
  - On `ApiFailure` with `httpStatus == 403`, render a dedicated `PremiumGateCard` with `Upgrade to Premium` (`context.push('/child/subscription')`) instead of `ErrorState(onRetry: predict)`.
- **Complete DTOs & MHT-CET support (`STU17-GAP-05`):**
  - Add `rankMetric`, `state`, `referenceInstitutes` (`List<ReferenceInstituteDto>`), and `disclaimer` to `RankPredictionDto`; add `collegeId` and `state` to `EligibleCollegeDto`.
  - Add `mht_cet` to `kPredictorExams` and `_CutoffsTab._exams`; pass `studentPercentile` in `getCutoffs` when `exam == 'mht_cet'`; add `collegeId` filter support for deep links.
  - Always render `prediction.disclaimer` below results.
- **Replace hardcoded defaults & uncontrolled inputs (`STU17-GAP-06`):**
  - Initialize `predictorExam` from `todayProvider.examScope` (`JEE_MAIN → jee_main`, `NEET → neet`, etc.) and `rawMarks` from the student's latest completed test score (if available via `STU-11`), otherwise leave blank with hint text.
  - Use `TextEditingController`s for `rawMarks` / `maxMarks` synced with `onPredictorExamChanged`; validate `maxMarks > 0` and `-0.25*maxMarks <= rawMarks <= maxMarks` inline; allow signed decimal input.
- **Wire Hermes Score Prediction (`STU17-GAP-07`):**
  - Add `getScorePrediction()` (`GET /api/hermes/score-prediction`) to the Dashboard/Insights data source, gated by `entitlements.hermes_score_prediction == true` (matching web `StudentDashboard.tsx:101`), and display subject mastery bars + `predicted_total` (`total_low – total_high`) on the Student Dashboard or Exam Tools header.
- **Backend / contract improvements (coordinate, don't silently expand Flutter scope):**
  - Return `appliedCutoffCategory` / `isCategoryFallback` and `cutoffYear` from `get_college_cutoffs` so the UI can disclose when General cutoffs are substituted (`STU17-GAP-07`).
  - Add optional `studentId` query/body param to `/rank/predict` authorized via `authorize_student_target` to resolve multi-child parent ambiguity (`STU17-GAP-08`).
  - Consider renaming UI copy from "AI Rank Predictor" to "Rank & Percentile Estimator (Normalization Model)" for honesty, since no AI model is invoked.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Flutter:** Remove dummy `omrDetectedAnswers` prefill; hide/disable OMR tab (or gate behind `omrGraderEnabled=false`) and make Rank Predictor / Cutoffs the default tab | No `404` calls or fake pre-filled OMR answers (`STU17-GAP-01`) | `STU-01` |
| 2 | **Flutter:** Make `BranchCutoffDto.isEligible` (`bool?`) and `cutoffForCategory` (`int?`) nullable; update `_CutoffsTab` to hide eligibility pills until a rank/percentile is supplied | Real closing cutoffs shown; zero `closing #0` or false `Out of Range` labels (`STU17-GAP-02`) | Step 1 |
| 3 | **Flutter:** Add Premium entitlement check + `403` `PremiumGateCard` with `Upgrade to Premium` → `/child/subscription` on `_PredictorTab` | Free users get a clear upgrade path instead of a `403` retry loop (`STU17-GAP-03`) | `STU-18` |
| 4 | **Flutter:** Extend `RankPredictionDto` (`rankMetric`, `state`, `referenceInstitutes`, `disclaimer`), `EligibleCollegeDto` (`collegeId`, `state`), and `BranchCutoffDto` (`dataAvailable`, `closingPercentile`) | Full backend response parity (`STU17-GAP-05`) | Step 2 |
| 5 | **Flutter:** Add MHT-CET to predictor & cutoffs (with `studentPercentile`), render mandatory `disclaimer` and reference institutes | MHT-CET students see state merit rank, reference colleges & CET Cell notice (`STU17-GAP-05`) | Step 4 |
| 6 | **Flutter:** Initialize exam from `exam_scope` and marks from latest test; bind `TextEditingController`s to exam presets; add signed/decimal input validation | No hardcoded `245` / `jee_main` mismatch; inputs always visible and validated (`STU17-GAP-06`) | `STU-04`, `STU-11` |
| 7 | **Flutter:** Add `getScorePrediction()` and render Premium mastery-based score card on Dashboard / Exam Tools (gated by `hermes_score_prediction`) | Flutter reaches parity with web score prediction (`STU17-GAP-07`) | `STU-02`, `STU-16` |
| 8 | **Flutter:** Lazy-load cutoffs on Cutoffs tab entry; reload on category change; make eligible-college cards deep-link to filtered college detail (`collegeId`) | Fewer wasted requests; smooth predictor → college exploration (`STU17-GAP-09`) | Step 4 |
| 9 | **Backend (contract hardening):** Expose `cutoffYear` & `isCategoryFallback` in cutoffs; accept authorized `studentId` for multi-child parents; cap `maxMarks` reasonably | Transparent category fallback & unambiguous multi-child gating (`STU17-GAP-07/08`) | `STU-01`, `STU-18` |
| 10 | **Theme & a11y:** Apply Light Lavender Luxury tokens (replace dark `_TrendPainter` colors if trend ever ships), responsive 2-pane tablet layout, and semantic metric labels | Consistent light-lavender design across phone & tablet | Phase 5 theme |
| 11 | **Execute full test matrix (§J)** for Free/Premium students, multi-child parent, MHT-CET, empty cutoffs & offline | All §J criteria pass | Steps 1–10 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Open `/child/tools` on fresh install | **Smoke / Regression** | Lands on working Rank Predictor or Cutoffs tab; **zero** `/api/ai-hub/omr/evaluate` `404` calls; no `'1:A, 2:C…'` dummy text (`STU17-GAP-01`) |
| Open Cutoffs tab before running any prediction | **UI regression (P1)** | Branch rows show real closing cutoffs (e.g., `Closing #24100` after selecting rank) or *"Cutoff not listed"* — **never `closing #0` and never `Out of Range`** (`STU17-GAP-02`) |
| Free student taps `Predict Rank & Percentile` | **Premium gate (P1)** | `403` intercepted → Premium paywall card with **`Upgrade to Premium`** navigating to `/child/subscription`; no Retry loop (`STU17-GAP-03`) |
| Premium student (own or parent's plan) predicts JEE Main 245/300 General moderate | **Positive E2E** | `200 OK`; percentile, AIR, band, category rank match deterministic formula; **disclaimer rendered**; top 8 eligible colleges shown |
| NEET student opens Rank Predictor | **Context** | Exam defaults to `NEET-UG (720)`, not `jee_main`; `maxMarks` controller visibly shows `720` (`STU17-GAP-06`) |
| Invalid inputs (`maxMarks = 0`, `rawMarks > maxMarks`, negative below `-0.25×max`, non-numeric text) | **Validation** | Inline client error blocks submit; no silent retention of `245` (`STU17-GAP-06`) |
| MHT-CET prediction & cutoff explorer | **State exam** | `rankMetric == "state_merit_rank"` displayed; `referenceInstitutes` listed; `studentPercentile` sent to `/colleges/cutoffs`; `isEligible == null` shown as unknown (`STU17-GAP-05`) |
| Cutoff category with missing category entry in dataset | **Data transparency** | Backend discloses General fallback (`isCategoryFallback`) or UI labels it; never silently presents General rank as SC/ST cutoff (`STU17-GAP-07`) |
| Free student opens Cutoffs tab and enters manual AIR | **Free tier** | `200 OK` with `Eligible` / `Out of Range` flags — works **without** Premium |
| Parent with 2 linked children (Child A Free, Child B Premium) calls `/rank/predict` | **Multi-child RBAC** | Explicit `studentId` selects intended child; unauthorized child rejected (`STU17-GAP-08`) |
| Premium student with `micro_topics` seeded and 50% weight mastered calls `/api/hermes/score-prediction` | **Score prediction** | Flutter displays subject `predicted_marks` and `predicted_total` ±10% band; unseeded `micro_topics` shows honest setup prompt (`STU17-GAP-07`) |
| Parent JWT calls `GET /api/hermes/score-prediction` | **RBAC** | `403 Forbidden` (Student-only endpoint) |
| Airplane mode during Predict / Cutoffs | **Network failure** | Retryable error banner; form inputs and category preserved |
| Backend restart after predictions | **Statelessness check** | App handles fresh state gracefully (predictions are not persisted server-side; no phantom history) |
| Phone 360×800 & tablet 1024×768 | **Responsive / a11y** | No overflow on branch rows or metric columns; Light Lavender tokens only; metrics announced clearly |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU17-GAP-01 (P1 — Default OMR Grader tab calls a non-existent backend endpoint with dummy prefill):**
   - **Evidence:** `ToolsRemoteDataSourceImpl.evaluateOmr` (`tools_remote_data_source.dart:61-65`) POSTs to `/api/ai-hub/omr/evaluate`. No `.py` file in `Backend/` implements this route (only stale `Backend/openapi.json` and `Backend/docs/{endpoints,userflow}.md`). `ToolsState` defaults to `activeTab = 0` with `omrDetectedAnswers = '1:A, 2:C, 3:B, 4:D, 5:A'` (`tools_controller.dart:34, 38`).
   - **Impact:** The first screen users see in Exam Utilities always fails with `404`, and the form is pre-populated with fake bubble data.
2. **STU17-GAP-02 (P1 — Cutoffs tab displays `closing #0` and `Out of Range` on every branch before prediction):**
   - **Evidence:** `get_college_cutoffs` (`ai_hub_admissions_service.py:682-685`) omits `isEligible` and `cutoffForCategory` when `studentAir` is `None`. `BranchCutoffDto` (`tools_dtos.dart:172-173`) coerces them to `false` and `0`, and `_CutoffsTab` (`exam_tools_page.dart:561, 568`) renders `closing #0` + `Out of Range`.
   - **Impact:** Every branch falsely appears out of reach with a `#0` cutoff on initial load.
3. **STU17-GAP-03 (P1 — `403` Premium paywall has no Upgrade CTA):**
   - **Evidence:** `_gate_ai_feature` (`sathee_ai_router.py:64`) raises `403` for Free users; `_PredictorTab` (`exam_tools_page.dart:278-285`) renders `ErrorState(title: 'Prediction failed', onRetry: controller.predict)`.
   - **Impact:** Free students hit a dead-end retry loop instead of being offered the Premium upgrade.
4. **STU17-GAP-04 (P1 — OMR → Predictor handoff keeps stale exam):**
   - **Evidence:** `useOmrMarksInPredictor` (`tools_controller.dart:207-215`) copies `marksCalculated`/`maxMarks` without mapping `omrTemplate` to `predictorExam`.
   - **Impact:** A graded NEET sheet (`720` max) predicts a JEE Main rank out of `720` marks.
5. **STU17-GAP-05 (P2 — MHT-CET unsupported & mandatory disclaimers dropped in Flutter):**
   - **Evidence:** `kPredictorExams` (`tools_controller.dart:11-15`) and `_CutoffsTab._exams` (`exam_tools_page.dart:472-477`) omit `mht_cet`; `RankPredictionDto` (`tools_dtos.dart:98-150`) omits `rankMetric`, `state`, `referenceInstitutes`, and `disclaimer`; `getCutoffs` lacks `studentPercentile` and `collegeId`.
   - **Impact:** MHT-CET students cannot use the tool; JEE/NEET students never see the required JoSAA/MCC counselling disclaimer.
6. **STU17-GAP-06 (P2 — Hardcoded `245` marks / `jee_main` & uncontrolled inputs):**
   - **Evidence:** `ToolsState` (`tools_controller.dart:43-45`) hardcodes `predictorExam = 'jee_main'`, `rawMarks = 245`; `GlassTextField`s (`exam_tools_page.dart:222-239`) use only `hint` without controllers, and `double.tryParse(v) ?? state.rawMarks` silently ignores invalid edits.
   - **Impact:** Wrong-exam defaults for NEET students, invisible `maxMarks` updates on exam switch, and confusing input behavior.
7. **STU17-GAP-07 (P2 — Heuristic presented as AI, near-constant confidence, silent General cutoff fallback & unwired score prediction):**
   - **Evidence:** `compute_rank_prediction` (`ai_hub_admissions_service.py:55-181`) uses fixed candidate pools, a `10.0` percentile floor (`line 87`), fixed category multipliers (`lines 96-105`), and `confidenceScore = 1 - 3*(0.08) ≈ 0.76` (`lines 152-153`); `get_college_cutoffs` hardcodes `"2025"` and falls back to `General` or `1000` (`line 681`) without disclosure; `/api/hermes/score-prediction` (`hermes_insights_service.py:40-70`) returns `0` if `micro_topics` is unseeded and is never called in Flutter.
   - **Impact:** Overstated "AI" precision, misleading category cutoffs, and missing score-prediction parity with web.
8. **STU17-GAP-08 (P2 — Multi-child parent ambiguity in `_gate_ai_feature`):**
   - **Evidence:** `sathee_ai_router.py:63` calls `default_student_scope(principal)` for parents (`testing_auth.py:167-170` → `sorted(_linked_child_ids(...))[0]`); `/rank/predict` accepts no `studentId`.
   - **Impact:** In multi-child families, gating and usage metering always target the alphabetically first child.
9. **STU17-GAP-09 (P3 — Eager all-exam cutoff fetch, stale category filter & dark-theme painter):**
   - **Evidence:** `ToolsController` constructor calls `loadCutoffs()` with `cutoffExam = ''` (`tools_controller.dart:135, 274`); `onCategoryChanged` doesn't refetch; `EligibleCollegeDto` drops `collegeId`/`state`; `_TrendPainter` hardcodes `0xFF38BDF8` / `0xFF94A3B8` (`exam_tools_page.dart:434, 450`) for an always-empty `historicalTrend`.
   - **Impact:** Unnecessary initial network load, stale cutoff eligibility after category change, non-clickable college cards, and dark-mode leftovers.

### Recommendations (Not Confirmed Bugs)
- Rebrand the UI label from "AI Rank Predictor" to **"Rank & Percentile Estimator"** with a short methodology note explaining the normalization curve, candidate-pool assumptions, and 2025 cutoff year.
- Allow Free users to check manual AIR/percentile eligibility in the Cutoff Explorer (backend already supports `studentAir`/`studentPercentile` for Free) while keeping automated marks→rank prediction Premium.
- Do not reintroduce a historical trend chart unless verified multi-year percentile datasets are added to the backend (`historicalTrend` is intentionally `[]` per GAP-049).
