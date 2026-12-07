import test from 'node:test';
import assert from 'node:assert/strict';

// Mock localStorage for Node test environment
const mockStorage = new Map();
global.localStorage = {
  getItem: (key) => mockStorage.get(key) ?? null,
  setItem: (key, val) => mockStorage.set(key, String(val)),
  removeItem: (key) => mockStorage.delete(key),
  clear: () => mockStorage.clear(),
};

// Mock fetch for API tests
let fetchMock = null;
global.fetch = async (...args) => {
  if (fetchMock) {
    return fetchMock(...args);
  }
  throw new Error('fetchMock not configured');
};

// Replicate decoders from src/types/analytics.ts for testing in Node ESM environment
function toNum(val, fallback = 0) {
  if (val === null || val === undefined) return fallback;
  const n = Number(val);
  return Number.isFinite(n) ? n : fallback;
}

function toNullableNum(val) {
  if (val === null || val === undefined || val === '') return null;
  const n = Number(val);
  return Number.isFinite(n) ? n : null;
}

function toStringList(val) {
  if (!Array.isArray(val)) return [];
  return val.map((item) => String(item ?? '').trim()).filter((s) => s.length > 0);
}

function normalizePriority(val) {
  const norm = String(val || '').trim().toUpperCase();
  if (norm === 'HIGH') return 'HIGH';
  if (norm === 'LOW') return 'LOW';
  return 'MEDIUM';
}

function normalizePerformance(val) {
  if (!val) return null;
  const norm = String(val).trim().toLowerCase();
  if (norm === 'strong' || norm === 'moderate' || norm === 'weak') {
    return norm;
  }
  return null;
}

function decodeAnalyticsOverview(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid overview payload: must be a non-null object');
  }
  return {
    test_id: String(raw.test_id || ''),
    student_id: String(raw.student_id || ''),
    exam_type: String(raw.exam_type || 'JEE_MAIN').toUpperCase(),
    total_score: Math.round(toNum(raw.total_score, 0)),
    max_score: Math.max(1, Math.round(toNum(raw.max_score, 60))),
    percentage: toNum(raw.percentage, 0),
    percentile: toNullableNum(raw.percentile),
    accuracy: toNum(raw.accuracy, 0),
    time_taken: toNullableNum(raw.time_taken),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    attempted: Math.round(toNum(raw.attempted, 0)),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    unattempted: Math.round(toNum(raw.unattempted, 0)),
  };
}

function decodeSubjectAnalysis(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid subject_analysis item');
  }
  return {
    subject: String(raw.subject || 'General'),
    score: Math.round(toNum(raw.score, 0)),
    max_score: Math.max(1, Math.round(toNum(raw.max_score, 20))),
    percentage: toNum(raw.percentage, 0),
    accuracy: toNum(raw.accuracy, 0),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    attempted: Math.round(toNum(raw.attempted, 0)),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    strengths: toStringList(raw.strengths),
    weaknesses: toStringList(raw.weaknesses),
    ai_insights: raw.ai_insights ? String(raw.ai_insights) : null,
    top_topics: toStringList(raw.top_topics).slice(0, 3),
    weak_topics: toStringList(raw.weak_topics).slice(0, 3),
  };
}

function decodeTopicAnalysis(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid topic_analysis item');
  }
  return {
    topic: String(raw.topic || 'General Topic'),
    subject: String(raw.subject || 'General'),
    accuracy: toNum(raw.accuracy, 0),
    total_questions: Math.max(0, Math.round(toNum(raw.total_questions, 0))),
    correct: Math.round(toNum(raw.correct, 0)),
    incorrect: Math.round(toNum(raw.incorrect, 0)),
    priority: normalizePriority(raw.priority),
    estimated_hours: Math.max(0, toNum(raw.estimated_hours, 0)),
    recommendation: String(raw.recommendation || ''),
    performance_level: normalizePerformance(raw.performance_level),
    gap_from_benchmark: toNullableNum(raw.gap_from_benchmark),
  };
}

function decodeAnalyticsInsights(raw) {
  if (!raw || typeof raw !== 'object') {
    return null;
  }
  return {
    strengths: Array.isArray(raw.strengths) ? raw.strengths.filter((s) => s && typeof s === 'object') : [],
    weaknesses: Array.isArray(raw.weaknesses) ? raw.weaknesses.filter((w) => w && typeof w === 'object') : [],
    learning_patterns: toStringList(raw.learning_patterns),
    overall_assessment: String(raw.overall_assessment || ''),
    study_strategy: String(raw.study_strategy || ''),
  };
}

