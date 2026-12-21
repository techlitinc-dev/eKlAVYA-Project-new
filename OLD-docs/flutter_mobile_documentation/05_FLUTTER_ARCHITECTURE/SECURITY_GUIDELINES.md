# ARC-09 — Flutter & Platform Security Guidelines

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-09` |
| **Module Name** | Canonical Security Guidelines: Mobile Hardening, TLS & Headers, Web CSP, Build/Supply-Chain Security, OWASP MASVS/API Top 10 & PR Security Gate |
| **Persona** | **Security / Architecture (Shared)** — Student (minors' academic PII — DPDP), Parent, SuperAdmin, FastAPI, React Web, Flutter Android/iOS |
| **Priority** | **P0** (**P0 cross-refs:** Docker bakes Firebase Admin key `SHR02-GAP-01`, fail-open `ENVIRONMENT` `ADM16-GAP-01`, Python 3.12 startup crash `PAR15-GAP-01`, cross-account payment failure mutation `STU18-GAP-05`; **P1/P2 mobile/web gaps:** no Android R8/ProGuard minification `ARC09-GAP-01`, missing HTTP security headers & always-on `/api/docs` `ARC09-GAP-02`, no Web CSP + inline script + CDN assets without SRI `ARC09-GAP-03`, Android backup/screenshot exposure `ARC09-GAP-04`, plaintext password clipboard `ARC07-GAP-02`) |
| **Dependencies** | All Phase 5 modules (`SHR-01`–`SHR-11`, `ARC-01`–`ARC-08`); feeds Phase 6 `../06_QA_AND_RELEASE/ROLE_BASED_ACCESS_TESTING.md`, `ANDROID_RELEASE.md`, `IOS_RELEASE.md`, `RELEASE_CHECKLIST.md` |
| **Current implementation status** | **Partially implemented.** Strong server-side foundations exist: HS256 JWT + Firestore revocation (`SHR-01`), `authorize_student_target` BOLA checks, default-deny `firestore.rules` (`SHR-02`), `_get_jwt_secret` prod strength validation, DOMPurify on Web, `FlutterSecureStorage`, `LogSanitizer`, debug-scoped cleartext config (`10.0.2.2`/`localhost` only), and release-signing guard (`build.gradle.kts:66-75`). **Missing:** R8/ProGuard release minification, HTTP security headers, Web CSP, production docs-endpoint lockdown, Android backup/clipboard/screenshot hardening, and several P0/P1 backend fixes tracked in `ADM-21` Wave 0 |
| **Source files analysed** | `Android_App/android/app/build.gradle.kts`, `Android_App/android/app/src/{main,debug,profile}/AndroidManifest.xml`, `Android_App/android/app/src/debug/res/xml/network_security_config.xml`, `Android_App/android/settings.gradle.kts`, `Android_App/ios/Runner/Info.plist`, `Android_App/lib/core/session/{secure_session_storage,session_providers}.dart`, `Android_App/lib/core/network/{dio_provider,auth_interceptor}.dart`, `Android_App/lib/core/logging/log_sanitizer.dart`, `Android_App/.gitignore`, `.gitignore`, `Frontend_Website/index.html`, `Frontend_Website/package.json`, `Backend/main.py:165-260`, `Backend/core/{config,security,errors}.py`, `Backend/middleware/{testing_auth,auth_middleware,rate_limiter}.py`, `Backend/utils/firebase_config.py`, `Backend/.dockerignore`, `Backend/Dockerfile`, `firestore.rules` |

---

## B. Module Purpose & Security Principles

- **Why this module exists:** eKLAVYA processes **minors' academic profiles, test answers, parent-child relationships, payment transactions, and admin governance controls**. This document defines the **mandatory security baseline** for every Flutter, Web, and FastAPI change — aligned with **OWASP MASVS** (mobile), **OWASP API Security Top 10**, and India's **DPDP Act** data-minimization principles.
- **Six non-negotiable principles:**
  1. **Zero trust in the client:** Flutter and Web are untrusted environments. Role, ownership (`parent_id`/`child_id`), Premium entitlements, prices, scores, and answer keys are **always** enforced/verified on FastAPI.
  2. **Backend-mediated data access:** Clients never connect directly to Firestore (`firestore.rules: allow read, write: if false`, `SHR-02`) and never hold service-account keys, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `GOOGLE_API_KEY`, or `JWT_SECRET`.
  3. **Defense in depth:** TLS 1.2+ in transit + encrypted Keystore/Keychain at rest + sanitized logs + clipboard auto-clear + minimal permissions + hardened release builds.
  4. **Fail closed, never open:** Missing secrets, unreachable revocation store, or unconfigured providers must return `401`/`403`/`503` — never fall back to demo identities or in-memory storage in production (`ADM16-GAP-01`, `SHR02-GAP-02`).
  5. **Data minimization (minors' PII):** Collect and retain only what a feature needs; keep question OCR images ephemeral (`SHR-08`); strip answer keys from student payloads (`STU-09`, `ARC-05`).
  6. **Auditability without leakage:** Security incidents and admin mutations emit durable `audit_events` (`ADM17-GAP-01`/`02`) and carry `X-Request-Id` — without logging tokens, OTPs, signatures, or answers.

---

## C. Existing Security Posture (Source-Verified)

### C.1 Controls Already Present (Preserve & Build On)

| Control | Verified Evidence |
|---|---|
| **Verified JWT + revocation (fail-closed)** | `middleware/testing_auth.py:62-119` verifies HS256 signature, `exp`, `type=access`, and calls `assert_token_not_revoked` (`auth_middleware.py:113-139`) which fails closed on Firestore errors or `revoked=True` |
| **Production JWT secret strength check** | `token_service.py:43-91` rejects missing, placeholder, or `<32`-char secrets when `ENVIRONMENT=production` |
| **BOLA / family-ownership helpers** | `testing_auth.py:145-183` `authorize_student_target` (self, linked parent, admin); `_resolve_payer_scope` (`payment_router.py:82-101`) self-only billing |
| **Default-deny Firestore rules** | `firestore.rules:13-15` `allow read, write: if false` — Admin SDK only |
| **Encrypted on-device credentials** | `FlutterSecureStorage` (`session_providers.dart:10-14`) with Keystore/Keychain; `SharedPreferences` holds only `active_role` (`secure_session_storage.dart`) |
| **Debug-only cleartext & HTTP logging** | `debug/res/xml/network_security_config.xml:3-7` permits cleartext **only** to `10.0.2.2`, `localhost`, `127.0.0.1`; `main/AndroidManifest.xml` has no cleartext flag (Android 9+ default denies); `dio_provider.dart:26-29, 60-63` registers sanitizing logger only in `kDebugMode` |
| **Release-signing guard & keystore ignore** | `build.gradle.kts:66-75` fails release builds without `key.properties`/`EKLAVYA_UPLOAD_*`; `.gitignore` + `Android_App/.gitignore:47-50` ignore `.env*`, `*.jks`, `*.keystore`, `key.properties`, `firebase-credentials.json`, `in_memory_store.json` |
| **Web XSS sanitization & iframe/script isolation** | `dompurify` used for HTML math/content; Razorpay Checkout loads from official `https://checkout.razorpay.com/v1/checkout.js` (`lib/razorpay.ts:1`) |
| **Log & diagnostic redaction** | `LogSanitizer` (`log_sanitizer.dart`), sanitizing Dio logger (`dio_provider.dart:70-98`), `ObservabilityMiddleware` redacted access logs (`Dockerfile:28-30`) |

