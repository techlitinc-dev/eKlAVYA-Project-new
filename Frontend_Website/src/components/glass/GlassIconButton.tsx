import React from 'react';
import { Loader2 } from 'lucide-react';

export interface GlassIconButtonProps extends React.ButtonHTMLAttributes<HTMLButtonElement> {
  icon: React.ReactNode;
  'aria-label': string;
  loading?: boolean;
  disabled?: boolean;
  className?: string;
}

export const GlassIconButton: React.FC<GlassIconButtonProps> = ({
  icon,
  'aria-label': ariaLabel,
  loading = false,
  disabled = false,
  className = '',
  onClick,
  type = 'button',
  ...props
}) => {
  const isActionDisabled = disabled || loading;

  return (
    <button
      type={type}
      aria-label={ariaLabel}
      title={ariaLabel}
      disabled={isActionDisabled}
      aria-disabled={isActionDisabled}
      aria-busy={loading}
      onClick={isActionDisabled ? undefined : onClick}
      className={`
        inline-flex items-center justify-center min-w-[44px] min-h-[44px] p-2.5 rounded-xl
        glass-strong text-[#F5F6FA] border border-white/25 transition-all duration-150 cursor-pointer
        hover:bg-white/20 active:bg-white/25
        focus:outline-none focus:ring-2 focus:ring-[#A29BFE] focus:ring-offset-1 focus:ring-offset-[#0B1026]
        ${isActionDisabled ? 'opacity-40 cursor-not-allowed pointer-events-none' : ''}
        ${className}
      `}
      {...props}
    >
      {loading ? (
        <Loader2 className="w-5 h-5 animate-spin text-[#F5F6FA]" aria-hidden="true" />
      ) : (
        <span className="w-5 h-5 flex items-center justify-center shrink-0">{icon}</span>
      )}
    </button>
  );
};