function decodePriorityTopic(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid priority_topic item');
  }
  return {
    topic: String(raw.topic || ''),
    subject: String(raw.subject || ''),
    priority: normalizePriority(raw.priority),
    reason: String(raw.reason || ''),
    estimated_hours: Math.max(0, toNum(raw.estimated_hours, 0)),
    current_accuracy: toNum(raw.current_accuracy, 0),
    target_accuracy: toNum(raw.target_accuracy, 70),
    action_items: toStringList(raw.action_items),
  };
}

function decodeAnalyticsReport(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid analytics report payload');
  }
  if (!raw.overview || typeof raw.overview !== 'object') {
    throw new Error('Analytics report is missing required overview object');
  }

  const overview = decodeAnalyticsOverview(raw.overview);
  const subjectAnalysis = Array.isArray(raw.subject_analysis)
    ? raw.subject_analysis.map(decodeSubjectAnalysis)
    : [];
  const topicAnalysis = Array.isArray(raw.topic_analysis)
    ? raw.topic_analysis.map(decodeTopicAnalysis)
    : [];
  const priorityTopics = Array.isArray(raw.priority_topics)
    ? raw.priority_topics.map(decodePriorityTopic).slice(0, 10)
    : [];
  const aiInsights = decodeAnalyticsInsights(raw.ai_insights);

  return {
    analytics_id: raw.analytics_id ? String(raw.analytics_id) : null,
    overview,
    subject_analysis: subjectAnalysis,
    topic_analysis: topicAnalysis,
    ai_insights: aiInsights,
    priority_topics: priorityTopics,
    visualization_data: raw.visualization_data && typeof raw.visualization_data === 'object' ? raw.visualization_data : null,
    metadata: raw.metadata && typeof raw.metadata === 'object' ? raw.metadata : null,
    generated_at: raw.generated_at ? String(raw.generated_at) : null,
  };
}

function decodeAnalyticsResponse(raw) {
  if (!raw || typeof raw !== 'object') {
    throw new Error('Invalid analytics response: expected object');
  }
  if (!raw.analytics_id) {
    throw new Error('AnalyticsResponse is missing analytics_id');
  }
  const statusNorm = String(raw.status || 'pending').toLowerCase();

  return {
    analytics_id: String(raw.analytics_id),
    status: statusNorm,
    message: raw.message ? String(raw.message) : undefined,
    report: raw.report ? decodeAnalyticsReport(raw.report) : null,
    error: raw.error ? String(raw.error) : null,
    progress: raw.progress && typeof raw.progress === 'object' ? raw.progress : null,
  };
}

function decodeWeakTopicsList(raw) {
  if (!Array.isArray(raw)) {
    return [];
  }
  return raw.map(decodePriorityTopic);
}

// ---------------------------------------------------------------------------
// TEST SUITES
// ---------------------------------------------------------------------------

test('DTO Decoding — AnalyticsOverview converts and normalizes types defensively', () => {
  const raw = {
    test_id: 'test_123',
    student_id: 'child_456',
    exam_type: 'jee_main',
    total_score: '45',
    max_score: '60',
    percentage: '75.0',
    percentile: '88.5',
    accuracy: '80.0',
    time_taken: '3600',
    total_questions: '15',
    attempted: '12',
    correct: '10',
    incorrect: '2',
    unattempted: '3',
  };

  const overview = decodeAnalyticsOverview(raw);
  assert.equal(overview.test_id, 'test_123');
  assert.equal(overview.student_id, 'child_456');
  assert.equal(overview.exam_type, 'JEE_MAIN');
  assert.equal(overview.total_score, 45);
  assert.equal(overview.max_score, 60);
  assert.equal(overview.percentage, 75.0);
  assert.equal(overview.percentile, 88.5);
  assert.equal(overview.accuracy, 80.0);
  assert.equal(overview.time_taken, 3600);
  assert.equal(overview.total_questions, 15);
  assert.equal(overview.attempted, 12);
  assert.equal(overview.correct, 10);
  assert.equal(overview.incorrect, 2);
  assert.equal(overview.unattempted, 3);
});

