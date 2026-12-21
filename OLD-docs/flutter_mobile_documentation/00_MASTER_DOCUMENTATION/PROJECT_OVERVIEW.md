# Project Overview

## A. Document Information
- **Module ID:** MASTER-02
- **Priority:** P0 (foundational)
- **Status:** READY FOR REVIEW
- **Dependencies:** None
- **Source files analysed:** `Backend/main.py`, `Frontend_Website/src/App.tsx`, `Android_App/pubspec.yaml`, `Android_App/lib/router/{routes,app_router}.dart`, `firestore.rules`, `Backend/data/subscription_plans.json`

---

## B. Product Vision

**eKlAVYA – Mentor AI** is an AI-powered learning and exam-preparation ecosystem for Indian competitive exams: **JEE Main, JEE Advanced, NEET-UG, and MHT-CET**.

It helps students move from **diagnosis → personalized study plan → Socratic AI mentoring → exam-realistic CBT practice → analytics-driven revision**, while keeping **parents** meaningfully informed through bilingual daily briefings, weekly reports, test scheduling, and homework tracking, and giving **SuperAdmins** full governance over users, subscriptions, content, AI configuration, and platform health.

---

## C. Application Objectives

1. **Diagnose precisely:** Generate syllabus-aligned diagnostic tests and pinpoint weak micro-topics.
2. **Teach Socratically:** Guide students step-by-step via Hermes AI Mentor rather than spoon-feeding answers.
3. **Practice realistically:** Provide 20+ years of PYQs, NCERT line-by-line modules (NEET), custom tests, and fullscreen NTA-style CBT.
4. **Adapt continuously:** Regenerate study schedules based on mastery, quiz results, and daily progress.
5. **Engage parents:** Link children securely, schedule diagnostic tests, deliver daily AI briefings & weekly reports, and track homework.
6. **Monetize safely:** Offer a Free tier and Premium Monthly (₹999) / Premium Yearly (₹9,999) plans activated **only** after server-side Razorpay signature verification.
7. **Govern centrally:** Equip SuperAdmins with user/subscription controls, PYQ CMS, flashcard/cutoff management, AI/system settings, and live workflow monitoring.

---

## D. Platforms & Existing Implementations

| Surface | Directory | Implementation summary |
|---|---|---|
| **Backend API** | `Backend/` | FastAPI + Pydantic v2 + Firebase Admin SDK (Cloud Firestore + Firebase Auth). **337 route bindings** across 36 active routers + 4 app routes. |
| **React Web App** | `Frontend_Website/` | React 19 + TypeScript + Tailwind CSS v4. Full Student, Parent, and SuperAdmin portals with Light Lavender Luxury + Soft 3D glassmorphism (`lavender-luxury-3d-v3`). |
| **Flutter Mobile App** | `Android_App/` | Flutter (Dart `^3.13.7`) + Riverpod 3 + Dio 5 + GoRouter 18. **47 page files** covering Student & Parent workflows; **SuperAdmin missing**; Student self-subscription route missing; still on older dark glass palette. |
| **Android build config** | `Android_App/android/` | `applicationId = "ai.eklavya.app"`, Java 17, release signing via `key.properties` / `EKLAVYA_UPLOAD_*`. |
| **iOS build config** | `Android_App/ios/` | Runner present; **missing camera/photo usage descriptions** for Snap & Solve. |

---

## E. User Roles & Approved Display Names

### Personas in scope
1. **Student** (`role: "student"` / `is_student: true`)
2. **Parent** (`role: "parent"`)
3. **SuperAdmin** (`role: "superadmin"`)

*(Backend also defines `teacher` on `/api/v1/teacher/*`, but there is no Teacher UI in React or Flutter — out of initial mobile scope.)*

### Approved display names (must be preserved verbatim)
- **`Diagnostic Tests`**
- **`My Test Results & Analytics`**
- **`Weekly Report & Daily Parent Briefings`**

### Existing canonical navigation labels (from `Frontend_Website/src/components/AppShell.tsx`)
- **Student:** `Home Hub`, `Subscription & Plans`, `My Test Results & Analytics`, `Personalized Study Schedule`, `Hermes AI Mentor`, `PYQ & NCERT Bank`, `CBT Tests & Homework`, `Flashcards & Notebooks`, `Rank & Cutoffs`
- **Parent:** `Progress Overview`, `Child Test Results`, `Study Schedule`, `Weekly Report & Daily Parent Briefings`, `Homework & Codes`, `Subscription & Plans` (+ internal tabs: `Diagnostic Tests`, `Academic Goals`, `Profile & Settings`)
- **SuperAdmin:** `Dashboard`, `Users & Subscriptions`, `Subscriptions & Plans`, `PYQ Question CMS`, `Flashcards & Cutoffs`, `Assessments`, `AI Settings` (+ `Tests Monitoring`, `Submissions Monitoring`, `AI Results Monitoring`, `Schedules Monitoring`)

---

## F. Mobile Application Scope

### In scope for initial Flutter release
- **Student:** Login, Home Hub / Dashboard, Diagnostic Tests & fullscreen CBT, CTG, PYQ & NCERT Bank, Study Materials, Hermes AI Mentor & Mastery Quizzes, AI Hub (Snap & Solve + SSE Doubt Solver), Flashcards, Smart & Error Notebooks, Test Results & Analytics, Personalized Study Schedule, Rank Predictor & College Cutoffs, Daily Dose & Leaderboard, Homework Join, **Student Subscription & Plans**, Profile & Settings.
- **Parent:** Register/Login/OTP/Forgot Password, Dashboard, Create/Link/Unlink Child, Child Progress & Goals, Read-only Child Test Results, Weekly Report & Daily Parent Briefings (+ voice), Diagnostic Test Scheduling, Study Schedule Management, Homework Builder & Classroom Analytics, Subscription & Payments + History, Notifications & Settings.
- **SuperAdmin:** Login, Dashboard KPIs, User Management (grant/revoke Premium, Concept Wall, XP), Subscription Directory & Plan Editor, Payment & Revenue Reports, PYQ CMS & Issue Moderation, Flashcards & College Cutoffs, Assessment Overview, AI & System Settings, Live Workflow Monitoring, Audit Trail visibility.

### Out of scope / deferred unless explicitly approved
- Teacher mobile console (`/api/v1/teacher/*`).
- Unused `/api/v1` modules (Notes, Mindmaps, Planner, Scans, Speech, Simulated Calls) not present in the React product.
- OMR Grader (no backend endpoint exists).
- Push notifications via FCM (no device-token or sender backend exists yet).

---

## G. Cross-Persona Value Flow

```mermaid
flowchart LR
    SA["SuperAdmin<br/>Seeds syllabus, PYQs, plans,<br/>grants/revokes Premium"]
    P["Parent<br/>Registers, links/creates child,<br/>schedules diagnostic, buys Premium"]
    S["Student<br/>Takes CBT, chats with Hermes,<br/>practices PYQs, follows schedule"]
    AI["Gemini AI<br/>Analytics, briefings, rank,<br/>similar questions, schedule"]
    SA --> P
    SA --> S
    P -->|creates / links + schedules| S
    S -->|attempts & mastery data| AI
    AI -->|results, plan, briefings| S
    AI -->|daily briefing & weekly report| P
    P -->|Razorpay payment verified by backend| SA
```
