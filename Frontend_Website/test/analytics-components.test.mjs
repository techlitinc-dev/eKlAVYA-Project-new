import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import { renderToString } from 'react-dom/server';
import { createServer } from 'vite';

// Initialize Vite in middleware mode to load .tsx components via SSR in Node ESM
let viteServer;
let components;

test.before(async () => {
  viteServer = await createServer({
    server: { middlewareMode: true },
    appType: 'custom',
  });
  components = await viteServer.ssrLoadModule('./src/components/analytics/index.ts');
});

test.after(async () => {
  if (viteServer) {
    await viteServer.close();
  }
});

// Helper: strip HTML comment tags inserted by React SSR (<!-- -->)
function normalizeHtml(html) {
  return html.replace(/<!--.*?-->/g, '');
}

// ---------------------------------------------------------------------------
// 1. OverviewCard — Valid Report Rendering
// ---------------------------------------------------------------------------
test('1. OverviewCard — Renders complete valid report metrics correctly', () => {
  const { OverviewCard } = components;
  const overview = {
    test_id: 'test_123',
    student_id: 'child_aarav',
    exam_type: 'JEE_MAIN',
    total_score: 180,
    max_score: 300,
    percentage: 60,
    percentile: 88.5,
    accuracy: 75,
    time_taken: 3600,
    total_questions: 75,
    attempted: 60,
    correct: 45,
    incorrect: 15,
    unattempted: 15,
  };

  const html = normalizeHtml(
    renderToString(
      React.createElement(OverviewCard, {
        overview,
        generatedAt: '2026-11-20T10:00:00Z',
      })
    )
  );

  assert.ok(html.includes('data-testid="overview-card"'), 'Must have overview-card container');
  assert.ok(html.includes('role="region"'), 'Must have accessible region role');
  assert.ok(html.includes('aria-label="Assessment Overview"'), 'Must have accessible label');
  assert.ok(html.includes('JEE_MAIN'), 'Must render exam type');
  assert.ok(html.includes('data-testid="overview-total-score"'), 'Must have total score element');
  assert.ok(html.includes('180'), 'Must render total score');
  assert.ok(html.includes('/ 300'), 'Must render max score');
  assert.ok(html.includes('60%'), 'Must render percentage');
  assert.ok(html.includes('75%'), 'Must render accuracy');
  assert.ok(html.includes('data-testid="overview-percentile"'), 'Must render percentile when present');
  assert.ok(html.includes('88.5'), 'Must render percentile value');
  assert.ok(html.includes('data-testid="overview-time-taken"'), 'Must render time taken when present');
  assert.ok(html.includes('60m'), 'Must format time taken (3600s = 60m)');
  assert.ok(html.includes('data-testid="overview-attempted"'), 'Must render attempted questions');
  assert.ok(html.includes('data-testid="overview-correct"'), 'Must render correct answers');
  assert.ok(html.includes('45'), 'Must render correct count');
  assert.ok(html.includes('data-testid="overview-incorrect"'), 'Must render incorrect answers');
  assert.ok(html.includes('15'), 'Must render incorrect count');
  assert.ok(html.includes('data-testid="overview-unattempted"'), 'Must render unattempted answers');
});

// ---------------------------------------------------------------------------
// 2. OverviewCard — Missing Optional Values (Percentile, Time Taken, Date)
// ---------------------------------------------------------------------------
test('2. OverviewCard — Missing optional values (percentile & time_taken strictly hidden when null)', () => {
  const { OverviewCard } = components;
  const overview = {
    test_id: 'test_456',
    student_id: 'child_aarav',
    exam_type: 'NEET',
    total_score: 520,
    max_score: 720,
    percentage: 72.2,
    percentile: null, // Spec: hidden when null
    accuracy: 80,
    time_taken: null, // Nullable
    total_questions: 180,
    attempted: 160,
    correct: 135,
    incorrect: 25,
    unattempted: 20,
  };

  const html = normalizeHtml(
    renderToString(
      React.createElement(OverviewCard, {
        overview,
        generatedAt: null,
      })
    )
  );

  assert.ok(html.includes('data-testid="overview-card"'), 'Must render overview card');
  assert.ok(!html.includes('data-testid="overview-percentile"'), 'Percentile MUST be hidden when null');
  assert.ok(!html.includes('data-testid="overview-time-taken"'), 'Time taken MUST be hidden when null');
  assert.ok(html.includes('NEET'), 'Must display exam type');
  assert.ok(html.includes('520'), 'Must display score');
  assert.ok(html.includes('72%'), 'Must display percentage');
});

