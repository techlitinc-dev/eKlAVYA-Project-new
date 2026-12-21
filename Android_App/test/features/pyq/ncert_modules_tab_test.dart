import 'package:eklavya_app/core/design_system/components/status_pill.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/pyq/data/datasources/pyq_remote_data_source.dart';
import 'package:eklavya_app/features/pyq/data/dtos/pyq_dtos.dart';
import 'package:eklavya_app/features/pyq/domain/models/pyq_models.dart';
import 'package:eklavya_app/features/pyq/domain/repositories/pyq_repository.dart';
import 'package:eklavya_app/features/pyq/presentation/pages/pyq_bank_page.dart';
import 'package:eklavya_app/features/pyq/presentation/providers/pyq_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _NcertFakeRepository implements PyqBankRepository {
  final List<String> requestedNcertSubjects = [];
  final List<PyqQuery> questionQueries = [];

  @override
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  }) async =>
      const ApiSuccess(PyqFilterMetadataDto());

  @override
  Future<ApiResult<PyqStatsDto>> getStats() async =>
      const ApiSuccess(PyqStatsDto());

  @override
  Future<ApiResult<NcertModuleListDto>> getNcertModules(
    String subjectId,
  ) async {
    requestedNcertSubjects.add(subjectId);
    if (subjectId == 'chemistry') {
      return const ApiSuccess(
        NcertModuleListDto(
          subjectId: 'chemistry',
          modules: [
            NcertModuleDto(
              moduleId: 'mod_chem_1',
              subjectId: 'chemistry',
              book: 'NCERT Class XII',
              chapterId: 'ch_coord',
              chapterName: 'Coordination Compounds',
              ncertPages: '240-262',
              totalQuestions: 10,
              completedQuestions: 5,
              highYieldCount: 4,
              mustReviseCount: 3,
              trapZoneCount: 3,
            ),
          ],
        ),
      );
    }
    return const ApiSuccess(
      NcertModuleListDto(
        subjectId: 'biology',
        modules: [
          NcertModuleDto(
            moduleId: 'mod_bio_1',
            subjectId: 'biology',
            book: 'NCERT Class XI',
            chapterId: 'ch_cell',
            chapterName: 'Cell: The Unit of Life',
            ncertPages: '125-138',
            totalQuestions: 20,
            completedQuestions: 12,
            highYieldCount: 9,
            mustReviseCount: 6,
            trapZoneCount: 5,
          ),
        ],
      ),
    );
  }

  @override
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query) async {
    questionQueries.add(query);
    return const ApiSuccess(
      PyqListResponseDto(
        totalCount: 1,
        questions: [
          PyqQuestionDto(
            id: 'q_ncert_1',
            examId: 'neet',
            exam: 'NEET-UG',
            subjectId: 'biology',
            subject: 'Biology',
            chapterId: 'ch_cell',
            chapter: 'Cell: The Unit of Life',
            topic: 'Ribosomes',
            year: 2024,
            shift: 'NEET',
            type: 'MCQ',
            difficulty: 'easy',
            revisionZone: 'high_yield',
            statementHtml: '70S ribosomes are found in:',
            ncertPages: '129',
            options: [
              PyqOptionDto(key: 'A', html: 'Prokaryotes & mitochondria'),
              PyqOptionDto(key: 'B', html: 'Cytoplasm of eukaryotes only'),
            ],
            userAttempt:
                PyqUserAttemptDto(status: 'unattempted', isStarred: false),
          ),
        ],
      ),
    );
  }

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
  test('NcertModule completionFraction computes safe fraction including zero-total edge case',
      () {
    const partial = NcertModule(
      moduleId: 'm1',
      subjectId: 'biology',
      book: 'NCERT XI',
      chapterId: 'c1',
      chapterName: 'Plant Kingdom',
      ncertPages: '29-44',
      totalQuestions: 25,
      completedQuestions: 10,
      highYieldCount: 8,
      mustReviseCount: 4,
      trapZoneCount: 3,
    );
    expect(partial.completionFraction, closeTo(0.4, 0.0001));

    const empty = NcertModule(
      moduleId: 'm2',
      subjectId: 'biology',
      book: 'NCERT XI',
      chapterId: 'c2',
      chapterName: 'Empty Module',
      ncertPages: '1-2',
      totalQuestions: 0,
      completedQuestions: 3,
      highYieldCount: 0,
      mustReviseCount: 0,
      trapZoneCount: 0,
    );
    expect(empty.completionFraction, 0.0);
  });

  testWidgets(
      'NCERT Modules tab visibility tracks NEET exam selection, renders emerald High-yield pill, progress bar, & module drill-down',
      (tester) async {
    final repo = _NcertFakeRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pyqRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: PyqBankPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Hidden when no exam selected or when JEE Main is selected.
    expect(find.text('NCERT Modules'), findsNothing);
    await tester.tap(find.byKey(const Key('pyq_exam_jee_main')));
    await tester.pumpAndSettle();
    expect(find.text('NCERT Modules'), findsNothing);

    // Visible when NEET-UG is selected.
    await tester.tap(find.byKey(const Key('pyq_exam_neet')));
    await tester.pumpAndSettle();
    expect(find.text('NCERT Modules'), findsOneWidget);

    // Open NCERT Modules tab.
    await tester.tap(find.text('NCERT Modules'));
    await tester.pumpAndSettle();

    expect(find.text('Cell: The Unit of Life'), findsOneWidget);
    expect(find.text('NCERT pp. 125-138'), findsOneWidget);
    expect(find.text('NCERT Class XI'), findsOneWidget);
    expect(find.text('12 / 20 completed (60%)'), findsOneWidget);

    final progress = tester.widget<LinearProgressIndicator>(
      find.byKey(const Key('ncert_progress_mod_bio_1')),
    );
    expect(progress.value, closeTo(0.6, 0.0001));

    final highYieldPill = tester.widget<StatusPill>(
      find.byKey(const Key('ncert_high_yield_mod_bio_1')),
    );
    expect(highYieldPill.type, StatusPillType.success);
    expect(highYieldPill.label, 'High-yield • 9');

    // Switch subject to Chemistry -> loads chemistry NCERT modules.
    await tester.tap(find.byKey(const Key('ncert_subject_chemistry')));
    await tester.pumpAndSettle();
    expect(repo.requestedNcertSubjects, containsAll(['biology', 'chemistry']));
    expect(find.text('Coordination Compounds'), findsOneWidget);

    // Tap module card -> switches back to chapter-filtered question list.
    await tester.tap(find.byKey(const Key('ncert_module_card_mod_chem_1')));
    await tester.pumpAndSettle();

    expect(repo.questionQueries.last.subjectId, 'chemistry');
    expect(repo.questionQueries.last.chapterId, 'ch_coord');
    expect(find.byKey(const Key('pyq_question_card_q_ncert_1')), findsOneWidget);
  });
}
