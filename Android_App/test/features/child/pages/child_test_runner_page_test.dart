import 'package:eklavya_app/core/design_system/tokens/colors.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/core/session/session.dart';
import 'package:eklavya_app/core/session/session_manager.dart';
import 'package:eklavya_app/core/session/session_providers.dart';
import 'package:eklavya_app/core/session/session_scope.dart';
import 'package:eklavya_app/features/child/data/datasources/test_local_data_source.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/child/data/dto/diagnostic_test_dtos.dart';
import 'package:eklavya_app/features/child/domain/repositories/diagnostic_test_repository.dart';
import 'package:eklavya_app/features/child/presentation/pages/child_test_runner_page.dart';
import 'package:eklavya_app/features/child/presentation/providers/diagnostic_test_providers.dart';
import 'package:eklavya_app/features/test_engine/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/test_engine/data/models/cbt_models.dart';
import 'package:eklavya_app/features/test_engine/domain/cbt_submission_gateway.dart';
import 'package:eklavya_app/features/test_engine/presentation/controllers/test_session_controller.dart';
import 'package:eklavya_app/features/test_engine/presentation/providers/test_engine_providers.dart';
import 'package:eklavya_app/features/test_engine/presentation/widgets/cbt_palette_grid.dart';
import 'package:eklavya_app/router/routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGateway implements CbtSubmissionGateway {
  final List<CbtSubmissionPayload> payloads = <CbtSubmissionPayload>[];

  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async {
    payloads.add(payload);
    return ApiSuccess<TestResults?>(
      TestResults(
        testId: payload.testId,
        studentId: payload.studentId,
        totalScore: 8,
        totalMarks: 20,
        percentage: 40.0,
        sectionScores: const <String, SectionScore>{},
        correctCount: 2,
        incorrectCount: 0,
        unattemptedCount: 3,
      ),
    );
  }
}

