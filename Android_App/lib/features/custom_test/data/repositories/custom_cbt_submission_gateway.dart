import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/diagnostic_test_dtos.dart';
import '../../../test_engine/data/models/cbt_models.dart';
import '../../../test_engine/domain/cbt_submission_gateway.dart';
import '../../domain/repositories/custom_test_repository.dart';
import '../dtos/ctg_dtos.dart';

/// Resolves exam-derived marking scheme (`+marksCorrect / marksNegative`).
///
/// Defaults to NTA `+4 / -1`; MHT-CET uses `+1 / 0` (no negative marking).
({int positive, int negative}) resolveCustomMarkingScheme(String examId) {
  final normalized = examId.trim().toLowerCase();
  if (normalized == 'mht_cet' || normalized == 'mht-cet') {
    return (positive: 1, negative: 0);
  }
  return (positive: 4, negative: -1);
}

/// Adapts a generated [CtgGeneratedTestDto] into the shared Phase-06
/// [CbtTestPayload] so [TestSessionController] persists and runs it identically
/// to diagnostic tests (`Task 11.3`).
CbtTestPayload customTestToCbtPayload(CtgGeneratedTestDto test) {
  final scheme = resolveCustomMarkingScheme(test.examId);
  return CbtTestPayload(
    testId: test.testId,
    title: test.title.isNotEmpty ? test.title : 'Custom Test',
    durationSeconds: test.durationMinutes * 60,
    questions: [
      for (var i = 0; i < test.questions.length; i++)
        CbtQuestion(
          id: test.questions[i].id,
          questionNumber: test.questions[i].questionNumber > 0
              ? test.questions[i].questionNumber
              : i + 1,
          type: CbtQuestionType.fromWire(test.questions[i].type),
          statementHtml: test.questions[i].statementHtml,
          options: [
            for (final o in test.questions[i].options)
              CbtOption(key: o.key, html: o.html),
          ],
          correctKey: null,
          marksCorrect: scheme.positive,
          marksNegative: scheme.negative,
          subject: test.questions[i].subject,
          topic: test.questions[i].chapter,
        ),
    ],
  );
}

/// Converts a custom-test [CtgAnalysisDto] into the Phase-07
/// [ChildResultsPage] `initialReportPayload` (`type: 'custom'`), omitting
/// percentile when the backend did not provide one.
Map<String, dynamic> customAnalysisToReportPayload(CtgAnalysisDto analysis) {
  final correct =
      analysis.questionDetails.where((q) => q.status == 'correct').length;
  final incorrect =
      analysis.questionDetails.where((q) => q.status == 'incorrect').length;
  final unattempted =
      analysis.questionDetails.where((q) => q.status == 'unattempted').length;

  return <String, dynamic>{
    'type': 'custom',
    'testId': analysis.testId,
    'title': analysis.testTitle.isNotEmpty
        ? analysis.testTitle
        : 'Custom Test Report',
    'studentScore': analysis.studentScore,
    'totalMarks': analysis.totalMarks,
    'accuracy': analysis.accuracy,
    if (analysis.percentile > 0) 'percentile': analysis.percentile,
    'overview': <String, dynamic>{
      'score': analysis.studentScore,
      'total_marks': analysis.totalMarks,
      'accuracy': analysis.accuracy,
      if (analysis.percentile > 0) 'percentile': analysis.percentile,
      'correct': correct,
      'incorrect': incorrect,
      'unattempted': unattempted,
    },
    'subjectBreakdown': analysis.subjectBreakdown,
  };
}

/// [CbtSubmissionGateway] backed by `POST /api/custom-test/submit` (`Task 11.3`).
class CustomCbtSubmissionGateway implements CbtSubmissionGateway {
  const CustomCbtSubmissionGateway({
    required CustomTestRepository repository,
  }) : _repository = repository;

  final CustomTestRepository _repository;

  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async {
    final responses = [
      for (final entry in payload.answersByQuestionId.entries)
        () {
          final raw = entry.value.trim();
          final numeric = double.tryParse(raw);
          return CtgResponseItem(
            questionId: entry.key,
            selectedOption: numeric == null && raw.isNotEmpty ? raw : null,
            numericalValue: numeric,
            status: raw.isNotEmpty ? 'answered' : 'unattempted',
            timeTaken: payload.timeSpentByQuestionId[entry.key] ?? 0,
          );
        }(),
    ];

    final res = await _repository.submitTest(
      testId: payload.testId,
      timeTakenSeconds: payload.timeTakenSeconds,
      responses: responses,
    );

    return res.when(
      success: (dto) {
        final percentage = dto.totalMarks > 0
            ? (dto.score / dto.totalMarks) * 100.0
            : 0.0;
        return ApiSuccess<TestResults?>(
          TestResults(
            testId: dto.testId,
            studentId: payload.studentId,
            totalScore: dto.score,
            totalMarks: dto.totalMarks,
            percentage: percentage,
            sectionScores: const <String, SectionScore>{},
            correctCount: dto.correct,
            incorrectCount: dto.incorrect,
            unattemptedCount: dto.unattempted,
          ),
        );
      },
      failure: (err) => ApiFailure<TestResults?>(err),
    );
  }
}