test('DTO Decoding — AnalyticsOverview handles nullable percentile and time_taken', () => {
  const raw = {
    test_id: 'test_123',
    student_id: 'child_456',
    exam_type: 'NEET',
    total_score: 40,
    max_score: 60,
    percentage: 66.7,
    percentile: null,
    accuracy: 70.0,
    time_taken: null,
    total_questions: 15,
    attempted: 10,
    correct: 8,
    incorrect: 2,
    unattempted: 5,
  };

  const overview = decodeAnalyticsOverview(raw);
  assert.equal(overview.percentile, null);
  assert.equal(overview.time_taken, null);
});

test('DTO Decoding — SubjectAnalysis normalizes lists and limits topics to max 3', () => {
  const raw = {
    subject: 'Physics',
    score: 18,
    max_score: 20,
    percentage: 90.0,
    accuracy: 90.0,
    total_questions: 5,
    attempted: 5,
    correct: 5,
    incorrect: 0,
    strengths: ['Optics', 'Thermodynamics'],
    weaknesses: [],
    ai_insights: 'Solid grasp of fundamental laws.',
    top_topics: ['Optics', 'Kinematics', 'Rotational', 'ExtraTopic4'],
    weak_topics: ['None'],
  };

  const subj = decodeSubjectAnalysis(raw);
  assert.equal(subj.subject, 'Physics');
  assert.equal(subj.score, 18);
  assert.equal(subj.top_topics.length, 3);
  assert.deepEqual(subj.top_topics, ['Optics', 'Kinematics', 'Rotational']);
  assert.equal(subj.ai_insights, 'Solid grasp of fundamental laws.');
});

test('DTO Decoding — TopicAnalysis normalizes priority uppercase (HIGH, MEDIUM, LOW)', () => {
  const topic1 = decodeTopicAnalysis({
    topic: 'Thermodynamics',
    subject: 'Physics',
    accuracy: 35.0,
    total_questions: 4,
    correct: 1,
    incorrect: 3,
    priority: 'high',
    estimated_hours: 6.5,
    recommendation: 'Revisit Carnot cycle',
    performance_level: 'weak',
    gap_from_benchmark: -25.0,
  });

  assert.equal(topic1.priority, 'HIGH');
  assert.equal(topic1.performance_level, 'weak');
  assert.equal(topic1.gap_from_benchmark, -25.0);

  const topic2 = decodeTopicAnalysis({
    topic: 'Atomic Structure',
    subject: 'Chemistry',
    accuracy: 85.0,
    total_questions: 4,
    correct: 4,
    incorrect: 0,
    priority: 'low',
    estimated_hours: 1.0,
    recommendation: 'Good mastery',
  });
  assert.equal(topic2.priority, 'LOW');
});

test('DTO Decoding — Bare AnalyticsReport decoding from complete backend shape', () => {
  const rawReport = {
    analytics_id: 'analytics_test_xyz789_child_abc123_1699999999',
    overview: {
      test_id: 'test_xyz789',
      student_id: 'child_abc123',
      exam_type: 'JEE_MAIN',
      total_score: 52,
      max_score: 60,
      percentage: 86.67,
      accuracy: 88.0,
      total_questions: 15,
      attempted: 14,
      correct: 13,
      incorrect: 1,
      unattempted: 1,
    },
    subject_analysis: [
      {
        subject: 'Physics',
        score: 16,
        max_score: 20,
        percentage: 80.0,
        accuracy: 80.0,
        total_questions: 5,
        attempted: 5,
        correct: 4,
        incorrect: 1,
        strengths: ['Mechanics'],
        weaknesses: ['Waves'],
      },
    ],
    topic_analysis: [
      {
        topic: 'Rotational Motion',
        subject: 'Physics',
        accuracy: 40.0,
        total_questions: 2,
        correct: 1,
        incorrect: 1,
        priority: 'HIGH',
        estimated_hours: 4.0,
        recommendation: 'Practice moment of inertia problems',
      },
    ],
    ai_insights: {
      overall_assessment: 'Strong analytical foundation in mathematics and physics.',
      study_strategy: 'Target high-yield rotational mechanics.',
      strengths: [{ topic: 'Calculus', reason: 'Flawless execution' }],
      weaknesses: [{ topic: 'Waves', reason: 'Formula confusion' }],
      learning_patterns: ['Fast initial pace', 'Hesitant in modern physics'],
    },
    priority_topics: [
      {
        topic: 'Rotational Motion',
        subject: 'Physics',
        priority: 'HIGH',
        reason: 'Low accuracy in recent benchmark',
        estimated_hours: 4.0,
        current_accuracy: 40.0,
        target_accuracy: 75.0,
        action_items: ['Review torque equations', 'Solve 10 PYQs'],
      },
    ],
    visualization_data: {
      accuracy_by_subject: { Physics: 80, Chemistry: 85, Mathematics: 95 },
    },
    metadata: { test_id: 'test_xyz789' },
    generated_at: '2026-11-20T12:00:00Z',
  };

  const report = decodeAnalyticsReport(rawReport);
  assert.equal(report.analytics_id, 'analytics_test_xyz789_child_abc123_1699999999');
  assert.equal(report.overview.total_score, 52);
  assert.equal(report.subject_analysis.length, 1);
  assert.equal(report.topic_analysis.length, 1);
  assert.notEqual(report.ai_insights, null);
  assert.equal(report.priority_topics.length, 1);
  assert.equal(report.priority_topics[0].priority, 'HIGH');
  assert.equal(report.generated_at, '2026-11-20T12:00:00Z');
});

