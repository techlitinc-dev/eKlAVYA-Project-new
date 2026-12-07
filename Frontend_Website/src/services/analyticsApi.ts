/**
 * Phase 10 — Analytics API Service
 *
 * Implements the 5 consumed real endpoints under /api/analytics:
 * 1. POST /api/analytics/generate
 * 2. GET /api/analytics/{analytics_id}
 * 3. GET /api/analytics/student/{student_id}
 * 4. GET /api/analytics/{analytics_id}/insights
 * 5. GET /api/analytics/{analytics_id}/weak-topics
 *
 * NOTE: The placeholder GET /api/analytics/test/{test_id} is intentionally omitted.
 */

import { API_BASE_URL, getActiveToken } from '../lib/api';
import {
  AnalyticsRequest,
  AnalyticsResponse,
  AnalyticsReport,
  AnalyticsInsights,
  PriorityTopic,
  decodeAnalyticsResponse,
  decodeAnalyticsReport,
  decodeStudentAnalyticsHistory,
  decodeAnalyticsInsights,
  decodeWeakTopicsList,
} from '../types/analytics';

export class AnalyticsApiError extends Error {
  public status: number;
  public code?: string;
  public details?: any;

  constructor(status: number, message: string, code?: string, details?: any) {
    super(message);
    this.name = 'AnalyticsApiError';
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

async function requestJson<T>(
  endpoint: string,
  options: RequestInit = {}
): Promise<{ status: number; data: T }> {
  const token = typeof window !== 'undefined' ? getActiveToken() : null;
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...((options.headers as Record<string, string>) || {}),
  };

  if (token && !headers.Authorization) {
    headers.Authorization = `Bearer ${token}`;
  }

  const url = endpoint.startsWith('http') ? endpoint : `${API_BASE_URL}${endpoint}`;
  const response = await fetch(url, {
    ...options,
    headers,
  });

  const status = response.status;
  const text = await response.text();

  let parsed: any = null;
  if (text && text.trim().length > 0) {
    try {
      parsed = JSON.parse(text);
    } catch {
      parsed = { message: text };
    }
  }

  if (!response.ok) {
    const errorEnvelope = parsed?.error || parsed;
    const message =
      errorEnvelope?.message ||
      parsed?.detail ||
      `Request failed with HTTP status ${status}`;
    const code = errorEnvelope?.code;
    const details = errorEnvelope?.details;

    throw new AnalyticsApiError(status, message, code, details);
  }

  return { status, data: parsed as T };
}

export const analyticsApi = {
  /**
   * 1. POST /api/analytics/generate
   * Child trigger with real test_id, student_id, and answers map.
   * Returns HTTP 202 with AnalyticsResponse (status="pending").
   */
  async generateAnalytics(request: AnalyticsRequest): Promise<AnalyticsResponse> {
    const res = await requestJson<any>('/api/analytics/generate', {
      method: 'POST',
      body: JSON.stringify({
        test_id: request.test_id,
        student_id: request.student_id,
        answers: request.answers,
        include_ai_insights: request.include_ai_insights ?? true,
        use_cache: request.use_cache ?? true,
      }),
    });

    return decodeAnalyticsResponse(res.data);
  },

  /**
   * 2. GET /api/analytics/{analytics_id}
   * Poll/fetch bare AnalyticsReport.
   * 200 = report ready.
   * 404 = report still pending / not found.
   */
  async getAnalyticsReport(analyticsId: string): Promise<AnalyticsReport> {
    if (!analyticsId || !analyticsId.trim()) {
      throw new AnalyticsApiError(400, 'analyticsId must not be empty');
    }
    const res = await requestJson<any>(`/api/analytics/${encodeURIComponent(analyticsId.trim())}`);
    return decodeAnalyticsReport(res.data);
  },

  /**
   * 3. GET /api/analytics/student/{student_id}?limit=10&offset=0
   * Student and Parent real report history list.
   */
  async getStudentAnalyticsHistory(
    studentId: string,
    limit: number = 10,
    offset: number = 0
  ): Promise<AnalyticsReport[]> {
    if (!studentId || !studentId.trim()) {
      throw new AnalyticsApiError(400, 'studentId must not be empty');
    }
    const safeLimit = Math.min(50, Math.max(1, limit));
    const safeOffset = Math.max(0, offset);

    const res = await requestJson<any>(
      `/api/analytics/student/${encodeURIComponent(studentId.trim())}?limit=${safeLimit}&offset=${safeOffset}`
    );

    return decodeStudentAnalyticsHistory(res.data);
  },

  /**
   * 4. GET /api/analytics/{analytics_id}/insights
   * Optional real insights.
   * Returns null if backend responds with 404 (indicating insights were not generated).
   */
  async getAnalyticsInsights(analyticsId: string): Promise<AnalyticsInsights | null> {
    if (!analyticsId || !analyticsId.trim()) {
      throw new AnalyticsApiError(400, 'analyticsId must not be empty');
    }
    try {
      const res = await requestJson<any>(`/api/analytics/${encodeURIComponent(analyticsId.trim())}/insights`);
      return decodeAnalyticsInsights(res.data);
    } catch (err: any) {
      if (err instanceof AnalyticsApiError && err.status === 404) {
        // text.md §1.5: 404 is treated as insights not generated for this report (null)
        return null;
      }
      throw err;
    }
  },

  /**
   * 5. GET /api/analytics/{analytics_id}/weak-topics
   * Actual HIGH-priority weak topics list.
   * Returns empty array if 404 or empty.
   */
  async getAnalyticsWeakTopics(analyticsId: string): Promise<PriorityTopic[]> {
    if (!analyticsId || !analyticsId.trim()) {
      throw new AnalyticsApiError(400, 'analyticsId must not be empty');
    }
    try {
      const res = await requestJson<any>(`/api/analytics/${encodeURIComponent(analyticsId.trim())}/weak-topics`);
      return decodeWeakTopicsList(res.data);
    } catch (err: any) {
      if (err instanceof AnalyticsApiError && err.status === 404) {
        return [];
      }
      throw err;
    }
  },
};
