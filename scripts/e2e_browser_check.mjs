#!/usr/bin/env node
/**
 * GAP-035 / GAP-050 — Zero-dependency real-browser E2E & accessibility gate.
 *
 * Drives headless Chrome over the DevTools Protocol (Node 22+ built-in
 * WebSocket — no npm/pip installs). Starts FastAPI against an isolated
 * in-memory repository (no disk snapshot, no cloud Firestore, temp upload
 * dirs, TESTING_MODE=false, demo seeding off, mock AI providers) and Vite,
 * then exercises real parent/student/SuperAdmin journeys, negative auth,
 * refresh persistence, role isolation, logout, mobile drawer/overflow,
 * keyboard focus, and reduced-motion emulation. Writes a machine-readable
 * report + screenshots to artifacts/qa/.
 *
 * Usage:
 *   node scripts/e2e_browser_check.mjs
 *
 * Env:
 *   CHROME_PATH (default: google-chrome)
 *   FRONTEND_PORT (default: 3000)
 *   BACKEND_PORT  (default: 8000)
 *   E2E_SKIP_START=1  reuse already-running servers
 *   E2E_SUPERADMIN_EMAIL / E2E_SUPERADMIN_PASSWORD (local dev defaults)
 */

import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = join(ROOT, 'artifacts', 'qa');
const SHOT_DIR = join(OUT_DIR, 'screenshots');
const ISO_DIR = join(OUT_DIR, '.isolated');
const FE_PORT = Number(process.env.FRONTEND_PORT || 3000);
const BE_PORT = Number(process.env.BACKEND_PORT || 8000);
const FE = `http://localhost:${FE_PORT}`;
const BE = `http://127.0.0.1:${BE_PORT}`;
const CHROME = process.env.CHROME_PATH || 'google-chrome';
const ADMIN_EMAIL = process.env.E2E_SUPERADMIN_EMAIL || 'admin@eklavya.ai';
const ADMIN_PASSWORD = process.env.E2E_SUPERADMIN_PASSWORD || 'SuperAdmin123!';

mkdirSync(SHOT_DIR, { recursive: true });
mkdirSync(join(ISO_DIR, 'uploads'), { recursive: true });
mkdirSync(join(ISO_DIR, 'media'), { recursive: true });

