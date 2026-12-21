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

/// Extended Phase 10 PYQ & NCERT repository contract (`Task 10.2–10.5`).
abstract interface class PyqBankRepository implements PyqRepository {
  Future<ApiResult<PyqFilterMetadataDto>> getFilterMetadata({
    String? examId,
    String? subjectId,
  });
  Future<ApiResult<PyqStatsDto>> getStats();
  Future<ApiResult<String>> reportQuestion({
    required String questionId,
    required String reason,
    String? note,
  });
  Future<ApiResult<NcertModuleListDto>> getNcertModules(String subjectId);
  Future<ApiResult<SimilarQuestionsResultDto>>
      generateSimilarQuestionsWithStatement({
    required String questionId,
    required String questionText,
    required String subject,
    required String chapter,
    required String difficulty,
    int count = 3,
  });
}
