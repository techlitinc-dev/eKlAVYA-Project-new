#!/usr/bin/env node
/**
 * Task 10.3 — SuperAdmin Portal Production-Like Browser E2E Suite
 *
 * Drives real headless Chrome over CDP (Node 22 built-in WebSocket) against
 * stacks launched via ./run.sh (waiting on /ready) and captures screenshots +
 * machine-readable results in artifacts/qa/superadmin/.
 *
 * Covers all 9 Task 10.3 steps:
 *  1. Boot via ./run.sh and wait for /ready (+ fresh-empty monitoring check first).
 *  2. /superadmin/login -> invalid password shows generic error, stays on login.
 *  3. Valid dev SuperAdmin login -> dashboard KPIs > 0 & storage backend label.
 *  4. Trigger POST /demo-session (student) via dashboard button -> toast + working student token.
 *  5. /superadmin/users -> search filter, grant_premium, parent gating 200, revoke_premium reverts.
 *  6. /superadmin/questions -> create LaTeX question -> CPYQB visible -> unpublish hides -> delete removes.
 *  7. /superadmin/monitoring/tests -> empty fresh store has zero sample rows; populated store shows rows + freshness.
 *  8. /superadmin/ai-settings -> toggle maintenance (503 MAINTENANCE_MODE), toggle off; lower free-turn cap -> Hermes 429.
 *  9. Logout -> protected /superadmin/* routes redirect back to /superadmin/login.
 */

import { spawn } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = join(ROOT, 'artifacts', 'qa', 'superadmin');
const ISO_DIR = join(OUT_DIR, '.isolated');

const BE_PORT = Number(process.env.E2E_SA_BACKEND_PORT || 8011);
const FE_PORT = Number(process.env.E2E_SA_FRONTEND_PORT || 3011);
const CDP_PORT = Number(process.env.E2E_SA_CDP_PORT || 9231);
const FE = `http://127.0.0.1:${FE_PORT}`;
const BE = `http://127.0.0.1:${BE_PORT}`;
const CHROME = process.env.CHROME_PATH || 'google-chrome';
const ADMIN_EMAIL = process.env.E2E_SUPERADMIN_EMAIL || 'admin@eklavya.ai';
const ADMIN_PASSWORD = process.env.E2E_SUPERADMIN_PASSWORD || 'SuperAdmin123!';

rmSync(ISO_DIR, { recursive: true, force: true });
mkdirSync(OUT_DIR, { recursive: true });
mkdirSync(join(ISO_DIR, 'uploads'), { recursive: true });
mkdirSync(join(ISO_DIR, 'media'), { recursive: true });

