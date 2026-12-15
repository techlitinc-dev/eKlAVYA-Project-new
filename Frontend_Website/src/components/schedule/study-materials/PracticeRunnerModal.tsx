import React, { useMemo, useState } from 'react';
import {
  CheckCircle2,
  XCircle,
  ChevronLeft,
  ChevronRight,
  Loader2,
  Trophy,
  RotateCcw,
} from 'lucide-react';
import ModalShell from './ModalShell';
import { LatexRenderer } from '../../LatexRenderer';
import {
  PracticeGrade,
  PracticeQuestion,
  PracticeSet,
  studyMaterialsApi,
} from '../../../services/studyMaterialsApi';

interface PracticeRunnerModalProps {
  setId: string;
  sets: PracticeSet[];
  onClose: () => void;
}

interface RunnerQuestion extends PracticeQuestion {
  origin: 'original' | 'pyq';
}

const DIFF_BADGE: Record<string, string> = {
  easy: 'bg-emerald-500/15 text-emerald-300 border-emerald-400/25',
  medium: 'bg-amber-500/15 text-amber-300 border-amber-400/25',
  hard: 'bg-rose-500/15 text-rose-300 border-rose-400/25',
};

export const PracticeRunnerModal: React.FC<PracticeRunnerModalProps> = ({
  setId,
  sets,
  onClose,
}) => {
  const activeSet: PracticeSet | undefined = sets.find((s) => s.set_id === setId) || sets[0];
  const [selectedSetId, setSelectedSetId] = useState<string>(activeSet?.set_id || setId);
  const currentSet = sets.find((s) => s.set_id === selectedSetId) || activeSet;

  const questions: RunnerQuestion[] = useMemo(() => {
    if (!currentSet) return [];
    return [
      ...currentSet.original_questions.map((q) => ({ ...q, origin: 'original' as const })),
      ...currentSet.pyq_questions.map((q) => ({ ...q, origin: 'pyq' as const })),
    ];
  }, [currentSet]);

  const [answers, setAnswers] = useState<Record<string, string>>({});
  const [grade, setGrade] = useState<PracticeGrade | null>(null);
  const [submitting, setSubmitting] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  const [index, setIndex] = useState<number>(0);

  if (!currentSet) return null;

  const q = questions[index];
  const answeredCount = questions.filter((qq) => (answers[qq.question_id] || '').toString().trim() !== '').length;
  const gradeById: Record<string, PracticeGrade['results'][number]> = {};
  if (grade) for (const r of grade.results) gradeById[r.question_id] = r;

  const select = (qid: string, value: string) => {
    if (grade) return; // locked after submit
    setAnswers((prev) => ({ ...prev, [qid]: value }));
  };

  const submit = async () => {
    if (submitting || answeredCount === 0) return;
    setSubmitting(true);
    setError(null);
    try {
      const res = await studyMaterialsApi.submitPractice(currentSet.set_id, answers);
      setGrade(res.data);
    } catch (e: any) {
      setError(e?.message || 'Submission failed. Please try again.');
    } finally {
      setSubmitting(false);
    }
  };

  const reset = () => {
    setGrade(null);
    setAnswers({});
    setIndex(0);
  };

  const result = q ? gradeById[q.question_id] : undefined;

  return (
    <ModalShell
      title={currentSet.title}
      subtitle={`${currentSet.question_count} questions • answer all, then submit to see step-by-step solutions`}
      onClose={onClose}
      wide
    >
      <div className="space-y-4">
        {/* set switcher */}
        {sets.length > 1 && !grade && (
          <div className="flex flex-wrap gap-1.5">
            {sets.map((s) => (
              <button
                key={s.set_id}
                onClick={() => {
                  setSelectedSetId(s.set_id);
                  setAnswers({});
                  setGrade(null);
                  setIndex(0);
                }}
                className={`px-3 py-1.5 rounded-xl text-[10px] font-bold border transition-all cursor-pointer ${
                  s.set_id === currentSet.set_id
                    ? 'bg-[var(--color-primary)]/25 text-white border-[var(--color-primary)]/50'
                    : 'bg-[var(--color-glass-surface)] text-[var(--color-text-secondary)] border-[var(--color-glass-border)] hover:bg-[var(--color-pressed-overlay)]'
                }`}
              >
                {s.title.length > 42 ? s.title.slice(0, 42) + '…' : s.title} ({s.question_count})
              </button>
            ))}
          </div>
        )}

        {/* progress dots */}
        <div className="flex items-center gap-1 flex-wrap">
          {questions.map((qq, i) => {
            const answered = (answers[qq.question_id] || '').toString().trim() !== '';
            const g = gradeById[qq.question_id];
            return (
              <button
                key={qq.question_id}
                onClick={() => setIndex(i)}
                className={`w-6 h-6 rounded-lg text-[9px] font-extrabold border transition-all cursor-pointer ${
                  i === index
                    ? 'bg-[var(--color-primary)] text-white border-[var(--color-primary)]'
                    : g
                      ? g.is_correct
                        ? 'bg-emerald-500/25 text-emerald-300 border-emerald-400/40'
                        : 'bg-rose-500/25 text-rose-300 border-rose-400/40'
                      : answered
                        ? 'bg-sky-500/25 text-sky-300 border-sky-400/40'
                        : 'bg-[var(--color-glass-surface)] text-[var(--color-text-disabled)] border-[var(--color-glass-border)]'
                }`}
              >
                {i + 1}
              </button>
            );
          })}
          <span className="ml-2 text-[10px] text-[var(--color-text-secondary)]">
            {answeredCount}/{questions.length} answered
          </span>
        </div>

        {/* question card */}
        {q && (
          <div className="rounded-2xl border border-[var(--color-glass-border)] bg-[var(--color-glass-surface)] p-5 space-y-4">
            <div className="flex flex-wrap items-center gap-1.5">
              <span className={`px-2 py-0.5 rounded-full text-[9px] font-bold border ${DIFF_BADGE[q.difficulty]}`}>
                {q.difficulty}
              </span>
              <span className="px-2 py-0.5 rounded-full text-[9px] font-bold bg-[var(--color-glass-surface-strong)] text-[var(--color-text-secondary)]">
                {q.question_type === 'NUMERICAL' ? 'Numerical' : 'MCQ'}
              </span>
              <span className="px-2 py-0.5 rounded-full text-[9px] font-bold bg-[var(--color-glass-surface-strong)] text-[var(--color-text-secondary)]">
                {q.origin === 'pyq' ? `PYQ • ${q.source_exam}` : 'eKlAVYA Original'}
              </span>
            </div>

            <LatexRenderer content={q.question_html} className="text-[13px] text-white leading-6" />

            {q.question_type === 'MCQ' ? (
              <div className="grid grid-cols-1 gap-2">
                {q.options.map((o) => {
                  const selected = answers[q.question_id] === o.key;
                  const g = gradeById[q.question_id];
                  let style =
                    'border-[var(--color-glass-border)] bg-[var(--color-glass-surface)] hover:border-[var(--color-primary)]/50 hover:bg-[var(--color-pressed-overlay)]';
                  if (selected && !g) style = 'border-[var(--color-primary)] bg-[var(--color-primary)]/20';
                  if (g) {
                    if (o.key === g.correct_option)
                      style = 'border-emerald-400 bg-emerald-500/15';
                    else if (selected)
                      style = 'border-rose-400 bg-rose-500/15';
                    else style = 'border-[var(--color-glass-border)] bg-[var(--color-glass-surface)] opacity-60';
                  }
                  return (
                    <button
                      key={o.key}
                      onClick={() => select(q.question_id, o.key)}
                      disabled={!!g}
                      className={`flex items-start gap-2.5 px-3.5 py-2.5 rounded-xl border text-left transition-all ${style} ${g ? 'cursor-default' : 'cursor-pointer'}`}
                    >
                      <span className="flex-shrink-0 w-5 h-5 rounded-full bg-[var(--color-glass-surface-strong)] flex items-center justify-center text-[10px] font-extrabold text-white mt-0.5">
                        {o.key}
                      </span>
                      <LatexRenderer
                        content={o.html}
                        className="text-xs text-[var(--color-text-primary)] leading-5"
                      />
                    </button>
                  );
                })}
              </div>
            ) : (
              <div className="flex items-center gap-2">
                <input
                  type="text"
                  value={answers[q.question_id] || ''}
                  disabled={!!gradeById[q.question_id]}
                  onChange={(e) => select(q.question_id, e.target.value)}
                  placeholder="Enter numerical answer"
                  className="flex-1 px-3.5 py-2.5 rounded-xl bg-[var(--color-glass-surface)] border border-[var(--color-glass-border)] text-sm text-white placeholder:text-[var(--color-text-disabled)] focus:outline-none focus:border-[var(--color-primary)] disabled:opacity-60"
                />
              </div>
            )}

            {/* solution */}
            {result && (
              <div
                className={`rounded-xl border p-4 space-y-2 ${
                  result.is_correct
                    ? 'border-emerald-400/30 bg-emerald-500/10'
                    : 'border-rose-400/30 bg-rose-500/10'
                }`}
              >
                <div className="flex items-center gap-1.5 text-[11px] font-extrabold">
                  {result.is_correct ? (
                    <>
                      <CheckCircle2 className="w-4 h-4 text-emerald-300" />
                      <span className="text-emerald-300">Correct</span>
                    </>
                  ) : (
                    <>
                      <XCircle className="w-4 h-4 text-rose-300" />
                      <span className="text-rose-300">Incorrect</span>
                      {result.correct_option && (
                        <span className="text-[var(--color-text-secondary)] font-bold ml-1">
                          — correct answer: {result.correct_option}
                        </span>
                      )}
                    </>
                  )}
                </div>
                {result.solution_html && (
                  <div>
                    <div className="text-[10px] font-extrabold uppercase tracking-wider text-[var(--color-text-secondary)] mb-1">
                      Solution
                    </div>
                    <LatexRenderer
                      content={result.solution_html}
                      className="text-xs text-[var(--color-text-primary)] leading-6"
                    />
                  </div>
                )}
              </div>
            )}
          </div>
        )}

        {/* footer controls */}
        {error && <p className="text-[11px] text-rose-300">{error}</p>}

        {grade && (
          <div className="flex items-center gap-3 rounded-2xl border border-[var(--color-warning)]/30 bg-[var(--color-warning)]/10 px-4 py-3">
            <Trophy className="w-5 h-5 text-[var(--color-warning)]" />
            <div className="flex-1">
              <div className="text-xs font-extrabold text-white">
                Score: {grade.correct}/{grade.total} ({grade.score_percent}%)
              </div>
              <div className="text-[10px] text-[var(--color-text-secondary)]">
                Review the solutions above, then retry or close.
              </div>
            </div>
            <button
              onClick={reset}
              className="flex items-center gap-1.5 px-3 py-1.5 rounded-xl text-[10px] font-extrabold bg-[var(--color-glass-surface-strong)] text-white hover:bg-[var(--color-glass-surface-strong)] transition-all cursor-pointer"
            >
              <RotateCcw className="w-3 h-3" />
              Retry
            </button>
          </div>
        )}

        <div className="flex items-center justify-between pt-1">
          <div className="flex items-center gap-2">
            <button
              onClick={() => setIndex((i) => Math.max(0, i - 1))}
              disabled={index === 0}
              className="flex items-center gap-1 px-3 py-1.5 rounded-xl text-[10px] font-bold bg-[var(--color-glass-surface)] text-[var(--color-text-secondary)] hover:bg-[var(--color-pressed-overlay)] disabled:opacity-40 transition-all cursor-pointer"
            >
              <ChevronLeft className="w-3.5 h-3.5" />
              Prev
            </button>
            <button
              onClick={() => setIndex((i) => Math.min(questions.length - 1, i + 1))}
              disabled={index === questions.length - 1}
              className="flex items-center gap-1 px-3 py-1.5 rounded-xl text-[10px] font-bold bg-[var(--color-glass-surface)] text-[var(--color-text-secondary)] hover:bg-[var(--color-pressed-overlay)] disabled:opacity-40 transition-all cursor-pointer"
            >
              Next
              <ChevronRight className="w-3.5 h-3.5" />
            </button>
          </div>
          {!grade && (
            <button
              onClick={submit}
              disabled={submitting || answeredCount === 0}
              className="flex items-center gap-2 px-5 py-2 rounded-xl text-[11px] font-extrabold bg-[var(--color-primary)] text-white hover:bg-[var(--color-primary-variant)] hover:text-[var(--color-glass-bg-gradient-start)] transition-all disabled:opacity-50 disabled:cursor-not-allowed cursor-pointer"
            >
              {submitting && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
              Submit answers ({answeredCount})
            </button>
          )}
        </div>
      </div>
    </ModalShell>
  );
};

export default PracticeRunnerModal;
