import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const rootDir = join(testDir, '..');

test('GAP-024: web uses official Razorpay checkout, never fabricated pay_demo payloads', () => {
  const html = readFileSync(join(rootDir, 'index.html'), 'utf8');
  assert.ok(html.includes('https://checkout.razorpay.com/v1/checkout.js'), 'checkout.js must be loaded');

  const portal = readFileSync(join(rootDir, 'src', 'pages', 'ParentPortal.tsx'), 'utf8');
  assert.ok(!portal.includes('pay_demo_'), 'fabricated demo payment ids must be gone');
  assert.ok(!portal.includes('unavailable_in_local_demo'), 'fabricated demo signature must be gone');
  assert.ok(portal.includes('order.key_id'), 'checkout must use the order public key_id');
  assert.ok(portal.includes('/api/payment/reconcile/'), 'pending reconciliation action required');
  assert.ok(portal.includes('/api/payment/cancel/'), 'cancellation action required');
});
