import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

test('F042: PYQ filters load independent metadata, 60s cache, and pagination', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentPyqAndNcert.tsx'), 'utf8');
  assert.ok(src.includes('/api/cpyqb/filter-metadata'), 'filter choices must come from metadata endpoint');
  assert.ok(src.includes('PYQ_CACHE_TTL_MS = 60_000'), '60-second client cache required');
  assert.ok(src.includes("params.set('offset'"), 'server pagination offset required');
  assert.ok(!src.includes('new Map(questions.map((q: any) => [q.chapterId, q.chapter])'), 'page-derived chapters must be gone');
});

test('F048: SuperAdmin questions page renders the issue-report review panel', () => {
  const src = readFileSync(join(srcDir, 'superadmin', 'pages', 'SuperAdminQuestions.tsx'), 'utf8');
  assert.ok(src.includes('/api/superadmin/pyq-reports'), 'must load student issue reports');
  assert.ok(src.includes('/resolve'), 'must call the resolve endpoint');
});

test('F052/053: CBT + homework timing is measured, not a constant', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentTestsAndCbt.tsx'), 'utf8');
  assert.ok(!src.includes('timeTaken: 48'), 'constant 48s timing must be gone');
  assert.ok(!src.includes('responses.length * 45'), 'constant 45s total must be gone');
  assert.ok(src.includes('customTimeSpentRef'), 'per-question elapsed accumulator required');
});

test('F068: revision tools page exposes the durable Due Revision tab', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentRevisionAndTools.tsx'), 'utf8');
  assert.ok(src.includes('/api/student/revision/due'), 'must load durable due revisions');
  assert.ok(src.includes('/api/student/revision/mark-complete/'), 'must persist revision completion');
});
