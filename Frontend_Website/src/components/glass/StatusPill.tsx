import React from 'react';
import {
  Clock,
  Play,
  CheckCircle2,
  XCircle,
  Hourglass,
  Info,
} from 'lucide-react';

export type StatusPillType =
  | 'SCHEDULED'
  | 'IN_PROGRESS'
  | 'COMPLETED'
  | 'FAILED'
  | 'PENDING'
  | 'INFO';

export interface StatusPillProps {
  status: StatusPillType;
  label: string;
  className?: string;
}

export const StatusPill: React.FC<StatusPillProps> = ({
  status,
  label,
  className = '',
}) => {
  const meta: Record<
    StatusPillType,
    { icon: React.ReactNode; bg: string; border: string; text: string }
  > = {
    SCHEDULED: {
      icon: <Clock className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-primary-variant)]/12',
      border: 'border-[var(--color-primary-variant)]',
      text: 'text-[var(--color-primary-variant)]',
    },
    IN_PROGRESS: {
      icon: <Play className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-secondary)]/12',
      border: 'border-[var(--color-secondary)]',
      text: 'text-[var(--color-secondary)]',
    },
    COMPLETED: {
      icon: <CheckCircle2 className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-success)]/12',
      border: 'border-[var(--color-success)]',
      text: 'text-[var(--color-success)]',
    },
    FAILED: {
      icon: <XCircle className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-error)]/12',
      border: 'border-[var(--color-error)]',
      text: 'text-[var(--color-error)]',
    },
    PENDING: {
      icon: <Hourglass className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-warning)]/12',
      border: 'border-[var(--color-warning)]',
      text: 'text-[var(--color-warning)]',
    },
    INFO: {
      icon: <Info className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[var(--color-primary-variant)]/12',
      border: 'border-[var(--color-primary-variant)]',
      text: 'text-[var(--color-primary-variant)]',
    },
  };

  const { icon, bg, border, text } = meta[status] || meta.INFO;

  return (
    <span
      className={`
        inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border text-xs font-semibold
        select-none ${bg} ${border} ${text} ${className}
      `}
    >
      {icon}
      <span>{label}</span>
    </span>
  );
};

