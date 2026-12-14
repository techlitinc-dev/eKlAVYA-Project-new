import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';

import 'package:eklavya_app/core/design_system/components/glass_button.dart';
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
import 'package:eklavya_app/features/child/presentation/pages/child_test_instructions_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_test_runner_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';
import 'package:eklavya_app/router/routes.dart';

class IntegrationChildSessionManager implements SessionManager {
  Session? _childSession = const Session(
    token: 'child_integration_jwt',
    refreshToken: 'child_integration_refresh',
    actorId: 'child_integ_001',
    displayName: 'Student Aarav',
    isStudent: true,
    obtainedAtEpochMs: 100000,
    expiresInSeconds: 86400,
  );

  @override
  Stream<Session?> get activeSession => Stream.value(_childSession);

  @override
  Session? get currentSession => _childSession;

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {
    _childSession = null;
  }

  @override
  Future<Session?> getSession(Role role) async => _childSession;

  @override
  Future<String> requireToken(Role role) async => 'child_integration_jwt';

  @override
  Future<void> saveChildSession(Session session) async {
    _childSession = session;
  }

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {
    _childSession = session;
  }

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

class IntegrationDiagnosticTestRepository implements DiagnosticTestRepository {
  bool simulateStockBackendBlock = false;

  DiagnosticTest liveTest = const DiagnosticTest(
    testId: 'test_live_001',
    instructions: 'Real exam instructions: attempt all sections diligently.',
    totalMarks: 8,
    durationMinutes: 180,
    sections: [
      TestSection(
        sectionName: 'Physics Section',
        subject: 'Physics',
        totalMarks: 4,
        durationMinutes: 90,
        questions: [
          Question(
            questionId: 'q_phy_01',
            questionNumber: 1,
            questionText: 'What is the speed of light in vacuum?',
            options: {
              'A': '3 x 10^8 m/s',
              'B': '3 x 10^6 m/s',
              'C': '3 x 10^5 km/s',
              'D': 'None of the above',
            },
            marks: 4,
            negativeMarks: -1,
            questionType: 'single_correct',
            subject: 'Physics',
          ),
        ],
      ),
      TestSection(
        sectionName: 'Mathematics Section',
        subject: 'Mathematics',
        totalMarks: 4,
        durationMinutes: 90,
        questions: [
          Question(
            questionId: 'q_math_01',
            questionNumber: 2,
            questionText: 'What is the derivative of e^x?',
            options: {
              'A': 'e^x',
              'B': 'x * e^(x-1)',
              'C': 'ln(x)',
              'D': '1',
            },
            marks: 4,
            negativeMarks: -1,
            questionType: 'single_correct',
            subject: 'Mathematics',
          ),
        ],
      ),
    ],
  );

  TestResults liveResults = const TestResults(
    testId: 'test_live_001',
    studentId: 'child_integ_001',
    totalScore: 8,
    totalMarks: 8,
    percentage: 100.0,
    sectionScores: {
      'Physics': SectionScore(
        sectionName: 'Physics Section',
        score: 4,
        totalMarks: 4,
        correct: 1,
        incorrect: 0,
        unattempted: 0,
      ),
      'Mathematics': SectionScore(
        sectionName: 'Mathematics Section',
        score: 4,
        totalMarks: 4,
        correct: 1,
        incorrect: 0,
        unattempted: 0,
      ),
    },
    correctCount: 2,
    incorrectCount: 0,
    unattemptedCount: 0,
  );

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async {
    if (simulateStockBackendBlock) {
      return const ApiFailure(
        ApiError(
          code: 'TEST_UNAVAILABLE_BACKEND_PENDING',
          message: 'Test unavailable — backend change pending',
          httpStatus: 500,
          type: ApiErrorType.server,
          details: 'TypeError: string indices must be integers',
        ),
      );
    }
    return ApiSuccess(liveTest);
  }

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async {
    if (simulateStockBackendBlock) {
      return const ApiFailure(
        ApiError(
          code: 'TEST_UNAVAILABLE_BACKEND_PENDING',
          message: 'Test unavailable — backend change pending',
          httpStatus: 500,
          type: ApiErrorType.server,
          details: 'TypeError: string indices must be integers',
        ),
      );
    }
    return ApiSuccess(
      TestMetadata(
        testId: testId,
        examType: 'JEE_MAIN',
        studentId: 'child_integ_001',
        generationDate: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
        status: 'scheduled',
      ),
    );
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async {
    return const ApiSuccess({'status': 'scheduled'});
  }

  @override
  Future<ApiResult<TestStartResponse>> startTest({required String testId, required String studentId}) async {
    return ApiSuccess(
      TestStartResponse(
        testId: testId,
        studentId: studentId,
        startTime: DateTime.now().toIso8601String(),
        status: 'in_progress',
        durationMinutes: 180,
        totalQuestions: 2,
      ),
    );
  }

  @override
  Future<ApiResult<TestResults>> submitTest({required String testId, required TestSubmissionRequest request}) async {
    return ApiSuccess(liveResults);
  }

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async {
    return ApiSuccess(liveResults);
  }
}

class IntegrationLocalDataSource implements TestLocalDataSource {
  TestProgressBlob? inProgress;
  bool submitted = false;

