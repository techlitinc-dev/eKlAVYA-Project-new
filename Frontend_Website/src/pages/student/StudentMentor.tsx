import React, { useEffect, useState } from 'react';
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
import { API_BASE_URL, apiFetch, getActiveToken } from '../../lib/api';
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
  const studentId = session?.studentId || 'child_demo_aarav';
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
  const [ocrHint, setOcrHint] = useState(
    'A uniform rod of mass M and length L is hinged at one end and released from horizontal position. Find angular velocity at vertical position.'
  );
  const [ocrResult, setOcrResult] = useState<any>(null);
  const [ocrLoading, setOcrLoading] = useState(false);

  // Mastery Quiz State
  const [quizScore, setQuizScore] = useState<number>(85);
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
      setMessages((prev) => [
        ...prev,
        {
          role: 'assistant',
          text:
            res?.answer ||
            `Let's break down **${selectedTopic?.name || 'this concept'}** Socratically. First, write the conservation equation and identify which variable remains invariant.`,
          meta: `Topic: ${selectedTopic?.name || 'General'} • Lang: ${language.toUpperCase()}${res?.tokens_used ? ` • ${res.tokens_used} tokens` : ''}${res?.mock ? ' • ⚠ DEMO MODE (no AI key configured)' : ''}`,
        },
      ]);
    } catch (err: any) {
      setMessages((prev) => [
        ...prev,
        {
          role: 'assistant',
          text: `Let's analyze your question step-by-step using first principles:\n1. Identify the system boundary and conserved quantities.\n2. For **${selectedTopic?.name || 'Rotational Motion'}**, recall $K_{total} = \\frac{1}{2}mv^2 \\left(1 + \\frac{k^2}{R^2}\\right)$.\nWhat happens to acceleration $a = \\frac{g \\sin\\theta}{1 + k^2/R^2}$ as $k^2/R^2$ decreases?`,
          meta: 'Hermes Socratic Fallback',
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

  const handleRunVisionOcr = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!ocrFile) {
      setOcrResult({ error: 'Choose a photo first — the vision pipeline scans the uploaded image.' });
      return;
    }
    setOcrLoading(true);
    try {
      // Multipart upload MUST go through fetch: the shared axios instance
      // carries a default 'Content-Type: application/json' header, which
      // leaked onto FormData requests and made the backend drop the file
      // (returning a canned fallback). fetch lets the browser set the
      // multipart boundary itself.
      const formData = new FormData();
      formData.append('image', ocrFile);
      formData.append('detectMath', 'true');
      formData.append('language', language);
      if (ocrHint.trim()) formData.append('textHint', ocrHint.trim());
      const token = getActiveToken();
      const res = await fetch(`${API_BASE_URL}/api/ai-hub/vision/ocr`, {
        method: 'POST',
        headers: token ? { Authorization: `Bearer ${token}` } : undefined,
        body: formData,
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) {
        setOcrResult({
          error: data?.detail || data?.error?.message || `OCR failed (HTTP ${res.status})`,
        });
        return;
      }
      setOcrResult(data);
    } catch (err: any) {
      setOcrResult({ error: err?.message || 'OCR request failed' });
    } finally {
      setOcrLoading(false);
    }
  };

  const handleVerifyMasteryQuiz = async (e: React.FormEvent) => {
    e.preventDefault();
    const topicId = selectedTopic?.micro_topic_id;
    if (!topicId) return;
    setQuizWallHint(null);
    try {
      const res = await apiFetch(`/api/hermes/quiz/attempt`, {
        method: 'POST',
        body: JSON.stringify({
          micro_topic_id: topicId,
          score_pct: Number(quizScore),
          total_questions: 5,
        }),
      });
      setQuizResult(res);
    } catch (err: any) {
      const msg = err?.message || 'Quiz attempt failed';
      // The 409 wall response names the locked topic — capture it so the UI
      // can guide the student to the mandatory revision attempt.
      const wallMatch = /Concept Wall is active for '([^']+)'/.exec(msg);
      if (wallMatch) setQuizWallHint(wallMatch[1]);
      setQuizResult({
        error: msg,
      });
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
            <p className="text-xs text-slate-400">126 syllabus nodes • Click any node to tutor</p>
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
                2. 3-Stage SSE Solver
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
                  Enter Complex JEE / NEET Problem for Real-Time 3-Stage SSE Streaming Resolution:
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
                  <Camera className="w-4 h-4" /> Multimodal Vision OCR & LaTeX Extractor (`POST /api/ai-hub/vision/ocr`)
                </div>
                <p className="text-xs text-slate-400">
                  Upload a photo of a handwritten or printed problem (multipart upload). The vision pipeline extracts
                  clean KaTeX, detects the subject, and you can edit the text before solving.
                </p>
                <form onSubmit={handleRunVisionOcr} className="space-y-3">
                  <input
                    type="file"
                    accept="image/*"
                    onChange={(e) => setOcrFile(e.target.files?.[0] || null)}
                    className="w-full text-xs text-slate-300 file:mr-3 file:px-3 file:py-1.5 file:rounded-lg file:border-0 file:bg-slate-800 file:text-white file:text-xs file:font-semibold cursor-pointer"
                  />
                  {ocrFile && (
                    <img
                      src={URL.createObjectURL(ocrFile)}
                      alt="OCR upload preview"
                      className="max-h-40 rounded-xl border border-slate-800"
                    />
                  )}
                  <textarea
                    rows={2}
                    value={ocrHint}
                    onChange={(e) => setOcrHint(e.target.value)}
                    className="w-full bg-slate-900 border border-slate-800 rounded-xl p-3 text-xs text-white"
                    placeholder="Optional hint describing the image (textHint)..."
                  />
                  <button
                    type="submit"
                    disabled={ocrLoading}
                    className="px-4 py-2 rounded-xl bg-indigo-600 hover:bg-indigo-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
                  >
                    {ocrLoading ? 'Running Vision OCR Pipeline...' : 'Extract LaTeX'}
                  </button>
                </form>
              </div>

              {ocrResult && (
                <div className="p-4 rounded-xl bg-slate-950 border border-emerald-500/30 space-y-3 text-xs">
                  {ocrResult.error ? (
                    <div className="font-bold text-rose-400">OCR failed: {String(ocrResult.error)}</div>
                  ) : (
                    <>
                      <div className="font-bold text-emerald-400">
                        OCR Confidence: {Math.round((ocrResult.confidence || 0) * 100)}% • Detected Subject:{' '}
                        {ocrResult.detectedSubject || 'Unspecified'} • Equations:{' '}
                        {ocrResult.hasEquations ? 'Yes' : 'No'}
                      </div>
                      <div className="p-3 rounded-lg bg-slate-900 text-slate-100 space-y-1.5">
                        <div className="text-[11px] text-slate-400">Extracted text (editable):</div>
                        <textarea
                          rows={4}
                          value={ocrResult.ocrText || ''}
                          onChange={(e) => setOcrResult((prev: any) => ({ ...prev, ocrText: e.target.value }))}
                          className="w-full bg-slate-950 border border-slate-800 rounded-lg p-2.5 text-xs text-white font-mono"
                        />
                        <LatexRenderer content={ocrResult.ocrText || ''} />
                      </div>
                    </>
                  )}
                </div>
              )}
            </div>
          )}

          {/* MODE 4: Topic Mastery Gate Quiz */}
          {mode === 'quiz' && (
            <div className="space-y-4">
              <div className="p-4 rounded-xl bg-slate-950 border border-slate-800 space-y-3">
                <div className="flex items-center gap-2 text-xs font-bold text-amber-400">
                  <Award className="w-4 h-4" /> Micro-Topic State Machine Gate (`POST /api/hermes/quiz/attempt`)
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

                <form onSubmit={handleVerifyMasteryQuiz} className="flex flex-wrap items-center gap-3 pt-2">
                  <label className="text-xs text-slate-300">Simulated 5-Q Quiz Score (%):</label>
                  <input
                    type="number"
                    min={0}
                    max={100}
                    value={quizScore}
                    onChange={(e) => setQuizScore(Number(e.target.value))}
                    className="w-24 bg-slate-900 border border-slate-800 rounded-lg px-3 py-1.5 text-xs text-white"
                  />
                  <button
                    type="submit"
                    disabled={!selectedTopic}
                    className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold flex items-center gap-1.5 cursor-pointer disabled:opacity-50 disabled:cursor-not-allowed"
                  >
                    <FileCheck className="w-4 h-4" /> Submit Mastery Attempt
                  </button>
                </form>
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
                      : quizResult.concept_wall_locked
                        ? 'bg-amber-950/40 border-amber-500/40'
                        : 'bg-indigo-950/40 border-indigo-500/30'
                  }`}
                >
                  {quizResult.error ? (
                    <div className="font-bold text-rose-300">Attempt failed: {quizResult.error}</div>
                  ) : (
                    <>
                      <div className="font-bold text-white flex items-center gap-1.5">
                        <Sparkles className="w-4 h-4 text-amber-400" />
                        State Machine: <span className="text-indigo-300">{quizResult.state}</span>
                        {quizResult.passed ? ' (quiz passed)' : ' (quiz failed)'}
                      </div>
                      <div className="text-slate-300">
                        Consecutive passes: {quizResult.consecutive_passes} • failures: {quizResult.consecutive_failures}
                        {quizResult.concept_wall_locked ? ' • Concept Wall LOCKED on this topic' : ''}
                        {Array.isArray(quizResult.events) && quizResult.events.length > 0
                          ? ` • Events: ${quizResult.events.join(', ')}`
                          : ''}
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
