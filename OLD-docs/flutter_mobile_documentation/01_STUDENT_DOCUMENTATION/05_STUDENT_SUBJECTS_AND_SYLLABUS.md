# Student Module — Subjects & Syllabus

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Student Subjects & Syllabus (Micro-Topic Tree, Mastery States & Concept Walls) |
| **Persona** | Student |
| **Module ID** | `STU-05` |
| **Priority** | **P1** |
| **Dependencies** | `STU-04` (`04_STUDENT_ACADEMIC_PROFILE.md`); feeds `STU-06` (Study Material), `STU-08` (Practice & Quizzes), `STU-15` (Study Plan), `STU-16` (Hermes AI) |
| **Current implementation status** | **Backend:** Fully implemented (`/api/hermes/topics`, `/progress`, `/admin/seed-topics` + deterministic `micro_topic_service.py`; `/api/v1/syllabi*` & `/api/syllabus/coverage/*` are **backend-only**) · **Web:** Rendered inside `StudentMentor.tsx` (no standalone syllabus page) · **Flutter:** Rendered inside `HermesMentorPage` (`_grouped` by subject); **no standalone Subjects & Syllabus browser screen** |
| **Source files analysed** | `Backend/services/micro_topic_service.py`, `Backend/routers/{hermes,syllabus,syllabus_coverage}_router.py`, `Backend/models/hermes_models.py`, `Backend/data/syllabus/*.json`, `Frontend_Website/src/pages/student/StudentMentor.tsx`, `Android_App/lib/features/mentor/presentation/pages/hermes_mentor_page.dart`, `Android_App/lib/features/mentor/presentation/controllers/mentor_controller.dart`, `Android_App/lib/features/mentor/data/dtos/mentor_dtos.dart`, `Android_App/lib/features/mentor/data/datasources/mentor_remote_data_source.dart` |

---

## B. Module Purpose

- **Why it exists:** Organizes the student's in-scope JEE/NEET/MHT-CET syllabus into **Subject → Chapter → Topic → Micro-topic**, showing live mastery state (`UNTOUCHED`, `LEARNING`, `MASTERED`) and Concept Wall locks so the student knows exactly what to study next.
- **Problem it solves:** Replaces an overwhelming flat syllabus with a deterministic, exam-scoped mastery map that drives Hermes tutoring, study schedules, and practice recommendations.
- **Who uses it:** Authenticated students (read-only syllabus + own mastery state); parents/admins seed syllabus data.
- **Expected outcome:** Students browse subjects and chapters, see accurate mastery pills and completion percentages, and tap any unlocked micro-topic to start learning or take a Mastery Quiz.

---

## C. Existing Application Analysis

### C.1 Deterministic Syllabus Seeding (`Backend/services/micro_topic_service.py`)
- **Source files:** `Backend/data/syllabus/*.json` (override via `HERMES_SYLLABUS_GLOB`).
- **No LLM / RAG:** `load_syllabus_topics()` reads `exam`, `subject`, `chapters[].chapter_name`, `topics[].topic_name`, `topics[].weightage`, and `topics[].subtopics[].subtopic_name` purely from JSON.
- **Merging & IDs:** Identical `(subject, subtopic_name)` across exams merge into one document with combined `exam_codes`; ID = `"mt_" + sha1("{subject}|{name}")[:12]`.
- **Seeding guard:** `seed_micro_topics(force=False)` checks `hermes_meta/micro_topics_seed`; if present and `force == False`, returns `already_seeded=True`. Otherwise batch-writes `micro_topics/{micro_topic_id}` + meta `{count, exams, seeded_at}`.
- **Role guard:** `POST /api/hermes/admin/seed-topics` (`hermes_router.py:339`) allows **only `parent` or `superadmin`** — students get `403`.

