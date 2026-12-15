import React, { useState } from 'react';
import { X, CheckCircle, Clock, AlertTriangle, MessageSquare } from 'lucide-react';
import { ScheduleDay, DayStatus, ProgressUpdatePayload } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';

interface DayCompletionModalProps {
  scheduleId: string;
  day: ScheduleDay;
  isOpen: boolean;
  onClose: () => void;
  onSuccess: (updatedDay: ScheduleDay) => void;
}

export const DayCompletionModal: React.FC<DayCompletionModalProps> = ({
  scheduleId,
  day,
  isOpen,
  onClose,
  onSuccess,
}) => {
  if (!isOpen) return null;

  const [status, setStatus] = useState<DayStatus>('completed');
  const [topicChecked, setTopicChecked] = useState<boolean[]>(
    day.topics.map(() => true)
  );
  const [topicTimeSpent, setTopicTimeSpent] = useState<number[]>(
    day.topics.map((t) => t.estimated_hours || 1.0)
  );
  const [topicNotes, setTopicNotes] = useState<string[]>(
    day.topics.map(() => '')
  );
  const [totalTime, setTotalTime] = useState<number>(day.total_hours || 4.0);
  const [completionPercentage, setCompletionPercentage] = useState<number>(100);
  const [submitting, setSubmitting] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const toggleTopicCheck = (index: number) => {
    const updated = [...topicChecked];
    updated[index] = !updated[index];
    setTopicChecked(updated);

    const checkedCount = updated.filter(Boolean).length;
    const newPercent = day.topics.length > 0 ? Math.round((checkedCount / day.topics.length) * 100) : 100;
    setCompletionPercentage(newPercent);
    if (newPercent === 100) setStatus('completed');
    else if (newPercent === 0) setStatus('skipped');
    else setStatus('partial');
  };

  const handleTimeChange = (index: number, val: number) => {
    const updated = [...topicTimeSpent];
    updated[index] = Math.max(0, val);
    setTopicTimeSpent(updated);
    setTotalTime(updated.reduce((a, b) => a + b, 0));
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setErrorMessage(null);

    const now = new Date();
    const updateDate = day.schedule_date || now.toISOString().split('T')[0];

    const topicsCompleted = day.topics.map((t, idx) => ({
      topic: t.topic,
      time_spent: topicTimeSpent[idx] || 0,
      completion_percentage: topicChecked[idx] ? 100 : 0,
      notes: topicNotes[idx] || undefined,
    }));

    const payload: ProgressUpdatePayload = {
      schedule_id: scheduleId,
      day_number: day.day_number,
      update_date: updateDate,
      status,
      topics_completed: topicsCompleted,
      total_time_spent: Number(totalTime) || 0,
      completion_percentage: Number(completionPercentage) || 0,
    };

    try {
      await scheduleApi.updateProgress(payload);
      const updatedDay: ScheduleDay = {
        ...day,
        completed: status === 'completed',
        completion_percentage: completionPercentage,
      };
      onSuccess(updatedDay);
      onClose();
    } catch (err: any) {
      setErrorMessage(err?.message || 'Failed to update study progress. Please check inputs and retry.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md overflow-y-auto">
      <div className="relative w-full max-w-lg rounded-3xl border border-slate-800 bg-slate-900 p-6 shadow-2xl space-y-6 max-h-[90vh] overflow-y-auto">
        {/* Header */}
        <div className="flex items-center justify-between border-b border-slate-800 pb-4">
          <div>
            <h3 className="text-xl font-extrabold text-white flex items-center gap-2">
              <CheckCircle className="w-5 h-5 text-emerald-400" />
              Mark Day {day.day_number} Complete
            </h3>
            <p className="text-xs text-slate-400 mt-1">
              {day.schedule_date ? `Scheduled for ${day.schedule_date}` : 'Record study progress & time spent'}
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
            <AlertTriangle className="w-4 h-4 text-rose-400 flex-shrink-0" />
            <span>{errorMessage}</span>
          </div>
        )}

        <form onSubmit={handleSubmit} className="space-y-5">
          {/* Status Selection Chips */}
          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-2">Day Status</label>
            <div className="grid grid-cols-3 gap-2">
              {(['completed', 'partial', 'skipped'] as DayStatus[]).map((st) => {
                const isSel = status === st;
                return (
                  <button
                    key={st}
                    type="button"
                    onClick={() => {
                      setStatus(st);
                      if (st === 'completed') setCompletionPercentage(100);
                      if (st === 'skipped') setCompletionPercentage(0);
                      if (st === 'partial') setCompletionPercentage(50);
                    }}
                    className={`py-2 px-3 rounded-xl text-xs font-bold capitalize transition-all cursor-pointer border ${
                      isSel
                        ? st === 'completed'
                          ? 'border-emerald-500 bg-emerald-500/20 text-emerald-300'
                          : st === 'partial'
                          ? 'border-amber-500 bg-amber-500/20 text-amber-300'
                          : 'border-rose-500 bg-rose-500/20 text-rose-300'
                        : 'border-slate-800 bg-slate-950/60 text-slate-400 hover:text-white'
                    }`}
                  >
                    {st}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Topics Checklist */}
          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-2">
              Topics Covered ({day.topics.length})
            </label>
            <div className="space-y-3">
              {day.topics.map((t, idx) => (
                <div
                  key={idx}
                  className={`p-3 rounded-2xl border transition-all ${
                    topicChecked[idx]
                      ? 'border-slate-700 bg-slate-950/80'
                      : 'border-slate-800/60 bg-slate-950/30 opacity-70'
                  }`}
                >
                  <div className="flex items-start justify-between gap-3">
                    <label className="flex items-start gap-2.5 cursor-pointer flex-1">
                      <input
                        type="checkbox"
                        checked={topicChecked[idx]}
                        onChange={() => toggleTopicCheck(idx)}
                        className="mt-0.5 rounded border-slate-700 text-sky-500 focus:ring-sky-500"
                      />
                      <div>
                        <div className="text-xs font-bold text-white">{t.topic}</div>
                        <div className="text-[10px] text-slate-400">{t.subject} • Est: {t.estimated_hours}h</div>
                      </div>
                    </label>

                    <div className="flex items-center gap-1.5 flex-shrink-0">
                      <Clock className="w-3.5 h-3.5 text-slate-400" />
                      <input
                        type="number"
                        step="0.5"
                        min="0"
                        max="24"
                        value={topicTimeSpent[idx]}
                        onChange={(e) => handleTimeChange(idx, Number(e.target.value))}
                        className="w-16 px-2 py-1 rounded-lg bg-slate-900 border border-slate-800 text-xs text-white text-center"
                      />
                      <span className="text-[10px] text-slate-400">h</span>
                    </div>
                  </div>

                  {topicChecked[idx] && (
                    <div className="mt-2.5 pt-2 border-t border-slate-900 flex items-center gap-2">
                      <MessageSquare className="w-3.5 h-3.5 text-slate-500" />
                      <input
                        type="text"
                        placeholder="Notes (e.g. need more revision on second law)"
                        value={topicNotes[idx]}
                        onChange={(e) => {
                          const n = [...topicNotes];
                          n[idx] = e.target.value;
                          setTopicNotes(n);
                        }}
                        className="w-full bg-transparent text-xs text-slate-300 placeholder-slate-600 focus:outline-none"
                      />
                    </div>
                  )}
                </div>
              ))}
            </div>
          </div>

          {/* Total Summary Row */}
          <div className="grid grid-cols-2 gap-3 pt-2">
            <div>
              <label className="block text-xs font-semibold text-slate-300 mb-1">Total Hours Studied</label>
              <input
                type="number"
                step="0.5"
                min="0"
                value={totalTime}
                onChange={(e) => setTotalTime(Number(e.target.value))}
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
              />
            </div>
            <div>
              <label className="block text-xs font-semibold text-slate-300 mb-1">Completion %</label>
              <input
                type="number"
                min="0"
                max="100"
                value={completionPercentage}
                onChange={(e) => setCompletionPercentage(Number(e.target.value))}
                className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
              />
            </div>
          </div>

          {/* Action Buttons */}
          <div className="flex gap-3 pt-4 border-t border-slate-800">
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
              className="flex-1 py-2.5 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 text-xs font-extrabold cursor-pointer transition-all disabled:opacity-60 shadow-lg shadow-emerald-500/20"
            >
              {submitting ? 'Saving Progress...' : 'Confirm Completion'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};
