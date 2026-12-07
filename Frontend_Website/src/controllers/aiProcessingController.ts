/**
 * Phase 10.2 — AI Analytics Processing Controller
 *
 * Implements the official state machine:
 * IDLE -> TRIGGERING -> POLLING -> COMPLETED / FAILED / FAILED_RETRYABLE
 *
 * Polling Schedule (text.md §3):
 * 1s, 3s, 6s, 12s, 24s, capped at 30s.
 * 5-minute overall timeout from trigger return.
 * 404 is treated as pending.
 * 500 / network error is counted and polled, or mapped to FAILED_RETRYABLE.
 * 400 / 403 maps to terminal FAILED.
 */

import {
  childAnalyticsRepository,
  analyticsStorage,
  IChildAnalyticsRepository,
} from '../services/analyticsRepository';
import { AnalyticsReport } from '../types/analytics';
import { AnalyticsApiError } from '../services/analyticsApi';

export type AiProcessingStatus =
  | 'IDLE'
  | 'TRIGGERING'
  | 'POLLING'
  | 'COMPLETED'
  | 'FAILED'
  | 'FAILED_RETRYABLE';

export interface AiProcessingState {
  status: AiProcessingStatus;
  testId: string;
  studentId: string;
  analyticsId: string | null;
  report: AnalyticsReport | null;
  errorMessage: string | null;
  elapsedSeconds: number;
  pollAttempt: number;
}

export interface AiProcessingControllerOptions {
  childRepo?: IChildAnalyticsRepository;
  storage?: typeof analyticsStorage;
  pollIntervals?: number[];
  overallTimeoutMs?: number;
  delayFn?: (ms: number) => Promise<void>;
  onStateChange?: (state: AiProcessingState) => void;
  onComplete?: (report: AnalyticsReport) => void;
}

export class AiProcessingController {
  private _state: AiProcessingState;
  private readonly _childRepo: IChildAnalyticsRepository;
  private readonly _storage: typeof analyticsStorage;
  private readonly _pollIntervals: number[];
  private readonly _overallTimeoutMs: number;
  private readonly _delayFn: (ms: number) => Promise<void>;
  private readonly _listeners = new Set<(state: AiProcessingState) => void>();
  private readonly _onComplete?: (report: AnalyticsReport) => void;

  private _elapsedTimer: any = null;
  private _isCancelled = false;

  constructor(options: AiProcessingControllerOptions = {}) {
    this._childRepo = options.childRepo || childAnalyticsRepository;
    this._storage = options.storage || analyticsStorage;
    this._pollIntervals = options.pollIntervals || [1, 3, 6, 12, 24, 30];
    this._overallTimeoutMs = options.overallTimeoutMs ?? 5 * 60 * 1000; // 5 minutes
    this._delayFn = options.delayFn || ((ms: number) => new Promise((resolve) => setTimeout(resolve, ms)));
    this._onComplete = options.onComplete;

    if (options.onStateChange) {
      this._listeners.add(options.onStateChange);
    }

    this._state = {
      status: 'IDLE',
      testId: '',
      studentId: '',
      analyticsId: null,
      report: null,
      errorMessage: null,
      elapsedSeconds: 0,
      pollAttempt: 0,
    };
  }

  public getState(): AiProcessingState {
    return this._state;
  }

  public subscribe(listener: (state: AiProcessingState) => void): () => void {
    this._listeners.add(listener);
    return () => {
      this._listeners.delete(listener);
    };
  }

  private _setState(updates: Partial<AiProcessingState>): void {
    this._state = { ...this._state, ...updates };
    this._listeners.forEach((listener) => {
      try {
        listener(this._state);
      } catch (e) {
        console.error('Error in AiProcessingController state listener:', e);
      }
    });
  }

  private _startElapsedTimer(): void {
    this._stopElapsedTimer();
    this._elapsedTimer = setInterval(() => {
      if (this._isCancelled) return;
      this._setState({ elapsedSeconds: this._state.elapsedSeconds + 1 });
    }, 1000);
  }

  private _stopElapsedTimer(): void {
    if (this._elapsedTimer) {
      clearInterval(this._elapsedTimer);
      this._elapsedTimer = null;
    }
  }

