import React from 'react';
import { ScheduleDay } from '../../types/schedule';
import { CheckCircle2, Circle } from 'lucide-react';

interface WeekStripViewProps {
  days: ScheduleDay[];
  selectedDayNumber: number;
  onSelectDay: (dayNumber: number) => void;
  revisionDays?: number[];
  practiceTestDays?: number[];
  bufferDays?: number[];
}

export const WeekStripView: React.FC<WeekStripViewProps> = ({
  days,
  selectedDayNumber,
  onSelectDay,
  revisionDays = [],
  practiceTestDays = [],
  bufferDays = [],
}) => {
  if (!days || days.length === 0) return null;

  return (
    <div className="relative overflow-x-auto pb-2 scrollbar-thin scrollbar-thumb-slate-700">
      <div className="flex gap-2 min-w-max">
        {days.map((day) => {
          const isSelected = day.day_number === selectedDayNumber;
          const isRevision = revisionDays.includes(day.day_number);
          const isPractice = practiceTestDays.includes(day.day_number);
          const isBuffer = bufferDays.includes(day.day_number);

          let badgeColor = 'bg-slate-800 text-slate-300';
          let dayTypeLabel = 'Study';
          if (isRevision) {
            badgeColor = 'bg-indigo-500/20 text-indigo-300 border border-indigo-500/30';
            dayTypeLabel = 'Revision';
          } else if (isPractice) {
            badgeColor = 'bg-emerald-500/20 text-emerald-300 border border-emerald-500/30';
            dayTypeLabel = 'Test';
          } else if (isBuffer) {
            badgeColor = 'bg-amber-500/20 text-amber-300 border border-amber-500/30';
            dayTypeLabel = 'Buffer';
          }

          const isCompleted = day.completed || day.completion_percentage >= 100;

          return (
            <button
              key={day.day_number}
              onClick={() => onSelectDay(day.day_number)}
              className={`flex flex-col items-center justify-between p-3 rounded-2xl border transition-all cursor-pointer min-w-[84px] text-center ${
                isSelected
                  ? 'border-sky-500 bg-sky-500/10 shadow-lg shadow-sky-500/10'
                  : 'border-slate-800 bg-slate-900/60 hover:border-slate-700'
              }`}
            >
              <div className="flex items-center justify-between w-full mb-1">
                <span className="text-[10px] font-bold text-slate-400">Day {day.day_number}</span>
                {isCompleted ? (
                  <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400" />
                ) : (
                  <Circle className="w-3.5 h-3.5 text-slate-600" />
                )}
              </div>

              <div className="text-xs font-extrabold text-white my-1">
                {day.schedule_date ? new Date(day.schedule_date).toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : `Day ${day.day_number}`}
              </div>

              <span className={`px-1.5 py-0.5 rounded-md text-[9px] font-extrabold uppercase tracking-wider ${badgeColor}`}>
                {dayTypeLabel}
              </span>
            </button>
          );
        })}
      </div>
    </div>
  );
};
