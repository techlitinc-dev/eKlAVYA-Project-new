import React, { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  BookOpen,
  Filter,
  Sparkles,
  Bookmark,
  CheckCircle2,
  XCircle,
  Calculator,
  HelpCircle,
  AlertTriangle,
  Flag,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { useStudentIdentity } from '../../context/useStudentIdentity';
import { apiFetch } from '../../lib/api';
import { LatexRenderer } from '../../components/LatexRenderer';

// F042: 60-second client cache for PYQ question pages (keyed by the full
// filter+page signature). Prevents redundant network traffic when switching
// filters back and forth without serving stale data beyond 60s.
const PYQ_PAGE_CACHE = new Map<string, { ts: number; data: any }>();
const PYQ_CACHE_TTL_MS = 60_000;

export const StudentPyqAndNcert: React.FC = () => {
  const { session } = useAuth();
  // GAP-029: never fall back to a demo identity — null until a real student
  // session exists; the bookmark flow below is gated on it.
  const studentId = useStudentIdentity();

  const [activeTab, setActiveTab] = useState<'pyq' | 'ncert'>('pyq');

  // PYQ Filters (param names per GET /api/cpyqb/questions)
  const [examFilter, setExamFilter] = useState<string>('');
  const [subjectFilter, setSubjectFilter] = useState<string>('');
  const [chapterFilter, setChapterFilter] = useState<string>('');
  const [typeFilter, setTypeFilter] = useState<string>('');
  const [zoneFilter, setZoneFilter] = useState<string>('');
  const [yearFilter, setYearFilter] = useState<string>('');
  const [questions, setQuestions] = useState<any[]>([]);
  // F042: independent filter metadata + 60s client cache + server pagination.
  const [filterMeta, setFilterMeta] = useState<{ chapters: any[]; years: number[] }>({ chapters: [], years: [] });
  const [page, setPage] = useState(0);
  const PAGE_SIZE = 20;
  const [totalCount, setTotalCount] = useState(0);
  const [pyqStats, setPyqStats] = useState<any>(null);
  const [reportOpen, setReportOpen] = useState(false);
  const [reportReason, setReportReason] = useState('wrong_answer');
  const [reportNote, setReportNote] = useState('');
  const [reportMsg, setReportMsg] = useState('');
  const [selectedQuestion, setSelectedQuestion] = useState<any>(null);
  const [userAnswer, setUserAnswer] = useState<string>('');
  const [attempt, setAttempt] = useState<any>(null);
  const [attemptLoading, setAttemptLoading] = useState(false);

  // Similar Questions & Bookmark State
  const [similarQuestions, setSimilarQuestions] = useState<any[]>([]);
  const [loadingSimilar, setLoadingSimilar] = useState(false);
  const [similarError, setSimilarError] = useState<string>('');
  const [entitlements, setEntitlements] = useState<any>(null);
  const [bookmarkMsg, setBookmarkMsg] = useState<string>('');
  const similarLocked = Boolean(entitlements && !entitlements.ai_similar_questions);

  // NCERT Line-by-Line State
  const [ncertSubject, setNcertSubject] = useState<string>('Biology');
  const [ncertModules, setNcertModules] = useState<any[]>([]);

  const loadQuestions = async (useCache = true) => {
    const params = new URLSearchParams();
    if (examFilter) params.set('examId', examFilter);
    if (subjectFilter) params.set('subjectId', subjectFilter);
    if (chapterFilter) params.set('chapterId', chapterFilter);
    if (typeFilter) params.set('qType', typeFilter);
    if (zoneFilter) params.set('revisionZone', zoneFilter);
    if (yearFilter) params.set('years', yearFilter);
    params.set('offset', String(page * PAGE_SIZE));
    params.set('limit', String(PAGE_SIZE));

    const cacheKey = params.toString();
    const cached = PYQ_PAGE_CACHE.get(cacheKey);
    if (useCache && cached && Date.now() - cached.ts < PYQ_CACHE_TTL_MS) {
      setQuestions(cached.data.questions);
      setTotalCount(cached.data.totalCount);
      if (cached.data.questions.length > 0) setSelectedQuestion(cached.data.questions[0]);
      else setSelectedQuestion(null);
      return;
    }

    try {
      const res = await apiFetch(`/api/cpyqb/questions?${cacheKey}`);
      const list = res?.questions || [];
      const total = typeof res?.totalCount === 'number' ? res.totalCount : list.length;
      PYQ_PAGE_CACHE.set(cacheKey, { ts: Date.now(), data: { questions: list, totalCount: total } });
      setQuestions(list);
      setTotalCount(total);
      if (list.length > 0) {
        setSelectedQuestion(list[0]);
      } else {
        setSelectedQuestion(null);
      }
    } catch (e) {
      console.error(e);
    }
  };

  // F042: filter choices load independently of the current question page.
  useEffect(() => {
    if (!studentId) return;
    const params = new URLSearchParams();
    if (examFilter) params.set('examId', examFilter);
    if (subjectFilter) params.set('subjectId', subjectFilter);
    apiFetch(`/api/cpyqb/filter-metadata?${params.toString()}`)
      .then((res) => {
        setFilterMeta({
          chapters: res?.chapters || [],
          years: res?.years || [],
        });
      })
      .catch(() => setFilterMeta({ chapters: [], years: [] }));
  }, [examFilter, subjectFilter, studentId]);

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

  // Changing any filter returns to page 0; page changes re-fetch.
  useEffect(() => {
    setPage(0);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [examFilter, subjectFilter, chapterFilter, typeFilter, zoneFilter, yearFilter]);

  const loadNcertModules = async (subj: string) => {
    try {
      const res = await apiFetch(`/api/neet/ncert/subject/${encodeURIComponent(subj.toLowerCase())}/modules`);
      setNcertModules(res?.modules || []);
    } catch (e) {
      console.error(e);
    }
  };

  // Deep link: /student/pyq?exam=mht_cet (from dashboard Quick Practice cards)
  useEffect(() => {
    const q = new URLSearchParams(window.location.search).get('exam');
    if (q) setExamFilter(q);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const loadStats = async () => {
    try {
      const res = await apiFetch('/api/cpyqb/stats');
      setPyqStats(res);
    } catch {}
  };

  useEffect(() => {
    loadStats();
  }, []);

  useEffect(() => {
    loadQuestions();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [examFilter, subjectFilter, chapterFilter, typeFilter, zoneFilter, yearFilter, page, studentId]);

  useEffect(() => {
    loadNcertModules(ncertSubject);
  }, [ncertSubject]);

  // F042: chapters/years come from the full-bank metadata endpoint, not just
  // the currently loaded page.
  const chapterOptions: [string, string][] = filterMeta.chapters.map((c: any) => [c.chapterId, c.chapter]);
  const yearOptions: number[] = filterMeta.years || [];

  const selectedIndex = selectedQuestion
    ? questions.findIndex((q: any) => q.id === selectedQuestion.id)
    : -1;
  const goToQuestion = (idx: number) => {
    if (idx >= 0 && idx < questions.length) handleSelectQuestion(questions[idx]);
  };

  const handleReportQuestion = async () => {
    if (!selectedQuestion) return;
    try {
      const res = await apiFetch(`/api/cpyqb/questions/${encodeURIComponent(selectedQuestion.id)}/report`, {
        method: 'POST',
        body: JSON.stringify({ reason: reportReason, note: reportNote }),
      });
      setReportMsg(res?.message || 'Report submitted.');
      setReportNote('');
      setTimeout(() => {
        setReportOpen(false);
        setReportMsg('');
      }, 2000);
    } catch (e: any) {
      setReportMsg(e?.message || 'Failed to submit report.');
    }
  };

  const handleSelectQuestion = (q: any) => {
    setSelectedQuestion(q);
    setUserAnswer('');
    setAttempt(null);
    setSimilarQuestions([]);
    setBookmarkMsg('');
  };

  // FR-J4-3/J4-5: grade via POST /api/solving-modes/practice/start so wrong
  // answers are logged to the server-side Error Notebook automatically.
  const handleVerifyAnswer = async () => {
    if (!selectedQuestion || !userAnswer.trim() || attemptLoading) return;
    setAttemptLoading(true);
    try {
      const res = await apiFetch(`/api/solving-modes/practice/start`, {
        method: 'POST',
        body: JSON.stringify({
          questionId: selectedQuestion.id,
          selectedOption: selectedQuestion.type === 'MCQ' ? userAnswer.trim().toUpperCase() : undefined,
          numericalAnswer: selectedQuestion.type === 'NAT' ? Number(userAnswer.trim()) : undefined,
          timeSpentSeconds: 60,
        }),
      });
      setAttempt(res);
      loadQuestions();
    } catch (err: any) {
      setAttempt({ error: err?.message || 'Verification failed — please retry.' });
    } finally {
      setAttemptLoading(false);
    }
  };

  const handleGenerateSimilar = async () => {
    if (!selectedQuestion) return;
    setSimilarError('');
    if (similarLocked) {
      setSimilarError("'AI similar-question generation' is a Premium feature. A parent can upgrade from the Parent Portal → Billing tab.");
      return;
    }
    setLoadingSimilar(true);
    try {
      const res = await apiFetch(`/api/ai-hub/qa/generate-similar-questions`, {
        method: 'POST',
        body: JSON.stringify({
          questionId: selectedQuestion.id,
          subject: selectedQuestion.subject,
          chapter: selectedQuestion.chapter,
          difficulty: selectedQuestion.difficulty,
          count: 3,
        }),
      });
      setSimilarQuestions(res?.generatedQuestions || res?.questions || []);
    } catch (err: any) {
      setSimilarQuestions([]);
      setSimilarError(
        String(err?.message || '').replace(/^HTTP \d+:\s*/, '') ||
          'Failed to generate similar questions. Please try again.'
      );
    } finally {
      setLoadingSimilar(false);
    }
  };

  const handleBookmarkQuestion = async () => {
    if (!selectedQuestion || !studentId) return;
    try {
      const nbRes = await apiFetch(`/api/notebook?studentId=${encodeURIComponent(studentId)}`);
      const defaultNotebookId = nbRes?.notebooks?.[0]?.notebookId || 'nb_default_physics';
      await apiFetch(`/api/notebook/question`, {
        method: 'POST',
        body: JSON.stringify({
          studentId,
          notebookId: defaultNotebookId,
          questionId: selectedQuestion.id,
          personalNote: `Saved from ${selectedQuestion.exam} (${selectedQuestion.year}) — ${selectedQuestion.chapter}`,
        }),
      });
      setBookmarkMsg('Saved to Smart Notebook!');
      setTimeout(() => setBookmarkMsg(''), 3000);
    } catch (err: any) {
      setBookmarkMsg(err.message || 'Already bookmarked');
    }
  };

  const attemptStatus = selectedQuestion?.userAttempt?.status;
  const isWrongAttempt = attempt && !attempt.error && attempt.isCorrect === false;

  return (
    <div className="space-y-6">
      {/* Header & Tab Switcher */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-extrabold text-white flex items-center gap-2">
            <BookOpen className="w-6 h-6 text-indigo-400" />
            Chapter-wise PYQ Bank & NCERT Line-by-Line
          </h1>
          <p className="text-xs text-slate-400 mt-0.5">
            Authentic JEE Main, JEE Advanced & NEET-UG previous year questions with KaTeX solutions and NCERT page mapping
          </p>
        </div>

        <div className="flex gap-2 bg-slate-900 p-1 rounded-xl border border-slate-800">
          <button
            onClick={() => setActiveTab('pyq')}
            className={`px-4 py-2 rounded-lg text-xs font-bold transition-colors cursor-pointer ${
              activeTab === 'pyq' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            PYQ Question Bank ({questions.length})
          </button>
          <button
            onClick={() => setActiveTab('ncert')}
            className={`px-4 py-2 rounded-lg text-xs font-bold transition-colors cursor-pointer ${
              activeTab === 'ncert' ? 'bg-emerald-600 text-white' : 'text-slate-400 hover:text-white'
            }`}
          >
            NEET NCERT Line-by-Line
          </button>
        </div>
      </div>

      {activeTab === 'pyq' ? (
        <>
          {/* Filter Bar */}
          <div className="rounded-2xl bg-slate-900 border border-slate-800 p-4 flex flex-wrap items-center gap-3">
        {/* Exam Selection Cards (PYQ module) */}
        {activeTab === 'pyq' && (
          <div className="space-y-3">
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
              {[
                { id: 'jee_main', label: 'JEE Main', subjects: 'Physics • Chemistry • Maths' },
                { id: 'jee_advanced', label: 'JEE Advanced', subjects: 'Physics • Chemistry • Maths' },
                { id: 'neet', label: 'NEET', subjects: 'Physics • Chemistry • Biology' },
                { id: 'mht_cet', label: 'MHT-CET', subjects: 'PCM / PCB streams' },
              ].map((ex) => (
                <button
                  key={ex.id}
                  type="button"
                  onClick={() => {
                    setExamFilter(examFilter === ex.id ? '' : ex.id);
                    setYearFilter('');
                    setSubjectFilter('');
                    setChapterFilter('');
                  }}
                  className={`p-3 rounded-xl border text-left cursor-pointer transition-all ${
                    examFilter === ex.id
                      ? 'bg-indigo-600/20 border-indigo-500 shadow-md shadow-indigo-500/10'
                      : 'bg-slate-950 border-slate-800 hover:border-slate-700'
                  }`}
                >
                  <div className={`font-bold text-xs ${examFilter === ex.id ? 'text-indigo-300' : 'text-white'}`}>
                    {ex.label}
                  </div>
                  <div className="text-[10px] text-slate-400 mt-0.5 truncate">{ex.subjects}</div>
                </button>
              ))}
            </div>

            {/* PYQ Performance Strip */}
            {pyqStats && (
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                <div className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                  <div className="text-sm font-black text-white">{pyqStats.totalAttempted}</div>
                  <div className="text-[10px] text-slate-400">Attempted</div>
                </div>
                <div className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                  <div className="text-sm font-black text-emerald-400">{pyqStats.accuracy}%</div>
                  <div className="text-[10px] text-slate-400">Accuracy ({pyqStats.correct}✓ / {pyqStats.incorrect}✗)</div>
                </div>
                <div className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                  <div className="text-sm font-black text-amber-400">{pyqStats.bookmarked}</div>
                  <div className="text-[10px] text-slate-400">Bookmarked</div>
                </div>
                <div className="p-2.5 rounded-xl bg-slate-950 border border-slate-800 text-center">
                  <div className="text-sm font-black text-rose-400">{pyqStats.weakChapters?.length ?? 0}</div>
                  <div className="text-[10px] text-slate-400">Weak Chapters</div>
                </div>
              </div>
            )}
          </div>
        )}

            <div className="flex items-center gap-1.5 text-xs font-bold text-slate-300">
              <Filter className="w-4 h-4 text-indigo-400" /> Filters:
            </div>

            <select
              value={examFilter}
              onChange={(e) => setExamFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-xl px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Exams (JEE Main / Adv / NEET / MHT-CET)</option>
              <option value="jee_main">JEE Main</option>
              <option value="jee_advanced">JEE Advanced</option>
              <option value="neet">NEET-UG</option>
              <option value="mht_cet">MHT-CET</option>
            </select>

            <select
              value={subjectFilter}
              onChange={(e) => setSubjectFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-xl px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Subjects</option>
              <option value="physics">Physics</option>
              <option value="chemistry">Chemistry</option>
              <option value="mathematics">Mathematics</option>
              <option value="biology">Biology</option>
            </select>

            <select
              value={chapterFilter}
              onChange={(e) => setChapterFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-xl px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Chapters</option>
              {chapterOptions.map(([cid, cname]) => (
                <option key={cid} value={cid}>
                  {cname}
                </option>
              ))}
            </select>

            <select
              value={typeFilter}
              onChange={(e) => setTypeFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-xl px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Types (MCQ + NAT)</option>
              <option value="MCQ">Single Choice MCQ</option>
              <option value="NAT">Numerical Value (NAT)</option>
            </select>

            <select
              value={zoneFilter}
              onChange={(e) => setZoneFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-xl px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Revision Zones</option>
              <option value="high_yield">High-Yield Zone</option>
              <option value="must_revise">Must-Revise Zone</option>
              <option value="trap_zone">Common Trap Zone</option>
            </select>
            <select
              value={yearFilter}
              onChange={(e) => setYearFilter(e.target.value)}
              className="bg-slate-950 border border-slate-800 rounded-lg px-3 py-1.5 text-xs text-white"
            >
              <option value="">All Years</option>
              {yearOptions.map((y) => (
                <option key={y} value={String(y)}>
                  {y} Paper
                </option>
              ))}
            </select>
          </div>

          {/* Main Split View: Question List + Interactive Solver Workspace */}
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
            {/* Left List */}
            <div className="lg:col-span-5 rounded-2xl bg-slate-900 border border-slate-800 p-4 max-h-[75vh] overflow-y-auto space-y-2.5">
              {questions.length === 0 && (
                <div className="p-8 text-center text-xs text-slate-500">
                  No questions match these filters — try widening the selection.
                </div>
              )}
              {questions.map((q: any) => {
                const active = selectedQuestion?.id === q.id;
                const status = q.userAttempt?.status;
                return (
                  <button
                    key={q.id}
                    onClick={() => handleSelectQuestion(q)}
                    className={`w-full text-left p-3.5 rounded-xl border transition-all cursor-pointer ${
                      active
                        ? 'bg-indigo-600/20 border-indigo-500 text-white'
                        : 'bg-slate-950/70 border-slate-800/80 text-slate-300 hover:border-slate-700'
                    }`}
                  >
                    <div className="flex items-center justify-between gap-2 text-[11px] mb-1">
                      <span className="font-bold text-indigo-400">
                        {q.exam} {q.year} • {q.subject}
                      </span>
                      <span className="flex items-center gap-1.5">
                        {status === 'incorrect' && <span className="px-1.5 py-0.5 rounded bg-rose-500/20 text-rose-300 font-semibold">WRONG</span>}
                        {status === 'correct' && <span className="px-1.5 py-0.5 rounded bg-emerald-500/20 text-emerald-300 font-semibold">DONE</span>}
                        <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-300 font-semibold">
                          {q.type} • {q.difficulty}
                        </span>
                      </span>
                    </div>
                    <div className="text-xs font-bold text-white mb-1">{q.chapter}</div>
                    <div className="text-xs text-slate-400 line-clamp-2">
                      <LatexRenderer content={q.statementHtml} />
                    </div>
                  </button>
                );
              })}
              {/* F042: explicit server pagination controls (independent of scroll) */}
              <div className="sticky bottom-0 pt-2 pb-1 bg-slate-900/95 backdrop-blur-sm border-t border-slate-800 flex items-center justify-between text-[11px] text-slate-400">
                <button
                  type="button"
                  disabled={page === 0}
                  onClick={() => setPage((p) => Math.max(0, p - 1))}
                  className="px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-200 disabled:opacity-40 disabled:cursor-not-allowed"
                >
                  ← Prev
                </button>
                <span>
                  Page {page + 1} of {Math.max(1, Math.ceil(totalCount / PAGE_SIZE))} ({totalCount} total)
                </span>
                <button
                  type="button"
                  disabled={(page + 1) * PAGE_SIZE >= totalCount}
                  onClick={() => setPage((p) => p + 1)}
                  className="px-2.5 py-1 rounded-lg bg-slate-800 hover:bg-slate-700 text-slate-200 disabled:opacity-40 disabled:cursor-not-allowed"
                >
                  Next →
                </button>
              </div>
            </div>

            {/* Right Interactive Problem Workspace */}
            <div className="lg:col-span-7 rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-5">
              {selectedQuestion ? (
                <>
                  <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-800 pb-4">
                    <div>
                      <div className="flex items-center gap-2 text-xs">
                        <span className="px-2.5 py-0.5 rounded-full bg-indigo-500/20 text-indigo-300 font-bold">
                          {selectedQuestion.exam} {selectedQuestion.year}
                        </span>
                        <span className="text-slate-400">
                          {selectedQuestion.subject} → {selectedQuestion.chapter}
                        </span>
                      </div>
                      <h2 className="text-sm font-bold text-white mt-1">
                        Topic: {selectedQuestion.topic} (NCERT Ref: {selectedQuestion.ncertPages || 'Standard'})
                      </h2>
                    </div>

                    <div className="flex items-center gap-2">
                      <button
                        onClick={handleBookmarkQuestion}
                        className="px-3 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-semibold flex items-center gap-1.5 cursor-pointer"
                      >
                        <Bookmark className="w-3.5 h-3.5 text-amber-400" /> Bookmark
                      </button>
                      <button
                        type="button"
                        onClick={() => {
                          setReportOpen(true);
                          setReportMsg('');
                        }}
                        className="px-3 py-1.5 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-slate-300 text-xs font-bold flex items-center gap-1.5 cursor-pointer"
                        title="Report an issue with this question"
                      >
                        <Flag className="w-3.5 h-3.5 text-rose-400" /> Report
                      </button>
                    </div>
                  </div>

                  {/* Content authenticity badge + attribution */}
                  <div className="flex flex-wrap items-center gap-2 text-[10px]">
                    <span
                      className={`px-2 py-0.5 rounded-full font-bold border ${
                        selectedQuestion.contentType === 'official'
                          ? 'bg-emerald-500/15 text-emerald-300 border-emerald-500/30'
                          : selectedQuestion.contentType === 'memory_based'
                          ? 'bg-amber-500/15 text-amber-300 border-amber-500/30'
                          : 'bg-sky-500/15 text-sky-300 border-sky-500/30'
                      }`}
                    >
                      {selectedQuestion.contentType === 'official'
                        ? '✓ Official PYQ'
                        : selectedQuestion.contentType === 'memory_based'
                        ? 'Memory-based PYQ'
                        : 'Practice Question'}
                    </span>
                    {selectedQuestion.sourceRef && (
                      <span className="text-slate-500">Source: {selectedQuestion.sourceRef}</span>
                    )}
                  </div>

                  {bookmarkMsg && (
                    <div className="text-xs text-emerald-400 font-semibold">{bookmarkMsg}</div>
                  )}

                  {/* Question Statement */}
                  <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-sm text-slate-100 leading-relaxed">
                    <LatexRenderer content={selectedQuestion.statementHtml} />
                  </div>

                  {/* MCQ Options or Virtual Numeric Keypad (NAT) */}
                  {selectedQuestion.type === 'MCQ' && selectedQuestion.options ? (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                      {selectedQuestion.options.map((opt: any) => {
                        const chosen = userAnswer === opt.key;
                        return (
                          <button
                            key={opt.key}
                            onClick={() => {
                              setUserAnswer(opt.key);
                              setAttempt(null);
                            }}
                            className={`text-left p-3.5 rounded-xl border text-xs flex items-center gap-2.5 transition-all cursor-pointer ${
                              chosen
                                ? 'bg-indigo-600/25 border-indigo-500 text-white'
                                : 'bg-slate-950 border-slate-800 text-slate-300 hover:border-slate-700'
                            }`}
                          >
                            <span className="w-6 h-6 rounded-lg bg-slate-800 flex items-center justify-center font-bold text-white">
                              {opt.key}
                            </span>
                            <LatexRenderer content={opt.html} />
                          </button>
                        );
                      })}
                    </div>
                  ) : (
                    <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                      <div className="flex items-center gap-2 text-xs font-bold text-amber-400">
                        <Calculator className="w-4 h-4" /> NTA Virtual Numerical Value (NAT) Keypad
                      </div>
                      <input
                        type="text"
                        value={userAnswer}
                        onChange={(e) => {
                          setUserAnswer(e.target.value);
                          setAttempt(null);
                        }}
                        placeholder="Type or click numeric keypad..."
                        className="w-full sm:w-64 bg-slate-900 border border-slate-700 rounded-xl px-3.5 py-2 text-sm font-mono text-white"
                      />
                      <div className="flex flex-wrap gap-1.5 max-w-xs">
                        {['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '.', '-'].map((digit) => (
                          <button
                            key={digit}
                            type="button"
                            onClick={() => setUserAnswer((prev) => prev + digit)}
                            className="w-9 h-9 rounded-lg bg-slate-800 hover:bg-slate-700 text-white text-xs font-bold cursor-pointer"
                          >
                            {digit}
                          </button>
                        ))}
                        <button
                          type="button"
                          onClick={() => setUserAnswer((prev) => prev.slice(0, -1))}
                          className="px-3 h-9 rounded-lg bg-slate-700 hover:bg-slate-600 text-white text-xs font-bold cursor-pointer"
                        >
                          ⌫
                        </button>
                        <button
                          type="button"
                          onClick={() => setUserAnswer('')}
                          className="px-3 h-9 rounded-lg bg-rose-900/50 hover:bg-rose-800 text-rose-200 text-xs font-bold cursor-pointer"
                        >
                          Clear
                        </button>
                      </div>
                    </div>
                  )}

                  {/* Verify via server grading (auto-logs errors) */}
                  <div className="flex flex-wrap items-center gap-3">
                    <button
                      onClick={handleVerifyAnswer}
                      disabled={!userAnswer.trim() || attemptLoading}
                      className="px-5 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                    >
                      {attemptLoading
                        ? 'Verifying with NTA Engine…'
                        : `Submit Answer & View Step-by-Step Solution (+${selectedQuestion.correctMarks ?? 4} marks / -${selectedQuestion.negativeMarks ?? 1})`}
                    </button>
                    {attempt?.error && (
                      <span className="text-xs text-rose-400">{attempt.error}</span>
                    )}
                  </div>

                  {attempt && !attempt.error && (
                    <div
                      className={`p-4 rounded-xl border text-xs space-y-2 ${
                        attempt.isCorrect
                          ? 'bg-emerald-950/40 border-emerald-500/40'
                          : 'bg-rose-950/40 border-rose-500/40'
                      }`}
                    >
                      <div className="flex flex-wrap items-center gap-2 font-bold">
                        {attempt.isCorrect ? (
                          <span className="text-emerald-400 flex items-center gap-1">
                            <CheckCircle2 className="w-4 h-4" /> Correct! {attempt.marksAwarded > 0 ? `+${attempt.marksAwarded} marks` : ''} • +{attempt.userPointsEarned ?? 0} pts
                          </span>
                        ) : (
                          <span className="text-rose-300 flex items-center gap-1">
                            <XCircle className="w-4 h-4" /> Incorrect — {attempt.marksAwarded} marks • Correct key: {attempt.correctOption ?? attempt.correctNumericalAnswer}
                          </span>
                        )}
                      </div>

                      {attempt.loggedToErrorNotebook && (
                        <div className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-amber-500/15 border border-amber-500/30 text-amber-300 font-semibold">
                          <AlertTriangle className="w-3.5 h-3.5" /> Logged to Error Notebook ({attempt.errorId})
                        </div>
                      )}

                      <div className="text-slate-200 leading-relaxed pt-1">
                        <LatexRenderer content={attempt.solutionHtml} />
                      </div>

                      {isWrongAttempt && (
                        <div className="space-y-2">
                          <button
                            onClick={handleGenerateSimilar}
                            disabled={loadingSimilar || similarLocked}
                            className="mt-1 px-3 py-1.5 rounded-lg bg-indigo-600/20 hover:bg-indigo-600/30 border border-indigo-500/40 text-indigo-300 text-xs font-semibold flex items-center gap-1.5 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                          >
                            <Sparkles className="w-3.5 h-3.5" />
                            {loadingSimilar
                              ? 'Generating…'
                              : similarLocked
                              ? '🔒 Similar Questions (Premium)'
                              : 'Practice 3 Similar Questions'}
                          </button>
                          {(similarLocked || similarError) && (
                            <div role="alert" className="p-2.5 rounded-lg bg-amber-500/10 border border-amber-500/30 text-[11px] text-amber-200 space-y-1">
                              <div>{similarError || 'AI Similar-Question Generation is a Premium feature.'}</div>
                              <Link to="/student/subscription" className="inline-flex items-center gap-1 font-bold text-purple-300 hover:text-purple-200 underline">
                                View Subscription &amp; Plans →
                              </Link>
                            </div>
                          )}
                        </div>
                      )}
                    </div>
                  )}

                  {/* 3 AI Similar Questions Drawer */}
                  {similarQuestions.length > 0 && (
                    <div className="p-4 rounded-xl bg-slate-950 border border-indigo-500/30 space-y-3">
                      <div className="text-xs font-bold text-indigo-400 flex items-center gap-1.5">
                        <Sparkles className="w-4 h-4" /> 3 AI-Generated Twin Practice Questions
                      </div>
                      <div className="space-y-2.5">
                        {similarQuestions.map((sq: any, idx: number) => (
                          <div key={sq.id || idx} className="p-3 rounded-lg bg-slate-900 border border-slate-800 text-xs space-y-1">
                            <div className="text-slate-300">
                              <LatexRenderer content={sq.questionText} />
                            </div>
                            <div className="text-[11px] text-emerald-400 pt-1">
                              Answer: {sq.correctOption} — <LatexRenderer content={sq.explanation || ''} />
                            </div>
                          </div>
                        ))}
                      </div>
                    </div>
                  )}
                </>
              ) : (
                <div className="text-xs text-slate-400">
                  {questions.length === 0
                    ? 'No questions match the current filters.'
                    : 'Select a question on the left to begin solving.'}
                </div>
              )}
            </div>
          </div>
        </>
      ) : (
        /* NEET NCERT Line-by-Line Module Explorer */
        <div className="space-y-4">
          <div className="flex gap-2">
            {['Biology', 'Chemistry', 'Physics'].map((subj) => (
              <button
                key={subj}
                onClick={() => setNcertSubject(subj)}
                className={`px-4 py-2 rounded-xl text-xs font-bold cursor-pointer ${
                  ncertSubject === subj
                    ? 'bg-emerald-600 text-white'
                    : 'bg-slate-900 border border-slate-800 text-slate-400 hover:text-white'
                }`}
              >
                NCERT {subj}
              </button>
            ))}
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {ncertModules.length === 0 && (
              <div className="col-span-2 p-8 text-center text-xs text-slate-500">
                No NCERT modules found for this subject.
              </div>
            )}
            {ncertModules.map((mod: any) => (
              <div
                key={mod.moduleId}
                className="rounded-2xl bg-slate-900 border border-slate-800 p-5 space-y-3"
              >
                <div className="flex items-center justify-between text-xs">
                  <span className="px-2.5 py-0.5 rounded-full bg-emerald-500/20 text-emerald-300 font-bold">
                    {mod.ncertPages || 'NCERT Core'}
                  </span>
                  <span className="text-slate-400">{mod.book}</span>
                </div>
                <h3 className="text-base font-bold text-white">{mod.chapterName}</h3>
                <div className="flex flex-wrap gap-2 text-[11px]">
                  <span className="px-2 py-0.5 rounded bg-emerald-500/15 text-emerald-300 font-semibold">
                    High-Yield: {mod.highYieldCount}
                  </span>
                  <span className="px-2 py-0.5 rounded bg-amber-500/15 text-amber-300 font-semibold">
                    Must-Revise: {mod.mustReviseCount}
                  </span>
                  <span className="px-2 py-0.5 rounded bg-rose-500/15 text-rose-300 font-semibold">
                    Trap Zone: {mod.trapZoneCount}
                  </span>
                </div>
                <p className="text-xs text-slate-400">
                  {mod.totalQuestions} line-by-line NCERT assertions mapped • {mod.completedQuestions} completed
                </p>
              </div>
            ))}
          </div>
        </div>
      )}
      {/* Question Navigation + Report Modal */}
      {activeTab === 'pyq' && selectedQuestion && (
        <div className="flex items-center justify-between p-3 rounded-xl bg-slate-900 border border-slate-800">
          <button
            type="button"
            onClick={() => goToQuestion(selectedIndex - 1)}
            disabled={selectedIndex <= 0}
            className="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 disabled:opacity-40 text-xs font-bold text-white cursor-pointer"
          >
            ← Previous
          </button>
          <span className="text-[11px] text-slate-400 font-mono">
            Question {selectedIndex + 1} of {questions.length}
          </span>
          <button
            type="button"
            onClick={() => goToQuestion(selectedIndex + 1)}
            disabled={selectedIndex < 0 || selectedIndex >= questions.length - 1}
            className="px-4 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 disabled:opacity-40 text-xs font-bold text-white cursor-pointer"
          >
            Next →
          </button>
        </div>
      )}

      {reportOpen && selectedQuestion && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-[var(--color-scrim)] backdrop-blur-sm p-4" role="dialog" aria-modal="true">
          <div className="w-full max-w-md rounded-2xl bg-slate-900 border border-slate-800 p-6 space-y-4 shadow-2xl">
            <h3 className="text-sm font-bold text-white">Report Question {selectedQuestion.id}</h3>
            {reportMsg ? (
              <p className="text-xs text-emerald-300">{reportMsg}</p>
            ) : (
              <>
                <select
                  value={reportReason}
                  onChange={(e) => setReportReason(e.target.value)}
                  className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white"
                >
                  <option value="wrong_answer">Wrong answer key</option>
                  <option value="typo">Typo / formatting issue</option>
                  <option value="unclear">Question is unclear</option>
                  <option value="duplicate">Duplicate question</option>
                  <option value="other">Other</option>
                </select>
                <textarea
                  value={reportNote}
                  onChange={(e) => setReportNote(e.target.value)}
                  placeholder="Describe the issue (optional)"
                  className="w-full bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white h-20"
                />
                <div className="flex gap-2">
                  <button
                    type="button"
                    onClick={() => setReportOpen(false)}
                    className="flex-1 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 text-slate-200 text-xs font-bold cursor-pointer"
                  >
                    Cancel
                  </button>
                  <button
                    type="button"
                    onClick={handleReportQuestion}
                    className="flex-1 py-2 rounded-xl bg-rose-500 hover:bg-rose-400 text-white text-xs font-bold cursor-pointer"
                  >
                    Submit Report
                  </button>
                </div>
              </>
            )}
          </div>
        </div>
      )}
    </div>


  );
};