// ---------------------------------------------------------------------------
// 3. SubjectAnalysisCard — Subject Rendering
// ---------------------------------------------------------------------------
test('3. SubjectAnalysisCard — Renders subject breakdown, chips, accuracy bar, and AI insights', () => {
  const { SubjectAnalysisCard } = components;
  const subject = {
    subject: 'Physics',
    score: 60,
    max_score: 100,
    percentage: 60,
    accuracy: 80,
    total_questions: 25,
    attempted: 20,
    correct: 16,
    incorrect: 4,
    strengths: ['Mechanics', 'Optics'],
    weaknesses: ['Thermodynamics'],
    top_topics: ['Kinematics', 'Wave Optics'],
    weak_topics: ['Heat Transfer'],
    ai_insights: 'Strong analytical problem solving in Newtonian mechanics.',
  };

  const html = normalizeHtml(
    renderToString(React.createElement(SubjectAnalysisCard, { subject }))
  );

  assert.ok(html.includes('data-testid="subject-card-physics"'), 'Must render subject card');
  assert.ok(html.includes('Physics'), 'Must render subject name');
  assert.ok(html.includes('data-testid="subject-score"'), 'Must render score element');
  assert.ok(html.includes('60'), 'Must display score');
  assert.ok(html.includes('data-testid="subject-accuracy"'), 'Must render accuracy');
  assert.ok(html.includes('80%'), 'Must display accuracy');
  assert.ok(html.includes('Physics accuracy 80 percent'), 'Must provide text alternative for accessibility');
  assert.ok(html.includes('Key Strengths'), 'Must display Key Strengths header');
  assert.ok(html.includes('Mechanics'), 'Must display strength chip');
  assert.ok(html.includes('Optics'), 'Must display strength chip');
  assert.ok(html.includes('Areas to Improve'), 'Must display Areas to Improve header');
  assert.ok(html.includes('Thermodynamics'), 'Must display weakness chip');
  assert.ok(html.includes('Top Topics'), 'Must display Top Topics header');
  assert.ok(html.includes('Kinematics'), 'Must display top topic');
  assert.ok(html.includes('Focus Topics'), 'Must display Focus Topics header');
  assert.ok(html.includes('Heat Transfer'), 'Must display weak topic');
  assert.ok(html.includes('Strong analytical problem solving in Newtonian mechanics.'), 'Must display AI subject insight');
});

// ---------------------------------------------------------------------------
// 4. SubjectAnalysisList — Empty Subject List
// ---------------------------------------------------------------------------
test('4. SubjectAnalysisList — Handles empty subject array gracefully with fallback message', () => {
  const { SubjectAnalysisList } = components;

  const html = normalizeHtml(
    renderToString(React.createElement(SubjectAnalysisList, { subjects: [] }))
  );

  assert.ok(html.includes('No subject-level breakdown available'), 'Must display empty message');
  assert.ok(!html.includes('data-testid="subject-card"'), 'Must not render any subject card');
});

