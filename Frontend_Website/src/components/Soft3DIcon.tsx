import React from 'react';

export type Soft3DTone = 'lavender' | 'mint' | 'amber' | 'rose' | 'sky';

export interface Soft3DIconProps {
  children: React.ReactNode;
  tone?: Soft3DTone;
  size?: 'sm' | 'md' | 'lg';
  className?: string;
}

const toneClasses: Record<Soft3DTone, string> = {
  lavender: 'text-[var(--color-primary-strong)]',
  mint: 'text-emerald-600',
  amber: 'text-amber-600',
  rose: 'text-rose-600',
  sky: 'text-sky-600',
};

const sizeClasses: Record<NonNullable<Soft3DIconProps['size']>, string> = {
  sm: 'w-8 h-8 rounded-xl [&_svg]:w-4 [&_svg]:h-4',
  md: 'w-11 h-11 rounded-2xl [&_svg]:w-5 [&_svg]:h-5',
  lg: 'w-14 h-14 rounded-2xl [&_svg]:w-7 [&_svg]:h-7',
};

export const Soft3DIcon: React.FC<Soft3DIconProps> = ({
  children,
  tone = 'lavender',
  size = 'md',
  className = '',
}) => (
  <div
    className={`soft-3d-icon flex items-center justify-center shrink-0 ${toneClasses[tone]} ${sizeClasses[size]} ${className}`}
    aria-hidden="true"
  >
    {children}
  </div>
);

export default Soft3DIcon;
