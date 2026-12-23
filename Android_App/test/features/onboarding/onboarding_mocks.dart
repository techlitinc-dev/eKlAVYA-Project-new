import 'package:eklavya_app/core/network/api_error.dart';
import 'package:eklavya_app/core/network/api_result.dart';
import 'package:eklavya_app/features/child/data/dto/child_home_dtos.dart';
import 'package:eklavya_app/features/onboarding/data/dtos/onboarding_wizard_dtos.dart';
import 'package:eklavya_app/features/onboarding/domain/repositories/onboarding_wizard_repository.dart';
import 'package:eklavya_app/features/parent/data/dto/exam_dtos.dart';
import 'package:eklavya_app/features/parent/data/dto/onboarding_dtos.dart';
import 'package:eklavya_app/features/parent/domain/repositories/exam_repository.dart';

/// Test double for [OnboardingWizardRepository].
class MockOnboardingWizardRepository implements OnboardingWizardRepository {
  bool failPreferences = false;
  bool failSeeding = false;
  final List<String> savedLanguages = <String>[];

  @override
  Future<ApiResult<PreferencesResponse>> savePreferences({
    required String parentId,
    required PreferencesRequest request,
  }) async {
    if (failPreferences) {
      return const ApiFailure(ApiError(
        code: 'VALIDATION_ERROR',
        message: 'Invalid payload',
        httpStatus: 422,
        type: ApiErrorType.validation,
      ));
    }
    savedLanguages.add(request.language);
    return ApiSuccess(PreferencesResponse(parentId: parentId, language: request.language));
  }

  @override
  Future<ApiResult<SeedTopicsResponse>> seedTopics() async {
    if (failSeeding) {
      return const ApiFailure(ApiError(
        code: 'INTERNAL_ERROR',
        message: 'Seeding failed',
        httpStatus: 500,
        type: ApiErrorType.server,
      ));
    }
    return const ApiSuccess(SeedTopicsResponse(
      alreadySeeded: false,
      microTopicsCount: 126,
      exams: ['JEE_MAIN'],
    ));
  }
}

/// Test double for [ExamRepository] covering the wizard's exam-selection slice.
class MockExamRepository implements ExamRepository {
  String? selectedExamType;
  String? selectedChildId;
  ExamSelectionRequest? lastRequest;

  @override
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams() async {
    return const ApiSuccess(AvailableExamsResponse(exams: [
      AvailableExam(
        examType: 'JEE_MAIN',
        examName: 'JEE Main',
        availableDates: ['2027-01-24', '2027-04-15'],
        subjects: ['Physics', 'Chemistry', 'Mathematics'],
      ),
      AvailableExam(
        examType: 'NEET',
        examName: 'NEET-UG',
        availableDates: ['2027-05-05'],
        subjects: ['Physics', 'Chemistry', 'Biology'],
      ),
    ]));
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    selectedExamType = request.examType;
    selectedChildId = childId;
    lastRequest = request;
    return ApiSuccess(ExamSelectionResponse(
      childId: childId,
      examType: request.examType,
      examDate: request.examDate,
      subjectPreferences: request.subjectPreferences,
      daysUntilExam: 100,
      diagnosticTestId: 'test_diag_123',
      createdAt: '2026-11-23T00:00:00Z',
    ));
  }

  @override
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({required String childId}) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  }) =>
      throw UnimplementedError();

  @override
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async =>
      const ApiSuccess(null);

  @override
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({required String parentId}) async =>
      throw UnimplementedError();

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) =>
      throw UnimplementedError();
}
