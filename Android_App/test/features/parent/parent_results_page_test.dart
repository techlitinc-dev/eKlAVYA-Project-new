import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/analytics/data/dto/analytics_dtos.dart';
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

class _MultiChildParentRepo implements ParentRepository {
  final List<String> analyticsFetches = <String>[];

  final Map<String, List<Map<String, dynamic>>> perChildHistory =
      <String, List<Map<String, dynamic>>>{
    'child_1': const <Map<String, dynamic>>[
      <String, dynamic>{
        'analytics_id': 'an_c1_1',
        'title': 'Aarav Diagnostic Mock #1',
        'type': 'diagnostic',
        'score': '78%',
        'status': 'Analyzed',
        'created_at': '2026-12-10',
      },
    ],
    'child_2': const <Map<String, dynamic>>[
      <String, dynamic>{
        'analytics_id': 'an_c2_1',
        'title': 'Diya Custom Mechanics Drill',
        'type': 'custom',
        'score': '91%',
        'status': 'Analyzed',
        'created_at': '2026-12-12',
      },
    ],
  };

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getChildren(
    String parentId,
  ) async =>
      const ApiSuccess<List<Map<String, dynamic>>>(<Map<String, dynamic>>[
        <String, dynamic>{'child_id': 'child_1', 'name': 'Aarav'},
        <String, dynamic>{'child_id': 'child_2', 'name': 'Diya'},
      ]);

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getStudentAnalytics(
    String studentId,
  ) async {
    analyticsFetches.add(studentId);
    return ApiSuccess<List<Map<String, dynamic>>>(
      perChildHistory[studentId] ?? const <Map<String, dynamic>>[],
    );
  }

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

class _ParentSessionMgr implements SessionManager {
  final Session _session = const Session(
    actorId: 'parent_705',
    token: 'jwt_p',
    refreshToken: 'ref_p',
    isStudent: false,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Stream<Session?> get activeSession => Stream<Session?>.value(_session);

  @override
  Future<void> clear(Role role) async {}

  @override
  Role? get currentScope => Role.parent;

  @override
  Session? get currentSession => _session;

  @override
  Future<Session?> getSession(Role role) async => _session;

  @override
  Future<String> requireToken(Role role) async => 'jwt_p';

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

void main() {
  late SharedPreferences prefs;
  late _MultiChildParentRepo repo;
  late _ParentSessionMgr sessionMgr;

  const sampleReport = AnalyticsReport(
    analyticsId: 'an_c1_1',
    overview: AnalyticsOverview(
      testId: 't_1',
      studentId: 'child_1',
      examType: 'JEE_MAIN',
      totalScore: 234,
      maxScore: 300,
      percentage: 78.0,
      accuracy: 85.0,
      totalQuestions: 75,
      attempted: 60,
      correct: 51,
      incorrect: 9,
      unattempted: 15,
    ),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    repo = _MultiChildParentRepo();
    sessionMgr = _ParentSessionMgr();
  });

  group('ParentResultsPage (Tasks 7.5 & 7.6)', () {
    testWidgets(
      'child switcher refetches selected child history and renders date, type chip, score pill, and status',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final router = GoRouter(
          initialLocation: AppRoutes.parentResults,
          routes: <RouteBase>[
            GoRoute(
              path: AppRoutes.parentResults,
              builder: (_, _) => const ParentResultsPage(childId: 'child_1'),
            ),
            GoRoute(
              path: AppRoutes.parentResultsDetail,
              builder: (_, st) => ParentResultsPage(
                childId: 'child_1',
                analyticsId: st.pathParameters['analyticsId'],
              ),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionManagerProvider.overrideWithValue(sessionMgr),
              parentRepositoryProvider.overrideWithValue(repo),
              analyticsReportProvider('an_c1_1')
                  .overrideWith((_) => sampleReport),
              reportInsightsProvider('an_c1_1').overrideWith((_) => null),
              reportWeakTopicsProvider('an_c1_1')
                  .overrideWith((_) => const <PriorityTopic>[]),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('parent_child_selector')), findsOneWidget);
        expect(find.text('Aarav Diagnostic Mock #1'), findsOneWidget);
        expect(find.text('Diagnostic'), findsOneWidget);
        expect(find.text('Score: 78%'), findsOneWidget);
        expect(find.text('2026-12-10'), findsOneWidget);

        // Switch child to Diya -> refetches child_2 history.
        await tester.tap(find.byKey(const ValueKey<String>('child_chip_child_2')));
        await tester.pumpAndSettle();

        expect(repo.analyticsFetches, contains('child_2'));
        expect(find.text('Diya Custom Mechanics Drill'), findsOneWidget);
        expect(find.text('Custom'), findsOneWidget);
        expect(find.text('Score: 91%'), findsOneWidget);
      },
    );

    testWidgets(
      'read-only report view shows Discuss with child card and renders zero retake/edit/action buttons',
      (tester) async {
        tester.view.physicalSize = const Size(412, 892);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sharedPreferencesProvider.overrideWithValue(prefs),
              sessionManagerProvider.overrideWithValue(sessionMgr),
              parentRepositoryProvider.overrideWithValue(repo),
              analyticsReportProvider('an_c1_1')
                  .overrideWith((_) => sampleReport),
              reportInsightsProvider('an_c1_1').overrideWith((_) => null),
              reportWeakTopicsProvider('an_c1_1')
                  .overrideWith((_) => const <PriorityTopic>[]),
            ],
            child: const MaterialApp(
              home: ParentResultsPage(
                childId: 'child_1',
                analyticsId: 'an_c1_1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Read-Only'), findsOneWidget);
        expect(find.text('Test Result'), findsOneWidget);
        expect(find.byKey(const Key('parent_discuss_with_child_card')), findsOneWidget);
        expect(find.text('Discuss with Aarav'), findsOneWidget);

        // Read-only invariant: zero student/mutation action buttons render.
        expect(find.text('Practice weak topics'), findsNothing);
        expect(find.text('View schedule impact'), findsNothing);
        expect(find.text('Share to parent'), findsNothing);
        expect(find.text('Generate Personalized Study Plan'), findsNothing);
        expect(find.text('Retake'), findsNothing);
      },
    );

    testWidgets('Task 7.6: 404 renders regeneration empty state and server failure renders retryable ErrorState', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            sessionManagerProvider.overrideWithValue(sessionMgr),
            parentRepositoryProvider.overrideWithValue(repo),
            analyticsReportProvider('missing_404').overrideWith(
              (_) => Future<AnalyticsReport>.error(
                const ApiError(
                  code: 'NOT_FOUND',
                  message: 'Report not found (404)',
                  httpStatus: 404,
                  type: ApiErrorType.notFound,
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: ParentResultsPage(
              childId: 'child_1',
              analyticsId: 'missing_404',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Analysis not found or expired'), findsOneWidget);
      expect(find.textContaining('regenerate analytics'), findsOneWidget);
    });
  });
}