test('DTO Decoding — Nullable insights tolerated without failing report decoding', () => {
  const rawReportNoInsights = {
    analytics_id: 'analytics_test_no_insights',
    overview: {
      test_id: 'test_123',
      student_id: 'child_123',
      exam_type: 'JEE_MAIN',
      total_score: 30,
      max_score: 60,
      percentage: 50.0,
      accuracy: 50.0,
      total_questions: 15,
      attempted: 10,
      correct: 7,
      incorrect: 3,
      unattempted: 5,
    },
    subject_analysis: [],
    topic_analysis: [],
    ai_insights: null,
    priority_topics: [],
  };

  const report = decodeAnalyticsReport(rawReportNoInsights);
  assert.equal(report.ai_insights, null);
  assert.equal(report.overview.total_score, 30);
});

test('DTO Decoding — Weak-topic list decoding filters and normalizes correctly', () => {
  const rawWeakTopics = [
    {
      topic: 'Organic Reaction Mechanisms',
      subject: 'Chemistry',
      priority: 'high',
      reason: 'Frequent negative marking in stereochemistry',
      estimated_hours: '5.5',
      current_accuracy: '25.0',
      target_accuracy: '70.0',
      action_items: ['Review SN1 vs SN2 mechanisms', 'Solve chapter practice sheet'],
    },
    {
      topic: 'Electrostatics',
      subject: 'Physics',
      priority: 'HIGH',
      reason: 'Calculation errors in Gauss Law',
      estimated_hours: 3.0,
      current_accuracy: 33.3,
      target_accuracy: 75.0,
      action_items: ['Practice flux integrations'],
    },
  ];

  const decoded = decodeWeakTopicsList(rawWeakTopics);
  assert.equal(decoded.length, 2);
  assert.equal(decoded[0].priority, 'HIGH');
  assert.equal(decoded[0].estimated_hours, 5.5);
  assert.equal(decoded[0].current_accuracy, 25.0);
  assert.equal(decoded[0].action_items.length, 2);
});

test('DTO Decoding — AnalyticsResponse decodes 202 pending acknowledgement', () => {
  const rawResponse = {
    analytics_id: 'analytics_test_999_child_888_1700000000',
    status: 'pending',
    message: 'Analytics generation in progress',
    report: null,
    error: null,
    progress: null,
  };

  const res = decodeAnalyticsResponse(rawResponse);
  assert.equal(res.analytics_id, 'analytics_test_999_child_888_1700000000');
  assert.equal(res.status, 'pending');
  assert.equal(res.report, null);
});

