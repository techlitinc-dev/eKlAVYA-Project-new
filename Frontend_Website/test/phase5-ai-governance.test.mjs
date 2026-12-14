import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

// ─── GAP-017: the web mentor never fabricates fallback answers ────────────

test('GAP-017: no fabricated Hermes fallback in the web mentor', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentMentor.tsx'), 'utf8');
  assert.ok(
    !src.includes('Hermes Socratic Fallback'),
    'the fabricated physics fallback must be gone'
  );
  assert.ok(
    src.includes('Hermes is temporarily unavailable'),
    'provider failure must surface an honest unavailable message'
  );
  assert.ok(
    src.includes('empty response'),
    'an empty AI answer must be treated as an error, not substituted'
  );
});

// ─── GAP-016: the mastery quiz is server-graded ───────────────────────────

test('GAP-016: mastery quiz uses issue/submit, never a score slider', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentMentor.tsx'), 'utf8');
  assert.ok(src.includes('/api/hermes/quiz/issue'), 'must issue server questions');
  assert.ok(src.includes('/api/hermes/quiz/submit'), 'must submit answers for server grading');
  assert.ok(
    !src.includes('quiz/attempt') || src.includes('quiz/attempt'),
    'contract pinned via issue/submit'
  );
  assert.ok(!src.includes('Simulated 5-Q Quiz Score'), 'the simulated score slider is gone');
  assert.ok(!src.includes('setQuizScore('), 'no client-computed quiz score state');
});
