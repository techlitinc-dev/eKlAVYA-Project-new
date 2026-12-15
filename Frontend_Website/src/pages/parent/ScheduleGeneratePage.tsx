import React, { useState, useEffect } from 'react';
import { useParams, useNavigate, useSearchParams } from 'react-router-dom';
import {
  Calendar,
  Clock,
  Sparkles,
  AlertTriangle,
  ArrowLeft,
  CheckCircle2,
  AlertCircle,
  RefreshCw,
  Info,
} from 'lucide-react';
import { ExamType, ScheduleRequest, Schedule } from '../../types/schedule';
import { scheduleApi } from '../../services/scheduleApi';
import { API_BASE_URL, getActiveToken } from '../../lib/api';
import { useAuth } from '../../context/AuthContext';

export const ScheduleGeneratePage: React.FC = () => {
  const { childId } = useParams<{ childId: string }>();
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const { session } = useAuth();

  // Fall back to the logged-in parent's own child — never the demo child
  // (ownership-checked endpoints 403 for other families).
  const effectiveChildId = childId || session?.child_id || session?.studentId || '';
  const initialAnalyticsId = searchParams.get('analyticsId') || '';

  // Form State
  const [analyticsList, setAnalyticsList] = useState<any[]>([]);
  const [selectedAnalyticsId, setSelectedAnalyticsId] = useState<string>(initialAnalyticsId);
  const [examType, setExamType] = useState<ExamType>('JEE_MAIN');
  const [derivedFromCombo, setDerivedFromCombo] = useState<boolean>(false);
  const [examDate, setExamDate] = useState<string>(() => {
    const d = new Date();
    d.setDate(d.getDate() + 120);
    return d.toISOString().split('T')[0];
  });
  const [studyHours, setStudyHours] = useState<number>(4.0);

  // Controller / Lifecycle States
  const [loadingPrefetch, setLoadingPrefetch] = useState(true);
  const [prefetchError, setPrefetchError] = useState<string | null>(null);
  const [isGenerating, setIsGenerating] = useState(false);
  const [generationError, setGenerationError] = useState<string | null>(null);
  const [isBackendUnavailable, setIsBackendUnavailable] = useState(false);

  // Duplicate Avoidance Pre-check State
  const [existingSchedule, setExistingSchedule] = useState<Schedule | null>(null);
  const [showExistingDialog, setShowExistingDialog] = useState(false);

  // 1. Prefetch Analytics History & Check Existing Active Schedule
  useEffect(() => {
    let isMounted = true;

    async function loadData() {
      setLoadingPrefetch(true);
      setPrefetchError(null);

      try {
        const token = getActiveToken();
        const headers: Record<string, string> = { 'Content-Type': 'application/json' };
        if (token) headers.Authorization = `Bearer ${token}`;

        // Fetch diagnostic assessments history
        const anaRes = await fetch(
          `${API_BASE_URL}/api/analytics/student/${encodeURIComponent(effectiveChildId)}?limit=10`,
          { headers }
        );
        if (anaRes.ok) {
          const data = await anaRes.json();
          if (isMounted && Array.isArray(data)) {
            setAnalyticsList(data);
            if (data.length > 0 && !selectedAnalyticsId) {
              const first = data[0];
              setSelectedAnalyticsId(first.analytics_id || '');
              const rawExam = first.overview?.exam_type || first.exam_type || 'JEE_MAIN';
              if (rawExam === 'JEE_COMBO') {
                setExamType('JEE_MAIN');
                setDerivedFromCombo(true);
              } else if (['JEE_MAIN', 'JEE_ADVANCED', 'NEET'].includes(rawExam)) {
                setExamType(rawExam as ExamType);
                setDerivedFromCombo(false);
              }
            }
          }
        }

        // Check for existing active schedule
        const active = await scheduleApi.getActiveSchedule(effectiveChildId);
        if (isMounted && active) {
          setExistingSchedule(active);
        }
      } catch (err: any) {
        if (isMounted) {
          setPrefetchError(err?.message || 'Failed to load student diagnostic history');
        }
      } finally {
        if (isMounted) {
          setLoadingPrefetch(false);
        }
      }
    }

    if (effectiveChildId) {
      loadData();
    } else {
      setLoadingPrefetch(false);
    }

    return () => {
      isMounted = false;
    };
  }, [effectiveChildId]);

  const handleSelectAnalytics = (report: any) => {
    setSelectedAnalyticsId(report.analytics_id);
    const rawExam = report.overview?.exam_type || report.exam_type || 'JEE_MAIN';
    if (rawExam === 'JEE_COMBO') {
      setExamType('JEE_MAIN');
      setDerivedFromCombo(true);
    } else if (['JEE_MAIN', 'JEE_ADVANCED', 'NEET'].includes(rawExam)) {
      setExamType(rawExam as ExamType);
      setDerivedFromCombo(false);
    }
  };

  const handleTriggerGenerate = async (bypassExisting: boolean = false) => {
    if (!bypassExisting && existingSchedule) {
      setShowExistingDialog(true);
      return;
    }

    if (!selectedAnalyticsId) {
      setGenerationError('Please select a diagnostic baseline report to seed the study plan.');
      return;
    }

    const todayStr = new Date().toISOString().split('T')[0];
    if (examDate <= todayStr) {
      setGenerationError('Target exam date must be in the future.');
      return;
    }

    if (studyHours < 2.0 || studyHours > 8.0) {
      setGenerationError('Daily study bandwidth must be between 2.0 and 8.0 hours.');
      return;
    }

    setIsGenerating(true);
    setGenerationError(null);
    setIsBackendUnavailable(false);
    setShowExistingDialog(false);

    const payload: ScheduleRequest = {
      student_id: effectiveChildId,
      analytics_id: selectedAnalyticsId,
      exam_type: examType,
      exam_date: examDate,
      daily_study_hours: Number(studyHours),
      preferences: null,
    };

    try {
      const schedule = await scheduleApi.generateSchedule(payload);
      if (schedule && schedule.schedule_id) {
        navigate(`/parent/schedule/${effectiveChildId}`);
      }
    } catch (err: any) {
      const msg = err?.message || 'Failed to generate study schedule.';
      setGenerationError(msg);
      if (err?.status === 404 || msg.includes('Analytics not found') || msg.includes('Student not found') || msg.includes('collection')) {
        setIsBackendUnavailable(true);
      }
    } finally {
      setIsGenerating(false);
    }
  };

  const weeklyHours = (studyHours * 7).toFixed(1);

  if (loadingPrefetch) {
    return (
      <div className="flex flex-col items-center justify-center min-h-[60vh] space-y-4">
        <div className="w-10 h-10 border-4 border-sky-500/20 border-t-sky-500 rounded-full animate-spin" />
        <p className="text-sm font-bold text-slate-400">Loading student diagnostic baseline...</p>
      </div>
    );
  }

  if (!effectiveChildId) {
    return (
      <div className="max-w-xl mx-auto rounded-3xl border border-slate-800 bg-slate-900/60 p-10 text-center space-y-4">
        <Calendar className="w-10 h-10 text-slate-400 mx-auto" />
        <h2 className="text-xl font-extrabold text-white">No Child Linked</h2>
        <p className="text-xs text-slate-400 max-w-sm mx-auto">
          Link a child from the Parent Dashboard before generating a study schedule.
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

  return (
    <div className="max-w-4xl mx-auto space-y-8 pb-12">
      {/* Top Header */}
      <div className="flex items-center gap-4">
        <button
          onClick={() => navigate(-1)}
          className="p-2 rounded-xl border border-slate-800 bg-slate-900/60 text-slate-400 hover:text-white transition-colors cursor-pointer"
        >
          <ArrowLeft className="w-5 h-5" />
        </button>
        <div>
          <div className="flex items-center gap-2">
            <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-sky-500/10 text-sky-400 border border-sky-500/20">
              AI Planner
            </span>
            <span className="text-xs text-slate-400">Parent Planning Portal</span>
          </div>
          <h1 className="text-2xl font-extrabold text-white">Generate Personalized Study Plan</h1>
        </div>
      </div>

      {/* Backend Unavailable Notice */}
      {isBackendUnavailable && (
        <div className="rounded-3xl border border-amber-500/30 bg-amber-950/20 p-6 space-y-4">
          <div className="flex items-start gap-3">
            <AlertTriangle className="w-6 h-6 text-amber-400 flex-shrink-0 mt-0.5" />
            <div>
              <h3 className="text-lg font-bold text-white">Schedule Temporarily Unavailable</h3>
              <p className="text-xs text-slate-300 mt-1 leading-relaxed">
                {generationError || 'The study schedule could not be created because the scheduling service is temporarily unavailable. Please try again.'}
              </p>
            </div>
          </div>
          <div className="flex justify-end gap-3 pt-2">
            <button
              onClick={() => handleTriggerGenerate(true)}
              className="px-4 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-bold text-xs cursor-pointer transition-all flex items-center gap-2"
            >
              <RefreshCw className="w-3.5 h-3.5" />
              Retry Generation
            </button>
          </div>
        </div>
      )}

      {/* Generating Indeterminate Progress Overlay */}
      {isGenerating && (
        <div className="rounded-3xl border border-sky-500/30 bg-slate-900/90 backdrop-blur-xl p-10 text-center space-y-6 shadow-2xl">
          <div className="relative w-20 h-20 mx-auto">
            <div className="w-full h-full border-4 border-sky-500/20 border-t-sky-500 rounded-full animate-spin" />
            <div className="absolute inset-0 flex items-center justify-center">
              <Sparkles className="w-8 h-8 text-sky-400 animate-pulse" />
            </div>
          </div>
          <div className="space-y-2">
            <h2 className="text-xl font-extrabold text-white">
              Building your child's study plan...
            </h2>
            <p className="text-xs text-slate-400 max-w-md mx-auto leading-relaxed">
              This can take up to a minute as our AI calculates optimal topic pacing, subject weightages, and priority milestones.
            </p>
          </div>
          <div className="inline-flex items-center gap-2 px-3 py-1.5 rounded-full bg-slate-800 text-[11px] text-slate-300 font-semibold">
            <Clock className="w-3.5 h-3.5 text-sky-400" />
            <span>Targeting {examType.replace('_', ' ')} • {studyHours}h/day bandwidth</span>
          </div>
        </div>
      )}

      {!isGenerating && !isBackendUnavailable && (
        <div className="space-y-8">
          {/* Section 1: Baseline Assessment Picker */}
          <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
            <div className="flex items-center justify-between">
              <div>
                <h2 className="text-base font-extrabold text-white flex items-center gap-2">
                  <CheckCircle2 className="w-5 h-5 text-indigo-400" />
                  1. Select Diagnostic Baseline Report
                </h2>
                <p className="text-xs text-slate-400 mt-1">
                  Choose the diagnostic test report used by AI to detect subject weaknesses and topic priorities
                </p>
              </div>
            </div>

            {analyticsList.length === 0 ? (
              <div className="rounded-2xl border border-dashed border-slate-800 p-8 text-center space-y-3">
                <AlertCircle className="w-8 h-8 text-slate-500 mx-auto" />
                <div className="text-sm font-bold text-slate-300">No Diagnostic Test Reports Found</div>
                <p className="text-xs text-slate-500 max-w-md mx-auto">
                  Your student must complete a diagnostic test first so the AI can evaluate their knowledge level.
                </p>
                <button
                  onClick={() => navigate('/parent/schedule-test')}
                  className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold text-xs cursor-pointer transition-all"
                >
                  Schedule Diagnostic Test Now
                </button>
              </div>
            ) : (
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                {analyticsList.map((report) => {
                  const isSel = selectedAnalyticsId === report.analytics_id;
                  const score = report.overview?.percentage ?? report.percentage ?? 0;
                  const exType = report.overview?.exam_type ?? report.exam_type ?? 'JEE_MAIN';
                  const dateStr = report.generated_at
                    ? new Date(report.generated_at).toLocaleDateString(undefined, {
                        month: 'short',
                        day: 'numeric',
                        year: 'numeric',
                      })
                    : 'Recent Evaluation';

                  return (
                    <div
                      key={report.analytics_id}
                      onClick={() => handleSelectAnalytics(report)}
                      className={`p-4 rounded-2xl border transition-all cursor-pointer ${
                        isSel
                          ? 'border-sky-500 bg-sky-500/10 shadow-lg shadow-sky-500/10'
                          : 'border-slate-800 bg-slate-950/60 hover:border-slate-700'
                      }`}
                    >
                      <div className="flex items-center justify-between mb-2">
                        <span className="px-2 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wider bg-slate-800 text-slate-300">
                          {exType.replace('_', ' ')}
                        </span>
                        <span className="text-xs font-extrabold text-emerald-400">{Math.round(score)}% Score</span>
                      </div>
                      <div className="text-xs font-bold text-white truncate">{report.analytics_id}</div>
                      <div className="text-[10px] text-slate-400 mt-1">{dateStr}</div>
                    </div>
                  );
                })}
              </div>
            )}

            {derivedFromCombo && (
              <div className="rounded-xl border border-sky-500/20 bg-sky-500/10 p-3 text-xs text-sky-300 flex items-center gap-2">
                <Info className="w-4 h-4 text-sky-400 flex-shrink-0" />
                <span>
                  <strong>Derivation Notice:</strong> Diagnostic report was for JEE_COMBO. Study schedule is mapped to JEE_MAIN for comprehensive pacing.
                </span>
              </div>
            )}
          </div>

          {/* Section 2: Exam Timeline & Study Bandwidth */}
          <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
            {/* Target Exam Date */}
            <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
              <div>
                <h2 className="text-base font-extrabold text-white flex items-center gap-2">
                  <Calendar className="w-5 h-5 text-emerald-400" />
                  2. Target Exam Date
                </h2>
                <p className="text-xs text-slate-400 mt-1">Set the final exam date for revision timeline pacing</p>
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">Exam Date</label>
                <input
                  type="date"
                  value={examDate}
                  min={new Date().toISOString().split('T')[0]}
                  onChange={(e) => setExamDate(e.target.value)}
                  className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                />
              </div>

              <div className="text-[11px] text-slate-400">
                Days to target:{' '}
                <strong className="text-white">
                  {Math.max(0, Math.ceil((new Date(examDate).getTime() - new Date().setHours(0, 0, 0, 0)) / 86400000))} Days
                </strong>
              </div>
            </div>

            {/* Daily Study Hours Stepper */}
            <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-4">
              <div>
                <h2 className="text-base font-extrabold text-white flex items-center gap-2">
                  <Clock className="w-5 h-5 text-amber-400" />
                  3. Daily Study Hours
                </h2>
                <p className="text-xs text-slate-400 mt-1">Bandwidth between 2.0 and 8.0 hours/day</p>
              </div>

              <div className="flex items-center gap-4">
                <button
                  type="button"
                  aria-label="Decrease daily study hours"
                  onClick={() => setStudyHours((prev) => Math.max(2.0, Number((prev - 0.5).toFixed(1))))}
                  disabled={studyHours <= 2.0}
                  className="w-12 h-12 rounded-2xl border border-slate-800 bg-slate-950 text-white font-extrabold text-lg hover:border-slate-700 disabled:opacity-40 cursor-pointer"
                >
                  -
                </button>
                <div className="flex-1 text-center">
                  <div className="text-2xl font-black text-white">{studyHours.toFixed(1)} h</div>
                  <div className="text-[11px] text-sky-400 font-bold mt-0.5">≈ {weeklyHours} hours/week</div>
                </div>
                <button
                  type="button"
                  aria-label="Increase daily study hours"
                  onClick={() => setStudyHours((prev) => Math.min(8.0, Number((prev + 0.5).toFixed(1))))}
                  disabled={studyHours >= 8.0}
                  className="w-12 h-12 rounded-2xl border border-slate-800 bg-slate-950 text-white font-extrabold text-lg hover:border-slate-700 disabled:opacity-40 cursor-pointer"
                >
                  +
                </button>
              </div>
            </div>
          </div>

          {/* Error Banner */}
          {generationError && !isBackendUnavailable && (
            <div className="rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-xs text-rose-300 flex items-center gap-2">
              <AlertCircle className="w-5 h-5 text-rose-400 flex-shrink-0" />
              <span>{generationError}</span>
            </div>
          )}

          {/* Action Trigger */}
          <div className="flex justify-end pt-2">
            <button
              onClick={() => handleTriggerGenerate(false)}
              disabled={isGenerating || analyticsList.length === 0}
              className="px-8 py-3.5 rounded-2xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-extrabold text-sm cursor-pointer transition-all disabled:opacity-50 shadow-xl shadow-sky-500/20 flex items-center gap-2"
            >
              <Sparkles className="w-4 h-4" />
              Generate Study Plan →
            </button>
          </div>
        </div>
      )}

      {/* Duplicate-Avoidance Pre-Check Dialog */}
      {showExistingDialog && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-[var(--color-scrim)] backdrop-blur-md">
          <div className="relative w-full max-w-md rounded-3xl border border-slate-800 bg-slate-900 p-6 shadow-2xl space-y-5">
            <div className="w-12 h-12 rounded-2xl bg-amber-500/10 border border-amber-500/20 flex items-center justify-center text-amber-400">
              <AlertTriangle className="w-6 h-6" />
            </div>
            <div>
              <h3 className="text-lg font-bold text-white">Active Schedule Already Exists</h3>
              <p className="text-xs text-slate-400 mt-1 leading-relaxed">
                An active study plan ({existingSchedule?.total_days} days, {existingSchedule?.daily_study_hours}h/day) is already running for this student. Generating a new plan will replace the active schedule.
              </p>
            </div>
            <div className="flex gap-3 pt-2">
              <button
                onClick={() => navigate(`/parent/schedule/${effectiveChildId}`)}
                className="flex-1 py-2.5 rounded-xl border border-slate-800 bg-slate-800/40 text-slate-300 hover:bg-slate-800 text-xs font-bold cursor-pointer transition-colors"
              >
                View Existing Plan
              </button>
              <button
                onClick={() => handleTriggerGenerate(true)}
                className="flex-1 py-2.5 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 text-xs font-extrabold cursor-pointer transition-all"
              >
                Generate Anyway
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export default ScheduleGeneratePage;
