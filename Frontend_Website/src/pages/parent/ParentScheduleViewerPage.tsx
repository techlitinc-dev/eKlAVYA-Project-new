import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import {
  Calendar,
  History,
  Sparkles,
  ArrowLeft,
  PlusCircle,
  AlertCircle,
  RefreshCw,
  ChevronRight,
} from 'lucide-react';
import { Schedule, ProgressSummary, DayFilterType } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';
import { useAuth } from '../../context/AuthContext';
import { ScheduleProgressHeader } from '../../components/schedule/ScheduleProgressHeader';
import { WeekStripView } from '../../components/schedule/WeekStripView';
import { DayFilterBar } from '../../components/schedule/DayFilterBar';
import { RegenerateModal } from '../../components/schedule/RegenerateModal';
import { ScheduleCard } from '../../components/glass/ScheduleCard';

export const ParentScheduleViewerPage: React.FC = () => {
  const { childId } = useParams<{ childId: string }>();
  const navigate = useNavigate();
  const { session } = useAuth();
  // Fall back to the logged-in parent's own child — never to the demo child,
  // which the backend correctly rejects with 403 for other families.
  const effectiveChildId = childId || session?.child_id || session?.studentId || '';

  const [schedule, setSchedule] = useState<Schedule | null>(null);
  const [summary, setSummary] = useState<ProgressSummary | null>(null);
  const [loading, setLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);

  const [selectedFilter, setSelectedFilter] = useState<DayFilterType>('all');
  const [selectedDayNumber, setSelectedDayNumber] = useState<number>(1);
  const [showRegenerateModal, setShowRegenerateModal] = useState<boolean>(false);

  const loadActiveSchedule = async () => {
    setLoading(true);
    setError(null);
    try {
      const active = await scheduleApi.getActiveSchedule(effectiveChildId);
      setSchedule(active);
      if (active) {
        try {
          const sum = await scheduleApi.getProgressSummary(active.schedule_id);
          setSummary(sum);
        } catch {
          // Fallback to schedule local derivation
        }
      }
    } catch (err: any) {
      setError(err?.message || 'Failed to load active study schedule.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (!effectiveChildId) {
      setLoading(false);
      return;
    }
    loadActiveSchedule();
  }, [effectiveChildId]);

  if (!effectiveChildId) {
    return (
      <div className="max-w-xl mx-auto rounded-3xl border border-slate-800 bg-slate-900/60 p-10 text-center space-y-4">
        <Calendar className="w-10 h-10 text-slate-400 mx-auto" />
        <h2 className="text-xl font-extrabold text-white">No Child Linked</h2>
        <p className="text-xs text-slate-400 max-w-sm mx-auto">
          Link a child from the Parent Dashboard to view their study schedule.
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
        <p className="text-sm font-bold text-slate-400">Loading study schedule...</p>
      </div>
    );
  }

  if (error) {
    return (
      <div className="max-w-2xl mx-auto rounded-3xl border border-rose-500/30 bg-rose-500/10 p-8 text-center space-y-4">
        <AlertCircle className="w-10 h-10 text-rose-400 mx-auto" />
        <h3 className="text-lg font-bold text-white">Error Loading Schedule</h3>
        <p className="text-xs text-rose-300">{error}</p>
        <button
          onClick={loadActiveSchedule}
          className="px-4 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 text-white font-bold text-xs cursor-pointer border border-slate-700"
        >
          Retry
        </button>
      </div>
    );
  }

  if (!schedule) {
    return (
      <div className="max-w-xl mx-auto rounded-3xl border border-slate-800 bg-slate-900/60 p-10 text-center space-y-5">
        <div className="w-16 h-16 rounded-3xl bg-slate-800/60 border border-slate-700 flex items-center justify-center mx-auto text-slate-400">
          <Calendar className="w-8 h-8" />
        </div>
        <div className="space-y-1">
          <h2 className="text-xl font-extrabold text-white">No Active Schedule Found</h2>
          <p className="text-xs text-slate-400 max-w-sm mx-auto">
            You have not generated an active study schedule for this student yet. Generate one from their diagnostic evaluation.
          </p>
        </div>
        <div className="flex items-center justify-center gap-3 pt-2">
          <button
            onClick={() => navigate(`/parent/schedule/generate/${effectiveChildId}`)}
            className="px-6 py-3 rounded-2xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-extrabold text-xs cursor-pointer transition-all flex items-center gap-2 shadow-lg shadow-sky-500/20"
          >
            <Sparkles className="w-4 h-4" />
            Generate Study Plan Now
          </button>
        </div>
      </div>
    );
  }

  const completedDaysCount = schedule.days.filter((d) => d.completed || d.completion_percentage >= 100).length;

  // Filter Days
  const filteredDays = schedule.days.filter((d) => {
    if (selectedFilter === 'revision') return schedule.revision_days.includes(d.day_number);
    if (selectedFilter === 'practice') return schedule.practice_test_days.includes(d.day_number);
    if (selectedFilter === 'buffer') return schedule.buffer_days.includes(d.day_number);
    return true;
  });

  const counts = {
    all: schedule.days.length,
    revision: schedule.revision_days.length,
    practice: schedule.practice_test_days.length,
    buffer: schedule.buffer_days.length,
  };

  return (
    <div className="space-y-6 max-w-5xl mx-auto pb-12">
      {/* Top Header & Actions Bar */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div className="flex items-center gap-3">
          <button
            onClick={() => navigate('/parent/dashboard')}
            className="p-2 rounded-xl border border-slate-800 bg-slate-900/60 text-slate-400 hover:text-white transition-colors cursor-pointer"
          >
            <ArrowLeft className="w-5 h-5" />
          </button>
          <div>
            <div className="flex items-center gap-2">
              <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-emerald-500/10 text-emerald-400 border border-emerald-500/20">
                Active Plan
              </span>
              <span className="text-xs text-slate-400">Parent Monitoring</span>
            </div>
            <h1 className="text-2xl font-extrabold text-white">Student Study Plan</h1>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <button
            onClick={() => navigate(`/parent/schedule/${effectiveChildId}/history`)}
            className="px-3.5 py-2 rounded-xl border border-slate-800 bg-slate-900 text-slate-300 hover:text-white text-xs font-bold cursor-pointer transition-colors flex items-center gap-1.5"
          >
            <History className="w-4 h-4" />
            <span>History</span>
          </button>

          <button
            onClick={() => setShowRegenerateModal(true)}
            className="px-3.5 py-2 rounded-xl border border-indigo-500/30 bg-indigo-500/10 text-indigo-300 hover:bg-indigo-500/20 text-xs font-bold cursor-pointer transition-colors flex items-center gap-1.5"
          >
            <RefreshCw className="w-4 h-4" />
            <span>Regenerate</span>
          </button>

          <button
            onClick={() => navigate(`/parent/schedule/generate/${effectiveChildId}`)}
            className="px-3.5 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-xs font-extrabold cursor-pointer transition-all flex items-center gap-1.5"
          >
            <PlusCircle className="w-4 h-4" />
            <span>New Plan</span>
          </button>
        </div>
      </div>

      {/* Progress Ring & KPI Header */}
      <ScheduleProgressHeader
        summary={summary}
        totalDays={schedule.total_days}
        completedDays={completedDaysCount}
        examDate={schedule.exam_date}
        examType={schedule.exam_type}
      />

      {/* Week Strip Navigation */}
      <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-4 space-y-3">
        <div className="flex items-center justify-between text-xs text-slate-400 px-1">
          <span className="font-bold text-white">Weekly Calendar Timeline</span>
          <span>Click a day to view assignments</span>
        </div>
        <WeekStripView
          days={schedule.days}
          selectedDayNumber={selectedDayNumber}
          onSelectDay={(dayNum) => {
            setSelectedDayNumber(dayNum);
            navigate(`/schedule/day/${schedule.schedule_id}/${dayNum}`);
          }}
          revisionDays={schedule.revision_days}
          practiceTestDays={schedule.practice_test_days}
          bufferDays={schedule.buffer_days}
        />
      </div>

      {/* Day Filter Bar */}
      <div className="flex items-center justify-between gap-4">
        <DayFilterBar
          activeFilter={selectedFilter}
          onChangeFilter={setSelectedFilter}
          counts={counts}
        />
        <div className="text-xs text-slate-400 hidden sm:block">
          Showing {filteredDays.length} of {schedule.days.length} Days
        </div>
      </div>

      {/* Day Cards Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
        {filteredDays.map((day) => {
          const isRev = schedule.revision_days.includes(day.day_number);
          const isPrac = schedule.practice_test_days.includes(day.day_number);
          const isBuf = schedule.buffer_days.includes(day.day_number);

          let st = 'active';
          if (isRev) st = 'in_progress';
          if (isPrac) st = 'pending';
          if (isBuf) st = 'completed';

          return (
            <div
              key={day.day_number}
              onClick={() => navigate(`/schedule/day/${schedule.schedule_id}/${day.day_number}`)}
              className="cursor-pointer group"
            >
              <ScheduleCard
                dayNumber={day.day_number}
                date={day.schedule_date}
                topics={day.topics.map((t) => ({
                  name: t.topic,
                  allocatedHours: t.estimated_hours,
                  isCompleted: day.completed,
                  priority: t.priority,
                }))}
                completedHours={day.completed ? day.total_hours : 0}
                totalHours={day.total_hours}
                progress={day.completion_percentage}
                status={st as any}
              />
            </div>
          );
        })}
      </div>

      {/* Regenerate Modal */}
      <RegenerateModal
        schedule={schedule}
        isOpen={showRegenerateModal}
        onClose={() => setShowRegenerateModal(false)}
        onSuccess={(updated) => {
          setSchedule(updated);
          loadActiveSchedule();
        }}
      />
    </div>
  );
};

export default ParentScheduleViewerPage;
