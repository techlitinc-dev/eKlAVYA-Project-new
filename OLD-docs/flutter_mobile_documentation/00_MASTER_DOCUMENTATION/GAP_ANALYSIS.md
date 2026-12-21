# Gap Analysis (Master)

## A. Document Information
- **Module ID:** MASTER-12
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `EXISTING_SYSTEM_ANALYSIS.md`, `PERSONA_OVERVIEW.md`
- **Source files analysed:** `Backend/core/security.py`, `Backend/routers/{payment,superadmin,parent_dashboard,diagnostic_test,marks}_router.py`, `Backend/data/subscription_plans.json`, `firestore.indexes.json`, `Frontend_Website/src/App.tsx`, `Android_App/pubspec.yaml`, `Android_App/ios/Runner/Info.plist`, `Android_App/lib/core/{design_system/tokens/colors.dart,session/session.dart}`, `Android_App/lib/features/payment/**`, `Android_App/lib/router/{routes,app_router}.dart`

---

## B. Priority Definitions

| Priority | Meaning |
|---|---|
| **P0 — Critical** | Security vulnerability, data loss, auth bypass, or complete platform blocker |
| **P1 — High** | Core persona workflow broken/missing or release-blocking defect |
| **P2 — Medium** | Partial functionality, UX/theme inconsistency, missing validation/metering/indexes |
| **P3 — Low** | Dead code cleanup, optional modules, non-critical polish |

---

## C. Confirmed Issues (Verified in Source Code)

| Gap ID | Priority | Title | Persona | Confirmed evidence | Required resolution |
|---|---|---|---|---|---|
| **GAP-01** | **P1** *(P0 if `/api/v1` ships as-is)* | **Dual-auth boundary mismatch** | All (architecture) | `/api/auth/login/*` issues custom HS256 JWT (`token_service.py`); `/api/v1/*` verifies Firebase ID tokens via `core/security.py:63-99` → `401` when `TESTING_MODE=false` | Keep mobile on canonical `/api/*` routes, or add Firebase custom-token exchange / unify backend verifier before using `/api/v1` |
| **GAP-02** | **P1** | **SuperAdmin portal missing in Flutter** | SuperAdmin | No `features/superadmin/`; no `/superadmin/*` routes; `Session` only has `isStudent: bool` (`session.dart:15`) | Add `AppRole.superAdmin`, admin session handling, and 8+ admin screens (Phase 4) |
| **GAP-03** | **P1** | **Student self-subscription UI missing in Flutter** | Student | Backend `_resolve_payer_scope` (`payment_router.py:82`) supports student payers; web has `/student/subscription`; Flutter `routes.dart` only has `/parent/subscription` | Add `/child/subscription`, More-sheet entry, and role-aware `SubscriptionPage` |
| **GAP-04** | **P1** | **Flutter payment client lacks status, history, cancel & reconcile** | Parent & Student | `payment_remote_data_source.dart` implements only `getPlans`, `createOrder`, `verifyPayment` | Add `/subscription/{uid}`, `/transactions/{uid}`, `/cancel/{uid}`, `/reconcile/{order_id}` + pending-order recovery |
| **GAP-05** | **P1 (iOS)** | **Missing iOS camera/photo permission strings** | Student (Snap & Solve) | `ios/Runner/Info.plist` lacks `NSCameraUsageDescription` & `NSPhotoLibraryUsageDescription` while `image_picker` is used | Add both keys before any iOS build |
| **GAP-06** | **P1 (Play release)** | **Google Play digital-goods billing policy review** | Student & Parent | `razorpay_flutter` sells digital subscriptions directly | Product/legal review on Play Billing requirement before Play Store submission |
| **GAP-07** | **P2** | **Flutter still uses dark Phase 03 theme** | All | `Android_App/lib/core/design_system/tokens/colors.dart` uses `#0B1026` bg & `#F5F6FA` text vs web Light Lavender Luxury `#F8F5FF` | Port `UI_DESIGN_SYSTEM.md` v3 tokens & soft-3D widgets to Flutter |
| **GAP-08** | **P2** | **Free-tier count limits advertised but unenforced** | Student & Parent | `subscription_plans.json` lists "1 diagnostic test" & "50 practice questions/month"; routes do not meter these counts | Enforce usage counters at route boundaries or align plan copy |
| **GAP-09** | **P2** | **Native voice briefing & push notifications absent** | Parent (& Student) | Web uses `speechSynthesis` (`en-IN`); Flutter has no `flutter_tts` or `firebase_messaging`; push toggle marked unavailable (GAP-051) | Add `flutter_tts` for voice briefings; keep push toggles disabled until FCM backend exists |
| **GAP-10** | **P2** | **Incomplete Firestore composite indexes** | All (cloud scale) | `firestore.indexes.json` defines only 3 indexes (`learning_materials`, `mind_maps`, `learning_sessions`) despite compound queries on submissions/reports/messages/transactions | Run staging queries on Cloud Firestore and add all required composite indexes |
| **GAP-11** | **P2** | **Untyped `dict` responses & dual error envelopes** | All (developer contract) | Many `superadmin`, `diagnostic-test` start/submit, `study-materials`, `targets` routes return `dict`; errors split between `{detail}` and `{error:{...}}` | Fixture-test defensive Dart DTOs; `ApiErrorMapper` must parse both shapes |
| **GAP-12** | **P2** | **Email report scheduling depends on optional SMTP config** | Parent | `POST /api/parent/reports/email-schedule` persists `report_schedules`/`delivery_logs`; actual delivery requires `SMTP_*` (`delivery_service.py`) | Surface delivery status honestly; configure SMTP in staging/prod before advertising scheduled emails |
| **GAP-13** | **P3** | **No OMR grading API** | Student | Mentioned in `app_router.dart:500` comment; no endpoint in `sathee_ai_router.py` | Keep out of scope unless backend endpoint is specified |
| **GAP-14** | **P3** | **SuperAdmin announcements & dynamic role editor absent** | SuperAdmin | No broadcast/announcement endpoint; roles are fixed JWT claims | Document as NOT IMPLEMENTED; do not build UI promising nonexistent APIs |
| **GAP-15** | **P3** | **No dedicated SuperAdmin audit-log list endpoint** | SuperAdmin | `audit_events` collection is written on admin actions, but no `GET /api/superadmin/audit-logs` route exists | Show recent audit entries from `/overview` if present, or mark full audit viewer blocked on backend API |
| **GAP-16** | **P3** | **Dead / deprecated code** | Web & Backend | `Frontend_Website/src/pages/SuperAdminPortal.tsx` (lazy-imported in `App.tsx:59-61` but never routed); unmounted `test_management_router.py`; deprecated `/api/ai/tutor/*`, `/api/hermes/quiz/attempt`, `/api/student/practice/quick`; unused Flutter `PlaceholderPage` | Do not reference in Flutter; clean up only with explicit owner approval |
| **GAP-17** | **P3** | **Unpinned `material_ui: any` dependency** | Flutter build | `Android_App/pubspec.yaml:48` | Pin exact version before release |
| **GAP-18** | **P3** | **General support ticketing absent** | Student & Parent | Only PYQ issue reporting (`POST /api/cpyqb/questions/{id}/report`) and password recovery exist | Provide honest support/FAQ screen without fake ticket submission |

