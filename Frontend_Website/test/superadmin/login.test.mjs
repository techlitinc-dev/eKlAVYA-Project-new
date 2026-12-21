import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

test('SuperAdmin Login Page Suite (Task 9.2)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const { MemoryRouter } = await viteServer.ssrLoadModule('react-router-dom');
  const authMod = await viteServer.ssrLoadModule('./src/context/AuthContext.tsx');
  const loginMod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminLogin.tsx');

  const { AuthContext } = authMod;
  const { SuperAdminLogin, performSuperAdminLogin, GENERIC_401_MESSAGE } = loginMod;

  const mockAuthCtx = {
    user: null,
    session: null,
    parentSession: null,
    childSession: null,
    superadminSession: null,
    activeRole: 'student',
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

  await t.test('1. renders centered glass-page-bg card, GlassTextField labels, aria-invalid, and btn-glow CTA', () => {
    const html = renderToString(
      React.createElement(
        AuthContext.Provider,
        { value: mockAuthCtx },
        React.createElement(
          MemoryRouter,
          { initialEntries: ['/superadmin/login'] },
          React.createElement(SuperAdminLogin)
        )
      )
    );

    assert.ok(html.includes('glass-page-bg'), 'Must render Light Lavender glass-page-bg');
    assert.ok(html.includes('btn-glow'), 'Must render gradient btn-glow CTA');
    assert.ok(html.includes('for="admin-email"'), 'Email label must be tied to admin-email input');
    assert.ok(html.includes('for="admin-password"'), 'Password label must be tied to admin-password input');
    assert.ok(html.includes('aria-invalid="false"'), 'Inputs must expose aria-invalid attribute');
    assert.ok(html.includes('type="submit"'), 'Form must support keyboard Enter submission via type=submit');
    assert.ok(html.includes('Sign in to SuperAdmin'));
  });

  await t.test('2. 200 login persists superadmin session and navigates to /superadmin/dashboard', async () => {
    let persisted = null;
    let navigatedTo = null;

    const outcome = await performSuperAdminLogin('Admin@eklavya.ai ', 'SuperAdmin123!', {
      loginFn: async (req) => {
        assert.equal(req.email, 'admin@eklavya.ai');
        assert.equal(req.password, 'SuperAdmin123!');
        return {
          status: true,
          message: 'OK',
          token: 'jwt_super_1',
          admin_id: 'superadmin_root',
          name: 'Root Admin',
          email: 'admin@eklavya.ai',
          role: 'superadmin',
        };
      },
      persistSession: (s) => {
        persisted = s;
      },
      navigateFn: (to) => {
        navigatedTo = to;
      },
    });

    assert.equal(outcome.ok, true);
    assert.equal(outcome.errorMessage, null);
    assert.equal(persisted.role, 'superadmin');
    assert.equal(persisted.token, 'jwt_super_1');
    assert.equal(navigatedTo, '/superadmin/dashboard');
  });

  await t.test('3. 401 returns generic error banner without navigating', async () => {
    let navigated = false;
    const outcome = await performSuperAdminLogin('admin@eklavya.ai', 'wrongpass', {
      loginFn: async () => {
        const err = new Error('Unauthorized');
        err.isAxiosError = true;
        err.response = {
          status: 401,
          data: { detail: 'Bad password for user admin@eklavya.ai' },
        };
        throw err;
      },
      persistSession: () => {
        assert.fail('Must not persist session on 401');
      },
      navigateFn: () => {
        navigated = true;
      },
    });

    assert.equal(outcome.ok, false);
    assert.equal(outcome.errorMessage, GENERIC_401_MESSAGE);
    assert.equal(outcome.retryAfterSeconds, 0);
    assert.equal(navigated, false);
  });

  await t.test('4. 429 parses Retry-After header and exposes countdown', async () => {
    const outcome = await performSuperAdminLogin('admin@eklavya.ai', 'pass', {
      loginFn: async () => {
        const err = new Error('Too Many Requests');
        err.isAxiosError = true;
        err.response = {
          status: 429,
          headers: { 'retry-after': '45' },
          data: { detail: 'Rate limit exceeded' },
        };
        throw err;
      },
      persistSession: () => {},
      navigateFn: () => {},
    });

    assert.equal(outcome.ok, false);
    assert.equal(outcome.retryAfterSeconds, 45);
    assert.match(outcome.errorMessage, /45s/);
  });
});
