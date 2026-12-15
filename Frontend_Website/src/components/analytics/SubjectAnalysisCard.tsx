import React from 'react';
import { GlassCard } from '../glass/GlassCard';
import { GlassProgress } from '../glass/GlassProgress';
import { SubjectAnalysis } from '../../types/analytics';
import {
  BookOpen,
  CheckCircle2,
  AlertCircle,
  TrendingUp,
  TrendingDown,
  Sparkles,
  HelpCircle,
  Award,
} from 'lucide-react';

export interface SubjectAnalysisCardProps {
  subject: SubjectAnalysis;
  className?: string;
}

export const SubjectAnalysisCard: React.FC<SubjectAnalysisCardProps> = ({
  subject,
  className = '',
}) => {
  const subjectName = subject?.subject || 'Subject';
  const score = Number.isFinite(Number(subject?.score)) ? Number(subject?.score) : 0;
  const maxScore = Math.max(1, Number.isFinite(Number(subject?.max_score)) ? Number(subject?.max_score) : 1);
  const rawPct = Number(subject?.percentage);
  const percentage = Number.isFinite(rawPct) ? Math.min(100, Math.max(0, rawPct)) : 0;
  const rawAcc = Number(subject?.accuracy);
  const accuracy = Number.isFinite(rawAcc) ? Math.min(100, Math.max(0, rawAcc)) : 0;
  const totalQuestions = Number.isFinite(Number(subject?.total_questions)) ? Math.max(0, Number(subject?.total_questions)) : 0;
  const attempted = Number.isFinite(Number(subject?.attempted)) ? Math.max(0, Number(subject?.attempted)) : 0;
  const correct = Number.isFinite(Number(subject?.correct)) ? Math.max(0, Number(subject?.correct)) : 0;
  const incorrect = Number.isFinite(Number(subject?.incorrect)) ? Math.max(0, Number(subject?.incorrect)) : 0;

  const strengths = Array.isArray(subject?.strengths) ? subject.strengths : [];
  const weaknesses = Array.isArray(subject?.weaknesses) ? subject.weaknesses : [];
  const topTopics = Array.isArray(subject?.top_topics) ? subject.top_topics.slice(0, 3) : [];
  const weakTopics = Array.isArray(subject?.weak_topics) ? subject.weak_topics.slice(0, 3) : [];
  const aiInsights = subject?.ai_insights ? String(subject.ai_insights).trim() : null;

  return (
    <GlassCard
      data-testid={`subject-card-${subjectName.toLowerCase().replace(/\s+/g, '-')}`}
      className={`flex flex-col gap-5 p-5 sm:p-6 ${className}`}
    >
      {/* Subject Header */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-[var(--color-glass-border)] pb-3.5">
        <div className="flex items-center gap-2.5">
          <div className="flex h-9 w-9 items-center justify-center rounded-lg bg-[var(--color-primary)]/20 border border-[var(--color-primary)]/30 text-[var(--color-primary-variant)]">
            <BookOpen className="h-4.5 w-4.5" aria-hidden="true" />
          </div>
          <div>
            <h3 className="text-lg font-bold text-[var(--color-text-primary)] tracking-tight">{subjectName}</h3>
            <span className="text-xs text-[var(--color-text-primary)]/60">
              {attempted} of {totalQuestions} questions attempted
            </span>
          </div>
        </div>

        {/* Score & Percentage */}
        <div className="flex items-baseline gap-2">
          <span className="text-xl font-extrabold text-[var(--color-text-primary)]" data-testid="subject-score">
            {score}
            <span className="text-xs text-[var(--color-text-primary)]/50 font-normal"> / {maxScore}</span>
          </span>
          <span className="px-2 py-0.5 rounded text-xs font-semibold bg-[var(--color-primary)]/20 text-[var(--color-primary-variant)] border border-[var(--color-primary)]/40">
            {percentage.toFixed(0)}%
          </span>
        </div>
      </div>

      {/* Accuracy Bar with Accessible Text Alternative */}
      <div>
        <div className="flex justify-between items-center text-xs mb-1.5">
          <span className="text-[var(--color-text-primary)]/70 font-medium">Subject Accuracy</span>
          <span className="font-bold text-[var(--color-secondary)]" data-testid="subject-accuracy">
            {accuracy.toFixed(0)}%
          </span>
        </div>
        <GlassProgress
          value={accuracy / 100}
          aria-label={`${subjectName} accuracy ${accuracy.toFixed(0)} percent`}
        />
        <span className="sr-only">
          {`${subjectName} accuracy ${accuracy.toFixed(0)} percent`}
        </span>
      </div>

      {/* Breakdown Metrics Grid */}
      <div className="grid grid-cols-3 gap-2.5 text-center">
        <div className="p-2 rounded-lg bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)]">
          <span className="block text-[11px] text-[var(--color-text-primary)]/60">Total Qs</span>
          <span className="text-sm font-semibold text-[var(--color-text-primary)]">{totalQuestions}</span>
        </div>
        <div className="p-2 rounded-lg bg-[var(--color-success)]/5 border border-[var(--color-success)]/20">
          <span className="block text-[11px] text-[var(--color-success)]/80">Correct</span>
          <span className="text-sm font-semibold text-[var(--color-success)]" data-testid="subject-correct">
            {correct}
          </span>
        </div>
        <div className="p-2 rounded-lg bg-[var(--color-error)]/5 border border-[var(--color-error)]/20">
          <span className="block text-[11px] text-[var(--color-error)]/80">Incorrect</span>
          <span className="text-sm font-semibold text-[var(--color-error)]" data-testid="subject-incorrect">
            {incorrect}
          </span>
        </div>
      </div>

      {/* Strengths & Weaknesses (chips) */}
      {(strengths.length > 0 || weaknesses.length > 0) && (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1">
          {/* Strengths */}
          {strengths.length > 0 && (
            <div>
              <span className="flex items-center gap-1.5 text-xs font-semibold text-[var(--color-success)] mb-2">
                <CheckCircle2 className="h-3.5 w-3.5" aria-hidden="true" />
                Key Strengths
              </span>
              <div className="flex flex-wrap gap-1.5">
                {strengths.map((str, idx) => (
                  <span
                    key={idx}
                    className="inline-flex items-center px-2.5 py-0.5 rounded-full text-[11px] font-medium bg-[var(--color-success)]/10 text-[var(--color-success)] border border-[var(--color-success)]/30"
                  >
                    {str}
                  </span>
                ))}
              </div>
            </div>
          )}

          {/* Weaknesses */}
          {weaknesses.length > 0 && (
            <div>
              <span className="flex items-center gap-1.5 text-xs font-semibold text-[var(--color-error)] mb-2">
                <AlertCircle className="h-3.5 w-3.5" aria-hidden="true" />
                Areas to Improve
              </span>
              <div className="flex flex-wrap gap-1.5">
                {weaknesses.map((weak, idx) => (
                  <span
                    key={idx}
                    className="inline-flex items-center px-2.5 py-0.5 rounded-full text-[11px] font-medium bg-[var(--color-error)]/10 text-[var(--color-error)] border border-[var(--color-error)]/30"
                  >
                    {weak}
                  </span>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Top Topics & Weak Topics (up to 3 each) */}
      {(topTopics.length > 0 || weakTopics.length > 0) && (
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-2 border-t border-[var(--color-glass-border)]">
          {topTopics.length > 0 && (
            <div>
              <span className="flex items-center gap-1.5 text-xs font-medium text-[var(--color-text-primary)]/70 mb-1.5">
                <TrendingUp className="h-3.5 w-3.5 text-[var(--color-success)]" aria-hidden="true" />
                Top Topics
              </span>
              <ul className="space-y-1">
                {topTopics.map((top, idx) => (
                  <li key={idx} className="text-xs text-[var(--color-text-primary)]/90 flex items-center gap-1.5">
                    <span className="h-1.5 w-1.5 rounded-full bg-[var(--color-success)]" aria-hidden="true" />
                    <span className="truncate">{top}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}

          {weakTopics.length > 0 && (
            <div>
              <span className="flex items-center gap-1.5 text-xs font-medium text-[var(--color-text-primary)]/70 mb-1.5">
                <TrendingDown className="h-3.5 w-3.5 text-[var(--color-warning)]" aria-hidden="true" />
                Focus Topics
              </span>
              <ul className="space-y-1">
                {weakTopics.map((weak, idx) => (
                  <li key={idx} className="text-xs text-[var(--color-text-primary)]/90 flex items-center gap-1.5">
                    <span className="h-1.5 w-1.5 rounded-full bg-[var(--color-warning)]" aria-hidden="true" />
                    <span className="truncate">{weak}</span>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </div>
      )}

      {/* AI Subject Insight note if available */}
      {aiInsights && (
        <div className="p-3 rounded-lg bg-[var(--color-primary)]/10 border border-[var(--color-primary)]/25 text-xs text-[var(--color-text-primary)]/90 flex items-start gap-2">
          <Sparkles className="h-4 w-4 text-[var(--color-primary-variant)] shrink-0 mt-0.5" aria-hidden="true" />
          <div>
            <span className="font-semibold text-[var(--color-primary-variant)] block mb-0.5">AI Subject Analysis</span>
            <span>{aiInsights}</span>
          </div>
        </div>
      )}
    </GlassCard>
  );
};

export interface SubjectAnalysisListProps {
  subjects: SubjectAnalysis[];
  className?: string;
}

export const SubjectAnalysisList: React.FC<SubjectAnalysisListProps> = ({
  subjects,
  className = '',
}) => {
  if (!subjects || subjects.length === 0) {
    return (
      <GlassCard className={`p-6 text-center ${className}`}>
        <p className="text-sm text-[var(--color-text-primary)]/60">No subject-level breakdown available for this report.</p>
      </GlassCard>
    );
  }

  return (
    <div className={`space-y-4 ${className}`} data-testid="subject-analysis-list">
      <div className="flex items-center justify-between">
        <h2 className="text-lg font-bold text-[var(--color-text-primary)] flex items-center gap-2">
          <Award className="h-5 w-5 text-[var(--color-primary-variant)]" aria-hidden="true" />
          Subject-Wise Analysis
        </h2>
        <span className="text-xs text-[var(--color-text-primary)]/60">
          {subjects.length} {subjects.length === 1 ? 'subject' : 'subjects'}
        </span>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
        {subjects.map((sub, idx) => (
          <SubjectAnalysisCard key={sub.subject || idx} subject={sub} />
        ))}
      </div>
    </div>
  );
};
