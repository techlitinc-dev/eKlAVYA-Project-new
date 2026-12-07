/**
 * Phase 10 — Analytics Repository Layer
 *
 * Implements strict role separation:
 * - IAnalyticsRepository (Parent / General): strictly read-only methods.
 *   Contains ZERO mutation or trigger methods.
 * - IChildAnalyticsRepository: extends IAnalyticsRepository with triggerAnalysis().
 *   Reserved strictly for child role execution with real submitted answers.
 *
 * Local Storage Keys (Phase 10 text.md §8):
 * - submitted_answers_{test_id}: Phase 09 answers map retained until terminal state.
 * - last_analytics_{test_id}: Analytics ID for instant re-entry.
 * - cached_report_{analytics_id}: Offline / cached report data.
 */

import { analyticsApi, AnalyticsApiError } from './analyticsApi';
import {
  AnalyticsReport,
  AnalyticsInsights,
  PriorityTopic,
  AnalyticsResponse,
  decodeAnalyticsReport,
} from '../types/analytics';

// ---------------------------------------------------------------------------
// Local storage helpers
// ---------------------------------------------------------------------------

export const analyticsStorage = {
  getSubmittedAnswers(testId: string): Record<string, string> | null {
    if (typeof window === 'undefined') return null;
    try {
      const raw = localStorage.getItem(`submitted_answers_${testId}`);
      if (!raw) return null;
      const parsed = JSON.parse(raw);
      return parsed && typeof parsed === 'object' ? parsed : null;
    } catch {
      return null;
    }
  },

  saveSubmittedAnswers(testId: string, answers: Record<string, string>): void {
    if (typeof window === 'undefined') return;
    try {
      localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify(answers));
    } catch {
      // Ignore quota errors
    }
  },

  clearSubmittedAnswers(testId: string): void {
    if (typeof window === 'undefined') return;
    try {
      localStorage.removeItem(`submitted_answers_${testId}`);
    } catch {
      // Ignore
    }
  },

  getLastAnalyticsId(testId: string): string | null {
    if (typeof window === 'undefined') return null;
    return localStorage.getItem(`last_analytics_${testId}`);
  },

  setLastAnalyticsId(testId: string, analyticsId: string): void {
    if (typeof window === 'undefined') return;
    localStorage.setItem(`last_analytics_${testId}`, analyticsId);
  },

  getCachedReport(analyticsId: string): AnalyticsReport | null {
    if (typeof window === 'undefined') return null;
    try {
      const raw = localStorage.getItem(`cached_report_${analyticsId}`);
      if (!raw) return null;
      return decodeAnalyticsReport(JSON.parse(raw));
    } catch {
      return null;
    }
  },

  setCachedReport(analyticsId: string, report: AnalyticsReport): void {
    if (typeof window === 'undefined') return;
    try {
      localStorage.setItem(`cached_report_${analyticsId}`, JSON.stringify(report));
    } catch {
      // Ignore quota errors
    }
  },
};

// ---------------------------------------------------------------------------
// Repository Interfaces (Strict Role Separation)
// ---------------------------------------------------------------------------

/**
 * Read-only interface consumed by Parent viewers, history lists, and detail viewers.
 * Exposes ZERO trigger or mutation methods.
 */
export interface IAnalyticsRepository {
  getReport(analyticsId: string): Promise<AnalyticsReport>;
  getStudentHistory(studentId: string, limit?: number, offset?: number): Promise<AnalyticsReport[]>;
  getInsights(analyticsId: string): Promise<AnalyticsInsights | null>;
  getWeakTopics(analyticsId: string): Promise<PriorityTopic[]>;
}

/**
 * Child-specific interface extending IAnalyticsRepository with trigger capability.
 */
export interface IChildAnalyticsRepository extends IAnalyticsRepository {
  triggerAnalysis(params: {
    testId: string;
    studentId: string;
    answers?: Record<string, string>;
    includeAiInsights?: boolean;
    useCache?: boolean;
  }): Promise<AnalyticsResponse>;
}

// ---------------------------------------------------------------------------
// Implementation
// ---------------------------------------------------------------------------

export class AnalyticsRepositoryImpl implements IAnalyticsRepository {
  /**
   * Retrieves complete analytics report.
   * If network fails, falls back to locally cached report if available.
   */
  async getReport(analyticsId: string): Promise<AnalyticsReport> {
    try {
      const report = await analyticsApi.getAnalyticsReport(analyticsId);
      analyticsStorage.setCachedReport(analyticsId, report);
      return report;
    } catch (err: any) {
      const cached = analyticsStorage.getCachedReport(analyticsId);
      if (cached) {
        return cached;
      }
      throw err;
    }
  }

  /**
   * Retrieves paginated student analytics report history.
   */
  async getStudentHistory(
    studentId: string,
    limit: number = 10,
    offset: number = 0
  ): Promise<AnalyticsReport[]> {
    return analyticsApi.getStudentAnalyticsHistory(studentId, limit, offset);
  }

  /**
   * Retrieves qualitative AI insights for a report.
   * Gracefully returns null if report has no insights (HTTP 404).
   */
  async getInsights(analyticsId: string): Promise<AnalyticsInsights | null> {
    return analyticsApi.getAnalyticsInsights(analyticsId);
  }

  /**
   * Retrieves high-priority weak topics for a report.
   * Gracefully returns empty list if none exist or 404.
   */
  async getWeakTopics(analyticsId: string): Promise<PriorityTopic[]> {
    return analyticsApi.getAnalyticsWeakTopics(analyticsId);
  }
}

export class ChildAnalyticsRepositoryImpl
  extends AnalyticsRepositoryImpl
  implements IChildAnalyticsRepository
{
  /**
   * Triggers AI analytics generation for a submitted test.
   * Validates required parameters and uses real Phase 09 submitted answers.
   */
  async triggerAnalysis(params: {
    testId: string;
    studentId: string;
    answers?: Record<string, string>;
    includeAiInsights?: boolean;
    useCache?: boolean;
  }): Promise<AnalyticsResponse> {
    const { testId, studentId } = params;

    if (!testId || !testId.trim()) {
      throw new AnalyticsApiError(400, 'testId is required to trigger analytics generation');
    }
    if (!studentId || !studentId.trim()) {
      throw new AnalyticsApiError(400, 'studentId is required to trigger analytics generation');
    }

    // Resolve real answers from params or localStorage Phase 09 handoff
    const answers = params.answers || analyticsStorage.getSubmittedAnswers(testId) || {};

    const response = await analyticsApi.generateAnalytics({
      test_id: testId.trim(),
      student_id: studentId.trim(),
      answers,
      include_ai_insights: params.includeAiInsights ?? true,
      use_cache: params.useCache ?? true,
    });

    if (response.analytics_id) {
      analyticsStorage.setLastAnalyticsId(testId, response.analytics_id);
    }

    return response;
  }
}

// ---------------------------------------------------------------------------
// Singletons & Exports
// ---------------------------------------------------------------------------

/**
 * Parent analytics repository: strictly read-only.
 * Any attempt to trigger generation will be rejected at compile time and does not exist at runtime.
 */
export const parentAnalyticsRepository: IAnalyticsRepository = new AnalyticsRepositoryImpl();

/**
 * Child analytics repository: supports read operations + triggerAnalysis.
 */
export const childAnalyticsRepository: IChildAnalyticsRepository = new ChildAnalyticsRepositoryImpl();
