import React from 'react';
import { AlertTriangle } from 'lucide-react';
import { GlassButton } from './GlassButton';

export interface ErrorStateProps {
  title?: string;
  message: string;
  onRetry?: () => void;
  retryLabel?: string;
  className?: string;
}

export const ErrorState: React.FC<ErrorStateProps> = ({
  title = 'Something went wrong',
  message,
  onRetry,
  retryLabel = 'Retry',
  className = '',
}) => {
  return (
    <div
      role="alert"
      aria-live="assertive"
      className={`flex flex-col items-center justify-center p-8 text-center max-w-md mx-auto ${className}`}
    >
      <div className="w-14 h-14 mb-4 rounded-2xl bg-[var(--color-error)]/12 border border-[var(--color-error)] flex items-center justify-center text-[var(--color-error)]">
        <AlertTriangle className="w-7 h-7" aria-hidden="true" />
      </div>

      <h3 className="text-lg font-semibold text-[var(--color-text-primary)] mb-1">{title}</h3>
      <p className="text-sm text-[var(--color-text-secondary)] max-w-xs mb-6">{message}</p>

      {onRetry && (
        <GlassButton
          label={retryLabel}
          onClick={onRetry}
          kind="secondary"
        />
      )}
    </div>
  );
};

