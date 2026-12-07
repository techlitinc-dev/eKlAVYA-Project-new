import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Mock localStorage for Node test runner
const mockStorage = new Map();
global.localStorage = {
  getItem: (key) => mockStorage.get(key) ?? null,
  setItem: (key, val) => mockStorage.set(key, String(val)),
  removeItem: (key) => mockStorage.delete(key),
  clear: () => mockStorage.clear(),
};

let viteServer;
let pages;
let components;
let AuthProvider;
// Router wrappers must come from vite's module graph (not a bare Node import):
// the app components resolve react-router-dom to its ESM build via the vite
// alias in vite.config.ts, while a bare Node import gets the CJS build — two
// module instances would break Router context matching.
let MemoryRouter;
let Routes;
let Route;

test.before(async () => {
  viteServer = await createServer({
    server: { middlewareMode: true },
    appType: 'custom',
  });
  const childPageMod = await viteServer.ssrLoadModule('./src/pages/student/ChildResultsPage.tsx');
  const parentPageMod = await viteServer.ssrLoadModule('./src/pages/parent/ParentResultsViewerPage.tsx');
  const componentsMod = await viteServer.ssrLoadModule('./src/components/analytics/index.ts');
  const authMod = await viteServer.ssrLoadModule('./src/context/AuthProvider.tsx');
  const routerMod = await viteServer.ssrLoadModule('react-router-dom');

  pages = {
    ChildResultsPage: childPageMod.ChildResultsPage,
    ParentResultsViewerPage: parentPageMod.ParentResultsViewerPage,
  };
  components = componentsMod;
  AuthProvider = authMod.AuthProvider;
  MemoryRouter = routerMod.MemoryRouter;
  Routes = routerMod.Routes;
  Route = routerMod.Route;
});

test.after(async () => {
  if (viteServer) {
    await viteServer.close();
  }
});

// Helper: strip HTML comments from SSR
function normalizeHtml(html) {
  return html.replace(/<!--.*?-->/g, '');
}

// ---------------------------------------------------------------------------
// 1. ChildResultsPage — History Mode Rendering
// ---------------------------------------------------------------------------
test('1. ChildResultsPage — Renders student results history page container and back button', () => {
  const { ChildResultsPage } = pages;

  const html = normalizeHtml(
    renderToString(
      React.createElement(
        AuthProvider,
        null,
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/student/results'] },
          React.createElement(
            Routes,
            null,
            React.createElement(Route, { path: '/student/results', element: React.createElement(ChildResultsPage) })
          )
        )
      )
    )
  );

  assert.ok(html.includes('data-testid="student-results-history"'), 'Must render student results history container');
  assert.ok(html.includes('My Test Results'), 'Must render headline');
  assert.ok(html.includes('Back to Dashboard'), 'Must render Back to Dashboard button');
});

// ---------------------------------------------------------------------------
// 2. ChildResultsPage — Detail Mode with Valid Report
// ---------------------------------------------------------------------------
test('2. ChildResultsPage — Detail view renders AnalyticsReportViewer with student actions', () => {
  const { AnalyticsReportViewer } = components;
  const mockReport = {
    analytics_id: 'analytics_test_101',
    overview: {
      test_id: 'test_101',
      student_id: 'child_aarav',
      exam_type: 'JEE_MAIN',
      total_score: 180,
      max_score: 300,
      percentage: 60,
      percentile: 85,
      accuracy: 75,
      time_taken: 3600,
      total_questions: 75,
      attempted: 60,
      correct: 45,
      incorrect: 15,
      unattempted: 15,
    },
    subject_analysis: [],
    topic_analysis: [],
    priority_topics: [],
    ai_insights: null,
  };

  const html = normalizeHtml(
    renderToString(
      React.createElement(
        MemoryRouter,
        { initialEntries: ['/student/results/analytics_test_101'] },
        React.createElement(AnalyticsReportViewer, {
          report: mockReport,
          isParentView: false,
          onBack: () => {},
          onRetake: () => {},
        })
      )
    )
  );

  assert.ok(html.includes('data-testid="analytics-report-viewer"'), 'Must render viewer');
  assert.ok(html.includes('Practice Similar Test'), 'Student view must have practice/retake button');
  assert.ok(!html.includes('Parent Portal View'), 'Student view must NOT have parent badge');
});

