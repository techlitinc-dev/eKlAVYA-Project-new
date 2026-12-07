import 'package:dio/dio.dart';

import '../dto/child_home_dtos.dart';
import '../dto/diagnostic_test_dtos.dart';

/// Remote data source contract for diagnostic test taking and submission (Phase 09 text.md §2 & §3).
abstract interface class DiagnosticTestRemoteDataSource {
  /// GET `/api/diagnostic-test/{test_id}` — full test structure and questions.
  Future<DiagnosticTest> getTest(String testId);

  /// GET `/api/diagnostic-test/{test_id}/metadata` — test metadata and status.
  Future<TestMetadata> getTestMetadata(String testId);

  /// GET `/api/diagnostic-test/{test_id}/status` — supplemental status check.
  Future<Map<String, dynamic>> getTestStatus(String testId);

  /// POST `/api/diagnostic-test/{test_id}/start` — start attempt with student_id.
  Future<TestStartResponse> startTest({
    required String testId,
    required String studentId,
  });

  /// POST `/api/diagnostic-test/{test_id}/submit` — submit test answers.
  Future<TestResults> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  });

  /// GET `/api/diagnostic-test/{test_id}/results` — persisted results only.
  Future<TestResults> getTestResults(String testId);
}

/// Concrete implementation of [DiagnosticTestRemoteDataSource] using configured Dio client.
class DiagnosticTestRemoteDataSourceImpl implements DiagnosticTestRemoteDataSource {
  const DiagnosticTestRemoteDataSourceImpl({required this.dio});

  final Dio dio;

  @override
  Future<DiagnosticTest> getTest(String testId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId',
    );
    return DiagnosticTest.fromJson(response.data!);
  }

  @override
  Future<TestMetadata> getTestMetadata(String testId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/metadata',
    );
    return TestMetadata.fromJson(response.data!);
  }

  @override
  Future<Map<String, dynamic>> getTestStatus(String testId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/status',
    );
    return response.data ?? const {};
  }

  @override
  Future<TestStartResponse> startTest({
    required String testId,
    required String studentId,
  }) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/start',
      data: {'student_id': studentId},
    );
    return TestStartResponse.fromJson(response.data!);
  }

  @override
  Future<TestResults> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  }) async {
    final response = await dio.post<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/submit',
      data: request.toJson(),
    );
    return TestResults.fromJson(response.data!);
  }

  @override
  Future<TestResults> getTestResults(String testId) async {
    final response = await dio.get<Map<String, dynamic>>(
      '/api/diagnostic-test/$testId/results',
    );
    return TestResults.fromJson(response.data!);
  }
}
