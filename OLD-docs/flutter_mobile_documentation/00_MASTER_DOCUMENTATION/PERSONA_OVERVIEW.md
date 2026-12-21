# Persona Overview

## A. Document Information
- **Module ID:** MASTER-09
- **Priority:** P0
- **Status:** READY FOR REVIEW
- **Dependencies:** `PROJECT_OVERVIEW.md`, `AUTHENTICATION_AND_AUTHORIZATION.md`
- **Source files analysed:** `Frontend_Website/src/components/AppShell.tsx`, `Frontend_Website/src/pages/{ParentPortal,LandingAndAuth}.tsx`, `Frontend_Website/src/superadmin/**`, `Backend/middleware/testing_auth.py`, `Android_App/lib/router/{routes,app_router}.dart`, `Android_App/lib/features/child/presentation/pages/child_shell_page.dart`

---

## B. Persona Summary

| Persona | JWT role | Login method | Home route (Flutter) | Current Flutter completeness |
|---|---|---|---|---|
| **Student** | `student` (`is_student: true`) | Email/username + password (`/api/auth/login/child`) | `/child/dashboard` | High (~90%): missing self-subscription route & light theme parity |
| **Parent** | `parent` | Email/password, Phone OTP, Google (`/api/auth/login/*`) | `/parent/dashboard` | High (~85%): billing history/cancel/reconcile & native TTS missing |
| **SuperAdmin** | `superadmin` | Email/password (`/api/superadmin/login`) | `/superadmin/dashboard` 🆕 | **0% (missing)** — backend & web complete |
| *Teacher (out of scope)* | `teacher` | Firebase ID token | N/A | Backend-only (`/api/v1/teacher/*`) |

---

## C. Student Persona

### C.1 Who they are
A Class 9–12 student preparing for JEE Main, JEE Advanced, NEET-UG, or MHT-CET. Their account is **created by a parent** (or during parent onboarding) — there is no open student self-registration.

### C.2 End-to-End Journey
```text
Parent creates account → Student Login (/auth/login-child)
→ Home Hub / Dashboard (/child/dashboard: streak, XP, targets, Daily Dose)
→ Academic / Exam Profile (target exam, grade, exam date, subject weights)
→ Learning (Study Materials, PYQ & NCERT Bank, Study Center)
→ Practice (PYQ solving, Quick Practice, Flashcards, Custom Test Generator)
→ Diagnostic Tests & CBT (/child/tests → instructions → fullscreen runner → submit)
→ My Test Results & Analytics (/child/results → overview, subjects, weak topics)
→ AI Tools (Hermes AI Mentor, Mastery Quiz, Snap & Solve, SSE Doubt Solver, Similar Questions)
→ Personalized Study Schedule (/child/schedule → day detail → progress update)
→ Rank & Cutoffs (/child/tools: AI Rank Predictor [Premium], College Cutoffs [Free])
→ Subscription & Plans (/child/subscription 🆕: Free vs Premium, Razorpay, status, cancel)
→ Profile & Settings → Logout
```

### C.3 Permissions & Restrictions
- Can read/update **only their own** records (`authorize_student_target` → `403` on any other `student_id`).
- Can start/submit assigned diagnostic tests, custom tests, and homework via 6-char join code.
- Can create/manage their own Smart Notebooks, bookmarks, flashcard mastery, and Hermes chat sessions.
- Can purchase and manage **their own** subscription (`_resolve_payer_scope`); **cannot** read or cancel a parent's subscription directly.
- **Free tier:** 5 Hermes chat turns/day, basic analytics, locked AI Rank Prediction, locked Similar Questions, locked Score Prediction.
- **Premium tier (own or via parent):** 50 Hermes chat turns/day, AI Rank Prediction, Similar Questions, Score Prediction, advanced insights.
- **Cannot** access `/parent/*` or `/api/superadmin/*` (`403` / route redirect).

### C.4 Approved Display Names
- `Diagnostic Tests`
- `My Test Results & Analytics`

---

## D. Parent Persona

### D.1 Who they are
A parent/guardian who registers independently, links one or more children, monitors progress, schedules diagnostic tests, and pays for subscriptions.