const results = [];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function check(name, ok, detail = '') {
  results.push({ name, status: ok ? 'PASS' : 'FAIL', detail: String(detail) });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`);
  if (!ok) throw new Error(`E2E check failed: ${name} (${detail})`);
}

async function waitFor(url, tries = 60) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url);
      if (r.ok || r.status === 401) return;
    } catch {}
    await sleep(500);
  }
  throw new Error(`Server did not become ready: ${url}`);
}

class Cdp {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve);
      this.ws.addEventListener('error', reject);
    });
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        msg.error ? reject(new Error(msg.error.message)) : resolve(msg.result);
      }
    });
  }
  async send(method, params = {}) {
    await this.ready;
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  async js(expression) {
    const r = await this.send('Runtime.evaluate', {
      expression,
      returnByValue: true,
      awaitPromise: true,
    });
    if (r.exceptionDetails) {
      throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    }
    return r.result?.value;
  }
  async nav(url, waitMs = 3500) {
    await this.send('Page.enable');
    await this.send('Page.navigate', { url });
    await sleep(waitMs);
  }
  async shot(name) {
    const { data } = await this.send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(SHOT_DIR, name), Buffer.from(data, 'base64'));
  }
  close() {
    try { this.ws.close(); } catch {}
  }
}

const FILL_AND_LOGIN = (email, password) => `
(() => {
  const setVal = (el, v) => {
    const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set;
    setter.call(el, v);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  };
  const inputs = [...document.querySelectorAll('input')];
  setVal(inputs.find(i => i.type === 'email') || inputs.find(i => i.type === 'text'), ${JSON.stringify(email)});
  setVal(inputs.find(i => i.type === 'password'), ${JSON.stringify(password)});
  [...document.querySelectorAll('button')].find(x => /continue|sign in|log in|login/i.test(x.innerText || '') && !x.disabled).click();
  return 'submitted';
})()`;

async function main() {
  const servers = [];
  if (!process.env.E2E_SKIP_START) {
    const isolatedEnv = {
      ...process.env,
      ENVIRONMENT: 'development',
      TESTING_MODE: 'false',
      REPOSITORY_BACKEND: 'memory',
      FIREBASE_CREDENTIALS_PATH: join(ISO_DIR, 'nonexistent-firebase.json'),
      FIREBASE_SERVICE_ACCOUNT_PATH: join(ISO_DIR, 'nonexistent-firebase.json'),
      IN_MEMORY_PERSIST: 'false',
      LOCAL_UPLOAD_DIR: join(ISO_DIR, 'uploads'),
      LOCAL_MEDIA_DIR: join(ISO_DIR, 'media'),
      SEED_ON_STARTUP: 'false',
      DEMO_SEEDING: 'false',
      MOCK_PROVIDERS: 'true',
    };
    const be = spawn(
      join(ROOT, 'Backend', 'venv_linux', 'bin', 'python3'),
      ['-m', 'uvicorn', 'main:app', '--port', String(BE_PORT)],
      { cwd: join(ROOT, 'Backend'), env: isolatedEnv, stdio: 'ignore', detached: true }
    );
    const fe = spawn(
      process.execPath,
      [join(ROOT, 'Frontend_Website', 'node_modules', 'vite', 'bin', 'vite.js'), '--port', String(FE_PORT), '--strictPort'],
      { cwd: join(ROOT, 'Frontend_Website'), stdio: 'ignore', detached: true }
    );
    servers.push(be, fe);
  }

  let chrome;
  let cdp;
  try {
    await Promise.all([waitFor(`${BE}/health`), waitFor(FE)]);

    const stamp = Date.now();
    const probeEmail = `e2e.gate.${stamp}@example.com`;
    const probePassword = 'E2eGatePass123!';
    const childEmail = `e2e.child.${stamp}@example.com`;
    const childPassword = 'E2eChildPass123!';
    const regBody = JSON.stringify({ email: probeEmail, password: probePassword, language: 'en' });

    const reg = await fetch(`${BE}/api/auth/register/parent/email`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: regBody,
    });
    check('isolated parent account registration (API)', reg.status === 201, `HTTP ${reg.status}`);

    const dup = await fetch(`${BE}/api/auth/register/parent/email`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: regBody,
    });
    check('duplicate parent registration rejected', dup.status === 400 || dup.status === 409, `HTTP ${dup.status}`);

    const port = 9223;
    chrome = spawn(
      CHROME,
      ['--headless=new', '--disable-gpu', '--no-sandbox',
       `--remote-debugging-port=${port}`, '--remote-allow-origins=*',
       '--window-size=1280,900', 'about:blank'],
      { stdio: 'ignore', detached: true }
    );
    await sleep(2500);
    const targets = await (await fetch(`http://localhost:${port}/json`)).json();
    const page = targets.find((t) => t.type === 'page');
    cdp = new Cdp(page.webSocketDebuggerUrl);

    // 1. Desktop landing + anonymous route guards
    await cdp.nav(FE, 5000);
    check('landing renders portal links', (await cdp.js("document.body.innerText.includes('Parent Login')")) === true);
    check('desktop has no horizontal overflow', (await cdp.js('document.documentElement.scrollWidth <= window.innerWidth')) === true);

    await cdp.nav(`${FE}/parent/dashboard`, 3500);
    check('anonymous /parent/dashboard redirects to login', (await cdp.js('location.pathname')) === '/login');
    await cdp.nav(`${FE}/student/dashboard`, 3500);
    check('anonymous /student/dashboard redirects to login', (await cdp.js('location.pathname')) === '/login');

    // 2. Invalid credentials stay on login and expose an error
    await cdp.nav(`${FE}/login?role=parent`, 4000);
    await cdp.js(FILL_AND_LOGIN(probeEmail, 'WrongPassword999!'));
    await sleep(3500);
    const invalidState = await cdp.js(`JSON.stringify({
      path: location.pathname,
      hasError: /invalid|incorrect|failed|error/i.test(document.body.innerText),
      hasToken: Object.keys(localStorage).some(k => k.includes('session')),
    })`);
    const inv = JSON.parse(invalidState);
    check('invalid password stays on /login with error and no session',
      inv.path === '/login' && inv.hasError && !inv.hasToken, JSON.stringify(inv));

    // 3. Valid parent login + honest empty state
    await cdp.nav(`${FE}/login?role=parent`, 3500);
    await cdp.js(FILL_AND_LOGIN(probeEmail, probePassword));
    await sleep(5000);
    check('UI login reaches parent dashboard', (await cdp.js('location.pathname')) === '/parent/dashboard');
    check('fresh parent shows no linked child (no demo substitution)',
      (await cdp.js("document.body.innerText.includes('No child linked')")) === true);

    // 4. Provision isolated child + verify persistence across page refresh
    const loginRes = await fetch(`${BE}/api/auth/login/email`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: probeEmail, password: probePassword }),
    });
    const { token: parentToken } = await loginRes.json();
    const childRes = await fetch(`${BE}/api/parent/children/create`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${parentToken}` },
      body: JSON.stringify({
        name: `E2E Child ${stamp}`,
        email: childEmail,
        age: 16,
        grade: 11,
        current_level: 'beginner',
        username: `e2e_child_${stamp}`,
        password: childPassword,
      }),
    });
    check('parent creates isolated child account (API)', childRes.status === 200 || childRes.status === 201, `HTTP ${childRes.status}`);
    await cdp.nav(`${FE}/parent/dashboard`, 5000);
    await cdp.shot('parent_dashboard_with_child.png');
    check('linked child persists after page refresh',
      (await cdp.js(`document.body.innerText.includes(${JSON.stringify(`E2E Child ${stamp}`)})`)) === true);

    // 5. Logout confirmation clears session and re-protects dashboard
    await cdp.js("[...document.querySelectorAll('button')].find(b => /logout/i.test(b.innerText))?.click()");
    await sleep(400);
    check('logout opens confirmation dialog',
      (await cdp.js("!!document.querySelector('[role=dialog][aria-label=\"Confirm logout\"]')")) === true);
    await cdp.js("[...document.querySelectorAll('[role=dialog] button')].find(b => /yes, logout/i.test(b.innerText))?.click()");
    await sleep(3500);
    await cdp.nav(`${FE}/parent/dashboard`, 3500);
    check('logged-out parent cannot reopen /parent/dashboard', (await cdp.js('location.pathname')) === '/login');

    // 6. Student UI login + refresh persistence + wrong-role SuperAdmin denial
    await cdp.nav(`${FE}/login?role=student`, 4000);
    await cdp.js(FILL_AND_LOGIN(childEmail, childPassword));
    await sleep(5000);
    check('student UI login reaches student dashboard', (await cdp.js('location.pathname')) === '/student/dashboard');
    await cdp.nav(`${FE}/student/dashboard`, 4500);
    check('student session survives page refresh', (await cdp.js('location.pathname')) === '/student/dashboard');

    await cdp.nav(`${FE}/superadmin/monitoring/tests`, 4000);
    const studentOnAdmin = await cdp.js('document.body.innerText');
    check('student session denied on SuperAdmin route',
      studentOnAdmin.includes('SuperAdmin Privileges Required') && !studentOnAdmin.includes('LIVE MONITORING ACTIVE'));

    // 7. Mobile 375px viewport — overflow, 44px drawer, Escape
    await cdp.send('Emulation.setDeviceMetricsOverride', { width: 375, height: 812, deviceScaleFactor: 1, mobile: true });
    await cdp.nav(`${FE}/student/dashboard`, 5000);
    check('mobile dashboard has no horizontal overflow',
      (await cdp.js('document.documentElement.scrollWidth <= window.innerWidth')) === true);
    const toggle = await cdp.js("JSON.stringify((() => { const b = document.querySelector('button[aria-controls=app-shell-sidebar]'); return { h: b?.getBoundingClientRect().height, expanded: b?.getAttribute('aria-expanded') }; })())");
    const t = JSON.parse(toggle);
    check('mobile drawer toggle is >=44px and collapsed', t.h >= 44 && t.expanded === 'false', `height=${t.h}px`);
    await cdp.js("document.querySelector('button[aria-controls=app-shell-sidebar]').click()");
    await sleep(400);
    check('drawer expands (aria-expanded=true)',
      (await cdp.js("document.querySelector('button[aria-controls=app-shell-sidebar]').getAttribute('aria-expanded')")) === 'true');
    await cdp.shot('mobile_drawer_open.png');
    await cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', key: 'Escape', code: 'Escape' });
    await sleep(400);
    check('Escape closes drawer (aria-expanded=false)',
      (await cdp.js("document.querySelector('button[aria-controls=app-shell-sidebar]').getAttribute('aria-expanded')")) === 'false');

    // 8. Reduced-motion emulation + visible keyboard focus
    await cdp.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
    const animDur = await cdp.js(`getComputedStyle(document.querySelector('.animate-pulse, .animate-spin, button')).animationDuration`);
    check('reduced-motion collapses CSS animations', parseFloat(animDur) <= 0.0001, `animationDuration=${animDur}`);
    await cdp.send('Emulation.setEmulatedMedia', { features: [] });
    const outline = await cdp.js("(() => { const b = document.querySelector('button'); b.focus(); return getComputedStyle(b).outlineStyle; })()");
    check('keyboard focus has a visible outline', outline === 'solid', `outline-style=${outline}`);

    // 9. SuperAdmin live monitoring feed
    await cdp.send('Emulation.setDeviceMetricsOverride', { width: 1280, height: 900, deviceScaleFactor: 1, mobile: false });
    await cdp.js('localStorage.clear()');
    await cdp.nav(`${FE}/superadmin/login`, 4000);
    await cdp.js(FILL_AND_LOGIN(ADMIN_EMAIL, ADMIN_PASSWORD));
    await sleep(5000);
    await cdp.nav(`${FE}/superadmin/monitoring/tests`, 7000);
    const adminText = await cdp.js('document.body.innerText');
    check('SuperAdmin monitoring shows live banner', adminText.includes('LIVE MONITORING ACTIVE'));
    check('SuperAdmin monitoring shows no blocked notice', !adminText.includes('NOT AVAILABLE YET'));
    await cdp.shot('superadmin_monitoring_live.png');
  } catch (err) {
    if (cdp) {
      try { await cdp.shot('failure_state.png'); } catch {}
    }
    throw err;
  } finally {
    cdp?.close();
    const stop = (proc) => new Promise((resolve) => {
      if (!proc || proc.exitCode !== null || proc.signalCode !== null) return resolve();
      proc.once('exit', resolve);
      try { process.kill(-proc.pid, 'SIGTERM'); } catch { try { proc.kill('SIGTERM'); } catch {} }
      setTimeout(() => { try { process.kill(-proc.pid, 'SIGKILL'); } catch {} resolve(); }, 4000);
    });
    await Promise.all([stop(chrome), ...servers.map(stop)]);
  }
}

const started = Date.now();
try {
  await main();
} catch (err) {
  check('suite completed without fatal error', false, err.message);
}
const report = {
  suite: 'browser-e2e-accessibility',
  environment: {
    node: process.version,
    frontend: FE,
    backend: BE,
    isolation: 'in-memory (no snapshot, no cloud Firestore, demo seeding off, TESTING_MODE=false, mock AI)',
  },
  durationMs: Date.now() - started,
  passed: results.filter((r) => r.status === 'PASS').length,
  failed: results.filter((r) => r.status === 'FAIL').length,
  results,
};
writeFileSync(join(OUT_DIR, 'browser_e2e_report.json'), JSON.stringify(report, null, 2) + '\n');
console.log(`\nE2E summary: ${report.passed} passed, ${report.failed} failed (${(report.durationMs / 1000).toFixed(1)}s)`);
process.exit(report.failed > 0 ? 1 : 0);
