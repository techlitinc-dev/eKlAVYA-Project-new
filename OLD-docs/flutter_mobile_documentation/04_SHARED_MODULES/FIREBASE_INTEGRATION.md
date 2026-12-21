# SHR-02 — Shared Firebase & Firestore Integration

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-02` |
| **Module Name** | Shared Firebase Admin, Firestore Persistence, Security Rules, Indexes & Client Integration Boundary |
| **Persona** | **Shared** — Backend (Firebase Admin SDK), React Web, and Flutter Android/iOS. **Architectural rule:** all client data access goes through FastAPI; neither Web nor Flutter connects directly to Firestore today |
| **Priority** | **P0** (**live service-account key & local snapshot baked into Docker images** `SHR02-GAP-01`; **swallowed production Firebase init failure** `SHR02-GAP-02`; **zero Firestore transactions** `SHR02-GAP-04`; **unconfigured Storage bucket** `SHR02-GAP-03`; **no Flutter Firebase client SDK/config** for native Google/Phone Auth, FCM, or direct Storage `SHR02-GAP-06`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`); `../00_MASTER_DOCUMENTATION/DATABASE_OVERVIEW.md`, `../00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md` (`GAP-05`, `GAP-09`, `GAP-10`, `GAP-12`); consumed by `SHR-06` (`SUBSCRIPTION_AND_ENTITLEMENTS.md`), `SHR-07` (`PAYMENT_INTEGRATION.md`), `SHR-08` (`FILE_UPLOAD_AND_STORAGE.md`), `SHR-09` (`AI_INTEGRATION.md`) |
| **Current implementation status** | **Backend Admin SDK: Partially implemented / Broken–inconsistent in hardening areas.** `firebase-admin==6.2.0` initializes from a service-account JSON file path (`FIREBASE_CREDENTIALS_PATH` or `FIREBASE_SERVICE_ACCOUNT_PATH`) and falls back to `InMemoryFirestoreClient` + `InMemoryAuthClient` (with 1s-throttled JSON snapshot) outside `ENVIRONMENT=production`. **Web:** zero Firebase SDK usage (`package.json` has no `firebase`). **Flutter:** zero Firebase SDK usage (`pubspec.yaml` has no `firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage`, or `firebase_messaging`; no `google-services.json`, `GoogleService-Info.plist`, or `firebase_options.dart`). `firestore.rules` is **default-deny**; `firestore.indexes.json` defines only **3** indexes |
| **Source files analysed** | `Backend/utils/firebase_config.py` (full 671 lines), `Backend/requirements.txt:6`, `Backend/Dockerfile`, `Backend/.dockerignore`, `Backend/.env.example:22-36`, `.gitignore`, `firebase.json`, `firestore.rules`, `firestore.indexes.json`, `Backend/services/{login_service,micro_topic_service,hermes_agent_service}.py`, `Backend/routers/superadmin_router.py:486`, `Backend/utils/vertex_ai_client.py:201`, `Frontend_Website/package.json`, `Frontend_Website/src/`, `Android_App/pubspec.yaml`, `Android_App/lib/main.dart`, `Android_App/android/app/build.gradle.kts`, `Android_App/android/settings.gradle.kts` |

---

## B. Module Purpose

- **Why this module exists:** To document **exactly** how eKLAVYA connects to Firebase/Firestore today, where the trust boundary sits, and what a Flutter developer must (and must not) do to use Firebase-backed features safely.
- **Core architectural decision (verified):** eKLAVYA is **backend-mediated**, not a Firebase-direct client app:
  - **Flutter & React Web** call FastAPI `/api/*` with custom HS256 Bearer JWTs (`SHR-01`).
  - **FastAPI** verifies principals, enforces role/parent-child ownership, and accesses **Cloud Firestore**, **Firebase Authentication**, and **Google Identity Toolkit** using privileged server credentials.
  - **`firestore.rules`** (`:11-17`) sets `allow read, write: if false` for all client SDKs — any attempt to add `cloud_firestore` reads directly from Flutter will fail with `PERMISSION_DENIED` unless rules are deliberately changed with ownership tests.
- **Expected outcome:** Developers never ship service-account keys in mobile/web bundles, never bypass FastAPI authorization, never lose data to silent in-memory fallback in production, and know precisely which Firebase client plugins are optional vs. required for each mobile capability.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Initialization & Credential Resolution (`Backend/utils/firebase_config.py`)

