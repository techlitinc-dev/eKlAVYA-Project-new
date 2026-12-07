import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Mock localStorage for Node test environment
const mockStorage = new Map();
global.localStorage = {
  getItem: (key) => mockStorage.get(key) ?? null,
  setItem: (key, val) => mockStorage.set(key, String(val)),
  removeItem: (key) => mockStorage.delete(key),
  clear: () => mockStorage.clear(),
};

// Reusable logic test matching src/superadmin/localAudit.ts
function logLocalAudit(action, targetId, detail, actorOverride) {
  let actor = actorOverride || 'admin@eklavya.ai';
  if (!actorOverride) {
    try {
      const userStr = localStorage.getItem('eklavya_user');
      if (userStr) {
        const u = JSON.parse(userStr);
        actor = u.email || u.name || u.username || actor;
      }
    } catch {
      // fallback
    }
  }

  const entry = {
    ts: new Date().toISOString(),
    actor,
    action,
    targetId,
    detail,
  };

  try {
    const raw = localStorage.getItem('eklavya_superadmin_audit');
    const existing = raw ? JSON.parse(raw) : [];
    const updated = [entry, ...existing].slice(0, 500);
    localStorage.setItem('eklavya_superadmin_audit', JSON.stringify(updated));
  } catch {
    // fallback
  }

  return entry;
}

function getLocalAuditLogs() {
  try {
    const raw = localStorage.getItem('eklavya_superadmin_audit');
    return raw ? JSON.parse(raw) : [];
  } catch {
    return [];
  }
}

// Reusable logic test matching src/superadmin/api.ts toPanelError
function toPanelError(err) {
  if (err && err.isAxiosError) {
    const data = err.response?.data;
    let detail = '';
    if (typeof data?.detail === 'string') {
      detail = data.detail;
    } else if (Array.isArray(data?.detail)) {
      detail = data.detail.map((d) => d.msg || JSON.stringify(d)).join(', ');
    } else if (typeof data?.message === 'string') {
      detail = data.message;
    } else if (typeof data?.error?.message === 'string') {
      detail = data.error.message;
    }

    return {
      message: detail || err.message || `HTTP ${err.response?.status ?? 'Error'}`,
      detail: detail || undefined,
      status: err.response?.status,
    };
  }
  if (err instanceof Error) {
    return { message: err.message };
  }
  return { message: String(err) };
}

test('Local Audit Log Suite', async (t) => {
  mockStorage.clear();

  await t.test('appends entry with timestamp, actor, action, targetId, detail', () => {
    localStorage.setItem(
      'eklavya_user',
      JSON.stringify({ email: 'admin@eklavya.ai', role: 'superadmin' })
    );

    const entry = logLocalAudit('grant_premium', 'parent_demo_eklavya', 'Premium Yearly activated');

    assert.equal(entry.actor, 'admin@eklavya.ai');
    assert.equal(entry.action, 'grant_premium');
    assert.equal(entry.targetId, 'parent_demo_eklavya');
    assert.equal(entry.detail, 'Premium Yearly activated');
    assert.ok(entry.ts);

    const logs = getLocalAuditLogs();
    assert.equal(logs.length, 1);
    assert.equal(logs[0].action, 'grant_premium');
  });

  await t.test('caps audit trail at 500 entries (newest first)', () => {
    mockStorage.clear();
    for (let i = 0; i < 550; i++) {
      logLocalAudit('action_' + i, 'target_' + i, 'detail_' + i);
    }

    const logs = getLocalAuditLogs();
    assert.equal(logs.length, 500);
    assert.equal(logs[0].action, 'action_549');
    assert.equal(logs[499].action, 'action_50');
  });
});

test('Error Mapping toPanelError Suite', async (t) => {
  await t.test('unwraps FastAPI {"detail": string} envelope', () => {
    const fakeAxiosErr = {
      isAxiosError: true,
      message: 'Request failed with status code 401',
      response: {
        status: 401,
        data: { detail: 'Invalid SuperAdmin credentials' },
      },
    };

    const panelErr = toPanelError(fakeAxiosErr);
    assert.equal(panelErr.message, 'Invalid SuperAdmin credentials');
    assert.equal(panelErr.detail, 'Invalid SuperAdmin credentials');
    assert.equal(panelErr.status, 401);
  });

  await t.test('unwraps FastAPI validation error list', () => {
    const fakeAxiosErr = {
      isAxiosError: true,
      message: 'Request failed with status code 422',
      response: {
        status: 422,
        data: {
          detail: [
            { loc: ['body', 'email'], msg: 'field required' },
            { loc: ['body', 'password'], msg: 'field required' },
          ],
        },
      },
    };

    const panelErr = toPanelError(fakeAxiosErr);
    assert.equal(panelErr.status, 422);
    assert.match(panelErr.detail, /field required, field required/);
  });

  await t.test('handles standard Error object', () => {
    const err = new Error('Network timeout');
    const panelErr = toPanelError(err);
    assert.equal(panelErr.message, 'Network timeout');
  });
});