const results = [];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function check(name, ok, detail = '') {
  results.push({ name, status: ok ? 'PASS' : 'FAIL', detail: String(detail) });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`);
  if (!ok) {
    throw new Error(`E2E check failed: ${name}${detail ? ` (${detail})` : ''}`);
  }
}

async function waitForReady(url, tries = 80) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url);
      if (r.ok) return await r.json().catch(() => ({}));
    } catch {}
    await sleep(500);
  }
  throw new Error(`Server did not become ready at ${url}`);
}

class Cdp {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.ready = new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve, { once: true });
      this.ws.addEventListener('error', reject, { once: true });
    });
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(msg.error.message));
        else resolve(msg.result);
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
    const res = await this.send('Runtime.evaluate', {
      expression,
      returnByValue: true,
      awaitPromise: true,
    });
    if (res.exceptionDetails) {
      throw new Error(
        res.exceptionDetails.exception?.description ||
          res.exceptionDetails.text ||
          'Runtime evaluation error'
      );
    }
    return res.result?.value;
  }

  async nav(url, waitMs = 2500) {
    await this.send('Page.enable');
    await this.send('Page.navigate', { url });
    await sleep(waitMs);
  }

  async waitForCondition(expr, { timeoutMs = 12000, intervalMs = 250, label = expr } = {}) {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const ok = await this.js(expr);
      if (ok) return true;
      await sleep(intervalMs);
    }
    throw new Error(`Timed out waiting for condition: ${label}`);
  }

  async shot(filename) {
    const { data } = await this.send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(OUT_DIR, filename), Buffer.from(data, 'base64'));
  }

  close() {
    try {
      this.ws.close();
    } catch {}
  }
}

function startRunShStack(extraEnv) {
  const proc = spawn('bash', [join(ROOT, 'run.sh')], {
    cwd: ROOT,
    env: {
      ...process.env,
      BACKEND_PORT: String(BE_PORT),
      FRONTEND_PORT: String(FE_PORT),
      BACKEND_URL: BE,
      ENVIRONMENT: 'development',
      TESTING_MODE: 'false',
      REPOSITORY_BACKEND: 'memory',
      FIREBASE_CREDENTIALS_PATH: join(ISO_DIR, 'nonexistent-firebase.json'),
      FIREBASE_SERVICE_ACCOUNT_PATH: join(ISO_DIR, 'nonexistent-firebase.json'),
      IN_MEMORY_PERSIST: 'false',
      LOCAL_UPLOAD_DIR: join(ISO_DIR, 'uploads'),
      LOCAL_MEDIA_DIR: join(ISO_DIR, 'media'),
      MOCK_PROVIDERS: 'true',
      HERMES_MOCK: 'true',
      ...extraEnv,
    },
    stdio: 'ignore',
    detached: true,
  });
  return proc;
}

async function stopProcessGroup(proc) {
  if (!proc) return;
  await new Promise((resolve) => {
    if (proc.exitCode !== null || proc.signalCode !== null) return resolve();
    const timer = setTimeout(() => {
      try {
        process.kill(-proc.pid, 'SIGKILL');
      } catch {}
      resolve();
    }, 5000);
    proc.once('exit', () => {
      clearTimeout(timer);
      resolve();
    });
    try {
      process.kill(-proc.pid, 'SIGTERM');
    } catch {
      try {
        proc.kill('SIGTERM');
      } catch {}
      clearTimeout(timer);
      resolve();
    }
  });
}

async function launchChrome(uncaughtErrors, consoleErrors) {
  const chrome = spawn(
    CHROME,
    [
      '--headless=new',
      '--disable-gpu',
      '--no-sandbox',
      `--remote-debugging-port=${CDP_PORT}`,
      '--remote-allow-origins=*',
      '--window-size=1440,960',
      'about:blank',
    ],
    { stdio: 'ignore', detached: true }
  );
  await sleep(2200);
  const targets = await (await fetch(`http://127.0.0.1:${CDP_PORT}/json`)).json();
  const page = targets.find((t) => t.type === 'page');
  if (!page) throw new Error('Headless Chrome did not open a page target');
  const cdp = new Cdp(page.webSocketDebuggerUrl);
  await cdp.send('Runtime.enable');
  await cdp.send('Network.enable');
  cdp.ws.addEventListener('message', (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.method === 'Runtime.exceptionThrown') {
      const d = msg.params.exceptionDetails;
      uncaughtErrors.push(d.exception?.description || d.text || 'uncaught exception');
    }
    if (msg.method === 'Runtime.consoleAPICalled' && msg.params.type === 'error') {
      const txt = (msg.params.args || []).map((a) => a.value ?? a.description ?? '').join(' ');
      if (txt) consoleErrors.push(txt);
    }
  });
  return { chrome, cdp };
}

const LOGIN_FILL_AND_SUBMIT = (email, password) => `
(() => {
  const setVal = (el, val) => {
    const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set;
    setter.call(el, val);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  };
  const emailEl = document.querySelector('input[type="email"]');
  const passEl = document.querySelector('input[type="password"]');
  if (!emailEl || !passEl) throw new Error('SuperAdmin login inputs not rendered');
  setVal(emailEl, ${JSON.stringify(email)});
  setVal(passEl, ${JSON.stringify(password)});
  const btn = document.querySelector('button[type="submit"]') ||
    [...document.querySelectorAll('button')].find((b) => /sign in|login|access portal/i.test(b.innerText || ''));
  if (!btn) throw new Error('Login submit button not found');
  btn.click();
  return true;
})()`;

async function uiLoginSuperAdmin(cdp, email = ADMIN_EMAIL, password = ADMIN_PASSWORD) {
  await cdp.nav(`${FE}/superadmin/login`, 2000);
  await cdp.waitForCondition("Boolean(document.querySelector('input[type=\"email\"]'))", {
    label: 'login form ready',
  });
  await cdp.js(LOGIN_FILL_AND_SUBMIT(email, password));
  await cdp.waitForCondition(
    "location.pathname === '/superadmin/dashboard' && document.body.innerText.includes('Executive Telemetry Overview')",
    { timeoutMs: 15000, label: 'redirect to /superadmin/dashboard' }
  );
}