| Behavior | Verified Implementation | Consequence / Risk |
|---|---|---|
| **Dependency** | `firebase-admin==6.2.0` (`Backend/requirements.txt:6`) | Server-side only; bypasses `firestore.rules` |
| **Credential source** | `FIREBASE_CREDENTIALS_PATH` or `FIREBASE_SERVICE_ACCOUNT_PATH` env var pointing to a **JSON file on disk** (`:568-588`) | Does **not** read inline JSON or use `GOOGLE_APPLICATION_CREDENTIALS` Application Default Credentials for Firestore/Auth (`vertex_ai_client.py:201` reads `GOOGLE_APPLICATION_CREDENTIALS` separately for Vertex AI) |
| **App options** | `firebase_admin.initialize_app(cred)` (`:588`) — **no `storageBucket`, no `projectId`** | `FIREBASE_PROJECT_ID` and `FIREBASE_STORAGE_BUCKET` in `.env.example:30-31` are **never read anywhere in `Backend/*.py`** (`SHR02-GAP-03`) |
| **Missing/invalid credentials** | Raises `RuntimeError` if `ENVIRONMENT == "production"` (`:575-579, 592-596`); otherwise logs warning and initializes in-memory fallback (`:580-583, 597-599`) | **Import-time `try/except Exception` (`:651-665`) catches even the production `RuntimeError`**, logs "will attempt to initialize on first use", and lets the app boot until the first request (`SHR02-GAP-02`). Combined with unset `ENVIRONMENT` in `Dockerfile` (`ADM16-GAP-01`), a container missing its key file silently runs on ephemeral/in-memory storage |
| **In-memory snapshot** | `_SnapshotStore` writes `local_data/in_memory_store.json` (override `IN_MEMORY_SNAPSHOT_DIR`; disable with `IN_MEMORY_PERSIST=false`) throttled to **1 flush/second** via temp-file + `os.replace` (`:64-140`) | Last ≤1s of writes lost on hard kill (`:68-69`); not shared across Uvicorn workers (`WEB_WORKERS=2` in `Dockerfile:8` → each worker has its own memory + races on the same JSON file) |
| **In-memory Auth seeds** | `_seed_default_users()` (`:211-237`) creates `parent_demo_eklavya`, `child_demo_aarav`, `superadmin_root`; `verify_id_token()` (`:299-304`) returns `parent_demo_eklavya` / `rajesh.sharma@eklavya.ai` **for any token string** | Safe only in local demo; catastrophic if fallback ever activates in a deployed environment |
| **In-memory query semantics** | `_query_stream` (`:492-544`) supports `==`, `!=`, `>`, `<`, `>=`, `<=`, `in`, `order_by`, `limit` — but sorts by **`str(value)`** (`:536-540`) | Mixed ISO strings, naive datetimes, and Firestore Timestamps sort lexicographically, diverging from real Firestore (`SHR02-GAP-05`) |
| **Batch & transactions** | `InMemoryFirestoreClient.batch()` exists (`:446`); **`.transaction()` does not exist** on the fallback client, and **`db.transaction(` appears 0 times** across the entire backend | All read-modify-write business logic (payments, subscriptions, XP, caps, config) is non-atomic (`SHR02-GAP-04`) |

### C.2 Web & Flutter Client SDK Usage (Verified Absence)

| Layer | Evidence | Status |
|---|---|---|
| **React Web** | `Frontend_Website/package.json:12-20` dependencies: `axios`, `dompurify`, `katex`, `lucide-react`, `react`, `react-dom`, `react-router-dom` — **no `firebase`**. Grep of `src/` finds only comments/strings mentioning Firestore | **No Firebase client SDK.** Google login on Web obtains an ID token externally and POSTs it to `/api/auth/login/google` |
| **Flutter** | `Android_App/pubspec.yaml:30-48` dependencies: `flutter_riverpod`, `dio`, `go_router`, `flutter_secure_storage`, `shared_preferences`, `json_annotation`, `cached_network_image`, `flutter_math_fork`, `image_picker`, `razorpay_flutter`, `material_ui` — **no `firebase_*` packages** | **No Firebase client SDK** |
| **Flutter native config** | `Android_App/android/app/google-services.json` — **absent**; `Android_App/ios/Runner/GoogleService-Info.plist` — **absent**; `Android_App/lib/firebase_options.dart` — **absent**; `android/settings.gradle.kts` & `app/build.gradle.kts` — no `com.google.gms.google-services` plugin | Native Firebase services (FCM, Firebase Phone Auth, native Google Sign-In via Firebase Auth, direct Storage SDK) **cannot work** until configured |
| **Flutter bootstrap** | `Android_App/lib/main.dart:7-20` initializes `WidgetsFlutterBinding` and `SharedPreferences` only | No `Firebase.initializeApp()` |

### C.3 Server-Side Firebase Authentication Touchpoints