### C.2 Confirmed Security Gaps (This Audit)

1. **`ARC09-GAP-01` (P1/P2 — Android release builds have no R8/ProGuard shrinking or obfuscation):**
   - **Evidence:** Grep for `isMinifyEnabled|minifyEnabled|proguardFiles|shrinkResources` across `Android_App/android/` returns **0 matches**; `build.gradle.kts:56-63` configures signing only. Release APKs/AABs ship unobfuscated plugin bytecode and unshrunk resources, easing reverse engineering and increasing attack surface.
2. **`ARC09-GAP-02` (P1 — Missing HTTP security headers & unconditionally exposed OpenAPI docs):**
   - **Evidence:** Grep for `Strict-Transport-Security|X-Content-Type-Options|X-Frame-Options|Content-Security-Policy|Referrer-Policy` across `Backend/` returns **0 matches**. `Backend/main.py:170-172` hardcodes `docs_url="/api/docs"`, `redoc_url="/api/redoc"`, `openapi_url="/api/openapi.json"` regardless of `ENVIRONMENT`, exposing the full admin/API schema in production.
3. **`ARC09-GAP-03` (P1/P2 — No Web Content Security Policy; inline script & third-party CDN assets without SRI):**
   - **Evidence:** `Frontend_Website/index.html` has no CSP `<meta>` (and no server header per `ARC09-GAP-02`); `:26-70` contains an **inline `<script>`** (network-recovery handler); `:12-22` loads KaTeX CSS from `cdn.jsdelivr.net` and fonts from `fonts.googleapis.com`/`fonts.gstatic.com` without Subresource Integrity (`integrity=`) or self-hosting. Any future XSS would have unrestricted script/connect exfiltration paths.
4. **`ARC09-GAP-04` (P2 — Android backup & screen-capture exposure):**
   - **Evidence:** `main/AndroidManifest.xml:5-8` does not set `android:allowBackup="false"` (or restrictive `fullBackupContent`/`dataExtractionRules`), and no `FLAG_SECURE` / `secure_application` protection exists on OTP, password, child-credential, or admin screens (allowing screenshots/recents thumbnails of credentials; combined with `ARC07-GAP-02` plaintext password clipboard copy).
5. **`ARC09-GAP-05` (P2 — iOS ATS local-networking scope, Keychain device-migration & export-compliance keys):**
   - **Evidence:** `ios/Runner/Info.plist:5-9` sets `NSAllowsLocalNetworking=true` unconditionally (should be debug-only); `session_providers.dart:13` uses `KeychainAccessibility.first_unlock` (allows iCloud Keychain migration to a new device — prefer `first_unlock_this_device` for session tokens); `Info.plist` lacks `ITSAppUsesNonExemptEncryption` (App Store export-compliance prompt) and camera/photo descriptions (`GAP-05`).
