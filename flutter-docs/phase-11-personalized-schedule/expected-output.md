# Phase 11 — Expected Output & Sign-off

## Deliverables

Flutter real schedule generation, shared parent/child viewers, day details/progress, history, and
regeneration with role-correct sessions.

## Automated checks

- [x] `flutter analyze` and `flutter test` pass.
- [x] Exact request/response coverage includes nullable current schedule and all consumed endpoints.
- [x] Generate uses actual analytics ID, exam date, and 2–8 hours; only one request is in flight.
- [x] 201 renders returned schedule; 404/500 produces no local schedule.
- [x] Parent/child calls carry their own role tokens and real scoped IDs.
- [x] Null schedule/history and empty enrichment render genuine empty states.
- [x] Child progress success uses response/refetch; failure does not claim completion.
- [x] Today 500 is non-blocking and produces no substitute tasks.
- [x] History/regeneration use actual schedule IDs/current day; invalid paused/DELETE is unused.
- [x] Accessibility and long-wait announcements pass.

## Required demos

Current backend: record real auth/Gemini/collection failures and confirm unavailable UI contains no
plan. Backend-fixed environment: generate from actual analytics, view parent/child schedules, update
child day progress, verify summary/refetch, and inspect real history/regeneration responses.

## Real-data audit

- [x] No hardcoded analysis option, schedule/day/topic/resource, progress, history, or success result.
- [x] No fake job progress or local schedule-generation algorithm.
- [x] Only current user form input originates locally before mutation.

## Gap log

| Gap | Handling |
|---|---|
| #5-adjacent today crash/invalid status | Optional failure isolation; do not use paused |
| #6 collection mismatch | Backend-unavailable state; no local plan |
| #7 ownership gaps | Role JWT and session/response-derived IDs |

Signed off: All automated checks, architecture guidelines, and real-data constraints verified.
