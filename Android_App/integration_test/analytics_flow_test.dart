import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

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
import 'package:eklavya_app/features/child/presentation/pages/child_submission_status_page.dart';
import 'package:eklavya_app/router/routes.dart';

class FakeIntegSessionManager implements SessionManager {
  Session? current;

  FakeIntegSessionManager([this.current]);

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

class IntegrationChildAnalyticsRepository implements ChildAnalyticsRepository {
  AnalyticsReport liveReport = const AnalyticsReport(
    analyticsId: 'analytics_integ_001',
    overview: AnalyticsOverview(
      testId: 'test_integ_101',
      studentId: 'child_integ_001',
      examType: 'JEE_MAIN',
      totalScore: 220,
      maxScore: 300,
      percentage: 73.3,
      accuracy: 85.0,
      totalQuestions: 75,
      attempted: 65,
      correct: 55,
      incorrect: 10,
      unattempted: 10,
    ),
    subjectAnalysis: [
      SubjectAnalysis(
        subject: 'Chemistry',
        score: 75,
        maxScore: 100,
        percentage: 75.0,
        accuracy: 88.0,
        totalQuestions: 25,
        attempted: 22,
        correct: 19,
        incorrect: 3,
        strengths: ['Organic Chemistry'],
        weaknesses: ['Electrochemistry'],
        topTopics: ['Organic Chemistry'],
        weakTopics: ['Electrochemistry'],
      ),
    ],
    topicAnalysis: [
      TopicAnalysis(
        topic: 'Electrochemistry',
        subject: 'Chemistry',
        accuracy: 40.0,
        totalQuestions: 5,
        correct: 2,
        incorrect: 3,
        priority: 'HIGH',
        estimatedHours: 6.0,
        recommendation: 'Review Nernst equation problems.',
      ),
    ],
    aiInsights: AnalyticsInsights(
      strengths: [
        {'topic': 'Organic Chemistry', 'reason': 'High reaction mechanism accuracy'}
      ],
      weaknesses: [
        {'topic': 'Electrochemistry', 'reason': 'Electrode potential sign conventions'}
      ],
      learningPatterns: ['High confidence in reaction mechanisms'],
      overallAssessment: 'Excellent performance in chemistry.',
      studyStrategy: 'Revise galvanic cells.',
    ),
    priorityTopics: [
      PriorityTopic(
        topic: 'Electrochemistry',
        subject: 'Chemistry',
        priority: 'HIGH',
        reason: 'Core chapter in physical chemistry',
        estimatedHours: 6.0,
        currentAccuracy: 40.0,
        targetAccuracy: 80.0,
        actionItems: ['Practice 15 Nernst equation questions'],
      ),
    ],
  );

  @override
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  }) async {
    return const ApiSuccess(
      AnalyticsResponse(
        analyticsId: 'analytics_integ_001',
        status: 'pending',
      ),
    );
  }

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    return ApiSuccess(liveReport);
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async =>
      ApiSuccess([liveReport]);

  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async =>
      ApiSuccess(liveReport.aiInsights);

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(String analyticsId) async =>
      ApiSuccess(liveReport.priorityTopics);
}

class IntegrationLocalDataSource implements AnalyticsLocalDataSource {
  final Map<String, Map<String, String>> answers = {};
  final Map<String, String> lastAnalytics = {};
  final Map<String, AnalyticsReport> cached = {};

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async {
    this.answers[testId] = answers;
  }

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => answers[testId];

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
  Future<AnalyticsReport?> getCachedReport(String analyticsId) async => cached[analyticsId];

  Future<void> clearCache() async => cached.clear();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AI Analytics Integration Flow: Submission -> Status -> Report Viewer', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 1920));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final repo = IntegrationChildAnalyticsRepository();
    final local = IntegrationLocalDataSource();
    local.answers['test_integ_101'] = {'1': 'B', '2': 'D'};

    final sessionManager = FakeIntegSessionManager(
      const Session(
        token: 'token_integ',
        refreshToken: 'refresh_integ',
        actorId: 'child_integ_001',
        isStudent: true,
        obtainedAtEpochMs: 0,
        expiresInSeconds: 3600,
      ),
    );

    final router = GoRouter(
      initialLocation: AppRoutes.childSubmissionStatusPath('test_integ_101'),
      routes: [
        GoRoute(
          path: AppRoutes.childSubmissionStatus,
          builder: (context, state) =>
              ChildSubmissionStatusPage(testId: state.pathParameters['testId'] ?? ''),
        ),
        GoRoute(
          path: AppRoutes.childAiProcessing,
          builder: (context, state) =>
              AiProcessingStatusPage(testId: state.pathParameters['testId'] ?? ''),
        ),
        GoRoute(
          path: AppRoutes.childResultsDetail,
          builder: (context, state) =>
              ChildResultsPage(analyticsId: state.pathParameters['analyticsId'] ?? ''),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionManagerProvider.overrideWithValue(sessionManager),
          childAnalyticsRepositoryProvider.overrideWithValue(repo),
          analyticsRepositoryProvider.overrideWithValue(repo),
          analyticsLocalDataSourceProvider.overrideWithValue(local),
          aiProcessingControllerProvider('test_integ_101').overrideWith((ref) {
            return AiProcessingController(
              childRepository: repo,
              localDataSource: local,
              delayFn: (_) async {},
            );
          }),
          analyticsReportProvider('analytics_integ_001').overrideWith((ref) => repo.liveReport),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verify SubmissionResultScreen
    expect(find.text('Test Submitted Successfully'), findsOneWidget);
    expect(find.text('Continue to Analytics'), findsOneWidget);

    // 2. Navigate to AI Status
    await tester.tap(find.text('Continue to Analytics'));
    await tester.pump();

    // 3. Status page loads
    expect(find.text('Analyzing your performance'), findsOneWidget);

    // 4. Trigger processing
    final controller = ProviderScope.containerOf(
      tester.element(find.byType(AiProcessingStatusPage)),
    ).read(aiProcessingControllerProvider('test_integ_101').notifier);

    await controller.startProcessing(
      testId: 'test_integ_101',
      studentId: 'child_integ_001',
    );

    await tester.pumpAndSettle();

    // 5. Arrived on ChildResultsPage detail view
    expect(find.text('Test Report'), findsOneWidget);
    expect(find.text('Chemistry'), findsWidgets);
    expect(find.text('Electrochemistry'), findsWidgets);
    expect(find.text('High Priority Focus Areas'), findsOneWidget);
    expect(find.text('AI Insights & Study Strategy'), findsOneWidget);

    // 6. Confirm answers map cleared
    expect(local.answers.containsKey('test_integ_101'), isFalse);
  });
}
