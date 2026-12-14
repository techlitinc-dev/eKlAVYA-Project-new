import React, { useEffect, useRef, useState } from 'react';
import {
  Brain,
  Send,
  Camera,
  CheckCircle2,
  Lock,
  Sparkles,
  Languages,
  Award,
  Activity,
  FileCheck,
} from 'lucide-react';
import { useAuth } from '../../context/AuthContext';
import { useStudentIdentity } from '../../context/useStudentIdentity';
import { API_BASE_URL, apiFetch, getActiveToken, refreshAccessToken } from '../../lib/api';
import { streamDoubtSolution } from '../../lib/sse';
import { LatexRenderer } from '../../components/LatexRenderer';

const LANGUAGES = [
  { code: 'en', label: 'English' },
  { code: 'hi', label: 'Hindi (हिन्दी)' },
  { code: 'hinglish', label: 'Hinglish' },
  { code: 'mr', label: 'Marathi (मराठी)' },
  { code: 'ta', label: 'Tamil (தமிழ்)' },
  { code: 'te', label: 'Telugu (తెలుగు)' },
  { code: 'pa', label: 'Punjabi (ਪੰਜਾਬੀ)' },
  { code: 'bn', label: 'Bengali (বাংলা)' },
  { code: 'gu', label: 'Gujarati (ગુજરાતી)' },
  { code: 'kn', label: 'Kannada (ಕನ್ನಡ)' },
  { code: 'ml', label: 'Malayalam (മലയാളം)' },
];

// FR-J3-4 state chip styling: grey UNTOUCHED / blue LEARNING / green MASTERED / amber WALL
const STATE_STYLES: Record<string, string> = {
  UNTOUCHED: 'bg-slate-800 text-slate-400',
  LEARNING: 'bg-sky-500/15 text-sky-300',
  MASTERED: 'bg-emerald-500/15 text-emerald-300',
  WALL: 'bg-amber-500/15 text-amber-300',
};

const SSE_STAGES = [
  { key: 'analyzing', label: 'Stage 1 — Analyzing question intent...' },
  { key: 'reasoning', label: 'Stage 2 — Retrieving NCERT & PYQ concepts...' },
  { key: 'solution', label: 'Stage 3 — Synthesizing step-by-step LaTeX...' },
];

