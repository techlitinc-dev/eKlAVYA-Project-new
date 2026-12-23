import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../data/dto/exam_dtos.dart';
import '../../data/dto/onboarding_dtos.dart';

/// Domain repository contract for Phase 08 exam selection, preference update, and test tracking.
abstract interface class ExamRepository {
  /// S1: Catalog of available competitive exams.
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams();

  /// S2: Select exam and schedule diagnostic test (POST).
  /// Validates exam type, target date (≥ 30 days), and subject weights (sum = 100).
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  });

  /// S3: Retrieve existing exam selection for child (returns null if 404).
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({
    required String childId,
  });

  /// S4: Update subject preferences (PUT).
  /// Enforces full subject validation against [examType] before sending.
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  });

  /// S5: Retrieve onboarding status.
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({
    required String parentId,
  });

  /// S6: Retrieve student diagnostic tests for tracker.
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  });

  /// Update scheduled date of a pending/scheduled diagnostic test.
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  });
}
