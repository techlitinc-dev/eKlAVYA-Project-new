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
      'bg-[#6C5CE7] hover:bg-[#5b4bc4] active:bg-[#4d3eb0] text-[#F5F6FA] border border-[#A29BFE]',
    secondary:
      'glass-strong hover:bg-white/20 active:bg-white/25 text-[#F5F6FA] border border-white/25',
    ghost:
      'bg-transparent hover:bg-white/10 active:bg-white/15 text-[#F5F6FA] border border-transparent',
    danger:
      'bg-[#D63031] hover:bg-[#b82829] active:bg-[#992021] text-[#F5F6FA] border border-[#ff7675]',
  };

  const disabledClasses =
    'opacity-40 cursor-not-allowed hover:bg-transparent active:bg-transparent hover:border-inherit pointer-events-none';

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
        focus:outline-none focus:ring-2 focus:ring-[#A29BFE] focus:ring-offset-1 focus:ring-offset-[#0B1026]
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

