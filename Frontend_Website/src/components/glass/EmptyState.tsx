import React from 'react';
import { Inbox } from 'lucide-react';
import { GlassButton } from './GlassButton';

export interface EmptyStateProps {
  title: string;
  message: string;
  icon?: React.ReactNode;
  actionLabel?: string;
  onAction?: () => void;
  className?: string;
}

export const EmptyState: React.FC<EmptyStateProps> = ({
  title,
  message,
  icon,
  actionLabel,
  onAction,
  className = '',
}) => {
  return (
    <div
      role="status"
      className={`flex flex-col items-center justify-center p-8 text-center max-w-md mx-auto ${className}`}
    >
      <div className="w-14 h-14 mb-4 rounded-2xl glass-strong border border-white/20 flex items-center justify-center text-[#B8F5F6FA]">
        {icon || <Inbox className="w-7 h-7" aria-hidden="true" />}
      </div>

      <h3 className="text-lg font-semibold text-[#F5F6FA] mb-1">{title}</h3>
      <p className="text-sm text-[#B8F5F6FA] max-w-xs mb-6">{message}</p>

      {actionLabel && onAction && (
        <GlassButton
          label={actionLabel}
          onClick={onAction}
          kind="primary"
        />
      )}
    </div>
  );
};

