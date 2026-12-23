import React, { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  Layers,
  BookMarked,
  AlertOctagon,
  TrendingUp,
  Building2,
  RotateCw,
  CheckCircle2,
  Plus,
  Calendar,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { apiFetch, getActiveToken } from '../../lib/api';
import { LatexRenderer } from '../../components/LatexRenderer';
import { ScheduleCard } from '../../components/glass/ScheduleCard';
import { EmptyState } from '../../components/glass/EmptyState';

/**
 * Extract a readable message from an apiFetch rejection. Server errors arrive
 * as raw response text (usually a JSON envelope); without this, the UI would
 * show the entire JSON blob to the student.
 */
function friendlyApiError(err: any, fallback: string): string {
  const raw = err?.message || '';
  if (err?.name === 'AbortError' || err?.name === 'TimeoutError' || /timed out/i.test(raw)) {
    return 'The server took too long to respond. Please try again.';
  }
  if (/failed to fetch|networkerror|load failed/i.test(raw)) {
    return 'Cannot reach the server. Check your connection and try again.';
  }
  try {
    const parsed = JSON.parse(raw);
    const detail = parsed?.error?.message || parsed?.detail || parsed?.message;
    if (typeof detail === 'string' && detail) return detail;
    if (Array.isArray(detail) && detail.length > 0) {
      const first = detail[0];
      if (typeof first?.msg === 'string') return first.msg.replace(/^Value error,\s*/i, '');
    }
  } catch {
    if (raw && raw.length < 200 && !raw.trimStart().startsWith('{')) return raw;
  }
  if (/401|unauthorized|login/i.test(raw)) return 'Your session expired — sign in again.';
  return fallback;
}

export const StudentRevisionAndTools: React.FC = () => {
  const { session } = useAuth();
  const location = useLocation();
  const navigate = useNavigate();
  // Identity comes ONLY from the authenticated session — never a hardcoded
  // demo child. A fallback here queries another student's id-scoped records,
  // which the backend correctly rejects with 403.
  const studentId = session?.studentId || session?.child_id || session?.student_id || '';

  const isToolsRoute = location.pathname.includes('/tools');
  const [activeTab, setActiveTab] = useState<
    'flashcards' | 'notebooks' | 'errors' | 'predictor' | 'colleges' | 'schedule' | 'due'
  >(isToolsRoute ? 'predictor' : 'flashcards');

  useEffect(() => {
    setActiveTab(isToolsRoute ? 'predictor' : 'flashcards');
  }, [isToolsRoute]);

  // Phase 11 Personalized Schedule State — the backend pipeline is live
  // (ScheduleRequest requires analytics_id + exam_type + a FUTURE exam_date).
  const [examDate, setExamDate] = useState<string>(() => {
    const d = new Date();
    d.setDate(d.getDate() + 120);
    return d.toISOString().split('T')[0];
  });
  const [studyHours, setStudyHours] = useState<number>(4);
  const [scheduleData, setScheduleData] = useState<any>(null);
  const [generatingSchedule, setGeneratingSchedule] = useState<boolean>(false);
  const [scheduleAnalytics, setScheduleAnalytics] = useState<any[]>([]);
  const [selectedAnalyticsId, setSelectedAnalyticsId] = useState<string>('');
  const [scheduleError, setScheduleError] = useState<string | null>(null);

  // Load the student's diagnostic baselines — schedule generation is
  // personalized against one of these analytics reports.
  useEffect(() => {
    if (!studentId) {
      setScheduleAnalytics([]);
      setSelectedAnalyticsId('');
      return;
    }
    let cancelled = false;
    apiFetch(`/api/analytics/student/${encodeURIComponent(studentId)}?limit=10`)
      .then((res) => {
        const list = Array.isArray(res) ? res : [];
        if (cancelled) return;
        setScheduleAnalytics(list);
        if (list.length > 0) {
          setSelectedAnalyticsId(list[0].analytics_id || '');
        }
      })
      .catch(() => {
        if (!cancelled) setScheduleAnalytics([]);
      });
    return () => {
      cancelled = true;
    };
  }, [studentId]);

  // 3D Flashcards State
  const [fcSubject, setFcSubject] = useState<string>('Physics');
  const [fcChapter, setFcChapter] = useState<string>('all');
  const [flashcards, setFlashcards] = useState<any[]>([]);
  const [flippedCardIds, setFlippedCardIds] = useState<Record<string, boolean>>({});
  const [masteryStatus, setMasteryStatus] = useState<Record<string, string>>({});

  // Smart Notebooks & Error Notebook State
  const [notebooks, setNotebooks] = useState<any[]>([]);
  const [newNotebookTitle, setNewNotebookTitle] = useState<string>('');
  const [openNotebookId, setOpenNotebookId] = useState<string | null>(null);
  const [notebookQuestions, setNotebookQuestions] = useState<any[]>([]);
  const [notebooksLoaded, setNotebooksLoaded] = useState<boolean>(false);
  const [errorsList, setErrorsList] = useState<any[]>([]);

  // AI Rank Predictor State — per-exam scoring config so one exam's scale is
  // never applied to another (MHT-CET is out of 200, not 300/720).
  const PRED_EXAM_CONFIG: Record<
    string,
    { label: string; max: number; defaultScore: number; rankBandLabel: string }
  > = {
    jee_main: { label: 'JEE Main', max: 300, defaultScore: 218, rankBandLabel: 'Expected AIR Band' },
    jee_advanced: { label: 'JEE Advanced', max: 360, defaultScore: 240, rankBandLabel: 'Expected AIR Band' },
    neet: { label: 'NEET-UG', max: 720, defaultScore: 655, rankBandLabel: 'Expected AIR Band' },
    mht_cet: { label: 'MHT-CET (Maharashtra)', max: 200, defaultScore: 150, rankBandLabel: 'Expected State Merit Rank Band' },
  };
  const [predExam, setPredExam] = useState<string>('jee_main');
  const [predScore, setPredScore] = useState<number>(218);
  const [predMaxScore, setPredMaxScore] = useState<number>(300);
  const [predCategory, setPredCategory] = useState<string>('General');
  const [predResult, setPredResult] = useState<any>(null);
  const [predError, setPredError] = useState<string | null>(null);
  const [predLoading, setPredLoading] = useState<boolean>(false);
  const predExamCfg = PRED_EXAM_CONFIG[predExam] || PRED_EXAM_CONFIG.jee_main;
  const predScoreInvalid =
    !Number.isFinite(predScore) || predScore < 0 || predScore > predExamCfg.max;
  const [entitlements, setEntitlements] = useState<any>(null);
  const rankPredictionLocked = Boolean(entitlements && !entitlements.ai_rank_prediction);

  useEffect(() => {
    if (!studentId) {
      setEntitlements(null);
      return;
    }
    let cancelled = false;
    apiFetch('/api/hermes/entitlements')
      .then((res) => {
        if (!cancelled) setEntitlements(res);
      })
      .catch(() => {
        if (!cancelled) setEntitlements(null);
      });
    return () => {
      cancelled = true;
    };
  }, [studentId]);

  // College Cutoffs State
  const [collegeExam, setCollegeExam] = useState<string>('');
  const [colleges, setColleges] = useState<any[]>([]);
  // MHT-CET cutoff explorer state — CAP cutoffs are percentile-based and
  // category/round/year-specific, unlike the JEE/NEET rank cutoffs.
  const [mhtCategory, setMhtCategory] = useState<string>('OPEN');
  const [mhtRound, setMhtRound] = useState<string>('');
  const [mhtYear, setMhtYear] = useState<string>('');
  const [mhtPercentile, setMhtPercentile] = useState<string>('');

  const loadFlashcards = async () => {
    try {
      const res = await apiFetch(
        `/api/rfc/subject/${encodeURIComponent(fcSubject)}/chapter/${encodeURIComponent(fcChapter)}/cards`
      );
      setFlashcards(res?.cards || []);
    } catch (e) {
      console.error(e);
    }
  };

  const loadNotebooksAndErrors = async () => {
    if (!session?.token) {
      setNotebooks([]);
      setErrorsList([]);
      setNotebooksLoaded(true);
      return;
    }
    // Both endpoints derive the student from the verified JWT. Fetch them
    // independently so a failing error-notebook call never blocks or wipes
    // the Smart Notebooks list.
    const [nbResult, errResult] = await Promise.allSettled([
      apiFetch(`/api/notebook`),
      apiFetch(`/api/notebook/errors`),
    ]);
    if (nbResult.status === 'fulfilled') {
      setNotebooks(nbResult.value?.notebooks || []);
      setNotebookError(null);
    } else {
      setNotebookError(
        friendlyApiError(nbResult.reason, 'Could not load notebooks. Check your connection and refresh.')
      );
    }
    if (errResult.status === 'fulfilled') {
      // /api/notebook/errors returns a paginated { items } list
      setErrorsList(errResult.value?.items || errResult.value?.errors || []);
    }
    setNotebooksLoaded(true);
  };

  const loadColleges = async () => {
    try {
      // Pipe the predicted AIR + category so branches return isEligible flags
      const params = new URLSearchParams();
      if (collegeExam) params.set('exam', collegeExam.toLowerCase());
      if (collegeExam === 'MHT_CET') {
        params.set('category', mhtCategory);
        const pct = parseFloat(mhtPercentile);
        if (Number.isFinite(pct) && pct >= 0 && pct <= 100) {
          params.set('studentPercentile', String(pct));
        }
      } else {
        params.set('category', predCategory);
        if (predResult?.predictedAIR) params.set('studentAir', String(predResult.predictedAIR));
      }
      const res = await apiFetch(`/api/ai-hub/colleges/cutoffs?${params.toString()}`);
      setColleges(res?.colleges || []);
    } catch (e) {
      console.error(e);
    }
  };

  useEffect(() => {
    loadFlashcards();
  }, [fcSubject, fcChapter]);

  useEffect(() => {
    loadNotebooksAndErrors();
    // After a network drop / resume (ERR_NETWORK_CHANGED), refresh the list
    // once connectivity returns so a stale offline banner does not linger.
    const handleOnline = () => {
      if (getActiveToken()) void loadNotebooksAndErrors();
    };
    window.addEventListener('online', handleOnline);
    return () => window.removeEventListener('online', handleOnline);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [studentId]);

  useEffect(() => {
    loadColleges();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [collegeExam, predResult, predCategory, mhtCategory, mhtPercentile]);

  // Rank Predictor → Cutoff Explorer: an MHT-CET prediction pre-fills the
  // percentile comparison input (the student can still edit it manually).
  useEffect(() => {
    if (predResult?.exam === 'mht_cet' && predResult?.predictedPercentile != null) {
      setMhtPercentile(String(predResult.predictedPercentile));
    }
  }, [predResult]);

  const handleMarkFlashcard = async (cardId: string, status: 'KNOWN' | 'REVIEW_AGAIN') => {
    setMasteryStatus((prev) => ({ ...prev, [cardId]: status }));
    try {
      await apiFetch(`/api/rfc/mastery`, {
        method: 'POST',
        body: JSON.stringify({
          cardId,
          masteryLevel: status === 'KNOWN' ? 'mastered' : 'needs_revision',
        }),
      });
    } catch (e) {
      console.error(e);
    }
  };

  const [notebookError, setNotebookError] = useState<string | null>(null);
  const [notebookSuccess, setNotebookSuccess] = useState<string | null>(null);
  const [notebookSaving, setNotebookSaving] = useState<boolean>(false);

  const handleCreateNotebook = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newNotebookTitle.trim() || notebookSaving) return;
    console.info('[SmartNotebook] submit', {
      title: newNotebookTitle.trim(),
      role: session?.role,
      hasToken: Boolean(session?.token),
    });
    if (!session?.token) {
      setNotebookSuccess(null);
      setNotebookError('Sign in as a student to create a Smart Notebook.');
      return;
    }
    const title = newNotebookTitle.trim();
    const controller = new AbortController();
    const timeoutId = window.setTimeout(() => controller.abort(), 20000);
    setNotebookSaving(true);
    setNotebookError(null);
    setNotebookSuccess(null);
    try {
      const created = await apiFetch(`/api/notebook`, {
        method: 'POST',
        signal: controller.signal,
        body: JSON.stringify({
          title,
          colorHex: 'var(--color-primary-strong)',
          subjectId: fcSubject.toLowerCase(),
        }),
      });
      if (!created?.notebookId) {
        throw new Error('The server did not return the created notebook. Please try again.');
      }
      console.info('[SmartNotebook] created', created.notebookId);
      setNewNotebookTitle('');
      setNotebooks((prev) => {
        if (prev.some((n) => n.notebookId === created.notebookId)) return prev;
        return [created, ...prev];
      });
      setNotebookSuccess(`Notebook "${created.title || title}" created successfully.`);
      // Revalidate against Firestore in the background; a slow reload must
      // never undo the immediate list update above.
      void loadNotebooksAndErrors();
    } catch (err: any) {
      console.error('[SmartNotebook] create failed', err);
      setNotebookError(friendlyApiError(err, 'Failed to create the notebook. Please try again.'));
    } finally {
      window.clearTimeout(timeoutId);
      setNotebookSaving(false);
    }
  };

  const handleResolveError = async (errorId: string) => {
    if (!studentId) return;
    await apiFetch(
      `/api/notebook/errors/${encodeURIComponent(errorId)}/resolve?studentId=${encodeURIComponent(studentId)}`,
      { method: 'POST' }
    );
    loadNotebooksAndErrors();
  };

  const handlePredictRank = async (e: React.FormEvent) => {
    e.preventDefault();
    if (predScoreInvalid) {
      setPredError(
        `Enter a valid ${predExamCfg.label} score between 0 and ${predExamCfg.max}.`
      );
      return;
    }
    if (rankPredictionLocked) {
      setPredError("'AI rank prediction' is a Premium feature. A parent can upgrade from the Parent Portal → Billing tab.");
      return;
    }
    setPredLoading(true);
    setPredError(null);
    try {
      const res = await apiFetch(`/api/ai-hub/rank/predict`, {
        method: 'POST',
        body: JSON.stringify({
          exam: predExam,
          rawMarks: Number(predScore),
          maxMarks: Number(predMaxScore),
          category: predCategory,
          shiftDifficulty: 'moderate',
        }),
      });
      setPredResult(res);
      setCollegeExam(predExam.toUpperCase());
    } catch (err: any) {
      setPredResult(null);
      const cleanMsg = String(err?.message || '').replace(/^HTTP \d+:\s*/, '');
      setPredError(
        err?.message?.includes('422')
          ? `The server rejected the score — check it is within 0–${predExamCfg.max} for ${predExamCfg.label}.`
          : cleanMsg || 'Rank prediction failed. Please try again.'
      );
    } finally {
      setPredLoading(false);
    }
  };

  const handleGenerateSchedule = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedAnalyticsId) {
      setScheduleError(
        'No diagnostic baseline found for this account. Complete a diagnostic test first — the schedule is personalized from its analytics.'
      );
      return;
    }
    const baseline = scheduleAnalytics.find((a: any) => a.analytics_id === selectedAnalyticsId);
    const examType = baseline?.overview?.exam_type || 'JEE_MAIN';
    setGeneratingSchedule(true);
    setScheduleError(null);
    try {
      const res = await apiFetch(`/api/schedule/generate`, {
        method: 'POST',
        body: JSON.stringify({
          student_id: studentId,
          analytics_id: selectedAnalyticsId,
          exam_type: examType,
          exam_date: examDate,
          daily_study_hours: Number(studyHours),
        }),
      });
      setScheduleData(res);
    } catch (err: any) {
      setScheduleError(
        err?.message?.includes('Analytics not found')
          ? 'The selected baseline report no longer exists. Pick another diagnostic or retake the test.'
          : err?.message || 'Schedule generation failed. Please try again.'
      );
    } finally {
      setGeneratingSchedule(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* Header & 6-Tab Switcher */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
            <Layers className="w-6 h-6 text-indigo-400" />
            3D Flashcards, Smart & Error Notebooks & Rank Predictor
          </h1>
          <p className="text-xs text-slate-400 mt-0.5">
            Active spaced-repetition flashcards, automated mistake ledger, and JoSAA/MCC cutoff intelligence
          </p>
        </div>

        <div className="flex flex-wrap gap-1.5 bg-slate-900 p-1.5 rounded-xl border border-slate-800">
          <button
            onClick={() => setActiveTab('due')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'due' ? 'bg-emerald-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Due Revision
          </button>
          <button
            onClick={() => setActiveTab('flashcards')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'flashcards' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            3D Flashcards ({flashcards.length})
          </button>
          <button
            onClick={() => setActiveTab('notebooks')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'notebooks' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Smart Notebooks ({notebooks.length})
          </button>
          <button
            onClick={() => setActiveTab('errors')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'errors' ? 'bg-rose-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Error Notebook ({errorsList.length})
          </button>
          <button
            onClick={() => setActiveTab('predictor')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'predictor' ? 'bg-emerald-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            AI Rank Predictor
          </button>
          <button
            onClick={() => setActiveTab('colleges')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'colleges' ? 'bg-purple-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            IIT/NIT/AIIMS Cutoffs
          </button>
          <button
            onClick={() => setActiveTab('schedule')}
            className={`px-3.5 py-2 rounded-lg text-[13px] font-semibold whitespace-nowrap shrink-0 cursor-pointer ${
              activeTab === 'schedule' ? 'bg-sky-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            Personalized Study Schedule
          </button>
        </div>
      </div>

      {/* F068: Due-for-Revision panel backed by the durable revision endpoints */}
      {activeTab === 'due' && (
        <DueRevisionPanel studentId={studentId} onBrowseFlashcards={() => setActiveTab('flashcards')} />
      )}

      {/* TAB 1: Interactive 3D Flip Revision Flashcards */}
      {activeTab === 'flashcards' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-2">
            {['Physics', 'Chemistry', 'Mathematics', 'Biology'].map((subj) => (
              <button
                key={subj}
                onClick={() => setFcSubject(subj)}
                className={`px-4 py-2 rounded-xl text-xs font-bold cursor-pointer ${
                  fcSubject === subj
                    ? 'bg-indigo-600 text-white'
                    : 'bg-slate-900 border border-slate-800 text-slate-400 hover:text-white'
                }`}
              >
                {subj} Deck
              </button>
            ))}
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-4">
            {flashcards.map((card: any) => {
              const isFlipped = Boolean(flippedCardIds[card.cardId]);
              const status = masteryStatus[card.cardId];
              return (
                <div
                  key={card.cardId}
                  className="rounded-2xl bg-slate-900 border border-slate-800 p-5 flex flex-col justify-between min-h-[240px]"
                >
                  <div>
                    <div className="flex items-center justify-between text-[11px] mb-3">
                      <span className="px-2.5 py-0.5 rounded-full bg-indigo-500/20 text-indigo-300 font-bold">
                        {card.subjectId || card.subject} • {card.chapterName || card.chapter}
                      </span>
                      <button
                        type="button"
                        onClick={() =>
                          setFlippedCardIds((prev) => ({ ...prev, [card.cardId]: !prev[card.cardId] }))
                        }
                        className="text-slate-400 hover:text-white flex items-center gap-1 cursor-pointer"
                      >
                        <RotateCw className="w-3.5 h-3.5" /> Flip Card
                      </button>
                    </div>

                    <div
                      onClick={() =>
                        setFlippedCardIds((prev) => ({ ...prev, [card.cardId]: !prev[card.cardId] }))
                      }
                      className={`p-4 rounded-xl border cursor-pointer transition-all min-h-[115px] flex flex-col justify-center ${
                        isFlipped
                          ? 'bg-emerald-950/30 border-emerald-500/40 text-emerald-100'
                          : 'bg-slate-950 border-slate-800 text-white'
                      }`}
                    >
                      <div className="text-[10px] font-bold uppercase tracking-wider text-slate-400 mb-1">
                        {isFlipped ? 'Back (Formula / Derivation)' : 'Front (Concept Prompt — Click to Flip)'}
                      </div>
                      <div className="text-sm leading-relaxed">
                        <LatexRenderer
                          content={
                            isFlipped
                              ? `${card.backFormulaHtml || card.back || ''}${
                                  card.keyTakeaways ? `\n\n**Key takeaways:** ${card.keyTakeaways}` : ''
                                }`
                              : card.frontText || card.front || ''
                          }
                        />
                      </div>
                      {!isFlipped && card.userMasteryLevel && (
                        <div className="text-[10px] mt-2 text-slate-500">
                          Mastery: {card.userMasteryLevel}
                        </div>
                      )}
                    </div>
                  </div>

                  <div className="flex items-center justify-between gap-2 pt-4 mt-3 border-t border-slate-800">
                    <button
                      type="button"
                      onClick={() => handleMarkFlashcard(card.cardId, 'KNOWN')}
                      className={`flex-1 py-1.5 rounded-lg text-xs font-bold cursor-pointer ${
                        status === 'KNOWN'
                          ? 'bg-emerald-600 text-white'
                          : 'bg-slate-800 text-emerald-400 hover:bg-slate-700'
                      }`}
                    >
                      ✓ Got It (Known)
                    </button>
                    <button
                      type="button"
                      onClick={() => handleMarkFlashcard(card.cardId, 'REVIEW_AGAIN')}
                      className={`flex-1 py-1.5 rounded-lg text-xs font-bold cursor-pointer ${
                        status === 'REVIEW_AGAIN'
                          ? 'bg-amber-600 text-white'
                          : 'bg-slate-800 text-amber-400 hover:bg-slate-700'
                      }`}
                    >
                      ↻ Review Again
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        </div>
      )}

      {/* TAB 2: Smart Notebooks */}
      {activeTab === 'notebooks' && (
        <div className="space-y-5">
          <form onSubmit={handleCreateNotebook} className="flex flex-wrap gap-2 max-w-lg">
            <input
              type="text"
              value={newNotebookTitle}
              onChange={(e) => {
                setNewNotebookTitle(e.target.value);
                if (notebookSuccess) setNotebookSuccess(null);
              }}
              placeholder="Create custom Smart Notebook (e.g., Organic Named Reactions)..."
              maxLength={100}
              className="flex-1 bg-slate-900 border border-slate-800 rounded-xl px-4 py-2 text-xs text-white"
            />
            <button
              type="submit"
              disabled={notebookSaving || !newNotebookTitle.trim()}
              className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold flex items-center gap-1 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
            >
              <Plus className="w-4 h-4" /> {notebookSaving ? 'Creating...' : 'Create Notebook'}
            </button>
          </form>
          {notebookSuccess && (
            <div
              role="status"
              className="p-3 rounded-xl bg-emerald-500/15 border border-emerald-500/30 text-xs text-emerald-300 max-w-lg"
            >
              {notebookSuccess}
            </div>
          )}
          {notebookError && (
            <div
              role="alert"
              className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300 max-w-lg"
            >
              {notebookError}
            </div>
          )}

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {notebooks.length === 0 && (
              <div className="col-span-2 p-8 text-center text-xs text-slate-500">
                {notebooksLoaded
                  ? 'No notebooks yet — create one and bookmark PYQs into it from the PYQ Bank.'
                  : 'Loading notebooks...'}
              </div>
            )}
            {notebooks.map((nb: any) => (
              <div key={nb.notebookId} className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3">
                <div className="flex items-center justify-between">
                  <h3 className="text-base font-bold text-white flex items-center gap-2">
                    <BookMarked className="w-4 h-4" style={{ color: nb.colorHex || 'var(--color-primary-strong)' }} />
                    {nb.title}
                  </h3>
                  <div className="flex items-center gap-3">
                    <span className="text-xs text-slate-400">{nb.questionCount} Saved Questions</span>
                    <button
                      type="button"
                      onClick={() => {
                        if (openNotebookId === nb.notebookId) {
                          setOpenNotebookId(null);
                          return;
                        }
                        apiFetch(`/api/notebook/${encodeURIComponent(nb.notebookId)}/questions`)
                          .then((res) => {
                            setNotebookQuestions(res?.questions || []);
                            setOpenNotebookId(nb.notebookId);
                          })
                          .catch(console.error);
                      }}
                      className="text-xs font-bold text-indigo-400 hover:text-indigo-300 cursor-pointer"
                    >
                      {openNotebookId === nb.notebookId ? 'Hide ▲' : 'View ▼'}
                    </button>
                  </div>
                </div>

                {openNotebookId === nb.notebookId && (
                  <div className="space-y-2">
                    {notebookQuestions.length === 0 && (
                      <div className="p-4 text-center text-xs text-slate-500">No questions saved in this notebook yet.</div>
                    )}
                    {notebookQuestions.map((sq: any) => (
                      <div key={sq.questionId} className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs space-y-1">
                        <div className="font-bold text-indigo-400">
                          {sq.exam} {sq.year} • {sq.subject} • {sq.chapter}
                        </div>
                        <div className="text-slate-200">
                          <LatexRenderer content={sq.statementHtml} />
                        </div>
                        {sq.studentNote && <div className="text-[11px] text-amber-300">Note: {sq.studentNote}</div>}
                      </div>
                    ))}
                  </div>
                )}
              </div>
            ))}
          </div>
        </div>
      )}

      {/* TAB 3: Automated Error Notebook */}
      {activeTab === 'errors' && (
        <div className="space-y-4">
          <div className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3">
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <AlertOctagon className="w-5 h-5 text-rose-400" />
              Automated Mistake & Negative-Marking Ledger
            </h2>
            <p className="text-xs text-slate-400">
              Every wrong or unattempted question in Custom Tests is automatically captured here until you resolve it.
            </p>

            <div className="space-y-3 pt-2">
              {errorsList.length === 0 && (
                <div className="p-6 text-center text-xs text-slate-500">
                  No logged errors — mistakes from PYQ practice and custom tests appear here automatically.
                </div>
              )}
              {errorsList.map((err: any) => (
                <div
                  key={err.errorId}
                  className="p-4 rounded-xl bg-slate-950 border border-slate-800 flex flex-col sm:flex-row sm:items-center justify-between gap-4"
                >
                  <div className="space-y-1">
                    <div className="flex items-center gap-2 text-xs">
                      <span
                        className={`px-2 py-0.5 rounded font-bold ${
                          err.isMastered
                            ? 'bg-emerald-500/20 text-emerald-300'
                            : 'bg-rose-500/20 text-rose-300'
                        }`}
                      >
                        {err.isMastered ? 'RESOLVED' : (err.mistakeType || 'CONCEPTUAL_ERROR').toUpperCase()}
                      </span>
                      <span className="text-slate-400">
                        {err.subject} • {err.chapter} • from {err.testName}
                      </span>
                    </div>
                    <div className="text-sm text-white">
                      <LatexRenderer content={err.questionText} />
                    </div>
                    <div className="text-xs text-slate-400">
                      Your Answer: <strong className="text-rose-400">{err.studentSelectedOption || '—'}</strong> • Official Key:{' '}
                      <strong className="text-emerald-400">{err.correctOption}</strong>
                      {err.attemptCount > 1 ? ` • ${err.attemptCount} attempts` : ''}
                    </div>
                  </div>

                  {!err.isMastered ? (
                    <button
                      onClick={() => handleResolveError(err.errorId)}
                      className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold shrink-0 cursor-pointer"
                    >
                      Mark Mastered & Resolved (+10 pts)
                    </button>
                  ) : (
                    <span className="text-xs font-bold text-emerald-400 flex items-center gap-1 shrink-0">
                      <CheckCircle2 className="w-4 h-4" /> Remediated
                    </span>
                  )}
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* TAB 4: AI Rank & Percentile Predictor */}
      {activeTab === 'predictor' && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <form
            onSubmit={handlePredictRank}
            className="lg:col-span-5 rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4"
          >
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <TrendingUp className="w-5 h-5 text-emerald-400" />
              AI Rank & College Predictor
            </h2>

            <div>
              <label className="block text-xs text-slate-400 mb-1">Exam</label>
              <select
                value={predExam}
                onChange={(e) => {
                  const cfg = PRED_EXAM_CONFIG[e.target.value] || PRED_EXAM_CONFIG.jee_main;
                  setPredExam(e.target.value);
                  setPredMaxScore(cfg.max);
                  setPredScore(cfg.defaultScore);
                  setPredResult(null);
                  setPredError(null);
                }}
                className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
              >
                <option value="jee_main">JEE Main (Out of 300)</option>
                <option value="jee_advanced">JEE Advanced (Out of 360)</option>
                <option value="neet">NEET-UG (Out of 720)</option>
                <option value="mht_cet">MHT-CET (Out of 200)</option>
              </select>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs text-slate-400 mb-1">
                  Mock-Test Score <span className="text-slate-500">(out of {predExamCfg.max})</span>
                </label>
                <input
                  type="number"
                  min={0}
                  max={predExamCfg.max}
                  value={predScore}
                  onChange={(e) => setPredScore(Number(e.target.value))}
                  className={`w-full bg-slate-950 border rounded-xl px-3 py-2 text-xs text-white ${
                    predScoreInvalid ? 'border-rose-500' : 'border-slate-800'
                  }`}
                />
                {predScoreInvalid && (
                  <p className="text-[11px] text-rose-400 mt-1">
                    Score must be between 0 and {predExamCfg.max} for {predExamCfg.label}.
                  </p>
                )}
              </div>
              <div>
                <label className="block text-xs text-slate-400 mb-1">Category</label>
                <select
                  value={predCategory}
                  onChange={(e) => setPredCategory(e.target.value)}
                  className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                >
                  <option value="General">OPEN / General</option>
                  <option value="OBC-NCL">OBC-NCL</option>
                  <option value="EWS">Gen-EWS</option>
                  <option value="SC">SC</option>
                  <option value="ST">ST</option>
                </select>
              </div>
            </div>

            {rankPredictionLocked && (
              <div className="p-3 rounded-xl bg-amber-500/10 border border-amber-500/30 text-[11px] text-amber-200 leading-relaxed space-y-2">
                <div>
                  <span className="font-bold text-amber-300">Premium feature:</span> AI Rank Prediction requires the Premium plan — you can view plans here or ask a parent to upgrade.
                </div>
                <Link to="/student/subscription" className="inline-flex items-center gap-1 font-bold text-purple-300 hover:text-purple-200 underline">
                  View Subscription &amp; Plans →
                </Link>
              </div>
            )}
            <button
              type="submit"
              disabled={predLoading || predScoreInvalid || rankPredictionLocked}
              className="w-full py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 disabled:opacity-50 disabled:cursor-not-allowed text-white text-xs font-extrabold cursor-pointer"
            >
              {predLoading
                ? 'Predicting…'
                : rankPredictionLocked
                ? '🔒 Premium Feature — AI Rank Prediction'
                : 'Predict All-India Rank & Eligible Colleges'}
            </button>
          </form>

          <div className="lg:col-span-7 rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4">
            {predError && (
              <div
                role="alert"
                className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300"
              >
                {predError}
              </div>
            )}
            {predResult ? (
              <>
                <div className="text-xs text-slate-400">
                  <span className="font-bold text-white">{predExamCfg.label}</span> • Mock score{' '}
                  <span className="font-bold text-white">
                    {predScore} / {predExamCfg.max}
                  </span>{' '}
                  • Category <span className="font-bold text-white">{predCategory}</span>
                </div>
                <div className="grid grid-cols-3 gap-3">
                  <div className="p-4 rounded-xl bg-slate-950 border border-slate-800">
                    <div className="text-xs text-slate-400">Predicted Percentile</div>
                    <div className="text-xl font-black text-emerald-400 mt-1">
                      {predResult.predictedPercentile}%ile
                    </div>
                  </div>
                  <div className="p-4 rounded-xl bg-slate-950 border border-slate-800">
                    <div className="text-xs text-slate-400">
                      {predResult.rankMetric === 'state_merit_rank'
                        ? predExamCfg.rankBandLabel
                        : 'Expected AIR Band'}
                    </div>
                    <div className="text-xl font-black text-white mt-1">
                      #{predResult.predictedRankRange?.min} – #{predResult.predictedRankRange?.max}
                    </div>
                  </div>
                  <div className="p-4 rounded-xl bg-slate-950 border border-slate-800">
                    <div className="text-xs text-slate-400">
                      {predResult.rankMetric === 'state_merit_rank' ? 'Category Merit Rank' : 'Category Rank'}
                    </div>
                    <div className="text-xl font-black text-indigo-400 mt-1">
                      #{predResult.categoryRank}
                    </div>
                  </div>
                </div>

                <div className="space-y-2">
                  <div className="text-xs font-bold text-slate-300">
                    {predResult.rankMetric === 'state_merit_rank'
                      ? 'Eligible Institutes (verified CAP cutoff data):'
                      : 'Top Eligible JoSAA / MCC Institutes:'}
                  </div>
                  {(predResult.eligibleColleges || []).length > 0 ? (
                    (predResult.eligibleColleges || []).map((c: any, idx: number) => (
                      <div
                        key={idx}
                        className="p-3 rounded-xl bg-slate-950 border border-slate-800 flex items-center justify-between text-xs"
                      >
                        <div>
                          <div className="font-bold text-white">{c.institute}</div>
                          <div className="text-slate-400">{c.branch}</div>
                        </div>
                        <span className="px-2.5 py-1 rounded bg-emerald-500/15 text-emerald-300 font-bold">
                          Closing Rank #{c.closingRank}
                        </span>
                      </div>
                    ))
                  ) : (
                    <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-400">
                      No institutes in the verified cutoff dataset match this predicted rank for{' '}
                      {predExamCfg.label} ({predCategory}). This is shown honestly instead of
                      inventing recommendations.
                    </div>
                  )}
                </div>

                {(predResult.referenceInstitutes || []).length > 0 && (
                  <div className="space-y-2">
                    <div className="text-xs font-bold text-slate-300">
                      Maharashtra Institutes Accepting MHT-CET (verify CAP cutoffs officially):
                    </div>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                      {predResult.referenceInstitutes.map((r: any, idx: number) => (
                        <div
                          key={idx}
                          className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs"
                        >
                          <div className="font-bold text-white">{r.name}</div>
                          <div className="text-slate-400">
                            {r.city} • {r.type}
                          </div>
                        </div>
                      ))}
                    </div>
                  </div>
                )}

                <div className="p-3 rounded-xl bg-amber-500/10 border border-amber-500/30 text-[11px] text-amber-200 leading-relaxed">
                  {predResult.disclaimer ||
                    'This prediction is a statistical estimate, not an official result.'}
                </div>
              </>
            ) : (
              !predError && (
                <div className="text-xs text-slate-400">
                  Submit your expected mock score on the left to compute All-India Rank and institute eligibility.
                </div>
              )
            )}
          </div>
        </div>
      )}

      {/* TAB 5: IIT / NIT / AIIMS / MHT-CET Cutoff Explorer */}
      {activeTab === 'colleges' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-2">
            {[
              { code: '', label: 'All Institutes' },
              { code: 'JEE_ADVANCED', label: 'IITs (JEE Advanced)' },
              { code: 'JEE_MAIN', label: 'NITs / IIITs (JEE Main)' },
              { code: 'NEET', label: 'AIIMS / Medical (NEET-UG)' },
              { code: 'MHT_CET', label: 'MHT-CET Colleges' },
            ].map((item) => (
              <button
                key={item.code}
                onClick={() => setCollegeExam(item.code)}
                className={`px-3.5 py-2 rounded-xl text-xs font-bold cursor-pointer ${
                  collegeExam === item.code
                    ? 'bg-purple-600 text-white'
                    : 'bg-slate-900 border border-slate-800 text-slate-400 hover:text-white'
                }`}
              >
                {item.label}
              </button>
            ))}
          </div>

          {collegeExam === 'MHT_CET' && (
            <div className="rounded-2xl bg-slate-900 border border-slate-800 p-4 space-y-3">
              <div className="text-xs font-bold text-slate-300">
                MHT-CET CAP Cutoff Filters — compare your percentile against verified historical records
              </div>
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
                <div>
                  <label className="block text-[11px] text-slate-400 mb-1">Your MHT-CET Percentile</label>
                  <input
                    type="number"
                    min={0}
                    max={100}
                    step={0.01}
                    value={mhtPercentile}
                    onChange={(e) => setMhtPercentile(e.target.value)}
                    placeholder="e.g. 99.25"
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  />
                </div>
                <div>
                  <label className="block text-[11px] text-slate-400 mb-1">Category</label>
                  <select
                    value={mhtCategory}
                    onChange={(e) => setMhtCategory(e.target.value)}
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  >
                    {['OPEN', 'OBC', 'SC', 'ST', 'EWS', 'VJ-DT', 'NT'].map((c) => (
                      <option key={c} value={c}>{c}</option>
                    ))}
                  </select>
                </div>
                <div>
                  <label className="block text-[11px] text-slate-400 mb-1">CAP Round</label>
                  <select
                    value={mhtRound}
                    onChange={(e) => setMhtRound(e.target.value)}
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  >
                    <option value="">All Rounds</option>
                    <option value="CAP Round I">CAP Round I</option>
                    <option value="CAP Round II">CAP Round II</option>
                    <option value="CAP Round III">CAP Round III</option>
                  </select>
                </div>
                <div>
                  <label className="block text-[11px] text-slate-400 mb-1">Admission Year</label>
                  <select
                    value={mhtYear}
                    onChange={(e) => setMhtYear(e.target.value)}
                    className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                  >
                    <option value="">All Years</option>
                    {[...new Set(
                      colleges.flatMap((c: any) =>
                        (c.branches || []).flatMap((b: any) =>
                          (b.mhtCetCutoffs || []).map((r: any) => String(r.year))
                        )
                      )
                    )]
                      .sort()
                      .reverse()
                      .map((y) => (
                        <option key={y} value={y}>{y}</option>
                      ))}
                  </select>
                </div>
              </div>
              <p className="text-[10px] text-slate-500 leading-relaxed">
                Quotas shown per record (Maharashtra State CAP seats). Eligibility is an estimate from
                historical cutoffs — it is not an admission guarantee. Records without verified data
                show &quot;Data unavailable&quot;.
              </p>
            </div>
          )}

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {colleges.length === 0 && (
              <div className="col-span-2 p-8 text-center text-xs text-slate-500">
                No institutes found for this filter.
              </div>
            )}
            {colleges.map((col: any) =>
              col.exam === 'mht_cet' ? (
                <div key={col.id} className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3">
                  <div className="flex items-center justify-between text-xs">
                    <span className="px-2.5 py-0.5 rounded-full bg-purple-500/20 text-purple-300 font-bold uppercase">
                      MHT-CET • {col.instituteType || 'Maharashtra'}
                    </span>
                    <span className="text-slate-400">{col.city}, {col.state}</span>
                  </div>
                  <h3 className="text-base font-bold text-white flex items-center gap-2">
                    <Building2 className="w-4 h-4 text-purple-400 shrink-0" />
                    {col.name}
                  </h3>
                  {col.dataNote && (
                    <p className="text-[10px] text-slate-500 leading-relaxed">{col.dataNote}</p>
                  )}
                  <div className="space-y-2">
                    {(col.branches || []).map((br: any) => {
                      const records = (br.mhtCetCutoffs || []).filter(
                        (r: any) =>
                          String(r.category).toUpperCase() === mhtCategory.toUpperCase() &&
                          (!mhtRound || r.round === mhtRound) &&
                          (!mhtYear || String(r.year) === mhtYear)
                      );
                      return (
                        <div
                          key={br.branchCode}
                          className={`p-3 rounded-xl border text-xs space-y-2 ${
                            br.isEligible === true
                              ? 'bg-emerald-950/30 border-emerald-500/30'
                              : 'bg-slate-950 border-slate-800'
                          }`}
                        >
                          <div className="flex items-center justify-between gap-3">
                            <div className="font-bold text-white">
                              {br.branchName}{' '}
                              <span className="text-slate-500 font-semibold">({br.branchCode})</span>
                            </div>
                            {br.isEligible !== null && br.isEligible !== undefined && (
                              <span
                                className={`px-2.5 py-1 rounded-lg font-bold shrink-0 ${
                                  br.isEligible
                                    ? 'bg-emerald-500/20 text-emerald-300'
                                    : 'bg-slate-800 text-slate-400'
                                }`}
                              >
                                {br.isEligible ? 'Meets historical cutoff (est.)' : 'Below historical cutoff'}
                              </span>
                            )}
                          </div>
                          {records.length === 0 ? (
                            <div className="text-[11px] text-slate-500 italic">
                              Data unavailable for {mhtCategory}
                              {mhtRound ? ` • ${mhtRound}` : ''}
                              {mhtYear ? ` • ${mhtYear}` : ''} — verified records have not been imported
                              for this selection.
                            </div>
                          ) : (
                            <div className="space-y-1.5">
                              {records.map((r: any, i: number) => (
                                <div
                                  key={i}
                                  className="flex flex-wrap items-center gap-x-3 gap-y-1 text-[11px] text-slate-300"
                                >
                                  <span className="font-bold text-white">{r.year}</span>
                                  <span>{r.round}</span>
                                  <span className="px-1.5 py-0.5 rounded bg-indigo-500/15 text-indigo-300 font-semibold">
                                    {r.category}
                                  </span>
                                  <span className="px-1.5 py-0.5 rounded bg-slate-800 text-slate-400">
                                    {r.quota === 'MH_STATE' ? 'MH State (CAP)' : r.quota}
                                  </span>
                                  <span>
                                    Closing:{' '}
                                    <span className="font-bold text-purple-300">
                                      {r.closingPercentile != null
                                        ? `${r.closingPercentile}%ile`
                                        : r.closingMeritNumber != null
                                        ? `Merit #${r.closingMeritNumber}`
                                        : 'Data unavailable'}
                                    </span>
                                  </span>
                                  <span className="text-slate-500">
                                    Opening:{' '}
                                    {r.openingPercentile != null ? `${r.openingPercentile}%ile` : 'Data unavailable'}
                                  </span>
                                  <a
                                    href={r.source}
                                    target="_blank"
                                    rel="noreferrer"
                                    className="text-sky-400 hover:underline"
                                    title={r.sourceNote}
                                  >
                                    Source ↗
                                  </a>
                                </div>
                              ))}
                            </div>
                          )}
                        </div>
                      );
                    })}
                  </div>
                </div>
              ) : (
              <div key={col.id} className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3">
                <div className="flex items-center justify-between text-xs">
                  <span className="px-2.5 py-0.5 rounded-full bg-purple-500/20 text-purple-300 font-bold uppercase">
                    {col.exam} • NIRF #{col.nirfRank ?? '—'}
                  </span>
                  <span className="text-slate-400">{col.city}, {col.state}</span>
                </div>
                <h3 className="text-base font-bold text-white flex items-center gap-2">
                  <Building2 className="w-4 h-4 text-purple-400 shrink-0" />
                  {col.name}
                </h3>
                <div className="space-y-2">
                  {(col.branches || []).map((br: any) => (
                    <div
                      key={br.branchCode}
                      className={`p-3 rounded-xl border text-xs flex items-center justify-between gap-3 ${
                        br.isEligible ? 'bg-emerald-950/30 border-emerald-500/30' : 'bg-slate-950 border-slate-800'
                      }`}
                    >
                      <div>
                        <div className="font-bold text-white">
                          {br.branchName}{' '}
                          <span className="text-slate-500 font-semibold">({br.branchCode})</span>
                        </div>
                        <div className="text-[11px] text-slate-400">
                          {predCategory} closing rank: #{br.cutoffForCategory?.toLocaleString?.() ?? br.cutoffForCategory ?? '—'} • Seats: {br.seats}
                        </div>
                      </div>
                      <span
                        className={`px-2.5 py-1 rounded-lg font-bold shrink-0 ${
                          br.isEligible ? 'bg-emerald-500/20 text-emerald-300' : 'bg-slate-800 text-slate-400'
                        }`}
                      >
                        {br.isEligible ? 'Eligible' : 'Out of Range'}
                      </span>
                    </div>
                  ))}
                </div>
              </div>
              )
            )}
          </div>
        </div>
      )}

      {/* TAB 6: Personalized AI Study Schedule (Phase 11 & Gap #6) */}
      {activeTab === 'schedule' && (
        <div className="space-y-6">
          <div className="flex flex-wrap items-center justify-between gap-4 p-4 rounded-2xl bg-sky-500/10 border border-sky-500/20">
            <div>
              <h4 className="text-sm font-extrabold text-white flex items-center gap-2">
                <Calendar className="w-4 h-4 text-sky-400" />
                Dedicated Study Schedule Portal
              </h4>
              <p className="text-xs text-slate-300 mt-0.5">
                View your complete week calendar, day assignments, milestone targets, and mark day completion
              </p>
            </div>
            <button
              onClick={() => navigate('/student/schedule')}
              className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold text-xs cursor-pointer transition-all flex items-center gap-1.5 shadow-lg shadow-sky-500/20"
            >
              <span>Open Dedicated Schedule →</span>
            </button>
          </div>
          <div className="p-4 rounded-xl bg-sky-950/30 border border-sky-500/30 text-xs text-sky-200 space-y-1">
            <div className="font-bold text-sky-300">Live AI schedule pipeline</div>
            <p className="leading-relaxed">
              Generation runs on the backend against your selected diagnostic baseline (Gemini, with a
              deterministic priority-based fallback) and saves the plan to your account. The same schedule
              appears in the Parent Portal and the dedicated schedule viewer.
            </p>
          </div>

          <div className="rounded-3xl border border-slate-800 bg-slate-900/60 p-6 space-y-6">
            <div>
              <h3 className="text-lg font-extrabold text-white flex items-center gap-2">
                <Calendar className="w-5 h-5 text-sky-400" />
                Adaptive Study Schedule Configuration
              </h3>
              <p className="text-xs text-slate-400 mt-1">
                Configure your target exam timeline and daily study bandwidth (2–8 hours)
              </p>
            </div>

            <form onSubmit={handleGenerateSchedule} className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  Diagnostic Baseline
                </label>
                <select
                  value={selectedAnalyticsId}
                  onChange={(e) => setSelectedAnalyticsId(e.target.value)}
                  className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                >
                  {scheduleAnalytics.length === 0 && (
                    <option value="">No diagnostic reports yet</option>
                  )}
                  {scheduleAnalytics.map((a: any) => (
                    <option key={a.analytics_id} value={a.analytics_id}>
                      {a.overview?.exam_type || 'Test'} •{' '}
                      {new Date(a.created_at || a.timestamp || Date.now()).toLocaleDateString()}
                    </option>
                  ))}
                </select>
              </div>
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  Target Exam Date
                </label>
                <input
                  type="date"
                  value={examDate}
                  onChange={(e) => setExamDate(e.target.value)}
                  className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  Daily Study Bandwidth (Hours)
                </label>
                <input
                  type="number"
                  min={2}
                  max={8}
                  value={studyHours}
                  onChange={(e) => setStudyHours(Number(e.target.value))}
                  className="w-full px-4 py-2.5 rounded-xl bg-slate-950 border border-slate-800 text-xs text-white"
                />
              </div>

              <div className="flex items-end">
                <button
                  type="submit"
                  disabled={generatingSchedule}
                  className="w-full py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-bold text-xs cursor-pointer transition-all disabled:opacity-60"
                >
                  {generatingSchedule ? 'Generating Schedule...' : 'Generate Adaptive Schedule →'}
                </button>
              </div>
            </form>

            {scheduleError && (
              <div
                role="alert"
                className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300"
              >
                {scheduleError}
              </div>
            )}

            {scheduleData && scheduleData.days ? (
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                {scheduleData.days.map((day: any, idx: number) => (
                  <ScheduleCard
                    key={idx}
                    dayNumber={day.day_number || idx + 1}
                    date={day.date || day.schedule_date || examDate}
                    topics={(day.topics || []).map((t: any) => ({
                      name: t.name || t.topic || 'Study block',
                      allocatedHours: t.allocatedHours ?? t.estimated_hours ?? 0,
                      isCompleted: Boolean(t.isCompleted ?? t.completed),
                      priority: t.priority,
                    }))}
                    completedHours={day.completed_hours || 0}
                    totalHours={day.total_hours || studyHours}
                    progress={day.completion_percentage || 0}
                    status={day.completed ? 'completed' : day.status || 'active'}
                  />
                ))}
              </div>
            ) : (
              !scheduleError && (
                <EmptyState
                  title="No Schedule Generated Yet"
                  message="Pick a diagnostic baseline and click Generate — your day-by-day micro-topic plan will render here."
                />
              )
            )}
          </div>
        </div>
      )}
    </div>
  );
};