class _DummyRepo implements DiagnosticTestRepository {
  @override
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<TestResults>> fetchResults(String testId) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId) async =>
      throw UnimplementedError();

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
    actorId: 'stu-runner',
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
  late _FakeSessionMgr sessionManager;
  late TestSessionController controller;

  const testId = 'cbt-605';

  CbtTestPayload make5QuestionPayload({int durationSeconds = 1800}) {
    return CbtTestPayload(
      testId: testId,
      title: 'JEE Main Mock 6.5',
      durationSeconds: durationSeconds,
      questions: const <CbtQuestion>[
        CbtQuestion(
          id: 'q1',
          questionNumber: 1,
          type: CbtQuestionType.mcq,
          statementHtml: r'<p>Compute $v^2 - u^2 = 2as$.</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: '2as'),
            CbtOption(key: 'B', html: 'as'),
          ],
          subject: 'Physics',
        ),
        CbtQuestion(
          id: 'q2',
          questionNumber: 2,
          type: CbtQuestionType.nat,
          statementHtml: '<p>Enter value -4.5 on keypad.</p>',
          subject: 'Maths',
        ),
        CbtQuestion(
          id: 'q3',
          questionNumber: 3,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Question 3 statement</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: 'Opt 3A'),
            CbtOption(key: 'B', html: 'Opt 3B'),
          ],
          subject: 'Chemistry',
        ),
        CbtQuestion(
          id: 'q4',
          questionNumber: 4,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Question 4 statement</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: 'Opt 4A'),
          ],
          subject: 'Physics',
        ),
        CbtQuestion(
          id: 'q5',
          questionNumber: 5,
          type: CbtQuestionType.mcq,
          statementHtml: '<p>Question 5 statement</p>',
          options: <CbtOption>[
            CbtOption(key: 'A', html: 'Opt 5A'),
          ],
          subject: 'Physics',
        ),
      ],
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    store = CbtLocalStoreImpl(preferences: prefs);
    gateway = _FakeGateway();
    sessionManager = _FakeSessionMgr();
    controller = TestSessionController(
      localStore: store,
      gateway: gateway,
      studentIdReader: () => 'stu-runner',
      tickInterval: const Duration(hours: 1),
      persistDebounce: const Duration(milliseconds: 20),
    );
  });

  Widget buildHarness({
    Size viewportSize = const Size(412, 892),
  }) {
    final router = GoRouter(
      initialLocation: '/home',
      routes: <RouteBase>[
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('HubPlaceholder')),
          routes: <RouteBase>[
            GoRoute(
              path: 'runner',
              builder: (_, _) => const ChildTestRunnerPage(testId: testId),
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.childTestRunner,
          builder: (_, _) => const ChildTestRunnerPage(testId: testId),
        ),
        GoRoute(
          path: AppRoutes.childSubmissionStatus,
          builder: (_, state) => Scaffold(
            body: Center(
              child: Text('SubmissionPage:${state.pathParameters['testId']}'),
            ),
          ),
        ),
      ],
    );

    // Push onto '/home/runner' so PopScope has a real back stack entry to guard.
    router.go('/home/runner');

    return MediaQuery(
      data: MediaQueryData(size: viewportSize),
      child: ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          cbtLocalStoreProvider.overrideWithValue(store),
          diagnosticCbtGatewayProvider.overrideWithValue(gateway),
          diagnosticTestRepositoryProvider.overrideWithValue(_DummyRepo()),
          testLocalDataSourceProvider.overrideWithValue(_DummyLegacyLocal()),
          sessionManagerProvider.overrideWithValue(sessionManager),
          cbtSessionControllerProvider.overrideWith((ref) => controller),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
  }

  group('ChildTestRunnerPage (Task 6.5)', () {
    testWidgets('palette renders all 5 NTA states with exact fill, border, and dot', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CbtPaletteGrid(
              questions: make5QuestionPayload().questions,
              palette: const <PaletteEntry>[
                PaletteEntry(status: PaletteStatus.answered, selectedOption: 'A'),
                PaletteEntry(status: PaletteStatus.notAnswered),
                PaletteEntry(status: PaletteStatus.markedForReview),
                PaletteEntry(
                  status: PaletteStatus.answeredAndMarked,
                  selectedOption: 'A',
                ),
                PaletteEntry(status: PaletteStatus.notVisited),
              ],
              currentIndex: 0,
              counts: const PaletteSummaryCounts(
                answered: 1,
                notAnswered: 1,
                markedForReview: 1,
                answeredAndMarked: 1,
                notVisited: 1,
              ),
              onSelectQuestion: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Answered 1'), findsOneWidget);
      expect(find.text('Not Answered 1'), findsOneWidget);
      expect(find.text('Marked 2'), findsOneWidget);
      expect(find.text('Not Visited 1'), findsOneWidget);

      expect(cbtPaletteFillColor(PaletteStatus.answered), EklavyaColors.success);
      expect(cbtPaletteBorderColor(PaletteStatus.notAnswered), EklavyaColors.error);
      expect(cbtPaletteFillColor(PaletteStatus.markedForReview), EklavyaColors.secondary);
      expect(cbtPaletteFillColor(PaletteStatus.answeredAndMarked), EklavyaColors.secondary);
      expect(cbtPaletteFillColor(PaletteStatus.notVisited), EklavyaColors.glassSurface);

      // Emerald dot only rendered on answeredAndMarked tile (#4).
      expect(find.byKey(const Key('palette_dot_4')), findsOneWidget);
      expect(find.byKey(const Key('palette_dot_3')), findsNothing);
    });

    testWidgets('Save & Next, NAT keypad, Mark for Review & Next, Clear Response, and submit dialog math work end-to-end', (tester) async {
      await controller.start(make5QuestionPayload(durationSeconds: 240));
      await tester.pumpWidget(buildHarness());
      await tester.pumpAndSettle();

      // Countdown under 5 min uses rose border.
      final chipContainer = tester.widget<Container>(
        find.byKey(const Key('cbt_countdown_chip')),
      );
      final chipDeco = chipContainer.decoration as BoxDecoration;
      expect((chipDeco.border as Border).top.color, EklavyaColors.error);

      // Q1 MCQ: select Option A and Save & Next -> jumps to Q2 (NAT)
      await tester.tap(find.byKey(const ValueKey<String>('mcq_option_A')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cbt_save_next_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Question 2 of 5'), findsOneWidget);
      expect(find.text('NAT'), findsOneWidget);
      expect(controller.state.palette[0].status, PaletteStatus.answered);
      expect(controller.state.palette[0].selectedOption, 'A');

      // Q2 NAT: enter -4.5 via keypad & Mark for Review & Next -> answeredAndMarked
      await tester.tap(find.byKey(const Key('nat_key_-')));
      await tester.tap(find.byKey(const Key('nat_key_4')));
      await tester.tap(find.byKey(const Key('nat_key_.')));
      await tester.tap(find.byKey(const Key('nat_key_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cbt_mark_review_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Question 3 of 5'), findsOneWidget);
      expect(
        controller.state.palette[1].status,
        PaletteStatus.answeredAndMarked,
      );
      expect(controller.state.palette[1].numericAnswer, '-4.5');

      // Q3 MCQ: select Option A then Clear Response -> resets to notAnswered
      await tester.tap(find.byKey(const ValueKey<String>('mcq_option_A')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('cbt_clear_response_btn')));
      await tester.pump();
      expect(controller.state.palette[2].status, PaletteStatus.notAnswered);
      expect(controller.state.palette[2].selectedOption, isNull);

      // Q4 & Q5 remain notVisited (counts: Answered=1, NotAnswered=1, Marked=1, NotVisited=2)
      await tester.tap(find.byKey(const Key('cbt_top_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Submit Test?'), findsOneWidget);
      expect(find.textContaining('Answered: 1'), findsOneWidget);
      expect(find.textContaining('Not Answered: 1'), findsOneWidget);
      expect(find.textContaining('Marked for Review: 1'), findsOneWidget);
      expect(find.textContaining('Not Visited: 2'), findsOneWidget);
      expect(find.textContaining('Warning: You still have'), findsOneWidget);

      await tester.tap(find.text('Confirm & Submit'));
      await tester.pumpAndSettle();

      expect(gateway.payloads.length, 1);
      expect(gateway.payloads.single.answersByQuestionNumber['1'], 'A');
      expect(gateway.payloads.single.answersByQuestionNumber['2'], '-4.5');
      expect(find.text('SubmissionPage:$testId'), findsOneWidget);
    });

    testWidgets('back-guard intercepts system back and opens submit summary dialog instead of exiting', (tester) async {
      await controller.start(make5QuestionPayload());
      await tester.pumpWidget(buildHarness());
      await tester.pumpAndSettle();

      // Simulate Android system back via Navigator.maybePop.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
      await navigator.maybePop();
      await tester.pumpAndSettle();

      expect(find.text('Submit Test?'), findsOneWidget);
      expect(find.text('Continue Test'), findsOneWidget);

      // Dismiss keeps student safely inside the runner.
      await tester.tap(find.text('Continue Test'));
      await tester.pumpAndSettle();
      expect(find.text('Question 1 of 5'), findsOneWidget);
      expect(find.text('HubPlaceholder'), findsNothing);
    });

    testWidgets('landscape layout displays right rail palette without overflow', (tester) async {
      tester.view.physicalSize = const Size(1024, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await controller.start(make5QuestionPayload());
      await tester.pumpWidget(buildHarness(viewportSize: const Size(1024, 600)));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cbt_landscape_right_rail')), findsOneWidget);
      expect(find.byKey(const Key('cbt_palette_drag_bar')), findsNothing);
      expect(find.text('Question Palette'), findsOneWidget);
    });
  });
}
