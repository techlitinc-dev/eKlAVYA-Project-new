import 'package:dio/dio.dart';
import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/pyq/data/cache/pyq_page_cache.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/pyq/data/dtos/pyq_dtos.dart';
import 'package:eklavya_app/features/pyq/domain/models/pyq_models.dart';
import 'package:eklavya_app/features/pyq/domain/repositories/pyq_repository.dart';
import 'package:eklavya_app/features/pyq/presentation/controllers/practice_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }
}

class _FakePyqBankRepository implements PyqBankRepository {
  int getQuestionsCalls = 0;
  PyqQuery? lastQuery;
  List<PyqQuestionDto> page0 = const [];
  List<PyqQuestionDto> page1 = const [];
  int totalCount = 0;
  PracticeResultDto? nextSubmitResult;
  bool failSubmit = false;
  String? lastSubmittedStatement;

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) async {
    getQuestionsCalls += 1;
    lastQuery = query;
    final items = query.offset > 0 ? page1 : page0;
    return ApiSuccess(
      PyqListResponseDto(totalCount: totalCount, questions: items),
    );
  }

  @override
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) async =>
      const ApiSuccess(
        PyqFilterMetadataDto(
          totalQuestions: 2,
          chapters: [
            PyqChapterMetaDto(
              chapterId: 'ch_rot',
              chapter: 'Rotational Motion',
              questionCount: 2,
            ),
          ],
          years: [2024, 2023],
        ),
      );

  @override
  Future<ApiResult<PyqStatsDto>> getStats() async => const ApiSuccess(
        PyqStatsDto(
          totalAttempted: 10,
          correct: 7,
          incorrect: 3,
          accuracy: 70.0,
          bookmarked: 2,
        ),
      );

  @override
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) async {
    if (failSubmit) {
      return const ApiFailure(
        ApiError(code: 'SERVER_ERROR', message: 'Grading failed'),
      );
    }
    return ApiSuccess(
      nextSubmitResult ??
          PracticeResultDto(
            questionId: questionId,
            isCorrect: false,
            correctOption: 'C',
            marksAwarded: -1,
            solutionHtml: r'<p>Apply $$\tau = I\alpha$$.</p>',
            userPointsEarned: 0,
            loggedToErrorNotebook: true,
            errorId: 'err_42',
          ),
    );
  }

  @override
  Future<ApiResult<SimilarQuestionsResultDto>>
      generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) async {
    lastSubmittedStatement = questionText;
    return const ApiSuccess(
      SimilarQuestionsResultDto(
        isMockFallback: true,
        questions: [
          SimilarQuestionDto(
            id: 'sim_1',
            questionText: 'Twin sphere rolling problem',
            correctOption: 'A',
            explanation: 'Moment ratio stays 5/7.',
          ),
        ],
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
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<String>> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  }) async =>
      const ApiSuccess('Report submitted.');

  @override
  Future<ApiResult<NcertModuleListDto>> getNcertModules(
    String subjectId,
  ) async =>
      ApiSuccess(
        NcertModuleListDto(
          subjectId: subjectId,
          modules: const [
            NcertModuleDto(
              moduleId: 'mod_1',
              subjectId: 'biology',
              book: 'Class XI NCERT',
              chapterId: 'bio_cell',
              chapterName: 'Cell: The Unit of Life',
              ncertPages: '125-138',
              totalQuestions: 20,
              completedQuestions: 10,
              highYieldCount: 8,
              mustReviseCount: 6,
              trapZoneCount: 6,
            ),
          ],
        ),
      );

  @override
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks() async =>
      const ApiSuccess([
        NotebookSummaryDto(notebookId: 'nb_phy', title: 'Physics Gems'),
      ]);

  @override
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) async =>
      const ApiSuccess(null);
}

