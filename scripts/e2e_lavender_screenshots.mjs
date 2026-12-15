#!/usr/bin/env node
/**
 * Captures soft-lavender glassmorphism UI screenshots across public, Student,
 * Parent, SuperAdmin, and Design System routes in isolated Chromium.
 *
 * Usage: node scripts/e2e_lavender_screenshots.mjs
 */
import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = join(ROOT, 'artifacts', 'qa', 'screenshots');
const ISO_DIR = join(ROOT, 'artifacts', 'qa', '.isolated_lavender');
const FE_PORT = Number(process.env.SHOT_FE_PORT || 3007);
const BE_PORT = Number(process.env.SHOT_BE_PORT || 8021);
const FE = `http://127.0.0.1:${FE_PORT}`;
const BE = `http://127.0.0.1:${BE_PORT}`;
const CHROME = process.env.CHROME_PATH || 'google-chrome';

mkdirSync(OUT_DIR, { recursive: true });
mkdirSync(ISO_DIR, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function waitFor(url, tries = 60) {
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url);
      if (r.ok) return;
    } catch {}
    await sleep(500);
  }
  throw new Error(`Server not ready: ${url}`);
}

let be, fe, chrome, ws;
const uncaught = [];

try {
  const env = {
    ...process.env,
    ENVIRONMENT: 'development',
    TESTING_MODE: 'false',
    REPOSITORY_BACKEND: 'memory',
    FIREBASE_CREDENTIALS_PATH: join(ISO_DIR, 'no-sa.json'),
    FIREBASE_SERVICE_ACCOUNT_PATH: join(ISO_DIR, 'no-sa.json'),
    IN_MEMORY_PERSIST: 'false',
    LOCAL_UPLOAD_DIR: join(ISO_DIR, 'uploads'),
    LOCAL_MEDIA_DIR: join(ISO_DIR, 'media'),
    SEED_ON_STARTUP: 'false',
    DEMO_SEEDING: 'false',
    MOCK_PROVIDERS: 'true',
    HERMES_MOCK: 'true',
  };
  be = spawn(join(ROOT, 'Backend', 'venv_linux', 'bin', 'python3'), ['-m', 'uvicorn', 'main:app', '--host', '127.0.0.1', '--port', String(BE_PORT), '--log-level', 'warning'], {
    cwd: join(ROOT, 'Backend'), env, stdio: 'ignore', detached: true,
  });
  fe = spawn(process.execPath, [join(ROOT, 'Frontend_Website', 'node_modules', 'vite', 'bin', 'vite.js'), '--port', String(FE_PORT), '--strictPort'], {
    cwd: join(ROOT, 'Frontend_Website'), env: { ...process.env, BACKEND_URL: BE }, stdio: 'ignore', detached: true,
  });
  await Promise.all([waitFor(`${BE}/health`), waitFor(FE)]);

  const stamp = Date.now();
  const pEmail = `lavender.parent.${stamp}@example.com`;
  const cEmail = `lavender.child.${stamp}@example.com`;
  const pPass = 'LavenderParent123!';
  const cPass = 'LavenderChild123!';

  await fetch(`${BE}/api/auth/register/parent/email`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: pEmail, password: pPass, language: 'en' }),
  });
  const pLogin = await (await fetch(`${BE}/api/auth/login/email`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: pEmail, password: pPass }),
  })).json();
  await fetch(`${BE}/api/parent/children/create`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${pLogin.token}` },
    body: JSON.stringify({ name: 'Aarav Lavanya', email: cEmail, age: 16, grade: 11, current_level: 'beginner', username: `lav_${stamp}`, password: cPass }),
  });

  chrome = spawn(CHROME, ['--headless=new', '--disable-gpu', '--no-sandbox', '--remote-debugging-port=9229', '--remote-allow-origins=*', '--window-size=1440,960', 'about:blank'], { stdio: 'ignore', detached: true });
  await sleep(2500);
  const targets = await (await fetch('http://127.0.0.1:9229/json')).json();
  ws = new WebSocket(targets.find((t) => t.type === 'page').webSocketDebuggerUrl);
  await new Promise((r) => ws.addEventListener('open', r, { once: true }));
  let id = 0;
  const pend = new Map();
  ws.addEventListener('message', (ev) => {
    const m = JSON.parse(ev.data);
    if (m.id && pend.has(m.id)) { pend.get(m.id)(m.result); pend.delete(m.id); }
    if (m.method === 'Runtime.exceptionThrown') uncaught.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
  });
  const send = (method, params = {}) => new Promise((r) => { const i = ++id; pend.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
  const js = async (expr) => {
    const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
    if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
    return r.result?.value;
  };
  const nav = async (path, ms = 3800) => { await send('Page.navigate', { url: `${FE}${path}` }); await sleep(ms); };
  const shot = async (name) => {
    await js('window.scrollTo(0, 0)');
    await sleep(250);
    const res = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(OUT_DIR, `luxury_${name}.png`), Buffer.from(res.data, 'base64'));
    console.log(`saved luxury_${name}.png`);
  };
  const setInput = (sel, v) => `(() => { const el = document.querySelector(${JSON.stringify(sel)}); const s = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set; s.call(el, ${JSON.stringify(v)}); el.dispatchEvent(new Event('input', { bubbles: true })); })()`;
  const clickText = (txt) => `(() => { const b = [...document.querySelectorAll('button')].find(x => (x.innerText || '').includes(${JSON.stringify(txt)}) && !x.disabled); if (!b) throw new Error('button not found: ${txt}'); b.click(); })()`;

  await send('Runtime.enable');
  await send('Page.enable');

  await nav('/', 4200);
  await shot('lavender_01_landing');
  await nav('/login?role=student', 3200);
  await shot('lavender_02_login');
  await nav('/register', 3200);
  await shot('lavender_03_register');
  await js(clickText('Verify'));
  await sleep(800);
  await shot('lavender_03b_verify_otp');

  await nav('/login?role=student', 3200);
  await js(setInput('input[type=email]', cEmail));
  await js(setInput('input[type=password]', cPass));
  await js(clickText('Continue'));
  await sleep(4500);
  await nav('/student/dashboard', 4200);
  await shot('lavender_04_student_dashboard');
  await nav('/student/mentor', 4200);
  await shot('lavender_05_student_mentor');
  await nav('/student/subscription', 4200);
  await shot('lavender_06_student_subscription');
  await nav('/student/revision', 4200);
  await shot('lavender_06b_student_revision');
  await js(clickText('Logout'));
  await sleep(700);
  await shot('lavender_06c_logout_modal');
  await js(`(() => { const b = [...document.querySelectorAll('button')].find(x => (x.innerText || '').trim() === 'Cancel'); if (b) b.click(); })()`);
  await sleep(400);
  await nav('/design-system', 3800);
  await shot('lavender_07_design_system');

  await js('localStorage.clear()');
  await nav('/login?role=parent', 3200);
  await js(setInput('input[type=email]', pEmail));
  await js(setInput('input[type=password]', pPass));
  await js(clickText('Continue'));
  await sleep(4500);
  await nav('/parent/dashboard', 4200);
  await shot('lavender_08_parent_dashboard');

  await js('localStorage.clear()');
  await nav('/superadmin/login', 3200);
  await js(setInput('input[type=email]', 'admin@eklavya.ai'));
  await js(setInput('input[type=password]', 'SuperAdmin123!'));
  await js(clickText('Sign in to SuperAdmin'));
  await sleep(4500);
  await nav('/superadmin/dashboard', 4200);
  await shot('lavender_09_superadmin_dashboard');

  await send('Emulation.setDeviceMetricsOverride', { width: 375, height: 812, deviceScaleFactor: 2, mobile: true });
  await js('localStorage.clear()');
  await nav('/login?role=student', 3200);
  await shot('lavender_10_mobile_login');
  await js(setInput('input[type=email]', cEmail));
  await js(setInput('input[type=password]', cPass));
  await js(clickText('Continue'));
  await sleep(4500);
  await nav('/student/dashboard', 4200);
  await shot('lavender_12_mobile_student_dashboard');
  await js('localStorage.clear()');
  await nav('/login?role=parent', 3200);
  await js(setInput('input[type=email]', pEmail));
  await js(setInput('input[type=password]', pPass));
  await js(clickText('Continue'));
  await sleep(4500);
  await shot('lavender_11_mobile_parent_dashboard');
  await send('Emulation.clearDeviceMetricsOverride');

  if (uncaught.length > 0) throw new Error(`Uncaught exceptions: ${uncaught[0]}`);
  console.log('All lavender screenshots captured with zero uncaught exceptions.');
} finally {
  try { ws?.close(); } catch {}
  const stop = (p) => new Promise((resolve) => {
    if (!p || p.exitCode !== null || p.signalCode !== null) return resolve();
    p.once('exit', resolve);
    try { process.kill(-p.pid, 'SIGTERM'); } catch { try { p.kill('SIGTERM'); } catch {} }
    setTimeout(() => { try { process.kill(-p.pid, 'SIGKILL'); } catch {} resolve(); }, 3000);
  });
  await Promise.all([stop(chrome), stop(be), stop(fe)]);
}
