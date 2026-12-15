import React from 'react';
import { GlassCard } from '../glass/GlassCard';
import { AnalyticsOverview } from '../../types/analytics';
import {
  Award,
  CheckCircle2,
  XCircle,
  HelpCircle,
  Clock,
  Target,
  Percent,
  Calendar,
} from 'lucide-react';

export interface OverviewCardProps {
  overview: AnalyticsOverview;
  generatedAt?: string | null;
  className?: string;
}

export const OverviewCard: React.FC<OverviewCardProps> = ({
  overview,
  generatedAt,
  className = '',
}) => {
  // Defensive normalization
  const totalScore = Number.isFinite(Number(overview?.total_score)) ? Number(overview?.total_score) : 0;
  const maxScore = Math.max(1, Number.isFinite(Number(overview?.max_score)) ? Number(overview?.max_score) : 1);
  const rawPct = Number(overview?.percentage);
  const percentage = Number.isFinite(rawPct) ? Math.min(100, Math.max(0, rawPct)) : 0;
  const rawAcc = Number(overview?.accuracy);
  const accuracy = Number.isFinite(rawAcc) ? Math.min(100, Math.max(0, rawAcc)) : 0;
  const totalQuestions = Number.isFinite(Number(overview?.total_questions)) ? Math.max(0, Number(overview?.total_questions)) : 0;
  const attempted = Number.isFinite(Number(overview?.attempted)) ? Math.max(0, Number(overview?.attempted)) : 0;
  const correct = Number.isFinite(Number(overview?.correct)) ? Math.max(0, Number(overview?.correct)) : 0;
  const incorrect = Number.isFinite(Number(overview?.incorrect)) ? Math.max(0, Number(overview?.incorrect)) : 0;
  const unattempted = Number.isFinite(Number(overview?.unattempted))
    ? Math.max(0, Number(overview?.unattempted))
    : Math.max(0, totalQuestions - attempted);
  const percentile =
    overview?.percentile != null && Number.isFinite(Number(overview.percentile))
      ? Number(overview.percentile)
      : null;
  const timeTaken =
    overview?.time_taken != null && Number.isFinite(Number(overview.time_taken))
      ? Number(overview.time_taken)
      : null;
  const examType = overview?.exam_type || 'DIAGNOSTIC';

  // SVG Circular progress ring calculations
  const radius = 48;
  const stroke = 8;
  const normalizedRadius = radius - stroke * 0.5;
  const circumference = normalizedRadius * 2 * Math.PI;
  const strokeDashoffset = circumference - (percentage / 100) * circumference;

  // Format time taken
  const formatTime = (seconds: number): string => {
    const mins = Math.floor(seconds / 60);
    const secs = seconds % 60;
    if (mins === 0) return `${secs}s`;
    return secs > 0 ? `${mins}m ${secs}s` : `${mins}m`;
  };

  // Format generated date
  const formattedDate = generatedAt
    ? (() => {
        try {
          const d = new Date(generatedAt);
          return isNaN(d.getTime()) ? null : d.toLocaleDateString(undefined, {
            year: 'numeric',
            month: 'short',
            day: 'numeric',
          });
        } catch {
          return null;
        }
      })()
    : null;

  return (
    <GlassCard
      strong
      data-testid="overview-card"
      role="region"
      aria-label="Assessment Overview"
      className={`flex flex-col gap-6 p-6 sm:p-8 ${className}`}
    >
      {/* Header with Title, Exam Badge, and Date */}
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-[var(--color-glass-border)] pb-4">
        <div className="flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[var(--color-primary)]/20 border border-[var(--color-primary)]/40 text-[var(--color-primary-variant)]">
            <Award className="h-5 w-5" aria-hidden="true" />
          </div>
          <div>
            <h2 className="text-xl font-bold text-[var(--color-text-primary)] tracking-tight">Overall Performance</h2>
            <p className="text-xs text-[var(--color-text-primary)]/70">Diagnostic evaluation summary</p>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <span className="inline-flex items-center px-3 py-1 rounded-full text-xs font-semibold bg-[var(--color-primary)]/20 border border-[var(--color-primary-variant)]/40 text-[var(--color-primary-variant)] tracking-wide">
            {examType}
          </span>
          {formattedDate && (
            <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs text-[var(--color-text-primary)]/70 bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)]">
              <Calendar className="h-3.5 w-3.5" aria-hidden="true" />
              <span>{formattedDate}</span>
            </span>
          )}
        </div>
      </div>

      {/* Main Stats: Score Ring + Key Metrics */}
      <div className="grid grid-cols-1 md:grid-cols-12 gap-6 items-center">
        {/* Left: Score Ring */}
        <div className="md:col-span-4 flex flex-col items-center justify-center p-4 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)]">
          <div className="relative flex items-center justify-center my-2">
            <svg
              height={radius * 2}
              width={radius * 2}
              className="transform -rotate-90"
              aria-hidden="true"
            >
              <circle
                stroke="rgba(124, 58, 237, 0.12)"
                fill="transparent"
                strokeWidth={stroke}
                r={normalizedRadius}
                cx={radius}
                cy={radius}
              />
              <circle
                stroke="var(--color-primary)"
                fill="transparent"
                strokeWidth={stroke}
                strokeDasharray={`${circumference} ${circumference}`}
                style={{ strokeDashoffset }}
                strokeLinecap="round"
                r={normalizedRadius}
                cx={radius}
                cy={radius}
                className="transition-all duration-500 ease-out"
              />
            </svg>
            <div className="absolute flex flex-col items-center justify-center text-center">
              <span className="text-2xl font-extrabold text-[var(--color-text-primary)]" data-testid="overview-percentage">
                {percentage.toFixed(0)}%
              </span>
              <span className="text-[10px] uppercase tracking-wider text-[var(--color-text-primary)]/60 font-semibold">
                Score
              </span>
            </div>
          </div>
          <span className="sr-only">
            Overall score {percentage.toFixed(1)} percent
          </span>
          <p className="text-sm font-medium text-[var(--color-text-primary)]/80 mt-1">
            {totalScore} / {maxScore} Marks
          </p>
        </div>

        {/* Right: Key Performance Pillars */}
        <div className="md:col-span-8 grid grid-cols-2 sm:grid-cols-3 gap-3">
          {/* Total Score */}
          <div className="p-3.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] flex flex-col justify-between">
            <div className="flex items-center gap-2 text-xs text-[var(--color-text-primary)]/70">
              <Target className="h-4 w-4 text-[var(--color-primary-variant)]" aria-hidden="true" />
              <span>Total Score</span>
            </div>
            <div className="mt-2">
              <span className="text-xl font-bold text-[var(--color-text-primary)]" data-testid="overview-total-score">
                {totalScore}
              </span>
              <span className="text-xs text-[var(--color-text-primary)]/50 font-normal ml-1">/ {maxScore}</span>
            </div>
          </div>

          {/* Accuracy */}
          <div className="p-3.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] flex flex-col justify-between">
            <div className="flex items-center gap-2 text-xs text-[var(--color-text-primary)]/70">
              <Percent className="h-4 w-4 text-[var(--color-secondary)]" aria-hidden="true" />
              <span>Accuracy</span>
            </div>
            <div className="mt-2">
              <span className="text-xl font-bold text-[var(--color-secondary)]" data-testid="overview-accuracy">
                {accuracy.toFixed(0)}%
              </span>
            </div>
          </div>

          {/* Percentile (Strictly hidden when null per spec) */}
          {percentile != null && (
            <div className="p-3.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] flex flex-col justify-between" data-testid="overview-percentile">
              <div className="flex items-center gap-2 text-xs text-[var(--color-text-primary)]/70">
                <Award className="h-4 w-4 text-[var(--color-warning)]" aria-hidden="true" />
                <span>Percentile</span>
              </div>
              <div className="mt-2">
                <span className="text-xl font-bold text-[var(--color-warning)]">
                  {percentile.toFixed(1)}
                  <span className="text-xs font-normal text-[var(--color-warning)]/70 ml-0.5">th</span>
                </span>
              </div>
            </div>
          )}

          {/* Time Taken (Shown only if available) */}
          {timeTaken != null && timeTaken > 0 && (
            <div className="p-3.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] flex flex-col justify-between" data-testid="overview-time-taken">
              <div className="flex items-center gap-2 text-xs text-[var(--color-text-primary)]/70">
                <Clock className="h-4 w-4 text-[var(--color-primary-variant)]" aria-hidden="true" />
                <span>Time Taken</span>
              </div>
              <div className="mt-2">
                <span className="text-xl font-bold text-[var(--color-text-primary)]">
                  {formatTime(timeTaken)}
                </span>
              </div>
            </div>
          )}

          {/* Questions Attempted */}
          <div className="p-3.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] flex flex-col justify-between">
            <div className="flex items-center gap-2 text-xs text-[var(--color-text-primary)]/70">
              <HelpCircle className="h-4 w-4 text-[var(--color-text-primary)]/60" aria-hidden="true" />
              <span>Questions</span>
            </div>
            <div className="mt-2">
              <span className="text-xl font-bold text-[var(--color-text-primary)]">
                {attempted}
              </span>
              <span className="text-xs text-[var(--color-text-primary)]/50 font-normal ml-1">/ {totalQuestions}</span>
            </div>
          </div>
        </div>
      </div>

      {/* Question Breakdown Row */}
      <div className="pt-2 border-t border-[var(--color-glass-border)]">
        <h3 className="text-xs font-semibold uppercase tracking-wider text-[var(--color-text-primary)]/60 mb-3">
          Question Breakdown
        </h3>
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
          {/* Attempted */}
          <div className="flex items-center gap-3 p-3 rounded-lg bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)]">
            <div className="h-2.5 w-2.5 rounded-full bg-[var(--color-primary)]" aria-hidden="true" />
            <div>
              <p className="text-xs text-[var(--color-text-primary)]/60">Attempted</p>
              <p className="text-base font-semibold text-[var(--color-text-primary)]" data-testid="overview-attempted">
                {attempted}
              </p>
            </div>
          </div>

          {/* Correct */}
          <div className="flex items-center gap-3 p-3 rounded-lg bg-[var(--color-success)]/5 border border-[var(--color-success)]/20">
            <CheckCircle2 className="h-4 w-4 text-[var(--color-success)] shrink-0" aria-hidden="true" />
            <div>
              <p className="text-xs text-[var(--color-success)]/80">Correct</p>
              <p className="text-base font-semibold text-[var(--color-success)]" data-testid="overview-correct">
                {correct}
              </p>
            </div>
          </div>

          {/* Incorrect */}
          <div className="flex items-center gap-3 p-3 rounded-lg bg-[var(--color-error)]/5 border border-[var(--color-error)]/20">
            <XCircle className="h-4 w-4 text-[var(--color-error)] shrink-0" aria-hidden="true" />
            <div>
              <p className="text-xs text-[var(--color-error)]/80">Incorrect</p>
              <p className="text-base font-semibold text-[var(--color-error)]" data-testid="overview-incorrect">
                {incorrect}
              </p>
            </div>
          </div>

          {/* Unattempted */}
          <div className="flex items-center gap-3 p-3 rounded-lg bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)]">
            <div className="h-2.5 w-2.5 rounded-full bg-[var(--color-primary)]/20" aria-hidden="true" />
            <div>
              <p className="text-xs text-[var(--color-text-primary)]/60">Unattempted</p>
              <p className="text-base font-semibold text-[var(--color-text-primary)]" data-testid="overview-unattempted">
                {unattempted}
              </p>
            </div>
          </div>
        </div>
      </div>
    </GlassCard>
  );
};
