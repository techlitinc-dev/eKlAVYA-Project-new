import React from 'react';
import { GlassCard } from './GlassCard';

export interface ResultCardProps {
  percentage: number;
  score: number;
  totalMarks: number;
  examType: string;
  className?: string;
}

export const ResultCard: React.FC<ResultCardProps> = ({
  percentage,
  score,
  totalMarks,
  examType,
  className = '',
}) => {
  const radius = 54;
  const stroke = 10;
  const normalizedRadius = radius - stroke * 0.5;
  const circumference = normalizedRadius * 2 * Math.PI;
  const strokeDashoffset =
    circumference - (Math.min(100, Math.max(0, percentage)) / 100) * circumference;

  const scoreFormatted = Number.isInteger(score) ? score.toString() : score.toFixed(1);
  const totalMarksFormatted = Number.isInteger(totalMarks) ? totalMarks.toString() : totalMarks.toFixed(1);
  const pctFormatted = `${percentage.toFixed(1)}%`;
  const announcement = `Scored ${scoreFormatted} of ${totalMarksFormatted} (${pctFormatted}) in ${examType}`;

  return (
    <GlassCard className={`flex flex-col items-center p-6 ${className}`} aria-label={announcement}>
      <div className="w-full flex items-center justify-between mb-6">
        <h2 className="text-xl font-semibold text-[#F5F6FA]">Test Result</h2>
        <span className="px-2.5 py-1 rounded-lg bg-[#6C5CE7]/24 border border-[#A29BFE] text-xs font-bold text-[#A29BFE]">
          {examType}
        </span>
      </div>

      <div className="relative flex items-center justify-center my-4">
        <svg height={radius * 2} width={radius * 2} className="transform -rotate-90">
          <circle
            stroke="rgba(255, 255, 255, 0.14)"
            fill="transparent"
            strokeWidth={stroke}
            r={normalizedRadius}
            cx={radius}
            cy={radius}
          />
          <circle
            stroke="#6C5CE7"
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
          <span className="text-2xl font-bold text-[#F5F6FA]">{pctFormatted}</span>
          <span className="text-xs text-[#B8F5F6FA]">Accuracy</span>
        </div>
      </div>

      <p className="mt-4 text-sm font-medium text-[#B8F5F6FA] text-center">
        Scored {scoreFormatted} of {totalMarksFormatted} ({pctFormatted})
      </p>
    </GlassCard>
  );
};

