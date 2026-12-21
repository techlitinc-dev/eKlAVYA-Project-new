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

test('SuperAdmin Questions CMS Page Suite (Task 9.5)', async (t) => {
  const viteServer = await createServer({
    server: { middlewareMode: true, hmr: false },
    appType: 'custom',
  });
  t.after(() => viteServer.close());

  const mod = await viteServer.ssrLoadModule('./src/superadmin/pages/SuperAdminQuestions.tsx');
  const {
    SuperAdminQuestions,
    validateQuestionPayload,
    validatePyqPdfFile,
    normalizeImportErrors,
    executePublishToggle,
    MAX_PYQ_PDF_BYTES,
  } = mod;

  await t.test('1. editor validation mirrors backend year/text/MCQ/NAT/marks bounds', () => {
    const validMcq = {
      exam: 'JEE Main',
      subject: 'Physics',
      chapter: 'Electrostatics',
      topic: 'Gauss Law',
      year: 2024,
      type: 'MCQ',
      statementHtml: 'Statement',
      solutionHtml: 'Solution',
      options: [
        { id: 'A', text: '1' },
        { id: 'B', text: '2' },
        { id: 'C', text: '3' },
        { id: 'D', text: '4' },
      ],
      correctOption: 'A',
      correctMarks: 4,
      negativeMarks: -1,
    };
    assert.deepEqual(validateQuestionPayload(validMcq), []);

    const badYearAndChapter = {
      ...validMcq,
      year: 1965,
      chapter: 'x'.repeat(201),
      correctOption: 'Z',
    };
    const errs = validateQuestionPayload(badYearAndChapter);
    assert.ok(errs.some((m) => m.includes('1970') && m.includes('2100')));
    assert.ok(errs.some((m) => m.includes('200')));
    assert.ok(errs.some((m) => m.includes('A, B, C, or D')));

    const badNat = {
      ...validMcq,
      type: 'NAT',
      numericalAnswer: undefined,
      numericalTolerance: 0,
    };
    const natErrs = validateQuestionPayload(badNat);
    assert.ok(natErrs.some((m) => m.includes('numeric answer')));
    assert.ok(natErrs.some((m) => m.includes('greater than 0')));
  });

  await t.test('2. CSV error table renders imported/skipped/error rows cleanly in Import tab SSR', () => {
    const importRes = {
      status: true,
      dry_run: true,
      imported: 12,
      skipped: 3,
      errors: [
        { row: 4, message: 'year must be between 1970 and 2100' },
        { row: 9, error: 'Missing required solution_html' },
      ],
    };

    const normalized = normalizeImportErrors(importRes);
    assert.equal(normalized.length, 2);
    assert.equal(normalized[0].row, 4);

    const html = renderToString(
      React.createElement(SuperAdminQuestions, {
        initialTab: 'import',
        initialQuestions: { status: true, totalCount: 0, questions: [] },
        initialImportResult: importRes,
      })
    );

    assert.ok(html.includes('12 imported'));
    assert.ok(html.includes('3 skipped'));
    assert.ok(html.includes('2 errors'));
    assert.ok(html.includes('Row 4'));
    assert.ok(html.includes('year must be between 1970 and 2100'));
    assert.ok(html.includes('Row 9'));
    assert.ok(html.includes('Missing required solution_html'));
  });

  await t.test('3. publish toggle flips visibility non-optimistically and SSR renders StatusPill state', async () => {
    const draftQuestion = {
      id: 'q_phy_1',
      examId: 'jee_main',
      exam: 'JEE Main',
      subjectId: 'physics',
      subject: 'Physics',
      chapterId: 'rot',
      chapter: 'Rotational Motion',
      topicId: 'moi',
      topic: 'Moment of Inertia',
      year: 2024,
      shift: 'Shift 1',
      type: 'MCQ',
      difficulty: 'medium',
      revisionZone: 'high_yield',
      ncertPages: '',
      statementHtml: 'Stmt',
      correctMarks: 4,
      negativeMarks: -1,
      solutionHtml: 'Sol',
      published: false,
    };

    const htmlDraft = renderToString(
      React.createElement(SuperAdminQuestions, {
        initialTab: 'bank',
        initialQuestions: { status: true, totalCount: 1, questions: [draftQuestion] },
      })
    );
    assert.ok(htmlDraft.includes('Unpublished'));
    assert.ok(htmlDraft.includes('Publish'));

    const toggled = await executePublishToggle(draftQuestion, async (id, nextPub) => {
      assert.equal(id, 'q_phy_1');
      assert.equal(nextPub, true);
      return { status: true, question: { ...draftQuestion, published: true } };
    });
    assert.equal(toggled.ok, true);
    assert.equal(toggled.question.published, true);
  });

  await t.test('4. Coverage, Reports, and PDF pre-validation (>25MB / non-PDF rejected) work accurately', () => {
    assert.equal(validatePyqPdfFile({ name: 'paper.txt', size: 1024 }).ok, false);
    assert.equal(validatePyqPdfFile({ name: 'paper.pdf', size: MAX_PYQ_PDF_BYTES + 1 }).ok, false);
    assert.equal(validatePyqPdfFile({ name: 'jee_2024.pdf', size: 1024 * 500 }).ok, true);

    const covHtml = renderToString(
      React.createElement(SuperAdminQuestions, {
        initialTab: 'coverage',
        initialQuestions: { status: true, totalCount: 10, questions: [] },
        initialCoverage: {
          status: true,
          totalQuestions: 512,
          by_exam_subject: [
            {
              exam: 'JEE Main',
              subject: 'Physics',
              chapters_covered: 18,
              questions_count: 210,
              pct_with_solutions: 96.5,
              duplicate_candidates_count: 2,
            },
          ],
          dataQuality: {
            missingExplanation: ['q1'],
            missingAnswerKey: [],
            unpublished: ['q2'],
          },
        },
      })
    );
    assert.ok(covHtml.includes('512'));
    assert.ok(covHtml.includes('96.5%'));

    const repHtml = renderToString(
      React.createElement(SuperAdminQuestions, {
        initialTab: 'reports',
        initialQuestions: { status: true, totalCount: 10, questions: [] },
        initialReports: {
          status: true,
          total: 1,
          items: [
            {
              report_id: 'rep_95',
              question_id: 'q_phy_1',
              reason: 'wrong_answer',
              issue_type: 'wrong_answer',
              status: 'open',
              report_count: 4,
            },
          ],
        },
        initialDocuments: {
          status: true,
          documents: [
            {
              document_id: 'doc_1',
              filename: 'jee_2024_shift1.pdf',
              exam_id: 'jee_main',
              year: 2024,
              sha256: 'abc123deadbeef99',
              size_bytes: 204800,
              uploaded_at: new Date().toISOString(),
            },
          ],
        },
      })
    );
    assert.ok(repHtml.includes('rep_95'));
    assert.ok(repHtml.includes('4 report(s)'));
    assert.ok(repHtml.includes('Mark Fixed'));
  });
});