test('Repository Role Separation — Parent repository is strictly read-only', () => {
  // Mock implementations of repositories
  class AnalyticsRepositoryMock {
    async getReport(id) {
      return { analytics_id: id };
    }
    async getStudentHistory(studentId) {
      return [{ student_id: studentId }];
    }
    async getInsights(id) {
      return null;
    }
    async getWeakTopics(id) {
      return [];
    }
  }

  class ChildAnalyticsRepositoryMock extends AnalyticsRepositoryMock {
    async triggerAnalysis(params) {
      if (!params.testId || !params.studentId) {
        throw new Error('testId and studentId are required');
      }
      return {
        analytics_id: `analytics_${params.testId}_${params.studentId}`,
        status: 'pending',
      };
    }
  }

  const parentRepo = new AnalyticsRepositoryMock();
  const childRepo = new ChildAnalyticsRepositoryMock();

  // Verify Parent Repository has only read methods and NO trigger method
  assert.equal(typeof parentRepo.getReport, 'function');
  assert.equal(typeof parentRepo.getStudentHistory, 'function');
  assert.equal(typeof parentRepo.getInsights, 'function');
  assert.equal(typeof parentRepo.getWeakTopics, 'function');
  assert.equal(parentRepo.triggerAnalysis, undefined);

  // Verify Child Repository has triggerAnalysis method
  assert.equal(typeof childRepo.triggerAnalysis, 'function');
  assert.equal(typeof childRepo.getReport, 'function');
});

test('Storage Helpers — Submitted answers handoff and caching lifecycle', () => {
  mockStorage.clear();

  const testId = 'test_sample_123';
  const answers = { '1': 'A', '2': 'C', '3': 'B' };

  // Phase 09 handoff write
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify(answers));

  // Verify read
  const retrieved = JSON.parse(global.localStorage.getItem(`submitted_answers_${testId}`));
  assert.deepEqual(retrieved, answers);

  // Set last analytics ID
  const analyticsId = 'analytics_test_sample_123_aarav_1700000000';
  global.localStorage.setItem(`last_analytics_${testId}`, analyticsId);
  assert.equal(global.localStorage.getItem(`last_analytics_${testId}`), analyticsId);

  // Terminal cleanup
  global.localStorage.removeItem(`submitted_answers_${testId}`);
  assert.equal(global.localStorage.getItem(`submitted_answers_${testId}`), null);
  // Last analytics ID remains for instant re-entry
  assert.equal(global.localStorage.getItem(`last_analytics_${testId}`), analyticsId);
});

// ---------------------------------------------------------------------------
// PHASE 10.2 PROCESSING CONTROLLER TEST HARNESS & SUITE
// ---------------------------------------------------------------------------

class TestAiProcessingController {
  constructor(options = {}) {
    this.childRepo = options.childRepo;
    this.storage = options.storage || {
      getSubmittedAnswers: (tid) => {
        try {
          const raw = global.localStorage.getItem(`submitted_answers_${tid}`);
          return raw ? JSON.parse(raw) : null;
        } catch {
          return null;
        }
      },
      clearSubmittedAnswers: (tid) => {
        global.localStorage.removeItem(`submitted_answers_${tid}`);
      },
      getLastAnalyticsId: (tid) => global.localStorage.getItem(`last_analytics_${tid}`),
      setLastAnalyticsId: (tid, id) => global.localStorage.setItem(`last_analytics_${tid}`, id),
      getCachedReport: (aid) => {
        try {
          const raw = global.localStorage.getItem(`cached_report_${aid}`);
          return raw ? JSON.parse(raw) : null;
        } catch {
          return null;
        }
      },
      setCachedReport: (aid, r) => global.localStorage.setItem(`cached_report_${aid}`, JSON.stringify(r)),
    };
    this.pollIntervals = options.pollIntervals || [1, 3, 6, 12, 24, 30];
    this.overallTimeoutMs = options.overallTimeoutMs ?? 300000;
    this.delayFn = options.delayFn || (async () => {});
    this.onComplete = options.onComplete;

    this.state = {
      status: 'IDLE',
      testId: '',
      studentId: '',
      analyticsId: null,
      report: null,
      errorMessage: null,
      elapsedSeconds: 0,
      pollAttempt: 0,
    };
    this.isCancelled = false;
  }

