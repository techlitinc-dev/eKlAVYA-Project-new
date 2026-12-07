import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import {
  History,
  Calendar,
  Clock,
  ArrowLeft,
  ChevronRight,
  AlertCircle,
  PlusCircle,
  Sparkles,
} from 'lucide-react';
import { Schedule, ScheduleStatus } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';
import { useAuth } from '../../context/AuthContext';

export const ScheduleHistoryPage: React.FC = () => {
  const { childId } = useParams<{ childId: string }>();
  const navigate = useNavigate();
  const { session } = useAuth();
  // Session-resolved fallback — never a hardcoded child id.
  const effectiveChildId = childId || session?.child_id || session?.studentId || '';

  const [history, setHistory] = useState<Schedule[]>([]);
  const [loading, setLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);

  const loadHistory = async () => {
    setLoading(true);
    setError(null);
    try {
      const list = await scheduleApi.getScheduleHistory(effectiveChildId, 10);
      setHistory(list);
    } catch (err: any) {
      setError(err?.message || 'Failed to load study plan history.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (!effectiveChildId) {
      setLoading(false);
      return;
    }
    loadHistory();
  }, [effectiveChildId]);

  const renderStatusBadge = (status: ScheduleStatus) => {
    switch (status) {
      case 'active':
        return (
          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-emerald-500/20 text-emerald-300 border border-emerald-500/30">
            Active
          </span>
        );
      case 'completed':
        return (
          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-sky-500/20 text-sky-300 border border-sky-500/30">
            Completed
          </span>
        );
      case 'abandoned':
        return (
          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-rose-500/20 text-rose-300 border border-rose-500/30">
            Abandoned
          </span>
        );
      default:
        return (
          <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-slate-800 text-slate-400">
            {status}
          </span>
        );
    }
  };

  if (!effectiveChildId) {
    return (
      <div className="max-w-xl mx-auto rounded-3xl border border-slate-800 bg-slate-900/60 p-10 text-center space-y-4">
        <History className="w-10 h-10 text-slate-400 mx-auto" />
        <h2 className="text-xl font-extrabold text-white">No Child Linked</h2>
        <p className="text-xs text-slate-400 max-w-sm mx-auto">
          Link a child from the Parent Dashboard to view schedule history.
        </p>
        <button
          onClick={() => navigate('/parent/dashboard')}
          className="px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-xs font-bold cursor-pointer"
        >
          Go to Dashboard →
        </button>
      </div>
    );
  }

  if (loading) {
    return (
      <div className="flex flex-col items-center justify-center min-h-[60vh] space-y-4">
        <div className="w-10 h-10 border-4 border-sky-500/20 border-t-sky-500 rounded-full animate-spin" />
        <p className="text-sm font-bold text-slate-400">Loading schedule history...</p>
      </div>
    );
  }

  return (
    <div className="max-w-4xl mx-auto space-y-8 pb-12">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div className="flex items-center gap-3">
          <button
            onClick={() => navigate(-1)}
            className="p-2 rounded-xl border border-slate-800 bg-slate-900/60 text-slate-400 hover:text-white transition-colors cursor-pointer"
          >
            <ArrowLeft className="w-5 h-5" />
          </button>
          <div>
            <div className="flex items-center gap-2">
              <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-indigo-500/10 text-indigo-400 border border-indigo-500/20">
                Audit Trail
              </span>
              <span className="text-xs text-slate-400">Parent Governance</span>
            </div>
            <h1 className="text-2xl font-extrabold text-white">Study Schedule History</h1>
          </div>
        </div>

        <button
          onClick={() => navigate(`/parent/schedule/generate/${effectiveChildId}`)}
          className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-xs font-extrabold cursor-pointer transition-all flex items-center gap-1.5"
        >
          <PlusCircle className="w-4 h-4" />
          <span>Generate New Plan</span>
        </button>
      </div>

      {error && (
        <div className="rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-xs text-rose-300 flex items-center gap-2">
          <AlertCircle className="w-5 h-5 text-rose-400 flex-shrink-0" />
          <span>{error}</span>
        </div>
      )}

      {history.length === 0 ? (
        <div className="rounded-3xl border border-dashed border-slate-800 bg-slate-900/40 p-12 text-center space-y-4">
          <History className="w-10 h-10 text-slate-600 mx-auto" />
          <div>
            <h3 className="text-base font-extrabold text-white">No Schedule History Found</h3>
            <p className="text-xs text-slate-400 mt-1 max-w-sm mx-auto">
              No previous study schedules exist for this student. Once a plan is generated, it will be catalogued here.
            </p>
          </div>
          <button
            onClick={() => navigate(`/parent/schedule/generate/${effectiveChildId}`)}
            className="px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-extrabold text-xs cursor-pointer transition-all inline-flex items-center gap-2"
          >
            <Sparkles className="w-4 h-4" />
            <span>Generate Study Plan</span>
          </button>
        </div>
      ) : (
        <div className="space-y-4">
          {history.map((sched) => {
            const completedCount = sched.days.filter((d) => d.completed || d.completion_percentage >= 100).length;
            const percent = sched.total_days > 0 ? Math.round((completedCount / sched.total_days) * 100) : 0;
            const dateStr = sched.generated_date
              ? new Date(sched.generated_date).toLocaleDateString(undefined, {
                  month: 'short',
                  day: 'numeric',
                  year: 'numeric',
                })
              : 'Unknown Date';

            return (
              <div
                key={sched.schedule_id}
                onClick={() => navigate(`/parent/schedule/${effectiveChildId}`)}
                className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 transition-all hover:border-slate-700 hover:bg-slate-900/80 cursor-pointer shadow-xl flex flex-col sm:flex-row sm:items-center justify-between gap-4"
              >
                <div className="space-y-2">
                  <div className="flex items-center gap-2.5">
                    <span className="text-xs font-bold text-white uppercase tracking-wider">
                      {sched.exam_type.replace('_', ' ')}
                    </span>
                    {renderStatusBadge(sched.status)}
                    <span className="text-[11px] text-slate-400">• Generated {dateStr}</span>
                  </div>

                  <div className="text-xs font-bold text-slate-300 truncate max-w-md">
                    Schedule ID: {sched.schedule_id}
                  </div>

                  <div className="flex items-center gap-4 text-xs text-slate-400">
                    <span className="flex items-center gap-1">
                      <Calendar className="w-3.5 h-3.5 text-sky-400" />
                      Target: {sched.exam_date} ({sched.total_days} Days)
                    </span>
                    <span className="flex items-center gap-1">
                      <Clock className="w-3.5 h-3.5 text-indigo-400" />
                      {sched.daily_study_hours}h/day
                    </span>
                  </div>
                </div>

                <div className="flex items-center gap-4 flex-shrink-0 self-end sm:self-center">
                  <div className="text-right">
                    <div className="text-base font-extrabold text-white">{percent}%</div>
                    <div className="text-[10px] text-slate-400">{completedCount} of {sched.total_days} Days</div>
                  </div>
                  <ChevronRight className="w-5 h-5 text-slate-600 group-hover:text-white transition-colors" />
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
};

export default ScheduleHistoryPage;
