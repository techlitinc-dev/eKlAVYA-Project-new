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
      bg: 'bg-[#A29BFE]/12',
      border: 'border-[#A29BFE]',
      text: 'text-[#A29BFE]',
    },
    IN_PROGRESS: {
      icon: <Play className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[#00CEC9]/12',
      border: 'border-[#00CEC9]',
      text: 'text-[#00CEC9]',
    },
    COMPLETED: {
      icon: <CheckCircle2 className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[#00B894]/12',
      border: 'border-[#00B894]',
      text: 'text-[#00B894]',
    },
    FAILED: {
      icon: <XCircle className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[#D63031]/12',
      border: 'border-[#D63031]',
      text: 'text-[#D63031]',
    },
    PENDING: {
      icon: <Hourglass className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[#FDCB6E]/12',
      border: 'border-[#FDCB6E]',
      text: 'text-[#FDCB6E]',
    },
    INFO: {
      icon: <Info className="w-4 h-4 shrink-0" aria-hidden="true" />,
      bg: 'bg-[#A29BFE]/12',
      border: 'border-[#A29BFE]',
      text: 'text-[#A29BFE]',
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