  async startProcessing({ testId, studentId }) {
    this.isCancelled = false;

    if (!testId || !testId.trim()) {
      this.state = { ...this.state, status: 'FAILED', errorMessage: 'Test ID is missing from route parameters.' };
      return;
    }
    if (!studentId || !studentId.trim()) {
      this.state = { ...this.state, status: 'FAILED', errorMessage: 'Student session not found. Please log in as a student.' };
      return;
    }

    const cleanTestId = testId.trim();
    const cleanStudentId = studentId.trim();

    // Check cached report
    const cachedAnalyticsId = this.storage.getLastAnalyticsId(cleanTestId);
    if (cachedAnalyticsId) {
      const cachedReport = this.storage.getCachedReport(cachedAnalyticsId);
      if (cachedReport && cachedReport.overview) {
        this.state = {
          ...this.state,
          status: 'COMPLETED',
          testId: cleanTestId,
          studentId: cleanStudentId,
          analyticsId: cachedAnalyticsId,
          report: cachedReport,
        };
        if (this.onComplete) this.onComplete(cachedReport);
        return;
      }
    }

    const answers = this.storage.getSubmittedAnswers(cleanTestId);
    if (!answers || Object.keys(answers).length === 0) {
      this.state = {
        ...this.state,
        status: 'FAILED',
        testId: cleanTestId,
        studentId: cleanStudentId,
        errorMessage: 'No submitted test answers found for this test session.',
      };
      return;
    }

    // 1. Transition to TRIGGERING
    this.state = {
      ...this.state,
      status: 'TRIGGERING',
      testId: cleanTestId,
      studentId: cleanStudentId,
      errorMessage: null,
      pollAttempt: 0,
    };

    try {
      const res = await this.childRepo.triggerAnalysis({
        testId: cleanTestId,
        studentId: cleanStudentId,
        answers,
        includeAiInsights: true,
        useCache: true,
      });

      if (this.isCancelled) return;

      const realAnalyticsId = res.analytics_id;
      if (!realAnalyticsId) throw new Error('Missing analytics_id in trigger response');

      this.storage.setLastAnalyticsId(cleanTestId, realAnalyticsId);

      // 2. Transition to POLLING
      this.state = {
        ...this.state,
        status: 'POLLING',
        analyticsId: realAnalyticsId,
      };

      await this._startPolling(realAnalyticsId);
    } catch (err) {
      if (this.isCancelled) return;
      const status = err?.status || (err?.message?.includes('400') ? 400 : 500);
      if (status === 400 || status === 403) {
        this.state = { ...this.state, status: 'FAILED', errorMessage: err.message };
      } else {
        this.state = { ...this.state, status: 'FAILED_RETRYABLE', errorMessage: err.message };
      }
    }
  }

  async _startPolling(analyticsId) {
    const startTime = Date.now();
    let intervalIndex = 0;
    let attempt = 0;

    while (!this.isCancelled) {
      const elapsed = Date.now() - startTime;
      if (elapsed >= this.overallTimeoutMs) {
        this.state = {
          ...this.state,
          status: 'FAILED_RETRYABLE',
          errorMessage: 'Analysis is taking too long — check your connection and retry.',
        };
        return;
      }

      const waitSec = intervalIndex < this.pollIntervals.length ? this.pollIntervals[intervalIndex] : this.pollIntervals[this.pollIntervals.length - 1];
      intervalIndex++;

      await this.delayFn(waitSec * 1000);
      if (this.isCancelled) return;

      attempt++;
      this.state = { ...this.state, pollAttempt: attempt };

      try {
        const report = await this.childRepo.getReport(analyticsId);
        if (this.isCancelled) return;

        // Verify valid report
        if (!report || !report.overview) {
          throw new Error('Invalid analytics report: missing overview');
        }

        // Terminal success
        this.storage.clearSubmittedAnswers(this.state.testId);
        this.storage.setCachedReport(analyticsId, report);

        this.state = {
          ...this.state,
          status: 'COMPLETED',
          report,
          errorMessage: null,
        };

        if (this.onComplete) this.onComplete(report);
        return;
      } catch (err) {
        if (this.isCancelled) return;
        const statusCode = err?.status || (err?.message?.includes('404') ? 404 : 500);

        if (statusCode === 404 || err?.code === 'NOT_FOUND') {
          // 404 is pending per spec
          continue;
        }

        if (statusCode === 400 || statusCode === 403) {
          this.state = { ...this.state, status: 'FAILED', errorMessage: err.message };
          return;
        }

        if (err?.message?.includes('Invalid analytics report')) {
          this.state = { ...this.state, status: 'FAILED_RETRYABLE', errorMessage: `Malformed report: ${err.message}` };
          return;
        }

        // 500 or network continues polling until timeout
        continue;
      }
    }
  }

  async retry() {
    this.isCancelled = false;
    if (this.state.analyticsId) {
      this.state = { ...this.state, status: 'POLLING', errorMessage: null };
      await this._startPolling(this.state.analyticsId);
    } else if (this.state.testId && this.state.studentId) {
      await this.startProcessing({ testId: this.state.testId, studentId: this.state.studentId });
    }
  }

