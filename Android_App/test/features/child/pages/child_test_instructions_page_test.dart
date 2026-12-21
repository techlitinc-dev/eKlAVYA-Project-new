import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/diagnostic_test_repository.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_test_instructions_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDiagnosticRepo implements DiagnosticTestRepository {
  late DiagnosticTest testObj;
  late TestMetadata metaObj;
  int startCalls = 0;

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async =>
      ApiSuccess<DiagnosticTest>(testObj);

  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async =>
      ApiSuccess<TestMetadata>(metaObj);

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async =>
      const ApiSuccess<Map<String, dynamic>>(<String, dynamic>{
        'status': 'scheduled',
      });

  @override
  Future<ApiResult<TestStartResponse>> startTest({
    required String testId,
    required String studentId,
  }) async {
    startCalls++;
    return ApiSuccess<TestStartResponse>(
      TestStartResponse(
        testId: testId,
        studentId: studentId,
        startTime: DateTime.now().toUtc().toIso8601String(),
        status: 'in_progress',
        durationMinutes: testObj.durationMinutes,
        totalQuestions: 2,
      ),
    );
  }

  @override
  Future<ApiResult<TestResults>> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async {
    throw UnimplementedError();
  }
}

class _FakeLegacyLocalSource implements TestLocalDataSource {
  TestProgressBlob? blob;

  @override
  Future<void> clearInProgress(String testId) async => blob = null;

  @override
  Future<TestProgressBlob?> getInProgress(String testId) async => blob;

  @override
  Future<bool> isSubmitted(String testId) async => false;

  @override
  Future<void> markSubmitted(String testId) async {}

  @override
  Future<void> saveInProgress(TestProgressBlob blob) async => this.blob = blob;

  @override
  Future<void> clearSubmittedAnswers(String testId) async {}

  @override
  Future<Map<String, String>?> getSubmittedAnswers(String testId) async => null;

  @override
  Future<void> saveSubmittedAnswers(
    String testId,
    Map<String, String> answers,
  ) async {}
}

