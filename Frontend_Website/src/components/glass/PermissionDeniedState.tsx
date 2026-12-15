import React from 'react';
import { ShieldAlert } from 'lucide-react';
import { GlassButton } from './GlassButton';

export interface PermissionDeniedStateProps {
  title?: string;
  message: string;
  onBack?: () => void;
  backLabel?: string;
  className?: string;
}

export const PermissionDeniedState: React.FC<PermissionDeniedStateProps> = ({
  title = 'Access Denied',
  message,
  onBack,
  backLabel = 'Go Back',
  className = '',
}) => {
  return (
    <div
      role="alert"
      aria-live="assertive"
      className={`flex flex-col items-center justify-center p-8 text-center max-w-md mx-auto ${className}`}
    >
      <div className="w-16 h-16 mb-4 rounded-2xl bg-[var(--color-error)]/12 border border-[var(--color-error)] flex items-center justify-center text-[var(--color-error)]">
        <ShieldAlert className="w-8 h-8" aria-hidden="true" />
      </div>

      <h2 className="text-xl font-bold text-[var(--color-text-primary)] mb-2">{title}</h2>
      <p className="text-sm text-[var(--color-text-secondary)] max-w-xs mb-6">{message}</p>

      {onBack && (
        <GlassButton
          label={backLabel}
          onClick={onBack}
          kind="secondary"
        />
      )}
    </div>
  );
};