### C.2 Exam Scoping (`micro_topic_service.py:182-200`)
- Reads `exam_selections/{child_id}`: uses `exam_types` (list) or `exam_type` (string), defaulting to `["JEE_MAIN"]` if no document exists.
- Queries `micro_topics.where("exam_codes", "array_contains", exam)` for up to 10 exams and deduplicates by document ID.
- **Important consequence:** A student without an `exam_selections` document still receives the **default `JEE_MAIN`** syllabus tree rather than an empty list.

### C.3 Mastery State Machine (`compute_transition`, lines 64–103)
- Constants: `MASTERY_THRESHOLD = 70.0` (`HERMES_MASTERY_THRESHOLD`), `PASSES_FOR_MASTERY = 2`, `FAILS_FOR_WALL = 3`.
- States: `UNTOUCHED` → `LEARNING` → `MASTERED`.
  - **Pass (`score_pct >= 70`):** increments `consecutive_passes`, resets `consecutive_failures`; at ≥2 consecutive passes → `MASTERED`. If `revision_mode` and `wall_locked`, clears `wall_locked` (`concept_wall_cleared`).
  - **Fail (`score_pct < 70`):** increments `consecutive_failures`, resets `consecutive_passes`; non-mastered topics move/stay `LEARNING`; at ≥3 consecutive failures → `wall_locked = True` (`concept_wall_locked`).
- **Per-student storage:** Subcollection **`micro_states/{child_id}/topics/{micro_topic_id}`** with `state`, `consecutive_passes`, `consecutive_failures`, `wall_locked`. Missing doc defaults to `UNTOUCHED`.

### C.4 Web & Flutter Rendering
- **React (`StudentMentor.tsx:121-134`):** Calls `GET /api/hermes/topics?exam={examType}` — note the backend ignores `?exam=` (only `child_id` is declared), returning the student's full in-scope list; web stores `res` as a flat array and selects `list[0]`.
- **Flutter (`HermesMentorPage`):**
  - `MentorTopicDto` maps `micro_topic_id`, `name`, `subject`, `chapter`, `topic`, `exam_codes`, `state`, `concept_wall_locked`; `displayState` returns `'WALL'` when `conceptWallLocked || state == 'WALL'`.
  - `_grouped(state.topics)` (`hermes_mentor_page.dart:252-264`) groups by `subject` preserving backend sort order (`subject`, `chapter`, `name`), rendering uppercase subject headers and per-topic `chapter` + status pill (`MASTERED` → success, `LEARNING` → info, wall → warning).
  - `MentorProgressDto` maps `/api/hermes/progress`.

### C.5 Unused Backend Syllabus APIs
- `/api/v1/syllabi*`, `/api/v1/me/syllabus-profile`, `/api/v1/me/syllabus-progress` (`syllabus_router.py`, 10 routes) — **Backend-only**, require **Firebase ID token** (`GAP-01`).
- `/api/syllabus/coverage/{student_id}*` (`syllabus_coverage_router.py`, 7 routes) — **Backend-only**, not used by React or Flutter.

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Browse Subjects | Grouped list of in-scope subjects (Physics, Chemistry, Maths/Biology) | Open Syllabus / Mentor tree | Subjects sorted alphabetically with per-subject topic counts | Fully implemented (inside Mentor) | `GET /api/hermes/topics` | Student self | No standalone `Subjects & Syllabus` page |
| Browse Chapters & Topics | Expand Subject → Chapter → Micro-topic | Tap subject / chapter | Shows chapter names, topic names, exam codes | Partially implemented | `GET /api/hermes/topics` (flat list) | Student self | Flutter groups by subject only (chapter shown as subtitle, not collapsible level) |
| Mastery Status Pills | `UNTOUCHED` / `LEARNING` / `MASTERED` / `WALL` | View topic row | Icon + text pill with accurate color | Fully implemented | `micro_states/{child_id}/topics/{id}` | Student self | — |
| Overall Syllabus Progress | Completion % + counts by state | View header summary | `MASTERED / total_in_scope` + `completion_pct` | Fully implemented | `GET /api/hermes/progress` | Student self | — |
| Concept Wall Indicator | Locked prerequisite warning | Tap locked topic / Resolve | Shows locked topic name; routes to revision/remediation | Fully implemented | `wall_locked == true` | Student self | — |
| Tap Micro-topic to Learn | Open topic in Hermes / Study Material | Tap topic row | Selects `micro_topic_id` for Socratic chat / materials | Fully implemented | `POST /api/hermes/chat`, `/api/study-materials/resolve` | Student self | — |
| Take Mastery Quiz | Test topic mastery (≥70% twice) | Tap Take Quiz on topic | Server-issued questions → server-graded transition | Fully implemented | `/api/hermes/quiz/issue`, `/quiz/submit` | Student self | Blocked on *other* topics while a Concept Wall is active |
| Seed Syllabus Topics | Load `data/syllabus/*.json` into Firestore | Parent/Admin action | Idempotent batch seed | Fully implemented | `POST /api/hermes/admin/seed-topics` | **Parent / SuperAdmin only** (`403` for Student) | Must never be called from Student UI |
| Legacy Syllabus Coverage API | `/api/syllabus/coverage/{student_id}*` | N/A | Topic coverage stats | Backend-only | `syllabus_coverage_router.py` | JWT | Unused by Web & Flutter |

