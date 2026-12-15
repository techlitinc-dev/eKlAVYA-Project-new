import React, { useState } from 'react';
import { X, RefreshCw, AlertCircle, Sparkles } from 'lucide-react';
import { Schedule } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';

interface RegenerateModalProps {
  schedule: Schedule;
  isOpen: boolean;
  onClose: () => void;
  onSuccess: (updatedSchedule: Schedule) => void;
}

export const RegenerateModal: React.FC<RegenerateModalProps> = ({
  schedule,
  isOpen,
  onClose,
  onSuccess,
}) => {
  if (!isOpen) return null;

  // Default to first incomplete day
  const firstIncompleteDay = schedule.days.find((d) => !d.completed && d.completion_percentage < 100)?.day_number || 1;
  const [currentDay, setCurrentDay] = useState<number>(firstIncompleteDay);
  const [submitting, setSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const handleRegenerate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (currentDay < 1 || currentDay > schedule.total_days) {
      setErrorMessage(`Day number must be between 1 and ${schedule.total_days}.`);
      return;
    }

    setSubmitting(true);
    setErrorMessage(null);

    try {
      const updated = await scheduleApi.regenerateSchedule(schedule.schedule_id, currentDay);
      onSuccess(updated);
      onClose();
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to adaptively regenerate study plan. Please try again.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md">
      <div className="relative w-full max-w-md rounded-3xl border border-slate-800 bg-slate-900 p-6 shadow-2xl space-y-6">
        <div className="flex items-center justify-between border-b border-slate-800 pb-4">
          <div>
            <h3 className="text-xl font-extrabold text-white flex items-center gap-2">
              <Sparkles className="w-5 h-5 text-indigo-400" />
              Adaptively Regenerate Plan
            </h3>
            <p className="text-xs text-slate-400 mt-1">
              Re-optimize study schedule from current progress
            </p>
          </div>
          <button
            onClick={onClose}
            className="p-1 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800 transition-colors cursor-pointer"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {errorMessage && (
          <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-300 flex items-center gap-2">
            <AlertCircle className="w-4 h-4 text-rose-400 flex-shrink-0" />
            <span>{errorMessage}</span>
          </div>
        )}

        <div className="rounded-2xl border border-indigo-500/20 bg-indigo-500/10 p-4 text-xs text-indigo-300 space-y-2">
          <div className="font-bold text-white flex items-center gap-1.5">
            <RefreshCw className="w-4 h-4 text-indigo-400" />
            Consequences of Adaptive Recalculation:
          </div>
          <ul className="list-disc list-inside space-y-1 text-slate-300 text-[11px]">
            <li>Days from <strong>Day {currentDay}</strong> onward will be re-planned by AI based on velocity.</li>
            <li>Completed days and logged study progress prior to Day {currentDay} are preserved.</li>
            <li>Your target exam date ({schedule.exam_date}) and daily bandwidth ({schedule.daily_study_hours}h) remain unchanged.</li>
          </ul>
        </div>

        <form onSubmit={handleRegenerate} className="space-y-4">
          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-1.5">
              Regenerate From Day Number (1 – {schedule.total_days})
            </label>
            <input
              type="number"
              min={1}
              max={schedule.total_days}
              value={currentDay}
              onChange={(e) => setCurrentDay(Number(e.target.value))}
              className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-sm text-white font-bold"
            />
          </div>

          <div className="flex gap-3 pt-3 border-t border-slate-800">
            <button
              type="button"
              onClick={onClose}
              disabled={submitting}
              className="flex-1 py-2.5 rounded-xl border border-slate-800 bg-slate-800/40 text-slate-300 hover:bg-slate-800 text-xs font-bold cursor-pointer transition-colors"
            >
              Cancel
            </button>
            <button
              type="submit"
              disabled={submitting}
              className="flex-1 py-2.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-extrabold cursor-pointer transition-all disabled:opacity-60 shadow-lg shadow-indigo-600/20"
            >
              {submitting ? 'Regenerating Plan...' : 'Regenerate Plan →'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};
