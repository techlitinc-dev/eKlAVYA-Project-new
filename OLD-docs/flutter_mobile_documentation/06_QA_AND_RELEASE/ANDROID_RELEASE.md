# QA-08 — Android Build, Signing, Play Store Release & Rollback Guide

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `QA-08` |
| **Module Name** | Android Release Engineering: Keystore Signing, R8/ProGuard Minification, AAB/APK Builds, 16 KB Page-Size & Manifest Hardening, Play Console Rollout, Data Safety & Rollback |
| **Persona** | **Release Engineering** — Flutter Android application (`ai.eklavya.app`) serving Student, Parent & SuperAdmin |
| **Priority** | **P1** (**no R8/ProGuard minification & CI builds debug APK only** `QA08-GAP-01`; **missing UPI `<queries>`, backup-disable rules & `key_id` passthrough** `QA08-GAP-02`; **`values-night` black native theme, default launcher icons & `applicationId` ≠ `namespace`** `QA08-GAP-03`; **Google Play Billing policy (`GAP-06`), Data Safety & staged-rollout runbook undefined** `QA08-GAP-04`; **backend `rollback.sh` not pinned to immutable retained images** `QA08-GAP-05`) |
| **Dependencies** | `QA-01`–`QA-07`, `ARC-07` (`SERVICE_LAYER.md` — plugin matrix), `ARC-09` (`SECURITY_GUIDELINES.md` §E.1), `SHR-07` (`PAYMENT_INTEGRATION.md` §H.5–§H.6), `SHR-10` (`THEME_AND_DESIGN_SYSTEM.md`); pairs with `QA-09` (`IOS_RELEASE.md`) and `QA-10` (`RELEASE_CHECKLIST.md`) |
| **Current implementation status** | **Partially implemented.** `Android_App/android/app/build.gradle.kts` has release signing via `key.properties` / `EKLAVYA_UPLOAD_*` env vars and **fails fast** if unsigned (`:66-75`); `key.properties.example` and `.gitignore` protect secrets. **However:** R8/ProGuard minification is absent (`ARC09-GAP-01`); `scripts/verify_release.sh:69-70` builds **debug** APK only; `AndroidManifest.xml` lacks UPI `<queries>` and backup rules; `values-night/styles.xml` uses `Theme.Black.NoTitleBar`; default Flutter launcher icons remain; `rollback.sh` rebuilds without immutable image guarantees |
| **Source files analysed** | `Android_App/pubspec.yaml:19`, `Android_App/android/settings.gradle.kts`, `Android_App/android/build.gradle.kts`, `Android_App/android/gradle.properties`, `Android_App/android/gradle/wrapper/gradle-wrapper.properties`, `Android_App/android/key.properties.example`, `Android_App/android/app/build.gradle.kts` (full 85 lines), `Android_App/android/app/src/{main,debug,profile}/AndroidManifest.xml`, `Android_App/android/app/src/main/kotlin/ai/eklavya/eklavya_app/MainActivity.kt`, `Android_App/android/app/src/main/res/{values,values-night}/styles.xml`, `drawable/launch_background.xml`, `mipmap-*/ic_launcher.png`, `Android_App/lib/core/config/app_config.dart`, `Android_App/.gitignore:47-50`, `scripts/{verify_release.sh,deploy_staging.sh,rollback.sh}`, `docker-compose.yml` |

---

## B. Module Purpose & Release Artifacts

- **Why this module exists:** To provide a **repeatable, auditable procedure** for producing a signed, minified, store-compliant Android App Bundle (`.aab`) and APKs (`.apk`), verifying them on real hardware, rolling them out safely on Google Play, and rolling back cleanly if a defect escapes.
- **Application Identity (verified — do not confuse these two values):**

