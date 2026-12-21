import axios from 'axios';
import api from '../lib/api';
import type {
  ApiError,
  AssessmentsQueryParams,
  AssessmentsResponse,
  College,
  CollegeCutoffUpdateRequest,
  CollegesQueryParams,
  CollegesResponse,
  CreateHomeworkAssignmentRequest,
  CreateHomeworkAssignmentResponse,
  DemoSessionRequest,
  DemoSessionResponse,
  FlashCard,
  FlashCardCreateRequest,
  FlashcardsQueryParams,
  FlashcardsResponse,
  MonitoringAnalyticsResponse,
  MonitoringPageParams,
  MonitoringSchedulesResponse,
  MonitoringSubmissionsResponse,
  MonitoringTestsResponse,
  OverviewResponse,
  PanelError,
  PaymentsReportResponse,
  PlanUpdateRequest,
  PublicStatsResponse,
  PYQQuestionUpsertRequest,
  PyqDocumentsResponse,
  PyqQuestion,
  QuestionCoverageResponse,
  QuestionImportRequest,
  QuestionImportResponse,
  QuestionReportResolveRequest,
  QuestionReportsResponse,
  QuestionsQueryParams,
  QuestionsResponse,
  SubscriptionPlanAdmin,
  SubscriptionsListResponse,
  SubscriptionsQueryParams,
  SuperAdminLoginRequest,
  SuperAdminLoginResponse,
  SuperAdminLogoutResponse,
  SuperAdminPingResponse,
  SystemConfigResponse,
  SystemConfigUpdateRequest,
  UserActionRequest,
  UserActionResponse,
  UsersQueryParams,
  UsersResponse,
  WorkflowStatsResponse,
} from './types';

export type {
  MonitoringAnalyticsResponse,
  MonitoringPageParams,
  MonitoringSchedulesResponse,
  MonitoringSubmissionsResponse,
  MonitoringTestsResponse,
} from './types';

/**
 * Canonical 1:1 backend route contract map for all Phase 02–08 SuperAdmin endpoints.
 */
export const SUPERADMIN_ENDPOINTS = {
  LOGIN: '/api/superadmin/login',
  LOGOUT: '/api/superadmin/logout',
  DEMO_SESSION: '/api/superadmin/demo-session',
  PING: '/api/superadmin/ping',
  OVERVIEW: '/api/superadmin/overview',
  PUBLIC_STATS: '/api/superadmin/public-stats',
  USERS: '/api/superadmin/users',
  USER_ACTION: '/api/superadmin/users/action',
  SUBSCRIPTIONS: '/api/superadmin/subscriptions',
  PLANS_MANAGE: '/api/superadmin/plans/manage',
  PLAN_BY_ID: (planId: string) => `/api/superadmin/plans/${encodeURIComponent(planId)}`,
  PAYMENTS_REPORT: '/api/superadmin/payments/report',
  QUESTIONS: '/api/superadmin/questions',
  QUESTION_BY_ID: (questionId: string) => `/api/superadmin/questions/${encodeURIComponent(questionId)}`,
  QUESTION_PUBLISH: (questionId: string) =>
    `/api/superadmin/questions/${encodeURIComponent(questionId)}/publish`,
  QUESTIONS_IMPORT_CSV: '/api/superadmin/questions/import-csv',
  PYQ_COVERAGE: '/api/superadmin/pyq-coverage',
  PYQ_REPORTS: '/api/superadmin/pyq-reports',
  PYQ_REPORT_RESOLVE: (reportId: string) =>
    `/api/superadmin/pyq-reports/${encodeURIComponent(reportId)}/resolve`,
  PYQ_DOCUMENTS: '/api/superadmin/pyq-documents',
  PYQ_DOCUMENTS_UPLOAD: '/api/superadmin/pyq-documents/upload',
  FLASHCARDS: '/api/superadmin/flashcards',
  FLASHCARD_BY_ID: (cardId: string) => `/api/superadmin/flashcards/${encodeURIComponent(cardId)}`,
  COLLEGES: '/api/superadmin/colleges',
  COLLEGE_BY_ID: (collegeId: string) => `/api/superadmin/colleges/${encodeURIComponent(collegeId)}`,
  ASSESSMENTS: '/api/superadmin/assessments',
  SYSTEM_CONFIG: '/api/superadmin/system-config',
  TESTS: '/api/superadmin/tests',
  SUBMISSIONS: '/api/superadmin/submissions',
  ANALYTICS: '/api/superadmin/analytics',
  SCHEDULES: '/api/superadmin/schedules',
  WORKFLOW_STATS: '/api/superadmin/workflow-stats',
} as const;

