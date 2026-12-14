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
import 'package:eklavya_app/features/custom_test/data/datasources/cbt_local_store.dart';
import 'package:eklavya_app/features/custom_test/data/dtos/ctg_dtos.dart';
import 'package:eklavya_app/features/custom_test/domain/repositories/custom_test_repository.dart';
import 'package:eklavya_app/features/custom_test/presentation/controllers/ctg_controller.dart';
import 'package:eklavya_app/features/custom_test/presentation/pages/ctg_step1_page.dart';
import 'package:eklavya_app/features/custom_test/presentation/providers/custom_test_providers.dart';

class MockCustomTestRepository implements CustomTestRepository {
  CtgStep1ResponseDto mockStep1 = const CtgStep1ResponseDto(exams: [
    CtgExamOptionDto(
      id: 'jee_main',
      name: 'JEE Main',
      subjects: [
        CtgSubjectOptionDto(
            id: 'physics', name: 'Physics', availableQuestions: 19),
        CtgSubjectOptionDto(
            id: 'chemistry', name: 'Chemistry', availableQuestions: 16),
      ],
    ),
  ]);
  CtgStep2ResponseDto mockStep2 = const CtgStep2ResponseDto(
    chapters: [
      CtgChapterInfoDto(
          id: 'rotational_motion',
          name: 'Rotational Motion',
          subject: 'Physics',
          totalQuestions: 8),
    ],
    suggestedTimeDurations: [30, 45, 60, 90, 180],
  );
  CtgGeneratedTestDto mockTest = const CtgGeneratedTestDto(
    testId: 'ct_1',
    title: 'JEE Main Mock',
    examId: 'jee_main',
    durationMinutes: 30,
    totalQuestions: 2,
    totalMarks: 8,
    questions: [
      CtgQuestionDto(
        id: 'q1',
        questionNumber: 1,
        exam: 'JEE Main',
        subject: 'Physics',
        chapter: 'Rotational Motion',
        year: 2024,
        shift: 'S1',
        type: 'MCQ',
        statementHtml: '<p>Sphere acceleration?</p>',
        options: [
          CtgOptionDto(key: 'A', html: '<p>5/7</p>'),
          CtgOptionDto(key: 'B', html: '<p>2/5</p>'),
        ],
      ),
      CtgQuestionDto(
        id: 'q2',
        questionNumber: 2,
        exam: 'JEE Main',
        subject: 'Chemistry',
        chapter: 'Equilibrium',
        year: 2021,
        shift: 'S2',
        type: 'NAT',
        statementHtml: '<p>pH of 0.001M HCl?</p>',
        options: [],
      ),
    ],
  );

  List<CtgResponseItem> lastSubmittedResponses = [];
  int lastTimeTaken = 0;
  bool failSubmit = false;
  HomeworkAssignmentDto? mockAssignment;
  HomeworkSubmitResultDto? mockHomeworkResult;

  @override
  Future<ApiResult<CtgStep1ResponseDto>> getStep1Options() async =>
      ApiSuccess(mockStep1);

  @override
  Future<ApiResult<CtgStep2ResponseDto>> getStep2Chapters({
    required String examId,
    required List<String> subjectIds,
  }) async =>
      ApiSuccess(mockStep2);

  @override
  Future<ApiResult<CtgGeneratedTestDto>> generateTest({
    required String examId,
    required List<String> subjectIds,
    required List<CtgChapterAllocation> chapterAllocations,
    required int durationMinutes,
    String? title,
    String? difficulty,
  }) async =>
      ApiSuccess(mockTest);

