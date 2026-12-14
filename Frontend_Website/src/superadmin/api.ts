import axios from 'axios';
import api from '../lib/api';
import type {
  SuperAdminLoginRequest,
  SuperAdminLoginResponse,
  OverviewResponse,
  UsersResponse,
  UserActionRequest,
  UserActionResponse,
  QuestionsResponse,
  PYQQuestionUpsertRequest,
  PyqQuestion,
  FlashcardsResponse,
  FlashCard,
  FlashCardCreateRequest,
  CollegesResponse,
  College,
  CollegeCutoffUpdateRequest,
  AssessmentsResponse,
  SystemConfigResponse,
  SystemConfigUpdateRequest,
  SystemConfig,
  PanelError,
} from './types';

/**
 * Maps unknown / axios errors into normalized PanelError surfacing FastAPI detail string.
 */
export function toPanelError(err: unknown): PanelError {
  if (axios.isAxiosError(err)) {
    const data = err.response?.data;
    let detail = '';
    if (typeof data?.detail === 'string') {
      detail = data.detail;
    } else if (Array.isArray(data?.detail)) {
      detail = data.detail.map((d: any) => d.msg || JSON.stringify(d)).join(', ');
    } else if (typeof data?.message === 'string') {
      detail = data.message;
    } else if (typeof data?.error?.message === 'string') {
      detail = data.error.message;
    }

    return {
      message: detail || err.message || `HTTP ${err.response?.status ?? 'Error'}`,
      detail: detail || undefined,
      status: err.response?.status,
    };
  }
  if (err instanceof Error) {
    return { message: err.message };
  }
  return { message: String(err) };
}

// 1. Login
export async function loginSuperAdmin(
  req: SuperAdminLoginRequest
): Promise<SuperAdminLoginResponse> {
  const res = await api.post<SuperAdminLoginResponse>('/api/superadmin/login', req);
  return res.data;
}

// 2. Overview
export async function getOverview(): Promise<OverviewResponse> {
  const res = await api.get<OverviewResponse>('/api/superadmin/overview');
  return res.data;
}

// 3. Users
export async function getUsers(): Promise<UsersResponse> {
  const res = await api.get<UsersResponse>('/api/superadmin/users');
  return res.data;
}

export async function executeUserAction(
  req: UserActionRequest
): Promise<UserActionResponse> {
  const res = await api.post<UserActionResponse>('/api/superadmin/users/action', req);
  return res.data;
}

// 4. Questions CMS
export async function getQuestions(params?: {
  examId?: string;
  subjectId?: string;
  search?: string;
}): Promise<QuestionsResponse> {
  const res = await api.get<QuestionsResponse>('/api/superadmin/questions', { params });
  return res.data;
}

export async function createQuestion(
  data: PYQQuestionUpsertRequest
): Promise<{ status: boolean; message: string; question: PyqQuestion }> {
  const res = await api.post('/api/superadmin/questions', data);
  return res.data;
}

export async function updateQuestion(
  id: string,
  data: PYQQuestionUpsertRequest
): Promise<{ status: boolean; message: string; question: PyqQuestion }> {
  const res = await api.put(`/api/superadmin/questions/${encodeURIComponent(id)}`, data);
  return res.data;
}

export async function deleteQuestion(
  id: string
): Promise<{ status: boolean; message: string }> {
  const res = await api.delete(`/api/superadmin/questions/${encodeURIComponent(id)}`);
  return res.data;
}

// 5. Flashcards CMS
export async function getFlashcards(): Promise<FlashcardsResponse> {
  const res = await api.get<FlashcardsResponse>('/api/superadmin/flashcards');
  return res.data;
}

export async function createFlashcard(
  data: FlashCardCreateRequest
): Promise<{ status: boolean; message: string; card: FlashCard }> {
  const res = await api.post('/api/superadmin/flashcards', data);
  return res.data;
}

export async function deleteFlashcard(
  cardId: string
): Promise<{ status: boolean; message: string }> {
  const res = await api.delete(`/api/superadmin/flashcards/${encodeURIComponent(cardId)}`);
  return res.data;
}

// 6. Colleges CMS
export async function getColleges(): Promise<CollegesResponse> {
  const res = await api.get<CollegesResponse>('/api/superadmin/colleges');
  return res.data;
}

export async function updateCollegeCutoffs(
  collegeId: string,
  data: CollegeCutoffUpdateRequest
): Promise<{ status: boolean; message: string; college: College }> {
  const res = await api.put(`/api/superadmin/colleges/${encodeURIComponent(collegeId)}`, data);
  return res.data;
}

// 7. Assessments (Read-only)
export async function getAssessments(): Promise<AssessmentsResponse> {
  const res = await api.get<AssessmentsResponse>('/api/superadmin/assessments');
  return res.data;
}

// 8. System Config
export async function getSystemConfig(): Promise<SystemConfigResponse> {
  const res = await api.get<SystemConfigResponse>('/api/superadmin/system-config');
  return res.data;
}

export async function updateSystemConfig(
  data: SystemConfigUpdateRequest
): Promise<{ status: boolean; message: string; config: SystemConfig }> {
  const res = await api.put('/api/superadmin/system-config', data);
  return res.data;
}

// 9. Monitoring (GAP-025) — live operational feeds.
export interface MonitoringPageParams {
  status?: string;
  exam_type?: string;
  limit?: number;
  offset?: number;
}

export interface MonitoringTestsResponse {
  status: boolean;
  total: number;
  limit: number;
  offset: number;
  tests: any[];
}

export interface MonitoringSubmissionsResponse {
  status: boolean;
  total: number;
  limit: number;
  offset: number;
  submissions: any[];
}

export interface MonitoringAnalyticsResponse {
  status: boolean;
  total: number;
  limit: number;
  offset: number;
  reports: any[];
}

export interface MonitoringSchedulesResponse {
  status: boolean;
  total: number;
  limit: number;
  offset: number;
  schedules: any[];
}

export async function getMonitoringTests(
  params: MonitoringPageParams = {}
): Promise<MonitoringTestsResponse> {
  const res = await api.get<MonitoringTestsResponse>('/api/superadmin/tests', { params });
  return res.data;
}

export async function getMonitoringSubmissions(
  params: MonitoringPageParams = {}
): Promise<MonitoringSubmissionsResponse> {
  const res = await api.get<MonitoringSubmissionsResponse>('/api/superadmin/submissions', {
    params,
  });
  return res.data;
}

export async function getMonitoringAnalytics(
  params: MonitoringPageParams = {}
): Promise<MonitoringAnalyticsResponse> {
  const res = await api.get<MonitoringAnalyticsResponse>('/api/superadmin/analytics', {
    params,
  });
  return res.data;
}

export async function getMonitoringSchedules(
  params: MonitoringPageParams = {}
): Promise<MonitoringSchedulesResponse> {
  const res = await api.get<MonitoringSchedulesResponse>('/api/superadmin/schedules', {
    params,
  });
  return res.data;
}
