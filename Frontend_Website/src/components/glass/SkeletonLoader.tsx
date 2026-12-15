import React from 'react';

export interface SkeletonLoaderProps {
  width?: string | number;
  height?: string | number;
  rounded?: string;
  className?: string;
}

export const SkeletonLoader: React.FC<SkeletonLoaderProps> = ({
  width = '100%',
  height = '1rem',
  rounded = 'rounded-xl',
  className = '',
}) => {
  return (
    <div
      role="status"
      aria-label="Loading"
      className={`
        glass-strong overflow-hidden relative shrink-0
        before:absolute before:inset-0
        before:-translate-x-full
        before:animate-[shimmer_1.5s_infinite]
        before:bg-gradient-to-r
        before:from-transparent before:via-[var(--color-primary)]/15 before:to-transparent
        ${rounded} ${className}
      `}
      style={{
        width: typeof width === 'number' ? `${width}px` : width,
        height: typeof height === 'number' ? `${height}px` : height,
      }}
    >
      <span className="sr-only">Loading...</span>
    </div>
  );
};