// ---------------------------------------------------------------------------
// 3. ParentResultsViewerPage — History Mode Rendering
// ---------------------------------------------------------------------------
test('3. ParentResultsViewerPage — Renders parent read-only history container with student switcher', () => {
  const { ParentResultsViewerPage } = pages;

  const html = normalizeHtml(
    renderToString(
      React.createElement(
        AuthProvider,
        null,
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/parent/results?childId=child_demo_aarav'] },
          React.createElement(
            Routes,
            null,
            React.createElement(Route, { path: '/parent/results', element: React.createElement(ParentResultsViewerPage) })
          )
        )
      )
    )
  );

  assert.ok(html.includes('data-testid="parent-results-history"'), 'Must render parent history container');
  assert.ok(html.includes('Child Test Results'), 'Must render page title');
  assert.ok(html.includes('Read-Only'), 'Must render Read-Only badge');
  // The switcher chip row must render the session/query-derived child id —
  // never a hardcoded child name (that was the identity-leak bug).
  assert.ok(html.includes('Viewing Student:'), 'Must render child selector row');
  assert.ok(html.includes('child_demo_aarav'), 'Must render selected child id from query param');
  assert.ok(html.includes('Back to Dashboard'), 'Must render back to dashboard button');
});

// ---------------------------------------------------------------------------
// 4. ParentResultsViewerPage — Detail Mode Enforces Read-Only Restrictions
// ---------------------------------------------------------------------------
test('4. ParentResultsViewerPage — Detail mode strictly enforces Read-Only without retake button', () => {
  const { AnalyticsReportViewer } = components;
  const mockReport = {
    analytics_id: 'analytics_parent_view_202',
    overview: {
      test_id: 'test_202',
      student_id: 'child_demo_aarav',
      exam_type: 'NEET',
      total_score: 550,
      max_score: 720,
      percentage: 76.4,
      percentile: 90.2,
      accuracy: 82,
      time_taken: 7200,
      total_questions: 180,
      attempted: 160,
      correct: 140,
      incorrect: 20,
      unattempted: 20,
    },
    subject_analysis: [],
    topic_analysis: [],
    priority_topics: [],
    ai_insights: null,
  };

  const html = normalizeHtml(
    renderToString(
      React.createElement(
        MemoryRouter,
        { initialEntries: ['/parent/results/analytics_parent_view_202'] },
        React.createElement(AnalyticsReportViewer, {
          report: mockReport,
          isParentView: true,
          onBack: () => {},
        })
      )
    )
  );

  assert.ok(html.includes('data-testid="analytics-report-viewer"'), 'Must render viewer');
  assert.ok(html.includes('Parent Portal View'), 'Must display Parent Portal View badge');
  assert.ok(!html.includes('Practice Similar Test'), 'Parent view must strictly NOT display practice or retake action');
});

// ---------------------------------------------------------------------------
// 5. Parent Repository Role Separation Enforcement
// ---------------------------------------------------------------------------
test('5. Role Separation — Parent repository has zero trigger methods', async () => {
  const repoMod = await viteServer.ssrLoadModule('./src/services/analyticsRepository.ts');
  const { parentAnalyticsRepository, childAnalyticsRepository } = repoMod;

  assert.strictEqual(typeof parentAnalyticsRepository.getReport, 'function', 'Parent must have getReport');
  assert.strictEqual(typeof parentAnalyticsRepository.getStudentHistory, 'function', 'Parent must have getStudentHistory');
  assert.strictEqual(typeof parentAnalyticsRepository.getInsights, 'function', 'Parent must have getInsights');
  assert.strictEqual(typeof parentAnalyticsRepository.getWeakTopics, 'function', 'Parent must have getWeakTopics');
  assert.strictEqual(parentAnalyticsRepository.triggerAnalysis, undefined, 'Parent must NEVER have triggerAnalysis');

  assert.strictEqual(typeof childAnalyticsRepository.triggerAnalysis, 'function', 'Child must have triggerAnalysis');
});
