import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eklavya_app/core/design_system/components/glass_button.dart';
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

class FlowMockRepo implements DiagnosticTestRepository {
  late DiagnosticTest testObj;
  late TestMetadata metaObj;
  late TestResults resultsObj;

  int startCalls = 0;
  int submitCalls = 0;
  TestSubmissionRequest? recordedRequest;

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async => ApiSuccess(testObj);

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async => ApiSuccess(metaObj);

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async => const ApiSuccess({'status': 'scheduled'});

  @override
  Future<ApiResult<TestStartResponse>> startTest({required String testId, required String studentId}) async {
    startCalls++;
    return ApiSuccess(TestStartResponse(
      testId: testId,
      studentId: studentId,
      startTime: DateTime.now().toIso8601String(),
      status: 'in_progress',
      durationMinutes: 180,
      totalQuestions: 2,
    ));
  }

  @override
  Future<ApiResult<TestResults>> submitTest({required String testId, required TestSubmissionRequest request}) async {
    submitCalls++;
    recordedRequest = request;
    return ApiSuccess(resultsObj);
  }

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async => ApiSuccess(resultsObj);
}

class FlowMockLocal implements TestLocalDataSource {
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

class FlowMockSession implements SessionManager {
  Session? s = const Session(
    actorId: 'child_abc',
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

void main() {
  group('Test Taking End-to-End Flow Tests', () {
    late FlowMockRepo mockRepo;
    late FlowMockLocal mockLocal;
    late FlowMockSession mockSession;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      prefs = await SharedPreferences.getInstance();
      mockRepo = FlowMockRepo();
      mockLocal = FlowMockLocal();
      mockSession = FlowMockSession();

      mockRepo.metaObj = TestMetadata(
        testId: 'test_full_flow',
        examType: 'JEE_MAIN',
        studentId: 'child_abc',
        generationDate: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
        status: 'scheduled',
      );

      mockRepo.testObj = const DiagnosticTest(
        testId: 'test_full_flow',
        instructions: 'Attempt all questions.',
        totalMarks: 8,
        durationMinutes: 60,
        sections: [
          TestSection(
            sectionName: 'Physics',
            subject: 'Physics',
            totalMarks: 8,
            durationMinutes: 60,
            questions: [
              Question(
                questionId: 'q1',
                questionNumber: 1,
                questionText: 'What is the unit of resistance?',
                options: {'A': 'Ohm', 'B': 'Volt', 'C': 'Ampere', 'D': 'Tesla'},
                marks: 4,
                negativeMarks: -1,
                questionType: 'single_correct',
              ),
              Question(
                questionId: 'q2',
                questionNumber: 2,
                questionText: 'Enter speed of light in 10^8 m/s:',
                marks: 4,
                negativeMarks: 0,
                questionType: 'numerical',
              ),
            ],
          ),
        ],
      );

      mockRepo.resultsObj = const TestResults(
        testId: 'test_full_flow',
        studentId: 'child_abc',
        totalScore: 8,
        totalMarks: 8,
        percentage: 100.0,
        sectionScores: {
          'Physics': SectionScore(
            sectionName: 'Physics Section',
            score: 8,
            totalMarks: 8,
            correct: 2,
            incorrect: 0,
            unattempted: 0,
          ),
        },
        correctCount: 2,
        incorrectCount: 0,
        unattemptedCount: 0,
      );
    });

    testWidgets('completes full flow: instructions -> start -> answer -> review palette -> submit -> results', (tester) async {
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: AppRoutes.childTestInstructionsPath('test_full_flow'),
        routes: [
          GoRoute(
            path: AppRoutes.childTestInstructions,
            builder: (ctx, st) => const ChildTestInstructionsPage(testId: 'test_full_flow'),
          ),
          GoRoute(
            path: AppRoutes.childTestRunner,
            builder: (ctx, st) => const ChildTestRunnerPage(testId: 'test_full_flow'),
          ),
          GoRoute(
            path: AppRoutes.childSubmissionStatus,
            builder: (ctx, st) => const ChildSubmissionStatusPage(testId: 'test_full_flow'),
          ),
          GoRoute(
            path: AppRoutes.childDashboard,
            builder: (ctx, st) => const Scaffold(body: Text('Child Dashboard Screen')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            diagnosticTestRepositoryProvider.overrideWithValue(mockRepo),
            testLocalDataSourceProvider.overrideWithValue(mockLocal),
            sessionManagerProvider.overrideWithValue(mockSession),
          ],
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Verify instructions page
      expect(find.text('Test Instructions'), findsOneWidget);
      expect(find.text('Diagnostic Assessment'), findsOneWidget);

      // Check all 4 declarations
      final checkboxes = find.byType(Checkbox);
      expect(checkboxes, findsNWidgets(4));
      for (var i = 0; i < 4; i++) {
        await tester.ensureVisible(checkboxes.at(i));
        await tester.pumpAndSettle();
        await tester.tap(checkboxes.at(i));
        await tester.pump();
      }

      // 2. Start test
      final startBtn = find.text('Start Test');
      await tester.ensureVisible(startBtn);
      await tester.pumpAndSettle();
      await tester.tap(startBtn);
      await tester.pumpAndSettle();

      // Confirm dialog
      expect(find.text('Start Test?'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Start Test').last);
      await tester.pumpAndSettle();

      // 3. In Test Runner
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('What is the unit of resistance?'), findsOneWidget);

      // Select option A (Ohm) and Save & Next
      await tester.tap(find.text('Ohm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save & Next'));
      await tester.pumpAndSettle();

      // Question 2 (numerical)
      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.text('Enter speed of light in 10^8 m/s:'), findsOneWidget);

      // Enter answer and Save & Next to commit into palette
      await tester.enterText(find.byType(TextField), '3');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save & Next'));
      await tester.pumpAndSettle();

      // Open palette to verify
      await tester.tap(find.byTooltip('Question Palette'));
      await tester.pumpAndSettle();
      expect(find.text('Answered 2'), findsOneWidget);

      // Jump back/close palette by tapping tile 2
      await tester.tap(find.byKey(const ValueKey<String>('palette_tile_2')));
      await tester.pumpAndSettle();

      // 4. Submit test
      await tester.tap(find.byKey(const Key('cbt_top_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Submit Test?'), findsOneWidget);
      await tester.tap(find.widgetWithText(GlassButton, 'Confirm & Submit'));
      await tester.pumpAndSettle();

      // 5. Results Screen
      expect(find.text('Test Results'), findsOneWidget);
      expect(find.text('Test Result'), findsOneWidget);
      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('Physics Section'), findsOneWidget);
      expect(find.text('8 / 8 Marks'), findsOneWidget);

      // Check request data sent to backend
      expect(mockRepo.submitCalls, 1);
      expect(mockRepo.recordedRequest, isNotNull);
      expect(mockRepo.recordedRequest!.answers['1'], 'A');
      expect(mockRepo.recordedRequest!.answers['2'], '3');
    });
  });
}
