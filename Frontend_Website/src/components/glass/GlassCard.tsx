import React from 'react';

export interface GlassCardProps extends React.HTMLAttributes<HTMLDivElement> {
  children: React.ReactNode;
  strong?: boolean;
  fallback?: boolean;
  hover?: boolean;
  className?: string;
}

export const GlassCard: React.FC<GlassCardProps> = ({
  children,
  strong = false,
  fallback = false,
  hover = false,
  className = '',
  ...props
}) => {
  const baseClass = strong ? 'glass-strong' : 'glass-panel';
  const fallbackClass = fallback ? 'glass-fallback' : '';
  const hoverClass = hover
    ? 'transition-all duration-200 hover:border-[var(--color-primary-variant)]/40 hover:shadow-lg hover:-translate-y-0.5'
    : '';

  return (
    <div
      className={`rounded-2xl p-6 ${baseClass} ${fallbackClass} ${hoverClass} ${className}`}
      {...props}
    >
      {children}
    </div>
  );
};
