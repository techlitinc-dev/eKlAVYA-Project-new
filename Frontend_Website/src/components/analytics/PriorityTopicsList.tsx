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
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-bold bg-[#D63031]/15 text-[#D63031] border border-[#D63031]/40"
          >
            <AlertTriangle className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>HIGH PRIORITY</span>
          </span>
        );
      case 'MEDIUM':
        return (
          <span
            data-testid="priority-badge-medium"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[#FDCB6E]/15 text-[#FDCB6E] border border-[#FDCB6E]/40"
          >
            <Minus className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>MEDIUM</span>
          </span>
        );
      case 'LOW':
        return (
          <span
            data-testid="priority-badge-low"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[#00B894]/15 text-[#00B894] border border-[#00B894]/40"
          >
            <CheckCircle2 className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>LOW</span>
          </span>
        );
      default:
        return (
          <span className="inline-flex items-center px-2 py-0.5 rounded-full text-xs bg-white/10 text-[#F5F6FA]/70">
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
        <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-white/[0.03] border border-white/10 text-[#F5F6FA]/40">
          <Target className="h-6 w-6" aria-hidden="true" />
        </div>
        <h3 className="text-base font-bold text-[#F5F6FA]">No Critical Priority Topics</h3>
        <p className="text-xs text-[#F5F6FA]/60 max-w-md">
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
          <div className="flex h-8 w-8 items-center justify-center rounded-lg bg-[#D63031]/15 border border-[#D63031]/30 text-[#D63031]">
            <Flame className="h-4.5 w-4.5" aria-hidden="true" />
          </div>
          <div>
            <h2 className="text-lg font-bold text-[#F5F6FA] tracking-tight">Priority Topics for Revision</h2>
            <p className="text-xs text-[#F5F6FA]/60">
              Focused intervention plan ranked by impact on overall score
            </p>
          </div>
        </div>

        <span className="text-xs font-medium text-[#F5F6FA]/70">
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
                  <span className="px-2.5 py-0.5 rounded text-[11px] font-semibold bg-white/5 border border-white/10 text-[#A29BFE]">
                    {item.subject}
                  </span>
                  {renderPriorityBadge(item.priority)}
                </div>

                <h3 className="text-base font-bold text-[#F5F6FA] leading-tight">
                  {item.topic}
                </h3>

                {item.reason && (
                  <p className="text-xs text-[#F5F6FA]/70 leading-relaxed">
                    {item.reason}
                  </p>
                )}
              </div>

              {/* Accuracy Target & Study Hours */}
              <div className="p-3 rounded-xl bg-white/[0.02] border border-white/5 space-y-2.5">
                <div className="flex items-center justify-between text-xs">
                  <div className="flex items-center gap-1.5">
                    <Target className="h-3.5 w-3.5 text-[#00CEC9]" aria-hidden="true" />
                    <span className="text-[#F5F6FA]/70">Target Trajectory</span>
                  </div>
                  <div className="flex items-center gap-1.5 font-bold">
                    <span className="text-[#D63031]">{currentAcc}%</span>
                    <ArrowRight className="h-3 w-3 text-[#F5F6FA]/40" aria-hidden="true" />
                    <span className="text-[#00B894]">{targetAcc}%</span>
                  </div>
                </div>

                <div className="flex items-center justify-between text-xs pt-1 border-t border-white/5">
                  <div className="flex items-center gap-1.5 text-[#F5F6FA]/70">
                    <Clock className="h-3.5 w-3.5 text-[#A29BFE]" aria-hidden="true" />
                    <span>Estimated Revision Time</span>
                  </div>
                  <span className="font-semibold text-[#A29BFE]">
                    ≈{item.estimated_hours} hrs
                  </span>
                </div>
              </div>

              {/* Action Items */}
              {actionItems.length > 0 && (
                <div className="space-y-1.5 pt-1">
                  <span className="text-[11px] font-semibold uppercase tracking-wider text-[#F5F6FA]/60 block">
                    Recommended Action Steps
                  </span>
                  <ul className="space-y-1.5">
                    {actionItems.map((action, aIdx) => (
                      <li key={aIdx} className="text-xs text-[#F5F6FA]/90 flex items-start gap-2">
                        <CheckSquare className="h-3.5 w-3.5 text-[#00B894] shrink-0 mt-0.5" aria-hidden="true" />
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
