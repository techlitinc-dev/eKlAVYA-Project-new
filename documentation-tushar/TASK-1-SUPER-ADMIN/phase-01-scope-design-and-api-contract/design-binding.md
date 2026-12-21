# Phase 01 — Design System Binding (`design-binding.md`)

**Status:** Authoritative visual & component contract for Task 1 (Task 1.3 deliverable).  
**Source of truth:** [`Frontend_Website/src/styles/tokens.css`](../../../../Frontend_Website/src/styles/tokens.css) and [`Frontend_Website/src/components/glass/`](../../../../Frontend_Website/src/components/glass/index.ts).  
**Explicit rejection:** Root `design.md` §7.1 (stale dark-slate palette) is **rejected** and **must not** be used (see `ANALYSIS.MD` §4.1).

---

## 1. Bound Tokens (`Frontend_Website/src/styles/tokens.css` verbatim)

### Canvas & Dot Lattice
- **`.glass-page-bg`**:
  - `background-color: #f8f5ff;`
  - Base vertical gradient: `linear-gradient(180deg, #faf8ff 0%, #f8f5ff 48%, #f2ebff 100%)`
  - Theme tokens: `--color-glass-bg-gradient-start: #faf8ff`, `--color-glass-bg-gradient-mid: #f8f5ff`, `--color-glass-bg-gradient-end: #f1eaff`
  - Ambient radial washes: `rgb(167 139 250 / 0.28)`, `rgb(234 223 255 / 0.85)`, `rgb(196 181 253 / 0.32)`
- **`.bg-abstract-grid`**: subtle violet SVG dot lattice (`#6D45C6` at `0.055` opacity, 28×28 px).

### Surfaces
- **`.glass`** / **`.glass-panel`**: `--color-glass-surface: rgb(255 255 255 / 0.62)`, `backdrop-filter: blur(16px) saturate(1.3)`, border `1px solid var(--color-glass-border)` (`rgb(167 139 250 / 0.26)`), top specular highlight `--color-glass-highlight: rgb(255 255 255 / 0.95)`.
- **`.glass-strong`**: `--color-glass-surface-strong: rgb(255 255 255 / 0.84)`, `backdrop-filter: blur(var(--blur-lg)) saturate(1.35)` (`--blur-lg: 24px`).
- **`.soft-3d-card`**: `linear-gradient(155deg, rgb(255 255 255 / 0.9) 0%, rgb(248 245 255 / 0.72) 100%)`, border `1px solid rgb(167 139 250 / 0.28)`.
- **`.glass-well`**: `background-color: rgb(255 255 255 / 0.86)`, border `1px solid rgb(167 139 250 / 0.3)` (used by form inputs / inset containers).
- **Fallback solid**: `--color-glass-fallback-solid: #fbf9ff`.

### Brand & Accent Palette
| Token | Value | Role |
|---|---|---|
| `--color-primary` | `#a78bfa` | Soft lavender highlight / gradient start |
| `--color-primary-mid` | `#8b5cf6` | Mid violet |
| `--color-primary-strong` | `#6d45c6` | Primary interactive strong violet |
| `--color-primary-deep` | `#5732a8` | Deep violet emphasis |
| `--color-primary-variant` | `#6d45c6` | Active borders / chip / status variant |
| `--color-secondary` | `#7c3aed` | Secondary violet (`IN_PROGRESS` pill, accents) |
| `--color-accent-orchid` | `#d946ef` | Orchid accent |
| `--color-pearl` | `#ffffff` | Pearl white |
| `--color-soft-pink` | `#eadfff` | Soft lavender-pink wash |

### Semantic Status Colors
| Token | Value | Role |
|---|---|---|
| `--color-success` | `#059669` | Healthy / published / completed |
| `--color-warning` | `#b45309` | Pending / degraded / caution |
| `--color-error` | `#e11d48` | Error / failed / destructive border |
| `--color-danger-text` | `#be123c` | AA-readable destructive text on light glass |

### Typography Colors
| Token | Value | Role |
|---|---|---|
| `--color-text-primary` | `#30204f` | Headings, table cells, primary copy |
| `--color-text-secondary` | `#6b5b85` | Descriptions, labels, helper copy |
| `--color-text-muted` | `#807394` | Captions, timestamps, muted metadata |
| `--color-text-disabled` | `rgb(128 115 148 / 0.48)` | Placeholders / disabled labels |

