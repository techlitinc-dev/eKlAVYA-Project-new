# Cross-Persona Features

## A. Document Information
- **Module ID:** MASTER-11
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PERSONA_OVERVIEW.md`, `DATABASE_OVERVIEW.md`
- **Source files analysed:** `Backend/routers/{parent_dashboard,diagnostic_test,schedule,analytics,hermes,marks,payment,superadmin}_router.py`, `Backend/services/{feature_gating_service,subscription_service,testing_auth}.py` *(middleware)*, `Frontend_Website/src/components/{analytics,subscription}/*`

---

## B. Why Cross-Persona Flows Matter

Most eKlAVYA workflows span **two or three personas**. Implementing each persona in isolation causes broken handoffs (e.g., a parent schedules a test the student never sees, or a parent pays but the student's app stays locked). This document defines the exact handoff contracts.

---

## C. Parent ↔ Student Handoffs

### C.1 Account Creation & Linking
```mermaid
sequenceDiagram
    autonumber
    actor P as Parent
    participant API as FastAPI
    participant DB as Firestore
    actor S as Student
    P->>API: POST /api/parent/children/create (or /children/link/request-otp + verify-otp)
    API->>DB: Create/update children/{child_id} + parents/{parent_id}.children[]
    API-->>P: 201 ChildProfileResponse
    S->>API: POST /api/auth/login/child { username/email, password }
    API-->>S: 200 { token, refresh_token, child_id, is_student: true }
    Note over API: Every student-targeted request checks _linked_child_ids(parent_id)
```

### C.2 Diagnostic Test Scheduling → Student CBT → Parent Read-Only Results
| Step | Actor | Endpoint | Handoff data |
|---|---|---|---|
| 1. Schedule / generate | Parent | `POST /api/diagnostic-test/schedule` or `/generate` | `scheduled_tests` + `diagnostic_tests` (`student_id`, `scheduled_date`) |
| 2. Discover assigned test | Student | `GET /api/diagnostic-test/assigned?student_id={id}` | Test appears in `Diagnostic Tests` hub |
| 3. Start & submit CBT | Student | `POST /api/diagnostic-test/{test_id}/start`, `/submit` | `test_submissions` (answers, timing, score) |
| 4. Generate analytics | Student | `POST /api/analytics/generate` (202) → `GET /api/analytics/test/{test_id}` | `analytics_reports` (`overview`, `subject_analysis`, `topic_analysis`, `ai_insights`) |
| 5. View read-only results | Parent | `GET /api/analytics/student/{student_id}`, `GET /api/analytics/{analytics_id}` | Same report, **no retake/trigger actions** |
| 6. Generate study plan | Parent | `POST /api/schedule/generate` (`analytics_id`, `daily_study_hours` 2–8) | `schedules` (`days`, `revision_days`, `practice_test_days`) |
| 7. Execute daily plan | Student | `GET /api/schedule/student/{student_id}`, `POST /api/schedule/progress/update` | Updates `completion_percentage` & mastery |
| 8. Monitor progress | Parent | `GET /api/hermes/parent/overview`, `GET /api/parent/dashboard/{child_id}` | `active_days`, `completion_pct`, `attention_flags` |

### C.3 Homework & 6-Character Join Codes
| Step | Actor | Endpoint |
|---|---|---|
| Create assignment | Parent | `POST /api/assignment/teacher/create` → returns 6-char join code |
| Join & submit | Student | `GET /api/assignment/student/id/{code}` → `POST .../submit` |
| View classroom analytics | Parent | `GET /api/assignment/student/id/{code}/analysis` |

---

## D. Subscription & Entitlement Sharing

```mermaid
flowchart TD
    Q{"Student requests Premium feature<br/>(Rank, Similar Qs, Briefing, Score)"} --> A{"subscriptions/{child_id}<br/>active & end_date > now?"}
    A -- Yes --> P1["Premium via STUDENT self-purchase<br/>source = 'student'"]
    A -- No --> B{"children/{child_id}.parent_id<br/>has active subscriptions/{parent_id}?"}
    B -- Yes --> P2["Premium via PARENT plan<br/>source = 'parent'"]
    B -- No --> F["Free tier<br/>source = 'free'<br/>5 Hermes turns/day; Premium APIs 403"]
    P1 --> OK["Allow + meter in hermes_usage"]
    P2 --> OK
```

**Critical ownership boundaries:**
- A student manages **only** `subscriptions/{own_child_id}`.
- A parent manages **only** `subscriptions/{own_parent_id}`; calling `/api/payment/subscription/{child_id}` for a self-subscribed child returns **`403`** (use `/api/hermes/entitlements?child_id=...` to see effective coverage).
- User **Cancel Renewal** keeps Premium until `end_date`; SuperAdmin **`revoke_premium`** cuts off access immediately.

---

## E. SuperAdmin ↔ Student / Parent Handoffs

| Admin action | Endpoint | Effect on Student | Effect on Parent |
|---|---|---|---|
| Update plan price/discount (`PUT /api/superadmin/plans/{plan_id}`) | `plan_overrides/{plan_id}` | Next `/api/payment/plans` & `/create-order` uses new price | Same |
| Deactivate paid plan | `is_active: false` | New orders rejected (`400`); existing active subscriptions remain until expiry | Same |
| `grant_premium` (`POST /users/action`) | Writes 365-day `subscriptions/{target_id}` | Immediate Premium (if target is child or parent) | Immediate Premium covering linked children |
| `revoke_premium` (`POST /users/action`) | Writes cancelled/inactive subscription | Immediate `403` on next Premium call | Immediate loss of Premium coverage |
| `trigger_concept_wall` / `unlock_concept_wall` | Updates `micro_states` | Locks/unlocks advanced topics in Hermes | Visible in `locked_topics` |
| `award_xp` / `reset_chat_cap` | Updates `hermes_gamification` / `hermes_usage` | Updates XP / resets daily chat counter | Visible in overview |
| Resolve PYQ issue (`/pyq-reports/{id}/resolve`) | Updates `pyq_reports` (+ question fix) | Corrected question served in PYQ bank | N/A |
| Update AI / System Config (`PUT /system-config`) | `system_config` | Changes Hermes SOUL/model behavior | Changes briefing behavior |

---

## F. Shared UI Components (Build Once, Reuse Across Personas)

| Shared component | Student usage | Parent usage | SuperAdmin usage | Required parameterization |
|---|---|---|---|---|
| `AnalyticsReportViewer` | `ChildResultsPage` | `ParentResultsPage` | Monitoring detail | `readOnly: true` for Parent/Admin |
| `SubscriptionPlansPanel` | `/child/subscription` | `/parent/subscription` | Plan preview | `payerRole`, `childName?`, `coveredByParent` |
| `ScheduleViewer` / `DayDetailView` | `ChildSchedulePage` | `ParentScheduleViewerPage` | `/schedules` monitor | `canGenerate`, `canRegenerate`, `canEditProgress` |
| `LatexRenderer` | PYQ, CBT, Hermes, OCR | Results, briefings | PYQ CMS preview | KaTeX sanitization + error fallback |
| `PremiumLockCard` | Rank, Similar Qs | Briefings, Weekly Report | N/A | `featureName`, `upgradeRoute` (role-aware) |
| `DataTable` / `PaginatedList` | Test history, notebooks | Children, results, transactions | Users, subscriptions, PYQs | Cursor vs offset pagination adapter |
| `ConfirmDialog` | Submit test, logout | Unlink child, cancel renewal | Revoke Premium, delete PYQ | `destructive`, optional `requireTyping` |
