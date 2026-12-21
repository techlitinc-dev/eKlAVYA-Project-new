import 'package:eklavya_app/core/network/api_error.dart';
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
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAnalyticsRepo implements ChildAnalyticsRepository {
  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async =>
      const ApiSuccess<AnalyticsInsights?>(null);

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async =>
      const ApiFailure<AnalyticsReport>(
        ApiError(
          code: 'NOT_FOUND',
          message: 'Pending',
          httpStatus: 404,
          type: ApiErrorType.notFound,
        ),
      );

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async =>
      const ApiSuccess<List<AnalyticsReport>>(<AnalyticsReport>[]);

  @override
  Future<ApiResult<List<PriorityTopic>>> getWeakTopics(
    String analyticsId,
  ) async =>
      const ApiSuccess<List<PriorityTopic>>(<PriorityTopic>[]);

  @override
  Future<ApiResult<AnalyticsResponse>> triggerAnalysis({
    required String testId,
    required String studentId,
    required Map<String, String> answers,
    bool includeAiInsights = true,
    bool useCache = true,
  }) async =>
      const ApiSuccess<AnalyticsResponse>(
        AnalyticsResponse(analyticsId: 'an_1', status: 'pending'),
      );
}

class _StubLocal implements AnalyticsLocalDataSource {
  @override
  Future<void> cacheReport(AnalyticsReport report) async {}

  @override
  Future<void> clearSubmittedAnswers(String testId) async {}

  @override
  Future<AnalyticsReport?> getCachedReport(String analyticsId) async => null;

  @override
  Future<String?> getLastAnalyticsId(String testId) async => null;

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => null;

  @override
  Future<void> saveLastAnalyticsId(String testId, String analyticsId) async {}

  @override
  Future<void> saveSubmittedAnswers(
    String testId,
    Map<String, String> answers,
  ) async {}
}

class _StubSessionMgr implements SessionManager {
  final Session _s = const Session(
    actorId: 'child_1',
    token: 'jwt',
    refreshToken: 'ref',
    isStudent: true,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Stream<Session?> get activeSession => Stream<Session?>.value(_s);

  @override
  Future<void> clear(Role role) async {}

  @override
  Role? get currentScope => Role.child;

  @override
  Session? get currentSession => _s;

  @override
  Future<Session?> getSession(Role role) async => _s;

  @override
  Future<String> requireToken(Role role) async => 'jwt';

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(
    Role role,
    String token,
    String refreshToken, {
    int? expiresInSeconds,
  }) async {}
}

class _TestAiController extends AiProcessingController {
  _TestAiController(AiProcessingState initial)
      : super(
          childRepository: _StubAnalyticsRepo(),
          localDataSource: _StubLocal(),
          delayFn: (_) async {},
        ) {
    state = initial;
  }

  bool cancelled = false;
  bool retried = false;

  @override
  void cancel() {
    cancelled = true;
    super.cancel();
  }

