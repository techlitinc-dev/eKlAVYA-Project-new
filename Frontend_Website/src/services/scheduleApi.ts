/**
 * Phase 11 — Schedule API Service
 *
 * Implements real endpoints under /api/schedule:
 * 1. POST /api/schedule/generate (Parent token)
 * 2. GET  /api/schedule/student/{student_id}?status_filter=active
 * 3. GET  /api/schedule/{schedule_id}
 * 4. GET  /api/schedule/student/{student_id}/history?limit=10
 * 5. POST /api/schedule/{schedule_id}/regenerate
 * 6. PUT  /api/schedule/{schedule_id}
 * 7. POST /api/schedule/progress/update (Child token)
 * 8. GET  /api/schedule/progress/{schedule_id}
 * 9. GET  /api/schedule/progress/today?schedule_id=
 */

import { API_BASE_URL, getActiveToken } from '../lib/api';
import {
  Schedule,
  ScheduleRequest,
  ProgressUpdatePayload,
  ProgressSummary,
  TodayTaskItem,
  decodeSchedule,
  decodeScheduleList,
  decodeProgressSummary,
} from '../types/schedule';

export class ScheduleApiError extends Error {
  public status: number;
  public code?: string;
  public details?: any;

  constructor(status: number, message: string, code?: string, details?: any) {
    super(message);
    this.name = 'ScheduleApiError';
    this.status = status;
    this.code = code;
    this.details = details;
  }
}

async function requestScheduleJson<T>(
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
    const errorMsg =
      parsed?.error?.message ||
      parsed?.detail ||
      parsed?.message ||
      `Request failed with HTTP ${status}`;
    const errorCode = parsed?.error?.code || (status === 401 ? 'UNAUTHORIZED' : 'API_ERROR');
    throw new ScheduleApiError(status, errorMsg, errorCode, parsed?.error?.details || parsed);
  }

  return { status, data: parsed as T };
}