  @override
  Future<ApiResult<CtgSubmitResultDto>> submitTest({
    required String testId,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) async {
    lastSubmittedResponses = responses;
    lastTimeTaken = timeTakenSeconds;
    if (failSubmit) {
      return const ApiFailure(
        ApiError(code: 'NETWORK_UNAVAILABLE', message: 'offline'),
      );
    }
    return ApiSuccess(CtgSubmitResultDto(
      attemptId: 'att_1',
      testId: testId,
      totalMarks: 8,
      score: 4,
      totalQuestions: 2,
      attempted: 1,
      correct: 1,
      incorrect: 0,
      unattempted: 1,
    ));
  }

  @override
  Future<ApiResult<CtgAnalysisDto>> getAnalysis(String testId) async =>
      const ApiSuccess(CtgAnalysisDto(
        attemptId: 'att_1',
        testId: 'ct_1',
        testTitle: 'JEE Main Mock',
        studentScore: 4,
        totalMarks: 8,
        topperScore: 8,
        averageScore: 5,
        accuracy: 100,
        percentile: 72.5,
        subjectBreakdown: {
          'Physics': {'marks': 4, 'correct': 1, 'incorrect': 0},
        },
        weakTopics: [],
        strongTopics: ['Rotational Motion'],
        questionDetails: [
          CtgQuestionDetailDto(
            questionId: 'q1',
            status: 'correct',
            marks: 4,
            timeTaken: 40,
            correctOption: 'A',
            solutionHtml: '<p>Rolling without slipping.</p>',
          ),
        ],
      ));

  @override
  Future<ApiResult<HomeworkAssignmentDto>> getAssignment(String code) async =>
      ApiSuccess(
        mockAssignment ??
            const HomeworkAssignmentDto(
              assignmentId: 'as_1',
              title: 'HW',
              joinCode: 'ABC123',
              dueDate: '2026-12-01',
              timeLimitMinutes: 30,
              totalQuestions: 1,
              questions: [
                CtgQuestionDto(
                  id: 'hq1',
                  questionNumber: 1,
                  exam: 'JEE Main',
                  subject: 'Physics',
                  chapter: '',
                  year: 2024,
                  shift: '',
                  type: 'MCQ',
                  statementHtml: '<p>Q?</p>',
                  options: [CtgOptionDto(key: 'A', html: '<p>1</p>')],
                ),
              ],
            ),
      );

  @override
  Future<ApiResult<HomeworkSubmitResultDto>> submitAssignment({
    required String code,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  }) async =>
      ApiSuccess(
        mockHomeworkResult ??
            const HomeworkSubmitResultDto(
              submissionId: 'sub_1',
              score: 4,
              totalMarks: 4,
              correct: 1,
              incorrect: 0,
              timeTakenSeconds: 45,
              rank: 1,
              totalStudents: 1,
            ),
      );
}

class MockSessionManager implements SessionManager {
  MockSessionManager({Session? session}) : _session = session;

  final Session? _session;

  @override
  Session? get currentSession => _session;

  @override
  Role? get currentScope => _session?.isStudent == true ? Role.child : Role.parent;

  @override
  Stream<Session?> get activeSession => Stream.value(_session);

  @override
  Future<void> saveParentSession(Session session) async {}

  @override
  Future<void> saveChildSession(Session session) async {}

  @override
  Future<void> saveSession(Role role, Session session) async {}

  @override
  Future<void> updateTokens(Role role, String token, String refreshToken,
      {int? expiresInSeconds}) async {}

  @override
  Future<Session?> getSession(Role role) async => _session;

  @override
  Future<void> clear(Role role) async {}

  @override
  Future<void> switchTo(Role role) async {}