| Property | Value | Source |
|---|---|---|
| **`applicationId` (Play Console & Firebase package name)** | **`ai.eklavya.app`** | `Android_App/android/app/build.gradle.kts:38` |
| **`namespace` / Kotlin package (`MainActivity`)** | `ai.eklavya.eklavya_app` | `build.gradle.kts:28`, `MainActivity.kt:1` |
| **App display label** | `eklavya_app` (target: **`eKLAVYA – Mentor AI`** per store listing) | `main/AndroidManifest.xml:6` |
| **Version name / code** | `1.0.0` / `1` (from `pubspec.yaml:19` `version: 1.0.0+1`) | `build.gradle.kts:41-42` |
| **SDK levels** | `compileSdk` / `targetSdk` = Flutter stable defaults; `minSdk` = Flutter default (verify ≥23 for `flutter_secure_storage` / Razorpay); Java/Kotlin target **17** | `build.gradle.kts:29-35, 39-40, 77-80` |
| **Build toolchain** | Gradle `9.6.0`, AGP `9.1.1`, Kotlin `2.4.0` | `gradle-wrapper.properties:5`, `settings.gradle.kts:22-23` |

- **Artifact types:**
  - **AAB (`app-release.aab`):** **Required** for Google Play uploads (Play generates optimized per-device APKs). Every upload must increment `versionCode` (`+N` in `pubspec.yaml`) monotonically — Play rejects duplicate `versionCode`s.
  - **Universal / per-ABI APK (`--split-per-abi`):** For direct QA, enterprise/sideload testing, and staging verification (`arm64-v8a` for modern phones, `armeabi-v7a` for legacy 32-bit).
  - **Symbols & mapping archive:** Dart `--split-debug-info` output + R8 `mapping.txt` + `native-debug-symbols.zip` must be archived per `versionCode` so Play Console crashes/ANRs are deobfuscated.

---

## C. Existing Android Build & Release Audit (Source-Verified)

### C.1 What Already Works (Preserve)

- **Signing configuration (`build.gradle.kts:9-24, 45-63`):** Reads `android/key.properties` or `EKLAVYA_UPLOAD_STORE_FILE`, `EKLAVYA_UPLOAD_STORE_PASSWORD`, `EKLAVYA_UPLOAD_KEY_ALIAS`, `EKLAVYA_UPLOAD_KEY_PASSWORD` environment variables.
- **Fail-fast unsigned-release guard (`:66-75`):** `assembleRelease`, `bundleRelease`, `packageRelease`, and `signReleaseBundle` throw `GradleException` unless signing is configured or `-PallowDebugSigning=true` is explicitly passed for local smoke builds.
- **Secret hygiene:** `key.properties.example` uses placeholders; `Android_App/.gitignore:47-50` ignores `/android/key.properties`, `*.jks`, `*.keystore`.
- **Cleartext scoping:** `main/AndroidManifest.xml` denies cleartext by default; only `src/debug/res/xml/network_security_config.xml` allows `10.0.2.2`/`localhost`.
- **Backend/Web health-gated deploy (`scripts/deploy_staging.sh`):** Requires `ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION` for production (`:21-24`) and rolls back if `/ready` fails within 60s (`:47-62`).

### C.2 Confirmed Android Release Gaps

1. **`QA08-GAP-01` (P1 — No R8/ProGuard minification & CI tests debug APK only):**
   - **Evidence:** `build.gradle.kts:56-63` has no `isMinifyEnabled`/`isShrinkResources`/`proguardFiles` (`ARC09-GAP-01`); `scripts/verify_release.sh:69-70` runs `flutter build apk --debug` — release-only R8/reflection crashes (Razorpay, `json_serializable`, secure storage) would reach testers/users undetected.
2. **`QA08-GAP-02` (P1 — Missing UPI `<queries>`, backup-disable rules & backend `key_id` passthrough):**
   - **Evidence:** `main/AndroidManifest.xml` lacks `upi://` `<queries>` (`SHR07-GAP-04`) and `android:allowBackup="false"`/`dataExtractionRules` (`ARC09-GAP-04`); `AppConfig.fromEnvironment` (`app_config.dart:52-74`) requires `--dart-define=RAZORPAY_KEY_ID` in release while `PaymentOrderDto` drops backend `key_id` (`STU18-GAP-02`).
