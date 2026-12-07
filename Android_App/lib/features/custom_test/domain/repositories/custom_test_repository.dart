import '../../../../core/network/api_result.dart';
import '../../data/dtos/ctg_dtos.dart';

/// Domain repository contract for the Custom Test Generator (Phase 13).
abstract interface class CustomTestRepository {
  Future<ApiResult<CtgStep1ResponseDto>> getStep1Options();
  Future<ApiResult<CtgStep2ResponseDto>> getStep2Chapters({
    required String examId,
    required List<String> subjectIds,
  });
  Future<ApiResult<CtgGeneratedTestDto>> generateTest({
    required String examId,
    required List<String> subjectIds,
    required List<CtgChapterAllocation> chapterAllocations,
    required int durationMinutes,
    String? title,
    String? difficulty,
  });
  Future<ApiResult<CtgSubmitResultDto>> submitTest({
    required String testId,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  });
  Future<ApiResult<CtgAnalysisDto>> getAnalysis(String testId);
  Future<ApiResult<HomeworkAssignmentDto>> getAssignment(String code);
  Future<ApiResult<HomeworkSubmitResultDto>> submitAssignment({
    required String code,
    required int timeTakenSeconds,
    required List<CtgResponseItem> responses,
  });
}
