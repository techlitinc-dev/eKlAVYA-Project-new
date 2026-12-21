# eKlAVYA – Mentor AI · Flutter Mobile Documentation

**Purpose:** Persona-wise, modular, source-traceable documentation for building the eKlAVYA Flutter mobile application (Android & iOS) on top of the **existing FastAPI backend and Firebase/Firestore database**.

**Execution mode:** Documentation only. No Flutter implementation code is written in this phase, and no existing frontend or backend files are modified.

---

## Documentation Workflow (Strict Phase Gates)

| Phase | Scope | Folder | Gate |
|---|---|---|---|
| **Phase 1** | Project analysis & master documentation | `00_MASTER_DOCUMENTATION/` | **Current phase — awaiting user approval** |
| **Phase 2** | Student persona modules (one at a time) | `01_STUDENT_DOCUMENTATION/` | Starts only after Phase 1 approval |
| **Phase 3** | Parent persona modules (one at a time) | `02_PARENT_DOCUMENTATION/` | Starts only after Student modules approved |
| **Phase 4** | SuperAdmin persona modules (one at a time) | `03_SUPERADMIN_DOCUMENTATION/` | Starts only after Parent modules approved |
| **Phase 5** | Shared modules & Flutter architecture | `04_SHARED_MODULES/`, `05_FLUTTER_ARCHITECTURE/` | Starts only after persona modules approved |
| **Phase 6** | QA, security verification & Android/iOS release | `06_QA_AND_RELEASE/` | Final documentation phase |

> Only the project owner can mark a module **APPROVED** in `00_MASTER_DOCUMENTATION/DOCUMENTATION_PROGRESS.md`.

---

## Start Here

1. Read `00_MASTER_DOCUMENTATION/MASTER_INDEX.md` for the full navigation map.
2. Read `00_MASTER_DOCUMENTATION/EXISTING_SYSTEM_ANALYSIS.md` for feature-by-feature implementation statuses across Web, Backend, and Flutter.
3. Read `00_MASTER_DOCUMENTATION/PERSONA_OVERVIEW.md` and `00_MASTER_DOCUMENTATION/MODULE_ROADMAP.md` for persona boundaries and build order.
4. Review `00_MASTER_DOCUMENTATION/GAP_ANALYSIS.md` for confirmed gaps (dual auth, missing SuperAdmin mobile UI, Student self-subscription UI, iOS camera keys, etc.).
5. Check `00_MASTER_DOCUMENTATION/DOCUMENTATION_PROGRESS.md` for live module status.
6. Read `00_MASTER_DOCUMENTATION/DOCUMENTATION_RULES.md` before authoring or reviewing any module document.

---

## Authoritative Source References

To keep every field traceable without duplicating thousands of lines:

- **Live OpenAPI schemas (337 route bindings, request/response models):** `http://localhost:8000/api/docs` and `http://localhost:8000/api/openapi.json` (`Backend/main.py:170-172`), backed by `Backend/routers/*.py` and `Backend/models/*.py`.
- **Firestore collections, rules, and indexes:** `../../firestore.rules`, `../../firestore.indexes.json`, and `Backend/utils/firebase_config.py`.
- **Web Light Lavender Luxury design tokens:** `../../UI_DESIGN_SYSTEM.md` and `Frontend_Website/src/styles/tokens.css`.

---

## Architecture Rules (Non-Negotiable)

- Reuse the existing FastAPI backend, Firebase Authentication, and Firestore integration.
- Never replace the backend with a Firebase-only client architecture (`firestore.rules` denies all direct client reads/writes).
- Never create duplicate backend endpoints, bypass backend authorization, or unlock Premium from client state alone.
- Never embed `JWT_SECRET`, Firebase service-account JSON, Razorpay `KEY_SECRET`, or Gemini `GOOGLE_API_KEY` in Flutter.
- Keep Student, Parent, and SuperAdmin sessions, routes, and permissions strictly separated.
