import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

test('Student Portal exposes Subscription & Plans route, nav entry, and shared panel', () => {
  const app = readFileSync(join(srcDir, 'App.tsx'), 'utf8');
  assert.ok(app.includes('path="/student/subscription"'), 'student subscription route required');

  const shell = readFileSync(join(srcDir, 'components', 'AppShell.tsx'), 'utf8');
  assert.ok(shell.includes("to: '/student/subscription'"), 'student nav must link to Subscription & Plans');

  const page = readFileSync(join(srcDir, 'pages', 'student', 'StudentSubscriptionPage.tsx'), 'utf8');
  assert.ok(page.includes('role="student"'), 'student page must use SubscriptionPlansPanel with role=student');
});

test('Parent Portal reuses the shared SubscriptionPlansPanel without duplicate checkout logic', () => {
  const portal = readFileSync(join(srcDir, 'pages', 'ParentPortal.tsx'), 'utf8');
  assert.ok(portal.includes('role="parent"'), 'parent billing must use role=parent');
  assert.ok(!portal.includes('new (window as any).Razorpay('), 'checkout must live only in the shared panel');

  const panel = readFileSync(join(srcDir, 'components', 'subscription', 'SubscriptionPlansPanel.tsx'), 'utf8');
  assert.ok(panel.includes('Child-related features that require Premium'), 'parent view must explain child Premium features');
  assert.ok(panel.includes('Features that require Premium'), 'student view must explain Premium features');
  assert.ok(panel.includes('Payment History'), 'payment history table required');
  assert.ok(panel.includes('Current Plan'), 'Current Plan button required');
  assert.ok(panel.includes('Upgrade to Premium'), 'Upgrade button required');
  assert.ok(panel.includes('Manage Subscription · Cancel Renewal'), 'Manage Subscription button required');
  assert.ok(panel.includes('expires_at'), 'expiry date must be displayed');
});

test('SuperAdmin Portal exposes subscription management, plan editor, and payment reports', () => {
  const app = readFileSync(join(srcDir, 'App.tsx'), 'utf8');
  assert.ok(app.includes('path="subscriptions"'), 'superadmin subscriptions route required');

  const shell = readFileSync(join(srcDir, 'components', 'AppShell.tsx'), 'utf8');
  assert.ok(shell.includes("to: '/superadmin/subscriptions'"), 'superadmin nav link required');
  assert.ok(shell.includes('overflow-y-auto') && shell.includes('lg:sticky'), 'sidebar must be sticky & scrollable so Subscription & Plans is always reachable');

  const panelNav = readFileSync(join(srcDir, 'superadmin', 'components', 'SuperadminPanel.tsx'), 'utf8');
  assert.ok(panelNav.includes("to: '/superadmin/subscriptions'"), 'SuperadminPanel top governance tab bar must include Subscriptions & Plans');

  const dashboard = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(dashboard.includes('to="/student/subscription"'), 'Student Dashboard must link to Subscription & Plans');

  const admin = readFileSync(join(srcDir, 'superadmin', 'pages', 'SuperAdminSubscriptions.tsx'), 'utf8');
  assert.ok(admin.includes('/api/superadmin/subscriptions'), 'subscription list endpoint required');
  assert.ok(admin.includes('/api/superadmin/plans/manage'), 'plan management endpoint required');
  assert.ok(admin.includes('/api/superadmin/payments/report'), 'payment report endpoint required');
  assert.ok(admin.includes("method: 'PUT'"), 'plan pricing/availability update required');
  assert.ok(admin.includes('grant_premium') && admin.includes('revoke_premium'), 'grant/revoke actions required');
});