  @override
  Future<void> retry() async {
    retried = true;
  }
}

void main() {
  late SharedPreferences prefs;
  const testId = 'diag_702';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
  });

  Widget buildApp(_TestAiController controller) {
    final router = GoRouter(
      initialLocation: AppRoutes.childAiStatusPath(testId),
      routes: <RouteBase>[
        GoRoute(
          path: AppRoutes.childAiProcessing,
          builder: (_, _) => const AiProcessingStatusPage(testId: testId),
        ),
        GoRoute(
          path: AppRoutes.childResultsDetail,
          builder: (_, state) => Scaffold(
            body: Center(
              child: Text('ResultsDetail:${state.pathParameters['analyticsId']}'),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.childSubmissionStatus,
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('RawScoreFallback')),
          ),
        ),
        GoRoute(
          path: AppRoutes.childDashboard,
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('ChildDashboard')),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        sessionManagerProvider.overrideWithValue(_StubSessionMgr()),
        childAnalyticsRepositoryProvider.overrideWithValue(_StubAnalyticsRepo()),
        analyticsLocalDataSourceProvider.overrideWithValue(_StubLocal()),
        aiProcessingControllerProvider(testId).overrideWith((_) => controller),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('AiProcessingStatusPage (Task 7.2)', () {
    testWidgets('renders Analyzing with AI sheen bar and step labels when polling', (tester) async {
      final controller = _TestAiController(
        const AiProcessingState(
          status: AiProcessingStatus.polling,
          step: AiProcessingStep.topicAnalysis,
          testId: testId,
          elapsedSeconds: 6,
        ),
      );

      await tester.pumpWidget(buildApp(controller));
      await tester.pump();

      expect(find.text('Analyzing with AI'), findsOneWidget);
      expect(find.byKey(const Key('ai_lavender_sheen_bar')), findsOneWidget);
      expect(find.text('Scoring responses'), findsOneWidget);
      expect(find.text('Topic analysis'), findsOneWidget);
      expect(find.text('Strategy generation'), findsOneWidget);
      // GAP-040: No prediction placeholder when API did not provide one.
      expect(find.byKey(const Key('ai_premium_prediction_card')), findsNothing);
    });

    testWidgets('ready transition auto-navigates to results detail & omits unprovided prediction card', (tester) async {
      final controller = _TestAiController(
        const AiProcessingState(
          status: AiProcessingStatus.polling,
          testId: testId,
        ),
      );

      await tester.pumpWidget(buildApp(controller));
      await tester.pump();

      controller.state = const AiProcessingState(
        status: AiProcessingStatus.completed,
        testId: testId,
        analyticsId: 'an_ready_1',
        report: AnalyticsReport(
          analyticsId: 'an_ready_1',
          overview: AnalyticsOverview(
            testId: testId,
            studentId: 'child_1',
            examType: 'JEE_MAIN',
            totalScore: 200,
            maxScore: 300,
            percentage: 66.7,
            accuracy: 80.0,
            totalQuestions: 75,
            attempted: 60,
            correct: 50,
            incorrect: 10,
            unattempted: 15,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('ResultsDetail:an_ready_1'), findsOneWidget);
    });

    testWidgets('renders failed state with retry and View Raw Score fallback', (tester) async {
      final controller = _TestAiController(
        const AiProcessingState(
          status: AiProcessingStatus.failedRetryable,
          testId: testId,
          errorMessage: 'Pipeline interrupted',
        ),
      );

      await tester.pumpWidget(buildApp(controller));
      await tester.pump();

      expect(find.text('Analysis Delayed'), findsWidgets);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('View Raw Score'), findsOneWidget);

      await tester.tap(find.text('View Raw Score'));
      await tester.pumpAndSettle();
      expect(find.text('RawScoreFallback'), findsOneWidget);
      expect(controller.cancelled, isTrue);
    });

    testWidgets('renders honest timeout state with Retry, View Raw Score, and Contact Support', (tester) async {
      final controller = _TestAiController(
        const AiProcessingState(
          status: AiProcessingStatus.failedRetryable,
          isTimedOut: true,
          testId: testId,
        ),
      );

      await tester.pumpWidget(buildApp(controller));
      await tester.pump();

      expect(find.text('Analysis Timed Out'), findsOneWidget);
      expect(find.text('Timed Out'), findsOneWidget);
      expect(find.text('Retry Analysis'), findsOneWidget);
      expect(find.text('View Raw Score'), findsOneWidget);
      expect(find.text('Contact Support'), findsOneWidget);

      await tester.tap(find.text('Contact Support'));
      await tester.pumpAndSettle();
      expect(find.text('Support & Diagnostics'), findsOneWidget);
      expect(find.textContaining('support@eklavya.ai'), findsOneWidget);
    });

    testWidgets('renders GAP-040 premium prediction card ONLY when API returns prediction metadata', (tester) async {
      final controller = _TestAiController(
        const AiProcessingState(
          status: AiProcessingStatus.polling,
          testId: testId,
          report: AnalyticsReport(
            analyticsId: 'an_pred',
            overview: AnalyticsOverview(
              testId: testId,
              studentId: 'child_1',
              examType: 'JEE_MAIN',
              totalScore: 220,
              maxScore: 300,
              percentage: 73.3,
              accuracy: 85.0,
              totalQuestions: 75,
              attempted: 60,
              correct: 55,
              incorrect: 5,
              unattempted: 15,
            ),
            metadata: <String, dynamic>{
              'prediction_gated': true,
            },
          ),
        ),
      );

      await tester.pumpWidget(buildApp(controller));
      await tester.pump();

      expect(find.byKey(const Key('ai_premium_prediction_card')), findsOneWidget);
      expect(
        find.text('Available with eKlAVYA Premium analytics.'),
        findsOneWidget,
      );
    });
  });
}