export const StudentMentor: React.FC = () => {
  const { session } = useAuth();
  // GAP-029: never fall back to a demo identity. (Currently unused for API
  // calls — Hermes endpoints derive the student from the token — but kept
  // honest for any future per-student fetch.)
  const studentId = useStudentIdentity();
  const examType = session?.examType || 'JEE_MAIN';

  const [topics, setTopics] = useState<any[]>([]);
  const [selectedTopic, setSelectedTopic] = useState<any>(null);
  const [language, setLanguage] = useState<string>('en');
  const [mode, setMode] = useState<'socratic' | 'stream' | 'vision' | 'quiz'>('socratic');

  // Socratic Chat State
  const [messages, setMessages] = useState<Array<{ role: 'user' | 'assistant'; text: string; meta?: string }>>([
    {
      role: 'assistant',
      text: 'Namaste! I am **Hermes**, your 1-to-1 Socratic AI Mentor. Select any micro-topic on the left or ask a conceptual doubt below. Instead of spoon-feeding formulas, I will guide you step-by-step from first principles ($\\sum \\vec{\\tau} = I \\vec{\\alpha}$).',
      meta: 'Hermes Socratic Persona • Active',
    },
  ]);
  const [chatInput, setChatInput] = useState('');
  const [chatLoading, setChatLoading] = useState(false);

  // 3-Stage SSE Streaming State
  const [streamPrompt, setStreamPrompt] = useState(
    'Derive why a solid sphere reaches the bottom of an incline faster than a hollow cylinder using energy conservation.'
  );
  const [streamStageReached, setStreamStageReached] = useState<string>('');
  const [streamTokens, setStreamTokens] = useState<string>('');
  const [streaming, setStreaming] = useState(false);
  const [streamError, setStreamError] = useState<string | null>(null);

  // Vision OCR State
  const [ocrFile, setOcrFile] = useState<File | null>(null);
  const [ocrPreviewUrl, setOcrPreviewUrl] = useState<string | null>(null);
  const [ocrResult, setOcrResult] = useState<any>(null);
  const [ocrError, setOcrError] = useState<string | null>(null);
  const [ocrLoading, setOcrLoading] = useState(false);
  const [solveLoading, setSolveLoading] = useState(false);
  const [solveError, setSolveError] = useState<string | null>(null);
  const [solveStages, setSolveStages] = useState<Array<{ stage: string; text: string }>>([]);
  const ocrSeqRef = useRef(0);
  const ocrAbortRef = useRef<AbortController | null>(null);

  useEffect(() => {
    if (!ocrFile) {
      setOcrPreviewUrl(null);
      return;
    }
    const url = URL.createObjectURL(ocrFile);
    setOcrPreviewUrl(url);
    return () => URL.revokeObjectURL(url);
  }, [ocrFile]);

  useEffect(() => {
    return () => ocrAbortRef.current?.abort();
  }, []);

  // Mastery Quiz State
  // GAP-016: server-graded mastery quiz — the server issues real questions,
  // grades the answers, and derives the score. Client-computed scores are
  // no longer accepted by the backend.
  const [quizPhase, setQuizPhase] = useState<'idle' | 'running' | 'graded'>('idle');
  const [quizAttempt, setQuizAttempt] = useState<{ attempt_id: string; questions: any[] } | null>(null);
  const [quizAnswers, setQuizAnswers] = useState<Record<string, string>>({});
  const [quizSubmitting, setQuizSubmitting] = useState(false);
  const [quizResult, setQuizResult] = useState<any>(null);
  const [quizWallHint, setQuizWallHint] = useState<string | null>(null);

  // Hermes chat session continuity (session_id from /api/hermes/chat)
  const [hermesSessionId, setHermesSessionId] = useState<string | null>(null);

  useEffect(() => {
    const loadTopics = async () => {
      try {
        const res = await apiFetch(`/api/hermes/topics?exam=${encodeURIComponent(examType)}`);
        // /api/hermes/topics returns a flat array of micro-topics
        const list = Array.isArray(res) ? res : res?.topics || [];
        setTopics(list);
        setSelectedTopic(list[0] || null);
      } catch {
        setTopics([]);
      }
    };
    loadTopics();
  }, [examType]);

  const handleSendSocratic = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!chatInput.trim() || chatLoading) return;
    const userMsg = chatInput.trim();
    setChatInput('');
    setMessages((prev) => [...prev, { role: 'user', text: userMsg }]);
    setChatLoading(true);

    try {
      const res = await apiFetch(`/api/hermes/chat`, {
        method: 'POST',
        body: JSON.stringify({
          message: userMsg,
          micro_topic_id: selectedTopic?.micro_topic_id || undefined,
          language,
          session_id: hermesSessionId || undefined,
        }),
      });
      if (res?.session_id) setHermesSessionId(res.session_id);
      // GAP-017: the backend never fabricates content — an empty answer is
      // surfaced as an error, not replaced with a plausible fallback.
      if (!res?.answer) {
        throw new Error('Hermes returned an empty response.');
      }
      setMessages((prev) => [
        ...prev,
        {
          role: 'assistant',
          text: res.answer,
          meta: `Topic: ${selectedTopic?.name || 'General'} • Lang: ${language.toUpperCase()}${res?.tokens_used ? ` • ${res.tokens_used} tokens` : ''}${res?.mock ? ' • ⚠ DEMO MODE (no AI key configured)' : ''}`,
        },
      ]);
    } catch (err: any) {
      // GAP-017: honest typed error — the user's question stays in the chat,
      // no fabricated physics answer is inserted.
      setMessages((prev) => [
        ...prev,
        {
          role: 'assistant',
          text: `⚠️ Hermes is temporarily unavailable (${err?.message || 'provider error'}). Your question is preserved above — please retry in a moment.`,
          meta: 'Hermes unavailable — no AI content generated',
        },
      ]);
    } finally {
      setChatLoading(false);
    }
  };

  const handleRunStream = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!streamPrompt.trim() || streaming) return;
    setStreamStageReached('');
    setStreamTokens('');
    setStreamError(null);
    setStreaming(true);

    try {
      await streamDoubtSolution(
        {
          query: streamPrompt,
          subject: selectedTopic?.subject || 'Physics',
          exam: examType.toLowerCase(),
          language,
          mode: 'step_by_step',
        },
        (chunk) => {
          if (chunk?.stage) setStreamStageReached(chunk.stage);
          if (chunk?.delta) setStreamTokens((prev) => prev + chunk.delta);
        },
        () => setStreaming(false),
        (err) => {
          setStreaming(false);
          setStreamError(err || 'Stream failed. Please try again.');
        }
      );
    } catch {
      setStreaming(false);
      setStreamError('Stream failed. Please try again.');
    }
  };

  const handleOcrFileChange = (file: File | null) => {
    ocrSeqRef.current += 1;
    ocrAbortRef.current?.abort();
    ocrAbortRef.current = null;
    setOcrFile(file);
    setOcrResult(null);
    setOcrError(null);
    setOcrLoading(false);
    setSolveStages([]);
    setSolveError(null);
    setSolveLoading(false);
  };

  const handleRunVisionOcr = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!ocrFile) {
      setOcrResult(null);
      setOcrError('Choose a photo first — the vision pipeline scans the uploaded image.');
      return;
    }
    const seq = ++ocrSeqRef.current;
    ocrAbortRef.current?.abort();
    const controller = new AbortController();
    ocrAbortRef.current = controller;
    setOcrLoading(true);
    setOcrError(null);
    setOcrResult(null);
    setSolveStages([]);
    setSolveError(null);
    try {
      const sendOcr = (token: string | null) => {
        const formData = new FormData();
        formData.append('image', ocrFile);
        formData.append('detectMath', 'true');
        formData.append('language', language);
        return fetch(`${API_BASE_URL}/api/ai-hub/vision/ocr`, {
          method: 'POST',
          headers: token ? { Authorization: `Bearer ${token}` } : undefined,
          body: formData,
          signal: controller.signal,
        });
      };
      let res = await sendOcr(getActiveToken());
      if (res.status === 401 && !controller.signal.aborted) {
        const refreshed = await refreshAccessToken();
        if (refreshed) res = await sendOcr(getActiveToken());
      }
      const data = await res.json().catch(() => ({}));
      if (seq !== ocrSeqRef.current) return;
      if (!res.ok) {
        const detail = data?.error?.message || data?.detail;
        setOcrError(
          typeof detail === 'string'
            ? detail
            : res.status === 422
              ? 'No clear question could be read. Please upload a sharper photo of the full question.'
              : `OCR failed (HTTP ${res.status})`
        );
        return;
      }
      if (!data?.ocrText || data.confidence < 0.45) {
        setOcrError('OCR confidence is too low to solve reliably. Please upload a clearer photo.');
        return;
      }
      setOcrResult(data);
    } catch (err: any) {
      if (seq !== ocrSeqRef.current || controller.signal.aborted) return;
      setOcrError(
        err?.name === 'AbortError'
          ? 'OCR timed out. Please try again.'
          : 'Cannot reach the OCR server. Check your connection and try again.'
      );
    } finally {
      if (seq === ocrSeqRef.current) setOcrLoading(false);
    }
  };

  const handleSolveExtracted = async () => {
    const verifiedText = (ocrResult?.ocrText || '').trim();
    if (verifiedText.length < 8 || solveLoading) return;
    const seq = ++ocrSeqRef.current;
    setSolveLoading(true);
    setSolveError(null);
    setSolveStages([]);
    try {
      await streamDoubtSolution(
        {
          query: verifiedText,
          subject: ocrResult?.detectedSubject || 'Physics',
          exam: examType.toLowerCase(),
          language,
          mode: 'step_by_step',
        },
        (chunk) => {
          if (seq !== ocrSeqRef.current || !chunk?.delta) return;
          setSolveStages((prev) => {
            const last = prev[prev.length - 1];
            if (last && last.stage === chunk.stage) {
              return [...prev.slice(0, -1), { stage: last.stage, text: last.text + chunk.delta }];
            }
            return [...prev, { stage: chunk.stage, text: chunk.delta }];
          });
        },
        () => {
          if (seq === ocrSeqRef.current) setSolveLoading(false);
        },
        (err) => {
          if (seq !== ocrSeqRef.current) return;
          setSolveLoading(false);
          setSolveError(err || 'Failed to generate a solution. Please try again.');
        }
      );
    } catch {
      if (seq !== ocrSeqRef.current) return;
      setSolveLoading(false);
      setSolveError('Failed to generate a solution. Please try again.');
    }
  };

  const startMasteryQuiz = async () => {
    const topicId = selectedTopic?.micro_topic_id;
    if (!topicId) return;
    setQuizWallHint(null);
    setQuizResult(null);
    try {
      const res = await apiFetch(`/api/hermes/quiz/issue`, {
        method: 'POST',
        body: JSON.stringify({ micro_topic_id: topicId, count: 5 }),
      });
      setQuizAttempt({ attempt_id: res.attempt_id, questions: res.questions || [] });
      setQuizAnswers({});
      setQuizPhase('running');
    } catch (err: any) {
      setQuizResult({ error: err?.message || 'Could not start the quiz.' });
    }
  };

  const submitMasteryQuiz = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!quizAttempt || quizSubmitting) return;
    setQuizSubmitting(true);
    try {
      const res = await apiFetch(`/api/hermes/quiz/submit`, {
        method: 'POST',
        body: JSON.stringify({
          attempt_id: quizAttempt.attempt_id,
          answers: quizAttempt.questions.map((q: any) => ({
            questionId: q.questionId,
            selectedOption: quizAnswers[q.questionId] || undefined,
          })),
        }),
      });
      setQuizResult(res);
      setQuizPhase('graded');
      setQuizAttempt(null);
    } catch (err: any) {
      const msg = err?.message || 'Quiz submission failed';
      // The 409 wall response names the locked topic — capture it so the UI
      // can guide the student to the mandatory revision attempt.
      const wallMatch = /Concept Wall is active for '([^']+)'/.exec(msg);
      if (wallMatch) setQuizWallHint(wallMatch[1]);
      setQuizResult({ error: msg });
    } finally {
      setQuizSubmitting(false);
    }
  };

  return (
    <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
      {/* Left Sidebar: Micro-Topic State Machine Tree */}
      <div className="lg:col-span-4 rounded-2xl bg-slate-900 border border-slate-800 p-5 flex flex-col max-h-[82vh]">
        <div className="flex items-center justify-between mb-3">
          <div>
            <h2 className="text-base font-bold text-white flex items-center gap-2">
              <Brain className="w-5 h-5 text-indigo-400" />
              Micro-Topic State Tree
            </h2>
            <p className="text-xs text-slate-400">{topics.length} syllabus nodes • Click any node to tutor</p>
          </div>
        </div>

        {/* Language Selector */}
        <div className="mb-4 flex items-center gap-2 bg-slate-950 border border-slate-800 rounded-xl p-2">
          <Languages className="w-4 h-4 text-indigo-400 shrink-0" />
          <span className="text-xs text-slate-400">Tutor Language:</span>
          <select
            value={language}
            onChange={(e) => setLanguage(e.target.value)}
            className="flex-1 bg-transparent text-xs font-semibold text-white focus:outline-none"
          >
            {LANGUAGES.map((l) => (
              <option key={l.code} value={l.code} className="bg-slate-900 text-white">
                {l.label}
              </option>
            ))}
          </select>
        </div>

        {/* Topic List */}
        <div className="flex-1 overflow-y-auto space-y-2 pr-1">
          {topics.length === 0 && (
            <div className="p-6 text-center text-xs text-slate-500">
              No syllabus micro-topics found. Ask your parent to complete exam selection & topic seeding in onboarding.
            </div>
          )}
          {topics.map((t: any, idx: number) => {
            const id = t.micro_topic_id || `topic_${idx}`;
            const isSelected = selectedTopic?.micro_topic_id === id;
            const isWalled = Boolean(t.concept_wall_locked) || t.state === 'WALL';
            const state = isWalled ? 'WALL' : t.state || 'UNTOUCHED';
            return (
              <button
                key={id}
                onClick={() => setSelectedTopic(t)}
                className={`w-full text-left p-3 rounded-xl border transition-all cursor-pointer ${
                  isSelected
                    ? 'bg-indigo-600/20 border-indigo-500 text-white'
                    : 'bg-slate-950/60 border-slate-800/80 text-slate-300 hover:border-slate-700'
                }`}
              >
                <div className="flex items-center justify-between gap-2 mb-1">
                  <span className="text-[10px] font-bold uppercase tracking-wider text-indigo-400">
                    {t.subject || 'Physics'} • {t.chapter || 'Core'}
                  </span>
                  <span className={`text-[10px] font-bold px-2 py-0.5 rounded ${STATE_STYLES[state] || STATE_STYLES.UNTOUCHED}`}>
                    {state}
                  </span>
                </div>
                <div className="text-xs font-bold text-white flex items-center justify-between">
                  <span>{t.name}</span>
                  {state === 'MASTERED' ? (
                    <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                  ) : isWalled ? (
                    <Lock className="w-3.5 h-3.5 text-amber-400 shrink-0" />
                  ) : null}
                </div>
              </button>
            );
          })}
        </div>
      </div>

      {/* Right Workspace: 4 Interactive Modes */}
      <div className="lg:col-span-8 rounded-2xl bg-slate-900 border border-slate-800 p-6 flex flex-col justify-between min-h-[75vh]">
        {/* Mode Switcher Tabs */}
        <div>
          <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-800 pb-4 mb-5">
            <div>
              <div className="text-xs font-semibold text-indigo-400">
                Active Node: {selectedTopic?.subject || '—'}
              </div>
              <h1 className="text-lg font-extrabold text-white">
                {selectedTopic?.name || 'Select a micro-topic to begin'}
              </h1>
              {selectedTopic?.concept_wall_locked && (
                <div className="mt-1.5 inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-amber-500/15 border border-amber-500/30 text-amber-300 text-[11px] font-bold">
                  <Lock className="w-3 h-3" /> Concept Wall active on this topic — chat to remediate
                </div>
              )}
            </div>

            <div className="flex flex-wrap gap-1.5 bg-slate-950 p-1 rounded-xl border border-slate-800">
              <button
                onClick={() => setMode('socratic')}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  mode === 'socratic' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                1. Socratic Tutor
              </button>
              <button
                onClick={() => setMode('stream')}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  mode === 'stream' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                2. 3-Stage Doubt Solver
              </button>
              <button
                onClick={() => setMode('vision')}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  mode === 'vision' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                3. Snap & Solve OCR
              </button>
              <button
                onClick={() => setMode('quiz')}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  mode === 'quiz' ? 'bg-indigo-600 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                4. Mastery Gate Quiz
              </button>
            </div>
          </div>

          {/* MODE 1: Socratic 1-to-1 Chat */}
          {mode === 'socratic' && (
            <div className="flex flex-col h-[56vh]">
              <div className="flex-1 overflow-y-auto space-y-3 pr-2">
                {messages.map((m, i) => (
                  <div
                    key={i}
                    className={`p-4 rounded-2xl max-w-2xl ${
                      m.role === 'user'
                        ? 'ml-auto bg-indigo-600 text-white'
                        : 'bg-slate-950 border border-slate-800 text-slate-100'
                    }`}
                  >
                    {m.meta && <div className="text-[10px] font-bold text-indigo-400 mb-1">{m.meta}</div>}
                    <div className="text-xs sm:text-sm leading-relaxed">
                      <LatexRenderer content={m.text} />
                    </div>
                  </div>
                ))}
                {chatLoading && (
                  <div className="p-3 rounded-xl bg-slate-950 border border-slate-800 text-xs text-slate-400 animate-pulse w-64">
                    Hermes is formulating a Socratic hint...
                  </div>
                )}
              </div>

              <form onSubmit={handleSendSocratic} className="mt-4 pt-3 border-t border-slate-800 flex gap-2">
                <input
                  type="text"
                  value={chatInput}
                  onChange={(e) => setChatInput(e.target.value)}
                  placeholder="Ask a conceptual doubt or respond to Hermes's guiding question..."
                  className="flex-1 bg-slate-950 border border-slate-800 rounded-xl px-4 py-2.5 text-xs text-white focus:outline-none focus:border-indigo-500"
                />
                <button
                  type="submit"
                  disabled={chatLoading}
                  className="px-4 py-2.5 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold flex items-center gap-1.5 cursor-pointer"
                >
                  <Send className="w-3.5 h-3.5" /> Ask Hermes
                </button>
              </form>
            </div>
          )}

          {/* MODE 2: 3-Stage SSE Streaming Doubt Solver */}
          {mode === 'stream' && (
            <div className="space-y-4">
              <form onSubmit={handleRunStream} className="space-y-3">
                <label className="block text-xs font-semibold text-slate-300">
                  Enter a JEE / NEET question for a step-by-step explanation:
                </label>
                <div className="flex gap-2">
                  <input
                    type="text"
                    value={streamPrompt}
                    onChange={(e) => setStreamPrompt(e.target.value)}
                    className="flex-1 bg-slate-950 border border-slate-800 rounded-xl px-4 py-2.5 text-xs text-white"
                  />
                  <button
                    type="submit"
                    disabled={streaming}
                    className="px-4 py-2.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center gap-1.5 cursor-pointer"
                  >
                    <Activity className="w-4 h-4" />
                    {streaming ? 'Streaming SSE...' : 'Stream Solution'}
                  </button>
                </div>
              </form>

              {/* 3-Stage Pipeline Badges (analyzing → reasoning → solution) */}
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-2">
                {SSE_STAGES.map((stage, idx) => {
                  const reachedIdx = SSE_STAGES.findIndex((s) => s.key === streamStageReached);
                  const reached = streamStageReached !== '' && idx <= reachedIdx;
                  const active = streamStageReached === stage.key;
                  return (
                    <div
                      key={stage.key}
                      className={`p-3 rounded-xl border text-xs ${
                        reached
                          ? 'bg-emerald-950/40 border-emerald-500/40 text-emerald-200'
                          : 'bg-slate-950 border-slate-800 text-slate-500'
                      } ${active && streaming ? 'animate-pulse' : ''}`}
                    >
                      <div className="font-bold capitalize">{stage.key} {reached ? '✓' : ''}</div>
                      <div className="text-[11px] mt-0.5">{stage.label}</div>
                    </div>
                  );
                })}
              </div>

              {streaming && !streamTokens && (
                <div className="text-[11px] text-slate-400">
                  Hermes is generating the full solution before the stages stream in — this can take
                  up to ~30 seconds. Stage 1 activates as soon as the pipeline starts.
                </div>
              )}

              {streamError && (
                <div
                  role="alert"
                  className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300"
                >
                  {streamError}
                </div>
              )}

              {streamTokens && (
                <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 text-sm text-slate-100 leading-relaxed">
                  <LatexRenderer content={streamTokens} />
                </div>
              )}
              {!streaming && streamTokens && (
                <div className="text-[11px] text-emerald-400 font-semibold">Stream complete — [DONE] received.</div>
              )}
            </div>
          )}

          {/* MODE 3: Snap & Solve Vision OCR */}
          {mode === 'vision' && (
            <div className="space-y-4">
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                <div className="flex items-center gap-2 text-xs font-bold text-indigo-400">
                  <Camera className="w-4 h-4" /> Step 1 — Snap or Upload a Question
                </div>
                <p className="text-xs text-slate-400">
                  Take a photo or upload a clear image of one printed or handwritten question. Only the text visible
                  in your image is extracted — verify it in Step 2 before generating a solution.
                </p>
                <form onSubmit={handleRunVisionOcr} className="space-y-3">
                  <input
                    type="file"
                    accept="image/*"
                    aria-label="Upload question image"
                    onChange={(e) => handleOcrFileChange(e.target.files?.[0] || null)}
                    className="w-full text-xs text-slate-300 file:mr-3 file:px-3 file:py-1.5 file:rounded-lg file:border-0 file:bg-slate-800 file:text-white file:text-xs file:font-semibold cursor-pointer"
                  />
                  {ocrPreviewUrl && (
                    <img
                      src={ocrPreviewUrl}
                      alt="Uploaded question preview"
                      className="max-h-48 rounded-xl border border-slate-800 object-contain bg-white"
                    />
                  )}
                  <button
                    type="submit"
                    disabled={ocrLoading || !ocrFile}
                    className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                  >
                    {ocrLoading ? 'Scanning Image...' : 'Scan Question (OCR)'}
                  </button>
                </form>
                {ocrError && (
                  <div
                    role="alert"
                    className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-300"
                  >
                    {ocrError}
                  </div>
                )}
              </div>

              {ocrResult && !ocrError && (
                <div className="p-4 rounded-xl bg-slate-950 border border-emerald-500/30 space-y-3 text-xs">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div className="font-bold text-emerald-400">Step 2 — Verify Extracted Question</div>
                    <div className="text-[11px] text-slate-400">
                      Confidence:{' '}
                      <span className={ocrResult.confidence >= 0.75 ? 'text-emerald-300 font-bold' : 'text-amber-300 font-bold'}>
                        {Math.round((ocrResult.confidence || 0) * 100)}%
                      </span>
                      {' '}• Subject: {ocrResult.detectedSubject || 'Unspecified'} • Equations:{' '}
                      {ocrResult.hasEquations ? 'Yes' : 'No'}
                    </div>
                  </div>
                  <p className="text-[11px] text-slate-400">
                    Check that the text below matches your photo. Correct any OCR mistake before solving.
                  </p>
                  <textarea
                    rows={4}
                    aria-label="Extracted question text"
                    value={ocrResult.ocrText || ''}
                    onChange={(e) => setOcrResult((prev: any) => ({ ...prev, ocrText: e.target.value }))}
                    className="w-full bg-slate-900 border border-slate-800 rounded-lg p-2.5 text-xs text-white font-mono"
                  />
                  <div className="p-3 rounded-lg bg-slate-900 text-slate-100">
                    <LatexRenderer content={ocrResult.ocrText || ''} />
                  </div>
                  <button
                    type="button"
                    data-testid="solve-verified-btn"
                    onClick={handleSolveExtracted}
                    disabled={solveLoading || (ocrResult.ocrText || '').trim().length < 8}
                    className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                  >
                    {solveLoading ? 'Generating Step-by-Step Solution...' : 'Solve Verified Question →'}
                  </button>
                </div>
              )}

              {(solveLoading || solveStages.length > 0 || solveError) && (
                <div className="p-4 rounded-xl bg-slate-950 border border-indigo-500/30 space-y-3 text-xs">
                  <div className="font-bold text-indigo-300">Step 3 — Step-by-Step Solution</div>
                  {solveError && (
                    <div role="alert" className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-rose-300">
                      {solveError}
                    </div>
                  )}
                  {solveStages.map((s, idx) => (
                    <div key={`${s.stage}-${idx}`} className="p-3 rounded-lg bg-slate-900 text-slate-100">
                      <LatexRenderer content={s.text} />
                    </div>
                  ))}
                  {solveLoading && <div className="text-[11px] text-slate-400">Hermes is writing the solution…</div>}
                </div>
              )}
            </div>
          )}

          {/* MODE 4: Topic Mastery Gate Quiz */}
          {mode === 'quiz' && (
            <div className="space-y-4">
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                <div className="flex items-center gap-2 text-xs font-bold text-amber-400">
                  <Award className="w-4 h-4" /> Micro-Topic Mastery Gate Quiz
                </div>
                <p className="text-xs text-slate-400">
                  Scoring at least the pass mark (70%) counts as a pass; <strong>two consecutive passes</strong> transition this micro-topic to <strong>MASTERED</strong> and unlock dependent nodes. Three consecutive failures trigger a <strong>Concept Wall</strong> for foundational remediation.
                </p>

                {selectedTopic ? (
                  <div className="flex flex-wrap items-center gap-2 text-[11px]">
                    <span className="text-slate-400">Target topic:</span>
                    <span className="font-bold text-white">{selectedTopic.name}</span>
                    {(() => {
                      const isWalled = Boolean(selectedTopic.concept_wall_locked) || selectedTopic.state === 'WALL';
                      const state = isWalled ? 'WALL' : selectedTopic.state || 'UNTOUCHED';
                      return (
                        <span className={`text-[10px] font-bold px-2 py-0.5 rounded ${STATE_STYLES[state] || STATE_STYLES.UNTOUCHED}`}>
                          {state}
                        </span>
                      );
                    })()}
                    {(Boolean(selectedTopic.concept_wall_locked) || selectedTopic.state === 'WALL') && (
                      <span className="text-amber-300">
                        — Wall-locked. Score a passing mark here (mandatory revision) to clear the wall and unlock dependent topics.
                      </span>
                    )}
                  </div>
                ) : (
                  <div className="text-[11px] text-rose-300">Select a micro-topic on the left to target the gate.</div>
                )}

                {quizPhase === 'running' && quizAttempt ? (
                  <form onSubmit={submitMasteryQuiz} className="space-y-3 pt-2">
                    {quizAttempt.questions.map((q: any, i: number) => (
                      <div key={q.questionId} className="p-3 rounded-lg bg-slate-900 border border-slate-800 space-y-2">
                        <div className="text-[11px] text-indigo-300 font-bold">
                          Q{i + 1}. {q.topic || q.chapter} ({q.type})
                        </div>
                        <div className="text-xs text-slate-200">
                          <LatexRenderer content={q.statementHtml} />
                        </div>
                        <div className="grid grid-cols-1 sm:grid-cols-2 gap-1.5">
                          {(q.options || []).map((opt: any) => (
                            <button
                              key={opt.key}
                              type="button"
                              onClick={() =>
                                setQuizAnswers((prev) => ({ ...prev, [q.questionId]: opt.key }))
                              }
                              className={`text-left p-2 rounded border text-[11px] transition-colors ${
                                quizAnswers[q.questionId] === opt.key
                                  ? 'bg-emerald-600/20 border-emerald-500 text-white'
                                  : 'bg-slate-950 border-slate-800 text-slate-300 hover:border-slate-700'
                              }`}
                            >
                              <span className="font-bold">{opt.key}.</span>{' '}
                              <LatexRenderer content={opt.html} />
                            </button>
                          ))}
                        </div>
                      </div>
                    ))}
                    <button
                      type="submit"
                      disabled={quizSubmitting}
                      className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
                    >
                      <FileCheck className="w-4 h-4" />
                      {quizSubmitting ? 'Grading on the server…' : 'Submit Answers for Grading'}
                    </button>
                  </form>
                ) : (
                  <div className="pt-2">
                    <button
                      type="button"
                      onClick={startMasteryQuiz}
                      disabled={!selectedTopic}
                      className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center gap-1.5 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                    >
                      <FileCheck className="w-4 h-4" /> Start 5-Question Mastery Quiz
                    </button>
                    <p className="text-[10px] text-slate-500 mt-1.5">
                      Real published questions, graded by the server — self-reported scores are no longer accepted.
                    </p>
                  </div>
                )}
              </div>

              {quizWallHint && (
                <div className="p-4 rounded-xl bg-amber-950/40 border border-amber-500/40 text-xs space-y-2">
                  <div className="font-bold text-amber-300">
                    A Concept Wall on &quot;{quizWallHint}&quot; is blocking this topic.
                  </div>
                  <p className="text-amber-200/80 leading-relaxed">
                    The gate requires the mandatory revision first: attempt the quiz on the wall topic itself and reach
                    the pass mark — the wall then clears and every dependent topic unlocks.
                  </p>
                  <button
                    type="button"
                    onClick={() => {
                      const target = topics.find((t: any) => t.name === quizWallHint);
                      if (target) {
                        setSelectedTopic(target);
                        setQuizWallHint(null);
                      }
                    }}
                    className="px-3 py-1.5 rounded-lg bg-amber-500/20 hover:bg-amber-500/30 border border-amber-500/40 text-amber-200 text-[11px] font-bold cursor-pointer"
                  >
                    Jump to &quot;{quizWallHint}&quot; revision →
                  </button>
                </div>
              )}

              {quizResult && (
                <div
                  className={`p-4 rounded-xl border text-xs space-y-1.5 ${
                    quizResult.error
                      ? 'bg-rose-950/40 border-rose-500/40'
                      : quizResult.passed
                        ? 'bg-indigo-950/40 border-indigo-500/30'
                        : 'bg-amber-950/40 border-amber-500/40'
                  }`}
                >
                  {quizResult.error ? (
                    <div className="font-bold text-rose-300">Attempt failed: {quizResult.error}</div>
                  ) : (
                    <>
                      <div className="font-bold text-white flex items-center gap-1.5">
                        <Sparkles className="w-4 h-4 text-amber-400" />
                        Server-graded score: <span className="text-indigo-300">{quizResult.score_pct}%</span>
                        {' '}({quizResult.correct}/{quizResult.total_questions} correct) — state:{' '}
                        <span className="text-indigo-300">{quizResult.state}</span>
                        {quizResult.passed ? ' (quiz passed)' : ' (quiz failed)'}
                      </div>
                      <div className="text-slate-400">
                        Graded by the server from your answers — no self-reported scores.
                      </div>
                    </>
                  )}
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