6. **Consolidated P0/P1 backend & shared security blockers (owned in `STU-23`/`PAR-19`/`ADM-21` Wave 0 — must close before release):**
   - `SHR02-GAP-01` (P0): `Backend/.dockerignore` omits `config/firebase-credentials.json` & `in_memory_store.json` while `Dockerfile:17` runs `COPY . .`.
   - `ADM16-GAP-01` / `SHR02-GAP-02` (P0/P1): `ENVIRONMENT` unset in `Dockerfile`/`start-prod.sh`; import-time `except Exception` swallows prod Firebase init failure.
   - `PAR15-GAP-01` (P0): `payment_router.py:20, 82` unimported `Any`/`Optional` crashes Python ≤3.13 / Docker.
   - `STU18-GAP-05` / `ADM07-GAP-01` / `SHR07-GAP-01` (P0/P1): cross-account bad-signature marks victim order `failed`; live plan-price re-check strands captured payments; non-atomic webhook dedupe.
   - `ADM06-GAP-02` / `ADM20-GAP-05` (P1): 8 `/api/vector-search/*` & `/embeddings/*` routes accept any Student/Parent JWT.
   - `SHR01-GAP-01` / `SHR01-GAP-02` (P1): non-CSPRNG `random.choices` OTPs + plaintext code debug logs; session-less tokens accepted outside `production`.
   - `ADM16-GAP-02` / `SHR03-GAP-02` (P1): CORS innermost (`429` lacks CORS), spoofable `X-User-ID`, per-worker rate limits.
   - `ADM20-GAP-03` / `STU-09` (P0/P1): unsanitized list endpoints leaking answer keys / heavy blobs.
   - `SHR08-GAP-02` (P1): unbounded `await image.read()` on `/vision/ocr`; `GAP-05`: missing iOS camera/photo plist keys.

---

## D. Threat Model & OWASP Mapping

### D.1 Assets, Actors & Trust Boundaries

- **Assets:** Student/Parent PII & credentials; child academic records & test attempts; Premium subscriptions & Razorpay ledger; SuperAdmin governance controls; Firebase Admin & Gemini/Razorpay secrets.
- **Threat actors:** Unauthenticated attacker; malicious Student/Parent probing BOLA or Premium bypass; compromised Web XSS payload; lost/rooted Android/iOS device; reverse engineer decompiling APK/IPA; supply-chain compromise (npm/PyPI/pub/Docker).
- **Trust boundaries:** (1) Client ↔ FastAPI over TLS; (2) FastAPI ↔ Firebase/Gemini/Razorpay; (3) App sandbox ↔ OS clipboard/backup/other apps; (4) CI/build machine ↔ Docker image / signing keystore.

### D.2 OWASP API Top 10 & MASVS Coverage Matrix

| Risk | eKLAVYA Threat Scenario | Existing Control | Required Hardening |
|---|---|---|---|
| **API1: BOLA / BFLA** | Parent A reads Parent B's child/goals/briefings; Student calls `/api/superadmin/*` or `/vector-search/*` | `authorize_student_target`, `get_current_superadmin`, `_resolve_payer_scope` | Unify principal (`ADM06-GAP-01`); lock 8 vector/embedding routes (`ADM06-GAP-02`); SuperAdmin family-read audit (`ADM05-GAP-01`); 44-route RBAC CI (`ADM-22`) |
| **API2: Broken Authentication** | Brute-force admin/parent login; predictable OTP; stolen refresh token; session-less JWT | HS256 + `exp` + `jti` + Firestore revocation; prod secret check | CSPRNG `secrets.choice` OTPs (`SHR01-GAP-01`); login throttle/MFA (`ADM01-GAP-02`); fail-closed `ENVIRONMENT` (`ADM16-GAP-01`); refresh-token family reuse detection (`SHR-01` §K) |
| **API3: Excessive Data Exposure / Mass Assignment** | Answer keys or full docs returned in list endpoints; untyped `dict` bodies overwrite protected fields | Pydantic response models on some routes | Sanitized list DTOs (`ADM20-GAP-03`); typed request bodies (`ADM20-GAP-04`); explicit field allowlists on `PUT` (`ADM12-GAP-01`, `STU15-GAP-06`) |
| **API4: Unrestricted Resource Consumption** | Unbounded image/PDF RAM buffering; N+1² `/users`; `/public-stats` scrape; rate-limit spoof | Per-endpoint sliding window; 25 MB PDF check (post-read) | Streaming byte caps (`SHR-08`); `/users` query bounds (`ADM03-GAP-01`); remove `X-User-ID` trust + shared limiter (`SHR03-GAP-02`); multi-worker transactions (`SHR02-GAP-04`) |
| **API5/8: Injection & Security Misconfiguration** | XSS via question HTML/KaTeX; SQL/NoSQL filter injection; Docker key leak; open docs | DOMPurify; Firestore parameterized filters; `.gitignore` | Fix `.dockerignore` + key rotation (`SHR02-GAP-01`); security headers + docs lockdown (`ARC09-GAP-02`); Web CSP + self-host/SRI (`ARC09-GAP-03`) |
| **API6/9: Sensitive Flows & Improper Inventory** | Cross-account order sabotage; stranded payments; `/api/v1` phantom/duplicate routes | HMAC verify + webhook signature check | Ownership-before-failure (`STU18-GAP-05`); order-time price snapshot (`ADM07-GAP-01`); atomic webhook claim (`SHR07-GAP-01`); single `/api/verify/*` path (`SHR01-GAP-03`) |
| **API10 / MASVS-NETWORK** | Cleartext MITM on hostile Wi-Fi; stale cached API responses | HTTPS release enforcement (`AppConfig:47`); debug-only cleartext; `Cache-Control: no-store` | HSTS header (`ARC09-GAP-02`); optional cert pinning with backup pins (§F.1); `/public-stats` cache exception (`ADM16-GAP-05`) |
| **MASVS-STORAGE / PRIVACY** | Token theft from backups/logs/clipboard; minor PII leakage | `FlutterSecureStorage`; `LogSanitizer`; debug-only logger | `allowBackup=false` / backup rules + `FLAG_SECURE` (`ARC09-GAP-04`); `ClipboardService` auto-clear (`ARC07-GAP-02`); expand `LogSanitizer` (`ARC07-GAP-03`); ephemeral OCR (`SHR-08`) |
| **MASVS-CODE / RESILIENCE & SUPPLY CHAIN** | APK reverse engineering; malicious/outdated npm/PyPI/pub package | Signing guard; lockfiles (`package-lock.json`, `pubspec.lock`) | R8/ProGuard (`ARC09-GAP-01`); CI dependency/container/secret scanning (§F.4); pin `material_ui` (`SHR10-GAP-03`) |

