import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

// ─── GAP-014: daily-goal editor uses the documented backend contract ──────

test('GAP-014: goal save sends dailyTargetQuestions with server refresh', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(
    src.includes('dailyTargetQuestions'),
    'save payload must use the documented field'
  );
  assert.ok(!src.includes('targetCount'), 'legacy targetCount payload must be gone');
  assert.ok(
    src.includes('heatmap?month=') && src.includes('handleSaveGoal'),
    'save must refresh server state (heatmap/today)'
  );
  assert.ok(
    src.includes('between 5 and 200'),
    'client-side bounds 5–200 must be validated with a useful error'
  );
});

test('GAP-014: non-functional minutes goal mode removed', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(!src.includes("value=\"minutes\""), 'minutes mode has no backend field and must be gone');
  assert.ok(!src.includes("'minutes' |"), 'goalType union must not retain minutes');
});

// ─── Honesty: no fabricated per-question timing ───────────────────────────

test('Daily Dose: per-question timing is measured, not a fabricated constant', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(!src.includes('timeTaken: 45'), 'hardcoded 45s timing must be gone');
  assert.ok(
    src.includes('doseFirstAnsweredAt'),
    'timing must be measured from first answer to submit'
  );
});

// ─── Quick Practice consolidation is visible in the dashboard ─────────────

test('GAP-031: dashboard quick practice routes to the supported PYQ flow', () => {
  const src = readFileSync(join(srcDir, 'pages', 'student', 'StudentDashboard.tsx'), 'utf8');
  assert.ok(
    src.includes('to="/student/pyq"') || src.includes('to={`/student/pyq?exam='),
    'quick practice must route to the PYQ bank'
  );
});