1. **User management (Admin SDK):** `auth_service.py`, `child_service.py`, and `login_service.py` call `get_auth_client().create_user`, `get_user_by_email`, `update_user` (e.g., `email_verified`, `disabled`), and `verify_id_token` (Google OAuth exchange at `login_service.py:491`, `auth_service.py:279`).
2. **Password verification (`login_service.py:251-275`):** When `FIREBASE_API_KEY` is set (and not a placeholder), `login_with_email` POSTs to `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=...` after checking the Firestore `password_hash`. **Confirmed defects (`SHR02-GAP-07`):** `requests.post` has **no `timeout`** (can hang a worker), and non-`ValueError` exceptions (network/DNS) are swallowed at `logger.debug` (`:273-275`), silently degrading to Firestore-only hash verification.
3. **Demo seeding:** `ensure_demo_accounts_seeded()` is invoked from login/superadmin paths when `demo_seeding_enabled()` is true (`login_service.py:285-290`, `superadmin_router.py:631-637`).

### C.4 Credential Hygiene & Docker Build Context (`SHR02-GAP-01` — P0)

- **Root `.gitignore` (`:12-19, 35-41`)** correctly ignores `.env*`, `*firebase-adminsdk*.json`, `firebase-credentials.json`, `serviceAccountKey.json`, `local_data/`, `Backend/config/firebase-credentials.json`, and `**/in_memory_store.json`.
- **Local disk (existence checked, contents never read):** `Backend/config/firebase-credentials.json` exists (mode `0600`) alongside `Backend/config/in_memory_store.json` (~4.8 MB local snapshot).
- **`Backend/Dockerfile:17`** executes `COPY --chown=eklavya:eklavya . .`.
- **`Backend/.dockerignore` (`:1-15`)** excludes `.env*`, `local_data`, `logs`, `tests`, `*.json.key`, `service-account*.json`, `firebase-adminsdk*.json` — **but NOT `config/firebase-credentials.json`, `Backend/config/firebase-credentials.json`, or `config/in_memory_store.json`**.
- **Confirmed impact:** Any `docker build ./Backend` on a developer machine or CI runner with `Backend/config/firebase-credentials.json` present **embeds the live Firebase Admin private key and local user database snapshot into the image filesystem and layer history**.

---

## D. Feature Inventory

| Capability | Implementation Status | Current Mechanism | Flutter Impact |
|---|---|---|---|
| Server-side Firestore CRUD | **Partially implemented** (no transactions `SHR02-GAP-04`, mixed timestamps `SHR02-GAP-05`) | `get_firestore_client()` → `firestore.client()` or `InMemoryFirestoreClient` | All app data flows through FastAPI `/api/*` |
| Server-side Firebase Auth user management | **Partially implemented** (`SHR02-GAP-02`, `SHR02-GAP-07`) | `get_auth_client()` → `firebase_admin.auth` or `InMemoryAuthClient` | Email/password & child login work via FastAPI JWTs |
| Firestore client security rules | **Fully implemented** (default-deny) | `firestore.rules:13-15` `allow read, write: if false` | Direct `cloud_firestore` reads from Flutter will be denied — by design |
| Firestore composite indexes | **Partially implemented** (`GAP-10`) | Only 3 indexes in `firestore.indexes.json` (`learning_materials`, `mind_maps`, `learning_sessions`) | Compound queries on `sessions`, `transactions`, `pyq_reports`, `audit_events`, etc. risk `FAILED_PRECONDITION` in real Firestore |
| Firebase Cloud Storage (PYQ PDFs, media) | **Not implemented** (`SHR02-GAP-03`, `ADM10-GAP-02`) | `FIREBASE_STORAGE_BUCKET` unused; uploads go to local `local_data/uploads` | Flutter downloads/uploads via FastAPI HTTP; no direct Storage SDK |
| Google OAuth → eKLAVYA session | **Partially implemented** | Backend verifies Firebase ID token (`login_service.py:491`) → mints HS256 JWT | Flutter needs `google_sign_in` (+ Firebase Auth if ID token sourced from Firebase) — plugin approval required |
| Firebase Phone Authentication | **Not implemented** | Custom 6-digit OTP via `verification_service.py` + SMTP/email | Flutter uses backend OTP endpoints, not `firebase_auth` PhoneAuth |
| Push notifications (FCM) | **Not implemented** (`GAP-09`) | `push_notifications=true` rejected with `422` | Do not add `firebase_messaging` until backend FCM dispatcher exists |
| Local development fallback & snapshot | **Partially implemented** (`SHR02-GAP-02`/`04`/`05`) | `InMemoryFirestoreClient` + JSON snapshot | Useful for offline UI demos; **never** a substitute for staging Firestore tests |

---

## E. Architecture & Data-Flow Diagrams

### E.1 Trust Boundary & Initialization Flow