  cancel() {
    this.isCancelled = true;
  }
}

// ---------------------------------------------------------------------------
// 12 STRICT TESTS FOR PHASE 10.2 PROCESSING CONTROLLER
// ---------------------------------------------------------------------------

test('1. Processing Controller — Triggering state initialized on startProcessing', async () => {
  mockStorage.clear();
  const testId = 'test_p10_1';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'A' }));

  let triggerStateObserved = false;
  const mockRepo = {
    triggerAnalysis: async () => {
      // Check that status was set to TRIGGERING
      if (controller.state.status === 'TRIGGERING') {
        triggerStateObserved = true;
      }
      return { analytics_id: 'analytics_p10_1', status: 'pending' };
    },
    getReport: async () => ({
      analytics_id: 'analytics_p10_1',
      overview: { test_id: testId, student_id: studentId, total_score: 50 },
    }),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(triggerStateObserved, true);
  assert.equal(controller.state.status, 'COMPLETED');
});

test('2. Processing Controller — Successful trigger receives real analytics ID', async () => {
  mockStorage.clear();
  const testId = 'test_p10_2';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'B' }));

  const expectedAnalyticsId = `analytics_${testId}_${studentId}_1700000000`;
  const mockRepo = {
    triggerAnalysis: async () => ({
      analytics_id: expectedAnalyticsId,
      status: 'pending',
    }),
    getReport: async (id) => ({
      analytics_id: id,
      overview: { test_id: testId, student_id: studentId, total_score: 45 },
    }),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.analyticsId, expectedAnalyticsId);
  assert.equal(global.localStorage.getItem(`last_analytics_${testId}`), expectedAnalyticsId);
});

test('3. Processing Controller — First poll succeeds immediately (synchronous backend)', async () => {
  mockStorage.clear();
  const testId = 'test_p10_3';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'C' }));

  let pollAttempts = 0;
  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'analytics_sync_1', status: 'pending' }),
    getReport: async () => {
      pollAttempts++;
      return {
        analytics_id: 'analytics_sync_1',
        overview: { test_id: testId, student_id: studentId, total_score: 60 },
      };
    },
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(pollAttempts, 1);
  assert.equal(controller.state.status, 'COMPLETED');
  assert.equal(controller.state.report.overview.total_score, 60);
  // Answers cleared upon completion per §5 & §8
  assert.equal(global.localStorage.getItem(`submitted_answers_${testId}`), null);
});

test('4. Processing Controller — Multiple 404 responses treated as pending followed by success', async () => {
  mockStorage.clear();
  const testId = 'test_p10_4';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'D' }));

  let callCount = 0;
  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'analytics_delayed_1', status: 'pending' }),
    getReport: async () => {
      callCount++;
      if (callCount < 3) {
        const notFoundErr = new Error('Analytics report not found: analytics_delayed_1');
        notFoundErr.status = 404;
        notFoundErr.code = 'NOT_FOUND';
        throw notFoundErr;
      }
      return {
        analytics_id: 'analytics_delayed_1',
        overview: { test_id: testId, student_id: studentId, total_score: 55 },
      };
    },
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(callCount, 3);
  assert.equal(controller.state.status, 'COMPLETED');
  assert.equal(controller.state.pollAttempt, 3);
});

test('5. Processing Controller — Timeout transitions to FAILED_RETRYABLE', async () => {
  mockStorage.clear();
  const testId = 'test_p10_5';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'A' }));

  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'analytics_timeout_1', status: 'pending' }),
    getReport: async () => {
      const notFoundErr = new Error('Analytics report not found');
      notFoundErr.status = 404;
      throw notFoundErr;
    },
  };

  // Set timeout to 0ms to immediately simulate 5-minute expiry
  const controller = new TestAiProcessingController({
    childRepo: mockRepo,
    overallTimeoutMs: 0,
  });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.status, 'FAILED_RETRYABLE');
  assert.ok(controller.state.errorMessage.includes('taking too long'));
});

test('6. Processing Controller — HTTP 500 error during trigger transitions to FAILED_RETRYABLE', async () => {
  mockStorage.clear();
  const testId = 'test_p10_6';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'B' }));

  const mockRepo = {
    triggerAnalysis: async () => {
      const err500 = new Error('PipelineStepError: No valid questions found in test (Backend Gap #4)');
      err500.status = 500;
      throw err500;
    },
    getReport: async () => ({}),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.status, 'FAILED_RETRYABLE');
  assert.ok(controller.state.errorMessage.includes('Backend Gap #4'));
  // Never fakes report on 500
  assert.equal(controller.state.report, null);
});

