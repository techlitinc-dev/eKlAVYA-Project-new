import React from 'react';
import { Check } from 'lucide-react';

export interface GlassChipProps extends Omit<React.ButtonHTMLAttributes<HTMLButtonElement>, 'onSelect'> {
  label: string;
  selected?: boolean;
  onSelect?: (selected: boolean) => void;
  leadingIcon?: React.ReactNode;
  disabled?: boolean;
  className?: string;
}

export const GlassChip: React.FC<GlassChipProps> = ({
  label,
  selected = false,
  onSelect,
  leadingIcon,
  disabled = false,
  className = '',
  onClick,
  ...props
}) => {
  const handleClick = (e: React.MouseEvent<HTMLButtonElement>) => {
    if (disabled) return;
    if (onSelect) onSelect(!selected);
    if (onClick) onClick(e);
  };

  const selectedClasses = selected
    ? 'bg-[var(--color-primary)]/24 border-[var(--color-primary-variant)] text-[var(--color-text-primary)] font-medium'
    : 'glass-strong border-[var(--color-glass-border)] text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-[var(--color-glass-surface-strong)]';

  return (
    <button
      type="button"
      role="checkbox"
      aria-checked={selected}
      disabled={disabled}
      aria-disabled={disabled}
      onClick={handleClick}
      className={`
        inline-flex items-center gap-1.5 min-h-[36px] px-3 py-1.5 rounded-lg border text-sm
        transition-all duration-150 cursor-pointer select-none
        focus:outline-none focus:ring-2 focus:ring-[var(--color-primary-variant)]
        ${disabled ? 'opacity-40 cursor-not-allowed pointer-events-none' : ''}
        ${selectedClasses}
        ${className}
      `}
      {...props}
    >
      {selected ? (
        <Check className="w-4 h-4 text-[var(--color-primary-variant)] shrink-0" aria-hidden="true" />
      ) : (
        leadingIcon && <span className="w-4 h-4 flex items-center justify-center shrink-0">{leadingIcon}</span>
      )}
      <span>{label}</span>
    </button>
  );
};
