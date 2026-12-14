import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/presentation/controllers/ai_processing_controller.dart';
import 'package:eklavya_app/features/analytics/presentation/pages/ai_processing_status_page.dart';
import 'package:eklavya_app/features/analytics/presentation/pages/child_results_page.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/ai_insights_card.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/analytics_report_viewer.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/overview_card.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/priority_topics_list.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/subject_analysis_card.dart';
import 'package:eklavya_app/features/analytics/presentation/widgets/topic_analysis_table.dart';

class FakeWidgetsSessionManager implements SessionManager {
  Session? current;

  FakeWidgetsSessionManager([this.current]);

  @override
  Session? get currentSession => current;

  @override
  Stream<Session?> get activeSession => Stream.value(current);

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {
    current = null;
  }

  @override
  Future<Session?> getSession(Role role) async => current;

  @override
  Future<String> requireToken(Role role) async => current?.token ?? '';

  @override
  Future<void> saveChildSession(Session session) async {
    current = session;
  }

  @override
  Future<void> saveParentSession(Session session) async {
    current = session;
  }

  @override
  Future<void> saveSession(Role role, Session session) async {
    current = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

late SharedPreferences testPreferences;

Widget createTestApp({
  required Widget child,
  List<dynamic> overrides = const [],
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(testPreferences),
      ...overrides.cast(),
    ],
    child: MaterialApp(
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  const sampleOverview = AnalyticsOverview(
    testId: 'test_123',
    studentId: 'child_456',
    examType: 'JEE_MAIN',
    totalScore: 195,
    maxScore: 300,
    percentage: 65.0,
    percentile: 91.2,
    accuracy: 78.5,
    timeTaken: 5400,
    totalQuestions: 75,
    attempted: 65,
    correct: 51,
    incorrect: 14,
    unattempted: 10,
  );

  const sampleSubject = SubjectAnalysis(
    subject: 'Physics',
    score: 65,
    maxScore: 100,
    percentage: 65.0,
    accuracy: 80.0,
    totalQuestions: 25,
    attempted: 22,
    correct: 18,
    incorrect: 4,
    strengths: ['Optics', 'Thermodynamics'],
    weaknesses: ['Rotational Mechanics'],
    aiInsights: 'Strong conceptual clarity in Modern Physics.',
    topTopics: ['Optics'],
    weakTopics: ['Rotational Mechanics'],
  );

  const sampleTopic = TopicAnalysis(
    topic: 'Rotational Mechanics',
    subject: 'Physics',
    accuracy: 38.0,
    totalQuestions: 6,
    correct: 2,
    incorrect: 4,
    priority: 'HIGH',
    estimatedHours: 10.0,
    recommendation: 'Solve 20 parallel axis theorem problems.',
    performanceLevel: 'weak',
    gapFromBenchmark: 22.0,
  );

  const sampleInsights = AnalyticsInsights(
    strengths: [
      {'topic': 'Modern Physics', 'reason': 'Flawless photoelectric effect accuracy'}
    ],
    weaknesses: [
      {'topic': 'Rotational Mechanics', 'reason': 'Struggles with angular momentum conservation'}
    ],
    learningPatterns: ['High speed in physical chemistry, slower in rotational mechanics'],
    overallAssessment: 'Excellent performance across chemistry and physics basics.',
    studyStrategy: 'Dedicate 1.5 hours daily to mechanics drill.',
  );

  const sampleWeakTopic = PriorityTopic(
    topic: 'Rotational Mechanics',
    subject: 'Physics',
    priority: 'HIGH',
    reason: 'Frequent multi-concept questions in JEE',
    estimatedHours: 10.0,
    currentAccuracy: 38.0,
    targetAccuracy: 75.0,
    actionItems: ['Read HC Verma Chapter 10', 'Practice torque equilibrium'],
  );

  const sampleReport = AnalyticsReport(
    analyticsId: 'analytics_report_001',
    overview: sampleOverview,
    subjectAnalysis: [sampleSubject],
    topicAnalysis: [sampleTopic],
    aiInsights: sampleInsights,
    priorityTopics: [sampleWeakTopic],
    generatedAt: '2026-11-02T10:00:00Z',
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testPreferences = await SharedPreferences.getInstance();
  });

  group('Shared Analytics Widgets Tests', () {
    testWidgets('OverviewCard renders score, percentage, metrics, and counters', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(child: const OverviewCard(overview: sampleOverview)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
      expect(find.text('78.5%'), findsOneWidget); // accuracy
      expect(find.text('91.2 %ile'), findsOneWidget); // percentile
      expect(find.text('90m 0s'), findsOneWidget); // 5400s formatted
      expect(find.text('Performance Breakdown'), findsOneWidget);
      expect(find.text('65'), findsWidgets); // attempted
      expect(find.text('51'), findsWidgets); // correct
    });

    testWidgets('SubjectAnalysisCard renders accuracy bar, chips, and AI insights', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(child: const SubjectAnalysisCard(subject: sampleSubject)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Physics'), findsOneWidget);
      expect(find.text('65 / 100 (65.0%)'), findsOneWidget);
      expect(find.text('Optics'), findsWidgets);
      expect(find.text('Rotational Mechanics'), findsWidgets);
      expect(find.text('Strong conceptual clarity in Modern Physics.'), findsOneWidget);
      // Accessible semantics check
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == 'Physics accuracy 80.0 percent',
        ),
        findsOneWidget,
      );
    });

    testWidgets('TopicAnalysisTable renders rows, priority pill, and expands recommendation', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(child: const TopicAnalysisTable(topics: [sampleTopic])),
      );
      await tester.pumpAndSettle();

      expect(find.text('Topic Analysis'), findsOneWidget);
      expect(find.text('Rotational Mechanics'), findsOneWidget);
      expect(find.text('38.0%'), findsOneWidget);
      expect(find.text('HIGH'), findsOneWidget);
      expect(find.text('≈10 h'), findsOneWidget);
      expect(find.text('weak'), findsOneWidget);

      // Tap to expand recommendation
      await tester.tap(find.text('Rotational Mechanics'));
      await tester.pumpAndSettle();

      expect(find.text('Solve 20 parallel axis theorem problems.'), findsOneWidget);
    });