  /**
   * Main entry point: Start AI processing workflow for a test.
   */
  public async startProcessing(params: { testId: string; studentId: string }): Promise<void> {
    const { testId, studentId } = params;
    this._isCancelled = false;
    this._stopElapsedTimer();

    // 1. Validation
    if (!testId || !testId.trim()) {
      this._setState({
        status: 'FAILED',
        testId: '',
        studentId: studentId || '',
        errorMessage: 'Test ID is missing from route parameters.',
      });
      return;
    }

    if (!studentId || !studentId.trim()) {
      this._setState({
        status: 'FAILED',
        testId: testId.trim(),
        studentId: '',
        errorMessage: 'Student session not found. Please log in as a student.',
      });
      return;
    }

    const cleanTestId = testId.trim();
    const cleanStudentId = studentId.trim();

    // 2. Check if a report was already cached locally for this test
    const cachedAnalyticsId = this._storage.getLastAnalyticsId(cleanTestId);
    if (cachedAnalyticsId) {
      const cachedReport = this._storage.getCachedReport(cachedAnalyticsId);
      if (cachedReport && cachedReport.overview) {
        this._setState({
          status: 'COMPLETED',
          testId: cleanTestId,
          studentId: cleanStudentId,
          analyticsId: cachedAnalyticsId,
          report: cachedReport,
          errorMessage: null,
        });
        if (this._onComplete) {
          this._onComplete(cachedReport);
        }
        return;
      }
    }

    // 3. Retrieve submitted answers map from Phase 09 handoff
    const submittedAnswers = this._storage.getSubmittedAnswers(cleanTestId);

    // If we have an existing analytics_id, we can poll directly even without answers in localStorage
    if (cachedAnalyticsId && (!submittedAnswers || Object.keys(submittedAnswers).length === 0)) {
      this._setState({
        status: 'POLLING',
        testId: cleanTestId,
        studentId: cleanStudentId,
        analyticsId: cachedAnalyticsId,
        errorMessage: null,
        elapsedSeconds: 0,
        pollAttempt: 0,
      });
      this._startElapsedTimer();
      await this._startPolling(cachedAnalyticsId);
      return;
    }

    // If no answers exist and no existing analyticsId -> error
    if (!submittedAnswers || Object.keys(submittedAnswers).length === 0) {
      this._setState({
        status: 'FAILED',
        testId: cleanTestId,
        studentId: cleanStudentId,
        errorMessage:
          'No submitted test answers found for this test session. Please ensure your diagnostic test was submitted.',
      });
      return;
    }

    // 4. Transition to TRIGGERING
    this._setState({
      status: 'TRIGGERING',
      testId: cleanTestId,
      studentId: cleanStudentId,
      analyticsId: null,
      report: null,
      errorMessage: null,
      elapsedSeconds: 0,
      pollAttempt: 0,
    });
    this._startElapsedTimer();

    // 5. Trigger analytics generation via child repository
    try {
      const triggerResponse = await this._childRepo.triggerAnalysis({
        testId: cleanTestId,
        studentId: cleanStudentId,
        answers: submittedAnswers,
        includeAiInsights: true,
        useCache: true,
      });

      if (this._isCancelled) return;

      const realAnalyticsId = triggerResponse.analytics_id;
      if (!realAnalyticsId) {
        throw new Error('Server returned 202 response without analytics_id');
      }

      this._setState({
        status: 'POLLING',
        analyticsId: realAnalyticsId,
      });

      // 6. Begin Polling Loop
      await this._startPolling(realAnalyticsId);
    } catch (err: any) {
      if (this._isCancelled) return;
      this._stopElapsedTimer();

      const statusCode = err?.status || (err instanceof AnalyticsApiError ? err.status : null);
      const message = err?.message || 'Failed to trigger analytics generation.';

      if (statusCode === 400 || statusCode === 403) {
        this._setState({
          status: 'FAILED',
          errorMessage: message,
        });
      } else {
        // HTTP 500, Gap #4, network error -> FAILED_RETRYABLE
        this._setState({
          status: 'FAILED_RETRYABLE',
          errorMessage: message,
        });
      }
    }
  }

  /**
   * Polling loop with documented backoff schedule (text.md §3).
   * 1s, 3s, 6s, 12s, 24s, capped at 30s.
   * Overall timeout: 5 minutes.
   */
  private async _startPolling(analyticsId: string): Promise<void> {
    const startTime = Date.now();
    let intervalIndex = 0;
    let attempt = 0;

    while (!this._isCancelled) {
      const elapsedMs = Date.now() - startTime;
      if (elapsedMs >= this._overallTimeoutMs) {
        this._stopElapsedTimer();
        this._setState({
          status: 'FAILED_RETRYABLE',
          errorMessage: 'Analysis is taking too long — check your connection and retry.',
        });
        return;
      }

      const secondsToWait =
        intervalIndex < this._pollIntervals.length
          ? this._pollIntervals[intervalIndex]
          : this._pollIntervals[this._pollIntervals.length - 1];
      intervalIndex++;

      await this._delayFn(secondsToWait * 1000);
      if (this._isCancelled) return;

      attempt++;
      this._setState({ pollAttempt: attempt });

      try {
        const report = await this._childRepo.getReport(analyticsId);
        if (this._isCancelled) return;

        // Terminal success: clear submitted answers per Phase 10 text.md §5 & §8
        this._stopElapsedTimer();
        this._storage.clearSubmittedAnswers(this._state.testId);

        this._setState({
          status: 'COMPLETED',
          report,
          errorMessage: null,
        });

        if (this._onComplete) {
          this._onComplete(report);
        }
        return;
      } catch (err: any) {
        if (this._isCancelled) return;

        const statusCode = err?.status || (err instanceof AnalyticsApiError ? err.status : null);

        if (statusCode === 404 || err?.code === 'NOT_FOUND') {
          // 404 means report is not ready yet in Firestore — continue polling!
          continue;
        }

        if (statusCode === 400 || statusCode === 403) {
          // Unrecoverable client error
          this._stopElapsedTimer();
          this._setState({
            status: 'FAILED',
            errorMessage: err?.message || 'Access denied or invalid request.',
          });
          return;
        }

        // Malformed report error (JSON received was invalid/corrupted)
        if (err?.message && err.message.includes('Invalid analytics report')) {
          this._stopElapsedTimer();
          this._setState({
            status: 'FAILED_RETRYABLE',
            errorMessage: `Received malformed report: ${err.message}`,
          });
          return;
        }

        // 5xx / Network transport error: count attempt and continue polling until overall timeout
        continue;
      }
    }
  }

  /**
   * Retry the analysis from the current state.
   */
  public async retry(): Promise<void> {
    const { analyticsId, testId, studentId } = this._state;
    this._isCancelled = false;

    if (analyticsId) {
      this._setState({
        status: 'POLLING',
        errorMessage: null,
      });
      this._startElapsedTimer();
      await this._startPolling(analyticsId);
    } else if (testId && studentId) {
      await this.startProcessing({ testId, studentId });
    }
  }

  /**
   * Cancel the processing loop without blocking UI navigation.
   */
  public cancel(): void {
    this._isCancelled = true;
    this._stopElapsedTimer();
  }
}