/**
 * Normalizes unknown / Axios failures into the documented `ApiError` envelope.
 */
export function toApiError(err: unknown): ApiError {
  if (axios.isAxiosError(err) || (typeof err === 'object' && err !== null && (err as any).isAxiosError)) {
    const axiosErr = err as any;
    const status: number | undefined = axiosErr.response?.status;
    const data = axiosErr.response?.data;

    if (data?.error && typeof data.error === 'object') {
      return {
        code: String(data.error.code || `HTTP_${status ?? 'ERROR'}`),
        message: String(data.error.message || axiosErr.message || 'Request failed'),
        details: data.error.details,
        request_id: data.error.request_id,
        status,
      };
    }

    let message = '';
    if (typeof data?.detail === 'string') {
      message = data.detail;
    } else if (Array.isArray(data?.detail)) {
      message = data.detail.map((d: any) => d.msg || JSON.stringify(d)).join(', ');
    } else if (typeof data?.message === 'string') {
      message = data.message;
    }

    const fallbackCode =
      status === 401
        ? 'AUTHENTICATION_REQUIRED'
        : status === 403
        ? 'PERMISSION_DENIED'
        : status === 404
        ? 'NOT_FOUND'
        : status === 409
        ? 'RESOURCE_CONFLICT'
        : status === 422
        ? 'VALIDATION_ERROR'
        : status === 429
        ? 'RATE_LIMITED'
        : status === 503
        ? 'MAINTENANCE_MODE'
        : status
        ? `HTTP_${status}`
        : 'NETWORK_ERROR';

    return {
      code: fallbackCode,
      message: message || axiosErr.message || `HTTP ${status ?? 'Error'}`,
      details: data && typeof data === 'object' ? data : undefined,
      status,
    };
  }

  if (err instanceof Error) {
    return { code: 'CLIENT_ERROR', message: err.message };
  }
  return { code: 'UNKNOWN_ERROR', message: String(err) };
}

/**
 * Backward-compatible error mapper returning `PanelError` enriched with `ApiError` fields.
 */
export function toPanelError(err: unknown): PanelError {
  const apiErr = toApiError(err);
  return {
    message: apiErr.message,
    detail: apiErr.message,
    status: apiErr.status,
    code: apiErr.code,
    details: apiErr.details,
    request_id: apiErr.request_id,
  };
}

// ─── 1. Auth, Demo Session & Health ──────────────────────────────────────────

export async function loginSuperAdmin(
  req: SuperAdminLoginRequest
): Promise<SuperAdminLoginResponse> {
  const res = await api.post<SuperAdminLoginResponse>(SUPERADMIN_ENDPOINTS.LOGIN, req);
  return res.data;
}

export async function logoutSuperAdmin(): Promise<SuperAdminLogoutResponse> {
  const res = await api.post<SuperAdminLogoutResponse>(SUPERADMIN_ENDPOINTS.LOGOUT);
  return res.data;
}

export async function createDemoSession(
  req: DemoSessionRequest
): Promise<DemoSessionResponse> {
  const res = await api.post<DemoSessionResponse>(SUPERADMIN_ENDPOINTS.DEMO_SESSION, req);
  return res.data;
}

export async function pingSuperAdmin(): Promise<SuperAdminPingResponse> {
  const res = await api.get<SuperAdminPingResponse>(SUPERADMIN_ENDPOINTS.PING);
  return res.data;
}

// ─── 2. Executive Overview & Public Stats ────────────────────────────────────

export async function getOverview(options?: {
  signal?: AbortSignal;
}): Promise<OverviewResponse> {
  const res = await api.get<OverviewResponse>(SUPERADMIN_ENDPOINTS.OVERVIEW, {
    signal: options?.signal,
  });
  return res.data;
}

export async function getPublicStats(): Promise<PublicStatsResponse> {
  const res = await api.get<PublicStatsResponse>(SUPERADMIN_ENDPOINTS.PUBLIC_STATS);
  return res.data;
}

// ─── 3. User Governance & Subscriptions ──────────────────────────────────────

export async function getUsers(params?: UsersQueryParams): Promise<UsersResponse> {
  const res = await api.get<UsersResponse>(SUPERADMIN_ENDPOINTS.USERS, { params });
  return res.data;
}

export async function executeUserAction(
  req: UserActionRequest,
  options?: { idempotencyKey?: string }
): Promise<UserActionResponse> {
  const headers = options?.idempotencyKey
    ? { 'Idempotency-Key': options.idempotencyKey }
    : undefined;
  const res = await api.post<UserActionResponse>(SUPERADMIN_ENDPOINTS.USER_ACTION, req, {
    headers,
  });
  return res.data;
}