---

## E. Screen-by-Screen Documentation

### E.1 Existing `HermesMentorPage` Topic Tree (`/child/mentor`)
1. **Purpose:** Displays the in-scope micro-topic tree alongside the Socratic chat panel.
2. **Layout:** Left/top panel lists subject groups (`group.subject.toUpperCase()`) → topic tiles showing `name`, `chapter`, and status icon/pill; tapping a topic sets it as `Node: {topic.name} ({topic.subject})`.
3. **States:** Loading spinner while `isLoadingTopics`; `ErrorState('Could not load topics', onRetry)` when `topicsError != null && topics.isEmpty`; honest empty text when `topics.isEmpty` ("No syllabus micro-topics found. Ask your parent to complete exam selection & topic seeding in onboarding.").
4. **Limitation:** Subject → Chapter → Topic is flattened to Subject → Topic rows (chapter shown as caption).

### E.2 Proposed `StudentSyllabusPage` (`/child/syllabus` 🆕)
1. **Screen name & purpose:** `StudentSyllabusPage` — dedicated 3-level Subject → Chapter → Micro-topic browser with search and mastery filters.
2. **Entry point:** `StudentAcademicProfilePage` → `Browse Syllabus Tree` (`STU-04`), or `StudentSettingsPage` / More sheet.
3. **Navigation destinations:**
   - Tap unlocked micro-topic → `/child/mentor?topicId={micro_topic_id}` (`STU-16`).
   - Tap `Study Materials` on topic → `STU-06` material viewer.
   - Tap `Take Quiz` → Mastery Quiz sheet (`STU-08` / `STU-16`).
   - Concept Wall banner → `/child/mentor` remediation.
4. **UI layout:**
   - `AppBar`: `Subjects & Syllabus` with search icon.
   - Summary header card: `GlassProgress` (`completion_pct`), counts row (`X Mastered · Y Learning · Z Untouched`), exam-scope chips.
   - Conditional `ConceptWallBanner` (if `locked_topics.isNotEmpty`).
   - Filter chips: `All`, `Untouched`, `Learning`, `Mastered`, `Locked`.
   - Expandable 3-level tree: **Subject card** (mastery % bar + topic count) → **Chapter tile** → **Micro-topic row** (state pill + exam code badges + chevron).
5. **Buttons & actions:** Expand/collapse subject & chapter, filter chips, search field, topic tap, quiz CTA.
6. **Forms & validation:** Search query (trimmed, case-insensitive match on topic/chapter/subject name, client-side over the already-fetched list).
7. **Loading state:** `SkeletonLoader` summary + 4 subject card skeletons (backend performs per-topic state reads, so allow up to 30s timeout).
8. **Empty state:**
   - No topics at all → prompt to ask parent to complete onboarding/topic seeding.
   - Filter/search yields 0 → `EmptyState('No topics match your filter')` with `Clear Filter` button.
