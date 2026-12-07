import '../../../../core/network/api_result.dart';
import '../../data/datasources/pyq_remote_data_source.dart';
import '../../data/dtos/pyq_dtos.dart';

/// Domain repository contract for the PYQ bank (Phase 12).
abstract interface class PyqRepository {
  Future<ApiResult<PyqListResponseDto>> getQuestions(PyqQuery query);
  Future<ApiResult<PracticeResultDto>> submitPracticeAttempt({
    required String questionId,
    String? selectedOption,
    double? numericalAnswer,
    int timeSpentSeconds = 60,
  });
  Future<ApiResult<List<SimilarQuestionDto>>> generateSimilarQuestions({
    required String questionId,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  });
  Future<ApiResult<List<NotebookSummaryDto>>> getNotebooks();
  Future<ApiResult<void>> bookmarkQuestion({
    required String questionId,
    required String notebookId,
    String? personalNote,
  });
}