```mermaid
flowchart TD
    subgraph Clients["Untrusted Client Tier (No Service-Account Keys)"]
        WEB["React Web (axios)<br/>No firebase SDK"]
        FL["Flutter Android / iOS (Dio)<br/>No firebase_* SDK in MVP"]
    end

    subgraph Server["FastAPI Backend (Privileged Server Tier)"]
        INIT{"initialize_firebase()<br/>firebase_config.py:552"}
        ENV{"ENVIRONMENT ==<br/>'production'?"}
        ADMIN_FS["Cloud Firestore<br/>(Admin SDK bypasses rules)"]
        ADMIN_AUTH["Firebase Auth Admin<br/>create_user / update_user / verify_id_token"]
        MEM[("InMemoryFirestoreClient +<br/>InMemoryAuthClient<br/>local_data/in_memory_store.json")]
        IDT["Google Identity Toolkit REST<br/>accounts:signInWithPassword<br/>(FIREBASE_API_KEY)"]
    end

    subgraph GCP["Google Cloud / Firebase Project"]
        FS[("Cloud Firestore<br/>rules: allow read, write: if false")]
        FA["Firebase Authentication"]
    end

    WEB & FL -->|"HTTPS + Bearer HS256 JWT<br/>/api/* only"| Server
    INIT -->|"`FIREBASE_CREDENTIALS_PATH` file exists"| ADMIN_FS & ADMIN_AUTH
    INIT -->|"Missing / error"| ENV
    ENV -->|"Yes → raise RuntimeError<br/>(but caught at import :662!)"| INIT
    ENV -->|"No → loud warning"| MEM
    ADMIN_FS --> FS
    ADMIN_AUTH --> FA
    Server --> IDT
```

### E.2 Environment Behavior Matrix

| Environment | `ENVIRONMENT` | `FIREBASE_CREDENTIALS_PATH` | `TESTING_MODE` | Actual Storage / Auth Backend | Persistence Across Restart |
|---|---|---|---|---|---|
| **Default `pytest`** | `development` (forced by `conftest.py:18-30`) | Nonexistent path (forced) | `true` (header auth) | `InMemoryFirestoreClient` + `InMemoryAuthClient`, `IN_MEMORY_PERSIST=false` | No (per test session) |
| **Local dev (current `.env.example`)** | `development` | `config/firebase-credentials.json` (if present) | `false` | Real Cloud Firestore + Firebase Auth **if key file exists**; otherwise in-memory + JSON snapshot | Yes (Cloud) or ≤1s-throttled JSON snapshot |
| **Docker (`Dockerfile` as-is)** | **Unset** (`ADM16-GAP-01`) | Only if mounted/provided; `config/firebase-credentials.json` may be **baked into image** (`SHR02-GAP-01`) | Env-dependent | Silently falls back to in-memory snapshot inside container if key missing/invalid | **Unsafe** — container-local JSON shared/raced by 2 workers |
| **Staging / Production (target)** | `production` (fail-closed `ADM-21` Step 0.2) | Mounted secret file **outside** image layers (e.g., `/run/secrets/...`) | `false` | Real Cloud Firestore + Firebase Auth; refuses boot on missing/invalid credentials | Durable in Cloud Firestore |

---

## F. Configuration & Client Integration Contract

### F.1 Backend Environment Variables (Template Names Only — Never Commit Values)

| Variable | Defined In | Consumed By | Status / Rule |
|---|---|---|---|
| `FIREBASE_CREDENTIALS_PATH` | `.env.example:27` | `firebase_config.py:568` | **Canonical** path to service-account JSON file; must point to a mounted secret outside Docker image layers |
| `FIREBASE_SERVICE_ACCOUNT_PATH` | Code only (not in `.env.example`) | `firebase_config.py:568` | Legacy alias for `FIREBASE_CREDENTIALS_PATH` |
| `FIREBASE_PROJECT_ID` | `.env.example:30` | **None in `Backend/*.py`** | Documented but unused — pass explicitly to `initialize_app` / Storage / FCM when implemented (`SHR02-GAP-03`) |
| `FIREBASE_STORAGE_BUCKET` | `.env.example:31` | **None in `Backend/*.py`** | Documented but unused — must be passed as `storageBucket` for PYQ PDF/media Storage (`SHR02-GAP-03`) |
| `FIREBASE_API_KEY` | `.env.example:35` | `login_service.py:256-258` | Web API key used for Identity Toolkit `signInWithPassword`; backend-only in current architecture (not exposed to Flutter) |
| `IN_MEMORY_PERSIST` | Code (`:132`) | `_build_in_memory_clients` | Defaults to `"true"`; set `"false"` in tests |
| `IN_MEMORY_SNAPSHOT_DIR` | Code (`:135-138`) | `_build_in_memory_clients` | Defaults to `<Backend>/local_data`; stores `in_memory_store.json` |
| `GOOGLE_APPLICATION_CREDENTIALS` | Code / GCP convention | `utils/vertex_ai_client.py:201` | Used by Vertex AI client, **not** by `firebase_config.py` |
| `ENVIRONMENT` | `.env.example:42` | `firebase_config.py:549`, `token_service.py:80`, `auth_middleware.py:133` | Must be `production` in deployed containers (`ADM16-GAP-01`) |
| `TESTING_MODE` | `.env.example:88` | `core/security.py:97`, `conftest.py` | Must be `false` in any shared/deployed environment |

