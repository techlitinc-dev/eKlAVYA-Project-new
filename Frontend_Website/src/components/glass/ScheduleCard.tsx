import React from 'react';
import { GlassCard } from './GlassCard';
import { GlassProgress } from './GlassProgress';
import { StatusPill, StatusPillType } from './StatusPill';
import { CheckCircle2, Circle } from 'lucide-react';

export interface ScheduleTopicData {
  name: string;
  allocatedHours: number;
  isCompleted: boolean;
  priority?: string;
}

export interface ScheduleCardProps {
  dayNumber: number;
  date: string;
  topics: ScheduleTopicData[];
  completedHours: number;
  totalHours: number;
  progress: number;
  status?: string;
  className?: string;
}

export const ScheduleCard: React.FC<ScheduleCardProps> = ({
  dayNumber,
  date,
  topics,
  completedHours,
  totalHours,
  progress,
  status,
  className = '',
}) => {
  const mapStatusToPill = (s?: string): StatusPillType => {
    switch (s?.toLowerCase()) {
      case 'completed':
        return 'COMPLETED';
      case 'active':
        return 'IN_PROGRESS';
      case 'abandoned':
        return 'FAILED';
      default:
        return 'INFO';
    }
  };

  return (
    <GlassCard className={`flex flex-col gap-4 ${className}`}>
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-semibold text-[var(--color-text-primary)]">Day {dayNumber}</h2>
          <p className="text-xs text-[var(--color-text-secondary)]">{date}</p>
        </div>

        {status && (
          <StatusPill
            status={mapStatusToPill(status)}
            label={status.toUpperCase()}
          />
        )}
      </div>

      <GlassProgress
        value={progress}
        label={`${completedHours.toFixed(1)} of ${totalHours.toFixed(1)} hrs`}
      />

      <div className="flex flex-col gap-2 mt-1">
        {topics.map((t, idx) => (
          <div
            key={idx}
            className="flex items-center justify-between gap-3 min-h-[36px] px-3 py-2 rounded-xl glass-strong border border-[var(--color-glass-border)] text-xs"
          >
            <div className="flex items-center gap-2 min-w-0">
              {t.isCompleted ? (
                <CheckCircle2 className="w-4 h-4 text-[var(--color-success)] shrink-0" aria-hidden="true" />
              ) : (
                <Circle className="w-4 h-4 text-[var(--color-text-secondary)] shrink-0" aria-hidden="true" />
              )}
              <span
                className={`truncate ${
                  t.isCompleted ? 'line-through text-[var(--color-text-secondary)]' : 'text-[var(--color-text-primary)]'
                }`}
              >
                {t.name}
              </span>
            </div>

            <span className="text-[var(--color-text-secondary)] shrink-0 font-medium">
              {t.allocatedHours.toFixed(1)}h
            </span>
          </div>
        ))}
      </div>
    </GlassCard>
  );
};

