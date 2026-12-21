import React, { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  Flame,
  Trophy,
  Target,
  Zap,
  AlertTriangle,
  CheckCircle2,
  ArrowRight,
  Brain,
  Award,
  Calendar,
  BookOpen,
  Cpu,
  RefreshCw,
  Lock,
  Play,
  Clock,
  Activity,
  Crown,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { apiFetch } from '../../lib/api';
import { FEATURE_NAMES } from '../../lib/featureNames';
import { LatexRenderer } from '../../components/LatexRenderer';
import { StatusPill } from '../../components/glass';
import { Soft3DIcon } from '../../components/Soft3DIcon';

export const StudentDashboard: React.FC = () => {
  const { session } = useAuth();
  // GAP-029: never fall back to a demo identity — null until a real student
  // session exists; every fetch below is gated on isStudentSession.
  const studentId = session?.studentId ?? null;
  const examType = session?.examType || 'JEE_MAIN';

  const [todayData, setTodayData] = useState<any>(null);
  const [scorePrediction, setScorePrediction] = useState<any>(null);
  const [dailyDose, setDailyDose] = useState<any>(null);
  const [heatmap, setHeatmap] = useState<any>(null);
  const [leaderboard, setLeaderboard] = useState<any>(null);
  const [assignedTests, setAssignedTests] = useState<any[]>([]);
  const [parentInfo, setParentInfo] = useState<any>(null);
  const [entitlements, setEntitlements] = useState<any>(null);
  // Student-role APIs 403 for any other role — never fire them without a
  // student session (e.g. a parent session landing on /student/dashboard).
  const isStudentSession = session?.role === 'student' && Boolean(session?.token);
  const studentToken = session?.role === 'student' ? session?.token || null : null;
  const [startingTestId, setStartingTestId] = useState<string | null>(null);
  const [startTestError, setStartTestError] = useState<string | null>(null);
  const [startTestSuccess, setStartTestSuccess] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  // GAP-043: visible per-slice failure state (stale data preserved on retry).
  const [sliceErrors, setSliceErrors] = useState<string[]>([]);

  // Daily Dose Interactive Modal State
  const [showDoseModal, setShowDoseModal] = useState(false);
  const [doseAnswers, setDoseAnswers] = useState<Record<string, string>>({});
  // GAP-012 honesty: per-question timing is measured from first answer to
  // submit — never a fabricated constant.
  const [doseFirstAnsweredAt, setDoseFirstAnsweredAt] = useState<Record<string, number>>({});
  const [doseSubmitted, setDoseSubmitted] = useState(false);
  const [doseResult, setDoseResult] = useState<any>(null);
  const [doseSubmitting, setDoseSubmitting] = useState(false);

  const recordDoseAnswer = (questionId: string, value: string) => {
    setDoseAnswers((prev) => ({ ...prev, [questionId]: value }));
    setDoseFirstAnsweredAt((prev) =>
      prev[questionId] ? prev : { ...prev, [questionId]: Date.now() }
    );
  };

  // Target Goal Update State (GAP-014: questions/day, bounds 5–200 — the
  // backend exposes no minutes-based goal field).
  const [goalTarget, setGoalTarget] = useState<number>(25);
  const [goalSavedMsg, setGoalSavedMsg] = useState<string>('');

  const loadDashboard = async (signal?: AbortSignal) => {
    if (!studentId || !isStudentSession || !studentToken) {
      // Incoherent or non-student session — never issue student-role requests.
      setLoading(false);
      return;
    }
    const authInit: RequestInit = {
      headers: { Authorization: `Bearer ${studentToken}` },
      signal,
    };
    setLoading(true);
    try {
      const now = new Date();
      const monthParam = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
      // GAP-043: track per-slice failures visibly instead of silently nulling.
      const failed: string[] = [];
      const track = <T,>(label: string, pr: Promise<T>): Promise<T | null> =>
        pr.catch(() => {
          if (!signal?.aborted) failed.push(label);
          return null;
        });
      // Entitlements first: Premium-only endpoints are called only when the
      // plan actually includes them (no blind 403s).
      const entRes = await track('Entitlements', apiFetch(`/api/hermes/entitlements`, authInit));
      if (signal?.aborted) return;
      if (entRes) setEntitlements(entRes);
      const canPredict = Boolean(entRes?.hermes_score_prediction);
      const [todayRes, predRes, doseRes, heatRes, leadRes, diagRes, parentRes] = await Promise.all([
        track('Today plan', apiFetch(`/api/hermes/today`, authInit)),
        canPredict ? track('Score prediction', apiFetch(`/api/hermes/score-prediction`, authInit)) : Promise.resolve(null),
        track('Daily Dose', apiFetch(`/api/targets/daily-dose?examId=${encodeURIComponent(examType.toLowerCase())}`, authInit)),
        track('Heatmap', apiFetch(`/api/targets/heatmap?month=${monthParam}`, authInit)),
        track('League', apiFetch(`/api/leaderboard/achievements?examType=${encodeURIComponent(examType)}&timeframe=weekly`, authInit)),
        track('Assigned tests', apiFetch(`/api/diagnostic-test/assigned?student_id=${encodeURIComponent(studentId)}`, authInit)),
        track('Parent info', apiFetch(`/api/parent/of-child/${encodeURIComponent(studentId)}`, authInit)),
      ]);
      if (signal?.aborted) return;
      setSliceErrors(failed);

      // Preserve prior slice data on transient failures (stale over blank).
      if (todayRes) setTodayData(todayRes);
      if (predRes) setScorePrediction(predRes);
      if (parentRes) setParentInfo(parentRes);
      // Daily Dose nests its payload under `data` (doseId, questions, ...).
      if (doseRes) setDailyDose(doseRes?.data ?? doseRes);
      if (heatRes) setHeatmap(heatRes);
      if (leadRes) setLeaderboard(leadRes);

      let loadedTests = diagRes?.tests && Array.isArray(diagRes.tests) ? diagRes.tests : [];
      if (loadedTests.length === 0) {
        try {
          const s6Res = await apiFetch(`/api/diagnostic-test/student/${encodeURIComponent(studentId)}`, authInit);
          if (Array.isArray(s6Res) && s6Res.length > 0) {
            loadedTests = s6Res.map((t: any) => ({
              test_id: t.test_id,
              title: `${(t.exam_type || 'JEE Main').replace('_', ' ')} Diagnostic Test`,
              exam_type: t.exam_type || 'JEE_MAIN',
              scheduled_date: t.scheduled_date || t.generation_date,
              status: t.status || 'scheduled',
              total_questions: t.total_questions || 200,
              duration_minutes: t.duration_minutes || 180,
              assigned_by: parentRes?.name ? `${parentRes.name} (Parent)` : 'Parent',
              can_start: Boolean(t.scheduled_date && new Date() >= new Date(t.scheduled_date) && t.status !== 'completed'),
              subject_preferences: t.subject_preferences || {},
            }));
          }
        } catch {}
      }
      if (!signal?.aborted) setAssignedTests(loadedTests);
    } finally {
      if (!signal?.aborted) setLoading(false);
    }
  };

  const handleStartAssignedTest = async (testId: string) => {
    if (!studentId || !isStudentSession || !studentToken) return;
    setStartTestError(null);
    setStartTestSuccess(null);
    setStartingTestId(testId);
    try {
      const res = await apiFetch(`/api/diagnostic-test/${encodeURIComponent(testId)}/start`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${studentToken}` },
        body: JSON.stringify({ student_id: studentId }),
      });
      setStartTestSuccess(`Diagnostic Test ${testId} started! Entering examination session...`);
      setTimeout(() => {
        window.location.href = `/student/tests?tab=assigned&testId=${encodeURIComponent(testId)}`;
      }, 1000);
    } catch (err: any) {
      setStartTestError(err?.message || 'Cannot start test yet. Please verify scheduled date.');
    } finally {
      setStartingTestId(null);
    }
  };

  useEffect(() => {
    if (!isStudentSession || !studentToken) {
      setLoading(false);
      return;
    }
    const controller = new AbortController();
    void loadDashboard(controller.signal);
    return () => controller.abort();
  }, [studentId, examType, isStudentSession, studentToken]);

  const handleCompleteDailyDose = async () => {
    if (!dailyDose?.questions || doseSubmitting || !isStudentSession || !studentToken) return;
    setDoseSubmitting(true);
    setDoseSubmitted(true);
    const authHeaders = { Authorization: `Bearer ${studentToken}` };
    try {
      const submittedAt = Date.now();
      const responses = dailyDose.questions.map((q: any) => {
        const ans = (doseAnswers[q.id] || '').trim();
        const firstAnsweredAt = doseFirstAnsweredAt[q.id];
        const timeTaken =
          ans && firstAnsweredAt
            ? Math.min(900, Math.max(5, Math.round((submittedAt - firstAnsweredAt) / 1000)))
            : 0;
        return q.type === 'MCQ'
          ? { questionId: q.id, selectedOption: ans || undefined, timeTaken }
          : { questionId: q.id, numericalValue: ans ? Number(ans) : undefined, timeTaken };
      });
      const res = await apiFetch(`/api/targets/daily-dose/submit`, {
        method: 'POST',
        headers: authHeaders,
        body: JSON.stringify({ responses }),
      });
      setDoseResult(res?.data || null);
      // Refresh heatmap + today stats after claiming points
      const now = new Date();
      const monthParam = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
      const [heatRes, todayRes] = await Promise.all([
        apiFetch(`/api/targets/heatmap?month=${monthParam}`, { headers: authHeaders }).catch(() => null),
        apiFetch(`/api/hermes/today`, { headers: authHeaders }).catch(() => null),
      ]);
      setHeatmap(heatRes);
      if (todayRes) setTodayData(todayRes);
    } catch (err: any) {
      setDoseResult({ error: err?.message || 'Submission failed' });
    } finally {
      setDoseSubmitting(false);
    }
  };

  const handleSaveGoal = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!studentId || !isStudentSession || !studentToken) return;
    // GAP-014: the backend contract is UpdateDailyGoalRequest
    // { dailyTargetQuestions: int 5–200 }; identity comes from the token.
    const target = Number(goalTarget);
    if (!Number.isInteger(target) || target < 5 || target > 200) {
      setGoalSavedMsg('Error: daily target must be a whole number between 5 and 200.');
      return;
    }
    const authHeaders = { Authorization: `Bearer ${studentToken}` };
    try {
      await apiFetch(`/api/targets/update`, {
        method: 'POST',
        headers: authHeaders,
        body: JSON.stringify({ dailyTargetQuestions: target }),
      });
      // Refresh server state so the UI reflects the persisted value.
      const now = new Date();
      const monthParam = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
      const [heatRes, todayRes] = await Promise.all([
        apiFetch(`/api/targets/heatmap?month=${monthParam}`, { headers: authHeaders }).catch(() => null),
        apiFetch(`/api/hermes/today`, { headers: authHeaders }).catch(() => null),
      ]);
      if (heatRes) setHeatmap(heatRes);
      if (todayRes) setTodayData(todayRes);
      setGoalSavedMsg(`Daily target saved: ${heatRes?.dailyTargetQuestions ?? target} questions/day`);
      setTimeout(() => setGoalSavedMsg(''), 4000);
    } catch (err: any) {
      setGoalSavedMsg(`Error: ${err?.message || 'Could not save the daily target. Please try again.'}`);
    }
  };

  // Derive dashboard state from the real /api/hermes/today contract
  const targetList: any[] = todayData?.targets || [];
  const lockedTopics: any[] = todayData?.locked_topics || [];
  const conceptWallTopic =
    lockedTopics[0]?.name || targetList.find((t: any) => t.concept_wall_locked)?.name || '';
  const conceptWallActive = lockedTopics.length > 0 || Boolean(conceptWallTopic);
  const streakDays = todayData?.streak_days ?? heatmap?.currentStreak ?? 0;
  const xpPoints = todayData?.xp ?? 0;
  const masteredCount =
    todayData?.mastered_count ?? targetList.filter((t: any) => t.state === 'MASTERED').length;
  const totalTopics = todayData?.total_topics ?? targetList.length ?? 126;
  const daysUntilExam = todayData?.days_until_exam;
  const chatCap = todayData?.chat_daily_cap ?? 50;
  const chatTurnsUsed = todayData?.chat_turns_today ?? 0;

  // Score prediction: sum subject predicted marks from /api/hermes/score-prediction
  const predSubjectList: any[] = Object.values(scorePrediction?.subjects || {});
  const predTotal = predSubjectList.reduce((a: number, s: any) => a + (Number(s?.predicted_marks) || 0), 0);
  const predMax = predSubjectList.reduce((a: number, s: any) => a + (Number(s?.max_marks) || 0), 0);

  const doseXpReward = dailyDose?.streakBonusPoints ?? 50;

  if (!isStudentSession || !studentId) {
    return (
      <div className="max-w-lg mx-auto py-16">
        <div className="p-8 rounded-3xl bg-slate-900 border border-slate-800 text-center space-y-4">
          <Brain className="w-10 h-10 text-sky-400 mx-auto" />
          <h2 className="text-xl font-bold text-white">Student Dashboard requires a student login</h2>
          <p className="text-sm text-slate-400">
            You're currently signed in{session?.role ? ` as a ${session.role}` : ''}. Sign in with a
            student account to see personalized recommendations, streaks, and score predictions.
          </p>
          <Link
            to="/login"
            className="inline-block px-5 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 text-sm font-bold"
          >
            Go to Student Login →
          </Link>
        </div>
      </div>
    );
  }

  return (
    <div className="space-y-6">
      {sliceErrors.length > 0 && (
        <div
          role="alert"
          aria-live="polite"
          className="p-3 rounded-xl bg-amber-950/50 border border-amber-500/40 flex flex-wrap items-center justify-between gap-3"
        >
          <span className="text-xs text-amber-200">
            Some panels could not refresh ({sliceErrors.join(', ')}). Existing data is kept while you retry.
          </span>
          <button
            type="button"
            onClick={() => void loadDashboard()}
            className="px-3 py-1.5 rounded-lg bg-amber-500/20 hover:bg-amber-500/30 border border-amber-500/40 text-amber-100 text-xs font-bold min-h-[44px]"
          >
            Retry failed panels
          </button>
        </div>
      )}
      {/* Concept Wall Banner if active */}
      {conceptWallActive && (
        <div className="rounded-2xl bg-rose-950/70 border border-rose-500/40 p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div className="flex items-start gap-3">
            <div className="p-2 rounded-xl bg-rose-500/20 text-rose-400 mt-0.5">
              <AlertTriangle className="w-5 h-5" />
            </div>
            <div>
              <h3 className="text-sm font-bold text-rose-200">
                Concept Wall Active: {conceptWallTopic || 'Prerequisite Remediation Required'}
              </h3>
              <p className="text-xs text-rose-300/80 mt-0.5">
                Hermes AI detected a foundational gap. Complete a 5-minute Socratic Remediation chat to unlock new advanced topics.
              </p>
            </div>
          </div>
          <Link
            to="/student/mentor"
            className="px-4 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 text-white text-xs font-semibold whitespace-nowrap transition-colors"
          >
            Resolve with Hermes AI →
          </Link>
        </div>
      )}

      {/* Top Hero Row */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
        {/* Welcome & Today's Plan Card */}
        <div className="lg:col-span-2 rounded-3xl soft-3d-card p-6 sm:p-7 flex flex-col justify-between relative overflow-hidden">
          <div className="absolute -top-16 -right-16 w-52 h-52 rounded-full bg-[radial-gradient(circle,_rgba(167,139,250,0.25)_0%,_transparent_70%)] blur-2xl pointer-events-none" aria-hidden="true" />
          <div className="relative z-10">
            <div className="flex flex-wrap items-center justify-between gap-2 mb-3">
              <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-indigo-500/20 border border-indigo-500/30 text-indigo-300 text-xs font-semibold">
                <Cpu className="w-3.5 h-3.5" /> Hermes Adaptive Study Engine
              </span>
              <button
                onClick={() => void loadDashboard()}
                className="inline-flex items-center gap-1 text-xs text-slate-400 hover:text-white transition-colors"
              >
                <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
              </button>
            </div>

            <h1 className="text-2xl sm:text-3xl font-extrabold text-white tracking-tight">
              Welcome back, {session?.name || 'Student'}
            </h1>
            {parentInfo?.name && (
              <p className="text-xs text-sky-300/90 font-semibold mt-1">
                Parent account: {parentInfo.name}
              </p>
            )}
            <p className="text-sm text-slate-300 mt-1">
              {todayData?.greeting ||
                'Your syllabus mastery graph is synced. Complete your 5-Q Daily Dose and continue Socratic tutoring on Rotational Mechanics.'}
            </p>
            {typeof daysUntilExam === 'number' && (
              <div className="mt-3 inline-flex items-center gap-2 px-3.5 py-2 rounded-xl bg-amber-500/10 border border-amber-500/30">
                <Clock className="w-4 h-4 text-amber-400" />
                <span className="text-xs font-bold text-amber-300">
                  {examType.replace(/_/g, ' ')} exam in {daysUntilExam} day{daysUntilExam === 1 ? '' : 's'}
                  {daysUntilExam <= 1 ? ' — Exam Tomorrow!' : ''}
                </span>
                <span className="text-[11px] text-slate-400">• {chatCap - chatTurnsUsed} Hermes turns left today</span>
              </div>
            )}
          </div>

          <div className="relative z-10 grid grid-cols-2 sm:grid-cols-4 gap-3 mt-6">
            <div className="rounded-2xl bg-white/85 border border-[var(--color-glass-border)] p-3.5 shadow-sm hover:-translate-y-0.5 hover:shadow-md transition-all">
              <Soft3DIcon size="sm" tone="amber" className="mb-2"><Flame className="fill-amber-400" /></Soft3DIcon>
              <div className="text-[11px] text-amber-600 font-bold">Active Streak</div>
              <div className="text-2xl font-black text-white mt-0.5">{streakDays} Days</div>
              <div className="text-[11px] text-slate-400">Best: {heatmap?.longestStreak ?? 0} days</div>
            </div>

            <div className="rounded-2xl bg-white/85 border border-[var(--color-glass-border)] p-3.5 shadow-sm hover:-translate-y-0.5 hover:shadow-md transition-all">
              <Soft3DIcon size="sm" tone="lavender" className="mb-2"><Zap /></Soft3DIcon>
              <div className="text-[11px] text-sky-600 font-bold">Total XP</div>
              <div className="text-2xl font-black text-white mt-0.5">{xpPoints.toLocaleString()}</div>
              <div className="text-[11px] text-slate-400">{leaderboard?.currentLeague || 'Bronze'} League</div>
            </div>

            <div className="rounded-2xl bg-white/85 border border-[var(--color-glass-border)] p-3.5 shadow-sm hover:-translate-y-0.5 hover:shadow-md transition-all">
              <Soft3DIcon size="sm" tone="mint" className="mb-2"><CheckCircle2 /></Soft3DIcon>
              <div className="text-[11px] text-emerald-600 font-bold">Topics Mastered</div>
              <div className="text-2xl font-black text-white mt-0.5">
                {masteredCount} / {totalTopics}
              </div>
              <div className="text-[11px] text-slate-400">Micro-topics verified</div>
            </div>

            <div className="rounded-2xl bg-white/85 border border-[var(--color-glass-border)] p-3.5 shadow-sm hover:-translate-y-0.5 hover:shadow-md transition-all">
              <Soft3DIcon size="sm" tone="rose" className="mb-2"><Target /></Soft3DIcon>
              <div className="text-[11px] text-purple-600 font-bold">Predicted Score</div>
              <div className="text-2xl font-black text-white mt-0.5">
                {entitlements && !entitlements.hermes_score_prediction
                  ? '🔒 Premium'
                  : predTotal > 0
                  ? `${predTotal.toFixed(0)} / ${predMax.toFixed(0)}`
                  : '— / —'}
              </div>
              <div className="text-[11px] text-slate-400">
                {entitlements && !entitlements.hermes_score_prediction
                  ? 'Score prediction is a Premium feature'
                  : todayData?.completion_pct != null
                  ? `Syllabus completion: ${Number(todayData.completion_pct).toFixed(0)}%`
                  : 'AI prediction unavailable'}
              </div>
            </div>
          </div>
        </div>

        {/* Daily Dose 5-Question Sprint Card */}
        <div className="rounded-3xl soft-3d-card p-6 flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-3">
              <span className="px-2.5 py-1 rounded-lg bg-amber-500/15 border border-amber-500/30 text-amber-300 text-xs font-semibold">
                Daily Dose Sprint
              </span>
              <span className="text-xs font-bold text-emerald-400">+{doseXpReward} XP</span>
            </div>
            <h2 className="text-lg font-bold text-white">5 High-Yield Questions Today</h2>
            <p className="text-xs text-slate-400 mt-1">
              Curated daily mix across Physics, Chemistry & Mathematics to lock in your streak.
            </p>

            <div className="mt-4 space-y-2">
              <div className="flex justify-between text-xs">
                <span className="text-slate-400">Today's Progress</span>
                <span className="font-semibold text-white">
                  {doseSubmitted ? '5 / 5 Completed' : '0 / 5 Solved'}
                </span>
              </div>
              <div className="w-full h-2.5 rounded-full bg-[var(--color-soft-pink)] overflow-hidden">
                <div
                  className="h-full progress-sheen transition-all duration-500"
                  style={{
                    width: `${doseSubmitted ? 100 : 8}%`,
                  }}
                />
              </div>
            </div>
          </div>

          <div className="mt-5 pt-4 border-t border-slate-800 flex flex-col gap-2">
            <button
              onClick={() => {
                setDoseSubmitted(false);
                setDoseFirstAnsweredAt({});
                setShowDoseModal(true);
              }}
              className="btn-glow w-full py-3 px-4 rounded-xl text-white text-xs font-bold flex items-center justify-center gap-2 transition-all cursor-pointer"
            >
              {doseSubmitted ? 'Sprint Submitted — Nice!' : 'Start 5-Question Sprint Now'}
              <ArrowRight className="w-4 h-4" />
            </button>
            <div className="flex gap-2">
              <Link
                to="/student/mentor"
                className="flex-1 py-2 px-3 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-medium text-center transition-colors"
              >
                Hermes AI Tutor
              </Link>
              <Link
                to="/student/pyq"
                className="flex-1 py-2 px-3 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-medium text-center transition-colors"
              >
                Solve PYQs
              </Link>
            </div>
          </div>
        </div>
      </div>

      {/* Subscription & Plans quick access (all students) */}
      <div className="rounded-2xl glass-panel border-[var(--color-primary-variant)]/30 p-5 flex flex-wrap items-center justify-between gap-4">
        <div className="flex items-start gap-3">
          <Soft3DIcon size="md" tone="lavender">
            <Crown />
          </Soft3DIcon>
          <div>
            <div className="flex flex-wrap items-center gap-2">
              <h2 className="text-base font-extrabold text-white">Subscription &amp; Plans</h2>
              <span className={`px-2 py-0.5 rounded-full text-[10px] font-bold uppercase border ${
                entitlements?.plan === 'premium'
                  ? 'bg-emerald-500/15 text-emerald-300 border-emerald-500/30'
                  : 'bg-slate-800 text-slate-300 border-slate-700'
              }`}>
                {entitlements?.plan === 'premium' ? `Premium · ${String(entitlements?.plan_id || '').replace(/_/g, ' ')}` : 'Free Plan'}
              </span>
            </div>
            <p className="text-xs text-slate-400 mt-1">
              {entitlements?.plan === 'premium'
                ? entitlements?.source === 'parent'
                  ? "Premium is active via your parent's subscription. View billing & plan details."
                  : 'Your Premium subscription is active. View expiry, payment history, or manage renewal.'
                : 'Compare Free and Premium plans — unlock AI Rank Prediction, Similar Questions, Daily Briefings & more.'}
            </p>
          </div>
        </div>
        <Link
          to="/student/subscription"
          className="btn-glow px-4 py-2.5 rounded-xl text-white text-xs font-extrabold flex items-center gap-1.5 shrink-0 transition-all"
        >
          {entitlements?.plan === 'premium' ? 'Manage Subscription' : 'View Plans & Upgrade'} <ArrowRight className="w-3.5 h-3.5" />
        </Link>
      </div>

      {/* Quick Practice & Tools — PYQ Module */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-lg font-bold text-white flex items-center gap-2">
              <BookOpen className="w-5 h-5 text-indigo-400" /> Quick Practice &amp; Tools — Previous Year Questions
            </h2>
            <p className="text-xs text-slate-400 mt-0.5">
              Year-wise, subject-wise and chapter-wise PYQs with answer keys, explanations, bookmarks and performance tracking
            </p>
          </div>
          <Link
            to="/student/pyq"
            className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold cursor-pointer"
          >
            Open PYQ Bank →
          </Link>
        </div>
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
          {[
            { id: 'jee_main', label: 'JEE Main', subjects: 'Physics • Chemistry • Maths' },
            { id: 'jee_advanced', label: 'JEE Advanced', subjects: 'Physics • Chemistry • Maths' },
            { id: 'neet', label: 'NEET', subjects: 'Physics • Chemistry • Biology' },
            { id: 'mht_cet', label: 'MHT-CET', subjects: 'PCM / PCB streams' },
          ].map((ex) => (
            <Link
              key={ex.id}
              to={`/student/pyq?exam=${ex.id}`}
              className="p-3 rounded-xl bg-slate-950 border border-slate-800 hover:border-indigo-500/60 transition-all group"
            >
              <div className="font-bold text-xs text-white group-hover:text-indigo-300">{ex.label}</div>
              <div className="text-[10px] text-slate-400 mt-0.5 truncate">{ex.subjects}</div>
            </Link>
          ))}
        </div>
      </div>

      {/* My Diagnostic Tests Section (Step 6) */}
      <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <Activity className="w-5 h-5 text-purple-400" />
              {FEATURE_NAMES.studentDiagnosticTests}
            </h2>
            <p className="text-xs text-slate-400">
              Standardized full-syllabus benchmark tests assigned by your parent
            </p>
          </div>
          <div className="flex items-center gap-3">
            <Link
              to="/student/results"
              className="text-xs font-bold text-sky-400 hover:text-sky-300 flex items-center gap-1"
            >
              {FEATURE_NAMES.studentTestResults} <ArrowRight className="w-3.5 h-3.5" />
            </Link>
            <Link
              to="/student/tests"
              className="text-xs font-bold text-purple-400 hover:text-purple-300 flex items-center gap-1"
            >
              Open CBT Exams <ArrowRight className="w-3.5 h-3.5" />
            </Link>
          </div>
        </div>

        {startTestError && (
          <div className="p-3.5 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-300 text-xs font-medium flex items-center gap-2">
            <AlertTriangle className="w-4 h-4 shrink-0 text-rose-400" />
            <span>{startTestError}</span>
          </div>
        )}
        {startTestSuccess && (
          <div className="p-3.5 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-300 text-xs font-bold flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 shrink-0 text-emerald-400" />
            <span>{startTestSuccess}</span>
          </div>
        )}

        {assignedTests.length === 0 ? (
          <div className="p-5 rounded-xl bg-slate-950/70 border border-slate-800 text-center text-xs text-slate-400">
            No diagnostic tests currently assigned by your parent or mentor. You can practice custom chapter tests in the CBT room.
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {assignedTests.map((t) => {
              const schedDate = t.scheduled_date ? new Date(t.scheduled_date) : null;
              const formattedDate = schedDate
                ? schedDate.toLocaleDateString('en-IN', {
                    day: 'numeric',
                    month: 'long',
                    year: 'numeric',
                  })
                : 'Upcoming';

              const isCompleted = (t.status || '').toLowerCase() === 'completed';
              const isInProgress = (t.status || '').toLowerCase() === 'in_progress';
              const canStart = Boolean(t.can_start);

              return (
                <div
                  key={t.test_id}
                  className="p-5 rounded-2xl bg-slate-950 border border-slate-800 flex flex-col justify-between space-y-4 hover:border-purple-500/30 transition-all"
                >
                  <div className="space-y-2.5">
                    <div className="flex items-center justify-between">
                      <span className="text-[11px] font-mono text-purple-300 bg-purple-500/10 border border-purple-500/20 px-2 py-0.5 rounded-md">
                        {t.test_id}
                      </span>
                      <StatusPill
                        status={isCompleted ? 'COMPLETED' : isInProgress ? 'IN_PROGRESS' : 'SCHEDULED'}
                        label={t.status ? t.status.toUpperCase() : 'SCHEDULED'}
                      />
                    </div>

                    <h3 className="text-base font-extrabold text-white">
                      {t.title || `${(t.exam_type || 'JEE Main').replace('_', ' ')} Diagnostic Test`}
                    </h3>

                    <div className="grid grid-cols-2 gap-2 text-xs py-2 border-y border-slate-800/80">
                      <div className="flex items-center gap-1.5 text-slate-300">
                        <Calendar className="w-3.5 h-3.5 text-purple-400" />
                        <span>Scheduled: {formattedDate}</span>
                      </div>
                      <div className="flex items-center gap-1.5 text-slate-300">
                        <Clock className="w-3.5 h-3.5 text-sky-400" />
                        <span>{t.duration_minutes || 180} Mins · {t.total_questions || 200} Qs</span>
                      </div>
                    </div>

                    {/* Subject Distribution */}
                    {t.subject_preferences && Object.keys(t.subject_preferences).length > 0 && (
                      <div className="space-y-1">
                        <span className="text-[10px] font-bold text-slate-400 uppercase tracking-wider">
                          Subject Distribution:
                        </span>
                        <div className="flex flex-wrap gap-1.5">
                          {Object.entries(t.subject_preferences).map(([subj, w]) => (
                            <span
                              key={subj}
                              className="text-[10px] font-bold px-2 py-0.5 rounded-md bg-slate-900 border border-slate-800 text-slate-300"
                            >
                              {subj}: <span className="text-purple-300">{String(w)}%</span>
                            </span>
                          ))}
                        </div>
                      </div>
                    )}

                    {/* Message */}
                    <div className="p-3 rounded-xl bg-purple-500/10 border border-purple-500/20 text-xs text-purple-300">
                      {isCompleted
                        ? `Test completed with score: ${t.score ?? 'N/A'}`
                        : isInProgress
                        ? 'Test is currently in progress. You can resume your test session.'
                        : `Your test will be available from the scheduled date (${formattedDate}).`}
                    </div>
                  </div>

                  {/* Actions according to Step 6 rules */}
                  <div>
                    {isCompleted ? (
                      <Link
                        to={`/student/tests?tab=results&testId=${encodeURIComponent(t.test_id)}`}
                        className="w-full py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center justify-center gap-2 transition-all"
                      >
                        <CheckCircle2 className="w-4 h-4" />
                        View Diagnostic Report
                      </Link>
                    ) : isInProgress ? (
                      <button
                        type="button"
                        onClick={() => handleStartAssignedTest(t.test_id)}
                        disabled={startingTestId === t.test_id}
                        className="w-full py-2.5 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer transition-all"
                      >
                        <Play className="w-4 h-4 fill-white" />
                        {startingTestId === t.test_id ? 'Resuming Session...' : 'Continue Test'}
                      </button>
                    ) : canStart ? (
                      <button
                        type="button"
                        onClick={() => handleStartAssignedTest(t.test_id)}
                        disabled={startingTestId === t.test_id}
                        className="w-full py-2.5 rounded-xl bg-purple-600 hover:bg-purple-500 text-white text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer transition-all shadow-md shadow-purple-600/30"
                      >
                        <Play className="w-4 h-4 fill-white" />
                        {startingTestId === t.test_id ? 'Starting Assessment...' : 'Start Test Now'}
                      </button>
                    ) : (
                      <button
                        type="button"
                        disabled
                        className="w-full py-2.5 rounded-xl bg-slate-900 border border-slate-800 text-slate-500 text-xs font-bold flex items-center justify-center gap-2 cursor-not-allowed"
                        title={`Locked until ${formattedDate}`}
                      >
                        <Lock className="w-4 h-4 text-slate-600" />
                        Locked Until {formattedDate}
                      </button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Second Row: Recommended Micro-Topics + Monthly Consistency Heatmap */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
        {/* Today's Hermes Recommended Micro-Topics */}
        <div className="lg:col-span-2 rounded-2xl bg-slate-900 border border-slate-800 p-6">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h2 className="text-base font-bold text-white flex items-center gap-2">
                <Brain className="w-5 h-5 text-indigo-400" />
                Hermes Priority Micro-Topics for Today
              </h2>
              <p className="text-xs text-slate-400">
                Selected based on your spaced-repetition decay curve and exam weightage
              </p>
            </div>
            <Link
              to="/student/mentor"
              className="text-xs font-semibold text-indigo-400 hover:text-indigo-300 flex items-center gap-1"
            >
              Open Full Syllabus Tree <ArrowRight className="w-3.5 h-3.5" />
            </Link>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            {(
              todayData?.recommended_topics || [
                {
                  topic_id: 'phy_rotational_moi',
                  name: 'Moment of Inertia & Parallel Axis Theorem',
                  subject: 'Physics',
                  chapter: 'Rotational Motion',
                  state: 'IN_PROGRESS',
                  mastery_score: 68,
                },
                {
                  topic_id: 'chem_electro_nernst',
                  name: 'Nernst Equation & Gibbs Free Energy',
                  subject: 'Chemistry',
                  chapter: 'Electrochemistry',
                  state: 'NEEDS_REMEDIATION',
                  mastery_score: 42,
                },
                {
                  topic_id: 'math_calc_definite',
                  name: 'Definite Integration — King’s Property',
                  subject: 'Mathematics',
                  chapter: 'Integral Calculus',
                  state: 'MASTERED',
                  mastery_score: 88,
                },
                {
                  topic_id: 'phy_modern_debroglie',
                  name: 'de Broglie Wavelength & Photoelectric Effect',
                  subject: 'Physics',
                  chapter: 'Modern Physics',
                  state: 'IN_PROGRESS',
                  mastery_score: 74,
                },
              ]
            )
              .slice(0, 4)
              .map((topic: any, idx: number) => (
                <div
                  key={topic.micro_topic_id || topic.topic_id || idx}
                  className="rounded-xl bg-slate-950/70 border border-slate-800/90 p-4 flex flex-col justify-between hover:border-indigo-500/40 transition-colors"
                >
                  <div>
                    <div className="flex items-center justify-between gap-2 mb-1.5">
                      <span className="text-[11px] font-semibold px-2 py-0.5 rounded bg-indigo-500/15 text-indigo-300">
                        {topic.subject || 'Physics'}
                      </span>
                      <span
                        className={`text-[11px] font-bold px-2 py-0.5 rounded ${
                          topic.state === 'MASTERED'
                            ? 'bg-emerald-500/15 text-emerald-300'
                            : topic.state === 'NEEDS_REMEDIATION'
                            ? 'bg-rose-500/15 text-rose-300'
                            : 'bg-amber-500/15 text-amber-300'
                        }`}
                      >
                        {topic.state || 'IN_PROGRESS'}
                      </span>
                    </div>
                    <h3 className="text-sm font-bold text-white">{topic.name || topic.title}</h3>
                    <p className="text-xs text-slate-400 mt-0.5">{topic.chapter || 'Core JEE/NEET Module'}</p>
                  </div>

                  <div className="mt-4 flex items-center justify-between pt-3 border-t border-slate-800/80">
                    <span className="text-xs text-slate-400">
                      Mastery: <strong className="text-white">{topic.mastery_score ?? 65}%</strong>
                    </span>
                    <Link
                      to={`/student/mentor?topic=${encodeURIComponent(topic.topic_id || topic.name)}`}
                      className="text-xs font-semibold text-indigo-400 hover:text-indigo-300"
                    >
                      Start Socratic Session →
                    </Link>
                  </div>
                </div>
              ))}
          </div>
        </div>

        {/* Monthly Consistency Heatmap & Daily Goal Editor */}
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between mb-3">
              <h2 className="text-base font-bold text-white flex items-center gap-2">
                <Calendar className="w-4 h-4 text-emerald-400" />
                Consistency Heatmap
              </h2>
              <span className="text-xs text-slate-400">
                {heatmap?.month || `${new Date().getFullYear()}-${String(new Date().getMonth() + 1).padStart(2, '0')}`}
              </span>
            </div>

            <div className="grid grid-cols-7 gap-1.5 my-3">
              {(heatmap?.days || []).length > 0 ? (
                heatmap.days.map((d: any, idx: number) => {
                  const colors = [
                    'bg-slate-800 text-slate-500',
                    'bg-emerald-950 text-emerald-400 border border-emerald-800/50',
                    'bg-emerald-800/70 text-emerald-200',
                    'bg-emerald-600 text-white',
                    'bg-emerald-400 text-slate-950 font-bold',
                  ];
                  const target = heatmap?.dailyTargetQuestions || 25;
                  const solved = d.solvedCount || 0;
                  const level = d.targetMet
                    ? Math.min(4, 1 + Math.floor(solved / Math.max(1, target)))
                    : solved > 0
                      ? 1
                      : 0;
                  return (
                    <div
                      key={d.date || idx}
                      title={`${d.date}: ${solved} Qs solved${d.targetMet ? ' • target met' : ''}`}
                      className={`h-7 rounded-md flex items-center justify-center text-[10px] ${colors[level]}`}
                    >
                      {idx + 1}
                    </div>
                  );
                })
              ) : (
                <div className="col-span-7 py-8 text-center text-xs text-slate-500">
                  No activity data yet — solve questions to light up your heatmap.
                </div>
              )}
            </div>
          </div>

          {/* Daily Target Editor (GAP-014: questions-only — the backend has no
              minutes field; bounds 5–200 match UpdateDailyGoalRequest) */}
          <form onSubmit={handleSaveGoal} className="mt-4 pt-4 border-t border-slate-800 space-y-2.5">
            <div className="text-xs font-semibold text-slate-300">Customize Daily Study Target (questions/day)</div>
            <div className="flex gap-2">
              <input
                type="number"
                min={5}
                max={200}
                value={goalTarget}
                onChange={(e) => setGoalTarget(Number(e.target.value))}
                className="w-24 bg-slate-950 border border-slate-800 rounded-lg px-2.5 py-1.5 text-xs text-white"
              />
              <button
                type="submit"
                className="flex-1 bg-slate-800 hover:bg-slate-700 text-white text-xs font-semibold rounded-lg px-3 py-1.5 transition-colors cursor-pointer"
              >
                Save Goal
              </button>
            </div>
            {goalSavedMsg && <p className="text-[11px] text-emerald-400">{goalSavedMsg}</p>}
          </form>
        </div>
      </div>

      {/* Third Row: Weekly Leaderboard & Unlocked Badges */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
        {/* Weekly League Leaderboard */}
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6">
          <div className="flex items-center justify-between mb-4">
            <div>
              <h2 className="text-base font-bold text-white flex items-center gap-2">
                <Trophy className="w-5 h-5 text-amber-400" />
                Weekly {examType.replace('_', ' ')} Scholar League
              </h2>
              <p className="text-xs text-slate-400">Live national XP standings</p>
            </div>
            <span className="px-2.5 py-1 rounded-full bg-amber-500/15 text-amber-300 text-xs font-bold">
              {leaderboard?.currentLeague || 'Bronze'} League
            </span>
          </div>

          <div className="space-y-2">
            {(leaderboard?.topRankers || []).length > 0 ? (
              leaderboard.topRankers.slice(0, 5).map((entry: any) => (
                <div
                  key={entry.rank}
                  className={`flex items-center justify-between p-2.5 rounded-xl border text-xs ${
                    entry.rank === leaderboard?.userRank
                      ? 'bg-amber-500/10 border-amber-500/40'
                      : 'bg-slate-950/60 border-slate-800/60'
                  }`}
                >
                  <div className="flex items-center gap-2.5">
                    <span className="w-6 text-center font-bold text-slate-400">#{entry.rank}</span>
                    <span className="font-semibold text-white">{entry.name}</span>
                    {entry.rank === leaderboard?.userRank && (
                      <span className="px-1.5 py-0.5 rounded bg-amber-500/20 text-amber-300 text-[10px] font-bold">YOU</span>
                    )}
                  </div>
                  <span className="font-bold text-amber-300">{entry.points} XP</span>
                </div>
              ))
            ) : (
              <div className="p-6 text-center text-xs text-slate-500">
                League standings will appear once the weekly competition begins.
              </div>
            )}
          </div>

          {leaderboard && (
            <div className="mt-4 pt-3 border-t border-slate-800 flex items-center justify-between text-xs">
              <span className="text-slate-400">
                Your rank: <span className="font-bold text-white">#{leaderboard.userRank}</span> of{' '}
                {leaderboard.totalCompetitors} • {leaderboard.weeklyPoints} XP this week
              </span>
              {leaderboard.nextLeagueThreshold ? (
                <span className="text-amber-300 font-semibold">
                  {Math.max(0, leaderboard.nextLeagueThreshold - leaderboard.weeklyPoints)} XP to next league
                </span>
              ) : null}
            </div>
          )}
        </div>

        {/* Gamified Achievements & Quick Exam Shortcuts */}
        <div className="rounded-2xl bg-slate-900 border border-slate-800 p-6 flex flex-col justify-between">
          <div>
            <h2 className="text-base font-bold text-white flex items-center gap-2 mb-4">
              <Award className="w-5 h-5 text-purple-400" />
              Unlocked Achievements & Badges
            </h2>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              {(todayData?.badges || []).length > 0 ? (
                todayData.badges.slice(0, 4).map((b: any) => {
                  // /api/hermes/today returns badges as plain strings
                  // (e.g. "first_steps"); tolerate object shapes too.
                  const raw = typeof b === 'string' ? b : (b.title || b.name || b.id || '');
                  const label = raw.replace(/_/g, ' ');
                  const desc = typeof b === 'string' ? '' : (b.description || '');
                  return (
                    <div
                      key={raw}
                      className="p-3 rounded-xl bg-slate-950/60 border border-slate-800 flex items-start gap-2.5"
                    >
                      <div className="p-2 rounded-lg bg-purple-500/15 text-purple-300">
                        <Award className="w-4 h-4" />
                      </div>
                      <div>
                        <div className="text-xs font-bold text-white capitalize">{label}</div>
                        {desc ? (
                          <div className="text-[11px] text-slate-400 mt-0.5">{desc}</div>
                        ) : null}
                      </div>
                    </div>
                  );
                })
              ) : (
                <div className="col-span-2 p-6 text-center text-xs text-slate-500">
                  No badges yet — complete Daily Dose sprints and mastery quizzes to earn your first badge.
                </div>
              )}
            </div>
          </div>

          <div className="mt-5 pt-4 border-t border-slate-800 grid grid-cols-3 gap-2">
            <Link
              to="/student/tests"
              className="p-2.5 rounded-xl bg-slate-950 hover:bg-slate-800 border border-slate-800 text-center text-xs font-semibold text-slate-200 transition-colors"
            >
              Build Custom Test
            </Link>
            <Link
              to="/student/revision"
              className="p-2.5 rounded-xl bg-slate-950 hover:bg-slate-800 border border-slate-800 text-center text-xs font-semibold text-slate-200 transition-colors"
            >
              3D Flashcards
            </Link>
            <Link
              to="/student/tools"
              className="p-2.5 rounded-xl bg-slate-950 hover:bg-slate-800 border border-slate-800 text-center text-xs font-semibold text-slate-200 transition-colors"
            >
              AI Rank Predictor
            </Link>
          </div>
        </div>
      </div>

      {/* Daily Dose 5-Question Sprint Modal */}
      {showDoseModal && (
        <div className="fixed inset-0 z-50 bg-[var(--color-scrim)] backdrop-blur-sm flex items-center justify-center p-4 overflow-y-auto">
          <div className="bg-slate-900 border border-slate-800 rounded-2xl max-w-3xl w-full p-6 max-h-[90vh] overflow-y-auto space-y-5">
            <div className="flex items-center justify-between border-b border-slate-800 pb-4">
              <div>
                <h3 className="text-lg font-bold text-white flex items-center gap-2">
                  <BookOpen className="w-5 h-5 text-amber-400" />
                  Daily Dose — 5 High-Yield Questions
                </h3>
                <p className="text-xs text-slate-400">
                  Solve all 5 questions to earn +{doseXpReward} XP and update your monthly heatmap.
                </p>
              </div>
              <button
                onClick={() => setShowDoseModal(false)}
                className="text-xs text-slate-400 hover:text-white px-2.5 py-1 rounded-lg bg-slate-800"
              >
                Close
              </button>
            </div>

            <div className="space-y-4">
              {(dailyDose?.questions || []).map((q: any, i: number) => (
                <div key={q.id || i} className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                  <div className="flex items-center justify-between text-xs">
                    <span className="font-bold text-indigo-400">
                      Q{i + 1}. {q.subject} • {q.chapter}
                    </span>
                    <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-300">
                      {q.type} • +4 / {q.type === 'MCQ' ? '-1' : '0'} Marks
                    </span>
                  </div>

                  <div className="text-sm text-slate-100">
                    <LatexRenderer content={q.statementHtml} />
                  </div>

                  {q.type === 'MCQ' && q.options ? (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {q.options.map((opt: any) => {
                        const selected = doseAnswers[q.id] === opt.key;
                        return (
                          <button
                            key={opt.key}
                            type="button"
                            disabled={doseSubmitted}
                            onClick={() => recordDoseAnswer(q.id, opt.key)}
                            className={`text-left p-2.5 rounded-lg border text-xs flex items-center gap-2 transition-colors ${
                              selected
                                ? 'bg-indigo-600/20 border-indigo-500 text-white'
                                : 'bg-slate-900 border-slate-800 text-slate-300 hover:border-slate-700'
                            }`}
                          >
                            <span className="font-bold">{opt.key}.</span>
                            <LatexRenderer content={opt.html} />
                          </button>
                        );
                      })}
                    </div>
                  ) : (
                    <input
                      type="text"
                      placeholder="Enter numerical value..."
                      disabled={doseSubmitted}
                      value={doseAnswers[q.id] || ''}
                      onChange={(e) => recordDoseAnswer(q.id, e.target.value)}
                      className="w-full sm:w-64 bg-slate-900 border border-slate-800 rounded-lg px-3 py-2 text-xs text-white"
                    />
                  )}
                </div>
              ))}
            </div>

            {doseSubmitted && (
              <div
                className={`p-4 rounded-xl border text-xs space-y-1 ${
                  doseResult?.error
                    ? 'bg-rose-950/40 border-rose-500/40 text-rose-200'
                    : 'bg-emerald-950/40 border-emerald-500/30'
                }`}
              >
                {doseResult?.error ? (
                  <div className="font-bold">Submission failed: {doseResult.error}</div>
                ) : doseResult ? (
                  <>
                    <div className="font-bold text-emerald-300">
                      Sprint scored by the NTA engine: {doseResult.correct ?? 0}/{dailyDose?.questions?.length ?? 5}{' '}
                      correct • +{doseResult.pointsEarned ?? 0} pts
                    </div>
                    <div className="text-slate-300">
                      Weekly points total: {doseResult.weeklyPointsTotal ?? 0}. Step-by-step solutions for each
                      question are available in the PYQ Bank.
                    </div>
                  </>
                ) : (
                  <div className="text-slate-300">Scoring your sprint…</div>
                )}
              </div>
            )}

            <div className="flex justify-end gap-3 pt-4 border-t border-slate-800">
              <button
                type="button"
                onClick={() => setShowDoseModal(false)}
                className="px-4 py-2 rounded-xl bg-slate-800 text-slate-300 text-xs font-semibold"
              >
                Close
              </button>
              {!doseSubmitted && (
                <button
                  type="button"
                  disabled={doseSubmitting}
                  onClick={handleCompleteDailyDose}
                  className="px-5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
                >
                  {doseSubmitting ? 'Submitting…' : `Submit Daily Sprint & Claim +${doseXpReward} pts`}
                </button>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