### F.2 How Flutter Uses Firebase-Backed Features (MVP vs. Optional Native SDK)

| Flutter Feature | MVP Mechanism (No Firebase SDK Needed) | If Native Firebase SDK Is Approved Later |
|---|---|---|
| Email/password login & registration | `POST /api/auth/login/email`, `/register/parent/email`, `/login/child` (`SHR-01`) | Keep backend JWT sessions; do not dual-store Firebase Auth sessions |
| Google Sign-In | Web-only today; Flutter has no Google button flow | Add `google_sign_in` (+ `firebase_core`/`firebase_auth` if using Firebase Auth ID tokens) → send `id_token` to `/api/auth/login/google` |
| Phone OTP verification | Backend `/verify/phone/send` & `/confirm` (6-digit code via backend) | `firebase_auth` Phone Auth requires SHA-1/SHA-256 + `google-services.json` + default-deny rules review |
| Firestore data (dashboards, tests, notebooks, plans) | FastAPI `/api/*` via `Dio` repositories | **Do not add `cloud_firestore` for reads** — `firestore.rules` denies all client access by design |
| Image / PDF upload (Snap & Solve, PYQ) | Multipart `POST` to FastAPI (`SHR-08`); backend validates & stores | Optional direct-to-Cloud-Storage resumable upload requires scoped Storage Rules + backend-issued signed URLs |
| Push notifications | Disabled (`422` on `push=true`, `GAP-09`) | Requires `firebase_messaging` + backend FCM token registry & dispatcher (post-MVP) |

---

## G. Firestore Data, Rules & Indexes Contract

### G.1 Data Types & Consistency Rules (Verified in Services)

| Concern | Observed Implementation | Required Standard for New/Fixed Code |
|---|---|---|
| **Timestamps** | Mixed: `google.cloud.firestore_v1.SERVER_TIMESTAMP` (`login_service.py:27, 104, 108`), ISO strings (`datetime.now(timezone.utc).isoformat()` in `hermes_agent_service.py:370`, `verification_service.py:426`, `superadmin_router.py:667`), and naive `datetime.utcnow()` | Write **UTC Firestore Timestamps** (`SERVER_TIMESTAMP` for server write time, timezone-aware `datetime` for app timestamps); read defensively (`Timestamp` → `datetime`, ISO `str` → parsed UTC, `None` → `null`) until legacy data is normalized (`SHR02-GAP-05`) |
| **Atomic counters & read-modify-write** | `get()` → Python arithmetic → `set()`/`update()` (e.g., `hermes_agent_service.py:366` `message_count + 2`, `award_xp`, chat caps); **0 uses of `db.transaction(`** | Use `db.transaction()` with `transaction.get()` + `transaction.update()` and `firestore.Increment` for counters (`SHR02-GAP-04`) |
| **Multi-document writes** | `db.batch()` in 3 places (`superadmin_router.py:486` unchunked loop, `micro_topic_service.py:166` **unchunked over all syllabus topics** `ADM11-GAP-02`, `hermes_agent_service.py:368`) | Chunk batches to ≤400 writes (Firestore hard limit 500); never batch unbounded syllabus seeds |
| **Ownership & relationships** | `children.parent_id`, `diagnostic_tests.student_id`, `transactions.account_id`, `subscriptions/{uid}` | Always resolve ownership from verified JWT principal (`SHR-01`), never from client-supplied `user_id` headers/body fields |
| **Soft delete / tombstones** | Flashcards use tombstone delete (`test_phase4_superadmin.py:199-201`); other collections hard-delete | Preserve existing per-collection conventions; never cascade-delete user data without owner approval |

### G.2 Security Rules (`firestore.rules`)

