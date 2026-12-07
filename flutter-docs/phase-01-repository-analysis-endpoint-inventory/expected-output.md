# Phase 01 — Expected Output & Sign-off

## Deliverables of this phase

1. `text.md` contains: repository analysis (§1–§8), the complete endpoint inventory with all
   eleven required fields per endpoint (§9), the endpoint traceability check (§10), the
   consolidated `BACKEND CHANGE REQUIRED` list (§11), and seed identities (§12).
2. `instructions.md` lets anyone re-verify the analysis against the live server.

## Verification checklist

- [x] `git log -1` prints `d8ab4917480c90a7c5c663f7fe6e8a726ce490f4`.
- [x] `Android_App/` and `Super_Admin/` confirmed to contain no application code.
- [x] Backend boots via `./run.sh backend` (with `TESTING_MODE=false` in `.env`); `GET /health` responds.
- [x] Live `/api/openapi.json` path list matches §9 (modulo the documented question_router absence).
- [x] Every router in `Backend/routers/` appears in §9 or §10.
- [x] Every endpoint row carries: Endpoint, Purpose, AuthN, AuthZ, Input, Validation, Success,
      Errors, Consumer, UI feature, Phase, Source.
- [x] §10 accounts for all 296 listed endpoints (286 mounted live + 6 unreachable question_router + 4 shadowed test_management); per-router row
      counts were mechanically counted from the §9 tables.
- [x] Flutter-consumed set = 59 endpoints; superadmin set = 16 (`demo-session` excluded).
- [x] §11 lists every gap encountered later in phases 04–13 (16 items), each with file:line evidence.

## Traceability summary (must match §10)

| Classification | Count | Where integrated |
|---|---|---|
| flutter (consumed by Flutter app) | 59 | Phases 04–11 |
| superadmin (consumed by superadmin panel) | 16 | Phase 12 |
| web (existing Frontend_Website; not re-documented) | 65 | — |
| internal (health, RAG, v1 playground, seeding) | 108 | — |
| unused (shadowed, unmounted, mock, or out-of-workflow) | 48 | — |
| **Total** | **296** | |

## Verification & drift gap log

1. **`study_center_router.py` drift resolved**: The live backend mounts `study_center_router` at `/api/study-center` (11 endpoints), which was present in `Backend/routers/study_center_router.py` and mounted in `Backend/main.py:325` but initially omitted from the inventory. It has been integrated into §9.3 and accounted for in §10 under `unused` (out of required Flutter/superadmin scope).
2. **`TESTING_MODE` boot issue verified (Gap #13)**: The shipped `.env.example` line 244 set `TESTING_MODE=true`, causing `vector_search_router.py` to fail importing `get_current_user` from `testing_auth`. Setting `TESTING_MODE=false` in `Backend/.env` as prescribed in Gap #13 allowed clean boot and `/health` response.
3. **OpenAPI Path expansion**: Replaced relative paths `…/embeddings/*` with canonical `/api/vector-search/embeddings/*` to achieve 100% mechanical agreement with the live `/api/openapi.json` spec.

## Sign-off rule

A later phase may be started only when every box above is checked. If the running backend
disagrees with this document, fix the document and record the drift; if the drift is a genuine
backend defect, append it to §11 with file:line evidence.