9. **Error state:** `ErrorState` with Retry on `500`/network failure; `401` triggers token refresh.
10. **Success state:** After completing a Mastery Quiz, invalidate `topicsProvider` + `hermesProgressProvider` so pills and completion % update immediately.
11. **Responsive & accessibility:**
    - Phone: single-column expansion tiles.
    - Tablet (`≥840dp`): two-pane (subject/chapter tree on left 40%, selected topic detail & actions on right 60%).
    - Semantics: `Semantics(button: true, expanded: ..., label: "{subject}, {mastered} of {total} mastered")`; never rely on color alone (`StatusPill` icon + text).
12. **API calls triggered:** `GET /api/hermes/topics`, `GET /api/hermes/progress` (and `/quiz/issue` + `/quiz/submit` when quizzing).
13. **Permission requirements:** Student JWT; **never** calls `/api/hermes/admin/seed-topics` or `/api/v1/syllabi*`.

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `GET` | `/api/hermes/topics` | Student JWT (self) / Parent (linked) | Query `child_id?` *(backend ignores `?exam=`)* | `200 List<MicroTopicItem>` (`micro_topic_id`, `name`, `subject`, `chapter`, `topic`, `exam_codes[]`, `state`, `concept_wall_locked`) | `401`, `403`, `500` | `HermesMentorPage`, `StudentSyllabusPage` | Show `ErrorState` + retry; never invent topics |
| `GET` | `/api/hermes/progress` | Student JWT (self) / Parent (linked) | Query `child_id?` | `200 HermesProgress` (`child_id`, `exam_scope[]`, `total_in_scope`, `counts{UNTOUCHED,LEARNING,MASTERED}`, `completion_pct`, `locked_topics[]`) | `401`, `403`, `500` | `StudentSyllabusPage`, `StudentAcademicProfilePage` | Summary header retry |
| `POST` | `/api/hermes/quiz/issue` | Student JWT | `{ "micro_topic_id", "count" }` | `200 MasteryQuizIssueResponse` | `401`, `403` (Concept Wall on other topic), `422` | Mastery Quiz sheet | Show wall remediation message on `403` |
| `POST` | `/api/hermes/quiz/submit` | Student JWT | `{ "attempt_id", "answers": [...] }` | `200 MasteryQuizSubmitResponse` (`score_pct`, `passed`, `state`, `concept_wall_locked` / details) | `400` expired attempt, `401`, `404` | Mastery Quiz sheet | Invalidate topics + progress on success |
| `POST` | `/api/hermes/admin/seed-topics` | **Parent / SuperAdmin only** | Query `force=false` | `200 SeedResult` | **`403` for Student**, `401` | **Never called from Student UI** | — |

```mermaid
stateDiagram-v2
    [*] --> UNTOUCHED: Topic in exam scope (no state doc)
    UNTOUCHED --> LEARNING: Quiz score >= 70% (1st pass) or < 70%
    LEARNING --> MASTERED: 2 consecutive passes (>= 70%)
    LEARNING --> LEARNING_WALL: 3 consecutive failures (< 70%)
    UNTOUCHED --> LEARNING_WALL: 3 consecutive failures (< 70%)
    MASTERED --> MASTERED_WALL: 3 consecutive failures (< 70%)
    LEARNING_WALL --> LEARNING: Pass revision quiz (>= 70%) -> wall cleared
    MASTERED_WALL --> MASTERED: Pass revision quiz (>= 70%) -> wall cleared
    note right of LEARNING_WALL
        wall_locked = true
        Blocks quiz attempts on other topics
        until revised & passed
    end note
```

---

## G. Database Documentation

