import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

if (!global.localStorage) {
  const store = new Map();
  global.localStorage = {
    getItem: (k) => store.get(k) ?? null,
    setItem: (k, v) => store.set(k, String(v)),
    removeItem: (k) => store.delete(k),
    clear: () => store.clear(),
  };
}

test('SuperAdmin Content Page Suite (Task 9.6)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminContent.tsx');
  const {
    SuperAdminContent,
    parseKeyTakeaways,
    validateBranchCutoffRow,
    isSeededCardDeleteConflict,
  } = mod;

  await t.test('1. validates cutoff matrix ranks, parses takeaways, and detects seeded card 409 guard', () => {
    assert.deepEqual(parseKeyTakeaways('First\nSecond, Third'), ['First', 'Second', 'Third']);

    const bad = validateBranchCutoffRow({ cutoffs: { OPEN: '0', OBC: '1200' } });
    assert.equal(bad.ok, false);

    const good = validateBranchCutoffRow({
      cutoffs: { OPEN: '420', OBC: '980' },
      seats: '90',
    });
    assert.equal(good.ok, true);
    assert.equal(good.cutoffs.OPEN, 420);
    assert.equal(good.seats, 90);

    const seededErr = {
      isAxiosError: true,
      message: 'Conflict',
      response: {
        status: 409,
        data: { error: { code: 'SEEDED_CARD', message: 'Cannot delete seeded card without force' } },
      },
    };
    assert.equal(isSeededCardDeleteConflict(seededErr), true);
  });

  await t.test('2. SSR renders Flashcards & Colleges Cutoffs tabs with mocked data', () => {
    const fcHtml = renderToString(
      React.createElement(SuperAdminContent, {
        initialTab: 'flashcards',
        initialFlashcards: {
          status: true,
          totalCount: 1,
          cards: [
            {
              cardId: 'fc_gauss_1',
              subjectId: 'physics',
              chapterName: 'Electrostatics',
              title: 'Gauss Flux Law',
              frontText: 'Enclosed flux formula',
              backFormulaHtml: '$q/\\varepsilon_0$',
              keyTakeaways: ['Closed surface only'],
              is_seeded: true,
            },
          ],
        },
        initialColleges: { status: true, totalCount: 0, colleges: [] },
      })
    );
    assert.ok(fcHtml.includes('fc_gauss_1'));
    assert.ok(fcHtml.includes('Gauss Flux Law'));
    assert.ok(fcHtml.includes('Seeded'));
    assert.ok(fcHtml.includes('1 takeaway(s)'));

    const colHtml = renderToString(
      React.createElement(SuperAdminContent, {
        initialTab: 'cutoffs',
        initialFlashcards: { status: true, totalCount: 0, cards: [] },
        initialColleges: {
          status: true,
          totalCount: 1,
          colleges: [
            {
              id: 'iit_bombay',
              name: 'IIT Bombay',
              type: 'IIT',
              city: 'Mumbai',
              state: 'MH',
              branches: [
                { branchCode: 'CSE', branchName: 'Computer Science', seats: 120, cutoffs: {} },
              ],
            },
          ],
        },
      })
    );
    assert.ok(colHtml.includes('IIT Bombay'));
    assert.ok(colHtml.includes('Edit Cutoffs'));
    assert.ok(colHtml.includes('1 branches'));
  });
});
