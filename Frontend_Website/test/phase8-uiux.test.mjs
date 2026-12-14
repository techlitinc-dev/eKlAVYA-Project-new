import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createServer } from 'vite';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

// ─── GAP-043: clean error messages, never raw JSON ────────────────────────

test('GAP-043: FastAPI error envelopes become human-readable messages', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());
  const { extractErrorMessage } = await viteServer.ssrLoadModule('./src/lib/api.ts');
  const msg = extractErrorMessage(
    400,
    JSON.stringify({ error: { code: 'VALIDATION_ERROR', message: 'Razorpay order creation failed: Authentication failed' } })
  );
  assert.equal(msg, 'HTTP 400: Razorpay order creation failed: Authentication failed');
  assert.ok(!msg.includes('{'), 'no raw JSON braces');

  const detail = extractErrorMessage(403, JSON.stringify({ detail: 'Only administrators can create assignments.' }));
  assert.equal(detail, 'HTTP 403: Only administrators can create assignments.');

  const fallback = extractErrorMessage(500, '{"unrecognized": true}');
  assert.ok(!fallback.includes('{'), 'unrecognized envelopes never leak raw JSON');
});

test('GAP-043: dashboard exposes per-slice errors with retry and aria-live', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(src.includes('sliceErrors'), 'slice failures must be tracked');
  assert.ok(src.includes('Retry failed panels'), 'retry action required');
  assert.ok(src.includes('role="alert"') && src.includes('aria-live="polite"'), 'live region required');
});

// ─── GAP-044: no hardcoded counts or sample form defaults ─────────────────

test('GAP-044: hardcoded sample counts and form defaults are gone', () => {
  const mentor = readFileSync(join(srcDir, 'pages', 'student', 'StudentMentor.tsx'), 'utf8');
  assert.ok(!mentor.includes('126 syllabus nodes'), 'mentor node count must be derived from topics');

  const tests = readFileSync(join(srcDir, 'pages', 'student', 'StudentTestsAndCbt.tsx'), 'utf8');
  assert.ok(!tests.includes("useState<string>('6X9A21')"), 'sample join code default must be gone');

  const landing = readFileSync(join(srcDir, 'pages', 'LandingAndAuth.tsx'), 'utf8');
  assert.ok(!landing.includes("?? 126"), 'landing KPI must show — when unavailable');
  assert.ok(!landing.includes("?? 129"), 'landing PYQ KPI must show — when unavailable');
  assert.ok(!landing.includes("useState('Aarav Sharma')"), 'sample child name default must be gone');

  const admin = readFileSync(join(srcDir, 'superadmin', 'pages', 'SuperAdminDashboard.tsx'), 'utf8');
  assert.ok(!admin.includes('& 126 micro-topics verified'), 'hardcoded seed count must be gone');
});

// ─── GAP-045: route-level code splitting + real bundle budget ─────────────

test('GAP-045: App.tsx lazy-loads portal routes and built chunks stay <500 KB', () => {
  const app = readFileSync(join(srcDir, 'App.tsx'), 'utf8');
  assert.ok(app.includes('React, { Suspense, lazy }'), 'Suspense + lazy required');
  assert.ok(app.includes("import('./pages/student/StudentMentor')"), 'heavy math route must be lazy');
  assert.ok(app.includes("import('./pages/ParentPortal')"), 'parent portal must be lazy');

  // Verify the actual production build artifact (run `npm run build` first).
  const distAssets = join(testDir, '..', 'dist', 'assets');
  let largest = 0;
  for (const f of readdirSync(distAssets)) {
    if (f.endsWith('.js')) {
      const size = readFileSync(join(distAssets, f)).byteLength;
      if (size > largest) largest = size;
    }
  }
  assert.ok(largest > 0 && largest < 500 * 1024, `largest JS chunk ${largest} bytes must be <512000 bytes`);
});

// ─── F104: reduced motion, visible focus, accessible mobile drawer ────────

test('F104: reduced-motion + focus-visible CSS and accessible mobile drawer', () => {
  const css = readFileSync(join(srcDir, 'index.css'), 'utf8');
  assert.ok(css.includes('prefers-reduced-motion: reduce'), 'reduced-motion media query required');
  assert.ok(css.includes(':focus-visible'), 'visible keyboard focus required');

  const shell = readFileSync(join(srcDir, 'components', 'AppShell.tsx'), 'utf8');
  assert.ok(shell.includes('aria-expanded={mobileOpen}'), 'drawer toggle must expose aria-expanded');
  assert.ok(shell.includes("e.key === 'Escape'"), 'Escape must close the mobile drawer');
  assert.ok(shell.includes('min-h-[44px]'), 'drawer toggle must meet the 44px touch target');
});
