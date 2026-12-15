import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const rootDir = join(testDir, '..');

test('GAP-024: web uses official Razorpay checkout, never fabricated pay_demo payloads', () => {
  const html = readFileSync(join(rootDir, 'index.html'), 'utf8');
  assert.ok(
    !html.includes('checkout.razorpay.com/v1/checkout.js'),
    'checkout.js must not load globally on every page (avoids third-party web-share console warnings)',
  );

  const loader = readFileSync(join(rootDir, 'src', 'lib', 'razorpay.ts'), 'utf8');
  assert.ok(loader.includes('https://checkout.razorpay.com/v1/checkout.js'), 'official checkout.js URL required');

  const panel = readFileSync(join(rootDir, 'src', 'components', 'subscription', 'SubscriptionPlansPanel.tsx'), 'utf8');
  assert.ok(!panel.includes('pay_demo_'), 'fabricated demo payment ids must be gone');
  assert.ok(!panel.includes('unavailable_in_local_demo'), 'fabricated demo signature must be gone');
  assert.ok(panel.includes('order.key_id'), 'checkout must use the order public key_id');
  assert.ok(panel.includes('loadRazorpayCheckout()'), 'checkout SDK must be loaded on demand before opening');
  assert.ok(panel.includes('/api/payment/reconcile/'), 'pending reconciliation action required');
  assert.ok(panel.includes('/api/payment/cancel/'), 'cancellation action required');

  const portal = readFileSync(join(rootDir, 'src', 'pages', 'ParentPortal.tsx'), 'utf8');
  assert.ok(!portal.includes('pay_demo_'), 'fabricated demo payment ids must be gone');
  assert.ok(portal.includes('<SubscriptionPlansPanel'), 'Parent billing must reuse the shared SubscriptionPlansPanel');
});