---

## 2. Bound Shared Primitives (`Frontend_Website/src/components/glass/`)

The SuperAdmin portal **must** reuse these 13 shared primitives verbatim (no forked component set; only Phase 09 domain-specific widgets may sit alongside them):

1. `GlassCard` (`GlassCard.tsx`) — `strong`, `hover`, `fallback` pearl-glass containers
2. `GlassButton` (`GlassButton.tsx`) — `kind`: `'primary' | 'secondary' | 'ghost' | 'danger'`, `loading`, `icon`
3. `GlassTextField` (`GlassTextField.tsx`) — `.glass-well` input with label, helper, error, counter, icons
4. `GlassChip` (`GlassChip.tsx`) — selectable filter/tag chip
5. `GlassDialog` (`GlassDialog.tsx`) — modal dialog with `preventScrimClose`, focus return, destructive action support
6. `GlassBottomSheet` (`GlassBottomSheet.tsx`) — responsive mobile sheet (used by `FilterBar` and detail drawers)
7. `StatusPill` (`StatusPill.tsx`) — `SCHEDULED | IN_PROGRESS | COMPLETED | FAILED | PENDING | INFO`
8. `DataTable` (`DataTable.tsx`) — sortable headers, loading `SkeletonLoader` rows, `EmptyState`, pagination
9. `FilterBar` (`FilterBar.tsx`) — desktop select row + mobile `GlassBottomSheet` filter drawer + reset
10. `SkeletonLoader` (`SkeletonLoader.tsx`) — shimmer loading placeholder
11. `EmptyState` (`EmptyState.tsx`) — zero-data panel with optional CTA
12. `ErrorState` (`ErrorState.tsx`) — error alert panel with retry action
13. `ConfirmDialog` (`ConfirmDialog.tsx`) — typed-confirmation / checkbox destructive-action gate

---

## 3. Target Portal Shell Layout (Phase 09 Implementation Target)

- **Shell (`SuperadminPanel.tsx`)**:
  - **Canvas**: `.glass-page-bg` + `.bg-abstract-grid`
  - **Left Sidebar** (collapsible on mobile, fixed rail on desktop) with 5 grouped navigation sections:
    1. **Overview**
       - Dashboard (`/superadmin/dashboard`)
    2. **Governance**
       - Users (`/superadmin/users`)
       - Subscriptions (`/superadmin/subscriptions`)
    3. **Content**
       - Questions (`/superadmin/questions`)
       - Content (`/superadmin/content`) — Flashcards + College Cutoffs tabs
    4. **Operations**
       - Assessments (`/superadmin/assessments`)
       - Monitoring (`/superadmin/monitoring/tests`, `/superadmin/monitoring/submissions`, `/superadmin/monitoring/ai-results`, `/superadmin/monitoring/schedules`)
    5. **System**
       - AI Settings (`/superadmin/ai-settings`) — Guardrails + Audit Logs tabs
  - **Top Bar**:
    - Environment badge (e.g., `DEV` / `STAGING` / `PRODUCTION` via `StatusPill` / chip)
    - Authenticated SuperAdmin identity (`email` / `name`)
    - Logout button (`POST /api/superadmin/logout` + session clear)
- **Layout drift note (`D-22`)**: Existing `SuperadminPanel.tsx` currently renders a 2-group horizontal tab strip inside `AppShell` without the dedicated left-sidebar 5-group structure and top-bar environment/identity/logout strip; refactoring `SuperadminPanel.tsx` to match this target layout is owned by **Phase 09**.

---

## 4. Render Check Verification (Task 1.3 Test)

- Temporary throwaway route: `/superadmin/design-check` → [`SuperAdminDesignCheck.tsx`](../../../../Frontend_Website/src/superadmin/pages/SuperAdminDesignCheck.tsx) wired in [`App.tsx`](../../../../Frontend_Website/src/App.tsx).
- Mounts one interactive/visible instance of all 13 bound primitives on `.glass-page-bg.bg-abstract-grid` with `.glass-panel` / `.glass-strong` / `.soft-3d-card` / `.glass-well` surfaces and `.btn-glow` / `GlassButton kind="primary"` CTAs.
- Verified with `cd Frontend_Website && npm run build` (`tsc -b && vite build`) with zero TypeScript errors and zero Tailwind resolution warnings.
