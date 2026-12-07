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
        <div className="flex justify-between items-center text-xs text-[#B8F5F6FA]">
          <span>{label}</span>
          {!isIndeterminate && <span className="font-medium text-[#F5F6FA]">{rounded}%</span>}
        </div>
      )}

      <div
        role="progressbar"
        aria-valuenow={isIndeterminate ? undefined : rounded}
        aria-valuemin={0}
        aria-valuemax={100}
        aria-label={label || 'Progress'}
        className="w-full h-1 rounded-full glass-strong overflow-hidden relative"
      >
        {isIndeterminate ? (
          <div className="h-full bg-[#00CEC9] rounded-full animate-pulse w-1/3 absolute inset-y-0" />
        ) : (
          <div
            className="h-full bg-[#6C5CE7] rounded-full transition-all duration-250 ease-out"
            style={{ width: `${clamped}%` }}
          />
        )}
      </div>
    </div>
  );
};