// ---------------------------------------------------------------------------
// 5. TopicAnalysisTable — Priority Badges, Sorting & Recommendation
// ---------------------------------------------------------------------------
test('5. TopicAnalysisTable — Renders HIGH, MEDIUM, and LOW priority badges and sorts HIGH first', () => {
  const { TopicAnalysisTable } = components;
  const topics = [
    {
      topic: 'Thermodynamics',
      subject: 'Physics',
      accuracy: 35,
      total_questions: 10,
      correct: 3,
      incorrect: 7,
      priority: 'HIGH',
      estimated_hours: 6,
      recommendation: 'Review Carnot cycle and entropy formulas.',
    },
    {
      topic: 'Organic Reaction Mechanisms',
      subject: 'Chemistry',
      accuracy: 55,
      total_questions: 8,
      correct: 4,
      incorrect: 4,
      priority: 'MEDIUM',
      estimated_hours: 4,
      recommendation: 'Practice nucleophilic substitution pathways.',
    },
    {
      topic: 'Matrices and Determinants',
      subject: 'Mathematics',
      accuracy: 90,
      total_questions: 10,
      correct: 9,
      incorrect: 1,
      priority: 'LOW',
      estimated_hours: 1,
      recommendation: 'Maintain speed with timed problem sets.',
    },
  ];

  const html = normalizeHtml(
    renderToString(React.createElement(TopicAnalysisTable, { topics }))
  );

  assert.ok(html.includes('data-testid="topic-analysis-card"'), 'Must render topic analysis card');
  assert.ok(html.includes('data-testid="priority-badge-high"'), 'Must render HIGH priority badge');
  assert.ok(html.includes('data-testid="priority-badge-medium"'), 'Must render MEDIUM priority badge');
  assert.ok(html.includes('data-testid="priority-badge-low"'), 'Must render LOW priority badge');
  assert.ok(html.includes('Thermodynamics'), 'Must render high priority topic');
  assert.ok(html.includes('Organic Reaction Mechanisms'), 'Must render medium priority topic');
  assert.ok(html.includes('Matrices and Determinants'), 'Must render low priority topic');
  assert.ok(html.includes('Review Carnot cycle and entropy formulas.'), 'Must include recommendation in DOM');

  // Verify default sort: HIGH appears before MEDIUM, which appears before LOW
  const highIndex = html.indexOf('Thermodynamics');
  const mediumIndex = html.indexOf('Organic Reaction Mechanisms');
  const lowIndex = html.indexOf('Matrices and Determinants');
  assert.ok(highIndex < mediumIndex, 'HIGH priority topic must appear before MEDIUM');
  assert.ok(mediumIndex < lowIndex, 'MEDIUM priority topic must appear before LOW');
});

// ---------------------------------------------------------------------------
// 6. TopicAnalysisTable — Empty Topic List
// ---------------------------------------------------------------------------
test('6. TopicAnalysisTable — Renders empty state when topics list is empty', () => {
  const { TopicAnalysisTable } = components;

  const html = normalizeHtml(
    renderToString(React.createElement(TopicAnalysisTable, { topics: [] }))
  );

  assert.ok(html.includes('data-testid="topic-analysis-empty"'), 'Must render empty state container');
  assert.ok(html.includes('No Topic Analysis Data'), 'Must display empty state headline');
});

