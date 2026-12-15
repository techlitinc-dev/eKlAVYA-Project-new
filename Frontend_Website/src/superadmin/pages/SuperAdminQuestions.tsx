import React, { useEffect, useState, useCallback, useMemo } from 'react';
import {
  BookOpen,
  Plus,
  Trash2,
  Edit2,
  Search,
  RefreshCw,
  X,
  AlertCircle,
  Eye,
  EyeOff,
  Upload,
  FileSpreadsheet,
} from 'lucide-react';
import {
  getQuestions,
  createQuestion,
  updateQuestion,
  deleteQuestion,
  toPanelError,
} from '../api';
import { api } from '../../lib/api';
import { logLocalAudit } from '../localAudit';
import type { PyqQuestion, PYQQuestionUpsertRequest, PyqQuestionOption } from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { FilterBar, type FilterGroup } from '../../components/glass/FilterBar';
import { StatusPill } from '../../components/glass/StatusPill';
import { ConfirmDialog } from '../../components/glass/ConfirmDialog';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';
import { LatexRenderer } from '../../components/LatexRenderer';

export const SuperAdminQuestions: React.FC = () => {
  const [questions, setQuestions] = useState<PyqQuestion[]>([]);
  const [totalCount, setTotalCount] = useState<number>(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [statusBanner, setStatusBanner] = useState<{ message: string; isError?: boolean } | null>(null);

  // Filters (server-side params)
  const [examId, setExamId] = useState('all');
  const [subjectId, setSubjectId] = useState('all');
  const [search, setSearch] = useState('');

  // Delete Dialog state
  const [deleteTarget, setDeleteTarget] = useState<PyqQuestion | null>(null);

  // Editor Drawer State (null = closed; empty id = new; populated = edit)
  const [editingQuestion, setEditingQuestion] = useState<PYQQuestionUpsertRequest | null>(null);
  const [editorId, setEditorId] = useState<string | null>(null);

  const fetchQuestions = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await getQuestions({
        examId: examId === 'all' ? undefined : examId,
        subjectId: subjectId === 'all' ? undefined : subjectId,
        search: search.trim() ? search.trim() : undefined,
      });
      setQuestions(res.questions || []);
      setTotalCount(res.totalCount || res.questions?.length || 0);
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setError(panelErr.detail || panelErr.message);
    } finally {
      setLoading(false);
    }
  }, [examId, subjectId, search]);

  useEffect(() => {
    fetchQuestions();
  }, [fetchQuestions]);

  const handleDeleteConfirm = async () => {
    if (!deleteTarget) return;
    const targetId = deleteTarget.id;
    setDeleteTarget(null);

    try {
      const res = await deleteQuestion(targetId);
      setStatusBanner({ message: res.message });
      logLocalAudit('delete_question', targetId, res.message);
      await fetchQuestions();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Delete failed: ${detail}`, isError: true });
      logLocalAudit('delete_question', targetId, `FAILED: ${detail}`);
    }
  };

  const handlePublishToggle = async (q: any) => {
    try {
      const res = await api.post(`/api/superadmin/questions/${encodeURIComponent(q.id)}/publish`, {
        published: q.published === false,
      });
      setStatusBanner({ message: res.data?.message || 'Updated' });
      await fetchQuestions();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setStatusBanner({ message: `Publish toggle failed: ${panelErr.detail || panelErr.message}`, isError: true });
    }
  };

  // Bulk CSV import + PDF upload state
  const [csvText, setCsvText] = useState('');
  const [importMsg, setImportMsg] = useState<string | null>(null);
  const [showImport, setShowImport] = useState(false);
  const [pdfMsg, setPdfMsg] = useState<string | null>(null);
  const [coverage, setCoverage] = useState<any>(null);
  const [showCoverage, setShowCoverage] = useState(false);

  const loadCoverage = async () => {
    try {
      const res = await api.get('/api/superadmin/pyq-coverage');
      setCoverage(res.data);
    } catch {}
  };

  React.useEffect(() => {
    loadCoverage();
  }, []);

  const handleCsvImport = async () => {
    setImportMsg(null);
    try {
      const res = await api.post('/api/superadmin/questions/import-csv', { csv: csvText });
      setImportMsg(`Imported ${res.data.imported}, skipped ${res.data.skipped}${res.data.errors?.length ? `, ${res.data.errors.length} errors` : ''}`);
      setCsvText('');
      await fetchQuestions();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setImportMsg(`Import failed: ${panelErr.detail || panelErr.message}`);
    }
  };

  const handlePdfUpload = async (file: File) => {
    setPdfMsg(null);
    try {
      const form = new FormData();
      form.append('file', file);
      form.append('examId', examId === 'all' ? 'jee_main' : examId);
      form.append('year', String(new Date().getFullYear() - 1));
      form.append('sourceRef', `Uploaded paper: ${file.name}`);
      const res = await api.post('/api/superadmin/pyq-documents/upload', form, {
        headers: { 'Content-Type': 'multipart/form-data' },
      });
      setPdfMsg(res.data?.message || 'Uploaded');
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      setPdfMsg(`Upload failed: ${panelErr.detail || panelErr.message}`);
    }
  };

  // FilterBar groups
  const filterGroups: FilterGroup[] = useMemo(
    () => [
      {
        id: 'examId',
        label: 'Exam',
        options: [
          { label: 'All Exams', value: 'all' },
          { label: 'JEE Main', value: 'jee_main' },
          { label: 'JEE Advanced', value: 'jee_advanced' },
          { label: 'NEET', value: 'neet' },
          { label: 'MHT-CET', value: 'mht_cet' },
        ],
        selectedValue: examId,
      },
      {
        id: 'subjectId',
        label: 'Subject',
        options: [
          { label: 'All Subjects', value: 'all' },
          { label: 'Physics', value: 'physics' },
          { label: 'Chemistry', value: 'chemistry' },
          { label: 'Mathematics', value: 'mathematics' },
          { label: 'Biology', value: 'biology' },
        ],
        selectedValue: subjectId,
      },
    ],
    [examId, subjectId]
  );

  const handleFilterChange = (id: string, val: string) => {
    if (id === 'examId') setExamId(val);
    if (id === 'subjectId') setSubjectId(val);
  };

  const handleFilterReset = () => {
    setExamId('all');
    setSubjectId('all');
    setSearch('');
  };

  // Open Editor for New Question
  const handleOpenNewQuestion = () => {
    setEditorId(null);
    setEditingQuestion({
      examId: 'jee_main',
      exam: 'JEE Main',
      subjectId: 'physics',
      subject: 'Physics',
      chapter: 'Rotational Motion',
      topic: 'Moment of Inertia & Rolling Motion',
      year: new Date().getFullYear(),
      shift: '29 Jan Shift 1',
      type: 'MCQ',
      difficulty: 'medium',
      revisionZone: 'high_yield',
      ncertPages: 'Class 11, pp. 164-172',
      statementHtml: 'A solid sphere rolls down an inclined plane without slipping. Calculate its acceleration.',
      options: [
        { id: 'A', text: '5/7 g sin θ' },
        { id: 'B', text: '3/5 g sin θ' },
        { id: 'C', text: '1/2 g sin θ' },
        { id: 'D', text: 'g sin θ' },
      ],
      correctOption: 'A',
      numericalAnswer: undefined,
      numericalTolerance: 0.1,
      correctMarks: 4,
      negativeMarks: -1,
      solutionHtml: 'Linear acceleration a = (g sin θ) / (1 + I / MR²). For a solid sphere I = 2/5 MR², so a = 5/7 g sin θ.',
      commonMistakeType: 'formula_mixup',
    });
  };

  // Open Editor for Existing Question
  const handleOpenEditQuestion = (q: PyqQuestion) => {
    setEditorId(q.id);
    let parsedOptions: PyqQuestionOption[] = [];
    if (Array.isArray(q.options)) {
      parsedOptions = q.options;
    } else if (typeof q.options === 'string') {
      try {
        parsedOptions = JSON.parse(q.options);
      } catch {
        parsedOptions = [
          { id: 'A', text: 'Option A' },
          { id: 'B', text: 'Option B' },
          { id: 'C', text: 'Option C' },
          { id: 'D', text: 'Option D' },
        ];
      }
    }

    setEditingQuestion({
      id: q.id,
      examId: q.examId,
      exam: q.exam,
      subjectId: q.subjectId,
      subject: q.subject,
      chapter: q.chapter,
      topic: q.topic,
      year: q.year,
      shift: q.shift,
      type: q.type,
      difficulty: q.difficulty,
      revisionZone: q.revisionZone,
      ncertPages: q.ncertPages,
      statementHtml: q.statementHtml,
      options: parsedOptions.length ? parsedOptions : undefined,
      correctOption: q.correctOption || undefined,
      numericalAnswer: q.numericalAnswer ?? undefined,
      numericalTolerance: q.numericalTolerance ?? 0.1,
      correctMarks: q.correctMarks ?? 4,
      negativeMarks: q.negativeMarks ?? -1,
      solutionHtml: q.solutionHtml,
      commonMistakeType: q.commonMistakeType,
    });
  };

  // Validation
  const validationErrors = useMemo(() => {
    if (!editingQuestion) return [];
    const errors: string[] = [];

    if (!editingQuestion.statementHtml?.trim()) {
      errors.push('Statement HTML is required.');
    }
    if (!editingQuestion.solutionHtml?.trim()) {
      errors.push('Solution HTML is required.');
    }
    const currentYear = new Date().getFullYear();
    const yr = Number(editingQuestion.year);
    if (isNaN(yr) || yr < 1990 || yr > currentYear + 1) {
      errors.push(`Year must be between 1990 and ${currentYear + 1}.`);
    }
    if (
      !Number.isInteger(Number(editingQuestion.correctMarks)) ||
      !Number.isInteger(Number(editingQuestion.negativeMarks))
    ) {
      errors.push('Marks must be integers.');
    }

    if (editingQuestion.type === 'MCQ') {
      if (!editingQuestion.options || editingQuestion.options.length !== 4) {
        errors.push('MCQ questions require exactly 4 options (A, B, C, D).');
      }
      if (!['A', 'B', 'C', 'D'].includes(editingQuestion.correctOption || '')) {
        errors.push('Correct option must be one of A, B, C, or D.');
      }
    } else if (editingQuestion.type === 'NAT') {
      if (
        editingQuestion.numericalAnswer === undefined ||
        isNaN(Number(editingQuestion.numericalAnswer))
      ) {
        errors.push('NAT questions require a numerical answer.');
      }
      if (
        editingQuestion.numericalTolerance === undefined ||
        Number(editingQuestion.numericalTolerance) <= 0
      ) {
        errors.push('NAT tolerance must be greater than 0.');
      }
    }

    return errors;
  }, [editingQuestion]);

  const handleSaveQuestion = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingQuestion || validationErrors.length > 0) return;

    try {
      if (editorId) {
        const res = await updateQuestion(editorId, editingQuestion);
        setStatusBanner({ message: res.message });
        logLocalAudit('update_question', editorId, res.message);
      } else {
        const res = await createQuestion(editingQuestion);
        setStatusBanner({ message: res.message });
        logLocalAudit('create_question', res.question?.id || 'new', res.message);
      }
      setEditingQuestion(null);
      setEditorId(null);
      await fetchQuestions();
    } catch (err: unknown) {
      const panelErr = toPanelError(err);
      const detail = panelErr.detail || panelErr.message;
      setStatusBanner({ message: `Save failed: ${detail}`, isError: true });
      logLocalAudit('save_question', editorId || 'new', `FAILED: ${detail}`);
    }
  };

  // Table Columns
  const columns: Column<PyqQuestion>[] = [
    {
      key: 'id',
      header: 'ID',
      sortable: true,
      render: (q) => <span className="font-mono text-xs font-bold text-sky-400">{q.id}</span>,
    },
    { key: 'exam', header: 'Exam', sortable: true },
    { key: 'year', header: 'Year', sortable: true },
    { key: 'subject', header: 'Subject', sortable: true },
    { key: 'chapter', header: 'Chapter', sortable: true },
    { key: 'topic', header: 'Topic', sortable: true },
    {
      key: 'type',
      header: 'Type',
      sortable: true,
      render: (q) => (
        <span className="px-2 py-0.5 rounded bg-slate-800 text-slate-300 font-mono text-[11px]">
          {q.type}
        </span>
      ),
    },
    {
      key: 'difficulty',
      header: 'Difficulty',
      sortable: true,
      render: (q) => (
        <StatusPill
          status={
            q.difficulty === 'hard'
              ? 'FAILED'
              : q.difficulty === 'medium'
              ? 'PENDING'
              : 'COMPLETED'
          }
          label={q.difficulty}
        />
      ),
    },
    {
      key: 'answerKey',
      header: 'Answer Key',
      render: (q) => (
        <span className="font-mono text-xs font-bold text-emerald-400">
          {q.correctOption ?? q.numericalAnswer ?? '—'}
        </span>
      ),
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (q) => (
        <div className="flex items-center gap-1.5">
          <button
            type="button"
            title="Edit Question"
            onClick={() => handleOpenEditQuestion(q)}
            className="p-1.5 rounded-lg bg-sky-500/10 hover:bg-sky-500/20 text-sky-400 border border-sky-500/30 cursor-pointer"
          >
            <Edit2 className="w-3.5 h-3.5" />
          </button>
          <button
            type="button"
            title={q.published === false ? 'Publish Question' : 'Unpublish Question'}
            onClick={() => handlePublishToggle(q)}
            className={`p-1.5 rounded-lg border cursor-pointer ${
              q.published === false
                ? 'bg-amber-500/10 hover:bg-amber-500/20 text-amber-400 border-amber-500/30'
                : 'bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-400 border-emerald-500/30'
            }`}
          >
            {q.published === false ? <EyeOff className="w-3.5 h-3.5" /> : <Eye className="w-3.5 h-3.5" />}
          </button>
          <button
            title="Delete Question"
            onClick={() => setDeleteTarget(q)}
            className="p-1.5 rounded-lg bg-rose-500/10 hover:bg-rose-500/20 text-rose-400 border border-rose-500/30 cursor-pointer"
          >
            <Trash2 className="w-3.5 h-3.5" />
          </button>
        </div>
      ),
    },
  ];

  if (loading && questions.length === 0) {
    return (
      <div className="space-y-6">
        <SkeletonLoader height={80} className="w-full rounded-2xl" />
        <SkeletonLoader height={240} className="w-full rounded-2xl" />
      </div>
    );
  }

  if (error && questions.length === 0) {
    return (
      <ErrorState
        title="Failed to Load Questions"
        message={error}
        onRetry={fetchQuestions}
        retryLabel="Retry PYQ Fetch"
      />
    );
  }

  return (
    <div className="space-y-6">
      {/* PYQ Coverage Dashboard */}
      {coverage && (
        <div className="rounded-2xl bg-slate-900/70 border border-slate-800 p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
      <h3 className="text-sm font-bold text-white">PYQ Bank Coverage — {coverage.totalQuestions} questions</h3>
      <button
        type="button"
        onClick={() => setShowCoverage((v) => !v)}
        className="text-[11px] text-indigo-400 hover:text-indigo-300 cursor-pointer font-semibold"
      >
        {showCoverage ? 'Hide details ▲' : 'Show details ▼'}
      </button>
          </div>
          <div className="grid grid-cols-2 sm:grid-cols-4 lg:grid-cols-7 gap-2 text-center">
      {coverage.exams.map((e: any) => (
        <div key={e.examId} className="p-2.5 rounded-xl bg-slate-950 border border-slate-800">
          <div className="text-base font-black text-white">{e.total}</div>
          <div className="text-[10px] text-slate-400">{e.examId.replace(/_/g, ' ')}</div>
          <div className="text-[9px] text-slate-500">{e.chapterCount} chapters</div>
        </div>
      ))}
      <div className="p-2.5 rounded-xl bg-emerald-950/30 border border-emerald-500/30">
        <div className="text-base font-black text-emerald-300">{coverage.officialVerified}</div>
        <div className="text-[10px] text-emerald-400">Official verified</div>
      </div>
      <div className="p-2.5 rounded-xl bg-amber-950/30 border border-amber-500/30">
        <div className="text-base font-black text-amber-300">{coverage.pendingVerification}</div>
        <div className="text-[10px] text-amber-400">Pending verification</div>
      </div>
      <div className="p-2.5 rounded-xl bg-sky-950/30 border border-sky-500/30">
        <div className="text-base font-black text-sky-300">{coverage.contentTypes.practice || 0}</div>
        <div className="text-[10px] text-sky-400">Practice</div>
      </div>
          </div>
          <div className="flex flex-wrap gap-3 text-[11px]">
      <span className={coverage.dataQuality.missingExplanation.length ? 'text-rose-400' : 'text-emerald-400'}>
        Missing explanations: {coverage.dataQuality.missingExplanation.length}
      </span>
      <span className={coverage.dataQuality.missingAnswerKey.length ? 'text-rose-400' : 'text-emerald-400'}>
        Missing answer keys: {coverage.dataQuality.missingAnswerKey.length}
      </span>
      <span className={coverage.dataQuality.missingSourceRef.length ? 'text-rose-400' : 'text-emerald-400'}>
        Missing source refs: {coverage.dataQuality.missingSourceRef.length}
      </span>
      <span className="text-slate-400">Unpublished: {coverage.dataQuality.unpublished.length}</span>
          </div>
          {showCoverage && (
      <div className="grid grid-cols-1 md:grid-cols-2 gap-3 pt-2 border-t border-slate-800">
        {coverage.exams.map((e: any) => (
          <div key={e.examId} className="p-3 rounded-xl bg-slate-950 border border-slate-800 space-y-1.5">
            <div className="text-xs font-bold text-white uppercase">{e.examId.replace(/_/g, ' ')}</div>
            <div className="text-[10px] text-slate-400">
              Years: {Object.entries(e.byYear).map(([y, n]) => `${y} (${n})`).join(', ')}
            </div>
            <div className="text-[10px] text-slate-400">
              Subjects: {Object.entries(e.bySubject).map(([sub, n]) => `${sub} (${n})`).join(', ')}
            </div>
            <div className="text-[10px] text-slate-500 max-h-16 overflow-y-auto">
              Chapters: {Object.keys(e.chapters).join(', ')}
            </div>
          </div>
        ))}
      </div>
          )}
        </div>
      )}

      
{/* Bulk Import & Official Paper Upload */}
      <div className="rounded-2xl bg-slate-900/70 border border-slate-800 p-4 space-y-3">
        <div className="flex flex-wrap items-center gap-2">
          <button
            type="button"
            onClick={() => setShowImport((v) => !v)}
            className="px-3 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-bold text-white flex items-center gap-1.5 cursor-pointer"
          >
            <FileSpreadsheet className="w-4 h-4 text-emerald-400" /> Import CSV
          </button>
          <label className="px-3 py-2 rounded-xl bg-slate-800 hover:bg-slate-700 border border-slate-700 text-xs font-bold text-white flex items-center gap-1.5 cursor-pointer">
            <Upload className="w-4 h-4 text-sky-400" /> Upload Official PYQ PDF
            <input
              type="file"
              accept="application/pdf"
              className="hidden"
              onChange={(e) => {
                const f = e.target.files?.[0];
                if (f) handlePdfUpload(f);
                e.target.value = '';
              }}
            />
          </label>
          {importMsg && <span className="text-xs text-emerald-300">{importMsg}</span>}
          {pdfMsg && <span className="text-xs text-sky-300">{pdfMsg}</span>}
        </div>
        {showImport && (
          <div className="space-y-2">
            <p className="text-[11px] text-slate-400">
              CSV header: examId,subjectId,chapterId,topicId,year,statementHtml,optionA,optionB,optionC,optionD,correctOption,solutionHtml,contentType,sourceRef
            </p>
            <textarea
              value={csvText}
              onChange={(e) => setCsvText(e.target.value)}
              placeholder="Paste CSV rows here…"
              className="w-full h-28 bg-slate-950 border border-slate-800 rounded-xl px-3 py-2 text-xs text-white font-mono"
            />
            <button
              type="button"
              onClick={handleCsvImport}
              disabled={!csvText.trim()}
              className="px-4 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 disabled:opacity-50 text-white text-xs font-bold cursor-pointer"
            >
              Import Questions
            </button>
          </div>
        )}
      </div>
      {statusBanner && (
        <div
          role="status"
          className={`p-4 rounded-xl border text-xs flex items-center justify-between ${
            statusBanner.isError
              ? 'border-rose-500/40 bg-rose-950/20 text-rose-300'
              : 'border-emerald-500/40 bg-emerald-950/20 text-emerald-300'
          }`}
        >
          <span>{statusBanner.message}</span>
          <button
            type="button"
            onClick={() => setStatusBanner(null)}
            className="p-1 text-slate-400 hover:text-white cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Action Header & Filters */}
      <div className="p-4 rounded-2xl border border-slate-800 bg-slate-900/60 backdrop-blur-md flex flex-col md:flex-row items-center justify-between gap-4">
        <div className="flex flex-wrap items-center gap-3 w-full md:w-auto">
          <FilterBar
            filters={filterGroups}
            onFilterChange={handleFilterChange}
            onReset={handleFilterReset}
          />
        </div>

        <div className="flex items-center gap-3 w-full md:w-auto">
          <div className="relative flex-1 sm:w-64">
      <div className="absolute inset-y-0 left-0 pl-3 flex items-center pointer-events-none text-slate-500">
              <Search className="w-3.5 h-3.5" />
            </div>
            <input
              type="text"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              placeholder="Search statements, topics..."
              className="w-full pl-9 pr-3 py-1.5 rounded-xl border border-slate-700 bg-slate-950/80 text-xs text-slate-200 focus:outline-none focus:ring-2 focus:ring-sky-500/50"
            />
          </div>

          <button
            type="button"
            onClick={handleOpenNewQuestion}
            className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-bold text-xs shadow-md transition-colors whitespace-nowrap cursor-pointer"
          >
            <Plus className="w-3.5 h-3.5" />
            <span>Create PYQ</span>
          </button>
        </div>
      </div>

      {/* Questions DataTable */}
      <div className="space-y-3">
        <div className="flex items-center justify-between px-1">
          <h3 className="text-sm font-bold text-white flex items-center gap-2">
            <BookOpen className="w-4 h-4 text-sky-400" />
            PYQ Question Bank ({totalCount})
          </h3>
        </div>
        <DataTable columns={columns} rows={questions} caption="PYQ Question Bank" />
      </div>

      {/* Editor Drawer (Create / Edit) */}
      {editingQuestion && (
        <div
          role="dialog"
          aria-modal="true"
          className="fixed inset-0 z-50 bg-[var(--color-scrim)] backdrop-blur-sm flex justify-end"
        >
          <div className="w-full max-w-2xl bg-slate-900 border-l border-slate-800 p-6 h-full overflow-y-auto space-y-6">
            <div className="flex items-center justify-between pb-4 border-b border-slate-800">
              <div>
                <h3 className="text-lg font-bold text-white">
                  {editorId ? `Edit Question (${editorId})` : 'Create New PYQ Question'}
                </h3>
                <p className="text-xs text-slate-400">
                  Full KaTeX LaTeX mathematical equation support enabled
                </p>
              </div>
              <button
                type="button"
                onClick={() => setEditingQuestion(null)}
                className="p-2 text-slate-400 hover:text-white rounded-lg hover:bg-slate-800 cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            {validationErrors.length > 0 && (
              <div className="p-3.5 rounded-xl border border-rose-500/40 bg-rose-950/20 text-rose-300 text-xs space-y-1">
                <div className="flex items-center gap-2 font-bold">
                  <AlertCircle className="w-4 h-4" />
                  <span>Validation Errors:</span>
                </div>
                <ul className="list-disc pl-5 space-y-0.5">
                  {validationErrors.map((err, i) => (
                    <li key={i}>{err}</li>
                  ))}
                </ul>
              </div>
            )}

            <form onSubmit={handleSaveQuestion} className="space-y-4 text-xs">
              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="q-exam" className="text-slate-400 font-semibold uppercase block mb-1">Exam</label>
                  <select
                    id="q-exam"
                    value={editingQuestion.examId}
                    onChange={(e) =>
                      setEditingQuestion({
                        ...editingQuestion,
                        examId: e.target.value,
                        exam:
                          e.target.value === 'jee_main'
                            ? 'JEE Main'
                            : e.target.value === 'jee_advanced'
                            ? 'JEE Advanced'
                            : e.target.value === 'mht_cet'
                            ? 'MHT-CET'
                            : 'NEET',
                      })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="jee_main">JEE Main</option>
                    <option value="jee_advanced">JEE Advanced</option>
                    <option value="neet">NEET</option>
                    <option value="mht_cet">MHT-CET</option>
                  </select>
                </div>
                <div>
                  <label htmlFor="q-subject" className="text-slate-400 font-semibold uppercase block mb-1">Subject</label>
                  <select
                    id="q-subject"
                    value={editingQuestion.subjectId}
                    onChange={(e) =>
                      setEditingQuestion({
                        ...editingQuestion,
                        subjectId: e.target.value,
                        subject: e.target.value.charAt(0).toUpperCase() + e.target.value.slice(1),
                      })
                    }
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="physics">Physics</option>
                    <option value="chemistry">Chemistry</option>
                    <option value="mathematics">Mathematics</option>
                    <option value="biology">Biology</option>
                  </select>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label htmlFor="q-chapter" className="text-slate-400 font-semibold uppercase block mb-1">Chapter</label>
                  <input
                    id="q-chapter"
                    type="text"
                    value={editingQuestion.chapter || ''}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, chapter: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
                <div>
                  <label htmlFor="q-topic" className="text-slate-400 font-semibold uppercase block mb-1">Topic</label>
                  <input
                    id="q-topic"
                    type="text"
                    value={editingQuestion.topic || ''}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, topic: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
              </div>

              <div className="grid grid-cols-3 gap-3">
                <div>
                  <label htmlFor="q-year" className="text-slate-400 font-semibold uppercase block mb-1">Year</label>
                  <input
                    id="q-year"
                    type="number"
                    value={editingQuestion.year || 2025}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, year: parseInt(e.target.value) || 2025 })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
                <div>
                  <label htmlFor="q-type" className="text-slate-400 font-semibold uppercase block mb-1">Type</label>
                  <select
                    id="q-type"
                    value={editingQuestion.type}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, type: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="MCQ">MCQ</option>
                    <option value="NAT">NAT</option>
                  </select>
                </div>
                <div>
                  <label htmlFor="q-diff" className="text-slate-400 font-semibold uppercase block mb-1">Difficulty</label>
                  <select
                    id="q-diff"
                    value={editingQuestion.difficulty}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, difficulty: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="easy">Easy</option>
                    <option value="medium">Medium</option>
                    <option value="hard">Hard</option>
                  </select>
                </div>
              </div>

              {/* Statement HTML with Sanitized Live Preview */}
              <div>
                <label htmlFor="q-statement" className="text-slate-400 font-semibold uppercase block mb-1">Statement HTML / LaTeX</label>
                <textarea
                  id="q-statement"
                  rows={4}
                  value={editingQuestion.statementHtml}
                  onChange={(e) => setEditingQuestion({ ...editingQuestion, statementHtml: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-xs"
                />
                <div className="mt-2 p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                  <div className="flex items-center gap-1.5 text-[10px] uppercase font-bold text-sky-400 mb-1">
                    <Eye className="w-3 h-3" /> Live Sanitized Statement Preview
                  </div>
                  <LatexRenderer content={editingQuestion.statementHtml} />
                </div>
              </div>

              {/* Options for MCQ */}
              {editingQuestion.type === 'MCQ' && (
                <div className="space-y-2 pt-2">
                  <label className="text-slate-400 font-semibold uppercase block">4 MCQ Options (A, B, C, D)</label>
                  {['A', 'B', 'C', 'D'].map((optId, idx) => {
                    const optText = editingQuestion.options?.[idx]?.text || '';
                    return (
                      <div key={optId} className="flex items-center gap-2">
                        <span className="w-6 font-bold text-amber-400 text-center">{optId}</span>
                        <input
                          type="text"
                          value={optText}
                          onChange={(e) => {
                            const newOpts = [...(editingQuestion.options || [])];
                            newOpts[idx] = { id: optId, text: e.target.value };
                            setEditingQuestion({ ...editingQuestion, options: newOpts });
                          }}
                          placeholder={`Option ${optId} text`}
                          className="flex-1 px-3 py-1.5 rounded-xl bg-slate-950 border border-slate-700 text-white text-xs"
                        />
                      </div>
                    );
                  })}
                  <div className="pt-2">
                    <label htmlFor="q-correct-opt" className="text-slate-400 font-semibold uppercase block mb-1">Correct Option</label>
                    <select
                      id="q-correct-opt"
                      value={editingQuestion.correctOption || 'A'}
                      onChange={(e) => setEditingQuestion({ ...editingQuestion, correctOption: e.target.value })}
                      className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                    >
                      <option value="A">A</option>
                      <option value="B">B</option>
                      <option value="C">C</option>
                      <option value="D">D</option>
                    </select>
                  </div>
                </div>
              )}

              {/* NAT Answer & Tolerance */}
              {editingQuestion.type === 'NAT' && (
                <div className="grid grid-cols-2 gap-3 pt-2">
                  <div>
                    <label htmlFor="q-nat-ans" className="text-slate-400 font-semibold uppercase block mb-1">Numerical Answer</label>
                    <input
                      id="q-nat-ans"
                      type="number"
                      step="any"
                      value={editingQuestion.numericalAnswer ?? ''}
                      onChange={(e) =>
                        setEditingQuestion({
                          ...editingQuestion,
                          numericalAnswer: e.target.value === '' ? undefined : parseFloat(e.target.value),
                        })
                      }
                      className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                    />
                  </div>
                  <div>
                    <label htmlFor="q-nat-tol" className="text-slate-400 font-semibold uppercase block mb-1">Tolerance (&gt; 0)</label>
                    <input
                      id="q-nat-tol"
                      type="number"
                      step="any"
                      value={editingQuestion.numericalTolerance ?? 0.1}
                      onChange={(e) =>
                        setEditingQuestion({
                          ...editingQuestion,
                          numericalTolerance: parseFloat(e.target.value) || 0.1,
                        })
                      }
                      className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                    />
                  </div>
                </div>
              )}

              {/* Solution HTML with Sanitized Live Preview */}
              <div className="pt-2">
                <label htmlFor="q-solution" className="text-slate-400 font-semibold uppercase block mb-1">Solution HTML / LaTeX</label>
                <textarea
                  id="q-solution"
                  rows={4}
                  value={editingQuestion.solutionHtml}
                  onChange={(e) => setEditingQuestion({ ...editingQuestion, solutionHtml: e.target.value })}
                  className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white font-mono text-xs"
                />
                <div className="mt-2 p-3 rounded-xl border border-slate-800 bg-slate-950/60">
                  <div className="flex items-center gap-1.5 text-[10px] uppercase font-bold text-emerald-400 mb-1">
                    <Eye className="w-3 h-3" /> Live Sanitized Solution Preview
                  </div>
                  <LatexRenderer content={editingQuestion.solutionHtml} />
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="text-slate-400 font-semibold uppercase block mb-1">Content Type</label>
                  <select
                    value={editingQuestion.contentType || 'practice'}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, contentType: e.target.value })}
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  >
                    <option value="official">Official PYQ (verified)</option>
                    <option value="memory_based">Memory-based PYQ</option>
                    <option value="practice">Original Practice</option>
                  </select>
                </div>
                <div>
                  <label className="text-slate-400 font-semibold uppercase block mb-1">Source Reference</label>
                  <input
                    value={editingQuestion.sourceRef || ''}
                    onChange={(e) => setEditingQuestion({ ...editingQuestion, sourceRef: e.target.value })}
                    placeholder="e.g. JEE Main 2024 Jan Shift 1 (official key)"
                    className="w-full px-3 py-2 rounded-xl bg-slate-950 border border-slate-700 text-white"
                  />
                </div>
              </div>
              <div className="pt-4 flex justify-end gap-3 border-t border-slate-800">
                <button
                  type="button"
                  onClick={() => setEditingQuestion(null)}
                  className="px-4 py-2 rounded-xl border border-slate-700 text-slate-300 hover:bg-slate-800 cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={validationErrors.length > 0}
                  className="px-5 py-2 rounded-xl bg-amber-500 hover:bg-amber-400 text-slate-950 font-bold transition-all disabled:opacity-50 disabled:cursor-not-allowed cursor-pointer"
                >
                  Save Question
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* Delete Confirmation Dialog with Typed Confirmation */}
      {deleteTarget && (
        <ConfirmDialog
          isOpen={true}
          title="Delete PYQ Question"
          description={`Permanently delete question ${deleteTarget.id} (${deleteTarget.exam} ${deleteTarget.year}). Type the question ID to confirm.`}
          confirmTextRequired={deleteTarget.id}
          isDestructive={true}
          confirmLabel="Delete Question"
          onConfirm={handleDeleteConfirm}
          onCancel={() => setDeleteTarget(null)}
        />
      )}
      {/* F048: Student PYQ issue reports — durable review & resolution */}
      <PyqReportsPanel />
    </div>
  );
};

/** F048: admin review panel for student PYQ issue reports. */
const PyqReportsPanel: React.FC = () => {
  const [reports, setReports] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notes, setNotes] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const [msg, setMsg] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await api.get('/api/superadmin/pyq-reports');
      setReports(res.data?.reports || []);
    } catch (err) {
      setError(toPanelError(err).message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const resolve = async (reportId: string, status: 'resolved' | 'rejected') => {
    setBusy(reportId);
    setMsg(null);
    try {
      await api.post(`/api/superadmin/pyq-reports/${reportId}/resolve`, {
        status,
        note: notes[reportId] || '',
      });
      setMsg(`Report ${reportId} ${status}.`);
      setNotes((prev) => ({ ...prev, [reportId]: '' }));
      await load();
    } catch (err) {
      setMsg(`Failed: ${toPanelError(err).message}`);
    } finally {
      setBusy(null);
    }
  };

  return (
    <div className="p-6 rounded-2xl border border-slate-800 bg-slate-900/50 space-y-4">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold text-white">Student Issue Reports ({reports.length})</h2>
          <p className="text-xs text-slate-400">Review wrong-answer / explanation reports and record a durable resolution.</p>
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
      {error && <div role="alert" className="text-xs text-rose-300">{error}</div>}
      {msg && <div className="text-xs text-emerald-300">{msg}</div>}
      {!loading && reports.length === 0 && (
        <p className="text-xs text-slate-500">No student issue reports recorded.</p>
      )}
      <div className="space-y-2">
        {reports.map((r) => {
          const rid = r.report_id || r.id;
          const st = r.status || 'open';
          return (
            <div key={rid} className="p-3 rounded-xl border border-slate-800 bg-slate-950 space-y-2">
              <div className="flex flex-wrap items-center justify-between gap-2 text-[11px]">
                <span className="font-bold text-indigo-300">{rid} • question {r.question_id || r.questionId || '—'}</span>
                <span className={`px-2 py-0.5 rounded font-bold ${st === 'open' ? 'bg-amber-500/20 text-amber-300' : 'bg-emerald-500/20 text-emerald-300'}`}>
                  {st.toUpperCase()}
                </span>
              </div>
              <div className="text-xs text-slate-300">{r.reason} {r.note ? `— ${r.note}` : ''}</div>
              {r.resolution_note && <div className="text-[11px] text-emerald-300/80">Resolution: {r.resolution_note}</div>}
              {st === 'open' && (
                <div className="flex flex-wrap gap-2 pt-1">
                  <input
                    value={notes[rid] || ''}
                    onChange={(e) => setNotes((prev) => ({ ...prev, [rid]: e.target.value }))}
                    placeholder="Resolution note (required to resolve)"
                    className="flex-1 min-w-[180px] px-2.5 py-1.5 rounded-lg bg-slate-900 border border-slate-800 text-xs text-white"
                  />
                  <button
                    type="button"
                    disabled={busy === rid}
                    onClick={() => resolve(rid, 'resolved')}
                    className="px-3 py-1.5 rounded-lg bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold disabled:opacity-50"
                  >
                    Resolve
                  </button>
                  <button
                    type="button"
                    disabled={busy === rid}
                    onClick={() => resolve(rid, 'rejected')}
                    className="px-3 py-1.5 rounded-lg bg-slate-700 hover:bg-slate-600 text-white text-xs font-bold disabled:opacity-50"
                  >
                    Reject
                  </button>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
};

export default SuperAdminQuestions;
