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
import 'package:eklavya_app/features/analytics/presentation/pages/child_results_page.dart';
import 'package:eklavya_app/features/analytics/presentation/providers/analytics_providers.dart';
import 'package:eklavya_app/features/parent/data/dto/parent_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/parent_repository.dart';
import 'package:eklavya_app/features/parent/presentation/pages/parent_results_page.dart';
import 'package:eklavya_app/features/parent/presentation/providers/parent_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ErrorContractAnalyticsRepo implements ChildAnalyticsRepository {
  ApiResult<AnalyticsReport> Function(String analyticsId)? onGetReport;
  ApiResult<List<AnalyticsReport>> Function(String studentId)? onGetHistory;
  int getReportCalls = 0;

  @override
  Future<ApiResult<AnalyticsInsights?>> getInsights(String analyticsId) async =>
      const ApiSuccess<AnalyticsInsights?>(null);

  @override
  Future<ApiResult<AnalyticsReport>> getReport(String analyticsId) async {
    getReportCalls++;
    final fn = onGetReport;
    if (fn != null) return fn(analyticsId);
    return const ApiFailure<AnalyticsReport>(
      ApiError(
        code: 'NOT_FOUND',
        message: 'Report expired',
        httpStatus: 404,
        type: ApiErrorType.notFound,
      ),
    );
  }

  @override
  Future<ApiResult<List<AnalyticsReport>>> getStudentHistory(
    String studentId, {
    int limit = 10,
    int offset = 0,
  }) async {
    final fn = onGetHistory;
    if (fn != null) return fn(studentId);
    return const ApiSuccess<List<AnalyticsReport>>(<AnalyticsReport>[]);
  }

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
        AnalyticsResponse(analyticsId: 'an_poll_706', status: 'pending'),
      );
}

class _MemoryLocal implements AnalyticsLocalDataSource {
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

class _FakeSessionMgr implements SessionManager {
  _FakeSessionMgr({required bool isStudent})
      : _s = Session(
          actorId: isStudent ? 'child_706' : 'parent_706',
          token: 'jwt',
          refreshToken: 'ref',
          isStudent: isStudent,
          obtainedAtEpochMs: 0,
          expiresInSeconds: 3600,
        );

  final Session _s;

  @override
  Stream<Session?> get activeSession => Stream<Session?>.value(_s);

  @override
  Future<void> clear(Role role) async {}

  @override
  Role? get currentScope => _s.isStudent ? Role.child : Role.parent;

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

class _StubParentRepo implements ParentRepository {
  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getChildren(
    String parentId,
  ) async =>
      const ApiSuccess<List<Map<String, dynamic>>>(<Map<String, dynamic>>[
        <String, dynamic>{'child_id': 'child_706', 'name': 'Aarav'},
      ]);

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getStudentAnalytics(
    String studentId,
  ) async =>
      const ApiSuccess<List<Map<String, dynamic>>>(<Map<String, dynamic>>[]);

