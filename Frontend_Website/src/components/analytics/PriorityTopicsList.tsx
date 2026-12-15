import React, { useMemo } from 'react';
import { GlassCard } from '../glass/GlassCard';
import { PriorityTopic, PriorityLevel } from '../../types/analytics';
import {
  Flame,
  ArrowRight,
  Clock,
  Target,
  CheckCircle2,
  AlertTriangle,
  Minus,
  CheckSquare,
} from 'lucide-react';

export interface PriorityTopicsListProps {
  priorityTopics: PriorityTopic[];
  className?: string;
}

export const PriorityTopicsList: React.FC<PriorityTopicsListProps> = ({
  priorityTopics = [],
  className = '',
}) => {
  // Sort HIGH > MEDIUM > LOW
  const sortedTopics = useMemo(() => {
    if (!priorityTopics || priorityTopics.length === 0) return [];
    const weights: Record<PriorityLevel, number> = {
      HIGH: 1,
      MEDIUM: 2,
      LOW: 3,
    };
    return [...priorityTopics].sort((a, b) => {
      const wA = weights[a.priority] ?? 4;
      const wB = weights[b.priority] ?? 4;
      if (wA !== wB) return wA - wB;
      // Tie-break with current accuracy ascending (lowest first)
      return (a.current_accuracy ?? 0) - (b.current_accuracy ?? 0);
    });
  }, [priorityTopics]);

  const renderPriorityBadge = (priority: PriorityLevel) => {
    switch (priority) {
      case 'HIGH':
        return (
          <span
            data-testid="priority-badge-high"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-bold bg-[var(--color-error)]/15 text-[var(--color-error)] border border-[var(--color-error)]/40"
          >
            <AlertTriangle className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>HIGH PRIORITY</span>
          </span>
        );
      case 'MEDIUM':
        return (
          <span
            data-testid="priority-badge-medium"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[var(--color-warning)]/15 text-[var(--color-warning)] border border-[var(--color-warning)]/40"
          >
            <Minus className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>MEDIUM</span>
          </span>
        );
      case 'LOW':
        return (
          <span
            data-testid="priority-badge-low"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[var(--color-success)]/15 text-[var(--color-success)] border border-[var(--color-success)]/40"
          >
            <CheckCircle2 className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>LOW</span>
          </span>
        );
      default:
        return (
          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-xs bg-[var(--color-glass-surface-strong)] text-[var(--color-text-primary)]/70">
            {priority}
          </span>
        );
    }
  };

  if (!sortedTopics || sortedTopics.length === 0) {
    return (
      <GlassCard
        data-testid="priority-topics-empty"
        className={`p-6 sm:p-8 text-center flex flex-col items-center justify-center gap-3 ${className}`}
      >
        <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-[var(--color-text-primary)]/40">
          <Target className="h-6 w-6" aria-hidden="true" />
        </div>
        <h3 className="text-base font-bold text-[var(--color-text-primary)]">No Critical Priority Topics</h3>
        <p className="text-xs text-[var(--color-text-primary)]/60 max-w-md">
          No urgent weak topics require immediate intervention at this time. Continue your current revision schedule.
        </p>
      </GlassCard>
    );
  }

  return (
    <div className={`space-y-4 ${className}`} data-testid="priority-topics-container">
      {/* Section Header */}
      <div className="flex items-center justify-between">
        <div className="flex items-center gap-2">
          <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-[var(--color-error)]/15 border border-[var(--color-error)]/30 text-[var(--color-error)]">
            <Flame className="h-4.5 w-4.5" aria-hidden="true" />
          </div>
          <div>
            <h2 className="text-lg font-bold text-[var(--color-text-primary)] tracking-tight">Priority Topics for Revision</h2>
            <p className="text-xs text-[var(--color-text-primary)]/60">
              Focused intervention plan ranked by impact on overall score
            </p>
          </div>
        </div>

        <span className="text-xs font-medium text-[var(--color-text-primary)]/70">
          {sortedTopics.length} focus {sortedTopics.length === 1 ? 'topic' : 'topics'}
        </span>
      </div>

      {/* Grid of Priority Cards */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {sortedTopics.map((item, index) => {
          const actionItems = Array.isArray(item.action_items) ? item.action_items : [];
          const currentAcc = Math.round(item.current_accuracy ?? 0);
          const targetAcc = Math.round(item.target_accuracy ?? 70);

          return (
            <GlassCard
              key={`${item.subject}-${item.topic}-${index}`}
              data-testid={`priority-topic-${item.topic.toLowerCase().replace(/\s+/g, '-')}`}
              className="flex flex-col justify-between p-5 space-y-4"
            >
              {/* Card Header: Subject, Topic, Priority */}
              <div className="space-y-2">
                <div className="flex items-center justify-between gap-2">
                  <span className="px-2.5 py-0.5 rounded text-[11px] font-semibold bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-[var(--color-primary-variant)]">
                    {item.subject}
                  </span>
                  {renderPriorityBadge(item.priority)}
                </div>

                <h3 className="text-base font-bold text-[var(--color-text-primary)] leading-tight">
                  {item.topic}
                </h3>

                {item.reason && (
                  <p className="text-xs text-[var(--color-text-primary)]/70 leading-relaxed">
                    {item.reason}
                  </p>
                )}
              </div>

              {/* Accuracy Target & Study Hours */}
              <div className="p-3 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] space-y-2.5">
                <div className="flex items-center justify-between text-xs">
                  <div className="flex items-center gap-1.5">
                    <Target className="h-3.5 w-3.5 text-[var(--color-secondary)]" aria-hidden="true" />
                    <span className="text-[var(--color-text-primary)]/70">Target Trajectory</span>
                  </div>
                  <div className="flex items-center gap-1.5 font-bold">
                    <span className="text-[var(--color-error)]">{currentAcc}%</span>
                    <ArrowRight className="h-3 w-3 text-[var(--color-text-primary)]/40" aria-hidden="true" />
                    <span className="text-[var(--color-success)]">{targetAcc}%</span>
                  </div>
                </div>

                <div className="flex items-center justify-between text-xs pt-1 border-t border-[var(--color-glass-border)]">
                  <div className="flex items-center gap-1.5 text-[var(--color-text-primary)]/70">
                    <Clock className="h-3.5 w-3.5 text-[var(--color-primary-variant)]" aria-hidden="true" />
                    <span>Estimated Revision Time</span>
                  </div>
                  <span className="font-semibold text-[var(--color-primary-variant)]">
                    ≈{item.estimated_hours} hrs
                  </span>
                </div>
              </div>

              {/* Action Items */}
              {actionItems.length > 0 && (
                <div className="space-y-1.5 pt-1">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-[var(--color-text-primary)]/60 block">
                    Recommended Action Steps
                  </span>
                  <ul className="space-y-1.5">
                    {actionItems.map((action, aIdx) => (
                      <li key={aIdx} className="text-xs text-[var(--color-text-primary)]/90 flex items-start gap-2">
                        <CheckSquare className="h-3.5 w-3.5 text-[var(--color-success)] shrink-0 mt-0.5" aria-hidden="true" />
                        <span>{action}</span>
                      </li>
                    ))}
                  </ul>
                </div>
              )}
            </GlassCard>
          );
        })}
      </div>
    </div>
  );
};
