# PHASE 15 — Testing, Integration & Release Sign-off

**Workstream:** Task 2 — Android Application (Flutter)
**Goal:** Prove the app end-to-end: full unit/widget suite finishing green, integration flows on a real backend, release build with production config, and a documented sign-off covering parity, design fidelity, and known-issue honesty.
**Prerequisites:** Phases 01–14.
**Estimated effort:** 2–3 days.

---

## Task 15.1 — Full automated gates

**Subtasks**

1. Static + unit + widget:
   ```bash
   cd Android_App
   flutter pub get
   flutter analyze                        # 0 errors; infos ≤ approved baseline
   flutter test --concurrency=4           # must COMPLETE (no stall/timeout — GAP-034)
   ```
2. If any test hangs: isolate with `--plain-name`, fix the underlying async leak (common causes: un-disposed Timer/StreamSubscription, pending Dio call without cancel, `pump` without settle). The 2 historical timeouts must not recur.
3. Coverage snapshot: `flutter test --coverage` → `genhtml` report; record line coverage per feature in the sign-off (no fixed threshold, but every feature has ≥ controller+page tests).

**Expected output:** analyze clean-baseline; tests finish with 0 failures; coverage report archived in `artifacts/qa/flutter-coverage/`.

---

## Task 15.2 — Integration tests (mocked backend + real backend)

**Subtasks**

1. **Mocked journey suite** (`integration_test/app_flow_test.dart`, extend existing files): cold start → welcome → parent register → verify (dev code path) → create child → child login → dashboard → diagnostic start → answer 5 questions → submit → processing → results → PYQ practice (1 question, wrong answer → error notebook) → flashcard mastery → logout both roles. All with a mock HTTP adapter — asserts the full navigation + state chain.
2. **Real-backend suite** (`integration_test/real_backend_flow_test.dart`, runs only with `EKLAVYA_BASE_URL` pointing at a disposable backend):
   - parent register/login against `./run.sh backend`;
   - diagnostic list → start → submit with the **offline queue**: enable airplane mode mid-test → submit → assert pending state → reconnect → assert exactly-once submission (server attempt count == 1);
   - Razorpay **test-mode** checkout with the backend's Razorpay test keys.
3. Run mocked suite in CI on every commit; real-backend suite nightly.

**Expected output:** Both suites green; offline exactly-once verified against the server.

---

## Task 15.3 — Device verification matrix

**Subtasks**

1. Physical device or emulator matrix: Android 10/12/14, screens 5.0"–6.8" (incl. one low-RAM device).
2. Per device: cold start time (budget 3 s), CBT restore after process death (kill app mid-test → reopen → resume with palette/time intact), offline submit, rotation in CBT, dark-room legibility (brightness 30%).
3. Record results + screenshots in `artifacts/qa/android-matrix.md`.

**Expected output:** All devices pass the five checks; deviations documented.

---

## Task 15.4 — Release build

**Subtasks**

1. Build with production defines:
   ```bash
   flutter build apk --release \
     --dart-define=EKLAVYA_BASE_URL=https://<prod-api-host> \
     --dart-define=RAZORPAY_KEY_ID=rzp_live_<...>
   ```
2. Negative tests: release build **refuses** to boot with `http://` base URL or a demo Razorpay key (`AppConfig` throws; assert via a widget test with overridden defines).
3. Sign the release (project keystore; `key.properties` git-ignored); verify `flutter build appbundle --release` also succeeds for Play.

**Expected output:** APK + AAB produced; negative-config tests green.

---

## Task 15.5 — Design-fidelity & parity sign-off

**Subtasks**

1. **Design diff:** side-by-side screenshots (web vs app) for: welcome, parent login, parent dashboard, child dashboard, CBT runner, mentor chat, PYQ workspace, results, billing. Checklist: canvas gradient, glass surfaces, token colors, typography scale, radius/shadow values. Attach to `TASK-2-ANDROID-APP/SIGNOFF.md`.
2. **Parity matrix closure:** every Phase-01 parity row is `implemented` or `blocked-by-backend` with the GAP reference — 0 uncovered.
3. **Known-issue honesty list:** anything backend-blocked (e.g., parent assignment creation GAP-015, student credential reset F009, notification delivery GAP-051) is listed in-app on the relevant screens and in SIGNOFF — never silently faked.

**Expected output:** SIGNOFF.md complete with design attachments and parity table.

---

## Task 15.6 — Documentation & handover

**Subtasks**

1. Update `Android_App/README.md`: architecture recap, all run/test/build commands, dart-defines, feature map with routes, known-issue list.
2. Update repo `AGENTS.md`-style guidance if present, noting the new canonical doc set (`documentation-tushar/`) for this workstream.

**Expected output:** README accurate; handover complete.

---

## Expected Output of Phase 15

1. All gates green: analyze, full test suite (completes), integration suites, release build.
2. Device matrix + design-fidelity evidence archived.
3. `TASK-2-ANDROID-APP/SIGNOFF.md` published.

## Definition of Done (whole Task 2)

- [ ] Every phase Definition-of-Done in Phases 01–14 checked.
- [ ] `flutter test` completes with 0 failures; the historical stall is gone.
- [ ] Release APK/AAB built with production config and negative-config guards.
- [ ] Feature-parity matrix 100% implemented or honestly blocked.
- [ ] Design diff shows token-level fidelity to the web's Light Lavender system.