---

## E. Mobile Platform Security Specification (Android & iOS)

### E.1 Android (`Android_App/android/`)

| Area | Required Configuration | File |
|---|---|---|
| **Release minification & shrinking (`ARC09-GAP-01`)** | Enable `isMinifyEnabled = true` and `isShrinkResources = true` in `buildTypes.release`; add `proguard-rules.pro` keeping `com.razorpay.**`, `io.flutter.plugins.**`, and `json_serializable` reflectively accessed members if needed; upload R8 mapping + Dart `--split-debug-info` symbols to release artifacts (never public) | `android/app/build.gradle.kts`, `android/app/proguard-rules.pro` |
| **Backup & device transfer (`ARC09-GAP-04`)** | Set `android:allowBackup="false"` (and `android:fullBackupContent="false"`, `android:dataExtractionRules` disabling cloud/D2D transfer of app data) so session metadata, drafts, and SharedPreferences never migrate to another device via ADB/cloud backup | `android/app/src/main/AndroidManifest.xml` |
| **Screen-capture protection (`ARC09-GAP-04`)** | Apply `WindowManager.LayoutParams.FLAG_SECURE` (via `secure_application` plugin if approved, or a small `MainActivity` method channel — zero plugin option) on **SuperAdmin login**, **OTP/password reset**, and **child credential display** screens; owner decision whether to enable on CBT exam runner (prevents screenshot leaks of unpublished tests) | `MainActivity.kt` / `main.dart` route wrapper |
| **Cleartext & network security** | Keep `main/AndroidManifest.xml` free of `usesCleartextTraffic="true"`; keep `network_security_config.xml` **only** in `src/debug/` (`10.0.2.2`/`localhost`); never add user-CA trust anchors to release builds | `src/main/`, `src/debug/` manifests |
| **Permissions & queries** | Declare only `INTERNET` and `CAMERA` (no `READ_EXTERNAL_STORAGE`/`MANAGE_EXTERNAL_STORAGE` — `image_picker` uses system Photo Picker); add `upi://` `<queries>` for Razorpay (`SHR07-GAP-04`) | `main/AndroidManifest.xml` |
| **Exported components & deep links** | Keep only `MainActivity` exported for `MAIN`/`LAUNCHER`; verify any future App Links `intent-filter` uses `android:autoVerify="true"` over HTTPS | `main/AndroidManifest.xml` |
| **Local secrets** | Never place secrets in `local.properties`, `BuildConfig`, or `--dart-define` (only `EKLAVYA_BASE_URL` HTTPS and public Razorpay `key_id`); `key.properties` & `*.jks` stay gitignored and CI-injected | `build.gradle.kts`, CI secrets |
| **Root/tamper signals (optional)** | If Play Integrity API is approved later, send verdict token to FastAPI for **server-side risk logging/step-up admin auth** — never hard-lock students based solely on root detection (false positives on custom ROMs) | `SHR-03` headers |

### E.2 iOS (`Android_App/ios/`)

