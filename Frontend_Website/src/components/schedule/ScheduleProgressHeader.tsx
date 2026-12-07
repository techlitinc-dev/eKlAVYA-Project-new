import React from 'react';
import { Calendar, Flame, CheckCircle, Clock } from 'lucide-react';
import { ProgressSummary } from '../../types/schedule';

interface ScheduleProgressHeaderProps {
  summary: ProgressSummary | null;
  totalDays: number;
  completedDays: number;
  examDate?: string;
  examType?: string;
}

export const ScheduleProgressHeader: React.FC<ScheduleProgressHeaderProps> = ({
  summary,
  totalDays,
  completedDays,
  examDate,
  examType,
}) => {
  const percentage = summary
    ? Math.round(summary.completion_percentage)
    : totalDays > 0
    ? Math.round((completedDays / totalDays) * 100)
    : 0;

  const streak = summary?.current_study_streak || 0;
  const hoursStudied = summary ? summary.total_hours_studied.toFixed(1) : '0.0';

  const daysRemaining = summary?.days_until_exam ?? (
    examDate
      ? Math.max(0, Math.ceil((new Date(examDate).getTime() - new Date().setHours(0, 0, 0, 0)) / 86400000))
      : 0
  );

  return (
    <div className="relative overflow-hidden rounded-3xl border border-slate-800 bg-slate-900/60 backdrop-blur-xl p-6 shadow-2xl">
      <div className="flex flex-col md:flex-row items-center justify-between gap-6">
        {/* Left: Progress Circle & Overview */}
        <div className="flex items-center gap-6">
          <div className="relative w-24 h-24 flex items-center justify-center flex-shrink-0">
            <svg className="w-full h-full -rotate-90" viewBox="0 0 100 100">
              <circle
                cx="50"
                cy="50"
                r="42"
                className="stroke-slate-800"
                strokeWidth="10"
                fill="none"
              />
              <circle
                cx="50"
                cy="50"
                r="42"
                className="stroke-sky-500 transition-all duration-1000 ease-out"
                strokeWidth="10"
                strokeDasharray="264"
                strokeDashoffset={264 - (264 * percentage) / 100}
                strokeLinecap="round"
                fill="none"
              />
            </svg>
            <div className="absolute inset-0 flex flex-col items-center justify-center text-center">
              <span className="text-xl font-extrabold text-white">{percentage}%</span>
              <span className="text-[10px] text-slate-400 uppercase tracking-wider font-semibold">Done</span>
            </div>
          </div>

          <div>
            <div className="flex items-center gap-2 mb-1">
              <span className="px-2.5 py-0.5 rounded-full text-[11px] font-extrabold uppercase tracking-wider bg-sky-500/10 text-sky-400 border border-sky-500/20">
                {examType ? examType.replace('_', ' ') : 'JEE / NEET'} Study Plan
              </span>
            </div>
            <h2 className="text-xl font-extrabold text-white">
              {completedDays} of {totalDays} Days Completed
            </h2>
            <p className="text-xs text-slate-400 mt-1">
              {summary ? `${summary.topics_completed} of ${summary.total_topics} topics mastered` : 'Adaptive pacing based on your diagnostic performance'}
            </p>
          </div>
        </div>

        {/* Right: Quick Stat Chips */}
        <div className="grid grid-cols-3 gap-3 w-full md:w-auto">
          <div className="rounded-2xl border border-slate-800 bg-slate-950/60 px-4 py-3 text-center">
            <div className="flex items-center justify-center gap-1.5 text-amber-400 text-xs font-bold mb-1">
              <Flame className="w-4 h-4 fill-amber-400/30" />
              <span>Streak</span>
            </div>
            <div className="text-lg font-extrabold text-white">{streak} Days</div>
            <div className="text-[10px] text-slate-400">Current run</div>
          </div>

          <div className="rounded-2xl border border-slate-800 bg-slate-950/60 px-4 py-3 text-center">
            <div className="flex items-center justify-center gap-1.5 text-indigo-400 text-xs font-bold mb-1">
              <Clock className="w-4 h-4" />
              <span>Studied</span>
            </div>
            <div className="text-lg font-extrabold text-white">{hoursStudied}h</div>
            <div className="text-[10px] text-slate-400">Total logged</div>
          </div>

          <div className="rounded-2xl border border-slate-800 bg-slate-950/60 px-4 py-3 text-center">
            <div className="flex items-center justify-center gap-1.5 text-emerald-400 text-xs font-bold mb-1">
              <Calendar className="w-4 h-4" />
              <span>Target</span>
            </div>
            <div className="text-lg font-extrabold text-white">{daysRemaining}d</div>
            <div className="text-[10px] text-slate-400">Until exam</div>
          </div>
        </div>
      </div>
    </div>
  );
};