/** F068: Durable due-for-revision list (Phase 5 mark-complete persistence). */
const DueRevisionPanel: React.FC<{ studentId: string; onBrowseFlashcards: () => void }> = ({
  studentId,
  onBrowseFlashcards,
}) => {
  const [items, setItems] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState<string | null>(null);

  const load = async () => {
    if (!studentId) return;
    setLoading(true);
    setError(null);
    try {
      const res = await apiFetch(
        `/api/student/revision/due?student_id=${encodeURIComponent(studentId)}`
      );
      setItems(Array.isArray(res) ? res : res?.items || []);
    } catch (err: any) {
      setError(friendlyApiError(err, 'Failed to load due revisions.'));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    load();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [studentId]);

  const markComplete = async (topicId: string) => {
    setBusy(topicId);
    setError(null);
    try {
      await apiFetch(
        `/api/student/revision/mark-complete/${encodeURIComponent(topicId)}?student_id=${encodeURIComponent(studentId)}`,
        { method: 'POST' }
      );
      await load();
    } catch (err: any) {
      setError(friendlyApiError(err, 'Failed to record revision.'));
    } finally {
      setBusy(null);
    }
  };

  return (
    <div className="p-6 rounded-2xl bg-slate-900 border border-slate-800 space-y-4">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold text-white">Due for Revision (spaced repetition)</h2>
          <p className="text-xs text-slate-400">
            Topics studied 1, 3, 7, 14, or 30 days ago. Completing a revision updates the schedule durably.
          </p>
        </div>
        <button
          type="button"
          onClick={load}
          disabled={loading}
          className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-xs font-semibold text-white disabled:opacity-50"
        >
          Refresh
        </button>
      </div>
      {error && (
        <div role="alert" className="p-3 rounded-xl border border-rose-500/40 bg-rose-500/10 text-xs text-rose-300">
          {error}
        </div>
      )}
      {loading ? (
        <p className="text-xs text-slate-400">Loading due topics…</p>
      ) : items.length === 0 ? (
        <div className="p-6 rounded-xl bg-slate-950 border border-slate-800 text-center space-y-3">
          <p className="text-sm font-semibold text-slate-200">No topics are due for revision today.</p>
          <p className="text-xs text-slate-400">Study or practice topics to schedule future spaced-repetition reviews.</p>
          <button
            type="button"
            onClick={onBrowseFlashcards}
            className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold"
          >
            Browse 3D Flashcards →
          </button>
        </div>
      ) : (
        <div className="space-y-2">
          {items.map((item: any) => (
            <div
              key={item.topic_id}
              className="p-4 rounded-xl bg-slate-950 border border-slate-800 flex flex-wrap items-center justify-between gap-3"
            >
              <div>
                <div className="text-sm font-bold text-white">{item.topic_name}</div>
                <div className="text-[11px] text-slate-400">
                  {item.subject} • Last studied: {String(item.last_studied)} • Priority: {item.priority}
                </div>
              </div>
              <button
                type="button"
                disabled={busy === item.topic_id}
                onClick={() => markComplete(item.topic_id)}
                className="px-3.5 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold disabled:opacity-50"
              >
                {busy === item.topic_id ? 'Saving…' : 'Mark Revision Complete'}
              </button>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
