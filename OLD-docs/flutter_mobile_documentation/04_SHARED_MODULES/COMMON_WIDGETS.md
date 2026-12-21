# SHR-11 — Shared Common Widgets & Component Contracts

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-11` |
| **Module Name** | Shared Presentational Widget Catalog, Prop Parity, Composition Rules & Accessibility Contracts |
| **Persona** | **Shared** — Public/Auth, Student, Parent, and SuperAdmin across React Web (`components/glass/`) and Flutter (`core/design_system/components/`) |
| **Priority** | **P1 / P2** (**`GlassProgress` requires `0.0–1.0` on both platforms — `0–100` callers assert/clamp to 100%** `SHR11-GAP-01`; **Flutter lacks `DataTable`, `FilterBar`, `ConfirmDialog`, `PermissionDeniedState`, `Soft3DIconTile`** `SHR11-GAP-02`; **Web↔Flutter prop drift & `dynamic` icon types** `SHR11-GAP-03`) |
| **Dependencies** | `SHR-10` (`THEME_AND_DESIGN_SYSTEM.md` — tokens & visual recipes), `SHR-04` (`ERROR_HANDLING.md` — state widgets); consumed by every persona module |
| **Current implementation status** | **Partially implemented.** **Web:** 21 shared components in `src/components/glass/` (+ `Soft3DIcon.tsx`). **Flutter:** 16 component files in `lib/core/design_system/components/` + `GlassSurface` + `design_system_catalog_page.dart`. Core cards, buttons, inputs, chips, dialogs, progress, result/schedule/analysis/question cards, and loading/empty/error states exist on both platforms, **but** several props diverge, Flutter uses `dynamic` icon types and duplicate alias parameters, and 5 Web components have no Flutter counterpart |
| **Source files analysed** | `Frontend_Website/src/components/glass/*.tsx` (all 21 files), `Frontend_Website/src/components/Soft3DIcon.tsx`, `Android_App/lib/core/design_system/components/*.dart` (all 16 files), `Android_App/lib/core/design_system/{glass_surface,design_system_catalog_page}.dart` |

---

## B. Module Purpose

- **Why this module exists:** To give developers **one canonical reference** for every reusable UI widget — its exact props, allowed values, loading/disabled behavior, accessibility contract, and Web↔Flutter equivalent — so screens compose shared primitives instead of inventing one-off buttons, dialogs, progress bars, or tables.
- **Architectural rule:** **Shared widgets are purely presentational.** They never import Dio/Axios, `SessionManager`, Firestore, or Riverpod providers; they receive data via constructor/props and emit user intents via callbacks (`onPressed`, `onRetry`, `onSelectOption`, `onPageChange`).
- **Expected outcome:** Visual and behavioral fixes (Light Lavender tokens, focus rings, loading spinners, 0.0–1.0 progress clamping) land **once** in the shared widget and propagate safely to all three portals.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Component Inventory & Web ↔ Flutter Parity Matrix

| Component | Web (`src/components/glass/`) | Flutter (`core/design_system/components/`) | Parity Status & Drift |
|---|---|---|---|
| **Surface / Card** | `GlassCard.tsx`: `{children, strong?, fallback?, hover?, className?}` | `glass_card.dart` → `GlassSurface`: `{child, padding, margin?, borderRadius?, elevation?, blur?, isStrong?, borderColor?, width?, height?}` | **Prop drift (`SHR11-GAP-03`):** Flutter lacks `hover` / `onTap` convenience and `fallback` override (uses `GlassCapabilities`) |
| **Button** | `GlassButton.tsx`: `{label, kind?, icon?: ReactNode, loading?, disabled?, fullWidth?, className?, ...buttonAttrs}` | `glass_button.dart`: `{label='', text?, onPressed?, kind?, variant?, icon?: IconData?, isLoading?, loading?, isEnabled?, enabled?, isFullWidth?, fullWidth?}` | **Duplicate aliases (`SHR11-GAP-03`):** Flutter has `label`/`text`, `kind`/`variant`, `isLoading`/`loading`, `isEnabled`/`enabled`, `isFullWidth`/`fullWidth`; `icon` is `IconData` (no custom widget badge) |
| **Icon Button** | `GlassIconButton.tsx`: `{icon: ReactNode, 'aria-label': string (required), loading?, disabled?, className?}` — 44×44px | `glass_button.dart` → `GlassIconButton`: `{icon: IconData, semanticsLabel?, tooltip?, onPressed?, isEnabled?, enabled?, isLoading?, loading?}` | **Partially aligned:** Flutter `semanticsLabel` optional — must be required for icon-only buttons (`SHR11-GAP-03`) |
| **Text Field** | `GlassTextField.tsx`: `{label, error?, helperText?, counterText?, prefixIcon?: ReactNode, suffixIcon?: ReactNode, containerClassName?, ...inputAttrs}` | `glass_text_field.dart`: `{label, controller?, hintText?, hint?, errorText?, obscureText?, keyboardType?, textInputAction?, prefixIcon?: dynamic, suffixIcon?: dynamic, onChanged?, onSubmitted?, maxLength?, counterText?, isEnabled?}` | **Type-unsafe & drift:** Flutter `prefixIcon`/`suffixIcon` are **`dynamic`** (`:36-37`); `error` vs `errorText`; `helperText` missing in Flutter; `hint`/`hintText` alias |
| **Dialog** | `GlassDialog.tsx`: `{isOpen, title, description?, children?, confirmLabel?, cancelLabel?, onConfirm?, onCancel?, isDestructive?, isLoading?, preventScrimClose?}` | `glass_dialog.dart`: `{title, content: String (required!), confirmLabel, onConfirm?, dismissLabel?, onDismiss?, isDestructive, child?, confirmEnabled, confirmLoading}` | **Prop drift:** Flutter requires `content: String` even when `child` is supplied; `cancelLabel` vs `dismissLabel`; `isLoading` vs `confirmLoading`; visibility via `showDialog` vs `isOpen` |
| **Confirm Dialog** | `ConfirmDialog.tsx`: `{isOpen, title, description, confirmTextRequired?, requireCheckbox?, checkboxLabel?, confirmLabel?, cancelLabel?, onConfirm, onCancel, isLoading?, isDestructive?}` | **Not implemented** (`SHR11-GAP-02`) | **Missing in Flutter** — blocks safe admin/user destructive confirmations |
| **Bottom Sheet** | `GlassBottomSheet.tsx`: `{isOpen, onClose, title?, children, showDragHandle?}` | `glass_bottom_sheet.dart`: `{title?, child, showDragHandle}` (via `showModalBottomSheet`) | **Aligned conceptually** |
| **Chip / Filter Chip** | `GlassChip.tsx`: `{label, selected?, onSelect?, leadingIcon?, disabled?}`; `GlassFilterChip.tsx`: adds `onClear?` | `glass_chip.dart`: `GlassChip` & `GlassFilterChip` `{label, isSelected?, selected?, onSelected?, onDeleted?, leadingIcon?: IconData?, isEnabled?, enabled?}` | **Aligned + aliases:** `onClear` (Web) ↔ `onDeleted` (Flutter) |
| **Status Pill** | `StatusPill.tsx`: `{status: 'SCHEDULED'\|'IN_PROGRESS'\|'COMPLETED'\|'FAILED'\|'PENDING'\|'INFO', label}` | `status_pill.dart`: `{status: EklavyaStatus (6 values), type?: StatusPillType (success/warning/error/info/neutral), label}` + `EklavyaStatus.fromString` | **Drift:** Two overlapping Flutter enums (`EklavyaStatus` + `StatusPillType`); `fromString` maps `'expired'`/`'abandoned'` → `failed` (`:41`) |
| **Progress** | `GlassProgress.tsx`: `{value?: number \| null, label?, className?}` — **`0.0–1.0`** (clamps `0–100`%) | `glass_progress.dart`: `{value?: double, label?, height=4.0}` — **`0.0–1.0`** (`assert` `:23`) | **Aligned contract, dangerous misuse (`SHR11-GAP-01`):** passing `0–100` asserts in debug / renders 100% in release (`PAR12-GAP-04`) |
| **Skeleton** | `SkeletonLoader.tsx`: `{width?: string\|number, height?, rounded?, className?}` | `skeleton_loader.dart`: `{width?: double, height, radius}` | **Aligned** |
| **Empty / Error / Permission** | `EmptyState.tsx`, `ErrorState.tsx`, `PermissionDeniedState.tsx` (`{title?, message, onBack?, backLabel?}`) | `empty_state.dart`, `error_state.dart` — **no `PermissionDeniedState`** (`SHR11-GAP-02`) | **Missing `PermissionDeniedState` in Flutter** |
| **Data Table & Filter Bar** | `DataTable.tsx` (generic `<T>`: `columns[{key, header, render?, sortable?}]`, `rows`, `loading`, `sortKey/Direction/onSort`, `page/pageSize/totalRows/onPageChange`, `emptyTitle/Message`); `FilterBar.tsx` (`filters: FilterGroup[]`, `onFilterChange`, `onReset`) | **Not implemented** (`SHR11-GAP-02`) | **Missing in Flutter** — required for SuperAdmin Users/Questions/Payments/Audit & Student PYQ filters |
| **Domain Cards** | `ResultCard`, `ScheduleCard`, `AnalysisCard`, `TestQuestionCard` | `result_card.dart`, `schedule_card.dart`, `analysis_card.dart`, `test_question_card.dart` | **Aligned props:** `{percentage, score, totalMarks, examType}`, `{dayNumber, date, topics, completedHours, totalHours, progress, status?}`, `{title, rows}`, `{questionNumber, stem, options, selectedOptionIndex, onSelectOption}` |
| **Math / Rich Text** | KaTeX (`katex`) + `dompurify` sanitization in markdown/math renderers | `latex_renderer.dart` (`LatexRenderer{content, style?}` using `flutter_math_fork`, parses `$…$` / `$$…$$`) | **Platform-specific implementations** — sanitize HTML on Web; never render raw HTML in Flutter |
| **Soft 3D & Upgrade / Offline** | `Soft3DIcon.tsx` + `.soft-3d-card`; ad-hoc upgrade/offline banners | **Not implemented** as shared widgets (`SHR11-GAP-02`) | Add `Soft3DIconTile`, `UpgradePromptCard`, `OfflineBanner`, `OtpInputRow` |

---

## D. Canonical Usage Contracts (Preventing Integration Bugs)

### D.1 `GlassProgress` — Strict `0.0 … 1.0` Scale (`SHR11-GAP-01`)

- **Rule:** `value` is always a fraction in **`[0.0, 1.0]`**, or `null` for indeterminate loading. Both implementations multiply by `100` internally (`GlassProgress.tsx:15`, `glass_progress.dart:73`).
- **Normalization helper (required at call sites):** Backend fields vary (`progress: 0.75` vs. `progress_pct: 75` vs. `completed_hours / total_hours`). Convert once when mapping DTO → widget:
  - If field is `0–100` percentage → `value = (pct / 100).clamp(0.0, 1.0)`.
  - If ratio of counts/hours → `value = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0`.
  - Never pass raw `progress` without verifying its unit (`PAR12-GAP-04`).

### D.2 Buttons & Async Actions

- **Single-submit guarantee:** When `loading == true` (or `isLoading`), the widget **must** disable pointer/keyboard activation and expose `aria-busy="true"` / `Semantics(liveRegion: true, label: 'Loading')`.
- **Idempotency:** Disabling while loading prevents UI double-taps, but payment/order/assignment submissions must still rely on backend idempotency (`SHR-07`).
- **Labels:** Primary gradient buttons use **`onPrimary` (`#FFFFFF`)** text/icons (`SHR-10` §E.3); never pass `textPrimary` onto a gradient fill.

### D.3 Text Fields & Forms

- **Labels & errors:** Every input has a persistent visible `label` (not placeholder-only). `error` (Web) / `errorText` (Flutter) renders inline in `#BE123C` and sets `aria-invalid="true"` / error semantics.
- **Password & OTP:** Password fields provide an obscure-toggle `GlassIconButton` with `aria-label="Show password"` / `"Hide password"`; OTP fields use `OtpInputRow` (6-char alphanumeric email, 6-digit numeric phone) with SMS/email autofill hints (`SHR-01` §H.7).
- **Type safety (`SHR11-GAP-03`):** Flutter `prefixIcon` / `suffixIcon` must be typed `Widget?` (never `dynamic`).

### D.4 Dialogs, Sheets & Destructive Confirmations

- **Focus & dismissal:** Trap focus on open; restore focus to the trigger on close; `Escape` (Web) / back button (Flutter) dismisses **unless** `preventScrimClose` / non-dismissible loading is active.
- **Destructive actions:** Use `ConfirmDialog` (type-to-confirm or explicit checkbox for irreversible deletes/revokes) with the item name/ID in `description`. Keep the dialog open on `409`/`503` failure and show the error inline (`SHR-04` §H.4).

### D.5 Tables, Filters & Lists

- **`DataTable`:** Server-driven sorting (`onSort(key)`) and pagination (`page`, `pageSize`, `totalRows`, `onPageChange`) — never sort only the current page and claim global order. Render `SkeletonLoader` rows while `loading`, `EmptyState(emptyTitle, emptyMessage)` when `rows.isEmpty && !loading`.
- **Responsive behavior (`SHR11-GAP-04`):** Below `768px`, render `DataTable` as stacked **cards** (primary column as title, remaining columns as label:value rows, actions in a bottom row) rather than forcing horizontal page overflow.
- **`FilterBar`:** Emits `(filterId, value)` and `onReset()`; active filters reflected in URL query params on Web and controller state on Flutter (`ADM12-GAP-03`).

### D.6 Math & Rich Content Safety

- **Web:** Sanitize any HTML/Markdown with `dompurify` before `dangerouslySetInnerHTML`; render math with KaTeX `throwOnError: false`.
- **Flutter:** Render plain text + `$…$` / `$$…$$` via `LatexRenderer` (`flutter_math_fork`); **never** use a WebView with unrestricted JavaScript to render question HTML.

---

## E. Composition Workflow

```mermaid
flowchart TD
    A[Feature Screen / Route] --> B[Watch role-scoped Riverpod provider<br/>or Web hook]
    B --> C{Async State}
    C -->|Loading - no data| D[SkeletonLoader / DataTable loading rows]
    C -->|Loading - has data| E[Keep content + linear GlassProgress value=null]
    C -->|Error| F{ApiError category SHR-04}
    F -->|401| G[SessionExpired -> role login]
    F -->|403 Premium| H[UpgradePromptCard]
    F -->|403 Role| I[PermissionDeniedState]
    F -->|Network / 5xx / Decode| J[ErrorState message + onRetry]
    C -->|Data empty / 404 optional| K[EmptyState title + message + CTA]
    C -->|Data ready| L[Compose GlassCard, StatusPill,<br/>TestQuestionCard, ResultCard, DataTable]
    L --> M[User action -> GlassButton loading=true<br/>-> Repository -> success refresh or inline error]
```

---

## F. Widget-to-Data Boundary Rules

1. **No network imports in shared widgets:** `components/glass/` and `core/design_system/` must remain free of API/session imports (verified today — preserve this).
2. **Explicit callbacks only:** Pagination, sorting, filtering, option selection, retry, and confirmation are delegated to the parent screen/controller.
3. **Server-truth labels:** `StatusPill.label` comes from real state; `EklavyaStatus.fromString` fallback to `info` for unknown strings must never mask an unrecognized failure state (`SHR11-GAP-03`).
4. **No dummy defaults:** Optional numeric props (`score`, `totalMarks`, `percentage`) must be supplied from real DTOs; if data is absent, render `EmptyState`/`—`, never `0` or `100`.

---

## G. Accessibility Contract per Widget

| Widget | Web ARIA / Keyboard | Flutter Semantics / Touch |
|---|---|---|
| `GlassButton` / `GlassIconButton` | Native `<button type="button">`, `disabled`, `aria-busy`, `aria-label` required on icon-only; `:focus-visible` 2px ring | ≥48×48dp target; `Semantics(button: true, enabled:, label:)`; `GlassIconButton.semanticsLabel` required |
| `GlassTextField` | `<label htmlFor>` linked to input `id`; `aria-invalid`, `aria-describedby` → error/helper | `Semantics(textField: true, label:, error:)`; visible label above field |
| `GlassDialog` / `ConfirmDialog` | `role="dialog"` `aria-modal="true"`, focus trap, Escape, restore focus | `showDialog` barrier, `Semantics(scopesRoute: true, namesRoute: true)`, back-button guard while loading |
| `GlassBottomSheet` | `role="dialog"` `aria-modal`, drag handle `aria-hidden` | `showModalBottomSheet(isScrollControlled: true)`, drag handle excluded from semantics |
| `GlassProgress` | `role="progressbar"` `aria-valuemin=0` `aria-valuemax=100` `aria-valuenow` | `Semantics(label:, value: '75%')` |
| `StatusPill` | Icon `aria-hidden` + text label (never color alone) | Icon + text inside single semantic node |
| `ErrorState` / `EmptyState` | `role="alert"` `aria-live="assertive"` / `role="status"` | `Semantics(liveRegion: true)` on error |
| `DataTable` | Semantic `<table>` `<caption>` `<th scope="col">` `aria-sort` | Header semantics + card layout on narrow screens with labeled rows |

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Normalize existing widgets without breaking call sites (`SHR11-GAP-03`):**
   - Keep existing constructor parameters working; mark duplicate aliases (`text`, `variant`, `isLoading`, `enabled`, `fullWidth`, `isSelected`, `hint`) `@Deprecated` in favor of one canonical name per widget, and consolidate internally.
   - Change `GlassTextField.prefixIcon` / `suffixIcon` from `dynamic` to `Widget?` (`glass_text_field.dart:36-37`); add `helperText`.
   - Make `GlassDialog.content` optional (`String? content`) when `child` is provided (`glass_dialog.dart:34, 40`), add `cancelLabel` alias for `dismissLabel`, and add `preventScrimClose`.
   - Add `onTap` + `hover` (desktop/tablet pointer) to `GlassCard` so clickable cards don't hand-roll `InkWell` + `GlassSurface` incorrectly (which clips splash outside rounded corners).
   - Make `GlassIconButton.semanticsLabel` required.
2. **Add missing shared widgets in `core/design_system/components/` (`SHR11-GAP-02`):**
   - `ResponsiveDataTable<T>`: accepts `columns` (`key`, `header`, `cellBuilder`, `sortable`), `rows`, `isLoading`, `sortKey`, `sortDirection`, `onSort`, `page`, `pageSize`, `totalRows`, `onPageChange`, `emptyTitle`, `emptyMessage`. Renders a frosted table at `≥768dp` and stacked `GlassCard` rows below `768dp`.
   - `FilterBar`: accepts `List<FilterGroup>` (`id`, `label`, `options`, `selectedValue`), `onFilterChange`, `onReset`; renders horizontally scrollable `GlassFilterChip`s on phones and a wrapped bar on desktop.
   - `ConfirmDialog`: mirrors Web `ConfirmDialog.tsx` (`title`, `description`, `confirmTextRequired?`, `requireCheckbox?`, `checkboxLabel?`, `confirmLabel`, `isLoading`, `isDestructive`, `errorMessage?`); returns `Future<bool>` via `showDialog`.
   - `PermissionDeniedState`: mirrors Web (`title = 'Access Denied'`, `message`, `onBack`, `backLabel`).
   - `Soft3DIconTile`: `56×56` rounded tile per `SHR-10` §E.4 (`icon`, `gradient` optional).
   - `UpgradePromptCard`: `{featureTitle, description, currentPlan, onUpgrade}` — Light Lavender Premium card with `Soft3DIconTile` and `GlassButton('View Plans')`.
   - `OfflineBanner`: `{lastUpdated?, onRetry}` — non-blocking amber-tinted banner.
   - `OtpInputRow`: `{length = 6, alphanumeric = false, onCompleted, enabled}` — auto-advance, paste support, resend countdown slot.
3. **Progress normalization utility (`SHR11-GAP-01`):**
   - Add `double normalizeProgressFraction(num? raw, {bool isPercentage = false})` clamping to `0.0–1.0`, and audit every `GlassProgress`, `ResultCard`, `ScheduleCard`, and `AnalysisCard` call site in `lib/features/` so `0–100` values are divided by `100` exactly once (`PAR12-GAP-04`).
4. **Consolidate `StatusPill` enums & catalog page:**
   - Deprecate the redundant `StatusPillType` wrapper or unify it with `EklavyaStatus` (adding `cancelled`/`refunded`/`premium`/`mock` variants so `'expired'` isn't forced into `'failed'` styling); update `design_system_catalog_page.dart` to showcase every widget in Light Lavender across all states (enabled, loading, disabled, error, empty, dark-text-on-light-glass).

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Audit & fix `0–100` vs `0.0–1.0` progress call sites (`SHR11-GAP-01`, `PAR12-GAP-04`):** Add `normalizeProgressFraction` and fix all `GlassProgress`/score-ring callers in schedule, results, syllabus coverage, and admin dashboards | Zero assertion crashes or stuck-at-100% progress bars | None |
| 2 | **Harden existing Flutter widget types & defaults (`SHR11-GAP-03`):** Type `prefixIcon`/`suffixIcon` as `Widget?`, make `GlassDialog.content` optional when `child` is set, require `GlassIconButton.semanticsLabel`, add `GlassCard.onTap`, deprecate duplicate aliases, unify `StatusPill` enums | Type-safe, consistent widget API with zero breaking changes to feature screens | Step 1 |
| 3 | **Implement missing Flutter shared widgets (`SHR11-GAP-02`):** Build `ResponsiveDataTable`, `FilterBar`, `ConfirmDialog`, `PermissionDeniedState`, `Soft3DIconTile`, `UpgradePromptCard`, `OfflineBanner`, `OtpInputRow` per §H.2 | Full component parity for Student, Parent & SuperAdmin screens | `SHR-10` Steps 1–2 |
| 4 | **Add Web responsive card mode & shared upgrade/offline/OTP components (`SHR11-GAP-04`):** Extend `DataTable.tsx` with a `<768px` card layout; extract `UpgradePromptCard`, `OfflineBanner`, `OtpInputRow` into `components/glass/` | Web & Flutter share the same responsive and state patterns | `SHR-10` Step 3 |
| 5 | **Migrate feature screens onto shared widgets:** Replace ad-hoc tables/pagers in SuperAdmin (`ADM-03`, `ADM-09`, `ADM-12`, `ADM-17`) and native `prompt()`/`window.confirm` calls (`ADM03-GAP-07`) with the shared widgets | Zero native browser dialogs or one-off table markups | Steps 2–4; `ADM-21` Waves 2–5 |
| 6 | **Expand catalog & golden/widget tests (§J):** Update `design_system_catalog_page.dart` and add golden tests at 390dp & 768dp for every widget and state | Visual regression safety net for all three portals | Steps 1–5 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR11-T01` | `GlassProgress` scale (`0.0`, `0.5`, `1.0`, `null`, and `0–100` DTO inputs) | Flutter unit/widget + Web DOM | Renders `0%`, `50%`, `100%`, and indeterminate correctly; no `assert` failure on normalized `75%` input (`SHR11-GAP-01`) |
| `SHR11-T02` | Button loading & double-tap | Flutter widget + Web DOM | `loading=true` blocks second tap, shows spinner, preserves button width, uses white label on gradient |
| `SHR11-T03` | Text field type safety & a11y | `flutter analyze` + Web DOM | `prefixIcon`/`suffixIcon` accept any `Widget`; `<label for>` / `Semantics` links label, helper, and error |
| `SHR11-T04` | `GlassDialog` with `child` only & `ConfirmDialog` type-to-confirm | Flutter widget + Web DOM | Renders without requiring dummy `content` string; confirm disabled until exact text/checkbox satisfied; `409`/`503` keeps dialog open with inline error |
| `SHR11-T05` | `ResponsiveDataTable` at 390dp vs. 768dp | Flutter golden + Web DOM | 390dp renders stacked cards with zero horizontal overflow; 768dp renders semantic sortable/paginated table |
| `SHR11-T06` | `FilterBar` state & reset | Flutter widget + Web DOM | Selecting chips emits correct `(id, value)`; Reset clears all filters and reloads page 1 |
| `SHR11-T07` | `StatusPill` mapping | Flutter unit + Web DOM | All backend statuses (`scheduled`, `in_progress`, `completed`, `failed`, `pending`, `cancelled`, `expired`, `refunded`) map to distinct icon + pastel pill with AA contrast |
| `SHR11-T08` | `TestQuestionCard` selection & keyboard | Flutter widget + Web DOM | Selecting option B updates `selectedOptionIndex` without rebuilding scroll position; keyboard/screen-reader selectable |
| `SHR11-T09` | `LatexRenderer` / KaTeX safety | Widget + Web DOM | Inline `$x^2$` and display `$$…$$` render cleanly; malformed LaTeX falls back to plain text without crashing; Web HTML sanitized by DOMPurify |
| `SHR11-T10` | Focus trap & Escape/back dismissal | Web Chrome + Flutter widget | Tab stays inside open dialog/sheet; Escape/back closes unless `preventScrimClose`/loading; focus returns to trigger |
| `SHR11-T11` | Reduced motion in animated widgets | Flutter widget + Web Chrome | `GlassProgress`, `SkeletonLoader`, `GlassBottomSheet`, and hover transitions honor reduced-motion settings |
| `SHR11-T12` | Catalog visual review | `design_system_catalog_page` + Storybook-equivalent page | Every shared widget renders in Light Lavender across all states on phone & tablet |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR11-GAP-01` (P1 — `GlassProgress` `0.0–1.0` contract violated by `0–100` callers):**
   - **Evidence:** `glass_progress.dart:23` asserts `0.0 <= value <= 1.0`; `GlassProgress.tsx:4, 15` multiplies `value * 100` and clamps to `100`. Passing backend `0–100` percentages throws in debug and pins bars at 100% (`PAR12-GAP-04`).
   - **Required fix:** Step 1.

2. **`SHR11-GAP-02` (P1 — Missing Flutter counterparts for `DataTable`, `FilterBar`, `ConfirmDialog`, `PermissionDeniedState`, and `Soft3DIconTile`):**
   - **Evidence:** `Frontend_Website/src/components/glass/` exports all five; `Android_App/lib/core/design_system/components/` (16 files) has none of them, forcing SuperAdmin/forms screens to hand-roll inconsistent tables and confirmations (`ADM03-GAP-07` native `prompt()`).
   - **Required fix:** Steps 3 & 5.

3. **`SHR11-GAP-03` (P2 — Prop drift, duplicate aliases, `dynamic` icon types & `GlassDialog` required `content`):**
   - **Evidence:** `glass_text_field.dart:36-37` (`dynamic prefixIcon/suffixIcon`, `hint`/`hintText`); `glass_dialog.dart:34` (`required String content` even when `child` supplied, `dismissLabel` vs. `cancelLabel`); `glass_button.dart:37-48` (5 duplicate alias pairs); `status_pill.dart:8-58` (two overlapping enums; `expired`/`abandoned` → `failed`).
   - **Required fix:** Step 2.

4. **`SHR11-GAP-04` (P2 — Web `DataTable` lacks a narrow-screen card mode; math/HTML rendering differs by platform):**
   - **Evidence:** `DataTable.tsx:15-29` renders a `<table>` with horizontal overflow on mobile; Web uses KaTeX + DOMPurify while Flutter uses `LatexRenderer` (`flutter_math_fork`).
   - **Required fix:** Step 4.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Treat `SHR-10` (tokens) and `SHR-11` (widgets) as the **only** UI dependency for Phase 2–4 screen completion — do not introduce a third-party component kit (e.g., Material 3 default cards or shadcn/ui) that diverges from the Light Lavender glass language.
- **Recommendation:** Keep the catalog page (`design_system_catalog_page.dart`) and a Web `/design-system` preview route (dev-only) updated in the same PR whenever a shared widget changes.
- **Assumption:** Domain cards (`ResultCard`, `ScheduleCard`, `AnalysisCard`, `TestQuestionCard`) remain shared across Student, Parent, and SuperAdmin, with role-specific actions passed via optional callbacks rather than forked widgets.
