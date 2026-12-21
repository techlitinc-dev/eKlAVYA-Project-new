# PHASE 01 — Repository Analysis, Feature-Parity Matrix & Project Setup

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Analyze the backend + web userflow, lock the feature-parity matrix, and scaffold a clean Flutter project with linting and folder conventions.
**Prerequisites:** None.
**Estimated effort:** 1 day.

---

## Task 1.1 — Backend capability analysis

**Subtasks**

1. Read repo-root `endpoints.md` fully. Build an endpoint inventory table grouped by domain: Auth, Onboarding, Hermes, CPYQB, CTG/Custom Test, RFC, Notebooks, Assignments, Heatmaps/Leagues, NEET NCERT, AI Hub (OCR/SSE/similar/OMR/rank/cutoffs), Diagnostic, Schedule, Study Center/Materials, Dashboards (parent/student), Payments, SuperAdmin (out of app scope).
2. For each endpoint record: method+path, auth role (`parent|student|public`), request shape (reference section), response shape, and which web page consumes it (map via `Frontend_Website/src/pages/**` and `src/services/**`).
3. Read `Backend/userflow.md` and mirror its 10 flows into app terms — the app's navigation must let a user complete every flow:
   1. Parent registration & verification
   2. Child onboarding (create profile → credentials)
   3. Preferences & exam selection
   4. Diagnostic test (start → CBT → submit → results)
   5. Analytics → adaptive schedule
   6. Daily student loop (dashboard → study → PYQ practice → doubts)
   7. Practice testing (custom tests)
   8. AI features (tutor/mentor)
   9. Parent monitoring (dashboard, reports, goals)
   10. Subscription & payments

**Deliverable:** `TASK-2-ANDROID-APP/analysis/api-inventory.md` with the tables from subtasks 1–3.

**Test:** completeness lint — every endpoint in `endpoints.md` appears exactly once in the inventory.
**Expected output:** lint prints `0 missing / 0 duplicates`.

---

## Task 1.2 — Feature-parity matrix (web → app)

**Subtasks**

1. Enumerate every option on the web's two portals by walking `Frontend_Website/src/pages/**`:
   - **Student:** dashboard (countdown, Concept Wall banner, Daily Dose, heatmap, leagues, score prediction, quick links), mentor (chat, languages, micro-topics, Concept Wall panel, mastery quiz, SSE doubt solver, Snap&Solve OCR), PYQ/NCERT (filters, practice MCQ/NAT, video-solution placeholder, bookmark, report issue), tests & CBT (assigned diagnostics list, CTG wizard, fullscreen CBT, homework join), revision & tools (flashcards, smart notebooks, error notebook, rank predictor, cutoffs, OMR), results, schedule.
   - **Parent:** dashboard (child progress, attention flags), weekly report, goals, schedule test + tracker, assignments (lookup/classroom analytics), billing/subscriptions, child profile management, schedule generate/view/history, settings.
2. Build the parity matrix: `feature_id | web_location | api_endpoints | app_module | app_route | phase`. Every row gets a Phase 04–13 assignment.
3. Flag rows with **backend blockers** (e.g., GAP-015 assignment-creation 403 for parents): mark `blocked-by-backend` with the GAP id; the app must show an honest "unavailable" state instead of faking (per `ANALYSIS.MD` §5).

**Deliverable:** `analysis/parity-matrix.md`.

**Test:** row-count assertion — matrix covers 100% of the web nav items found in subtask 1 (script compares lists).
**Expected output:** `0 uncovered web features`.

---

## Task 1.3 — Flutter project scaffold

**Subtasks**

1. If `Android_App/` does not exist as a clean base: `flutter create --org ai.eklavya --platforms android,ios eklavya_app`. (If reusing the existing `Android_App/`, first `git status` — preserve implemented features; this doc set treats the app as a rebuild/verification spec, and later phases cite the files that must exist.)
2. `pubspec.yaml` — set SDK `^3.13.7`, name `eklavya_app`, and add dependencies:
   ```yaml
   dependencies:
     flutter: { sdk: flutter }
     cupertino_icons: ^1.0.8
     flutter_riverpod: ^3.4.3
     dio: ^5.11.1
     go_router: ^18.1.3
     flutter_secure_storage: ^11.2.0
     shared_preferences: ^2.5.6
     json_annotation: ^4.12.0
     cached_network_image: ^4.0.6
     flutter_math_fork: ^0.7.2
     image_picker: ^1.1.2
     razorpay_flutter: ^1.3.7
   dev_dependencies:
     flutter_test: { sdk: flutter }
     integration_test: { sdk: flutter }
     flutter_lints: ^6.0.0
     mocktail: ^1.0.5
     build_runner: ^2.17.1
     json_serializable: ^6.15.2
   ```
3. `analysis_options.yaml` — `include: package:flutter_lints/flutter_lints.yaml` plus project rules: `prefer_single_quotes`, `unawaited_futures: true`, `public_member_api_docs: false`. Document that `flutter analyze` must reach 0 errors (GAP-046).
4. Create the folder skeleton:
   ```
   lib/
   ├── main.dart  app.dart
   ├── core/{config,design_system,network,session,logging,utils}
   ├── router/{routes.dart,app_router.dart}
   └── features/{auth,parent,child,onboarding,dashboard,analytics,schedule,
                  mentor,pyq,custom_test,revision,tools,ai_hub,payment}/...
   test/  integration_test/
   ```
5. Android manifest: `INTERNET` permission; `usesCleartextTraffic=false` with a network-security-config permitting only dev hosts (`10.0.2.2`, `localhost`) in debug.

**Files:** `Android_App/pubspec.yaml`, `Android_App/analysis_options.yaml`, `Android_App/android/app/src/main/AndroidManifest.xml`, folder skeleton.

**Test:**
```bash
cd Android_App && flutter pub get && flutter analyze && flutter build apk --debug
```
**Expected output:** pub get succeeds; analyze reports only generated-code noise (baseline file created at `analysis/flutter_analyze_baseline.txt` — must not grow in later phases); debug APK builds.

---

## Task 1.4 — Environment config

**Subtasks**

1. `lib/core/config/app_config.dart` — `AppConfig.fromEnvironment()`: `EKLAVYA_BASE_URL` (debug default `http://10.0.2.2:8000`), `RAZORPAY_KEY_ID`. In release mode: throw `StateError` if base URL missing/non-HTTPS or Razorpay key missing/demo-valued (mirrors existing GAP-039 hardening).
2. Document dart-defines in `Android_App/README.md` (debug + release examples).

**Test:** unit test `app_config_test.dart` — release validation throws on `http://` URL, accepts `https://api.example.com` with live key.
**Expected output:** Green.

---

## Expected Output of Phase 01

1. `analysis/api-inventory.md`, `analysis/parity-matrix.md`.
2. Clean, analyzable, buildable scaffold with lint baseline and env-config hardening.

## Definition of Done

- [ ] Inventory covers every `endpoints.md` endpoint exactly once.
- [ ] Parity matrix covers every web portal feature with a phase assignment or a `blocked-by-backend` flag.
- [ ] `flutter pub get && flutter analyze && flutter build apk --debug` all succeed; analyze baseline recorded.