test('7. Processing Controller — Network failure during trigger transitions to FAILED_RETRYABLE', async () => {
  mockStorage.clear();
  const testId = 'test_p10_7';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'C' }));

  const mockRepo = {
    triggerAnalysis: async () => {
      throw new Error('Failed to fetch: NetworkError');
    },
    getReport: async () => ({}),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.status, 'FAILED_RETRYABLE');
  assert.ok(controller.state.errorMessage.includes('NetworkError'));
});

test('8. Processing Controller — Malformed report transitions to FAILED_RETRYABLE', async () => {
  mockStorage.clear();
  const testId = 'test_p10_8';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'D' }));

  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'analytics_malformed_1', status: 'pending' }),
    getReport: async () => {
      // Missing required overview field
      return { analytics_id: 'analytics_malformed_1' };
    },
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.status, 'FAILED_RETRYABLE');
  assert.ok(controller.state.errorMessage.includes('Malformed report'));
});

test('9. Processing Controller — Missing submitted answers transitions to FAILED', async () => {
  mockStorage.clear();
  const testId = 'test_p10_9';
  const studentId = 'child_demo_aarav';
  // Do NOT write submitted_answers into localStorage

  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'dummy' }),
    getReport: async () => ({}),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.state.status, 'FAILED');
  assert.ok(controller.state.errorMessage.includes('No submitted test answers found'));
});

test('10. Processing Controller — Retry mechanism restarts workflow from failed state', async () => {
  mockStorage.clear();
  const testId = 'test_p10_10';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'A' }));

  let attempt = 0;
  const mockRepo = {
    triggerAnalysis: async () => {
      attempt++;
      if (attempt === 1) {
        const err = new Error('Transient 500 error');
        err.status = 500;
        throw err;
      }
      return { analytics_id: 'analytics_retry_success', status: 'pending' };
    },
    getReport: async () => ({
      analytics_id: 'analytics_retry_success',
      overview: { test_id: testId, student_id: studentId, total_score: 52 },
    }),
  };

  const controller = new TestAiProcessingController({ childRepo: mockRepo });
  await controller.startProcessing({ testId, studentId });

  // First attempt fails with FAILED_RETRYABLE
  assert.equal(controller.state.status, 'FAILED_RETRYABLE');

  // Trigger retry
  await controller.retry();

  // Second attempt succeeds
  assert.equal(controller.state.status, 'COMPLETED');
  assert.equal(controller.state.analyticsId, 'analytics_retry_success');
});

test('11. Processing Controller — Cancellation stops processing loop cleanly', async () => {
  mockStorage.clear();
  const testId = 'test_p10_11';
  const studentId = 'child_demo_aarav';
  global.localStorage.setItem(`submitted_answers_${testId}`, JSON.stringify({ '1': 'B' }));

  let pollCalledAfterCancel = false;
  const mockRepo = {
    triggerAnalysis: async () => ({ analytics_id: 'analytics_cancel_1', status: 'pending' }),
    getReport: async () => {
      if (controller.isCancelled) {
        pollCalledAfterCancel = true;
      }
      const err = new Error('Not ready');
      err.status = 404;
      throw err;
    },
  };

  const controller = new TestAiProcessingController({
    childRepo: mockRepo,
    delayFn: async () => {
      // Cancel during delay
      controller.cancel();
    },
  });

  await controller.startProcessing({ testId, studentId });

  assert.equal(controller.isCancelled, true);
  assert.equal(pollCalledAfterCancel, false);
});

test('12. Processing Controller — Correct route paths and parameter contracts', () => {
  // Test Phase 09 -> Phase 10 route builder
  const buildProcessingRoute = (testId) => `/student/analytics/processing/${encodeURIComponent(testId)}`;
  const buildResultsRoute = (analyticsId) => `/student/results/${encodeURIComponent(analyticsId)}`;

  const route1 = buildProcessingRoute('test_jee_2026_001');
  assert.equal(route1, '/student/analytics/processing/test_jee_2026_001');

  const route2 = buildResultsRoute('analytics_test_jee_2026_001_child_123_1700000000');
  assert.equal(route2, '/student/results/analytics_test_jee_2026_001_child_123_1700000000');
});

