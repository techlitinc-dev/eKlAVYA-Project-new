import React from 'react';
import { X } from 'lucide-react';

export interface GlassFilterChipProps {
  label: string;
  selected?: boolean;
  onSelect?: (selected: boolean) => void;
  onClear?: () => void;
  disabled?: boolean;
  className?: string;
}

export const GlassFilterChip: React.FC<GlassFilterChipProps> = ({
  label,
  selected = false,
  onSelect,
  onClear,
  disabled = false,
  className = '',
}) => {
  const selectedClasses = selected
    ? 'bg-[var(--color-primary)]/24 border-[var(--color-primary-variant)] text-[var(--color-text-primary)] font-medium'
    : 'glass-strong border-[var(--color-glass-border)] text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-[var(--color-glass-surface-strong)]';

  return (
    <span
      className={`
        inline-flex items-center gap-1.5 min-h-[36px] pl-3 pr-2 py-1.5 rounded-lg border text-sm
        transition-all duration-150 select-none
        ${disabled ? 'opacity-40 cursor-not-allowed' : ''}
        ${selectedClasses}
        ${className}
      `}
    >
      <button
        type="button"
        role="checkbox"
        aria-checked={selected}
        disabled={disabled}
        onClick={() => !disabled && onSelect && onSelect(!selected)}
        className="focus:outline-none focus:underline cursor-pointer"
      >
        {label}
      </button>

      {onClear && (
        <button
          type="button"
          aria-label={`Remove filter ${label}`}
          disabled={disabled}
          onClick={(e) => {
            e.stopPropagation();
            if (!disabled) onClear();
          }}
          className="p-1 rounded-md text-[var(--color-text-secondary)] hover:text-[var(--color-text-primary)] hover:bg-[var(--color-pressed-overlay)] focus:outline-none focus:ring-1 focus:ring-[var(--color-primary-variant)] cursor-pointer"
        >
          <X className="w-3.5 h-3.5" aria-hidden="true" />
        </button>
      )}
    </span>
  );
};

