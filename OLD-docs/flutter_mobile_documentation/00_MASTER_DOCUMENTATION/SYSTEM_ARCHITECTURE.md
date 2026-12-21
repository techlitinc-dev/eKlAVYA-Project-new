# System Architecture

## A. Document Information
- **Module ID:** MASTER-04
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PROJECT_OVERVIEW.md`, `TECHNOLOGY_STACK.md`
- **Source files analysed:** `Backend/main.py`, `Backend/routers/eklavya_registry.py`, `Backend/core/security.py`, `Backend/middleware/{auth_middleware,testing_auth,rate_limiter}.py`, `Backend/utils/firebase_config.py`, `Android_App/lib/core/{config,network,session}/*`, `firestore.rules`

---

## B. High-Level System Context

```mermaid
flowchart TB
    subgraph Clients["Client Applications"]
        Web["React Web App (Frontend_Website)<br/>Student · Parent · SuperAdmin"]
        Flutter["Flutter App (Android_App)<br/>Student · Parent (SuperAdmin planned)"]
    end

    subgraph FastAPI["FastAPI Backend (Backend/main.py)"]
        direction TB
        M1["CORS → RateLimit → no-store → RequestID → Observability → Safe Errors"]
        subgraph Routers["Routers"]
            Identity["Identity & Onboarding<br/>/api/auth/* · /verify/* · /api/onboarding/*"]
            StudentP["Student & Learning<br/>/api/hermes/* · /api/diagnostic-test/* · /api/schedule/*<br/>/api/student/* · /api/study-materials/* · /api/study-center/*"]
            MarksAI["MARKS & AI Hub<br/>/api/cpyqb/* · /api/custom-test/* · /api/notebook/*<br/>/api/rfc/* · /api/assignment/* · /api/targets/* · /api/ai-hub/*"]
            ParentP["Parent & Analytics<br/>/api/parent/* · /api/analytics/* · /api/syllabus/coverage/*"]
            Billing["Billing<br/>/api/payment/*"]
            Admin["Governance<br/>/api/superadmin/*"]
            V1["eKlAVYA v1 (unused by web)<br/>/api/v1/*"]
        end
    end

    subgraph External["External Platforms"]
        FBAuth["Firebase Authentication"]
        FS[("Cloud Firestore<br/>68 collections (Admin SDK only)")]
        Gemini["Google Gemini API"]
        RZ["Razorpay Orders & Webhooks"]
        SMTP["SMTP / Twilio (optional)"]
    end

    Web --> M1
    Flutter --> M1
    M1 --> Identity & StudentP & MarksAI & ParentP & Billing & Admin & V1
    Identity & Billing & Admin --> FBAuth
    Identity & StudentP & MarksAI & ParentP & Billing & Admin & V1 --> FS
    StudentP & MarksAI & ParentP --> Gemini
    Billing --> RZ
    RZ -. webhook .-> Billing
    Identity --> SMTP
```

---

## C. Backend Request Pipeline (`Backend/main.py`)

1. **CORS:** Explicit `CORS_ALLOWED_ORIGINS` in production; localhost + private-LAN regex in development (`main.py:176-193`).
2. **Rate limiting:** `RateLimitMiddleware` (`middleware/rate_limiter.py`, Firestore `rate_limits`).
3. **No-store:** `Cache-Control: no-store` on every `/api/*` response (`main.py:203-208`).
4. **Request ID & metrics:** `RequestIDMiddleware` stamps/echoes `X-Request-Id`; `ObservabilityMiddleware` records Prometheus metrics.
5. **Exception safety:** `core/errors.install_exception_handlers` + `global_exception_handler` return a safe `500 INTERNAL_ERROR` envelope with `request_id` — never stack traces (`main.py:221-263`).
6. **Router mounting:**
   - `auth_router` → `/api/auth`
   - `verification_router` → `""` (canonical) **and** `/api` (`include_in_schema=False`)
   - `login_router`, `simple_register_router` → `/api/auth`
   - `get_eklavya_routers()` (9 modules) → `/api/v1`
   - All other routers use their own `APIRouter(prefix=...)`.
   - `test_management_router` is **not registered** (GAP-013).

---

## D. Dual Authentication Architecture (Critical)

```mermaid
flowchart LR
    subgraph BoundaryA["Boundary A — Canonical Product APIs"]
        LoginA["POST /api/auth/login/email<br/>POST /api/auth/login/child<br/>POST /api/superadmin/login"]
        JWT["Custom HS256 JWT<br/>24h access · 30d refresh"]
        Rev["Firestore sessions/{sha256(token)[:32]}<br/>revoked == false (fail closed)"]
        PrincipalA["Principal dict / user_id<br/>+ parent-child ownership checks"]
        LoginA --> JWT --> Rev --> PrincipalA
    end
    subgraph BoundaryB["Boundary B — /api/v1/* Routers"]
        FB["Firebase Auth ID token<br/>(or X-User-* headers in TESTING_MODE only)"]
        Verify["firebase_admin.auth.verify_id_token()"]
        PrincipalB["Principal(user_id, role, name)<br/>require_roles(...)"]
        FB --> Verify --> PrincipalB
    end
```

- **Boundary A** (`middleware/testing_auth.get_verified_principal`, `auth_middleware.get_current_user`, `get_current_superadmin`) protects `/api/auth/*`, `/api/payment/*`, `/api/hermes/*`, `/api/parent/*`, `/api/diagnostic-test/*`, `/api/schedule/*`, `/api/cpyqb/*`, `/api/ai-hub/*`, `/api/superadmin/*`, etc.
- **Boundary B** (`core/security.get_current_principal`) protects all `/api/v1/*` routes.
- **Flutter rule:** Use Boundary A for all current product features. If `/api/v1` modules are ever added, attach a Firebase ID token via a dedicated interceptor (`FLUTTER_ARCHITECTURE` Phase 5).

---

## E. Flutter Client Architecture

```mermaid
flowchart TB
    subgraph Presentation["Presentation"]
        Pages["Pages (ConsumerWidget)<br/>features/<feature>/presentation/pages/"]
        Controllers["Riverpod Controllers<br/>Notifier / AsyncNotifier"]
    end
    subgraph Domain["Domain & Data Contracts"]
        Models["DTOs (@JsonSerializable)"]
        RepoI["Repository Interfaces"]
    end
    subgraph Data["Data Layer"]
        Remote["Remote Data Sources (Dio / SSE)"]
        RepoImpl["Repository Implementations"]
        Local["Local Stores (SecureStorage · SharedPreferences · CBT draft)"]
    end
    subgraph Core["Core Services"]
        Config["AppConfig (--dart-define)"]
        DioP["dioProvider + AuthInterceptor<br/>+ refreshDioProvider"]
        SSE["SseClient"]
        Sess["SessionManager + SessionEventBus"]
        Theme["EklavyaTheme + Glass/Soft3D Design System"]
    end
    Pages --> Controllers --> RepoI
    RepoImpl -. implements .-> RepoI
    RepoImpl --> Remote & Local & Models
    Remote --> DioP & SSE
    DioP --> Config & Sess
    Pages --> Theme
```

**Session isolation (`Android_App/lib/core/session/`):**
- Parent and Student sessions are stored under separate keys in `flutter_secure_storage` and never overwrite one another.
- `AuthInterceptor` performs **single-flight refresh per role** on `401`, retries once (`is_auth_retry`), and emits `SessionExpired(role)` on failure.
- GoRouter `redirect` (`app_router.dart:119-166`) blocks unauthenticated or wrong-role access to `/parent/*`, `/child/*`, and `/schedule/*`.

---

## F. Payment & Entitlement Flow

```mermaid
sequenceDiagram
    autonumber
    participant U as Student / Parent
    participant F as Flutter SubscriptionPage
    participant B as FastAPI /api/payment/*
    participant R as Razorpay
    participant D as Firestore
    U->>F: Select Premium plan
    F->>B: POST /create-order { plan_id }
    B->>B: _resolve_payer_scope(JWT) -> own uid & role
    B->>R: create_order(amount_paise, notes={parent_id: uid, plan_id})
    B->>D: pending transaction
    B-->>F: 201 { order_id, key_id (public), amount, currency }
    F->>R: Open checkout with key_id
    R-->>F: payment_id + signature
    F->>B: POST /verify { order_id, payment_id, signature }
    B->>B: HMAC-SHA256 + ownership + amount + captured check
    B->>D: subscriptions/{uid} (+ history) & completed transaction
    B-->>F: 200 SubscriptionDetails (active)
    F->>B: GET /api/hermes/entitlements
    B->>D: Student plan -> Parent plan -> Free
    B-->>F: Premium feature flags = true
```

---

## G. AI & Streaming Architecture

- **Preflight:** `services/ai_contract.require_provider` returns `503` before streaming headers or fake content when Gemini is unconfigured.
- **Entitlement gate:** `_gate_ai_feature` checks `ai_similar_questions` / `ai_rank_prediction` before execution (`403` on Free).
- **Metering:** `meter_usage` writes to `hermes_usage`.
- **Streaming:** `/api/ai-hub/chat/stream` returns `text/event-stream` (`X-Accel-Buffering: no`); Flutter consumes it via `core/network/sse_client.dart` with cancellation.

---

## H. Deployment & Environment Topology

| Environment | Backend storage | Auth mode | Payments | Mobile `EKLAVYA_BASE_URL` |
|---|---|---|---|---|
| Local dev / test | In-memory + JSON snapshot (or Firestore emulator) | `TESTING_MODE` optional (dev headers only for `/api/v1`) | Placeholder/synthetic or `rzp_test_` | `http://10.0.2.2:8000` / `http://localhost:8000` |
| Staging | Cloud Firestore | `TESTING_MODE=false`, strong `JWT_SECRET` | `rzp_test_...` | `https://staging-api...` + `rzp_test_...` |
| Production | Cloud Firestore (deny-all client rules) | `TESTING_MODE=false`, `JWT_SECRET` ≥ 32 chars, active session required | `rzp_live_...` | `https://api...` + `rzp_live_...` |
