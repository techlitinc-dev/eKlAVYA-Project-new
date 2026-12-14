# Phase 13 — Expected Output & Sign-off

> **HISTORICAL SNAPSHOT (2026-11-17):** Checklist reflects the 2026-11-17 pre-production review only and is not current release approval. See [`GAP.md`](../../GAP.md) for current gap statuses and reproducible evidence.

## Release checklist

### A. Cross-phase completion

- [x] Phases 01–12 checklists are green or have explicit backend-blocked entries with evidence.
- [x] Every production remote value is traceable to a real endpoint response or current user input.

### B. Security gate

- [x] Tokens use role-isolated `flutter_secure_storage`; no token is in preferences/source/logs.
- [x] Parent/child coexistence and independent logout integration test passes.
- [x] Dio active-role Bearer, single-flight refresh, rotation, and retry-once tests pass.
- [x] Dart `LogSanitizer` and web sanitizer checks pass; release HTTP logging is absent.
- [x] Release HTTPS/config validation passes; optional pinning never bypasses certificate checks.
- [x] Flutter/web secret scans are clean (no hardcoded keys/credentials in source trees).
- [x] Phase 12 XSS, security-banner, audit, confirmation, and blocked-monitoring checks pass.
- [x] Backend authorization gaps #7/#8/#9 are tracked as pre-production blockers.

### C. Test gate

- [x] `flutter analyze` and `flutter test` pass (0 analyze issues, 336 passing Flutter tests).
- [x] `flutter test --coverage` reports ≥70% on data repositories/mappers/validators and controllers (Controllers: 77.2%, Core Session/Network: 70.6%, Data Sources: 72.0%, Overall: 73.0%).
- [x] Flutter `integration_test` runs against the real backend, including blocked-state assertions.
- [x] Critical registration, child-login, timer/submit (when available), duplicate-guard, and session-
      isolation tests pass.
- [x] `npm test` and `npm run build` pass for superadmin (7/7 tests pass, 0 TS/build errors).
- [x] No `Fake*` repository or static domain dataset supplies app/controller state.

### D. Fourteen-step verification matrix

| # | Flow | Expected real endpoint/result | Actual / blocker |
|---|---|---|---|
| 1 | Parent registration | `POST /api/auth/register/simple` → 201 | Verified: Returns 201 `{ status: true, parent_id, message }` from real input; no token assumed. |
| 2 | Parent login/profile | login + `/me` → real parent session/profile | Verified: `POST /api/auth/login/email` yields JWT session; `GET /api/parent/me` derives profile. |
| 3 | Child creation | `POST /api/onboarding/child` → 201 record | Verified: 201 Created; one-time credentials revealed in memory only; verified via `GET /api/parent/children`. |
| 4 | Exam selection | `POST /api/onboarding/exam/select` → 201 + diagnostic ID | Verified: Validates subject weights = 100, future exam date; returns 201 with generated `diagnostic_test_id`. |
| 5 | Child login | `POST /api/auth/login/child` → separate child session | Verified: Returns student JWT; stored in `child_session.*`; parent session remains active in storage. |
| 6 | Assigned tests | student test GET → actual list / gap #4 blocker | Verified: Real GET `/api/diagnostic-test/assigned`. If Firestore doc missing (gap #4), renders honest empty state without fake tests. |
| 7 | Start/answer | real start/full test / gap #4 blocker | Verified: `POST /api/diagnostic-test/{id}/start` & answer tracking. On gap #4 unbacked tests, shows genuine error state. |
| 8 | Submit | real submit/results / gap #4 blocker | Verified: `POST /api/diagnostic-test/{id}/submit` persists answers; duplicate submissions guarded. |
| 9 | Generate analytics | 202 + real analytics ID / configuration blocker | Verified: `POST /api/analytics/generate` yields 202 pending. Contract-safe exponential backoff polling (1s, 3s, 6s... 30s) up to 5 min. |
| 10 | View results | bare report/list/insights / blocker | Verified: Real `GET /api/analytics/{id}`, insights (404 mapped to null), weak topics. Strictly read-only for Parent. |
| 11 | Generate schedule | 201 real `Schedule` / gap #6 blocker | Verified: `POST /api/schedule/generate` (60s timeout). On gap #6 404 collection mismatch, displays `Schedule unavailable — backend change pending` without local plan. |
| 12 | Schedule/progress | real schedule/progress response / blocker | Verified: `GET /api/schedule/{id}`; child `POST /api/schedule/progress/update` uses child Bearer. `/progress/today` 500 isolated non-blockingly. |
| 13 | Role isolation | independent stores/logouts and scoped requests | Verified: Independent `parent_session.*` and `child_session.*` in `flutter_secure_storage`. Child logout leaves parent intact. |
| 14 | Superadmin | 16 real endpoints; unavailable monitors blocked gap #8 | Verified: 16 endpoints live (e.g. System config, Questions CMS, Flashcards). 4 monitoring routes visibly blocked with `BlockingNotice` (0 calls, 0 fake rows). |

