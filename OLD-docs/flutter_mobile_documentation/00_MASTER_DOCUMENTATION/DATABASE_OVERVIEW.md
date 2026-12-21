# Database Overview

## A. Document Information
- **Module ID:** MASTER-06
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `SYSTEM_ARCHITECTURE.md`
- **Source files analysed:** `firestore.rules`, `firestore.indexes.json`, `Backend/utils/firebase_config.py`, `Backend/repositories/firestore.py`, `Backend/services/{login_service,verification_service,subscription_service,payment_service,child_service,hermes_agent_service,schedule_service,analytics_service,cpyqb_ctg_service,rfc_notebook_assignment_service}.py`

---

## B. Access Model & Security Rules

1. **Server-mediated only:** Flutter never reads or writes Firestore directly.
2. **Deny-all client rules (`firestore.rules`):**
   ```
   match /{document=**} {
     allow read, write: if false;
   }
   ```
3. **Admin SDK bypass:** FastAPI uses `firebase_admin.firestore` (`utils/firebase_config.get_firestore_client()`), enforcing authentication and ownership in Python (`authorize_student_target`, `resolve_child_access`, `_resolve_payer_scope`).
4. **Local fallback:** Without Firebase credentials, `InMemoryFirestoreClient` persists to a throttled JSON snapshot so local data survives backend restarts.

---

## C. Core Entity Relationships

```mermaid
erDiagram
    PARENTS ||--o{ CHILDREN : "children[] / parent_id"
    PARENTS ||--o{ SESSIONS : "uid"
    CHILDREN ||--o{ SESSIONS : "uid"
    PARENTS ||--o| SUBSCRIPTIONS : "payer uid"
    CHILDREN ||--o| SUBSCRIPTIONS : "self-purchase uid"
    SUBSCRIPTIONS ||--o{ HISTORY : "subcollection"
    SUBSCRIPTIONS ||--o{ TRANSACTIONS : "order_id / payment_id"
    CHILDREN ||--o{ DIAGNOSTIC_TESTS : "student_id"
    DIAGNOSTIC_TESTS ||--o| TEST_SUBMISSIONS : "test_id"
    TEST_SUBMISSIONS ||--o| ANALYTICS_REPORTS : "test_id"
    CHILDREN ||--o{ SCHEDULES : "student_id"
    CHILDREN ||--o{ HERMES_SESSIONS : "child_id"
    HERMES_SESSIONS ||--o{ HERMES_MESSAGES : "session_id"
    MICRO_TOPICS ||--o{ MICRO_STATES : "topic_id"
    CHILDREN ||--o{ MICRO_STATES : "child_id"
    CHILDREN ||--o{ SMART_NOTEBOOKS : "student_id"
    CHILDREN ||--o{ ERROR_NOTEBOOK : "student_id"
    CHILDREN ||--o{ ASSIGNMENTS : "join code"
```

---

## D. Collections by Domain (68 Verified Collections)

| Domain | Collections | Primary owner / writer |
|---|---|---|
| **Identity & Onboarding (7)** | `parents`, `children`, `students`, `sessions`, `verification_codes`, `preferences`, `exam_preferences`, `exam_selections` | Auth / child / onboarding services |
| **Tests & Analytics (9)** | `diagnostic_tests`, `diagnostic_jobs`, `scheduled_tests`, `test_submissions`, `test_results` *(legacy)*, `analytics_reports`, `analytics`, `progress`, `syllabus_coverage` | Diagnostic, analytics & progress services |
| **Syllabus & Mastery (6)** | `topics`, `micro_topics`, `micro_states`, `quiz_attempts`, `mastery_quiz_attempts`, `revision_completions` | `micro_topic_service`, `mastery_quiz_service` |
| **Schedules & Study Center (7)** | `schedules`, `learning_materials`, `learning_sessions`, `learning_progress`, `mind_maps`, `study_material_progress`, `health_check` | Schedule / Study Center services |
| **Hermes AI & Gamification (7)** | `hermes_sessions`, `hermes_messages`, `hermes_memory`, `hermes_usage`, `hermes_gamification`, `daily_summaries`, `doubts` | Hermes services (`ai_contract` metering) |
| **Practice, Notes & Homework (11)** | `bookmarks`, `practice_sessions`, `goals`, `assignments`, `smart_notebooks`, `error_notebook`, `rfc_mastery`, `curated_flashcards`, `daily_goals`, `daily_activity`, `notification_settings` | MARKS / parent services |
| **Reports & Communication (3)** | `report_schedules`, `delivery_logs`, `scheduled_tests` *(also in tests)* | Parent dashboard service |
| **PYQ & Custom Tests (7)** | `pyq_attempts`, `pyq_reports`, `pyq_documents`, `custom_tests`, `custom_attempts`, `questions`, `generated_questions` | `cpyqb_ctg_service`, question generator |
| **Cache & Rate Limiting (4)** | `queries`, `query_cache`, `rag_cache`, `rate_limits` | Infrastructure services |
| **Billing & Plans (4)** | `subscriptions` (+ `history` subcollection), `transactions`, `plan_overrides`, `webhook_events` | `PaymentService` / `SubscriptionService` / SuperAdmin |
| **Governance (2)** | `system_config`, `audit_events` | SuperAdmin only |