  @override
  Future<ApiResult<VerificationResponse>> confirmEmailCode(
    String email,
    String code,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<VerificationResponse>> confirmPhoneOtp(
    String phone,
    String otp,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Goal>> createGoal(String childId, GoalRequest request) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Map<String, dynamic>>> createStudentAccount(
    String parentId,
    Map<String, dynamic> data,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<ChildDashboard>> getDashboard(String childId) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<List<Goal>>> getGoals(String childId) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<NotificationSettings>> getNotificationSettings(
    String parentId,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<WeeklyReport>> getWeeklyReport(
    String childId, {
    String? weekStart,
  }) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<AuthResponse>> registerSimple(
    SimpleRegisterRequest request,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<AuthResponse>> registerWithEmail(
    EmailRegisterRequest request,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<AuthResponse>> registerWithGoogle(
    GoogleRegisterRequest request,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<AuthResponse>> registerWithPhone(
    PhoneRegisterRequest request,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Map<String, dynamic>>> requestStudentLinkOtp(
    String parentId,
    String studentEmail,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<EmailVerificationSendResponse>> sendEmailCode(
    String email,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<PhoneOtpSendResponse>> sendPhoneOtp(String phone) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Map<String, dynamic>>> unlinkChild(
    String parentId,
    String childId,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Goal>> updateGoal(
    String childId,
    String goalId,
    GoalUpdateRequest request,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<NotificationSettings>> updateNotificationSettings(
    NotificationSettings settings,
  ) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Map<String, dynamic>>> verifyStudentLinkOtp(
    String parentId,
    String studentEmail,
    String otp,
  ) async =>
      throw UnimplementedError();
}

void main() {
  late SharedPreferences prefs;
  late _ErrorContractAnalyticsRepo analyticsRepo;

  const sampleReport = AnalyticsReport(
    analyticsId: 'an_ok',
    overview: AnalyticsOverview(
      testId: 't_ok',
      studentId: 'child_706',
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
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    analyticsRepo = _ErrorContractAnalyticsRepo();
  });

  group('Phase 07 Task 7.6 Error & Retry Contract', () {
    testWidgets(
      'ChildResultsPage renders dedicated regeneration empty state on HTTP 404 even when message lacks 404 text',
      (tester) async {
        analyticsRepo.onGetReport = (_) => const ApiFailure<AnalyticsReport>(
              ApiError(
                code: 'REPORT_EXPIRED',
                message: 'Analytics payload expired on server',
                httpStatus: 404,
                type: ApiErrorType.notFound,
              ),
            );

        final router = GoRouter(
          initialLocation: AppRoutes.childResultsDetailPath('an_404'),
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.childResultsDetail,
              builder: (_, st) => ChildResultsPage(
                analyticsId: st.pathParameters['analyticsId'],
              ),
            ),
            GoRoute(
              path: AppRoutes.childTestList,
              builder: (_, _) => const Scaffold(body: Text('TestsHubPage')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionManagerProvider.overrideWithValue(
                _FakeSessionMgr(isStudent: true),
              ),
              childAnalyticsRepositoryProvider.overrideWithValue(analyticsRepo),
              analyticsRepositoryProvider.overrideWithValue(analyticsRepo),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Analysis not found or expired'), findsOneWidget);
        expect(find.textContaining('regenerate it from your test page'), findsOneWidget);
        expect(find.text('Go to Tests'), findsOneWidget);

        await tester.tap(find.text('Go to Tests'));
        await tester.pumpAndSettle();
        expect(find.text('TestsHubPage'), findsOneWidget);
      },
    );

    testWidgets('ChildResultsPage renders ErrorState on 500 failure and recovers when Retry succeeds', (tester) async {
      var shouldFail = true;
      analyticsRepo.onGetReport = (_) {
        if (shouldFail) {
          return const ApiFailure<AnalyticsReport>(
            ApiError(
              code: 'SERVER_ERROR',
              message: 'Analytics engine temporarily unavailable',
              httpStatus: 500,
              type: ApiErrorType.server,
            ),
          );
        }
        return const ApiSuccess<AnalyticsReport>(sampleReport);
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(
              _FakeSessionMgr(isStudent: true),
            ),
            childAnalyticsRepositoryProvider.overrideWithValue(analyticsRepo),
            analyticsRepositoryProvider.overrideWithValue(analyticsRepo),
          ],
          child: const MaterialApp(
            home: ChildResultsPage(analyticsId: 'an_retry'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load analysis'), findsOneWidget);
      expect(
        find.text('Analytics engine temporarily unavailable'),
        findsOneWidget,
      );

      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Test Result'), findsOneWidget);
      expect(analyticsRepo.getReportCalls, 2);
    });

    testWidgets('ParentResultsPage renders ErrorState on 500 failure and recovers when Retry succeeds', (tester) async {
      var shouldFail = true;
      analyticsRepo.onGetReport = (_) {
        if (shouldFail) {
          return const ApiFailure<AnalyticsReport>(
            ApiError(
              code: 'SERVER_ERROR',
              message: 'Database timeout',
              httpStatus: 500,
              type: ApiErrorType.server,
            ),
          );
        }
        return const ApiSuccess<AnalyticsReport>(sampleReport);
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(
              _FakeSessionMgr(isStudent: false),
            ),
            childAnalyticsRepositoryProvider.overrideWithValue(analyticsRepo),
            analyticsRepositoryProvider.overrideWithValue(analyticsRepo),
            parentRepositoryProvider.overrideWithValue(_StubParentRepo()),
          ],
          child: const MaterialApp(
            home: ParentResultsPage(
              childId: 'child_706',
              analyticsId: 'an_p_retry',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load analysis'), findsOneWidget);
      expect(find.text('Database timeout'), findsOneWidget);

      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Test Result'), findsOneWidget);
      expect(analyticsRepo.getReportCalls, 2);
    });

    testWidgets('AiProcessingStatusPage stops polling cleanly on widget dispose without setState-after-dispose', (tester) async {
      late AiProcessingController createdController;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(
              _FakeSessionMgr(isStudent: true),
            ),
            childAnalyticsRepositoryProvider.overrideWithValue(analyticsRepo),
            analyticsLocalDataSourceProvider.overrideWithValue(_MemoryLocal()),
            aiProcessingControllerProvider('test_dispose').overrideWith((ref) {
              createdController = AiProcessingController(
                childRepository: analyticsRepo,
                localDataSource: _MemoryLocal(),
                pollIntervals: const <int>[1, 1, 1],
              );
              // ignore: discarded_futures
              createdController.startProcessing(
                testId: 'test_dispose',
                studentId: 'child_706',
              );
              return createdController;
            }),
          ],
          child: const MaterialApp(
            home: AiProcessingStatusPage(testId: 'test_dispose'),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 50));
      expect(createdController.mounted, isTrue);

      // Unmount widget while polling timers are pending.
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Done'))));
      await tester.pump(const Duration(seconds: 2));

      expect(createdController.mounted, isFalse);
      expect(tester.takeException(), isNull);
    });
  });
}
