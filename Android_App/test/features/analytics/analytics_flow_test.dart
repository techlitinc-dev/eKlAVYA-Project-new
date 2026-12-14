import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/analytics/data/datasources/analytics_local_data_source.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
import 'package:eklavya_app/features/analytics/domain/repositories/analytics_repository.dart';
import 'package:eklavya_app/features/analytics/presentation/controllers/ai_processing_controller.dart';
import 'package:eklavya_app/features/analytics/presentation/pages/ai_processing_status_page.dart';
import 'package:eklavya_app/features/analytics/presentation/pages/child_results_page.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:eklavya_app/features/child/domain/repositories/diagnostic_test_repository.dart';
import 'package:eklavya_app/features/child/presentation/controllers/test_session_controller.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_submission_status_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';
import 'package:eklavya_app/router/routes.dart';

class MockDiagnosticRepo implements DiagnosticTestRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class MockDiagnosticLocal implements TestLocalDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class FakeFlowSessionManager implements SessionManager {
  Session? current;

  FakeFlowSessionManager([this.current]);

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

class FlowTestChildAnalyticsRepository implements ChildAnalyticsRepository {
  late AnalyticsReport targetReport;
  int triggerCount = 0;
  int reportCount = 0;

  @override
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  }) async {
    triggerCount++;
    return const ApiSuccess(
      AnalyticsResponse(
        analyticsId: 'analytics_flow_001',
        status: 'pending',
      ),
    );
  }

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    reportCount++;
    return ApiSuccess(targetReport);
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async =>
      ApiSuccess([targetReport]);

  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async =>
      ApiSuccess(targetReport.aiInsights);

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async =>
      ApiSuccess(targetReport.priorityTopics);
}

class FlowTestLocalDataSource implements AnalyticsLocalDataSource {
  final Map<String, Map<String, String>> answers = {};
  final Map<String, String> lastAnalytics = {};
  final Map<String, AnalyticsReport> cached = {};

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    this.answers[testId] = answers;
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async =>
      answers[testId];

  @override
  Future<void> clearSubmittedAnswers(String testId) async {
    answers.remove(testId);
  }

  @override
  Future<void> saveLastAnalyticsId(String testId, String analyticsId) async {
    lastAnalytics[testId] = analyticsId;
  }

  @override
  Future<String?> getLastAnalyticsId(String testId) async => lastAnalytics[testId];

  @override
  Future<void> cacheReport(AnalyticsReport report) async {
    if (report.analyticsId != null) {
      cached[report.analyticsId!] = report;
    }
  }

  @override
  Future<AnalyticsReport?> getCachedReport(String analyticsId) async =>
      cached[analyticsId];

  Future<void> clearCache() async => cached.clear();
}

