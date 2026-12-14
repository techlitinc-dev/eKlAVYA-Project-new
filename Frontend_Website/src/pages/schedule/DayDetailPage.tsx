import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import {
  ArrowLeft,
  Calendar,
  Clock,
  CheckCircle2,
  BookOpen,
  Award,
  Layers,
  FileText,
  AlertCircle,
  Check,
} from 'lucide-react';
import { Schedule, ScheduleDay, PriorityLevel } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';
import { DayCompletionModal } from '../../components/schedule/DayCompletionModal';
import { StudyMaterialsPanel } from '../../components/schedule/study-materials/StudyMaterialsPanel';

export const DayDetailPage: React.FC = () => {
  const { scheduleId, dayNumber } = useParams<{ scheduleId: string; dayNumber: string }>();
  const navigate = useNavigate();

  const [schedule, setSchedule] = useState<Schedule | null>(null);
  const [day, setDay] = useState<ScheduleDay | null>(null);
  const [loading, setLoading] = useState<boolean>(true);
  const [error, setError] = useState<string | null>(null);
  const [showCompletionModal, setShowCompletionModal] = useState<boolean>(false);

  // Check if current user is parent or student
  const [isParent, setIsParent] = useState<boolean>(false);

  useEffect(() => {
    const role = localStorage.getItem('eklavya_role') || 'child';
    setIsParent(role === 'parent');

    async function fetchDay() {
      if (!scheduleId) return;
      setLoading(true);
      setError(null);
      try {
        const sched = await scheduleApi.getScheduleById(scheduleId);
        setSchedule(sched);
        const dayNum = Number(dayNumber) || 1;
        const targetDay = sched.days.find((d) => d.day_number === dayNum) || sched.days[0];
        setDay(targetDay || null);
      } catch (err: any) {
        setError(err?.message || 'Failed to load day details.');
      } finally {
        setLoading(false);
      }
    }

    fetchDay();
  }, [scheduleId, dayNumber]);

  if (loading) {
    return (
      <div className="flex flex-col items-center justify-center min-h-[60vh] space-y-4">
        <div className="w-10 h-10 border-4 border-sky-500/20 border-t-sky-500 rounded-full animate-spin" />
        <p className="text-sm font-bold text-slate-400">Loading day topics and resources...</p>
      </div>
    );
  }

  if (error || !day || !schedule) {
    return (
      <div className="max-w-xl mx-auto rounded-3xl border border-rose-500/30 bg-rose-500/10 p-8 text-center space-y-4">
        <AlertCircle className="w-10 h-10 text-rose-400 mx-auto" />
        <h3 className="text-lg font-bold text-white">Day Details Unavailable</h3>
        <p className="text-xs text-rose-300">{error || 'Schedule day could not be loaded.'}</p>
        <button
          onClick={() => navigate(-1)}
          className="px-4 py-2 rounded-xl bg-slate-900 hover:bg-slate-800 text-white font-bold text-xs cursor-pointer border border-slate-700"
        >
          Return to Schedule
        </button>
      </div>
    );
  }

  const isRevision = schedule.revision_days.includes(day.day_number);
  const isPractice = schedule.practice_test_days.includes(day.day_number);
  const isBuffer = schedule.buffer_days.includes(day.day_number);

  let dayType = 'Study Day';
  let dayTypeBadge = 'bg-sky-500/20 text-sky-300 border-sky-500/30';
  if (isRevision) {
    dayType = 'Revision Day';
    dayTypeBadge = 'bg-indigo-500/20 text-indigo-300 border-indigo-500/30';
  } else if (isPractice) {
    dayType = 'Practice Test Day';
    dayTypeBadge = 'bg-emerald-500/20 text-emerald-300 border-emerald-500/30';
  } else if (isBuffer) {
    dayType = 'Buffer Day';
    dayTypeBadge = 'bg-amber-500/20 text-amber-300 border-amber-500/30';
  }

  const isDone = day.completed || day.completion_percentage >= 100;

  const renderPriorityBadge = (priority: PriorityLevel) => {
    switch (priority) {
      case 'critical':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase bg-rose-500/20 text-rose-300 border border-rose-500/30">Critical</span>;
      case 'high':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase bg-amber-500/20 text-amber-300 border border-amber-500/30">High</span>;
      case 'medium':
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase bg-sky-500/20 text-sky-300 border border-sky-500/30">Medium</span>;
      default:
        return <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase bg-slate-800 text-slate-400">Low</span>;
    }
  };

  return (
    <div className="max-w-4xl mx-auto space-y-8 pb-12">
      {/* Top Header */}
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
              <span className={`px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider border ${dayTypeBadge}`}>
                {dayType}
              </span>
              <span className="text-xs text-slate-400">{schedule.exam_type.replace('_', ' ')} Plan</span>
            </div>
            <h1 className="text-2xl font-extrabold text-white">Day {day.day_number} Assignment</h1>
          </div>
        </div>

        {/* Action Button: Student vs Parent */}
        <div>
          {!isParent ? (
            <button
              onClick={() => setShowCompletionModal(true)}
              className={`px-5 py-2.5 rounded-xl text-xs font-extrabold cursor-pointer transition-all flex items-center gap-2 shadow-lg ${
                isDone
                  ? 'bg-emerald-500/20 text-emerald-300 border border-emerald-500/30 hover:bg-emerald-500/30'
                  : 'bg-emerald-500 hover:bg-emerald-400 text-slate-950 shadow-emerald-500/20'
              }`}
            >
              <Check className="w-4 h-4" />
              <span>{isDone ? 'Update Completion Status' : 'Mark Day Complete'}</span>
            </button>
          ) : (
            <div className="px-3 py-1.5 rounded-xl border border-slate-800 bg-slate-900/60 text-[11px] text-slate-400">
              Read-Only • Progress is tracked by child
            </div>
          )}
        </div>
      </div>

      {/* Overview Stat Strip */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
        <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60">
          <div className="text-[10px] font-bold text-slate-400 uppercase tracking-wider mb-1 flex items-center gap-1.5">
            <Calendar className="w-3.5 h-3.5 text-sky-400" />
            <span>Target Date</span>
          </div>
          <div className="text-sm font-extrabold text-white">{day.schedule_date || 'Day ' + day.day_number}</div>
        </div>

        <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60">
          <div className="text-[10px] font-bold text-slate-400 uppercase tracking-wider mb-1 flex items-center gap-1.5">
            <Clock className="w-3.5 h-3.5 text-indigo-400" />
            <span>Target Hours</span>
          </div>
          <div className="text-sm font-extrabold text-white">{day.total_hours} Hours</div>
        </div>

        <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60">
          <div className="text-[10px] font-bold text-slate-400 uppercase tracking-wider mb-1 flex items-center gap-1.5">
            <Layers className="w-3.5 h-3.5 text-amber-400" />
            <span>Topics Count</span>
          </div>
          <div className="text-sm font-extrabold text-white">{day.topics.length} Micro-Topics</div>
        </div>

        <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60">
          <div className="text-[10px] font-bold text-slate-400 uppercase tracking-wider mb-1 flex items-center gap-1.5">
            <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400" />
            <span>Status</span>
          </div>
          <div className="text-sm font-extrabold text-white">
            {isDone ? (
              <span className="text-emerald-400">Completed ({day.completion_percentage}%)</span>
            ) : (
              <span className="text-slate-400">Pending</span>
            )}
          </div>
        </div>
      </div>

      {/* Topics Breakdown */}
      <div className="space-y-4">
        <div className="flex items-center justify-between">
          <h2 className="text-lg font-extrabold text-white flex items-center gap-2">
            <BookOpen className="w-5 h-5 text-sky-400" />
            Topics to Master Today ({day.topics.length})
          </h2>
        </div>

        <div className="space-y-4">
          {day.topics.map((t, idx) => (
            <div
              key={idx}
              className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4 transition-all hover:border-slate-700 shadow-xl"
            >
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <div className="flex items-center gap-2 mb-1.5">
                    <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-slate-800 text-slate-300">
                      {t.subject}
                    </span>
                    {renderPriorityBadge(t.priority)}
                  </div>
                  <h3 className="text-base font-extrabold text-white">{t.topic}</h3>
                </div>

                <div className="flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-slate-950 border border-slate-800 text-xs font-bold text-white">
                  <Clock className="w-3.5 h-3.5 text-sky-400" />
                  <span>{t.estimated_hours}h estimated</span>
                </div>
              </div>

              {/* Subtopics */}
              {t.subtopics && t.subtopics.length > 0 && (
                <div>
                  <div className="text-xs font-bold text-slate-400 mb-2 flex items-center gap-1.5">
                    <Layers className="w-3.5 h-3.5 text-indigo-400" />
                    <span>Key Subtopics & Concepts:</span>
                  </div>
                  <div className="flex flex-wrap gap-1.5">
                    {t.subtopics.map((sub, sIdx) => (
                      <span
                        key={sIdx}
                        className="px-2.5 py-1 rounded-lg text-xs font-medium bg-slate-950 border border-slate-800 text-slate-300"
                      >
                        {sub}
                      </span>
                    ))}
                  </div>
                </div>
              )}

              {/* Resources & Goals */}
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4 pt-2">
                <div className="p-3.5 rounded-2xl bg-slate-950/60 border border-slate-800/80">
                  <div className="text-xs font-bold text-slate-300 mb-2 flex items-center gap-1.5">
                    <FileText className="w-3.5 h-3.5 text-emerald-400" />
                    <span>Recommended Resources</span>
                  </div>
                  <StudyMaterialsPanel
                    examType={schedule.exam_type}
                    subject={t.subject}
                    topic={t.topic}
                    subtopics={t.subtopics || []}
                    studentId={schedule.student_id}
                    isParent={isParent}
                  />
                </div>

                {t.goals && t.goals.length > 0 && (
                  <div className="p-3.5 rounded-2xl bg-slate-950/60 border border-slate-800/80">
                    <div className="text-xs font-bold text-slate-300 mb-1.5 flex items-center gap-1.5">
                      <Award className="w-3.5 h-3.5 text-amber-400" />
                      <span>Learning Goals</span>
                    </div>
                    <ul className="space-y-1 text-xs text-slate-400">
                      {t.goals.map((g, gIdx) => (
                        <li key={gIdx} className="truncate">• {g}</li>
                      ))}
                    </ul>
                  </div>
                )}
              </div>
            </div>
          ))}
        </div>
      </div>

      {/* Milestones */}
      {day.milestones && day.milestones.length > 0 && (
        <div className="rounded-3xl border border-indigo-500/20 bg-indigo-950/20 p-6 space-y-3">
          <div className="text-sm font-extrabold text-white flex items-center gap-2">
            <Award className="w-4 h-4 text-indigo-400" />
            <span>Day {day.day_number} Milestones</span>
          </div>
          <ul className="space-y-1.5 text-xs text-slate-300">
            {day.milestones.map((m, mIdx) => (
              <li key={mIdx} className="flex items-start gap-2">
                <CheckCircle2 className="w-3.5 h-3.5 text-indigo-400 flex-shrink-0 mt-0.5" />
                <span>{m}</span>
              </li>
            ))}
          </ul>
        </div>
      )}

      {/* Completion Modal */}
      <DayCompletionModal
        scheduleId={schedule.schedule_id}
        day={day}
        isOpen={showCompletionModal}
        onClose={() => setShowCompletionModal(false)}
        onSuccess={(updated) => setDay(updated)}
      />
    </div>
  );
};

export default DayDetailPage;
