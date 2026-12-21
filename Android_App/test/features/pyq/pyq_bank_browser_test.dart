import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/pyq/data/dtos/pyq_dtos.dart';
import 'package:eklavya_app/features/pyq/domain/repositories/pyq_repository.dart';
import 'package:eklavya_app/features/pyq/presentation/pages/pyq_bank_page.dart';
import 'package:eklavya_app/features/pyq/presentation/providers/pyq_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _BankFakeRepository implements PyqBankRepository {
  final List<PyqQuery> queries = [];

  @override
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) async =>
      const ApiSuccess(
        PyqFilterMetadataDto(
          totalQuestions: 4,
          chapters: [
            PyqChapterMetaDto(
              chapterId: 'ch_kin',
              chapter: 'Kinematics',
              questionCount: 4,
            ),
          ],
          years: [2024, 2023],
        ),
      );

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) async {
    queries.add(query);
    if (query.offset >= 2) {
      return const ApiSuccess(
        PyqListResponseDto(
          totalCount: 4,
          questions: [
            PyqQuestionDto(
              id: 'q3',
              examId: 'mht_cet',
              exam: 'MHT-CET',
              subjectId: 'physics',
              subject: 'Physics',
              chapterId: 'ch_kin',
              chapter: 'Kinematics',
              topic: 'Relative Velocity',
              year: 2023,
              shift: 'Shift 2',
              type: 'MCQ',
              difficulty: 'easy',
              revisionZone: 'must_revise',
              statementHtml: r'Find relative speed $$v_{AB}$$.',
              options: [],
              userAttempt:
                  PyqUserAttemptDto(status: 'unattempted', isStarred: false),
            ),
            PyqQuestionDto(
              id: 'q4',
              examId: 'mht_cet',
              exam: 'MHT-CET',
              subjectId: 'physics',
              subject: 'Physics',
              chapterId: 'ch_kin',
              chapter: 'Kinematics',
              topic: 'Projectile',
              year: 2023,
              shift: 'Shift 1',
              type: 'NAT',
              difficulty: 'medium',
              revisionZone: 'trap_zone',
              statementHtml: 'Range at 45 degrees is:',
              options: [],
              userAttempt:
                  PyqUserAttemptDto(status: 'unattempted', isStarred: true),
            ),
          ],
        ),
      );
    }

    return const ApiSuccess(
      PyqListResponseDto(
        totalCount: 4,
        questions: [
          PyqQuestionDto(
            id: 'q1',
            examId: 'jee_main',
            exam: 'JEE Main',
            subjectId: 'physics',
            subject: 'Physics',
            chapterId: 'ch_kin',
            chapter: 'Kinematics',
            topic: 'Projectile',
            year: 2024,
            shift: '29 Jan Shift 1',
            type: 'MCQ',
            difficulty: 'medium',
            revisionZone: 'high_yield',
            statementHtml: r'Projectile range $$R = \frac{u^2}{g}$$.',
            options: [],
            userAttempt:
                PyqUserAttemptDto(status: 'correct', isStarred: false),
          ),
          PyqQuestionDto(
            id: 'q2',
            examId: 'jee_main',
            exam: 'JEE Main',
            subjectId: 'physics',
            subject: 'Physics',
            chapterId: 'ch_kin',
            chapter: 'Kinematics',
            topic: 'Relative Velocity',
            year: 2023,
            shift: '10 Apr Shift 2',
            type: 'NAT',
            difficulty: 'hard',
            revisionZone: 'high_yield',
            statementHtml: 'Boat crossing river time:',
            options: [],
            userAttempt:
                PyqUserAttemptDto(status: 'incorrect', isStarred: false),
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<PyqStatsDto>> getStats() async =>
      const ApiSuccess(PyqStatsDto());

  @override
  Future<ApiResult<NcertModuleListDto>> getNcertModules(String subjectId) async =>
      ApiSuccess(NcertModuleListDto(subjectId: subjectId, modules: const []));

  @override
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<SimilarQuestionsResultDto>>
      generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  }) =>
      throw UnimplementedError();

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
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks() async =>
      const ApiSuccess([]);

  @override
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  }) async =>
      const ApiSuccess(null);
}

void main() {
  Widget buildBrowser(_BankFakeRepository repo) => ProviderScope(
        overrides: [
          pyqRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: PyqBankPage()),
      );

  testWidgets('filter chips & filter bottom sheet apply multi-year, type, and attempt state queries',
      (tester) async {
    final repo = _BankFakeRepository();
    await tester.pumpWidget(buildBrowser(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // All 4 exams including MHT-CET + chapter count + status icons rendered.
    expect(find.byKey(const Key('pyq_exam_mht_cet')), findsOneWidget);
    expect(find.text('(4)'), findsOneWidget);
    expect(find.byKey(const Key('pyq_attempt_icon_q1_correct')), findsOneWidget);
    expect(
      find.byKey(const Key('pyq_attempt_icon_q2_incorrect')),
      findsOneWidget,
    );
    expect(find.text('4 questions'), findsOneWidget);

    // Select MHT-CET and topic filter chip.
    await tester.tap(find.byKey(const Key('pyq_exam_mht_cet')));
    await tester.pumpAndSettle();
    expect(repo.queries.last.examId, 'mht_cet');

    await tester.tap(find.byKey(const Key('pyq_topic_Projectile')));
    await tester.pumpAndSettle();
    expect(repo.queries.last.topicId, 'Projectile');

    // Open filter bottom sheet -> pick years 2024 + 2023, NAT type, Incorrect attempt state -> Apply.
    await tester.tap(find.byKey(const Key('pyq_open_filter_sheet_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('filter_year_2024')));
    await tester.tap(find.byKey(const Key('filter_year_2023')));
    await tester.tap(find.byKey(const Key('filter_type_NAT')));
    await tester.tap(find.byKey(const Key('filter_attempt_incorrect')));
    await tester.tap(find.byKey(const Key('pyq_filter_apply_btn')));
    await tester.pumpAndSettle();

    final applied = repo.queries.last;
    expect(applied.years, '2024,2023');
    expect(applied.qType, 'NAT');
    expect(applied.pyqFilter, 'incorrect');

    expect(find.text('Filters (4)'), findsOneWidget);

    // Open filter bottom sheet and Reset clears filters back to defaults.
    await tester.tap(find.byKey(const Key('pyq_open_filter_sheet_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pyq_filter_reset_btn')));
    await tester.pumpAndSettle();

    expect(find.text('All Filters'), findsOneWidget);
    expect(find.text('Filters (4)'), findsNothing);
  });

  testWidgets('infinite scroll triggers offset pagination and renders neutral icon for unattempted items',
      (tester) async {
    final repo = _BankFakeRepository();
    await tester.pumpWidget(buildBrowser(repo));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('pyq_question_card_q3')), findsNothing);

    // Scroll main ListView to the bottom to trigger append fetch (offset = 2).
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.queries.any((q) => q.offset == 2), isTrue);
    expect(find.byKey(const Key('pyq_question_card_q3')), findsOneWidget);
    expect(
      find.byKey(const Key('pyq_attempt_icon_q3_unattempted')),
      findsOneWidget,
    );
  });
}