### D.2 End-to-End Journey
```text
Register / Login (/parent/register, /parent/login, OTP verify, Forgot Password)
→ Onboarding (Preferences → Exam Selection → Diagnostic Test assigned)
→ Parent Dashboard (/parent/dashboard: child switcher + KPIs + attention flags)
→ Link / Create / Manage Child (/parent/child-profile, OTP link, unlink)
→ Child Academic Overview & Goals (/parent/goals)
→ Child Test Results (/parent/results — strictly read-only)
→ Weekly Report & Daily Parent Briefings (/parent/reports: AI daily summary + voice [Premium], weekly AI report [Premium])
→ AI Insights (weak areas, attention flags, recommended parent action)
→ Study Schedule (/parent/schedule/:childId → generate 2–8h/day → regenerate → history)
→ Diagnostic Test Scheduling (/parent/schedule-test → tracker)
→ Homework & Codes (/parent/homework-builder → 6-char code → classroom analytics)
→ Subscription & Plans (/parent/subscription: Razorpay checkout → verify → covers linked children)
→ Payment History, Cancel Renewal & Reconcile
→ Profile, Notification Settings & Help → Logout
```

### D.3 Permissions & Restrictions
- Can access **only linked children's** data (`_linked_child_ids`); unlinking immediately revokes access.
- **Multiple-child support:** Verified in backend (`GET /api/parent/children` returns `List[ChildProfileResponse]`; `ParentPortal.tsx` child switcher; Flutter `childrenList` switcher).
- **Read-only results:** Parents can view analytics but cannot submit/retake tests as the student.
- **Subscription coverage:** A parent's active Premium subscription unlocks Premium learning features for **all linked children** (`FeatureGatingService` fallback), unless a child has their own active self-purchased plan.
- **Free tier:** Basic 7-day overview & metrics visible; AI daily briefing generation, voice briefing, and weekly AI report are locked (`403`).
- **Cannot** access `/child/*` with a parent token, another parent's children, or `/api/superadmin/*`.

### D.4 Approved Display Name
- `Weekly Report & Daily Parent Briefings`

---

## E. SuperAdmin Persona

### E.1 Who they are
Platform operator responsible for governance, content quality, subscriptions, revenue, AI configuration, and system health.

### E.2 End-to-End Journey
```text
SuperAdmin Login (/superadmin/login 🆕)
→ Dashboard (/superadmin/dashboard 🆕: accounts, active Premium, revenue, content pool, distributions)
→ User Management (/superadmin/users 🆕: search, grant_premium, revoke_premium, concept wall, award_xp, reset_chat_cap)
→ Student & Parent Management (role-filtered directories + telemetry)
→ Subscription Management (/superadmin/subscriptions 🆕: active/expired/pending/cancelled/free)
→ Plan Management (edit price/discount/availability → plan_overrides)
→ Payments & Revenue Analytics (/superadmin/payments 🆕: collected INR, status counts, transactions)
→ Content Management (PYQ CMS, CSV/PDF import, flashcards, college cutoffs, PYQ issue moderation)
→ Assessment Overview (/api/superadmin/assessments)
→ AI & System Settings (/api/superadmin/system-config: SOUL prompt, AI flags)
→ Analytics & Live Monitoring (/tests, /submissions, /analytics, /schedules, /workflow-stats)
→ Audit Logs & Security (audit_events trail; destructive action confirmations)
→ Logout (/api/superadmin/logout)
```

### E.3 Permissions & Security Requirements
- **Exclusive role:** Only `role == "superadmin"` passes `get_current_superadmin`. Parent/student tokens receive `403`; missing/expired/revoked tokens receive `401`.
- **24-hour token, no refresh endpoint:** On `401`, route cleanly to `/superadmin/login`.
- **Destructive actions require explicit confirmation:**
  - `revoke_premium` → immediate entitlement cutoff (unlike user cancel-at-period-end).
  - Delete PYQ / flashcard; unpublish question; modify live plan pricing (`plan_overrides`); update `system_config`.
- **Free plan guardrail:** Backend rejects disabling Free or setting Free price > ₹0.
- **Demo controls:** `/api/superadmin/demo-session` and 1-Click Demo Seed must be hidden/disabled in production builds.
- **Auditability:** Administrative mutations write `audit_events`.

---

## F. Persona Isolation Rules

1. Sessions, tokens, and secure-storage keys are **role-isolated**.
2. GoRouter `redirect` blocks cross-persona navigation even if a user manually types a URL.
3. Backend `401`/`403` is the final authority — UI hiding is only a convenience.
4. Shared widgets (e.g., `AnalyticsReportViewer`, `SubscriptionPlansPanel` equivalent, `ScheduleViewer`) must accept a `role`/`readOnly` parameter rather than duplicating screens with divergent logic.
