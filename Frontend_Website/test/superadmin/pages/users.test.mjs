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

test('SuperAdmin Users Governance Page Suite (Task 9.4)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminUsers.tsx');
  const {
    SuperAdminUsers,
    computePaginationOffset,
    computeTotalPages,
    isWallAction,
    submitUserGovernanceAction,
  } = mod;

  await t.test('1. pagination math computes limit/offset and total pages accurately', () => {
    assert.equal(computePaginationOffset(1, 20), 0);
    assert.equal(computePaginationOffset(3, 20), 40);
    assert.equal(computePaginationOffset(2, 50), 50);
    assert.equal(computeTotalPages(0, 20), 1);
    assert.equal(computeTotalPages(41, 20), 3);
  });

  await t.test('2. SSR renders skeletons on load and ErrorState with upstream code on failure', () => {
    const skelHtml = renderToString(React.createElement(SuperAdminUsers));
    assert.ok(skelHtml.includes('data-testid="users-skeletons"'));

    const errHtml = renderToString(
      React.createElement(SuperAdminUsers, {
        initialError: {
          status: 503,
          code: 'DIRECTORY_UNAVAILABLE',
          message: 'Firestore directory unavailable',
          detail: 'Firestore directory unavailable',
        },
      })
    );
    assert.ok(errHtml.includes('role="alert"'));
    assert.ok(errHtml.includes('503'));
    assert.ok(errHtml.includes('DIRECTORY_UNAVAILABLE'));
    assert.ok(errHtml.includes('Retry Users Directory'));
  });

  await t.test('3. SSR renders unified directory rows, FilterBar, plan chips, and empty state', () => {
    const mockedUsers = {
      status: true,
      total: 42,
      total_parents: 15,
      total_students: 27,
      limit: 20,
      offset: 0,
      items: [
        {
          user_id: 'parent_701',
          role: 'parent',
          name: 'Meera Deshmukh',
          email: 'meera@example.com',
          plan: 'premium',
          subscription_status: 'active',
          children: [{ child_id: 'child_701', name: 'Aarav', exam: 'JEE_MAIN' }],
          created_at: new Date(Date.now() - 120_000).toISOString(),
        },
        {
          user_id: 'child_701',
          role: 'student',
          name: 'Aarav Deshmukh',
          username: 'aarav_d',
          plan: 'premium',
          subscription_status: 'active',
        },
      ],
      parents: [
        {
          parent_id: 'parent_701',
          name: 'Meera Deshmukh',
          email: 'meera@example.com',
          language: 'en',
          plan_id: 'premium_yearly',
          plan_name: 'Premium Yearly',
          subscription_status: 'active',
          created_at: new Date(Date.now() - 120_000).toISOString(),
        },
      ],
      students: [
        {
          child_id: 'child_701',
          parent_id: 'parent_701',
          name: 'Aarav Deshmukh',
          username: 'aarav_d',
          grade: 12,
          exam_scope: ['JEE_MAIN'],
          completion_pct: 68,
          counts: { UNTOUCHED: 10, LEARNING: 5, MASTERED: 12 },
          locked_topics: ['phys_optics'],
          xp: 1450,
          streak_days: 9,
          badges: ['streak_7'],
          weekly_league_points: 310,
        },
      ],
    };

    const html = renderToString(
      React.createElement(SuperAdminUsers, { initialData: mockedUsers })
    );

    assert.ok(html.includes('Meera Deshmukh'));
    assert.ok(html.includes('Aarav Deshmukh'));
    assert.ok(html.includes('1450 XP'));
    assert.ok(html.includes('1 concept wall lock(s)'));
    assert.ok(html.includes('All Plans'));
    assert.ok(html.includes('role="search"'));
    assert.ok(html.includes('total matched: 42'));

    const emptyHtml = renderToString(
      React.createElement(SuperAdminUsers, {
        initialData: {
          status: true,
          total: 0,
          total_parents: 0,
          total_students: 0,
          items: [],
          parents: [],
          students: [],
        },
      })
    );
    assert.ok(emptyHtml.includes('No matching accounts'));
  });

  await t.test('4. award XP regenerates a fresh Idempotency-Key on retry after failure', async () => {
    const keysSeen = [];
    let attempt = 0;

    const mockExecutor = async (req, opts) => {
      keysSeen.push(opts?.idempotencyKey);
      attempt += 1;
      assert.equal(req.action, 'award_xp');
      assert.equal(req.amount, 250);
      if (attempt === 1) {
        const err = new Error('Gateway Timeout');
        err.isAxiosError = true;
        err.response = {
          status: 504,
          data: { error: { code: 'GATEWAY_TIMEOUT', message: 'Timed out saving XP' } },
        };
        throw err;
      }
      return { status: true, message: 'Awarded +250 XP' };
    };

    const first = await submitUserGovernanceAction(
      { action: 'award_xp', target_id: 'child_701', target_role: 'student', amount: 250 },
      { executor: mockExecutor }
    );
    assert.equal(first.ok, false);
    assert.match(first.errorBanner, /GATEWAY_TIMEOUT/);
    assert.match(first.errorBanner, /504/);

    const retry = await submitUserGovernanceAction(
      { action: 'award_xp', target_id: 'child_701', target_role: 'student', amount: 250 },
      { executor: mockExecutor }
    );
    assert.equal(retry.ok, true);
    assert.equal(retry.response.message, 'Awarded +250 XP');
    assert.equal(keysSeen.length, 2);
    assert.ok(keysSeen[0] && keysSeen[1], 'Both attempts must carry Idempotency-Key headers');
    assert.notEqual(keysSeen[0], keysSeen[1], 'Retry must regenerate a new Idempotency-Key');

    assert.equal(isWallAction('trigger_concept_wall'), true);
    assert.equal(isWallAction('unlock_concept_wall'), true);
    assert.equal(isWallAction('award_xp'), false);
  });
});