| Area | Required Configuration | File |
|---|---|---|
| **App Transport Security (`ARC09-GAP-05`)** | Remove global `NSAllowsLocalNetworking=true` from `Release` `Info.plist` (move local-network exception to a debug-only plist/xcconfig); **never** set `NSAllowsArbitraryLoads=true` | `ios/Runner/Info.plist` |
| **Permissions (`GAP-05`)** | Add `NSCameraUsageDescription` & `NSPhotoLibraryUsageDescription`; add `NSMicrophoneUsageDescription` only if voice input is ever approved | `ios/Runner/Info.plist` |
| **Keychain scope (`ARC09-GAP-05`)** | Use `KeychainAccessibility.first_unlock_this_device` for session tokens so credentials do not sync via iCloud Keychain to a new/restored device | `lib/core/session/session_providers.dart:13` |
| **Export compliance** | Add `ITSAppUsesNonExemptEncryption` = `false` (standard TLS/HTTPS + Apple CryptoKit/Keychain only) to avoid App Store Connect export-compliance delays | `ios/Runner/Info.plist` |
| **Screen capture & clipboard** | Observe `UIScreen.capturedDidChangeNotification` / blur sensitive views in app switcher; apply `ClipboardService` auto-clear (`ARC07-GAP-02`) | `AppDelegate.swift` / `ClipboardService` |
| **Signing & capabilities** | Distribution via App Store Connect / TestFlight with automatic or CI-managed signing; no `get-task-allow` entitlement in Release | `ios/Runner.xcodeproj` |

---

## F. Network, API, Web & Supply-Chain Security Specification

### F.1 TLS, Headers & API Surface Hardening (`ARC09-GAP-02`)

1. **Transport security:** Enforce HTTPS/TLS 1.2+ at the ingress/load balancer; enable **HSTS** (`Strict-Transport-Security: max-age=31536000; includeSubDomains`) in production.
2. **Security headers middleware (FastAPI + Web host):**

| Header | Required Value | Scope |
|---|---|---|
| `X-Content-Type-Options` | `nosniff` | All responses |
| `X-Frame-Options` / CSP `frame-ancestors` | `DENY` / `'none'` (allow Razorpay's own checkout frame only inside Razorpay's script context — eKLAVYA pages must not be framed) | All Web/API responses |
| `Referrer-Policy` | `strict-origin-when-cross-origin` | Web & API |
| `Permissions-Policy` | `camera=(self), microphone=(), geolocation=(), payment=(self "https://checkout.razorpay.com")` | Web |
| `Strict-Transport-Security` | `max-age=31536000; includeSubDomains` | Production HTTPS only |
| `Cache-Control` | `no-store` on authenticated `/api/*`; targeted short `public, max-age=60` on `/api/superadmin/public-stats` (`ADM16-GAP-05`) | API |

3. **OpenAPI docs lockdown (`ARC09-GAP-02`):** In `Backend/main.py:165-173`, set `docs_url`, `redoc_url`, and `openapi_url` to `None` when `ENVIRONMENT == "production"` (or protect behind SuperAdmin auth at the gateway). Generate the OpenAPI artifact in CI for contract tests instead of serving it publicly.
4. **CORS:** Keep explicit origin allowlist in production (`main.py:182`), register `CORSMiddleware` outermost (`ADM16-GAP-02`), never use `allow_origins=["*"]` with `allow_credentials=True`.
5. **Certificate pinning (optional — owner decision):** If pinning is enabled for mobile API calls, pin **SPKI SHA-256 hashes with at least one backup pin** and a remote kill-switch/config rollover plan; never pin a single leaf certificate without a rotation runbook (risk of locking out all users on cert renewal).

### F.2 Web Content Security Policy (`ARC09-GAP-03`)

- **Eliminate inline script:** Move `Frontend_Website/index.html:26-70` network-recovery IIFE into an external module (`/src/recovery.ts` imported by `main.tsx`) so CSP does **not** need `'unsafe-inline'` for scripts.
- **Self-host static CDN assets:** Bundle `katex.min.css` + fonts and Inter/JetBrains Mono via npm/Vite assets instead of `cdn.jsdelivr.net` / `fonts.googleapis.com` (removes third-party CDN supply-chain & SRI gaps).
- **Deploy CSP header (report-only first, then enforce):**

```text
default-src 'self';
script-src 'self' https://checkout.razorpay.com;
style-src 'self' 'unsafe-inline' https://checkout.razorpay.com;
img-src 'self' data: blob: https:;
font-src 'self' data:;
connect-src 'self' <API_ORIGIN> https://*.razorpay.com https://identitytoolkit.googleapis.com;
frame-src https://*.razorpay.com;
object-src 'none';
base-uri 'self';
form-action 'self';
frame-ancestors 'none';
upgrade-insecure-requests
```

*(KaTeX injects inline style attributes for math layout, so `style-src 'unsafe-inline'` is required unless styles are refactored; `script-src` must remain nonce/hash/self-only.)*

### F.3 Input Validation, File Uploads & AI Safety

- **Backend:** Typed Pydantic v2 models on **every** admin and public body (`ADM20-GAP-04`); strict range validators (`award_xp`, `price_inr > 0`, `limit ≤ 100`); streaming byte caps + magic-byte checks on all multipart routes (`SHR-08`).
- **Frontend/Flutter:** Treat all API text/markdown/HTML as untrusted — sanitize HTML via DOMPurify (Web), never enable unrestricted JS WebViews (Flutter), render math via KaTeX `throwOnError: false` / `flutter_math_fork`.
- **AI (`SHR-09`):** Keep `GOOGLE_API_KEY` server-side; never inject raw user text into system prompts without delimiters; enforce per-user daily caps transactionally (`SHR09-GAP-03`); label `mock` and `statistical_estimate` honestly.

