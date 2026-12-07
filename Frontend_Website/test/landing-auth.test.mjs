import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Mock browser storage for the Node SSR environment
const mockLocal = new Map();
const mockSession = new Map();
global.localStorage = {
  getItem: (k) => mockLocal.get(k) ?? null,
  setItem: (k, v) => mockLocal.set(k, String(v)),
  removeItem: (k) => mockLocal.delete(k),
  clear: () => mockLocal.clear(),
};
global.sessionStorage = {
  getItem: (k) => mockSession.get(k) ?? null,
  setItem: (k, v) => mockSession.set(k, String(v)),
  removeItem: (k) => mockSession.delete(k),
  clear: () => mockSession.clear(),
};

let viteServer;
let LandingPage;
let AuthAndOnboardingPage;
let AuthProvider;
let MemoryRouter;
let Routes;
let Route;

test.before(async () => {
  viteServer = await createServer({
    root: process.cwd(),
    logLevel: 'silent',
    server: { middlewareMode: true },
    appType: 'custom',
  });
  const landingMod = await viteServer.ssrLoadModule('./src/pages/LandingAndAuth.tsx');
  const authMod = await viteServer.ssrLoadModule('./src/context/AuthProvider.tsx');
  const routerMod = await viteServer.ssrLoadModule('react-router-dom');

  LandingPage = landingMod.LandingPage;
  AuthAndOnboardingPage = landingMod.AuthAndOnboardingPage;
  AuthProvider = authMod.AuthProvider;
  MemoryRouter = routerMod.MemoryRouter;
  Routes = routerMod.Routes;
  Route = routerMod.Route;
});

test.after(async () => {
  if (viteServer) await viteServer.close();
});

function normalizeHtml(html) {
  return html.replace(/<!--.*?-->/g, '');
}

function renderWithProviders(element, initialEntries = ['/']) {
  return normalizeHtml(
    renderToString(
      React.createElement(
        AuthProvider,
        null,
        React.createElement(
          MemoryRouter,
          { initialEntries },
          React.createElement(Routes, null, React.createElement(Route, { path: '*', element }))
        )
      )
    )
  );
}

// ---------------------------------------------------------------------------
// 1. Landing page — role login entrances replace demo auto-login shortcuts
// ---------------------------------------------------------------------------
test('1. LandingPage renders Student/Parent/SuperAdmin login entrances', () => {
  const html = renderWithProviders(React.createElement(LandingPage), ['/']);

  assert.ok(html.includes('Student Login'), 'Must render Student Login');
  assert.ok(html.includes('Parent Login'), 'Must render Parent Login');
  assert.ok(html.includes('SuperAdmin Login'), 'Must render SuperAdmin Login');

  assert.ok(html.includes('/login?role=student'), 'Student login must deep-link with role param');
  assert.ok(html.includes('/login?role=parent'), 'Parent login must deep-link with role param');
  assert.ok(html.includes('/superadmin/login'), 'SuperAdmin must link to its dedicated login page');
});

test('2. LandingPage no longer renders predefined demo identity shortcuts', () => {
  const html = renderWithProviders(React.createElement(LandingPage), ['/']);

  assert.ok(!html.includes('Enter Student Portal (Aarav)'), 'Demo student shortcut must be removed');
  assert.ok(!html.includes('Enter Parent Portal (Dr. Rajesh)'), 'Demo parent shortcut must be removed');
  assert.ok(!html.includes('Enter SuperAdmin CMS'), 'Demo superadmin shortcut must be removed');
});

test('3. LandingPage has no Teacher login entrance anywhere', () => {
  const html = renderWithProviders(React.createElement(LandingPage), ['/']);

  assert.ok(!html.includes('Teacher Login'), 'Teacher Login button must be removed');
  assert.ok(!html.includes('/login?role=teacher'), 'Teacher role deep-link must be removed');
  assert.ok(!html.includes('Teacher Portal'), 'Teacher Portal copy must be removed');
});

// ---------------------------------------------------------------------------
// 4. Role deep-linking selects the matching login tab
// ---------------------------------------------------------------------------
test('4. /login?role=parent opens the Parent login form', () => {
  const html = renderWithProviders(
    React.createElement(AuthAndOnboardingPage, { initialTab: 'login' }),
    ['/login?role=parent']
  );

  assert.ok(html.includes('Parent Email'), 'Parent login must show the Parent Email field');
});

test('5. /login without a role param defaults to the Student login form', () => {
  const html = renderWithProviders(
    React.createElement(AuthAndOnboardingPage, { initialTab: 'login' }),
    ['/login']
  );

  assert.ok(html.includes('Student Email'), 'Default login tab must be Student');
});

test('6. Login page has no Teacher tab and ?role=teacher falls back to Student', () => {
  const html = renderWithProviders(
    React.createElement(AuthAndOnboardingPage, { initialTab: 'login' }),
    ['/login?role=teacher']
  );

  assert.ok(!html.includes('Teacher Email'), 'Teacher login form must not exist');
  assert.ok(!html.includes('>Teacher<'), 'Teacher tab must not exist');
  assert.ok(html.includes('Student Email'), '?role=teacher must fall back to the default Student login');
});