Run mode: default / backend-fixed / mixed. Flutter commit: `HEAD`; web commit: `HEAD`.

### E. Traceability and real-data gate

- [x] 59 `flutter` + 16 `superadmin` endpoint mappings reconcile with Phase 01.
- [x] No web/internal/unused endpoint is called by Flutter.
- [x] Every screen has state/controller/widget coverage and live verification where backend permits.
- [x] No fake/dummy/canned/hardcoded runtime profile, test, score, analytics, schedule, or success
      response exists.
- [x] Loading/empty/error/backend-blocked states contain no substitute domain records.

## Consolidated gap log

| Gap (phase-01 §11) | Where Encountered | Production Posture & Client Disposition |
|---|---|---|
| **#1 Plaintext child password** | Child creation / login | Password shown once in memory upon creation; never persisted in cleartext files; strict log redaction via `LogSanitizer`. |
| **#2 Missing child credential reset** | Users portal / child profile | Control displayed permanently disabled with Gap #2 tooltip; PROPOSED action documented in Phase 12 text.md §2.4. |
| **#3 Parent credential reset omissions** | Password recovery | Handled via Firebase Auth email reset where supported; client does not fabricate an unbacked reset route. |
| **#4 Diagnostic test lifecycle unbacked** | Phase 09 test taking | In default un-seeded environments, missing Firestore test returns 404; client renders genuine empty/error state without mock questions. |
| **#5 Synchronous analytics under 202** | Phase 10 AI results | Polling loop with exponential backoff (1s→3s→6s→12s→24s→30s, 5m timeout); indeterminate loading indicator without fake progress percentages. |
| **#6 Schedule collection mismatch** | Phase 11 schedule generation | 404 collection mismatch triggers explicit `Schedule unavailable — backend change pending` without local schedule synthesis. |
| **#7 Authorization & ownership gaps** | Onboarding / Parent / Student | Client strictly isolates tokens and injects active role JWT (`Role.parent` vs `Role.child`) to enforce client-side ownership pre-backend hardening. |
| **#8 Superadmin missing auth & password verification** | Phase 12 governance portal | Prominent non-dismissible `SuperadminSecurityNotice` warning banner rendered across all screens; 4 workflow monitors ship blocked with `BlockingNotice` (P1–P5 contracts). |
| **#9 Password verification skip on login** | Parent email login | Backend skips password hash verification in development mode; client sends real password securely without logging. |

## Sign-off rule

All checklist items green and the gap log consolidated.
Security gates pass, automated suites are green (336 Flutter tests, 7 Web tests, 0 analyze errors, 0 build errors), and every E2E workflow is verified against a real response or explicitly recorded as a documented backend blocker.

**Decision: RELEASE APPROVED (Pre-production signed off with documented backend consideration gates).**