  @override
  Future<String> requireToken(Role role) async =>
      _session?.token ?? Future.error(NoSessionException(role));
}

void main() {
  late MockCustomTestRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = MockCustomTestRepository();
  });

  CtgController buildController() => CtgController(
        repository: repo,
        localStore: CbtLocalStore(),
      );

  group('CtgController wizard', () {
    test('loads step1 options and defaults to the first exam', () async {
      final controller = buildController();
      for (var i = 0;
          i < 50 && controller.state.exams.isEmpty;
          i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(controller.state.selectedExamId, 'jee_main');
      expect(controller.state.exams.single.subjects, hasLength(2));
    });

    test('goToStep2 posts selection and defaults allocations', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.exams.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.toggleSubject('physics');
      final ok = await controller.goToStep2();
      expect(ok, isTrue);
      expect(controller.state.wizardStep, 2);
      expect(controller.state.chapters.single.name, 'Rotational Motion');
      expect(controller.state.allocations['rotational_motion'], 5);
      expect(controller.state.durationMinutes, 45);
    });

    test('generateTest persists payload and starts the runner', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.exams.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller
        .toggleSubject('physics');
      await controller.goToStep2();
      final test = await controller.generateTest();
      expect(test, isNotNull);
      expect(controller.state.test?.testId, 'ct_1');
      expect(controller.state.secondsLeft, 30 * 60);
      expect(
          controller.paletteStateOf('q1'), CbtPaletteState.unattempted);
      expect(
          controller.paletteStateOf('q2'), CbtPaletteState.notVisited);
    });
  });

  group('CtgController NTA palette', () {
    test('save & next, mark for review, and clear drive the palette',
        () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.exams.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.toggleSubject('physics');
      await controller.goToStep2();
      await controller.generateTest();

      // Answer Q1 then Save & Next
      controller.answerCurrentQuestion('A');
      controller.saveAndNext();
      expect(controller.state.currentIndex, 1);
      expect(controller.paletteStateOf('q1'), CbtPaletteState.answered);
      expect(controller.paletteStateOf('q2'), CbtPaletteState.unattempted);

      // Mark Q2 for review
      controller.markForReviewAndNext();
      expect(controller.paletteStateOf('q2'),
          CbtPaletteState.markedForReview);

      // Clear response on Q2
      controller.clearResponse();
      expect(controller.state.answers['q2'], isNull);
      expect(controller.paletteStateOf('q2'), CbtPaletteState.unattempted);
    });

    test('submit posts typed responses and loads analysis', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.exams.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.toggleSubject('physics');
      await controller.goToStep2();
      await controller.generateTest();
      controller.answerCurrentQuestion('A');

      final ok = await controller.submitTest();
      expect(ok, isTrue);
      expect(repo.lastSubmittedResponses, hasLength(2));
      expect(repo.lastSubmittedResponses.first.selectedOption, 'A');
      expect(repo.lastSubmittedResponses.first.status, 'answered');
      expect(repo.lastSubmittedResponses[1].status, 'unattempted');
      expect(controller.state.submitResult?.score, 4);
      expect(controller.state.analysis?.percentile, 72.5);
    });

    test('offline submit queues the payload locally', () async {
      repo.failSubmit = true;
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.exams.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.toggleSubject('physics');
      await controller.goToStep2();
      await controller.generateTest();

      final ok = await controller.submitTest();
      expect(ok, isFalse);
      expect(controller.state.submissionQueuedOffline, isTrue);
      final pending =
          await CbtLocalStore().pendingSubmission('ct_1');
      expect(pending, isNotNull);
      expect(pending!['testId'], 'ct_1');
    });
  });

  group('CtgController homework', () {
    test('loads assignment by code and submits for a rank card', () async {
      final controller = buildController();
      final ok = await controller.loadHomework('abc123');
      expect(ok, isTrue);
      expect(controller.state.homework?.joinCode, 'ABC123');

      controller.answerCurrentQuestionForHomework('hq1', 'A');
      final submitted = await controller.submitHomework();
      expect(submitted, isTrue);
      expect(controller.state.homeworkResult?.rank, 1);
    });

    test('rejects malformed join codes', () async {
      final controller = buildController();
      final ok = await controller.loadHomework('AB');
      expect(ok, isFalse);
      expect(controller.state.homeworkError, contains('6-character'));
    });
  });

  group('CtgStep1Page', () {
    Widget buildPage() => ProviderScope(
          overrides: [
            customTestRepositoryProvider.overrideWithValue(repo),
            sessionManagerProvider.overrideWithValue(MockSessionManager(
              session: const Session(
                token: 'test_token',
                refreshToken: 'test_refresh',
                actorId: 'child_test_01',
                isStudent: true,
                obtainedAtEpochMs: 0,
                expiresInSeconds: 3600,
              ),
            )),
          ],
          child: const MaterialApp(home: CtgStep1Page()),
        );

    testWidgets('renders exam chips and subject options with counts',
        (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Select Target Examination'), findsOneWidget);
      expect(find.text('JEE Main'), findsOneWidget);
      expect(find.text('Physics (19)'), findsOneWidget);
      expect(find.text('Chemistry (16)'), findsOneWidget);
      expect(find.text('Next — Choose Chapters'), findsOneWidget);
    });
  });
}
