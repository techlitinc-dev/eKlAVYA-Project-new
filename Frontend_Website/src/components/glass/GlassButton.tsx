import React from 'react';
import { Loader2 } from 'lucide-react';

export type GlassButtonKind = 'primary' | 'secondary' | 'ghost' | 'danger';

export interface GlassButtonProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  label: string;
  kind?: GlassButtonKind;
  icon?: React.ReactNode;
  loading?: boolean;
  disabled?: boolean;
  fullWidth?: boolean;
  className?: string;
}

export const GlassButton: React.FC<GlassButtonProps> = ({
  label,
  kind = 'primary',
  icon,
  loading = false,
  disabled = false,
  fullWidth = false,
  className = '',
  onClick,
  type = 'button',
  ...props
}) => {
  const isActionDisabled = disabled || loading;

  const kindClasses: Record<GlassButtonKind, string> = {
    primary:
      'bg-gradient-to-r from-sky-400 via-[var(--color-primary)] to-[var(--color-primary-strong)] text-white border border-white/50 shadow-glow-purple hover:brightness-105 hover:-translate-y-px active:translate-y-0',
    secondary:
      'glass-strong hover:bg-[var(--color-glass-surface-strong)] active:bg-[var(--color-pressed-overlay)] text-[var(--color-text-primary)] border-[var(--color-glass-border)] hover:border-[var(--color-primary)]',
    ghost:
      'bg-transparent hover:bg-[var(--color-pressed-overlay)] active:bg-[var(--color-glass-surface)] text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] border border-transparent',
    danger:
      'bg-[var(--color-error)]/10 hover:bg-[var(--color-error)]/18 active:bg-[var(--color-error)]/24 text-[var(--color-danger-text)] border border-[var(--color-error)]/35',
  };

  const disabledClasses =
    'opacity-40 cursor-not-allowed hover:transform-none hover:filter-none pointer-events-none shadow-none';

  return (
    <button
      type={type}
      disabled={isActionDisabled}
      aria-disabled={isActionDisabled}
      aria-busy={loading}
      onClick={isActionDisabled ? undefined : onClick}
      className={`
        inline-flex items-center justify-center min-h-[44px] min-w-[44px] px-4 py-2.5 rounded-xl
        font-semibold text-sm transition-all duration-150 cursor-pointer select-none
        focus:outline-none focus-visible:ring-2 focus-visible:ring-[var(--color-primary)] focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--color-glass-bg-gradient-start)]
        ${fullWidth ? 'w-full' : ''}
        ${isActionDisabled ? disabledClasses : kindClasses[kind]}
        ${className}
      `}
      {...props}
    >
      {loading ? (
        <span className="flex items-center gap-2" aria-live="polite">
          <Loader2 className="w-4 h-4 animate-spin text-current" aria-hidden="true" />
          <span>Loading...</span>
        </span>
      ) : (
        <span className="flex items-center gap-2">
          {icon && <span className="w-5 h-5 flex items-center justify-center shrink-0">{icon}</span>}
          <span>{label}</span>
        </span>
      )}
    </button>
  );
};

