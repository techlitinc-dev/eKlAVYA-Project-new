import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/diagnostic_test_repository.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_submission_status_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/domain/cbt_submission_gateway.dart';
import 'package:eklavya_app/features/test_engine/presentation/controllers/test_session_controller.dart';
import 'package:eklavya_app/features/test_engine/presentation/providers/test_engine_providers.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGateway implements CbtSubmissionGateway {
  Future<ApiResult<TestResults?>> Function(CbtSubmissionPayload)? onSubmit;
  int calls = 0;

  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async {
    calls++;
    final fn = onSubmit;
    if (fn != null) return fn(payload);
    return ApiSuccess<TestResults?>(
      TestResults(
        testId: payload.testId,
        studentId: payload.studentId,
        totalScore: 24,
        totalMarks: 40,
        percentage: 60.0,
        sectionScores: const <String, SectionScore>{},
        correctCount: 6,
        incorrectCount: 0,
        unattemptedCount: 4,
      ),
    );
  }
}

class _FakeDiagnosticRepo implements DiagnosticTestRepository {
  ApiResult<Map<String, dynamic>> statusRes =
      const ApiSuccess<Map<String, dynamic>>(<String, dynamic>{
    'status': 'scheduled',
  });

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async =>
      ApiSuccess<TestMetadata>(
        TestMetadata(
          testId: testId,
          examType: 'JEE_MAIN',
          studentId: 'stu-sub',
          status: 'in_progress',
        ),
      );

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async =>
      ApiSuccess<TestResults>(
        TestResults(
          testId: testId,
          studentId: 'stu-sub',
          totalScore: 24,
          totalMarks: 40,
          percentage: 60.0,
          sectionScores: const <String, SectionScore>{},
          correctCount: 6,
          incorrectCount: 0,
          unattemptedCount: 4,
        ),
      );

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async =>
      statusRes;

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async =>
      ApiSuccess<DiagnosticTest>(
        DiagnosticTest(
          testId: testId,
          instructions: 'Read carefully.',
          totalMarks: 4,
          durationMinutes: 60,
          sections: const <TestSection>[],
        ),
      );

  @override
  Future<ApiResult<TestStartResponse>> startTest({
    required String testId,
    required String studentId,
  }) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<TestResults>> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  }) async =>
      throw UnimplementedError();
}

class _DummyLegacyLocal implements TestLocalDataSource {
  @override
  Future<void> clearInProgress(String testId) async {}

  @override
  Future<void> clearSubmittedAnswers(String testId) async {}

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async => null;

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => null;

  @override
  Future<bool> isSubmitted(String testId) async => false;

  @override
  Future<void> markSubmitted(String testId) async {}

  @override
  Future<void> saveInProgress(TestProgressBlob blob) async {}

  @override
  Future<void> saveSubmittedAnswers(
    String testId,
    Map<String, String> answers,
  ) async {}
}