### F.4 Supply-Chain, Container & Secret Scanning (CI Gates)

| Gate | Tool / Command | Blocks Merge When |
|---|---|---|
| **Secret scanning** | `gitleaks detect` (or GitHub secret scanning) on PR diff + full history baseline | Any private key, JWT secret, `rzp_*_secret`, or service-account JSON detected |
| **Container image scan (`SHR02-GAP-01`)** | Build `Backend/Dockerfile` → `trivy image` + `docker run --rm <img> sh -c "find /app -name '*firebase-credentials*' -o -name 'in_memory_store.json'"` | Critical fixable CVEs, or **any** credential/snapshot file inside image |
| **Python deps** | `pip-audit -r Backend/requirements.txt` (Python 3.12 & 3.14) | Known high/critical vulnerabilities without owner-accepted exception |
| **Web deps** | `cd Frontend_Website && npm audit --audit-level=high` | High/critical advisories in production dependencies |
| **Flutter deps** | `cd Android_App && flutter pub outdated` + OSV-Scanner (`osv-scanner --lockfile=pubspec.lock`) | Known vulnerable plugin versions; unpinned `any` constraints (`SHR10-GAP-03`) |
| **Release artifact check** | Inspect release APK/IPA (`apkanalyzer` / `strings`) + Web bundle | Zero `BEGIN PRIVATE KEY`, `rzp_live_*_secret`, `GOOGLE_API_KEY`, or internal admin passwords |

---

## G. Mandatory PR Security Review Checklist

Every PR touching auth, payments, uploads, AI, admin routes, or local storage must answer **yes** to all applicable items:

- [ ] **AuthN/AuthZ:** Uses canonical principal dependency; tests cover unauthenticated (`401`), wrong role (`403`), cross-user/cross-family (`403`), and expired/revoked token (`401`).
- [ ] **Ownership:** Every `student_id`/`child_id`/`parent_id`/`order_id`/`test_id`/`notebook_id` is authorized against the verified principal — never trusted from query/body alone.
- [ ] **Entitlements:** Premium checks run server-side via `FeatureGatingService.require` (`SHR-06`); UI gating is UX only.
- [ ] **Payments:** Premium activates only after server signature + captured payment + order-snapshot amount + owner verification; failure paths cannot mutate another user's order (`SHR-07`).
- [ ] **Data exposure:** List endpoints return sanitized summary DTOs (no answer keys, password hashes, tokens, or full blobs); errors use the safe envelope (`SHR-03`).
- [ ] **Uploads:** Streaming byte cap, magic-byte validation, sanitized filename, RBAC on upload & download (`SHR-08`).
- [ ] **Storage & logs:** New `SharedPreferences` keys include `userId` and are purged on logout (`ARC-02`); no tokens/OTPs/passwords/signatures/PII in logs or clipboard without auto-clear.
- [ ] **Secrets & dependencies:** No new secrets in code/`--dart-define`; any new plugin/package has explicit owner approval and passes audit (`ARC-07` §F).
- [ ] **Client storage:** No sensitive data in Web `localStorage` beyond approved session model (`SHR01-GAP-04`); Flutter tokens only in `FlutterSecureStorage`.

---

## H. Flutter & Platform Implementation Specification (No Code at This Stage)

