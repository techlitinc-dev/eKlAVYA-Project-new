import '../../../../core/network/api_result.dart';
import '../../data/dto/child_home_dtos.dart';
import '../../data/dto/diagnostic_test_dtos.dart';

/// Domain repository contract for diagnostic test taking and submission (Phase 09).
abstract interface class DiagnosticTestRepository {
  /// Fetches the full diagnostic test including sections and questions.
  /// Subject to capability gate check (§6).
  Future<ApiResult<DiagnosticTest>> fetchTest(String testId);

  /// Fetches test metadata for eligibility calculation.
  Future<ApiResult<TestMetadata>> fetchMetadata(String testId);

  /// Fetches test status dictionary.
  Future<ApiResult<Map<String, dynamic>>> fetchStatus(String testId);

  /// Starts the test session for [studentId].
  Future<ApiResult<TestStartResponse>> startTest({
    required String testId,
    required String studentId,
  });

  /// Submits the completed test with answers and measured timing.
  Future<ApiResult<TestResults>> submitTest({
    required String testId,
    required TestSubmissionRequest request,
  });

  /// Fetches persisted test results.
  Future<ApiResult<TestResults>> fetchResults(String testId);
}
