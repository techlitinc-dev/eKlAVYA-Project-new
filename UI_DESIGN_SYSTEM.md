# eKlAVYA — Light Lavender Luxury Design System

**Version:** 3.0 (`lavender-luxury-3d-v3`)
**Direction:** Light Lavender Luxury + Modern Glassmorphism + Soft 3D Elements
**Platform:** `Frontend_Website` (React 19, TypeScript, Tailwind CSS v4, Vite 6)
**Source of truth:** `Frontend_Website/src/styles/tokens.css` → imported by `Frontend_Website/src/index.css`
**Shared primitives:** `src/components/glass/`, `src/components/Soft3DIcon.tsx`, `src/components/FloatingOrbs.tsx`, `src/components/PublicShell.tsx`, `src/components/auth/AuthSplitLayout.tsx`

---

## 1. Design Principles

1. **Bright, calm luxury — never dark mode.** Every screen sits on `#F8F5FF` with layered pastel-lavender gradients, floating blurred orbs, and a barely-visible abstract dot lattice (`fill-opacity: 0.055`). `html { color-scheme: light; }`.
2. **Layered pearl-white glass.** Cards use translucent pearl white (`rgb(255 255 255 / 0.62)`), `backdrop-filter: blur(16px) saturate(1.3)`, a soft lavender border (`rgb(167 139 250 / 0.26)`), a white specular top edge, and restrained purple shadows.
3. **Soft 3D depth, not heavy skeuomorphism.** Icon tiles and hero panels use gentle multi-stop gradients (`#FFFFFF → #F2EAFF`), inner top highlights, and diffused purple drop shadows (`0 8px 18px -6px rgb(109 69 198 / 0.2)`).
4. **Motion informs, never distracts.** 180–360 ms entrances, subtle hover elevation (`-1.5px`), animated progress sheens, and slow ambient orb drift — all disabled under `prefers-reduced-motion: reduce`.
5. **Zero business-logic coupling.** All styling is token- and component-driven; routes, guards, APIs, Firebase/Firestore, Gemini AI, Razorpay, and entitlements remain untouched.

---

## 2. Color Palette

### 2.1 Core Brand Palette

| Token | Hex / Value | Role |
|---|---|---|
| `--color-glass-bg-gradient-mid` | `#F8F5FF` | Primary application canvas |
| `--color-primary` | `#A78BFA` | Primary lavender — gradient start, accents, borders |
| `--color-primary-mid` | `#8B5CF6` | Mid violet — gradient midpoint, focus borders |
| `--color-primary-strong` | `#6D45C6` | Deep purple — gradient end, active labels (6.4:1 on white) |
| `--color-primary-variant` | `#6D45C6` | Links, icons, selected chips, section headings |
| `--color-soft-pink` | `#EADFFF` | Soft pink-lavender tint — progress tracks, duration pills |
| `--color-pearl` | `#FFFFFF` | Pearl white — card highlights, button text |
| `--color-text-primary` | `#30204F` | Main headings, card titles, stat values, input text (13.2:1 on white) |
| `--color-text-secondary` | `#6B5B85` | Body copy, descriptions (7.6:1 on white) |
| `--color-text-muted` | `#807394` | Captions, metadata, placeholders (4.4:1 on white) |
| `--color-accent-orchid` | `#D946EF` | Orchid highlight in headline gradients |

### 2.2 Semantic Status Tokens

| Token | Value | Text on White |
|---|---|---|
| `--color-success` | `#059669` (text `#047857`) | 5.5:1 |
| `--color-warning` | `#B45309` | 5.0:1 |
| `--color-error` | `#E11D48` (text `--color-danger-text: #BE123C`) | 6.3:1 |
| `--color-scrim` | `rgb(48 32 79 / 0.26)` | Soft purple modal/drawer backdrop |

### 2.3 Glass Tokens

| Token | Value |
|---|---|
| `--color-glass-surface` | `rgb(255 255 255 / 0.62)` |
| `--color-glass-surface-strong` | `rgb(255 255 255 / 0.84)` |
| `--color-glass-border` | `rgb(167 139 250 / 0.26)` |
| `--color-glass-highlight` | `rgb(255 255 255 / 0.95)` |
| `--color-glass-fallback-solid` | `#FBF9FF` |
| `--color-focus-ring` | `rgb(139 92 246 / 0.28)` |

---

## 3. Background & Atmosphere

- **`.glass-page-bg`:** Fixed three-stop vertical gradient (`#FAF8FF → #F8F5FF → #F2EBFF`) blended with three radial lavender/orchid auras.
- **`<FloatingOrbs />`:** Mounted once at the root of `PublicShell` and `AppShell` (`fixed inset-0 z-0 pointer-events-none`, `aria-hidden`):
  - `.bg-abstract-grid` — 28 px SVG dot lattice at 5.5% opacity.
  - Two slowly drifting blurred gradient orbs (`animate-float-slow`, `animate-float-delayed`).
  - Two small geometric glass accents (rotated rounded square + ring) visible on desktop.

