import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertCircle,
  BarChart3,
  BookOpen,
  CheckCircle2,
  Edit2,
  Eye,
  EyeOff,
  FileSpreadsheet,
  FileText,
  Plus,
  RefreshCw,
  Search,
  Trash2,
  Upload,
} from 'lucide-react';
import {
  createQuestion,
  deleteQuestion,
  getPyqCoverage,
  getPyqDocuments,
  getPyqReports,
  getQuestions,
  importQuestionsCsv,
  publishQuestion,
  resolvePyqReport,
  toPanelError,
  updateQuestion,
  uploadPyqDocument,
} from '../api';
import {
  formatAbsoluteIso,
  formatApiErrorBanner,
  formatRelativeTime,
} from '../format';
import { logLocalAudit } from '../localAudit';
import type {
  PanelError,
  PyqDocumentItem,
  PyqDocumentsResponse,
  PyqQuestion,
  PyqQuestionOption,
  PYQQuestionUpsertRequest,
  QuestionCoverageResponse,
  QuestionCoverageRow,
  QuestionImportRequest,
  QuestionImportResponse,
  QuestionReportItem,
  QuestionReportResolveRequest,
  QuestionReportsResponse,
  QuestionsQueryParams,
  QuestionsResponse,
} from '../types';
import { DataTable, type Column } from '../../components/glass/DataTable';
import { FilterBar, type FilterGroup } from '../../components/glass/FilterBar';
import { GlassBottomSheet } from '../../components/glass/GlassBottomSheet';
import { GlassCard } from '../../components/glass/GlassCard';
import { ConfirmDialog } from '../../components/glass/ConfirmDialog';
import { EmptyState } from '../../components/glass/EmptyState';
import { StatusPill } from '../../components/glass/StatusPill';
import { SkeletonLoader } from '../../components/glass/SkeletonLoader';
import { ErrorState } from '../../components/glass/ErrorState';
import { LatexRenderer } from '../../components/LatexRenderer';

/**
 * Contract endpoints consumed via src/superadmin/api.ts:
 * - GET/POST/PUT/DELETE /api/superadmin/questions
 * - POST /api/superadmin/questions/{id}/publish
 * - POST /api/superadmin/questions/import-csv
 * - GET /api/superadmin/pyq-coverage
 * - GET /api/superadmin/pyq-reports
 * - POST /api/superadmin/pyq-reports/{reportId}/resolve
 * - GET /api/superadmin/pyq-documents & POST /api/superadmin/pyq-documents/upload
 */

export const MAX_PYQ_PDF_BYTES = 25 * 1024 * 1024;
export const QUESTION_YEAR_MIN = 1970;
export const QUESTION_YEAR_MAX = 2100;
export const QUESTION_TEXT_MAX_LEN = 200;

export type QuestionsTab = 'bank' | 'import' | 'coverage' | 'reports';

export interface NormalizedImportError {
  row: number;
  message: string;
}

/**
 * Validates question editor payload against backend Phase 05 CMSQuestionCreate bounds.
 */
export function validateQuestionPayload(draft: PYQQuestionUpsertRequest | null): string[] {
  if (!draft) return ['Question payload is missing.'];
  const errors: string[] = [];

  if (!String(draft.exam || draft.examId || '').trim()) {
    errors.push('Exam is required.');
  }
  if (!String(draft.subject || draft.subjectId || '').trim()) {
    errors.push('Subject is required.');
  }

  const chapter = String(draft.chapter || '').trim();
  if (!chapter || chapter.length > QUESTION_TEXT_MAX_LEN) {
    errors.push(`Chapter must be 1–${QUESTION_TEXT_MAX_LEN} characters.`);
  }

  const topic = String(draft.topic || '').trim();
  if (!topic || topic.length > QUESTION_TEXT_MAX_LEN) {
    errors.push(`Topic must be 1–${QUESTION_TEXT_MAX_LEN} characters.`);
  }

  const year = Number(draft.year);
  if (!Number.isInteger(year) || year < QUESTION_YEAR_MIN || year > QUESTION_YEAR_MAX) {
    errors.push(`Year must be an integer between ${QUESTION_YEAR_MIN} and ${QUESTION_YEAR_MAX}.`);
  }

  if (!String(draft.statementHtml || '').trim()) {
    errors.push('Statement is required.');
  }
  if (!String(draft.solutionHtml || '').trim()) {
    errors.push('Solution explanation is required.');
  }

  if (
    !Number.isInteger(Number(draft.correctMarks ?? 4)) ||
    !Number.isInteger(Number(draft.negativeMarks ?? -1))
  ) {
    errors.push('Marking scheme (correctMarks & negativeMarks) must be integers.');
  }

  const qType = String(draft.type || 'MCQ').toUpperCase();
  if (qType === 'MCQ') {
    const opts = Array.isArray(draft.options) ? draft.options : [];
    if (opts.length !== 4 || opts.some((o) => !String(o.text || '').trim())) {
      errors.push('MCQ questions require 4 non-empty options (A, B, C, D).');
    }
    if (!['A', 'B', 'C', 'D'].includes(String(draft.correctOption || '').toUpperCase())) {
      errors.push('Correct MCQ option must be one of A, B, C, or D.');
    }
  } else if (qType === 'NAT') {
    if (
      draft.numericalAnswer === undefined ||
      draft.numericalAnswer === null ||
      Number.isNaN(Number(draft.numericalAnswer))
    ) {
      errors.push('NAT questions require a numeric answer.');
    }
    if (
      draft.numericalTolerance !== undefined &&
      Number(draft.numericalTolerance) <= 0
    ) {
      errors.push('NAT tolerance must be greater than 0.');
    }
  } else {
    errors.push('Question type must be MCQ or NAT.');
  }

  if (draft.sourceRef && draft.sourceRef.length > 500) {
    errors.push('Source reference cannot exceed 500 characters.');
  }

  return errors;
}

/**
 * Pre-validates a PYQ PDF upload on the client before multipart upload (<= 25 MB & .pdf).
 */
export function validatePyqPdfFile(file: { name: string; size: number } | null): {
  ok: boolean;
  error?: string;
} {
  if (!file) return { ok: false, error: 'Please select a PDF file.' };
  if (!file.name.toLowerCase().endsWith('.pdf')) {
    return { ok: false, error: 'Only .pdf files are accepted.' };
  }
  if (file.size <= 0) {
    return { ok: false, error: 'Selected PDF file is empty.' };
  }
  if (file.size > MAX_PYQ_PDF_BYTES) {
    return { ok: false, error: 'PDF exceeds maximum allowed size of 25 MB.' };
  }
  return { ok: true };
}

export function normalizeImportErrors(res: QuestionImportResponse | null): NormalizedImportError[] {
  if (!res || !Array.isArray(res.errors)) return [];
  return res.errors.map((e) => ({
    row: Number(e.row ?? 0),
    message: String(e.error || e.message || 'Row validation error'),
  }));
}

export function normalizeCoverageRows(data: QuestionCoverageResponse | null): QuestionCoverageRow[] {
  if (!data) return [];
  const raw = data.by_exam_subject || data.coverage || [];
  return raw.map((r) => ({
    exam: r.exam,
    examId: r.examId,
    subject: r.subject,
    subjectId: r.subjectId,
    chapters: r.chapters_covered ?? r.chapters ?? 0,
    questions: r.questions_count ?? r.questions ?? 0,
    with_solutions_pct: r.pct_with_solutions ?? r.with_solutions_pct ?? 0,
    duplicate_candidates: r.duplicate_candidates_count ?? r.duplicate_candidates ?? 0,
    year_range: r.year_range,
  }));
}

