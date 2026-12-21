import '../../../../core/network/api_result.dart';
import '../../data/dtos/mentor_dtos.dart';
import '../models/mentor_models.dart';

/// Domain repository contract for the Hermes mentor feature (Phase 11).
abstract interface class MentorRepository {
  Future<ApiResult<List<MentorTopicDto>>> getTopics({String? exam});
  Future<ApiResult<MentorProgressDto>> getProgress();
  Future<ApiResult<MentorChatResponseDto>> sendChat(MentorChatRequest request);
  Future<ApiResult<MentorQuizResultDto>> submitQuizAttempt(
    MentorQuizAttemptRequest request,
  );

  Future<ApiResult<MasteryQuizIssueResponseDto>> issueMasteryQuiz({
    required String microTopicId,
    int count = 5,
  });

  Future<ApiResult<MasteryQuizSubmitResponseDto>> submitMasteryQuiz({
    required String attemptId,
    required Map<String, String?> answers,
  });
}

/// Extended Phase 09 repository contract adding Hermes session history,
/// daily turn caps, and session teardown while preserving [MentorRepository].
abstract interface class HermesRepository implements MentorRepository {
  Future<ApiResult<List<MentorSession>>> listSessions();
  Future<ApiResult<List<ChatMessage>>> getSessionMessages(String sessionId);
  Future<ApiResult<void>> endSession(String sessionId);
  Future<ApiResult<HermesDailySummary>> getTodaySummary();
}