| Collection / subcollection | Verified fields | Read/Write via FastAPI | Ownership |
|---|---|---|---|
| `micro_topics/{micro_topic_id}` (`mt_<sha1[:12]>`) | `name`, `subject`, `chapter`, `topic`, `exam_codes: List[str]`, `weightage` | Read by `get_in_scope_topics`; batch-written by `seed_micro_topics` | Global read (scoped by exam); Parent/Admin seed only |
| `micro_states/{child_id}/topics/{micro_topic_id}` | `state` (`UNTOUCHED\|LEARNING\|MASTERED`), `consecutive_passes`, `consecutive_failures`, `wall_locked`, `updated_at` | Read per topic in `list_topics` / `get_progress`; updated by server-graded quiz transitions | Student self (and linked parent read); server writes only |
| `exam_selections/{child_id}` | `exam_type` / `exam_types` | Read by `get_exam_scope` (defaults to `["JEE_MAIN"]`) | Parent writes; Student scoped read |
| `hermes_meta/micro_topics_seed` | `count`, `exams[]`, `seeded_at` | Read/written by `seed_micro_topics` | Server/Admin only |
| `mastery_quiz_attempts` | Server-issued quiz questions, answers, `expires_at`, graded result | Written by `mastery_quiz_service` | Student self; server-graded |

**Performance note:** `list_topics` and `get_progress` perform one Firestore read per in-scope micro-topic (N+1 reads). Mobile clients must show skeletons, cache the response for the session, and avoid polling `/topics` on a short timer.

---

## H. Flutter Implementation Specification (No Code)

- **Reuse existing DTOs:** `MentorTopicDto` and `MentorProgressDto` in `Android_App/lib/features/mentor/data/dtos/mentor_dtos.dart` already match the backend contract exactly — move/share them rather than creating duplicate syllabus DTOs.
- **Providers:**
  - Promote topic loading into a shared `syllabusTopicsProvider` (`FutureProvider.autoDispose`) + `hermesProgressProvider` so `HermesMentorPage`, `StudentSyllabusPage`, and `StudentDashboardPage` share one cache.
  - Add `syllabusFilterProvider` (state filter + search query) and derive a grouped `Map<Subject, Map<Chapter, List<MentorTopicDto>>>` in a pure, unit-testable selector.