  @override
  Future<void> clearInProgress(String testId) async => inProgress = null;

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async => inProgress;

  @override
  Future<bool> isSubmitted(String testId) async => submitted;

  @override
  Future<void> markSubmitted(String testId) async => submitted = true;

  @override
  Future<void> saveInProgress(TestProgressBlob blob) async => inProgress = blob;

  Map<String, String>? submittedAnswers;

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async =>
      submittedAnswers = answers;

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => submittedAnswers;

  @override
  Future<void> clearSubmittedAnswers(String testId) async => submittedAnswers = null;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 09 Test Taking & Submission Integration Flow', () {
    late IntegrationDiagnosticTestRepository repository;
    late IntegrationLocalDataSource localDataSource;
    late IntegrationChildSessionManager sessionManager;

    setUp(() {
      repository = IntegrationDiagnosticTestRepository();
      localDataSource = IntegrationLocalDataSource();
      sessionManager = IntegrationChildSessionManager();
    });

    Widget buildApp({required String initialLocation}) {
      final router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: AppRoutes.childTestInstructions,
            builder: (context, state) {
              final testId = state.pathParameters['testId'] ?? '';
              return ChildTestInstructionsPage(testId: testId);
            },
          ),
          GoRoute(
            path: AppRoutes.childTestRunner,
            builder: (context, state) {
              final testId = state.pathParameters['testId'] ?? '';
              return ChildTestRunnerPage(testId: testId);
            },
          ),
          GoRoute(
            path: AppRoutes.childSubmissionStatus,
            builder: (context, state) {
              final testId = state.pathParameters['testId'] ?? '';
              return ChildSubmissionStatusPage(testId: testId);
            },
          ),
          GoRoute(
            path: AppRoutes.childDashboard,
            builder: (context, state) => const Scaffold(body: Text('Child Dashboard Page')),
          ),
        ],
      );

      return ProviderScope(
        overrides: [
          diagnosticTestRepositoryProvider.overrideWithValue(repository),
          testLocalDataSourceProvider.overrideWithValue(localDataSource),
          sessionManagerProvider.overrideWithValue(sessionManager),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      );
    }

    testWidgets('Demo 1: Stock Backend 500 TypeError produces honest unavailable UI without fake questions', (tester) async {
      repository.simulateStockBackendBlock = true;

      await tester.pumpWidget(
        buildApp(initialLocation: AppRoutes.childTestInstructionsPath('test_stock_blocked')),
      );

      await tester.pumpAndSettle();

      // Honest unavailable capability state
      expect(find.text('Test unavailable — backend change pending'), findsOneWidget);
      expect(find.textContaining('Gap #4 / Gap #7'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Verify no fake questions or mock attempts are rendered
      expect(find.text('Question 1 of'), findsNothing);
      expect(find.text('Start Test'), findsNothing);
    });

    testWidgets('Demo 2: Backend-fixed real test flow: start -> answer all -> palette review -> submit -> live results', (tester) async {
      repository.simulateStockBackendBlock = false;

      await tester.pumpWidget(
        buildApp(initialLocation: AppRoutes.childTestInstructionsPath('test_live_001')),
      );

      await tester.pumpAndSettle();

      // 1. Instructions & derived facts
      expect(find.text('Test Instructions'), findsOneWidget);
      expect(find.text('Diagnostic Assessment'), findsOneWidget);
      expect(find.text('180 Minutes'), findsOneWidget);
      expect(find.text('8 Total Marks'), findsOneWidget);
      expect(find.text('Scheme: +4 / -1'), findsOneWidget);

      // Complete candidate declarations
      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(checkboxes.at(i));
        await tester.pumpAndSettle();
        await tester.tap(checkboxes.at(i));
        await tester.pump();
      }

      // Start test
      final startBtn = find.text('Start Test');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // Confirm dialog
      expect(find.text('Start Test?'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Start Test').last);
      await tester.pumpAndSettle();

      // 2. Question 1 (MCQ)
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('What is the speed of light in vacuum?'), findsOneWidget);

      await tester.tap(find.text('3 x 10^8 m/s'));
      await tester.pumpAndSettle();

      // Next
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      // 3. Question 2 (MCQ)
      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.text('What is the derivative of e^x?'), findsOneWidget);

      await tester.tap(find.text('e^x'));
      await tester.pumpAndSettle();

      // Palette check
      await tester.tap(find.byTooltip('Question Palette'));
      await tester.pumpAndSettle();

      expect(find.text('Question Palette'), findsOneWidget);
      expect(find.text('Answered (2)'), findsOneWidget);

      // Dismiss palette
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();

      // 4. Submit
      await tester.tap(find.text('Submit Test'));
      await tester.pumpAndSettle();

      expect(find.text('Submit Test?'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Confirm & Submit'));
      await tester.pumpAndSettle();

      // 5. Verify ResultCard
      expect(find.text('Test Results'), findsOneWidget);
      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('Physics Section'), findsOneWidget);
      expect(find.text('Mathematics Section'), findsOneWidget);
      expect(find.text('Continue to Analytics'), findsOneWidget);
      expect(find.text('Back to Dashboard'), findsOneWidget);
    });
  });
}