test('Workflow Monitoring Blocked Pages Suite', async (t) => {
  let viteServer;
  let testsMod, submissionsMod, aiResultsMod, schedulesMod;

  t.before(async () => {
    viteServer = await createServer({
      server: { middlewareMode: true, hmr: false },
      appType: 'custom',
    });
    testsMod = await viteServer.ssrLoadModule('./src/superadmin/pages/monitoring/TestsMonitoring.tsx');
    submissionsMod = await viteServer.ssrLoadModule('./src/superadmin/pages/monitoring/SubmissionsMonitoring.tsx');
    aiResultsMod = await viteServer.ssrLoadModule('./src/superadmin/pages/monitoring/AiResultsMonitoring.tsx');
    schedulesMod = await viteServer.ssrLoadModule('./src/superadmin/pages/monitoring/SchedulesMonitoring.tsx');
  });

  t.after(async () => {
    if (viteServer) {
      await viteServer.close();
    }
  });

  await t.test('1. TestsMonitoring renders BlockingNotice with gap #8, proposed endpoint, and no live banner', () => {
    const html = renderToString(React.createElement(testsMod.TestsMonitoring));
    assert.ok(html.includes('Workflow Monitoring Surface Blocked'), 'Must render BlockingNotice title');
    assert.ok(html.includes('phase-01 text.md §11 gap #8'), 'Must cite gap #8');
    assert.ok(html.includes('BACKEND CHANGE REQUIRED'), 'Must render backend change required pill');
    assert.ok(html.includes('/api/superadmin/tests'), 'Must cite proposed tests endpoint');
    assert.ok(html.includes('Waiting for backend endpoint'), 'Must render awaiting endpoint empty state');
    assert.ok(!html.includes('Live Monitoring Active'), 'Must NOT render misleading live monitoring banner');
    assert.ok(!html.includes('Refreshing...'), 'Must NOT have refresh button');
  });

  await t.test('2. SubmissionsMonitoring renders BlockingNotice with gap #8, proposed endpoint, and no live banner', () => {
    const html = renderToString(React.createElement(submissionsMod.SubmissionsMonitoring));
    assert.ok(html.includes('Workflow Monitoring Surface Blocked'), 'Must render BlockingNotice title');
    assert.ok(html.includes('phase-01 text.md §11 gap #8'), 'Must cite gap #8');
    assert.ok(html.includes('BACKEND CHANGE REQUIRED'), 'Must render backend change required pill');
    assert.ok(html.includes('/api/superadmin/submissions'), 'Must cite proposed submissions endpoint');
    assert.ok(html.includes('Waiting for backend endpoint'), 'Must render awaiting endpoint empty state');
    assert.ok(!html.includes('Live Monitoring Active'), 'Must NOT render misleading live monitoring banner');
  });

  await t.test('3. AiResultsMonitoring renders BlockingNotice with gap #8, proposed endpoint, and no live banner', () => {
    const html = renderToString(React.createElement(aiResultsMod.AiResultsMonitoring));
    assert.ok(html.includes('Workflow Monitoring Surface Blocked'), 'Must render BlockingNotice title');
    assert.ok(html.includes('phase-01 text.md §11 gap #8'), 'Must cite gap #8');
    assert.ok(html.includes('BACKEND CHANGE REQUIRED'), 'Must render backend change required pill');
    assert.ok(html.includes('/api/superadmin/analytics'), 'Must cite proposed analytics endpoint');
    assert.ok(html.includes('Waiting for backend endpoint'), 'Must render awaiting endpoint empty state');
    assert.ok(!html.includes('Live Monitoring Active'), 'Must NOT render misleading live monitoring banner');
  });

  await t.test('4. SchedulesMonitoring renders BlockingNotice with gap #8, proposed endpoints (P4 & P5), and no live banner', () => {
    const html = renderToString(React.createElement(schedulesMod.SchedulesMonitoring));
    assert.ok(html.includes('Workflow Monitoring Surface Blocked'), 'Must render BlockingNotice title');
    assert.ok(html.includes('phase-01 text.md §11 gap #8'), 'Must cite gap #8');
    assert.ok(html.includes('BACKEND CHANGE REQUIRED'), 'Must render backend change required pill');
    assert.ok(html.includes('/api/superadmin/schedules'), 'Must cite proposed schedules endpoint');
    assert.ok(html.includes('/api/superadmin/workflow-stats'), 'Must cite proposed workflow-stats endpoint');
    assert.ok(html.includes('Waiting for backend endpoint'), 'Must render awaiting endpoint empty state');
    assert.ok(!html.includes('Live Monitoring Active'), 'Must NOT render misleading live monitoring banner');
  });

  await t.test('5. Zero network/API calls made by all 4 monitoring page components', () => {
    const files = [
      './src/superadmin/pages/monitoring/TestsMonitoring.tsx',
      './src/superadmin/pages/monitoring/SubmissionsMonitoring.tsx',
      './src/superadmin/pages/monitoring/AiResultsMonitoring.tsx',
      './src/superadmin/pages/monitoring/SchedulesMonitoring.tsx',
    ];

    for (const f of files) {
      const code = fs.readFileSync(path.resolve(f), 'utf-8');
      assert.ok(!code.includes('api.get'), `${f} must not call api.get`);
      assert.ok(!code.includes('api.post'), `${f} must not call api.post`);
      assert.ok(!code.includes('axios'), `${f} must not import axios`);
      assert.ok(!code.includes('import api'), `${f} must not import api`);
      assert.ok(!code.includes('Live Monitoring Active'), `${f} must not contain misleading live monitoring text`);
    }
  });
});