void main() {
  late FlowTestChildAnalyticsRepository repo;
  late FlowTestLocalDataSource local;
  late FakeFlowSessionManager sessionManager;

  const sampleReport = AnalyticsReport(
    analyticsId: 'analytics_flow_001',
    overview: AnalyticsOverview(
      testId: 'test_phase10_flow',
      studentId: 'child_student_99',
      examType: 'JEE_MAIN',
      totalScore: 210,
      maxScore: 300,
      percentage: 70.0,
      accuracy: 82.0,
      totalQuestions: 75,
      attempted: 60,
      correct: 50,
      incorrect: 10,
      unattempted: 15,
    ),
    subjectAnalysis: [
      SubjectAnalysis(
        subject: 'Mathematics',
        score: 70,
        maxScore: 100,
        percentage: 70.0,
        accuracy: 85.0,
        totalQuestions: 25,
        attempted: 20,
        correct: 17,
        incorrect: 3,
        strengths: ['Calculus'],
        weaknesses: ['Vectors'],
        topTopics: ['Calculus'],
        weakTopics: ['Vectors'],
      ),
    ],
    topicAnalysis: [
      TopicAnalysis(
        topic: 'Vectors & 3D',
        subject: 'Mathematics',
        accuracy: 45.0,
        totalQuestions: 5,
        correct: 2,
        incorrect: 3,
        priority: 'HIGH',
        estimatedHours: 8.0,
        recommendation: 'Focus on cross product theorems.',
      ),
    ],
    aiInsights: AnalyticsInsights(
      strengths: [
        {'topic': 'Calculus', 'reason': 'High differentiation accuracy'}
      ],
      weaknesses: [
        {'topic': 'Vectors & 3D', 'reason': 'Confusion in angle between planes'}
      ],
      learningPatterns: ['Consistently fast on integration'],
      overallAssessment: 'Strong analytical skills in pure mathematics.',
      studyStrategy: 'Revise 3D coordinate geometry.',
    ),
    priorityTopics: [
      PriorityTopic(
        topic: 'Vectors & 3D',
        subject: 'Mathematics',
        priority: 'HIGH',
        reason: 'High frequency in section B',
        estimatedHours: 8.0,
        currentAccuracy: 45.0,
        targetAccuracy: 80.0,
        actionItems: ['Complete NCERT Exemplar chapter 10'],
      ),
    ],
  );

  late SharedPreferences testPreferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    testPreferences = await SharedPreferences.getInstance();

    repo = FlowTestChildAnalyticsRepository();
    repo.targetReport = sampleReport;
    local = FlowTestLocalDataSource();
    local.answers['test_phase10_flow'] = {'1': 'A', '2': 'C'};

    sessionManager = FakeFlowSessionManager(
      const Session(
        token: 'token_jwt',
        refreshToken: 'refresh_jwt',
        actorId: 'child_student_99',
        isStudent: true,
        obtainedAtEpochMs: 0,
        expiresInSeconds: 3600,
      ),
    );
  });

  testWidgets('End-to-end Handoff Flow: Submission Result -> AI Status -> Results Page', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 1920));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = GoRouter(
      initialLocation: AppRoutes.childSubmissionStatusPath('test_phase10_flow'),
      routes: [
        GoRoute(
          path: AppRoutes.childSubmissionStatus,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            return ChildSubmissionStatusPage(testId: testId);
          },
        ),
        GoRoute(
          path: AppRoutes.childAiProcessing,
          builder: (context, state) {
            final testId = state.pathParameters['testId'] ?? '';
            return AiProcessingStatusPage(testId: testId);
          },
        ),
        GoRoute(
          path: AppRoutes.childResultsDetail,
          builder: (context, state) {
            final analyticsId = state.pathParameters['analyticsId'] ?? '';
            return ChildResultsPage(analyticsId: analyticsId);
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(testPreferences),
          sessionManagerProvider.overrideWithValue(sessionManager),
          diagnosticTestRepositoryProvider.overrideWithValue(MockDiagnosticRepo()),
          testLocalDataSourceProvider.overrideWithValue(MockDiagnosticLocal()),
          testSessionControllerProvider('test_phase10_flow').overrideWith((ref) {
            final c = TestSessionController(
              repository: MockDiagnosticRepo(),
              localDataSource: MockDiagnosticLocal(),
              sessionManager: sessionManager,
            );
            c.state = const TestSessionState(
              status: TestSessionStatus.submitted,
              testId: 'test_phase10_flow',
            );
            return c;
          }),
          childAnalyticsRepositoryProvider.overrideWithValue(repo),
          analyticsRepositoryProvider.overrideWithValue(repo),
          analyticsLocalDataSourceProvider.overrideWithValue(local),
          aiProcessingControllerProvider('test_phase10_flow').overrideWith((ref) {
            final controller = AiProcessingController(
              childRepository: repo,
              localDataSource: local,
              delayFn: (_) async {},
            );
            return controller;
          }),
          analyticsReportProvider('analytics_flow_001').overrideWith((ref) => sampleReport),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Confirm we are on SubmissionResultScreen
    expect(find.text('Test Submitted Successfully'), findsOneWidget);
    expect(find.text('Continue to Analytics'), findsOneWidget);

    // 2. Tap Continue to Analytics
    await tester.tap(find.text('Continue to Analytics'));
    // GAP-034: build the pushed route and observe its initial Pending frame
    // before the processing controller advances its state.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 3. Status page loads and triggers processing
    expect(find.text('Analyzing your performance'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);

    // 4. Controller completes and triggers navigation to results
    final controller = ProviderScope.containerOf(
      tester.element(find.byType(AiProcessingStatusPage)),
    ).read(aiProcessingControllerProvider('test_phase10_flow').notifier);

    await controller.startProcessing(
      testId: 'test_phase10_flow',
      studentId: 'child_student_99',
    );

    await tester.pumpAndSettle();

    // 5. Arrived on ChildResultsPage detail view!
    expect(find.text('Test Report'), findsOneWidget);
    expect(find.text('Test Result'), findsOneWidget);
    expect(find.text('Mathematics'), findsWidgets);
    expect(find.text('Vectors & 3D'), findsWidgets);
    expect(find.text('AI Insights & Study Strategy'), findsOneWidget);
    expect(find.text('High Priority Focus Areas'), findsOneWidget);

    // 6. Verify submitted answers were cleared per §5
    expect(local.answers.containsKey('test_phase10_flow'), isFalse);
  });
}