async function runFreshEmptyStoreCheck(uncaughtErrors, consoleErrors) {
  console.log('\n--- Phase A: Fresh Unseeded Store Check (DEMO_SEEDING=false) ---');
  let stack = null;
  let chrome = null;
  let cdp = null;
  try {
    stack = startRunShStack({
      DEMO_SEEDING: 'false',
      SEED_ON_STARTUP: 'false',
    });
    const readyPayload = await waitForReady(`${BE}/ready`);
    await waitForReady(FE);
    check(
      'Step 1a (fresh stack): ./run.sh booted and /ready responded 200',
      readyPayload?.status === 'ready' || Boolean(readyPayload),
      JSON.stringify(readyPayload).slice(0, 120)
    );

    ({ chrome, cdp } = await launchChrome(uncaughtErrors, consoleErrors));
    await uiLoginSuperAdmin(cdp);
    await cdp.nav(`${FE}/superadmin/monitoring/tests`, 2500);
    await cdp.waitForCondition(
      "document.body.innerText.includes('Diagnostic Tests Pipeline') && !document.body.innerText.includes('Loading')",
      { timeoutMs: 12000, label: 'fresh monitoring page loaded' }
    );
    const bodyText = await cdp.js('document.body.innerText');
    const rowCount = await cdp.js('document.querySelectorAll("table tbody tr").length');
    check(
      'Step 7 (fresh store): /superadmin/monitoring/tests renders zero sample rows when store is empty',
      bodyText.includes('showing 0 of 0 records') &&
        bodyText.includes('No diagnostic tests recorded') &&
        !bodyText.includes('Sample Diagnostic') &&
        rowCount <= 1, // either 0 data rows or single empty-state row
      `rowCount=${rowCount}`
    );
    await cdp.shot('00_fresh_monitoring_empty.png');
  } finally {
    cdp?.close();
    await stopProcessGroup(chrome);
    await stopProcessGroup(stack);
  }
}

