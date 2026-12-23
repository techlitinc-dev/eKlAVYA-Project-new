import 'package:dio/dio.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/network/api_error_mapper.dart';
import '../../../../core/network/api_result.dart';
import '../../../child/data/dto/child_home_dtos.dart';
import '../../domain/exam_validators.dart';
import '../../domain/repositories/exam_repository.dart';
import '../datasources/exam_remote_data_source.dart';
import '../dto/exam_dtos.dart';
import '../dto/onboarding_dtos.dart';

/// Implementation of [ExamRepository] enforcing validation contracts and mapping API exceptions.
class ExamRepositoryImpl implements ExamRepository {
  const ExamRepositoryImpl({required this.remoteDataSource});

  final ExamRemoteDataSource remoteDataSource;

  @override
  Future<ApiResult<AvailableExamsResponse>> getAvailableExams() async {
    try {
      final response = await remoteDataSource.getAvailableExams();
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    // 1. Client-side validation: Exam Type
    final typeErr = ExamValidators.validateExamType(request.examType);
    if (typeErr != null) {
      return ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: typeErr,
          httpStatus: 400,
          type: ApiErrorType.validation,
          details: {'field': 'exam_type'},
        ),
      );
    }

    // 2. Client-side validation: Exam Date (future & ≥ 30 days)
    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(request.examDate);
    } catch (_) {
      return const ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: 'Invalid exam date format',
          httpStatus: 400,
          type: ApiErrorType.validation,
          details: {'field': 'exam_date'},
        ),
      );
    }

    final dateErr = ExamValidators.validateExamDate(parsedDate);
    if (dateErr != null) {
      return ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: dateErr,
          httpStatus: 400,
          type: ApiErrorType.validation,
          details: {'field': 'exam_date'},
        ),
      );
    }

    // 3. Client-side validation: Subject Preferences
    final subjErr = ExamValidators.validateSubjectPreferences(
      request.examType,
      request.subjectPreferences,
    );
    if (subjErr != null) {
      return ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: subjErr,
          httpStatus: 400,
          type: ApiErrorType.validation,
          details: {'field': 'subject_preferences'},
        ),
      );
    }

    // 4. Remote call
    try {
      final response = await remoteDataSource.selectExam(
        parentId: parentId,
        childId: childId,
        request: request,
      );
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ExamSelectionResponse?>> getExamPreferences({
    required String childId,
  }) async {
    try {
      final response = await remoteDataSource.getExamPreferences(childId: childId);
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<ExamSelectionResponse>> updateExamPreferences({
    required String parentId,
    required String childId,
    required String examType,
    required Map<String, int> preferences,
  }) async {
    // Enforce full subject matrix and non-negative sum=100 checks before PUT
    final typeErr = ExamValidators.validateExamType(examType);
    if (typeErr != null) {
      return ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: typeErr,
          httpStatus: 400,
          type: ApiErrorType.validation,
        ),
      );
    }

    final prefErr = ExamValidators.validateSubjectPreferences(examType, preferences);
    if (prefErr != null) {
      return ApiFailure(
        ApiError(
          code: 'VALIDATION_ERROR',
          message: prefErr,
          httpStatus: 400,
          type: ApiErrorType.validation,
          details: {'field': 'subject_preferences'},
        ),
      );
    }

    try {
      final response = await remoteDataSource.updateExamPreferences(
        parentId: parentId,
        childId: childId,
        subjectPreferences: preferences,
      );
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<OnboardingStatusResponse>> getOnboardingStatus({
    required String parentId,
  }) async {
    try {
      final response = await remoteDataSource.getOnboardingStatus(parentId: parentId);
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<List<TestMetadata>>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    try {
      final response = await remoteDataSource.getStudentDiagnosticTests(
        studentId: studentId,
        status: status,
        limit: limit,
        offset: offset,
      );
      return ApiSuccess(response);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }

  @override
  Future<ApiResult<void>> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {
    try {
      await remoteDataSource.rescheduleDiagnosticTest(
        testId: testId,
        scheduledDate: scheduledDate,
      );
      return const ApiSuccess(null);
    } on DioException catch (e) {
      return ApiFailure(ApiErrorMapper.fromDioException(e));
    } catch (e) {
      return ApiFailure(
        ApiError(
          code: 'INTERNAL_ERROR',
          message: e.toString(),
          httpStatus: 500,
          type: ApiErrorType.unknown,
        ),
      );
    }
  }
}