class _FakeSessionMgr implements SessionManager {
  final Session _session = const Session(
    actorId: 'stu-sub',
    token: 'jwt',
    refreshToken: 'ref',
    isStudent: true,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Session? get currentSession => _session;

  @override
  Stream<Session?> get activeSession => Stream<Session?>.value(_session);

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => _session;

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

void main() {
  late SharedPreferences prefs;
  late CbtLocalStoreImpl store;
  late _FakeGateway gateway;
  late _FakeDiagnosticRepo repo;
  late _FakeSessionMgr sessionManager;
  late TestSessionController controller;

  const testId = 'sub-606';

  const samplePayload = CbtTestPayload(
    testId: testId,
    title: 'Submission Test',
    durationSeconds: 1200,
    questions: <CbtQuestion>[
      CbtQuestion(
        id: 'q1',
        questionNumber: 1,
        type: CbtQuestionType.mcq,
        statementHtml: '<p>Q1</p>',
        options: <CbtOption>[CbtOption(key: 'A', html: 'A')],
      ),
    ],
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    store = CbtLocalStoreImpl(preferences: prefs);
    gateway = _FakeGateway();
    repo = _FakeDiagnosticRepo();
    sessionManager = _FakeSessionMgr();
    controller = TestSessionController(
      localStore: store,
      gateway: gateway,
      studentIdReader: () => 'stu-sub',
      tickInterval: const Duration(hours: 1),
    );
  });

  Widget buildApp({VoidCallback? onAutoAdvance}) {
    final router = GoRouter(
      initialLocation: AppRoutes.childSubmissionStatusPath(testId),
      routes: <RouteBase>[
        GoRoute(
          path: AppRoutes.childSubmissionStatus,
          builder: (_, _) => ChildSubmissionStatusPage(
            testId: testId,
            autoAdvanceDelay: const Duration(milliseconds: 200),
            onAutoAdvance: onAutoAdvance,
          ),
        ),
        GoRoute(
          path: AppRoutes.childAiProcessing,
          builder: (_, _) => const Scaffold(body: Text('AnalyticsScreen')),
        ),
        GoRoute(
          path: AppRoutes.childDashboard,
          builder: (_, _) => const Scaffold(body: Text('ChildDashboard')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        cbtLocalStoreProvider.overrideWithValue(store),
        diagnosticCbtGatewayProvider.overrideWithValue(gateway),
        diagnosticTestRepositoryProvider.overrideWithValue(repo),
        testLocalDataSourceProvider.overrideWithValue(_DummyLegacyLocal()),
        sessionManagerProvider.overrideWithValue(sessionManager),
        cbtSessionControllerProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('ChildSubmissionStatusPage (Task 6.6)', () {
    testWidgets('renders queued-offline state with connectivity icon and keeps local CBT store intact', (tester) async {
      gateway.onSubmit = (_) async => const ApiFailure<TestResults?>(
            ApiError(
              code: 'NETWORK_UNAVAILABLE',
              type: ApiErrorType.network,
              message: 'No internet',
            ),
          );

      await controller.start(samplePayload);
      controller.saveAndNext(option: 'A');
      await controller.submit();

      await tester.pumpWidget(buildApp());
      await tester.pump();

      expect(find.text('Queued Offline'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.textContaining('will submit when online'), findsOneWidget);
      expect(find.text('Retry Now'), findsOneWidget);
      expect(
        await store.hasSavedSession(studentId: 'stu-sub', testId: testId),
        isTrue,
      );
    });

    testWidgets('renders submitted state with auto-advance notice and clears local CBT store', (tester) async {
      var autoAdvanced = false;
      await controller.start(samplePayload);
      controller.saveAndNext(option: 'A');
      await controller.submit();

      await tester.pumpWidget(buildApp(onAutoAdvance: () => autoAdvanced = true));
      await tester.pump();

      expect(find.text('Test Results'), findsOneWidget);
      expect(find.text('60.0%'), findsOneWidget);
      expect(find.textContaining('Auto-advancing to results'), findsOneWidget);
      expect(
        await store.hasSavedSession(studentId: 'stu-sub', testId: testId),
        isFalse,
      );

      await tester.pump(const Duration(milliseconds: 250));
      expect(autoAdvanced, isTrue);
    });

    testWidgets('treats 409 duplicate-submit as idempotent success and clears local store', (tester) async {
      gateway.onSubmit = (_) async => const ApiFailure<TestResults?>(
            ApiError(
              code: 'CONFLICT',
              type: ApiErrorType.conflict,
              message: 'Already submitted',
              httpStatus: 409,
            ),
          );

      await controller.start(samplePayload);
      await controller.submit();

      await tester.pumpWidget(buildApp());
      await tester.pump();

      expect(find.text('Already Submitted'), findsOneWidget);
      expect(find.textContaining('409 idempotency check'), findsOneWidget);
      expect(find.text('Continue to Analytics'), findsOneWidget);
      expect(
        await store.hasSavedSession(studentId: 'stu-sub', testId: testId),
        isFalse,
      );
    });

    testWidgets('renders error state with retry and clears store only once retry succeeds', (tester) async {
      var attempt = 0;
      gateway.onSubmit = (payload) async {
        attempt++;
        if (attempt == 1) {
          return const ApiFailure<TestResults?>(
            ApiError(
              code: 'SERVER_ERROR',
              type: ApiErrorType.server,
              message: 'Backend unavailable',
              httpStatus: 500,
            ),
          );
        }
        return ApiSuccess<TestResults?>(
          TestResults(
            testId: payload.testId,
            studentId: payload.studentId,
            totalScore: 24,
            totalMarks: 40,
            percentage: 60.0,
            sectionScores: const <String, SectionScore>{},
            correctCount: 6,
            incorrectCount: 0,
            unattemptedCount: 4,
          ),
        );
      };

      await controller.start(samplePayload);
      await controller.submit();

      await tester.pumpWidget(buildApp());
      await tester.pump();

      expect(find.text('Submission failed'), findsOneWidget);
      expect(find.text('Backend unavailable'), findsOneWidget);
      expect(find.text('Retry Submission'), findsOneWidget);
      // Local store still preserved while submission failed.
      expect(
        await store.hasSavedSession(studentId: 'stu-sub', testId: testId),
        isTrue,
      );

      // Retry succeeds and clears local store.
      await tester.tap(find.text('Retry Submission'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('60.0%'), findsOneWidget);
      expect(
        await store.hasSavedSession(studentId: 'stu-sub', testId: testId),
        isFalse,
      );
    });
  });
}