    testWidgets('AiInsightsCard renders assessment, study strategy, and bullets', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(child: const AiInsightsCard(insights: sampleInsights)),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Insights & Study Strategy'), findsOneWidget);
      expect(find.text('Excellent performance across chemistry and physics basics.'), findsOneWidget);
      expect(find.text('Dedicate 1.5 hours daily to mechanics drill.'), findsOneWidget);
      expect(find.text('Modern Physics — Flawless photoelectric effect accuracy'), findsOneWidget);
      expect(find.text('Rotational Mechanics — Struggles with angular momentum conservation'), findsOneWidget);
    });

    testWidgets('AiInsightsCard renders nothing when insights is null (§1.5)', (tester) async {
      await tester.pumpWidget(
        createTestApp(child: const AiInsightsCard(insights: null)),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Insights & Study Strategy'), findsNothing);
    });

    testWidgets('PriorityTopicsList renders target accuracy and checklist items', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(
          child: const PriorityTopicsList(weakTopics: [sampleWeakTopic]),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('High Priority Focus Areas'), findsOneWidget);
      expect(find.text('Rotational Mechanics'), findsOneWidget);
      expect(find.text('38%'), findsOneWidget);
      expect(find.text('75% Target'), findsOneWidget);
      expect(find.text('Frequent multi-concept questions in JEE'), findsOneWidget);
      expect(find.text('Read HC Verma Chapter 10'), findsOneWidget);
      expect(find.text('Practice torque equilibrium'), findsOneWidget);
    });

    testWidgets('AnalyticsReportViewer renders all shared sections without synthetic data', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(
          child: const AnalyticsReportViewer(report: sampleReport),
          overrides: [
            reportInsightsProvider('analytics_report_001').overrideWith((ref) => sampleInsights),
            reportWeakTopicsProvider('analytics_report_001').overrideWith((ref) => [sampleWeakTopic]),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('Physics'), findsWidgets);
      expect(find.text('Topic Analysis'), findsOneWidget);
      expect(find.text('AI Insights & Study Strategy'), findsOneWidget);
      expect(find.text('High Priority Focus Areas'), findsOneWidget);
    });
  });

  group('AiProcessingStatusPage Widget Tests', () {
    testWidgets('renders indeterminate progress, status pill, and cancel button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(
          child: const AiProcessingStatusPage(testId: 'test_123'),
          overrides: [
            aiProcessingControllerProvider('test_123').overrideWith((ref) {
              final controller = AiProcessingController(
                childRepository: ref.watch(childAnalyticsRepositoryProvider),
                localDataSource: ref.watch(analyticsLocalDataSourceProvider),
                delayFn: (_) async {},
              );
              return controller;
            }),
          ],
        ),
      );
      await tester.pump();

      expect(find.text('Analyzing your performance'), findsOneWidget);
      expect(find.text('This usually takes under a minute.'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
    });
  });

  group('ChildResultsPage Tests', () {
    testWidgets('renders report detail when analyticsId provided', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        createTestApp(
          child: const ChildResultsPage(analyticsId: 'analytics_report_001'),
          overrides: [
            analyticsReportProvider('analytics_report_001').overrideWith((ref) => sampleReport),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test Report'), findsOneWidget);
      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('Performance Breakdown'), findsOneWidget);
    });

    testWidgets('renders history list when analyticsId is null', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1080, 1920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sessionManager = FakeWidgetsSessionManager(
        const Session(
          token: 'token_123',
          refreshToken: 'refresh_123',
          actorId: 'child_456',
          isStudent: true,
          obtainedAtEpochMs: 0,
          expiresInSeconds: 3600,
        ),
      );

      await tester.pumpWidget(
        createTestApp(
          child: const ChildResultsPage(),
          overrides: [
            sessionManagerProvider.overrideWithValue(sessionManager),
            studentAnalyticsHistoryProvider('child_456').overrideWith((ref) => [sampleReport]),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My Results'), findsOneWidget);
      expect(find.text('JEE_MAIN'), findsOneWidget);
      expect(find.text('65.0%'), findsOneWidget);
      expect(find.text('Analyzed'), findsOneWidget);
    });
  });
}