*(Repository-backed `/api/v1` entities also use `idempotency_keys`; their exact Firestore collection names are **NOT VERIFIED — requires further investigation**.)*

---

## E. Key Document Schemas (Verified Fields)

### `parents/{parent_id}`
`parent_id`, `email`, `phone` / `mobile_number`, `name`, `password_hash`, `children` (list of child IDs), `role: "parent"`, `language`, `email_verified`, `registration_method`, `created_at`, `last_login`.

### `children/{child_id}`
`child_id`, `parent_id`, `name`, `username`, `email`, `password_hash`, `age`, `grade`, `current_level`, `target_exam`, `created_at`.

### `sessions/{sha256(access_token)[:32]}`
```json
{
  "parent_id": "<uid>",
  "token_hash": "<sha256 hex>",
  "refresh_token_hash": "<sha256 hex>",
  "created_at": "<server timestamp>",
  "access_expires_at": "<ISO-8601>",
  "refresh_expires_at": "<ISO-8601>",
  "revoked": false,
  "last_activity": "<server timestamp>"
}
```

### `verification_codes/{auto_id}`
`email` or `phone`, `code_hash`, `created_at`, `expires_at` (10-minute TTL, fail-closed parsing), `used`, `type` (`"email"` | `"phone"`), `delivery_status`.

### `subscriptions/{payer_uid}` (+ `history/{subscription_id}`)
`subscription_id`, `parent_id` (payer UID), `plan_id`, `plan_name`, `status` (`active|expired|cancelled|pending`), `start_date`, `end_date`, `auto_renew`, `amount_paid` (paise), `currency`, `payment_id`, `created_at`, `updated_at`, `cancel_at_period_end`, `payer_role`.

### `transactions/{transaction_id}`
`transaction_id`, `parent_id`, `order_id`, `payment_id`, `amount` (paise), `currency`, `status` (`pending|completed|failed|refunded`), `plan_id`, `error_message`, `created_at`, `completed_at`.

---

## F. Ownership & Access Matrix

| Collection group | Student | Parent | SuperAdmin |
|---|---|---|---|
| Own profile | Read own (`/api/auth/me/child`) | Read own (`/api/auth/me`) | Read all |
| `children` | Read own | Create/read/update/unlink **linked** children | Read all |
| Tests, submissions, analytics | Own records only | **Read-only** for linked children | Read all |
| Schedules & progress | Read own, update day progress | Generate/regenerate/update for linked children | Read all |
| Hermes chat, notebooks, flashcards | Own records only | Summaries/overview only (no chat impersonation) | Read/audit |
| Subscriptions & transactions | **Own `child_id` payer only** | **Own `parent_id` payer only** (covers children via entitlements) | Full read + grant/revoke + plan overrides |
| `system_config`, `audit_events` | Denied (`403`) | Denied (`403`) | Read/write |

---

## G. Indexes & Data Conventions

- **Declared composite indexes (`firestore.indexes.json`):**
  1. `learning_materials`: `topic_id ASC`, `exam_type ASC`, `material_type ASC`
  2. `mind_maps`: `topic_id ASC`, `exam_type ASC`
  3. `learning_sessions`: `student_id ASC`, `session_date DESC`
- **Index gap risk:** Compound queries on `test_submissions`, `analytics_reports`, `hermes_messages`, `transactions`, `scheduled_tests` may require additional composite indexes in Cloud Firestore — verify on staging (`GAP_ANALYSIS.md` GAP-10).
- **Timestamps:** Mix of Firestore `SERVER_TIMESTAMP`, timezone-aware `datetime`, and ISO-8601 strings → Dart DTOs must parse defensively.
- **Money:** Always integer **paise**.
- **Pagination:** Legacy routers commonly use `limit`/`offset`; `/api/v1/*` uses cursor pagination (`limit` 1–100, default 20; opaque base64 `cursor`) and `Idempotency-Key`.
