import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

test('SuperAdmin Guard, Sidebar Shell & Routing Suite (Task 9.1)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const { MemoryRouter, Routes, Route } = await viteServer.ssrLoadModule('react-router-dom');
  const authMod = await viteServer.ssrLoadModule('./src/context/AuthContext.tsx');
  const guardMod = await viteServer.ssrLoadModule('./src/superadmin/components/RequireSuperadmin.tsx');
  const panelMod = await viteServer.ssrLoadModule('./src/superadmin/components/SuperadminPanel.tsx');

  const { AuthContext } = authMod;
  const { RequireSuperadmin } = guardMod;
  const { SuperadminPanel, SUPERADMIN_NAV_GROUPS } = panelMod;

  const makeAuthCtx = (role, email = 'user@eklavya.ai') => ({
    user: role ? { token: 'jwt_test', role, name: 'Test User', email } : null,
    session: role ? { token: 'jwt_test', role, name: 'Test User', email } : null,
    parentSession: role === 'parent' ? { token: 'jwt_test', role: 'parent', name: 'Parent', email } : null,
    childSession: role === 'student' ? { token: 'jwt_test', role: 'student', name: 'Student', email } : null,
    superadminSession:
      role === 'superadmin' ? { token: 'jwt_test', role: 'superadmin', name: 'Root', email } : null,
    activeRole: role || 'student',
    loading: false,
    selectedExam: 'jee_main',
    setSelectedExam: () => {},
    loginWithSession: () => {},
    loginRole: () => {},
    switchActiveRole: () => {},
    switchDemoRole: async () => ({ token: 'x', role: 'student', name: 'x' }),
    logout: () => {},
    logoutRole: () => {},
  });

  const renderWithGuard = (role) =>
    renderToString(
      React.createElement(
        AuthContext.Provider,
        { value: makeAuthCtx(role, 'root.admin@eklavya.ai') },
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/superadmin/dashboard'] },
          React.createElement(
            Routes,
            null,
            React.createElement(Route, {
              path: '/superadmin/login',
              element: React.createElement('div', null, 'LOGIN_REDIRECT_TARGET'),
            }),
            React.createElement(Route, {
              path: '/superadmin/dashboard',
              element: React.createElement(
                RequireSuperadmin,
                null,
                React.createElement('div', null, 'PROTECTED_ADMIN_VIEW')
              ),
            })
          )
        )
      )
    );

  await t.test('1. RequireSuperadmin redirects unauthenticated, student, and parent sessions to /superadmin/login', () => {
    const guardSrc = fs.readFileSync(
      path.resolve('./src/superadmin/components/RequireSuperadmin.tsx'),
      'utf8'
    );
    assert.ok(
      guardSrc.includes('<Navigate to="/superadmin/login" replace'),
      'RequireSuperadmin must redirect unauthorized users to /superadmin/login'
    );

    for (const nonAdminRole of [null, 'student', 'parent']) {
      const html = renderWithGuard(nonAdminRole);
      assert.equal(
        html,
        '',
        `Expected <Navigate /> empty SSR output (redirect) for role=${String(nonAdminRole)}, got: ${html}`
      );
      assert.ok(!html.includes('PROTECTED_ADMIN_VIEW'));
    }

    const adminHtml = renderWithGuard('superadmin');
    assert.ok(adminHtml.includes('PROTECTED_ADMIN_VIEW'));
  });

  await t.test('2. SuperadminPanel sidebar renders grouped nav, env badge, admin email, and logout', () => {
    const html = renderToString(
      React.createElement(
        AuthContext.Provider,
        { value: makeAuthCtx('superadmin', 'root.admin@eklavya.ai') },
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/superadmin/dashboard'] },
          React.createElement(SuperadminPanel)
        )
      )
    );

    // Every nav item path & group title rendered
    assert.ok(Array.isArray(SUPERADMIN_NAV_GROUPS) && SUPERADMIN_NAV_GROUPS.length === 5);
    const allTargets = SUPERADMIN_NAV_GROUPS.flatMap((g) => g.items.map((i) => i.to));
    for (const target of [
      '/superadmin/dashboard',
      '/superadmin/users',
      '/superadmin/subscriptions',
      '/superadmin/questions',
      '/superadmin/content',
      '/superadmin/assessments',
      '/superadmin/monitoring/tests',
      '/superadmin/monitoring/submissions',
      '/superadmin/monitoring/analytics',
      '/superadmin/monitoring/schedules',
      '/superadmin/ai-settings',
    ]) {
      assert.ok(allTargets.includes(target), `Missing nav target ${target}`);
      assert.ok(html.includes(`href="${target}"`), `Sidebar must render link to ${target}`);
    }

    assert.ok(html.includes('root.admin@eklavya.ai'), 'Top bar must show active admin email');
    assert.ok(html.includes('Logout'), 'Top bar must expose logout button');
    assert.ok(html.includes('data-testid="env-badge"'), 'Top bar must render env badge');
  });

  await t.test('3. App.tsx wires all required /superadmin/* routes inside RequireSuperadmin', () => {
    const appSrc = fs.readFileSync(path.resolve('./src/App.tsx'), 'utf8');
    for (const snippet of [
      'path="/superadmin/login"',
      '<RequireSuperadmin>',
      '<SuperadminPanel />',
      'path="dashboard"',
      'path="users"',
      'path="subscriptions"',
      'path="questions"',
      'path="content"',
      'path="assessments"',
      'path="monitoring/:feed"',
      'path="ai-settings"',
    ]) {
      assert.ok(appSrc.includes(snippet), `App.tsx missing route wiring snippet: ${snippet}`);
    }
  });
});
