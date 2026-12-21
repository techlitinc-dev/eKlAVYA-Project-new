import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import 'package:eklavya_app/features/child/presentation/controllers/test_session_controller.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_submission_status_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_test_instructions_page.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_test_runner_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';

class MockTestRepo implements DiagnosticTestRepository {
  ApiResult<DiagnosticTest>? testRes;
  ApiResult<TestMetadata>? metaRes;
  ApiResult<Map<String, dynamic>>? statusRes;
  ApiResult<TestStartResponse>? startRes;
  ApiResult<TestResults>? submitRes;
  ApiResult<TestResults>? resultsRes;

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async => testRes!;

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async => metaRes!;

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async => statusRes!;

  @override
  Future<ApiResult<TestStartResponse>> startTest({required String testId, required String studentId}) async =>
      startRes ??
      ApiSuccess(TestStartResponse(
        testId: testId,
        studentId: studentId,
        startTime: DateTime.now().toIso8601String(),
        status: 'in_progress',
        durationMinutes: 180,
        totalQuestions: 2,
      ));

  @override
  Future<ApiResult<TestResults>> submitTest({required String testId, required TestSubmissionRequest request}) async =>
      submitRes!;

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async => resultsRes!;
}

class MockLocalSource implements TestLocalDataSource {
  TestProgressBlob? blob;
  bool submitted = false;

  @override
  Future<void> clearInProgress(String testId) async => blob = null;

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async => blob;

  @override
  Future<bool> isSubmitted(String testId) async => submitted;

  @override
  Future<void> markSubmitted(String testId) async => submitted = true;

  @override
  Future<void> saveInProgress(TestProgressBlob b) async => blob = b;

  Map<String, String>? submittedAnswers;

  @override
  Future<void> saveSubmittedAnswers(String testId, Map<String, String> answers) async =>
      submittedAnswers = answers;

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => submittedAnswers;

  @override
  Future<void> clearSubmittedAnswers(String testId) async => submittedAnswers = null;
}

class MockSessionMgr implements SessionManager {
  Session? s = const Session(
    actorId: 'child_123',
    token: 'jwt',
    refreshToken: 'ref',
    isStudent: true,
    obtainedAtEpochMs: 0,
    expiresInSeconds: 3600,
  );

  @override
  Session? get currentSession => s;

  @override
  Stream<Session?> get activeSession => Stream.value(s);

  @override
  Role? get currentScope => Role.child;

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<Session?> getSession(Role role) async => s;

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
  Future<void> updateTokens(Role role, String token, String refreshToken, {int? expiresInSeconds}) async {}
}

Widget createTestWidget({
  required Widget child,
  required MockTestRepo repo,
  required MockLocalSource local,
  required MockSessionMgr session,
  required SharedPreferences prefs,
  TestSessionState? initialSessionState,
  String testId = 'test_sample',
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      diagnosticTestRepositoryProvider.overrideWithValue(repo),
      testLocalDataSourceProvider.overrideWithValue(local),
      sessionManagerProvider.overrideWithValue(session),
      if (initialSessionState != null)
        testSessionControllerProvider(testId).overrideWith(
          (ref) {
            final c = TestSessionController(
              repository: repo,
              localDataSource: local,
              sessionManager: session,
            );
            // Manually set initial state for specific test cases
            c.state = initialSessionState;
            return c;
          },
        ),
    ],
    child: MaterialApp(
      home: child,
    ),
  );
}