3. **`QA08-GAP-03` (P1/P2 — Black native theme in system dark mode, default launcher icons & undocumented ID mismatch):**
   - **Evidence:** `res/values-night/styles.xml:4, 15` uses `@android:style/Theme.Black.NoTitleBar` (black native window/splash behind Light Lavender UI when OS dark mode is on — violates `SHR-10` "no black backgrounds"); `mipmap-*/ic_launcher.png` are default Flutter icons; `launch_background.xml` is plain white with no eKLAVYA branding; `applicationId` (`ai.eklavya.app`) ≠ `namespace` (`ai.eklavya.eklavya_app`).
4. **`QA08-GAP-04` (P1 — Play Store policy, Data Safety, 16 KB page-size & staged-rollout/rollback runbook missing):**
   - **Evidence:** Google Play Billing policy (`GAP-06`) for digital subscriptions via Razorpay is unresolved (`SHR-07` §H.6); no Data Safety / minors' privacy / account-deletion disclosure checklist; no Android 15 **16 KB memory page-size** native `.so` verification (`razorpay_flutter`, `flutter_secure_storage`); no Play Console staged-rollout halt/rollback procedure.
5. **`QA08-GAP-05` (P1 — Backend `rollback.sh` does not guarantee immutable previous images):**
   - **Evidence:** `deploy_staging.sh:44` runs `docker compose pull ... || true` (ignores registry miss) then `up -d --build` (`:45`); `rollback.sh:33` runs `docker compose up -d backend frontend` **without `--no-build`** — if `eklavya-backend:<PREV_VERSION>` was pruned locally and not in a registry, rollback rebuilds from the **current (broken) source tree** instead of the prior release.

---

## D. Pre-Release Prerequisites & Build Hardening

### D.1 Keystore Generation & Secret Storage (One-Time Setup)

1. **Generate the upload keystore** (run once on a secure machine; store the `.jks` and passwords in the team password manager + CI secret store — **never** in git):
   ```bash
   keytool -genkeypair -v \
     -keystore eklavya-upload.jks \
     -alias eklavya-upload \
     -keyalg RSA -keysize 4096 -validity 10000 \
     -dname "CN=eKLAVYA Mentor AI, OU=Engineering, O=eKLAVYA, C=IN"
   ```
2. **Configure locally (gitignored):** Copy `Android_App/android/key.properties.example` → `Android_App/android/key.properties` with absolute `storeFile` path and real credentials.
3. **Configure CI (GitHub Actions Secrets):** Base64-encode the `.jks` into `EKLAVYA_UPLOAD_KEYSTORE_B64` and set `EKLAVYA_UPLOAD_STORE_PASSWORD`, `EKLAVYA_UPLOAD_KEY_ALIAS`, `EKLAVYA_UPLOAD_KEY_PASSWORD`; decode to a temp file with `chmod 600` during the release job and delete in `if: always()` cleanup.
4. **Enroll in Play App Signing:** Let Google Play manage the **app signing key**; keep `eklavya-upload.jks` as the **upload key** (resettable via Play Console support if lost, unlike a self-managed app signing key). Record the **upload key SHA-1 / SHA-256 fingerprints** (`keytool -list -v -keystore eklavya-upload.jks -alias eklavya-upload`) for Firebase (`google-services.json` if plugins approved) and Android App Links (`assetlinks.json`).

### D.2 Required Code & Manifest Hardening Before Building (`QA08-GAP-01`–`03`)