export async function getSubscriptions(
  params?: SubscriptionsQueryParams
): Promise<SubscriptionsListResponse> {
  const res = await api.get<SubscriptionsListResponse>(SUPERADMIN_ENDPOINTS.SUBSCRIPTIONS, {
    params,
  });
  return res.data;
}

export async function getManagedPlans(): Promise<{
  status: boolean;
  plans: SubscriptionPlanAdmin[];
}> {
  const res = await api.get(SUPERADMIN_ENDPOINTS.PLANS_MANAGE);
  return res.data;
}

export async function updatePlan(
  planId: string,
  data: PlanUpdateRequest
): Promise<{ status: boolean; message: string; plan: SubscriptionPlanAdmin }> {
  const res = await api.put(SUPERADMIN_ENDPOINTS.PLAN_BY_ID(planId), data);
  return res.data;
}

export async function getPaymentsReport(): Promise<PaymentsReportResponse> {
  const res = await api.get<PaymentsReportResponse>(SUPERADMIN_ENDPOINTS.PAYMENTS_REPORT);
  return res.data;
}

// ─── 4. PYQ Questions CMS ────────────────────────────────────────────────────

export async function getQuestions(params?: QuestionsQueryParams): Promise<QuestionsResponse> {
  const res = await api.get<QuestionsResponse>(SUPERADMIN_ENDPOINTS.QUESTIONS, { params });
  return res.data;
}

export async function getQuestionById(
  questionId: string
): Promise<{ status: boolean; question: PyqQuestion }> {
  const res = await api.get(SUPERADMIN_ENDPOINTS.QUESTION_BY_ID(questionId));
  return res.data;
}

export async function createQuestion(
  data: PYQQuestionUpsertRequest
): Promise<{ status: boolean; message: string; question: PyqQuestion }> {
  const res = await api.post(SUPERADMIN_ENDPOINTS.QUESTIONS, data);
  return res.data;
}

export async function updateQuestion(
  id: string,
  data: Partial<PYQQuestionUpsertRequest>
): Promise<{ status: boolean; message: string; question: PyqQuestion }> {
  const res = await api.put(SUPERADMIN_ENDPOINTS.QUESTION_BY_ID(id), data);
  return res.data;
}

export async function deleteQuestion(
  id: string
): Promise<{ status: boolean; message: string }> {
  const res = await api.delete(SUPERADMIN_ENDPOINTS.QUESTION_BY_ID(id));
  return res.data;
}

export async function publishQuestion(
  questionId: string,
  published: boolean
): Promise<{ status: boolean; question: PyqQuestion }> {
  const res = await api.post(SUPERADMIN_ENDPOINTS.QUESTION_PUBLISH(questionId), { published });
  return res.data;
}

export async function importQuestionsCsv(
  data: QuestionImportRequest
): Promise<QuestionImportResponse> {
  const res = await api.post<QuestionImportResponse>(
    SUPERADMIN_ENDPOINTS.QUESTIONS_IMPORT_CSV,
    data
  );
  return res.data;
}

export async function getPyqCoverage(): Promise<QuestionCoverageResponse> {
  const res = await api.get<QuestionCoverageResponse>(SUPERADMIN_ENDPOINTS.PYQ_COVERAGE);
  return res.data;
}

export async function getPyqReports(): Promise<QuestionReportsResponse> {
  const res = await api.get<QuestionReportsResponse>(SUPERADMIN_ENDPOINTS.PYQ_REPORTS);
  return res.data;
}

export async function resolvePyqReport(
  reportId: string,
  data: QuestionReportResolveRequest
): Promise<{ status: boolean; message: string }> {
  const res = await api.post(SUPERADMIN_ENDPOINTS.PYQ_REPORT_RESOLVE(reportId), data);
  return res.data;
}

export async function uploadPyqDocument(
  formData: FormData
): Promise<{ status: boolean; document: Record<string, any> }> {
  const res = await api.post(SUPERADMIN_ENDPOINTS.PYQ_DOCUMENTS_UPLOAD, formData, {
    headers: { 'Content-Type': 'multipart/form-data' },
  });
  return res.data;
}

export async function getPyqDocuments(): Promise<PyqDocumentsResponse> {
  const res = await api.get<PyqDocumentsResponse>(SUPERADMIN_ENDPOINTS.PYQ_DOCUMENTS);
  return res.data;
}

// ─── 5. Flashcards & Colleges Content CMS ────────────────────────────────────