/**
 * Executes publish/unpublish strictly without optimistic flipping: returns server question.
 */
export async function executePublishToggle(
  question: PyqQuestion,
  publisher: (
    id: string,
    nextPublished: boolean
  ) => Promise<{ status: boolean; question: PyqQuestion }>
): Promise<{ ok: boolean; question?: PyqQuestion; errorBanner?: string }> {
  const nextPublished = question.published === false;
  try {
    const res = await publisher(question.id, nextPublished);
    return { ok: true, question: res.question };
  } catch (err: unknown) {
    return { ok: false, errorBanner: formatApiErrorBanner(toPanelError(err)) };
  }
}

export const SAMPLE_PYQ_CSV = [
  'exam,year,shift,subject,chapter,topic,type,statement_html,option_a,option_b,option_c,option_d,correct_option,correct_numeric,solution_html,difficulty',
  '"JEE Main",2024,"29 Jan Shift 1","Physics","Electrostatics","Gauss Law","MCQ","Electric flux through a closed cube enclosing charge q is:", "q/ε₀","q/(6ε₀)","2q/ε₀","Zero","A","","By Gauss law total flux is q/ε₀ regardless of cube geometry.","easy"',
].join('\n');

export interface SuperAdminQuestionsProps {
  initialTab?: QuestionsTab;
  initialQuestions?: QuestionsResponse | null;
  initialImportResult?: QuestionImportResponse | null;
  initialCoverage?: QuestionCoverageResponse | null;
  initialReports?: QuestionReportsResponse | null;
  initialDocuments?: PyqDocumentsResponse | null;
  initialError?: PanelError | null;
  questionsFetcher?: (params?: QuestionsQueryParams) => Promise<QuestionsResponse>;
  questionCreator?: typeof createQuestion;
  questionUpdater?: typeof updateQuestion;
  questionDeleter?: typeof deleteQuestion;
  questionPublisher?: typeof publishQuestion;
  csvImporter?: (req: QuestionImportRequest) => Promise<QuestionImportResponse>;
  coverageFetcher?: () => Promise<QuestionCoverageResponse>;
  reportsFetcher?: () => Promise<QuestionReportsResponse>;
  reportResolver?: (
    reportId: string,
    req: QuestionReportResolveRequest
  ) => Promise<{ status: boolean; message: string }>;
  documentsFetcher?: () => Promise<PyqDocumentsResponse>;
  documentUploader?: typeof uploadPyqDocument;
}

