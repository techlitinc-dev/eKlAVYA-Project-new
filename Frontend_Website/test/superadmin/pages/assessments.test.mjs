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

test('SuperAdmin Assessments Page Suite (Task 9.6)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminAssessments.tsx');
  const { SuperAdminAssessments, extractSliceItems, filterByStatusAndDate } = mod;

  await t.test('1. slice extractor and status/date filters handle paginated assessments cleanly', () => {
    const slice = extractSliceItems({
      items: [{ test_id: 't1', status: 'completed', created_at: '2026-12-10T10:00:00Z' }],
      total: 9,
    });
    assert.equal(slice.total, 9);
    assert.equal(slice.items.length, 1);

    const filtered = filterByStatusAndDate(slice.items, 'completed', '2026-12-10');
    assert.equal(filtered.length, 1);
    assert.equal(filterByStatusAndDate(slice.items, 'abandoned', '').length, 0);
  });

  await t.test('2. SSR renders custom tests, assignments, volatile pill, and empty states honestly', () => {
    const html = renderToString(
      React.createElement(SuperAdminAssessments, {
        initialData: {
          status: true,
          generated_at: new Date(Date.now() - 10_000).toISOString(),
          durability: 'volatile',
          custom_tests: {
            items: [
              {
                test_id: 'cst_442',
                student_id: 'child_1',
                student_name: 'Neha Verma',
                exam: 'JEE_MAIN',
                subjects: ['Physics', 'Mathematics'],
                question_count: 30,
                status: 'completed',
                score: 212,
                accuracy: 88,
                created_at: new Date().toISOString(),
              },
            ],
            total: 1,
            limit: 20,
            offset: 0,
          },
          assignments: {
            items: [
              {
                assignment_id: 'asgn_88',
                join_code: '6X9A21',
                title: 'Electrostatics Practice Set',
                creator: 'parent',
                subject: 'Physics',
                question_count: 15,
                submissions_count: 2,
                completed_count: 1,
                due_date: new Date(Date.now() + 86_400_000).toISOString(),
              },
            ],
            total: 1,
            limit: 20,
            offset: 0,
          },
        },
      })
    );

    assert.ok(html.includes('Volatile Feed'));
    assert.ok(html.includes('Create Homework Assignment'));
    assert.ok(html.includes('cst_442'));
    assert.ok(html.includes('Neha Verma'));
    assert.ok(html.includes('212 (88%)'));
    assert.ok(html.includes('6X9A21'));
    assert.ok(html.includes('Copy join code 6X9A21'));
    assert.ok(html.includes('Electrostatics Practice Set'));
    assert.ok(html.includes('1 / 2'));

    const emptyHtml = renderToString(
      React.createElement(SuperAdminAssessments, {
        initialData: {
          status: true,
          custom_tests: { items: [], total: 0, limit: 20, offset: 0 },
          assignments: { items: [], total: 0, limit: 20, offset: 0 },
        },
      })
    );
    assert.ok(emptyHtml.includes('No custom tests recorded'));
    assert.ok(emptyHtml.includes('No homework assignments recorded'));
  });
});