```text
service cloud.firestore {
  match /databases/{database}/documents {
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

- **Status:** **Fully implemented** as a deny-all baseline. Firebase Admin SDK on FastAPI bypasses rules; every authorization decision lives in FastAPI dependencies and services.
- **Change control:** Any proposal to let Flutter read a collection directly (e.g., realtime schedule sync) **must** add an ownership-scoped rule (`request.auth.uid == resource.data.student_id` or linked-parent lookup via `get()`), deploy to the test project, and pass `@firebase/rules-unit-testing` coverage **before** client rollout. Never change rules to `if true` for convenience.

### G.3 Indexes (`firestore.indexes.json`)

- **Currently defined (3):** `learning_materials (topic_id ASC, exam_type ASC, material_type ASC)`, `mind_maps (topic_id ASC, exam_type ASC)`, `learning_sessions (student_id ASC, session_date DESC)`.
- **Missing indexes required by documented `/api/*` queries (`GAP-10`, `PAR-19` §G.3, `ADM-21` §G.3):**

| Collection | Fields (order) | Needed By |
|---|---|---|
| `sessions` | `refresh_token_hash ASC` (+ `token_hash ASC` single-field) | `login_service.py:151, 624` |
| `verification_codes` | `email ASC, code_hash ASC, type ASC`; `phone ASC, code_hash ASC, type ASC` | `verification_service.py:306, 618` |
| `diagnostic_tests` | `student_id ASC, created_at DESC`; `status ASC, created_at DESC` | Student/Parent/Admin monitoring (`ADM04-GAP-04`) |
| `transactions` | `account_id ASC, created_at DESC`; `status ASC, created_at DESC` | Payment history & admin report (`ADM09-GAP-02`) |
| `pyq_reports` | `status ASC, created_at DESC` | Moderation queue (`ADM18-GAP-02`) |
| `audit_events` | `actor_id ASC, created_at DESC`; `target_id ASC, created_at DESC`; `outcome ASC, created_at DESC` | Audit log viewer (`ADM17-GAP-03`) |
| `questions` | `examId ASC, subjectId ASC, published ASC, createdAt DESC` | Question CMS (`ADM12-GAP-03`) |
| `report_schedules` | `parent_id ASC, child_id ASC` | Parent email schedules (`PAR13-GAP-01`) |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **MVP default — backend-only Firebase access (recommended):**
   - Do **not** add `firebase_core`, `cloud_firestore`, or `firebase_auth` for standard email/password login, dashboards, tests, notebooks, subscriptions, or Hermes AI. These work over HTTPS + JWT (`SHR-01`) with zero native Firebase configuration.
   - Keep all Firestore DTOs in Dart aligned with backend JSON (ISO-8601 UTC strings or epoch millis normalized by the API client), **never** Firestore `Timestamp` objects, since FastAPI serializes responses to JSON.
2. **Optional Firebase bootstrap (only when an approved feature requires it — `SHR02-GAP-06`):**
   - **Plugins:** `firebase_core` (required base), plus only the specific approved plugin (`firebase_auth` + `google_sign_in` for Google/Phone auth; `firebase_messaging` for FCM once `GAP-09` backend exists; `firebase_storage` only if direct uploads are approved).
   - **Android:** Register app ID `ai.eklavya.app` (`Android_App/android/app/build.gradle.kts:38`) in the Firebase project, place `google-services.json` in `Android_App/android/app/`, apply `com.google.gms.google-services` in `settings.gradle.kts` and `app/build.gradle.kts`, and add SHA-1/SHA-256 fingerprints (debug + release upload key).
   - **iOS:** Register the iOS bundle ID, place `GoogleService-Info.plist` in `ios/Runner/`, add `NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` (`GAP-05`), and configure URL schemes for Google Sign-In.
   - **Bootstrap:** Generate `lib/firebase_options.dart` via FlutterFire CLI (never hand-edit secrets), call `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` in `main.dart` before `runApp`, and gate initialization behind an environment flag so widget tests run without native Firebase channels.
3. **Secret hygiene:**
   - **Never** bundle `firebase-credentials.json` (Admin private key), `FIREBASE_API_KEY` backend env, Gemini keys, or Razorpay Key Secret in Flutter assets, `--dart-define`, or Dart code.
   - Client `google-services.json` / `GoogleService-Info.plist` contain public project identifiers (not Admin secrets), but must point to the correct environment project (`staging` vs `prod`) via build flavors.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Stop Docker credential/snapshot leakage (`SHR02-GAP-01` — P0):** Add `config/firebase-credentials.json`, `config/in_memory_store.json`, `**/firebase-credentials.json`, `**/in_memory_store.json`, and `*.json` key patterns (with explicit safe exceptions if needed) to `Backend/.dockerignore`; mount credentials at runtime via secret volume (`/run/secrets/firebase.json`); audit CI image history and **rotate the Firebase Admin service-account key** if an image was ever built with `config/firebase-credentials.json` present | Built image contains zero private keys or local user snapshots | Owner approval for key rotation |
| 2 | **Fail-fast Firebase initialization (`SHR02-GAP-02`, `ADM16-GAP-01`):** Remove the blanket `except Exception` swallow at `firebase_config.py:662-665` (re-raise in `production`/unset env unless `ALLOW_LOCAL_DEV_DEFAULTS=true`); set `ENVIRONMENT=production` in `Dockerfile`/`start-prod.sh`; pass `projectId` and `storageBucket` from validated settings into `initialize_app` | App refuses to boot in production without real Firestore; `/ready` reflects real backend | `ADM-21` Wave 0 Step 0.2 |
| 3 | **Harden Identity Toolkit password check (`SHR02-GAP-07`):** Add `timeout=(3.05, 10)` to `requests.post` in `login_service.py:259`; log warning (not `debug`) on network failure and fail closed (`503`) when Firebase verification is required rather than silently skipping | No hung workers; no silent auth downgrade | Step 2 |
| 4 | **Add transactional Firestore helper & fallback support (`SHR02-GAP-04`):** Implement `run_transaction` helper using `db.transaction()`; add a thread-safe `transaction()` implementation to `InMemoryFirestoreClient` (or run concurrency tests against Firestore emulator); refactor payment verify/reconcile, renewal stacking, `award_xp`, chat caps, and `system_config` updates to use transactions / `Increment`; chunk all `db.batch()` loops to ≤400 ops | Atomic read-modify-write across workers; zero lost updates | Steps 2–3; `ADM-21` Wave 0 |
| 5 | **Standardize timestamps & ship composite indexes (`SHR02-GAP-05`, `GAP-10`):** Normalize new writes to UTC Timestamps with defensive readers; add the §G.3 composite indexes to `firestore.indexes.json` and deploy to the **test** Firebase project first | Zero `FAILED_PRECONDITION` query errors in staging; deterministic ordering | Step 2 |
| 6 | **Wire Firebase Storage for uploads (`SHR02-GAP-03`, `ADM10-GAP-02`):** Configure `storageBucket`, move PYQ PDF/media persistence from container-local `local_data/uploads` to Cloud Storage (behind FastAPI) with signed retrieval URLs (`SHR-08`) | Uploaded files survive container restarts/redeploys | Step 2; owner approval |
| 7 | **(Optional, post-approval) Configure Flutter Firebase client SDKs (`SHR02-GAP-06`):** Add `firebase_core` + approved plugins, `google-services.json` / `GoogleService-Info.plist` per flavor, `firebase_options.dart`, and lazy init in `main.dart` | Native Google Sign-In / FCM / direct upload work only where approved | Steps 1–6; owner plugin approval |
| 8 | **Run Firebase integration test matrix (§J):** Verify default-deny rules, fail-fast boot, Docker image secret scan, transaction concurrency, index coverage, and restart persistence on isolated staging | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–7 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR02-T01` | Docker image secret & snapshot scan | CI build check | After `docker build ./Backend`, `find /app -name '*firebase-credentials*' -o -name 'in_memory_store.json'` returns **0 files**; no `PRIVATE KEY` string in image layers (`SHR02-GAP-01`) |
| `SHR02-T02` | Production boot without credentials | Docker + pytest | With `ENVIRONMENT=production` and missing/invalid credentials path, `from main import app` **fails immediately** (not on first request) and never initializes `InMemoryFirestoreClient` (`SHR02-GAP-02`) |
| `SHR02-T03` | Explicit local-dev fallback | Backend unit | With `ALLOW_LOCAL_DEV_DEFAULTS=true` and no credentials, app boots with `InMemoryFirestoreClient`, logs loud warning, and `/api/superadmin/overview` reports `storage_backend: "memory_fallback"` |
| `SHR02-T04` | Default-deny client Firestore rules | Emulator / rules test | Unauthenticated and authenticated client SDK reads/writes to `parents`, `children`, `transactions`, `sessions`, `questions` all return `PERMISSION_DENIED`; Admin SDK via FastAPI succeeds (`SHR02-T05`) |
| `SHR02-T05` | Client → FastAPI → Firestore round-trip | Staging integration | Student login → create notebook / submit test → FastAPI writes to test Cloud Firestore → fresh client reads identical data after FastAPI restart |
| `SHR02-T06` | Concurrent counter & payment updates | Concurrency test (2 workers) | 20 parallel XP/cap increments or duplicate Razorpay verify/webhook calls produce exact count / single activation with zero lost updates (`SHR02-GAP-04`) |
| `SHR02-T07` | Syllabus seed >500 topics | Backend test | Chunked batches complete without `400` batch-limit errors and without orphan partial state (`ADM11-GAP-02`) |
| `SHR02-T08` | Composite query index coverage | Staging Firestore | Every query in §G.3 executes with `200` (zero `FAILED_PRECONDITION` missing-index errors in backend logs) |
| `SHR02-T09` | Mixed legacy timestamp reads | Backend unit | Documents containing Firestore `Timestamp`, ISO-8601 strings, and `null` serialize consistently and sort chronologically (`SHR02-GAP-05`) |
| `SHR02-T10` | Identity Toolkit timeout & outage | Backend unit (mocked `requests.post`) | Slow Identity Toolkit (>10s) aborts cleanly; network failure never hangs worker and never silently bypasses required verification (`SHR02-GAP-07`) |
| `SHR02-T11` | Snapshot throttle & worker isolation | Local fallback test | `IN_MEMORY_PERSIST=false` writes nothing to disk; multi-worker staging uses Cloud Firestore (never container-local JSON) |
| `SHR02-T12` | Flutter bundle secret audit (if Firebase SDK added) | Release APK/IPA inspection | No Admin private key, Gemini key, or Razorpay secret in `lib/`, assets, or `--dart-define`; `google-services.json` matches target flavor |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR02-GAP-01` (P0 — Docker build bakes local Firebase Admin private key and user snapshot into image layers):**
   - **Evidence:** `Backend/Dockerfile:17` runs `COPY --chown=eklavya:eklavya . .`; `Backend/.dockerignore:1-15` omits `config/firebase-credentials.json` and `config/in_memory_store.json`; both files exist in `Backend/config/` (existence verified, contents not read).
   - **Impact:** Anyone with access to the built image or registry layers obtains full Firebase Admin privileges (bypassing all Firestore rules and Auth) plus local user data.
   - **Required fix:** Step 1 (`.dockerignore` exclusions + runtime secret mount + image-layer audit + key rotation if exposed).

2. **`SHR02-GAP-02` (P1 — Import-time `except Exception` swallows production Firebase initialization failure):**
   - **Evidence:** `firebase_config.py:575-579, 592-596` raises `RuntimeError` in production, but `:651-665` catches `Exception` at module import and defers initialization to first use; `Dockerfile`/`start-prod.sh` never set `ENVIRONMENT=production` (`ADM16-GAP-01`).
   - **Impact:** A misconfigured container boots "healthy" and either fails on first user request or silently serves ephemeral in-memory data.
   - **Required fix:** Step 2 (fail-fast at startup; fail-closed `ENVIRONMENT`).

3. **`SHR02-GAP-03` (P1 — `FIREBASE_STORAGE_BUCKET` & `FIREBASE_PROJECT_ID` are unused; Cloud Storage is never initialized):**
   - **Evidence:** `.env.example:30-31` defines both variables, but no `Backend/*.py` file reads them; `initialize_app(cred)` (`:588`) passes no options. PYQ PDFs are written to container-local disk (`ADM10-GAP-02`).
   - **Required fix:** Steps 2 & 6 (`SHR-08`).

4. **`SHR02-GAP-04` (P1 — Zero Firestore transactions in backend; fallback client lacks `transaction()`):**
   - **Evidence:** Grep for `\.transaction\(` across `Backend/` returns 0 matches; `InMemoryFirestoreClient` implements `batch()` (`firebase_config.py:446`) but not `transaction()`. Read-modify-write operations (e.g., `hermes_agent_service.py:366`, `award_xp`, payment reconcile, `system_config`) are non-atomic; `micro_topic_service.py:166-168` batches all syllabus topics without chunking.
   - **Required fix:** Step 4.

5. **`SHR02-GAP-05` (P2 — Mixed timestamp types, string-coerced fallback sorting, and missing composite indexes):**
   - **Evidence:** `SERVER_TIMESTAMP` (`login_service.py:27`), ISO strings (`hermes_agent_service.py:370`), and naive `datetime.utcnow()` coexist; `_query_stream` sorts via `str(value)` (`firebase_config.py:536-540`); `firestore.indexes.json` contains only 3 indexes (`GAP-10`).
   - **Required fix:** Step 5.

6. **`SHR02-GAP-06` (P1 — Flutter & Web have no Firebase client SDK or native config files):**
   - **Evidence:** `Android_App/pubspec.yaml:30-48` and `Frontend_Website/package.json:12-20` contain no Firebase packages; `google-services.json`, `GoogleService-Info.plist`, and `firebase_options.dart` are absent; `main.dart` does not initialize Firebase. Blocks native Google Sign-In, Firebase Phone Auth, FCM (`GAP-09`), and direct Storage SDK uploads (`GAP-05` for iOS photo permissions).
   - **Required fix:** Step 7 — only for owner-approved capabilities; keep Firestore access backend-mediated.

7. **`SHR02-GAP-07` (P2 — Identity Toolkit password check has no HTTP timeout and silently degrades on network errors):**
   - **Evidence:** `login_service.py:259-266` calls `requests.post(firebase_url, ...)` without `timeout`; `:273-275` catches generic `Exception` at `logger.debug` and continues.
   - **Required fix:** Step 3.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Use the **Firestore Emulator** (or an isolated test Firebase project) in CI for concurrency, index, and rules tests instead of relying solely on `InMemoryFirestoreClient`, whose query semantics differ from real Firestore.
- **Recommendation:** Adopt separate Firebase projects (or at minimum separate databases/keys) for `dev`, `staging`, and `production`, selected via Flutter build flavors and backend `ENVIRONMENT`.
- **Assumption (owner decision pending):** eKLAVYA remains **backend-mediated** for Firestore (default-deny rules preserved). Realtime listeners, if ever desired for live CBT proctoring or admin monitoring, should be added deliberately with scoped rules rather than opening collections.
- **Recommendation:** Add a CI step that runs `docker build` and scans the resulting image for `BEGIN PRIVATE KEY` and `in_memory_store.json` so `SHR02-GAP-01` can never regress.
