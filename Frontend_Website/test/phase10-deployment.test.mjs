import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const testDir = dirname(fileURLToPath(import.meta.url));
const frontendDir = join(testDir, '..');
const rootDir = join(frontendDir, '..');

test('GAP-036: Nginx serves SPA fallback, security headers, and unbuffered API/SSE proxy', () => {
  const nginx = readFileSync(join(frontendDir, 'nginx.conf'), 'utf8');
  assert.ok(nginx.includes('try_files $uri $uri/ /index.html;'), 'SPA fallback required');
  assert.ok(nginx.includes('location = /healthz'), 'container liveness endpoint required');
  assert.ok(nginx.includes('Content-Security-Policy'), 'CSP header required');
  assert.ok(nginx.includes('X-Content-Type-Options "nosniff"'), 'nosniff header required');
  assert.ok(nginx.includes('proxy_buffering off;'), 'SSE streaming requires proxy_buffering off');
  assert.ok(nginx.includes('resolver 127.0.0.11'), 'Docker DNS resolver required for backend rollouts');
});

test('GAP-036: container images run as non-root and Compose gates frontend on backend readiness', () => {
  const feDocker = readFileSync(join(frontendDir, 'Dockerfile'), 'utf8');
  assert.ok(feDocker.includes('nginxinc/nginx-unprivileged'), 'unprivileged Nginx base required');

  const beDocker = readFileSync(join(rootDir, 'Backend', 'Dockerfile'), 'utf8');
  assert.ok(beDocker.includes('USER eklavya'), 'backend must drop root');
  assert.ok(beDocker.includes('/ready'), 'backend healthcheck must use /ready');

  const compose = readFileSync(join(rootDir, 'docker-compose.yml'), 'utf8');
  assert.ok(compose.includes('condition: service_healthy'), 'frontend must wait for healthy backend');
  assert.ok(compose.includes('no-new-privileges:true'), 'privilege escalation must be disabled');
});

test('GAP-036: Firestore rules deny direct client SDK access and indexes are valid', () => {
  const rules = readFileSync(join(rootDir, 'firestore.rules'), 'utf8');
  assert.ok(rules.includes('allow read, write: if false;'), 'default-deny client rules required');

  const indexes = JSON.parse(readFileSync(join(rootDir, 'firestore.indexes.json'), 'utf8'));
  const collections = indexes.indexes.map((i) => i.collectionGroup);
  for (const required of ['learning_materials', 'mind_maps', 'learning_sessions']) {
    assert.ok(collections.includes(required), `missing composite index for ${required}`);
  }
});

test('GAP-036: Vite dev and production preview share API/health/ready proxy', () => {
  const vite = readFileSync(join(frontendDir, 'vite.config.ts'), 'utf8');
  assert.ok(vite.includes('preview:'), 'preview server config required');
  assert.ok(vite.includes("'/ready'"), 'ready probe must be proxied');
});
