import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  Calendar,
  Sparkles,
  ArrowLeft,
  CheckCircle2,
  AlertCircle,
  Clock,
  BookOpen,
} from 'lucide-react';
import { Schedule, ProgressSummary, DayFilterType, TodayTaskItem } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';
import { useAuth } from '../../context/AuthContext';
import { ScheduleProgressHeader } from '../../components/schedule/ScheduleProgressHeader';
import { WeekStripView } from '../../components/schedule/WeekStripView';
import { DayFilterBar } from '../../components/schedule/DayFilterBar';
import { ScheduleCard } from '../../components/glass/ScheduleCard';

export const ChildSchedulePage: React.FC = () => {
  const navigate = useNavigate();
  const { session, loading: authLoading } = useAuth();
  // Identity comes only from the hydrated student session — never a demo child.
  const studentId = session?.studentId || session?.student_id || session?.child_id || '';

  const [schedule, setSchedule] = useState<Schedule | null>(null);
  const [summary, setSummary] = useState<ProgressSummary | null>(null);
  const [todayTasks, setTodayTasks] = useState<TodayTaskItem[]>([]);
  const [loading, setLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);

  const [selectedFilter, setSelectedFilter] = useState<DayFilterType>('all');
  const [selectedDayNumber, setSelectedDayNumber] = useState<number>(1);

  const loadScheduleData = async () => {
    setLoading(true);
    setError(null);
    try {
      const active = await scheduleApi.getActiveSchedule(studentId);
      setSchedule(active);
      if (active) {
        // Summary fetch
        try {
          const sum = await scheduleApi.getProgressSummary(active.schedule_id);
          setSummary(sum);
        } catch {}

        // Non-blocking today enrichment
        try {
          const tasks = await scheduleApi.getTodayTasks(active.schedule_id);
          setTodayTasks(tasks);
        } catch {}
      }
    } catch (err: any) {
      setError(err?.message || 'Failed to load study schedule.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    if (authLoading) return;
    if (!studentId) {
      setSchedule(null);
      setLoading(false);
      return;
    }
    loadScheduleData();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [studentId, authLoading]);

  if (loading) {
    return (
      <div className="flex flex-col items-center justify-center min-h-[60vh] space-y-4">
        <div className="w-10 h-10 border-4 border-sky-500/20 border-t-sky-500 rounded-full animate-spin" />
        <p className="text-sm font-bold text-slate-400">Loading your personalized study schedule...</p>
      </div>
    );
  }

  if (error) {
    return (
      <div className="max-w-2xl mx-auto rounded-3xl border border-rose-500/30 bg-rose-500/10 p-8 text-center space-y-4">
        <AlertCircle className="w-10 h-10 text-rose-400 mx-auto" />
        <h3 className="text-lg font-bold text-white">Failed to Load Schedule</h3>
        <p className="text-xs text-rose-300">{error}</p>
        <button
          onClick={loadScheduleData}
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
          <h2 className="text-xl font-extrabold text-white">No Active Schedule</h2>
          <p className="text-xs text-slate-400 max-w-sm mx-auto">
            No active schedule — your parent can generate one from your latest diagnostic analysis.
          </p>
        </div>
      </div>
    );
  }

  const completedDaysCount = schedule.days.filter((d) => d.completed || d.completion_percentage >= 100).length;

  // Identify today's day or first incomplete day
  const todayStr = new Date().toISOString().split('T')[0];
  const todayDay = schedule.days.find((d) => d.schedule_date === todayStr) ||
    schedule.days.find((d) => !d.completed && d.completion_percentage < 100) ||
    schedule.days[0];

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
      {/* Top Header */}
      <div className="flex items-center justify-between gap-4">
        <div className="flex items-center gap-3">
          <button
            onClick={() => navigate('/student/dashboard')}
            className="p-2 rounded-xl border border-slate-800 bg-slate-900/60 text-slate-400 hover:text-white transition-colors cursor-pointer"
          >
            <ArrowLeft className="w-5 h-5" />
          </button>
          <div>
            <div className="flex items-center gap-2">
              <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-sky-500/10 text-sky-400 border border-sky-500/20">
                Study Plan
              </span>
              <span className="text-xs text-slate-400">Student Portal</span>
            </div>
            <h1 className="text-2xl font-extrabold text-white">My Daily Schedule</h1>
          </div>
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

      {/* Today Highlight Card */}
      {todayDay && (
        <div className="rounded-3xl border border-sky-500/30 bg-gradient-to-r from-sky-950/40 to-slate-900/60 p-6 shadow-xl relative overflow-hidden">
          <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2 mb-1.5">
                <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-sky-500 text-slate-950">
                  {todayDay.schedule_date === todayStr ? 'Today' : 'Up Next'}
                </span>
                <span className="text-xs font-bold text-sky-300">
                  Day {todayDay.day_number} • {todayDay.schedule_date}
                </span>
              </div>
              <h3 className="text-lg font-black text-white">
                {todayDay.topics.map((t) => t.topic).join(', ')}
              </h3>
              <p className="text-xs text-slate-400 mt-1">
                Estimated study bandwidth: {todayDay.total_hours} hours • {todayDay.topics.length} core topics
              </p>
            </div>

            <button
              onClick={() => navigate(`/schedule/day/${schedule.schedule_id}/${todayDay.day_number}`)}
              className="px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-extrabold text-xs cursor-pointer transition-all flex items-center gap-2 shadow-lg shadow-sky-500/20"
            >
              <span>Open Day {todayDay.day_number} Details</span>
              <ArrowLeft className="w-3.5 h-3.5 rotate-180" />
            </button>
          </div>

          {/* Enriched Today Topics if available */}
          {todayTasks.length > 0 && (
            <div className="mt-4 pt-4 border-t border-slate-800/80 grid grid-cols-1 sm:grid-cols-2 gap-2">
              {todayTasks.map((task, idx) => (
                <div key={idx} className="flex items-center gap-2 text-xs text-slate-300">
                  <CheckCircle2 className="w-3.5 h-3.5 text-sky-400 flex-shrink-0" />
                  <span className="truncate">
                    <strong>{task.topic}</strong> ({task.subject}) — {task.estimated_hours}h
                  </span>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Week Strip Navigation */}
      <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-4 space-y-3">
        <div className="flex items-center justify-between text-xs text-slate-400 px-1">
          <span className="font-bold text-white">Week Pager</span>
          <span>Tap to open a day</span>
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
    </div>
  );
};

export default ChildSchedulePage;