void main() {
  group('ChildTestInstructionsPage Widget Tests', () {
    late MockTestRepo repo;
    late MockLocalSource local;
    late MockSessionMgr session;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      repo = MockTestRepo();
      local = MockLocalSource();
      session = MockSessionMgr();
    });

    testWidgets('renders TestUnavailableEmptyState on 500 TypeError capability gate', (tester) async {
      repo.metaRes = const ApiFailure(
        ApiError(
          code: 'TEST_UNAVAILABLE_BACKEND_PENDING',
          message: 'Test unavailable — backend change pending',
          httpStatus: 500,
          type: ApiErrorType.server,
        ),
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildTestInstructionsPage(testId: 'test_blocked'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          testId: 'test_blocked',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Test unavailable — backend change pending'), findsOneWidget);
      expect(find.textContaining('Gap #4 / Gap #7'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('renders Already completed when submissionDate is set', (tester) async {
      repo.metaRes = ApiSuccess(
        TestMetadata(
          testId: 'test_done',
          examType: 'JEE_MAIN',
          studentId: 'child_123',
          generationDate: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
          submissionDate: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
          status: 'completed',
        ),
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildTestInstructionsPage(testId: 'test_done'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          testId: 'test_done',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Already completed'), findsOneWidget);
      expect(find.text('Back to Dashboard'), findsOneWidget);
    });

    testWidgets('renders Not yet available when test is in the future', (tester) async {
      repo.metaRes = ApiSuccess(
        TestMetadata(
          testId: 'test_future',
          examType: 'JEE_MAIN',
          studentId: 'child_123',
          generationDate: DateTime.now().toIso8601String(),
          status: 'scheduled',
        ),
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildTestInstructionsPage(testId: 'test_future'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          testId: 'test_future',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Not yet available'), findsOneWidget);
    });

    testWidgets('renders test instructions, facts, and requires all 4 declarations before Start enables', (tester) async {
      repo.metaRes = ApiSuccess(
        TestMetadata(
          testId: 'test_eligible',
          examType: 'JEE_MAIN',
          studentId: 'child_123',
          generationDate: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
          status: 'scheduled',
        ),
      );
      repo.testRes = const ApiSuccess(
        DiagnosticTest(
          testId: 'test_eligible',
          instructions: 'Read instructions carefully before answering.',
          totalMarks: 300,
          durationMinutes: 180,
          sections: [
            TestSection(
              sectionName: 'Physics Section',
              subject: 'Physics',
              totalMarks: 100,
              durationMinutes: 60,
              questions: [
                Question(
                  questionId: 'q1',
                  questionNumber: 1,
                  questionText: 'What is the SI unit of force?',
                  options: {'A': 'Newton', 'B': 'Joule', 'C': 'Pascal', 'D': 'Watt'},
                  marks: 4,
                  negativeMarks: -1,
                ),
              ],
            ),
          ],
        ),
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildTestInstructionsPage(testId: 'test_eligible'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          testId: 'test_eligible',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Facts
      expect(find.text('Diagnostic Assessment'), findsOneWidget);
      expect(find.text('180 Minutes'), findsOneWidget);
      expect(find.text('300 Total Marks'), findsOneWidget);
      expect(find.text('Scheme: +4 / -1'), findsOneWidget);
      expect(find.text('Physics Section (Physics)'), findsOneWidget);

      // Check all 4 checkboxes with ensureVisible
      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(4));

      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(checkboxes.at(i));
        await tester.pumpAndSettle();
        await tester.tap(checkboxes.at(i));
        await tester.pump();
      }

      // Tap Start Test to show confirmation dialog
      final startBtn = find.text('Start Test');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      expect(find.text('Start Test?'), findsOneWidget);
      expect(find.text('Confirm & Submit'), findsNothing);
      expect(find.text('Cancel'), findsOneWidget);
    });
  });

  group('ChildTestRunnerPage Widget Tests', () {
    late MockTestRepo repo;
    late MockLocalSource local;
    late MockSessionMgr session;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      repo = MockTestRepo();
      local = MockLocalSource();
      session = MockSessionMgr();
    });

    testWidgets('renders single question PageView, option selection, timer, and question palette', (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const testObj = DiagnosticTest(
        testId: 'test_runner_1',
        instructions: 'Test instructions',
        totalMarks: 8,
        durationMinutes: 180,
        sections: [
          TestSection(
            sectionName: 'Physics',
            subject: 'Physics',
            totalMarks: 8,
            durationMinutes: 180,
            questions: [
              Question(
                questionId: 'q1',
                questionNumber: 1,
                questionText: 'What is the velocity of light?',
                options: {'A': '3x10^8 m/s', 'B': '3x10^6 m/s', 'C': '3x10^4 m/s', 'D': '300 m/s'},
                marks: 4,
                negativeMarks: -1,
                questionType: 'single_correct',
              ),
              Question(
                questionId: 'q2',
                questionNumber: 2,
                questionText: 'Enter Planck constant to 2 decimal places in 10^-34 J s:',
                marks: 4,
                negativeMarks: 0,
                questionType: 'numerical',
              ),
            ],
          ),
        ],
      );

      const runningState = TestSessionState(
        status: TestSessionStatus.inProgress,
        testId: 'test_runner_1',
        studentId: 'child_123',
        test: testObj,
        totalDurationSeconds: 10800,
        remainingSeconds: 10750,
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildTestRunnerPage(testId: 'test_runner_1'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          initialSessionState: runningState,
          testId: 'test_runner_1',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Header checks
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('What is the velocity of light?'), findsOneWidget);
      expect(find.text('3x10^8 m/s'), findsOneWidget);

      // Select option A & commit via Save & Next OR palette open after selecting
      await tester.tap(find.text('3x10^8 m/s'));
      await tester.pump();
      await tester.tap(find.text('Save & Next'));
      await tester.pumpAndSettle();

      // Open palette
      await tester.tap(find.byTooltip('Question Palette'));
      await tester.pumpAndSettle();

      expect(find.text('Question Palette'), findsOneWidget);
      expect(find.text('Answered 1'), findsOneWidget);

      // Jump to Question 2
      await tester.tap(find.byKey(const ValueKey<String>('palette_tile_2')));
      await tester.pumpAndSettle();

      // Verify jumped to Question 2 (numerical)
      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.text('Numerical Answer'), findsOneWidget);
    });
  });

  group('ChildSubmissionStatusPage Widget Tests', () {
    late MockTestRepo repo;
    late MockLocalSource local;
    late MockSessionMgr session;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      repo = MockTestRepo();
      local = MockLocalSource();
      session = MockSessionMgr();
    });

    testWidgets('renders in-progress submission spinner', (tester) async {
      const state = TestSessionState(
        status: TestSessionStatus.submitting,
        testId: 'test_submitting',
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildSubmissionStatusPage(testId: 'test_submitting'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          initialSessionState: state,
          testId: 'test_submitting',
        ),
      );

      await tester.pump();

      expect(find.text('Submitting your answers…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('renders submission failure with retry button', (tester) async {
      const state = TestSessionState(
        status: TestSessionStatus.submissionFailed,
        testId: 'test_fail',
        errorMessage: 'Connection timed out',
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildSubmissionStatusPage(testId: 'test_fail'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          initialSessionState: state,
          testId: 'test_fail',
        ),
      );

      await tester.pump();

      expect(find.text('Submission failed'), findsOneWidget);
      expect(find.text('Connection timed out'), findsOneWidget);
      expect(find.text('Retry Submission'), findsOneWidget);
    });

    testWidgets('renders ResultCard and section breakdown upon successful submission', (tester) async {
      const results = TestResults(
        testId: 'test_123',
        studentId: 'child_123',
        totalScore: 280,
        totalMarks: 360,
        percentage: 77.8,
        sectionScores: {
          'Physics': SectionScore(
            sectionName: 'Physics Section',
            score: 96,
            totalMarks: 120,
            correct: 25,
            incorrect: 3,
            unattempted: 2,
          ),
        },
        correctCount: 72,
        incorrectCount: 10,
        unattemptedCount: 8,
      );

      const state = TestSessionState(
        status: TestSessionStatus.submitted,
        testId: 'test_123',
        results: results,
      );

      await tester.pumpWidget(
        createTestWidget(
          child: const ChildSubmissionStatusPage(testId: 'test_123'),
          repo: repo,
          local: local,
          session: session,
          prefs: prefs,
          initialSessionState: state,
          testId: 'test_123',
        ),
      );

      await tester.pump();

      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('77.8%'), findsOneWidget);
      expect(find.text('Correct'), findsWidgets);
      expect(find.text('72'), findsOneWidget);
      expect(find.text('Physics Section'), findsOneWidget);
      expect(find.text('96 / 120 Marks'), findsOneWidget);
      expect(find.text('Continue to Analytics'), findsOneWidget);
    });
  });
}
