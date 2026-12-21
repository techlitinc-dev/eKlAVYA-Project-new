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

test('SuperAdmin Subscriptions & Plans Page Suite (Task 9.4)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminSubscriptions.tsx');
  const {
    SuperAdminSubscriptions,
    buildPlanDraft,
    validatePlanDraft,
    savePlanEdit,
  } = mod;

  await t.test('1. SSR renders skeletons on load and ErrorState on failure', () => {
    const skelHtml = renderToString(React.createElement(SuperAdminSubscriptions));
    assert.ok(skelHtml.includes('data-testid="subscriptions-skeletons"'));

    const errHtml = renderToString(
      React.createElement(SuperAdminSubscriptions, {
        initialError: {
          status: 502,
          code: 'BILLING_BACKEND_DOWN',
          message: 'Billing service unreachable',
          detail: 'Billing service unreachable',
        },
      })
    );
    assert.ok(errHtml.includes('role="alert"'));
    assert.ok(errHtml.includes('502'));
    assert.ok(errHtml.includes('BILLING_BACKEND_DOWN'));
  });

  await t.test('2. SSR renders plan MRR + subscribers, status tabs, ₹ 2dp payment cards, and transactions', () => {
    const mockedPlans = [
      {
        plan_id: 'premium_yearly',
        name: 'Premium Yearly',
        price: 299900,
        discount_percentage: 25,
        duration_days: 365,
        is_active: true,
        badge: 'Best Value',
        active_subscribers: 142,
        mrr_contribution_inr: 35488.15,
      },
    ];

    const mockedSubs = {
      status: true,
      total: 1,
      total_accounts: 85,
      status_counts: { active: 40, pending: 2, cancelled: 3, expired: 5, free: 35 },
      items: [
        {
          account_id: 'parent_901',
          account_role: 'parent',
          name: 'Kavita Rao',
          email: 'kavita@example.com',
          plan_id: 'premium_yearly',
          plan_name: 'Premium Yearly',
          status: 'active',
          expires_at: new Date(Date.now() + 86_400_000 * 30).toISOString(),
        },
      ],
    };

    const mockedReport = {
      status: true,
      total_collected_inr: 184950.25,
      total_pending_inr: 4500.5,
      total_transactions: 48,
      status_counts: { completed: 42, pending: 4, failed: 2 },
      recent_transactions: [
        {
          transaction_id: 'txn_rzp_991',
          account_id: 'parent_901',
          plan_id: 'premium_yearly',
          amount_inr: 2999,
          status: 'completed',
          created_at: new Date(Date.now() - 300_000).toISOString(),
        },
      ],
    };

    const html = renderToString(
      React.createElement(SuperAdminSubscriptions, {
        initialSubscriptions: mockedSubs,
        initialPlans: mockedPlans,
        initialReport: mockedReport,
      })
    );

    assert.ok(html.includes('1,84,950.25'), 'Collected revenue formatted in INR 2 dp');
    assert.ok(html.includes('35,488.15'), 'Plan MRR formatted in INR 2 dp');
    assert.ok(html.includes('142'), 'Active subscribers count rendered');
    assert.ok(html.includes('Best Value'));
    assert.ok(html.includes('Kavita Rao'));
    assert.ok(html.includes('txn_rzp_991'));
    assert.ok(html.includes('active (40)'));
  });

  await t.test('3. plan edit drawer validation & PUT round-trip succeeds cleanly', async () => {
    const plan = {
      plan_id: 'premium_monthly',
      name: 'Premium Monthly',
      price: 49900,
      discount_percentage: 10,
      duration_days: 30,
      is_active: true,
      badge: 'Starter',
    };

    const draft = buildPlanDraft(plan);
    assert.equal(draft.price_inr, '499');
    assert.equal(draft.discount_percentage, '10');
    assert.equal(draft.is_active, true);

    const invalid = validatePlanDraft('premium_monthly', {
      ...draft,
      discount_percentage: '95',
    });
    assert.equal(invalid.ok, false);

    const sentPayloads = [];
    const saved = await savePlanEdit(
      'premium_monthly',
      { ...draft, price_inr: '599', discount_percentage: '15', is_active: true },
      async (id, payload) => {
        sentPayloads.push({ id, payload });
        return {
          status: true,
          message: 'Plan premium_monthly updated',
          plan: { ...plan, price_inr: 599, discount_percentage: 15 },
        };
      }
    );

    assert.equal(saved.ok, true);
    assert.equal(sentPayloads.length, 1);
    assert.equal(sentPayloads[0].id, 'premium_monthly');
    assert.equal(sentPayloads[0].payload.price_inr, 599);
    assert.equal(sentPayloads[0].payload.discount_percentage, 15);
    assert.equal(sentPayloads[0].payload.is_active, true);
  });
});
