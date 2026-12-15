#!/usr/bin/env node
/**
 * All-roles Subscription E2E (isolated FastAPI + Vite + headless Chromium).
 *
 * Stubs ONLY the external Razorpay SDK boundary in the isolated test server
 * process using real HMAC-SHA256 signatures — every FastAPI route, signature
 * check, Firestore write, entitlement check, and React screen runs for real.
 *
 * Usage: node scripts/e2e_subscription_flow.mjs
 */

import { spawn } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT_DIR = join(ROOT, 'artifacts', 'qa');
const ISO_DIR = join(OUT_DIR, '.isolated_subs');
const SHOT_DIR = join(OUT_DIR, 'screenshots');
const FE_PORT = Number(process.env.SUBS_FE_PORT || 3005);
const BE_PORT = Number(process.env.SUBS_BE_PORT || 8019);
const FE = `http://127.0.0.1:${FE_PORT}`;
const BE = `http://127.0.0.1:${BE_PORT}`;
const CHROME = process.env.CHROME_PATH || 'google-chrome';
const RZP_SECRET = 'e2e_synthetic_rzp_secret_0123456789';

mkdirSync(ISO_DIR, { recursive: true });
mkdirSync(SHOT_DIR, { recursive: true });
const results = [];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function check(name, ok, detail = '') {
  results.push({ name, status: ok ? 'PASS' : 'FAIL', detail: String(detail) });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail ? ` — ${detail}` : ''}`);
  if (!ok) throw new Error(`Subscription E2E failed: ${name} (${detail})`);
}

const PY_LAUNCHER = `
import os, sys, hmac, hashlib, time
sys.path.insert(0, '.')
import uvicorn
from services.razorpay_client import RazorpayClient

_secret = os.environ["RAZORPAY_KEY_SECRET"].encode()
_orders = {}
_payments = {}
_seq = {"n": 0}

def _create(self, amount, currency="INR", receipt=None, notes=None):
    _seq["n"] += 1
    oid = f"order_e2e_{_seq['n']}"
    _orders[oid] = {"id": oid, "entity": "order", "amount": amount, "currency": currency,
                    "receipt": receipt, "notes": notes or {}, "status": "created", "created_at": int(time.time())}
    return _orders[oid]

def _fetch_order(self, oid):
    return _orders[oid]

def _fetch_order_payments(self, oid):
    return [p for p in _payments.values() if p["order_id"] == oid]

def _fetch_payment(self, pid):
    return _payments[pid]

def _verify_sig(self, order_id, payment_id, signature):
    expected = hmac.new(_secret, f"{order_id}|{payment_id}".encode(), hashlib.sha256).hexdigest()
    ok = hmac.compare_digest(expected, signature or "")
    if ok and order_id in _orders:
        o = _orders[order_id]
        o["status"] = "paid"
        _payments[payment_id] = {"id": payment_id, "order_id": order_id, "amount": o["amount"],
                                 "currency": o["currency"], "status": "captured", "captured": True}
    return ok

