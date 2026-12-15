import React from 'react';

export interface GlassProgressProps {
  value?: number | null; // 0.0 to 1.0 (or null for indeterminate)
  label?: string;
  className?: string;
}

export const GlassProgress: React.FC<GlassProgressProps> = ({
  value,
  label,
  className = '',
}) => {
  const isIndeterminate = value === null || value === undefined;
  const clamped = isIndeterminate ? 0 : Math.min(100, Math.max(0, value * 100));
  const rounded = Math.round(clamped);

  return (
    <div className={`flex flex-col gap-1.5 w-full ${className}`}>
      {label && (
        <div className="flex justify-between items-center text-xs text-[var(--color-text-secondary)]">
          <span>{label}</span>
          {!isIndeterminate && <span className="font-medium text-[var(--color-text-primary)]">{rounded}%</span>}
        </div>
      )}

      <div
        role="progressbar"
        aria-valuenow={isIndeterminate ? undefined : rounded}
        aria-valuemin={0}
        aria-valuemax={100}
        aria-label={label || 'Progress'}
        className="w-full h-1.5 rounded-full glass-well overflow-hidden relative"
      >
        {isIndeterminate ? (
          <div className="h-full bg-gradient-to-r from-[var(--color-primary)] to-[var(--color-accent-orchid)] rounded-full animate-pulse w-1/3 absolute inset-y-0" />
        ) : (
          <div
            className="h-full bg-gradient-to-r from-[var(--color-primary-strong)] to-[var(--color-primary)] rounded-full shadow-glow-purple transition-all duration-250 ease-out"
            style={{ width: `${clamped}%` }}
          />
        )}
      </div>
    </div>
  );
};

