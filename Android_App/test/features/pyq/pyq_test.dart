import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/pyq/data/dtos/pyq_dtos.dart';
import 'package:eklavya_app/features/pyq/domain/repositories/pyq_repository.dart';
import 'package:eklavya_app/features/pyq/presentation/controllers/pyq_controller.dart';
import 'package:eklavya_app/features/pyq/presentation/pages/pyq_bank_page.dart';
import 'package:eklavya_app/features/pyq/presentation/providers/pyq_providers.dart';

class MockPyqRepository implements PyqRepository {
  List<PyqQuestionDto> mockQuestions = const [];
  PracticeResultDto? mockResult;
  List<SimilarQuestionDto> mockSimilar = const [];
  List<NotebookSummaryDto> mockNotebooks = const [
    NotebookSummaryDto(notebookId: 'nb_1', title: 'Default Notebook'),
  ];
  String? submittedOption;
  double? submittedNumerical;
  String? bookmarkedQuestionId;
  String? bookmarkedNotebookId;
  bool failSubmit = false;

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) async =>
      ApiSuccess(PyqListResponseDto(
        totalCount: mockQuestions.length,
        questions: mockQuestions,
      ));

  @override
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) async {
    submittedOption = selectedOption;
    submittedNumerical = numericalAnswer;
    if (failSubmit) {
      return const ApiFailure(
          ApiError(code: 'INTERNAL_ERROR', message: 'grading failed'));
    }
    return ApiSuccess(
      mockResult ??
          const PracticeResultDto(
            questionId: 'q1',
            isCorrect: false,
            correctOption: 'B',
            marksAwarded: -1,
            solutionHtml: r'<p>Use $$a = g\sin\theta$$ here.</p>',
            userPointsEarned: 0,
            loggedToErrorNotebook: true,
            errorId: 'err_1',
          ),
    );
  }

  @override
  Future<ApiResult<List<SimilarQuestionDto>>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async =>
      ApiSuccess(mockSimilar);

  @override
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks() async =>
      ApiSuccess(mockNotebooks);

  @override
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) async {
    bookmarkedQuestionId = questionId;
    bookmarkedNotebookId = notebookId;
    return const ApiSuccess(null);
  }
}

const _mcq = PyqQuestionDto(
  id: 'q1',
  examId: 'jee_main',
  exam: 'JEE Main',
  subjectId: 'physics',
  subject: 'Physics',
  chapterId: 'rotational_motion',
  chapter: 'Rotational Motion',
  topic: 'Moment of Inertia',
  year: 2024,
  shift: '29 Jan Shift 1',
  type: 'MCQ',
  difficulty: 'medium',
  revisionZone: 'high_yield',
  statementHtml: '<p>A solid sphere rolls down an incline. Its acceleration is:</p>',
  options: [
    PyqOptionDto(key: 'A', html: '<p>\$\\frac{5}{7}g\\sin\\theta\$</p>'),
    PyqOptionDto(key: 'B', html: '<p>\$\\frac{2}{5}g\\sin\\theta\$</p>'),
    PyqOptionDto(key: 'C', html: '<p>\$\\frac{1}{2}g\\sin\\theta\$</p>'),
    PyqOptionDto(key: 'D', html: '<p>\$g\\sin\\theta\$</p>'),
  ],
  userAttempt: PyqUserAttemptDto(status: 'unattempted', isStarred: false),
);

const _nat = PyqQuestionDto(
  id: 'q2',
  examId: 'jee_main',
  exam: 'JEE Main',
  subjectId: 'chemistry',
  subject: 'Chemistry',
  chapterId: 'equilibrium',
  chapter: 'Equilibrium',
  topic: 'pH Calculations',
  year: 2021,
  shift: '24 Feb Shift 2',
  type: 'NAT',
  difficulty: 'easy',
  revisionZone: 'high_yield',
  statementHtml: '<p>The pH of 0.001 M HCl is:</p>',
  options: [],
  userAttempt: PyqUserAttemptDto(status: 'unattempted', isStarred: false),
);

