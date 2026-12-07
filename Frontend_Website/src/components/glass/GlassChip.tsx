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
    ? 'bg-[#6C5CE7]/24 border-[#A29BFE] text-[#F5F6FA] font-medium'
    : 'glass-strong border-white/25 text-[#B8F5F6FA] hover:text-[#F5F6FA] hover:bg-white/20';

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
        focus:outline-none focus:ring-2 focus:ring-[#A29BFE]
        ${disabled ? 'opacity-40 cursor-not-allowed pointer-events-none' : ''}
        ${selectedClasses}
        ${className}
      `}
      {...props}
    >
      {selected ? (
        <Check className="w-4 h-4 text-[#A29BFE] shrink-0" aria-hidden="true" />
      ) : (
        leadingIcon && <span className="w-4 h-4 flex items-center justify-center shrink-0">{leadingIcon}</span>
      )}
      <span>{label}</span>
    </button>
  );
};
