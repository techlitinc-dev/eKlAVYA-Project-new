# ARC-05 — Flutter Data Models, DTOs & JSON Parsing Contract

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `ARC-05` |
| **Module Name** | Canonical Dart Data Models: Wire DTOs vs. Domain Models, Strict JSON Parsing, Typed Enums, Timestamps, Money & Answer-Key Safety |
| **Persona** | **Architecture (Shared)** — Student, Parent, and SuperAdmin data contracts in `Android_App/` |
| **Priority** | **P1** (**`LoginResponse` requires non-null `refresh_token` & omits `role` → breaks SuperAdmin** `SHR01-GAP-05`; **coercive `0`/`''` defaults silently mask schema drift** `ARC05-GAP-02`; **`Question.correctAnswer` serialized by `toJson()` & stringly-typed enums** `ARC05-GAP-03`; **camelCase/snake_case & paise/float/date drift** `ADM20-GAP-02`) |
| **Dependencies** | `ARC-02` (`ARCHITECTURE_PATTERN.md` §D.2 DTO/domain rule), `SHR-01` (`AUTHENTICATION.md`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md` — `CONTRACT_DECODE_ERROR`), `SHR-06` (`SUBSCRIPTION_AND_ENTITLEMENTS.md`), `SHR-07` (`PAYMENT_INTEGRATION.md`), `SHR-11` (`COMMON_WIDGETS.md` — progress fraction) |
| **Current implementation status** | **Partially implemented.** 18 `*dtos.dart` files across 13 features: **10 use `@JsonSerializable` + `.g.dart`** (`auth`, `child_home`, `child_profile`, `dashboard_habit`, `diagnostic_test`, `analytics`, `schedule`, `exam`, `onboarding`, `parent`) and **8 use handwritten `fromJson`** (`ai_hub`, `ctg`, `mentor`, `onboarding_wizard`, `payment`, `pyq`, `revision`, `tools`). Every file copy-pastes private `_toInt`/`_toDouble` helpers that coerce missing/bad values to `0`. `LoginResponse` requires `refresh_token` (absent in SuperAdmin login); `Question` carries `correct_answer` and serializes it in `toJson()` |
| **Source files analysed** | `Android_App/lib/features/auth/data/dto/auth_dtos.dart`, `Android_App/lib/features/child/data/dto/{diagnostic_test_dtos,child_profile_dtos,child_home_dtos}.dart`, `Android_App/lib/features/parent/data/dto/{parent_dtos,exam_dtos,onboarding_dtos}.dart`, `Android_App/lib/features/schedule/data/dto/schedule_dtos.dart`, `Android_App/lib/features/analytics/data/dto/analytics_dtos.dart`, `Android_App/lib/features/mentor/data/dtos/mentor_dtos.dart`, `Android_App/lib/features/payment/data/dtos/payment_dtos.dart`, `Android_App/lib/features/{ai_hub,custom_test,pyq,revision,tools}/data/dtos/*.dart`, `Android_App/lib/core/session/session.dart`; backend contracts in `Backend/models/` & `Backend/routers/superadmin_router.py` |

---

## B. Module Purpose

- **Why this module exists:** To define **one deterministic modeling and JSON-parsing contract** so that:
  1. Backend schema drift (renamed key, wrong type, new enum value) surfaces as a typed `CONTRACT_DECODE_ERROR` (`SHR-03`) instead of silently rendering `0`, `''`, or the wrong user's data.
  2. Wire-format quirks (snake_case legacy vs. camelCase SuperAdmin CMS, UTC ISO timestamps vs. `YYYY-MM-DD` exam dates, integer paise vs. float rupees) are normalized **once** in the data layer.
  3. Sensitive fields (`correct_answer`, tokens, signatures) are never persisted to local drafts or leaked into logs.
- **Codegen policy:** Continue using `json_serializable` (`json_annotation: ^4.12.0`, `build_runner: ^2.17.1` — already in `pubspec.yaml`) as the default; use shared manual converters where backend payloads are polymorphic or mixed-type. **No new serialization dependency** unless Freezed is explicitly approved (`ARC02` §K).

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Current Modeling Conventions

| Pattern | Verified Example | Assessment |
|---|---|---|
| **`@JsonSerializable()` + explicit `@JsonKey(name: ...)`** | `auth_dtos.dart:6-104`, `diagnostic_test_dtos.dart:46-132`, `schedule_dtos.dart`, `analytics_dtos.dart` | Type-safe & IDE-friendly; requires `dart run build_runner build --delete-conflicting-outputs` after edits |
| **Handwritten `fromJson` with `?.toString()` coercion** | `mentor_dtos.dart:44-55`, `payment_dtos.dart:41-55`, `tools_dtos.dart`, `pyq_dtos.dart` | Flexible for loose backends, **but silently swallows schema drift** (`SHR11`/`ARC05-GAP-02`) |
| **Copy-pasted numeric coercers** | `_toInt`, `_toDouble`, `_stringOrNull` duplicated in `diagnostic_test_dtos.dart:6-25`, `mentor_dtos.dart:11-16`, `payment_dtos.dart:8-13`, `analytics_dtos.dart`, `schedule_dtos.dart` | Duplicated logic with slightly different null handling (`diagnostic_test_dtos.dart:7` handles `null`, `mentor_dtos.dart:11` doesn't) |
| **Domain objects in `core/session`** | `Session` (`session.dart:8-116`): manual `toJson`/`fromJson`, `==`/`hashCode`, redacted `toString()` (omits tokens) | Good security practice (`toString` never prints tokens) — extend for `superadmin` (`SHR01-GAP-05`) |
| **Date-only strings kept as `String`** | `exam_date`, `schedule_date`, `generated_date` (`schedule_dtos.dart:72, 182, 265`) | Avoids UTC-shift bugs on calendar dates — formalize as `LocalDate` (`YYYY-MM-DD`) |

### C.2 Confirmed Modeling Defects

1. **`SHR01-GAP-05` (P1 — `LoginResponse` cannot parse SuperAdmin login):**
   - `auth_dtos.dart:113-114, 127-130` declares `required this.refreshToken` as non-null `String refreshToken`. `/api/superadmin/login` returns **neither `refresh_token` nor `expires_in`** (`superadmin_router.py:639-647`), and `LoginResponse` has **no `role` field** (only `isStudent`).
2. **`ARC05-GAP-02` (P1 — Coercive defaults hide broken contracts as `0` or empty strings):**
   - `_toInt(null) → 0`, `_toDouble('bad') → 0.0`, `json['name']?.toString() ?? ''` turn renamed/missing backend fields into valid-looking zeros/empty labels instead of decode failures — the client-side counterpart of fabricated-zero bugs (`PAR09-GAP-06`, `ADM02-GAP-02`).
3. **`ARC05-GAP-03` (P1 — Answer-key field in test DTO & stringly-typed enums):**
   - `Question` (`diagnostic_test_dtos.dart:53, 75-77`) includes `String? correctAnswer` (`correct_answer`) with comment *"client MUST NOT display or utilize"*, and generates `toJson()` including `correct_answer` (`:99`). If a `Question` is ever serialized into a local draft (`ARC-02` §G), answer keys land on disk. (Backend must also strip it from `GET /diagnostic-test/{id}`, `STU-09` P0.)
   - Enums are raw strings compared inline: `MentorTopicDto.state` (`'UNTOUCHED' | 'LEARNING' | 'MASTERED' | 'WALL'`, `mentor_dtos.dart:37, 42`), `Question.questionType` (`'single_correct'`, `'multiple_correct'`, `'numerical'`, `'integer'`, `:54, 92-94`), status strings mapped via `EklavyaStatus.fromString` (`SHR11-GAP-03`).
4. **`ARC05-GAP-04` / `ADM20-GAP-02` (P2 — Casing, money & date-type drift):**
   - Legacy `/api/*` uses **snake_case**; SuperAdmin Question/Flashcard/Cutoff/PYQ-doc endpoints use **camelCase** (`examId`, `subjectId`, `statementHtml`, `correctOption`, `totalCount`, `size_bytes` mixed — `ADM-20` §C.2).
   - Money is integer **paise** in `SubscriptionPlan.price`, `OrderResponse.amount`, and `TransactionRecord.amount`, **but float rupees** (`amount_inr`) in `/api/superadmin/payments/report` (`ADM09-GAP-05`).
   - Admin `totalCount` vs `total` vs `total_parents`/`total_students` pagination keys vary by endpoint (`ADM-20` §C.2).

---

## D. Canonical Data Modeling Specification

### D.1 Placement & Naming

- **Wire DTOs:** `lib/features/<feature>/data/dtos/<feature>_dtos.dart` (unified plural `dtos/`, `ARC-01` §F), class suffix `Dto` for new models (existing unsuffixed DTOs like `DiagnosticTest`, `Schedule` may keep their names to avoid churn, documented as wire/domain-shared models per `ARC-02` §D.2).
- **Domain models:** `lib/features/<feature>/domain/models/<feature>.dart` for entities with business behavior or wire-independent shape (`Subscription`, `Entitlements`, `PaymentOrder`, `TestDraft`, `AdminUserSummary`).
- **Request DTOs:** Immutable, `toJson()` omits null optional fields (`includeIfNull: false` or explicit map) so optional query/body fields are not sent as `"key": null` unless the API explicitly expects null.

### D.2 Strict vs. Lenient Parsing Rules (`ARC05-GAP-02`)

| Field Kind | Examples | Parsing Rule | On Missing / Wrong Type |
|---|---|---|---|
| **Required identity & keys** | `token`, `order_id`, `test_id`, `analytics_id`, `question_id`, `child_id`, `plan_id` | **Strict** (`reqString(json, 'order_id')`) — non-empty `String` | Throw `FormatException` → mapped to `ApiErrorType.decode` (`CONTRACT_DECODE_ERROR`) by `guardApiCall` (`ARC-02` Step 2) |
| **Required scores, amounts & counts** | `total_score`, `max_score`, `amount` (paise), `total_questions`, `correct_options` | **Strict numeric** (`reqInt` / `reqNum`) — accept JSON `int`, `double` with integral value, or numeric string; **never** default missing required score to `0` | Throw `FormatException` → `CONTRACT_DECODE_ERROR` |
| **Optional numeric / nullable metrics** | `confidence`, `peer_percentile`, `pipeline_lag_seconds`, `duration_minutes` | **Nullable** (`optDouble`, `optInt`) — `null` stays `null` (renders `—`, never fabricated `0`) | `null` → `null`; non-numeric garbage → `FormatException` |
| **Optional display text** | `description`, `instructions`, `topic`, `subtitle` | Lenient (`optString` → `null` or `''` only when UI treats empty as absent) | `null` / `''` |
| **Lists & maps** | `options`, `features`, `locked_topics`, `counts` | Accept `List`/`Map`; coerce elements via `toString()` for string lists; default **absent** optional list to `const []` | Wrong container type on required list → `FormatException` |
| **Polymorphic legacy fields** | `weak_topics` (string or list — `PAR02-GAP-01`), `detail` (`String` or `List` — `SHR-03`) | Dedicated normalizer (`stringOrListToStrings`, `parseErrorEnvelope`) | Normalize both shapes explicitly |
| **Unknown enum values** | New backend status added before app update | Typed enum with **`unknown` fallback** (`fromWire` keeps raw string in `rawStatus` for diagnostics) | Never crash; render neutral `StatusPill` (`SHR11-GAP-03`) |
| **Unknown extra JSON keys** | Backend adds a new field | **Ignore** (forward-compatible) — do **not** enable `disallowUnrecognizedKeys: true` in production | Ignored safely |

### D.3 Shared JSON Helpers (`core/utils/json_parsing.dart` — replaces 18 private `_toInt` copies)

- `reqString(Map<String, dynamic> j, String key)`
- `optString(Map<String, dynamic> j, String key)`
- `reqInt(Map<String, dynamic> j, String key)` / `optInt(...)` / `reqDouble(...)` / `optDouble(...)`
- `reqBool(Map<String, dynamic> j, String key, {bool defaultValue = false})`
- `stringList(dynamic v)` / `stringMap(dynamic v)`
- `utcDateTime(dynamic v)` — accepts ISO-8601 `String` (with or without `Z`), epoch seconds/ms `num`, or Firestore-serialized map; normalizes to **UTC `DateTime`** (`toUtc()`).
- `localDate(dynamic v)` — validates strict `YYYY-MM-DD` calendar date (no timezone conversion; used for `exam_date`, `schedule_date`, briefing `date`).
- `paiseFromDynamic(dynamic v, {String? rupeeKey, Map<String, dynamic>? json})` — converts legacy float `amount_inr` (`(v * 100).round()`) to exact integer paise at the DTO boundary (`ADM09-GAP-05`).

### D.4 Timestamps, Dates, Money & Progress

| Concept | Dart Type | Wire Format | Rule |
|---|---|---|---|
| **Instant in time** | `DateTime` (always `.toUtc()`) | ISO-8601 string (`...Z` or offset) or epoch | Display in device local / IST (`Asia/Calcutta`) at the UI layer only |
| **Calendar date** | `LocalDate` (or validated `String` `YYYY-MM-DD`) | `"2026-12-16"` | Never parse as UTC midnight and shift a day in negative offsets (`PAR08-GAP-06`) |
| **Money** | `int` (`amountPaise`) | Integer paise (`99900`) or legacy float INR (`999.0`) | Convert float INR → paise in DTO; format `₹` in UI (`SHR-07`) |
| **Progress / ratio** | `double` in **`0.0–1.0`** | Fraction or `0–100` pct | Normalize once via `normalizeProgressFraction` (`SHR11-GAP-01`) |
| **Equality & copying** | Immutable classes with `==`, `hashCode`, `copyWith` | — | Handwritten (existing style) or Freezed **only if owner approves plugin** |

---

## E. Canonical Shared Enums & Domain Types

### E.1 Typed Enums (`@JsonEnum` / `fromWire`)

| Enum | Wire Values | Fallback / Notes |
|---|---|---|
| `AppRole` | `student` (also inferred from `is_student: true` / `child_id`), `parent`, `superadmin` | Replaces `isStudent: bool` (`SHR-01` §H.1) |
| `LoginProvider` | `password`, `google`, `phone`, `admin` | Client-side session metadata |
| `PlanTier` | `free`, `premium_monthly`, `premium_yearly`, custom admin plan IDs | Keep `planId: String` + `isPremium => planId != 'free'` so new admin plans don't break (`ADM07-GAP-05`) |
| `SubscriptionState` | `active`, `expired`, `cancelled`, `pending`, `revoked`, `free`, `unknown` | Pairs with `cancelAtPeriodEnd` (`SHR-06` §E.2) |
| `EntitlementSource` | `student`, `parent`, `free` | From `/api/hermes/entitlements.source` |
| `TransactionState` | `pending`, `completed`, `failed`, `refunded`, `unknown` | From `TransactionRecord.status` (`SHR-07` §E.2) |
| `DiagnosticTestState` | `scheduled`, `available`, `in_progress`, `submitted`, `completed`, `expired`, `abandoned`, `unknown` | Distinguish `scheduled` vs `available` (`PAR07-GAP-04`) |
| `QuestionKind` | `single_correct`, `multiple_correct`, `numerical`, `integer`, `unknown` | Replaces raw string checks (`diagnostic_test_dtos.dart:92-94`) |
| `MasteryState` | `UNTOUCHED`, `LEARNING`, `MASTERED`, `WALL`, `unknown` | Replaces `MentorTopicDto.state` string + `conceptWallLocked` (`mentor_dtos.dart:41-42`) |
| `ModerationReportStatus` | `open`, `in_review`, `resolved`, `rejected` / `dismissed`, `unknown` | Distinct from boolean `success` (`ADM18-GAP-04`) |

### E.2 Canonical Domain Models Required for Missing Flows

| Domain Model | Key Typed Fields | Replaces / Fixes |
|---|---|---|
| `AuthSession` / updated `Session` | `role: AppRole`, `actorId`, `token`, `refreshToken: String?`, `obtainedAt`, `expiresAt` | `SHR01-GAP-05` (SuperAdmin has no refresh token) |
| `PaymentOrder` | `orderId`, `publicKeyId` (`key_id`), `amountPaise`, `currency`, `receipt`, `createdAt`, `status` | `PaymentOrderDto` missing `key_id` (`STU18-GAP-02`) |
| `Subscription` & `SubscriptionStatus` | `planId`, `planName`, `state`, `isActive`, `cancelAtPeriodEnd`, `startDate`, `endDate`, `daysRemaining`, `amountPaidPaise` | Typed replacement for `Map<String, dynamic>` (`SHR-06`) |
| `Entitlements` | `plan`, `planId`, `source: EntitlementSource`, `hermesChatDailyCap`, `hermesDailySummary`, `hermesScorePrediction`, `hermesWeeklyReport`, `hermesMonthlyReport`, `aiSimilarQuestions`, `aiRankPrediction` | Server-driven Premium gating (`SHR-06` §H) |
| `Transaction` | `transactionId`, `orderId`, `paymentId?`, `amountPaise`, `currency`, `state: TransactionState`, `planId`, `errorMessage?`, `createdAt`, `updatedAt?`, `completedAt?` | Payment History (`PAR15-GAP-02`) |
| `AdminPagedResult<T>` | `items: List<T>`, `total: int`, `limit: int`, `offset: int` | Normalizes `totalCount` / `total` / `total_parents`+`total_students` (`ADM20-GAP-02`) |
| `AdminUserSummary` | `uid`, `role`, `name`, `email?`, `planId`, `effectiveStatus`, `source`, `linkedChildCount`, `lastActiveAt?` | Sanitized list DTO (`ADM03-GAP-06`, `ADM20-GAP-03`) |

---

## F. Backend Wire-Format Normalization Rules

| Quirk (Verified in Backend) | Wire Example | DTO Normalization Rule |
|---|---|---|
| **SuperAdmin CMS uses camelCase** (`ADM20-GAP-02`) | `{"examId": "jee_main", "statementHtml": "...", "correctOption": "B", "totalCount": 42}` | Explicit `@JsonKey(name: 'examId')` (do **not** apply global `fieldRename: snake` to admin CMS DTOs) |
| **Admin `/payments/report` uses float INR & `total_transactions`** | `{"amount_inr": 999.0, "total_transactions": 12}` | Convert to `amountPaise = 99900` and `total = 12` in DTO (`ADM09-GAP-05`) |
| **`weak_topics` may be `List` or `String`** | `["Rotational Motion"]` or `"Rotational Motion"` | `stringListOrSingle(v)` → `List<String>` (`PAR02-GAP-01`) |
| **Boolean `status: true` collides with report `status`** | `{"status": true, "report_status": "resolved"}` (target) vs legacy `{"status": true}` overwriting `"resolved"` | Read `report_status` when present; tolerate legacy boolean `status` separately from `success` (`ADM18-GAP-04`) |
| **Login role inference** | Parent has `role: "parent"`; Student has `is_student: true` + `child_id`; Admin has `role: "superadmin"` + `admin_id` | Normalize role from explicit `role` → `is_student`/`child_id` → endpoint context (`SHR01-GAP-06`) |
| **Answer keys in list vs. detail endpoints** | List endpoints must omit `correct_answer`, `solutionHtml`, full schedules (`ADM20-GAP-03`) | Separate lightweight `*SummaryDto` (no answer fields) from editor-only `*DetailDto` |
| **Schedule generation status `queued` after completion** | `{"job_id": "...", "status": "queued"}` while doc is `completed` (`SHR04-GAP-02`) | Always confirm via `GET /generation/status/{job_id}` until backend Step 2 of `SHR-04` lands |

---

## G. Security, Privacy & Local Persistence Rules

1. **Strip answer keys at the client boundary (`ARC05-GAP-03`):**
   - Remove `correctAnswer` from the test-taking `Question` model used by the runner (or keep a separate `AdminQuestionEditorDto` for SuperAdmin CMS only).
   - Mark any legacy answer field `@JsonKey(name: 'correct_answer', includeToJson: false)` so `toJson()` can **never** write it into local drafts or logs (`diagnostic_test_dtos.dart:99`).
2. **Redacted `toString()`:** Never include `token`, `refreshToken`, `password`, `otp`, `signature`, or `apiKey` in `toString()` (follow `Session.toString()`, `session.dart:114-115`).
3. **No secrets in models:** `PaymentOrder.publicKeyId` (`rzp_test_*`/`rzp_live_*`) is public; `RAZORPAY_KEY_SECRET` and `GOOGLE_API_KEY` must never appear in any Dart class.
4. **Bounded local persistence:** Local draft DTOs store only `{testId, studentId, answers, flagged, remainingSeconds, updatedAt}` (`TestProgressBlob`), never full question payloads or answer keys (`ARC-02` §G).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Create shared strict parsers (`lib/core/utils/json_parsing.dart`):**
   - Implement §D.3 helpers (`reqString`, `reqInt`, `optInt`, `reqDouble`, `optDouble`, `stringListOrSingle`, `utcDateTime`, `localDate`, `paiseFromDynamic`).
   - Replace copy-pasted `_toInt`/`_toDouble` across all 18 `*dtos.dart` files with these shared helpers, using **strict** variants for identity/score/money fields (`ARC05-GAP-02`).
2. **Fix auth/session models (`SHR01-GAP-05`/`06`):**
   - Make `LoginResponse.refreshToken` nullable (`String?`), add `role` and `adminId`, and update `Session` to use `AppRole` + nullable `refreshToken` (with v1 storage migration per `SHR-01` §H.1).
3. **Remove answer-key serialization & type enums (`ARC05-GAP-03`):**
   - Exclude `correct_answer` from client test-taking DTO `toJson()` (or split runner vs. admin editor DTOs); introduce §E.1 enums (`QuestionKind`, `MasteryState`, `DiagnosticTestState`, `TransactionState`) with `unknown` fallbacks.
4. **Unify codegen & folder conventions (`ARC-01` §F):**
   - Standardize on `data/dtos/`; prefer `@JsonSerializable()` for new request/response DTOs (explicit `@JsonKey(name: ...)` for camelCase admin endpoints); keep handwritten `fromJson` only where polymorphic normalization is required, calling shared helpers.
   - Run `dart run build_runner build --delete-conflicting-outputs` and commit updated `.g.dart` files atomically with DTO changes.
5. **Add missing payment, entitlement & SuperAdmin DTOs:** Implement §E.2 models (`PaymentOrder`, `Subscription`, `Entitlements`, `Transaction`, `AdminPagedResult<T>`, `AdminUserSummary`) matching `SHR-06`, `SHR-07`, and `ADM-20` sanitized contracts.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Add shared strict JSON helpers (`ARC05-GAP-02`):** Create `core/utils/json_parsing.dart` with unit tests covering `int`/`double`/numeric-string, `null`, wrong-type `FormatException`, date-only, UTC timestamps, and float-INR→paise | One tested parsing utility across all features | None |
| 2 | **Fix `LoginResponse`, `Session` & answer-key leakage (`SHR01-GAP-05`, `ARC05-GAP-03`):** Nullable `refreshToken`, `AppRole`, strip `correct_answer` from runner `toJson()` / split admin editor DTO | SuperAdmin login parses; local drafts never contain answer keys | `SHR-01` Step 4 |
| 3 | **Introduce typed enums with `unknown` fallback (`ARC05-GAP-03`, `SHR11-GAP-03`):** Replace stringly-typed `state`, `questionType`, `status` fields; update `StatusPill` mapping | Exhaustive `switch` expressions; unknown backend values render neutral pill without crashing | Step 1 |
| 4 | **Migrate DTOs to shared helpers & normalize wire quirks:** Update all 18 `*dtos.dart` files (strict identity/scores, `weak_topics` normalizer, admin camelCase keys, `totalCount`→`total`, float INR→paise) + regenerate `.g.dart` | Zero silent `0`/`''` on missing required IDs/scores; uniform `data/dtos/` | Steps 1–3; `ARC-01` Step 2 |
| 5 | **Add missing payment/entitlement/admin domain models (`ARC-02` §D.2):** Implement §E.2 models + `toDomain()` mappers so domain interfaces stop returning DTOs/`Map` | Domain layer free of wire artifacts (`ARC02-T01`/`02`) | `SHR-06` Step 5, `SHR-07` Step 5, `ADM-21` Wave 1 |
| 6 | **Add OpenAPI ↔ Dart contract fixtures (§J):** Check sanitized JSON fixtures from backend tests into `test/fixtures/` and verify every DTO parses them | Backend↔Flutter contract drift caught in CI (`ADM20-GAP-06`) | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `ARC05-T01` | SuperAdmin login JSON (`token`, no `refresh_token`, no `expires_in`) | Unit test (`auth_dtos_test.dart`) | Parses successfully with `role == AppRole.superadmin` and `refreshToken == null` (`SHR01-GAP-05`) |
| `ARC05-T02` | Missing/renamed required ID or score (`order_id`, `analytics_id`, `total_score`) | Unit test | Throws `FormatException` → `ApiErrorType.decode` (never silently `0` or `''` `ARC05-GAP-02`) |
| `ARC05-T03` | Numeric coercion (`4`, `4.0`, `"4"`, `null`, `"abc"`) | Unit test | Valid numerics parse; `null` optional → `null`; `"abc"` on required → `FormatException` |
| `ARC05-T04` | Question DTO local serialization | Unit test | `Question.toJson()` **never** contains `correct_answer` (`ARC05-GAP-03`) |
| `ARC05-T05` | Unknown enum value from future backend (`status: "paused_new"`) | Unit + widget test | Maps to `unknown`, preserves raw string for diagnostics, renders neutral `StatusPill` without throwing |
| `ARC05-T06` | Admin camelCase CMS payload (`examId`, `statementHtml`, `totalCount`) | Unit test (`test/fixtures/`) | Parses losslessly into typed Dart fields and normalizes `totalCount` → `total` (`ADM20-GAP-02`) |
| `ARC05-T07` | Money precision (`99900` paise, `"999.0"` float INR in admin report) | Unit test | Both normalize to exact `int` `99900` paise (`₹999.00` display, no float rounding drift) |
| `ARC05-T08` | Date-only vs. UTC instant (`"2026-12-16"` exam date vs. `"2026-12-16T18:30:00Z"`) | Unit test | `localDate` preserves `2026-12-16` across all device timezones; `utcDateTime` converts to UTC accurately |
| `ARC05-T09` | Polymorphic `weak_topics` & `detail` | Unit test | Both `String` and `List<String>` parse to `List<String>`; both `String` and `List` `detail` map cleanly (`PAR02-GAP-01`, `SHR-03`) |
| `ARC05-T10` | Progress fraction normalization (`0.75` vs `75`) | Unit test | Both yield `0.75` for `GlassProgress` with zero assertion errors (`SHR11-GAP-01`) |
| `ARC05-T11` | Codegen freshness | CI (`build_runner` diff check) | Running `build_runner build` produces zero uncommitted `.g.dart` diffs |
| `ARC05-T12` | Redacted `toString()` | Unit test | Printing `Session`, `PaymentOrder`, or login DTOs never leaks raw token/signature strings |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR01-GAP-05` (P1 — `LoginResponse` requires `refresh_token` and omits `role`, breaking SuperAdmin parsing):**
   - **Evidence:** `auth_dtos.dart:113-114, 127-130` (`required this.refreshToken`, non-null `String`); `/api/superadmin/login` returns no `refresh_token`/`expires_in` (`superadmin_router.py:639-647`).
   - **Required fix:** Step 2.

2. **`ARC05-GAP-02` (P1 — Coercive `_toInt → 0` / `?? ''` defaults mask schema drift):**
   - **Evidence:** Copy-pasted coercers in `diagnostic_test_dtos.dart:6-25`, `mentor_dtos.dart:11-16, 45-53`, `payment_dtos.dart:8-13, 42-44`, `analytics_dtos.dart`, `schedule_dtos.dart`.
   - **Required fix:** Steps 1 & 4 (§D.2 strict vs. optional rules).

3. **`ARC05-GAP-03` (P1 — `Question.correctAnswer` included in `toJson()` & stringly-typed enums):**
   - **Evidence:** `diagnostic_test_dtos.dart:75-77, 99`; `mentor_dtos.dart:37, 41-42`; `EklavyaStatus.fromString` (`status_pill.dart:35-45`).
   - **Required fix:** Steps 2–3.

4. **`ARC05-GAP-04` / `ADM20-GAP-02` (P2 — `dto/` vs `dtos/`, codegen vs. manual split, camelCase admin keys, float INR & `totalCount` drift):**
   - **Evidence:** 10 codegen vs. 8 manual DTO files; `ADM-20` §C.2 envelope/casing table.
   - **Required fix:** Steps 4–5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Keep `json_serializable` as the default for new DTOs — handwritten `fromJson` is justified only for polymorphic/legacy-normalized payloads, and must call `core/utils/json_parsing.dart`.
- **Recommendation:** Store backend JSON fixtures (with all PII/secrets removed) in `Android_App/test/fixtures/` and run Dart DTO parse tests against the same fixtures asserted by FastAPI tests (`ADM22` Step 1) for true contract testing.
- **Assumption:** Freezed is **optional**, not required; handwritten immutable models with `copyWith`/`==` remain fully supported.
