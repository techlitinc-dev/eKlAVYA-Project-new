import '../../../core/network/api_result.dart';
import '../../child/data/dto/diagnostic_test_dtos.dart';
import '../../child/domain/repositories/diagnostic_test_repository.dart';
import '../data/models/cbt_models.dart';

/// Backend-agnostic submission adapter so Diagnostic (Phase 06) and Custom
/// (Phase 11) tests reuse the exact same offline-safe CBT session engine.
abstract interface class CbtSubmissionGateway {
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload);
}

/// Diagnostic-test implementation backed by [DiagnosticTestRepository] (`POST /api/diagnostic-test/{test_id}/submit`).
class DiagnosticCbtSubmissionGateway implements CbtSubmissionGateway {
  const DiagnosticCbtSubmissionGateway({
    required DiagnosticTestRepository repository,
  }) : _repository = repository;

  final DiagnosticTestRepository _repository;

  @override
  Future<ApiResult<TestResults?>> submit(CbtSubmissionPayload payload) async {
    final res = await _repository.submitTest(
      testId: payload.testId,
      request: TestSubmissionRequest(
        testId: payload.testId,
        studentId: payload.studentId,
        answers: payload.answersByQuestionNumber,
        timeTaken: payload.timeTakenSeconds,
        submissionTime: payload.submissionTimeIso,
      ),
    );
    return res.when(
      success: (results) => ApiSuccess<TestResults?>(results),
      failure: (err) => ApiFailure<TestResults?>(err),
    );
  }
}