---

## 4. Glass & Soft-3D Utilities

| Class / Component | Purpose |
|---|---|
| `.glass-panel` / `.glass` | Standard frosted pearl card (62% white, 16px blur) |
| `.glass-strong` | Elevated modal/menu surface (84% white, 24px blur) |
| `.glass-well` | White input/inset track (86% white, lavender border, inner shadow) |
| `.soft-3d-card` | Layered hero/pricing/auth panel (`155deg` white → `#F8F5FF`, dual inner edges, deep soft shadow) |
| `.soft-3d-icon` | Pearl-to-lavender 3D icon tile (`145deg`, top highlight, bottom inner shade) |
| `<Soft3DIcon tone size>` | Reusable tile: `tone = lavender \| mint \| amber \| rose \| sky`; `size = sm (32px) \| md (44px) \| lg (56px)` |
| `.btn-glow` | Lavender→purple gradient button (`#A78BFA → #8B5CF6 → #6D45C6`), white text, purple glow |
| `.text-gradient-lavender` | Purple→orchid display/price gradient (`#6D45C6 → #8B5CF6 → #C026D3`) |
| `.progress-sheen` | Animated lavender gradient sheen for progress bars |

---

## 5. Layouts & Key Experiences

### Split-Screen Authentication (`AuthSplitLayout`)
- **Desktop (`≥1024px`):** Two-column grid (`1.08fr / 1fr`):
  - **Left:** `.soft-3d-card` showcase panel with motivational headline, custom inline SVG illustration (open book, graduation cap, AI orbit rings, floating `E = mc²`, `πr²`, `F = ma` chips), floating "Hermes Socratic AI" & "Adaptive Mastery Graph" cards, and 3 value bullets.
  - **Right:** Frosted `.soft-3d-card` login/register/OTP/onboarding form with 5 glowing role/mode tabs.
- **Mobile (`<1024px`):** Compact "Learn smarter with Hermes AI" soft-3D banner above the full-width frosted form.

### Portals
- **Student Dashboard:** Layered `.soft-3d-card` welcome hero + 4 soft-3D stat tiles (Streak, XP, Mastered, Predicted Score), Daily Dose Sprint card with `.progress-sheen` + `.btn-glow`, soft-3D Subscription banner.
- **Parent Dashboard:** Frosted pill tab bar, `.soft-3d-card` child switcher, 4 soft-3D KPI cards, pastel attention flags, shared premium pricing panel.
- **SuperAdmin Dashboard:** Frosted governance tab bar, 4 headline KPI cards with large soft-3D icon tiles, animated subject/exam distribution bars.
- **Subscription & Plans:** Three `.soft-3d-card` pricing tiers; Premium Yearly highlighted with soft-pink wash, purple glow border, and floating gradient "BEST VALUE" pill; gradient price typography.

---

## 6. Motion Specification

| Utility | Timing | Use |
|---|---|---|
| `.animate-page-enter` | `360ms cubic-bezier(0.2,0,0,1)` | Route content entrance (`opacity` + `translateY(8px)`) |
| `.animate-scaleUp` / `.animate-fadeIn` | `250ms` | Modals, dialogs, bottom sheets |
| `.dropdown-enter` | `180ms` | Dropdown/popover menus |
| `.animate-float-slow` / `.animate-float-delayed` | `7s` / `9s` | Ambient orbs & showcase chips (`translateY(-12px)`) |
| `.progress-sheen` | `2.8s linear infinite` | Background-position sweep on progress bars |
| Hover lift | `150–250ms` | `-1.5px` on buttons, `-0.5` to `-1.5` on cards |

All animations collapse to `0.01ms` under `prefers-reduced-motion: reduce`.

---

## 7. Shared Component Library

Import from `src/components/glass/`:
`GlassCard`, `GlassButton` (`primary | secondary | ghost | danger`), `GlassIconButton`, `GlassTextField`, `GlassChip`, `GlassFilterChip`, `GlassDialog`, `ConfirmDialog`, `GlassBottomSheet`, `DataTable`, `StatusPill`, `GlassProgress`, `TestQuestionCard`, `ResultCard`, `AnalysisCard`, `ScheduleCard`, `EmptyState`, `ErrorState`, `SkeletonLoader`, `FilterBar`, `PermissionDeniedState`.

Accessibility: WCAG 2.1 AA text contrast, visible `#6D45C6` focus outlines, ≥ 44×44 px touch targets, icon + text status pills, bound form labels, focus-trapped dialogs.