// ---------------------------------------------------------------------------
// 7. AiInsightsCard — Nullable Insights & Content Rendering
// ---------------------------------------------------------------------------
test('7. AiInsightsCard — Handles null/empty insights with empty state; renders full insights when present', () => {
  const { AiInsightsCard } = components;

  // 7a: Null insights
  const htmlNull = normalizeHtml(
    renderToString(React.createElement(AiInsightsCard, { insights: null }))
  );
  assert.ok(htmlNull.includes('data-testid="ai-insights-empty"'), 'Must render empty state on null insights');
  assert.ok(htmlNull.includes('AI Insights Unavailable'), 'Must state insights are unavailable');

  // 7b: Empty insights object
  const htmlEmpty = normalizeHtml(
    renderToString(
      React.createElement(AiInsightsCard, {
        insights: {
          strengths: [],
          weaknesses: [],
          learning_patterns: [],
          overall_assessment: '',
          study_strategy: '',
        },
      })
    )
  );
  assert.ok(htmlEmpty.includes('data-testid="ai-insights-empty"'), 'Must render empty state on empty insights');

  // 7c: Populated insights
  const htmlFull = normalizeHtml(
    renderToString(
      React.createElement(AiInsightsCard, {
        insights: {
          strengths: [{ topic: 'Calculus', reason: 'High calculation accuracy in differentiation.' }],
          weaknesses: [{ topic: 'Rotational Motion', reason: 'Struggles with torque equilibrium problems.' }],
          learning_patterns: ['Consistently scores higher in first 30 minutes of exam.'],
          overall_assessment: 'Solid conceptual understanding with targeted weak spots.',
          study_strategy: 'Dedicate 10 hours of revision to rotational motion.',
        },
      })
    )
  );

  assert.ok(htmlFull.includes('data-testid="ai-insights-card"'), 'Must render insights card');
  assert.ok(htmlFull.includes('data-testid="insights-overall-assessment"'), 'Must render overall assessment');
  assert.ok(htmlFull.includes('Solid conceptual understanding with targeted weak spots.'), 'Must display assessment text');
  assert.ok(htmlFull.includes('data-testid="insights-study-strategy"'), 'Must render study strategy');
  assert.ok(htmlFull.includes('Dedicate 10 hours of revision to rotational motion.'), 'Must display strategy text');
  assert.ok(htmlFull.includes('data-testid="insights-strengths-section"'), 'Must render strengths section');
  assert.ok(htmlFull.includes('Calculus'), 'Must render strength topic');
  assert.ok(htmlFull.includes('data-testid="insights-weaknesses-section"'), 'Must render weaknesses section');
  assert.ok(htmlFull.includes('Rotational Motion'), 'Must render weakness topic');
  assert.ok(htmlFull.includes('data-testid="insights-learning-patterns-section"'), 'Must render learning patterns');
});

// ---------------------------------------------------------------------------
// 8. PriorityTopicsList — Empty State & Trajectory Display
// ---------------------------------------------------------------------------
test('8. PriorityTopicsList — Handles empty state and renders trajectory and action items', () => {
  const { PriorityTopicsList } = components;

  // 8a: Empty list
  const htmlEmpty = normalizeHtml(
    renderToString(React.createElement(PriorityTopicsList, { priorityTopics: [] }))
  );
  assert.ok(htmlEmpty.includes('data-testid="priority-topics-empty"'), 'Must render empty state');
  assert.ok(htmlEmpty.includes('No Critical Priority Topics'), 'Must display empty message');

  // 8b: Populated list
  const priorityTopics = [
    {
      topic: 'Rotational Dynamics',
      subject: 'Physics',
      priority: 'HIGH',
      reason: 'Low accuracy in recent diagnostic exam.',
      estimated_hours: 8,
      current_accuracy: 25,
      target_accuracy: 70,
      action_items: [
        'Review angular momentum conservation',
        'Solve 20 past JEE Advanced problems',
      ],
    },
    {
      topic: 'Coordination Compounds',
      subject: 'Chemistry',
      priority: 'LOW',
      reason: 'Minor isomerism errors.',
      estimated_hours: 2,
      current_accuracy: 65,
      target_accuracy: 80,
      action_items: ['Revise Werner theory'],
    },
  ];

  const htmlFull = normalizeHtml(
    renderToString(React.createElement(PriorityTopicsList, { priorityTopics }))
  );

  assert.ok(htmlFull.includes('data-testid="priority-topics-container"'), 'Must render container');
  assert.ok(htmlFull.includes('data-testid="priority-badge-high"'), 'Must render HIGH badge');
  assert.ok(htmlFull.includes('Rotational Dynamics'), 'Must render topic name');
  assert.ok(htmlFull.includes('25%'), 'Must render current accuracy');
  assert.ok(htmlFull.includes('70%'), 'Must render target accuracy');
  assert.ok(htmlFull.includes('≈8 hrs'), 'Must render estimated hours');
  assert.ok(htmlFull.includes('Review angular momentum conservation'), 'Must render action item 1');
  assert.ok(htmlFull.includes('Solve 20 past JEE Advanced problems'), 'Must render action item 2');

  // HIGH priority topic appears before LOW priority topic
  const highPos = htmlFull.indexOf('Rotational Dynamics');
  const lowPos = htmlFull.indexOf('Coordination Compounds');
  assert.ok(highPos < lowPos, 'HIGH priority topic must be sorted first');
});

