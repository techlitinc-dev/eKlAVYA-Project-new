# Documentation Rules & Module Template

## A. Document Information
- **Module ID:** MASTER-14
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `MASTER_INDEX.md`, `DOCUMENTATION_PROGRESS.md`
- **Source files analysed:** `Backend/`, `Frontend_Website/`, `Android_App/` (project-wide traceability standards)

---

## B. Authoring Rules (Mandatory)

1. **Documentation only:** Never write Flutter implementation code in `.md` files beyond small illustrative signatures/contracts where helpful. Never modify `Backend/`, `Frontend_Website/`, `Android_App/`, `firestore.rules`, or `firestore.indexes.json`.
2. **Source-traceable:** Every endpoint, field, screen, and business rule must cite an actual file path (and function/class/component name where applicable).
3. **No invention:** Never invent endpoints, Firestore fields, collections, or features. If a detail cannot be verified, write exactly:
   `NOT VERIFIED — requires further investigation.`
4. **Honest status classification:** Use only: **Fully implemented**, **Partially implemented**, **UI-only**, **Backend-only**, **Not implemented**, **Broken / inconsistent**.
5. **Separate facts from proposals:** Clearly label **Existing behavior** vs **Proposed Flutter behavior**, and **Confirmed issues** vs **Recommendations / Assumptions**.
6. **Preserve approved names:**
   - Student: `Diagnostic Tests`, `My Test Results & Analytics`
   - Parent: `Weekly Report & Daily Parent Briefings`
7. **DRY across personas:** Document shared infrastructure once in `04_SHARED_MODULES/` and link to it from persona modules.
8. **One module at a time:** After finishing a module, update `DOCUMENTATION_PROGRESS.md` to `READY FOR REVIEW`, summarize files created and open questions, and **stop for owner approval**.
9. **No secret leakage:** Never paste real API keys, JWT secrets, Firebase private keys, passwords, or tokens into documentation.

---

## C. Standard Module Template (Sections A–K)

Every persona module `.md` file must follow this structure (omit a subsection only when genuinely not applicable, stating why):

````markdown
# <Module Title>

## A. Module Information
- Module name / Persona / Module ID / Priority (P0–P3)
- Dependencies (other module IDs + shared modules)
- Current implementation status (Web / Backend / Flutter)
- Source files analysed (exact paths)

## B. Module Purpose
- Why it exists, problem solved, target user, expected outcome

## C. Existing Application Analysis
- React screens & components (paths + names)
- Existing routes (Web + Flutter GoRouter)
- Backend routers, services & business logic
- Firestore collections used
- External integrations (Gemini, Razorpay, SMTP, Firebase)

## D. Feature Inventory
| Feature | Description | User action | Expected behavior | Status | Backend dependency | Permission | Known gaps |

## E. Screen-by-Screen Documentation
For each Flutter screen:
1. Screen name & purpose
2. Entry point & navigation destinations
3. UI layout (header/app bar, cards, lists, bottom sheets)
4. Buttons & actions
5. Forms, input fields & validation rules
6. Loading / Empty / Error / Success states
7. Responsive behavior (phone / tablet) & accessibility (semantics, contrast, ≥48dp targets)
8. API calls triggered & data displayed
9. Permission / entitlement requirements

## F. API Documentation
| Method | Endpoint | Auth & role | Headers / params | Request body | Success response | Error responses | Screen | Failure behavior |
(Cite exact Pydantic request/response fields from `Backend/models/*.py` and the route handler in `Backend/routers/*.py`)

## G. Database Documentation
- Collections, verified fields & types, required/optional, relationships
- Read/write operations (performed by FastAPI, never directly by Flutter)
- Ownership & security rules

## H. Flutter Implementation Specification (No Code)
- Screens, widgets, Dart DTOs, remote data sources, repositories
- Riverpod providers/controllers, GoRouter routes/guards
- Validation, error mapping, reusable shared components

## I. Implementation Steps
| Step | Task | Expected output | Dependencies |
(Small, ordered, verifiable tasks: screen → DTO → data source → repository → provider → routing → states → API test → RBAC test → E2E)

## J. Testing & Acceptance Criteria
- Positive, negative, invalid input, empty data, API failure, network failure, 401/403, screen sizes, E2E workflow
- Objective pass/fail acceptance criteria

## K. Gaps and Recommendations
- Confirmed issues (with Gap IDs)
- API / UI mismatches, security & performance risks
- Recommendations & assumptions (clearly separated)
````

---

## D. Workflow Diagrams & Tables

- Use **Mermaid** (` ```mermaid `) for multi-step workflows, state machines, and sequence diagrams (especially auth refresh, CBT submit/poll, Razorpay verify/reconcile, SSE streaming, parent-child linking).
- Keep Mermaid syntax simple (`flowchart`, `sequenceDiagram`, `erDiagram`, `stateDiagram-v2`) and verify balanced code fences.
- Use tables for feature inventories, API mappings, validation rules, and test cases.

---

## E. Review & Approval Checklist (Before Marking `READY FOR REVIEW`)

- [ ] All Sections A–K present and populated with source-backed details.
- [ ] Every endpoint method + path matches `Backend/routers/` and `Backend/main.py` mount prefixes (and `/api/openapi.json` when running).
- [ ] Every Firestore field matches backend service/model code.
- [ ] Existing vs proposed behavior clearly distinguished.
- [ ] Loading, empty, error, success, responsive, accessibility, and RBAC states specified.
- [ ] Internal Markdown links resolve relative to the file's folder.
- [ ] `DOCUMENTATION_PROGRESS.md` updated (`READY FOR REVIEW`, Review Status `Pending`).
- [ ] Summary of files created and unresolved questions provided to the owner; **STOP** for approval.