- **New screen:** `Android_App/lib/features/child/presentation/pages/student_syllabus_page.dart` (`StudentSyllabusPage`) at `/child/syllabus`.
- **Quiz invalidation:** On `MasteryQuizSubmitResponse`, call `ref.invalidate(syllabusTopicsProvider)` and `ref.invalidate(hermesProgressProvider)` (and `todayProvider`) so `MASTERED` / `WALL` changes propagate everywhere.
- **No seeding / v1 calls:** Never call `/api/hermes/admin/seed-topics` or `/api/v1/syllabi*` from the Student app.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Extract topic/progress fetching from `MentorController` into shared `syllabusTopicsProvider` & `hermesProgressProvider` | Mentor & Dashboard reuse cached syllabus data | `STU-01`, `STU-02` |
| 2 | Write pure selector grouping `List<MentorTopicDto>` → Subject → Chapter → Topics + per-subject/chapter mastery % | Unit-tested 3-level tree model | Step 1 |
| 3 | Add `/child/syllabus` route & entry points from `StudentAcademicProfilePage` and More sheet | Guarded Student route | `STU-04` |
| 4 | Build `StudentSyllabusPage` summary header + `ConceptWallBanner` + filter/search bar | Live completion %, counts, and working filters | Steps 2–3 |
| 5 | Build 3-level expandable Subject → Chapter → Micro-topic list with `StatusPill`s | All topics browsable with icon + text states | Step 4 |
| 6 | Wire topic tap → `/child/mentor?topicId=...` (auto-select topic in `HermesMentorPage`) | Tapping a topic opens Hermes focused on that node | Step 5 (`STU-16`) |
| 7 | Wire quiz completion to invalidate topics, progress & today providers | Pills and % update immediately after quiz | Step 5 (`STU-08`) |
| 8 | Add tablet two-pane layout, search empty state & semantic labels | Responsive, accessible syllabus browser | Phase 5 theme |
| 9 | Verify Student never calls `/admin/seed-topics` or `/api/v1/syllabi*` | Network log clean of admin/v1 calls | Steps 4–8 |
| 10 | Execute selector unit tests, widget tests & E2E syllabus→quiz→mastery test (§J) | All §J criteria pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Student with JEE_MAIN scope loads syllabus | Positive | Only topics whose `exam_codes` contain `JEE_MAIN` appear; grouped by Subject → Chapter |
| Merged topic present in both JEE_MAIN & NEET | Positive | Single row with both exam badges (`exam_codes` merged) |
| Default scope when `exam_selections` missing | Boundary | Backend defaults to `["JEE_MAIN"]`; UI renders JEE_MAIN tree without crashing |
| 2 consecutive quiz scores ≥ 70% | State machine | Topic transitions to `MASTERED`; `counts.MASTERED` +1; `completion_pct` increases |
| 1 pass then 1 failure (< 70%) | State machine | `consecutive_passes` resets to 0; topic stays `LEARNING` (not mastered) |
| 3 consecutive failures (< 70%) | Concept Wall | `concept_wall_locked == true`; warning pill + banner shown; quiz on *other* topics returns `403` |
| Revision quiz passed on locked topic | Recovery | `wall_locked` cleared; banner disappears after provider invalidation |
| Filter `Mastered` + search `"torque"` | Interaction | Only matching mastered topics shown; `Clear Filter` restores full tree |
| No topics seeded (`[]`) | Empty data | Honest empty prompt to complete onboarding; no fabricated topics |
| `/api/hermes/topics` returns `500` | API failure | `ErrorState` + retry; progress card handles its own error independently |
| Student calls `POST /api/hermes/admin/seed-topics` | Negative / RBAC | Backend returns `403`; Student UI never exposes seeding |
| Parent/Student cross-access (`?child_id={other}`) | RBAC | Backend returns `403`; no data leaked |
| Phone 360×800 & tablet 768×1024 | Responsive / a11y | Expansion tiles & pills have semantic labels; zero horizontal overflow |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **STU05-GAP-01 (P2 — no standalone syllabus browser):** Both web and Flutter only render micro-topics inside the Mentor screen (`HermesMentorPage`, `StudentMentor.tsx`); there is no dedicated 3-level Subject → Chapter → Topic browser or search.
2. **STU05-GAP-02 (P2 — N+1 Firestore reads & ignored `?exam=` param):**
   - `MicroTopicService.list_topics` (`micro_topic_service.py:219-235`) performs one `get_student_state` read per topic.
   - Web passes `?exam=` (`StudentMentor.tsx:124`), which FastAPI silently ignores because `list_topics` only declares `child_id` (`hermes_router.py:306-312`).
3. **STU05-GAP-03 (P1, conditional):** `/api/v1/syllabi*` and `/api/v1/me/syllabus-progress` cannot be called with the custom student JWT outside `TESTING_MODE` (`GAP-01`). Use `/api/hermes/topics` + `/progress` instead.
4. **STU05-GAP-04 (P3 — default exam fallback):** `get_exam_scope` (`micro_topic_service.py:182-190`) silently defaults to `["JEE_MAIN"]` when `exam_selections` is missing, which may confuse NEET aspirants whose parent hasn't finished onboarding.

### Recommendations (Not Confirmed Bugs)
- Cache `/api/hermes/topics` + `/api/hermes/progress` in Riverpod for the session and invalidate only after quiz submit or exam-scope change (never poll).
- Long-term backend optimization (outside this documentation task): batch-fetch `micro_states` or store a per-student state map to eliminate N+1 Firestore reads.