// ---------------------------------------------------------------------------
// 9. AnalyticsReportViewer — Data Propagation Across All 5 Widgets
// ---------------------------------------------------------------------------
test('9. AnalyticsReportViewer — Composes all 5 shared widgets and supports parent vs student mode', () => {
  const { AnalyticsReportViewer } = components;
  const report = {
    analytics_id: 'analytics_report_999',
    overview: {
      test_id: 'test_full',
      student_id: 'student_aarav',
      exam_type: 'JEE_MAIN',
      total_score: 210,
      max_score: 300,
      percentage: 70,
      percentile: 92.4,
      accuracy: 80,
      time_taken: 5400,
      total_questions: 75,
      attempted: 70,
      correct: 56,
      incorrect: 14,
      unattempted: 5,
    },
    subject_analysis: [
      {
        subject: 'Physics',
        score: 70,
        max_score: 100,
        percentage: 70,
        accuracy: 80,
        total_questions: 25,
        attempted: 24,
        correct: 19,
        incorrect: 5,
        strengths: ['Kinematics'],
        weaknesses: ['Optics'],
        top_topics: ['1D Motion'],
        weak_topics: ['Lenses'],
        ai_insights: 'Good momentum.',
      },
      {
        subject: 'Chemistry',
        score: 75,
        max_score: 100,
        percentage: 75,
        accuracy: 85,
        total_questions: 25,
        attempted: 23,
        correct: 20,
        incorrect: 3,
        strengths: ['Organic'],
        weaknesses: ['Inorganic'],
        top_topics: ['Polymers'],
        weak_topics: ['p-block'],
        ai_insights: 'Strong organic chemistry.',
      },
    ],
    topic_analysis: [
      {
        topic: 'Lenses and Mirrors',
        subject: 'Physics',
        accuracy: 40,
        total_questions: 5,
        correct: 2,
        incorrect: 3,
        priority: 'HIGH',
        estimated_hours: 5,
        recommendation: 'Practice sign conventions.',
      },
    ],
    priority_topics: [
      {
        topic: 'Lenses and Mirrors',
        subject: 'Physics',
        priority: 'HIGH',
        reason: 'Low accuracy in ray diagrams.',
        estimated_hours: 5,
        current_accuracy: 40,
        target_accuracy: 75,
        action_items: ['Review thin lens formula'],
      },
    ],
    ai_insights: {
      strengths: [{ topic: 'Kinematics', reason: 'High calculation accuracy' }],
      weaknesses: [{ topic: 'Optics', reason: 'Sign convention mistakes' }],
      learning_patterns: ['High time management efficiency'],
      overall_assessment: 'Well-rounded performance across subjects.',
      study_strategy: 'Target ray optics before next test.',
    },
  };

  // 9a: Student view with onRetake
  let retakeTriggered = false;
  const htmlStudent = normalizeHtml(
    renderToString(
      React.createElement(AnalyticsReportViewer, {
        report,
        isParentView: false,
        onRetake: () => { retakeTriggered = true; },
      })
    )
  );

  assert.ok(htmlStudent.includes('data-testid="analytics-report-viewer"'), 'Must render viewer container');
  assert.ok(htmlStudent.includes('data-testid="overview-card"'), 'Must propagate to OverviewCard');
  assert.ok(htmlStudent.includes('data-testid="priority-topics-container"'), 'Must propagate to PriorityTopicsList');
  assert.ok(htmlStudent.includes('data-testid="subject-analysis-list"'), 'Must propagate to SubjectAnalysisList');
  assert.ok(htmlStudent.includes('data-testid="topic-analysis-card"'), 'Must propagate to TopicAnalysisTable');
  assert.ok(htmlStudent.includes('data-testid="ai-insights-card"'), 'Must propagate to AiInsightsCard');
  assert.ok(htmlStudent.includes('Practice Similar Test'), 'Student view must have practice/retake button');
  assert.ok(!htmlStudent.includes('Parent Portal View'), 'Student view must not display parent portal badge');

  // 9b: Parent view
  const htmlParent = normalizeHtml(
    renderToString(
      React.createElement(AnalyticsReportViewer, {
        report,
        isParentView: true,
      })
    )
  );
  assert.ok(htmlParent.includes('Parent Portal View'), 'Parent view must show Parent Portal View badge');
  assert.ok(!htmlParent.includes('Practice Similar Test'), 'Parent view must NOT have retake test button');
});