| Area | Required Change | File |
|---|---|---|
| **R8 & resource shrinking** | Set `isMinifyEnabled = true`, `isShrinkResources = true`, `proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")` in `buildTypes.release`; keep `com.razorpay.**`, `io.flutter.plugins.**`, `com.it_nomads.**` (secure storage), and test release checkout/storage | `android/app/build.gradle.kts`, `android/app/proguard-rules.pro` |
| **Backup & device transfer** | `android:allowBackup="false"`, `android:fullBackupContent="false"`, `android:dataExtractionRules="@xml/data_extraction_rules"` (disable cloud & D2D transfer) | `main/AndroidManifest.xml`, `res/xml/data_extraction_rules.xml` |
| **UPI discovery (Android 11+)** | Add `<queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="upi"/></intent></queries>` alongside existing `PROCESS_TEXT` query | `main/AndroidManifest.xml` |
| **Screen security** | `FLAG_SECURE` on SuperAdmin login, OTP/reset & child-credential screens via `MainActivity` method channel (owner decision on exam runner — `ARC-09` §K) | `MainActivity.kt` |
| **Light Lavender native chrome (`SHR-10`)** | Change `values-night/styles.xml` `LaunchTheme` & `NormalTheme` parent to `@android:style/Theme.Light.NoTitleBar` (or `Theme.Material.Light.NoActionBar`) with `#F8F5FF` window background — **never** `Theme.Black`; brand `launch_background.xml` with `#F8F5FF` + centered eKLAVYA mark; generate branded **adaptive icons** (`mipmap-anydpi-v26/ic_launcher.xml` + foreground/background `#F8F5FF`/`#6D45C6`) | `res/values-night/styles.xml`, `drawable*/launch_background.xml`, `mipmap-*` |
| **Display name & orientation** | Set `android:label="eKLAVYA"`; keep rotation unlocked (`ARC-08` §G.1) | `main/AndroidManifest.xml` |
| **Razorpay `key_id` (`STU18-GAP-02`)** | Pass `OrderResponse.key_id` from backend into `RazorpayGateway.checkout`; remove mandatory `--dart-define=RAZORPAY_KEY_ID` once backend-driven (`SHR03-GAP-05`) | `payment_dtos.dart`, `payment_controller.dart`, `app_config.dart` |
| **16 KB native page-size (Android 15+)** | Verify all bundled `.so` libraries (`libflutter.so`, `libapp.so`, Razorpay/secure-storage native libs) are **16 KB ELF-aligned** and packaged uncompressed/aligned in the AAB (`bundletool` / APK Analyzer); upgrade any plugin shipping 4 KB-only `.so` | `pubspec.lock`, release AAB |

---

## E. Step-by-Step Build, Signing & Verification Commands

> **Environment rule:** Staging builds use `https://staging-api.eklavya...` + `rzp_test_*`; production builds use `https://api.eklavya...` + `rzp_live_*`. `AppConfig` (`app_config.dart:58-74`) rejects mismatched environments (`GAP-039`).

### E.1 Staging Release Candidate (Signed R8 Build Against Staging + `rzp_test_*`)

```bash
cd Android_App
flutter clean
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test --coverage

# 1. Build signed, minified App Bundle for Play Internal Testing (staging backend)
flutter build appbundle --release \
  --build-name=1.0.0 --build-number=42 \
  --dart-define=EKLAVYA_BASE_URL=https://staging-api.eklavya.example \
  --split-debug-info=../artifacts/android/symbols/1.0.0+42

# 2. Build signed per-ABI APKs for direct physical-device QA
flutter build apk --release --split-per-abi \
  --build-name=1.0.0 --build-number=42 \
  --dart-define=EKLAVYA_BASE_URL=https://staging-api.eklavya.example \
  --split-debug-info=../artifacts/android/symbols/1.0.0+42
```

> **Note:** Remove `--dart-define=RAZORPAY_KEY_ID` once `STU18-GAP-02` (`key_id` from `/create-order`) is implemented; until then, pass the matching public `rzp_test_*` key (never the secret).

### E.2 Production Build (After `GAP-06` Store-Billing Decision & `QA-10` Sign-Off)

```bash
flutter build appbundle --release \
  --build-name=1.0.0 --build-number=43 \
  --dart-define=EKLAVYA_BASE_URL=https://api.eklavya.example \
  --split-debug-info=../artifacts/android/symbols/1.0.0+43
```

### E.3 Artifact Verification (Mandatory Before Upload)

```bash
# Verify APK signature & certificate fingerprint matches upload key
apksigner verify --verbose --print-certs \
  build/app/outputs/flutter-apk/app-arm64-v8a-release.apk

# Inspect permissions, applicationId, versionCode, backup flag & native libs
apkanalyzer manifest application-id build/app/outputs/bundle/release/app-release.aab
apkanalyzer manifest permissions build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
apkanalyzer files list build/app/outputs/flutter-apk/app-arm64-v8a-release.apk | grep -E '\.so$'

# Generate universal APK set from AAB locally to smoke-test Play delivery
bundletool build-apks \
  --bundle=build/app/outputs/bundle/release/app-release.aab \
  --output=../artifacts/android/1.0.0+42.apks \
  --ks=/absolute/path/to/eklavya-upload.jks --ks-alias=eklavya-upload
bundletool install-apks --apks=../artifacts/android/1.0.0+42.apks --device-id=<adb_serial>

# Secret scan on built artifacts (ARC09-T01)
! strings build/app/outputs/flutter-apk/app-arm64-v8a-release.apk | grep -E 'BEGIN PRIVATE KEY|rzp_(test|live)_.*secret|GOOGLE_API_KEY='
```

