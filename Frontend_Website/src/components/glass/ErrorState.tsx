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
      <div className="w-14 h-14 mb-4 rounded-2xl bg-[#D63031]/12 border border-[#D63031] flex items-center justify-center text-[#D63031]">
        <AlertTriangle className="w-7 h-7" aria-hidden="true" />
      </div>

      <h3 className="text-lg font-semibold text-[#F5F6FA] mb-1">{title}</h3>
      <p className="text-sm text-[#B8F5F6FA] max-w-xs mb-6">{message}</p>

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

