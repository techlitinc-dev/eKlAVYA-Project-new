import test from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'vite';

test('SuperAdmin API Client Contract Suite (Task 9.1)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const apiMod = await viteServer.ssrLoadModule('./src/superadmin/api.ts');
  const { SUPERADMIN_ENDPOINTS, toApiError } = apiMod;

  await t.test('1. SUPERADMIN_ENDPOINTS maps 1:1 to every Phase 02-08 contract route', () => {
    const snapshot = {
      LOGIN: SUPERADMIN_ENDPOINTS.LOGIN,
      LOGOUT: SUPERADMIN_ENDPOINTS.LOGOUT,
      DEMO_SESSION: SUPERADMIN_ENDPOINTS.DEMO_SESSION,
      PING: SUPERADMIN_ENDPOINTS.PING,
      OVERVIEW: SUPERADMIN_ENDPOINTS.OVERVIEW,
      PUBLIC_STATS: SUPERADMIN_ENDPOINTS.PUBLIC_STATS,
      USERS: SUPERADMIN_ENDPOINTS.USERS,
      USER_ACTION: SUPERADMIN_ENDPOINTS.USER_ACTION,
      SUBSCRIPTIONS: SUPERADMIN_ENDPOINTS.SUBSCRIPTIONS,
      PLANS_MANAGE: SUPERADMIN_ENDPOINTS.PLANS_MANAGE,
      PLAN_BY_ID: SUPERADMIN_ENDPOINTS.PLAN_BY_ID('premium_yearly'),
      PAYMENTS_REPORT: SUPERADMIN_ENDPOINTS.PAYMENTS_REPORT,
      QUESTIONS: SUPERADMIN_ENDPOINTS.QUESTIONS,
      QUESTION_BY_ID: SUPERADMIN_ENDPOINTS.QUESTION_BY_ID('q_1'),
      QUESTION_PUBLISH: SUPERADMIN_ENDPOINTS.QUESTION_PUBLISH('q_1'),
      QUESTIONS_IMPORT_CSV: SUPERADMIN_ENDPOINTS.QUESTIONS_IMPORT_CSV,
      PYQ_COVERAGE: SUPERADMIN_ENDPOINTS.PYQ_COVERAGE,
      PYQ_REPORTS: SUPERADMIN_ENDPOINTS.PYQ_REPORTS,
      PYQ_REPORT_RESOLVE: SUPERADMIN_ENDPOINTS.PYQ_REPORT_RESOLVE('rep_1'),
      PYQ_DOCUMENTS: SUPERADMIN_ENDPOINTS.PYQ_DOCUMENTS,
      PYQ_DOCUMENTS_UPLOAD: SUPERADMIN_ENDPOINTS.PYQ_DOCUMENTS_UPLOAD,
      FLASHCARDS: SUPERADMIN_ENDPOINTS.FLASHCARDS,
      FLASHCARD_BY_ID: SUPERADMIN_ENDPOINTS.FLASHCARD_BY_ID('fc_1'),
      COLLEGES: SUPERADMIN_ENDPOINTS.COLLEGES,
      COLLEGE_BY_ID: SUPERADMIN_ENDPOINTS.COLLEGE_BY_ID('iit_bombay'),
      ASSESSMENTS: SUPERADMIN_ENDPOINTS.ASSESSMENTS,
      SYSTEM_CONFIG: SUPERADMIN_ENDPOINTS.SYSTEM_CONFIG,
      TESTS: SUPERADMIN_ENDPOINTS.TESTS,
      SUBMISSIONS: SUPERADMIN_ENDPOINTS.SUBMISSIONS,
      ANALYTICS: SUPERADMIN_ENDPOINTS.ANALYTICS,
      SCHEDULES: SUPERADMIN_ENDPOINTS.SCHEDULES,
      WORKFLOW_STATS: SUPERADMIN_ENDPOINTS.WORKFLOW_STATS,
    };

    assert.deepEqual(snapshot, {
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
      PLAN_BY_ID: '/api/superadmin/plans/premium_yearly',
      PAYMENTS_REPORT: '/api/superadmin/payments/report',
      QUESTIONS: '/api/superadmin/questions',
      QUESTION_BY_ID: '/api/superadmin/questions/q_1',
      QUESTION_PUBLISH: '/api/superadmin/questions/q_1/publish',
      QUESTIONS_IMPORT_CSV: '/api/superadmin/questions/import-csv',
      PYQ_COVERAGE: '/api/superadmin/pyq-coverage',
      PYQ_REPORTS: '/api/superadmin/pyq-reports',
      PYQ_REPORT_RESOLVE: '/api/superadmin/pyq-reports/rep_1/resolve',
      PYQ_DOCUMENTS: '/api/superadmin/pyq-documents',
      PYQ_DOCUMENTS_UPLOAD: '/api/superadmin/pyq-documents/upload',
      FLASHCARDS: '/api/superadmin/flashcards',
      FLASHCARD_BY_ID: '/api/superadmin/flashcards/fc_1',
      COLLEGES: '/api/superadmin/colleges',
      COLLEGE_BY_ID: '/api/superadmin/colleges/iit_bombay',
      ASSESSMENTS: '/api/superadmin/assessments',
      SYSTEM_CONFIG: '/api/superadmin/system-config',
      TESTS: '/api/superadmin/tests',
      SUBMISSIONS: '/api/superadmin/submissions',
      ANALYTICS: '/api/superadmin/analytics',
      SCHEDULES: '/api/superadmin/schedules',
      WORKFLOW_STATS: '/api/superadmin/workflow-stats',
    });
  });

  await t.test('2. exports one typed wrapper function per endpoint', () => {
    const expectedFns = [
      'loginSuperAdmin',
      'logoutSuperAdmin',
      'createDemoSession',
      'pingSuperAdmin',
      'getOverview',
      'getPublicStats',
      'getUsers',
      'executeUserAction',
      'getSubscriptions',
      'getManagedPlans',
      'updatePlan',
      'getPaymentsReport',
      'getQuestions',
      'getQuestionById',
      'createQuestion',
      'updateQuestion',
      'deleteQuestion',
      'publishQuestion',
      'importQuestionsCsv',
      'getPyqCoverage',
      'getPyqReports',
      'resolvePyqReport',
      'uploadPyqDocument',
      'getPyqDocuments',
      'getFlashcards',
      'createFlashcard',
      'deleteFlashcard',
      'getColleges',
      'updateCollegeCutoffs',
      'getAssessments',
      'getSystemConfig',
      'updateSystemConfig',
      'getMonitoringTests',
      'getMonitoringSubmissions',
      'getMonitoringAnalytics',
      'getMonitoringSchedules',
      'getWorkflowStats',
    ];
    for (const fn of expectedFns) {
      assert.equal(typeof apiMod[fn], 'function', `Expected exported function ${fn}`);
    }
  });

  await t.test('3. toApiError maps backend error envelope cleanly', () => {
    const envelopeErr = {
      isAxiosError: true,
      message: 'Service Unavailable',
      response: {
        status: 503,
        data: {
          error: {
            code: 'MAINTENANCE_MODE',
            message: 'Scheduled maintenance',
            details: { retry_after_seconds: 120 },
            request_id: 'req_abc123',
          },
        },
      },
    };
    assert.deepEqual(toApiError(envelopeErr), {
      code: 'MAINTENANCE_MODE',
      message: 'Scheduled maintenance',
      details: { retry_after_seconds: 120 },
      request_id: 'req_abc123',
      status: 503,
    });
  });
});
