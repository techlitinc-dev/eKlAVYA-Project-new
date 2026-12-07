import React from 'react';
import { GlassCard } from '../glass/GlassCard';
import { AnalyticsInsights, InsightItem } from '../../types/analytics';
import {
  Sparkles,
  Brain,
  Compass,
  CheckCircle2,
  AlertCircle,
  Lightbulb,
} from 'lucide-react';

export interface AiInsightsCardProps {
  insights?: AnalyticsInsights | null;
  className?: string;
}

export const AiInsightsCard: React.FC<AiInsightsCardProps> = ({
  insights,
  className = '',
}) => {
  // Check if insights object has meaningful content
  const hasOverall = Boolean(insights?.overall_assessment && insights.overall_assessment.trim().length > 0);
  const hasStrategy = Boolean(insights?.study_strategy && insights.study_strategy.trim().length > 0);
  const strengths = Array.isArray(insights?.strengths) ? insights.strengths : [];
  const weaknesses = Array.isArray(insights?.weaknesses) ? insights.weaknesses : [];
  const patterns = Array.isArray(insights?.learning_patterns) ? insights.learning_patterns : [];

  const hasAnyContent = hasOverall || hasStrategy || strengths.length > 0 || weaknesses.length > 0 || patterns.length > 0;

  // Helper to format InsightItem or plain string
  const formatInsightItem = (item: InsightItem | Record<string, any> | string): {
    title: string;
    description: string;
    badge?: string;
  } => {
    if (typeof item === 'string') {
      return { title: '', description: item };
    }
    if (!item || typeof item !== 'object') {
      return { title: '', description: String(item || '') };
    }

    const topic = item.topic ? String(item.topic) : '';
    const subject = item.subject ? String(item.subject) : '';
    const reason = item.reason ? String(item.reason) : '';
    const recommendation = item.recommendation ? String(item.recommendation) : '';

    const title = topic || subject || '';
    const description = reason || recommendation || JSON.stringify(item);
    const badge = subject && topic ? subject : undefined;

    return { title, description, badge };
  };

  // If no insights exist, render polite empty state per specification
  if (!insights || !hasAnyContent) {
    return (
      <GlassCard
        data-testid="ai-insights-empty"
        className={`p-6 sm:p-8 text-center flex flex-col items-center justify-center gap-3 ${className}`}
      >
        <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-white/[0.03] border border-white/10 text-[#F5F6FA]/40">
          <Brain className="h-6 w-6" aria-hidden="true" />
        </div>
        <h3 className="text-base font-bold text-[#F5F6FA]">AI Insights Unavailable</h3>
        <p className="text-xs text-[#F5F6FA]/60 max-w-md">
          AI insights are currently not available for this assessment.
        </p>
      </GlassCard>
    );
  }

  return (
    <GlassCard
      data-testid="ai-insights-card"
      className={`flex flex-col gap-5 p-6 sm:p-8 ${className}`}
    >
      {/* Header */}
      <div className="flex items-center gap-3 border-b border-white/10 pb-4">
        <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#6C5CE7]/20 border border-[#6C5CE7]/40 text-[#A29BFE]">
          <Sparkles className="h-5 w-5" aria-hidden="true" />
        </div>
        <div>
          <h2 className="text-xl font-bold text-[#F5F6FA] tracking-tight">AI Evaluation & Insights</h2>
          <p className="text-xs text-[#F5F6FA]/60">
            Automated qualitative diagnostic assessment
          </p>
        </div>
      </div>

      {/* Overall Assessment */}
      {hasOverall && (
        <div
          data-testid="insights-overall-assessment"
          className="p-4 rounded-xl bg-[#6C5CE7]/10 border border-[#6C5CE7]/25 space-y-1.5"
        >
          <div className="flex items-center gap-2 text-xs font-semibold text-[#A29BFE]">
            <Brain className="h-4 w-4" aria-hidden="true" />
            <span>Overall Diagnostic Assessment</span>
          </div>
          <p className="text-sm text-[#F5F6FA]/90 leading-relaxed font-normal">
            {insights?.overall_assessment}
          </p>
        </div>
      )}

      {/* Recommended Study Strategy */}
      {hasStrategy && (
        <div
          data-testid="insights-study-strategy"
          className="p-4 rounded-xl bg-[#00CEC9]/10 border border-[#00CEC9]/25 space-y-1.5"
        >
          <div className="flex items-center gap-2 text-xs font-semibold text-[#00CEC9]">
            <Compass className="h-4 w-4" aria-hidden="true" />
            <span>Recommended Study Strategy</span>
          </div>
          <p className="text-sm text-[#F5F6FA]/90 leading-relaxed font-normal">
            {insights?.study_strategy}
          </p>
        </div>
      )}

      {/* Strengths and Weaknesses Grid */}
      {(strengths.length > 0 || weaknesses.length > 0) && (
        <div className="grid grid-cols-1 md:grid-cols-2 gap-4 pt-1">
          {/* Diagnostic Strengths */}
          {strengths.length > 0 && (
            <div
              data-testid="insights-strengths-section"
              className="p-4 rounded-xl bg-white/[0.02] border border-white/5 space-y-3"
            >
              <div className="flex items-center gap-2 text-xs font-bold text-[#00B894]">
                <CheckCircle2 className="h-4 w-4" aria-hidden="true" />
                <span>Observed Strengths</span>
              </div>
              <ul className="space-y-2.5">
                {strengths.map((item, idx) => {
                  const formatted = formatInsightItem(item);
                  return (
                    <li key={idx} className="text-xs text-[#F5F6FA]/90 flex items-start gap-2">
                      <span className="h-1.5 w-1.5 rounded-full bg-[#00B894] shrink-0 mt-1.5" aria-hidden="true" />
                      <div>
                        {formatted.title && (
                          <span className="font-semibold text-[#F5F6FA] mr-1.5">
                            {formatted.title}:
                          </span>
                        )}
                        <span>{formatted.description}</span>
                        {formatted.badge && (
                          <span className="ml-1.5 px-1.5 py-0.2 rounded text-[10px] bg-white/5 border border-white/10 text-[#F5F6FA]/60">
                            {formatted.badge}
                          </span>
                        )}
                      </div>
                    </li>
                  );
                })}
              </ul>
            </div>
          )}

          {/* Diagnostic Weaknesses */}
          {weaknesses.length > 0 && (
            <div
              data-testid="insights-weaknesses-section"
              className="p-4 rounded-xl bg-white/[0.02] border border-white/5 space-y-3"
            >
              <div className="flex items-center gap-2 text-xs font-bold text-[#D63031]">
                <AlertCircle className="h-4 w-4" aria-hidden="true" />
                <span>Areas Needing Intervention</span>
              </div>
              <ul className="space-y-2.5">
                {weaknesses.map((item, idx) => {
                  const formatted = formatInsightItem(item);
                  return (
                    <li key={idx} className="text-xs text-[#F5F6FA]/90 flex items-start gap-2">
                      <span className="h-1.5 w-1.5 rounded-full bg-[#D63031] shrink-0 mt-1.5" aria-hidden="true" />
                      <div>
                        {formatted.title && (
                          <span className="font-semibold text-[#F5F6FA] mr-1.5">
                            {formatted.title}:
                          </span>
                        )}
                        <span>{formatted.description}</span>
                        {formatted.badge && (
                          <span className="ml-1.5 px-1.5 py-0.2 rounded text-[10px] bg-white/5 border border-white/10 text-[#F5F6FA]/60">
                            {formatted.badge}
                          </span>
                        )}
                      </div>
                    </li>
                  );
                })}
              </ul>
            </div>
          )}
        </div>
      )}

      {/* Learning Patterns */}
      {patterns.length > 0 && (
        <div
          data-testid="insights-learning-patterns-section"
          className="p-4 rounded-xl bg-white/[0.02] border border-white/5 space-y-2.5"
        >
          <div className="flex items-center gap-2 text-xs font-semibold text-[#A29BFE]">
            <Lightbulb className="h-4 w-4" aria-hidden="true" />
            <span>Observed Learning & Test-Taking Patterns</span>
          </div>
          <ul className="space-y-2">
            {patterns.map((pattern, idx) => (
              <li key={idx} className="text-xs text-[#F5F6FA]/90 flex items-start gap-2">
                <span className="h-1.5 w-1.5 rounded-full bg-[#A29BFE] shrink-0 mt-1.5" aria-hidden="true" />
                <span>{pattern}</span>
              </li>
            ))}
          </ul>
        </div>
      )}
    </GlassCard>
  );
};
