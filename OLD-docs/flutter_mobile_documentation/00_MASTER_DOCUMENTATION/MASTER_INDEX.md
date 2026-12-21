# Master Documentation Index

**Phase:** 1 — Project Analysis & Master Documentation
**Status:** READY FOR REVIEW (awaiting owner approval before Phase 2)

---

## 1. Master Documents (`00_MASTER_DOCUMENTATION/`)

| File | Purpose |
|---|---|
| `MASTER_INDEX.md` | Navigation map for all master, persona, shared, architecture, and QA documents |
| `PROJECT_OVERVIEW.md` | Product vision, objectives, platforms, roles, mobile scope, approved display names |
| `EXISTING_SYSTEM_ANALYSIS.md` | Source-traced analysis of Web, Backend, and Flutter + feature status classification |
| `SYSTEM_ARCHITECTURE.md` | End-to-end architecture, dual-auth boundary, API/payment/AI flows (Mermaid) |
| `TECHNOLOGY_STACK.md` | Verified versions and responsibilities across Flutter, FastAPI, Firebase, AI, Razorpay |
| `DATABASE_OVERVIEW.md` | Firestore access model, 68 collections grouped by domain, ownership, indexes |
| `API_OVERVIEW.md` | All 337 route bindings grouped by router, auth tier, conventions, error envelopes |
| `AUTHENTICATION_AND_AUTHORIZATION.md` | Login/register/OTP, JWT lifecycle, revocation, RBAC, parent-child ownership |
| `PERSONA_OVERVIEW.md` | Student, Parent, SuperAdmin (+ backend-only Teacher) journeys & permissions |
| `MODULE_ROADMAP.md` | Modular documentation & implementation sequence across Phases 1–6 |
| `CROSS_PERSONA_FEATURES.md` | Features spanning multiple personas (linking, tests, schedules, billing, briefings) |
| `GAP_ANALYSIS.md` | Confirmed issues vs recommendations/assumptions, prioritized P0–P3 |
| `DOCUMENTATION_PROGRESS.md` | Live module-by-module documentation & review tracker |
| `DOCUMENTATION_RULES.md` | Mandatory module template (Sections A–K), naming, traceability & review rules |

---

## 2. Planned Folder Structure (Populated in Later Phases)

> **Phase gate:** Folders `01_` through `06_` are intentionally **not populated yet**. Each module will be authored one at a time after explicit approval, following `MODULE_ROADMAP.md`.

```text
docs/flutter_mobile_documentation/
├── README.md
├── 00_MASTER_DOCUMENTATION/          # Phase 1 (this phase)
├── 01_STUDENT_DOCUMENTATION/         # Phase 2 (25 files: 00–24)
├── 02_PARENT_DOCUMENTATION/          # Phase 3 (21 files: 00–20)
├── 03_SUPERADMIN_DOCUMENTATION/      # Phase 4 (23 files: 00–22)
├── 04_SHARED_MODULES/                # Phase 5 (11 files)
├── 05_FLUTTER_ARCHITECTURE/          # Phase 5 (9 files)
└── 06_QA_AND_RELEASE/                # Phase 6 (10 files)
```

### Adjustments to the Proposed Module List (Based on Actual Source Code)

| Proposed module | Adjustment | Evidence |
|---|---|---|
| Student Registration | Documented inside `01_STUDENT_AUTHENTICATION.md` as **parent-created / onboarding-created**, not open self-registration | `Backend/routers/parent_dashboard_router.py` (`/api/parent/children/create`), `child_router.py` |
| Student Attendance | **Not a standalone module** — no attendance API exists; covered as daily activity/streak/heatmap in `02_STUDENT_DASHBOARD.md` & Parent `09_PARENT_ATTENDANCE_AND_ACTIVITY.md` | `GET /api/targets/heatmap`, `GET /api/hermes/parent/overview` (`active_days`) |
| Student Help & Support / Parent Support | No ticketing/chat-support API exists; document honest support surface (PYQ issue reporting `POST /api/cpyqb/questions/{id}/report`, password recovery, operator contact) | `Backend/routers/marks_router.py`, `login_router.py` |
| SuperAdmin Announcements | **Not implemented in backend** — document as NOT IMPLEMENTED; existing notification settings are parent-scoped only | `Backend/routers/parent_dashboard_router.py` (`/notifications/settings`) |
| Teacher persona | Backend-only (`/api/v1/teacher/*`, 5 endpoints); no web or Flutter UI. Kept out of the 3 primary personas; noted as future scope | `Backend/routers/teacher_router.py` |
| `/api/v1` Notes, Mindmaps, Planner, Scans, Speech, Simulated Calls | Backend-only (repository-backed); not used by React web. Documented in `GAP_ANALYSIS.md` & `API_OVERVIEW.md`, optional Phase 5+ scope | `Backend/routers/eklavya_registry.py` |

---

## 3. Authoritative Source References

| Reference | Location |
|---|---|
| Live OpenAPI schemas (337 route bindings, DTOs) | `http://localhost:8000/api/docs` · `http://localhost:8000/api/openapi.json` (`Backend/main.py:170-172`) |
| Backend endpoint & business-logic source | `Backend/routers/*.py`, `Backend/services/*.py`, `Backend/models/*.py` |
| Firestore rules & composite indexes | `../../../firestore.rules` · `../../../firestore.indexes.json` · `Backend/utils/firebase_config.py` |
| Web design system (Light Lavender Luxury v3) | `../../../UI_DESIGN_SYSTEM.md` · `Frontend_Website/src/styles/tokens.css` |
