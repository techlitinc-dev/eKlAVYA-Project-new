import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Calendar,
  Check,
  ClipboardCheck,
  Copy,
  FileBarChart,
  KeyRound,
  Plus,
  RefreshCw,
  X,
} from 'lucide-react';
import { createHomeworkAssignment, getAssessments, getQuestions, toPanelError } from '../api';
import {
  formatAbsoluteIso,
  formatApiErrorBanner,
  formatRelativeTime,
} from '../format';
import type {
  AssessmentsQueryParams,
  AssessmentsResponse,
  AssignmentAssessmentItem,
  CreateHomeworkAssignmentRequest,
  CreateHomeworkAssignmentResponse,
  CustomTestAssessmentItem,
  PanelError,
  PyqQuestion,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { GlassCard } from '../../components/glass/GlassCard';
import { StatusPill, type StatusPillType } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';

export function extractSliceItems<T>(
  raw: { items?: T[] } | T[] | undefined
): { items: T[]; total: number } {
  if (Array.isArray(raw)) {
    return { items: raw, total: raw.length };
  }
  if (raw && Array.isArray(raw.items)) {
    return { items: raw.items, total: (raw as any).total ?? raw.items.length };
  }
  return { items: [], total: 0 };
}

export function filterByStatusAndDate<T extends { status?: string; created_at?: string; due_date?: string | null }>(
  items: T[],
  statusFilter: string,
  dateFilter: string
): T[] {
  return items.filter((item) => {
    if (statusFilter && statusFilter !== 'all') {
      const st = String(item.status || '').toLowerCase();
      if (st !== statusFilter.toLowerCase()) return false;
    }
    if (dateFilter) {
      const dt = String(item.created_at || item.due_date || '');
      if (!dt.startsWith(dateFilter)) return false;
    }
    return true;
  });
}

function assessmentStatusPill(raw: string): StatusPillType {
  const s = String(raw || '').toLowerCase();
  if (s === 'completed' || s === 'submitted') return 'COMPLETED';
  if (s === 'in_progress' || s === 'active') return 'IN_PROGRESS';
  if (s === 'abandoned' || s === 'expired') return 'FAILED';
  return 'SCHEDULED';
}

export interface SuperAdminAssessmentsProps {
  initialData?: AssessmentsResponse | null;
  initialError?: PanelError | null;
  assessmentsFetcher?: (params?: AssessmentsQueryParams) => Promise<AssessmentsResponse>;
  assignmentCreator?: (
    data: CreateHomeworkAssignmentRequest
  ) => Promise<CreateHomeworkAssignmentResponse>;
}

export const SuperAdminAssessments: React.FC<SuperAdminAssessmentsProps> = ({
  initialData = null,
  initialError = null,
  assessmentsFetcher = getAssessments,
  assignmentCreator = createHomeworkAssignment,
}) => {
  const [data, setData] = useState<AssessmentsResponse | null>(initialData);
  const [loading, setLoading] = useState<boolean>(!initialData && !initialError);
  const [error, setError] = useState<PanelError | null>(initialError);

  const [statusFilter, setStatusFilter] = useState('all');
  const [dateFilter, setDateFilter] = useState('');
  const [page, setPage] = useState(1);
  const [limit] = useState(20);
  const [copiedCode, setCopiedCode] = useState<string | null>(null);

  const [showCreateModal, setShowCreateModal] = useState(false);
  const [newTitle, setNewTitle] = useState('');
  const [newSubject, setNewSubject] = useState('physics');
  const [newTimeLimit, setNewTimeLimit] = useState(45);
  const [newDueDate, setNewDueDate] = useState(() => {
    const d = new Date(Date.now() + 7 * 86_400_000);
    return d.toISOString().split('T')[0];
  });
  const [newQuestionCount, setNewQuestionCount] = useState(4);
  const [availableQuestions, setAvailableQuestions] = useState<PyqQuestion[]>([]);
  const [selectedQuestionIds, setSelectedQuestionIds] = useState<string[]>([]);
  const [questionsLoading, setQuestionsLoading] = useState(false);
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState<string | null>(null);
  const [createdResult, setCreatedResult] = useState<CreateHomeworkAssignmentResponse | null>(null);

  const fetchAssessmentsSlice = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await assessmentsFetcher({ limit, offset: (page - 1) * limit });
      setData(res);
    } catch (err: unknown) {
      setError(toPanelError(err));
    } finally {
      setLoading(false);
    }
  }, [assessmentsFetcher, limit, page]);

  useEffect(() => {
    if (initialData || initialError) return;
    void fetchAssessmentsSlice();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [page]);

  const handleCopyCode = (code: string) => {
    if (!code) return;
    try {
      void navigator.clipboard?.writeText(code);
    } catch {
      // clipboard unavailable in headless/SSR
    }
    setCopiedCode(code);
    setTimeout(() => {
      setCopiedCode((prev) => (prev === code ? null : prev));
    }, 2000);
  };

  const loadSubjectQuestions = useCallback(async (subjectId: string) => {
    setQuestionsLoading(true);
    try {
      const res = await getQuestions({ subjectId, published: true, limit: 25, offset: 0 });
      const items = Array.isArray(res?.questions)
        ? res.questions
        : Array.isArray((res as any)?.items)
        ? (res as any).items
        : [];
      setAvailableQuestions(items);
    } catch {
      setAvailableQuestions([]);
    } finally {
      setQuestionsLoading(false);
    }
  }, []);

  const handleOpenCreateModal = () => {
    setCreateError(null);
    setCreatedResult(null);
    setSelectedQuestionIds([]);
    setShowCreateModal(true);
    void loadSubjectQuestions(newSubject);
  };

  const handleSubjectChange = (subject: string) => {
    setNewSubject(subject);
    setSelectedQuestionIds([]);
    void loadSubjectQuestions(subject);
  };

  const handleToggleQuestion = (qid: string) => {
    setSelectedQuestionIds((prev) =>
      prev.includes(qid) ? prev.filter((id) => id !== qid) : [...prev, qid]
    );
  };

  const handleCreateAssignment = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = newTitle.trim();
    if (!trimmed) {
      setCreateError('Please enter an assignment title.');
      return;
    }
    setCreating(true);
    setCreateError(null);
    try {
      const res = await assignmentCreator({
        title: trimmed,
        subjectId: newSubject,
        questionIds: selectedQuestionIds.length > 0 ? selectedQuestionIds : undefined,
        questionCount: selectedQuestionIds.length > 0 ? selectedQuestionIds.length : newQuestionCount,
        dueDate: newDueDate,
        timeLimitMinutes: newTimeLimit,
      });
      setCreatedResult(res);
      setNewTitle('');
      setSelectedQuestionIds([]);
      await fetchAssessmentsSlice();
    } catch (err: unknown) {
      setCreateError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setCreating(false);
    }
  };

  const testsSlice = useMemo(
    () => extractSliceItems<CustomTestAssessmentItem>(data?.custom_tests),
    [data]
  );
  const assignmentsSlice = useMemo(
    () => extractSliceItems<AssignmentAssessmentItem>(data?.assignments),
    [data]
  );

  const filteredTests = useMemo(
    () => filterByStatusAndDate(testsSlice.items, statusFilter, dateFilter),
    [testsSlice.items, statusFilter, dateFilter]
  );

  const filteredAssignments = useMemo(
    () =>
      assignmentsSlice.items.filter((a) => {
        if (dateFilter) {
          const dt = String(a.created_at || a.due_date || '');
          if (!dt.startsWith(dateFilter)) return false;
        }
        return true;
      }),
    [assignmentsSlice.items, dateFilter]
  );

  const customTestsColumns: Column<CustomTestAssessmentItem>[] = [
    {
      key: 'test_id',
      header: 'Test ID',
      render: (t) => <span className="font-mono text-xs font-bold text-[#6D28D9]">{t.test_id}</span>,
    },
    {
      key: 'student_id',
      header: 'Student',
      render: (t) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">
            {t.student_name || t.student_id}
          </span>
          {t.student_name && (
            <span className="block text-[10px] font-mono text-[var(--color-text-secondary)]">
              {t.student_id}
            </span>
          )}
        </div>
      ),
    },
    {
      key: 'exam',
      header: 'Exam & Subjects',
      render: (t) => (
        <span className="text-xs text-[var(--color-text-secondary)]">
          {`${t.exam} · ${(t.subjects || []).join(', ') || 'Mixed'}`}
        </span>
      ),
    },
    {
      key: 'question_count',
      header: 'Questions',
      render: (t) => <span className="font-bold tabular-nums">{t.question_count ?? 0}</span>,
    },
    {
      key: 'status',
      header: 'Status',
      render: (t) => (
        <StatusPill status={assessmentStatusPill(t.status)} label={t.status.toUpperCase()} />
      ),
    },
    {
      key: 'score',
      header: 'Score / Accuracy',
      render: (t) => (
        <span className="font-semibold text-[var(--color-text-primary)]">
          {t.score !== undefined && t.score !== null
            ? `${t.score}${t.accuracy !== undefined ? ` (${t.accuracy}%)` : ''}`
            : '—'}
        </span>
      ),
    },
    {
      key: 'created_at',
      header: 'Created',
      render: (t) =>
        t.created_at ? (
          <span
            className="font-mono text-xs text-[var(--color-text-secondary)] whitespace-nowrap"
            title={formatAbsoluteIso(t.created_at)}
          >
            {formatRelativeTime(t.created_at)}
          </span>
        ) : (
          <span>—</span>
        ),
    },
  ];

  const assignmentColumns: Column<AssignmentAssessmentItem>[] = [
    {
      key: 'assignment_id',
      header: 'Assignment ID',
      render: (a) => (
        <span className="font-mono text-xs font-bold text-[#6D28D9]">{a.assignment_id}</span>
      ),
    },
    {
      key: 'join_code',
      header: 'Join Code',
      render: (a) => {
        const code = a.join_code || a.joinCode || '';
        if (!code) {
          return <span className="text-xs text-[var(--color-text-secondary)]">—</span>;
        }
        return (
          <div className="inline-flex items-center gap-1.5">
            <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg bg-amber-500/15 border border-amber-500/35 font-mono text-xs font-extrabold tracking-widest text-amber-700">
              <KeyRound className="w-3 h-3" aria-hidden="true" />
              {code}
            </span>
            <button
              type="button"
              onClick={() => handleCopyCode(code)}
              aria-label={`Copy join code ${code}`}
              title="Copy 6-character join code"
              className="p-1.5 rounded-lg border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-[var(--color-text-secondary)] hover:text-[#6D28D9] cursor-pointer"
            >
              {copiedCode === code ? (
                <Check className="w-3.5 h-3.5 text-emerald-600" />
              ) : (
                <Copy className="w-3.5 h-3.5" />
              )}
            </button>
          </div>
        );
      },
    },
    {
      key: 'title',
      header: 'Title',
      render: (a) => <span className="font-bold text-[var(--color-text-primary)]">{a.title}</span>,
    },
    {
      key: 'creator',
      header: 'Creator',
      render: (a) => (
        <StatusPill
          status="INFO"
          label={`${a.creator_name || a.creator}`}
        />
      ),
    },
    { key: 'subject', header: 'Subject' },
    {
      key: 'question_count',
      header: 'Questions',
      render: (a) => <span className="font-bold tabular-nums">{a.question_count ?? 0}</span>,
    },
    {
      key: 'progress',
      header: 'Completed / Submissions',
      render: (a) => (
        <span className="font-mono text-xs font-bold">
          {`${a.completed_count ?? 0} / ${a.submissions_count ?? 0}`}
        </span>
      ),
    },
    {
      key: 'due_date',
      header: 'Due Date',
      render: (a) =>
        a.due_date ? (
          <span
            className="font-mono text-xs text-[var(--color-text-secondary)]"
            title={formatAbsoluteIso(a.due_date)}
          >
            {formatRelativeTime(a.due_date)}
          </span>
        ) : (
          <span className="text-xs text-[var(--color-text-secondary)]">None</span>
        ),
    },
  ];

  if (loading && !data) {
    return (
      <div className="space-y-4" data-testid="assessments-skeletons">
        <SkeletonLoader height={72} className="w-full rounded-2xl" />
        <SkeletonLoader height={220} className="w-full rounded-2xl" />
        <SkeletonLoader height={220} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && !data) {
    return (
      <GlassCard className="p-6 soft-3d-card">
        <ErrorState
          title="Failed to Load Assessments"
          message={formatApiErrorBanner(error)}
          onRetry={() => void fetchAssessmentsSlice()}
          retryLabel="Retry Assessments Request"
        />
      </GlassCard>
    );
  }

  return (
    <div className="space-y-6" data-testid="superadmin-assessments">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <ClipboardCheck className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>Assessments &amp; Assignments</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5 flex flex-wrap items-center gap-2">
            <span>Custom tests &amp; ecosystem homework assignments</span>
            {data?.generated_at && (
              <span title={formatAbsoluteIso(data.generated_at)}>
                {`· updated ${formatRelativeTime(data.generated_at)}`}
              </span>
            )}
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {data?.durability === 'volatile' && (
            <StatusPill status="PENDING" label="Volatile Feed" />
          )}
          <button
            type="button"
            onClick={handleOpenCreateModal}
            className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-gradient-to-r from-[#8B5CF6] to-[#6D28D9] text-white text-xs font-extrabold shadow-glow-purple cursor-pointer"
          >
            <Plus className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Create Homework Assignment</span>
          </button>
          <button
            type="button"
            onClick={() => void fetchAssessmentsSlice()}
            disabled={loading}
            className="min-h-[40px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {/* Created Assignment Join Code Banner */}
      {createdResult?.joinCode && (
        <GlassCard className="p-4 soft-3d-card border-emerald-500/40 bg-emerald-500/10 flex flex-wrap items-center justify-between gap-3">
          <div className="space-y-0.5">
            <div className="text-xs font-extrabold text-emerald-800 flex items-center gap-1.5">
              <KeyRound className="w-4 h-4 text-emerald-600" aria-hidden="true" />
              <span>Homework Assignment Created: {createdResult.title}</span>
            </div>
            <p className="text-xs text-[var(--color-text-secondary)]">
              Share this 6-character join code with parents and students ({createdResult.questionCount} questions, {createdResult.timeLimitMinutes} min):
            </p>
          </div>
          <div className="flex items-center gap-2">
            <span className="px-3.5 py-1.5 rounded-xl bg-white border border-emerald-500/40 font-mono text-base font-black tracking-widest text-[#6D28D9]">
              {createdResult.joinCode}
            </span>
            <button
              type="button"
              onClick={() => handleCopyCode(createdResult.joinCode)}
              className="min-h-[40px] inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer"
            >
              {copiedCode === createdResult.joinCode ? (
                <>
                  <Check className="w-3.5 h-3.5" /> Copied
                </>
              ) : (
                <>
                  <Copy className="w-3.5 h-3.5" /> Copy Code
                </>
              )}
            </button>
          </div>
        </GlassCard>
      )}

      {/* Create Homework Assignment Modal */}
      {showCreateModal && (
        <div
          role="dialog"
          aria-modal="true"
          aria-labelledby="create-assignment-heading"
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/60 backdrop-blur-sm p-4"
        >
          <GlassCard className="w-full max-w-2xl max-h-[90vh] overflow-y-auto p-6 soft-3d-card space-y-4">
            <div className="flex items-center justify-between border-b border-[var(--color-glass-border)] pb-3">
              <div>
                <h3
                  id="create-assignment-heading"
                  className="text-base font-extrabold text-[var(--color-text-primary)] flex items-center gap-2"
                >
                  <KeyRound className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
                  <span>Create Homework Assignment &amp; Generate Join Code</span>
                </h3>
                <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
                  Generates a 6-character join code that students can enter in CBT Tests and parents can track in Assignments.
                </p>
              </div>
              <button
                type="button"
                onClick={() => setShowCreateModal(false)}
                aria-label="Close assignment modal"
                className="p-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-[var(--color-text-secondary)] cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            {createError && (
              <div
                role="alert"
                className="p-3 rounded-xl bg-rose-500/10 border border-rose-500/30 text-xs font-bold text-rose-700"
              >
                {createError}
              </div>
            )}

            {createdResult?.joinCode && (
              <div className="p-4 rounded-xl bg-emerald-500/10 border border-emerald-500/35 flex flex-wrap items-center justify-between gap-3">
                <div>
                  <div className="text-xs font-extrabold text-emerald-800">
                    Assignment Ready — Join Code Generated
                  </div>
                  <div className="text-[11px] text-[var(--color-text-secondary)]">
                    {createdResult.title} · {createdResult.questionCount} questions
                  </div>
                </div>
                <div className="flex items-center gap-2">
                  <span className="px-3 py-1 rounded-lg bg-white border border-emerald-500/40 font-mono text-sm font-black tracking-widest text-[#6D28D9]">
                    {createdResult.joinCode}
                  </span>
                  <button
                    type="button"
                    onClick={() => handleCopyCode(createdResult.joinCode)}
                    className="px-3 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer"
                  >
                    {copiedCode === createdResult.joinCode ? 'Copied' : 'Copy'}
                  </button>
                </div>
              </div>
            )}

            <form onSubmit={handleCreateAssignment} className="space-y-4 text-xs">
              <div>
                <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                  Assignment Title *
                </label>
                <input
                  type="text"
                  required
                  maxLength={150}
                  value={newTitle}
                  onChange={(e) => setNewTitle(e.target.value)}
                  placeholder="e.g. Electrostatics Weekly Practice Drill"
                  className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/90 text-[var(--color-text-primary)]"
                />
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                <div>
                  <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                    Subject
                  </label>
                  <select
                    value={newSubject}
                    onChange={(e) => handleSubjectChange(e.target.value)}
                    className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/90 text-[var(--color-text-primary)]"
                  >
                    <option value="physics">Physics</option>
                    <option value="chemistry">Chemistry</option>
                    <option value="mathematics">Mathematics</option>
                    <option value="biology">Biology</option>
                  </select>
                </div>

                <div>
                  <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                    Time Limit (min)
                  </label>
                  <input
                    type="number"
                    min={5}
                    max={240}
                    value={newTimeLimit}
                    onChange={(e) => setNewTimeLimit(Number(e.target.value) || 45)}
                    className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/90 text-[var(--color-text-primary)]"
                  />
                </div>

                <div>
                  <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                    Due Date
                  </label>
                  <input
                    type="date"
                    value={newDueDate}
                    onChange={(e) => setNewDueDate(e.target.value)}
                    className="w-full min-h-[40px] px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/90 text-[var(--color-text-primary)]"
                  />
                </div>
              </div>

              <div className="p-3.5 rounded-xl border border-[var(--color-glass-border)] bg-white/70 space-y-2.5">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="font-bold text-[var(--color-text-primary)]">
                    PYQ Question Selection ({selectedQuestionIds.length > 0 ? `${selectedQuestionIds.length} selected` : `Auto-pick ${newQuestionCount} published questions`})
                  </span>
                  {selectedQuestionIds.length === 0 && (
                    <label className="flex items-center gap-1.5 text-[11px] font-bold text-[var(--color-text-secondary)]">
                      <span>Count:</span>
                      <input
                        type="number"
                        min={1}
                        max={20}
                        value={newQuestionCount}
                        onChange={(e) => setNewQuestionCount(Math.min(20, Math.max(1, Number(e.target.value) || 4)))}
                        className="w-16 px-2 py-1 rounded-lg border border-[var(--color-glass-border)] bg-white text-[var(--color-text-primary)]"
                      />
                    </label>
                  )}
                </div>

                {questionsLoading ? (
                  <p className="text-[11px] text-[var(--color-text-secondary)]">Loading published {newSubject} questions…</p>
                ) : availableQuestions.length === 0 ? (
                  <p className="text-[11px] text-[var(--color-text-secondary)]">
                    No individual questions loaded — the server will auto-select {newQuestionCount} published questions on create.
                  </p>
                ) : (
                  <div className="max-h-40 overflow-y-auto space-y-1.5 pr-1">
                    {availableQuestions.map((q) => {
                      const qid = q.id;
                      const checked = selectedQuestionIds.includes(qid);
                      const previewText = String(q.statementHtml || '')
                        .replace(/<[^>]+>/g, ' ')
                        .replace(/\s+/g, ' ')
                        .trim();
                      return (
                        <label
                          key={qid}
                          className="flex items-start gap-2 p-2 rounded-lg border border-[var(--color-glass-border)] bg-white/80 hover:bg-white cursor-pointer"
                        >
                          <input
                            type="checkbox"
                            checked={checked}
                            onChange={() => handleToggleQuestion(qid)}
                            className="mt-0.5 accent-[#7C3AED]"
                          />
                          <div className="min-w-0 flex-1">
                            <span className="font-mono text-[10px] font-bold text-[#6D28D9]">
                              {qid}
                            </span>
                            <p className="text-[11px] text-[var(--color-text-primary)] truncate">
                              {previewText}
                            </p>
                          </div>
                        </label>
                      );
                    })}
                  </div>
                )}
              </div>

              <div className="flex flex-wrap items-center justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setShowCreateModal(false)}
                  className="min-h-[40px] px-4 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 font-bold text-[var(--color-text-secondary)] cursor-pointer"
                >
                  Close
                </button>
                <button
                  type="submit"
                  disabled={creating}
                  className="min-h-[40px] inline-flex items-center gap-1.5 px-4 py-2 rounded-xl bg-gradient-to-r from-[#8B5CF6] to-[#6D28D9] text-white font-extrabold cursor-pointer disabled:opacity-50"
                >
                  <Plus className="w-3.5 h-3.5" />
                  <span>{creating ? 'Creating…' : 'Create & Generate Code'}</span>
                </button>
              </div>
            </form>
          </GlassCard>
        </div>
      )}

      {/* Filters (Status & Date) */}
      <GlassCard className="p-4 soft-3d-card flex flex-wrap items-center gap-4 text-xs">
        <label className="flex items-center gap-2 font-bold text-[var(--color-text-primary)]">
          <span>Status:</span>
          <select
            aria-label="Filter by assessment status"
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="min-h-[38px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
          >
            <option value="all">All Statuses</option>
            <option value="scheduled">Scheduled</option>
            <option value="in_progress">In Progress</option>
            <option value="completed">Completed</option>
            <option value="submitted">Submitted</option>
            <option value="abandoned">Abandoned</option>
          </select>
        </label>

        <label className="flex items-center gap-2 font-bold text-[var(--color-text-primary)]">
          <Calendar className="w-3.5 h-3.5 text-[#7C3AED]" aria-hidden="true" />
          <span>Date prefix:</span>
          <input
            type="date"
            aria-label="Filter by date"
            value={dateFilter}
            onChange={(e) => setDateFilter(e.target.value)}
            className="min-h-[38px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
          />
        </label>

        {(statusFilter !== 'all' || dateFilter) && (
          <button
            type="button"
            onClick={() => {
              setStatusFilter('all');
              setDateFilter('');
            }}
            className="px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/70 font-bold text-[#5B21B6] cursor-pointer"
          >
            Reset Filters
          </button>
        )}
      </GlassCard>

      {/* Section 1: Custom Tests */}
      <GlassCard className="p-5 soft-3d-card space-y-3">
        <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
          <FileBarChart className="w-4 h-4 text-[#7C3AED]" aria-hidden="true" />
          <span>{`Custom Tests (${testsSlice.total})`}</span>
        </h3>
        <DataTable
          caption="Custom Tests"
          columns={customTestsColumns}
          rows={filteredTests}
          loading={loading}
          page={page}
          pageSize={limit}
          totalRows={testsSlice.total}
          onPageChange={(next) => setPage(next)}
          emptyTitle="No custom tests recorded"
          emptyMessage="Student custom CPYQB tests will appear here once generated."
        />
      </GlassCard>

      {/* Section 2: Homework Assignments */}
      <GlassCard className="p-5 soft-3d-card space-y-3">
        <h3 className="text-sm font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
          <ClipboardCheck className="w-4 h-4 text-emerald-600" aria-hidden="true" />
          <span>{`Assignments (${assignmentsSlice.total})`}</span>
        </h3>
        <DataTable
          caption="Homework Assignments"
          columns={assignmentColumns}
          rows={filteredAssignments}
          loading={loading}
          page={page}
          pageSize={limit}
          totalRows={assignmentsSlice.total}
          onPageChange={(next) => setPage(next)}
          emptyTitle="No homework assignments recorded"
          emptyMessage="Parent and mentor assignments will appear here once created."
        />
      </GlassCard>
    </div>
  );
};

export default SuperAdminAssessments;