export const scheduleApi = {
  /**
   * Generates a new personalized study plan synchronously from real assessment.
   * Requires parent JWT.
   */
  async generateSchedule(req: ScheduleRequest): Promise<Schedule> {
    const res = await requestScheduleJson<any>('/api/schedule/generate', {
      method: 'POST',
      body: JSON.stringify(req),
    });
    const schedule = decodeSchedule(res.data);
    if (!schedule) {
      throw new ScheduleApiError(500, 'Server returned malformed schedule response');
    }
    // Cache under last_schedule_$studentId for offline/re-entry resilience
    if (typeof window !== 'undefined') {
      try {
        localStorage.setItem(`last_schedule_${req.student_id}`, JSON.stringify(schedule));
      } catch (_) {}
    }
    return schedule;
  },

  /**
   * Fetches active schedule for a student. Returns null when no schedule exists.
   */
  async getActiveSchedule(studentId: string): Promise<Schedule | null> {
    try {
      const res = await requestScheduleJson<any>(
        `/api/schedule/student/${encodeURIComponent(studentId)}?status_filter=active`
      );
      if (res.data === null) {
        return null;
      }
      const decoded = decodeSchedule(res.data);
      if (decoded && typeof window !== 'undefined') {
        try {
          localStorage.setItem(`last_schedule_${studentId}`, JSON.stringify(decoded));
        } catch (_) {}
      }
      return decoded;
    } catch (err: any) {
      if (err instanceof ScheduleApiError && (err.status === 404 || err.status === 403)) {
        // Schedule is gone or belongs to another family — drop any stale copy
        // instead of resurrecting it (a wiped backend makes old ids 404).
        if (typeof window !== 'undefined') {
          try {
            localStorage.removeItem(`last_schedule_${studentId}`);
          } catch (_) {}
        }
        return null;
      }
      // Only fall back to the cached copy when the server was unreachable —
      // an HTTP error status means the server answered, so stale cache lies.
      if (!(err instanceof ScheduleApiError) && typeof window !== 'undefined') {
        const cached = localStorage.getItem(`last_schedule_${studentId}`);
        if (cached) {
          try {
            return decodeSchedule(JSON.parse(cached));
          } catch (_) {}
        }
      }
      throw err;
    }
  },

  /**
   * Retrieves specific schedule by ID.
   */
  async getScheduleById(scheduleId: string): Promise<Schedule> {
    const res = await requestScheduleJson<any>(`/api/schedule/${encodeURIComponent(scheduleId)}`);
    const decoded = decodeSchedule(res.data);
    if (!decoded) {
      throw new ScheduleApiError(404, `Schedule not found: ${scheduleId}`);
    }
    return decoded;
  },

  /**
   * Retrieves schedule history for student.
   */
  async getScheduleHistory(studentId: string, limit: number = 10): Promise<Schedule[]> {
    const res = await requestScheduleJson<any>(
      `/api/schedule/student/${encodeURIComponent(studentId)}/history?limit=${limit}`
    );
    return decodeScheduleList(res.data);
  },

  /**
   * Regenerates remaining schedule from current_day onward.
   */
  async regenerateSchedule(scheduleId: string, currentDay: number): Promise<Schedule> {
    const res = await requestScheduleJson<any>(
      `/api/schedule/${encodeURIComponent(scheduleId)}/regenerate`,
      {
        method: 'POST',
        body: JSON.stringify({ current_day: currentDay }),
      }
    );
    const decoded = decodeSchedule(res.data);
    if (!decoded) {
      throw new ScheduleApiError(500, 'Server returned malformed regenerated schedule response');
    }
    return decoded;
  },

  /**
   * Updates schedule fields (e.g. status: active|completed|abandoned, daily_study_hours: 2-8).
   */
  async updateSchedule(scheduleId: string, updates: Record<string, any>): Promise<Schedule> {
    const res = await requestScheduleJson<any>(
      `/api/schedule/${encodeURIComponent(scheduleId)}`,
      {
        method: 'PUT',
        body: JSON.stringify({ updates }),
      }
    );
    const decoded = decodeSchedule(res.data);
    if (!decoded) {
      throw new ScheduleApiError(500, 'Server returned malformed updated schedule response');
    }
    return decoded;
  },

  /**
   * Updates daily progress for child. Requires child JWT.
   */
  async updateProgress(payload: ProgressUpdatePayload): Promise<any> {
    const res = await requestScheduleJson<any>('/api/schedule/progress/update', {
      method: 'POST',
      body: JSON.stringify(payload),
    });
    return res.data;
  },

  /**
   * Gets overall progress summary for schedule.
   */
  async getProgressSummary(scheduleId: string): Promise<ProgressSummary> {
    const res = await requestScheduleJson<any>(
      `/api/schedule/progress/${encodeURIComponent(scheduleId)}`
    );
    return decodeProgressSummary(res.data, scheduleId);
  },

  /**
   * Gets today's tasks enrichment. Non-blocking (handles failure gracefully).
   */
  async getTodayTasks(scheduleId: string): Promise<TodayTaskItem[]> {
    try {
      const res = await requestScheduleJson<any[]>(
        `/api/schedule/progress/today?schedule_id=${encodeURIComponent(scheduleId)}`
      );
      if (Array.isArray(res.data)) {
        return res.data.map((item) => ({
          topic: String(item.topic || ''),
          subject: String(item.subject || ''),
          estimated_hours: Number(item.estimated_hours) || 1.0,
          subtopics: Array.isArray(item.subtopics) ? item.subtopics.map(String) : [],
          resources: Array.isArray(item.resources) ? item.resources.map(String) : [],
          goals: Array.isArray(item.goals) ? item.goals.map(String) : [],
          priority: String(item.priority || 'medium'),
          difficulty: item.difficulty ? String(item.difficulty) : undefined,
        }));
      }
      return [];
    } catch {
      // Non-blocking enrichment: return empty array on 404/500 without crashing
      return [];
    }
  },
};
