import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

if (!global.localStorage) {
  const store = new Map();
  global.localStorage = {
    getItem: (k) => store.get(k) ?? null,
    setItem: (k, v) => store.set(k, String(v)),
    removeItem: (k) => store.delete(k),
    clear: () => store.clear(),
  };
}

test('SuperAdmin AI Guardrails & System Config Suite (Task 9.6)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminAiSettings.tsx');
  const {
    SuperAdminAiSettings,
    AI_CONFIG_BOUNDS,
    validateSystemConfigDraft,
    normalizeAuditLogs,
    normalizeSoulMeta,
  } = mod;

  await t.test('1. config numeric validation enforces Phase 8.3 min/max bounds', () => {
    assert.equal(AI_CONFIG_BOUNDS.hermes_free_daily_turns.min, 1);
    assert.equal(AI_CONFIG_BOUNDS.rate_limit_per_minute.max, 5000);

    const valid = validateSystemConfigDraft({
      hermes_free_daily_turns: 10,
      hermes_premium_daily_turns: 100,
      mastery_threshold_pct: 80,
      rate_limit_per_minute: 300,
      concept_wall_max_locked: 3,
    });
    assert.deepEqual(valid, []);

    const invalid = validateSystemConfigDraft({
      hermes_free_daily_turns: 0,
      hermes_premium_daily_turns: 99999,
      mastery_threshold_pct: 30,
      rate_limit_per_minute: 10,
      concept_wall_max_locked: 25,
    });
    assert.equal(invalid.length, 5);
  });

  await t.test('2. SSR renders runtime chips, redacted SOUL prompt reveal CTA, lock token, and paginated audit log', () => {
    const mocked = {
      status: true,
      config: {
        hermes_free_daily_turns: 8,
        hermes_premium_daily_turns: 120,
        free_daily_chat_cap: 8,
        premium_daily_chat_cap: 120,
        mastery_threshold_pct: 85,
        rate_limit_per_minute: 450,
        maintenance_mode: false,
        concept_wall_max_locked: 4,
        passes_for_mastery: 2,
        failures_for_concept_wall: 3,
        gemini_model: 'gemini-2.5-flash-lite',
        updated_at: new Date(Date.now() - 45_000).toISOString(),
      },
      soul_prompt: {
        length_chars: 1842,
        hash_sha256: 'deadbeef1234567890',
        updated_at: new Date().toISOString(),
      },
      audit_logs: {
        items: [
          {
            event_id: 'aud_81',
            timestamp: new Date(Date.now() - 30_000).toISOString(),
            actor: 'root@eklavya.ai',
            action: 'config.update',
            detail: 'Adjusted mastery threshold to 85%',
          },
        ],
        total: 12,
        limit: 10,
        offset: 0,
      },
      runtime: {
        hermes_turns_consumed_today: 734,
        rate_limiter_current_limit: 450,
        maintenance_mode: false,
      },
    };

    const meta = normalizeSoulMeta(mocked.soul_prompt);
    assert.equal(meta.text, '');
    assert.equal(meta.meta.length_chars, 1842);

    const aud = normalizeAuditLogs(mocked.audit_logs);
    assert.equal(aud.total, 12);

    const html = renderToString(
      React.createElement(SuperAdminAiSettings, { initialData: mocked })
    );

    assert.ok(html.includes('Hermes Turns Today: 734'));
    assert.ok(html.includes('Rate Limiter: 450 req/min'));
    assert.ok(html.includes('Maintenance: Operational'));
    assert.ok(html.includes('Enable Maintenance Mode'));
    assert.ok(html.includes('deadbeef1234567890'));
    assert.ok(html.includes('Reveal full prompt'));
    assert.ok(html.includes('Adjusted mastery threshold to 85%'));
    assert.ok(html.includes('12 total'));
  });
});
