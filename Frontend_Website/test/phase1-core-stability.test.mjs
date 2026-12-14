import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

// ─── GAP-029: no implicit demo identity fallbacks in student portal pages ──

test('GAP-029: student pages never fall back to the demo child identity', () => {
  const pages = [
    'student/StudentDashboard.tsx',
    'student/StudentMentor.tsx',
    'student/StudentPyqAndNcert.tsx',
    'student/StudentTestsAndCbt.tsx',
    'student/ChildResultsPage.tsx',
  ];
  for (const page of pages) {
    const src = readFileSync(join(srcDir, 'pages', page), 'utf8');
    assert.ok(
      !src.includes("'child_demo_aarav'"),
      `${page} still references the demo child identity`
    );
    assert.ok(
      !src.includes('"child_demo_aarav"'),
      `${page} still references the demo child identity`
    );
  }
});

test('GAP-029: useStudentIdentity hook exists and never invents an id', () => {
  const hook = readFileSync(join(srcDir, 'context', 'useStudentIdentity.ts'), 'utf8');
  assert.ok(hook.includes('string | null'), 'hook must return null when identity is absent');
  assert.ok(!hook.includes('child_demo_aarav'), 'hook must never reference the demo child');
});

// ─── GAP-030/022: onboarding wizard has no placeholder/demo session paths ──

test('GAP-022/030: wizard never installs a placeholder token or hardcoded password', () => {
  const src = readFileSync(join(srcDir, 'pages', 'LandingAndAuth.tsx'), 'utf8');
  assert.ok(!src.includes('demo-parent-token'), 'placeholder token path must be gone');
  assert.ok(
    !src.includes("'StudentPass123!'") && !src.includes('"StudentPass123!"'),
    'hardcoded default child password must be gone'
  );
  assert.ok(
    !/switchDemoRole\('parent'\)/.test(src),
    'wizard must never substitute the demo parent identity'
  );
});

test('GAP-022: wizard resumes from the server onboarding status', () => {
  const src = readFileSync(join(srcDir, 'pages', 'LandingAndAuth.tsx'), 'utf8');
  assert.ok(
    src.includes('/api/onboarding/status'),
    'wizard must load persisted progress from the server'
  );
});

// ─── GAP-033: AppShell guards the shared schedule route ────────────────────

test('GAP-033: AppShell requires an authenticated session for /schedule routes', () => {
  const src = readFileSync(join(srcDir, 'components', 'AppShell.tsx'), 'utf8');
  assert.ok(src.includes("startsWith('/schedule')"), 'schedule routes must be guarded');
  assert.ok(
    src.includes('parentSession ?? childSession'),
    'schedule routes must accept a parent or student session'
  );
});