// ---------------------------------------------------------------------------
// 10. Malformed / Incomplete Optional Data Toleration
// ---------------------------------------------------------------------------
test('10. Tolerates malformed or incomplete optional data defensively without crashing', () => {
  const {
    OverviewCard,
    SubjectAnalysisCard,
    TopicAnalysisTable,
    PriorityTopicsList,
    AiInsightsCard,
    AnalyticsReportViewer,
  } = components;

  // Overview with partial/undefined values
  const malformedOverview = {
    test_id: '',
    student_id: '',
    exam_type: '',
    total_score: undefined,
    max_score: 0,
    percentage: NaN,
    percentile: undefined,
    accuracy: -5,
    time_taken: undefined,
    total_questions: 0,
    attempted: undefined,
    correct: undefined,
    incorrect: undefined,
    unattempted: undefined,
  };

  assert.doesNotThrow(() => {
    renderToString(React.createElement(OverviewCard, { overview: malformedOverview }));
  }, 'OverviewCard must not throw on malformed data');

  // Subject with missing arrays
  const malformedSubject = {
    subject: '',
    score: -10,
    max_score: 0,
    percentage: NaN,
    accuracy: NaN,
    total_questions: 0,
    attempted: 0,
    correct: 0,
    incorrect: 0,
    strengths: null,
    weaknesses: undefined,
    top_topics: null,
    weak_topics: undefined,
    ai_insights: null,
  };

  assert.doesNotThrow(() => {
    renderToString(React.createElement(SubjectAnalysisCard, { subject: malformedSubject }));
  }, 'SubjectAnalysisCard must not throw on malformed data');

  // Topic with invalid priority and undefined hours
  const malformedTopics = [
    {
      topic: '',
      subject: '',
      accuracy: NaN,
      total_questions: 0,
      correct: 0,
      incorrect: 0,
      priority: 'UNKNOWN_PRIORITY',
      estimated_hours: undefined,
      recommendation: null,
    },
  ];

  assert.doesNotThrow(() => {
    renderToString(React.createElement(TopicAnalysisTable, { topics: malformedTopics }));
  }, 'TopicAnalysisTable must not throw on malformed data');

  // Priority topic with null action items
  const malformedPriorityTopics = [
    {
      topic: '',
      subject: '',
      priority: 'MEDIUM',
      reason: null,
      estimated_hours: 0,
      current_accuracy: NaN,
      target_accuracy: NaN,
      action_items: null,
    },
  ];

  assert.doesNotThrow(() => {
    renderToString(React.createElement(PriorityTopicsList, { priorityTopics: malformedPriorityTopics }));
  }, 'PriorityTopicsList must not throw on malformed data');

  // Empty/null Report
  assert.doesNotThrow(() => {
    renderToString(React.createElement(AnalyticsReportViewer, { report: null }));
  }, 'AnalyticsReportViewer must not throw on null report');
});