void main() {
  late MockPyqRepository repo;

  setUp(() {
    repo = MockPyqRepository();
    repo.mockQuestions = const [_mcq, _nat];
  });

  PyqController buildController() => PyqController(repository: repo);

  Widget buildPage() => ProviderScope(
        overrides: [
          pyqRepositoryProvider.overrideWithValue(repo),
          pyqRemoteDataSourceProvider.overrideWithValue(_NoopPyqRemote()),
        ],
        child: const MaterialApp(home: PyqBankPage()),
      );

  group('PyqController', () {
    test('loads questions and derives chapter/year options', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.questions.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(controller.state.questions, hasLength(2));
      expect(controller.state.chapterOptions, hasLength(2));
      expect(controller.state.yearOptions.first, 2024);
    });

    test('MCQ submit posts the selected option key', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.questions.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.openQuestion('q1');
      controller.onAnswerChanged('a');
      final ok = await controller.submitAnswer();
      expect(ok, isTrue);
      expect(repo.submittedOption, 'A');
      expect(repo.submittedNumerical, isNull);
      expect(controller.state.attemptResult?.loggedToErrorNotebook, isTrue);
      expect(controller.state.attemptResult?.errorId, 'err_1');
    });

    test('NAT submit parses the keypad value as a number', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.questions.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.openQuestion('q2');
      controller
        ..keyDigit('3')
        ..keyDigit('.')
        ..keyDigit('0');
      expect(controller.state.userAnswer, '3.0');
      await controller.submitAnswer();
      expect(repo.submittedNumerical, 3.0);
    });

    test('bookmark posts to the first smart notebook', () async {
      final controller = buildController();
      for (var i = 0; i < 50 && controller.state.questions.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      controller.openQuestion('q1');
      await controller.bookmarkSelected();
      expect(repo.bookmarkedQuestionId, 'q1');
      expect(repo.bookmarkedNotebookId, 'nb_1');
      expect(controller.state.bookmarkMessage, contains('Saved'));
    });
  });

  group('PyqBankPage', () {
    testWidgets('renders filter chips and the question list', (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('JEE Main'), findsWidgets);
      expect(find.text('Physics'), findsWidgets);
      expect(find.text('MCQ'), findsWidgets);
      expect(find.text('2 questions'), findsOneWidget);
      // Chapter names appear in both the filter chips and the question tiles.
      expect(find.text('Rotational Motion'), findsWidgets);
      expect(find.text('Equilibrium'), findsWidgets);
    });

    testWidgets('opens the workspace and grades an MCQ attempt', (tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Tap the first question tile via its unique exam/year subtitle.
      await tester.tap(find.text('JEE Main 2024 • Physics'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Topic: Moment of Inertia'), findsOneWidget);
      expect(find.text('Submit Answer'), findsOneWidget);

      // Select option A then submit
      await tester.tap(find.text('A'));
      await tester.pump();
      await tester.tap(find.text('Submit Answer'));
      await tester.pumpAndSettle();

      // Wrong-answer result card with error-notebook pill
      expect(find.textContaining('Incorrect'), findsOneWidget);
      expect(find.textContaining('Logged to Error Notebook'), findsOneWidget);
      expect(find.text('Practice 3 Similar Questions'), findsOneWidget);
    });
  });
}

class _NoopPyqRemote implements PyqRemoteDataSource {
  @override
  Future<PyqListResponseDto> getQuestions(PyqQuery query) async =>
      throw UnimplementedError();
  @override
  Future<PracticeResultDto> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) =>
      throw UnimplementedError();
  @override
  Future<List<SimilarQuestionDto>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) =>
      throw UnimplementedError();
  @override
  Future<List<NotebookSummaryDto>> getNotebooks() async =>
      throw UnimplementedError();
  @override
  Future<void> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) =>
      throw UnimplementedError();
}