Archive into `artifacts/android/1.0.0+42/`: `app-release.aab`, `SHA256SUMS`, `mapping.txt` (`build/app/outputs/mapping/release/mapping.txt`), Dart symbols, and `native-debug-symbols.zip` (via Play Console / `bundletool`).

---

## F. Play Console Release, Data Safety & Store Compliance Checklist

### F.1 Google Play Policy Gates (`QA08-GAP-04`)

- [ ] **Payments policy (`GAP-06` — BLOCKER before public Production rollout):** Google Play requires **Google Play Billing** for in-app digital subscriptions (Premium plans) distributed via Play, unless an applicable alternative-billing/user-choice program is approved for the region. Decide with the owner before Production submission: (a) integrate Play Billing for Play-distributed builds (`SHR-07` §H.6), (b) distribute via web/enterprise channels where permitted, or (c) enroll in an eligible Play alternative-billing program. **Never** hide or misrepresent the payment flow in the review build.
- [ ] **App Access (reviewer login):** Provide Play reviewers working **test Student, Parent, and SuperAdmin credentials** in Play Console → App Access (backed by an isolated review account on the backend — never a hardcoded backdoor in the app, `ADM01-GAP-06`).
- [ ] **Data Safety form (minors' academic PII):** Declare collected data types (name, email, phone, username, academic profile, test answers/scores, AI chat prompts, photos uploaded for OCR — processed ephemerally unless saved), purpose (app functionality, personalization, account management), **encryption in transit (TLS) & at rest (Keystore/Firestore)**, whether data is shared with processors (Google Gemini, Firebase, Razorpay, SMTP — service processors, not sold), and **account/data deletion request mechanism** (`PAR04-GAP-04` cascade + public deletion URL if required by Play).
- [ ] **Target audience & content:** Education app; complete IARC content rating questionnaire accurately (user-generated AI chat moderated via SOUL/safety filters); declare Families/Children policy compliance if targeting under-13 users (parent-managed child accounts).
- [ ] **Privacy policy & store listing:** Valid HTTPS privacy policy URL in-app (`Help & Support`, `PAR-16`) and in Play Console; accurate screenshots (Light Lavender phone + 7"/10" tablet), feature graphic, and description preserving display names (`Diagnostic Tests`, `My Test Results & Analytics`, `Weekly Report & Daily Parent Briefings`).
- [ ] **Permissions declaration:** Only `INTERNET` and `CAMERA` (no sensitive restricted permissions requiring Play declaration forms).
- [ ] **16 KB page-size compatibility:** Confirm Play Console pre-launch report shows **0** 16 KB alignment errors on Android 15 (`QA08` §D.2).

### F.2 Staged Rollout Plan (Internal → Production)

| Stage | Audience | Duration / Exit Criteria |
|---|---|---|
| **1. Internal Testing** | QA + developers (≤100 testers) via Play Internal App Sharing / Internal track | Full `STU-24`/`PAR-20`/`ADM-22` smoke on Play-delivered split APKs; 0 P0/P1 defects |
| **2. Closed Testing (Alpha)** | Pilot parents/teachers/students | ≥48h soak; crash-free users ≥99.5%; ANR rate <0.47% (Play Android vitals threshold); Razorpay test/live ₹1 verification reconciled |
| **3. Production Staged Rollout** | **5% → 25% → 50% → 100%** over ≥48–72h | Monitor Play Android vitals, backend `/ready`, `5xx` rate (<0.1%), payment webhook success rate, and Gemini `503` rate at each step; pause rollout immediately if any threshold breaches |

---

## G. Post-Release Smoke & Rollback Runbook

### G.1 15-Minute Post-Deploy Smoke Matrix (Run on Play-Delivered Build)

1. **Install & cold start:** Install from Play track on a fresh device + upgrade over previous `versionCode` → verify existing Parent/Student sessions migrate without logout (`SHR-01` §H.1) and Light Lavender splash shows (even with OS dark mode on).
2. **All 3 roles:** Login Student → Dashboard & Mentor SSE → logout → Login Parent → child switch + `Weekly Report & Daily Parent Briefings` → logout → Login SuperAdmin → Dashboard & Users search → logout (`Role.superadmin` routes to `/superadmin`, never Parent).
3. **Exam lifecycle:** Start diagnostic → lock screen 2 min → unlock (exact wall-clock remaining `ARC07-T01`) → submit → analytics report loads.
4. **Payments:** Open Subscription & Plans → verify catalog/status/history load → run Razorpay **test** payment on staging (or owner-approved live ₹1 verification + immediate refund on production) → Premium activates after server verify; kill app mid-verify → Reconcile activates without re-pay.
5. **Security & privacy:** Confirm `FLAG_SECURE` blocks screenshots on credential screens; copied password auto-clears in 60s; `adb backup` / device transfer excludes app data; **0** crash/ANR in Play Console pre-launch & post-launch reports.

### G.2 Rollback Procedure

- **Android app (Play Console):** You **cannot** decrement `versionCode` or re-upload an old AAB. To roll back a bad release:
  1. **Halt staged rollout immediately** in Play Console (limits further exposure).
  2. Promote the **last known-good AAB** (with a **new, higher `versionCode`** rebuilt from the reverted git tag) to 100% / Internal→Production, or use Play Console's **"Revert to previous release"** (where available for managed publishing).
  3. Archive the incident build's `mapping.txt` + symbols for crash diagnosis before rebuilding.
- **Backend / Web (`QA08-GAP-05`):**
  1. **Harden `scripts/rollback.sh:33`:** Retain immutable release images in a container registry tagged by git SHA (`eklavya-backend:<sha>`, `eklavya-frontend:<sha>`); remove `|| true` on `pull` in `deploy_staging.sh:44` for production; run rollback with `docker compose up -d --no-build backend frontend` after verifying `docker image inspect` / registry digest exists.
  2. Run `./scripts/rollback.sh --target staging --to <previous_git_sha>` (and for production with `ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION`), then verify `/ready` and run §G.1 steps 2–4.
- **Mobile backward-compatibility rule:** Backend changes must remain compatible with the **previous N−1 mobile app version** for at least 2 weeks after rollout (additive API changes only, `QA-05` §F.3), since users update on different schedules.

---

## H. Flutter & CI Implementation Specification (No Code at This Stage)

1. **Add `.github/workflows/android-release.yml`:**
   - Trigger: signed release tag `v*.*.*+*` or manual `workflow_dispatch` (staging vs. production environment).
   - Steps: checkout → setup JDK 17 → `subosito/flutter-action` (pinned version, `QA-01` §K) → decode `EKLAVYA_UPLOAD_KEYSTORE_B64` to temp file (`chmod 600`) → `flutter pub get` + `build_runner` → `flutter analyze` + `flutter test` → `flutter build appbundle --release` + `flutter build apk --release --split-per-abi` with `EKLAVYA_BASE_URL` → `apksigner verify` + secret scan (`ARC09-T01`) + 16 KB `.so` alignment check → upload AAB, APKs, `mapping.txt`, and symbols to GitHub Release / `artifacts/` → delete temp keystore in `if: always()`.
2. **Update `scripts/verify_release.sh`:** Add an opt-in `BUILD_RELEASE_AAB=1` mode that runs a signed (or `-PallowDebugSigning=true` local smoke) minified `appbundle --release` build so R8 issues are caught before tag day (`QA08-GAP-01`).
3. **Apply §D.2 manifest/Gradle/resource hardening:** R8 + `proguard-rules.pro`, backup rules, UPI `<queries>`, `FLAG_SECURE` channel in `MainActivity.kt`, `values-night` Light theme fix, branded splash & adaptive icons, `android:label="eKLAVYA"`.
4. **Harden `scripts/deploy_staging.sh` & `scripts/rollback.sh` (`QA08-GAP-05`):** Require successful registry pull of immutable SHA tags in production; add `--no-build` + pre-flight image-existence check to `rollback.sh`.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Apply Android build, manifest & theme hardening (`QA08-GAP-01`–`03`):** Enable R8/shrinkResources + ProGuard rules; add backup rules, UPI `<queries>`, `FLAG_SECURE` channel; fix `values-night` black theme; add branded splash & adaptive icons; set label `eKLAVYA`; pass backend `key_id` (`STU18-GAP-02`) | Signed release build is minified, Light Lavender on cold start in both OS themes, backup-safe, and UPI-ready | `SHR-07` Step 5; `ARC-09` Step 4 |
| 2 | **Generate upload keystore & configure secrets (`§D.1`):** Create 4096-bit RSA upload key; store in password manager + GitHub Secrets; enroll in Play App Signing; register `ai.eklavya.app` in Play Console | Reproducible signed builds locally & in CI; secrets never in git | Owner Play Console & secret-manager access |
| 3 | **Resolve Google Play Billing & store compliance (`QA08-GAP-04`):** Decide `GAP-06` (Play Billing vs. alternative billing vs. non-Play distribution); implement chosen path; prepare Data Safety, privacy policy, reviewer test accounts, and store listing | Zero policy-rejection blockers for Production submission | **Owner decision (`GAP-06`)**; `SHR-07` Step 6 |
| 4 | **Create CI release workflow & R8 smoke gate (`QA08-GAP-01`):** Add `.github/workflows/android-release.yml` + `BUILD_RELEASE_AAB=1` in `verify_release.sh`; verify 16 KB `.so` alignment | Every release tag produces a verified signed AAB + APKs + symbols automatically | Steps 1–2 |
| 5 | **Harden backend deploy/rollback immutability (`QA08-GAP-05`):** Use registry-backed SHA image tags; remove `|| true` on prod pull; add `--no-build` + image check to `rollback.sh` | Rollback restores the exact previous container image even after local prune | `QA-10` dependency |
| 6 | **Execute staged rollout & post-release smoke (§F.2, §G):** Internal → Closed (≥48h) → 5%/25%/50%/100% with Android vitals monitoring; run §G.1 smoke on Play-delivered build | Evidence-backed release sign-off in `06_QA_AND_RELEASE/RELEASE_CHECKLIST.md` | Steps 1–5 |

---

## J. Android Release Acceptance Criteria

| ID | Scenario | Pass Criteria |
|---|---|---|
| `QA08-T01` | Unsigned release guard (`build.gradle.kts:66-75`) | `./gradlew bundleRelease` without signing fails fast; `-PallowDebugSigning=true` works only for local smoke |
| `QA08-T02` | Signed minified AAB & APK verification (`QA08-GAP-01`) | `apksigner verify` matches upload-key SHA-256; `isMinifyEnabled=true`; `mapping.txt` + symbols archived per `versionCode` |
| `QA08-T03` | R8 runtime smoke on physical device (`QA08-GAP-01`) | Minified release build passes login (all 3 roles), `json_serializable` DTO parsing, Razorpay test checkout, secure storage, and SSE with zero reflection crashes |
| `QA08-T04` | Environment & secret hygiene (`GAP-039`, `ARC09-T01`) | Staging build pairs HTTPS staging host + `rzp_test_*`; prod pairs HTTPS prod + `rzp_live_*`; artifact string scan finds 0 secrets/keys |
| `QA08-T05` | Native chrome & rotation (`QA08-GAP-03`, `ARC-08`) | Cold start in OS Light **and** Dark mode shows `#F8F5FF` splash (never black); branded adaptive icon; phone/tablet rotation preserves state |
| `QA08-T06` | UPI discovery & Razorpay `key_id` (`QA08-GAP-02`) | Android 11–15 release build discovers installed UPI apps via `<queries>` and opens checkout using backend `key_id` without mandatory dart-define |
| `QA08-T07` | Backup, screen-capture & 16 KB page-size (`ARC09-GAP-04`) | `allowBackup=false` verified; `FLAG_SECURE` active on credential/admin screens; Play pre-launch report shows 0 16 KB alignment errors |
| `QA08-T08` | Clean CI release workflow (`QA08-GAP-01`) | Fresh `ubuntu-latest` runner builds signed AAB/APKs from tag with temp-keystore cleanup and zero committed secrets |
| `QA08-T09` | Play Console policy readiness (`QA08-GAP-04`) | `GAP-06` billing path resolved; Data Safety, privacy policy, IARC rating, reviewer accounts, and store listing complete & accurate |
| `QA08-T10` | Upgrade & session migration (`SHR-01` §H.1) | Installing new `versionCode` over previous release preserves Parent/Student sessions and namespaced drafts |
| `QA08-T11` | Post-release smoke (§G.1) | 100% of the 15-minute Play-delivered smoke matrix passes; Android vitals crash-free ≥99.5% & ANR <0.47% |
| `QA08-T12` | App & backend rollback drills (`§G.2`, `QA08-GAP-05`) | Halt-rollout + higher-`versionCode` revert rehearsed; backend `rollback.sh --no-build` restores exact prior image digest after local image prune |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`QA08-GAP-01` (P1 — No R8/ProGuard minification/shrinking & CI builds debug APK only):**
   - **Evidence:** `build.gradle.kts:56-63` (0 `isMinifyEnabled`/`proguardFiles`); `scripts/verify_release.sh:69-70` (`flutter build apk --debug`).
   - **Required fix:** Steps 1 & 4.

2. **`QA08-GAP-02` (P1 — Missing UPI `<queries>`, backup-disable rules & backend `key_id` passthrough):**
   - **Evidence:** `main/AndroidManifest.xml:1-48`; `app_config.dart:52-57`; `payment_dtos.dart:59-81` (`STU18-GAP-02`, `SHR07-GAP-04`, `ARC09-GAP-04`).
   - **Required fix:** Step 1.

3. **`QA08-GAP-03` (P1/P2 — `values-night/styles.xml` uses `Theme.Black.NoTitleBar`, default Flutter icons, plain white splash & undocumented `applicationId` ≠ `namespace`):**
   - **Evidence:** `res/values-night/styles.xml:4, 15`; `mipmap-*/ic_launcher.png`; `drawable/launch_background.xml`; `build.gradle.kts:28, 38`.
   - **Required fix:** Step 1.

4. **`QA08-GAP-04` (P1 — Play Billing policy (`GAP-06`), Data Safety/minors' disclosures, 16 KB page-size check & staged-rollout/rollback runbook undefined):**
   - **Evidence:** `SHR-07` §H.6 (`GAP-06`); no `fastlane/` or Play release workflow in `.github/workflows/`.
   - **Required fix:** Steps 3 & 6.

5. **`QA08-GAP-05` (P1 — Backend `rollback.sh` lacks immutable image guarantees):**
   - **Evidence:** `scripts/deploy_staging.sh:44-45` (`pull ... || true`, `--build`) and `scripts/rollback.sh:33` (`up -d` without `--no-build`); `docker-compose.yml:8, 41`.
   - **Required fix:** Step 5.

### Owner Decisions & Recommendations (Not Confirmed Bugs)

- **Owner decisions required:**
  1. **Google Play Billing strategy (`GAP-06`)** before public Play Store Production rollout (mandatory policy gate).
  2. Play Console developer account ownership, final app display name (`eKLAVYA` vs. `eKLAVYA – Mentor AI`), and public privacy-policy / account-deletion URLs.
  3. `FLAG_SECURE` on CBT exam runner (`ARC-09` §K).
- **Recommendation:** Keep upload keystore backup in two offline/encrypted locations and enroll in **Play App Signing** immediately upon creating the Play Console app so a lost upload key can be reset without losing the app listing.
- **Recommendation:** Use **Flutter build flavors** (`staging` / `production`) in a follow-up if flavor-specific `applicationId` suffixes (`.staging`) are desired for side-by-side installs; document that adding a suffix requires registering a separate Firebase Android app.