export const SuperAdminQuestions: React.FC<SuperAdminQuestionsProps> = ({
  initialTab = 'bank',
  initialQuestions = null,
  initialImportResult = null,
  initialCoverage = null,
  initialReports = null,
  initialDocuments = null,
  initialError = null,
  questionsFetcher = getQuestions,
  questionCreator = createQuestion,
  questionUpdater = updateQuestion,
  questionDeleter = deleteQuestion,
  questionPublisher = publishQuestion,
  csvImporter = importQuestionsCsv,
  coverageFetcher = getPyqCoverage,
  reportsFetcher = getPyqReports,
  reportResolver = resolvePyqReport,
  documentsFetcher = getPyqDocuments,
  documentUploader = uploadPyqDocument,
}) => {
  const [activeTab, setActiveTab] = useState<QuestionsTab>(initialTab);
  const [reportsSubTab, setReportsSubTab] = useState<'issues' | 'documents'>('issues');

  // Bank slice
  const [questions, setQuestions] = useState<PyqQuestion[]>(initialQuestions?.questions || []);
  const [totalCount, setTotalCount] = useState<number>(initialQuestions?.totalCount || 0);
  const [bankLoading, setBankLoading] = useState<boolean>(!initialQuestions && !initialError);
  const [bankError, setBankError] = useState<PanelError | null>(initialError);

  // Bank pagination + server filters
  const [examId, setExamId] = useState('all');
  const [subjectId, setSubjectId] = useState('all');
  const [typeFilter, setTypeFilter] = useState('all');
  const [publishedFilter, setPublishedFilter] = useState<'all' | 'true' | 'false'>('all');
  const [yearFilter, setYearFilter] = useState('');
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [page, setPage] = useState(1);
  const [limit] = useState(20);

  // Toast / slice alerts (optimistic UI OFF)
  const [toast, setToast] = useState<{ label: string; message: string } | null>(null);
  const [mutationError, setMutationError] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  // Editor drawer & delete confirm
  const [editingQuestion, setEditingQuestion] = useState<PYQQuestionUpsertRequest | null>(null);
  const [editorId, setEditorId] = useState<string | null>(null);
  const [savingEditor, setSavingEditor] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState<PyqQuestion | null>(null);
  const [deleting, setDeleting] = useState(false);

  // CSV Import slice
  const [csvText, setCsvText] = useState('');
  const [importMode, setImportMode] = useState<'insert' | 'upsert'>('insert');
  const [dryRun, setDryRun] = useState(true);
  const [importing, setImporting] = useState(false);
  const [importResult, setImportResult] = useState<QuestionImportResponse | null>(
    initialImportResult
  );

  // Coverage slice
  const [coverageData, setCoverageData] = useState<QuestionCoverageResponse | null>(
    initialCoverage
  );
  const [coverageLoading, setCoverageLoading] = useState(false);
  const [coverageError, setCoverageError] = useState<PanelError | null>(null);

  // Reports & Documents slice
  const [reports, setReports] = useState<QuestionReportItem[]>(
    initialReports?.items || initialReports?.reports || []
  );
  const [reportsLoading, setReportsLoading] = useState(false);
  const [reportsError, setReportsError] = useState<PanelError | null>(null);
  const [resolveNotes, setResolveNotes] = useState<Record<string, string>>({});
  const [correctedStatements, setCorrectedStatements] = useState<Record<string, string>>({});

  const [documents, setDocuments] = useState<PyqDocumentItem[]>(
    initialDocuments?.documents || []
  );
  const [docsLoading, setDocsLoading] = useState(false);
  const [docsError, setDocsError] = useState<PanelError | null>(null);
  const [docExam, setDocExam] = useState('jee_main');
  const [docYear, setDocYear] = useState('2024');
  const [uploadingDoc, setUploadingDoc] = useState(false);

  const offset = (page - 1) * limit;

  // ─── Slice Fetchers (only refetch mutated slice!) ─────────────────────────

  const fetchBankSlice = useCallback(async () => {
    setBankLoading(true);
    setBankError(null);
    try {
      const parsedYear = Number.parseInt(yearFilter, 10);
      const res = await questionsFetcher({
        examId: examId === 'all' ? undefined : examId,
        subjectId: subjectId === 'all' ? undefined : subjectId,
        type: typeFilter === 'all' ? undefined : typeFilter,
        published:
          publishedFilter === 'all' ? undefined : publishedFilter === 'true',
        year: Number.isInteger(parsedYear) ? parsedYear : undefined,
        search: appliedSearch.trim() || undefined,
        limit,
        offset,
      });
      setQuestions(res.questions || []);
      setTotalCount(res.totalCount ?? res.questions?.length ?? 0);
    } catch (err: unknown) {
      setBankError(toPanelError(err));
    } finally {
      setBankLoading(false);
    }
  }, [
    questionsFetcher,
    examId,
    subjectId,
    typeFilter,
    publishedFilter,
    yearFilter,
    appliedSearch,
    limit,
    offset,
  ]);

  const fetchCoverageSlice = useCallback(async () => {
    setCoverageLoading(true);
    setCoverageError(null);
    try {
      const res = await coverageFetcher();
      setCoverageData(res);
    } catch (err: unknown) {
      setCoverageError(toPanelError(err));
    } finally {
      setCoverageLoading(false);
    }
  }, [coverageFetcher]);

  const fetchReportsSlice = useCallback(async () => {
    setReportsLoading(true);
    setReportsError(null);
    try {
      const res = await reportsFetcher();
      setReports(res.items || res.reports || []);
    } catch (err: unknown) {
      setReportsError(toPanelError(err));
    } finally {
      setReportsLoading(false);
    }
  }, [reportsFetcher]);

  const fetchDocumentsSlice = useCallback(async () => {
    setDocsLoading(true);
    setDocsError(null);
    try {
      const res = await documentsFetcher();
      setDocuments(res.documents || []);
    } catch (err: unknown) {
      setDocsError(toPanelError(err));
    } finally {
      setDocsLoading(false);
    }
  }, [documentsFetcher]);

  useEffect(() => {
    if (initialQuestions || initialError) return;
    if (activeTab === 'bank') {
      void fetchBankSlice();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeTab, examId, subjectId, typeFilter, publishedFilter, yearFilter, appliedSearch, offset]);

  useEffect(() => {
    if (activeTab === 'coverage' && !coverageData && !initialCoverage) {
      void fetchCoverageSlice();
    } else if (activeTab === 'reports') {
      if (reports.length === 0 && !initialReports) void fetchReportsSlice();
      if (documents.length === 0 && !initialDocuments) void fetchDocumentsSlice();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [activeTab]);

  // ─── Bank CRUD Handlers ──────────────────────────────────────────────────

  const openNewQuestion = () => {
    setEditorId(null);
    setMutationError(null);
    setEditingQuestion({
      examId: 'jee_main',
      exam: 'JEE Main',
      subjectId: 'physics',
      subject: 'Physics',
      chapter: 'Rotational Motion',
      topic: 'Moment of Inertia',
      year: new Date().getFullYear(),
      shift: 'Shift 1',
      type: 'MCQ',
      difficulty: 'medium',
      revisionZone: 'high_yield',
      ncertPages: '',
      statementHtml: 'Calculate the moment of inertia of a uniform rod about its center: $I = ?$',
      options: [
        { id: 'A', text: '$\\frac{1}{12}ML^2$' },
        { id: 'B', text: '$\\frac{1}{3}ML^2$' },
        { id: 'C', text: '$\\frac{1}{2}ML^2$' },
        { id: 'D', text: '$ML^2$' },
      ],
      correctOption: 'A',
      numericalAnswer: undefined,
      numericalTolerance: 0.05,
      correctMarks: 4,
      negativeMarks: -1,
      solutionHtml: 'For a thin uniform rod about its perpendicular bisector, $I = \\frac{1}{12}ML^2$.',
      published: true,
    });
  };

  const openEditQuestion = (q: PyqQuestion) => {
    setEditorId(q.id);
    setMutationError(null);
    let parsedOptions: PyqQuestionOption[] = [
      { id: 'A', text: '' },
      { id: 'B', text: '' },
      { id: 'C', text: '' },
      { id: 'D', text: '' },
    ];
    if (Array.isArray(q.options) && q.options.length > 0) {
      parsedOptions = q.options.map((o: any, idx) => ({
        id: String(o.id || o.key || ['A', 'B', 'C', 'D'][idx] || 'A'),
        text: String(o.text || o.html || ''),
      }));
    } else if (typeof q.options === 'string') {
      try {
        const arr = JSON.parse(q.options);
        if (Array.isArray(arr) && arr.length > 0) parsedOptions = arr;
      } catch {}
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
      shift: q.shift || '',
      type: q.type || 'MCQ',
      difficulty: q.difficulty || 'medium',
      revisionZone: q.revisionZone || 'medium_yield',
      ncertPages: q.ncertPages || '',
      statementHtml: q.statementHtml || '',
      options: parsedOptions,
      correctOption: q.correctOption || 'A',
      numericalAnswer: q.numericalAnswer ?? undefined,
      numericalTolerance: q.numericalTolerance ?? 0.05,
      correctMarks: q.correctMarks ?? 4,
      negativeMarks: q.negativeMarks ?? -1,
      solutionHtml: q.solutionHtml || '',
      sourceRef: q.sourceRef,
      published: q.published !== false,
    });
  };

  const editorErrors = useMemo(
    () => (editingQuestion ? validateQuestionPayload(editingQuestion) : []),
    [editingQuestion]
  );

  const handleSaveEditor = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingQuestion || editorErrors.length > 0) return;
    setSavingEditor(true);
    setMutationError(null);
    setToast(null);
    try {
      if (editorId) {
        const res = await questionUpdater(editorId, editingQuestion);
        setToast({ label: 'Updated', message: res.message || `Updated ${editorId}` });
        logLocalAudit('update_question', editorId, res.message);
      } else {
        const res = await questionCreator(editingQuestion);
        setToast({ label: 'Created', message: res.message || 'Question created' });
        logLocalAudit('create_question', res.question?.id || 'new', res.message);
      }
      setEditingQuestion(null);
      setEditorId(null);
      await fetchBankSlice();
    } catch (err: unknown) {
      setMutationError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setSavingEditor(false);
    }
  };

  const handlePublishToggle = async (q: PyqQuestion) => {
    setBusyId(q.id);
    setMutationError(null);
    const result = await executePublishToggle(q, questionPublisher);
    setBusyId(null);
    if (!result.ok) {
      setMutationError(result.errorBanner || 'Publish toggle failed.');
      return;
    }
    const isNowPublished = result.question?.published !== false;
    setToast({
      label: isNowPublished ? 'Published' : 'Unpublished',
      message: `Question ${q.id} is now ${isNowPublished ? 'published' : 'hidden from students'}.`,
    });
    logLocalAudit('publish_question', q.id, `published=${isNowPublished}`);
    await fetchBankSlice();
  };

  const handleConfirmDelete = async () => {
    if (!deleteTarget) return;
    setDeleting(true);
    setMutationError(null);
    try {
      await questionDeleter(deleteTarget.id);
      setToast({ label: 'Deleted', message: `Deleted question ${deleteTarget.id}` });
      logLocalAudit('delete_question', deleteTarget.id, 'Question deleted');
      setDeleteTarget(null);
      await fetchBankSlice();
    } catch (err: unknown) {
      setMutationError(formatApiErrorBanner(toPanelError(err)));
      setDeleteTarget(null);
    } finally {
      setDeleting(false);
    }
  };

  // ─── CSV Import Handler ──────────────────────────────────────────────────

  const handleRunCsvImport = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!csvText.trim()) {
      setMutationError('[VALIDATION_ERROR] Paste CSV content or choose a CSV file first.');
      return;
    }
    setImporting(true);
    setMutationError(null);
    setToast(null);
    try {
      const res = await csvImporter({
        csv_text: csvText,
        mode: importMode,
        dry_run: dryRun,
      });
      setImportResult(res);
      setToast({
        label: res.dry_run ? 'Dry Run' : 'Imported',
        message: `${res.imported} imported, ${res.updated ?? 0} updated, ${res.skipped} skipped`,
      });
      if (!res.dry_run && (res.imported > 0 || (res.updated ?? 0) > 0)) {
        await fetchBankSlice();
      }
    } catch (err: unknown) {
      setMutationError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setImporting(false);
    }
  };

  // ─── Reports & Documents Handlers ────────────────────────────────────────

  const handleResolveReport = async (
    rep: QuestionReportItem,
    resolution: 'fixed' | 'rejected'
  ) => {
    const rid = rep.report_id || rep.id || '';
    const note = (resolveNotes[rid] || '').trim();
    if (resolution === 'fixed' && !note && !correctedStatements[rid]?.trim()) {
      setMutationError('[VALIDATION_ERROR] Provide a resolution note or corrected statement.');
      return;
    }
    setBusyId(rid);
    setMutationError(null);
    try {
      const correctedPayload = correctedStatements[rid]?.trim()
        ? { statementHtml: correctedStatements[rid].trim() }
        : undefined;
      const res = await reportResolver(rid, {
        resolution,
        status: resolution === 'fixed' ? 'resolved' : 'rejected',
        note,
        corrected: correctedPayload,
      });
      setToast({ label: resolution.toUpperCase(), message: res.message || `Report ${rid} ${resolution}` });
      setResolveNotes((prev) => ({ ...prev, [rid]: '' }));
      setCorrectedStatements((prev) => ({ ...prev, [rid]: '' }));
      await fetchReportsSlice();
      if (correctedPayload) {
        await fetchBankSlice();
      }
    } catch (err: unknown) {
      setMutationError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setBusyId(null);
    }
  };

  const handlePdfUpload = async (file: File | null) => {
    const check = validatePyqPdfFile(file);
    if (!check.ok || !file) {
      setMutationError(`[VALIDATION_ERROR] ${check.error || 'Invalid PDF file.'}`);
      return;
    }
    setUploadingDoc(true);
    setMutationError(null);
    try {
      const form = new FormData();
      form.append('file', file);
      form.append('examId', docExam);
      form.append('year', docYear);
      await documentUploader(form);
      setToast({ label: 'Uploaded', message: `Uploaded source paper ${file.name}` });
      await fetchDocumentsSlice();
    } catch (err: unknown) {
      setMutationError(formatApiErrorBanner(toPanelError(err)));
    } finally {
      setUploadingDoc(false);
    }
  };

  // ─── Table Columns & Filters ─────────────────────────────────────────────

  const bankFilters: FilterGroup[] = useMemo(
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
      {
        id: 'type',
        label: 'Type',
        options: [
          { label: 'All Types', value: 'all' },
          { label: 'MCQ', value: 'MCQ' },
          { label: 'NAT', value: 'NAT' },
        ],
        selectedValue: typeFilter,
      },
      {
        id: 'published',
        label: 'Visibility',
        options: [
          { label: 'All', value: 'all' },
          { label: 'Published', value: 'true' },
          { label: 'Draft / Unpublished', value: 'false' },
        ],
        selectedValue: publishedFilter,
      },
    ],
    [examId, subjectId, typeFilter, publishedFilter]
  );

  const bankColumns: Column<PyqQuestion>[] = [
    {
      key: 'id',
      header: 'Question',
      render: (q) => (
        <div>
          <span className="font-mono text-xs font-bold text-[#6D28D9]">{q.id}</span>
          <span className="block text-xs font-semibold text-[var(--color-text-primary)]">
            {`${q.chapter} · ${q.topic}`}
          </span>
        </div>
      ),
    },
    {
      key: 'exam',
      header: 'Exam / Year',
      render: (q) => (
        <span className="text-xs font-semibold text-[var(--color-text-primary)]">
          {`${q.exam} (${q.year})`}
        </span>
      ),
    },
    { key: 'subject', header: 'Subject' },
    {
      key: 'type',
      header: 'Type',
      render: (q) => (
        <span className="px-2 py-0.5 rounded-lg bg-[#8B5CF6]/12 text-[#5B21B6] font-mono text-[11px] font-bold">
          {q.type}
        </span>
      ),
    },
    {
      key: 'published',
      header: 'Published',
      render: (q) => {
        const isPub = q.published !== false;
        return (
          <StatusPill
            status={isPub ? 'COMPLETED' : 'PENDING'}
            label={isPub ? 'Published' : 'Unpublished'}
          />
        );
      },
    },
    {
      key: 'actions',
      header: 'Actions',
      render: (q) => {
        const isPub = q.published !== false;
        const busy = busyId === q.id;
        return (
          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={() => openEditQuestion(q)}
              aria-label={`Edit ${q.id}`}
              className="min-h-[36px] inline-flex items-center gap-1 px-2.5 py-1 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 hover:bg-[#8B5CF6]/18 text-[#5B21B6] text-xs font-bold cursor-pointer"
            >
              <Edit2 className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Edit</span>
            </button>
            <button
              type="button"
              disabled={busy}
              onClick={() => void handlePublishToggle(q)}
              aria-label={isPub ? `Unpublish ${q.id}` : `Publish ${q.id}`}
              className="min-h-[36px] inline-flex items-center gap-1 px-2.5 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-[var(--color-text-primary)] text-xs font-bold cursor-pointer disabled:opacity-50"
            >
              {isPub ? (
                <EyeOff className="w-3.5 h-3.5" aria-hidden="true" />
              ) : (
                <Eye className="w-3.5 h-3.5" aria-hidden="true" />
              )}
              <span>{isPub ? 'Unpublish' : 'Publish'}</span>
            </button>
            <button
              type="button"
              onClick={() => setDeleteTarget(q)}
              aria-label={`Delete ${q.id}`}
              className="min-h-[36px] inline-flex items-center gap-1 px-2.5 py-1 rounded-xl border border-rose-500/35 bg-rose-500/10 hover:bg-rose-500/18 text-rose-800 text-xs font-bold cursor-pointer"
            >
              <Trash2 className="w-3.5 h-3.5" aria-hidden="true" />
              <span>Delete</span>
            </button>
          </div>
        );
      },
    },
  ];

  const coverageRows = useMemo(() => normalizeCoverageRows(coverageData), [coverageData]);
  const coverageColumns: Column<QuestionCoverageRow>[] = [
    { key: 'exam', header: 'Exam' },
    { key: 'subject', header: 'Subject' },
    {
      key: 'chapters',
      header: 'Chapters',
      render: (r) => <span className="font-bold tabular-nums">{r.chapters ?? 0}</span>,
    },
    {
      key: 'questions',
      header: 'Questions',
      render: (r) => <span className="font-bold tabular-nums">{r.questions ?? 0}</span>,
    },
    {
      key: 'with_solutions_pct',
      header: '% With Solutions',
      render: (r) => (
        <StatusPill
          status={(r.with_solutions_pct ?? 0) >= 90 ? 'COMPLETED' : 'PENDING'}
          label={`${Number(r.with_solutions_pct ?? 0).toFixed(1)}%`}
        />
      ),
    },
    {
      key: 'duplicate_candidates',
      header: 'Duplicate Candidates',
      render: (r) => (
        <span className="font-mono text-xs font-bold">
          {r.duplicate_candidates ?? 0}
        </span>
      ),
    },
  ];

  const documentColumns: Column<PyqDocumentItem>[] = [
    {
      key: 'filename',
      header: 'Document',
      render: (d) => (
        <div>
          <span className="font-bold text-[var(--color-text-primary)]">
            {d.original_name || d.filename}
          </span>
          <span className="block text-[11px] font-mono text-[var(--color-text-secondary)]">
            {d.document_id}
          </span>
        </div>
      ),
    },
    {
      key: 'exam',
      header: 'Exam / Year',
      render: (d) => <span>{`${d.exam || d.examId || d.exam_id || 'Exam'} · ${d.year}`}</span>,
    },
    {
      key: 'size_bytes',
      header: 'Size',
      render: (d) => (
        <span className="font-mono text-xs">
          {`${((d.size_bytes ?? d.size ?? 0) / 1024).toFixed(1)} KB`}
        </span>
      ),
    },
    {
      key: 'sha256',
      header: 'SHA-256',
      render: (d) => (
        <code
          title={d.sha256}
          className="text-[11px] font-mono px-2 py-0.5 rounded bg-[#8B5CF6]/10 text-[#5B21B6]"
        >
          {d.sha256}
        </code>
      ),
    },
    {
      key: 'uploaded_at',
      header: 'Uploaded',
      render: (d) => (
        <span
          className="font-mono text-xs text-[var(--color-text-secondary)]"
          title={formatAbsoluteIso(d.uploaded_at)}
        >
          {formatRelativeTime(d.uploaded_at)}
        </span>
      ),
    },
  ];

  const normalizedImportErrors = useMemo(
    () => normalizeImportErrors(importResult),
    [importResult]
  );

  return (
    <div className="space-y-6" data-testid="superadmin-questions">
      {/* Header + Tabs */}
      <div className="flex flex-wrap items-center justify-between gap-4">
        <div>
          <h2 className="text-xl font-extrabold text-[var(--color-text-primary)] flex items-center gap-2">
            <BookOpen className="w-5 h-5 text-[#7C3AED]" aria-hidden="true" />
            <span>PYQ Question Bank CMS</span>
          </h2>
          <p className="text-xs text-[var(--color-text-secondary)] mt-0.5">
            Author questions with live KaTeX preview, run CSV imports, inspect coverage, and triage issue reports
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {activeTab === 'bank' && (
            <button
              type="button"
              onClick={openNewQuestion}
              className="btn-glow min-h-[42px] inline-flex items-center gap-1.5 px-4 py-2 rounded-xl text-xs font-bold text-white cursor-pointer"
            >
              <Plus className="w-4 h-4" aria-hidden="true" />
              <span>New Question</span>
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              if (activeTab === 'bank') void fetchBankSlice();
              if (activeTab === 'coverage') void fetchCoverageSlice();
              if (activeTab === 'reports') {
                void fetchReportsSlice();
                void fetchDocumentsSlice();
              }
            }}
            className="min-h-[42px] inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-xs font-bold text-[var(--color-text-primary)] cursor-pointer"
          >
            <RefreshCw className="w-3.5 h-3.5" aria-hidden="true" />
            <span>Refresh</span>
          </button>
        </div>
      </div>

      {/* 4 Primary CMS Tabs */}
      <div role="tablist" aria-label="Questions CMS tabs" className="flex flex-wrap gap-2">
        {(
          [
            { id: 'bank', label: 'Bank', icon: BookOpen },
            { id: 'import', label: 'Import', icon: FileSpreadsheet },
            { id: 'coverage', label: 'Coverage', icon: BarChart3 },
            { id: 'reports', label: 'Reports & Docs', icon: AlertCircle },
          ] as const
        ).map((tab) => {
          const Icon = tab.icon;
          const active = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              onClick={() => setActiveTab(tab.id)}
              className={`min-h-[42px] inline-flex items-center gap-2 px-4 py-2 rounded-xl border text-xs font-bold transition-colors cursor-pointer ${
                active
                  ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
                  : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)] hover:text-[var(--color-text-primary)]'
              }`}
            >
              <Icon className="w-4 h-4" aria-hidden="true" />
              <span>{tab.label}</span>
            </button>
          );
        })}
      </div>

      {toast && (
        <div
          role="status"
          aria-live="polite"
          className="p-3.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 flex flex-wrap items-center justify-between gap-3"
        >
          <div className="flex items-center gap-2.5">
            <StatusPill status="COMPLETED" label={toast.label} />
            <span className="text-xs font-semibold text-emerald-950">{toast.message}</span>
          </div>
          <button
            type="button"
            onClick={() => setToast(null)}
            className="text-xs font-bold text-emerald-800 cursor-pointer"
          >
            ✕
          </button>
        </div>
      )}

      {mutationError && (
        <div
          role="alert"
          className="p-3.5 rounded-2xl border border-rose-500/35 bg-rose-500/10 text-rose-900 text-xs flex items-center justify-between gap-2"
        >
          <span>{mutationError}</span>
          <button
            type="button"
            onClick={() => setMutationError(null)}
            className="font-bold text-rose-800 cursor-pointer"
          >
            ✕
          </button>
        </div>
      )}

      {/* TAB 1: BANK */}
      {activeTab === 'bank' && (
        <div className="space-y-4">
          <GlassCard className="p-4 soft-3d-card space-y-3">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                setPage(1);
                setAppliedSearch(searchInput);
              }}
              className="flex flex-wrap items-center gap-2"
            >
              <div className="relative flex-1 min-w-[220px]">
                <Search
                  className="w-4 h-4 text-[var(--color-text-secondary)] absolute left-3 top-1/2 -translate-y-1/2"
                  aria-hidden="true"
                />
                <input
                  type="search"
                  value={searchInput}
                  onChange={(e) => setSearchInput(e.target.value)}
                  placeholder="Search statement, topic, or question ID…"
                  aria-label="Search questions"
                  className="w-full min-h-[40px] pl-9 pr-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
                />
              </div>
              <input
                type="number"
                min={QUESTION_YEAR_MIN}
                max={QUESTION_YEAR_MAX}
                value={yearFilter}
                onChange={(e) => {
                  setYearFilter(e.target.value);
                  setPage(1);
                }}
                placeholder="Year"
                aria-label="Filter by year"
                className="w-24 min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-sm text-[var(--color-text-primary)]"
              />
              <button
                type="submit"
                className="btn-glow min-h-[40px] px-4 py-1.5 rounded-xl text-xs font-bold text-white cursor-pointer"
              >
                Search
              </button>
            </form>

            <FilterBar
              filters={bankFilters}
              onFilterChange={(id, val) => {
                setPage(1);
                if (id === 'examId') setExamId(val);
                if (id === 'subjectId') setSubjectId(val);
                if (id === 'type') setTypeFilter(val);
                if (id === 'published') setPublishedFilter(val as 'all' | 'true' | 'false');
              }}
              onReset={() => {
                setExamId('all');
                setSubjectId('all');
                setTypeFilter('all');
                setPublishedFilter('all');
                setYearFilter('');
                setSearchInput('');
                setAppliedSearch('');
                setPage(1);
              }}
            />
          </GlassCard>

          {bankError && questions.length === 0 ? (
            <GlassCard className="p-6 soft-3d-card">
              <ErrorState
                title={
                  bankError.status
                    ? `Question Bank Unavailable (HTTP ${bankError.status})`
                    : 'Failed to Load Question Bank'
                }
                message={formatApiErrorBanner(bankError)}
                onRetry={() => void fetchBankSlice()}
              />
            </GlassCard>
          ) : (
            <DataTable
              caption="PYQ Question Bank"
              columns={bankColumns}
              rows={questions}
              loading={bankLoading}
              page={page}
              pageSize={limit}
              totalRows={totalCount}
              onPageChange={(next) => setPage(next)}
              emptyTitle="No questions found"
              emptyMessage="Adjust filters or create a new PYQ question."
            />
          )}
        </div>
      )}

      {/* TAB 2: CSV IMPORT */}
      {activeTab === 'import' && (
        <div className="space-y-4">
          <GlassCard className="p-5 soft-3d-card space-y-4">
            <div className="flex flex-wrap items-center justify-between gap-2">
              <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
                Bulk CSV Question Importer
              </h3>
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => setCsvText(SAMPLE_PYQ_CSV)}
                  className="min-h-[36px] px-3 py-1 rounded-xl border border-[#8B5CF6]/35 bg-[#8B5CF6]/10 text-[#5B21B6] text-xs font-bold cursor-pointer"
                >
                  Load Sample CSV
                </button>
                <label className="min-h-[36px] inline-flex items-center gap-1.5 px-3 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/80 text-xs font-bold text-[var(--color-text-primary)] cursor-pointer">
                  <Upload className="w-3.5 h-3.5" aria-hidden="true" />
                  <span>Choose CSV File</span>
                  <input
                    type="file"
                    accept=".csv,text/csv"
                    className="sr-only"
                    onChange={(e) => {
                      const f = e.target.files?.[0];
                      if (f) void f.text().then((txt) => setCsvText(txt));
                    }}
                  />
                </label>
              </div>
            </div>

            <form onSubmit={(e) => void handleRunCsvImport(e)} className="space-y-3">
              <textarea
                rows={7}
                value={csvText}
                onChange={(e) => setCsvText(e.target.value)}
                aria-label="CSV input text"
                placeholder="Paste CSV with header row: exam,year,shift,subject,chapter,topic,type,statement_html,option_a,option_b,option_c,option_d,correct_option,correct_numeric,solution_html,difficulty"
                className="w-full p-3 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono text-xs text-[var(--color-text-primary)]"
              />

              <div className="flex flex-wrap items-center justify-between gap-4">
                <div className="flex flex-wrap items-center gap-4 text-xs font-semibold text-[var(--color-text-primary)]">
                  <label className="flex items-center gap-1.5">
                    <span>Mode:</span>
                    <select
                      aria-label="Import mode"
                      value={importMode}
                      onChange={(e) => setImportMode(e.target.value as 'insert' | 'upsert')}
                      className="min-h-[36px] px-2.5 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs font-bold"
                    >
                      <option value="insert">Insert (skip duplicates)</option>
                      <option value="upsert">Upsert (update matching)</option>
                    </select>
                  </label>

                  <label className="flex items-center gap-2 cursor-pointer">
                    <input
                      type="checkbox"
                      checked={dryRun}
                      onChange={(e) => setDryRun(e.target.checked)}
                      className="accent-[#8B5CF6]"
                    />
                    <span>Dry Run (validate only, do not write)</span>
                  </label>
                </div>

                <button
                  type="submit"
                  disabled={importing}
                  className="btn-glow min-h-[42px] px-5 py-2 rounded-xl text-xs font-bold text-white cursor-pointer disabled:opacity-50"
                >
                  {importing ? 'Processing CSV…' : dryRun ? 'Validate CSV (Dry Run)' : 'Import CSV'}
                </button>
              </div>
            </form>
          </GlassCard>

          {importResult && (
            <GlassCard className="p-5 soft-3d-card space-y-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <h4 className="text-sm font-extrabold text-[var(--color-text-primary)]">
                  {importResult.dry_run ? 'CSV Validation Result (Dry Run)' : 'CSV Import Summary'}
                </h4>
                <div className="flex flex-wrap gap-2">
                  <StatusPill status="COMPLETED" label={`${importResult.imported} imported`} />
                  {(importResult.updated ?? 0) > 0 && (
                    <StatusPill status="INFO" label={`${importResult.updated} updated`} />
                  )}
                  <StatusPill status="PENDING" label={`${importResult.skipped} skipped`} />
                  <StatusPill
                    status={normalizedImportErrors.length > 0 ? 'FAILED' : 'COMPLETED'}
                    label={`${normalizedImportErrors.length} errors`}
                  />
                </div>
              </div>

              {normalizedImportErrors.length > 0 && (
                <div className="overflow-x-auto rounded-xl border border-rose-500/30 bg-rose-500/5">
                  <table className="w-full text-left text-xs text-[var(--color-text-primary)]">
                    <thead className="bg-rose-500/10 text-rose-900 uppercase">
                      <tr>
                        <th className="px-4 py-2.5 font-bold">CSV Row</th>
                        <th className="px-4 py-2.5 font-bold">Validation Error</th>
                      </tr>
                    </thead>
                    <tbody className="divide-y divide-rose-500/20">
                      {normalizedImportErrors.map((err, idx) => (
                        <tr key={`${err.row}-${idx}`}>
                          <td className="px-4 py-2 font-mono font-bold text-rose-800">
                            {`Row ${err.row}`}
                          </td>
                          <td className="px-4 py-2 text-rose-900">{err.message}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              )}
            </GlassCard>
          )}
        </div>
      )}

      {/* TAB 3: COVERAGE */}
      {activeTab === 'coverage' && (
        <div className="space-y-4">
          {coverageLoading && !coverageData ? (
            <SkeletonLoader height={260} className="w-full rounded-2xl" />
          ) : coverageError && !coverageData ? (
            <GlassCard className="p-6 soft-3d-card">
              <ErrorState
                title="Coverage Audit Unavailable"
                message={formatApiErrorBanner(coverageError)}
                onRetry={() => void fetchCoverageSlice()}
              />
            </GlassCard>
          ) : (
            <>
              <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
                <GlassCard className="p-4 soft-3d-card">
                  <span className="text-[11px] font-bold uppercase text-[var(--color-text-secondary)]">
                    Total Bank Questions
                  </span>
                  <p className="text-2xl font-black text-[var(--color-text-primary)] mt-1 tabular-nums">
                    {(coverageData?.totalQuestions ?? 0).toLocaleString('en-IN')}
                  </p>
                </GlassCard>
                <GlassCard className="p-4 soft-3d-card">
                  <span className="text-[11px] font-bold uppercase text-[var(--color-text-secondary)]">
                    Missing Explanations
                  </span>
                  <p className="text-2xl font-black text-amber-700 mt-1 tabular-nums">
                    {coverageData?.dataQuality?.missingExplanation?.length ?? 0}
                  </p>
                </GlassCard>
                <GlassCard className="p-4 soft-3d-card">
                  <span className="text-[11px] font-bold uppercase text-[var(--color-text-secondary)]">
                    Missing Answer Keys
                  </span>
                  <p className="text-2xl font-black text-rose-700 mt-1 tabular-nums">
                    {coverageData?.dataQuality?.missingAnswerKey?.length ?? 0}
                  </p>
                </GlassCard>
                <GlassCard className="p-4 soft-3d-card">
                  <span className="text-[11px] font-bold uppercase text-[var(--color-text-secondary)]">
                    Unpublished Drafts
                  </span>
                  <p className="text-2xl font-black text-[#6D28D9] mt-1 tabular-nums">
                    {coverageData?.dataQuality?.unpublished?.length ?? 0}
                  </p>
                </GlassCard>
              </div>

              <DataTable
                caption="PYQ Exam and Subject Coverage Matrix"
                columns={coverageColumns}
                rows={coverageRows}
                loading={coverageLoading}
                emptyTitle="No coverage matrix rows"
                emptyMessage="Coverage audit returned zero exam/subject buckets."
              />
            </>
          )}
        </div>
      )}

      {/* TAB 4: REPORTS & DOCUMENTS */}
      {activeTab === 'reports' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-2">
            <button
              type="button"
              onClick={() => setReportsSubTab('issues')}
              className={`min-h-[38px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border text-xs font-bold cursor-pointer ${
                reportsSubTab === 'issues'
                  ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
                  : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)]'
              }`}
            >
              <AlertCircle className="w-3.5 h-3.5" aria-hidden="true" />
              <span>{`Issue Reports (${reports.length})`}</span>
            </button>

            <button
              type="button"
              onClick={() => setReportsSubTab('documents')}
              className={`min-h-[38px] inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-xl border text-xs font-bold cursor-pointer ${
                reportsSubTab === 'documents'
                  ? 'bg-[#8B5CF6] text-white border-[#7C3AED]'
                  : 'bg-white/75 text-[var(--color-text-secondary)] border-[var(--color-glass-border)]'
              }`}
            >
              <FileText className="w-3.5 h-3.5" aria-hidden="true" />
              <span>{`Source Documents (${documents.length})`}</span>
            </button>
          </div>

          {reportsSubTab === 'issues' ? (
            reportsLoading && reports.length === 0 ? (
              <SkeletonLoader height={220} className="w-full rounded-2xl" />
            ) : reportsError && reports.length === 0 ? (
              <GlassCard className="p-6 soft-3d-card">
                <ErrorState
                  title="Issue Reports Unavailable"
                  message={formatApiErrorBanner(reportsError)}
                  onRetry={() => void fetchReportsSlice()}
                />
              </GlassCard>
            ) : reports.length === 0 ? (
              <GlassCard className="p-6 soft-3d-card">
                <EmptyState
                  title="No student issue reports recorded"
                  message="No open or resolved PYQ issue reports are queued for review."
                />
              </GlassCard>
            ) : (
              <div className="space-y-3">
                {reports.map((rep) => {
                  const rid = rep.report_id || rep.id || '';
                  const qid = rep.question_id || rep.questionId || '—';
                  const st = String(rep.status || 'open').toLowerCase();
                  const isOpen = st === 'open';
                  return (
                    <GlassCard key={rid} className="p-4 soft-3d-card space-y-3">
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <div className="flex flex-wrap items-center gap-2 text-xs">
                          <span className="font-mono font-bold text-[#6D28D9]">{rid}</span>
                          <span className="font-semibold text-[var(--color-text-primary)]">
                            {`Question: ${qid}`}
                          </span>
                          {(rep.report_count ?? rep.occurrences) && (
                            <StatusPill
                              status="INFO"
                              label={`${rep.report_count ?? rep.occurrences} report(s)`}
                            />
                          )}
                        </div>
                        <StatusPill
                          status={
                            st === 'open' ? 'PENDING' : st === 'rejected' ? 'FAILED' : 'COMPLETED'
                          }
                          label={st.toUpperCase()}
                        />
                      </div>

                      <p className="text-xs text-[var(--color-text-primary)]">
                        {`${rep.issue_type || rep.reason}${rep.note ? ` — ${rep.note}` : ''}`}
                      </p>

                      {rep.resolution_note && (
                        <p className="text-xs text-emerald-800 font-semibold">
                          {`Resolution: ${rep.resolution_note}`}
                        </p>
                      )}

                      {isOpen && (
                        <div className="space-y-2 pt-1">
                          <div className="grid grid-cols-1 md:grid-cols-2 gap-2">
                            <input
                              type="text"
                              value={resolveNotes[rid] || ''}
                              onChange={(e) =>
                                setResolveNotes((prev) => ({ ...prev, [rid]: e.target.value }))
                              }
                              placeholder="Resolution / rejection note"
                              className="px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs text-[var(--color-text-primary)]"
                            />
                            <input
                              type="text"
                              value={correctedStatements[rid] || ''}
                              onChange={(e) =>
                                setCorrectedStatements((prev) => ({
                                  ...prev,
                                  [rid]: e.target.value,
                                }))
                              }
                              placeholder="Optional corrected statement HTML"
                              className="px-3 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs text-[var(--color-text-primary)]"
                            />
                          </div>
                          <div className="flex flex-wrap gap-2">
                            <button
                              type="button"
                              disabled={busyId === rid}
                              onClick={() => void handleResolveReport(rep, 'fixed')}
                              className="min-h-[36px] inline-flex items-center gap-1 px-3 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-bold cursor-pointer disabled:opacity-50"
                            >
                              <CheckCircle2 className="w-3.5 h-3.5" aria-hidden="true" />
                              <span>Mark Fixed</span>
                            </button>
                            <button
                              type="button"
                              disabled={busyId === rid}
                              onClick={() => void handleResolveReport(rep, 'rejected')}
                              className="min-h-[36px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/80 hover:bg-white text-[var(--color-text-primary)] text-xs font-bold cursor-pointer disabled:opacity-50"
                            >
                              Reject
                            </button>
                          </div>
                        </div>
                      )}
                    </GlassCard>
                  );
                })}
              </div>
            )
          ) : (
            <div className="space-y-4">
              <GlassCard className="p-5 soft-3d-card space-y-3">
                <h3 className="text-sm font-extrabold text-[var(--color-text-primary)]">
                  Upload Official PYQ PDF Paper (max 25 MB)
                </h3>
                <div className="flex flex-wrap items-center gap-3">
                  <select
                    aria-label="PDF exam"
                    value={docExam}
                    onChange={(e) => setDocExam(e.target.value)}
                    className="min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs font-bold text-[var(--color-text-primary)]"
                  >
                    <option value="jee_main">JEE Main</option>
                    <option value="jee_advanced">JEE Advanced</option>
                    <option value="neet">NEET</option>
                    <option value="mht_cet">MHT-CET</option>
                  </select>
                  <input
                    type="number"
                    aria-label="PDF year"
                    min={QUESTION_YEAR_MIN}
                    max={QUESTION_YEAR_MAX}
                    value={docYear}
                    onChange={(e) => setDocYear(e.target.value)}
                    className="w-24 min-h-[40px] px-3 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 text-xs font-bold text-[var(--color-text-primary)]"
                  />
                  <label className="btn-glow min-h-[40px] inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-bold text-white cursor-pointer">
                    <Upload className="w-3.5 h-3.5" aria-hidden="true" />
                    <span>{uploadingDoc ? 'Uploading…' : 'Upload PDF Paper'}</span>
                    <input
                      type="file"
                      accept=".pdf,application/pdf"
                      disabled={uploadingDoc}
                      className="sr-only"
                      onChange={(e) => void handlePdfUpload(e.target.files?.[0] || null)}
                    />
                  </label>
                </div>
              </GlassCard>

              {docsError && documents.length === 0 ? (
                <GlassCard className="p-6 soft-3d-card">
                  <ErrorState
                    title="Documents Unavailable"
                    message={formatApiErrorBanner(docsError)}
                    onRetry={() => void fetchDocumentsSlice()}
                  />
                </GlassCard>
              ) : (
                <DataTable
                  caption="Uploaded PYQ PDF Metadata"
                  columns={documentColumns}
                  rows={documents}
                  loading={docsLoading}
                  emptyTitle="No source PDFs uploaded"
                  emptyMessage="Upload an official exam PDF above to record its SHA-256 source reference."
                />
              )}
            </div>
          )}
        </div>
      )}

      {/* Question Editor Drawer with Live KaTeX Preview */}
      <GlassBottomSheet
        isOpen={Boolean(editingQuestion)}
        onClose={() => {
          setEditingQuestion(null);
          setEditorId(null);
        }}
        title={editorId ? `Edit Question — ${editorId}` : 'Create PYQ Question'}
      >
        {editingQuestion && (
          <form onSubmit={(e) => void handleSaveEditor(e)} className="space-y-4 text-xs">
            {editorErrors.length > 0 && (
              <div
                role="alert"
                className="p-3 rounded-xl border border-rose-500/35 bg-rose-500/10 text-rose-900 space-y-1"
              >
                {editorErrors.map((errMsg, idx) => (
                  <p key={idx}>{errMsg}</p>
                ))}
              </div>
            )}

            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              <label className="block font-bold text-[var(--color-text-primary)]">
                Exam
                <select
                  value={editingQuestion.exam || 'JEE Main'}
                  onChange={(e) =>
                    setEditingQuestion({
                      ...editingQuestion,
                      exam: e.target.value,
                      examId: e.target.value.toLowerCase().replace(/[^a-z0-9]+/g, '_'),
                    })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                >
                  <option value="JEE Main">JEE Main</option>
                  <option value="JEE Advanced">JEE Advanced</option>
                  <option value="NEET">NEET</option>
                  <option value="MHT-CET">MHT-CET</option>
                </select>
              </label>

              <label className="block font-bold text-[var(--color-text-primary)]">
                Subject
                <select
                  value={editingQuestion.subject || 'Physics'}
                  onChange={(e) =>
                    setEditingQuestion({
                      ...editingQuestion,
                      subject: e.target.value,
                      subjectId: e.target.value.toLowerCase(),
                    })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                >
                  <option value="Physics">Physics</option>
                  <option value="Chemistry">Chemistry</option>
                  <option value="Mathematics">Mathematics</option>
                  <option value="Biology">Biology</option>
                </select>
              </label>

              <label className="block font-bold text-[var(--color-text-primary)]">
                Year
                <input
                  type="number"
                  min={QUESTION_YEAR_MIN}
                  max={QUESTION_YEAR_MAX}
                  value={editingQuestion.year ?? 2024}
                  onChange={(e) =>
                    setEditingQuestion({ ...editingQuestion, year: Number(e.target.value) })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                />
              </label>

              <label className="block font-bold text-[var(--color-text-primary)]">
                Type
                <select
                  value={editingQuestion.type || 'MCQ'}
                  onChange={(e) =>
                    setEditingQuestion({ ...editingQuestion, type: e.target.value })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                >
                  <option value="MCQ">MCQ</option>
                  <option value="NAT">NAT</option>
                </select>
              </label>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              <label className="block font-bold text-[var(--color-text-primary)]">
                Chapter
                <input
                  type="text"
                  maxLength={QUESTION_TEXT_MAX_LEN}
                  value={editingQuestion.chapter || ''}
                  onChange={(e) =>
                    setEditingQuestion({ ...editingQuestion, chapter: e.target.value })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                />
              </label>

              <label className="block font-bold text-[var(--color-text-primary)]">
                Topic
                <input
                  type="text"
                  maxLength={QUESTION_TEXT_MAX_LEN}
                  value={editingQuestion.topic || ''}
                  onChange={(e) =>
                    setEditingQuestion({ ...editingQuestion, topic: e.target.value })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                />
              </label>

              <label className="block font-bold text-[var(--color-text-primary)]">
                Difficulty
                <select
                  value={editingQuestion.difficulty || 'medium'}
                  onChange={(e) =>
                    setEditingQuestion({ ...editingQuestion, difficulty: e.target.value })
                  }
                  className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                >
                  <option value="easy">Easy</option>
                  <option value="medium">Medium</option>
                  <option value="hard">Hard</option>
                </select>
              </label>
            </div>

            <div>
              <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                Statement (HTML + KaTeX `$...$`)
              </label>
              <textarea
                rows={3}
                value={editingQuestion.statementHtml}
                onChange={(e) =>
                  setEditingQuestion({ ...editingQuestion, statementHtml: e.target.value })
                }
                className="w-full p-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
              <div className="mt-2 p-3 rounded-xl border border-[#8B5CF6]/25 bg-[#8B5CF6]/6">
                <span className="block text-[10px] font-bold uppercase text-[#6D28D9] mb-1">
                  Live KaTeX Statement Preview
                </span>
                <LatexRenderer content={editingQuestion.statementHtml || ''} />
              </div>
            </div>

            {editingQuestion.type === 'MCQ' ? (
              <div className="space-y-2">
                <div className="flex items-center justify-between">
                  <span className="font-bold text-[var(--color-text-primary)]">Options (MCQ)</span>
                  <label className="font-bold text-[var(--color-text-primary)] flex items-center gap-1.5">
                    <span>Correct Option:</span>
                    <select
                      value={editingQuestion.correctOption || 'A'}
                      onChange={(e) =>
                        setEditingQuestion({ ...editingQuestion, correctOption: e.target.value })
                      }
                      className="px-2 py-1 rounded-lg border border-[var(--color-glass-border)] bg-white/85"
                    >
                      {['A', 'B', 'C', 'D'].map((optId) => (
                        <option key={optId} value={optId}>
                          {optId}
                        </option>
                      ))}
                    </select>
                  </label>
                </div>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
                  {(editingQuestion.options || []).map((opt, idx) => (
                    <label key={opt.id || idx} className="block">
                      <span className="font-mono font-bold text-[#6D28D9]">{`Option ${opt.id}`}</span>
                      <input
                        type="text"
                        value={opt.text}
                        onChange={(e) => {
                          const nextOpts = [...(editingQuestion.options || [])];
                          nextOpts[idx] = { ...opt, text: e.target.value };
                          setEditingQuestion({ ...editingQuestion, options: nextOpts });
                        }}
                        className="mt-0.5 w-full min-h-[36px] px-2.5 py-1 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                      />
                    </label>
                  ))}
                </div>
              </div>
            ) : (
              <div className="grid grid-cols-2 gap-3">
                <label className="block font-bold text-[var(--color-text-primary)]">
                  Numerical Answer
                  <input
                    type="number"
                    step="any"
                    value={editingQuestion.numericalAnswer ?? ''}
                    onChange={(e) =>
                      setEditingQuestion({
                        ...editingQuestion,
                        numericalAnswer:
                          e.target.value === '' ? undefined : Number(e.target.value),
                      })
                    }
                    className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                  />
                </label>
                <label className="block font-bold text-[var(--color-text-primary)]">
                  Tolerance (+/-)
                  <input
                    type="number"
                    step="0.01"
                    min="0.001"
                    value={editingQuestion.numericalTolerance ?? 0.05}
                    onChange={(e) =>
                      setEditingQuestion({
                        ...editingQuestion,
                        numericalTolerance: Number(e.target.value),
                      })
                    }
                    className="mt-1 w-full min-h-[38px] px-2.5 py-1.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85"
                  />
                </label>
              </div>
            )}

            <div>
              <label className="block font-bold text-[var(--color-text-primary)] mb-1">
                Solution Explanation (HTML + KaTeX)
              </label>
              <textarea
                rows={3}
                value={editingQuestion.solutionHtml}
                onChange={(e) =>
                  setEditingQuestion({ ...editingQuestion, solutionHtml: e.target.value })
                }
                className="w-full p-2.5 rounded-xl border border-[var(--color-glass-border)] bg-white/85 font-mono"
              />
              <div className="mt-2 p-3 rounded-xl border border-emerald-500/25 bg-emerald-500/6">
                <span className="block text-[10px] font-bold uppercase text-emerald-700 mb-1">
                  Live KaTeX Solution Preview
                </span>
                <LatexRenderer content={editingQuestion.solutionHtml || ''} />
              </div>
            </div>

            <div className="flex justify-end gap-3 pt-2">
              <button
                type="button"
                onClick={() => {
                  setEditingQuestion(null);
                  setEditorId(null);
                }}
                className="min-h-[40px] px-4 py-2 rounded-xl border border-[var(--color-glass-border)] bg-white/75 font-bold cursor-pointer"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={savingEditor || editorErrors.length > 0}
                className="btn-glow min-h-[40px] px-5 py-2 rounded-xl font-bold text-white cursor-pointer disabled:opacity-50"
              >
                {savingEditor ? 'Saving…' : editorId ? 'Save Question' : 'Create Question'}
              </button>
            </div>
          </form>
        )}
      </GlassBottomSheet>

      {/* Non-Optimistic Delete Confirmation */}
      <ConfirmDialog
        isOpen={Boolean(deleteTarget)}
        title={`Delete Question ${deleteTarget?.id || ''}?`}
        description="This permanently removes the question from the PYQ bank. Student sessions and assessments referencing this ID will no longer serve it."
        confirmLabel="Delete Permanently"
        isDestructive
        isLoading={deleting}
        onCancel={() => setDeleteTarget(null)}
        onConfirm={() => void handleConfirmDelete()}
      />
    </div>
  );
};

export default SuperAdminQuestions;
