import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const srcDir = join(testDir, '..', 'src');

// ─── GAP-051: unsupported push channel is honest in the web UI ────────────

test('GAP-051: push toggle is marked unavailable and never sent as an update', () => {
  const src = readFileSync(join(srcDir, 'pages', 'ParentPortal.tsx'), 'utf8');
  assert.ok(
    src.includes('Not available on this platform yet'),
    'push control must be labeled unavailable'
  );
  assert.ok(
    src.includes("if (key === 'push_notifications')"),
    'toggling push must short-circuit with an honest note'
  );
  assert.ok(
    !src.includes("'Real-time browser / device push'"),
    'the old misleading push description must be gone'
  );
});
