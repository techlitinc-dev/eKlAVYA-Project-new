import 'package:dio/dio.dart';

import '../../../child/data/dto/child_home_dtos.dart';
import '../dto/exam_dtos.dart';
import '../dto/onboarding_dtos.dart';

/// Remote data source contract for exam onboarding, selection, preferences, and tracker (S1–S6).
abstract interface class ExamRemoteDataSource {
  /// S1: Retrieve available exams catalog.
  Future<AvailableExamsResponse> getAvailableExams();

  /// S2: Select exam and schedule diagnostic test.
  Future<ExamSelectionResponse> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  });

  /// S3: Retrieve existing exam selection and preferences for child (returns null on 404).
  Future<ExamSelectionResponse?> getExamPreferences({
    required String childId,
  });

  /// S4: Update subject preference weightages.
  Future<ExamSelectionResponse> updateExamPreferences({
    required String parentId,
    required String childId,
    required Map<String, int> subjectPreferences,
  });

  /// S5: Retrieve onboarding status flags.
  Future<OnboardingStatusResponse> getOnboardingStatus({
    required String parentId,
  });

  /// S6: Retrieve student diagnostic tests for tracker.
  Future<List<TestMetadata>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  });

  /// Update scheduled date of a pending/scheduled diagnostic test.
  Future<void> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  });
}

/// Concrete Dio implementation of [ExamRemoteDataSource].
class ExamRemoteDataSourceImpl implements ExamRemoteDataSource {
  const ExamRemoteDataSourceImpl({required this.dio});

  final Dio dio;

  @override
  Future<AvailableExamsResponse> getAvailableExams() async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/onboarding/exams/available',
    );
    return AvailableExamsResponse.fromJson(response.data!);
  }

  @override
  Future<ExamSelectionResponse> selectExam({
    required String parentId,
    required String childId,
    required ExamSelectionRequest request,
  }) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/api/onboarding/exam/select',
      queryParameters: {
        'parent_id': parentId,
        'child_id': childId,
      },
      data: request.toJson(),
    );
    return ExamSelectionResponse.fromJson(response.data!);
  }

  @override
  Future<ExamSelectionResponse?> getExamPreferences({
    required String childId,
  }) async {
    try {
      final response = await dio.get<Map<String, dynamic>>(
        '/api/onboarding/exam/preferences',
        queryParameters: {'child_id': childId},
      );
      if (response.data == null) return null;
      return ExamSelectionResponse.fromJson(response.data!);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<ExamSelectionResponse> updateExamPreferences({
    required String parentId,
    required String childId,
    required Map<String, int> subjectPreferences,
  }) async {
    final response = await dio.put<Map<String, dynamic>>(
      '/api/onboarding/exam/preferences',
      queryParameters: {
        'child_id': childId,
        'parent_id': parentId,
      },
      data: subjectPreferences,
    );
    return ExamSelectionResponse.fromJson(response.data!);
  }

  @override
  Future<OnboardingStatusResponse> getOnboardingStatus({
    required String parentId,
  }) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/onboarding/status',
      queryParameters: {'parent_id': parentId},
    );
    return OnboardingStatusResponse.fromJson(response.data!);
  }

  @override
  Future<List<TestMetadata>> getStudentDiagnosticTests({
    required String studentId,
    String? status,
    int limit = 10,
    int offset = 0,
  }) async {
    final query = <String, dynamic>{
      'limit': limit,
      'offset': offset,
    };
    if (status != null && status.isNotEmpty) {
      query['status'] = status;
    }

    final response = await dio.get<dynamic>(
      '/api/diagnostic-test/student/$studentId',
      queryParameters: query,
    );

    if (response.data is List) {
      return (response.data as List)
          .map((item) => TestMetadata.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
    }
    return const [];
  }

  @override
  Future<void> rescheduleDiagnosticTest({
    required String testId,
    required String scheduledDate,
  }) async {
    await dio.patch<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/schedule',
      data: {'scheduled_date': scheduledDate},
    );
  }
}
