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
          icon: <AlertCircle className="w-3 h-3 text-[#D63031]" aria-hidden="true" />,
          bg: 'bg-[#D63031]/12',
          border: 'border-[#D63031]',
          text: 'text-[#D63031]',
          label: 'HIGH',
        };
      case 'MEDIUM':
        return {
          icon: <Minus className="w-3 h-3 text-[#FDCB6E]" aria-hidden="true" />,
          bg: 'bg-[#FDCB6E]/12',
          border: 'border-[#FDCB6E]',
          text: 'text-[#FDCB6E]',
          label: 'MEDIUM',
        };
      case 'LOW':
        return {
          icon: <ArrowDown className="w-3 h-3 text-[#00B894]" aria-hidden="true" />,
          bg: 'bg-[#00B894]/12',
          border: 'border-[#00B894]',
          text: 'text-[#00B894]',
          label: 'LOW',
        };
      default:
        return {
          icon: null,
          bg: 'bg-[#A29BFE]/12',
          border: 'border-[#A29BFE]',
          text: 'text-[#A29BFE]',
          label: priority,
        };
    }
  };

  return (
    <GlassCard className={`flex flex-col gap-4 ${className}`}>
      <div className="flex items-center gap-2.5">
        <BarChart3 className="w-5 h-5 text-[#A29BFE]" aria-hidden="true" />
        <h2 className="text-xl font-semibold text-[#F5F6FA]">{title}</h2>
      </div>

      <div className="flex flex-col gap-4 divide-y divide-white/10 mt-1">
        {rows.map((row, idx) => {
          const badge = getPriorityBadge(row.priority);

          return (
            <div key={idx} className={idx > 0 ? 'pt-4' : ''}>
              <div className="flex items-center justify-between gap-3 mb-2">
                <span className="text-sm font-medium text-[#F5F6FA] truncate">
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

