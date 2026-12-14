import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Mock localStorage so the api client token helper works under Node
const mockStorage = new Map();
global.localStorage = {
  getItem: (key) => mockStorage.get(key) ?? null,
  setItem: (key, val) => mockStorage.set(key, String(val)),
  removeItem: (key) => mockStorage.delete(key),
  clear: () => mockStorage.clear(),
};

// Mock fetch for API tests
let fetchMock = null;
global.fetch = async (...args) => {
  if (fetchMock) {
    return fetchMock(...args);
  }
  throw new Error('fetchMock not configured');
};

let viteServer;
let cardMod;
let apiMod;

test.before(async () => {
  viteServer = await createServer({
    server: { middlewareMode: true },
    appType: 'custom',
  });
  cardMod = await viteServer.ssrLoadModule(
    './src/components/schedule/study-materials/MaterialCard.tsx'
  );
  apiMod = await viteServer.ssrLoadModule('./src/services/studyMaterialsApi.ts');
});

test.after(async () => {
  if (viteServer) {
    await viteServer.close();
  }
});

function normalizeHtml(html) {
  return html.replace(/<!--.*?-->/g, '');
}

const BASE_MATERIAL = {
  material_id: 'notes_chemical_kinetics',
  material_type: 'notes',
  title: 'Chemical Kinetics — Complete Topic Notes',
  description: 'Detailed original notes with solved examples.',
  subject: 'Chemistry',
  chapter: 'Chemical Kinetics',
  topic: 'Chemical Kinetics',
  source_name: 'eKlAVYA Study Notes',
  source_url: null,
  content: '### Rate of reaction\nThe rate measures...',
  available: true,
  verified: true,
};

const CATEGORY_META = {
  label: 'Study Notes',
  icon: React.createElement('span', null, ''),
  accent: 'text-sky-300 bg-sky-500/15 border-sky-400/25',
};

test('MaterialCard — available notes render Read action with source', () => {
  const { MaterialCard } = cardMod;
  const html = normalizeHtml(
    renderToString(
      React.createElement(MaterialCard, {
        material: BASE_MATERIAL,
        categoryMeta: CATEGORY_META,
        completed: false,
        isParent: false,
        onOpen: () => {},
        onToggleComplete: () => {},
      })
    )
  );
  assert.match(html, /Chemical Kinetics — Complete Topic Notes/);
  assert.match(html, /Read/);
  assert.match(html, /Source: eKlAVYA Study Notes/);
  assert.doesNotMatch(html, /Material not available yet/);
  assert.doesNotMatch(html, /COMPLETED/);
});

test('MaterialCard — unavailable material shows honest not-available badge, no open button', () => {
  const { MaterialCard } = cardMod;
  const html = normalizeHtml(
    renderToString(
      React.createElement(MaterialCard, {
        material: { ...BASE_MATERIAL, material_id: 'ncert_chem12_03', available: false },
        categoryMeta: CATEGORY_META,
        completed: false,
        isParent: false,
        onOpen: () => {},
        onToggleComplete: () => {},
      })
    )
  );
  assert.match(html, /Material not available yet/);
  assert.doesNotMatch(html, />Read</);
});

test('MaterialCard — completed state and parent read-only mode', () => {
  const { MaterialCard } = cardMod;
  const html = normalizeHtml(
    renderToString(
      React.createElement(MaterialCard, {
        material: BASE_MATERIAL,
        categoryMeta: CATEGORY_META,
        completed: true,
        isParent: true,
        onOpen: () => {},
        onToggleComplete: () => {},
      })
    )
  );
  assert.match(html, /COMPLETED/);
});

test('MaterialCard — video card shows duration and Watch action', () => {
  const { MaterialCard } = cardMod;
  const html = normalizeHtml(
    renderToString(
      React.createElement(MaterialCard, {
        material: {
          ...BASE_MATERIAL,
          material_id: 'vid_ck_jw_oneshot',
          material_type: 'video',
          source_name: 'YouTube • JEE Wallah',
          source_url: 'https://www.youtube.com/watch?v=kwPNxC9AgZA',
          duration_min: 333,
        },
        categoryMeta: { ...CATEGORY_META, label: 'Video Lectures' },
        completed: false,
        isParent: false,
        onOpen: () => {},
        onToggleComplete: () => {},
      })
    )
  );
  assert.match(html, /Watch/);
  assert.match(html, /5h 33m/);
  assert.match(html, /Open on YouTube/);
});

test('youtubeEmbedUrl — parses watch URLs and rejects non-YouTube links', () => {
  const { youtubeEmbedUrl } = apiMod;
  assert.strictEqual(
    youtubeEmbedUrl('https://www.youtube.com/watch?v=kwPNxC9AgZA'),
    'https://www.youtube-nocookie.com/embed/kwPNxC9AgZA'
  );
  assert.strictEqual(youtubeEmbedUrl('https://ncert.nic.in/textbook/pdf/lech203.pdf'), null);
  assert.strictEqual(youtubeEmbedUrl(null), null);
  assert.strictEqual(youtubeEmbedUrl(undefined), null);
});

test('studyMaterialsApi.resolve — builds query with repeated subtopics params', async () => {
  const { studyMaterialsApi } = apiMod;
  const calls = [];
  fetchMock = async (url, options) => {
    calls.push({ url, options });
    return {
      ok: true,
      status: 200,
      json: async () => ({ success: true, data: { materials: {}, practice_sets: [] } }),
    };
  };
  await studyMaterialsApi.resolve('JEE_MAIN', 'Chemistry', 'Chemical Kinetics & Equilibrium', [
    'Rate law',
    'Equilibrium constant',
  ], 'child_demo_aarav');
  assert.strictEqual(calls.length, 1);
  const u = new URL(calls[0].url, 'http://localhost');
  assert.strictEqual(u.pathname, '/api/study-materials/resolve');
  assert.strictEqual(u.searchParams.get('exam_type'), 'JEE_MAIN');
  assert.strictEqual(u.searchParams.getAll('subtopics').length, 2);
  assert.strictEqual(u.searchParams.get('student_id'), 'child_demo_aarav');
  assert.match(u.search, /Chemical\+Kinetics/);
});

test('studyMaterialsApi.track + submitPractice — POST bodies and routes', async () => {
  const { studyMaterialsApi } = apiMod;
  const calls = [];
  fetchMock = async (url, options) => {
    calls.push({ url, options: options || {} });
    return {
      ok: true,
      status: 200,
      json: async () => ({ success: true, data: {} }),
    };
  };
  await studyMaterialsApi.track('child_demo_aarav', 'notes_chemical_kinetics', 'complete', 25);
  await studyMaterialsApi.submitPractice('prac_chemical_kinetics', { ck_01: 'B' });

  const u0 = new URL(calls[0].url, 'http://localhost');
  assert.strictEqual(u0.pathname, '/api/study-materials/progress');
  assert.strictEqual(calls[0].options.method, 'POST');
  const body0 = JSON.parse(calls[0].options.body);
  assert.deepStrictEqual(body0, {
    student_id: 'child_demo_aarav',
    material_id: 'notes_chemical_kinetics',
    action: 'complete',
    time_spent_min: 25,
  });
  const u1 = new URL(calls[1].url, 'http://localhost');
  assert.strictEqual(u1.pathname, '/api/study-materials/practice/prac_chemical_kinetics/submit');
  assert.deepStrictEqual(JSON.parse(calls[1].options.body), { answers: { ck_01: 'B' } });
});