1. **Android hardening (`ARC09-GAP-01`/`04`):** Update `Android_App/android/app/build.gradle.kts` (`isMinifyEnabled = true`, `isShrinkResources = true`, `proguardFiles(...)`), add `proguard-rules.pro`, set `android:allowBackup="false"` + `dataExtractionRules` in `main/AndroidManifest.xml`, and add a zero-dependency `MainActivity` `FLAG_SECURE` method channel (or approved `secure_application` plugin) for sensitive screens.
2. **iOS hardening (`GAP-05`, `ARC09-GAP-05`):** Update `ios/Runner/Info.plist` (camera/photo descriptions, `ITSAppUsesNonExemptEncryption=false`, remove release `NSAllowsLocalNetworking`), set `KeychainAccessibility.first_unlock_this_device` in `session_providers.dart:13`, and blur sensitive views on background.
3. **FastAPI headers & docs lockdown (`ARC09-GAP-02`):** Add `SecurityHeadersMiddleware` (outermost after `RequestIDMiddleware`), disable `/api/docs`/`/api/redoc`/`/api/openapi.json` in `production`, and reorder `CORSMiddleware` outermost (`ADM16-GAP-02`).
4. **Web CSP & asset self-hosting (`ARC09-GAP-03`):** Extract inline recovery script from `index.html` into `/src/recovery.ts`; bundle KaTeX CSS/fonts via npm; configure CSP + security headers on the static host (`vite.config.ts` preview/headers or reverse proxy).
5. **Shared privacy fixes:** Apply `ClipboardService` auto-clear (`ARC07-GAP-02`), expanded `LogSanitizer` (`ARC07-GAP-03`), and `LocalUserDataPurger` (`ARC-02` Step 1).
6. **Close Wave 0 P0/P1 backend security blockers:** Execute `STU-23` / `PAR-19` / `ADM-21` Wave 0 PR train (§C.2 item 6) before any staging/production release.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Close P0 container & environment blockers (`SHR02-GAP-01`, `ADM16-GAP-01`, `PAR15-GAP-01`):** Fix `.dockerignore`, fail-closed `ENVIRONMENT`, `payment_router` typing imports; rotate any exposed Firebase Admin key | Container boots on 3.12, fails closed without secrets, contains zero keys | Owner key-rotation approval; `ADM-21` Wave 0 Steps 0.1–0.2 |
| 2 | **Close P1 auth, RBAC & payment-integrity blockers:** CSPRNG OTPs + log removal, unified principal + lock 8 vector routes, ownership-before-failure + order price snapshot + atomic webhooks, CORS/rate-limit fixes, upload byte caps, sanitized list DTOs | All Wave 0 security regressions green (`STU-24`, `PAR-20`, `ADM-22`) | `ADM-21` Wave 0 Steps 0.3–0.11 |
| 3 | **Add HTTP security headers, docs lockdown & Web CSP (`ARC09-GAP-02`/`03`):** Implement §F.1 & §F.2 (report-only CSP → enforce after Chrome verification) | `curl -I` shows security headers; `/api/docs` disabled in prod; zero inline scripts/CDN CSS | Step 1 |
| 4 | **Harden Android release build & manifest (`ARC09-GAP-01`/`04`, `SHR07-GAP-04`):** Enable R8/shrinkResources + ProGuard rules; disable backup; add `FLAG_SECURE` on sensitive screens; add UPI `<queries>` | Signed minified release AAB passes Razorpay & secure-storage smoke tests | Step 2 |
| 5 | **Harden iOS plist & Keychain (`GAP-05`, `ARC09-GAP-05`):** Add usage descriptions & export-compliance key; scope local networking to debug; `first_unlock_this_device` | iOS camera/gallery work; tokens excluded from iCloud Keychain migration | Owner Apple developer config |
| 6 | **Add CI security & supply-chain gates (§F.4):** Secret scan, Trivy + image secret check, `pip-audit`, `npm audit`, OSV-Scanner, APK/IPA string check | PRs with leaked secrets, vulnerable deps, or baked keys fail CI automatically | Steps 1–5 |
| 7 | **Run pre-release security verification (§J):** Execute dynamic RBAC, TLS/backup/clipboard/log inspection, reverse-engineering spot check, and dependency audit on isolated staging | Signed security sign-off in `06_QA_AND_RELEASE/RELEASE_CHECKLIST.md` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC09-T01` | Secret & credential scan (repo + Docker image + release APK/IPA + Web bundle) | CI (`gitleaks`, `trivy`, `apkanalyzer`) | 0 private keys, service accounts, JWT secrets, Razorpay secrets, or Gemini keys outside backend runtime env (`SHR02-GAP-01`) |
| `ARC09-T02` | Production fail-closed boot & docs lockdown | Docker + `curl` | Missing `ENVIRONMENT`/secrets → boot fails; `/ready` `503` on `memory_fallback`; `/api/docs`, `/api/redoc`, `/api/openapi.json` → `404`/`403` in prod (`ARC09-GAP-02`) |
| `ARC09-T03` | HTTP security headers & CSP | `curl -I` + Chrome DevTools | HSTS, `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy`, and enforced CSP present; **0** CSP violations in Console during login, AI stream, and Razorpay checkout |
| `ARC09-T04` | Full 44-route RBAC matrix | Backend staging (`TESTING_MODE=false`) | All 36 `/api/superadmin/*` + 8 vector/embedding routes return `401` (no/expired/revoked) and `403` (Student/Parent); cross-family IDs return `403` (`ADM-22`) |
| `ARC09-T05` | Payment tampering & cross-account sabotage | Backend staging (`rzp_test_*`) | Bad signature/amount/currency → `400`/`409`, no Premium; cross-account attempt → `403` with victim's order still `pending` (`STU18-GAP-05`) |
| `ARC09-T06` | OTP randomness, throttling & log hygiene | Backend test + log audit | OTPs generated via `secrets.choice`; brute-force → `429` with CORS headers; logs contain 0 plaintext OTPs/tokens/signatures |
| `ARC09-T07` | Upload abuse (`SHR-08`) | Backend test | >10 MB OCR / >25 MB PDF → `413` before full RAM buffering; spoofed MIME/extension → `415`; path traversal neutralized |
| `ARC09-T08` | Android cleartext & backup | Release APK (`apkanalyzer` + device) | Release build has no cleartext permission/config; `adb backup` / device-to-device transfer excludes app data (`allowBackup=false`); debug cleartext limited to `10.0.2.2`/`localhost` |
| `ARC09-T09` | Android R8 minification & plugin smoke | Signed release AAB/APK on device | `isMinifyEnabled=true`; Razorpay checkout, secure storage, image picker, and SSE work without `ClassNotFoundException`/reflection crashes (`ARC09-GAP-01`) |
| `ARC09-T10` | Screen capture & clipboard privacy | Physical Android & iOS device | `FLAG_SECURE` blocks screenshots/recents preview on credential/OTP/admin screens; copied password auto-clears in 60s without overwriting newer clipboard (`ARC07-GAP-02`, `ARC09-GAP-04`) |
| `ARC09-T11` | iOS ATS, Keychain & permissions (`GAP-05`, `ARC09-GAP-05`) | iOS release build | Camera/photo prompts show descriptions; ATS blocks HTTP in release; Keychain items use `first_unlock_this_device`; export-compliance key present |
| `ARC09-T12` | XSS & untrusted content rendering | Web DOM + Flutter widget | Malicious `<script>`/`onerror=` in question HTML, notebook, or student name is neutralized by DOMPurify / plain-text rendering |
| `ARC09-T13` | Dependency & license audit | CI (`pip-audit`, `npm audit`, OSV) | 0 unaccepted high/critical vulnerabilities; no unpinned `any` dependencies (`SHR10-GAP-03`) |
| `ARC09-T14` | Multi-worker durability & rate-limit consistency | 2-worker staging | Revoked token rejected on both workers; shared rate limit enforced; `system_config`/plan edits consistent after restart (`SHR03-GAP-02`, `ADM-22`) |

---

## K. Gaps & Recommendations

### Confirmed Issues (This Module)

1. **`ARC09-GAP-01` (P1/P2 — Android release builds lack R8/ProGuard shrinking & obfuscation):**
   - **Evidence:** 0 matches for `isMinifyEnabled|proguardFiles|shrinkResources` in `Android_App/android/`; `build.gradle.kts:56-63` configures signing only.
   - **Required fix:** Step 4 (with Razorpay/Flutter keep rules + release smoke test).

2. **`ARC09-GAP-02` (P1 — Missing HTTP security headers & unconditionally exposed `/api/docs`, `/api/redoc`, `/api/openapi.json`):**
   - **Evidence:** 0 security-header matches in `Backend/`; `Backend/main.py:170-172` hardcodes docs/OpenAPI URLs regardless of `ENVIRONMENT`.
   - **Required fix:** Step 3.

3. **`ARC09-GAP-03` (P1/P2 — No Web CSP; inline recovery script in `index.html:26-70`; external KaTeX CSS & Google Fonts without SRI/self-hosting):**
   - **Evidence:** `Frontend_Website/index.html:12-22, 26-70`.
   - **Required fix:** Step 3 (extract inline script, self-host assets, report-only → enforced CSP).

4. **`ARC09-GAP-04` (P2 — Android backup & screen-capture protection absent):**
   - **Evidence:** `main/AndroidManifest.xml:5-8` omits `android:allowBackup="false"` / `dataExtractionRules`; no `FLAG_SECURE` usage in `Android_App/`.
   - **Required fix:** Step 4.

5. **`ARC09-GAP-05` (P2 — iOS release ATS local-networking exception, Keychain device-migration scope & missing export-compliance key):**
   - **Evidence:** `ios/Runner/Info.plist:5-9` (`NSAllowsLocalNetworking=true`), `:74` end of plist without `ITSAppUsesNonExemptEncryption`; `session_providers.dart:13` `KeychainAccessibility.first_unlock` (non-`this_device`).
   - **Required fix:** Step 5.

6. **Cross-referenced P0/P1 security blockers (tracked in `SHR-*` / `STU-*` / `PAR-*` / `ADM-*` and scheduled in `ADM-21` Wave 0):**
   `SHR02-GAP-01` (Docker key baking), `ADM16-GAP-01` (fail-open env), `PAR15-GAP-01` (Docker import crash), `STU18-GAP-05` (cross-account order failure mutation), `ADM07-GAP-01` (plan-edit payment stranding), `SHR07-GAP-01` (non-atomic webhook dedupe), `ADM06-GAP-02` (open vector/embedding routes), `SHR01-GAP-01` (non-CSPRNG OTPs + debug logs), `SHR01-GAP-02` (session-less tokens outside prod), `ADM16-GAP-02`/`SHR03-GAP-02` (CORS/rate-limit), `ADM20-GAP-03` (unsanitized answer-key lists), `SHR08-GAP-02` (unbounded OCR upload), `ARC07-GAP-02` (plaintext password clipboard), `GAP-05` (iOS permission strings).

### Owner Decisions & Recommendations (Not Confirmed Bugs)

- **Owner decisions required:**
  1. Rotate the local Firebase Admin service-account key if any Docker image was built with `Backend/config/firebase-credentials.json` present (`SHR02-GAP-01`).
  2. Disable `/api/docs` & `/api/openapi.json` completely in production (recommended) vs. gateway IP-allowlist / SuperAdmin auth.
  3. Enable `FLAG_SECURE` on the CBT exam runner to deter question screenshot leaks vs. allow screenshots for accessibility (recommended: enable on credentials/OTP/admin; owner choice on exam runner).
  4. Certificate pinning for mobile API calls (optional; requires backup-pin rotation runbook).
  5. Crash-reporting SDK approval (`NoopCrashReporter` default until approved, `ARC-07` §F).
- **Recommendation:** Run security gates on **every PR** (secret scan + dependency audit + RBAC tests) and a full MASVS/API checklist before each release candidate (`06_QA_AND_RELEASE/RELEASE_CHECKLIST.md`).
- **Recommendation:** Never treat client-side obfuscation, root detection, or hidden routes as a security boundary — FastAPI authorization and validation remain the authoritative control.