class _FakeSessionManager implements SessionManager {
  final Session _session = const Session(
    actorId: 'child_007',
    token: 'jwt_token',
    refreshToken: 'refresh_token',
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
  Future<String> requireToken(Role role) async => 'jwt_token';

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
  late _MockDiagnosticRepo repo;
  late _FakeLegacyLocalSource legacyLocal;
  late _FakeSessionManager sessionManager;
  late SharedPreferences prefs;
  late CbtLocalStoreImpl cbtStore;

  const testId = 'diag_604';

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    cbtStore = CbtLocalStoreImpl(preferences: prefs);
    repo = _MockDiagnosticRepo();
    legacyLocal = _FakeLegacyLocalSource();
    sessionManager = _FakeSessionManager();

    repo.metaObj = TestMetadata(
      testId: testId,
      examType: 'JEE_MAIN',
      studentId: 'child_007',
      generationDate:
          DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
      status: 'scheduled',
    );
    repo.testObj = const DiagnosticTest(
      testId: testId,
      instructions: 'Solve all questions cleanly.',
      totalMarks: 8,
      durationMinutes: 60,
      sections: <TestSection>[
        TestSection(
          sectionName: 'Physics Section',
          subject: 'Physics',
          totalMarks: 8,
          durationMinutes: 60,
          questions: <Question>[
            Question(
              questionId: 'q1',
              questionNumber: 1,
              questionText: 'What is Newton second law?',
              options: <String, String>{'A': 'F=ma', 'B': 'E=mc2'},
              marks: 4,
              negativeMarks: -1,
              topic: 'Mechanics',
            ),
            Question(
              questionId: 'q2',
              questionNumber: 2,
              questionText: 'Coulomb constant unit?',
              options: <String, String>{'A': 'Nm2/C2', 'B': 'J/s'},
              marks: 4,
              negativeMarks: -1,
              topic: 'Electrostatics',
            ),
          ],
        ),
      ],
    );
  });

  Widget buildApp() {
    final router = GoRouter(
      initialLocation: AppRoutes.childTestInstructionsPath(testId),
      routes: <RouteBase>[
        GoRoute(
          path: AppRoutes.childTestInstructions,
          builder: (context, state) => ChildTestInstructionsPage(
            testId: state.pathParameters['testId'] ?? testId,
          ),
        ),
        GoRoute(
          path: AppRoutes.childTestRunner,
          builder: (context, state) => Scaffold(
            body: Center(
              child: Text('RunnerScreen:${state.pathParameters['testId']}'),
            ),
          ),
        ),
        GoRoute(
          path: AppRoutes.childDashboard,
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('ChildDashboard')),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        diagnosticTestRepositoryProvider.overrideWithValue(repo),
        testLocalDataSourceProvider.overrideWithValue(legacyLocal),
        sessionManagerProvider.overrideWithValue(sessionManager),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('ChildTestInstructionsPage (Task 6.4)', () {
    testWidgets(
      'renders meta glass card, syllabus topics chips, web rules copy, and starts test cleanly',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('Diagnostic Assessment'), findsOneWidget);
        expect(find.text('60 Minutes'), findsOneWidget);
        expect(find.text('2 Questions'), findsOneWidget);
        expect(find.text('8 Total Marks'), findsOneWidget);
        expect(find.text('Scheme: +4 / -1'), findsOneWidget);

        // Syllabus topic chips
        expect(find.text('Syllabus Topics'), findsOneWidget);
        expect(find.text('Mechanics'), findsOneWidget);
        expect(find.text('Electrostatics'), findsOneWidget);

        // Rules copy & no saved session yet
        expect(find.text('General Instructions'), findsOneWidget);
        expect(find.text('Resume Test'), findsNothing);
        expect(find.text('Restart'), findsNothing);

        // Check all 4 candidate declarations
        final checkboxes = find.byType(Checkbox);
        expect(checkboxes, findsNWidgets(4));
        for (var i = 0; i < 4; i++) {
          await tester.ensureVisible(checkboxes.at(i));
          await tester.pumpAndSettle();
          await tester.tap(checkboxes.at(i));
          await tester.pump();
        }

        final startButton = find.text('Start Test');
        await tester.ensureVisible(startButton);
        await tester.pumpAndSettle();
        await tester.tap(startButton);
        await tester.pumpAndSettle();

        // Confirmation dialog -> Start Test
        expect(find.text('Start Test?'), findsOneWidget);
        await tester.tap(find.text('Start Test').last);
        await tester.pumpAndSettle();

        expect(repo.startCalls, 1);
        expect(find.text('RunnerScreen:$testId'), findsOneWidget);
        expect(
          await cbtStore.hasSavedSession(studentId: 'child_007', testId: testId),
          isTrue,
        );
      },
    );

    testWidgets(
      'displays Resume Test and Restart when stored in-progress session exists and Resume navigates to runner',
      (tester) async {
        final payload = CbtTestPayload.fromDiagnosticTest(repo.testObj);
        await cbtStore.savePayload(studentId: 'child_007', payload: payload);
        await cbtStore.savePalette(
          studentId: 'child_007',
          testId: testId,
          palette: const <PaletteEntry>[
            PaletteEntry(
              status: PaletteStatus.answered,
              selectedOption: 'A',
              timeSpentSeconds: 20,
            ),
            PaletteEntry(status: PaletteStatus.notVisited),
          ],
        );
        await cbtStore.saveIndex(studentId: 'child_007', testId: testId, index: 1);
        await cbtStore.saveSecondsLeft(
          studentId: 'child_007',
          testId: testId,
          secondsLeft: 2400,
        );
        await cbtStore.saveDeadline(
          studentId: 'child_007',
          testId: testId,
          deadlineEpochMs:
              DateTime.now().toUtc().add(const Duration(seconds: 2400)).millisecondsSinceEpoch,
        );

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('Resume Test'), findsOneWidget);
        expect(find.text('Restart'), findsOneWidget);

        await tester.tap(find.text('Resume Test'));
        await tester.pumpAndSettle();

        expect(repo.startCalls, 0);
        expect(find.text('RunnerScreen:$testId'), findsOneWidget);

        // Existing saved palette answer preserved on resume.
        final savedPalette = await cbtStore.loadPalette(
          studentId: 'child_007',
          testId: testId,
        );
        expect(savedPalette, isNotNull);
        expect(savedPalette![0].selectedOption, 'A');
      },
    );

    testWidgets(
      'Restart clears local in-progress session, calls POST start, and opens runner fresh',
      (tester) async {
        final payload = CbtTestPayload.fromDiagnosticTest(repo.testObj);
        await cbtStore.savePayload(studentId: 'child_007', payload: payload);
        await cbtStore.savePalette(
          studentId: 'child_007',
          testId: testId,
          palette: const <PaletteEntry>[
            PaletteEntry(
              status: PaletteStatus.answered,
              selectedOption: 'B',
              timeSpentSeconds: 50,
            ),
            PaletteEntry(status: PaletteStatus.notVisited),
          ],
        );
        await cbtStore.saveIndex(studentId: 'child_007', testId: testId, index: 1);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('Restart'), findsOneWidget);
        await tester.tap(find.text('Restart'));
        await tester.pumpAndSettle();

        expect(repo.startCalls, 1);
        expect(find.text('RunnerScreen:$testId'), findsOneWidget);

        // Fresh palette has cleared previous answer 'B'.
        final savedPalette = await cbtStore.loadPalette(
          studentId: 'child_007',
          testId: testId,
        );
        expect(savedPalette, isNotNull);
        expect(savedPalette![0].selectedOption, isNull);
        expect(savedPalette[0].status, PaletteStatus.notAnswered);
      },
    );
  });
}