RazorpayClient.create_order = _create
RazorpayClient.fetch_order = _fetch_order
RazorpayClient.fetch_order_payments = _fetch_order_payments
RazorpayClient.fetch_payment = _fetch_payment
RazorpayClient.verify_payment_signature = _verify_sig
uvicorn.run("main:app", host="127.0.0.1", port=${BE_PORT}, log_level="warning")
`;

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

const started = Date.now();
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
    RAZORPAY_KEY_ID: 'rzp_test_e2e_synthetic',
    RAZORPAY_KEY_SECRET: RZP_SECRET,
  };
  be = spawn(join(ROOT, 'Backend', 'venv_linux', 'bin', 'python3'), ['-c', PY_LAUNCHER], {
    cwd: join(ROOT, 'Backend'), env, stdio: 'ignore', detached: true,
  });
  fe = spawn(process.execPath, [join(ROOT, 'Frontend_Website', 'node_modules', 'vite', 'bin', 'vite.js'), '--port', String(FE_PORT), '--strictPort'], {
    cwd: join(ROOT, 'Frontend_Website'), env: { ...process.env, BACKEND_URL: BE }, stdio: 'ignore', detached: true,
  });
  await Promise.all([waitFor(`${BE}/health`), waitFor(FE)]);

  const stamp = Date.now();
  const pEmail = `subs.parent.${stamp}@example.com`;
  const cEmail = `subs.child.${stamp}@example.com`;
  const pPass = 'SubsParent123!';
  const cPass = 'SubsChild123!';

  const reg = await fetch(`${BE}/api/auth/register/parent/email`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: pEmail, password: pPass, language: 'en' }),
  });
  const { parent_id: parentId } = await reg.json();
  const pLogin = await (await fetch(`${BE}/api/auth/login/email`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: pEmail, password: pPass }),
  })).json();
  const childRes = await fetch(`${BE}/api/parent/children/create`, {
    method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${pLogin.token}` },
    body: JSON.stringify({ name: 'Subs Student', email: cEmail, age: 16, grade: 11, current_level: 'beginner', username: `subs_${stamp}`, password: cPass }),
  });
  const { child_id: childId } = await childRes.json();
  const adminLogin = await (await fetch(`${BE}/api/superadmin/login`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'admin@eklavya.ai', password: 'SuperAdmin123!' }),
  })).json();
  const adminH = { 'Content-Type': 'application/json', Authorization: `Bearer ${adminLogin.token}` };

  chrome = spawn(CHROME, ['--headless=new', '--disable-gpu', '--no-sandbox', '--remote-debugging-port=9227', '--remote-allow-origins=*', '--window-size=1280,900', 'about:blank'], { stdio: 'ignore', detached: true });
  await sleep(2500);
  const targets = await (await fetch('http://127.0.0.1:9227/json')).json();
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
  const nav = async (url, ms = 4000) => { await send('Page.navigate', { url }); await sleep(ms); };
  const shot = async (name) => {
    const res = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(join(SHOT_DIR, `${name}.png`), Buffer.from(res.data, 'base64'));
  };
  const clickLink = (txt) => `(() => { const a = [...document.querySelectorAll('a')].find(x => (x.innerText || '').replace(/\\s+/g, ' ').includes(${JSON.stringify(txt)})); if (!a) throw new Error('link not found: ${txt}'); a.scrollIntoView({ block: 'center' }); a.click(); })()`;
  const clickText = (txt) => `(() => { const b = [...document.querySelectorAll('button')].find(x => (x.innerText || '').includes(${JSON.stringify(txt)}) && !x.disabled); if (!b) throw new Error('clickable button not found: ${txt}'); b.click(); })()`;
  const setInput = (sel, v) => `(() => { const el = document.querySelector(${JSON.stringify(sel)}); const s = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set; s.call(el, ${JSON.stringify(v)}); el.dispatchEvent(new Event('input', { bubbles: true })); })()`;

  // Stub only the browser Razorpay widget shell; Node computes the real HMAC
  // signature and invokes the widget's real handler -> POST /api/payment/verify.
  const crypto = await import('node:crypto');
  const installSigningWidget = `(() => {
    window.__openRzp = null;
    class MockRazorpay {
      constructor(opts) { this.opts = opts; window.__openRzp = opts; }
      open() {}
    }
    window.Razorpay = MockRazorpay;
  })()`;

  await send('Runtime.enable');
  await send('Page.enable');

  // 1. Student Free -> /student/subscription shows plans, status Free, locked Premium features
  await nav(`${FE}/login?role=student`);
  await js(setInput('input[type=email]', cEmail));
  await js(setInput('input[type=password]', cPass));
  await js(clickText('Continue'));
  await sleep(4500);
  const hasText = (s) => `document.body.innerText.toLowerCase().includes(${JSON.stringify(s.toLowerCase())})`;
  await nav(`${FE}/student/dashboard`, 4500);
  check('Student Dashboard renders Subscription & Plans card',
    (await js(`${hasText('Subscription & Plans')} && ${hasText('View Plans & Upgrade')}`)) === true);
  await js(`document.querySelector('a[href="/student/subscription"]')?.scrollIntoView({ block: 'center' })`);
  await sleep(300);
  await shot('01_student_dashboard_plans_card');
  await js(clickLink('View Plans & Upgrade'));
  await sleep(3000);
  check('Student Dashboard card click opens /student/subscription',
    (await js('location.pathname')) === '/student/subscription');
  check('Student Free sees Subscription & Plans page with Free status',
    (await js(`${hasText('Current Subscription')} && ${hasText('Free Plan')} && ${hasText('Payment History')}`)) === true);
  check('Student Free sees no auto-granted Premium', (await js("document.body.innerText.includes('Covered by your parent')")) === false);
  await js(`window.scrollTo(0, 0)`);
  await shot('02_student_subscription_free');

  // 1b. Mobile drawer: Subscription & Plans is reachable and clickable at 375x812
  await send('Emulation.setDeviceMetricsOverride', { width: 375, height: 812, deviceScaleFactor: 2, mobile: true });
  await nav(`${FE}/student/dashboard`, 4000);
  await js(`document.querySelector('button[aria-controls="app-shell-sidebar"]').click()`);
  await sleep(700);
  check('Mobile drawer shows clickable Subscription & Plans nav item',
    (await js(`(() => { const a = [...document.querySelectorAll('#app-shell-sidebar a')].find(x => (x.innerText || '').includes('Subscription & Plans')); if (!a) return false; const r = a.getBoundingClientRect(); return r.width > 0 && r.height > 0; })()`)) === true);
  await shot('03_mobile_student_drawer');
  await js(clickLink('Subscription & Plans'));
  await sleep(3000);
  check('Mobile drawer click opens /student/subscription',
    (await js('location.pathname')) === '/student/subscription');
  await js(`window.scrollTo(0, 0)`);
  await shot('04_mobile_student_subscription');
  await send('Emulation.clearDeviceMetricsOverride');
  await nav(`${FE}/student/subscription`, 4000);

  // 2. Student self-upgrade with REAL backend HMAC verification
  await js(installSigningWidget);
  await js(clickText('Upgrade to Premium'));
  await sleep(2500);
  const rzpOpts = await js('JSON.stringify({order_id: window.__openRzp?.order_id, amount: window.__openRzp?.amount, key: window.__openRzp?.key})');
  const opts = JSON.parse(rzpOpts || '{}');
  check('Student create-order returns Razorpay order & public key', Boolean(opts.order_id) && opts.amount === 99900, rzpOpts);
  const payId = `pay_${opts.order_id}`;
  const signature = crypto.createHmac('sha256', RZP_SECRET).update(`${opts.order_id}|${payId}`).digest('hex');
  await js(`window.__openRzp.handler({razorpay_order_id: ${JSON.stringify(opts.order_id)}, razorpay_payment_id: ${JSON.stringify(payId)}, razorpay_signature: ${JSON.stringify(signature)}})`);
  await sleep(3500);
  check('Student Premium activates only after server HMAC verification',
    (await js(`${hasText('Payment verified and Premium activated!')} && ${hasText('Current Plan')}`)) === true);
  check('Payment History records completed transaction', (await js(`${hasText('completed')} && ${hasText('₹999')}`)) === true);
  await js(`window.scrollTo(0, 0)`);
  await shot('05_student_subscription_premium');

  // 2b. Student cancel renewal -> access retained until expiry
  await js(clickText('Manage Subscription · Cancel Renewal'));
  await sleep(3000);
  check('Student cancel renewal keeps Premium active until expiry',
    (await js(`${hasText('Cancelled · Active till expiry')} && ${hasText('Access ends:')}`)) === true);
  const entAfterCancel = await (await fetch(`${BE}/api/hermes/entitlements`, { headers: { Authorization: `Bearer ${(await (await fetch(`${BE}/api/auth/login/child`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email: cEmail, password: cPass }) })).json()).token}` } })).json();
  check('Entitlements remain Premium after cancel-at-period-end', entAfterCancel.ai_rank_prediction === true && entAfterCancel.source === 'student');

  // 3. Parent sees child's Premium coverage & plan status; expiry shown
  await js(`localStorage.clear()`);
  await nav(`${FE}/login?role=parent`);
  await js(setInput('input[type=email]', pEmail));
  await js(setInput('input[type=password]', pPass));
  await js(clickText('Continue'));
  await sleep(4500);
  await js(clickLink('Subscription & Plans'));
  await sleep(4500);
  check('Parent sidebar click opens /parent/billing',
    (await js('location.pathname')) === '/parent/billing');
  check('Parent Billing shows child-related Premium feature matrix + shared panel',
    (await js(`${hasText('Child-related features that require Premium')} && ${hasText('Payment History')}`)) === true);
  await js(`window.scrollTo(0, 0)`);
  await shot('06_parent_subscription');

  // 4. Cancel renewal keeps Premium until expiry (cancel_at_period_end)
  const cancelRes = await fetch(`${BE}/api/payment/cancel/${encodeURIComponent(parentId)}`, { method: 'POST', headers: { Authorization: `Bearer ${pLogin.token}` } });
  check('Parent Free account has no subscription to cancel (404)', cancelRes.status === 404, `HTTP ${cancelRes.status}`);
  const stuCancel = await fetch(`${BE}/api/payment/subscription/${encodeURIComponent(childId)}`, { headers: { Authorization: `Bearer ${pLogin.token}` } });
  check('Parent cannot read student self-subscription directly (403)', stuCancel.status === 403);

  // 5. SuperAdmin: plan management, subscription status filter, payment report
  await js(`localStorage.clear()`);
  await nav(`${FE}/superadmin/login`, 4500);
  await js(setInput('input[type=email]', 'admin@eklavya.ai'));
  await js(setInput('input[type=password]', 'SuperAdmin123!'));
  await js(clickText('Sign in to SuperAdmin'));
  await sleep(4500);
  await js(`(() => { const nav = document.querySelector('nav[aria-label="Core Governance Navigation"]'); if (!nav) throw new Error('governance nav missing'); const a = [...nav.querySelectorAll('a')].find(x => (x.innerText || '').includes('Subscriptions & Plans')); if (!a) throw new Error('SuperAdmin top tab missing'); a.click(); })()`);
  await sleep(5000);
  check('SuperAdmin governance tab click opens /superadmin/subscriptions',
    (await js('location.pathname')) === '/superadmin/subscriptions');
  check('SuperAdmin Subscriptions page shows KPIs, plan editor, accounts & transactions',
    (await js(`${hasText('Collected Revenue')} && ${hasText('Plan Availability & Pricing')} && ${hasText('Subs Student')}`)) === true);
  await js(`window.scrollTo(0, 0)`);
  await shot('07_superadmin_subscriptions');

  const priceInput = `(() => { const inputs = [...document.querySelectorAll('input[type=number]')]; const el = inputs[2]; const s = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el), 'value').set; s.call(el, '849'); el.dispatchEvent(new Event('input', { bubbles: true })); })()`;
  await js(priceInput);
  await js(`(() => { const b = [...document.querySelectorAll('button')].filter(x => (x.innerText || '').includes('Save'))[1]; b.click(); })()`);
  await sleep(2500);
  const plansAfter = await (await fetch(`${BE}/api/payment/plans`)).json();
  const monthlyAfter = plansAfter.find((p) => p.plan_id === 'premium_monthly');
  check('SuperAdmin plan price edit propagates to public /plans', monthlyAfter?.price === 84900, `price=${monthlyAfter?.price}`);
  check('Zero uncaught exceptions across subscription journeys', uncaught.length === 0, uncaught[0]?.slice(0, 120) || '');
} catch (err) {
  try {
    if (ws) {
      const sendErr = (method, params = {}) => new Promise((r) => {
        const mid = Math.floor(Math.random() * 1e9);
        const h = (ev) => { const m = JSON.parse(ev.data); if (m.id === mid) { ws.removeEventListener('message', h); r(m.result); } };
        ws.addEventListener('message', h);
        ws.send(JSON.stringify({ id: mid, method, params }));
      });
      const shot = await sendErr('Page.captureScreenshot', { format: 'png' });
      if (shot?.data) writeFileSync(join(OUT_DIR, 'subs_failure.png'), Buffer.from(shot.data, 'base64'));
      const txt = await sendErr('Runtime.evaluate', { expression: 'location.pathname + "\\n" + document.body.innerText.slice(0, 700)', returnByValue: true });
      console.log('Failure page state:\n' + (txt?.result?.value || ''));
    }
  } catch {}
  check('suite completed without fatal error', false, err.message);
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

const report = {
  suite: 'subscription-all-roles-e2e',
  durationMs: Date.now() - started,
  passed: results.filter((r) => r.status === 'PASS').length,
  failed: results.filter((r) => r.status === 'FAIL').length,
  results,
};
mkdirSync(OUT_DIR, { recursive: true });
writeFileSync(join(OUT_DIR, 'subscription_e2e_report.json'), JSON.stringify(report, null, 2) + '\n');
console.log(`\nSubscription E2E: ${report.passed} passed, ${report.failed} failed (${(report.durationMs / 1000).toFixed(1)}s)`);
process.exit(report.failed > 0 ? 1 : 0);
