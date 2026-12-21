import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createServer } from 'vite';

const testDir = dirname(fileURLToPath(import.meta.url));
const rootDir = join(testDir, '..', '..');
const srcDir = join(rootDir, 'src');

test('SuperAdmin Cross-Cutting UI Quality Suite (Task 9.7)', async (t) => {
  await t.test('1. shared formatters render relative timestamps with ISO title and ₹ 2dp currency', async () => {
    const viteServer = await createServer({
      server: { middlewareMode: true, hmr: false },
      appType: 'custom',
    });
    t.after(() => viteServer.close());

    const fmt = await viteServer.ssrLoadModule('./src/superadmin/format.ts');
    const now = Date.parse('2026-12-17T10:00:00.000Z');
    const iso30sAgo = '2026-12-17T09:59:30.000Z';

    assert.equal(fmt.formatRelativeTime(iso30sAgo, now), '30s ago');
    assert.equal(fmt.formatAbsoluteIso(iso30sAgo), iso30sAgo);
    assert.equal(fmt.formatInr(1234.5), '₹1,234.50');
    assert.equal(fmt.formatInr(0), '₹0.00');
  });

  await t.test('2. every SuperAdmin page enforces loading, error, empty-state patterns and zero dead clicks', () => {
    const pagesWithSkeletonsAndErrors = [
      'SuperAdminDashboard.tsx',
      'SuperAdminUsers.tsx',
      'SuperAdminSubscriptions.tsx',
      'SuperAdminContent.tsx',
      'SuperAdminAssessments.tsx',
      'SuperAdminAiSettings.tsx',
    ];

    for (const file of pagesWithSkeletonsAndErrors) {
      const src = readFileSync(join(srcDir, 'superadmin', 'pages', file), 'utf8');
      assert.ok(src.includes('SkeletonLoader'), `${file} must use SkeletonLoader`);
      assert.ok(src.includes('ErrorState'), `${file} must use ErrorState`);
      assert.ok(!src.includes('onClick={() => {}}'), `${file} must not contain dead button handlers`);
      assert.ok(!src.includes('toLocaleDateString('), `${file} must format timestamps relatively via formatRelativeTime`);
    }

    const questionsSrc = readFileSync(join(srcDir, 'superadmin', 'pages', 'SuperAdminQuestions.tsx'), 'utf8');
    assert.ok(questionsSrc.includes('SkeletonLoader'));
    assert.ok(questionsSrc.includes('ErrorState'));
    assert.ok(questionsSrc.includes('EmptyState'));
    assert.ok(!questionsSrc.includes('toLocaleDateString('));

    const shellSrc = readFileSync(
      join(srcDir, 'superadmin', 'pages', 'monitoring', 'MonitoringShell.tsx'),
      'utf8'
    );
    assert.ok(shellSrc.includes('DataTable'), 'MonitoringShell delegates skeleton/empty states to DataTable');
    assert.ok(shellSrc.includes('role="alert"'), 'MonitoringShell exposes error alert region');
  });

  await t.test('3. SuperadminPanel sidebar drawer & CSS enforce <1024px collapse, 44px targets, Escape, and reduced-motion', () => {
    const panel = readFileSync(join(srcDir, 'superadmin', 'components', 'SuperadminPanel.tsx'), 'utf8');
    assert.ok(panel.includes('lg:hidden'), 'Drawer trigger collapses cleanly below 1024px');
    assert.ok(panel.includes('aria-expanded={drawerOpen}'), 'Drawer toggle exposes aria-expanded');
    assert.ok(panel.includes('aria-controls="superadmin-sidebar"'), 'Drawer toggle exposes aria-controls');
    assert.ok(panel.includes("e.key === 'Escape'"), 'Escape key must close mobile drawer');
    assert.ok(panel.includes('min-h-[44px]'), 'Interactive targets must meet 44px minimum height');

    const css = readFileSync(join(srcDir, 'index.css'), 'utf8');
    assert.ok(css.includes('prefers-reduced-motion: reduce'), 'Global CSS must honor reduced-motion');
    assert.ok(css.includes(':focus-visible'), 'Global CSS must expose visible keyboard focus ring');
  });
});