---

## D. Recommendations & Assumptions (Not Confirmed Bugs)

| ID | Type | Recommendation / Assumption | Rationale |
|---|---|---|---|
| **REC-01** | Recommendation | Reuse the existing `Android_App/` codebase rather than starting a greenfield Flutter project | 47 pages, Dio auth interceptor, SSE client, design system, and 71 test files already exist |
| **REC-02** | Recommendation | Keep initial mobile release on canonical `/api/*` routes; defer `/api/v1` modules (Notes, Mindmaps, Planner, Scans, Calls) | Matches React web scope and avoids GAP-01 until backend auth is unified |
| **REC-03** | Recommendation | Prioritize **moderation & monitoring** over bulk CSV/PDF authoring in the SuperAdmin mobile UI | Small-screen ergonomics; full CMS remains on web |
| **REC-04** | Recommendation | Build shared `AnalyticsReportViewer`, `SubscriptionPlansPanel`, and `ScheduleViewer` with `readOnly` / `role` flags | Prevents Parent/Student/SuperAdmin logic drift |
| **ASSUME-01** | Assumption | Initial mobile release targets Android first, with iOS enabled once macOS signing & plist keys are configured | Repository is named `Android_App` and current host is Linux |
| **ASSUME-02** | Assumption | Parent accounts remain the default payer for family subscriptions, while Student self-purchase is supported as on web | Mirrors `_resolve_payer_scope` + `FeatureGatingService` |

---

## E. Gap Summary by Priority

| Priority | Count | Gap IDs |
|---|---:|---|
| **P0 — Critical** | 0 *(GAP-01 becomes P0 if `/api/v1` ships unresolved)* | — |
| **P1 — High** | 6 | GAP-01, GAP-02, GAP-03, GAP-04, GAP-05, GAP-06 |
| **P2 — Medium** | 6 | GAP-07, GAP-08, GAP-09, GAP-10, GAP-11, GAP-12 |
| **P3 — Low** | 6 | GAP-13, GAP-14, GAP-15, GAP-16, GAP-17, GAP-18 |
| **Total confirmed gaps** | **18** | — |