PyqQuestionDto _sampleDto(String id, {String type = 'MCQ'}) => PyqQuestionDto(
      id: id,
      examId: 'jee_main',
      exam: 'JEE Main',
      subjectId: 'physics',
      subject: 'Physics',
      chapterId: 'ch_rot',
      chapter: 'Rotational Motion',
      topic: 'Torque',
      year: 2024,
      shift: 'Shift 1',
      type: type,
      difficulty: 'medium',
      revisionZone: 'high_yield',
      statementHtml: '<p>Find torque for $id</p>',
      hasVideoSolution: true,
      options: type == 'MCQ'
          ? const [
              PyqOptionDto(key: 'A', html: '10'),
              PyqOptionDto(key: 'B', html: '20'),
              PyqOptionDto(key: 'C', html: '30'),
            ]
          : const [],
      userAttempt:
          const PyqUserAttemptDto(status: 'unattempted', isStarred: false),
    );

void main() {
  group('PyqRemoteDataSourceImpl', () {
    test('passes full query filters and parses metadata, report, similar, & NCERT endpoints',
        () async {
      final adapter = _RecordingAdapter((options) {
        if (options.path == '/api/cpyqb/questions') {
          return ResponseBody.fromString(
            '{"totalCount":1,"questions":[{"id":"q1","examId":"mht_cet","exam":"MHT-CET","subjectId":"physics","subject":"Physics","chapterId":"c1","chapter":"Optics","topic":"Lens","year":2024,"shift":"S1","type":"MCQ","difficulty":"easy","revisionZone":"high_yield","statementHtml":"Find focal length","hasVideoSolution":true,"options":[],"userAttempt":{"status":"unattempted","isStarred":false}}]}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (options.path == '/api/cpyqb/filter-metadata') {
          return ResponseBody.fromString(
            '{"total_questions":42,"chapters":[{"chapterId":"c1","chapter":"Optics"}],"years":[2024,2023]}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (options.path == '/api/cpyqb/questions/q1/report') {
          return ResponseBody.fromString(
            '{"status":true,"message":"Reported successfully"}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        if (options.path == '/api/ai-hub/qa/generate-similar-questions') {
          return ResponseBody.fromString(
            '{"mock":true,"generatedQuestions":[{"id":"s1","questionText":"Twin","correctOption":"B","explanation":"Same formula"}]}',
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
        return ResponseBody.fromString(
          '{"subjectId":"biology","modules":[{"moduleId":"m1","subjectId":"biology","book":"NCERT XI","chapterId":"ch1","chapterName":"Cell","ncertPages":"12-20","totalQuestions":10,"completedQuestions":5,"highYieldCount":4,"mustReviseCount":3,"trapZoneCount":3}]}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..httpClientAdapter = adapter;
      final ds = PyqRemoteDataSourceImpl(dio: dio);

      final page = await ds.getQuestions(
        const PyqQuery(
          examId: 'mht_cet',
          topicId: 'Lens',
          pyqFilter: 'incorrect',
          years: '2024,2023',
          qType: 'MCQ',
          offset: 20,
          limit: 20,
        ),
      );
      expect(adapter.requests.last.queryParameters['pyqFilter'], 'incorrect');
      expect(adapter.requests.last.queryParameters['topicId'], 'Lens');
      expect(page.questions.single.hasVideoSolution, isTrue);

      final meta = await ds.getFilterMetadata(examId: 'mht_cet');
      expect(meta.totalQuestions, 42);
      expect(meta.years, [2024, 2023]);

      final reportMsg = await ds.reportQuestion(
        questionId: 'q1',
        reason: 'typo',
        note: 'Unit missing',
      );
      expect(reportMsg, 'Reported successfully');

      final similar = await ds.generateSimilarQuestionsWithStatement(
        questionId: 'q1',
        questionText: 'Find focal length of convex lens',
        subject: 'Physics',
        chapter: 'Optics',
        difficulty: 'easy',
      );
      expect(similar.isMockFallback, isTrue);
      expect(
        adapter.requests.last.data['questionText'],
        'Find focal length of convex lens',
      );

      final ncert = await ds.getNcertModules('Biology');
      expect(
        adapter.requests.last.path,
        '/api/neet/ncert/subject/biology/modules',
      );
      expect(ncert.modules.single.chapterName, 'Cell');
    });
  });

  group('PracticeController & PyqPageCache', () {
    test('paged fetch appends pages and honors 60s TTL cache hit & expiry refetch',
        () async {
      var now = DateTime(2026, 12, 19, 10, 0, 0);
      final cache = PyqPageCache(
        ttl: const Duration(seconds: 60),
        clock: () => now,
      );
      final repo = _FakePyqBankRepository()
        ..totalCount = 2
        ..page0 = [_sampleDto('q1')]
        ..page1 = [_sampleDto('q2')];

      final controller = PracticeController(
        repository: repo,
        cache: cache,
        enableTicker: false,
      );

      // 1. Initial load misses cache and fetches page 0.
      await controller.loadQuestions();
      expect(repo.getQuestionsCalls, 1);
      expect(controller.state.queue.map((q) => q.id), ['q1']);
      expect(controller.state.hasMore, isTrue);

      // 2. Reload within 60s TTL hits cache (no extra network call).
      now = now.add(const Duration(seconds: 30));
      await controller.loadQuestions();
      expect(repo.getQuestionsCalls, 1);

      // 3. Append page 1 fetches offset=1.
      await controller.loadQuestions(append: true);
      expect(repo.getQuestionsCalls, 2);
      expect(controller.state.queue.map((q) => q.id), ['q1', 'q2']);
      expect(controller.state.hasMore, isFalse);

      // 4. Advance past 60s TTL -> refetch fires for page 0.
      now = now.add(const Duration(seconds: 35));
      await controller.loadQuestions();
      expect(repo.getQuestionsCalls, 3);
    });

    test('submitAttempt reveals solution, sets Saved to Error Notebook pill, and invalidates cache',
        () async {
      var now = DateTime(2026, 12, 19, 10, 0, 0);
      final cache = PyqPageCache(
        ttl: const Duration(seconds: 60),
        clock: () => now,
      );
      final repo = _FakePyqBankRepository()
        ..totalCount = 2
        ..page0 = [_sampleDto('q1'), _sampleDto('q2', type: 'NAT')];

      final controller = PracticeController(
        repository: repo,
        cache: cache,
        enableTicker: false,
      );
      await controller.loadQuestions();
      expect(cache.length, 1);

      controller.openQuestionAt(0);
      controller.selectOption('A');
      final ok = await controller.submitAttempt();

      expect(ok, isTrue);
      expect(controller.state.solutionRevealed, isTrue);
      expect(controller.state.attemptResult?.marksAwarded, -1);
      expect(controller.state.attemptResult?.correctOption, 'C');
      expect(controller.state.savedToErrorNotebook, isTrue);
      expect(
        controller.state.currentQuestion?.userAttemptStatus,
        PyqQuestionAttemptStatus.incorrect,
      );
      // Cache invalidated immediately after practice submission.
      expect(cache.length, 0);

      // Generate similar questions passes stripped statement text (GAP-019) & fallback flag (GAP-049).
      await controller.generateSimilar();
      expect(repo.lastSubmittedStatement, 'Find torque for q1');
      expect(controller.state.similarIsMockFallback, isTrue);
      expect(controller.state.similarQuestions, hasLength(1));

      // Navigate to NAT question and submit numeric answer.
      controller.nextQuestion();
      expect(controller.state.currentIndex, 1);
      controller
        ..appendNatChar('-')
        ..appendNatChar('1')
        ..appendNatChar('.')
        ..appendNatChar('5');
      expect(controller.state.userAnswer, '-1.5');
      repo.nextSubmitResult = const PracticeResultDto(
        questionId: 'q2',
        isCorrect: true,
        correctNumericalAnswer: -1.5,
        marksAwarded: 4,
        solutionHtml: '<p>Exact</p>',
        userPointsEarned: 4,
        loggedToErrorNotebook: false,
      );
      final natOk = await controller.submitAttempt();
      expect(natOk, isTrue);
      expect(controller.state.attemptResult?.isCorrect, isTrue);
      expect(controller.state.savedToErrorNotebook, isFalse);
    });
  });
}
