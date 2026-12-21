import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Ensure browser-less localStorage shim exists before importing AuthContext helpers.
if (!global.localStorage) {
  const store = new Map();
  global.localStorage = {
    getItem: (k) => store.get(k) ?? null,
    setItem: (k, v) => store.set(k, String(v)),
    removeItem: (k) => store.delete(k),
    clear: () => store.clear(),
  };
}

test('SuperAdmin Executive Dashboard Suite (Task 9.3)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const { MemoryRouter } = await viteServer.ssrLoadModule('react-router-dom');
  const authMod = await viteServer.ssrLoadModule('./src/context/AuthContext.tsx');
  const dashMod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminDashboard.tsx');

  const { AuthContext } = authMod;
  const {
    SuperAdminDashboard,
    OVERVIEW_POLL_INTERVAL_MS,
    startOverviewPolling,
    activateDemoSession,
  } = dashMod;

  const mockAuthCtx = {
    user: {
      token: 'jwt_super_93',
      role: 'superadmin',
      name: 'Root Admin',
      email: 'admin@eklavya.ai',
    },
    session: null,
    parentSession: null,
    childSession: null,
    superadminSession: {
      token: 'jwt_super_93',
      role: 'superadmin',
      name: 'Root Admin',
      email: 'admin@eklavya.ai',
    },
    activeRole: 'superadmin',
    loading: false,
    selectedExam: 'jee_main',
    setSelectedExam: () => {},
    loginWithSession: () => {},
    loginRole: () => {},
    switchActiveRole: () => {},
    switchDemoRole: async () => ({ token: 'x', role: 'student', name: 'x' }),
    logout: () => {},
    logoutRole: () => {},
  };

  const renderWithProviders = (element) =>
    renderToString(
      React.createElement(
        AuthContext.Provider,
        { value: mockAuthCtx },
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/superadmin/dashboard'] },
          element
        )
      )
    );

  await t.test('1. default initial loading state renders section skeletons', () => {
    const html = renderWithProviders(React.createElement(SuperAdminDashboard));
    assert.ok(html.includes('data-testid="dashboard-skeletons"'), 'Must render skeleton loaders while loading');
  });

  await t.test('2. SSR renders distinctive mocked KPI values, distributions, health pills, storage label, and 20-item audit tail', () => {
    const now = Date.now();
    const auditLogs = Array.from({ length: 24 }).map((_, i) => ({
      event_id: `evt_${i + 1}`,
      timestamp: new Date(now - (i + 1) * 60_000).toISOString(),
      actor: `admin_${i + 1}@eklavya.ai`,
      action: `ACTION_${i + 1}`,
      detail: `Unique audit trace entry #${i + 1}`,
    }));

    const mockedOverview = {
      status: true,
      timestamp: new Date(now - 12_000).toISOString(),
      kpis: {
        total_parents: 1843,
        total_students: 4129,
        active_premium_subscriptions: 917,
        total_revenue_inr: 482750.5,
        total_pyq_questions: 6321,
        total_flashcards: 2109,
        total_ncert_modules: 342,
        total_colleges_tracked: 218,
        syllabus_micro_topics: 845,
        custom_tests_generated: 789,
        homework_assignments: 531,
        active_concept_walls: 17,
      },
      distributions: {
        pyq_by_subject: { Physics: 2410, Chemistry: 2100, Mathematics: 1811 },
        pyq_by_exam: { JEE_MAIN: 4000, NEET: 2321 },
      },
      active_concept_walls: [
        {
          child_id: 'child_xyz_77',
          student_name: 'Rohan Kulkarni',
          micro_topic_id: 'rot_dyn_04',
          topic_name: 'Rotational Dynamics',
        },
      ],
      system_health: {
        fastapi_backend: 'healthy',
        storage_backend: 'firestore-prod-cluster',
        firestore_db: 'connected',
        gemini_ai_engine: 'operational',
        sse_streaming_hub: 'healthy',
        nta_cbt_engine: 'degraded',
      },
      recent_audit_logs: auditLogs,
    };

    const html = renderWithProviders(
      React.createElement(SuperAdminDashboard, { initialData: mockedOverview })
    );

    // 8-card KPI strip & distinctive values (en-IN grouping + 2dp INR)
    assert.ok(html.includes('data-testid="kpi-strip"'));
    assert.ok(html.includes('4,129'), 'Must render distinctive student count');
    assert.ok(html.includes('1,843'), 'Must render distinctive parent count');
    assert.ok(html.includes('917'), 'Must render distinctive active premium count');
    assert.ok(html.includes('4,82,750.50'), 'Must render revenue in INR with 2 dp');
    assert.ok(html.includes('6,321'), 'Must render PYQ count');
    assert.ok(html.includes('2,109'), 'Must render flashcard count');
    assert.ok(html.includes('789'), 'Must render custom test count');
    assert.ok(html.includes('17'), 'Must render active concept wall count');

    // Secondary domain metrics
    assert.ok(html.includes('342'));
    assert.ok(html.includes('218'));
    assert.ok(html.includes('845'));
    assert.ok(html.includes('531'));

    // Distributions & health
    assert.ok(html.includes('2,410 Qs'));
    assert.ok(html.includes('4,000 Qs'));
    assert.ok(html.includes('Storage: firestore-prod-cluster'));
    assert.ok(html.includes('degraded'));
    assert.ok(html.includes('Rohan Kulkarni'));

    // Audit tail caps cleanly at 20 with relative timestamps + ISO title
    assert.ok(html.includes('Unique audit trace entry #1'));
    assert.ok(html.includes('Unique audit trace entry #20'));
    assert.ok(!html.includes('Unique audit trace entry #21'), 'Audit tail must cap at 20 items');
    assert.ok(html.includes('ago'), 'Audit tail must format relative timestamps');
    assert.ok(html.includes('title="20'), 'Audit timestamps must include absolute ISO title');

    // 1-Click Demo buttons
    assert.ok(html.includes('1-Click Demo Student'));
    assert.ok(html.includes('1-Click Demo Parent'));
  });

  await t.test('3. error path renders ErrorState with HTTP 502 and upstream error code', () => {
    const html = renderWithProviders(
      React.createElement(SuperAdminDashboard, {
        initialError: {
          status: 502,
          code: 'UPSTREAM_STORAGE_ERROR',
          message: 'Firestore gateway timed out',
          detail: 'Firestore gateway timed out',
        },
      })
    );

    assert.ok(html.includes('role="alert"'), 'ErrorState must expose accessible alert role');
    assert.ok(html.includes('502'), 'Must surface HTTP 502 code from H-5');
    assert.ok(html.includes('UPSTREAM_STORAGE_ERROR'), 'Must surface upstream error code');
    assert.ok(html.includes('Firestore gateway timed out'));
    assert.ok(html.includes('Retry Overview Request'));
  });

  await t.test('4. polling uses 60s cadence and cleans up AbortController signals', async () => {
    assert.equal(OVERVIEW_POLL_INTERVAL_MS, 60_000);

    const receivedSignals = [];
    const stop = startOverviewPolling(async (signal) => {
      receivedSignals.push(signal);
    }, 60_000);

    assert.equal(receivedSignals.length, 1, 'Initial poll fires immediately');
    assert.equal(receivedSignals[0].aborted, false);

    stop();
    assert.equal(receivedSignals[0].aborted, true, 'Cleanup aborts active AbortController');
  });

  await t.test('5. 1-Click Demo triggers POST /demo-session and activates demo role while preserving superadmin session', async () => {
    const calls = [];
    const persisted = [];
    const switched = [];

    const result = await activateDemoSession('student', {
      creator: async (req) => {
        calls.push(req);
        return {
          status: true,
          active_session: {
            token: 'demo_stu_tok',
            role: 'student',
            name: 'Aarav Demo',
            student_id: 'child_demo_123',
          },
        };
      },
      selectedExam: 'jee_main',
      loginRole: (role, session) => persisted.push({ role, session }),
      switchActiveRole: (role) => switched.push(role),
      preserveSuperadminTabRole: true,
    });

    assert.deepEqual(calls, [{ role: 'student' }]);
    assert.equal(persisted.length, 1);
    assert.equal(persisted[0].role, 'student');
    assert.equal(persisted[0].session.token, 'demo_stu_tok');
    assert.deepEqual(switched, ['superadmin']);
    assert.equal(result.ok, true);
    assert.equal(result.targetPath, '/dashboard');
    assert.match(result.message, /Demo Student role activated/);
  });
});
