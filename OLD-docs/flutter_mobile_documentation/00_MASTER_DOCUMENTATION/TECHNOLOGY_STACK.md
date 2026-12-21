# Technology Stack

## A. Document Information
- **Module ID:** MASTER-05
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PROJECT_OVERVIEW.md`
- **Source files analysed:** `Backend/main.py`, `Backend/requirements.txt` *(where present)*, `Backend/services/token_service.py`, `Backend/utils/{firebase_config,gemini_client}.py`, `Frontend_Website/package.json`, `Android_App/pubspec.yaml`, `Android_App/android/app/build.gradle.kts`

---

## B. Backend Stack (`Backend/`)

| Layer | Technology | Verified details / source |
|---|---|---|
| Language | Python 3.14 (local venv `Backend/venv_linux`) | FastAPI + Pydantic v2 |
| Web framework | FastAPI | `docs_url="/api/docs"`, `redoc_url="/api/redoc"`, `openapi_url="/api/openapi.json"` (`main.py:170-172`) |
| ASGI server | Uvicorn | Started via `Backend/main:app` |
| Validation | Pydantic v2 | 361 `BaseModel` classes (`field_validator`, `model_validator`, `EmailStr`) |
| Auth (Boundary A) | Custom JWT (`PyJWT`) | HS256, access `86400s` (24h), refresh `2592000s` (30d), Firestore `sessions` revocation (`services/token_service.py`) |
| Auth (Boundary B) | Firebase Admin Auth | `firebase_admin.auth.verify_id_token()` for `/api/v1/*` (`core/security.py`) |
| Password hashing | `utils/password_utils.py` | Server-side bcrypt hashing |
| Database | Cloud Firestore (`firebase-admin`) | 68 collections; in-memory + JSON snapshot fallback (`utils/firebase_config.py`) |
| Repository (v1) | `repositories/{base,firestore}.py` | `app.state.repository` used by `/api/v1/*` routers |
| AI provider | Google Gemini API | `utils/gemini_client.py`, `utils/mock_gemini_client.py`, SSE `StreamingResponse` |
| Payments | Razorpay Orders API + HMAC-SHA256 | `services/razorpay_client.py`, `services/payment_service.py`, webhooks |
| Email / SMS | SMTP (`smtplib` SSL) & Twilio HTTP | `services/delivery_service.py` — env-configured, fails honestly when absent |
| Observability | Prometheus + `X-Request-Id` | `/health`, `/ready`, `/metrics`, `ObservabilityMiddleware`, `RateLimitMiddleware` |

---

## C. Flutter Mobile Stack (`Android_App/`)

From `Android_App/pubspec.yaml` (`version: 1.0.0+1`, Dart SDK `^3.13.7`):

| Category | Package | Version | Role |
|---|---|---|---|
| State management | `flutter_riverpod` | `^3.4.3` | Providers, `Notifier`/`AsyncNotifier`, dependency injection |
| HTTP client | `dio` | `^5.11.1` | REST calls, interceptors, multipart uploads, streaming SSE |
| Routing | `go_router` | `^18.1.3` | Declarative routes, `ShellRoute`, role-based `redirect` |
| Secure storage | `flutter_secure_storage` | `^11.2.0` | JWT access/refresh tokens in Keystore / Keychain |
| Local preferences | `shared_preferences` | `^2.5.6` | Non-sensitive settings, pending order IDs |
| Serialization | `json_annotation` + `json_serializable` + `build_runner` | `^4.12.0` / `^6.15.2` / `^2.17.1` | Type-safe DTOs |
| UI kit | `material_ui` | `any` *(pin before release)* | Widget library used across existing pages (`import 'package:material_ui/material_ui.dart'`) |
| Icons | `cupertino_icons` | `^1.0.8` | iOS-style icons |
| Math / LaTeX | `flutter_math_fork` | `^0.7.2` | Renders KaTeX/LaTeX equations in questions & AI answers |
| Images | `image_picker`, `cached_network_image` | `^1.1.2`, `^4.0.6` | Snap & Solve camera/gallery + cached media |
| Payments | `razorpay_flutter` | `^1.3.7` | Native Razorpay checkout sheet |
| Testing | `flutter_test`, `integration_test`, `mocktail` | SDK / `^1.0.5` | Unit, widget, integration tests |
| Linting | `flutter_lints` | `^6.0.0` | Static analysis (`analysis_options.yaml`) |

**Not currently included (do not assume present):**
- `firebase_auth` / `firebase_core` / `cloud_firestore` / `firebase_messaging` — not in `pubspec.yaml`.
- `flutter_tts` — web voice briefing uses browser `speechSynthesis`; native TTS requires adding a package.
- `freezed` / `bloc` — project standard is Riverpod + `json_serializable`.

---

## D. React Web Stack (`Frontend_Website/`)

| Category | Technology | Version |
|---|---|---|
| UI framework | React + React DOM | `^19.0.0` |
| Language | TypeScript | `~5.6.2` |
| Build tool | Vite + `@vitejs/plugin-react` | `^6.0.5` |
| Styling | Tailwind CSS v4 (`@tailwindcss/vite`) + CSS variables (`src/styles/tokens.css`) | `^4.0.0` |
| Routing | `react-router-dom` | `^7.1.1` |
| HTTP | `axios` | `^1.7.9` |
| Icons | `lucide-react` | `^0.469.0` |
| Math / sanitization | `katex`, `dompurify` | `^0.16.11`, `^3.4.18` |

---

## E. External Services & Configuration

| Service | Configuration keys (server-side unless noted) | Mobile exposure |
|---|---|---|
| Firebase | `FIREBASE_CREDENTIALS_PATH` / `FIREBASE_SERVICE_ACCOUNT_PATH` | Google Sign-In / Firebase Auth ID token only if `/api/v1` or Google login is used |
| JWT | `JWT_SECRET` (or `JWT_SECRET_KEY`) | **Never on device** |
| Gemini | `GOOGLE_API_KEY`, `MOCK_PROVIDERS`, `HERMES_MOCK` | **Never on device** |
| Razorpay | `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET` | Only **public** `RAZORPAY_KEY_ID` via `--dart-define` (and `key_id` from `/create-order`) |
| Email / SMS | `SMTP_*`, `TWILIO_*` | **Never on device** |
| Backend URL | `EKLAVYA_BASE_URL` (`--dart-define`) | Debug: `http://10.0.2.2:8000` (Android), `http://localhost:8000` (iOS); Release: mandatory HTTPS |

---

## F. Version & Compatibility Risks

1. **`material_ui: any`** in `Android_App/pubspec.yaml:48` is unpinned — pin an exact version before release to avoid breaking builds.
2. **Java 17** is required by `Android_App/android/app/build.gradle.kts:33-34`.
3. **Low-RAM / older Android:** Heavy `BackdropFilter` blur must fall back to opaque `#FBF9FF` surfaces on Android < 12 or low-RAM devices (Phase 03 glass rule).
4. **iOS permissions:** `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` must be added to `ios/Runner/Info.plist` before using `image_picker`.
