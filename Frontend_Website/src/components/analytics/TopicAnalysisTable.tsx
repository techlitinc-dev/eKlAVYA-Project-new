import React, { useState, useMemo } from 'react';
import { GlassCard } from '../glass/GlassCard';
import { TopicAnalysis, PriorityLevel } from '../../types/analytics';
import {
  Layers,
  ArrowUpDown,
  ChevronDown,
  ChevronUp,
  AlertTriangle,
  Minus,
  CheckCircle2,
  Clock,
  Sparkles,
  Info,
} from 'lucide-react';

export interface TopicAnalysisTableProps {
  topics: TopicAnalysis[];
  className?: string;
}

type SortField = 'priority' | 'accuracy' | 'topic' | 'subject' | 'estimated_hours';
type SortOrder = 'asc' | 'desc';

export const TopicAnalysisTable: React.FC<TopicAnalysisTableProps> = ({
  topics = [],
  className = '',
}) => {
  const [sortField, setSortField] = useState<SortField>('priority');
  const [sortOrder, setSortOrder] = useState<SortOrder>('asc');
  const [expandedTopics, setExpandedTopics] = useState<Set<string>>(new Set());

  // Priority weight for sorting: HIGH is highest priority
  const priorityWeight: Record<PriorityLevel, number> = {
    HIGH: 1,
    MEDIUM: 2,
    LOW: 3,
  };

  const handleSort = (field: SortField) => {
    if (sortField === field) {
      setSortOrder((prev) => (prev === 'asc' ? 'desc' : 'asc'));
    } else {
      setSortField(field);
      setSortOrder('asc');
    }
  };

  const toggleExpand = (topicKey: string) => {
    setExpandedTopics((prev) => {
      const next = new Set(prev);
      if (next.has(topicKey)) {
        next.delete(topicKey);
      } else {
        next.add(topicKey);
      }
      return next;
    });
  };

  const sortedTopics = useMemo(() => {
    if (!topics || topics.length === 0) return [];
    return [...topics].sort((a, b) => {
      let comparison = 0;
      switch (sortField) {
        case 'priority': {
          const wA = priorityWeight[a.priority] ?? 4;
          const wB = priorityWeight[b.priority] ?? 4;
          comparison = wA - wB;
          // Tie-break with accuracy ascending (lower accuracy first)
          if (comparison === 0) {
            comparison = a.accuracy - b.accuracy;
          }
          break;
        }
        case 'accuracy':
          comparison = a.accuracy - b.accuracy;
          break;
        case 'topic':
          comparison = a.topic.localeCompare(b.topic);
          break;
        case 'subject':
          comparison = a.subject.localeCompare(b.subject);
          break;
        case 'estimated_hours':
          comparison = a.estimated_hours - b.estimated_hours;
          break;
        default:
          comparison = 0;
      }
      return sortOrder === 'asc' ? comparison : -comparison;
    });
  }, [topics, sortField, sortOrder]);

  const renderPriorityBadge = (priority: PriorityLevel) => {
    switch (priority) {
      case 'HIGH':
        return (
          <span
            data-testid="priority-badge-high"
            className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-bold bg-[#D63031]/15 text-[#D63031] border border-[#D63031]/40"
          >
            <AlertTriangle className="w-3 h-3 shrink-0" aria-hidden="true" />
            <span>HIGH</span>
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

  if (!topics || topics.length === 0) {
    return (
      <GlassCard className={`p-8 text-center ${className}`} data-testid="topic-analysis-empty">
        <Layers className="h-10 w-10 text-[#F5F6FA]/30 mx-auto mb-3" aria-hidden="true" />
        <h3 className="text-base font-semibold text-[#F5F6FA]">No Topic Analysis Data</h3>
        <p className="text-sm text-[#F5F6FA]/60 mt-1 max-w-md mx-auto">
          Topic-level performance analytics are currently unavailable for this assessment.
        </p>
      </GlassCard>
    );
  }

  return (
    <GlassCard
      data-testid="topic-analysis-card"
      className={`flex flex-col gap-4 p-5 sm:p-6 ${className}`}
    >
      {/* Card Header */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-white/10 pb-4">
        <div className="flex items-center gap-2.5">
          <div className="flex h-9 w-9 items-center justify-center rounded-lg bg-[#6C5CE7]/20 border border-[#6C5CE7]/30 text-[#A29BFE]">
            <Layers className="h-4.5 w-4.5" aria-hidden="true" />
          </div>
          <div>
            <h2 className="text-lg font-bold text-[#F5F6FA] tracking-tight">Topic-Level Analysis</h2>
            <p className="text-xs text-[#F5F6FA]/60">
              Granular breakdown across subjects and priorities
            </p>
          </div>
        </div>

        <div className="text-xs text-[#F5F6FA]/60">
          Showing <span className="font-semibold text-[#F5F6FA]">{topics.length}</span> topics
        </div>
      </div>

      {/* Desktop Table View (Hidden on mobile) */}
      <div className="hidden md:block overflow-x-auto">
        <table className="w-full text-left border-collapse" role="table" aria-label="Topic Analysis Table">
          <thead>
            <tr className="border-b border-white/10 text-xs text-[#F5F6FA]/60">
              <th scope="col" className="pb-3 pr-4 font-semibold">
                <button
                  type="button"
                  onClick={() => handleSort('topic')}
                  className="flex items-center gap-1.5 hover:text-[#F5F6FA] focus:outline-none"
                  aria-label={`Sort by Topic, current: ${sortField === 'topic' ? sortOrder : 'none'}`}
                >
                  <span>Topic</span>
                  <ArrowUpDown className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
              <th scope="col" className="pb-3 px-3 font-semibold">
                <button
                  type="button"
                  onClick={() => handleSort('subject')}
                  className="flex items-center gap-1.5 hover:text-[#F5F6FA] focus:outline-none"
                >
                  <span>Subject</span>
                  <ArrowUpDown className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
              <th scope="col" className="pb-3 px-3 font-semibold">
                <button
                  type="button"
                  onClick={() => handleSort('priority')}
                  className="flex items-center gap-1.5 hover:text-[#F5F6FA] focus:outline-none"
                >
                  <span>Priority</span>
                  <ArrowUpDown className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
              <th scope="col" className="pb-3 px-3 font-semibold">
                <button
                  type="button"
                  onClick={() => handleSort('accuracy')}
                  className="flex items-center gap-1.5 hover:text-[#F5F6FA] focus:outline-none"
                >
                  <span>Accuracy</span>
                  <ArrowUpDown className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
              <th scope="col" className="pb-3 px-3 font-semibold">
                <span>Questions (C / I / Tot)</span>
              </th>
              <th scope="col" className="pb-3 px-3 font-semibold">
                <button
                  type="button"
                  onClick={() => handleSort('estimated_hours')}
                  className="flex items-center gap-1.5 hover:text-[#F5F6FA] focus:outline-none"
                >
                  <span>Est. Hours</span>
                  <ArrowUpDown className="h-3 w-3 opacity-60" aria-hidden="true" />
                </button>
              </th>
              <th scope="col" className="pb-3 pl-3 font-semibold text-right">
                <span>Details</span>
              </th>
            </tr>
          </thead>
          <tbody className="divide-y divide-white/5 text-sm text-[#F5F6FA]">
            {sortedTopics.map((topicItem, index) => {
              const rowKey = `${topicItem.subject}-${topicItem.topic}-${index}`;
              const isExpanded = expandedTopics.has(rowKey);
              const accuracy = Number.isFinite(Number(topicItem.accuracy)) ? Number(topicItem.accuracy) : 0;
              const correct = Number.isFinite(Number(topicItem.correct)) ? Number(topicItem.correct) : 0;
              const incorrect = Number.isFinite(Number(topicItem.incorrect)) ? Number(topicItem.incorrect) : 0;
              const totalQs = Number.isFinite(Number(topicItem.total_questions)) ? Number(topicItem.total_questions) : 0;
              const estHours = Number.isFinite(Number(topicItem.estimated_hours)) ? Number(topicItem.estimated_hours) : 0;

              return (
                <React.Fragment key={rowKey}>
                  <tr
                    className="hover:bg-white/[0.03] transition-colors cursor-pointer"
                    onClick={() => toggleExpand(rowKey)}
                  >
                    <td className="py-3.5 pr-4 font-medium max-w-[200px] truncate" title={topicItem.topic}>
                      {topicItem.topic}
                    </td>
                    <td className="py-3.5 px-3 text-xs text-[#F5F6FA]/70">
                      <span className="px-2 py-0.5 rounded bg-white/5 border border-white/10">
                        {topicItem.subject}
                      </span>
                    </td>
                    <td className="py-3.5 px-3">
                      {renderPriorityBadge(topicItem.priority)}
                    </td>
                    <td className="py-3.5 px-3">
                      <span
                        className={`font-semibold ${
                          accuracy >= 70
                            ? 'text-[#00B894]'
                            : accuracy >= 40
                            ? 'text-[#FDCB6E]'
                            : 'text-[#D63031]'
                        }`}
                      >
                        {accuracy.toFixed(0)}%
                      </span>
                    </td>
                    <td className="py-3.5 px-3 text-xs text-[#F5F6FA]/80">
                      <span className="text-[#00B894] font-medium">{correct}</span>
                      <span className="text-[#F5F6FA]/40 mx-1">/</span>
                      <span className="text-[#D63031] font-medium">{incorrect}</span>
                      <span className="text-[#F5F6FA]/40 mx-1">/</span>
                      <span className="text-[#F5F6FA]/70">{totalQs}</span>
                    </td>
                    <td className="py-3.5 px-3 text-xs text-[#F5F6FA]/80">
                      <span className="flex items-center gap-1">
                        <Clock className="w-3.5 h-3.5 text-[#A29BFE]" aria-hidden="true" />
                        ≈{estHours}h
                      </span>
                    </td>
                    <td className="py-3.5 pl-3 text-right">
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          toggleExpand(rowKey);
                        }}
                        className="p-1 rounded hover:bg-white/10 text-[#F5F6FA]/60 hover:text-[#F5F6FA] transition-colors"
                        aria-label={isExpanded ? 'Collapse recommendation' : 'Expand recommendation'}
                      >
                        {isExpanded ? (
                          <ChevronUp className="h-4 w-4" aria-hidden="true" />
                        ) : (
                          <ChevronDown className="h-4 w-4" aria-hidden="true" />
                        )}
                      </button>
                    </td>
                  </tr>

                  {/* Expandable Recommendation Row (always in DOM for accessibility, toggled via CSS) */}
                  <tr className={`bg-white/[0.02] ${isExpanded ? '' : 'hidden'}`} aria-hidden={!isExpanded}>
                    <td colSpan={7} className="py-3 px-4 text-xs text-[#F5F6FA]/80 border-b border-white/5">
                      <div className="flex flex-col gap-2 p-3 rounded-lg bg-white/[0.02] border border-white/10">
                        {topicItem.recommendation && (
                          <div className="flex items-start gap-2">
                            <Sparkles className="h-4 w-4 text-[#A29BFE] shrink-0 mt-0.5" aria-hidden="true" />
                            <div>
                              <span className="font-semibold text-[#A29BFE] block mb-0.5">
                                Recommendation:
                              </span>
                              <p className="text-[#F5F6FA]/90 leading-relaxed">
                                {topicItem.recommendation}
                              </p>
                            </div>
                          </div>
                        )}
                        {topicItem.performance_level && (
                          <div className="flex items-center gap-2 text-[11px] text-[#F5F6FA]/60">
                            <Info className="h-3 w-3" aria-hidden="true" />
                            <span>
                              Assessed performance level:{' '}
                              <strong className="text-[#F5F6FA] uppercase">
                                {topicItem.performance_level}
                              </strong>
                            </span>
                          </div>
                        )}
                      </div>
                    </td>
                  </tr>
                </React.Fragment>
              );
            })}
          </tbody>
        </table>
      </div>

      {/* Mobile Stacked Card View (Visible only on small screens) */}
      <div className="block md:hidden space-y-3">
        <div className="flex items-center justify-between text-xs text-[#F5F6FA]/70 px-1">
          <span>Sort by Priority</span>
          <button
            type="button"
            onClick={() => handleSort('priority')}
            className="flex items-center gap-1 text-[#A29BFE] font-medium"
          >
            <ArrowUpDown className="h-3 w-3" aria-hidden="true" />
            <span>{sortOrder === 'asc' ? 'High first' : 'Low first'}</span>
          </button>
        </div>

        {sortedTopics.map((topicItem, index) => {
          const rowKey = `mobile-${topicItem.subject}-${topicItem.topic}-${index}`;
          const isExpanded = expandedTopics.has(rowKey);
          const accuracy = Number.isFinite(Number(topicItem.accuracy)) ? Number(topicItem.accuracy) : 0;
          const correct = Number.isFinite(Number(topicItem.correct)) ? Number(topicItem.correct) : 0;
          const incorrect = Number.isFinite(Number(topicItem.incorrect)) ? Number(topicItem.incorrect) : 0;
          const totalQs = Number.isFinite(Number(topicItem.total_questions)) ? Number(topicItem.total_questions) : 0;
          const estHours = Number.isFinite(Number(topicItem.estimated_hours)) ? Number(topicItem.estimated_hours) : 0;

          return (
            <div
              key={rowKey}
              className="p-4 rounded-xl bg-white/[0.03] border border-white/10 space-y-3"
            >
              <div className="flex items-start justify-between gap-2">
                <div>
                  <h4 className="text-sm font-bold text-[#F5F6FA] leading-tight">{topicItem.topic}</h4>
                  <span className="text-[11px] text-[#F5F6FA]/60 mt-0.5 block">{topicItem.subject}</span>
                </div>
                {renderPriorityBadge(topicItem.priority)}
              </div>

              <div className="grid grid-cols-3 gap-2 text-center text-xs">
                <div className="p-2 rounded bg-white/[0.02] border border-white/5">
                  <span className="block text-[10px] text-[#F5F6FA]/60">Accuracy</span>
                  <span className="font-bold text-[#00CEC9]">{accuracy.toFixed(0)}%</span>
                </div>
                <div className="p-2 rounded bg-white/[0.02] border border-white/5">
                  <span className="block text-[10px] text-[#F5F6FA]/60">C / I / Tot</span>
                  <span className="font-semibold text-[#F5F6FA]">
                    {correct}/{incorrect}/{totalQs}
                  </span>
                </div>
                <div className="p-2 rounded bg-white/[0.02] border border-white/5">
                  <span className="block text-[10px] text-[#F5F6FA]/60">Study Time</span>
                  <span className="font-semibold text-[#A29BFE]">≈{estHours}h</span>
                </div>
              </div>

              {topicItem.recommendation && (
                <div>
                  <button
                    type="button"
                    onClick={() => toggleExpand(rowKey)}
                    className="flex items-center justify-between w-full text-xs text-[#A29BFE] pt-1"
                  >
                    <span>{isExpanded ? 'Hide Recommendation' : 'View Recommendation'}</span>
                    {isExpanded ? <ChevronUp className="h-3.5 w-3.5" /> : <ChevronDown className="h-3.5 w-3.5" />}
                  </button>

                  <div className={`mt-2 p-2.5 rounded-lg bg-white/[0.02] border border-white/10 text-xs text-[#F5F6FA]/90 ${isExpanded ? 'block' : 'hidden'}`}>
                    <p>{topicItem.recommendation}</p>
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </GlassCard>
  );
};
