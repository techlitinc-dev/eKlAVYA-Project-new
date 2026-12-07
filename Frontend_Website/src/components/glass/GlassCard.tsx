import React from 'react';

export interface GlassCardProps extends React.HTMLAttributes<HTMLDivElement> {
  children: React.ReactNode;
  strong?: boolean;
  fallback?: boolean;
  className?: string;
}

export const GlassCard: React.FC<GlassCardProps> = ({
  children,
  strong = false,
  fallback = false,
  className = '',
  ...props
}) => {
  const baseClass = strong ? 'glass-strong' : 'glass';
  const fallbackClass = fallback ? 'glass-fallback' : '';

  return (
    <div
      className={`rounded-2xl p-6 ${baseClass} ${fallbackClass} ${className}`}
      {...props}
    >
      {children}
    </div>
  );
};