export async function getFlashcards(
  params?: FlashcardsQueryParams
): Promise<FlashcardsResponse> {
  const res = await api.get<FlashcardsResponse>(SUPERADMIN_ENDPOINTS.FLASHCARDS, { params });
  return res.data;
}

export async function createFlashcard(
  data: FlashCardCreateRequest
): Promise<{ status: boolean; message: string; card: FlashCard }> {
  const res = await api.post(SUPERADMIN_ENDPOINTS.FLASHCARDS, data);
  return res.data;
}

export async function deleteFlashcard(
  cardId: string,
  options?: { force?: boolean; reason?: string }
): Promise<{ status: boolean; message: string }> {
  const res = await api.delete(SUPERADMIN_ENDPOINTS.FLASHCARD_BY_ID(cardId), {
    params: options,
  });
  if (res.data && typeof res.data === 'object') {
    return res.data;
  }
  return { status: true, message: 'Flashcard deleted' };
}

export async function getColleges(params?: CollegesQueryParams): Promise<CollegesResponse> {
  const res = await api.get<CollegesResponse>(SUPERADMIN_ENDPOINTS.COLLEGES, { params });
  return res.data;
}

export async function updateCollegeCutoffs(
  collegeId: string,
  data: CollegeCutoffUpdateRequest
): Promise<{ status: boolean; message: string; college: College }> {
  const res = await api.put(SUPERADMIN_ENDPOINTS.COLLEGE_BY_ID(collegeId), data);
  return res.data;
}

// ─── 6. Assessments & Live Monitoring Feeds ──────────────────────────────────

export async function getAssessments(
  params?: AssessmentsQueryParams
): Promise<AssessmentsResponse> {
  const res = await api.get<AssessmentsResponse>(SUPERADMIN_ENDPOINTS.ASSESSMENTS, { params });
  return res.data;
}

export async function createHomeworkAssignment(
  data: CreateHomeworkAssignmentRequest
): Promise<CreateHomeworkAssignmentResponse> {
  const res = await api.post<CreateHomeworkAssignmentResponse>(
    '/api/assignment/teacher/create',
    data
  );
  return res.data;
}

export async function getMonitoringTests(
  params: MonitoringPageParams = {},
  options?: { signal?: AbortSignal }
): Promise<MonitoringTestsResponse> {
  const res = await api.get<MonitoringTestsResponse>(SUPERADMIN_ENDPOINTS.TESTS, {
    params,
    signal: options?.signal,
  });
  return res.data;
}

export async function getMonitoringSubmissions(
  params: MonitoringPageParams = {},
  options?: { signal?: AbortSignal }
): Promise<MonitoringSubmissionsResponse> {
  const res = await api.get<MonitoringSubmissionsResponse>(SUPERADMIN_ENDPOINTS.SUBMISSIONS, {
    params,
    signal: options?.signal,
  });
  return res.data;
}

export async function getMonitoringAnalytics(
  params: MonitoringPageParams = {},
  options?: { signal?: AbortSignal }
): Promise<MonitoringAnalyticsResponse> {
  const res = await api.get<MonitoringAnalyticsResponse>(SUPERADMIN_ENDPOINTS.ANALYTICS, {
    params,
    signal: options?.signal,
  });
  return res.data;
}

export async function getMonitoringSchedules(
  params: MonitoringPageParams = {},
  options?: { signal?: AbortSignal }
): Promise<MonitoringSchedulesResponse> {
  const res = await api.get<MonitoringSchedulesResponse>(SUPERADMIN_ENDPOINTS.SCHEDULES, {
    params,
    signal: options?.signal,
  });
  return res.data;
}

export async function getWorkflowStats(options?: {
  signal?: AbortSignal;
}): Promise<WorkflowStatsResponse> {
  const res = await api.get<WorkflowStatsResponse>(SUPERADMIN_ENDPOINTS.WORKFLOW_STATS, {
    signal: options?.signal,
  });
  return res.data;
}

// ─── 7. AI Guardrails & System Configuration ─────────────────────────────────

export async function getSystemConfig(params?: {
  reveal?: 'full';
  audit_offset?: number;
}): Promise<SystemConfigResponse> {
  const res = await api.get<SystemConfigResponse>(SUPERADMIN_ENDPOINTS.SYSTEM_CONFIG, { params });
  return res.data;
}

export async function updateSystemConfig(
  data: SystemConfigUpdateRequest
): Promise<SystemConfigResponse & { status: boolean; message: string }> {
  const res = await api.put(SUPERADMIN_ENDPOINTS.SYSTEM_CONFIG, data);
  return res.data;
}
