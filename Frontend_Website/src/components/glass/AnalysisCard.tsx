import React from 'react';
import { GlassCard } from './GlassCard';
import { GlassProgress } from './GlassProgress';
import { BarChart3, AlertCircle, Minus, ArrowDown } from 'lucide-react';

export interface AnalysisRowData {
  topic: string;
  accuracy: number;
  priority: string;
  performance?: 'strong' | 'moderate' | 'weak';
}

export interface AnalysisCardProps {
  title: string;
  rows: AnalysisRowData[];
  className?: string;
}

export const AnalysisCard: React.FC<AnalysisCardProps> = ({
  title,
  rows,
  className = '',
}) => {
  const getPriorityBadge = (priority: string) => {
    switch (priority.toUpperCase()) {
      case 'HIGH':
        return {
          icon: <AlertCircle className="w-3 h-3 text-[var(--color-error)]" aria-hidden="true" />,
          bg: 'bg-[var(--color-error)]/12',
          border: 'border-[var(--color-error)]',
          text: 'text-[var(--color-error)]',
          label: 'HIGH',
        };
      case 'MEDIUM':
        return {
          icon: <Minus className="w-3 h-3 text-[var(--color-warning)]" aria-hidden="true" />,
          bg: 'bg-[var(--color-warning)]/12',
          border: 'border-[var(--color-warning)]',
          text: 'text-[var(--color-warning)]',
          label: 'MEDIUM',
        };
      case 'LOW':
        return {
          icon: <ArrowDown className="w-3 h-3 text-[var(--color-success)]" aria-hidden="true" />,
          bg: 'bg-[var(--color-success)]/12',
          border: 'border-[var(--color-success)]',
          text: 'text-[var(--color-success)]',
          label: 'LOW',
        };
      default:
        return {
          icon: null,
          bg: 'bg-[var(--color-primary-variant)]/12',
          border: 'border-[var(--color-primary-variant)]',
          text: 'text-[var(--color-primary-variant)]',
          label: priority,
        };
    }
  };

  return (
    <GlassCard className={`flex flex-col gap-4 ${className}`}>
      <div className="flex items-center gap-2.5">
        <BarChart3 className="w-5 h-5 text-[var(--color-primary-variant)]" aria-hidden="true" />
        <h2 className="text-xl font-semibold text-[var(--color-text-primary)]">{title}</h2>
      </div>

      <div className="flex flex-col gap-4 divide-y divide-[var(--color-glass-border)] mt-1">
        {rows.map((row, idx) => {
          const badge = getPriorityBadge(row.priority);

          return (
            <div key={idx} className={idx > 0 ? 'pt-4' : ''}>
              <div className="flex items-center justify-between gap-3 mb-2">
                <span className="text-sm font-medium text-[var(--color-text-primary)] truncate">
                  {row.topic}
                </span>

                <span
                  className={`
                    inline-flex items-center gap-1 px-2 py-0.5 rounded border text-[11px] font-semibold shrink-0
                    ${badge.bg} ${badge.border} ${badge.text}
                  `}
                >
                  {badge.icon}
                  <span>{badge.label}</span>
                </span>
              </div>

              <GlassProgress
                value={row.accuracy / 100}
                label={`${row.accuracy.toFixed(1)}% Accuracy`}
              />
            </div>
          );
        })}
      </div>
    </GlassCard>
  );
};

