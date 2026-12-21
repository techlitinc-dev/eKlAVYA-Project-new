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

test('SuperAdmin Live Monitoring Feeds Suite (Task 9.6)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const hookMod = await viteServer.ssrLoadModule(
    './src/superadmin/pages/monitoring/useMonitoringFeed.ts'
  );
  const shellMod = await viteServer.ssrLoadModule(
    './src/superadmin/pages/monitoring/MonitoringShell.tsx'
  );
  const aiMod = await viteServer.ssrLoadModule(
    './src/superadmin/pages/monitoring/AiResultsMonitoring.tsx'
  );
  const schedMod = await viteServer.ssrLoadModule(
    './src/superadmin/pages/monitoring/SchedulesMonitoring.tsx'
  );

  const { MONITORING_POLL_INTERVAL_MS, startMonitoringPolling } = hookMod;
  const { countFallbackOrMockRows } = shellMod;
  const { AiResultsMonitoring } = aiMod;
  const { SchedulesMonitoring } = schedMod;

  await t.test('1. monitoring polling runs on 30s cadence and cleans up AbortController signals', () => {
    assert.equal(MONITORING_POLL_INTERVAL_MS, 30_000);
    const seen = [];
    const stop = startMonitoringPolling((signal) => {
      seen.push(signal);
    }, 30_000);

    assert.equal(seen.length, 1);
    assert.equal(seen[0].aborted, false);
    stop();
    assert.equal(seen[0].aborted, true, 'Stopping monitoring polling must abort in-flight requests');
  });

  await t.test('2. monitoring pages render workflow stats, freshness, volatility badge, and fallback/mock badges', () => {
    const fallbackRows = [
      {
        analytics_id: 'anl_99',
        student_id: 'child_1',
        exam_type: 'JEE_MAIN',
        percentage: 74,
        provider_status: 'fallback',
        generated_at: new Date(Date.now() - 12_000).toISOString(),
        priority_topics_count: 3,
      },
    ];
    assert.equal(countFallbackOrMockRows(fallbackRows), 1);

    const html = renderToString(
      React.createElement(AiResultsMonitoring, {
        initialData: {
          rows: fallbackRows,
          total: 1,
          generatedAt: new Date(Date.now() - 12_000).toISOString(),
          durability: 'volatile',
          workflowStats: {
            status: true,
            pending_analysis: 2,
            analyses_last_24h: 19,
            submissions_24h: 23,
            submissions_last_24h: 23,
            schedules_generating_now: 1,
            pipeline_lag_seconds: 14,
            tests_by_status: { completed: 19 },
          },
        },
      })
    );

    assert.ok(html.includes('data-testid="workflow-stats-strip"'));
    assert.ok(html.includes('Volatile Store'), 'Volatile feeds must surface durability badge');
    assert.ok(html.includes('1 Fallback/Mock Row'), 'Fallback rows must be flagged');
    assert.ok(html.includes('updated '), 'Freshness timestamp must appear');
    assert.ok(html.includes('anl_99'));
  });

  await t.test('3. empty monitoring feed renders EmptyState honestly without fabricated sample rows', () => {
    const emptyHtml = renderToString(
      React.createElement(SchedulesMonitoring, {
        initialData: {
          rows: [],
          total: 0,
          generatedAt: new Date().toISOString(),
          durability: 'durable',
        },
      })
    );

    assert.ok(emptyHtml.includes('No study schedules recorded'));
    assert.ok(emptyHtml.includes('showing 0 of 0 records'));
    assert.ok(!emptyHtml.includes('Volatile Store'));
  });
});
