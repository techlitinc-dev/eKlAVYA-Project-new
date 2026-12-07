import React from 'react';
import { DayFilterType } from '../../types/schedule';

interface DayFilterBarProps {
  activeFilter: DayFilterType;
  onChangeFilter: (filter: DayFilterType) => void;
  counts: {
    all: number;
    revision: number;
    practice: number;
    buffer: number;
  };
}

export const DayFilterBar: React.FC<DayFilterBarProps> = ({
  activeFilter,
  onChangeFilter,
  counts,
}) => {
  const filters: Array<{ id: DayFilterType; label: string; count: number; color: string }> = [
    { id: 'all', label: 'All Days', count: counts.all, color: 'bg-sky-500' },
    { id: 'revision', label: 'Revision', count: counts.revision, color: 'bg-indigo-500' },
    { id: 'practice', label: 'Practice Tests', count: counts.practice, color: 'bg-emerald-500' },
    { id: 'buffer', label: 'Buffer Days', count: counts.buffer, color: 'bg-amber-500' },
  ];

  return (
    <div className="flex flex-wrap items-center gap-2">
      {filters.map((f) => {
        const isActive = activeFilter === f.id;
        return (
          <button
            key={f.id}
            onClick={() => onChangeFilter(f.id)}
            className={`flex items-center gap-2 px-3.5 py-1.5 rounded-xl text-xs font-bold transition-all cursor-pointer border ${
              isActive
                ? 'border-sky-500 bg-sky-500 text-slate-950 font-extrabold shadow-md shadow-sky-500/20'
                : 'border-slate-800 bg-slate-900/60 text-slate-300 hover:border-slate-700 hover:text-white'
            }`}
          >
            <span>{f.label}</span>
            <span
              className={`px-1.5 py-0.2 rounded-full text-[10px] font-extrabold ${
                isActive ? 'bg-slate-950/20 text-slate-950' : 'bg-slate-800 text-slate-400'
              }`}
            >
              {f.count}
            </span>
          </button>
        );
      })}
    </div>
  );
};