async function main() {
  const uncaughtErrors = [];
  const consoleErrors = [];

  if (!process.env.E2E_SKIP_START) {
    await runFreshEmptyStoreCheck(uncaughtErrors, consoleErrors);
  }

  console.log('\n--- Phase B: Seeded ./run.sh Full SuperAdmin E2E Journey ---');
  let stack = null;
  let chrome = null;
  let cdp = null;

  try {
    if (!process.env.E2E_SKIP_START) {
      stack = startRunShStack({
        DEMO_SEEDING: 'true',
        SEED_ON_STARTUP: 'true',
      });
    }

    const readyRes = await waitForReady(`${BE}/ready`);
    await waitForReady(`${FE}/ready`);
    check(
      'Step 1: Stack started via ./run.sh and /ready returns 200',
      Boolean(readyRes),
      `${BE}/ready & ${FE}/ready reachable`
    );

    ({ chrome, cdp } = await launchChrome(uncaughtErrors, consoleErrors));

    // Step 2: /superadmin/login invalid password
    await cdp.nav(`${FE}/superadmin/login`, 2000);
    await cdp.waitForCondition("Boolean(document.querySelector('input[type=\"email\"]'))", {
      label: 'login inputs visible',
    });
    await cdp.js(LOGIN_FILL_AND_SUBMIT(ADMIN_EMAIL, 'WrongPassword999!'));
    await cdp.waitForCondition(
      "document.body.innerText.includes('Invalid administrator credentials')",
      { timeoutMs: 10000, label: 'generic 401 error displayed' }
    );
    const badLoginState = await cdp.js(
      "JSON.stringify({ path: location.pathname, hasSaToken: Boolean(localStorage.getItem('eklavya_superadmin_session')) })"
    );
    const bad = JSON.parse(badLoginState);
    check(
      'Step 2: Invalid SuperAdmin password shows generic error and creates no session',
      bad.path === '/superadmin/login' && !bad.hasSaToken,
      badLoginState
    );
    await cdp.shot('01_login_error.png');

    // Step 3: Valid dev SuperAdmin login -> dashboard KPI numbers > 0 & storage backend label
    await uiLoginSuperAdmin(cdp);
    await cdp.waitForCondition(
      "document.querySelector('[data-testid=\"kpi-strip\"]') && document.body.innerText.includes('Storage:')",
      { timeoutMs: 12000, label: 'dashboard telemetry loaded' }
    );
    await sleep(900); // allow KPI count-up animation to settle cleanly
    const dashMetrics = await cdp.js(`JSON.stringify((() => {
      const strip = document.querySelector('[data-testid="kpi-strip"]');
      const nums = [...strip.querySelectorAll('p.text-xl, p.xl\\\\:text-2xl')].map(el => Number((el.innerText || '').replace(/[^0-9]/g, '')) || 0);
      const storageMatch = document.body.innerText.match(/Storage:\\s*([^\\n]+)/);
      return { nums, positiveCount: nums.filter(n => n > 0).length, storageLabel: storageMatch ? storageMatch[1].trim() : null };
    })())`);
    const dm = JSON.parse(dashMetrics);
    check(
      'Step 3: SuperAdmin dashboard loads with seeded KPIs > 0 and storage backend label',
      dm.positiveCount >= 3 && Boolean(dm.storageLabel),
      `positiveKPIs=${dm.positiveCount}, storage=${dm.storageLabel}`
    );
    await cdp.shot('02_dashboard_overview.png');

    // Extract active SuperAdmin token from localStorage for API verification probes
    const adminToken = await cdp.js(
      "(() => { try { return JSON.parse(localStorage.getItem('eklavya_superadmin_session') || '{}').token || null; } catch { return null; } })()"
    );
    check('Step 3b: SuperAdmin JWT stored in localStorage session', Boolean(adminToken));

    // Step 4: Trigger POST /demo-session (student) via Dashboard button -> toast & working student endpoint
    await cdp.js(`(() => {
      const btn = [...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('1-Click Demo Student'));
      if (!btn) throw new Error('1-Click Demo Student button not found');
      btn.click();
    })()`);
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[role=\"status\"]')) && document.body.innerText.includes('Demo Student role activated')",
      { timeoutMs: 12000, label: 'demo student activation toast' }
    );
    await cdp.shot('03_demo_student_toast.png');
    const demoStudentSession = await cdp.js(
      "(() => { try { return JSON.parse(localStorage.getItem('eklavya_child_session') || '{}'); } catch { return {}; } })()"
    );
    const demoStudentToken = demoStudentSession?.token || null;
    const demoStudentId = demoStudentSession?.child_id || demoStudentSession?.student_id || 'child_demo_aarav';
    check('Step 4a: Demo student session token persisted by dashboard trigger', Boolean(demoStudentToken));
    const demoProbe = await fetch(`${BE}/api/hermes/entitlements`, {
      headers: { Authorization: `Bearer ${demoStudentToken}` },
    });
    check(
      'Step 4b: Demo student token authenticates real student endpoint (/api/hermes/entitlements)',
      demoProbe.status === 200,
      `HTTP ${demoProbe.status}`
    );

    // Step 5: Provision fresh Free parent + child via API, then test /superadmin/users UI filter & grant/revoke
    const stamp = Date.now();
    const fixtureEmail = `e2e.sa.parent.${stamp}@example.com`;
    const fixturePass = 'SaParentE2E123!';
    const fixtureChildEmail = `e2e.sa.child.${stamp}@example.com`;
    const fixtureChildPass = 'SaChildE2E123!';

    const regRes = await fetch(`${BE}/api/auth/register/parent/email`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: fixtureEmail, password: fixturePass, language: 'en' }),
    });
    check('Step 5 (setup): fixture parent registered', regRes.status === 201, `HTTP ${regRes.status}`);
    const pLoginJson = await (
      await fetch(`${BE}/api/auth/login/email`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: fixtureEmail, password: fixturePass }),
      })
    ).json();
    const fixtureParentToken = pLoginJson.token;
    const childCreateRes = await fetch(`${BE}/api/parent/children/create`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${fixtureParentToken}`,
      },
      body: JSON.stringify({
        name: `SA Child ${stamp}`,
        email: fixtureChildEmail,
        age: 16,
        grade: 11,
        current_level: 'beginner',
        username: `sa_child_${stamp}`,
        password: fixtureChildPass,
      }),
    });
    check(
      'Step 5 (setup): fixture child created cleanly',
      childCreateRes.status === 200 || childCreateRes.status === 201,
      `HTTP ${childCreateRes.status}`
    );
    const { child_id: fixtureChildId } = await childCreateRes.json();

    // Free probe must be 403 on parent weekly gated report
    const preWeekly = await fetch(`${BE}/api/hermes/parent/weekly?child_id=${fixtureChildId}`, {
      headers: { Authorization: `Bearer ${fixtureParentToken}` },
    });
    check('Step 5a: Free fixture parent initially blocked on premium gate (403)', preWeekly.status === 403);

    await cdp.nav(`${FE}/superadmin/users`, 2500);
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[data-testid=\"superadmin-users\"]')) && document.querySelectorAll('table tbody tr').length >= 1",
      { timeoutMs: 12000, label: 'users table loaded' }
    );
    const beforeFilterRows = await cdp.js('document.querySelectorAll("table tbody tr").length');
    await cdp.js(`(() => {
      const inp = document.querySelector('input[aria-label="Search users"]');
      const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp), 'value').set;
      setter.call(inp, ${JSON.stringify(fixtureEmail)});
      inp.dispatchEvent(new Event('input', { bubbles: true }));
      inp.form.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
    })()`);
    await cdp.waitForCondition(
      `document.body.innerText.includes(${JSON.stringify(fixtureEmail)}) && document.querySelectorAll('table tbody tr').length <= ${beforeFilterRows}`,
      { timeoutMs: 10000, label: 'users search filter applied' }
    );
    const filteredRows = await cdp.js('document.querySelectorAll("table tbody tr").length');
    check(
      'Step 5b: /superadmin/users search filter isolates matching parent row',
      filteredRows >= 1 && filteredRows <= beforeFilterRows,
      `rows ${beforeFilterRows} -> ${filteredRows}`
    );
    await cdp.shot('04_users_search_filtered.png');

    // Open Governance drawer on matching row -> Grant Premium -> Confirm
    await cdp.js(`(() => {
      const rows = [...document.querySelectorAll('table tbody tr')];
      const matchRow = rows.find((tr) => (tr.innerText || '').includes(${JSON.stringify(fixtureEmail)}));
      const manageBtn = matchRow?.querySelector('button');
      if (!manageBtn) throw new Error('Manage button not found on filtered parent row');
      manageBtn.click();
    })()`);
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Grant Premium'))",
      { timeoutMs: 8000, label: 'governance sheet opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Grant Premium')).click()"
    );
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Confirm Action'))",
      { timeoutMs: 8000, label: 'grant_premium confirm dialog opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Confirm Action')).click()"
    );
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[role=\"status\"]')) && document.body.innerText.includes('PREMIUM')",
      { timeoutMs: 10000, label: 'grant_premium completed' }
    );
    await cdp.shot('05_users_grant_premium.png');

    const postGrantEnt = await (
      await fetch(`${BE}/api/hermes/entitlements?child_id=${fixtureChildId}`, {
        headers: { Authorization: `Bearer ${fixtureParentToken}` },
      })
    ).json();
    const postGrantWeekly = await fetch(
      `${BE}/api/hermes/parent/weekly?child_id=${fixtureChildId}`,
      { headers: { Authorization: `Bearer ${fixtureParentToken}` } }
    );
    check(
      'Step 5c: grant_premium unlocks parent entitlements & gated report (200)',
      postGrantEnt.plan === 'premium' && postGrantWeekly.status === 200,
      `plan=${postGrantEnt.plan}, weeklyHTTP=${postGrantWeekly.status}`
    );

    // Revoke Premium via UI & confirm gating reverts
    await cdp.js(`(() => {
      const rows = [...document.querySelectorAll('table tbody tr')];
      const matchRow = rows.find((tr) => (tr.innerText || '').includes(${JSON.stringify(fixtureEmail)}));
      matchRow?.querySelector('button')?.click();
    })()`);
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Revoke Premium'))",
      { timeoutMs: 8000, label: 'revoke button visible' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Revoke Premium')).click()"
    );
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Confirm Action'))",
      { timeoutMs: 8000, label: 'revoke_premium confirm dialog opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Confirm Action')).click()"
    );
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[role=\"status\"]'))",
      { timeoutMs: 10000, label: 'revoke_premium toast visible' }
    );
    await sleep(600);
    const postRevokeEnt = await (
      await fetch(`${BE}/api/hermes/entitlements?child_id=${fixtureChildId}`, {
        headers: { Authorization: `Bearer ${fixtureParentToken}` },
      })
    ).json();
    const postRevokeWeekly = await fetch(
      `${BE}/api/hermes/parent/weekly?child_id=${fixtureChildId}`,
      { headers: { Authorization: `Bearer ${fixtureParentToken}` } }
    );
    check(
      'Step 5d: revoke_premium reverts parent gating back to free (403)',
      postRevokeEnt.plan === 'free' && postRevokeWeekly.status === 403,
      `plan=${postRevokeEnt.plan}, weeklyHTTP=${postRevokeWeekly.status}`
    );

    // Step 6: /superadmin/questions -> Create LaTeX Q -> CPYQB visible -> unpublish hides -> delete removes
    await cdp.nav(`${FE}/superadmin/questions`, 2500);
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[data-testid=\"superadmin-questions\"]')) && [...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('New Question'))",
      { timeoutMs: 12000, label: 'questions CMS loaded' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('New Question')).click()"
    );
    const uniqueChapter = `E2E Gauss ${stamp}`;
    const uniqueYear = 2042;
    const latexStatement = `E2E-${stamp}: Compute electric flux $\\\\Phi = \\\\oint \\\\vec{E}\\\\cdot d\\\\vec{A} = \\\\frac{q}{\\\\varepsilon_0}$.`;
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Create Question'))",
      { timeoutMs: 8000, label: 'question editor sheet opened' }
    );
    await cdp.js(`(() => {
      const setVal = (el, val) => {
        const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set;
        setter.call(el, String(val));
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
      };
      const sheet = document.querySelector('[role="dialog"]') || document.body;
      const byLabel = (text) => [...sheet.querySelectorAll('label')].find((l) => (l.innerText || '').includes(text));
      setVal(byLabel('Year').querySelector('input'), ${uniqueYear});
      setVal(byLabel('Chapter').querySelector('input'), ${JSON.stringify(uniqueChapter)});
      setVal(byLabel('Topic').querySelector('input'), 'Gauss Law Verification');
      const tas = [...sheet.querySelectorAll('textarea')];
      setVal(tas[0], ${JSON.stringify(latexStatement)});
      setVal(tas[1], 'Using Gauss theorem, total flux equals $q / \\\\varepsilon_0$.');
    })()`);
    await sleep(400);
    const hasKatex = await cdp.js("document.querySelectorAll('.katex').length > 0");
    check('Step 6a: Question editor renders live KaTeX preview for LaTeX formula', hasKatex === true);
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Create Question')).click()"
    );
    await cdp.waitForCondition(
      `document.body.innerText.includes(${JSON.stringify(uniqueChapter)})`,
      { timeoutMs: 12000, label: 'created question visible in CMS table' }
    );
    await cdp.shot('06_questions_created_latex.png');

    // Verify in student CPYQB endpoint (year=2042 isolates our newly created question cleanly)
    const cpyqbUrl = `${BE}/api/cpyqb/questions?examId=jee_main&subjectId=physics&years=${uniqueYear}&limit=50`;
    const cpyqbPub = await (
      await fetch(cpyqbUrl, { headers: { Authorization: `Bearer ${demoStudentToken}` } })
    ).json();
    const matchedQ = (cpyqbPub.questions || []).find((q) =>
      String(q.chapter || q.statementHtml || '').includes(uniqueChapter) ||
      String(q.statementHtml || '').includes(String(stamp))
    );
    check(
      'Step 6b: Published LaTeX question appears in student CPYQB listing',
      Boolean(matchedQ),
      `id=${matchedQ?.id}`
    );

    // Search in CMS for stamp to keep the created question row visible, then Unpublish
    await cdp.js(`(() => {
      const inp = document.querySelector('input[aria-label="Search questions"]');
      const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp), 'value').set;
      setter.call(inp, ${JSON.stringify(String(stamp))});
      inp.dispatchEvent(new Event('input', { bubbles: true }));
      inp.form.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
    })()`);
    await cdp.waitForCondition(
      `Boolean(document.querySelector('button[aria-label="Unpublish ${matchedQ.id}"]'))`,
      { timeoutMs: 10000, label: 'unpublish button rendered on filtered row' }
    );
    await cdp.js(`document.querySelector('button[aria-label="Unpublish ${matchedQ.id}"]').click()`);
    await cdp.waitForCondition(
      `Boolean(document.querySelector('button[aria-label="Publish ${matchedQ.id}"]'))`,
      { timeoutMs: 10000, label: 'question toggled to Unpublished' }
    );
    const cpyqbUnpub = await (
      await fetch(cpyqbUrl, { headers: { Authorization: `Bearer ${demoStudentToken}` } })
    ).json();
    const stillVisible = (cpyqbUnpub.questions || []).some((q) => q.id === matchedQ.id);
    check(
      'Step 6c: Unpublishing hides question from student CPYQB listing',
      stillVisible === false,
      `totalCount=${cpyqbUnpub.totalCount}`
    );

    // Delete question in CMS -> Confirm -> verify removed from bank
    await cdp.js(`document.querySelector('button[aria-label="Delete ${matchedQ.id}"]').click()`);
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Delete Permanently'))",
      { timeoutMs: 8000, label: 'delete confirmation dialog opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Delete Permanently')).click()"
    );
    await cdp.waitForCondition(
      `!document.querySelector('button[aria-label="Delete ${matchedQ.id}"]') && (document.body.innerText.includes('Deleted') || !document.querySelector('table')?.innerText.includes(${JSON.stringify(matchedQ.id)}))`,
      { timeoutMs: 10000, label: 'deleted question removed from CMS list' }
    );
    const adminCheckAfterDel = await (
      await fetch(`${BE}/api/superadmin/questions?search=${stamp}`, {
        headers: { Authorization: `Bearer ${adminToken}` },
      })
    ).json();
    check(
      'Step 6d: Deleting question removes it from CMS bank',
      (adminCheckAfterDel.total ?? (adminCheckAfterDel.items || []).length) === 0
    );
    await cdp.shot('07_questions_deleted.png');

    // Step 7 (populated store): ensure >= 1 diagnostic test exists, then check /superadmin/monitoring/tests
    const existingTests = await (
      await fetch(`${BE}/api/superadmin/tests`, {
        headers: { Authorization: `Bearer ${adminToken}` },
      })
    ).json();
    if ((existingTests.total ?? (existingTests.items || existingTests.tests || []).length) === 0) {
      const genRes = await fetch(`${BE}/api/diagnostic-test/generate`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${demoStudentToken}`,
        },
        body: JSON.stringify({ student_id: demoStudentId, exam_type: 'JEE_MAIN' }),
      });
      check(
        'Step 7 (setup): generated live diagnostic test when store had 0 tests',
        genRes.status === 200 || genRes.status === 201,
        `HTTP ${genRes.status}`
      );
    }
    await cdp.nav(`${FE}/superadmin/monitoring/tests`, 2500);
    await cdp.waitForCondition(
      "document.body.innerText.includes('LIVE MONITORING ACTIVE') && document.body.innerText.includes('updated ') && !document.body.innerText.includes('showing 0 of 0')",
      { timeoutMs: 12000, label: 'populated monitoring tests rows with freshness label' }
    );
    await cdp.shot('08_monitoring_tests_live.png');
    check(
      'Step 7 (populated store): /superadmin/monitoring/tests renders test rows + freshness label',
      true
    );

    // Step 8: /superadmin/ai-settings -> Maintenance ON (503) -> Maintenance OFF -> Free turn cap = 1 (429)
    await cdp.nav(`${FE}/superadmin/ai-settings`, 2500);
    await cdp.waitForCondition(
      "Boolean(document.querySelector('[data-testid=\"superadmin-ai-settings\"]'))",
      { timeoutMs: 12000, label: 'AI settings loaded' }
    );

    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Enable Maintenance Mode')).click()"
    );
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Activate Maintenance Mode'))",
      { timeoutMs: 8000, label: 'maintenance enable dialog opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Activate Maintenance Mode')).click()"
    );
    await cdp.waitForCondition(
      "document.body.innerText.includes('Maintenance: ACTIVE')",
      { timeoutMs: 10000, label: 'maintenance mode enabled banner' }
    );
    await cdp.shot('09_ai_settings_maintenance_on.png');

    // Wait >1s cache TTL for MaintenanceModeMiddleware(max_age_seconds=1.0)
    await sleep(1200);
    const maintProbe = await fetch(`${BE}/api/hermes/entitlements`, {
      headers: { Authorization: `Bearer ${demoStudentToken}` },
    });
    const maintJson = await maintProbe.json().catch(() => ({}));
    check(
      'Step 8a: Maintenance mode returns HTTP 503 MAINTENANCE_MODE to student endpoint',
      maintProbe.status === 503 && maintJson?.error?.code === 'MAINTENANCE_MODE',
      `HTTP ${maintProbe.status}, code=${maintJson?.error?.code}`
    );

    // Toggle maintenance OFF
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Disable Maintenance Mode')).click()"
    );
    await cdp.waitForCondition(
      "[...document.querySelectorAll('button')].some((b) => (b.innerText || '').includes('Restore Operations'))",
      { timeoutMs: 8000, label: 'maintenance disable dialog opened' }
    );
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Restore Operations')).click()"
    );
    await cdp.waitForCondition(
      "document.body.innerText.includes('Maintenance: Operational')",
      { timeoutMs: 10000, label: 'maintenance mode disabled' }
    );
    await sleep(1200);
    const restoredProbe = await fetch(`${BE}/api/hermes/entitlements`, {
      headers: { Authorization: `Bearer ${demoStudentToken}` },
    });
    check(
      'Step 8b: Toggling maintenance off restores student endpoints to 200',
      restoredProbe.status === 200,
      `HTTP ${restoredProbe.status}`
    );

    // Set Free Daily Chat Turns = 1 & Save Configuration
    await cdp.js(`(() => {
      const lbl = [...document.querySelectorAll('label')].find((l) => (l.innerText || '').includes('Free Daily Chat Turns'));
      const inp = lbl?.querySelector('input');
      if (!inp) throw new Error('Free Daily Chat Turns input not found');
      const setter = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp), 'value').set;
      setter.call(inp, '1');
      inp.dispatchEvent(new Event('input', { bubbles: true }));
      inp.dispatchEvent(new Event('change', { bubbles: true }));
    })()`);
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').includes('Save Configuration')).click()"
    );
    await cdp.waitForCondition(
      "document.body.innerText.includes('System configuration updated') || document.body.innerText.includes('updated successfully') || Boolean(document.querySelector('[role=\"status\"]'))",
      { timeoutMs: 10000, label: 'free daily turns saved' }
    );
    await cdp.shot('10_ai_settings_turn_cap_saved.png');

    // Login as fresh Free child and hit Hermes chat twice (turn 1 -> 200, turn 2 -> 429)
    const childLoginRes = await fetch(`${BE}/api/auth/login/child`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: fixtureChildEmail, password: fixtureChildPass }),
    });
    const childLoginJson = await childLoginRes.json().catch(() => ({}));
    const freeChildToken = childLoginJson.token;
    check(
      'Step 8c (setup): Free child logged in for Hermes cap test',
      Boolean(freeChildToken),
      `HTTP ${childLoginRes.status}`
    );

    const hermesTurn1 = await fetch(`${BE}/api/hermes/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${freeChildToken}`,
      },
      body: JSON.stringify({ message: 'Give me a hint on Gauss law' }),
    });
    const hermesTurn2 = await fetch(`${BE}/api/hermes/chat`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${freeChildToken}`,
      },
      body: JSON.stringify({ message: 'Follow-up turn 2 should exceed cap of 1' }),
    });
    check(
      'Step 8c: Hermes free-turn cap (1) enforces dynamically without restart (turn1=200, turn2=429)',
      hermesTurn1.status === 200 && hermesTurn2.status === 429,
      `turn1=${hermesTurn1.status}, turn2=${hermesTurn2.status}`
    );

    // Step 9: Logout -> protected /superadmin/* routes redirect back to /superadmin/login
    await cdp.js(
      "[...document.querySelectorAll('button')].find((b) => (b.innerText || '').trim() === 'Logout').click()"
    );
    await cdp.waitForCondition(
      "location.pathname === '/superadmin/login'",
      { timeoutMs: 10000, label: 'redirected to /superadmin/login after logout' }
    );
    for (const guardRoute of ['/superadmin/dashboard', '/superadmin/users', '/superadmin/ai-settings']) {
      await cdp.nav(`${FE}${guardRoute}`, 1800);
      await cdp.waitForCondition(
        "location.pathname === '/superadmin/login' || document.body.innerText.includes('SuperAdmin Privileges Required')",
        { timeoutMs: 8000, label: `guard redirect from ${guardRoute}` }
      );
      const afterGuardPath = await cdp.js('location.pathname');
      check(
        `Step 9: Logged-out access to ${guardRoute} redirects to /superadmin/login`,
        afterGuardPath === '/superadmin/login',
        `path=${afterGuardPath}`
      );
    }
    await cdp.shot('11_logged_out_redirect.png');

    check(
      'Zero uncaught browser exceptions & zero console errors across all E2E journeys',
      uncaughtErrors.length === 0 && consoleErrors.length === 0,
      `exceptions=${uncaughtErrors.length}, consoleErrors=${consoleErrors.length}`
    );
  } catch (err) {
    if (cdp) {
      try {
        await cdp.shot('failure_state.png');
      } catch {}
    }
    throw err;
  } finally {
    cdp?.close();
    await stopProcessGroup(chrome);
    await stopProcessGroup(stack);
  }
}

const startedAt = Date.now();
try {
  await main();
} catch (err) {
  check('Suite completed without fatal error', false, err.message);
}

const report = {
  suite: 'superadmin-portal-e2e-task-10-3',
  timestamp: new Date().toISOString(),
  durationMs: Date.now() - startedAt,
  endpoints: { frontend: FE, backend: BE },
  passed: results.filter((r) => r.status === 'PASS').length,
  failed: results.filter((r) => r.status === 'FAIL').length,
  results,
};
writeFileSync(join(OUT_DIR, 'e2e_report.json'), JSON.stringify(report, null, 2) + '\n');
console.log(`\nSuperAdmin E2E Summary: ${report.passed} passed, ${report.failed} failed (${(report.durationMs / 1000).toFixed(1)}s)`);
process.exit(report.failed > 0 ? 1 : 0);
